// Moving joints (Space Engineers-style vehicle plan, wave 6): the core, the hinge, the piston, the rotor and folding wings
// ------------------------------------------------------------
// A joint is a vehicle part that moves some of the vehicle's own frames
// between a few set positions. It is not free physics: each kind names its
// positions, which keeps it cheap and saveable.
//
// The core (/obj/structure/vehicle_joint):
//   - stands on one of a vehicle's frames and works the frames its kind
//     chooses (leaf_frames());
//   - moves them only when every tile they swing into is clear (the same kind
//     of check as a turning vehicle's sweep), and only while the vehicle is
//     stopped;
//   - carries along whatever stands on a moving frame;
//   - holds the vehicle still while any joint is out of its stowed position
//     (axis.joints_out, checked in do_vehicle_check() and do_matrix());
//   - is worked by hand, or as a part group function from a lever board or
//     a crew button (vehicle_part_groups.dm).
//
// The hinge folds the vehicle's outer row on one side out by a tile, like a
// tailgate or loading ramp let down: each frame of that row moves one tile
// outward, and the wall on its outer side opens flat so people and carts can
// walk up it. Raising it puts the row and its wall back.
// ============================================================

#define JOINT_HAND_TIME 30 // a hand winch: three seconds to raise or lower

/obj/structure/vehicleparts/frame
	var/list/joint_wall = null // the outer wall a hinge opened flat, to put back when raised (saved)

/obj/structure/vehicleparts/axis
	var/tmp/joints_out = 0 // joints standing out of their stowed position

/obj/structure/vehicle_joint
	name = "vehicle joint"
	desc = "A joint that moves part of a vehicle."
	icon = 'icons/obj/siege_engines.dmi'
	icon_state = "winch"
	anchored = TRUE
	density = FALSE
	layer = 3.1
	var/list/positions = list("stowed", "out")
	var/position = "stowed"      // saved
	var/side_dir = 0             // world direction the joint works toward when it last moved (saved)
	var/tmp/busy = FALSE

/obj/structure/vehicle_joint/after_load()
	..()
	if (position != positions[1])
		addtimer(CALLBACK(src, PROC_REF(count_out_after_load)), 1)

/// Counts this joint as out on its vehicle after a load.
/obj/structure/vehicle_joint/proc/count_out_after_load()
	var/obj/structure/vehicleparts/axis/A = joint_axis()
	if (A)
		A.joints_out++

/// Returns the frame this joint stands on, or null.
/obj/structure/vehicle_joint/proc/joint_frame()
	for (var/obj/structure/vehicleparts/frame/F in get_turf(src))
		if (F.axis)
			return F
	return null

/// Returns the vehicle this joint is fitted to, or null.
/obj/structure/vehicle_joint/proc/joint_axis()
	var/obj/structure/vehicleparts/frame/F = joint_frame()
	return F ? F.axis : null

/// Returns TRUE when position is this joint's stowed position.
/obj/structure/vehicle_joint/proc/is_stowed()
	return position == positions[1]

/// Returns the frames this joint moves, in order, wherever they stand now. Kinds override.
/obj/structure/vehicle_joint/proc/leaf_frames(obj/structure/vehicleparts/axis/A)
	return list()

/// Returns the tile frame F moves to for position pos. Kinds override.
/obj/structure/vehicle_joint/proc/leaf_target(obj/structure/vehicleparts/frame/F, pos)
	return get_turf(F)

/// Returns the frame of vehicle A standing on T, or null.
/proc/vehicle_joint_frame_at(obj/structure/vehicleparts/axis/A, turf/T)
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.axis == A)
			return F
	return null

/// Returns why the frames can't swing into their tiles for pos, or null when they can.
/obj/structure/vehicle_joint/proc/sweep_refusal(obj/structure/vehicleparts/axis/A, list/leaf, pos)
	for (var/obj/structure/vehicleparts/frame/F in leaf)
		var/turf/T = leaf_target(F, pos)
		if (!T)
			return "there is no room for it"
		if (T == get_turf(F))
			continue
		if (T.density)
			return "\the [T] is in the way"
		for (var/atom/movable/M in T) // any storey: vehicle_ground_leaves() checks the storey
			if (istype(M, /obj/effect/pseudovehicle) || vehicle_ground_leaves(M, T, A))
				continue
			if (istype(M, /obj/structure/vehicleparts/frame))
				var/obj/structure/vehicleparts/frame/G = M
				if (G in leaf)
					continue
				return "\the [G] is in the way"
			if (M.density && !(M in leaf))
				return "\the [M] is in the way"
	return null

