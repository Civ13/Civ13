using System.ComponentModel;
using System.Diagnostics;
using System.Text.Json;

namespace Civ13.ServerManagement.Manager;

// Runs host scripts with a hard limit. Only kills its own child on timeout; no tasklist, taskkill or WMI.
public sealed class HostRunner(IReadOnlyDictionary<string, string> scriptPaths, string python = "python") : IHostRunner {
    private static readonly TimeSpan DrainLimit = TimeSpan.FromSeconds(10);

    public async Task<HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) {
        if (!scriptPaths.TryGetValue(script, out var path)) return new HostReply(-1, null, "unknown script " + script, false);
        var psi = new ProcessStartInfo(python) { RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false, CreateNoWindow = true };
        foreach (var a in new[] { "-I", "-B", path }.Concat(args)) psi.ArgumentList.Add(a);
        using var p = Process.Start(psi) ?? throw new InvalidOperationException("could not start " + python);
        var outTask = p.StandardOutput.ReadToEndAsync(CancellationToken.None);
        var errTask = p.StandardError.ReadToEndAsync(CancellationToken.None);
        ObserveFault(outTask);
        ObserveFault(errTask);
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        cts.CancelAfter(limit);
        var timedOut = false;
        try { await p.WaitForExitAsync(cts.Token); }
        catch (OperationCanceledException) {
            timedOut = !ct.IsCancellationRequested;
            // Only the direct child: a world or worker it started must not be cut down with it. The caller
            // records a timeout as an escalation, since the action may be half done.
            try { p.Kill(entireProcessTree: false); }
            catch (Exception e) when (e is InvalidOperationException or Win32Exception or NotSupportedException) { }
            try { await p.WaitForExitAsync(CancellationToken.None).WaitAsync(DrainLimit, CancellationToken.None); }
            catch (Exception) { }
            if (!timedOut) throw;
        }
        // Keep any completed stream even when a detached child still holds stdout or stderr open.
        try { await Task.WhenAll(outTask, errTask).WaitAsync(DrainLimit, CancellationToken.None); }
        catch (TimeoutException) { }
        var stdout = outTask.IsCompletedSuccessfully ? outTask.Result : "";
        var stderr = errTask.IsCompletedSuccessfully ? errTask.Result : "";
        return new HostReply(timedOut ? -1 : p.ExitCode, ParseControl(stdout), stderr, timedOut);
    }

    private static void ObserveFault(Task task) =>
        _ = task.ContinueWith(static t => _ = t.Exception, CancellationToken.None,
            TaskContinuationOptions.OnlyOnFaulted | TaskContinuationOptions.ExecuteSynchronously, TaskScheduler.Default);

    // The control line is the last stdout line starting with "{".
    public static JsonElement? ParseControl(string stdout) {
        foreach (var line in stdout.Split('\n').Reverse()) {
            var t = line.Trim();
            if (!t.StartsWith('{')) continue;
            try {
                using var doc = JsonDocument.Parse(t);
                if (doc.RootElement.ValueKind == JsonValueKind.Object) return doc.RootElement.Clone();
            } catch (JsonException) { }
        }
        return null;
    }
}
