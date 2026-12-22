// Walking, jogging, sprinting, sneaking and crawling with moving limbs, and the
// single movements of falling, lying down and getting up (rig: dancing.dm).
//
// The steps' own drawing (subtile_movement.dm) reports each move with its pixels
// and time. That sets how fast the legs go: one round of both legs covers a fixed
// stretch of ground, so feet do not skate. A gait is one looping animation, sent
// again only when the pace, the way faced or the gait changes. The trunk stays
// level: nobody bobs as they walk.

/// Keys in one round of a gait.
#define GAIT_KEYS 8
/// Tenths of a second after the last move before the legs stop.
#define GAIT_STOP 1.5

/// Gait = list(degrees a leg swings, pixels of ground one round covers, shortest round in tenths of a second).
var/global/list/limb_gait_sizes = null
/// Gait and facing = its keys, each a list of joint = transform.
var/global/list/limb_gait_tracks = null

/obj/effect/dance_rig
	/// The gait going on, its round in tenths of a second, when it began and when it ends unless another step comes.
	var/gait = null
	var/gait_round = 0
	var/gait_start = 0
	var/gait_until = 0

/// Returns a gait's sizes.
/proc/limb_gait_size(gait)
	if (!limb_gait_sizes)
		limb_gait_sizes = list(
			"walk" = list(25, 22, 5),
			"jog" = list(36, 36, 4),
			"sprint" = list(48, 50, 3.2),
			"sneak" = list(20, 18, 8),
			"stroll" = list(22, 24, 6),
			"panic run" = list(44, 44, 3.2),
			"crawl" = list(30, 18, 7),
			"scramble" = list(26, 16, 8),
			"swim" = list(0, 40, 9), "wade" = list(16, 16, 8),
			"haul" = list(26, 18, 6), "haul l" = list(26, 18, 6),
			"tow" = list(25, 22, 5), "tow l" = list(25, 22, 5),
			"limp" = list(24, 20, 6), "limp l" = list(24, 20, 6))
	return limb_gait_sizes[gait]

/// Returns the name of the way this person is moving now.
/mob/living/human/proc/limb_gait()
	if (lying)
		return "scramble"
	if (prone)
		return "crawl"
	if (drowning || water_overlay)
		var/line = water_mask_state()
		if (limb_afloat())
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
	for (var/part in list("r_leg", "r_foot", "l_leg", "l_foot"))
		var/obj/item/organ/external/leg = organs_by_name[part]
		if (istype(leg) && (leg in bad_external_organs) && (leg.is_broken() || leg.is_dislocated()))
			return copytext(part, 1, 2)
	return null

/// Swings the limbs for a move of dx, dy pixels drawn over time. Called for every step and part of a step.
/mob/living/human/proc/limb_moved(dx, dy, time)
	if ((!dx && !dy) || time <= 0)
		return
	var/mob/living/simple_animal/mount = riding ? riding_mob : null
	if (istype(mount) && !isDeleted(mount))
		mount.gait_moved(dx, dy, time) // the horse's legs, not the rider's
	if (dance_rig && dance_rig.striding)
		return // the dance steps
	if (buckled || riding || pulledby || !body_motion_watched() || !limbs_can())
		if (dance_rig && dance_rig.mode != LIMBS_ONCE && dance_rig.mode != LIMBS_SEAT)
			qdel(dance_rig)
		return
	// The legs walk on under a blow, a wave or a rifle at the shoulder (limb_acts.dm), not through a fall.
	if (dance_rig && dance_rig.mode == LIMBS_ONCE && !dance_rig.acting && !dance_rig.holding)
		return
	var/obj/effect/dance_rig/R = limb_rig()
	R.stepped(limb_gait(), sqrt(dx * dx + dy * dy) / time, time)

/// Goes on with a gait at a speed in pixels per tenth of a second, or starts it.
/obj/effect/dance_rig/proc/stepped(new_gait, speed, time)
	// A stroll or a panic goes on in the walk.
	if (mode != LIMBS_GAIT)
		manner = mode == LIMBS_DANCE && !crew && (dance in dance_walks()) ? dance : null
	if (manner && (new_gait == "walk" || new_gait == "jog" || new_gait == "sprint"))
		new_gait = manner
	var/list/size = limb_gait_size(new_gait)
	var/length = min(16, max(size[3], round(size[2] / speed, 0.5)))
	var/way = dance_facing(owner.dir)
	gait_until = world.time + time + GAIT_STOP
	// A pace that wavers a little does not start the animation again.
	if (mode == LIMBS_GAIT && gait == new_gait && facing == way && abs(length - gait_round) <= gait_round * 0.2)
		return
	var/phase = 0
	if (mode == LIMBS_GAIT)
		phase = gait_phase()
	leave_group()
	grip = 1
	if (mode != LIMBS_GAIT)
		mode = LIMBS_GAIT
		walk_on()
		find_holds()
	if (facing != way)
		face_all(way, FALSE)
		turned_away()
	if (owner.limb_music)
		find_holds()
	gait = new_gait
	gait_round = length
	gait_start = world.time - phase * length / GAIT_KEYS
	for (var/obj/effect/dance_rig/R in rigs())
		R.gait_loop(phase, length, acting || holding)

