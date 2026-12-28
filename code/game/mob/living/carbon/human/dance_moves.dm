// More dances (dancing.dm), in beats like those of dance_steps.dm. All of them run
// for a whole number of bars of four beats, so they join up with each other and
// with a song. Numbers of a pose are written with dance_pose()'s short names.

/// Returns the names of the dances in this file.
/proc/dance_more_names()
	return list(
		// For the hook of a song, and to join others together.
		"check", "drop", "freeze", "clap", "bounce", "strut", "two step",
		"spin north", "spin east", "spin south", "spin west",
		// On the feet.
		"floss", "running man", "shuffle", "moonwalk", "arm wave", "hype", "raise the roof", "sprinkler", "lasso", "scythe",
		"hand jive", "tomb walk", "heel tap", "snap", "shimmy", "hip roll", "chicken", "hornpipe", "highland", "flamenco",
		"polka", "leap", "march", "swagger", "zombie", "puppet", "air guitar", "air drums", "conductor", "cheer",
		"kick step", "high kick", "stomp", "swim", "hitchhike", "salute snap", "bow", "money rain", "conga",
		// On the floor and in the air.
		"backflip", "cartwheel", "worm", "windmill", "headspin", "handstand", "six step", "spin kick", "star jump", "superman", "splits",
		// Sitting, riding, rowing, carrying.
		"seat bop", "seat wave", "saddle bop", "row", "carry bop",
		// Two people.
		"tango", "swing", "high five") + dance_scene_names() + dance_easy_names() + dance_rave_names() + dance_hit_names()

/// Returns these steps, then the same again with left and right swapped.
/proc/dance_sides(list/steps)
	. = steps.Copy()
	for (var/list/move in steps)
		var/way = move[3]
		if (way == EAST || way == WEST)
			way = turn(way, 180)
		var/list/other = list(move[1], move[2], way, move[4] ? limb_pose_mirrored(move[4]) : null)
		if (move.len > 4)
			other += move[5]
		. += list(other)

/// Returns these steps a number of times over.
/proc/dance_again(list/steps, times)
	. = list()
	for (var/i = 1 to times)
		. += steps

