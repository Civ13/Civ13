//This file was auto-corrected by findeclaration.exe on 25.5.2012 20:42:32

/* Tools!
 * Note: Multitools are /obj/item
 *
 * Contains:
 * 		Wrench
 * 		Screwdriver
 * 		Wirecutters
 * 		Welding Tool
 * 		Crowbar
 */

/*
 * Wrench
 */
/obj/item/weapon/wrench
	tool_flags = TOOL_WRENCH
	name = "wrench"
	tool_material = "iron"
	desc = "A wrench with many common uses, usually held."
	icon = 'icons/obj/items.dmi'
	icon_state = "wrench"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_NORMAL
	throwforce = WEAPON_FORCE_NORMAL
	w_class = ITEM_SIZE_SMALL

	attack_verb = list("bashed", "battered", "bludgeoned", "whacked")

/obj/item/weapon/metalfile
	name = "metalfile"
	desc = "A metal file, maybe you could file through metal with this."
	icon = 'icons/obj/items.dmi'
	icon_state = "metalfile"
	flags = CONDUCT
	slot_flags = SLOT_POCKET
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	w_class = ITEM_SIZE_SMALL

	attack_verb = list("bapped", "bonked", "slapped", "whacked")

/*
 * Fire Extinguisher
 */
/obj/item/weapon/reagent_containers/glass/fire_extinguisher
	name = "fire extinguisher"
	desc = "A pressurised water extinguisher. Hold it with your other hand free and click toward a fire up to three tiles away. Refill it with water at a sink or well."
	icon = 'icons/obj/items.dmi'
	icon_state = "fire_extinguisher"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_NORMAL+5
	throwforce = WEAPON_FORCE_NORMAL+5
	w_class = ITEM_SIZE_NORMAL

	attack_verb = list("bashed", "battered", "bludgeoned", "whacked")
	volume = 60
	var/lastfire = 0
	var/max_range = 3
	var/shot_water = 5
	New()
		..()
		if (!istype(src, /obj/item/weapon/reagent_containers/glass/fire_extinguisher/empty))
			reagents.add_reagent("water", volume)

/obj/item/weapon/reagent_containers/glass/fire_extinguisher/empty/New()
	..()
	return

/obj/item/weapon/reagent_containers/glass/fire_extinguisher/examine(mob/user, distance = -1)
	. = ..()
	var/shots = reagents ? round(reagents.get_reagent_amount("water") / shot_water) : 0
	if (shots > 0)
		to_chat(user, SPAN_NOTICE("It has water for [shots] burst\s."))
	else
		to_chat(user, SPAN_WARNING("It is empty. Refill it with water."))

/// Sprays the extinguisher from H toward target in direction cdir.
/obj/item/weapon/reagent_containers/glass/fire_extinguisher/proc/fire(var/mob/living/human/H,var/cdir=null,atom/target)
	if (!H || !target)
		return
	// World clicks reach here before ordinary click handling checks incapacitation.
	if (H.stat || H.paralysis || H.stunned || H.weakened)
		return
	if (world.time<=lastfire)
		return
	// Only clicks out in the world spray: not the HUD, and not things carried or stored.
	if (!isturf(target) && !isturf(target.loc))
		return
	if (!H.has_empty_hand(both = FALSE))
		to_chat(H, SPAN_WARNING("You need both hands to use \the [src]!"))
		return
	process_foam(H,cdir,target)

