// How a Pilot's jumpkit, launchers and grenades are drawn in use.
//
// pilot_mobility.dm and arsenal.dm take whoever uses them to another tile, or hurt their target, at once. Here the
// picture follows: a boost is a bow through the air on two flames, a power slide goes along the ground feet first, and a
// grapple pulls them down its line. The pictures come from tests/sprites/create_frontier_effects.py.

#define PILOT_BOOST_TIME 6
#define PILOT_BOOST_BOW 15 // pixels high
#define PILOT_WALLRUN_LEAN 18 // degrees leaned away from the wall face
#define PILOT_WALLRUN_HUG 7 // world pixels toward the wall face in 2.5D
#define PILOT_WALLJUMP_BOW 18 // pixels high in flat 2D wall-to-wall arc
#define PILOT_SLIDE_PACE 12 // pixels a tenth of a second
#define PILOT_GRAPPLE_PACE 26
#define PILOT_THROW_PACE 34

/mob/living/human
	/// The slide their picture, or the Titan they are in, is in now: list(pixels off their place to the east, to the north, start, start_tod, time).
	var/tmp/list/glide = null
	/// Whether glide_camera() is running.
	var/tmp/glide_carried = FALSE

/// Has their camera go along with this slide of the picture it follows.
/mob/living/human/proc/glide_seen(list/slide)
	glide = slide
	free_view_step_slide(slide[1], slide[2], slide[5])
	glide_camera()

/// Keeps their camera on the picture until its slide ends. A client drops an animation of its own offset now and then, so it is told anew each tick.
/mob/living/human/proc/glide_camera()
	set waitfor = FALSE
	if (glide_carried)
		return
	glide_carried = TRUE
	while (!QDELETED(src) && glide)
		var/left = 1 - slide_elapsed(glide[3], glide[4]) / glide[5]
		if (left <= 0)
			break
		if (client && client.eye == src)
			var/list/at = step_lag_screen(glide[1] * left, glide[2] * left, client.dir)
			client.pixel_w = at[1]
			client.pixel_z = at[2]
			animate(client, pixel_w = 0, pixel_z = 0, time = glide[5] * left)
		sleep(world.tick_lag)
	glide = null
	glide_carried = FALSE

/// Slides their picture over time from tile from to the one they stand on.
/mob/living/human/proc/glide_from(turf/from, time)
	if (!isturf(from) || !isturf(loc) || from == loc || from.z != z)
		return FALSE
	var/dx = (x - from.x) * 32
	var/dy = (y - from.y) * 32
	// What is left of their last step is over.
	human_subtile_smooth_time = 0
	if (client)
		client.move_delay = max(client.move_delay, world.time + time)
	else
		human_tile_slide_claim()
		human_tile_slide_time = 0
	if (!core_hooks().maps_turned())
		pixel_w = 0
		pixel_z = 0
	tile_slide_draw(src, dx, dy, -dx, -dy, time)
	glide_seen(list(-dx, -dy, world.time, world.timeofday, time))
	return TRUE

/// Draws a jumpkit boost from tile from.
/mob/living/human/proc/boost_drawn(turf/from)
	new /obj/effect/frontier/small/puff(from)
	if (!glide_from(from, PILOT_BOOST_TIME))
		return
	limb_act("jump")
	body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(0, PILOT_BOOST_BOW, 9, 1, PILOT_BOOST_TIME * 0.5, QUAD_EASING | EASE_OUT),
		list(0, 0, 0, 1, PILOT_BOOST_TIME * 0.5, QUAD_EASING | EASE_IN),
		list(0, -1, 0, 0.9, 1, LINEAR_EASING),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT)), way = dir)
	var/obj/effect/frontier/small/boost/B = new(loc)
	B.fly_from(from, PILOT_BOOST_TIME, 0, PILOT_BOOST_BOW)
	addtimer(CALLBACK(src, PROC_REF(touch_down)), PILOT_BOOST_TIME)

/// Kicks up dust where they come down.
/mob/living/human/proc/touch_down()
	if (isturf(loc))
		new /obj/effect/frontier/small/puff(loc)

/// Returns how many pixels above the ground this Pilot is lifted in 2.5D free_view while wallrunning or wall-jumping.
/mob/living/human/view_flies()
	return pilot_wallrun_height

