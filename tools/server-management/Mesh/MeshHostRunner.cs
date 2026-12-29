using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Civ13.ServerManagement.Manager;

namespace Civ13.ServerManagement.Mesh;

// Maps region ids and transfer store paths to owning host ids and mesh peer ids.
public sealed record MeshRegionMap(
    string LocalHostId,
    IReadOnlyDictionary<string, string> RegionHosts,
    IReadOnlyDictionary<string, string>? HostPeers = null,
    IReadOnlyDictionary<string, string>? StoreRegions = null,
    IReadOnlyDictionary<string, string>? AgentUrlRegions = null) {

    public (bool IsRemote, string? HostId, string? PeerId) ResolveRegion(string? region) {
        if (region == null || !RegionHosts.TryGetValue(region, out var hostId) || string.IsNullOrEmpty(hostId))
            return (false, LocalHostId, null);
        if (string.Equals(hostId, LocalHostId, StringComparison.Ordinal))
            return (false, hostId, null);
        string? peerId = HostPeers != null && HostPeers.TryGetValue(hostId, out var peer) && !string.IsNullOrEmpty(peer) ? peer : null;
        return (true, hostId, peerId);
    }

    public string? RegionForStore(string storePath) {
        if (StoreRegions == null || string.IsNullOrWhiteSpace(storePath)) return null;
        var comparison = OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
        var normalized = NormalizePath(storePath);
        foreach (var (path, region) in StoreRegions) {
            if (string.Equals(NormalizePath(path), normalized, comparison)) return region;
        }
        return null;
    }

    public string? RegionForAgentUrl(string url) {
        if (AgentUrlRegions == null || string.IsNullOrWhiteSpace(url)) return null;
        var normalized = url.Trim().TrimEnd('/');
        foreach (var (key, region) in AgentUrlRegions) {
            if (string.Equals(key.Trim().TrimEnd('/'), normalized, StringComparison.OrdinalIgnoreCase)) return region;
        }
        return null;
    }

    private static string NormalizePath(string path) {
        try { return Path.GetFullPath(path); }
        catch (Exception e) when (e is ArgumentException or NotSupportedException or PathTooLongException) { return path; }
    }
}