// One burst: foam along the line to the target, up to max_range tiles, putting
// out every fire and burning creature on the way. Walls stop it.
/// Fires a foam spray from the extinguisher for user, using water. Returns FALSE if empty.
/obj/item/weapon/reagent_containers/glass/fire_extinguisher/proc/process_foam(var/mob/living/human/user, var/cdir = null, atom/target)
	lastfire = world.time+12
	if (!reagents || reagents.get_reagent_amount("water") < shot_water)
		to_chat(user, SPAN_WARNING("\The [src] is empty."))
		return FALSE
	reagents.remove_reagent("water", shot_water)
	var/turf/source_turf = get_turf(user)
	playsound(source_turf, 'sound/effects/extinguish.ogg', 100, FALSE)
	var/list/turfs = getline2(source_turf, target, FALSE)
	if (!turfs || !turfs.len)
		turfs = list(source_turf) // aimed at your own feet
	var/distance = 0
	for (var/turf/T in turfs)
		if (distance >= max_range || fire_jet_blocked(T))
			break
		distance++
		if (!(storey_locate(/obj/effect/decal/cleanable/foam, T, user)))
			new/obj/effect/decal/cleanable/foam(T)
		for (var/obj/effect/fire/F in storey_contents(T, user))
			qdel(F)
		for (var/mob/living/L in storey_contents(T, user))
			if (L.on_fire)
				L.fire_stacks = 0
				L.ExtinguishMob()
	return TRUE

/obj/item/weapon/reagent_containers/glass/fire_extinguisher/ww2
	name = "fire extinguisher"
	desc = "A pressurised water extinguisher. Hold it with your other hand free and click toward a fire up to three tiles away. Refill it with water at a sink or well."
	icon_state = "german_fire_extinguisher"

/*
 * Screwdriver
 */
/obj/item/weapon/screwdriver
	tool_flags = TOOL_SCREWDRIVER
	name = "screwdriver"
	tool_material = "iron"
	desc = "Your archetypal flathead screwdriver, with a nice and heavy polymer handle."
	icon = 'icons/obj/items.dmi'
	icon_state = "screwdriver"
	item_state = "screwdriver"
	flags = CONDUCT
	slot_flags = SLOT_BELT | SLOT_POCKET | SLOT_EARS
	force = WEAPON_FORCE_WEAK
	w_class = ITEM_SIZE_TINY
	throwforce = WEAPON_FORCE_WEAK
	throw_speed = 3
	throw_range = 5
	attack_verb = list("stabbed")
	flammable = FALSE

/*
 * Hammers
 */
/obj/item/weapon/hammer
	tool_flags = TOOL_HAMMER
	name = "hammer"
	tool_material = "iron"
	desc = "Hit stuff apart with this."
	icon = 'icons/obj/items.dmi'
	icon_state = "hammer"
	item_state = "hammer"
	flags = CONDUCT
	slot_flags = SLOT_BELT | SLOT_POCKET
	force = WEAPON_FORCE_NORMAL + 4
	w_class = ITEM_SIZE_SMALL
	throwforce = WEAPON_FORCE_NORMAL
	throw_speed = 5
	throw_range = 5

	attack_verb = list("bludgeoned", "hit")
	flammable = TRUE

/obj/item/weapon/hammer/tribalhammer
	name = "simple wooden mallet"
	tool_material = "wood"
	desc = "A simple mallet whittled from small wood pieces. Hold a splitting wedge in your other hand and use the mallet on logs to split them."
	icon = 'icons/misc/tribal.dmi'
	icon_state = "tribalhammer"
	item_state = "tribalhammer"
	flags = CONDUCT
	slot_flags = SLOT_BELT | SLOT_POCKET
	force = WEAPON_FORCE_NORMAL + 4
	w_class = ITEM_SIZE_SMALL
	throwforce = WEAPON_FORCE_NORMAL
	throw_speed = 5
	throw_range = 5

	attack_verb = list("bludgeoned", "hit")
	flammable = TRUE

/obj/item/weapon/hammer/modern
	name = "clawhammer"
	tool_material = "steel"
	desc = "For hitting things or pulling them apart."
	icon = 'icons/obj/items.dmi'
	icon_state = "hammer_modern"
	item_state = "hammer_modern"
	flags = CONDUCT
	slot_flags = SLOT_BELT | SLOT_POCKET
	force = WEAPON_FORCE_NORMAL + 6
	w_class = ITEM_SIZE_SMALL
	throwforce = WEAPON_FORCE_NORMAL
	throw_speed = 6
	throw_range = 5

	attack_verb = list("bludgeoned", "hit")
	flammable = FALSE

