/// Admin verb that makes a mob drop everything it carries, after confirmation.
/client/proc/cmd_admin_drop_everything(mob/M as mob in mob_list)
	set category = null
	set name = "Drop Everything"
	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return

	var/confirm = WWinput(src, "Make [M] drop everything?", null, "Yes", list("Yes", "No"))
	if (confirm != "Yes")
		return

	for (var/obj/item/W in M)
		M.drop_from_inventory(W)

	log_admin("[key_name(usr)] made [key_name(M)] drop everything!")
	message_admins("[key_name_admin(usr)] made [key_name_admin(M)] drop everything!", key_name_admin(usr))


/// Admin verb that sends a private message to a mob that only they see.
/client/proc/cmd_admin_subtle_message(mob/M as mob in mob_list)
	set category = "Special"
	set name = "Subtle Message"

	if (!ismob(M))	return
	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return

	var/msg = sanitize(input("Message:", text("Subtle PM to [M.key]")) as text)

	if (!msg)
		return
	if (usr)
		if (usr.client)
			if (usr.client.holder)
				to_chat(M, "\bold You hear a voice in your head... \italic [msg]")

	log_admin("SubtlePM: [key_name(usr)] -> [key_name(M)] : [msg]")
	message_admins("<span class = 'notice'>\bold SubtleMessage: [key_name_admin(usr)] -> [key_name_admin(M)] : [msg]</span>", key_name_admin(usr))


/// Verb for mentors and admins to list players whose accounts are younger than a chosen age.
/client/proc/cmd_mentor_check_new_players()	//Allows mentors / admins to determine who the newer players are.
	set category = "Admin"
	set name = "Check new Players"
	if (!holder)
		to_chat(src, "Only staff members may use this command.")

	var/age = WWinput(src, "Age check", "Show accounts yonger then ___ days", "7", list("7", "30" , "All"))

	if (age == "All")
		age = 9999999
	else
		age = text2num(age)

	var/missing_ages = FALSE
	var/msg = ""

	var/highlight_special_characters = TRUE
	if (is_mentor(usr.client))
		highlight_special_characters = FALSE

	for (var/client/C in clients)
		if (C.player_age < age)
			msg += "[key_name(C, TRUE, TRUE, highlight_special_characters)]: account is [C.player_age] days old.<br>"

	if (missing_ages)
		to_chat(src, "Some accounts did not have proper ages set in their clients.  This function requires database to be present.")

	if (msg != "")
		src << browse(msg, "window=Player_age_check")
	else
		to_chat(src, "No matches for that age range found.")


/// Admin verb that shows a message of your choosing to everyone.
/client/proc/cmd_admin_world_narrate() // Allows administrators to fluff events a little easier -- TLE
	set category = "Special"
	set name = "Global Narrate"

	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return

	var/msg = sanitize(input("Message:", text("Enter the text you wish to appear to everyone:")) as text)

	if (!msg)
		return
	to_chat(world, "[msg]")
	log_admin("GlobalNarrate: [key_name(usr)] : [msg]")
	message_admins("<span class = 'notice'>\bold GlobalNarrate: [key_name_admin(usr)] : [msg]</span><br>", key_name_admin(usr))


/// Admin verb that sends a message of your choosing to one chosen player.
/client/proc/cmd_admin_direct_narrate(var/mob/M)	// Targeted narrate -- TLE
	set category = "Special"
	set name = "Direct Narrate"

	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return

	if (!M)
		M = input("Direct narrate to who?", "Active Players") as null|anything in get_mob_with_client_list()

	if (!M)
		return

	var/msg = sanitize(input("Message:", text("Enter the text you wish to appear to your target:")) as text)

	if ( !msg )
		return

	to_chat(M, msg)
	log_admin("DirectNarrate: [key_name(usr)] to ([M.name]/[M.key]): [msg]")
	message_admins("<span class = 'notice'>\bold DirectNarrate: [key_name(usr)] to ([M.name]/[M.key]): [msg]</span><BR>", key_name(usr))


