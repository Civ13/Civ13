// Part slots on machines (docs/material-roles.md, "Machine slots").
//
// A machine type lists its wearing slots in machine_slot_tables: the part
// each takes and the material it is built with today. A machine built the
// usual way stores nothing; its parts are the standard ones and it works at
// 100%. Installing a part writes one short text (part_key) and wear is one
// packed number (part_wear), so no machine carries a list.
//
//   part_key   "gears=bronze;shaft=steel+"   slot=material, "+" when precise
//   part_wear  six bits a slot, in table order, 0 to MACHINE_PART_WORN_OUT
//
// A machine may have at most MACHINE_MAX_SLOTS wearing slots: part_wear holds
// the first four exactly and part_wear_high the next four.
//
// Anything else built from machine parts (config/craft_needs.json: carts,
// clocks, locks, workshop machines, power tools) gets one slot per kind of
// part its recipe takes (machine_slots_from_recipe). The parts it was built
// with are written at build time with a "~" mark ("wheels=~iron"), so they
// wear as their own material, and like a standard part they are scrap when
// replaced or taken apart. Such a slot only slows the thing when worn: the
// recipe was balanced without part speed.
//
// Skill (Val 2026-12-06): a part made by a skilled hand lasts longer
// (its maker_quality), and so does a part a skilled builder or fitter puts
// in. An entry may end "@part:fit", the two life multipliers, left out at 1:
// "gears=~bronze@1.2:1.1". A part taken back out keeps only its own quality.

#define MACHINE_MAX_SLOTS 8
#define MACHINE_PACKED_SLOTS 4
// Skill life multipliers are kept inside these bounds.
#define MACHINE_QUALITY_MIN 0.75
#define MACHINE_QUALITY_MAX 1.5
// Grease (Val 2026-12-06): animal fat or an oil takes this much wear off each
// sound gear set, shaft, bushing and wheel, scaled by the greaser's skill, and
// lasts this many jobs before it can be done again. It cannot save a part that
// is already worn out, so parts still need replacing, about half as often.
#define MACHINE_GREASE_WEAR 4
#define MACHINE_GREASE_JOBS 50
#define MACHINE_GREASE_UNITS 5
// Castor oil stays thick when it runs hot, so a full dose of it keeps a
// machine greased this many times longer than fat or a cooking oil.
#define MACHINE_CASTOR_GREASE_FACTOR 2
// A step a mover or a shaft turns for a machine is a quarter of a job on its parts.
#define MACHINE_DRIVE_STEP_JOBS 0.25
// Jobs a standard part lasts in its own design.
#define MACHINE_PART_BASE_LIFE 400
#define MACHINE_PART_WORN 21     // a quarter slower from here
#define MACHINE_PART_FAILING 42  // may jam from here
#define MACHINE_JAM_CHANCE 15
// A rough part someone fitted to a machine that needs precision does no better than this.
#define MACHINE_ROUGH_CAP 0.6
// A generator is charged wear now and then, not every second: on average one
// job each MACHINE_RUNNING_JOB_SECONDS of output, so a standard set lasts
// about 110 hours of running.
#define MACHINE_RUNNING_WEAR_CHANCE 1
#define MACHINE_RUNNING_JOB_SECONDS 1000

/obj
	var/part_key
	var/part_wear = 0
	var/part_wear_high = 0
	var/part_greased = 0 // jobs until it can be greased again

