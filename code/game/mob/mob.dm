/mob/Destroy()//This makes sure that mobs with clients/keys are not just deleted from the game.
	agent_characters -= src
	mob_list -= src
	dead_mob_list -= src
	unregister_living_mob(src)
	unset_using_object()
	creature_depth_show()
	qdel(hud_used)

	if (client)
		remove_screen_obj_references()
		for (var/atom/movable/AM in client.screen)
			qdel(AM)
		client.screen = list()

	ghostize()

	..()

/// Clears this mob's references to its HUD screen objects.
/mob/proc/remove_screen_obj_references()//FIX THIS SHIT

	hands = null
	pullin = null
	purged = null
	i_select = null
	m_select = null
	zone_sel = null

// /mob/new_player doesn't callback to this, it needs to - Kachnov
/mob/New()
	mob_list += src
	if (stat == DEAD)
		dead_mob_list += src
	else
		register_living_mob(src)
	..()

	if (!isnewplayer(src) && !istype(src, /mob/dview) && src.client)
		show_browse(src.client, null, "window=playersetup;")

	spawn (10)
		if (client)
			if (!isnewplayer(src))
				movementMachine_clients |= client


/// Shows msg to this mob if it has a client, using alt instead when it cannot see (type 1) or hear (type 2).
/mob/proc/show_message(msg, type, alt, alt_type)//Message, type of message (1 or 2), alternative message, alt message type (1 or 2)

	if (!client && !agent_character_for(src))	return

	if (type)
		if (type & TRUE && ((sdisabilities & BLIND) || blinded || find_trait("Blind") || paralysis) )//Vision related
			if (!( alt ))
				return
			else
				msg = alt
				type = alt_type
		if (type & 2 && ((sdisabilities & DEAF) || ear_deaf || find_trait("Deaf")))//Hearing related
			if (!( alt ))
				return
			else
				msg = alt
				type = alt_type
				if ((type & TRUE && (sdisabilities & BLIND)) || find_trait("Blind"))
					return
	// Added voice muffling for Issue 41.
	if (stat == UNCONSCIOUS || sleeping > 0)
		to_chat(src, "<I>... You can almost hear someone talking ...</I>")
	else
		to_chat(src, msg)
	return

// Show a message to all mobs and objects in sight of this one
// This would be for visible actions by the src mob
// message is the message output to anyone who can see e.g. "[src] does something!"
// self_message (optional) is what the src mob sees  e.g. "You do something!"
// blind_message (optional) is what blind people will hear e.g. "You hear something!"

/mob/visible_message(var/message, var/self_message, var/blind_message)
	if (ishuman(src))
		var/mob/living/human/worker = src
		worker.limb_work_said(message) // limb_work.dm
	var/list/see = get_mobs_or_objects_in_view(7,src,TRUE,FALSE) | viewers(7,src)
	// People named in the line are shown by the name each viewer knows (recognition.dm).
	var/list/subjects = recognition_subjects(message, see)
	var/list/self_subjects = self_message ? recognition_subjects(self_message, see) : null

	for (var/mob/M in see)
		if (self_message && M == src)
			M.show_message(self_subjects ? M.recognize_in(self_message, self_subjects) : self_message, TRUE, blind_message, 2)
		else if (M.see_invisible >= invisibility && !storey_sight_hidden(M, src)) // Cannot view the invisible, nor through a loft floor
			M.show_message(subjects ? M.recognize_in(message, subjects) : message, TRUE, blind_message, 2)
		else if (blind_message)
			M.show_message(blind_message, 2)

/// Returns an amount of power drawn from the object (-1 if it's not viable).
/// If drain_check is set it will not actually drain power, just return a value.
/// If surge is set, it will destroy/damage the recipient and not return any power.
/// Not sure where to define this, so it can sit here for the rest of time.
/atom/proc/drain_power(var/drain_check,var/surge, var/amount = FALSE)
	return -1

/// Show a message to all mobs and objects in earshot of this one
/// This would be for audible actions by the src mob
/// message is the message output to anyone who can hear.
/// self_message (optional) is what the src mob hears.
/// deaf_message (optional) is what deaf people will see.
/// hearing_distance (optional) is the range, how many tiles away the message can be heard.
/mob/audible_message(var/message, var/deaf_message, var/hearing_distance, var/self_message)

	var/range = 7
	if (hearing_distance)
		range = hearing_distance
	var/list/hear = get_mobs_or_objects_in_view(range, src, TRUE, FALSE)

	for (var/mob/M in hear)
		var/msg = message
		if (self_message && M == src)
			msg = self_message
		M.show_message(msg, 2, deaf_message, TRUE)


/// Returns the mob whose real name matches msg, or FALSE when none does.
/mob/proc/findname(msg)
	for (var/mob/M in mob_list)
		if (M.real_name == text("[]", msg))
			return M
	return FALSE

#define UNBUCKLED FALSE
#define PARTIALLY_BUCKLED TRUE
#define FULLY_BUCKLED 2
/// Returns UNBUCKLED, PARTIALLY_BUCKLED or FULLY_BUCKLED depending on whether this mob is buckled and restrained.
/mob/proc/buckled()
	// Preliminary work for a future buckle rewrite,
	// where one might be fully restrained (like an elecrical chair), or merely secured (shuttle chair, keeping you safe but not otherwise restrained from acting)
	if (!buckled)
		return UNBUCKLED
	return restrained() ? FULLY_BUCKLED : PARTIALLY_BUCKLED

/// Returns TRUE when this mob is physically disabled, such as stunned or unconscious.
/mob/proc/is_physically_disabled()
	return incapacitated(INCAPACITATION_DISABLED)

/// Returns TRUE when this mob is incapacitated in any way selected by incapacitation_flags.
/mob/proc/incapacitated(var/incapacitation_flags = INCAPACITATION_DEFAULT)
	// Held still while they leave for another land (travel_hold.dm).
	if (travel_held())
		return TRUE

	if ((incapacitation_flags & (INCAPACITATION_DISABLED|INCAPACITATION_DISABLED_NO_REST)) && (stat || paralysis || stunned || weakened || sleeping || (status_flags & FAKEDEATH)))
		return TRUE

	if ((incapacitation_flags & INCAPACITATION_DISABLED) && resting)
		return TRUE

	if ((incapacitation_flags & INCAPACITATION_RESTRAINED) && restrained())
		return TRUE

	if ((incapacitation_flags & (INCAPACITATION_BUCKLED_PARTIALLY|INCAPACITATION_BUCKLED_FULLY)))
		var/buckling = buckled()
		if (buckling >= PARTIALLY_BUCKLED && (incapacitation_flags & INCAPACITATION_BUCKLED_PARTIALLY))
			return TRUE
		if (buckling == FULLY_BUCKLED && (incapacitation_flags & INCAPACITATION_BUCKLED_FULLY))
			return TRUE

	return FALSE

