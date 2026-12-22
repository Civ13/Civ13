// Era medicine phase 6f (docs/era-medicine.md): late 20th-century hospital
// machines (Modern Medicine). All four run from a powered cable, like the
// radio jammer: cable them with a cable coil and switch them on.
// - X-ray machine: with a patient lying on a bed, operating table or table
//   beside it, an exposure prints an X-ray film showing broken bones, shrapnel
//   and other foreign objects, lost limbs and damaged organs, read from the
//   patient's organs. Only a trained doctor (medical skill) can read the film.
//   Each exposure gives the patient a small dose of radiation.
// - Ventilator: breathes for a patient buckled in a bed beside it. While it
//   runs it clears held breath and oxygen loss, even when they are
//   unconscious or their lungs are damaged.
// - Dialysis machine: filters a patient buckled in a bed beside it: toxins
//   fall and the chemicals in their blood are slowly purged, which also clears
//   the build-up damaged kidneys cause.
// - Chemo pump: the game has radiation sickness but no cancer, so the pump is
//   its treatment. Loaded with a bag or beaker, it drips the contents into the
//   patient at a set, steady rate; charcoal, potassium iodide or pentetic acid
//   given this way also draws out extra radiation.
// A bedside machine disconnects when the patient leaves the bed or the bed's
// side, and switches off when its power fails. Connections and the on switch
// are not saved: a loaded machine comes back switched off.
// Art: tests/sprites/create_late_medicine.py (icons/obj/late_medicine.dmi).

#define XRAY_POWER 40
#define XRAY_TIME 30
#define XRAY_DOSE 2
#define VENTILATOR_POWER 20
#define VENTILATOR_OXY_HEAL 10
#define DIALYSIS_POWER 25
#define DIALYSIS_TOX_HEAL 2
#define DIALYSIS_PURGE 0.5
#define CHEMO_PUMP_POWER 5
#define CHEMO_RAD_PER_UNIT 5

/obj/structure/late_medicine
	name = "hospital machine"
	desc = "A powered hospital machine."
	icon = 'icons/obj/late_medicine.dmi'
	icon_state = "xray_machine"
	anchored = FALSE
	density = TRUE
	flags = CONDUCT
	powerneeded = 0
	var/on = FALSE
	var/base_state = "xray_machine"
	var/power_draw = 20

/obj/structure/late_medicine/persistence_runtime_var(key)
	return key == "on" || key == "icon_state" || key == "powerneeded" || ..()

/obj/structure/late_medicine/Destroy()
	switch_off()
	return ..()

/obj/structure/late_medicine/update_icon()
	icon_state = on ? "[base_state]_on" : base_state

// The grid behind it: a test can stand in for it.
/// Returns TRUE when the machine is drawing power from its cable.
/obj/structure/late_medicine/proc/machine_powered()
	powerneeded = power_draw
	return powersource && draw_cable_power()

/// Turns the machine on if it is powered, telling user if not. Returns TRUE on success.
/obj/structure/late_medicine/proc/switch_on(mob/user)
	if (!machine_powered())
		powerneeded = 0
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] needs a powered cable."))
		return FALSE
	on = TRUE
	processing_objects |= src
	update_icon()
	return TRUE

/// Turns the machine off and releases its power draw.
/obj/structure/late_medicine/proc/switch_off()
	on = FALSE
	processing_objects -= src
	if (powersource && powerneeded)
		powerneeded = 0
		draw_cable_power()
	update_icon()

/obj/structure/late_medicine/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return
		connect_cable(user, W)
		return
	return ..()

// A patient lying buckled in a bed, medical bed or on an operating table.
/// Returns TRUE when H is lying in a bed or on an operating table.
/proc/late_medicine_in_bed(mob/living/human/H)
	return istype(H) && (istype(H.buckled, /obj/structure/bed) || istype(H.buckled, /obj/structure/medicalbed) || istype(H.buckled, /obj/structure/optable))

// ---- X-ray ----

/obj/structure/late_medicine/xray
	name = "X-ray machine"
	desc = "A tube on a swinging arm over a control box. Cable it to power, lay a patient on a bed or table beside it and use it to take an X-ray film. Each exposure is a small dose of radiation."
	icon_state = "xray_machine"
	base_state = "xray_machine"
	power_draw = XRAY_POWER

