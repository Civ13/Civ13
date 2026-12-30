/obj/structure/simple_door
	name = "door"
	density = TRUE
	anchored = TRUE
	var/custom = FALSE //for customized locks in RP
	var/custom_code = 0 //for customized locks in RP
	var/locked = FALSE //for customized locks in RP
	var/next_attack_hand = -1 //cooldown for rattling, knocking and kicking

	var/override_material = FALSE
	var/override_opacity = FALSE
	var/tmp/door_list_index = 0

	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "metal"

	var/material/material
	var/state = FALSE //closed, TRUE == open
	var/isSwitchingStates = FALSE
	var/tmp/swing_token = 0 // counts closing swings, so one that was stopped does not finish
	var/hardness = TRUE
	var/basic_icon = "metal"

	health = 400
	var/initial_health = 400
	not_movable = TRUE
	not_disassemblable = TRUE

	//KEYPAD AND LOCKS
	var/locktype = "NONE" //NONE, KEYPAD, DNA, and LOCK.
	var/haslock = FALSE
	var/lockicon = "" //File
	var/lockstate = "" //Icon_state
	var/keycode

	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;keycode;haslock;custom;custom_code;locked;door_closer;closer_delay;door_wedge;inner_dir;panic_bar_side;fire_link_holding;door_features;door_feature_side;judas_open;pet_door_locked"

// The swing is a second's wait that no save keeps: saved half way, the door
// comes back as it stood before and works.
/obj/structure/simple_door/persistence_runtime_var(key)
	return key == "isSwitchingStates" || ..()

/obj/structure/simple_door/fire_act(temperature)
	var/dmg = round((temperature - 365)/20)
	if (temperature >= 380)
		dmg = max(dmg, 5)
	if (dmg > 0)
		dmg = max(1, round(dmg * door_fire_share()))
		health -= dmg
		if (istype(src, /obj/structure/simple_door/key_door))
			src:damage_display()
		if (health <= 0)
			qdel(src)

/obj/structure/simple_door/bullet_act(var/obj/item/projectile/P)
	var/damage = max(P.damage/2, 2)
	health -= damage
	visible_message("<span class = 'warning'>\The [src] is hit by \the [P.name]!</span>")
	if (istype(src, /obj/structure/simple_door/key_door))
		src:damage_display()
	if (health <= 0)
		qdel(src)

/// Lowers the door's hardness by the material's burn damage at this temperature, and breaks it if none is left.
/obj/structure/simple_door/proc/TemperatureAct(temperature)
	hardness -= material.combustion_effect(get_turf(src),temperature, 0.3)
	CheckHardness()

/obj/structure/simple_door/New(var/newloc, var/material_name)
	..()
	if (!override_opacity)
		opacity = TRUE
	update_material(material_name)
	door_list += src
	door_list_index = door_list.len
	if (mapped_lock)
		host_apply_mapped_lock(src)
	if (length(req_access) && !QDELETED(src)) // access.dm: a mapped door shows its card reader at once
		update_fitting_overlays()
	escape_dock_register() // station_shift.dm
	if (material)
		if (get_material_name() in list("wood", "bamboo"))
			flammable = TRUE
	if (!ground_placing)
		for(var/obj/roof/R in range(1,src))
			R.update_transparency(0)

/// Sets the door's material by name (default wall material), updating its hardness, icon and name. Deletes the door if the material is unknown.
/obj/structure/simple_door/proc/update_material(var/material_name)
	if (!material_name)
		material_name = DEFAULT_WALL_MATERIAL
	material = get_material_by_name(material_name)
	if (!material)
		qdel(src)
		return
	hardness = max(1,round(material.integrity/10))
	if (override_material)
		basic_icon = icon_state
	else
		icon_state = material.door_icon_base
		basic_icon = material.door_icon_base
		name = "[material.display_name] door"
		color = material.icon_colour
	if (!override_opacity)
		if (material.opacity < 0.5)
			opacity = FALSE
		else
			opacity = TRUE
	if (istype(src,/obj/structure/simple_door/key_door/anyone/doubledoor/steel/store_door))
		opacity = FALSE
	if (!ground_placing && isturf(loc))
		sun_wall_geometry_changed(loc)