#undef UNBUCKLED
#undef PARTIALLY_BUCKLED
#undef FULLY_BUCKLED

/// Returns TRUE when this mob is restrained. Always FALSE by default.
/mob/proc/restrained()
	return FALSE

/// Points this mob's client view at A, or back at the mob itself when A is not usable.
/mob/proc/reset_view(atom/A)
	if(!client)
		return
	var/atom/new_eye = loc
	var/new_perspective = EYE_PERSPECTIVE
	if(istype(A, /atom/movable))
		new_eye = A
	else if(isturf(loc))
		new_eye = client.mob
		new_perspective = MOB_PERSPECTIVE
	// Passive interfaces call this every vision update. Keep published trees
	// intact when the requested camera is already active.
	if(client.eye == new_eye && client.perspective == new_perspective)
		return
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_invalidate(src)
	#endif
	client.eye = new_eye
	client.perspective = new_perspective
	return


/// Opens the inventory view of this mob for user. Does nothing by default.
/mob/proc/show_inv(mob/user as mob)
	return



/// Verb that interacts with a nearby mob, object or turf as if clicking it.
/mob/verb/interact(atom/A as mob|obj|turf in view(1))
	set name = "Interact"
	set category = "IC"
	if(!A) return
	if (ishuman(src))
		if(within_reach(src, A))
			src.ClickOn(A)
		else
			A.examine(src)

///mob verbs are faster than object verbs. See http://www.byond.com/forum/?post=1326139&page=2#comment8198716 for why this isn't atom/verb/examine()
/mob/verb/examinate(atom/A as mob|obj|turf in view())
	set name = "Examine"
	set category = "IC"
	if(!A) return
	if (!los_read_allowed(src, A, "examine"))
		return

	if ((is_blind(src) || stat) && !isobserver(src))
		to_chat(src, SPAN_NOTICE("Something is there but you can't see it."))
		return TRUE

	// changing direction counts as a movement, so don't do it unless we have to - Kachnov
	if (!CIV13_GEOMETRIC_LOS_CORE && dir != get_dir(src,A))
		face_atom(A)
	//A.visible_message("<small>[A] looks at [src].</small>")//Doesn't work for everything yet.
	var/datum/chat/C = client?.chat
	if (!C?.is_ready || C.examine_lines)
		C?.flush_examine()
		examine_details(A)
		return

	// If an override sleeps, the waitfor=FALSE helper returns here at its
	// first yield. Close the capture before another verb or message can run.
	var/list/result = list(FALSE)
	C.examine_lines = list()
	examine_chat_details(A, result)
	var/list/lines = C.examine_lines
	C.examine_lines = null
	if (!lines)
		return
	if (result[1] && lines.len > 1 && C.is_ready && client?.chat == C && C.send_examine(lines))
		return
	for (var/line in lines)
		C.send_message(line)

/// Examines A for this mob and sets the first entry of result to TRUE when done.
/mob/proc/examine_chat_details(atom/A, list/result)
	set waitfor = FALSE
	examine_details(A)
	result[1] = TRUE

/// Makes this mob examine A and offers a crafting reference link for it.
/mob/proc/examine_details(atom/A)
	A.examine(src)
	if (isturf(A) || istype(A, /obj/covers))
		build_marker_examine(src, get_turf(A)) // what is marked out there (build_markers.dm)
	if (A && !QDELETED(A))
		crafting_atlas_reference.examine_link(src, A)

/// Collects the mobs being grabbed by or grabbing this mob into list container L, filtered by flag.
/mob/proc/ret_grab(obj/effect/list_container/mobl/L as obj, flag)
	if ((!( istype(l_hand, /obj/item/weapon/grab) ) && !( istype(r_hand, /obj/item/weapon/grab) )))
		if (!( L ))
			return null
		else
			return L.container
	else
		if (!( L ))
			L = new /obj/effect/list_container/mobl( null )
			L.container += src
			L.master = src
		if (istype(l_hand, /obj/item/weapon/grab))
			var/obj/item/weapon/grab/G = l_hand
			if (!( L.container.Find(G.affecting) ))
				L.container += G.affecting
				if (G.affecting)
					G.affecting.ret_grab(L, TRUE)
		if (istype(r_hand, /obj/item/weapon/grab))
			var/obj/item/weapon/grab/G = r_hand
			if (!( L.container.Find(G.affecting) ))
				L.container += G.affecting
				if (G.affecting)
					G.affecting.ret_grab(L, TRUE)
		if (!( flag ))
			if (L.master == src)
				var/list/temp = list(  )
				temp += L.container
				//L = null
				qdel(L)
				return temp
			else
				return L.container
	return

/// Verb that uses the held object, or the active hand item.
/mob/verb/mode()
	set name = "Activate Held Object"
	set category = null
	set src = usr
	if (usr == src && client)
		client.agent_human_input()
	if (travel_hold_input(src))
		return
	if (ishuman(src))
		var/mob/living/human/H = src
		//ball possession, kick
		if (H.football && istype(H.shoes, /obj/item/clothing/shoes/football))
			H.football_shoot(null)
		//no ball & GK, pick ball up
		else if (!H.football)
			if (H.gloves && istype(H.gloves, /obj/item/clothing/gloves/goalkeeper))
				H.football_gk_pickup()
		//no ball, tackle
			else if (H.shoes && istype(H.shoes, /obj/item/clothing/shoes/football) && H.stats["stamina"][1] >= 15) //proceed to tackle whoever is in front
				H.football_tackle()
	if (hand)
		var/obj/item/W = l_hand
		if (W)
			if (ishuman(src))
				var/mob/living/human/user = src
				user.limb_use(W)
			W.attack_self(src)
			update_inv_l_hand()
	else
		var/obj/item/W = r_hand
		if (W)
			if (ishuman(src))
				var/mob/living/human/user = src
				user.limb_use(W)
			W.attack_self(src)
			update_inv_r_hand()
	return


