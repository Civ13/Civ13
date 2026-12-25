// Launcher voice chat, game side (issue #5122 Phases 3-5, docs/launcher-voice-plan.md).
// The keys, the roster and the launcher's answers are the shared core's
// (core/core/modules/discord/discord_voice.dm); this file says who can talk and
// hear, which team and radio channel they are on, applies speak ranges and
// short-range wall occlusion, builds the server-authoritative routing matrix
// for Rigmesh, and holds the talk keys.
//
// The launcher joins with byond://host:port?civ13_voice=<key>. The key is a
// random per-connection secret that only that launcher and this world know.
// The game, not the player, decides who hears whom:
// - Voice identity is the BYOND key, so no Discord login is needed. Every
//   roster POST (voice_roster) lists ckey, voice key, team and pairwise routing
//   matrix. CivilizationBot forwards the matrix to Rigmesh's ProximityVoiceRouter
//   when configured, and keeps Discord voice lobbies when Discord is active.
// - Discord social features (each voice player gets a Discord provisional
//   account) only go to players who meet Discord's minimum age. The launcher
//   (2.18.0 and later) asks the player and, only when they confirm, adds
//   civ13_age=1 to the join link beside civ13_voice. The roster sends "age": 1
//   for those players and omits the field for everyone else; the bot refuses a
//   member without it, so launchers before 2.18.0 (or players who did not
//   confirm) get no Discord voice.
// - In proximity, a player hears conscious speakers within that speaker's
//   chosen mode (whisper 3, normal 10, shout 18 tiles). Speakers directly in
//   sight come through clear; speakers within 3 tiles behind a wall come
//   through quieter with muffle=65 for Rigmesh low-pass filtering.
// - In handheld/station radio (F4), speakers transmit on their active radio's
//   frequency to listeners holding or standing near a powered receiving radio
//   on a matching frequency when neither jamming nor band propagation blocks it.
// - In the team call (F6), everyone on the same faction in this region hears
//   the speaker.
// - Talk (F5), team radio (F6) and handheld/station radio (F4) are ordinary
//   held keybindings (OOC > Keybindings). The launcher reads them from the
//   civ13_voice_state answer, so the voice app never watches the keyboard.

#define VOICE_WHISPER_RANGE 3
#define VOICE_NORMAL_RANGE 10
#define VOICE_SHOUT_RANGE 18
#define VOICE_OCCLUDED_RANGE 3
#define VOICE_WALL_MUFFLE 65
#define VOICE_DEFAULT_VOLUME 100
#define VOICE_MIN_VOLUME 0
#define VOICE_MAX_VOLUME 200
#define VOICE_MATRIX_MAX_PLAYERS 128

// A body that can talk: a living human whose player is conscious.
/// Returns TRUE when mob M can speak over voice chat, meaning a conscious human.
/proc/voice_can_speak(mob/M)
	return ishuman(M) && M.stat == CONSCIOUS

// A body that can hear: any living human, even knocked out (waking up should
// not need a round trip).
/// Returns TRUE when mob M can hear voice chat, meaning a living human.
/proc/voice_can_hear(mob/M)
	return ishuman(M) && M.stat != DEAD

// The faction a voice player's team call belongs to, or null.
/// Returns the faction text of human M used as their voice team, or null.
/proc/voice_team(mob/M)
	if(!ishuman(M)) return null
	var/mob/living/human/H = M
	var/team = H.faction_text
	if(!istext(team) || !length(team) || length(team) > 64) return null
	return team

/// Returns the proximity range in tiles for speak mode ("whisper", "normal", or "shout").
/proc/voice_speak_range_tiles(mode)
	switch(mode)
		if("whisper")
			return VOICE_WHISPER_RANGE
		if("shout")
			return VOICE_SHOUT_RANGE
	return VOICE_NORMAL_RANGE

