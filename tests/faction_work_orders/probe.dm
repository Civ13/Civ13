// Run in consecutive confined DreamDaemons. The second opens the same disk
// save and restores physical board contents with the game serializer.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

/obj/map_metadata/faction_work_fixture/New()
	map = src

var/work_fixture_checks = 0
var/list/work_fixture_failures = list()

/proc/work_fixture_check(accepted, label)
	work_fixture_checks++
	world.log << "[accepted ? "PASS" : "FAIL"]: [label]"
	if (!accepted)
		work_fixture_failures += label

/world/Error(exception/e)
	work_fixture_failures += "[e] [e.file]:[e.line]"

/proc/work_fixture_human(x, y, label, faction)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = label
	H.persistence_owner_ckey = ckey(label)
	H.civilization = faction
	H.stat = CONSCIOUS
	H.hand = 0
	return H

/proc/work_fixture_coins(atom/holder)
	var/total = 0
	for (var/obj/item/stack/money/coppercoin/C in holder)
		if (!QDELETED(C))
			total += C.amount
	return total

/proc/work_fixture_goods(obj/structure/noticeboard/B)
	var/total = 0
	for (var/obj/item/faction_work_delivery/D in B)
		for (var/obj/item/stack/material/wood/W in D)
			if (!QDELETED(W))
				total += W.amount
	return total

/proc/work_fixture_create(mob/living/human/leader, mob/living/human/first, mob/living/human/second, mob/living/human/outsider)
	var/obj/structure/noticeboard/B = new(locate(6, 6, 1))
	var/obj/structure/closet/crate/faction_strongbox/vault = new(locate(5, 4, 1))
	work_fixture_check(vault.designate(leader, "Eagles"), "leader designates the real treasury")
	var/obj/item/stack/money/coppercoin/money = new(vault)
	money.amount = 36
	B.ui_act("work_designate", list(), leader, null)
	work_fixture_check(faction_work_board("Eagles") == B, "ordinary board action designates the faction board")
	var/obj/structure/noticeboard/other = new(locate(5, 5, 1))
	work_fixture_check(!other.work_orders_designate(leader), "a faction gets one physical board")
	work_fixture_check(!B.work_orders_read(outsider) && !B.work_orders_post(first, "logs", 1, "copper", 1, FALSE), "outside faction cannot read and member cannot post")
	first.forceMove(locate(11, 6, 1))
	work_fixture_check(!B.work_orders_read(first), "members must reach the board before reading")
	first.forceMove(locate(5, 6, 1))
	work_fixture_check(!B.work_orders_post(leader, "logs", 100, "copper", 2, FALSE) && work_fixture_coins(vault) == 36, "insufficient funds do not change the treasury")

	B.ui_act("work_post", list("commodity" = "logs", "quantity" = "5", "denomination" = "copper", "pay" = "2", "priority" = "urgent"), leader, null)
	var/list/orders = B.work_orders_read(first)
	var/list/posted = orders?.len ? orders[1] : null
	work_fixture_check(posted?["remaining"] == 5 && posted?["urgent"] && work_fixture_coins(vault) == 26, "officer form reserves ten existing coins and posts the urgent order")
	if (!posted)
		return
	var/obj/item/stack/material/wood/a = new(first, 2, FALSE)
	first.put_in_hands(a)
	B.ui_act("work_deliver", list("value" = "[posted["id"]]"), first, null)
	work_fixture_check(work_fixture_coins(first) == 4 && work_fixture_goods(B) == 2, "actual member UI moves two logs and pays exactly four coins")
	work_fixture_check(!B.work_orders_deliver(first, posted["id"], a), "a repeated action cannot reuse the moved stack")
	work_fixture_check(!B.work_orders_cancel(first, posted["id"]), "a regular member cannot cancel")
	var/obj/item/stack/material/wood/outsider_goods = new(outsider, 8, FALSE)
	outsider.put_in_hands(outsider_goods)
	work_fixture_check(!B.work_orders_deliver(outsider, posted["id"], outsider_goods) && outsider_goods.loc == outsider, "nearby outsider cannot turn in")

	var/obj/item/stack/material/wood/b = new(second, 5, FALSE)
	second.put_in_hands(b)
	var/obj/item/stack/material/wood/c = new(first, 6, FALSE)
	first.put_in_hands(c)
	var/list/contenders = list("first" = 0, "second" = 0)
	spawn(0)
		contenders["first"] = B.work_orders_deliver(first, posted["id"], c)
	spawn(0)
		contenders["second"] = B.work_orders_deliver(second, posted["id"], b)
	sleep(2)
	var/turf/first_floor = first.loc
	var/turf/second_floor = second.loc
	work_fixture_check(contenders["first"] + contenders["second"] == 3 && work_fixture_goods(B) == 5 && !B.work_order_find(posted["id"]), "competing members deliver only the three remaining goods and close the order")
	work_fixture_check(work_fixture_coins(first) + work_fixture_coins(second) + work_fixture_coins(first_floor) + work_fixture_coins(second_floor) == 10, "competing members receive exactly the ten reserved coins")
	work_fixture_check(c.amount + b.amount == 8, "the excess stays in the submitters' hands")

	var/obj/item/stack/material/wood/plank_order_goods = new(leader, 1, FALSE)
	leader.put_in_hands(plank_order_goods)
	work_fixture_check(B.work_orders_post(leader, "logs", 4, "copper", 3, FALSE), "officer posts an order to resume after restart")
	work_fixture_check(B.work_orders_deliver(leader, 2, plank_order_goods) == 1, "partial delivery before restart")
	work_fixture_check(work_fixture_coins(vault) == 14 && work_fixture_coins(B.work_order_find(2)) == 9 && work_fixture_goods(B) == 6, "three balances agree before save")

	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("orders.sav")
	F["/format_version"] << 2
	var/board_id = map_storage.BuildVarDirectory(F, B, 1)
	var/vault_id = map_storage.BuildVarDirectory(F, vault, 1)
	F["/fixture_board"] << board_id
	F["/fixture_vault"] << vault_id
	F.Flush()