// The X-ray reads someone lying in a bed or on a table, not someone standing.
/// Returns TRUE when H is close enough and in a bed or lying on a table for the X-ray.
/obj/structure/late_medicine/xray/proc/patient_ok(mob/living/human/H)
	if (!istype(H) || QDELETED(H) || H.z != z || !within_reach(src, H))
		return FALSE
	if (late_medicine_in_bed(H))
		return TRUE
	return H.lying && isturf(H.loc) && (storey_locate(/obj/structure/table, H.loc, H))

/// Returns the patient in position for the X-ray, or null.
/obj/structure/late_medicine/xray/proc/patient()
	for (var/mob/living/human/H in range(1, src))
		if (storey_out_of_reach(src, H))
			continue
		if (patient_ok(H))
			return H
	return null

/obj/structure/late_medicine/xray/attack_hand(mob/user)
	if (on)
		return
	var/mob/living/human/H = patient()
	if (!H)
		to_chat(user, SPAN_WARNING("Lay a patient on a bed or table beside \the [src] first."))
		return
	if (!switch_on(user))
		return
	user.visible_message(SPAN_NOTICE("[user] takes an X-ray of [H]."), SPAN_NOTICE("You take an X-ray of [H]."))
	if (do_after(user, XRAY_TIME, src) && on && patient_ok(H))
		take_exposure(H)
	switch_off()

// It runs only for the length of an exposure.
/obj/structure/late_medicine/xray/process()
	if (!on)
		processing_objects -= src

// Prints a film of H and gives them the exposure's dose.
/// Takes an X-ray of H, doses them with radiation and prints a film. Returns the film.
/obj/structure/late_medicine/xray/proc/take_exposure(mob/living/human/H)
	var/obj/item/xray_film/film = new(get_turf(src))
	film.record(H)
	H.apply_effect(XRAY_DOSE, IRRADIATE, blocked = 0)
	visible_message(SPAN_NOTICE("\The [src] clicks and prints a film."))
	return film

// What an X-ray shows of H: bones, foreign objects, lost limbs, organs.
/// Returns the list of X-ray findings for H.
/proc/xray_findings(mob/living/human/H)
	. = list()
	if (!istype(H))
		return
	for (var/obj/item/organ/external/E in H.organs)
		var/part = capitalize(E.name)
		if ((E.status & ORGAN_DESTROYED) || E.is_stump())
			. += "[part]: missing."
			continue
		if (E.status & ORGAN_BROKEN)
			. += "[part]: [E.is_compound_fracture() ? "open fracture" : "broken bone"][(E.status & ORGAN_SPLINTED) ? ", splinted" : ""]."
		for (var/obj/O in E.implants)
			. += "[part]: foreign object ([O.name])."
	for (var/obj/item/organ/O in H.internal_organs)
		if (!(O.status & ORGAN_DESTROYED) && !O.is_bruised())
			continue
		var/obj/item/organ/external/parent = H.get_organ(O.parent_organ)
		var/where = parent ? " in the [parent.name]" : ""
		var/state = "damaged"
		if (O.status & ORGAN_DESTROYED)
			state = "destroyed"
		else if (O.is_broken())
			state = "badly damaged"
		. += "[capitalize(O.name)][where]: [state]."

/obj/item/xray_film
	name = "X-ray film"
	desc = "A developed X-ray film. A trained doctor can read the bones and organs on it."
	icon = 'icons/obj/late_medicine.dmi'
	icon_state = "xray_film"
	w_class = ITEM_SIZE_SMALL
	var/patient_name = ""
	var/findings = ""

/// Records H's X-ray findings on the film and names it after them.
/obj/item/xray_film/proc/record(mob/living/human/H)
	patient_name = "[H.real_name ? H.real_name : H.name]"
	name = "X-ray film ([patient_name])"
	var/list/lines = xray_findings(H)
	findings = lines.len ? jointext(lines, "<br>") : "No broken bones, foreign objects or damaged organs."

/// Returns TRUE when user has enough medical skill to read an X-ray film.
/proc/xray_film_readable_by(mob/user)
	if (!ishuman(user))
		return FALSE
	var/mob/living/human/H = user
	return H.getStatCoeff("medical") >= GET_MIN_STAT_COEFF(STAT_MEDIUM_HIGH)

/// Shows user the film's findings, if they are trained to read it.
/obj/item/xray_film/proc/show_to(mob/user)
	if (!findings)
		to_chat(user, SPAN_NOTICE("The film is blank."))
	else if (xray_film_readable_by(user))
		to_chat(user, SPAN_NOTICE("<b>X-ray of [patient_name]</b>:<br>[findings]"))
	else
		to_chat(user, SPAN_NOTICE("You see the pale shapes of bones, but only a trained doctor can read them."))

