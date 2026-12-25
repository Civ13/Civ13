var/global/list/image/ghost_darkness_images = list() //this is a list of images for things ghosts should still be able to see when they toggle darkness
var/global/list/image/ghost_sightless_images = list() //this is a list of images for things ghosts should still be able to see even without ghost sight

/mob/observer/ghost
	name = "ghost"
	desc = "It's a g-g-g-g-ghooooost!" //jinkies!
	icon = 'icons/mob/mob.dmi'
	icon_state = "ghost2"
	canmove = FALSE
	blinded = FALSE
	anchored = TRUE	//  don't get pushed around
	var/can_reenter_corpse
	var/started_as_observer //This variable is set to TRUE when you enter the game as an observer.
							//If you died in the game and are a ghsot - this will remain as null.
							//Note that this is not a reliable way to determine if admins started as observers, since they change mobs a lot.
	universal_speak = TRUE
	var/atom/movable/following = null
	var/admin_ghosted = FALSE
	var/tmp/admin_sight_selected = FALSE
	var/anonsay = FALSE
	var/ghostvision = TRUE //is the ghost able to see things humans can't?
	var/seedarkness = TRUE

	incorporeal_move = TRUE

	var/original_icon = null
	var/list/original_overlays = list()

	//ghostcombat stuff
	var/combatmode = "melee"
	var/last_revive_notification = null // world.time of last notification, used to avoid spamming players from defibs or cloners.

/mob/observer/ghost/New(mob/body)
	see_in_dark = 100

	var/turf/T
	if (ismob(body))
		T = get_turf(body)				//Where is the body located?
		attack_log = body.attack_log	// Share history with the body; retirement updates this same list.

		if (ishuman(body))
			icon = body:stand_icon
			overlays = body:overlays_standing
			original_icon = icon
			original_overlays = body:overlays_standing
		else
			icon = body.icon
			icon_state = body.icon_state
			original_icon = icon(icon, icon_state)
			original_overlays = overlays

		alpha = 127

		gender = body.gender

		if (body.real_name)
			name = body.real_name
		else
			if (body && body.mind && body.mind.name)
				name = body.mind.name
			else
				if (gender == MALE)
					name = capitalize(pick(first_names_male)) + " " + capitalize(pick(last_names))
				else
					name = capitalize(pick(first_names_female)) + " " + capitalize(pick(last_names))

		mind = body.mind	//we don't transfer the mind but we keep a reference to it.

	if (!T)	T = get_turf(locate(1,1,multiz_top_z()))			//Safety in case we cannot find the body's position
	forceMove(T)

	if (!name)							//To prevent nameless ghosts
		name = capitalize(pick(first_names_male)) + " " + capitalize(pick(last_names))
	real_name = name
	if (ismob(body))
		body.client.pixel_x = 0 //Resets the pixel offset of the ghost
		body.client.pixel_y = 0

	..()

/mob/observer/ghost/Destroy()
	stop_following()
	spirit_hud_remove() // spirit_hud.dm
	if (spirit_sight) // spirit_observe.dm
		if (client)
			client.screen -= spirit_sight
		QDEL_NULL(spirit_sight)
	return ..()

/mob/observer/ghost/Topic(href, href_list)
	if (usr != src)
		return
	if (divine_topic(href_list)) // divine_sight.dm
		return
	if (liminal_creature_topic(href_list)) // playable_creatures.dm
		return
	if (href_list["track"])
		var/atom/movable/target = locate(href_list["track"])
		if (istype(target))
			ManualFollow(target)
		return
	if(href_list["reenter"])
		reenter_corpse()
		return
	if (href_list["respawn"])
		abandon_mob()

/mob/observer/ghost/attackby(obj/item/W, mob/user)
	return FALSE

/mob/observer/ghost/attack_ghost(mob/observer/ghost/user as mob)
	if (user.client && istype(user, /mob/observer/ghost))
		src.attack_hand(user)
		return
	..()

/*
/mob/observer/ghost/attack_hand(mob/user)
	if (istype(user, /mob/observer/ghost))
		var/mob/observer/ghost/G = user
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		var/attverb = pick("punches", "kicks", "slaps")
		for(var/mob/observer/ghost/NG in range(7,src))
			to_chat(NG, "<span class='notice'>[G] [attverb] \the [src]!</span>")
		user.do_attack_animation(src)
		src.ghostlife = max(0, src.ghostlife - 15)
		if (src.ghostlife <= 0)
			var/anim = "dust-ghost"
			to_chat(src, "<span class='warning'>Your ethereal self vaporizes!</span>")
			var/atom/movable/overlay/animation = null
			animation = new(loc)
			animation.icon_state = "blank"
			animation.icon = 'icons/mob/mob.dmi'
			animation.master = src
			animation.invisibility = INVISIBILITY_OBSERVER
			flick(anim, animation)
			src.forceMove(locate(1,1,1))
			src.ghostlife = 100
			spawn(15)
				if (animation)
					qdel(animation)
	else
		..()
*/

