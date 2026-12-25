using System.Text.Json;
using Civ13.ServerManagement.Manager;
using Civ13.ServerManagement.Mesh;

namespace Civ13.Launcher;

// Civ13.exe --mesh-serve [--once] [--read-only] [--root <absolute folder>]: headless executor for remote
// rigmesh control actions (design D5). Cross-OS: runs on Linux and Windows without WinForms or WMI.
// It polls the local rigmesh node over 127.0.0.1 (bsm.next), enforces MeshActionPolicy and local region
// ownership, executes authorized actions through LocalHostRunner, and replies over bsm.reply.
// Exit 0 ran, 1 poll/delivery error in --once mode, 2 not configured or invalid topology, 3 local node not running.
public static class MeshServeCommand {
    public const string Option = "--mesh-serve";

    public static (bool Once, string? Root, bool ReadOnly) Parse(string[] args) {
        if (args.Length == 0 || args[0] != Option) throw new ArgumentException("Not a --mesh-serve command.");
        var once = false;
        var readOnly = false;
        string? root = null;
        for (var index = 1; index < args.Length; index++) {
            if (args[index] == "--once" && !once) once = true;
            else if (args[index] == "--read-only" && !readOnly) readOnly = true;
            else if (args[index] == "--root" && root == null && index + 1 < args.Length) {
                root = args[++index];
                if (!Path.IsPathFullyQualified(root)) throw new ArgumentException("--root takes an absolute folder.");
            } else throw new ArgumentException("--mesh-serve takes only --once, --read-only and --root <absolute folder>.");
        }
        return (once, root, readOnly);
    }

    // Reads the region ids owned by this host from the group config. Distinguishes a valid empty owned set
    // (returns true with an empty non-null set) from a failed topology load or region-less group (returns false).
    public static bool TryLocalRegions(string groupConfigPath, out IReadOnlySet<string>? regions, out string? error) {
        try {
            var topology = MeshConfig.ReadGroupFile(groupConfigPath);
            if (topology.Regions.Count == 0) {
                regions = null;
                error = "group config defines no regions";
                return false;
            }
            regions = topology.LocalRegionIds();
            error = null;
            return true;
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or JsonException) {
            regions = null;
            error = e.Message;
            return false;
        }
    }

    // Convenience wrapper returning null when ownership could not be established.
    public static IReadOnlySet<string>? LocalRegions(string groupConfigPath) =>
        TryLocalRegions(groupConfigPath, out var regions, out _) ? regions : null;

    public static async Task<int> Run(string[] args, TextWriter output, CancellationToken cancel,
            Func<string, IMeshClient?>? connect = null,
            Func<HostControl, IHostRunner>? runnerFactory = null,
            TimeSpan? pollWait = null) {
        var (once, explicitRoot, readOnly) = Parse(args);
        var root = explicitRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13");
        HostProfile? host;
        try {
            host = LocalHosting.Load(root);
        } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or JsonException) {
            output.WriteLine("Mesh serve: could not read host.json: " + e.Message);
            return 2;
        }
        if (host?.Control is not { Group: not null } control) {
            output.WriteLine("Mesh serve: no host.json with control.group in " + root + ". Set up a region group first.");
            return 2;
        }
        if (host.MeshProblem != null) {
            output.WriteLine("Mesh serve: host.json mesh problem: " + host.MeshProblem);
            return 2;
        }
        if (host.Mesh is not { Enabled: true }) {
            output.WriteLine("Mesh serve: host.json mesh is not enabled in " + root + ".");
            return 2;
        }
        if (!TryLocalRegions(control.Group.Config, out var localRegions, out var topologyError) || localRegions == null) {
            output.WriteLine("Mesh serve: could not establish local region ownership: " + (topologyError ?? "unknown error"));
            return 2;
        }

        var stateDir = LocalMesh.StateDir(root);
        var wait = pollWait ?? TimeSpan.FromSeconds(15);
        IMeshClient? client;
        if (connect != null) {
            client = connect(stateDir);
            if (client == null) {
                output.WriteLine("Mesh serve: local rigmesh node is not running in " + stateDir + ".");
                return 3;
            }
        } else {
            if (MeshIpcInfo.Read(stateDir, out var problem) is null) {
                output.WriteLine("Mesh serve: " + (problem ?? "local rigmesh node is not running") + " (" + stateDir + ").");
                return 3;
            }
            client = new DynamicMeshClient(stateDir, wait + TimeSpan.FromSeconds(10));
        }

        var paths = ManagerPaths.From(control);
        var runner = runnerFactory != null ? runnerFactory(control) : new LocalHostRunner(HostScripts.From(control));
        var allowedScopes = readOnly
            ? new HashSet<string>(StringComparer.Ordinal) { MeshScopes.Observe }
            : MeshScopes.All;
        var worker = new MeshActionWorker(client, runner, paths, allowedScopes, localRegions, wait);

        void Report(MeshWorkOutcome outcome) {
            if (outcome.Kind == MeshWorkKind.Idle && !once) return;
            output.WriteLine(outcome.Kind switch {
                MeshWorkKind.Idle => "Mesh serve: idle.",
                MeshWorkKind.Handled => $"Mesh serve: handled {outcome.RequestId} ({outcome.Detail}, exit {outcome.Exit}{(outcome.TimedOut ? ", timed out" : "")}).",
                MeshWorkKind.Refused => $"Mesh serve: refused {outcome.RequestId}: {outcome.Detail}.",
                _ => "Mesh serve: error: " + outcome.Detail,
            });
        }

        if (once) {
            var outcome = await worker.StepOnce(cancel);
            Report(outcome);
            return outcome.Kind == MeshWorkKind.Error ? 1 : 0;
        }
        output.WriteLine($"Mesh serve: polling {stateDir} ({(readOnly ? "observe only" : "observe/lifecycle/control")}).");
        await worker.RunAsync(cancel, Report);
        return 0;
    }
}
