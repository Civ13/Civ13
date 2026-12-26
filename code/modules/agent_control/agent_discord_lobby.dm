// Making a character from the page inside Discord (docs/accounts/discord-play.md): the lobby of a
// player with no game client. They get the game's own Character Setup window on the page, then
// start through the same late Join, starting place and job kit as everyone else. It serves
// someone without a BYOND key, whose one character is saved under their Discord account, and a
// linked player who left no living character. Where a character may start stays the world
// directory's word (region_home.dm).

/datum/agent_character/discord/lobby
	var/datum/preferences/setup
	var/colony_grant
	var/joining = FALSE

/// Returns the setup session of M when a player on the page is making a character with it, or null.
/proc/discord_lobby(mob/M)
	RETURN_TYPE(/datum/agent_character/discord/lobby)
	var/datum/agent_character/discord/lobby/L = discord_play_session(M)
	return istype(L) ? L : null

/// Returns the character setup Discord user id has open here, or null.
/proc/discord_lobby_of(id)
	RETURN_TYPE(/datum/agent_character/discord/lobby)
	for (var/mob/new_player/discord/M in agent_characters)
		if (M.session?.discord == id)
			return M.session
	return null

/datum/agent_character/discord/lobby/still_playing()
	if (!still_registered())
		return FALSE
	if (QDELETED(body))
		finish("Character setup was closed.")
	else if (!joining && page_away())
		finish("You were away for a while.")
	else
		return TRUE
	return FALSE

/datum/agent_character/discord/lobby/finish(reason)
	if (!still_registered())
		return
	var/mob/lobby = body
	..()
	if (!QDELETED(lobby))
		qdel(lobby)

// The lobby has no body: only its windows and questions answer.
/datum/agent_character/discord/lobby/act(datum/discord_watch/civ13/W, list/row)
	set waitfor = FALSE
	usr = body
	switch (row["do"])
		if ("answer")
			answer(row["ask"], row["value"])
		if ("link")
			follow(row["window"], row["href"])

/datum/agent_character/discord/lobby/menu(datum/discord_watch/civ13/W, list/req)
	return list()

/datum/agent_character/discord/lobby/own_commands()
	return list()

/// A lobby actor with preferences but no client. It joins as a player does.
/mob/new_player/discord
	var/tmp/datum/agent_character/discord/lobby/session

// The base New sends a client's lobby pages.
/mob/new_player/discord/New()
	mob_list += src
	new_player_mob_list += src
	mind = new /datum/mind

/mob/new_player/discord/first_spawn_preferences()
	return session?.setup

/mob/new_player/discord/fresh_spawn_owner(mob/living/human/character)
	return session?.owner

/mob/new_player/discord/keeps_spawn_appearance()
	return TRUE

/mob/new_player/discord/fresh_character_admitted()
	return session && !region_home_living_body(session.owner) && !map_storage.character_return_pending(session.owner)

/mob/new_player/discord/attach_fresh_character(mob/living/human/character)
	var/owner = session.owner
	for (var/mob/living/human/H in map_storage.local_character_bodies(owner))
		if (H != character) // the one that died
			H.persistence_owner_ckey = null
	persistence_restored_bodies.Remove(owner)
	character.persistence_owner_ckey = owner
	character.character_slot_admitted_name = character.real_name
	session.play_body(character)

/// Hands the page over to the new character, so that the questions of its birth reach the player.
/datum/agent_character/discord/lobby/proc/play_body(mob/living/human/H)
	var/datum/discord_watch/civ13/W = watch || discord_activity().watches?[discord]
	var/datum/agent_character/discord/play = agent_control.discord_play_begin(discord, H, owner, device)
	play.setup_choices = setup
	play.page_seen = world.time
	if (W)
		W.set_target(H)
		W.playing = TRUE
		W.start_over()

