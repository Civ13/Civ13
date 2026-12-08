// The body's lasting condition travels with a character between regions, so a
// trip never cures an illness, resets a drug habit or forgets a deed: the
// illness being fought and what the body has built up against illness and
// poison, addiction and tolerance, mercury poisoning, cleanliness, sea legs and
// scurvy, the calorie store, malnourishment and diet reserves, deeds still to
// carve and the papers already studied. Cleaned on
// both sides: an entry the destination does not know is dropped, never the
// character.

#define REGION_TRAVEL_STUDIED_MAX 500 // most recent studied paper sections carried
#define REGION_TRAVEL_DEEDS_MAX 40
#define REGION_TRAVEL_POISONS_MAX 40

/proc/region_travel_illnesses()
	return list("flu", "cholera", "plague", "typhus", "malaria", "worms", "zombie")

/proc/region_travel_condition_text(value, max_length)
	return istext(value) && length(value) && length(value) <= max_length

// kind -> number in [low, high]; only kinds in allowed (any short text when null).
/proc/region_travel_condition_amounts(list/value, list/allowed, low, high, max_entries)
	. = list()
	if (!islist(value))
		return
	for (var/kind in value)
		if (length(.) >= max_entries)
			break
		var/amount = value[kind]
		if (!region_travel_condition_text(kind, 32) || (allowed && !(kind in allowed)) || !isnum(amount))
			continue
		amount = clamp(amount, low, high)
		if (amount)
			.[kind] = amount

/proc/region_travel_condition_clean(list/C)
	. = list()
	if (!islist(C))
		return
	var/list/illnesses = region_travel_illnesses()
	var/list/illness = C["illness"]
	if (islist(illness) && (illness["type"] in illnesses))
		var/list/kept = list("type" = illness["type"])
		for (var/field in list("progression", "treatment"))
			kept[field] = isnum(illness[field]) ? clamp(illness[field], 0, 100000) : 0
		kept["course"] = isnum(illness["course"]) ? clamp(illness["course"], 0, 180) : 0
		kept["checked"] = (illness["checked"] in illnesses) ? illness["checked"] : "none"
		.["illness"] = kept
	if (islist(C["immunity"]))
		var/list/immune = list()
		for (var/kind in C["immunity"])
			if ((kind in illnesses) && !(kind in immune))
				immune += kind
		if (immune.len)
			.["immunity"] = immune
	var/list/drug_classes = drug_class_reagents()
	var/list/amounts = list(
		"resistance" = region_travel_condition_amounts(C["resistance"], illnesses, 0, 100, 10),
		"poisons" = region_travel_condition_amounts(C["poisons"], null, 0, 100000, REGION_TRAVEL_POISONS_MAX),
		"addictions" = region_travel_condition_amounts(C["addictions"], drug_classes, 0, 100, 10),
		"tolerance" = region_travel_condition_amounts(C["tolerance"], drug_classes, 0, 100, 10))
	for (var/field in amounts)
		var/list/found = amounts[field]
		if (found.len)
			.[field] = found
	var/list/mercury = C["mercury"]
	if (islist(mercury) && isnum(mercury["burden"]) && isnum(mercury["stage"]) && (mercury["burden"] > 0 || mercury["stage"] > 0))
		.["mercury"] = list("burden" = clamp(mercury["burden"], 0, 100000), "stage" = clamp(round(mercury["stage"]), 0, 10),
			"cause" = region_travel_condition_text(mercury["cause"], 64) ? mercury["cause"] : null, "told" = !!mercury["told"])
	if (isnum(C["hygiene"]))
		.["hygiene"] = clamp(C["hygiene"], 0, 1000)
	if (islist(C["deeds"]))
		var/list/deeds = list()
		for (var/kind in C["deeds"])
			if (deeds.len >= REGION_TRAVEL_DEEDS_MAX)
				break
			if (region_travel_condition_text(kind, 32) && region_travel_condition_text(C["deeds"][kind], 300))
				deeds[kind] = C["deeds"][kind]
		if (deeds.len)
			.["deeds"] = deeds
	if (islist(C["carved"]))
		var/list/carved = list()
		for (var/kind in C["carved"])
			if (carved.len < REGION_TRAVEL_DEEDS_MAX && region_travel_condition_text(kind, 32) && !(kind in carved))
				carved += kind
		if (carved.len)
			.["carved"] = carved
	if (islist(C["studied"]))
		var/list/studied = list()
		var/list/all = C["studied"]
		for (var/i = max(1, all.len - REGION_TRAVEL_STUDIED_MAX + 1), i <= all.len, i++)
			var/lineage = all[i]
			var/version = all[lineage]
			if (region_travel_condition_text(lineage, 64) && isnum(version) && version >= 1 && version <= 100000)
				studied[lineage] = round(version)
		if (studied.len)
			.["studied"] = studied
	if (C["circumcised"] == 1)
		.["circumcised"] = 1
	// Sea legs and scurvy (naval/life_aboard.dm).
	var/list/sea = C["sea"]
	if (islist(sea) && isnum(sea["legs"]) && isnum(sea["scurvy"]))
		var/list/kept_sea = list("legs" = clamp(sea["legs"], 0, 100), "scurvy" = clamp(round(sea["scurvy"]), 0, 9000))
		// Piracy on record (naval/sea_names.dm).
		if (isnum(sea["piracy"]) && sea["piracy"] > 0)
			kept_sea["piracy"] = clamp(round(sea["piracy"]), 0, 1000)
			kept_sea["piracy_last"] = region_travel_condition_text(sea["piracy_last"], 64) ? sea["piracy_last"] : ""
		// The duty tally not yet shared out (naval/crew_life.dm).
		if (islist(sea["tally"]))
			var/list/tally = region_travel_condition_amounts(sea["tally"], null, 0, 100000, 10)
			if (tally.len)
				kept_sea["tally"] = tally
		if (kept_sea["legs"] > 0 || kept_sea["scurvy"] > 0 || kept_sea["piracy"] || kept_sea["tally"])
			.["sea"] = kept_sea
	// Calories, malnourishment and the four diet reserves (diet/calories.dm).
	var/list/food = C["food"]
	if (islist(food) && isnum(food["calories"]))
		var/list/kept_food = list("calories" = clamp(round(food["calories"]), 0, CALORIE_MAX),
			"malnourishment" = isnum(food["malnourishment"]) ? clamp(food["malnourishment"], 0, MALNOURISH_MAX) : 0)
		if (islist(food["reserves"]))
			kept_food["reserves"] = region_travel_condition_amounts(food["reserves"], diet_groups, 0, 150, 4) // 150: DIET_RESERVE_CAP
		.["food"] = kept_food
	// A court's brand and death mark (faction_death.dm).
	var/list/court = justice_travel_clean(C["court"])
	if (court.len)
		.["court"] = court
	// What the character found in the field (context_travel.dm).
	var/list/finds = context_finds_clean(C["finds"])
	if (finds)
		.["finds"] = finds
	var/list/places = context_places_clean(C["places"])
	if (places)
		.["places"] = places

