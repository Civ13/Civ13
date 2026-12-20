// ============================================================
// Land vehicles on the ground: storeys overhead and hills underneath
// ------------------------------------------------------------
// Storeys. A car, cart or tank drives on the ground storey. The floors, walls,
// stairs and fittings of a building's upper storeys or cellars over the same
// tiles, and the people and things on them, are none of its business: it does
// not crush, hit, run over or carry them (vehicle_ground_leaves). Its own
// decks are different: a bus's upper deck or the cabins below a hull's deck
// ride with it, with whoever stands on them (vehicle_storey_piece).
//
// Hills. Like a train on graded track (trains.dm train_rail_grade), a land
// vehicle feels the terrain height (terrain_height.dm) under its frames:
// - uphill each level of rise slows it, and more so the heavier it is for its
//   engine (vehicle_load.dm load factor);
// - downhill gravity helps a little;
// - a climb its engine can't pull with the load it carries stops it;
// - a step of VEHICLE_CLIFF_LEVELS or more, up or down, is a bank or a cliff
//   that wheels can't take; tracks take one level more.
// Built floors, bridges and smoothed ground count as level.
// ============================================================

#define VEHICLE_CLIFF_LEVELS 3        // a step this many levels up or down stops wheels
#define VEHICLE_UPHILL_LINEAR 0.35    // delay share per level of rise, times the load factor
#define VEHICLE_UPHILL_SQUARE 0.1     // extra delay share per level squared
#define VEHICLE_DOWNHILL_GAIN 0.12    // speed share gained per level of drop
#define VEHICLE_DOWNHILL_BEST 0.8     // downhill never makes a step quicker than this share
#define VEHICLE_CLIMB_LIMIT 2.6       // rise times load factor past which the engine can't pull

// ---- storeys ------------------------------------------------------------------

/// Returns TRUE when storey piece P belongs to a vehicle (her upper deck, the decks, cabins and ladders below her deck), so it rides with her.
/proc/vehicle_storey_piece(obj/structure/P)
	// The island and the decks below of a ship built of turfs are hers, not those of a plane or truck on her deck (vessel_lower_storeys.dm).
	if (vessel_storey_piece(P))
		return FALSE
	return istype(P, /obj/structure/loft/below_deck) || istype(P, /obj/structure/loft/upper_deck) || istype(P, /obj/structure/loft_stairs/below_deck) || istype(P, /obj/structure/loft_stairs/deck_ladder)

/// Returns TRUE when vehicle V on the ground must leave A on turf T alone: it is on a building's storey above or below the ground, or part of one. What rides aloft aboard V itself (an aircraft's sky storey) is never left behind.
/proc/vehicle_ground_leaves(atom/movable/A, turf/T, obj/structure/vehicleparts/axis/V = null)
	if (!A)
		return FALSE
	if (V && A.aloft_in == V)
		return FALSE
	if (istype(A, /obj/structure/loft) || istype(A, /obj/structure/loft_stairs))
		return !vehicle_storey_piece(A)
	var/storey = storey_of(A)
	if (!storey)
		return FALSE
	var/obj/structure/loft/floor = loft_at(T || get_turf(A), storey)
	return !floor || !vehicle_storey_piece(floor)

/// Returns TRUE when O is the floor or wall of a building's upper storey, which a ship sailing onto its tile runs into.
/proc/ship_storey_overhead_blocks(obj/structure/O)
	if (!istype(O, /obj/structure/loft) || QDELETED(O))
		return FALSE
	var/obj/structure/loft/L = O
	return L.storey >= 1 && !vehicle_storey_piece(L)

/// Returns the floor or wall of a building's upper storey over T at the head height of rider, who rides on the ground storey on top of a vehicle (a roof rider, a crewman turned out of a hatch), or null. Clear in the sky or under the sea, and over a vehicle's own decks.
/proc/vehicle_overhead_storey(turf/T, atom/rider)
	if (!T || !length(loft_pieces) || (rider && storey_of(rider) != 0))
		return null
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey >= 1 && !vehicle_storey_piece(L))
			return L
	return null

// ---- hills ----------------------------------------------------------------------

/// Returns the rise in terrain levels for frame tile T stepping in direction d (built ground and smoothing count as level).
/proc/vehicle_step_rise(turf/T, d)
	if (!T || !d)
		return 0
	return terrain_step_levels(T, get_step(T, d))

