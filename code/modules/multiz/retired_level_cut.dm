// One-off move of a land's save onto a map file that no longer has its retired
// cave level (docs/retired-level-cut.md).
//
// Gaia was compiled with two levels: z 1, the old sea and cave level, and z 2,
// the surface. Phase 6 of the underground storeys plan retired z 1 (it is
// unformed rock nothing reaches), and the map file now holds the surface alone,
// as z 1. A save made before that still has two levels with the surface on z 2,
// so the world will not boot it as it is: a save made since says levels_cut
// in its round record (retired_level_cut_dimension_check).
//
// The host runs the cut on a copy of the stopped region (shard_group.py
// cut-retired-level): the world restores the old save with -params
// cut_retired_level=1, the restore adding the saved level over the compiled
// one; then:
//
//   - nothing changes unless the saved z 1 holds only rock: no person, item,
//     structure or vehicle down there. Otherwise the report names what is left;
//   - the surface moves down onto z 1, cell by cell, with everything on it, and
//     the old z 1 goes (storey_level_drop_apply, as in the upper level removal);
//     what remembers a level by number or by tile follows it;
//   - so do the records that keep a spot as text or as numbers the level
//     removal does not know (retired_level_cut_records): spawn points, land
//     plots, sieges, fishing grounds, ships, altar and grave spots, ties to
//     places, named exits, remembered places and the last spot of a body;
//   - the world saves one level, writes retired_level_cut.json and ends. The
//     copy is validated before it replaces the region's save.
//
// cut_retired_level=dry does it all in memory, reports and ends without saving.
// Records kept outside the land's save (other lands' copies of a character,
// the group's faith and pantheon files) are read through land_level_after_cut.

// How many retired levels were cut from the bottom of this map's file: a save
// with that many more levels than the map is from before the cut.
/obj/map_metadata/var/cut_retired_levels = 0

/// Returns "1" or "dry" when the world was started with the retired level cut option, or null.
/proc/retired_level_cut_requested()
	if (!islist(world.params))
		return null
	var/mode = world.params["cut_retired_level"]
	return (mode == "1" || mode == "dry") ? mode : null

/// Startup hook that runs the retired level cut when it was requested.
/hook/startup/proc/retired_level_cut()
	var/mode = retired_level_cut_requested()
	if (mode)
		retired_level_cut_run(mode == "dry")
	return TRUE

/// TRUE when the save being restored is from before this map's retired levels were cut (retired_level_cut_dimension_check).
var/global/retired_level_cut_pending = FALSE

/// Checks a saved round record (saved_dimension_target): a save on a map whose file lost its retired levels that does not say levels_cut is from before the cut, and boots only for the cut itself.
/proc/retired_level_cut_dimension_check(list/R)
	retired_level_cut_pending = FALSE
	if (!map || !map.cut_retired_levels || !islist(R) || R["levels_cut"] == map.cut_retired_levels)
		return
	if (!retired_level_cut_requested())
		throw EXCEPTION("This save is from before the map file lost its [map.cut_retired_levels] retired level(s); run cut-retired-level on it first (docs/retired-level-cut.md)")
	if (!isnum(R["maxz"]) || R["maxz"] < world.maxz + map.cut_retired_levels)
		throw EXCEPTION("This save has [R["maxz"]] level(s), fewer than the map's [world.maxz] and the [map.cut_retired_levels] retired one(s)")
	retired_level_cut_pending = TRUE

/// Returns the level a spot in land had before the cut is on now: one level down per retired level cut, in this land only.
/proc/land_level_after_cut(land, z)
	if (!isnum(z) || !map || !map.cut_retired_levels || !retired_level_cut_here(land))
		return z
	return z > map.cut_retired_levels ? z - map.cut_retired_levels : z

/// Returns list(prefix, land, x, y, z) for an "x,y,z" spot, optionally led by "kind:" and "land:", or null. land is null for a spot with no land, or with a one-letter kind tag (t, m, f, b) only.
/proc/retired_level_cut_parse(text)
	if (!istext(text) || length(text) > 128)
		return null
	var/colon = findlasttext(text, ":")
	var/prefix = colon ? copytext(text, 1, colon + 1) : ""
	var/land = null
	if (colon)
		var/list/pre = splittext(copytext(text, 1, colon), ":")
		land = pre.len ? pre[pre.len] : null
		if (length(land) <= 1)
			land = null
	var/list/parts = splittext(copytext(text, colon + 1), ",")
	if (parts.len != 3)
		return null
	var/z = text2num(parts[3])
	if (!isnum(z) || "[z]" != parts[3] || z < 1)
		return null
	return list(prefix, land, parts[1], parts[2], z)