/// Returns the volume (0-100) for a listener distance tiles away within max_range.
/proc/voice_volume_for_range(distance, max_range = VOICE_NORMAL_RANGE)
	if(!isnum(distance) || distance < 0 || !isnum(max_range) || max_range <= 0 || distance > max_range)
		return 0
	if(max_range == VOICE_NORMAL_RANGE)
		if(distance <= 2) return 100
		if(distance <= 5) return 75
		if(distance <= 8) return 50
		return 30
	var/frac = distance / max_range
	if(frac <= 0.2) return 100
	if(frac <= 0.5) return 75
	if(frac <= 0.8) return 50
	return 30

/// Returns an active radio mob M is carrying or standing next to, or null.
/// When transmitting is TRUE, the radio must be switched on for transmitting;
/// otherwise it must be switched on for receiving.
/proc/voice_active_radio(mob/M, transmitting = FALSE)
	if(!M || !ishuman(M))
		return null
	for(var/obj/item/weapon/radio/R in M.contents)
		if(transmitting ? (R.transmitter && R.transmitter_on) : (R.receiver && R.receiver_on))
			return R
	if(isturf(M.loc))
		for(var/obj/item/weapon/radio/R in view(2, M))
			if(isturf(R.loc) && (transmitting ? (R.transmitter && R.transmitter_on) : (R.receiver && R.receiver_on)))
				return R
		for(var/obj/structure/radio/S in view(7, M))
			var/powered = (S.powerneeded == 0 || S.check_power())
			if(!powered)
				continue
			if(transmitting ? (S.transmitter && S.transmitter_on) : (S.receiver && S.receiver_on))
				return S
	return null

/// Returns every active receiving radio mob M can currently hear from.
/proc/voice_receiving_radios(mob/M)
	. = list()
	if(!M || !ishuman(M))
		return
	for(var/obj/item/weapon/radio/R in M.contents)
		if(R.receiver && R.receiver_on)
			. += R
	if(isturf(M.loc))
		for(var/obj/item/weapon/radio/R in view(2, M))
			if(isturf(R.loc) && R.receiver && R.receiver_on)
				. |= R
		for(var/obj/structure/radio/S in view(7, M))
			if((S.powerneeded == 0 || S.check_power()) && S.receiver && S.receiver_on)
				. |= S

/datum/discord_voice/civ13
	var/tmp/list/modes_by_key = null // voice key -> "whisper" | "normal" | "shout"
	var/tmp/list/self_mute_by_key = null // voice key -> TRUE/FALSE
	var/tmp/list/self_deaf_by_key = null // voice key -> TRUE/FALSE
	var/tmp/list/volume_by_key = null // voice key -> 0..200
	var/tmp/last_matrix_json = null

/datum/discord_voice/civ13/can_speak(mob/M)
	return voice_can_speak(M)

/datum/discord_voice/civ13/can_hear(mob/M)
	return voice_can_hear(M)

/datum/discord_voice/civ13/team_of(mob/M)
	return voice_team(M)

/datum/discord_voice/civ13/holding(client/C, action)
	if(action == "radio_talk")
		return C.action_held("voice_radio")
	if(action == "team_talk")
		return C.action_held("voice_team")
	return C.action_held("voice_talk")

/datum/discord_voice/civ13/forget(key)
	..()
	LAZYREMOVE(modes_by_key, key)
	LAZYREMOVE(self_mute_by_key, key)
	LAZYREMOVE(self_deaf_by_key, key)
	LAZYREMOVE(volume_by_key, key)

/// Returns the speak mode ("whisper", "normal", or "shout") for voice key.
/datum/discord_voice/civ13/proc/mode_of(key)
	var/mode = key && modes_by_key ? modes_by_key[key] : null
	if(mode == "whisper" || mode == "shout")
		return mode
	return "normal"

/// Sets the speak mode for voice key and clears its cached hearing answer.
/datum/discord_voice/civ13/proc/set_mode(key, mode)
	if(!key || !(mode in list("whisper", "normal", "shout")))
		return FALSE
	LAZYSET(modes_by_key, key, mode)
	LAZYREMOVE(answers, key)
	return TRUE

