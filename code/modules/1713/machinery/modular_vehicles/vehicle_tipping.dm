// Tipping: a land vehicle whose weight sits off to one side can roll over.
// ------------------------------------------------------------
// The designers already mark where a sheet's weight sits (craft/design_balance.dm).
// A built vehicle works out the same from what it carries now: each frame
// with all that stands on it (frame.total_weight), against the middle of its
// footprint. Weight toward one side is a share of half the width, 0 in the
// middle and 1 at the edge.
//
// It is only a risk where real vehicles roll:
//   - a hard turn at speed (third gear or more) with the weight on the
//     outside of the turn;
//   - driving across a slope: the downhill side three or more levels lower
//     than the uphill side, or two levels with the weight on the downhill side.
// A vehicle with its weight in the middle never rolls on flat ground, and
// driving straight up or down a hill never rolls one.
//
// A rolled vehicle lies on its side: it can't drive or turn, its engine
// stops, seated riders are knocked about and deck riders thrown off. It
// stays down until it is righted, by enough people pushing together (one per
// VEHICLE_RIGHT_PER_PERSON of its weight) or by another vehicle with its
// engine running on a tow line to it.
// ============================================================

#define VEHICLE_TIP_SIDE_SAFE 0.15    // weight this far out of half the width is safe in turns (as the designers warn)
#define VEHICLE_TIP_TURN_GEAR 3       // turns in this gear or higher can roll a lopsided vehicle
#define VEHICLE_TIP_TURN_MAX 60       // most chance a turn rolls it
#define VEHICLE_TIP_SLOPE_ANY 3       // levels across the vehicle that risk rolling any vehicle
#define VEHICLE_TIP_SLOPE_HEAVY 2     // levels across that risk rolling one heavy on the downhill side
#define VEHICLE_TIP_SLOPE_MAX 40      // most chance a step across a slope rolls it
#define VEHICLE_RIGHT_PER_PERSON 150  // weight one person can help push upright
#define VEHICLE_RIGHT_TIME 100        // ticks to push or pull it upright
#define VEHICLE_TIP_ANGLE 25          // degrees a rolled vehicle's parts are drawn turned

/obj/structure/vehicleparts/axis
	// Saved: the direction this vehicle has rolled toward, or 0 when it stands on its wheels.
	var/tipped = 0

/// Returns TRUE for vehicles that can roll over: land vehicles at least two tiles wide.
/obj/structure/vehicleparts/axis/proc/can_tip()
	if (!uses_load_factor() || !components.len || !isturf(loc))
		return FALSE
	return footprint_width() >= 2

/// Returns the direction toward this vehicle's right side.
/obj/structure/vehicleparts/axis/proc/right_dir()
	return turn(dir, -90)

/// Returns how far turf T lies to the right of turf O, in tiles across this vehicle.
/obj/structure/vehicleparts/axis/proc/across_of(turf/T, turf/O)
	switch (right_dir())
		if (EAST)
			return T.x - O.x
		if (WEST)
			return O.x - T.x
		if (NORTH)
			return T.y - O.y
		if (SOUTH)
			return O.y - T.y
	return 0

/// Returns how many tiles wide this vehicle stands across its facing.
/obj/structure/vehicleparts/axis/proc/footprint_width()
	var/turf/O = get_turf(src)
	if (!O)
		return 0
	var/low = null
	var/high = null
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T || F.axis != src)
			continue
		var/a = across_of(T, O)
		low = isnull(low) ? a : min(low, a)
		high = isnull(high) ? a : max(high, a)
	return isnull(low) ? 0 : high - low + 1

/// Returns how far this vehicle's weight sits toward its right side as a share of half its width: negative toward the left, 0 in the middle, 1 at the edge.
/obj/structure/vehicleparts/axis/proc/side_balance()
	var/turf/O = get_turf(src)
	if (!O)
		return 0
	var/total = 0
	var/weighted = 0
	var/sum = 0
	var/count = 0
	var/low = null
	var/high = null
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T || F.axis != src)
			continue
		var/a = across_of(T, O)
		var/w = F.total_weight()
		total += w
		weighted += a * w
		sum += a
		count++
		low = isnull(low) ? a : min(low, a)
		high = isnull(high) ? a : max(high, a)
	if (!count || !total)
		return 0
	var/width = high - low + 1
	if (width < 2)
		return 0
	var/off = weighted / total - sum / count
	return off / (width / 2)

