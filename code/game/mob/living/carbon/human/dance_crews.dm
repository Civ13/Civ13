// Group routines (dancing.dm): several dancers sharing one clock, moving between
// formations. A routine is a list of parts, each list(dance, beats, formation, delay):
// the delay is how many beats later each dancer starts than the one before, so a
// move can run down a line. In a "circle solo" part the dancer in the middle does
// the part's fifth entry, one soloist after another.

/datum/dance_crew
	should_save = FALSE
	/// The dancers, in order; a dancer who leaves is taken off.
	var/list/rigs = list()
	var/routine = null
	var/beat = 4
	/// The middle of the group in pixels, from the map's corner.
	var/mid_x = 0
	var/mid_y = 0
	/// The way the whole group faces: that of its first dancer.
	var/home = SOUTH
	/// world.time a deck last carried them round, which turns the group once.
	var/tmp/home_turned_at = -1
	/// Pixels between neighbours.
	var/gap = 30

/// Returns the names of the group routines.
/proc/dance_routines()
	return list("check crew", "line dance", "wave line", "cypher", "can-can line", "chorus line", "horde", "wheel", "parade", "drop", "breakers", "clap circle", "jumpstyle", "stomp clap crowd", "lantern circle", "big number", "final point")

/// Starts a routine for these people and returns the group, or null when nobody could dance.
/proc/start_dance_crew(list/people, routine, beat = 4, start_at = 0)
	var/datum/dance_crew/C = new
	C.routine = routine
	C.beat = beat
	for (var/mob/living/human/H in people)
		if (!H.dance_can())
			continue
		var/obj/effect/dance_rig/R = H.limbs()
		R.leave_group()
		R.dance = "crew"
		R.crew = C
		R.beat = beat
		if (!C.rigs.len)
			C.home = limb_facing(H.dir)
		C.rigs += R
		C.mid_x += H.x * 32
		C.mid_y += H.y * 32
	if (!C.rigs.len)
		return null
	C.mid_x /= C.rigs.len
	C.mid_y /= C.rigs.len
	var/slot = 0
	for (var/obj/effect/dance_rig/R in C.rigs)
		R.slot = ++slot
		R.dance_on(start_at || world.time + 2)
	return C

/// Returns the parts of a routine.
/datum/dance_crew/proc/parts()
	switch (routine)
		if ("check crew")
			return list(list("check", 8, "vee", 0), list("two step", 4, "vee", 0), list("check", 4, "line", 0.5), list("floss", 4, "line", 0), list("snap", 4, "rows", 0), list("check", 8, "rows", 0))
		if ("line dance")
			return list(list("two step", 4, "rows", 0), list("heel tap", 4, "rows", 0), list("hitchhike", 4, "rows", 0), list("stomp", 4, "rows", 0))
		if ("wave line")
			return list(list("arm wave", 4 + rigs.len, "line", 1), list("star jump", 4 + rigs.len, "line", 1), list("clap", 4, "line", 0))
		if ("cypher")
			. = list()
			var/list/solos = list("windmill", "headspin", "backflip", "worm", "handstand", "six step", "robot", "leap")
			for (var/i = 1 to rigs.len)
				. += list(list("clap", 8, "circle", 0, solos[(i - 1) % solos.len + 1], i))
			return
		if ("can-can line")
			return list(list("can-can", 8, "line", 0), list("high kick", 8, "line", 0), list("kick step", 8, "line", 0))
		if ("chorus line")
			return list(list("kick step", 8, "line", 0), list("high kick", 4 + rigs.len * 0.5, "line", 0.5), list("bow", 4, "line", 0))
		if ("horde")
			return list(list("zombie", 8, "vee", 0), list("stomp", 4, "vee", 0), list("tomb walk", 4, "vee", 0), list("shimmy", 4, "vee", 0), list("clap", 4, "rows", 0))
		if ("wheel")
			. = list()
			for (var/i = 0 to 7)
				. += list(list(i % 2 ? "polka" : "clap", 4, "wheel", 0, null, i))
			return
		if ("parade")
			return list(list("march", 8, "rows", 0), list("salute snap", 4, "rows", 0))
		if ("drop")
			return list(list("drop", 4, "vee", 0), list("bounce", 4, "vee", 0))
		if ("breakers")
			return list(list("drop", 4, "vee", 0), list("six step", 4, "vee", 0), list("backflip", 4 + rigs.len * 0.5, "line", 0.5), list("windmill", 4, "vee", 0))
		if ("clap circle")
			return list(list("clap", 8, "circle", 0), list("hornpipe", 4, "circle", 0))
		if ("jumpstyle")
			return list(list("shuffle", 4, "rows", 0), list("running man", 4, "rows", 0), list("hype", 4, "rows", 0))
		if ("stomp clap crowd")
			return list(list("stomp clap", 8, "block", 0))
		if ("lantern circle")
			. = list()
			for (var/i = 0 to 7)
				. += list(list("lantern", 8, "wheel", 0, null, i))
			return
		if ("big number")
			return list(list("big number", 16, "block", 0))
		if ("final point")
			return list(list("point", 4, "block", 0))
	return list(list(routine, 8, "line", 0))