/// Returns whether voice key is self-muted in game.
/datum/discord_voice/civ13/proc/is_self_muted(key)
	return key && self_mute_by_key && self_mute_by_key[key] ? TRUE : FALSE

/// Sets self-mute state for voice key.
/datum/discord_voice/civ13/proc/set_self_mute(key, muted)
	if(!key)
		return FALSE
	if(muted)
		LAZYSET(self_mute_by_key, key, TRUE)
	else
		LAZYREMOVE(self_mute_by_key, key)
	LAZYREMOVE(answers, key)
	return TRUE

/// Returns whether voice key is self-deafened in game.
/datum/discord_voice/civ13/proc/is_self_deafened(key)
	return key && self_deaf_by_key && self_deaf_by_key[key] ? TRUE : FALSE

/// Sets self-deafen state for voice key.
/datum/discord_voice/civ13/proc/set_self_deaf(key, deaf)
	if(!key)
		return FALSE
	if(deaf)
		LAZYSET(self_deaf_by_key, key, TRUE)
	else
		LAZYREMOVE(self_deaf_by_key, key)
	LAZYREMOVE(answers, key)
	return TRUE

/// Returns the player's in-game voice volume percentage (0-200).
/datum/discord_voice/civ13/proc/volume_of(key)
	if(!key || !volume_by_key || isnull(volume_by_key[key]))
		return VOICE_DEFAULT_VOLUME
	return volume_by_key[key]

/// Sets the player's in-game voice volume percentage, clamped to 0-200.
/datum/discord_voice/civ13/proc/set_in_game_volume(key, value)
	if(!key || !isnum(value))
		return FALSE
	var/clamped = max(VOICE_MIN_VOLUME, min(VOICE_MAX_VOLUME, round(value)))
	LAZYSET(volume_by_key, key, clamped)
	LAZYREMOVE(answers, key)
	return TRUE

/// Returns the speak range in tiles for mob M based on its client's chosen mode.
/datum/discord_voice/civ13/proc/mob_speak_range(mob/M)
	var/key = M && M.client ? key_of(M.client) : null
	return voice_speak_range_tiles(mode_of(key))

/// Returns direct LOS hearing and short-range muffled wall occlusion for listener.
/datum/discord_voice/civ13/proc/audible_detailed(mob/listener)
	var/list/hear_map = list()
	var/list/muffle_map = list()
	if(!can_hear(listener) || !isturf(listener.loc))
		return list("hear" = hear_map, "muffle" = muffle_map)
	for(var/mob/M in hearers(VOICE_SHOUT_RANGE, listener))
		if(M == listener || !same_storey(listener, M) || !can_speak(M))
			continue
		var/id = speaker_id(M)
		if(!id)
			continue
		var/speaker_range = mob_speak_range(M)
		var/dist = get_dist(listener, M)
		if(dist > speaker_range)
			continue
		var/volume = voice_volume_for_range(dist, speaker_range)
		if(volume > hear_map[id])
			hear_map[id] = volume
	for(var/mob/M in orange(VOICE_OCCLUDED_RANGE, listener))
		if(M == listener || !same_storey(listener, M) || !can_speak(M))
			continue
		var/id = speaker_id(M)
		if(!id || hear_map[id])
			continue
		var/speaker_range = mob_speak_range(M)
		var/dist = get_dist(listener, M)
		if(dist > speaker_range)
			continue
		var/base_vol = voice_volume_for_range(dist, speaker_range)
		var/muffled_vol = max(15, round(base_vol * 0.45))
		hear_map[id] = muffled_vol
		muffle_map[id] = VOICE_WALL_MUFFLE
	return list("hear" = hear_map, "muffle" = muffle_map)

