/obj/item/clothing
	name = "clothing"
	siemens_coefficient = 0.9
	var/flash_protection = FLASH_PROTECTION_NONE	// Sets the item's level of flash protection.
	var/tint = TINT_NONE							// Sets the item's level of visual impairment tint.
	var/list/species_restricted = null				// Only these species can wear this kit.
	var/gunshot_residue								// Used by forensics.

	var/list/accessories = list()
	var/list/valid_accessory_slots
	var/list/restricted_accessory_slots
	health = 32
	dropsound = 'sound/effects/drop_clothing.ogg'
	flammable = TRUE
	var/restricts_view = 0 // If it restricts the viewing cone - check hide.dmi: 0 means "combat". 1 means "helmet". 2 means "narrow"

	var/dirtyness = 0
	var/fleas = FALSE
	var/flea_typhus = FALSE // whether these fleas carry typhus; rolled when they arrive

	var/ripable = FALSE
	var/rag_amount = 1
	secondary_action = TRUE

/obj/item/clothing/secondary_attack_self(mob/living/human/user)
	if (!secondary_action || !ripable || rag_amount <= 0 || user?.get_active_hand() != src)
		return
	if (outbreak_tear_up(src, user)) // outbreak/torn_clothes.dm
		return
	var/turf/T = get_turf(user)
	if (!T)
		return
	to_chat(user, SPAN_WARNING("You start ripping apart \the [src]..."))
	if (!do_after(user, 100, T) || QDELETED(src) || user.get_active_hand() != src)
		return
	playsound(user.loc, 'sound/items/poster_ripped.ogg', 100, TRUE)
	to_chat(user, SPAN_WARNING("You rip \the [src] apart into rags."))
	// Don't merge with loose rags while trying to hand over the result.
	var/obj/item/stack/material/rags/R = new/obj/item/stack/material/rags(T, rag_amount, FALSE)
	qdel(src)
	user.put_in_hands(R)

//Updates the icons of the mob wearing the clothing item, if any.
/// Hook to refresh the clothing's worn icon. Does nothing by default.
/obj/item/clothing/proc/update_clothing_icon()
	return

// Aurora forensics port.
/obj/item/clothing/clean_blood()
	. = ..()
	gunshot_residue = null

/obj/item/clothing/check_health(consumed)
	if (health <= 0)
		visible_message("\The [src] falls apart!")
		if (ripable && rag_amount > 0)
			new/obj/item/stack/material/rags(get_turf(src))
		if (istype(loc, /mob/living))
			var/mob/living/M = loc
			M.drop_from_inventory(src)
		qdel(src)
		return TRUE
	return FALSE

/obj/item/clothing/examine(mob/user)
	..(user)
	var/healthp = (health/initial(health))*100
	switch (healthp)
		if (-100 to 30)
			to_chat(user, "<font color='#7f0000'>Seems to be practically falling apart!</font>")
		if (31 to 55)
			to_chat(user, "<font color='#a74510'>Seems to be in very bad condition.</font>")
		if (56 to 75)
			to_chat(user, "<font color='#cccc00'>Seems to be in a rough condition.</font>")
		if (76 to 90)
			to_chat(user, "<font color='#4d5319'>Seems to be in a somewhat decent condition.</font>")
		if (91 to 1000)
			to_chat(user, "<font color='#245319'>Seems to be in very good condition.</font>")
	switch (dirtyness)
		if (-100 to 29)
			to_chat(user, "Looks clean.")
		if (30 to 49)
			to_chat(user, "Looks a bit dirty.")
		if (50 to 70)
			to_chat(user, "Looks very dirty!")
		if (71 to 200)
			to_chat(user, "Looks extremely dirty!")
	if (fleas)
		to_chat(user, "<b>\The [src] is infested with fleas!</b>")
	if (islist(armor))
		var/protection = bullet_protection_text(armor["gun"])
		if (protection)
			to_chat(user, "<span class='notice'>[protection]</span>")
		var/ballistic = ballistic_note()
		if (ballistic)
			to_chat(user, "<span class='notice'>[ballistic]</span>")
	examine_laundry(user)
///////////////////////////////////////////////////////////////////////

/obj/item/clothing/head/helmet
	restricts_view = 0
	health = 35
// Ears: headsets, earmuffs and tiny objects
	ripable = FALSE
	flags = CONDUCT