/// Returns where a dancer stands in a formation, in pixels from the middle of the group.
/datum/dance_crew/proc/spot(formation, slot, turned)
	var/many = rigs.len
	var/i = slot - 1
	var/across = i - (many - 1) / 2
	switch (formation)
		if ("line")
			return list(across * gap, 0)
		if ("vee")
			// The first dancer at the front, the others back on alternate sides.
			var/back = round((i + 1) / 2)
			return list((i % 2 ? -1 : 1) * back * gap * 0.85, back * 13 - round(many / 2) * 6)
		if ("rows")
			var/per = max(2, round(many / 2 + 0.5))
			var/row = round(i / per)
			var/in_row = min(per, many - row * per)
			return list((i % per - (in_row - 1) / 2) * gap * 1.15, row * 26 - 10)
		if ("block")
			// A crowd: rows half as deep as they are wide, every other row in the gaps of the one before.
			var/per = max(2, round(sqrt(many * 1.7) + 0.5))
			var/row = round(i / per)
			var/rows = round((many - 1) / per) + 1
			var/in_row = min(per, many - row * per)
			return list((i % per - (in_row - 1) / 2) * gap * 1.15 + (row % 2 ? gap * 0.3 : gap * -0.3), (row - (rows - 1) / 2) * 30)
		if ("circle", "wheel")
			var/turn_by = formation == "wheel" ? turned * 45 : 0
			var/around = 360 * i / many + turn_by
			return list(sin(around) * max(38, many * 9), cos(around) * max(26, many * 6))
	return list(0, 0)

/// Returns the whole routine as steps for one dancer, each part cut to its length.
/datum/dance_crew/proc/steps_for(obj/effect/dance_rig/R)
	. = list()
	var/way = turn(home, R.by)
	var/list/own = free_view_screen_offset(mid_x - R.owner.x * 32, mid_y - R.owner.y * 32, R.by)
	var/list/was = null
	for (var/list/part in parts())
		var/move = part[1]
		var/list/at = spot(part[3], R.slot, part.len > 5 ? part[6] : 0)
		if (part.len > 4 && part[5] && part[6] == R.slot)
			move = part[5]
			at = list(0, 0)
		at = limb_turned(at[1], at[2], dir2angle(way) - 180)
		at[1] += own[1]
		at[2] += own[2]
		var/late = part[4] * (R.slot - 1)
		var/list/steps = list()
		if (late)
			steps += list(list(late, "ease", way, dance_pose(rl = 6, ll = 6)))
		steps += dance_filled(move, R, part[2] - late)
		// Over the first two beats of a part the dancer goes from their last spot to the new one.
		var/gone = 0
		for (var/list/step in steps)
			gone += step[1]
			var/t = was ? min(1, gone / 2) : 1
			var/list/P = step[4]
			if (P)
				P = P.Copy()
				P["x"] += was ? was[1] + (at[1] - was[1]) * t : at[1]
				P["y"] += was ? was[2] + (at[2] - was[2]) * t : at[2]
			var/list/moved = list(step[1], step[2], step[3], P)
			if (step.len > 4)
				moved += step[5]
			. += list(moved)
		was = at

/// Returns a dance repeated and cut so that it lasts exactly this many beats.
/proc/dance_filled(move, obj/effect/dance_rig/R, beats)
	. = list()
	var/left = beats
	while (left > 0.01)
		var/list/round_steps = dance_steps(move, R)
		if (!round_steps.len)
			return
		for (var/list/step in round_steps)
			if (left <= 0.01)
				return
			if (step[1] > left)
				step = step.Copy()
				step[1] = left
			left -= step[1]
			. += list(step)
