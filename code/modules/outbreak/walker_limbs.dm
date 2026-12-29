// The dead on moving limbs (the shared core's rig, core/docs/limbs.md): how they walk, reach, bite, crawl, fall and feed.
//
// A walker is cut into pieces along the same masks as a person, from its body and clothes (limbs_look()). It has a rig only
// while somebody near can see it move; the rest of the time it is the picture update_icons() draws. The server keeps what
// it has cut for everybody who looks the same, so the looks come from a set of limited size (looks.dm).

/// Pictures the server may have cut before the dead do without moving limbs, so that some are left for people.
#define DEAD_CUTS_MOST 4000

/mob/living/simple_animal/hostile/human/zombie/walker
	limb_rig_type = /obj/effect/limb_rig/person/walker
	/// Whether it drags its left leg, and lies with its head to the left.
	var/tmp/drags_left = FALSE
	var/tmp/lies_left = FALSE
	/// Until when it is busy at a body on the ground.
	var/tmp/feeds_until = 0

/obj/effect/limb_rig/person/walker
	name = "corpse"
	linger = 10
	/// The owner as one of the dead.
	var/tmp/mob/living/simple_animal/hostile/human/zombie/walker/corpse = null // holder

/obj/effect/limb_rig/person/walker/New(loc, mob/M, datum/limb_state/state = null, turned = 0, hang_now = TRUE)
	corpse = M
	..()

/obj/effect/limb_rig/person/walker/Destroy(force = FALSE)
	. = ..()
	corpse = null

/obj/effect/limb_rig/person/walker/take_over()
	..()
	corpse.creature_depth_hid()

/obj/effect/limb_rig/person/walker/give_back()
	..()
	corpse.limbs_given_back()

/obj/effect/limb_rig/person/walker/body_layer()
	return creature_depth_true_layer(corpse)

/obj/effect/limb_rig/person/walker/watched()
	return corpse.limbs_seen()

/obj/effect/limb_rig/person/walker/can_show()
	return corpse && corpse.limbs_can()

/obj/effect/limb_rig/person/walker/on_cut_state_changed(is_cut)
	if (is_cut)
		release_mob_target()
	else
		restore_mob_target()

// The play-in-Discord page draws the pieces itself (agent_discord_limbs.dm).
/obj/effect/limb_rig/person/walker/put_on(datum/limb_state/state, list/over_hands, new_hem)
	..()
	page_look()

/obj/effect/limb_rig/person/walker/on_track_played(part, list/track, time, kind)
	if (page_note())
		page_moves[part] = list(page_serial, world.time, track, time, kind)

/obj/effect/limb_rig/person/walker/on_piece_placed(part, matrix/at)
	if (page_note())
		page_moves[part] = list(page_serial, world.time, at)

/obj/effect/limb_rig/person/walker/on_piece_looped(part, list/tracks, joint, phase, time)
	if (page_note())
		page_moves[part] = list(page_serial, world.time, tracks, time, joint, phase)

// ---------------------------------------------------------------- looks

/// Returns an empty picture the size of a body, which the parts and clothes of the dead are drawn over.
/proc/outbreak_blank_body()
	var/static/blank = null
	if (!blank)
		blank = fcopy_rsc(icon('icons/mob/human.dmi', "blank"))
	return blank

/mob/living/simple_animal/hostile/human/zombie/walker/limbs_look()
	var/datum/limb_state/state = new
	state.body = outbreak_blank_body()
	var/list/clothes = look_clothes()
	state.worn = look_body() + clothes
	state.head = look_head()
	state.skirts = list()
	for (var/image/worn as anything in clothes)
		if (worn.icon == 'icons/mob/uniform.dmi' || worn.icon == 'icons/mob/suit.dmi')
			state.skirts += worn
	return state

/// Returns TRUE when it can be drawn with moving limbs here and now.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/limbs_can()
	if (stat != CONSCIOUS || !isturf(loc) || QDELETED(src) || limb_outfits_cut > DEAD_CUTS_MOST)
		return FALSE
	return body_motion_level() >= BODY_MOTION_FULL && (!render_target || creature_depth_hidden)

/mob/living/simple_animal/hostile/human/zombie/walker/limbs_turnable()
	return pose == WALKER_STANDING

