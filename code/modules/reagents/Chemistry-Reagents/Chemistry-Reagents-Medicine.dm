/* General medicine */

/datum/reagent/adrenaline
	name = "Adrenaline"
	id = "adrenaline"
	description = "Adrenaline is used to treat shock and stabilize patients before advanced medical care."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#00BFFF"
	overdose = REAGENTS_OVERDOSE * 3 //3 doses
	metabolism = REM * 0.5
	scannable = TRUE

/datum/reagent/adrenaline/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_STABLE)
	M.add_chemical_effect(CE_PAINKILLER, 5)
	M.add_chemical_effect(CE_PULSE, 1)
	M.shock_stage = max(0,M.shock_stage-removed)
	M.adjust_mood(removed*10, "adrenaline")
	M.SetParalysis(0)
	M.SetWeakened(0)

/datum/reagent/anti_toxin
	name = "Anti-toxin"
	id = "anti_toxin"
	description = "A broad-spectrum preparation used to counteract various toxins."
	taste_description = "a roll of gauze"
	reagent_state = LIQUID
	color = "#00A000"
	scannable = TRUE

/datum/reagent/anti_toxin/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.drowsyness = max(0, M.drowsyness - 6 * removed)
	M.hallucination = max(0, M.hallucination - 9 * removed)
	M.adjustToxLoss(-4 * removed)

/datum/reagent/charcoal
	name = "Charcoal"
	id = "charcoal"
	description = "A black powdery byproduct used to absorb toxins and impurities."
	taste_description = "charcoal"
	reagent_state = LIQUID
	color = "#36454f"
	scannable = TRUE

/datum/reagent/charcoal/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.adjustToxLoss(-5 * removed)
	M.radiation -= 3 * removed
	charcoal_absorb_poisons(M, removed)

// Infections modelled as reagents: charcoal binds poisons, it does not cure these.
var/global/list/charcoal_unabsorbed_toxins = list("cholera", "typhus", "plague", "worm_eggs", "malaria")

// Binds poison chemicals in the blood and stomach (food poisoning, amatoxin,
// solanine and the rest of /datum/reagent/toxin), 3 units per unit of charcoal.
// The budget is shared across every poison in both holders (#6312).
/// Has charcoal absorb poisons from the blood and stomach of M, up to a budget set by the amount removed.
/proc/charcoal_absorb_poisons(mob/living/human/M, removed)
	if (!istype(M) || removed <= 0)
		return
	var/budget = 3 * removed
	for (var/datum/reagents/R in list(M.bloodstr, M.ingested))
		var/list/poisons = list()
		for (var/datum/reagent/toxin/T in R.reagent_list)
			if (!(T.id in charcoal_unabsorbed_toxins))
				poisons[T.id] = T.volume
		for (var/id in poisons)
			if (budget <= 0)
				return
			var/bound = min(budget, poisons[id])
			R.remove_reagent(id, bound, safety = TRUE)
			budget -= bound

/datum/reagent/tricordrazine
	name = "Tricordrazine"
	id = "tricordrazine"
	description = "A highly potent stimulant, originally derived from cordrazine. It is effective for treating various injuries."
	taste_description = "grossness"
	reagent_state = LIQUID
	color = "#8040FF"
	scannable = TRUE

/datum/reagent/tricordrazine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.adjustOxyLoss(-6 * removed)
	M.heal_organ_damage(3 * removed, 3 * removed)
	M.adjustToxLoss(-3 * removed)

/datum/reagent/salbutamol
	name = "Salbutamol"
	id = "salbutamol"
	description = "A potent short-acting bronchodilator used to relieve airway obstruction and improve breathing."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#cddfeb"
	scannable = TRUE
	overdose = 11
	metabolism = 0.7

/datum/reagent/salbutamol/affect_blood(mob/living/human/M, alien, var/removed)
	M.adjustOxyLoss(-15 * removed)
