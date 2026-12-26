// Dances for people who take things easy, and for the ones who don't (dancing.dm).
// A glass or a cup stays level in the hand through all of them. "stroll" and
// "panic run" go on while the dancer really walks: the gait takes on their manner.

/// Returns the names of the dances in this file.
/proc/dance_easy_names()
	return list("stretch", "sip", "stroll", "lean back", "shrug", "panic run", "point and shout", "give up",
		"letter i", "letter d", "letter g", "letter a", "letter f", "hammock swing", "hammock sip")

/// Returns the dances that are done once and then end.
/proc/dance_single()
	var/static/list/cached = null
	if (!cached)
		cached = list("stretch", "sip", "lean back", "shrug")
	return cached

/// Returns the dances that carry on in the dancer's walk.
/proc/dance_walks()
	var/static/list/cached = null
	if (!cached)
		cached = list("stroll", "panic run")
	return cached

/// Returns the dances that are done lying in a hammock.
/proc/dance_lounging()
	var/static/list/cached = null
	if (!cached)
		cached = list("hammock swing", "hammock sip")
	return cached

/// Returns TRUE when this person dances, on the spot or while walking.
/mob/living/human/proc/dancing()
	return dance_rig && (dance_rig.mode == LIMBS_DANCE || dance_rig.manner)

/// Returns which hand holds a drink, "r" or "l", or null.
/obj/effect/dance_rig/proc/cup_side()
	if (istype(dancer?.r_hand, /obj/item/weapon/reagent_containers/food/drinks))
		return "r"
	if (istype(dancer?.l_hand, /obj/item/weapon/reagent_containers/food/drinks))
		return "l"
	return null

/// Returns which hand carries a light that is lit, "r" or "l", or null.
/obj/effect/dance_rig/proc/light_side()
	for (var/s in list("r", "l"))
		var/obj/item/flashlight/light = s == "r" ? dancer?.r_hand : dancer?.l_hand
		if (istype(light) && light.on)
			return s
	return null

/// Bends the arm with a drink so the drink is held up in front of the chest, and returns the pose.
/proc/dance_keep_cup(list/P, cup, side)
	if (cup)
		P["[cup]_arm"] = side ? 34 : 30
		P["[cup]_elbow"] = side ? 62 : -112
		P["[cup]_ashort"] = 0
	return P

