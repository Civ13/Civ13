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
	return !(joint in list("r_thigh", "l_thigh", "r_shin", "l_shin", "skirt"))

/// Returns the pose now with one half of the body from another pose.
/obj/effect/dance_rig/proc/half_pose(list/target, half)
	var/static/list/upper = list("lean", "head", "nod", "tip", "r_arm", "r_elbow", "l_arm", "l_elbow", "r_ashort", "l_ashort", "r_aim", "l_aim", "r_angle", "l_angle")
	var/list/P = half == "upper" ? pose.Copy() : target.Copy()
	var/list/arms = half == "upper" ? target : pose
	for (var/k in upper)
		P[k] = arms[k]
	return P

/// Icon, state and facing = degrees clockwise from straight up that a held picture points.
var/global/list/limb_axis_cache = null

/// Returns the way a held picture points from where it is held, in degrees clockwise from straight up.
/proc/limb_held_axis(image/I, facing, list/hold, gun)
	if (!I || !I.icon)
		return 0
	var/key = "\ref[I.icon]-[I.icon_state]-[facing]-[hold[1]]-[hold[2]]"
	LAZYINITLIST(limb_axis_cache)
	if (isnull(limb_axis_cache[key]))
		var/icon/held = icon(I.icon, I.icon_state, facing, 1)
		var/ahead = facing == EAST ? 1 : (facing == WEST ? -1 : 0)
		var/best = 0
		var/found = 0
		for (var/px = 1 to 32)
			for (var/py = 1 to 32)
				if (!held.GetPixel(px, py))
					continue
				var/dx = px - 16.5 + I.pixel_x - hold[1]
				var/dy = py - 16.5 + I.pixel_y - hold[2]
				var/far = sqrt(dx * dx + dy * dy)
				// The muzzle is ahead of the hand and the stock behind it; a blade is above the hand and its pommel below.
				if (gun ? dx * ahead < 0 : dy < 0)
					far *= 0.6
				if (far > best)
					best = far
					found = dx || dy ? 90 - limb_atan(dx, dy) : 0
		limb_axis_cache[key] = found
	return limb_axis_cache[key]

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
		return facing == NORTH || facing == EAST
	return facing == NORTH || facing == (s == "r" ? WEST : EAST)

/// Returns TRUE while an act or a stance moves what is in a hand, until the arms are down again.
/obj/effect/dance_rig/proc/held_moving(s)
	return owner && (acting || holding || world.time < lowered || (mode == LIMBS_WORK && findtext(dance, "forms ") == 1)) && !shield_on(s)

/// Puts what is held in the hands at once, after the pictures were turned over or back.
/obj/effect/dance_rig/proc/held_snap()
	var/list/at = pose_matrices(pose)
	for (var/s in list("r", "l"))
		var/obj/effect/dance_piece/P = pieces["[s]_held"]
		animate(P)
		P.transform = at["[s]_held"]

/// Finds the holds again as an act or a stance begins or ends.
/obj/effect/dance_rig/proc/held_again()
	var/obj/effect/dance_piece/R = pieces["r_held"]
	var/obj/effect/dance_piece/L = pieces["l_held"]
	var/was = "[R.dir][L.dir]"
	find_holds()
	if (was != "[R.dir][L.dir]")
		held_snap()

/// Returns the transform of a held thing pointed at an angle, part of the way from the turn the arm gives it.
/obj/effect/dance_rig/proc/held_pointed(s, list/hold, list/at, turn, amount, angle, sign)
	var/image/I = owner ? owner.dance_held_overlay(s == "r") : null
	if (!istype(I) || !holds[s])
		return dance_joint_matrix(hold[1], hold[2], at, turn)
	var/side = facing & (EAST | WEST)
	var/obj/item/thing = s == "r" ? owner.r_hand : owner.l_hand
	var/gun = istype(thing, /obj/item/weapon/gun) && !istype(thing, /obj/item/weapon/gun/projectile/bow)
	var/over = held_over(s) ? -1 : 1
	var/axis = over * limb_held_axis(I, held_look(s), list(over * hold[1], hold[2]), gun)
	var/to_way
	switch (facing)
		if (EAST)
			to_way = 90 - angle
		if (WEST)
			to_way = angle - 90
		if (NORTH)
			to_way = -sign * angle
		else
			to_way = 180 + sign * angle
	var/want = to_way - axis
	while (want - turn > 180)
		want -= 360
	while (want - turn < -180)
		want += 360
	turn += (want - turn) * amount
	if (side)
		return dance_joint_matrix(hold[1], hold[2], at, turn)
	// Pointed at or away from the viewer, a long thing is seen shorter.
	var/matrix/M = matrix()
	M.Translate(-hold[1], -hold[2])
	M.Turn(-axis)
	M.Scale(1, 1 - 0.3 * amount * max(0, cos(angle)))
	M.Turn(axis + turn)
	M.Translate(at[1], at[2])
	return M

/// Plays one movement, a list of list(time, easing, pose), over whatever the legs do.
/obj/effect/dance_rig/proc/act(list/moves, hold = 1)
	set waitfor = FALSE
	var/me = ++act_run
	acting = TRUE
	act_began = world.time
	if (mode == LIMBS_GAIT)
		if (!holding)
			pose = limb_gait_pose(gait, gait_phase() * 45, facing)
	else if (mode == LIMBS_SEAT)
		if (!holding)
			seat_pose = pose
		grip = 1
	else
		run++
		mode = LIMBS_ONCE
		grip = hold
		leave_group()
		if (facing != dance_facing(owner.dir))
			face(dance_facing(owner.dir))
			settle()
	held_again()
	for (var/list/move in moves)
		strike(move[3], move[1], move[2], mode == LIMBS_ONCE ? null : "upper")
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
		strike(seat_pose, 3, "out", "upper")
	else if (mode == LIMBS_ONCE)
		lowered = world.time + 3
		rest(3)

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
		seat_pose = pose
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
				face(way)
				settle()
			if (facing == way)
				if (mode == LIMBS_SEAT)
					grip = 1
				strike(owner.limb_stance_pose(way), 2, "out", mode == LIMBS_ONCE ? null : "upper")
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
		var/list/written = limb_fight_moves(act) || limb_gun_moves(act) || limb_gesture_moves(act) || limb_handling_moves(act) || limb_drill_moves(act)
		var/list/moves = list()
		for (var/list/move in written)
			moves += list(list(move[1], move[2], limb_faced(move[3], move[4], move.len > 4 ? move[5] : null, way, left)))
		limb_act_cache[key] = moves
	var/list/found = limb_act_cache[key]
	return found.len ? found : null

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
	if (way == NORTH)
		// Seen from behind, left and right of the screen change places; limbs are told by side, leans by the screen.
		P = P.Copy()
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

/// Plays a named act with the active hand, or the hand asked for. Returns TRUE when it plays.
/mob/living/human/proc/limb_act(act, left = hand)
	if (!limbs_free())
		return FALSE
	var/list/moves = limb_act_moves(act, dance_facing(dir), left)
	if (!moves)
		return FALSE
	limb_release("hands up")
	var/obj/effect/dance_rig/R = limb_rig()
	R.act(moves)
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
