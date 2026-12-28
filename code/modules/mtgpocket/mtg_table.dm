// In-world MTGPocket Arena table and standalone BYOND TGUI host.
//
// Players use /obj/structure/mtg_table (or run the standalone MTGPocket Arena
// verb) to open the MtgArena TGUI window. Every player looks at a game of
// their own choice there; the games themselves are the sidecar's, and are the
// same ones the browser page shows. Who plays is always derived from the
// server's own record of the user; guests may only play practice games.

/// How long to wait before looking again whether another player moved, in deciseconds.
#define MTG_TABLE_LOOK_EVERY 20

/obj/structure/mtg_table
	name = "MTGPocket card table"
	desc = "A sturdy wooden card table set up for Magic: The Gathering matches."
	icon = 'icons/obj/structures.dmi'
	icon_state = "pokertable"
	density = TRUE
	anchored = TRUE
	layer = 2.8 // as other tables

	/// Player id = the match they look at.
	var/tmp/list/match_of = list()
	/// Player id = the last view of it.
	var/tmp/list/view_of = list()
	/// Player id = what to tell them.
	var/tmp/list/message_of = list()
	/// Player id = how many requests were made for them, so that a late answer never replaces a newer one.
	var/tmp/list/asked_of = list()
	/// Player id = the last answer about their cards, decks and rewards.
	var/tmp/list/pocket_of = list()
	/// Player id = the name they are shown by.
	var/tmp/list/name_of = list()
	/// Player id = how many such requests were made for them.
	var/tmp/list/pocket_asked_of = list()
	/// The tables of the last list, for everyone without a game.
	var/tmp/list/tables = null
	var/tmp/sidecar_offline = FALSE
	var/tmp/following = FALSE

/// Lays out a deck and a face-down card for each of the two players, across the table from one another.
/obj/structure/mtg_table/New()
	..()
	for (var/side in list(-1, 1))
		for (var/list/card in list(list("deck", 7), list("card_back", -3)))
			var/image/laid = image('icons/obj/playing_cards.dmi', card[1])
			laid.pixel_x = card[2] * side
			laid.pixel_y = 5 * side + 3
			overlays += laid

/// Returns the id the sidecar knows this user by: their ckey, "d:" and the Discord id without one, or null.
/proc/mtgpocket_player_id(mob/user)
	if (user?.client)
		return ckey(user.client.ckey)
	var/datum/agent_character/discord/play = discord_play_session(user)
	return play?.discord ? "d:[play.discord]" : null

/// Returns the name others see this user by at the tables.
/proc/mtgpocket_player_name(mob/user)
	return user.client ? user.client.key : user.name

/obj/structure/mtg_table/attack_hand(mob/user)
	if (window_viewer(user))
		ui_interact(user)

/obj/structure/mtg_table/ui_actions(ui_key)
	return list("command", "refresh", "create_match", "join_match", "spectate", "leave", "pocket")

/obj/structure/mtg_table/ui_action_fields(ui_key, action)
	if (action == "command" || action == "pocket")
		return list("payload")
	return null

/obj/structure/mtg_table/proc/build_tgui_data(mob/user)
	var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()
	bridge.ensure_config()
	var/player_id = mtgpocket_player_id(user)
	var/list/view = view_of[player_id]
	return list(
		"tableName" = name,
		"assetBaseUrl" = bridge.assets_for(user),
		"offline" = sidecar_offline ? 1 : 0,
		"isGuest" = mtgpocket_is_guest(player_id) ? 1 : 0,
		"statusMessage" = message_of[player_id],
		"view" = view,
		"tables" = view ? null : tables_for(player_id),
		"pocket" = view ? null : pocket_of[player_id],
	)

/// Returns the list of tables with this player's own seats marked.
/obj/structure/mtg_table/proc/tables_for(player_id)
	. = list()
	for (var/list/match in tables)
		var/list/shown = match.Copy()
		var/list/names = list()
		for (var/list/player in match["players"])
			names += list(list("name" = player["name"]))
			if (player["id"] == player_id)
				shown["yourSeat"] = player["seat"]
				shown["joinable"] = 0
		shown["players"] = names
		. += list(shown)

