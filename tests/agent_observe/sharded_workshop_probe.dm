// Two closed game processes send Characters commands to each other's real
// home agents. The fixture supplies the authenticated click and chest designation.
/proc/observe_workshop_command(account, action, step, quantity, recipe)
	var/list/state = character_slot_state(account, TRUE)
	var/list/command = list(
		"id" = md5("remote-workshop|[account]|[step]"),
		"owner" = owner_key_for(account, 2),
		"active" = owner_key_for(account, state["active"]),
		"action" = action,
		"selection" = state["selection"]
	)
	if (!isnull(quantity))
		command["quantity"] = quantity
	if (recipe)
		command["recipe"] = recipe
	return inactive_dispatch_submit_result(command)

/proc/observe_workshop_checkpoint(peer, step, timeout)
	text2file("ready", "workshop-[step]")
	return observe_study_wait("../workshop-[peer]/workshop-[step]", timeout)

/proc/observe_workshop_setup()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	ticker = new
	ticker.current_state = GAME_STATE_PREGAME
	game_id = "workshop-fixture-round"
	var/obj/map_metadata/observe_probe/M = map
	M.ID = "workshop_probe"
	M.persistence = TRUE
	M.recipe_books = TRUE
	processes.time_of_day = new
	processes.weather = new
	if (!get_research_node("resource_processing"))
		build_research_tree()

/proc/observe_remote_workshop(region)
	observe_workshop_setup()
	var/alpha = region == "alpha"
	var/peer = alpha ? "beta" : "alpha"
	var/worker = alpha ? "workshopone" : "workshoptwo"
	var/player = alpha ? "workshoptwo" : "workshopone"
	text2file("workshopone=100000000000000031\nworkshoptwo=100000000000000032", "SQL/approved.txt")
	var/mob/living/human/H = observe_job_body(worker, 15)
	var/mob/living/human/A = observe_job_body(player, 5, 1)
	var/obj/structure/storage_container/log_chest/C = observe_work_chest(H, 15)
	var/obj/structure/sawmill/M = new(locate(15, 26, 1))
	var/obj/item/weapon/flint/sharpened/blade = new(H.loc)
	observe_check(H.put_in_inactive_hand(blade) && M.install_flint(blade, H), "the worker fits a normal blade")
	H.recipe_knowledge_initialized = TRUE
	H.known_recipe_nodes = list("resource_processing")
	observe_work_tree(14, 25)
	var/obj/structure/wild/tree/live_tree/spare_tree = observe_work_tree(16, 25)
	Master.start_timer_loop()
	transfer_bridge.process_one_inactive_dispatch()
	transfer_bridge.poll_inactive_dispatch()
	if (!observe_workshop_checkpoint(peer, "ready", 12 SECONDS))
		return
	var/list/result = observe_workshop_command(player, "wood_orders", "start", 5)
	observe_check(result?["state"] == "ASSIGNED", "the other region accepted the wood target ([result?["state"]])")
	if (result?["state"] != "ASSIGNED" || !observe_workshop_checkpoint(peer, "assigned", 16 SECONDS))
		return
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs?[worker]
	observe_check(J?.body == H && J?.work_chest == C && J?.still_registered(), "the exact home worker and chest are reserved")
	if (!J?.still_registered())
		return
	var/first_lease = J.lease_started
	observe_check(!J.logs_gathered, "the normal chopping wait precedes output")
	if (!observe_wait_for_wood(J, 7, 0, 25))
		return observe_check(FALSE, "the scheduled axe action produced the normal log yield")
	var/stock_deadline = world.time + 5 SECONDS
	while (!J.waiting_for_stock && world.time < stock_deadline)
		sleep(1)
	observe_check(J.waiting_for_stock && !J.work_timer, "a stocked chest pauses without a work retry timer")
	if (!observe_workshop_checkpoint(peer, "stocked", 12 SECONDS))
		return
	result = observe_workshop_command(player, "status", "stock")
	observe_check(result?["state"] == "WORKSHOP" && findtext(result?["detail"], "target is met") && findtext(result?["detail"], "Logs gathered: 7"), "remote status shows stock backpressure and progress ([result?["detail"]])")
	observe_check(!QDELETED(spare_tree) && J.recorded_logs == 7, "a met target leaves the spare tree standing")
	result = observe_workshop_command(player, "queue_planks", "first-cuts", 2)
	observe_check(result?["state"] == "PLANKS_QUEUED", "the typed two-plank order reaches the other home")
	if (!observe_wait_for_wood(J, 7, 2, 25))
		return observe_check(FALSE, "the scheduled mill completes both cuts")
	observe_check(J.recorded_logs == 5 && J.work_planks?.amount == 2 && J.work_bark?.amount == 2 && M.flint_blade_uses == 18, "normal cuts consume two logs and blade uses and store two planks and bark")

	// A genuine elapsed lease period, including idle backoff, followed by new work.
	while (J.still_registered() && REALTIMEOFDAY < first_lease + 130 SECONDS)
		sleep(1 SECOND)
	observe_check(J.still_registered() && J.lease_started > first_lease && !QDELETED(spare_tree) && J.planks_cut == 2, "the exact same job survives the original lease while remaining idle at stock")
	if (!J.still_registered() || !observe_workshop_checkpoint(peer, "renewed", 16 SECONDS))
		return
	if (alpha)
		H.stats["strength"] = list(15, 15)
	result = observe_workshop_command(player, "queue_planks", "renewed-cut", 1)
	observe_check(result?["state"] == "PLANKS_QUEUED", "a new craft can queue after the original lease would have expired")
	if (alpha)
		if (!observe_wait_for_first_cut(M, 18))
			return observe_check(FALSE, "the slower home cut started before reclaim")
		text2file("ready", "workshop-cutting")
		if (!observe_study_wait("../workshop-beta/workshop-reclaimed", 16 SECONDS))
			return
		var/deadline = world.time + 25 SECONDS
		while (M.primitive_busy && world.time < deadline)
			sleep(1)
		observe_check(!M.primitive_busy && !J.still_registered() && !length(J.cut_orders) && J.recorded_logs == 5 && J.planks_cut == 2 && M.flint_blade_uses == 18, "remote mid-craft reclaim clears the order without debit or duplicate output ([J.status], [J.detail])")
		observe_workshop_save_partial_order(H, C)
	else
		if (!observe_study_wait("../workshop-alpha/workshop-cutting", 22 SECONDS))
			return
		result = observe_workshop_command(player, "reclaim", "during-cut")
		observe_check(result?["state"] == "RECLAIMED", "Characters confirms exact remote reclaim during the real cut ([result?["state"]])")
		text2file("ready", "workshop-reclaimed")
		observe_check(observe_wait_for_wood(J, 7, 3, 12) && J.still_registered() && J.recorded_logs == J.logs_gathered - 3 && J.work_planks?.amount == 3 && M.flint_blade_uses == 17, "the second owner still completes an ordinary craft beyond the first lease ([J.detail])")
		var/stocked_deadline = world.time + 25 SECONDS
		while (J.still_registered() && !J.waiting_for_stock && world.time < stocked_deadline)
			sleep(1)
		observe_work_tree(14, 25)
		var/gathered_before_withdrawal = J.logs_gathered
		observe_check(J.waiting_for_stock && !J.work_timer && C.storage.remove_from_storage(J.work_logs, H.loc) && J.work_timer, "an ordinary withdrawal wakes the idle workshop")
		observe_check(observe_wait_for_wood(J, gathered_before_withdrawal + 7, 3, 20), "the same order refills the designated chest after a withdrawal")
		fdel("SQL/approved.txt")
		text2file("workshopone=100000000000000031", "SQL/approved.txt")
		agent_player_links_current(TRUE)
		var/deadline = world.time + 8 SECONDS
		while (J.still_registered() && world.time < deadline)
			sleep(1)
		observe_check(J.status == "stopped" && findtext(J.detail, "Discord") && J.work_planks?.amount == 3, "unlink stops the second workshop without effects from old orders")
		if (observe_study_wait("../workshop-alpha/brick-ready", 25 SECONDS))
			result = observe_workshop_command(player, "wood_orders", "brick-start", 5)
			observe_check(result?["state"] == "ASSIGNED", "fresh Characters consent opens the masonry workshop")
			result = observe_workshop_command(player, "queue_work", "bricks", 4, "stone_bricks")
			observe_check(result?["state"] == "ORDER_QUEUED", "the typed brick recipe and quantity reach the correct home")
	observe_check(!A.get_active_hand() && !A.get_inactive_hand(), "the selected character receives no inactive workshop stock")

