// How the Frontier's troops, the player's squad and the droids look, walk, aim, fire and fall.
//
// Soldiers and the two walking droids are drawn like people (tests/sprites/create_frontier_soldiers.py) and move on the
// limbs of people (the shared core's rig, core/docs/limbs.md). The Reaper and the boss Titan are machines with pictures
// of their own from every side (tests/sprites/create_frontier_walkers.py). Nothing here decides what anyone does.

#define FRONTIER_STEP_TIME 8 // tenths of a second a soldier's step takes, when the last one is long over
#define FRONTIER_AIM_TIME 22 // how long a gun stays up after a shot
#define FRONTIER_MACHINE_STEP 10 // the length of a "-step" picture

/mob/living/simple_animal/hostile/human/frontier
	icon = 'icons/mob/frontier/soldiers.dmi'
	icon_state = "grunt"
	icon_living = "grunt"
	icon_dead = "grunt"
	limb_rig_type = /obj/effect/limb_rig/person/frontier
	/// Its name in its icon file.
	var/look = "grunt"
	/// The picture of the gun in its hands, a state of icons/mob/items/righthand_guns.dmi, or null.
	var/gun_look = "m4"
	/// Its names in that file, and other guns, when it fights for the militia or the raiders. Null where it looks the same.
	var/militia_look = null
	var/raider_look = null
	var/militia_gun = null
	var/raider_gun = null
	/// Whether what is on its head is a picture of its own.
	var/bare_look = TRUE
	/// Whether it is drawn lying on the ground.
	var/tmp/lies = FALSE

/mob/living/simple_animal/hostile/human/frontier/grunt
	militia_look = "grunt-militia"
	raider_look = "grunt-raider"
	militia_gun = "fal"
	raider_gun = "ak47"

/mob/living/simple_animal/hostile/human/frontier/officer
	militia_look = "officer-militia"
	icon_state = "officer"
	icon_living = "officer"
	look = "officer"
	gun_look = "mp5"

/mob/living/simple_animal/hostile/human/frontier/vip
	icon_state = "engineer"
	icon_living = "engineer"
	look = "engineer"
	gun_look = null

/mob/living/simple_animal/hostile/human/frontier/spectre
	militia_look = "spectre-militia"
	icon_state = "spectre"
	icon_living = "spectre"
	look = "spectre"
	bare_look = FALSE

/mob/living/simple_animal/hostile/human/frontier/stalker
	militia_look = "stalker-militia"
	raider_look = "stalker-raider"
	icon_state = "stalker"
	icon_living = "stalker"
	look = "stalker"
	gun_look = "m249"
	bare_look = FALSE

/mob/living/simple_animal/hostile/human/frontier/commando
	icon = 'icons/mob/frontier/soldiers.dmi'
	icon_state = "breacher"
	icon_living = "breacher"
	look = "breacher"
	gun_look = "shotgun"

/mob/living/simple_animal/hostile/human/frontier/New()
	..()
	take_look(look, gun_look)

/// Gives it the pictures called name and puts gun in its hands.
/mob/living/simple_animal/hostile/human/frontier/proc/take_look(name, gun = null)
	look = name
	gun_look = gun
	icon_living = name
	icon_dead = machine_foot() ? "[name]-wreck" : name
	icon_state = stat == DEAD ? icon_dead : name
	overlays.Cut()
	if (gun && stat == CONSCIOUS && !frontier_downed)
		overlays += image('icons/mob/items/righthand_guns.dmi', gun)
	limbs_dress()

/// Dresses it in the clothes of its side of the war, when its kind has some.
/mob/living/simple_animal/hostile/human/frontier/proc/wear_side()
	if (warzone_faction == "militia" && militia_look)
		take_look(militia_look, militia_gun || gun_look)
	else if (warzone_faction == "scav_raider" && raider_look)
		take_look(raider_look, raider_gun || gun_look)

/// Dresses a member of the squad for their role.
/mob/living/simple_animal/hostile/human/frontier/commando/proc/dress_for_role()
	switch (commando_role)
		if ("sniper")
			take_look("sniper", "svd")
		if ("slicer")
			take_look("slicer", "mp5")
		if ("heavy")
			take_look("heavy", "m249")
		else
			take_look("breacher", "shotgun")

