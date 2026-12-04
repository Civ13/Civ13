// Production queue contract probe. Included only by the isolated observe fixture.
/proc/observe_action_contract_checks()
	var/datum/agent_character/C = observe_character(22, 22, "Receipt worker")
	var/datum/agent_identity/A = observe_identity()
	var/list/first = observe_call("observe", C, list())
	var/guard = first["queue"]["guard"]
	var/list/request = list("guard" = guard, "_request_id" = "synthetic-request-1", "actions" = list(list("do" = "face", "dir" = "north")))
	var/list/accepted = observe_call("queue", C, request)
	observe_check(islist(accepted) && accepted["state"] == "accepted" && accepted["request_id"] == "synthetic-request-1", "a guarded queue returns acceptance, not completion")
	var/serial = C.queue_serial
	var/replayed = observe_call("queue", C, request)
	observe_check(istext(replayed) && findtext(replayed, "stale_action") && C.queue_serial == serial, "duplicate guarded request cannot enqueue again")
	sleep(5)
	var/list/state = C.queue_state()
	var/list/receipts = state["results"]
	observe_check(receipts.len == 1 && receipts[1]["state"] == "completed" && receipts[1]["request_id"] == "synthetic-request-1", "completion retains the accepted request identity")
	first = observe_call("observe", C, list())
	request["guard"] = first["queue"]["guard"]
	var/duplicate = observe_call("queue", C, request)
	observe_check(istext(duplicate) && findtext(duplicate, "duplicate_action") && C.queue_serial == serial, "duplicate request id cannot reuse a fresh observation")
	first = observe_call("observe", C, list())
	guard = first["queue"]["guard"]
	observe_call("observe", C, list())
	request = list("guard" = guard, "_request_id" = "synthetic-old", "actions" = list(list("do" = "face", "dir" = "south")))
	var/stale = observe_call("queue", C, request)
	observe_check(istext(stale) && findtext(stale, "stale_action") && C.queue_serial == serial, "out-of-order observation guard is rejected without queue mutation")
	first = observe_call("observe", C, list())
	C.queue_guard_at = world.time - AGENT_QUEUE_GUARD_TTL - 1
	request["guard"] = first["queue"]["guard"]
	stale = observe_call("queue", C, request)
	observe_check(istext(stale) && findtext(stale, "stale_action") && C.queue_serial == serial, "expired observation guard is rejected")
	first = observe_call("observe", C, list())
	guard = first["queue"]["guard"]
	request = list("guard" = guard, "actions" = list(list("do" = "face", "dir" = "south")))
	var/bad = observe_call("queue", C, request)
	observe_check(istext(bad) && findtext(bad, "request_id") && C.queue_serial == serial, "missing request identity is rejected before mutation")
	// Keep a real wait active while a malformed replacement attempts to clear its suffix.
	observe_call("queue", C, list("actions" = list(list("do" = "wait", "ticks" = 10), list("do" = "face", "dir" = "west"))))
	sleep(1)
	var/pending = C.queue.len
	serial = C.queue_serial
	bad = observe_call("queue", C, list("clear" = TRUE, "actions" = list(list("do" = "intent", "intent" = "invalid"))))
	observe_check(istext(bad) && C.queue.len == pending && C.queue_serial == serial, "invalid replacement never clears pending work")
	first = observe_call("observe", C, list())
	request = list("guard" = first["queue"]["guard"], "_request_id" = "synthetic-pending", "actions" = list(list("do" = "face", "dir" = "south")))
	bad = observe_call("queue", C, request)
	observe_check(istext(bad) && findtext(bad, "action_pending") && C.queue_serial == serial, "guarded second action is refused while the first is pending")
	request = list("guard" = first["queue"]["guard"], "_request_id" = "synthetic-cancel", "clear" = TRUE)
	accepted = observe_call("queue", C, request)
	observe_check(islist(accepted) && !C.queue.len && C.queue_running, "cancel clears suffix but does not claim running game work was rolled back")
	sleep(12)
	state = C.queue_state(1)
	receipts = state["results"]
	observe_check(receipts.len == 2 && !receipts[1]["ok"] && !receipts[2]["ok"] && receipts[1]["id"] < receipts[2]["id"], "cancelled wait and suffix both have ordered terminal receipts")
	// A targeted stop cannot erase an independent operator's queued work.
	C.queue_running = TRUE // hold dispatch while inspecting cancellation bookkeeping
	observe_call("queue", C, list("_request_id" = "other-operator", "actions" = list(list("do" = "face", "dir" = "east"))))
	observe_call("queue", C, list("_request_id" = "our-request", "actions" = list(list("do" = "face", "dir" = "south"))))
	observe_call("queue", C, list("clear" = TRUE, "cancel_request_id" = "our-request"))
	observe_check(C.queue.len == 1 && C.queue[1]["request_id"] == "other-operator", "targeted cancellation preserves another operator's queue")
	C.cancel_queue("fixture cleanup")
	C.queue_running = FALSE
	// Scope loss is checked for wait steps too, not just ordinary actions.
	observe_call("queue", C, list("actions" = list(list("do" = "wait", "ticks" = 2), list("do" = "face", "dir" = "south"))))
	A.scopes = list()
	sleep(5)
	observe_check(!C.queue.len && !C.queue_running && C.body.dir != SOUTH, "scope revocation prevents pending wait and face actions")
	A.scopes = list("characters")
	agent_characters -= C.body
	qdel(C.body)