/obj/structure/simple_door/get_material()
	return material

/obj/structure/simple_door/Bumped(atom/user)
	..()
	if (!state)
		return TryToSwitchState(user)
	return

/obj/structure/simple_door/attack_hand(mob/user as mob)
	if (state && !isSwitchingStates && door_fitting_hand(user))
		return TRUE
	if (!state && !isSwitchingStates && door_panic_release(user))
		TryToSwitchState(user)
		return TRUE
	if (!state && !isSwitchingStates && door_bar_hand(user))
		return TRUE
	if (!state && !isSwitchingStates && door_lock && ishuman(user) && user.a_intent == I_HELP && !lock_hand_access(src, user))
		door_rattle(user)
		return TRUE
	return door_intent_interact(user)

// Hand interactions follow intent: help opens the door (a locked door rattles
// instead), disarm and grab knock, harm kicks. An open door has nothing to knock
// on or kick, and closing needs no key, so every intent just tries to close it.
/// A hand click on the door by intent: help opens or rattles a locked door, disarm or grab knocks, harm kicks. An open door just closes.
/obj/structure/simple_door/proc/door_intent_interact(mob/user)
	if (!user || !istype(user) || isSwitchingStates)
		return FALSE
	if (state)
		return TryToSwitchState(user)
	if (user.a_intent == I_HELP)
		if (door_hand_locked(user))
			return door_rattle(user)
		return TryToSwitchState(user)
	if (user.a_intent == I_DISARM || user.a_intent == I_GRAB)
		return door_knock(user)
	return door_kick(user)

// Whether a bare hand can't open this door for this user.
/// Whether the door is locked against user's hand. A smart lock that admits user unlocks it first.
/obj/structure/simple_door/proc/door_hand_locked(mob/user)
	if (locked && smart_lock_admits(user))
		locked = FALSE
		playsound(src, 'sound/machines/click.ogg', 40, TRUE)
	return locked

// Shared cooldown so rattling, knocking and kicking can't be spammed.
// A stamp further ahead than one cooldown came from before a reboot.
/// Rate limit for knocks, kicks and rattles: TRUE at most once a second.
/obj/structure/simple_door/proc/door_noise_ready()
	if (next_attack_hand > world.time + 10)
		next_attack_hand = -1
	if (world.time < next_attack_hand)
		return FALSE
	next_attack_hand = world.time + 10
	return TRUE

/// user tries a locked door: message and locked sound. Rate limited.
/obj/structure/simple_door/proc/door_rattle(mob/user)
	if (!door_noise_ready())
		return FALSE
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_act("open door")
	user.visible_message(SPAN_NOTICE("[user] tries to open the door, but it's locked."), SPAN_WARNING("You try to open the door, but it's locked."))
	playsound(src, 'sound/machines/door_locked.ogg', 75, TRUE)
	return TRUE

/// user knocks; mobs nearby who cannot see user are told they hear a knock. Rate limited.
/obj/structure/simple_door/proc/door_knock(mob/user)
	if (!door_noise_ready())
		return FALSE
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_act("knock")
	user.visible_message(SPAN_NOTICE("[user] knocks at the door."), SPAN_NOTICE("You knock at the door."))
	for (var/mob/living/L in view(7, src))
		if (L != user && !viewers(7, L).Find(user))
			to_chat(L, SPAN_NOTICE("You hear a knock at the door."))
	playsound(src, "doorknock", 75, TRUE)
	return TRUE

/// user kicks the door, with a hit sound by material. Cosmetic only; rate limited.
/obj/structure/simple_door/proc/door_kick(mob/user)
	if (!door_noise_ready())
		return FALSE
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_act("kick")
	user.visible_message(SPAN_DANGER("[user] kicks the door!"), SPAN_DANGER("You kick the door!"))
	door_hit_sound()
	return TRUE