// ---- Steps, shots and falls ----

/// Draws a step it has taken from tile from.
/mob/living/simple_animal/hostile/human/frontier/proc/step_drawn(turf/from)
	if (!isturf(from) || !isturf(loc) || from == loc || from.z != z)
		return
	var/dx = (x - from.x) * 32
	var/dy = (y - from.y) * 32
	var/time = FRONTIER_STEP_TIME
	if (machine_foot())
		time = FRONTIER_MACHINE_STEP
	else if (isnum(npc_tile_step_at) && world.time - npc_tile_step_at <= FRONTIER_STEP_TIME * 1.5)
		time = max(2, world.time - npc_tile_step_at) // it goes on walking
	npc_tile_step_at = world.time
	npc_tile_step_interval = time
	gait_moved(dx, dy, time)
	npc_smooth_slide(dx, dy, time + (machine_foot() ? 0 : NPC_SMOOTH_BUFFER * world.tick_lag))

/// Draws it firing at target, and the shot on its way there.
/mob/living/simple_animal/hostile/human/frontier/proc/shot_drawn(atom/target)
	var/turf/T = get_turf(target)
	if (!T || !isturf(loc) || T == loc)
		return
	var/dx = T.x - x
	var/dy = T.y - y
	set_dir(abs(dx) >= abs(dy) ? (dx > 0 ? EAST : WEST) : (dy > 0 ? NORTH : SOUTH))
	if (machine_foot())
		machine_does("fire", 4)
		frontier_shot(loc, T, /obj/effect/frontier/shot/plasma, 38)
		return
	frontier_shot(loc, T)
	if (!gun_look || !body_motion_watched() || !limbs_can())
		return
	var/obj/effect/limb_rig/person/frontier/R = limbs()
	if (R && R.act("level shot"))
		R.take_stance("level", FALSE, FRONTIER_AIM_TIME)

/// Draws it going down, or getting up again.
/mob/living/simple_animal/hostile/human/frontier/proc/fall_drawn(down = TRUE)
	if (QDELETED(src))
		return
	take_look(look, gun_look) // without what was in its hands, or with it
	if (machine_foot())
		machine_over()
		return
	if (lies == down)
		return
	lies = down
	var/matrix/lying = turn(matrix(), 90)
	var/matrix/before = matrix(transform)
	transform = down ? lying : null
	if (down)
		set_dir(SOUTH)
	if (body_motion_watched() && isturf(loc))
		body_motion_topple(src, before, down ? lying : matrix(), down ? 1 : 3)

// ---- On the limbs of people ----

/mob/living/simple_animal/hostile/human/frontier/limbs_look()
	if (machine_foot())
		return null
	var/datum/limb_state/state = new
	state.body = outbreak_blank_body()
	var/image/dressed = image(icon, bare_look ? "[look]-body" : look)
	state.worn = list(dressed)
	state.skirts = list(dressed)
	if (bare_look)
		state.head = list(image(icon, "[look]-head"))
	if (gun_look)
		state.r_held = list(image('icons/mob/items/righthand_guns.dmi', gun_look))
	return state

/// Returns TRUE when it can be drawn with moving limbs here and now.
/mob/living/simple_animal/hostile/human/frontier/proc/limbs_can()
	if (stat != CONSCIOUS || frontier_downed || !isturf(loc) || QDELETED(src))
		return FALSE
	return body_motion_level() >= BODY_MOTION_FULL && (!render_target || creature_depth_hidden)

/mob/living/simple_animal/hostile/human/frontier/limbs_turnable()
	return stat == CONSCIOUS && !frontier_downed && !machine_foot()

/mob/living/simple_animal/hostile/human/frontier/limbs_can_direct()
	return limbs_turnable() && limbs_drawn_plain()

/mob/living/simple_animal/hostile/human/frontier/limbs_view_changed()
	creature_depth_retarget()

/mob/living/simple_animal/hostile/human/frontier/set_dir()
	. = ..()
	if (limb_stills)
		limbs_turned()

