// Shared start of the away building probes (probe.dm, pen_probe.dm), never in the game DME.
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
/obj/map_metadata/build_probe/New()
	map = src
/obj/map_metadata/build_probe/uses_durable_metadata()
	return TRUE
var/build_p_failures = 0
var/build_p_runtime_error = FALSE
/proc/build_p_check(condition, label)
	if (!condition)
		build_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	build_p_runtime_error = TRUE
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
		new /obj/map_metadata/build_probe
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
		build_p_checks()
	catch(var/exception/e)
		build_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = build_p_failures, "runtime_error" = build_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/build_p_member(name, account, x, y)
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
/proc/build_p_bed(mob/living/human/H)
	var/obj/structure/bed/B = new(H.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = H.persistence_owner_ckey
	H.apply_saved_bed_sleep(B, H.persistence_owner_ckey)
	return B

/proc/build_p_recipes()
	craftlist_lists["global"] = list()
	for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
		if (findtext(line, "RECIPE: ") && !findtext(line, "//"))
			craftlist_lists["global"] += list(splittext(replacetext(line, "RECIPE: ", ""), ","))

/proc/build_p_stock(path, amount, x, y)
	var/obj/item/I = new path(locate(x, y, 1))
	I.amount = amount
	return I

/proc/build_p_peg(x, y, list/wants, set_id = "house-adareeve-1-1")
	return build_marker_place(locate(x, y, 1), wants, set_id, "Hut")

/// Lets the worker think until no peg of the set is left, or time is up.
/proc/build_p_until_built(mob/living/human/H, set_id, time)
	var/deadline = world.time + time
	while (world.time < deadline && H.away_worker && length(build_markers_of(set_id)))
		H.away_worker.think()
		H.nutrition = H.max_nutrition
		H.water = H.max_water
		sleep(2)

/proc/build_p_until_idle(mob/living/human/H, time)
	var/deadline = world.time + time
	var/quiet = 0
	while (world.time < deadline && H.away_worker && quiet < 15)
		var/datum/agent_character/disconnect/away/W = H.away_worker
		W.think()
		quiet = (W.busy || W.route_running || W.work_spot || W.haul_load) ? 0 : quiet + 1
		sleep(2)

/// A member with a bed at 10, 18 and a stockpile beside it, who knows how to build.
/proc/build_p_worker()
	build_p_recipes()
	if (!get_research_node("resource_processing"))
		build_research_tree()
	map.ordinal_age = 6
	var/mob/living/human/L = build_p_member("Ada Reeve", "adareeve", 28, 28)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/W = build_p_member("Bo Tanner", "botanner", 10, 18)
	W.setStat("strength", 400)
	W.setStat("crafting", 300)
	build_p_bed(W)
	map.add_faction_stockpile("Eagles", "Stuff", "anything", 13, 20, 1, 4, 3)
	character_away_choose("botanner", 1, TRUE)
	return W

/proc/build_p_teach(mob/living/human/W)
	W.recipe_knowledge_initialized = TRUE
	W.known_recipe_nodes = list()
	for (var/path in list(/obj/covers/wood, /obj/covers/cobblestone, /obj/covers/stone_wall, /obj/covers/wood_wall/log_build, /obj/item/weapon/roofbuilder, /obj/structure/simple_door/key_door/anyone/wood, /obj/structure/window_frame/joined, /obj/structure/table/wood))
		var/node = get_recipe_node_req("[path]")
		if (node)
			W.known_recipe_nodes |= node