/// Returns the world-pixel horizontal offset list(east, north) pressing a wallrunning Pilot onto the wall face in 2.5D, or null.
/mob/living/human/proc/pilot_wallrun_offset()
	RETURN_TYPE(/list)
	if (!pilot_wallrun_active || !pilot_wallrun_side)
		return null
	switch (pilot_wallrun_side)
		if (EAST)
			return list(PILOT_WALLRUN_HUG, 0)
		if (WEST)
			return list(-PILOT_WALLRUN_HUG, 0)
		if (NORTH)
			return list(0, PILOT_WALLRUN_HUG)
		if (SOUTH)
			return list(0, -PILOT_WALLRUN_HUG)
	return null

/// Updates every active 2.5D free_view that currently draws this Pilot so lift and wall-face offset take effect at once.
/mob/living/human/proc/pilot_wallrun_refresh_views()
	if (!length(clients))
		return
	for (var/client/C as anything in clients)
		var/datum/free_view/V = C.free_view
		if (V && V.creatures && V.creatures[src])
			V.creature_picture(src)

/// Spawns wall-scuff dust/sparks along the wall side while wallrunning.
/mob/living/human/proc/wallrun_sparks_drawn(side = 0)
	if (!isturf(loc))
		return
	var/obj/effect/frontier/small/puff/P = new(loc)
	if (side & EAST)
		P.pixel_w += 6
	else if (side & WEST)
		P.pixel_w -= 6
	else if (side & NORTH)
		P.pixel_z += 6
	else if (side & SOUTH)
		P.pixel_z -= 4

/// Holds the Pilot's elevated, wall-leaning posture in both flat 2D and 2.5D.
/mob/living/human/proc/wallrun_pose_drawn(side = 0)
	if (!isturf(loc) || !side)
		return
	var/flat_lift = core_hooks().maps_turned() ? 4 : max(8, pilot_wallrun_height)
	var/flat_hug = core_hooks().maps_turned() ? 0 : 4
	body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(flat_hug, flat_lift, -PILOT_WALLRUN_LEAN, 1, 1.5, QUAD_EASING | EASE_OUT),
		list(flat_hug, flat_lift, -PILOT_WALLRUN_LEAN, 1, 5, LINEAR_EASING),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN)), way = side)

/// Draws them kicking off the wall for a wallrun.
/mob/living/human/proc/wall_kick_drawn(side = 0)
	if (!isturf(loc))
		return
	limb_act("jump")
	if (side)
		wallrun_pose_drawn(side)
		wallrun_sparks_drawn(side)
	else
		body_motion_jump()
		new /obj/effect/frontier/small/puff(loc)

/// Draws a 2.5D parabolic wall-to-wall kick-off arc from tile from toward the new wall (or open ground).
/mob/living/human/proc/wall_jump_drawn(turf/from, old_side, new_side, time)
	if (!isturf(from) || !isturf(loc))
		return
	var/obj/effect/frontier/small/puff/kick_puff = new(from)
	if (old_side & EAST)
		kick_puff.pixel_w += 6
	else if (old_side & WEST)
		kick_puff.pixel_w -= 6
	if (!glide_from(from, time))
		return
	limb_act("jump")
	var/bow = core_hooks().maps_turned() ? 6 : PILOT_WALLJUMP_BOW
	if (new_side)
		var/end_lift = core_hooks().maps_turned() ? 4 : max(8, pilot_wallrun_height)
		body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
			list(0, bow, 12, 1, time * 0.5, QUAD_EASING | EASE_OUT),
			list(0, end_lift, 6, 1, time * 0.5, QUAD_EASING | EASE_IN),
			list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT)), way = dir)
	else
		body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
			list(0, bow, 12, 1, time * 0.5, QUAD_EASING | EASE_OUT),
			list(0, 0, 0, 1, time * 0.5, QUAD_EASING | EASE_IN),
			list(0, -1, 0, 0.9, 1, LINEAR_EASING),
			list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT)), way = dir)
	var/obj/effect/frontier/small/boost/B = new(loc)
	B.fly_from(from, time, 0, PILOT_BOOST_BOW)

/// Draws the Pilot dropping off the wall back to ground level with landing dust.
/mob/living/human/proc/wallrun_drop_drawn(show_dust = TRUE)
	if (QDELETED(src))
		return
	if (show_dust && isturf(loc))
		new /obj/effect/frontier/small/puff(loc)
	if (isturf(loc) && stat == CONSCIOUS && !lying && !prone)
		body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
			list(0, -1, 0, 0.92, 1, LINEAR_EASING),
			list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT)))
	else
		update_posture_transform()

