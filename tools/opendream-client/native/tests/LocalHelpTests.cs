using Civ13.Launcher;

// shard_group.py help-status / help-start / help-stop / help-restart: argv and the JSON answers the Player help tab shows.
// Process starts are not run; this suite launches nothing.
static class LocalHelpTests {
    public static int Run(string root) {
        var assertions = 0;
        void Require(bool condition, string message) {
            assertions++;
            if (!condition) throw new Exception("Local help contract: " + message);
        }
        var dir = Path.Combine(root, "local-help");
        Directory.CreateDirectory(dir);
        var group = new HostGroup(Path.Combine(dir, "earth.json"), Path.Combine(dir, "shard_group.py"), Path.Combine(dir, "deploy.bat"), Path.Combine(dir, "restart-host.bat"));
        var control = new HostControl(Path.Combine(dir, "python.exe"), Path.Combine(dir, "gaia_host.py"), Path.Combine(dir, "gaia.json"), group);
        foreach (var action in new[] { "help-status", "help-start", "help-stop", "help-restart" }) {
            var step = LocalHosting.GroupStep(control, action);
            Require(step.FileName == control.Python && step.ArgumentList.SequenceEqual(new[] { "-I", "-B", group.ShardScript, "--config", group.Config, action }), action + " argv");
        }
        Require(LocalHosting.ActionLimit("help-restart") == LocalHosting.RequestLimit, "restart waits like a stop");

        // One service for the whole group, answering in every region's own queue.
        var status = LocalHelp.ParseStatus(0, "{\"configured\": true, \"stopped\": false, \"config\": \"D:/h.json\", \"service\": " +
            "{\"running\": true, \"pid\": 96040, \"starting\": false, \"log\": \"D:/r/player-help/shared/worker.log\", \"regions\": 25, " +
            "\"answering\": 25, \"heartbeat_age_seconds\": 1, \"other_workers\": []}, \"regions\": {\"gaia\": {\"pid\": 96040, \"enabled\": true}}, \"ok\": true}\n");
        Require(status is { Ok: true, Configured: true, Stopped: false, Running: true } && status.Service is { Pid: 96040, Regions: 25, Answering: 25, Stale: false, Log: "D:/r/player-help/shared/worker.log" }, "status not read");
        Require(status.Describe() == "Running (PID 96040), answering in 25 of 25 regions. The host service keeps it running and restarts it if it exits.", "running text: " + status.Describe());
        var stale = LocalHelp.ParseStatus(0, "{\"configured\": true, \"stopped\": false, \"service\": {\"running\": true, \"pid\": 7, \"regions\": 25, " +
            "\"answering\": 3, \"heartbeat_age_seconds\": 400, \"other_workers\": [\"moon\"]}, \"ok\": true}");
        Require(stale.Service!.Stale && stale.Service.Describe() == "Running (PID 7), answering in 3 of 25 regions; no heartbeat for 400 s. An older separate worker still holds moon; Restart ends it.", "stale: " + stale.Service.Describe());
        var starting = LocalHelp.ParseStatus(0, "{\"configured\": true, \"stopped\": false, \"service\": {\"running\": true, \"pid\": 8, \"starting\": true, \"regions\": 25, \"answering\": 0}, \"ok\": true}");
        Require(!starting.Service!.Stale && starting.Service.Describe().StartsWith("Starting (PID 8)"), "starting");
        var stopped = LocalHelp.ParseStatus(0, "{\"configured\": true, \"stopped\": true, \"service\": {\"running\": false, \"pid\": null, \"regions\": 25, \"answering\": 0}, \"ok\": true}");
        Require(stopped is { Stopped: true, Running: false } && stopped.Describe() == "Stopped on request; the host service leaves it stopped until Start.", "stopped: " + stopped.Describe());
        var older = LocalHelp.ParseStatus(0, "{\"configured\": true, \"stopped\": false, \"regions\": {\"gaia\": {\"running\": true, \"pid\": 1}}, \"ok\": true}");
        Require(older is { Ok: true, Running: false, Service: null } && older.Describe().StartsWith("Not running."), "host scripts older than the launcher");

        status = LocalHelp.ParseStatus(0, "{\"configured\": false, \"ok\": true}");
        Require(status is { Ok: true, Configured: false } && status.Describe().StartsWith("Not configured"), "unconfigured");
        status = LocalHelp.ParseStatus(2, "usage: shard_group.py ... invalid choice: 'help-status'\n");
        Require(!status.Ok && status.Error!.Contains("invalid choice"), "old shard_group not reported: " + status.Error);
        status = LocalHelp.ParseStatus(2, "{\"ok\": false, \"error\": \"config: player_help needs a config path\"}");
        Require(!status.Ok && status.Error == "config: player_help needs a config path", "config error");

        Require(LocalHelp.DescribeAction("help-stop", 0, "{\"stopped\": [\"gaia\", \"railyard\"], \"forced\": [\"railyard\"], \"ok\": true}") ==
            "Player help stopped; ended an older separate worker in railyard.", "stop text");
        Require(LocalHelp.DescribeAction("help-stop", 0, "{\"stopped\": [\"gaia\"], \"forced\": [], \"ok\": true}") == "Player help stopped.", "plain stop");
        Require(LocalHelp.DescribeAction("help-start", 0, "{\"started\": [\"gaia\", \"moon\"], \"errors\": {}, \"ok\": true}") ==
            "Player help starting for 2 regions.", "start text");
        Require(LocalHelp.DescribeAction("help-start", 0, "{\"started\": [], \"errors\": {\"host\": \"bridge is missing\"}, \"ok\": true}") ==
            "Player help could not start: host: bridge is missing.", "start error");
        Require(LocalHelp.DescribeAction("help-start", 0, "{\"started\": [], \"errors\": {}, \"ok\": true}") == "Player help is already running.", "already running");
        Require(LocalHelp.DescribeAction("help-restart", 0, "{\"stopped\": [\"gaia\"], \"forced\": [], \"restarted\": true, \"started\": [\"gaia\"], \"errors\": {}, \"ok\": true}") ==
            "Player help restarted.", "restart text");
        Require(LocalHelp.DescribeAction("help-restart", 0, "{\"ok\": true, \"restarted\": false, \"not_ended\": {\"shared worker\": \"Still shutting down\"}}") ==
            "Player help stop pending: shared worker: Still shutting down. Press Start once it has finished.", "restart still draining");
        Require(LocalHelp.DescribeAction("help-restart", 0, "{\"ok\": true, \"restarted\": true, \"started\": [], \"errors\": {\"host\": \"bridge is missing\"}}") ==
            "Player help stopped but could not start again: host: bridge is missing.", "restart start error");
        Require(LocalHelp.DescribeAction("help-stop", 1, "{\"ok\": false, \"refused\": \"player_help is not configured for this group\"}") ==
            "Player help: player_help is not configured for this group", "refusal");
        Console.WriteLine($"PASS local help: {assertions} assertions; help-status/start/stop/restart argv, one-service status and action answers for the Player help tab.");
        return assertions;
    }
}
