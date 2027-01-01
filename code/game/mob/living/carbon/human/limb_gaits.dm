// Walking, jogging, sprinting, sneaking and crawling with moving limbs, and the
// single movements of falling, lying down and getting up (rig: dancing.dm).
//
// The steps' own drawing (subtile_movement.dm) reports each move with its pixels
// and time. That sets how fast the legs go: one round of both legs covers a fixed
// stretch of ground, so feet do not skate. A gait is one looping animation, sent
// again only when the pace, the way faced or the gait changes. The trunk stays
// level: nobody bobs as they walk.

/datum/core_hooks/civ13/limb_gaits()
	return limb_way_sizes() + limb_dead_gaits() // people, and the dead of Outbreak

/datum/core_hooks/civ13/limb_steps()
	return limb_dead_steps()

/// Returns the name of the way this person is moving now.
/mob/living/human/proc/limb_gait()
	if (lying)
		return "scramble"
	if (prone)
		return "crawl"
	if (drowning || water_overlay)
		var/line = water_mask_state()
		if (swim_skill_applies(loc) || line == "seashallow_over3")
			return "swim"
		if (line && line != "seashallow_over1")
			return "wade"
	if (m_intent == "stealth")
		return "sneak"
	if (pulling && isturf(pulling.loc))
		return "[body_motion_haul_dir() ? "haul" : "tow"][limb_free_hand() ? " l" : ""]"
	var/bad = limb_limps()
	if (bad)
		return bad == "l" ? "limp l" : "limp"
	if (m_intent == "run")
		return is_sprinting() ? "sprint" : "jog"
	return "walk"

/// Returns TRUE when this person is in water too deep to stand in.
/mob/living/human/proc/limb_afloat()
	return (drowning || water_overlay) && (swim_skill_applies(loc) || water_mask_state() == "seashallow_over3")

/// Returns "r" or "l" for a leg too badly hurt to walk on evenly, or null.
/mob/living/human/proc/limb_limps()
	if (!bad_external_organs || !bad_external_organs.len)
		return null
	var/static/list/leg_parts = null
	if (!leg_parts)
		leg_parts = list("r_leg", "r_foot", "l_leg", "l_foot")
	for (var/part in leg_parts)
		var/obj/item/organ/external/leg = organs_by_name[part]
		if (istype(leg) && (leg in bad_external_organs) && (leg.is_broken() || leg.is_dislocated()))
			return copytext(part, 1, 2)
	return null

/// Ends what Dream Seeker keeps of a finished fall or lunge on the body, once its limbs are gone.
// It keeps that for a while with the look the body had then: see-through, behind its limbs. A slide that starts now would
// go on from that look, and whoever is dragged was out of sight until it ended.
/mob/living/human/proc/limb_body_shows()
	if (world.time >= body_motion_until && (!isnum(human_tile_slide_start) || slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod) >= human_tile_slide_time))
		animate(src, flags = ANIMATION_END_NOW)

/// Swings the limbs for a move of dx, dy pixels drawn over time. Called for every step and part of a step.
/mob/living/human/proc/limb_moved(dx, dy, time)
	if ((!dx && !dy) || time <= 0)
		return
	var/mob/living/simple_animal/mount = riding ? riding_mob : null
	if (istype(mount) && !isDeleted(mount))
		mount.gait_moved(dx, dy, time) // the horse's legs, not the rider's
	fall_note_step(dx, dy)
	fall_crawls() // death_falls.dm
	if (dance_rig && dance_rig.striding)
		return // the dance steps
	rise_from_ground(TRUE)
	if (buckled || riding || pulledby || !body_motion_watched() || !limbs_can())
		if (dance_rig && dance_rig.mode != LIMBS_ONCE && dance_rig.mode != LIMBS_SEAT)
			qdel(dance_rig)
			limb_body_shows()
		return
	// The legs walk on under a blow, a wave or a rifle at the shoulder (limb_acts.dm), not through a fall.
	if (dance_rig && dance_rig.mode == LIMBS_ONCE && !dance_rig.acting && !dance_rig.holding)
		return
	var/obj/effect/dance_rig/R = limbs()
	if (!R)
		return
	R.stepped(limb_gait(), sqrt(dx * dx + dy * dy) / time, time)

// A stroll or a panic goes on in the walk.
/obj/effect/dance_rig/stepped(new_gait, speed, time)
	if (mode != LIMBS_GAIT)
		manner = mode == LIMBS_DANCE && !crew && (dance in dance_walks()) ? dance : null
	if (manner && (new_gait == "walk" || new_gait == "jog" || new_gait == "sprint"))
		new_gait = manner
	if (dancer && dancer.limb_music && !gait)
		find_holds() // on the march: the hands go to the instrument
	..()

