using System.Diagnostics;
using System.Text.Json;
using Civ13.ServerManagement.Manager;

var assertions = 0;
void Check(bool condition, string name) {
    assertions++;
    if (!condition) throw new Exception("Failed: " + name);
}
var t0 = DateTimeOffset.Parse("2026-11-10T12:00:00Z");
Finding F(string id, SafetyClass c = SafetyClass.BoundedRetry, string region = "mainland", params (string, string)[] ev) =>
    new(id, region, c, "detail " + id, id, null, ev.ToDictionary(p => p.Item1, p => p.Item2));
FindingHistory H(int attempts = 0, double lastAgo = -1, int heals = 0, double healedAgo = -1, double firstAgo = 0) => new() {
    Attempts = attempts, FirstSeen = t0.AddSeconds(-firstAgo), LastAction = lastAgo < 0 ? null : t0.AddSeconds(-lastAgo),
    Heals = heals, LastHealed = healedAgo < 0 ? null : t0.AddSeconds(-healedAgo) };
Decision C(Finding f, FindingHistory? h = null) => Playbook.Classify(f, h ?? H(), t0);
bool IsAct(Decision d, string script, string first) => d is Act a && a.Script == script && a.Args[0] == first;
bool IsHeal(Decision d, string script, string id) => d is Act a && a.Script == script && a.Args.SequenceEqual(new[] { "heal", "--region", "mainland", "--finding", id });
Finding S(string id, params (string, string)[] ev) => F(id, SafetyClass.Safe, ev: ev);

// ---- Every playbook row: acts, and escalates when the host says escalate or the bound is spent ----
// Only heal IDs the hosts own (gaia_host HEALS, shard_group GROUP_HEALS), all through shard_group heal.
var heals = new[] { "L1", "L2", "L8", "V4", "L5", "L6", "L7", "L9", "V7" }.ToDictionary(i => i, _ => Scripts.Group);
var goodEv = new (string, string)[] { ("running", new string('a', 40)), ("players", "0") };
foreach (var (id, script) in heals) {
    Check(Playbook.HostOwnsHeal(id), id + " owned by a host");
    Check(C(F(id, ev: goodEv)) is Wait, id + " bounded_retry without proof waits for the host rule");
    Check(C(F(id, ev: goodEv), H(firstAgo: 3600)) is Escalate, id + " host wait has a ceiling");
    Check(C(new Finding(id, "mainland", SafetyClass.Safe, "d", null, null)) is not Act, id + " no heal field from host: no act");
    Check(IsHeal(C(F(id, SafetyClass.Safe, ev: goodEv)), script, id), id + " safe acts");
    Check(C(F(id, SafetyClass.Escalate, ev: goodEv)) is Escalate, id + " host escalate wins");
    var max = Playbook.Entries[id].MaxAttempts;
    Check(C(F(id, ev: goodEv), H(attempts: max, lastAgo: 1000)) is Escalate, id + " escalates after bound");
}
foreach (var id in new[] { "T2", "T5", "T8", "V6", "P13", "P14", "P17", "P19" }) {
    Check(C(F(id, SafetyClass.Safe, ev: goodEv)) is Escalate, id + " has no host-owned heal: escalates");
    Check(!Playbook.HostOwnsHeal(id), id + " not invented as a heal");
}
foreach (var id in new[] { "L3", "L10", "T6", "T9", "V3", "P1", "P2", "P6", "P7", "P8", "P9", "P10", "P12", "P15", "P16", "P18", "P20", "P21", "P23" }) {
    Check(C(F(id, SafetyClass.Safe)) is Escalate e && e.Step.Length > 0, id + " always escalates with a step");
}
foreach (var id in new[] { "L11", "P4", "P22", "T7" }) Check(C(F(id)) is Info, id + " informational");
foreach (var (id, ceiling) in new[] { ("L4", 3600), ("V1", 600), ("V2", 300), ("V5", 900), ("V8", 1800) }) {
    Check(C(F(id), H(firstAgo: 10)) is Wait w && w.Until > t0, id + " waits");
    Check(C(F(id), H(firstAgo: ceiling)) is Escalate, id + " escalates at ceiling");
    Check(C(F(id, SafetyClass.Escalate)) is Escalate, id + " host escalate wins");
}
Check(C(F("ZZ9")) is Escalate, "unknown id escalates");
Check(C(F("L4"), H(firstAgo: 3600)) is Escalate { Step: var l4 } && l4.Contains("not the worker"), "L4 step names the next action");

// Vetoes: evidence makes the playbook stricter than the host.
Check(C(F("L8", SafetyClass.Safe, ev: ("listener", "true"))) is Escalate, "L8 listener escalates (force-unlock is operator only)");
Check(C(F("L6", ev: ("handover_live", "true"))) is Escalate, "L6 live handover escalates");
Check(IsHeal(C(F("L6", ev: ("handover_live", "false"))), Scripts.Group, "L6"), "L6 bounded_retry acts on explicit proof");
Check(IsHeal(C(F("L8", ev: ("listener", "false"))), Scripts.Group, "L8"), "L8 bounded_retry acts on explicit proof");
Check(C(F("T5", ev: ("arrival_turf", "false"))) is Escalate, "T5 no arrival turf escalates");
Check(C(F("V6", ev: ("players", "3"))) is Escalate, "V6 with players escalates");
Check(C(S("V4", ("running", "abc"))) is not Act, "V4 needs HEX40 from answering world");
Check(C(S("V4")) is not Act, "V4 without revision does not act");
Check(C(F("L1", SafetyClass.Safe, ev: ("state_dir_local", "false"))) is Escalate, "lock heals refused on network state_dir");

