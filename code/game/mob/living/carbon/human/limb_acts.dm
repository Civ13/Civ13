// Short movements and held stances of the upper body, which go on over a walk or a chair
// (rig: dancing.dm, gaits: limb_gaits.dm).
//
// An act is one movement from start to end: a blow, a wave, a hand to the hat.
// Standing, the whole body does it; walking, the legs go on and only the trunk,
// head and arms do. A stance is a pose kept up for as long as something is true:
// a rifle at the shoulder, a book held open. Acts play over a stance.
//
// A held thing can be pointed ("aim" and "angle" in DANCE_POSE). In-hand pictures
// lie every way, a sword slanting up, a shotgun down, a pike upright, so the line
// from the hand to the far end is read from the picture itself, once.

/// Most times a stance looks whether it still holds, in tenths of a second between.
#define STANCE_LOOK 1

/obj/effect/dance_rig
	/// Set while an act plays, and raised to end it.
	var/acting = FALSE
	var/act_run = 0
	/// Set while a stance is kept up, raised to end it, and what the arms were last put into.
	var/holding = FALSE
	var/hold_run = 0
	var/hold_shown = null
	/// When the last act began, and whether the timed work shown has ended (limb_work.dm).
	var/act_began = 0
	var/work_over = FALSE
	/// How a sitter sits when the arms are doing nothing else.
	var/list/seat_pose = null
	/// When the arms are down again after an act or a stance.
	var/lowered = 0

/mob/living/human
	/// The stance kept up now (limb_stance_pose), the thing it is for, and when it ends if nothing else ends it.
	var/tmp/limb_stance = null
	var/tmp/obj/item/limb_stance_item = null
	var/tmp/limb_stance_until = 0

/// Returns TRUE for the joints an act moves while the legs walk.
/proc/limb_upper(joint)
	return !(joint in list("r_thigh", "l_thigh", "r_shin", "l_shin", "r_skirt", "l_skirt"))

/// Returns the pose now with one half of the body from another pose.
/obj/effect/dance_rig/proc/half_pose(list/target, half)
	var/static/list/upper = list("lean", "head", "nod", "tip", "r_arm", "r_elbow", "l_arm", "l_elbow", "r_ashort", "l_ashort", "r_aim", "l_aim", "r_angle", "l_angle")
	var/list/P = half == "upper" ? pose.Copy() : target.Copy()
	var/list/arms = half == "upper" ? target : pose
	for (var/k in upper)
		P[k] = arms[k]
	return P

/// Icon, state, facing and kind = list(degrees clockwise from straight up that a held picture points, side its edge is on).
var/global/list/limb_axis_cache = null

/// Returns "gun" or "haft" for a thing with a barrel or a head across its handle, or null for one that points where its far end is.
/proc/limb_held_kind(obj/item/I)
	if (istype(I, /obj/item/weapon/gun))
		return istype(I, /obj/item/weapon/gun/projectile/bow) ? null : "gun"
	return is_tool(I, TOOL_HATCHET) || findtext("[I?.type]", "axe") || istype(I, /obj/item/weapon/material/halberd) ? "haft" : null

// The farthest pixel tells the way a sword or a spear points, but the muzzle of a
// pistol lies level with the hand while the barrel slants, and the far corner of an
// axe is its edge. So a barrel is the line through the muzzle that meets most of the
// picture, and a handle such a line near the hand.
/// Returns list(the way a held picture points in degrees clockwise from straight up, the side of that its edge is on: 1 clockwise, -1 the other, 0 for neither).
/proc/limb_held_axis(image/I, facing, list/hold, kind)
	if (!I || !I.icon)
		return list(0, 0)
	var/key = "\ref[I.icon]-[I.icon_state]-[facing]-[hold[1]]-[hold[2]]-[kind]"
	LAZYINITLIST(limb_axis_cache)
	if (!limb_axis_cache[key])
		var/icon/held = icon(I.icon, I.icon_state, facing, 1)
		var/ahead = facing == EAST ? 1 : (facing == WEST ? -1 : 0)
		var/best = 0
		var/axis = 0
		/// "x,y" = list(x, y) from the hold.
		var/list/spots = list()
		var/list/muzzle = null
		for (var/px = 1 to 32)
			for (var/py = 1 to 32)
				if (!held.GetPixel(px, py))
					continue
				var/dx = px - 16.5 + I.pixel_x - hold[1]
				var/dy = py - 16.5 + I.pixel_y - hold[2]
				spots["[px],[py]"] = list(dx, dy)
				var/far = sqrt(dx * dx + dy * dy)
				// The muzzle is ahead of the hand and the stock behind it; a blade is above the hand and its pommel below.
				if (kind == "gun" ? dx * ahead < 0 : dy < 0)
					far *= 0.6
				if (far > best)
					best = far
					muzzle = list(dx, dy)
					axis = dx || dy ? 90 - limb_atan(dx, dy) : 0
		var/off = 0
		if (kind)
			var/list/found = limb_long_line(spots, axis, best, kind == "gun" ? muzzle : null)
			axis = found[1]
			off = found[2]
		var/across = 0
		var/many = 0
		for (var/k in spots)
			var/list/at = spots[k]
			if (at[1] * sin(axis) + at[2] * cos(axis) > best * 0.4)
				across += at[1] * cos(axis) - at[2] * sin(axis) - off
				many++
		var/edge = many ? across / many : 0
		limb_axis_cache[key] = list(axis, kind == "gun" || abs(edge) < 0.5 ? 0 : (edge > 0 ? 1 : -1))
	return limb_axis_cache[key]

