// Lifts through storeys (lifts.dm, loft_storeys.dm)
// ------------------------------------------------------------
// Where a house goes up in storeys rather than levels, a lift rides a shaft on
// its own tile through the storeys over it:
//   - The shaft is the column over the lift with no loft floor in it. Leave one
//     tile of each storey's floor unlaid over the lift (or take it up). A loft
//     floor or a rooftop over the shaft is its top; a floor under the car is its
//     bottom; the ground is the bottom of a shaft that starts on the ground.
//   - A storey of the shaft is a stop when a landing floor of that storey is
//     beside the shaft. The ground and a floor at the bottom are always stops.
//   - Up in the shaft the car brings its own floor (/obj/structure/loft/lift_car),
//     so its rider stands on that storey and steps straight off onto the landing.
//     Where the car is not, the shaft is an open edge: nobody walks into it.
//   - The car is wound by the same drives as between levels: by hand, a turning
//     wheel, a steam lift engine or an electric motor beside the shaft. A lift
//     bell or call button on a landing beside the shaft brings a driven car to
//     that storey.
//   - A rooftop over the shaft goes up to the height of the rooftops beside it,
//     so the shaft serves every floor under the roof.
// Nothing ticks. The car's floor is saved like any loft floor, so a car up in
// its shaft is still there after a restart.
//
// The ride is drawn, for players nearby only: while the car is wound, it, its
// floor and its riders drift the way it goes (pixel_z, one animate each), and
// a rider's camera goes with them, so the world slides past. At the new storey
// they glide in from the far side and settle. A ride that stops short eases
// back. The drawing never changes where anything is.

// Storeys a car rides up or down its shaft from where it stands: every storey a house can have.
#define STOREY_LIFT_MAX BUILDING_TIER_STEEL
#define STOREY_LIFT_BLOCKED 0
#define STOREY_LIFT_OPEN 1
#define STOREY_LIFT_FLOOR 2
// Pixels the car drifts the way it goes while it is wound.
#define STOREY_LIFT_DRIFT 10
// Pixels short of the new storey it glides in from, and the deciseconds it takes.
#define STOREY_LIFT_ARRIVE 8
#define STOREY_LIFT_SETTLE 5
// Tiles within which a player has to be for the ride to be drawn.
#define STOREY_LIFT_GLIDE_RANGE 12

/obj/structure/lift_platform
	// What the ride is drawing, while it is wound: atom = its pixel_z before the ride.
	var/tmp/list/storey_glide_bases = null

/obj/structure/loft/lift_car
	name = "lift car"
	desc = "The floor of a lift car, stopped at this storey."
	icon = 'icons/obj/lifts.dmi'
	icon_state = "lift_wood"
	label_text = "On the lift - click it to ride, or step off onto the landing"
	climb_text = "The lift stops."
	leave_text = "You step off the lift."
	edge_text = "The lift shaft is open there."

/obj/structure/loft/lift_car/Destroy()
	// Whoever is still on the car's floor when it goes falls down the shaft.
	for (var/mob/living/human/H in loc) // any storey: matched by the loft floor they stand on
		if (H.loft_floor == src)
			H.loft_leave(null, "fall")
	return ..()

/obj/structure/lift_platform/Destroy()
	// Taken down up in its shaft: the car's floor goes with it.
	if (storey_fitting > 0 && isturf(loc))
		var/obj/structure/loft/lift_car/C = storey_car_floor(storey_fitting)
		if (C)
			qdel(C)
	return ..()

/// Returns the lift car floor on this lift's tile on storey s, or null.
/obj/structure/lift_platform/proc/storey_car_floor(s)
	if (!isturf(loc))
		return null
	for (var/obj/structure/loft/lift_car/C in loc)
		if (!QDELETED(C) && C.storey == s)
			return C
	return null

