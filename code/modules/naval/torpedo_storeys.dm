// ============================================================
// Torpedoes and anti-submarine gear down the water storeys
// (ocean depths slice 3c; docs/rock-storeys.md, "Submarines on the water storeys")
// ------------------------------------------------------------
// Where storey diving is on (sea_storey_diving_on) a submarine dives down the
// water storeys on her own level:
//
// - A torpedo fired from a submarine dived deeper than periscope depth runs at
//   her storey (run_storey) and strikes only a hull lying at that storey.
//   Fired from periscope depth or the surface it runs just under the surface
//   as before, and passes over a submarine deeper than periscope depth. A
//   torpedo running at a storey bursts against the hull it hits and nothing
//   on the surface is caught in it.
// - A depth charge sinks down the water column and bursts near every
//   submarine dived on its tile's level within reach: frame-built boats and
//   built hulls alike. The burst stays under the water.
// - A hydrophone hears submarines dived on its own level.
// - A sealed diver locks out of a torpedo tube into the water ahead of her
//   bow at her storey, and back in from there.
// ============================================================

/obj/structure/naval_mine/torpedo
	// The storey it runs at: 0 just under the surface.
	var/run_storey = 0

// A torpedo running under the water strikes the deck of her at its depth.
/obj/structure/naval_mine/torpedo/strike_storey()
	return run_storey < 0 ? run_storey : null

/// Returns the craft a torpedo running at storey strikes at turf T, or null.
/proc/torpedo_craft_on(turf/T, storey = 0)
	if (!T)
		return null
	if (storey < 0)
		var/obj/structure/vehicleparts/axis/ship/submarine/B = sea_frame_sub_at(T)
		if (B && B.dive_storey == storey)
			return craft_of_axis(B)
		if (sea_dived_holds_storey(T, storey))
			return craft_at(T)
		return null
	// Just under the surface: a hull deeper than periscope depth lies under its run.
	for (var/obj/structure/vehicleparts/frame/F in T)
		var/obj/structure/vehicleparts/axis/ship/submarine/S = F.axis
		if (istype(S) && S.storey_dived() && S.dive_storey < -1)
			return null
	var/datum/hull_ledger/L = hull_ledger_at(T)
	if (L && L.dive_storey < -1)
		return null
	return torpedo_craft_at(T)

/// Returns TRUE when craft C lies where a torpedo running at storey could strike it.
/proc/torpedo_craft_level(datum/craft/C, storey = 0)
	if (!C || !C.body)
		return FALSE
	for (var/turf/T in C.body.cells())
		return torpedo_craft_on(T, storey) == C
	return FALSE

/// Returns TRUE when turf T has water for a torpedo running at storey.
/proc/torpedo_water_on(turf/T, storey = 0)
	if (storey < 0)
		return sea_storey_is_water(T, storey)
	return torpedo_water(T)

/// Sets the storey a torpedo fired from submarine B runs at, and hides it there.
/obj/structure/naval_mine/torpedo/proc/run_from_sub(obj/structure/vehicleparts/axis/ship/submarine/B)
	if (!B || !B.storey_dived() || B.dive_storey >= -1)
		return
	run_storey = B.dive_storey
	storey_fitting_put(run_storey)

//////// Depth charges ////////

/// Returns how many submarines dived down the water storeys near turf B a depth charge bursting there shook.
/proc/depth_charge_storey_burst(turf/B, reach)
	. = 0
	if (!B || !length(sea_dived_hulls))
		return
	for (var/obj/structure/vehicleparts/axis/ship/submarine/S in sea_dived_hulls.Copy())
		if (QDELETED(S) || !S.storey_dived())
			continue
		var/turf/hit = null
		var/best = INFINITY
		for (var/obj/structure/vehicleparts/frame/F in S.frames())
			if (F.z != B.z)
				continue
			var/d = get_dist(F, B)
			if (d < best)
				best = d
				hit = get_turf(F)
		if (!hit || best > reach)
			continue
		depth_charge_storey_hit(craft_of_axis(S), hit, best, S)
		.++
	for (var/datum/craft/C in sea_dived_hulls.Copy())
		if (QDELETED(C) || !C.body || !C.sea_dived())
			continue
		var/turf/hit = null
		var/best = INFINITY
		for (var/turf/T in C.body.cells())
			if (T.z != B.z)
				continue
			var/d = get_dist(T, B)
			if (d < best)
				best = d
				hit = T
		if (!hit || best > reach)
			continue
		depth_charge_storey_hit(C, hit, best, null)
		.++