// This native fixture supplies the already-authenticated session check only.
/datum/agent_character/observe_disconnect_online/handover_owner_current()
	var/mob/living/human/H = body
	return H.persistence_owner_ckey == handover_owner

/proc/observe_disconnect_online_handover(mob/living/human/H, account, owner, linked_id)
	var/datum/agent_character/observe_disconnect_online/C = new
	C.body = H
	C.handover_ckey = account
	C.handover_owner = owner
	C.handover_discord_link = linked_id
	agent_characters[H] = C
	return C

/proc/observe_disconnect_protection_checks()
	var/datum/agent_character/original = observe_character(22, 19, "Disconnected worker")
	var/mob/living/human/H = original.body
	var/datum/agent_identity/A = observe_identity()
	var/account = "fixtureowner"
	var/owner = owner_key_for(account, 2)
	var/linked_id = "200000000000000001"
	H.persistence_owner_ckey = owner
	agent_characters -= H
	observe_check(!agent_control.record_disconnect_protection(H, account, owner, linked_id), "disconnect protection is off by default")
	agent_control.disconnect_protection_agent = A.name
	fdel("SQL/approved.txt")
	observe_check(!agent_control.record_disconnect_protection(H, account, owner, linked_id), "a missing verifier cannot admit disconnect protection")
	text2file("differentowner=200000000000000003", "SQL/approved.txt")
	observe_check(!agent_control.record_disconnect_protection(H, account, owner, linked_id), "a valid revision without the link cannot admit disconnect protection")
	fdel("SQL/approved.txt")
	text2file("[account]=[linked_id]", "SQL/approved.txt")
	observe_check(!agent_control.record_disconnect_protection(H, account, owner, "200000000000000002"), "teardown cannot switch the link captured at consent")
	observe_check(!agent_control.record_disconnect_protection(H, account, owner_key_for(account, 3), linked_id), "disconnect protection cannot change character slots")
	H.inducedSSD = TRUE
	observe_check(!agent_control.record_disconnect_protection(H, account, owner, linked_id), "disconnect protection skips sleepers")
	H.inducedSSD = FALSE
	H.stat = DEAD
	observe_check(!agent_control.record_disconnect_protection(H, account, owner, linked_id), "disconnect protection skips dead bodies")
	H.stat = CONSCIOUS
	H.region_arrival_pending = TRUE
	observe_check(!agent_control.record_disconnect_protection(H, account, owner, linked_id), "disconnect protection skips arrival in transit")
	H.region_arrival_pending = FALSE
	var/turf/land = get_turf(H)
	var/turf/water = locate(23, 19, 1)
	water = water.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
	H.forceMove(water)
	var/baseline = H.swim_player_away()
	observe_check(baseline && !agent_control.record_disconnect_protection(H, account, owner, linked_id) && H.swim_player_away(), "deep water gets the same absent-player treatment with protection on or off")
	observe_check(H.swim_grace_step() && H.swim_grace_until >= world.time + 2 MINUTES, "ordinary disconnected swimming still starts its two-minute grace")
	observe_check(H.swim_wash_ashore() && get_turf(H) != water, "ordinary disconnected swimming can still wash the player ashore")
	H.forceMove(land)
	var/datum/agent_character/disconnect/C = agent_control.record_disconnect_protection(H, account, owner, linked_id)
	observe_check(C && H.swim_player_away() && !agent_character_for(H), "an eligible disconnect records a restricted lease outside generic control")
	if (C)
		var/early = observe_call("observe", C, list())
		observe_check(istext(early) && findtext(early, "forbidden"), "an observation during disconnect grace is refused")
		sleep(51)
		var/list/seen = observe_call("observe", C, list())
		observe_check(islist(seen) && seen["queue"]["guard"], "after grace the selected agent can observe through the ordinary action")
		var/datum/agent_identity/other = new
		other.name = "other"
		other.scopes = list("characters")
		observe_check(!C.can_drive(other), "another characters-scope agent cannot observe or drive the lease")
		var/guard = islist(seen) ? seen["queue"]["guard"] : null
		var/denied = observe_call("act", C, list("do" = "face", "dir" = "south"))
		observe_check(istext(denied) && findtext(denied, "forbidden"), "the direct character-action route does not accept disconnect authority")
		denied = observe_call("queue", C, list("actions" = list(list("do" = "wait", "ticks" = 1))))
		observe_check(istext(denied) && findtext(denied, "guard"), "unobserved queue admission is refused")
		var/list/wait_step = list("do" = "wait", "ticks" = 12)
		denied = observe_call("queue", C, list("guard" = guard, "_request_id" = "mixed-lease", "actions" = list(wait_step, list("do" = "face", "dir" = "south"))))
		observe_check(istext(denied) && findtext(denied, "forbidden") && !C.queue_serial, "a mixed batch cannot start even its valid first step")
		var/list/completed = observe_call("queue", C, list("guard" = guard, "_request_id" = "safe-lease-wait", "actions" = list(list("do" = "wait", "ticks" = 2))))
		sleep(5)
		var/list/done = C.queue_state()["results"]
		observe_check(islist(completed) && done.len == 1 && done[1]["ok"], "a bounded guarded wait completes through the ordinary queue")
		seen = observe_call("observe", C, list())
		guard = islist(seen) ? seen["queue"]["guard"] : null
		var/list/accepted = observe_call("queue", C, list("guard" = guard, "_request_id" = "cancel-lease", "actions" = list(wait_step, wait_step)))
		sleep(3)
		var/started = islist(accepted) && C.queue_running && C.queue_active && C.queue.len == 1
		agent_control.player_reconnected(account)
		observe_check(started && !agent_control.disconnect_character(H) && !C.queue.len && !C.queue_guard, "reconnect cancels the active lease and its queued suffix synchronously")
		sleep(15)
		var/list/receipts = C.queue_state(1)["results"]
		observe_check(receipts.len == 2 && !receipts[1]["ok"] && !receipts[2]["ok"], "settling wait and queued suffix both terminate without successful receipts")
		observe_check(!agent_control.disconnect_character(H), "reconnect leaves protection off")
		var/datum/agent_character/disconnect/later = agent_control.record_disconnect_protection(H, account, owner, linked_id)
		agent_control.revoke_disconnect_protection(account, C)
		observe_check(later && later.still_registered(), "an older expiry callback cannot revoke a newly armed lease")
		if (later)
			later.starts_at = world.time
			later.expires_at = world.time
			observe_check(!later.can_drive(A), "an expired lease fails closed even before its cleanup callback")
			agent_control.revoke_disconnect_protection(account, later)
	agent_control.disconnect_protection_agent = null
	agent_control.allow_handover = TRUE
	original = observe_disconnect_online_handover(H, account, owner, linked_id)
	H.set_dir(NORTH)
	observe_call("queue", original, list("actions" = list(list("do" = "wait", "ticks" = 12), list("do" = "face", "dir" = "south"))))
	sleep(3)
	var/started = original.queue_running && original.queue.len == 1
	var/took_control = agent_control.player_took_control(H, account)
	observe_check(started && took_control && !agent_character_for(H) && !original.queue.len, "human input invalidates an active player handover and queued suffix")
	sleep(15)
	var/list/results = original.queue_state()["results"]
	observe_check(H.dir == NORTH && results.len == 2 && !results[1]["ok"] && !results[2]["ok"], "old queued movement intent cannot run after the player takes over")

	var/datum/agent_character/timed_handover = observe_disconnect_online_handover(H, account, owner, linked_id)
	var/list/timed_state = list()
	spawn(0)
		timed_state["success"] = timed_handover.dispatch_handover(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(do_after), H, 12, null, FALSE, FALSE))
		timed_state["returned"] = TRUE
	sleep(2)
	var/settling = !H.may_do_after
	agent_control.player_took_control(H, account)
	sleep(15)
	observe_check(settling && timed_state["returned"] && !timed_state["success"] && H.may_do_after, "takeover aborts shared timed work and releases its lock")

	var/datum/agent_character/interaction_handover = observe_disconnect_online_handover(H, account, owner, linked_id)
	var/mob/living/human/target = new(locate(21, 19, 1))
	var/list/interaction = list()
	spawn(0)
		interaction["success"] = interaction_handover.dispatch_handover(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(do_mob), H, target, 12, TRUE, FALSE))
		interaction["returned"] = TRUE
	sleep(2)
	var/interacting = !H.may_do_mob
	agent_control.player_reconnected(account)
	sleep(15)
	observe_check(interacting && interaction["returned"] && !interaction["success"] && H.may_do_mob, "reconnect cancels a yielded interaction even with ordinary interruptions disabled")
	observe_check(do_mob(H, target, 2, uninterruptible = TRUE, progress = FALSE), "ordinary work completes after reconnect cancels the handover")
	agent_control.allow_handover = FALSE
	fdel("SQL/approved.txt")
	qdel(target)
	qdel(H)