// Every step comes by here as it is drawn (simple_animal/smooth_draw.dm).
/mob/living/simple_animal/hostile/human/frontier/gait_moved(dx, dy, time)
	if ((!dx && !dy) || time <= 0)
		return
	if (machine_foot())
		machine_does("step", FRONTIER_MACHINE_STEP)
		return
	if (pulledby || !body_motion_watched() || !limbs_can())
		if (limb_rig?.mode == LIMBS_GAIT)
			qdel(limb_rig)
		return
	var/obj/effect/limb_rig/person/frontier/R = limbs()
	if (R && (R.mode != LIMBS_ONCE || R.arms_busy()))
		R.stepped("walk", sqrt(dx * dx + dy * dy) / time, time)

/obj/effect/limb_rig/person/frontier
	name = "soldier"
	linger = 15
	/// The owner as one of the Frontier's.
	var/tmp/mob/living/simple_animal/hostile/human/frontier/soldier = null // holder

/obj/effect/limb_rig/person/frontier/New(loc, mob/M, datum/limb_state/state = null, turned = 0, hang_now = TRUE)
	soldier = M
	..()

/obj/effect/limb_rig/person/frontier/Destroy(force = FALSE)
	. = ..()
	soldier = null

/obj/effect/limb_rig/person/frontier/take_over()
	..()
	soldier.creature_depth_hid()

/obj/effect/limb_rig/person/frontier/give_back()
	..()
	soldier.limbs_given_back()

/obj/effect/limb_rig/person/frontier/body_layer()
	return creature_depth_true_layer(soldier)

/obj/effect/limb_rig/person/frontier/watched()
	return soldier.limbs_seen()

/obj/effect/limb_rig/person/frontier/can_show()
	return soldier && soldier.limbs_can()

/obj/effect/limb_rig/person/frontier/held_shape(s)
	if (s != "r" || !soldier || !soldier.gun_look)
		return 0
	return LIMB_HELD_GUN | LIMB_HELD_LONG

/obj/effect/limb_rig/person/frontier/on_cut_state_changed(is_cut)
	if (is_cut)
		release_mob_target()
	else
		restore_mob_target()

// The play-in-Discord page draws the pieces itself (agent_discord_limbs.dm).
/obj/effect/limb_rig/person/frontier/put_on(datum/limb_state/state, list/over_hands, new_hem)
	..()
	page_look()

/obj/effect/limb_rig/person/frontier/on_track_played(part, list/track, time, kind)
	if (page_note())
		page_moves[part] = list(page_serial, world.time, track, time, kind)

/obj/effect/limb_rig/person/frontier/on_piece_placed(part, matrix/at)
	if (page_note())
		page_moves[part] = list(page_serial, world.time, at)

/obj/effect/limb_rig/person/frontier/on_piece_looped(part, list/tracks, joint, phase, time)
	if (page_note())
		page_moves[part] = list(page_serial, world.time, tracks, time, joint, phase)

// ---- The Reaper and the boss Titan ----

/mob/living/simple_animal/hostile/human/frontier
	/// What a machine's picture shows it doing: "step", "fire", or null when it stands.
	var/tmp/doing = null

/mob/living/simple_animal/hostile/human/frontier/reaper
	icon = 'icons/obj/frontier/reaper.dmi'
	icon_state = "reaper"
	icon_living = "reaper"
	icon_dead = "reaper-wreck"
	look = "reaper"
	gun_look = null
	limb_rig_type = null
	pixel_w = -28
	pixel_z = -10

/mob/living/simple_animal/hostile/human/frontier/boss_titan
	icon = 'icons/obj/frontier/apex.dmi'
	icon_state = "apex"
	icon_living = "apex"
	icon_dead = "apex-wreck"
	look = "apex"
	gun_look = null
	limb_rig_type = null
	pixel_w = -44
	pixel_z = -18

/// Returns how many pixels up its picture the middle of its tile is, for a machine that has pictures of its own from every side, or 0.
/mob/living/simple_animal/hostile/human/frontier/proc/machine_foot()
	return 0

/mob/living/simple_animal/hostile/human/frontier/reaper/machine_foot()
	return 26

/mob/living/simple_animal/hostile/human/frontier/boss_titan/machine_foot()
	return 34

/mob/living/simple_animal/hostile/human/frontier/tilt_own_model()
	return machine_foot() ? list(icon, "=", null, machine_foot()) : null

