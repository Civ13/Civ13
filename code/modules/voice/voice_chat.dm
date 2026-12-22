// Launcher voice chat, game side (issue #5122 Phase 3, docs/launcher-voice-plan.md).
// The keys, the roster and the launcher's answers are the shared core's
// (core/core/modules/discord/discord_voice.dm); this file says who can talk and
// hear, which team they are on, and holds the talk keys.
//
// The launcher joins with byond://host:port?civ13_voice=<key>. The key is a
// random per-connection secret that only that launcher and this world know.
// The game, not the player, decides who hears whom:
// - Voice identity is the BYOND key, so no Discord login is needed. Every
//   roster POST (voice_roster) lists ckey, voice key and team. CivilizationBot
//   gives each ckey a Discord provisional account (or the player's linked
//   account), hands the launcher its token over HTTPS when it shows the voice
//   key, and answers with the Discord user ID of every ckey.
// - Discord social features (each voice player gets a Discord provisional
//   account) only go to players who meet Discord's minimum age. The launcher
//   (2.18.0 and later) asks the player and, only when they confirm, adds
//   civ13_age=1 to the join link beside civ13_voice. The roster sends "age": 1
//   for those players and omits the field for everyone else; the bot refuses a
//   member without it, so launchers before 2.18.0 (or players who did not
//   confirm) get no voice.
// - The bot keeps one Discord voice lobby per region and one per team, with
//   members set from that roster. Nobody outside it can join either call.
// - In the region call, a player hears only voice players their character can
//   see, louder when closer. The launcher reads that list with the
//   civ13_voice_state topic and sets each participant's volume.
// - In the team call, everyone on the same faction in this region hears the
//   speaker's team-radio key.
// - Talk and team radio are ordinary held keybindings (OOC > Keybindings,
//   default F5 and F6). The launcher reads "talk" and "team_talk" from this
//   answer, so the voice app never watches the keyboard.
// Volume is presentation, not confidentiality: a modified client can still
// play the whole region call. Players can always mute anyone themselves.

// A body that can talk: a living human whose player is conscious.
/// Returns TRUE when mob M can speak over voice chat, meaning a conscious human.
/proc/voice_can_speak(mob/M)
	return ishuman(M) && M.stat == CONSCIOUS

// A body that can hear: any living human, even knocked out (the SDK has no
// muffle, and waking up should not need a round trip).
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

/datum/discord_voice/civ13

/datum/discord_voice/civ13/can_speak(mob/M)
	return voice_can_speak(M)

/datum/discord_voice/civ13/can_hear(mob/M)
	return voice_can_hear(M)

/datum/discord_voice/civ13/team_of(mob/M)
	return voice_team(M)

/datum/discord_voice/civ13/holding(client/C, action)
	return C.action_held(action == "team_talk" ? "voice_team" : "voice_talk")

/datum/discord_voice/civ13/post(body)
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
	return ..()

// The held voice keys. Commands come from held_keybinding_catalog().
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
