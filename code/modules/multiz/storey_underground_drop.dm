// One-off removal of a map's underground levels once its caves and sea are on
// storeys (slice 5c of the ocean and underground plan, docs/rock-storeys.md
// "Dropping the underground levels").
//
// The cave migration (storey_cave_migration.dm) moved everything on the cave
// levels onto rock storeys of the surface, and on Gaia the sea migration
// (storey_sea_migration.dm) closed the sea layer. What is left down there is
// rock and empty cave, which still costs memory and save time:
//
//   - nothing changes unless the migrations ran and left nothing but rock: no
//     person, body, animal, item, structure, machine or vehicle on any cave
//     level, no open cave cell that has no gallery on its storey, and on Gaia
//     a closed sea layer. Otherwise the report names what is left and where.
//     A roof, a decal, or a floor or wall laid on a cave cell that could not
//     move (the cave migration's stuck cells, under a wall or water on the
//     land above) goes with the level, counted in the report;
//   - every underground level added over the compiled map (the dug cave of a
//     single-level map, the deeper levels) is removed: the levels above it
//     move down over it (storey_level_drop_apply) and world.maxz drops;
//   - a cave compiled into the map (Gaia, Desert, Jungle, Barren, Moon: z 1
//     under a z 2 surface) cannot be cut from a running world, since BYOND
//     only takes levels away from the top and the saved surface must stay on
//     the level its map file puts it. It is turned back to unformed rock,
//     which costs no lighting and saves sparse, and nothing reaches it any
//     more: it leaves the ladder column (multiz_column) and is no longer an
//     underground level. Removing it from the map files comes with the
//     retirement of the underground code (phase 6);
//   - what remembered a removed or retired level by number or by tile points
//     at the surface, as in the upper level removal;
//   - a marker on the surface (/obj/caves_retired_marker, saved like any
//     object) records that the caves are gone, so the world stops making cave
//     levels: no dug cave at boot, no tunnel down to a new level
//     (dug_underground.dm). Rock storeys are the underground from then on.
//
// The host runs it on a copy of a stopped region (shard_group.py
// drop-underground-levels): the world restores the save with -params
// drop_underground_levels=1, removes the levels, saves, writes
// underground_level_drop.json and ends; the copy is validated before it
// replaces the region's save. drop_underground_levels=dry does it all in
// memory, reports and ends without saving.

// TRUE once the marker stands on the surface: the map's caves are gone for good.
var/global/underground_caves_retired = FALSE

// Saved on the surface's corner by the drop; its construction, at the drop or
// on every restore after it, tells the world its caves are gone.
/obj/caves_retired_marker
	name = "caves retired"
	desc = "The land's caves are rock storeys now."
	icon = null
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	invisibility = 101
	mouse_opacity = 0

/obj/caves_retired_marker/New()
	..()
	underground_caves_retired = TRUE
	underground_live_maxz = 0

/obj/caves_retired_marker/ex_act(severity)
	return

/// Returns "1" or "dry" when the world was started with the underground level drop option, or null.
/proc/underground_drop_requested()
	if (!islist(world.params))
		return null
	var/mode = world.params["drop_underground_levels"]
	return (mode == "1" || mode == "dry") ? mode : null

/// Startup hook that runs the underground level drop when it was requested.
/hook/startup/proc/underground_drop()
	var/mode = underground_drop_requested()
	if (mode)
		underground_drop_run(mode == "dry")
	return TRUE

/// Returns TRUE when level z is the map's compiled cave and the caves are retired: it stays allocated but nothing reaches it.
/proc/underground_retired_level(z)
	return underground_caves_retired && map && map.underground_compiled_z && z == map.underground_compiled_z

/// Returns TRUE when AM may go with its level: a roof, a decal, or a floor or wall left on a cave cell that could not move.
/proc/underground_drop_discardable(atom/movable/AM)
	return istype(AM, /obj/roof) || istype(AM, /obj/effect) || istype(AM, /obj/covers)

/// Returns what keeps the cave levels from going, and the discardable things on them: list("things" = list(type = n), "where" = list, "unmigrated_cells" = n, "unmigrated_at" = list, "discard" = list of atoms).
/proc/underground_drop_leftovers(list/caves, surface)
	var/list/things = list()
	var/list/where = list()
	var/list/unmoved = list()
	var/list/discard = list()
	var/unmigrated = 0
	for (var/depth = 1 to caves.len)
		var/z = caves[depth]
		var/storey = cave_migration_storey(depth)
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			if (!T.contents.len && istype(T, /turf/sky/building))
				continue
			for (var/atom/movable/AM in T)
				if (storey_migration_ignored(AM))
					continue
				if (underground_drop_discardable(AM))
					discard += AM
					continue
				things["[AM.type]"] = (things["[AM.type]"] || 0) + 1
				if (where.len < 20)
					where += "[T.x],[T.y],[T.z] [AM.type]"
			if (storey && cave_migration_open(T))
				var/turf/G = locate(T.x, T.y, surface)
				if (!loft_at(G, storey) && !cave_migration_refusal(G, storey))
					unmigrated++
					if (unmoved.len < 20)
						unmoved += "[T.x],[T.y],[T.z]"
			TICK_CHECK
	var/list/left = list("discard" = discard)
	if (things.len)
		left["things"] = things
		left["where"] = where
	if (unmigrated)
		left["unmigrated_cells"] = unmigrated
		left["unmigrated_at"] = unmoved
	return left