/obj/effect/dance_rig/arms_busy()
	return acting || holding

/obj/effect/dance_rig/gait_over()
	if (arms_busy())
		// Standing now; the arms finish what they are at.
		start(LIMBS_ONCE)
		strike_all(list(), 2, "out", "lower")
	else if (dancer.limb_music && dancer.limbs_can())
		play_stroke(2)
	else if (manner && dancer.dance_can())
		dance = manner
		dance_on()
	else
		..()

/// Lets the arms swing with the walk again after they did something else.
/obj/effect/dance_rig/proc/arms_walk_on()
	set waitfor = FALSE
	if (!gait)
		return
	var/me = ++act_run
	var/angle = (gait_phase() + 2) * 360 / LIMB_KEYS
	for (var/obj/effect/dance_rig/R in rigs())
		R.strike(R.gait_pose(gait, angle), 2, "ease", "upper")
	sleep(2)
	if (me != act_run || QDELETED(src) || !dancer || !gait || mode != LIMBS_GAIT || arms_busy())
		return
	held_again()
	var/phase = gait_phase()
	for (var/obj/effect/dance_rig/R in rigs())
		R.loop_all(R.gait_track(gait), phase, gait_round / LIMB_KEYS, "upper")

/obj/effect/dance_rig/gait_pose(which, angle)
	. = limb_way_pose(which, angle, facing, level_hand(), step_pose(which, angle))
	if (playing_music())
		. = gait_with_music(., angle)

// Single movements. The body's own fall, lean or rise is drawn by
// body_motion_posture_change(); this moves the arms and legs with it.
/obj/effect/dance_rig/once(list/moves, hold = 1, new_wrist = null)
	act_run++
	acting = FALSE
	..()

/// Moves the limbs as this person falls, lies down, goes prone or gets up.
/mob/living/human/proc/limb_posture_changed(turned)
	rise_from_ground(TRUE)
	if (!isturf(loc) || free_diving || drowning || water_overlay || !stand_icon || body_motion_level() < BODY_MOTION_FULL || !body_motion_watched() || (render_target && !creature_depth_hidden))
		return
	var/obj/effect/dance_rig/R = limbs()
	if (!R)
		return
	if (!turned)
		R.once(limb_rise_moves())
	else if (fall)
		R.fall_down(fall) // death_falls.dm
	else if (lying && !body_motion_lying_by_choice())
		R.once(limb_fall_moves())
	else if (prone)
		// Down on purpose: hands go out ahead, a knee, then flat.
		R.once(list(
			list(3, "ease", dance_pose(ra = 150, re = -10, la = 142, le = -10, rl = 50, rk = -82, ll = 20, lk = -50) + list("steady" = 2)),
			list(3, "out", dance_pose(ra = 118, re = 40, la = 118, le = 40, rl = 16, rk = -20, ll = 24, lk = -30) + list("steady" = 2))))
	else
		R.once(list(
			list(3, "ease", dance_pose(ra = 50, re = -20, la = 50, le = -20, rl = 58, rk = -90, ll = 58, lk = -90) + list("steady" = 2)),
			list(4, "ease", dance_pose(ra = 20, la = 20, rl = 14, rk = -20, ll = 10) + list("steady" = 2))))

/// Returns the movement of getting up: knees under, hands off the ground, then straight.
/proc/limb_rise_moves()
	return list(
		list(3, "ease", dance_pose(ra = 36, re = -20, la = 36, le = -20, rl = 56, rk = -92, ll = 40, lk = -74, nod = 1)),
		list(3, "out", dance_pose(ra = 20, re = 20, la = 20, le = 20, rl = 24, rk = -42, ll = 16, lk = -30)))

/// Returns the movement of going down hard: arms flung out, legs gone from under, a bounce, then limp.
/proc/limb_fall_moves()
	return list(
		list(2, "out", dance_pose(ra = 132, re = -20, la = 104, le = 40, rl = 44, rk = -70, ll = 16, lk = -40, head = -14) + list("steady" = 2)),
		list(2, "in", dance_pose(ra = 150, re = 20, la = 118, le = 24, rl = 26, rk = -14, ll = 34, lk = -30, head = 12) + list("steady" = 2)),
		list(2, "out", dance_pose(ra = 122, re = 30, la = 96, le = 34, rl = 18, rk = -8, ll = 28, lk = -34, head = 4) + list("steady" = 2)),
		list(6, "ease", dance_pose(ra = 40, re = 8, la = 30, le = 6, rl = 10, ll = 8) + list("steady" = 2)))
