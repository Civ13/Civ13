 // types that can't break down doors - Kachnov
var/list/nonbreaking_types = list(
	/obj/item/clothing,
	/obj/item/weapon/handcuffs)

/// Returns TRUE when atom a is allowed to break doors.
/proc/check_can_break_doors(var/atom/a)
	for (var/type in nonbreaking_types)
		if (istype(a, type))
			return FALSE
	return TRUE

/mob/var/hitting_key_door = FALSE

/obj/structure/simple_door/key_door
	var/datum/keyslot/keyslot = null
	var/keyslot_type = null
	var/showed_damage_messages[4]
	var/unique_door_name = null
	var/starts_open = FALSE
	var/breachable = TRUE
	material = "iron"
	icon = 'icons/obj/doors/material_doors_leonister.dmi'

/obj/structure/simple_door/key_door/faction_door
	var/faction = null
	// Who else it opens for: 0 members only, 1 citizens, 2 citizens and pass
	// holders (faction_papers.dm).
	var/admits = 0
	locked = 1

// Members, and whoever carries papers the door was set to take.
/// Returns TRUE when H is allowed through the faction door, by faction or papers.
/obj/structure/simple_door/key_door/faction_door/proc/faction_door_admits(mob/living/human/H)
	if (!istype(H))
		return FALSE
	if (justice_door_refuses(H, faction)) // exiled by this faction's court
		return FALSE
	return H.civilization == faction || papers_admit(H, faction, admits)

/obj/structure/simple_door/key_door/faction_door/door_hand_locked(mob/user)
	if (!membership_door()) // persistent worlds: its fitted lock (faction_door_parity.dm)
		return FALSE
	return !faction_door_admits(user)

/obj/structure/simple_door/key_door/faction_door/examine(mob/user)
	..()
	if (admits && faction && membership_door())
		to_chat(user, SPAN_NOTICE("It opens for [papers_admit_label(admits)] of [faction]."))

/obj/structure/simple_door/key_door/faction_door/door_takes_kick_damage()
	return !membership_door()

/obj/structure/simple_door/key_door/faction_door/attack_hand(mob/user)
	if (!membership_door() && !state && !isSwitchingStates)
		parity_old_member_key(user)
	return ..()

// A faction door has no keyslot of its own: membership is its lock. A picked
// lock opens it once for anyone; it locks again for outsiders once closed.
/obj/structure/simple_door/key_door/faction_door/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/lockpick) && membership_door())
		faction_door_pick(W, user)
		return
	if (!membership_door())
		// Persistent worlds: its fitted lock takes keys and picks; the old key slot has no part.
		if (door_fitting_attackby(W, user))
			return
		if (istype(W, /obj/item/weapon/storage/belt/keychain) || istype(W, /obj/item/weapon/lockpick) || istype(W, /obj/item/weapon/key))
			return
	return ..()

/// Lets H pick the faction door's lock with lockpick W.
/obj/structure/simple_door/key_door/faction_door/proc/faction_door_pick(obj/item/weapon/lockpick/W, mob/living/human/H)
	if (!istype(H) || state || isSwitchingStates)
		return
	if (!door_hand_locked(H))
		to_chat(H, SPAN_NOTICE("This door opens for you."))
		return
	if (H.getStatCoeff("dexterity") < 1.7)
		to_chat(H, SPAN_WARNING("You don't have the skills to use this."))
		return
	visible_message(SPAN_DANGER("[H] starts picking the [name]'s lock with the [W]!"))
	if (!do_after(H, 35*H.getStatCoeff("dexterity"), src))
		return
	// The pick took time: the door may have been opened, broken or left.
	if (QDELETED(src) || QDELETED(W) || state || isSwitchingStates || !H.Adjacent(src))
		return
	if (justice_magic_check(H, "lockpick")) // faction_magic_law.dm
		return
	if (prob(H.getStatCoeff("dexterity")*35))
		to_chat(H, SPAN_NOTICE("You pick the lock."))
		log_game("Faction door: [key_name(H)] picked [faction]'s door at [x],[y],[z].")
		Open()
		justice_crime_signal(H, "lockpick") // faction_witness.dm
	else if (prob(60))
		qdel(W)
		to_chat(H, SPAN_WARNING("Your lockpick broke!"))
	else
		to_chat(H, SPAN_WARNING("You failed to pick the lock!"))

/obj/structure/simple_door/key_door/faction_door/Bumped(atom/user)
	if (!membership_door())
		if (ishuman(user) && !state && !isSwitchingStates)
			parity_old_member_key(user)
		return ..()
	if(istype(user, /mob/living/human))
		var/mob/living/human/H = user

		if(faction_door_admits(H))
			if(!state && !isSwitchingStates)
				Open()
		else
			H.visible_message(SPAN_NOTICE("[H] knocks at the door."), SPAN_NOTICE("You knock at the door."))
			playsound(get_turf(src), "doorknock", 75, TRUE)