/// Returns a spot of this land from before the cut with its level now (land_level_after_cut). Spots in other lands are left as they are.
/proc/land_spot_after_cut(text)
	var/list/spot = retired_level_cut_parse(text)
	if (!spot || !retired_level_cut_here(spot[2]))
		return text
	var/dest = land_level_after_cut(spot[2], spot[5])
	return dest == spot[5] ? text : "[spot[1]][spot[3]],[spot[4]],[dest]"

/// Returns TRUE when land names the land this world is.
/proc/retired_level_cut_here(land)
	if (isnull(land) || land == "here" || land == "")
		return TRUE
	if (!istext(land))
		return FALSE
	if (shard_group && istext(shard_group.region) && land == shard_group.region)
		return TRUE
	return map && land == map.world_region

/// Returns an "x,y,z" spot (optionally led by "kind:" and "land:") in this land with its level moved by plan. Spots in other lands are left as they are.
/proc/retired_level_cut_spot(text, list/plan, surface)
	var/list/spot = retired_level_cut_parse(text)
	if (!spot || !retired_level_cut_here(spot[2]))
		return text
	var/dest = storey_level_drop_target(plan, spot[5], surface)
	return dest == spot[5] ? text : "[spot[1]][spot[3]],[spot[4]],[dest]"

/// Returns list L with every spot key moved by plan (keys keep their values).
/proc/retired_level_cut_spot_keys(list/L, list/plan, surface)
	if (!islist(L))
		return L
	var/list/moved = list()
	for (var/key in L)
		var/new_key = retired_level_cut_spot(key, plan, surface)
		moved[new_key] = L[key]
	return moved

/// Moves the turfs of spawn list L by plan, in place.
/proc/retired_level_cut_turfs(list/L, list/plan, surface)
	if (!islist(L))
		return 0
	. = 0
	for (var/i = 1 to L.len)
		var/turf/T = L[i]
		if (!isturf(T))
			continue
		var/turf/moved = storey_level_drop_tile(T, plan, surface)
		if (moved != T)
			L[i] = moved
			.++

/// Returns what is on level z besides unformed rock, the map's corner walls and the map object: list("turfs" = list(type = n), "things" = list(type = n), "where" = list).
/proc/retired_level_cut_leftovers(z)
	var/list/turfs = list()
	var/list/things = list()
	var/list/where = list()
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		if (!istype(T, /turf/sky/building) && !istype(T, /turf/wall/indestructable) && !istype(T, /turf/wall/rockwall))
			turfs["[T.type]"] = (turfs["[T.type]"] || 0) + 1
			if (where.len < 20)
				where += "[T.x],[T.y],[T.z] [T.type]"
		for (var/atom/movable/AM in T) // any storey: the tile is on an old level
			if (storey_migration_ignored(AM) || istype(AM, /obj/caves_retired_marker) || underground_drop_discardable(AM))
				continue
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

/// Returns TRUE when AM may go with the retired level: a roof, a decal or a cover left on rock.
/proc/underground_drop_discardable(atom/movable/AM)
	return istype(AM, /obj/roof) || istype(AM, /obj/effect) || istype(AM, /obj/covers)

