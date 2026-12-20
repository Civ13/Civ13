//probably a bit iffy - will hopefully figure out a better solution
/// Returns TRUE when the calling admin has all the rights of other and more, or other is no admin.
/proc/check_if_greater_rights_than(client/other)
	if (usr && usr.client)
		if (usr.client.holder)
			if (!other || !other.holder)
				return TRUE
			if (usr.client.holder.rights != other.holder.rights)
				if ( (usr.client.holder.rights & other.holder.rights) == other.holder.rights )
					return TRUE	//we have all the rights they have and more
		to_chat(usr, "<font color='red'>Error: Cannot proceed. They have more or equal rights to us.</font>")
	return FALSE

/datum/admins/Topic(href, href_list)
	..()

	if (usr.client != owner || !check_rights(0))
		log_admin("[key_name(usr)] tried to use the admin panel without authorization.")
		message_admins("[usr.key] has attempted to override the admin panel!", usr.key)
		return

	// Every admin panel link carries the admin's own token (href_token.dm), so a link
	// from anywhere but this server's own windows cannot act as them.
	if (!CheckAdminHref(href, href_list))
		return

	if (href_list["editrights"])
		if (!check_rights(R_PERMISSIONS))
			message_admins("[key_name_admin(usr)] attempted to edit the admin permissions without sufficient rights.", key_name_admin(usr))
			log_admin("[key_name(usr)] attempted to edit the admin permissions without sufficient rights.")
			return

		var/adm_ckey

		var/task = href_list["editrights"]
		if (task == "add")
			var/new_ckey = ckey(input(usr,"New admin's ckey","Admin ckey", null) as text|null)
			if (!new_ckey)	return
			if (new_ckey in admin_datums)
				to_chat(usr, SPAN_RED("Error: Topic 'editrights': [new_ckey] is already an admin."))
				return
			adm_ckey = new_ckey
			task = "rank"
		else if (task != "show")
			adm_ckey = ckey(href_list["ckey"])
			if (!adm_ckey)
				to_chat(usr, SPAN_RED("Error: Topic 'editrights': No valid ckey"))
				return

		var/datum/admins/D = admin_datums[adm_ckey]

		if (task == "remove")
			if (WWinput(usr, "Are you sure you want to remove [adm_ckey]?", "Remove Admin", "Yes", list("Yes","No")) == "Yes")
				if (!D && divine_god_role_has(adm_ckey)) // divine_god_role.dm: plays a god, holds no staff rights
					divine_god_role_remove(adm_ckey)
					var/client/G = directory[adm_ckey]
					if (G)
						G.divine_god_role_verbs()
					message_admins("[key_name_admin(usr)] removed [adm_ckey] from the God role.", key_name_admin(usr))
					log_admin("[key_name(usr)] removed [adm_ckey] from the God role.")
					log_admin_rank_modification(adm_ckey, "Removed")
					edit_admin_permissions()
					return
				if (!D)	return
				admin_datums -= adm_ckey
				D.disassociate()

				message_admins("[key_name_admin(usr)] removed [adm_ckey] from the admins list.", key_name_admin(usr))
				log_admin("[key_name(usr)] removed [adm_ckey] from the admins list.")
				log_admin_rank_modification(adm_ckey, "Removed")

		else if (task == "rank")

			var/new_rank
			if (admin_ranks.len)
				new_rank = input("Please select a rank", "New rank", null, null) as null|anything in (admin_ranks|"*New Rank*")
			else
				new_rank = input("Please select a rank", "New rank", null, null) as null|anything in list("Host","Sergeant", "Trial Sergeant", "Mentor","*New Rank*")

	/*		var/rights = FALSE
			if (D)
				rights = D.rights */

			switch(new_rank)
				if (null,"") return
				if ("*New Rank*")
					new_rank = input("Please input a new rank", "New custom rank", null, null) as null|text

					if (!new_rank)
						to_chat(usr, SPAN_RED("Error: Topic 'editrights': Invalid rank!"))
						return
			/*
			if (D)
				D.disassociate()								//remove adminverbs and unlink from client
				D.rank = new_rank								//update the rank
				D.rights = rights								//update the rights based on admin_ranks (default: FALSE)
			else
				*/

			if (new_rank == DIVINE_GOD_RANK) // divine_god_role.dm: a god player holds no staff rights
				admin_datums -= adm_ckey
				divine_god_role_add(adm_ckey)
				var/client/G = directory[adm_ckey]
				if (G)
					if (G.holder)
						G.holder.disassociate()
					G.deadmin_holder = null
					G.divine_god_role_verbs()
					to_chat(G, "<b>[key_name_admin(usr)] made you a god player. Divine Patron and Divine Sight are in your Admin tab once staff give you a god.</b>")
			else
				divine_god_role_remove(adm_ckey)
				if (directory.Find(adm_ckey)) // they don't need to be online
					var/client/C = directory[adm_ckey]						//find the client with the specified ckey (if they are logged in)
					if (C.holder)
						C.holder.disassociate()

					D = new /datum/admins(new_rank, FALSE, adm_ckey) // initial rights must be FALSE or their rights do not change!
					D.associate(C)											//link up with the client and add verbs

					to_chat(C, "<b>[key_name_admin(usr)] has set your admin rank to: [new_rank].</b>")

			message_admins("[key_name_admin(usr)] edited the admin rank of [adm_ckey] to [new_rank].", key_name_admin(usr))
			log_admin("[key_name(usr)] edited the admin rank of [adm_ckey] to [new_rank].")
			log_admin_rank_modification(adm_ckey, "Removed")
			log_admin_rank_modification(adm_ckey, new_rank)
		//	load_admins(1)

		else if (task == "permissions")
			if (!D)	return
			var/list/permissionlist = list()
			for (var/i=1, i<=R_MAXPERMISSION, i<<=1)		//that <<= is shorthand for i = i << 1. Which is a left bitshift
				permissionlist[rights2text(i)] = i
			var/new_permission = input("Select a permission to turn on/off", "Permission toggle", null, null) as null|anything in permissionlist
			if (!new_permission)	return
			D.rights ^= permissionlist[new_permission]

			var/client/C = directory[adm_ckey]
			to_chat(C, "[key_name_admin(usr)] has toggled your permission: [new_permission].")
			message_admins("[key_name_admin(usr)] toggled the [new_permission] permission of [adm_ckey]", key_name_admin(usr))
			log_admin("[key_name(usr)] toggled the [new_permission] permission of [adm_ckey]")
			log_admin_permission_modification(adm_ckey, permissionlist[new_permission])

		edit_admin_permissions()

	else if (href_list["delay_round_end"])
		if (!check_rights(R_SERVER))	return

		ticker.delay_end = !ticker.delay_end
		log_admin("[key_name(usr)] [ticker.delay_end ? "delayed the round end" : "has made the round end normally"].")
		message_admins(SPAN_NOTICE("[key_name(usr)] [ticker.delay_end ? "delayed the round end" : "has made the round end normally"]."), key_name(usr))
		href_list["secretsadmin"] = "check_antagonist"
	else if (href_list["grant_staff_form"])
		if (!check_rights(R_ADMIN) || !check_rights(R_SPAWN))
			return
		var/mob/living/human/H = locate(href_list["mob"])
		if (!ishuman(H) || QDELETED(H) || !H.client || H.client.mob != H || H.heteromorph_id)
			return
		// Use the audited grant path, including the current target and world
		// checks. Colour selection and replacement stay in the patron menu.
		var/datum/heteromorph/K = heteromorph_kind("dragonoid")
		var/problem = H.heteromorph_grant(K, null, usr.ckey)
		if (problem)
			to_chat(usr, SPAN_WARNING(problem))
			return
		to_chat(usr, SPAN_NOTICE("[H.real_name] is now a [K.name]."))
		if (H != usr)
			to_chat(H, SPAN_NOTICE("<i>You remember what you truly are.</i>"))

	else if (href_list["simplemake"])

		if (!check_rights(R_SPAWN))	return

		var/mob/M = locate(href_list["mob"])
		var/M_area = get_area(M)
		if (!istype(M))
			to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob"))
			return

		var/orig_client = M.client
		var/delmob = FALSE
		if (href_list["simplemake"] != "gorilla" && href_list["simplemake"] != "werewolf" && href_list["simplemake"] != "default" && href_list["simplemake"] != "orc"&& href_list["simplemake"] != "lizard" && href_list["simplemake"] != "ant" && href_list["simplemake"] != "crab" && href_list["simplemake"] != "wolfman")
			switch(WWinput(usr, "Delete old mob?", "Delete Mob", "Yes", list("Yes","No","Cancel")))
				if ("Cancel")	return
				if ("Yes")		delmob = TRUE

		log_admin("[key_name(usr)] has used rudimentary transformation on [key_name(M)]. Transforming to [href_list["simplemake"]]; deletemob=[delmob]")
		message_admins(SPAN_NOTICE("[key_name_admin(usr)] has used rudimentary transformation on [key_name_admin(M)]. Transforming to [href_list["simplemake"]]; deletemob=[delmob]"), key_name_admin(usr))

		var/usr_client = usr.client

		var/mob/New = null
		switch(href_list["simplemake"])
			if ("observer")			M.change_mob_type( /mob/observer/ghost , null, null, delmob )
			if ("human")			New = M.change_mob_type( /mob/living/human , null, null, FALSE, href_list["species"])
			if ("monkey")			M.change_mob_type( /mob/living/simple_animal/monkey , null, null, delmob )
			if ("cat")				M.change_mob_type( /mob/living/simple_animal/pet/cat , null, null, delmob )
			if ("parrot")			M.change_mob_type( /mob/living/simple_animal/parrot , null, null, delmob )
			if ("chicken")			M.change_mob_type( /mob/living/simple_animal/chicken , null, null, delmob )
			if ("turkey")			M.change_mob_type( /mob/living/simple_animal/turkey_m , null, null, delmob )
			if ("cow")			M.change_mob_type( /mob/living/simple_animal/cattle/cow , null, null, delmob )
			if ("bull")			M.change_mob_type( /mob/living/simple_animal/cattle/bull , null, null, delmob )
			if ("mouse")			M.change_mob_type( /mob/living/simple_animal/mouse , null, null, delmob )
			if ("bear")			M.change_mob_type( /mob/living/simple_animal/hostile/bear , null, null, delmob )
			if ("velociraptor")			M.change_mob_type( /mob/living/simple_animal/hostile/dinosaur/velociraptor , null, null, delmob )
			if ("default")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.orc = 0
					HM.ant= 0
					HM.lizard = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 0
					HM.body_build = get_body_build(M.gender,"Default")
					HM.update_hair()
					HM.change_facial_hair()
					HM.force_update_limbs()
					HM.update_body()
					HM.update_hair()
			if ("gorilla")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.gorillaman = 1
					HM.werewolf = 0
					HM.orc = 0
					HM.ant= 0
					HM.lizard = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 0
			if ("werewolf")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.werewolf = 1
					HM.gorillaman = 0
					HM.orc = 0
					HM.ant= 0
					HM.lizard = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 0
			if ("orc")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.orc = 1
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.ant= 0
					HM.lizard = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 0
			if ("ant")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.ant = 1
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.orc = 0
					HM.lizard = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 0
			if ("lizard")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.lizard = 1
					HM.ant = 0
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.orc = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 0
			if ("crab")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.lizard = 0
					HM.ant = 0
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.orc = 0
					HM.wolfman = 0
					HM.crab = 1
					HM.goblin = 0
					HM.droid = 0
			if ("wolfman")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.lizard = 0
					HM.ant = 0
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.orc = 0
					HM.wolfman = 1
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 0
			if ("goblin")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.lizard = 0
					HM.ant = 0
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.orc = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 1
					HM.droid = 0
			if ("droid")
				var/mob/living/human/HM = M
				if (!ishuman(M))
					to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
					return
				else
					HM.lizard = 0
					HM.ant = 0
					HM.gorillaman = 0
					HM.werewolf = 0
					HM.orc = 0
					HM.wolfman = 0
					HM.crab = 0
					HM.goblin = 0
					HM.droid = 1
		if (New)
			if (New.type == /mob/living/human)
				var/mob/living/human/H = New
				var/H_oloc = H.loc
				var/H_jobloc = null
				H.loc = H_oloc
				if (H.client)
					H.client.eye = H_oloc
					H.client.perspective = EYE_PERSPECTIVE
				if ((input(usr_client, "Assign [H] a new job?") in list("Yes", "No")) == "Yes")

					var/list/job_master_occupation_names = list()
					for (var/datum/job/J in job_master.occupations)
						if (J.title)
							if (job2mobtype(J.title) == /mob/living/human)
								job_master_occupation_names[J.title] = J

					var/datum/job/J = input(usr_client, "Which job?") in (list("Cancel") | job_master_occupation_names)

					if (J != "Cancel")
						job_master.EquipRank(H, J)
						H.original_job = job_master_occupation_names[J]
						H_jobloc = H.loc
						H.loc = H_oloc
						var/msg = "[key_name(usr)] assigned the new mob [H] the job '[J]'."
						message_admins(msg, key_name(usr))
						log_admin(msg)
						spawn (0.1)
							H.loc = null // fixes a bug where H is relocated even after we set H.loc = null
							if (H.client)
								H.client.eye = H_oloc
								H.client.perspective = EYE_PERSPECTIVE
							var/send2spawn = (M_area && istype(M_area, /area/caribbean/admin)) ? "No" : input(usr_client, "Send [H] to their spawnpoint?") in list("Yes", "No")
							switch (send2spawn)
								if ("Yes")
									H.loc = H_jobloc
								if ("No")
									H.loc = H_oloc

							if (H.client)
								H.client.eye = H
								H.client.perspective = MOB_PERSPECTIVE

							var/client/client = (H.client ? H.client : orig_client)

							if (client)
								switch (H.original_job.default_language)
									if ("German")
										H.name = H.species.get_random_german_name(H.gender)
										H.real_name = H.name
									if ("Russian")
										H.name = H.species.get_random_russian_name(H.gender)
										H.real_name = H.name
									if ("Chechen")
										H.name = H.species.get_random_chechen_name(H.gender)
										H.real_name = H.name
									if ("Finnish")
										H.name = H.species.get_random_finnish_name(H.gender)
										H.real_name = H.name
									if ("Ukrainian")
										H.name = H.species.get_random_ukrainian_name(H.gender)
										H.real_name = H.name
									if ("Japanese")
										H.name = H.species.get_random_japanese_name(H.gender)
										H.real_name = H.name
									if ("Chinese")
										H.name = H.species.get_random_chinese_name(H.gender)
										H.real_name = H.name
									if ("Korean")
										H.name = H.species.get_random_korean_name(H.gender)
										H.real_name = H.name
									if ("Vietnamese")
										H.name = H.species.get_random_vietnamese_name(H.gender)
										H.real_name = H.name
									if ("French")
										H.name = H.species.get_random_french_name(H.gender)
										H.real_name = H.name
									if ("Spanish")
										H.name = H.species.get_random_spanish_name(H.gender)
										H.real_name = H.name
									if ("Filipino")
										H.name = H.species.get_random_filipino_name(H.gender)
										H.real_name = H.name
									if ("English")
										H.name = H.species.get_random_name(H.gender)
										H.real_name = H.name
				else
					H.loc = H_oloc
					if (H.client)
						H.client.eye = H
						H.client.perspective = MOB_PERSPECTIVE

				var/client/client = (H.client ? H.client : orig_client)
				if (client.mob && istype(client.mob, /mob/observer/ghost))
					var/mob/observer/ghost/G = client.mob
					G.reenter_corpse()
	else if (href_list["warn"])
		usr.client.warn(href_list["warn"])

	else if (href_list["panel_ban"])
		var/mob/target = locate(href_list["panel_ban"])
		usr.client.quickBan_from_panel(target, href_list["ban_account"])

	else if (href_list["boot2"])
		var/client/kick_actor = usr.client
		if (!check_rights(R_MOD | R_ADMIN))
			return
		var/mob/M = locate(href_list["boot2"])
		if (!ismob(M) || !M.client)
			return
		var/client/kick_target = M.client
		if (kick_target.mob != M || !check_if_greater_rights_than(kick_target))
			return
		var/reason = sanitize(input(usr, "Please enter reason"))
		// The prompt sleeps. Do not act on a new client, a new holder, or stale rights.
		if (!kick_actor || usr?.client != kick_actor || owner != kick_actor || kick_actor.holder != src || !check_rights(R_MOD | R_ADMIN))
			return
		if (QDELETED(M) || !kick_target || M.client != kick_target || kick_target.mob != M || !check_if_greater_rights_than(kick_target))
			return
		if (!reason)
			to_chat(M, "<span class = 'userdanger'>You have been kicked from the server.</span>")
		else
			to_chat(M, "<span class = 'userdanger'>You have been kicked from the server. ([reason])</span>")
		log_admin("[key_name(usr)] booted [key_name(M)].")
		message_admins(SPAN_NOTICE("[key_name_admin(usr)] booted [key_name_admin(M)]."), key_name_admin(usr))
		qdel(kick_target)

	else if (href_list["mute"])
		if (!check_rights(R_MOD,0) && !check_rights(R_ADMIN))  return

		var/mob/M = locate(href_list["mute"])
		if (!ismob(M))	return
		if (!M.client)	return

		var/mute_type = href_list["mute_type"]
		if (istext(mute_type))	mute_type = text2num(mute_type)
		if (!isnum(mute_type))	return

		cmd_admin_mute(M, mute_type)


	else if (href_list["forcespeech"])
		if (!check_rights(R_FUN))	return

		var/mob/M = locate(href_list["forcespeech"])
		if (!ismob(M))
			to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob"))

		var/speech = input("What will [key_name(M)] say?.", "Force speech", "")// Don't need to sanitize, since it does that in say(), we also trust our admins.
		if (!speech)	return
		if (M)
			M.say(speech)
			speech = sanitize(speech) // Nah, we don't trust them
			log_admin("[key_name(usr)] forced [key_name(M)] to say: [speech]")
			message_admins(SPAN_NOTICE("[key_name_admin(usr)] forced [key_name_admin(M)] to say: [speech]"), key_name_admin(usr))

	else if (href_list["revive"])
		if (!check_rights(R_REJUVINATE))	return

		var/mob/living/L = locate(href_list["revive"])
		if (!istype(L))
			to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living"))
			return

		if (config.allow_admin_rev)
			L.revive(TRUE)
			message_admins(SPAN_RED("[key_name_admin(usr)] healed / revived [key_name_admin(L)]!"), key_name_admin(usr))
			log_admin("[key_name(usr)] healed / revived [key_name(L)]")
		else
			to_chat(usr, SPAN_WARNING("Admin Rejuvinates have been disabled."))

	else if (href_list["adminplayeropts"])
		var/mob/M = locate(href_list["adminplayeropts"])
		show_player_panel(M)

	else if (href_list["player_list"])
		player_panel_new()

	else if (href_list["adminplayerobservejump"])
		if (!check_rights(R_MENTOR|R_MOD|R_ADMIN))	return

		var/mob/M = locate(href_list["adminplayerobservejump"])

		var/client/C = usr.client
		if (!isghost(usr))	C.admin_ghost()
		sleep(2)
		C.jumptomob(M)