/// Returns the levels a step of this vehicle climbs, averaged over its frames, and through steepest the largest rise or drop any frame takes.
/obj/structure/vehicleparts/axis/proc/drive_rise(list/steepest = null)
	var/d = reverse ? OPPOSITE_DIR(dir) : dir
	var/total = 0
	var/count = 0
	var/worst = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.axis != src)
			continue
		var/rise = vehicle_step_rise(get_turf(F), d)
		total += rise
		count++
		if (abs(rise) > abs(worst))
			worst = rise
	if (!count)
		var/rise = vehicle_step_rise(get_turf(src), d)
		total = rise
		count = 1
		worst = rise
	if (steepest)
		steepest += worst
	return total / count

/// Returns how many levels up or down one step may go before it is a bank this vehicle's running gear can't take.
/obj/structure/vehicleparts/axis/proc/cliff_levels()
	return running_gear() == "wheels" ? VEHICLE_CLIFF_LEVELS : VEHICLE_CLIFF_LEVELS + 1

/// Returns the step delay multiplier for climbing rise levels with load factor load.
/proc/vehicle_grade_factor(rise, load = 1)
	if (!rise)
		return 1
	if (rise > 0)
		return 1 + VEHICLE_UPHILL_LINEAR * rise * max(0.5, load) + VEHICLE_UPHILL_SQUARE * rise * rise
	return max(VEHICLE_DOWNHILL_BEST, 1 / (1 + VEHICLE_DOWNHILL_GAIN * -rise))

/// Returns the delay multiplier for the slope the vehicle is about to drive.
/obj/structure/vehicleparts/axis/proc/terrain_grade_factor()
	// The axis inside a one-tile vehicle: the vehicle reads the slope (transports.dm).
	if (!uses_load_factor() || !isturf(loc))
		return 1
	return vehicle_grade_factor(drive_rise(), get_load_factor())

/// Returns why the vehicle can't take its next step for the slope, or null when it can.
/obj/structure/vehicleparts/axis/proc/terrain_grade_refusal()
	if (!uses_load_factor() || moves_apart() || !isturf(loc))
		return null
	var/list/steepest = list()
	var/rise = drive_rise(steepest)
	var/worst = steepest.len ? steepest[1] : 0
	if (abs(worst) >= cliff_levels())
		return worst > 0 ? "The bank ahead is too steep to drive up." : "The drop ahead is too steep to drive down."
	if (rise > 0 && rise * get_load_factor() >= VEHICLE_CLIMB_LIMIT)
		return "The engine can't pull this load up the slope. Lighten it, or find a gentler way up."
	return null

// One-tile vehicles (transports.dm) read the slope under themselves.
/// Returns the step delay multiplier for this one-tile vehicle driving in direction d.
/obj/structure/vehicle/proc/terrain_grade_factor(d)
	var/rise = vehicle_step_rise(get_turf(src), d)
	return vehicle_grade_factor(rise, 1)

/// Stops this one-tile vehicle at a bank, or sets its pace for the slope ahead. Returns FALSE when it must stop.
/obj/structure/vehicle/proc/terrain_grade_ok()
	if (!driver || !axis)
		return TRUE
	var/why = terrain_grade_refusal(driver.dir)
	if (why)
		to_chat(driver, SPAN_WARNING(why))
		moving = FALSE
		stopmovementloop()
		return FALSE
	var/base = axis.get_speed()
	if (base > 0)
		vehicle_m_delay = base * terrain_grade_factor(driver.dir)
	return TRUE

/// Returns why this one-tile vehicle can't drive in direction d for the slope, or null.
/obj/structure/vehicle/proc/terrain_grade_refusal(d)
	var/rise = vehicle_step_rise(get_turf(src), d)
	if (abs(rise) >= VEHICLE_CLIFF_LEVELS)
		return rise > 0 ? "The bank ahead is too steep to ride up." : "The drop ahead is too steep to ride down."
	return null

#undef VEHICLE_CLIFF_LEVELS
#undef VEHICLE_UPHILL_LINEAR
#undef VEHICLE_UPHILL_SQUARE
#undef VEHICLE_DOWNHILL_GAIN
#undef VEHICLE_DOWNHILL_BEST
#undef VEHICLE_CLIMB_LIMIT