/// Returns why the joint can't move now, or null.
/obj/structure/vehicle_joint/proc/move_refusal(obj/structure/vehicleparts/axis/A, pos)
	if (!A)
		return "it is not fitted to a vehicle"
	if (busy)
		return "it is already moving"
	if (!(pos in positions))
		return "it has no such position"
	if (pos == position)
		return "it is [pos] already"
	if (A.moving || A.currentspeed)
		return "stop the vehicle first"
	if (A.tipped)
		return "the vehicle lies on its side"
	var/list/leaf = leaf_frames(A)
	if (!leaf.len)
		return "there is nothing for it to move"
	return sweep_refusal(A, leaf, pos)

/// Moves the joint to position pos, by hand when user is given. Returns null, or why it couldn't.
/obj/structure/vehicle_joint/proc/move_to(pos, mob/living/user = null)
	var/obj/structure/vehicleparts/axis/A = joint_axis()
	var/why = move_refusal(A, pos)
	if (why)
		return why
	if (user)
		busy = TRUE
		user.visible_message(SPAN_NOTICE("[user] turns \the [src]'s winch."), SPAN_NOTICE("You turn \the [src]'s winch."))
		var/ok = do_after(user, JOINT_HAND_TIME, src)
		busy = FALSE
		if (!ok)
			return "you stopped"
		A = joint_axis()
		why = move_refusal(A, pos)
		if (why)
			return why
	var/was_stowed = is_stowed()
	var/list/leaf = leaf_frames(A)
	var/list/targets = list()
	for (var/obj/structure/vehicleparts/frame/F in leaf)
		targets[F] = leaf_target(F, pos)
	for (var/obj/structure/vehicleparts/frame/F in leaf)
		move_frame(A, F, targets[F])
	position = pos
	if (was_stowed && !is_stowed())
		A.joints_out++
		joint_opened(A, leaf)
	else if (!was_stowed && is_stowed())
		A.joints_out = max(0, A.joints_out - 1)
		joint_closed(A, leaf)
	joint_moved(A, leaf)
	for (var/obj/structure/vehicleparts/frame/F in leaf)
		F.update_icon()
	A.add_transporting(FALSE)
	playsound(get_turf(src), 'sound/effects/lever.ogg', 40, TRUE)
	update_icon()
	return null

/// Moves frame F of vehicle A to turf T with everything standing on it.
/obj/structure/vehicle_joint/proc/move_frame(obj/structure/vehicleparts/axis/A, obj/structure/vehicleparts/frame/F, turf/T)
	var/turf/from = get_turf(F)
	if (!T || T == from)
		return
	var/list/riders = list()
	for (var/atom/movable/M in from) // any storey: vehicle_ground_leaves() checks the storey
		if (vehicle_ground_leaves(M, from, A))
			continue
		if (M == F || M == A || M.loc != from || istype(M, /obj/effect/pseudovehicle) || istype(M, /atom/movable/lighting_overlay))
			continue
		if (istype(M, /obj/structure/vehicleparts/frame))
			continue
		if (!M.craft_cargo())
			continue
		riders += M
	F.forceMove(T)
	for (var/atom/movable/M in riders)
		M.forceMove(T)

/// Called after the joint first moves out of its stowed position. Kinds override.
/obj/structure/vehicle_joint/proc/joint_opened(obj/structure/vehicleparts/axis/A, list/leaf)
	return

/// Called after the joint returns to its stowed position. Kinds override.
/obj/structure/vehicle_joint/proc/joint_closed(obj/structure/vehicleparts/axis/A, list/leaf)
	return

/// Called after every move, once the frames stand in their new places. Kinds override.
/obj/structure/vehicle_joint/proc/joint_moved(obj/structure/vehicleparts/axis/A, list/leaf)
	return

/// Returns the words for moving to pos, such as "Lower it".
/obj/structure/vehicle_joint/proc/move_words(pos)
	return "Move it [pos]"

/obj/structure/vehicle_joint/attack_hand(mob/living/user)
	if (!ishuman(user) || !within_reach(user, src))
		return
	var/list/options = list()
	for (var/pos in positions)
		if (pos != position)
			options[move_words(pos)] = pos
	var/choice = WWinput(user, "\The [src] is [position].", name, "Cancel", options + list("Cancel"))
	if (!(choice in options) || QDELETED(src) || !within_reach(user, src))
		return
	var/why = move_to(options[choice], user)
	if (why)
		to_chat(user, SPAN_WARNING("You can't: [why]."))

/obj/structure/vehicle_joint/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It is [position]. Use it to move it; the vehicle can't drive until it is [positions[1]] again."))