// Custom rows
var t1 = new[] { ("peer", "ocean"), ("transfer_id", "tx1"), ("phase", "Escrowed"), ("age_s", "1000"), ("channel", "out:ocean"), ("hold_reason", ""), ("peer_pending_outbox", "1") };
Check(C(F("T1", ev: t1)) is Act { Args: var w1 } && w1.SequenceEqual(new[] { "start", "--region", "ocean" }), "T1 wakes peer first");
Check(C(F("T1", ev: t1), H(attempts: 1, lastAgo: 100)) is Act { Script: Scripts.Transfer, Args: var ab } && ab[0] == "abort-stale" && ab.Contains("tx1"), "T1 then abort-stale");
Check(C(F("T1", ev: [("peer", "ocean"), ("transfer_id", "tx1"), ("phase", "CommitDecided"), ("age_s", "1000")]), H(1, 100)) is Escalate, "T1 not Escrowed escalates");
Check(C(F("T1", ev: [("peer", "ocean"), ("transfer_id", "tx1"), ("phase", "Escrowed"), ("age_s", "100")]), H(1, 100)) is Escalate, "T1 too young escalates");
Check(C(F("T1", ev: [.. t1, ("peer_prepared", "true")]), H(1, 100)) is Escalate, "T1 peer sent PREPARE escalates");
Check(IsAct(C(F("T3", ev: [("peer", "ocean"), ("hold_reason", ""), ("peer_pending_outbox", "2")])), Scripts.Group, "start"), "T3 starts cold peer");
Check(C(F("T3", ev: ("peer", "ocean"))) is Escalate, "T3 without hold/outbox evidence escalates");
Check(C(F("T3", ev: [("peer", "ocean"), ("hold_reason", "rollback")])) is Escalate, "T3 held peer escalates");
Check(C(F("T3")) is Escalate, "T3 without peer escalates");
Check(IsAct(C(F("T4", ev: ("peer", "ocean"))), Scripts.Group, "start"), "T4 wakes destination");
Check(C(F("T4", ev: ("peer", "ocean")), H(1, 1000)) is Escalate { Step: var t4 } && t4.Contains("destination"), "T4 escalates after one wake");
Check(IsAct(C(F("P3")), Scripts.Group, "stage"), "P3 restages");
Check(C(F("P3"), H(4, 1000)) is Escalate, "P3 bounded");
Check(IsAct(C(F("P5")), Scripts.Group, "stage") && C(F("P5"), H(1, 1000)) is Escalate, "P5 stages once");
Check(IsAct(C(F("P11", ev: ("world_running", "false"))), Scripts.Group, "start") && C(F("P11", ev: ("world_running", "false")), H(1, 1000)) is Escalate, "P11 starts once");
Check(C(F("P11", ev: ("world_running", "true"))) is Escalate, "P11 never restarts a running world");

// ---- Backoff 5s, 15s, 60s, 300s ----
var backoff = new[] { 5, 15, 60, 300 };
for (var n = 1; n <= 3; n++) {
    Check(C(S("L1"), H(n, 1)) is Wait w && w.Until == t0.AddSeconds(-1 + backoff[n - 1]), "backoff wait " + n);
    Check(IsHeal(C(S("L1"), H(n, backoff[n - 1])), Scripts.Group, "L1"), "acts after backoff " + n);
}
Check(C(S("L1"), H(4, 10000)) is Escalate, "max 4 attempts");

// ---- Flapping ----
Check(C(S("L1"), H(heals: 3, healedAgo: 120)) is Escalate { Step: var fl } && fl.Contains("coming back"), "returns within 10 min after 3 heals escalates");
Check(IsHeal(C(S("L1"), H(heals: 3, healedAgo: 700)), Scripts.Group, "L1"), "outside flap window acts");
Check(IsHeal(C(S("L1"), H(heals: 2, healedAgo: 60)), Scripts.Group, "L1"), "two heals is not flapping");
{ var hf = H(heals: 1, healedAgo: 60); hf.Failures = 2; hf.LastFailed = t0.AddSeconds(-30);
  Check(C(S("L1"), hf) is Escalate, "failed actions count toward flapping"); }
{ var ht = H(); ht.TimedOut = true; Check(C(S("L1"), ht) is Escalate { Step: var ts } && ts.Contains("half done"), "timed-out fix escalates"); }

// ---- Forbidden actions: exhaustive sweep ----
var evs = new[] { Array.Empty<(string, string)>(), t1, goodEv, [("peer", "ocean")], [("listener", "true")], [("world_running", "true")] };
var allowed = new HashSet<string> { "heal", "start", "stage", "abort-stale" };
foreach (var id in Playbook.Entries.Keys)
foreach (var cls in Enum.GetValues<SafetyClass>())
foreach (var ev in evs)
for (var a = 0; a <= 5; a++) {
    var d = Playbook.Classify(F(id, cls, ev: ev), H(a, 100000, firstAgo: 30), t0);
    if (d is not Act act) continue;
    Check(!act.Args.Any(Playbook.Forbidden.Contains), "no forbidden action from " + id);
    Check(allowed.Contains(act.Args[0]), id + " emits only heal/start/stage/abort-stale, got " + act.Args[0]);
    Check(cls != SafetyClass.Escalate, id + " never acts on host escalate");
}
foreach (var bad in new[] { "deploy", "force-unlock", "kill", "clear-travel-hold", "match-mainland", "fresh-world" }) Check(Playbook.Forbidden.Contains(bad), "forbidden list has " + bad);

// ---- Loop tests with fake runner and clock ----
string NewDir() { var d = Path.Combine(Path.GetTempPath(), "mgr-" + Guid.NewGuid().ToString("N")); Directory.CreateDirectory(d); return d; }
JsonElement J(string s) => JsonDocument.Parse(s).RootElement.Clone();
string Diag(params string[] findings) => "{\"schema\":1,\"ok\":true,\"group\":\"g\",\"state_dir_local\":true,\"findings\":[" + string.Join(",", findings) + "]}";
string Fd(string id, string cls = "safe", string region = "mainland", string ev = "{}") => $"{{\"id\":\"{id}\",\"region\":\"{region}\",\"class\":\"{cls}\",\"detail\":\"d\",\"evidence\":{ev},\"heal\":\"{id}\",\"step\":null}}";
var paths = new HostPaths("C:/g.json", "C:/store");

