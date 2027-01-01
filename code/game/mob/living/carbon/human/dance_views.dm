// Moving limbs on a turned map (dancing.dm). The core makes a second rig for every
// quarter that some player near has turned to (core/modules/limbs/limb_views.dm);
// their depth images show it to them (creature_depth.dm). Here is what such a rig
// takes over from the first one for Civ13's dances, acts and seats.

/// Bitmask of cardinal directions currently used by any client's creature_depth view, cached per tick.
var/global/dance_viewed_dirs = 0
var/global/dance_viewed_at = -1

/proc/dance_active_quarters()
	if (dance_viewed_at == world.time)
		return dance_viewed_dirs
	dance_viewed_at = world.time
	var/mask = 0
	for (var/client/C in clients)
		if (!C.mob)
			continue
		if (C.free_view && !C.free_view.flat() && (C.free_view.person_bearing() %% 90))
			continue
		mask |= C.creature_depth_top()
	if (length(discord_watched_bodies()))
		mask |= NORTH
	if (!mask)
		mask = clients.len ? LIMB_QUARTERS_NONE : NORTH
	dance_viewed_dirs = mask
	return mask

/obj/effect/dance_rig/on_cut_state_changed(is_cut)
	if (is_cut)
		release_mob_target()
	else
		restore_mob_target()

/obj/effect/dance_rig/put_on(datum/limb_state/state, list/over_hands, new_hem)
	..()
	page_look()

/obj/effect/dance_rig/note_holds()
	for (var/s in list("r", "l"))
		held_layer(s)
	..()
	page_look()

// In-hand pictures have a layer over the body they were drawn for. In the limbs the pieces say what lies in front
// (held_rests() in limb_acts.dm), and a client that draws them directly has people at other layers.
/// Leaves the picture of what a hand holds where its piece is.
/obj/effect/dance_rig/proc/held_layer(s)
	var/obj/effect/limb_piece/held = pieces["[s]_held"]
	var/image/I = held_images?[s]
	if (!istype(I) || !length(held.overlays))
		return
	var/image/shown = held.overlays[1]
	if (shown.layer == FLOAT_LAYER)
		return
	var/mutable_appearance/look = new(I)
	look.layer = FLOAT_LAYER
	held.overlays = list(look)

/obj/effect/dance_rig/follow(obj/effect/dance_rig/main)
	..()
	dance = main.dance
	acting = main.acting
	holding = main.holding
	work_over = main.work_over
	lowered = main.lowered
	seated_at = main.seated_at
	home = turn(main.home, by)
	leads = main.leads
	slot = main.slot
	if (crew != main.crew)
		crew = main.crew
	if (partner != main.partner)
		SET_WEAK(partner, main.partner)

/obj/effect/dance_rig/join_in(obj/effect/dance_rig/main)
	main.hold_shown = null // a stance is struck again, for this side too
	..()
	if (mode == LIMBS_SEAT && seated_at && !low)
		seat_pose = limb_seat_shape(0)
		pose = seat_pose
		settle()
		if (seated_at[7])
			seat_loop()

/obj/effect/dance_rig
	/// world.time until which lean_views() moves this rig apart from the body it hangs on.
	var/tmp/lean_until = 0

/// Moves what players with a turned map see of this body by the difference between how it leans on the map and how they should see it lean. by_quarter has "90", "180" and "270" = a list of list(transform, time, easing), starting after delay.
/obj/effect/dance_rig/proc/lean_views(list/by_quarter, delay = 0)
	if (direct_vis)
		to_direct(FALSE)
	for (var/obj/effect/dance_rig/V in views)
		if (V.direct_vis)
			V.to_direct(FALSE)
		V.lean_until = limb_lean(V, by_quarter["[V.by]"], delay)
	for (var/obj/effect/limb_between/V in betweens)
		if (V.direct_vis)
			V.to_direct(FALSE)
		// From between two quarters it goes as far as it does from each.
		var/list/one = by_quarter["[V.first.by]"]
		var/list/two = by_quarter["[V.second.by]"]
		var/list/moves = list()
		for (var/i = 1 to length(one || two))
			var/list/A = one?[i]
			var/list/B = two?[i]
			var/matrix/from_one = A ? A[1] : matrix()
			var/matrix/from_two = B ? B[1] : matrix()
			var/list/timing = A || B
			moves += list(list(from_one * (V.w1 * V.w1) + from_two * (V.w2 * V.w2), timing[2], timing[3]))
		V.lean_until = limb_lean(V, moves, delay)

/// Runs moves on one of them and returns until when it leans now.
/proc/limb_lean(atom/movable/seen, list/moves, delay = 0)
	. = world.time + delay
	if (delay)
		animate(seen, transform = matrix(), time = delay, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
	for (var/list/move in moves)
		if (. > world.time)
			animate(transform = move[1], time = move[2], easing = move[3])
		else
			// From where the last motion left it, as the body itself goes on.
			animate(seen, transform = move[1], time = move[2], easing = move[3], flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
		. += move[2]

/// Puts what players with a turned map see straight on the body again when a motion of the whole body is cut short.
/obj/effect/dance_rig/proc/lean_end()
	if (direct_vis)
		to_direct(FALSE)
	for (var/obj/effect/dance_rig/V in views)
		if (V.direct_vis)
			V.to_direct(FALSE)
		if (world.time < V.lean_until)
			V.lean_until = 0
			animate(V, transform = matrix(), time = 1, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
	for (var/obj/effect/limb_between/V in betweens)
		if (V.direct_vis)
			V.to_direct(FALSE)
		if (world.time < V.lean_until)
			V.lean_until = 0
			animate(V, transform = matrix(), time = 1, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)

// Moving limbs are drawn for one side of the body and turn only when their next movement begins, up to a whole round of
// it later: until then somebody at a wheel or in a dance would go on facing where they did before the deck came round.
/mob/living/human/carried_round(angle)
	if (posture_drawn_dir || fall_pose)
		if (facing_dir)
			facing_dir = turn(facing_dir, angle)
		if (posture_drawn_dir)
			posture_side = turn(posture_side, angle)
			if (prone && !lying)
				posture_side = prone_facing_dir(posture_side)
		else
			dir = turn(dir, angle)
			posture_side = dir
		if (fall_pose)
			fall_carried_round(angle)
		else
			dir = posture_drawn_dir
			update_posture_transform()
	else
		..()
	if (dance_rig)
		dance_rig.carried_round(angle)
	if (limb_stills)
		limbs_turned() // who stands still, seen at an angle

/// Turns the limbs with their person, whom the deck underfoot has just carried round by angle, in the middle of whatever they do.
/obj/effect/dance_rig/proc/carried_round(angle)
	if (crew && crew.home_turned_at != world.time)
		crew.home_turned_at = world.time
		crew.home = turn(crew.home, angle)
	home = turn(home, angle)
	if (home_dir)
		home_dir = turn(home_dir, angle)
	facing = turn(facing, angle)
	face_dirty = TRUE // else face() finds the body turned that way already and leaves its pieces as they were cut
	face_due = null
	for (var/obj/effect/dance_rig/R in rigs()) // this one first, which the others go by
		R.join_in(src)