/// Runs the limbs round this gait from the key phase, or only the legs while the arms are busy. length is the time one round takes.
/obj/effect/dance_rig/proc/gait_loop(phase, length, busy)
	loop_all(limb_gait_track(gait), phase, length / GAIT_KEYS, busy ? "lower" : null)
	animate(shadow, alpha = 0, time = 1)
	animate(src, pixel_w = 0, pixel_z = 0, time = 1)
	var/list/arms = pose
	pose = limb_gait_pose(gait, 0, facing)
	if (busy)
		pose = half_pose(arms, "upper")

/// Returns the key of its round the gait is at.
/obj/effect/dance_rig/proc/gait_phase()
	return round(((world.time - gait_start) / gait_round) * GAIT_KEYS) % GAIT_KEYS

/// Lets the arms swing with the walk again after they did something else.
/obj/effect/dance_rig/proc/arms_walk_on()
	set waitfor = FALSE
	var/me = ++act_run
	for (var/obj/effect/dance_rig/R in rigs())
		R.strike(limb_gait_pose(gait, (gait_phase() + 2) * 360 / GAIT_KEYS, R.facing, cup_side() || light_side()), 2, "ease", "upper")
	sleep(2)
	if (me != act_run || mode != LIMBS_GAIT || acting || holding)
		return
	held_again()
	for (var/obj/effect/dance_rig/R in rigs())
		R.loop_all(R.limb_gait_track(gait), gait_phase(), gait_round / GAIT_KEYS, "upper")

/// Runs every piece round these keys from the key phase, or only the "upper" or "lower" half of the body. time is that between two keys.
/obj/effect/dance_rig/proc/loop_all(list/tracks, phase, time, only = null)
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		if (!only || limb_upper(P.joint) == (only == "upper"))
			loop_piece(P, part, tracks, P.joint, phase, time)
	if (only != "upper")
		loop_piece(body, "body", tracks, "body", phase, time)

/// Runs one piece round a gait's keys for as long as it lasts, from the key phase.
/obj/effect/dance_rig/proc/loop_piece(atom/movable/P, part, list/tracks, joint, phase, time)
	var/list/at = tracks[phase + 1]
	place_piece(P, part, at[joint])
	struck[part] = null // never where it was last sent
	for (var/i = 1 to GAIT_KEYS)
		at = tracks[(phase + i) % GAIT_KEYS + 1]
		if (i == 1)
			animate(P, transform = at[joint], time = time, loop = -1)
		else
			animate(transform = at[joint], time = time)

/// Waits for the last step, then brings the limbs to rest.
/obj/effect/dance_rig/proc/walk_on()
	set waitfor = FALSE
	var/me = ++run
	while (run == me)
		if (world.time >= gait_until)
			if (acting || holding)
				// Standing now; the arms finish what they are at.
				run++
				mode = LIMBS_ONCE
				strike_all(list(), 2, "out", "lower")
			else if (owner && owner.limb_music && owner.limbs_can())
				play_stroke(2)
			else if (manner && owner && owner.dance_can())
				dance = manner
				perform()
			else
				rest(2)
			return
		if (!owner || !owner.limbs_can())
			qdel(src)
			return
		sleep(max(world.tick_lag, gait_until - world.time))

