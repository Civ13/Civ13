// 2017-07-08: Created with essentials -- Irra

/obj/item/weapon/doctor_handbook
	name = "doctor's handbook"
	desc = "A book the size of your hand, containing a compact encyclopedia of the dark wonders of war - diseases, conditions, and documentation of all degrees of injury."
	icon = 'icons/obj/library.dmi'
	icon_state = "bookmed"
	item_state = "bible" // I couldn't find any better placeholder for now
	slot_flags = SLOT_BELT | SLOT_POCKET
	force = TRUE
	throwforce = TRUE
	w_class = ITEM_SIZE_SMALL
	throw_speed = 5
	throw_range = 10
	attack_verb = list("slapped", "whacked")
	flammable = TRUE
	var/list/severity_adj = list("minor", "moderate", "serious", "severe", "critical") // do not touch this
	var/sev_factor
	flags = FALSE

/obj/item/weapon/doctor_handbook/attack(mob/living/victim as mob, mob/living/user as mob)
	if (user.a_intent == I_HARM)
		return ..()

	var/datum/gender/G = gender_datums[victim.gender]
	user.visible_message("<span class='notice'>[user] glances through [src], inspecting [victim]'s [victim.stat == DEAD ? "corpse" : "body"].</span>")

	if (ishuman(victim))
		var/mob/living/human/H = victim

		var/severity_blood_loss = FALSE
		var/severity_poisoning = FALSE
		var/severity_malnourishment = FALSE
		var/list/first_aid = list() // treatment matrix ids, first-aid lines at the end

		// GENERAL BLOOD LOSS
		if (H.vessel) // look for any reference to "vessel"
			var/blood_percent = round((H.vessel.get_reagent_amount("blood") / H.species.blood_volume)*100)
			switch (blood_percent)
				if (91 to 100)	severity_blood_loss = FALSE
				if (81 to 90) 	severity_blood_loss = TRUE
				if (71 to 80)		severity_blood_loss = 2
				if (61 to 70) 	severity_blood_loss = 3
				if (51 to 60) 	severity_blood_loss = 4
				else						severity_blood_loss = 5

		// GENERAL TOXIN DAMAGE
		severity_poisoning = pick_severity(H.getToxLoss())

		// MALNOURISHMENT and the calorie store (diet/calories.dm)
		if (H.calories <= 0)
			severity_malnourishment = 5
		else if (H.malnourishment >= 80)
			severity_malnourishment = 4
		else if (H.malnourishment >= MALNOURISH_SEVERE)
			severity_malnourishment = 3
		else if (H.malnourishment >= 40)
			severity_malnourishment = 2
		else if (H.malnourishment >= MALNOURISH_MILD)
			severity_malnourishment = TRUE
		else
			severity_malnourishment = FALSE

		// Begin displaying
		user.show_message("<b>----------</b>")
		user.show_message("Consulting [src], you've concluded that [victim] [victim.stat == DEAD ? SPAN_RED("<b>is dead.</b>") : SPAN_GREEN("<b>is alive.</b>")] [G.He] has:")

		user.show_message("<span class='notice'>* [H.b_type] blood type.</span>")
		if (H.stat != DEAD)
			user.show_message("<span class='notice'>* [handbook_pulse_line(H)]</span>") // bedside exam (clean_surgery.dm)
		var/triage = handbook_triage_line(user, H) // emergency_care.dm
		if (triage)
			user.show_message("<span class='notice'>* [triage]</span>")
		var/sanitation = handbook_sanitation_line(user, H) // sickroom_care.dm
		if (sanitation)
			user.show_message("<span class='notice'>* [sanitation]</span>")
		var/is_bad = FALSE	// I hate myself
		if (severity_blood_loss)
			is_bad = TRUE
			if (severity_blood_loss >= 2)
				first_aid |= "blood_loss"
			user.show_message("<span class='warning'><b>* [capitalize(severity_adj[severity_blood_loss])] blood loss.</b></span>")
		if (severity_poisoning)
			is_bad = TRUE
			user.show_message("<span class='warning'><b>* [capitalize(severity_adj[severity_poisoning])] general poisoning.</b></span>")
		if (severity_malnourishment)
			is_bad = TRUE
			first_aid |= "hunger_thirst"
			user.show_message("<span class='warning'><b>* [capitalize(severity_adj[severity_malnourishment])] malnourishment.</b></span>")
		var/list/scurvy_lines = handbook_scurvy_lines(user, H) // pine_tea.dm
		if (scurvy_lines.len)
			is_bad = TRUE
			for (var/line in scurvy_lines)
				user.show_message(line)
		if (!is_bad)
			user.show_message("<span class='notice'>* No general health issues.</span>")

		// DISEASES AND POISONS
		var/illness = diagnose_disease(H)
		if (illness)
			user.show_message("<span class='warning'><b>* [illness]</b></span>")
			for (var/line in treatment_care_lines(user, H.disease_type))
				user.show_message("<span class='notice'>* [line]</span>")
			note_field_diagnosis(user, H)
		else
			user.show_message("<span class='notice'>* No signs of disease.</span>")
		// Signs only: naming the poison and the dose takes a lab test
		// (a centrifuge blood test, blood_lab_report()).
		var/list/poisons = diagnose_poisons(H)
		for (var/line in poisons)
			user.show_message("<span class='warning'><b>* [line]</b></span>")
		for (var/line in poison_sign_lines(user, H)) // poison_treatment.dm
			user.show_message("<span class='warning'>* [line]</span>")
		if (poisons.len)
			for (var/line in treatment_care_lines(user, "poisoning"))
				user.show_message("<span class='notice'>* [line]</span>")
		else
			user.show_message("<span class='notice'>* No signs of poisoning.</span>")
		for (var/line in diagnose_immunity(H))
			user.show_message("<span class='notice'>* [line]</span>")

		var/ecount = 0 // external organs count
		var/icount = 0 // internal organs count

		var/list/unsplinted_limbs = list()
		user.show_message("[victim] has:")

		// check external organs first
		for (var/obj/item/organ/external/e in H.organs)

			var/wounds = FALSE
			var/infected = FALSE
			var/broken = FALSE
			var/internal = FALSE
			var/open = FALSE
			var/bleeding = FALSE
			var/foreign = FALSE // shrapnel, implants, and etcera

			if (!e)
				continue
			if (e.status & ORGAN_DESTROYED && !e.is_stump())
				user.show_message("<span class='warning'><b>* [capitalize(e.name)] is gored at [e.amputation_point] and needs to be amputated properly.</b></span>")
				first_aid |= "limb_loss"
				ecount++
				continue
			if (e.status & ORGAN_BROKEN)
				broken = TRUE
				if ((e.limb_name in list("l_arm", "r_arm", "l_leg", "r_leg")) && !(e.status & ORGAN_SPLINTED))
					unsplinted_limbs.Add(e.name)
			if (e.has_infected_wound())
				infected = TRUE
			if (e.implants.len)
				foreign = TRUE
			for (var/datum/wound/W in e.wounds)
				if (W.damage > 2)					wounds++
				if (W.internal)						internal = TRUE
				if (W.bleeding())					bleeding = TRUE
				if (W.can_be_infected()) 	open = TRUE // returns TRUE when it can be infected, then cosnidered as an open wound

			if (bleeding || internal)
				first_aid |= "bleeding"
			if (infected && e.germ_level > 175)
				first_aid |= "wound_infection"
			if (broken)
				first_aid |= "fracture"
			if (e.is_compound_fracture())
				first_aid |= "open_fracture"
			if (e.burn_dam > 2)
				first_aid |= "burns"
			if (wounds || infected || broken || internal || open || bleeding || internal || foreign)
				var/string = "<span class='warning'>* "
				var/inner = ""
				if (wounds || infected || broken || internal || open || bleeding)
					inner += "[wounds > 1 ? "multiple" : (open ? "an" : "a") ]"
					inner += "[open ? " open" : ""]"
					inner += "[bleeding ? " bleeding" : ""]"
					inner += "[infected && e.germ_level > 175 ? " infected" : ""]"
					inner += " wound[wounds > 1 ? "s" : ""]"
					inner += " [foreign || internal || broken || e.burn_dam > 2 || e.brute_dam > 2 ? "and " : "at"]"
				if (e.brute_dam > 2)
					var/sev = pick_severity(e.brute_dam)
					inner += "[sev ? severity_adj[sev] : "dismissable"] bruises"
					inner += " [foreign || internal || broken || e.burn_dam > 2 ? "and " : "at"]"
				if (e.burn_dam > 2)
					var/sev = pick_severity(e.burn_dam)
					inner += "[sev ? severity_adj[sev] : "dismissable"] burns"
					inner += " [foreign || internal || broken ? "and " : "at"]"
				if (broken)
					inner += e.is_compound_fracture() ? "an open fracture" : "broken bones"
					inner += " [foreign || internal ? "and " : "in"]"
				if (internal)
					inner += "signs of internal bleeding"
					inner += " [foreign ? "and " : "in"]"
				if (foreign)
					inner += "likely shrapnel"
					inner += " in"
				string += "[capitalize(inner)] [G.his] [e.name].</span>"
				user.show_message("<b>[string]</b>")
				ecount++
		if (!ecount)
			user.show_message("<span class='notice'>* No local injuries.</span>")

		// check internal organs afterwards
		for (var/obj/item/organ/e in H.internal_organs)

			if (!e)
				continue
			else if (e.status & ORGAN_DESTROYED)
				user.show_message("<span class='warning'><b>* [capitalize(e.name)] has been destroyed.</b></span>")
				first_aid |= "organ_damage"
				icount++
			else if (e.status & ORGAN_BROKEN || e.damage >= e.min_bruised_damage)
				var/string = "<span class='warning'>* "
				var/inner = ""
				inner += " and "
				inner += "injuries on"
				string += "[capitalize(inner)] [G.his] [e.name].</span>"
				user.show_message("<b>[string]</b>")
				first_aid |= "organ_damage"
				icount++

		if (!icount)
			user.show_message("<span class='notice'>* No obvious internal organ injury detected. Minor damage may not be apparent.</span>")

		if (unsplinted_limbs.len >= 1)
			var/string = "[G.His] "
			var/Count = TRUE
			for (var/limb_name in unsplinted_limbs)
				string += limb_name
				if (Count < unsplinted_limbs.len)
				 string += ", "
				 if (Count + 1 == unsplinted_limbs.len)
				 	string += "and "
				Count++
			string += " need[ecount == TRUE ? "s" : ""] splinting for safe transport."
			user.show_message("<b>[string]</b>")

		if (ishuman(victim))
			var/mob/living/human/C = victim
			var/hunger_coeff = clamp(C.calories / CALORIE_HEALTHY, 0, 1)
			var/calorie_sev = C.calorie_severity()
			var/thirst_coeff = C.water/C.max_water
			var/oxyloss = victim.getOxyLoss()
			var/toxloss = victim.getToxLoss()

			if (C.halloss >= 40 || C.shock_stage >= 40)
				first_aid |= "pain"
			if (oxyloss > 10)
				first_aid |= "breathing"
			if (C.calories < CALORIE_LEAN || thirst_coeff < 0.4)
				first_aid |= "hunger_thirst"
			if (oxyloss)
				user.show_message("<span class='[oxyloss <= 20 ? "warning" : "danger"]'><b>[G.He] is [oxyloss <= 20 ? "short of breath" : "struggling to breathe"].</b></span>")

			if (toxloss)
				user.show_message("<span class='[toxloss <= 20 ? "warning" : "danger"]'><b>[G.He] shows [toxloss <= 20 ? "mild" : "serious"] signs of poisoning.</b></span>")

			var/reserve_word = C.calorie_word()
			var/reserve_text = reserve_word == "starving" ? "starving" : "food reserves are [reserve_word]"
			user.show_message("<span class='[calorie_sev == 1 ? "good" : calorie_sev == 2 ? "notice" : "danger"]'>[G.He] is [round((1 - hunger_coeff) * 100)]% hungry ([reserve_text]).</span>")
			user.show_message("<span class='[thirst_coeff > 0.66 ? "good" : thirst_coeff > 0.40 ? "notice" : "danger"]'>[G.He] is [round((1 - thirst_coeff)*100)]% thirsty.</span>")
			// Era medicine phase 2: what to do now for each injury found.
			for (var/line in treatment_first_aid_lines(user, first_aid))
				user.show_message("<span class='notice'>* [line]</span>")
			user.show_message("<b>----------</b>")
			write_medical_record(user, H) // a blank sheet in the other hand (medical_records.dm)