/// Returns one round of one of the dances in this file.
/proc/dance_more_steps(dance, obj/effect/dance_rig/R)
	. = list()
	switch (dance)
		if ("check")
			// One sharp point on every beat, held till the next; the fourth draws a tick in the air.
			var/list/set_l = dance_pose(ra = 38, re = -85, la = 30, le = -110, rl = 8, ll = 12, lk = -14, hip = 1.5, lean = 3)
			var/list/up_l = dance_pose(ra = 38, re = -85, la = 128, le = 4, rl = 12, ll = 6, hip = -2.5, lean = -6, head = 7)
			var/list/set_r = limb_pose_mirrored(set_l)
			var/list/up_r = limb_pose_mirrored(up_l)
			var/list/both_in = dance_pose(ra = 30, re = -120, la = 30, le = -120, rl = 14, rk = -26, ll = 14, lk = -26, nod = 1)
			var/list/both_out = dance_pose(ra = 72, re = 6, la = 72, le = 6, rl = 14, ll = 14)
			var/list/tick_a = dance_pose(ra = 38, re = -85, la = -12, le = -28, rl = 12, rk = -20, ll = 12, lk = -20, lean = -8, nod = 1)
			var/list/tick_b = dance_pose(ra = 38, re = -85, la = 146, le = 2, rl = 14, ll = 10, hip = -3, lean = 8, head = 8, hop = 2)
			var/list/parts = list(list(set_l, up_l), list(set_r, up_r), list(both_in, both_out), list(tick_a, tick_b))
			for (var/i = 1 to 4)
				. += list(list(0.18, "out", 0, parts[i][2], i == 4 ? "tick" : null))
				. += list(list(0.52, "line", 0, parts[i][2]))
				. += list(list(0.3, "in", 0, parts[i % 4 + 1][1]))
			.[1][3] = SOUTH
		if ("drop")
			// Everyone lands low together on the first beat, holds it, then bounces.
			var/list/land = dance_pose(ra = 62, re = -20, la = 62, le = -20, rl = 52, rk = -84, ll = 52, lk = -84, nod = 2, squash = 0.12)
			var/list/low = dance_pose(ra = 56, re = -20, la = 56, le = -20, rl = 46, rk = -74, ll = 46, lk = -74, nod = 1)
			var/list/up = dance_pose(ra = 150, re = 10, la = 150, le = 10, rl = 12, ll = 12, hop = 5)
			. += list(list(0.12, "in", SOUTH, land, "dust"))
			. += list(list(0.4, "out", 0, low))
			. += list(list(1.48, "line", 0, low))
			for (var/i = 1 to 2)
				. += list(list(0.5, "out", 0, up))
				. += list(list(0.5, "in", 0, low))
		if ("freeze")
			. += list(list(4, "line", 0, null))
		if ("clap")
			var/list/open = dance_pose(ra = 72, re = -30, la = 72, le = -30, rl = 8, rk = -12, ll = 8, lk = -12)
			var/list/shut = dance_pose(ra = 36, re = -112, la = 36, le = -112, rl = 8, ll = 8, hop = 1)
			for (var/i = 1 to 4)
				. += list(list(0.2, "in", SOUTH, shut))
				. += list(list(0.8, "ease", 0, open))
		if ("bounce")
			var/list/down = dance_pose(ra = 24, re = 50, la = 24, le = 50, rl = 18, rk = -34, ll = 18, lk = -34, nod = 1)
			var/list/up = dance_pose(ra = 18, re = 34, la = 18, le = 34, rl = 8, ll = 8)
			for (var/i = 1 to 4)
				. += list(list(0.4, "in", SOUTH, down))
				. += list(list(0.6, "out", 0, up))
		if ("two step")
			var/list/out_l = dance_pose(ra = 28, re = 40, la = 40, le = 50, rl = 4, ll = 26, hip = 2, x = 5, lean = -3, head = -4)
			var/list/in_l = dance_pose(ra = 20, re = -30, la = 20, le = -30, rl = 6, rk = -12, ll = 6, lk = -12, x = 5)
			. += dance_sides(list(list(1, "ease", SOUTH, out_l), list(1, "ease", 0, in_l)))
		if ("strut")
			// Two steps to a tile, on the beat: three tiles the way the dancer faces, a pose, and back to the start.
			var/way = R.home
			for (var/leg in list(way, turn(way, 180)))
				for (var/i = 1 to 3)
					. += dance_strut(leg, leg == way ? "stride" : "stride back")
				. += list(list(0.5, "ease", 0, dance_pose(ra = 34, re = -85, la = 34, le = -85, rl = 14, ll = 4, hip = 3, lean = -3, head = 5)))
				. += list(list(1.5, "line", 0, dance_pose(ra = 34, re = -85, la = 34, le = -85, rl = 14, ll = 4, hip = 3, lean = -3, head = 5)))
			// Turns round to where it began.
			. += list(list(0.001, "line", way, list()))
		if ("conga")
			// One, two, three, kick: a tile every four beats, straight on the way the dancer faces.
			var/side = R.home & (EAST | WEST)
			var/list/kick = side ? dance_pose(ra = 60, re = 50, la = 60, le = 50, rl = 62, rk = -4, ll = 4, lk = -10, lean = -4) : dance_pose(ra = 44, re = -70, la = 44, le = -70, rl = 58, rk = -4, ll = 2, lk = -8, hip = -3, lean = 5)
			var/list/walk = dance_strut(R.home, "stride on")
			// The hands ride on the hips of whoever is in front.
			for (var/list/move in walk)
				var/list/P = move[4]
				for (var/s in list("r", "l"))
					P["[s]_arm"] = side ? 60 : 44
					P["[s]_elbow"] = side ? 50 : -70
			. += dance_sides(walk + list(list(0.6, "out", 0, walk[1][4]), list(0.4, "ease", 0, walk[2][4]), list(0.4, "out", 0, kick), list(0.6, "ease", 0, walk[2][4])))
			// The second half walks the same way, not back.
			for (var/list/move in .)
				if (move[3])
					move[3] = R.home
		if ("spin north", "spin east", "spin south", "spin west")
			var/list/ways = list(SOUTH, WEST, NORTH, EAST)
			var/last = ways.Find(list("spin north" = NORTH, "spin east" = EAST, "spin south" = SOUTH, "spin west" = WEST)[dance])
			var/list/tight = dance_pose(ra = 34, re = -115, la = 34, le = -115, rl = 4, ll = 4, hop = 2, flare = 1)
			. += list(list(0.4, "ease", 0, dance_pose(ra = 60, la = 60, rl = 16, rk = -30, ll = 16, lk = -30, flare = 0.3)))
			for (var/i = 1 to 8)
				. += list(list(0.2, "line", ways[(last + i - 1) % 4 + 1], tight))
			. += list(list(0.2, "out", 0, dance_pose(ra = 74, re = 8, la = 74, le = 8, rl = 14, ll = 14, flare = 0.6)))
			. += list(list(1.8, "line", 0, dance_pose(ra = 74, re = 8, la = 74, le = 8, rl = 14, ll = 14)))
		if ("floss")
			var/list/A = dance_pose(ra = 40, re = 4, la = -30, le = -6, hip = 3, lean = -3, rl = 4, ll = 4)
			var/list/B = dance_pose(ra = -30, re = -6, la = 40, le = 4, hip = -3, lean = 3, rl = 4, ll = 4)
			for (var/i = 1 to 4)
				. += list(list(0.5, "ease", SOUTH, A))
				. += list(list(0.5, "ease", 0, B))
		if ("running man")
			var/list/A = dance_pose(ra = 60, re = 70, la = -40, le = 60, rl = -34, rk = -20, ll = 62, lk = -76, lean = 4, hop = 1)
			var/list/M = dance_pose(ra = 10, re = 70, la = 10, le = 70, rl = 18, rk = -34, ll = 18, lk = -34, lean = 4)
			for (var/way in list(EAST, WEST))
				. += list(list(0.5, "out", way, A), list(0.5, "in", 0, M), list(0.5, "out", 0, limb_pose_mirrored(A)), list(0.5, "in", 0, M))
		if ("shuffle")
			var/list/A = dance_pose(ra = 60, re = 30, la = -30, le = 30, rl = 44, rk = -6, ll = -26, lk = -20, hop = 1)
			var/list/B = dance_pose(ra = 20, re = 50, la = 20, le = 50, rl = 4, rk = -8, ll = 52, lk = -80)
			for (var/way in list(EAST, WEST))
				for (var/i = 1 to 2)
					. += list(list(0.25, "out", way, A), list(0.25, "ease", 0, B), list(0.25, "out", 0, limb_pose_mirrored(A)), list(0.25, "ease", 0, limb_pose_mirrored(B)))
		if ("moonwalk")
			// Side on, gliding backwards: one foot flat and sliding, the other up on its toe.
			for (var/way in list(EAST, WEST))
				var/back = way == EAST ? -1 : 1
				for (var/i = 1 to 2)
					var/list/A = dance_pose(ra = -16, re = 26, la = 24, le = 22, rl = -24, ll = 20, lk = -36, lean = back * -4, x = back * (i * 6 - 12))
					var/list/B = limb_pose_mirrored(A)
					B["x"] = back * (i * 6 - 9)
					B["lean"] = back * -4
					. += list(list(0.5, "ease", way, A), list(0.5, "ease", 0, B))
		if ("arm wave")
			// A ripple from one hand to the other.
			var/list/bend = list(list(78, 58, 88, 0), list(122, -62, 88, 0), list(104, -24, 100, -8), list(84, 0, 104, -24), list(84, 0, 122, -62), list(88, 0, 78, 58), list(88, 0, 72, 14), list(72, 14, 88, 0))
			var/i = 0
			for (var/list/b in bend)
				i++
				. += list(list(0.5, "ease", SOUTH, dance_pose(ra = b[1], re = b[2], la = b[3], le = b[4], rl = 8, ll = 8, hip = (i - 4.5) * 0.5, head = (4.5 - i) * 1.6)))
		if ("hype")
			var/list/down = dance_pose(ra = 30, re = 40, la = 120, le = -30, rl = 20, rk = -40, ll = 20, lk = -40)
			var/list/up = dance_pose(ra = 30, re = 40, la = 172, le = 4, rl = 10, rk = -30, ll = 10, lk = -30, hop = 10)
			for (var/i = 1 to 4)
				. += list(list(0.55, "out", SOUTH, up), list(0.45, "in", 0, down))
		if ("raise the roof")
			var/list/down = dance_pose(ra = 74, re = 84, la = 74, le = 84, rl = 18, rk = -34, ll = 18, lk = -34)
			var/list/up = dance_pose(ra = 128, re = 48, la = 128, le = 48, rl = 8, ll = 8)
			for (var/i = 1 to 4)
				. += list(list(0.4, "out", SOUTH, up), list(0.6, "ease", 0, down))
		if ("sprinkler")
			// One hand behind the head, the other arm sweeping round in clicks, then whipped back.
			for (var/i = 0 to 5)
				var/list/P = dance_pose(ra = 118, re = 128, la = 96 - i * 7, le = i * -3, hip = 2 - i * 0.6, lean = i * 1.5 - 4, head = i * 2 - 5, rl = 10, ll = 10, lk = -6)
				. += list(list(0.14, "out", SOUTH, P), list(0.36, "line", 0, P))
			. += list(list(1, "ease", 0, dance_pose(ra = 118, re = 128, la = 100, hip = 2, lean = -5, head = -6, rl = 12, ll = 10)))
		if ("lasso")
			var/list/hips = list(2.5, 0, -2.5, 0)
			for (var/i = 1 to 8)
				var/list/swing = list(list(150, 20), list(166, -26), list(178, -40), list(160, 44))
				var/list/w = swing[(i - 1) % 4 + 1]
				. += list(list(0.5, "line", SOUTH, dance_pose(ra = 38, re = -85, la = w[1], le = w[2], hip = hips[(i - 1) % 4 + 1], rl = 14, rk = -16, ll = 14, lk = -16, hop = i % 2)))
		if ("scythe")
			// Reaping, in time.
			var/list/back = dance_pose(ra = 74, re = -4, la = -36, le = -30, lean = -10, hip = -2, rl = 18, rk = -20, ll = 6, head = -6)
			var/list/cut = dance_pose(ra = -36, re = -30, la = 74, le = -4, lean = 10, hip = 2, rl = 6, ll = 18, lk = -20, head = 6)
			for (var/i = 1 to 2)
				. += list(list(1, "in", SOUTH, back), list(0.4, "out", 0, cut), list(0.6, "line", 0, cut))
		if ("hand jive")
			var/list/slap = dance_pose(ra = 16, re = -24, la = 16, le = -24, rl = 16, rk = -30, ll = 16, lk = -30, nod = 1)
			var/list/clap = dance_pose(ra = 36, re = -112, la = 36, le = -112, rl = 8, ll = 8)
			var/list/cross_a = dance_pose(ra = 44, re = -118, la = 26, le = -108, rl = 8, ll = 8, hip = 1.5)
			var/list/cross_b = limb_pose_mirrored(cross_a)
			var/list/thumb = dance_pose(ra = 38, re = -85, la = 104, le = 74, rl = 8, ll = 8, hip = -2, head = 6)
			for (var/list/P in list(slap, slap, clap, clap, cross_a, cross_b, thumb, limb_pose_mirrored(thumb)))
				. += list(list(0.18, "out", SOUTH, P), list(0.32, "line", 0, P))
		if ("tomb walk")
			// Like a wall painting: side on, one hand flat ahead, one flat behind.
			for (var/way in list(EAST, WEST))
				var/list/A = dance_pose(ra = 92, re = 74, la = -62, le = -70, rl = 26, rk = -4, ll = -18, lk = -8, x = way == EAST ? 3 : -3)
				var/list/B = dance_pose(ra = 82, re = 92, la = -72, le = -52, rl = -10, ll = 20, lk = -34, head = way == EAST ? 5 : -5, x = way == EAST ? -3 : 3)
				. += list(list(0.3, "out", way, A), list(0.7, "line", 0, A), list(0.3, "out", 0, B), list(0.7, "line", 0, B))
		if ("heel tap")
			var/list/A = dance_pose(ra = 30, re = 34, la = 30, le = 34, rl = 34, rk = 4, ll = 6, lk = -14, hop = 1.5, lean = 3)
			var/list/M = dance_pose(ra = 40, re = 20, la = 40, le = 20, rl = 8, rk = -10, ll = 8, lk = -10)
			. += dance_again(dance_sides(list(list(0.25, "out", SOUTH, A), list(0.25, "in", 0, M))), 4)
		if ("snap")
			var/list/A = dance_pose(ra = 88, re = 24, la = 34, le = -100, hip = -2.5, lean = -4, head = -8, rl = 4, ll = 18, lk = -4)
			. += dance_sides(list(list(0.2, "out", SOUTH, A), list(1.8, "ease", 0, dance_pose(ra = 70, re = 30, la = 34, le = -90, hip = 1, head = 2, rl = 8, ll = 8))))
		if ("shimmy")
			for (var/i = 1 to 16)
				var/w = i % 2 ? 1 : -1
				. += list(list(0.25, "ease", SOUTH, dance_pose(ra = 58, re = 12, la = 58, le = 12, lean = w * 5, hip = w * -1.5, head = w * -4, rl = 12, rk = -10 - i, ll = 12, lk = -10 - i, flare = 0.4)))
		if ("hip roll")
			var/list/hips = list(3.5, 1, -3.5, -1)
			for (var/i = 1 to 8)
				var/h = hips[(i - 1) % 4 + 1]
				. += list(list(0.5, "ease", SOUTH, dance_pose(ra = 112 + h * 6, re = 62, la = 112 - h * 6, le = 62, hip = h, lean = -h * 1.6, head = h * 2, rl = 8, rk = i % 2 ? -4 : -14, ll = 8, lk = i % 2 ? -4 : -14, flare = 0.5)))
		if ("chicken")
			var/list/beak = dance_pose(ra = 64, re = 118, la = 64, le = 118, rl = 6, ll = 6)
			var/list/beak_shut = dance_pose(ra = 58, re = 128, la = 58, le = 128, rl = 6, ll = 6, nod = 1)
			var/list/wing_up = dance_pose(ra = 86, re = -128, la = 86, le = -128, rl = 16, rk = -30, ll = 16, lk = -30)
			var/list/wing_down = dance_pose(ra = 34, re = -110, la = 34, le = -110, rl = 20, rk = -38, ll = 20, lk = -38)
			for (var/list/P in list(beak, beak_shut, beak, beak_shut, wing_up, wing_down, wing_up, wing_down))
				. += list(list(0.5, "ease", SOUTH, P))
		if ("hornpipe")
			// Arms folded, hopping, a heel out to each side.
			var/list/A = dance_pose(ra = 42, re = -118, la = 42, le = -118, rl = 40, rk = 6, ll = 4, lk = -6, hop = 3)
			var/list/M = dance_pose(ra = 42, re = -118, la = 42, le = -118, rl = 12, rk = -26, ll = 12, lk = -26)
			. += dance_again(dance_sides(list(list(0.25, "out", SOUTH, A), list(0.25, "in", 0, M))), 2)
			. += dance_sides(list(list(0.5, "out", SOUTH, dance_pose(ra = 150, re = 60, la = 42, le = -90, rl = 14, rk = -60, hop = 4)), list(0.5, "in", 0, M)))
		if ("highland")
			// One arm curved overhead, the free foot crossing the shin.
			var/list/A = dance_pose(ra = 138, re = 56, la = 38, le = -85, ll = 50, lk = -104, hop = 5, flare = 0.4)
			var/list/B = dance_pose(ra = 138, re = 56, la = 38, le = -85, ll = 60, lk = -20, hop = 1, flare = 0.6)
			. += dance_sides(list(list(0.5, "out", SOUTH, A), list(0.5, "in", 0, B), list(0.5, "out", 0, A), list(0.5, "in", 0, dance_pose(ra = 100, re = 40, la = 38, le = -85, rl = 6, ll = 6))))
		if ("flamenco")
			var/list/A = dance_pose(ra = 142, re = 50, la = 24, le = -80, hip = 3, lean = -6, head = 9, rl = 4, ll = 12, flare = 0.6)
			var/list/st = dance_pose(ra = 150, re = 44, la = 34, le = -92, hip = 3, lean = -4, head = 9, rl = 4, ll = 34, lk = -60, flare = 0.9)
			. += dance_sides(list(list(1, "ease", SOUTH, A), list(0.25, "out", 0, st), list(0.25, "in", 0, A, "dust"), list(0.25, "out", 0, st), list(0.25, "in", 0, A, "dust")))
		if ("polka")
			for (var/way in list(EAST, NORTH, WEST, SOUTH))
				. += list(list(0.5, "out", way, dance_pose(ra = 66, re = 20, la = 80, le = 14, rl = 30, rk = -40, ll = -6, hop = 4, flare = 1)))
				. += list(list(0.5, "in", 0, dance_pose(ra = 66, re = 20, la = 80, le = 14, rl = 10, rk = -14, ll = 10, lk = -14, flare = 0.5)))
		if ("leap")
			// A split jump, toes touched in the air.
			. += list(list(1, "ease", SOUTH, dance_pose(ra = 20, la = 20, rl = 46, rk = -78, ll = 46, lk = -78)))
			. += list(list(0.6, "out", 0, dance_pose(ra = 92, la = 92, rl = 92, ll = 92, hop = 20, flare = 1)))
			. += list(list(0.4, "in", 0, dance_pose(ra = 60, la = 60, rl = 46, rk = -78, ll = 46, lk = -78), "dust"))
			. += list(list(0.5, "out", 0, dance_pose(ra = 150, la = 150, rl = 10, ll = 10)), list(1.5, "line", 0, dance_pose(ra = 150, la = 150, rl = 10, ll = 10)))
		if ("march")
			var/way = R.home & (EAST | WEST) ? R.home : 0
			var/list/A = way ? dance_pose(ra = -40, re = 6, la = 46, le = 6, rl = 60, rk = -64) : dance_pose(ra = 8, la = 20, le = 30, rl = 30, rk = -56)
			. += dance_again(list(list(0.5, "ease", way, A), list(0.5, "ease", 0, limb_pose_mirrored(A))), 4)
		if ("swagger")
			var/list/A = dance_pose(ra = 24, re = 30, la = 58, le = 70, hip = 3, lean = 6, head = -8, rl = 6, ll = 20, lk = -26, nod = 1)
			var/list/B = dance_pose(ra = 16, re = 20, la = 40, le = 90, hip = 1, lean = 2, head = -3, rl = 8, ll = 10)
			. += dance_sides(list(list(0.7, "out", SOUTH, A), list(1.3, "ease", 0, B)))
		if ("zombie")
			var/list/A = dance_pose(ra = 84, re = -40, la = 96, le = -64, lean = 9, head = 16, hip = 2, rl = 4, ll = 22, lk = -30)
			var/list/B = dance_pose(ra = 60, re = 70, la = 60, le = 70, lean = -5, head = -14, hip = -2, rl = 16, rk = -30, ll = 16, lk = -30, nod = 1)
			. += dance_sides(list(list(0.4, "out", SOUTH, A), list(0.6, "line", 0, A), list(0.4, "out", 0, B), list(0.6, "line", 0, B)))
		if ("puppet")
			// Elbows hung on strings, forearms swinging loose.
			for (var/i = 1 to 8)
				var/w = i % 2 ? 40 : -40
				. += list(list(0.5, "ease", SOUTH, dance_pose(ra = 88, re = -90 + w, la = 88, le = -90 - w, head = w * 0.35, nod = 1, rl = 6, rk = i % 4 < 2 ? -30 : 0, ll = 6, lk = i % 4 < 2 ? 0 : -30)))
		if ("air guitar")
			var/list/A = dance_pose(ra = 34, re = -96, la = 84, le = 26, rl = 26, rk = -30, ll = 26, lk = -10, lean = -9, head = -10)
			var/list/B = dance_pose(ra = 22, re = -50, la = 88, le = 34, rl = 26, rk = -34, ll = 26, lk = -14, lean = -6, head = 6, nod = 3)
			. += dance_again(list(list(0.5, "out", SOUTH, A), list(0.5, "in", 0, B)), 3)
			. += list(list(0.5, "ease", 0, dance_pose(ra = 168, re = 6, la = 84, le = 26, rl = 26, ll = 26, lean = -10, hop = 5)), list(0.5, "in", 0, B, "dust"))
		if ("air drums")
			var/list/A = dance_pose(ra = 74, re = 74, la = 34, le = -34, rl = 16, rk = -20, ll = 16, lk = -20, head = 4, nod = 2)
			. += dance_again(list(list(0.25, "in", SOUTH, A), list(0.25, "in", 0, limb_pose_mirrored(A))), 6)
			. += list(list(0.5, "out", 0, dance_pose(ra = 150, re = 20, la = 150, le = 20, rl = 16, ll = 16, hop = 3)), list(0.5, "in", 0, dance_pose(ra = 44, re = -20, la = 44, le = -20, rl = 20, rk = -34, ll = 20, lk = -34, nod = 3), "dust"))
		if ("conductor")
			var/list/four = list(list(40, 30), list(24, -60), list(92, 20), list(132, 30))
			for (var/list/b in four)
				. += list(list(1, "ease", SOUTH, dance_pose(ra = b[1], re = b[2], la = b[1] * 0.9, le = b[2], head = (b[1] - 70) * 0.06, hop = b[1] > 120 ? 1 : 0, rl = 6, ll = 6)))
		if ("cheer")
			var/list/down = dance_pose(ra = 60, re = 60, la = 60, le = 60, rl = 18, rk = -34, ll = 18, lk = -34)
			var/list/up = dance_pose(ra = 150, re = 6, la = 150, le = 6, rl = 24, ll = 24, hop = 9, flare = 0.6)
			for (var/i = 1 to 2)
				. += list(list(1, "ease", SOUTH, down), list(0.55, "out", 0, up), list(0.45, "in", 0, down))
		if ("kick step")
			var/list/A = dance_pose(ra = 60, re = -20, la = 60, le = -20, rl = 58, rk = -4, lean = 6, hop = 1.5)
			var/list/M = dance_pose(ra = 30, re = -40, la = 30, le = -40, rl = 8, rk = -14, ll = 8, lk = -14)
			. += dance_sides(list(list(0.5, "out", SOUTH, A), list(0.5, "in", 0, M), list(0.5, "out", 0, A), list(0.5, "in", 0, M)))
		if ("high kick")
			var/list/A = dance_pose(ra = 96, re = 6, la = 96, le = 6, rl = 142, lean = 12, head = -4, flare = 1)
			. += dance_sides(list(list(1, "ease", SOUTH, dance_pose(ra = 60, la = 60, rl = 20, rk = -40, ll = 12, lk = -20)), list(0.4, "out", 0, A), list(0.6, "in", 0, dance_pose(ra = 70, la = 70, rl = 8, ll = 8))))
		if ("stomp")
			var/list/A = dance_pose(ra = 74, re = 40, la = 30, le = -80, rl = 54, rk = -84, lean = 5)
			var/list/D = dance_pose(ra = 30, re = -70, la = 30, le = -70, rl = 24, rk = -30, ll = 24, lk = -30, nod = 2)
			. += dance_sides(list(list(0.6, "out", SOUTH, A), list(0.4, "in", 0, D, "dust"), list(1, "line", 0, D)))
		if ("swim")
			for (var/i = 0 to 7)
				var/a = i * 45
				. += list(list(0.5, "line", EAST, dance_pose(ra = 90 + a, la = 270 + a, lean = 10, rl = 12, rk = -20, ll = i % 2 ? 4 : 16, lk = -14)))
		if ("hitchhike")
			var/list/A = dance_pose(ra = 38, re = -85, la = 74, le = 86, hip = -2, lean = 6, rl = 6, ll = 14)
			var/list/B = dance_pose(ra = 38, re = -85, la = 96, le = 38, hip = 2, lean = -2, head = 8, rl = 12, ll = 6)
			. += dance_sides(list(list(0.5, "out", SOUTH, A), list(0.5, "out", 0, B), list(0.5, "out", 0, A), list(0.5, "out", 0, B)))
		if ("salute snap")
			var/list/att = dance_pose()
			var/list/sal = dance_pose(la = 82, le = 122)
			. += list(list(0.15, "out", SOUTH, sal), list(1.85, "line", 0, sal), list(0.15, "out", 0, att), list(0.85, "line", 0, att), list(0.5, "out", 0, dance_pose(rl = 34, rk = -58)), list(0.5, "in", 0, att, "dust"))
		if ("bow")
			var/way = R.home & (EAST | WEST) ? R.home : EAST
			var/list/A = dance_pose(ra = -30, re = -40, la = 40, le = -120, lean = way == EAST ? 52 : -52, head = way == EAST ? 14 : -14, rl = -14, ll = 14, lk = -10)
			. += list(list(1, "ease", way, dance_pose(ra = 100, re = 10, la = 20, rl = -14, ll = 14)), list(0.8, "ease", 0, A), list(1.2, "line", 0, A), list(1, "ease", 0, dance_pose()))
		if ("money rain")
			var/list/A = dance_pose(ra = 40, re = -100, la = 44, le = -96, hip = 2, head = -6, rl = 10, ll = 14, lk = -12)
			var/list/B = dance_pose(ra = 66, re = 24, la = 44, le = -104, hip = -1, head = -8, lean = -3, rl = 12, ll = 10)
			. += dance_again(list(list(0.25, "ease", SOUTH, A), list(0.25, "out", 0, B, "money")), 8)
		if ("backflip")
			var/list/crouch = dance_pose(ra = -40, la = -40, rl = 54, rk = -88, ll = 54, lk = -88, lean = 12)
			for (var/way in list(EAST, WEST))
				var/w = way == EAST ? -1 : 1
				var/list/set_down = crouch.Copy()
				set_down["lean"] = -w * 12
				var/list/up = dance_pose(ra = 170, la = 170, rl = 6, ll = 6, hop = 12, spin = w * 60)
				var/list/top = dance_pose(ra = 40, re = 40, la = 40, le = 40, rl = 100, rk = -120, ll = 100, lk = -120, hop = 24, spin = w * 190)
				var/list/over = dance_pose(ra = 70, la = 70, rl = 50, rk = -50, ll = 50, lk = -50, hop = 10, spin = w * 320)
				var/list/land = set_down.Copy()
				land["spin"] = w * 360
				. += list(list(0.5, "ease", way, set_down), list(0.3, "out", 0, up), list(0.35, "line", 0, top), list(0.25, "line", 0, over), list(0.2, "in", 0, land, "dust"))
				. += list(list(0.4, "out", 0, dance_pose(ra = 140, la = 140, rl = 8, ll = -8)))
		if ("cartwheel")
			for (var/w in list(1, -1))
				. += list(list(0.4, "ease", SOUTH, dance_pose(ra = 150, la = 150, rl = 20, ll = 20, x = -w * 12)))
				for (var/i = 1 to 4)
					. += list(list(0.3, "line", 0, dance_pose(ra = 160, la = 160, rl = 46, ll = 46, spin = w * i * 90, x = w * (i * 6 - 12), flare = 0.5)))
				. += list(list(0.4, "out", 0, dance_pose(ra = 130, la = 130, rl = 12, ll = 12, x = w * 12)))
		if ("worm")
			// Face down along the ground, a ripple from chest to toes.
			for (var/way in list(EAST, WEST))
				var/w = way == EAST ? 1 : -1
				for (var/i = 1 to 2)
					var/at = w * (i * 7 - 12)
					. += list(list(0.35, "ease", way, dance_pose(ra = 110, re = 20, la = 110, le = 20, rl = -8, rk = -50, ll = -8, lk = -50, spin = w * 100, lean = w * 8, x = at)))
					. += list(list(0.3, "ease", 0, dance_pose(ra = 70, re = 40, la = 70, le = 40, rl = 22, rk = -10, ll = 22, lk = -10, spin = w * 88, lean = w * -4, hop = 2, x = at + w * 3)))
					. += list(list(0.35, "ease", 0, dance_pose(ra = 60, re = 60, la = 60, le = 60, rl = -34, rk = -20, ll = -34, lk = -20, spin = w * 78, lean = w * -24, head = w * -10, x = at + w * 6)))
		if ("windmill")
			var/list/ways = list(SOUTH, EAST, NORTH, WEST)
			for (var/i = 0 to 7)
				. += list(list(0.5, "line", ways[i % 4 + 1], dance_pose(ra = 40, re = -60, la = 40, le = -60, rl = 62, ll = 62, spin = i % 4 == 1 ? 118 : (i % 4 == 3 ? 62 : 104), x = i % 2 ? 2 : -2, hop = i % 2)))
		if ("headspin")
			var/list/ways = list(SOUTH, EAST, NORTH, WEST)
			for (var/i = 0 to 15)
				var/open = i % 8 < 4
				. += list(list(0.25, "line", ways[i % 4 + 1], dance_pose(ra = 96, re = 20, la = 96, le = 20, rl = open ? 60 : 10, rk = open ? 0 : -60, ll = open ? 60 : 10, lk = open ? 0 : -60, spin = 180)))
		if ("handstand")
			. += list(list(0.5, "ease", SOUTH, dance_pose(ra = 160, la = 160, rl = 20, rk = -30, ll = 20, lk = -30)))
			. += list(list(0.5, "ease", 0, dance_pose(ra = 172, la = 172, rl = 30, ll = 30, spin = 180)))
			for (var/i = 1 to 4)
				. += list(list(0.5, "ease", 0, dance_pose(ra = i % 2 ? 176 : 164, la = i % 2 ? 164 : 176, rl = i % 2 ? 50 : 10, ll = i % 2 ? 10 : 50, spin = i % 2 ? 176 : 184)))
			. += list(list(0.5, "ease", 0, dance_pose(ra = 170, la = 170, rl = 60, rk = -90, ll = 60, lk = -90, spin = 360)), list(0.5, "out", 0, dance_pose(ra = 140, la = 140, rl = 10, ll = 10)))
		if ("six step")
			// Down on one hand, legs walking round.
			var/list/ways = list(SOUTH, EAST, NORTH, WEST)
			for (var/i = 0 to 7)
				var/a = i % 2
				. += list(list(0.5, "ease", ways[i % 4 + 1], dance_pose(ra = -50, re = -10, la = 80, le = 20, rl = a ? 84 : 58, rk = a ? -8 : -100, ll = a ? 58 : 84, lk = a ? -100 : -8, lean = (i % 4 == 3 ? 1 : -1) * 22, nod = 0)))
		if ("splits")
			var/list/dip = dance_pose(ra = 40, re = 20, la = 40, le = 20, rl = 24, rk = -44, ll = 24, lk = -44, nod = 1)
			var/list/down = dance_pose(ra = 88, re = 6, la = 88, le = 6, rl = 84, ll = 84, flare = 1)
			var/list/up = dance_pose(ra = 150, re = 10, la = 150, le = 10, rl = 12, ll = 12, hop = 4)
			. += list(list(0.5, "ease", SOUTH, dip), list(0.5, "in", 0, down, "dust"), list(1, "line", 0, down))
			. += list(list(0.5, "out", 0, dance_pose(ra = 150, re = 10, la = 150, le = 10, rl = 84, ll = 84, flare = 1)), list(0.5, "line", 0, down))
			. += list(list(0.6, "out", 0, up), list(0.4, "in", 0, dip))
		if ("spin kick")
			. += list(list(1, "ease", SOUTH, dance_pose(ra = 40, re = -100, la = 40, le = -100, rl = 22, rk = -40, ll = 22, lk = -40)))
			for (var/way in list(WEST, NORTH, EAST))
				. += list(list(0.25, "line", way, dance_pose(ra = 70, la = 70, rl = 70, rk = -50, ll = 4, hop = 7, flare = 1)))
			. += list(list(0.25, "out", SOUTH, dance_pose(ra = 74, la = 60, rl = 108, ll = 4, lk = -20, lean = 16, hop = 7, flare = 1)))
			. += list(list(0.5, "in", 0, dance_pose(ra = 40, re = -100, la = 40, le = -100, rl = 24, rk = -40, ll = 24, lk = -40), "dust"), list(1.5, "ease", 0, dance_pose(ra = 40, re = -100, la = 40, le = -100, rl = 10, ll = 10)))
		if ("star jump")
			for (var/i = 1 to 4)
				. += list(list(0.5, "out", SOUTH, dance_pose(ra = 152, la = 152, rl = 30, ll = 30, hop = 8, flare = 0.8)), list(0.5, "in", 0, dance_pose(rk = -4, lk = -4)))
		if ("superman")
			// A run-up, a flat dive through the air, a roll out.
			. += list(list(0.7, "ease", EAST, dance_pose(ra = -30, la = -30, rl = 50, rk = -80, ll = 50, lk = -80, lean = 14, x = -14)))
			. += list(list(0.5, "out", 0, dance_pose(ra = 172, la = 172, rl = -8, ll = -4, spin = 74, hop = 20, x = -2)))
			. += list(list(1, "line", 0, dance_pose(ra = 176, la = 176, rl = -10, ll = -6, spin = 92, hop = 20, x = 10)))
			. += list(list(0.4, "in", 0, dance_pose(ra = 120, la = 120, rl = 90, rk = -120, ll = 90, lk = -120, spin = 200, x = 14), "dust"))
			. += list(list(0.4, "line", 0, dance_pose(ra = 40, la = 40, rl = 96, rk = -120, ll = 96, lk = -120, spin = 360, x = 18)), list(1, "ease", SOUTH, dance_pose(ra = 142, la = 142, rl = 10, ll = 10, x = 6)))
		if ("seat bop", "saddle bop")
			var/side = R.home & (EAST | WEST)
			var/list/A = dance_pose(ra = 34, re = 40, la = 34, le = 40, rl = side ? 74 : 10, rk = side ? -72 : 0, ll = side ? 74 : 10, lk = side ? -72 : 0, nod = 2, lean = 3, head = -4)
			var/list/B = dance_pose(ra = 26, re = 60, la = 26, le = 60, rl = side ? 74 : 10, rk = side ? -72 : 0, ll = side ? 74 : 10, lk = side ? -72 : 0, lean = -1, head = 2, hop = dance == "saddle bop" ? 1.5 : 0)
			if (!side)
				A["r_short"] = 4
				A["l_short"] = 4
				B["r_short"] = 4
				B["l_short"] = 4
			A["steady"] = 2
			B["steady"] = 2
			. += dance_again(dance_sides(list(list(0.4, "in", 0, A), list(0.6, "out", 0, B))), 2)
		if ("seat wave")
			var/side = R.home & (EAST | WEST)
			var/list/A = dance_pose(ra = 152, re = 12, la = 152, le = 12, rl = side ? 74 : 10, rk = side ? -72 : 0, ll = side ? 74 : 10, lk = side ? -72 : 0, lean = 6, head = 4)
			if (!side)
				A["r_short"] = 4
				A["l_short"] = 4
			A["steady"] = 2
			. += dance_again(list(list(1, "ease", 0, A), list(1, "ease", 0, limb_pose_mirrored(A))), 2)
		if ("row")
			var/side = R.home & (EAST | WEST)
			var/f = R.home == WEST ? -1 : 1
			var/list/reach = side ? dance_pose(ra = 84, re = 4, la = 84, le = 4, lean = f * 16) : dance_pose(ra = 40, re = -60, la = 40, le = -60, nod = 2, squash = 0.06)
			var/list/pull = side ? dance_pose(ra = 10, re = 92, la = 10, le = 92, lean = f * -12) : dance_pose(ra = 64, re = -96, la = 64, le = -96, nod = -1)
			. += dance_again(list(list(1.2, "ease", 0, reach), list(0.8, "out", 0, pull)), 2)
		if ("carry bop")
			// Whatever is in the hands stays level at the chest.
			var/list/A = dance_pose(ra = 30, re = -64, la = 30, le = -64, rl = 18, rk = -34, ll = 18, lk = -34, hip = 2)
			var/list/B = dance_pose(ra = 28, re = -60, la = 28, le = -60, rl = 8, ll = 8, hip = 1)
			. += dance_again(dance_sides(list(list(0.4, "in", SOUTH, A), list(0.6, "out", 0, B))), 2)
		if ("tango", "swing", "high five")
			return dance_couple(dance, R)
		else
			if (dance in dance_rave_names())
				return dance_rave_steps(dance, R)
			if (dance in dance_hit_names())
				return dance_hit_steps(dance, R)
			return (dance in dance_easy_names()) ? dance_easy_steps(dance, R) : dance_scene_steps(dance, R)