/// Admin verb that toggles damage immunity on a mob.
/client/proc/cmd_admin_godmode(mob/M as mob in mob_list)
	set category = "Special"
	set name = "Godmode"
	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return
	M.status_flags ^= GODMODE
	to_chat(usr, "<span class = 'notice'>Toggled [(M.status_flags & GODMODE) ? "ON" : "OFF"]</span>")

	log_admin("[key_name(usr)] has toggled [key_name(M)]'s nodamage to [(M.status_flags & GODMODE) ? "On" : "Off"]")
	message_admins("[key_name_admin(usr)] has toggled [key_name_admin(M)]'s nodamage to [(M.status_flags & GODMODE) ? "On" : "Off"]", key_name_admin(usr))


proc/cmd_admin_mute(mob/M as mob, mute_type, automute = FALSE)
	if (automute)
		if (!config.automute_on)	return
	else
		if (!usr || !usr.client)
			return
		if (!usr.client.holder)
			to_chat(usr, "<font color='red'>Error: cmd_admin_mute: You don't have permission to do this.</font>")
			return
		if (!M.client)
			to_chat(usr, "<font color='red'>Error: cmd_admin_mute: This mob doesn't have a client tied to it.</font>")
		if (M.client.holder)
			to_chat(usr, "<font color='red'>Error: cmd_admin_mute: You cannot mute an admin/mod.</font>")
	if (!M.client)		return
	if (M.client.holder)	return

	var/muteunmute
	var/mute_string

	switch(mute_type)
		if (MUTE_IC)			mute_string = "IC (say and emote)"
		if (MUTE_OOC)		mute_string = "OOC"
		if (MUTE_PRAY)		mute_string = "pray"
		if (MUTE_ADMINHELP)	mute_string = "adminhelp, admin PM and ASAY"
		if (MUTE_DEADCHAT)	mute_string = "deadchat and DSAY"
		if (MUTE_ALL)		mute_string = "everything"
		else				return

	if (automute)
		muteunmute = "auto-muted"
		M.client.prefs.muted |= mute_type
		log_admin("SPAM AUTOMUTE: [muteunmute] [key_name(M)] from [mute_string]")
		message_admins("SPAM AUTOMUTE: [muteunmute] [key_name_admin(M)] from [mute_string].", key_name_admin(M))
		to_chat(M, "<span class='alert'>You have been [muteunmute] from [mute_string] by the SPAM AUTOMUTE system. Contact an admin.</span>")

		return

	if (M.client.prefs.muted & mute_type)
		muteunmute = "unmuted"
		M.client.prefs.muted &= ~mute_type
	else
		muteunmute = "muted"
		M.client.prefs.muted |= mute_type

	log_admin("[key_name(usr)] has [muteunmute] [key_name(M)] from [mute_string]")
	message_admins("[key_name_admin(usr)] has [muteunmute] [key_name_admin(M)] from [mute_string].", key_name_admin(usr))
	to_chat(M, "<span class = 'alert'>You have been [muteunmute] from [mute_string].</span>")

/*
Allow admins to set players to be able to respawn/bypass 30 min wait, without the admin having to edit variables directly
Ccomp's first proc.
*/

/// Returns the ghosts in the world, as a list of ghost mobs by default or a named list when what is TRUE. Optionally notifies the admin.
/client/proc/get_ghosts(var/notify = FALSE,var/what = 2)
	// what = TRUE, return ghosts ass list.
	// what = 2, return mob list

	var/list/mobs = list()
	var/list/ghosts = list()
	var/list/sortmob = sortAtom(mob_list)						   // get the mob list.
	var/any=0
	for (var/mob/observer/ghost/M in sortmob)
		mobs.Add(M)											 //filter it where it's only ghosts
		any = TRUE												 //if no ghosts show up, any will just be FALSE
	if (!any)
		if (notify)
			to_chat(src, "There doesn't appear to be any ghosts for you to select.")
		return

	for (var/mob/M in mobs)
		var/name = M.name
		ghosts[name] = M										//get the name of the mob for the popup list
	if (what==1)
		return ghosts
	else
		return mobs


