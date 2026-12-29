// ============================================================
// The captain's view: whoever steers a boat or ship at her top speed on open
// water sees further. The view widens a stage at a time while she runs flat
// out, and closes again when she slows, nears land or the captain leaves the
// helm. Open water is mostly bare sea, so the wider view costs little to
// send; it never widens near land, where a bigger view would be busy.
//
// Who counts as steering:
// - a built hull or turf-built ship: standing beside her tiller or wheel;
// - a frame boat or ship: buckled in her driver's seat;
// - an outrigger or motor boat: her driver.
//
// Flying works the same way (code/modules/1713/machinery/modular_vehicles/
// aircraft/flight_view.dm): crew aloft get their stages from
// flight_view_stages() when they are not at a helm on the sea, and climbers
// up a tree, a mast or in a crow's nest from climb_view_stages()
// (code/game/objects/structures/climb_view.dm).
//
// The view is only ever widened from the player's own default view. Anything
// else that changes the view (scopes, looking into the distance, an admin)
// takes it over, and the captain's view starts again from the default once
// that ends. Nothing here is saved.
// ============================================================

#define CAPTAIN_VIEW_STAGES 5        // Stages from the default view to the widest.
#define CAPTAIN_VIEW_STAGE_ROWS 2    // Rows (top and bottom together) each stage adds.
#define CAPTAIN_VIEW_CLOSE_STEP 2    // Stages it closes per second once it should.
#define CAPTAIN_VIEW_INTERVAL 10     // Deciseconds between checks.
#define CAPTAIN_VIEW_SEA_NEAR 6      // Tiles out of the near ring of sea samples.
#define CAPTAIN_VIEW_SEA_FAR 12      // Tiles out of the far ring.

/client/var/tmp/captain_view_stage = 0     // Stages widened now.
/client/var/tmp/captain_view_set = null    // The view text this widened it to.

/datum/client_preference/captain_view
	description = "Wider view at the helm at full speed"
	key = "CAPTAIN_VIEW"
	enabled_description = "Yes"
	disabled_description = "No"

/// Startup hook that begins the repeating captain view update timer.
/hook/startup/proc/captain_view_start()
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(captain_view_tick)), CAPTAIN_VIEW_INTERVAL, TIMER_LOOP | TIMER_STOPPABLE)
	return TRUE

/// Updates the captain view of every connected client.
/proc/captain_view_tick()
	for (var/client/C in clients)
		C.captain_view_update()

// The view a client has at stage n: rows grow by two a stage and columns keep
// the default view's shape, both odd so the captain stays centred.
/// Returns the view size text widened by n captain view stages from base_view.
/proc/captain_view_at(base_view, n)
	var/list/V = getviewsize(base_view)
	if (n <= 0 || !V || V.len != 2 || V[2] < 1)
		return base_view
	var/rows = V[2] + n * CAPTAIN_VIEW_STAGE_ROWS
	var/cols = round(V[1] * rows / V[2])
	if (!(cols % 2))
		cols++
	return "[cols]x[rows]"

/// Widens or restores this client's view depending on whether the captain view is wanted.
/client/proc/captain_view_update()
	var/base = default_view()
	// Something else took the view over: let it be, and start again from the
	// default view once it hands it back.
	if (captain_view_stage > 0 && view != captain_view_set)
		captain_view_stage = 0
		captain_view_set = null
	var/target = 0
	if (captain_view_stage > 0 || (view == base && !pixel_x && !pixel_y))
		target = captain_view_target()
	if (target == captain_view_stage)
		return
	if (target > captain_view_stage)
		captain_view_stage++
	else
		captain_view_stage = max(target, captain_view_stage - CAPTAIN_VIEW_CLOSE_STEP)
	if (captain_view_stage > 0)
		view = captain_view_at(base, captain_view_stage)
		captain_view_set = view
	else
		view = base
		captain_view_set = null
	if (ishuman(mob))
		var/mob/living/human/H = mob
		if (H.hud_used)
			H.apply_hud_layout()

