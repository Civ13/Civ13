// A wizard's clothes and goods (Station Crew): the robe and hat most spells
// need, the scroll of passage and the mending draught.

/obj/item/clothing/suit/wizard_robe
	name = "wizard's robe"
	desc = "A long midnight blue robe with silver stars sewn down the front and wide sleeves to hide the hands in."
	icon = 'icons/obj/wizard.dmi'
	icon_state = "robe"
	item_state = "robe"
	item_icons = list(
		slot_wear_suit_str = 'icons/mob/wizard.dmi',
		slot_l_hand_str = 'icons/mob/items/lefthand_wizard.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_wizard.dmi',
		)
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS
	flammable = FALSE
	w_class = ITEM_SIZE_NORMAL

/obj/item/clothing/suit/wizard_robe/examine(mob/user)
	..()
	if (wizard_role(user))
		to_chat(user, SPAN_NOTICE("Most of your spells need this and your hat worn."))

// Bought with points: the same robe with steel wire in its weave.
/obj/item/clothing/suit/wizard_robe/warded
	name = "warded robe"
	desc = "A long midnight blue robe with silver stars sewn down the front. Steel wire runs through its weave, and it hangs heavy."
	armor = list(melee = 35, arrow = 35, gun = 30, energy = 25, bomb = 25, bio = 10, rad = FALSE)

/obj/item/clothing/head/wizard_hat
	name = "wizard's hat"
	desc = "A tall blue hat with a wide brim, bent at the tip, and a silver band."
	icon = 'icons/obj/wizard.dmi'
	icon_state = "hat"
	item_state = "hat"
	item_icons = list(
		slot_head_str = 'icons/mob/wizard.dmi',
		slot_l_hand_str = 'icons/mob/items/lefthand_wizard.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_wizard.dmi',
		)
	body_parts_covered = HEAD
	flammable = FALSE

// ---------------------------------------------------------------- scroll

// Reads the reader away to a department. Blank to anyone who is not a wizard.
/obj/item/weapon/wizard_scroll
	name = "scroll of passage"
	desc = "A rolled sheet of vellum tied with a blue ribbon."
	icon = 'icons/obj/wizard.dmi'
	icon_state = "scroll"
	item_state = "scroll"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_wizard.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_wizard.dmi',
		)
	w_class = ITEM_SIZE_SMALL
	force = 0
	flammable = TRUE
	var/uses = 2

/obj/item/weapon/wizard_scroll/examine(mob/user)
	..()
	if (wizard_role(user))
		to_chat(user, SPAN_NOTICE("Read it to go to a department of your choice. [uses] reading\s left."))

/obj/item/weapon/wizard_scroll/attack_self(mob/living/human/user)
	if (!wizard_role(user))
		to_chat(user, SPAN_NOTICE("You unroll \the [src]. It is blank."))
		return TRUE
	var/place = player_input(user, "Where to?", name, null, "anything", station_wizard_places(), TRUE)
	if (place)
		read_to(user, place)
	return TRUE

/// Takes user to place and uses up one reading. Returns TRUE when they went.
/obj/item/weapon/wizard_scroll/proc/read_to(mob/living/human/user, place)
	if (QDELETED(src) || uses <= 0 || loc != user || user.incapacitated() || user.restrained() || !isturf(user.loc))
		return FALSE
	if (!wizard_can_speak(user))
		to_chat(user, SPAN_WARNING("You cannot speak the words."))
		return FALSE
	var/list/landing = station_wizard_landing(place, user)
	if (!landing)
		to_chat(user, SPAN_WARNING("No room there has air and space for you."))
		return FALSE
	uses--
	user.say("PORTA APERTA: [uppertext(place)]!")
	wizard_travel(user, landing[1], landing[2])
	if (uses <= 0)
		to_chat(user, SPAN_NOTICE("The scroll crumbles to dust."))
		qdel(src)
	return TRUE

// ---------------------------------------------------------------- draught

/obj/item/weapon/wizard_draught
	name = "mending draught"
	desc = "A squat bottle of something green that glows a little."
	icon = 'icons/obj/wizard.dmi'
	icon_state = "draught"
	item_state = "draught"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_wizard.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_wizard.dmi',
		)
	w_class = ITEM_SIZE_SMALL
	force = 0
	var/heals = 60

/obj/item/weapon/wizard_draught/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It smells of mint and closes the wounds of whoever drinks it."))

/obj/item/weapon/wizard_draught/attack_self(mob/living/human/user)
	if (!istype(user))
		return FALSE
	drink(user)
	return TRUE

/obj/item/weapon/wizard_draught/attack(mob/living/human/M, mob/living/user)
	if (!istype(M) || M.stat == DEAD)
		return FALSE
	if (M != user)
		user.visible_message(SPAN_WARNING("[user] starts to pour \the [src] into [M]'s mouth."))
		if (!do_after(user, 30, M))
			return TRUE
	drink(M)
	return TRUE

/// Heals M of wounds and burns and stops their bleeding. The bottle is used up.
/obj/item/weapon/wizard_draught/proc/drink(mob/living/human/M)
	playsound(M.loc, 'sound/items/drink.ogg', 40, TRUE)
	M.heal_overall_damage(heals, heals)
	for (var/obj/item/organ/external/E in M.organs)
		E.bandage()
	M.visible_message(SPAN_NOTICE("[M] drinks \the [src]."), SPAN_NOTICE("You drink \the [src]. Your wounds close."))
	qdel(src)
