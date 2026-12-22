// Extraction trader tasks: the table, progress from kills, extractions and found
// items, rewards paid once, and what standing changes.
/proc/extraction_tasks_probe(obj/map_metadata/extraction_survival/M)
	var/list/traders = extraction_specialist_traders()
	for (var/id in extraction_tasks())
		var/list/spec = extraction_tasks()[id]
		equipment_assert(traders[spec["trader"]] && spec["standing"] > 0 && length(spec["goals"]) <= 4 && (!spec["after"] || extraction_tasks()[spec["after"]]), "[id] belongs to a trader and follows a real task")
		equipment_assert(length(spec["money"]) || length(spec["items"]), "[id] pays something")
		for (var/currency in spec["money"]) equipment_assert(real_currencies()[currency], "[id] pays real money")
		for (var/list/entry in spec["items"])
			var/obj/item/product = extraction_trader_product(entry)
			equipment_assert(M.codec.encode(product), "[id] pays with something that can be kept")
			qdel(product)
		for (var/list/goal in spec["goals"])
			if (goal["kind"] != "items") continue
			var/offered = FALSE
			for (var/kind in extraction_loot_tables())
				for (var/list/outcome in extraction_loot_tables()[kind]["outcomes"])
					if (ispath(text2path(outcome["type"]), goal["type"])) offered = TRUE
			equipment_assert(offered || goal["type"] == /obj/item/weapon/dogtag, "what [id] asks for can be found in raids")
	equipment_assert(!extraction_tasks_valid(list("standing" = list("medic" = 101))) && !extraction_tasks_valid(list("tasks" = list("x" = list("done" = FALSE, "counts" = list(-1))))) && extraction_tasks_valid(list()), "malformed task records are refused")
	var/old = exchange_rates
	exchange_rates = traders_rates()
	var/mob/living/human/H = new(locate(3,3,1))
	H.m_intent = "stealth"
	M.test_owners[H] = "taskrunner"
	equipment_assert(M.admit(H), "task runner admitted")
	var/datum/extraction_session/S = H.extraction_session
	H.forceMove(get_turf(S.house))
	var/turf/room = get_turf(S.house)
	equipment_assert(!M.task_accept(H, "armourer_magazines") && !M.task_accept(H, "nothing"), "a locked or unknown task is refused")
	equipment_assert(M.task_accept(H, "armourer_scavengers") && !M.task_accept(H, "armourer_scavengers") && M.task_accept(H, "medic_bandages"), "two tasks are taken on once each")
	// Items: only finds count, stacks count by amount and only what is needed goes.
	var/obj/item/stack/medical/bruise_pack/gauze/bought = new(room, 8, FALSE)
	bought.amount = 8
	equipment_assert(!M.task_hand_in(H, "medic_bandages") && !QDELETED(bought), "bought gauze doesn't count")
	var/obj/item/stack/medical/bruise_pack/gauze/found = new(H, 8, FALSE)
	found.amount = 8
	M.codec.set_raid_provenance(found, TRUE)
	equipment_assert(M.task_hand_in(H, "medic_bandages") == 8 && QDELETED(found) && S.profile["tasks"]["medic_bandages"]["counts"][1] == 8, "eight found lengths are handed in")
	found = new(H, 8, FALSE)
	found.amount = 8
	M.codec.set_raid_provenance(found, TRUE)
	equipment_assert(M.task_hand_in(H, "medic_bandages") == 2 && found.amount == 6 && extraction_task_ready(S.profile, "medic_bandages"), "the last two come off a larger stack")
	equipment_assert(M.task_finish(H, "medic_bandages") && M.money_total(S, "RUB") == 10000 && (locate(/obj/item/weapon/storage/firstaid/ifak) in room) && extraction_standing(S.profile, "medic") == 8, "the reward and the standing arrive together")
	equipment_assert(!M.task_finish(H, "medic_bandages") && M.money_total(S, "RUB") == 10000 && extraction_task_state(S.profile, "medic_painkillers") == "open", "it pays once and opens the next task")
	// Kills count in a raid, for whoever hurt the scavenger last.
	equipment_assert(!M.credit_kill(S, "scavenger"), "a kill at home counts for nothing")
	equipment_assert(M.save_home(S) && M.deploy(H), "task runner deploys")
	for (var/i in 1 to 3)
		var/mob/living/simple_animal/hostile/human/extraction/N = new(get_turf(H))
		N.provoke(H)
		N.death()
		qdel(N)
	equipment_assert(S.profile["tasks"]["armourer_scavengers"]["counts"][1] == 3, "three scavengers are counted")
	var/list/candidate = S.copy_profile()
	candidate["tasks"]["quartermaster_district"] = list("done" = FALSE, "counts" = list(0))
	candidate["tasks"]["importer_mall"] = list("done" = FALSE, "counts" = list(0))
	equipment_assert(S.commit(candidate) && S.extract(S.profile["raid_sequence"], M.records(M.player_roots(H))), "task runner extracts")
	H.forceMove(room)
	equipment_assert(S.profile["tasks"]["quartermaster_district"]["counts"][1] == (M.ID == MAP_EXTRACTION_SURVIVAL ? 1 : 0) && S.profile["tasks"]["importer_mall"]["counts"][1] == 0, "extracting counts for this map only")
	equipment_assert(M.task_finish(H, "armourer_scavengers") && M.money_total(S, "EUR") == 80, "the kill task pays")
	// Standing gates stock and takes a little off the price.
	var/list/stock = traders["armourer"]["stock"]
	candidate = S.copy_profile()
	candidate["level"] = 2
	candidate["standing"]["armourer"] = 14
	equipment_assert(S.commit(candidate) && !M.trader_buy(H, "armourer", stock.len, "EUR"), "[stock[stock.len]["label"]] needs more standing")
	candidate = S.copy_profile()
	candidate["standing"]["armourer"] = 50
	equipment_assert(S.commit(candidate) && extraction_trader_discount(S.profile, "armourer") == 5 && M.trader_buy(H, "armourer", stock.len, "EUR") && M.money_total(S, "EUR") == 23, "full standing sells the €60 grenade for €57")
	extraction_change_standing(candidate, "armourer", 500)
	equipment_assert(extraction_standing(candidate, "armourer") == 100, "standing stops at 100")
	equipment_assert(M.release(S), "task runner leaves")
	M.round_participants -= "taskrunner"
	qdel(H)
	exchange_rates = old
