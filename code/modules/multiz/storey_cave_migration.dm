// One-off migration of a map's cave levels onto rock storeys (slice 5a of the
// ocean and underground plan, docs/rock-storeys.md "Moving the caves").
//
// The underground levels under the surface (the cave at depth 1 and the
// deeper ones) become rock storeys of the surface, each level at the top
// storey of its rock band (cave_migration_storey): depth 1 -> storey -3,
// depth 2 -> -9, depth 3 -> -17, depth 4 -> -25.
//
//   - every open cave cell (formed, not rock) becomes a gallery floor of its
//     storey on the surface tile over it. A floor someone laid keeps its look;
//     cave water becomes an underground pool, lava molten rock;
//   - a wall built down there becomes a loft wall of that storey;
//   - every other structure and machine becomes a fitting of the storey, items
//     lie on its floor, people and bodies wake on it, animals walk it;
//   - a ladder, stairs or tunnel between the surface and a cave, or between two
//     caves, becomes a shaft: a floor cut on every storey between, with a
//     shaft ladder from each storey to the next (/obj/structure/loft_stairs/upper_ladder/shaft);
//   - rock faces close in every gallery. Undug rock is not moved: the land's
//     seed makes it again, with its veins, when someone digs.
//
// A cell that can't move (under a wall standing on the land above, in the
// water column under a sea or lake, too deep for a storey) is named in the
// report; the people, items and crates on it go to the nearest moved cell of
// its level, or up to the nearest clear ground. Vehicles are left and named.
// Gaia's sea layer (on its cave level) is skipped here: slice 5b moves it.
//
// The host runs it on a copy of a stopped region: the world restores the save
// with -params migrate_caves=1, migrates, saves, writes cave_migration.json and
// ends. migrate_caves=dry migrates in memory, reports and ends without saving.
// The levels stay allocated until the level drop removes them (slice 5c).
// tests/storey_cave_migration/probe.dm checks it.

#define CAVE_MIGRATION_REACH 15 // how far the things on a cell that can't move look for a moved one

/// Returns "1" or "dry" when the world was started with the cave migration option, or null.
/proc/cave_migration_requested()
	if (!islist(world.params))
		return null
	var/mode = world.params["migrate_caves"]
	return (mode == "1" || mode == "dry") ? mode : null

/// Startup hook that runs the cave migration when it was requested.
/hook/startup/proc/cave_migration()
	var/mode = cave_migration_requested()
	if (mode)
		cave_migration_run(mode == "dry")
	return TRUE

/// Returns the rock storey the underground level at depth moves to, or null when there is none that deep.
/proc/cave_migration_storey(depth)
	if (!isnum(depth) || depth < 1)
		return null
	var/storey = -25 - 2 * (depth - 4)
	switch (depth)
		if (1)
			storey = -3
		if (2)
			storey = -9
		if (3)
			storey = -17
		if (4)
			storey = -25
	return storey_hide_level(storey) ? storey : null

/// Returns TRUE when cave cell T is open: formed, not rock, not the bedrock rim.
/proc/cave_migration_open(turf/T)
	return T && !T.density && !dug_underground_unformed(T) && !istype(T, /turf/wall)

/// Returns why the cave cell under surface tile G can't become a gallery of storey, or null.
/proc/cave_migration_refusal(turf/G, storey)
	if (!G)
		return "off_map"
	if (G.x <= 1 || G.y <= 1 || G.x >= world.maxx || G.y >= world.maxy)
		return "bedrock"
	// A wall standing on the land above stands on every storey of its tile.
	if (G.density)
		return "under_walls"
	if (sea_storey_is_water(G, storey))
		return "under_water"
	var/obj/structure/loft/L = loft_at(G, storey)
	if (L && !istype(L, /obj/structure/loft/cellar))
		return "taken"
	return null

/// Returns TRUE when AM is a vehicle part the migration leaves where it is.
/proc/cave_migration_vehicle(atom/movable/AM)
	return istype(AM, /obj/structure/vehicleparts) || istype(AM, /obj/structure/vehicle)