/// Returns list(way, pixels beside the hold) of the line within some degrees of axis that meets most of a picture: back from the muzzle, or out along a handle when there is none.
/proc/limb_long_line(list/spots, axis, length, list/muzzle)
	var/widest = muzzle ? 60 : 45
	var/beside = muzzle ? 1 : 2
	/// Each line tried, a list(way, pixels beside), and how much of the picture it meets.
	var/list/lines = list()
	var/list/scores = list()
	var/most = 0
	for (var/way = axis - widest to axis + widest step 5)
		var/x = sin(way)
		var/y = cos(way)
		for (var/off = -beside to beside)
			var/list/met = list()
			for (var/k in spots)
				var/list/at = spots[k]
				var/along = at[1] * x + at[2] * y
				var/across = at[1] * y - at[2] * x - off
				if (muzzle)
					along = muzzle[1] * x + muzzle[2] * y - along
					across -= muzzle[1] * y - muzzle[2] * x
				if (abs(across) <= 0.6 && (muzzle ? along > -0.5 && along < length : along > 0 && along <= length * 0.7))
					met["[round(along, 1)]"] = TRUE
			// A line through the muzzle or the hand is likelier than one beside it.
			var/score = met.len - abs(off) * 0.25
			lines += list(list(way, off))
			scores += score
			most = max(most, score)
	var/way_sum = 0
	var/off_sum = 0
	var/many = 0
	var/least = 1000
	var/last = -1000
	for (var/i = 1 to lines.len)
		var/list/line = lines[i]
		if (scores[i] >= most - (muzzle ? 0.5 : 0))
			way_sum += line[1]
			off_sum += line[2]
			many++
		if (scores[i] >= most - 1.5)
			least = min(least, line[1])
			last = max(last, line[1])
	// Long guns are mostly drawn level; a thick one meets lines of many slopes equally.
	if (muzzle && length >= 10)
		for (var/level in list(90, -90, 270))
			if (level >= least - 2.5 && level <= last + 2.5)
				return list(level, 0)
	return many ? list(way_sum / many, off_sum / many) : list(axis, 0)

/// Returns the angle of x, y in degrees counterclockwise from the right.
/proc/limb_atan(x, y)
	if (!x && !y)
		return 0
	var/a = arccos(x / sqrt(x * x + y * y))
	return y >= 0 ? a : -a

// In-hand pictures are cut away where a standing body hides them: most of a sword
// seen from behind, the middle of a rifle in the far hand. A thing on the move
// shows the picture from the other side instead, turned over left to right. A bow
// is whole from the front only.
/// Returns the facing whose picture is drawn in a hand.
/obj/effect/dance_rig/proc/held_look(s)
	if (!held_moving(s))
		return facing
	if (istype(s == "r" ? owner.r_hand : owner.l_hand, /obj/item/weapon/gun/projectile/bow))
		return SOUTH
	if (facing == NORTH || facing == (s == "r" ? WEST : EAST))
		return turn(facing, 180)
	return facing

/// Returns TRUE when the picture in a hand is turned over left to right.
/obj/effect/dance_rig/proc/held_over(s)
	if (!held_moving(s))
		return FALSE
	if (istype(s == "r" ? owner.r_hand : owner.l_hand, /obj/item/weapon/gun/projectile/bow))
		return facing == NORTH || facing == (s == "r" ? EAST : WEST) // the string towards the archer
	return facing == NORTH || facing == (s == "r" ? WEST : EAST)

