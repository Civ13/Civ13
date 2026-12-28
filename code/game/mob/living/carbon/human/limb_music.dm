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
	/// Serial of the active limb_music_watch() loop.
	var/tmp/limb_music_watch_id = 0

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

// ---- The music ----

/// Returns the person playing an instrument: whoever holds it, or stands or sits facing it.
/proc/limb_music_player(obj/I)
	if (!I)
		return null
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
	if (dance_rig && dance_rig.mode != LIMBS_IDLE && dance_rig.mode != LIMBS_GAIT && dance_rig.mode != LIMBS_MUSIC && !(dance_rig.mode == LIMBS_SEAT && limb_sits()))
		return FALSE
	if (limb_floor_lies(ground_rest)) // nobody plays lying down
		rest_on_ground("cross-legged")
	limb_music_note = world.time
	var/obj/effect/dance_rig/R = limbs()
	if (!R)
		return FALSE
	ground_rest_first(R)
	if (limb_music != kind || limb_music_from != I)
		var/watched = !!limb_music
		limb_music = kind
		SET_WEAK(limb_music_from, I)
		R.gait = null // the next step starts a walk with the hands on the instrument
		if (!watched)
			limb_music_watch()
		else if (R.mode == LIMBS_MUSIC)
			R.find_holds() // swap the drawn instrument immediately instead of keeping the old sprite
	if (R.mode == LIMBS_GAIT || world.time < limb_music_ready)
		return TRUE
	var/time = max(MUSIC_STROKE, min(6, length))
	limb_music_ready = world.time + time - world.tick_lag / 2
	R.play_stroke(time)
	return TRUE

/// Lowers the instrument when the music has stopped or it is out of reach.
/mob/living/human/proc/limb_music_watch()
	set waitfor = FALSE
	var/me = ++limb_music_watch_id
	while (limb_music && me == limb_music_watch_id)
		sleep(5)
		if (QDELETED(src) || !limb_music || me != limb_music_watch_id)
			return
		var/gone = lying || stat || QDELETED(limb_music_from) || (istype(limb_music_from, /obj/item) ? limb_music_from.loc != src : get_dist(src, limb_music_from) > 1)
		if (gone || world.time > limb_music_note + MUSIC_LOWERED)
			limb_music_stop()

/// Lowers the instrument.
/mob/living/human/proc/limb_music_stop()
	limb_music_watch_id++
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
		if (mode == LIMBS_SEAT && !acting && !holding)
			keep_seat()
		start(LIMBS_MUSIC)
		face_all(limb_facing(dancer.dir))
	else if (facing != limb_facing(dancer.dir))
		face_all(limb_facing(dancer.dir))
	else if (!pieces["tune"] || pieces["tune"].alpha == 0)
		find_holds()
	var/stroke = dancer.limb_music_strokes++
	for (var/obj/effect/dance_rig/R in rigs())
		var/list/poses = limb_music_poses(dancer.limb_music, R.facing)
		if (!length(poses))
			continue
		var/list/P = poses[stroke % poses.len + 1]
		if (R.seat_pose && dancer.limb_sits())
			P = limb_over_seat(P, R.seat_pose)
		else if (dancer.buckled)
			for (var/k in list("r_leg", "r_knee", "l_leg", "l_knee", "hop", "hip"))
				P[k] = 0
		R.strike(P, time, "out")

/// Returns TRUE while the instrument is up: during a note, between two of them, and on the march.
/obj/effect/dance_rig/proc/playing_music()
	return dancer && dancer.limb_music && (mode == LIMBS_MUSIC || mode == LIMBS_GAIT)

/// Puts a gait's arms on the instrument. The strokes follow the steps.
/obj/effect/dance_rig/proc/gait_with_music(list/P, angle)
	var/list/poses = limb_music_poses(dancer.limb_music, facing)
	var/list/one = poses[1]
	var/list/other = poses[min(2, poses.len)]
	var/t = (1 + sin(angle * 2)) / 2
	for (var/k in list("r_arm", "r_elbow", "l_arm", "l_elbow"))
		P[k] = one[k] + (other[k] - one[k]) * t
	for (var/k in list("ashort", "ahead", "bend"))
		P["r_[k]"] = 0
		P["l_[k]"] = 0
	return P