/// Moves the records the level removal does not know: spawn points, map records, ships, spots kept as text and the last spot of bodies. Fills the records entry of report.
/proc/retired_level_cut_records(list/plan, surface, list/report)
	var/list/counts = list()
	// Spawn points (captured by the zone topology on every save).
	var/spawns = 0
	if (islist(latejoin_turfs))
		for (var/key in latejoin_turfs)
			spawns += retired_level_cut_turfs(latejoin_turfs[key], plan, surface)
	spawns += retired_level_cut_turfs(newplayer_start, plan, surface)
	spawns += retired_level_cut_turfs(latejoin, plan, surface)
	spawns += retired_level_cut_turfs(paradrop_landmarks, plan, surface)
	spawns += retired_level_cut_turfs(supplydrop_turfs, plan, surface)
	counts["spawn_points"] = spawns
	if (map)
		var/list/S = map.recruitment_state()
		// Land plots: faction -> id -> list(name, x1, y1, x2, y2, z, ...).
		var/plots = 0
		if (islist(S["plots"]))
			for (var/faction in S["plots"])
				var/list/rows = S["plots"][faction]
				if (!islist(rows))
					continue
				for (var/id in rows)
					var/list/row = rows[id]
					if (!islist(row) || row.len < 6 || !isnum(row[6]))
						continue
					var/dest = storey_level_drop_target(plan, row[6], surface)
					if (dest != row[6])
						row[6] = dest
						plots++
		counts["land_plots"] = plots
		// Province sieges: the war banner's spot.
		var/sieges = 0
		if (islist(S["province_sieges"]))
			for (var/key in S["province_sieges"])
				var/list/row = S["province_sieges"][key]
				var/list/siege = islist(row) ? row["siege"] : null
				if (!islist(siege) || !isnum(siege["z"]))
					continue
				var/dest = storey_level_drop_target(plan, siege["z"], surface)
				if (dest != siege["z"])
					siege["z"] = dest
					sieges++
		counts["sieges"] = sieges
		// Fishing grounds: kind, cell x, cell y, z, capacity, stock.
		var/grounds = 0
		var/list/state = map.fishing_grounds_state
		if (islist(state) && !(state.len % 6))
			for (var/i = 1, i + 5 <= state.len, i += 6)
				if (!isnum(state[i + 3]))
					continue
				var/dest = storey_level_drop_target(plan, state[i + 3], surface)
				if (dest != state[i + 3])
					state[i + 3] = dest
					grounds++
			fishing_grounds_published = null // the next look rebuilds the grounds from the moved state
		counts["fishing_grounds"] = grounds
	// Ships: the deck levels of placed vessels, and the saved state of helms.
	var/ships = 0
	for (var/datum/vessel/V)
		if (isnum(V.base_z) && V.base_z >= 1)
			var/dest = storey_level_drop_target(plan, V.base_z, surface)
			if (dest != V.base_z)
				V.base_z = dest
				ships++
		for (var/datum/vessel_level/L in V.levels)
			if (isnum(L.z) && L.z >= 1)
				L.z = storey_level_drop_target(plan, L.z, surface)
	// Objects, in one walk of the world: helms' saved ships, spots kept as
	// text and the named exits of described rooms.
	var/spots = 0
	var/bodies = 0
	var/exits = 0
	for (var/obj/O in world)
		var/obj/structure/vessel_helm/helm = O
		if (istype(helm) && !helm.vessel && istext(helm.vessel_state) && length(helm.vessel_state))
			var/list/vessel_state = json_decode(helm.vessel_state)
			if (islist(vessel_state) && isnum(vessel_state["base_z"]))
				var/dest = storey_level_drop_target(plan, vessel_state["base_z"], surface)
				if (dest != vessel_state["base_z"])
					vessel_state["base_z"] = dest
					helm.vessel_state = json_encode(vessel_state)
					ships++
		var/obj/structure/room_description/D = O
		if (istype(D) && islist(D.exit_names) && D.exit_names.len)
			D.exit_names = retired_level_cut_spot_keys(D.exit_names, plan, surface)
			exits++
		if (istext(O.arcane_altar_spot))
			var/moved = retired_level_cut_spot(O.arcane_altar_spot, plan, surface)
			if (moved != O.arcane_altar_spot)
				O.arcane_altar_spot = moved
				spots++
		if (islist(O.magic_repo_targets))
			var/list/targets = retired_level_cut_spot_keys(O.magic_repo_targets, plan, surface)
			var/list/lands = retired_level_cut_spot_keys(O.magic_repo_target_lands, plan, surface)
			if (json_encode(targets) != json_encode(O.magic_repo_targets))
				O.magic_repo_targets = targets
				if (islist(lands))
					O.magic_repo_target_lands = lands
				spots++
		if (istext(O.magic_repo_home) && retired_level_cut_here(O.magic_repo_home_land))
			var/moved = retired_level_cut_spot(O.magic_repo_home, plan, surface)
			if (moved != O.magic_repo_home)
				O.magic_repo_home = moved
				spots++
		TICK_CHECK
	counts["ships"] = ships
	counts["rooms_with_named_exits"] = exits
	for (var/mob/living/human/H in human_mob_list) // the dead too: they leave it on Destroy
		if (isnum(H.lastz) && H.lastz >= 1)
			var/dest = storey_level_drop_target(plan, H.lastz, surface)
			if (dest != H.lastz)
				H.lastz = dest
				bodies++
		for (var/list/F in H.field_finds)
			if (retired_level_cut_here(F["r"]) && isnum(F["z"]))
				var/dest = storey_level_drop_target(plan, F["z"], surface)
				if (dest != F["z"])
					F["z"] = dest
					spots++
		for (var/list/P in H.remembered_places)
			if (retired_level_cut_here(P["r"]) && isnum(P["z"]))
				var/dest = storey_level_drop_target(plan, P["z"], surface)
				if (dest != P["z"])
					P["z"] = dest
					spots++
		if (islist(H.arcane_altar_spots))
			for (var/i = 1 to H.arcane_altar_spots.len)
				var/moved = retired_level_cut_spot(H.arcane_altar_spots[i], plan, surface)
				if (moved != H.arcane_altar_spots[i])
					H.arcane_altar_spots[i] = moved
					spots++
		if (islist(H.faith_points) && islist(H.faith_points["tiles"]))
			H.faith_points["tiles"] = retired_level_cut_spot_keys(H.faith_points["tiles"], plan, surface)
		if (islist(H.offering_memorial) && istext(H.offering_memorial["grave"]))
			H.offering_memorial["grave"] = retired_level_cut_spot(H.offering_memorial["grave"], plan, surface)
		H.levels_cut_mark()
		TICK_CHECK
	counts["bodies_last_spot"] = bodies
	// Graves of the dead (the level removal moves each record's own z).
	var/graves = 0
	for (var/account in death_legacies)
		var/list/record = death_legacies[account]
		var/list/R = islist(record) ? record["rites"] : null
		if (islist(R) && istext(R["grave"]))
			var/moved = retired_level_cut_spot(R["grave"], plan, surface)
			if (moved != R["grave"])
				R["grave"] = moved
				graves++
	counts["graves"] = graves
	counts["spots"] = spots
	report["records"] = counts

