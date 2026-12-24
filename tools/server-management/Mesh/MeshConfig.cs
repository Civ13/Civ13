using System.Text.Json;

namespace Civ13.ServerManagement.Mesh;

public sealed record MeshHostEntry(
    string HostId,
    bool Primary,
    string? PeerId,
    string? PublicHost,
    int? DoormanPort,
    IReadOnlySet<string> Roles);

public sealed record MeshRegionEntry(
    string Id,
    string? HostId,
    int? Port,
    int? TransferPort,
    string? Kind);

public sealed record MeshTunnelSpec(
    string Purpose,
    string RegionId,
    string HostId,
    string PeerId,
    int LocalPort,
    int RemotePort);

// Parsed multi-host topology from a Civ13 group config (optional host_id, hosts, and per-region host).
// Single-host configs (no hosts map and no per-region host) leave IsMultiHost false with zero tunnels.
public sealed record MeshGroupTopology(
    string? LocalHostId,
    string? PrimaryHostId,
    IReadOnlyDictionary<string, MeshHostEntry> Hosts,
    IReadOnlyList<MeshRegionEntry> Regions,
    int? RelayPort = null,
    int? RelayControlPort = null,
    string? GateRegionId = null,
    string? MainlandRegionId = null,
    bool RelayPortAuto = false) {

    public bool IsMultiHost => Hosts.Count > 0 || Regions.Any(r => r.HostId != null);

    public string? EffectiveOwner(MeshRegionEntry region) => region.HostId ?? PrimaryHostId ?? LocalHostId;

    public string? RelayOwnerHostId() {
        if (RelayPort is not > 0 && !RelayPortAuto) return null;
        var explicitRelay = Hosts.Values
            .Where(h => h.Roles.Contains("relay"))
            .OrderBy(h => h.HostId, StringComparer.Ordinal)
            .FirstOrDefault();
        if (explicitRelay != null) return explicitRelay.HostId;
        if (PrimaryHostId != null) return PrimaryHostId;
        var targetId = GateRegionId ?? MainlandRegionId;
        if (targetId == null) return null;
        var region = Regions.FirstOrDefault(r => string.Equals(r.Id, targetId, StringComparison.Ordinal));
        return region != null ? EffectiveOwner(region) : null;
    }

    public bool IsRemote(MeshRegionEntry region) =>
        IsMultiHost && LocalHostId != null
        && EffectiveOwner(region) is { } owner
        && !string.Equals(owner, LocalHostId, StringComparison.Ordinal);

    public bool HasRemoteRegions => Regions.Any(IsRemote);

    public IReadOnlySet<string> LocalRegionIds() {
        var ids = new HashSet<string>(StringComparer.Ordinal);
        foreach (var region in Regions) {
            if (!IsRemote(region)) ids.Add(region.Id);
        }
        return ids;
    }

    public MeshRegionMap ToRegionMap(IReadOnlyDictionary<string, string>? transferStores = null,
            IReadOnlyDictionary<string, Manager.TransferAgentEndpoint>? transferAgents = null) {
        var regionHosts = new Dictionary<string, string>(StringComparer.Ordinal);
        Dictionary<string, string>? agentUrlRegions = null;
        foreach (var region in Regions) {
            if (EffectiveOwner(region) is { Length: > 0 } owner)
                regionHosts[region.Id] = owner;
            if (region.TransferPort is >= 1024 and <= 65535 and var transferPort) {
                agentUrlRegions ??= new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                agentUrlRegions[$"http://127.0.0.1:{transferPort}"] = region.Id;
            }
        }
        if (transferAgents is { Count: > 0 }) {
            foreach (var (regionId, endpoint) in transferAgents) {
                if (!string.IsNullOrWhiteSpace(regionId) && !string.IsNullOrWhiteSpace(endpoint.Url)) {
                    agentUrlRegions ??= new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                    agentUrlRegions[endpoint.Url.Trim().TrimEnd('/')] = regionId;
                }
            }
        }
        var hostPeers = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var (hostId, entry) in Hosts) {
            if (!string.IsNullOrEmpty(entry.PeerId))
                hostPeers[hostId] = entry.PeerId;
        }
        Dictionary<string, string>? storeRegions = null;
        if (transferStores is { Count: > 0 }) {
            storeRegions = new Dictionary<string, string>(OperatingSystem.IsWindows() ? StringComparer.OrdinalIgnoreCase : StringComparer.Ordinal);
            foreach (var (regionId, storePath) in transferStores) {
                if (!string.IsNullOrWhiteSpace(storePath) && !string.IsNullOrWhiteSpace(regionId))
                    storeRegions[storePath] = regionId;
            }
        }
        return new MeshRegionMap(LocalHostId ?? "", regionHosts, hostPeers, storeRegions, agentUrlRegions);
    }

    public IReadOnlyList<MeshTunnelSpec> RequiredTunnels(out IReadOnlyList<string> problems) {
        var issues = new List<string>();
        if (!IsMultiHost || LocalHostId == null) {
            problems = issues;
            return [];
        }

        // Check group-wide port uniqueness across all regions, host doorman ports, and group relay ports.
        var portOwners = new Dictionary<int, string>();
        var duplicatePorts = new HashSet<int>();
        void ClaimPort(int? port, string owner) {
            if (port is not (>= 1024 and <= 65535)) return;
            var p = port.Value;
            if (portOwners.TryGetValue(p, out var existing)) {
                duplicatePorts.Add(p);
                issues.Add($"duplicate port {p} claimed by {existing} and {owner}");
            } else {
                portOwners[p] = owner;
            }
        }
        foreach (var region in Regions) {
            ClaimPort(region.Port, $"region {region.Id} game port");
            ClaimPort(region.TransferPort, $"region {region.Id} transfer port");
        }
        foreach (var host in Hosts.Values.OrderBy(h => h.HostId, StringComparer.Ordinal)) {
            ClaimPort(host.DoormanPort, $"host {host.HostId} doorman port");
        }
        if (RelayPort is >= 1024 and <= 65535) {
            ClaimPort(RelayPort, "group relay port");
            ClaimPort(RelayControlPort, "group relay control port");
        }

        var tunnels = new List<MeshTunnelSpec>();
        foreach (var region in Regions) {
            if (!IsRemote(region)) continue;
            var owner = EffectiveOwner(region)!;
            if (!Hosts.TryGetValue(owner, out var host) || string.IsNullOrEmpty(host.PeerId)) {
                issues.Add($"remote region {region.Id} on host {owner} has no peer_id configured");
                continue;
            }
            if (region.Port is >= 1024 and <= 65535 and var gamePort && !duplicatePorts.Contains(gamePort))
                tunnels.Add(new MeshTunnelSpec("game", region.Id, owner, host.PeerId, gamePort, gamePort));
            if (region.TransferPort is >= 1024 and <= 65535 and var transferPort && !duplicatePorts.Contains(transferPort))
                tunnels.Add(new MeshTunnelSpec("transfer", region.Id, owner, host.PeerId, transferPort, transferPort));
        }
        foreach (var host in Hosts.Values.OrderBy(h => h.HostId, StringComparer.Ordinal)) {
            if (string.Equals(host.HostId, LocalHostId, StringComparison.Ordinal)) continue;
            if (host.DoormanPort is not (>= 1024 and <= 65535 and var doormanPort)) continue;
            if (string.IsNullOrEmpty(host.PeerId)) {
                issues.Add($"remote host {host.HostId} has no peer_id configured for doorman port {doormanPort}");
                continue;
            }
            if (!duplicatePorts.Contains(doormanPort))
                tunnels.Add(new MeshTunnelSpec("doorman", host.HostId, host.HostId, host.PeerId, doormanPort, doormanPort));
        }
        if (RelayPortAuto && RelayOwnerHostId() is { } autoOwner
                && !string.Equals(autoOwner, LocalHostId, StringComparison.Ordinal)) {
            issues.Add("group relay_port is 'auto' (not yet allocated); run shard_group setup or status to allocate before syncing relay_control tunnel");
        } else if (RelayPort is > 0 && RelayControlPort is >= 1024 and <= 65535 and var ctrlPort
                && RelayOwnerHostId() is { } relayOwner
                && !string.Equals(relayOwner, LocalHostId, StringComparison.Ordinal)) {
            if (!Hosts.TryGetValue(relayOwner, out var relayHost) || string.IsNullOrEmpty(relayHost.PeerId)) {
                issues.Add($"remote relay host {relayOwner} has no peer_id configured for relay control port {ctrlPort}");
            } else if (!duplicatePorts.Contains(ctrlPort)) {
                tunnels.Add(new MeshTunnelSpec("relay_control", "relay", relayOwner, relayHost.PeerId, ctrlPort, ctrlPort));
            }
        }

        problems = issues;
        return [.. tunnels
            .OrderBy(t => t.HostId, StringComparer.Ordinal)
            .ThenBy(t => t.RegionId, StringComparer.Ordinal)
            .ThenBy(t => t.Purpose, StringComparer.Ordinal)
            .ThenBy(t => t.LocalPort)];
    }
}

