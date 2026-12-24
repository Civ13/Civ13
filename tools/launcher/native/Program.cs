using System.Diagnostics;
using System.Reflection;
using System.Text.Json;
using Civ13.Launcher.Management;
using Civ13.ServerManagement;

namespace Civ13.Launcher;

public static class Program {
    public static void WriteHelp(TextWriter output) {
        ArgumentNullException.ThrowIfNull(output);
        output.WriteLine("Civ13 Launcher options:");
        output.WriteLine("  --help                         Show this help and exit.");
        output.WriteLine("  --version                      Show launcher version and exit.");
        output.WriteLine("  --self-check                   Check bundled manifests and exit.");
        output.WriteLine("  --byond-contract               Show the bundled BYOND requirement and exit.");
        output.WriteLine("  --manage-servers               Open the read-only management menu without updates or BYOND setup.");
        output.WriteLine("  --registered-instances <trusted-D-root> <registration-file> <local-host-id>");
        output.WriteLine("      Inspect one explicitly selected registration catalog and exit. Use a trusted D: root.");
        output.WriteLine("      Registrations are declarations; process state, ownership and readiness remain unknown.");
        output.WriteLine("      Exit 0 means the catalog parsed; inspect the displayed status for freshness.");
        output.WriteLine("  --root <absolute folder>       Use an explicit launcher data folder.");
        output.WriteLine("  --local-dreamdaemon <absolute host receipt>");
        output.WriteLine("      Join the verified local host; requires --root.");
        output.WriteLine("  --console                      Use the text menu instead of the launcher window.");
        output.WriteLine("  --from-discord                 Started by Discord for a Join (the Social SDK companion registers this).");
        output.WriteLine("  --bot status|check-update|start|stop|restart|update|repair [--root <absolute folder>]");
        output.WriteLine("  --wmi check  (experimental: is Windows' WMI service answering? read-only, lists the repair steps)");
        output.WriteLine("  --bot log-level [debug|info|notice|warning|error] [--root <absolute folder>]  (show or set; info by default, used from the next start)");
        output.WriteLine("      Manage host.json's Civilizationbot without the window; start leaves it running.");
        output.WriteLine("  --manage [--once] [--root <absolute folder>]");
        output.WriteLine("      Run the self-healing server manager for host.json's region group without the window; --once runs one check.");
        output.WriteLine("  --web-panel [--pair | --devices | --revoke <id>] [--root <absolute folder>]");
        output.WriteLine("      Run the phone control panel on the home network without the window (needs web-panel.json), or pair and manage phones.");
        output.WriteLine("      Safe fixes run by themselves; anything that could lose player data waits for you in the launcher.");
        output.WriteLine("  --mesh-serve [--once] [--read-only] [--root <absolute folder>]");
        output.WriteLine("      Execute authorized remote rigmesh actions for host.json's region group without the window.");
        output.WriteLine("  --mesh status|doctor|peers|tunnels|pair-begin|pair-accept|revoke|estop [--root <absolute folder>]");
        output.WriteLine("      Inspect and manage the local rigmesh node and planned loopback tunnels.");
        output.WriteLine("  --render-tabs <launcher data folder> <output folder>");
        output.WriteLine("      Draw the hosting tabs to PNG files for review, from that folder's host.json. Starts nothing.");
        output.WriteLine("Run without options for the normal launcher. The launcher is optional for BYOND gameplay.");
    }

    public static void WriteMainMenu(TextWriter output, bool hosting = false) {
        output.WriteLine(ServerCatalog.MainMenu);
        foreach (var link in CommunityLinks.Items)
            output.WriteLine($"{link.Key}: {link.Value.Label} - {link.Value.Url}");
        output.WriteLine(RegisteredInstancesMenu.Menu);
        if (hosting) output.WriteLine(LocalHosting.Menu);
    }

