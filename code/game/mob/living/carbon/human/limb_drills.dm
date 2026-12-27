// Exercise, the forms of the martial schools, and serving a gun: timed work with
// movements of its own (limb_work.dm). Written as acts are, for the right hand,
// side on and from the front (core: limb_moves.dm). The code that waits names the kind
// with limb_work_as().

/// Returns TRUE for work done lying along the ground, which can only be seen side on.
/proc/limb_floor_work(kind)
	return kind == "push-ups" || kind == "sit-ups"

/// Returns moves with the left hand doing what the right one did.
/proc/limb_left_moves(list/moves)
	. = list()
	if (!moves)
		return
	for (var/list/move in moves)
		var/list/other = list(move[1], move[2], limb_pose_other_hand(move[3]))
		if (move.len > 3)
			other += list(limb_pose_mirrored(move[4]))
		if (move.len > 4)
			other += list(limb_pose_mirrored(move[5]))
		. += list(other)

/// Returns the acts one round of a school's forms is made of. A name that ends in " left" is done with the left hand.
/proc/limb_form_acts(school)
	switch (school)
		if ("grappling")
			return list("grip", "sprawl", "grip", "tackle")
		if ("pankration")
			return list("jab left", "kick", "grip", "jab", "stomp")
		if ("shaolin")
			return list("forearm left", "jab", "kick", "forearm", "jab left", "stomp")
		if ("wing_chun")
			return list("jab left", "jab", "jab left", "jab", "forearm", "shove")
		if ("hard_hand")
			return list("forearm", "jab", "forearm left", "jab left", "stomp")
		if ("savate")
			return list("kick", "jab left", "kick", "slip", "kick")
		if ("judo")
			return list("grip", "shove", "sprawl", "grip", "tackle")
		if ("combatives", "krav_maga")
			return list("forearm left", "jab", "kick", "shove", "stomp")
		if ("bjj")
			return list("sprawl", "grip", "sprawl", "tackle")
		if ("mma")
			return list("jab left", "jab", "kick", "sprawl", "jab")
		if ("spear")
			return list("thrust both", "parry", "thrust both", "slash both")
		if ("shield_sword")
			return list("shield up left", "thrust", "slash", "shield bash left")
		if ("longsword")
			return list("slash both", "parry", "chop both", "thrust both")
		if ("fencing")
			return list("thrust", "parry", "thrust", "slip", "slash")
		if ("bayonet")
			return list("bayonet", "butt", "bayonet", "parry")
		if ("knife")
			return list("stab", "slash", "slip", "stab")
		if ("archery")
			return list("bow drawn", "bow drawn shot")
	return list("jab left", "jab", "slip", "jab left", "jab", "forearm")

