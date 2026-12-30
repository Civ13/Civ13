// Treatments a medical stack applies to each outer wound it covers.
#define MED_BANDAGE 1
#define MED_DISINFECT 2
#define MED_SALVE 4

/obj/item/stack/medical
	name = "medical pack"
	singular_name = "medical pack"
	icon = 'icons/obj/items.dmi'
	amount = 30
	max_amount = 30
	w_class = ITEM_SIZE_SMALL
	throw_speed = 4
	throw_range = 20
	var/heal_brute = 0
	var/heal_burn = 0
	var/treat_flags = 0				// MED_* flags; 0 means the subtype handles its own use (splints)
	var/heals_wounds = FALSE		// heal_brute/heal_burn also heal human wounds (otherwise only animals)
	var/expert_closes = FALSE		// very high medical skill closes fully treated outer wounds at once
	var/treat_verb = "treats"		// "[user] [treat_verb] a cut on ..."
	var/treat_verb_self = "treat"	// "You [treat_verb_self] a cut on ..."
	value = 0

/obj/item/stack/medical/attack(mob/living/human/C as mob, mob/user as mob)
	if (!istype(C) )
		if (!istype(C, /mob/living/simple_animal))
			to_chat(user, SPAN_WARNING("\The [src] cannot be applied to [C]!"))
		return TRUE

	if (!istype(user, /mob/living/human))
		to_chat(user, SPAN_WARNING("You don't have the dexterity to do this!"))
		return TRUE

	if (!treat_flags)
		return FALSE
	treat(C, user)
	return TRUE

// TRUE when this stack still has something to do for the wound.
/// Returns TRUE when wound W still needs this treatment.
/obj/item/stack/medical/proc/wound_needs(datum/wound/W)
	if (W.internal)
		return FALSE
	if (W.damage <= 0) // it has closed
		return FALSE
	if ((treat_flags & MED_BANDAGE) && !W.bandaged)
		return TRUE
	if ((treat_flags & MED_DISINFECT) && !W.disinfected)
		return TRUE
	if ((treat_flags & MED_SALVE) && !W.salved)
		return TRUE
	return FALSE

/// Returns TRUE when any wound on limb E still needs this treatment.
/obj/item/stack/medical/proc/limb_needs(obj/item/organ/external/E)
	for (var/datum/wound/W in E.wounds)
		if (wound_needs(W))
			return TRUE
	return FALSE

/// Returns the wounds on limb E that still need this treatment: what can't close by itself first, and the deeper before the lighter.
/obj/item/stack/medical/proc/wounds_to_treat(obj/item/organ/external/E)
	var/list/order = list()
	for (var/datum/wound/W in E.wounds)
		if (!wound_needs(W))
			continue
		var/place = 1
		while (place <= order.len && treated_before(order[place], W))
			place++
		order.Insert(place, W)
	return order

/// Returns TRUE when wound A is to be treated before wound B.
/obj/item/stack/medical/proc/treated_before(datum/wound/A, datum/wound/B)
	var/A_closes = A.can_autoheal() ? TRUE : FALSE
	var/B_closes = B.can_autoheal() ? TRUE : FALSE
	return A_closes == B_closes ? A.damage >= B.damage : B_closes

// Subtype hook run before wound treatment; return TRUE when it used the click.
/// Hook run before treating a patient. Return TRUE to stop treatment. FALSE by default.
/obj/item/stack/medical/proc/pre_treat(mob/living/human/H, obj/item/organ/external/affecting, mob/user)
	return FALSE

/// Lets a very skilled healer close up the limb once no wounds on it need treatment.
/obj/item/stack/medical/proc/try_expert_close(obj/item/organ/external/affecting, mob/user)
	var/mob/living/human/healer = user
	if (!expert_closes || !istype(healer) || affecting.open || limb_needs(affecting))
		return
	if (healer.getStatCoeff("medical") >= GET_MIN_STAT_COEFF(STAT_VERY_HIGH))
		affecting.clear_treated_external_wounds()