/// Returns speaker_id -> 100 for every voice player transmitting over a radio listener can receive.
/datum/discord_voice/civ13/proc/radio_audible(mob/listener)
	. = list()
	if(!can_hear(listener) || !clients_by_key)
		return
	var/list/rx_radios = voice_receiving_radios(listener)
	if(!length(rx_radios))
		return
	for(var/key in clients_by_key)
		var/client/SC = clients_by_key[key]
		if(!SC || SC.mob == listener || !eligible(SC) || !can_speak(SC.mob))
			continue
		var/sid = voice_id(SC)
		if(!sid)
			continue
		var/obj/origin = voice_active_radio(SC.mob, TRUE)
		if(!origin || radio_jammed(origin))
			continue
		for(var/obj/dest in rx_radios)
			if(radio_jammed(dest))
				continue
			if(dest:check_freq(origin) && !radio_band_blocked(origin, dest))
				.[sid] = 100
				break

/// Builds the bounded pairwise routing matrix for Rigmesh:
/// listener_id -> speaker_id -> list("gain" = 0..100, "muffle" = 0..100, "channel" = "p"|"r"|"t").
/datum/discord_voice/civ13/proc/voice_matrix()
	var/list/matrix = list()
	if(!clients_by_key)
		return matrix
	var/list/members = list()
	for(var/key in clients_by_key)
		var/client/C = clients_by_key[key]
		if(!eligible(C))
			continue
		var/id = voice_id(C)
		if(!id)
			continue
		members += list(list("key" = key, "client" = C, "id" = id, "mob" = C.mob, "team" = can_hear(C.mob) ? team_of(C.mob) : null))
		if(members.len >= VOICE_MATRIX_MAX_PLAYERS)
			break
	for(var/list/L in members)
		var/mob/lmob = L["mob"]
		var/lid = L["id"]
		if(!can_hear(lmob))
			continue
		var/lteam = L["team"]
		var/list/detail = audible_detailed(lmob)
		var/list/hear_map = detail["hear"]
		var/list/muffle_map = detail["muffle"]
		var/list/radio_map = radio_audible(lmob)
		var/list/row = list()
		for(var/list/S in members)
			var/sid = S["id"]
			if(sid == lid || !can_speak(S["mob"]))
				continue
			if(radio_map[sid])
				row[sid] = list("gain" = 100, "muffle" = 0, "channel" = "r")
			else if(lteam && S["team"] == lteam && holding(S["client"], "team_talk"))
				row[sid] = list("gain" = 100, "muffle" = 0, "channel" = "t")
			else if(hear_map[sid])
				row[sid] = list("gain" = hear_map[sid], "muffle" = muffle_map[sid] ? muffle_map[sid] : 0, "channel" = "p")
		if(length(row))
			matrix[lid] = row
	return matrix

/// Returns the launcher's extended JSON state answer for voice key.
/datum/discord_voice/civ13/state(key)
	var/client/C = clients_by_key ? clients_by_key[key] : null
	var/id = voice_id(C)
	if(!id)
		var/list/waiting = list("v" = 1, "gen" = 0, "ready" = eligible(C) ? 0 : -1)
		if(eligible(C) && token_url)
			waiting["token_url"] = token_url
		return json_encode(waiting)
	var/list/cached = answers ? answers[key] : null
	if(!cached || world.time < cached["at"] || world.time >= cached["at"] + state_cache)
		var/list/detail = audible_detailed(C.mob)
		cached = list("at" = world.time, "gen" = generation(C), "hear" = detail["hear"], "muffle" = detail["muffle"], "radio_hear" = radio_audible(C.mob))
		LAZYSET(answers, key, cached)
	var/speak = can_speak(C.mob)
	var/list/answer = list("v" = 1, "gen" = cached["gen"], "me" = id, "hear" = cached["hear"], "muffle" = cached["muffle"], "radio_hear" = cached["radio_hear"], "speak" = speak ? 1 : 0)
	answer["mode"] = mode_of(key)
	answer["talk"] = speak && holding(C, "talk") ? 1 : 0
	answer["radio_talk"] = speak && holding(C, "radio_talk") ? 1 : 0
	var/obj/active_radio = voice_active_radio(C.mob, FALSE)
	if(!active_radio)
		active_radio = voice_active_radio(C.mob, TRUE)
	if(active_radio)
		answer["radio_freq"] = radio_freq_text(radio_set_freq(active_radio))
	answer["self_mute"] = is_self_muted(key) ? 1 : 0
	answer["self_deaf"] = is_self_deafened(key) ? 1 : 0
	answer["in_game_volume"] = volume_of(key)
	if(token_url)
		answer["token_url"] = token_url
	var/team = team_of(C.mob)
	if(team && can_hear(C.mob))
		answer["team"] = team
		answer["team_talk"] = speak && holding(C, "team_talk") ? 1 : 0
	return json_encode(answer)

