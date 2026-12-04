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