/mob/observer/ghost/Life()
	..()

	if (!loc) return FALSE
	if (!client) return FALSE
	ghost_updown_buttons_refresh() // storey_sight_filter.dm
	if (client.admin_player_view) // the mirrored player's HUD images stay
		return
	if (admin_sight_selected && !check_rights(R_ADMIN, FALSE, src))
		updateghostsight()
	// Only the storey it watches (storey_sight_filter.dm).
	ghost_storey_sight_update()

	if (client.images.len)
		for (var/image/hud in client.images)
			if (copytext(hud.icon_state,1,4) == "hud")
				client.images.Remove(hud)

/// Turns this mob's player into a ghost, optionally able to re-enter the old body. Returns the new ghost.
/mob/proc/ghostize(var/can_reenter_corpse = TRUE)
	// don't create bad ghosts - Kachnov
	if (!client)
		return

	if (!lastKnownCkey)
		return
	
	if (map && (map.campaign || map.ID == MAP_NATIONSRP_COLDWAR_CMP))
		if (!client.holder)
			to_chat(client, SPAN_WARNING("<font size=5>You cannot ghost in the campaign.</font>"))
			return

	show_browse(src, null, "window=memory")

	// remove weather sounds
	stop_rain_sound(src)
	// remove ambient sounds
	stop_ambience(src)
	if (map && map.battleroyale && map.announces_ghosts)
		to_chat(world, "<big><font color='red'><b>[client.ckey]</b> has died at ([x],[y])! <b>[alive_n_of_side(PIRATES)]</b> remaining.</font></big>")
	if (key)
		var/mob/observer/ghost/ghost = new(src)	//Transfer safety to observer spawning proc.
		ghost.can_reenter_corpse = can_reenter_corpse
		ghost.timeofdeath = stat == DEAD ? timeofdeath : world.time
		ghost.key = key
		ghost.spirit_leash() // spirit_wait.dm
		if (!(ghost.started_as_observer))
			to_chat(ghost, "<span class = 'good'><font size = 4>Or click <a href='?src=\ref[ghost];respawn=1'>THIS</a> button to respawn!</font></span>")
		if (ishuman(src))
			if (human_clients_mob_list.Find(src))
				human_clients_mob_list -= src
		return ghost

/mob/observer/ghost/can_use_hands()	return FALSE
/mob/observer/ghost/is_active()		return FALSE

/// Ghost verb that returns the player to their own body, if they still have one.
/mob/observer/ghost/verb/reenter_corpse()
	set category = "Ghost"
	set name = "Re-enter Corpse"
	if (!client)	return
	if (!(mind && mind.current && can_reenter_corpse))
		to_chat(src, "<span class='warning'>You have no body.</span>")
		return
	if (mind.current.key && copytext(mind.current.key,1,2)!="@")	//makes sure we don't accidentally kick any clients
		to_chat(usr, "<span class='warning'>Another consciousness is in your body... it is resisting you.</span>")
		return

	stop_following()
	divine_sight_stop() // divine_sight.dm
	mind.current.key = key
	mind.current.teleop = null

	if (!admin_ghosted)
		announce_ghost_joinleave(mind, FALSE, "They now occupy their body again.")

	mind.current.regenerate_appearance()

	// workaround for language bug that happens when you're spawned in
	var/mob/living/human/H = mind.current
	if (istype(H))
		if (!H.languages.Find(H.default_language))
			H.languages.Insert(1, H.default_language)
		human_clients_mob_list |= H
		if (config.allow_selfheal)
			H.verbs |= /mob/living/human/proc/selfheal
			H.verbs |= /mob/living/human/proc/selfrevive

	return TRUE

/// Ghost verb that follows the chosen mob around.
/mob/observer/ghost/verb/follow(input in observer_targets_for(usr)+"Cancel")
	set category = "Ghost"
	set name = "Haunt"
	set desc = "Follow and haunt someone."

	if (input != "Cancel")
		var/list/mobs = observer_targets()
		if (mobs[input])
			ManualFollow(mobs[input])

/// Ghost verb that hides or shows this ghost's sprite.
/mob/observer/ghost/verb/toggle_visibility()
	set category = "Ghost"
	set name = "Toggle Visibility"
	if (!icon)
		icon = original_icon
		overlays = original_overlays
		to_chat(src, "<span class = 'good'>You are now visible again.</span>")
	else
		icon = null
		overlays.Cut()
		to_chat(src, "<span class = 'good'>You are now invisible.</span>")

