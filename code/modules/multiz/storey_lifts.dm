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
// The ride is drawn, for players nearby only (lift_rides.dm). The flat map has
// the car, its floor and its riders drift the way they go while it is wound
// (pixel_z), and a rider's camera goes with them, so the world slides past. At
// the new storey they glide in from the far side and settle. A tilted view has
// them go all the way from the one floor to the other. They are put on the new
// storey a little before the end of the time the ride takes, and the rest of it
// is drawn there. A ride that stops short eases back. The drawing never changes
// where anything is.

// Storeys a car rides up or down its shaft from where it stands: every storey a house can have.
#define STOREY_LIFT_MAX BUILDING_TIER_STEEL
#define STOREY_LIFT_BLOCKED 0
#define STOREY_LIFT_OPEN 1
#define STOREY_LIFT_FLOOR 2
// Pixels the car drifts the way it goes while it is wound.
#define STOREY_LIFT_DRIFT 10
// Pixels short of the new storey it glides in from.
#define STOREY_LIFT_ARRIVE 8
// Deciseconds a car that stops short takes to ease back, and somebody who steps off it on its way to stand on the floor.
#define STOREY_LIFT_SETTLE 5
#define STOREY_LIFT_STEP_OFF 3
// Tiles within which a player has to be for the ride to be drawn.
#define STOREY_LIFT_GLIDE_RANGE 12

/obj/structure/lift_platform
	// What the ride is drawing, while it is wound: atom = its pixel_z before the ride.
	var/tmp/list/storey_glide_bases = null
	// When the car comes to rest at the storey it has been put on (world.time).
	var/tmp/storey_rests_at = 0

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
	if (in_motion() || QDELETED(user) || (rider && !freight_operator(user)) || persistence_save_in_progress)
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
	var/last = lift_ride_last(time) // of it, once they are on the new storey
	storey_glide_depart(list(src, storey_car_floor(from)) + riders(), s, time)
	var/done = do_after(user, time - last, rider ? src : user)
	if (D && !QDELETED(D))
		D.run_icon(FALSE)
	moving = FALSE
	if (QDELETED(src) || QDELETED(user) || !done || loc != start || storey_fitting != from || (rider && !freight_operator(user)))
		storey_glide_back()
		return FALSE
	return storey_finish_travel(user, s, time)

/// Returns whether the car is on its way, or still seen to be.
/obj/structure/lift_platform/proc/in_motion()
	return moving || world.time < storey_rests_at

/// Completes a ride to storey s, which takes time deciseconds in all, after the wait, with a fresh look at the shaft and the load. Returns TRUE on arrival.
/obj/structure/lift_platform/proc/storey_finish_travel(mob/living/user, s, time)
	var/list/carried = riders()
	var/from = storey_fitting
	var/refusal = storey_load_refusal(carried)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		storey_glide_back()
		return FALSE
	for (var/mob/living/M in loc) // any storey: the storey is checked below
		if (!(M in carried) && storey_of(M) == s)
			to_chat(user, SPAN_WARNING("[M] is standing in the way at the [storey_lift_stop_name(s)]."))
			storey_glide_back()
			return FALSE
	var/list/rides = list() // whoever is put on another floor is taken out of theirs
	for (var/atom/movable/A in list(src) + carried)
		rides[A] = lift_ride_of(A)
	if (!(s in storey_stops()) || !storey_lift_arrive(s, carried))
		to_chat(user, SPAN_WARNING("The shaft is blocked."))
		storey_glide_back()
		return FALSE
	for (var/mob/living/M in carried)
		M.storey_lift_hides()
	storey_rests_at = world.time + lift_ride_last(time)
	var/obj/structure/loft/lift_car/floor = storey_car_floor(s)
	if (floor)
		rides[floor] = rides[src]
	storey_glide_settle(list(src, floor) + carried, rides, from, time)
	visible_message(SPAN_NOTICE("\The [src] stops at the [storey_lift_stop_name(s)]."))
	return TRUE

/// Hides this mob, which a lift has just taken up a storey, from the room below: it is gone from there with the car.
/mob/living/proc/storey_lift_hides()
	return

/mob/living/human/storey_lift_hides()
	loft_hide_from_below()

/mob/living/simple_animal/storey_lift_hides()
	npc_loft_hide()

/// Returns TRUE when a player is within STOREY_LIFT_GLIDE_RANGE of T on its level, so a ride there is worth drawing.
/proc/storey_lift_glide_watched(turf/T)
	if (!T)
		return FALSE
	for (var/client/C in clients)
		var/turf/there = get_turf(C.mob)
		if (there && there.z == T.z && get_dist(T, there) <= STOREY_LIFT_GLIDE_RANGE)
			return TRUE
	return FALSE

