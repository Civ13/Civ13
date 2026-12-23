// Moving limbs on a turned map (dancing.dm). The core makes a second rig for every
// quarter that some player near has turned to (core/modules/limbs/limb_views.dm);
// their depth images show it to them (creature_depth.dm). Here is what such a rig
// takes over from the first one for Civ13's dances, acts and seats.

/obj/effect/dance_rig/follow(obj/effect/dance_rig/main)
	..()
	dance = main.dance
	acting = main.acting
	holding = main.holding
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
	if (mode == LIMBS_SEAT && seated_at)
		seat_pose = limb_seat_shape(0)
		pose = seat_pose
		settle()
		if (seated_at[7])
			seat_loop()

/obj/effect/dance_rig
	/// world.time until which lean() moves this rig apart from the body it hangs on.
	var/tmp/lean_until = 0

/// Moves this rig of a turned map by the difference between how the body leans on the map and how these players should see it lean. moves is a list of list(transform, time, easing), starting after delay.
/obj/effect/dance_rig/proc/lean(list/moves, delay = 0)
	lean_until = world.time + delay
	if (delay)
		animate(src, transform = matrix(), time = delay, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
	for (var/list/move in moves)
		if (lean_until > world.time)
			animate(transform = move[1], time = move[2], easing = move[3])
		else
			// From where the last motion left it, as the body itself goes on.
			animate(src, transform = move[1], time = move[2], easing = move[3], flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
		lean_until += move[2]

/// Puts this rig straight on the body again when a motion of the whole body is cut short.
/obj/effect/dance_rig/proc/lean_end()
	if (world.time >= lean_until)
		return
	lean_until = 0
	animate(src, transform = matrix(), time = 1, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)

// Moving limbs are drawn for one side of the body and turn only when their next movement begins, up to a whole round of
// it later: until then somebody at a wheel or in a dance would go on facing where they did before the deck came round.
/mob/living/human/carried_round(angle)
	..()
	if (dance_rig)
		dance_rig.carried_round(angle)

/// Turns the limbs with their person, whom the deck underfoot has just carried round by angle, in the middle of whatever they do.
/obj/effect/dance_rig/proc/carried_round(angle)
	if (crew && crew.home_turned_at != world.time)
		crew.home_turned_at = world.time
		crew.home = turn(crew.home, angle)
	home = turn(home, angle)
	if (home_dir)
		home_dir = turn(home_dir, angle)
	facing = turn(facing, angle)
	face_due = null
	for (var/obj/effect/dance_rig/R in rigs()) // this one first, which the others go by
		R.join_in(src)
