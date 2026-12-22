// ============================================================
// Submarines on the water storeys (ocean depths slice 3a;
// docs/rock-storeys.md, "Submarines on the water storeys")
// ------------------------------------------------------------
// On a land with storey diving (sea_storey_diving_on, storey_sea_diving.dm)
// a commissioned hull built to dive (hull_diving.dm) goes down the water
// storeys of the sea under her (storey_sea_columns.dm). She stays on her
// level, as an airship stays on hers in the sky storey (air_hull_sky.dm):
//
// - Diving takes her to periscope depth, one storey down. From the diving
//   station she goes deeper a storey at a time, rises, or surfaces. She goes
//   no deeper than her hull is rated for, and her lowest deck keeps off the
//   bottom of every tile under her.
// - Everything on her decks is marked aboard (aloft_in, as aboard an aircraft
//   or airship) and stands on SEA_DIVED_STOREY: apart from swimmers, divers
//   and ships on the surface, out of their reach and they out of hers.
// - What is aboard is drawn at the hide level of her storey: nobody on the
//   surface sees her, her crew see all of her, and a diver down at her depth
//   sees her go by.
// - She makes way under the surface on her motors, under ice and past
//   nobody: a ship over her, or anyone in the water over her
//   deck, is in her way, and nobody swims onto the water over her.
// - Her compartments, air bank, breathing and wet engines keep the rules of a
//   dived hull; the water's depth zone is her storey's (sea_zone_for_storey).
// - Too much water in her and she settles on the bottom; pumped out, she holds
//   her trim again where she lies.
// - A ship that founders on the surface over deep water goes down the same
//   way with everything aboard and lies on the bottom as a wreck. Patched and
//   pumped out, a wreck with no ballast to trim on lifts a storey at a time and
//   breaks the surface where the water over her is open.
// - She is saved with her storey, and what is on her decks goes back aboard
//   once the save is in.
// ============================================================

// Tunings of a dive down the water storeys (the founder fill mirrors hull_diving.dm's).
#define HULL_DIVE_FOUNDER_FILL_SEA 0.80
#define HULL_AIR_BANK_POWERED_SEA 5 // air a second her powered air plant makes: more than eight crew breathe
#define HULL_REFLOAT_FILL_SEA 0.40

// Submarines dived on the water storeys (made when the first dives).
var/global/list/sea_dived_hulls

// Her storey while dived on the water storeys: 0 on the surface, -1 at
// periscope depth, deeper below.
/datum/hull_ledger/var/dive_storey = 0

// What M was drawn at before it went down aboard a submarine.
/atom/movable/var/tmp/sea_old_invisibility = null

/// Returns TRUE when this craft is a submarine dived on the water storeys.
/datum/craft/proc/sea_dived()
	return ledger && ledger.dive_storey < 0 && body && body.placed()

/// Returns TRUE when carrier C is a submarine dived on the water storeys (not an airship or aircraft).
/proc/sea_dived_carrier(C)
	// A frame-built submarine (ships/submarine_storeys.dm).
	if (istype(C, /obj/structure/vehicleparts/axis/ship/submarine))
		var/obj/structure/vehicleparts/axis/ship/submarine/B = C
		return B.storey_dived()
	if (!istype(C, /datum/craft) || istype(C, /datum/craft/air))
		return FALSE
	var/datum/craft/K = C
	return K.sea_dived()

/// Returns the hide level what is aboard submarine C is drawn at: her storey's.
/proc/sea_dived_hide_level(C)
	if (istype(C, /obj/structure/vehicleparts/axis/ship/submarine))
		var/obj/structure/vehicleparts/axis/ship/submarine/B = C
		return B.dive_storey < 0 ? storey_hide_level(B.dive_storey) : 0
	var/datum/craft/K = C
	return (istype(K) && K.ledger) ? storey_hide_level(K.ledger.dive_storey) : 0

/// Returns TRUE when M is aboard a submarine dived on the water storeys.
/proc/sea_dived_hidden(atom/movable/M)
	return M && M.aloft_in && sea_dived_carrier(M.aloft_in) && aloft_aboard(M)

