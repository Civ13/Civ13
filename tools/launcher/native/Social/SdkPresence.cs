using System.Security.Cryptography;
using System.Text;

namespace Civ13.Launcher.Social;

// Presence and Join through the always-on Social SDK companion
// (social\civ13-social-companion.exe beside Civ13.exe), used only when
// discord.json has "sdk_presence": true. Playing publishes the server line and
// player count with a party and a join secret naming the catalog server
// (JoinIntent.SecretFor): never the BYOND key, character, location, address or
// the Discord sign-in ticket. A Join clicked in Discord comes back as a
// JoinIntent. If the companion is missing, fails to start or fails at any point,
// the window falls back to the RPC-pipe DiscordPresence for the rest of the
// session, exactly as without the setting.
//
// Single owner thread: construct, call and Pump (about every 100ms) on the UI
// thread. Nothing here blocks; process start runs on the factory's worker.
public sealed class SdkPresence : ILauncherPresence {
    public const string Folder = "social";
    public const string Executable = "civ13-social-companion.exe";
    // Written by Build-Companion beside the exe: the wire extensions it speaks.
    // A companion without it (2.5.0's) gets presence and Join only.
    public const string Manifest = "civ13-social.json";
    private readonly CompanionProfile profile;
    private readonly CompanionProcessHost host;
    private readonly TimeProvider clock;
    private readonly Func<ILauncherPresence> fallbackFactory;
    private readonly Action<string> log;
    private CompanionPresenceTransport? transport;
    private ILauncherPresence? fallback;
    private LauncherPresence? desired, sent, inFlight;
    private Action<ILauncherPresence>? replay;
    private PresenceTransportResult? result;
    private bool publishing, disposed;
    private readonly bool invites, relations, moderation;
    public event Action<JoinIntent>? JoinRequested;
    // Friends and DMs, when the installed companion declares social extension 1.
    public FriendsSession? Social { get; }
    public bool UsingCompanion => fallback == null && !disposed;

    public SdkPresence(CompanionProfile profile, ICompanionProcessFactory factory, TimeProvider clock,
        Func<ILauncherPresence> fallbackFactory, Action<string> log, IEnumerable<ulong>? socialNoticeSenders = null, bool invites = false,
        bool relations = false, IgnoreList? ignored = null, bool moderation = false) {
        ArgumentNullException.ThrowIfNull(profile); ArgumentNullException.ThrowIfNull(factory);
        ArgumentNullException.ThrowIfNull(fallbackFactory); ArgumentNullException.ThrowIfNull(log);
        this.profile = profile; this.clock = clock ?? throw new ArgumentNullException(nameof(clock));
        this.fallbackFactory = fallbackFactory; this.log = log;
        // Invites and Ask to Join need the social session and a companion that declares them.
        this.invites = invites && socialNoticeSenders != null;
        // Friend requests, remove and block need a companion that declares level 3.
        this.relations = relations && socialNoticeSenders != null;
        // Server-side DM moderation needs a companion that declares level 4.
        this.moderation = moderation && socialNoticeSenders != null;
        if (socialNoticeSenders != null)
            Social = new FriendsSession(socialNoticeSenders, RequestSocial, (to, text) => transport?.SendDirectMessage(to, text) ?? 0,
                this.invites ? (action, target, text) => fallback == null ? transport?.SendInviteAction(action, target, text) ?? 0 : 0 : null,
                this.relations ? (action, target, name) => fallback == null ? transport?.SendRelationAction(action, target, name) ?? 0 : 0 : null,
                ignored, clock);
        host = new CompanionProcessHost(profile, factory, clock);
        host.SetEnabled(true);
        if (!host.Begin()) Fail("the companion did not start");
    }

    // The installed companion, or null. Its hash is taken now and checked again
    // when the image is locked for process creation.
    public static CompanionExecutable? Installed(string? launcherDirectory = null) {
        try {
            var exe = Path.GetFullPath(Path.Combine(launcherDirectory ?? AppContext.BaseDirectory, Folder, Executable));
            if (!File.Exists(exe)) return null;
            using var file = File.OpenRead(exe);
            return new CompanionExecutable(exe, Convert.ToHexString(SHA256.HashData(file)));
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException) { return null; }
    }