/// Lays the gallery floor of storey on surface tile G for cave cell T. Returns it.
/proc/cave_migration_floor(turf/G, storey, turf/T, list/report)
	var/obj/structure/rock_face/F = rock_face_at(G, storey)
	if (F)
		qdel(F)
	var/obj/structure/loft/cellar/C = loft_at(G, storey)
	if (istype(C))
		report["floors_already_dug"]++
		return C
	var/obj/structure/loft/cellar/rock/R = new(G)
	R.rock_floor_on(storey)
	// A floor someone laid down there keeps its look; bare cave floor is bare rock.
	if (!istype(T, /turf/floor/dirt) && !istype(T, /turf/floor/beach/water) && !istype(T, /turf/floor/lava))
		storey_migration_copy_look(R, T)
	if (istype(T, /turf/floor/beach/water))
		var/obj/structure/sink/puddle/nomosquitoes/cave/P = new(G)
		P.storey_fitting_put(storey)
		report["pools"]++
	else if (istype(T, /turf/floor/lava))
		var/obj/structure/cave_lava/V = new(G)
		V.storey_fitting_put(storey)
		report["lava"]++
	report["floors"]++
	return R

/// Returns the floor someone can stand on of storey on surface tile G (not a wall), or null.
/proc/cave_migration_floor_at(turf/G, storey)
	for (var/obj/structure/loft/L in G)
		if (!QDELETED(L) && L.storey == storey && !L.blocks)
			return L
	return null

/// Returns TRUE when cave cell T holds anything the migration moves or names.
/proc/cave_migration_has_things(turf/T)
	for (var/atom/movable/AM in T)
		if (!storey_migration_ignored(AM))
			return TRUE
	return FALSE

/// Puts animal M on floor F of its tile at once, with no climb.
/proc/cave_migration_animal_on(mob/living/M, obj/structure/loft/F)
	M.forceMove(get_turf(F))
	M.loft_floor = F
	M.layer = LOFT_WALKER_LAYER
	M.invisibility = F.hide_level
	M.update_sight()

/// Moves movable AM from a cave cell onto storey on surface tile G, the way its kind goes. Returns TRUE when moved.
/proc/cave_migration_place(atom/movable/AM, turf/G, storey, list/report, list/cables = null)
	if (istype(AM, /obj/structure) || istype(AM, /obj/machinery))
		var/obj/S = AM
		S.forceMove(G)
		S.storey_fitting_put(storey)
		if (cables && istype(S, /obj/structure/cable))
			cables += S
		report["fittings"]++
		storey_migration_count(report, "fitting_types", "[S.type]")
		return TRUE
	if (istype(AM, /obj/item))
		storey_migration_item_to(AM, G, storey) // storey_upper_migration.dm
		report["items"]++
		return TRUE
	if (istype(AM, /obj/effect/decal))
		AM.forceMove(G)
		loft_decal_lay(AM, storey)
		report["decals"]++
		return TRUE
	if (ishuman(AM))
		var/mob/living/human/H = AM
		H.forceMove(G)
		if (!H.loft_wake_on(storey) && storey)
			// A gallery a carried fitting has just filled: the nearest clear ground instead.
			H.forceMove(underground_migration_spot(G.x, G.y, G.z))
			H.loft_wake_on(0)
			report["people_up"]++
		if (H.ckey)
			var/list/people = report["people"]
			people += H.ckey
		else
			report["bodies"]++
		return TRUE
	if (isliving(AM))
		var/obj/structure/loft/F = cave_migration_floor_at(G, storey)
		if (F)
			cave_migration_animal_on(AM, F)
		else
			AM.forceMove(G)
		report["animals"]++
		return TRUE
	return FALSE

/// Returns the storey a ladder, stairs or tunnel mouth on level z opens onto, or null when z is not the surface or a cave.
/proc/cave_migration_level_storey(z, surface, obj/structure/multiz/M = null)
	if (z == surface)
		// A tunnel mouth dug from a cellar floor opens into the cellar (storey_cellars.dm).
		return (M && M.storey_fitting < 0) ? M.storey_fitting : 0
	var/depth = underground_depth_of(z)
	return depth ? cave_migration_storey(depth) : null

