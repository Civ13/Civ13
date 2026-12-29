var/datum/vote/vote = new()

var/global/list/round_voters = list() //Keeps track of the individuals voting for a given round, for use in forcedrafting.

/datum/vote_handle
	var/state = "pending"
	var/generation
	var/winner
	var/deadline
	var/datum/vote/manager
	var/list/completion
	proc/cancel()
		return manager ? manager.cancel_request(src) : FALSE
	proc/resolve()
		return manager ? manager.result(src) : FALSE

/// Keep the round alive even if configuration allows restart votes or a saved
/// round contains an old finished flag. Administrative save/restart is separate.
/proc/persistence_round_active()
	return (map && (map.persistence || map.perschadplus)) || (config && config.allowedgamemodes == "PERSISTENCE")

/// Returns TRUE when a vote of vote_type must not be held because a persistent round or save is in progress.
/proc/persistence_blocks_vote(var/vote_type, list/completion)
	// A nonpersistent round can also be held by a mode-bound maintenance save.
	if (persistence_mode_change_locked())
		if (vote_type in list("restart", "epoch", "map", "gamemode")) return TRUE
		if (completion && completion.len == 2 && (istype(completion[1], /process/epochswap) || istype(completion[1], /process/mapswap) || istype(completion[1], /process/gamemode))) return TRUE
	if (!persistence_round_active())
		return FALSE
	if (vote_type == "restart")
		return TRUE
	// Initial lobby map selection must still be possible.
	if (!ticker || ticker.current_state < GAME_STATE_PLAYING)
		return FALSE
	if (vote_type == "epoch" || vote_type == "map" || vote_type == "gamemode")
		return TRUE
	// A generic question must not disguise a round-transition callback.
	return completion && completion.len == 2 && (istype(completion[1], /process/epochswap) || istype(completion[1], /process/mapswap) || istype(completion[1], /process/gamemode))

// world.time of the last successful persistence save in this process.
var/global/last_persistence_save_time = 0
var/global/last_persistence_save_vote_time = 0

/// Returns why players cannot start (or complete) a save vote, or null if they can.
/proc/persistence_save_vote_block_reason()
	if (!persistence_round_active())
		return "Save votes are only available in persistent rounds."
	if (config.skip_persistence_saving)
		return "Saving is disabled on this server."
	if (!ticker || ticker.current_state < GAME_STATE_PLAYING)
		return "The round has not started yet."
	if (persistence_restart.startup_hold || persistence_restart.busy)
		return "The world is busy with a save or restart."
	if (clients.len < 3)
		return "At least 3 players must be online."
	// Player-called saves are at most one per 30 minutes (Val, 2026-11-05).
	var/wait = max(last_persistence_save_time, last_persistence_save_vote_time, round_start_time) + 18000 - world.time
	if (wait > 0)
		return "A save or save vote happened less than 30 minutes ago ([round((wait + 599) / 600)] minutes left)."
	return null