/// Returns why this new character can't start here now, or null.
/datum/agent_character/discord/lobby/proc/join_refusal()
	if (!agent_player_links_current())
		return "Linked accounts can't be checked right now. Try again in a minute."
	if (discord_new_owner(discord) != owner || discord_entry_needed(owner) && discord_character_settled(owner))
		return "Your linked BYOND account or character slot changed. Go back and open character setup again."
	if (!lobby_join_round_open())
		return "New characters can't start right now. Try again in a minute."
	var/error = get_trait_selection_error(setup.traits)
	if (error)
		return "Change your traits first: [error]"
	var/datum/job/job = job_master?.GetJob("Nomad")
	if (!job || !job.enabled || job.blacklisted || !job.is_position_available() || !map.job_enabled_specialcheck(job))
		return "This land takes no new characters now."
	if (setup.gender == FEMALE && !job.can_be_female)
		return "Your character must be male to start in this land."
	if (setup.age < 18 && !job.can_be_minor)
		return "Your character must be at least 18 to start in this land."
	if (!discord_entry_needed(owner) && character_slot_name_conflict(owner_key_account(owner), owner_key_slot(owner), setup.real_name))
		return "Another of your characters is already called [setup.real_name]. Choose another name."
	return agent_control.discord_new_refusal(discord, owner, device)

/// Starts the character. Returns why it can't, or null.
/datum/agent_character/discord/lobby/proc/join()
	if (joining)
		return "Your character is being made."
	joining = TRUE
	. = join_refusal()
	if (!.)
		try
			. = join_now()
		catch (var/exception/E)
			joining = FALSE
			finish("Your character could not be made. Try again.")
			throw E
	joining = FALSE

/datum/agent_character/discord/lobby/proc/join_now()
	var/mob/new_player/discord/lobby = body
	if (!still_registered() || QDELETED(lobby))
		return "Character setup was closed."
	lobby.colony_start_grant = colony_grant
	usr = lobby
	var/mob/living/human/H = lobby.spawn_late_character("Nomad")
	if (!H)
		lobby.release_new_character_job()
		return "No safe starting place was found. Try again."
	lobby.place_late_character(H)
	if (H.mind)
		ticker.minds += H.mind
	H.lastarea = get_area(H)
	// Named under the Discord account, so linking a BYOND key later finds the character (discord_adoption.dm).
	if (discord_entry_needed(owner))
		shared_records.add(owner, "character_named", list("slot" = 1, "name" = H.real_name))
	else
		H.character_slot_note_name()
	persistence_note_played("a character was made from Discord")
	shard_group.request_save_soon()
	game_log("AGENT", "[discord] made [H.real_name] ([owner]) from Discord")
	discord_play_session(H)?.build_hud()
	finish("Your character is ready.")
	var/datum/discord_watch/civ13/W = watch || discord_activity().watches?[discord]
	W?.ended = null
	return null

// --- Who may start, and where ---------------------------------------------------------

/// The durable slot a new character of Discord user id is saved under: their linked key's slot in play, or their Discord account.
/proc/discord_new_owner(id)
	for (var/account in agent_discord_accounts(id) - "d:[id]")
		var/list/state = character_slot_state(account)
		var/slot = state["active"]
		return owner_key_for(account, character_slot_open(state, slot) ? slot : 1)
	return "d:[id]"

/// Returns why Discord user id can't make a character under owner now, or null. It may take a moment.
/datum/agent_control/proc/discord_new_refusal(id, owner, device)
	var/why = discord_entry_refusal(id, owner, device)
	if (why)
		return why
	var/list/ban = discord_ban(id, device)
	if (ban)
		return discord_ban_text(ban)
	var/account = owner_key_account(owner)
	if (directory[account])
		return "You are in the game now with your BYOND account."
	var/mob/living/human/H = region_home_living_body(owner)
	if (H)
		return "[H.real_name] is alive, so you can't start another character. They can be played again once they are in the open."
	if (map_storage.character_return_pending(owner) || persistence_sleep_transfer_blocked())
		return "The world is saving or loading. Try again in a moment."
	var/wait = processes.client ? nomad_respawn_wait(processes.client.logged_next_normal_respawns[account]) : 0
	if (wait)
		return "Because you died, you must wait [ceil(wait / 600)] more minute\s to start again."
	return null

