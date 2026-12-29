using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.Json.Nodes;
using Civ13.ServerManagement.Manager;
using Civ13.ServerManagement.Manager.Cli;

return await CliApplication.RunAsync(args, Console.Out, Console.Error);

namespace Civ13.ServerManagement.Manager.Cli {
    public static class CliApplication {
        public static async Task<int> RunAsync(
                IReadOnlyList<string> args,
                TextWriter stdout,
                TextWriter stderr,
                IHostRunner? injectedRunner = null,
                IClock? injectedClock = null,
                IStatusPushTransport? injectedPushTransport = null,
                CancellationToken externalCt = default) {
            CliOptions options;
            try {
                options = CliArgs.Parse(args);
            } catch (CliUsageException e) {
                if (e.IsHelp) {
                    stdout.WriteLine(e.Message);
                    return 0;
                }
                stderr.WriteLine(e.Message);
                return 2;
            }

            var clock = injectedClock ?? new SystemClock();

            try {
                switch (options.Subcommand) {
                    case "journal": {
                        var json = MultiGroupCoordinator.ReadJournalJson(options.ConfigPath, options.GameSlug, options.TailLines);
                        WriteJson(stdout, json);
                        return 0;
                    }
                    case "ack": {
                        var (target, region) = MultiGroupCoordinator.QueueAckCommand(
                            options.ConfigPath, options.GameSlug, options.Region, options.Finding!, options.Since!.Value);
                        WriteJson(stdout, new JsonObject {
                            ["schema"] = 1,
                            ["ok"] = true,
                            ["cmd"] = "ack",
                            ["queued"] = true,
                            ["game"] = target.GameSlug,
                            ["group"] = target.GroupId,
                            ["region"] = region,
                            ["finding"] = options.Finding,
                        });
                        return 0;
                    }
                    case "pause":
                    case "resume": {
                        var targets = MultiGroupCoordinator.QueuePauseOrResumeCommand(
                            options.ConfigPath, options.Subcommand, options.AlsoCompanions, options.GameSlug);
                        WriteJson(stdout, new JsonObject {
                            ["schema"] = 1,
                            ["ok"] = true,
                            ["cmd"] = options.Subcommand,
                            ["queued"] = true,
                            ["groups_queued"] = targets.Count,
                        });
                        return 0;
                    }
                    case "status": {
                        var runner = ResolveOptionalRunner(options, injectedRunner);
                        var status = await MultiGroupCoordinator.BuildStatusAsync(
                            options.ConfigPath,
                            runner,
                            clock,
                            includeCompanions: options.AlsoCompanions,
                            ct: externalCt);
                        WriteJson(stdout, status);
                        return 0;
                    }
                    case "games":
                    case "game-on":
                    case "game-off":
                    case "check-update": {
                        var runner = injectedRunner ?? new BoundedHostRunner(
                            HostScriptPaths.Resolve(options.ConfigPath, options.ShardGroupPath, options.PythonExe));
                        return await RunDelegatedHostActionAsync(options, runner, stdout, externalCt);
                    }
                    case "tick": {
                        var runner = injectedRunner ?? new BoundedHostRunner(
                            HostScriptPaths.Resolve(options.ConfigPath, options.ShardGroupPath, options.PythonExe));
                        using var ownedTransport = injectedPushTransport == null && options.StatusPushUrl != null
                            ? new HttpStatusPushTransport()
                            : null;
                        var pusher = options.StatusPushUrl != null
                            ? new EdgeStatusPusher(
                                options.StatusPushUrl,
                                options.StatusTokenFile!,
                                options.StatusPushMethod ?? HttpMethod.Put,
                                injectedPushTransport ?? ownedTransport!,
                                clock)
                            : null;

                        using var coordinator = MultiGroupCoordinator.TryOpen(options.ConfigPath, runner, clock, options.AlsoCompanions);
                        if (coordinator == null) {
                            stderr.WriteLine("Another manager holds manager.lock for this group.");
                            return 3;
                        }

                        var report = await coordinator.TickAsync(externalCt);
                        var json = MultiGroupCoordinator.SerializeTickReport(report);
                        if (pusher != null) {
                            var publicStatus = await coordinator.BuildPublicEdgeStatusAsync(externalCt);
                            var pushResult = await pusher.PushAsync(publicStatus, externalCt);
                            json["status_push"] = new JsonObject {
                                ["ok"] = pushResult.Ok,
                                ["status_code"] = pushResult.StatusCode,
                                ["error"] = pushResult.Error,
                            };
                        }
                        WriteJson(stdout, json);
                        return 0;
                    }
                    case "daemon": {
                        var runner = injectedRunner ?? new BoundedHostRunner(
                            HostScriptPaths.Resolve(options.ConfigPath, options.ShardGroupPath, options.PythonExe));
                        return await RunDaemonAsync(options, runner, clock, injectedPushTransport, stdout, stderr, externalCt);
                    }
                    default:
                        stderr.WriteLine($"Unsupported subcommand '{options.Subcommand}'.");
                        return 2;
                }
            } catch (Exception e) when (e is ArgumentException or FileNotFoundException or InvalidDataException or JsonException) {
                stderr.WriteLine("Validation error: " + PayloadSanitizer.RedactText(e.Message, 300));
                return 2;
            }
        }

