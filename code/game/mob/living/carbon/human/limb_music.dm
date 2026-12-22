// Playing instruments with moving limbs (rig: dancing.dm). A song moves the
// player's hands note by note, whichever way they stand and also on the march;
// the instrument itself is drawn from its own picture, where it is played.
//
// instrument_song.dm calls limb_music_beat() for every beat, the instruments
// that play one tune at a time call limb_music_tune(), and bells and gongs call
// limb_music_strike(). A new instrument only needs a line in limb_music_kind().

/// How long after the last note the instrument is lowered, in tenths of a second.
#define MUSIC_LOWERED 15
/// The shortest stroke, however fast the notes come.
#define MUSIC_STROKE 1.4

/mob/living/human
	/// How the instrument being played is played (limb_music_kind), or null.
	var/tmp/limb_music = null
	/// The instrument being played.
	var/tmp/obj/limb_music_from = null
	/// When the last note sounded, when the next stroke may start, and how many strokes there were.
	var/tmp/limb_music_note = 0
	var/tmp/limb_music_ready = 0
	var/tmp/limb_music_strokes = 0

/// Returns how an instrument is played, or null for anything else.
/proc/limb_music_kind(obj/I)
	if (istype(I, /obj/item/violin))
		return "fiddle"
	if (istype(I, /obj/item/shamisen/era/harp) || istype(I, /obj/item/shamisen/era/lyre))
		return "harp"
	if (istype(I, /obj/item/shamisen))
		return "strings"
	if (istype(I, /obj/item/trombone) || istype(I, /obj/item/field_music/bugle))
		return "trumpet"
	if (istype(I, /obj/item/field_music/fife))
		return "fife"
	if (istype(I, /obj/item/stone_age_instrument/bone_flute))
		return "pipe"
	if (istype(I, /obj/item/field_music/drum))
		return "drum"
	if (istype(I, /obj/item/stone_age_instrument/frame_drum))
		return "frame drum"
	if (istype(I, /obj/item/weapon/horn))
		return "horn"
	if (istype(I, /obj/item/weapon/whistle))
		return "whistle"
	if (istype(I, /obj/structure/piano))
		return "keys"
	if (istype(I, /obj/structure/concert/drum_kit))
		return "kit"
	return null

/// Returns the degrees the long side of an instrument's own picture is turned anticlockwise from lying with its far end to the right.
/proc/limb_music_lie(obj/I)
	if (istype(I, /obj/item/violin))
		return 90
	if (istype(I, /obj/item/shamisen/era/lute) || istype(I, /obj/item/shamisen/era/guitar/electric))
		return 45
	if (istype(I, /obj/item/shamisen/era/guitar))
		return 90
	if (istype(I, /obj/item/shamisen/era/harp) || istype(I, /obj/item/shamisen/era/lyre))
		return 0
	if (istype(I, /obj/item/shamisen))
		return 135
	if (istype(I, /obj/item/field_music/fife) || istype(I, /obj/item/stone_age_instrument/bone_flute))
		return 45
	return 0

/// Returns where an instrument is while it is played: list(joint it goes with, x, y, degrees its far end points anticlockwise from
/// the right, size), seen from the front or, when side is set, from its right side. Null for one that stays where it is.
/proc/limb_music_place(kind, side)
	switch (kind)
		if ("fiddle")
			return side ? list("torso", 6, 4, 8, 0.45) : list("torso", 7, 4, -4, 0.5)
		if ("strings")
			return side ? list("torso", 4, -2, 38, 0.55) : list("torso", 2, -2.5, 24, 0.62)
		if ("harp")
			return side ? list("torso", 5, 0, 0, 0.5) : list("torso", 1, -0.5, 0, 0.5)
		if ("trumpet")
			return side ? list("head", 11, 6.5, 6, 0.5) : list("head", 5, 5.5, -12, 0.5)
		if ("fife")
			return side ? list("head", 6, 6, 0, 0.35) : list("head", -6, 6, 176, 0.5)
		if ("pipe")
			return side ? list("head", 7, 3, -42, 0.45) : list("head", 0, 2, -90, 0.45)
		if ("horn")
			return side ? list("head", 10, 8, 14, 0.5) : list("head", 6, 7, 14, 0.5)
		if ("whistle")
			return side ? list("head", 6, 6.5, 0, 0.25) : list("head", 0, 5.5, 0, 0.25)
		if ("drum")
			return side ? list("torso", 6, -6, 0, 0.5) : list("torso", 0, -6.5, 0, 0.55)
		if ("frame drum")
			return side ? list("torso", 7, 0, 0, 0.45) : list("torso", 4, -0.5, 0, 0.5)
	return null

