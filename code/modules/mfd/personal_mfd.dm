// ============================================================
// The personal status display (docs/vehicle-mfd.md "Personal status")
// ------------------------------------------------------------
// The pages a character offers the shared multi-function display frame
// (mfd.dm) for themselves alone: what the health doll, the needs and
// temperature icons, the mood face, the examine-yourself lines and the
// examine text of worn kit say, gathered on one optional window that can sit
// on a second monitor.
//
// - HEALTH: each limb as the health doll grades it, with what examining
//   yourself would tell you (bleeding, broken, dislocated, splinted, bandaged,
//   dead, useless, pain, a deep ache, dirt), and the body as a whole: pain,
//   stamina, warmth, blood, breath, sickness.
// - NEEDS: calories, water, stomach, nourishment, bladder and bowels (the
//   Body Status window's figures), cleanliness, the dirty parts and mood.
// - GEAR: everything worn or held, with its condition, dirt and fleas, and the
//   parts of tools and guns whose parts wear on their own.
// - CONDITIONS: every condition the character has now, worst first.
//
// It reads only what the character could already find out by examining
// themselves and their kit, in the same words: never an illness's name or
// anything else the game keeps from them. Nothing here changes the body,
// and nothing is saved.
// ============================================================

#define PERSONAL_MFD_STAMINA_LOW 25 // percent of stamina below which it is a condition

/// Player verb: opens the personal status display.
/mob/living/human/verb/status_display()
	set name = "Status Display"
	set category = "IC"
	set desc = "Open a display of your health, needs, gear and conditions in a window of its own."
	if (usr != src)
		return
	var/why = vehicle_mfd_open(src, src)
	if (why)
		to_chat(src, SPAN_WARNING(why))

/mob/living/human/mfd_pages(mob/user)
	if (user != src)
		return null
	return list("HEALTH", "NEEDS", "GEAR", "CONDITIONS")

/mob/living/human/mfd_kind()
	return "personal"

/mob/living/human/mfd_usable(mob/user)
	return user == src && !QDELETED(src) && stat != DEAD

/mob/living/human/mfd_title(mob/user)
	return "PERSONAL STATUS - [real_name]"

/mob/living/human/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	switch (page)
		if ("HEALTH")
			return mfd_health()
		if ("NEEDS")
			return mfd_needs()
		if ("GEAR")
			return mfd_gear()
		if ("CONDITIONS")
			return list("list" = mfd_conditions())
	return list()

/mob/living/human/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	if (user != src)
		return "That is not your display."
	switch (order)
		if ("exam")
			exam_self()
			return null
		if ("body")
			show_body_status()
			return null
		if ("mood")
			print_mood()
			return null
		if ("look")
			if (page != "GEAR")
				return null
			var/obj/item/I = mfd_gear_slots()[value]
			if (!istype(I))
				return "There is nothing there now."
			I.examine(src)
			return null
	return "The display makes nothing of that."

/////////////////////////////////////////////////////////////////////////////
// HEALTH

// The health doll's grade (hud: /obj/screen/health), with 0 for unhurt.
/// Returns 0 (unhurt) to 4 (badly hurt) for how damaged limb E is, as the health doll grades it.
/proc/personal_mfd_limb_grade(obj/item/organ/external/E)
	var/damage = E.burn_dam + E.brute_dam
	if (damage <= 0)
		return 0
	if (damage > E.max_damage * 0.7)
		return 4
	if (damage > E.max_damage * 0.4)
		return 3
	if (damage > E.max_damage * 0.15)
		return 2
	return 1

// The words examining yourself uses (human.dm exam_self).
/// Returns the pain word for organ damage, as examining yourself grades it.
/proc/personal_mfd_pain_word(damage)
	if (damage > 40)
		return "agony"
	if (damage > 20)
		return "severe pain"
	if (damage > 5)
		return "pain"
	if (damage > 0)
		return "sore"
	return ""