/// Shows the instrument, bow and drumsticks while they are played and takes them away after. Held things are out of sight meanwhile.
/obj/effect/dance_rig/proc/place_music()
	var/kind = playing_music() ? dancer.limb_music : null
	var/obj/I = kind ? dancer.limb_music_from : null
	if (!kind && !pieces["tune"])
		return
	var/side = facing & (EAST | WEST)
	for (var/part in list("tune", "r_stick", "l_stick"))
		var/obj/effect/limb_piece/P = pieces[part]
		if (!P)
			P = new(null)
			P.joint = part
			pieces[part] = P
		P.alpha = 0
		P.insert_before = null
		P.insert_offset = 0
	if (!kind)
		sync_pieces()
		return
	var/list/hands = kind == "keys" ? list() : list("r_held", "l_held")
	for (var/part in hands)
		var/obj/effect/limb_piece/P = pieces[part]
		if (P)
			P.alpha = 0
	// Seen from behind, the player is in front of it all.
	var/anchor = "FIRST"
	var/layer_at = base_layer + 0.00005
	if (facing != NORTH)
		var/list/order = limb_order(facing)
		anchor = facing == WEST ? "l_upper" : "r_upper"
		var/best = order.Find(anchor)
		if (facing == SOUTH)
			for (var/part in list("l_upper", "r_fore", "l_fore"))
				var/idx = order.Find(part)
				if (idx && (!best || idx < best))
					best = idx
					anchor = part
		layer_at = best ? (base_layer + best * 0.0001 - 0.00005) : (pieces[anchor] ? pieces[anchor].layer - 0.00005 : base_layer + 0.00005)
	if (I && limb_music_place(kind, side))
		var/obj/effect/limb_piece/P = pieces["tune"]
		P.icon = I.icon
		P.icon_state = I.icon_state
		P.color = I.color
		P.dir = turn(SOUTH, -by)
		P.insert_before = anchor
		P.insert_offset = 0
		if (direct_vis)
			P.vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE | VIS_INHERIT_LAYER
			P.layer = FLOAT_LAYER
		else
			P.vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE
			P.layer = layer_at
		P.alpha = 255
	var/list/sticks = limb_music_sticks(kind, side)
	var/stick_off = facing == NORTH ? 0.00001 : 0.00002
	for (var/s in sticks)
		var/list/stick = sticks[s]
		var/obj/effect/limb_piece/P = pieces["[s]_stick"]
		P.icon = 'icons/effects/dance_masks.dmi'
		P.icon_state = "solid"
		P.dir = SOUTH
		P.color = stick[3]
		P.insert_before = anchor
		P.insert_offset = stick_off
		if (direct_vis)
			P.vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE | VIS_INHERIT_LAYER
			P.layer = FLOAT_LAYER
		else
			P.vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE
			P.layer = layer_at + stick_off
		P.alpha = 255
	sync_pieces()

/// Returns the transform of an instrument that goes with a joint now at at.
/obj/effect/dance_rig/proc/music_matrix(list/out)
	if (!dancer?.limb_music_from)
		return matrix()
	var/side = facing & (EAST | WEST)
	var/list/place = limb_music_place(dancer.limb_music, side)
	if (!place)
		return matrix()
	// The pictures are drawn for one side; the other way round they are turned over.
	var/flip = facing == NORTH || facing == WEST
	var/matrix/M = matrix()
	M.Turn(limb_music_lie(dancer.limb_music_from) - place[4])
	M.Scale(flip ? -place[5] : place[5], place[5])
	M.Translate(flip ? -place[2] : place[2], place[3])
	return M * out[place[1]]

/// Returns the transform of a bow or a stick held at the point hand.
/obj/effect/dance_rig/proc/stick_matrix(s, list/hand)
	var/side = facing & (EAST | WEST)
	var/list/sticks = limb_music_sticks(dancer.limb_music, side)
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
	return limb_act("strike [kind]", left_handed)

#undef MUSIC_LOWERED
#undef MUSIC_STROKE