/obj/item/weapon/globe
	name = "globe"
	desc = "flat earthers hate this thing."
	icon = 'icons/obj/items.dmi'
	icon_state = "globe"
	item_state = "globe"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_NORMAL + 1
	w_class = ITEM_SIZE_SMALL
	throwforce = WEAPON_FORCE_NORMAL
	throw_speed = 5
	throw_range = 5

	attack_verb = list("bludgeoned", "hit")
	flammable = TRUE


/*
 * Wirecutters
 */

/obj/item/weapon/wirecutters
	tool_flags = TOOL_WIRECUTTER
	name = "wirecutters"
	tool_material = "steel"
	desc = "This cuts wires."
	icon = 'icons/obj/items.dmi'
	icon_state = "cutters-y"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_WEAK
	throw_speed = 2
	throw_range = 9
	w_class = ITEM_SIZE_SMALL
	attack_verb = list("pinched", "nipped")
	sharp = TRUE
	edge = TRUE

/obj/item/weapon/wirecutters/New()
	if (!istype(src, /obj/item/weapon/wirecutters/boltcutters))
		if (prob(50))
			icon_state = "cutters-y"
			item_state = "cutters_yellow"
	..()

/obj/item/weapon/wirecutters/attack(mob/living/human/C as mob, mob/user as mob)
	..()

/*
 * Crowbar
 */

/obj/item/weapon/crowbar
	tool_flags = TOOL_CROWBAR
	name = "crowbar"
	tool_material = "iron"
	desc = "Used to remove floors and to pry open doors."
	icon = 'icons/obj/items.dmi'
	icon_state = "crowbar"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_PAINFUL
	throwforce = WEAPON_FORCE_NORMAL
	item_state = "crowbar"
	w_class = ITEM_SIZE_SMALL

	attack_verb = list("attacked", "bashed", "battered", "bludgeoned", "whacked")

/*
 * Saw
 */

/obj/item/weapon/saw
	name = "saw"
	tool_material = "iron"
	desc = "Used for sawing logs into usable planks."
	icon = 'icons/obj/items.dmi'
	icon_state = "saw"
	item_state = "saw"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_NORMAL
	throwforce = WEAPON_FORCE_NORMAL
	w_class = ITEM_SIZE_SMALL
	edge = TRUE
	sharp = TRUE

	attack_verb = list("cut", "slashed", "sawed")

/obj/item/weapon/horn
	name = "blowing horn"
	desc = "Good for long range communication."
	icon = 'icons/misc/tribal.dmi'
	icon_state = "tribalhorn"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	item_state = "zippo"
	w_class = ITEM_SIZE_SMALL
	flags = FALSE

	attack_verb = list("attacked", "bashed", "battered", "bludgeoned", "whacked")
	var/cooldown = FALSE
	var/whistle_sound = 'sound/effects/blowing_horn.ogg'

/obj/item/weapon/horn/attack_self(mob/user as mob)
	if (!cooldown)
		playsound(loc, 'sound/effects/blowing_horn.ogg', 100, FALSE, 25)
		limb_music_tune(src, user, 25, 5)
		user.visible_message(SPAN_WARNING("[user] sounds the [name]!"))
		cooldown = TRUE
		spawn(6 SECONDS)
			cooldown = FALSE
		return

/obj/item/weapon/whistle
	name = "whistle"
	desc = "Good for ordering the troops to go over the top."
	icon = 'icons/obj/items.dmi'
	icon_state = "whistle"
	attack_verb = list("attacked", "whacked")
	slot_flags = SLOT_BELT | SLOT_POCKET
	w_class = ITEM_SIZE_SMALL
	flags = CONDUCT
	force = WEAPON_FORCE_HARMLESS
	throwforce = WEAPON_FORCE_HARMLESS
	item_state = "zippo"

	var/cooldown = FALSE
	var/whistle_sound = 'sound/effects/whistle.ogg'

