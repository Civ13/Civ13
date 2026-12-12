// One-off migration of Gaia's sea layer onto the water storeys (slice 5b of
// the ocean and underground plan, docs/rock-storeys.md "Moving the sea layer").
//
// On a map with sea_layer_surface_z the open sea under the ocean is a level of
// its own (sea_layer.dm): divers, dived submarines, wrecks, seabed bases and
// cables lie on it. Everywhere else the water under a tile is its water
// storeys (storey_sea_columns.dm). This moves everything on the sea layer onto
// the water storeys of the surface tile over it, then closes the sea layer:
//
//   - built hulls on the sea layer (dived or wrecked) come up to the surface
//     first (shift_foundering_level, as blowing her tanks does), and so do
//     frame submarines (change_depth). Once the layer is closed a dived one
//     goes back down to periscope depth on the storeys, and a wreck founders
//     and settles on the bottom storey under her. One that can't go down is
//     left afloat on the surface and named;
//   - a seabed base (habitat floor and shell turfs) becomes habitat floor and
//     hull pieces on one storey of the tiles over it: the shallowest bottom
//     under any of its tiles, as a base founded on the storeys stands. Its
//     cores keep their air and ledgers, and its hatches, machines, furniture
//     and cables become fittings of that storey; items lie on its floor,
//     people stand on it;
//   - on the open seabed, structures and machines (crates, diving bells,
//     subsea and sealed data cables, plunder) become fittings of the bottom
//     storey, items lie on it, decals are laid on it, and live divers swim on
//     it. A personal submersible lies at the deepest storey it has room on;
//   - bodies come ashore to the nearest clear land: water storeys don't keep
//     a body, and the sea would take it. Sea life is runtime only and is
//     dropped (sea_life.dm makes it again on demand);
//   - the sea layer's cells become rock again, and a closed-sea marker in its
//     corner (/turf/wall/rockwall/bedrock/sea_layer_closed) makes sea_layer_z()
//     answer 0 from then on: sea_storey_diving_on() holds on Gaia, and
//     sea_layer_try never opens the layer again.
//
// Anything the migration can't place (a hull that won't come up, a base with
// no water over it, a vehicle part or a floor laid on the open seabed) is
// named in the report's cannot_place. A dry run reports what it would do and
// ends; the real run refuses to save while anything is in cannot_place.
//
// The host runs it on a copy of a stopped region: the world restores the save
// with -params migrate_sea=1, migrates, saves, writes sea_migration.json and
// ends. migrate_sea=dry migrates in memory, reports and ends without saving.
// The level stays allocated until the level drop removes it (slice 5c).
// tests/storey_sea_migration/probe.dm checks it.

#define SEA_MIGRATION_SHORE_REACH 60 // how far a body looks for clear land
#define SEA_MIGRATION_DIVER_REACH 3 // how far a diver looks for open water on the bottom

/// Returns "1" or "dry" when the world was started with the sea migration option, or null.
/proc/sea_migration_requested()
	if (!islist(world.params))
		return null
	var/mode = world.params["migrate_sea"]
	return (mode == "1" || mode == "dry") ? mode : null

/// Startup hook that runs the sea migration when it was requested.
/hook/startup/proc/sea_migration()
	var/mode = sea_migration_requested()
	if (mode)
		sea_migration_run(mode == "dry")
	return TRUE

/// Adds "what at x,y: why" to the report's cannot_place.
/proc/sea_migration_refuse(list/report, atom/A, turf/T, why)
	var/list/names = report["cannot_place"]
	names += "[A ? "[A] ([A.type])" : "something"] at [T ? "[T.x],[T.y]" : "?"]: [why]"

/// Returns TRUE when T is a seabed base's turf on the sea layer: habitat floor or shell.
/proc/sea_migration_habitat_turf(turf/T)
	return istype(T, /turf/floor/habitat) || istype(T, /turf/wall/habitat_shell)

/// Returns the nearest clear land to x, y on the surface out to SEA_MIGRATION_SHORE_REACH, or null.
/proc/sea_migration_shore(x, y, surface)
	for (var/r = 0 to SEA_MIGRATION_SHORE_REACH)
		for (var/turf/T in block(locate(max(1, x - r), max(1, y - r), surface), locate(min(world.maxx, x + r), min(world.maxy, y + r), surface)))
			// get_dist() reads -1 for a tile and itself, so measure the ring by hand.
			if (max(abs(T.x - x), abs(T.y - y)) == r && underground_migration_clear(T) && !istype(T, /turf/floor/beach/water/deep))
				return T
	return null