/datum/vote
	/// Runtime admin policy. Restarting the server restores the existing enabled default.
	var/disruptive_votes_enabled = TRUE
	proc/disruptive_action(vote_type, list/completion)
		if (vote_type in list("restart", "epoch", "map", "battle map", "game mode")) return TRUE
		if (completion && completion.len == 2)
			// These process callbacks perform the actual map/server transition,
			// including when attached to a generically named question.
			if (istype(completion[1], /process/mapswap) || istype(completion[1], /process/epochswap)) return TRUE
		return FALSE
	proc/action_allowed(vote_type, list/completion)
		return disruptive_votes_enabled || !disruptive_action(vote_type, completion)
	proc/set_disruptive_votes(enabled)
		disruptive_votes_enabled = !!enabled
		if (!disruptive_votes_enabled && is_current(active_request) && disruptive_action(mode, active_request.completion))
			cancel_request(active_request)
		return disruptive_votes_enabled
	var/generation = 0
	var/datum/vote_handle/active_request
	proc/is_current(datum/vote_handle/H)
		return H && H == active_request && H.manager == src && H.generation == generation && H.state == "pending"
	proc/close_ui()
		for (var/client/C in voting.Copy())
			if (C) show_browse(C, null, "window=vote")
	proc/cancel_request(datum/vote_handle/H)
		if (!is_current(H)) return FALSE
		H.state = "cancelled"
		H.completion = null
		H.manager = null
		active_request = null
		reset()
		return TRUE
	proc/request_vote(vote_type, initiator_key, automatic = FALSE, list/completion = list())
		if (!initiate_vote(vote_type, initiator_key, automatic, completion)) return null
		return active_request
	proc/request_choices(prompt, list/options, initiator_key, duration, list/completion = list(), automatic = FALSE)
		if (persistence_blocks_vote("request", completion) || !action_allowed("request", completion)) return null
		if (mode || !islist(options) || !options.len || options.len > 100 || !istext(prompt) || !isnum(duration) || duration < 10 || duration > 6000) return null
		if (started_time != null && !automatic && !check_rights(R_ADMIN) && started_time + config.vote_delay > world.time) return null
		for (var/option in options)
			if (!istext(option) || !length(option)) return null
		reset()
		mode = "request"
		question = prompt
		initiator = initiator_key
		started_time = world.time
		win_threshold = 0
		for (var/option in options)
			choices[option] = 0
		generation++
		active_request = new
		active_request.manager = src
		active_request.generation = generation
		active_request.deadline = world.time + duration
		active_request.completion = completion.Copy()
		time_remaining = round(duration / 10)
		for (var/client/C in clients)
			if (C) show_window(C, TRUE)
		return active_request
	var/initiator = null
	var/started_time = null
	var/time_remaining = 0
	var/mode = null
	var/question = null
	var/default = null
	var/list/choices = list()
	var/list/voted = list()
	var/list/voting = list() // clients with the vote window open
	var/tally_changed = FALSE // a vote came in since the open windows were last updated
	var/list/current_votes = list()
	var/list/additional_text = list()
	// Per choice details a vote type keeps for its window: battle map -> list("epoch", "players").
	var/list/choice_info = list()
	var/win_threshold = 0.65
	var/list/callback = null
	var/list/disabled[10]
	var/voted_epoch = "1713"
	var/voted_gamemode = "Classic (Stone Age Start)"
	var/autogamemode_triggered = FALSE
	var/faction = 0
	var/ship_size = "Small Ships"
	/// Set only while an admin closes the vote: the choice the admin picked
	/// (null closes on the current tally) and the admin's key for the announcement.
	var/forced_choice = null
	var/forced_by = null
	New()
		if (vote != src)
			if (istype(vote))
				del(vote)
			vote = src
	Del()
		reset()
		..()

	proc/process()	//called by master_controller
		var/datum/vote_handle/H = active_request
		if (!is_current(H)) return
		if (mode)
			if (persistence_blocks_vote(mode, H.completion))
				to_chat(world, "<b>Voting aborted: persistent rounds cannot be ended or restarted by a vote.</b>")
				cancel_request(H)
				return
			// No more change mode votes after the game has started.
			// 3 is GAME_STATE_PLAYING, but that #define is undefined for some reason
			if ((mode == "gamemode" || mode == "ship selection") && ticker.current_state >= 2)
				to_chat(world, "<b>Voting aborted due to game start.</b>")
				reset()
				return

			// Calculate how much time is remaining by comparing current time, to time of vote start,
			// plus vote duration
			time_remaining = round((H.deadline - world.time)/10)

			if (world.time >= H.deadline)
				result(H)
			else if (tally_changed)
				// The open window counts down by itself, so it is only told about new
				// vote counts. Re-sending the whole page every second reloaded it in
				// front of every voter and reopened it after they had closed it.
				tally_changed = FALSE
				push_tally()

	proc/autogamemode()
		// A map with round types of its own asks once enough people are here to choose.
		var/list/types = map.persistence ? null : map.round_types()
		if (types)
			var/open = 0
			for (var/round_type in types)
				if (clients.len >= types[round_type])
					open++
			if (open > 1 && autogamemode_triggered == FALSE)
				autogamemode_triggered = TRUE
				initiate_vote("gamemode", "the server", TRUE)
			return
		if (!map.gamemode_vote)
			return
		if (map.persistence)
			return
		if (map.ID == MAP_BATTLE_SHIPS)
			if (faction == 3)
				initiate_vote("gamemode","the server", TRUE)
			else if (faction <= 2)
				initiate_vote("ship selection","the server", TRUE)
			return
		if (!map.is_RP && autogamemode_triggered == FALSE)
			initiate_vote("gamemode", "the server", TRUE)
			log_debug("The server has called a gamemode vote.")
			autogamemode_triggered = TRUE
			return
		else
			return


	proc/reset()
		close_ui()
		if (is_current(active_request))
			active_request.state = "cancelled"
			active_request.completion = null
			active_request.manager = null
		active_request = null
		callback = null
		initiator = null
		time_remaining = 0
		mode = null
		question = null
		default = null
		choices.Cut()
		voted.Cut()
		voting.Cut()
		current_votes.Cut()
		additional_text.Cut()
		choice_info.Cut()
		disabled.Cut()
		forced_choice = null
		forced_by = null

	proc/get_result()
		//get the highest number of votes
		var/greatest_votes = 0
		var/total_votes = 0
		for (var/option in choices)
			var/votes = choices[option]
			total_votes += votes
			if (votes > greatest_votes)
				greatest_votes = votes

		var/vote_threshold = total_votes * win_threshold


		//get all options with that many votes and return them in a list
		. = list()
		if (greatest_votes && greatest_votes >= vote_threshold)
			for (var/option in choices)
				if (choices[option] == greatest_votes)
					. += option
		return .

	proc/announce_result()
		var/list/winners = get_result()
		var/text = ""
		if (forced_by)
			if (forced_choice && (forced_choice in choices))
				winners = list(forced_choice)
				text = "<b>An administrator chose the result.</b><br>"
			else
				text = "<b>An administrator ended the vote early.</b><br>"
		if (!winners.len)
			if (default)
				winners += default
		if (winners.len)
			if (winners.len > 1)
			//	if (mode != "gamemode") // Here we are making sure we don't announce potential game modes
				text = "<b>Vote Tied Between:</b>\n"
				for (var/option in winners)
					var/display_opt = option
					if ((mode in list("map", "safehouse map", "battle map")) && map_id_to_title[option])
						display_opt = map_id_to_title[option]
					text += "\t[display_opt]\n"
			var/newwinner = pick(winners)
			. = newwinner

			for (var/key in current_votes)
				if (choices[current_votes[key]] == newwinner)
					round_voters += key // Keep track of who voted for the winning round.
			var/display_winner = newwinner
			if ((mode in list("map", "safehouse map", "battle map")) && map_id_to_title[newwinner])
				display_winner = map_id_to_title[newwinner]
			if (mode == "battle map")
				var/cast = 0
				for (var/option in choices)
					cast += choices[option]
				text += "<b>Battle map vote: <span class = 'ping'>[display_winner]</span> won[winners.len > 1 ? " the tie-break" : ""] with [choices[newwinner]] of [cast] vote\s.</b>"
			else
				text += "<b>Vote Result: <span class = 'ping'>[display_winner]</span></b><br>"
				text += "<b>The vote has ended.</b>"
		else if (mode == "battle map")
			text += "<b>Battle map vote: nobody voted, so the battle keeps its map.</b>"
		else if (mode == "request")
			text += "<b>Vote: nobody voted.</b>"
		else
			text += "<b>Vote Result: <span class = 'ping'>No</span> - Not enough YES votes (59% is needed)</b>"
		log_vote(text)
		to_chat(world, "<font color='purple'>[text]</font>")
		return .

	proc/result(datum/vote_handle/H)
		if (!is_current(H)) return FALSE
		if (persistence_blocks_vote(mode, H.completion) || !action_allowed(mode, H.completion))
			cancel_request(H)
			return FALSE
		// No yielding callbacks until the old session is terminal and detached.
		H.state = "resolved"
		var/resolved_mode = mode
		var/resolved_faction = faction
		var/list/completion = H.completion
		H.completion = null
		H.manager = null
		. = announce_result()
		H.winner = .
		active_request = null
		reset()
		if ((. || resolved_mode == "request") && completion && completion.len == 2)
			call(completion[1], completion[2])(.)
		// A completion may create or cancel another session. Never apply the
		// old route to it, even if the replacement already finished synchronously.
		if (generation != H.generation || active_request) return .
		if (persistence_blocks_vote(resolved_mode, completion) || !action_allowed(resolved_mode, completion)) return FALSE
		if (.) apply_result(resolved_mode, resolved_faction, ., completion)
		return .

	// Admin control: close the current vote now. With no choice it counts the
	// votes cast so far; with a choice (one of the vote's options) that choice wins.
	// The normal result path still applies its persistence and round-ending guards.
	proc/admin_close(admin_key, choice = null)
		var/datum/vote_handle/H = active_request
		if (!mode || !is_current(H)) return FALSE
		if (choice != null && !(choice in choices)) return FALSE
		var/display_choice = choice
		if ((mode in list("map", "safehouse map", "battle map")) && choice && map_id_to_title[choice])
			display_choice = map_id_to_title[choice]
		var/action = choice ? "forced the [mode] vote result to [display_choice]" : "ended the [mode] vote early"
		log_admin("[admin_key] [action].")
		message_admins("[admin_key] [action].")
		forced_choice = choice
		forced_by = admin_key
		result(H)
		return TRUE

	proc/apply_result(resolved_mode, resolved_faction, winner, list/completion)
		if (persistence_blocks_vote(resolved_mode, completion) || !action_allowed(resolved_mode, completion)) return FALSE
		. = winner
		if (.)
			switch(resolved_mode)
				if ("restart")
					if (. == "Restart Round")
						to_chat(world, "Round ending due to vote.")
						log_game("Ending the round due to restart vote.")
						map.next_win = world.time - 100
						map.round_finished = TRUE
						ticker.finished = TRUE
						processes.epochswap.restart_triggered = TRUE
						processes.epochswap.ready = TRUE
						log_admin("Restart Vote triggered an epoch vote.")
						message_admins("Restart Vote triggered an epoch vote.")
				if ("epoch")
					ticker.finished = TRUE
					processes.mapswap.restart_triggered = TRUE
					processes.mapswap.ready = TRUE
					processes.mapswap.fire()
				if ("map")
					ticker.finished = TRUE
					processes.mapswap.finished_at = world.time
					var/F = file("SQL/gamedata.txt")
					if (fexists("SQL/gamedata.txt"))
						fdel(F)
					var/winner_title = .
					if (map_id_to_title[.])
						winner_title = map_id_to_title[.]
					var/string1 = "map:[winner_title]\n"
					var/string2 = "players:[clients.len]\n"
					text2file("[string1][string2]","SQL/gamedata.txt")
				if ("gamemode")
					// The legacy process supplies this same swap as its callback.
					if (!completion || completion.len != 2 || completion[1] != processes.gamemode || completion[2] != "swap")
						processes.gamemode.swap(.)
				if ("save")
					if (. == "Save Now")
						var/save_block = persistence_save_vote_block_reason()
						if (save_block)
							to_chat(world, "<b>The save vote passed, but the save was skipped: [save_block]</b>")
						else
							log_game("Saving the world due to save vote.")
							spawn(0)
								if (ticker.savemap())
									nextsave = world.realtime + persistence_idle_save_interval()
				if ("ship selection")
					var/obj/map_metadata/battle_ships/battle_ships = map
					if (resolved_faction == 0)
						faction = 1
						ship_size = .
					else if (resolved_faction == 1)
						faction = 2
						battle_ships.load_map(lowertext(replacetext(., " ", "_")), "south")
					else if (resolved_faction == 2)
						faction = 3
						battle_ships.load_map(lowertext(replacetext(., " ", "_")), "north")
		return .

	proc/submit_vote(var/ckey, var/vote, session_generation)
		if (mode && is_current(active_request) && session_generation == generation)
			if (vote && vote >= 1 && vote <= choices.len)
				if (disabled.Find(choices[vote])) return FALSE
				if (current_votes[ckey])
					choices[choices[current_votes[ckey]]] = max(0, choices[choices[current_votes[ckey]]]-1)
				voted |= ckey
				choices[choices[vote]]++	//check this
				current_votes[ckey] = vote
				tally_changed = TRUE
				return vote
		return FALSE

	proc/initiate_vote(var/vote_type, var/initiator_key, var/automatic = FALSE, var/list/_callback = list())
		if (!action_allowed(vote_type, _callback)) return FALSE
		if (persistence_blocks_vote(vote_type, _callback))
			to_chat(world, "<b>Persistent rounds cannot be ended or restarted by a vote.</b>")
			return FALSE
		if (!mode)
			if (started_time != null && !(check_rights(R_ADMIN) || automatic))
				var/next_allowed_time = (started_time + config.vote_delay)
				if (next_allowed_time > world.time)
					return FALSE

			reset()
			var/setup_generation = generation
			win_threshold = 0.00
			default = null

			switch(vote_type)
				if ("restart")
					choices.Add("Restart Round","Continue Playing")
					win_threshold = 0.59
				if ("save")
					question = "Save the world now?"
					choices.Add("Save Now","Keep Playing")
					win_threshold = 0.59
				if ("epoch")
					for (var/epoch in processes.epochswap.epochs)
						if (!default)
							default = epoch
						choices.Add(epoch)
						choices[epoch] = 0
					for (var/epoch in processes.epochswap.epochs)
						if (clients.len < processes.epochswap.epochs[epoch])
							disabled[epoch] = "[processes.epochswap.epochs[epoch]] players needed"
				if ("map")
					for (var/map in processes.mapswap.maps)
						if (!default)
							default = map
						choices.Add(map)
						choices[map] = 0
					for (var/map in processes.mapswap.maps)
						if (clients.len < processes.mapswap.maps[map])
							disabled[map] = "[processes.mapswap.maps[map]] players needed"
				if ("battle map")
					// The Barracks picks the TDM battle world's next map (tdm_barracks/barracks_map_vote.dm).
					if (!tdm_barracks_active()) return FALSE
					question = "Next battle map"
					var/list/battle_maps = tdm_battle_map_choices(clients.len)
					if (!battle_maps.len) return FALSE
					for (var/id in battle_maps)
						choices.Add(id)
						choices[id] = 0
						choice_info[id] = battle_maps[id]
				if ("game mode")
					// The Barracks votes to switch the server to its other game (tdm_barracks/barracks_game_vote.dm).
					var/list/game_choices = tdm_game_vote_choices()
					if (!game_choices) return FALSE
					question = "Switch this server to [game_choices[1]]?"
					default = game_choices[2]
					for (var/option in game_choices)
						choices.Add(option)
						choices[option] = 0
				if ("safehouse map")
					var/obj/map_metadata/extraction_survival/M = map
					if (!istype(M) || M.round_closing) return FALSE
					var/list/catalog = M.hub_map_catalog()
					for (var/id in catalog)
						if (!default) default = id
						choices.Add(id)
						choices[id] = 0
				if ("call shuttle")
					// Station Crew: the crew decide whether to end the shift (station_shift.dm).
					question = "Call the escape shuttle and end the shift?"
					choices.Add("Call the shuttle", "Keep working")
					default = "Keep working"
					win_threshold = 0.5
				if ("custom")
					var/custom_question = player_input(usr, "What is the vote for?", null, null, "text", null, TRUE)
					if (!custom_question || mode || generation != setup_generation) return FALSE
					var/list/custom_options = list()
					for (var/i=1,i<=10,i++)
						var/option = capitalize(player_input(usr, "Please enter an option or hit cancel to finish", null, null, "text", null, TRUE))
						if (mode || generation != setup_generation || !usr.client) return FALSE
						if (!option) break
						custom_options.Add(option)
					question = custom_question
					choices = custom_options
					if (!choices.len)
						choices.Add("Yes")
						choices.Add("No")
				if ("gamemode")
					var/list/options = list()
					var/list/types = map.round_types()
					if (types)
						for (var/round_type in types)
							options += round_type
							if (clients.len < types[round_type])
								disabled[round_type] = "[types[round_type]] players needed"
						if (!default)
							default = map.default_round_type(clients.len)
					else if (map.ID == MAP_CAPITOL_HILL || map.ID == MAP_YELTSIN)
						options = list("Protect the VIP", "Siege",/* "Area Capture",*/ "Kills")
						if (!default)
							default = "Siege"
					else if (map.ID == MAP_WACO)
						options = list("Protect the VIP", "Siege",/* "Area Capture",*/ /*"Kills"*/)
						if (!default)
							default = "Siege"
					else if (map.ID == MAP_EFT_FACTORY)
						options = list("Hardcore")
						if (!default)
							default = "Hardcore"
					else if (!map.is_RP && !map.nomads && !map.civilizations)
						if(map.no_hardcore)
							options = list("Normal", "Competitive")
						else
							options = list("Normal", "Competitive", "Hardcore")
						if (!default)
							default = "Normal"
					else if (map.is_wasteland)
						options = list("After the Fall", "Nuclear","Zombie Apocalypse")
					else if (map.nomads || map.civilizations)
						options = list(
							"Classic (Stone Age Start)",
							"Auto-Research Mode",
							"Resource-Based Research",
							"Bronze Age (No Research)",
							"Medieval (No Research)",
							"Imperial Age (No Research)",
							"Industrial Age (No Research)",
							"Early Modern Age (No Research)",
							"WW2 Age (No Research)",
							"Modern Age (No Research)",
							"Digital Age (No Research)")
						if (!default)
							default = "Classic (Stone Age Start)"
					choices.Add(options)

				if ("ship selection")
					var/list/options = list()
					
					var/list/small_ships = list(
						"Patrol boat" = 0,
					)
					var/list/destroyers = list(
						"Indomitable" = 0,
						"Azula" = 0
					)
					var/list/battle_ships = list(
						"Kurama" = 0,
					)
					if (faction == 0)
						question = "What kind of ships should face each other?"
						options = list(
						"Small Ships" = 0,
						"Destroyers" = 10,
						"Battle Ships (OUT OF ROTATION)" = 999,
						)
						default = "Small Ships"

					else
						switch (faction)
							if (1)
								question = "What ship should the Redmenians use?"
							if (2)
								question = "What ship should the Blugoslavians use?"
						switch (ship_size)
							if ("Small Ships")
								options = small_ships
								default = "Patrol boat"
							if ("Destroyers")
								options = destroyers
								default = "Indomitable"
							if ("Battle Ships")
								options = battle_ships
								default = "Kurama"

					for (var/cur_option in options)
						choices.Add(cur_option)
						choices[cur_option] = 0
					for (var/cur_option in options)
						if (clients.len < options[cur_option])
							disabled[cur_option] = "[options[cur_option]] players needed"
						if (cur_option == "Small Ships" && (clients.len > 20))
							disabled[cur_option] = "20 players maximum"

				else
					return FALSE
			if (persistence_blocks_vote(vote_type, _callback) || !action_allowed(vote_type, _callback))
				reset()
				return FALSE
			mode = vote_type
			generation++
			active_request = new
			active_request.generation = generation
			active_request.manager = src
			active_request.deadline = world.time + (vote_type == "ship selection" ? (faction == 0 ? 450 : 300) : config.vote_period)
			active_request.completion = _callback.Copy()
			initiator = initiator_key
			started_time = world.time
			var/text = "[capitalize(mode)] vote started by [initiator]."
			if (mode == "custom")
				text += "\n[question]"

			log_vote(text)
			var/vote_seconds = round((active_request.deadline - world.time) / 10)
			if (mode == "battle map")
				to_chat(world, "<span class = 'deadsay'><b>Battle map vote started by [initiator].</b>\nThe battle world is empty, so the Barracks picks its next map: [choices.len] map\s suit the [clients.len] player\s here.\n<a href='?src=\ref[src]'>Open the ballot</a> or type <b>vote</b>. You have [vote_seconds] seconds, and can change your vote until then.</span>")
			else
				to_chat(world, "<span class = 'deadsay'><b>[text]</b>\n<a href='?src=\ref[src]'>Open the ballot</a> or type <b>vote</b> to place your vote.\nYou have [vote_seconds] seconds to vote.</span>")
			if (mode == "ship selection")
				world << sound('sound/effects/siren_once.ogg', repeat = FALSE, wait = FALSE, volume = 50, channel = 3)
			else
				world << sound('sound/ambience/alarm4.ogg', repeat = FALSE, wait = FALSE, volume = 50, channel = 3)

			if ((mode == "gamemode" || mode == "ship selection") && round_progressing)
				round_progressing = FALSE
				to_chat(world, "<font color='red'><b>Round start has been delayed.</b></font>")
			time_remaining = vote_seconds

			for (var/client/C in clients)
				if (C)
					show_window(C, TRUE)

			return TRUE
		return FALSE

	// Opens (or redraws) the vote window for one client. Closing it with the
	// title bar X tells Topic, so a closed window stays closed.
	proc/show_window(client/C, sized = FALSE)
		if (!C)
			return
		show_browse(C, interface(C), sized ? "window=vote;size=500x800" : "window=vote")
		if (C.mob)
			onclose(C.mob, "vote", src)

	// Sends the current vote counts, seconds left and each voter's own pick to
	// every open vote window without reloading it.
	proc/push_tally()
		if (!mode)
			return
		var/list/counts = list()
		for (var/i = 1, i <= choices.len, i++)
			counts += (choices[choices[i]] || 0)
		var/list/data = list("generation" = generation, "counts" = counts, "left" = time_remaining, "pick" = 0)
		for (var/client/C in voting.Copy())
			if (!C)
				voting -= C
				continue
			data["pick"] = current_votes[C.ckey] || 0
			C << output(list2params(list(json_encode(data))), "vote.browser:voteUpdate")

	// What the window calls choice number i: maps go by their title.
	proc/choice_title(i)
		var/id = choices[i]
		if (mode in list("map", "safehouse map", "battle map"))
			if (map_id_to_title[id])
				return map_id_to_title[id]
			if (mode == "map")
				return capitalize(lowertext(id))
		return id

	// The one line description under choice number i, or null.
	proc/choice_desc(i)
		var/id = choices[i]
		switch (mode)
			if ("map", "safehouse map", "battle map")
				return map_id_to_desc[id]
			if ("epoch")
				return processes.epochswap.epoch_desc[id]
			if ("gamemode")
				return map?.round_type_words(id) || processes.gamemode.gamemode_desc[id]
		return null

	// The era a choice is listed under (choice_info), or null for an ungrouped vote.
	proc/choice_era(i)
		var/list/info = choice_info[choices[i]]
		return islist(info) ? info["epoch"] : null

	// "World War II (1931-1948)" -> list("World War II", "1931-1948").
	proc/era_parts(era)
		var/cut = findtext(era, " (")
		if (!cut)
			return list(era, "")
		return list(copytext(era, 1, cut), replacetext(copytext(era, cut + 2), ")", ""))

	// The heading of the running vote and the line under it.
	proc/window_title()
		if (question)
			return question
		switch (mode)
			if ("restart")
				return "Restart the round?"
			if ("epoch")
				return "Next epoch"
			if ("map")
				return "Next map"
			if ("safehouse map")
				return "Next safehouse map"
			if ("gamemode")
				return "Game mode"
		return capitalize(mode)

	proc/window_hint()
		if (mode == "battle map")
			return "The battle world is empty, so the Barracks picks its map. Every map here can start with the [clients.len] player\s present."
		if (win_threshold > 0)
			return "Passes with [round(win_threshold * 100)]% of the votes cast. You can change your vote until time runs out."
		return "Most votes wins. You can change your vote until time runs out."

	// The look of the vote window, after common_browser_style.
	proc/window_style()
		return {"<style>
body { background: #2c1d0d; line-height: 1.35; overflow-y: scroll; }
.vt-top { position: sticky; top: 0; z-index: 5; background: #392611; border-bottom: 1px solid #1a1108; box-shadow: 0 3px 8px rgba(0,0,0,0.45); }
.vt-head { padding: 10px 14px 8px 14px; overflow: hidden; }
.vt-clock { float: right; margin-left: 12px; text-align: center; min-width: 62px; padding: 3px 6px 4px 6px; background: #271a0c; border: 1px solid #1a1108; }
.vt-clock b { display: block; font-size: 24px; line-height: 1.1; color: #f0e6c8; }
.vt-clock small { display: block; font-size: 10px; letter-spacing: 1px; text-transform: uppercase; color: #b0a080; }
.vt-hurry b { color: #ff8040; }
.vt-kicker { font-size: 11px; letter-spacing: 1px; text-transform: uppercase; color: #b0a080; }
.vt-title { font-size: 22px; font-weight: bold; line-height: 1.2; color: #f0e6c8; }
.vt-sub { font-size: 12px; color: #c9bfa6; margin-top: 2px; }
.vt-drain { height: 3px; background: #1a1108; }
.vt-drain div { height: 3px; background: #ff8040; }
.vt-mine { padding: 5px 14px; font-size: 13px; background: #271a0c; overflow: hidden; white-space: nowrap; }
.vt-mine b { color: #ffb070; }
#vote-lead { float: right; margin-left: 10px; color: #b0a080; }
.vt-filter { padding: 6px 14px 7px 14px; }
.vt-q { width: 100%; box-sizing: border-box; padding: 4px 8px; margin: 0 0 6px 0; font-family: inherit; font-size: 13px; color: #e1e1d7; background: #1a1108; border: 1px solid #5a4020; }
a.vt-tab, a.vt-tab:link, a.vt-tab:visited, a.vt-tab:active { display: inline-block; margin: 0 3px 3px 0; padding: 2px 8px; font-size: 12px; color: #c9bfa6; background: #271a0c; border: 1px solid #1a1108; cursor: pointer; }
a.vt-tab:hover { color: #ff8040; }
a.vt-tab i { font-style: normal; color: #8f8263; margin-left: 3px; }
a.vt-tab-on, a.vt-tab-on:link, a.vt-tab-on:visited, a.vt-tab-on:active, a.vt-tab-on:hover { color: #1a1108; background: #ff8040; border-color: #ff8040; font-weight: bold; }
a.vt-tab-on i { color: #5a2a10; }
.vt-list { padding: 0 8px 4px 8px; }
.vt-era { margin: 12px 6px 4px 6px; padding-bottom: 2px; border-bottom: 1px solid #5a4020; font-size: 15px; font-weight: bold; color: #f0e6c8; }
.vt-era span { font-size: 12px; font-weight: normal; color: #b0a080; margin-left: 6px; }
.vt-era i { float: right; font-size: 11px; font-style: normal; font-weight: normal; color: #8f8263; padding-top: 3px; }
.vt-row { position: relative; margin: 3px 0; background: #392611; border: 1px solid #1a1108; border-left: 4px solid #1a1108; overflow: hidden; }
.vt-bar { position: absolute; left: 0; top: 0; bottom: 0; width: 0; background: #5c3a18; }
a.vt-pick, a.vt-pick:link, a.vt-pick:visited, a.vt-pick:active, .vt-nopick { position: relative; display: block; margin: 0; padding: 6px 10px 6px 10px; color: #e1e1d7; background: transparent; border: 0; cursor: pointer; overflow: hidden; }
a.vt-pick:hover { color: #e1e1d7; background: rgba(255,128,64,0.14); }
.vt-n { float: right; min-width: 30px; margin-left: 10px; text-align: right; font-size: 20px; font-weight: bold; line-height: 1.15; color: #f0e6c8; }
.vt-zero .vt-n { color: #6f5a3c; font-weight: normal; }
.vt-name { font-size: 15px; font-weight: bold; }
.vt-need { font-size: 11px; color: #b0a080; margin-left: 6px; white-space: nowrap; }
.vt-tag { display: none; margin-left: 6px; padding: 0 5px; font-size: 10px; font-weight: bold; letter-spacing: 1px; text-transform: uppercase; color: #1a1108; background: #ff8040; }
.vt-desc { display: block; font-size: 12px; font-style: italic; color: #b0a080; }
.vt-lead .vt-n { color: #ffb070; }
.vt-you { border-color: #ff8040; border-left-color: #ff8040; background: #4a2f14; }
.vt-you .vt-tag { display: inline-block; }
.vt-you .vt-name { color: #ffb070; }
.vt-off { opacity: 0.55; }
.vt-nopick { cursor: default; }
.vt-why { font-size: 11px; color: #d0a070; margin-left: 6px; }
.vt-admin { position: absolute; z-index: 2; right: 6px; top: 50%; margin-top: -11px; font-size: 11px; }
.vt-admin + a.vt-pick { margin-right: 54px; }
.vt-tight .vt-desc { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.vt-tight .vt-row:hover .vt-desc, .vt-tight .vt-you .vt-desc { white-space: normal; }
.vt-none { padding: 18px 14px; text-align: center; color: #b0a080; font-style: italic; }
.vt-foot { padding: 8px 14px 14px 14px; overflow: hidden; font-size: 12px; }
.vt-foot .vt-close { float: right; }
</style>"}

	// Runs in the open window: counts down by itself and takes new counts and the
	// voter's own pick from push_tally(), so the page is never reloaded mid vote.
	proc/window_script()
		return {"
function vEl(id) { return document.getElementById(id); }
function vText(e) { return e ? (e.textContent || e.innerText || '') : ''; }
function vRow(i) { return vEl('vote-row-' + i) || vEl('vote-off-' + i); }
function voteShowLeft() {
	var s = Math.max(0, voteLeft), m = Math.floor(s / 60), r = s % 60;
	var e = vEl('vote-left'); if (e) e.innerHTML = m + ':' + (r < 10 ? '0' : '') + r;
	var c = vEl('vote-clock'); if (c) c.className = s <= 10 ? 'vt-clock vt-hurry' : 'vt-clock';
	var d = vEl('vote-drain'); if (d && voteTotal > 0) d.style.width = Math.min(100, s * 100 / voteTotal) + '%';
}
function voteCount(i) { return parseInt(vText(vEl('vote-count-' + i)), 10) || 0; }
function votePaint() {
	var total = 0, best = 0, lead = 0, tied = 0, i, n;
	for (i = 1; i <= voteN; i++) {
		n = voteCount(i); total += n;
		if (n > best) { best = n; lead = i; tied = 1; } else if (n > 0 && n == best) tied++;
	}
	for (i = 1; i <= voteN; i++) {
		var row = vEl('vote-row-' + i); if (!row) continue;
		n = voteCount(i);
		var bar = vEl('vote-bar-' + i); if (bar) bar.style.width = (total ? Math.round(n * 100 / total) : 0) + '%';
		row.className = 'vt-row' + (i == votePick ? ' vt-you' : '') + (n > 0 && n == best ? ' vt-lead' : '') + (n ? '' : ' vt-zero');
	}
	var mine = vEl('vote-mine'), pick = vEl('vote-name-' + votePick);
	if (mine) mine.innerHTML = pick ? 'Your vote: <b>' + pick.innerHTML + '</b>' : 'You have not voted yet - click a choice to vote.';
	var top = vEl('vote-lead'), first = vEl('vote-name-' + lead);
	if (top) top.innerHTML = !best ? 'No votes yet' : (tied > 1 ? tied + ' tied on ' + best : 'Leading: ' + (first ? first.innerHTML : '') + ' (' + best + ')');
}
function voteMark(i) { votePick = i; votePaint(); }
function voteSetEra(k) {
	voteEra = k;
	for (var j = 0; j <= voteEras; j++) { var t = vEl('vote-tab-' + j); if (t) t.className = 'vt-tab' + (j == k ? ' vt-tab-on' : ''); }
	voteFilter();
	return false;
}
function voteFilter() {
	var q = vEl('vote-q'), s = q ? q.value.toLowerCase() : '', shown = 0, per = {}, i, j;
	for (i = 1; i <= voteN; i++) {
		var row = vRow(i); if (!row) continue;
		var era = parseInt(row.getAttribute('data-era'), 10) || 0;
		var ok = (!voteEra || era == voteEra) && (!s || (vText(vEl('vote-name-' + i)) + ' ' + vText(vEl('vote-desc-' + i))).toLowerCase().indexOf(s) >= 0);
		row.style.display = ok ? '' : 'none';
		if (ok) { shown++; per\[era\] = 1; }
	}
	for (j = 1; j <= voteEras; j++) { var h = vEl('vote-era-' + j); if (h) h.style.display = per\[j\] ? '' : 'none'; }
	var none = vEl('vote-none'); if (none) none.style.display = shown ? 'none' : '';
}
function voteUpdate(json) {
	var d; try { d = JSON.parse(json); } catch (err) { return; }
	if (!d || d.generation != voteGen) return;
	voteLeft = d.left; voteShowLeft();
	for (var i = 0; i < d.counts.length; i++) { var c = vEl('vote-count-' + (i + 1)); if (c) c.innerHTML = d.counts\[i\]; }
	if (typeof d.pick == 'number') votePick = d.pick;
	votePaint();
}
setInterval(function () { voteLeft--; voteShowLeft(); }, 1000);
voteShowLeft(); votePaint();
"}

	proc/interface(var/client/C)
		if (!C)	return
		var/admin = FALSE
		if (C.holder)
			if (C.holder.rights & R_ADMIN)
				admin = TRUE
		voting |= C
		var/list/out = list("<html><head><title>Voting Panel</title></head><body>[common_browser_style][window_style()]")
		if (mode)
			var/total_time = (active_request && started_time != null) ? max(1, round((active_request.deadline - started_time) / 10)) : max(1, time_remaining)
			var/my_pick = current_votes[C.ckey] || 0

			// Eras in listing order, when the vote type groups its choices (choice_info).
			var/list/eras = list()
			for (var/i = 1, i <= choices.len, i++)
				var/era = choice_era(i)
				if (era)
					eras[era] = eras[era] + 1

			out += "<div class='vt-top'><div class='vt-head'>"
			out += "<div class='vt-clock' id='vote-clock'><b id='vote-left'>[time_remaining]</b><small>left</small></div>"
			out += "<div class='vt-kicker'>[mode == "battle map" ? "Barracks vote" : "[capitalize(mode)] vote"][initiator ? " - started by [initiator]" : ""]</div>"
			out += "<div class='vt-title'>[window_title()]</div>"
			out += "<div class='vt-sub'>[window_hint()]</div>"
			out += "</div><div class='vt-drain'><div id='vote-drain'></div></div>"
			out += "<div class='vt-mine'><span id='vote-lead'></span><span id='vote-mine'></span></div>"
			if (choices.len > 10 || eras.len > 1)
				out += "<div class='vt-filter'>"
				if (choices.len > 10)
					out += "<input class='vt-q' id='vote-q' type='text' placeholder='Search [choices.len] choices...' oninput='voteFilter()' onkeyup='voteFilter()'>"
				if (eras.len > 1)
					out += "<a class='vt-tab vt-tab-on' id='vote-tab-0' href='#' onclick='return voteSetEra(0)'>All<i>[choices.len]</i></a>"
					var/tab = 0
					for (var/era in eras)
						tab++
						var/list/parts = era_parts(era)
						out += "<a class='vt-tab' id='vote-tab-[tab]' href='#' onclick='return voteSetEra([tab])' title='[parts[2]]'>[parts[1]]<i>[eras[era]]</i></a>"
				out += "</div>"
			// A long list keeps each description to one line until the row is pointed at.
			out += "</div><div class='vt-list[choices.len > 10 ? " vt-tight" : ""]'>"

			var/last_era = null
			for (var/i = 1, i <= choices.len, i++)
				var/id = choices[i]
				var/votes = choices[id]
				if (!votes)	votes = 0
				var/era = choice_era(i)
				var/era_index = era ? eras.Find(era) : 0
				if (era && era != last_era)
					last_era = era
					var/list/parts = era_parts(era)
					out += "<div class='vt-era' id='vote-era-[era_index]'><i>[eras[era]] map\s</i>[parts[1]]<span>[parts[2]]</span></div>"

				var/list/info = choice_info[id]
				var/needed = (islist(info) && isnum(info["players"]) && info["players"] > 0) ? "<span class='vt-need'>[info["players"]]+ players</span>" : ""
				var/desc = choice_desc(i)
				desc = desc ? "<span class='vt-desc' id='vote-desc-[i]'>[desc]</span>" : ""
				var/extra = additional_text.len >= i ? additional_text[i] : ""

				if (disabled.Find(id))
					// Cannot be voted for: shown greyed with the reason.
					out += "<div class='vt-row vt-off' id='vote-off-[i]' data-era='[era_index]'><div class='vt-nopick'><span class='vt-name' id='vote-name-[i]'>[choice_title(i)]</span><span class='vt-why'>[disabled[id]]</span>[desc]</div></div>"
					continue
				out += "<div class='vt-row' id='vote-row-[i]' data-era='[era_index]'><div class='vt-bar' id='vote-bar-[i]'></div>"
				if (admin)
					out += "<div class='vt-admin'><a href='?src=\ref[src];generation=[generation];vote=force;choice=[i]' title='End the vote with this result'>Force</a></div>"
				out += "<a class='vt-pick' href='?src=\ref[src];generation=[generation];vote=[i]' onclick='voteMark([i])'>"
				out += "<span class='vt-n' id='vote-count-[i]'>[votes]</span>"
				out += "<span class='vt-name' id='vote-name-[i]'>[choice_title(i)]</span><span class='vt-tag'>Your vote</span>[needed][extra][desc]</a>"
				out += "</div>"

			out += "<div class='vt-none' id='vote-none' style='display:none'>Nothing matches. Clear the search or pick another era.</div></div>"
			out += "<script>var voteGen = [generation], voteLeft = [time_remaining], voteTotal = [total_time], votePick = [my_pick], voteN = [choices.len], voteEras = [eras.len], voteEra = 0;[window_script()]</script>"
			out += "<div class='vt-foot'>"
			if (admin)
				out += "<a href='?src=\ref[src];generation=[generation];vote=end' title='Close the vote now on the current votes'>End Vote Now</a> "
			if (admin && mode != "map")
				out += "<a href='?src=\ref[src];generation=[generation];vote=cancel'>Cancel Vote</a> "
		else
			out += "<div class='vt-top'><div class='vt-head'><div class='vt-kicker'>No vote is running</div><div class='vt-title'>Start a vote</div>"
			out += "<div class='vt-sub'>Everyone online is asked, and the result is announced in chat.</div></div></div><div class='vt-list'>"
			// battle map (Barracks only)
			if (tdm_barracks_active())
				var/map_block = tdm_barracks.map_vote_block()
				if (!map_block)
					out += "<div class='vt-row'><a class='vt-pick' href='?src=\ref[src];vote=battlemap'><span class='vt-name'>Battle map</span><span class='vt-desc'>Pick the map the empty battle world loads next.</span></a></div>"
				else
					out += "<div class='vt-row vt-off'><div class='vt-nopick'><span class='vt-name'>Battle map</span><span class='vt-desc'>[map_block]</span></div></div>"
			//restart
			if (!persistence_blocks_vote("restart") && (admin || config.allow_vote_restart))
				out += "<div class='vt-row'><a class='vt-pick' href='?src=\ref[src];vote=restart'><span class='vt-name'>Restart</span><span class='vt-desc'>Ask everyone whether to end this round.</span></a></div>"
			else
				out += "<div class='vt-row vt-off'><div class='vt-nopick'><span class='vt-name'>Restart</span><span class='vt-why'>Disallowed</span></div></div>"
			if (persistence_round_active())
				var/save_block = persistence_save_vote_block_reason()
				if (!save_block)
					out += "<div class='vt-row'><a class='vt-pick' href='?src=\ref[src];vote=save'><span class='vt-name'>Save progress</span><span class='vt-desc'>Ask everyone whether to save the world now.</span></a></div>"
				else
					out += "<div class='vt-row vt-off'><div class='vt-nopick'><span class='vt-name'>Save progress</span><span class='vt-desc'>[save_block]</span></div></div>"
			if (admin)
				out += "<div class='vt-era'>Admin</div>"
				out += "<div class='vt-row'><a class='vt-pick' href='?src=\ref[src];vote=toggle_restart'><span class='vt-name'>Player restart votes: [config.allow_vote_restart?"Allowed":"Disallowed"]</span><span class='vt-desc'>Click to switch.</span></a></div>"
				out += "<div class='vt-row'><a class='vt-pick' href='?src=\ref[src];vote=gamemode'><span class='vt-name'>Gamemode</span></a></div>"
				//custom
				out += "<div class='vt-row'><a class='vt-pick' href='?src=\ref[src];vote=custom'><span class='vt-name'>Custom</span><span class='vt-desc'>Your own question with up to ten options.</span></a></div>"
			out += "</div><div class='vt-foot'>"
		out += "<a class='vt-close' href='?src=\ref[src];generation=[generation];vote=close'>Close</a></div></body></html>"

		return jointext(out, "")


	Topic(href,href_list[],hsrc)
		if (!usr || !usr.client)	return	//not necessary but meh...just in-case somebody does something stupid
		if (href_list["close"]) // closed with the title bar X (see show_window)
			voting -= usr.client
			return
		if (href_list["vote"] && (mode || href_list["generation"]) && text2num(href_list["generation"]) != generation) return
		switch(href_list["vote"])
			if ("close")
				voting -= usr.client
				show_browse(usr, null, "window=vote")
				return
			if ("cancel")
				if (usr.client.holder)
					reset()
			if ("end")
				if (check_rights(R_ADMIN))
					admin_close(usr.key)
					return
			if ("force")
				if (check_rights(R_ADMIN))
					var/index = round(text2num(href_list["choice"]))
					if (index >= 1 && index <= choices.len)
						admin_close(usr.key, choices[index])
					return
			if ("toggle_restart")
				if (usr.client.holder)
					config.allow_vote_restart = !config.allow_vote_restart
			if ("toggle_gamemode")
				if (usr.client.holder)
					config.allow_vote_mode = !config.allow_vote_mode
			if ("restart")
				if (config.allow_vote_restart || usr.client.holder)
					if (config.vote_no_dead && usr.stat == DEAD && !usr.client.holder)
						to_chat(usr, "You can't start restart votes if you are not playing.")
						return FALSE
					if (config.allowedgamemodes != "TDM")
						if (map.nomads && clients.len < 5 && ((world.time-round_start_time)>108000) && !usr.client.holder)
							to_chat(usr, "You can't start restart votes if the server population is lower than <b>five</b> and the round has been going for over <b>three</b> hours.")
							return FALSE
					initiate_vote("restart",usr.key)
			if ("save")
				var/save_block = persistence_save_vote_block_reason()
				if (save_block)
					to_chat(usr, save_block)
					return FALSE
				if (config.vote_no_dead && usr.stat == DEAD && !usr.client.holder)
					to_chat(usr, "You can't start save votes if you are not playing.")
					return FALSE
				if (initiate_vote("save",usr.key))
					last_persistence_save_vote_time = world.time
			if ("custom")
				if (usr.client.holder)
					initiate_vote("custom",usr.key)
			if ("gamemode")
				if (usr.client.holder)
					initiate_vote("gamemode",usr.key)
			if ("battlemap")
				// Started from the Barracks: it says why when it cannot start.
				if (tdm_barracks_active())
					tdm_barracks.start_map_vote(usr.client)
					if (mode == "battle map")
						return // start_map_vote opened the ballot
			else
				var/t = round(text2num(href_list["vote"]))
				if (t && divine_avatar_voteless(usr)) // divine_avatar_touch.dm
					return
				if (t) // It starts from TRUE, so there's no problem
					if (submit_vote(usr.ckey, t, text2num(href_list["generation"])))
						// The open page marks the pick itself; redrawing it would lose
						// the voter's place, era and search in a long list.
						voting |= usr.client
						tally_changed = FALSE
						push_tally()
						return
		usr.vote()


/// Verb that opens the voting window.
/mob/verb/vote()
	set category = "OOC"
	set name = "Vote"

	if (vote)
		vote.show_window(client, TRUE)
