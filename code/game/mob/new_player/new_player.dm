//This file was auto-corrected by findeclaration.exe on 25.5.2012 20:42:33

/// Returns the mob type created for the job titled rank, or null when no such job exists.
/proc/job2mobtype(rank)
	for (var/datum/job/J in job_master.occupations)
		if (J.title == rank)
			return /mob/living/human

/mob/new_player
	var/tmp/lobby_join_active = FALSE
	var/tmp/client/lobby_join_client
	var/tmp/lobby_join_native = FALSE
	var/tmp/obj/map_metadata/lobby_join_map
	var/tmp/lobby_join_game_id
	var/tmp/lobby_join_validation = FALSE
	var/tmp/list/lobby_join_jobs
	var/tmp/lobby_join_selected
	// Last own-lobby attempt only; never retain prompt text, roles or history.
	var/tmp/lobby_join_attempts = 0
	var/tmp/lobby_join_phase = "not_entered"
	var/tmp/lobby_join_reason = "none"
	var/tmp/lobby_join_tick
	var/tmp/lobby_join_result
	var/ready = FALSE
	var/spawning = FALSE //Referenced when you want to delete the new_player later on in the code.
	var/totalPlayers = 0		 //Player counts for the Lobby tab
	var/desired_job = null // job title. This is for join queues.
	var/datum/job/delayed_spawning_as_job = null // job title. Self explanatory.

	var/pregameBrowserLoaded = FALSE

	universal_speak = TRUE

	invisibility = 101

	density = FALSE
	stat = 2
	canmove = FALSE

	anchored = TRUE	//  don't get pushed around


var/global/redirect_all_players = null
/mob/new_player/New()
	mob_list += src
	new_player_mob_list += src


	spawn (10)
		if (client)
			movementMachine_clients -= client
	if (!client || !client.holder || (client.holder.rank != "Host" && client.holder.rank != "Admiral"))
		if (redirect_all_players)
			for (var/C in clients)
				winset(C, null, "mainwindow.flash=1")
				C << link(redirect_all_players)
	spawn(20)
		if (map && map.ID == MAP_THE_ART_OF_THE_DEAL)
			show_browse(src, "<script>window.location.href='https://civ13.github.io/civ13-wiki/gamemodes/The_Art_of_the_Deal';</script>","window=wiki;size=820x650")
		if (map && map.ID == MAP_GULAG13)
			show_browse(src, "<script>window.location.href='https://civ13.github.io/civ13-wiki/maps/Gulag_13';</script>","window=wiki;size=820x650")
		if (map && map.ID == MAP_PEPELSIBIRSK)
			show_browse(src, "<script>window.location.href='https://civ13.github.io/civ13-wiki/maps/Pepelsibirsk';</script>","window=wiki;size=820x650")
		if (map && map.ID == MAP_WIZARD_BOY)
			show_browse(src, "<script>window.location.href='https://civ13.github.io/civ13-wiki/gamemodes/wizard_boy_quickstart';</script>","window=wiki;size=820x650")
/mob/new_player/Destroy()
	new_player_mob_list -= src
	..()

/mob/new_player/say(var/message)
	message = sanitize(message)

	if (!message)
		return

	log_say("New Player/[key] : [message]")

	if (client)
		if (client.prefs.muted & MUTE_DEADCHAT)
			to_chat(src, "<span class = 'red'>You cannot talk in lobbychat (muted).</span>")
			return

		if (client.handle_spam_prevention(message,MUTE_DEADCHAT))
			return
		if (!client.holder)
			if (!config.ooc_allowed)
				to_chat(src, "<span class='danger'>OOC is globally muted.</span>")
				return
			if (!config.dooc_allowed && (stat == DEAD))
				to_chat(usr, "<span class='danger'>OOC for dead mobs has been turned off.</span>")
				return
			if (client.prefs.muted & MUTE_OOC)
				to_chat(src, "<span class='danger'>You cannot use OOC (muted).</span>")
				return
			if (client.handle_spam_prevention(message,MUTE_OOC))
				return
			if (findtext(message, "byond://"))
				to_chat(src, "<b>Advertising other servers is not allowed.</b>")
				log_admin("[key_name(client)] has attempted to advertise in OOC: [message]")
				message_admins("[key_name_admin(client)] has attempted to advertise in OOC: [message]", key_name_admin(client))
				return
	for (var/new_player in new_player_mob_list)
		if (new_player:client) // sanity check
			to_chat(new_player, CHAT_TYPED(CHAT_OOC, create_text_tag("lobby", "LOBBY:", new_player:client) + "<span class='deadsay'><b>[capitalize(key)]</b>:</span> [capitalize(message)]"))
	webhook_send_lobby(key, capitalize(message))

	return TRUE

/// Verb that opens the lobby panel.
/mob/new_player/verb/new_player_panel()
	set src = usr
	new_player_panel_proc()