/// Verb that triggers the secondary action of the held object.
/mob/verb/secondary_action()
	set name = "Activate Secondary Object"
	set category = null
	set src = usr
	if (ishuman(src))
		var/mob/living/human/H = src
		//ball possession, pass to nearest
		if (H.football && H.shoes && istype(H.shoes, /obj/item/clothing/shoes/football)) //if we have the ball, pass it to nearest friendly player
			H.football_pass()
		//no ball, pressure nearest player with ball
		else if (!H.football && H.shoes && istype(H.shoes, /obj/item/clothing/shoes/football))
			H.football_pressure(null)
	if (hand)
		var/obj/item/W = l_hand
		if (W)
			W.secondary_attack_self(src)
			update_inv_l_hand()
	else
		var/obj/item/W = r_hand
		if (W)
			W.secondary_attack_self(src)
			update_inv_r_hand()
	return


/// Verb that shows the player's personal notes.
/mob/verb/memory()
	set name = "Notes"
	set category = "IC"
	if (mind)
		mind.show_memory(src)
	else
		to_chat(src, "The game appears to have misplaced your mind datum, so we can't show you your notes.")


/// Verb that adds msg to the player's personal notes.
/mob/verb/add_memory(msg as message)
	set name = "Add Note"
	set category = "IC"

	msg = replacetext(msg, "<i>", "")
	msg = replacetext(msg, "</i>", "")
	msg = replacetext(msg, "<b>", "")
	msg = replacetext(msg, "</b>", "")

	msg = sanitize(msg)

	if (mind)
		mind.store_memory(msg)

/// Replaces the text replacing with replacewith in this mob's stored notes.
/mob/proc/replace_memory(replacing, replacewith)
	if (isnum(replacing))
		replacing = num2text(replacing)
	if (isnum(replacewith))
		replacewith = num2text(replacewith)
	if (mind && mind.memory)
		mind.memory = replacetext(mind.memory, replacing, replacewith)
		return TRUE
	return FALSE

/// Appends msg, stripped of formatting tags and length limited, to this mob's notes, optionally showing them in a popup.
/mob/proc/store_memory(msg as message, popup, sane = TRUE)
	msg = copytext(msg, TRUE, MAX_MESSAGE_LEN)

	msg = replacetext(msg, "<i>", "")
	msg = replacetext(msg, "</i>", "")
	msg = replacetext(msg, "<b>", "")
	msg = replacetext(msg, "</b>", "")

	if (sane)
		msg = sanitize(msg)

	if (length(memory) == 0)
		memory += msg
	else
		memory += "<br>[msg]"

	if (popup)
		memory()

/// Adds note to the given section of this mob's notes. Does nothing without a mind.
/mob/proc/add_note(section, note)
	if (!mind)
		return
	return mind.add_note(section, note)

/// Removes note from the given section of this mob's notes. Does nothing without a mind.
/mob/proc/remove_note(section, note)
	if (!mind)
		return
	return mind.remove_note(section, note)

/// Erases all of this mob's notes. Does nothing without a mind.
/mob/proc/wipe_notes()
	if (!mind)
		return
	return mind.wipe_notes()

/// Lets the player set the flavor text shown when their character is examined.
/mob/proc/update_flavor_text()
	set src in usr
	if (usr != src)
		to_chat(usr, "No.")
		return
	var/current = flavor_text ? html_decode(flavor_text) : default_flavor_text()
	var/response = player_input(usr, "Set the flavour text people see when they examine you. Placeholders fill in from your current look: \[hair], \[hair color], \[hair style], \[beard], \[eye color], \[skin], \[age], \[age years], and \[he], \[his], \[him], \[is], \[has] (capitalise the first letter for a capital). Leave it empty to show the default description.", "Flavour Text", current, "message", null, TRUE)
	if (isnull(response))
		return
	var/msg = sanitize(response, extra = FALSE) || ""

	// Saving the unchanged default keeps following the default as it is improved.
	if (msg == html_encode(default_flavor_text()))
		msg = ""
	flavor_text = msg
	to_chat(usr, SPAN_NOTICE("Flavour text set. Others now see: [shown_flavor_text() || "nothing"]"))

/// Verb that opens the flavour text editor for the player's own character.
/mob/living/human/verb/set_flavour_text()
	set name = "Set Flavour Text"
	set category = "IC"
	set desc = "Write how others see your character when they examine you."
	update_flavor_text()

/// Returns the flavor text for this mob, shortened for display, or an empty string when none is set.
/mob/proc/print_flavor_text()
	var/shown = shown_flavor_text()
	if (!shown)
		return ""
	// Storage is HTML-encoded; measure the visible text, not entity bytes.
	var/msg = trim(replacetext(html_decode(shown), "\n", " "))
	if (!msg)
		return ""
	if (length_char(msg) <= 200)
		return "<span class = 'notice'>[html_encode(msg)]</span>"
	var/preview = html_encode(copytext_char(msg, 1, 197))
	return "<span class = 'notice'>[preview]... <a href='byond://?src=\ref[src];flavor_more=1'>More...</a></span>"

/*
/// Verb that opens the help window.
/mob/verb/help()
	set name = "Help"
	show_browse(src, 'html/help.html', "window=help")
	return
*/

