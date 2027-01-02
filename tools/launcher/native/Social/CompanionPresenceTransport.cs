namespace Civ13.Launcher.Social;

// Source-only transport over an injected, bounded nonblocking channel. This does
// not start a helper, load a DLL, create pipes, authenticate or register a URI.
public sealed class CompanionPresenceTransport : IDiscordPresenceTransport {
    private readonly ICompanionPresenceChannel channel;
    private readonly TimeProvider clock;
    private readonly byte[] profile;
    private readonly CompanionFrameReader reader = new();
    private readonly int owner = Environment.CurrentManagedThreadId;
    private Action<PresenceTransportResult>? completion;
    private byte[]? activity;
    private ulong sequence, helloId, publishId, peerId, dmRequest, inviteRequest, relationRequest;
    // Social extension 1: requested only for a companion that declares it.
    private SocialMode? socialWanted;
    private bool socialRequested;
    // Invites extension: requested only for a companion that declares level 2.
    private bool? invitesWanted;
    private bool invitesRequested;
    // Relations extension: requested only for a companion that declares level 3.
    private bool? relationsWanted;
    private bool relationsRequested;
    // Moderation extension: requested only for a companion that declares level 4.
    private bool? moderationWanted;
    private bool moderationRequested;
    private readonly Queue<SocialUpdate> social = new();
    private const int MaxSocialQueue = 512;
    private byte[]? join;
    private bool joinable;
    private long began, lastPulse;
    private bool started, negotiated, closed, cleared;
    private bool pumping;
    public CompanionPresenceTransport(CompanionProfile profile, ICompanionPresenceChannel channel, TimeProvider clock) {
        ArgumentNullException.ThrowIfNull(profile); ArgumentNullException.ThrowIfNull(channel);
        ArgumentNullException.ThrowIfNull(clock);
        this.profile = CompanionWire.Profile(profile); this.channel = channel; this.clock = clock;
    }
    private void Owner() {
        if (Environment.CurrentManagedThreadId != owner || pumping)
            throw new InvalidOperationException("Companion transport changed owner or reentered its pump.");
    }
    private ulong Next() => sequence = checked(sequence + 1);
    private bool Write(CompanionOp op, ulong id, ReadOnlySpan<byte> payload) =>
        channel.IsOpen && channel.TryWrite(CompanionWire.Encode(op, id, payload));
    public void Publish(LauncherPresence presence, Action<PresenceTransportResult> callback) {
        Owner(); ArgumentNullException.ThrowIfNull(presence); ArgumentNullException.ThrowIfNull(callback);
        if (closed) { callback(PresenceTransportResult.Unavailable); return; }
        if (completion != null) throw new InvalidOperationException("A companion publication is already pending.");
        activity = CompanionWire.Presence(presence); joinable = presence.Party != null; completion = callback; cleared = false;
        try {
            if (!started) {
                started = true; began = lastPulse = clock.GetTimestamp(); helloId = Next();
                if (!Write(CompanionOp.Hello, helloId, profile)) Close(PresenceTransportResult.Unavailable);
            } else if (negotiated) SendPublication();
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
    }
    private void SendPublication() {
        if (activity == null) return;
        publishId = Next();
        if (!Write(joinable ? CompanionOp.PublishJoin : CompanionOp.Publish, publishId, activity)) Close(PresenceTransportResult.Unavailable);
        activity = null;
    }
    public void RunCallbacks() {
        Owner(); if (closed || !started) return;
        pumping = true;
        try {
            if (!channel.IsOpen) { Close(PresenceTransportResult.Unavailable); return; }
            var elapsed = clock.GetElapsedTime(lastPulse);
            if (elapsed < TimeSpan.Zero || (!negotiated && clock.GetElapsedTime(began) >= TimeSpan.FromSeconds(3))) {
                Close(PresenceTransportResult.Failed); return;
            }
            // Both successful frames and fragmented reads have a strict work cap.
            for (var reads = 0; reads < 16 && !closed; reads++) {
                if (!reader.Read(channel, out var frame)) continue;
                if (frame!.Op == CompanionOp.Ready) {
                    if (frame.Id != helloId || !frame.Payload.AsSpan().SequenceEqual(profile))
                        throw new FormatException("Companion profile echo mismatch.");
                    if (!negotiated) { negotiated = true; SendPublication(); SendSocialMode(); SendInvites(); SendRelations(); SendModeration(); }
                } else if (frame.Op == CompanionOp.Result) {
                    if (frame.Payload.Length != 1 || frame.Payload[0] > 2 || frame.Id > sequence)
                        throw new FormatException("Invalid companion result.");
                    if (completion != null && publishId != 0 && frame.Id == publishId) {
                        var callback = completion; completion = null;
                        callback(frame.Payload[0] switch { 0 => PresenceTransportResult.Accepted,
                            1 => PresenceTransportResult.Unavailable, _ => PresenceTransportResult.Failed });
                    }
                } else if (frame.Op == CompanionOp.Join) {
                    // Discord's secret from another player's presence: data only, the
                    // launcher checks it as a JoinIntent. Its own increasing IDs.
                    if (!negotiated || frame.Id <= peerId || frame.Payload.Length < 2 || frame.Payload[0] != CompanionWire.JoinVersion ||
                        !CompanionWire.Ascii(frame.Payload.AsSpan(1), CompanionWire.MaxJoinSecret))
                        throw new FormatException("Invalid companion join.");
                    peerId = frame.Id; join = frame.Payload[1..]; // Keeps only the latest.
                } else if (frame.Op is CompanionOp.SocialStatus or CompanionOp.FriendUpdate or CompanionOp.FriendRemoved
                           or CompanionOp.DmResult or CompanionOp.Dm) {
                    // Only after this launcher asked; the same increasing peer ids as Join.
                    if (!socialRequested || frame.Id <= peerId) throw new FormatException("Unexpected social frame.");
                    peerId = frame.Id;
                    var update = SocialWire.Decode(frame.Op, frame.Payload);
                    if (social.Count >= MaxSocialQueue) social.Dequeue();
                    social.Enqueue(update);
                } else if (frame.Op is CompanionOp.Invite or CompanionOp.InviteRemoved or CompanionOp.InviteResult) {
                    // Only after this launcher turned invites on; the same peer ids.
                    if (!invitesRequested || frame.Id <= peerId) throw new FormatException("Unexpected invite frame.");
                    peerId = frame.Id;
                    var update = SocialWire.Decode(frame.Op, frame.Payload);
                    if (social.Count >= MaxSocialQueue) social.Dequeue();
                    social.Enqueue(update);
                } else if (frame.Op is CompanionOp.Relation or CompanionOp.RelationResult or CompanionOp.RelationsLoaded) {
                    // Only after this launcher turned relations on; the same peer ids.
                    if (!relationsRequested || frame.Id <= peerId) throw new FormatException("Unexpected relation frame.");
                    peerId = frame.Id;
                    var update = SocialWire.Decode(frame.Op, frame.Payload);
                    if (social.Count >= MaxSocialQueue) social.Dequeue();
                    social.Enqueue(update);
                } else if (frame.Op == CompanionOp.DmModerated) {
                    // Only after this launcher turned moderation on; the same peer ids.
                    if (!moderationRequested || frame.Id <= peerId) throw new FormatException("Unexpected moderation frame.");
                    peerId = frame.Id;
                    var update = SocialWire.Decode(frame.Op, frame.Payload);
                    if (social.Count >= MaxSocialQueue) social.Dequeue();
                    social.Enqueue(update);
                } else throw new FormatException("Unexpected companion operation.");
            }
            if (!closed && negotiated && elapsed >= TimeSpan.FromSeconds(1)) {
                if (!Write(CompanionOp.Pulse, Next(), [])) Close(PresenceTransportResult.Unavailable);
                lastPulse = clock.GetTimestamp();
            }
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
        finally { pumping = false; }
    }
    // Asks the companion's social session for a mode. Sent once negotiated; only
    // the latest request before then is kept.
    public void RequestSocial(SocialMode mode) {
        Owner(); if (closed) return;
        socialWanted = mode;
        if (negotiated) SendSocialMode();
    }
    private void SendSocialMode() {
        if (socialWanted is not { } mode) return;
        socialWanted = null;
        try {
            if (!Write(CompanionOp.Social, Next(), SocialWire.Mode(mode))) Close(PresenceTransportResult.Unavailable);
            else socialRequested = true;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
    }
    // Turns invite forwarding on or off. Sent after the social mode once
    // negotiated; needs a social request first, as the peer does.
    public void RequestInvites(bool on) {
        Owner(); if (closed) return;
        invitesWanted = on;
        if (negotiated) SendInvites();
    }
    private void SendInvites() {
        if (invitesWanted is not { } on || !socialRequested) return;
        invitesWanted = null;
        try {
            if (!Write(CompanionOp.Invites, Next(), SocialWire.Invites(on))) Close(PresenceTransportResult.Unavailable);
            else invitesRequested = on;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
    }
    // Turns relation reporting (requests, blocks) on or off. Sent after the
    // social mode once negotiated; needs a social request first, as the peer does.
    public void RequestRelations(bool on) {
        Owner(); if (closed) return;
        relationsWanted = on;
        if (negotiated) SendRelations();
    }
    private void SendRelations() {
        if (relationsWanted is not { } on || !socialRequested) return;
        relationsWanted = null;
        try {
            if (!Write(CompanionOp.Relations, Next(), SocialWire.Relations(on))) Close(PresenceTransportResult.Unavailable);
            else relationsRequested = on;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
    }
    // Turns server-side DM moderation reporting on or off. Sent after the
    // social mode once negotiated; needs a social request first.
    public void RequestModeration(bool on) {
        Owner(); if (closed) return;
        moderationWanted = on;
        if (negotiated) SendModeration();
    }
    private void SendModeration() {
        if (moderationWanted is not { } on || !socialRequested) return;
        moderationWanted = null;
        try {
            if (!Write(CompanionOp.Moderation, Next(), SocialWire.Moderation(on))) Close(PresenceTransportResult.Unavailable);
            else moderationRequested = on;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
    }
    // A friend request, accept, decline, cancel, remove, block or unblock; the
    // answer arrives as a RelationResultUpdate with the returned request id.
    // 0 when not sent at all.
    public ulong SendRelationAction(RelationActionKind action, ulong target, string name = "") {
        Owner();
        if (closed || !negotiated || !relationsRequested) return 0;
        byte[] payload;
        try { payload = SocialWire.RelationAction(action, relationRequest + 1, target, name); }
        catch (FormatException) { return 0; }
        var request = ++relationRequest;
        try {
            if (!channel.IsOpen) { Close(PresenceTransportResult.Unavailable); return 0; }
            return channel.TryWrite(CompanionWire.Encode(CompanionOp.RelationAction, Next(), payload)) ? request : 0;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
        return 0;
    }
    // Accepts an invite or sends an invite or ask; the answer arrives as an
    // InviteResultUpdate with the returned request id. 0 when not sent at all.
    public ulong SendInviteAction(InviteActionKind action, ulong target, string text = "") {
        Owner();
        if (closed || !negotiated || !invitesRequested || target == 0) return 0;
        byte[] payload;
        try { payload = SocialWire.InviteAction(action, inviteRequest + 1, target, text); }
        catch (FormatException) { return 0; }
        var request = ++inviteRequest;
        try {
            if (!channel.IsOpen) { Close(PresenceTransportResult.Unavailable); return 0; }
            return channel.TryWrite(CompanionWire.Encode(CompanionOp.InviteAction, Next(), payload)) ? request : 0;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
        return 0;
    }
    // Queues a direct message; the result arrives as a DirectMessageResult with
    // the returned request id. 0 when it could not be sent at all.
    public ulong SendDirectMessage(ulong to, string text) {
        Owner();
        if (closed || !negotiated || !socialRequested || to == 0 || !SocialWire.ValidDm(text)) return 0;
        var request = ++dmRequest;
        try {
            if (!channel.IsOpen) { Close(PresenceTransportResult.Unavailable); return 0; }
            // A full outgoing buffer refuses this one message, not the session.
            return channel.TryWrite(CompanionWire.Encode(CompanionOp.SendDm, Next(), SocialWire.SendDm(to, request, text))) ? request : 0;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
        return 0;
    }
    public bool TryTakeSocial(out SocialUpdate? update) {
        Owner(); return social.TryDequeue(out update);
    }
    // The latest join secret the peer delivered since the last call, if any.
    public bool TryTakeJoin(out byte[] secret) {
        Owner(); secret = join ?? []; join = null; return secret.Length > 0;
    }
    public void Clear() {
        Owner(); if (closed || !started) return;
        // A physical publication cannot be cancelled by a local flag. Close its
        // session so a late result cannot revive it or overlap newer work.
        if (completion != null && publishId != 0 && activity == null) {
            Close(PresenceTransportResult.Unavailable); return;
        }
        // During negotiation nothing was published. Discard the queued activity
        // synchronously; late Ready may negotiate, but cannot send that activity.
        var cancelled = completion; completion = null; activity = null;
        try {
            if (!Write(CompanionOp.Clear, Next(), [])) Close(PresenceTransportResult.Unavailable);
            else cleared = true;
        } catch (Exception e) when (e is not OutOfMemoryException) { Close(PresenceTransportResult.Failed); }
        finally { cancelled?.Invoke(PresenceTransportResult.Unavailable); }
    }
    // Clear/Stop are requests only. EOF/lease cleanup is the peer's obligation;
    // closing this channel cannot acknowledge that remote/native cleanup happened.
    public void Dispose() { Owner(); Close(PresenceTransportResult.Unavailable); }
    private void Close(PresenceTransportResult result) {
        if (closed) return;
        closed = true;
        var callback = completion; completion = null; activity = null;
        try {
            if (started && channel.IsOpen) {
                if (!cleared) try { Write(CompanionOp.Clear, Next(), []); } catch (Exception e) when (e is not OutOfMemoryException) { }
                try { Write(CompanionOp.Stop, Next(), []); } catch (Exception e) when (e is not OutOfMemoryException) { }
            }
        } finally {
            try { channel.Dispose(); }
            finally { callback?.Invoke(result); }
        }
    }
}
