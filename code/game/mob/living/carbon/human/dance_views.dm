// Moving limbs on a turned map (dancing.dm). The client turns every picture with
// the map: to a player whose map is turned a quarter, someone facing south shows
// their side. The pieces of a rig are cut and moved for one side of the body, so
// every quarter that some player near has turned to gets a second rig, made when
// that player first looks (seen_from) and shown to them by their depth images
// (creature_depth.dm).
//
// A second rig never decides anything. Whatever moves the limbs asks rigs() for
// the first one and the others, and gives each the pose for its own facing.

/// Tenths of a second a side is kept after the last player looked from there.
#define VIEW_KEPT 100

/// A rig as players see it whose map is turned by a quarter, a half or three.
/obj/effect/dance_rig/view
	/// When a player last looked from this side.
	var/looked = 0

/// Returns the rig for players whose map is turned by so many degrees, made now if need be.
/obj/effect/dance_rig/proc/seen_from(degrees)
	if (!degrees || !owner)
		return src
	var/obj/effect/dance_rig/view/V = null
	for (V in views)
		if (V.by == degrees)
			V.looked = world.time
			return V
	V = new(null, owner, degrees)
	V.looked = world.time
	V.to_picture(TRUE)
	LAZYADD(views, V)
	V.follow(src)
	V.hem = hem
	V.wide = wide
	dress(V)
	V.join_in(src)
	return V

/// Returns this rig and those for turned maps, which are told what it is doing. One that nobody has looked at for a while goes.
/obj/effect/dance_rig/proc/rigs()
	. = list(src)
	for (var/obj/effect/dance_rig/view/V in views)
		if (world.time > V.looked + VIEW_KEPT)
			views -= V
			qdel(V)
			continue
		V.follow(src)
		. += V

/// Takes over what the first rig is doing.
/obj/effect/dance_rig/view/proc/follow(obj/effect/dance_rig/main)
	mode = main.mode
	dance = main.dance
	grip = main.grip
	acting = main.acting
	holding = main.holding
	lowered = main.lowered
	gait = main.gait
	seated_at = main.seated_at
	base_layer = main.base_layer
	home = turn(main.home, by)
	rounds = main.rounds
	leads = main.leads
	slot = main.slot
	if (crew != main.crew)
		crew = main.crew
	if (partner != main.partner)
		SET_WEAK(partner, main.partner)

/// Puts the limbs where they are in what the first rig is in the middle of.
/obj/effect/dance_rig/view/proc/join_in(obj/effect/dance_rig/main)
	pose = main.pose
	main.hold_shown = null // a stance is struck again, for this side too
	var/way = turn(main.facing, by)
	if (mode == LIMBS_DANCE && main.steps && main.step_now)
		plan_round()
		for (var/i = 1 to main.step_now)
			var/list/move = steps[i]
			way = move[3] || way
			pose = move[4] || pose
		pixel_w = pose["x"]
		pixel_z = pose["y"]
	face(way)
	switch (mode)
		if (LIMBS_GAIT)
			if (gait)
				gait_loop(main.gait_phase(), main.gait_round, main.acting || main.holding)
				return
		if (LIMBS_SEAT)
			if (seated_at)
				seat_pose = limb_seat_shape(0)
				pose = seat_pose
				if (seated_at[7])
					seat_loop()
					return
	settle()

/// Lets go of the couple or group without breaking it up.
/obj/effect/dance_rig/view/leave_group()
	SET_WEAK(partner, null)
	crew = null

#undef VIEW_KEPT
