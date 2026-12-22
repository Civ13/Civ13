// ============================================================
// Habitat modules on the water storeys (oceans 2b, slice 4b-1)
// ------------------------------------------------------------
// The seabed is the bottom water storey of each
// tile (storey_sea_columns.dm). A diver on the bottom unfolds a habitat
// module kit there as storey pieces instead of turf changes
// (space/habitat_modules.dm keeps the module itself):
//
// - The 3x3 floor is habitat floor pieces on the diver's storey, the ring is
//   habitat hull wall pieces, and the core, the hatches and the furniture are
//   fittings of that storey. The water there is shut out: no water piece is
//   laid where a piece of the module stands. Every tile must be open water
//   at that storey, clear of other pieces and of anyone but the diver.
// - The core keeps its ledger as any module does. Its ring, hatches,
//   breathers, machines and pumps are the pieces and fittings of its storey
//   (ring_hull_at, hatch_at, on_module). It docks only to a module on the
//   same storey.
// - People on its floor breathe its air and feel its warmth; when it floods
//   its floor slows them as wading does.
// - A moon pool module lets a sealed diver out into the water beside it at
//   its storey, and a diver beside its hull back in. A personal submersible
//   at its storey docks in the pool.
// - A dived submarine with her main deck on its storey docks where her
//   watertight door meets its hatch; her crew step through the collar.
// ============================================================

// Mirrors of habitat_modules.dm's file-local sizes.
#define HABITAT_STOREY_RADIUS 2
#define HABITAT_STOREY_DOCK_RANGE 6

/obj/structure/loft/habitat
	name = "habitat floor"
	desc = "The grated floor of a sealed habitat module on the seabed."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "steel_grid"
	wooden = FALSE
	shows_walkers = FALSE
	label_text = "In a habitat module on the seabed"
	climb_text = "You climb into the module."
	leave_text = "You leave the module."
	edge_text = "The hull of the module is in the way."
	reach_out_text = "You can't reach that from inside the module."
	reach_in_text = "You can't reach into the module from here."

/obj/structure/loft/wall/habitat
	name = "habitat hull"
	desc = "Insulated, airtight panels of a habitat module on the seabed."
	icon = 'icons/turf/wall_masks.dmi'
	icon_state = "sub0"
	wooden = FALSE
	shows_walkers = FALSE

// Nobody above sees the module down on the bottom.
/obj/structure/loft/habitat/loft_ghost_show()
	return

/obj/structure/loft/wall/habitat/loft_ghost_show()
	return

/// Puts this piece on storey of its tile.
/obj/structure/loft/proc/habitat_piece_on(new_storey)
	storey = new_storey
	hide_level = storey_hide_level(storey)
	invisibility = hide_level

/// Returns the habitat hull wall piece of storey on T, or null.
/proc/habitat_storey_wall_at(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/loft/wall/habitat/W in T)
		if (!QDELETED(W) && W.storey == storey)
			return W
	return null

/// Returns the habitat floor piece of storey on T, or null.
/proc/habitat_storey_floor_at(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/loft/habitat/F in T)
		if (!QDELETED(F) && F.storey == storey)
			return F
	return null

/// Returns the habitat hatch fitted on storey of T, or null.
/proc/habitat_storey_hatch_at(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/simple_door/habitat_hatch/H in T) // any storey: the storey is checked below
		if (!QDELETED(H) && H.storey_fitting == storey)
			return H
	return null

/// Returns the habitat core fitted on storey of T, or null.
/proc/habitat_storey_core_on(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/habitat_core/C in T) // any storey: the storey is checked below
		if (!QDELETED(C) && C.storey_fitting == storey)
			return C
	return null

/// Returns the core of the module whose floor piece of storey stands on T, or null (as /turf/floor/habitat/habitat_core does for a turf module).
/proc/habitat_storey_core_for(turf/T, storey)
	if (!T || !storey)
		return null
	for (var/turf/N in range(1, T))
		var/obj/structure/habitat_core/C = habitat_storey_core_on(N, storey)
		if (C)
			return C
	for (var/turf/N in range(HABITAT_STOREY_RADIUS, T))
		if (N.x != T.x && N.y != T.y)
			continue
		var/obj/structure/habitat_core/C = habitat_storey_core_on(N, storey)
		if (C)
			return C
	return null

