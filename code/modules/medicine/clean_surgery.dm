// Era medicine phase 4 (docs/era-medicine.md): clean operating rooms and
// bedside exams.
// - Clean operating room (Germ Theory): a surgeon who knows it, operating
//   indoors on a patient lying on an operating table, bed or table with no
//   blood on or next to it, passes on only a quarter of the germs on their
//   hands or gloves (spread_germs_to_organ(), surgery.dm).
// - Bedside thermometer: a filled thermometer used on a person on help
//   intent reads their body temperature, so fever and chill show plainly.
// - Pulse check: the doctor's handbook feels a living patient's pulse and
//   says what a slow, racing or thready pulse points to.

#define CLEAN_SURGERY_GERMS 0.25

/// Returns the infection risk scale for surgery by user on patient, from how clean the place is.
/proc/surgery_germ_scale(mob/user, mob/living/human/patient)
	if (!istype(patient) || !isturf(patient.loc))
		return 1
	var/turf/T = patient.loc
	var/area/A = get_area(T)
	if (!A || A.location != AREA_INSIDE)
		return 1
	if (!storey_locate(/obj/structure/optable, T, patient) && !storey_locate(/obj/structure/bed, T, patient) && !storey_locate(/obj/structure/table, T, patient))
		return 1
	for (var/turf/near in range(1, T))
		for (var/obj/effect/decal/cleanable/blood/B in near) // any storey: the storey is checked below
			if (!length(loft_pieces) || decal_storey(B) == storey_of(patient))
				return 1
	if (!medicine_can_supply(user, "germ_theory"))
		return 1
	return CLEAN_SURGERY_GERMS

/// Returns a text reading of H's body temperature.
/proc/body_temperature_reading(mob/living/human/H)
	var/celsius = round(H.bodytemperature - T0C, 0.1)
	var/feel
	if (celsius >= 38.5)
		feel = "a high fever"
	else if (celsius >= 37.5)
		feel = "a fever"
	else if (celsius <= 35)
		feel = "dangerously cold"
	else if (celsius < 36)
		feel = "chilled"
	else
		feel = "normal"
	return "[H]'s temperature is [celsius] degrees: [feel]."

/// Returns the handbook line describing H's pulse.
/proc/handbook_pulse_line(mob/living/human/H)
	var/pulse = H.pulse()
	var/reading = pulse == PULSE_THREADY ? null : H.get_pulse(FALSE)
	switch (pulse)
		if (PULSE_NONE)
			return "No pulse: give CPR at once."
		if (PULSE_SLOW)
			return "Pulse [reading], slow: deep sleep, cold or a sedative."
		if (PULSE_FAST)
			return "Pulse [reading], fast: pain, fever, fright or a stimulant."
		if (PULSE_2FAST)
			return "Pulse [reading], racing: heavy blood loss, poison or a strong stimulant."
		if (PULSE_THREADY)
			return "Pulse thready, weak and very fast: near death from blood loss or shock."
	return "Pulse [reading], steady."

/obj/item/weapon/thermometer/attack(mob/living/M, mob/living/user)
	if (user.a_intent != I_HELP || !ishuman(M))
		return ..()
	if (!filled)
		to_chat(user, SPAN_NOTICE("The tube of \the [src] is empty."))
		return TRUE
	if (M != user)
		user.visible_message(SPAN_NOTICE("[user] takes [M]'s temperature with \the [src]."), SPAN_NOTICE("You take [M]'s temperature."))
	to_chat(user, SPAN_NOTICE(body_temperature_reading(M)))
	return TRUE

#undef CLEAN_SURGERY_GERMS