/// Verb that lets a player abandon their mob and return to the lobby, when respawn is allowed.
/mob/verb/abandon_mob()
	set name = "Respawn"
	set category = "IC"

	if (!( global.config.abandon_allowed ))
		to_chat(src, SPAN_NOTICE("Respawn is disabled."))
		return

	if ((src.stat != DEAD || !( global.ticker )))
		to_chat(src, SPAN_NOTICE("<b>You must be dead to use this!</b>"))
		return

	if (spirit_wait_blocks()) // spirit_wait.dm
		return

	if (spirit_return_to_gateway()) // spirit_wait.dm: lands behind a gateway send the dead there
		return

	show_browse(src, null, "window=memory")

	to_chat(src, "You can respawn now, enjoy your new life!")
	stop_ambience(src)

	log_game("[name]/[key] used abandon mob.")

	to_chat(src, SPAN_NOTICE("<b>Make sure to play a different character, and please roleplay correctly!</b>"))

	if (!client)
		log_game("[key] AM failed due to disconnect.")
		return
	client.screen.Cut()
	if (!client)
		log_game("[key] AM failed due to disconnect.")
		return

	announce_ghost_joinleave(client, FALSE)

	var/mob/new_player/M = new /mob/new_player()
	if (!client)
		log_game("[key] AM failed due to disconnect.")
		if (M)
			qdel(M)
		return

	M.key = key

	if (map && istype(map, /obj/map_metadata/wizard_boy))
		for (var/mob/living/human/O in human_mob_list)
			if (O && !QDELETED(O) && ishuman(O) && O.stat == DEAD && ckey(O.lastKnownCkey) == ckey(M.ckey))
				var/turf/O_turf = get_turf(O)
				if (O_turf)
					for (var/obj/item/weapon/material/magic/wand/W in storey_contents(O_turf, src))
						qdel(W)
				qdel(O)

	if (M.mind)
		M.mind.reset()
	return

/// Verb that lets a player or admin become an observer of the round.
/mob/verb/observe()
	set name = "Observe"
	set category = "OOC"
	var/is_admin = FALSE

	if (client.holder && (client.holder.rights & R_ADMIN))
		is_admin = TRUE
	else if (stat != DEAD || istype(src, /mob/new_player))
		to_chat(usr, SPAN_NOTICE("You must be observing to use this!"))
		return

	if (is_admin && stat == DEAD)
		is_admin = FALSE

	if (!is_admin && is_spirit_observer()) // spirit_observe.dm
		to_chat(usr, SPAN_WARNING("A spirit can't watch from afar. Use Haunt or Jump to Mob instead."))
		return

	var/list/names = list()
	var/list/namecounts = list()
	var/list/creatures = list()

	for (var/mob/M in sortAtom(mob_list))
		var/name = M.name
		if (names.Find(name))
			namecounts[name]++
			name = "[name] ([namecounts[name]])"
		else
			names.Add(name)
			namecounts[name] = TRUE

		creatures[name] = M

	client.perspective = EYE_PERSPECTIVE

	var/eye_name = null

	var/ok = "[is_admin ? "Admin Observe" : "Observe"]"
	eye_name = player_input(src, "Please, select a player!", ok, null, "anything", creatures, TRUE)

	if (!eye_name)
		return

	var/mob/mob_eye = creatures[eye_name]

	if (client && mob_eye)
		client.eye = mob_eye
		if (is_admin)
			client.adminobs = TRUE
			if (mob_eye == client.mob || client.eye == client.mob)
				client.adminobs = FALSE

/mob/Topic(href, href_list)
	if (href_list["mach_close"])
		if (usr == src)
			var/t1 = text("window=[href_list["mach_close"]]")
			unset_using_object()
			show_browse(src, null, t1)

	if (href_list["flavor_more"])
		if (src in view(usr))
			var/window_name = "flavor[ckey(name)]"
			var/legacy_snapshot = text("<HTML><HEAD><TITLE>[]</TITLE></HEAD><BODY><TT>[]</TT></BODY></HTML>", name, replacetext(shown_flavor_text(), "\n", "<BR>"))
			if (!hascall(src, "present_character_flavor_ui") || !call(src, "present_character_flavor_ui")(usr, legacy_snapshot))
				show_browse(usr, legacy_snapshot, "window=[window_name];size=500x200")
				onclose(usr, window_name)
	if (href_list["flavor_change"])
		if (usr == src)
			update_flavor_text()
//	..()
	return


/// Applies pain and damage effects to a human who is being dragged while badly hurt.
/mob/proc/pull_damage()
	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.health - H.halloss <= config.health_threshold_softcrit)
			for (var/name in H.organs_by_name)
				var/obj/item/organ/external/e = H.organs_by_name[name]
				if (e && H.lying)
					if (((e.status & ORGAN_BROKEN && !(e.status & ORGAN_SPLINTED)) || e.status & ORGAN_BLEEDING) && (H.getBruteLoss() + H.getBurnLoss() >= 100))
						return TRUE
		return FALSE

/mob/MouseDrop(mob/M as mob)
	..()
	if (M != usr) return
	if (usr == src) return
	if (!Adjacent(usr)) return
	show_inv(usr)


/// Verb that stops pulling whatever this mob is pulling.
/mob/verb/stop_pulling()

	set name = "Stop Pulling"
	set category = "IC"

	if (pulling)
		SET_LAZY_ON(pulling, pulledby, null)
		SET_LAZY(pulling, null)
		/*if (pullin)
			pullin.icon_state = "pull0"*/

/// Starts pulling AM if allowed, refusing anchored or otherwise unpullable things.
/mob/proc/start_pulling(var/atom/movable/AM)

	if ( !AM || !usr || src==AM || !isturf(loc) )	//if there's no person pulling OR the person is pulling themself OR the object being pulled is inside something: abort!
		return

	if (AM.anchored || istype(AM, /obj/item/football))
		to_chat(src, "<span class='warning'>It won't budge!</span>")
		return
	if (!ismob(AM) && barracks_safe_room_take_refused(src, AM)) // barracks_safe_rooms.dm
		return

	var/mob/M = AM
	if (ismob(AM))

		if (tree_melee_refused(src, AM))
			return
		if (isliving(AM))
			var/mob/living/sleeper = AM
			if (sleeper.offline_sleep_refuses(src))
				return

		if (!can_pull_mobs || !can_pull_size)
			to_chat(src, "<span class='warning'>It won't budge!</span>")
			return

		if ((mob_size < M.mob_size) && (can_pull_mobs != MOB_PULL_LARGER))
			to_chat(src, "<span class='warning'>It won't budge!</span>")
			return

		if ((mob_size == M.mob_size) && (can_pull_mobs == MOB_PULL_SMALLER))
			to_chat(src, "<span class='warning'>It won't budge!</span>")
			return

		// If your size is larger than theirs and you have some
		// kind of mob pull value AT ALL, you will be able to pull
		// them, so don't bother checking that explicitly.

		if (!ishuman(src))
			M.LAssailant = null
		else
			M.LAssailant = usr

	else if (isobj(AM))
		var/obj/I = AM
		if (I.magic_repo_id && I.magic_repo_move_refused(src)) // repository_wards.dm
			return
		if(!istype(I, /obj/structure/cannon/modern/voyage))
			if (!can_pull_size || can_pull_size < I.w_class || istype(I, /obj/item/football))
				to_chat(src, "<span class='warning'>It won't budge!</span>")
				return

	if (pulling)
		var/pulling_old = pulling
		stop_pulling()
		// Are we pulling the same thing twice? Just stop pulling.
		if (pulling_old == AM)
			return

	SET_LAZY(pulling, AM)
	SET_LAZY_ON(AM, pulledby, src)
	// It is about to be drawn on slides (human_tile_drag_slide). Set with its first step, this comes a tick late and it hops back.
	if (isobj(AM) && (!client || storey_of(src)))
		AM.animate_movement = NO_STEPS

	/*if (pullin)
		pullin.icon_state = "pull1"*/