/datum/discord_voice/civ13/post(body)
	var/list/payload = null
	try
		payload = json_decode(body)
	catch
		payload = null
	if(islist(payload))
		var/list/matrix = voice_matrix()
		payload["matrix"] = matrix
		last_matrix_json = json_encode(matrix)
		body = json_encode(payload)
	return discord_bot_post(roster_url, body)

// Config is read before each roster, so a reloaded or withdrawn address holds at once.
/datum/discord_voice/civ13/proc/read_config()
	return configure(webhook_enabled() ? config.webhook_address : null, config?.webhook_key, config?.voice_token_url)

/datum/discord_voice/civ13/attach(client/C, key, age_confirmed = FALSE)
	. = ..()
	if (.)
		read_config()
		player_activity.feature_used(C, "voice")

/datum/discord_voice/civ13/roster_tick()
	set waitfor = FALSE
	read_config()
	if(!roster_busy && roster_url && roster_key && length(clients_by_key))
		var/matrix_now = json_encode(voice_matrix())
		if(matrix_now != last_matrix_json)
			last_roster = null
	return ..()

// The held voice keys. Commands come from held_keybinding_catalog().
/// Hidden verb: starts the handheld/station radio voice key being held.
/client/verb/voice_radio_down()
	set name = "voice-radio-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_radio", TRUE)

/// Hidden verb: releases the handheld/station radio voice key.
/client/verb/voice_radio_up()
	set name = "voice-radio-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_radio", FALSE)

/// Hidden verb: starts the voice talk key being held.
/client/verb/voice_talk_down()
	set name = "voice-talk-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_talk", TRUE)

/// Hidden verb: releases the voice talk key.
/client/verb/voice_talk_up()
	set name = "voice-talk-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_talk", FALSE)

/// Hidden verb: starts the team voice key being held.
/client/verb/voice_team_down()
	set name = "voice-team-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_team", TRUE)

/// Hidden verb: releases the team voice key.
/client/verb/voice_team_up()
	set name = "voice-team-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_team", FALSE)

/// Cycles the player's proximity voice range between Whisper, Normal, and Shout.
/client/verb/voice_speak_range()
	set name = "Voice Speak Range"
	set category = "OOC"
	var/datum/discord_voice/civ13/V = discord_voice()
	var/key = V.key_of(src)
	if(!key)
		to_chat(src, "<span class='notice'>Voice chat is not connected for this session.</span>")
		return
	var/cur = V.mode_of(key)
	var/next_mode = "normal"
	if(cur == "whisper")
		next_mode = "normal"
	else if(cur == "normal")
		next_mode = "shout"
	else
		next_mode = "whisper"
	V.set_mode(key, next_mode)
	to_chat(src, "<span class='notice'>Voice speak range set to [next_mode] ([voice_speak_range_tiles(next_mode)] tiles).</span>")

#undef VOICE_WHISPER_RANGE
#undef VOICE_NORMAL_RANGE
#undef VOICE_SHOUT_RANGE
#undef VOICE_OCCLUDED_RANGE
#undef VOICE_WALL_MUFFLE
#undef VOICE_DEFAULT_VOLUME
#undef VOICE_MIN_VOLUME
#undef VOICE_MAX_VOLUME
#undef VOICE_MATRIX_MAX_PLAYERS