/obj/item/clothing/ears
	name = "ears"
	w_class = ITEM_SIZE_TINY
	throwforce = 2
	slot_flags = SLOT_EARS

/obj/item/clothing/ears/attack_hand(mob/user as mob)
	if (!user) return

	if (loc != user || !istype(user,/mob/living/human))
		..()
		return

	var/mob/living/human/H = user
	if (H.l_ear != src && H.r_ear != src)
		..()
		return

	var/obj/item/worn = src
	if (istype(src, /obj/item/clothing/ears/offear))
		var/obj/item/clothing/ears/offear/display_ear = src
		worn = display_ear.worn_ear_item(H)
		if (!worn)
			// A display item can be left behind by older removal code.
			if (user.u_equip(src))
				qdel(src)
			return
	if (!worn.canremove || !user.u_equip(worn))
		return
	user.put_in_hands(worn)
	worn.add_fingerprint(user)

	if (!H.ear_deaf)
		H.ear_deaf = max(H.ear_deaf, TRUE)

/obj/item/clothing/ears/Destroy(mob/user as mob)
	if (!user) return

	if (loc != user || !istype(user,/mob/living/human))
		..()
		return

	var/mob/living/human/H = user
	if (H.ear_deaf)
		H.ear_deaf = max(H.ear_deaf, FALSE)

/obj/item/clothing/ears/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_ears()

/obj/item/clothing/ears/offear
	name = "Other ear"
	w_class = ITEM_SIZE_HUGE
	icon = 'icons/mob/screen/1713Style.dmi'
	icon_state = "block"
	slot_flags = SLOT_EARS | SLOT_TWOEARS

	New(var/obj/O)
		..()
		name = O.name
		desc = O.desc
		icon = O.icon
		icon_state = O.icon_state
		set_dir(O.dir)

/// Finds the real two-ear item represented by this display item on its wearer.
/obj/item/clothing/ears/offear/proc/worn_ear_item(mob/living/human/wearer)
	if (!istype(wearer) || loc != wearer || (wearer.l_ear != src && wearer.r_ear != src))
		return null
	var/obj/item/worn = wearer.l_ear == src ? wearer.r_ear : wearer.l_ear
	if (QDELETED(worn) || worn.loc != wearer || !(worn.slot_flags & SLOT_TWOEARS) || istype(worn, /obj/item/clothing/ears/offear))
		return null
	return worn

/obj/item/clothing/ears/offear/MouseDrop(atom/over_object, src_location, over_location, src_control, over_control, params)
	var/obj/item/worn = worn_ear_item(usr)
	if (worn)
		return worn.MouseDrop(over_object, src_location, over_location, src_control, over_control, params)

/obj/item/clothing/ears/earmuffs
	name = "earmuffs"
	desc = "Protects your hearing from loud noises, and quiet ones as well."
	icon_state = "earmuffs"
	item_state = "earmuffs"
	slot_flags = SLOT_EARS | SLOT_TWOEARS

///////////////////////////////////////////////////////////////////////
//Glasses
/*
SEE_SELF  // can see self, no matter what
SEE_MOBS  // can see all mobs, no matter what
SEE_OBJS  // can see all objs, no matter what
SEE_TURFS // can see all turfs (and areas), no matter what
SEE_PIXELS// if an object is located on an unlit area, but some of its pixels are
		  // in a lit area (via pixel_x,y or smooth movement), can see those pixels
BLIND	 // can't see anything
*/

/obj/item/clothing/glasses
	name = "glasses"
	icon = 'icons/obj/clothing/glasses.dmi'
	w_class = ITEM_SIZE_SMALL
	body_parts_covered = EYES
	slot_flags = SLOT_EYES
	var/vision_flags = FALSE
	var/darkness_view = FALSE//Base human is 2
	var/see_invisible = -1
	var/obj/screen/overlay = null
	ripable = FALSE
	flags = CONDUCT
/obj/item/clothing/glasses/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_eyes()

/*
* GLOVE(s)
*/

/obj/item/clothing/gloves
	name = "gloves"
	gender = PLURAL //Carn: for grammarically correct text-parsing
	w_class = ITEM_SIZE_SMALL
	icon = 'icons/obj/clothing/gloves.dmi'
	icon_state = "leather"
	siemens_coefficient = 0.75
	var/wired = FALSE
	var/obj/item/weapon/cell/cell = FALSE
	var/clipped = FALSE
	var/fingerprint_chance = 0 //How likely the glove is to let fingerprints through
	body_parts_covered = HANDS
	slot_flags = SLOT_GLOVES
	attack_verb = list("challenged")
	ripable = FALSE