/*
	if (ishuman(AM))
		var/mob/living/human/H = AM
		if (H.pull_damage())
			to_chat(src, SPAN_WARNING("<b>Pulling \the [H] in their current condition would probably be a bad idea.</b>"))
*/
	//Attempted fix for people flying away through space when cuffed and dragged.
	if (ismob(AM))
		var/mob/pulled = AM
		pulled.inertia_dir = FALSE

/// Returns whether this mob can use its hands. Returns nothing by default.
/mob/proc/can_use_hands()
	return

/// Returns TRUE when the acting user is conscious.
/mob/proc/is_active()
	return (0 >= usr.stat)

/// Returns TRUE when this mob is dead.
/mob/proc/is_dead()
	return stat == DEAD

/// Returns TRUE when this mob has a client and a mind.
/mob/proc/is_ready()
	return client && !!mind

/// Returns this mob's gender.
/mob/proc/get_gender()
	return gender

/// Shows message to this mob if it is conscious. Returns TRUE when shown.
/mob/proc/see(message)
	if (!is_active())
		return FALSE
	to_chat(src, message)
	return TRUE

/// Shows message to every mob that can see this mob's location.
/mob/proc/show_viewers(message)
	for (var/mob/M in viewers())
		M.see(message)

/// this CSS is terrible but its the only thing that works - Kachnov
/mob/proc/stat_header(title)
	return "<span style = 'font-size: 13px;'><small><b>[title]</b></small></span>"

/// Counts connected clients by where their mob is: lobby, alive in the world,
/// or anything else (ghosts, dead bodies). Every bucket comes from clients, so
/// the three numbers always add up to Players Online. Cached for the tick
/// because every connected client's Stat() asks for it.
/proc/client_population_breakdown()
	var/global/list/client_population_cache = null
	var/global/client_population_cached_at = -1
	if (client_population_cache && client_population_cached_at == world.time)
		return client_population_cache
	var/playing = 0
	var/observing = 0
	var/lobby = 0
	for (var/client/C in clients)
		var/mob/M = C.mob
		if (isnewplayer(M))
			lobby++
		else if (isliving(M) && M.stat != DEAD)
			playing++
		else
			observing++
	client_population_cache = list(playing, observing, lobby)
	client_population_cached_at = world.time
	return client_population_cache

/mob/Stat()
	..()
	. = (is_client_active(10 MINUTES))
	if (.)
		if (client.status_tabs && (client.add_stat_tab("Status") || client.statpanel_tab == "Status") && ticker)
			client.add_stat("<h3>Server</h3>")
			client.add_stat("<b>Players Online:</b>", "[clients.len]")
			var/list/population = client_population_breakdown()
			client.add_stat("<b>Playing, Observing, Lobby:</b>", "[population[1]], [population[2]], [population[3]]")
			client.add_stat("<b>Round Duration:</b>", roundduration2text_days())
			client.add_stat("<b>Game ID:</b>", "<b>[game_id]</b>")
			var/datum/host_countdown/planned_stop = host_countdown()
			var/planned_shutdown = planned_stop.status_text()
			if (planned_shutdown)
				client.add_stat("<b>Server [planned_stop.noun(planned_stop.kind)] in:</b>", "<font color='yellow'><b>[planned_shutdown]</b></font>")
			client.add_stat("")

			if (map && !map.civilizations)
				var/grace_period_string = ""
				for (var/faction in map.faction_organization)
					if (!list(BRITISH, PIRATES, INDIANS, PORTUGUESE, SPANISH, FRENCH, DUTCH, ITALIAN, CIVILIAN, ROMAN, GREEK, ARAB, JAPANESE, RUSSIAN, GERMAN, AMERICAN, FILIPINO, CHECHEN, CHINESE, FINNISH, NORWEGIAN, SWEDISH, DANISH, VIETNAMESE, POLISH, BLUEFACTION, REDFACTION).Find(faction))
						continue
					if (grace_period_string)
						grace_period_string += ", "
					if (!map.civilizations)
						if (map.last_crossing_block_status[faction])
							grace_period_string += "<font color='green'>[faction_const2name(faction,map.ordinal_age)] may cross</font>"
						else
							grace_period_string += "<font color='red'>[faction_const2name(faction,map.ordinal_age)] may not cross</font>"
					else
						if (map.last_crossing_block_status[faction])
							grace_period_string += "The grace wall has been removed."
						else
							grace_period_string += "The grace wall is in effect."

				client.add_stat("<b>Grace Period Status:</b>", grace_period_string)
				client.add_stat("<b>Round End Condition:</b>", map.current_stat_message())
			if (map)
				var/gmd = map.gamemode
				switch(map.gamemode)
					if ("Normal")
						gmd = "<font color='green'>Normal</font>"
					if ("Competitive")
						gmd = "<font color='yellow'>Competitive</font>"
					if ("Hardcore")
						gmd = "<font color='red'>Hardcore</font>"
				client.add_stat("<b>Map:</b>", map.title)
				client.add_stat("<b>Mode:</b>", gmd)
				client.add_stat("<b>Epoch:</b>", map.age)
				client.add_stat("<b>Season:</b>", get_season_with_progress())
				// At sea with no compass the wind is told against the bow (naval/sea_bearings.dm).
				client.add_stat("<b>Wind:</b>", sea_status_wind(src) || map.winddesc)
