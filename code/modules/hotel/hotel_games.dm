// Lightweight room minigames, radio stations, jukebox queue, and Dance Hall sync prompts for Hotel Delphine.

#define HOTEL_JUKEBOX_CAP 10
#define HOTEL_DANCE_PROMPT_DURATION 200

/// Radio stations available for the room radio.
/proc/hotel_stations()
	var/static/list/stations = null
	if (!stations)
		stations = list(
			list("id" = "lounge", "name" = "Lounge Jazz"),
			list("id" = "coastal", "name" = "Coastal Ambient"),
			list("id" = "synthwave", "name" = "Synthwave"),
			list("id" = "club", "name" = "Club House"))
	return stations

/// Jukebox tracks available for room queues.
/proc/hotel_tracks()
	var/static/list/tracks = null
	if (!tracks)
		tracks = list(
			list("id" = "delphine_lounge", "title" = "Delphine After Hours", "mood" = "lounge"),
			list("id" = "coastal_breeze", "title" = "Coastal Breeze", "mood" = "coastal"),
			list("id" = "neon_promenade", "title" = "Neon Promenade", "mood" = "synthwave"),
			list("id" = "velvet_keys", "title" = "Velvet Keys", "mood" = "lounge"),
			list("id" = "starlight_rooftop", "title" = "Starlight Rooftop", "mood" = "coastal"),
			list("id" = "midnight_disco", "title" = "Midnight Disco", "mood" = "synthwave"))
	return tracks

/// Returns the valid radio station ids.
/proc/hotel_station_ids()
	var/static/list/ids = null
	if (!ids)
		ids = list()
		for (var/list/S in hotel_stations())
			ids += S["id"]
	return ids

/// Returns the valid jukebox track ids.
/proc/hotel_track_ids()
	var/static/list/ids = null
	if (!ids)
		ids = list()
		for (var/list/T in hotel_tracks())
			ids += T["id"]
	return ids

/// Returns a clean initial Tic-Tac-Toe state.
/proc/hotel_ttt_empty()
	return list(
		"board" = list("", "", "", "", "", "", "", "", ""),
		"x" = null,
		"x_name" = null,
		"o" = null,
		"o_name" = null,
		"turn" = "X",
		"winner" = null)

/// Ensures the room has a Tic-Tac-Toe state and returns it.
/datum/hotel_room/proc/ensure_ttt()
	if (!islist(ttt))
		ttt = hotel_ttt_empty()
	return ttt

/// Joins the room's Tic-Tac-Toe table as X or O.
/datum/hotel_room/proc/ttt_join(datum/hotel_guest/G)
	var/list/state = ensure_ttt()
	if (state["winner"])
		ttt = hotel_ttt_empty()
		state = ttt
	if (state["x"] == G.player || state["o"] == G.player)
		tell("ttt", state)
		return null
	if (!state["x"])
		state["x"] = G.player
		state["x_name"] = G.name
	else if (!state["o"])
		state["o"] = G.player
		state["o_name"] = G.name
	else
		return "Both seats at the game table are taken."
	tell("ttt", state)
	return null

/// Plays a move (1..9) on the room's Tic-Tac-Toe board.
/datum/hotel_room/proc/ttt_move(datum/hotel_guest/G, cell)
	var/list/state = ensure_ttt()
	if (state["winner"])
		return "That game is already over. Reset to play again."
	if (!isnum(cell) || cell < 1 || cell > 9 || cell != round(cell))
		return "Pick a square from 1 to 9."
	var/mark = null
	if (state["x"] == G.player)
		mark = "X"
	else if (state["o"] == G.player)
		mark = "O"
	else
		return "Join the game table first."
	if (state["turn"] != mark)
		return "Wait for your turn."
	var/list/board = state["board"]
	if (board[cell] != "")
		return "That square is already taken."
	board[cell] = mark
	var/winner = hotel_ttt_winner(board)
	if (winner)
		state["winner"] = winner
		if (winner == "X" || winner == "O")
			hotel.grant_badge(G.player, "gamer")
	else
		state["turn"] = mark == "X" ? "O" : "X"
	tell("ttt", state)
	return null