/obj/item/weapon/whistle/persistence_runtime_var(key)
	return key == "cooldown" || ..()

/obj/item/weapon/whistle/attack_self(mob/user as mob)
	if (!cooldown)
		playsound(loc, whistle_sound, 100, FALSE, 5)
		limb_music_tune(src, user, 12, 4)
		user.visible_message(SPAN_WARNING("[user] sounds the [name]!"))
		cooldown = TRUE
		spawn(6 SECONDS)
			cooldown = FALSE
		return

/obj/item/weapon/whistle/death
	name = "death whistle"
	desc = "Good for terrifying enemy soldiers."
	icon_state = "death_whistle"
	whistle_sound = 'sound/effects/death-whistle.ogg'

/obj/item/weapon/whistle/tin
	name = "whistle"
	desc = "A cheap whistle made from tin."
	icon = 'icons/obj/clothing/masks.dmi'
	icon_state = "whistle"
	w_class = ITEM_SIZE_TINY

/obj/item/weapon/siegeladder
	name = "siege ladder"
	desc = "A wood ladder, used to climb over walls."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "siege_ladder"
	var/depicon = "siege_ladder_dep"
	flags = FALSE
	force = WEAPON_FORCE_NORMAL
	throwforce = WEAPON_FORCE_WEAK
	w_class = ITEM_SIZE_LARGE
	attack_verb = list("bashed", "battered", "bludgeoned", "whacked")
	nothrow = TRUE
	flammable = TRUE
	var/deployed = FALSE
	var/ladder_target_key

// Resolve only on the ladder's own tile. Relocation cannot confer remote access.
/// Returns the structure the deployed siege ladder is attached to, or null.
/obj/item/weapon/siegeladder/proc/deployed_target()
	if (!deployed || !anchored || QDELETED(src) || !isturf(loc))
		return null
	var/obj/structure/only_match
	var/matches = 0
	var/obj/structure/legacy_flagged
	var/flagged_matches = 0
	for (var/obj/structure/S in loc)
		if (QDELETED(S) || !S.supports_siege_ladders())
			continue
		if (ladder_target_key)
			if (S.siege_ladder_support_key == ladder_target_key)
				return S
			continue
		// Legacy deployments recorded the target's direction and set its flag.
		if (S.dir != dir)
			continue
		matches++
		only_match = S
		if (S.climbable && !initial(S.climbable))
			flagged_matches++
			legacy_flagged = S
	if (flagged_matches == 1)
		return legacy_flagged
	if (matches == 1)
		return only_match
	return null

/// Deploys the siege ladder onto target for user. Returns FALSE if it cannot be placed.
/obj/item/weapon/siegeladder/proc/deploy_on(obj/structure/target, mob/user)
	if (QDELETED(src) || QDELETED(target) || deployed || !user || loc != user || !user.canUnEquip(src))
		return FALSE
	if (!isturf(target.loc) || !target.supports_siege_ladders() || !persistence_movement_allowed(src, target.loc))
		return FALSE
	user.remove_from_mob(src)
	if (QDELETED(src) || !persistence_set_loc(target.loc))
		return FALSE
	ladder_target_key = target.ensure_siege_ladder_support_key()
	anchored = TRUE
	deployed = TRUE
	icon_state = depicon
	dir = target.dir
	return TRUE

/// Retracts the deployed siege ladder. Returns FALSE if it is not deployed.
/obj/item/weapon/siegeladder/proc/retract()
	if (!deployed || QDELETED(src))
		return FALSE
	if (!ladder_target_key)
		var/obj/structure/target = deployed_target()
		if (target)
			// Bind all identifiable legacy ladders before removing the old flag.
			// Otherwise a shared turf could make the remaining ladder ambiguous.
			var/support_key = target.ensure_siege_ladder_support_key()
			for (var/obj/item/weapon/siegeladder/ladder in loc)
				if (!ladder.ladder_target_key && ladder.deployed_target() == target)
					ladder.ladder_target_key = support_key
			if (!initial(target.climbable))
				target.climbable = FALSE
	anchored = FALSE
	deployed = FALSE
	ladder_target_key = null
	icon_state = initial(icon_state)
	return TRUE

