// One-off migration of a map's upper building levels to storeys.
//
// Houses on the persistent maps used to grow upward through added open-air
// levels (building_levels.dm): a roof on the surface made a floor on the level
// above it, and people built rooms, walls, stairs and roofs up there. Storeys
// do the same on the surface itself (loft_storeys.dm, storey_building.dm), so
// the upper levels can go. This moves what stands on them down onto the
// surface, storey by storey:
//
//   - the first level above the surface is storey 1, the next storey 2;
//   - a floor up there becomes a loft floor of its storey on the surface tile
//     under it, with the floor's look. Where that level has its own roof over
//     the floor, it is a room (a loft floor, which the room below sees faintly
//     overhead); where it has none, it is the top of the roof under it (a
//     rooftop, open to the sky, that the room below does not see);
//   - a wall up there becomes a loft wall (stone for stone, brick, clay,
//     concrete and metal walls) standing on a floor of its storey;
//   - a ladder or stairs between two levels becomes a ladder between the two
//     storeys on the same tile (/obj/structure/loft_stairs/upper_ladder);
//   - every other structure becomes a fitting of its storey
//     (storey_fittings.dm), items lie on its floor, people stand on it;
//   - the surface tile keeps one roof: the one it had, or the highest roof of
//     its column when it had none. The paired floor-and-roof links go.
//
// Airships and aircraft up there come down with everything aboard them into
// the sky storey of the surface (air_hull_sky.dm, aircraft_surface_flight.dm),
// flying on as they were; a parked aircraft comes down onto the ground. Loose
// vehicle frames with no aircraft up there come down onto the ground too, and
// so does any loose item left on a tile the moves skipped.
// Nothing else is dropped: whatever the migration cannot place is left where
// it was and named in the report.
//
// The host runs it on a copy of a stopped region (shard_group.py
// migrate-storeys): the world restores the save with -params
// migrate_storeys=1, migrates, saves, writes storey_migration.json and ends;
// the copy is validated before it replaces the region's save. With
// migrate_storeys=dry it migrates in memory, reports and ends without saving.
// The levels themselves stay allocated (empty) until they are removed.

// TRUE while the migration runs: no roof or floor falls in the middle of it (building_collapse.dm).
var/global/storey_migration_holding = FALSE

/// Returns "1" or "dry" when the world was started with the storey migration option, or null.
/proc/storey_migration_requested()
	if (!islist(world.params))
		return null
	var/mode = world.params["migrate_storeys"]
	return (mode == "1" || mode == "dry") ? mode : null

/// Startup hook that runs the storey migration when it was requested.
/hook/startup/proc/storey_upper_migration()
	var/mode = storey_migration_requested()
	if (mode)
		storey_migration_run(mode == "dry")
	return TRUE

/// Returns the map's upper building levels, lowest first: list(z = storey).
/proc/storey_migration_levels()
	var/list/levels = list()
	var/surface = building_base_maxz()
	var/list/column = multiz_column()
	var/at = column.Find(surface)
	if (!at)
		return levels
	var/storey = 0
	for (var/i = at + 1 to column.len)
		var/z = column[i]
		if (underground_depth_of(z) || (practice_room_z && z == practice_room_z))
			continue
		levels["[z]"] = ++storey
	return levels

/// Returns TRUE when T, on an upper level, holds a vehicle: a flying airship, aircraft or pedal airship.
/proc/storey_migration_vehicle_tile(turf/T)
	// An aircraft carrier's island (naval/vessel_storeys.dm) belongs to its ship.
	if (istype(T, /turf/floor/plating/carrier_deck))
		return TRUE
	if (locate(/obj/covers/airship_deck) in T)
		return TRUE
	for (var/obj/structure/S in T) // any storey: migration moves the whole tile
		if (istype(S, /obj/structure/vehicleparts) || istype(S, /obj/structure/vehicle) || istype(S, /obj/structure/airship_gas_cell) || istype(S, /obj/structure/airship_helm) || istype(S, /obj/structure/airship_bomb_hatch))
			return TRUE
	return FALSE