/// Admin verb that lets a chosen ghost skip the respawn wait or re-enter their corpse.
/client/proc/allow_character_respawn()
	set category = "Special"
	set name = "Allow player to respawn"
	set desc = "Let's the player bypass the wait to respawn or allow them to re-enter their corpse."
	if (!holder)
		to_chat(src, "Only administrators may use this command.")
	var/list/ghosts= get_ghosts(1,1)

	var/target = input("Please, select a ghost!", "COME BACK TO LIFE!", null, null) as null|anything in ghosts
	if (!target)
		return

	var/mob/observer/ghost/G = ghosts[target]
	G.timeofdeath=-19999						/* time of death is checked in /mob/verb/abandon_mob() which is the Respawn verb.
									   timeofdeath is used for bodies on autopsy but since we're messing with a ghost I'm pretty sure
									   there won't be an autopsy.
									*/
	G.can_reenter_corpse = TRUE
	spirit_release(G.ckey) // spirit_wait.dm

	G:show_message(text("<span class = 'notice'><b>You may now respawn.  You should roleplay as if you learned nothing about the round during your time with the dead.</b></span>"), TRUE)
	log_admin("[key_name(usr)] allowed [key_name(G)] to bypass the respawn limit")
	message_admins("Admin [key_name_admin(usr)] allowed [key_name_admin(G)] to bypass the respawn limit", key_name_admin(usr))

/*
If a guy was gibbed and you want to revive him, this is a good way to do so.
Works kind of like entering the game with a new character. Character receives a new mind if they didn't have one.
Traitors and the like can also be revived with the previous role mostly intact.
/N */
/// Admin verb that respawns the character of a chosen key who is now a ghost.
/client/proc/respawn_character()
	set category = "Special"
	set name = "Respawn Character"
	set desc = "Respawn a person that has been gibbed/dusted/killed. They must be a ghost for this to work and preferably should not have a body to go back into."
	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return
	var/input = ckey(input(src, "Please specify which key will be respawned.", "Key", ""))
	if (!input)
		return

	var/mob/observer/ghost/G_found
	for (var/mob/observer/ghost/G in player_list)
		if (G.ckey == input)
			G_found = G
			break

	if (!G_found)//If a ghost was not found.
		to_chat(usr, "<font color='red'>There is no active key like that in the game or the person is not currently a ghost.</font>")
		return

	var/mob/living/human/new_character = new(pick(latejoin))//The mob being spawned.


	new_character.gender = pick(MALE,FEMALE)
	var/datum/preferences/A = new()
	A.randomize_appearance_for (new_character)
	new_character.real_name = G_found.real_name

	if (!new_character.real_name)
		if (new_character.gender == MALE)
			new_character.real_name = capitalize(pick(first_names_male)) + " " + capitalize(pick(last_names))
		else
			new_character.real_name = capitalize(pick(first_names_female)) + " " + capitalize(pick(last_names))
	new_character.name = new_character.real_name

	if (G_found.mind && !G_found.mind.active)
		G_found.mind.transfer_to(new_character)	//be careful when doing stuff like this! I've already checked the mind isn't in use
	//	new_character.mind.special_verbs = list()
	else
		new_character.mind_initialize()
	if (!new_character.mind.assigned_role)	new_character.mind.assigned_role = "Assistant"//If they somehow got a null assigned role.

	//DNA
	new_character.dna.ready_dna(new_character)

	new_character.key = G_found.key

	/*
	The code below functions with the assumption that the mob is already a traitor if they have a special role.
	So all it does is re-equip the mob with powers and/or items. Or not, if they have no special role.
	If they don't have a mind, they obviously don't have a special role.
	*/

	//Two variables to properly announce later on.
	var/admin = key_name_admin(src)
	var/player_key = G_found.key

	job_master.EquipRank(new_character, new_character.mind.assigned_role, TRUE)

	message_admins("<span class = 'notice'>[admin] has respawned [player_key] as [new_character.real_name].</span>", admin)

	to_chat(new_character, "You have been fully respawned. Enjoy the game.")


	return new_character

/// Admin verb that fully heals or revives a living mob, if admin revives are allowed.
/client/proc/cmd_admin_rejuvenate(mob/living/M as mob in mob_list)
	set category = "Special"
	set name = "Rejuvenate"
	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return
	if (!mob)
		return
	if (!istype(M))
		WWalert(src, "Cannot revive a ghost", "Rejuvenate - Error")
		return
	if (config.allow_admin_rev)
		M.revive(TRUE)
		log_admin("[key_name(usr)] healed / revived [key_name(M)]")
		message_admins("<span class = 'red'>Admin [key_name_admin(usr)] healed / revived [key_name_admin(M)]!</span>", key_name_admin(usr))
	else
		WWalert(src, "Admin rejuvenation is disabled.", "Admin Rejuvenation")