/*
	else if (href_list["check_antagonist"])
		check_antagonists()*/

	else if (href_list["adminplayerobservecoodjump"])
		if (!check_rights(R_ADMIN|R_MOD))	return

		var/x = text2num(href_list["X"])
		var/y = text2num(href_list["Y"])
		var/z = text2num(href_list["Z"])

		var/client/C = usr.client
		if (!isghost(usr))	C.admin_ghost()
		sleep(2)
		C.jumptocoord(x,y,z)

	else if (href_list["adminchecklaws"])
		output_ai_laws()

	else if (href_list["adminmoreinfo"])
		var/mob/M = locate(href_list["adminmoreinfo"])
		if (!ismob(M))
			to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob"))
			return

		var/location_description = ""
		var/special_role_description = ""
		var/health_description = ""
		var/gender_description = ""
		var/turf/T = get_turf(M)

		//Location
		if (isturf(T))
			if (isarea(T.loc))
				location_description = "([M.loc == T ? "at coordinates " : "in [M.loc] at coordinates "] [T.x], [T.y], [T.z] in area <b>[T.loc]</b>)"
			else
				location_description = "([M.loc == T ? "at coordinates " : "in [M.loc] at coordinates "] [T.x], [T.y], [T.z])"

		//Job + antagonist
		if (M.mind)
			special_role_description = "Role: <b>[M.mind.assigned_role]</b>; Antagonist: <font color='red'><b>[M.mind.special_role]</b></font>; Has been rev: [(M.mind.has_been_rev)?"Yes":"No"]"
		else
			special_role_description = "Role: <i>Mind datum missing</i> Antagonist: <i>Mind datum missing</i>; Has been rev: <i>Mind datum missing</i>;"

		//Health
		if (isliving(M))
			var/mob/living/L = M
			var/status
			switch (M.stat)
				if (0) status = "Alive"
				if (1) status = "<font color='orange'><b>Unconscious</b></font>"
				if (2) status = "<font color='red'><b>Dead</b></font>"
			health_description = "Status = [status]"
			health_description += "<BR>Oxy: [L.getOxyLoss()] - Tox: [L.getToxLoss()] - Fire: [L.getBurnLoss()] - Brute: [L.getBruteLoss()] - Clone: [L.getCloneLoss()] - Brain: [L.getBrainLoss()]"
		else
			health_description = "This mob type has no health to speak of."

		//Gender
		switch(M.gender)
			if (MALE,FEMALE)	gender_description = "[M.gender]"
			else			gender_description = "<font color='red'><b>[M.gender]</b></font>"

		to_chat(owner, "<b>Info about [M.name]:</b> ")
		to_chat(owner, "Mob type = [M.type]; Gender = [gender_description] Damage = [health_description]")
		to_chat(owner, "Name = <b>[M.name]</b>; Real_name = [M.real_name]; Mind_name = [M.mind?"[M.mind.name]":""]; Key = <b>[M.key]</b>;")
		to_chat(owner, "Location = [location_description];")
		to_chat(owner, "[special_role_description]")
		if (check_rights(R_ADMIN, FALSE) && karma_mob_ckey(M))
			to_chat(owner, "Karma (hidden):[karma_staff_badge(karma_mob_ckey(M))]")
		to_chat(owner, "(<a href='?src=\ref[usr];priv_msg=\ref[M]'>PM</a>) (<A HREF='?src=\ref[src];adminplayeropts=\ref[M]'>PP</A>) (<A HREF='?_src_=vars;Vars=\ref[M]'>VV</A>) (<A HREF='?src=\ref[src];subtlemessage=\ref[M]'>SM</A>) ([admin_jump_link(M, src)]) (<A HREF='?src=\ref[src];secretsadmin=check_antagonist'>CA</A>)")

	else if (href_list["adminspawncookie"]) // Why the fuck do we even need it?
		if (!check_rights(R_ADMIN|R_FUN))	return

		var/mob/living/human/H = locate(href_list["adminspawncookie"])
		if (!ishuman(H))
			to_chat(usr, SPAN_WARNING("This can only be used on instances of type /mob/living/human"))
			return

		H.equip_to_slot_or_del( new /obj/item/weapon/reagent_containers/food/snacks/cookie(H), slot_l_hand )
		if (!(istype(H.l_hand,/obj/item/weapon/reagent_containers/food/snacks/cookie)))
			H.equip_to_slot_or_del( new /obj/item/weapon/reagent_containers/food/snacks/cookie(H), slot_r_hand )
			if (!(istype(H.r_hand,/obj/item/weapon/reagent_containers/food/snacks/cookie)))
				log_admin("[key_name(H)] has their hands full, so they did not receive their cookie, spawned by [key_name(owner)].")
				message_admins("[key_name(H)] has their hands full, so they did not receive their cookie, spawned by [key_name(owner)].", key_name(owner))
				return
			else
				H.update_inv_r_hand() //To ensure the icon appears in the HUD
		else
			H.update_inv_l_hand()
		log_admin("[key_name(H)] got their cookie, spawned by [key_name(owner)]")
		message_admins("[key_name(H)] got their cookie, spawned by [key_name(owner)]", key_name(owner))

		to_chat(H, SPAN_NOTICE("Your prayers have been answered!! You received the <b>best cookie</b>!</span>"))

	else if (href_list["jumpto"])
		if (!check_rights(R_ADMIN))	return

		var/mob/M = locate(href_list["jumpto"])
		usr.client.jumptomob(M)

	else if (href_list["getmob"])
		if (!check_rights(R_ADMIN))	return

		if (WWinput(usr, "Confirm?", "Message", "Yes", list("Yes", "No")) != "Yes")	return
		if (usr && usr.client)
			var/mob/M = locate(href_list["getmob"])
			if (usr && usr.client)
				usr.client.Getmob(M)

	else if (href_list["sendmob"])
		if (!check_rights(R_ADMIN))	return

		var/mob/M = locate(href_list["sendmob"])
		usr.client.sendmob(M)

	else if (href_list["narrateto"])
		if (!check_rights(R_ADMIN))	return

		var/mob/M = locate(href_list["narrateto"])
		usr.client.cmd_admin_direct_narrate(M)

	else if (href_list["subtlemessage"])
		if (!check_rights(R_MOD,0) && !check_rights(R_ADMIN))  return

		var/mob/M = locate(href_list["subtlemessage"])
		usr.client.cmd_admin_subtle_message(M)

	else if (href_list["divine_reply"])
		if (!check_rights(R_ADMIN))
			return
		var/mob/M = locate(href_list["divine_reply"])
		if (ismob(M))
			usr.client.divine_answer_prayer(M)

	else if (href_list["divine_invite"])
		if (!check_rights(R_ADMIN))
			return
		var/mob/M = locate(href_list["divine_invite"])
		if (ismob(M))
			usr.client.divine_invite_follower(M)

	else if (href_list["create_object"])
		if (!check_rights(R_SPAWN))	return
		return create_object(usr)

	else if (href_list["quick_create_object"])
		if (!check_rights(R_SPAWN))	return
		return quick_create_object(usr)

	else if (href_list["create_turf"])
		if (!check_rights(R_SPAWN))	return
		return create_turf(usr)

	else if (href_list["create_mob"])
		if (!check_rights(R_SPAWN))	return
		return create_mob(usr)

	else if (href_list["debug_global"])
		if (!check_rights(R_DEBUG))	return
		var/client/C = isclient(usr) ? usr : usr.client
		var/somevar = href_list["var_name"]
		if (!somevar)
			somevar = input(usr, "Debug what global variable?") as text
		if (global.vars:Find(somevar)) // prevents runtimes
			var/thing = global.vars[somevar]
			if (isdatum(thing) || isclient(thing))
				C.debug_variables(thing)
			else if (!islist(thing))
				to_chat(usr, "[somevar] = [thing]")
			else
				var/list/L = thing
				if (!L.len)
					to_chat(usr, "[somevar] is an empty list")
				else if (list_is_assoc(L))
					to_chat(usr, "[somevar] is an <b>ASSOCIATIVE</b> list")
					for (var/i in TRUE to L.len)
						to_chat(usr, "element [i]: [thing[i]] = [thing[thing[i]]]")
				else
					to_chat(usr, "[thing] is a list")
					for (var/i in TRUE to L.len)
						to_chat(usr, "element [i]: [thing[i]]")

	else if (href_list["modify_global"])
		if (!check_rights(R_DEBUG))	return
		var/somevar = href_list["var_name"]
		if (!somevar)
			somevar = input(usr, "Modify what global variable?") as text
		if (global.vars:Find(somevar)) // prevents runtimes
			var/thing = global.vars[somevar]
			if (isdatum(thing) || isclient(thing) || islist(thing))
				to_chat(usr, "[somevar] is a datum, client, or list. You can't edit it here. For datums & clients, use the 'View/Debug a global' to edit their variables.")
				return
			else
				var/changeto = input(usr, "Change this global variable to what type?") in list("Empty List", "Text", "Num", "Cancel")
				switch (lowertext(changeto))
					if ("empty list")
						global.vars[somevar] = list()
					if ("text")
						global.vars[somevar] = input(usr, "What text?") as text
					if ("num")
						global.vars[somevar] = input(usr, "What num?") as num
					else
						return
				log_admin("[key_name(usr)] set global [somevar] to [global.vars[somevar]]")

	else if (href_list["modify_world_var"])
		if (!check_rights(R_DEBUG))	return
		var/somevar = href_list["var_name"]
		if (!somevar)
			somevar = input(usr, "Modify what world variable?") as text
		if (new_z_dimension_variable(somevar))
			to_chat(usr, "World dimensions cannot be edited directly. Use the reviewed level allocator; existing saves are never shrunk to meet a budget.")
			return
		if (world.vars.Find(somevar)) // prevents runtimes
			var/thing = world.vars[somevar]
			if (isdatum(thing) || isclient(thing) || islist(thing))
				to_chat(usr, "[somevar] is a datum, client, or list. You can't edit it here. For datums & clients, use the 'View/Debug a global' to edit their variables.")
				return
			else
				to_chat(usr,  "[somevar] is [thing]")
				// this is somehow broken
				var/changeto = input(usr, "Change this world variable to what type?") in list("Empty List", "Text", "Num", "Cancel")
				switch (lowertext(changeto))
					if ("empty list")
						world.vars[somevar] = list()
					if ("text")
						world.vars[somevar] = input(usr, "What text?") as text
					if ("num")
						world.vars[somevar] = input(usr, "What num?") as num
					else
						return
				log_admin("[key_name(usr)] set world.[somevar] to [world.vars[somevar]]")

	else if (href_list["var_browser"])
		var_browser_show(href_list["var_browser"] == "world")

	else if (href_list["var_browser_view"])
		var_browser_view(href_list["var_browser_view"] == "world", href_list["var_name"])

	else if (href_list["gp_proc_target"])
		usr.client.game_panel_proc_target()

	else if (href_list["gp_debug_menu"])
		usr.client.proc_browser_debug_menu()

	else if (href_list["gp_global_procs"])
		usr.client.proc_browser_global()

	else if (href_list["object_list"])			//this is the laggiest thing ever
		if (!check_rights(R_SPAWN))	return

		if (!config.allow_admin_spawning)
			to_chat(usr, SPAN_WARNING("Spawning of items is not allowed."))
			return

		var/atom/loc = usr.loc

		var/dirty_paths
		if (istext(href_list["object_list"]))
			dirty_paths = list(href_list["object_list"])
		else if (istype(href_list["object_list"], /list))
			dirty_paths = href_list["object_list"]

		var/paths = list()

		for (var/dirty_path in dirty_paths)
			var/path = text2path(dirty_path)
			if (!path)
				continue
			paths += path

		if (!paths)
			WWalert(usr, "The path list you sent is empty", "Error")
			return
		if (length(paths) > 5)
			WWalert(usr, "Select fewer object types, (max 5)", "Error")
			return

		var/list/offset = splittext(href_list["offset"],",")
		var/number = dd_range(1, 100, text2num(href_list["object_count"]))
		var/X = offset.len > 0 ? text2num(offset[1]) : FALSE
		var/Y = offset.len > 1 ? text2num(offset[2]) : FALSE
		var/Z = offset.len > 2 ? text2num(offset[3]) : FALSE
		var/tmp_dir = href_list["object_dir"]
		var/obj_dir = tmp_dir ? text2num(tmp_dir) : 2
		if (!obj_dir || !(obj_dir in list(1,2,4,8,5,6,9,10)))
			obj_dir = 2
		var/obj_name = sanitize(href_list["object_name"])


		var/atom/target //Where the object will be spawned
		var/where = href_list["object_where"]
		if (!( where in list("onfloor","inhand","inmarked") ))
			where = "onfloor"

		switch(where)
			if ("inhand")
				if (!ishuman(usr))
					to_chat(usr, SPAN_WARNING("Can only spawn in-hand when you're a mob."))
					where = "onfloor"
				target = usr

			if ("onfloor")
				switch(href_list["offset_type"])
					if ("absolute")
						target = locate(0 + X,0 + Y,0 + Z)
					if ("relative")
						if(loc)
							target = locate(loc.x + X,loc.y + Y,loc.z + Z)
			if ("inmarked")
				if (!marked_datum())
					to_chat(usr, "You don't have any object marked. Abandoning spawn.")
					return
				else if (!istype(marked_datum(),  /atom))
					to_chat(usr, "The object you have marked cannot be used as a target. Target must be of type /atom. Abandoning spawn.")
					return
				else
					target = marked_datum()

		if (target)
			for (var/path in paths)
				for (var/i = FALSE; i < number; i++)
					if (path in typesof(/turf))
						var/turf/O = target
						var/turf/N = O.ChangeTurf(path)
						if (N && obj_name)
							N.name = obj_name
					else
						var/atom/O = new path(target)
						if (O)
							// Made on the admin's own tile up on a storey: it goes on that storey (storey_world_queries.dm).
							if (where == "onfloor" && ismovable(O) && O.loc == get_turf(usr))
								storey_put_new(O, storey_of_user(usr))
							O.set_dir(obj_dir)
							if (obj_name)
								O.name = obj_name
								if (istype(O,/mob))
									var/mob/M = O
									M.real_name = obj_name
							if (where == "inhand" && isliving(usr) && istype(O, /obj/item))
								var/mob/living/L = usr
								var/obj/item/I = O
								L.put_in_hands(I)


		log_and_message_admins("created [number] [english_list(paths)]")
		return

	else if (href_list["admin_secrets"])
		var/datum/admin_secret_item/item = locate(href_list["admin_secrets"]) in admin_secrets.items
		item.execute(usr)

	else if (href_list["toglang"])
		if (check_rights(R_SPAWN))
			var/mob/M = locate(href_list["toglang"])
			if (!istype(M))
				to_chat(usr, SPAN_WARNING("[M] is an illegal type, must be /mob!"))
				return
			var/lang2toggle = href_list["lang"]
			var/datum/language/L = all_languages[lang2toggle]

			if (L in M.languages)
				if (!M.remove_language(lang2toggle))
					to_chat(usr, SPAN_WARNING("Failed to remove language '[lang2toggle]' from \the [M]!"))
			else
				if (!M.add_language(lang2toggle))
					to_chat(usr, SPAN_WARNING("Failed to add language '[lang2toggle]' from \the [M]!"))

			show_player_panel(M)

	else if (href_list["CentCom"])
		usr.client.CentCom(href_list["CentCom"])

	// player info stuff

	if (href_list["add_player_info"])
		var/key = href_list["add_player_info"]
		var/add = sanitize(input("Add Player Info") as null|text)
		if (!add) return

		notes_add(key,add,usr)
		show_player_info(key)

	if (href_list["watchlist_add"])
		var/key = ckey(href_list["watchlist_add"])
		var/reason = sanitize(input("Why watch [key]? Staff on every region see this when they log in.") as null|text)
		if (!key || !reason) return
		watchlist_add(key, reason, usr)
		show_player_info(key)

	if (href_list["watchlist_remove"])
		var/key = ckey(href_list["watchlist_remove"])
		if (alert(usr, "Remove [key] from the watchlist on every region?", "Watchlist", "Yes", "No") != "Yes") return
		watchlist_remove(key, usr)
		show_player_info(key)

	if (href_list["remove_player_info"])
		var/key = href_list["remove_player_info"]
		notes_del(key, href_list["remove_id"], usr)
		show_player_info(key)

	if (href_list["notes"])
		var/ckey = href_list["ckey"]
		if (!ckey)
			var/mob/M = locate(href_list["mob"])
			if (ismob(M))
				ckey = M.ckey

		switch(href_list["notes"])
			if ("show")
				show_player_info(ckey)
			if ("list")
				PlayerNotesPage(text2num(href_list["index"]))
		return

	// --- SUBCOM13 Admin Panel ---
	if (href_list["subcom_speed"])
		if (!check_rights(R_ADMIN)) return
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			SM.created_sub.target_speed = text2num(href_list["subcom_speed"])
			to_chat(usr, "<span class='notice'>Set target speed to [href_list["subcom_speed"]] kts.</span>")
			src.show_subcom13_panel()
		return

	if (href_list["subcom_surface"])
		if (!check_rights(R_ADMIN)) return
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			SM.created_sub.target_depth = 0
			to_chat(usr, "<span class='notice'>Surfacing submarine.</span>")
			src.show_subcom13_panel()
		return

	if (href_list["subcom_crash"])
		if (!check_rights(R_ADMIN)) return
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			SM.created_sub.target_depth = 250
			if(SM.created_sub.internal_turfs.len)
				playsound(pick(SM.created_sub.internal_turfs), 'sound/machines/submarine/dive_alarm.ogg', 80, 1)
			to_chat(usr, "<span class='notice'>Crash diving to 250m.</span>")
			src.show_subcom13_panel()
		return

	if (href_list["subcom_load_all"])
		if (!check_rights(R_ADMIN)) return
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			for(var/i = 1, i <= 4, i++)
				SM.created_sub.tubes_loaded[i] = TRUE
			// Update tube icon states
			for(var/obj/structure/machinery/sub_physical/torpedo_tube/TT in world)
				if(TT.my_sub == SM.created_sub)
					TT.is_loaded = TRUE
					TT.icon_state = "torpedo_tube1_closed"
			to_chat(usr, "<span class='notice'>All torpedo tubes loaded.</span>")
			src.show_subcom13_panel()
		return

	if (href_list["subcom_arm_toggle"])
		if (!check_rights(R_ADMIN)) return
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			SM.created_sub.master_arm = !SM.created_sub.master_arm
			to_chat(usr, "<span class='notice'>Master arm: [SM.created_sub.master_arm ? "ARMED" : "SAFE"].</span>")
			src.show_subcom13_panel()
		return

	if (href_list["subcom_attack"])
		if (!check_rights(R_ADMIN)) return
		var/attack_type = href_list["subcom_attack"]
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			SM.created_sub.simulate_attack(attack_type)
			to_chat(usr, "<span class='notice'>Simulated attack: [attack_type].</span>")
			src.show_subcom13_panel()
		return

	if (href_list["subcom_spawn"])
		if (!check_rights(R_ADMIN)) return
		var/spawn_type = href_list["subcom_spawn"]
		var/spawn_x = 500
		var/spawn_y = 500
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			spawn_x = SM.created_sub.x_pos + rand(30, 60)
			spawn_y = SM.created_sub.y_pos + rand(30, 60)
			spawn_x = clamp(spawn_x, 50, 950)
			spawn_y = clamp(spawn_y, 50, 950)

		var/datum/subcom_enemy/enemy_path
		switch(spawn_type)
			if("destroyer") enemy_path = /datum/subcom_enemy/destroyer
			if("frigate_kirov") enemy_path = /datum/subcom_enemy/cruiser
			if("frigate_krivak") enemy_path = /datum/subcom_enemy/frigate
			if("corvette") enemy_path = /datum/subcom_enemy/corvette
			if("patrol_boat") enemy_path = /datum/subcom_enemy/patrol_boat
			if("cargo_freight") enemy_path = /datum/subcom_enemy/cargo_ship
			if("cargo_tanker") enemy_path = /datum/subcom_enemy/tanker
			if("bomber") enemy_path = /datum/subcom_enemy/tu22m
			if("strike") enemy_path = /datum/subcom_enemy/su24
			if("asw_patrol") enemy_path = /datum/subcom_enemy/Il38
			if("sub_diesel") enemy_path = /datum/subcom_enemy/sub_diesel
			if("sub_nuclear") enemy_path = /datum/subcom_enemy/sub_nuclear
			if("sub_ballistic") enemy_path = /datum/subcom_enemy/sub_ballistic

		if(enemy_path)
			var/datum/vessel_contact/npc/NPC = spawn_enemy_npc(enemy_path, spawn_x, spawn_y)
			if(NPC)
				if(global.subcom_map)
					global.subcom_map.active_vessels += NPC
				to_chat(usr, "<span class='notice'>Spawned [NPC.name] at ([spawn_x], [spawn_y]).</span>")
			else
				to_chat(usr, "<span class='warning'>Failed to spawn NPC.</span>")
		src.show_subcom13_panel()
		return

	if (href_list["subcom_spawn_random"])
		if (!check_rights(R_ADMIN)) return
		var/spawn_x = 500
		var/spawn_y = 500
		var/obj/map_metadata/subcom13/SM = map
		if(SM?.created_sub)
			spawn_x = SM.created_sub.x_pos + rand(30, 60)
			spawn_y = SM.created_sub.y_pos + rand(30, 60)
			spawn_x = clamp(spawn_x, 50, 950)
			spawn_y = clamp(spawn_y, 50, 950)

		var/datum/vessel_contact/npc/NPC = spawn_random_enemy(spawn_x, spawn_y)
		if(NPC)
			if(global.subcom_map)
				global.subcom_map.active_vessels += NPC
			to_chat(usr, "<span class='notice'>Spawned random hostile [NPC.name] at ([spawn_x], [spawn_y]).</span>")
		else
			to_chat(usr, "<span class='warning'>Failed to spawn random NPC.</span>")
		show_subcom13_panel()
		return

	if (href_list["subcom_despawn_all"])
		if (!check_rights(R_ADMIN)) return
		if(global.subcom_map)
			for(var/datum/vessel_contact/npc/NPC in global.subcom_map.active_vessels)
				qdel(NPC)
			global.subcom_map.active_vessels.Cut()
		to_chat(usr, "<span class='notice'>All NPC vessels removed.</span>")
		src.show_subcom13_panel()
		return

	if (href_list["subcom_toggle_sp"])
		if (!check_rights(R_ADMIN)) return
		var/obj/map_metadata/subcom13/SM = map
		if(SM)
			SM.single_player = !SM.single_player
			world << "<font size=3 color='yellow'><b>Single Player Mode [SM.single_player ? "ENABLED" : "DISABLED"].</b></font>"
		src.show_subcom13_panel()
		return

	if (href_list["subcom_refresh"])
		if (!check_rights(R_ADMIN)) return
		src.show_subcom13_panel()
		return

mob/living/proc/can_centcom_reply()
	return FALSE

mob/living/human/can_centcom_reply()
	return FALSE

/// Hook for extra admin links shown after the jump link. Does nothing by default.
/atom/proc/extra_admin_link()
	return

/mob/extra_admin_link(var/source)
/*	if (client && eyeobj)
		return "|<A HREF='?[source];adminplayerobservejump=\ref[eyeobj]'>EYE</A>"
*/
	return null

/mob/observer/ghost/extra_admin_link(var/source)
	if (mind && mind.current)
		return "|<A HREF='?[source];adminplayerobservejump=\ref[mind.current]'>BDY</A>"

/// Returns an HTML jump link to target for admin messages, followed by its extra admin links.
/proc/admin_jump_link(var/atom/target, var/source)
	if (!target) return
	// The way admin jump links handle their src is weirdly inconsistent...
	if (istype(source, /datum/admins))
		source = "src=\ref[source]"
	else
		source = "_src_=holder"

	. = "<A HREF='?[source];adminplayerobservejump=\ref[target]'>JMP</A>"
	. += target.extra_admin_link(source)
