// The steps of each dance (dancing.dm). A step is list(time, how it eases, way to
// face or 0, pose); numbers left out of a pose are 0. Times are in beats.

/// Returns every dance's name.
/proc/dance_names()
	return list("sway", "jig", "disco", "twist", "robot", "squat kick", "can-can", "charleston", "headbang", "waltz") + dance_more_names()

/// Returns the dances two people beside each other do as a couple.
/proc/dance_couples()
	return list("waltz", "tango", "swing", "high five")

/// Returns the dances that can be done sitting down or in the saddle.
/proc/dance_seated()
	return list("seat bop", "saddle bop", "row", "seat wave", "seat sway", "saddle bounce", "sip", "shrug", "point and shout")

/// Returns the dances that need both hands: whatever is held is out of sight until they end.
/proc/dance_free_hands()
	return list("swim", "clap", "stomp clap", "crab walk", "lantern", "panic run", "letter i", "letter d", "letter g", "letter a", "letter f", "hand jive", "floss", "raise the roof", "sprinkler", "air guitar", "air drums", "conductor", "high five", "chicken",
		"backflip", "cartwheel", "worm", "windmill", "headspin", "handstand", "six step", "star jump", "superman", "row", "tango", "swing", "waltz") + dance_rave_free_hands()

/// Returns the same pose with left and right swapped.
/proc/dance_mirrored(list/P)
	var/list/M = list()
	for (var/k in P)
		var/other = copytext(k, 1, 3)
		if (other == "r_")
			M["l_" + copytext(k, 3)] = P[k]
		else if (other == "l_")
			M["r_" + copytext(k, 3)] = P[k]
		else if (k == "hip" || k == "lean" || k == "head" || k == "x")
			M[k] = -P[k]
		else
			M[k] = P[k]
	return M

/// Returns one round of a dance as a list of steps for this dancer, as written for someone facing south (dance_turned.dm).
/proc/dance_steps_front(dance, obj/effect/dance_rig/R)
	. = list()
	switch (dance)
		if ("sway")
			var/list/A = list("hip" = 2.5, "lean" = 5, "head" = -7, "r_arm" = 25, "r_elbow" = 35, "l_arm" = 12, "l_elbow" = -25)
			. += list(list(2, "ease", SOUTH, A))
			. += list(list(2, "ease", 0, dance_mirrored(A)))
		if ("jig")
			// Hands on the hips, a hop on every beat, one foot flicked out.
			var/list/up = list("r_arm" = 38, "r_elbow" = -85, "l_arm" = 38, "l_elbow" = -85, "hop" = 3, "l_leg" = 48, "l_knee" = -12, "head" = 5)
			var/list/down = list("r_arm" = 34, "r_elbow" = -80, "l_arm" = 34, "l_elbow" = -80, "r_leg" = 10, "r_knee" = -20, "l_leg" = 14, "l_knee" = -34)
			for (var/i = 1 to 2)
				. += list(list(0.5, "out", SOUTH, up))
				. += list(list(0.5, "in", 0, down))
				. += list(list(0.5, "out", 0, dance_mirrored(up)))
				. += list(list(0.5, "in", 0, dance_mirrored(down)))
		if ("disco")
			var/list/up = list("hip" = -2.5, "lean" = 6, "head" = 6, "l_arm" = 140, "l_elbow" = 8, "r_arm" = 38, "r_elbow" = -85, "l_leg" = 10, "r_leg" = 6)
			var/list/down = list("hip" = 2.5, "lean" = -5, "head" = -4, "l_arm" = 5, "l_elbow" = -55, "r_arm" = 38, "r_elbow" = -85, "l_leg" = 6, "r_leg" = 12, "r_knee" = -14)
			for (var/i = 1 to 3)
				. += list(list(1, "out", SOUTH, up))
				. += list(list(1, "ease", 0, down))
			for (var/i = 1 to 3)
				. += list(list(1, "out", 0, dance_mirrored(up)))
				. += list(list(1, "ease", 0, dance_mirrored(down)))
			for (var/way in list(WEST, NORTH, EAST, SOUTH))
				. += list(list(0.5, "line", way, list("r_arm" = 60, "l_arm" = 60, "flare" = 1)))
		if ("twist")
			var/list/A = list("hip" = 2.5, "lean" = -7, "head" = 4, "r_arm" = 50, "r_elbow" = 45, "l_arm" = 25, "l_elbow" = -70, "r_leg" = 16, "r_knee" = -32, "l_leg" = 20, "l_knee" = -26)
			. += list(list(1, "ease", SOUTH, A))
			. += list(list(1, "ease", 0, dance_mirrored(A)))
		if ("robot")
			// Snap to each pose, then hold it dead still.
			var/list/poses = list(
				list("r_arm" = 88, "r_elbow" = 90, "l_arm" = 88, "l_elbow" = -90, "head" = 0),
				list("r_arm" = 88, "r_elbow" = -90, "l_arm" = 88, "l_elbow" = 90, "head" = 9),
				list("r_arm" = 88, "l_arm" = 0, "l_elbow" = 0, "lean" = 7, "head" = -7),
				list("r_arm" = 0, "l_arm" = 88, "lean" = -7, "head" = 7),
				list("r_arm" = 20, "r_elbow" = 90, "l_arm" = 20, "l_elbow" = 90, "nod" = 1))
			for (var/list/P in poses)
				. += list(list(0.4, "line", SOUTH, P))
				. += list(list(0.6, "line", 0, P))
		if ("squat kick")
			// Arms folded, down on the heels, one leg shot out at a time.
			var/list/kick = list("r_arm" = 42, "r_elbow" = -118, "l_arm" = 42, "l_elbow" = -118, "r_leg" = 58, "r_knee" = -92, "l_leg" = 74, "l_knee" = -4, "lean" = -4, "hop" = 1)
			var/list/tuck = list("r_arm" = 42, "r_elbow" = -118, "l_arm" = 42, "l_elbow" = -118, "r_leg" = 62, "r_knee" = -80, "l_leg" = 62, "l_knee" = -80, "hop" = 2)
			for (var/i = 1 to 2)
				. += list(list(0.5, "out", SOUTH, kick))
				. += list(list(0.5, "ease", 0, tuck))
				. += list(list(0.5, "out", 0, dance_mirrored(kick)))
				. += list(list(0.5, "ease", 0, tuck))
		if ("can-can")
			// Skirts held out, a bent knee, then the high kick.
			var/list/knee = list("r_arm" = 42, "r_elbow" = -20, "l_arm" = 42, "l_elbow" = -20, "l_leg" = 60, "l_knee" = -95, "hop" = 1, "flare" = 0.5)
			var/list/kick = list("r_arm" = 50, "r_elbow" = -10, "l_arm" = 62, "l_elbow" = 10, "l_leg" = 112, "l_knee" = 0, "hop" = 2, "lean" = -8, "head" = 4, "flare" = 1)
			var/list/rest = list("r_arm" = 42, "r_elbow" = -20, "l_arm" = 42, "l_elbow" = -20, "flare" = 0.3)
			for (var/list/P in list(knee, rest, kick, rest, dance_mirrored(knee), rest, dance_mirrored(kick), rest))
				. += list(list(0.5, P == rest ? "in" : "out", SOUTH, P))
		if ("charleston")
			// Side on: legs scissor and the arms swing against them.
			var/list/A = list("r_leg" = 38, "r_knee" = -6, "l_leg" = -22, "l_knee" = -28, "r_arm" = -48, "r_elbow" = 20, "l_arm" = 70, "l_elbow" = 20)
			var/list/B = list("r_leg" = 10, "r_knee" = -30, "l_leg" = 10, "l_knee" = -30, "r_arm" = 5, "r_elbow" = 40, "l_arm" = 5, "l_elbow" = 40)
			for (var/way in list(EAST, WEST))
				for (var/i = 1 to 2)
					. += list(list(0.6, "out", way, A))
					. += list(list(0.4, "ease", way, B))
					. += list(list(0.6, "out", way, dance_mirrored(A)))
					. += list(list(0.4, "ease", way, B))
		if ("headbang")
			var/list/down = list("r_leg" = 16, "l_leg" = 16, "r_arm" = 28, "r_elbow" = 20, "l_arm" = 135, "l_elbow" = 25, "nod" = 4, "head" = 8, "r_knee" = -18, "l_knee" = -18)
			var/list/up = list("r_leg" = 16, "l_leg" = 16, "r_arm" = 34, "r_elbow" = 10, "l_arm" = 155, "l_elbow" = 5, "nod" = -1, "head" = -5)
			. += list(list(0.5, "in", SOUTH, down))
			. += list(list(0.5, "out", 0, up))
		if ("waltz")
			return dance_waltz(R)
		else
			return dance_more_steps(dance, R)