// machine type -> list(slot = list(part type, standard material)). The nearest listed ancestor applies.
var/global/list/machine_slot_tables = machine_slot_tables_table()
/proc/machine_slot_tables_table()
	return list(
	/obj/structure/mill = list(
		"shaft" = list(/obj/item/machine_part/shaft, "wood"),
		"bearing" = list(/obj/item/machine_part/bearing, "wood")),
	/obj/structure/mill/large = list(
		"gears" = list(/obj/item/machine_part/gear, "wood"),
		"shaft" = list(/obj/item/machine_part/shaft, "wood"),
		"bearing" = list(/obj/item/machine_part/bearing, "wood")),
	/obj/structure/sawmill/large = list(
		"gears" = list(/obj/item/machine_part/gear, "wood"),
		"shaft" = list(/obj/item/machine_part/shaft, "wood"),
		"bearing" = list(/obj/item/machine_part/bearing, "wood")),
	/obj/structure/sawmill/powered = list(
		"gears" = list(/obj/item/machine_part/gear, "iron"),
		"shaft" = list(/obj/item/machine_part/shaft, "iron"),
		"bearing" = list(/obj/item/machine_part/bearing, "iron")),
	/obj/structure/loom = list(
		"shaft" = list(/obj/item/machine_part/shaft, "wood"),
		"bearing" = list(/obj/item/machine_part/bearing, "wood")),
	// The press screw.
	/obj/structure/printingpress = list(
		"shaft" = list(/obj/item/machine_part/shaft, "wood")),
	/obj/structure/civ_generator/waterwheel = list(
		"shaft" = list(/obj/item/machine_part/shaft, "wood"),
		"bearing" = list(/obj/item/machine_part/bearing, "wood")),
	/obj/structure/civ_generator/wind/charger = list(
		"gears" = list(/obj/item/machine_part/gear, "iron"),
		"shaft" = list(/obj/item/machine_part/shaft, "iron"),
		"bearing" = list(/obj/item/machine_part/bearing, "iron")),
	/obj/structure/civ_generator/wind/turbine = list(
		"gears" = list(/obj/item/machine_part/gear, "steel"),
		"shaft" = list(/obj/item/machine_part/shaft, "steel"),
		"bearing" = list(/obj/item/machine_part/bearing, "steel")),
)
// Machines from the Industrial era on: a rough replacement part is capped at MACHINE_ROUGH_CAP.
var/global/list/machine_precision_types = list(
	/obj/structure/sawmill/powered,
	/obj/structure/civ_generator/wind,
)
// The industrial bridge's machines (docs/workshop-spares.md): engines and oil
// pumps. Built in a proc, not the global table, to keep the world's global
// initialiser small. Checked after machine_slot_tables, nearest ancestor first.
/proc/machine_slot_tables_late()
	var/static/list/late
	if (!late)
		late = list(
			// The engine maker builds an engine on a crankshaft and gear set
			// as well (enginemaker_parts()); they wear with the rest but last
			// three times as long (the fifth value).
			/obj/structure/engine/internal = list(
				"bearing" = list(/obj/item/machine_part/bearing, "steel"),
				"spring" = list(/obj/item/machine_part/spring, "steel"),
				"gears" = list(/obj/item/machine_part/gear, "steel", FALSE, FALSE, 3),
				"shaft" = list(/obj/item/machine_part/shaft, "steel", FALSE, FALSE, 3)),
			/obj/structure/oilwell = list(
				"shaft" = list(/obj/item/machine_part/shaft, "wood"),
				"bearing" = list(/obj/item/machine_part/bearing, "wood")),
			// The pump jack is built from steel parts (craft_needs.json), so it keeps them.
			/obj/structure/oilwell/pump_jack = list(
				"gears" = list(/obj/item/machine_part/gear, "steel"),
				"shaft" = list(/obj/item/machine_part/shaft, "steel"),
				"bearing" = list(/obj/item/machine_part/bearing, "steel")),
			// An offshore rig draws on its own field and power (offshore_rig.dm): no pump parts.
			/obj/structure/oilwell/offshore = 0)
	return late

var/global/list/machine_slot_cache = list()  // type -> slot table, or 0
var/global/list/machine_key_cache = list()   // part_key -> list(slot = list(material, precise))

// The slot table for this machine, or null when it has no part slots.
/proc/machine_slots(obj/M)
	if (!istype(M))
		return null
	var/cached = machine_slot_cache[M.type]
	if (isnull(cached))
		cached = 0
		var/best = 0
		for (var/listed in machine_slot_tables)
			if (istype(M, listed) && length("[listed]") > best)
				best = length("[listed]")
				cached = machine_slot_tables[listed]
		var/list/late = machine_slot_tables_late()
		for (var/listed in late)
			if (istype(M, listed) && length("[listed]") > best)
				best = length("[listed]")
				cached = late[listed]
		if (!best)
			cached = machine_slots_from_recipe(machine_recipe_alias(M.type)) || 0
		machine_slot_cache[M.type] = cached
	return cached || null

// Part type -> the slot it fills on a thing built from a recipe, and the
// material a standard one is made of: lifetimes are measured against it.
/proc/machine_recipe_part_slots()
	var/static/list/slots
	if (!slots)
		slots = list(
			/obj/item/machine_part/gear = list("gears", "wood"),
			/obj/item/machine_part/shaft = list("shaft", "wood"),
			/obj/item/machine_part/bearing = list("bearing", "wood"),
			/obj/item/machine_part/spring = list("spring", "iron"),
			/obj/item/machine_part/belt = list("belt", "leather"),
			/obj/item/machine_part/wheel = list("wheels", "wood"))
	return slots

// Things that take machine parts in their recipe but keep their own upkeep:
// vehicles (vehicle maintenance) and parts made from other parts.
/proc/machine_recipe_slot_excluded(path)
	return ispath(path, /obj/structure/vehicle) || ispath(path, /obj/item/machine_part)

