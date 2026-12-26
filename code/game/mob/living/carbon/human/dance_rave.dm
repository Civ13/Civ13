// Dances for a concert or a club (dancing.dm): the crowd, the people at the decks
// and the desk, and the crew behind the stage. Each move is written twice, side on
// for someone facing east and from the front for someone facing south, as the acts
// are (limb_acts.dm): list(beats, how it eases, side on, front, cue, way to face
// when it is not the dancer's own).
//
// Some of them run through a crowd. Whoever joins in near others takes their place
// in it by where they stand (dance_later()), and start_dance_crowd() does the same
// for a whole crowd at once.

/// How much higher than anybody else on their tile somebody on raised hands is drawn, within the layers of creature_depth.dm.
#define SURF_LAYER 0.04
/// How far off the ground raised hands carry somebody, in pixels: clear of the faces under them.
#define SURF_HEIGHT 32

/obj/effect/dance_rig
	/// How somebody who crowd surfs goes on in this round, "up", "on" or "off", and list(x, y) of the tile it began on.
	var/tmp/carried = null
	var/tmp/list/carried_at = null
	/// What raised hands do in this round: list(what, beats before it, tiles to the east, tiles to the north to whoever is carried).
	var/tmp/list/reach = null

/// Returns the names of the dances in this file.
/proc/dance_rave_names()
	return list("bass wave", "low drop", "call and response", "clap pass", "crowd hands", "crowd surf",
		"arm call", "glow stick sway", "drink bounce", "rail bounce", "dj decks", "engineer nod", "case push")

/// Returns those of them that need both hands.
/proc/dance_rave_free_hands()
	return list("clap pass", "crowd hands", "crowd surf", "rail bounce", "dj decks", "case push")

/// Returns how many beats later than somebody at from this dance reaches somebody standing there, who faces way.
/proc/dance_later(dance, atom/from, atom/there, way)
	var/back = way == NORTH ? from.y - there.y : (way == SOUTH ? there.y - from.y : (way == EAST ? from.x - there.x : there.x - from.x))
	switch (dance)
		if ("bass wave")
			// From the front row to the back, a quarter of a beat a row.
			return back * 0.25
		if ("clap pass")
			// Along the line, half a beat a head.
			return ((way & (EAST | WEST)) ? there.y - from.y : there.x - from.x) * 0.5
		if ("call and response")
			// Those who face each other answer each other.
			return limb_facing(from.dir) == turn(way, 180) ? 4 : 0
	return 0

/// Starts a dance for a whole crowd, on one clock. What runs through a crowd sets out from the tile or person at from, whichever side of it people stand.
/proc/start_dance_crowd(list/people, dance, beat = 4, start_at = 0, atom/from = null)
	start_at = start_at || world.time + 2
	for (var/mob/living/human/H in people)
		H.start_dance(dance, beat, start_at + (from ? abs(dance_later(dance, from, H, limb_facing(H.dir))) * beat : 0))

/// Returns when a dancer joining in starts the round that is going on, or 0 when nobody near does the same dance at the same beat.
/obj/effect/dance_rig/proc/join_clock()
	for (var/mob/living/human/H in range(6, dancer))
		var/obj/effect/dance_rig/other = H.dance_rig
		if (!other || other == src || other.mode != LIMBS_DANCE || other.beat != beat || !other.round_beats || other.partner)
			continue
		if (dance == "crowd surf" && other.dance == "crowd hands")
			return other.round_start + other.round_beats * beat // up with their next push
		if (other.dance == dance)
			. = other.round_start + dance_later(dance, H, dancer, limb_facing(dancer.dir)) * beat
			while (. + other.round_beats * beat <= world.time)
				. += other.round_beats * beat
			return
	return 0

/// Returns one round of one of the dances in this file, for the way the dancer faces.
/proc/dance_rave_steps(dance, obj/effect/dance_rig/R)
	var/cup = dance == "drink bounce" ? (R.cup_side() || "r") : null
	var/part = null
	if (dance == "crowd surf")
		part = R.carried_how()
		if (!part)
			return null // on their own feet again
	else if (dance == "crowd hands")
		part = R.hands_reach()
	// They are the same for everybody who faces the same way, so they are worked out once.
	var/static/list/kept = null
	LAZYINITLIST(kept)
	var/key = "[dance] [R.home] [cup][part]"
	if (!kept[key])
		var/list/steps = list()
		var/was = 0
		for (var/list/move in dance_rave_moves(dance, part))
			var/way = move.len > 5 ? move[6] : R.home
			// Side on, the near arm is always the first one written, so that both ways look alike.
			var/list/P = limb_faced(move[3], move[4], null, way, cup ? cup == "l" : way == WEST)
			if (way == WEST)
				P["x"] = -P["x"]
				P["hip"] = -P["hip"]
			else if (way == NORTH)
				P["x"] = -P["x"]
				P["y"] = -P["y"]
			if (cup)
				limb_keep_level(P, cup, R.home & (EAST | WEST))
			else if (!part && (way & (EAST | WEST)))
				dance_face_clear(P, way == EAST ? "r" : "l")
			if (dance == "glow stick sway")
				dance_sticks_up(P, R.home)
			steps += list(list(move[1], move[2], way == was ? 0 : way, P, move.len > 4 ? move[5] : null))
			was = way
		kept[key] = steps
	return kept[key]