/// Returns what else a kind of music needs in the hands, as hand = list(length, degrees anticlockwise from the right, colour): a bow or drumsticks.
/proc/limb_music_sticks(kind, side)
	switch (kind)
		if ("fiddle")
			return list("r" = list(15, side ? 74 : 40, "#7a4a22"))
		if ("kit")
			return side ? list("r" = list(9, -18, "#caa468"), "l" = list(9, -18, "#caa468")) : list("r" = list(9, 214, "#caa468"), "l" = list(9, -34, "#caa468"))
		if ("drum")
			return side ? list("r" = list(7, -24, "#caa468"), "l" = list(7, -24, "#caa468")) : list("r" = list(7, -30, "#caa468"), "l" = list(7, 210, "#caa468"))
	return list()

/// Returns the strokes of a kind of music, played one for each note in turn: a list of poses.
/proc/limb_music_poses(kind, facing)
	var/side = facing & (EAST | WEST)
	var/f = facing == WEST ? -1 : 1
	switch (kind)
		if ("fiddle")
			// The neck in the left hand, the bow drawn across and back.
			if (side)
				return list(
					dance_pose(ra = 44, re = 84, la = 74, le = 26, head = 5 * f, lean = 2 * f),
					dance_pose(ra = 76, re = 34, la = 74, le = 26, head = 5 * f, lean = -1 * f))
			return list(
				dance_pose(ra = 30, re = -112, la = 82, le = 14, head = 7, lean = 2, hip = -0.5),
				dance_pose(ra = -16, re = -104, la = 82, le = 14, head = 7, lean = -1, hip = 0.5))
		if ("strings")
			// A strum down and up, the other hand moving along the neck.
			if (side)
				return list(
					dance_pose(ra = 26, re = 52, la = 56, le = 46, nod = 0.5),
					dance_pose(ra = 34, re = 70, la = 56, le = 46, nod = 0.5),
					dance_pose(ra = 26, re = 52, la = 64, le = 40, lean = -2 * f),
					dance_pose(ra = 34, re = 70, la = 64, le = 40, lean = -2 * f))
			return list(
				dance_pose(ra = 12, re = -62, la = 34, le = -160, head = 4, nod = 0.5),
				dance_pose(ra = 22, re = -92, la = 34, le = -160, head = 4, nod = 0.5),
				dance_pose(ra = 12, re = -62, la = 44, le = -176, hip = 1, head = 2),
				dance_pose(ra = 22, re = -92, la = 44, le = -176, hip = 1, head = 2))
		if ("harp")
			// The two hands pluck in turn from either side.
			if (side)
				return list(
					dance_pose(ra = 42, re = 56, la = 62, le = 30, lean = 2 * f),
					dance_pose(ra = 50, re = 34, la = 54, le = 58, lean = 2 * f),
					dance_pose(ra = 38, re = 72, la = 62, le = 30),
					dance_pose(ra = 50, re = 34, la = 50, le = 74))
			return list(
				dance_pose(ra = 26, re = -112, la = 40, le = -132, head = 3, nod = 0.5),
				dance_pose(ra = 38, re = -134, la = 30, le = -112, head = 3, nod = 0.5),
				dance_pose(ra = 22, re = -96, la = 40, le = -132, head = -2),
				dance_pose(ra = 38, re = -134, la = 26, le = -96, head = -2))
		if ("trumpet")
			if (side)
				return list(
					dance_pose(ra = 74, re = 38, la = 82, le = 20, lean = -4 * f),
					dance_pose(ra = 78, re = 42, la = 86, le = 22, lean = -6 * f, head = -2 * f))
			return list(
				dance_pose(ra = -28, re = -108, la = 32, le = -178, lean = -2),
				dance_pose(ra = -24, re = -116, la = 36, le = -182, lean = -3, head = -3))
		if ("fife")
			if (side)
				return list(
					dance_pose(ra = 66, re = 60, la = 72, le = 48),
					dance_pose(ra = 70, re = 62, la = 70, le = 54, nod = 0.5))
			return list(
				dance_pose(ra = 62, re = 104, la = -34, le = -112, head = -4),
				dance_pose(ra = 66, re = 108, la = -30, le = -116, head = -6, nod = 0.5))
		if ("pipe")
			if (side)
				return list(
					dance_pose(ra = 56, re = 50, la = 68, le = 28, nod = 0.5),
					dance_pose(ra = 60, re = 44, la = 64, le = 36, nod = 1, lean = 2 * f))
			return list(
				dance_pose(ra = -8, re = -100, la = -4, le = -80, nod = 0.5, hip = -0.5),
				dance_pose(ra = -4, re = -92, la = -8, le = -92, nod = 1, hip = 0.5))
		if ("horn")
			return list(side ? dance_pose(ra = 82, re = 46, la = -14, le = 20, lean = -8 * f, rl = 10, ll = -12) : dance_pose(ra = -28, re = -116, la = 24, le = -40, lean = -5, rl = 10, ll = 10))
		if ("whistle")
			return list(side ? dance_pose(ra = 58, re = 88, lean = -3 * f) : dance_pose(ra = 34, re = -186, la = 12, nod = -0.5))
		if ("drum")
			if (side)
				return list(
					dance_pose(ra = 42, re = 24, la = 48, le = 62, lean = -2 * f),
					dance_pose(ra = 48, re = 62, la = 42, le = 24, lean = -2 * f))
			return list(
				dance_pose(ra = 22, re = -52, la = 34, le = -118),
				dance_pose(ra = 34, re = -118, la = 22, le = -52))
		if ("kit")
			// One hand on the cymbals to the side, the other on the drums in front, then a reach for the crash.
			if (side)
				return list(
					dance_pose(ra = 62, re = 34, la = 40, le = 30, nod = 0.5),
					dance_pose(ra = 48, re = 12, la = 58, le = 52, lean = 3 * f),
					dance_pose(ra = 62, re = 34, la = 40, le = 30, nod = 0.5),
					dance_pose(ra = 96, re = 26, la = 52, le = 40, lean = -3 * f, head = -4 * f))
			return list(
				dance_pose(ra = 58, re = -34, la = 34, le = -58, nod = 0.5),
				dance_pose(ra = 44, re = -10, la = 48, le = -96, hip = 0.5),
				dance_pose(ra = 58, re = -34, la = 30, le = -40, nod = 0.5, head = 3),
				dance_pose(ra = 36, re = -70, la = 98, le = -20, lean = 3, head = -4))
		if ("frame drum")
			if (side)
				return list(
					dance_pose(ra = 60, re = 22, la = 62, le = 24),
					dance_pose(ra = 46, re = 74, la = 62, le = 24, lean = -2 * f))
			return list(
				dance_pose(ra = 0, re = -92, la = 26, le = -94, hip = 0.5),
				dance_pose(ra = 34, re = -70, la = 26, le = -94, hip = -0.5, head = 3))
		if ("keys")
			if (side)
				return list(
					dance_pose(ra = 56, re = 34, la = 64, le = 14, lean = 5 * f),
					dance_pose(ra = 62, re = 16, la = 58, le = 34, lean = 5 * f, nod = 0.5),
					dance_pose(ra = 48, re = 46, la = 64, le = 14, lean = 3 * f),
					dance_pose(ra = 62, re = 16, la = 50, le = 46, lean = 7 * f, nod = 0.5))
			return list(
				dance_pose(ra = 24, re = -72, la = 34, le = -104, nod = 0.5),
				dance_pose(ra = 34, re = -104, la = 24, le = -72, nod = 0.5, hip = 0.5),
				dance_pose(ra = 40, re = -60, la = 34, le = -104, lean = -3),
				dance_pose(ra = 34, re = -104, la = 40, le = -60, lean = 3))
	return null

