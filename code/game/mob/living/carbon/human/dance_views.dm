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