/obj/structure/mtg_table/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE, datum/topic_state/state = null)
	var/player_id = mtgpocket_player_id(user)
	if (!player_id)
		return
	name_of[player_id] = mtgpocket_player_name(user)
	open_tgui(user, ui_key, "mtg_arena.tmpl", name, 1120, 780, build_tgui_data(user), ui = ui, force_open = force_open, state = state)
	if (!ui && force_open) // opened by the player, not refreshed
		addtimer(CALLBACK(src, PROC_REF(refresh_windows), player_id))

/// Fetches this player's game or tables, and draws the open windows anew.
/obj/structure/mtg_table/proc/refresh_windows(player_id)
	refresh(player_id)
	GLOB.nanomanager.update_uis(src)

/// Keeps what the sidecar answered for player_id. asked is the number of the request it answers.
/obj/structure/mtg_table/proc/apply_answer(player_id, list/answer, asked)
	if (asked != asked_of[player_id])
		return
	sidecar_offline = answer["offline"] ? TRUE : FALSE
	message_of[player_id] = answer["ok"] ? null : answer["message"]
	if (answer["matchId"])
		match_of[player_id] = answer["matchId"]
	var/list/view = answer["view"]
	if (islist(view))
		view_of[player_id] = view
		if (view["stage"] == "closed")
			forget_match(player_id)
	else if (answer["status"] == 404)
		forget_match(player_id)

/obj/structure/mtg_table/proc/forget_match(player_id)
	match_of -= player_id
	view_of -= player_id

/// Fetches this player's game, or the list of tables when they have none.
/obj/structure/mtg_table/proc/refresh(player_id)
	var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()
	var/asked = ++asked_of[player_id]
	if (match_of[player_id])
		apply_answer(player_id, bridge.get_view(match_of[player_id], player_id), asked)
		if (match_of[player_id])
			return
		asked = asked_of[player_id]
	var/told = message_of[player_id]
	var/list/answer = bridge.list_matches()
	if (islist(answer["matches"]))
		tables = answer["matches"]
	apply_answer(player_id, answer, asked)
	if (told && answer["ok"] && asked == asked_of[player_id])
		message_of[player_id] = told
	if (answer["ok"] && !mtgpocket_is_guest(player_id))
		ask_pocket(player_id, "{\"do\":\"home\"}")

/// Asks for something between games, and keeps the answer for this player's window. request is JSON text.
/obj/structure/mtg_table/proc/ask_pocket(player_id, request)
	var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()
	var/asked = ++pocket_asked_of[player_id]
	var/list/answer = bridge.pocket(player_id, name_of[player_id], request)
	if (asked != pocket_asked_of[player_id])
		return
	sidecar_offline = answer["offline"] ? TRUE : FALSE
	if (answer["ok"])
		answer["nr"] = asked // tells the window a new answer from one that is only shown again
		pocket_of[player_id] = answer
	else if (answer["status"] != 404) // an older card game server has none of this
		message_of[player_id] = answer["message"]

/// Shows a changed game to everyone else at it, and goes on looking for moves made outside this world.
/obj/structure/mtg_table/proc/follow(match_id, except_id)
	for (var/player_id in match_of)
		if (player_id != except_id && match_of[player_id] == match_id)
			addtimer(CALLBACK(src, PROC_REF(refresh_windows), player_id))
	if (!following)
		following = TRUE
		addtimer(CALLBACK(src, PROC_REF(look_again)), MTG_TABLE_LOOK_EVERY)

/// Looks for moves made elsewhere, over and over while a window shows a game that can change.
/obj/structure/mtg_table/proc/look_again()
	following = look_for_moves()
	if (following)
		addtimer(CALLBACK(src, PROC_REF(look_again)), MTG_TABLE_LOOK_EVERY)

/// Fetches the games of all open windows that another player can change. Returns FALSE when there are none.
/obj/structure/mtg_table/proc/look_for_moves()
	. = FALSE
	var/changed = FALSE
	for (var/datum/nanoui/ui in open_windows())
		var/player_id = mtgpocket_player_id(ui.user)
		var/list/view = player_id && view_of[player_id]
		if (!view || view["stage"] == "over" || (view["practice"] && !isnull(view["viewerSeat"])))
			continue
		. = TRUE // also when it is this player's move: the other one can give up
		refresh(player_id)
		changed = TRUE
	if (changed)
		GLOB.nanomanager.update_uis(src)