/datum/reagent/salbutamol/overdose(var/mob/living/human/M, var/alien)
	..()
	M.hallucination = max(M.hallucination, 3)
	M.add_chemical_effect(CE_PULSE, 2)
	M.make_dizzy(5)
	M.make_jittery(5)
	M.drowsyness += 2
	M.take_organ_damage(0.2)

/* Painkillers */

/datum/reagent/paracetamol
	name = "Paracetamol"
	id = "paracetamol"
	description = "Paracetamol, also known as acetaminophen, is a mild painkiller commonly used to reduce fever and alleviate mild to moderate pain."
	taste_description = "sickness"
	reagent_state = LIQUID
	color = "#C8A5DC"
	overdose = 61
	scannable = TRUE
	metabolism = 0.05

/datum/reagent/paracetamol/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_PAINKILLER, 50)

/datum/reagent/paracetamol/overdose(var/mob/living/human/M, var/alien)
	..()
	M.hallucination = max(M.hallucination, 2)

/datum/reagent/aspirin
	name = "Aspirin"
	id = "aspirin"
	description = "Aspirin, also known as acetylsalicylic acid, is a medication used to reduce pain, fever, or inflammation."
	taste_description = "sickness"
	reagent_state = LIQUID
	color = "#988f9c"
	overdose = 61
	scannable = TRUE
	metabolism = 0.02

/datum/reagent/aspirin/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_PAINKILLER, 40)
	if (istype(M, /mob/living/human))
		var/mob/living/human/HH = M
		if (HH.disease == 1 && HH.disease_type == "flu")
			HH.disease_treatment = TRUE

/datum/reagent/aspirin/overdose(var/mob/living/human/M, var/alien)
	..()
	M.hallucination = max(M.hallucination, 2)

/datum/reagent/tramadol
	name = "Tramadol"
	id = "tramadol"
	description = "A simple, yet effective painkiller."
	taste_description = "sourness"
	reagent_state = LIQUID
	color = "#CB68FC"
	overdose = 30
	scannable = TRUE
	metabolism = 0.02

/datum/reagent/tramadol/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.drug_painkiller("opioid", 80)
	M.drug_dose("opioid", 0.03, 0.05)
	M.drug_mood("opioid", removed*6, "painkillers")
/datum/reagent/tramadol/overdose(var/mob/living/human/M, var/alien)
	..()
	M.hallucination = max(M.hallucination, 2)

/datum/reagent/oxycodone
	name = "Oxycodone"
	id = "oxycodone"
	description = "An effective and highly addictive pain reliever."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#800080"
	overdose = 20
	metabolism = 0.02

/datum/reagent/oxycodone/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_PAINKILLER, 200)

/datum/reagent/oxycodone/overdose(var/mob/living/human/M, var/alien)
	..()
	M.druggy = max(M.druggy, 10)
	M.hallucination = max(M.hallucination, 3)

/* Other medicine */

/datum/reagent/synaptizine
	name = "Synaptizine"
	id = "synaptizine"
	description = "A versatile treatment for various ailments including drowsyness, paralysis and hallucinations."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#99CCFF"
	metabolism = REM * 0.05
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/synaptizine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.drowsyness = max(M.drowsyness - 5, FALSE)
	M.AdjustParalysis(-1)
	M.AdjustStunned(-1)
	M.AdjustWeakened(-1)
	holder.remove_reagent("mindbreaker", 5)
	M.hallucination = max(0, M.hallucination - 10)
	M.adjustToxLoss(5 * removed) // It used to be incredibly deadly due to an oversight. Not anymore!
	M.add_chemical_effect(CE_PAINKILLER, 40)

/datum/reagent/alkysine
	name = "Alkysine"
	id = "alkysine"
	description = "Alkysine is a medication to aid neurological tissue recovery."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#FFFF66"
	metabolism = REM * 0.25
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/alkysine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.adjustBrainLoss(-30 * removed)
	M.add_chemical_effect(CE_PAINKILLER, 10)