/obj/structure/simple_door/key_door/faction_door/Crossed(atom/user)
	if (!membership_door())
		return ..()
	if(istype(user, /mob/living/human))
		var/mob/living/human/H = user
		if(faction_door_admits(H))
			if(state && !isSwitchingStates)
				spawn(10)
					if (!isSwitchingStates)
						Close()

/obj/structure/simple_door/key_door/New(_loc, _material = null)

	var/map_door_name = name

	..(_loc, _material ? _material : material)

	if (keyslot_type)
		keyslot = new keyslot_type
	else
		keyslot = new()

	health = 300 //same as iron double doors and vice versa
	initial_health = health

	if (istype(src, /obj/structure/simple_door/key_door/anyone/shoji))
		health = 50
		initial_health = health


	var/mat_door_name = name
	spawn (2)
		if (name == mat_door_name)
			if (unique_door_name && map_door_name == "door")
				name = "[unique_door_name] door"
			else if (map_door_name != "door" && !is_window_door() && !is_trapdoor())
				name = "[map_door_name] door"

	// should fix doors always being the wrong type
	spawn (5)
		var/initial_material = _material ? _material : initial(material)
		if (material.name != initial_material)
			update_material(initial_material)

	spawn (7)
		if (starts_open)
			Open()

/obj/structure/simple_door/key_door/custom
	health = 600
	initial_health = 600

/obj/structure/simple_door/key_door/custom/New(_loc, _material = null)
	var/preset_health = health
	..(_loc, _material ? _material : (istext(material) ? material : "iron"))
	health = preset_health
	initial_health = health


/obj/structure/simple_door/key_door/Open()
	..()
	if (!istype(src, /obj/structure/simple_door/key_door/custom))
		keyslot.locked = FALSE
	else
		locked = FALSE

/// Locks or unlocks the door for user and shows the matching message.
/obj/structure/simple_door/key_door/custom/proc/toggle_key_lock(mob/user)
	locked = !locked
	if (locked == 1)
		user.visible_message(SPAN_WARNING("[user] locks the door."), SPAN_WARNING("You lock the door."))
		playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
		return
	else if (locked == 0)
		user.visible_message(SPAN_NOTICE("[user] unlocks the door."), SPAN_NOTICE("You unlock the door."))
		playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)
		return

/obj/structure/simple_door/key_door/custom/attackby(obj/item/W as obj, mob/user as mob)
	if (door_fitting_attackby(W, user))
		return
	if (istype(W, /obj/item/weapon/key))
		if (W.code == custom_code)
			toggle_key_lock(user)
			return
		if (W.code != custom_code)
			to_chat(user, SPAN_WARNING("This key does not match this lock!"))
	else if (istype(W, /obj/item/weapon/storage/belt/keychain))
		for (var/obj/item/weapon/key/KK in W.contents)
			if (KK.code == custom_code)
				toggle_key_lock(user)
				return
		if (W.code != custom_code)
			to_chat(user, SPAN_WARNING("None of the keys match this lock!"))
	else if (istype(W, /obj/item/weapon/lockpick))
		if (src.locked == 1)
			var/mob/living/human/H = user
			if (H.getStatCoeff("dexterity") < 1.7)
				to_chat(user, SPAN_WARNING("You don't have the skills to use this.")) // I feel like this shouldn't only check for the skill, it should be based on a prob to successfully pick BASED on skill.
				return
			else
				visible_message(SPAN_DANGER("[user] starts picking the [src.name]'s lock with the [W]!"))
				if (do_after(user, 35*H.getStatCoeff("dexterity"), src))
					if(prob(H.getStatCoeff("dexterity")*35))
						to_chat(user, SPAN_NOTICE("You pick the lock."))
						src.locked = 0
						return
					else if (prob(60))
						qdel(W)
						to_chat(user, SPAN_NOTICE("Your lockpick broke!"))
						return
					else
						return
				return
	else
		if ((W.force > WEAPON_FORCE_WEAK || user.a_intent == I_HARM) && check_can_break_doors(W))
			if (!user.hitting_key_door)
				user.hitting_key_door = TRUE
				user.visible_message(SPAN_DANGER("[user] hits the door with \the [W]!"), SPAN_DANGER("You hit the door with \the [W]!"))
				if (istype(material, /material/wood))
					playsound(get_turf(src), 'sound/effects/wooddoorhit.ogg', 100)
				else
					playsound(get_turf(src), 'sound/effects/grillehit.ogg', 100)

				update_damage(-W.force)
				spawn (7)
					user.hitting_key_door = FALSE
				return