/// Returns the habitat module A is in: on a habitat floor piece of its storey, or on a habitat floor turf. Null if none.
/proc/habitat_core_of(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/storey = storey_of(A)
	if (storey && habitat_storey_floor_at(T, storey))
		return habitat_storey_core_for(T, storey)
	if (istype(T, /turf/floor/habitat))
		var/turf/floor/habitat/F = T
		return F.habitat_core()
	return null

/// Returns the habitat module whose floor M stands on down the water storeys, or null.
/proc/habitat_storey_core_under(mob/M)
	if (!M || !istype(M.loft_floor, /obj/structure/loft/habitat) || QDELETED(M.loft_floor))
		return null
	return habitat_storey_core_for(get_turf(M.loft_floor), M.loft_floor.storey)

//////// Unfolding ////////

/// Returns TRUE when user may unfold a module kit on the water storeys: on the bottom of the water storeys.
/proc/habitat_storey_kit_here(mob/user)
	var/obj/structure/loft/sea_water/W = sea_storey_under(user)
	return W && sea_storey_diving_on()

/// Returns the storey a module unfolded by user goes on: the storey of the water they stand in.
/proc/habitat_storey_of_kit(mob/user)
	var/obj/structure/loft/sea_water/W = sea_storey_under(user)
	return W ? W.storey : 0

/// Returns where a module unfolded at T on storey goes: snapped to dock beside the nearest core on that storey within reach, else centred on T.
/proc/habitat_storey_site(turf/T, storey)
	var/obj/structure/habitat_core/best = null
	for (var/obj/structure/habitat_core/C in habitat_cores)
		if (QDELETED(C) || C.z != T.z || C.storey_fitting != storey || get_dist(C, T) > HABITAT_STOREY_DOCK_RANGE)
			continue
		if (!best || get_dist(C, T) < get_dist(best, T))
			best = C
	if (!best)
		return T
	var/dx = T.x - best.x
	var/dy = T.y - best.y
	if (!dx && !dy)
		return null
	var/dir = abs(dx) >= abs(dy) ? (dx > 0 ? EAST : WEST) : (dy > 0 ? NORTH : SOUTH)
	var/turf/site = get_turf(best)
	for (var/i in 1 to habitat_module_pitch())
		site = get_step(site, dir)
		if (!site)
			return null
	return site

/// Returns TRUE when T's piece of storey is the hull or a hatch of a module already there.
/proc/habitat_storey_shared_hull(turf/T, storey)
	return habitat_storey_wall_at(T, storey) || (habitat_storey_floor_at(T, storey) && habitat_storey_hatch_at(T, storey))

/// Returns why a module can't unfold around centre on storey for user, or null.
/proc/habitat_storey_refusal(turf/centre, storey, mob/user)
	if (!centre || !storey)
		return "There is no room for a module there."
	var/r = HABITAT_STOREY_RADIUS
	if (centre.x - r < 1 || centre.y - r < 1 || centre.x + r > world.maxx || centre.y + r > world.maxy)
		return "The module would not fit here."
	if (habitat_storey_core_on(centre, storey))
		return "A module already stands here."
	for (var/turf/T in block(locate(centre.x - r, centre.y - r, centre.z), locate(centre.x + r, centre.y + r, centre.z)))
		var/on_ring = abs(T.x - centre.x) == r || abs(T.y - centre.y) == r
		if (on_ring && habitat_storey_shared_hull(T, storey))
			continue
		if (!sea_storey_is_water(T, storey))
			return "The water does not reach [T.x],[T.y] at this depth: rock or the bottom is in the way."
		var/obj/structure/loft/here = loft_at(T, storey)
		if (here && !istype(here, /obj/structure/loft/sea_water))
			return "Something is in the way at [T.x],[T.y]."
		if (rock_face_at(T, storey) || sea_dived_holds_storey(T, storey))
			return "Something is in the way at [T.x],[T.y]."
		for (var/atom/movable/A in T) // any storey: the storey is checked below
			if (A == user || storey_of(A) != storey)
				continue
			if (istype(A, /obj/structure/loft/sea_water))
				continue
			if (A.density || istype(A, /obj/structure/habitat_core) || istype(A, /mob/living))
				return "Something is in the way at [T.x],[T.y]."
		if (on_ring && user && get_turf(user) == T)
			return "Stand where the module's floor will be, not on its hull."
	return null

/// Builds a habitat module of kind around centre on storey: floor and hull pieces, a core, hatches and furniture as fittings of that storey. Returns the core.
/proc/habitat_storey_unfold(turf/centre, storey, kind, core_type = /obj/structure/habitat_core, outer_dir = SOUTH, furnish = TRUE, mob/builder, floor_type = /obj/structure/loft/habitat, wall_type = /obj/structure/loft/wall/habitat)
	var/r = HABITAT_STOREY_RADIUS
	var/z = centre.z
	var/pitch = habitat_module_pitch()
	var/list/docked_dirs = list()
	for (var/dir in cardinal)
		var/turf/far = centre
		for (var/i in 1 to pitch)
			far = far ? get_step(far, dir) : null
		if (far && habitat_storey_core_on(far, storey))
			docked_dirs += dir
	var/list/before = list()
	for (var/turf/T in block(locate(centre.x - r, centre.y - r, z), locate(centre.x + r, centre.y + r, z)))
		var/on_ring = abs(T.x - centre.x) == r || abs(T.y - centre.y) == r
		if (on_ring && habitat_storey_shared_hull(T, storey))
			continue
		var/obj/structure/loft/P = on_ring ? new wall_type(T) : new floor_type(T)
		P.habitat_piece_on(storey)
		// The water there is shut out: whoever swam in it stands on the new floor.
		var/obj/structure/loft/sea_water/W = null
		for (var/obj/structure/loft/sea_water/old in T)
			if (old.storey == storey && !QDELETED(old))
				W = old
		if (W)
			for (var/mob/living/human/M in T) // any storey: their floor is checked below
				if (M.loft_floor == W)
					M.sea_storey_move(P)
					M.free_diving = FALSE
			qdel(W)
		if (!on_ring)
			for (var/atom/movable/A in T) // any storey: what was there before is told from what came
				before[A] = TRUE
	// A hatch in the middle of each shared wall.
	for (var/dir in docked_dirs)
		habitat_storey_place_hatch(get_step(get_step(centre, dir), dir), storey, floor_type)
	var/obj/structure/habitat_core/C = new core_type(centre)
	C.storey_fitting_put(storey)
	C.kind = kind
	C.name = "[kind] core"
	// A deck of an orbital station or spacecraft is no water storey (space/orbit_decks.dm).
	C.sea_zone = orbit_world() ? 0 : sea_zone_for_storey(storey)
	C.fill_fresh()
	if (kind == "airlock")
		var/outer = length(docked_dirs) ? turn(docked_dirs[1], 180) : outer_dir
		if (!(outer in cardinal))
			outer = SOUTH
		habitat_storey_place_hatch(get_step(get_step(centre, outer), outer), storey, floor_type)
	if (furnish)
		habitat_furnish(C, kind, builder)
		// What it brought stands on its storey.
		for (var/turf/T in C.interior())
			for (var/obj/O in T) // any storey: what was there before is told from what came
				if (!before[O] && O != C && !O.storey_fitting && (istype(O, /obj/structure) || istype(O, /obj/machinery)) && !istype(O, /obj/structure/loft))
					O.storey_fitting_put(storey)
	return C

/// Unfolds this kit around user on the storey of the water they stand in, docking to a module beside it. Returns the core, or null.
/obj/item/habitat_kit/proc/storey_unfold(mob/user)
	var/storey = habitat_storey_of_kit(user)
	var/turf/centre = habitat_storey_site(get_turf(user), storey)
	var/why = habitat_storey_refusal(centre, storey, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	to_chat(user, SPAN_NOTICE("You start unfolding \the [src] on the bottom..."))
	if (!do_after(user, 100, user))
		return null
	// The wait slept: check again.
	if (!habitat_storey_kit_here(user) || habitat_storey_of_kit(user) != storey)
		return null
	centre = habitat_storey_site(get_turf(user), storey)
	why = habitat_storey_refusal(centre, storey, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	var/obj/structure/habitat_core/C = habitat_storey_unfold(centre, storey, kind, core_type, user.dir, builder = user)
	if (!C)
		return null
	log_game("Habitat: [key_name(user)] unfolded a [kind] module at [C.x],[C.y],[C.z] storey [storey].")
	user.visible_message(SPAN_NOTICE("[user] unfolds \a [kind] module."))
	qdel(src)
	return C

/// Makes the hull piece of storey on T a hatch: a floor piece with a habitat hatch fitted on it.
/proc/habitat_storey_place_hatch(turf/T, storey, floor_type = /obj/structure/loft/habitat)
	if (!T || habitat_storey_hatch_at(T, storey))
		return
	var/obj/structure/loft/wall/habitat/W = habitat_storey_wall_at(T, storey)
	if (W)
		qdel(W)
	var/obj/structure/loft/habitat/F = habitat_storey_floor_at(T, storey)
	if (!F)
		F = new floor_type(T)
		F.habitat_piece_on(storey)
	var/obj/structure/simple_door/habitat_hatch/H = new(T)
	H.storey_fitting_put(storey)

//////// Founding from the seabed works office ////////

/// Returns the storey a base of plan D centred on centre stands on: the shallowest bottom under any of its tiles, or 0 when one has no water under it.
/proc/seabase_storey_for(datum/seabase_plan/D, turf/centre)
	. = null
	for (var/at in D.cells)
		var/list/xy = splittext(at, ",")
		var/turf/C = station_plan_turf(centre, text2num(xy[1]), text2num(xy[2]))
		if (!C)
			return 0
		for (var/turf/S in range(HABITAT_STOREY_RADIUS, C))
			var/bed = sea_seabed_storey(S)
			if (!bed)
				return 0
			. = isnull(.) ? bed : max(., bed)
	return . || 0

/// Returns why plan D cannot be founded centred under the buoy at centre on storey, or null.
/proc/seabase_storey_site_refusal(datum/seabase_plan/D, turf/centre, storey)
	if (!D || length(D.problems()))
		return "The base plan cannot be built as drawn."
	if (!storey)
		return "Some of the base would stand where there is no deep water under the buoy."
	var/zone = sea_zone_for_storey(storey)
	if (zone > D.hull_rating)
		return "The bottom under the buoy lies in [sea_zone_name(zone)], deeper than her hull is built for ([sea_zone_name(D.hull_rating)]). Move the buoy or raise her hull rating."
	for (var/at in D.cells)
		var/list/xy = splittext(at, ",")
		var/turf/C = station_plan_turf(centre, text2num(xy[1]), text2num(xy[2]))
		if (!C)
			return "The base would run off the edge of the sea."
		var/why = habitat_storey_refusal(C, storey, null)
		if (why)
			return "Her [seabase_plan_pieces()[D.cells[at]]["name"]] cannot stand there: [why]"
	return null

/// Founds plan D centred under the buoy at centre, on the storey of the shallowest bottom under it. Returns the command core, or why not (nothing is built then).
/proc/seabase_storey_found(datum/seabase_plan/D, turf/centre, mob/builder)
	var/storey = seabase_storey_for(D, centre)
	var/reason = seabase_storey_site_refusal(D, centre, storey)
	if (reason)
		return reason
	var/obj/structure/habitat_core/command = null
	// Nearest the command module first, so each docks to those built.
	for (var/at in D.hops())
		var/list/xy = splittext(at, ",")
		var/list/P = seabase_plan_pieces()[D.cells[at]]
		var/turf/T = station_plan_turf(centre, text2num(xy[1]), text2num(xy[2]))
		var/obj/structure/habitat_core/C = habitat_storey_unfold(T, storey, P["kind"], P["core"], D.outer_dir(at) || SOUTH, D.cells[at] != "C", builder)
		C.hull_rating = D.hull_rating
		if (D.cells[at] == "C")
			command = C
	// Its machines and cable stand on its storey.
	var/list/before = list()
	for (var/turf/T in command.interior())
		for (var/atom/movable/A in T) // any storey: compares the tile before and after building
			before[A] = TRUE
	seabase_fit_command(command, builder)
	for (var/turf/T in command.interior())
		for (var/obj/O in T) // any storey: the storey is checked below
			if (before[O] || O.storey_fitting || istype(O, /obj/structure/loft))
				continue
			if (istype(O, /obj/structure) || istype(O, /obj/machinery))
				O.storey_fitting_put(storey)
			else if (istype(O, /obj/item))
				var/obj/item/I = O
				I.loft_item_put_up(storey)
	return command

//////// Living in it ////////

/// Slows people on the module's floor pieces while it is flooded past wading depth.
/proc/habitat_storey_wading(obj/structure/habitat_core/C, wading)
	for (var/turf/T in C.interior())
		var/obj/structure/loft/habitat/F = habitat_storey_floor_at(T, C.storey_fitting)
		if (F)
			F.step_slowdown = wading ? 2 : initial(F.step_slowdown)

/// Returns a free tile of open water at the core's storey at range r around it, for a diver leaving its moon pool, or null.
/proc/habitat_storey_dive_exit(obj/structure/habitat_core/C, r)
	var/storey = C.storey_fitting
	for (var/turf/T in block(locate(max(1, C.x - r), max(1, C.y - r), C.z), locate(min(world.maxx, C.x + r), min(world.maxy, C.y + r), C.z)))
		if (max(abs(T.x - C.x), abs(T.y - C.y)) != r || !sea_storey_is_water(T, storey))
			continue
		var/obj/structure/loft/here = loft_at(T, storey)
		if (here && !istype(here, /obj/structure/loft/sea_water))
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in T) // any storey: the storey is checked below
			if (A.density && storey_of(A) == storey)
				blocked = TRUE
				break
		if (!blocked)
			return T
	return null

/// Returns a free floor tile inside the module for a diver coming up through its moon pool, or null.
/proc/habitat_storey_dive_entry(obj/structure/habitat_core/C)
	for (var/turf/T in C.interior())
		if (T == get_turf(C) || !habitat_storey_floor_at(T, C.storey_fitting))
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in T) // any storey: the storey is checked below
			if (A.density && storey_of(A) == C.storey_fitting)
				blocked = TRUE
				break
		if (!blocked)
			return T
	return null

/// Puts H, leaving the moon pool of C, in the water at out on its storey.
/proc/habitat_storey_swim_out(obj/structure/habitat_core/C, mob/living/human/H, turf/out)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(out, C.storey_fitting)
	if (!W)
		return FALSE
	H.forceMove(out)
	H.sea_storey_move(W)
	H.free_diving = !H.seabed_diving_rating()
	H.visible_message(SPAN_NOTICE("[H] swims out from under the module."))
	return TRUE

/// Puts H, coming up through the moon pool of C, on the module's floor. Returns TRUE once inside.
/proc/habitat_storey_swim_in(obj/structure/habitat_core/C, mob/living/human/H)
	var/turf/in_tile = habitat_storey_dive_entry(C)
	var/obj/structure/loft/habitat/F = habitat_storey_floor_at(in_tile, C.storey_fitting)
	if (!F)
		return FALSE
	H.forceMove(in_tile)
	H.sea_storey_move(F)
	H.free_diving = FALSE
	H.visible_message(SPAN_NOTICE("[H] surfaces in the moon pool."))
	return TRUE

/// Returns the moon pool module whose hull piece is W, when diver H beside it in the water may come up through its pool; else null.
/proc/habitat_storey_pool_beside(obj/structure/loft/wall/habitat/W, mob/living/human/H)
	var/obj/structure/loft/sea_water/on = sea_storey_under(H)
	if (!on || on.storey != W.storey || get_dist(H, W) > 1 || !H.can_walk_seabed())
		return null
	var/turf/T = get_turf(W)
	for (var/obj/structure/habitat_core/moon_pool/P in range(HABITAT_STOREY_RADIUS, T))
		if (!QDELETED(P) && P.storey_fitting == W.storey && max(abs(P.x - T.x), abs(P.y - T.y)) == HABITAT_STOREY_RADIUS && P.submerged())
			return P
	return null

// A diver outside a moon pool module comes up through its pool by working its hull.
/obj/structure/loft/wall/habitat/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	var/obj/structure/habitat_core/moon_pool/P = istype(H) ? habitat_storey_pool_beside(src, H) : null
	if (!P)
		return ..()
	if (!habitat_storey_dive_entry(P))
		to_chat(H, SPAN_WARNING("The moon pool is blocked from above."))
		return
	to_chat(H, SPAN_NOTICE("You swim under the module and up into its moon pool..."))
	if (!do_after(H, 3 SECONDS, src))
		return
	if (habitat_storey_pool_beside(src, H) == P)
		habitat_storey_swim_in(P, H)

//////// Docking a dived submarine ////////

// A submarine dived on the water storeys (naval/hull_sea_storeys.dm) docks
// where a watertight door on the edge of her main deck stands against a
// module's hatch, with her main deck on the module's storey. The collar is
// sealed as hull_docking.dm describes, and her crew step
// through it while the door and the hatch are both open.

/// Returns the module down the water storeys whose hatch on N meets the watertight door of her own storey on T, while she lies dived with that deck on the module's storey; else null.
/proc/hull_dock_module_storey(turf/T, turf/N, storey = 0)
	var/datum/hull_ledger/L = sea_dived_ledger_at(T)
	if (!L || !N || L.craft.body.contains(N))
		return null
	var/S = L.dive_storey + storey
	if (!habitat_storey_hatch_at(N, S))
		return null
	var/found = FALSE
	for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D in T) // any storey: the storey is checked below
		if (!QDELETED(D) && D.loc == T && D.storey_fitting == storey)
			found = TRUE
			break
	if (!found)
		return null
	var/obj/structure/habitat_core/C = habitat_storey_core_for(N, S)
	if (!C || QDELETED(C) || !C.submerged() || C.flooded())
		return null
	return C