// Clears an illness without healing injuries or reviving the dead, so admins
// can stop an outbreak without the side effects of Rejuvenate. Bodies are
// cleared too: a body that died sick could otherwise keep infecting people.
/// Cures this character's illness without healing or reviving them. Returns TRUE if they were ill.
/mob/living/human/proc/admin_cure_disease()
	if (!disease && disease_type == "none")
		return FALSE
	clear_disease()
	if (stat != DEAD)
		bodytemperature = species ? species.body_temperature : 310.055
	return TRUE

/// Admin verb that cures a person's illness without healing or reviving them.
/client/proc/cmd_admin_cure_disease(mob/living/human/H as mob in human_mob_list)
	set category = "Special"
	set name = "Cure Disease"
	set desc = "Cure this person's illness without healing or reviving them."
	if (!check_rights(R_REJUVINATE))
		return
	if (!istype(H))
		return
	var/old_type = H.disease_type
	if (!H.admin_cure_disease())
		to_chat(src, SPAN_NOTICE("[H] is not ill."))
		return
	if (H.stat != DEAD)
		to_chat(H, SPAN_NOTICE("You feel much better. Your illness is gone."))
	log_and_message_admins("cured [key_name(H)] of [old_type].")

/// Admin verb that cures every living person and body in the world of illness, after confirmation.
/client/proc/cmd_admin_cure_all_diseases()
	set category = "Special"
	set name = "Cure All Diseases"
	set desc = "Cure every living person and body of their illness, without healing or reviving anyone."
	if (!check_rights(R_REJUVINATE))
		return
	if (WWinput(src, "Cure every person and body in the world of their illness?", "Cure All Diseases", "No", list("Yes", "No")) != "Yes")
		return
	var/living = 0
	var/bodies = 0
	for (var/mob/living/human/H in human_mob_list)
		if (!H.admin_cure_disease())
			continue
		if (H.stat == DEAD)
			bodies++
		else
			living++
			to_chat(H, SPAN_NOTICE("You feel much better. Your illness is gone."))
	log_and_message_admins("cured all diseases: [living] living, [bodies] bodies.")

// Read-only illness summary for one person, or null when they are not ill.
// Shared by the Check Illnesses admin verb and the agent `players` read.
/// Returns a list describing this character's illness (type, severity, stage, progression), or null if healthy.
/mob/living/human/proc/illness_summary()
	if (!disease || !disease_type || disease_type == "none")
		return null
	var/severe = is_severe_disease()
	var/stage = "mild"
	if (severe)
		stage = disease_progression >= 900 ? "critical" : (disease_progression >= 180 ? "worsening" : "early")
	return list(
		"type" = disease_type,
		"severe" = severe ? TRUE : FALSE,
		"stage" = stage,
		"progression" = round(disease_progression),
		"course" = round(disease_course),
		"treated" = (disease_treatment > 0 || disease_course > 0) ? TRUE : FALSE,
		"resistance" = round(disease_resistance_to(disease_type)))