// Part groups: a lever board or a crew button can work it (vehicle_part_groups.dm).
/obj/structure/vehicle_joint/vehicle_group_functions()
	return list("joint" = "[name]")

/obj/structure/vehicle_joint/vehicle_group_state(function)
	return is_stowed() ? FALSE : TRUE

/obj/structure/vehicle_joint/vehicle_group_apply(function, on)
	if (isnull(on))
		on = is_stowed()
	var/pos = on ? positions[positions.len] : positions[1]
	return !move_to(pos)

// ---- The hinge ----

/obj/structure/vehicle_joint/hinge
	name = "ramp hinge"
	desc = "A winch and a pair of heavy hinges. Fitted to a vehicle's outer row, it lets that row down as a ramp or tailgate."
	positions = list("raised", "lowered")
	position = "raised"

/obj/structure/vehicle_joint/hinge/move_words(pos)
	return pos == "lowered" ? "Lower the ramp" : "Raise the ramp"

/// Returns the frame-relative side name ("front", "back", "left", "right") for world direction d on vehicle A.
/proc/vehicle_side_name(obj/structure/vehicleparts/axis/A, d)
	if (d == A.dir)
		return "front"
	if (d == turn(A.dir, 180))
		return "back"
	if (d == turn(A.dir, 90))
		return "left"
	return "right"

/// Returns the world direction the hinge folds out toward: an outer side of its frame, the back first.
/obj/structure/vehicle_joint/hinge/proc/fold_dir(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!A || !H)
		return 0
	for (var/d in list(turn(A.dir, 180), A.dir, turn(A.dir, 90), turn(A.dir, -90)))
		if (!vehicle_joint_frame_at(A, get_step(H, d)))
			return d
	return 0

/obj/structure/vehicle_joint/hinge/leaf_frames(obj/structure/vehicleparts/axis/A)
	. = list()
	// Once out, it keeps the side it folded toward.
	var/d = is_stowed() ? fold_dir(A) : side_dir
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!d || !H)
		return
	side_dir = d
	// The whole outer row on that side, along the edge both ways from the hinge.
	. += H
	for (var/along in list(turn(d, 90), turn(d, -90)))
		var/turf/T = get_step(H, along)
		var/obj/structure/vehicleparts/frame/F = vehicle_joint_frame_at(A, T)
		while (F && !vehicle_joint_frame_at(A, get_step(F, d)))
			. += F
			T = get_step(T, along)
			F = vehicle_joint_frame_at(A, T)

/obj/structure/vehicle_joint/hinge/leaf_target(obj/structure/vehicleparts/frame/F, pos)
	if (!side_dir)
		return get_turf(F)
	return pos == "lowered" ? get_step(F, side_dir) : get_step(F, turn(side_dir, 180))

/obj/structure/vehicle_joint/hinge/joint_opened(obj/structure/vehicleparts/axis/A, list/leaf)
	var/side = vehicle_side_name(A, side_dir)
	for (var/obj/structure/vehicleparts/frame/F in leaf)
		var/list/W = F.vars["w_[side]"]
		F.joint_wall = islist(W) ? W.Copy() : null
		F.vars["w_[side]"] = list("", FALSE, FALSE, 0, 0, FALSE, FALSE, FALSE)

/obj/structure/vehicle_joint/hinge/joint_closed(obj/structure/vehicleparts/axis/A, list/leaf)
	var/side = vehicle_side_name(A, side_dir)
	for (var/obj/structure/vehicleparts/frame/F in leaf)
		if (islist(F.joint_wall))
			F.vars["w_[side]"] = F.joint_wall
		F.joint_wall = null

// ---- The piston ----
// An extending gangway: its own frame on the vehicle's edge slides straight
// out 1 to 3 tiles on a rack, and a deck runs out behind it so people can
// walk across, over water too. Ladders, outriggers and boarding bridges.

#define PISTON_REACH 3

/obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom
	name = "gangway deck"
	desc = "The deck of a vehicle's extending gangway. Draw the gangway in at its winch."

/obj/structure/vehicle_joint/piston
	name = "extending gangway"
	desc = "A rack-and-pinion gangway with a winch. Fitted to a frame on a vehicle's edge, it runs that frame straight out up to three tiles, with a deck behind it to walk across."
	positions = list("drawn in", "out 1 tile", "out 2 tiles", "out 3 tiles")
	position = "drawn in"

/obj/structure/vehicle_joint/piston/move_words(pos)
	return pos == positions[1] ? "Draw it in" : "Run it [pos]"

/// Returns how many tiles out position pos stands.
/obj/structure/vehicle_joint/piston/proc/reach_of(pos)
	return max(0, positions.Find(pos) - 1)