/datum/reagent/imidazoline
	name = "Imidazoline"
	id = "imidazoline"
	description = "A remedy for healing eye damage."
	taste_description = "dull toxin"
	reagent_state = LIQUID
	color = "#C8A5DC"
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/imidazoline/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.eye_blurry = max(M.eye_blurry - 5, FALSE)
	M.eye_blind = max(M.eye_blind - 5, FALSE)
	if (ishuman(M))
		var/mob/living/human/H = M
		var/obj/item/organ/eyes/E = H.internal_organs_by_name["eyes"]
		if (E && istype(E))
			if (E.damage > 0)
				E.damage = max(E.damage - 5 * removed, FALSE)

/datum/reagent/peridaxon
	name = "Peridaxon"
	id = "peridaxon"
	description = "Promotes internal organ and nervous system recovery. Medicate cautiously."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#561EC3"
	overdose = 10
	scannable = TRUE

/datum/reagent/peridaxon/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (ishuman(M))
		var/mob/living/human/H = M

		for (var/obj/item/organ/I in H.internal_organs)
			if (I.damage > 0)
				I.damage = max(I.damage - removed, FALSE)

/datum/reagent/hyperzine
	name = "Hyperzine"
	id = "hyperzine"
	description = "A potent and long-lasting muscle stimulant"
	taste_description = "acid"
	reagent_state = LIQUID
	color = "#FF3300"
	metabolism = REM * 0.15
	overdose = REAGENTS_OVERDOSE * 0.5

/datum/reagent/hyperzine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (prob(5))
		M.emote(pick("twitch", "blink_r", "shiver"))
	M.add_chemical_effect(CE_SPEEDBOOST, TRUE)
	M.add_chemical_effect(CE_PULSE, 2)


/datum/reagent/potassium_iodide
	name = "Potassium Iodide"
	id = "potassium_iodide"
	description = "A salt of stable iodine, used to prevent the thyroid from absorbing radioactive iodine, helping lessen the effects of radiation on the body."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#408000"
	metabolism = REM * 0.25
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/potassium_iodide/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.radiation -= 15 * removed
	if (M.disease == 1 && M.disease_type == "zombie")
		M.disease_treatment = TRUE

/datum/reagent/penicillin
	name = "penicillin"
	id = "penicillin"
	description = "A broad-spectrum antibiotic agent."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#C1C1C1"
	metabolism = REM * 0.05
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/penicillin/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (istype(M, /mob/living/human))
		var/mob/living/human/HH = M
		// An antibiotic: it fights bacterial illness, not flu (eased by
		// fever remedies) or parasites (docs/era-medicine.md).
		if (HH.disease_type in list("typhus", "plague", "cholera"))
			HH.receive_disease_treatment(1)

// Slow, renewable early-era gameplay medicine. No real-world efficacy claim.
/datum/reagent/herbal_remedy
	name = "Herbal remedy"
	id = "herbal_remedy"
	description = "A slow traditional remedy for severe in-game illnesses. Keep taking it for a full course."
	color = "#658D40"
	metabolism = 0.05

/datum/reagent/herbal_remedy/affect_ingest(var/mob/living/human/M, var/alien, var/removed)
	M.receive_disease_treatment(0.3)

/datum/reagent/saline_glucose
	name = "Saline Glucose solution"
	id = "saline_glucose"
	description = "Saline is a mixture of sodium chloride in water."
	taste_description = "sweetness and salt"
	reagent_state = LIQUID
	color = "#b4b4b4"
	metabolism = REM * 0.75
	ingest_met = 0.05 // Drunk slowly: a 10-unit cup holds up a cholera patient for about three minutes.
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/saline_glucose/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_BLOODRESTORE, 4 * removed)
	if (istype(M))
		// A drip rehydrates a patient too weak or senseless to drink.
		M.water = min(M.max_water, M.water + removed * 10)
		M.receive_supportive_care()

