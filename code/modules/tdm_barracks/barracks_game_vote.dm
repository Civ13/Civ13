// The game-mode vote (Val, 2026-12-16): on a host that runs one game at a time (civ13.com),
// players in the Barracks vote to switch the server from Team Deathmatch to the host's other
// game (Pocket Stronghold's Fortress Mode). The host names that game in data/host_status.json
// ("game_switch", from the group's switch_to; scripts/shard-group/shard_group.py). A passed
// vote asks the host for "switch-game" through the host request file (host_controls.dm). The
// switch waits for the battle round to end: the Barracks tells the host "switch-game-ready"
// once no round is being fought, and the host also switches by itself when nobody is in the
// battle or at the deadline it was set up with.

#define TDM_GAME_SWITCH_KEEP "Keep Team Deathmatch"
#define TDM_GAME_STATUS_PATH "data/host_status.json"
#define TDM_GAME_STATUS_STALE_MINUTES 5

/datum/tdm_barracks
	// The game_switch entry the Barracks last acted on, to announce each change once.
	var/game_switch_seen = null
	// TRUE once this world has told the host its round is over.
	var/game_switch_ready_sent = FALSE

/// Returns the name players know a hosted game by.
/proc/tdm_game_title(game)
	switch(game)
		if("ps13")
			return "Pocket Fortress"
		if("civ13")
			return "Team Deathmatch"
	return istext(game) ? game : "the other game"

/// Returns the host's game switch entry when it is fresh, or null when this host has no other game.
/datum/tdm_barracks/proc/game_switch()
	var/list/host = host_controls_read(TDM_GAME_STATUS_PATH)
	if(!host)
		return null
	var/age = host_controls_status_age(host)
	if(!isnum(age) || age > TDM_GAME_STATUS_STALE_MINUTES)
		return null
	var/list/entry = host["game_switch"]
	return islist(entry) ? entry : null

/// Returns why a game-mode vote cannot start now, or null when one can.
/datum/tdm_barracks/proc/game_vote_block()
	if(!tdm_barracks_active())
		return "This server is not a TDM barracks."
	var/list/entry = game_switch()
	if(!entry)
		return "This server has no other game to switch to."
	if(entry["planned"])
		return "The server is already switching to [tdm_game_title(entry["to_game"])]."
	if(vote.mode)
		return "Another vote is running. Wait for it to end."
	return null

/// Returns the vote's choices: the other game first, then keeping this one.
/proc/tdm_game_vote_choices()
	if(!tdm_barracks_active())
		return null
	var/list/entry = tdm_barracks.game_switch()
	if(!entry || entry["planned"])
		return null
	return list(tdm_game_title(entry["to_game"]), TDM_GAME_SWITCH_KEEP)

/// Starts a game-mode vote for C, or takes them to the running ballot. Returns TRUE on success.
/datum/tdm_barracks/proc/start_game_vote(client/C)
	if(!C)
		return FALSE
	if(tdm_barracks_active() && vote.mode == "game mode")
		vote.show_window(C, TRUE)
		return TRUE
	var/reason = game_vote_block()
	if(reason)
		to_chat(C, SPAN_WARNING(reason))
		return FALSE
	if(!vote.initiate_vote("game mode", C.key, FALSE, list(src, "game_vote_won")))
		var/wait = vote.started_time != null ? vote.started_time + config.vote_delay - world.time : 0
		to_chat(C, SPAN_WARNING(wait > 0 ? "A vote was held a short while ago. The next one can start in [tdm_clock(wait / 10)]." : "The game mode vote could not start. Try again in a little while."))
		return FALSE
	log_game("TDM barracks: [C.ckey] started a game mode vote.")
	return TRUE

/// Vote callback: asks the host to switch games when the other game won.
/datum/tdm_barracks/proc/game_vote_won(winner)
	if(!istext(winner) || winner == TDM_GAME_SWITCH_KEEP || !tdm_barracks_active())
		return
	var/id = host_controls_send("switch-game", "game mode vote")
	if(!id)
		announce("The server could not pass the vote to its host. Try the vote again shortly.")
		return
	log_game("TDM barracks: the game mode vote chose [winner].")
	announce("<big>The vote chose <b>[html_encode(winner)]</b>.</big> The server switches once the current battle round ends.")
	await_game_switch_reply(id)

/// Waits for the host's answer to a switch request and tells the Barracks when it refused.
/datum/tdm_barracks/proc/await_game_switch_reply(id)
	set waitfor = FALSE
	var/deadline = world.time + 1800
	while(world.time < deadline)
		sleep(50)
		var/list/reply = host_controls_reply(id)
		if(!reply)
			continue
		if(!reply["ok"])
			announce("The host did not switch games: [host_controls_short(reply["result"]) || "no reason given"].")
		return
	// Never run late, but leave a newer request (an admin's, another vote's) alone.
	var/list/pending = host_controls_read("data/host_request.json")
	if(pending && pending["id"] == id)
		fdel("data/host_request.json")
	announce("The host did not answer the game mode vote, so the server keeps Team Deathmatch.")

/// TRUE while a battle round is being fought.
/datum/tdm_barracks/proc/battle_round_running()
	return status_fresh() && status["phase"] == "playing"

/// Polls the host's game switch entry: announces a planned or starting switch, and tells the host when the round is over.
/datum/tdm_barracks/proc/watch_game_switch()
	set waitfor = FALSE
	while(running)
		check_game_switch()
		sleep(100)

/// One pass of watch_game_switch().
/datum/tdm_barracks/proc/check_game_switch()
	var/list/entry = game_switch()
	var/state = !entry ? null : (entry["started"] ? "started" : (entry["planned"] ? "planned" : null))
	if(state != game_switch_seen)
		game_switch_seen = state
		if(state != "planned")
			game_switch_ready_sent = FALSE
		var/title = entry ? tdm_game_title(entry["to_game"]) : null
		if(state == "planned")
			var/minutes = isnum(entry["seconds_left"]) ? round((entry["seconds_left"] + 59) / 60) : null
			announce("<big>This server is switching to <b>[html_encode(title)]</b></big> once the current battle round ends[minutes ? ", at most [minutes] minute\s from now" : ""].")
		else if(state == "started")
			var/address = istext(entry["address"]) ? entry["address"] : null
			announce("<big>The server is switching to <b>[html_encode(title)]</b> now.</big> This world closes shortly[address ? "; reconnect at <a href='[address]'>[html_encode(address)]</a>" : ""].")
	if(state == "planned" && !game_switch_ready_sent && !battle_round_running())
		if(host_controls_send("switch-game-ready", "barracks"))
			game_switch_ready_sent = TRUE
			log_game("TDM barracks: no battle round is running, so the game switch may go ahead.")

/// Returns a clickable link with the given text that opens the game mode vote.
/datum/tdm_barracks/proc/game_vote_link(text)
	return "<a href='byond://?src=\ref[src];tdm_game_vote=1'>[text]</a>"

/// Verb: starts or joins the vote to switch the server to its other game.
/client/proc/tdm_vote_game_mode()
	set name = "Vote Game Mode"
	set category = "Barracks"
	if(!tdm_barracks_active())
		to_chat(src, SPAN_NOTICE("This server is not a TDM barracks."))
		return
	tdm_barracks.start_game_vote(src)

#undef TDM_GAME_SWITCH_KEEP
#undef TDM_GAME_STATUS_PATH
#undef TDM_GAME_STATUS_STALE_MINUTES