/// Puts living human H, a diver on the sea layer, into the water on the bottom storey at or near surface tile G. Returns TRUE when placed.
/proc/sea_migration_diver(mob/living/human/H, turf/G)
	for (var/r = 0 to SEA_MIGRATION_DIVER_REACH)
		for (var/turf/S in block(locate(max(1, G.x - r), max(1, G.y - r), G.z), locate(min(world.maxx, G.x + r), min(world.maxy, G.y + r), G.z)))
			if (max(abs(S.x - G.x), abs(S.y - G.y)) != r)
				continue
			var/seabed = sea_seabed_storey(S)
			if (!seabed || !sea_storey_piece(S, seabed))
				continue
			H.forceMove(S)
			if (H.loft_wake_on(seabed))
				if (!H.seabed_diving_rating())
					H.free_diving = TRUE
				return TRUE
	return FALSE

/// Moves AM, off a sea layer cell or a base's turf, onto storey on surface tile G as its kind goes there. Returns null when placed, else why not.
/proc/sea_migration_place(atom/movable/AM, turf/G, storey, list/report, list/cables, in_base = FALSE)
	if (istype(AM, /obj/structure/habitat_core))
		var/obj/structure/habitat_core/C = AM
		// The ledger is rebuilt from the stored air on its new tile.
		C.store_air()
		C.forceMove(G)
		C.storey_fitting_put(storey)
		C.sea_zone = sea_zone_for_storey(storey)
		C.ledger = null
		report["cores"]++
		return null
	if (istype(AM, /obj/structure/submersible))
		var/obj/structure/submersible/S = AM
		S.forceMove(G)
		for (var/s = sea_seabed_storey(G), s < 0, s++)
			if (!S.sea_storey_sub_room(s))
				S.sea_storey_sub_set(s)
				report["submersibles"]++
				return null
		// No room down there: it floats up on the surface.
		S.sea_storey_sub_set(0)
		report["submersibles_surfaced"]++
		return null
	if (istype(AM, /obj/covers) || istype(AM, /obj/roof))
		return "a floor or roof laid on the sea layer"
	if (istype(AM, /obj/structure/vehicleparts) || istype(AM, /obj/structure/vehicle))
		return "a vehicle part not on any boat"
	if (istype(AM, /obj/structure) || istype(AM, /obj/machinery))
		var/obj/O = AM
		O.forceMove(G)
		O.storey_fitting_put(storey)
		if (istype(O, /obj/structure/cable))
			cables += O
			report["cables"]++
		else if (istype(O, /obj/structure/data_lan_cable))
			report["data_cables"]++
		else
			report["fittings"]++
			storey_migration_count(report, "fitting_types", "[O.type]")
		return null
	if (istype(AM, /obj/item))
		storey_migration_item_to(AM, G, storey) // storey_upper_migration.dm
		report["items"]++
		return null
	if (istype(AM, /obj/effect/decal))
		AM.forceMove(G)
		loft_decal_lay(AM, storey)
		report["decals"]++
		return null
	if (istype(AM, /obj/effect))
		qdel(AM)
		report["effects_dropped"]++
		return null
	if (istype(AM, /mob/living/simple_animal/sea))
		qdel(AM)
		report["sea_life_dropped"]++
		return null
	if (isliving(AM))
		var/mob/living/M = AM
		// The sea keeps no body (floor_types.dm check_sinking): it comes ashore.
		if (M.stat == DEAD)
			if (!ishuman(M))
				storey_migration_count(report, "animals_dropped", "[M.type]")
				qdel(M)
				return null
			var/turf/shore = sea_migration_shore(G.x, G.y, G.z)
			if (!shore)
				return "a body with no land within [SEA_MIGRATION_SHORE_REACH] tiles"
			M.forceMove(shore)
			report["bodies_ashore"]++
			return null
		if (ishuman(M))
			var/mob/living/human/H = M
			if (in_base)
				H.forceMove(G)
				if (!H.loft_wake_on(storey))
					return "no room on the base's floor"
			else if (!sea_migration_diver(H, G))
				return "no open water on the bottom near"
			var/list/people = report["people"]
			people += H.ckey ? H.ckey : H.real_name
			return null
		if (in_base)
			var/obj/structure/loft/F = habitat_storey_floor_at(G, storey)
			if (F)
				sea_migration_animal_on(M, F)
				report["animals"]++
				return null
		storey_migration_count(report, "animals_dropped", "[M.type]")
		qdel(M)
		return null
	return "nothing on the storeys takes it"