        private static IHostRunner? ResolveOptionalRunner(CliOptions options, IHostRunner? injectedRunner) {
            if (injectedRunner != null) return injectedRunner;
            try {
                var scripts = HostScriptPaths.Resolve(options.ConfigPath, options.ShardGroupPath, options.PythonExe);
                return File.Exists(scripts.ShardGroup) ? new BoundedHostRunner(scripts) : null;
            } catch (Exception e) when (e is ArgumentException or IOException or InvalidDataException or JsonException) {
                return null;
            }
        }

        private static async Task<int> RunDelegatedHostActionAsync(
                CliOptions options,
                IHostRunner runner,
                TextWriter stdout,
                CancellationToken ct) {
            List<string> argv;
            TimeSpan timeout;
            switch (options.Subcommand) {
                case "games":
                    argv = ["--config", options.ConfigPath, "games"];
                    timeout = Limits.Status;
                    break;
                case "game-on":
                case "game-off":
                    argv = ["--config", options.ConfigPath, options.Subcommand, "--game", options.GameSlug!];
                    if (options.Port.HasValue) { argv.Add("--port"); argv.Add(options.Port.Value.ToString()); }
                    if (options.Apply) argv.Add("--apply");
                    timeout = options.Apply ? Limits.Long : Limits.Status;
                    break;
                case "check-update": {
                    var target = MultiGroupCoordinator.ResolveTargetGroup(options.ConfigPath, options.GameSlug);
                    argv = ["--config", target.ConfigPath, "check-update"];
                    if (!string.IsNullOrEmpty(options.Region)) {
                        argv.Add("--region");
                        argv.Add(options.Region);
                    }
                    timeout = Limits.Heal;
                    break;
                }
                default:
                    throw new ArgumentException("Unsupported host action.");
            }

            var reply = await runner.Run(Scripts.Group, argv, timeout, ct);
            var ok = !reply.TimedOut && reply.Exit == 0 && !(reply.Json is { ValueKind: JsonValueKind.Object } ro &&
                ro.TryGetProperty("ok", out var okProp) && okProp.ValueKind == JsonValueKind.False);
            var payload = new JsonObject {
                ["schema"] = 1,
                ["ok"] = ok,
                ["cmd"] = options.Subcommand,
                ["timed_out"] = reply.TimedOut,
                ["exit"] = reply.Exit,
                ["result"] = reply.Json.HasValue ? PayloadSanitizer.SanitizeJsonElement(reply.Json.Value) : null,
            };
            if (!ok && reply.Stderr.Length > 0)
                payload["error"] = PayloadSanitizer.RedactText(reply.Stderr.Trim(), 300);
            WriteJson(stdout, payload);
            return ok ? 0 : 1;
        }