/// Side on, keeps a raised near arm behind the face, which it would hide.
/proc/dance_face_clear(list/P, near)
	if (P["[near]_arm"] > 120)
		P["[near]_arm"] = min(200, 120 + (P["[near]_arm"] - 120) * 1.45)
		P["[near]_elbow"] *= 0.3

/// Points what both hands hold along the forearms.
/proc/dance_sticks_up(list/P, way)
	for (var/s in list("r", "l"))
		var/fore = P["[s]_arm"] + P["[s]_elbow"]
		P["[s]_aim"] = 1
		P["[s]_angle"] = (way & (EAST | WEST)) ? fore - 90 : (way == NORTH ? 180 - fore : fore)

/// Returns the moves of one round of a dance, as written at the top of this file.
/proc/dance_rave_moves(dance, part)
	. = list()
	switch (dance)
		if ("bass wave")
			// The boom throws the chest back, the crowd rocks forward again, and up it goes.
			var/list/hit = dance_pose(ra = 58, re = 26, la = 48, le = 32, rl = 22, rk = -36, ll = -4, lk = -22, lean = -17, head = -9, x = -2.5)
			var/list/hit_f = dance_pose(ra = 74, re = 26, la = 74, le = 26, rl = 12, rk = -18, ll = 12, lk = -18, nod = -1.5, y = 3)
			var/list/ride = dance_pose(ra = 50, re = 34, la = 40, le = 40, rl = 18, rk = -30, ll = -2, lk = -18, lean = -13, head = -10, x = -2)
			var/list/ride_f = dance_pose(ra = 66, re = 32, la = 66, le = 32, rl = 10, rk = -16, ll = 10, lk = -16, nod = -1, y = 2.5)
			var/list/ahead = dance_pose(ra = -20, re = 44, la = -28, le = 48, rl = 32, rk = -46, ll = 10, lk = -34, lean = 17, head = 14, x = 2.5)
			var/list/ahead_f = dance_pose(ra = 26, re = -34, la = 26, le = -34, rl = 28, rk = -52, ll = 28, lk = -52, nod = 3.5, y = -3)
			var/list/up = dance_pose(ra = 158, re = 10, la = 146, le = 16, rl = 4, rk = -12, ll = -4, lk = -10, lean = -3, head = -6, hop = 5)
			var/list/up_f = dance_pose(ra = 156, re = 14, la = 156, le = 14, rl = 6, rk = -8, ll = 6, lk = -8, hop = 5)
			var/list/land = dance_pose(ra = 96, re = 60, la = 86, le = 66, rl = 26, rk = -48, ll = 8, lk = -40, lean = 5, head = 4)
			var/list/land_f = dance_pose(ra = 92, re = 66, la = 92, le = 66, rl = 22, rk = -40, ll = 22, lk = -40, nod = 1.5)
			return list(
				list(0.25, "out", hit, hit_f), list(0.65, "ease", ride, ride_f),
				list(0.9, "ease", ahead, ahead_f), list(0.2, "line", ahead, ahead_f),
				list(0.5, "out", up, up_f), list(0.5, "in", land, land_f),
				list(0.5, "out", up, up_f), list(0.5, "in", land, land_f))
		if ("low drop")
			// Down a little further on every beat, still in the dark, and up like a spring.
			for (var/i = 1 to 4)
				var/list/down = dance_pose(ra = 20 + i * 6, re = 30 + i * 8, la = 14 + i * 6, le = 34 + i * 8, rl = 14 + i * 16, rk = -22 - i * 20, ll = i * 15, lk = -12 - i * 19, lean = 4 + i * 5, head = 2 + i * 2)
				var/list/down_f = dance_pose(ra = 20 + i * 5, re = -16 - i * 12, la = 20 + i * 5, le = -16 - i * 12, rl = 10 + i * 12, rk = -18 - i * 20, ll = 10 + i * 12, lk = -18 - i * 20, nod = i * 0.8, hip = i % 2 ? 1 : -1)
				. += list(list(0.7, "ease", down, down_f), list(0.3, "line", down, down_f))
			var/list/low = dance_pose(ra = 46, re = 66, la = 40, le = 70, rl = 82, rk = -106, ll = 64, lk = -92, lean = 27, head = 14)
			var/list/low_f = dance_pose(ra = 42, re = -68, la = 42, le = -68, rl = 60, rk = -100, ll = 60, lk = -100, nod = 3.8)
			var/list/peek = low.Copy()
			peek["head"] = -14
			var/list/peek_f = low_f.Copy()
			peek_f["nod"] = 1.5
			var/list/top = dance_pose(ra = 164, re = 8, la = 154, le = 12, rl = 6, rk = -10, ll = -8, lk = -10, lean = -4, head = -8, hop = 7)
			var/list/top_f = dance_pose(ra = 158, re = 12, la = 158, le = 12, rl = 14, ll = 14, hop = 7)
			var/list/half = dance_pose(ra = 86, re = 50, la = 78, le = 56, rl = 30, rk = -52, ll = 14, lk = -48, lean = 8)
			var/list/half_f = dance_pose(ra = 88, re = 50, la = 88, le = 50, rl = 26, rk = -44, ll = 26, lk = -44, nod = 1)
			. += list(list(0.8, "ease", low, low_f), list(0.6, "ease", peek, peek_f), list(0.6, "ease", low, low_f))
			. += list(list(0.9, "in", half, half_f), list(0.5, "out", top, top_f), list(0.6, "in", dance_pose(ra = 26, re = 38, la = 20, le = 42, rl = 14, rk = -26, ll = 4, lk = -22, lean = 4), dance_pose(ra = 26, re = -20, la = 26, le = -20, rl = 14, rk = -26, ll = 14, lk = -26, nod = 0.6), "dust"))
		if ("call and response")
			// Four beats low with the hands on the knees, listening; four beats up with the arms, answering.
			var/list/low = dance_pose(ra = 40, re = 8, la = 32, le = 14, rl = 50, rk = -80, ll = 30, lk = -72, lean = 24, head = -16)
			var/list/low_f = dance_pose(ra = 30, re = -42, la = 30, le = -42, rl = 38, rk = -66, ll = 38, lk = -66, nod = 2)
			var/list/bob = dance_pose(ra = 34, re = 10, la = 26, le = 16, rl = 38, rk = -62, ll = 20, lk = -54, lean = 18, head = -14)
			var/list/bob_f = dance_pose(ra = 28, re = -36, la = 28, le = -36, rl = 28, rk = -48, ll = 28, lk = -48, nod = 1)
			var/list/up = dance_pose(ra = 166, re = 6, la = 156, le = 10, rl = 4, rk = -12, ll = -6, lk = -10, lean = -4, head = -8, hop = 5)
			var/list/up_f = dance_pose(ra = 160, re = 10, la = 160, le = 10, rl = 8, rk = -8, ll = 8, lk = -8, hop = 5)
			var/list/down = dance_pose(ra = 82, re = 40, la = 104, le = 48, rl = 22, rk = -40, ll = 6, lk = -34, lean = 3)
			var/list/down_f = dance_pose(ra = 118, re = 54, la = 118, le = 54, rl = 20, rk = -36, ll = 20, lk = -36, nod = 1)
			. += dance_again(list(list(0.4, "in", low, low_f), list(0.6, "out", bob, bob_f)), 4)
			. += dance_again(list(list(0.55, "out", up, up_f), list(0.45, "in", down, down_f)), 4)
		if ("clap pass")
			// The clap comes first, so that one who starts half a beat later claps half a beat later. The head follows it down the line.
			var/list/shut = dance_pose(ra = 60, re = 40, la = 54, le = 44, rl = 6, rk = -10, ll = -4, lk = -8, lean = -2, head = 3, hop = 2)
			var/list/shut_f = dance_pose(ra = 16, re = -122, la = 16, le = -122, rl = 8, ll = 8, hop = 2)
			var/list/open = dance_pose(ra = 116, re = 10, la = 34, le = 12, rl = 12, rk = -22, ll = 2, lk = -20, lean = 2, head = 4)
			var/list/open_f = dance_pose(ra = 60, re = 34, la = 96, le = 12, rl = 10, rk = -14, ll = 10, lk = -14, hip = 2, lean = 4, head = 9)
			var/list/rest = dance_pose(ra = 14, re = 34, la = 8, le = 38, rl = 14, rk = -26, ll = 4, lk = -22, lean = 3)
			var/list/rest_f = dance_pose(ra = 18, re = 6, la = 18, le = 6, rl = 12, rk = -20, ll = 12, lk = -20, hip = 1, head = 4)
			var/list/look = dance_pose(ra = 104, re = 30, la = 96, le = 36, rl = 12, rk = -24, ll = -2, lk = -20, lean = 2, head = -5)
			var/list/look_f = dance_pose(ra = 104, re = 40, la = 104, le = 40, rl = 10, rk = -16, ll = 12, lk = -20, hip = -1.5, lean = -3, head = -9)
			return list(
				list(0.12, "in", shut, shut_f), list(0.13, "line", shut, shut_f), list(0.45, "out", open, open_f), list(0.5, "line", open, open_f),
				list(0.7, "ease", rest, rest_f), list(0.7, "ease", dance_pose(ra = 8, re = 30, la = 12, le = 34, rl = 6, ll = -4, lean = 1), dance_pose(ra = 14, re = 6, la = 14, le = 6, rl = 6, ll = 6, hip = -1)),
				list(0.9, "ease", look, look_f), list(0.5, "line", look, look_f))
		if ("crowd hands")
			// Arms up for whoever is carried: straight under them, leaning over from the next tile, and else waiting for them.
			var/list/what = splittext(part, " ")
			if (what.len > 1)
				return dance_hands_moves(what[1], text2num(what[2]), text2num(what[3]))
			for (var/i = 0 to 1)
				var/list/high = dance_pose(ra = i ? 188 : 180, re = i ? 0 : 6, la = i ? 158 : 168, le = i ? 20 : 8, rl = 8, rk = -12, ll = -6, lk = -8, head = -10)
				var/list/high_f = dance_pose(ra = i ? 170 : 160, re = i ? 6 : 22, la = i ? 160 : 170, le = i ? 22 : 6, rl = 6, ll = 6, nod = -0.8)
				switch (part)
					if ("under")
						for (var/list/P in list(high, high_f))
							P["r_elbow"] = i ? 0 : 6
							P["l_elbow"] = i ? 6 : 0
							P["r_ashort"] = -7 // at full stretch
							P["l_ashort"] = -7
							P["hop"] = 1 + i
					if ("wait")
						for (var/list/P in list(high, high_f))
							P["r_arm"] -= P == high ? 8 : 24
							P["l_arm"] -= 24
							P["r_knee"] = -20
							P["l_knee"] = -20
							P["r_leg"] = 10
							P["l_leg"] = 10
					if ("right", "left")
						high_f["lean"] = part == "right" ? 9 : -9
						high_f["hip"] = part == "right" ? 2 : -2
						for (var/list/P in list(high, high_f))
							P["r_ashort"] = -5
							P["l_ashort"] = -5
					if ("ahead", "behind")
						high["lean"] = part == "ahead" ? 11 : -9
						high_f["y"] = part == "ahead" ? -3 : 3
						for (var/list/P in list(high, high_f))
							P["r_ashort"] = -5
							P["l_ashort"] = -5
				. += list(list(0.5, "out", high, high_f), list(0.5, "line", high, high_f))
		if ("crowd surf")
			// On the back, arms and legs thrown wide, over everybody's heads. An arm that hangs down lifts the body off the hands.
			var/list/A = dance_pose(ra = 198, re = 6, la = 80, le = 30, rl = 18, rk = -30, ll = -6, lk = -8, head = -6, spin = -90, hop = SURF_HEIGHT + 1)
			var/list/A_f = dance_pose(ra = 160, re = 10, la = 96, le = 16, rl = 16, rk = -20, ll = 26, lk = -8, head = 5, spin = -90, hop = SURF_HEIGHT + 1)
			var/list/B = dance_pose(ra = 186, re = 0, la = 122, le = 20, rl = -4, rk = -12, ll = 22, lk = -34, head = -2, spin = -87, hop = SURF_HEIGHT - 1)
			var/list/B_f = dance_pose(ra = 150, re = 14, la = 138, le = 14, rl = 26, rk = -10, ll = 14, lk = -22, head = -5, spin = -93, hop = SURF_HEIGHT - 1)
			switch (part)
				if ("up")
					// A foot in their hands and both of ours on their shoulders, down together, up, and over backwards (dance_hands_moves).
					var/list/foot = dance_pose(ra = 84, re = 12, la = 76, le = 18, rl = 80, rk = -84, ll = 4, lk = -10, lean = 7, head = 2, x = 7)
					var/list/foot_f = dance_pose(ra = 24, re = -8, la = 24, le = -8, rl = 34, rk = -60, ll = 6, nod = 1, y = -7)
					var/list/dip = dance_pose(ra = 80, re = 22, la = 72, le = 28, rl = 96, rk = -104, ll = 28, lk = -52, lean = 13, head = -4, x = 9)
					var/list/dip_f = dance_pose(ra = 28, re = -10, la = 28, le = -10, rl = 44, rk = -78, ll = 24, lk = -42, nod = 2, y = -8)
					var/list/stand = dance_pose(ra = 118, re = 8, la = 106, le = 14, rl = 22, rk = -26, ll = -8, lk = -10, lean = 3, head = -6, hop = 18, x = 9)
					var/list/stand_f = dance_pose(ra = 100, re = 16, la = 100, le = 16, rl = 14, rk = -18, ll = 8, hop = 18, y = -4)
					return list(list(0.8, "ease", foot, foot_f), list(0.5, "ease", dip, dip_f), list(0.8, "ease", stand, stand_f, "hoist"), list(1.1, "ease", A, A_f), list(0.8, "ease", B, B_f))
				if ("off")
					// Feet first off the last hands, down on both feet and into the knees.
					var/list/sit = dance_pose(ra = 60, re = 20, la = 50, le = 26, rl = 34, rk = -26, ll = 22, lk = -20, lean = 6, head = 8, spin = -28, hop = 13)
					var/list/sit_f = dance_pose(ra = 74, re = 14, la = 74, le = 14, rl = 14, rk = -16, ll = 14, lk = -16, spin = -28, hop = 13)
					var/list/land = dance_pose(ra = 34, re = 26, la = 24, le = 30, rl = 34, rk = -62, ll = 22, lk = -56, lean = 13, head = -4)
					var/list/land_f = dance_pose(ra = 40, re = 14, la = 40, le = 14, rl = 28, rk = -50, ll = 28, lk = -50, nod = 1.5)
					return list(list(1.1, "ease", sit, sit_f, "surf off"), list(0.4, "in", land, land_f), list(0.5, "ease", dance_pose(ra = 14, re = 16, la = 8, le = 20, rl = 8, rk = -14, ll = 0, lk = -10, lean = 3), dance_pose(ra = 14, re = 4, la = 14, le = 4, rl = 8, rk = -10, ll = 8, lk = -10)))
			return list(list(1, "ease", A, A_f, "surf"), list(1, "ease", B, B_f))
		if ("arm call")
			// Up and out over the crowd, a wide sweep along all of them, and a hand behind the ear.
			var/list/calling = dance_pose(ra = 122, re = 4, la = 14, le = 40, rl = 24, rk = -20, ll = -14, lk = -10, lean = 9, head = -8, hop = 1)
			var/list/calling_f = dance_pose(ra = 142, re = 6, la = 38, le = -85, rl = 14, rk = -18, ll = 8, hip = 1.5, lean = -4, head = -4, nod = -0.5, hop = 1)
			var/list/low = dance_pose(ra = 60, re = 6, la = 14, le = 44, rl = 26, rk = -30, ll = -10, lk = -16, lean = 12, head = -6)
			var/list/low_f = dance_pose(ra = -8, re = -56, la = 38, le = -85, rl = 12, rk = -18, ll = 12, lk = -18, hip = -2, lean = 6, head = 6, nod = 0.8)
			var/list/wide = dance_pose(ra = 104, re = 16, la = -24, le = 20, rl = 14, rk = -14, ll = -8, lk = -10, lean = -4, head = -10)
			var/list/wide_f = dance_pose(ra = 104, re = 14, la = 38, le = -85, rl = 8, ll = 14, hip = 2, lean = -7, head = -6)
			var/list/ear = dance_pose(ra = 82, re = 112, la = 20, le = 46, rl = 28, rk = -34, ll = -8, lk = -18, lean = 15, head = -4)
			var/list/ear_f = dance_pose(ra = 88, re = 122, la = 38, le = -85, rl = 12, rk = -20, ll = 14, lk = -20, hip = -2.5, lean = 6, head = -9)
			return list(
				list(0.25, "out", calling, calling_f), list(0.85, "line", calling, calling_f), list(0.4, "in", low, low_f), list(0.9, "out", wide, wide_f),
				list(0.5, "ease", ear, ear_f), list(0.8, "line", ear, ear_f), list(0.3, "in", dance_pose(ra = 40, re = 70, la = 10, le = 44, rl = 20, rk = -30, ll = 0, lk = -22, lean = 6), dance_pose(ra = 34, re = -96, la = 38, le = -85, rl = 12, rk = -20, ll = 12, lk = -20, nod = 1)))
		if ("glow stick sway")
			// Both arms overhead, over to one side and slowly over to the other.
			for (var/f in list(1, -1))
				var/list/over = dance_pose(ra = 172 - f * 10, re = 8 - f * 4, la = 152 - f * 24, le = 12 - f * 4, rl = 6 + f * 4, rk = -14, ll = -4 + f * 4, lk = -12, lean = f * 6, head = f * 5)
				var/list/over_f = dance_pose(ra = 163 + f * 13, re = f == 1 ? 10 : 0, la = 163 - f * 13, le = f == 1 ? 0 : 10, rl = 6, rk = f == 1 ? -14 : 0, ll = 6, lk = f == 1 ? 0 : -14, hip = f * 2.5, lean = f * 7, head = f * 3)
				. += list(list(3.4, "ease", over, over_f), list(0.6, "line", over, over_f))
		if ("drink bounce")
			// The glass stays where it is and the rest of the body has all the fun.
			for (var/i = 1 to 4)
				var/f = i % 2 ? 1 : -1
				var/list/down = dance_pose(la = f == 1 ? 34 : -16, le = f == 1 ? 56 : 30, rl = 20, rk = -38, ll = 8, lk = -34, lean = 5, head = 5)
				var/list/down_f = dance_pose(la = f == 1 ? 62 : 26, le = f == 1 ? 40 : -48, rl = 18, rk = -32, ll = 18, lk = -32, hip = f * 2.5, lean = f * -3, head = f * 5, nod = 1)
				var/list/up = dance_pose(la = 10, le = 48, rl = 8, rk = -14, ll = -4, lk = -12, lean = -2, head = -3, hop = 1)
				var/list/up_f = dance_pose(la = 42, le = 10, rl = 8, ll = 8, hip = f * 0.5, hop = 1)
				. += list(list(0.45, "in", down, down_f), list(0.55, "out", up, up_f))
		if ("rail bounce")
			// Both hands on the rail in front, the knees going, the head going with them.
			for (var/i = 1 to 4)
				var/f = i % 2 ? 1 : -1
				var/list/down = dance_pose(ra = 74, re = 12, la = 68, le = 16, rl = 38, rk = -74, ll = 14, lk = -64, lean = 14, head = 12, x = 5)
				var/list/down_f = dance_pose(ra = 36, re = -10, la = 36, le = -10, rl = 34, rk = -64, ll = 34, lk = -64, hip = f * 2, lean = f * 2, head = f * 7, nod = 3.5, y = -8)
				var/list/up = dance_pose(ra = 54, re = 4, la = 50, le = 8, rl = 4, rk = -10, ll = -12, lk = -6, lean = 15, head = -10, x = 5, hop = 1.5)
				var/list/up_f = dance_pose(ra = 22, re = -8, la = 22, le = -8, rl = 8, rk = -8, ll = 8, lk = -8, hip = f * 0.5, head = f * -3, nod = -0.5, y = -7, hop = 1.5)
				. += list(list(0.45, "in", down, down_f), list(0.55, "out", up, up_f))
		if ("dj decks")
			// One hand on the headphones, one on the mixer, the head on every beat; hands change over half way.
			for (var/hand in list("r", "l"))
				for (var/i = 1 to 4)
					var/push = i % 2 ? 14 : 0
					var/list/down = dance_pose(ra = 74, re = 118, la = 46 + push, le = 18 - push, rl = 18, rk = -28, ll = -4, lk = -20, lean = 9, head = 12)
					var/list/down_f = dance_pose(ra = 90, re = 124, la = 26, le = -40 - push, rl = 10, rk = -14, ll = 14, lk = -20, hip = 1.5, lean = -3, head = -9, nod = 2)
					var/list/up = dance_pose(ra = 70, re = 122, la = 44, le = 20, rl = 12, rk = -18, ll = -8, lk = -12, lean = 6, head = -2)
					var/list/up_f = dance_pose(ra = 90, re = 122, la = 24, le = -40, rl = 8, ll = 10, hip = 0.5, lean = -1, head = -5)
					if (hand == "l")
						down = limb_pose_other_hand(down)
						up = limb_pose_other_hand(up)
						down_f = limb_pose_mirrored(down_f)
						up_f = limb_pose_mirrored(up_f)
					. += list(list(i == 1 ? 0.5 : 0.4, i == 1 ? "ease" : "in", down, down_f), list(i == 1 ? 0.5 : 0.6, "out", up, up_f))
		if ("engineer nod")
			// Head and shoulders on the beat. One slider goes up, slowly, and comes back while nobody looks.
			for (var/i = 1 to 4)
				var/reach = list(0, 1, 1, 0.3)[i]
				var/list/down = dance_pose(ra = 38 + reach * 22, re = 44 - reach * 30, la = 38, le = 34, lean = 8 + reach * 3, head = 12)
				var/list/down_f = dance_pose(ra = 22, re = -46 + reach * 24, la = 22, le = -40, nod = 2.4, lean = reach * -2, head = i % 2 ? 3 : -3)
				var/list/up = dance_pose(ra = 38 + reach * 22, re = 44 - reach * 30, la = 38, le = 34, lean = 6 + reach * 3, head = 1)
				var/list/up_f = dance_pose(ra = 22, re = -46 + reach * 24, la = 22, le = -40, nod = 0.6, lean = reach * -2)
				for (var/list/P in list(down_f, up_f))
					P["r_ashort"] = 1 + reach
				. += list(list(0.45, "ease", down, down_f), list(0.55, "ease", up, up_f))
		if ("case push")
			// Two steps with the weight behind it, then the hip gives it a bump; the other hip the next time.
			for (var/f in list(1, -1))
				for (var/i = 1 to 2)
					var/r = (i == 1) == (f == 1)
					var/list/stride = dance_pose(ra = 84, re = 2, la = 78, le = 6, rl = r ? 34 : -28, rk = r ? -10 : -12, ll = r ? -28 : 34, lk = r ? -12 : -10, lean = 20, head = -10, x = 6)
					var/list/stride_f = dance_pose(ra = 34, re = -44, la = 34, le = -44, rl = r ? 26 : 6, rk = r ? -46 : 0, ll = r ? 6 : 26, lk = r ? 0 : -46, hip = r ? 1 : -1, nod = 1.5)
					var/list/pass = dance_pose(ra = 80, re = 10, la = 74, le = 14, rl = 10, rk = -22, ll = 10, lk = -22, lean = 17, head = -8, x = 7)
					var/list/pass_f = dance_pose(ra = 34, re = -56, la = 34, le = -56, rl = 8, rk = -12, ll = 8, lk = -12, nod = 1)
					. += list(list(0.6, "out", stride, stride_f, i == 1 ? "push on" : null), list(0.4, "ease", pass, pass_f))
				var/list/away = dance_pose(ra = 40, re = 40, la = 24, le = 50, rl = 12, rk = -20, ll = -6, lk = -16, lean = -8, head = -4, x = -2)
				var/list/away_f = dance_pose(ra = 52, re = 30, la = 52, le = 30, rl = 8, rk = -14, ll = 8, lk = -14, hip = f * -3, lean = f * 7, head = f * -4, y = 2)
				var/list/bump = dance_pose(ra = 100, re = 30, la = 90, le = 40, rl = 20, rk = -26, ll = -12, lk = -16, lean = -14, head = -6, x = 9)
				var/list/bump_f = dance_pose(ra = 84, re = 44, la = 84, le = 44, hip = f * 4, lean = f * -9, head = f * 7, y = -2)
				. += list(list(0.6, "ease", away, away_f), list(0.25, "in", bump, bump_f, "bump"), list(0.45, "line", bump, bump_f), list(0.7, "ease", dance_pose(ra = 62, re = 26, la = 56, le = 30, rl = 10, rk = -20, ll = 2, lk = -18, lean = 14, head = -8, x = 6), dance_pose(ra = 34, re = -56, la = 34, le = -56, rl = 8, rk = -12, ll = 8, lk = -12, nod = 1)))

