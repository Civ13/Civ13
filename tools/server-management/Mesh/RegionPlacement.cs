namespace Civ13.ServerManagement.Mesh;

// Placement verdicts matching rigmesh's wording (design sec. 2.3). Unknown always means stay put.
public enum PlacementVerdict { Benefits, DoesNotBenefit, Unknown }

public sealed record MeshHostMetrics(
    string HostId,
    bool Online,
    bool IsPrimary,
    bool HasRelay,
    double? FreeCores,
    double? FreeMemoryMb,
    double? FreeDiskMb,
    IReadOnlySet<int> UsedPorts,
    double? CpuUtilizationPct = null,
    double? ThermalCelsius = null,
    int? BatteryPct = null);

public sealed record RegionDemand(
    string RegionId,
    string CurrentHostId,
    int? Players,
    double CoresNeeded,
    double MemoryMbNeeded,
    double DiskMbNeeded,
    IReadOnlyList<int> RequiredPorts,
    bool IsGateway = false,
    bool IsSingleton = false,
    string? SharedFileGroup = null,
    DateTimeOffset? LastMovedAt = null,
    bool StorageBackedSharedGroup = false);

public sealed record PlacementPolicy(
    TimeSpan? Cooldown = null,
    double MinScoreImprovement = 0.15,
    double MinFreeCoresHeadroom = 1.0,
    double MinFreeMemoryHeadroomMb = 512.0,
    double MinFreeDiskHeadroomMb = 2048.0,
    int MaxPlayersForMove = 0) {
    public static readonly PlacementPolicy Default = new();
    public TimeSpan EffectiveCooldown => Cooldown ?? TimeSpan.FromHours(1);
}

public sealed record PlacementProposal(
    string RegionId,
    PlacementVerdict Verdict,
    string FromHostId,
    string? ToHostId,
    double ScoreDelta,
    string Reason,
    bool OperatorApprovalRequired = true);

// Pure deterministic multi-machine region placement advisor (design sec. 2.3).
// Proposals are advisory only; no automatic moves or failover ever happen here.
public static class RegionPlacement {
    public static string VerdictName(PlacementVerdict verdict) => verdict switch {
        PlacementVerdict.Benefits => "benefits",
        PlacementVerdict.DoesNotBenefit => "does_not_benefit",
        _ => "unknown",
    };