//				client.add_stat("Weather:", get_weather())
				client.add_stat("<b>Time of Day:</b>", get_time_of_day_with_progress())

			// give the client some information about how the server is running
			if (processes.ping_track && client)
				var/our_ping = ceil(client.last_ping)
				var/avg_ping = ceil(processes.ping_track.avg)
				if (clients.len == 1)
					avg_ping = our_ping
				client.add_stat("<b>Ping (Avg.):</b>", "[our_ping] ms ([avg_ping] ms)")
			client.add_stat("<b>Time Dilation (Avg.):</b>", processes.time_track ? "[ceil(processes.time_track.dilation)]% ([ceil(processes.time_track.stored_averages["dilation"])]%)" : "0% (0%)")

		if (client.holder && client.status_tabs)
			if ((client.add_stat_tab("Status") || client.statpanel_tab == "Status"))
				client.add_stat("")
				client.add_stat("<h3>Developer</h3>")
				if (processes.time_track && movementMachine)
					client.add_stat("<b>CPU (Avg.) (Mov. Sch. (Avg.)):</b>","[world.cpu]% ([ceil(processes.time_track.stored_averages["cpu"])]%) ([ceil(movementMachine.last_cpu)]% ([ceil(movementMachine.average_cpu)]%))")
					client.add_stat("<b>Tick Use (Avg.) (Mov. S0ch. (Avg.)):</b>","[ceil(world.tick_usage)]% ([ceil(processes.time_track.stored_averages["tick_usage"])]%) ([ceil(movementMachine.last_tick_usage)]% ([ceil(movementMachine.average_tick_usage)]%))")
				if (client.holder.rights & R_MOD)
					client.add_stat("<b>Location:</b>", "([x], [y], [z]) - [loc ? loc : "nullspace"]")
				client.add_stat("<b>Object Count:</b>","[world.contents.len] Datums")

/*
		if (client.holder && (client.holder.rights & R_DEBUG))
			client.add_stat_tab("Processes")
			if (processScheduler && client.statpanel_tab == "Processes")
				processScheduler.statProcesses(client)
*/

		if (listed_turf && client && client.status_tabs)
			if (!TurfAdjacent(listed_turf))
				listed_turf = null
			else
				if (client.add_stat_tab("Turf") || client.statpanel_tab == "Turf")
					client.add_stat("[listed_turf]")
					for (var/atom/A in storey_contents(listed_turf, src))
						if (!A.mouse_opacity)
							continue
						if (A.invisibility > see_invisible)
							continue
						if (is_type_in_list(A, shouldnt_see) || !A.name)
							continue
						client.add_stat("[A.name]")

		if (client && client.status_tabs && spell_list && spell_list.len)
			client.add_stat_tab("Spells")
			if (client.statpanel_tab == "Spells")
				var/obj/item/weapon/material/magic/wand/W = null
				if (ishuman(src))
					var/mob/living/human/H = src
					if (H.l_hand && istype(H.l_hand, /obj/item/weapon/material/magic/wand))
						W = H.l_hand
					else if (H.r_hand && istype(H.r_hand, /obj/item/weapon/material/magic/wand))
						W = H.r_hand

					if (W)
						client.add_stat("<b>Active Wand:</b>", "[W.name] ([W.charges]/[W.maxcharges] charges)")
						client.add_stat("<b>Active Spell:</b>", W.active_spell ? "<b>[W.active_spell.name]</b>" : "<i>None</i>")
					else
						client.add_stat("<b>Active Wand:</b>", "<span color='red'><i>None</i></span>")
						client.add_stat("<b>Active Spell:</b>", "<span color='red'><i>None</i></span>")
					client.add_stat("<b>Juice:</b>", "[H.juice] / [H.max_juice]")
					client.add_stat("")

				var/list/usable = list()
				var/magic_lvl = 0
				if (ishuman(src))
					var/mob/living/human/H = src
					magic_lvl = H.getStat("magic")

				for (var/datum/spell/S in spell_list)
					if (magic_lvl >= S.skill_level)
						usable += S

				if (usable.len)
					client.add_stat("<h3>Available Spells</h3>")
					for (var/datum/spell/S in usable)
						client.add_stat(S.name, "<i>[S.description]</i> (<b>Level</b> <span style='color:#00e9ff'>[S.skill_level]</span>, <b>Cost:</b> <span style='color:red'>[S.juice_cost] juice</span>, <b>Cast time:</b> <span style='color:#fff800'>[S.cast_time/10] secs</span>)")
				else
					client.add_stat("No spells available.")

// facing verbs
/// Returns TRUE when this mob is able to turn to face a direction.
/mob/proc/canface()
	if (!canmove)						return FALSE
	if (stat)							return FALSE
	if (anchored)						return FALSE
	if (transforming)						return FALSE
	return TRUE

/// Returns TRUE when this mob is incapacitated in a way that stops it from standing.
/mob/proc/cannot_stand()
	return incapacitated(INCAPACITATION_DEFAULT & (~INCAPACITATION_RESTRAINED))