/// Cuts the retired level under the surface from a restored world: checks it holds only rock, moves the surface down onto it and moves what remembers either. Returns the report.
/proc/retired_level_cut_levels()
	var/list/report = list("levels_moved" = list())
	var/cut = map ? map.cut_retired_levels : 0
	report["cut_retired_levels"] = cut
	report["maxz_before"] = world.maxz
	if (cut != 1)
		throw EXCEPTION("This map has no retired level cut from its file (cut_retired_levels = [cut])")
	if (!retired_level_cut_pending)
		throw EXCEPTION("This save was already cut (its round record says levels_cut)")
	if (world.maxz < building_base_maxz() + cut)
		throw EXCEPTION("The restored world has [world.maxz] levels, fewer than the map's [building_base_maxz()] and the [cut] retired one(s)")
	if (underground_levels().len)
		throw EXCEPTION("The world still has underground levels ([json_encode(underground_levels())])")
	storey_level_drop_check_idle()
	var/list/left = retired_level_cut_leftovers(1)
	if (left.len)
		report["left_on_retired_level"] = left
		throw EXCEPTION("The retired level is not empty: [json_encode(left)]")
	var/list/levels = list("1" = TRUE)
	var/list/plan = storey_level_drop_plan(levels)
	var/surface = 1
	// Records first: their spots are worked out from the plan, not from where
	// things stand, so the order does not matter, and they are done before the
	// old surface's turfs go.
	retired_level_cut_records(plan, surface, report)
	storey_level_drop_apply(levels, surface, report)
	retired_level_cut_zone_ids(cut, report)
	report["underground"] = underground_levels().Copy()
	report["surface_things"] = 0
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		for (var/atom/movable/AM in T) // any storey: everything on the surface is counted
			if (!storey_migration_ignored(AM))
				report["surface_things"]++
		TICK_CHECK
	return report