// ---- The music ----

/// Returns the person playing an instrument: whoever holds it, or stands or sits facing it.
/proc/limb_music_player(obj/I)
	if (!istype(I, /obj/structure))
		return ishuman(I.loc) ? I.loc : null
	for (var/mob/living/human/H in range(1, I))
		if (!H.lying && H.stat == CONSCIOUS && get_step(H, H.dir) == I.loc && !storey_out_of_reach(I, H))
			return H
	return null

/// Shows one beat of a song on instrument I. length is in tenths of a second.
/proc/limb_music_beat(obj/I, length)
	var/mob/living/human/H = limb_music_player(I)
	if (H)
		H.limb_play_note(I, length)

/// Plays instrument I for time tenths of a second, a stroke every beat, for a tune or a call with no notes of its own.
/proc/limb_music_tune(obj/I, mob/living/human/H, time, beat = 4)
	set waitfor = FALSE
	if (!istype(H))
		return
	var/until = world.time + time
	while (world.time < until && !QDELETED(H) && !QDELETED(I) && I.loc == H)
		H.limb_play_note(I, beat)
		sleep(beat)
	if (!QDELETED(H) && H.limb_music_from == I)
		H.limb_music_stop()

/// Moves the hands for one note on I, unless the limbs are busy or cannot be seen.
/mob/living/human/proc/limb_play_note(obj/I, length)
	var/kind = limb_music_kind(I)
	if (!kind || lying || prone || riding || pulledby || !body_motion_watched() || !limbs_can())
		return FALSE
	if (dance_rig && dance_rig.mode != LIMBS_IDLE && dance_rig.mode != LIMBS_GAIT && dance_rig.mode != LIMBS_MUSIC)
		return FALSE
	limb_music_note = world.time
	var/obj/effect/dance_rig/R = limb_rig()
	if (limb_music != kind || limb_music_from != I)
		var/watched = !!limb_music
		limb_music = kind
		SET_WEAK(limb_music_from, I)
		R.gait = null // the next step starts a walk with the hands on the instrument
		if (!watched)
			limb_music_watch()
	if (R.mode == LIMBS_GAIT || world.time < limb_music_ready)
		return TRUE
	var/time = max(MUSIC_STROKE, min(6, length))
	limb_music_ready = world.time + time - world.tick_lag / 2
	R.play_stroke(time)
	return TRUE

