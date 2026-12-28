// Short movements and held stances of the upper body, which go on over a walk or a chair
// (rig: dancing.dm, gaits: limb_gaits.dm).
//
// An act is one movement from start to end: a blow, a wave, a hand to the hat.
// Standing, the whole body does it; walking, the legs go on and only the trunk,
// head and arms do. A stance is a pose kept up for as long as something is true:
// a rifle at the shoulder, a book held open. Acts play over a stance.
//
// A held thing can be pointed ("aim" and "angle" in a pose). In-hand pictures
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
	/// When the arms are down again after an act or a stance.
	var/lowered = 0

/mob/living/human
	/// The stance kept up now (limb_stance_pose), the thing it is for, and when it ends if nothing else ends it.
	var/tmp/limb_stance = null
	var/tmp/obj/item/limb_stance_item = null
	var/tmp/limb_stance_until = 0

/// Returns "gun" or "haft" for a thing with a barrel or a head across its handle, or null for one that points where its far end is.
/proc/limb_held_kind(obj/item/I)
	if (!I)
		return null
	if (istype(I, /obj/item/weapon/gun))
		return istype(I, /obj/item/weapon/gun/projectile/bow) ? null : "gun"
	return is_tool(I, TOOL_HATCHET) || istype(I, /obj/item/weapon/material/halberd) || findtext("[I.type]", "axe") ? "haft" : null

// In-hand pictures are cut away where a standing body hides them: most of a sword
// seen from behind, the middle of a rifle in the far hand. A thing on the move
// shows the picture from the other side instead, turned over left to right. A bow
// is whole from the front only.
/// Returns the facing whose picture is drawn in a hand.
/obj/effect/dance_rig/held_look(s)
	if (!held_moving(s))
		return facing
	if (istype(s == "r" ? dancer.r_hand : dancer.l_hand, /obj/item/weapon/gun/projectile/bow))
		return SOUTH
	if (facing == NORTH || facing == (s == "r" ? WEST : EAST))
		return turn(facing, 180)
	return facing

/// Returns TRUE when a hand holds its thing on the far side of the body, which then hides part of it.
/obj/effect/dance_rig/proc/held_behind(s)
	return held_moving(s) && (facing == NORTH || facing == (s == "r" ? WEST : EAST))

/// Returns TRUE when the picture in a hand is turned over left to right.
/obj/effect/dance_rig/held_over(s)
	if (!held_moving(s))
		return FALSE
	if (istype(s == "r" ? dancer.r_hand : dancer.l_hand, /obj/item/weapon/gun/projectile/bow))
		return facing == NORTH || facing == (s == "r" ? EAST : WEST) // the string towards the archer
	return facing == NORTH || facing == (s == "r" ? WEST : EAST)

/// Returns TRUE while an act, a stance or timed work moves what is in a hand, until the arms are down again, and for whoever rests on the ground, whose body hides other parts of it.
/obj/effect/dance_rig/proc/held_moving(s)
	return dancer && (acting || holding || on_ground || world.time < lowered || (mode == LIMBS_WORK && !work_over)) && !(s in strapped)

/// Returns the transform of a held thing pointed at an angle, part of the way from the turn the arm gives it. slide is how many pixels farther it reaches out of the hand.
/obj/effect/dance_rig/held_pointed(s, list/hold, list/at, turn, amount, angle, sign, slide)
	var/image/I = dancer ? held_images[s] : null
	if (!istype(I) || !holds[s])
		return limb_joint_matrix(hold[1], hold[2], at, turn)
	var/side = facing & (EAST | WEST)
	var/obj/item/thing = s == "r" ? dancer.r_hand : dancer.l_hand
	if (!thing)
		return limb_joint_matrix(hold[1], hold[2], at, turn)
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
	if (slide && read[3])
		length *= 1 + slide * amount / read[3] // drawn longer, so that no gap opens where the hand was
	if (width == 1 && length == 1)
		return limb_joint_matrix(hold[1], hold[2], at, turn)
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
				R.pose = R.gait_pose(gait, gait_phase() * 45)
	else if (mode == LIMBS_SEAT)
		if (!holding)
			keep_seat()
		grip = 1
	else
		start(LIMBS_ONCE, hold)
		if (facing != limb_facing(dancer.dir))
			face_all(limb_facing(dancer.dir))
	held_again()
	var/list/moves = limb_act_moves(name, facing, left)
	if (!length(moves))
		acting = FALSE
		arms_free()
		return
	for (var/i = 1 to moves.len)
		var/list/move = moves[i]
		for (var/obj/effect/dance_rig/R in rigs())
			var/list/seen = (R == src) ? move : limb_act_moves(name, R.facing, left)[i]
			R.strike(seen[3], move[1], move[2], mode == LIMBS_ONCE ? null : "upper")
		sleep(move[1])
		if (me != act_run || !dancer)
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
			if (R.seat_pose)
				R.strike(R.seat_pose, 3, "out", "upper")
		held_lowered()
	else if (mode == LIMBS_ONCE)
		lowered = world.time + 3
		rest(3)