    public static string BundledByond() {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("byond.json")
            ?? throw new InvalidOperationException("Bundled BYOND requirement missing.");
        using var reader = new StreamReader(stream);
        return reader.ReadToEnd();
    }
    public static ByondRequirement RequiredByond() => ByondRequirement.Read(BundledByond());
    public static string BundledMeshPhp() {
        using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("php.json")
            ?? throw new InvalidOperationException("Bundled PHP pin missing.");
        using var reader = new StreamReader(stream);
        return reader.ReadToEnd();
    }
    public static Civ13.ServerManagement.Mesh.MeshPhpPin RequiredMeshPhp() =>
        Civ13.ServerManagement.Mesh.MeshPhpPin.Read(BundledMeshPhp());
    public static async Task<int> Main(string[] args) {
        try {
            var version = Assembly.GetExecutingAssembly().GetName().Version!;
            if (args.SequenceEqual(["--help"])) {
                WriteHelp(Console.Out);
                return 0;
            }
            if (args.SequenceEqual([RegisteredInstancesMenu.Option])) {
                RegisteredInstancesMenu.TryHandle(RegisteredInstancesMenu.Key, Console.In, Console.Out,
                    root => new ReadOnlyRegistrationFileReader(root),
                    () => new MonotonicProcessObservationClock());
                return 0;
            }
            if (args.Length > 0 && args[0] == RegisteredInstancesCommand.Option)
                return RegisteredInstancesCommand.Run(args, Console.Out,
                    root => new ReadOnlyRegistrationFileReader(root), new MonotonicProcessObservationClock());
            if (args.SequenceEqual(["--version"])) {
                Console.WriteLine(JsonSerializer.Serialize(new { version = version.ToString(3), platform = "win-x64", selfContained = true }));
                return 0;
            }
            if (args.SequenceEqual(["--self-check"])) {
                RequiredByond().Validate();
                RequiredMeshPhp().Validate();
                Console.WriteLine("PASS: embedded BYOND manifest and native launcher entrypoint.");
                return 0;
            }
            if (args.SequenceEqual(["--byond-contract"])) {
                RequiredByond().Validate();
                Console.WriteLine(BundledByond());
                return 0;
            }
            // The headless manager has no window, WMI or Windows-only step, so it runs before the platform check.
            if (args.Length > 0 && args[0] == ManageCommand.Option) {
                using var stop = new CancellationTokenSource();
                ConsoleCancelEventHandler cancel = (_, e) => { e.Cancel = true; stop.Cancel(); };
                Console.CancelKeyPress += cancel;
                try { return await ManageCommand.Run(args, Console.Out, stop.Token); }
                finally { Console.CancelKeyPress -= cancel; }
            }
            // The phone panel only reads status through the host scripts, like the headless manager.
            if (args.Length > 0 && args[0] == WebPanel.PanelCommand.Option) {
                using var stop = new CancellationTokenSource();
                ConsoleCancelEventHandler cancel = (_, e) => { e.Cancel = true; stop.Cancel(); };
                Console.CancelKeyPress += cancel;
                try { return await WebPanel.PanelCommand.Run(args, Console.Out, stop.Token); }
                finally { Console.CancelKeyPress -= cancel; }
            }
            // The headless mesh worker polls local loopback IPC and runs host scripts without WinForms or WMI.
            if (args.Length > 0 && args[0] == MeshServeCommand.Option) {
                using var stop = new CancellationTokenSource();
                ConsoleCancelEventHandler cancel = (_, e) => { e.Cancel = true; stop.Cancel(); };
                Console.CancelKeyPress += cancel;
                try { return await MeshServeCommand.Run(args, Console.Out, stop.Token); }
                finally { Console.CancelKeyPress -= cancel; }
            }
            // Cross-OS mesh inspection and pairing CLI over local loopback IPC.
            if (args.Length > 0 && args[0] == MeshCommand.Option) {
                using var stop = new CancellationTokenSource();
                ConsoleCancelEventHandler cancel = (_, e) => { e.Cancel = true; stop.Cancel(); };
                Console.CancelKeyPress += cancel;
                try { return await MeshCommand.Run(args, Console.Out, stop.Token); }
                finally { Console.CancelKeyPress -= cancel; }
            }
            if (!OperatingSystem.IsWindows() || !Environment.Is64BitOperatingSystem)
                throw new PlatformNotSupportedException("Civ13 requires Windows x64.");
            if (args.Length > 0 && args[0] == "--apply-update") return ApplyUpdate(args);
            if (args.Length > 0 && args[0] == WmiHealth.Option) return WmiHealth.Command(args, Console.Out);
            if (args.Length > 0 && args[0] == MidiKeyboard.Option) return MidiKeyboard.Run(args, Console.In);
            if (args.Length > 0 && args[0] == BotCommand.Option) {
                if (args.Length > 1 && args[1] == BotCommand.AutoStartAction) {
                    var (enabled, autoRoot) = BotCommand.ParseAutoStart(args);
                    var dataRoot = autoRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13");
                    BotCommand.Load(dataRoot);
                    return BotCommand.AutoStart(dataRoot, enabled, Console.Out);
                }
                if (args.Length > 1 && args[1] == BotCommand.LogLevelAction) {
                    var (level, levelRoot) = BotCommand.ParseLogLevel(args);
                    var levelBot = BotCommand.Load(levelRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13"));
                    return BotCommand.LogLevel(levelBot, level, Console.Out);
                }
                var (action, botRoot) = BotCommand.Parse(args);
                var bot = BotCommand.Load(botRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13"));
                return await BotCommand.Run(action, bot, Console.Out, BotCommand.System);
            }
#if CIV13_GUI
            // Draws the hosting tabs to PNG files from a host.json (tests/render); no update, BYOND or server is touched.
            if (args.Length == 3 && args[0] == "--render-tabs") {
                if (!Path.IsPathFullyQualified(args[1]) || !Path.IsPathFullyQualified(args[2])) throw new ArgumentException("--render-tabs takes two absolute folders.");
                return Gui.LauncherWindow.RenderTabs(Path.GetFullPath(args[1]), Path.GetFullPath(args[2]), version);
            }
#endif
            string? explicitRoot = null;
            string? localReceipt = null;
            var textMenu = false;
            var fromDiscord = false;
            for (var index = 0; index < args.Length; index++) {
                if (args[index] == "--console" && !textMenu) textMenu = true;
                else if (args[index] == "--from-discord" && !fromDiscord) fromDiscord = true;
                else if (args[index] == "--root" && explicitRoot == null && index + 1 < args.Length)
                    explicitRoot = LocalDreamDaemon.RequirePath(args[++index]);
                else if (args[index] == "--local-dreamdaemon" && localReceipt == null && index + 1 < args.Length)
                    localReceipt = LocalDreamDaemon.RequirePath(args[++index]);
                else throw new ArgumentException("Unsupported option. Run --help for available launcher options.");
            }
            var root = explicitRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13");
            if (localReceipt != null) {
                if (explicitRoot == null) throw new IOException("Local DreamDaemon testing requires an explicit --root.");
                var receipt = LocalDreamDaemon.Read(localReceipt);
                var desktop = new WindowsByondDesktop();
                string? bin = null;
                foreach (var candidate in desktop.Candidates(root, RequiredByond())) {
                    if (!desktop.Matches(candidate, RequiredByond())) continue;
                    bin = candidate;
                    break;
                }
                if (bin == null) throw new IOException("Existing verified BYOND " + RequiredByond().Version + " client missing; this local path never installs it.");
                var start = LocalDreamDaemon.Prepare(receipt, bin, root);
                Directory.CreateDirectory(root);
                using var process = Process.Start(start) ?? throw new IOException("BYOND client did not start.");
                return 0;
            }
            if (explicitRoot != null) {
                Directory.CreateDirectory(root);
                Environment.SetEnvironmentVariable("TEMP", root);
                Environment.SetEnvironmentVariable("TMP", root);
                Environment.SetEnvironmentVariable("TMPDIR", root);
            }
#if CIV13_GUI
            // The window is the normal entrypoint; --console or redirected input keeps the text menu.
            if (!textMenu && !Console.IsInputRedirected) return Gui.LauncherWindow.Run(root, version, fromDiscord);
#endif
            using var owner = Updater.Lock(root);
            using var transport = new ReleaseTransport(new HttpClientHandler { AllowAutoRedirect = false }, Console.WriteLine);
            Console.WriteLine("Civ13 Launcher " + version.ToString(3));
            if (await CheckLauncherUpdate(transport, version, root)) return 0;
            using var byondTransport = new ByondTransport();
            var byond = await Byond.Ensure(RequiredByond(), root, byondTransport, new WindowsByondDesktop());
            Console.WriteLine("BYOND " + RequiredByond().Version + " available at " + byond);
            Console.WriteLine("Sign in to your BYOND account in the BYOND Pager before joining.");
            owner.Dispose();
            HostProfile? host = null;
            try { host = LocalHosting.Load(root); }
            catch (Exception e) when (e is InvalidDataException or JsonException or IOException) { Console.WriteLine("Local hosting disabled: " + e.Message); }
            var discovery = new ServerDiscovery();
            while (true) {
                WriteMainMenu(Console.Out, host != null);
                Console.Write("Choose an option: ");
                var choice = Console.ReadLine();
                if (choice is null or "4") return 0;
                if (RegisteredInstancesMenu.TryHandle(choice, Console.In, Console.Out,
                    root => new ReadOnlyRegistrationFileReader(root),
                    () => new MonotonicProcessObservationClock())) continue;
                if (host != null && string.Equals(choice, LocalHosting.MenuKey, StringComparison.OrdinalIgnoreCase)) {
                    try {
                        if (host.Update != null && !LocalHosting.Listening(host.Port))
                            Console.WriteLine($"Updating to origin/{host.Update.Branch} and rebuilding {host.World}; this can take a few minutes...");
                        foreach (var line in LocalHosting.Run(host, byond, LocalHosting.Listening, start => { using var process = Process.Start(start); }))
                            Console.WriteLine(line);
                    } catch (Exception e) when (e is System.ComponentModel.Win32Exception or IOException or InvalidOperationException) {
                        Console.WriteLine("Local hosting failed: " + e.Message);
                    }
                    continue;
                }
                if (CommunityLinks.TryOpen(choice, start => { using var browser = Process.Start(start); }, Console.Out)) continue;
                if (choice == "1") StartByondPager(byond);
                if (ServerCatalog.MenuServer(choice) is { } serverName) {
                    var desktop = new WindowsByondDesktop();
                    await ServerBrowser.Run(serverName, discovery, Console.In, Console.Out, verified => {
                        using var game = StartNativeGame(verified, byond, desktop, Console.Out, out _,
                            discordAge: DiscordAge.Confirmed(root));
                        return Task.CompletedTask;
                    });
                }
            }
        } catch (Exception e) {
            Console.Error.WriteLine("Civ13: " + e.Message);
            if (!(args.Length > 0 && args[0] is "--apply-update" or ManageCommand.Option or WebPanel.PanelCommand.Option or MeshServeCommand.Option or MeshCommand.Option or BotCommand.Option or WmiHealth.Option or MidiKeyboard.Option) && !Console.IsInputRedirected) { Console.WriteLine("Press Enter to close."); Console.ReadLine(); }
            return 1;
        }
    }
    // Shared by the text menu and the window. True means a verified update was staged and this launcher must exit.
    public static async Task<bool> CheckLauncherUpdate(ReleaseTransport transport, Version version, string root) {
        Console.WriteLine("Checking for launcher updates (installed " + version.ToString(3) + ")...");
        var updateStage = "manifest check";
        try {
            var manifest = await Updater.ReadLauncherChannel(transport);
            var latest = Version.Parse(manifest.Version);
            Console.WriteLine("Latest stable launcher: " + latest + ".");
            if (latest <= version)
                Console.WriteLine("This launcher is current or newer than the stable release.");
            else Console.WriteLine("Downloading and verifying launcher " + latest + "...");
            updateStage = "download and verification";
            var candidate = await Updater.StageLauncher(manifest, version, root, transport);
            if (candidate is not null) {
                updateStage = "starting update helper";
                StartUpdateHelper(candidate, manifest, root);
                Console.WriteLine("Verified launcher update downloaded. Restarting after this launcher exits...");
                return true;
            }
        } catch (Exception e) when (e is HttpRequestException or IOException or InvalidDataException or OperationCanceledException or TimeoutException
            or JsonException or FormatException or System.ComponentModel.Win32Exception) {
            Console.WriteLine("Launcher update unavailable during " + updateStage + ": " + Updater.DescribeFailure(e));
        }
        // No update is pending here, and the helper that started this launcher has had the check's time to exit.
        var removed = await Task.Run(() => Updater.CleanUpdateLeftovers(root, OtherLauncherRunning()));
        if (removed > 0) Console.WriteLine($"Removed {removed} leftover folder{(removed == 1 ? "" : "s")} from earlier launcher updates.");
        return false;
    }
    private static bool OtherLauncherRunning() {
        var found = Process.GetProcessesByName("Civ13").Concat(Process.GetProcessesByName("UpdateHelper")).ToArray();
        try { return found.Any(process => process.Id != Environment.ProcessId); }
        finally { foreach (var process in found) process.Dispose(); }
    }

    // Returns the started DreamSeeker; the caller disposes it.
    public static Process StartNativeGame(VerifiedGameServer verified, string byond, IByondDesktop desktop, TextWriter output, string? ticket = null) =>
        StartNativeGame(verified, byond, desktop, output, out _, ticket);

    // presence: the session to ask where the player is, when the world answers such asks.
    // A caller that can show team chat and voice controls passes voiceSession
    // and owns the session it is given.
    public static Process StartNativeGame(VerifiedGameServer verified, string byond, IByondDesktop desktop, TextWriter output,
        out GamePresence.Session? presence, string? ticket = null, Action<VoiceSession>? voiceSession = null, bool discordAge = false) {
        var server = verified.Status;
        output.WriteLine($"Connecting to {server.Name} using BYOND {RequiredByond().Version} on port {server.Port}" +
            (ticket == null ? "." : ", signed in with Discord."));
        // Voice gives the player a Discord account: only after Discord's minimum age is confirmed (DiscordAge.cs).
        var voiceExe = OperatingSystem.IsWindows() ? VoiceChat.Installed() : null;
        if (voiceExe != null && !discordAge) {
            output.WriteLine("Voice chat waits for Discord's minimum-age question: click Discord in the launcher.");
            voiceExe = null;
        }
        var voiceKey = voiceExe == null ? null : VoiceChat.NewKey();
        var midiKey = MidiKeyboard.InputCount() > 0 ? MidiKeyboard.NewKey() : null;
        var presenceKey = server.Presence ? GamePresence.NewKey() : null;
        presence = presenceKey == null ? null : new GamePresence.Session(System.Net.IPAddress.Parse(verified.Endpoint.Validate(server.Host)), server.Port, presenceKey);
        Process game;
        try {
            game = Process.Start(ServerCatalog.NativeStart(verified, byond, RequiredByond(),
                path => OperatingSystem.IsWindows() && desktop.Matches(path, RequiredByond()), ticket: ticket, voiceKey: voiceKey, midiKey: midiKey, presenceKey: presenceKey, discordAge: voiceKey != null))
                ?? throw new IOException("BYOND client did not start.");
        } catch (System.ComponentModel.Win32Exception e) {
            throw new IOException("BYOND client could not start.", e);
        }
        // The voice app watches the game and closes with it. The launcher keeps
        // a handle only for a caller with a window and a voice app that declares
        // team chat (level 1) or voice controls (level 2).
        if (voiceExe != null && voiceKey != null) {
            var level = voiceSession != null ? VoiceChat.DeclaredLevel(voiceExe) : 0;
            var voice = VoiceChat.Start(verified, voiceExe, game.Id, voiceKey, output, level);
            if (level > 0) voiceSession!(VoiceForGame(verified, game, voiceKey, output, voice == null ? null : VoiceRun.Attach(voice, level)));
            else voice?.Dispose();
        }
        // The MIDI helper also watches the game and closes with it.
        if (midiKey != null)
            MidiKeyboard.Start(verified, game, midiKey, output)?.Dispose();
        return game;
    }

    // One game's voice. Retry starts the voice app again for the same game with
    // the same key: the game knows only that key (it came in the join link).
    // The key stays in this closure in memory; it is never logged or written.
    private static VoiceSession VoiceForGame(VerifiedGameServer verified, Process game, string voiceKey, TextWriter output, VoiceRun? first) {
        Process? watched = null;
        try { watched = Process.GetProcessById(game.Id); }
        catch (Exception e) when (e is ArgumentException or InvalidOperationException) { }
        bool Running() {
            try { return watched != null && !watched.HasExited; }
            catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception) { return false; }
        }
        VoiceRun? Again() {
            var exe = OperatingSystem.IsWindows() ? VoiceChat.Installed() : null;
            var level = exe == null ? 0 : VoiceChat.DeclaredLevel(exe);
            if (exe == null || level == 0 || !Running()) return null;
            var voice = VoiceChat.Start(verified, exe, game.Id, voiceKey, output, level, restart: true);
            return voice == null ? null : VoiceRun.Attach(voice, level);
        }
        return new VoiceSession(Again, Running, () => watched?.Dispose(), first);
    }

    public static void StartByondPager(string byond) {
        try {
            using var pager = Process.Start(new ProcessStartInfo(Path.Combine(byond, "byond.exe")) {
                UseShellExecute = false, WorkingDirectory = byond
            }) ?? throw new IOException("The Pager did not start.");
        } catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException or IOException) {
            Console.WriteLine("Could not open the BYOND Pager: " + e.Message);
        }
    }