/// Lowers the instrument when the music has stopped or it is out of reach.
/mob/living/human/proc/limb_music_watch()
	set waitfor = FALSE
	while (limb_music)
		sleep(5)
		if (QDELETED(src) || !limb_music)
			return
		var/gone = QDELETED(limb_music_from) || (istype(limb_music_from, /obj/item) && limb_music_from.loc != src)
		if (gone || world.time > limb_music_note + MUSIC_LOWERED)
			limb_music_stop()

/// Lowers the instrument.
/mob/living/human/proc/limb_music_stop()
	limb_music = null
	SET_WEAK(limb_music_from, null)
	if (!dance_rig)
		return
	dance_rig.gait = null
	if (dance_rig.mode == LIMBS_MUSIC)
		dance_rig.rest(3)
	else
		dance_rig.find_holds()

/// Plays one stroke, over time.
/obj/effect/dance_rig/proc/play_stroke(time)
	if (mode != LIMBS_MUSIC)
		leave_group()
		run++
		mode = LIMBS_MUSIC
		grip = 1
		face(dance_facing(owner.dir))
		settle()
	else if (facing != dance_facing(owner.dir))
		face(dance_facing(owner.dir))
		settle()
	else if (!pieces["tune"] || pieces["tune"].alpha == 0)
		find_holds()
	var/list/poses = limb_music_poses(owner.limb_music, facing)
	var/list/P = poses[owner.limb_music_strokes++ % poses.len + 1]
	if (owner.buckled)
		for (var/k in list("r_leg", "r_knee", "l_leg", "l_knee", "hop", "hip"))
			P[k] = 0
	strike(P, time, "out")