/// Returns the level mob M sees aboard a dived submarine, or 0 when it is not aboard one.
/proc/sea_dived_see_level(mob/M)
	return sea_dived_hidden(M) ? sea_dived_hide_level(M.aloft_in) : 0

/// Returns the ledger of the submarine dived on the water storeys whose deck holds T, or null.
/proc/sea_dived_ledger_at(turf/T)
	if (!T || !length(sea_dived_hulls))
		return null
	for (var/datum/craft/C in sea_dived_hulls)
		if (C.sea_dived() && C.body.contains(T))
			return C.ledger
	return null

/// Returns TRUE when a hull's own deck floor (not sea water) lies on T at relative storey rel.
/proc/sea_hull_deck_loft(turf/T, rel)
	for (var/obj/structure/loft/P in T)
		if (P.loc == T && !QDELETED(P) && P.storey == rel && !istype(P, /obj/structure/loft/sea_water))
			return TRUE
	return FALSE

/// Returns TRUE when a dived submarine fills storey on T: from her lowest deck's storey up to her main deck's, and a roofed upper-deck room's storey on T.
/proc/sea_dived_holds_storey(turf/T, storey)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = sea_frame_sub_at(T)
	if (B && B.dive_storey == storey)
		return TRUE
	var/datum/hull_ledger/L = sea_dived_ledger_at(T)
	if (!L)
		return FALSE
	if (storey > L.dive_storey)
		// A roofed room on an upper deck, which keeps its own storey number above her main deck (hull_lockout.dm).
		// Open deck on top of her is only a floor under the water.
		var/rel = storey - L.dive_storey
		return rel < L.sea_highest_deck() && sea_hull_deck_loft(T, rel) && sea_hull_deck_loft(T, rel + 1)
	return storey >= L.dive_storey + L.sea_lowest_deck()

// ---- Drawing ----

/// Draws M, aboard a dived submarine, at the hide level of her storey.
/proc/sea_dived_draw(atom/movable/M)
	var/level = sea_dived_hide_level(M.aloft_in)
	if (isnull(M.sea_old_invisibility))
		M.sea_old_invisibility = M.invisibility
	M.invisibility = max(M.sea_old_invisibility, level)
	if (isliving(M))
		var/mob/living/W = M
		if (W.client && W.see_invisible < level)
			W.update_sight()

/// Draws M as it was before it went down aboard a submarine.
/proc/sea_dived_undraw(atom/movable/M)
	if (!isnull(M.sea_old_invisibility))
		M.invisibility = M.sea_old_invisibility
		M.sea_old_invisibility = null
	if (isliving(M))
		var/mob/living/W = M
		if (W.client)
			W.update_sight()

// Everything aboard is drawn at the one level of her storey, so her crew see
// all her decks at once: the upper deck (her old roof) would lie over her main
// deck and hide everyone on it. Each of her crew is shown only the deck they
// stand on, as on the surface (storey_sight_filter.dm): the others get blank
// pictures from loft_under_sight_update (loft_storeys.dm).
/// Returns the deck of a dived submarine A stands on, as a storey of her own: 0 her main deck, 1 the deck over it, -1 a hold under it.
/proc/sea_dived_rel_storey(atom/movable/A)
	if (istype(A, /obj/structure/loft))
		var/obj/structure/loft/P = A
		return P.storey
	if (ismob(A))
		var/mob/M = A
		return (M.loft_floor && !QDELETED(M.loft_floor)) ? M.loft_floor.storey : 0
	return isnull(A.sea_old_invisibility) ? 0 : storey_from_hide_level(A.sea_old_invisibility)