/mob/living/simple_animal/hostile/human/zombie/walker/limbs_can_direct()
	return pose == WALKER_STANDING && limbs_drawn_plain()

/mob/living/simple_animal/hostile/human/zombie/walker/limbs_view_changed()
	creature_depth_retarget()

/mob/living/simple_animal/hostile/human/zombie/walker/set_dir()
	. = ..()
	lie_along()
	if (limb_stills)
		limbs_turned()

// ---------------------------------------------------------------- walking

/// The gaits of the dead, as the core's limb_gait_size() has them: degrees a leg swings, pixels of ground one round covers, shortest round.
/proc/limb_dead_gaits()
	return list(
		"shamble" = list(22, 22, 5), "shamble l" = list(22, 22, 5),
		"stalk" = list(26, 25, 4.6), "stalk l" = list(26, 25, 4.6),
		"dead run" = list(42, 42, 3.4),
		"drag" = list(0, 26, 8))

/// Returns the numbers of the steps of those that walk (the core's limb_step_size()): one foot is set down and stays there, and the other is dragged after it along the ground.
/proc/limb_dead_steps()
	var/list/shamble = limb_step_like("walk", list("ground" = 12, "round" = 6, "least" = 5, "most" = 6, "fold" = 32, "lift" = 3, "tuck" = 0.05, "twist" = 9, "reach" = 1.5, "rise" = 0.8, "sway" = 1))
	shamble["bad"] = limb_step_like("walk", list("ahead" = 0.5, "landing" = 3, "loaded" = 2, "leaving" = 4, "fold" = 6, "lift" = 0, "tuck" = 0, "rise" = 0.2))
	var/list/stalk = shamble.Copy()
	stalk["ground"] = 14
	stalk["round"] = 4.8
	stalk["fold"] = 40
	var/list/run = limb_step_like("sprint", list("fold" = 84, "twist" = 6))
	return list("shamble" = shamble, "shamble l" = shamble, "stalk" = stalk, "stalk l" = stalk, "dead run" = run)

/// Returns the name of the way it moves now.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/limb_gait()
	if (pose != WALKER_STANDING)
		return "drag"
	if (pace <= 4 && prey)
		return "dead run"
	return "[prey ? "stalk" : "shamble"][drags_left ? " l" : ""]"

// Every step comes by here as it is drawn (simple_animal/smooth_draw.dm).
/mob/living/simple_animal/hostile/human/zombie/walker/gait_moved(dx, dy, time)
	if ((!dx && !dy) || time <= 0)
		return
	if (pulledby || !body_motion_watched() || !limbs_can())
		if (limb_rig?.mode == LIMBS_GAIT)
			qdel(limb_rig)
		return
	var/obj/effect/limb_rig/person/walker/R = limbs()
	// The legs walk on under a blow, not through a fall.
	if (!R || (R.mode == LIMBS_ONCE && !R.arms_busy()))
		return
	R.stepped(limb_gait(), sqrt(dx * dx + dy * dy) / time, time)

/obj/effect/limb_rig/person/walker/gait_pose(which, angle)
	return limb_dead_gait_pose(which, angle, facing, step_pose(which, angle)) || ..()