/// Returns the keys of a gait for the way this rig faces, worked out once for each.
/obj/effect/dance_rig/proc/limb_gait_track(which)
	// A held thing hangs from its own handle, and a skirt from its own hem, so whoever has another has other keys.
	var/key = "[which]-[facing]-[hem ? (hem > 27 ? "long" : "short") : null][wide]"
	for (var/s in holds)
		var/list/hold = holds[s]
		if (hold)
			key += "-[s][hold[1]],[hold[2]],[shield_on(s)]"
	var/cup = cup_side() || light_side()
	if (cup)
		key += "-cup[cup]"
	// The instrument's piece stays on the rig once it has been played.
	if (pieces["tune"])
		key += "-tune[playing_music() ? "[owner.limb_music][limb_music_lie(owner.limb_music_from)]" : ""]"
	LAZYINITLIST(limb_gait_tracks)
	if (!limb_gait_tracks[key])
		var/list/tracks = list()
		for (var/i = 0 to GAIT_KEYS - 1)
			var/list/P = limb_gait_pose(which, i * 360 / GAIT_KEYS, facing, cup)
			tracks += list(pose_matrices(playing_music() ? gait_with_music(P, i * 360 / GAIT_KEYS) : P))
		limb_gait_tracks[key] = tracks
	return limb_gait_tracks[key]

/// Returns the pose of a gait at an angle of its round. The right leg is forward at 90 and lifted at 0. cup is the hand with a drink in it.
/proc/limb_gait_pose(which, angle, facing, cup)
	if (which == "stroll" || which == "panic run")
		return limb_manner_pose(which, angle, facing, cup)
	if (which == "swim" || which == "wade")
		return limb_water_pose(which, angle, facing)
	if (findtext(which, "haul") || findtext(which, "tow") || findtext(which, "limp"))
		return limb_burdened_pose(which, angle, facing, cup)
	var/s = sin(angle)
	var/c = cos(angle)
	var/r_up = max(0, c)
	var/l_up = max(0, -c)
	var/list/size = limb_gait_size(which)
	var/swing = size[1]
	if (which == "crawl" || which == "scramble")
		// Along the ground: an arm reaches past the head while the other knee draws up.
		var/list/P = dance_pose(ra = 112 + 46 * s, re = 44 - 44 * s, la = 112 - 46 * s, le = 44 + 44 * s,
			rl = 30 - 24 * s, rk = -44 + 34 * s, ll = 30 + 24 * s, lk = -44 - 34 * s, lean = 4 * s, head = -4 * s)
		if (which == "scramble")
			// On the back: pushed along by the heels and elbows.
			P["r_arm"] = 48 + 20 * s
			P["l_arm"] = 48 - 20 * s
			P["r_elbow"] = -50
			P["l_elbow"] = -50
		P["steady"] = 2
		return P
	if (facing & (EAST | WEST))
		var/ahead = facing == EAST ? 1 : -1
		switch (which)
			if ("sneak")
				return dance_pose(ra = 34 - 16 * s, re = 50, la = 34 + 16 * s, le = 50,
					rl = 34 + swing * s, rk = -58 - 22 * r_up, ll = 34 - swing * s, lk = -58 - 22 * l_up, lean = 16 * ahead, head = -10 * ahead)
			if ("walk")
				return dance_pose(ra = -20 * s, re = 10, la = 20 * s, le = 10,
					rl = swing * s, rk = -4 - 30 * r_up, ll = -swing * s, lk = -4 - 30 * l_up) + list("steady" = 1, "swish" = 2 * s)
		var/fast = which == "sprint"
		return dance_pose(ra = (fast ? -52 : -34) * s, re = fast ? 84 : 66, la = (fast ? 52 : 34) * s, le = fast ? 84 : 66,
			rl = (fast ? 14 : 6) + swing * s, rk = -10 - (fast ? 96 : 66) * r_up, ll = (fast ? 14 : 6) - swing * s, lk = -10 - (fast ? 96 : 66) * l_up,
			lean = (fast ? 14 : 6) * ahead, head = (fast ? -7 : -3) * ahead) + list("steady" = 1, "swish" = 3 * s)
	// Towards or away from the viewer a swing shows as a longer or shorter limb.
	var/near = facing == SOUTH ? 1 : -1
	var/lift = which == "sprint" ? 5 : (which == "jog" ? 4 : (which == "walk" ? 2.2 : 2))
	var/reach = which == "sprint" ? 1.4 : (which == "jog" ? 1.2 : 0.9)
	var/list/P = dance_pose(ra = 4, la = 4)
	switch (which)
		if ("jog")
			P = dance_pose(ra = 20, re = -34, la = 20, le = -34, hip = 0.4 * s)
		if ("sprint")
			P = dance_pose(ra = 26, re = -50, la = 26, le = -50, hip = 0.6 * s, nod = 1)
		if ("sneak")
			P = dance_pose(ra = 26, re = -30, la = 26, le = -30, rl = 20, rk = -38, ll = 20, lk = -38, nod = 1.5)
	P["r_short"] = max(-1, lift * r_up - reach * near * s)
	P["l_short"] = max(-1, lift * l_up + reach * near * s)
	var/arms = which == "walk" ? 1 : 1.8
	P["r_ashort"] = arms * (1 + near * s) * 0.8
	P["l_ashort"] = arms * (1 - near * s) * 0.8
	P["swish"] = (which == "walk" || which == "sneak" ? 6 : 9) * sin(angle - 40) // the hem swings after the step
	if (which != "sneak")
		P["steady"] = 1
	return P