// Shared wound treatment for every bandage, kit, herb and powder.
/// Treats the targeted limb of H with this stack, performed by user.
/obj/item/stack/medical/proc/treat(mob/living/human/H, mob/user)
	var/obj/item/organ/external/affecting = H.get_organ(user.targeted_organ)
	if (!affecting || !tourniquet_patient_in_reach(H, user))
		return
	if (pre_treat(H, affecting, user))
		return
	if (affecting.open)
		if (can_operate(H) && do_surgery(H, user, src))
			return
		to_chat(user, SPAN_NOTICE("The [affecting.name] is cut open, you'll need more than \the [src]!"))
		return
	if (!limb_needs(affecting))
		to_chat(user, SPAN_WARNING("The wounds on [H]'s [affecting.name] have already been treated."))
		try_expert_close(affecting, user)
		return
	user.visible_message(SPAN_NOTICE("\The [user] starts treating [H]'s [affecting.name]."), \
						SPAN_NOTICE("You start treating [H]'s [affecting.name]."))
	var/used = 0
	var/kneel = 0
	var/mob/living/human/healer = user
	var/list/wounds = wounds_to_treat(affecting)
	if (istype(healer) && healer != H)
		var/treat_time = 0
		var/count = 0
		for (var/datum/wound/W in wounds)
			if (count < amount)
				treat_time += W.damage/5
				count++
		kneel = healer.body_motion_kneel(H, treat_time)
	for (var/datum/wound/W in wounds)
		if (QDELETED(W) || !wound_needs(W))
			continue
		if (used >= amount)
			break
		if (!do_mob(user, H, W.damage/5))
			to_chat(user, SPAN_NOTICE("You must stand still to treat wounds."))
			break
		if (!tourniquet_patient_in_reach(H, user))
			to_chat(user, SPAN_NOTICE("The patient is no longer within reach."))
			break
		if (used >= amount || QDELETED(W) || !wound_needs(W))
			continue // the stack shrank, the wound closed or someone else treated it meanwhile
		user.visible_message(SPAN_NOTICE("\The [user] [treat_verb] \a [W.desc] on [H]'s [affecting.name]."), \
							SPAN_NOTICE("You [treat_verb_self] \a [W.desc] on [H]'s [affecting.name]."))
		if (treat_flags & MED_BANDAGE)
			W.bandage()
		if (treat_flags & MED_DISINFECT)
			W.disinfect()
		if (treat_flags & MED_SALVE)
			W.salve()
		if (heals_wounds)
			W.heal_damage(W.damage_type == BURN ? heal_burn : heal_brute)
		used++
	if (kneel)
		healer.body_motion_stop(kneel, 3)
	// Cleaning the wounds also knocks back an infection that has not spread yet.
	if (used && (treat_flags & MED_DISINFECT) && affecting.germ_level < INFECTION_LEVEL_TWO)
		affecting.germ_level = max(0, affecting.germ_level - 100)
	affecting.update_damages()
	if (used >= amount && limb_needs(affecting))
		to_chat(user, SPAN_WARNING("\The [src] is used up, but there are more wounds to treat on \the [affecting.name]."))
	if (tourniquet_patient_in_reach(H, user))
		try_expert_close(affecting, user)
	if (treat_flags & MED_BANDAGE)
		H.update_bandaging(1)
	H.UpdateDamageIcon()
	H.updatehealth()
	if (used)
		use(min(used, amount))

/obj/item/stack/medical/bruise_pack
	name = "roll of gauze"
	singular_name = "gauze length"
	desc = "Some sterile gauze to wrap around bloody stumps."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "gauze"
	flammable = TRUE
	treat_flags = MED_BANDAGE
	treat_verb = "bandages"
	treat_verb_self = "bandage"

/obj/item/stack/medical/bruise_pack/pre_treat(mob/living/human/H, obj/item/organ/external/affecting, mob/user)
	return try_tourniquet(H, affecting, user)

// Any bandage roll doubles as a tourniquet: tighten it above a severed limb
// artery, or loosen an existing one once the artery has stopped bleeding.
/// Tries to apply a tourniquet made from this pack to the limb of H.
/obj/item/stack/medical/bruise_pack/proc/try_tourniquet(mob/living/human/H, obj/item/organ/external/affecting, mob/user)
	return stack_tourniquet(H, affecting, user, src, 30)

