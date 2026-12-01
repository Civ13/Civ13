/mob/new_player
	var/client/my_client // Need to keep track of this ourselves, since by the time Logout() is called the client has already been nulled

/mob/new_player/Login()
	if (client && player_help_service)
		player_help_service.bind_body(client, src)
	winset(src, null, "mainwindow.title='[customserver_name()]'")//For displaying the server name.
	update_Login_details()	//handles setting lastKnownIP and computer_id for use by the ban systems as well as checking for multikeying
	if(client)
		client.character_slot_restore() // the character slot this account plays (character_slots.dm)
	if(region_home_reclaim_ok(src) && map_storage.reclaim_saved_player(src))
		return
	
	/* if our client was deleted (for example if we're banned), don't show the MOTD */
	if (join_motd)
		spawn (10)
			if (src && src.client)
				to_chat(src, "<div class='info'>Game ID: <span style='color:#ff3737'><b>[game_id ? game_id : "Unknown"]</b></span></div>")
				see_personalized_MOTD()

	if (!mind)
		mind = new /datum/mind(key)
		mind.active = TRUE
		mind.current = src

	loc = null

	// Safe handling for adding lobby image
	if (client && lobby_image)
		show_lobby_image()
	else if (lobby_image)
		// Fallback if client is not ready yet
		spawn(3)
			if (src && src.client && lobby_image)
				show_lobby_image()

	my_client = client
	sight |= SEE_TURFS
	player_list |= src
	#ifdef OPENDREAM
	src.client?.load_pregame()
	#endif
	new_player_panel()

	if (client)
		client.fit_viewport_soon()

	spawn (1)
		if (client)
			client.playtitlemusic()

	spawn while(client)
		sleep(35)
		updateTimeToStart()

/// Updates the lobby display of the time until the round starts.
/mob/new_player/proc/updateTimeToStart()
	if(!client)
		return
//	if(!client.pigReady)
//		return
	client << output(list2params(list("#timestart", "[ticker?.pregame_timeleft]")), "outputwindow.browser:change")