/obj/item/xray_film/examine(mob/user, distance)
	..(user, distance)
	if (distance <= 1 || loc == user)
		show_to(user)

/obj/item/xray_film/attack_self(mob/user)
	show_to(user)

// ---- Bedside machines ----

/obj/structure/late_medicine/bedside
	density = FALSE
	var/tmp/mob/living/human/attached = null

/obj/structure/late_medicine/bedside/persistence_runtime_var(key)
	return key == "attached" || ..()

/obj/structure/late_medicine/bedside/switch_off()
	attached = null
	..()

/// Returns TRUE when H is close enough and lying buckled in a bed beside the machine.
/obj/structure/late_medicine/bedside/proc/patient_ok(mob/living/human/H)
	return istype(H) && !QDELETED(H) && H.z == z && within_reach(src, H) && late_medicine_in_bed(H)

/// Returns the patient lying beside the machine, or null.
/obj/structure/late_medicine/bedside/proc/patient()
	for (var/mob/living/human/H in range(1, src))
		if (storey_out_of_reach(src, H))
			continue
		if (patient_ok(H))
			return H
	return null

// Connects H and starts the machine. TRUE when it runs.
/// Connects patient H to the machine, switching it on if needed. Returns TRUE on success.
/obj/structure/late_medicine/bedside/proc/connect(mob/living/human/H, mob/user)
	if (!patient_ok(H))
		if (user)
			to_chat(user, SPAN_WARNING("The patient must lie buckled in a bed beside \the [src]."))
		return FALSE
	if (!on && !switch_on(user))
		return FALSE
	attached = H
	if (user)
		user.visible_message(SPAN_NOTICE("[user] connects [H] to \the [src]."), SPAN_NOTICE("You connect [H] to \the [src]."))
	return TRUE

/obj/structure/late_medicine/bedside/attack_hand(mob/user)
	if (on)
		switch_off()
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] off."), SPAN_NOTICE("You switch \the [src] off."))
		return TRUE
	var/mob/living/human/H = patient()
	if (!H)
		to_chat(user, SPAN_WARNING("Lay a patient buckled in a bed beside \the [src] first."))
		return TRUE
	connect(H, user)
	return TRUE

/obj/structure/late_medicine/bedside/MouseDrop(over_object, src_location, over_location)
	..()
	if (!ishuman(over_object) || !ishuman(usr) || usr.incapacitated() || !CanMouseDrop(over_object) || !CanMouseDrop(src))
		return
	connect(over_object, usr)

/obj/structure/late_medicine/bedside/process()
	if (!on)
		processing_objects -= src
		return
	if (!machine_powered())
		visible_message(SPAN_WARNING("\The [src] winds down as its power fails."))
		switch_off()
		return
	if (!patient_ok(attached))
		if (attached)
			visible_message(SPAN_NOTICE("[attached] is disconnected from \the [src]."))
		switch_off()
		return
	if (attached.stat != DEAD)
		treat(attached)

/// Hook for treating the attached patient H each cycle. Does nothing by default.
/obj/structure/late_medicine/bedside/proc/treat(mob/living/human/H)
	return

/obj/structure/late_medicine/bedside/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE(on ? "It is running[attached ? ", connected to [attached]" : ""]." : "It is switched off."))

// ---- Ventilator ----

/obj/structure/late_medicine/bedside/ventilator
	name = "ventilator"
	desc = "A bellows machine on a roll stand. Cable it to power and connect a patient lying in a bed beside it: it breathes for them, even when they are unconscious or their lungs are hurt."
	icon_state = "ventilator"
	base_state = "ventilator"
	power_draw = VENTILATOR_POWER

/obj/structure/late_medicine/bedside/ventilator/treat(mob/living/human/H)
	H.losebreath = 0
	var/oxy = H.getOxyLoss()
	if (oxy > 0)
		H.adjustOxyLoss(-min(oxy, VENTILATOR_OXY_HEAL))

// ---- Dialysis ----

/obj/structure/late_medicine/bedside/dialysis
	name = "dialysis machine"
	desc = "A tall cabinet with a roller pump and a filter. Cable it to power and connect a patient lying in a bed beside it: it filters toxins and slowly purges the chemicals from their blood."
	icon_state = "dialysis_machine"
	base_state = "dialysis_machine"
	power_draw = DIALYSIS_POWER