// Tighten a tourniquet with a binding stack, replace a makeshift one, or
// loosen one that is no longer needed. Gauze (lasts 0) only binds a cut artery
// so ordinary bandaging still works and makes a proper tourniquet. Emergency
// bindings (rope, twine) bind any bleeding limb but slip loose after `lasts`
// Life ticks. Returns TRUE when it used the click.
/proc/stack_tourniquet(mob/living/human/H, obj/item/organ/external/affecting, mob/user, obj/item/stack/binding, tie_time, lasts = 0, strip_name = null)
	if (!istype(H) || !affecting || !binding || !affecting.can_take_tourniquet())
		return FALSE
	var/makeshift = lasts > 0
	var/whose = H == user ? "your" : "[H]'s"
	var/can_bind = (affecting.status & ORGAN_ARTERY_CUT) || (makeshift && (affecting.status & ORGAN_BLEEDING))
	if (affecting.tourniquet)
		if (can_bind && affecting.tourniquet_makeshift)
			return tie_stack_tourniquet(H, affecting, user, binding, tie_time, lasts, strip_name, TRUE)
		if (!makeshift && (affecting.status & ORGAN_BLEEDING))
			return FALSE // bandage the bleeding under the tourniquet first
		if (affecting.status & ORGAN_ARTERY_CUT)
			if (makeshift)
				to_chat(user, SPAN_WARNING("The artery in [whose] [affecting.name] is still cut. Keep the tourniquet tight and bandage the wound."))
				return TRUE
			return FALSE // keep it tight; bandage the wounds underneath instead
		user.visible_message(SPAN_NOTICE("\The [user] starts loosening the tourniquet on [H]'s [affecting.name]."), \
							SPAN_NOTICE("You start loosening the tourniquet on [whose] [affecting.name]."))
		if (!do_mob(user, H, 20) || !tourniquet_patient_in_reach(H, user) || !affecting.tourniquet)
			return TRUE
		affecting.remove_tourniquet()
		user.visible_message(SPAN_NOTICE("\The [user] removes the tourniquet from [H]'s [affecting.name]."), \
							SPAN_NOTICE("You remove the tourniquet from [whose] [affecting.name]."))
		return TRUE
	if (!can_bind || affecting.tourniquet_grade() == TOURNIQUET_FULL)
		return FALSE
	return tie_stack_tourniquet(H, affecting, user, binding, tie_time, lasts, strip_name, FALSE)

// TRUE while the helper can still reach the patient: themself, or someone beside them.
/proc/tourniquet_patient_in_reach(mob/living/human/H, mob/user)
	if (QDELETED(H) || QDELETED(user))
		return FALSE
	return H == user || user.Adjacent(H)

/proc/tie_stack_tourniquet(mob/living/human/H, obj/item/organ/external/affecting, mob/user, obj/item/stack/binding, tie_time, lasts, strip_name, replacing)
	var/whose = H == user ? "your" : "[H]'s"
	var/strip = strip_name ? strip_name : (binding.singular_name ? binding.singular_name : binding.name)
	var/action = replacing ? "replacing the makeshift tourniquet on" : "tying \a [strip] tight above the wound on"
	user.visible_message(SPAN_NOTICE("\The [user] starts [action] [H]'s [affecting.name]."), \
						SPAN_NOTICE("You start [action] [whose] [affecting.name]."))
	// The patient must still be in reach and the same limb must still need this treatment.
	if (!do_mob(user, H, tie_time) || !tourniquet_patient_in_reach(H, user) || QDELETED(affecting) || QDELETED(binding) || H.get_organ(affecting.limb_name) != affecting)
		return TRUE
	if (!(affecting.status & ORGAN_ARTERY_CUT) && !(lasts > 0 && (affecting.status & ORGAN_BLEEDING)))
		to_chat(user, SPAN_NOTICE("The [affecting.name] no longer needs a tourniquet."))
		return TRUE
	if (affecting.tourniquet_grade() == TOURNIQUET_FULL || !binding.use(1))
		return TRUE
	affecting.apply_tourniquet(lasts)
	if (lasts)
		user.visible_message(SPAN_NOTICE("\The [user] ties a makeshift tourniquet on [H]'s [affecting.name]. The bleeding slows."), \
							SPAN_NOTICE("You tie a makeshift tourniquet on [whose] [affecting.name]. The bleeding slows, and stops while a hand holds the wound. It won't hold for long: replace it with a bandage roll."))
	else
		user.visible_message(SPAN_NOTICE("\The [user] tightens a tourniquet on [H]'s [affecting.name]. The bleeding stops."), \
							SPAN_NOTICE("You tighten a tourniquet on [whose] [affecting.name]. The bleeding stops. Bandage the wound, then loosen it within half an hour."))
	return TRUE