// IHostRunner that routes local regions directly to the inner runner and remote regions over rigmesh
// (bsm.invoke) after checking MeshActionPolicy. Remote calls never carry filesystem paths and always fail closed.
public sealed class MeshHostRunner(IHostRunner local, IMeshClient mesh, MeshRegionMap map, IReadOnlySet<string> grantedScopes) : IHostRunner {
    public Task<HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) {
        if (script == Scripts.Transfer) return RunTransfer(args, limit, ct);
        if (script is Scripts.Group or Scripts.Gaia) return RunScript(script, args, limit, ct);
        return local.Run(script, args, limit, ct);
    }

    private Task<HostReply> RunScript(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) {
        var logical = StripLeadingConfig(args);
        var region = ExtractOption(logical, "--region");
        var (isRemote, hostId, peerId) = map.ResolveRegion(region);
        if (!isRemote) return local.Run(script, args, limit, ct);
        if (peerId == null) return Task.FromResult(new HostReply(-1, null, "no mesh peer configured for host " + hostId, false));
        return InvokeRemote(peerId, hostId!, script, region, logical, limit, confirmed: false, receiptId: null, ct);
    }

    private Task<HostReply> RunTransfer(IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) {
        var storePath = ExtractOption(args, "--store");
        var region = storePath != null ? map.RegionForStore(storePath) : null;
        var (isRemote, hostId, peerId) = map.ResolveRegion(region);
        if (!isRemote) return local.Run(Scripts.Transfer, args, limit, ct);
        if (peerId == null) return Task.FromResult(new HostReply(-1, null, "no mesh peer configured for host " + hostId, false));
        var logical = new List<string>();
        for (var i = 0; i < args.Count; i++) {
            if (args[i] == "--store") {
                if (i + 1 >= args.Count)
                    return Task.FromResult(new HostReply(-1, null, "missing value for --store", false));
                i++;
                continue;
            }
            if (args[i] == "--peer-store") {
                if (i + 1 >= args.Count)
                    return Task.FromResult(new HostReply(-1, null, "missing value for --peer-store", false));
                var peerStore = args[++i];
                var peerRegion = map.RegionForStore(peerStore);
                if (peerRegion == null)
                    return Task.FromResult(new HostReply(-1, null, "cannot map --peer-store to a region id for remote call", false));
                logical.Add("--peer");
                logical.Add(peerRegion);
                continue;
            }
            if (args[i] == "--peer-url") {
                if (i + 1 >= args.Count)
                    return Task.FromResult(new HostReply(-1, null, "missing value for --peer-url", false));
                var peerUrl = args[++i];
                var peerRegion = map.RegionForAgentUrl(peerUrl);
                if (peerRegion == null)
                    return Task.FromResult(new HostReply(-1, null, "cannot map --peer-url to a region id for remote call", false));
                logical.Add("--peer");
                logical.Add(peerRegion);
                continue;
            }
            if (args[i] == "--peer-token-file") {
                if (i + 1 >= args.Count)
                    return Task.FromResult(new HostReply(-1, null, "missing value for --peer-token-file", false));
                i++;
                continue;
            }
            logical.Add(args[i]);
        }
        return InvokeRemote(peerId, hostId!, Scripts.Transfer, region, logical, limit, confirmed: false, receiptId: null, ct);
    }

    public async Task<HostReply> InvokeRemote(string peerId, string hostId, string script, string? region,
            IReadOnlyList<string> logicalArgs, TimeSpan limit, bool confirmed = false, string? receiptId = null, CancellationToken ct = default) {
        if (string.IsNullOrEmpty(peerId) || !MeshActionPolicy.PeerId.IsMatch(peerId))
            return new HostReply(-1, null, "refused: invalid peer id", false);
        var verdict = MeshActionPolicy.Authorize(script, region, logicalArgs, grantedScopes, confirmed, receiptId);
        if (!verdict.Allowed)
            return new HostReply(-1, null, "refused: " + verdict.Refusal, false);

        var argArray = new JsonArray();
        foreach (var arg in logicalArgs) argArray.Add(arg);
        var fields = new JsonObject {
            ["peer"] = peerId,
            ["host"] = hostId,
            ["script"] = script,
            ["args"] = argArray,
            ["timeout_ms"] = (int)Math.Clamp(limit.TotalMilliseconds, 1000, MeshActionPolicy.MaxInvokeTimeoutMs),
        };
        if (region != null) fields["region"] = region;
        if (confirmed) {
            fields["confirmed"] = true;
            if (receiptId != null) fields["receipt_id"] = receiptId;
        }

        MeshReply reply;
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(ct);
        deadline.CancelAfter(limit);
        try {
            reply = await mesh.Request("bsm.invoke", fields, ct: deadline.Token);
        } catch (OperationCanceledException) when (!ct.IsCancellationRequested) {
            return new HostReply(-1, null, "remote invoke did not reply within " + limit.TotalSeconds.ToString("0.#") + " seconds; it may have run", true);
        } catch (TimeoutException e) {
            return new HostReply(-1, null, e.Message, true);
        } catch (Exception e) when (e is IOException or SocketException or InvalidDataException or ObjectDisposedException or InvalidOperationException) {
            return new HostReply(-1, null, e.Message, false);
        }

        var timedOut = reply.Header["timed_out"] is JsonValue t && t.TryGetValue<bool>(out var tb) && tb;
        if (!reply.Ok)
            return new HostReply(-1, null, reply.Error ?? "mesh invoke failed", timedOut);
        if (reply.Header["exit"] is not JsonValue exitVal || !exitVal.TryGetValue<int>(out var exit))
            return new HostReply(-1, null, "mesh invoke reply missing integer exit code", timedOut);
        var stderr = reply.Text("stderr") ?? "";
        JsonElement? json = null;
        if (reply.Text("control_line") is { } controlLine) {
            json = HostRunner.ParseControl(controlLine);
        } else if (reply.Header["result"] is JsonObject obj) {
            using var doc = JsonDocument.Parse(obj.ToJsonString());
            json = doc.RootElement.Clone();
        } else if (reply.Payload.Length > 0) {
            json = HostRunner.ParseControl(Encoding.UTF8.GetString(reply.Payload));
        }
        return new HostReply(timedOut ? -1 : exit, json, stderr, timedOut);
    }

    private static IReadOnlyList<string> StripLeadingConfig(IReadOnlyList<string> args) {
        if (args.Count >= 2 && args[0] == "--config") return [.. args.Skip(2)];
        return args;
    }

    private static string? ExtractOption(IReadOnlyList<string> args, string option) {
        for (var i = 0; i < args.Count - 1; i++)
            if (args[i] == option) return args[i + 1];
        return null;
    }
}
