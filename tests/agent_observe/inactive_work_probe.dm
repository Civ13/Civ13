// The actual scheduler, ordinary axe action and primitive mill run in the socket-closed fixture.
/proc/observe_work_tree(x, y)
	var/obj/structure/wild/tree/live_tree/T = new(locate(x, y, 1))
	return T

/proc/observe_work_chest(mob/living/human/H, x)
	var/obj/structure/storage_container/log_chest/C = new(locate(x, 24, 1))
	C.inactive_work_owner = H.persistence_owner_ckey
	H.inactive_work_chest = C
	H.stats["strength"] = list(180, 180)
	H.stats["dexterity"] = list(160, 160)
	H.stats["stamina"] = list(1000, 1000)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	var/obj/item/weapon/material/hatchet/axe = new(H.loc)
	observe_check(H.put_in_active_hand(axe), "work fixture equips an ordinary axe")
	return C

/proc/observe_wait_for_wood(datum/agent_character/inactive_slot/J, logs, planks, seconds)
	var/deadline = world.time + seconds * 10
	while (J?.still_registered() && world.time < deadline)
		if (J.logs_gathered >= logs && J.planks_cut >= planks)
			return TRUE
		sleep(1)
	world.log << "Workshop state: [J?.detail]"
	return FALSE

/proc/observe_wait_for_first_cut(obj/structure/sawmill/M, seconds)
	var/deadline = world.time + seconds * 10
	while (!M.primitive_busy && world.time < deadline)
		sleep(1)
	return M.primitive_busy

/proc/observe_inactive_work_orders()
	var/obj/map_metadata/observe_probe/M = map
	M.inactive_slot_fixture = TRUE
	var/old_persistence = M.persistence
	var/old_books = M.recipe_books
	M.persistence = TRUE
	M.recipe_books = TRUE
	if (!get_research_node("resource_processing"))
		build_research_tree()
	agent_control.inactive_slot_agent = observe_identity().name
	fdel("SQL/approved.txt")
	text2file("woodworker=100000000000000006\notherwood=100000000000000007", "SQL/approved.txt")
	var/mob/living/human/first = observe_job_body("woodworker", 15)
	var/mob/living/human/second = observe_job_body("otherwood", 22)
	var/obj/structure/storage_container/log_chest/first_chest = observe_work_chest(first, 15)
	var/obj/structure/storage_container/log_chest/second_chest = observe_work_chest(second, 22)
	var/obj/item/stack/material/wood/unrelated = new(first_chest.storage, 1, FALSE)
	first_chest.slots = 1
	var/obj/structure/sawmill/mill = new(locate(15, 26, 1))
	var/obj/item/weapon/flint/sharpened/blade = new(first.loc)
	observe_check(first.put_in_inactive_hand(blade) && mill.install_flint(blade, first) && mill.inactive_blade_owner == first.persistence_owner_ckey, "the worker installs an actual sawmill blade before becoming inactive")
	var/obj/structure/wild/tree/live_tree/A = observe_work_tree(14, 25)
	observe_work_tree(16, 25)
	observe_work_tree(21, 25)
	observe_work_tree(23, 25)
	Master.start_timer_loop()
	var/start_world = world.time
	var/start_first = agent_control.start_inactive_slot_job("woodworker", 1, 2, "wood_orders", null, null, 9)
	var/start_second = agent_control.start_inactive_slot_job("otherwood", 1, 2, "wood_orders", null, null, 20)
	observe_check(!start_first && !start_second, "two linked owners start independent continuous assignments through ordinary admission")
	if (start_first || start_second)
		world.log << "Wood order admission: [start_first] / [start_second]"
		return
	var/datum/agent_character/inactive_slot/J1 = agent_control.inactive_slot_jobs["woodworker"]
	var/datum/agent_character/inactive_slot/J2 = agent_control.inactive_slot_jobs["otherwood"]
	observe_check(!J1.queue_planks(2) && !J1.queue_planks(1) && J1.queue_planks(41), "craft orders accept bounded FIFO quantities")
	observe_check(!J1.can_drive(observe_identity()) && !J2.can_drive(observe_identity()), "autonomous jobs cannot be driven by the configured model worker")
	sleep(2 SECONDS)
	observe_check(!J1.logs_gathered && !J2.logs_gathered && !QDELETED(A), "the scheduler does not award a tree before ordinary chopping time")
	observe_check(observe_wait_for_wood(J2, 14, 0, 24) && world.time > start_world + 4 SECONDS, "another account keeps felling trees while the first chest is full")
	observe_check(!J1.logs_gathered && !J1.planks_cut && findtext(J1.detail, "chest is full") && !QDELETED(A), "a full chest leaves existing stock and the standing tree intact")
	first_chest.slots = 10
	observe_check(observe_wait_for_wood(J1, 7, 0, 30), "clearing capacity resumes felling")
	sleep(4 SECONDS)
	observe_check(!J1.planks_cut && mill.flint_blade_uses == 20 && findtext(J1.detail, "research"), "missing ordinary mill research blocks output and debit")
	first.recipe_knowledge_initialized = TRUE
	first.known_recipe_nodes = list("resource_processing")
	observe_check(crafting_recipe_allowed(first, "[mill.type]"), "the worker knows the sawmill recipe before a delegated cut")
	observe_check(observe_wait_for_wood(J1, 7, 3, 30), "clearing capacity resumes the same assignment and completes both plank orders")
	observe_check(unrelated.amount == 1 && unrelated.loc == first_chest.storage && mill.flint_blade_uses == 17 && J1.work_planks?.amount == 3 && J1.work_bark?.amount == 3 && J1.recorded_logs == J1.logs_gathered - 3 && !length(J1.cut_orders), "three real cuts debit three gathered logs and three blade uses and deposit three planks and bark without debiting other stock")
	observe_check(second_chest.storage != first_chest.storage && J2.recorded_logs == 14 && !J2.planks_cut, "storage and order progress stay isolated by account and slot")
	sleep(3 SECONDS)
	observe_check(findtext(J2.detail, "Waiting for a reachable tree"), "a depleted source backs off without crediting work")
	observe_work_tree(21, 25)
	observe_check(observe_wait_for_wood(J2, 21, 0, 28), "the same gathering assignment resumes after a source becomes available")
	observe_check(!J1.queue_planks(1) && observe_wait_for_first_cut(mill, 16), "a further order enters the real mill wait")
	var/prior_logs = J1.recorded_logs
	var/prior_blade = mill.flint_blade_uses
	var/prior_planks = J1.planks_cut
	observe_check(agent_control.reclaim_inactive_slot(first.persistence_owner_ckey), "the owner reclaims the exact working slot while a cut waits")
	sleep(5 SECONDS)
	observe_check(J1.status == "cancelled" && J1.recorded_logs == prior_logs && J1.planks_cut == prior_planks && mill.flint_blade_uses == prior_blade && J2.still_registered(), "reclaim prevents any late ingredient debit or output and leaves the other assignment running")
	observe_check(first.persistence_runtime_var("inactive_work_chest") && !first_chest.persistence_runtime_var("inactive_work_owner") && !mill.persistence_runtime_var("inactive_blade_owner"), "only slot keys, not live work references, can persist with the chest and blade")
	agent_control.reclaim_inactive_slot(second.persistence_owner_ckey)
	M.inactive_slot_fixture = FALSE
	M.persistence = old_persistence
	M.recipe_books = old_books
	agent_control.inactive_slot_agent = null