// ---- Over the heads of a crowd ----

/// Returns the moves of raised hands, turned towards somebody they lift after so many beats ("lift" with their foot in both hands, "help" with a hand on them) or set down at once ("down"). They keep time with the moves of "crowd surf".
/proc/dance_hands_moves(what, wait, way)
	. = list()
	var/list/high = dance_pose(ra = 186, re = 0, la = 162, le = 12, rl = 6, rk = -8, ll = -6, lk = -6, head = -10, hop = 1)
	var/list/high_f = dance_pose(ra = 168, re = 4, la = 168, le = 4, rl = 6, ll = 6, nod = -0.8, hop = 1)
	var/list/ready = dance_pose(ra = 172, re = 10, la = 138, le = 20, rl = 10, rk = -20, ll = 0, lk = -18, head = -6)
	var/list/ready_f = dance_pose(ra = 142, re = 18, la = 142, le = 18, rl = 10, rk = -18, ll = 10, lk = -18)
	for (var/list/P in list(high, high_f))
		P["r_ashort"] = -7
		P["l_ashort"] = -7
	if (what == "down")
		// The arms go with them until their feet are on the ground.
		var/list/after = dance_pose(ra = 118, re = 6, la = 108, le = 12, rl = 20, rk = -26, ll = -10, lk = -14, lean = 9, head = -2, x = 2)
		var/list/after_f = dance_pose(ra = 100, re = 30, la = 100, le = 30, rl = 14, rk = -22, ll = 14, lk = -22, nod = 1, y = -3)
		var/list/let = dance_pose(ra = 74, re = 8, la = 66, le = 14, rl = 28, rk = -40, ll = -8, lk = -24, lean = 16, head = -2, x = 4)
		var/list/let_f = dance_pose(ra = 30, re = -12, la = 30, le = -12, rl = 22, rk = -36, ll = 22, lk = -36, nod = 2.5, y = -5)
		return list(list(0.7, "ease", after, after_f, null, way), list(0.7, "ease", let, let_f, null, way), list(0.6, "ease", ready, ready_f))
	var/list/low
	var/list/low_f
	var/list/lower
	var/list/lower_f
	if (what == "lift")
		low = dance_pose(ra = 40, re = 10, la = 34, le = 16, rl = 44, rk = -76, ll = 16, lk = -66, lean = 22, head = -16, x = 4)
		low_f = dance_pose(ra = 16, re = -36, la = 16, le = -36, rl = 26, rk = -50, ll = 26, lk = -50, nod = 2.5, y = -5)
		lower = dance_pose(ra = 34, re = 8, la = 28, le = 14, rl = 56, rk = -96, ll = 28, lk = -84, lean = 28, head = -20, x = 5)
		lower_f = dance_pose(ra = 14, re = -34, la = 14, le = -34, rl = 36, rk = -66, ll = 36, lk = -66, nod = 3.2, y = -6)
	else
		low = dance_pose(ra = 82, re = 4, la = 72, le = 12, rl = 34, rk = -44, ll = -4, lk = -30, lean = 15, head = -8, x = 5)
		low_f = dance_pose(ra = 34, re = -34, la = 34, le = -34, rl = 18, rk = -32, ll = 18, lk = -32, nod = 2, y = -5)
		lower = dance_pose(ra = 70, re = 6, la = 60, le = 14, rl = 44, rk = -64, ll = 8, lk = -50, lean = 19, head = -12, x = 6)
		lower_f = dance_pose(ra = 26, re = -32, la = 26, le = -32, rl = 26, rk = -48, ll = 26, lk = -48, nod = 2.6, y = -6)
	var/list/heave = dance_pose(ra = 122, re = 8, la = 112, le = 16, rl = 12, rk = -14, ll = -12, lk = -8, lean = 6, head = -14, x = 3)
	var/list/heave_f = dance_pose(ra = 112, re = 46, la = 112, le = 46, rl = 10, rk = -14, ll = 10, lk = -14, y = -3)
	if (wait > 0)
		. += list(list(wait, "ease", ready, ready_f, null, way))
	. += list(list(0.8, "ease", low, low_f, null, way), list(0.5, "ease", lower, lower_f, null, way), list(0.8, "ease", heave, heave_f, null, way), list(0.7, "ease", high, high_f))
	. += list(list(0.7, "line", high, high_f), list(0.5, "ease", ready, ready_f))
	if (wait > 0)
		. += list(list(2 - wait, "ease", high, high_f)) // back in time with the others