/// Returns the HEALTH page reading.
/mob/living/human/proc/mfd_health()
	var/feels_pain = painchecks()
	var/list/limbs = list()
	for (var/obj/item/organ/external/E in mfd_limb_order())
		var/list/L = list("name" = capitalize(E.name), "part" = E.limb_name)
		if (E.is_stump())
			L["missing"] = TRUE
			limbs += list(L)
			continue
		L["grade"] = personal_mfd_limb_grade(E)
		var/list/marks = list()
		if (E.status & ORGAN_BLEEDING)
			marks += "bleeding"
		if (E.status & ORGAN_BROKEN)
			marks += "broken"
		if (E.dislocated == 2)
			marks += "dislocated"
		if (E.status & ORGAN_SPLINTED)
			marks += "splinted"
		if (E.wounds && E.wounds.len && E.is_bandaged())
			marks += "bandaged"
		if (E.status & ORGAN_DEAD)
			marks += "necrotic"
		if (!E.is_usable())
			marks += "useless"
		if (feels_pain)
			var/pain = personal_mfd_pain_word(E.get_damage())
			if (pain)
				L["pain"] = pain
			if (E.can_feel_pain())
				var/ache = E.internal_ache_location()
				if (ache)
					marks += "deep ache [ache]"
		var/dirt = part_dirt_status(E)
		if (dirt)
			marks += dirt
		L["marks"] = marks
		limbs += list(L)
	var/list/R = list("limbs" = limbs)
	R["pain"] = mfd_pain_word(feels_pain)
	var/list/S = islist(stats) ? stats["stamina"] : null
	if (islist(S) && S.len >= 2 && S[2] > 0)
		R["stamina"] = round(clamp(S[1] / S[2], 0, 1) * 100)
	R["temp"] = body_temp_step()
	R["temp_word"] = personal_mfd_temp_word(R["temp"])
	R["blood"] = mfd_blood_word()
	R["breath"] = mfd_breath_word()
	R["sick"] = mfd_sick_word(feels_pain)
	R["bleeding"] = mfd_bleeding_count()
	return R

// Head first, then down the body, as people read a body; any other limb after.
/// Returns this human's limbs in reading order, head to feet.
/mob/living/human/proc/mfd_limb_order()
	var/list/L = list()
	for (var/limb in list("head", "chest", "groin", "l_arm", "l_hand", "r_arm", "r_hand", "l_leg", "l_foot", "r_leg", "r_foot"))
		var/obj/item/organ/external/E = organs_by_name[limb]
		if (E)
			L += E
	for (var/obj/item/organ/external/E in organs)
		if (!(E in L))
			L += E
	return L

/// Returns how much pain the body is in as a word, or "numbed" when nothing is felt.
/mob/living/human/proc/mfd_pain_word(feels_pain)
	if (!feels_pain)
		return "numbed"
	var/shock = traumatic_shock
	if (shock >= 100)
		return "agony"
	if (shock >= 60)
		return "severe pain"
	if (shock >= 30)
		return "pain"
	if (shock >= 10)
		return "aching"
	return "none"

/// Returns the word for a body temperature step (body_temp_step()).
/proc/personal_mfd_temp_word(step)
	switch (step)
		if (4)
			return "overheating"
		if (3)
			return "hot"
		if (2)
			return "warm"
		if (1)
			return "a little warm"
		if (-1)
			return "a little cold"
		if (-2)
			return "cold"
		if (-3)
			return "very cold"
		if (-4)
			return "freezing"
	return "comfortable"

/// Returns how blood loss feels, or "fine".
/mob/living/human/proc/mfd_blood_word()
	if (species.flags & NO_BLOOD)
		return "fine"
	var/volume = get_blood_volume()
	if (volume < BLOOD_VOLUME_BAD)
		return "fading"
	if (volume < BLOOD_VOLUME_OKAY)
		return "faint"
	if (volume < BLOOD_VOLUME_SAFE)
		return "light-headed"
	return "fine"

/// Returns how breathing feels, or "fine".
/mob/living/human/proc/mfd_breath_word()
	var/oxy = getOxyLoss()
	if (oxy >= 30)
		return "gasping"
	if (oxy >= 10)
		return "short of breath"
	return "fine"

// Examining yourself says you feel sick all over at 10 toxin damage, and only
// to someone who feels pain; it never names a cause.
/// Returns how sick the body feels, or "fine".
/mob/living/human/proc/mfd_sick_word(feels_pain)
	if (!feels_pain)
		return "fine"
	var/tox = getToxLoss()
	if (tox >= 40)
		return "very sick"
	if (tox >= 10)
		return "sick all over"
	return "fine"

/// Returns how many limbs are bleeding.
/mob/living/human/proc/mfd_bleeding_count()
	. = 0
	for (var/obj/item/organ/external/E in organs)
		if (!E.is_stump() && (E.status & ORGAN_BLEEDING))
			.++

/////////////////////////////////////////////////////////////////////////////
// NEEDS

/// Returns the word for how clean this human feels.
/mob/living/human/proc/mfd_hygiene_word()
	if (hygiene >= HYGIENE_LEVEL_CLEAN)
		return "very clean"
	if (hygiene >= HYGIENE_LEVEL_NORMAL)
		return "clean"
	if (hygiene >= HYGIENE_LEVEL_DIRTY)
		return "a bit dirty"
	return "filthy"

