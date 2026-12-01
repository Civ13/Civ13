// Era medicine phase 6 (docs/era-medicine.md): faster diagnostics.
// - Medical analyzer (Emergency Medicine): a handheld scanner that, used on
//   a person on help intent, reads at the bedside what the lab reads: blood
//   type and volume, pulse, temperature, the poisons in the blood and the
//   stomach with their doses, and the illness by name. It reuses the unused
//   "analyzer" sprite in icons/obj/chemical.dmi.

/obj/item/weapon/medical_analyzer
	name = "medical analyzer"
	desc = "A handheld scanner. Use it on a patient on help intent to read their blood, pulse, temperature, poisons and illness."
	icon = 'icons/obj/chemical.dmi'
	icon_state = "analyzer"
	w_class = ITEM_SIZE_SMALL
	value = 40

// Poisons in a reagent holder, as "name: units" lines.
/// Returns report lines for poisons found in holder, naming where they were found.
/proc/analyzer_poison_lines(datum/reagents/holder, where)
	. = list()
	if (!holder)
		return
	for (var/datum/reagent/R in holder.reagent_list)
		if (R.volume > 0 && medicine_is_poison(R))
			. += "[R.name]: [round(R.volume, 0.1)] units in the [where]"

/// Returns the medical analyzer report for H.
/proc/medical_analyzer_report(mob/living/human/H)
	var/list/lines = list("<b>Medical analyzer</b>: [H]")
	if (H.stat == DEAD)
		lines += "No vital signs."
	else
		lines += "Pulse: [H.get_pulse(TRUE)] bpm."
		lines += body_temperature_reading(H)
	if (H.vessel && H.species && H.species.blood_volume)
		lines += "Blood type [H.b_type], [round(H.vessel.get_reagent_amount("blood") / H.species.blood_volume * 100)]% of normal volume."
	var/list/poisons = analyzer_poison_lines(H.reagents, "blood") + analyzer_poison_lines(H.ingested, "stomach")
	lines += poisons.len ? "Poisons found:<br>[jointext(poisons, "<br>")]" : "No poison found."
	if (H.disease && H.disease_type)
		var/list/A = treatment_matrix_ailment(H.disease_type)
		lines += "Illness confirmed: [A ? A["name"] : H.disease_type]."
	else
		lines += "No illness found."
	return jointext(lines, "<br>")

/obj/item/weapon/medical_analyzer/attack(mob/living/M, mob/living/user)
	if (user.a_intent != I_HELP || !ishuman(M))
		return ..()
	if (M != user)
		user.visible_message(SPAN_NOTICE("[user] scans [M] with \the [src]."), SPAN_NOTICE("You scan [M] with \the [src]."))
	to_chat(user, SPAN_NOTICE(medical_analyzer_report(M)))
	return TRUE
