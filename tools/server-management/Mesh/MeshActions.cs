using System.Globalization;
using System.Text.RegularExpressions;
using Civ13.ServerManagement.Manager;

namespace Civ13.ServerManagement.Mesh;

// Scopes granted to a paired peer for remote host actions (design sec. 2.2).
public static class MeshScopes {
    public const string Observe = "observe";
    public const string Lifecycle = "lifecycle";
    public const string Control = "control";
    public static readonly IReadOnlySet<string> All = new HashSet<string>(StringComparer.Ordinal) { Observe, Lifecycle, Control };
}

public sealed record MeshActionVerdict(bool Allowed, string? RequiredScope, string? Script, string? Verb, string? Region, string? Refusal) {
    public static MeshActionVerdict Allow(string scope, string script, string verb, string? region) =>
        new(true, scope, script, verb, region, null);
    public static MeshActionVerdict Refuse(string reason, string? script = null, string? verb = null, string? region = null, string? requiredScope = null) =>
        new(false, requiredScope, script, verb, region, reason);
}

// Fail-closed allowlist for remote actions sent over rigmesh (design sec. 2.2, matching WebPanel/PanelActions.cs).
// Both the sending host (MeshHostRunner) and the receiving host (MeshActionWorker) enforce this policy, so a
// caller can never approve its own actions, bypass scopes, supply filesystem paths, or invoke desktop-only verbs.
public static class MeshActionPolicy {
    public const int MaxArgs = 16;
    public const int MaxInvokeTimeoutMs = 1_800_000;

    public static readonly Regex RegionId = new("^[a-z0-9][a-z0-9_-]{0,31}$", RegexOptions.CultureInvariant);
    public static readonly Regex FindingId = new("^[A-Z][0-9]{1,2}$", RegexOptions.CultureInvariant);
    public static readonly Regex TransferId = new("^[A-Za-z0-9._:-]{1,128}$", RegexOptions.CultureInvariant);
    public static readonly Regex ReceiptId = new("^[A-Za-z0-9._-]{8,64}$", RegexOptions.CultureInvariant);
    public static readonly Regex PeerId = new("^[A-Za-z0-9._-]{1,64}$", RegexOptions.CultureInvariant);
    public static readonly Regex RequestId = new("^[A-Za-z0-9._-]{1,128}$", RegexOptions.CultureInvariant);

    private static readonly string[] ForbiddenFlags = [
        "--config", "--store", "--peer-store", "--peer-url", "--peer-token-file", "--root", "--force", "--skip-countdown", "--unsaved",
    ];

    private static readonly HashSet<string> ObserveVerbs = new(StringComparer.Ordinal) { "status", "diagnose", "check-update" };
    private static readonly HashSet<string> StartVerbs = new(StringComparer.Ordinal) { "start", "thaw" };
    private static readonly HashSet<string> ConfirmedLifecycleVerbs = new(StringComparer.Ordinal) { "stop", "restart", "freeze" };

    public static MeshActionVerdict Authorize(string script, string? region, IReadOnlyList<string> args,
            IReadOnlySet<string> grantedScopes, bool confirmed = false, string? receiptId = null) {
        if (args == null || args.Count == 0) return MeshActionVerdict.Refuse("missing action verb", script, null, region);
        if (args.Count > MaxArgs) return MeshActionVerdict.Refuse("too many arguments", script, null, region);
        foreach (var arg in args) {
            if (arg == null) return MeshActionVerdict.Refuse("null argument", script, null, region);
            if (arg.IndexOfAny(['\0', '\r', '\n']) >= 0) return MeshActionVerdict.Refuse("control character in argument", script, null, region);
            foreach (var flag in ForbiddenFlags) {
                if (string.Equals(arg, flag, StringComparison.OrdinalIgnoreCase)
                        || arg.StartsWith(flag + "=", StringComparison.OrdinalIgnoreCase))
                    return MeshActionVerdict.Refuse("forbidden flag: " + flag, script, args[0], region);
            }
        }
        if (region != null && !RegionId.IsMatch(region)) return MeshActionVerdict.Refuse("invalid region id", script, args[0], region);

        var verb = args[0];
        var (requiredScope, resolvedRegion, needsConfirm, refusal) = script switch {
            Scripts.Group => CheckGroup(verb, region, args),
            Scripts.Gaia => CheckGaia(verb, region, args),
            Scripts.Transfer => CheckTransfer(verb, region, args),
            _ => (null, region, false, "unknown or forbidden script: " + script),
        };
        if (refusal != null) return MeshActionVerdict.Refuse(refusal, script, verb, resolvedRegion, requiredScope);
        if (needsConfirm && (!confirmed || receiptId == null || !ReceiptId.IsMatch(receiptId)))
            return MeshActionVerdict.Refuse("action requires confirmation and a valid receipt_id", script, verb, resolvedRegion, requiredScope);
        if (grantedScopes == null || !grantedScopes.Contains(requiredScope!))
            return MeshActionVerdict.Refuse("missing scope: " + requiredScope, script, verb, resolvedRegion, requiredScope);
        return MeshActionVerdict.Allow(requiredScope!, script, verb, resolvedRegion);
    }