/obj/structure/simple_door/key_door/attackby(obj/item/W as obj, mob/user as mob)
	if (door_fitting_attackby(W, user))
		return

	var/keyslot_original_locked = keyslot.locked

	if (istype(W, /obj/item/weapon/key) || istype(W, /obj/item/weapon/storage/belt/keychain))
		if (istype(src, /obj/structure/simple_door/key_door/anyone))
			return
		if (keyslot.check_weapon(W, user, TRUE))
			keyslot.locked = !keyslot.locked
	else if (istype(W, /obj/item/weapon/lockpick))
		if (keyslot.locked)
			var/mob/living/human/H = user
			if (H.getStatCoeff("dexterity") < 1.7)
				to_chat(user, SPAN_WARNING("You don't have the skills to use this.")) // I feel like this shouldn't only check for the skill, it should be based on a prob to successfully pick BASED on skill.
				return
			else
				visible_message(SPAN_DANGER("[user] starts picking the [src.name]'s lock with the [W]!"))
				if (do_after(user, 35*H.getStatCoeff("dexterity"), src))
					if(prob(H.getStatCoeff("dexterity")*35))
						to_chat(user, SPAN_NOTICE("You pick the lock."))
						keyslot.locked = FALSE
						return
					else if (prob(60))
						qdel(W)
						to_chat(user, SPAN_WARNING("Your lockpick broke!"))
						return
					else
						to_chat(user, SPAN_WARNING("You failed to pick the lock!"))
						return
				return
	else if (istype(W, /obj/item/weapon/gun/projectile/shotgun/pump))
		var/obj/item/weapon/gun/projectile/shotgun/pump/pump = W
		if (breachable && !state && (istype(pump.chambered, /obj/item/ammo_casing/shotgun/buckshot) || istype(pump.chambered, /obj/item/ammo_casing/shotgun/slug) || istype(pump.chambered, /obj/item/projectile/bullet/shotgun/breaching)) && pump.consume_next_projectile())
			locked = FALSE
			update_icon()
			user.visible_message(SPAN_WARNING("[user] breaks the lock on the [src]!"))
			pump.Fire(src, user)
			playsound(src.loc, 'sound/weapons/heavysmash.ogg', 50, 1)
			density = FALSE
			var/old_opacity = opacity
			opacity = FALSE
			los_invalidate(src, TRUE)
			refresh_door_lighting(old_opacity)
			state = TRUE
			update_icon()
			isSwitchingStates = FALSE
			for (var/atom/movable/lighting_overlay/L in view(7*3, src))
				L.update_overlay()
			for(var/obj/roof/R in range(1,src))
				R.update_transparency(1)
			free_views_door_moved(src)
			new/obj/effect/sparks(src.loc)
			return
	else
		if ((W.force > WEAPON_FORCE_WEAK || user.a_intent == I_HARM) && check_can_break_doors(W))
			if (!user.hitting_key_door)
				user.hitting_key_door = TRUE
				user.visible_message(SPAN_DANGER("[user] hits the door with \the [W]!"), SPAN_DANGER("You hit the door with \the [W]!"))
				if (istype(material, /material/wood))
					playsound(get_turf(src), 'sound/effects/wooddoorhit.ogg', 100)
				if (istype(material, /material/paper))
					playsound(get_turf(src), 'sound/effects/cardboardpunch.ogg', 100)
				else
					playsound(get_turf(src), 'sound/effects/grillehit.ogg', 100)
				update_damage(-W.force)
				spawn (7)
					user.hitting_key_door = FALSE
				return

	var/keyslot_locked = keyslot.locked

	if (keyslot_original_locked != keyslot_locked)
		if (keyslot_locked)
			user.visible_message(SPAN_WARNING("[user] locks the door."), SPAN_WARNING("You lock the door."))
		else
			user.visible_message(SPAN_NOTICE("[user] unlocks the door."), SPAN_NOTICE("You unlock the door."))
		playsound(get_turf(user), 'sound/effects/door_lock_unlock.ogg', 100)

/obj/structure/simple_door/key_door/door_hand_locked(mob/user)
	if (istype(src, /obj/structure/simple_door/key_door/custom))
		return locked
	if (istype(src, /obj/structure/simple_door/key_door/anyone))
		return FALSE
	if (istype(src, /obj/structure/simple_door/key_door/faction_door) && !membership_door())
		return FALSE
	return keyslot.locked

// Kicks wear down ordinary key doors; custom, jail and faction doors only take the noise.
/// Returns TRUE when kicking the door damages it, which is not the case for custom doors.
/obj/structure/simple_door/key_door/proc/door_takes_kick_damage()
	return !istype(src, /obj/structure/simple_door/key_door/custom)