/// Plays the sound of a body or boot hitting the door, by its material.
/obj/structure/simple_door/proc/door_hit_sound()
	if (istype(material, /material/wood))
		playsound(src, 'sound/effects/wooddoorhit.ogg', 100)
	else if (istype(material, /material/paper))
		playsound(src, 'sound/effects/cardboardpunch.ogg', 100)
	else
		playsound(src, 'sound/effects/grillehit.ogg', 100)

/obj/structure/simple_door/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (air_group) return FALSE
	if (density && pet_door_admits(mover))
		return TRUE
	if (door_swinging_shut() && isliving(mover) && !mover.pulledby)
		return FALSE // someone dragged through goes with whoever drags them
	return !density

/// Whether the door is on its way shut, which keeps people out of the doorway. A trapdoor is a floor, so it never does.
/obj/structure/simple_door/proc/door_swinging_shut()
	return state && isSwitchingStates && !is_trapdoor()

/// Whether the door fills the opening in its wall in the views that show height: it is shut, or on its way shut and drawn so already.
/obj/structure/simple_door/proc/door_looks_shut()
	return density || door_swinging_shut()

/// Whether a person's weight can throw the door back open as it shuts. Machinery and guards that shut a door keep it going.
/obj/structure/simple_door/proc/door_can_be_flung()
	return door_swinging_shut() && !density && !brig_held && !escape_dock && !airlock_id

/obj/structure/simple_door/blast/door_can_be_flung()
	return FALSE

/obj/structure/simple_door/habitat_hatch/door_can_be_flung()
	return FALSE

/obj/structure/simple_door/key_door/anyone/blast/door_can_be_flung()
	return FALSE

/obj/structure/simple_door/key_door/anyone/blast_door/door_can_be_flung()
	return FALSE

/obj/structure/simple_door/key_door/faction_door/barracks/door_can_be_flung()
	return FALSE

/// Throws a closing door back open. Its closer, if it has one, tries again later.
/obj/structure/simple_door/proc/door_fling_open()
	if (!door_can_be_flung())
		return FALSE
	swing_token++ // the swing it was in is over
	isSwitchingStates = FALSE
	update_icon()
	flick("[basic_icon]opening", src)
	free_views_door_moved(src)
	door_hit_sound()
	door_schedule_close()
	return TRUE

/// Opens or closes the door for user if they may (canOpen, not handcuffed, not just bumped). Returns FALSE when refused.
/obj/structure/simple_door/proc/TryToSwitchState(atom/user)
	if (isSwitchingStates) return FALSE
	if (ismob(user) && canOpen(user))
		var/mob/M = user
		// A stamp in the future came from an older save, before world.time reset.
		if (user.last_bumped > world.time)
			user.last_bumped = FALSE
		if (user.last_bumped && world.time - user.last_bumped <= 60)
			return FALSE
		// Players, and agent characters and away workers, which play without a client.
		if (M.client || agent_character_for(M) || M.away_worked())
			if (ishuman(M))
				var/mob/living/human/C = M
				if (!C.handcuffed)
					C.limb_act("open door")
					SwitchState()
			else
				SwitchState()
	return TRUE


/// Closes an open door or opens a closed one, without access checks.
/obj/structure/simple_door/proc/SwitchState()
	if (state)
		Close()
	else
		Open()


