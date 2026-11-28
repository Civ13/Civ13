/mob/new_player/Logout()
	ready = FALSE

	// see login.dm
	if (my_client)
		my_client.screen -= lobby_image
		my_client.screen -= lobby_image_wide
		gateway_room_clear() // region_gateway_room.dm
		my_client = null

	..()
	if (!spawning)//Here so that if they are spawning and log out, the other procs can play out and they will have a mob to come back to.
		key = null//We null their key before deleting the mob, so they are properly kicked out.
		qdel(src)
	return