{   // heal works, finding disappears, journal + state written
    var dir = NewDir(); var clock = new FakeClock(t0);
    var runner = new FakeRunner();
    var diag = Diag(Fd("L1"));
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(diag), "", false) : new HostReply(0, J("{\"ok\":true,\"healed\":true,\"finding\":\"L1\"}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    await loop.Tick(default);
    Check(runner.Calls.Count == 2 && runner.Calls[1].Script == Scripts.Group && runner.Calls[1].Args.SequenceEqual(new[] { "--config", "C:/g.json", "heal", "--region", "mainland", "--finding", "L1" }), "loop heals L1 through shard_group with config prefix");
    Check(runner.Calls[0].Limit == TimeSpan.FromSeconds(30) && runner.Calls[1].Limit == TimeSpan.FromMinutes(2), "limits: diagnose 30s, heal 2m");
    var line = JsonDocument.Parse(File.ReadAllLines(ManagerFiles.Journal(dir)).Last()).RootElement;
    foreach (var k in new[] { "ts", "region", "finding", "class", "decision", "action", "result", "detail" }) Check(line.TryGetProperty(k, out _), "journal has " + k);
    Check(line.GetProperty("result").GetString() == "healed" && line.GetProperty("decision").GetString() == "act", "journal records heal");
    var st = JsonDocument.Parse(File.ReadAllText(ManagerFiles.State(dir))).RootElement;
    Check(st.GetProperty("schema").GetInt32() == 1 && st.GetProperty("tick").GetInt64() == 1, "state schema 1");
    var sf = st.GetProperty("regions").GetProperty("mainland").GetProperty("findings")[0];
    foreach (var k in new[] { "id", "class", "decision", "attempts", "first_seen", "next_at", "step" }) Check(sf.TryGetProperty(k, out _), "state finding has " + k);
    Check(st.TryGetProperty("escalations", out _) && st.TryGetProperty("pid", out _) && st.TryGetProperty("started", out _), "state top-level fields");
    Check(!File.Exists(ManagerFiles.State(dir) + ".tmp"), "state written atomically");
    diag = Diag(); clock.Now = t0.AddSeconds(30);
    await loop.Tick(default);
    Check(runner.Calls.Count == 3 && loop.History[("mainland", "L1")].Attempts == 1 && loop.History[("mainland", "L1")].GoneAt != null, "gone finding keeps its history");
    clock.Now = t0.AddMinutes(12); await loop.Tick(default);
    Check(!loop.History.ContainsKey(("mainland", "L1")), "healed history dropped after cool-down");
    Check(!loop.Busy, "idle when nothing found");
}

{   // refusal recorded, retried with backoff, never past bound, then escalates
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner();
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L2"))), "", false) : new HostReply(1, J("{\"ok\":false,\"healed\":false,\"refused\":\"holder alive\",\"finding\":\"L2\"}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    for (var i = 0; i < 40; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30); }
    Check(runner.Calls.Count(c => c.Args.Contains("heal")) == 4, "refused heal tried exactly 4 times " + runner.Calls.Count(c => c.Args.Contains("heal")));
    Check(File.ReadAllText(ManagerFiles.Journal(dir)).Contains("refused: holder alive"), "refusal journaled");
    var st = StateFile.Read(dir)!;
    Check(st.Escalations.Count == 1 && st.Escalations[0].Id == "L2" && st.Escalations[0].Step.Length > 0, "escalation in state with step");
    // ack resets so the operator can let it try again
    Commands.Send(dir, new ManagerCommand(1, "ack", "mainland", "L2", null));
    await loop.Tick(default);
    Check(runner.Calls.Count(c => c.Args.Contains("heal")) == 4 && File.ReadAllText(ManagerFiles.Journal(dir)).Contains("stale ack"), "ack without since rejected");
    Commands.Send(dir, new ManagerCommand(1, "ack", "mainland", "L2", null, st.Escalations[0].Since.AddSeconds(-60)));
    await loop.Tick(default);
    Check(runner.Calls.Count(c => c.Args.Contains("heal")) == 4, "ack for an older escalation rejected");
    Commands.Send(dir, new ManagerCommand(1, "ack", "mainland", "L2", null, StateFile.Read(dir)!.Escalations[0].Since));
    await loop.Tick(default);
    Check(runner.Calls.Count(c => c.Args.Contains("heal")) == 5 && !Directory.EnumerateFiles(ManagerFiles.Commands(dir)).Any(), "ack consumed and resets bound");
}

{   // one mutating call per region per tick; other regions still act
    var dir = NewDir(); var runner = new FakeRunner();
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L1"), Fd("L8"), Fd("L1", region: "ocean"))), "", false) : new HostReply(0, J("{\"ok\":true,\"healed\":false}"), "", false);
    var loop = new ReconcileLoop(runner, new FakeClock(t0), dir, paths);
    await loop.Tick(default);
    var acts = runner.Calls.Where(c => c.Args.Contains("heal")).ToList();
    Check(acts.Count == 2 && acts.Count(c => c.Args.Contains("mainland")) == 1, "one act per region per tick");
    Check(File.ReadAllText(ManagerFiles.Journal(dir)).Contains("deferred"), "second finding deferred");
}

{   // pause stops acts, observe continues; resume acts again
    var dir = NewDir(); var runner = new FakeRunner(); var clock = new FakeClock(t0);
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L1"))), "", false) : new HostReply(0, J("{\"ok\":true,\"healed\":false}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    Commands.Send(dir, new ManagerCommand(1, "pause", null, null, null));
    await loop.Tick(default);
    Check(loop.Paused && runner.Calls.Count == 1 && StateFile.Read(dir)!.Paused, "paused: observe only");
    Commands.Send(dir, new ManagerCommand(1, "resume", null, null, null));
    clock.Now += TimeSpan.FromMinutes(1);
    await loop.Tick(default);
    Check(!loop.Paused && runner.Calls.Count == 3, "resume acts");
}

{   // diagnose failure => P17 synthetic; no host-owned heal, so it escalates without acting
    var dir = NewDir(); var runner = new FakeRunner(); var clock = new FakeClock(t0);
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(-1, null, "", true) : new HostReply(0, J("{\"ok\":true,\"healed\":false}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    for (var i = 0; i < 5; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromMinutes(1); }
    Check(runner.Calls.All(c => c.Args.Contains("diagnose")), "P17 invents no heal");
    Check(StateFile.Read(dir)!.Escalations.Any(e => e.Id == "P17"), "P17 escalates after");
    runner.On = (s, a) => new HostReply(0, J("{\"schema\":1,\"ok\":false}"), "", false);
    var loop2 = new ReconcileLoop(runner, clock, NewDir(), paths);
    await loop2.Tick(default);
    Check(loop2.History.ContainsKey(("group", "P17")), "ok:false diagnose is P17");
}

{   // a no-fix escalation (T9) clears by itself once gone for the cool-down; one after a failed fix stays until ack
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner();
    var diag = Diag(Fd("T9", "escalate", "europe"), Fd("L2", region: "asia"));
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(diag), "", false) : new HostReply(1, J("{\"ok\":false,\"healed\":false,\"refused\":\"holder alive\"}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    for (var i = 0; i < 40; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30); }
    var esc = StateFile.Read(dir)!.Escalations;
    Check(esc.Any(e => e.Id == "T9") && esc.Any(e => e.Id == "L2"), "T9 and failed L2 escalate");
    diag = Diag();
    await loop.Tick(default);
    clock.Now += TimeSpan.FromMinutes(5); await loop.Tick(default);
    Check(StateFile.Read(dir)!.Escalations.Any(e => e.Id == "T9"), "T9 kept inside the cool-down");
    clock.Now += TimeSpan.FromMinutes(6); await loop.Tick(default);
    esc = StateFile.Read(dir)!.Escalations;
    Check(!esc.Any(e => e.Id == "T9") && !loop.History.ContainsKey(("europe", "T9")), "T9 cleared after the cool-down with no action");
    Check(esc.Any(e => e.Id == "L2"), "L2 after failed heals still waits for an ack");
    Check(File.ReadAllText(ManagerFiles.Journal(dir)).Contains("\"decision\":\"cleared\""), "auto-clear journaled");
    diag = Diag(Fd("T9", "escalate", "europe"));
    clock.Now += TimeSpan.FromMinutes(1); await loop.Tick(default);
    Check(StateFile.Read(dir)!.Escalations.Any(e => e.Id == "T9" && e.Since == clock.Now), "T9 coming back is a new escalation");
}

{   // flapping through the loop: healed 3 times, comes back within 10 min => escalate
    var dir = NewDir(); var runner = new FakeRunner(); var clock = new FakeClock(t0);
    var present = true;
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(present ? Diag(Fd("L1")) : Diag()), "", false) : new HostReply(0, J("{\"ok\":true,\"healed\":true}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    for (var i = 0; i < 3; i++) {
        present = true; await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30);
        present = false; await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30);
    }
    present = true; await loop.Tick(default);
    Check(runner.Calls.Count(c => c.Args.Contains("heal")) == 3, "no fourth heal while flapping");
    Check(StateFile.Read(dir)!.Escalations.Any(e => e.Id == "L1" && e.Step.Contains("coming back")), "flapping escalates");
}

{   // operator fixes run only from run_fix; host escalate-class never triggers them
    var dir = NewDir(); var runner = new FakeRunner();
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L8", "escalate", ev: "{\"listener\":true}"))), "", false) : new HostReply(0, J("{\"ok\":true}"), "", false);
    var loop = new ReconcileLoop(runner, new FakeClock(t0), dir, paths);
    await loop.Tick(default);
    Check(runner.Calls.Count == 1, "escalate-class finding: no action");
    Commands.Send(dir, new ManagerCommand(1, "run_fix", "mainland", "L8", "force-unlock"));
    await loop.Tick(default);
    Check(runner.Calls.Any(c => c.Script == Scripts.Group && c.Args.SequenceEqual(new[] { "--config", "C:/g.json", "force-unlock", "--region", "mainland" })), "run_fix force-unlock runs");
    var before = runner.Calls.Count;
    Commands.Send(dir, new ManagerCommand(1, "run_fix", "mainland", null, "deploy"));
    File.WriteAllText(Path.Combine(ManagerFiles.Commands(dir), "junk.json"), "{not json");
    await loop.Tick(default);
    Check(runner.Calls.Count == before + 1, "run_fix deploy refused (only diagnose ran)");
    var j = File.ReadAllText(ManagerFiles.Journal(dir));
    Check(j.Contains("rejected: unknown fix") && j.Contains("malformed command"), "bad commands journaled and dropped");
}

