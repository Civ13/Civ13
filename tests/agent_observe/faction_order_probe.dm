// The source region submits Characters commands over the existing fixture
// relay. The home runs real slot admission, timers, work waits and settlement.
/proc/observe_remote_faction_order()
	config = new
	config.webhook_can_fire = FALSE
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	map.persistence = TRUE
	map.recipe_books = TRUE
	if (!get_research_node("resource_processing"))
		build_research_tree()
	var/account = "factionboard"
	text2file("[account]=100000000000000045", "SQL/approved.txt")
	var/mob/living/human/H = observe_job_body(account, 15)
	H.civilization = "Eagles"
	H.recipe_knowledge_initialized = TRUE
	H.known_recipe_nodes = list("resource_processing")
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	H.m_intent = "walk"
	var/mob/living/human/officer = new(locate(14, 24, 1))
	officer.civilization = "Eagles"
	map.custom_civs["Eagles"] = list(0, 0, 0, officer, 12, 0, 0, 0, 5, 5, list())
	var/obj/structure/closet/crate/faction_strongbox/vault = new(locate(14, 23, 1))
	observe_check(vault.designate(officer, "Eagles"), "the sharded faction designates its physical treasury")
	var/obj/item/stack/money/coppercoin/funds = new(vault)
	funds.amount = 8
	var/obj/structure/noticeboard/B = new(locate(15, 24, 1))
	observe_check(B.work_orders_designate(officer) && B.work_orders_post(officer, "planks", 1, "copper", 2, TRUE), "a sharded officer funds the real board")
	var/obj/structure/sawmill/mill = new(locate(18, 25, 1))
	var/obj/structure/wild/tree/live_tree/tree = new(locate(18, 23, 1))
	var/obj/item/weapon/material/hatchet/axe = new(H.loc)
	var/obj/item/weapon/flint/sharpened/blade = new(H.loc)
	var/obj/item/weapon/storage/backpack/pack = new(H)
	H.equip_to_slot_if_possible(pack, slot_back, FALSE, TRUE)
	H.put_in_active_hand(axe)
	H.put_in_inactive_hand(blade)
	var/turf/origin = get_turf(H)
	H.water = 0
	Master.start_timer_loop()
	transfer_bridge.process_one_inactive_dispatch()
	transfer_bridge.poll_inactive_dispatch()
	observe_custody_stage("faction-start")
	var/deadline = world.time + 12 SECONDS
	var/datum/agent_character/inactive_slot/J
	while (!J?.still_registered() && world.time < deadline)
		J = agent_control.inactive_slot_jobs?[account]
		sleep(1)
	observe_check(J?.still_registered() && J.owner == H.persistence_owner_ckey && J.body == H && J.world_key == "fixture/alpha", "remote Characters admits only the existing exact home slot")
	if (!J?.still_registered())
		return
	deadline = world.time + 4 SECONDS
	while (!findtext(J.detail, "Paused for health") && J.still_registered() && world.time < deadline)
		sleep(1)
	observe_check(findtext(J.detail, "Paused for health") && H.loc == origin && B.work_order_find(1)?.remaining == 1 && !mill.flint_blade_uses && !QDELETED(tree), "the sharded job leaves the board and work site alone while the worker needs water")
	H.water = H.max_water
	var/turf/blocked = get_step(origin, SOUTH)
	var/obj/structure/barbwire/wire = new(blocked)
	observe_check(!J.work_order_route_step(blocked) && H.loc == origin, "the granted sharded worker cannot take a hazardous route step")
	qdel(wire)
	deadline = world.time + 40 SECONDS
	while (B.work_order_find(1) && J.still_registered() && world.time < deadline)
		sleep(1)
	var/obj/item/stack/money/coppercoin/pay = locate() in pack
	var/obj/item/stack/material/woodplank/plank
	for (var/obj/item/faction_work_delivery/D in B)
		plank = locate(/obj/item/stack/material/woodplank) in D
		if (plank)
			break
	observe_check(!B.work_order_find(1) && plank?.amount == 1 && pay?.amount == 2 && B.work_orders_member(H), "the sharded home worker walks back and delivers the real cut for one payout ([J.detail])")
	observe_check(QDELETED(tree) && mill.flint_blade_uses == 19 && QDELETED(blade), "the sharded transaction uses the actual tree and fitted blade")
	if (!pay || B.work_order_find(1))
		return

	var/turf/site = locate(18, 24, 1)
	tree = new(site)
	observe_check(B.work_orders_post(officer, "planks", 1, "copper", 2, TRUE), "the home board posts another commission on the same assignment")
	deadline = world.time + 28 SECONDS
	while (B.work_order_find(2) && J.still_registered() && world.time < deadline)
		sleep(1)
	pay = locate() in pack
	observe_check(!B.work_order_find(2) && QDELETED(tree) && mill.flint_blade_uses == 18 && mill.inactive_blade_owner == J.owner && pay?.amount == 4, "the same home slot delivers the second plank and keeps both payouts using its original blade ([J.detail])")

	site = locate(17, 22, 1)
	tree = new(site)
	observe_check(B.work_orders_post(officer, "planks", 1, "copper", 2, TRUE), "the home board funds a third order for the reclaim case")
	deadline = world.time + 22 SECONDS
	while (J.faction_wood_plan?.wait_target != tree && J.still_registered() && world.time < deadline)
		sleep(1)
	observe_check(J.faction_wood_plan?.wait_target == tree && J.status == "working", "a new real felling wait starts before remote reclaim ([J.detail])")
	observe_custody_stage("faction-reclaim")
	deadline = world.time + 10 SECONDS
	while (J.still_registered() && world.time < deadline)
		sleep(1)
	sleep(3 SECONDS)
	var/obj/item/faction_work_order/remaining = B.work_order_find(3)
	pay = locate() in pack
	observe_check(J.status == "cancelled" && !J.faction_work_timer && remaining?.remaining == 1 && !QDELETED(tree) && !(locate(/obj/item/stack/material/wood) in site) && mill.flint_blade_uses == 18 && pay?.amount == 4, "remote reclaim prevents a late yield, blade debit or duplicate payout")