    private static (string? Scope, string? Region, bool NeedsConfirm, string? Refusal) CheckGroup(string verb, string? region, IReadOnlyList<string> args) {
        if (ObserveVerbs.Contains(verb)) {
            if (args.Count == 1) return (MeshScopes.Observe, region, false, null);
            var (argRegion, err) = SingleRegionTail(region, args, 1);
            return err != null ? (MeshScopes.Observe, region, false, err) : (MeshScopes.Observe, argRegion, false, null);
        }
        if (StartVerbs.Contains(verb)) {
            var (argRegion, err) = RequiredSingleRegion(region, args, 1);
            return err != null ? (MeshScopes.Lifecycle, region, false, err) : (MeshScopes.Lifecycle, argRegion, false, null);
        }
        if (ConfirmedLifecycleVerbs.Contains(verb)) {
            var (argRegion, err) = RequiredSingleRegion(region, args, 1);
            return err != null ? (MeshScopes.Lifecycle, region, true, err) : (MeshScopes.Lifecycle, argRegion, true, null);
        }
        if (verb == "stage") {
            var (argRegion, err) = RequiredSingleRegion(region, args, 1);
            return err != null ? (MeshScopes.Control, region, false, err) : (MeshScopes.Control, argRegion, false, null);
        }
        if (verb == "clear-travel-hold") {
            var (argRegion, err) = RequiredSingleRegion(region, args, 1);
            return err != null ? (MeshScopes.Control, region, true, err) : (MeshScopes.Control, argRegion, true, null);
        }
        if (verb == "heal") {
            if (args.Count != 5 || args[1] != "--region" || args[3] != "--finding")
                return (MeshScopes.Control, region, false, "heal requires exact shape: heal --region <r> --finding <f>");
            var argRegion = args[2];
            if (!RegionId.IsMatch(argRegion)) return (MeshScopes.Control, region, false, "invalid region id");
            if (region != null && region != argRegion) return (MeshScopes.Control, region, false, "region mismatch");
            var finding = args[4];
            if (!FindingId.IsMatch(finding) || !Playbook.HostOwnsHeal(finding))
                return (MeshScopes.Control, argRegion, false, "heal finding is not allowed: " + finding);
            return (MeshScopes.Control, argRegion, false, null);
        }
        return (null, region, false, "verb is not allowed remotely: " + verb);
    }

    private static (string? Scope, string? Region, bool NeedsConfirm, string? Refusal) CheckGaia(string verb, string? region, IReadOnlyList<string> args) {
        if (!ObserveVerbs.Contains(verb)) return (null, region, false, "gaia_host verb is not allowed remotely: " + verb);
        if (args.Count != 1) return (MeshScopes.Observe, region, false, "gaia_host " + verb + " accepts no extra arguments");
        return (MeshScopes.Observe, region, false, null);
    }

    private static (string? Scope, string? Region, bool NeedsConfirm, string? Refusal) CheckTransfer(string verb, string? region, IReadOnlyList<string> args) {
        if (region == null) return (null, null, false, "transfer_agent action requires a single region");
        if (verb == "stuck") {
            if (args.Count != 1) return (MeshScopes.Observe, region, false, "transfer_agent stuck accepts no extra arguments");
            return (MeshScopes.Observe, region, false, null);
        }
        if (verb == "abort-stale") {
            if (args.Count is not (5 or 7) || args[1] != "--transfer" || args[3] != "--min-age")
                return (MeshScopes.Control, region, false, "abort-stale requires exact shape: abort-stale --transfer <id> --min-age <sec> [--peer <r>]");
            if (!TransferId.IsMatch(args[2])) return (MeshScopes.Control, region, false, "invalid transfer id");
            if (!int.TryParse(args[4], NumberStyles.None, CultureInfo.InvariantCulture, out var minAge)
                    || minAge < (int)Playbook.EscrowMinAge.TotalSeconds)
                return (MeshScopes.Control, region, false, $"--min-age must be an integer >= {(int)Playbook.EscrowMinAge.TotalSeconds}");
            if (args.Count == 7) {
                if (args[5] != "--peer") return (MeshScopes.Control, region, false, "unexpected flag in abort-stale: " + args[5]);
                if (!RegionId.IsMatch(args[6])) return (MeshScopes.Control, region, false, "invalid peer region id");
            }
            return (MeshScopes.Control, region, false, null);
        }
        return (null, region, false, "transfer_agent verb is not allowed remotely: " + verb);
    }

    private static (string? Region, string? Refusal) SingleRegionTail(string? region, IReadOnlyList<string> args, int start) {
        if (args.Count != start + 2 || args[start] != "--region") return (null, "expected --region <id>");
        var argRegion = args[start + 1];
        if (!RegionId.IsMatch(argRegion)) return (null, "invalid region id");
        if (region != null && region != argRegion) return (null, "region mismatch");
        return (argRegion, null);
    }

    private static (string? Region, string? Refusal) RequiredSingleRegion(string? region, IReadOnlyList<string> args, int start) =>
        SingleRegionTail(region, args, start);
}
