// What an agent character (docs/agent-control.md) learns of clothes, armor and carrying gear, for tools/agent-control/gear.py:
// gear_sheet tells what a kind of garment, bag or holder does when worn, as its look, its description and the wiki tell a
// player; the row of a garment tells its dirt, its fleas and what hangs from it; self.dress tells how the weather feels.

#define AGENT_GEAR_TYPES 64 // kinds told in one answer

/// Agent action: what each of the named kinds of clothing, armor, bag and holder does when worn. Changes nothing: one of each kind is made nowhere, read and deleted.
/datum/agent_control/proc/act_gear_sheet(datum/agent_identity/A, list/req)
	var/list/wanted = req["types"]
	if (!islist(wanted) || !wanted.len || wanted.len > AGENT_GEAR_TYPES)
		agent_fail("bad_args", "types must list 1 to [AGENT_GEAR_TYPES] type paths")
	audit_read(A, "gear_sheet", "[wanted.len] kind(s)")
	var/list/sheet = list()
	for (var/name in wanted)
		var/kind = text2path("[name]")
		if (ispath(kind, /obj/item/clothing) || ispath(kind, /obj/item/weapon/storage))
			sheet["[kind]"] = agent_gear_row(kind)
	return list("sheet" = sheet)

#undef AGENT_GEAR_TYPES

/// Returns the names in table whose bits are in flags.
/proc/agent_flag_names(list/table, flags)
	. = list()
	for (var/name in table)
		if (flags & table[name])
			. += name

/// Returns the names of the body parts in flags.
/proc/agent_body_part_names(flags)
	return agent_flag_names(list("head" = HEAD, "face" = FACE, "eyes" = EYES, "chest" = UPPER_TORSO, "groin" = LOWER_TORSO, "legs" = LEGS, "feet" = FEET, "arms" = ARMS, "hands" = HANDS), flags)

/// Returns what a garment, bag or holder of this kind does when worn.
/proc/agent_gear_row(kind)
	var/obj/item/I = new kind(null)
	// The slots by the names the equip action takes.
	var/list/slots = agent_flag_names(list("suit" = SLOT_OCLOTHING, "uniform" = SLOT_ICLOTHING, "gloves" = SLOT_GLOVES, "eyes" = SLOT_EYES, "l_ear" = SLOT_EARS, "mask" = SLOT_MASK, "head" = SLOT_HEAD, "shoes" = SLOT_FEET, "id" = SLOT_ID, "belt" = SLOT_BELT, "back" = SLOT_BACK, "shoulder" = SLOT_SHOULDER), I.slot_flags)
	var/list/row = list("name" = I.name, "slots" = slots, "size" = I.get_storage_cost() + 0)
	var/slowdown = I.slowdown
	if (istype(I, /obj/item/weapon/storage/backpack))
		var/obj/item/weapon/storage/backpack/B = I
		slowdown += B.carry_slowdown
	else if (istype(I, /obj/item/clothing/shoes))
		var/obj/item/clothing/shoes/S = I
		slowdown += S.offsnow_slowdown + S.land_slowdown // on bare ground, where most walking is done
	if (slowdown)
		row["slow"] = slowdown
	var/obj/item/weapon/storage/hold = agent_gear_hold(I)
	if (hold)
		row["holds"] = list("places" = hold.storage_slots, "size" = hold.max_w_class, "space" = hold.max_storage_space)
		if (hold.can_hold.len)
			var/list/only = list()
			for (var/taken in hold.can_hold)
				only += "[taken]"
			row["holds"]["only"] = only
	if (istype(I, /obj/item/clothing))
		agent_clothing_facts(I, row)
	qdel(I)
	return row