/// Returns two beats of walking on, dancing, one tile the way given.
/proc/dance_strut(way, cue = "stride")
	var/side = way & (EAST | WEST)
	var/list/A = side ? dance_pose(ra = -34, re = 40, la = 44, le = 60, rl = 32, rk = -6, ll = -24, lk = -16, hop = 1) : dance_pose(ra = 20, re = 30, la = 48, le = 44, rl = 8, rk = -34, ll = 4, hip = 2.5, lean = 4, head = -5)
	var/list/M = side ? dance_pose(ra = 4, re = 50, la = 4, le = 50, rl = 8, rk = -14, ll = 8, lk = -14) : dance_pose(ra = 24, re = 30, la = 24, le = 30, rl = 8, rk = -14, ll = 8, lk = -14)
	. = list(list(0.6, "out", way, A, cue), list(0.4, "ease", 0, M), list(0.6, "out", 0, limb_pose_mirrored(A)), list(0.4, "ease", 0, M))

/// Returns one round of a couple's dance; alone, a dancer does their half of it.
/proc/dance_couple(dance, obj/effect/dance_rig/R)
	. = list()
	// The one on the left faces east; both are brought in to where their hands meet.
	var/list/off = R.partner_off()
	var/right = R.partner ? (off[1] < 0 || (!off[1] && !R.leads)) : FALSE
	var/way = right ? WEST : EAST
	var/f = right ? -1 : 1
	var/dx = 0
	var/dy = 0
	if (R.partner)
		dx = off[1] * 16 - f * 8
		dy = off[2] * 16
	switch (dance)
		if ("tango")
			var/list/hold = dance_pose(ra = 88, re = 4, la = 70, le = 20, x = dx, y = dy)
			for (var/i = 1 to 3)
				var/list/walk = hold.Copy()
				walk["r_leg"] = R.leads ? 34 : -26
				walk["r_knee"] = R.leads ? -6 : -14
				walk["l_leg"] = R.leads ? -24 : 26
				walk["l_knee"] = -14
				walk["x"] = dx + (R.leads ? f : -f) * i * 5
				if (i == 2)
					walk = limb_pose_mirrored(walk)
					walk["x"] = dx + (R.leads ? f : -f) * i * 5
				. += list(list(0.4, "out", way, walk), list(0.6, "line", 0, walk))
			// The dip: the leader bends over, the other lies back across their arm.
			var/end = dx + (R.leads ? f : -f) * 15
			var/list/dip = R.leads ? dance_pose(ra = 74, re = -10, la = 60, re = 6, lean = f * 24, rl = 44, rk = -30, ll = -30, lk = -10, x = end, y = dy) : dance_pose(ra = 60, re = 30, la = 170, le = 10, rl = 70, rk = -60, ll = 14, lk = -30, spin = f * -48, head = f * -16, flare = 0.6, x = end - f * 3, y = dy)
			. += list(list(0.6, "out", 0, dip), list(2.4, "line", 0, dip))
			. += list(list(2, "ease", 0, hold))
		if ("swing")
			var/list/near = dance_pose(ra = 70, re = 10, la = 70, le = 10, rl = 20, rk = -34, ll = 6, x = dx, y = dy, hop = 1)
			var/list/far = dance_pose(ra = 88, la = -50, le = -10, rl = -16, ll = 24, lk = -4, lean = -f * 8, x = dx - f * 9, y = dy)
			. += list(list(0.5, "ease", way, near), list(0.5, "ease", 0, far), list(0.5, "ease", 0, near), list(0.5, "ease", 0, far))
			if (R.leads)
				// The lift: the leader throws the other up and catches them.
				. += list(list(0.5, "in", 0, dance_pose(ra = 40, la = 40, rl = 40, rk = -70, ll = 40, lk = -70, x = dx, y = dy)), list(0.5, "out", 0, dance_pose(ra = 150, la = 150, rl = 8, ll = -8, x = dx, y = dy)))
				. += list(list(1, "line", 0, dance_pose(ra = 150, la = 150, rl = 8, ll = -8, x = dx, y = dy)), list(0.5, "in", 0, near), list(1.5, "ease", 0, far))
			else
				var/list/tuck = dance_pose(ra = 60, re = 40, la = 60, le = 40, rl = 96, rk = -110, ll = 96, lk = -110, hop = 26, spin = f * -180, x = dx + f * 2, y = dy)
				var/list/land = near.Copy()
				land["spin"] = f * -360
				. += list(list(0.5, "in", 0, dance_pose(ra = 60, la = 60, rl = 44, rk = -76, ll = 44, lk = -76, x = dx, y = dy)), list(0.75, "out", 0, tuck), list(0.75, "in", 0, land, "dust"), list(0.5, "ease", 0, near), list(1.5, "ease", 0, far))
		if ("high five")
			var/list/wind = dance_pose(ra = -20, re = 20, la = -30, le = 20, rl = 14, rk = -20, ll = -10, x = dx - f * 4, y = dy)
			var/list/hit = dance_pose(ra = 128, re = 6, la = -30, le = 20, rl = 10, ll = -16, lk = -10, hop = 5, x = dx + f * 1, y = dy)
			. += list(list(0.5, "ease", way, wind), list(0.3, "out", 0, hit), list(0.7, "ease", 0, wind), list(0.5, "ease", 0, wind))
			. += list(list(0.5, "ease", way, dance_pose(ra = 38, re = -85, la = 38, le = -85, rl = 8, ll = 8, hip = f * 2, x = dx, y = dy)), list(0.5, "ease", 0, dance_pose(ra = 38, re = -85, la = 38, le = -85, rl = 8, rk = -10, ll = 8, lk = -10, hip = f * -3, x = dx + f * 2, y = dy)), list(1, "ease", 0, wind))

