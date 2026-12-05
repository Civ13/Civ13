namespace Civ13.ServerManagement.Manager;

// Per (region, finding id) memory kept by the loop (DESIGN.md sec. 2.2).
public sealed class FindingHistory {
    public int Attempts { get; set; }
    public DateTimeOffset FirstSeen { get; set; }
    public DateTimeOffset? LastAction { get; set; }
    public int Heals { get; set; }
    public DateTimeOffset? LastHealed { get; set; }
    public DateTimeOffset? GoneAt { get; set; }
    // Failed or refused actions; they count toward flapping and the bound like successes.
    public int Failures { get; set; }
    public DateTimeOffset? LastFailed { get; set; }
    // A heal or start that hit its time limit may have left half-done state: escalate until acked.
    public bool TimedOut { get; set; }
    public static FindingHistory New(DateTimeOffset now) => new() { FirstSeen = now };
}

public enum AutoKind { None, Info, Heal, Wait, Custom }

public sealed record Entry(string Id, AutoKind Kind, string Step, string HealScript = Scripts.Gaia, int MaxAttempts = 4, TimeSpan? Ceiling = null);

public static class Playbook {
    public static readonly TimeSpan[] Backoff = [TimeSpan.FromSeconds(5), TimeSpan.FromSeconds(15), TimeSpan.FromSeconds(60), TimeSpan.FromSeconds(300)];
    public static readonly TimeSpan FlapWindow = TimeSpan.FromMinutes(10);
    public const int FlapHeals = 3;
    public static readonly TimeSpan EscrowMinAge = TimeSpan.FromMinutes(15);

