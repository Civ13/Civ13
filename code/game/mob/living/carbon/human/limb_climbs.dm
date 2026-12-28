// Moving limbs on stairs and ladders between storeys, and at the end of a climb by hand (rig: dancing.dm, the climb itself:
// multiz/storey_climbing.dm, multiz/hand_climbs.dm).
//
// Unlike an act (limb_acts.dm), which leaves the legs to a walk that goes on, a climb takes the whole body. Its moves are written
// as those of an act are, and each player whose map is turned sees them from their own side.

#define CLIMB_BEAT 2 // deciseconds a step or a pull takes, about
#define ROPE_BEAT 5 // and a swing of the legs of somebody who hangs on a rope

/mob/living/human/storey_climb_limbs(datum/storey_climb/C)
	if (lying || prone || buckled || riding || !body_motion_watched() || !limbs_can())
		return
	var/obj/effect/dance_rig/R = limbs()
	if (R)
		R.climb(C.limbs_do(), C.time)

/// Plays climb which with the whole body for time deciseconds.
/obj/effect/dance_rig/proc/climb(which, time)
	set waitfor = FALSE
	if (time <= 0)
		return
	leave_group()
	var/me = start(LIMBS_ONCE)
	var/act = ++act_run
	acting = TRUE // a stance waits for it
	act_began = world.time
	face_all(limb_facing(dancer.dir))
	var/once = (which == "over the edge" || which == "off the wall") // two moves, one after the other, and then they stand
	var/beats = once ? 3 : max(2, round(time / (which == "on a rope" ? ROPE_BEAT : CLIMB_BEAT), 1))
	for (var/i = 1 to beats)
		for (var/obj/effect/dance_rig/R in rigs())
			R.strike(once && i == 3 ? limb_climb_stand() : limb_climb_pose(which, R.facing, i % 2), time / beats, once || which == "rungs" || which == "on a rope" ? null : "line")
		sleep(time / beats)
		if (me != run || act != act_run || !dancer)
			if (act == act_run)
				acting = FALSE
			return
	acting = FALSE
	hold_shown = null // the stance again, if there is one
	rest(2)

/// Which climb, facing and the leg that goes up = its pose, worked out once each.
var/global/list/limb_climb_cache = null

/// Returns the pose of somebody who stands, for the end of a climb.
/proc/limb_climb_stand()
	var/static/list/P = null
	if (!P)
		P = dance_pose()
		P["x"] = 0
		P["y"] = 0
	return P