/// Returns how many levels lower the ground under this vehicle's right side is than under its left (negative when the left is lower). Built and smoothed ground counts as level.
/obj/structure/vehicleparts/axis/proc/cross_slope()
	var/turf/O = get_turf(src)
	if (!O || !map || !map.terrain_height_file)
		return 0
	var/left = 0
	var/left_n = 0
	var/right = 0
	var/right_n = 0
	var/low = null
	var/high = null
	var/list/across = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T || F.axis != src || T.terrain_smoothed())
			continue
		var/a = across_of(T, O)
		across[T] = a
		low = isnull(low) ? a : min(low, a)
		high = isnull(high) ? a : max(high, a)
	if (isnull(low) || high == low)
		return 0
	for (var/turf/T in across)
		if (across[T] == low)
			left += terrain_height_at(T)
			left_n++
		else if (across[T] == high)
			right += terrain_height_at(T)
			right_n++
	if (!left_n || !right_n)
		return 0
	return left / left_n - right / right_n

/// Returns the chance a turn toward tdir ("left" or "right") in the current gear rolls this vehicle.
/obj/structure/vehicleparts/axis/proc/turn_tip_chance(tdir)
	if (tipped || currentspeed < VEHICLE_TIP_TURN_GEAR || !can_tip())
		return 0
	var/side = side_balance()
	// The turn throws the weight to its outside: right in a left turn.
	var/outward = tdir == "left" ? side : -side
	if (outward <= VEHICLE_TIP_SIDE_SAFE)
		return 0
	return min(VEHICLE_TIP_TURN_MAX, round((outward - VEHICLE_TIP_SIDE_SAFE) * 100 * (currentspeed - VEHICLE_TIP_TURN_GEAR + 1)))

/// Returns the chance a step across the slope it stands on rolls this vehicle.
/obj/structure/vehicleparts/axis/proc/slope_tip_chance()
	if (tipped || currentspeed <= 0 || !can_tip())
		return 0
	var/slope = cross_slope()
	var/drop = abs(slope)
	if (drop < VEHICLE_TIP_SLOPE_HEAVY)
		return 0
	// Weight toward the downhill side: right when the right is lower.
	var/side = side_balance()
	var/downhill = slope > 0 ? side : -side
	var/chance = 0
	if (drop >= VEHICLE_TIP_SLOPE_ANY)
		chance = (drop - VEHICLE_TIP_SLOPE_ANY + 1) * 5 * currentspeed
	if (downhill > VEHICLE_TIP_SIDE_SAFE)
		chance += round((downhill - VEHICLE_TIP_SIDE_SAFE) * 50 * currentspeed)
	return min(VEHICLE_TIP_SLOPE_MAX, chance)

/// After a turn toward tdir (do_matrix): a lopsided vehicle at speed may roll to the outside.
/obj/structure/vehicleparts/axis/proc/turn_tip_check(tdir)
	var/chance = turn_tip_chance(tdir)
	if (chance && prob(chance))
		tip_over(tdir == "left" ? right_dir() : turn(dir, 90), "takes the turn too hard and rolls over")

/// After a step (do_move): a vehicle across a steep slope may roll downhill.
/obj/structure/vehicleparts/axis/proc/slope_tip_check()
	var/chance = slope_tip_chance()
	if (chance && prob(chance))
		tip_over(cross_slope() > 0 ? right_dir() : turn(dir, 90), "slides on the slope and rolls over")

/// Rolls this vehicle onto its side toward fall_dir.
/obj/structure/vehicleparts/axis/proc/tip_over(fall_dir, why = "rolls over")
	if (tipped)
		return FALSE
	tipped = fall_dir
	moving = FALSE
	currentspeed = 0
	stopmovementloop()
	if (engine)
		engine.on = FALSE
	visible_message(SPAN_DANGER("\The [name] [why]!"))
	playsound(get_turf(src), 'sound/effects/clang.ogg', 100, TRUE, 5)
	log_game("The vehicle [name] rolled over at [x],[y],[z].")
	deck_jolt(100, fall_dir, "The vehicle rolls over and throws you off!")
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/mob/living/L in get_turf(F)) // any storey: vehicle_ground_leaves() checks the storey
			if (!L.buckled || vehicle_ground_leaves(L, get_turf(F), src))
				continue
			L.Weaken(4)
			L.adjustBruteLoss(rand(5, 15))
			to_chat(L, SPAN_DANGER("You are thrown about as \the [name] rolls over!"))
	// Drawn after any turn it was making has finished drawing.
	addtimer(CALLBACK(src, PROC_REF(tip_draw)), 10)
	return TRUE