/// Returns the NEEDS page reading.
/mob/living/human/proc/mfd_needs()
	var/list/B = body_status_data() // diet/calories.dm
	var/list/R = list()
	R["calories"] = B["calories"]
	R["calories_max"] = B["calories_max"]
	R["calories_marks"] = B["calories_marks"]
	R["calories_word"] = B["calories_word"]
	R["work_hours"] = B["work_hours"]
	R["water"] = round(clamp(water / max(1, max_water), 0, 1) * 100)
	R["stomach"] = B["stomach_percent"]
	R["stomach_max"] = B["stomach_max_percent"]
	R["stuffed"] = B["stuffed"]
	R["malnourishment"] = B["malnourishment"]
	R["malnourish_word"] = B["malnourish_word"]
	R["scurvy"] = B["scurvy"]
	R["bladder"] = B["bladder"]
	R["bowels"] = B["bowels"]
	R["hygiene"] = round(clamp(hygiene / HYGIENE_LEVEL_CLEAN, 0, 1) * 100)
	R["hygiene_marks"] = list("clean" = round(HYGIENE_LEVEL_NORMAL / HYGIENE_LEVEL_CLEAN * 100), "dirty" = round(HYGIENE_LEVEL_DIRTY / HYGIENE_LEVEL_CLEAN * 100))
	R["hygiene_word"] = mfd_hygiene_word()
	var/list/dirty = list()
	for (var/obj/item/organ/external/E in organs)
		var/dirt = part_dirt_status(E)
		if (dirt)
			dirty += list(list("name" = capitalize(E.name), "dirt" = dirt, "covered" = part_is_covered(E) ? TRUE : FALSE))
	R["dirty_parts"] = dirty
	R["fleas"] = has_fleas ? TRUE : FALSE
	R["mood"] = round(mood)
	R["mood_word"] = mood_tier_name(mood)
	if (needs_active()) // needs_focus.dm: no focus reading where needs do not run
		R["focus"] = need_focus()
		R["focus_word"] = focus_words(need_focus())
	return R

/////////////////////////////////////////////////////////////////////////////
// GEAR

// Slot label -> what is in it now, in the order the page lists them.
/// Returns an associative list of slot label to the item worn or held there.
/mob/living/human/proc/mfd_gear_slots()
	var/list/G = list()
	var/list/pairs = list(
		"Head" = head, "Mask" = wear_mask, "Eyes" = eyes, "Left ear" = l_ear, "Right ear" = r_ear,
		"Suit" = wear_suit, "Uniform" = w_uniform, "Gloves" = gloves, "Shoes" = shoes,
		"Belt" = belt, "Back" = back, "Shoulder" = shoulder, "ID" = wear_id,
		"Left pocket" = l_store, "Right pocket" = r_store, "Left hand" = l_hand, "Right hand" = r_hand)
	for (var/slot in pairs)
		var/obj/item/I = pairs[slot]
		if (istype(I))
			G[slot] = I
	return G

/// Returns this item's condition from 0 to 1, or null when it does not wear.
/obj/item/proc/mfd_condition()
	var/top = maxhealth ? maxhealth : initial(health)
	if (!isnum(health) || !isnum(top) || top <= 0)
		return null
	return clamp(health / top, 0, 1)

// The words clothing's examine text uses (clothing.dm).
/// Returns the condition word for a condition from 0 to 1.
/proc/personal_mfd_condition_word(condition)
	var/healthp = round(condition * 100)
	if (healthp <= 30)
		return "falling apart"
	if (healthp <= 55)
		return "very bad"
	if (healthp <= 75)
		return "rough"
	if (healthp <= 90)
		return "decent"
	return "very good"

/// Returns the dirt word clothing's examine text uses, or "clean".
/proc/personal_mfd_dirt_word(dirtyness)
	if (dirtyness >= 71)
		return "extremely dirty"
	if (dirtyness >= 50)
		return "very dirty"
	if (dirtyness >= 30)
		return "a bit dirty"
	return "clean"