/proc/observe_workshop_brick_stock(obj/structure/storage_container/log_chest/C)
	. = 0
	for (var/obj/item/stack/material/stonebrick/B in C?.stored_items())
		. += B.amount

/proc/observe_workshop_wait_bricks(obj/structure/storage_container/log_chest/C, quantity)
	var/deadline = world.time + 25 SECONDS
	while (observe_workshop_brick_stock(C) < quantity && world.time < deadline)
		sleep(1)
	return observe_workshop_brick_stock(C) == quantity

/proc/observe_workshop_save_partial_order(mob/living/human/H, obj/structure/storage_container/log_chest/C)
	H.known_recipe_nodes |= "brickmaking"
	new /obj/structure/workshop_machine/masons_saw(locate(14, 25, 1))
	var/obj/item/stack/material/stone/held = new(H.loc, 1, FALSE)
	var/obj/item/stack/material/stone/unrelated = new(C.storage, 5, FALSE)
	observe_check(H.put_in_inactive_hand(held), "one normal block is held separately from unrelated chest stock")
	text2file("ready", "brick-ready")
	if (!observe_workshop_wait_bricks(C, 2))
		return observe_check(FALSE, "one native masonry cut deposits two stone bricks")
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs?["workshopone"]
	var/list/order = J?.cut_orders?[1]
	observe_check(J?.bricks_cut == 2 && order?["remaining"] == 2 && QDELETED(held) && unrelated.amount == 5, "masonry uses one held block and retains only the unfilled pair")
	observe_check(map_storage.finish_player_restoration(), "the ordinary world is ready before saving")
	var/datum/persistence_world_operation/save_operation = begin_persistence_operation(map_storage, "save")
	if (!save_operation)
		observe_check(FALSE, "the sharded save owns admission")
		return
	observe_check(J?.current() && findtext(J.work_safety_reason(), "world save") && order?["remaining"] == 2, "the workshop keeps its pending pair and pauses while the save owns admission")
	var/saved = map_storage.run_world_operation("save", save_operation)
	observe_check(save_operation.finish(saved) && saved && fexists("map_saves/save_complete.txt"), "the ordinary sharded save commits the partial order with its output")
	observe_check(J?.current() && J.cut_orders?[1] == order && order?["remaining"] == 2, "the same workshop and exact pending order remain active after the save")
	text2file(J.grant_id, "workshop-old-grant")
	// Close a confirmed grant as this disposable home exits. An abrupt exit
	// leaves the lease fenced until coordinator expiry instead.
	J.release_assignment()
	sleep(3 SECONDS)
	observe_check(inactive_slot_authority(J.owner, J.world_key, "check", J.grant_id) == "STALE", "the original grant is retired before a fresh program starts")