    // Whether the installed companion speaks social extension 1.
    public static bool DeclaresSocial(string? launcherDirectory = null) => SocialLevel(launcherDirectory) >= 1;
    // Whether it also speaks the invites extension (Invite / Ask to join).
    public static bool DeclaresInvites(string? launcherDirectory = null) => SocialLevel(launcherDirectory) >= 2;
    // Whether it also speaks the relations extension (friend requests, remove, block).
    public static bool DeclaresRelations(string? launcherDirectory = null) => SocialLevel(launcherDirectory) >= 3;
    // Whether it also speaks the moderation extension (server-side DM moderation metadata).
    public static bool DeclaresModeration(string? launcherDirectory = null) => SocialLevel(launcherDirectory) >= 4;

    // The manifest's "social" level: 0 none, 1 friends and messages, 2 also
    // invites, 3 also friend requests, remove and block, 4 also DM moderation.
    public static int SocialLevel(string? launcherDirectory = null) {
        try {
            var path = Path.Combine(launcherDirectory ?? AppContext.BaseDirectory, Folder, Manifest);
            if (!File.Exists(path) || new FileInfo(path).Length > 4096) return 0;
            using var json = System.Text.Json.JsonDocument.Parse(File.ReadAllText(path));
            return json.RootElement.ValueKind == System.Text.Json.JsonValueKind.Object &&
                json.RootElement.TryGetProperty("social", out var v) && v.ValueKind == System.Text.Json.JsonValueKind.Number &&
                v.TryGetInt32(out var level) && level >= 1 ? level : 0;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException or System.Text.Json.JsonException) { return 0; }
    }

    // The presence route for the window: the companion when opted in and
    // installed, otherwise the RPC pipe. Logs which one and why. dataRoot is the
    // launcher data folder, for the ignore list (in memory only without it).
    public static ILauncherPresence Create(PresenceSettings settings, Action<string> log, Action<JoinIntent> join, string? launcherDirectory = null,
        string? dataRoot = null) {
        var applicationId = settings.ApplicationId ?? throw new ArgumentException("No Discord application.", nameof(settings));
        ILauncherPresence Pipe() => new DiscordPresence(applicationId);
        if (!settings.SdkPresence) return Pipe();
        if (!OperatingSystem.IsWindows() || Installed(launcherDirectory) is not { } exe) {
            log("Discord SDK presence is on, but " + Folder + "\\" + Executable + " is not installed; using the Discord app's presence instead.");
            return Pipe();
        }
        var profile = new CompanionProfile(new GameTarget("Civ13.com", 1714), applicationId);
        var level = SocialLevel(launcherDirectory);
        var social = level >= 1;
        var presence = new SdkPresence(profile, new WindowsCompanionFactory(exe, TimeProvider.System, enabled: true), TimeProvider.System, Pipe, log,
            social ? settings.NoticeSenders : null, level >= 2, level >= 3, social && dataRoot != null ? IgnoreList.ForRoot(dataRoot) : null, level >= 4);
        presence.JoinRequested += join;
        log("Discord presence goes through the Social SDK companion (Join enabled" +
            (level >= 3 ? ", friends, friend requests, messages and invites available)." :
             level >= 2 ? ", friends, messages and invites available)." : social ? ", friends and messages available)." : ")."));
        return presence;
    }

    public void Browsing() { Social?.SetPlaying(false); Set(new LauncherPresence("In the launcher", "Choosing a server"), p => p.Browsing()); }

    public void Playing(GameServer server, DateTimeOffset since, GamePresence.Place? place = null) {
        ArgumentNullException.ThrowIfNull(server);
        var activity = Activity(server, place);
        // Friends can be invited only into a game with a party (a catalog server).
        Social?.SetPlaying(activity.Party != null);
        Set(activity, p => p.Playing(server, since, place));
    }

    public void Clear() { Social?.SetPlaying(false); Set(null, p => p.Clear()); }