// The slot table for a thing built from machine parts by a recipe in
// config/craft_needs.json, nearest listed ancestor first, or null. Entries are
// list(part type, standard material, TRUE, metal only): the third value marks
// a recipe slot.
/proc/machine_slots_from_recipe(path)
	if (!ispath(path, /obj) || machine_recipe_slot_excluded(path))
		return null
	var/list/kinds = machine_recipe_part_slots()
	for (var/listed = path, ispath(listed, /obj) && listed != /obj, listed = machine_parent_type(listed))
		var/list/spec = craft_needs_for(listed)
		if (!islist(spec) || !islist(spec["inputs"]))
			continue
		var/list/table = list()
		var/metal = spec["metal_parts"] ? TRUE : FALSE
		for (var/type_text in spec["inputs"])
			var/input_type = text2path(type_text)
			if (!ispath(input_type, /obj/item/machine_part))
				continue
			for (var/kind in kinds)
				if (ispath(input_type, kind))
					var/list/info = kinds[kind]
					if (!table[info[1]] && table.len < MACHINE_MAX_SLOTS)
						table[info[1]] = list(kind, metal ? "iron" : info[2], TRUE, metal)
					break
		if (table.len)
			return table
		return null
	return null

/proc/machine_parent_type(path)
	var/text = "[path]"
	var/cut = length(text)
	while (cut > 1 && copytext(text, cut, cut + 1) != "/")
		cut--
	return cut > 1 ? text2path(copytext(text, 1, cut)) : null

/// TRUE when this slot came from the thing's recipe rather than a machine table.
/proc/machine_recipe_slot(list/entry)
	return islist(entry) && entry.len >= 3 && entry[3]

/// TRUE when M's part slots all came from its recipe.
/proc/machine_has_recipe_slots(obj/M)
	var/list/slots = machine_slots(M)
	if (!slots)
		return FALSE
	for (var/slot in slots)
		return machine_recipe_slot(slots[slot])
	return FALSE

/proc/machine_needs_precision(obj/M)
	if (istype(M, /obj/structure/engine/internal))
		return TRUE
	for (var/listed in machine_precision_types)
		if (istype(M, listed))
			return TRUE
	return FALSE

/proc/machine_key_fills(part_key)
	if (!part_key)
		return null
	var/list/fills = machine_key_cache[part_key]
	if (!fills)
		fills = list()
		for (var/entry in splittext(part_key, ";"))
			var/list/pair = splittext(entry, "=")
			if (pair.len != 2)
				continue
			var/material_text = pair[2]
			var/part_quality = 1
			var/fit_quality = 1
			var/at = findtext(material_text, "@")
			if (at)
				var/list/qualities = splittext(copytext(material_text, at + 1), ":")
				part_quality = machine_quality_clamp(text2num(qualities[1]))
				if (qualities.len >= 2)
					fit_quality = machine_quality_clamp(text2num(qualities[2]))
				material_text = copytext(material_text, 1, at)
			var/built = copytext(material_text, 1, 2) == "~"
			if (built)
				material_text = copytext(material_text, 2)
			var/precise = copytext(material_text, -1) == "+"
			fills[pair[1]] = list(precise ? copytext(material_text, 1, -1) : material_text, precise, built, part_quality, fit_quality)
		machine_key_cache[part_key] = fills
	return fills

// list(material name, precise, fitted, part quality, fit quality): fitted is
// FALSE for the part the machine was built with.
/proc/machine_slot_fill(obj/M, slot)
	var/list/slots = machine_slots(M)
	if (!slots || !slots[slot])
		return null
	var/list/fills = machine_key_fills(M.part_key)
	var/list/fill = fills ? fills[slot] : null
	if (fill)
		return list(fill[1], fill[2], !fill[3], fill[4], fill[5])
	return list(slots[slot][2], FALSE, FALSE, 1, 1)

/proc/machine_quality_clamp(value)
	if (!isnum(value) || value <= 0)
		return 1
	return max(MACHINE_QUALITY_MIN, min(MACHINE_QUALITY_MAX, round(value, 0.01)))

// How much longer a part made or fitted by H lasts. The shared crafting
// quality (crafting_quality.dm) answers this for everything else a person
// makes, so machine parts use the same factor, clamped to this file's bounds.
/proc/machine_skill_quality(mob/living/human/H)
	return machine_quality_clamp(crafting_skill_factor(H))

// One part_key entry for a slot fill: "slot=~material+@part:fit".
/proc/machine_key_entry(slot, material_name, precise, built, part_quality = 1, fit_quality = 1)
	part_quality = machine_quality_clamp(part_quality)
	fit_quality = machine_quality_clamp(fit_quality)
	var/qualities = (part_quality != 1 || fit_quality != 1) ? "@[part_quality]:[fit_quality]" : ""
	return "[slot]=[built ? "~" : ""][material_name][precise ? "+" : ""][qualities]"

/proc/machine_slot_wear(obj/M, slot)
	var/list/slots = machine_slots(M)
	var/index = slots ? slots.Find(slot) : 0
	if (!index)
		return 0
	if (index > MACHINE_PACKED_SLOTS)
		return round(M.part_wear_high / (64 ** (index - MACHINE_PACKED_SLOTS - 1))) % 64
	return round(M.part_wear / (64 ** (index - 1))) % 64