/// Fails the request unless a new character of owner starts in this land. Returns the colony that asked for them, if any.
/datum/agent_control/proc/discord_new_land(owner)
	if (region_gateway_here() || !map?.persistence || !map.civilizations || shard_group.enabled && !region_home_enabled())
		agent_fail("absent", "No new character starts in this land.")
	if (!region_home_enabled())
		return null
	if (train_escrow_account_held(owner))
		agent_fail("refused", "Your train is still on its way.")
	var/list/home = region_home_ask(owner)
	switch (home?["verdict"])
		if ("HOME")
			var/grant = colony_parent_valid(home["colony_grant"]) ? home["colony_grant"] : null
			if (!grant && region_home_stranded(owner) && region_home_ask(owner, "release"))
				agent_fail("wait", "Looking for the land you start in.")
			if (transfer_bridge.held())
				agent_fail("refused", "Travel into this land is paused, so no new character can start here now.")
			return grant
		if ("ELSEWHERE")
			agent_fail("elsewhere", "[home["home"]]")
		if ("TRAVELLING")
			agent_fail("refused", "Your character is still travelling. Try again when they have arrived.")
		if ("PENDING")
			agent_fail("wait", "Looking for the land you start in.")
	agent_fail("wait", "This land can't reach its world directory right now.")

/// Opens character setup for Discord user id on watch W, or fails the request.
/datum/agent_control/proc/discord_lobby_open(id, datum/discord_watch/civ13/W, ask = FALSE)
	if (!agent_player_links_current())
		agent_fail("wait", "Linked accounts can't be checked right now. Try again in a minute.")
	var/owner = discord_new_owner(id)
	if (owner == "d:[id]" && discord_character_settled(owner))
		agent_fail("refused", "The character you made here belongs to your BYOND account now. Link that account to Discord again to play from here.")
	if (ask)
		var/list/entry = discord_entry(id, W.device, TRUE)
		if (entry[1] != "yes")
			agent_fail(entry[1] == "review" ? "review" : "refused", entry[2])
	if (discord_entry_needed(owner))
		if (!W.device)
			agent_fail("refused", discord_entry_refusal(id, owner, W.device))
		var/list/entry = discord_entry(id, W.device)
		if (entry[1] != "yes")
			agent_fail(entry[1] == "review" ? "review" : "refused", entry[2])
	var/grant = discord_new_land(owner)
	var/why = discord_new_refusal(id, owner, W.device)
	if (why)
		agent_fail("refused", why)
	discord_play_end(id, "You opened character setup.")
	var/datum/agent_character/discord/lobby/L = new
	var/mob/new_player/discord/M = new
	M.session = L
	M.name = "New character"
	L.setup = discord_setup(owner)
	L.colony_grant = grant
	discord_play_register(L, id, M, owner, W.device)
	W.set_target(M)
	W.playing = TRUE
	W.ended = null
	usr = M
	L.setup.ui_interact(M)

/// Returns the preferences a new character of owner starts from: a linked player's own, or fresh ones.
/proc/discord_setup(owner)
	var/datum/preferences/P = new
	var/account = owner_key_account(owner)
	if (!is_account_key(account))
		P.client_ckey = account
		if (P.load_preferences())
			P.discord_made = TRUE // after loading, which starts every variable afresh
			return P
	P.discord_made = TRUE
	P.client_ckey = null
	P.randomize_appearance_for()
	P.real_name = random_name(P.gender, P.species)
	return P

// --- The page -------------------------------------------------------------------------

/// Builds what is new on the setup page since the last frame as JSON text, or returns null when nothing is.
/datum/discord_watch/civ13/proc/lobby_frame(datum/agent_character/discord/lobby/L)
	var/first = !lobby_shown
	var/list/news = L.news(src)
	if (!first && !news)
		return null
	lobby_shown = TRUE
	var/list/out = list("lobby" = 1, "region" = list(1, 1, 1, 1, 1), "center" = list(1, 1), "see_invisible" = 0, "plane_masters" = list(),
		"me" = 0, "name" = L.setup.real_name, "in_game" = 0, "asleep" = 0, "playing" = 1, "cells" = list(), "gone" = list(), "delta" = 1, "flat" = 1,
		"icon_size" = world.icon_size, "map_format" = world.map_format, "reset" = first ? 1 : 0, "appearances" = list(), "icons" = list())
	if (news)
		out["play"] = news
	return json_encode(out)
