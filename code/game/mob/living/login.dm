
/mob/living/Login()
	var/datum/agent_character/discord/play = agent_characters.len ? agent_characters[src] : null
	if (istype(play)) // the player joined with a character they were playing from Discord
		play.finish("You joined the game with this character.")
	..()
	if(client) client.stoptitlemusic()
	//Mind updates
	mind_initialize()	//updates the mind (or creates and initializes one if one doesn't exist)
	mind.active = TRUE		//indicates that the mind is currently synced with a client
	if(istype(src, /mob/living/human))
		var/mob/living/human/H = src
		H.record_persistence_owner()
		H.note_played_now()
		H.away_worker?.player_back(H) // faction_away_work.dm
	//If they're SSD, remove it so they can wake back up.
//	update_antag_icons(mind)
	return .