/obj/structure/mtg_table/proc/open_windows()
	. = list()
	var/list/by_key = GLOB.nanomanager.open_uis["\ref[src]"]
	for (var/ui_key in by_key)
		. += by_key[ui_key]

/obj/structure/mtg_table/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/player_id = mtgpocket_player_id(user)
	if (!player_id)
		return FALSE
	var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()
	var/player_name = mtgpocket_player_name(user)
	name_of[player_id] = player_name
	var/match_id = match_of[player_id]
	message_of -= player_id

	switch (action)
		if ("create_match")
			var/practice = params["value"] != "table"
			var/static/regex/battle = regex(@"^battle:([a-z0-9-]{1,40})$")
			var/battle_id = battle.Find("[params["value"]]") ? battle.group[1] : null
			if ((!practice || battle_id) && mtgpocket_is_guest(player_id))
				message_of[player_id] = "Guest accounts can play practice games only."
				return TRUE
			var/asked = ++asked_of[player_id]
			apply_answer(player_id, bridge.create_match(player_id, player_name, practice, battle_id), asked)
			follow(match_of[player_id], player_id)
			return TRUE

		if ("join_match")
			if (mtgpocket_is_guest(player_id) && !(params["value"] in own_matches(player_id)))
				message_of[player_id] = "Guest accounts can play practice games only."
				return TRUE
			var/asked = ++asked_of[player_id]
			apply_answer(player_id, bridge.join_match(params["value"], player_id, player_name), asked)
			if (match_of[player_id])
				follow(match_of[player_id], player_id)
			else
				refresh(player_id)
			return TRUE

		if ("spectate")
			if (!bridge.is_safe_match_id(params["value"]))
				return TRUE
			match_of[player_id] = params["value"]
			refresh(player_id)
			follow(match_of[player_id], player_id)
			return TRUE

		if ("pocket")
			var/payload = params["payload"]
			var/list/request = null
			try
				request = istext(payload) ? json_decode(payload) : null
			catch
				request = null
			if (!islist(request) || !istext(request["do"]) || mtgpocket_is_guest(player_id))
				return TRUE
			ask_pocket(player_id, payload)
			return TRUE

		if ("refresh")
			refresh(player_id)
			return TRUE

		if ("leave")
			forget_match(player_id)
			refresh(player_id)
			return TRUE

		if ("command")
			var/payload = params["payload"]
			var/list/command = null
			try
				command = istext(payload) ? json_decode(payload) : null
			catch
				command = null
			if (!match_id || !islist(command) || !istext(command["type"]))
				return TRUE
			var/asked = ++asked_of[player_id]
			var/list/answer = bridge.send_command(match_id, player_id, payload)
			apply_answer(player_id, answer, asked)
			if (answer["status"] == 409) // the game moved on: show where it is
				refresh(player_id)
			else if (!match_of[player_id])
				refresh(player_id)
			if (answer["ok"])
				follow(match_id, player_id)
			return TRUE

	return FALSE

/// Returns the ids of the games in the last list where this player has a seat.
/obj/structure/mtg_table/proc/own_matches(player_id)
	. = list()
	for (var/list/match in tables_for(player_id))
		if (isnum(match["yourSeat"]))
			. += match["matchId"]

// Standalone / Hub entry datum (lazy, never an eager global list) so players
// in a dedicated BYOND MTGPocket lobby or without a nearby table can open the
// Arena UI directly from Dream Seeker.
var/global/obj/structure/mtg_table/mtgpocket_lobby_table_instance = null

/proc/mtgpocket_lobby_table()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /obj/structure/mtg_table
#endif
	if (!mtgpocket_lobby_table_instance)
		mtgpocket_lobby_table_instance = new /obj/structure/mtg_table
		mtgpocket_lobby_table_instance.name = "MTGPocket Arena"
	return mtgpocket_lobby_table_instance

/client/verb/open_mtgpocket_arena()
	set name = "Open MTGPocket Arena"
	set category = "OOC"
	if (!mob)
		return
	var/obj/structure/mtg_table/table = mtgpocket_lobby_table()
	table.ui_interact(mob, state = interactive_state)

#undef MTG_TABLE_LOOK_EVERY
