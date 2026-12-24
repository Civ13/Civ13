using Civ13.Launcher;

// shard_group.py transfer-agents-status / transfer-agent-start / -stop / -restart: argv, status and
// action answers for the Transfer agents tab. Process starts are not run; this suite launches nothing.
static class LocalTransferAgentsTests {
    public static int Run(string root) {
        var assertions = 0;
        void Require(bool condition, string message) {
            assertions++;
            if (!condition) throw new Exception("Local transfer agents contract: " + message);
        }
        var dir = Path.Combine(root, "local-transfer-agents");
        Directory.CreateDirectory(dir);
        var group = new HostGroup(Path.Combine(dir, "earth.json"), Path.Combine(dir, "shard_group.py"), Path.Combine(dir, "deploy.bat"), Path.Combine(dir, "restart-host.bat"));
        var control = new HostControl(Path.Combine(dir, "python.exe"), Path.Combine(dir, "gaia_host.py"), Path.Combine(dir, "gaia.json"), group);
        var statusStep = LocalHosting.GroupStep(control, "transfer-agents-status");
        Require(statusStep.FileName == control.Python && statusStep.ArgumentList.SequenceEqual(
            new[] { "-I", "-B", group.ShardScript, "--config", group.Config, "transfer-agents-status" }), "status argv");
        foreach (var action in new[] { "transfer-agent-start", "transfer-agent-stop", "transfer-agent-restart" }) {
            var step = LocalHosting.GroupStep(control, action, "gaia");
            Require(step.ArgumentList.SequenceEqual(new[] { "-I", "-B", group.ShardScript, "--config", group.Config, action, "--region", "gaia" }),
                action + " argv");
            Require(LocalHosting.ActionLimit(action) == LocalHosting.RequestLimit, action + " limit");
            try { LocalHosting.GroupStep(control, action); throw new Exception("transfer action without a region accepted"); }
            catch (ArgumentException) { assertions++; }
        }
        Require(LocalHosting.ActionLimit("transfer-agents-status") == LocalHosting.TransferAgentsStatusLimit
            && LocalHosting.TransferAgentsStatusLimit >= TimeSpan.FromSeconds(64), "status limit");
        try { LocalHosting.GroupStep(control, "transfer-agents-status", "gaia"); throw new Exception("status with a region accepted"); }
        catch (ArgumentException) { assertions++; }
        try { LocalHosting.GroupStep(control, "transfer-agent-stop", "Bad Id"); throw new Exception("bad region accepted"); }
        catch (ArgumentException) { assertions++; }

        var status = LocalTransferAgents.ParseStatus(0, """
            {"ok":true,"configured":true,"coordinator":true,"regions":{
              "gaia":{"name":"Gaia","port":1814,"running":true,"pid":101,"pids":[101],"answering":true,"stopped":false,
                "outdated":false,"starting":false,"started_seconds_ago":45,"active":2,"pending":1,"journal":7,"ledger_seq":5,
                "hold_reason":"rollback: loaded save ledger 3, store ledger 7\nreview","error":null,"log":"D:/regions/gaia/agent.log"},
              "orbit":{"name":"Orbit","port":1820,"running":true,"pid":102,"pids":[102,103],"answering":false,"stopped":false,
                "outdated":true,"started_seconds_ago":300,"hold_reason":null,"error":"the agent did not answer its status request"},
              "moon":{"name":"Moon","port":1817,"running":false,"pid":null,"stopped":true,"starting":false,"answering":false},
              "deep":{"name":"Deep","port":1821,"running":false,"pid":7,"stopped":false,"starting":true,"answering":false}}}
            """.ReplaceLineEndings(""));
        Require(status is { Ok: true, Configured: true, Coordinator: true, Regions.Count: 4 }, "status not read");
        var gaia = status.Regions[0];
        Require(gaia is { Id: "gaia", Name: "Gaia", Port: 1814, Running: true, Answering: true, Pid: 101, Active: 2, Pending: 1, Journal: 7, LedgerSeq: 5 },
            "gaia fields");
        Require(gaia.StatusText == "Running" && gaia.PidText == "101" && gaia.TransferText == "active 2, waiting 1, journal 7",
            "gaia text: " + gaia.StatusText + " | " + gaia.TransferText);
        Require(gaia.HoldReason == "rollback: loaded save ledger 3, store ledger 7 review" && gaia.NoteText.StartsWith("On hold: rollback:"),
            "gaia hold: " + gaia.NoteText);
        var orbit = status.Regions[1];
        Require(orbit.StatusText == "Not answering" && orbit.Unanswered && orbit.Stuck && orbit.PidText == "102, 103"
            && orbit.NoteText.Contains("Started from older code or settings.") && orbit.NoteText.Contains("Error:"),
            "orbit text: " + orbit.StatusText + " | " + orbit.PidText + " | " + orbit.NoteText);
        Require(status.Regions[2] is { Id: "moon", Running: false, Stopped: true, StatusText: "Stopped on request" }, "stopped status");
        Require(status.Regions[3] is { Id: "deep", Running: false, Starting: true, PidText: "7", StatusText: "Starting" }, "starting status");
        Require(status.Describe().StartsWith("2 of 4 transfer agents running, 1 need restart, 1 not answering, 1 on hold, 1 stopped on request, 1 starting."),
            "describe: " + status.Describe());
        Require(status.Describe().EndsWith("Coordinator running."), "coordinator line: " + status.Describe());

        var notSetUp = LocalTransferAgents.ParseStatus(0, "{\"configured\":false,\"ok\":true}");
        Require(notSetUp is { Ok: true, Configured: false } && notSetUp.Describe().Contains("no transfer agents"),
            "unconfigured: " + notSetUp.Describe());
        status = LocalTransferAgents.ParseStatus(2, "usage: shard_group.py ... invalid choice: 'transfer-agents-status'\n");
        Require(!status.Ok && status.Error!.Contains("invalid choice"), "old shard_group not reported: " + status.Error);
        status = LocalTransferAgents.ParseStatus(0, "{\"ok\":false,\"refused\":\"this group has no transfers\"}");
        Require(!status.Ok && status.Error == "this group has no transfers", "refused status");
        status = LocalTransferAgents.ParseStatus(0, "{\"ok\":true,\"configured\":true,\"coordinator\":false,\"regions\":{\"gaia\":{\"name\":\"Gaia\\nInjected\",\"port\":1814,\"running\":true,\"pid\":1,\"pids\":[1],\"answering\":false,\"started_seconds_ago\":10}}}");
        Require(status.Regions.Single() is { Name: "Gaia Injected", StartedSecondsAgo: 10, StatusText: "Starting" }
            && !status.Describe().Contains('\n'), "control characters cleaned");
        Require(status.Describe().Contains("Coordinator is not running"), "coordinator down line: " + status.Describe());

        Require(LocalTransferAgents.DescribeAction("transfer-agent-start", "Gaia", 0, "{\"started\":true,\"ok\":true}")
            == "Transfer agent for Gaia started.", "start text");
        Require(LocalTransferAgents.DescribeAction("transfer-agent-start", "Gaia", 0, "{\"started\":false,\"running\":true,\"ok\":true}")
            == "Transfer agent for Gaia is already running.", "already running");
        Require(LocalTransferAgents.DescribeAction("transfer-agent-stop", "Gaia", 0, "{\"stopped\":true,\"was_running\":true,\"ok\":true}")
            == "Transfer agent for Gaia stopped; the host service leaves it stopped until Start.", "stop text");
        Require(LocalTransferAgents.DescribeAction("transfer-agent-stop", "Gaia", 0, "{\"stopped\":true,\"was_running\":false,\"ok\":true}")
            == "Transfer agent for Gaia was not running; it stays stopped.", "stop idle");
        Require(LocalTransferAgents.DescribeAction("transfer-agent-stop", "Gaia", 0, "{\"stopped\":false,\"running\":true,\"not_ended\":\"not a Python process\",\"ok\":true}")
            == "Transfer agent for Gaia kept stopped, but its process was not ended: not a Python process", "stop refusal");
        Require(LocalTransferAgents.DescribeAction("transfer-agent-restart", "Gaia", 0, "{\"restarted\":true,\"running\":true,\"ok\":true}")
            == "Transfer agent for Gaia restarted.", "restart text");
        Require(LocalTransferAgents.DescribeAction("transfer-agent-restart", "Gaia", 0, "{\"restarted\":false,\"running\":true,\"not_ended\":\"not a Python process\",\"ok\":true}")
            == "Transfer agent for Gaia was not restarted: not a Python process", "restart refusal");
        Require(LocalTransferAgents.DescribeAction("transfer-agent-start", "Gaia", 1, "{\"ok\":false,\"refused\":\"region gaia is not set up; run setup first\"}")
            == "Transfer agent: region gaia is not set up; run setup first", "action refusal");
        Console.WriteLine($"PASS local transfer agents: {assertions} assertions; transfer-agents-status/start/stop/restart argv, status and action answers for the Transfer agents tab.");
        return assertions;
    }
}
