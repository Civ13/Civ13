// Blows, blocks, hits taken and working a gun, with the arm or leg that does it
// (engine: limb_acts.dm). Every attack comes through do_attack_animation(), every
// shot through body_motion_fire(), so new weapons get a fitting blow by themselves.
// Where the limbs can't be drawn, body_motion.dm still tilts the whole body.

/mob/living/human
	/// The blow the next attack animation shows, set by whoever knows better than the weapon does.
	var/tmp/limb_blow_next = null
	/// Which fist jabs next.
	var/tmp/limb_jab_left = FALSE

/// Returns the kind of blow an item in the hand strikes.
/mob/living/human/proc/limb_blow(obj/item/I)
	if (!I || istype(I, /obj/item/weapon/grab))
		switch (a_intent)
			if (I_DISARM)
				return "shove"
			if (I_GRAB)
				return "reach"
			if (I_HELP)
				return "touch"
		return "jab"
	if (istype(I, /obj/item/weapon/shield))
		return "shield bash"
	if (istype(I, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = I
		return G.bayonet ? "bayonet" : (G.w_class >= ITEM_SIZE_LARGE ? "butt" : "chop")
	var/obj/item/weapon/material/twohanded/T = I
	var/both = istype(T) && T.wielded
	switch (I.current_attack_style())
		if (STAB)
			return both || limb_long(I) ? "thrust both" : "thrust"
		if (BASH)
			return both ? "chop both" : "chop"
	if (istype(I, /obj/item/weapon/material/spear) && !I.attack_style_options())
		return "thrust both"
	if (I.sharp && !I.edge)
		return "thrust"
	if (I.edge && I.w_class <= ITEM_SIZE_SMALL)
		return "stab"
	if (is_tool(I, TOOL_HATCHET) || istype(I, /obj/item/weapon/material/boarding_axe) || findtext("[I.type]", "axe") || !I.edge)
		return both ? "chop both" : (I.force >= 5 || I.edge ? "chop" : "tap")
	return both || limb_long(I) ? "slash both" : "slash"

/// Returns TRUE for a polearm, which takes both hands when the other is free.
/proc/limb_long(obj/item/I)
	return istype(I, /obj/item/weapon/material/spear)

/// Shows a blow at target with the limbs. Returns TRUE when they show it.
/mob/proc/limb_blow_at(atom/target)
	return FALSE

/mob/living/human/limb_blow_at(atom/target)
	var/blow = limb_blow_next || limb_blow(get_active_hand())
	limb_blow_next = null
	if (!target || target == src)
		return FALSE
	var/left = hand
	if (blow == "jab")
		// Fists take turns, unless something is in one of them.
		if (!l_hand && !r_hand)
			limb_jab_left = !limb_jab_left
			left = limb_jab_left
		else
			left = !!r_hand
	if (findtext(blow, " both") && l_hand && r_hand)
		blow = copytext(blow, 1, -5)
	return limb_act(blow, left)

/// Shows a parry against attacker: the weapon or shield comes up, the body goes back.
/mob/living/human/proc/limb_guard()
	if (istype(l_hand, /obj/item/weapon/shield) || istype(r_hand, /obj/item/weapon/shield))
		return limb_act("shield up", !istype(r_hand, /obj/item/weapon/shield))
	if (l_hand || r_hand)
		return limb_act("parry", get_active_hand() ? hand : !!l_hand)
	return limb_act("forearm", hand)

/// Shows a blow taken from attacker: the head snaps and the arms fly, unless this person is striking a blow of their own.
/mob/living/human/proc/limb_struck(atom/attacker)
	if (dance_rig && dance_rig.acting)
		return FALSE
	var/way = dance_facing(dir)
	var/from = get_dir(src, attacker)
	if (way & (EAST | WEST))
		return limb_act((from & way) || !(from & (EAST | WEST)) ? "hit front" : "hit back", FALSE)
	// The hand on the side the blow came from. Facing south, the right hand is to the west.
	return limb_act("hit front", !!(from & (way == SOUTH ? EAST : WEST)))

/// Returns the moves of a blow, a block or a hit taken.
/proc/limb_fight_moves(act)
	switch (act)
		if ("slash", "slash both")
			var/list/back = limb_point(dance_pose(ra = 128, re = 26, rl = 8, ll = -12, lean = -7, head = 4), 132)
			var/list/back_f = limb_point(dance_pose(ra = 118, re = 18, rl = 8, ll = 8, hip = -1, lean = -6), 125)
			var/list/cut = limb_point(dance_pose(ra = 88, re = 4, rl = 24, rk = -20, ll = -14, lk = -6, lean = 8, head = -4), 8)
			var/list/cut_f = limb_point(dance_pose(ra = 26, re = -44, rl = 10, rk = -12, ll = 10, lk = -12, hip = 1, lean = 5), -8)
			var/list/past = limb_point(dance_pose(ra = 34, re = 10, rl = 24, rk = -22, ll = -14, lk = -6, lean = 10, head = -5), -48)
			var/list/past_f = limb_point(dance_pose(ra = 18, re = -96, rl = 10, rk = -12, ll = 10, lk = -12, hip = 1.5, lean = 8), -72)
			if (act == "slash both")
				for (var/list/P in list(back, cut, past, back_f, cut_f, past_f))
					limb_both_hands(P, P == back_f || P == cut_f || P == past_f)
				// Drawn back over the shoulder, the other hand across the chest.
				back_f["r_arm"] = 60
				back_f["r_elbow"] = 96
				back_f["l_arm"] = 30
				back_f["l_elbow"] = -146
			else
				back["l_arm"] = 24
				cut["l_arm"] = -30
				past["l_arm"] = -36
				back_f["l_arm"] = 20
				cut_f["l_arm"] = 34
				past_f["l_arm"] = 30
			// Going away from the viewer it is swung from up at the side to across the far side.
			var/list/back_n = back_f.Copy()
			back_n["r_angle"] = 52
			var/list/cut_n = cut_f.Copy()
			cut_n["r_arm"] = 124
			cut_n["r_elbow"] = -10
			return list(list(1, "out", back, back_f, back_n), list(1, "in", cut, cut_f, cut_n), list(1, "out", past, past_f), list(1, "line", past, past_f))
		if ("chop", "chop both", "tap")
			var/small = act == "tap"
			var/list/up = limb_point(dance_pose(ra = small ? 120 : 160, re = 14, rl = 6, ll = -10, lean = small ? -3 : -9, head = 5), 118)
			var/list/up_f = limb_point(dance_pose(ra = small ? 110 : 152, re = 8, lean = -3, nod = -0.5), 165)
			var/list/down = limb_point(dance_pose(ra = 74, re = 6, rl = 26, rk = -30, ll = -14, lk = -14, lean = small ? 5 : 13, head = -4), -14)
			var/list/down_f = limb_point(dance_pose(ra = 24, re = -40, rl = 14, rk = -24, ll = 14, lk = -24, lean = 2, nod = 1.5), 4)
			if (act == "chop both")
				for (var/list/P in list(up, down, up_f, down_f))
					limb_both_hands(P, P == up_f || P == down_f)
			else
				up["l_arm"] = 26
				down["l_arm"] = -24
				up_f["l_arm"] = 16
				down_f["l_arm"] = 26
			// Behind the back the weapon goes up the screen, not down it.
			var/list/up_n = up_f.Copy()
			up_n["r_angle"] = 24
			var/list/down_n = down_f.Copy()
			down_n["r_arm"] = 112
			down_n["r_elbow"] = -34
			if (act == "chop both")
				down_n["l_arm"] = 112
				down_n["l_elbow"] = -34
			return list(list(1, "out", up, up_f, up_n), list(1, "in", down, down_f, down_n), list(1.5, "line", down, down_f, down_n))
		if ("thrust", "thrust both", "stab", "bayonet")
			var/list/drawn = limb_point(dance_pose(ra = -34, re = 104, la = 40, le = 40, rl = 14, rk = -18, ll = -18, lk = -10, lean = -4), 2)
			var/list/drawn_f = limb_point(dance_pose(ra = 34, re = -34, la = 24, le = -40, rl = 10, rk = -14, ll = 10, lk = -14, lean = -3), 8)
			var/list/home = limb_point(dance_pose(ra = 82, re = 8, la = -30, le = 20, rl = 34, rk = -30, ll = -24, lk = -4, lean = 11, head = -5), 0)
			var/list/home_f = limb_point(dance_pose(ra = 14, re = -22, la = 28, le = -20, rl = 14, rk = -22, ll = 12, lk = -20, lean = 2, nod = 1), 0)
			var/list/home_n = limb_point(dance_pose(ra = 150, re = -16, la = 28, le = -20, rl = 14, rk = -22, ll = 12, lk = -20, lean = 2, nod = -1), 0)
			if (act == "thrust both" || act == "bayonet")
				for (var/list/P in list(drawn, home, drawn_f, home_f, home_n))
					limb_both_hands(P, P != drawn && P != home)
				drawn["l_arm"] = 36
				drawn["l_elbow"] = 44
			else if (act == "stab")
				// Overhand and short.
				drawn = limb_point(dance_pose(ra = 122, re = 40, la = 40, le = 40, rl = 8, ll = -12, lean = -5), 30)
				home = limb_point(dance_pose(ra = 70, re = 20, la = -20, le = 20, rl = 26, rk = -24, ll = -16, lean = 11), -20)
			return list(list(1, "out", drawn, drawn_f), list(1, "in", home, home_f, home_n), list(1.5, "line", home, home_f, home_n))
		if ("butt")
			var/list/drawn = limb_point(dance_pose(ra = 20, re = 84, la = 60, le = 50, rl = 10, ll = -14, lean = -5), 40)
			var/list/drawn_f = limb_point(dance_pose(ra = 40, re = -70, la = 40, le = -70, lean = -5), 60)
			var/list/home = limb_point(dance_pose(ra = 86, re = 4, la = 70, le = 60, rl = 28, rk = -26, ll = -18, lean = 11), 96)
			var/list/home_f = limb_point(dance_pose(ra = 20, re = -30, la = 34, le = -80, rl = 12, rk = -20, ll = 12, lk = -20, lean = 5, nod = 1), 120)
			return list(list(1, "out", drawn, drawn_f), list(1, "in", home, home_f), list(1.5, "line", home, home_f))
		if ("jab")
			var/list/guard = dance_pose(ra = 34, re = 106, la = 52, le = 84, rl = 12, rk = -18, ll = -16, lk = -12, lean = 2)
			var/list/guard_f = dance_pose(ra = 26, re = -120, la = 26, le = -120, rl = 9, rk = -14, ll = 9, lk = -14)
			var/list/hit = dance_pose(ra = 94, re = 0, la = 44, le = 96, rl = 26, rk = -26, ll = -20, lk = -6, lean = 9, head = -4)
			var/list/hit_f = dance_pose(ra = 34, re = -62, la = 28, le = -124, rl = 12, rk = -20, ll = 9, lk = -14, hip = 1, lean = 6, nod = 1)
			var/list/hit_n = dance_pose(ra = 158, re = -8, la = 28, le = -124, rl = 12, rk = -20, ll = 9, lk = -14, hip = 1, lean = 6, nod = -1)
			// An arm thrown out straight is drawn a little longer, or it barely clears the face.
			hit["r_ashort"] = -3
			hit_f["r_ashort"] = -3
			hit_n["r_ashort"] = -2
			return list(list(0.5, "out", guard, guard_f), list(1, "out", hit, hit_f, hit_n), list(0.5, "line", hit, hit_f, hit_n), list(1.5, "ease", guard, guard_f))
		if ("kick", "stomp")
			var/list/cocked = dance_pose(ra = 40, re = 70, la = -20, le = 50, rl = 74, rk = -88, ll = -4, lk = -8, lean = -8, head = 6)
			// From the front the knee comes up at the viewer, then the boot does.
			var/list/cocked_f = dance_pose(ra = 34, re = -60, la = 40, le = -40, rl = 4, hip = 1, lean = 3)
			var/list/out = dance_pose(ra = -26, re = 50, la = 52, le = 40, rl = 92, rk = -4, ll = -10, lk = -8, lean = -18, head = 14)
			var/list/out_f = dance_pose(ra = 48, re = -40, la = 52, le = -30, rl = 6, hip = 1.5, lean = 5, nod = -1)
			if (act == "stomp")
				out = dance_pose(ra = 20, re = 50, la = -20, le = 50, rl = 34, rk = -28, ll = -4, lk = -14, lean = 8, nod = 1)
				out_f = dance_pose(ra = 44, re = -40, la = 44, le = -40, rl = 10, rk = -6, ll = 8, lk = -14, lean = 3, nod = 2)
			else
				out_f["r_lift"] = 8
				out_f["r_short"] = -3
			cocked_f["r_lift"] = 4
			// Seen from behind it goes away and gets smaller.
			var/list/out_n = out_f.Copy()
			if (act == "kick")
				out_n["r_lift"] = 1.5
				out_n["r_short"] = 4
			for (var/list/P in list(cocked, cocked_f, out, out_f, out_n))
				P["steady"] = 1
			return list(list(1, "out", cocked, cocked_f), list(1, "in", out, out_f, out_n), list(1.5, "line", out, out_f, out_n), list(1.5, "ease", cocked, cocked_f))
		if ("shove", "reach", "touch")
			var/list/back = dance_pose(ra = 24, re = 100, la = 30, le = 96, rl = 10, rk = -14, ll = -12, lk = -8, lean = -5)
			var/list/back_f = dance_pose(ra = 34, re = -110, la = 34, le = -110, nod = 0.5)
			var/list/out = dance_pose(ra = 90, re = 4, la = 84, le = 6, rl = 28, rk = -28, ll = -22, lk = -6, lean = 12, head = -4)
			// Arms held out at the viewer are short, with the hands before the chest.
			var/list/out_f = dance_pose(ra = 44, re = -70, la = 44, le = -70, rl = 14, rk = -24, ll = 10, lk = -18, nod = 1.5)
			out_f["r_ashort"] = 4
			out_f["l_ashort"] = 4
			var/list/out_n = dance_pose(ra = 156, re = -6, la = 156, le = -6, rl = 14, rk = -24, ll = 10, lk = -18, nod = -0.5)
			if (act == "touch")
				out = dance_pose(ra = 78, re = 8, lean = 5)
				out_f = dance_pose(ra = 44, re = -70, nod = 0.5)
				out_f["r_ashort"] = 4
				out_n = dance_pose(ra = 140, re = -10, nod = -0.5)
				back = dance_pose(ra = 30, re = 50)
				back_f = dance_pose(ra = 24, re = -60)
			else if (act == "reach")
				out["r_elbow"] = 34
				out["l_elbow"] = 40
			else
				for (var/list/P in list(out, out_n))
					P["r_ashort"] = -3
					P["l_ashort"] = -3
			return list(list(1, "out", back, back_f), list(1, "in", out, out_f, out_n), list(2, "line", out, out_f, out_n))
		if ("bite")
			var/list/back = dance_pose(ra = 60, re = 40, la = 56, le = 44, lean = -8, head = -14, nod = -1)
			var/list/back_f = dance_pose(ra = 40, re = -50, la = 40, le = -50, nod = -2)
			var/list/snap = dance_pose(ra = 74, re = 30, la = 70, le = 34, rl = 20, rk = -22, ll = -16, lean = 16, head = 18, nod = 1)
			var/list/snap_f = dance_pose(ra = 26, re = -30, la = 26, le = -30, rl = 10, rk = -18, ll = 10, lk = -18, nod = 3)
			return list(list(1, "out", back, back_f), list(1, "in", snap, snap_f), list(1.5, "line", snap, snap_f))
		if ("tackle")
			var/list/dive = dance_pose(ra = 96, re = 6, la = 104, le = 4, rl = -30, rk = -20, ll = 30, lk = -60, lean = 34, head = -14)
			var/list/dive_f = dance_pose(ra = 60, re = -10, la = 60, le = -10, rl = 18, rk = -40, ll = 8, lk = -30, nod = 3)
			var/list/dive_n = dance_pose(ra = 150, re = -10, la = 150, le = -10, rl = 18, rk = -40, ll = 8, lk = -30, nod = -1)
			return list(list(1, "in", dive, dive_f, dive_n), list(4, "line", dive, dive_f, dive_n))
		if ("shield bash", "shield up")
			var/up = act == "shield up"
			var/list/back = dance_pose(ra = 30, re = 90, la = -10, le = 60, rl = 10, rk = -14, ll = -14, lk = -8, lean = -4)
			var/list/back_f = dance_pose(ra = 24, re = -80, la = 20, le = -40)
			var/list/out = dance_pose(ra = up ? 74 : 86, re = up ? 50 : 10, la = -24, le = 60, rl = 22, rk = -30, ll = -20, lk = -16, lean = up ? -6 : 12, head = up ? 6 : -3)
			var/list/out_f = dance_pose(ra = 34, re = -100, la = 30, le = -20, rl = 12, rk = -22, ll = 12, lk = -22, nod = 1.5)
			if (up)
				return list(list(1, "out", out, out_f), list(2, "line", out, out_f))
			out_f["r_ashort"] = -1
			return list(list(1, "out", back, back_f), list(1, "in", out, out_f), list(1.5, "line", out, out_f))
		if ("parry", "forearm")
			var/list/up = dance_pose(ra = 84, re = 40, la = -14, le = 50, rl = 16, rk = -20, ll = -22, lk = -14, lean = -8, head = 4)
			var/list/up_f = dance_pose(ra = 60, re = -96, la = 30, le = -30, rl = 10, rk = -18, ll = 12, lk = -18, lean = 4, nod = 0.5)
			if (act == "parry")
				limb_point(up, 78)
				limb_point(up_f, -110)
			var/list/up_n = up_f.Copy()
			up_n["r_angle"] = -70
			return list(list(1, "out", up, up_f, up_n), list(2, "line", up, up_f, up_n))
		if ("slip")
			var/list/P = dance_pose(ra = 40, re = 100, la = 46, le = 90, rl = 14, rk = -34, ll = -14, lk = -26, lean = -14, head = -6, nod = 1)
			var/list/P_f = dance_pose(ra = 28, re = -116, la = 28, le = -116, rl = 18, rk = -34, ll = 4, lk = -20, hip = 3, lean = 14, head = -8)
			return list(list(1, "out", P, P_f), list(1.5, "line", P, P_f))
		if ("sprawl")
			var/list/P = dance_pose(ra = 74, re = 14, la = 70, le = 18, rl = -32, rk = -30, ll = 34, lk = -64, lean = 22, head = -12)
			var/list/P_f = dance_pose(ra = 44, re = -30, la = 44, le = -30, rl = 34, rk = -50, ll = 34, lk = -50, nod = 2)
			return list(list(1, "out", P, P_f), list(2, "line", P, P_f))
		if ("hit front")
			var/list/P = dance_pose(ra = 40, re = -10, la = 26, le = 10, rl = 10, rk = -14, ll = -10, lk = -10, lean = -9, head = -20)
			var/list/P_f = dance_pose(ra = 40, re = 20, la = 18, le = -10, rl = 6, rk = -14, ll = 10, lk = -12, hip = 1.5, lean = 8, head = 16)
			return list(list(1, "out", P, P_f), list(1, "line", P, P_f))
		if ("hit back")
			var/list/P = dance_pose(ra = -36, re = 20, la = -20, le = 20, rl = 14, rk = -20, ll = -10, lk = -16, lean = 11, head = -22)
			return list(list(1, "out", P, P), list(1, "line", P, P))
		if ("grip")
			// Holding on to someone.
			var/list/P = dance_pose(ra = 80, re = 16, la = 74, le = 20, rl = 14, rk = -16, ll = -14, lk = -8, lean = 6)
			var/list/P_f = dance_pose(ra = 40, re = -84, la = 40, le = -84, rl = 8, rk = -12, ll = 8, lk = -12, nod = 1)
			P_f["r_ashort"] = 3
			P_f["l_ashort"] = 3
			var/list/P_n = dance_pose(ra = 146, re = -14, la = 146, le = -14, rl = 8, rk = -12, ll = 8, lk = -12)
			return list(list(2, "out", P, P_f, P_n))
		if ("shoulder")
			// Someone slung over the shoulders, an arm and a leg held in front.
			var/list/P = dance_pose(ra = 62, re = 104, la = 48, le = 112, rl = 8, rk = -12, ll = -8, lk = -8, lean = 9, head = -5)
			var/list/P_f = dance_pose(ra = 56, re = 112, la = 56, le = 112, rl = 8, rk = -12, ll = 8, lk = -12, nod = 1)
			return list(list(3, "out", P, P_f))
		if ("choke")
			var/list/P = dance_pose(ra = 98, re = 14, la = 92, le = 18, rl = 18, rk = -20, ll = -18, lk = -8, lean = 8, head = -4)
			var/list/P_f = dance_pose(ra = 64, re = -140, la = 64, le = -140, rl = 10, rk = -16, ll = 10, lk = -16, nod = 1)
			P_f["r_ashort"] = 2
			P_f["l_ashort"] = 2
			var/list/P_n = dance_pose(ra = 158, re = -10, la = 158, le = -10, rl = 10, rk = -16, ll = 10, lk = -16)
			return list(list(2, "out", P, P_f, P_n))
	return null

/// Puts the left hand on what the right hand holds, a little behind it.
/proc/limb_both_hands(list/P, front)
	if (!front)
		P["l_arm"] = P["r_arm"] - 14
		P["l_elbow"] = P["r_elbow"] + 18
		return
	// From the front the hands meet over the middle.
	if (P["r_arm"] > 90)
		// Over the head.
		P["r_arm"] = 156
		P["l_arm"] = 156
		P["r_elbow"] = 72
		P["l_elbow"] = 72
		return
	P["l_arm"] = max(24, P["r_arm"])
	P["l_elbow"] = -84
	P["r_elbow"] = min(P["r_elbow"], -56)

// GUNS

/// Returns the name of the way a gun is held to fire: "level" long guns, "pistol", "two pistols", "low" for heavy ones, "bow".
/proc/limb_gun_hold(obj/item/I, hands_full)
	if (istype(I, /obj/item/weapon/gun/projectile/bow))
		return istype(I, /obj/item/weapon/gun/projectile/bow/sling) ? "sling" : "bow drawn"
	if (istype(I, /obj/item/weapon/gun/launcher) && I.w_class >= ITEM_SIZE_LARGE)
		return "tube"
	var/obj/item/weapon/gun/G = I
	if (!istype(G) || G.gtype == "pistol" || G.gtype == "revolver" || G.w_class <= ITEM_SIZE_SMALL || istype(G, /obj/item/weapon/gun/projectile/revolver))
		return hands_full ? "pistol" : "pistol both"
	return hands_full ? "pistol" : "level"

/// Raises a gun and kicks it back for a shot, and leaves it up for a moment. Returns TRUE when the limbs show it.
/mob/living/human/proc/limb_fired(obj/item/weapon/gun/G)
	if (l_hand != G && r_hand != G)
		return FALSE
	var/hold = limb_gun_hold(G, !!(l_hand && r_hand))
	if (hold != "sling" && !limb_hold("aim", G, 18))
		return FALSE
	return limb_act("[hold] shot", l_hand == G)

/// Shows a gun being worked: "bolt", "pump", "cock", "magazine", "round" or "look". Returns TRUE when it plays.
/mob/living/human/proc/limb_work_gun(how, obj/item/weapon/gun/G)
	if (l_hand != G && r_hand != G)
		return FALSE
	// Loading ends with the action being worked; the hand on its way to the belt is not called back for it.
	if (how == "cock" && dance_rig && dance_rig.acting)
		return FALSE
	return limb_act(how, l_hand == G)

/// Returns the moves of holding, firing or working a gun.
/proc/limb_gun_moves(act)
	var/list/level = limb_point(dance_pose(ra = 46, re = 66, la = 84, le = 6, rl = 12, rk = -10, ll = -12, lk = -4, lean = 3, head = 4, nod = 0.5), 0)
	// At the viewer: the butt in the shoulder and the barrel nearly end on.
	var/list/level_f = limb_point(dance_pose(ra = 45, re = -145, la = 10, le = -85, rl = 7, rk = -8, ll = 7, lk = -8, head = -5, nod = 1), -8)
	var/list/level_n = limb_point(dance_pose(ra = 52, re = -118, la = 14, le = -90, rl = 7, rk = -8, ll = 7, lk = -8, head = -4), 0)
	switch (act)
		if ("level")
			return list(list(2, "out", level, level_f, level_n))
		if ("level shot")
			var/list/kick = limb_point(dance_pose(ra = 34, re = 84, la = 78, le = 20, rl = 12, rk = -10, ll = -14, lk = -4, lean = -4, head = -3), 9)
			var/list/kick_f = limb_point(dance_pose(ra = 52, re = -164, la = 14, le = -98, rl = 7, rk = -8, ll = 7, lk = -8, lean = -3, head = -5, nod = -0.5), 4)
			var/list/kick_n = limb_point(dance_pose(ra = 58, re = -138, la = 18, le = -100, rl = 7, rk = -8, ll = 7, lk = -8, nod = -1), 5)
			return list(list(0.6, "line", kick, kick_f, kick_n), list(1.6, "ease", level, level_f, level_n))
		if ("tube", "tube shot")
			// Over the shoulder, both hands under it.
			var/list/P = limb_point(dance_pose(ra = 70, re = 80, la = 84, le = 40, rl = 16, rk = -20, ll = -16, lk = -12, head = 3), 0)
			var/list/P_f = limb_point(dance_pose(ra = 20, re = -130, la = 0, le = -120, rl = 10, rk = -16, ll = 10, lk = -16, nod = 0.5), 0)
			if (act == "tube")
				return list(list(3, "out", P, P_f))
			var/list/kick = limb_point(dance_pose(ra = 60, re = 92, la = 74, le = 52, rl = 16, rk = -20, ll = -18, lk = -12, lean = -5), 6)
			return list(list(1, "line", kick, P_f), list(3, "ease", P, P_f))
		if ("pistol", "pistol both")
			var/list/P = limb_point(dance_pose(ra = 88, re = 2, la = 6, rl = 8, ll = -10, lean = 1), 0)
			var/list/P_f = limb_point(dance_pose(ra = 40, re = -62, la = 6, rl = 5, ll = 5, nod = 0.5), 0)
			var/list/P_n = limb_point(dance_pose(ra = 156, re = -10, la = 6, rl = 5, ll = 5), 0)
			P["r_ashort"] = -2
			P_f["r_ashort"] = 4
			P_n["r_ashort"] = 3
			if (act == "pistol both")
				P["l_ashort"] = -1
				P["l_arm"] = 80
				P["l_elbow"] = 10
				P_f["r_arm"] = 24
				P_f["r_elbow"] = -118
				P_f["l_arm"] = 24
				P_f["l_elbow"] = -112
				P_n["l_arm"] = -10
				P_n["l_elbow"] = -60
			return list(list(1.5, "out", P, P_f, P_n))
		if ("pistol shot", "pistol both shot")
			var/list/steady = limb_gun_moves(copytext(act, 1, -5))
			var/list/last = steady[1]
			var/list/kicked = list()
			for (var/i = 3 to 5)
				var/list/K = last[i]
				K = K.Copy()
				K["r_arm"] += i == 3 ? 12 : -4
				K["r_elbow"] += i == 3 ? 12 : -14
				if (act == "pistol both shot")
					K["l_arm"] += i == 3 ? 12 : -4
					K["l_elbow"] += i == 3 ? 12 : -10
				K["r_angle"] = 32
				K["lean"] -= 2
				kicked += list(K)
			return list(list(0.6, "line", kicked[1], kicked[2], kicked[3]), list(1.6, "ease", last[3], last[4], last[5]))
		if ("bow drawn")
			var/list/P = dance_pose(ra = 90, re = 0, la = 66, le = 112, rl = 14, ll = -16, lean = -2, head = 2)
			// From the front the bow is upright before the chest, edge on, and the string hand at the cheek.
			var/list/P_f = dance_pose(ra = 12, re = -34, la = 95, le = -205, rl = 8, ll = 8, head = -3)
			P_f["r_ashort"] = 3.5
			P["r_aim"] = 1
			P["r_angle"] = 90
			P_f["r_aim"] = 1
			P_f["r_angle"] = 180
			P["r_ashort"] = -3
			var/list/P_n = P_f.Copy()
			P_n["r_arm"] = 124
			P_n["r_elbow"] = -20
			P_n["r_angle"] = 0
			return list(list(3, "out", P, P_f, P_n))
		if ("bow drawn shot")
			// The string hand flies back past the ear and opens.
			var/list/P = limb_point(dance_pose(ra = 88, re = 2, la = 10, le = 150, rl = 14, ll = -16, lean = -5, head = 2), 84)
			var/list/P_f = limb_point(dance_pose(ra = 12, re = -34, la = 100, le = -120, rl = 8, ll = 8, head = -3), 176)
			var/list/down = limb_point(dance_pose(ra = 72, re = 8, la = 6, le = 30, rl = 10, ll = -10), 84)
			var/list/down_f = limb_point(dance_pose(ra = 16, re = -20, la = 20, le = -30, rl = 6, ll = 6), 170)
			P["r_ashort"] = -3
			P_f["r_ashort"] = 3.5
			var/list/P_n = P_f.Copy()
			P_n["r_arm"] = 124
			P_n["r_elbow"] = -20
			P_n["r_angle"] = 4
			var/list/down_n = down_f.Copy()
			down_n["r_arm"] = 60
			down_n["r_angle"] = 10
			return list(list(0.6, "line", P, P_f, P_n), list(4, "line", P, P_f, P_n), list(3, "ease", down, down_f, down_n))
		if ("sling", "sling shot")
			var/list/P = limb_point(dance_pose(ra = 150, re = 20, la = 60, le = 10, rl = 10, ll = -12, lean = -5), 100)
			var/list/P_f = limb_point(dance_pose(ra = 150, re = 10, la = 40, le = -20, rl = 8, ll = 8), 170)
			var/list/P_n = P_f.Copy()
			P_n["r_angle"] = 10
			if (act == "sling")
				return list(list(2, "out", P, P_f, P_n))
			// Twice round overhead, then let go.
			var/list/loose = limb_point(dance_pose(ra = 92, re = 0, la = -20, le = 20, rl = 20, rk = -16, ll = -16, lean = 9), 0)
			var/list/loose_f = limb_point(dance_pose(ra = 24, re = -40, la = 34, rl = 10, rk = -12, ll = 10, lk = -12, nod = 1), 0)
			var/list/round = P.Copy()
			var/list/round_f = P_f.Copy()
			var/list/round_n = P_n.Copy()
			round["r_angle"] = 280
			round_f["r_angle"] = 350
			round_n["r_angle"] = 190
			return list(list(0.6, "line", P, P_f, P_n), list(1, "line", round, round_f, round_n), list(1, "in", loose, loose_f), list(3, "line", loose, loose_f))
		if ("bolt", "pump", "cock", "lever")
			// The other hand leaves the fore-end for the bolt and comes back; a pump slides along under the barrel.
			// From the front the muzzle is across the body, over the other hand.
			var/list/low = limb_point(dance_pose(ra = 24, re = 76, la = 62, le = 24, head = 6, nod = 1), 14)
			var/list/low_f = limb_point(dance_pose(ra = 4, re = -80, la = -6, le = -70, nod = 2), -50)
			var/list/back = low.Copy()
			var/list/back_f = low_f.Copy()
			back["l_arm"] = 24
			back["l_elbow"] = act == "pump" ? 66 : 96
			back["r_angle"] = act == "pump" ? 20 : 24
			back_f["l_arm"] = act == "pump" ? 6 : 20
			back_f["l_elbow"] = act == "pump" ? -96 : -118
			back_f["r_angle"] = -58
			return list(list(1.5, "out", low, low_f), list(1.2, "in", back, back_f), list(0.6, "line", back, back_f), list(1.2, "in", low, low_f), list(1, "line", low, low_f))
		if ("magazine", "round")
			// Down to the belt, up under the gun, and a push home.
			var/list/tilt = limb_point(dance_pose(ra = 30, re = 78, la = 2, le = 24, rl = 5, head = 8, nod = 1.5), 34)
			var/list/tilt_f = limb_point(dance_pose(ra = 8, re = -84, la = 14, le = -20, nod = 2), -60)
			var/list/up = limb_point(dance_pose(ra = 30, re = 78, la = 30, le = 66, head = 8, nod = 1.5), 34)
			var/list/up_f = limb_point(dance_pose(ra = 8, re = -84, la = -4, le = -86, nod = 2), -60)
			var/list/push = limb_point(dance_pose(ra = 34, re = 80, la = 40, le = 74, head = 8, nod = 1), 30)
			var/list/push_f = limb_point(dance_pose(ra = 8, re = -90, la = -2, le = -106, nod = 1.5), -56)
			return list(list(2, "ease", tilt, tilt_f), list(1, "line", tilt, tilt_f), list(2, "ease", up, up_f), list(0.8, "in", push, push_f), list(1.5, "line", push, push_f))
		if ("grenade")
			// The other hand pulls the pin and flicks away.
			var/list/hold = dance_pose(ra = 40, re = 84, la = 44, le = 80, head = 8, nod = 1)
			var/list/hold_f = dance_pose(ra = 28, re = -100, la = 28, le = -100, nod = 2)
			var/list/pull = dance_pose(ra = 44, re = 80, la = -10, le = 60, head = 4, nod = 0.5)
			var/list/pull_f = dance_pose(ra = 28, re = -100, la = 64, le = -30, nod = 1)
			return list(list(2, "ease", hold, hold_f), list(1, "line", hold, hold_f), list(1, "in", pull, pull_f), list(3, "line", pull, pull_f))
	return null