// Drunk, it is oral rehydration: it quenches thirst and holds up a cholera
// patient as a drip does. Salt, sugar and water are early-epoch supplies.
// With the half dose ..() passes to the blood, a drunk unit gives 15 water.
/datum/reagent/saline_glucose/affect_ingest(var/mob/living/human/M, var/alien, var/removed)
	..()
	if (istype(M))
		M.water = min(M.max_water, M.water + removed * 10)
		M.receive_supportive_care()

/datum/reagent/prontosil
	name = "Prontosil"
	id = "prontosil"
	description = "A sulfanomide used as an external antimicrobial."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#C8A5DC"
	overdose = REAGENTS_OVERDOSE
	touch_met = 5

/datum/reagent/prontosil/affect_touch(var/mob/living/human/M, var/alien, var/removed)
	M.germ_level -= min(removed*25, M.germ_level)

/datum/reagent/prontosil/touch_obj(var/obj/O)
	O.germ_level -= min(volume*20, O.germ_level)

/datum/reagent/prontosil/touch_turf(var/turf/T)
	T.germ_level -= min(volume*20, T.germ_level)

/datum/reagent/hydrogen_peroxide
	name = "Hydrogen Peroxide"
	id = "hydrogen_peroxide"
	description = "Sterilizes wounds in preparation for surgery and thoroughly removes blood."
	taste_description = "water"
	reagent_state = LIQUID
	color = "#ADD8E6"
	touch_met = 5

/datum/reagent/hydrogen_peroxide/affect_touch(var/mob/living/human/M, var/alien, var/removed)
	M.germ_level -= min(removed*10, M.germ_level)
	for (var/obj/item/I in M.contents)
		I.was_bloodied = null
	M.was_bloodied = null

/datum/reagent/hydrogen_peroxide/touch_obj(var/obj/O)
	O.germ_level -= min(volume*10, O.germ_level)
	O.was_bloodied = null

/datum/reagent/hydrogen_peroxide/touch_turf(var/turf/T)
	T.germ_level -= min(volume*10, T.germ_level)
	for (var/obj/item/I in storey_contents(T, holder?.my_atom))
		I.was_bloodied = null
	for (var/obj/effect/decal/cleanable/blood/B in storey_contents(T, holder?.my_atom))
		qdel(B)

/* Antidepressants */

#define ANTIDEPRESSANT_MESSAGE_DELAY 5*60*10

/datum/reagent/methylphenidate
	name = "Methylphenidate"
	id = "methylphenidate"
	description = "Improves the ability to concentrate."
	taste_description = "sourness"
	reagent_state = LIQUID
	color = "#BF80BF"
	metabolism = 0.01
	data = FALSE

/datum/reagent/methylphenidate/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (volume <= 0.1 && data != -1)
		data = -1
		to_chat(M, "<span class='warning'>You lose focus...</span>")
	else
		if (world.time > data + ANTIDEPRESSANT_MESSAGE_DELAY)
			data = world.time
			to_chat(M, "<span class='notice'>Your mind feels focused and undivided.</span>")

/datum/reagent/ketamine
	name = "Ketamine"
	id = "ketamine"
	description = "Counter-acts depressive states."
	taste_description = "biterness"
	reagent_state = LIQUID
	color = "#BF80BF"
	metabolism = 0.01
	data = FALSE

/datum/reagent/ketamine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (volume <= 0.1 && data != -1)
		data = -1
		to_chat(M, "<span class='warning'>You lose focus...</span>")
	else
		if (world.time > data + ANTIDEPRESSANT_MESSAGE_DELAY)
			data = world.time
			to_chat(M, "<span class='notice'>Your mind feels happy and free.</span>")

