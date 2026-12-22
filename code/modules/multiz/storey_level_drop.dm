// One-off removal of a map's upper building levels once storeys replace them
// (docs/storey-migration.md, "Removing the upper levels").
//
// After the storey migration (storey_upper_migration.dm) the open-air levels
// over the surface hold nothing: houses stand in storeys of the surface and
// aircraft fly in its sky storey. The levels still cost memory and save time,
// and BYOND can only take levels away from the top, so the deeper cave levels
// dug after them (Gaia's z 5 to 7) come down first:
//
//   - the storey migration runs first, so whatever still stands up there comes
//     down onto storeys of the surface;
//   - the upper levels must then be empty: nothing but open air, with no
//     vehicle or anything else left on them. Otherwise nothing changes and the
//     report names what is left;
//   - every level above them moves down by the number of upper levels under
//     it, cell by cell: the turf with its saved fields and its zone, then
//     everything on it. Unformed rock stays unformed;
//   - what remembers a level by number or by tile follows it: a saved
//     "..._z" field on an object, a tile kept in a field, a death record and
//     the record of where players have been. A level that is removed points at
//     the surface;
//   - world.maxz drops to the new top, the world saves and ends.
//
// The host runs it on a copy of a stopped region (shard_group.py
// drop-upper-levels): the world restores the save with -params
// drop_upper_levels=1, migrates, saves, writes storey_level_drop.json and
// ends; the copy is validated before it replaces the region's save. With
// drop_upper_levels=dry it does everything in memory, reports and ends
// without saving.

/// Returns "1" or "dry" when the world was started with the level removal option, or null.
/proc/storey_level_drop_requested()
	if (!islist(world.params))
		return null
	var/mode = world.params["drop_upper_levels"]
	return (mode == "1" || mode == "dry") ? mode : null

/// Startup hook that runs the level removal when it was requested.
/hook/startup/proc/storey_level_drop()
	var/mode = storey_level_drop_requested()
	if (mode)
		storey_level_drop_run(mode == "dry")
	return TRUE

/// Returns where each level goes: list("old z" = new z), 0 for a removed level.
/proc/storey_level_drop_plan(list/levels)
	var/list/plan = list()
	var/removed = 0
	for (var/z = 1 to world.maxz)
		if (levels["[z]"])
			removed++
			plan["[z]"] = 0
		else
			plan["[z]"] = z - removed
	return plan

/// Returns the level z lands on: its new number, or the surface for a removed level.
/proc/storey_level_drop_target(list/plan, z, surface)
	var/dest = plan["[z]"]
	if (isnull(dest))
		return z
	return dest || surface

/// Returns what is left on the upper levels besides open air (or a floor that broke away): list("turfs" = list(type = n), "things" = list(type = n)).
/proc/storey_level_drop_leftovers(list/levels)
	var/list/turfs = list()
	var/list/things = list()
	var/list/where = list()
	for (var/key in levels)
		var/z = text2num(key)
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			if (!building_open_turf(T))
				turfs["[T.type]"] = (turfs["[T.type]"] || 0) + 1
			for (var/atom/movable/AM in T) // any storey: the tile is on an old upper level
				if (!storey_migration_ignored(AM))
					things["[AM.type]"] = (things["[AM.type]"] || 0) + 1
					if (where.len < 20)
						where += "[T.x],[T.y],[T.z] [AM.type]"
			TICK_CHECK
	var/list/left = list()
	if (turfs.len)
		left["turfs"] = turfs
	if (things.len)
		left["things"] = things
		left["where"] = where
	return left

// Turf fields never copied: where it is and what it holds.
#define LEVEL_DROP_TURF_SKIP list("x", "y", "z", "loc", "contents", "type", "parent_type", "vars", "verbs", "overlays", "underlays", "vis_contents", "vis_locs", "locs")

/// Returns value with any tile on a moved level replaced by the same tile where its level went.
/proc/storey_level_drop_tile(value, list/plan, surface)
	if (!isturf(value))
		return value
	var/turf/T = value
	var/dest = storey_level_drop_target(plan, T.z, surface)
	return dest == T.z ? T : locate(T.x, T.y, dest)

