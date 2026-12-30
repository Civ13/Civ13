using System.Globalization;

namespace Civ13.ServerManagement.Manager.Cli;

public sealed record CliOptions(
    string Subcommand,
    string ConfigPath,
    string? ShardGroupPath = null,
    string? PythonExe = null,
    int IntervalSeconds = 30,
    bool AlsoCompanions = false,
    string HttpBind = "127.0.0.1",
    int? HttpPort = null,
    string? TokenFile = null,
    Uri? StatusPushUrl = null,
    string? StatusTokenFile = null,
    HttpMethod? StatusPushMethod = null,
    int TailLines = 20,
    string? GameSlug = null,
    string? Region = null,
    string? Finding = null,
    DateTimeOffset? Since = null,
    int? Port = null,
    bool Apply = false);

public static class CliArgs {
    public static readonly IReadOnlySet<string> Subcommands = new HashSet<string>(StringComparer.Ordinal) {
        "daemon", "tick", "status", "journal", "ack", "pause", "resume",
        "games", "game-on", "game-off", "check-update",
    };

    public static CliOptions Parse(IReadOnlyList<string> args) {
        if (args.Count == 0 || args[0] is "-h" or "--help" or "help")
            throw new CliUsageException(UsageText, isHelp: args.Count > 0);

        var sub = args[0];
        if (!Subcommands.Contains(sub))
            throw new CliUsageException($"Unknown subcommand '{sub}'.\n{UsageText}");

        string? config = null;
        string? shardGroup = null;
        string? python = null;
        var intervalSeconds = 30;
        var intervalSet = false;
        var alsoCompanions = false;
        var httpBind = "127.0.0.1";
        var httpBindSet = false;
        int? httpPort = null;
        string? tokenFile = null;
        string? statusPushUrlRaw = null;
        string? statusTokenFile = null;
        var statusPushMethod = HttpMethod.Put;
        var statusMethodSet = false;
        var tailLines = 20;
        var tailSet = false;
        string? game = null;
        string? region = null;
        string? finding = null;
        DateTimeOffset? since = null;
        int? port = null;
        var apply = false;

        string NextValue(ref int idx, string flag) {
            if (idx + 1 >= args.Count || string.IsNullOrWhiteSpace(args[idx + 1]))
                throw new CliUsageException($"{flag} requires a value.");
            return args[++idx];
        }

        for (var i = 1; i < args.Count; i++) {
            var flag = args[i];
            switch (flag) {
                case "--config":
                    if (config != null) throw new CliUsageException("--config specified more than once.");
                    config = NextValue(ref i, flag);
                    break;
                case "--shard-group":
                    if (shardGroup != null) throw new CliUsageException("--shard-group specified more than once.");
                    shardGroup = NextValue(ref i, flag);
                    break;
                case "--python":
                    if (python != null) throw new CliUsageException("--python specified more than once.");
                    python = NextValue(ref i, flag);
                    break;
                case "--interval-seconds":
                    if (intervalSet) throw new CliUsageException("--interval-seconds specified more than once.");
                    var rawInt = NextValue(ref i, flag);
                    if (!int.TryParse(rawInt, NumberStyles.None, CultureInfo.InvariantCulture, out intervalSeconds) || intervalSeconds is < 1 or > 3600)
                        throw new CliUsageException("--interval-seconds must be an integer from 1 to 3600.");
                    intervalSet = true;
                    break;
                case "--also-companions":
                    alsoCompanions = true;
                    break;
                case "--http-bind":
                    if (httpBindSet) throw new CliUsageException("--http-bind specified more than once.");
                    httpBind = NextValue(ref i, flag);
                    httpBindSet = true;
                    break;
                case "--http-port":
                    if (httpPort.HasValue) throw new CliUsageException("--http-port specified more than once.");
                    var rawHttpPort = NextValue(ref i, flag);
                    if (!int.TryParse(rawHttpPort, NumberStyles.None, CultureInfo.InvariantCulture, out var parsedHttpPort) || parsedHttpPort is < 0 or > 65535)
                        throw new CliUsageException("--http-port must be an integer from 0 to 65535.");
                    httpPort = parsedHttpPort;
                    break;
                case "--token-file":
                    if (tokenFile != null) throw new CliUsageException("--token-file specified more than once.");
                    tokenFile = NextValue(ref i, flag);
                    break;
                case "--status-push-url":
                    if (statusPushUrlRaw != null) throw new CliUsageException("--status-push-url specified more than once.");
                    statusPushUrlRaw = NextValue(ref i, flag);
                    break;
                case "--status-token-file":
                    if (statusTokenFile != null) throw new CliUsageException("--status-token-file specified more than once.");
                    statusTokenFile = NextValue(ref i, flag);
                    break;
                case "--status-push-method":
                    if (statusMethodSet) throw new CliUsageException("--status-push-method specified more than once.");
                    var methodText = NextValue(ref i, flag).ToUpperInvariant();
                    statusPushMethod = methodText switch {
                        "PUT" => HttpMethod.Put,
                        "POST" => HttpMethod.Post,
                        _ => throw new CliUsageException("--status-push-method must be PUT or POST."),
                    };
                    statusMethodSet = true;
                    break;
                case "--tail":
                    if (tailSet) throw new CliUsageException("--tail specified more than once.");
                    var rawTail = NextValue(ref i, flag);
                    if (!int.TryParse(rawTail, NumberStyles.None, CultureInfo.InvariantCulture, out tailLines) || tailLines is < 1 or > LogRequest.LineLimit)
                        throw new CliUsageException($"--tail must be an integer from 1 to {LogRequest.LineLimit}.");
                    tailSet = true;
                    break;
                case "--game":
                    if (game != null) throw new CliUsageException("--game specified more than once.");
                    game = NextValue(ref i, flag);
                    break;
                case "--region":
                    if (region != null) throw new CliUsageException("--region specified more than once.");
                    region = NextValue(ref i, flag);
                    break;
                case "--finding":
                    if (finding != null) throw new CliUsageException("--finding specified more than once.");
                    finding = NextValue(ref i, flag);
                    break;
                case "--since":
                    if (since.HasValue) throw new CliUsageException("--since specified more than once.");
                    var rawSince = NextValue(ref i, flag);
                    if (!DateTimeOffset.TryParse(rawSince, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var parsedSince))
                        throw new CliUsageException("--since must be a valid ISO-8601 timestamp.");
                    since = parsedSince;
                    break;
                case "--port":
                    if (port.HasValue) throw new CliUsageException("--port specified more than once.");
                    var rawPort = NextValue(ref i, flag);
                    if (!int.TryParse(rawPort, NumberStyles.None, CultureInfo.InvariantCulture, out var parsedPort) || parsedPort is < 1024 or > 65535)
                        throw new CliUsageException("--port must be an integer from 1024 to 65535.");
                    port = parsedPort;
                    break;
                case "--apply":
                    apply = true;
                    break;
                default:
                    throw new CliUsageException($"Unknown option '{flag}' for subcommand '{sub}'.");
            }
        }

        if (string.IsNullOrWhiteSpace(config))
            throw new CliUsageException($"--config <group.json> is required for '{sub}'.");

        // Enforce strict loopback bind regardless of whether --http-port was set yet.
        try {
            LoopbackOperatorServer.ValidateLoopbackBind(httpBind);
        } catch (ArgumentException e) {
            throw new CliUsageException(e.Message);
        }

        if (httpPort.HasValue != (tokenFile != null))
            throw new CliUsageException("--http-port and --token-file must be provided together.");
        if (httpBindSet && !httpPort.HasValue)
            throw new CliUsageException("--http-bind requires --http-port and --token-file.");
        if (httpPort.HasValue && sub != "daemon")
            throw new CliUsageException("--http-port is only valid with the 'daemon' subcommand.");

        if ((statusPushUrlRaw != null) != (statusTokenFile != null))
            throw new CliUsageException("--status-push-url and --status-token-file must be provided together.");
        if (statusPushUrlRaw != null && sub is not ("daemon" or "tick"))
            throw new CliUsageException("--status-push-url is only valid with 'daemon' or 'tick'.");

        Uri? statusPushUri = null;
        if (statusPushUrlRaw != null) {
            try {
                statusPushUri = EdgeStatusPusher.ParseAndValidateUrl(statusPushUrlRaw);
            } catch (ArgumentException e) {
                throw new CliUsageException(e.Message);
            }
        }

        if (intervalSet && sub != "daemon")
            throw new CliUsageException("--interval-seconds is only valid with 'daemon'.");
        if (tailSet && sub != "journal")
            throw new CliUsageException("--tail is only valid with 'journal'.");

        switch (sub) {
            case "ack":
                if (string.IsNullOrEmpty(finding) || !since.HasValue)
                    throw new CliUsageException("ack requires --finding <id> and --since <iso8601>.");
                if (!GroupDiscovery.FindingIdPattern.IsMatch(finding))
                    throw new CliUsageException("--finding must match a BSM finding ID (for example L1, T1, P17).");
                if (region != null && !GroupDiscovery.RegionIdPattern.IsMatch(region))
                    throw new CliUsageException("--region is not a valid region ID.");
                break;
            case "game-on":
            case "game-off":
                if (!GroupDiscovery.IsValidCompanionGame(game))
                    throw new CliUsageException($"{sub} requires --game <{string.Join('|', GroupDiscovery.CompanionGameOrder)}>.");
                if (sub == "game-off" && port.HasValue)
                    throw new CliUsageException("game-off does not accept --port.");
                if (region != null)
                    throw new CliUsageException($"{sub} acts on a companion game, not --region.");
                break;
            case "games":
                if (game != null || region != null || port.HasValue || apply)
                    throw new CliUsageException("games takes no --game, --region, --port, or --apply flags.");
                break;
            case "check-update":
                if (region != null && !GroupDiscovery.RegionIdPattern.IsMatch(region))
                    throw new CliUsageException("--region is not a valid region ID.");
                break;
            default:
                if (finding != null || since.HasValue)
                    throw new CliUsageException("--finding and --since are only valid with 'ack'.");
                if (port.HasValue || apply)
                    throw new CliUsageException("--port and --apply are only valid with 'game-on' or 'game-off'.");
                if (region != null)
                    throw new CliUsageException($"--region is not valid with '{sub}'.");
                break;
        }

        return new CliOptions(
            sub,
            Path.GetFullPath(config),
            shardGroup != null ? Path.GetFullPath(shardGroup) : null,
            python,
            intervalSeconds,
            alsoCompanions,
            httpBind,
            httpPort,
            tokenFile != null ? Path.GetFullPath(tokenFile) : null,
            statusPushUri,
            statusTokenFile != null ? Path.GetFullPath(statusTokenFile) : null,
            statusPushMethod,
            tailLines,
            game,
            region,
            finding,
            since,
            port,
            apply);
    }