// Small touches a step can set off, all from pictures the game already has.
/// Plays a dance step's extra: "swing" and an eighth in a hammock, "tick", "dust", "money", "stride" to walk on, "stride back" to where the dance began, "stride on" in a line of people, "stride slow" in twice the time, or "stride away" backwards; "push on" with a load and "bump" it, or "hoist" onto the hands of a crowd, "surf" over them and "surf off".
/obj/effect/dance_rig/proc/dance_cue(cue)
	if (copytext(cue, 1, 6) == "swing")
		swing_hammock(text2num(copytext(cue, 7)))
		return
	switch (cue)
		if ("stride")
			if (stride(2 * beat))
				strut_out++
		if ("stride back")
			// Whoever could not get out as far has as much less to go back.
			if (strut_out > 0)
				strut_out--
				stride(2 * beat)
		if ("stride on")
			stride_in_line(2 * beat)
		if ("stride slow")
			stride_in_line(4 * beat)
		if ("stride away")
			stride(4 * beat, TRUE)
		if ("push on")
			push_on(2 * beat)
		if ("bump")
			bump_load()
		if ("hoist")
			surf_up(2 * beat)
		if ("surf")
			surf_on(2 * beat)
		if ("surf off")
			stride(2 * beat)
		if ("tick")
			for (var/obj/effect/dance_rig/R in rigs())
				R.dance_puff("<span style='font-size:9px;color:#7dff7a;-dm-text-outline:1px #103010'><b>&#10003;</b></span>", 8, 22, 0, 6, 8)
		if ("dust")
			for (var/obj/effect/dance_rig/R in rigs())
				for (var/i = -1 to 1 step 2)
					R.dance_speck("#b8a888", i * 5, -15, i * rand(5, 9), 2, 4)
		if ("money")
			for (var/obj/effect/dance_rig/R in rigs())
				for (var/i = 1 to 2)
					var/obj/effect/limb_piece/P = R.dance_speck(null, -10, 6, -rand(6, 20), rand(6, 14), 9)
					P.icon = 'icons/obj/items.dmi'
					P.icon_state = pick("dollar", "20dollar", "100dollar")