/// Builds and shows the lobby panel window for this player.
/mob/new_player/proc/new_player_panel_proc()
	loc = null // so sometimes when people serverswap (tm) they get this window despite not being on the title screen - Kachnov
	// don't know if the above actually works

	var/output_stylized = {"
	<html>
	<head>
	[common_browser_style]
	<script>
		document.attachEvent('onclick', function(event) {
			if (event.shiftKey) {
				event.returnValue = false;
			}
		});
	</script>
	</head>
	<body><center>
	PLACEHOLDER
	</body></html>
	"}

	var/output = "<div align='center'><b>Welcome, [key]!</b>"
	output +="<hr>"
	output += "<p><a href='byond://?src=\ref[src];show_preferences=1'>Setup Character & Preferences</A></p>"

	if (region_gateway_room_here() && !region_gateway_overview_session(client))
		output += "<p><a href='byond://?src=\ref[src];late_join=1'>Open Cartographer's Room</a></p>"
	else if (!ticker || ticker.current_state <= GAME_STATE_PREGAME)
		output += "<p><a href='byond://?src=\ref[src];ready=0'>The game has not started yet.</a></p>"
	else
		if (map.tribes)
			output += "<p><a href='byond://?src=\ref[src];tribes=1'>Join a Tribe!</a></p>"
		else if (map.campaign)
			output += "<p><a href='byond://?src=\ref[src];join_campaign=1'>Join Game!</a></p>"
		else if (map.civilizations && !map.nomads)
			output += "<p><a href='byond://?src=\ref[src];civilizations=1'>Join a Civilization!</a></p>"
		else if (map.nomads || map.ID == MAP_ANTARCTICA || map.ID == MAP_LIGHTS_OUT || map.ID == MAP_WIZARD_BOY)
			output += "<p><a href='byond://?src=\ref[src];nomads=1'>Join!</a></p>"
		else
			output += "<p><a href='byond://?src=\ref[src];late_join=1'>["Join Game!"]</a></p>"

	var/height = 310
	if (region_gateway_lobby_room_url())
		output += "<p><a href='byond://?src=\ref[src];return_to_gateway=1'>Return to Cartographer's Room</a></p>"
		height += 30
	output += "<p><a href='byond://?src=\ref[src];changelog=1'>What's New</A></p>"
	if (practice_room_available())
		output += "<p><a href='byond://?src=\ref[src];practice=1'>Practice Room</A></p>"
		height += 30
	if (client && client.holder)
		output += "<p><a href='byond://?src=\ref[src];observe=1'>Observe</A></p>"
	else if (map && map.ID != MAP_CAMPAIGN && map.ID != MAP_NATIONSRP_COLDWAR_CMP )
		output += "<p><a href='byond://?src=\ref[src];observe=1'>Observe</A></p>"

	output += "</div>"

	show_browse(client, null, "window=playersetup;")
	show_browse(client, replacetext(output_stylized, "PLACEHOLDER", output), "window=playersetup;size=280x[height];can_close=0;can_resize=0")
	return

/mob/new_player/Stat()
// Commented out as it is not working as intended and bugs out the Status tab in the Statpanel.
	/*if(ticker)
		if(ticker.current_state == GAME_STATE_PLAYING)
			show_browse(src, null, "window=playerlist")
			return

		if((ticker.current_state == GAME_STATE_PREGAME))// && going)
			client << output(list2params(list("[ticker.pregame_timeleft][round_progressing ? "" : " (DELAYED)"]")), "playerlist.browser:setTimeToStart")
		//if((ticker.current_state == GAME_STATE_PREGAME))// && !going)
		//	client << output(list2params(list("[ticker.pregame_timeleft][round_progressing ? "" : " (DELAYED)"]")), "playerlist.browser:setTimeToStart")

		for(var/mob/new_player/player in player_list)
			if(client) // Add later professional choice
				//if(player.ready && player.client.work_chosen)
				//	client << output(list2params(list("[player.client.work_chosen]", "[player.client.key]")), "playerlist.browser:addPlayerCell")
				//else
				client << output(list2params(list("Player", "[player.client.key]")), "playerlist.browser:addPlayerCell")
				client << output(list2params(list()), "playerlist.browser:renderPlayerList")
				player.updateTimeToStart()*/

	if (client.status_tabs && (client.add_stat_tab("Status") || client.statpanel_tab == "Status") && ticker)
		client.add_stat("<h3>Lobby</h3>")

		// by counting observers, our playercount now looks more impressive - Kachnov
		if (ticker.current_state == GAME_STATE_PREGAME)
			client.add_stat("<b>Time Until Joining Allowed:</b>", "[ticker.pregame_timeleft][round_progressing ? "" : " (DELAYED)"]")

		client.add_stat("<b>Players in lobby:</b>", totalPlayers)

		totalPlayers = 0
		var/list/player_keys = list()
		for (var/mob/new_player/player in new_player_mob_list)
			if (player.client)
				player_keys += player.client.key
				++totalPlayers
		client.add_stat("<b>Player List:</b>", jointext(player_keys, ", "))
		client.add_stat("")

	..()


/mob/new_player/Topic(href, href_list[])
	if (lobby_join_active)
		return FALSE
	if (!client)	return FALSE

	if (href_list["return_to_gateway"])
		return region_gateway_lobby_return(src)

	if (href_list["show_preferences"])
		client.prefs.ShowChoices(src)
		return TRUE

	if (href_list["changelog"])
		client.show_player_changelog()
		return TRUE

	if (href_list["ready"])
		if (!ticker || ticker.current_state <= GAME_STATE_PREGAME) // Make sure we don't ready up after the round has started
			ready = text2num(href_list["ready"])
			if (ready && get_trait_selection_error(client.prefs.traits))
				ready = FALSE
				WWalert(src, "Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]", "Error")
		else
			ready = FALSE

	if (href_list["practice"])
		practice_room_open(src)
		return TRUE

	if (href_list["refresh"])
		show_browse(src, null, "window=playersetup") //closes the player setup window)
		new_player_panel_proc()

	if (href_list["observe"])
		if ((map.campaign || map.ID == MAP_NATIONSRP_COLDWAR_CMP) && !client.holder)
			WWalert(src,"You cannot observe during this round.","Error")
			return TRUE

		if (client && client.quickBan_isbanned("Observe"))
			WWalert(src,"You're banned from observing.","Error")
			return TRUE

		if (WWinput(src, "Are you sure you wish to observe?", "Player Setup", "Yes", list("Yes","No")) == "Yes")
			if (!client)	return TRUE
			var/mob/observer/ghost/observer = new(150, 317, 1)

			spawning = TRUE
			src << sound(null, repeat = FALSE, wait = FALSE, volume = 85, channel = TRUE) // MAD JAMS can't last forever yo

			observer.started_as_observer = TRUE
			#ifdef OPENDREAM
			client?.unload_pregame()
			#endif
			close_spawn_windows()
			var/turf/T = spirit_observer_start_turf() // spirit_observe.dm
			if (!T)
				T = get_turf(locate(1,1,multiz_top_z()))
			if (T)
				observer.loc = T
			else
				to_chat(src, "<span class='danger'>Could not locate an observer spawn point. Use the Teleport verb to jump to another map point.</span>")
			observer.timeofdeath = world.time // Set the time of death so that the respawn timer works correctly.

			announce_ghost_joinleave(src)
			client.prefs.update_preview_icons()

			if (client.prefs.preview_icons.len)
				observer.icon = client.prefs.preview_icons[1]

			observer.alpha = 127

			if (client.prefs.be_random_name)
				client.prefs.real_name = random_name(client.prefs.gender)

			observer.real_name = capitalize(key)
			observer.name = observer.real_name
			observer.key = key
			observer.overlays += icon('icons/mob/uniform.dmi', "civuni[rand(1,3)]")
			observer.original_icon = observer.icon
			observer.original_overlays = list(icon('icons/mob/uniform.dmi', "civuni[rand(1,3)]"))
			qdel(src)

			return TRUE

		if (client && client.quickBan_isbanned("Playing"))
			WWalert(src,"You're banned from playing.","Error")
			return TRUE

		if (!ticker.players_can_join || persistence_join_held())
			WWalert(src,"You can't join the game yet.","Error")
			return TRUE

		if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
			WWalert(src,"The round is either not ready, or has already finished.","Error")
			return TRUE

		if (get_trait_selection_error(client.prefs.traits))
			WWalert(src,"Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]","Error")
			return FALSE

		if (client && client.next_normal_respawn > world.realtime && !config.no_respawn_delays)
			var/wait = ceil((client.next_normal_respawn-world.realtime)/10)
			if (check_rights(R_ADMIN, FALSE, src))
				if ((WWinput(src, "If you were a normal player, you would have to wait [wait] more seconds to respawn. Do you want to bypass this?", "Admin Respawn", "No", list("Yes", "No"))) == "Yes")
					var/msg = "[key_name(src)] bypassed a [wait] second wait to respawn."
					log_admin(msg)
					message_admins(msg, client.ckey)
					LateChoices()
					return TRUE
			WWalert(src, "Because you died in combat, you must wait [wait] more seconds to respawn.", "Error")
			return FALSE
		LateChoices()
		return TRUE

	if (href_list["tribes"] || href_list["civilizations"] || href_list["nomads"] || href_list["join_campaign"] || href_list["late_join"] || href_list["SelectedJob"])
		return handle_lobby_join(href_list)

	if (!ready && href_list["preference"])
		if (client)
			client.prefs.process_link(src, href_list)
	else if (!href_list["late_join"])
		new_player_panel()

// Both the lobby button and the typed Join verb use this admission path.
/// Returns the join mode of the current map (for example tribes, campaign or civilizations), or null before the round is running.
/mob/new_player/proc/lobby_join_mode()
	if (!ticker || !map || ticker.current_state <= GAME_STATE_PREGAME)
		return null
	if (map.tribes)
		return "tribes"
	if (map.campaign)
		return "join_campaign"
	if (map.civilizations && !map.nomads)
		return "civilizations"
	if (map.nomads || map.ID == MAP_ANTARCTICA || map.ID == MAP_LIGHTS_OUT || map.ID == MAP_WIZARD_BOY)
		return "nomads"
	return "late_join"

/client
	// Clients are never serialized by the custom saver. This is own-session only.
	var/lobby_native_join_attempts = 0
	var/lobby_native_join_tick
	var/lobby_native_join_reason = "not_entered"

/// Verb that lets a lobby player join the round using native role selection prompts.
/client/verb/Join()
	set name = "Join"
	set category = "Lobby"
	set invisibility = 0
	set desc = "Join the round using native role selection prompts."
	lobby_native_join_attempts = min(lobby_native_join_attempts + 1, 65535)
	lobby_native_join_tick = world.time
	lobby_native_join_reason = "not_current_lobby"
	if (!usr || usr.client != src || mob != usr || !istype(mob, /mob/new_player))
		return
	var/mob/new_player/N = mob
	lobby_native_join_reason = "forwarded"
	N.native_join_round()

/// Starts joining the round through native prompts. Returns FALSE when it cannot start.
/mob/new_player/proc/native_join_round()
	// The client verb forwards only its own current lobby mob. Keep usr intact.
	if (src != usr || !client || client.mob != src)
		return FALSE
	lobby_join_attempts = min(lobby_join_attempts + 1, 65535)
	lobby_join_result = null
	lobby_join_trace("native_entry", "none")
	var/join_mode = region_gateway_room_here() ? "late_join" : lobby_join_mode()
	if (!join_mode)
		lobby_join_trace("native_denied", "round_not_started")
		to_chat(src, "The game has not started yet.")
		return
	var/list/join_request = list()
	join_request[join_mode] = 1
	handle_lobby_join(join_request, TRUE)

// Fixed call-site codes only. Bounds also protect future diagnostic callers.
/// Records the current phase and reason of a lobby join attempt for diagnostics.
/mob/new_player/proc/lobby_join_trace(phase, reason)
	lobby_join_phase = copytext(phase, 1, 65)
	lobby_join_reason = copytext(reason, 1, 65)
	lobby_join_tick = world.time

/// Returns TRUE when this lobby join still belongs to this player, client, map and game.
/mob/new_player/proc/lobby_join_current()
	return src == usr && client && client == lobby_join_client && client.mob == src && !spawning && map == lobby_join_map && game_id == lobby_join_game_id

/// Starts a lobby join using the request in href_list. Returns FALSE when another join is active or it is refused.
/mob/new_player/proc/handle_lobby_join(list/href_list, native_choices = FALSE)
	if (lobby_join_active || src != usr || !client || client.mob != src || spawning)
		lobby_join_trace("handler_denied", "owner_or_busy")
		return FALSE
	// Reopen the Gateway room without touching character custody or the role picker.
	if (region_gateway_room_here())
		return region_gateway_room_show(src)
	if(tutorial_region_refuse_join(src))
		return FALSE
	if(!map_storage.allow_new_character(src))
		// Reclaim may have transferred/deleted this lobby. Record only a lobby
		// that is still owned by the same client, with no private details.
		if(!QDELETED(src) && client && client.mob == src) lobby_join_trace("handler_denied", "character_or_recovery_hold")
		return FALSE
	lobby_join_trace("handler_entered", "none")
	lobby_join_result = null
	lobby_join_active = TRUE
	lobby_join_client = client
	lobby_join_map = map
	lobby_join_game_id = game_id
	lobby_join_native = native_choices
	var/result = FALSE
	try
		result = process_lobby_join(href_list)
	catch (var/exception/error)
		lobby_join_trace("handler_exception", "details_withheld")
		clear_lobby_join()
		throw error
	lobby_join_result = result ? TRUE : FALSE
	clear_lobby_join()
	return result

/// Clears all state of the current lobby join.
/mob/new_player/proc/clear_lobby_join()
	lobby_join_active = FALSE
	lobby_join_client = null
	lobby_join_map = null
	lobby_join_game_id = null
	lobby_join_validation = FALSE
	lobby_join_jobs = null
	lobby_join_native = FALSE
	lobby_join_selected = null

/mob/new_player/persistence_runtime_var(key)
	return (key in list("lobby_join_active", "lobby_join_client", "lobby_join_native", "lobby_join_selected", "lobby_join_map", "lobby_join_game_id", "lobby_join_validation", "lobby_join_jobs", "lobby_join_attempts", "lobby_join_phase", "lobby_join_reason", "lobby_join_tick", "lobby_join_result")) || ..()

// Native waits may return after disconnect, transfer or a restart hold.
/// Returns TRUE when the current lobby join is still valid and the round is accepting new players.
/mob/new_player/proc/lobby_join_admission_current()
	return lobby_join_current() && ticker && ticker.current_state == GAME_STATE_PLAYING && ticker.players_can_join && map && !persistence_restart.startup_hold && !persistence_restart.busy && !persistence_import_held() && GLOB.enter_allowed && !client.quickBan_isbanned("Playing") && !get_trait_selection_error(client.prefs.traits)

/// Asks the player to pick from choices during a lobby join. Returns null when the join is no longer valid.
/mob/new_player/proc/lobby_join_input(message, title, default_value, list/choices)
	if (!lobby_join_admission_current())
		return null
	var/whitelist_policy = disable_campaign_whitelist
	var/result = WWinput(src, message, title, default_value, choices)
	if (!lobby_join_admission_current())
		return null
	if (title == "Admin Respawn" && !check_rights(R_ADMIN, FALSE, src))
		return null
	if (title == "Faction Choice" && (disable_campaign_whitelist != whitelist_policy || disable_campaign_whitelist == FALSE))
		return null
	return result

/// Asks the player to confirm joining as selected_job. Returns Yes only when confirmed and still allowed.
/mob/new_player/proc/lobby_join_confirmation(message, selected_job)
	if (!lobby_join_admission_current())
		return "No"
	var/result = player_input(src, message, null, null, "anything", list("Yes", "No"), FALSE)
	if (!lobby_join_admission_current() || result != "Yes" || !lobby_join_job_available(selected_job))
		return "No"
	return "Yes"


/// Returns the campaign faction this player is assigned to, based on the campaign faction lists.
/mob/new_player/proc/lobby_join_campaign_faction()
	var/factjob
	for (var/i in faction_list_blue)
		var/temp_ckey = lowertext(i)
		temp_ckey = replacetext(temp_ckey," ", "")
		temp_ckey = replacetext(temp_ckey,"_", "")
		if (temp_ckey == client.ckey)
			factjob = "blue"

	for (var/i in faction_list_red)
		var/temp_ckey = lowertext(i)
		temp_ckey = replacetext(temp_ckey," ", "")
		temp_ckey = replacetext(temp_ckey,"_", "")
		if (temp_ckey == client.ckey)
			factjob = "red"

	if (!factjob)
		for (var/i in faction_list_organizer)
			var/temp_ckey = lowertext(i)
			temp_ckey = replacetext(temp_ckey," ", "")
			temp_ckey = replacetext(temp_ckey,"_", "")
			if (temp_ckey == client.ckey)
				factjob = "organizer"
	return factjob


/// Returns TRUE when selected_job can still be joined, checking bans and the current join mode.
/mob/new_player/proc/lobby_join_job_available(selected_job)
	if (!lobby_join_admission_current())
		return FALSE
	if (jobBanned(selected_job))
		return FALSE
	var/datum/job/selected = job_master.GetJob(selected_job)
	if (selected && factionBanned(selected.base_type_flag(1)))
		return FALSE
	var/join_mode = lobby_join_mode()
	lobby_join_validation = TRUE
	lobby_join_jobs = list()
	try
		if (join_mode == "join_campaign")
			var/factjob = lobby_join_campaign_faction()
			if (!factjob && disable_campaign_whitelist != FALSE)
				factjob = global.player_faction_list[client.ckey]
			if (factjob)
				if (map.ID == MAP_CAMPAIGN)
					LateChoicesCampaign(factjob)
				else
					LateChoicesCampaignNew(factjob)
		else if (map.ID == MAP_ROTSTADT)
			LateChoicesRotstadt()
		else
			LateChoices()
	catch (var/exception/error)
		lobby_join_validation = FALSE
		lobby_join_jobs = null
		throw error
	lobby_join_validation = FALSE
	var/available = (selected_job in lobby_join_jobs)
	lobby_join_jobs = null
	return available

/// Processes the lobby join choice in href_list and spawns the player. Returns FALSE when the join is stale or refused.
/mob/new_player/proc/process_lobby_join(list/href_list)
	lobby_join_trace("process_entered", "none")
	if (!lobby_join_active || !lobby_join_current())
		lobby_join_trace("process_denied", "stale_owner")
		return FALSE
	if (href_list["tribes"])

		if (client && client.quickBan_isbanned("Playing"))
			WWalert(src,"You're banned from playing.","Error")
			return TRUE

		if (!ticker.players_can_join || persistence_join_held())
			WWalert(src,"You can't join the game yet.","Error")
			return TRUE

		if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
			WWalert(src,"The round is either not ready, or has already finished.","Error")
			return

		if (get_trait_selection_error(client.prefs.traits))
			WWalert(src,"Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]","Error")
			return FALSE

		if (client.next_normal_respawn > world.realtime && !config.no_respawn_delays)
			var/wait = ceil((client.next_normal_respawn-world.realtime)/600)
			if (check_rights(R_ADMIN, FALSE, src))
				if ((lobby_join_input("If you were a normal player, you would have to wait [wait] more minutes to respawn. Do you want to bypass this? You can still join as a reinforcement.", "Admin Respawn", "No", list("Yes", "No"))) == "Yes")
					var/msg = "[key_name(src)] bypassed a [wait] minute wait to respawn."
					log_admin(msg)
					message_admins(msg, client.ckey)
					if (map && map.ID != MAP_TRIBES && map.ID != MAP_THREE_TRIBES)
						LateChoices()
					else
						close_spawn_windows()
						AttemptLateSpawn(pick(map.availablefactions))
					return TRUE
			WWalert(src, "Because you died in combat, you must wait [wait] more minutes to respawn.", "Error")
			return FALSE

		if (map && map.tribes)
			close_spawn_windows()
			AttemptLateSpawn(pick(map.availablefactions))
		else
			return
		LateChoices()
		return TRUE

	if (href_list["civilizations"])

		if (client && client.quickBan_isbanned("Playing"))
			WWalert(src,"You're banned from playing.","Error")
			return TRUE

		if (!ticker.players_can_join || persistence_join_held())
			WWalert(src,"You can't join the game yet.","Error")
			return TRUE

		if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
			WWalert(src,"The round is either not ready, or has already finished.","Error")
			return

		if (get_trait_selection_error(client.prefs.traits))
			WWalert(src,"Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]","Error")
			return FALSE

		if (client.next_normal_respawn > world.realtime && !config.no_respawn_delays)
			var/wait = ceil((client.next_normal_respawn-world.realtime)/600)
			if (check_rights(R_ADMIN, FALSE, src))
				if ((lobby_join_input("If you were a normal player, you would have to wait [wait] more minutes to respawn. Do you want to bypass this? You can still join as a reinforcement.", "Admin Respawn", "No", list("Yes", "No"))) == "Yes" && map.ID != MAP_PIONEERS_WASTELAND_2)
					var/msg = "[key_name(src)] bypassed a [wait] minute wait to respawn."
					log_admin(msg)
					message_admins(msg, client.ckey)
					close_spawn_windows()
					AttemptLateSpawn(pick(map.availablefactions))
					return TRUE
				else if ((lobby_join_input("If you were a normal player, you would have to wait [wait] more minutes to respawn. Do you want to bypass this? You can still join as a reinforcement.", "Admin Respawn", "No", list("Yes", "No"))) == "Yes")
					var/msg = "[key_name(src)] bypassed a [wait] minute wait to respawn."
					log_admin(msg)
					message_admins(msg, client.ckey)
					LateChoices()
					return TRUE
			WWalert(src, "Because you died, you must wait [wait] more minutes to respawn.", "Error")
			return FALSE

		if (map && map.civilizations && map.ID != MAP_PIONEERS_WASTELAND_2)
			close_spawn_windows()
			AttemptLateSpawn(pick(map.availablefactions))
		else if (map && map.ID == MAP_PIONEERS_WASTELAND_2)
			LateChoices()
		else
			return
		return TRUE


	if (href_list["nomads"])
		lobby_join_trace("nomads_entered", "none")

		if (client && client.quickBan_isbanned("Playing"))
			lobby_join_trace("nomads_denied", "playing_unavailable")
			WWalert(src,"You're banned from playing.","Error")
			return TRUE

		if (!ticker.players_can_join || persistence_join_held())
			lobby_join_trace("nomads_denied", "join_hold")
			WWalert(src,"You can't join the game yet.","Error")
			return TRUE

		if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
			lobby_join_trace("nomads_denied", "round_not_playing")
			WWalert(src,"The round is either not ready, or has already finished.","Error")
			return

		if (get_trait_selection_error(client.prefs.traits))
			lobby_join_trace("nomads_denied", "traits_unbalanced")
			WWalert(src,"Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]","Error")
			return FALSE

		if (client.next_normal_respawn > world.realtime && !config.no_respawn_delays)
			lobby_join_trace("nomads_wait", "respawn_delay")
			var/wait = ceil((client.next_normal_respawn-world.realtime)/600)
			if (check_rights(R_ADMIN, FALSE, src))
				if ((lobby_join_input("If you were a normal player, you would have to wait [wait] more minutes to respawn. Do you want to bypass this? You can still join as a reinforcement.", "Admin Respawn", "No", list("Yes", "No"))) == "Yes")
					var/msg = "[key_name(src)] bypassed a [wait] minute wait to respawn."
					log_admin(msg)
					message_admins(msg, client.ckey)
					close_spawn_windows()
					AttemptLateSpawn("Nomad")
					return TRUE
				else
					return FALSE
			WWalert(src, "Because you died, you must wait [wait] more minutes to respawn.", "Error")
			return FALSE

		if (map && map.civilizations)
			close_spawn_windows()
			AttemptLateSpawn("Nomad")
			return TRUE
		else if (map && map.ID == MAP_ANTARCTICA)
			close_spawn_windows()
			AttemptLateSpawn("Antarctic Survivor")
		else if (map && map.ID == MAP_LIGHTS_OUT)
			close_spawn_windows()
			AttemptLateSpawn("Survivor")
		else if (map && map.ID == MAP_WIZARD_BOY)
			if (istype(map, /obj/map_metadata/wizard_boy))
				var/obj/map_metadata/wizard_boy/WB = map
				var/house_result = WB.check_house(client.ckey)
				if (house_result != "Unknown")
					var/_color = "#FFFFFF"
					switch(house_result)
						if("Rubywyrm")
							_color = "#CF0000"
						if("Mintysnek")
							_color = "#00CF00"
						if("Slatepie")
							_color = "#0000CF"
						if("Mustardweasel")
							_color = "#FFD700"
					to_chat(src, "<font size=6 class='wizard'>You are a member of <span style='color:[_color]'>[house_result]</span>.</font>")
					var/skill_result = WB.check_level(client.ckey)
					var/skill_string = WB.level_to_formatted_text(skill_result)
					to_chat(src, "<font size=6 class='wizard'>You are a [skill_string].</font>")
					close_spawn_windows()
					if (AttemptLateSpawn("Wizard Boy"))
						return TRUE
				else
					if (WB.house_test(client))
						close_spawn_windows()
						if (AttemptLateSpawn("Wizard Boy"))
							return TRUE
		else
			return

	if (href_list["join_campaign"])

		if (get_trait_selection_error(client.prefs.traits))
			WWalert(src,"Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]","Error")
			return FALSE

		if (client && client.quickBan_isbanned("Playing"))
			WWalert(src,"You're banned from playing.","Error")
			return TRUE

		if (!ticker.players_can_join || persistence_join_held())
			WWalert(src,"You can't join the game yet.","Error")
			return TRUE

		if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
			WWalert(src,"The round is either not ready, or has already finished.","Error")
			return TRUE

		if (client.next_normal_respawn > world.realtime)
			var/wait = ceil((client.next_normal_respawn-world.realtime)/600)
			WWalert(src, "Because you died in combat, you must wait [wait] more minutes to respawn.", "Error")
			return FALSE

		var/factjob = lobby_join_campaign_faction()
		if (factjob)
			if (map.ID == MAP_CAMPAIGN)
				LateChoicesCampaign(factjob)
			if (istype(map, /obj/map_metadata/campaign_new))
				LateChoicesCampaignNew(factjob)
		else if (disable_campaign_whitelist != FALSE)
			factjob = global.player_faction_list[client.ckey]
			if (!factjob)
				factjob = lobby_join_input("This round is part of a campaign, but the whitelist has been disabled. Which faction do you want to join?", "Faction Choice", "blue", list("blue", "red"))
				if (factjob)
					global.player_faction_list[client.ckey] = factjob
			if (factjob)
				if (map.ID == MAP_CAMPAIGN)
					LateChoicesCampaign(factjob)
				if (istype(map, /obj/map_metadata/campaign_new))
					LateChoicesCampaignNew(factjob)
		else
			if (config.discordurl)
				WWalert(src, "This round is part of an event. You need to be part of one of the two factions to participate. Visit the discord for more information: [config.discordurl]")
			else
				WWalert(src, "This round is part of an event. You need to be part of one of the two factions to participate. Visit the discord for more information.")
			return
		return TRUE

	if (href_list["late_join"])

		if (get_trait_selection_error(client.prefs.traits))
			WWalert(src,"Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]","Error")
			return FALSE

		if (client && client.quickBan_isbanned("Playing"))
			WWalert(src,"You're banned from playing.","Error")
			return TRUE

		if (config.useapprovedlist)
			if (!approved_list_ready)
				WWalert(usr,"The approved player list is unavailable. Please contact an administrator.", "Error")
				return
			if (!verified_access_member("approved", client.ckey))
				if (config.discordurl)
					WWalert(usr,"The game is currently only accepting approved players. Visit the Discord to get approved: [config.discordurl]", "Error")
				else
					WWalert(usr,"The game is currently only accepting approved players. Visit the Discord to get approved.", "Error")
				return

		if (!ticker.players_can_join || persistence_join_held())
			WWalert(src,"You can't join the game yet.","Error")
			return TRUE

		if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
			WWalert(src,"The round is either not ready, or has already finished.","Error")
			return

		if (client.next_normal_respawn > world.realtime && !config.no_respawn_delays)
			var/wait = ceil((client.next_normal_respawn-world.realtime)/600)
			if (check_rights(R_ADMIN, FALSE, src))
				if ((lobby_join_input("If you were a normal player, you would have to wait [wait] more minutes to respawn. Do you want to bypass this? You can still join as a reinforcement.", "Admin Respawn", "No", list("Yes", "No"))) == "Yes")
					var/msg = "[key_name(src)] bypassed a [wait] minute wait to respawn."
					log_admin(msg)
					message_admins(msg, client.ckey)
					if (map.ID == MAP_ROTSTADT)
						LateChoicesRotstadt()
					else
						LateChoices()
					return TRUE
			WWalert(src, "Because you died in combat, you must wait [wait] more minutes to respawn.", "Error")
			return FALSE
		if (map.ID == MAP_ROTSTADT)
			LateChoicesRotstadt()
		else
			LateChoices()
		return TRUE

	if (href_list["SelectedJob"])
		if (!lobby_join_job_available(href_list["SelectedJob"]))
			return FALSE
		if(href_list["SelectedJob"] == "Company Member")
			AttemptLateSpawn(href_list["SelectedJob"])
			return
		var/datum/job/actual_job = null

		for (var/datum/job/j in job_master.occupations)
			if (j.title == href_list["SelectedJob"])
				actual_job = j
				break

		if (!actual_job)
			return

		var/job_flag = actual_job.base_type_flag()

		if (!GLOB.enter_allowed)
			WWalert(usr,"There is an administrative lock on entering the game!", "Error")
			return

		if (map && map.has_occupied_base(job_flag) && !map.can_spawn_on_base_capture)
			WWalert(usr,"The enemy is currently occupying your base! You can't be deployed right now.", "Error")
			return

		if (map.ID == MAP_CAMPAIGN)
			if (!findtext(href_list["SelectedJob"], "Private") && !findtext(href_list["SelectedJob"], "Machinegunner") && !findtext(href_list["SelectedJob"], "Des. Marksman"))
				if ((lobby_join_confirmation("This is a specialist role. You should have decided with your faction on which roles you should pick. If you haven't done so, its probably better if you join as a Private instead. Are you sure you want to join in as a [href_list["SelectedJob"]]?", href_list["SelectedJob"])) != "Yes")
					return
			if(findtext(href_list["SelectedJob"],"BAF"))
				var/obj/map_metadata/campaign/MC = map
				if(findtext(href_list["SelectedJob"],"Squad 1"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MC.squad_jobs_blue["Squad 1"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MC.squad_jobs_blue["Squad 1"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MC.squad_jobs_blue["Squad 1"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"Squad 2"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MC.squad_jobs_blue["Squad 2"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MC.squad_jobs_blue["Squad 2"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MC.squad_jobs_blue["Squad 2"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"Squad 3"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MC.squad_jobs_blue["Squad 3"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MC.squad_jobs_blue["Squad 3"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MC.squad_jobs_blue["Squad 3"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"BAF Doctor"))
					MC.squad_jobs_blue["none"]["Doctor"]--

				else if(findtext(href_list["SelectedJob"],"BAF Officer"))
					MC.squad_jobs_blue["none"]["Officer"]--
				else if(findtext(href_list["SelectedJob"],"BAF Commander"))
					MC.squad_jobs_blue["none"]["Commander"]--

				else if(findtext(href_list["SelectedJob"],"BAF Recon"))
					MC.squad_jobs_blue["Recon"]["Sniper"]--
				else if(findtext(href_list["SelectedJob"],"BAF Anti-Tank"))
					MC.squad_jobs_blue["AT"]["Anti-Tank"]--
				else if(findtext(href_list["SelectedJob"],"BAF Armored Crew"))
					MC.squad_jobs_blue["Armored"]["Crew"]--
				else if(findtext(href_list["SelectedJob"],"BAF Engineer"))
					MC.squad_jobs_blue["Engineer"]["Engineer"]--
				AttemptLateSpawn(href_list["SelectedJob"])
				return

			else if (findtext(href_list["SelectedJob"],"RDF"))
				var/obj/map_metadata/campaign/MC = map
				if(findtext(href_list["SelectedJob"],"Squad 1"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MC.squad_jobs_red["Squad 1"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MC.squad_jobs_red["Squad 1"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MC.squad_jobs_red["Squad 1"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"Squad 2"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MC.squad_jobs_red["Squad 2"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MC.squad_jobs_red["Squad 2"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MC.squad_jobs_red["Squad 2"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"Squad 3"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MC.squad_jobs_red["Squad 3"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MC.squad_jobs_red["Squad 3"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MC.squad_jobs_red["Squad 3"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"RDF Doctor"))
					MC.squad_jobs_red["none"]["Doctor"]--

				else if(findtext(href_list["SelectedJob"],"RDF Officer"))
					MC.squad_jobs_red["none"]["Officer"]--
				else if(findtext(href_list["SelectedJob"],"RDF Commander"))
					MC.squad_jobs_red["none"]["Commander"]--

				else if(findtext(href_list["SelectedJob"],"RDF Recon"))
					MC.squad_jobs_red["Recon"]["Sniper"]--
				else if(findtext(href_list["SelectedJob"],"RDF Anti-Tank"))
					MC.squad_jobs_red["AT"]["Anti-Tank"]--
				else if(findtext(href_list["SelectedJob"],"RDF Armored Crew"))
					MC.squad_jobs_red["Armored"]["Crew"]--
				else if(findtext(href_list["SelectedJob"],"RDF Engineer"))
					MC.squad_jobs_red["Engineer"]["Engineer"]--
				AttemptLateSpawn(href_list["SelectedJob"])
				return

		if(map.ID == MAP_ROTSTADT)
			if(findtext(href_list["SelectedJob"],"BAF"))
				var/obj/map_metadata/rotstadt/MR = map
				if(findtext(href_list["SelectedJob"],"Squad 1"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MR.squad_jobs_blue["Squad 1"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MR.squad_jobs_blue["Squad 1"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MR.squad_jobs_blue["Squad 1"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"Squad 2"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MR.squad_jobs_blue["Squad 2"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MR.squad_jobs_blue["Squad 2"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MR.squad_jobs_blue["Squad 2"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"Squad 3"))
					if (findtext(href_list["SelectedJob"],"Sniper"))
						MR.squad_jobs_blue["Squad 3"]["Sniper"]--
					if (findtext(href_list["SelectedJob"],"Machinegunner"))
						MR.squad_jobs_blue["Squad 3"]["Machinegunner"]--
					if (findtext(href_list["SelectedJob"],"Des. Marksman"))
						MR.squad_jobs_blue["Squad 3"]["Des. Marksman"]--

				else if(findtext(href_list["SelectedJob"],"BAF Doctor"))
					MR.squad_jobs_blue["none"]["Doctor"]--

				else if(findtext(href_list["SelectedJob"],"BAF Officer"))
					MR.squad_jobs_blue["none"]["Officer"]--
				else if(findtext(href_list["SelectedJob"],"BAF Commander"))
					MR.squad_jobs_blue["none"]["Commander"]--
				else if(findtext(href_list["SelectedJob"],"BAF Recon"))
					MR.squad_jobs_blue["Recon"]["Sniper"]--
				else if(findtext(href_list["SelectedJob"],"BAF Anti-Tank"))
					MR.squad_jobs_blue["AT"]["Anti-Tank"]--
				else if(findtext(href_list["SelectedJob"],"BAF Armored Crew"))
					MR.squad_jobs_blue["Armored"]["Crew"]--
				else if(findtext(href_list["SelectedJob"],"BAF Engineer"))
					MR.squad_jobs_blue["Engineer"]["Engineer"]--
				AttemptLateSpawn(href_list["SelectedJob"])
				return

			else if (findtext(href_list["SelectedJob"],"RDF"))
				AttemptLateSpawn(href_list["SelectedJob"])
				return

			if (istype(map, /obj/map_metadata/campaign_new))
				if (!findtext(href_list["SelectedJob"], "Private") && !findtext(href_list["SelectedJob"], "Machinegunner") && !findtext(href_list["SelectedJob"], "Des. Marksman"))
					if ((lobby_join_confirmation("This is a specialist role. You should have decided with your faction on which roles you should pick. If you haven't done so, its probably better if you join as a Private instead. Are you sure you want to join in as a [href_list["SelectedJob"]]?", href_list["SelectedJob"])) != "Yes")
						return
				if(findtext(href_list["SelectedJob"],"CAFR"))
					var/obj/map_metadata/campaign_new/MC = map
					if(findtext(href_list["SelectedJob"],"Squad 1"))
						if (findtext(href_list["SelectedJob"],"Sniper"))
							MC.squad_jobs_blue["Squad 1"]["Sniper"]--
						if (findtext(href_list["SelectedJob"],"Machinegunner"))
							MC.squad_jobs_blue["Squad 1"]["Machinegunner"]--
						if (findtext(href_list["SelectedJob"],"Des. Marksman"))
							MC.squad_jobs_blue["Squad 1"]["Des. Marksman"]--

					else if(findtext(href_list["SelectedJob"],"Squad 2"))
						if (findtext(href_list["SelectedJob"],"Sniper"))
							MC.squad_jobs_blue["Squad 2"]["Sniper"]--
						if (findtext(href_list["SelectedJob"],"Machinegunner"))
							MC.squad_jobs_blue["Squad 2"]["Machinegunner"]--
						if (findtext(href_list["SelectedJob"],"Des. Marksman"))
							MC.squad_jobs_blue["Squad 2"]["Des. Marksman"]--

					else if(findtext(href_list["SelectedJob"],"Squad 3"))
						if (findtext(href_list["SelectedJob"],"Sniper"))
							MC.squad_jobs_blue["Squad 3"]["Sniper"]--
						if (findtext(href_list["SelectedJob"],"Machinegunner"))
							MC.squad_jobs_blue["Squad 3"]["Machinegunner"]--
						if (findtext(href_list["SelectedJob"],"Des. Marksman"))
							MC.squad_jobs_blue["Squad 3"]["Des. Marksman"]--

					else if(findtext(href_list["SelectedJob"],"CAFR Doctor"))
						MC.squad_jobs_blue["none"]["Doctor"]--

					else if(findtext(href_list["SelectedJob"],"CAFR Officer"))
						MC.squad_jobs_blue["none"]["Officer"]--
					else if(findtext(href_list["SelectedJob"],"CAFR Commander"))
						MC.squad_jobs_blue["none"]["Commander"]--

					else if(findtext(href_list["SelectedJob"],"CAFR Recon"))
						MC.squad_jobs_blue["Recon"]["Sniper"]--
					else if(findtext(href_list["SelectedJob"],"CAFR Anti-Tank"))
						MC.squad_jobs_blue["AT"]["Anti-Tank"]--
					else if(findtext(href_list["SelectedJob"],"CAFR Armored Crew"))
						MC.squad_jobs_blue["Armored"]["Crew"]--
					else if(findtext(href_list["SelectedJob"],"CAFR Engineer"))
						MC.squad_jobs_blue["Engineer"]["Engineer"]--
					AttemptLateSpawn(href_list["SelectedJob"])
					return

				else if (findtext(href_list["SelectedJob"],"TSFSR"))
					var/obj/map_metadata/campaign_new/MC = map
					if(findtext(href_list["SelectedJob"],"Squad 1"))
						if (findtext(href_list["SelectedJob"],"Sniper"))
							MC.squad_jobs_red["Squad 1"]["Sniper"]--
						if (findtext(href_list["SelectedJob"],"Machinegunner"))
							MC.squad_jobs_red["Squad 1"]["Machinegunner"]--
						if (findtext(href_list["SelectedJob"],"Des. Marksman"))
							MC.squad_jobs_red["Squad 1"]["Des. Marksman"]--

					else if(findtext(href_list["SelectedJob"],"Squad 2"))
						if (findtext(href_list["SelectedJob"],"Sniper"))
							MC.squad_jobs_red["Squad 2"]["Sniper"]--
						if (findtext(href_list["SelectedJob"],"Machinegunner"))
							MC.squad_jobs_red["Squad 2"]["Machinegunner"]--
						if (findtext(href_list["SelectedJob"],"Des. Marksman"))
							MC.squad_jobs_red["Squad 2"]["Des. Marksman"]--

					else if(findtext(href_list["SelectedJob"],"Squad 3"))
						if (findtext(href_list["SelectedJob"],"Sniper"))
							MC.squad_jobs_red["Squad 3"]["Sniper"]--
						if (findtext(href_list["SelectedJob"],"Machinegunner"))
							MC.squad_jobs_red["Squad 3"]["Machinegunner"]--
						if (findtext(href_list["SelectedJob"],"Des. Marksman"))
							MC.squad_jobs_red["Squad 3"]["Des. Marksman"]--

					else if(findtext(href_list["SelectedJob"],"TSFSR Doctor"))
						MC.squad_jobs_red["none"]["Doctor"]--

					else if(findtext(href_list["SelectedJob"],"TSFSR Officer"))
						MC.squad_jobs_red["none"]["Officer"]--
					else if(findtext(href_list["SelectedJob"],"TSFSR Commander"))
						MC.squad_jobs_red["none"]["Commander"]--

					else if(findtext(href_list["SelectedJob"],"TSFSR Recon"))
						MC.squad_jobs_red["Recon"]["Sniper"]--
					else if(findtext(href_list["SelectedJob"],"TSFSR Anti-Tank"))
						MC.squad_jobs_red["AT"]["Anti-Tank"]--
					else if(findtext(href_list["SelectedJob"],"TSFSR Armored Crew"))
						MC.squad_jobs_red["Armored"]["Crew"]--
					else if(findtext(href_list["SelectedJob"],"TSFSR Engineer"))
						MC.squad_jobs_red["Engineer"]["Engineer"]--
					AttemptLateSpawn(href_list["SelectedJob"])
					return
			else if (findtext(href_list["SelectedJob"],"TSFSR"))
				AttemptLateSpawn(href_list["SelectedJob"])
				return
//Kandahar DRA spawnpoints
		if (map && map.ID == MAP_KANDAHAR)
			var/obj/map_metadata/kandahar/MP = map
			var/randspawn = rand(1,4)
			switch (randspawn)
				if (1)
					if (MP.a1_control != "Mujahideen")
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap1"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA1"
					else
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA"
				if (2)
					if (MP.a2_control != "Mujahideen")
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap2"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA2"
					else
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA"
				if (3)
					if (MP.a3_control != "Mujahideen")
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap3"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA3"
					else
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA"
				if (4)
					if (MP.a4_control != "Mujahideen")
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap4"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA4"
					else
						if (actual_job && actual_job.title == "DRA Sergeant")
							actual_job.spawn_location = "JoinLateDRACap"
						if (actual_job && actual_job.title == "DRA Soldier")
							actual_job.spawn_location = "JoinLateDRA"
		if (map)
// ONG THAHN - Changes US spawns before gracewall
			if (map.ID == MAP_ONG_THAHN)
				if (actual_job && findtext(href_list["SelectedJob"],"USA"))
					if (actual_job.uses_squads)
						if (processes.ticker.playtime_elapsed <= 3600 && !map.admin_ended_all_grace_periods)
							actual_job.spawn_location = "JoinLateOutpost1"
						else if (processes.ticker.playtime_elapsed >= 3600 || map.admin_ended_all_grace_periods)
							actual_job.spawn_location = "JoinLateRN"

// BANK ROBBERY - Changes Robber spawns after gracewall
			if (map.ID == MAP_BANK_ROBBERY)
				if (processes.ticker.playtime_elapsed >= 3000 || map.admin_ended_all_grace_periods)
					if (actual_job && actual_job.title == "Bank Robber")
						actual_job.spawn_location = "JoinLateRU2"

// Prevents bosses and VIP from spawning if there are enemies in the building
			if (map.ID == MAP_CAPITOL_HILL)
				var/obj/map_metadata/capitol_hill/CP = map
				if(!istype(map, /obj/map_metadata/capitol_hill/pla_offensive))
					if (CP.gamemode == "Protect the VIP" && isemptylist(CP.HVT_list) && (actual_job && actual_job.title != "US HVT"))
						WWalert(usr,"Someone needs to spawn as the HVT first!", "Error")
						return
			if (map.ID == MAP_YELTSIN)
				var/obj/map_metadata/yeltsin/CP = map
				if (CP.gamemode == "Protect the VIP" && isemptylist(CP.HVT_list) && (actual_job && actual_job.title != "Soviet Supreme Chairman"))
					WWalert(usr,"Someone needs to spawn as the HVT first!", "Error")
					return
			if (map.ID == MAP_WACO)
				var/obj/map_metadata/waco/CP = map
				if (CP.gamemode == "Protect the VIP" && isemptylist(CP.HVT_list) && (actual_job && actual_job.title != "Messiah"))
					WWalert(usr,"Someone needs to spawn as David Koresh first!", "Error")
					return
			if (map.ID == MAP_DRUG_BUST)
				var/obj/map_metadata/drug_bust/CP = map
				if (isemptylist(CP.HVT_list) && (actual_job && actual_job.title != "Vyacheslav Grigoriev"))
					WWalert(usr,"Someone needs to spawn as \"Tatarin\" first!", "Error")
					return
			if (map.ID == MAP_ALLEYWAY)
				if (actual_job && actual_job.title == "Yama Wakagashira")
					for(var/mob/living/human/HM in get_area_turfs(/area/caribbean/houses/nml_two))
						if (HM.original_job.is_ichi)
							WWalert(usr,"The enemy is currently occupying your base! You can't be deployed as an underboss right now.", "Error")
							return
				if (actual_job.title == "Ichi Wakagashira")
					for(var/mob/living/human/HM in get_area_turfs(/area/caribbean/houses/nml_one))
						if (HM.original_job.is_yama)
							WWalert(usr,"The enemy is currently occupying your base! You can't be deployed as an underboss right now.", "Error")
							return

		if (actual_job.whitelisted && config.use_job_whitelist && clients.len > 12)
			if (!verified_access_member("whitelist", client.ckey))
				WWalert(usr,"You need to be whitelisted to play this job. Apply in the Discord.","Error")
				return

		if (actual_job.is_officer)
			if ((lobby_join_confirmation("This is an officer position. You're expected to coordinate your team's actions instead of engaging in direct combat. Are you sure you want to join in as a [actual_job.title]?", href_list["SelectedJob"])) != "Yes")
				return

		if (actual_job.is_squad_leader)
			if ((lobby_join_confirmation("This is a squad leader position. You're expected to coordinate your squad actions and accomplish orders given by your superiors. If you die, your squad members won't be able to spawn on you anymore. Are you sure you want to join in as a [actual_job.title]?", href_list["SelectedJob"])) != "Yes")
				return

		if (actual_job.spawn_delay)

			if (delayed_spawning_as_job)
				delayed_spawning_as_job.total_positions += 1
				delayed_spawning_as_job = null

			job_master.spawn_with_delay(src, actual_job)
		else
			AttemptLateSpawn(href_list["SelectedJob"])

	if (!lobby_join_native && !href_list["late_join"])
		new_player_panel()

/// Returns TRUE when the job rank exists and has an open position.
/mob/new_player/proc/IsJobAvailable(rank, var/list/restricted_choices = list())
	var/datum/job/job = job_master.GetJob(rank)
	if (!job)	return FALSE
	if (!job.is_position_available(restricted_choices)) return FALSE
//	if (!job.player_old_enough(client))	return FALSE
	return TRUE

/// Returns TRUE when this player is banned from the job title.
/mob/new_player/proc/jobBanned(title)
	if (client && client.quickBan_isbanned("Job", title))
		return TRUE
	return FALSE

/// Returns TRUE when this player is banned from faction.
/mob/new_player/proc/factionBanned(faction)
	if (client && client.quickBan_isbanned("Faction", faction))
		return TRUE
	return FALSE

//if the player is "Penal banned", he is reduced to play as a member of a penal battalion
/// Returns TRUE when this player is under a penal ban.
/mob/new_player/proc/penalBanned()
	if (client && client.quickBan_isbanned("Penal"))
		return TRUE
	return FALSE

/// Spawns this player into the running round in job rank, optionally without messages. Returns FALSE when refused.
/mob/new_player/proc/AttemptLateSpawn(rank, var/nomsg = FALSE)
	lobby_join_trace("spawn_entered", "none")
	// In a region group, only the account's home land may start or return it.
	// One home check at a time: a second Join while it waits does nothing.
	if(region_home_checking) return FALSE
	region_home_checking = TRUE
	var/admitted = region_home_admit(src)
	region_home_checking = FALSE
	if(!admitted || spawning) return FALSE
	if(!client || client.mob != src) return FALSE
	// A character that travelled here is waiting: take it instead of a new one.
	if(region_home_enabled() && region_travel_claim(src)) return FALSE
	if(!map_storage.allow_new_character(src)) return FALSE
	// A faction member may start with their faction (faction_start.dm), here
	// or at one of its colonies in another land.
	if(map && map.allows_custom_factions() && !faction_start_prompt()) return FALSE
	if (!client || !client.prefs)
		return FALSE
	if (get_trait_selection_error(client.prefs.traits))
		lobby_join_trace("spawn_denied", "traits_invalid")
		if (!nomsg)
			WWalert(src, "Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]", "Error")
		return FALSE
	// Durable Nomads maps use the job's named registry. Deny before body/mind
	// creation if an authoritative restore deliberately removed that group.
	if(persistence_spawns_authoritative && map && map.uses_durable_metadata() && !map.uses_random_new_player_spawn(job_master.GetJob(rank)))
		var/datum/job/saved_job = job_master.GetJob(rank)
		var/list/saved_destinations = saved_job ? latejoin_turfs[saved_job.spawn_location] : null
		if(!saved_destinations || !saved_destinations.len)
			lobby_join_trace("spawn_denied", "saved_spawn_missing")
			to_chat(src, SPAN_WARNING("No saved spawn destination exists for this job. Ask an administrator to place one."))
			return FALSE
	if (lobby_join_active && !lobby_join_admission_current())
		lobby_join_trace("spawn_denied", "admission_changed")
		return FALSE
	if (src != usr)
		lobby_join_trace("spawn_denied", "actor_changed")
		return FALSE
	if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
		lobby_join_trace("spawn_denied", "round_not_playing")
		if (!nomsg)
			WWalert(usr,"The round is either not ready, or has already finished.","Error")
			if (map.tribes || map.civilizations)
				abandon_mob()
				spawn(10)
					WWalert(usr,"The round is either not ready, or has already finished.", "Error")
		return FALSE
	if (!GLOB.enter_allowed)
		lobby_join_trace("spawn_denied", "entry_locked")
		if (!nomsg)
			WWalert(usr,"There is an administrative lock on entering the game!", "Error")
			if (map.tribes || map.civilizations)
				abandon_mob()
				spawn(10)
					WWalert(usr,"There is an administrative lock on entering the game!", "Error")
		return FALSE
	if (jobBanned(rank))
		lobby_join_trace("spawn_denied", "role_unavailable")
		if (!nomsg)
			WWalert(usr,"You're banned from this role!", "Error")
			if (map.tribes || map.civilizations)
				abandon_mob()
				spawn(10)
					WWalert(usr,"You're banned from this role!", "Error")

		return FALSE

	if (rank == "Company Member")
		var/y_nr = processes.job_data.get_active_positions_name("Goldstein Solutions")
		var/g_nr = processes.job_data.get_active_positions_name("Kogama Kraftsmen")
		var/r_nr = processes.job_data.get_active_positions_name("Rednikov Industries")
		var/b_nr = processes.job_data.get_active_positions_name("Giovanni Blu Stocks")
		var/list/posslist = list("Goldstein Solutions", "Kogama Kraftsmen", "Rednikov Industries", "Giovanni Blu Stocks")
		if (r_nr > y_nr && r_nr > b_nr && r_nr > g_nr)
			posslist -= "Rednikov Industries"
		if (b_nr > y_nr && b_nr > r_nr && b_nr > g_nr)
			posslist -= "Giovanni Blu Stocks"
		if (g_nr > y_nr && g_nr > b_nr && g_nr > r_nr)
			posslist -= "Kogama Kraftsmen"
		if (y_nr > r_nr && y_nr > b_nr && y_nr > g_nr)
			posslist -= "Goldstein Solutions"
		if (isemptylist(posslist))
			rank = pick("Goldstein Solutions", "Kogama Kraftsmen", "Rednikov Industries", "Giovanni Blu Stocks")
		else
			rank = pick(posslist)
		spawning = TRUE
		close_spawn_windows()
		job_master.AssignRole(src, rank, TRUE)
		var/mob/living/character = create_character(job2mobtype(rank))	//creates the human and transfers vars and mind
		if (!character)
			return FALSE

		character = job_master.EquipRank(character, rank, TRUE)					//equips the human
		job_master.relocate(character)

		if (character.buckled && istype(character.buckled, /obj/structure/bed/chair/wheelchair))
			character.buckled.loc = character.loc
			character.buckled.set_dir(character.dir)

		if (character.mind)
			ticker.minds += character.mind
		character.lastarea = get_area(character)
		qdel(src)
		return TRUE
	if (!IsJobAvailable(rank))
		if (!nomsg)
			WWalert(src, "'[rank]' has already been taken by someone else.", "Error")
			if (map.tribes || map.civilizations)
				abandon_mob()
				spawn(10)
					WWalert(src, "'[rank]' has already been taken by someone else.", "Error")
		return FALSE

	var/datum/job/job = job_master.GetJob(rank)

	if (factionBanned(job.base_type_flag(1)))
		if (!nomsg)
			WWalert(usr,"You're banned from this faction!","Error")
			if (map.tribes || map.civilizations)
				abandon_mob()
				spawn(10)
					WWalert(usr,"You're banned from this faction!","Error")
		return FALSE

	if (penalBanned())
		if (!job.blacklisted)
			if (!nomsg)
				WWalert(usr,"You're under a Penal ban, you can only play as that role!","Error")
			if (map.tribes || map.civilizations)
				abandon_mob()
				spawn(10)
					WWalert(usr,"You're under a Penal ban, you can only play as that role!","Error")
			return FALSE

	else
		if (job.blacklisted)
			if (!nomsg)
				WWalert(usr,"This job is reserved as a punishment for those who break server rules.","Error")
			if (map.tribes || map.civilizations)
				abandon_mob()
				spawn(10)
					WWalert(usr,"This job is reserved as a punishment for those who break server rules.","Error")
			return FALSE

	if (job.is_paratrooper)
		if (map && map.faction1_can_cross_blocks())
			WWalert(usr,"This job is not available for joining after the grace period has ended","Error")
			return FALSE

	if (job.is_deathmatch)
		if (map && map.faction1_can_cross_blocks())
			WWalert(usr,"This job is not available for joining after the grace period has ended.","Error")
			return FALSE
		if (client && client.prefs.gender == FEMALE)
			WWalert(usr,"You must be male to play as this faction.","Error")
			return FALSE
	if (job.is_ww1)
		if (client && client.prefs.gender == FEMALE)
			WWalert(usr,"You must be male to play as this faction.","Error")
			return FALSE
	if (client && client.prefs.gender == FEMALE && !job.can_be_female)
		WWalert(usr,"You must be male to play as this role.","Error")
		return FALSE
	if (!job.can_be_minor && client.prefs.age < 18)
		WWalert(usr,"You must be at least 18 to play this role.","Error")
		return FALSE

	if (istype(job, /datum/job/german/hj_reichstag) && client.prefs.age > 17)
		WWalert(usr,"You must be under 18 to play this role.","Error")
		return FALSE

	if (map.ordinal_age == 2 && !map.civilizations && !istype(job, /datum/job/civilian) && map.ID != MAP_BOHEMIA)
		if (client.prefs.gender == FEMALE && !job.can_be_female)
			WWalert(usr,"You must be male to play as this faction.","Error")
			return FALSE
	if (job.is_yakuza)
		var/yy_nr = processes.job_data.get_active_positions_name("Yamaguchi-Gumi Kaiin")
		var/yi_nr = processes.job_data.get_active_positions_name("Ichiwa-Kai Kaiin")
		for (var/datum/job/joby in job_master.occupations)
			if (istype(joby, /datum/job/japanese/yakuza))
				yy_nr = joby.current_positions
			else if(istype(joby, /datum/job/japanese/yakuza_ichi))
				yi_nr = joby.current_positions
		if (istype(job, /datum/job/japanese/yakuza_ichi))
			if (yi_nr > yy_nr)
				WWalert(usr,"Too many people playing as Ichiwa: [yi_nr] Ichiwa, [yy_nr] Yamaguchi","Error")
				return FALSE
		else if(istype(job, /datum/job/japanese/yakuza))
			if (yy_nr > yi_nr)
				WWalert(usr,"Too many people playing as Yamaguchi: [yi_nr] Ichiwa, [yy_nr] Yamaguchi","Error")
				return FALSE
	if (job.is_samurai)
		var/yy_nr = processes.job_data.get_active_positions_name("Tobu-Ashigaru", "Tobu Enkyori Ashigaru")
		var/yi_nr = processes.job_data.get_active_positions_name("Sei-Ashigaru", "Sei Enkyori Ashigaru")
		for (var/datum/job/joby in job_master.occupations)
			if (istype(joby, /datum/job/japanese/ashigaru))
				yy_nr = joby.current_positions
			else if(istype(joby, /datum/job/japanese/ashigaru_western))
				yi_nr = joby.current_positions
		if (istype(job, /datum/job/japanese/ashigaru_western) || istype(job, /datum/job/japanese/ashigaru_ranged_western))
			if (yi_nr > yy_nr)
				WWalert(usr,"Too many people playing as Western: [yi_nr] Western, [yy_nr] Eastern","Error")
				return FALSE
		else if(istype(job, /datum/job/japanese/ashigaru)|| istype(job, /datum/job/japanese/ashigaru_ranged))
			if (yy_nr > yi_nr)
				WWalert(usr,"Too many people playing as Eastern: [yi_nr] Western, [yy_nr] Eastern","Error")
				return FALSE

	spawning = TRUE
	close_spawn_windows()
	job_master.AssignRole(src, rank, TRUE)
	var/mob/living/character = create_character(job2mobtype(rank))	//creates the human and transfers vars and mind
	if (!character)
		return FALSE

	character = job_master.EquipRank(character, rank, TRUE)					//equips the human

	//squads
	if (ishuman(character) && !map.campaign && map.ID != MAP_ROTSTADT)
		var/mob/living/human/H = character
		if (H.original_job_title == "FBI officer" || H.original_job_title == "KGB officer")
			H.verbs += /mob/living/human/proc/find_hvt
		if (H.original_job.is_commander || H.original_job.is_officer)
			if (map.ID != MAP_THE_ART_OF_THE_DEAL)
				H.verbs += /mob/living/human/proc/Commander_Announcement
			else
				if (H.original_job_title == "County Sheriff" || H.civilization == "Government")
					H.verbs += /mob/living/human/proc/Commander_Announcement
		if (H.original_job.uses_squads)
			H.verbs += /mob/living/human/proc/find_nco
			if (H.original_job.is_squad_leader)
				H.verbs += /mob/living/human/proc/Squad_Announcement
			if (H.faction_text == map.faction1) //lets check the squads and see what is the one with the lowest amount of members
				if (H.original_job.is_officer || H.original_job.is_squad_leader || H.original_job.is_commander)
					if (map.ordinal_age >= 6 && map.ordinal_age < 8)
						if (map.ID != MAP_YELTSIN && map.ID != MAP_WACO)
							H.equip_to_slot_or_del(new/obj/item/weapon/radio/faction1(H),slot_back)
				if (H.original_job.is_squad_leader)
					var/done = FALSE
					for(var/i=1, i<=map.squads, i++)
						if (!map.faction1_squad_leaders[i])
							done = TRUE
							H.squad = i
							map.faction1_squad_leaders[i] = H
							break
					if (!done)
						H.squad = rand(1,map.squads)
				else
					H.squad = rand(1,map.squads)
				map.faction1_squads[H.squad] += list(H)
				to_chat(H, "<big><b>You have been assigned to Squad [H.squad]!</b></big>")
				if (H.original_job.is_squad_leader)
					if (!map.faction1_squad_leaders[H.squad] || map.faction1_squad_leaders[H.squad] == H)
						to_chat(H, "<big><b>You are the new squad leader!</b></big>")
						map.faction1_squad_leaders[H.squad] = H
					else if (map.faction1_squad_leaders[H.squad] && map.faction1_squad_leaders[H.squad] != H)
						to_chat(H, "<big><b>Your squad leader is [map.faction1_squad_leaders[H.squad]].</b></big>")
				else if (map.faction1_squad_leaders[H.squad])
					to_chat(H, "<big><b>Your squad leader is [map.faction1_squad_leaders[H.squad]].</b></big>")
			else if (H.faction_text == map.faction2)
				if (H.original_job.is_officer || H.original_job.is_squad_leader || H.original_job.is_commander)
					if (map.ordinal_age >= 6 && map.ordinal_age < 8)
						if (map.ID != MAP_YELTSIN && map.ID != MAP_WACO)
							H.equip_to_slot_or_del(new/obj/item/weapon/radio/faction2(H),slot_back)
				if (H.original_job.is_squad_leader)
					var/done = FALSE
					for(var/i=1, i<=map.squads, i++)
						if (!map.faction2_squad_leaders[i])
							done = TRUE
							H.squad = i
							map.faction2_squad_leaders[i] = H
							break
					if (!done)
						H.squad = rand(1,map.squads)
				else
					H.squad = rand(1,map.squads)
				map.faction2_squads[H.squad] += list(H)
				to_chat(H, "<big><b>You have been assigned to Squad [H.squad]!</b></big>")
				if (H.original_job.is_squad_leader)
					if (!map.faction2_squad_leaders[H.squad] || map.faction2_squad_leaders[H.squad] == H)
						to_chat(H, "<big><b>You are the new squad leader!</b></big>")
						map.faction2_squad_leaders[H.squad] = H
					else if (map.faction2_squad_leaders[H.squad] && map.faction2_squad_leaders[H.squad] != H)
						to_chat(H, "<big><b>Your squad leader is [map.faction2_squad_leaders[H.squad]].</b></big>")
				else if (map.faction2_squad_leaders[H.squad])
					to_chat(H, "<big><b>Your squad leader is [map.faction2_squad_leaders[H.squad]].</b></big>")
	if(!map.fob_spawns)
		job_master.relocate(character)
		region_home_bed_spawn(character)
		death_legacy_return(character)
	if (map.ID == MAP_WIZARD_BOY && ishuman(character))
		var/obj/map_metadata/wizard_boy/WB = map
		WB.give_sticker_pack(character)
		WB.load_wand(character)
	if (character.buckled && istype(character.buckled, /obj/structure/bed/chair/wheelchair))
		character.buckled.loc = character.loc
		character.buckled.set_dir(character.dir)

	if (character.mind)
		ticker.minds += character.mind
	if (loc)
		character.lastarea = get_area(character)
	qdel(src)
	return TRUE

/// Builds and shows the late join job selection window.
/mob/new_player/proc/LateChoices()

	if (!lobby_join_validation)
		show_browse(src, null, "window=latechoices")

	var/list/dat = list("<center>")
	var/list/join_jobs = list()
	dat += "<font size=5><b>Welcome, [key].</b></font>"
	dat += "<br>"
	dat += "<font size=4>Round Duration: [roundduration2text_days()]</font>"
	dat += "<br>"
	dat += "<font size=4><b>Current Autobalance Status</b>: [get_autobalance_status_html()]</font>"
	dat += "<br>"

	var/list/available_jobs_per_side = list()
	for (var/faction in map.faction_organization)
		available_jobs_per_side[faction] = 0

	var/prev_side = FALSE
	for (var/datum/job/job in job_master.faction_organized_occupations)

		if (job.faction != "Human")
			continue

		if (job.title == "generic job")
			continue

		if (map && !map.faction_organization.Find(job.base_type_flag()))
			continue

		if (!job.specialcheck())
			continue

		var/job_is_available = job && IsJobAvailable(job.title)

		if (job_master.side_is_hardlocked(job.base_type_flag()))
			job_is_available = FALSE

		if (map && !map.job_enabled_specialcheck(job))
			job_is_available = FALSE

		if (is_faction_toggled_off(job.base_type_flag()))
			job_is_available = FALSE

		if (!job.enabled)
			job_is_available = FALSE

		if (job)
			var/active = processes.job_data.get_active_positions(job)
			if (job.base_type_flag() != prev_side)
				prev_side = job.base_type_flag()
				var/temp_name = get_faction_custom_name(job.base_type_flag())
				var/side_name = "<b><big>[temp_name]</big></b>&&[job.base_type_flag()]&&"
				if (side_name)
					dat += "<br>[side_name]<br><hr>"

			var/job_class = "job-normal"
			if (job.is_commander)
				job_class = "job-commander"
			else if (job.is_officer)
				job_class = "job-officer"
			else if (job.is_squad_leader)
				job_class = "job-squad-leader"

			if (!job.en_meaning)
				if (job_is_available)
					dat += "&[job.base_type_flag()]&<a class=\"[job_class]\" style=\"background-color:[job.selection_color];\" href='byond://?src=\ref[src];SelectedJob=[job.title]'>[job.title] ([job.current_positions]/[job.total_positions]) (Active: [active])</a>"
					join_jobs |= job.title
					++available_jobs_per_side[job.base_type_flag()]
			else
				if (job_is_available)
					dat += "&[job.base_type_flag()]&<a class=\"[job_class]\" style=\"background-color:[job.selection_color];\" href='byond://?src=\ref[src];SelectedJob=[job.title]'>[job.title] ([job.en_meaning]) ([job.current_positions]/[job.total_positions]) (Active: [active])</a>"
					join_jobs |= job.title
					++available_jobs_per_side[job.base_type_flag()]

	if (map && map.ID == MAP_THE_ART_OF_THE_DEAL)
		dat += "&[CIVILIAN]&<b><a style=\"background-color:#010203;\" href='byond://?src=\ref[src];SelectedJob=Company Member'>Company Member (Random) </b><br>"
		join_jobs |= "Company Member"
		if (CIVILIAN in available_jobs_per_side)
			++available_jobs_per_side[CIVILIAN]
	dat += "</center>"

	var/any_available_jobs = FALSE
	for (var/key in available_jobs_per_side)
		var/val = available_jobs_per_side[key]
		if (val == 0)
			var/replaced_faction_title = FALSE
			for (var/v in 1 to dat.len)
				if (findtext(dat[v], "&[key]&") && !findtext(dat[v], "&&[key]&&"))
					dat[v] = null
				else if (!replaced_faction_title && findtext(dat[v], "&&[key]&&"))
					dat[v] = "[replacetext(dat[v], "&&[key]&&", "")] (<span style = 'color:red'>FACTION DISABLED BY AUTOBALANCE</span>)"
					replaced_faction_title = TRUE
		else
			any_available_jobs = TRUE
			var/replaced_faction_title = FALSE
			for (var/v in 1 to dat.len)
				if (findtext(dat[v], "&[key]&") && !findtext(dat[v], "&&[key]&&"))
					dat[v] = replacetext(dat[v], "&[key]&", "")
				else if (!replaced_faction_title && findtext(dat[v], "&&[key]&&"))
					dat[v] = replacetext(dat[v], "&&[key]&&", "")
					replaced_faction_title = TRUE

	if (lobby_join_validation)
		return show_latechoices_window(dat, join_jobs)

	if (!any_available_jobs && !ticker)
		WWalert(usr,"The game is loading.","Error")
		return

	if (!any_available_jobs)
		WWalert(usr,"All roles are disabled by autobalance!","Error")
		return

	show_latechoices_window(dat, join_jobs)

// Fresh body creation runs after AssignRole. Keep the same client and mind
// in the lobby, without carrying the cancelled admission's job reservation.
/// Gives back the job position held by a character that was never completed and resets spawning state.
/mob/new_player/proc/release_new_character_job()
	if (original_job)
		original_job.current_positions = max(0, original_job.current_positions - 1)
	original_job = null
	original_job_title = null
	if (mind)
		mind.assigned_role = null
		mind.assigned_job = null
	spawning = FALSE
	ready = FALSE

/// Creates the player's character of mobtype from their preferences. Returns null when it cannot be created.
/mob/new_player/proc/create_character(mobtype)
	if(!map_storage.allow_new_character(src)) return null
	// Reclaim above does not depend on the next character's preferences.
	if (!client || !client.prefs)
		return null
	if (get_trait_selection_error(client.prefs.traits))
		ready = FALSE
		to_chat(src, SPAN_WARNING("Please correct your character traits: [get_trait_selection_error(client.prefs.traits)]"))
		return null

	var/atom/initial_location = loc
	if (map && map.uses_random_new_player_spawn(original_job))
		var/obj/map_metadata/nomads/start_land = map
		initial_location = start_land.new_player_destination(src)
		if (!initial_location)
			// AssignRole reserved a slot before create_character. Release it while
			// keeping the lobby, client and mind intact for another Join attempt.
			release_new_character_job()
			to_chat(src, SPAN_WARNING("No safe outdoor starting place was found. Please try joining again."))
			return null

	if (delayed_spawning_as_job)
		delayed_spawning_as_job.total_positions += 1
		delayed_spawning_as_job = null

	spawning = TRUE
	close_spawn_windows()

	var/mob/living/human/new_character

	var/use_species_name
	var/datum/species/chosen_species
	if (client && client.prefs.species)
		chosen_species = all_species[client.prefs.species]
		use_species_name = chosen_species.get_station_variant() //Only used by pariahs atm.

	new_character = null

	if (chosen_species && use_species_name && (is_species_whitelisted(chosen_species) || has_admin_rights()))
		new_character = new mobtype(initial_location, use_species_name)

	if (!new_character)
		new_character = new mobtype(initial_location)

	// Safety check - prevent the runtime
	if (!new_character)
		return

	new_character.lastarea = get_area(initial_location)

	if (client)
		if (ticker.random_players)
			new_character.gender = pick(MALE, FEMALE)
			client.prefs.real_name = random_name(new_character.gender)
			if (!client.prefs.randomize_appearance_for(new_character))
				qdel(new_character)
				spawning = FALSE
				return null
		else
			// no more traps - Kachnov
			var/client_prefs_original_gender = client.prefs.gender

			// traps came back, this should fix them for good - Kachnov
			new_character.gender = client.prefs.gender
			var/copied_preferences = client.prefs.copy_to(new_character)
			client.prefs.gender = client_prefs_original_gender
			if (!copied_preferences)
				qdel(new_character)
				spawning = FALSE
				return null

	// Finish preference application before transferring the mind or key.
	if (client && client.prefs.be_random_body)
		if (!client.prefs.randomize_appearance_for(new_character))
			qdel(new_character)
			spawning = FALSE
			return null

	if (persistence_round_active() && !can_keep_spawn_appearance(client))
		var/area/birthplace = get_area(initial_location)
		new_character.randomize_persistence_spawn_appearance(birthplace?.climate)

	// Use the actual applied name, including generated names, and check only
	// fresh admissions. Existing bodies have already gone through reclaim above.
	if (persistence_bed_return_enabled() && client)
		var/account = accolade_client_ckey(client)
		var/other_slot = character_slot_name_conflict(account, client.character_slot, new_character.real_name)
		if (other_slot)
			qdel(new_character)
			release_new_character_job()
			lobby_join_trace("spawn_denied", "character_slot_name_used")
			to_chat(src, SPAN_WARNING("Another character on your account (slot [other_slot]) already uses this name. Choose a different name in Character Setup and try Join again."))
			return null
		if (account)
			new_character.character_slot_admitted_name = new_character.real_name

	src << sound(null, repeat = FALSE, wait = FALSE, volume = 85, channel = TRUE) // MAD JAMS can't last forever yo

	if (mind)
		mind.active = FALSE					//we wish to transfer the key manually
		mind.original = new_character
		mind.transfer_to(new_character)					//won't transfer key since the mind is not active
	new_character.original_job = original_job
	new_character.name = real_name
	new_character.dna.ready_dna(new_character)

	if (client)
		new_character.dna.b_type = client.prefs.b_type

	new_character.sync_organ_dna()

	// Do the initial caching of the player's body icons.
	new_character.force_update_limbs()
	new_character.update_eyes()
	new_character.regenerate_icons()
	new_character.apply_martial_school_wish()
	faction_start_apply(new_character)
	new_character.record_birth_chart()
	new_character.key = key		//Manually transfer the key to log them in
	if (new_character.client?.mob == new_character)
		new_character.client.gateway_expected_slot = 0

	return new_character

/mob/new_player/Move()
	return FALSE

/// Closes the late join and player setup windows.
/mob/new_player/proc/close_spawn_windows()
	show_browse(src, null, "window=latechoices") //closes late choices window)
	show_browse(src, null, "window=playersetup") //closes the player setup window)
	#ifdef OPENDREAM
	client?.unload_pregame()
	#endif
/// Returns TRUE when this player has admin rights.
/mob/new_player/proc/has_admin_rights()
	return check_rights(R_ADMIN, FALSE, src)

/// Returns TRUE when this player may use species S. Always FALSE by default.
/mob/new_player/proc/is_species_whitelisted(datum/species/S)
	return FALSE

/mob/new_player/get_gender()
	if (!client || !client.prefs)
		return ..()
	return client.prefs.gender

/mob/new_player/is_ready()
	return ready && ..()

/mob/new_player/hear_say(var/message, var/verb = "says", var/datum/language/language = null, var/alt_name = "",var/italics = FALSE, var/mob/speaker = null)
	return

/mob/new_player/MayRespawn()
	return TRUE