/// Shows what a sitter holds the way it lies in a hand at rest again, once the arms are down.
/obj/effect/dance_rig/proc/held_lowered()
	set waitfor = FALSE
	sleep(3)
	if (dancer && mode == LIMBS_SEAT && !arms_busy() && world.time >= lowered)
		held_again()

/// Remembers how the sitter sits, for when the arms are done with something else.
/obj/effect/dance_rig/proc/keep_seat()
	if (low)
		return // settle_down() has said how they rest, also while they are still on the way there
	for (var/obj/effect/dance_rig/R in rigs())
		R.seat_pose = R.pose

// An act for the old facing ends, and a stance is struck again.
/obj/effect/dance_rig/turned_away()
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
	while (me == hold_run && dancer && dancer.limb_stance_ok())
		if (mode == LIMBS_IDLE)
			start(LIMBS_ONCE)
		if (mode == LIMBS_DANCE)
			break
		if (mode != LIMBS_ONCE && mode != LIMBS_GAIT && mode != LIMBS_SEAT)
			hold_shown = null // work comes first, then the stance again
			sleep(STANCE_LOOK)
			continue
		var/way = limb_facing(dancer.dir)
		var/stance_act = dancer.limb_stance_act()
		var/left = dancer.limb_stance_item ? (dancer.l_hand == dancer.limb_stance_item) : dancer.hand
		var/key = "[stance_act]-[way]-[left]"
		if (!acting && hold_shown != key)
			if (mode == LIMBS_ONCE && facing != way)
				face_all(way)
			if (facing == way)
				if (mode == LIMBS_SEAT)
					grip = 1
				for (var/obj/effect/dance_rig/R in rigs())
					R.strike(dancer.limb_stance_pose(R.facing, stance_act, left), 2, "out", mode == LIMBS_ONCE ? null : "upper")
				hold_shown = key
		sleep(STANCE_LOOK)
	if (me != hold_run)
		return
	holding = FALSE
	if (dancer)
		dancer.limb_stance = null
		SET_WEAK_ON(dancer, limb_stance_item, null)
	if (!acting)
		arms_free()

/// Returns TRUE when an act or a stance may start.
/mob/living/human/proc/limbs_free()
	if (lying || prone || riding || pulledby || handcuffed || limb_music || !body_motion_watched() || !limbs_can())
		return FALSE
	if (buckled || ground_rest)
		return limb_sits() && (!dance_rig || dance_rig.mode == LIMBS_SEAT || (ground_rest && dance_rig.mode == LIMBS_IDLE))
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
		var/obj/effect/dance_rig/R = limbs()
		if (!R)
			return FALSE
		R.keep_stance()
	return TRUE

/// Ends a stance, or any stance when none is named.
/mob/living/human/proc/limb_release(stance)
	if (!stance || limb_stance == stance)
		limb_stance = null
		SET_WEAK(limb_stance_item, null)

// The acts any game's people make are the core's (core/core/modules/limbs/limb_moves*.dm,
// which also say how a movement is written). These are Civ13's own.
/datum/core_hooks/civ13/limb_act_moves(act)
	return limb_drill_moves(act) || limb_struck_moves(act) || limb_dead_moves(act)

/// Plays a named act with the active hand, or the hand asked for. hold is the grip on held things. Returns TRUE when it plays.
/mob/living/human/proc/limb_act(act, left = hand, hold = 1)
	if (!limbs_free())
		return FALSE
	if (!limb_act_moves(act, limb_facing(dir), left))
		return FALSE
	limb_release("hands up")
	var/obj/effect/dance_rig/R = limbs()
	if (!R)
		return FALSE
	R.act(act, left, hold)
	return TRUE

/// Returns TRUE while the stance kept up still has its reason.
/mob/living/human/proc/limb_stance_ok()
	if (!limb_stance || stat || lying || prone || riding || (buckled && !limb_sits()) || pulledby || handcuffed || limb_music || !limbs_can())
		return FALSE
	if (limb_stance == "grip")
		return istype(l_hand, /obj/item/weapon/grab) || istype(r_hand, /obj/item/weapon/grab)
	if (limb_stance_item && l_hand != limb_stance_item && r_hand != limb_stance_item)
		return FALSE
	if (limb_stance == "look far" || limb_stance == "shade eyes")
		return looking || (limb_stance_until && world.time < limb_stance_until)
	// At a toilet or a urinal until they walk off (furniture_use.dm).
	if ((limb_stance == "sit on" || limb_stance == "stand at") && l_move_time > limb_stance_until - FIXTURE_TIME)
		return FALSE
	if (limb_stance == "aim" || limb_stance == "draw")
		if (looking)
			return TRUE
		if (aiming && aiming.aiming_at && aiming.aiming_with == limb_stance_item)
			return TRUE
	return !limb_stance_until || world.time < limb_stance_until

/// Returns the pose of the stance kept up for a facing.
/mob/living/human/proc/limb_stance_pose(way, stance_act = limb_stance_act(), left = limb_stance_item ? l_hand == limb_stance_item : hand)
	var/list/moves = limb_act_moves(stance_act, way, left)
	if (!length(moves))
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
