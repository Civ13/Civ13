// Music that follows how much trouble a survivor is in. Its three pieces are
// made by tools/create_outbreak_music.py: a quiet one now and then while
// nothing is wrong, a tense one while the dead are about, and a fast one while
// they are at one's heels. Each player hears their own, and can turn it off.

/// Two sound channels, so that one piece fades while the next comes in.
#define MUSIC_CHANNEL_ONE 791
#define MUSIC_CHANNEL_TWO 792
#define MUSIC_VOLUME 26
/// Volume gained or lost each second.
#define MUSIC_FADE 5
/// Seconds a piece goes on after the reason for it has gone.
#define MUSIC_LINGER 12
/// Time between two quiet pieces, and how long one lasts.
#define MUSIC_QUIET_BETWEEN rand(6, 14) MINUTES
#define MUSIC_QUIET_LONG (48 SECONDS)

/// What a client hears of the Outbreak music.
/client
	var/tmp/list/outbreak_music = null

/// Returns the piece that suits this person now: "chase", "tense" or null.
/datum/outbreak_survivor/proc/music_wanted(mob/living/human/H)
	if (H.stat != CONSCIOUS)
		return null
	if (panic >= 55 && seen_dead)
		return "chase"
	if (panic >= 15 || seen_dead)
		return "tense"
	return null

/// Moves everybody's music on by a second.
/datum/outbreak/proc/work_music()
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (!istype(H) || !H.survivor || settings.music != "yes" || !C.is_preference_enabled(/datum/client_preference/play_danger_music))
			if (C.outbreak_music)
				outbreak_music_stop(C)
			continue
		outbreak_music_step(C, H.survivor.music_wanted(H))

/// Turns the music for C a second further towards wanted. The state is list(piece, volume, channel, volume of the one before, seconds to linger, world.time of the next quiet piece, world.time this one ends).
/proc/outbreak_music_step(client/C, wanted)
	if (!C.outbreak_music)
		C.outbreak_music = list(null, 0, MUSIC_CHANNEL_ONE, 0, 0, world.time + 2 MINUTES, 0)
	outbreak_music_follow(C.outbreak_music, wanted, C)

/// Works out the next second of music state M, and plays it to C when there is one.
/proc/outbreak_music_follow(list/M, wanted, client/C)
	var/static/list/pieces = list("calm" = "sound/music/outbreak/calm.ogg", "tense" = "sound/music/outbreak/tense.ogg", "chase" = "sound/music/outbreak/chase.ogg")
	if (wanted)
		M[5] = MUSIC_LINGER
	else if (M[5] > 0)
		// It does not stop the moment they are out of sight.
		M[5]--
		wanted = M[1] == "chase" ? "tense" : M[1]
	else if (M[1] == "calm" && world.time < M[7])
		wanted = "calm"
	else if (M[1] != "calm" && world.time > M[6])
		wanted = "calm"
	if (wanted != M[1])
		var/other = M[3] == MUSIC_CHANNEL_ONE ? MUSIC_CHANNEL_TWO : MUSIC_CHANNEL_ONE
		if (M[4] > 0 && C)
			C << sound(null, channel = other)
		M[4] = M[2]
		M[3] = other
		M[1] = wanted
		M[2] = 0
		if (wanted == "calm")
			M[7] = world.time + MUSIC_QUIET_LONG
		M[6] = world.time + MUSIC_QUIET_BETWEEN
		if (wanted)
			M[2] = wanted == "chase" ? MUSIC_VOLUME / 2 : MUSIC_FADE
			if (C)
				C << sound(civ13_sound_file(pieces[wanted]), repeat = wanted != "calm", wait = 0, channel = M[3], volume = M[2])
	else if (wanted && M[2] < MUSIC_VOLUME)
		M[2] = min(MUSIC_VOLUME, M[2] + MUSIC_FADE)
		outbreak_music_volume(C, M[3], M[2])
	if (M[4] > 0)
		M[4] = max(0, M[4] - MUSIC_FADE)
		var/fading = M[3] == MUSIC_CHANNEL_ONE ? MUSIC_CHANNEL_TWO : MUSIC_CHANNEL_ONE
		if (M[4])
			outbreak_music_volume(C, fading, M[4])
		else if (C)
			C << sound(null, channel = fading)

/// Sets the volume of a piece that plays.
/proc/outbreak_music_volume(client/C, channel, volume)
	if (!C)
		return
	var/sound/S = sound(null, channel = channel, volume = volume)
	S.status = SOUND_UPDATE
	C << S

/// Stops the Outbreak music for C.
/proc/outbreak_music_stop(client/C)
	if (!C?.outbreak_music)
		return
	C.outbreak_music = null
	C << sound(null, channel = MUSIC_CHANNEL_ONE)
	C << sound(null, channel = MUSIC_CHANNEL_TWO)

#undef MUSIC_CHANNEL_ONE
#undef MUSIC_CHANNEL_TWO
#undef MUSIC_VOLUME
#undef MUSIC_FADE
#undef MUSIC_LINGER
#undef MUSIC_QUIET_BETWEEN
#undef MUSIC_QUIET_LONG