/// Returns how somebody carried goes on in the round that begins: "up" onto the hands, "on" to the next ones, "off" the last ones, or null when they are down again.
/obj/effect/dance_rig/proc/carried_how()
	var/obj/effect/dance_rig/main = by ? dancer.dance_rig : src
	if (main != src)
		return main.carried
	if (!rounds)
		carried = "up"
	else if (carried == "off")
		carried = null
	else
		carried = dance_hands_on(get_step(dancer, limb_facing(dancer.dir)), dancer) ? "on" : "off"
	carried_at = list(dancer.x, dancer.y)
	return carried

/// Returns somebody standing on T with their hands up for a person to be carried on, or null.
/proc/dance_hands_on(turf/T, atom/movable/rider)
	for (var/mob/living/human/H in storey_contents(T, rider))
		if (H != rider && H.dance_rig && H.dance_rig.mode == LIMBS_DANCE && H.dance_rig.dance == "crowd hands")
			return H

/// Returns where somebody on raised hands is for this pair of hands, as it looks on the screen: "under", "right", "left", "ahead", "behind", or "wait" when nobody is near.
/// While they are lifted up or set down it is what the hands do, the beats before that and the way to turn: "lift", "help" or "down".
/obj/effect/dance_rig/proc/hands_reach()
	// Every side this person is seen from does the same.
	var/obj/effect/dance_rig/main = by ? dancer.dance_rig : src
	if (main == src)
		reach = hands_find()
	var/list/found = main.reach
	if (!found)
		return "wait"
	if (found[1])
		// Somebody at a corner is taken hold of from the east or west. It is the same way from every side.
		var/way = found[3] ? (found[3] > 0 ? EAST : WEST) : (found[4] ? (found[4] > 0 ? NORTH : SOUTH) : main.home)
		return "[found[1]] [found[2]] [turn(way, by)]"
	var/list/off = free_view_screen_offset(found[3], found[4], by)
	if (!off[1] && !off[2])
		return "under"
	var/list/seen = limb_turned(off[1], off[2], 180 - dir2angle(home))
	seen[1] = round(seen[1], 1)
	seen[2] = round(seen[2], 1)
	// In front of somebody facing south is down the screen, their left hand to the right.
	if (seen[2])
		return seen[2] < 0 ? "ahead" : "behind"
	return seen[1] > 0 ? "right" : "left"