/// Returns the pose of a gait of the dead at an angle of its round, or null for any other gait. steps has its legs, but for one that crawls.
/proc/limb_dead_gait_pose(which, angle, facing, list/steps)
	var/side = facing & (EAST | WEST)
	var/ahead = facing == EAST ? 1 : -1
	var/near = facing == SOUTH ? 1 : -1
	var/s = sin(angle)
	var/twice = sin(angle * 2)
	var/list/P
	if (which == "drag")
		// Flat on the ground: the arms pull it along by turns, and the legs trail.
		P = limb_pose(ra = 128 + 42 * s, re = 24 - 28 * s, la = 128 - 42 * s, le = 24 + 28 * s,
			rl = 5 + 3 * s, rk = -6, ll = 5 - 3 * s, lk = -6, lean = 5 * s, head = side ? ahead * -16 : -5 * s)
		P["steady"] = 2
		return P
	if (which == "dead run")
		// Thrown forward, with the arms out for whoever is ahead and the head wagging.
		P = steps || limb_gait_pose("sprint", angle, facing)
		var/onto = limb_step_onto(steps, s)
		P["lean"] = side ? ahead * (19 + 3 * twice) : 5 * onto
		P["head"] = side ? ahead * (-6 + 6 * twice) : -8 * onto
		limb_dead_reach(P, side, near, s, 1)
		return P
	var/left = findtext(which, " l")
	var/stalks = findtext(which, "stalk")
	// One leg steps, the other is dragged after it stiffly, and the whole body falls over it and is caught again.
	P = steps || limb_gait_pose("walk", angle, facing)
	var/on_bad = max(0, (left ? -1 : 1) * sin(angle - 122))
	if (side)
		P["lean"] = ahead * ((stalks ? 11 : 7) + 7 * on_bad)
		P["head"] = ahead * ((stalks ? -4 : 9) - 6 * on_bad)
	else
		P["lean"] = (left ? near : -near) * (8 * on_bad - 2)
		P["hip"] = (left ? near : -near) * 1.1 * on_bad
		P["head"] = (left ? near : -near) * (5 - 11 * on_bad)
	P["nod"] = (stalks ? 0.4 : 1.4) + 0.9 * on_bad
	if (stalks)
		limb_dead_reach(P, side, near, s, 0)
		return P
	// After nobody, the arms just hang and swing late.
	limb_arm_held(P, "r", side, 14 + 9 * sin(angle - 60), 6)
	limb_arm_held(P, "l", side, 6 - 9 * sin(angle - 60), 22)
	return P

/// Puts the arms of pose P out ahead, swaying with s. wild is 0 to 1.
/proc/limb_dead_reach(list/P, side, near, s, wild)
	// From the front and from behind they are held a little higher, and from behind wider too, or its own back would hide them.
	var/more = side ? 0 : 12
	var/out = near > 0 ? 3 : 20
	limb_arm_held(P, "r", side, 82 + more + (6 + 14 * wild) * s, 8 - 6 * s, out)
	limb_arm_held(P, "l", side, 66 + more - (6 + 14 * wild) * s, 20 + 6 * s, out)

// ---------------------------------------------------------------- what they do