/// Returns one round of one of the dances in this file.
/proc/dance_easy_steps(dance, obj/effect/dance_rig/R)
	. = list()
	var/side = R.home & (EAST | WEST)
	var/f = R.home == WEST ? -1 : 1
	var/cup = R.cup_side()
	var/list/still = dance_keep_cup(dance_pose(ra = 4, la = 4), cup, side)
	switch (dance)
		if ("stretch")
			// Arms up and wide, up on the toes, a yawn behind the hand, and a shake of the shoulders.
			var/list/reach = side ? dance_pose(ra = 168, re = 6, la = 156, le = 10, lean = f * -9, head = f * -12, hop = 1) : dance_pose(ra = 164, re = 8, la = 164, le = 8, lean = -5, head = -8, nod = -0.6, hop = 1)
			var/list/wide = side ? dance_pose(ra = 104, re = 20, la = -46, le = -6, lean = f * -6, head = f * -8) : dance_pose(ra = 104, re = 22, la = 104, le = 22, lean = 4, head = 7)
			var/list/yawn = side ? dance_pose(ra = 56, re = 100, la = 6, lean = f * -4, head = f * -12) : dance_pose(ra = 34, re = -156, la = 8, head = -7, nod = -0.5)
			. += list(list(1.5, "ease", 0, reach), list(1, "line", 0, reach), list(1, "ease", 0, wide), list(0.5, "line", 0, wide))
			// A drink stays out of the yawn's way: it's the other hand that covers the mouth.
			yawn = dance_keep_cup((cup == "r" ? limb_pose_other_hand(yawn) : yawn), cup, side)
			. += list(list(1, "ease", 0, yawn), list(1.5, "line", 0, yawn), list(1.5, "ease", 0, still))
		if ("sip")
			var/hand = cup || "r"
			var/list/ready = dance_keep_cup(dance_pose(ra = 4, la = 4), hand, side)
			var/list/up = side ? dance_pose(ra = 54, re = 88, la = 6, lean = f * -4, head = f * -10) : dance_pose(ra = 38, re = -148, la = 6, nod = -0.5)
			if (hand == "l")
				up = limb_pose_other_hand(up)
			up["tip"] = 34
			. += list(list(0.4, "ease", 0, ready), list(0.8, "ease", 0, up), list(1.3, "line", 0, up), list(0.9, "ease", 0, ready), list(0.6, "line", 0, ready))
		if ("stroll")
			// Two steps a bar of two beats: the same picture as the walk, on the spot.
			for (var/i = 1 to 16)
				. += list(list(0.25, "line", 0, human_gait_pose("stroll", i * 45, R.home, cup)))
		if ("panic run")
			for (var/i = 1 to 8)
				. += list(list(0.25, "line", 0, human_gait_pose("panic run", i * 90, R.home, null)))
		if ("lean back")
			// Bends back from the knees, lets it pass over, and comes up again.
			var/list/under = side ? dance_pose(ra = 40, re = 26, la = -38, le = -8, rl = 46, rk = -98, ll = 34, lk = -88, lean = f * -50, head = f * 10) : dance_pose(ra = 74, re = 10, la = 74, le = 10, rl = 44, rk = -86, ll = 44, lk = -86, nod = 2, squash = 0.2)
			if (cup)
				under["[cup]_arm"] = side ? 74 : 60
				under["[cup]_elbow"] = side ? 6 : -30
			. += list(list(0.6, "out", 0, under), list(1.4, "line", 0, under), list(1, "ease", 0, still), list(1, "line", 0, still))
		if ("shrug")
			var/list/up = side ? dance_pose(ra = 24, re = 66, la = 18, le = 72, head = f * -7, nod = 1.6) : dance_pose(ra = 30, re = 64, la = 30, le = 64, head = 9, nod = 1.6)
			. += list(list(0.4, "out", 0, up), list(2, "line", 0, up), list(0.6, "in", 0, still), list(1, "line", 0, still))
		if ("point and shout")
			var/list/out = side ? dance_pose(ra = 92, re = 2, la = -26, le = 40, rl = 26, rk = -14, ll = -20, lk = -8, lean = f * 13, head = f * -6) : dance_pose(ra = 34, re = -80, la = 94, le = 2, rl = 10, ll = 16, hip = -1, lean = 9, head = -3)
			var/list/back = side ? dance_pose(ra = 62, re = 66, la = -14, le = 50, rl = 16, rk = -12, ll = -10, lk = -8, lean = f * 4, head = f * -2) : dance_pose(ra = 34, re = -80, la = 62, le = 60, rl = 10, ll = 14, lean = 3, head = -2)
			. += dance_again(list(list(0.2, "out", 0, out), list(0.4, "line", 0, out), list(0.4, "ease", 0, back)), 2)
		if ("give up")
			var/list/sat = side ? dance_pose(ra = 40, re = 34, la = 36, le = 38, rl = 98, rk = -84, ll = 90, lk = -76, lean = f * 14, head = f * 16) : dance_pose(ra = 24, re = -34, la = 24, le = -34, rl = 62, rk = -116, ll = 62, lk = -116, nod = 2.5, lean = 2)
			if (R.rounds)
				// Sat down for good.
				. += list(list(8, "line", 0, sat))
				return
			var/list/look = side ? dance_pose(ra = 6, la = 6, lean = f * -6, head = f * -20) : dance_pose(ra = 8, la = 8, nod = -1, head = -9)
			var/list/sigh = side ? dance_pose(ra = 2, la = 2, lean = f * 7, head = f * 14) : dance_pose(ra = 2, la = 2, nod = 2.5)
			. += list(list(1, "ease", 0, look), list(2, "line", 0, look), list(1, "in", 0, sigh), list(1, "line", 0, sigh), list(1.4, "in", 0, sat, "dust"), list(1.6, "line", 0, sat))
		if ("letter i", "letter d", "letter g", "letter a", "letter f")
			var/list/P = null
			switch (dance)
				if ("letter i")
					P = dance_pose(ra = 177, la = 177, rl = -2, ll = -2)
				if ("letter d")
					// The body is the upright, one arm and one leg the bow.
					P = dance_pose(ra = 177, rl = -2, la = 112, le = 92, ll = 44, lk = -84)
				if ("letter g")
					// Bent round to one side, the lower hand turned in for the bar.
					P = dance_pose(ra = 150, re = 74, la = 66, le = -140, rl = -4, ll = 34, lk = 8, lean = -5, head = 14)
				if ("letter a")
					P = dance_pose(ra = 160, re = 32, la = 160, le = 32, rl = 27, ll = 27)
				if ("letter f")
					P = dance_pose(la = 116, le = -26, ra = -70, re = -14, rl = -2, ll = -2)
			. += list(list(0.2, "out", SOUTH, P), list(3.8, "line", 0, P))
		if ("hammock swing", "hammock sip")
			// One arm behind the head and a knee up. The hammock and whoever lies in it go to and fro together.
			var/free = cup == "l" ? "r" : "l"
			var/list/P = dance_pose(ra = 20, re = -60, rl = 4, ll = 26, lk = -52)
			P["[free]_arm"] = 148
			P["[free]_elbow"] = 84
			var/hand = free == "l" ? "r" : "l"
			P["[hand]_arm"] = 40
			P["[hand]_elbow"] = -96
			var/list/up = P.Copy()
			up["[hand]_arm"] = 38
			up["[hand]_elbow"] = -146
			up["tip"] = 34
			for (var/i = 0 to 7)
				. += list(list(0.5, "line", 0, dance == "hammock sip" && (i in 2 to 5) ? up : P, "swing [i % 8]"))

/// Swings the hammock and its sleeper through one eighth of a swing of four beats.
/obj/effect/dance_rig/proc/swing_hammock(eighth)
	var/obj/structure/bed/hammock/H = dancer?.buckled
	if (!istype(H))
		return
	var/time = beat * 0.5
	var/at_x = round(sin((eighth + 1) * 45) * 5, 0.1)
	var/at_z = round((1 - cos((eighth + 1) * 90)) * 0.7, 0.1)
	for (var/atom/movable/A in list(H, dancer))
		animate(A, pixel_w = at_x, pixel_z = at_z, time = time, flags = ANIMATION_PARALLEL)

/// Lets the hammock come to rest.
/obj/effect/dance_rig/proc/still_hammock()
	var/obj/structure/bed/hammock/H = dancer?.buckled
	if (istype(H))
		for (var/atom/movable/A in list(H, dancer))
			animate(A, pixel_w = 0, pixel_z = 0, time = 3, flags = ANIMATION_PARALLEL)