        private static async Task<int> RunDaemonAsync(
                CliOptions options,
                IHostRunner runner,
                IClock clock,
                IStatusPushTransport? injectedPushTransport,
                TextWriter stdout,
                TextWriter stderr,
                CancellationToken externalCt) {
            using var ownedTransport = injectedPushTransport == null && options.StatusPushUrl != null
                ? new HttpStatusPushTransport()
                : null;
            var pusher = options.StatusPushUrl != null
                ? new EdgeStatusPusher(
                    options.StatusPushUrl,
                    options.StatusTokenFile!,
                    options.StatusPushMethod ?? HttpMethod.Put,
                    injectedPushTransport ?? ownedTransport!,
                    clock)
                : null;

            using var coordinator = MultiGroupCoordinator.TryOpen(options.ConfigPath, runner, clock, options.AlsoCompanions);
            if (coordinator == null) {
                stderr.WriteLine("Another manager holds manager.lock for this group.");
                return 3;
            }

            LoopbackOperatorServer? httpServer = null;
            if (options.HttpPort.HasValue) {
                var apiHandler = new OperatorApiHandler(
                    coordinator,
                    options.ConfigPath,
                    runner,
                    clock,
                    options.TokenFile!,
                    pusher);
                httpServer = new LoopbackOperatorServer(options.HttpBind, options.HttpPort.Value, apiHandler);
                httpServer.Start();
            }

            using (httpServer) {
                using var shutdownCts = CancellationTokenSource.CreateLinkedTokenSource(externalCt);
                using var sigTerm = TryRegisterPosixSignal(PosixSignal.SIGTERM, shutdownCts);
                using var sigInt = TryRegisterPosixSignal(PosixSignal.SIGINT, shutdownCts);
                ConsoleCancelEventHandler onCancelKey = (_, e) => {
                    e.Cancel = true;
                    try { shutdownCts.Cancel(); } catch (ObjectDisposedException) { }
                };
                Console.CancelKeyPress += onCancelKey;

                try {
                    WriteJson(stdout, new JsonObject {
                        ["schema"] = 1,
                        ["ok"] = true,
                        ["event"] = "daemon_started",
                        ["also_companions"] = options.AlsoCompanions,
                        ["interval_seconds"] = options.IntervalSeconds,
                        ["http_bound_port"] = httpServer?.BoundPort,
                        ["status_push_enabled"] = pusher != null,
                    });

                    var idleInterval = TimeSpan.FromSeconds(options.IntervalSeconds);
                    var busyInterval = ReconcileLoop.BusyInterval < idleInterval ? ReconcileLoop.BusyInterval : idleInterval;

                    while (!shutdownCts.IsCancellationRequested) {
                        var report = await coordinator.TickAsync(shutdownCts.Token);
                        if (pusher != null) {
                            try {
                                var publicStatus = await coordinator.BuildPublicEdgeStatusAsync(shutdownCts.Token);
                                await pusher.PushAsync(publicStatus, shutdownCts.Token);
                            } catch (OperationCanceledException) when (shutdownCts.IsCancellationRequested) {
                                break;
                            } catch (Exception) {
                                // Never let an edge network glitch interrupt local self-healing reconciliation.
                            }
                        }

                        var delay = report.AnyBusy ? busyInterval : idleInterval;
                        try {
                            await clock.Delay(delay, shutdownCts.Token);
                        } catch (OperationCanceledException) {
                            break;
                        }
                    }
                } catch (OperationCanceledException) when (shutdownCts.IsCancellationRequested) {
                    // Clean shutdown requested.
                } finally {
                    Console.CancelKeyPress -= onCancelKey;
                }
            }

            return 0;
        }

        private static IDisposable? TryRegisterPosixSignal(PosixSignal signal, CancellationTokenSource cts) {
            try {
                return PosixSignalRegistration.Create(signal, context => {
                    context.Cancel = true;
                    try { cts.Cancel(); } catch (ObjectDisposedException) { }
                });
            } catch (PlatformNotSupportedException) {
                return null;
            }
        }

        private static void WriteJson(TextWriter writer, JsonNode node) {
            writer.WriteLine(node.ToJsonString());
            writer.Flush();
        }
    }
}
