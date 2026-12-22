// The four sparse kinds every build has written: ground, building, orbit and
// fixture. Shared by the probe and by run.py's comparison against an older
// revision, so it may only use names both builds have. Everything here is
// fixed: two builds that save the same way write the same bytes.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 12
	maxz = 2
	fps = 20
	turf = /turf/sky/building
	area = /area/caribbean/nomads/orbit

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "The sparse baseline fixture has no remote operations."

var/global/sparse_failed = FALSE

/proc/sparse_result(text)
	fdel("sparse_baselines_result.txt")
	text2file(text, "sparse_baselines_result.txt")

/proc/sparse_fail(text)
	if (sparse_failed)
		return
	sparse_failed = TRUE
	world.log << "FAIL: [text]"
	sparse_result("FAIL: [text]")
	del(world)
	sleep(1)

/proc/sparse_check(condition, text)
	if (!condition)
		sparse_fail(text)

/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	sparse_fail("runtime [e] on [e.file]:[e.line]")

/obj/map_metadata/nomads/New()
	map = src

/obj/map_metadata/nomads/orbit/New()
	map = src

/proc/sparse_put(type, x, y, z)
	var/turf/T = locate(x, y, z)
	T.ChangeTurf(type, FALSE, FALSE)
	return locate(x, y, z)

/proc/sparse_fill(type, z)
	for (var/y = 1 to world.maxy)
		for (var/x = 1 to world.maxx)
			sparse_put(type, x, y, z)

// Things on a level: a bare changed floor, a named floor, an item, a closet
// with an item inside, a structure with a changed field.
/proc/sparse_furnish(z, floor_type)
	sparse_put(floor_type, 3, 3, z)
	var/turf/named = sparse_put(floor_type, 4, 3, z)
	named.name = "a marked floor"
	var/obj/item/stack/material/steel/S = new(locate(6, 3, z))
	S.amount = 7
	S.pixel_x = 3
	S.pixel_y = -2
	var/obj/structure/closet/crate/C = new(locate(8, 5, z))
	C.name = "a marked crate"
	var/obj/item/weapon/paper/P = new(C)
	P.info = "inside"
	P.pixel_x = 0
	P.pixel_y = 0
	var/obj/structure/table/wood/W = new(locate(11, 9, z))
	W.dir = 4

/proc/sparse_world_start(map_type)
	OpenPortNone()
	generate_gameid()
	if (!config)
		config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.nanomanager = new /datum/nanomanager
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	job_master = new
	building_compiled_maxz = 1
	rand_seed(13)
	map = new map_type(locate(1, 1, 1))
	map.persistence = TRUE
	season = "SUMMER"
	time_of_day = "Midday"
	game_id = "sparse-baseline-round"

/proc/OpenPortNone()
	world.OpenPort("none")

// What stands on every cell of the world, as text.
/proc/sparse_describe(atom/movable/M)
	var/list/inside = list()
	for (var/atom/movable/held in M)
		inside += sparse_describe(held)
	var/amount = ("amount" in M.vars) ? M.vars["amount"] : ""
	var/info = ("info" in M.vars) ? M.vars["info"] : ""
	return "[M.type]|[M.name]|[M.dir]|[M.pixel_x],[M.pixel_y]|[amount]|[info]([jointext(inside, ";")])"

/proc/sparse_inventory()
	var/list/rows = list()
	for (var/z = 1 to world.maxz)
		for (var/y = 1 to world.maxy)
			for (var/x = 1 to world.maxx)
				var/turf/T = locate(x, y, z)
				var/area/A = T.loc
				var/list/things = list()
				for (var/obj/O in T)
					if (O.should_save && !istype(O, /obj/map_metadata))
						things += sparse_describe(O)
				rows += "[x],[y],[z] [T.type] [T.name] [A.type] [jointext(things, " + ")]"
	return jointext(rows, "\n")

// Each level's sparse header, as "kind saved cells".
/proc/sparse_headers()
	var/list/rows = list()
	for (var/z = 1 to world.maxz)
		var/savefile/F = new("map_saves/[z].sav")
		var/list/header = map_storage.sparse_level_header(F)
		rows += header ? "[header["kind"]] [header["cells"]]" : "full"
	return jointext(rows, ", ")

/proc/sparse_save(name)
	sparse_check(map_storage.Save_World(), "[name]: the world saves ([map_storage.last_error])")
	world.log << "Levels: [sparse_headers()]"
	fdel("inventory.txt")
	text2file(sparse_inventory(), "inventory.txt")

/proc/sparse_load(name)
	var/loaded = ticker.loadmap()
	sparse_check(loaded, "[name]: the save loads ([map_storage.last_error])")
	fdel("inventory.txt")
	text2file(sparse_inventory(), "inventory.txt")

// Each scene, or with built = FALSE only its server: a load must bring the rest.
/proc/sparse_scene_ground(built = TRUE)
	sparse_world_start(/obj/map_metadata/nomads)
	if (!built)
		return
	// Rock with a strip of dirt through it: the dirt cells become plain templates.
	sparse_fill(/turf/floor/rocky, 1)
	for (var/x = 1 to world.maxx)
		sparse_put(/turf/floor/dirt, x, 7, 1)
	sparse_furnish(1, /turf/floor/plating)
	sparse_furnish(2, /turf/floor/plating/concrete)

/proc/sparse_scene_fixture(built = TRUE)
	sparse_world_start(/obj/map_metadata/nomads)
	map_storage.sparse_level_override = list("1" = /turf/floor/beach/sand, "2" = "ground")
	if (!built)
		return
	sparse_fill(/turf/floor/beach/sand, 1)
	sparse_fill(/turf/floor/rocky, 2)
	sparse_furnish(1, /turf/floor/plating/concrete)
	sparse_furnish(2, /turf/floor/plating/concrete)

/proc/sparse_scene_orbit(built = TRUE)
	sparse_world_start(/obj/map_metadata/nomads/orbit)
	if (!built)
		return
	sparse_fill(/turf/floor/space/orbit, 1)
	sparse_fill(/turf/floor/space/orbit, 2)
	sparse_furnish(1, /turf/floor/plating)