/// Returns TRUE when AM is not part of what the migration moves: lighting, observers and the like.
/proc/storey_migration_ignored(atom/movable/AM)
	return istype(AM, /atom/movable/lighting_overlay) || istype(AM, /atom/movable/lighting_fullbright) || isobserver(AM) || istype(AM, /mob/new_player) || istype(AM, /obj/map_metadata) || istype(AM, /obj/effect/loft_ghost) || istype(AM, /obj/effect/loft_tread)

/// Moves item I onto storey of surface tile G. It is up on that storey before it lands,
/// so a pile does not fold into a pile of another storey already on G.
/proc/storey_migration_item_to(obj/item/I, turf/G, storey)
	if (storey)
		I.loft_item_put_up(storey)
	I.forceMove(G)
	if (storey)
		I.loft_item_put_up(storey)

/// Returns TRUE when cover C is a stone, brick, clay, concrete or metal wall (a stone loft wall).
/proc/storey_migration_hard(obj/covers/C)
	return !(lowertext(C.material) in list("wood", "")) || istype(C, /obj/covers/cement_wall)

/// Gives loft piece P the look of what it replaces.
/proc/storey_migration_copy_look(obj/structure/loft/P, atom/from)
	if (!P || !from)
		return
	P.icon = from.icon
	P.icon_state = from.icon_state
	P.color = from.color
	P.dir = from.dir

/// Lays a loft piece of type kind on storey on surface tile G. Returns it.
/proc/storey_migration_piece(turf/G, kind, storey, atom/look_from = null)
	var/obj/structure/loft/P = new kind(G)
	P.storey = storey
	P.hide_level = storey_hide_level(storey)
	P.invisibility = P.hide_level
	storey_migration_copy_look(P, look_from)
	P.loft_ghost_show()
	storey_shadow_refresh(G) // storey_exterior.dm
	return P

/// Returns the floor of storey on surface tile G, laying a rooftop or loft floor there first when there is none.
/proc/storey_migration_floor(turf/G, storey, roofed, atom/look_from = null)
	var/obj/structure/loft/F = storey_structural_at(G, storey)
	if (F)
		return F
	return storey_migration_piece(G, roofed ? /obj/structure/loft/built : /obj/structure/loft/built/roof_top, storey, look_from)

/// Unpairs roof R from the floor over it, so that taking either face away leaves the other.
/proc/storey_migration_unpair_roof(obj/roof/R)
	R.building_pair_id = null
	R.building_floor_z = 0

/// Unpairs cover C from the roof under it.
/proc/storey_migration_unpair_cover(obj/covers/C)
	C.building_pair_id = null
	C.building_roof_z = 0

/// Adds one to `report[key][name]`, making the inner list when needed.
/proc/storey_migration_count(list/report, key, name)
	var/list/counts = report[key]
	if (!counts)
		counts = list()
		report[key] = counts
	counts[name] = (counts[name] || 0) + 1

/// Returns TRUE when cover C climbs to the level above: stairs, or the top section of a full ramp (ramps.dm).
/proc/storey_migration_stairs(obj/covers/C)
	return C.stairs || (C.ramp_sections && ramp_top_in(get_turf(C)) == C)

/// Records stairs or a ramp top C, on storey from, to become loft stairs on surface tile G.
/proc/storey_migration_stair_climb(list/stairs, turf/G, from, obj/covers/C)
	stairs += list(list(G, from, C.dir, C.icon, C.icon_state, C.name))

/// Records what a climb between two storeys looked like: list(icon, icon_state, stairs).
/proc/storey_migration_climb_look(obj/structure/multiz/M)
	return list(M.icon, M.icon_state, istype(M, /obj/structure/multiz/stairs) || istype(M, /obj/structure/multiz/stairs_wood))