    public static PlacementProposal Evaluate(
        RegionDemand region,
        IReadOnlyList<MeshHostMetrics> hosts,
        IReadOnlyList<RegionDemand> allRegions,
        DateTimeOffset now,
        PlacementPolicy? policy = null) {
        var rules = policy ?? PlacementPolicy.Default;
        PlacementProposal Stay(PlacementVerdict verdict, string reason) =>
            new(region.RegionId, verdict, region.CurrentHostId, null, 0.0, reason, OperatorApprovalRequired: true);

        var source = hosts.FirstOrDefault(h => string.Equals(h.HostId, region.CurrentHostId, StringComparison.Ordinal));
        if (source == null || !source.Online)
            return Stay(PlacementVerdict.Unknown, "source host is unknown or offline; stay put (no automatic failover)");
        if (source.FreeCores is null || source.FreeMemoryMb is null || source.FreeDiskMb is null || region.Players is null)
            return Stay(PlacementVerdict.Unknown, "missing host telemetry or player count; stay put");

        if (region.IsSingleton)
            return Stay(PlacementVerdict.DoesNotBenefit, "singleton region stays pinned to its host");
        if (region.SharedFileGroup != null && allRegions.Any(other =>
                other.RegionId != region.RegionId
                && string.Equals(other.SharedFileGroup, region.SharedFileGroup, StringComparison.Ordinal)
                && string.Equals(other.CurrentHostId, region.CurrentHostId, StringComparison.Ordinal)
                && !(region.StorageBackedSharedGroup && other.StorageBackedSharedGroup)))
            return Stay(PlacementVerdict.DoesNotBenefit, "co-located with another region sharing " + region.SharedFileGroup);
        if (region.LastMovedAt is { } moved && now - moved < rules.EffectiveCooldown)
            return Stay(PlacementVerdict.DoesNotBenefit, "move cooldown is active");
        if (region.Players.Value > rules.MaxPlayersForMove)
            return Stay(PlacementVerdict.DoesNotBenefit, "players are online in this region");

        var currentScore = Score(source.FreeCores.Value, source.FreeMemoryMb.Value, source.FreeDiskMb.Value);
        MeshHostMetrics? best = null;
        var bestScore = double.NegativeInfinity;

        foreach (var candidate in hosts) {
            if (!candidate.Online || string.Equals(candidate.HostId, region.CurrentHostId, StringComparison.Ordinal)) continue;
            if (candidate.FreeCores is null || candidate.FreeMemoryMb is null || candidate.FreeDiskMb is null) continue;
            if (region.IsGateway && !candidate.HasRelay) continue;
            var postCores = candidate.FreeCores.Value - region.CoresNeeded;
            var postMem = candidate.FreeMemoryMb.Value - region.MemoryMbNeeded;
            var postDisk = candidate.FreeDiskMb.Value - region.DiskMbNeeded;
            if (postCores < rules.MinFreeCoresHeadroom || postMem < rules.MinFreeMemoryHeadroomMb || postDisk < rules.MinFreeDiskHeadroomMb) continue;
            if (region.RequiredPorts.Any(port => candidate.UsedPorts.Contains(port))) continue;
            var score = Score(postCores, postMem, postDisk);
            if (score > bestScore || (score == bestScore && best != null && string.CompareOrdinal(candidate.HostId, best.HostId) < 0)) {
                best = candidate;
                bestScore = score;
            }
        }

        if (best == null)
            return Stay(PlacementVerdict.DoesNotBenefit, "no eligible peer host with sufficient headroom and free ports");
        var delta = bestScore - currentScore;
        if (delta < rules.MinScoreImprovement)
            return new PlacementProposal(region.RegionId, PlacementVerdict.DoesNotBenefit, region.CurrentHostId, null, delta,
                "best peer host does not improve headroom enough", OperatorApprovalRequired: true);
        return new PlacementProposal(region.RegionId, PlacementVerdict.Benefits, region.CurrentHostId, best.HostId, delta,
            $"peer host {best.HostId} has higher headroom (delta {delta:0.00})", OperatorApprovalRequired: true);
    }

    public static IReadOnlyList<PlacementProposal> Plan(
        IReadOnlyList<RegionDemand> regions,
        IReadOnlyList<MeshHostMetrics> hosts,
        DateTimeOffset now,
        PlacementPolicy? policy = null) =>
        [.. regions.OrderBy(r => r.RegionId, StringComparer.Ordinal).Select(r => Evaluate(r, hosts, regions, now, policy))];

    private static double Score(double freeCores, double freeMemMb, double freeDiskMb) =>
        (Math.Min(1.0, Math.Max(0.0, freeCores / 8.0))
         + Math.Min(1.0, Math.Max(0.0, freeMemMb / 8192.0))
         + Math.Min(1.0, Math.Max(0.0, freeDiskMb / 51200.0))) / 3.0;
}

public sealed record RegionMovePlan(
    bool Allowed,
    string RegionId,
    string FromHostId,
    string ToHostId,
    string? Refusal,
    IReadOnlyList<string> Warnings,
    IReadOnlyList<string> Steps,
    bool OperatorApprovalRequired = true);