/datum/reagent/citalopram
	name = "Citalopram"
	id = "citalopram"
	description = "Stabilizes the mind a little."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#FF80FF"
	metabolism = 0.01
	data = FALSE

/datum/reagent/citalopram/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (volume <= 0.1 && data != -1)
		data = -1
		to_chat(M, "<span class='warning'>Your mind feels a little less stable...</span>")
	else
		if (world.time > data + ANTIDEPRESSANT_MESSAGE_DELAY)
			data = world.time
			to_chat(M, "<span class='notice'>Your mind feels stable... a little stable.</span>")
	M.adjust_mood(removed*40, "antidepressants")

/datum/reagent/paroxetine
	name = "Paroxetine"
	id = "paroxetine"
	description = "Stabilizes the mind greatly, but has a chance of adverse effects."
	reagent_state = LIQUID
	color = "#FF80BF"
	metabolism = 0.01
	data = FALSE

/datum/reagent/paroxetine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (volume <= 0.1 && data != -1)
		data = -1
		to_chat(M, "<span class='warning'>Your mind feels much less stable...</span>")
	else
		if (world.time > data + ANTIDEPRESSANT_MESSAGE_DELAY)
			data = world.time
			if (prob(90))
				to_chat(M, "<span class='notice'>Your mind feels much more stable.</span>")
			else
				to_chat(M, "<span class='warning'>Your mind breaks apart...</span>")
				M.hallucination += 200
	M.adjust_mood(removed*50, "antidepressants")

/datum/reagent/opium
	name = "Opium"
	id = "opium"
	description = "A potent sedative and painkiller."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#000067"
	metabolism = REM * 0.10
	overdose = 14

/datum/reagent/opium/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.drug_painkiller("opioid", 100)
	M.drug_dose("opioid", 0.1, 0.25)
	M.drug_mood("opioid", removed*30, "opium")
	M.add_chemical_effect(CE_PULSE, -1)
	if (prob(10))
		M.drowsyness = max(M.drowsyness, 3)
// Too much slows breathing until it stops.
/datum/reagent/opium/overdose(var/mob/living/human/M, var/alien)
	..()
	M.sleeping = max(M.sleeping, 100)
	M.druggy = max(M.druggy, 200)
	M.adjustOxyLoss(2)
	if (M.losebreath < 5 && prob(40))
		M.losebreath++

/datum/reagent/cocaine
	name = "Cocaine"
	id = "cocaine"
	description = "A powerful stimulant. Very addictive."
	taste_description = "metallic bitterness"
	reagent_state = SOLID
	color = "#faeff1"
	metabolism = REM * 0.13
	overdose = 60

/datum/reagent/cocaine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.drug_painkiller("stimulant", 40)
	M.drug_dose("stimulant", 0.12, 0.25)
	M.add_chemical_effect(CE_SPEEDBOOST, 2)
	M.add_chemical_effect(CE_PULSE, 4)
	M.drug_stamina("stimulant", removed * 8)
	M.drug_mood("stimulant", removed*30, "cocaine")
	if (prob(3))
		M.make_jittery(5)

// Too much drives the heart until it fails; paranoia at high doses.
/datum/reagent/cocaine/overdose(var/mob/living/human/M, var/alien)
	..()
	M.make_dizzy(6)
	M.drug_heart_strain(1)
	if (prob(10))
		M.hallucination = max(M.hallucination, 3)

/datum/reagent/crack
	name = "Crack cocaine"
	id = "crack"
	description = "A very powerful stimulant made from cocaine. Very addictive."
	taste_description = "metallic bitterness"
	reagent_state = SOLID
	color = "#faeff1"
	metabolism = REM * 0.5
	overdose = 20