/// Returns, as an assoc list (thing = TRUE), what aboard the dived submarine viewer is on they should not see from their deck: the things of her other decks, except a lower deck where no floor of theirs covers it.
/proc/sea_dived_view_hidden(mob/viewer, turf/centre, radius)
	. = list()
	var/datum/craft/K = viewer ? viewer.aloft_in : null
	if (!K || !centre)
		return
	var/view = sea_dived_rel_storey(viewer)
	var/list/covered = view > 0 ? list() : null
	for (var/atom/movable/A in range(radius, centre))
		if (A == viewer || A.aloft_in != K || !(isobj(A) || ismob(A)))
			continue
		// Stairs are in sight from either end.
		if (istype(A, /obj/structure/loft_stairs))
			var/obj/structure/loft_stairs/S = A
			if (S.storey == view || S.from_storey == view || S.storey_fitting == view)
				continue
		var/rel = sea_dived_rel_storey(A)
		if (rel == view)
			continue
		// From her upper deck, each tile shows the highest deck at or under it: her main deck past the edge of theirs.
		if (view > 0 && isturf(A.loc))
			if (isnull(covered[A.loc]))
				covered[A.loc] = storey_view_top(A.loc, view)
			if (rel == covered[A.loc])
				continue
		.[A] = TRUE

// Under way she is drawn up to half a tile off her own tiles (vehicle_offset_hull.dm),
// and sight is worked out for the ground and for the deck on it apart, so at
// the edge of their sight her crew saw the sea's surface where her deck was
// not shown. The ground under her is drawn as nothing to them.
/// Returns, as an assoc list (turf = TRUE), the tiles of the dived submarine viewer is aboard within radius of centre, whose ground they should not see.
/proc/sea_dived_floor_hidden(mob/viewer, turf/centre, radius)
	. = list()
	var/datum/craft/K = viewer ? viewer.aloft_in : null
	if (!istype(K) || !K.body || !centre || !K.sea_dived())
		return
	for (var/turf/T in K.body.cells())
		if (T.z == centre.z && abs(T.x - centre.x) <= radius && abs(T.y - centre.y) <= radius)
			.[T] = TRUE

/// Keeps what is aboard her drawn at her storey, and lets off what is no longer on her deck.
/datum/craft/proc/sea_dived_redraw()
	if (!aloft_aboard)
		return
	if (!sea_dived())
		return
	for (var/atom/movable/M in aloft_aboard.Copy())
		if (QDELETED(M) || M.aloft_in != src)
			aloft_aboard -= M
		else if (aloft_carrier_holds(src, M))
			sea_dived_draw(M)
		else
			aloft_unmark(M)
	// Her crew's sight goes with her at once, not at their next Life tick.
	for (var/mob/living/human/H in aloft_aboard)
		if (H.client)
			H.loft_under_sight_update()
			// Her parts moved one by one: decide what they see once more, now that all of her is there.
			H.client.los_dirty = TRUE
			H.client.reconcile_geometric_los()

// ---- Going down and coming up ----

/// Marks everything on her decks aboard as she leaves the surface.
/datum/craft/proc/sea_dive_board()
	if (!sea_dived())
		return
	LAZYDISTINCTADD(sea_dived_hulls, src)
	for (var/turf/T in body.cells())
		for (var/atom/movable/M in T) // any storey: everything aboard dives with her
			if (M.loc == T && !QDELETED(M) && M.craft_cargo() && !istype(M, /atom/movable/lighting_overlay))
				aloft_mark(M, src)

/// Lets everything aboard back onto the surface as she breaks it.
/datum/craft/proc/sea_dive_disembark()
	LAZYREMOVE(sea_dived_hulls, src)
	if (!aloft_aboard)
		return
	for (var/atom/movable/M in aloft_aboard.Copy())
		if (!QDELETED(M) && M.aloft_in == src)
			aloft_unmark(M)
	aloft_aboard = null

/// Returns her lowest deck under her main deck, as a storey of her own (0 when she has none).
/datum/hull_ledger/proc/sea_lowest_deck()
	. = 0
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/turf/T in B.cells())
		for (var/obj/structure/loft/P in T)
			if (P.loc == T && !QDELETED(P) && P.storey < . && !istype(P, /obj/structure/loft/sea_water))
				. = P.storey