/obj/item/clothing/gloves/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_gloves()

// Called just before an attack_hand(), in mob/UnarmedAttack()
/// Hook called when gloves touch A. Return TRUE to cancel the normal attack_hand.
/obj/item/clothing/gloves/proc/Touch(var/atom/A, var/proximity)
	return FALSE // return TRUE to cancel attack_hand()

/obj/item/clothing/gloves/attackby(obj/item/weapon/W, mob/user)
	if (is_tool(W, TOOL_WIRECUTTER) || istype(W, /obj/item/weapon/surgery/scalpel))
		if (clipped)
			to_chat(user, SPAN_NOTICE("\The [src] have already been clipped!"))
			update_icon()
			return

		playsound(loc, 'sound/items/Wirecutter.ogg', 100, TRUE)
		user.visible_message("<span class='red'>[user] cuts the fingertips off of the [src].</span>",
							 "<span class='red'>You cut the fingertips off of the [src].</span>")

		clipped = TRUE
		name = "modified [name]"
		desc = "[desc]<br>They have had the fingertips cut off of them."
		return

/*
* HEAD(s)
*/

/obj/item/clothing/head
	name = "head"
	icon = 'icons/obj/clothing/hats.dmi'
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_hats.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_hats.dmi',
		)
	body_parts_covered = HEAD
	heat_protection = HEAD
	slot_flags = SLOT_HEAD
	flags_inv = BLOCKHEADHAIR
	w_class = ITEM_SIZE_SMALL
	ripable = TRUE
	var/light_overlay = "helmet_light"
	var/light_applied
	var/brightness_on
	var/on = FALSE
	var/list/attachments = list()

/obj/item/clothing/head/attack_self(mob/user)
	if (brightness_on)
		if (!isturf(user.loc))
			to_chat(user, "You cannot turn the light on while in this [user.loc]")
			return
		on = !on
		to_chat(user, "You [on ? "enable" : "disable"] the helmet light.")
		update_flashlight(user)
	else
		return ..(user)

/// Turns the hat's light on or off to match its on state.
/obj/item/clothing/head/proc/update_flashlight(var/mob/user = null)
	if (on && !light_applied)
		set_light(brightness_on)
		light_applied = TRUE
	else if (!on && light_applied)
		set_light(0)
		light_applied = FALSE
	update_icon(user)
	user.update_action_buttons()

/obj/item/clothing/head/attack_generic(var/mob/user)
	if (!istype(user) || !mob_wear_hat(user))
		return ..()

/// Hook for when a mob wears this hat. Returns FALSE by default.
/obj/item/clothing/head/proc/mob_wear_hat(var/mob/user)
	return FALSE

/obj/item/clothing/head/update_icon(var/mob/user)

	overlays.Cut()
	var/mob/living/human/H
	if (istype(user,/mob/living/human))
		H = user

	if (on)

		// Generate object icon.
		if (!light_overlay_cache["[light_overlay]_icon"])
			light_overlay_cache["[light_overlay]_icon"] = image('icons/obj/light_overlays.dmi', light_overlay)
		overlays |= light_overlay_cache["[light_overlay]_icon"]

		// Generate and cache the on-mob icon, which is used in update_inv_head().
		var/cache_key = "[light_overlay][H ? "_[H.species.get_bodytype()]" : ""]"
		if (!light_overlay_cache[cache_key])
			light_overlay_cache[cache_key] = image('icons/mob/light_overlays.dmi', light_overlay)

	if (H)
		H.update_inv_head()

/obj/item/clothing/head/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_head()

/*
* MASK(s)
*/ 

/obj/item/clothing/mask
	name = "mask"
	icon = 'icons/obj/clothing/masks.dmi'
	body_parts_covered = HEAD
	slot_flags = SLOT_MASK
	body_parts_covered = FACE|EYES
	ripable = FALSE
	var/voicechange = FALSE
	var/list/say_messages
	var/list/say_verbs
	var/blocks_scope = FALSE
	heat_protection = HEAD

/obj/item/clothing/mask/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_wear_mask()

/// Hook that lets the mask filter air. Does nothing by default.
/obj/item/clothing/mask/proc/filter_air(datum/gas_mixture/air)
	return