/// Moves everything on the upper building levels down onto storeys of the surface. Returns the report.
/proc/storey_migration_migrate()
	var/list/report = list("floors" = 0, "rooftops" = 0, "walls" = 0, "ladders" = 0, "fittings" = 0, "items" = 0, "decals" = 0, "roofs_kept" = 0, "roofs_moved_down" = 0, "roofs_removed" = 0, "people" = list(), "bodies" = 0, "animals" = 0, "vehicle_tiles" = 0, "unsupported" = 0)
	var/list/levels = storey_migration_levels()
	report["levels"] = levels.Copy()
	var/surface = building_base_maxz()
	report["surface_z"] = surface
	if (!levels.len)
		return report
	// What already waits to collapse; anything the moves below queue is not a real collapse.
	var/list/queued_before = building_collapse_fast + building_collapse_final + building_collapse_slow
	// Every floor-and-roof pair is taken apart first, so that no face takes its pair with it.
	for (var/obj/roof/R in world)
		if (R.building_pair_id && (R.z == surface || levels["[R.z]"]))
			if (R.z == surface)
				report["roofs_kept"]++
			storey_migration_unpair_roof(R)
	// Stairs and ramps on the surface that climb to the first level become loft stairs.
	var/first_z = text2num(levels[1])
	var/climbs_up = multiz_level_above(surface) == first_z
	var/list/stairs = list()
	for (var/obj/covers/C in world)
		if (C.building_pair_id && levels["[C.z]"])
			storey_migration_unpair_cover(C)
		else if (climbs_up && C.z == surface && storey_migration_stairs(C) && edge_open_air(locate(C.x, C.y, first_z)))
			storey_migration_stair_climb(stairs, get_turf(C), 0, C)
			qdel(C)
	// Ladders and stairs from the surface up to the first level, by tile and the storey they start from.
	var/list/climbs = list()
	var/list/surface_climbs = list()
	for (var/obj/structure/multiz/M in world)
		if (M.z == surface && !M.istop && multiz_level_above(surface) == first_z)
			climbs["[M.x],[M.y],0"] = storey_migration_climb_look(M)
			surface_climbs += M
	storey_migration_bring_down_craft(levels, surface, report)
	var/vehicle_tiles = 0
	var/list/unroofed = list()
	for (var/key in levels)
		var/z = text2num(key)
		var/storey = levels[key]
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			if (!T.contents.len)
				continue
			if (storey_migration_vehicle_tile(T))
				vehicle_tiles++
				continue
			var/turf/G = locate(T.x, T.y, surface)
			var/list/floors = list()
			var/list/walls = list()
			var/list/roofs = list()
			var/list/rest = list()
			var/list/flights = list()
			for (var/atom/movable/AM in T) // any storey: the tile is on an old upper level
				if (storey_migration_ignored(AM))
					continue
				if (istype(AM, /obj/covers))
					var/obj/covers/C = AM
					if (C.wall)
						walls += C
					else if (storey_migration_stairs(C))
						flights += C
					else
						floors += C
				else if (istype(AM, /obj/roof))
					roofs += AM
				else
					rest += AM
			if (!floors.len && !walls.len && !roofs.len && !rest.len && !flights.len)
				continue
			// The floor of this storey, with the look of the floor that was up there.
			var/had_floor = storey_structural_at(G, storey)
			var/obj/structure/loft/F = storey_migration_floor(G, storey, roofs.len > 0, floors.len ? floors[1] : null)
			if (!had_floor)
				report[istype(F, /obj/structure/loft/built/roof_top) ? "rooftops" : "floors"]++
			for (var/obj/covers/C in walls)
				var/obj/structure/loft/W = storey_migration_piece(G, storey_migration_hard(C) ? /obj/structure/loft/wall/built/stone : /obj/structure/loft/wall/built, storey, C)
				W.name = C.name
				W.service_chase = C.service_chase
				report["walls"]++
			// What stood up there comes down first: a wall taken away takes the cables and pipes in it.
			for (var/atom/movable/AM in rest)
				if (QDELETED(AM))
					continue
				if (istype(AM, /obj/structure/multiz))
					var/obj/structure/multiz/M = AM
					// The top of a climb from the storey below, or the foot of one to the storey above.
					var/climb = "[T.x],[T.y],[M.istop ? storey - 1 : storey]"
					if (!climbs[climb] || !M.istop)
						climbs[climb] = storey_migration_climb_look(M)
					M.target = null
					qdel(M)
					continue
				if (istype(AM, /obj/structure) || istype(AM, /obj/machinery))
					var/obj/S = AM
					S.forceMove(G)
					S.storey_fitting_put(storey)
					report["fittings"]++
					storey_migration_count(report, "fitting_types", "[S.type]")
					continue
				if (istype(AM, /obj/item))
					var/obj/item/I = AM
					storey_migration_item_to(I, G, storey)
					report["items"]++
					continue
				if (istype(AM, /obj/effect/decal))
					AM.forceMove(G)
					loft_decal_lay(AM, storey)
					report["decals"]++
					continue
				if (ishuman(AM))
					var/mob/living/human/H = AM
					H.forceMove(G)
					H.loft_wake_on(storey)
					if (H.ckey)
						var/list/people = report["people"]
						people += H.ckey
					else
						report["bodies"]++
					continue
				if (isliving(AM))
					// Animals keep to the ground (storey_npcs.dm): the room under the roof they stood on.
					AM.forceMove(G)
					report["animals"]++
					continue
				storey_migration_count(report, "left_behind", "[AM.type]")
			// The surface tile keeps one roof: its own, or the highest one up the column.
			for (var/obj/roof/R in roofs)
				if (!(locate(/obj/roof) in G))
					var/obj/roof/down = new R.type(G)
					down.health = R.health
					report["roofs_moved_down"]++
				else
					report["roofs_removed"]++
				qdel(R)
				unroofed |= T
			for (var/obj/covers/C in flights)
				storey_migration_stair_climb(stairs, G, storey, C)
			for (var/obj/covers/C in floors + walls + flights)
				qdel(C)
			TICK_CHECK
	// Every climb between two storeys becomes a ladder on its tile.
	for (var/climb in climbs)
		var/list/parts = splittext(climb, ",")
		var/turf/G = locate(text2num(parts[1]), text2num(parts[2]), surface)
		var/from = text2num(parts[3])
		var/list/look = climbs[climb]
		var/obj/structure/loft_stairs/upper_ladder/L = new(G)
		L.from_storey = from
		L.storey = from + 1
		L.icon = look[1]
		L.icon_state = look[2]
		if (look[3])
			L.name = "stairs"
			L.desc = "Stairs up to the storey above. Stand on them and click them to climb."
		if (from > 0)
			L.storey_fitting_put(from)
		// The top of a climb needs a floor to step onto.
		if (!storey_structural_at(G, from + 1))
			storey_migration_piece(G, /obj/structure/loft/built, from + 1)
			report["floors"]++
		report["ladders"]++
	// Stairs and ramps become loft stairs climbing toward a floor of the storey above.
	for (var/list/flight in stairs)
		var/turf/G = flight[1]
		var/from = flight[2]
		var/obj/structure/loft_stairs/built/S = new(G)
		S.from_storey = from
		S.storey = from + 1
		S.icon = flight[4]
		S.icon_state = flight[5]
		S.name = flight[6]
		var/way = flight[3]
		if (!(way in cardinal) || !storey_structural_at(get_step(G, way), from + 1))
			for (var/d in cardinal)
				if (storey_structural_at(get_step(G, d), from + 1))
					way = d
					break
		S.dir = (way in cardinal) ? way : NORTH
		if (from > 0)
			S.storey_fitting_put(from)
		if (!storey_structural_at(S.top_turf(), from + 1))
			report["stairs_to_nothing"] = (report["stairs_to_nothing"] || 0) + 1
		report["stairs"] = (report["stairs"] || 0) + 1
	for (var/obj/structure/multiz/M in surface_climbs)
		if (!QDELETED(M))
			M.target = null
			qdel(M)
	for (var/obj/structure/loft/P in loft_pieces)
		if (P.z == surface && P.structural && P.storey > 0 && !P.storey_supported())
			report["unsupported"]++
	report["vehicle_tiles"] = vehicle_tiles
	// Loose items still up there, on a tile the moves above skipped, come down to the
	// surface tile under them: onto its floor of that storey when it has one, else the ground.
	report["loose_items_brought_down"] = 0
	for (var/key in levels)
		var/z = text2num(key)
		var/storey = levels[key]
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			for (var/obj/item/I in T) // any storey: the tile is on an old upper level
				if (QDELETED(I) || I.loc != T || storey_migration_ignored(I))
					continue
				var/turf/G = locate(T.x, T.y, surface)
				storey_migration_item_to(I, G, storey_structural_at(G, storey) ? storey : 0)
				report["loose_items_brought_down"]++
				storey_migration_count(report, "loose_items_at", "[T.x],[T.y],[T.z] [I.type]")
			TICK_CHECK
	// A roof taken away gives its tile back to the zone it had before it was
	// roofed. On a restored world that zone may have been retired (a restore
	// retires zones left with no tiles), and a retired zone cannot be saved: the
	// tile joins the open air of its level instead.
	var/list/homes = list()
	for (var/turf/T in unroofed)
		var/area/A = T.loc
		if (!A.gc_destroyed && !A.gcDestroyed)
			continue
		var/area/home = homes["[T.z]"]
		if (!home)
			for (var/turf/O in block(locate(1, 1, T.z), locate(world.maxx, world.maxy, T.z)))
				var/area/candidate = O.loc
				if (istype(O, /turf/sky) && !(O in unroofed) && !candidate.gc_destroyed && !candidate.gcDestroyed)
					home = candidate
					break
			homes["[T.z]"] = home
		if (home)
			home.contents += T
	// A tile left in a zone that was retired would stop the save; name any.
	for (var/area/A in world)
		if (A.gc_destroyed || A.gcDestroyed)
			for (var/turf/T in A)
				storey_migration_count(report, "retired_zone_tiles", "[T.x],[T.y],[T.z] [A.type]")
	// The moves above asked roofs and floors to check their supports; nothing lost one.
	for (var/list/queue in list(building_collapse_fast, building_collapse_final, building_collapse_slow))
		for (var/obj/O in queue.Copy())
			if (!(O in queued_before))
				queue -= O
	return report