/obj/item/weapon/siegeladder/attack_hand(mob/user as mob)
	if (deployed)
		user.visible_message(
			SPAN_DANGER("[user] starts removing \the [src]!"),
			SPAN_DANGER("You start removing \the [src]!"))
		if (do_after(user, 8 SECONDS, src) && retract())
			user.visible_message(
				SPAN_DANGER("[user] has removed \the [src]!"),
				SPAN_DANGER("You have removed \the [src]!"))
			user.put_in_any_hand_if_possible(src, prioritize_active_hand = TRUE)
	else
		..()

/obj/item/weapon/siegeladder/metal
	name = "ladder"
	desc = "A metal ladder, good for climbing things."
	icon_state = "metal_ladder"
	depicon = "metal_ladder_dep"
	flags = CONDUCT
	flammable = FALSE

/obj/item/weapon/siegeladder/grapplinghook
	name = "grappling hook"
	desc = "A grappling hook attached to a rope, good for climbing things."
	icon_state = "grapplehook"
	depicon = "grapplehook_dep"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	slot_flags = SLOT_SHOULDER | SLOT_ID

/obj/item/weapon/fishing
	name = "fishing pole"
	desc = "A classic fishing pole."
	icon = 'icons/obj/items.dmi'
	icon_state = "fishing"
	slot_flags = SLOT_BACK
	force = WEAPON_FORCE_NORMAL
	throwforce = WEAPON_FORCE_NORMAL
	w_class = ITEM_SIZE_NORMAL
	flags = FALSE

	attack_verb = list("bashed", "whacked")
	flammable = TRUE

/obj/item/weapon/fishing/net
	name = "fishing net"
	desc = "A classic fishing net, made of fibrous rope."
	w_class = ITEM_SIZE_SMALL
	icon_state = "fishing_net"
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	slot_flags = null
	attack_verb = list("slapped")
	flammable = TRUE

/obj/item/weapon/fishing/modern
	name = "fishing rod"
	desc = "A modern fishing pole."
	icon = 'icons/obj/items.dmi'
	icon_state = "fishing_modern"
	slot_flags = SLOT_BACK
	force = WEAPON_FORCE_NORMAL
	throwforce = WEAPON_FORCE_NORMAL
	w_class = ITEM_SIZE_NORMAL

	attack_verb = list("bashed", "whacked")
	flammable = TRUE

/obj/item/weapon/goldsceptre
	name = "gold sceptre"
	desc = "A sceptre made of gold."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "goldsceptre"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_NORMAL+4
	throwforce = WEAPON_FORCE_NORMAL-1
	w_class = ITEM_SIZE_SMALL
	attack_verb = list("bashed", "battered", "bludgeoned", "whacked")

/*
 * Wrench
 */
/obj/item/weapon/shears
	name = "shears"
	tool_material = "iron"
	desc = "A tool used to collect wool from sheep."
	icon = 'icons/obj/items.dmi'
	icon_state = "shears"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	flags = CONDUCT
	force = WEAPON_FORCE_NORMAL
	throwforce = WEAPON_FORCE_NORMAL
	w_class = ITEM_SIZE_SMALL

	attack_verb = list("bashed", "battered", "bludgeoned", "whacked")

//////////////////////////////////////////////////////WELDER///////////////////////////////////////////////////////////
/obj/item/weapon/weldingtool
	tool_flags = TOOL_WELDER
	name = "welding tool"
	desc = "used to weld metals together"
	icon = 'icons/obj/items.dmi'
	icon_state = "ww2_welder_off"
	var/on_state = "ww2_welder_on"
	var/off_state = "ww2_welder_off"
	flags = CONDUCT
	slot_flags = SLOT_BELT

	//Amount of OUCH when it's thrown
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	throw_speed = TRUE
	throw_range = 5
	w_class = ITEM_SIZE_NORMAL
	attack_verb = list("bashed", "battered", "bludgeoned", "whacked")