/*
* SHOE(s)
*/

/obj/item/clothing/shoes
	name = "shoes"
	icon = 'icons/obj/clothing/shoes.dmi'
	desc = "Comfortable-looking shoes."
	gender = PLURAL //Carn: for grammarically correct text-parsing
	siemens_coefficient = 0.9
	body_parts_covered = FEET
	slot_flags = SLOT_FEET

	ripable = FALSE
	// A boot sheath (worn_tools.dm) is the one thing sewn into a shoe.
	valid_accessory_slots = list("fitting")
	restricted_accessory_slots = list("fitting")

	permeability_coefficient = 0.50
	slowdown = SHOES_SLOWDOWN
	force = 2
	var/overshoes = FALSE

/// Hook called as the wearer moves onto the walking turf. Does nothing by default.
/obj/item/clothing/shoes/proc/handle_movement(var/turf/walking, var/running)
	return

/obj/item/clothing/shoes/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_shoes()

/*
* SUIT(s)
*/

/obj/item/clothing/suit
	icon = 'icons/obj/clothing/suits.dmi'
	name = "suit"
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|ARMS|LEGS
	armor = list(melee = FALSE, arrow = FALSE, gun = FALSE, energy = FALSE, bomb = FALSE, bio = FALSE, rad = FALSE)
	slot_flags = SLOT_OCLOTHING
	var/blood_overlay_type = "suit"
	siemens_coefficient = 0.9
	w_class = ITEM_SIZE_NORMAL
	ripable = TRUE
	rag_amount = 4
/obj/item/clothing/suit/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_wear_suit()

/*
* UNDER CLOTHING
*/

/obj/item/clothing/under
	cold_protection = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
	min_cold_protection_temperature = 240 // Ordinary layers help in temperate cold, not arctic extremes.
	icon = 'icons/obj/clothing/uniforms.dmi'
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_uniforms.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_uniforms.dmi',
		)
	name = "under"
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
	permeability_coefficient = 0.90
	slot_flags = SLOT_ICLOTHING
	armor = list(melee = FALSE, arrow = FALSE, gun = FALSE, energy = FALSE, bomb = FALSE, bio = FALSE, rad = FALSE)
	w_class = ITEM_SIZE_NORMAL
	ripable = TRUE
	rag_amount = 3
	//var/has_sensor = TRUE //For the crew computer 2 = unable to change mode
//	var/sensor_mode = FALSE
		/*
		1 = Report living/dead
		2 = Report detailed damages
		3 = Report location
		*/
	var/displays_id = TRUE

	//convenience var for defining the icon state for the overlay used when the clothing is worn.

	valid_accessory_slots = list("utility","armband","decor", "sash", "cape", "overcloth", "tie", "armor", "leg_armor", "arm_armor")
	restricted_accessory_slots = list("utility", "armband", "armor", "leg_armor", "arm_armor")


/// Returns the cold protection of the clothing, adjusted for the body parts it covers.
/obj/item/clothing/proc/get_cold_coverage()
	. = cold_protection
	if(istype(src, /obj/item/clothing/under))
		. &= body_parts_covered
		// Older shorts and loincloth templates express coverage as heat protection.
		if(heat_protection)
			. &= heat_protection

/obj/item/clothing/under/attack_hand(var/mob/user)
	if (accessories && accessories.len && (src == user.r_hand || src == user.l_hand))
		if (istype(accessories[1], /obj/item/clothing/accessory/storage/webbing))
			var/obj/item/clothing/accessory/storage/webbing/webbing = accessories[1]
			to_chat(user, "<span class = 'warning'>You start to remove the webbing from [src].</span>")
			if (do_after(user, 50, get_turf(user)))
				to_chat(user, "<span class = 'warning'>You finish removing the webbing from [src].</span>")
				accessories -= webbing
				if (overlays.len == TRUE) // hack
					overlays.Cut()
				else
					overlays -= webbing
				update_icon()
				user.put_in_hands(webbing)
	else
		..()

	if ((ishuman(usr) || issmall(usr)) && loc == user)
		return
	..()

/obj/item/clothing/under/New()
	..()
	item_state_slots[slot_w_uniform_str] = icon_state //TODO: drop or gonna use it?

/obj/item/clothing/under/update_clothing_icon()
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_w_uniform()


/obj/item/clothing/under/examine(mob/user)
	..(user)