{   // region-scoped operator fixes stay on shard_group even when GaiaConfig is configured
    var dir = NewDir(); var runner = new FakeRunner();
    var gaiaPaths = paths with { GaiaConfig = "C:/mainland.json" };
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L8", "escalate", ev: "{\"listener\":true}"))), "", false) : new HostReply(0, J("{\"ok\":true}"), "", false);
    var loop = new ReconcileLoop(runner, new FakeClock(t0), dir, gaiaPaths);
    foreach (var fix in new[] { "kill", "unlock", "force-unlock" })
        Commands.Send(dir, new ManagerCommand(1, "run_fix", "ocean", "L8", fix));
    await loop.Tick(default);
    foreach (var fix in new[] { "kill", "unlock", "force-unlock" })
        Check(runner.Calls.Any(c => c.Script == Scripts.Group && c.Args.SequenceEqual(new[] { "--config", "C:/g.json", fix, "--region", "ocean" })), $"run_fix {fix} routes ocean through shard_group");
    Check(!runner.Calls.Any(c => c.Script == Scripts.Gaia || c.Args.Contains("C:/mainland.json")), "run_fix never hits single-host GaiaConfig");
    Check(gaiaPaths.Argv(Scripts.Gaia, "ocean", ["kill", "--region", "ocean"]) == null, "Argv refuses gaia_host kill --region");
    Check(gaiaPaths.Argv(Scripts.Gaia, "ocean", ["unlock", "--region", "ocean"]) == null, "Argv refuses gaia_host unlock --region");
    Check(gaiaPaths.Argv(Scripts.Gaia, "ocean", ["force-unlock", "--region", "ocean"]) == null, "Argv refuses gaia_host force-unlock --region");
    Check(gaiaPaths.Argv(Scripts.Gaia, "ocean", ["diagnose", "--region", "ocean"]) is { } diag && diag.SequenceEqual(["--config", "C:/mainland.json", "diagnose", "--region", "ocean"]), "Argv keeps gaia_host diagnose --region");
    Check(gaiaPaths.Argv(Scripts.Gaia, "", ["status"]) is { } stat && stat.SequenceEqual(["--config", "C:/mainland.json", "status"]), "Argv keeps gaia_host status");
}