    public const string UsageText = """
        Usage:
          Manager.Cli daemon --config <group.json> [--shard-group <path>] [--python <exe>] [--interval-seconds 30] [--also-companions] [--http-bind 127.0.0.1 --http-port <port> --token-file <path>] [--status-push-url <url> --status-token-file <path> --status-push-method PUT|POST]
          Manager.Cli tick --config <group.json> [--shard-group <path>] [--python <exe>] [--also-companions] [--status-push-url <url> --status-token-file <path>]
          Manager.Cli status --config <group.json> [--shard-group <path>] [--python <exe>] [--also-companions]
          Manager.Cli journal --config <group.json> [--tail 20] [--game <slug>]
          Manager.Cli ack --config <group.json> [--region <id>] --finding <id> --since <iso8601> [--game <slug>]
          Manager.Cli pause --config <group.json> [--also-companions] [--game <slug>]
          Manager.Cli resume --config <group.json> [--also-companions] [--game <slug>]
          Manager.Cli games --config <group.json> [--shard-group <path>] [--python <exe>]
          Manager.Cli game-on --config <group.json> --game <slug> [--port <port>] [--apply] [--shard-group <path>] [--python <exe>]
          Manager.Cli game-off --config <group.json> --game <slug> [--apply] [--shard-group <path>] [--python <exe>]
          Manager.Cli check-update --config <group.json> [--region <id>] [--game <slug>] [--shard-group <path>] [--python <exe>]
        """;
}

public sealed class CliUsageException(string message, bool isHelp = false) : Exception(message) {
    public bool IsHelp { get; } = isHelp;
}
