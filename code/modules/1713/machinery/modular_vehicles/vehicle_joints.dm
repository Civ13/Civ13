// Moving joints (Space Engineers-style vehicle plan, wave 6): the core and the hinge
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
		for (var/atom/movable/M in T)
			if (istype(M, /obj/effect/pseudovehicle))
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
	for (var/atom/movable/M in from)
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
		for (var/atom/movable/M in T)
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

#undef PISTON_REACH
#undef JOINT_HAND_TIME