/// Returns the world direction the gangway runs out toward: an outer side of its frame, the front first.
/obj/structure/vehicle_joint/piston/proc/run_dir(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!A || !H)
		return 0
	for (var/d in list(A.dir, turn(A.dir, 90), turn(A.dir, -90), turn(A.dir, 180)))
		if (!vehicle_joint_frame_at(A, get_step(H, d)))
			return d
	return 0

/obj/structure/vehicle_joint/piston/leaf_frames(obj/structure/vehicleparts/axis/A)
	. = list()
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!H)
		return
	if (is_stowed())
		side_dir = run_dir(A)
	if (side_dir)
		. += H

/// Returns the tile n steps from T toward d.
/proc/vehicle_joint_step(turf/T, d, n)
	for (var/i in 1 to abs(n))
		if (!T)
			return null
		T = get_step(T, n > 0 ? d : turn(d, 180))
	return T

/obj/structure/vehicle_joint/piston/leaf_target(obj/structure/vehicleparts/frame/F, pos)
	if (!side_dir)
		return get_turf(F)
	return vehicle_joint_step(get_turf(F), side_dir, reach_of(pos) - reach_of(position))

/// Returns the tiles from the vehicle's edge out to (not including) the gangway's frame when it stands reach tiles out.
/obj/structure/vehicle_joint/piston/proc/deck_tiles(turf/end, reach)
	. = list()
	var/turf/T = end
	for (var/i in 1 to reach)
		T = get_step(T, turn(side_dir, 180))
		if (!T)
			break
		. += T

/obj/structure/vehicle_joint/piston/sweep_refusal(obj/structure/vehicleparts/axis/A, list/leaf, pos)
	. = ..()
	if (.)
		return
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!H)
		return
	var/turf/end = leaf_target(H, pos)
	for (var/turf/T in deck_tiles(end, reach_of(pos)))
		if (T == get_turf(H))
			continue
		if (T.density)
			return "\the [T] is in the way"
		for (var/atom/movable/M in T) // any storey: vehicle_ground_leaves() checks the storey
			if (vehicle_ground_leaves(M, T, A))
				continue
			if (M.density && !istype(M, /obj/effect/pseudovehicle))
				return "\the [M] is in the way"
			if (istype(M, /obj/structure/vehicleparts/frame))
				return "\the [M] is in the way"

/obj/structure/vehicle_joint/piston/joint_moved(obj/structure/vehicleparts/axis/A, list/leaf)
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!H || !side_dir)
		return
	// Take up the old deck, out to the longest reach, and lay the new one.
	var/turf/T = get_turf(H)
	for (var/obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom/D in T)
		qdel(D)
	for (var/i in 1 to PISTON_REACH * 2)
		T = get_step(T, turn(side_dir, 180))
		if (!T)
			break
		for (var/obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom/D in T)
			qdel(D)
	T = get_turf(H)
	for (var/i in 1 to PISTON_REACH)
		T = get_step(T, side_dir)
		if (!T)
			break
		for (var/obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom/D in T)
			qdel(D)
	for (var/turf/D in deck_tiles(get_turf(H), reach_of(position)))
		new /obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom(D)

/// Returns the gangway decks laid out behind this gangway's frame.
/obj/structure/vehicle_joint/piston/proc/decks()
	. = list()
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!H || !side_dir)
		return
	for (var/turf/T in deck_tiles(get_turf(H), reach_of(position)))
		for (var/obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom/D in T)
			if (!QDELETED(D))
				. += D

// ---- The rotor ----
// A crane turntable: a slewing ring with outriggers. Rigged, its outriggers
// stand out on both sides of the vehicle and hold it still, and a vehicle
// crane on it can work: it hoists like any steam crane and swings loads
// aboard, down beside the vehicle or onto another stopped vehicle.

/obj/structure/vehicle_joint/rotor
	name = "crane turntable"
	desc = "A slewing ring on a heavy plate, with an outrigger at each side. Fitted to a vehicle with a vehicle crane on top, it lets the crane work once the outriggers are down."
	positions = list("stowed", "rigged")
	position = "stowed"

/obj/structure/vehicle_joint/rotor/move_words(pos)
	return pos == "rigged" ? "Lower the outriggers" : "Stow the outriggers"

// It moves no frames: its own frame is the leaf and stays where it is.
/obj/structure/vehicle_joint/rotor/leaf_frames(obj/structure/vehicleparts/axis/A)
	. = list()
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (H)
		. += H