/// Adds to row what clothing C keeps off its wearer and what can hang from it.
/proc/agent_clothing_facts(obj/item/clothing/C, list/row)
	row["covers"] = agent_body_part_names(C.body_parts_covered)
	if (C.min_cold_protection_temperature)
		row["warms"] = agent_body_part_names(C.get_cold_coverage())
		row["warm_to"] = round(C.min_cold_protection_temperature - 273.15) // degrees C: colder air goes through
	var/list/armor = list()
	for (var/kind in list("melee", "arrow", "gun"))
		var/value = C.armor_value(kind)
		if (value)
			armor[kind] = value
	if (armor.len)
		row["armor"] = armor
	// Percent of the wind, the sun and the rain it keeps off.
	var/list/weather = list("wind" = C.wind_resist, "sun" = C.sun_shade, "rain" = C.get_rain_resist())
	for (var/kind in weather)
		if (weather[kind])
			row[kind] = weather[kind]
	row["health"] = C.health
	if (C.ripable && C.secondary_action)
		row["patched"] = 1 // rags and cloth mend it
	if (C.restricts_view)
		row["narrow"] = C.restricts_view
	if (C.cape_wearable)
		row["cape"] = 1
	if (istype(C, /obj/item/clothing/suit/storage/coat))
		row["coat"] = 1 // too warm to wear indoors
	if (LAZYLEN(C.valid_accessory_slots))
		row["takes"] = C.valid_accessory_slots.Copy()
	if (LAZYLEN(C.restricted_accessory_slots))
		row["takes_one"] = C.restricted_accessory_slots.Copy()
	if (istype(C, /obj/item/clothing/accessory))
		var/obj/item/clothing/accessory/hung = C
		row["hangs"] = hung.slot

/// Returns the storage that things go into when I is a bag, a coat with pockets or a pouch, harness, sheath or loop, or null.
/proc/agent_gear_hold(obj/item/I)
	if (istype(I, /obj/item/weapon/storage))
		return I
	if (istype(I, /obj/item/clothing/accessory/storage))
		var/obj/item/clothing/accessory/storage/holder = I
		return holder.hold
	if (istype(I, /obj/item/clothing/suit/storage))
		var/obj/item/clothing/suit/storage/coat = I
		return coat.pockets
	return null

/// Returns the bags H wears or holds, then what hangs from H's clothes, belt and shoes and holds things, each with its name: H reaches into each with a click.
/proc/agent_worn_holds(mob/living/human/H)
	. = list()
	for (var/obj/item/weapon/storage/bag in H.get_equipped_items())
		.[bag] = bag.name
	for (var/obj/item/holder in H.worn_tool_holders() + list(H.wear_suit))
		var/obj/item/weapon/storage/hold = agent_gear_hold(holder)
		if (hold && !(hold in .))
			.[hold] = holder.name

// The dirt, the fleas and what hangs from a garment, as examining it tells them.
/obj/item/clothing/agent_work_row()
	var/list/row = list()
	if (dirtyness >= 1)
		row["dirt"] = round(min(dirtyness, 100))
	if (fleas)
		row["fleas"] = 1
	if (accessories.len)
		var/list/names = list()
		for (var/obj/item/clothing/accessory/A in accessories)
			names += A.name
		row["hung"] = names
	return row.len ? row : null

/obj/item/clothing/accessory/storage/agent_work_row()
	var/list/row = ..() || list()
	if (hold)
		var/list/left = hold.agent_work_row()
		row["room"] = left["room"]
		row["places"] = max(0, slots - hold.contents.len)
	return row

/// Returns the row of a thing somebody wears: what a look at it tells, and what hangs from it with the things in there.
/proc/agent_worn_row(obj/item/I)
	var/list/row = agent_item_detail(I)[1]
	row["ref"] = agent_ref(I)
	var/obj/item/clothing/C = I
	if (!istype(C) || !C.accessories.len)
		return row
	var/list/hung = list()
	for (var/obj/item/clothing/accessory/A in C.accessories)
		var/list/detail = agent_worn_row(A)
		detail["slot"] = A.slot
		var/obj/item/clothing/accessory/worn_cape/over = A
		if (istype(over) && over.get_cape())
			detail["type"] = "[over.get_cape().type]" // told as the cape it is, not as what fastens it
		var/obj/item/weapon/storage/hold = agent_gear_hold(A)
		if (hold)
			detail["contents"] = agent_container_contents(hold)
		hung += list(detail)
	row["accessories"] = hung
	return row

/// Returns how the weather feels to H and whether H's clothes suit it, as the Context Display and the mood tell a player.
/proc/agent_dress_row(mob/living/human/H)
	var/feel = H.outside_temperature_c(get_turf(H))
	var/celsius = round(isnum(feel) ? feel : get_temp(H))
	var/list/row = list("feel" = context_travel_feel(celsius), "skin" = lowertext(H.get_wetness_description()), "suits" = H.mood_dressed_for_weather() ? 1 : 0)
	for (var/obj/item/weapon/thermometer/glass in H.get_contents())
		if (!istype(glass, /obj/item/weapon/thermometer/empty))
			row["degrees"] = celsius
			break
	if (H.has_fleas)
		row["fleas"] = 1
	return row
