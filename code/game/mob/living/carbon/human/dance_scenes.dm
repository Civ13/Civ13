// More dances (dancing.dm), made for scenes: in a train, in the saddle, on a
// parade, in the open of space. Steps are written like those of dance_moves.dm.

/// Returns the names of the dances in this file.
/proc/dance_scene_names()
	return list("stomp clap", "point", "waddle", "crab walk", "knee slide", "lantern", "nervous step", "weightless", "guard crack", "big number",
		"seat sway", "saddle bounce")

/// Returns one round of one of the dances in this file.
/proc/dance_scene_steps(dance, obj/effect/dance_rig/R)
	. = list()
	var/f = R.home == WEST ? -1 : 1
	switch (dance)
		if ("stomp clap")
			// Stomp, stomp, clap and a rest.
			var/list/lift = dance_pose(ra = 40, re = -20, la = 40, le = -20, rl = 50, rk = -82, lean = 4)
			var/list/down = dance_pose(ra = 30, re = -40, la = 30, le = -40, rl = 20, rk = -30, ll = 20, lk = -30, nod = 1)
			var/list/open = dance_pose(ra = 118, re = 30, la = 118, le = 30, rl = 10, ll = 10)
			var/list/shut = dance_pose(ra = 146, re = 66, la = 146, le = 66, rl = 8, ll = 8, hop = 1)
			. += list(list(0.15, "in", SOUTH, down, "dust"), list(0.6, "out", 0, limb_pose_mirrored(lift)), list(0.4, "in", 0, down, "dust"))
			. += list(list(0.6, "out", 0, open), list(0.25, "in", 0, shut), list(0.6, "out", 0, open), list(0.8, "ease", 0, down), list(0.6, "out", 0, lift))
		if ("point")
			// Snaps out on the beat and stays there.
			var/list/over = dance_pose(ra = 38, re = -85, la = 106, le = -4, rl = 12, ll = 8, hip = -2.5, lean = -5, head = 6, hop = 1)
			var/list/hold = dance_pose(ra = 38, re = -85, la = 98, rl = 12, ll = 8, hip = -2, lean = -3, head = 5)
			. += list(list(0.18, "out", 0, over), list(0.22, "ease", 0, hold), list(3.6, "line", 0, hold))
		if ("waddle")
			// Like a penguin: stiff legs, flippers out, rocking from foot to foot, a tile every four beats.
			var/list/A = dance_pose(ra = 26, re = 14, la = 26, le = 14, rl = 6, rk = -4, hip = 1, lean = 9, head = -5, hop = 0.5)
			A["r_short"] = 3
			var/list/M = dance_pose(ra = 34, re = 10, la = 34, le = 10, rl = 2, ll = 2)
			. += dance_again(dance_sides(list(list(0.5, "out", 0, A), list(0.5, "in", 0, M))), 2)
			.[1] = list(0.5, "out", R.home, A, "stride slow")
		if ("crab walk")
			// Knees wide, claws up, scuttling four beats to one side and four back.
			for (var/way in list(1, -1))
				for (var/i = 0 to 7)
					var/list/P = dance_pose(ra = 96, re = i % 4 < 2 ? 78 : 60, la = 96, le = i % 4 < 2 ? 60 : 78, rl = i % 2 ? 66 : 46, rk = i % 2 ? -96 : -62, ll = i % 2 ? 46 : 66, lk = i % 2 ? -62 : -96, lean = way * 4, hop = i % 2, x = way * (i * 4 - 14))
					. += list(list(0.5, "ease", SOUTH, P))
		if ("knee slide")
			// A run-up, down on both knees, and a long slide with the arms thrown wide; then the same way back.
			var/list/run_up = dance_pose(ra = -40, re = 60, la = 50, le = 70, rl = 50, rk = -70, ll = -20, lk = -30, lean = 12, x = -24)
			var/list/knees = dance_pose(ra = 60, la = 60, rl = 14, rk = -104, ll = 8, lk = -98, lean = -8, x = -16)
			var/list/slid = dance_pose(ra = 128, re = 14, la = 116, le = 20, rl = 24, rk = -114, ll = 18, lk = -108, lean = -20, head = -10, x = 20)
			var/list/fists = dance_pose(ra = 74, re = 100, la = 66, le = 100, rl = 16, rk = -106, ll = 10, lk = -100, lean = -10, head = -6, x = 24)
			. += dance_sides(list(list(0.7, "ease", EAST, run_up), list(0.3, "in", 0, knees, "dust"), list(1.4, "out", 0, slid, "dust"), list(0.3, "in", 0, fists), list(0.6, "out", 0, slid), list(0.7, "ease", 0, dance_pose(ra = 30, la = 30, rl = 8, ll = 8, x = 24))))
		if ("lantern")
			// Slow and even: both hands sweep up to one side, then the other, two claps and a bow of the head.
			var/list/up = dance_pose(ra = 60, re = 60, la = 128, le = 20, rl = 6, ll = 20, lk = -10, hip = -2, lean = 6, head = 6)
			var/list/low = dance_pose(ra = 30, re = -60, la = 44, le = -30, rl = 14, rk = -24, ll = 10, lk = -18, lean = -2)
			. += dance_sides(list(list(1, "ease", SOUTH, low), list(1.4, "ease", 0, up), list(0.6, "line", 0, up)))
			. += list(list(0.5, "in", 0, dance_pose(ra = 36, re = -112, la = 36, le = -112, rl = 6, ll = 6, nod = 1)), list(0.5, "out", 0, dance_pose(ra = 60, re = -60, la = 60, le = -60, rl = 6, ll = 6)))
			. += list(list(0.5, "in", 0, dance_pose(ra = 36, re = -112, la = 36, le = -112, rl = 6, ll = 6, nod = 2)), list(0.5, "ease", 0, dance_pose(ra = 24, re = -20, la = 24, le = -20, rl = 4, ll = 4)))
		if ("nervous step")
			// Hands up at the chest, knees knocking, looking about, backing off a tile every four beats.
			var/list/A = dance_pose(ra = 34, re = 100, la = 26, le = 106, rl = 16, rk = -30, ll = -6, lk = -12, lean = f * -5, head = f * 8, x = 0.6)
			var/list/B = dance_pose(ra = 30, re = 106, la = 32, le = 98, rl = 8, rk = -20, ll = 8, lk = -20, lean = f * -3, head = f * -6, x = -0.6)
			if (!(R.home & (EAST | WEST)))
				A = dance_pose(ra = 36, re = -122, la = 30, le = -116, rl = 14, rk = -36, ll = 2, lk = -8, hip = 1, lean = 3, head = 9, x = 0.6)
				B = dance_pose(ra = 30, re = -116, la = 34, le = -122, rl = -4, rk = 6, ll = -4, lk = 6, lean = -2, head = -9, x = -0.6)
			for (var/i = 1 to 4)
				. += list(list(0.25, "out", 0, A), list(0.25, "in", 0, B), list(0.25, "out", 0, dance_nervous(A)), list(0.25, "in", 0, B))
			.[1] += "stride away"
		if ("weightless")
			// Adrift, turning slowly end over end.
			for (var/i = 1 to 8)
				var/list/P = i % 2 ? dance_pose(ra = 70, re = 24, la = 96, le = -20, rl = 26, rk = -34, ll = 10, lk = -14, head = 6) : dance_pose(ra = 98, re = -16, la = 66, le = 30, rl = 8, rk = -12, ll = 30, lk = -40, head = -6)
				P["spin"] = i * 45
				P["float"] = 1
				P["y"] = 8 + (i % 4 < 2 ? 3 : 0)
				P["flare"] = 0.6
				. += list(list(2, "line", i == 1 ? SOUTH : 0, P))
		if ("guard crack")
			// Stands to attention while one part after another gives in: toe, knee, shoulder, a rest, finger, head, hat; then the point.
			var/list/still = dance_pose()
			var/list/parts = list(
				dance_pose(ll = 18),
				dance_pose(ll = 34, lk = -52),
				dance_pose(la = 16, le = -34, lean = -4, hip = 1),
				null,
				dance_pose(la = 34, le = 70),
				dance_pose(head = 17),
				dance_pose(la = 104, le = 118, head = -9, lean = 2))
			for (var/i = 1 to parts.len)
				var/list/P = parts[i]
				. += list(list(0.14, "out", SOUTH, P), list(0.36, "line", 0, P), list(0.5, "ease", 0, still))
			. += list(list(0.18, "out", 0, dance_pose(ra = 38, re = -85, la = 106, le = -4, rl = 12, ll = 8, hip = -2.5, lean = -5, head = 6, hop = 1)), list(0.82, "line", 0, dance_pose(ra = 38, re = -85, la = 98, rl = 12, ll = 8, hip = -2, lean = -3, head = 5)))
		if ("big number")
			// Ten beats of everything, one move to a beat, and a point on the eleventh that is held to the end.
			var/list/low = dance_pose(ra = 58, re = -20, la = 58, le = -20, rl = 48, rk = -78, ll = 48, lk = -78, nod = 1)
			var/list/high = dance_pose(ra = 150, re = 8, la = 150, le = 8, rl = 14, ll = 14, hop = 4)
			var/list/hit = dance_pose(ra = 38, re = -85, la = 134, le = 6, rl = 12, ll = 6, hip = -2.5, lean = -6, head = 7)
			var/list/tight = dance_pose(ra = 34, re = -115, la = 34, le = -115, rl = 4, ll = 4, hop = 2, flare = 1)
			var/list/shut = dance_pose(ra = 146, re = 66, la = 146, le = 66, rl = 10, rk = -14, ll = 10, lk = -14)
			var/list/kick = dance_pose(ra = 70, re = 10, la = 70, le = 10, rl = 50, rk = -4, ll = 4, lk = -8, lean = 5, hop = 2, flare = 0.6)
			var/list/wind = dance_pose(ra = 34, re = -100, la = 20, le = -60, rl = 26, rk = -46, ll = 26, lk = -46, nod = 1)
			. += list(list(0.15, "in", SOUTH, low, "dust"), list(0.85, "line", 0, low))
			. += list(list(0.4, "out", 0, high), list(0.6, "in", 0, dance_pose(ra = 60, la = 60, rl = 8, ll = 8)))
			. += list(list(0.2, "out", 0, hit), list(0.8, "line", 0, hit), list(0.3, "out", 0, limb_pose_mirrored(hit)), list(0.7, "line", 0, limb_pose_mirrored(hit)))
			for (var/way in list(WEST, NORTH, EAST, SOUTH))
				. += list(list(0.5, "line", way, tight))
			. += list(list(0.2, "in", 0, shut), list(0.8, "ease", 0, dance_pose(ra = 60, la = 60, rl = 14, rk = -24, ll = 14, lk = -24)))
			. += dance_sides(list(list(0.35, "out", 0, kick), list(0.65, "in", 0, dance_pose(ra = 50, la = 50, rl = 8, ll = 8))))
			. += list(list(1, "ease", 0, wind))
			. += list(list(0.18, "out", 0, dance_pose(ra = 38, re = -85, la = 106, le = -4, rl = 12, ll = 8, hip = -2.5, lean = -5, head = 6, hop = 1)), list(5.82, "line", 0, dance_pose(ra = 38, re = -85, la = 98, rl = 12, ll = 8, hip = -2, lean = -3, head = 5)))
		if ("seat sway")
			// Everyone on the bench leans one way, then the other.
			var/side = R.home & (EAST | WEST)
			var/list/A = dance_pose(ra = 14, re = 20, la = 14, le = 20, rl = side ? 74 : 10, rk = side ? -72 : 0, ll = side ? 74 : 10, lk = side ? -72 : 0, lean = 10, head = -6)
			if (!side)
				A["r_short"] = 4
				A["l_short"] = 4
			A["steady"] = 2
			. += list(list(1.6, "ease", 0, A), list(0.4, "line", 0, A), list(1.6, "ease", 0, limb_pose_mirrored(A)), list(0.4, "line", 0, limb_pose_mirrored(A)))
		if ("saddle bounce")
			// Up out of the saddle and down again on every beat, the reins held.
			var/list/up = dance_pose(ra = 30, re = 50, la = 30, le = 50, hop = 4, lean = f * 4, head = f * -3)
			var/list/down = dance_pose(ra = 20, re = 66, la = 20, le = 66, nod = 1, lean = f * -2)
			. += dance_again(list(list(0.45, "out", 0, up), list(0.55, "in", 0, down)), 4)

/// Returns a pose with its legs swapped and its head looking the other way, the arms left as they are.
/proc/dance_nervous(list/P)
	. = P.Copy()
	for (var/k in list("leg", "knee"))
		.["r_[k]"] = P["l_[k]"]
		.["l_[k]"] = P["r_[k]"]
	.["head"] = -P["head"]
	.["x"] = -P["x"]