///Updates canmove, lying and icons. Could perhaps do with a rename but I can't think of anything to describe it.
/mob/proc/update_canmove()
	if(cannot_stand() && using_object && istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
		var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = using_object
		HMG.stopped_using(src)

	var/gallows = FALSE
	var/turf/here = get_turf(src)
	for (var/obj/structure/noose/N in here) // any storey: they are the one on it
		if (N.hanging == src)
			lying = FALSE
			canmove = FALSE
			anchored = TRUE
			gallows = TRUE
			prone = FALSE
			update_icons()
	for (var/obj/structure/gallows/G in here) // any storey: they are the one on it
		if (G.hanging == src)
			lying = FALSE
			canmove = FALSE
			anchored = TRUE
			gallows = TRUE
			prone = FALSE
			update_icons()
	for (var/obj/structure/cross/G in here) // any storey: they are the one on it
		if (G.hanging == src)
			lying = FALSE
			canmove = FALSE
			anchored = TRUE
			gallows = TRUE
			prone = FALSE
			update_icons()
	for (var/obj/structure/pillory/G in here) // any storey: they are the one on it
		if (G.hanging == src)
			lying = FALSE
			canmove = FALSE
			anchored = TRUE
			gallows = TRUE
			prone = FALSE
			update_icons()
	for (var/obj/structure/post_execution/G in here) // any storey: they are the one on it
		if (G.hanging == src)
			lying = FALSE
			canmove = FALSE
			anchored = TRUE
			gallows = TRUE
			prone = FALSE
			update_icons()
	if (!gallows)
		var/choked = FALSE
		if (isliving(src))
			var/mob/living/L = src
			if (L.choked_by)
				choked = TRUE
		if (choked)
			anchored = TRUE
			canmove = FALSE
			lying = FALSE
		else if (buckled)
			anchored = TRUE
			canmove = FALSE
			if (istype(buckled))
				if (buckled.buckle_lying != -1)
					lying = buckled.buckle_lying
				if (buckled.buckle_movable)
					anchored = FALSE
					canmove = TRUE

		else if (cannot_stand())
			lying = TRUE
			canmove = FALSE
			facing_dir = null
		else if (stunned)
			canmove = FALSE
		else if (captured)
			anchored = TRUE
			canmove = FALSE
			lying = FALSE
		else
			lying = FALSE
			canmove = TRUE
			anchored = FALSE
	if (lying || prone)
		density = FALSE
		anchored = FALSE
	//	if (l_hand) unEquip(l_hand)
	//	if (r_hand) unEquip(r_hand)
	else
		density = initial(density)

	for (var/obj/item/weapon/grab/G in grabbed_by)
		if (G.state >= GRAB_AGGRESSIVE && !G.hand_partner)
			canmove = FALSE
			break

	//Temporarily moved here from the various life() procs
	//I'm fixing stuff incrementally so this will likely find a better home.
	//It just makes sense for now. ~Carn
	if ( update_icon )	//forces a full overlay update
		update_icon = FALSE
		regenerate_appearance()
	else if ( lying != lying_prev )
		update_icons()

	return canmove

/// Per-tick life processing hook. Does nothing by default.
/mob/proc/Life()
	return

/// Turns this mob to face ndir, and any chair it is buckled to. Returns FALSE when it cannot turn.
/mob/proc/facedir(var/ndir)
	// What this mob rides may take a facing key for itself (an orbit pod strafes).
	if (buckled && buckled.rider_face(src, ndir))
		return TRUE
	// Driving a one-tile vehicle, Ctrl and a direction squares it with the grid (craft/vehicle_free_steer.dm).
	var/mob/living/human/H = src
	if (istype(H) && H.driver && H.driver_vehicle && H.driver_vehicle.free_steer_align(H, ndir))
		return TRUE
	// Agent-driven characters have no client (code/modules/agent_control).
	if (!canface() || (client && (client.moving || world.time < client.move_delay)))
		return FALSE
	set_dir(ndir)
	if (buckled && buckled.buckle_movable)
		buckled.set_dir(ndir)
	if (client)
		client.move_delay = world.time + movement_delay()
	update_vision_cone()
	return TRUE


/// Hidden verb that turns this mob to face east.
/mob/verb/eastface()
	set hidden = TRUE
	if (usr == src && client)
		client.agent_human_input()
	return facedir(client.client_dir(EAST))


/// Hidden verb that turns this mob to face west.
/mob/verb/westface()
	set hidden = TRUE
	if (usr == src && client)
		client.agent_human_input()
	return facedir(client.client_dir(WEST))


/// Hidden verb that turns this mob to face north.
/mob/verb/northface()
	set hidden = TRUE
	if (usr == src && client)
		client.agent_human_input()
	return facedir(client.client_dir(NORTH))


/// Hidden verb that turns this mob to face south.
/mob/verb/southface()
	set hidden = TRUE
	if (usr == src && client)
		client.agent_human_input()
	return facedir(client.client_dir(SOUTH))


///This might need a rename but it should replace the can this mob use things check
/mob/proc/IsAdvancedToolUser()
	return FALSE

/// Returns the embedded items on this mob whose size is above class.
/mob/proc/get_visible_implants(var/class = FALSE)
	var/list/visible_implants = list()
	for (var/obj/item/O in embedded)
		if (O.w_class > class)
			visible_implants += O
	return visible_implants

/// Returns TRUE when this mob has embedded items that need processing.
/mob/proc/embedded_needs_process()
	return (embedded.len > 0)

mob/proc/yank_out_object()
	set category = null
	set name = "Yank out object"
	set desc = "Remove an embedded item at the cost of bleeding and pain."
	set src in view(1)

	if (!isliving(usr) || !usr.canClick())
		return
	if (loft_reach_refused(usr, src))
		return
	usr.setClickCooldown(20)

	if (usr.stat == TRUE)
		to_chat(usr, "You are unconscious and cannot do that!")
		return

	if (usr.restrained())
		to_chat(usr, "You are restrained and cannot do that!")
		return

	var/mob/S = src
	var/mob/U = usr
	var/list/valid_objects = list()
	var/self = null

	if (S == U)
		self = TRUE // Removing object from yourself.

	valid_objects = get_visible_implants(0)
	if (!valid_objects.len)
		if (self)
			to_chat(src, "You have nothing stuck in your body that is large enough to remove.")
		else
			to_chat(U, "[src] has nothing stuck in their wounds that is large enough to remove.")
		return

	var/obj/item/weapon/selection = player_input(usr, "What do you want to yank out?", "Embedded objects", null, "anything", valid_objects, FALSE)

	if (self)
		to_chat(src, SPAN_WARNING("You attempt to get a good grip on [selection] in your body."))
	else
		to_chat(U, SPAN_WARNING("You attempt to get a good grip on [selection] in [S]'s body."))

	if (!do_mob(U, S, 30))
		return
	if (!selection || !S || !U)
		return
	if (!(selection in get_visible_implants(0))) // pulled out while we were getting a grip
		return

	if (self)
		visible_message(SPAN_WARNING("<b>[src] rips [selection] out of their body.</b></span>"))
		to_chat(usr, SPAN_WARNING("You rip [selection] out of your body."))
	else
		visible_message(SPAN_WARNING("<b>[usr] rips [selection] out of [src]'s body.</b></span>"))
		to_chat(usr, SPAN_WARNING("[usr] rips [selection] out of your body."))
	valid_objects = get_visible_implants(0)
	if (valid_objects.len == TRUE) //Yanking out last object - removing verb.
		verbs -= /mob/proc/yank_out_object	

	if (ishuman(src))
		var/mob/living/human/H = src
		var/obj/item/organ/external/affected

		for (var/obj/item/organ/external/organ in H.organs) //Grab the organ holding the implant.
			for (var/obj/item/O in organ.implants)
				if (O == selection)
					affected = organ

		if (!affected) // already pulled out by someone else
			return
		affected.implants -= selection
		LAZYREMOVE(affected.embedded_items, selection)
		H.shock_stage+=20
		affected.take_damage((selection.w_class * 3), FALSE, FALSE, TRUE, "Embedded object extraction")

		if (prob(selection.w_class * 5)) //I'M SO ANEMIC I COULD JUST -DIE-.
			var/datum/wound/internal_bleeding/I = new (min(selection.w_class * 5, 15), src)
			affected.wounds += I
			H.custom_pain("Something tears wetly in your [affected] as [selection] is pulled free!", 30)

		if (ishuman(U))
			var/mob/living/human/human_user = U
			human_user.bloody_hands(H)

	selection.forceMove(get_turf(src))
	if (!(U.l_hand && U.r_hand))
		U.put_in_hands(selection)

	for (var/obj/item/weapon/O in pinned)
		if (O == selection)
			pinned -= O
		if (!pinned.len)
			anchored = FALSE
	return TRUE

/// Ticks down this mob's temporary status effects such as stun, weakness, stuttering and slurring.
/mob/living/proc/handle_statuses()
	handle_stunned()
	handle_weakened()
	handle_stuttering()
	handle_silent()
	handle_drugged()
	handle_slurring()
	handle_lisp()

/// Counts down one tick of stun and returns the remaining stun.
/mob/living/proc/handle_stunned()
	if (stunned)
		AdjustStunned(-1)
	return stunned

/// Counts down one tick of weakness and returns the remaining weakness.
/mob/living/proc/handle_weakened()
	if (weakened)
		weakened = max(weakened-1, 0)	//before you get mad Rockdtben: I done this so update_canmove isn't called multiple times
	return weakened

/// Counts down one tick of stuttering, keeping it maxed for stutterers, and returns the remainder.
/mob/living/proc/handle_stuttering()
	if (find_trait("Stutter"))
		stuttering = 10
	else if (stuttering)
		stuttering = max(stuttering-1, 0)
	return stuttering

/// Counts down one tick of enforced silence and returns the remainder.
/mob/living/proc/handle_silent()
	if (silent)
		silent = max(silent-1, 0)
	return silent

/// Counts down one tick of the drugged effect and returns the remainder.
/mob/living/proc/handle_drugged()
	if (druggy)
		druggy = max(druggy-1, 0)
	return druggy

/// Counts down one tick of slurred speech and returns the remainder.
/mob/living/proc/handle_slurring()
	if (slurring)
		slurring = max(slurring-1, 0)
	return slurring

/// Returns whether this mob is lisping. Always FALSE by default.
/mob/living/proc/handle_lisp()
	return FALSE

/// Counts down one tick of paralysis and returns the remainder.
/mob/living/proc/handle_paralysed() // Currently only used by simple_animal.dm, treated as a special case in other mobs
	if (paralysis)
		AdjustParalysis(-1)
	return paralysis


/// Refreshes this mob's icon. Does nothing by default.
/mob/proc/updateicon()
	return

/// Verb that lets a human choose a direction to keep facing.
/mob/verb/face_direction()

	set name = "Face-Direction"
	set category = "IC"
	set src = usr
	if (usr == src && client)
		client.agent_human_input()
	if (!ishuman(usr)) // Prevents ghosts from using this verb, it doesn't even set their face_dir as a ghost, so it just leads to unexpec-bugs down the line.
		to_chat(usr, SPAN_WARNING("You must be human to use this verb."))
		return

	set_face_dir()

	if (!facing_dir)
		to_chat(usr, "You are no longer facing anything.")
	else
		to_chat(usr, "You are now facing [dir2text(facing_dir)].")
	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.HUDneed.Find("fixeye"))
			var/obj/screen/tactic/I = H.HUDneed["fixeye"]
			I.update_icon()

