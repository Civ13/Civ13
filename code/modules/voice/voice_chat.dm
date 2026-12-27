// Launcher voice chat, game side (issue #5122 Phases 3-5, docs/launcher-voice-plan.md).
// The keys, the roster, speak modes, self-mute/deafen, per-player volume,
// pairwise routing matrix, and the launcher's answers are the shared core's
// (core/core/modules/discord/discord_voice.dm); this file says who can talk and
// hear, which team and radio channel they are on, enables voice controls and
// wall muffle, and holds the talk keys.

// A body that can talk: a living, conscious, unmuted, unmuzzled human who is
// awake and allowed to speak in IC.
/// Returns TRUE when mob M can speak over voice chat.
/proc/voice_can_speak(mob/M)
	if(!ishuman(M) || M.stat != CONSCIOUS)
		return FALSE
	var/mob/living/human/H = M
	if(H.sleeping || H.inducedSSD || H.choked_by || H.silent || H.is_muzzled())
		return FALSE
	if((H.sdisabilities & MUTE) || H.find_trait("Mute"))
		return FALSE
	if(H.client && H.client.prefs && (H.client.prefs.muted & MUTE_IC))
		return FALSE
	return TRUE

// A body that can hear: any living human who is not deaf (even knocked out, so
// waking up does not need a round trip).
/// Returns TRUE when mob M can hear voice chat.
/proc/voice_can_hear(mob/M)
	if(!ishuman(M) || M.stat == DEAD)
		return FALSE
	var/mob/living/human/H = M
	if(H.ear_deaf || (H.sdisabilities & DEAF) || H.find_trait("Deaf"))
		return FALSE
	return TRUE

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
	return discord_voice().speak_range_tiles(mode)

/// Returns an active radio mob M is carrying or standing next to, or null.
/// When transmitting is TRUE, the radio must be switched on for transmitting;
/// otherwise it must be switched on for receiving.
/// Read-only: checks S.on directly so voice polls never draw or mutate cable power.
/proc/voice_active_radio(mob/M, transmitting = FALSE)
	if(!M || !ishuman(M))
		return null
	for(var/obj/item/weapon/radio/R in M.contents)
		if(transmitting ? (R.transmitter && R.transmitter_on) : (R.receiver && R.receiver_on))
			return R
	var/turf/T = get_turf(M)
	if(T)
		for(var/obj/item/weapon/radio/R in view(2, T))
			if(isturf(R.loc) && (transmitting ? (R.transmitter && R.transmitter_on) : (R.receiver && R.receiver_on)))
				return R
		for(var/obj/structure/radio/S in view(7, T))
			var/powered = (S.powerneeded == 0 || S.on)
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
	var/turf/T = get_turf(M)
	if(T)
		for(var/obj/item/weapon/radio/R in view(2, T))
			if(isturf(R.loc) && R.receiver && R.receiver_on)
				. |= R
		for(var/obj/structure/radio/S in view(7, T))
			if((S.powerneeded == 0 || S.on) && S.receiver && S.receiver_on)
				. |= S

/// Returns url carrying C's launcher voice key (and confirmed age flag) across region transfers,
/// recording a transfer redirect when the shared core supports it.
/proc/civ13_voice_link(client/C, url)
	if(!C || !istext(url) || !length(url))
		return url
#ifdef CORE_HAS_DISCORD_VOICE_V2
	return discord_voice_link(C, url)
#else
	var/datum/discord_voice/V = discord_voice()
	var/key = V ? V.key_of(C) : null
	if(!key)
		return url
	var/sep = findtext(url, "?") ? "&" : "?"
	var/out = "[url][sep]civ13_voice=[key]"
	if(V.of_age && V.of_age[key])
		out += "&civ13_age=1"
	return out
#endif

/datum/discord_voice/civ13
	enable_voice_controls = TRUE
	enable_voice_matrix = TRUE
	/// Cached list of list(mob, voice_id, radio_obj) for active unjammed transmitters.
	var/tmp/list/radio_tx_cache = null
	var/tmp/radio_tx_cache_at = -1000
	var/tmp/radio_tx_in_batch = FALSE

/datum/discord_voice/civ13/can_speak(mob/M)
	return voice_can_speak(M)

/datum/discord_voice/civ13/can_hear(mob/M)
	return voice_can_hear(M)

/datum/discord_voice/civ13/can_hear_storey(mob/listener, mob/speaker)
	if(!storeys_in_use())
		return TRUE
	if(same_storey(listener, speaker))
		return TRUE
	if(!length(loft_pieces))
		return FALSE
	if(abs(storey_of(listener) - storey_of(speaker)) > 1)
		return FALSE
	return !storey_blocks(listener, speaker)

/datum/discord_voice/civ13/team_of(mob/M)
	return voice_team(M)

/datum/discord_voice/civ13/roster_world()
	if(shard_group && shard_group.enabled && istext(shard_group.region) && length(shard_group.region))
		return shard_group.region
	return null

/datum/discord_voice/civ13/holding(client/C, action)
	if(action == "radio_talk")
		return C.action_held("voice_radio")
	if(action == "team_talk")
		return C.action_held("voice_team")
	return C.action_held("voice_talk")