// Internal code for doctor_handbook
/// Returns the severity index for damage out of max_damage.
/obj/item/weapon/doctor_handbook/proc/pick_severity(var/damage, var/max_damage = 200)
	if (damage > max_damage)
		damage = max_damage
	return pick_severity_by_percent(round((damage / max_damage)*100))

/// Returns the severity index for a damage percent.
/obj/item/weapon/doctor_handbook/proc/pick_severity_by_percent(var/percent)
	return round(percent - (percent % get_factor()))/(get_factor())

/// Returns the percent step between severity levels.
/obj/item/weapon/doctor_handbook/proc/get_factor()
	if (!sev_factor)
		sev_factor = 100/severity_adj.len
	return sev_factor

// Names the illness the patient carries and how far along it is, or null.
/// Returns a description of H's disease, or null when healthy.
/obj/item/weapon/doctor_handbook/proc/diagnose_disease(mob/living/human/H)
	if (!H.disease || !H.disease_type || H.disease_type == "none")
		return null
	var/list/names = list("flu" = "Influenza", "zombie" = "Zombie infection", "plague" = "Plague", "typhus" = "Typhus", "malaria" = "Malaria", "cholera" = "Cholera", "worms" = "Intestinal worms")
	var/illness = names[H.disease_type] || capitalize(H.disease_type)
	var/fighting = H.builds_disease_immunity(H.disease_type) ? " The body has built [round(H.disease_resistance_to(H.disease_type))]% of the resistance it needs to clear it." : ""
	if (H.is_severe_disease())
		var/stage = "early stage"
		if (H.disease_progression >= 900)
			stage = "critical stage"
		else if (H.disease_progression >= 180)
			stage = "worsening stage"
		illness += " ([stage]). The body clears it slowly on its own; a full medicine course is much faster"
		if (H.disease_course > 0)
			illness += ", currently [round(min(100, H.disease_course / 1.8))]% done"
		return illness + "." + fighting
	if (H.disease_type == "flu")
		var/stage = "early stage"
		if (H.disease_progression >= 180)
			stage = "recovering"
		else if (H.disease_progression >= 60)
			stage = "high fever"
		return "[illness] ([stage]).[fighting]"
	if (H.disease_type == "worms")
		var/stage = H.disease_progression >= 300 ? "cramps and hunger" : "early, no symptoms yet"
		illness += " ([stage])"
		if (H.disease_course > 0)
			illness += ", purge [round(min(100, H.disease_course / 0.6))]% done"
		return illness + "."
	return "[illness]."