// Rope and twine are emergency tourniquets: on help intent, tie one above any
// bleeding arm or leg (your own too), or loosen one when it is no longer needed.
/obj/item/stack/material/rope/attack(mob/living/M, mob/living/user, var/target_zone)
	if (emergency_tourniquet(M, user, target_zone, 40, TOURNIQUET_ROPE_TICKS, "length of rope"))
		return TRUE
	return ..()

/obj/item/stack/crude_twine/attack(mob/living/M, mob/living/user, var/target_zone)
	if (emergency_tourniquet(M, user, target_zone, 50, TOURNIQUET_TWINE_TICKS))
		return TRUE
	return ..()

/// Quickly ties an emergency tourniquet on M's target_zone for user using this stack. Returns FALSE if not on a friendly human.
/obj/item/stack/proc/emergency_tourniquet(mob/living/M, mob/living/user, target_zone, tie_time, lasts, strip_name = null)
	if (!ishuman(M) || !ishuman(user) || user.a_intent != I_HELP)
		return FALSE
	var/mob/living/human/H = M
	return stack_tourniquet(H, H.get_organ(target_zone), user, src, tie_time, lasts, strip_name)


/obj/item/stack/medical/advanced/bruise_pack
	name = "trauma kit"
	singular_name = "trauma kit"
	desc = "An advanced trauma kit for severe injuries."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "trauma_kit"
	item_state = "trauma_kit"
	heal_brute = 15
	flammable = TRUE
	treat_flags = MED_BANDAGE|MED_DISINFECT
	heals_wounds = TRUE
	expert_closes = TRUE
	treat_verb = "cleans and dresses"
	treat_verb_self = "clean and dress"

/obj/item/stack/medical/advanced/herbs
	name = "healing herbs"
	singular_name = "healing herb"
	desc = "Healing herbs from bushes. Apply to wounds, plant on ploughed soil, or use in hand to chew one as a slow illness remedy. Take three herbs across ten minutes without letting the remedy run out."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "healing_herbs"
	item_state = null
	amount = 10
	heal_brute = 5
	heal_burn = 5
	treat_flags = MED_DISINFECT|MED_SALVE
	heals_wounds = TRUE
	expert_closes = TRUE
	treat_verb = "rubs healing herbs over"
	treat_verb_self = "rub healing herbs over"

/obj/item/stack/medical/advanced/herbs/small
	amount = 1

/obj/item/stack/medical/advanced/herbs/attack_self(mob/user as mob)
	if (!ishuman(user) || user.stat != CONSCIOUS || !user.can_eat(src))
		return
	var/mob/living/human/H = user
	if (!H.ingested || H.ingested.get_free_space() < 10)
		to_chat(user, SPAN_WARNING("You cannot take another herb dose yet."))
		return
	H.ingested.add_reagent("herbal_remedy", 10)
	to_chat(user, SPAN_NOTICE("You chew a healing herb. It provides about three minutes of slow treatment; take another before it runs out. A full course takes ten minutes."))
	use(1)

/obj/item/stack/medical/advanced/sulfa
	name = "sulfanilamide powder packs"
	singular_name = "powder pack"
	desc = "A pack of powdered sulfanilamide, a sulfamide anti-septic."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "sulfa"
	item_state = "trauma_kit"
	amount = 20
	flammable = TRUE
	treat_flags = MED_DISINFECT
	treat_verb = "spreads sulfanilamide over"
	treat_verb_self = "spread sulfanilamide over"

/obj/item/stack/medical/advanced/sulfa/small
	amount = 5

/obj/item/stack/medical/advanced/ointment
	name = "burn kit"
	singular_name = "burn kit"
	desc = "An advanced treatment kit for severe burns."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "burn_kit"
	item_state = "burn_kit"
	heal_burn = 15
	amount = 10
	treat_flags = MED_SALVE
	heals_wounds = TRUE
	treat_verb = "smears burn ointment over"
	treat_verb_self = "smear burn ointment over"

/obj/item/stack/medical/splint
	name = "medical splints"
	singular_name = "medical splint"
	icon_state = "splint"
	amount = 5
	max_amount = 5
	flags = CONDUCT

// Every limb a splint can go on. Remove splints in the strip window covers the same list.
var/global/list/splintable_organs = list("chest", "head", "groin", "l_arm", "r_arm", "l_leg", "r_leg", "l_hand", "r_hand", "l_foot", "r_foot")