/// Whether user may open or close the door now: checks arcane wards, smart locks, bars, bracing and key locks.
/obj/structure/simple_door/proc/canOpen(var/mob/user as mob)
	if (!user || !istype(user))
		return FALSE
	door_panic_release(user)
	if (!state && boards_over(loc, storey_of(src))) // boards.dm
		return FALSE
	if (!state && arcane_ward_refuses(user)) // arcane_ward.dm
		return FALSE
	if (brig_held && brig_refuses(user)) // station_security.dm: a cell timer holds it shut
		return FALSE
	if (req_access && access_refuses(user)) // access.dm: the card reader
		return FALSE
	if (escape_dock && escape_dock_refuses(user)) // station_shift.dm: shut until the shuttle docks
		return FALSE
	if (airlock_id && airlock_refuses(user)) // airlocks.dm: the panel cycles instead
		return FALSE
	if (smart_lock_fitted && locked)
		return !door_hand_locked(user)
	if (door_barred() || door_braced_against(user))
		return FALSE
	if (door_lock && !lock_hand_access(src, user, TRUE))
		return FALSE
	return TRUE


/// After the door's opacity changed from old_opacity, refreshes the turf's opacity and lighting.
/obj/structure/simple_door/proc/refresh_door_lighting(old_opacity)
	if (opacity == old_opacity)
		return
	if (isturf(loc))
		var/turf/T = loc
		T.recalc_atom_opacity()
		T.reconsider_lights()

/// Opens the door with sound and animation; it becomes passable and see-through after a second. No access checks.
/obj/structure/simple_door/proc/Open()
	isSwitchingStates = TRUE
	if(haslock)
		//NO AUDIO, HANDLED IN ATTACKBY
	else if (istype(src, /obj/structure/simple_door/key_door/anyone/shoji))
		playsound(loc, 'sound/machines/shoji_door_open.ogg', 100, TRUE)
	else
		playsound(loc, 'sound/machines/door_open.ogg', 100, TRUE)
	update_icon() // the still under the swing, so a swing shorter than the wait ends on the right picture
	flick("[basic_icon]opening",src)
	spawn (10)
		los_invalidate(src, TRUE)
		density = FALSE
		var/old_opacity = opacity
		opacity = FALSE
		refresh_door_lighting(old_opacity)
		state = TRUE
		isSwitchingStates = FALSE
		update_icon()
		for (var/atom/movable/lighting_overlay/L in view(7*3, src))
			L.update_overlay()
		for(var/obj/roof/R in range(1,src))
			R.update_transparency(1)
		free_views_door_moved(src)
		door_opened()
		power_point_barrier_changed(get_turf(src), storey_fitting)

/// Plays the door's closing sound.
/obj/structure/simple_door/proc/door_close_sound()
	if (istype(src, /obj/structure/simple_door/key_door/anyone/shoji))
		playsound(loc, 'sound/machines/shoji_door_close.ogg', 100, TRUE)
	else
		playsound(loc, 'sound/machines/door_close.ogg', 100, TRUE)

/// Closes the door with sound and animation. With automatic_closer it is a self-closer and retries later if the doorway is blocked.
/obj/structure/simple_door/proc/Close(automatic_closer = null)
	isSwitchingStates = TRUE
	close_token++
	if (!automatic_closer)
		door_close_sound()
	update_icon() // the still under the swing, as in Open()
	flick("[basic_icon]closing",src)
	free_views_door_moved(src)
	swing_token++
	var/swing = swing_token
	spawn (10)
		if (swing != swing_token) // someone threw it back open
			return
		if (automatic_closer && door_doorway_blocked())
			// The open door was still passable during the closing animation.
			isSwitchingStates = FALSE
			update_icon()
			flick("[basic_icon]opening", src) // it swings back open
			free_views_door_moved(src)
			door_retry_close()
			return
		los_invalidate(src, TRUE)
		density = TRUE
		var/old_opacity = opacity
		if(override_opacity || judas_open || storey_fitting)
			opacity = FALSE
		else
			opacity = TRUE
		refresh_door_lighting(old_opacity)
		state = FALSE
		isSwitchingStates = FALSE
		update_icon()
		for (var/atom/movable/lighting_overlay/L in view(7*3, src))
			L.update_overlay()
		for(var/obj/roof/R in range(1,src))
			R.update_transparency(TRUE, recheck_openings = TRUE)
		free_views_door_moved(src)
		door_closed()
		power_point_barrier_changed(get_turf(src), storey_fitting)
		if (automatic_closer)
			door_close_sound()
			door_announce_auto_closed(automatic_closer)