/// Returns the tiles the outriggers stand on: just past the vehicle's sides, in line with the turntable.
/obj/structure/vehicle_joint/rotor/proc/outrigger_feet(obj/structure/vehicleparts/axis/A)
	. = list()
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!A || !H)
		return
	for (var/d in list(turn(A.dir, 90), turn(A.dir, -90)))
		var/turf/T = get_step(H, d)
		while (T && vehicle_joint_frame_at(A, T))
			T = get_step(T, d)
		if (T)
			. += T

/obj/structure/vehicle_joint/rotor/sweep_refusal(obj/structure/vehicleparts/axis/A, list/leaf, pos)
	if (pos != "rigged")
		return null
	var/list/feet = outrigger_feet(A)
	if (feet.len < 2)
		return "there is no room for the outriggers"
	for (var/turf/T in feet)
		if (T.density || istype(T, /turf/floor/beach/water))
			return "the outriggers need firm ground on both sides"
		for (var/atom/movable/M in T) // any storey: vehicle_ground_leaves() checks the storey
			if (istype(M, /obj/effect/pseudovehicle) || vehicle_ground_leaves(M, T, A))
				continue
			if (M.density || istype(M, /obj/structure/vehicleparts/frame))
				return "\the [M] is in the way of an outrigger"
	return null

/// Returns the crane turntable on T fitted to a vehicle, or null.
/proc/vehicle_crane_turntable_at(turf/T)
	for (var/obj/structure/vehicle_joint/rotor/R in T) // any storey: the vehicle frame carries its whole tile
		if (R.joint_axis())
			return R
	return null

/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle
	name = "vehicle crane"
	desc = "A steam crane with a jib that slews right round, built to sit on a crane turntable on a vehicle. Load coal, charcoal or wood, lower the outriggers, then drag an unfastened object within four tiles onto the crane: it swings the load aboard, sets it down beside the vehicle, puts it on another stopped vehicle, or raises or lowers it one level through open air."
	icon = 'icons/obj/vehicles/train_loads.dmi'
	icon_state = "rail_crane"
	base_state = "rail_crane"
	pixel_x = -32
	pixel_y = -32
	layer = 3.3
	reach = 4
	fuel_limit = 30

/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/sling_reach()
	return reach

/// Returns the turntable under the crane, or null.
/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/proc/turntable()
	return vehicle_crane_turntable_at(get_turf(src))

/// Returns why the crane can't work where it stands, or null when it can.
/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/proc/vehicle_problem()
	var/obj/structure/vehicle_joint/rotor/R = turntable()
	if (!R)
		return "\The [src] has to sit on a crane turntable fitted to a vehicle."
	if (R.is_stowed())
		return "Lower the turntable's outriggers first, or the load would tip the vehicle over."
	return null

/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/hauler_ready(mob/living/human/H)
	return ..() && !vehicle_problem()

/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/MouseDrop_T(atom/movable/dropping, mob/living/human/user)
	if (!istype(user) || !istype(dropping) || ismob(dropping) || user.incapacitated() || !within_reach(src, user))
		return
	var/problem = vehicle_problem()
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	return ..()

/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/attack_hand(mob/living/human/H)
	if (!istype(H) || !within_reach(H, src))
		return
	var/obj/structure/vehicle_joint/rotor/R = turntable()
	if (!R)
		to_chat(H, SPAN_WARNING(vehicle_problem()))
		return
	var/list/options = list(R.move_words(R.is_stowed() ? "rigged" : "stowed"))
	if (!R.is_stowed())
		options += "Haul up from below"
	var/choice = options.len == 1 ? options[1] : WWinput(H, "The outriggers are [R.position].", name, "Cancel", options + list("Cancel"))
	if (!(choice in options) || QDELETED(src) || QDELETED(R) || !within_reach(H, src))
		return
	if (choice == "Haul up from below")
		return ..()
	if (busy)
		to_chat(H, SPAN_WARNING("\The [src] is hauling a load."))
		return
	var/why = R.move_to(R.is_stowed() ? "rigged" : "stowed", H)
	if (why)
		to_chat(H, SPAN_WARNING("You can't: [why]."))

/// Returns TRUE when a load can be set down on vehicle deck tile T: nothing solid or living there but the frame itself.
/proc/vehicle_crane_deck_clear(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/atom/movable/M in T) // any storey: vehicle_ground_leaves() checks the storey
		if (istype(M, /obj/structure/vehicleparts) || istype(M, /obj/effect/pseudovehicle) || vehicle_ground_leaves(M, T))
			continue
		if (M.density || isliving(M))
			return FALSE
	return TRUE