/// Puts animal M on floor F of its tile at once, with no climb.
/proc/sea_migration_animal_on(mob/living/M, obj/structure/loft/F)
	M.forceMove(get_turf(F))
	M.loft_floor = F
	M.layer = LOFT_WALKER_LAYER
	M.invisibility = F.hide_level
	M.update_sight()

/// Returns why the base piece on sea layer turf T can't stand on storey of surface tile G, or null.
/proc/sea_migration_base_refusal(turf/G, storey)
	if (!sea_storey_is_water(G, storey))
		return sea_seabed_storey(G) ? "rock dug there at that depth" : "no deep water over it"
	var/obj/structure/loft/here = loft_at(G, storey)
	if (here && !istype(here, /obj/structure/loft/sea_water))
		return "something else stands on that storey"
	if (rock_face_at(G, storey))
		return "a rock face stands on that storey"
	if (sea_dived_holds_storey(G, storey))
		return "a dived submarine fills that storey"
	return null

/// Returns the turfs of the seabed base on the sea layer that holds T, joined side to side.
/proc/sea_migration_base_group(turf/T, list/seen)
	. = list()
	var/list/todo = list(T)
	seen[T] = TRUE
	while (todo.len)
		var/turf/C = todo[todo.len]
		todo.len--
		. += C
		for (var/dir in cardinal)
			var/turf/N = get_step(C, dir)
			if (N && !seen[N] && sea_migration_habitat_turf(N))
				seen[N] = TRUE
				todo += N

/// Moves one seabed base (its sea layer turfs) onto the storey its tiles share. Returns TRUE when moved.
/proc/sea_migration_base(list/group, surface, list/report, list/cables)
	var/storey = null
	var/turf/first = group[1]
	var/why = null
	for (var/turf/T in group)
		var/seabed = sea_seabed_storey(locate(T.x, T.y, surface))
		if (!seabed)
			why = "no deep water over it at [T.x],[T.y]"
			break
		storey = isnull(storey) ? seabed : max(storey, seabed)
	if (!why)
		for (var/turf/T in group)
			var/reason = sea_migration_base_refusal(locate(T.x, T.y, surface), storey)
			if (reason)
				why = "[reason] at [T.x],[T.y]"
				break
	if (why)
		var/obj/structure/habitat_core/C = null
		for (var/turf/T in group)
			C = locate() in T
			if (C)
				break
		sea_migration_refuse(report, C, first, "a seabed base of [group.len] tiles: [why]")
		return FALSE
	storey_migration_count(report, "base_storeys", "[storey]")
	report["bases"]++
	var/list/later = list()
	for (var/turf/T in group)
		var/turf/G = locate(T.x, T.y, surface)
		for (var/obj/structure/loft/sea_water/W in G)
			if (W.storey == storey)
				qdel(W)
		var/obj/structure/loft/P = istype(T, /turf/wall/habitat_shell) ? new /obj/structure/loft/wall/habitat(G) : new /obj/structure/loft/habitat(G)
		P.habitat_piece_on(storey)
		report[istype(T, /turf/wall/habitat_shell) ? "base_walls" : "base_floors"]++
		later += T
	// Once every piece is laid, what stood in the base goes onto it.
	for (var/turf/T in later)
		var/turf/G = locate(T.x, T.y, surface)
		for (var/atom/movable/AM in T.contents.Copy())
			if (storey_migration_ignored(AM) || QDELETED(AM) || AM.loc != T)
				continue
			var/reason = sea_migration_place(AM, G, storey, report, cables, TRUE)
			if (reason)
				sea_migration_refuse(report, AM, T, reason)
	return TRUE