/// Draws a power slide from tile from, with the dust it leaves.
/mob/living/human/proc/slide_drawn(turf/from)
	var/turf/onto = loc
	if (!isturf(from) || !isturf(onto))
		return
	var/tiles = max(1, get_dist(from, onto))
	var/time = tiles * 32 / PILOT_SLIDE_PACE
	if (!glide_from(from, time))
		return
	limb_act("kick")
	body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(0, -3, -42, 1, 1.5, QUAD_EASING | EASE_OUT, 0.72),
		list(0, -3, -42, 1, max(1, time - 3), LINEAR_EASING, 0.72),
		list(0, 0, 0, 1, 3, SINE_EASING | EASE_IN)), way = dir)
	var/turf/T = from
	for (var/i = 0 to tiles - 1)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(frontier_puff), T), i * 32 / PILOT_SLIDE_PACE)
		T = get_step(T, dir)

/// Kicks up a little dust on T.
/proc/frontier_puff(turf/T)
	if (isturf(T))
		new /obj/effect/frontier/small/puff(T)

/// Draws a grapple that has pulled them from tile from, with its hook in tile onto.
/mob/living/human/proc/grapple_drawn(turf/from, turf/onto)
	var/turf/end = loc
	if (!isturf(from) || !isturf(end))
		return
	var/tiles = max(1, get_dist(from, end))
	var/time = tiles * 32 / PILOT_GRAPPLE_PACE
	if (!glide_from(from, time))
		return
	limb_act("level")
	body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(0, 4, 24, 1, time * 0.4, QUAD_EASING | EASE_OUT),
		list(0, 3, 18, 1, time * 0.6, LINEAR_EASING),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN)), way = dir)
	// The line is one piece for each tile, and each goes as they come by.
	var/turf/T = from
	for (var/i = 0 to tiles)
		var/obj/effect/frontier/strand/S = new(T)
		S.lie_along(dir)
		S.last_for(max(1, (i + 0.15) / tiles * time))
		T = get_step(T, dir)
	if (isturf(onto))
		var/obj/effect/frontier/strand/hook/K = new(onto)
		K.last_for(time)

// ---- Launchers and grenades ----

/// Draws it firing at T.
/obj/item/weapon/titanfall_antititan/proc/shot_drawn(mob/living/human/H, turf/T)
	var/turf/from = get_turf(H)
	if (!from || from == T || from.z != T.z)
		return
	H.face_atom(T)
	H.limb_act(weapon_kind == "archer" ? "tube shot" : "level shot")
	switch (weapon_kind)
		if ("archer")
			frontier_shot(from, T, /obj/effect/frontier/shot/rocket)
		if ("mgl")
			frontier_shot(from, T, /obj/effect/frontier/shot/shell)
		if ("thunderbolt")
			frontier_shot(from, T, /obj/effect/frontier/shot/sphere)
		else
			frontier_beam(from, T)

/// Draws it on its way from H to T, and going off there.
/obj/item/weapon/frontier_ordnance/proc/throw_drawn(mob/living/human/H, turf/T)
	var/turf/from = get_turf(H)
	if (!from || from.z != T.z)
		return
	H.body_motion_throw(T)
	var/obj/effect/frontier/thrown/O = new(T)
	O.icon_state = icon_state
	free_views_show(O)
	O.ends_in = ordnance_kind == "firestar" ? /obj/effect/frontier/small/burst : /obj/effect/frontier/ground/wave/arc
	O.fly_from(from, get_dist(from, T) * 32 / PILOT_THROW_PACE, 0, 12)

/// Draws them being pulled here from tile from.
/mob/living/proc/pull_drawn(turf/from)
	return

/mob/living/human/pull_drawn(turf/from)
	glide_from(from, 4)

/mob/living/simple_animal/hostile/human/frontier/pull_drawn(turf/from)
	step_drawn(from)

/// Something thrown, turning over in the air.
/obj/effect/frontier/thrown
	icon = 'icons/obj/frontier/items.dmi'
	layer = MOB_LAYER + 0.4
	pixel_w = 0
	pixel_z = 0