/obj/structure/simple_door/key_door/door_kick(mob/user)
	. = ..()
	if (. && door_takes_kick_damage())
		update_damage(-10)

/obj/structure/simple_door/key_door/Bumped(atom/user)
	if (istype(src, /obj/structure/simple_door/key_door/custom))
		if (!locked)
			return ..(user)
		else
			return FALSE
	else
		if (!keyslot.locked || istype(src, /obj/structure/simple_door/key_door/anyone) || (istype(src, /obj/structure/simple_door/key_door/faction_door) && !membership_door()))
			return ..(user)
		else
			return FALSE


/// Changes the door's health by amt, with bars absorbing damage.
/obj/structure/simple_door/key_door/proc/update_damage(amt)
	if (amt < 0)
		amt = -door_bar_absorb(-amt)
		if (!amt)
			return
	health += amt
	damage_display()
	if (health <= 0)
		if (istype(src, /obj/structure/simple_door/key_door/anyone/shoji))
			visible_message(SPAN_DANGER("The shoji door is torn apart!"))
		else if (istype(src, /obj/structure/simple_door/key_door/anyone/nordic) || istype(src, /obj/structure/simple_door/key_door/anyone/rustic) || istype(src, /obj/structure/simple_door/key_door/anyone/aztec) || istype(src, /obj/structure/simple_door/key_door/anyone/singledoor/privacy))
			visible_message(SPAN_DANGER("[src] collapses into a pile of wood splinters!"))
			new /obj/item/stack/material/wood(loc)
			new /obj/item/stack/material/wood(loc)
			qdel(src)
		else if (istype(src, /obj/structure/simple_door/key_door/anyone/doubledoor/wood) || istype(src, /obj/structure/simple_door/key_door/anyone/wood) || istype(src, /obj/structure/simple_door/key_door/anyone/singledoor/housedoor))
			// Plank-built doors splinter into planks, not logs.
			visible_message(SPAN_DANGER("[src] collapses into a pile of wood splinters!"))
			new /obj/item/stack/material/woodplank(loc)
			new /obj/item/stack/material/woodplank(loc)
			qdel(src)
		else if (istype(src, /obj/structure/simple_door/key_door/anyone/doubledoor/bamboo))
			visible_message(SPAN_DANGER("[src] collapses into a pile of bamboo splinters!"))
			new /obj/item/stack/material/bamboo(loc)
			new /obj/item/stack/material/bamboo(loc)
			qdel(src)
		else if (istype(src, /obj/structure/simple_door/key_door/anyone/doubledoor/stone) || istype(src, /obj/structure/simple_door/key_door/anyone/roman))
			visible_message(SPAN_DANGER("[src] collapses into a pile of stone rubble!"))
			new /obj/item/stack/material/stone(loc)
			new /obj/item/stack/material/stone(loc)
			qdel(src)
		else if (istype(src, /obj/structure/simple_door/key_door/anyone/doubledoor/sandstone))
			visible_message(SPAN_DANGER("[src] collapses into a pile of sandstone rubble!"))
			new /obj/item/stack/material/sandstone(loc)
			new /obj/item/stack/material/sandstone(loc)
			qdel(src)
		else if (istype(src, /obj/structure/simple_door/key_door/anyone/doubledoor/marble))
			visible_message(SPAN_DANGER("[src] collapses into a pile of marble rubble!"))
			new /obj/item/stack/material/marble(loc)
			new /obj/item/stack/material/marble(loc)
			qdel(src)
		else if (istype(src, /obj/structure/simple_door/key_door/anyone/doubledoor/bone))
			visible_message(SPAN_DANGER("[src] collapses into a pile of bones!"))
			new /obj/item/stack/material/bone(loc)
			new /obj/item/stack/material/bone(loc)
			qdel(src)
		else
			visible_message(SPAN_DANGER("[src] collapses into a pile of scrap metal!"))
		qdel(src)

/// Shows messages as the door's health drops below damage thresholds.
/obj/structure/simple_door/key_door/proc/damage_display()

	if (health < 20 && !showed_damage_messages[1])
		showed_damage_messages[1] = TRUE
		visible_message(SPAN_DANGER("[src] looks like it's about to break!"))
	else if (health < (initial_health/4) && !showed_damage_messages[2])
		showed_damage_messages[2] = TRUE
		visible_message(SPAN_DANGER("[src] looks extremely damaged!"))
	else if (health < (initial_health/2) && !showed_damage_messages[3])
		showed_damage_messages[3] = TRUE
		visible_message(SPAN_DANGER("[src] looks very damaged."))
	else if (health < (initial_health/1.2) && !showed_damage_messages[4])
		showed_damage_messages[4] = TRUE
		visible_message(SPAN_DANGER("[src] starts to show signs of damage."))