/obj/structure/late_medicine/bedside/dialysis/treat(mob/living/human/H)
	if (H.getToxLoss() > 0)
		H.adjustToxLoss(-min(H.getToxLoss(), DIALYSIS_TOX_HEAL))
	if (H.reagents)
		for (var/datum/reagent/R in H.reagents.reagent_list.Copy())
			H.reagents.remove_reagent(R.id, DIALYSIS_PURGE)

// ---- Chemo pump ----

/obj/structure/late_medicine/bedside/chemo_pump
	name = "chemo pump"
	desc = "An infusion pump on a pole. Load a bag or beaker, set the rate and connect a patient lying in a bed beside it: it drips the contents in at a steady rate. Charcoal, potassium iodide or pentetic acid given this way also draws out extra radiation."
	icon_state = "chemo_pump"
	base_state = "chemo_pump"
	power_draw = CHEMO_PUMP_POWER
	var/obj/item/weapon/reagent_containers/bag = null // carried
	var/rate = 1

/obj/structure/late_medicine/bedside/chemo_pump/Destroy()
	if (bag)
		bag.forceMove(get_turf(src))
		bag = null
	return ..()

/obj/structure/late_medicine/bedside/chemo_pump/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers/glass) || istype(W, /obj/item/weapon/reagent_containers/blood))
		if (bag)
			to_chat(user, SPAN_WARNING("\The [src] already holds \the [bag]."))
			return
		if (!user.drop_from_inventory(W, src))
			return
		bag = W
		to_chat(user, SPAN_NOTICE("You load \the [W] into \the [src]."))
		return
	return ..()

// Drips up to rate units of the bag into H. Returns the units given.
/obj/structure/late_medicine/bedside/chemo_pump/treat(mob/living/human/H)
	if (!bag || !bag.reagents || bag.reagents.total_volume <= 0)
		if (prob(5))
			visible_message("\The [src] beeps: the bag is empty.")
		return 0
	var/total = bag.reagents.total_volume
	var/given = min(rate, total)
	var/antirad = 0
	for (var/id in list("charcoal", "potassium_iodide", "pen_acid"))
		antirad += bag.reagents.get_reagent_amount(id) * given / total
	bag.reagents.trans_to_mob(H, given, CHEM_BLOOD)
	if (antirad > 0 && H.radiation > 0)
		H.radiation = max(0, H.radiation - antirad * CHEMO_RAD_PER_UNIT)
	return given

/obj/structure/late_medicine/bedside/chemo_pump/verb/set_rate()
	set category = null
	set name = "Set Pump Rate"
	set src in view(1)
	if (!isliving(usr) || usr.incapacitated() || !Adjacent(usr))
		return
	var/choice = WWinput(usr, "Units to give every two seconds:", name, "[rate]", list("0.5", "1", "2", "4"))
	if (!choice || usr.incapacitated() || !Adjacent(usr))
		return
	rate = text2num(choice)
	to_chat(usr, SPAN_NOTICE("You set \the [src] to [rate] unit[rate == 1 ? "" : "s"] every two seconds."))

/obj/structure/late_medicine/bedside/chemo_pump/verb/remove_bag()
	set category = null
	set name = "Remove Bag"
	set src in view(1)
	if (!isliving(usr) || usr.incapacitated() || !Adjacent(usr))
		return
	if (!bag)
		to_chat(usr, SPAN_WARNING("\The [src] holds no bag."))
		return
	bag.forceMove(get_turf(src))
	usr.put_in_hands(bag)
	to_chat(usr, SPAN_NOTICE("You take \the [bag] out of \the [src]."))
	bag = null

/obj/structure/late_medicine/bedside/chemo_pump/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It is set to [rate] unit[rate == 1 ? "" : "s"] every two seconds."))
	if (bag)
		to_chat(user, SPAN_NOTICE("It holds \the [bag] with [round(bag.reagents.total_volume, 0.1)] units left."))
	else
		to_chat(user, SPAN_NOTICE("No bag is loaded."))

#undef XRAY_POWER
#undef XRAY_TIME
#undef XRAY_DOSE
#undef VENTILATOR_POWER
#undef VENTILATOR_OXY_HEAL
#undef DIALYSIS_POWER
#undef DIALYSIS_TOX_HEAL
#undef DIALYSIS_PURGE
#undef CHEMO_PUMP_POWER
#undef CHEMO_RAD_PER_UNIT