/// Returns why she cannot lie with her main deck on storey target, or null: a tile under her with no deep water, the bottom too near, or water deeper than her rating.
/datum/hull_ledger/proc/sea_storey_room(target)
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return "She is not afloat."
	if (sea_zone_for_storey(target) > dive_rating)
		return "That is deeper than her hull is built for. She is rated for [sea_zone_name(dive_rating)] at most."
	var/lowest = target + sea_lowest_deck()
	for (var/turf/T in B.cells())
		var/seabed = sea_seabed_storey(T)
		if (!seabed)
			return "There is no deep water under her at [T.x],[T.y]."
		if (seabed > lowest)
			return "The bottom lies [-seabed] storey\s down at [T.x],[T.y]: too near for her to go [-target] storey\s down."
		// Rock overhead a cave (storey_sea_authored.dm): her highest deck must clear it.
		var/ceiling = sea_ceiling_storey(T)
		if (ceiling && target + sea_highest_deck() >= ceiling)
			return "Rock hangs [-ceiling] storey\s down at [T.x],[T.y]: too low over her decks."
		if (target < -1 && sea_dived_holds_other(T, target, craft))
			return "Something lies in the water at [T.x],[T.y]."
	return null

/// Returns TRUE when another dived submarine fills storey on T.
/proc/sea_dived_holds_other(turf/T, storey, own)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = sea_frame_sub_at(T)
	if (B && B != own && B.dive_storey == storey)
		return TRUE
	for (var/datum/craft/C in sea_dived_hulls)
		if (C != own && C.sea_dived() && C.body.contains(T) && storey <= C.ledger.dive_storey && storey >= C.ledger.dive_storey + C.ledger.sea_lowest_deck())
			return TRUE
	return FALSE

/// Returns why she cannot dive from where she lies on the surface, or null (sea_storey_diving_on lands).
/datum/hull_ledger/proc/sea_storey_dive_refusal(list/main)
	for (var/turf/T in main)
		if (!istype(T, /turf/floor/beach/water/deep) || !sea_column_water(T))
			return "She can dive only in open deep water, clear of the shallows and the ice."
	return sea_storey_room(-1)

/// Takes her down to periscope depth, one storey under the surface. Returns null when she is down, else why not.
/datum/hull_ledger/proc/sea_storey_dive()
	// On the surface her compressors fill the bank before she goes down.
	air_bank = HULL_AIR_BANK_MAX
	craft.set_speed(VESSEL_SPEED_STOP)
	dive_storey = -1
	depth_disabled = TRUE
	dived = TRUE
	pressure_prepare_descent()
	craft.sea_dive_board()
	craft.crew_message(SPAN_NOTICE("The [craft.name] floods her ballast tanks and slips under to periscope depth. Ring ahead to make way on her motors."))
	return null

/// Returns why she cannot go a storey deeper, or null.
/datum/hull_ledger/proc/sea_deeper_refusal()
	if (!dived || !dive_storey)
		return "She is not dived."
	if (persistence_save_active() || persistence_active_operation || persistence_load_recovery_required)
		return "The world is being saved. Try again in a moment."
	return sea_storey_room(dive_storey - 1)

/// Takes her a storey deeper. Returns null when she is down, else why not.
/datum/hull_ledger/proc/sea_deeper()
	var/why = sea_deeper_refusal()
	if (why)
		return why
	dive_storey--
	craft.sea_dived_redraw()
	craft.crew_message(SPAN_NOTICE("The [craft.name] trims down. She is [-dive_storey] storey\s under the surface, in [sea_zone_name(sea_zone_for_storey(dive_storey))]."))
	return null

/// Returns where rock overhead (storey_sea_authored.dm) would meet her highest deck with her main deck on storey, or null.
/datum/hull_ledger/proc/sea_ceiling_refusal(storey)
	var/top = sea_highest_deck()
	for (var/turf/T in craft.body.cells())
		var/ceiling = sea_ceiling_storey(T)
		if (ceiling && storey + top >= ceiling)
			return "Rock lies over her at [T.x],[T.y]. Take her out from under it first."
	return null