// Lists everyone who is ill: players first, then characters without a
// player and bodies. Looks only; it changes nothing.
/// Admin verb that lists every ill person with their illness, stage and treatment.
/client/proc/cmd_admin_check_illnesses()
	set category = "Special"
	set name = "Check Illnesses"
	set desc = "List every person who is ill, with their illness, stage and treatment."
	if (!check_rights(R_ADMIN))
		return
	var/list/rows = list()
	var/list/counts = list()
	var/players = 0
	var/others = 0
	var/bodies = 0
	for (var/mob/living/human/H in human_mob_list)
		var/list/ill = H.illness_summary()
		if (!ill)
			continue
		var/who
		var/order
		if (H.stat == DEAD)
			who = "body"
			order = 2
			bodies++
		else if (H.ckey)
			who = H.client ? "[H.ckey]" : "[H.ckey] (disconnected)"
			order = 0
			players++
		else
			who = "no player"
			order = 1
			others++
		counts[ill["type"]] = (counts[ill["type"]] || 0) + 1
		var/area/A = get_area(H)
		rows += list(list(order, "<tr><td>[html_encode(H.real_name)]</td><td>[html_encode(who)]</td><td>[ill["type"]]</td><td>[ill["stage"]]</td><td>[ill["progression"]]</td><td>[ill["treated"] ? "yes ([ill["course"]]/180)" : "no"]</td><td>[ill["resistance"]]%</td><td>[A ? html_encode(A.name) : "-"]</td></tr>"))
	if (!rows.len)
		to_chat(src, SPAN_NOTICE("Nobody is ill right now."))
		return
	var/list/summary = list()
	for (var/kind in counts)
		summary += "[kind]: [counts[kind]]"
	var/html = "<html><head><title>Illnesses</title></head><body>"
	html += "<b>[players] player\s, [others] other\s, [bodies] bod[bodies == 1 ? "y" : "ies"] ill.</b> [jointext(summary, ", ")]<br>"
	html += "<small>Severe illnesses turn critical at progression 900. Treatment is the medicine course out of 180; resistance at 100% clears the illness.</small><br><br>"
	html += "<table border=1 cellspacing=0 cellpadding=3><tr><th>Name</th><th>Player</th><th>Illness</th><th>Stage</th><th>Progression</th><th>Treated</th><th>Resistance</th><th>Area</th></tr>"
	for (var/order in 0 to 2)
		for (var/list/row in rows)
			if (row[1] == order)
				html += row[2]
	html += "</table></body></html>"
	src << browse(html, "window=check_illnesses;size=760x480")

/// Disabled verb for creating a command report. Does nothing.
/client/proc/cmd_admin_create_centcom_report()
	set category = "Special"
	set name = "Create Command Report"
	return FALSE

/// Admin verb that washes an item.
/client/proc/cmd_admin_clean_item(obj/item/I as obj in world)
	set category = "Admin"
	set name = "Clean"
	set desc = "Wash this item."

	// Verb registration controls visibility; never rely on it for authorization.
	if (!check_rights(R_ADMIN, TRUE, src))
		return
	if (!istype(I) || QDELETED(I) || I.gcDestroyed || !I.loc)
		return

	// Match sink washing without splashing reagents into the item or its contents.
	if (istype(I, /obj/item/clothing))
		var/obj/item/clothing/C = I
		C.radiation = 0
		C.dirtyness = 0
		C.fleas = FALSE
	I.clean_blood()
	if (ismob(I.loc))
		var/mob/M = I.loc
		// Washing changes appearance, not the HUD. A HUD rebuild drops private
		// world-render screens until LOS repairs their compositor leases.
		M.regenerate_icons(FALSE)

	log_admin("[key_name(src)] cleaned [I] at [get_turf(I)]")
	message_admins("[key_name_admin(src)] cleaned [I] at [get_turf(I)]", key_name_admin(src))

/// Admin verb that restores a player's hygiene and removes dirt and fleas from worn clothing, keeping forensic stains.
/client/proc/cmd_admin_clean_player(mob/living/human/H as mob in mob_list)
	set category = "Admin"
	set name = "Clean Player"
	set desc = "Restore hygiene and remove dirt and fleas from worn suit, uniform and shoes; preserve forensic stains."

	if (!check_rights(R_ADMIN, TRUE, src))
		return
	if (!istype(H) || QDELETED(H) || H.gcDestroyed || !H.loc)
		return

	H.set_hygiene(HYGIENE_LEVEL_CLEAN)
	// These are the clothing slots examined by handle_hygiene(). Do not wash
	// blood, radiation or reagents, or invoke its aging/disease side effects.
	for (var/obj/item/clothing/C in list(H.wear_suit, H.w_uniform, H.shoes))
		if (C && !QDELETED(C) && !C.gcDestroyed && C.loc == H)
			C.dirtyness = 0
			C.fleas = FALSE
	H.overlays_standing[27] = null
	H.update_icons()

	log_admin("[key_name(src)] restored hygiene for [key_name(H)]")
	message_admins("[key_name_admin(src)] restored hygiene for [key_name_admin(H)]", key_name_admin(src))