/obj/effect/frontier/thrown/tilt_own_model()
	return null

/obj/effect/frontier/thrown/tilt_model_hung()
	return null

/obj/effect/frontier/thrown/view_stands()
	return TRUE

// ---- Flames, dust, lines and beams ----

/// Something small around somebody's feet.
/obj/effect/frontier/small
	icon = 'icons/effects/frontier_small.dmi'
	pixel_w = -16
	pixel_z = -14
	foot = 16
	lasts = 8

/obj/effect/frontier/small/boost
	icon_state = "boost"
	layer = MOB_LAYER - 0.1
	glows = TRUE

/obj/effect/frontier/small/puff
	icon_state = "puff"

/obj/effect/frontier/small/burst
	icon_state = "burst"
	glows = TRUE

/// One tile of line at the height of somebody's hands. It turns with the ground and shortens with it.
/obj/effect/frontier/strand
	icon = 'icons/effects/frontier_line.dmi'
	icon_state = "line"
	layer = MOB_LAYER - 0.1
	pixel_w = 0
	pixel_z = 0

/obj/effect/frontier/strand/tilt_own_model()
	return null

/obj/effect/frontier/strand/tilt_model_hung()
	return null

/obj/effect/frontier/strand/view_stands()
	return FALSE

/obj/effect/frontier/strand/view_flies()
	return 3

/// Turns it to run this way, and shows it to those whose view is turned.
/obj/effect/frontier/strand/proc/lie_along(way)
	var/matrix/M = matrix()
	if (way in cornerdirs)
		M.Scale(1.42, 1)
	M.Turn((way & (NORTH | SOUTH)) ? ((way & (EAST | WEST)) ? ((way == NORTHEAST || way == SOUTHWEST) ? -45 : 45) : 90) : 0)
	transform = M
	free_view_passing(src)

/obj/effect/frontier/strand/hook
	icon_state = "hook"
	layer = MOB_LAYER + 0.1

/obj/effect/frontier/strand/hook/New()
	..()
	free_view_passing(src)

/// The beam of a charge rifle, stretched from the gun to where it ends.
/obj/effect/frontier/strand/beam
	icon_state = "beam"
	layer = MOB_LAYER + 0.4
	lasts = 5
	glows = TRUE

/// Draws a beam from tile from to tile onto.
/proc/frontier_beam(turf/from, turf/onto)
	var/dx = (onto.x - from.x) * 32
	var/dy = (onto.y - from.y) * 32
	var/long = sqrt(dx * dx + dy * dy)
	if (long < 32)
		return
	var/obj/effect/frontier/strand/beam/B = new(from)
	var/way_x = dx / long
	var/way_y = dy / long
	// It starts a little in front of whoever fires.
	B.pixel_x = dx / 2 + way_x * 7
	B.pixel_y = dy / 2 + way_y * 7
	var/matrix/M = matrix()
	M.Scale((long - 14) / 32, 1)
	M.Turn(-arctan(dx, dy))
	B.transform = M
	free_view_passing(B)
	animate(B, alpha = 0, time = 5, easing = QUAD_EASING | EASE_IN)

// ---- Cloak and phase shift ----

/// TRUE while they are drawn faint. Moving limbs are pictures of their own and would show in full, so they have none.
/mob/living/human/var/tmp/drawn_faint = FALSE

/// Fades them to this alpha, or makes them solid again.
/mob/living/human/proc/faint_drawn(how = 255)
	limb_rig_drop()
	drawn_faint = how < 255
	animate(src, alpha = how, time = 4)

// ---- The decoy ----

/obj/effect/pilot_holo_decoy/view_stands()
	return TRUE

/// Makes it the picture of H, a little see-through.
/obj/effect/pilot_holo_decoy/proc/look_like(mob/living/human/H)
	H.limb_rig_drop() // their own picture again, and not the pieces that move
	appearance = H.appearance
	name = H.name
	set_dir(H.dir)
	alpha = 180
	mouse_opacity = initial(mouse_opacity)

#undef PILOT_BOOST_TIME
#undef PILOT_BOOST_BOW
#undef PILOT_WALLRUN_LEAN
#undef PILOT_WALLRUN_HUG
#undef PILOT_WALLJUMP_BOW
#undef PILOT_SLIDE_PACE
#undef PILOT_GRAPPLE_PACE
#undef PILOT_THROW_PACE