// The parts that wear on their own, as their examine text names them. Only
// parts already tracked are read: looking never sets them up.
/// Returns a list of part rows (name, condition percent) for item I, or null.
/proc/personal_mfd_item_parts(obj/item/I)
	var/list/P = list()
	if (istype(I, /obj/item/weapon/material))
		var/obj/item/weapon/material/M = I
		if (M.tool_parts_split() && isnum(M.tool_binding_condition) && isnum(M.tool_head_condition) && isnum(M.tool_handle_condition))
			P += list(list("name" = "Head", "condition" = round(100 * M.tool_head_condition)))
			P += list(list("name" = "Handle", "condition" = round(100 * M.tool_handle_condition)))
			if (M.tool_head_lashed())
				P += list(list("name" = "Lashing", "condition" = round(100 * M.tool_binding_condition)))
	else if (istype(I, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = I
		if (islist(G.firearm_part_ids) && islist(G.firearm_part_condition))
			for (var/slot in G.firearm_part_condition)
				var/datum/firearm_component/C = firearm_component_def(G.firearm_part_ids[slot])
				P += list(list("name" = C ? "[capitalize(slot)]: [C.name]" : capitalize(slot), "condition" = round(100 * G.firearm_part_condition[slot])))
	return P.len ? P : null

/// Returns the GEAR page reading.
/mob/living/human/proc/mfd_gear()
	var/list/items = list()
	var/list/G = mfd_gear_slots()
	for (var/slot in G)
		var/obj/item/I = G[slot]
		var/list/row = list("slot" = slot, "name" = "[I.name]")
		var/condition = I.mfd_condition()
		if (isnum(condition))
			row["condition"] = round(condition * 100)
			row["word"] = personal_mfd_condition_word(condition)
		if (istype(I, /obj/item/clothing))
			var/obj/item/clothing/C = I
			row["dirt"] = round(clamp(C.dirtyness, 0, 100))
			row["dirt_word"] = personal_mfd_dirt_word(C.dirtyness)
			if (C.fleas)
				row["fleas"] = TRUE
		var/list/parts = personal_mfd_item_parts(I)
		if (parts)
			row["parts"] = parts
		items += list(row)
	return list("items" = items)

/////////////////////////////////////////////////////////////////////////////
// CONDITIONS

// One row: what it is, how bad ("bad", "warn" or "note") and what helps.
/proc/personal_mfd_condition(text, level, help = null)
	return list(list("text" = text, "level" = level, "help" = help))

// Adds a row to bad when worse is set, to warn otherwise.
/proc/personal_mfd_add(list/bad, list/warn, worse, text, help = null)
	if (worse)
		bad += personal_mfd_condition(text, "bad", help)
	else
		warn += personal_mfd_condition(text, "warn", help)

/// Returns every condition this human has now, worst first.
/mob/living/human/proc/mfd_conditions()
	var/list/bad = list()
	var/list/warn = list()
	var/list/note = list()
	var/feels_pain = painchecks()
	if (on_fire)
		bad += personal_mfd_condition("On fire", "bad", "Stop, drop and roll, or get into water.")
	var/bleeding = mfd_bleeding_count()
	if (bleeding)
		bad += personal_mfd_condition(bleeding > 1 ? "Bleeding from [bleeding] places" : "Bleeding", "bad", "Bandage the wounds, or ask a medic.")
	var/broken = 0
	var/dislocated = 0
	var/splinted = 0
	var/missing = 0
	for (var/obj/item/organ/external/E in organs)
		if (E.is_stump())
			missing++
			continue
		if (E.status & ORGAN_BROKEN)
			broken++
			if (E.status & ORGAN_SPLINTED)
				splinted++
		if (E.dislocated == 2)
			dislocated++
	if (missing)
		bad += personal_mfd_condition(missing > 1 ? "[missing] limbs missing" : "A limb missing", "bad")
	if (broken)
		var/text = broken > 1 ? "[broken] broken bones" : "A broken bone"
		if (splinted >= broken)
			warn += personal_mfd_condition("[text], splinted", "warn", "Rest it and let it set, or see a medic.")
		else
			bad += personal_mfd_condition(text, "bad", "Splint it, or see a medic.")
	if (dislocated)
		warn += personal_mfd_condition(dislocated > 1 ? "[dislocated] dislocated joints" : "A dislocated joint", "warn", "Pop it back in (Undislocate Joint), or ask someone to.")
	var/blood = mfd_blood_word()
	if (blood == "fading" || blood == "faint")
		bad += personal_mfd_condition("Blood loss: [blood]", "bad", "Stop the bleeding; rest, eat and drink.")
	else if (blood != "fine")
		warn += personal_mfd_condition("Blood loss: [blood]", "warn", "Rest, eat and drink.")
	var/breath = mfd_breath_word()
	if (breath != "fine")
		personal_mfd_add(bad, warn, breath == "gasping", capitalize(breath), "Get to fresh air.")
	var/sick = mfd_sick_word(feels_pain)
	if (sick != "fine")
		personal_mfd_add(bad, warn, sick == "very sick", "Feeling [sick]", "If it persists, ask a medic.")
	var/pain = mfd_pain_word(feels_pain)
	if (pain == "agony" || pain == "severe pain")
		bad += personal_mfd_condition("In [pain]", "bad")
	else if (pain == "pain")
		warn += personal_mfd_condition("In pain", "warn")
	else if (pain == "numbed")
		note += personal_mfd_condition("Pain numbed", "note")
	var/temp = body_temp_step()
	if (temp != 0)
		var/word = personal_mfd_temp_word(temp)
		var/help = temp > 0 ? "Find shade, shed layers and drink." : "Find shelter, a fire or warmer clothes."
		if (abs(temp) >= 3)
			bad += personal_mfd_condition(capitalize(word), "bad", help)
		else if (abs(temp) == 2)
			warn += personal_mfd_condition(capitalize(word), "warn", help)
	// Food, water and the toilet, as the Body Status window reads them.
	if (calories <= 0)
		bad += personal_mfd_condition("Starving", "bad", "Eat now.")
	else
		var/severity = calorie_severity()
		if (severity >= 3)
			warn += personal_mfd_condition("Hungry: [calorie_word()]", "warn", "Eat soon.")
	var/hydrated = water / max(1, max_water)
	if (hydrated <= 0)
		bad += personal_mfd_condition("Dehydrating", "bad", "Drink now.")
	else if (hydrated < 0.25)
		warn += personal_mfd_condition("Thirsty", "warn", "Drink soon.")
	if (is_stuffed())
		note += personal_mfd_condition("Stuffed", "note")
	if (malnourishment >= MALNOURISH_MILD)
		personal_mfd_add(bad, warn, malnourishment >= MALNOURISH_SEVERE, capitalize(malnourish_word()), "Eat a varied diet.")
	if (scurvy_text()) // naval/life_aboard.dm
		warn += personal_mfd_condition("Scurvy", "warn", "Fruit or vegetables cure it; pine bark tea helps.")
	for (var/kind in list("bladder", "bowels"))
		var/stage = excrement_stage_of(kind)
		var/need = kind == "bladder" ? "Need to pee" : "Need the toilet"
		if (stage >= 2)
			personal_mfd_add(bad, warn, stage >= 3, need, "Find a latrine.")
		else if (stage == 1)
			note += personal_mfd_condition(need, "note")
	if (hygiene < HYGIENE_LEVEL_DIRTY)
		warn += personal_mfd_condition("Filthy", "warn", "Wash, ideally with soap.")
	else if (hygiene < HYGIENE_LEVEL_NORMAL)
		note += personal_mfd_condition("A bit dirty", "note", "Wash when you can.")
	if (has_fleas)
		warn += personal_mfd_condition("Fleas in your clothes", "warn", "Wash the clothes that have them.")
	var/list/S = islist(stats) ? stats["stamina"] : null
	if (islist(S) && S.len >= 2 && S[2] > 0 && S[1] / S[2] * 100 < PERSONAL_MFD_STAMINA_LOW)
		warn += personal_mfd_condition("Exhausted", "warn", "Rest to get your breath back.")
	var/tier = mood_tier(mood)
	if (tier == MOOD_TIER_HORRIBLE)
		warn += personal_mfd_condition("Mood: horrible", "warn", "Mood details on the NEEDS page say why.")
	else if (tier == MOOD_TIER_BAD)
		note += personal_mfd_condition("Mood: bad", "note", "Mood details on the NEEDS page say why.")
	if (druggy)
		note += personal_mfd_condition("Seeing things", "note")
	if (slurring)
		note += personal_mfd_condition("Slurring your words", "note")
	if (confused)
		warn += personal_mfd_condition("Confused", "warn")
	if (eye_blurry)
		note += personal_mfd_condition("Blurred sight", "note")
	if (ear_deaf)
		warn += personal_mfd_condition("Deafened", "warn")
	if (drowsyness)
		note += personal_mfd_condition("Drowsy", "note")
	if (handcuffed)
		warn += personal_mfd_condition("Handcuffed", "warn", "Resist to try to slip them.")
	if (legcuffed)
		warn += personal_mfd_condition("Legs bound", "warn", "Resist to try to slip them.")
	if (buckled)
		note += personal_mfd_condition("Buckled to [buckled]", "note")
	for (var/obj/item/I in list(wear_suit, w_uniform, shoes, gloves, head))
		var/condition = I.mfd_condition()
		if (isnum(condition) && condition <= 0.3)
			warn += personal_mfd_condition("[capitalize(I.name)] falling apart", "warn", "Mend or replace it.")
	return bad + warn + note

#undef PERSONAL_MFD_STAMINA_LOW