/// Returns one round of a kind of exercise, form or gun drill, or null when there is no such kind.
/proc/limb_drill_moves(act)
	if (findtext(act, "forms ") == 1)
		var/school = copytext(act, 7)
		var/armed = (school in list("spear", "shield_sword", "longsword", "fencing", "bayonet", "knife", "archery"))
		// On guard between blows: fists by the chin, or the weapon ahead.
		var/list/guard = dance_pose(ra = armed ? 44 : 40, re = armed ? 50 : 104, la = armed ? 24 : 58, le = armed ? 60 : 84, rl = 18, rk = -20, ll = -16, lk = -14, lean = 3)
		var/list/guard_f = dance_pose(ra = armed ? 30 : 26, re = armed ? -70 : -138, la = armed ? 24 : 26, le = armed ? -80 : -138, rl = 10, rk = -14, ll = 10, lk = -14, nod = 0.8)
		. = list()
		for (var/name in limb_form_acts(school))
			var/left = dd_hassuffix(name, " left")
			var/list/moves = limb_fight_moves(left ? copytext(name, 1, -5) : name) || limb_shoot_moves(name)
			. += left ? limb_left_moves(moves) : moves
			. += list(list(2, "ease", guard, guard_f), list(3, "line", guard, guard_f))
		return
	switch (act)
		if ("push-ups")
			// The body is one straight board on its toes; only the arms bend.
			var/list/high = dance_pose(ra = 64, re = 0, la = 60, le = 4, head = -10)
			high["spin"] = 63
			var/list/low = dance_pose(ra = 12, re = 92, la = 8, le = 96, head = -10)
			low["spin"] = 82
			return list(list(8, "ease", low, low), list(1, "line", low, low), list(8, "ease", high, high), list(3, "line", high, high))
		if ("sit-ups")
			// On the back, knees up, hands at the ears.
			var/list/flat = dance_pose(ra = 150, re = 100, la = 146, le = 104, rl = 52, rk = -96, ll = 48, lk = -94)
			flat["spin"] = -88
			var/list/up = dance_pose(ra = 140, re = 104, la = 136, le = 108, rl = 52, rk = -96, ll = 48, lk = -94, lean = 72, head = 8)
			up["spin"] = -88
			return list(list(8, "ease", up, up), list(2, "line", up, up), list(8, "ease", flat, flat), list(2, "line", flat, flat))
		if ("skip")
			// A small hop for every turn of the rope, the wrists doing the work.
			var/list/down = dance_pose(ra = 20, re = 58, la = 16, le = 62, rl = 12, rk = -24, ll = 10, lk = -22)
			var/list/down_f = dance_pose(ra = 34, re = 14, la = 34, le = 14, rl = 8, rk = -16, ll = 8, lk = -16)
			var/list/air = dance_pose(ra = 30, re = 44, la = 26, le = 48, rl = 4, rk = -10, ll = 2, lk = -10, hop = 4)
			var/list/air_f = dance_pose(ra = 40, re = 34, la = 40, le = 34, rl = 3, rk = -8, ll = 3, lk = -8, hop = 4)
			return list(list(1.5, "out", air, air_f), list(1.5, "in", down, down_f), list(2, "line", down, down_f))
		if ("heave", "heave one", "hold up", "hold up one")
			// From the shoulders to straight arms overhead, held there, and down again.
			var/one = findtext(act, " one")
			var/list/low = dance_pose(ra = 34, re = 116, la = one ? 10 : 34, le = one ? 10 : 116, rl = 14, rk = -26, ll = -8, lk = -18)
			var/list/low_f = dance_pose(ra = 54, re = 126, la = one ? 16 : 54, le = one ? -30 : 126, rl = 12, rk = -20, ll = 12, lk = -20, nod = 0.6)
			var/list/high = dance_pose(ra = 174, re = 2, la = one ? -14 : 174, le = one ? 10 : 2, lean = -2)
			var/list/high_f = dance_pose(ra = 158, re = 20, la = one ? 26 : 158, le = one ? -10 : 20)
			if (findtext(act, "heave"))
				return list(list(3, "ease", low, low_f), list(5, "out", high, high_f), list(20, "line", high, high_f))
			return list(list(7, "line", high, high_f), list(5, "ease", low, low_f), list(20, "line", low, low_f))
		if ("shell")
			// Up from the hip, home into the breech with the weight behind it.
			var/list/held = dance_pose(ra = 34, re = 62, la = 30, le = 66, rl = 14, rk = -20, ll = -10, lk = -12, lean = 4)
			var/list/held_f = dance_pose(ra = 24, re = -96, la = 24, le = -96, rl = 10, rk = -14, ll = 10, lk = -14, nod = 1)
			var/list/home = dance_pose(ra = 84, re = 6, la = 78, le = 10, rl = 28, rk = -24, ll = -20, lk = -8, lean = 18, head = -8)
			var/list/home_f = dance_pose(ra = 20, re = -46, la = 20, le = -46, rl = 14, rk = -22, ll = 14, lk = -22, nod = 2.5)
			var/list/home_n = dance_pose(ra = 128, re = -30, la = 128, le = -30, rl = 14, rk = -22, ll = 14, lk = -22)
			return list(list(5, "ease", held, held_f), list(4, "line", held, held_f), list(4, "in", home, home_f, home_n), list(6, "line", home, home_f, home_n))
		if ("drop shell")
			// Held over the muzzle, the head turned away.
			var/list/over = dance_pose(ra = 112, re = 14, la = 104, le = 20, rl = 18, rk = -20, ll = -12, lk = -12, lean = 6, head = 8)
			var/list/over_f = dance_pose(ra = 60, re = -128, la = 60, le = -128, rl = 10, rk = -14, ll = 10, lk = -14, head = 9)
			return list(list(6, "ease", over, over_f), list(40, "line", over, over_f))
	return null