// Builds an operator-approved runbook for moving one region between hosts (design sec. 2.3).
// Never executes a move automatically.
public static class RegionMovePlanner {
    public static RegionMovePlan Build(
            MeshGroupTopology topology,
            string regionId,
            string targetHostId,
            IReadOnlySet<string>? sharedFileRegions = null) {
        RegionMovePlan Refuse(string fromHost, string reason) =>
            new(false, regionId, fromHost, targetHostId, reason, [], [], OperatorApprovalRequired: true);

        if (!topology.IsMultiHost)
            return Refuse(topology.LocalHostId ?? "", "group is single-host; configure hosts before planning a region move");
        var region = topology.Regions.FirstOrDefault(r => string.Equals(r.Id, regionId, StringComparison.Ordinal));
        if (region == null)
            return Refuse("", "unknown region: " + regionId);
        var fromHost = topology.EffectiveOwner(region) ?? "";
        if (!topology.Hosts.TryGetValue(targetHostId, out var targetHost))
            return Refuse(fromHost, "unknown target host: " + targetHostId);
        if (string.Equals(fromHost, targetHostId, StringComparison.Ordinal))
            return Refuse(fromHost, $"region {regionId} is already hosted on {targetHostId}");
        if (string.IsNullOrEmpty(targetHost.PeerId) && !string.Equals(targetHostId, topology.LocalHostId, StringComparison.Ordinal))
            return Refuse(fromHost, $"target host {targetHostId} has no peer_id configured");
        if (string.Equals(region.Kind, "GATEWAY", StringComparison.OrdinalIgnoreCase)
                && (topology.RelayPort is > 0 || topology.RelayPortAuto)
                && !targetHost.Primary
                && !targetHost.Roles.Contains("relay"))
            return Refuse(fromHost, $"gateway region {regionId} must stay on a host with the relay role");

        var hasTransfers = region.TransferPort != null || topology.Regions.Any(r => r.TransferPort != null);
        var warnings = new List<string>();
        if (string.Equals(region.Id, topology.MainlandRegionId, StringComparison.Ordinal))
            warnings.Add($"moving mainland region {regionId} changes which host owns the version and epoch authority");
        var othersOnSource = topology.Regions.Any(r =>
            !string.Equals(r.Id, region.Id, StringComparison.Ordinal)
            && string.Equals(topology.EffectiveOwner(r), fromHost, StringComparison.Ordinal));
        if (othersOnSource || (sharedFileRegions != null && sharedFileRegions.Contains(regionId)))
            warnings.Add("shared-prefs/ and shared-accounts/ are still host-local until a shared account route exists (audit Phase 7)");
        if (region.Port != null || region.TransferPort != null)
            warnings.Add("loopback tunnels must be resynced on every host after updating the group config");

        var steps = new[] {
            $"Confirm 0 players online in {regionId} (shard_group status --region {regionId}).",
            hasTransfers
                ? $"Save and stop {regionId} on {fromHost} (shard_group stop --region {regionId}), wait until shard_group status --region {regionId} reports stopped and not busy with a completed backup, then stop its transfer agent (shard_group transfer-agent-stop --region {regionId}) so transfers.sqlite checkpoints out of WAL mode."
                : $"Save and stop {regionId} on {fromHost} (shard_group stop --region {regionId}) and wait until shard_group status --region {regionId} reports stopped and not busy with a completed backup.",
            hasTransfers
                ? $"Update regions.{regionId}.host = \"{targetHostId}\" in the group config on all hosts, create the target worktree on {targetHostId} at the same git revision (shard_group setup --region {regionId}), and stop the target transfer agent (shard_group transfer-agent-stop --region {regionId}) before copying data so the host service does not start it with the setup token."
                : $"Update regions.{regionId}.host = \"{targetHostId}\" in the group config on all hosts, then create the target worktree on {targetHostId} at the same git revision (shard_group setup --region {regionId}).",
            hasTransfers
                ? $"Copy {regionId} map saves, a consistent checkpointed copy of transfers.sqlite (including any -wal/-shm files), and the transfer token from {fromHost} into the new {targetHostId} region folder."
                : $"Copy {regionId} map saves from {fromHost} into the new {targetHostId} region folder.",
            hasTransfers
                ? $"Run Civ13.exe --mesh tunnels --sync on all hosts, start the target transfer agent on {targetHostId} (shard_group transfer-agent-start --region {regionId}) and confirm it is running, then run shard_group enrol --region {regionId} and shard_group config-apply."
                : $"Run Civ13.exe --mesh tunnels --sync on all hosts, then run shard_group config-apply.",
            $"Start {regionId} on {targetHostId} (shard_group start --region {regionId}).",
        };
        return new RegionMovePlan(true, regionId, fromHost, targetHostId, null, warnings, steps, OperatorApprovalRequired: true);
    }
}