    private static void StartUpdateHelper(string candidate, Channel manifest, string root) {
        var target = Environment.ProcessPath ?? throw new IOException("Launcher path unavailable.");
        var helper = Path.Combine(Path.GetDirectoryName(candidate)!, "UpdateHelper.exe");
        File.Copy(target, helper);
        var start = new ProcessStartInfo(helper) { UseShellExecute = false, CreateNoWindow = true };
        foreach (var arg in new[] { "--apply-update", Environment.ProcessId.ToString(),
            Process.GetCurrentProcess().StartTime.ToUniversalTime().Ticks.ToString(), candidate,
            target, manifest.Sha256, manifest.Version, root }) start.ArgumentList.Add(arg);
        using var helperProcess = Process.Start(start) ?? throw new IOException("Could not start launcher update helper.");
    }
    private static int ApplyUpdate(string[] args) {
        if (args.Length != 8 && !(args.Length == 9 && args[8] == "--self-check")) throw new ArgumentException("Invalid update helper arguments.");
        var pid = int.Parse(args[1]);
        var ticks = long.Parse(args[2]);
        try {
            using var parent = Process.GetProcessById(pid);
            if (parent.StartTime.ToUniversalTime().Ticks != ticks) throw new IOException("Update parent identity changed.");
            if (!parent.WaitForExit(120000)) throw new IOException("Original launcher did not exit; update cancelled.");
        } catch (ArgumentException) { /* Original process has already exited. */ }
        var target = Path.GetFullPath(args[4]);
        Updater.ApplyVerifiedUpdate(args[3], target, args[5], args[6], args[7], CheckStartup, path => {
            var restart = new ProcessStartInfo(path) { UseShellExecute = args.Length == 8, CreateNoWindow = args.Length == 9, WorkingDirectory = Path.GetDirectoryName(path)! };
            if (args.Length == 9) restart.ArgumentList.Add("--self-check");
            else {
                restart.ArgumentList.Add("--root");
                restart.ArgumentList.Add(args[7]);
            }
            using var restarted = Process.Start(restart) ?? throw new IOException("Updated launcher could not restart.");
            if (args.Length == 9 && (!restarted.WaitForExit(30000) || restarted.ExitCode != 0)) throw new IOException("Updated launcher self-check failed.");
        });
        return 0;
    }
    private static void CheckStartup(string path) {
        var start = new ProcessStartInfo(path) { UseShellExecute = false, CreateNoWindow = true };
        start.ArgumentList.Add("--self-check");
        using var process = Process.Start(start) ?? throw new IOException("Updated launcher startup check could not start.");
        if (!process.WaitForExit(30000)) {
            process.Kill(true);
            process.WaitForExit();
            throw new IOException("Updated launcher startup check timed out.");
        }
        if (process.ExitCode != 0) throw new IOException("Updated launcher startup check failed.");
    }
}