/// Brings a built hull on the sea layer up to the surface. Returns null when she came up, else why not.
/proc/sea_migration_raise_hull(datum/hull_ledger/L, surface)
	var/datum/craft_body/built/B = L.craft.body
	L.craft.set_speed(VESSEL_SPEED_STOP)
	if (!B.shift_foundering_level(surface, TRUE))
		return "she would not come up: something lies over her, or she is held"
	L.dived = FALSE
	L.depth_disabled = FALSE
	L.pressure_clear()
	return null

/// Moves everything on the sea layer onto the water storeys of the surface over it and closes the layer. Returns the report.
/proc/sea_migration_migrate()
	var/list/report = list("sea_cells" = 0, "base_cells" = 0, "hulls_raised" = 0, "hulls_dived" = 0, "wrecks_sunk" = 0, "afloat" = list(), "subs_dived" = 0, "bases" = 0, "base_floors" = 0, "base_walls" = 0, "cores" = 0, "fittings" = 0, "cables" = 0, "data_cables" = 0, "items" = 0, "decals" = 0, "effects_dropped" = 0, "people" = list(), "animals" = 0, "bodies_ashore" = 0, "submersibles" = 0, "submersibles_surfaced" = 0, "sea_life_dropped" = 0, "cells_closed" = 0, "cannot_place" = list())
	var/sea_z = sea_layer_z()
	var/surface = map ? map.sea_layer_surface_z : 0
	report["sea_z"] = sea_z
	report["surface_z"] = surface
	if (!sea_z || !surface)
		report["sea_layer_closed"] = !!(surface && sea_layer_closed_on(multiz_level_below(surface)))
		report["storey_diving_on"] = sea_storey_diving_on()
		return report
	var/list/queued_before = building_collapse_fast + building_collapse_final + building_collapse_slow
	var/list/sea_cells = list()
	var/list/base_cells = list()
	var/list/subs = list()
	for (var/turf/T in block(locate(1, 1, sea_z), locate(world.maxx, world.maxy, sea_z)))
		if (sea_layer_cell(T))
			sea_cells += T
		else if (sea_migration_habitat_turf(T))
			base_cells += T
		else
			continue
		// A frame submarine's axis rides inside her frames, off the turf.
		for (var/obj/structure/vehicleparts/frame/F in T)
			if (istype(F.axis, /obj/structure/vehicleparts/axis/ship/submarine))
				subs |= F.axis
	report["sea_cells"] = sea_cells.len
	report["base_cells"] = base_cells.len

	// Built hulls and frame submarines on the sea layer come up first, while it is still open.
	var/list/hulls = list()
	var/list/skip = list() // the tiles of a boat that stays down: named once, not tile by tile
	for (var/datum/hull_ledger/L in hull_ledgers)
		var/datum/craft_body/built/B = (L.craft && istype(L.craft.body, /datum/craft_body/built)) ? L.craft.body : null
		if (!B || !B.placed() || B.z != sea_z)
			continue
		var/wreck = !L.dived
		var/why = sea_migration_raise_hull(L, surface)
		if (why)
			sea_migration_refuse(report, null, B.origin(), "the hull [L.craft.name]: [why]")
			for (var/turf/T in B.cells())
				skip[T] = TRUE
			continue
		report["hulls_raised"]++
		hulls[L] = wreck
	var/list/raised_subs = list()
	for (var/obj/structure/vehicleparts/axis/ship/submarine/S in subs)
		if (S.moving)
			S.moving = FALSE
			S.stopmovementloop()
		var/why = S.change_depth(FALSE)
		if (why)
			sea_migration_refuse(report, S, S.boat_turf(), why)
			for (var/obj/structure/vehicleparts/frame/F in S.frames())
				skip[get_turf(F)] = TRUE
			continue
		raised_subs += S

	// The sea layer closes: from here on the land dives down its water storeys.
	sea_layer_close(sea_z)
	report["sea_layer_closed"] = sea_layer_closed_on(sea_z)
	report["storey_diving_on"] = sea_storey_diving_on()
	if (!report["storey_diving_on"])
		throw EXCEPTION("Closing the sea layer did not turn storey diving on")

	// Seabed bases onto their storeys, before anything else takes the water there.
	var/list/cables = list()
	var/list/seen = list()
	for (var/turf/T in base_cells)
		if (!seen[T])
			sea_migration_base(sea_migration_base_group(T, seen), surface, report, cables)
		TICK_CHECK

	// What lay on the open seabed goes to the bottom storey over it.
	for (var/turf/T in sea_cells)
		if (skip[T])
			continue
		var/turf/G = locate(T.x, T.y, surface)
		var/seabed = sea_seabed_storey(G)
		for (var/atom/movable/AM in T.contents.Copy())
			if (storey_migration_ignored(AM) || QDELETED(AM) || AM.loc != T)
				continue
			var/why = seabed ? sea_migration_place(AM, G, seabed, report, cables) : "no deep water over it"
			if (why)
				sea_migration_refuse(report, AM, T, why)
		TICK_CHECK

	// The boats go back under, down the water storeys.
	for (var/datum/hull_ledger/L in hulls)
		var/datum/craft_body/built/B = L.craft.body
		var/list/main = B.cells()
		if (hulls[L])
			if (L.sea_storey_founder())
				report["wrecks_sunk"]++
			else
				var/list/afloat = report["afloat"]
				afloat += "wreck [L.craft.name]: she stays waterlogged on the surface"
			continue
		var/why = L.sea_storey_dive_refusal(main)
		if (!why)
			why = L.sea_storey_dive()
		if (why)
			var/list/afloat = report["afloat"]
			afloat += "hull [L.craft.name]: [why]"
		else
			report["hulls_dived"]++
	for (var/obj/structure/vehicleparts/axis/ship/submarine/S in raised_subs)
		var/why = S.change_depth(TRUE)
		if (why)
			var/list/afloat = report["afloat"]
			afloat += "submarine [S.name]: [why]"
		else
			report["subs_dived"]++

	// Cables join up where they now lie.
	for (var/obj/structure/cable/C in cables)
		if (QDELETED(C))
			continue
		C.link_end_neighbors(null, FALSE)
		if (istype(C, /obj/structure/cable/subsea))
			var/obj/structure/cable/subsea/SC = C
			SC.feed_link()
	for (var/obj/structure/cable/C in cables)
		if (!QDELETED(C))
			C.rebuild_supply()
	if (report["data_cables"])
		computer_lan_changed()

	// The emptied layer is rock again, unless something stays down there.
	var/list/refused = report["cannot_place"]
	if (!refused.len)
		for (var/turf/T in sea_cells + base_cells)
			T.ChangeTurf(/turf/wall/rockwall)
			report["cells_closed"]++
			TICK_CHECK

	// The moves asked nothing to fall.
	for (var/list/queue in list(building_collapse_fast, building_collapse_final, building_collapse_slow))
		for (var/obj/O in queue.Copy())
			if (!(O in queued_before))
				queue -= O
	return report