/// Brings the airships and aircraft on the upper levels down to the surface with
/// what is aboard: flying, into its sky storey; parked, onto the ground. Loose
/// frames with no aircraft come down onto the ground. Counts them in report.
/proc/storey_migration_bring_down_craft(list/levels, surface, list/report)
	report["airships_brought_down"] = 0
	report["aircraft_brought_down"] = 0
	report["loose_frames_brought_down"] = 0
	for (var/datum/craft/air/C in air_hull_crafts.Copy())
		var/datum/craft_body/built/air/B = C.body
		if (QDELETED(C) || !istype(B) || !B.placed() || !levels["[B.z]"])
			continue
		var/list/aboard = list()
		for (var/turf/T in B.cells())
			for (var/atom/movable/M in T) // any storey: the tile is on an old upper level
				if (M.loc == T && !QDELETED(M) && M.craft_cargo() && !storey_migration_ignored(M))
					aboard += M
		var/turf/at = B.origin()
		if (!B.shift_level(surface))
			storey_migration_count(report, "craft_left_up", "[C.name] at [at.x],[at.y],[at.z]")
			continue
		C.sky_board_only(aboard)
		for (var/turf/D in B.cells())
			if (B.sky_tile_refusal(D))
				storey_migration_count(report, "airship_over_obstacles", "[C.name] at [D.x],[D.y]")
				break
		C.sky_redraw()
		C.update_views()
		report["airships_brought_down"]++
	for (var/obj/structure/vehicleparts/axis/aircraft/A in world)
		if (QDELETED(A) || !levels["[A.z]"])
			continue
		var/flying = A.airborne()
		A.add_transporting(FALSE)
		var/list/aboard = A.transporting | A.components
		var/turf/at = get_turf(A)
		if (!A.aircraft_shift(surface))
			storey_migration_count(report, "craft_left_up", "[A.name] at [at.x],[at.y],[at.z]")
			continue
		if (flying)
			A.aloft_board_only = aboard
			A.aloft_board()
			A.aloft_board_only = null
		report["aircraft_brought_down"]++
	for (var/obj/structure/vehicleparts/frame/F in world)
		if (QDELETED(F) || !levels["[F.z]"] || (F.axis && !QDELETED(F.axis) && levels["[F.axis.z]"]))
			continue
		var/turf/G = locate(F.x, F.y, surface)
		var/list/riders = list()
		for (var/obj/item/I in F.loc) // any storey: the tile is on an old upper level
			riders += I
		F.forceMove(G)
		for (var/obj/item/I in riders)
			I.forceMove(G)
		report["loose_frames_brought_down"]++