// Alone, a waltzer turns on the spot with an empty hold. A couple turns about the
// point between them, facing each other: the leader starts on whichever side they
// stand, and the other is always half a turn behind.
/// Returns one full turn of the waltz.
/proc/dance_waltz(obj/effect/dance_rig/R)
	. = list()
	var/list/ways = list(EAST, NORTH, WEST, SOUTH)
	// Where a dancer facing each way stands from the middle of the couple.
	var/list/stand = list(list(-8, 0), list(0, -6), list(8, 0), list(0, 6))
	var/mid_x = 0
	var/mid_y = 0
	var/start = 0
	if (R.partner)
		var/list/off = R.partner_off()
		mid_x = off[1] * 16
		mid_y = off[2] * 16
		start = R.leads ? 0 : 2
	for (var/i = 0 to 3)
		var/n = (i + start) % 4 + 1
		var/way = ways[n]
		var/list/at = R.partner ? stand[n] : list(0, 0)
		var/list/hold = (way & (EAST | WEST)) ? list("r_arm" = 72, "r_elbow" = 12, "l_arm" = 88, "l_elbow" = 14) : list("r_arm" = 62, "r_elbow" = -50, "l_arm" = 84, "l_elbow" = 12)
		hold["x"] = mid_x + at[1]
		hold["y"] = mid_y + at[2]
		// One, two, three: a long step down, then up on the toes.
		var/list/one = hold.Copy()
		one["r_leg"] = 22
		one["r_knee"] = -8
		one["l_leg"] = -14
		one["l_knee"] = -10
		one["lean"] = 3
		one["flare"] = 0.7
		var/list/two = hold.Copy()
		two["hop"] = 1.5
		two["lean"] = -3
		two["flare"] = 0.4
		. += list(list(1, "ease", way, one))
		. += list(list(1, "ease", 0, two))
		. += list(list(1, "ease", 0, hold))