/// Checks for a Tic-Tac-Toe winner ("X", "O", "draw", or null).
/proc/hotel_ttt_winner(list/b)
	var/static/list/lines = null
	if (!lines)
		lines = list(
			list(1, 2, 3), list(4, 5, 6), list(7, 8, 9),
			list(1, 4, 7), list(2, 5, 8), list(3, 6, 9),
			list(1, 5, 9), list(3, 5, 7))
	for (var/list/L in lines)
		var/a = b[L[1]]
		if (a != "" && a == b[L[2]] && a == b[L[3]])
			return a
	for (var/i = 1 to 9)
		if (b[i] == "")
			return null
	return "draw"

/// Resets the room's Tic-Tac-Toe board.
/datum/hotel_room/proc/ttt_reset()
	ttt = hotel_ttt_empty()
	tell("ttt", ttt)
	return null

/// Rolls a die and broadcasts the result to the room.
/datum/hotel_room/proc/roll_dice(datum/hotel_guest/G, sides = 6)
	var/s = isnum(sides) ? round(sides) : 6
	if (!(s in list(4, 6, 8, 10, 12, 20)))
		s = 6
	var/result = rand(1, s)
	tell("dice", G.id, G.name, s, result)
	return result

/// Ensures the room has a jukebox state and returns it.
/datum/hotel_room/proc/ensure_jukebox()
	if (!islist(jukebox))
		jukebox = list("current" = null, "queue" = list())
	return jukebox

/// Adds a track to the room's jukebox queue.
/datum/hotel_room/proc/jukebox_add(datum/hotel_guest/G, track_id)
	if (!(track_id in hotel_track_ids()))
		return "That track is not on the jukebox."
	var/list/J = ensure_jukebox()
	var/list/Q = J["queue"]
	if (!J["current"])
		J["current"] = track_id
	else
		if (Q.len >= HOTEL_JUKEBOX_CAP)
			return "The jukebox queue is full."
		Q += track_id
	tell("jukebox", J)
	return null

/// Skips to the next track in the room's jukebox queue.
/datum/hotel_room/proc/jukebox_skip(datum/hotel_guest/G)
	var/list/J = ensure_jukebox()
	var/list/Q = J["queue"]
	if (Q.len)
		J["current"] = Q[1]
		Q.Cut(1, 2)
	else
		J["current"] = null
	tell("jukebox", J)
	return null

/// Starts a synchronized dance callout in the room.
/datum/hotel_room/proc/start_dance_prompt(dance_name = null)
	var/list/dances = hotel_dances()
	var/chosen = (istext(dance_name) && (dance_name in dances)) ? dance_name : pick(dances)
	var/ends = world.time + HOTEL_DANCE_PROMPT_DURATION
	dance_prompt = list("dance" = chosen, "ends" = ends, "matched" = list())
	tell("dance_prompt", chosen, ends)
	return null

/// Checks whether a guest's dance matches the active room dance prompt.
/datum/hotel_room/proc/check_dance_match(datum/hotel_guest/G, dance_name)
	if (!islist(dance_prompt))
		return
	if (world.time > dance_prompt["ends"])
		dance_prompt = null
		return
	if (dance_prompt["dance"] != dance_name)
		return
	var/list/matched = dance_prompt["matched"]
	if (G.player in matched)
		return
	matched += G.player
	G.dance_streak++
	hotel.grant_badge(G.player, "dancer")
	tell("dance_match", G.id, dance_name, G.dance_streak)

/// Validates a piano note string (e.g. C4, D#4, A5).
/proc/hotel_valid_note(note)
	if (!istext(note))
		return FALSE
	var/static/list/valid_notes = null
	if (!valid_notes)
		valid_notes = list(
			"C3", "C#3", "D3", "D#3", "E3", "F3", "F#3", "G3", "G#3", "A3", "A#3", "B3",
			"C4", "C#4", "D4", "D#4", "E4", "F4", "F#4", "G4", "G#4", "A4", "A#4", "B4",
			"C5", "C#5", "D5", "D#5", "E5", "F5", "F#5", "G5", "G#5", "A5", "A#5", "B5", "C6")
	return note in valid_notes

#undef HOTEL_JUKEBOX_CAP
#undef HOTEL_DANCE_PROMPT_DURATION