/datum/discord_voice/civ13/wall_muffle(mob/listener, mob/speaker)
	var/turf/TL = get_turf(listener)
	var/turf/TS = get_turf(speaker)
	if(!TL || !TS || TL.z != TS.z)
		return 0
	var/storey = storey_of(listener)
	var/opaque_walls = 0
	for(var/turf/T in getline(TL, TS, TRUE))
		if(T == TS)
			continue
		if(!storey && istype(T, /turf/wall/rockwall))
			return 0
		var/blocked = (!storey && T.opacity) ? TRUE : FALSE
		if(!blocked)
			for(var/obj/O in storey_contents(T, listener))
				if(O.opacity)
					blocked = TRUE
					break
		if(blocked)
			opaque_walls++
			if(opaque_walls > 1)
				return 0
	return DISCORD_VOICE_WALL_MUFFLE

#ifdef CORE_HAS_DISCORD_VOICE_V2
/datum/discord_voice/civ13/prepare_matrix(list/members)
	radio_tx_cache = null
	radio_tx_in_batch = TRUE

/datum/discord_voice/civ13/finish_matrix()
	radio_tx_in_batch = FALSE
#endif

/// Returns speaker_id -> 100 for every voice player transmitting over a radio listener can receive.
/datum/discord_voice/civ13/radio_audible(mob/listener)
	. = list()
	if(!can_hear(listener) || (!clients_by_key && !virtual_by_key))
		return
	var/list/rx_radios = voice_receiving_radios(listener)
	if(!length(rx_radios))
		return
	var/list/unjammed_rx = list()
	for(var/obj/rx in rx_radios)
		if(!radio_jammed(rx))
			unjammed_rx += rx
	if(!length(unjammed_rx))
		return
	if(!radio_tx_cache || (!radio_tx_in_batch && world.time - radio_tx_cache_at >= state_cache))
		radio_tx_cache = list()
		radio_tx_cache_at = world.time
		for(var/key in clients_by_key)
			var/client/SC = clients_by_key[key]
			if(!SC || !eligible(SC) || !can_speak(SC.mob))
				continue
			var/sid = voice_id(SC)
			if(!sid)
				continue
			var/obj/origin = voice_active_radio(SC.mob, TRUE)
			if(!origin || radio_jammed(origin))
				continue
			radio_tx_cache[++radio_tx_cache.len] = list(SC.mob, sid, origin)
		for(var/vkey in virtual_by_key)
			if(!virtual_eligible(vkey))
				continue
			var/list/ventry = virtual_by_key[vkey]
			var/mob/SM = ventry["mob"]
			if(!SM || !can_speak(SM))
				continue
			var/vsid = virtual_voice_id(vkey)
			if(!vsid)
				continue
			var/obj/vorigin = voice_active_radio(SM, TRUE)
			if(!vorigin || radio_jammed(vorigin))
				continue
			radio_tx_cache[++radio_tx_cache.len] = list(SM, vsid, vorigin)
	for(var/list/tx in radio_tx_cache)
		var/mob/SM = tx[1]
		if(!SM || SM == listener)
			continue
		var/obj/origin = tx[3]
		if(!origin || QDELETED(origin))
			continue
		for(var/obj/dest in unjammed_rx)
			if(dest:check_freq(origin) && !radio_band_blocked(origin, dest))
				.[tx[2]] = 100
				break

/datum/discord_voice/civ13/radio_state(mob/M, list/answer)
	var/obj/active_radio = voice_active_radio(M, FALSE)
	if(!active_radio)
		active_radio = voice_active_radio(M, TRUE)
	if(active_radio)
		answer["radio_freq"] = radio_freq_text(radio_set_freq(active_radio))

/datum/discord_voice/civ13/post(body)
	return discord_bot_post(roster_url, body)

// Config is read before each roster, so a reloaded or withdrawn address holds at once.
// Uses discord_bot_address()/discord_bot_key() so both classic webhook servers and
// playable Persistence regions (DISCORD_BOT_ADDRESS/DISCORD_BOT_KEY) work while still
// honoring WEBHOOK_CAN_FIRE.
/datum/discord_voice/civ13/proc/read_config()
	return configure(discord_bot_address(), discord_bot_key(), config?.voice_token_url)

/datum/discord_voice/civ13/attach(client/C, key, age_confirmed = FALSE)
	. = ..()
	if (.)
		radio_tx_cache = null
		read_config()
		player_activity.feature_used(C, "voice")

/datum/discord_voice/civ13/detach(client/C)
	radio_tx_cache = null
	return ..()

/datum/discord_voice/civ13/forget(key)
	radio_tx_cache = null
	return ..()

/datum/discord_voice/civ13/attach_mob(mob/M, account_ckey, key, age_confirmed = FALSE)
	. = ..()
	if (.)
		radio_tx_cache = null
		read_config()

/datum/discord_voice/civ13/detach_mob(mob/M)
	radio_tx_cache = null
	return ..()

/datum/discord_voice/civ13/roster_tick()
	set waitfor = FALSE
	read_config()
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
