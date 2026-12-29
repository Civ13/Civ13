// Native work details probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_work_details.dm and faction_away_jobs.dm:
// who does which job, and a worker who reaps, sows, fells and puts things back.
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
/obj/map_metadata/work_probe/New()
	map = src
/obj/map_metadata/work_probe/uses_durable_metadata()
	return TRUE
var/work_p_failures = 0
var/work_p_runtime_error = FALSE
/proc/work_p_check(condition, label)
	if (!condition)
		work_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	work_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		new /obj/map_metadata/work_probe
		map.ID = MAP_NOMADS_GAIA
		map.persistence = TRUE
		if (!all_species.len)
			makeDatumRefLists()
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		time_of_day = "Morning"
		work_p_checks()
	catch(var/exception/e)
		work_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = work_p_failures, "runtime_error" = work_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/work_p_member(name, account, x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = name
	H.name = name
	H.civilization = "Eagles"
	H.take_persistence_ownership(account)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	human_mob_list |= H
	return H

/// Puts H to sleep in a bed of their own, as Sleep does.
/proc/work_p_bed(mob/living/human/H)
	var/obj/structure/bed/B = new(H.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = H.persistence_owner_ckey
	H.apply_saved_bed_sleep(B, H.persistence_owner_ckey)
	return B

/proc/work_p_checks()
	var/mob/living/human/L = work_p_member("Ada Reeve", "adareeve", 28, 28)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/W = work_p_member("Bo Tanner", "botanner", 6, 10)
	var/obj/structure/bed/B = work_p_bed(W)
	var/owner = W.persistence_owner_ckey

	// Who does what.
	work_p_check(map.faction_job_allowed("Eagles", "farming", owner), "a faction that set nothing has everybody do everything")
	map.set_faction_work_mode("Eagles", "farming", "selected")
	work_p_check(!map.faction_job_allowed("Eagles", "farming", owner), "an unselected member does not do a job for selected members")
	map.toggle_faction_work_member("Eagles", "farming", owner, W.real_name)
	work_p_check(map.faction_job_allowed("Eagles", "farming", owner) && findtext(map.faction_work_text("Eagles", "farming"), "Bo Tanner"), "a selected member does, and is named")
	map.set_faction_work_mode("Eagles", "farming", "nobody")
	work_p_check(!map.faction_job_allowed("Eagles", "farming", owner), "nobody wins over the selection")
	map.set_faction_work_mode("Eagles", "farming", "selected")
	work_p_check(map.faction_job_allowed("Eagles", "farming", owner), "the selection is kept meanwhile")
	work_p_check(!map.set_faction_work_mode("Eagles", "farming", "sometimes") && !map.faction_job_allowed("Eagles", "alchemy", owner), "an unknown mode or job is refused")
	map.recruitment_rename_faction("Eagles", "Hawks")
	work_p_check(map.faction_job_allowed("Hawks", "farming", owner) && map.faction_work_detail("Hawks", "farming")["mode"] == "selected", "work details follow a renamed faction")
	map.recruitment_rename_faction("Hawks", "Eagles")
	work_p_check(faction_work_members("Eagles")[owner] == W, "a sleeping member can be selected")

	// A field, a woodlot and the stockpiles.
	map.add_faction_stockpile("Eagles", "Tools", "tools", 10, 14, 1, 1, 1)
	map.add_faction_stockpile("Eagles", "Seeds", "seeds", 12, 14, 1, 1, 1)
	map.add_faction_stockpile("Eagles", "Wood", "wood", 14, 14, 1, 1, 1)
	var/list/field = map.add_faction_stockpile("Eagles", "South field", "field", 10, 8, 1, 3, 1)
	var/list/lot = map.add_faction_stockpile("Eagles", "Copse", "woodlot", 16, 8, 1, 3, 3)
	work_p_check(islist(field) && field["kind"] == "field" && lot["kind"] == "woodlot", "a field and a woodlot are marked out")
	for (var/turf/T in block(locate(10, 8, 1), locate(12, 8, 1)))
		T.ChangeTurf(/turf/floor/dirt/ploughed, FALSE, FALSE)
		T.is_plowed = TRUE
	season = "SUMMER"
	var/obj/item/loose = new /obj/item/stack/material/wood(locate(11, 8, 1))
	work_p_check(!map.faction_stockpile_stored_at("Eagles", loose.loc) && (loose in map.faction_haul_goods("Eagles", 1)), "goods lying in a field are not stored yet")
	qdel(loose)
	var/obj/structure/farming/plant/wheat/P = new(locate(10, 8, 1))
	P.stage = P.readyStageMin
	var/obj/structure/farming/plant/wheat/young = new(locate(11, 8, 1))
	var/obj/item/weapon/material/hatchet/axe = new(locate(10, 14, 1))
	var/turf/shelf = axe.loc

	character_away_choose("botanner", 1, TRUE)
	for (var/job in list("hauling", "woodcutting"))
		map.set_faction_work_mode("Eagles", job, "nobody")
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	work_p_check(worker && worker.work_spot == P && worker.task == "reap", "a member gets up to reap a ripe crop")
	W.stat = CONSCIOUS
	work_p_until(W, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(work_p_farmed), worker))
	work_p_check(QDELETED(P) && worker.reaped == 1, "the ripe crop is reaped with a borrowed hatchet")
	work_p_check(!QDELETED(young) && young.loc == locate(11, 8, 1), "a growing crop is left alone")
	var/obj/structure/farming/plant/new_crop = locate(/obj/structure/farming/plant) in locate(12, 8, 1)
	work_p_check(worker.sown == 2 && istype(new_crop, /obj/structure/farming/plant/wheat), "bare plots are sown with the crop that stood there")
	worker.next_field_look = INFINITY
	work_p_until(W, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(work_p_lies), axe, shelf))
	work_p_check(axe.loc == shelf && !worker.tool, "the hatchet goes back to its stockpile")

	// Felling.
	var/obj/structure/wild/tree/live_tree/tree = new(locate(17, 9, 1))
	var/obj/structure/wild/tree/live_tree/other = new(locate(22, 9, 1))
	work_p_check(!worker.choose_work(), "a tree stands while nobody cuts wood")
	map.set_faction_work_mode("Eagles", "woodcutting", "everybody")
	worker.next_tree_look = 0
	work_p_check(worker.choose_work() && worker.work_spot == tree, "the tree in the woodlot is chosen, not the one outside")
	work_p_until(W, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(work_p_gone), tree))
	work_p_check(QDELETED(tree) && worker.felled == 1 && !QDELETED(other), "the worker fells it")
	var/obj/item/stack/material/wood/logs = locate() in locate(17, 9, 1)
	work_p_check(logs && logs.amount == 7, "it gives its ordinary logs")
	map.set_faction_work_mode("Eagles", "hauling", "everybody")
	processes?.away_work?.looked?.Cut()
	work_p_until(W, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(work_p_lies), logs, locate(14, 14, 1)))
	work_p_check(logs.loc == locate(14, 14, 1), "the logs are hauled to the wood stockpile")

	// Hungry cats, fed from a food stockpile.
	map.add_faction_stockpile("Eagles", "Larder", "food", 5, 14, 1, 2, 2)
	var/obj/item/meat = new /obj/item/weapon/reagent_containers/food/snacks/meat(locate(5, 14, 1))
	var/mob/living/simple_animal/pet/cat/cat = new(locate(9, 11, 1))
	var/mob/living/simple_animal/pet/cat/wild/stray = new(locate(8, 11, 1))
	stray.simplehunger = 100
	worker.next_pet_look = 0
	work_p_check(!worker.find_hungry_cat(), "a fed cat and a wildcat are left alone")
	cat.simplehunger = 200
	map.set_faction_work_mode("Eagles", "animals", "nobody")
	worker.next_pet_look = 0
	work_p_check(!worker.choose_work() || worker.task != "feed", "nobody feeds a cat when the work details say so")
	map.set_faction_work_mode("Eagles", "animals", "everybody")
	worker.next_pet_look = 0
	work_p_check(worker.choose_work() && worker.task == "feed" && worker.work_spot == cat, "a hungry tame cat is work")
	cat.simplehunger = 200
	work_p_until(W, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(work_p_gone), meat))
	work_p_check(QDELETED(meat) && worker.cats_fed == 1 && cat.simplehunger > 500, "the worker feeds it meat from the stockpile")
	work_p_check(!worker.pet_food && !worker.find_hungry_cat(), "and then has nothing more to do for it")
	qdel(cat)
	qdel(stray)

	time_of_day = "Night"
	work_p_until(W, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(work_p_asleep), W))
	work_p_check(W.inducedSSD && W.loc == B.loc && axe.loc == shelf, "at night the tool is put back and the worker sleeps in their bed")

/// Lets the worker think until done says so, for at most 45 seconds.
/proc/work_p_until(mob/living/human/H, datum/callback/done)
	var/deadline = world.time + 45 SECONDS
	while (world.time < deadline && H.away_worker && !done.Invoke())
		H.away_worker.think()
		sleep(5)

/proc/work_p_farmed(datum/agent_character/disconnect/away/worker)
	return worker.reaped >= 1 && worker.sown >= 2
/proc/work_p_lies(obj/item/I, turf/T)
	return I.loc == T
/proc/work_p_gone(atom/A)
	return QDELETED(A)
/proc/work_p_asleep(mob/living/human/H)
	return H.inducedSSD