/// Admin verb that restores a character's baseline morale without removing mood boosts.
/client/proc/cmd_admin_restore_mood(mob/living/human/H as mob in mob_list)
	set category = "Admin"
	set name = "Restore Mood"
	set desc = "Restore baseline morale without healing or removing existing mood boosts."

	if (!check_rights(R_ADMIN, TRUE, src))
		return
	if (!istype(H) || QDELETED(H) || H.gcDestroyed || !H.loc)
		return

	H.set_mood(max(H.mood, initial(H.mood)))
	H.handle_mood()

	log_admin("[key_name(src)] restored mood for [key_name(H)]")
	message_admins("[key_name_admin(src)] restored mood for [key_name_admin(H)]", key_name_admin(src))

/// Admin verb that deletes a nearby object, mob or turf after confirmation, and logs it.
/client/proc/cmd_admin_delete(atom/O as obj|mob|turf in range(7))
	set category = "Admin"
	set name = "Delete"

	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return

	if (WWinput(src, "Are you sure you want to delete:\n[O]\nat ([O.x], [O.y], [O.z])?", "Deletion Confirmation", "Yes", list("Yes", "No")) == "Yes")
		log_admin("[key_name(usr)] deleted [O] at ([O.x],[O.y],[O.z])")
		message_admins("[key_name_admin(usr)] deleted [O] at ([O.x],[O.y],[O.z])", key_name_admin(usr))

		qdel(O)

/// Admin verb that moves a nearby object or mob to your location.
/client/proc/cmd_admin_get(atom/movable/O as obj|mob in range(7))
	set category = "Admin"
	set name = "Get"

	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return

	if (!mob || !mob.loc)
		to_chat(src, "You need a mob to get something.")
		return

	if (WWinput(src, "Are you sure you want to get:\n[O]\nat ([O.x], [O.y], [O.z])?", "Get Confirmation", "Yes", list("Yes", "No")) == "Yes")
		O.loc = get_turf(mob)

/// Admin verb that lists each job with its total number of positions.
/client/proc/cmd_admin_list_open_jobs()
	set category = "Admin"
	set name = "List free slots"

	if (!holder)
		to_chat(src, "Only administrators may use this command.")
		return
	if (job_master)
		for (var/datum/job/job in job_master.occupations)
			to_chat(src, "[job.title]: [job.total_positions]")


/// Admin verb that causes an explosion with chosen ranges at a nearby target.
/client/proc/cmd_admin_explosion(atom/O as obj|mob|turf in range(7))
	set category = "Special"
	set name = "Explosion"

	if (!check_rights(R_SPAWN))	return

	var/devastation = input("Range of total devastation. -1 to none", text("Input"))  as num|null
	if (devastation == null) return
	var/heavy = input("Range of heavy impact. -1 to none", text("Input"))  as num|null
	if (heavy == null) return
	var/light = input("Range of light impact. -1 to none", text("Input"))  as num|null
	if (light == null) return
	var/flash = input("Range of flash. -1 to none", text("Input"))  as num|null
	if (flash == null) return

	if ((devastation != -1) || (heavy != -1) || (light != -1) || (flash != -1))
		if ((devastation > 20) || (heavy > 20) || (light > 20))
			if (WWinput(src, "Are you sure you want to do this? It will laaag.", "Confirmation", "No", list("Yes", "No")) == "No")
				return

		explosion(O, devastation, heavy, light, flash)
		log_admin("[key_name(usr)] created an explosion ([devastation],[heavy],[light],[flash]) at ([O.x],[O.y],[O.z])")
		message_admins("[key_name_admin(usr)] created an explosion ([devastation],[heavy],[light],[flash]) at ([O.x],[O.y],[O.z])", key_name_admin(usr))

		return
	else
		return

/// Admin verb that gibs a mob after confirmation, and logs it.
/client/proc/cmd_admin_gib(mob/M as mob in mob_list)
	set category = "Special"
	set name = "Gib"

	if (!check_rights(R_ADMIN|R_FUN))	return

	var/confirm = WWinput(src, "Are you sure?", "Gib Confirmation", "Yes", list("Yes", "No"))
	if (confirm != "Yes") return
	//Due to the delay here its easy for something to have happened to the mob
	if (!M)	return

	log_admin("[key_name(usr)] has gibbed [key_name(M)]")
	message_admins("[key_name_admin(usr)] has gibbed [key_name_admin(M)]", key_name_admin(usr))

	if (isobserver(M))
		gibs(M.loc)
		return

	M.gib()