/obj/structure/simple_door/Destroy()
	var/turf/site = loc
	curtain_follows(TRUE)
	door_fittings_destroyed()
	if (door_list_index)
		var/last_idx = door_list.len
		if (door_list_index <= last_idx && door_list[door_list_index] == src)
			var/obj/structure/simple_door/last_door = door_list[last_idx]
			door_list[door_list_index] = last_door
			last_door.door_list_index = door_list_index
			door_list.len = last_idx - 1
		else
			door_list -= src
		door_list_index = 0
	else
		door_list -= src
	escape_dock_forget() // station_shift.dm
	if (!ground_placing && isturf(site))
		for (var/obj/roof/R in site)
			R.collapse_check()
		building_recheck_storeys_above(src)
		for (var/atom/movable/lighting_overlay/L in view(7*3, src))
			L.update_overlay()
		spawn(1)
			for (var/obj/roof/R in site)
				R.collapse_check()
			for (var/obj/roof/R in range(1, site))
				R.update_transparency(0)
	..()

// A door in its swing already shows the still it will come to rest on.
/obj/structure/simple_door/update_icon()
	if (!state != !isSwitchingStates)
		icon_state = "[basic_icon]open"
	else
		icon_state = basic_icon
	curtain_follows() // curtains.dm

/obj/structure/simple_door/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (door_fitting_attackby(W, user))
		return TRUE
	//KEYPAD AND LOCKSAASDASD
	if (istype(W, /obj/item/weapon/smart_lock))
		fit_smart_lock(W, user)
		return TRUE
	if (istype(W,/obj/item/weapon/keypad))
		if(haslock)
			to_chat(user, "This door already has a lock!")
		else
			to_chat(user, "You attach the " + W.name + " to the door!")
			src.name = name + "("+W.name+")"
			//LATER WE WILL ADD A SWITCH TO CHECK FOR EACH LOCKTYPE APPROPRIATELY
			src.haslock = TRUE
			src.locktype = "KEYPAD"
			src.lockicon = "icons/obj/doors/locks.dmi"
			src.lockstate = "keypad_door_overlay"
			var/input_code = player_input(user, "Input a code, only the first four characters will be used.", "Keypad Code", keycode, "text", null, FALSE)
			keycode = sanitizeName(input_code, 4, TRUE)
			to_chat(user, "<span class='notice'> Code set to: " + keycode + "!</span>")
			update_lock_overlay()
			playsound(src, 'sound/machines/click.ogg', 60)
	//If the door has a lock.
	else if (haslock)
		if(locktype == "KEYPAD")
			if(state) //If it is open, close it, lock it, and overlay
				Close()
				locked = 1
				update_lock_overlay()
				playsound(src, 'sound/effects/insert.ogg', 30)
			else //It is closed
				var/input_query = player_input(user, "Input the Passcode.", "Keypad Code", keycode, "text", null, FALSE)//Get input
				var/answer = sanitizeName(input_query, 4, TRUE)
				if(answer == keycode && !door_held_shut(user))//if it matches (and no reader or timer holds it, access.dm), unlock, open, and overlay
					locked = 0
					Open()
					update_lock_overlay()
					playsound(src, 'sound/machines/ping.ogg', 60)
				else
					playsound(src, 'sound/machines/geiger/ext1.ogg', 60)//temp error noise


	else if (istype(W,/obj/item/weapon)) //not sure, can't not just weapons get passed to this proc?
		hardness -= W.force/100
		to_chat(user, "You hit the [name] with your [W.name]!")
		CheckHardness()
	else
		attack_hand(user)
	..()
	return TRUE // for key_doors
//MOAR KEYPAD
/// Redraws the lock overlay (shown only while closed) and the door's fittings.
/obj/structure/simple_door/proc/update_lock_overlay()
	if(haslock)
		if (state) //if open
			src.overlays = null
			fitting_images = null
		else //if closed
			src.overlays += icon(lockicon,lockstate)
	update_fitting_overlays()