/// Cuts a shaft on surface tile G from storey upper down to storey lower: a floor on every storey under upper, and a ladder from each to the next. Returns the ladders made.
/proc/cave_migration_shaft(turf/G, upper, lower, list/report)
	. = 0
	for (var/s = lower, s < upper, s++)
		if (!loft_at(G, s))
			if (rock_storey(s))
				var/obj/structure/loft/cellar/rock/R = new(G)
				R.rock_floor_on(s)
			else
				storey_cellar_lay(G, s)
			report["shaft_floors"]++
	for (var/s = upper, s > lower, s--)
		var/obj/structure/loft_stairs/upper_ladder/shaft/L = new(G)
		L.from_storey = s
		L.storey = s - 1
		if (s < 0)
			L.storey_fitting_put(s)
		.++
	report["shaft_ladders"] += .

/// Returns TRUE when AM is a fixed thing (a bed, kiln or mine support) a cell that can't move carries to a moved cell near it.
/proc/cave_migration_carried(atom/movable/AM)
	if (!(istype(AM, /obj/structure) || istype(AM, /obj/machinery)))
		return FALSE
	return !istype(AM, /obj/structure/multiz) && !istype(AM, /obj/structure/loft) && !istype(AM, /obj/structure/rock_face) && !cave_migration_vehicle(AM)

/// Returns a moved cell of depth's level near x, y (within CAVE_MIGRATION_REACH), as list(surface tile, storey), or null.
/proc/cave_migration_near(list/moved, x, y, depth)
	for (var/r = 1 to CAVE_MIGRATION_REACH)
		for (var/dx = -r to r)
			for (var/dy = -r to r)
				if (max(abs(dx), abs(dy)) != r)
					continue
				var/list/spot = moved["[x + dx],[y + dy],[depth]"]
				if (spot)
					return spot
	return null