/// Returns how many stages this client's view should be widened: the full captain view at a helm on open sea, else the flight or climbing view while aloft.
/client/proc/captain_view_target()
	if (captain_view_wanted())
		return CAPTAIN_VIEW_STAGES
	if (!mob || eye != mob)
		return 0
	. = 0
	if (is_preference_enabled(/datum/client_preference/flight_view))
		. = mob.flight_view_stages()
	// Up a tree, a mast or in a crow's nest (climb_view.dm).
	if (is_preference_enabled(/datum/client_preference/climb_view))
		. = max(., mob.climb_view_stages())
	return clamp(., 0, CAPTAIN_VIEW_STAGES)

// TRUE when this client's mob steers a craft at her top speed on open water.
/// Returns TRUE when this client has the captain view enabled and its mob is at a helm over open water.
/client/proc/captain_view_wanted()
	if (!is_preference_enabled(/datum/client_preference/captain_view))
		return FALSE
	var/mob/living/human/H = mob
	if (!istype(H) || H.stat || eye != H)
		return FALSE
	var/atom/at_helm = H.captain_view_craft()
	if (!at_helm)
		return FALSE
	return captain_view_open_water(get_turf(at_helm), at_helm)

// What H steers at her top speed: a helm, seat or boat, or null.
/// Returns the boat or ship this mob is helming under full sail or throttle, or null.
/mob/living/human/proc/captain_view_craft()
	// An outrigger or motor boat, under full sail or full throttle.
	if (driver && istype(driver_vehicle, /obj/structure/vehicle/boat))
		var/obj/structure/vehicle/boat/B = driver_vehicle
		if (B.driver != src)
			return null
		if (B.sails && B.sails_on)
			return B
		if (B.axis && B.moving && B.axis.speeds > 0 && B.axis.currentspeed >= B.axis.speeds)
			return B
		return null
	// A frame boat or ship, from her driver's seat.
	if (istype(buckled, /obj/structure/bed/chair/drivers))
		var/obj/structure/bed/chair/drivers/D = buckled
		var/obj/structure/vehicleparts/axis/A = D.axis
		if (!A || A.driver != src || !(istype(A, /obj/structure/vehicleparts/axis/ship) || istype(A, /obj/structure/vehicleparts/axis/boat)))
			return null
		if (A.moving && A.speeds > 0 && A.currentspeed >= A.speeds)
			return D
		return null
	if (!isturf(loc))
		return null
	// A built hull's tiller or a turf-built ship's wheel, standing beside it.
	if (length(crafts))
		for (var/obj/structure/hull_tiller/T in range(1, src))
			var/datum/craft/C = T.craft
			if (C && !C.anchored && C.speed >= VESSEL_SPEED_HALF && C.speed >= C.max_speed() && !C.ledger?.dived)
				return T
	if (length(naval_vessels))
		for (var/obj/structure/vessel_helm/W in range(1, src))
			var/datum/vessel/V = W.vessel
			if (V && V.placed && !V.anchored && V.speed >= VESSEL_SPEED_HALF && V.speed >= V.max_speed)
				return W
	return null

// TRUE when every sample of the water round T, out to CAPTAIN_VIEW_SEA_FAR
// tiles, is deep open water or the craft's own deck: no shore, shallows, ice
// or seabed in sight.
/// Returns TRUE when the sea around T is open deep water in every direction, so the wide view is allowed.
/proc/captain_view_open_water(turf/T, atom/at_helm)
	if (!T)
		return FALSE
	var/datum/craft/C = craft_at(T)
	for (var/d in list(CAPTAIN_VIEW_SEA_NEAR, CAPTAIN_VIEW_SEA_FAR))
		for (var/way in alldirs)
			var/dx = (way & EAST) ? d : ((way & WEST) ? -d : 0)
			var/dy = (way & NORTH) ? d : ((way & SOUTH) ? -d : 0)
			var/turf/S = locate(T.x + dx, T.y + dy, T.z)
			if (!S)
				return FALSE
			if (istype(S, /turf/floor/beach/water/deep) && !istype(S, /turf/floor/beach/water/deep/saltwater/underwater))
				continue
			if (C && C.body && C.body.carries(S))
				continue
			return FALSE
	return TRUE

#undef CAPTAIN_VIEW_STAGES
#undef CAPTAIN_VIEW_STAGE_ROWS
#undef CAPTAIN_VIEW_CLOSE_STEP
#undef CAPTAIN_VIEW_INTERVAL
#undef CAPTAIN_VIEW_SEA_NEAR
#undef CAPTAIN_VIEW_SEA_FAR