/proc/machine_set_slot_wear(obj/M, slot, wear)
	var/list/slots = machine_slots(M)
	var/index = slots ? slots.Find(slot) : 0
	if (!index)
		return
	wear = max(0, min(MACHINE_PART_WORN_OUT, round(wear)))
	var/change = wear - machine_slot_wear(M, slot)
	if (index > MACHINE_PACKED_SLOTS)
		M.part_wear_high += change * (64 ** (index - MACHINE_PACKED_SLOTS - 1))
	else
		M.part_wear += change * (64 ** (index - 1))

// How well one slot does its job against the part the machine is built with: 0 when worn out.
/proc/machine_slot_performance(obj/M, slot)
	var/list/slots = machine_slots(M)
	var/list/fill = machine_slot_fill(M, slot)
	if (!fill)
		return 1
	var/wear = machine_slot_wear(M, slot)
	if (wear >= MACHINE_PART_WORN_OUT)
		return 0
	if (machine_recipe_slot(slots[slot]))
		return wear >= MACHINE_PART_WORN ? 0.75 : 1
	var/obj/item/machine_part/part = slots[slot][1]
	var/role = initial(part.part_role)
	var/standard = part_performance(role, slots[slot][2])
	var/performance = standard > 0 ? part_performance(role, fill[1]) / standard : 1
	performance = max(PART_PERFORMANCE_MIN, min(PART_PERFORMANCE_MAX, performance))
	if (fill[3] && !fill[2] && machine_needs_precision(M))
		performance = min(performance, MACHINE_ROUGH_CAP)
	if (wear >= MACHINE_PART_WORN)
		performance *= 0.75
	return performance

// The whole machine goes as fast as its weakest part. 1 for a machine with no slots.
/proc/machine_performance(obj/M)
	var/list/slots = machine_slots(M)
	if (!slots)
		return 1
	. = PART_PERFORMANCE_MAX
	for (var/slot in slots)
		. = min(., machine_slot_performance(M, slot))

/proc/machine_work_time(obj/M, time)
	var/obj/structure/S = M
	// A driven machine (a printing press) also works at its drive's pace.
	if (istype(S) && S.drive_draw > 0 && S.anchored && isturf(S.loc))
		time = max(5, round(time * mechanical_drive_factor(S)))
	return time / max(PART_PERFORMANCE_MIN, machine_performance(M))

// The first worn-out slot, or null.
/proc/machine_broken_slot(obj/M)
	for (var/slot in machine_slots(M))
		if (machine_slot_wear(M, slot) >= MACHINE_PART_WORN_OUT)
			return slot
	return null

// TRUE when the machine cannot do this job: a part is worn out, or a failing part jammed.
/proc/machine_work_refusal(obj/M, mob/user)
	var/list/slots = machine_slots(M)
	if (!slots)
		return FALSE
	var/broken = machine_broken_slot(M)
	if (broken)
		var/obj/item/machine_part/part = slots[broken][1]
		to_chat(user, "<span class='warning'>\The [M] will not run: its [initial(part.part_noun)] is worn out. Fit a new one.</span>")
		return TRUE
	for (var/slot in slots)
		if (machine_slot_wear(M, slot) >= MACHINE_PART_FAILING && prob(MACHINE_JAM_CHANCE))
			var/obj/item/machine_part/part = slots[slot][1]
			M.visible_message("<span class='warning'>\The [M] jams on its failing [initial(part.part_noun)].</span>")
			return TRUE
	return FALSE

// Charge wear for work done. A part lasts as long as its material does against the standard one.
/// only, when given, is the slot name or list of slot names that take the wear.
/proc/machine_wear(obj/M, jobs = 1, only = null)
	var/list/slots = machine_slots(M)
	if (slots && M.part_greased > 0)
		M.part_greased = max(0, M.part_greased - jobs)
	for (var/slot in slots)
		if (only && (islist(only) ? !(slot in only) : slot != only))
			continue
		var/list/fill = machine_slot_fill(M, slot)
		var/obj/item/machine_part/part = slots[slot][1]
		var/role = initial(part.part_role)
		var/list/standard = part_rating(role, slots[slot][2])
		var/list/rated = part_rating(role, fill[1])
		var/life = (standard && rated && standard[2] > 0) ? rated[2] / standard[2] : 1
		var/list/entry = slots[slot]
		if (entry.len >= 5 && entry[5])
			life *= entry[5]
		life *= fill[4] * fill[5]
		var/expected = jobs * MACHINE_PART_WORN_OUT / (MACHINE_PART_BASE_LIFE * max(0.05, life))
		var/add = round(expected)
		if (prob((expected - add) * 100))
			add++
		if (add > 0)
			machine_set_slot_wear(M, slot, machine_slot_wear(M, slot) + add)

