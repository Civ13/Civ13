using System.Buffers.Binary;
using System.Text;

namespace Civ13.Launcher.Social;

// Social extension 1: friends, their presence and direct messages, reported by
// the companion's own Discord sign-in. Everything here is display data from
// Discord; nothing is a credential, and the launcher never sees a token.
public enum SocialState : byte { Off, Unsupported, SignedOut, SigningIn, Connecting, Ready, Failed }
public enum FriendStatus : byte { Online = 0, Offline = 1, Idle = 3, DoNotDisturb = 4, Streaming = 6, Unknown = 7 }
public sealed record FriendInfo(ulong Id, bool DiscordFriend, bool GameFriend, bool Provisional, FriendStatus Status,
    string Name, string Place, string Party) {
    public bool Online => Status is not (FriendStatus.Offline or FriendStatus.Unknown);
    // A friend in a Civ13 catalog server that this launcher lists.
    public JoinIntent? JoinTarget => JoinIntent.FromPartyId(Party);
}
// Server-side moderation action from Discord MessageHandle::ModerationMetadata.
public enum ModerationAction : byte { Show = 0, Hide = 1, Blur = 2, Replace = 3 }
// Local: the launcher's own copy of a sent message, shown until Discord's echo replaces it.
public sealed record DirectMessage(ulong Author, ulong Other, DateTimeOffset Sent, bool Outgoing, bool Shortened, string Text,
    bool Local = false, ulong MessageId = 0, ModerationAction Moderation = ModerationAction.Show);

public abstract record SocialUpdate;
public sealed record SocialStatusUpdate(SocialState State, ulong Self, string Name) : SocialUpdate;
public sealed record FriendUpdate(FriendInfo Friend) : SocialUpdate;
public sealed record FriendRemovedUpdate(ulong Id) : SocialUpdate;
public sealed record DirectMessageUpdate(DirectMessage Message) : SocialUpdate;
public sealed record DirectMessageModerationUpdate(DirectMessage Message) : SocialUpdate;
public sealed record DirectMessageResult(ulong Request, bool Ok) : SocialUpdate;

// Invites extension (civ13-social.json "social": 2). Join: a friend invited the
// player to their game. JoinRequest: a friend asks to join the player's game.
// Id is the companion's own local number for the invite, never a Discord
// secret; Party is the sender's party id (display data) or empty.
public enum InviteKind : byte { Join = 0, JoinRequest = 1 }
public enum InviteActionKind : byte { Accept = 1, SendInvite = 2, AskToJoin = 3 }
public enum InviteOutcome : byte { Done = 0, Failed = 1, Gone = 2, SignedOut = 3 }
public sealed record InviteInfo(ulong Id, InviteKind Kind, ulong Sender, string Name, string Party) {
    // The catalog server the sender plays on, when the party names one.
    public JoinIntent? JoinTarget => JoinIntent.FromPartyId(Party);
}
public sealed record InviteUpdate(InviteInfo Invite) : SocialUpdate;
public sealed record InviteRemovedUpdate(ulong Id) : SocialUpdate;
public sealed record InviteResultUpdate(ulong Request, InviteOutcome Outcome) : SocialUpdate;

// Relations extension (civ13-social.json "social": 3): pending friend requests,
// blocks, and actions on them. Types are Discord's; both None means the
// relationship went away. Implicit and suggested relationships never arrive.
public enum RelationType : byte { None = 0, Friend = 1, Blocked = 2, PendingIncoming = 3, PendingOutgoing = 4 }
public enum RelationActionKind : byte {
    AddGameFriend = 1, AddGameFriendByName = 2, AddDiscordFriend = 3, AddDiscordFriendByName = 4,
    Accept = 5, Decline = 6, Cancel = 7, Remove = 8, Block = 9, Unblock = 10
}
public enum RelationOutcome : byte { Done = 0, Failed = 1, Gone = 2, SignedOut = 3 }
public sealed record RelationInfo(ulong Id, RelationType Discord, RelationType Game, bool Provisional, string Name) {
    public bool Gone => Discord == RelationType.None && Game == RelationType.None;
    public bool Blocked => Discord == RelationType.Blocked || Game == RelationType.Blocked;
    public bool Incoming => Discord == RelationType.PendingIncoming || Game == RelationType.PendingIncoming;
    public bool Outgoing => Discord == RelationType.PendingOutgoing || Game == RelationType.PendingOutgoing;
}
public sealed record RelationUpdate(RelationInfo Relation) : SocialUpdate;
public sealed record RelationResultUpdate(ulong Request, RelationOutcome Outcome) : SocialUpdate;
// The companion sent its whole list once after signing in.
public sealed record RelationsLoadedUpdate : SocialUpdate;

// What the launcher asks of the companion's social session.
public enum SocialMode : byte { Off = 0, SavedSignIn = 1, MayAsk = 2, SignOut = 3 }

