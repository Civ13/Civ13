// Dances for someone who does not face south (dancing.dm). The steps are written
// for a dancer who faces the viewer. Whoever faces another way does them that way
// round: every turn is counted from their own front, a step to the side goes to
// their own side, and a pose drawn for one view is redrawn for the view it is now
// seen from, because the numbers of a pose mean sideways from the front and
// forwards from the side.

/// Returns the dances whose steps already go by the way the dancer faces, or that must be read from the front.
/proc/dance_own_way()
	return list("strut", "conga", "march", "bow", "row", "waddle", "nervous step", "saddle bounce", "seat bop", "saddle bop", "seat wave", "seat sway",
		"stretch", "sip", "stroll", "panic run", "lean back", "shrug", "point and shout", "give up", "hammock swing", "hammock sip",
		"letter i", "letter d", "letter g", "letter a", "letter f", "spin north", "spin east", "spin south", "spin west") + dance_rave_names() + dance_hit_names()

/// Returns the dances done side on, whose poses are drawn for that view.
/proc/dance_side_on()
	return list("charleston", "running man", "shuffle", "moonwalk", "tomb walk", "swim", "tango", "swing", "high five")

/// Returns the dances that only read from the side: whoever faces east or west does them along the way they face.
/proc/dance_lengthways()
	return list("worm", "superman", "knee slide", "backflip")

/// Returns the dances that turn all the way round, with poses that suit every view.
/proc/dance_all_round()
	return list("windmill", "headspin", "six step", "polka", "waltz", "weightless", "cartwheel")

/// Returns one round of a dance as a list of steps for this dancer, the way round they face.
/proc/dance_steps(dance, obj/effect/dance_rig/R)
	// A couple stands where it stands on the map.
	if (R.partner || (dance in dance_own_way()))
		. = dance_steps_front(dance, R)
		if (length(.) && !.[1][3])
			var/list/first = .[1]
			first = first.Copy()
			first[3] = R.home
			.[1] = first
		return
	// The rest are the same for everybody, so they are worked out once.
	var/static/list/kept = null
	LAZYINITLIST(kept)
	var/key = "[dance] [R.home]"
	return kept[key] || (kept[key] = dance_turned_steps(dance, dance_steps_front(dance, R), R.home))

/// Returns the steps of a dance written for someone facing south, for someone who faces home.
/proc/dance_turned_steps(dance, list/steps, home)
	. = list()
	var/by = 180 - dir2angle(home)
	var/across = home & (EAST | WEST)
	var/lengthways = across && (dance in dance_lengthways())
	var/side_on = (dance in dance_side_on())
	var/all_round = (dance in dance_all_round())
	// Seen from the other side, what leaned left leans right.
	var/flip = (home == NORTH || home == WEST) ? -1 : 1
	var/was = SOUTH
	for (var/list/move in steps)
		var/list/turned = move.Copy()
		. += list(turned)
		was = move[3] || was
		if (lengthways)
			turned[3] = !move[3] ? 0 : !(move[3] & (EAST | WEST)) ? home : home == EAST ? move[3] : turn(move[3], 180)
		else
			turned[3] = move[3] ? turn(move[3], by) : 0
		var/list/P = move[4]
		if (!P || home == SOUTH)
			continue
		P = P.Copy()
		turned[4] = P
		for (var/k in list("hip", "lean", "head", "spin"))
			P[k] *= flip
		if (!across || lengthways)
			P["x"] *= flip
			continue
		// A step to the side goes up or down the screen.
		P["y"] += P["x"] * sin(by)
		P["x"] = 0
		if (all_round)
			continue
		if (was & (EAST | WEST))
			if (side_on)
				dance_side_to_front(P)
		else
			dance_front_to_side(P)
	if (.[1][3] == 0)
		.[1][3] = home

/// Redraws a pose written for the front as it looks from the side.
/proc/dance_front_to_side(list/P)
	for (var/s in list("r", "l"))
		var/arm = P["[s]_arm"]
		var/elbow = P["[s]_elbow"]
		if (arm < 0)
			// Across the body: ahead of it.
			P["[s]_arm"] = -arm
			P["[s]_elbow"] = abs(elbow)
		else if (elbow < 0)
			var/fore = abs(arm + elbow)
			if (arm <= 45 && fore <= 55)
				// A hand on the hip: the elbow points back.
				P["[s]_arm"] = -20
				P["[s]_elbow"] = max(fore, 45) + 20
			else
				P["[s]_arm"] = min(arm, fore)
				P["[s]_elbow"] = fore - min(arm, fore)
		// Knees bend over the feet, and legs astride stand straight; only a real kick comes forwards.
		var/leg = P["[s]_leg"]
		var/knee = min(0, P["[s]_knee"])
		P["[s]_knee"] = knee
		if (leg > 0)
			P["[s]_leg"] = -knee / 2 + max(0, leg + knee / 2 - 14)
	P["lean"] *= 0.6
	P["head"] *= 0.6
	P["hip"] *= 0.5

/// Redraws a pose written for the side as it looks from the front or from behind.
/proc/dance_side_to_front(list/P)
	for (var/s in list("r", "l"))
		var/arm = P["[s]_arm"]
		var/fore = arm + P["[s]_elbow"]
		if (arm <= 100)
			// Where the forearm points, from hanging down, across the belly, to a fist by the shoulder.
			var/over = fore <= 0 ? 8 : fore <= 90 ? 8 - fore * 0.75 : max(-150, -60 - (fore - 90) * 1.5)
			P["[s]_arm"] = 10 + max(0, arm) * 0.2
			P["[s]_elbow"] = over - P["[s]_arm"]
			// An arm swung back is a little shorter from here.
			P["[s]_ashort"] = arm < 0 ? 1 - cos(arm) + 0.6 : 0
		var/leg = P["[s]_leg"]
		if (leg > 0)
			P["[s]_leg"] = 5 + leg * 0.4
			P["[s]_knee"] *= 0.75 * min(1, leg / 40)
		else
			P["[s]_leg"] = 5
			P["[s]_knee"] = 0
			P["[s]_short"] = min(2, leg / -14)
	P["nod"] += abs(P["lean"]) * 0.1
	P["lean"] *= 0.3
	P["head"] *= 0.3
