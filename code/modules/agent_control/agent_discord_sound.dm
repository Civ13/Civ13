// What a character played from Discord hears. The page plays the game's own sound files
// (tools/discord_activity/public/sound.js), so the frames only name them. Sound and loop
// buffering live on the shared core's /datum/discord_watch (discord_activity.dm).

/// Returns everybody a sound may reach: player_list, and the bodies played from Discord, which have no client.
/proc/sound_listeners()
	RETURN_TYPE(/list)
	. = player_list
	for (var/mob/M in agent_characters)
		if (discord_play_session(M))
			. = . | M // a new list: player_list itself stays as it is

/// Keeps one sound for the page: list(file, volume, tiles to the right, tiles up, tiles it stays full for, pitch).
/datum/agent_character/discord/proc/hear_file(sound/S)
	watch?.hear_file(S)

/// Starts, changes or, at volume 0, ends what plays on channel.
/datum/agent_character/discord/proc/hear_loop(channel, file, volume)
	watch?.hear_loop(channel, file, volume)

/// Plays the ambience of the area the character is in now, as /area/proc/play_ambience does for a client.
/datum/agent_character/discord/proc/hear_area(area/A)
	if (!A || (map?.ambience_area_types && !is_type_in_list(A, map.ambience_area_types)))
		return hear_loop(SOUND_CHANNEL_AMBIENCE)
	var/list/tracks = length(A.ambience) ? A.ambience : map?.ambience
	if (!length(tracks))
		return
	var/list/now = watch?.loops?["[SOUND_CHANNEL_AMBIENCE]"]
	for (var/track in tracks)
		if (now && now[1] == "[track]")
			return // it already plays
	hear_loop(SOUND_CHANNEL_AMBIENCE, pick(tracks), A.location == AREA_INSIDE ? 8 : 12)

/// Returns the sounds the page has not been told of, without those that are over by now.
/datum/agent_character/discord/proc/sounds_since(told)
	return watch ? watch.sounds_since(told) : list()