    // Party size is the server's player count. Discord shows Join only while the
    // party has room and servers have no fixed cap, so the reported maximum is
    // 100 or one more than the count.
    // Join names the joined catalog server: a friend comes in the same front door.
    internal static LauncherPresence Activity(GameServer server, GamePresence.Place? place = null) {
        var secret = JoinIntent.SecretFor(server.Target);
        var size = Math.Clamp(server.Players, 1, 998);
        var party = secret == null ? null : new PresenceParty("civ13-" + JoinIntent.Key(server.Target), secret, size, Math.Max(size + 1, 100));
        var (details, state) = GamePresence.Lines(server, place);
        return new LauncherPresence(Fit(details), Fit(state), party);
    }

    // Wire text: 1-96 UTF-8 bytes, no control characters.
    internal static string Fit(string text) {
        var clean = new string(text.Select(c => char.IsControl(c) ? ' ' : c).ToArray()).Trim();
        if (clean.Length == 0) return "Civ13";
        while (Encoding.UTF8.GetByteCount(clean) > 96) clean = clean[..^(char.IsLowSurrogate(clean[^1]) && clean.Length > 1 ? 2 : 1)];
        return clean;
    }

    private void Set(LauncherPresence? value, Action<ILauncherPresence> call) {
        if (disposed) return;
        desired = value; replay = call;
        if (fallback != null) call(fallback);
    }

    public void Pump() {
        if (disposed || fallback != null) { if (!host.IsSettled) host.Pump(); return; }
        host.Pump();
        if (host.Failure != CompanionHostFailure.None) { Fail("companion " + host.Failure); return; }
        if (host.State != CompanionHostState.Running || host.Channel is not { } channel) return;
        if (transport == null) {
            transport = new CompanionPresenceTransport(profile, channel, clock);
            // Only a saved sign-in: nothing asks the player until they press Sign in.
            if (Social != null) transport.RequestSocial(SocialMode.SavedSignIn);
            if (invites) transport.RequestInvites(true);
            if (relations) transport.RequestRelations(true);
            if (moderation) transport.RequestModeration(true);
        }
        transport.RunCallbacks();
        if (transport == null) return;
        while (Social != null && transport.TryTakeSocial(out var update)) Social.Apply(update!);
        Social?.Tick();
        if (result is { } settled) {
            result = null; publishing = false;
            if (settled != PresenceTransportResult.Accepted) { Fail("Discord " + settled.ToString().ToLowerInvariant()); return; }
            sent = inFlight;
        }
        var joins = new List<JoinIntent>();
        while (transport.TryTakeJoin(out var secret)) {
            try { joins.Add(JoinIntent.Parse(secret)); }
            catch (FormatException) { log("Ignored a Discord join for a server this launcher does not list."); }
        }
        if (!publishing && !Equals(desired, sent)) {
            if (desired == null) { transport.Clear(); sent = null; }
            else {
                publishing = true; inFlight = desired;
                transport.Publish(desired, value => result = value);
            }
        }
        foreach (var intent in joins) JoinRequested?.Invoke(intent);
    }

    private bool RequestSocial(SocialMode mode) {
        if (transport == null || fallback != null || disposed) return false;
        transport.RequestSocial(mode); return true;
    }

    private void Fail(string reason) {
        if (fallback != null || disposed) return;
        log("Discord SDK presence unavailable (" + reason + "); using the Discord app's presence instead.");
        try { transport?.Dispose(); } catch (Exception e) when (e is not OutOfMemoryException) { }
        transport = null; publishing = false;
        host.SetEnabled(false);
        Social?.Unavailable();
        fallback = fallbackFactory();
        replay?.Invoke(fallback);
    }

    public void Dispose() {
        if (disposed) return;
        disposed = true;
        try { transport?.Dispose(); } catch (Exception e) when (e is not OutOfMemoryException) { }
        transport = null;
        host.SetEnabled(false);
        // Bounded: the owned job kills the child when the launcher exits anyway.
        for (var wait = 0; wait < 50 && !host.IsSettled; wait++) { host.Pump(); if (!host.IsSettled) Thread.Sleep(20); }
        fallback?.Clear();
        fallback?.Dispose();
    }
}