{   // parse: unknown class treated as escalate; evidence flattened
    var f = ReconcileLoop.ParseFinding(J(Fd("L1", "weird", ev: "{\"players\":0,\"listener\":false}")))!;
    Check(f.Class == SafetyClass.Escalate && f.Ev("players") == "0" && f.Ev("listener") == "false", "parse finding");
    Check(ReconcileLoop.ParseFinding(J("{\"id\":\"L1\"}")) == null, "finding without region ignored");
    Check(HostRunner.ParseControl("noise\n{\"ok\":true}\ntrailer\n")?.GetProperty("ok").GetBoolean() == true, "control line is last { line");
    Check(HostRunner.ParseControl("no json") == null, "no control line");
}

{   // ManagerLock exclusion and release
    var dir = NewDir();
    var a = ManagerLock.TryAcquire(dir);
    Check(a != null && ManagerLock.TryAcquire(dir) == null, "second manager refused");
    a!.Dispose();
    using var b = ManagerLock.TryAcquire(dir);
    Check(b != null, "lock released with holder");
    var threw = false;
    try { await new ReconcileLoop(new FakeRunner(), new FakeClock(t0), dir, paths).RunAsync(default); } catch (InvalidOperationException) { threw = true; }
    Check(threw, "RunAsync refuses without the lock");
}

{   // RunAsync interval: 5s busy, 30s idle
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner();
    var n = 0;
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(n++ == 0 ? Diag(Fd("L4")) : Diag()), "", false) : new HostReply(0, null, "", false);
    using var cts = new CancellationTokenSource();
    clock.OnDelay = () => { if (clock.Delays.Count >= 2) cts.Cancel(); };
    await new ReconcileLoop(runner, clock, dir, paths).RunAsync(cts.Token);
    Check(clock.Delays.SequenceEqual(new[] { TimeSpan.FromSeconds(5), TimeSpan.FromSeconds(30) }), "busy 5s then idle 30s");
}

{   // journal rotation
    var dir = NewDir(); var j = new Journal(dir, rotateBytes: 200);
    for (var i = 0; i < 10; i++) j.Append(new JournalLine(t0, "r", "L1", "safe", "act", null, null, new string('x', 50)));
    Check(File.Exists(j.Path + ".1") && new FileInfo(j.Path).Length < 400, "journal rotates");
}