/// Moves level from onto level dest, cell by cell: turfs and zones first, then what stands on them. Saved tiles follow refs (the plan where every level going away reads 0).
/proc/storey_level_drop_move_level(from, dest, list/refs, surface, list/report)
	var/list/zones = list()
	var/turfs = 0
	for (var/y = 1 to world.maxy)
		for (var/x = 1 to world.maxx)
			var/turf/S = locate(x, y, from)
			var/turf/D = locate(x, y, dest)
			if (D.type != S.type)
				D = D.ChangeTurf(S.type)
				turfs++
			for (var/key in S.get_saved_vars())
				if ((key in LEVEL_DROP_TURF_SKIP) || !(key in S.vars))
					continue
				var/value = S.vars[key]
				if (islist(value))
					var/list/L = value
					value = L.Copy()
				else
					value = storey_level_drop_tile(value, refs, surface)
				if (D.vars[key] != value)
					D.vars[key] = value
			var/area/A = S.loc
			var/list/cells = zones[A]
			if (!cells)
				cells = list()
				zones[A] = cells
			cells += D
		TICK_CHECK
	for (var/area/A in zones)
		A.contents.Add(zones[A])
	var/things = 0
	for (var/turf/S in block(locate(1, 1, from), locate(world.maxx, world.maxy, from)))
		if (!S.contents.len)
			continue
		var/turf/D = locate(S.x, S.y, dest)
		for (var/atom/movable/AM in S) // any storey: moves the whole tile to its new level
			if (istype(AM, /atom/movable/lighting_overlay) || istype(AM, /atom/movable/lighting_fullbright))
				continue
			AM.forceMove(D)
			things++
		TICK_CHECK
	var/list/moves = report["levels_moved"]
	moves += list(list("from" = from, "to" = dest, "turfs_changed" = turfs, "things" = things))

/// Returns TRUE when field name holds a level number ("home_z", "z_level"...).
/proc/storey_level_drop_level_field(name)
	if (findtext(name, "pixel") || findtext(name, "offset") || findtext(name, "light"))
		return FALSE
	return copytext(name, -2) == "_z" || copytext(name, 1, 3) == "z_"

/// Points every saved field on movable things at the levels' new numbers: tiles, and level numbers in "..._z" fields.
/proc/storey_level_drop_fields(list/plan, surface, list/report)
	var/list/changed = list()
	var/here = shard_group ? shard_group.region : null
	for (var/atom/movable/AM in world)
		if (istype(AM, /obj/map_metadata) || istype(AM, /atom/movable/lighting_overlay) || istype(AM, /atom/movable/lighting_fullbright) || istype(AM, /obj/screen))
			continue
		// A mark on another land's map counts that land's levels.
		if (("land" in AM.vars) && istext(AM.vars["land"]) && length(AM.vars["land"]) && AM.vars["land"] != here)
			continue
		for (var/key in AM.vars)
			if (key == "loc" || key == "locs" || key == "vars" || key == "contents")
				continue
			var/value = AM.vars[key]
			if (isturf(value))
				var/turf/moved = storey_level_drop_tile(value, plan, surface)
				if (moved != value)
					AM.vars[key] = moved
					changed["[AM.type].[key]"] = (changed["[AM.type].[key]"] || 0) + 1
			else if (islist(value))
				var/list/L = value
				if (L.len > 256)
					continue
				for (var/i = 1 to L.len)
					var/turf/T = L[i]
					if (!isturf(T))
						continue
					var/turf/moved = storey_level_drop_tile(T, plan, surface)
					if (moved != T)
						var/item_value = L[T]
						L[i] = moved
						if (!isnull(item_value))
							L[moved] = item_value
						changed["[AM.type].[key]\[]"] = (changed["[AM.type].[key]\[]"] || 0) + 1
			else if (isnum(value) && value == round(value) && value >= 1 && storey_level_drop_level_field(key))
				var/dest = storey_level_drop_target(plan, value, surface)
				if (dest != value)
					AM.vars[key] = dest
					changed["[AM.type].[key]"] = (changed["[AM.type].[key]"] || 0) + 1
		TICK_CHECK
	report["fields"] = changed

/// Points the world's own records at the levels' new numbers: deaths, where players have been, elevation regions.
/proc/storey_level_drop_records(list/plan, surface, new_maxz, list/report)
	var/deaths = 0
	for (var/account in death_legacies)
		var/list/record = death_legacies[account]
		if (islist(record) && isnum(record["z"]))
			var/dest = storey_level_drop_target(plan, record["z"], surface)
			if (dest != record["z"])
				record["z"] = dest
				deaths++
	report["death_records"] = deaths
	var/list/visited = list()
	for (var/z = 1 to min(world.maxz, persistence_visited_levels.len))
		var/dest = plan["[z]"]
		if (dest && dest <= new_maxz)
			while (visited.len < dest)
				visited += null
			visited[dest] = persistence_visited_levels[z]
	// A level that stays but nobody reaches any more starts unvisited.
	var/cells = visited_chunk_columns() * visited_chunk_rows()
	for (var/i = 1 to visited.len)
		if (!islist(visited[i]))
			var/list/empty = list()
			empty.len = cells
			visited[i] = empty
	persistence_visited_levels = visited
	var/elevation = 0
	if (map && map.elevation_profile_cache)
		var/datum/elevation_profile/profile = map.elevation_profile_cache
		for (var/list/row in profile.regions.Copy())
			var/dest = plan["[row["z"]]"]
			if (isnull(dest) || dest == row["z"])
				continue
			elevation++
			if (dest)
				row["z"] = dest
			else
				profile.regions -= list(row)
	report["elevation_regions"] = elevation