/proc/work_fixture_restore(mob/living/human/leader, mob/living/human/first)
	var/savefile/F = new("orders.sav")
	var/board_id
	var/vault_id
	F["/fixture_board"] >> board_id
	F["/fixture_vault"] >> vault_id
	map_storage.clear_bookkeeping()
	var/obj/structure/noticeboard/B = map_storage.Load_Entry(F, board_id, starting_loc = locate(6, 6, 1))
	var/obj/structure/closet/crate/faction_strongbox/vault = map_storage.Load_Entry(F, vault_id, starting_loc = locate(5, 4, 1))
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	work_fixture_check(B && B == faction_work_board("Eagles"), "the saved faction board registers in a fresh DreamDaemon")
	if (!B || !vault)
		return
	var/list/orders = B.work_orders_read(first)
	var/list/row = orders?.len ? orders[1] : null
	work_fixture_check(row?["id"] == 2 && row?["remaining"] == 3 && work_fixture_coins(B.work_order_find(2)) == 9, "the partially filled order and exact escrow survive a restart")
	work_fixture_check(work_fixture_goods(B) == 6 && work_fixture_coins(vault) == 14, "delivered goods and debited strongbox survive the same restart")
	work_fixture_check(B.work_orders_cancel(leader, 2) && !B.work_order_find(2) && work_fixture_coins(vault) == 23, "authorized cancellation refunds only the nine unused physical coins")
	work_fixture_check(!B.work_orders_cancel(leader, 2) && work_fixture_coins(vault) == 23, "replaying cancellation does not duplicate a refund")
	work_fixture_check(B.work_orders_collect(leader) && work_fixture_goods(B) < 6, "an officer retrieves real delivered stock")
	work_fixture_worker(B, leader, first)

// Only the already-admitted slot and timer boundaries are simulated here.
// The planner walks, reads, gathers and delivers through production procs.
/datum/agent_character/inactive_slot/faction_work_fixture
	var/fixture_handed_back = FALSE

/datum/agent_character/inactive_slot/faction_work_fixture/current()
	return !fixture_handed_back

/datum/agent_character/inactive_slot/faction_work_fixture/verify_custody(generation, operation = "award")
	return current() && generation == queue_generation