/// Returns TRUE while an act or a stance moves what is in a hand, until the arms are down again.
/obj/effect/dance_rig/proc/held_moving(s)
	return owner && (acting || holding || world.time < lowered || (mode == LIMBS_WORK && findtext(dance, "forms ") == 1)) && !shield_on(s)

/// Finds the holds again as an act or a stance begins or ends, for every side the dancer is seen from.
/obj/effect/dance_rig/proc/held_again()
	for (var/obj/effect/dance_rig/R in rigs())
		R.held_turned()

/// Finds the holds again, and puts what is held in the hands at once if its picture was turned over or back.
/obj/effect/dance_rig/proc/held_turned()
	var/obj/effect/dance_piece/R = pieces["r_held"]
	var/obj/effect/dance_piece/L = pieces["l_held"]
	var/was = "[R.dir][L.dir]"
	note_holds()
	if (was == "[R.dir][L.dir]")
		return
	var/list/at = pose_matrices(pose)
	for (var/s in list("r", "l"))
		place_piece(pieces["[s]_held"], "[s]_held", at["[s]_held"])

/// Returns the transform of a held thing pointed at an angle, part of the way from the turn the arm gives it.
/obj/effect/dance_rig/proc/held_pointed(s, list/hold, list/at, turn, amount, angle, sign)
	var/image/I = owner ? owner.dance_held_overlay(s == "r") : null
	if (!istype(I) || !holds[s])
		return dance_joint_matrix(hold[1], hold[2], at, turn)
	var/side = facing & (EAST | WEST)
	var/obj/item/thing = s == "r" ? owner.r_hand : owner.l_hand
	var/kind = limb_held_kind(thing)
	var/over = held_over(s) ? -1 : 1
	var/list/read = limb_held_axis(I, held_look(s), list(over * hold[1], hold[2]), kind)
	var/axis = over * read[1]
	var/to_way
	// The side of the thing that comes first as the angle goes down, as it does in every stroke: 1 clockwise, -1 the other.
	var/first
	switch (facing)
		if (EAST)
			to_way = 90 - angle
			first = 1
		if (WEST)
			to_way = angle - 90
			first = -1
		if (NORTH)
			to_way = -sign * angle
			first = sign
		else
			to_way = 180 + sign * angle
			first = -sign
	var/want = to_way - axis
	while (want - turn > 180)
		want -= 360
	while (want - turn < -180)
		want += 360
	turn += (want - turn) * amount
	var/width = 1
	var/length = 1
	if (thing.edge && read[2] * over == -first)
		width = 1 - 2 * amount // the wrist turns the edge into the stroke
	if (!side)
		// Pointed at or away from the viewer, a long thing is seen shorter, and a barrel nearly end on.
		length = 1 - (kind == "gun" && thing.w_class >= ITEM_SIZE_LARGE ? 0.5 : 0.3) * amount * max(0, cos(angle))
		if (istype(thing, /obj/item/weapon/gun/projectile/bow) && !istype(thing, /obj/item/weapon/gun/projectile/bow/sling))
			width = 1 - 0.4 * amount
	if (width == 1 && length == 1)
		return dance_joint_matrix(hold[1], hold[2], at, turn)
	var/matrix/M = matrix()
	M.Translate(-hold[1], -hold[2])
	M.Turn(-axis)
	M.Scale(width, length)
	M.Turn(axis + turn)
	M.Translate(at[1], at[2])
	return M

/// Plays a named act for the right or left hand over whatever the legs do. hold is the grip on held things.
/obj/effect/dance_rig/proc/act(name, left, hold = 1)
	set waitfor = FALSE
	var/me = ++act_run
	acting = TRUE
	act_began = world.time
	if (mode == LIMBS_GAIT)
		if (!holding)
			for (var/obj/effect/dance_rig/R in rigs())
				R.pose = limb_gait_pose(gait, gait_phase() * 45, R.facing)
	else if (mode == LIMBS_SEAT)
		if (!holding)
			keep_seat()
		grip = 1
	else
		run++
		mode = LIMBS_ONCE
		grip = hold
		leave_group()
		if (facing != dance_facing(owner.dir))
			face_all(dance_facing(owner.dir))
	held_again()
	var/list/moves = limb_act_moves(name, facing, left)
	for (var/i = 1 to moves.len)
		var/list/move = moves[i]
		for (var/obj/effect/dance_rig/R in rigs())
			var/list/seen = limb_act_moves(name, R.facing, left)
			seen = seen[i]
			R.strike(seen[3], move[1], move[2], mode == LIMBS_ONCE ? null : "upper")
		sleep(move[1])
		if (me != act_run || !owner)
			return
		if (mode != LIMBS_GAIT && mode != LIMBS_ONCE && mode != LIMBS_SEAT)
			acting = FALSE
			return
	acting = FALSE
	arms_free()