/// Runs the storey migration on a restored world, saves it unless dry, records a report and ends the world.
/proc/storey_migration_run(dry = FALSE)
	set waitfor = FALSE
	var/list/report = list("version" = 1, "ok" = FALSE, "dry" = dry)
	try
		// The startup import restores the save; a world without one has nothing to move.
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
			report["result"] = storey_migration_migrate()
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
	world.log << "Storey migration: [json_encode(report)]"
	if (fexists("storey_migration.json"))
		fdel("storey_migration.json")
	text2file(json_encode(report), "storey_migration.json")
	sleep(5)
	del(world)

// The top of a roof that the old upper levels let people walk on: a storey
// open to the sky. The room below has the roof over it and sees nothing of
// what is up here.
/obj/structure/loft/built/roof_top
	name = "rooftop"
	desc = "The top of the roof below, where people can walk. Walls, beams or pillars within reach must hold it up."
	label_text = "On the rooftop - take the ladder down"
	edge_text = "The roof ends here. Use Climb Down to lower yourself over the edge."

/obj/structure/loft/built/roof_top/loft_ghost_show()
	return

// A ladder or stairs between two storeys on the one tile, from the old levels:
// stand on it and click it to climb, and click it from up there to go down.
/obj/structure/loft_stairs/upper_ladder
	name = "ladder"
	desc = "A ladder up to the storey above. Stand on it and click it to climb."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderup"
	walk_on_climbs = FALSE
	not_disassemblable = FALSE
	no_floor_text = "It leads up to nothing: there is no floor above it."
	// The way to the floor it leans onto (storey_levels_retired.dm); 0 when that floor is over the ladder itself.
	var/lean_dir = 0

/obj/structure/loft_stairs/upper_ladder/top_turf()
	return lean_dir ? get_step(src, lean_dir) : get_turf(src)

// A ladder down a shaft cut through the storeys, from one storey to the one
// under it on the same tile: where a ladder or tunnel used to go down to the
// old cave levels (the cave migration laid them), or a freight shaft guide
// (lifts.dm).
/obj/structure/loft_stairs/upper_ladder/shaft
	name = "shaft ladder"
	desc = "A ladder fixed down a shaft cut through the rock, from one storey to the one below. Use the up and down buttons on it."
	icon_state = "ladderdown"
	not_disassemblable = TRUE
	no_floor_text = "It leads down into solid rock."
