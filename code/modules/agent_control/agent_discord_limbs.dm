// Moving limbs on the play-in-Discord page. While somebody's limbs move (dancing.dm) their own picture is see-through
// and pieces of it, moved by the player's computer, show instead. The page moves the pieces the same way: it is told
// what a person looks like, and of every movement which piece goes where in how long. Movements are kept and shared by
// everybody (limb_kept_moves), so each is sent once and only named by its number after that.

#define DISCORD_LIMB_WATCHED 50 // deciseconds after a page's last request in which movements are still noted

/datum/agent_control
	var/discord_watched_until = 0 // pages are being read until this world.time
	var/discord_limb_serial = 0

/// Returns everybody a page inside Discord follows now, played there or only watched.
/proc/discord_watched_bodies()
	. = list()
	var/list/watches = discord_activity()?.watches
	if (!agent_control || !watches || world.time >= agent_control.discord_watched_until)
		return
	for (var/id in watches)
		var/datum/discord_watch/civ13/W = watches[id]
		if (W?.watched_body && world.time < W.last_seen + DISCORD_LIMB_WATCHED)
			. += W.watched_body

/// Notes that a page read a frame.
/datum/agent_control/proc/discord_watched()
	discord_watched_until = world.time + DISCORD_LIMB_WATCHED

/obj/effect/dance_rig
	/// Piece = the last movement it was sent on: list(serial, world.time, what, time, easing, key). Kept only while a page is read.
	var/tmp/list/page_moves = null
	/// The serial of the last movement, and of the last change of how the pieces look.
	var/tmp/page_serial = 0
	var/tmp/page_looked = 0

/// Returns a new serial, or 0 while no page is read, which forgets what was noted.
/obj/effect/dance_rig/proc/page_note()
	if (by || !agent_control || world.time >= agent_control.discord_watched_until)
		page_moves = null
		page_serial = 0
		return 0
	LAZYINITLIST(page_moves)
	return page_serial = ++agent_control.discord_limb_serial

/// Notes that the pieces look different.
/obj/effect/dance_rig/proc/page_look()
	page_looked = page_note()

/obj/effect/dance_rig/put_on(datum/limb_state/state, list/over_hands, new_hem)
	..()
	page_look()

/obj/effect/dance_rig/note_holds()
	..()
	page_look()

/obj/effect/dance_rig/play_track(atom/movable/P, part, list/track, time, kind)
	var/was = struck[part]
	..()
	if (struck[part] != was && page_note())
		page_moves[part] = list(page_serial, world.time, track, time, kind)

/obj/effect/dance_rig/place_piece(atom/movable/P, part, matrix/at)
	..()
	if (page_note())
		page_moves[part] = list(page_serial, world.time, at)

/obj/effect/dance_rig/loop_piece(atom/movable/P, part, list/tracks, joint, phase, time)
	..()
	if (page_note())
		page_moves[part] = list(page_serial, world.time, tracks, time, joint, phase)

/// Notes where the pieces are now, for the first page that sees limbs which began to move while none was read.
/obj/effect/dance_rig/proc/page_begin()
	page_look()
	if (!page_serial)
		return
	for (var/part in struck)
		if (struck[part])
			page_moves[part] = list(page_serial, world.time, struck[part])
	if (mode == LIMBS_GAIT && gait && loop_running)
		gait_loop(gait_phase(), gait_round, arms_busy())

/datum/discord_watch/civ13
	var/list/limb_tracks // ref of a movement and its joint -> its number
	var/list/limb_held // those movements, so that no other gets their refs
	var/list/limb_rows // those the page has not been sent
	var/list/limbs_told // thing number -> the serial of the last movement sent

/// Starts numbering movements from one again.
/datum/discord_watch/civ13/proc/limbs_over()
	limb_tracks = list()
	limb_held = list()
	limb_rows = list()
	limbs_told = list()

/// Returns the number of a movement: a transform, a track of play_track(), or for joint the keys of a gait.
/datum/discord_watch/civ13/proc/limb_track(what, joint = null)
	var/key = "[ref(what)][joint]"
	. = limb_tracks[key]
	if (.)
		return
	var/list/row = list()
	if (joint)
		for (var/list/at in what)
			row += list(limb_numbers(at[joint]))
	else if (islist(what))
		for (var/list/stretch in what)
			row += list(limb_numbers(stretch[1]) + round(stretch[2], 0.001))
	else
		row += list(limb_numbers(what))
	limb_held += list(what)
	limb_rows += list(row)
	. = limb_held.len
	limb_tracks[key] = .

/// Returns the six numbers of a transform, rounded for sending.
/proc/limb_numbers(matrix/M)
	return list(round(M.a, 0.001), round(M.b, 0.001), round(M.c, 0.01), round(M.d, 0.001), round(M.e, 0.001), round(M.f, 0.01))

/// Returns what is new about the moving limbs of the people in view, by thing number: 0 for one whose limbs rest again.
/datum/discord_watch/civ13/proc/limb_news(list/rigs)
	. = list()
	for (var/id in limbs_told)
		if (!rigs[id])
			limbs_told -= id
			.[id] = 0
	for (var/id in rigs)
		var/obj/effect/dance_rig/R = rigs[id]
		if (!R.page_serial)
			R.page_begin()
		var/since = limbs_told[id] || 0
		if (since == R.page_serial)
			continue
		limbs_told[id] = R.page_serial
		.[id] = limb_row(R, since)

/// Returns what changed about one rig after a serial.
/datum/discord_watch/civ13/proc/limb_row(obj/effect/dance_rig/R, since)
	. = list("spot" = list(R.pose["x"] || 0, R.pose["y"] || 0, R.pose["hop"] || 0), "layer" = R.layer)
	var/list/moves = list()
	for (var/part in R.page_moves)
		var/list/move = R.page_moves[part]
		if (move[1] <= since)
			continue
		var/list/row = list(part, world.time - move[2])
		switch (move.len)
			if (3)
				row += list(limb_track(move[3]), 0, "line")
			if (5)
				row += list(limb_track(move[3]), move[4], move[5])
			if (6)
				row += list(limb_track(move[3], move[5]), move[4], "loop", move[6])
		moves += list(row)
	.["moves"] = moves
	if (since && R.page_looked <= since)
		return
	.["facing"] = R.facing
	if (R.outfit)
		.["look"] = list(dump.app_index(R.outfit.look, R.outfit.look), R.outfit.bare ? dump.app_index(R.outfit.bare, R.outfit.bare) : 0, R.hem, R.wide ? 1 : 0)
	var/list/pieces = list()
	for (var/part in R.pieces)
		var/obj/effect/limb_piece/P = R.pieces[part]
		var/list/row = list(part, round((P.layer - R.base_layer) * 10000, 0.1), P.color)
		if (!P.mask && part != "gear")
			// Something held or played, which has a picture of its own.
			if (!P.alpha || (!P.icon && !length(P.overlays)))
				continue
			var/mutable_appearance/own = new
			own.icon = P.icon
			own.icon_state = P.icon_state
			own.overlays = P.overlays
			var/shown = own.appearance
			row += list(dump.app_index(shown, shown), P.dir)
		pieces += list(row)
	.["pieces"] = pieces

#undef DISCORD_LIMB_WATCHED