/// Returns list(what to do or null, beats before it, tiles east, tiles north) for the person whose foot this pair of hands takes, or else for one who is carried nearby, or null.
/obj/effect/dance_rig/proc/hands_find()
	var/list/found = null
	for (var/mob/living/human/H in range(1, dancer))
		var/obj/effect/dance_rig/other = H.dance_rig
		if (!other || other.mode != LIMBS_DANCE || other.dance != "crowd surf" || storey_of(H) != storey_of(dancer))
			continue
		var/dx = H.x - dancer.x
		var/dy = H.y - dancer.y
		var/ahead = limb_facing(H.dir)
		var/turf/next = get_step(H, ahead)
		// Beats until their round begins. Whoever's round is planned first in a tick finds the other's still to come.
		var/later = round((other.round_start - world.time) / beat, 0.25)
		if (other.carried == "up" && later >= 0)
			if (later >= 2)
				continue // not in this round
			if (dancer.loc == H.loc || dancer.loc == next)
				return list("lift", later, dx, dy)
			found = found || list("help", later, dx, dy)
			continue
		if (found)
			continue
		var/down = FALSE
		if (!later && other.carried_at)
			// They have already set out from where this round began.
			dx = other.carried_at[1] - dancer.x
			dy = other.carried_at[2] - dancer.y
			down = other.carried == "off"
		else if (later + other.round_beats < 0.25)
			down = !dance_hands_on(next, H)
		if (down && !dx && !dy)
			// They go down on the far side.
			found = list("down", 0, ahead == EAST ? 1 : (ahead == WEST ? -1 : 0), ahead == NORTH ? 1 : (ahead == SOUTH ? -1 : 0))
		else
			found = list(null, 0, dx, dy)
	return found

