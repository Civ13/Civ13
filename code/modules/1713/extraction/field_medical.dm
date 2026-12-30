// Field surgical kits (CMS, Surv12) and combat stim injectors for Extraction raids.

/obj/item/weapon/extraction_surgery
	name = "field surgical kit"
	desc = "Compact trauma kit for stabilizing badly injured limbs in the field."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "cms"
	item_state = "cms"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
		)
	w_class = ITEM_SIZE_SMALL
	var/uses = 5
	var/max_uses = 5
	var/surgery_delay = 120
	var/repairs_fractures = FALSE
	var/restore_amount = 35

/obj/item/weapon/extraction_surgery/cms
	name = "CMS surgical kit"
	desc = "Compact Medical Surgical kit (5 uses). Stabilizes crippled limbs in 12 seconds."
	uses = 5
	max_uses = 5
	surgery_delay = 120
	repairs_fractures = FALSE
	restore_amount = 30

/obj/item/weapon/extraction_surgery/surv12
	name = "Surv12 field surgical kit"
	desc = "Extended field surgical kit (15 uses). Stabilizes crippled limbs and sets fractures in 16 seconds."
	icon_state = "surv12"
	item_state = "surv12"
	uses = 15
	max_uses = 15
	surgery_delay = 160
	repairs_fractures = TRUE
	restore_amount = 45

/obj/item/weapon/extraction_surgery/attack(mob/living/human/M, mob/living/human/user)
	if (!istype(M) || !istype(user))
		return ..()
	if (uses <= 0)
		to_chat(user, "[src] has no sterile supplies left.")
		return TRUE
	user.visible_message("<span class='notice'>[user] begins field surgery on [M] with [src].</span>")
	if (!do_after(user, surgery_delay, M))
		to_chat(user, "Field surgery interrupted.")
		return TRUE
	if (QDELETED(src) || QDELETED(M) || uses <= 0)
		return TRUE
	uses--
	M.adjustBruteLoss(-restore_amount)
	if (repairs_fractures)
		for (var/obj/item/organ/external/E in M.organs)
			if (E.status & ORGAN_BROKEN)
				E.status &= ~ORGAN_BROKEN
	M.updatehealth()
	to_chat(user, "Field surgery complete ([uses]/[max_uses] uses left).")
	return TRUE

/obj/item/weapon/extraction_surgery/attack_self(mob/living/human/user)
	if (istype(user))
		return attack(user, user)
	return ..()

// Combat stim autoinjectors reusing Civ13 autoinjector sprites and reagent pipeline.
/obj/item/weapon/reagent_containers/syringe/autoinjector/extraction_stim
	name = "combat stim injector"
	desc = "Single-use tactical combat stimulant autoinjector."
	full_state = "single_use0"

/obj/item/weapon/reagent_containers/syringe/autoinjector/extraction_stim/New()
	..()
	used = FALSE
	icon_state = full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/extraction_stim/update_icon()
	icon_state = used ? "[full_state]_empty" : full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/extraction_stim/proc/apply_stim_effect(mob/living/human/H)
	return

/obj/item/weapon/reagent_containers/syringe/autoinjector/extraction_stim/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !istype(target, /mob/living/human))
		return
	if (used)
		to_chat(user, "[src] is already spent.")
		return
	used = TRUE
	update_icon()
	var/mob/living/human/H = target
	apply_stim_effect(H)

/obj/item/weapon/reagent_containers/syringe/autoinjector/propital
	name = "Propital combat injector"
	desc = "Regenerative combat stimulant that dulls pain and slowly restores tissue."
	full_state = "single_use1"

/obj/item/weapon/reagent_containers/syringe/autoinjector/propital/New()
	..()
	used = FALSE
	icon_state = full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/propital/update_icon()
	icon_state = used ? "[full_state]_empty" : full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/propital/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !istype(target, /mob/living/human))
		return
	if (used)
		to_chat(user, "[src] is already spent.")
		return
	used = TRUE
	update_icon()
	var/mob/living/human/H = target
	H.heal_overall_damage(12, 8)
	H.updatehealth()
	to_chat(H, "Propital surges through your veins, dulling the pain.")

/obj/item/weapon/reagent_containers/syringe/autoinjector/sj6
	name = "SJ6 TGLabs injector"
	desc = "Endurance stimulant that restores stamina and boosts sprint recovery."
	full_state = "single_use2"

/obj/item/weapon/reagent_containers/syringe/autoinjector/sj6/New()
	..()
	used = FALSE
	icon_state = full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/sj6/update_icon()
	icon_state = used ? "[full_state]_empty" : full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/sj6/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !istype(target, /mob/living/human))
		return
	if (used)
		to_chat(user, "[src] is already spent.")
		return
	used = TRUE
	update_icon()
	var/mob/living/human/H = target
	H.nutrition = min(500, H.nutrition + 30)
	H.water = min(500, H.water + 30)
	to_chat(H, "SJ6 kicks in. Your breathing clears and your stride lightens.")

/obj/item/weapon/reagent_containers/syringe/autoinjector/zagustin
	name = "Zagustin hemostatic injector"
	desc = "Rapid clotting agent that halts active bleeding."
	full_state = "single_use4"

/obj/item/weapon/reagent_containers/syringe/autoinjector/zagustin/New()
	..()
	used = FALSE
	icon_state = full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/zagustin/update_icon()
	icon_state = used ? "[full_state]_empty" : full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/zagustin/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !istype(target, /mob/living/human))
		return
	if (used)
		to_chat(user, "[src] is already spent.")
		return
	used = TRUE
	update_icon()
	var/mob/living/human/H = target
	for (var/obj/item/organ/external/E in H.organs)
		E.clamping()
	to_chat(H, "Zagustin rapidly clots your bleeding wounds.")

/obj/item/weapon/reagent_containers/syringe/autoinjector/mule
	name = "M.U.L.E. combat injector"
	desc = "Heavy-load stimulant that relieves stamina drain under heavy gear."
	full_state = "single_use5"

/obj/item/weapon/reagent_containers/syringe/autoinjector/mule/New()
	..()
	used = FALSE
	icon_state = full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/mule/update_icon()
	icon_state = used ? "[full_state]_empty" : full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/mule/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !istype(target, /mob/living/human))
		return
	if (used)
		to_chat(user, "[src] is already spent.")
		return
	used = TRUE
	update_icon()
	var/mob/living/human/H = target
	H.nutrition = min(500, H.nutrition + 50)
	to_chat(H, "M.U.L.E. numbs muscle fatigue under your pack.")

/obj/item/weapon/reagent_containers/syringe/autoinjector/etg_change
	name = "eTG-change regenerative injector"
	desc = "Intensive tissue-repair stimulant for emergency survival."
	full_state = "single_use6"

/obj/item/weapon/reagent_containers/syringe/autoinjector/etg_change/New()
	..()
	used = FALSE
	icon_state = full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/etg_change/update_icon()
	icon_state = used ? "[full_state]_empty" : full_state

/obj/item/weapon/reagent_containers/syringe/autoinjector/etg_change/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !istype(target, /mob/living/human))
		return
	if (used)
		to_chat(user, "[src] is already spent.")
		return
	used = TRUE
	update_icon()
	var/mob/living/human/H = target
	H.heal_overall_damage(25, 15)
	H.updatehealth()
	to_chat(H, "eTG-change rapidly stabilizes your injuries.")
