// Dances people know from songs (dancing.dm). Each move is written twice, side on
// for someone facing east and from the front for someone facing south, as in
// dance_rave.dm: list(beats, how it eases, side on, front, cue, quarters to turn to
// the left). Right is the dancer's own right whichever way they face.

/// Returns the names of the dances in this file. All of them need both hands.
/proc/dance_hit_names()
	return list("dougie", "soulja boy")

/// Returns one round of one of the dances in this file, for the way the dancer faces.
/proc/dance_hit_steps(dance, obj/effect/dance_rig/R)
	// They are the same for everybody who faces the same way, so they are worked out once.
	var/static/list/kept = null
	LAZYINITLIST(kept)
	var/key = "[dance] [R.home]"
	if (!kept[key])
		var/list/steps = list()
		var/was = 0
		for (var/list/move in dance_hit_moves(dance))
			var/way = move.len > 5 ? turn(R.home, move[6] * 90) : R.home
			var/list/P = limb_faced(move[3], move[4], null, way, FALSE)
			// To the right is down the screen for someone facing east, and up it facing west; ahead is up it facing north.
			if (way == WEST || way == NORTH)
				P["y"] = -P["y"]
			steps += list(list(move[1], move[2], way == was ? 0 : way, P, move.len > 4 ? move[5] : null))
			was = way
		kept[key] = steps
	return kept[key]

/// Returns these moves, then the same again with left and right swapped.
/proc/dance_hit_sides(list/moves)
	. = moves.Copy()
	for (var/list/move in moves)
		var/list/other = move.Copy()
		other[3] = limb_climb_other_side(move[3])
		other[3]["y"] = -other[3]["y"]
		other[4] = limb_pose_mirrored(move[4])
		. += list(other)