/*	var/welding = FALSE

/obj/item/weapon/weldingtool/process(var/mob/living/human/L, var/obj/item/weapon/reagent_containers/glass/welding_tank/FM = null)
	if (welding)
		if (!L.back || !istype(L.back,/obj/item/weapon/reagent_containers/glass/welding_tank))
			to_chat(L, "<span class='warning'>You need a fuel tank on your back in order to be able to use a welder!</span>")
			setWelding(0)
			return

		if (istype(L.back,/obj/item/weapon/reagent_containers/glass/welding_tank))
			FM = L.back

		if (!FM)
			to_chat(L, "<span class='warning'>You need a fuel tank on your back in order to be able to use a welder!</span>")
			setWelding(0)
			return

		if (prob(5))
			remove_fuel(1)

		if (get_fuel(FM) < 1)
			setWelding(0)

/obj/item/weapon/weldingtool/attack_self(mob/user as mob)
	setWelding(!welding, usr)
	return

//Returns the amount of fuel in the welder
/// Returns the amount of gasoline in fuel tank FM.
/obj/item/weapon/weldingtool/proc/get_fuel(var/obj/item/weapon/reagent_containers/glass/welding_tank/FM)
	return FM.reagents.get_reagent_amount("gasoline")


//Removes fuel from the welding tool. If a mob is passed, it will perform an eyecheck on the mob. This should probably be renamed to use()
/// Uses amount fuel from tank FM while welding. Returns FALSE if the tool is off or short on fuel.
/obj/item/weapon/weldingtool/proc/remove_fuel(var/amount = TRUE, var/mob/M = null, var/obj/item/weapon/reagent_containers/glass/welding_tank/FM)
	if (!welding)
		return FALSE
	if (get_fuel() >= amount)
		FM.reagents.remove_reagent("gasoline", amount)
		if (M)
			eyecheck(M)
		return TRUE
	else
		if (M)
			to_chat(M, "<span class='notice'>You need more welding fuel to complete this task.</span>")
		return FALSE

//Returns whether or not the welding tool is currently on.
/// Returns whether the welding tool is lit.
/obj/item/weapon/weldingtool/proc/isOn()
	return welding

/obj/item/weapon/weldingtool/update_icon()
	..()
	icon_state = welding ? on_state : off_state
	var/mob/M = loc
	if (istype(M))
		M.update_inv_l_hand()
		M.update_inv_r_hand()

//Sets the welding state of the welding tool. If you see W.welding = TRUE anywhere, please change it to W.setWelding(1)
//so that the welding tool updates accordingly
/// Turns the welding tool on or off for M, using fuel from tank FM.
/obj/item/weapon/weldingtool/proc/setWelding(var/set_welding, var/mob/M, var/obj/item/weapon/reagent_containers/glass/welding_tank/FM)
	var/turf/T = get_turf(src)
	//If we're turning it on
	if (set_welding && !welding)
		if (get_fuel() > 0)
			if (M)
				to_chat(M, "<span class='notice'>You switch the [src] on.</span>")
			else if (T)
				T.visible_message("<span class='danger'>\The [src] turns on.</span>")
			force = WEAPON_FORCE_PAINFUL
			damtype = "fire"
			w_class = ITEM_SIZE_LARGE
			welding = TRUE
			update_icon()
			set_light(l_range = 1.4, l_power = TRUE, l_color = COLOR_ORANGE)
			processing_objects |= src
		else
			if (M)
				to_chat(M, "<span class='notice'>You need more welding fuel to complete this task.</span>")
			return
	//Otherwise
	else if (!set_welding && welding)
		processing_objects -= src
		if (M)
			to_chat(M, "<span class='notice'>You switch \the [src] off.</span>")
		else if (T)
			T.visible_message("<span class='warning'>\The [src] turns off.</span>")
		force = WEAPON_FORCE_WEAK
		damtype = "brute"
		w_class = initial(w_class)
		welding = FALSE
		update_icon()
		set_light(l_range = FALSE, l_power = FALSE, l_color = COLOR_ORANGE)

//Decides whether or not to damage a player's eyes based on what they're wearing as protection
//Note: This should probably be moved to mob
/// Checks and applies welding flash damage to the eyes of user.
/obj/item/weapon/weldingtool/proc/eyecheck(mob/user as mob)
	if (!ishuman(user))	return TRUE
	if (istype(user, /mob/living/human))
		var/mob/living/human/H = user
		var/obj/item/organ/eyes/E = H.internal_organs_by_name["eyes"]
		if (!E)
			return
		var/safety = H.eyecheck()
		switch(safety)
			if (FLASH_PROTECTION_MODERATE)
				to_chat(H, "<span class='warning'>Your eyes sting a little.</span>")
				E.damage += rand(1, 2)/2
				if (E.damage > 12)
					H.eye_blurry += rand(3,6)/2
			if (FLASH_PROTECTION_NONE)
				to_chat(H, "<span class='warning'>Your eyes burn.</span>")
				E.damage += rand(2, 4)/2
				if (E.damage > 10)
					E.damage += rand(4,10)/2
			if (FLASH_PROTECTION_REDUCED)
				to_chat(H, "<span class='danger'>Your equipment intensify the welder's glow. Your eyes itch and burn severely.</span>")
				H.eye_blurry += rand(12,20)/2
				E.damage += rand(12, 16)/2
		if (safety<FLASH_PROTECTION_MAJOR)
			if (E.damage > 10)
				to_chat(user, "<span class='warning'>Your eyes are really starting to hurt. This can't be good for you!</span>")

			if (E.damage >= E.min_broken_damage)
				to_chat(H, "<span class='danger'>You go blind!</span>")
				H.sdisabilities |= BLIND
			else if (E.damage >= E.min_bruised_damage)
				to_chat(H, "<span class='danger'>You go blind!</span>")
				H.eye_blind = 5
				H.eye_blurry = 5
				H.disabilities |= NEARSIGHTED
				spawn(100)
					H.disabilities &= ~NEARSIGHTED




/obj/item/weapon/reagent_containers/glass/welding_tank
	name = "portable welding tank"
	desc = "A portable welding tank using gasoline as a fuel source."
	icon = 'icons/obj/barrel.dmi'
	icon_state = "welding_tank"
	item_state = "welding_tank"
	flags = CONDUCT
	sharp = FALSE
	edge = FALSE
	flags = CONDUCT
	nothrow = TRUE
	attack_verb = list("bashed", "hit")
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	flammable = TRUE
	w_class = 10
	slot_flags = SLOT_BACK
	throw_speed = 1
	throw_range = 1
	amount_per_transfer_from_this = 5
	volume = 100
	density = FALSE

/obj/item/weapon/reagent_containers/glass/welding_tank/filled/New()
	..()
	reagents.add_reagent("gasoline",100)
///////////////////////////////////////END OF WELDER/////////////////////////////////////////////////////////////////////////
Shinobi's unfinished welder stuff - siro*/


