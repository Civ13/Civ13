// ============================================================
// Frame-built submarines on the water storeys (ocean depths slice 3b;
// docs/rock-storeys.md, "Submarines on the water storeys")
// ------------------------------------------------------------
// On a land with storey diving (sea_storey_diving_on, storey_sea_diving.dm)
// the Scout and the Explorer (submarine.dm) dive down the water storeys under
// her (storey_sea_columns.dm) and stay on their level, as a built hull does
// (naval/hull_sea_storeys.dm):
//
// - Dive takes her to periscope depth (dive_storey -1); Deeper and Rise at the
//   ballast station go a storey at a time, Surface brings her up from
//   periscope depth.
// - Her frames and everything aboard are marked aboard her (aloft_in, the
//   carrier code of aircraft_surface_flight.dm) and drawn at her storey's hide
//   level, apart from swimmers, divers and the surface.
// - She makes way on her motors over water whose bottom is below her, under
//   ice, as deep as her hull is rated; nothing on the tiles under her is hit,
//   crushed or carried (moves_apart). A dived hull or another boat at her
//   storey is in her way; nobody swims onto the water over her.
// - The periscope looks at the surface straight above her; divers leave and
//   board through her lock-out hatches onto her storey's water.
// - She saves her storey; on load what is on her frames goes back aboard.
// ============================================================

/obj/structure/vehicleparts/axis/ship/submarine
	// Her storey down the water storeys: 0 on the surface.
	var/dive_storey = 0
	// Her frames and everything on them while she is down the water storeys.
	var/tmp/list/aloft_aboard = null

/// Returns TRUE when she is dived down the water storeys.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_dived()
	return submerged && dive_storey < 0 && !QDELETED(src)

/obj/structure/vehicleparts/axis/ship/submarine/moves_apart()
	return storey_dived()

// Only what is aboard her rides with her down the water storeys.
/obj/structure/vehicleparts/axis/ship/submarine/add_transporting(trigger_mines = TRUE)
	. = ..()
	if (!storey_dived())
		return
	for (var/atom/movable/M in transporting.Copy())
		if (M.aloft_in != src)
			transporting -= M
	return transporting.len

/// Returns the frame-built submarine down the water storeys whose frame is on T, or null.
/proc/sea_frame_sub_at(turf/T)
	if (!T || !length(sea_dived_hulls))
		return null
	for (var/obj/structure/vehicleparts/frame/F in T)
		var/obj/structure/vehicleparts/axis/ship/submarine/B = F.axis
		if (istype(B) && B.storey_dived())
			return B
	return null

/// Returns why she cannot lie on storey over every one of her frames, or null. from_surface: she is diving, so the water must be open over her.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_room(storey, from_surface = FALSE)
	if (sea_zone_for_storey(storey) > hull_rating)
		return "The water there is deeper than her hull is built for."
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		if (!T)
			return "the edge of the world"
		if (from_surface && (!istype(T, /turf/floor/beach/water/deep) || istype(T, /turf/floor/beach/water/ice)))
			return "The water is not deep and open enough here."
		if (!sea_storey_is_water(T, storey))
			var/seabed = sea_seabed_storey(T)
			return seabed ? "The bottom lies [-seabed] storey\s down at [T.x],[T.y]." : "The water is not deep enough at [T.x],[T.y]."
		if (sea_dived_holds_other(T, storey, src))
			return "Something lies in the water at [T.x],[T.y]."
	return null

/// Returns why she cannot dive or surface down the water storeys, or null.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_depth_refusal(diving)
	if (diving)
		var/why = storey_room(-1, TRUE)
		return why ? "The boat can't dive here: [why]" : null
	if (dive_storey < -1)
		return "Bring her up to periscope depth first."
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		if (!T)
			continue
		if (istype(T, /turf/floor/beach/water/ice) && !(storey_locate_at(/obj/structure/ice_hole, T, 0)))
			return "The boat can't surface here: ice covers the water over her."
		if (vessel_at(T) || craft_holding(T))
			return "The boat can't surface here: a ship lies over her."
		for (var/atom/movable/A in T) // any storey: the storey is checked below
			if (A.loc == T && A.density && A.aloft_in != src && !storey_of(A) && !istype(A, /atom/movable/lighting_overlay))
				return "The boat can't surface here: [A] is above."
	return null

/// Takes her down to periscope depth or up to the surface, staying on her level.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_change_depth(diving)
	if (diving)
		dive_storey = -1
		submerged = TRUE
		storey_board()
	else
		storey_disembark()
		dive_storey = 0
		submerged = FALSE

/// Marks her frames and everything on them aboard her.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_board()
	if (!storey_dived())
		return
	LAZYDISTINCTADD(sea_dived_hulls, src)
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		for (var/atom/movable/M in T) // any storey: the storey is checked in the loop
			if (M.loc == T && !QDELETED(M) && M != src && !istype(M, /atom/movable/lighting_overlay) && (M.craft_cargo() || istype(M, /obj/structure/vehicleparts)))
				aloft_mark(M, src)
	for (var/atom/movable/M in transporting)
		if (!QDELETED(M) && isturf(M.loc) && !M.aloft_in)
			aloft_mark(M, src)

