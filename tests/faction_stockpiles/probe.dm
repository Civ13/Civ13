// Native faction stockpiles probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/game/mob/groups/faction_stockpiles.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/stockpile_probe/New()
	map = src
/mob/living/human/stockpile_probe
	var/obj/item/probe_hand = null
/mob/living/human/stockpile_probe/New()
	icon_update = FALSE
	return
/mob/living/human/stockpile_probe/get_active_hand()
	return probe_hand
/mob/living/human/stockpile_probe/get_inactive_hand()
	return null
/mob/living/human/stockpile_probe/restrained()
	return FALSE
/mob/living/human/stockpile_probe/put_in_hands(obj/item/W)
	return FALSE
var/stock_p_failures = 0
var/stock_p_runtime_error = FALSE
/proc/stock_p_check(condition, label)
	if (!condition)
		stock_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	stock_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/stockpile_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		stock_p_checks()
	catch(var/exception/e)
		stock_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = stock_p_failures, "runtime_error" = stock_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/stock_p_member(name, ckey, x)
	var/mob/living/human/stockpile_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "Eagles"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/stock_p_checks()
	var/mob/living/human/stockpile_probe/L = stock_p_member("Ada Reeve", "adareeve", 10)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/stockpile_probe/M = stock_p_member("Bo Tanner", "botanner", 11)

	stock_p_check(map.can_manage_stockpiles(L, "Eagles"), "the leader keeps the stockpiles")
	stock_p_check(!map.can_manage_stockpiles(M, "Eagles"), "an ordinary member does not")
	var/list/R = map.office_record("Eagles")
	R["offices"]["Quartermaster"] = list("stores")
	map.office_appoint("Eagles", "Quartermaster", "botanner", "Bo Tanner", 0)
	stock_p_check(map.can_manage_stockpiles(M, "Eagles"), "an officer with the stores power keeps them")

	var/list/row = map.add_faction_stockpile("Eagles", "Larder", "food", 5, 5, 1, 3, 3)
	stock_p_check(islist(row) && row["x2"] == 7 && row["y2"] == 7, "a 3x3 food stockpile is marked out")
	stock_p_check(istext(map.add_faction_stockpile("Eagles", "Other", "wood", 7, 7, 1, 2, 2)), "an overlapping stockpile is refused")
	stock_p_check(istext(map.add_faction_stockpile("Eagles", "Larder", "wood", 20, 20, 1, 2, 2)), "a second stockpile with the same name is refused")
	var/list/big = map.add_faction_stockpile("Eagles", "Yard", "nonsense", 15, 5, 1, 50, 50)
	stock_p_check(islist(big) && big["kind"] == "anything" && big["x2"] - big["x1"] == 9, "an unknown kind takes anything and sides stop at ten")
	stock_p_check(map.faction_stockpile_at("Eagles", locate(6, 6, 1)) == row && !map.faction_stockpile_at("Eagles", locate(6, 6, 1), 1), "a stockpile lies on its own storey")

	new /obj/item/weapon/reagent_containers/food/snacks/grown(locate(6, 6, 1))
	var/obj/item/stack/material/wood/W = new(locate(8, 8, 1))
	W.amount = 4
	stock_p_check(!faction_stockpile_tally(row, L) && !row["counts"], "a member away from a stockpile cannot count it")
	M.loc = locate(8, 7, 1)
	stock_p_check(faction_stockpile_tally(row, M), "a member beside it can")
	var/list/counts = row["counts"]
	stock_p_check(counts["food"] == 1 && !counts["wood"] && row["counted_by"] == "Bo Tanner", "the tally keeps the count and who made it")
	var/obj/structure/closet/crate/C = new(locate(5, 5, 1))
	new /obj/item/weapon/reagent_containers/food/snacks/grown(C)
	stock_p_check(faction_stockpile_count(row, M)["food"] == 2, "food in an unlocked crate counts")
	C.fitted_lock = new /datum/lock
	C.fitted_lock.locked = TRUE
	stock_p_check(faction_stockpile_count(row, M)["food"] == 1, "food in a locked crate does not")
	qdel(C)
	var/obj/structure/storage_container/log_chest/chest = new(locate(5, 5, 1))
	chest.ensure_storage()
	var/obj/item/stored = new /obj/item/weapon/reagent_containers/food/snacks/grown(chest.storage)
	stock_p_check(faction_stockpile_count(row, M)["food"] == 2, "food in an unlocked storage chest counts")
	qdel(stored) // a removed chest spills what it holds
	qdel(chest)
	var/obj/item/weapon/storage/lockbox/box = new(locate(5, 5, 1))
	stored = new /obj/item/weapon/reagent_containers/food/snacks/grown(box)
	box.locked = TRUE
	stock_p_check(faction_stockpile_count(row, M)["food"] == 1, "food in a locked lockbox does not")
	box.locked = FALSE
	stock_p_check(faction_stockpile_count(row, M)["food"] == 2, "food in an unlocked lockbox does")
	qdel(stored)
	qdel(box)
	var/turf/between = locate(7, 7, 1)
	M.loc = locate(8, 8, 1)
	between.opacity = TRUE
	stock_p_check(!faction_stockpile_count(row, M)["food"], "food behind a wall does not")
	between.opacity = FALSE
	stock_p_check(faction_stockpile_count(row, M)["food"] == 1, "food in plain sight does")
	var/list/loose = map.faction_loose_goods("Eagles", M)
	stock_p_check(loose["wood"] == 4, "logs in sight outside the stockpiles count as loose by their amount")
	stock_p_check(length(map.faction_stocks_sections("Eagles", M)) == 3, "the stocks panel lists the tallies, the totals and the loose goods")

	map.recruitment_rename_faction("Eagles", "Hawks")
	stock_p_check(map.faction_stockpile_named("Hawks", "Larder") && !length(map.faction_stockpiles("Eagles")), "stockpiles follow a renamed faction")
	map.remove_faction_stockpile("Hawks", map.faction_stockpile_named("Hawks", "Larder"))
	stock_p_check(length(map.faction_stockpiles("Hawks")) == 1, "a removed stockpile is gone")