/obj/item/stack/medical/splint/attack(mob/living/human/M as mob, mob/user as mob)
	if (..())
		return TRUE
	if (istype(M, /mob/living/human) && user.targeted_organ != "random")
		var/mob/living/human/H = M
		var/obj/item/organ/external/affecting = H.get_organ(user.targeted_organ)
		if (!affecting)
			return
		var/limb = affecting.name
		if (!(affecting.limb_name in splintable_organs))
			to_chat(user, SPAN_WARNING("You can't apply a splint there!"))
			return
		else if (affecting.status & ORGAN_SPLINTED)
			if (try_set_bone(H, affecting, user)) // bone setting (first_line_care.dm)
				return
			to_chat(user,  SPAN_WARNING("[M]'s [limb] is already splinted!"))
			return
		else if (!(affecting.status & ORGAN_BROKEN) && !affecting.is_dislocated())
			to_chat(user,  SPAN_WARNING("[M]'s [limb] does not need splinting."))
			return
		if (M != user)
			user.visible_message(SPAN_NOTICE("[user] starts to apply \the [src] to [M]'s [limb]."), SPAN_DANGER("You start to apply \the [src] to [M]'s [limb]."), SPAN_DANGER("You hear something being wrapped."))
		else
			if ((!user.hand && affecting.limb_name == "r_arm") || (user.hand && affecting.limb_name == "l_arm"))
				to_chat(user,  SPAN_WARNING("You can't apply a splint to the arm you're using!"))
				return
			user.visible_message(SPAN_NOTICE("[user] starts to apply \the [src] to their [limb]."), SPAN_DANGER("You start to apply \the [src] to your [limb]."), SPAN_DANGER("You hear something being wrapped."))
		if (kneel_wait(user, M, 50))
			if (QDELETED(src) || !can_use(1) || !splint_still_needed(H, affecting, user))
				return
			if (M != user)
				user.visible_message(SPAN_NOTICE("[user] finishes applying \the [src] to [M]'s [limb]."), SPAN_DANGER("You finish applying \the [src] to [M]'s [limb]."), SPAN_DANGER("You hear something being wrapped."))
			else
				if (prob(40 * H.getStatCoeff("medical")))
					user.visible_message(SPAN_NOTICE("[user] successfully applies \the [src] to their [limb]."), SPAN_DANGER("You successfully apply \the [src] to your [limb]."), SPAN_DANGER("You hear something being wrapped."))
				else
					user.visible_message(SPAN_WARNING("[user] fumbles \the [src]."), SPAN_DANGER("You fumble \the [src]."), SPAN_DANGER("You hear something being wrapped."))
					return
			var/applied_type = type
			if (use(1))
				affecting.splint_type = applied_type
				affecting.status |= ORGAN_SPLINTED
		return

// do_mob() with the healer kneeling beside the patient for the wait.
/// Makes the healer kneel and waits for time while treating M. Returns whether the wait completed.
/obj/item/stack/medical/proc/kneel_wait(mob/user, mob/living/M, time)
	var/kneel = 0
	var/mob/living/human/healer = user
	if (istype(healer) && healer != M)
		kneel = healer.body_motion_kneel(M, time)
	. = do_mob(user, M, time)
	if (kneel)
		healer.body_motion_stop(kneel, 3)

// After the wait: the patient is still in reach, the limb is still attached
// and still needs a splint, and nobody else splinted it meanwhile.
/// Returns TRUE when the limb still exists and can still be splinted by user.
/obj/item/stack/medical/splint/proc/splint_still_needed(mob/living/human/H, obj/item/organ/external/affecting, mob/user)
	if (QDELETED(H) || QDELETED(affecting) || H.get_organ(affecting.limb_name) != affecting)
		return FALSE
	if (H != user && !user.Adjacent(H))
		to_chat(user, SPAN_WARNING("[H] is too far away to splint."))
		return FALSE
	if (affecting.status & ORGAN_SPLINTED)
		to_chat(user, SPAN_WARNING("[H]'s [affecting.name] is already splinted!"))
		return FALSE
	if (!(affecting.status & ORGAN_BROKEN) && !affecting.is_dislocated())
		return FALSE
	return TRUE

/obj/item/stack/medical/splint/small
	amount = 1

// Sticks lashed to a broken limb: the splint every era can make from wood.
/obj/item/stack/medical/splint/wooden
	name = "wooden splints"
	singular_name = "wooden splint"
	desc = "Straight sticks for lashing a broken limb still while it heals."
	icon = 'icons/obj/wooden_splint.dmi'
	icon_state = "wooden_splint"
	item_state = "wooden_splint"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_wooden_splint.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_wooden_splint.dmi',
		)
	amount = 1
	flags = 0
	flammable = TRUE