/// Returns STOREY_LIFT_OPEN when the car can pass or stop on storey s of its shaft, STOREY_LIFT_FLOOR when a floor there is a bottom, else STOREY_LIFT_BLOCKED.
/obj/structure/lift_platform/proc/storey_shaft_cell(s)
	var/turf/T = loc
	if (!isturf(T) || T.density || s < 0 || (s && !storey_hide_level(s)))
		return STOREY_LIFT_BLOCKED
	var/floor = FALSE
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != s || istype(L, /obj/structure/loft/lift_car))
			continue
		if (L.blocks || istype(L, /obj/structure/loft/sea_water) || istype(L, /obj/structure/loft/built/roof_top))
			return STOREY_LIFT_BLOCKED
		floor = TRUE
	for (var/obj/O in T) // any storey: the storey is checked below
		if (O != src && !QDELETED(O) && O.density && storey_of(O) == s && !istype(O, /obj/structure/loft))
			return STOREY_LIFT_BLOCKED
	if (!s || floor)
		return STOREY_LIFT_FLOOR
	return STOREY_LIFT_OPEN

/// Returns TRUE when a landing of storey s is beside this lift's shaft (the ground always is).
/obj/structure/lift_platform/proc/storey_lift_landing(s)
	if (!s)
		return TRUE
	var/turf/T = loc
	if (!isturf(T))
		return FALSE
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (N && loft_walkable(N, null, s) && !storey_fitting_edge_blocks(T, N, s))
			return TRUE
	return FALSE

/// Raises a rooftop over this lift's shaft to the rooftops beside it, so the shaft reaches every floor under the roof.
/obj/structure/lift_platform/proc/storey_lift_roof_fit()
	var/turf/T = loc
	if (!isturf(T) || !storeys_replace_levels())
		return
	var/obj/structure/loft/built/roof_top/R = storey_roof_top_at(T)
	if (!R)
		return
	var/top = R.storey
	for (var/d in cardinal)
		var/obj/structure/loft/built/roof_top/N = storey_roof_top_at(get_step(T, d))
		if (N && N.storey > top)
			top = N.storey
	if (top > R.storey && top <= R.storey + STOREY_LIFT_MAX && storey_hide_level(top))
		storey_roof_top_move(R, top)

/// Lists the storeys this lift can ride to through its shaft, lowest first.
/obj/structure/lift_platform/proc/storey_stops()
	. = list()
	if (!length(loft_pieces) || !isturf(loc) || storey_fitting < 0)
		return
	storey_lift_roof_fit()
	var/from = storey_fitting
	// Down through open storeys to the first floor under the car, or the ground.
	if (from > 0 && storey_shaft_cell(from) == STOREY_LIFT_OPEN)
		for (var/s = from - 1 to max(0, from - STOREY_LIFT_MAX) step -1)
			var/cell = storey_shaft_cell(s)
			if (cell == STOREY_LIFT_BLOCKED)
				break
			if (cell == STOREY_LIFT_FLOOR || storey_lift_landing(s))
				. += s
			if (cell == STOREY_LIFT_FLOOR)
				break
	var/list/down = .
	. = list()
	for (var/i = length(down) to 1 step -1)
		. += down[i]
	// Up through open storeys to the floor or rooftop over the shaft.
	for (var/s = from + 1 to from + STOREY_LIFT_MAX)
		if (storey_shaft_cell(s) != STOREY_LIFT_OPEN)
			break
		if (storey_lift_landing(s))
			. += s

/// Returns the name of storey s as a lift stop.
/proc/storey_lift_stop_name(s)
	return s ? "storey [s]" : "ground floor"

/// Returns why what rides this lift cannot go between storeys, or null.
/obj/structure/lift_platform/proc/storey_load_refusal(list/carried)
	var/refusal = load_refusal(carried)
	if (refusal)
		return refusal
	for (var/atom/movable/A in carried)
		if (ismob(A) && !ishuman(A))
			return "\The [A] won't ride the lift up off the ground."
		var/mob/living/human/H = A
		if (istype(H) && H.buckled)
			return "[H] must get up first: seats don't ride between storeys."
	return null