/mob/living/simple_animal/hostile/human/frontier/tilt_model_hung()
	return machine_foot() ? list(initial(pixel_w), initial(pixel_z)) : null

/// Shows a machine doing something for time tenths of a second, then standing.
/mob/living/simple_animal/hostile/human/frontier/proc/machine_does(what, time)
	if (stat == DEAD || (what == "fire" && doing))
		return
	doing = what
	icon_state = "[look]-[what]"
	free_views_changed(src)
	addtimer(CALLBACK(src, PROC_REF(machine_over)), time, TIMER_UNIQUE | TIMER_OVERRIDE)

/// Stands a machine still again, or leaves it lying.
/mob/living/simple_animal/hostile/human/frontier/proc/machine_over()
	doing = null
	icon_state = stat == DEAD ? icon_dead : look
	free_views_changed(src)

// Its picture hangs off its tile by pixel_w and pixel_z, which the slides of small creatures count from 0.
/mob/living/simple_animal/hostile/human/frontier/npc_smooth_slide(dx, dy, time)
	if (!machine_foot())
		return ..()
	pixel_w = initial(pixel_w)
	pixel_z = initial(pixel_z)
	tile_slide_draw(src, dx, dy, -dx, -dy, time)

// ---- Shots ----

/// A shot on its way. It stands where it ends, at the height of somebody's chest, and slides there from the gun.
/obj/effect/frontier/shot
	icon = 'icons/effects/frontier_shots.dmi'
	icon_state = "round"
	layer = MOB_LAYER + 0.4
	pixel_w = 0
	pixel_z = 2
	foot = 0 // 16, the middle of its picture, less how high it flies
	lasts = 10
	glows = TRUE
	/// Pixels a tenth of a second.
	var/pace = 110

/obj/effect/frontier/shot/heavy
	pace = 90
	ends_in = /obj/effect/frontier/small/puff

/obj/effect/frontier/shot/plasma
	icon_state = "plasma"
	pace = 60

/obj/effect/frontier/shot/shell
	icon_state = "shell"
	pace = 50
	ends_in = /obj/effect/frontier/small/burst

/obj/effect/frontier/shot/sphere
	icon_state = "sphere"
	pace = 40
	ends_in = /obj/effect/frontier/ground/wave/arc

/obj/effect/frontier/shot/rocket
	icon_state = "rocket"
	pace = 60
	ends_in = /obj/effect/frontier/small/burst

/// Draws a shot of this kind from tile from to tile onto, out of a gun that is this many pixels higher than a chest.
/proc/frontier_shot(turf/from, turf/onto, kind = /obj/effect/frontier/shot, higher = 0)
	if (!isturf(from) || !isturf(onto) || from == onto || from.z != onto.z)
		return
	var/obj/effect/frontier/shot/S = new kind(onto)
	S.dir = get_dir(from, onto)
	free_views_changed(S)
	S.fly_from(from, sqrt((onto.x - from.x) ** 2 + (onto.y - from.y) ** 2) * 32 / S.pace, higher)

/// Slides it to its tile from tile from over time, from this many pixels higher, or in a bow this many pixels high.
/obj/effect/frontier/proc/fly_from(turf/from, time, higher = 0, bow = 0)
	time = max(1, time)
	last_for(time)
	// It was made where it ends, so a turned view has nothing to move first.
	tile_slide_draw(src, 0, 0, (from.x - x) * 32, (from.y - y) * 32, time)
	if (bow)
		animate(src, pixel_z = bow, time = time * 0.5, easing = QUAD_EASING | EASE_OUT, flags = ANIMATION_PARALLEL | ANIMATION_RELATIVE)
		animate(pixel_z = -bow, time = time * 0.5, easing = QUAD_EASING | EASE_IN, flags = ANIMATION_RELATIVE)
	else if (higher)
		animate(src, pixel_z = higher, time = 0, flags = ANIMATION_PARALLEL | ANIMATION_RELATIVE)
		animate(pixel_z = -higher, time = time, flags = ANIMATION_RELATIVE)

#undef FRONTIER_STEP_TIME
#undef FRONTIER_AIM_TIME
#undef FRONTIER_MACHINE_STEP