/mob/living/human/proc/region_travel_condition()
	var/list/C = list()
	if (disease && disease_type != "none")
		C["illness"] = list("type" = disease_type, "progression" = disease_progression, "treatment" = disease_treatment,
			"course" = disease_course, "checked" = disease_resist_checked)
	C["immunity"] = disease_immunity
	C["resistance"] = disease_resistance
	C["poisons"] = poison_exposure
	C["addictions"] = addictions
	C["tolerance"] = drug_tolerance
	C["mercury"] = list("burden" = mercury_burden, "stage" = mercury_stage, "cause" = mercury_cause, "told" = mercury_told)
	C["hygiene"] = hygiene
	C["deeds"] = pending_deeds
	C["carved"] = carved_deeds
	C["studied"] = studied_paper_sections
	if (circumcised)
		C["circumcised"] = 1
	C["sea"] = list("legs" = sea_legs_now(), "scurvy" = scurvy, "piracy" = piracy, "piracy_last" = piracy_last, "tally" = sea_tally)
	C["court"] = justice_travel_state()
	C["food"] = list("calories" = calories, "malnourishment" = malnourishment, "reserves" = diet_reserves)
	C["finds"] = field_finds
	C["places"] = remembered_places
	C = region_travel_condition_clean(C)
	return C.len ? C : null

/mob/living/human/proc/region_travel_restore_condition(list/C)
	C = region_travel_condition_clean(C)
	var/list/illness = C["illness"]
	if (illness)
		disease = TRUE
		disease_type = illness["type"]
		disease_progression = illness["progression"]
		disease_treatment = illness["treatment"]
		disease_course = illness["course"]
		disease_resist_checked = illness["checked"]
	if (C["immunity"])
		disease_immunity = C["immunity"]
	if (C["resistance"])
		disease_resistance = C["resistance"]
	if (C["poisons"])
		poison_exposure = C["poisons"]
	if (C["addictions"])
		for (var/kind in C["addictions"])
			addictions[kind] = C["addictions"][kind]
	if (C["tolerance"])
		drug_tolerance = C["tolerance"]
	var/list/mercury = C["mercury"]
	if (mercury)
		mercury_burden = mercury["burden"]
		mercury_stage = mercury["stage"]
		mercury_cause = mercury["cause"]
		mercury_told = mercury["told"]
	if (!isnull(C["hygiene"]))
		hygiene = C["hygiene"]
	if (C["deeds"])
		pending_deeds = C["deeds"]
	if (C["carved"])
		carved_deeds = C["carved"]
	if (C["studied"])
		studied_paper_sections = C["studied"]
	if (C["circumcised"])
		circumcised = TRUE
	var/list/sea = C["sea"]
	if (sea)
		sea_legs = sea["legs"]
		sea_legs_at = world.realtime
		scurvy = sea["scurvy"]
		if (sea["tally"])
			sea_tally = sea["tally"]
		if (sea["piracy"])
			piracy = sea["piracy"]
			piracy_last = sea["piracy_last"]
	if (C["court"])
		justice_travel_restore(C["court"]) // faction_death.dm
	if (C["finds"])
		field_finds = C["finds"]
	if (C["places"])
		remembered_places = C["places"]
	var/list/food = C["food"]
	if (food)
		calories = food["calories"]
		malnourishment = food["malnourishment"]
		var/list/reserves = food["reserves"]
		if (reserves)
			diet_ensure()
			for (var/group in diet_groups)
				diet_reserves[group] = reserves[group] || 0

#undef REGION_TRAVEL_STUDIED_MAX
#undef REGION_TRAVEL_DEEDS_MAX
#undef REGION_TRAVEL_POISONS_MAX