/// Returns the open door and hatch of the collar between her deck tile T and the module's hatch tile N on storey S: list(door, hatch), or null when either is shut or missing.
/proc/habitat_storey_collar_open(turf/T, turf/N, S)
	var/obj/structure/simple_door/habitat_hatch/H = habitat_storey_hatch_at(N, S)
	if (!H || H.density)
		return null
	for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D in T) // any storey: the storey is checked below
		if (!QDELETED(D) && D.loc == T && !D.storey_fitting)
			return D.density ? null : list(D, H)
	return null

/// Steps this human through a docking collar from here to dest: off a module's hatch onto a dived submarine's main deck, or back. Returns TRUE once across.
/mob/living/human/proc/habitat_storey_dock_cross(turf/here, turf/dest)
	if (!here || !dest || !sea_storey_diving_on())
		return FALSE
	// From the module's hatch onto her deck.
	if (istype(loft_floor, /obj/structure/loft/habitat) && !aloft_in)
		var/S = loft_floor.storey
		var/datum/hull_ledger/L = sea_dived_ledger_at(dest)
		if (!L || L.dive_storey != S || !hull_dock_module_storey(dest, here, 0) || !habitat_storey_collar_open(dest, here, S))
			return FALSE
		loft_leave(null, "moved")
		forceMove(dest)
		aloft_mark(src, L.craft)
		to_chat(src, SPAN_NOTICE("You step through the docking collar aboard the [L.craft.name]."))
		return TRUE
	// Off her main deck into the module.
	var/datum/craft/K = aloft_in
	if (loft_floor || !istype(K) || !K.ledger || !K.sea_dived() || !K.body.contains(here) || K.body.contains(dest))
		return FALSE
	var/S = K.ledger.dive_storey
	if (!hull_dock_module_storey(here, dest, 0) || !habitat_storey_collar_open(here, dest, S))
		return FALSE
	var/obj/structure/loft/habitat/F = habitat_storey_floor_at(dest, S)
	if (!F)
		return FALSE
	aloft_unmark(src)
	forceMove(dest)
	loft_board(F)
	to_chat(src, SPAN_NOTICE("You step through the docking collar into the module."))
	return TRUE

/// Returns TRUE when a piece of a seabed base stands on T on a storey from top down to bottom: a submarine there would run into it.
/proc/habitat_storey_in_way(turf/T, top, bottom)
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey <= top && L.storey >= bottom && (istype(L, /obj/structure/loft/habitat) || istype(L, /obj/structure/loft/wall/habitat)))
			return TRUE
	return FALSE

#undef HABITAT_STOREY_RADIUS
#undef HABITAT_STOREY_DOCK_RANGE
