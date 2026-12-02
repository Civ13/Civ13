/* for backend reasons, any songs here should not contain ':' in the title
   only the end of the title should contain :1, or :2, representing the
   relative probability of that song */

/datum/lobby_music_player
	var/song_title = null
	/// format is 'title:probability_multiplier = ogg'
	var/list/songs = list() // see map_metadata.dm


/datum/lobby_music_player/New()
	..()
	choose_song()

/// Picks the next lobby song, shuffling the map's song list and avoiding repeating the last title.
/datum/lobby_music_player/proc/choose_song()

	if (map)
		songs = map.songs.Copy()

	/* for some reason byond is horrible with randomness and overwhelmingly
	 * plays the first few songs in the list. The solution is randomizing the list
	 * - Kachnov */

	var/last_song_title = song_title
	var/list/random_order_songs = shuffle(songs)
	var/default_prob = 0
	if (songs.len > 0)
		default_prob = ceil(100/songs.len)

	for (var/title_mult in random_order_songs)
		var/split_title_mult = splittext(title_mult, ":")
		var/multiplier = (text2num(split_title_mult[2]) || 1)
		if (prob(default_prob * multiplier))
			song_title = title_mult // yes, not title
			break

	// somehow we have no song, pick a random one
	if (!song_title && random_order_songs.len)
		song_title = pick(random_order_songs)

	// don't play the same song as before
	while (random_order_songs.len > 1 && song_title == last_song_title)
		song_title = pick(random_order_songs)

/// Tells client which song is now playing in the lobby.
/datum/lobby_music_player/proc/announce(var/client/client)
	to_chat(client, "<span class = 'notice'><font size = 2>Now playing <b>[splittext(song_title, ":")[1]]</b></font></span>")

/// Returns the current song as a sound, or null when the file is missing.
/datum/lobby_music_player/proc/get_song()
	var/song_path = songs[song_title]
	if (!song_path)
		return null
	var/F = file(song_path)
	if (F)
		return sound(F)
	else
		return null