/// Breaks the door apart if its hardness is used up.
/obj/structure/simple_door/proc/CheckHardness()
	if (hardness <= 0)
		Dismantle(1)

/// Destroys the door, dropping its material's dismantled product on the turf.
/obj/structure/simple_door/proc/Dismantle(devastated = FALSE)
	if (istype(material))
		material.place_dismantled_product(get_turf(src))
	qdel(src)

/obj/structure/simple_door/ex_act(severity = TRUE)
	switch(severity)
		if (1)
			Dismantle(1)
		if (2)
			if (prob(20))
				Dismantle(1)
			else
				hardness--
				CheckHardness()
		if (3)
			hardness -= 0.1
			CheckHardness()
	return

/obj/structure/simple_door/key_door/custom/jail/
	var/buildstackamount = 0//How much mats it takes to make it.
	var/buildstack = /obj/item/stack/rods //the item it is made with.
	override_opacity = TRUE
	opacity = FALSE
	breachable = FALSE

// Jail doors take fitted locks like other doors: any lock when built without a
// key, or a padlock on a hasp beside the door's own keyed lock. Keys and picks
// go to whichever lock they can work; the bars' own tools still dismantle it.
/// Handles item W used on the jail door by user, such as a key. Returns TRUE when handled.
/obj/structure/simple_door/key_door/custom/jail/proc/jail_lock_attackby(obj/item/W, mob/user)
	var/is_key = istype(W, /obj/item/weapon/key) || istype(W, /obj/item/weapon/storage/belt/keychain)
	if (is_key && custom_code && !(door_lock && door_lock.matching_key(W)))
		return FALSE
	if (istype(W, /obj/item/weapon/lockpick) && locked && !(door_lock && door_lock.blocks()))
		return FALSE
	if (is_key && !door_lock && !custom_code)
		to_chat(user, SPAN_WARNING("\The [src] has no lock of its own. Fit one to it first."))
		return TRUE
	return door_fitting_attackby(W, user)

// The bars come apart with their own tools; only a fitted closer takes the
// door's usual tool work first.
/obj/structure/simple_door/key_door/custom/jail/door_tool_work(obj/item/W, mob/living/human/user)
	if (!door_closer)
		return FALSE
	return ..()

/// Dismantles the jail door, dropping its building materials.
/obj/structure/simple_door/key_door/custom/jail/proc/jail_dismantle()
	var/turf/T = get_turf(src)
	for (var/i = TRUE, i <= buildstackamount, i++)
		new buildstack(T)
	if (door_lock)
		lock_to_item(door_lock, T)
		door_lock = null
	door_bar_parts_returned(T)
	fire_door_parts_returned(T)
	door_feature_parts_returned(T)
	qdel(src)

/// Locks or unlocks the jail door when user uses key W matching its code.
/obj/structure/simple_door/key_door/custom/jail/proc/jail_key_interact(obj/item/weapon/W, mob/user)
	if (istype(W, /obj/item/weapon/key))
		if (W.code == custom_code)
			locked = !locked
			if (locked == 1)
				visible_message("<span class = 'notice'>[user] locks the door.</span>")
				playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
				return TRUE
			else if (locked == 0)
				visible_message("<span class = 'notice'>[user] unlocks the door.</span>")
				playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
				return TRUE
		if (W.code != custom_code)
			to_chat(user, "This key does not match this lock!")
	else if (istype(W, /obj/item/weapon/storage/belt/keychain))
		for (var/obj/item/weapon/key/KK in W.contents)
			if (KK.code == custom_code)
				locked = !locked
				if (locked == 1)
					visible_message("<span class = 'notice'>[user] locks the door.</span>")
					playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
					return TRUE
				else if (locked == 0)
					visible_message("<span class = 'notice'>[user] unlocks the door.</span>")
					playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
					return TRUE
		if (W.code != custom_code)
			to_chat(user, "None of the keys match this lock!")
	return FALSE