/// Returns the moves of one round of a dance, as written at the top of this file.
/proc/dance_hit_moves(dance)
	. = list()
	switch (dance)
		if ("dougie")
			// Right, left, right and right again, the fist on that side rolled up beside the head; then that hand
			// slicks the hair back while the shoulders rock. The next eight beats start to the left.
			var/list/out = dance_pose(ra = 34, re = 104, la = -14, le = 46, rl = 20, rk = -34, ll = -8, lk = -20, lean = -9, head = 6, y = -2)
			var/list/out_f = dance_pose(ra = 34, re = 136, la = 16, le = 20, rl = 24, rk = -14, ll = 8, lk = -20, hip = -2.5, lean = -8, head = 3, nod = 1, x = -3)
			var/list/tap = dance_pose(ra = 60, re = 24, la = 6, le = 40, rl = 8, rk = -24, ll = 2, lk = -26, lean = 3, head = 2, y = -2)
			var/list/tap_f = dance_pose(ra = 44, re = 30, la = 18, le = 26, rl = 6, rk = -16, ll = 2, lk = -20, hip = -0.5, lean = 1, x = -3)
			var/list/first = list(list(0.45, "out", out, out_f), list(0.55, "ease", tap, tap_f))
			. += dance_hit_sides(first)
			for (var/i = 0 to 1)
				var/list/two = out.Copy()
				var/list/two_f = out_f.Copy()
				var/list/in_two = tap.Copy()
				var/list/in_two_f = tap_f.Copy()
				two["y"] -= i * 2
				in_two["y"] -= i * 2
				two_f["x"] -= i * 3
				in_two_f["x"] -= i * 3
				. += list(list(0.45, "out", two, two_f), list(0.55, "ease", in_two, in_two_f))
			var/list/brow = dance_pose(ra = 134, re = 22, la = -8, le = 40, rl = 14, rk = -30, ll = 0, lk = -24, lean = 5, head = 6, y = -4)
			var/list/brow_f = dance_pose(ra = 140, re = 104, la = 26, le = -50, rl = 12, rk = -24, ll = 10, lk = -14, hip = 1.5, lean = 4, head = -8, nod = 1, x = -6)
			var/list/crown = dance_pose(ra = 160, re = 40, la = 8, le = 34, rl = 18, rk = -30, ll = -6, lk = -20, lean = -6, head = -6, y = -3)
			var/list/crown_f = dance_pose(ra = 160, re = 64, la = 26, le = -56, rl = 10, rk = -14, ll = 14, lk = -24, hip = -2, lean = -6, head = 4, x = -4)
			var/list/nape = dance_pose(ra = 170, re = 74, la = -10, le = 38, rl = 20, rk = -36, ll = -8, lk = -24, lean = -11, head = -4, y = -2)
			var/list/nape_f = dance_pose(ra = 122, re = 118, la = 24, le = -50, rl = 16, rk = -30, ll = 10, lk = -18, hip = 2, lean = 6, head = 7, nod = 0.5, x = -2)
			brow_f["r_ashort"] = -2
			crown_f["r_ashort"] = -4.5 // over the top of the head
			nape_f["r_ashort"] = -1
			var/list/flick = dance_pose(ra = 74, re = 10, la = -20, le = 36, rl = 16, rk = -26, ll = -8, lk = -18, lean = -4, head = 4)
			var/list/flick_f = dance_pose(ra = 92, re = 14, la = 20, le = 10, rl = 18, rk = -14, ll = 10, lk = -18, hip = -2.5, lean = -7, head = -4)
			var/list/slick = list(
				list(0.6, "ease", brow, brow_f), list(0.8, "ease", crown, crown_f), list(0.6, "ease", nape, nape_f),
				list(0.5, "out", flick, flick_f), list(0.5, "line", flick, flick_f),
				list(1, "ease", dance_pose(ra = 16, re = 44, la = 10, le = 40, rl = 14, rk = -32, ll = 6, lk = -28, lean = 5, head = 3), dance_pose(ra = 24, re = 20, la = 24, le = 20, rl = 14, rk = -26, ll = 14, lk = -26, nod = 1)))
			. = dance_hit_sides(. + slick)
		if ("soulja boy")
			// Eight beats to a line of the song. Jump and cross the feet, jump them apart, slap the heel behind, rock and lean back with a snap.
			var/list/up = dance_pose(ra = 40, re = 80, la = 34, le = 84, rl = 14, rk = -30, ll = -2, lk = -26, hop = 4)
			var/list/up_f = dance_pose(ra = 24, re = 112, la = 24, le = 112, rl = 8, rk = -16, ll = 8, lk = -16, hop = 4)
			var/list/cross = dance_pose(ra = 34, re = 74, la = 28, le = 80, rl = 26, rk = -30, ll = -18, lk = -18, lean = 3, head = 4)
			var/list/cross_f = dance_pose(ra = 28, re = 102, la = 28, le = 102, rl = -24, rk = 2, ll = -22, lk = 2, nod = 1)
			var/list/apart = dance_pose(ra = 30, re = 70, la = 22, le = 76, rl = 18, rk = -38, ll = 0, lk = -32, lean = 4, head = 3)
			var/list/apart_f = dance_pose(ra = 32, re = 94, la = 32, le = 94, rl = 20, rk = -24, ll = 20, lk = -24, nod = 1)
			var/list/slap = dance_pose(ra = -26, re = -4, la = 50, le = 40, rl = 6, rk = -14, ll = -6, lk = -112, lean = 3, head = 4)
			var/list/slap_f = dance_pose(ra = -18, re = -10, la = 70, le = 24, rl = 4, rk = -8, ll = 44, lk = -126, hip = -1.5, lean = -5, head = 5)
			slap_f["l_lift"] = 0.1 // keeps this knee out to the side (limb_knees_ahead)
			var/list/rock = dance_pose(ra = 46, re = 30, la = -30, le = 20, rl = 24, rk = -40, ll = -6, lk = -24, lean = -10, head = 5, y = -2)
			var/list/rock_f = dance_pose(ra = 56, re = 14, la = 48, le = 30, rl = 10, rk = -28, ll = 24, lk = -6, hip = -3, lean = -9, head = 5, nod = 1, x = -2)
			var/list/back = dance_pose(ra = 84, re = 6, la = -44, le = -6, rl = 4, rk = -20, ll = 44, lk = -50, lean = -20, head = 4)
			var/list/back_f = dance_pose(ra = 88, re = 8, la = 88, le = 8, rl = 6, rk = -14, ll = 40, lk = -58, hip = -2.5, lean = -12, head = 2)
			var/list/snap = dance_pose(ra = 40, re = 34, la = -20, le = 30, rl = 12, rk = -34, ll = 14, lk = -20, lean = -12, head = 6)
			var/list/snap_f = dance_pose(ra = 60, re = -10, la = 60, le = -10, rl = 10, rk = -24, ll = 22, lk = -8, hip = -2.5, lean = -7, head = 4, nod = 1)
			var/list/rocked = limb_climb_other_side(rock)
			rocked["lean"] = 4
			rocked["y"] = 2
			. += list(
				list(0.5, "out", up, up_f), list(0.5, "in", cross, cross_f), list(0.5, "out", up, up_f), list(0.5, "in", apart, apart_f),
				list(0.5, "out", slap, slap_f), list(0.5, "line", slap, slap_f), list(1, "ease", apart, apart_f),
				list(1, "ease", rock, rock_f), list(1, "ease", rocked, limb_pose_mirrored(rock_f)),
				list(0.5, "out", back, back_f), list(0.6, "line", back, back_f), list(0.3, "in", snap, snap_f), list(0.6, "line", snap, snap_f))
			// The right foot touches across, touches out, and the knee comes up to the hand.
			var/list/over = dance_pose(ra = 34, re = 50, la = 28, le = 54, rl = 30, rk = -10, ll = 4, lk = -24, lean = -3, head = 5)
			var/list/over_f = dance_pose(ra = 34, re = 56, la = 34, le = 56, rl = -30, rk = -2, ll = 8, lk = -20, hip = 1, lean = 5, head = 3, nod = 1)
			var/list/wide = dance_pose(ra = 24, re = 54, la = 40, le = 46, rl = -20, rk = -12, ll = 14, lk = -30, lean = 5, head = 4)
			var/list/wide_f = dance_pose(ra = 40, re = 46, la = 30, le = 60, rl = 34, rk = 2, ll = 8, lk = -20, hip = 1.5, lean = 4, head = -3, nod = 1)
			var/list/knee = dance_pose(ra = 38, re = 8, la = 50, le = 44, rl = 84, rk = -88, ll = 2, lk = -10, lean = 3, head = 6)
			var/list/knee_f = dance_pose(ra = 4, re = -8, la = 56, le = 40, rl = 46, rk = -62, ll = 4, lk = -10, hip = 1.5, lean = -4, head = -5)
			. += list(
				list(0.5, "out", over, over_f), list(0.5, "ease", over, over_f), list(0.5, "out", wide, wide_f), list(0.5, "ease", wide, wide_f),
				list(0.5, "out", knee, knee_f), list(0.5, "line", knee, knee_f), list(1, "ease", apart, apart_f))
			// Turned to the left with the palms together, then off the ground like Superman, and down into the knees before turning back.
			var/list/palms = dance_pose(ra = 66, re = 34, la = 60, le = 40, rl = 10, rk = -28, ll = 6, lk = -26, lean = 4, head = 2)
			var/list/palms_f = dance_pose(ra = 34, re = -114, la = 34, le = -114, rl = 10, rk = -20, ll = 10, lk = -20)
			var/list/fly = dance_pose(ra = 134, re = 2, la = 126, le = 4, rl = -66, rk = -6, ll = 8, lk = -16, lean = 46, head = -26, x = 1)
			fly["r_ashort"] = -3.5 // at full stretch, past the face
			fly["l_ashort"] = -3.5
			var/list/fly_f = dance_pose(ra = 112, re = 8, la = 112, le = 8, rl = 8, ll = 2, lk = -6, lean = 5, nod = 1)
			fly_f["r_short"] = 6 // the leg goes away from the viewer
			var/list/duck = dance_pose(ra = 34, re = 50, la = 26, le = 56, rl = 46, rk = -78, ll = 30, lk = -70, lean = 14, head = -4)
			var/list/duck_f = dance_pose(ra = 40, re = -40, la = 40, le = -40, rl = 38, rk = -66, ll = 38, lk = -66, nod = 2)
			. += list(
				list(0.6, "ease", palms, palms_f, null, 1), list(0.4, "line", palms, palms_f, null, 1),
				list(0.4, "out", fly, fly_f, null, 1), list(1.4, "line", fly, fly_f, null, 1),
				list(0.5, "in", duck, duck_f, null, 1), list(0.7, "ease", apart, apart_f))
			// Three hops to the left with the fists out to the right, cranking, and three back; and all of that again.
			var/list/hops = list()
			for (var/i = 1 to 4)
				var/crank = i % 2 ? 26 : -4
				var/list/air = dance_pose(ra = 60, re = 40 - crank, la = 54, le = 20 + crank, rl = 16, rk = -36, ll = 2, lk = -32, lean = 2, head = 2, hop = i == 4 ? 0 : 4, y = min(i, 3) * 4 - (i == 4 ? 0 : 2))
				var/list/air_f = dance_pose(ra = 66, re = 30 - crank, la = -30, le = -34 - crank, rl = 14, rk = -28, ll = 14, lk = -28, lean = -4, head = 4, hop = i == 4 ? 0 : 4, x = min(i, 3) * 4 - (i == 4 ? 0 : 2))
				var/list/down = dance_pose(ra = 60, re = 14 + crank, la = 54, le = 46 - crank, rl = 28, rk = -52, ll = 12, lk = -46, lean = 6, head = 4, y = min(i, 3) * 4)
				var/list/down_f = dance_pose(ra = 66, re = 4 + crank, la = -30, le = -60 + crank, rl = 24, rk = -40, ll = 24, lk = -40, lean = -7, head = 6, nod = 1, x = min(i, 3) * 4)
				hops += list(list(0.5, "out", air, air_f), list(0.5, "in", down, down_f))
			var/list/home = list()
			for (var/list/move in hops)
				// Back again from where the first three ended.
				var/list/other = move.Copy()
				other[3] = limb_climb_other_side(move[3])
				other[3]["y"] = 12 - other[3]["y"]
				other[4] = limb_pose_mirrored(move[4])
				other[4]["x"] += 12
				home += list(other)
			. += dance_again(hops + home, 2)