/// Brings her a storey up, or surfaces her from periscope depth. Returns null when she rose, else why not.
/datum/hull_ledger/proc/sea_rise()
	if (!dived || !dive_storey)
		return "She is not dived."
	var/rock = sea_ceiling_refusal(dive_storey + 1)
	if (rock)
		return rock
	if (dive_storey >= -1)
		return surface()
	if (persistence_save_active() || persistence_active_operation || persistence_load_recovery_required)
		return "The world is being saved. Try again in a moment."
	if (sea_dived_holds_other_any(dive_storey + 1))
		return "Something lies in the water over her."
	dive_storey++
	craft.sea_dived_redraw()
	craft.crew_message(SPAN_NOTICE("The [craft.name] trims up. She is [-dive_storey] storey\s under the surface."))
	return null

/// Returns TRUE when another dived submarine fills storey over any tile of her.
/datum/hull_ledger/proc/sea_dived_holds_other_any(storey)
	for (var/turf/T in craft.body.cells())
		if (sea_dived_holds_other(T, storey, craft))
			return TRUE
	return FALSE

/// Returns why she cannot break the surface where she lies, or null: ice, or a ship over her.
/datum/hull_ledger/proc/sea_surface_room()
	var/rock = sea_ceiling_refusal(0)
	if (rock)
		return rock
	for (var/turf/T in craft.body.cells())
		if (istype(T, /turf/floor/beach/water/ice))
			return "Ice covers the water over her at [T.x],[T.y]."
		for (var/obj/covers/C in T)
			if (C.loc == T && C.aloft_in != craft)
				return "Something floats over her at [T.x],[T.y]."
		if (vessel_at(T))
			return "A ship lies over her at [T.x],[T.y]."
		// Only what is on the surface: a creature down in the water, such as one fastened on her, lets go as she rises.
		for (var/atom/movable/M in T) // any storey: the storey is checked below
			if (M.loc == T && M.density && M.aloft_in != craft && !istype(M, /atom/movable/lighting_overlay) && !storey_of(M))
				return "\The [M] is in the water over her at [T.x],[T.y]."
	return null

/// Brings her up from the water storeys onto the surface: everything aboard is back on the surface.
/datum/hull_ledger/proc/sea_storey_surface()
	air_bank -= blow_cost()
	craft.sea_dive_disembark()
	dive_storey = 0
	dived = FALSE
	depth_disabled = FALSE
	pressure_clear()
	craft.crew_message(SPAN_NOTICE("The [craft.name] blows her tanks and breaks the surface."))
	return null

// One ledger step while she is down on the water storeys (hull_diving.dm step_dive).
/// Advances a submarine dived on the water storeys: flooding settles her on the bottom; power refills her air bank.
/datum/hull_ledger/proc/sea_step_dive(seconds)
	if (!craft.sea_dived())
		return
	if (fill() >= HULL_DIVE_FOUNDER_FILL_SEA)
		sea_settle()
		return
	var/obj/structure/hull_dive_station/S = dive_station()
	if (S && S.has_power())
		air_bank = min(HULL_AIR_BANK_MAX, air_bank + HULL_AIR_BANK_POWERED_SEA * seconds)
	top_up_air()

/// Settles her on the bottom: too heavy with water to hold her trim.
/datum/hull_ledger/proc/sea_settle()
	dived = FALSE
	craft.set_speed(VESSEL_SPEED_STOP)
	sea_settle_down()
	craft.crew_message(SPAN_DANGER("The [craft.name] is too heavy with water to hold her trim and settles on the bottom. Patch and pump her out to trim her again."))

/// Takes her down the water storeys until the shallowest bottom under her stops her.
/datum/hull_ledger/proc/sea_settle_down()
	var/rest = null
	var/lowest = sea_lowest_deck()
	for (var/turf/T in craft.body.cells())
		var/seabed = sea_seabed_storey(T)
		if (seabed)
			rest = isnull(rest) ? seabed - lowest : max(rest, seabed - lowest)
	if (!isnull(rest) && rest < dive_storey)
		dive_storey = max(rest, -33)
	craft.sea_dived_redraw()