/// Lifts the dancer onto the hands on the next tile over time, or onto those of whoever stands with them.
/obj/effect/dance_rig/proc/surf_up(time)
	if (!(dance_hands_on(get_step(dancer, facing), dancer) && stride(time)) && !dance_hands_on(dancer.loc, dancer))
		rest(time) // they have gone

/// Passes the dancer on to the hands on the next tile over time.
/obj/effect/dance_rig/proc/surf_on(time)
	if (!stride(time))
		rest(time)

/// Returns how much higher than others on their tile this human is drawn: SURF_LAYER on raised hands, or else 0.
/mob/living/human/proc/crowd_lift()
	return dance_rig && dance_rig.mode == LIMBS_DANCE && dance_rig.dance == "crowd surf" ? SURF_LAYER : 0

// The shadow of somebody on raised hands lies on the floor, under those who carry them.
/obj/effect/dance_rig/face(new_dir)
	..()
	var/lift = dancer.crowd_lift()
	shadow.layer -= lift
	shadow.appearance_flags = lift ? KEEP_APART : 0

/// Draws somebody on raised hands over everybody on their tile until this dance ends.
/obj/effect/dance_rig/proc/surf_above()
	set waitfor = FALSE
	var/me = run
	var/mob/living/human/H = dancer
	H.layer_update()
	face_all(facing)
	while (run == me && !QDELETED(src))
		sleep(1)
	if (!QDELETED(H))
		H.layer_update()