/// Returns the client whose camera rides along with A over the flat map, or null (nobody playing it, or looking through a scope, or in a tilted view, which goes along by itself).
/proc/storey_lift_glide_camera(atom/movable/A)
	var/mob/living/human/H = A
	if (!istype(H) || !H.client || H.looking || H.client.pixel_x || H.client.pixel_y || H.client.view_squash != 1)
		return null
	return H.client

/// Has what rides this lift (parts: the car, its floor, its riders) be drawn on its way to storey s while it is wound, for a ride of time deciseconds in all.
/obj/structure/lift_platform/proc/storey_glide_depart(list/parts, s, time)
	storey_glide_bases = null
	if (storey_lift_glide_watched(get_turf(src)))
		storey_glide_start(parts, s, time)

/// Does that for whoever watches, keeping each part's pixel_z to put back.
/obj/structure/lift_platform/proc/storey_glide_start(list/parts, s, time)
	storey_glide_bases = list()
	var/from = storey_fitting
	for (var/atom/movable/A in parts)
		if (QDELETED(A) || (A in storey_glide_bases))
			continue
		storey_glide_bases[A] = A.pixel_z
		lift_ride_leave(A, from, s, time, time - lift_ride_last(time), s > from ? STOREY_LIFT_DRIFT : -STOREY_LIFT_DRIFT)
		storey_glide_slide(A, storey_glide_bases[A])
	storey_ride_show(storey_glide_bases)

/// Slides A over the flat map as the ride it is drawn in goes, with the camera of its player. base: its pixel_z at rest.
/obj/structure/lift_platform/proc/storey_glide_slide(atom/movable/A, base)
	var/datum/storey_climb/lift/ride = lift_ride_of(A)
	if (!ride)
		A.pixel_z = base
		return
	ride.slide(A, base)
	var/client/C = storey_lift_glide_camera(A)
	if (C)
		ride.slide(C)

/// Lets parts of a ride that is not finished ease back to where they stand: all of them, if none are named.
/obj/structure/lift_platform/proc/storey_glide_back(list/parts = storey_glide_bases)
	var/list/bases = storey_glide_bases
	if (parts == bases)
		storey_glide_bases = null
	if (!bases)
		return
	var/list/back = list()
	for (var/atom/movable/A in parts)
		if (QDELETED(A))
			continue
		lift_ride_return(A, STOREY_LIFT_SETTLE)
		storey_glide_slide(A, bases[A])
		back += A
	storey_ride_show(back)

/// Has parts, which have just been put on the storey this lift is at now, be drawn on the rest of their way there from storey from. rides: what each was drawn in until then. time: how long the whole ride takes.
/obj/structure/lift_platform/proc/storey_glide_settle(list/parts, list/rides, from, time)
	var/list/bases = storey_glide_bases
	if (!bases)
		return
	storey_glide_back(bases - parts) // whoever is not on it any more
	storey_glide_bases = null
	var/last = lift_ride_last(time)
	var/list/drawn = list()
	for (var/atom/movable/A in parts)
		if (QDELETED(A))
			continue
		lift_ride_arrive(A, rides[A], from, storey_fitting, time, time - last, storey_fitting > from ? -STOREY_LIFT_ARRIVE : STOREY_LIFT_ARRIVE)
		storey_glide_slide(A, (A in bases) ? bases[A] : A.pixel_z)
		drawn += A
		var/mob/M = A
		if (ismob(M) && M.client)
			M.client.move_delay = max(M.client.move_delay, world.time + last)
	storey_ride_show(drawn, TRUE)

// Whoever steps off the car on its way is let down to the floor as they go.
/obj/structure/lift_platform/Uncrossed(atom/movable/AM)
	. = ..()
	if (AM.loc == loc || !AM.storey_climb || !lift_ride_of(AM))
		return
	lift_ride_return(AM, STOREY_LIFT_STEP_OFF, FALSE)
	if (AM in storey_glide_bases)
		AM.pixel_z = storey_glide_bases[AM]
		storey_glide_bases -= AM
	else
		animate(AM, flags = ANIMATION_END_NOW)
	var/client/C = storey_lift_glide_camera(AM)
	if (C)
		C.pixel_z = 0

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
	if (P.in_motion())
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
#undef STOREY_LIFT_STEP_OFF
#undef STOREY_LIFT_GLIDE_RANGE
