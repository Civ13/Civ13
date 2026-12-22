///handles setting lastKnownIP and computer_id for use by the ban systems as well as checking for multikeying
/mob/proc/update_Login_details()
	//Multikey checks and logging
	lastKnownIP = client.public_address()

	// these two are new and only exist for making admins' lives easier - Kachnov
	lastKnownCID = client.computer_id
	lastKnownCkey = client.ckey


	computer_id = client.computer_id
	if (src && client)
		log_access("Login: [key_name(src)] from [lastKnownIP ? lastKnownIP : "localhost"]-[computer_id] || BYOND v[client.byond_version]")
		if (config.log_access)
			for (var/mob/M in player_list)
				if (M == src)
					continue
				if ( M.key && (M.key != key) )
					var/matches
					if ( lastKnownIP && (M.lastKnownIP == lastKnownIP) )
						matches += "IP ([lastKnownIP])"
					if ( (client.connection != "web") && (M.computer_id == client.computer_id) )
						if (matches)	matches += " and "
						matches += "ID ([client.computer_id])"
						// if one of us is the host, don't show us this warning. Because we're probably testing.
						if (M && M.client && !(M.client.holder && M.client.holder.rights == 65535) && !(client.holder && client.holder.rights == 65535))
							spawn(0) WWalert(src, "You have logged in already with another key this round, please log out of this one NOW or risk being banned!", "Warning!")
/*
				if (matches)
					if (M.client)
						message_admins("<font color='red'><b>Notice: </b></font><span class = 'notice'><A href='?src=\ref[usr];priv_msg=\ref[src]'>[key_name_admin(src)]</A> has the same [matches] as <A href='?src=\ref[usr];priv_msg=\ref[M]'>[key_name_admin(M)]</A>.</span>", TRUE)
						log_access("Notice: [key_name(src)] has the same [matches] as [key_name(M)].")
					else
						message_admins("<font color='red'><b>Notice: </b></font><span class = 'notice'><A href='?src=\ref[usr];priv_msg=\ref[src]'>[key_name_admin(src)]</A> has the same [matches] as [key_name_admin(M)] (no longer logged in). </span>", TRUE)
						log_access("Notice: [key_name(src)] has the same [matches] as [key_name(M)] (no longer logged in).")
*/
/mob/Login()
	if (!client)
		return
	if (player_help_service)
		player_help_service.bind_body(client, src)
	winset(client, null, "mainwindow.title='[customserver_name()]'")
	player_list |= src
	update_Login_details()
	world.update_status()

	update_client_colour(0)
	if (src && client)
		if(client.los_context)
			client.los_context.retire()
		client.images = null				//remove the images such as AIs being unable to see runes
		client.turret_images_shown = null
		client.vehicle_roof_images_shown = null
		client.faction_hud_images_shown = null
		client.login_images_reset()
		if (s_active)
			s_active.close(src)
		client.view = client.default_view()
		client.screen = null				//remove hud items just in case
		if (hud_used)	qdel(hud_used)		//remove the hud objects
		hud_used = new /datum/hud(src)

		next_move = TRUE
		sight |= SEE_SELF
		..()

		if (loc && !isturf(loc))
			client.eye = loc
			client.perspective = EYE_PERSPECTIVE
		else
			client.eye = src
			client.perspective = MOB_PERSPECTIVE

	// What this body shows its client is drawn again for the one that just came (login_images.dm).
	login_images_lost()

	client.apply_action_keybindings()
	// The camera that follows the vessel underfoot, where the map turns it on (naval/sea_view.dm).
	client.camera_align_login()
	// The side view of the land and buildings, for players who have it on (1713/side_view.dm).
	client.side_view_login()
	// Joined or arrived while this level is being saved, or while the world moves (restart_transaction.dm).
	if(persistence_frozen_levels.len || persistence_handover_arrivals) persistence_freeze_notice(client)

	//set macro to normal in case it was overridden.
	winset(client, null, "mainwindow.macro=hotkeymode input.focus=true input.background-color=#D3B5B5")

	client.fit_viewport_soon()
	if(client)
		client.los_dirty = TRUE
		client.reconcile_geometric_los()