/obj/structure/simple_door/key_door/custom/jail/woodjail/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (jail_lock_attackby(W, user))
		return TRUE
	if (istype(W, /obj/item/weapon/key) || istype(W, /obj/item/weapon/storage/belt/keychain))
		if (jail_key_interact(W, user))
			return
	else if (istype(W,/obj/item/weapon) && !is_tool(W, TOOL_WRENCH) && !is_tool(W, TOOL_HAMMER)) //No weapons can harm me! If not weapon and not a wrench.
		to_chat(user, "You pound the bars uselessly!")
	else if (is_tool(W, TOOL_WRENCH) || is_tool(W, TOOL_HAMMER))//if it is a wrench
		if (state == 0)
			to_chat(user, "You need to open the door first.")
		else
			to_chat(user, "<span class='notice'>You start disassembling the [src]...</span>")
			playsound(loc, 'sound/items/Screwdriver.ogg', 50, TRUE)
			if (do_after(user, 30, target = src))
				jail_dismantle()
				return
	else if (istype(W, /obj/item/weapon/lockpick))
		if (src.locked == 1)
			var/mob/living/human/H = user
			visible_message("<span class = 'danger'>[user] starts picking the [src.name]'s lock with the [W]!</span>")
			if (H.getStatCoeff("dexterity") < 1.7)
				to_chat(user, "You don't have the skills to use this.")
				return
			else
				if (do_after(user, 35*H.getStatCoeff("dexterity"), src))
					if(prob(H.getStatCoeff("dexterity")*35))
						to_chat(user, "<span class='notice'>You pick the lock.</span>")
						src.locked = 0
						return
					else if (prob(60))
						qdel(W)
						to_chat(user, "<span class='warning'>Your lockpick broke!</span>")
						return
					else
						to_chat(user, "<span class='warning'>You failed to pick the lock!</span>")
						return
				return
	else
		attack_hand(user)//keys!
	return TRUE // for key_doors

/obj/structure/simple_door/key_door/custom/jail/steeljail/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (jail_lock_attackby(W, user))
		return TRUE
	if (istype(W, /obj/item/weapon/key) || istype(W, /obj/item/weapon/storage/belt/keychain))
		if (jail_key_interact(W, user))
			return
	else if (istype(W,/obj/item/weapon) && !is_tool(W, TOOL_WELDER)) //No weapons can harm me! If not weapon and not a wrench.
		to_chat(user, "You pound the bars uselessly!")
	else if (is_tool(W, TOOL_WELDER))//if it is a welding tool
		if (state == 0)
			to_chat(user, "You need to open the door first.")
		else
			to_chat(user, "<span class='notice'>You start disassembling the [src]...</span>")
			playsound(loc, 'sound/effects/extinguish.ogg', 50, TRUE)
			if (do_after(user, 30, target = src))
				jail_dismantle()
				return
	else if (istype(W, /obj/item/weapon/lockpick))
		if (src.locked == 1)
			var/mob/living/human/H = user
			visible_message("<span class = 'danger'>[user] starts picking the [src.name]'s lock with the [W]!</span>")
			if (H.getStatCoeff("dexterity") < 1.7)
				to_chat(user, "You don't have the skills to use this.")
				return
			else
				if (do_after(user, 35*H.getStatCoeff("dexterity"), src))
					if(prob(H.getStatCoeff("dexterity")*35))
						to_chat(user, "<span class='notice'>You pick the lock.</span>")
						src.locked = 0
						return
					else if (prob(60))
						qdel(W)
						to_chat(user, "<span class='warning'>Your lockpick broke!</span>")
						return
					else
						to_chat(user, "<span class='warning'>You failed to pick the lock!</span>")
						return
				return
	else
		attack_hand(user)//keys!
	return TRUE // for key_doors