// ---- Ported verifier adversarial tests (/tmp/lx/verify-S4/advtests) ----
{
    Finding A(string id, params (string, string)[] ev) => new(id, "mainland", SafetyClass.BoundedRetry, "d", id, null, ev.ToDictionary(p => p.Item1, p => p.Item2));
    Decision CA(Finding f) => Playbook.Classify(f, FindingHistory.New(t0), t0);
    Check(CA(A("V6")) is not Act, "adv V6 with no players evidence does not act");
    Check(CA(A("L8")) is not Act, "adv L8 with no listener evidence does not act");
    Check(CA(A("L6")) is not Act, "adv L6 with no handover_live evidence does not act");
    Check(CA(A("V6", ("players", "unknown"))) is not Act, "adv V6 players=unknown");
    var h1 = FindingHistory.New(t0); h1.Attempts = 1;
    Check(Playbook.Classify(A("T1", ("transfer_id", "x"), ("phase", "Escrowed"), ("age_s", "1000"), ("peer", "r2")), h1, t0) is not Act, "adv T1 without peer_prepared evidence does not abort");
    Check(Playbook.Classify(A("T1", ("transfer_id", "x"), ("phase", "Escrowed"), ("age_s", "1000"), ("peer", "r2"), ("peer_prepared", "false"), ("peer_ack", "partial")), h1, t0) is Act, "adv T1 explicit not prepared aborts");
    Check(CA(A("P11")) is not Act, "adv P11 with no world_running evidence does not start");
    foreach (var heal in new[] { "", ",\"heal\":\"L1\"" }) {
        var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner(); var diag = 0;
        runner.On = (s, a) => {
            if (a.Contains("diagnose")) { diag++; return diag % 2 == 0 ? new HostReply(1, null, "flake", false)
                : new HostReply(0, J("{\"ok\":true,\"findings\":[{\"id\":\"L1\",\"region\":\"mainland\",\"class\":\"safe\"" + heal + "}]}"), "", false); }
            return new HostReply(1, J("{\"healed\":false}"), "", false);
        };
        var loop = new ReconcileLoop(runner, clock, dir, paths);
        for (var i = 0; i < 200; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30); }
        var n = runner.Calls.Count(c => c.Args.Contains("heal") && c.Args.Contains("L1"));
        Check(n <= 4, "adv L1 failing heal bounded under flaky diagnose (heals=" + n + ")");
        if (heal == "") { Check(n == 0, "adv no heal field from host: L1 never healed"); continue; }
        Check(n >= 1, "adv L1 heal did run");
        // gone for longer than the cool-down: still bounded, ever, until ack
        runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag()), "", false) : new HostReply(1, J("{\"healed\":false}"), "", false);
        for (var i = 0; i < 40; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30); }
        runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L1"))), "", false) : new HostReply(1, J("{\"healed\":false}"), "", false);
        for (var i = 0; i < 40; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromMinutes(5); }
        Check(runner.Calls.Count(c => c.Args.Contains("heal") && c.Args.Contains("L1")) == n, "adv failing heal not retried after a gap");
    }
}
{   // wait-row ceiling holds under flicker (first_seen kept)
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner(); var k = 0;
    runner.On = (s, a) => new HostReply(0, J(k++ % 2 == 0 ? Diag(Fd("V2", "bounded_retry")) : Diag()), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    for (var i = 0; i < 30; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30); }
    Check(StateFile.Read(dir)!.Escalations.Any(e => e.Id == "V2"), "V2 ceiling reached despite flicker");
}
{   // timeout of a heal is an escalation and is not retried
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner();
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L1"))), "", false) : new HostReply(-1, null, "", true);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    for (var i = 0; i < 10; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromMinutes(5); }
    Check(runner.Calls.Count(c => c.Args.Contains("heal")) == 1, "timed-out heal runs once");
    Check(StateFile.Read(dir)!.Escalations.Any(e => e.Id == "L1" && e.Step.Contains("half done")), "timeout escalated");
}
{   // T1 against the real S3 CLI: abort-stale subcommand first, then --store of the finding's region
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner();
    var row = "{\"transfer_id\":\"tx9\",\"channel\":\"out:ocean\",\"phase\":\"Escrowed\",\"age_s\":1200,\"peer\":\"ocean\",\"peer_pending_outbox\":1,\"hold_reason\":\"\",\"finding\":\"T1\"}";
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag("{\"id\":\"T1\",\"region\":\"land\",\"class\":\"bounded_retry\",\"detail\":\"d\",\"evidence\":" + row + ",\"heal\":null}")), "", false)
        : s == Scripts.Transfer ? new HostReply(0, J("{\"ok\":true,\"aborted\":true,\"transfer_id\":\"tx9\"}"), "", false) : new HostReply(0, J("{\"ok\":true}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, new HostPaths("C:/g.json", null, new Dictionary<string, string> { ["land"] = "C:/land.db", ["ocean"] = "C:/ocean.db" }));
    for (var i = 0; i < 3; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromMinutes(1); }
    var abc = runner.Calls.FirstOrDefault(c => c.Script == Scripts.Transfer);
    Check(abc.Args != null && abc.Args.SequenceEqual(new[] { "abort-stale", "--store", "C:/land.db", "--transfer", "tx9", "--min-age", "900", "--peer-store", "C:/ocean.db" }), "T1 abort-stale argv matches agent.py, with the peer's store");
    Check(File.ReadAllText(ManagerFiles.Journal(dir)).Contains("\"result\":\"healed\""), "aborted:true is success");
}
{   // T1 abort-stale needs the peer's own store: no peer store (or only the fallback) escalates, never aborts blind
    var p1 = new HostPaths("C:/g.json", "C:/fallback.db", new Dictionary<string, string> { ["land"] = "C:/land.db" });
    Check(p1.Argv(Scripts.Transfer, "land", ["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "ocean"]) == null, "no peer store -> no argv");
    Check(p1.Argv(Scripts.Transfer, "land", ["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer"]) == null, "dangling --peer -> no argv");
    var p2 = new HostPaths("C:/g.json", null,
        new Dictionary<string, string> { ["land"] = "C:/land.db", ["island"] = "C:/island.db", ["ocean"] = "C:/ocean.db" },
        new Dictionary<string, TransferAgentEndpoint> {
            ["ocean"] = new("http://127.0.0.1:1820", "C:/remote-tokens/ocean-transfer-token.txt"),
            ["blank"] = new("", "C:/remote-tokens/blank.txt"),
        });
    Check(p2.Argv(Scripts.Transfer, "land", ["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "ocean"])!
        .SequenceEqual(["abort-stale", "--store", "C:/land.db", "--transfer", "tx9", "--min-age", "900", "--peer-url", "http://127.0.0.1:1820", "--peer-token-file", "C:/remote-tokens/ocean-transfer-token.txt"]),
        "TransferAgents preferred over TransferStores -> --peer-url + --peer-token-file");
    Check(p2.Argv(Scripts.Transfer, "land", ["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "island"])!
        .SequenceEqual(["abort-stale", "--store", "C:/land.db", "--transfer", "tx9", "--min-age", "900", "--peer-store", "C:/island.db"]),
        "local peer without TransferAgents entry falls back to --peer-store");
    Check(p2.Argv(Scripts.Transfer, "land", ["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "blank"]) == null,
        "blank TransferAgentEndpoint url fails closed");
    Check(p2.Argv(Scripts.Transfer, "land", ["abort-stale", "--transfer", "tx9", "--min-age", "900", "--peer", "unknown"]) == null,
        "unknown peer fails closed even when TransferAgents is set");
    Check(C(F("T1", ev: [("transfer_id", "tx9"), ("phase", "Escrowed"), ("age_s", "1200"), ("channel", "in:ocean"), ("hold_reason", "")]), H(attempts: 1, lastAgo: 100)) is Escalate, "T1 without a known peer escalates");
    Check(C(F("T1", ev: [("transfer_id", "tx9"), ("phase", "Escrowed"), ("age_s", "1200"), ("channel", "out:ocean"), ("hold_reason", "")]), H(attempts: 1, lastAgo: 100)) is Act { Args: var ap } && ap[^2..].SequenceEqual(new[] { "--peer", "ocean" }), "T1 takes the peer from the channel");
}
{   // Players veto: a world-stopping act needs players=0 evidence; other acts are not vetoed by players
    var restart = new Act(Scripts.Group, ["restart", "--region", "mainland"]);
    Check(Playbook.Guard(F("V6", ev: ("players", "0")), restart) is Act, "restart with players=0 passes the guard");
    Check(Playbook.Guard(F("V6", ev: ("players", "2")), restart) is Escalate { Step: var vs } && vs.Contains("Players may be online"), "restart with players online is vetoed");
    Check(Playbook.Guard(F("V6"), restart) is Escalate, "restart without players evidence is vetoed");
    Check(Playbook.Guard(F("V6", ev: ("players", "null")), restart) is Escalate, "restart with unknown players is vetoed");
    Check(Playbook.Guard(F("V6", ev: ("players", "0")), new Act(Scripts.Group, ["stop", "--region", "mainland"])) is Act, "stop with players=0 passes");
    // Safe heals keep working on a busy region: the players count only gates world-stopping verbs.
    Check(IsHeal(C(F("L7", SafetyClass.Safe, ev: ("players", "5"))), Scripts.Group, "L7"), "L7 heals with players online");
    Check(IsAct(C(F("P11", ev: [("world_running", "false"), ("players", "0")])), Scripts.Group, "start"), "P11 start not vetoed");
}
{   // T1/T3 start reaching a world that is already up: not a failure, the next step can follow
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner();
    var row = "{\"transfer_id\":\"tx9\",\"channel\":\"out:ocean\",\"phase\":\"Escrowed\",\"age_s\":1200,\"peer\":\"ocean\",\"peer_pending_outbox\":1,\"hold_reason\":\"\",\"finding\":\"T1\"}";
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag("{\"id\":\"T1\",\"region\":\"land\",\"class\":\"bounded_retry\",\"detail\":\"d\",\"evidence\":" + row + ",\"heal\":null}")), "", false)
        : a.Contains("start") ? new HostReply(1, J("{\"ok\":false,\"refused\":{\"ocean\":\"the server is already running\"}}"), "", false)
        : new HostReply(0, J("{\"ok\":true,\"aborted\":true,\"transfer_id\":\"tx9\"}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, new HostPaths("C:/g.json", null, new Dictionary<string, string> { ["land"] = "C:/land.db", ["ocean"] = "C:/ocean.db" }));
    await loop.Tick(default);
    Check(File.ReadAllText(ManagerFiles.Journal(dir)).Contains("\"result\":\"already running\""), "start on a running world journals already running");
    Check(loop.History[("land", "T1")].Failures == 0, "already running is not a failure");
    clock.Now += TimeSpan.FromMinutes(1);
    await loop.Tick(default);
    Check(runner.Calls.Any(c => c.Script == Scripts.Transfer && c.Args[0] == "abort-stale"), "T1 moves on to abort-stale after the start");
}
{   // operator acks reset the retry bound but not the 24 h cap on automatic fixes
    var dir = NewDir(); var clock = new FakeClock(t0); var runner = new FakeRunner();
    runner.On = (s, a) => a.Contains("diagnose") ? new HostReply(0, J(Diag(Fd("L2"))), "", false) : new HostReply(1, J("{\"ok\":false,\"healed\":false,\"refused\":\"holder alive\",\"finding\":\"L2\"}"), "", false);
    var loop = new ReconcileLoop(runner, clock, dir, paths);
    int Heals() => runner.Calls.Count(c => c.Args.Contains("heal"));
    for (var round = 0; round < 5; round++) {
        for (var i = 0; i < 40; i++) { await loop.Tick(default); clock.Now += TimeSpan.FromSeconds(30); }
        if (StateFile.Read(dir)!.Escalations.FirstOrDefault(e => e.Id == "L2") is { } esc)
            Commands.Send(dir, new ManagerCommand(1, "ack", "mainland", "L2", null, esc.Since));
    }
    Check(Heals() == ReconcileLoop.CapActions, "acks never take a finding past the daily cap, got " + Heals());
    Check(StateFile.Read(dir)!.Escalations.Any(e => e.Id == "L2" && e.Step.Contains("automatic fixes")), "cap escalation names the cap");
    clock.Now += ReconcileLoop.CapWindow;
    Commands.Send(dir, new ManagerCommand(1, "ack", "mainland", "L2", null, StateFile.Read(dir)!.Escalations.First(e => e.Id == "L2").Since));
    await loop.Tick(default);
    Check(Heals() == ReconcileLoop.CapActions + 1, "after the window and an ack, fixes resume");
}
{   // HostRunner bounds post-kill pipe draining when a detached grandchild keeps stdout/stderr open
    string? FindPython() {
        foreach (var dir in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator)) {
            if (dir.Length == 0 || dir.Contains("WindowsApps", StringComparison.OrdinalIgnoreCase)) continue;
            foreach (var name in new[] { "python3", "python3.exe", "python.exe" }) {
                var path = Path.Combine(dir, name);
                if (Path.IsPathFullyQualified(path) && File.Exists(path)) return path;
            }
        }
        return null;
    }
    var python = FindPython();
    if (python == null) {
        Console.WriteLine("SKIP: HostRunner pipe-drain regression test needs python3 on PATH.");
    } else {
        var dir = NewDir();
        var scriptPath = Path.Combine(dir, "hold_pipes.py");
        var pidPath = Path.Combine(dir, "grandchild.pid");
        const int holdSeconds = 45;
        File.WriteAllText(scriptPath, $$"""
            import pathlib, subprocess, sys, time
            pid_file = pathlib.Path(sys.argv[1])
            grandchild = subprocess.Popen(
                [sys.executable, "-I", "-B", "-c", "import time; time.sleep({{holdSeconds}})"],
                stdin=subprocess.DEVNULL,
                stdout=sys.stdout,
                stderr=sys.stderr,
                start_new_session=(sys.platform != "win32"),
                creationflags=(subprocess.CREATE_NEW_PROCESS_GROUP if sys.platform == "win32" else 0),
            )
            pid_file.write_text(str(grandchild.pid), encoding="utf-8")
            sys.stdout.write('{"spawned":true}\n')
            sys.stdout.flush()
            time.sleep({{holdSeconds}})
            """);
        int? grandchildPid = null;
        try {
            var runner = new HostRunner(new Dictionary<string, string> { ["hold"] = scriptPath }, python);
            var limit = TimeSpan.FromSeconds(2);
            var sw = Stopwatch.StartNew();
            var reply = await runner.Run("hold", [pidPath], limit, CancellationToken.None);
            sw.Stop();
            Check(File.Exists(pidPath), "pipe-drain grandchild pid written");
            grandchildPid = int.Parse(File.ReadAllText(pidPath).Trim());
            var grandchildAlive = false;
            try {
                using var g = Process.GetProcessById(grandchildPid.Value);
                grandchildAlive = !g.HasExited;
            } catch (ArgumentException) { }
            Check(grandchildAlive, "pipe-drain grandchild stayed alive holding pipes open");
            Check(reply.TimedOut && reply.Exit == -1 && reply.Json == null && reply.Stderr == "", "pipe-drain timed out reply");
            Check(sw.Elapsed < TimeSpan.FromSeconds(25), "pipe-drain bounded below grandchild lifetime, elapsed " + sw.Elapsed);
        } finally {
            if (grandchildPid is { } pid) {
                try {
                    using var g = Process.GetProcessById(pid);
                    if (!g.HasExited) { g.Kill(entireProcessTree: true); g.WaitForExit(5000); }
                } catch (ArgumentException) { }
                catch (InvalidOperationException) { }
            }
            try { Directory.Delete(dir, recursive: true); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }
}
{
    // Object refusal (shard_group {"ok": true, "accepted": {}, "refused": {"gaia": "reason"}}) must count as failure, never healed.
    var dir = Path.Combine(Path.GetTempPath(), "mgr-audit-" + Guid.NewGuid().ToString("N"));
    try {
        var clock = new FakeClock(new DateTimeOffset(2026, 12, 25, 0, 0, 0, TimeSpan.Zero));
        var runner = new FakeRunner();
        runner.On = (script, args) => {
            if (args.Contains("diagnose"))
                return new HostReply(0, JsonDocument.Parse("{\"ok\":true,\"findings\":[{\"id\":\"P5\",\"region\":\"gaia\",\"class\":\"bounded_retry\",\"detail\":\"not staged\",\"evidence\":{\"players\":\"0\"}}]}").RootElement.Clone(), "", false);
            return new HostReply(0, JsonDocument.Parse("{\"ok\":true,\"accepted\":{},\"refused\":{\"gaia\":\"build lock held\"}}").RootElement.Clone(), "", false);
        };
        var auditPaths = new HostPaths("group.json", "gaia.json", new Dictionary<string, string>());
        var loop = new ReconcileLoop(runner, clock, dir, auditPaths);
        await loop.Tick(CancellationToken.None);
        var journalLines = File.ReadAllLines(ManagerFiles.Journal(dir));
        Check(journalLines.Any(l => l.Contains("\"refused: gaia: build lock held\"")), "object refusal recorded as failure, got: " + string.Join(" | ", journalLines));
        Check(!journalLines.Any(l => l.Contains("\"healed\"")), "object refusal must never be recorded as healed");

        // runner throwing an IOException records failure without crashing Tick (fresh dir since P5 has max 1 attempt)
        var dirThrow = Path.Combine(dir, "throw");
        var loopThrow = new ReconcileLoop(runner, clock, dirThrow, auditPaths);
        runner.On = (script, args) => {
            if (args.Contains("diagnose"))
                return new HostReply(0, JsonDocument.Parse("{\"ok\":true,\"findings\":[{\"id\":\"P5\",\"region\":\"gaia\",\"class\":\"bounded_retry\",\"detail\":\"not staged\",\"evidence\":{\"players\":\"0\"}}]}").RootElement.Clone(), "", false);
            throw new IOException("spawn failed");
        };
        await loopThrow.Tick(CancellationToken.None);
        journalLines = File.ReadAllLines(ManagerFiles.Journal(dirThrow));
        Check(journalLines.Any(l => l.Contains("error: spawn failed")), "runner exception captured cleanly in journal");

        // run_fix records refusal detail in journal
        Commands.Send(dir, new ManagerCommand(1, "run_fix", "gaia", null, "unlock"));
        runner.On = (script, args) => {
            if (args.Contains("diagnose"))
                return new HostReply(0, JsonDocument.Parse("{\"ok\":true,\"findings\":[]}").RootElement.Clone(), "", false);
            return new HostReply(0, JsonDocument.Parse("{\"ok\":true,\"accepted\":{},\"refused\":{\"gaia\":\"busy\"}}").RootElement.Clone(), "", false);
        };
        clock.Now = clock.Now.AddMinutes(1);
        await loop.Tick(CancellationToken.None);
        journalLines = File.ReadAllLines(ManagerFiles.Journal(dir));
        Check(journalLines.Any(l => l.Contains("refused: gaia: busy")), "run_fix object refusal recorded accurately");

        // HostRunner.ParseControl skips malformed trailing line starting with '{'
        var parsed = HostRunner.ParseControl("{\"ok\":true,\"regions\":{}}\n{not json debug trace");
        Check(parsed is { ValueKind: JsonValueKind.Object } po && po.GetProperty("ok").GetBoolean(), "ParseControl skips trailing non-JSON brace line");

        // StateFile Read/Write roundtrip with atomic retry helper
        var state = new ManagerState(1, 123, clock.Now, 7, false, new Dictionary<string, StateRegion>(), []);
        StateFile.Write(dir, state);
        var loaded = StateFile.Read(dir);
        Check(loaded?.Tick == 7 && loaded.Pid == 123, "StateFile atomic roundtrip");
        File.WriteAllText(ManagerFiles.State(dir), "{corrupt");
        Check(StateFile.Read(dir) == null, "StateFile returns null on corrupt json");
    } finally {
        try { Directory.Delete(dir, recursive: true); } catch (IOException) { }
    }
}
await HeadlessCliTests.RunAsync(Check, t0);
Console.WriteLine($"Manager tests passed: {assertions} assertions");

sealed class FakeClock(DateTimeOffset now) : IClock {
    public DateTimeOffset Now { get; set; } = now;
    public List<TimeSpan> Delays { get; } = [];
    public Action? OnDelay { get; set; }
    public Task Delay(TimeSpan span, CancellationToken ct) {
        Delays.Add(span); Now += span; OnDelay?.Invoke();
        ct.ThrowIfCancellationRequested();
        return Task.CompletedTask;
    }
}

sealed class FakeRunner : IHostRunner {
    public List<(string Script, string[] Args, TimeSpan Limit)> Calls { get; } = [];
    public Func<string, string[], HostReply> On { get; set; } = (_, _) => new HostReply(0, null, "", false);
    public Task<HostReply> Run(string script, IReadOnlyList<string> args, TimeSpan limit, CancellationToken ct) {
        var a = args.ToArray();
        Calls.Add((script, a, limit));
        return Task.FromResult(On(script, a));
    }
}
