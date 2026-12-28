// Runs the candidate snapshot broker in the full game build, on made-up members only.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/persistence_snapshot_broker/probe.dm 60
/world
	hub = ""
	hub_password = ""
	visibility = 0
/world/OpenPort(port)
	if(port == "none")
		return ..()
	return FALSE
/world/New()
	OpenPort("none")
	sleep(1)
	broker_probe()

var/global/list/broker_probe_failures

/proc/broker_check(ok, what)
	if(ok) return
	if(!broker_probe_failures) broker_probe_failures = list()
	broker_probe_failures += what
	world.log << "FAIL [what]"

/proc/broker_members(path = "a", size = 10)
	var/sha = ""
	for(var/i = 1 to 64) sha += "a"
	return list(new /datum/snapshot_broker_member("level", "z1", path, size, sha), new /datum/snapshot_broker_member("metadata", "metadata", "meta", 5, sha))

/proc/broker_probe_run()
	var/datum/snapshot_broker_journal/J = new
	broker_check(!J.publish("g1", list()), "empty member set published")
	broker_check(!J.publish("g1", broker_members() + "junk"), "foreign member published")
	broker_check(!J.publish("g1", broker_members() + broker_members()), "duplicate member published")
	broker_check(!J.publish("g1", broker_members("a", 1.5)), "fractional size published")
	var/list/M = broker_members()
	broker_check(J.publish("g1", M), "publish refused")
	broker_check(!J.publish("g1", broker_members("a", 11)), "generation rewritten")
	// Seven digit sizes: a rounded signature would accept these as equal.
	broker_check(J.publish("big", broker_members("a", 12345678)), "large publish refused")
	broker_check(!J.reserve_restore("big-op", "big", "w", "p", broker_members("a", 12345679)), "nearby size matched")

	broker_check(!J.reserve_restore("o0", "missing", "w", "p", broker_members()), "unpublished generation reserved")
	broker_check(!J.reserve_restore("o0", "g1", "w", "p", broker_members("a", 11)), "wrong members reserved")
	var/datum/snapshot_broker_selection/S = J.reserve_restore("o1", "g1", "w", "p", broker_members())
	broker_check(S, "reservation refused")
	broker_check(S.is_bound("o1", "g1", "p", "w") && !S.is_bound("o1", "g1", "p2", "w"), "selection binding")
	broker_check(!J.reserve_restore("o1", "g1", "w2", "p", broker_members()), "operation reused for another world")
	var/datum/snapshot_broker_selection/S2 = J.reserve_restore("o1", "g1", "w", "p2", broker_members())
	broker_check(S2 && S2 != S && S2.recovery_id == S.recovery_id, "retry keeps its recovery record")

	// A published generation is fixed: nobody holding a member can change it.
	var/datum/snapshot_broker_member/held = M[1]
	held.backing_path = "elsewhere"
	var/datum/snapshot_broker_member/seen = S.read_level("z1")
	broker_check(seen && seen.backing_path == "a", "publisher changed a published member")
	if(seen) seen.backing_path = "tampered"
	seen = S2.read_level("z1")
	broker_check(seen && seen.backing_path == "a", "one reader changed another reader's member")

	// Nor can a reader change what its own next read returns.
	if(seen) seen.backing_path = "tampered"
	seen = S2.read_level("z1")
	broker_check(seen && seen.backing_path == "a", "a reader changed its own selection")
	seen = S2.read_metadata()
	if(seen) seen.backing_path = "tampered"
	seen = S2.read_metadata()
	broker_check(seen && seen.backing_path == "meta", "a reader changed its own metadata")

	// Each state follows the one before it, and only finalize_restore() ends it.
	broker_check(!J.mark_restore_verified("o1", S.recovery_id, "p2"), "verified before any mutation")
	broker_check(!J.advance_state("o1", S.recovery_id, "p2", "finalized"), "finalized without a decision")
	broker_check(!J.finalize_restore("o1", S.recovery_id, "p2", "accept"), "finalized unverified")
	broker_check(!J.mark_mutation_started("o1", "rec-99", "p2"), "wrong recovery accepted")
	broker_check(J.mark_mutation_started("o1", S.recovery_id, "p2") && J.mark_mutation_started("o1", S.recovery_id, "p2"), "mutation start retry")
	broker_check(length(J.recover_pending()) == 1, "pending restore listed")
	broker_check(J.mark_restore_verified("o1", S.recovery_id, "p2"), "verify refused")
	broker_check(!J.mark_mutation_started("o1", S.recovery_id, "p2"), "state went back")
	broker_check(S.close_once() && !S.close_once() && !S.read_level("z1") && S2.read_level("z1"), "selection closes once, alone")
	broker_check(J.finalize_restore("o1", S.recovery_id, "p2", "accept") && J.finalize_restore("o1", S.recovery_id, "p2", "accept"), "finalize retry")
	broker_check(!J.finalize_restore("o1", S.recovery_id, "p2", "reject"), "decision overwritten")
	broker_check(!length(J.recover_pending()), "finalized restore still pending")

	// The policy, as gameticker.loadmap() calls it.
	broker_check(map_storage && !map_storage.restore_policy, "a restore policy is installed by default")
	var/datum/persistence_restore_policy/snapshot_broker/P = new(J, "o2", "g1", "w", "p", broker_members())
	var/datum/persistence_restore_attempt/snapshot_broker/A = P.begin_attempt(map_storage)
	broker_check(istype(A) && A.storage == map_storage && A.policy == P, "attempt binding")
	var/datum/persistence_restore_failure/F = A.fail("preflight", "x", FALSE)
	broker_check(F && F.attempt == A && !F.recovery_retained, "failure before the journal moved")
	broker_check(A.before_mutation() == TRUE, "mutation refused")
	F = A.fail("clear", "x", FALSE)
	broker_check(F.recovery_retained, "journal holds recovery but the receipt denies it")
	broker_check(A.release_transients() == TRUE && !A.before_mutation(), "closed attempt may still mutate")
	broker_check(length(J.recover_pending()) == 1, "release dropped recovery")
	broker_check(!A.finalize("accept") && A.verify_restored() && A.finalize("accept"), "attempt finalize order")
	// A second process takes the restore over: the first one can no longer act.
	P = new(J, "o3", "g1", "w", "p", broker_members())
	var/datum/persistence_restore_attempt/snapshot_broker/old = P.begin_attempt(map_storage)
	broker_check(old && old.before_mutation(), "first holder refused")
	P = new(J, "o3", "g1", "w", "p2", broker_members())
	var/datum/persistence_restore_attempt/snapshot_broker/taken = P.begin_attempt(map_storage)
	broker_check(!old.before_mutation() && !old.verify_restored() && !old.finalize("reject"), "replaced holder can still act")
	broker_check(taken && taken.before_mutation() && taken.verify_restored() && !old.finalize("reject") && taken.finalize("accept"), "new holder refused")
	// A manifest with junk in it is refused, not tidied into a good one.
	P = new(J, "o4", "g1", "w", "p", broker_members() + "junk")
	broker_check(!P.begin_attempt(map_storage), "malformed manifest reserved")
	A.journal = new
	F = A.fail("world", "x", TRUE)
	broker_check(!F.recovery_retained, "recovery claimed with no journal record")

/proc/broker_probe()
	try
		broker_probe_run()
	catch(var/exception/e)
		broker_check(FALSE, "runtime [e] [e.file]:[e.line]")
	text2file(json_encode(list("failures" = length(broker_probe_failures), "failed" = broker_probe_failures)), "result.json")
	shutdown()