/// Returns TRUE while T is still a clear deck tile of vehicle A and A stands still.
/proc/vehicle_crane_deck_ready(turf/T, obj/structure/vehicleparts/axis/A)
	return !QDELETED(A) && vehicle_joint_frame_at(A, T) && !A.moving && !A.currentspeed && vehicle_crane_deck_clear(T)

/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/haul_landing_clear(turf/destination)
	if (locate(/obj/structure/vehicleparts/frame) in destination)
		return vehicle_crane_deck_clear(destination)
	return ..()

// On top of raising and lowering: aboard its own vehicle, down beside it, or
// onto another stopped vehicle, each at the clear tile nearest the load.
/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/haul_choices(atom/movable/load, list/destination_checks = null)
	var/list/choices = ..()
	var/obj/structure/vehicle_joint/rotor/R = turntable()
	var/obj/structure/vehicleparts/axis/mine = R ? R.joint_axis() : null
	var/turf/here = get_turf(src)
	var/turf/from = get_turf(load)
	if (!mine || !here || !from)
		return choices
	var/aboard = vehicle_joint_frame_at(mine, from)
	var/turf/deck = null
	var/turf/ground = null
	var/turf/other = null
	var/obj/structure/vehicleparts/axis/other_axis = null
	for (var/turf/T in range(reach, here))
		if (T == from)
			continue
		var/d = get_dist(T, from)
		var/obj/structure/vehicleparts/frame/F = locate(/obj/structure/vehicleparts/frame) in T
		if (F ? !vehicle_crane_deck_clear(T) : !ledge_landing_clear(T))
			continue
		if (F && F.axis == mine)
			if (!aboard && (!deck || d < get_dist(deck, from)))
				deck = T
		else if (F && F.axis)
			if (F.axis.moving || F.axis.currentspeed)
				continue
			if (!other || d < get_dist(other, from))
				other = T
				other_axis = F.axis
		else if (!F && !istype(T, /turf/floor/beach/water) && (!ground || d < get_dist(ground, from)))
			ground = T
	if (deck)
		choices["Swing it aboard"] = deck
		if (islist(destination_checks))
			destination_checks["Swing it aboard"] = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(vehicle_crane_deck_ready), deck, mine)
	if (other)
		var/label = "Swing it onto the [other_axis.name]"
		choices[label] = other
		if (islist(destination_checks))
			destination_checks[label] = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(vehicle_crane_deck_ready), other, other_axis)
	if (ground && aboard)
		choices["Set it down beside the vehicle"] = ground
	return choices

/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/examine(mob/user, distance)
	..(user, distance)
	var/problem = vehicle_problem()
	if (problem)
		to_chat(user, SPAN_WARNING(problem))

// ---- Folding wings ----
// A wing fold on a plane's wing root folds the outer column of its airframe
// up over the next column in, so a carrier deck or hangar fits more planes.
// Only wing, tailplane and open gear sections fold, and only with nothing
// standing on them; the landing gear on a folded corner moves in under the
// wing root. A folded section stands loose over its neighbour and rides as
// the plane's cargo, so the plane can still taxi, but it can't take off until
// the wings are spread again.

/obj/structure/vehicleparts/frame
	var/wing_folded = FALSE  // a folded wing section standing over its neighbour (saved)
	var/fold_side = ""       // the plane's side it folds out toward: "left" or "right" (saved)
	var/fold_wheel = FALSE   // its landing gear moved in under the wing root while folded (saved)

/// Returns TRUE when M is a frame that rides on a vehicle as cargo: a folded wing section.
/proc/frame_rides_as_cargo(atom/movable/M)
	var/obj/structure/vehicleparts/frame/F = M
	return istype(F) && F.wing_folded && !F.axis

/obj/structure/vehicle_joint/wing_fold
	name = "wing fold"
	desc = "A heavy hinge and locking pins for a plane's wing root. It folds the outer column of the airframe up over the wing root so the plane takes less room on a deck or in a hangar."
	positions = list("spread", "folded")
	position = "spread"
	var/fold_rel = "" // the plane's side it folds: "left" or "right" (saved)

/obj/structure/vehicle_joint/wing_fold/move_words(pos)
	return pos == "folded" ? "Fold the wing" : "Spread the wing"

// Folded wings don't hold the plane still: it may taxi with them up.
/obj/structure/vehicle_joint/wing_fold/count_out_after_load()
	return

/// Returns TRUE for the airframe sections a wing fold may fold.
/proc/wing_fold_section(obj/structure/vehicleparts/frame/F)
	return istype(F, /obj/structure/vehicleparts/frame/car/aircraft/wing) || istype(F, /obj/structure/vehicleparts/frame/car/aircraft/twin_open) || istype(F, /obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane)