public static class MeshConfig {
    public static MeshGroupTopology ReadGroupFile(string path, string? envHostId = null) =>
        ParseGroupJson(File.ReadAllText(path), envHostId ?? Environment.GetEnvironmentVariable("CIV13_HOST_ID"));

    public static MeshGroupTopology ParseGroupJson(string json, string? envHostId = null) {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        if (root.ValueKind != JsonValueKind.Object)
            throw new InvalidDataException("Group config must be a JSON object.");

        var rawHostId = !string.IsNullOrWhiteSpace(envHostId) ? envHostId.Trim() : Str(root, "host_id");
        if (rawHostId != null && !MeshActionPolicy.PeerId.IsMatch(rawHostId))
            throw new InvalidDataException("Invalid host_id in group config.");

        var hosts = new Dictionary<string, MeshHostEntry>(StringComparer.Ordinal);
        string? primaryHostId = null;
        if (root.TryGetProperty("hosts", out var hostsJson) && hostsJson.ValueKind != JsonValueKind.Null) {
            if (hostsJson.ValueKind != JsonValueKind.Object)
                throw new InvalidDataException("Group config hosts must be an object.");
            foreach (var prop in hostsJson.EnumerateObject()) {
                var hostId = prop.Name;
                if (!MeshActionPolicy.PeerId.IsMatch(hostId))
                    throw new InvalidDataException("Invalid host id in group config: " + hostId);
                if (prop.Value.ValueKind != JsonValueKind.Object)
                    throw new InvalidDataException($"Host entry {hostId} must be an object.");
                var entry = prop.Value;
                var primary = entry.TryGetProperty("primary", out var p) && p.ValueKind == JsonValueKind.True;
                if (primary) {
                    if (primaryHostId != null)
                        throw new InvalidDataException($"Group config marks multiple primary hosts: {primaryHostId} and {hostId}.");
                    primaryHostId = hostId;
                }
                var peerId = Str(entry, "peer_id");
                if (peerId != null && !MeshActionPolicy.PeerId.IsMatch(peerId))
                    throw new InvalidDataException($"Invalid peer_id for host {hostId}.");
                var publicHost = Str(entry, "public_host");
                if (publicHost != null && publicHost.Any(c => char.IsWhiteSpace(c) || char.IsControl(c)))
                    throw new InvalidDataException($"Invalid public_host for host {hostId}.");
                var doormanPort = Port(entry, "doorman_port", $"host {hostId} doorman_port");
                var roles = new HashSet<string>(StringComparer.Ordinal);
                if (entry.TryGetProperty("roles", out var rolesJson) && rolesJson.ValueKind != JsonValueKind.Null) {
                    if (rolesJson.ValueKind != JsonValueKind.Array)
                        throw new InvalidDataException($"Host {hostId} roles must be an array.");
                    foreach (var role in rolesJson.EnumerateArray()) {
                        if (role.ValueKind != JsonValueKind.String || string.IsNullOrWhiteSpace(role.GetString()))
                            throw new InvalidDataException($"Host {hostId} roles must contain non-empty strings.");
                        roles.Add(role.GetString()!);
                    }
                }
                hosts[hostId] = new MeshHostEntry(hostId, primary, peerId, publicHost, doormanPort, roles);
            }
        }

        var regions = new List<MeshRegionEntry>();
        if (root.TryGetProperty("regions", out var regionsJson) && regionsJson.ValueKind != JsonValueKind.Null) {
            if (regionsJson.ValueKind != JsonValueKind.Array)
                throw new InvalidDataException("Group config regions must be an array.");
            foreach (var entry in regionsJson.EnumerateArray()) {
                if (entry.ValueKind != JsonValueKind.Object) continue;
                var id = Str(entry, "id");
                if (id == null || !MeshActionPolicy.RegionId.IsMatch(id)) continue;
                var owner = Str(entry, "host");
                if (owner != null) {
                    if (!MeshActionPolicy.PeerId.IsMatch(owner))
                        throw new InvalidDataException($"Invalid host id for region {id}: {owner}");
                    if (hosts.Count > 0 && !hosts.ContainsKey(owner))
                        throw new InvalidDataException($"Region {id} references unknown host {owner}.");
                }
                var port = Port(entry, "port", $"region {id} port");
                var transferPort = Port(entry, "transfer_port", $"region {id} transfer_port");
                var kind = Str(entry, "kind");
                regions.Add(new MeshRegionEntry(id, owner, port, transferPort, kind));
            }
        }

        var mainlandRegionId = Str(root, "mainland") ?? (regions.Count > 0 ? regions[0].Id : null);
        int? relayPort = null;
        var relayPortAuto = false;
        if (root.TryGetProperty("relay_port", out var relayJson) && relayJson.ValueKind != JsonValueKind.Null) {
            if (relayJson.ValueKind == JsonValueKind.String && string.Equals(relayJson.GetString(), "auto", StringComparison.Ordinal)) {
                relayPortAuto = true;
            } else if (relayJson.ValueKind != JsonValueKind.Number || !relayJson.TryGetInt32(out var rp) || (rp != 0 && rp is < 1024 or > 65535)) {
                throw new InvalidDataException("relay_port must be 0, 'auto', or a port from 1024 to 65535.");
            } else {
                relayPort = rp;
            }
        }
        int? relayControlPort = null;
        string? gateRegionId = null;
        if (relayPort is > 0) {
            relayControlPort = Port(root, "relay_control_port", "relay_control_port");
            if (relayControlPort == null) {
                if (relayPort.Value + 1 > 65535)
                    throw new InvalidDataException("relay_control_port must be a port from 1024 to 65535.");
                relayControlPort = relayPort.Value + 1;
            }
            gateRegionId = Str(root, "gate") ?? mainlandRegionId;
        } else if (relayPortAuto) {
            gateRegionId = Str(root, "gate") ?? mainlandRegionId;
        }

        return new MeshGroupTopology(rawHostId, primaryHostId, hosts, regions, relayPort, relayControlPort, gateRegionId, mainlandRegionId, relayPortAuto);
    }

    private static string? Str(JsonElement obj, string name) =>
        obj.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String && value.GetString() is { Length: > 0 } text
            ? text : null;

    private static int? Port(JsonElement obj, string name, string label) {
        if (!obj.TryGetProperty(name, out var value) || value.ValueKind == JsonValueKind.Null) return null;
        if (value.ValueKind != JsonValueKind.Number || !value.TryGetInt32(out var port) || port is < 1024 or > 65535)
            throw new InvalidDataException($"{label} must be a port from 1024 to 65535.");
        return port;
    }
}