/datum/agent_character/inactive_slot/faction_work_fixture/work_order_wait(generation, delay, reason)
	status = "waiting"
	detail = reason

/proc/work_fixture_worker(obj/structure/noticeboard/B, mob/living/human/leader, mob/living/human/worker)
	var/datum/agent_character/inactive_slot/faction_work_fixture/J = new
	J.action = "complete_work_orders"
	J.body = worker
	J.controller = new
	J.controller.name = "fixture"
	worker.nutrition = worker.max_nutrition
	worker.water = worker.max_water
	worker.m_intent = "walk"
	worker.forceMove(locate(10, 6, 1))
	worker.put_in_hands(new /obj/item/stack/material/wood(worker, 2, FALSE))
	work_fixture_check(B.work_orders_post(leader, "logs", 2, "copper", 1, FALSE), "post a worker's feasible log order")
	work_fixture_check(B.work_orders_post(leader, "planks", 1, "copper", 1, TRUE), "post a higher priority but infeasible order")
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(worker.x == 9 && !B.work_orders_read(worker), "worker walks one ordinary step and still cannot read from afar")
	for (var/i in 1 to 6)
		J.work_order_cycle(J.queue_generation)
	work_fixture_check(!B.work_order_find(3) && B.work_order_find(4) && work_fixture_coins(worker) == 2, "worker reaches and reads the board and delivers its held logs, skipping infeasible urgent planks")
	var/obj/item/payment = worker.get_active_hand()
	if (payment)
		worker.drop_from_inventory(payment)
	else
		payment = worker.get_inactive_hand()
		if (payment)
			worker.drop_from_inventory(payment)

	var/turf/rock_site = get_step(worker, EAST)
	var/area/A = get_area(rock_site)
	A.location = AREA_OUTSIDE
	var/obj/structure/wild/rock/rock = new(rock_site)
	work_fixture_check(B.work_orders_post(leader, "flint", 1, "copper", 1, TRUE), "post a flint order for ordinary gathering")
	var/datum/resource_stock/stock = rock.rock_flint_stock()
	var/before = stock.available()
	J.work_order_cycle(J.queue_generation)
	sleep(60)
	J.work_order_cycle(J.queue_generation)
	var/obj/item/weapon/flint/F
	for (var/obj/item/faction_work_delivery/D in B)
		F = locate(/obj/item/weapon/flint) in D
		if (F)
			break
	work_fixture_check(F && !F.sharpened && !B.work_order_find(5) && stock.available() == before - 1, "worker gathers real flint and turns it in at the board")

	worker.water = 0
	var/turf/origin = worker.loc
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(worker.loc == origin && findtext(J.detail, "Paused for"), "survival takes priority over the board")
	J.fixture_handed_back = TRUE
	var/paused = J.detail
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(J.detail == paused, "a stale timer has no effect after handback")

/world/New()
	try
		config = new
		config.webhook_can_fire = FALSE
		first_names_male = list("Bo")
		first_names_female = list("Ada")
		last_names = list("Reeve")
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.nanomanager = new
		movementMachine = new
		new /obj/map_metadata/faction_work_fixture
		ticker = new
		world_setup_finished = TRUE
		ticker.current_state = GAME_STATE_PLAYING
		var/mob/living/human/leader = work_fixture_human(5, 5, "Ada Reeve", "Eagles")
		var/mob/living/human/first = work_fixture_human(5, 6, "Bo Tanner", "Eagles")
		var/mob/living/human/second = work_fixture_human(6, 5, "Cy Tanner", "Eagles")
		var/mob/living/human/outsider = work_fixture_human(7, 6, "Dee Finch", "Wolves")
		map.custom_civs["Eagles"] = list(0, 0, 0, leader, 12, 0, 0, 0, 5, 5, list())
		if (fexists("orders.sav"))
			outsider.forceMove(locate(11, 11, 1))
			work_fixture_restore(leader, first)
		else
			work_fixture_create(leader, first, second, outsider)
		work_fixture_check(!port && !OpenPort(0), "fixture never opens a port")
	catch (var/exception/e)
		work_fixture_failures += "[e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = work_fixture_checks, "failures" = work_fixture_failures, "build" = world.byond_build)), "result.json")
	del(world)