/// Runs the sea migration on a restored world, saves it unless dry or something could not be placed, records a report and ends the world.
/proc/sea_migration_run(dry = FALSE)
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
		var/list/result
		try
			result = sea_migration_migrate()
		catch (var/exception/inner)
			storey_migration_holding = FALSE
			throw inner
		storey_migration_holding = FALSE
		report["result"] = result
		var/list/refused = result["cannot_place"]
		if (!result["sea_z"])
			throw EXCEPTION("This land has no open sea layer to move")
		if (refused.len)
			throw EXCEPTION("[refused.len] thing\s on the sea layer can't be placed on the storeys: see result.cannot_place")
		if (!dry)
			var/started = world.timeofday
			if (!ticker.savemap())
				throw EXCEPTION("The migrated world did not save: [map_storage.last_error]")
			report["save_seconds"] = round((world.timeofday - started) / 10, 0.1)
			report["generation"] = fexists("map_saves/save_complete.txt") ? trim(file2text("map_saves/save_complete.txt")) : null
		report["ok"] = TRUE
	catch (var/exception/e)
		report["error"] = "[e] at [e.file]:[e.line]"
	world.log << "Sea migration: [json_encode(report)]"
	if (fexists("sea_migration.json"))
		fdel("sea_migration.json")
	text2file(json_encode(report), "sea_migration.json")
	sleep(5)
	del(world)

#undef SEA_MIGRATION_SHORE_REACH
#undef SEA_MIGRATION_DIVER_REACH