/proc/machine_wear_word(wear)
	if (wear >= MACHINE_PART_WORN_OUT)
		return "worn out"
	if (wear >= MACHINE_PART_FAILING)
		return "failing"
	if (wear >= MACHINE_PART_WORN)
		return "worn"
	return "sound"

/proc/machine_quality_word(quality)
	if (quality >= 1.3)
		return "masterfully made "
	if (quality >= 1.1)
		return "well made "
	if (quality < 0.9)
		return "shoddy "
	return ""

/proc/machine_examine_parts(obj/M, mob/user)
	var/list/slots = machine_slots(M)
	if (!slots)
		return
	var/list/lines = list()
	for (var/slot in slots)
		var/list/fill = machine_slot_fill(M, slot)
		var/obj/item/machine_part/part = slots[slot][1]
		var/material/mat = get_material_by_name(fill[1])
		lines += "[machine_quality_word(fill[4] * fill[5])][fill[2] ? "precise " : ""][mat ? mat.display_name : fill[1]] [initial(part.part_noun)] ([machine_wear_word(machine_slot_wear(M, slot))])"
	if (machine_has_recipe_slots(M))
		var/broken = machine_broken_slot(M)
		var/state = broken ? " It will not work until a new one is fitted." : (machine_performance(M) < 1 ? " It works slowly." : "")
		to_chat(user, "Its parts: [english_list(lines)].[state] Use a matching part on it to replace a worn one[machine_greasable_slots(M) ? ", or animal fat or oil (castor oil lasts longest) to grease it" : ""].[M.part_greased > 0 ? (M.grease_castor ? " It is well oiled with castor oil." : " It is well greased.") : ""]")
		return
	to_chat(user, "Its parts: [english_list(lines)]. It works at [round(machine_performance(M) * 100)]% of its usual rate. Use a matching part on it to fit a replacement[machine_greasable_slots(M) ? ", or animal fat or oil (castor oil lasts longest) to grease it" : ""].[M.part_greased > 0 ? (M.grease_castor ? " It is well oiled with castor oil." : " It is well greased.") : ""]")

// Fit a part item into the slot it belongs to. TRUE when the item was handled.
/proc/machine_install_part(obj/M, obj/item/machine_part/P, mob/living/human/H)
	var/list/slots = machine_slots(M)
	if (!slots || !istype(P) || !istype(H))
		return FALSE
	var/target = machine_part_slot(M, P)
	if (!target)
		to_chat(H, "<span class='warning'>\The [M] has no place for \a [P].</span>")
		return TRUE
	var/list/entry = slots[target]
	if (entry.len >= 4 && entry[4] && !P.part_is_metal())
		to_chat(H, "<span class='warning'>\The [M] needs a metal [initial(P.part_noun)].</span>")
		return TRUE
	if (!P.rating())
		to_chat(H, "<span class='warning'>\The [P] is useless: [part_refusal(P.part_role, P.part_material)].</span>")
		return TRUE
	if (P.wear >= MACHINE_PART_WORN_OUT)
		to_chat(H, "<span class='warning'>\The [P] is worn out.</span>")
		return TRUE
	H.visible_message("<span class='notice'>[H] starts fitting \a [P] to \the [M].</span>")
	if (!do_after(H, 40, M) || QDELETED(M) || QDELETED(P) || P.loc != H)
		return TRUE
	var/list/old = machine_slot_fill(M, target)
	var/old_wear = machine_slot_wear(M, target)
	var/list/fills = machine_key_fills(M.part_key)
	var/list/entries = list()
	for (var/slot in slots)
		if (slot == target)
			entries += machine_key_entry(slot, P.part_material, P.precise, FALSE, P.maker_quality, machine_skill_quality(H))
		else if (fills && fills[slot])
			entries += machine_key_entry(slot, fills[slot][1], fills[slot][2], fills[slot][3], fills[slot][4], fills[slot][5])
	M.part_key = jointext(entries, ";")
	machine_set_slot_wear(M, target, P.wear)
	// Only a part someone fitted comes back out; the one a machine was built with is scrap.
	if (old[3])
		var/part_type = slots[target][1]
		var/obj/item/machine_part/out = new part_type(get_turf(M), old[1])
		out.precise = old[2]
		out.wear = old_wear
		out.maker_quality = old[4]
		out.apply_part_material()
	to_chat(H, "<span class='notice'>You fit \the [P] to \the [M].</span>")
	H.drop_from_inventory(P)
	qdel(P)
	return TRUE