// A ship on the surface that founders over deep water (hull_depth.dm step_hull_depth).
/// Sends a foundering hull down the water storeys to lie on the bottom as a wreck, with everything aboard. Returns TRUE when she went down.
/datum/hull_ledger/proc/sea_storey_founder()
	if (!sea_storey_diving_on() || dive_storey || !craft || !craft.body)
		return FALSE
	// Over the shallows or the ice she stays waterlogged where she is.
	for (var/turf/T in craft.body.cells())
		if (!istype(T, /turf/floor/beach/water/deep) || !sea_column_water(T))
			return FALSE
	dived = FALSE
	dive_storey = -1
	craft.set_speed(VESSEL_SPEED_STOP)
	pressure_prepare_descent()
	craft.sea_dive_board()
	sea_settle_down()
	step_waterlogged_engines()
	craft.crew_message(SPAN_DANGER("The [craft.name] goes down with everything still aboard and settles on the bottom, [-dive_storey] storey\s down."))
	return TRUE

/// Lifts a wreck that is pumped out a storey toward the surface, and lets her break it where the water over her is open. Returns TRUE.
/datum/hull_ledger/proc/sea_wreck_rise()
	if (sea_ceiling_refusal(dive_storey + 1))
		return TRUE // pinned under the rock where she lies
	if (dive_storey < -1)
		dive_storey++
		craft.sea_dived_redraw()
		craft.crew_message(SPAN_NOTICE("The [craft.name] lifts from the bottom. She is [-dive_storey] storey\s under the surface."))
		return TRUE
	if (sea_surface_room())
		return TRUE
	craft.sea_dive_disembark()
	dive_storey = 0
	dived = FALSE
	depth_disabled = FALSE
	pressure_clear()
	craft.crew_message(SPAN_NOTICE("The [craft.name] breaks the surface. Check her machinery before making way."))
	return TRUE

// A foundered submarine on the water storeys (hull_depth.dm step_hull_depth).
/// Advances a submarine lying on the bottom of the water storeys: pumped out, she holds her trim again. Returns TRUE when this handled her.
/datum/hull_ledger/proc/sea_step_sunk()
	if (!dive_storey)
		return FALSE
	if (!craft.sea_dived())
		return TRUE
	if (!holes && fill() < HULL_REFLOAT_FILL_SEA)
		// A wreck with no ballast to trim on comes up as she is pumped out.
		if (!submersible())
			return sea_wreck_rise()
		dived = TRUE
		craft.crew_message(SPAN_NOTICE("The [craft.name] is light enough to hold her trim again. Blow her tanks to surface."))
	return TRUE

// ---- Making way ----

// Why a submarine on the water storeys cannot take tile D, or null (craft/built_body.dm tile_refusal).
/// Returns the reason tile D cannot take her under the water, or null.
/datum/hull_ledger/proc/sea_dived_tile_refusal(turf/D)
	var/seabed = sea_seabed_storey(D)
	if (!seabed)
		return "no deep water for her at [D.x],[D.y]"
	if (seabed > dive_storey + sea_lowest_deck())
		return "the bottom rising under her at [D.x],[D.y]"
	// Rock overhead a cave (storey_sea_authored.dm).
	var/ceiling = sea_ceiling_storey(D)
	if (ceiling && dive_storey + sea_highest_deck() >= ceiling)
		return "rock overhead at [D.x],[D.y]"
	if (sea_dived_holds_other(D, dive_storey, craft))
		return "something in the water at [D.x],[D.y]"
	if (habitat_storey_in_way(D, dive_storey, dive_storey + sea_lowest_deck()))
		return "a seabed base at [D.x],[D.y]"
	if (vessel_at(D) || (craft_holding(D) && craft_holding(D) != craft))
		return "a ship over her at [D.x],[D.y]"
	// Swimmers over her and divers down at her depth are in her way.
	var/lowest = dive_storey + sea_lowest_deck()
	for (var/atom/movable/M in D) // any storey: the storey is checked below
		if (M.loc == D && M.density && M.aloft_in != craft && !istype(M, /atom/movable/lighting_overlay) && !sea_wildlife_in_water(M, D) && storey_of(M) >= lowest && (!ceiling || storey_of(M) < ceiling))
			return "[M.name] in the water at [D.x],[D.y]"
	return null