/obj/item/weapon/gongmallet
	name = "gong mallet"
	desc = "A wooden mallet used to hit a gong."
	icon_state = "gongmallet"
	item_state = "gongmallet"
	flags = CONDUCT
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_NORMAL + 2
	w_class = ITEM_SIZE_SMALL
	throwforce = WEAPON_FORCE_NORMAL
	throw_speed = 5
	throw_range = 5

	attack_verb = list("jabbed", "hit", "bashed")
	flammable = TRUE

/obj/item/weapon/compass
	name = "compass"
	desc = "An instrument containing a magnetized pointer which shows the direction of magnetic north and bearings from it."
	icon = 'icons/obj/items.dmi'
	icon_state = "compass"
	slot_flags = SLOT_BELT | SLOT_POCKET | SLOT_ID
	w_class = ITEM_SIZE_TINY
	force = WEAPON_FORCE_HARMLESS
	throwforce = WEAPON_FORCE_HARMLESS
	var/time = 10 SECONDS
	var/max_offset = 6

/obj/item/weapon/compass/attack_self(mob/user as mob)
	to_chat(user, SPAN_NOTICE(sea_heading_reading(user, sea_heading_precision(src), "the needle"))) // naval/sea_heading_instruments.dm
	var/offset = rand(-max_offset,max_offset)
	var/pos_x = user.x + offset
	var/pos_y = user.y + offset
	var/lat_x = round((world.maxx)/3)
	var/lat_y = round((world.maxy)/3)

	var/pos_dir_x = "-UNKNOWN"
	var/pos_dir_y = "UNKNOWN"

	var/pos_message = "You're in the [pos_dir_y][pos_dir_x] of the area."
	if (do_after(user,time,src))
		if (pos_x <= lat_x)
			pos_dir_x = "WEST"
		else if (pos_x >= 2*lat_x)
			pos_dir_x = "EAST"
		else
			pos_dir_x = ""

		if (pos_y <= lat_y)
			pos_dir_y = "SOUTH"
		else if (pos_y >= 2*lat_y)
			pos_dir_y = "NORTH"
		else
			pos_dir_y = ""

		if (pos_dir_x != "" || pos_dir_y != "")
			pos_message = "You're in the <b>[pos_dir_y][pos_dir_x]</b> of the area."
		else
			pos_message = "You're in the <b>CENTER</b> of the area."
		to_chat(usr, "You estimate your position to be <b>[pos_x];[pos_y]</b>. [pos_message]")