/// Returns the moves of an act of the dead, written as the core's limb_moves.dm says, or null for any other.
/proc/limb_dead_moves(act)
	if (!findtext(act, "dead ", 1, 6))
		return null
	// What several of them share: both arms out, and hands closed on somebody.
	var/list/reach = limb_pose(ra = 98, re = -2, la = 82, le = 6, rl = 24, rk = -22, ll = -18, lk = -6, lean = 14, head = -8)
	var/list/reach_f = limb_pose(ra = 46, re = -72, la = 46, le = -72, rl = 12, rk = -20, ll = 9, lk = -16, nod = 1)
	reach_f["r_ashort"] = 4
	reach_f["l_ashort"] = 4
	var/list/reach_n = limb_pose(ra = 154, re = -8, la = 150, le = -8, rl = 12, rk = -20, ll = 9, lk = -16, nod = -0.5)
	var/list/hold = limb_pose(ra = 74, re = 34, la = 66, le = 40, rl = 18, rk = -20, ll = -14, lk = -8, lean = 9, head = 4)
	var/list/hold_f = limb_pose(ra = 34, re = -82, la = 34, le = -82, rl = 10, rk = -16, ll = 10, lk = -16, nod = 1.4)
	hold_f["r_ashort"] = 2.6
	hold_f["l_ashort"] = 2.6
	var/list/hold_n = limb_pose(ra = 138, re = -26, la = 138, le = -26, rl = 10, rk = -16, ll = 10, lk = -16)
	switch (act)
		if ("dead miss")
			// Snatches at somebody who is not there any more, and tips after its own hands.
			var/list/past = limb_pose(ra = 60, re = 6, la = 50, le = 10, rl = 30, rk = -34, ll = -22, lk = -10, lean = 24, head = -2)
			var/list/past_f = limb_pose(ra = 22, re = -60, la = 30, le = -86, rl = 14, rk = -28, ll = 10, lk = -20, hip = 1.4, lean = 9, nod = 2.6)
			return list(list(1.5, "in", reach, reach_f, reach_n), list(1.5, "out", past, past_f), list(1.5, "ease", hold, hold_f, hold_n))
		if ("dead claw")
			// One hand has hold, the other rakes down over the face and chest.
			var/list/up = limb_pose(ra = 142, re = 30, la = 72, le = 30, rl = 10, rk = -14, ll = -14, lk = -8, lean = -4, head = 6)
			var/list/up_f = limb_pose(ra = 126, re = 34, la = 36, le = -78, rl = 8, rk = -12, ll = 10, lk = -16, hip = -1, lean = -7, head = 4)
			up_f["l_ashort"] = 3
			var/list/down = limb_pose(ra = 56, re = 14, la = 70, le = 34, rl = 24, rk = -26, ll = -16, lk = -10, lean = 16, head = -4)
			var/list/down_f = limb_pose(ra = 22, re = -92, la = 36, le = -78, rl = 12, rk = -22, ll = 10, lk = -18, hip = 1.4, lean = 8, nod = 2)
			down_f["l_ashort"] = 3
			var/list/down_n = limb_pose(ra = 116, re = -40, la = 142, le = -20, rl = 12, rk = -22, ll = 10, lk = -18, hip = 1, lean = 6)
			return list(list(1.5, "out", up, up_f), list(1, "in", down, down_f, down_n), list(1.5, "line", down, down_f, down_n))
		if ("dead bite")
			// Both hands pull somebody in, the head goes down on them and tears sideways.
			var/list/snap = limb_pose(ra = 62, re = 56, la = 56, le = 60, rl = 26, rk = -30, ll = -18, lk = -12, lean = 24, head = 20, nod = 1.4)
			var/list/snap_f = limb_pose(ra = 30, re = -104, la = 30, le = -104, rl = 12, rk = -24, ll = 12, lk = -24, nod = 3.4)
			var/list/snap_n = limb_pose(ra = 132, re = -40, la = 132, le = -40, rl = 12, rk = -24, ll = 12, lk = -24, nod = 1)
			var/list/tear = limb_pose(ra = 60, re = 60, la = 56, le = 62, rl = 24, rk = -28, ll = -18, lk = -12, lean = 15, head = -8, nod = 1)
			var/list/tear_f = limb_pose(ra = 30, re = -100, la = 32, le = -106, rl = 12, rk = -22, ll = 12, lk = -22, lean = 5, head = 17, nod = 3)
			var/list/tear_n = limb_pose(ra = 132, re = -40, la = 132, le = -40, rl = 12, rk = -22, ll = 12, lk = -22, lean = 5, head = 14, nod = 1)
			return list(list(1.5, "in", snap, snap_f, snap_n), list(1.2, "line", snap, snap_f, snap_n), list(1.2, "out", tear, tear_f, tear_n), list(1.2, "in", snap, snap_f, snap_n), list(1.4, "out", tear, tear_f, tear_n))
		if ("dead hold")
			return list(list(2, "out", hold, hold_f, hold_n))
		if ("dead pound")
			// Both fists over the head and down on whatever is in the way, twice.
			var/list/up = limb_pose(ra = 150, re = 26, la = 136, le = 34, rl = 10, rk = -12, ll = -12, lk = -6, lean = -5, head = 4)
			var/list/up_f = limb_pose(ra = 142, re = 26, la = 142, le = 26, lean = -2, nod = -0.6)
			var/list/down = limb_pose(ra = 84, re = 12, la = 74, le = 20, rl = 22, rk = -24, ll = -16, lk = -8, lean = 14, head = -8)
			var/list/down_f = limb_pose(ra = 40, re = -64, la = 40, le = -64, rl = 10, rk = -18, ll = 10, lk = -18, nod = 2)
			down_f["r_ashort"] = 3
			down_f["l_ashort"] = 3
			var/list/down_n = limb_pose(ra = 128, re = -18, la = 128, le = -18, rl = 10, rk = -18, ll = 10, lk = -18)
			var/list/half = limb_pose(ra = 122, re = 18, la = 60, le = 24, rl = 12, rk = -14, ll = -12, lk = -6, lean = 3)
			var/list/half_f = limb_pose(ra = 120, re = 20, la = 38, le = -62, rl = 6, rk = -10, ll = 8, lk = -14, lean = -4)
			return list(list(1.8, "out", up, up_f), list(0.9, "in", down, down_f, down_n), list(1, "line", down, down_f, down_n), list(1.4, "out", half, half_f), list(0.8, "in", down, down_f, down_n), list(1, "line", down, down_f, down_n))
		if ("dead swipe")
			// On the ground, up on one elbow: a hand goes out along it for a leg.
			var/list/out = limb_pose(ra = 172, re = 2, la = 96, le = 60, rl = 6, rk = -8, ll = 2, lean = -4, head = -18)
			var/list/back = limb_pose(ra = 128, re = 58, la = 96, le = 60, rl = 4, rk = -6, ll = 4, lean = 6, head = -6)
			for (var/list/P in list(out, back))
				P["steady"] = 2
			return list(list(1.5, "in", out, out), list(1.5, "out", back, back), list(1.5, "line", back, back))
		if ("dead sway")
			var/list/one = limb_pose(ra = 12, re = 8, la = 4, le = 14, rl = 3, rk = -5, ll = -3, lk = -3, lean = 5, head = 14, nod = 1)
			var/list/one_f = limb_pose(ra = 8, la = 4, hip = 1, lean = 4, head = 9, nod = 1.4)
			var/list/other = limb_pose(ra = 4, re = 6, la = 12, le = 10, rl = -2, rk = -3, ll = 4, lk = -6, lean = -2, head = 10, nod = 1)
			var/list/other_f = limb_pose(ra = 4, la = 9, hip = -1, lean = -4, head = -6, nod = 1.4)
			return list(list(7, "ease", one, one_f), list(9, "ease", other, other_f), list(8, "ease", one, one_f))
		if ("dead twitch")
			var/list/one = limb_pose(ra = 30, re = 62, la = 6, le = 10, lean = 3, head = -20, nod = 0.5)
			var/list/one_f = limb_pose(ra = 26, re = -70, la = 6, hip = -0.8, lean = -3, head = -18, nod = 0.5)
			var/list/slack = limb_pose(ra = 10, re = 12, la = 6, le = 10, lean = 4, head = 12, nod = 1)
			var/list/slack_f = limb_pose(ra = 8, la = 6, lean = 2, head = 10, nod = 1.2)
			return list(list(1, "out", one, one_f), list(1, "out", slack, slack_f), list(0.8, "out", one, one_f), list(5, "ease", slack, slack_f))
		if ("dead sniff")
			// The head comes up and goes round after something it heard or smelled.
			var/list/up = limb_pose(ra = 16, re = 18, la = 10, le = 14, lean = 2, head = -18, nod = -0.6)
			var/list/up_f = limb_pose(ra = 8, la = 8, lean = 1, head = 13, nod = -0.8)
			var/list/other = limb_pose(ra = 14, re = 16, la = 10, le = 14, lean = 4, head = -8, nod = -0.2)
			var/list/other_f = limb_pose(ra = 8, la = 8, lean = -1, head = -13, nod = -0.8)
			return list(list(4, "ease", up, up_f), list(6, "ease", other, other_f), list(4, "ease", up, up_f))
	return null