/// Locks this mob to face newdir, or clears the lock when newdir is already locked or empty.
/mob/proc/set_face_dir(var/newdir)
	if (!isnull(facing_dir) && newdir == facing_dir)
		facing_dir = null
	else if (newdir)
		set_dir(newdir)
		facing_dir = newdir
	else if (facing_dir)
		facing_dir = null
	else
		set_dir(dir)
		facing_dir = dir
	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.HUDneed.Find("fixeye"))
			var/obj/screen/tactic/I = H.HUDneed["fixeye"]
			I.update_icon()

/mob/set_dir()
	if (facing_dir)
		if (!canface() || lying || prone || buckled || restrained())
			facing_dir = null
		else if (dir != facing_dir)
			return ..(facing_dir)
	else
		return ..()

/// Sets this mob's stat to new_stat. Returns TRUE when it changed.
/mob/proc/set_stat(new_stat)
	. = stat != new_stat
	stat = new_stat

/// Hidden verb that locks this mob's facing to north.
/mob/verb/northfaceperm()
	set hidden = TRUE
	set_face_dir(client.client_dir(NORTH))

/// Hidden verb that locks this mob's facing to south.
/mob/verb/southfaceperm()
	set hidden = TRUE
	set_face_dir(client.client_dir(SOUTH))

/// Hidden verb that locks this mob's facing to east.
/mob/verb/eastfaceperm()
	set hidden = TRUE
	set_face_dir(client.client_dir(EAST))

/// Hidden verb that locks this mob's facing to west.
/mob/verb/westfaceperm()
	set hidden = TRUE
	set_face_dir(client.client_dir(WEST))

/// Adjusts ear damage. Does nothing by default.
/mob/proc/adjustEarDamage()
	return

/// Sets ear damage. Does nothing by default.
/mob/proc/setEarDamage()
	return

//Throwing stuff

/// Switches throw mode on or off.
/mob/proc/toggle_throw_mode()
	if (in_throw_mode)
		throw_mode_off()
	else
		throw_mode_on()

/// Turns throw mode off.
/mob/proc/throw_mode_off()
	in_throw_mode = FALSE


/// Turns throw mode on.
/mob/proc/throw_mode_on()
	in_throw_mode = TRUE


/// Swaps the active hand. Does nothing by default.
/mob/proc/swap_hand()
	return