/// Throws one small speck from a spot on the dancer and lets it fall away.
/obj/effect/dance_rig/proc/dance_speck(paint, from_x, from_y, by_x, by_y, time)
	var/obj/effect/limb_piece/P = new(null)
	P.vis_flags = VIS_INHERIT_PLANE
	P.mouse_opacity = 0
	P.layer = base_layer + 0.01
	if (paint)
		P.icon = 'icons/effects/dance_masks.dmi'
		P.icon_state = "solid"
		P.color = paint
		P.transform = matrix() * 0.06
	else
		P.transform = matrix() * 0.5
	P.pixel_w = from_x
	P.pixel_z = from_y
	vis_contents += P
	animate(P, pixel_w = from_x + by_x, pixel_z = from_y + by_y, time = time * 0.4, easing = QUAD_EASING | EASE_OUT)
	animate(pixel_w = from_x + by_x * 1.6, pixel_z = -16, alpha = paint ? 0 : 255, time = time * 0.6, easing = QUAD_EASING | EASE_IN)
	if (!paint)
		animate(alpha = 0, time = 2)
	dance_drop(P, time + 3)
	return P

/// Shows a short piece of text rising beside the dancer.
/obj/effect/dance_rig/proc/dance_puff(text, at_x, at_y, by_x, by_y, time)
	var/obj/effect/limb_piece/P = new(null)
	P.vis_flags = VIS_INHERIT_PLANE
	P.mouse_opacity = 0
	P.layer = base_layer + 0.01
	P.maptext = text
	P.maptext_width = 32
	P.maptext_height = 24
	P.pixel_w = at_x
	P.pixel_z = at_y - 16
	vis_contents += P
	animate(P, pixel_z = P.pixel_z + by_y, time = time * 0.5, easing = BACK_EASING | EASE_OUT)
	animate(alpha = 0, time = time * 0.5)
	dance_drop(P, time + 1)