/// Returns TRUE while the instrument is up: during a note, between two of them, and on the march.
/obj/effect/dance_rig/proc/playing_music()
	return owner && owner.limb_music && (mode == LIMBS_MUSIC || mode == LIMBS_GAIT)

/// Puts a gait's arms on the instrument. The strokes follow the steps.
/obj/effect/dance_rig/proc/gait_with_music(list/P, angle)
	var/list/poses = limb_music_poses(owner.limb_music, facing)
	var/list/one = poses[1]
	var/list/other = poses[min(2, poses.len)]
	var/t = (1 + sin(angle * 2)) / 2
	for (var/k in list("r_arm", "r_elbow", "l_arm", "l_elbow"))
		P[k] = one[k] + (other[k] - one[k]) * t
	P["r_ashort"] = 0
	P["l_ashort"] = 0
	return P

/// Shows the instrument, bow and drumsticks while they are played and takes them away after. Held things are out of sight meanwhile.
/obj/effect/dance_rig/proc/place_music()
	var/kind = playing_music() ? owner.limb_music : null
	var/obj/I = kind ? owner.limb_music_from : null
	if (!kind && !pieces["tune"])
		return
	var/side = facing & (EAST | WEST)
	for (var/part in list("tune", "r_stick", "l_stick"))
		var/obj/effect/dance_piece/P = pieces[part]
		if (!P)
			P = new(null)
			P.joint = part
			pieces[part] = P
			body.vis_contents += P
		P.alpha = 0
	if (!kind)
		return
	var/list/hands = kind == "keys" ? list() : list("r_held", "l_held")
	for (var/part in hands)
		var/obj/effect/dance_piece/P = pieces[part]
		P.alpha = 0
	// Seen from behind, the player is in front of it all.
	var/layer_at = base_layer + 0.00005
	if (facing != NORTH)
		var/obj/effect/dance_piece/near = pieces[facing == WEST ? "l_upper" : "r_upper"]
		layer_at = near.layer - 0.00005
		if (facing == SOUTH)
			for (var/part in list("l_upper", "r_fore", "l_fore"))
				near = pieces[part]
				layer_at = min(layer_at, near.layer - 0.00005)
	if (limb_music_place(kind, side))
		var/obj/effect/dance_piece/P = pieces["tune"]
		P.icon = I.icon
		P.icon_state = I.icon_state
		P.color = I.color
		P.dir = SOUTH
		P.layer = layer_at
		P.alpha = 255
	var/list/sticks = limb_music_sticks(kind, side)
	for (var/s in sticks)
		var/list/stick = sticks[s]
		var/obj/effect/dance_piece/P = pieces["[s]_stick"]
		P.icon = 'icons/effects/dance_masks.dmi'
		P.icon_state = "solid"
		P.dir = SOUTH
		P.color = stick[3]
		P.layer = layer_at + (facing == NORTH ? 0.00001 : 0.00002)
		P.alpha = 255