/// Gives the zones made from the map file the names the cut file gives them.
/// Such a zone is saved as "map:", its type and its first cell counted from the
/// bottom level of the file it came from. With the bottom level cut, that cell
/// counts one level of cells less, so without this every boot after the cut
/// would retire each area of the map file and use the saved copy instead.
/// A zone that started on the cut level keeps its name. Returns how many changed.
/proc/retired_level_cut_zone_ids(levels_cut, list/report)
	var/shift = world.maxx * world.maxy * levels_cut
	var/list/taken = list()
	var/list/moves = list()
	for (var/area/A in area_list)
		var/id = A.persistence_zone_id
		if (!istext(id))
			continue
		taken[id] = A
		if (findtext(id, "map:") != 1)
			continue
		var/sep = findlasttext(id, ":")
		var/anchor = text2num(copytext(id, sep + 1))
		if (!isnum(anchor) || anchor <= shift)
			continue
		moves[A] = "[copytext(id, 1, sep + 1)][anchor - shift]"
	for (var/area/A in moves)
		var/new_id = moves[A]
		if (taken[new_id] && !moves[taken[new_id]])
			throw EXCEPTION("Zone [A.persistence_zone_id] would take the name [new_id], which another zone keeps")
	for (var/area/A in moves)
		A.persistence_zone_id = moves[A]
	report["zone_ids_moved"] = moves.len
	return moves.len

/// Runs the retired level cut on a restored world, saves it unless dry, records a report and ends the world.
/proc/retired_level_cut_run(dry = FALSE)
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
		if (!map_storage.round_restored)
			throw EXCEPTION("No save was restored")
		storey_migration_holding = TRUE
		try
			report["result"] = retired_level_cut_levels()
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
	world.log << "Retired level cut: [json_encode(report)]"
	if (fexists("retired_level_cut.json"))
		fdel("retired_level_cut.json")
	text2file(json_encode(report), "retired_level_cut.json")
	sleep(5)
	del(world)

// ---- After the cut: records kept outside the land's save ----------------------
//
// A character away in another land when the cut ran still carries spots of
// this land from before it: finds, remembered places, faith tiles and the
// altars set aside here. Each character notes the lands whose spots it
// already holds after the cut (levels_cut_lands, saved and carried by travel);
// one arriving without this land's note has its spots moved on arrival.
// Characters in the land's save when the cut ran are noted by the cut.
//
// The group's shared faith houses and god trials are moved once, by the
// land's first ordinary boot after the cut, and noted in levels_cut.json in
// the shared folder.

/// Lands whose cut this character's spots already follow.
/mob/living/human/var/list/levels_cut_lands = null

/// Returns this world's land when its map had levels cut, or null.
/proc/retired_level_cut_land()
	if (!map || !map.cut_retired_levels)
		return null
	if (shard_group && shard_group.enabled && istext(shard_group.region) && length(shard_group.region))
		return shard_group.region
	return istext(map.world_region) && length(map.world_region) ? map.world_region : null

/// Notes that this character's spots of this land follow its cut.
/mob/living/human/proc/levels_cut_mark()
	var/land = retired_level_cut_land()
	if (!land)
		return
	if (!islist(levels_cut_lands))
		levels_cut_lands = list()
	levels_cut_lands |= land

/// Returns the lands to carry in a travel record: those noted, and this one when its map had levels cut.
/mob/living/human/proc/levels_cut_travel()
	levels_cut_mark()
	return islist(levels_cut_lands) && levels_cut_lands.len ? levels_cut_lands.Copy() : null