internal static class SocialWire {
    internal const byte Version = 1;
    internal const int MaxDm = 200, MaxName = 64, MaxPlace = 96, MaxParty = CompanionWire.MaxPartyId;
    internal const byte InviteVersion = 1;
    internal const int MaxInviteText = 100;
    internal const byte RelationVersion = 1;
    internal const byte ModerationVersion = 1;
    internal const int MinUsername = 2, MaxUsername = 32;
    private static readonly UTF8Encoding Utf8 = new(false, true);

    // Text from the peer: valid UTF-8 without control characters, within limit.
    private static string Text(ReadOnlySpan<byte> bytes, int limit, bool allowEmpty) {
        if (bytes.Length > limit || (!allowEmpty && bytes.Length == 0)) throw new FormatException("Social text bounds.");
        var text = Utf8.GetString(bytes);
        if (text.Any(char.IsControl)) throw new FormatException("Social text control character.");
        return text;
    }

    internal static byte[] Mode(SocialMode mode) => [Version, (byte)mode];

    // Request ids are the launcher's own; text is 1-200 UTF-8 bytes, no controls.
    internal static byte[] SendDm(ulong to, ulong request, string text) {
        if (to == 0 || request == 0 || !ValidDm(text)) throw new FormatException("Invalid direct message.");
        var body = Utf8.GetBytes(text);
        var bytes = new byte[17 + body.Length];
        bytes[0] = Version;
        BinaryPrimitives.WriteUInt64LittleEndian(bytes.AsSpan(1), to);
        BinaryPrimitives.WriteUInt64LittleEndian(bytes.AsSpan(9), request);
        body.CopyTo(bytes, 17); return bytes;
    }
    internal static bool ValidDm(string? text) {
        if (string.IsNullOrEmpty(text) || text.Any(char.IsControl)) return false;
        try { return Utf8.GetByteCount(text) <= MaxDm; } catch (EncoderFallbackException) { return false; }
    }

    internal static byte[] Invites(bool on) => [InviteVersion, (byte)(on ? 1 : 0)];

    // Accept takes the companion's invite id; SendInvite and AskToJoin take a
    // Discord user id. Only SendInvite carries text: 0-100 UTF-8 bytes.
    internal static byte[] InviteAction(InviteActionKind action, ulong request, ulong target, string text = "") {
        if (!Enum.IsDefined(action) || request == 0 || target == 0 || !ValidInviteText(text) ||
            (action != InviteActionKind.SendInvite && text.Length > 0)) throw new FormatException("Invalid invite action.");
        var body = Utf8.GetBytes(text);
        var bytes = new byte[18 + body.Length];
        bytes[0] = InviteVersion; bytes[1] = (byte)action;
        BinaryPrimitives.WriteUInt64LittleEndian(bytes.AsSpan(2), request);
        BinaryPrimitives.WriteUInt64LittleEndian(bytes.AsSpan(10), target);
        body.CopyTo(bytes, 18); return bytes;
    }
    internal static bool ValidInviteText(string? text) {
        if (text == null || text.Any(char.IsControl)) return false;
        try { return Utf8.GetByteCount(text) <= MaxInviteText; } catch (EncoderFallbackException) { return false; }
    }

    internal static byte[] Relations(bool on) => [RelationVersion, (byte)(on ? 1 : 0)];
    internal static byte[] Moderation(bool on) => [ModerationVersion, (byte)(on ? 1 : 0)];

    // By-name requests carry a Discord username and target 0; every other
    // action takes a user id and no text.
    internal static byte[] RelationAction(RelationActionKind action, ulong request, ulong target, string name = "") {
        var byName = action is RelationActionKind.AddGameFriendByName or RelationActionKind.AddDiscordFriendByName;
        if (!Enum.IsDefined(action) || request == 0 || (byName ? target != 0 || !ValidUsername(name) : target == 0 || name.Length > 0))
            throw new FormatException("Invalid relation action.");
        var body = Encoding.ASCII.GetBytes(name);
        var bytes = new byte[18 + body.Length];
        bytes[0] = RelationVersion; bytes[1] = (byte)action;
        BinaryPrimitives.WriteUInt64LittleEndian(bytes.AsSpan(2), request);
        BinaryPrimitives.WriteUInt64LittleEndian(bytes.AsSpan(10), target);
        body.CopyTo(bytes, 18); return bytes;
    }
    // A Discord username: 2-32 printable ASCII characters without spaces.
    internal static bool ValidUsername(string? name) =>
        name != null && name.Length >= MinUsername && CompanionWire.Ascii(name, MaxUsername) && !name.Contains(' ');