/obj/item/stack/medical/bruise_pack/bint
	name = "cloth bandages"
	singular_name = "cloth bandage"
	icon = 'icons/obj/surgery.dmi'
	icon_state = "bint"
	heal_brute = 10 // for healing dogs and other animals
	amount = 10

/obj/item/stack/medical/bruise_pack/bint/small
	amount = 1

/obj/item/stack/medical/bruise_pack/bint/medic
	amount = 40

/obj/item/stack/medical/bruise_pack/bint/leather
	name = "leather bandages"
	singular_name = "leather bandage"
	desc = "A crude bandage, made of thin animal leather."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "leatherbandage"
	heal_brute = 6 // for healing dogs and other animals
	amount = 6

// Cloth woven with silver thread: dresses and disinfects each wound, the
// antiseptic dressing of eras before sulfa drugs. Still ties a tourniquet.
/obj/item/stack/medical/bruise_pack/silver
	name = "silver dressings"
	singular_name = "silver dressing"
	desc = "Bandages woven with silver thread. Silver keeps the wound clean while it heals."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "gauze"
	amount = 5
	treat_flags = MED_BANDAGE|MED_DISINFECT
	treat_verb = "dresses and cleans"
	treat_verb_self = "dress and clean"

/obj/item/stack/medical/bruise_pack/gauze
	name = "roll of gauze"
	singular_name = "gauze length"
	icon = 'icons/obj/surgery.dmi'
	icon_state = "gauze"
	heal_brute = 10 // for healing dogs and other animals
	amount = 10

/obj/item/bag_valve_mask
	name = "bag valve mask"
	desc = "A hand-held device commonly used to provide positive pressure ventilation to patients who are not breathing or not breathing adequately."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "valvemask"
/obj/item/bag_valve_mask/attack(var/mob/living/human/M as mob, var/mob/user as mob)
	if (!ishuman(M) || QDELETED(M))
		return
	if (M.check_mouth_coverage())
		to_chat(user, SPAN_WARNING("Uncover their mouth first!"))
		return
	user.visible_message("[user] starts to attach \the [src] to [M].", "You start to attach \the [src] to [M].")
	// Watch the patient, not the device, and recheck reach and the mouth afterwards (#5480).
	if (do_after(user, 80, M)) // TO-DO: Make it dependent on medical skill
		if (QDELETED(M) || loc != user || (M != user && !user.Adjacent(M)))
			return
		if (M.check_mouth_coverage())
			to_chat(user, SPAN_WARNING("Uncover their mouth first!"))
			return
		M.adjustOxyLoss(-7)
		user.visible_message(SPAN_NOTICE("[user] manually ventilates [M]."), SPAN_NOTICE("You manually ventilate [M]."))
		return

/obj/item/revival_kit
	name = "revival kit"
	desc = "A full sized hospital and multiple years of rehabilitation in only couple of seconds, a true gift from the gods! Better not be greedy..."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "revival"
/obj/item/revival_kit/attack(var/mob/living/human/M as mob, var/mob/user as mob)
	if (istype(M) && M.stat == DEAD && M.body_unrevivable()) // death_burial.dm
		to_chat(user, SPAN_WARNING("[M]'s body has been desecrated. Nothing can bring them back."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts trying to revive [M]."), SPAN_NOTICE("You determinately start trying to perform the work of gods on [M]."))
	if (!do_after(user, 120, src))
		user.visible_message(SPAN_NOTICE("[user] stops trying to revive [M]."), SPAN_NOTICE("You stop trying to revive [M]."))
		return
	var/was_dead = M.stat == DEAD
	M.revive()
	if (QDELETED(M) || (was_dead && M.stat == DEAD))
		to_chat(user, SPAN_WARNING("The revival failed."))
		return
	if (!M.ckey && M.lastKnownCkey)
		M.ckey = M.lastKnownCkey
	user.visible_message("<font size=4>[user] delivers a message from the GODS by reviving from [M] the dead!</font>", "<font size=4>You did something only a GOD could achieve by reviving [M]!</font>")
	playsound(get_turf(M), "sound/hallelujah!.ogg", 120, FALSE)
	if (M.ckey == user.ckey)
		to_chat(user, SPAN_DANGER("You were greedy and now you don't feel so good..."))
		spawn(30)
			M.gib()
	qdel(src)