// Taking a machine apart hands back the parts someone fitted, with their wear.
// The parts it was built with are scrap, and so is a worn-out one.
/proc/machine_drop_fitted_parts(obj/M)
	var/list/slots = machine_slots(M)
	if (!slots || !M.part_key)
		return
	var/turf/T = get_turf(M)
	for (var/slot in slots)
		var/list/fill = machine_slot_fill(M, slot)
		var/wear = machine_slot_wear(M, slot)
		if (!T || !fill[3] || wear >= MACHINE_PART_WORN_OUT)
			continue
		var/part_type = slots[slot][1]
		var/obj/item/machine_part/out = new part_type(T, fill[1])
		out.precise = fill[2]
		out.wear = wear
		out.maker_quality = fill[4]
		out.apply_part_material()
	M.part_key = null
	M.part_wear = 0
	M.part_wear_high = 0

// The slot on M that part P fills, or null.
/proc/machine_part_slot(obj/M, obj/item/machine_part/P)
	var/list/slots = machine_slots(M)
	if (!slots || !istype(P))
		return null
	for (var/slot in slots)
		if (istype(P, slots[slot][1]))
			return slot
	return null

/// list(type, material, precise, wear, quality) for a part a recipe used up.
/proc/machine_part_record(obj/item/machine_part/P)
	return list(P.type, P.part_material, P.precise, P.wear, P.maker_quality)

// Records the machine parts a recipe used on what it built (craft_needs_pay
// fills parts with list(type, material, precise, wear, quality) per part). A
// slot keeps the material and quality of the first part paid for it and the
// wear of the most worn; builder's skill sets how well they were put in.
/proc/machine_record_built_parts(obj/O, list/parts, mob/living/human/builder = null)
	if (istype(O, /obj/item/machine_part))
		var/obj/item/machine_part/made_part = O
		made_part.maker_quality = machine_skill_quality(builder)
		return
	if (!istype(O) || !length(parts) || !machine_has_recipe_slots(O))
		return
	var/list/slots = machine_slots(O)
	var/list/entries = list()
	var/list/wear = list()
	for (var/list/part in parts)
		for (var/slot in slots)
			if (!ispath(part[1], slots[slot][1]))
				continue
			if (!entries[slot])
				entries[slot] = machine_key_entry(slot, part[2], part[3], TRUE, part.len >= 5 ? part[5] : 1, machine_skill_quality(builder))
			wear[slot] = max(wear[slot] || 0, part[4])
			break
	var/list/key = list()
	for (var/slot in slots)
		if (entries[slot])
			key += entries[slot]
	O.part_key = key.len ? jointext(key, ";") : null
	for (var/slot in wear)
		machine_set_slot_wear(O, slot, wear[slot])

// Examine line for things whose slots came from their recipe; machines with
// their own table call machine_examine_parts from their own examine.
/proc/machine_examine_recipe_parts(obj/M, mob/user)
	if (machine_has_recipe_slots(M))
		machine_examine_parts(M, user)

/// Click hook from /obj/item/proc/resolve_attackby: TRUE when I was a machine
/// part fitted to A or grease worked into it.
/proc/machine_click_maintain(obj/item/I, atom/A, mob/user)
	var/obj/item/machine_part/P = I
	if (istype(P))
		// A spring also fits a door closer or a lock (machine_upkeep.dm).
		return P.fit_recipe_slot(A, user) || machine_fit_host_spring(A, P, user)
	// Sinew, rope or twine lashes a tool head tight again (tool_part_wear.dm).
	if (istype(I, /obj/item/stack) && istype(A, /obj/item/weapon/material) && tool_relash(I, A, user))
		return TRUE
	// A dowel set re-pegs loose furniture joints (furniture_joints.dm).
	if (istype(I, /obj/item/stack/wooden_dowels) && istype(A, /obj/structure) && furniture_repeg(I, A, user))
		return TRUE
	if (isobj(A) && ishuman(user) && machine_grease_source(I) && machine_greasable_slots(A))
		var/mob/living/human/H = user
		if (H.a_intent == I_HARM)
			return FALSE
		machine_grease(A, I, H)
		return TRUE
	return FALSE

// Every part a mover or shaft has wears a little for each step it turns.
/proc/mechanical_drive_wear(list/machines)
	for (var/obj/O in machines)
		machine_wear(O, MACHINE_DRIVE_STEP_JOBS)

/// The oils that grease a machine, in the order they are used up: castor oil first.
/proc/machine_grease_oils()
	return list("castor_oil", "fat_oil", "olive_oil", "cornoil")

// TRUE when I can grease a machine: animal fat, or a container holding enough oil.
/proc/machine_grease_source(obj/item/I)
	if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/animalfat))
		return TRUE
	var/obj/item/weapon/reagent_containers/C = I
	if (!istype(C) || !C.reagents)
		return FALSE
	for (var/id in machine_grease_oils())
		if (C.reagents.get_reagent_amount(id) >= MACHINE_GREASE_UNITS)
			return TRUE
	return FALSE