// This is the ghost's follow verb with an argument
/// Makes this ghost follow target, moving and turning with it.
/mob/observer/ghost/proc/ManualFollow(var/atom/movable/target)
	if (!target || target == following || target == src)
		return

	stop_following()
	following = target
	GLOB.moved_event.register(following, src, /atom/movable/proc/move_to_turf)
	GLOB.dir_set_event.register(following, src, /atom/proc/recursive_dir_set)
	GLOB.destroyed_event.register(following, src, /mob/observer/ghost/proc/stop_following)

	to_chat(src, "<span class='notice'>Now following \the [following].</span>")
	move_to_turf(following, following.loc, following.loc)

/// Stops this ghost following what it is following.
/mob/observer/ghost/proc/stop_following()
	if(following)
		to_chat(src, "<span class='notice'>No longer following \the [following]</span>")
		GLOB.moved_event.unregister(following, src)
		GLOB.dir_set_event.unregister(following, src)
		GLOB.destroyed_event.unregister(following, src)
		following = null

/// Ghost verb that teleports to the chosen mob.
/mob/observer/ghost/verb/jumptomob(target in observer_targets_for(usr) + "Cancel") //Moves the ghost instead of just changing the ghosts's eye -Nodrak
	set category = "Ghost"
	set name = "Jump to Mob"
	set desc = "Teleport to someone"

	if (target == "Cancel") // also prevents sending the observer to nullspace when there are no mobs
		return

	if (isghost(usr)) //Make sure they're an observer!

		if (!target)//Make sure we actually have a target
			return
		else
			var/mob/M = observer_targets()[target] //Destination mob
			var/turf/T = get_turf(M) //Turf of the destination mob
			if (!T)
				return
			stop_following()
			if (!forceMove(T) && arcane_anchor)
				to_chat(src, SPAN_NOTICE("They are beyond your reach."))

/mob/observer/ghost/memory()
	set hidden = TRUE
	to_chat(src, "<span class = 'red'>You are dead! You have no mind to store memory!</span>")

/mob/observer/ghost/add_memory()
	set hidden = TRUE
	to_chat(src, "<span class = 'red'>You are dead! You have no mind to store memory!</span>")

/mob/observer/ghost/Post_Incorpmove()
	stop_following()
	ghost_storey_sight_update() // storey_sight_filter.dm

/// Tries to take over animal M, if the server allows ghosts to possess animals. Returns TRUE on success.
/mob/observer/ghost/proc/try_possession(var/mob/living/M)
	if (!config.ghosts_can_possess_animals)
		to_chat(usr, "<span class='warning'>Ghosts are not permitted to possess animals.</span>")
		return FALSE
	if (!M.can_be_possessed_by(src))
		return FALSE
	return M.do_possession(src)

/mob/observer/ghost/canface()
	return TRUE

/// Returns TRUE when this mob can interact with things as an admin. Always FALSE by default.
/mob/proc/can_admin_interact()
	return FALSE

/mob/observer/ghost/can_admin_interact()
	return check_rights(R_ADMIN, FALSE, src)

/// Ghost verb that toggles seeing things only ghosts can see.
/mob/observer/ghost/verb/toggle_ghostsee()
	set name = "Toggle Ghost Vision"
	set desc = "Toggles your ability to see things only ghosts can see, like other ghosts"
	set category = "Ghost"
	ghostvision = !(ghostvision)
	updateghostsight()
	to_chat(usr, "You [(ghostvision?"now":"no longer")] have ghost vision.")

/// Ghost verb that toggles hearing animal noises from everywhere or only nearby.
/mob/observer/ghost/verb/toggle_animal_noises()
	set name = "Toggle Animal Noises"
	set desc = "Hear animal noises from everywhere, or only from animals near you"
	set category = "Ghost"
	if (!client)
		return
	var/hear_all = !is_preference_enabled(/datum/client_preference/ghost_animals)
	set_preference("CHAT_GHOSTANIMALS", hear_all)
	to_chat(src, "You now hear animal noises [hear_all ? "from everywhere" : "only from animals near you"].")

/// Ghost verb that toggles seeing in the dark.
/mob/observer/ghost/verb/toggle_darkness()
	set name = "Toggle Darkness"
	set category = "Ghost"
	if (admin_ghosted && client && check_rights(R_ADMIN, FALSE, src))
		client.toggle_admin_ghost_sight()
		return
	if (is_spirit()) // spirit_observe.dm
		spirit_refuse("see through the dark beyond a few steps")
		return
	seedarkness = !(seedarkness)
	updateghostsight()