/// Starts a ride of this lift to storey s for user (its rider, or whoever called it). Returns TRUE when it got there.
/obj/structure/lift_platform/proc/storey_travel(mob/living/user, s, rider = TRUE)
	if (moving || QDELETED(user) || (rider && !freight_operator(user)) || persistence_save_in_progress)
		return FALSE
	var/from = storey_fitting
	if (s == from || !(s in storey_stops()))
		to_chat(user, SPAN_WARNING("The shaft is blocked."))
		return FALSE
	var/refusal = storey_load_refusal(riders())
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return FALSE
	var/steps = abs(s - from)
	var/drive = best_drive()
	if (!rider && hand_wound(drive))
		return FALSE
	var/obj/structure/lift_drive/D = istype(drive, /obj/structure/lift_drive) ? drive : null
	if (D && !D.spend(steps))
		to_chat(user, SPAN_WARNING("\The [D] can't wind that far."))
		return FALSE
	if (D)
		machine_driven_tick(D, steps * 0.25) // machine_upkeep.dm
		D.run_icon(TRUE)
	var/turf/start = loc
	moving = TRUE
	visible_message(SPAN_NOTICE(hand_wound(drive) ? "[user] starts winding \the [src] [s > from ? "up" : "down"]." : "\The [src] starts to move [s > from ? "up" : "down"]."))
	var/time = travel_time(drive, steps)
	storey_glide_depart(list(src, storey_car_floor(from)) + riders(), s > from ? 1 : -1, time)
	var/done = do_after(user, time, rider ? src : user)
	if (D && !QDELETED(D))
		D.run_icon(FALSE)
	moving = FALSE
	if (QDELETED(src) || QDELETED(user) || !done || loc != start || storey_fitting != from || (rider && !freight_operator(user)))
		storey_glide_settle(0)
		return FALSE
	return storey_finish_travel(user, s)

/// Completes a ride to storey s after the wait, with a fresh look at the shaft and the load. Returns TRUE on arrival.
/obj/structure/lift_platform/proc/storey_finish_travel(mob/living/user, s)
	var/list/carried = riders()
	var/from = storey_fitting
	var/refusal = storey_load_refusal(carried)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		storey_glide_settle(0)
		return FALSE
	for (var/mob/living/M in loc) // any storey: the storey is checked below
		if (!(M in carried) && storey_of(M) == s)
			to_chat(user, SPAN_WARNING("[M] is standing in the way at the [storey_lift_stop_name(s)]."))
			storey_glide_settle(0)
			return FALSE
	if (!(s in storey_stops()) || !storey_lift_arrive(s, carried))
		to_chat(user, SPAN_WARNING("The shaft is blocked."))
		storey_glide_settle(0)
		return FALSE
	storey_glide_settle(s > from ? 1 : -1, list(src, storey_car_floor(s)) + carried)
	visible_message(SPAN_NOTICE("\The [src] stops at the [storey_lift_stop_name(s)]."))
	return TRUE

/// Returns TRUE when a player is within STOREY_LIFT_GLIDE_RANGE of T on its level, so a ride there is worth drawing.
/proc/storey_lift_glide_watched(turf/T)
	if (!T)
		return FALSE
	for (var/client/C in clients)
		var/turf/there = get_turf(C.mob)
		if (there && there.z == T.z && get_dist(T, there) <= STOREY_LIFT_GLIDE_RANGE)
			return TRUE
	return FALSE

/// Returns the client whose camera rides along with A, or null (nobody playing it, or looking through a scope).
/proc/storey_lift_glide_camera(atom/movable/A)
	var/mob/living/human/H = A
	if (!istype(H) || !H.client || H.looking || H.client.pixel_x || H.client.pixel_y)
		return null
	return H.client

/// Starts what rides this lift (parts: the car, its floor, its riders) drifting up (way 1) or down (way -1) over time deciseconds while it is wound.
/obj/structure/lift_platform/proc/storey_glide_depart(list/parts, way, time)
	storey_glide_bases = null
	if (storey_lift_glide_watched(get_turf(src)))
		storey_glide_start(parts, way, time)

/// Draws the drift of storey_glide_depart for whoever watches, keeping each part's pixel_z to put back.
/obj/structure/lift_platform/proc/storey_glide_start(list/parts, way, time)
	storey_glide_bases = list()
	for (var/atom/movable/A in parts)
		if (QDELETED(A) || (A in storey_glide_bases))
			continue
		storey_glide_bases[A] = A.pixel_z
		animate(A, pixel_z = A.pixel_z + way * STOREY_LIFT_DRIFT, time = time, easing = SINE_EASING | EASE_IN)
		var/client/C = storey_lift_glide_camera(A)
		if (C)
			animate(C, pixel_z = way * STOREY_LIFT_DRIFT, time = time, easing = SINE_EASING | EASE_IN)