/// Takes the noted lands from a travel record and, on arrival in a land whose cut the character's spots do not follow yet, moves them. Returns how many moved.
/mob/living/human/proc/levels_cut_arrive(list/lands)
	. = 0
	levels_cut_lands = null
	if (islist(lands))
		for (var/land in lands)
			if (istext(land) && length(land) <= 40 && (!levels_cut_lands || levels_cut_lands.len < 20))
				if (!levels_cut_lands)
					levels_cut_lands = list()
				levels_cut_lands |= land
	var/here = retired_level_cut_land()
	if (!here || (here in levels_cut_lands))
		return
	for (var/list/F in field_finds)
		if (F["r"] == here && isnum(F["z"]))
			var/dest = land_level_after_cut(here, F["z"])
			if (dest != F["z"])
				F["z"] = dest
				.++
	for (var/list/P in remembered_places)
		if (P["r"] == here && isnum(P["z"]))
			var/dest = land_level_after_cut(here, P["z"])
			if (dest != P["z"])
				P["z"] = dest
				.++
	// Altars of this land, handed back from those set aside when they left.
	if (islist(arcane_altar_spots))
		for (var/i = 1 to arcane_altar_spots.len)
			var/moved = land_spot_after_cut(arcane_altar_spots[i])
			if (moved != arcane_altar_spots[i])
				arcane_altar_spots[i] = moved
				.++
	if (islist(faith_points) && islist(faith_points["tiles"]))
		var/list/tiles = list()
		for (var/key in faith_points["tiles"])
			var/moved = land_spot_after_cut(key)
			if (moved != key)
				.++
			tiles[moved] = faith_points["tiles"][key]
		faith_points["tiles"] = tiles
	levels_cut_mark()

/// Startup hook that moves the group's shared records of this land once after its cut.
/hook/startup/proc/retired_level_cut_shared()
	retired_level_cut_shared_files()
	return TRUE

/// Path of the shared note of the lands whose shared records follow their cut.
/proc/retired_level_cut_note_path()
	return account_shared_whole_file("levels_cut.json", "data/levels_cut.json")

/// Returns the shared note: land -> what was moved.
/proc/retired_level_cut_note()
	var/path = retired_level_cut_note_path()
	if (!fexists(path))
		return list()
	var/list/L = null
	try
		L = json_decode(file2text(path))
	catch
		L = null
	return islist(L) ? L : list()

/// Moves this land's faith houses to their level after the cut (faith_change).
/proc/retired_level_cut_faith_houses(list/F, land, list/counted)
	if (!islist(F["houses"]))
		return FALSE
	var/list/houses = list()
	var/moved = 0
	for (var/key in F["houses"])
		var/list/row = F["houses"][key]
		var/new_key = key
		if (islist(row) && row["land"] == land)
			new_key = land_spot_after_cut(key)
			if (isnum(row["z"]))
				row["z"] = land_level_after_cut(land, row["z"])
			var/list/box = row["box"]
			if (islist(box) && box.len >= 5 && isnum(box[5]))
				box[5] = land_level_after_cut(land, box[5])
			if (new_key != key)
				moved++
		houses[new_key] = row
	if (!moved)
		return FALSE
	F["houses"] = houses
	counted["houses"] = (counted["houses"] || 0) + moved
	return TRUE

/// Moves the group's faith houses and god trial places of this land after its cut, once, on an ordinary boot.
/proc/retired_level_cut_shared_files()
	set waitfor = FALSE
	var/land = retired_level_cut_land()
	if (!land || !shard_group || !shard_group.enabled || retired_level_cut_requested())
		return
	if (islist(world.params) && (world.params["validate_save"] || world.params["validate_save_only"]))
		return
	while (!ticker || persistence_startup_recovery_status == "pending" || (persistence_restart && persistence_restart.startup_hold))
		sleep(10)
	if (persistence_startup_recovery_status || !map_storage.round_restored)
		return
	var/list/note = retired_level_cut_note()
	if (islist(note[land]))
		return
	var/list/counted = list("houses" = 0, "trials" = 0)
	var/list/R = faith_registry(TRUE)
	for (var/name in R.Copy())
		var/list/F = R[name]
		if (islist(F) && islist(F["houses"]))
			faith_change(name, /proc/retired_level_cut_faith_houses, land, counted)
	var/list/P = pantheon_load(TRUE)
	var/trials = 0
	for (var/god in P["gods"])
		var/list/row = P["gods"][god]
		for (var/list/T in row["trials"])
			if (!istext(T["place"]))
				continue
			var/list/spot = retired_level_cut_parse(T["place"])
			if (!spot || spot[2] != land)
				continue
			var/moved = land_spot_after_cut(T["place"])
			if (moved != T["place"])
				T["place"] = moved
				trials++
	if (trials)
		pantheon_save()
	counted["trials"] = trials
	counted["at"] = world.realtime
	note[land] = counted
	account_whole_file_save(retired_level_cut_note_path(), json_encode(note))
	world.log << "Retired level cut: moved this land's shared records [json_encode(counted)]"