// Signs of poison in the blood and stomach. A handbook cannot tell which
// poison or how much: that takes a lab test (blood_lab_report()).
/// Returns a list of descriptions of poisons found in H.
/obj/item/weapon/doctor_handbook/proc/diagnose_poisons(mob/living/human/H)
	. = list()
	var/in_blood = FALSE
	var/in_stomach = FALSE
	var/list/holders = list(H.reagents, H.ingested)
	for (var/i in 1 to holders.len)
		var/datum/reagents/R = holders[i]
		if (!R)
			continue
		for (var/datum/reagent/A in R.reagent_list)
			if (A.volume <= 0 || !is_handbook_poison(A))
				continue
			if (i == 1)
				in_blood = TRUE
			else
				in_stomach = TRUE
	if (in_stomach)
		. += "Signs of something harmful still in the stomach: sweating, cramps and nausea."
	if (in_blood)
		. += "Signs of poison in the blood: a racing pulse, weakness and pallor."

// Resistance left over from past illnesses and tolerance built up to poisons.
/// Returns a list of descriptions of H's built up disease immunity.
/obj/item/weapon/doctor_handbook/proc/diagnose_immunity(mob/living/human/H)
	. = list()
	var/list/names = list("flu" = "influenza", "plague" = "plague", "typhus" = "typhus", "malaria" = "malaria", "cholera" = "cholera")
	for (var/kind in H.disease_resistance)
		if (H.disease && kind == H.disease_type)
			continue
		var/percent = round(H.disease_resistance_to(kind))
		if (percent < 1)
			continue
		var/illness = names[kind] || kind
		if (H.resists_disease(kind))
			. += "Recently fought off [illness] and is still immune to it ([percent]% resistance)."
		else
			. += "Some lingering resistance to [illness] ([percent]%), too little to stop a new infection."
	for (var/id in H.poison_exposure)
		var/less = round((1 - H.poison_tolerance(id, 0)) * 100)
		if (less < 1)
			continue
		var/datum/reagent/R = chemical_reagents_list[id]
		. += "Has built a tolerance to [R ? R.name : id] and takes [less]% less harm from it."

/// Returns TRUE when reagent A counts as a poison for the handbook.
/obj/item/weapon/doctor_handbook/proc/is_handbook_poison(datum/reagent/A)
	return medicine_is_poison(A)