// The slots on M that grease helps: gear sets, shafts, bushings and wheels.
/proc/machine_greasable_slots(obj/M)
	var/list/slots = machine_slots(M)
	if (!slots)
		return null
	var/list/found = list()
	for (var/slot in slots)
		var/part_type = slots[slot][1]
		if (ispath(part_type, /obj/item/machine_part/gear) || ispath(part_type, /obj/item/machine_part/shaft) || ispath(part_type, /obj/item/machine_part/bearing) || ispath(part_type, /obj/item/machine_part/wheel))
			found += slot
	return found.len ? found : null

/// H works grease from source I into M. TRUE when it took any wear off.
/proc/machine_grease(obj/M, obj/item/I, mob/living/human/H)
	var/list/greasable = machine_greasable_slots(M)
	if (!greasable)
		return FALSE
	if (M.part_greased > 0)
		to_chat(H, SPAN_NOTICE("\The [M] is still well greased."))
		return FALSE
	var/list/needs = list()
	for (var/slot in greasable)
		var/wear = machine_slot_wear(M, slot)
		if (wear > 0 && wear < MACHINE_PART_WORN_OUT)
			needs += slot
	if (!needs.len)
		to_chat(H, SPAN_NOTICE("\The [M] runs smoothly; it needs no grease[machine_broken_slot(M) ? ", only a new part" : ""]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts working grease into \the [M]."))
	if (!do_after(H, 30, M) || QDELETED(M) || QDELETED(I) || !machine_grease_source(I) || M.part_greased > 0)
		return FALSE
	var/amount = max(1, round(MACHINE_GREASE_WEAR * machine_skill_quality(H)))
	for (var/slot in needs)
		var/wear = machine_slot_wear(M, slot)
		if (wear < MACHINE_PART_WORN_OUT)
			machine_set_slot_wear(M, slot, wear - amount)
	M.part_greased = MACHINE_GREASE_JOBS
	M.grease_castor = FALSE
	if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/animalfat))
		H.drop_from_inventory(I)
		qdel(I)
	else
		var/obj/item/weapon/reagent_containers/C = I
		var/left = MACHINE_GREASE_UNITS
		for (var/id in machine_grease_oils())
			var/take = min(left, C.reagents.get_reagent_amount(id))
			if (take > 0)
				C.reagents.remove_reagent(id, take)
				left -= take
				if (id == "castor_oil" && take >= MACHINE_GREASE_UNITS)
					M.grease_castor = TRUE
	if (M.grease_castor)
		M.part_greased = MACHINE_GREASE_JOBS * MACHINE_CASTOR_GREASE_FACTOR
		to_chat(H, SPAN_NOTICE("You oil \the [M] with castor oil: it clings to the hot moving parts and will stay on a long while."))
		return TRUE
	to_chat(H, SPAN_NOTICE("You grease \the [M]: its moving parts run easier."))
	return TRUE

// A part used on something whose recipe took that kind of part fits it. A
// cart or a box still takes a spare part as cargo while the slot is sound.
/obj/item/machine_part/proc/fit_recipe_slot(obj/O, mob/user)
	if (!istype(O) || !ishuman(user) || !machine_has_recipe_slots(O))
		return FALSE
	var/slot = machine_part_slot(O, src)
	if (!slot)
		return FALSE
	if ((istype(O, /obj/structure/closet) || istype(O, /obj/item/weapon/storage)) && machine_slot_wear(O, slot) < MACHINE_PART_WORN)
		return FALSE
	return machine_install_part(O, src, user)

// --- The first machines with slots. Each wraps its own procs; the bodies in
// code/modules/1713/production.dm are untouched apart from the speed hooks.

/obj/structure/mill/examine(mob/user, distance)
	..(user, distance)
	machine_examine_parts(src, user)

/obj/structure/mill/attackby(obj/item/W, mob/living/human/H)
	if (istype(W, /obj/item/machine_part) && machine_install_part(src, W, H))
		return
	..(W, H)

/obj/structure/mill/produce(obj/item/weapon/reagent_containers/W, mob/living/human/H, obj/item/weapon/reagent_containers/P)
	if (machine_work_refusal(src, H))
		return
	..(W, H, P)

/obj/structure/mill/finish_work()
	if (current_work)
		machine_wear(src)
	..()

/obj/structure/sawmill/examine(mob/user, distance)
	..(user, distance)
	machine_examine_parts(src, user)

/obj/structure/sawmill/attackby(obj/item/stack/W, mob/living/human/H, obj/item/I)
	if (istype(W, /obj/item/machine_part) && machine_install_part(src, W, H))
		return
	..(W, H, I)

/obj/structure/sawmill/produce(obj/item/stack/W, mob/living/human/H, obj/item/stack/P)
	if (machine_work_refusal(src, H))
		return
	..(W, H, P)

/obj/structure/sawmill/finish_work()
	if (current_work)
		machine_wear(src)
	..()