    internal static SocialUpdate Decode(CompanionOp op, byte[] p) {
        if (p.Length < 1 || p[0] != Version) throw new FormatException("Unsupported social version.");
        var span = p.AsSpan();
        ulong U64(int at) => BinaryPrimitives.ReadUInt64LittleEndian(p.AsSpan(at, 8));
        switch (op) {
            case CompanionOp.SocialStatus: {
                if (p.Length < 11 || p[1] > (byte)SocialState.Failed || p.Length != 11 + p[10]) throw new FormatException("Invalid social status.");
                return new SocialStatusUpdate((SocialState)p[1], U64(2), Text(span[11..], MaxName, true));
            }
            case CompanionOp.FriendUpdate: {
                if (p.Length < 14 || p[1] > 7 || p[2] > 7) throw new FormatException("Invalid friend.");
                int n = p[11], l = p[12], q = p[13];
                if (p.Length != 14 + n + l + q || U64(3) == 0) throw new FormatException("Invalid friend bounds.");
                var party = q == 0 ? "" : CompanionWire.Ascii(span.Slice(14 + n + l, q), MaxParty)
                    ? Encoding.ASCII.GetString(span.Slice(14 + n + l, q)) : throw new FormatException("Invalid friend party.");
                var status = Enum.IsDefined((FriendStatus)p[2]) ? (FriendStatus)p[2] : FriendStatus.Unknown;
                return new FriendUpdate(new FriendInfo(U64(3), (p[1] & 1) != 0, (p[1] & 2) != 0, (p[1] & 4) != 0, status,
                    Text(span.Slice(14, n), MaxName, false), Text(span.Slice(14 + n, l), MaxPlace, true), party));
            }
            case CompanionOp.FriendRemoved:
                if (p.Length != 9 || U64(1) == 0) throw new FormatException("Invalid friend removal.");
                return new FriendRemovedUpdate(U64(1));
            case CompanionOp.DmResult:
                if (p.Length != 10 || p[1] > 1 || U64(2) == 0) throw new FormatException("Invalid message result.");
                return new DirectMessageResult(U64(2), p[1] == 1);
            case CompanionOp.Dm: {
                if (p.Length < 27 || p[1] > 3 || U64(2) == 0 || U64(10) == 0) throw new FormatException("Invalid message.");
                var sent = DateTimeOffset.FromUnixTimeMilliseconds((long)Math.Min(U64(18), 253402300799999UL));
                return new DirectMessageUpdate(new DirectMessage(U64(2), U64(10), sent, (p[1] & 1) != 0, (p[1] & 2) != 0,
                    Text(span[26..], MaxDm, false)));
            }
            case CompanionOp.DmModerated: {
                if (p.Length < 35 || p[1] > 3 || p[2] > (byte)ModerationAction.Replace ||
                    U64(3) == 0 || U64(11) == 0 || U64(19) == 0)
                    throw new FormatException("Invalid moderated message.");
                var action = (ModerationAction)p[2];
                var allowEmpty = action is ModerationAction.Hide or ModerationAction.Blur;
                var sent = DateTimeOffset.FromUnixTimeMilliseconds((long)Math.Min(U64(27), 253402300799999UL));
                return new DirectMessageModerationUpdate(new DirectMessage(U64(11), U64(19), sent,
                    (p[1] & 1) != 0, (p[1] & 2) != 0, Text(span[35..], MaxDm, allowEmpty), false, U64(3), action));
            }
            case CompanionOp.Invite: {
                if (p.Length < 20 || p[1] > (byte)InviteKind.JoinRequest || U64(2) == 0 || U64(10) == 0) throw new FormatException("Invalid invite.");
                int n = p[18], q = p[19];
                if (p.Length != 20 + n + q) throw new FormatException("Invalid invite bounds.");
                var party = q == 0 ? "" : CompanionWire.Ascii(span.Slice(20 + n, q), MaxParty)
                    ? Encoding.ASCII.GetString(span.Slice(20 + n, q)) : throw new FormatException("Invalid invite party.");
                return new InviteUpdate(new InviteInfo(U64(2), (InviteKind)p[1], U64(10), Text(span.Slice(20, n), MaxName, false), party));
            }
            case CompanionOp.InviteRemoved:
                if (p.Length != 9 || U64(1) == 0) throw new FormatException("Invalid invite removal.");
                return new InviteRemovedUpdate(U64(1));
            case CompanionOp.InviteResult:
                if (p.Length != 10 || p[1] > (byte)InviteOutcome.SignedOut || U64(2) == 0) throw new FormatException("Invalid invite result.");
                return new InviteResultUpdate(U64(2), (InviteOutcome)p[1]);
            case CompanionOp.Relation: {
                if (p.Length < 13 || p[1] > (byte)RelationType.PendingOutgoing || p[2] > (byte)RelationType.PendingOutgoing ||
                    p[3] > 1 || U64(4) == 0 || p.Length != 13 + p[12]) throw new FormatException("Invalid relation.");
                return new RelationUpdate(new RelationInfo(U64(4), (RelationType)p[1], (RelationType)p[2], p[3] == 1, Text(span[13..], MaxName, false)));
            }
            case CompanionOp.RelationResult:
                if (p.Length != 10 || p[1] > (byte)RelationOutcome.SignedOut || U64(2) == 0) throw new FormatException("Invalid relation result.");
                return new RelationResultUpdate(U64(2), (RelationOutcome)p[1]);
            case CompanionOp.RelationsLoaded:
                if (p.Length != 1) throw new FormatException("Invalid relations marker.");
                return new RelationsLoadedUpdate();
            default: throw new FormatException("Not a social frame.");
        }
    }
}