// The isolated world has no client connections. Supply only the session's
// body/owner check here; all file, link and queue authority stays production.
/datum/agent_character/observe_player/handover_owner_current()
	var/mob/living/human/H = body
	return H.persistence_owner_ckey == handover_owner

/obj/item/observe_handover_work
	var/started = FALSE
	var/finished = FALSE

/obj/item/observe_handover_work/attack_self(mob/living/user)
	started = TRUE
	if (do_after(user, 8, src, progress = FALSE))
		finished = TRUE

/proc/observe_player_handover(key, x)
	var/mob/living/human/H = new(locate(x, 17, 1))
	var/datum/agent_character/observe_player/C = new
	C.body = H
	C.handover_ckey = key
	C.handover_owner = owner_key_for(key, 2)
	H.take_persistence_ownership(C.handover_owner)
	C.handover_discord_link = agent_player_discord_link(C.handover_owner)
	agent_characters[H] = C
	return C

/proc/observe_verified_handover()
	var/first_link = "linkone=100000000000000001"
	var/second_link = "linktwo=100000000000000002"
	fdel("SQL/approved.txt")
	observe_check(findtext(agent_player_link_refusal("linkone", null, TRUE), "unavailable"), "handover refuses unavailable authority")
	text2file("[first_link]\n[second_link]", "SQL/approved.txt")
	observe_check(!agent_player_link_refusal(owner_key_for("linkone", 2), null, TRUE), "handover admits a current durable link for the exact slot")
	observe_check(findtext(agent_player_link_refusal("unlinked", null, TRUE), "Verify Discord") && !agent_player_discord_link("d:100000000000000003"), "unlinked owners and Discord IDs without durable binding cannot delegate")
	agent_control.allow_handover = TRUE
	var/datum/agent_character/first = observe_player_handover("linkone", 16)
	var/datum/agent_character/second = observe_player_handover("linktwo", 20)
	var/obj/item/observe_handover_work/work = new(get_turf(first.body))
	var/obj/item/observe_handover_work/other_work = new(get_turf(second.body))
	var/held_first = first.body.put_in_active_hand(work)
	var/held_second = second.body.put_in_active_hand(other_work)
	observe_check(held_first && held_second, "each fixture actor holds its own timed-use item")
	var/first_result = observe_call("queue", first, list("actions" = list(list("do" = "use"), list("do" = "face", "dir" = "west"))))
	var/second_result = observe_call("queue", second, list("actions" = list(list("do" = "use"))))
	observe_check(islist(first_result) && islist(second_result), "the real queue admits separate linked actions ([json_encode(first_result)], [json_encode(second_result)])")
	sleep(2)
	observe_check(work.started && other_work.started && !work.finished, "two actors have started real queued game waits ([json_encode(first.queue_state())], [json_encode(second.queue_state())])")
	fdel("SQL/approved.txt")
	text2file(second_link, "SQL/approved.txt")
	sleep(10)
	observe_check(!work.finished && !first.queue.len && !agent_character_for(first.body), "unlink prevents a yielded action's effect and cancels its queued suffix")
	observe_check(other_work.finished && second.can_drive(observe_identity()), "the other linked actor finishes independently")
	fdel("SQL/approved.txt")
	text2file("malformed", "SQL/approved.txt")
	observe_check(findtext(agent_player_link_refusal(second.handover_owner, second.handover_discord_link, TRUE), "unavailable") && !agent_player_discord_link(second.handover_owner), "malformed authority differs from a confirmed unlink and does not expose last-good grants")
	observe_check(second.end_handover("fixture manual reclaim") && !agent_character_for(second.body), "manual reclaim does not require available verification")
	observe_check(do_after(second.body, 1, progress = FALSE), "ordinary timed gameplay remains available after reclaim")
	agent_control.allow_handover = FALSE
	fdel("SQL/approved.txt")
	qdel(work)
	qdel(other_work)
	qdel(first.body)
	qdel(second.body)