/// Returns the pose in the middle of a step or a pull, with the right foot lifted, or else the left. Over an edge or off a wall that is the first move, and otherwise the second.
/proc/limb_climb_pose(which, way, right)
	var/key = "[which]-[way]-[!!right]"
	LAZYINITLIST(limb_climb_cache)
	. = limb_climb_cache[key]
	if (.)
		return
	var/list/side
	var/list/front
	var/list/behind
	switch (which)
		if ("steps up")
			// One knee high for the next step, the other leg straight behind it, and the arms against the legs.
			side = dance_pose(ra = -26, re = 34, la = 34, le = 40, rl = 58, rk = -62, ll = -14, lk = -4, lean = 9, head = -4)
			front = dance_pose(ra = 8, re = -10, la = 8, le = -10)
			front["r_lift"] = 5
			front["r_leg"] = 6
			front["r_knee"] = -6
			front["l_ashort"] = 2
			behind = front.Copy()
		if ("steps down")
			// The leading foot reaches for the step below while the other knee gives.
			side = dance_pose(ra = -20, re = 26, la = 22, le = 30, rl = 26, rk = -8, ll = 6, lk = -42, lean = -3, head = 5)
			front = dance_pose(ra = 10, re = -8, la = 10, le = -8, nod = 1)
			front["l_lift"] = 3
			front["l_leg"] = 6
			front["l_knee"] = -6
			front["r_ashort"] = 1.5
			behind = front.Copy()
		if ("over the edge")
			if (right)
				// Up on straight arms, with a knee on the edge.
				side = dance_pose(ra = 34, re = 4, la = 46, le = 2, rl = 92, rk = -112, ll = -16, lk = -10, lean = 24, head = -10)
				front = dance_pose(ra = 26, re = -22, la = 26, le = -22, nod = 2)
				front["r_lift"] = 8
				front["r_leg"] = 14
				front["r_knee"] = -12
			else
				// And the other foot after it.
				side = dance_pose(ra = 40, re = 14, la = 8, le = 20, rl = 38, rk = -58, ll = 70, lk = -84, lean = 16, head = -8)
				front = dance_pose(ra = 20, re = -14, la = 14, le = -10, nod = 1)
				front["l_lift"] = 6
				front["l_leg"] = 10
				front["l_knee"] = -10
			behind = front.Copy()
		if ("off the wall")
			if (right)
				// At arm's length, the feet feeling for a hold.
				side = dance_pose(ra = 166, re = 4, la = 158, le = 10, rl = 30, rk = -44, ll = 6, lk = -16, lean = -3, head = 8)
				front = dance_pose(ra = 164, re = 10, la = 158, le = 12)
				front["r_lift"] = 4
				front["r_leg"] = 8
				front["r_knee"] = -8
			else
				// Down on the ground with bent knees, a hand still on the wall.
				side = dance_pose(ra = 112, re = 26, la = 40, le = 30, rl = 44, rk = -58, ll = 34, lk = -52, lean = 10, head = -4)
				front = dance_pose(ra = 104, re = 46, la = 34, le = -30, nod = 1)
				front["r_lift"] = 3
				front["l_lift"] = 2
			behind = front.Copy()
		if ("on a rope")
			// Both hands on it over the head, one above the other, the elbows out beside it, and the legs left to hang and swing a little.
			side = dance_pose(ra = 160, re = 4, la = 152, le = 12, rl = 16, rk = -30, ll = -6, lk = -14, lean = -2, head = -4)
			front = dance_pose(ra = 170, re = 55, la = 170, le = 62)
			for (var/list/P in list(side, front))
				P["r_ashort"] = -5 // at full stretch
				P["l_ashort"] = -4
			front["r_lift"] = 2
			front["r_leg"] = 3
			front["r_knee"] = -4
			behind = front.Copy()
		else
			// Hand over hand: the arm on the side of the raised knee pulls down as the other reaches for the next rung.
			side = dance_pose(ra = 84, re = 46, la = 142, le = 10, rl = 74, rk = -86, ll = 22, lk = -34, lean = 3, head = -5)
			front = dance_pose(ra = 118, re = 44, la = 160, le = 8)
			front["r_lift"] = 7
			front["r_leg"] = 10
			front["r_knee"] = -10
			front["l_short"] = 1
			behind = front.Copy()
	for (var/list/P in list(side, front, behind))
		P["steady"] = 2
		P["x"] = 0 // not null: strike() would take the change to 0 for a move of the whole body, and stop its fade
		P["y"] = 0
	if (which == "rungs") // a hand on each side of the ladder
		limb_hands_apart(front, side, 7, 7)
		limb_hands_apart(behind, side, 7, 7)
	// Arms straight up on a rope are in the picture as they are written.
	. = which == "on a rope" ? limb_faced(side, front, behind, way, FALSE) : limb_faced_round(side, front, behind, way, FALSE)
	if (!right && which != "over the edge" && which != "off the wall")
		. = way & (EAST | WEST) ? limb_climb_other_side(.) : limb_pose_mirrored(.)
	limb_climb_cache[key] = .

/// Returns a pose seen from the side with the arms and the legs of the other side.
/proc/limb_climb_other_side(list/P)
	. = P.Copy()
	for (var/k in list("arm", "elbow", "leg", "knee", "short", "ashort", "lift"))
		.["r_[k]"] = P["l_[k]"]
		.["l_[k]"] = P["r_[k]"]

#undef CLIMB_BEAT
#undef ROPE_BEAT