/// Plays an act, when somebody can see it. Returns TRUE when it plays.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/limb_act(act, left = prob(50))
	if (!body_motion_watched() || !limbs_can())
		return FALSE
	if (pose != WALKER_STANDING)
		if (pose != WALKER_CRAWLING || findtext(act, "hit "))
			return FALSE
		act = "dead swipe"
	var/obj/effect/limb_rig/person/walker/R = limbs()
	return R?.act(act, left)

/// Keeps its hands on whoever it has hold of for a moment.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/limb_hold(time)
	if (pose != WALKER_STANDING || !body_motion_watched() || !limbs_can())
		return
	var/obj/effect/limb_rig/person/walker/R = limbs()
	R?.take_stance("dead hold", FALSE, time)

/obj/effect/limb_rig/person/walker/stance_ok()
	return corpse.prey && corpse.pose == WALKER_STANDING && get_dist(corpse, corpse.prey) <= 1

// maul() says what the blow was; anything else in its way it pounds on.
/mob/living/simple_animal/hostile/human/zombie/walker/limb_blow_at(atom/target)
	if (!body_motion_watched() || !limbs_can())
		return FALSE
	return ishuman(target) || limb_act("dead pound")

/// Shows a blow taken from attacker, unless it is striking itself.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/limb_struck(atom/attacker)
	var/obj/effect/limb_rig/person/walker/R = limb_rig
	if (!attacker || R?.acting)
		return
	limb_act((get_dir(src, attacker) & turn(limb_facing(dir), 180)) ? "hit back" : "hit front")