/datum/reagent/crack/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (prob(5))
		M.emote(pick("twitch", "blink_r", "shiver", "scream"))
		M.hallucination = max(M.hallucination, 1)
	M.drug_painkiller("stimulant", 50)
	M.drug_dose("stimulant", 3, 1)
	M.add_chemical_effect(CE_SPEEDBOOST, 3)
	M.add_chemical_effect(CE_PULSE, 2)
	M.drug_stamina("stimulant", removed * 12)
	M.make_jittery(5)
	M.make_dizzy(10)
	M.apply_effect(3, STUTTER, FALSE)
	M.drug_mood("stimulant", removed*30, "cocaine")

/datum/reagent/crack/overdose(var/mob/living/human/M, var/alien, var/removed)
	..()
	M.make_dizzy(6)
	M.adjustBrainLoss(6 * removed)
	M.add_chemical_effect(CE_PULSE, 6)
	M.drug_heart_strain(1.5)
	M.hallucination = max(M.hallucination, 3)
	M.apply_effect(3, STUTTER, FALSE)
	M.adjust_mood(-(30), "a cocaine overdose")

/datum/reagent/pervitin
	name = "Methamphetamine"
	id = "methamphetamine"
	description = "Methamphetamine is a highly effective stimulant. Addictive!"
	taste_description = "sweetness"
	reagent_state = LIQUID
	color = "#FF3300"
	metabolism = REM * 0.15
	overdose = REAGENTS_OVERDOSE * 0.5

/datum/reagent/pervitin/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if (prob(5))
		M.emote(pick("twitch", "blink_r", "shiver"))
	M.add_chemical_effect(CE_SPEEDBOOST, TRUE)
	M.add_chemical_effect(CE_PULSE, 2)
	M.drug_dose("stimulant", 0.15, 0.25)
	M.drug_stamina("stimulant", removed * 10)
	M.drug_mood("stimulant", removed*20, "methamphetamine")
	// It wears away at the brain with every dose.
	M.adjustBrainLoss(0.05 * removed)

/datum/reagent/morphine
	name = "Morphine"
	id = "morphine"
	description = "A powerful sedative and painkiller"
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#000067"
	metabolism = REM * 0.10
	overdose = 9

/datum/reagent/morphine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.drug_painkiller("opioid", 200)
	M.drug_dose("opioid", 0.15, 0.3)
	M.drug_mood("opioid", removed*30, "painkillers")
	if (prob(15))
		M.drowsyness = max(M.drowsyness, 5)
/datum/reagent/morphine/overdose(var/mob/living/human/M, var/alien)
	..()
	M.sleeping = max(M.sleeping, 100)
	M.druggy = max(M.druggy, 250)
	M.adjustOxyLoss(2)
	if(M.losebreath < 5)
		M.losebreath++


/datum/reagent/pen_acid
	name = "Pentetic Acid"
	id = "pen_acid"
	description = "Reduces massive amounts of radiation and toxin damage while purging other chemicals from the body. Has a chance of dealing brute damage."
	reagent_state = LIQUID
	color = "#C8A5DC"
	metabolism = 0.4

/datum/reagent/pen_acid/on_mob_life(mob/living/M)
	if(M.radiation > 0)
		M.radiation -= 12
	M.adjustToxLoss(-2*REM)
	if(M.radiation < 0)
		M.radiation = 0
	for(var/datum/reagent/R in M.reagents.reagent_list)
		if(R != src)
			M.reagents.remove_reagent(R.id,2)
	..()
	return

/datum/reagent/sal_acid
	name = "Salicyclic Acid"
	id = "sal_acid"
	description = "Stimulates the healing of severe bruises. Extremely rapidly heals severe bruising and slowly heals minor ones. Overdose will worsen existing bruising."
	reagent_state = LIQUID
	color = "#C8A5DC"
	metabolism = 0.5
	overdose = 25

/datum/reagent/sal_acid/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	if(M.getBruteLoss() > 50)
		M.adjustBruteLoss(-4*REM) //Twice as effective as styptic powder for severe bruising
	else
		M.adjustBruteLoss(-0.5*REM) //But only a quarter as effective for more minor ones
	..()
	return