/// Returns the world direction of the plane's side rel ("left" or "right") on vehicle A.
/proc/wing_fold_dir(obj/structure/vehicleparts/axis/A, rel)
	return rel == "left" ? turn(A.dir, 90) : turn(A.dir, -90)

/// Returns the side the wing fold folds toward: the one where only one column lies beyond it, the left first.
/obj/structure/vehicle_joint/wing_fold/proc/pick_side(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!A || !H)
		return ""
	for (var/rel in list("left", "right"))
		var/d = wing_fold_dir(A, rel)
		var/turf/T = get_step(H, d)
		if (vehicle_joint_frame_at(A, T) && !vehicle_joint_frame_at(A, get_step(T, d)))
			return rel
	return ""

/// Returns the frames of the plane's column next to the wing fold on its folding side, nose to tail.
/obj/structure/vehicle_joint/wing_fold/proc/panel(obj/structure/vehicleparts/axis/A)
	. = list()
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!A || !H || !fold_rel)
		return
	var/d = wing_fold_dir(A, fold_rel)
	var/turf/start = get_step(H, d)
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.axis != A || !isturf(F.loc))
			continue
		// Same column: in line with start along the plane's length.
		if ((A.dir & (NORTH | SOUTH)) ? F.x == start.x : F.y == start.y)
			. += F

/// Returns the loose folded sections standing over the wing fold's column.
/obj/structure/vehicle_joint/wing_fold/proc/folded_sections(obj/structure/vehicleparts/axis/A)
	. = list()
	var/obj/structure/vehicleparts/frame/H = joint_frame()
	if (!A || !H)
		return
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.axis != A || !isturf(F.loc))
			continue
		if ((A.dir & (NORTH | SOUTH)) ? F.x != H.x : F.y != H.y)
			continue
		for (var/obj/structure/vehicleparts/frame/W in F.loc)
			if (W.wing_folded && !W.axis && W.fold_side == fold_rel)
				. += W

/// Returns why section F can't fold, or null.
/proc/wing_fold_section_refusal(obj/structure/vehicleparts/axis/A, obj/structure/vehicleparts/frame/F)
	if (!wing_fold_section(F))
		return "only wing, tailplane and open gear sections fold, and \the [F] is not one"
	for (var/atom/movable/M in F.loc) // any storey: vehicle_ground_leaves() checks the storey
		if (M == F || M == A || M == F.mwheel || vehicle_ground_leaves(M, F.loc, A) || istype(M, /obj/effect) || istype(M, /atom/movable/lighting_overlay))
			continue
		if (istype(M, /obj/structure/vehicleparts/frame))
			continue
		if (isobj(M) || isliving(M))
			return "clear \the [M] off the wing first"
	return null

/obj/structure/vehicle_joint/wing_fold/move_refusal(obj/structure/vehicleparts/axis/A, pos)
	if (!istype(A, /obj/structure/vehicleparts/axis/aircraft))
		return "it is not fitted to a plane"
	if (busy)
		return "it is already moving"
	if (!(pos in positions))
		return "it has no such position"
	if (pos == position)
		return "the wing is [pos] already"
	var/obj/structure/vehicleparts/axis/aircraft/P = A
	if (P.airborne())
		return "the plane is in the air"
	if (A.moving || A.currentspeed)
		return "stop the plane first"
	if (A.tipped)
		return "the plane lies on its side"
	if (pos == "folded")
		if (!pick_side(A))
			return "it has to stand on the wing root, one section in from the wing tip"
		var/old = fold_rel
		fold_rel = pick_side(A)
		var/list/cols = panel(A)
		fold_rel = old
		if (!cols.len)
			return "there is no wing beyond it"
		for (var/obj/structure/vehicleparts/frame/F in cols)
			var/why = wing_fold_section_refusal(A, F)
			if (why)
				return why
		return null
	var/list/folded = folded_sections(A)
	if (!folded.len)
		return "there is no folded wing over it"
	var/d = wing_fold_dir(A, fold_rel)
	for (var/obj/structure/vehicleparts/frame/W in folded)
		var/turf/T = get_step(W, d)
		if (!T || T.density)
			return "there is no room to spread it"
		for (var/atom/movable/M in T) // any storey: vehicle_ground_leaves() checks the storey
			if (istype(M, /obj/effect) || istype(M, /atom/movable/lighting_overlay) || vehicle_ground_leaves(M, T, A))
				continue
			if (M.density || istype(M, /obj/structure/vehicleparts/frame))
				return "\the [M] is in the way"
	return null