// ---------------------------------------------------------------- falling, getting up, feeding

/// Returns its transform on its feet or on the ground.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/pose_transform()
	return pose == WALKER_STANDING ? null : turn(matrix(), lies_left ? -90 : 90)

/// Shows it going down, or getting up, from the transform it had before.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/limb_topple(matrix/before)
	if (!body_motion_watched() || !limbs_can())
		return FALSE
	var/standing = pose == WALKER_STANDING
	var/obj/effect/limb_rig/person/walker/R = limbs()
	if (!R)
		return FALSE
	R.drop_stance()
	R.once(standing ? limb_rise_moves() : limb_fall_moves())
	body_motion_topple(src, before, pose_transform() || matrix(), standing ? 3 : 1)
	return TRUE

/// Turns one that crawls so that its head goes first.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/lie_along()
	if (pose == WALKER_STANDING || !(dir & (EAST | WEST)) || lies_left == !!(dir & WEST))
		return
	lies_left = !lies_left
	transform = pose_transform()

/// Shows it down on its knees over a body, for as long as feeds_until says.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/limb_feed()
	if (pose != WALKER_STANDING || !body_motion_watched() || !limbs_can())
		return
	var/obj/effect/limb_rig/person/walker/R = limbs()
	R?.feed()

/// Kneels and eats: the hands dig, the head goes down to them and comes up to chew.
/obj/effect/limb_rig/person/walker/proc/feed()
	set waitfor = FALSE
	var/me = start(LIMBS_ONCE)
	face_all(limb_facing(owner.dir))
	var/list/rounds = limb_feeding_poses()
	var/n = 0
	while (run == me && corpse && corpse.pose == WALKER_STANDING && !corpse.prey && world.time < corpse.feeds_until)
		var/list/move = rounds[n % rounds.len + 1]
		var/time = n ? move[1] : 5
		n++
		for (var/obj/effect/limb_rig/R in rigs())
			R.strike(limb_faced_round(move[3], move[4], null, R.facing, FALSE, 0, 3), time, move[2])
		sleep(time)
	if (run == me && owner)
		once(limb_rise_moves())

/// Returns the round of somebody kneeling at a meal, each move as the core's acts are written.
/proc/limb_feeding_poses()
	var/static/list/kept = null
	if (kept)
		return kept
	var/list/dig = limb_pose(ra = 62, re = 14, la = 46, le = 24, rl = 78, rk = -82, ll = -4, lk = -84, lean = 46, head = 14)
	var/list/dig_f = limb_pose(ra = 24, re = -44, la = 30, le = -58, rl = 54, rk = -96, ll = 54, lk = -96, nod = 4)
	var/list/pull = limb_pose(ra = 70, re = 62, la = 58, le = 66, rl = 78, rk = -82, ll = -4, lk = -84, lean = 40, head = 24)
	var/list/pull_f = limb_pose(ra = 30, re = -104, la = 30, le = -100, rl = 54, rk = -96, ll = 54, lk = -96, lean = 3, head = 8, nod = 4)
	var/list/chew = limb_pose(ra = 66, re = 70, la = 54, le = 74, rl = 78, rk = -82, ll = -4, lk = -84, lean = 30, head = -4)
	var/list/chew_f = limb_pose(ra = 34, re = -112, la = 34, le = -108, rl = 54, rk = -96, ll = 54, lk = -96, lean = -3, head = -9, nod = 2)
	kept = list(
		list(4, "ease", dig, dig_f), list(1.5, "in", pull, pull_f), list(2, "out", dig, dig_f), list(1.5, "in", pull, pull_f),
		list(4, "out", chew, chew_f), list(2, "ease", pull, pull_f), list(3, "ease", chew, chew_f))
	return kept

#undef DEAD_CUTS_MOST