/datum/reagent/sal_acid/overdose(mob/living/M)
	if(M.getBruteLoss()) //It only makes existing bruises worse
		M.adjustBruteLoss(4.5*REM) // it's going to be healing either 4 or 0.5
	..()
	return

/datum/reagent/diclofenac
	name = "Diclofenac"
	id = "diclofenac"
	description = "Diclofenac is a medicine that reduces swelling, pain and helps with recovery. Overdosing will cause heavy brute damage."
	reagent_state = LIQUID
	color = "#EEDC82"
	metabolism = 1
	overdose = 65	

/datum/reagent/diclofenac/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_PAINKILLER, 40)
	M.AdjustWeakened(-3)
	if(M.getBruteLoss() > 10)
		M.adjustBruteLoss(-2*REM)
	else
		M.adjustBruteLoss(-0.3*REM) //heal brute damage
	..()
	if(M.adjustBurnLoss() > 10)
		M.adjustBurnLoss(-2*REM)
	else
		M.adjustBurnLoss(-0.5*REM)
	..()
	return
/datum/reagent/diclofenac/overdose(mob/living/M)
	if(M.getBruteLoss()) //It only makes existing bruises worse
		M.adjustBruteLoss(5.5*REM) // it's going to be damaging either 5 or 0.5
	M.AdjustWeakened(5)
	..()
	return

/datum/reagent/procrit
	name = "Procrit"
	id = "procrit"
	description = "Procrit is a man-made medicine that helps your body produce red blood cells. Overdosing can induce mild paralysis and hallucinations."
	reagent_state = LIQUID
	color = "#3D2022"
	metabolism = REM * 0.55
	overdose = 25

/datum/reagent/procrit/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_BLOODRESTORE, 2 * removed)
	M.SetParalysis(0)
	M.SetWeakened(0)

/datum/reagent/procrit/overdose(mob/living/M)
	M.hallucination = max(M.hallucination, 2)
	M.AdjustWeakened(4)
	M.make_dizzy(6)
	to_chat(M, "<span class='notice'>You feel weak.</span>")
	..()
	return

/datum/reagent/dragonpowder
	name = "dragon_powder"
	id = "dragon_powder"
	description = "A very powerful stimulant. Very addictive."
	taste_description = "metallic bitterness"
	reagent_state = SOLID
	color = "#faeff1"
	metabolism = REM * 1.0
	overdose = 15

/datum/reagent/dragonpowder/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_PAINKILLER, 600)
	M.drug_dose("stimulant", 0.5, 0.5)
	M.add_chemical_effect(CE_SPEEDBOOST, 12)
	M.add_chemical_effect(CE_PULSE, 9)
	M.adjust_mood(removed*100, "a strange powder")

/datum/reagent/sterilizine
	name = "Sterilizine"
	id = "sterilizine"
	description = "Sterilizes wounds in preparation for surgery and thoroughly removes blood."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#c8a5dc"
	touch_met = 5

/datum/reagent/sterilizine/affect_touch(var/mob/living/human/M, var/alien, var/removed)
	if(M.germ_level < INFECTION_LEVEL_TWO) // rest and antibiotics is required to cure serious infections
		M.germ_level -= min(removed*20, M.germ_level)
	for(var/obj/item/I in M.contents)
		I.was_bloodied = null
	M.was_bloodied = null

/datum/reagent/sterilizine/touch_obj(var/obj/O)
	O.germ_level -= min(volume*20, O.germ_level)
	O.was_bloodied = null

/datum/reagent/sterilizine/touch_turf(var/turf/T)
	T.germ_level -= min(volume*20, T.germ_level)
	for(var/obj/item/I in storey_contents(T, holder?.my_atom))
		I.was_bloodied = null
	for(var/obj/effect/decal/cleanable/blood/B in storey_contents(T, holder?.my_atom))
		qdel(B)