/// Turns every formed cell of the compiled cave z back to unformed rock, keeping the bedrock (and its corner markers). Returns how many cells changed.
/proc/underground_drop_unform(z)
	. = 0
	var/was_forming = dug_underground_forming
	dug_underground_forming = TRUE
	try
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			if (istype(T, /turf/sky/building) || istype(T, /turf/wall/rockwall/bedrock))
				continue
			T.ChangeTurf(/turf/sky/building/unformed)
			.++
			TICK_CHECK
	catch (var/exception/e)
		dug_underground_forming = was_forming
		throw e
	dug_underground_forming = was_forming

/// Removes the migrated underground levels and retires the compiled cave. Returns the report.
/proc/underground_drop_levels()
	var/list/report = list("levels_moved" = list())
	var/list/caves = underground_levels().Copy()
	var/surface = underground_surface_z()
	report["caves"] = caves.Copy()
	report["surface_z"] = surface
	report["maxz_before"] = world.maxz
	if (underground_caves_retired)
		report["already_retired"] = TRUE
		report["maxz_after"] = world.maxz
		return report
	storey_level_drop_check_idle()
	// Gaia's sea layer lies on its compiled cave: the sea migration closes it first.
	if (sea_layer_z())
		throw EXCEPTION("The sea layer on level [sea_layer_z()] is still open; run the sea migration (migrate_sea) first")
	var/list/left = underground_drop_leftovers(caves, surface)
	var/list/discard = left["discard"]
	left -= "discard"
	var/list/discarded = list()
	for (var/atom/movable/AM in discard)
		var/kind = istype(AM, /obj/covers) ? "floors_and_walls" : (istype(AM, /obj/roof) ? "roofs" : "decals")
		discarded[kind] = (discarded[kind] || 0) + 1
	report["discarded"] = discarded
	if (left.len)
		report["left_on_caves"] = left
		throw EXCEPTION("The cave levels still hold what the cave migration (migrate_caves) moves: [json_encode(left)]")
	for (var/atom/movable/AM in discard)
		qdel(AM)
	var/list/levels = list()
	var/list/also_gone = list()
	var/compiled = map ? map.underground_compiled_z : 0
	for (var/z in caves)
		if (z == compiled)
			also_gone["[z]"] = TRUE
		else
			levels["[z]"] = TRUE
	report["removed_levels"] = levels.Copy()
	if (compiled && also_gone["[compiled]"])
		report["compiled_cells_unformed"] = underground_drop_unform(compiled)
		report["compiled_level_retired"] = compiled
	// With no added level this only points what remembered the compiled cave at the surface.
	storey_level_drop_apply(levels, surface, report, also_gone)
	// The marker records that the caves are gone; the levels cache forgets them.
	var/turf/corner = locate(1, 1, surface)
	if (!corner)
		throw EXCEPTION("No surface corner for the marker")
	new /obj/caves_retired_marker(corner)
	underground_levels_refresh()
	report["caves_after"] = underground_levels().Copy()
	report["column_after"] = multiz_column().Copy()
	report["surface_after"] = underground_surface_z()
	report["storey_diving_on"] = sea_storey_diving_on()
	return report

/// Runs the underground level drop on a restored world, saves it unless dry, records a report and ends the world.
/proc/underground_drop_run(dry = FALSE)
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
			report["result"] = underground_drop_levels()
		catch (var/exception/inner)
			storey_migration_holding = FALSE
			throw inner
		storey_migration_holding = FALSE
		if (!dry)
			var/started = world.timeofday
			if (!ticker.savemap())
				throw EXCEPTION("The world did not save: [map_storage.last_error]")
			report["save_seconds"] = round((world.timeofday - started) / 10, 0.1)
			report["generation"] = fexists("map_saves/save_complete.txt") ? trim(file2text("map_saves/save_complete.txt")) : null
			report["stale_files_removed"] = storey_level_drop_stale_files()
		report["ok"] = TRUE
	catch (var/exception/e)
		report["error"] = "[e] at [e.file]:[e.line]"
	world.log << "Underground level drop: [json_encode(report)]"
	if (fexists("underground_level_drop.json"))
		fdel("underground_level_drop.json")
	text2file(json_encode(report), "underground_level_drop.json")
	sleep(5)
	del(world)