/obj/structure/simple_door/key_door/custom/jail/bullet_act(var/obj/item/projectile/P)
	return PROJECTILE_CONTINUE

/obj/structure/simple_door/iron/New(var/newloc,var/material_name)
	..(newloc, "iron")
	basic_icon = "cell"
	name = "Cell"

/obj/structure/simple_door/fence
	basic_icon = "fence"
	icon_state = "fence"
/obj/structure/simple_door/fence/New(var/newloc,var/material_name)
	..(newloc, "wood")
	basic_icon = "fence"
	icon_state = "fence"
	name = "fence gate"
	override_opacity = TRUE
	opacity = FALSE
	fence_join_update_around(get_turf(src))

/obj/structure/simple_door/fence/picket
	basic_icon = "picketfence"
	icon_state = "picketfence"
/obj/structure/simple_door/fence/picket/New(var/newloc,var/material_name)
	..(newloc, "wood")
	basic_icon = "picketfence"
	icon_state = "picketfence"
	name = "picket fence gate"

/obj/structure/simple_door/cell/New(var/newloc,var/material_name)
	..(newloc, "iron")

/obj/structure/simple_door/stone/New(var/newloc,var/material_name)
	..(newloc, "stone")

/obj/structure/simple_door/silver/New(var/newloc,var/material_name)
	..(newloc, "silver")

/obj/structure/simple_door/gold/New(var/newloc,var/material_name)
	..(newloc, "gold")

/obj/structure/simple_door/sandstone/New(var/newloc,var/material_name)
	..(newloc, "sandstone")

/obj/structure/simple_door/wood/New(var/newloc,var/material_name)
	..(newloc, "wood")

/obj/structure/simple_door/wood2
	icon = 'icons/obj/doors/material_doors_leonister.dmi'
	basic_icon = "wood2"
	icon_state = "wood2"
	override_opacity = TRUE // from the start, so that its tile is never marked as blocking light and sight
	opacity = FALSE
/obj/structure/simple_door/wood2/New(var/newloc,var/material_name)
	..(newloc, "wood")
	icon = 'icons/obj/doors/material_doors_leonister.dmi'
	basic_icon = "wood2"
	icon_state = "wood2"
	name = "Windowed"

///obj/structure/simple_door/resin/New(var/newloc,var/material_name)
//	..(newloc, "resin")
//resin is not an extant material, this is a broken door - siro

/obj/structure/simple_door/key_door/custom/jail/woodjail
	basic_icon = "woodcell"
	icon_state = "woodcell"
/obj/structure/simple_door/key_door/custom/jail/woodjail/New(var/newloc,var/material_name)
	..(newloc, "wood")
	basic_icon = "woodcell"
	icon_state = "woodcell"

/obj/structure/simple_door/key_door/custom/jail/woodjail/abashiri
	icon = 'icons/obj/doors/material_doors_leonister.dmi'
	basic_icon = "abashiricell"
	icon_state = "abashiricell"
/obj/structure/simple_door/key_door/custom/jail/woodjail/abashiri/New(var/newloc,var/material_name)
	..(newloc, "wood")
	icon = 'icons/obj/doors/material_doors_leonister.dmi'
	basic_icon = "abashiricell"
	icon_state = "abashiricell"

/obj/structure/simple_door/key_door/custom/jail/steeljail
	basic_icon = "cell"
	icon_state = "cell"
/obj/structure/simple_door/key_door/custom/jail/steeljail/New(var/newloc,var/material_name)
	..(newloc, "steel")
	basic_icon = "cell"
	icon_state = "cell"

//this is the keyless version of the blast door
/obj/structure/simple_door/blast
	name = "blast door"
	desc = "A sturdy blast door."
	basic_icon = "blast"
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "blast"
	override_material = TRUE
	anchored = TRUE
	health = 1200

/obj/structure/simple_door/blast/New(var/newloc, var/material_name)
	..()
	sub_blast_doors |= src

/obj/structure/simple_door/blast/Destroy()
	sub_blast_doors -= src
	..()