/// Updates this ghost's sight and darkness settings to match its current vision options.
/mob/observer/ghost/proc/updateghostsight()
	if (client && client.admin_player_view)
		return
	// Drop sight flags the line-of-sight presenter lent before setting our own.
	los_height_sight_revoke(src)
	if (admin_sight_selected)
		if (admin_ghosted && client && check_rights(R_ADMIN, FALSE, src))
			// Removing these flags lets BYOND's normal wall opacity apply.
			sight = seedarkness ? initial(sight) & ~(SEE_TURFS|SEE_MOBS|SEE_OBJS) : initial(sight)
			see_in_dark = seedarkness ? 2 : 100
		else
			admin_sight_selected = FALSE
			seedarkness = TRUE
			sight = initial(sight)
			see_in_dark = 100
	if (!seedarkness)
		see_invisible = SEE_INVISIBLE_OBSERVER_NOLIGHTING
	else
		see_invisible = SEE_INVISIBLE_LIVING
	ghost_storey_see_level() // storey_sight_filter.dm

	update_lighting_plane()
	updateghostimages()
	// Seeing as a body adds or drops the living line-of-sight masks (los_lifecycle.dm).
	if (client)
		client.los_dirty = TRUE
		client.reconcile_geometric_los()

/// Updates the extra images this ghost sees, depending on its darkness and vision settings.
/mob/observer/ghost/proc/updateghostimages()
	if (!client)
		return
	client.images -= ghost_sightless_images
	client.images -= ghost_darkness_images
	if (!seedarkness)
		client.images |= ghost_sightless_images
		if (ghostvision)
			client.images |= ghost_darkness_images
	else if (seedarkness && !ghostvision)
		client.images |= ghost_sightless_images
	client.images -= ghost_image //remove ourself

/mob/observer/ghost/MayRespawn(var/feedback = FALSE, var/respawn_time = FALSE)
	if (!client)
		return FALSE
	if (mind && mind.current && mind.current.stat != DEAD && can_reenter_corpse)
		if (feedback)
			to_chat(src, "<span class='warning'>Your non-dead body prevent you from respawning.</span>")
		return FALSE

	var/timedifference = world.time - timeofdeath
	if (respawn_time && timeofdeath && timedifference < respawn_time MINUTES)
		var/timedifference_text = time2text(respawn_time MINUTES - timedifference,"mm:ss")
		to_chat(src, "<span class='warning'>You must have been dead for [respawn_time] minute\s to respawn. You have [timedifference_text] left.</span>")
		return FALSE

	return TRUE

/// Returns extra link text shown to ghosts for this atom. Nothing by default.
/atom/proc/extra_ghost_link()
	return

/mob/extra_ghost_link(var/atom/ghost)
	return null

/mob/observer/ghost/extra_ghost_link(var/atom/ghost)
	if (mind && mind.current)
		return "|<a href='byond://?src=\ref[ghost];track=\ref[mind.current]'>body</a>"

/// Returns an HTML follow link for target plus any extra ghost link text it provides.
/proc/ghost_follow_link(var/atom/target, var/atom/ghost)
	if ((!target) || (!ghost)) return
	. = "<a href='?src=\ref[ghost];track=\ref[target]'>follow</a>"
	. += target.extra_ghost_link(ghost)

// Lets a ghost know someone's trying to bring them back, and for them to get into their body.
// Mostly the same as TG's sans the hud element, since we don't have TG huds.
/// Tells this ghost they can be revived, with an optional message and sound. Rate limited to once per two minutes.
/mob/observer/ghost/proc/notify_revive(var/message, var/sound)
	if((last_revive_notification + 2 MINUTES) > world.time)
		return
	last_revive_notification = world.time
	if(message)
		to_chat(src, "<span class='ghostalert'><font size=4>[message]</font></span>")
	to_chat(src, "<span class='ghostalert'><a href=?src=\ref[src];reenter=1>(Click to re-enter)</a></span>")
	if(sound)
		SEND_SOUND(src, sound(sound))

/mob/observer/ghost/persistence_runtime_var(key)
	return key == "overlays" || key == "original_overlays" || key == "original_icon" || key == "ghost_image" || key == "icon" || ..()

/mob/observer/ghost/after_load()
	. = ..()
	icon = initial(icon)
	icon_state = initial(icon_state)
	overlays.Cut()
	original_icon = icon(icon, icon_state)
	original_overlays = list()
	if (ghost_image)
		ghost_image.appearance = src
		ghost_image.appearance_flags = RESET_ALPHA