/// Lets her frames and everything aboard back onto the surface.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_disembark()
	LAZYREMOVE(sea_dived_hulls, src)
	if (!aloft_aboard)
		return
	for (var/atom/movable/M in aloft_aboard.Copy())
		if (!QDELETED(M) && M.aloft_in == src)
			aloft_unmark(M)
	aloft_aboard = null

/// Keeps what is aboard drawn at her storey.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_redraw()
	if (!aloft_aboard || !storey_dived())
		return
	for (var/atom/movable/M in aloft_aboard.Copy())
		if (QDELETED(M) || M.aloft_in != src)
			aloft_aboard -= M
		else if (aloft_carrier_holds(src, M))
			sea_dived_draw(M)
		else
			aloft_unmark(M)

/// Returns why she cannot make way onto T down the water storeys, or null.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_step_refusal(turf/T)
	if (!T)
		return "the edge of the world"
	if (!sea_storey_is_water(T, dive_storey))
		return "the bottom rising"
	if (sea_dived_holds_other(T, dive_storey, src))
		return "something in the water"
	return null

/// Has user trim her a storey deeper (dir -1) or up (dir 1); up from periscope depth surfaces her. Returns FALSE when she cannot.
/obj/structure/vehicleparts/axis/ship/submarine/proc/storey_trim(mob/user, dir)
	if (!storey_dived())
		to_chat(user, SPAN_WARNING("She is not down the water storeys."))
		return FALSE
	if (dir > 0 && dive_storey >= -1)
		return order_depth(user, FALSE)
	if (moving)
		to_chat(user, SPAN_WARNING("Bring the boat to a stop first."))
		return FALSE
	var/target = dive_storey + (dir > 0 ? 1 : -1)
	var/why = storey_room(target)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	dive_storey = target
	storey_redraw()
	crew_message(SPAN_NOTICE("[user] trims the ballast: [src] is [-dive_storey] storey\s under the surface, in [sea_zone_name(sea_zone_for_storey(dive_storey))]."))
	return TRUE

// Loaded dived down the water storeys: what is on her frames goes back aboard once the save is in.
/obj/structure/vehicleparts/axis/ship/submarine/after_load()
	. = ..()
	if (dive_storey < 0)
		if (!submerged)
			dive_storey = 0
		else
			addtimer(CALLBACK(src, PROC_REF(storey_board)), 1)

//////// Her lock-out hatch onto her water storey (seabed.dm) ////////

/// Returns the open water beside the hatch at her storey, or null.
/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/proc/storey_lockout_exit()
	var/obj/structure/vehicleparts/axis/ship/submarine/B = boat()
	var/turf/here = get_turf(src)
	if (!B || !here)
		return null
	var/storey = B.dive_storey
	for (var/d in cardinal)
		var/turf/N = get_step(here, d)
		if (!N || !sea_storey_is_water(N, storey) || sea_frame_sub_at(N) || sea_dived_holds_storey(N, storey))
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in N) // any storey: the storey is checked below
			if (A.density && storey_of(A) == storey)
				blocked = TRUE
				break
		if (!blocked)
			return N
	return null

/// Returns why a free ascent from her storey is impossible at exit, or null.
/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/proc/storey_escape_refusal(turf/exit)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = boat()
	if (sea_zone_for_storey(B.dive_storey) > SEA_ZONE_OPEN)
		return "The boat lies too deep for a free ascent: the sea would kill you on the way up. Wait for rescue, or go out in a suit built for this depth."
	if (sea_storey_iced_over(exit))
		return "Ice closes the water over the hatch."
	if (exit.iscovered())
		return "Something floats on the water above the hatch."
	return null

/// Puts sealed diver user out of the hatch onto her storey at exit. Returns TRUE once out.
/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/proc/storey_lock_out(mob/living/human/user, turf/exit)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = boat()
	var/obj/structure/loft/sea_water/W = sea_storey_piece(exit, B.dive_storey)
	if (!W)
		return FALSE
	if (user.aloft_in)
		aloft_unmark(user)
	user.forceMove(exit)
	user.loft_board(W)
	user.free_diving = FALSE
	to_chat(user, SPAN_NOTICE("The outer hatch swings open and you swim out into the dark water beside her."))
	user.sea_storey_depth_news()
	return TRUE

/// Returns TRUE when user swims beside the hatch at her storey.
/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/proc/storey_lock_in_reach(mob/living/human/user)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = boat()
	var/obj/structure/loft/sea_water/W = sea_storey_under(user)
	return B && W && W.storey == B.dive_storey && get_dist(user, src) <= 1

/// Takes user off her water storey and marks them aboard her, ready to step in through the hatch.
/obj/structure/vehicleparts/frame/ship/steel/submarine/hatch/proc/storey_lock_in(mob/living/human/user)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = boat()
	user.loft_leave(null, "moved")
	user.free_diving = FALSE
	user.scuba_surfaced()
	aloft_mark(user, B)