/// Ends the ride's drawing. Arrived up (way 1) or down (way -1), parts glide in from the far side and settle; otherwise everything eases back where it stood.
/obj/structure/lift_platform/proc/storey_glide_settle(way, list/parts = null)
	var/list/bases = storey_glide_bases
	storey_glide_bases = null
	if (!bases)
		return
	if (!way)
		parts = list()
	for (var/atom/movable/A in bases)
		if (!QDELETED(A) && !(A in parts))
			animate(A, pixel_z = bases[A], time = STOREY_LIFT_SETTLE, easing = SINE_EASING | EASE_OUT)
			var/client/C = storey_lift_glide_camera(A)
			if (C)
				animate(C, pixel_z = 0, time = STOREY_LIFT_SETTLE, easing = SINE_EASING | EASE_OUT)
	for (var/atom/movable/A in parts)
		if (QDELETED(A))
			continue
		var/base = (A in bases) ? bases[A] : A.pixel_z
		A.pixel_z = base - way * STOREY_LIFT_ARRIVE
		animate(A, pixel_z = base, time = STOREY_LIFT_SETTLE, easing = SINE_EASING | EASE_OUT)
		var/client/C = storey_lift_glide_camera(A)
		if (C)
			C.pixel_z = -way * STOREY_LIFT_ARRIVE
			animate(C, pixel_z = 0, time = STOREY_LIFT_SETTLE, easing = SINE_EASING | EASE_OUT)

/// Moves this lift and what rides it to storey s of its shaft, bringing the car's floor along. Returns FALSE (and leaves all as it was) when any of it can't go.
/obj/structure/lift_platform/proc/storey_lift_arrive(s, list/carried)
	var/turf/T = loc
	var/from = storey_fitting
	if (!isturf(T) || s == from)
		return FALSE
	var/obj/structure/loft/lift_car/old = storey_car_floor(from)
	var/obj/structure/loft/lift_car/fresh = null
	var/cell = storey_shaft_cell(s)
	if (cell == STOREY_LIFT_BLOCKED)
		return FALSE
	if (cell == STOREY_LIFT_OPEN)
		fresh = storey_car_floor(s) || storey_migration_piece(T, /obj/structure/loft/lift_car, s)
		fresh.icon_state = icon_state
		fresh.name = name
		fresh.loft_ghost_show()
	var/list/ordered = list(src) + carried
	if (!storey_load_transfer(ordered, T, from, s))
		if (fresh)
			qdel(fresh)
		return FALSE
	if (old)
		qdel(old)
	playsound(src, 'sound/effects/ladder.ogg', 40, TRUE)
	return TRUE

/// Adds this lift's storey stops to a stop menu: label = storey.
/obj/structure/lift_platform/proc/storey_stop_choices(list/options, list/storey_choices)
	for (var/s in storey_stops())
		var/label = "[capitalize(storey_lift_stop_name(s))]"
		storey_choices[label] = s
		options += label

/// Brings this lift to storey s for a call from there. Returns TRUE when the call was for a storey stop.
/obj/structure/lift_call/proc/storey_call(mob/living/user, obj/structure/lift_platform/P)
	var/s = storey_of(src)
	if (P.z != z || P.storey_fitting < 0 || !(s in P.storey_stops()))
		return FALSE
	if (P.hand_wound(P.best_drive()))
		user.visible_message(SPAN_NOTICE("[user] rings \the [src]."), SPAN_NOTICE("You ring \the [src]. Whoever rides the lift must wind it here."))
		for (var/mob/living/M in get_turf(P)) // any storey: the storey is checked below
			if (storey_same_actual_floor(P, M))
				to_chat(M, SPAN_NOTICE("You hear the lift bell ring at the [storey_lift_stop_name(s)]."))
		return TRUE
	if (P.moving)
		to_chat(user, SPAN_NOTICE("The lift is already moving."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You call the lift. Wait here for it."))
	P.storey_travel(user, s, FALSE)
	return TRUE

#undef STOREY_LIFT_MAX
#undef STOREY_LIFT_BLOCKED
#undef STOREY_LIFT_OPEN
#undef STOREY_LIFT_FLOOR
#undef STOREY_LIFT_DRIFT
#undef STOREY_LIFT_ARRIVE
#undef STOREY_LIFT_SETTLE
#undef STOREY_LIFT_GLIDE_RANGE
