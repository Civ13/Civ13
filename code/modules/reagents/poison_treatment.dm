// Poison treatment and detection (poisons plan, PR 4).
//
// - The doctor's handbook lists the signs each poison gives. A reader whose
//   society knows Pharmacology also reads which poison the signs point to.
// - Antivenom (Pharmacology) binds snake venom. It is raised from venom and
//   blood in a laboratory.
// - Vitamin K (Modern Medicine) undoes rat poison and lets the blood clot.
// - A sedative (chloral hydrate, sleep toxin or morphine) stops strychnine
//   convulsions and halves the harm while it lasts.
// - Milk thistle tea binds death cap poison (amatoxin).
// - A forensic swab takes poison residue from a coated weapon, a cup or a
//   dish, and the microscope names it.

#define ANTIVENOM_PER_UNIT 4
#define VITAMIN_K_PER_UNIT 3
#define MILK_THISTLE_AMATOXIN_PER_UNIT 2
#define POISON_SIGN_UNITS 1

/////////////////////////////// Handbook signs ///////////////////////////////

/// The signs poison id gives a patient, as one line, or null when it has none of its own.
/proc/poison_sign_text(id)
	switch (id)
		if ("hemlock")
			return "Weakness creeping up from the legs; heavy, clumsy feet."
		if ("aconite")
			return "Tingling and numbness of the mouth and face; a stumbling heartbeat."
		if ("nightshade")
			return "Wide pupils, flushed dry skin and raving."
		if ("foxglove")
			return "Yellow halos around lights; a slow, uneven pulse."
		if ("curare")
			return "Limp, heavy limbs and shallow breathing, though awake."
		if ("snake_venom")
			return "A swollen, burning wound; faintness and sweating."
		if ("lead_acetate")
			return "A dark line along the gums; belly cramps and headaches."
		if ("strychnine")
			return "Rigid spasms, an arched back and a clenched jaw; startles at every sound."
		if ("rat_poison")
			return "Bruises that came up from nothing; bleeding gums."
		if ("cyanide")
			return "Gasping for air with bright red skin; the breath smells of bitter almonds."
		if ("batrachotoxin")
			return "Numbness and stiffness; a failing heart."
		if ("arsenic")
			return "Vomiting and watery cramps; garlic on the breath."
		if ("amatoxin")
			return "Belly pain that eased and came back; yellowing eyes."
		if ("mercury")
			return "Trembling hands, loose teeth and a sore mouth."
		if ("ricin")
			return "Fever, vomiting and great weakness that came on late, after a spell of feeling well."
	return null

/// Handbook lines for the poisons H carries: their signs, and with Pharmacology the poison they point to.
/// Called from /obj/item/weapon/doctor_handbook/attack().
/proc/poison_sign_lines(mob/user, mob/living/human/H)
	. = list()
	if (!istype(H))
		return
	var/knows = medicine_can_supply(user, "pharmacology")
	var/list/seen = list()
	for (var/datum/reagents/R in list(H.bloodstr, H.ingested, H.reagents))
		for (var/datum/reagent/each in R.reagent_list)
			if (each.volume < POISON_SIGN_UNITS || (each.id in seen))
				continue
			var/sign = poison_sign_text(each.id)
			if (!sign)
				continue
			seen += each.id
			. += knows ? "[sign] These are the signs of [lowertext(each.name)]." : sign

/////////////////////////////// Antidotes ///////////////////////////////

/datum/reagent/antivenom
	name = "Antivenom"
	id = "antivenom"
	description = "Serum raised against snake venom. It binds venom in the blood."
	taste_description = "salt"
	reagent_state = LIQUID
	color = "#E8D8B0"
	metabolism = REM * 0.5
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/antivenom/affect_blood(mob/living/human/M, alien, removed)
	antidote_bind(M, list("snake_venom"), ANTIVENOM_PER_UNIT * removed)

/datum/chemical_reaction/antivenom
	name = "Antivenom (snake venom, blood)"
	id = "antivenom"
	result = "antivenom"
	required_reagents = list("snake_venom" = 1, "blood" = 2)
	result_amount = 1
	required_node = "pharmacology"

/datum/chemical_reaction/antivenom/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder)

/datum/reagent/vitamin_k
	name = "Vitamin K"
	id = "vitamin_k"
	description = "The clotting vitamin. It undoes rat poison and lets the blood clot again."
	taste_description = "bitterness"
	reagent_state = LIQUID
	color = "#F0E060"
	metabolism = REM * 0.5
	overdose = REAGENTS_OVERDOSE
	scannable = TRUE

/datum/reagent/vitamin_k/affect_blood(mob/living/human/M, alien, removed)
	if (antidote_bind(M, list("rat_poison"), VITAMIN_K_PER_UNIT * removed) > 0)
		M.adjustBruteLoss(-removed)

/datum/chemical_reaction/vitamin_k
	name = "Vitamin K (benzene, carbon, ethanol)"
	id = "vitamin_k"
	result = "vitamin_k"
	required_reagents = list("benzene" = 1, "carbon" = 1, "ethanol" = 1)
	result_amount = 2
	required_node = "modern_medicine"

/datum/chemical_reaction/vitamin_k/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder)

/// TRUE while a sedative in M's blood holds back strychnine convulsions.
/proc/poison_sedated(mob/living/human/M)
	if (!istype(M) || !M.bloodstr)
		return FALSE
	for (var/id in list("chloralhydrate", "stoxin", "morphine"))
		if (M.bloodstr.get_reagent_amount(id) > 0)
			return TRUE
	return FALSE

/// Milk thistle's hold on death cap poison. Called from milk thistle tea's affect_ingest().
/proc/milk_thistle_bind_amatoxin(mob/living/human/M, removed)
	return antidote_bind(M, list("amatoxin"), MILK_THISTLE_AMATOXIN_PER_UNIT * removed)

/////////////////////////////// Residue swabs ///////////////////////////////

/obj/item/weapon/forensics/swab/var/list/poison_residue = null // reagent names

/// Names of the poisons left on A: a weapon's coating or the poisons in its contents.
/proc/poison_residue_on(atom/A)
	. = list()
	if (!A)
		return
	if (isitem(A))
		var/obj/item/I = A
		if (I.coating_id)
			var/datum/reagent/R = chemical_reagents_list[I.coating_id]
			. |= R ? R.name : I.coating_id
	if (A.reagents)
		for (var/datum/reagent/each in A.reagents.reagent_list)
			if (each.volume > 0 && medicine_is_poison(each))
				. |= each.name

/// Takes a poison residue sample from A onto swab S. Returns TRUE when there was residue.
/// Called from /obj/item/weapon/forensics/swab/afterattack().
/proc/swab_poison_residue(obj/item/weapon/forensics/swab/S, atom/A)
	var/list/found = poison_residue_on(A)
	if (!found.len)
		return FALSE
	S.poison_residue = found
	return TRUE

/// The microscope report line for swab S's poison residue, or "".
/// Called from /obj/machinery/microscope/attack_hand().
/proc/swab_poison_report(obj/item/weapon/forensics/swab/S)
	if (!S || !length(S.poison_residue))
		return ""
	return "<br>Poison residue detected: [english_list(S.poison_residue)]."

#undef ANTIVENOM_PER_UNIT
#undef VITAMIN_K_PER_UNIT
#undef MILK_THISTLE_AMATOXIN_PER_UNIT
#undef POISON_SIGN_UNITS
