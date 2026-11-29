/mob/observer/ghost/Login()
	..()
	if (ghost_image)
		ghost_image.appearance = src
		ghost_image.appearance_flags = RESET_ALPHA
	if (client && client.admin_ghost_hidden && admin_spectate_allowed(client))
		set_admin_hidden(TRUE)
	updateghostimages()
	spirit_update_sight() // spirit_observe.dm
	spirit_login_check() // spirit_wait.dm: a spirit freed while away goes back to the gateway

	if (admin_sight_selected)
		updateghostsight()