/// Puts the arms back to what they were at before an act: the stance, the walk or rest.
/obj/effect/dance_rig/proc/arms_free()
	if (holding)
		hold_shown = null
	else if (mode == LIMBS_GAIT)
		lowered = world.time + 2
		arms_walk_on()
	else if (mode == LIMBS_SEAT)
		lowered = world.time + 3
		for (var/obj/effect/dance_rig/R in rigs())
			R.strike(R.seat_pose, 3, "out", "upper")
	else if (mode == LIMBS_ONCE)
		lowered = world.time + 3
		rest(3)

/// Remembers how the sitter sits, for when the arms are done with something else.
/obj/effect/dance_rig/proc/keep_seat()
	for (var/obj/effect/dance_rig/R in rigs())
		R.seat_pose = R.pose

/// The walker turned: an act for the old facing ends, and a stance is struck again.
/obj/effect/dance_rig/proc/turned_away()
	if (acting)
		act_run++
		acting = FALSE
	held_again()
	hold_shown = null

/// Keeps up a stance until its person lets it go.
/obj/effect/dance_rig/proc/keep_stance()
	set waitfor = FALSE
	var/me = ++hold_run
	if (mode == LIMBS_SEAT && !holding && !acting)
		keep_seat()
	holding = TRUE
	held_again()
	hold_shown = null
	while (me == hold_run && owner && owner.limb_stance_ok())
		if (mode == LIMBS_IDLE)
			run++
			mode = LIMBS_ONCE
		if (mode == LIMBS_DANCE)
			break
		if (mode != LIMBS_ONCE && mode != LIMBS_GAIT && mode != LIMBS_SEAT)
			hold_shown = null // work comes first, then the stance again
			sleep(STANCE_LOOK)
			continue
		var/way = dance_facing(owner.dir)
		var/key = "[owner.limb_stance_act()]-[way]-[owner.hand]"
		if (!acting && hold_shown != key)
			if (mode == LIMBS_ONCE && facing != way)
				face_all(way)
			if (facing == way)
				if (mode == LIMBS_SEAT)
					grip = 1
				for (var/obj/effect/dance_rig/R in rigs())
					R.strike(owner.limb_stance_pose(R.facing), 2, "out", mode == LIMBS_ONCE ? null : "upper")
				hold_shown = key
		sleep(STANCE_LOOK)
	if (me != hold_run)
		return
	holding = FALSE
	if (owner)
		owner.limb_stance = null
		SET_WEAK_ON(owner, limb_stance_item, null)
	if (!acting)
		arms_free()

/// Returns TRUE when an act or a stance may start.
/mob/living/human/proc/limbs_free()
	if (lying || prone || riding || pulledby || handcuffed || limb_music || !body_motion_watched() || !limbs_can())
		return FALSE
	if (buckled)
		return limb_sits() && (!dance_rig || dance_rig.mode == LIMBS_SEAT)
	return !dance_rig || (dance_rig.mode == LIMBS_WORK && dance_rig.work_over) || dance_rig.mode == LIMBS_IDLE || dance_rig.mode == LIMBS_GAIT || (dance_rig.mode == LIMBS_ONCE && (dance_rig.acting || dance_rig.holding))

/// Takes up a stance and keeps it for time, or for as long as limb_stance_ok() says when time is 0. Returns TRUE when it can.
/mob/living/human/proc/limb_hold(stance, obj/item/thing, time = 0)
	if (!limbs_free())
		return FALSE
	var/again = limb_stance == stance && limb_stance_item == thing && dance_rig && dance_rig.holding
	limb_stance = stance
	SET_WEAK(limb_stance_item, thing)
	limb_stance_until = time ? world.time + time : 0
	if (!again)
		var/obj/effect/dance_rig/R = limb_rig()
		R.keep_stance()
	return TRUE

/// Ends a stance, or any stance when none is named.
/mob/living/human/proc/limb_release(stance)
	if (!stance || limb_stance == stance)
		limb_stance = null


// Acts are written once: for the right hand, facing east for side on and south for
// the front. Turning to face west mirrors the lean and the head, and the left hand
// swaps the arms. A move is list(time, easing, pose side on, pose from the front,
// pose from behind when that differs).
/// Act, facing and hand = its moves, worked out once each.
var/global/list/limb_act_cache = null