/// Returns the transform of an instrument that goes with a joint now at at.
/obj/effect/dance_rig/proc/music_matrix(list/out)
	var/side = facing & (EAST | WEST)
	var/list/place = limb_music_place(owner.limb_music, side)
	if (!place)
		return matrix()
	// The pictures are drawn for one side; the other way round they are turned over.
	var/flip = facing == NORTH || facing == WEST
	var/matrix/M = matrix()
	M.Turn(limb_music_lie(owner.limb_music_from) - place[4])
	M.Scale(flip ? -place[5] : place[5], place[5])
	M.Translate(flip ? -place[2] : place[2], place[3])
	return M * out[place[1]]

/// Returns the transform of a bow or a stick held at the point hand.
/obj/effect/dance_rig/proc/stick_matrix(s, list/hand)
	var/side = facing & (EAST | WEST)
	var/list/sticks = limb_music_sticks(owner.limb_music, side)
	var/list/stick = sticks[s]
	if (!stick)
		return matrix()
	var/matrix/M = matrix()
	M.Scale(stick[1] / 32, 1 / 32)
	M.Translate(stick[1] / 2 - 1, 0)
	M.Turn(-stick[2])
	if (facing == NORTH || facing == WEST)
		M.Scale(-1, 1)
	M.Translate(hand[1], hand[2])
	return M

// ---- Bells and gongs ----

/// Swings the arms once for something struck, rung or pulled: "gong", "rope", "handbell" or "tap".
/mob/living/human/proc/limb_music_strike(kind, left_handed = FALSE)
	var/way = dance_facing(dir)
	var/side = way & (EAST | WEST)
	var/f = way == WEST ? -1 : 1
	var/list/moves = null
	switch (kind)
		if ("gong")
			var/list/back = side ? dance_pose(ra = -40, re = 60, la = 20, lean = -8 * f, rl = 18, rk = -10, ll = -16) : dance_pose(ra = 96, re = 50, la = 14, lean = 7, rl = 12, ll = 12)
			var/list/blow = side ? dance_pose(ra = 88, re = 12, la = -10, lean = 12 * f, rl = 24, rk = -16, ll = -20) : dance_pose(ra = 30, re = -70, la = 20, lean = -6, nod = 1, rl = 12, ll = 12)
			moves = list(list(3, "ease", back), list(1.2, "in", blow), list(2, "line", blow))
		if ("rope")
			var/list/up = side ? dance_pose(ra = 158, re = 14, la = 150, le = 18, lean = -3 * f, head = -8 * f) : dance_pose(ra = 172, re = 14, la = 172, le = 14, nod = -1)
			var/list/down = side ? dance_pose(ra = 40, re = 70, la = 36, le = 66, lean = 12 * f, rl = 34, rk = -48, ll = 14, lk = -44) : dance_pose(ra = 24, re = -110, la = 24, le = -110, nod = 1.5, rl = 26, rk = -46, ll = 26, lk = -46)
			moves = list(list(2.5, "ease", up), list(2.5, "in", down), list(3.5, "ease", up), list(2.5, "in", down), list(3.5, "ease", up), list(2.5, "in", down))
		if ("handbell")
			var/list/swung = side ? dance_pose(ra = 74, re = 66) : dance_pose(ra = 62, re = 92)
			var/list/back_in = side ? dance_pose(ra = 60, re = 34) : dance_pose(ra = 56, re = 44)
			moves = list(list(2, "out", swung))
			for (var/i = 1 to 4)
				moves += list(list(1.4, "ease", back_in), list(1.4, "ease", swung))
		if ("tap")
			var/list/raised = side ? dance_pose(ra = 66, re = 30, lean = 5 * f) : dance_pose(ra = 26, re = -50, nod = 0.5)
			var/list/tapped = side ? dance_pose(ra = 50, re = 22, lean = 7 * f) : dance_pose(ra = 18, re = -36, nod = 1.5)
			moves = list(list(2, "ease", raised), list(0.8, "in", tapped), list(1.5, "out", raised))
	if (!moves)
		return FALSE
	if (left_handed)
		for (var/list/move in moves)
			move[3] = limb_swap_arms(move[3], way)
	return limb_gesture(moves)

#undef MUSIC_LOWERED
#undef MUSIC_STROKE