/// Returns the pose of somebody wading or swimming, at an angle of their round.
/proc/limb_water_pose(which, angle, facing)
	var/side = facing & (EAST | WEST)
	var/ahead = facing == EAST ? 1 : -1
	var/s = sin(angle)
	var/c = cos(angle)
	var/list/P
	if (which == "wade")
		// Pushing against the water, the arms held up out of it and out for balance.
		P = limb_gait_pose("walk", angle, facing)
		P["r_arm"] = side ? 44 - 20 * s : 48 + 8 * s
		P["l_arm"] = side ? 44 + 20 * s : 48 - 8 * s
		P["r_elbow"] = side ? 48 : 22
		P["l_elbow"] = side ? 48 : 22
		P["lean"] = side ? ahead * (8 + 2 * c) : 3 * s
		return P
	// A crawl: low in the water, one arm coming over as the other pulls back under it.
	if (side)
		P = dance_pose(ra = 180 - angle, re = 40 * max(0, -s), la = 360 - angle, le = 40 * max(0, s), rl = 14 * s, ll = -14 * s, lean = ahead * (46 + 3 * c), head = ahead * -30, hop = -5)
	else
		P = dance_pose(ra = 88 + 66 * s, re = facing == SOUTH ? -34 - 26 * c : 24, la = 88 - 66 * s, le = facing == SOUTH ? -34 + 26 * c : 24, lean = 5 * s, head = -5 * s, hop = -5, nod = facing == SOUTH ? 1 : 0)
	P["steady"] = 1
	return P

/// Returns the pose of a walk with a load behind or a bad leg, at an angle of its round. " l" is for the left hand or leg.
/proc/limb_burdened_pose(which, angle, facing, cup)
	var/side = facing & (EAST | WEST)
	var/ahead = facing == EAST ? 1 : -1
	var/near = facing == SOUTH ? 1 : -1
	var/s = sin(angle)
	var/hand = dd_hassuffix(which, " l") ? "l" : "r"
	var/list/P = limb_gait_pose("walk", angle, facing)
	if (findtext(which, "limp"))
		// The good leg takes a full step, the bad one is hurried through and kept stiff, and the body dips over it.
		var/on_bad = max(0, (hand == "r" ? 1 : -1) * s)
		if (side)
			P["[hand]_leg"] *= 0.45
			P["[hand]_knee"] = -4
			P["lean"] = ahead * (3 + 9 * on_bad)
			P["head"] = ahead * -4 * on_bad
			P["[hand]_arm"] = 8
			P["[hand]_elbow"] = 14
		else
			P["[hand]_short"] = 0.4
			P["lean"] = (hand == "r" ? -near : near) * 7 * on_bad
			P["hip"] = (hand == "r" ? -near : near) * 0.9 * on_bad
			P["head"] = -P["lean"] * 0.6
		P["nod"] = 0.8 * on_bad
		return dance_keep_cup(P, cup, side)
	// One hand back on the load. A heavy one is leaned against, the knees bent.
	var/heavy = !!findtext(which, "haul")
	if (side)
		P["[hand]_arm"] = heavy ? -52 : -34
		P["[hand]_elbow"] = 4
		if (heavy)
			P["lean"] = ahead * (17 + 3 * sin(angle * 2))
			P["head"] = ahead * -9
			P["r_knee"] -= 14
			P["l_knee"] -= 14
			P["steady"] = 0
	else
		P["[hand]_arm"] = 16
		P["[hand]_elbow"] = -6
		P["[hand]_ashort"] = 2.2 * near
		if (heavy)
			P["nod"] = facing == SOUTH ? 1.6 : 0.4
			P["lean"] = 2.5 * s
	return cup == hand ? P : dance_keep_cup(P, cup, side)

