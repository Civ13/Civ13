// What people do at furniture: typing, looking along a shelf, pulling a drawer,
// warming their hands at a fire (engine: limb_acts.dm). Which furniture asks for
// which of these, and from what side, is in code/game/objects/furniture_use.dm.
//
// Written like the acts of limb_everyday.dm: once, for the right hand, side on,
// from the front and, where the hands would vanish behind the back, from behind.
// All of them are kinds of timed work too (limb_work_motions()), played round
// and round for as long as the job takes.

/// Returns one round of a kind of timed work as an act: "work crank" is a turn or two of the crank.
/proc/limb_work_act(kind)
	var/list/side = limb_work_motions(kind, EAST)
	var/list/front = limb_work_motions(kind, SOUTH)
	. = list()
	for (var/i = 1 to min(side.len, front.len))
		var/list/from_side = side[i]
		var/list/from_front = front[i]
		. += list(list(from_side[1], from_side[2], from_side[3], from_front[3]))

/// Returns the moves of using a piece of furniture.
/proc/limb_furniture_moves(act)
	if (findtext(act, "work ") == 1)
		return limb_work_act(copytext(act, 6))
	switch (act)
		if ("reach aside")
			// To the side, by somebody whose seat faces another way.
			var/list/P = dance_pose(ra = 40, re = 30, head = 4)
			var/list/P_f = dance_pose(ra = 74, re = 4, lean = -5, head = -6)
			return list(list(1.5, "out", P, P_f), list(1.5, "line", P, P_f))
		if ("put")
			// Set down on a counter, a bench or a tray, and let go.
			var/list/out = list(dance_pose(ra = 76, re = 8, lean = 6, head = 3), dance_pose(ra = 20, re = -40, nod = 0.8), dance_pose(ra = 126, re = -34))
			var/list/down = list(dance_pose(ra = 60, re = 4, lean = 12, head = 5), dance_pose(ra = 14, re = -28, nod = 1.8), dance_pose(ra = 112, re = -34, nod = 0.5))
			return list(list(1.5, "out") + out, list(1, "in") + down, list(1.5, "line") + down)
		if ("put low")
			// Into something that stands on the ground.
			var/list/P = dance_pose(ra = 34, re = 8, la = 30, le = 50, rl = 26, rk = -40, ll = 12, lk = -34, lean = 32, head = -4)
			var/list/P_f = dance_pose(ra = 14, re = -26, la = 30, le = -76, rl = 20, rk = -40, ll = 20, lk = -40, nod = 2.6)
			var/list/P_n = dance_pose(ra = 84, re = -60, la = 34, le = -76, rl = 20, rk = -40, ll = 20, lk = -40, nod = 0.8)
			return list(list(2, "out", P, P_f, P_n), list(1.5, "line", P, P_f, P_n))
		if ("tip in")
			// Poured or shaken out of what is in the hand.
			var/list/P = dance_pose(ra = 84, re = 22, lean = 5, head = 5)
			var/list/P_f = dance_pose(ra = 50, re = -70, nod = 1)
			var/list/P_n = dance_pose(ra = 122, re = -40)
			var/list/over = dance_pose(ra = 92, re = 4, lean = 8, head = 6)
			var/list/over_f = dance_pose(ra = 60, re = -84, nod = 1.6)
			var/list/over_n = dance_pose(ra = 128, re = -52)
			for (var/list/K in list(over, over_f, over_n))
				K["tip"] = 70
			return list(list(2, "ease", P, P_f, P_n), list(2, "ease", over, over_f, over_n), list(4, "line", over, over_f, over_n))
		if ("swipe")
			// A card drawn down through a reader.
			var/list/up = list(dance_pose(ra = 96, re = 12, lean = 3), dance_pose(ra = 40, re = -14), dance_pose(ra = 138, re = -30))
			var/list/down = list(dance_pose(ra = 66, re = 20, lean = 4, head = 3), dance_pose(ra = 20, re = -34, nod = 0.8), dance_pose(ra = 106, re = -40))
			return list(list(1.8, "out") + up, list(1, "in") + down, list(1.5, "line") + down)
		if ("post")
			// Through a slot, and a look after it.
			var/list/P = list(dance_pose(ra = 88, re = 10, lean = 4), dance_pose(ra = 22, re = -44), dance_pose(ra = 130, re = -28))
			var/list/gone = list(dance_pose(ra = 82, re = -2, lean = 9, head = 5), dance_pose(ra = 16, re = -32, nod = 1.2), dance_pose(ra = 122, re = -22, nod = 0.4))
			return list(list(2, "out") + P, list(1.5, "ease") + gone, list(2, "line") + gone)
		if ("lift lid")
			// Down to the rim with both hands, up with the lid, and a look inside.
			var/list/low = list(dance_pose(ra = 44, re = 12, la = 38, le = 16, rl = 24, rk = -36, ll = 8, lk = -30, lean = 26, head = -4), dance_pose(ra = 24, re = -48, la = 24, le = -48, rl = 18, rk = -36, ll = 18, lk = -36, nod = 2.6), dance_pose(ra = 60, re = -70, la = 60, le = -70, rl = 18, rk = -36, ll = 18, lk = -36, nod = 1))
			var/list/up = list(dance_pose(ra = 112, re = 16, la = 106, le = 20, rl = 10, rk = -14, ll = -8, lk = -10, lean = 5, head = 8), dance_pose(ra = 62, re = 76, la = 62, le = 76, nod = 1.4), dance_pose(ra = 134, re = -18, la = 134, le = -18, nod = 0.6))
			return list(list(1.8, "out") + low, list(2.2, "ease") + up, list(3.5, "line") + up)
		if ("lift seat")
			// One hand down for the seat of a toilet, and up with it.
			var/list/low = list(dance_pose(ra = 46, re = 6, lean = 24, head = -2, rl = 12, rk = -18, ll = -4, lk = -12), dance_pose(ra = 14, re = -24, nod = 2.4), dance_pose(ra = 92, re = -56, nod = 0.8))
			var/list/up = list(dance_pose(ra = 74, re = 20, lean = 8, head = 6), dance_pose(ra = 40, re = -84, nod = 1.4), dance_pose(ra = 122, re = -40))
			return list(list(1.8, "out") + low, list(2, "ease") + up, list(1.5, "line") + up)
		if ("pull drawer")
			// Taken by the handle, drawn out to the hip, and looked into.
			var/list/grip = list(dance_pose(ra = 64, re = 2, lean = 14, head = 2), dance_pose(ra = 16, re = -26, nod = 1.4), dance_pose(ra = 108, re = -44, nod = 0.4))
			var/list/out = list(dance_pose(ra = -14, re = 82, la = 30, le = 20, lean = -3, head = 12, nod = 0.6), dance_pose(ra = 44, re = -80, la = 12, le = -20, nod = 2), dance_pose(ra = 52, re = -84, la = 40, le = -60, nod = 0.8))
			return list(list(1.8, "out") + grip, list(2.4, "ease") + out, list(4, "line") + out)
		if ("browse")
			// A finger along the upper shelf, the head after it, then the one below.
			var/list/one = list(dance_pose(ra = 122, re = 12, head = -7), dance_pose(ra = 146, re = 46, head = 6, nod = -0.5), dance_pose(ra = 152, re = -4, head = 6, nod = -0.4))
			var/list/two = list(dance_pose(ra = 108, re = 22, lean = 2, head = -4), dance_pose(ra = 116, re = 88, head = -6, nod = -0.3), dance_pose(ra = 136, re = -44, head = -6, nod = -0.2))
			var/list/low = list(dance_pose(ra = 72, re = 12, lean = 8, head = 6), dance_pose(ra = 22, re = -52, head = 3, nod = 1.4), dance_pose(ra = 108, re = -48, head = 3, nod = 0.6))
			return list(list(2.2, "out") + one, list(3.5, "ease") + two, list(1, "line") + two, list(2.5, "ease") + low, list(2.5, "line") + low)
		if ("take down")
			// Off a hook or a rack, with a stretch.
			var/list/up = list(dance_pose(ra = 136, re = 8, la = 124, le = 16, head = -8, lean = -2), dance_pose(ra = 152, re = 34, la = 146, le = 40, nod = -0.8), dance_pose(ra = 156, re = -8, la = 150, le = -10, nod = -0.6))
			var/list/down = list(dance_pose(ra = 56, re = 46, la = 50, le = 50, head = 6), dance_pose(ra = 32, re = -92, la = 32, le = -92, nod = 1.2), dance_pose(ra = 44, re = -86, la = 44, le = -86, nod = 0.4))
			return list(list(2, "out") + up, list(1.2, "line") + up, list(2.4, "ease") + down, list(1.5, "line") + down)
		if ("type")
			// Both hands at the keys, eyes up on the screen and down again.
			var/list/one = list(dance_pose(ra = 58, re = 28, la = 48, le = 44, lean = 4, head = 3), dance_pose(ra = 26, re = -72, la = 32, le = -98, nod = 0.8), dance_pose(ra = 46, re = -78, la = 54, le = -98))
			var/list/other = list(dance_pose(ra = 48, re = 44, la = 58, le = 28, lean = 4, head = 5), dance_pose(ra = 32, re = -98, la = 26, le = -72, nod = 1.4), dance_pose(ra = 54, re = -98, la = 46, le = -78, nod = 0.4))
			return list(list(1.8, "out") + one) + limb_swings(other, one, 4, 1)
		if ("tap key")
			// A telegraph key, the wrist going, the other hand flat on the desk.
			var/list/up = list(dance_pose(ra = 56, re = 34, la = 44, le = 34, lean = 8, head = 8), dance_pose(ra = 30, re = -82, la = 24, le = -52, nod = 1.8), dance_pose(ra = 54, re = -88, la = 46, le = -64, nod = 0.5))
			var/list/down = list(dance_pose(ra = 52, re = 28, la = 44, le = 34, lean = 8, head = 8), dance_pose(ra = 26, re = -70, la = 24, le = -52, nod = 1.8), dance_pose(ra = 48, re = -78, la = 46, le = -64, nod = 0.5))
			return list(list(1.8, "out") + up, list(0.6, "in") + down, list(0.8, "ease") + up, list(0.6, "in") + down, list(1.8, "line") + down, list(0.8, "ease") + up) + limb_swings(down, up, 3, 0.7)
		if ("turn knob")
			var/list/one = list(dance_pose(ra = 74, re = 14, lean = 5, head = 4), dance_pose(ra = 20, re = -42, nod = 0.8), dance_pose(ra = 122, re = -36))
			var/list/other = list(dance_pose(ra = 64, re = 30, lean = 6, head = 5), dance_pose(ra = 36, re = -66, nod = 0.8), dance_pose(ra = 134, re = -62))
			return list(list(1.6, "out") + one) + limb_swings(other, one, 2, 1.5)
		if ("turn wheel")
			// Hand over hand on the rim, the shoulders in it.
			var/list/one = list(dance_pose(ra = 98, re = 6, la = 54, le = 34, lean = 8, head = 2), dance_pose(ra = 72, re = -40, la = 26, le = -96, lean = 5, nod = 0.8), dance_pose(ra = 132, re = -30, la = 86, le = -58, lean = 5))
			var/list/other = list(dance_pose(ra = 54, re = 34, la = 98, le = 6, lean = 8, head = 2), dance_pose(ra = 26, re = -96, la = 72, le = -40, lean = -5, nod = 0.8), dance_pose(ra = 86, re = -58, la = 132, le = -30, lean = -5))
			return list(list(1.8, "out") + one) + limb_swings(other, one, 2, 2.6)
		if ("pump handle")
			// A long handle: down with the weight on it, and up.
			var/list/up = list(dance_pose(ra = 112, re = 14, la = 104, le = 18, lean = 1), dance_pose(ra = 60, re = 80, la = 56, le = 84), dance_pose(ra = 136, re = -24, la = 128, le = -30))
			var/list/down = list(dance_pose(ra = 46, re = 14, la = 40, le = 18, rl = 14, rk = -24, ll = -4, lk = -20, lean = 18, head = -4), dance_pose(ra = 24, re = -54, la = 24, le = -54, rl = 14, rk = -28, ll = 14, lk = -28, nod = 2), dance_pose(ra = 72, re = -64, la = 72, le = -64, rl = 14, rk = -28, ll = 14, lk = -28, nod = 0.8))
			return list(list(1.8, "out") + up) + limb_swings(down, up, 2, 2.4)
		if ("pull rope")
			// Reached for overhead and dragged down, hand under hand.
			var/list/up = list(dance_pose(ra = 158, re = 10, la = 140, le = 20, head = -5), dance_pose(ra = 160, re = 18, la = 150, le = 30, nod = -0.6), dance_pose(ra = 162, re = 6, la = 154, le = 14, nod = -0.4))
			var/list/down = list(dance_pose(ra = 70, re = 60, la = 58, le = 70, rl = 18, rk = -34, ll = 4, lk = -28, lean = 10), dance_pose(ra = 34, re = -116, la = 34, le = -100, rl = 16, rk = -32, ll = 16, lk = -32, nod = 1.4), dance_pose(ra = 58, re = -96, la = 52, le = -90, rl = 16, rk = -32, ll = 16, lk = -32, nod = 0.8))
			return list(list(2, "out") + up, list(2.2, "in") + down, list(2.6, "ease") + up, list(2.2, "in") + down, list(1, "line") + down)
		if ("press down")
			// A bar or a plate brought down with both arms.
			var/list/up = list(dance_pose(ra = 104, re = 14, la = 98, le = 18, lean = 2), dance_pose(ra = 62, re = 70, la = 62, le = 70), dance_pose(ra = 134, re = -26, la = 134, le = -26))
			var/list/down = list(dance_pose(ra = 54, re = 8, la = 50, le = 10, rl = 12, rk = -18, ll = -8, lk = -12, lean = 18, head = 4), dance_pose(ra = 22, re = -46, la = 22, le = -46, rl = 10, rk = -18, ll = 10, lk = -18, nod = 2), dance_pose(ra = 78, re = -62, la = 78, le = -62, rl = 10, rk = -18, ll = 10, lk = -18, nod = 0.8))
			return list(list(2.5, "ease") + up, list(2, "in") + down, list(2.5, "line") + down)
		if ("beat")
			// A bell or a gong struck with what is in the hand.
			var/list/back = list(dance_pose(ra = 118, re = 60, lean = -5), dance_pose(ra = 98, re = 80, lean = -4), dance_pose(ra = 124, re = 30, lean = 4))
			var/list/hit = list(dance_pose(ra = 84, re = 6, lean = 6), dance_pose(ra = 30, re = -50, lean = 2, nod = 0.6), dance_pose(ra = 134, re = -40, lean = -2))
			return list(list(2, "ease") + back, list(1, "in") + hit, list(2.5, "out") + back)
		if ("preen")
			// One side of the face and then the other, a hand through the hair, the collar set straight.
			var/list/one = list(dance_pose(ra = 58, re = 112, lean = 8, head = -6), dance_pose(ra = -62, re = -116, head = 9, nod = 0.4), dance_pose(ra = 60, re = -128, head = -9))
			var/list/other = list(dance_pose(ra = 60, re = 114, lean = 8, head = 7), dance_pose(ra = -62, re = -116, head = -9, nod = 0.4), dance_pose(ra = 60, re = -128, head = 9))
			var/list/hair = list(dance_pose(ra = 126, re = 62, lean = 4, head = 5), dance_pose(ra = 122, re = 88, head = 6), dance_pose(ra = 122, re = 88, head = -6))
			var/list/back = list(dance_pose(ra = 112, re = 82, lean = 4, head = 8), dance_pose(ra = 104, re = 104, head = 4), dance_pose(ra = 104, re = 104, head = -4))
			var/list/collar = list(dance_pose(ra = 46, re = 100, la = 42, le = 104, head = 2), dance_pose(ra = 28, re = -136, la = 28, le = -136, nod = 0.5), dance_pose(ra = 42, re = -124, la = 42, le = -124))
			return list(list(2.5, "ease") + one, list(3, "ease") + other, list(2.4, "ease") + hair, list(2.4, "ease") + back, list(2.4, "ease") + collar, list(2.5, "line") + collar)
		if ("bow head")
			// Hands folded, head down.
			var/list/P = list(dance_pose(ra = 40, re = 78, la = 38, le = 80, lean = 7, head = 15, nod = 1), dance_pose(ra = 26, re = -104, la = 26, le = -104, nod = 2.6), dance_pose(ra = 38, re = -96, la = 38, le = -96, nod = 1.6))
			return list(list(4, "ease") + P, list(14, "line") + P)
		if ("read board")
			// A finger along the lines, then a hand to the chin.
			var/list/one = list(dance_pose(ra = 108, re = 14, lean = 5, head = -4), dance_pose(ra = 128, re = 56, head = 5), dance_pose(ra = 146, re = -10, head = 5, nod = -0.3))
			var/list/two = list(dance_pose(ra = 96, re = 24, lean = 6, head = -2), dance_pose(ra = 104, re = 84, head = -5), dance_pose(ra = 130, re = -44, head = -5, nod = -0.2))
			var/list/think = list(dance_pose(ra = 46, re = 116, la = 28, le = 70, lean = -2, head = -3), dance_pose(ra = -50, re = -124, la = 24, le = -96, head = 4), dance_pose(ra = 58, re = -130, la = 40, le = -92, head = 4))
			return list(list(2.2, "out") + one, list(4, "ease") + two, list(3, "ease") + think, list(10, "line") + think)
		if ("leaf through")
			// A book or a ledger that lies open: a page turned, and read.
			var/list/P = list(dance_pose(ra = 60, re = 20, la = 46, le = 34, lean = 10, head = 12, nod = 0.6), dance_pose(ra = 44, re = -52, la = 26, le = -66, nod = 1.8), dance_pose(ra = 76, re = -60, la = 50, le = -72, nod = 0.8))
			var/list/over = list(dance_pose(ra = 48, re = 46, la = 46, le = 34, lean = 10, head = 12, nod = 0.8), dance_pose(ra = 22, re = -92, la = 26, le = -66, nod = 2), dance_pose(ra = 48, re = -92, la = 50, le = -72, nod = 0.9))
			return list(list(2, "ease") + P, list(2.4, "ease") + over, list(5, "line") + over, list(1.8, "ease") + P, list(2.4, "ease") + over, list(6, "line") + over)
		if ("warm hands")
			// Palms to the fire, rubbed together, and out again.
			var/list/out = list(dance_pose(ra = 66, re = 10, la = 60, le = 14, lean = 6, head = 4), dance_pose(ra = 22, re = -44, la = 22, le = -44, nod = 1.2), dance_pose(ra = 104, re = -44, la = 104, le = -44, nod = 0.4))
			var/list/rub = list(dance_pose(ra = 52, re = 46, la = 42, le = 58, lean = 6, head = 5), dance_pose(ra = 24, re = -92, la = 32, le = -104, nod = 1.4), dance_pose(ra = 44, re = -84, la = 52, le = -98, nod = 0.6))
			var/list/rub_back = list(dance_pose(ra = 42, re = 58, la = 52, le = 46, lean = 6, head = 5), dance_pose(ra = 32, re = -104, la = 24, le = -92, nod = 1.4), dance_pose(ra = 52, re = -98, la = 44, le = -84, nod = 0.6))
			return list(list(2.5, "ease") + out, list(5, "line") + out) + limb_swings(rub, rub_back, 3, 1.2) + list(list(2, "ease") + out, list(5, "line") + out)
		if ("stoke")
			// Prodded and turned over, leaning away from the heat.
			var/list/one = list(dance_pose(ra = 70, re = 6, la = 24, le = 60, rl = 16, rk = -26, ll = -6, lk = -20, lean = 16, head = -8), dance_pose(ra = 18, re = -30, la = 30, le = -84, rl = 14, rk = -26, ll = 14, lk = -26, nod = 2), dance_pose(ra = 98, re = -48, la = 40, le = -84, nod = 0.6))
			var/list/other = list(dance_pose(ra = 50, re = 40, la = 24, le = 60, rl = 16, rk = -26, ll = -6, lk = -20, lean = 10, head = -6), dance_pose(ra = 38, re = -72, la = 30, le = -84, rl = 14, rk = -26, ll = 14, lk = -26, nod = 1.6), dance_pose(ra = 74, re = -76, la = 40, le = -84, nod = 0.4))
			return list(list(1.8, "out") + one) + limb_swings(other, one, 2, 1.6)
		if ("peer")
			// Bent to an eyepiece, a hand on the focus.
			var/list/P = list(dance_pose(ra = 62, re = 52, la = 56, le = 56, rl = 10, rk = -14, ll = -10, lk = -8, lean = 18, head = 9), dance_pose(ra = 34, re = -108, la = 34, le = -108, nod = 2.4), dance_pose(ra = 58, re = -104, la = 58, le = -104, nod = 1.2))
			var/list/focus = list(dance_pose(ra = 56, re = 64, la = 56, le = 56, rl = 10, rk = -14, ll = -10, lk = -8, lean = 18, head = 9), dance_pose(ra = 40, re = -120, la = 34, le = -108, nod = 2.4), dance_pose(ra = 64, re = -116, la = 58, le = -104, nod = 1.2))
			return list(list(3, "ease") + P, list(4, "line") + P) + limb_swings(focus, P, 2, 1.8) + list(list(6, "line") + P)
		if ("lean in")
			// A hand on the rim and a look down into it.
			var/list/P = list(dance_pose(ra = 54, re = 14, la = 20, le = 30, rl = 8, rk = -12, ll = -14, lk = -6, lean = 22, head = 8), dance_pose(ra = 24, re = -42, la = 16, le = -30, nod = 2.8), dance_pose(ra = 92, re = -50, la = 30, le = -50, nod = 1.4))
			return list(list(2.5, "ease") + P, list(8, "line") + P)
		if ("cup hands")
			// Water scooped up in both hands and drunk.
			var/list/low = list(dance_pose(ra = 36, re = 12, la = 32, le = 14, rl = 28, rk = -44, ll = 14, lk = -38, lean = 32, head = -2), dance_pose(ra = 18, re = -42, la = 18, le = -42, rl = 18, rk = -36, ll = 18, lk = -36, nod = 3), dance_pose(ra = 70, re = -72, la = 70, le = -72, rl = 18, rk = -36, ll = 18, lk = -36, nod = 1.4))
			var/list/up = list(dance_pose(ra = 58, re = 114, la = 54, le = 116, rl = 14, rk = -22, ll = 2, lk = -18, lean = 14, head = 4), dance_pose(ra = -62, re = -116, la = -62, le = -116, nod = 1.2), dance_pose(ra = 58, re = -126, la = 58, le = -126, nod = 0.8))
			return list(list(2.4, "ease") + low, list(2, "line") + low, list(2.4, "ease") + up, list(4, "line") + up)
		if ("draw curtain")
			// Taken at the edge and swept across.
			var/list/P = list(dance_pose(ra = 118, re = 6, lean = 4), dance_pose(ra = 98, re = 50, lean = -3), dance_pose(ra = 122, re = 20, lean = 3))
			var/list/over = list(dance_pose(ra = 74, re = 58, lean = -5, head = 3), dance_pose(ra = 44, re = -118, lean = 4), dance_pose(ra = 66, re = -112, lean = -4))
			return list(list(1.8, "out") + P, list(2.6, "ease") + over, list(1.5, "line") + over)
		if ("weave")
			// The shuttle thrown from hand to hand and the beater pulled up to the cloth.
			var/list/one = list(dance_pose(ra = 66, re = 8, la = 34, le = 70, lean = 6, head = 7), dance_pose(ra = 58, re = -40, la = 24, le = -104, lean = -3, nod = 1.6), dance_pose(ra = 92, re = -36, la = 48, le = -96, lean = 3, nod = 0.6))
			var/list/other = list(dance_pose(ra = 34, re = 70, la = 66, le = 8, lean = 6, head = 7), dance_pose(ra = 24, re = -104, la = 58, le = -40, lean = 3, nod = 1.6), dance_pose(ra = 48, re = -96, la = 92, le = -36, lean = -3, nod = 0.6))
			var/list/away = list(dance_pose(ra = 78, re = 4, la = 72, le = 8, lean = 9, head = 5), dance_pose(ra = 22, re = -52, la = 22, le = -52, nod = 1.6), dance_pose(ra = 100, re = -46, la = 100, le = -46, nod = 0.4))
			var/list/home = list(dance_pose(ra = 30, re = 74, la = 26, le = 78, lean = -2, head = 7), dance_pose(ra = 38, re = -108, la = 38, le = -108, nod = 1.2), dance_pose(ra = 52, re = -96, la = 52, le = -96, nod = 0.6))
			return list(list(2.4, "ease") + one, list(1.8, "ease") + away, list(1.2, "in") + home, list(2.4, "ease") + other, list(1.8, "ease") + away, list(1.2, "in") + home)
		if ("spin thread")
			// The right hand turns the wheel, the left draws the thread out and lets it run up.
			. = list()
			for (var/i = 0 to 7)
				var/s = sin(i * 90)
				var/c = cos(i * 90)
				var/out = (1 - cos(i * 45)) / 2
				. += list(list(1.8, "line", dance_pose(ra = 68 + 10 * s, re = 24 + 14 * c, la = 56 - 50 * out, le = 36 + 34 * out, lean = 6 - 5 * out, head = 5), dance_pose(ra = 40 + 10 * s, re = -72 + 14 * c, la = 24 + 56 * out, le = -88 + 70 * out, lean = 3 * out, nod = 1.4), dance_pose(ra = 82 + 10 * s, re = -56 + 14 * c, la = 48 + 36 * out, le = -88 + 60 * out, lean = -3 * out, nod = 0.4)))
			return
		if ("slice")
			// On a board, one hand holding what is cut.
			var/list/one = list(dance_pose(ra = 74, re = 16, la = 50, le = 30, lean = 11, head = 9), dance_pose(ra = 32, re = -64, la = 28, le = -92, nod = 2), dance_pose(ra = 72, re = -66, la = 50, le = -84, nod = 0.8))
			var/list/other = list(dance_pose(ra = 56, re = 32, la = 50, le = 30, lean = 11, head = 9), dance_pose(ra = 40, re = -92, la = 28, le = -92, nod = 2), dance_pose(ra = 56, re = -86, la = 50, le = -84, nod = 0.8))
			return limb_swings(one, other, 2, 1.4)
		if ("scrape hide")
			// Long strokes down and away over a hide or a comb.
			var/list/back = list(dance_pose(ra = 34, re = 68, la = 30, le = 72, lean = 4, head = 8), dance_pose(ra = 38, re = -112, la = 38, le = -112, nod = 1.4), dance_pose(ra = 54, re = -100, la = 54, le = -100, nod = 0.6))
			var/list/out = list(dance_pose(ra = 60, re = 6, la = 56, le = 8, rl = 14, rk = -20, ll = -10, lk = -12, lean = 22, head = 4), dance_pose(ra = 20, re = -40, la = 20, le = -40, nod = 2.6), dance_pose(ra = 92, re = -54, la = 92, le = -54, nod = 0.8))
			return limb_swings(back, out, 1, 3)
		if ("sit on")
			// Sat down without being buckled in, hands on the knees. The last pose of a stance is kept (sit_at_fixture()).
			var/list/P = dance_pose(ra = 44, re = 18, la = 40, le = 20, rl = 74, rk = -72, ll = 74, lk = -72, lean = 9, head = 6)
			var/list/P_f = dance_pose(ra = 16, re = -30, la = 16, le = -30, rl = 10, ll = 10, nod = 1.2)
			for (var/k in list("r_short", "l_short"))
				P_f[k] = 4
			for (var/list/K in list(P, P_f))
				K["steady"] = 2
			return list(list(2, "ease", P, P_f))
		if ("stand at")
			// Both hands in front, legs apart.
			var/list/P = dance_pose(ra = 24, re = 38, la = 20, le = 42, rl = 4, ll = -4, lean = -2, head = 7)
			var/list/P_f = dance_pose(ra = 20, re = -100, la = 20, le = -100, rl = 5, ll = 5, nod = 1.8)
			var/list/P_n = dance_pose(ra = 22, re = -86, la = 22, le = -86, rl = 5, ll = 5, nod = 0.8)
			return list(list(2, "ease", P, P_f, P_n))
	return null