/obj/item/weapon/compass/modern
	name = "navigation tablet"
	desc = "A tablet programmed specifically to navigate people through rough terrain and to let them know where they are."
	icon_state = "compass_modern"
	slot_flags = SLOT_BELT
	time = 3
	max_offset = 2
	secondary_action = TRUE
	var/on = FALSE

/obj/item/weapon/compass/modern/attack_self(mob/user as mob)
	if (!on)
		to_chat(usr, SPAN_WARNING("You need to turn the tablet on."))
		return
	else
		. = ..()

/obj/item/weapon/compass/modern/AltClick(mob/user)
	if (!istype(user, /mob/living) || user.incapacitated() || (loc != user && (!isturf(loc) || !user.Adjacent(src))))
		return
	..()
	turn_on()

/obj/item/weapon/compass/modern/verb/turn_on()
	set name = "Toggle Power"
	set category = null
	if (!on)
		on = TRUE
		icon_state = "compass_modern_on"
		update_icon()
		return
	else
		on = FALSE
		icon_state = "compass_modern"
		update_icon()
		return

/obj/item/weapon/compass/modern/tacmap
	name = "tactical map"
	desc = "A tablet programmed specifically to navigate combatants through rough terrain and to let them know where they are."
	var/image/img

/obj/item/weapon/compass/modern/tacmap/New()
	..()
	switch (map.ID)
		if (MAP_OPERATION_FALCON)
			img = image(icon = 'icons/minimaps.dmi', icon_state = "operation_falcon_map")

/obj/item/weapon/compass/modern/tacmap/examine(mob/user)
	if (!img)
		return ..()
	var/icon/flat = new /icon(img.icon, img.icon_state)
	show_browse(user, flat, "window=popup;size=630x630")

//////////////////////////////////////////LOCKPICK/////////////////////////////////////////////////////////////////////////////
/obj/item/weapon/lockpick
	name = "lockpick"
	desc = "A lockpick. Used to unlock chests and doors. It does require some skill though."
	icon = 'icons/obj/items.dmi'
	icon_state = "lockpick"
	flags = CONDUCT
	slot_flags = SLOT_BELT | SLOT_POCKET
	force = 5
	throwforce = WEAPON_FORCE_NORMAL
	w_class = ITEM_SIZE_TINY

	attack_verb = list("shanked", "jabbed", "stabbed","shiv'd")