/// Returns the pose of a walk with a manner of its own, at an angle of its round.
/proc/limb_manner_pose(which, angle, facing, cup)
	var/side = facing & (EAST | WEST)
	var/ahead = facing == EAST ? 1 : -1
	var/s = sin(angle)
	var/roll = sin(angle * 2)
	if (which == "panic run")
		// Both arms wave over the head, whatever the legs do.
		var/list/P = limb_gait_pose("sprint", angle, facing)
		P["r_arm"] = 150 + 18 * s
		P["l_arm"] = 150 - 18 * s
		P["r_elbow"] = 14 + 26 * roll
		P["l_elbow"] = 14 - 26 * roll
		P["r_ashort"] = 0
		P["l_ashort"] = 0
		P["head"] = side ? ahead * -8 : 6 * s
		return P
	// Leaning back a little, loose in the arms, a roll of the shoulders and a nod on every step.
	var/list/P = limb_gait_pose("walk", angle, facing)
	if (side)
		P["r_leg"] = 22 * s
		P["l_leg"] = -22 * s
		P["r_arm"] = -26 * s - 4
		P["l_arm"] = 26 * s - 4
		P["r_elbow"] = 20
		P["l_elbow"] = 20
		P["lean"] = ahead * (-4 + 2.5 * roll)
		P["head"] = ahead * (3 - 4 * roll)
	else
		P["r_arm"] = 12 + 5 * s
		P["l_arm"] = 12 - 5 * s
		P["hip"] = 1.4 * s
		P["lean"] = 3 * s
		P["head"] = -5 * s
	P["nod"] = 0.5 + 0.5 * roll
	return dance_keep_cup(P, cup, side)

// Single movements. The body's own fall, lean or rise is drawn by
// body_motion_posture_change(); this moves the arms and legs with it.
/// Plays one movement of the limbs, a list of list(time, easing, pose), then rests.
/obj/effect/dance_rig/proc/once(list/moves, hold = 1)
	set waitfor = FALSE
	var/me = ++run
	act_run++
	acting = FALSE
	mode = LIMBS_ONCE
	grip = hold
	leave_group()
	face_all(dance_facing(owner.dir))
	for (var/list/move in moves)
		strike_all(move[3], move[1], move[2])
		sleep(move[1])
		if (run != me)
			return
	rest(3)

/// Moves the limbs as this person falls, lies down, goes prone or gets up.
/mob/living/human/proc/limb_posture_changed(turned)
	if (!isturf(loc) || free_diving || drowning || water_overlay || !stand_icon || body_motion_level() < BODY_MOTION_FULL || (render_target && !creature_depth_hidden))
		return
	var/obj/effect/dance_rig/R = limb_rig()
	if (!turned)
		// Up: knees under, hands off the ground, then straight.
		R.once(list(
			list(3, "ease", dance_pose(ra = 36, re = -20, la = 36, le = -20, rl = 56, rk = -92, ll = 40, lk = -74, nod = 1)),
			list(3, "out", dance_pose(ra = 20, re = 20, la = 20, le = 20, rl = 24, rk = -42, ll = 16, lk = -30))))
	else if (lying && !body_motion_lying_by_choice())
		// Down hard: arms flung out, legs gone from under, a bounce, then limp.
		R.once(list(
			list(2, "out", dance_pose(ra = 132, re = -20, la = 104, le = 40, rl = 44, rk = -70, ll = 16, lk = -40, head = -14) + list("steady" = 2)),
			list(2, "in", dance_pose(ra = 150, re = 20, la = 118, le = 24, rl = 26, rk = -14, ll = 34, lk = -30, head = 12) + list("steady" = 2)),
			list(2, "out", dance_pose(ra = 122, re = 30, la = 96, le = 34, rl = 18, rk = -8, ll = 28, lk = -34, head = 4) + list("steady" = 2)),
			list(6, "ease", dance_pose(ra = 40, re = 8, la = 30, le = 6, rl = 10, ll = 8) + list("steady" = 2))))
	else if (prone)
		// Down on purpose: hands go out ahead, a knee, then flat.
		R.once(list(
			list(3, "ease", dance_pose(ra = 150, re = -10, la = 142, le = -10, rl = 50, rk = -82, ll = 20, lk = -50) + list("steady" = 2)),
			list(3, "out", dance_pose(ra = 118, re = 40, la = 118, le = 40, rl = 16, rk = -20, ll = 24, lk = -30) + list("steady" = 2))))
	else
		R.once(list(
			list(3, "ease", dance_pose(ra = 50, re = -20, la = 50, le = -20, rl = 58, rk = -90, ll = 58, lk = -90) + list("steady" = 2)),
			list(4, "ease", dance_pose(ra = 20, la = 20, rl = 14, rk = -20, ll = 10) + list("steady" = 2))))

#undef GAIT_KEYS
#undef GAIT_STOP