/obj/structure/vehicle_joint/wing_fold/move_to(pos, mob/living/user = null)
	var/obj/structure/vehicleparts/axis/A = joint_axis()
	var/why = move_refusal(A, pos)
	if (why)
		return why
	if (user)
		busy = TRUE
		user.visible_message(SPAN_NOTICE("[user] pulls the locking pins on \the [src]."), SPAN_NOTICE("You pull the locking pins on \the [src]."))
		var/ok = do_after(user, JOINT_HAND_TIME, src)
		busy = FALSE
		if (!ok)
			return "you stopped"
		A = joint_axis()
		why = move_refusal(A, pos)
		if (why)
			return why
	if (pos == "folded")
		fold(A)
	else
		spread(A)
	position = pos
	playsound(get_turf(src), 'sound/effects/lever.ogg', 40, TRUE)
	update_icon()
	return null

/// Folds the outer column of plane A up over the wing root's column.
/obj/structure/vehicle_joint/wing_fold/proc/fold(obj/structure/vehicleparts/axis/A)
	fold_rel = pick_side(A)
	var/d = wing_fold_dir(A, fold_rel)
	var/back = turn(d, 180)
	var/list/cols = panel(A)
	for (var/obj/structure/vehicleparts/frame/F in cols)
		var/turf/inner = get_step(F, back)
		var/obj/structure/vehicleparts/frame/N = vehicle_joint_frame_at(A, inner)
		var/obj/structure/vehicleparts/movement/M = F.mwheel
		if (M && N && !N.mwheel)
			SET_LAZY_ON(F, mwheel, null)
			SET_LAZY_ON(N, mwheel, M)
			SET_LAZY_ON(M, connected, N)
			M.forceMove(inner)
			F.fold_wheel = TRUE
		A.components -= F
		SET_LAZY_ON(F, axis, null)
		F.wing_folded = TRUE
		F.fold_side = fold_rel
		F.density = FALSE
		F.layer = MOB_LAYER + 0.1
		F.forceMove(inner)
	wing_fold_settle(A)

/// Lays the folded sections over the wing root back out and joins them to plane A again.
/obj/structure/vehicle_joint/wing_fold/proc/spread(obj/structure/vehicleparts/axis/A)
	var/d = wing_fold_dir(A, fold_rel)
	for (var/obj/structure/vehicleparts/frame/W in folded_sections(A))
		var/turf/inner = get_turf(W)
		var/turf/T = get_step(W, d)
		var/obj/structure/vehicleparts/frame/N = vehicle_joint_frame_at(A, inner)
		W.forceMove(T)
		W.dir = A.dir
		W.density = initial(W.density)
		W.layer = initial(W.layer)
		W.wing_folded = FALSE
		W.fold_side = ""
		SET_LAZY_ON(W, axis, A)
		A.components |= W
		if (W.fold_wheel && N && N.mwheel)
			var/obj/structure/vehicleparts/movement/M = N.mwheel
			SET_LAZY_ON(N, mwheel, null)
			SET_LAZY_ON(W, mwheel, M)
			SET_LAZY_ON(M, connected, W)
			M.forceMove(T)
		W.fold_wheel = FALSE
	wing_fold_settle(A)

/// Rebuilds plane A's corners and turning square after its footprint changed, keeping its controls on the front-left frame.
/proc/wing_fold_settle(obj/structure/vehicleparts/axis/A)
	A.check_corners()
	var/obj/structure/vehicleparts/frame/front_left = A.corners[2]
	if (istype(front_left) && get_turf(A) != get_turf(front_left))
		A.forceMove(get_turf(front_left))
	A.settle_after_split()
	A.add_transporting(FALSE)

/// Returns why plane A can't take off with a wing folded, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/wing_fold_refusal()
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/vehicleparts/frame/W in F.loc)
			if (W.wing_folded && !W.axis)
				return "A wing is folded. Spread the wings before taking off."
	return null

/obj/structure/vehicle_joint/wing_fold/examine(mob/user)
	..()
	if (position == "folded")
		to_chat(user, SPAN_NOTICE("The plane can taxi with the wing folded, but it can't take off."))

// A folded section left behind when its wing fold is gone drops loose.
/obj/structure/vehicle_joint/wing_fold/Destroy()
	if (position == "folded")
		var/obj/structure/vehicleparts/axis/A = joint_axis()
		for (var/obj/structure/vehicleparts/frame/W in folded_sections(A))
			W.wing_folded = FALSE
			W.density = initial(W.density)
			W.layer = initial(W.layer)
	return ..()

#undef PISTON_REACH
#undef JOINT_HAND_TIME