/// Damages craft C (or frame-built boat S) at cell hit, best tiles from a depth charge burst.
/proc/depth_charge_storey_hit(datum/craft/C, turf/hit, best, obj/structure/vehicleparts/axis/ship/submarine/S)
	var/msg = SPAN_DANGER(best ? "A depth charge goes off close aboard! The whole hull rings." : "A depth charge goes off right against the hull!")
	if (S)
		S.crew_message(msg)
	else if (C)
		C.crew_message(msg)
	if (C && C.body)
		C.body.mine_damage(hit)
	else if (S)
		S.spring_leaks(2)
	if (!best && S)
		S.spring_leaks(1)
	else if (!best && C && C.body)
		C.body.mine_damage(hit)

//////// Hydrophones ////////

/// Returns the hydrophone lines for submarines dived down the water storeys on here's level.
/proc/hydrophone_storey_lines(turf/here, range, quiet_range)
	. = list()
	if (!here || !length(sea_dived_hulls))
		return
	for (var/obj/structure/vehicleparts/axis/ship/submarine/S in sea_dived_hulls)
		if (QDELETED(S) || !S.storey_dived())
			continue
		var/turf/T = S.boat_turf()
		if (!T || T.z != here.z)
			continue
		var/d = get_dist(T, here)
		var/running = S.moving && S.engine && S.engine.on
		if (d > (running ? range : quiet_range))
			continue
		. += hydrophone_line(here, T, d, running, quiet_range)
	for (var/datum/craft/C in sea_dived_hulls)
		if (QDELETED(C) || !C.body || !C.sea_dived())
			continue
		var/turf/T = C.body.origin()
		if (!T || T.z != here.z)
			continue
		var/d = get_dist(T, here)
		if (d > quiet_range)
			continue
		. += hydrophone_line(here, T, d, FALSE, quiet_range)

/// Returns one hydrophone line for a boat at T, d tiles from here.
/proc/hydrophone_line(turf/here, turf/T, d, running, quiet_range)
	var/range_text = d <= quiet_range ? "close, about [max(1, d)] tiles" : "about [round(d, 5)] tiles"
	return running ? "Screws: a submerged boat [submarine_bearing(here, T)], [range_text], running." : "Machinery: a stopped boat [submarine_bearing(here, T)], [range_text]."

// Running at a storey it bursts against the hull under the water: the blow is the mine damage.
/obj/structure/naval_mine/torpedo/blast_at(turf/hit)
	if (run_storey < 0)
		playsound(hit, 'sound/effects/explosionfar.ogg', 80, TRUE)
		return
	return ..()

//////// Locking out through a torpedo tube (sub_torpedo_tubes.dm) ////////

/// Returns the open water at submarine B's storey at T, ahead of her bow, or null.
/obj/structure/torpedo_tube/proc/tube_storey_exit(obj/structure/vehicleparts/axis/ship/submarine/B, turf/T)
	var/storey = B.dive_storey
	if (!sea_storey_is_water(T, storey) || sea_frame_sub_at(T) || sea_dived_holds_storey(T, storey))
		return null
	for (var/atom/movable/A in T) // any storey: the dive storey is checked below
		if (A.density && storey_of(A) == storey)
			return null
	return T

/// Puts sealed diver H out of the tube into the water at submarine B's storey at exit. Returns TRUE once out.
/obj/structure/torpedo_tube/proc/tube_storey_lock_out(mob/living/human/H, obj/structure/vehicleparts/axis/ship/submarine/B, turf/exit)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(exit, B.dive_storey)
	if (!W)
		return FALSE
	if (H.aloft_in)
		aloft_unmark(H)
	H.forceMove(exit)
	H.loft_board(W)
	H.free_diving = FALSE
	to_chat(H, SPAN_NOTICE("The tube floods, the outer door swings open and you pull yourself out into the dark water ahead of her bow."))
	H.sea_storey_depth_news()
	return TRUE

/// Returns TRUE when H can reach the tube's breech from where they are: aboard beside it, or swimming at her storey by her bow.
/obj/structure/torpedo_tube/proc/tube_lock_in_reach(mob/living/human/H, obj/structure/vehicleparts/axis/ship/submarine/B)
	if (B && B.storey_dived())
		var/obj/structure/loft/sea_water/W = sea_storey_under(H)
		if (W)
			return W.storey == B.dive_storey && get_dist(H, src) <= 1
	return Adjacent(H)

/// Takes H off the water storey and marks them aboard submarine B.
/obj/structure/torpedo_tube/proc/tube_storey_lock_in(mob/living/human/H, obj/structure/vehicleparts/axis/ship/submarine/B)
	if (!sea_storey_under(H))
		return
	H.loft_leave(null, "moved")
	H.free_diving = FALSE
	H.scuba_surfaced()
	aloft_mark(H, B)