/obj/structure/loom/examine(mob/user, distance)
	..(user, distance)
	machine_examine_parts(src, user)

/obj/structure/loom/attackby(obj/item/W, mob/living/human/H)
	if (istype(W, /obj/item/machine_part) && machine_install_part(src, W, H))
		return
	..(W, H)

/obj/structure/loom/produce(obj/item/stack/W, mob/living/human/H, obj/item/stack/P)
	if (machine_work_refusal(src, H))
		return
	..(W, H, P)

/obj/structure/loom/finish_work()
	if (current_work)
		// The preview was sized before the wait. Check the stock before asking
		// the hand to release it; neither a save nor a normal finish can skip payment.
		var/material_changed = QDELETED(current_user) || QDELETED(current_material) || current_material.loc != current_user || current_material.amount * loom_yield(current_material) != current_work.amount
		if (material_changed || !current_user.transfer_held_item_to(current_material, src))
			if (!QDELETED(current_user))
				to_chat(current_user, SPAN_NOTICE(material_changed ? "The material for this weave changed. Start again with the remaining stock." : "You could not feed the material into the loom."))
			QDEL_NULL(current_work)
			current_material = null
			current_user = null
			work_time_amount = 0
			icon_state = "loom"
			return
		machine_wear(src)
	..()


// The press: its screw wears with every finished run. The bodies in
// production.dm and research_tree/ are untouched apart from the speed hooks.
/obj/structure/printingpress/examine(mob/user, distance = -1)
	. = ..(user, distance)
	machine_examine_parts(src, user)

/obj/structure/printingpress/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/machine_part) && machine_install_part(src, W, user))
		return
	if (map && map.book_research_enabled() && load_printing_ink(W, user))
		return
	return ..(W, user)

/obj/structure/printingpress/attack_hand(var/mob/living/human/H)
	if (copying)
		return ..(H)
	var/loaded = length(base) && length(copy)
	if (loaded && machine_work_refusal(src, H))
		return
	var/started = world.time
	. = ..(H)
	// A run that took its time and used up the blank stock was a print.
	if (loaded && !QDELETED(src) && !length(copy) && world.time - started >= 50)
		machine_wear(src)

// Generators: output follows the weakest part, and running wears the set slowly.
/obj/structure/civ_generator/examine(mob/user)
	..(user)
	machine_examine_parts(src, user)

/obj/structure/civ_generator/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/machine_part) && machine_install_part(src, W, user))
		return
	..(W, user)

/obj/structure/civ_generator/settle_generation()
	..()
	if (output_power > 0 && prob(MACHINE_RUNNING_WEAR_CHANCE))
		machine_wear(src, 100 / (MACHINE_RUNNING_WEAR_CHANCE * MACHINE_RUNNING_JOB_SECONDS))

/obj/structure/civ_generator/wind/rated_output()
	return round(..() * machine_performance(src), 0.1)

/obj/structure/civ_generator/waterwheel/rated_output()
	return round(..() * machine_performance(src), 0.1)

// --- Engines and oil pumps (docs/workshop-spares.md). The bodies are in
// engines/internal_combustion.dm, engines.dm and production.dm, which call
// these hooks.

// Running wears an engine's parts: on average one job each
// MACHINE_ENGINE_JOB_SECONDS running, so a standard bearing and springs last about 22 hours
// and the crankshaft and gears about 66.
#define MACHINE_ENGINE_JOB_SECONDS 200
/proc/machine_engine_running_wear(obj/structure/engine/internal/E)
	if (istype(E) && prob(MACHINE_RUNNING_WEAR_CHANCE))
		machine_wear(E, 100 / (MACHINE_RUNNING_WEAR_CHANCE * MACHINE_ENGINE_JOB_SECONDS))
#undef MACHINE_ENGINE_JOB_SECONDS

// TRUE when the engine must stop: a worn-out part. Says so to whoever is near.
/proc/machine_engine_worn_out(obj/structure/engine/internal/E)
	var/slot = machine_broken_slot(E)
	if (!slot)
		return FALSE
	var/list/slots = machine_slots(E)
	var/obj/item/machine_part/part = slots[slot][1]
	E.visible_message(SPAN_WARNING("\The [E] knocks and dies: its [initial(part.part_noun)] is worn out. Fit a new one."))
	return TRUE

/obj/structure/oilwell/examine(mob/user, distance = -1)
	. = ..()
	oilwell_field_examine(src, user) // land_oil_fields.dm
	machine_examine_parts(src, user)

// One pumping stroke of an oil well: TRUE when the batch may be pumped. A
// worn-out part stops the well; a failing one may jam and lose this batch.
/proc/machine_pump_batch_allowed(obj/structure/oilwell/W)
	if (machine_work_refusal(W, null))
		return FALSE
	machine_wear(W)
	return TRUE