/// Walks the dancer one tile the way they face, or backwards still facing it, sliding there over time. Returns TRUE when nothing was in the way.
/obj/effect/dance_rig/proc/stride(time, backwards = FALSE)
	var/turf/from = dancer.loc
	striding = TRUE
	// The slide below draws this step, as one walked at that pace (agent_movement.dm); without
	// this Move() draws another one first, and the dancer jumps back a tile at every step.
	dancer.human_tile_walking_step = TRUE
	dancer.human_tile_walk_time = time
	step(dancer, backwards ? turn(facing, 180) : facing)
	dancer.human_tile_walking_step = FALSE
	if (backwards)
		dancer.set_dir(facing)
	home_dir = dancer.dir
	mark_spot()
	if (dancer.loc == from)
		striding = FALSE
		return FALSE
	// The slide reports itself as a step too, which must not start a walk.
	if (dancer.client)
		dancer.human_subtile_smooth_pulse((dancer.x - from.x) * 32, (dancer.y - from.y) * 32, time)
	else
		dancer.human_tile_step_slide((dancer.x - from.x) * 32, (dancer.y - from.y) * 32, time)
	striding = FALSE
	return TRUE

/// Walks one tile on once whoever is ahead has gone; a line of people sets off front first.
/obj/effect/dance_rig/proc/stride_in_line(time)
	set waitfor = FALSE
	var/me = run
	for (var/end = world.time + time * 0.5, world.time < end, sleep(world.tick_lag))
		if (run != me || !dancer)
			return
		if (!storey_locate(/mob/living, get_step(dancer, facing), dancer))
			stride(time)
			return

/// Deletes a finished speck.
/proc/dance_drop(obj/effect/limb_piece/P, delay)
	set waitfor = FALSE
	sleep(delay)
	qdel(P)