/proc/observe_workshop_restart()
	observe_workshop_setup()
	observe_check(fcopy("workshop-player-records.json", "data/player_records.json"), "restart retains the home slot journal")
	observe_check(map_storage.Load_World(), "ordinary sharded world load restores the completed generation")
	observe_check(map_storage.finish_player_restoration(), "ordinary player restoration reopens workshop admission")
	var/obj/structure/storage_container/log_chest/C = locate(/obj/structure/storage_container/log_chest) in locate(15, 24, 1)
	var/obj/structure/sawmill/M = locate(/obj/structure/sawmill) in locate(15, 26, 1)
	var/list/bodies = map_storage.local_character_bodies("@2workshopone")
	var/mob/living/human/H = length(bodies) == 1 ? bodies[1] : null
	var/logs = 0
	var/planks = 0
	var/bark = 0
	for (var/obj/item/stack/S in C?.stored_items())
		if (istype(S, /obj/item/stack/material/wood))
			logs += S.amount
		else if (istype(S, /obj/item/stack/material/woodplank))
			planks += S.amount
		else if (istype(S, /obj/item/stack/bark))
			bark += S.amount
	observe_check(C?.inactive_work_owner == "@2workshopone" && M?.inactive_blade_owner == "@2workshopone" && M?.flint_blade_uses == 18 && logs == 5 && planks == 2 && bark == 2, "ordinary reload preserves exact chest stock, blade wear and slot ownership")
	observe_check(H && !H.inactive_work_chest && !length(agent_control.inactive_slot_jobs), "restart restores one body and no running order or runtime designation")
	sleep(2 SECONDS)
	observe_check(transfer_bridge.ready(), "the world reconciles the ordinary saved generation with its isolated region agent")
	var/list/pending = C?.inactive_work_intent?["orders"]
	var/list/order = length(pending) == 1 ? pending[1] : null
	observe_check(order?["recipe"] == "stone_bricks" && order?["remaining"] == 2 && observe_workshop_brick_stock(C) == 2, "the restarted chest keeps the committed pair and the exact unfilled quantity")
	if (!H || !C || !transfer_bridge.ready())
		return
	text2file("workshopone=100000000000000031", "SQL/approved.txt")
	H.inactive_work_chest = C // supplies the verified player's ordinary re-designation
	var/obj/item/stack/material/stone/new_block = new(H.loc, 1, FALSE)
	observe_check(H.put_in_inactive_hand(new_block), "the returning player supplies one more real block")
	Master.start_timer_loop()
	transfer_bridge.process_one_inactive_dispatch()
	transfer_bridge.poll_inactive_dispatch()
	text2file("ready", "resume-ready")
	if (!observe_workshop_wait_bricks(C, 4))
		return observe_check(FALSE, "the fresh exact-slot grant completes the saved masonry pair")
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs?["workshopone"]
	observe_check(J?.still_registered() && J.grant_id != trim(file2text("../workshop-alpha/workshop-old-grant")) && !length(J.cut_orders) && QDELETED(new_block), "only a fresh grant completes the last pair with no replay")
	observe_check(agent_control.reclaim_inactive_slot("@2workshopone") && !C.inactive_work_intent, "reclaim removes the saved intent in the current world")

/proc/observe_workshop_resume_source()
	observe_workshop_setup()
	observe_job_body("workshopone", 5, 1)
	if (!observe_study_wait("../workshop-restarted/resume-ready", 55 SECONDS))
		return
	var/list/result = observe_workshop_command("workshopone", "resume_workshop", "fresh-resume")
	observe_check(result?["state"] == "ASSIGNED", "Characters receives a fresh sharded resume receipt ([result?["state"]] [result?["detail"]])")