/// Draws this vehicle's parts turned while it lies on its side, or straight again.
/obj/structure/vehicleparts/axis/proc/tip_draw()
	if (QDELETED(src))
		return
	var/matrix/M = matrix()
	if (tipped)
		M.Turn((tipped & (EAST | SOUTH)) ? VEHICLE_TIP_ANGLE : -VEHICLE_TIP_ANGLE)
	for (var/obj/structure/vehicleparts/frame/F in components)
		F.transform = M
		if (F.mwheel)
			F.mwheel.transform = M

/// Returns why this vehicle can't be righted now with helpers pushing, or null.
/obj/structure/vehicleparts/axis/proc/right_refusal(mob/living/human/H)
	if (!tipped)
		return "it stands on its wheels"
	if (right_pulled())
		return null
	var/needed = right_needed()
	var/have = right_helpers().len
	if (have < needed)
		return "it needs [needed] people pushing together, or another vehicle with its engine running on a tow line; [have] stand ready beside it"
	return null

/// Returns how many people it takes to push this vehicle upright.
/obj/structure/vehicleparts/axis/proc/right_needed()
	return max(2, CEILING(get_weight() / VEHICLE_RIGHT_PER_PERSON, 1))

/// Returns the people standing beside this vehicle, on their feet, who can push it upright.
/obj/structure/vehicleparts/axis/proc/right_helpers()
	. = list()
	var/list/mine = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (T)
			mine[T] = TRUE
	for (var/turf/T in mine)
		for (var/mob/living/human/P in range(1, T))
			if (P.stat != CONSCIOUS || P.lying || P.buckled || P.restrained() || mine[get_turf(P)])
				continue
			. |= P

/// Returns TRUE when another vehicle with its engine running holds a tow line to this one.
/obj/structure/vehicleparts/axis/proc/right_pulled()
	for (var/datum/vehicle_tow/L in list(tow_in, tow_out))
		var/obj/structure/vehicleparts/axis/other = L.tug == src ? L.towed : L.tug
		if (other && other != src && !other.tipped && other.engine && other.engine.on)
			return TRUE
	return FALSE

/// H leads the work of righting this vehicle. Returns TRUE when it stands again.
/obj/structure/vehicleparts/axis/proc/right_vehicle(mob/living/human/H)
	var/why = right_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING("You can't right \the [name]: [why]."))
		return FALSE
	var/pulled = right_pulled()
	H.visible_message(SPAN_NOTICE(pulled ? "[H] starts hauling \the [name] upright on the tow line." : "[H] calls everyone to push \the [name] upright."))
	if (!do_after(H, VEHICLE_RIGHT_TIME, src) || QDELETED(src) || right_refusal(H))
		return FALSE
	tipped = 0
	tip_draw()
	visible_message(SPAN_NOTICE("\The [name] rocks back onto its wheels."))
	playsound(get_turf(src), 'sound/effects/clang.ogg', 70, TRUE)
	return TRUE

/obj/structure/vehicleparts/frame/verb/right_vehicle_verb()
	set category = null
	set name = "Right vehicle"
	set desc = "Push or pull a vehicle that has rolled over back onto its wheels."
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || H.restrained() || !axis || !within_reach(H, src))
		return
	axis.right_vehicle(H)

#undef VEHICLE_TIP_SIDE_SAFE
#undef VEHICLE_TIP_TURN_GEAR
#undef VEHICLE_TIP_TURN_MAX
#undef VEHICLE_TIP_SLOPE_ANY
#undef VEHICLE_TIP_SLOPE_HEAVY
#undef VEHICLE_TIP_SLOPE_MAX
#undef VEHICLE_RIGHT_PER_PERSON
#undef VEHICLE_RIGHT_TIME
#undef VEHICLE_TIP_ANGLE