/// Removes the empty upper building levels, moving the levels above them down. Returns the report.
/proc/storey_level_drop_levels()
	var/list/report = list("levels_moved" = list())
	var/list/levels = storey_migration_levels()
	var/surface = building_base_maxz()
	report["upper_levels"] = levels.Copy()
	report["maxz_before"] = world.maxz
	if (!levels.len)
		report["maxz_after"] = world.maxz
		return report
	storey_level_drop_check_idle()
	var/list/left = storey_level_drop_leftovers(levels)
	if (left.len)
		report["left_on_upper_levels"] = left
		throw EXCEPTION("The upper levels are not empty: [json_encode(left)]")
	storey_level_drop_apply(levels, surface, report)
	report["underground"] = underground_levels().Copy()
	report["upper_after"] = storey_migration_levels().Copy()
	return report

/// Throws unless no level is being added and no practice level is open: the levels can't move under them.
/proc/storey_level_drop_check_idle()
	if (practice_room_z)
		throw EXCEPTION("A practice level is open (z [practice_room_z]); close it first")
	if (building_allocating_z || world_z_budget.active)
		throw EXCEPTION("A level is being added; try again")

// The upper level removal: levels is list("z" = TRUE) of the levels that go;
// also_gone names levels that stay allocated but nobody reaches any more, so
// what remembered them points at the surface as for a removed level.
/// Removes levels from the world: moves every level above them down, points what remembered them at surface and lowers world.maxz.
/proc/storey_level_drop_apply(list/levels, surface, list/report, list/also_gone = null)
	if (!report["levels_moved"])
		report["levels_moved"] = list()
	var/list/plan = storey_level_drop_plan(levels)
	report["plan"] = plan.Copy()
	var/list/refs = plan.Copy()
	for (var/key in also_gone)
		refs[key] = 0
	var/new_maxz = world.maxz - levels.len
	// No cave forms around cells while they are copied (dug_underground.dm).
	var/was_forming = dug_underground_forming
	dug_underground_forming = TRUE
	try
		for (var/z = 1 to world.maxz)
			var/dest = plan["[z]"]
			if (dest && dest != z)
				storey_level_drop_move_level(z, dest, refs, surface, report)
		storey_level_drop_fields(refs, surface, report)
		storey_level_drop_records(refs, surface, new_maxz, report)
	catch (var/exception/e)
		dug_underground_forming = was_forming
		throw e
	dug_underground_forming = was_forming
	if (map)
		for (var/z in map.zlevels_without_lighting.Copy())
			var/dest = plan["[z]"]
			if (dest != z)
				map.zlevels_without_lighting -= z
				if (dest)
					map.zlevels_without_lighting |= dest
	storey_level_drop_clear_levels(new_maxz)
	world.maxz = new_maxz
	underground_levels_refresh()
	report["maxz_after"] = world.maxz
	return new_maxz

/// Before world.maxz drops: qdels the lighting on the levels above new_maxz. Lowering maxz with it still there
/// hard-deletes the overlays one by one, which did not finish in 15 minutes on Gaia's surface; this takes about two.
/proc/storey_level_drop_clear_levels(new_maxz)
	for (var/z = new_maxz + 1 to world.maxz)
		for (var/y = 1 to world.maxy)
			for (var/x = 1 to world.maxx)
				var/turf/T = locate(x, y, z)
				for (var/atom/movable/AM in T) // any storey: clears the whole tile
					if (istype(AM, /atom/movable/lighting_overlay) || istype(AM, /atom/movable/lighting_fullbright))
						qdel(AM)
			TICK_CHECK

/// Deletes the save files of the levels above the new top, which the save no longer writes. Returns their names.
/proc/storey_level_drop_stale_files()
	var/list/removed = list()
	for (var/name in flist("map_saves/"))
		var/dot = findtext(name, ".")
		var/z = dot > 1 ? text2num(copytext(name, 1, dot)) : null
		if (isnum(z) && "[z]" == copytext(name, 1, dot) && z > world.maxz && fdel("map_saves/[name]"))
			removed += name
	return removed

/// Runs the storey migration and the level removal on a restored world, saves it unless dry, records a report and ends the world.
/proc/storey_level_drop_run(dry = FALSE)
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
		if (!storeys_replace_levels())
			throw EXCEPTION("This map still builds upper levels (storeys_replace_levels is off)")
		report["restored"] = !!map_storage.round_restored
		storey_migration_holding = TRUE
		try
			report["storeys"] = storey_migration_migrate()
			report["result"] = storey_level_drop_levels()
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
	world.log << "Level removal: [json_encode(report)]"
	if (fexists("storey_level_drop.json"))
		fdel("storey_level_drop.json")
	text2file(json_encode(report), "storey_level_drop.json")
	sleep(5)
	del(world)

#undef LEVEL_DROP_TURF_SKIP