/// Admin verb that crushes a mob after confirmation, and logs it.
/client/proc/cmd_admin_crush(mob/M as mob in mob_list)
	set category = "Special"
	set name = "Crush"

	if (!check_rights(R_ADMIN|R_FUN))	return

	var/confirm = WWinput(src, "Are you sure?", "Crush Confirmation", "Yes", list("Yes", "No"))
	if (confirm != "Yes") return
	//Due to the delay here its easy for something to have happened to the mob
	if (!M)	return

	log_admin("[key_name(usr)] has crushed [key_name(M)]")
	message_admins("[key_name_admin(usr)] has crushed [key_name_admin(M)]", key_name_admin(usr))

	if (isobserver(M))
		gibs(M.loc)
		return

	M.crush()

/// Fun verb that gibs your own mob after confirmation.
/client/proc/cmd_admin_gib_self()
	set name = "Gibself"
	set category = "Fun"

	var/confirm = WWinput(src, "Are you sure?", "Gibself Confirmation", "Yes", list("Yes", "No"))
	if (confirm == "Yes")
		if (isobserver(mob)) // so they don't spam gibs everywhere
			return
		else
			mob.gib()

		log_admin("[key_name(usr)] used gibself.")
		message_admins("<span class = 'notice'>[key_name_admin(usr)] used gibself.</span>", key_name_admin(usr))

/// Fun verb that crushes your own mob after confirmation.
/client/proc/cmd_admin_crush_self()
	set name = "Crushself"
	set category = "Fun"

	var/confirm = WWinput(src, "Are you sure?", "Crushself Confirmation", "Yes", list("Yes", "No"))
	if (confirm == "Yes")
		if (isobserver(mob)) // so they don't spam gibs everywhere
			return
		else
			mob.crush()

		log_admin("[key_name(usr)] used crushself.")
		message_admins("<span class = 'notice'>[key_name_admin(usr)] used crushself.</span>", key_name_admin(usr))


/// Obsolete hook that does nothing.
/client/proc/update_world()
	// If I see anyone granting powers to specific keys like the code that was here,
	// I will both remove their SVN access and permanently ban them from my servers.
	return

/// Admin verb that lists everything a mob is carrying.
/client/proc/cmd_admin_check_contents(mob/living/M as mob in mob_list)
	set category = "Special"
	set name = "Check Contents"

	var/list/L = M.get_contents()
	for (var/t in L)
		to_chat(usr, "[t]")


/// Admin verb that switches your view range between the default and a chosen custom size.
/client/proc/toggle_view_range()
	set category = "Special"
	set name = "Change View Range"
	set desc = "switches between 1x and custom views"

	if (view == default_view())
		view = input("Select view range:", "Change View Range", 7) in list(1,2,3,4,5,6,7,8,9,10,11,12,13,14,24,36,64,128,256)
	else
		view = default_view()

	log_admin("[key_name(usr)] changed their view range to [view].")
	//message_admins("\blue [key_name_admin(usr)] changed their view range to [view].", key_name_admin(usr))	//why? removed by order of XSI


/// Admin verb that shows the recent attack log of a mob.
/client/proc/cmd_admin_attack_log(mob/M as mob in mob_list)
	set category = "Special"
	set name = "Attack Log"

	to_chat(usr, text("<span class = 'red'><b>Recent Attack Log for []</b></span>", M))
	to_chat(usr, "Older entries are archived in the server's private data/logs/attack file. If archival fails, they remain here until it succeeds.")
	for (var/t in M.attack_log)
		to_chat(usr, t)

//A verb so that admins can toggle right click if they need to use debug stuff. - Matt
/// Admin verb that toggles whether right-click popup menus are shown.
/client/proc/toggle_right_click()
	set name = "Toggle Right Click"
	set category = "Special"

	if(!show_popup_menus)
		show_popup_menus = TRUE
		to_chat(src, "<span class='interface'>Right click enabled.</span>")
	else
		show_popup_menus = FALSE
		to_chat(src, "<span class='interface'>Right click disabled.</span>")
