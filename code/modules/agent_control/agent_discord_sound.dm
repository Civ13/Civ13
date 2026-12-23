// What a character played from Discord hears. The page plays the game's own sound files
// (tools/discord_activity/public/sound.js), so the frames only name them. A sound is told once and
// soon forgotten; what plays on and on, rain and the hum of a place, is told as long as it lasts.

#define DISCORD_SOUNDS 24 // kept for a page to fetch
#define DISCORD_SOUND_AGE 15 // deciseconds after which a sound is no longer news

/datum/agent_character/discord
	var/list/heard = list() // list(serial, world.time, what the page is told)
	var/list/loops = list() // "channel" -> list(file, volume)

/// Returns everybody a sound may reach: player_list, and the bodies played from Discord, which have no client.
/proc/sound_listeners()
	RETURN_TYPE(/list)
	. = player_list
	for (var/mob/M in agent_characters)
		if (discord_play_session(M))
			. = . | M // a new list: player_list itself stays as it is

/// Keeps one sound for the page: list(file, volume, tiles to the right, tiles up, tiles it stays full for, pitch).
/datum/agent_character/discord/proc/hear_file(sound/S)
	var/file = "[S.file]"
	if (!length(file))
		return
	// The game gives a pitch as a rate in Hz or as a multiple.
	var/pitch = !S.frequency ? 1 : S.frequency > 100 ? round(S.frequency / 44100, 0.01) : round(S.frequency, 0.01)
	heard += list(list(++serial, world.time, list(file, round(S.volume), S.x, S.z, S.y ? S.falloff : 0, pitch)))
	if (heard.len > DISCORD_SOUNDS)
		heard.Cut(1, 2)

/// Starts, changes or, at volume 0, ends what plays on channel.
/datum/agent_character/discord/proc/hear_loop(channel, file, volume)
	if (file && volume > 0)
		loops["[channel]"] = list("[file]", volume)
	else
		loops -= "[channel]"

/// Plays the ambience of the area the character is in now, as /area/proc/play_ambience does for a client.
/datum/agent_character/discord/proc/hear_area(area/A)
	if (!A || (map?.ambience_area_types && !is_type_in_list(A, map.ambience_area_types)))
		return hear_loop(SOUND_CHANNEL_AMBIENCE)
	var/list/tracks = length(A.ambience) ? A.ambience : map?.ambience
	if (!length(tracks))
		return
	var/list/now = loops["[SOUND_CHANNEL_AMBIENCE]"]
	for (var/track in tracks)
		if (now && now[1] == "[track]")
			return // it already plays
	hear_loop(SOUND_CHANNEL_AMBIENCE, pick(tracks), A.location == AREA_INSIDE ? 8 : 12)

/// Returns the sounds the page has not been told of, without those that are over by now.
/datum/agent_character/discord/proc/sounds_since(told)
	. = list()
	for (var/list/row in heard)
		if (row[1] > told && world.time - row[2] <= DISCORD_SOUND_AGE)
			. += list(row[3])

#undef DISCORD_SOUNDS
#undef DISCORD_SOUND_AGE