// ---- Behind the stage ----
/// Walks on a tile, pushing whatever loose thing stands ahead. Returns TRUE when it went.
/obj/effect/dance_rig/proc/push_on(time)
	var/obj/load = dance_load()
	if (load)
		var/turf/from = load.loc
		step(load, facing)
		if (load.loc == from)
			return FALSE
		dancer.human_tile_drag_slide(load, from, time)
	return stride(time)

/// Returns the loose thing right ahead of the dancer that is worth pushing, or null.
/obj/effect/dance_rig/proc/dance_load()
	for (var/obj/structure/S in storey_contents(get_step(dancer, facing), dancer))
		if (!S.anchored && S.density)
			return S

/// Makes the thing ahead jolt from a bump of the hip.
/obj/effect/dance_rig/proc/bump_load()
	var/obj/load = dance_load()
	if (!load)
		return
	var/x = facing == EAST ? 2 : (facing == WEST ? -2 : 0)
	var/y = facing == NORTH ? 2 : (facing == SOUTH ? -2 : 0)
	animate(load, pixel_x = x, pixel_y = y, time = 0.6, flags = ANIMATION_RELATIVE | ANIMATION_PARALLEL)
	animate(pixel_x = -x, pixel_y = -y, time = 2, flags = ANIMATION_RELATIVE)

#undef SURF_LAYER
#undef SURF_HEIGHT