/// Moves everything on the cave levels onto rock storeys of the surface. Returns the report.
/proc/cave_migration_migrate()
	var/list/report = list("floors" = 0, "floors_already_dug" = 0, "pools" = 0, "lava" = 0, "walls" = 0, "fittings" = 0, "items" = 0, "decals" = 0, "people" = list(), "people_up" = 0, "bodies" = 0, "animals" = 0, "roofs_removed" = 0, "shafts" = 0, "shaft_floors" = 0, "shaft_ladders" = 0, "vehicle_tiles" = 0, "stuck_cells" = 0, "stuck_moved_near" = 0, "stuck_moved_up" = 0, "dropped_moved" = 0, "sea_layer_cells" = 0, "sea_layer_things" = 0)
	var/list/caves = underground_levels()
	var/surface = underground_surface_z()
	report["surface_z"] = surface
	var/list/levels = list()
	for (var/depth = 1 to caves.len)
		levels["[caves[depth]]"] = cave_migration_storey(depth)
	report["levels"] = levels
	if (!caves.len)
		return report
	var/sea_z = sea_layer_z()
	var/list/queued_before = building_collapse_fast + building_collapse_final + building_collapse_slow
	// Ladders, stairs and tunnels between the surface and the caves, and between caves: each becomes a shaft.
	var/list/shafts = list()
	var/list/climbs = list()
	for (var/obj/structure/multiz/M in world)
		if (QDELETED(M) || !isturf(M.loc))
			continue
		var/own = cave_migration_level_storey(M.z, surface, M)
		if (isnull(own))
			continue
		var/other_z = M.istop ? multiz_level_below(M.z) : multiz_level_above(M.z)
		var/other = other_z ? cave_migration_level_storey(other_z, surface, M.target) : null
		if (isnull(other) || other == own)
			continue
		var/upper = max(own, other)
		var/lower = min(own, other)
		shafts["[M.x],[M.y],[upper],[lower]"] = TRUE
		climbs += M
	for (var/obj/structure/multiz/M in climbs)
		M.target = null
		qdel(M)
	// The cells, level by level.
	var/list/moved = list()
	var/list/stuck = list()
	var/list/galleries = list()
	var/list/cables = list()
	for (var/depth = 1 to caves.len)
		var/z = caves[depth]
		var/storey = cave_migration_storey(depth)
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			if (z == sea_z && sea_layer_cell(T))
				report["sea_layer_cells"]++
				for (var/atom/movable/AM in T)
					if (!storey_migration_ignored(AM))
						report["sea_layer_things"]++
				continue
			var/open = cave_migration_open(T)
			var/things = cave_migration_has_things(T)
			if (!open && !things)
				continue
			var/turf/G = locate(T.x, T.y, surface)
			var/why = isnull(storey) ? "too_deep" : (open ? cave_migration_refusal(G, storey) : "in_rock")
			var/vehicle = FALSE
			for (var/atom/movable/AM in T)
				if (cave_migration_vehicle(AM))
					vehicle = TRUE
					break
			if (vehicle)
				report["vehicle_tiles"]++
				storey_migration_count(report, "vehicles_at", "[T.x],[T.y],[T.z]")
				continue
			if (why)
				// An empty gallery that can't move is only counted; one with things on it is named.
				storey_migration_count(report, "stuck", why)
				report["stuck_cells"]++
				if (things)
					stuck += T
					stuck[T] = why
				continue
			cave_migration_floor(G, storey, T, report)
			moved["[T.x],[T.y],[depth]"] = list(G, storey)
			galleries["[G.x],[G.y],[storey]"] = G
			var/list/walls = list()
			var/list/rest = list()
			for (var/atom/movable/AM in T)
				if (storey_migration_ignored(AM))
					continue
				if (istype(AM, /obj/covers))
					var/obj/covers/C = AM
					if (C.wall)
						walls += C
					else
						// A floor laid over the cave floor gives the gallery its look.
						storey_migration_copy_look(loft_at(G, storey), C)
						qdel(C)
				else if (istype(AM, /obj/roof))
					report["roofs_removed"]++
					qdel(AM)
				else
					rest += AM
			for (var/obj/covers/C in walls)
				var/obj/structure/loft/W = storey_migration_piece(G, storey_migration_hard(C) ? /obj/structure/loft/wall/built/stone : /obj/structure/loft/wall/built, storey, C)
				W.name = C.name
				report["walls"]++
				qdel(C)
			for (var/atom/movable/AM in rest)
				if (!QDELETED(AM) && AM.loc == T && !cave_migration_place(AM, G, storey, report, cables))
					storey_migration_count(report, "left_behind", "[AM.type]")
			TICK_CHECK
	// Shafts, once every gallery they join is laid.
	for (var/key in shafts)
		var/list/parts = splittext(key, ",")
		var/turf/G = locate(text2num(parts[1]), text2num(parts[2]), surface)
		cave_migration_shaft(G, text2num(parts[3]), text2num(parts[4]), report)
		var/lower = text2num(parts[4])
		for (var/s = lower, s < text2num(parts[3]), s++)
			if (rock_storey(s))
				galleries["[G.x],[G.y],[s]"] = G
		report["shafts"]++
	// What stood on a cell that can't move goes to the nearest moved cell of its level, or up to clear ground.
	for (var/turf/T in stuck)
		var/why = stuck[T]
		storey_migration_count(report, "stuck_at", "[T.x],[T.y],[T.z] [why]")
		var/depth = underground_depth_of(T.z)
		var/list/spot = cave_migration_near(moved, T.x, T.y, depth)
		for (var/atom/movable/AM in T)
			if (storey_migration_ignored(AM) || QDELETED(AM) || AM.loc != T)
				continue
			if (!(ishuman(AM) || isliving(AM) || istype(AM, /obj/item) || cave_migration_carried(AM)))
				if (!istype(AM, /obj/covers) && !istype(AM, /obj/roof) && !istype(AM, /obj/effect))
					storey_migration_count(report, "left_behind", "[AM.type]")
				continue
			if (spot)
				cave_migration_place(AM, spot[1], spot[2], report, cables)
				report["stuck_moved_near"]++
			else
				var/turf/up = underground_migration_spot(T.x, T.y, surface)
				if (!(ismob(AM) || istype(AM, /obj/item)) && !underground_migration_clear(up))
					// No gallery near and no clear ground: it stays put and the drop refuses until someone moves it.
					storey_migration_count(report, "left_behind", "[AM.type]")
					continue
				AM.forceMove(up)
				if (ishuman(AM))
					var/mob/living/human/H = AM
					H.loft_wake_on(0)
				report["stuck_moved_up"]++
	// Anything a cell's own move dropped on it (planks from a floor taken up) follows to its gallery.
	for (var/key in moved)
		var/list/parts = splittext(key, ",")
		var/turf/T = locate(text2num(parts[1]), text2num(parts[2]), caves[text2num(parts[3])])
		var/list/spot = moved[key]
		for (var/atom/movable/AM in T)
			if (storey_migration_ignored(AM) || QDELETED(AM) || AM.loc != T || istype(AM, /obj/covers) || istype(AM, /obj/roof) || istype(AM, /obj/effect))
				continue
			if (cave_migration_place(AM, spot[1], spot[2], report, cables))
				report["dropped_moved"]++
	// Cables join up where they now lie, as after the sea move.
	for (var/obj/structure/cable/C in cables)
		if (!QDELETED(C))
			C.link_end_neighbors(null, FALSE)
	for (var/obj/structure/cable/C in cables)
		if (!QDELETED(C))
			C.rebuild_supply()
	// Rock faces close in every gallery; caverns stay shut until someone breaks in for real.
	var/was_opening = rock_cavern_opening
	rock_cavern_opening = TRUE
	for (var/key in galleries)
		var/turf/G = galleries[key]
		var/list/parts = splittext(key, ",")
		rock_faces_around(G, text2num(parts[3]))
		TICK_CHECK
	rock_cavern_opening = was_opening
	for (var/key in galleries)
		rock_sight_bump(galleries[key])
	// The moves asked nothing to fall.
	for (var/list/queue in list(building_collapse_fast, building_collapse_final, building_collapse_slow))
		for (var/obj/O in queue.Copy())
			if (!(O in queued_before))
				queue -= O
	return report