    // Never emitted by the playbook; only an operator run_fix command may run the confirmed ones.
    public static readonly IReadOnlySet<string> Forbidden = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        "deploy", "continue", "deploy-continue", "force-unlock", "kill", "force-restart", "clear-travel-hold", "clear_hold",
        "match-mainland", "fresh-world", "group-fresh-world", "update-unsaved", "update-offline", "credentials", "set-credentials",
        "publish-verified-access", "consume-verified-access", "config-apply", "merge",
    };

    // Verbs that stop, restart or replace a running world: only ever acted on with players=0 evidence.
    public static readonly IReadOnlySet<string> WorldVerbs = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        "stop", "restart", "handover", "auto-handover", "update", "update-handover", "update-unsaved", "kill", "force-restart", "freeze",
    };

    static Entry E(string id, AutoKind k, string step, string script = Scripts.Gaia, int max = 4, TimeSpan? ceiling = null) => new(id, k, step, script, max, ceiling);
    static readonly string G = Scripts.Group;

    public static readonly IReadOnlyDictionary<string, Entry> Entries = new Entry[] {
        E("L1", AutoKind.Heal, "Confirm the worker pid is gone, then Unlock", G),
        E("L2", AutoKind.Heal, "Confirm no action is running, then Unlock", G),
        E("L3", AutoKind.None, "Check the clock, confirm the worker pid is gone, then Unlock"),
        E("L4", AutoKind.Wait, "Confirm the pid is not the worker, then Unlock", ceiling: TimeSpan.FromHours(1)),
        E("L5", AutoKind.Heal, "Confirm no stage is running, then Unlock the group", G),
        E("L6", AutoKind.Heal, "Confirm no handover is running, then Unlock the group", G),
        E("L7", AutoKind.Heal, "Remove the install-after-stage marker by restaging", G),
        E("L8", AutoKind.Heal, "A listener is up: use Force unlock only after confirming the world is down", G),
        E("L9", AutoKind.Heal, "Close any git or editor using the worktree, then retry", G),
        E("L10", AutoKind.None, "Move state_dir to a local disk"),
        E("L11", AutoKind.Info, "Another launcher holds launcher.lock"),
        E("T1", AutoKind.Custom, "Start the destination region, or review the transfer before aborting", G, max: 2),
        E("T2", AutoKind.None, "Ask the source world to save, then check the transfer"),
        E("T3", AutoKind.Custom, "Peer region is held or refuses to start: start it by hand", G, max: 2),
        E("T4", AutoKind.Custom, "Restore or start the destination region", G, max: 1),
        E("T5", AutoKind.None, "Ask the destination to save; if it never lands, add an arrival gate"),
        E("T6", AutoKind.None, "Review the rollback effects, then clear_hold"),
        E("T7", AutoKind.Info, "travel_hold over 15 min: report as a DM bug"),
        E("T8", AutoKind.None, "Coordinator down: restart the host service from the launcher, then check the host log"),
        E("T9", AutoKind.None, "Read relay-errors.jsonl and resolve the transfer error"),
        E("V1", AutoKind.Wait, "Handover timed out: check the standby, then Unlock the group", ceiling: TimeSpan.FromMinutes(10)),
        E("V2", AutoKind.Wait, "Check which process holds the port", ceiling: TimeSpan.FromMinutes(5)),
        E("V3", AutoKind.None, "Confirm the version on the next restart or handover"),
        E("V4", AutoKind.Heal, "Restart the world so it reports its revision", G),
        E("V5", AutoKind.Wait, "World not ready: check the world log; never restart with players on", ceiling: TimeSpan.FromMinutes(15)),
        E("V6", AutoKind.None, "Update or hand over when the region is empty"),
        E("V7", AutoKind.Heal, "Restage after clearing the failed stage", G),
        E("V8", AutoKind.Wait, "Fix the mainland first", ceiling: TimeSpan.FromMinutes(30)),
        E("P1", AutoKind.None, "Action ran past its limit: check the action log, then Unlock"),
        E("P2", AutoKind.None, "Build lock ran past its limit: check the build log, then Unlock"),
        E("P3", AutoKind.Custom, "Update is waiting: stage by hand and review the log", G),
        E("P4", AutoKind.Info, "Handover deferred"),
        E("P5", AutoKind.Custom, "Nothing staged: run Stage and read the log", G, max: 1),
        E("P11", AutoKind.Custom, "Start failed: read the world log", G, max: 1),
        E("P13", AutoKind.None, "Transfer agent down: restart the host service from the launcher, then check the host log"),
        E("P14", AutoKind.None, "Coordinator down: restart the host service from the launcher, then check the host log"),
        E("P17", AutoKind.None, "Diagnose is unavailable: restart the host service from the launcher, then check the host"),
        E("P19", AutoKind.None, "Host script cut off: start the host service from the launcher, then check the host"),
        E("P22", AutoKind.Info, "Ended-world save locks are healed by the host"),
    }.Concat(new[] { "P6", "P7", "P8", "P9", "P10", "P12", "P15", "P16", "P18", "P20", "P21", "P23" }
        .Select(id => E(id, AutoKind.None, "See the diagnosis step for " + id)))
     .ToDictionary(e => e.Id);

    // Heal IDs the hosts in this tree accept (gaia_host Host.HEALS, shard_group GROUP_HEALS). shard_group heal
    // forwards the gaia_host ones, so every heal goes through shard_group with the group config.
    public static readonly IReadOnlySet<string> GaiaHeals = new HashSet<string> { "L1", "L2", "L8", "V4" };
    public static readonly IReadOnlySet<string> GroupHeals = new HashSet<string> { "L5", "L6", "L7", "L9", "V7" };
    public static bool HostOwnsHeal(string id) => GaiaHeals.Contains(id) || GroupHeals.Contains(id);
    // A heal row whose host finding is not yet healable (no heal field / not proven) waits this long, then escalates.
    public static readonly TimeSpan HostWaitCeiling = TimeSpan.FromHours(1);

    public static Decision Classify(Finding f, FindingHistory h, DateTimeOffset now) => Guard(f, Decide(f, h, now));

    // The last word on any decision, whatever row produced it: forbidden verbs and the players veto.
    public static Decision Guard(Finding f, Decision d) {
        if (d is Act a && a.Args.Any(Forbidden.Contains))
            return new Escalate("Refused forbidden action " + string.Join(' ', a.Args) + ": " + StepOf(f));
        // Players veto: anything that would stop or restart a world needs proof nobody is on it. The host
        // reports "players" on every region finding (gaia_host diagnose); missing or unknown is not proof.
        if (d is Act w && WorldVerbs.Contains(w.Args[0]) && f.Ev("players") != "0")
            return new Escalate($"Players may be online in {f.Region} ({f.Ev("players") ?? "count unknown"}): {StepOf(f)}");
        return d;
    }

    static string StepOf(Finding f) => f.Step ?? (Entries.TryGetValue(f.Id, out var e) ? e.Step : "Read the finding detail and resolve it by hand");

    static int Actions(FindingHistory h) => h.Heals + h.Failures;
    static DateTimeOffset? LastOutcome(FindingHistory h) =>
        h.LastHealed is { } a && h.LastFailed is { } b ? (a > b ? a : b) : h.LastHealed ?? h.LastFailed;

    static Decision Decide(Finding f, FindingHistory h, DateTimeOffset now) {
        if (!Entries.TryGetValue(f.Id, out var e)) return new Escalate($"Unknown finding {f.Id}: {f.Step ?? f.Detail}");
        if (e.Kind == AutoKind.Info) return new Info(f.Detail.Length > 0 ? f.Detail : e.Step);
        if (h.TimedOut) return new Escalate($"The last fix for {f.Id} ran past its time limit and may be half done: {StepOf(f)}");
        // The host's class can only be made stricter.
        if (f.Class == SafetyClass.Escalate || e.Kind == AutoKind.None || Vetoed(f)) return new Escalate(StepOf(f));
        if (Actions(h) >= FlapHeals && LastOutcome(h) is { } last0 && now - last0 <= FlapWindow)
            return new Escalate($"Keeps coming back after {Actions(h)} fixes: {StepOf(f)}");
        if (e.Ceiling is { } c && now - h.FirstSeen >= c) return new Escalate(StepOf(f));
        if (e.Kind == AutoKind.Wait) return new Wait(now + Backoff[Math.Min(h.Attempts, Backoff.Length - 1)]);
        if (h.Attempts >= e.MaxAttempts) return new Escalate(StepOf(f));
        if (e.Kind == AutoKind.Heal && !Proven(f)) {
            // The host has not offered this heal (or the proof is missing): let its own rule run, bounded.
            if (now - h.FirstSeen >= HostWaitCeiling) return new Escalate(StepOf(f));
            return new Wait(now + Backoff[^1]);
        }
        if (h.LastAction is { } last && h.Attempts > 0) {
            var until = last + Backoff[Math.Min(h.Attempts - 1, Backoff.Length - 1)];
            if (now < until) return new Wait(until);
        }
        return e.Kind == AutoKind.Heal ? HealAct(f) : Custom(f, h);
    }

    static bool Is(Finding f, string key, string value) => f.Ev(key) == value;

    // Evidence that makes any automatic action unsafe, even when the host said otherwise.
    static bool Vetoed(Finding f) =>
        (f.Id.StartsWith('L') && Is(f, "state_dir_local", "false"))
        || Is(f, "listener", "true") || Is(f, "handover_live", "true") || Is(f, "arrival_turf", "false");

    // Act only on proof: the host must offer exactly this heal, own it, and row-specific evidence must be present.
    // Missing evidence never counts as safe.
    static bool Proven(Finding f) {
        if (!HostOwnsHeal(f.Id) || f.Heal != f.Id) return false;
        return f.Id switch {
            // L8: host class safe means it checked listener, server pid and action lock; else explicit listener=false.
            "L8" => f.Class == SafetyClass.Safe || Is(f, "listener", "false"),
            "L6" => f.Class == SafetyClass.Safe || Is(f, "handover_live", "false"),
            "V4" => f.Class == SafetyClass.Safe && (f.Ev("running") ?? f.Ev("world_revision")) is { Length: 40 } rev && rev.All(Uri.IsHexDigit),
            _ => f.Class == SafetyClass.Safe,
        };
    }

    static Act HealAct(Finding f) => new(Scripts.Group, ["heal", "--region", f.Region, "--finding", f.Id]);
    static Act Start(string region) => new(Scripts.Group, ["start", "--region", region]);
    static bool Empty(string? v) => v == null || v == "" || v == "null";

    static Decision Custom(Finding f, FindingHistory h) {
        var peer = f.Ev("peer");
        switch (f.Id) {
            case "T1": {
                // Rows from agent.py stuck: transfer_id, channel (out:peer), phase, age_s, peer, peer_pending_outbox, hold_reason.
                if (h.Attempts == 0 && !Empty(peer)) return Start(peer!);
                var id = f.Ev("transfer_id");
                var escrowed = f.Ev("phase") == "Escrowed";
                var old = double.TryParse(f.Ev("age_s"), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var age) && age >= EscrowMinAge.TotalSeconds;
                // Proof that the peer's PREPARE is not applied: explicit peer_prepared=false, or (S3's rule) an outgoing
                // Escrowed transfer, whose phase would have moved on had PREPARE arrived. abort-stale rechecks the outbox.
                var notPrepared = Is(f, "peer_prepared", "false") || (!Is(f, "peer_prepared", "true") && (f.Ev("channel")?.StartsWith("out:") ?? false));
                // The peer whose store is checked: the row's peer, else the channel's ("out:peer").
                var dest = !Empty(peer) ? peer : f.Ev("channel") is { } ch && ch.StartsWith("out:") ? ch[4..] : null;
                if (Empty(id) || Empty(dest) || !escrowed || !old || !notPrepared || !Empty(f.Ev("hold_reason")) && f.Ev("hold_reason") != null) return new Escalate(StepOf(f));
                // --peer becomes --peer-store (the peer's own store): agent.py reads it to confirm the peer has not
                // taken the ESCROW, so has not sent PREPARE (DESIGN 3.3), and refuses when it cannot.
                return new Act(Scripts.Transfer, ["abort-stale", "--transfer", id!, "--min-age", ((int)EscrowMinAge.TotalSeconds).ToString(), "--peer", dest!]);
            }
            case "T3":
                if (Empty(peer) || f.Ev("hold_reason") is not { } hr || !Empty(hr) || Is(f, "peer_refuses", "true")
                    || !(int.TryParse(f.Ev("peer_pending_outbox"), out var n) && n > 0)) return new Escalate(StepOf(f));
                return Start(peer!);
            case "T4":
                return Empty(peer) ? new Escalate(StepOf(f)) : Start(peer!);
            case "P3": case "P5":
                return new Act(Scripts.Group, ["stage", "--region", f.Region]);
            case "P11":
                return Is(f, "world_running", "false") ? Start(f.Region) : new Escalate(StepOf(f));
        }
        return new Escalate(StepOf(f));
    }
}