/// Returns TRUE when mover may not come onto water tile T: the deck of a dived submarine lies under it, and mover swims at her depth or over her.
/proc/sea_dived_blocks(turf/T, atom/movable/mover)
	if (!length(sea_dived_hulls) || !mover || istype(mover, /obj/item/projectile) || (!ismob(mover) && !mover.density))
		return FALSE
	var/obj/structure/vehicleparts/axis/ship/submarine/B = sea_frame_sub_at(T)
	if (B)
		return mover.aloft_in != B && storey_of(mover) >= B.dive_storey
	var/datum/hull_ledger/L = sea_dived_ledger_at(T)
	return L && mover.aloft_in != L.craft && storey_of(mover) >= L.dive_storey + L.sea_lowest_deck()

/// Returns TRUE when A stands on another tile and only lies over T because the vessel carrying it is drawn off her tiles: it is not in the way on T.
/proc/aloft_overhang(atom/movable/A, turf/T)
	return A.loc != T && A.bound_width <= world.icon_size && A.bound_height <= world.icon_size

// The crew walk about her decks; the step that would take them off is refused
// (mob_movement.dm, aloft_step).
/// Steps this human aboard a dived submarine one tile in direct across her deck. Returns TRUE when they moved.
/mob/living/human/proc/sea_dived_step(direct)
	var/datum/craft/C = aloft_in
	var/turf/here = get_turf(src)
	var/turf/dest = get_step(here, direct)
	dir = direct
	if (!istype(C) || !C.body || !dest)
		return FALSE
	if (!C.body.contains(dest))
		// Through a docking collar into a seabed base (multiz/storey_sea_habitats.dm).
		if (habitat_storey_dock_cross(here, dest))
			return TRUE
		// Out of a hull lying on the bottom into the water (storey_sea_works.dm).
		if (sea_wreck_cross(here, dest))
			return TRUE
		// Out through an open lock-out door into the water (hull_lockout.dm).
		if (sea_lockout_cross(here, dest))
			return TRUE
		to_chat(src, SPAN_WARNING("The sea presses on her hull all round. Surface her to go out on deck."))
		return FALSE
	for (var/atom/movable/O in here) // any storey: aloft_in picks who rides
		if (O != src && O.aloft_in == C && (O.flags & ON_BORDER) && !aloft_overhang(O, here) && !O.CheckExit(src, dest))
			return FALSE
	for (var/atom/movable/O in dest) // any storey: aloft_in picks who rides
		if (O != src && O.density && O.aloft_in == C && !aloft_overhang(O, dest) && !O.CanPass(src, here, 1.5))
			return FALSE
	forceMove(dest)
	step_x = 0
	step_y = 0
	aloft_draw(src)
	return TRUE

// ---- Saved ----

/// Adds her storey on the water storeys to the saved ledger list L.
/datum/hull_ledger/proc/sea_dive_to_list(list/L)
	if (dive_storey)
		L["dive_storey"] = dive_storey

/// Restores her storey on the water storeys from a saved ledger, and puts what is on her decks back aboard once the save is in.
/datum/hull_ledger/proc/sea_dive_from_list(list/state)
	dive_storey = (depth_disabled && isnum(state["dive_storey"])) ? clamp(round(state["dive_storey"]), -33, -1) : 0
	if (dive_storey && craft)
		addtimer(CALLBACK(craft, TYPE_PROC_REF(/datum/craft, sea_dive_board)), 1)

#undef HULL_DIVE_FOUNDER_FILL_SEA
#undef HULL_AIR_BANK_POWERED_SEA
#undef HULL_REFLOAT_FILL_SEA