/// Returns the moves of a named act for a facing, or null when there is no such act.
/proc/limb_act_moves(act, way, left)
	var/key = "[act]-[way]-[!!left]"
	LAZYINITLIST(limb_act_cache)
	if (isnull(limb_act_cache[key]))
		var/list/written = limb_fight_moves(act) || limb_gun_moves(act) || limb_gesture_moves(act) || limb_handling_moves(act) || limb_drill_moves(act) || limb_struck_moves(act)
		var/list/moves = list()
		for (var/list/move in written)
			moves += list(list(move[1], move[2], limb_faced(move[3], move[4], move.len > 4 ? move[5] : null, way, left)))
		limb_act_cache[key] = moves
	var/list/found = limb_act_cache[key]
	return found.len ? found : null

/// Turns the bent legs of a pose seen from the front or back so that the knees point at the viewer, not out to the sides: a short thigh with the shin upright under it.
/proc/limb_knees_ahead(list/P)
	for (var/s in list("r", "l"))
		var/thigh = P["[s]_leg"]
		var/shin = thigh + P["[s]_knee"]
		if (thigh < 4 || P["[s]_knee"] > -18 || P["[s]_lift"])
			continue
		P["[s]_lift"] = round(5 * (1 - cos(thigh)) + 6 * (1 - cos(shin)) + thigh * 0.05, 0.5)
		P["[s]_leg"] = 10
		P["[s]_knee"] = -10

/// Returns whichever pose suits a facing, for the hand that acts.
/proc/limb_faced(list/side, list/front, list/behind, way, left)
	var/list/P
	if (way & (EAST | WEST))
		P = side.Copy()
		if (way == WEST)
			P["lean"] = -P["lean"]
			P["head"] = -P["head"]
			P["spin"] = -P["spin"]
		return left ? limb_other_hand(P) : P
	P = way == NORTH && behind ? behind : front
	P = P.Copy()
	limb_knees_ahead(P)
	if (way == NORTH)
		// Seen from behind, left and right of the screen change places; limbs are told by side, leans by the screen.
		for (var/k in list("lean", "head", "hip"))
			P[k] = -P[k]
	return left ? dance_mirrored(P) : P

/// Returns a pose with the thing in the right hand pointed at an angle, and that in the left at another.
/proc/limb_point(list/P, angle, other_angle)
	P["r_aim"] = 1
	P["r_angle"] = angle
	if (!isnull(other_angle))
		P["l_aim"] = 1
		P["l_angle"] = other_angle
	return P

/// Plays a named act with the active hand, or the hand asked for. hold is the grip on held things. Returns TRUE when it plays.
/mob/living/human/proc/limb_act(act, left = hand, hold = 1)
	if (!limbs_free())
		return FALSE
	if (!limb_act_moves(act, dance_facing(dir), left))
		return FALSE
	limb_release("hands up")
	var/obj/effect/dance_rig/R = limb_rig()
	R.act(act, left, hold)
	return TRUE

/// Returns TRUE while the stance kept up still has its reason.
/mob/living/human/proc/limb_stance_ok()
	if (!limb_stance || stat || lying || prone || riding || (buckled && !limb_sits()) || pulledby || !limbs_can())
		return FALSE
	if (limb_stance == "grip")
		return istype(l_hand, /obj/item/weapon/grab) || istype(r_hand, /obj/item/weapon/grab)
	if (limb_stance_item && l_hand != limb_stance_item && r_hand != limb_stance_item)
		return FALSE
	if (limb_stance == "look far" || limb_stance == "shade eyes")
		return looking || (limb_stance_until && world.time < limb_stance_until)
	if (limb_stance == "aim" || limb_stance == "draw")
		if (looking)
			return TRUE
		if (aiming && aiming.aiming_at && aiming.aiming_with == limb_stance_item)
			return TRUE
	return !limb_stance_until || world.time < limb_stance_until

/// Returns the pose of the stance kept up for a facing.
/mob/living/human/proc/limb_stance_pose(way)
	var/list/moves = limb_act_moves(limb_stance_act(), way, limb_stance_item ? l_hand == limb_stance_item : hand)
	if (!moves)
		return list()
	var/list/last = moves[moves.len]
	return last[3]

/// Returns the act whose last pose the stance is.
/mob/living/human/proc/limb_stance_act()
	switch (limb_stance)
		if ("aim")
			return limb_gun_hold(limb_stance_item, !!(l_hand && r_hand))
		if ("grip")
			var/obj/item/weapon/grab/G = istype(r_hand, /obj/item/weapon/grab) ? r_hand : l_hand
			if (istype(G) && G.carrying)
				return "shoulder"
			return istype(G) && G.state >= GRAB_NECK ? "choke" : "grip"
	return limb_stance

#undef STANCE_LOOK