/// Runs the cave migration on a restored world, saves it unless dry, records a report and ends the world.
/proc/cave_migration_run(dry = FALSE)
	set waitfor = FALSE
	var/list/report = list("version" = 1, "ok" = FALSE, "dry" = dry)
	try
		while (!ticker || !map || persistence_startup_recovery_status == "pending" || (persistence_restart && persistence_restart.startup_hold))
			sleep(10)
		config.webhook_can_fire = FALSE
		world.visibility = 0
		report["map"] = map.ID
		if (persistence_startup_recovery_status)
			throw EXCEPTION("The save did not restore: [persistence_startup_recovery_status] ([map_storage.last_error])")
		report["restored"] = !!map_storage.round_restored
		storey_migration_holding = TRUE
		try
			report["result"] = cave_migration_migrate()
		catch (var/exception/inner)
			storey_migration_holding = FALSE
			throw inner
		storey_migration_holding = FALSE
		if (!dry)
			var/started = world.timeofday
			if (!ticker.savemap())
				throw EXCEPTION("The migrated world did not save: [map_storage.last_error]")
			report["save_seconds"] = round((world.timeofday - started) / 10, 0.1)
			report["generation"] = fexists("map_saves/save_complete.txt") ? trim(file2text("map_saves/save_complete.txt")) : null
		report["ok"] = TRUE
	catch (var/exception/e)
		report["error"] = "[e] at [e.file]:[e.line]"
	world.log << "Cave migration: [json_encode(report)]"
	if (fexists("cave_migration.json"))
		fdel("cave_migration.json")
	text2file(json_encode(report), "cave_migration.json")
	sleep(5)
	del(world)

// A ladder down a shaft cut through the storeys, from one storey to the one
// under it on the same tile: where a ladder or tunnel used to go down to the
// old cave levels.
/obj/structure/loft_stairs/upper_ladder/shaft
	name = "shaft ladder"
	desc = "A ladder fixed down a shaft cut through the rock, from one storey to the one below. Use the up and down buttons on it."
	icon_state = "ladderdown"
	not_disassemblable = TRUE
	no_floor_text = "It leads down into solid rock."

#undef CAVE_MIGRATION_REACH
