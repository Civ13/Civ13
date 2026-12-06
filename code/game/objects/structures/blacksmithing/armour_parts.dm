// Armour parts (Val 2026-12-06, docs/armour-parts.md). Lamellar and scale
// armour is many small plates (lames) laced together, so it is made that way:
// - Leather lames: hardened leather cut by hand (a knife and water to soak
//   and harden it). Leather samurai armour and helmets are laced from them.
// - Bronze, iron and steel lames: forged at the anvil ("armour parts").
//   Every metal lamellar and scale suit, kote and tsuranuki is laced from
//   them on a leather backing.
// Lacing is sinew, rope or crude twine (the "lacing" craft need), done by
// hand anywhere. A metal suit takes its tier from the weakest lames laced
// into it, so iron lames make iron lamellar and steel lames steel. Each set
// of lames keeps its maker's quality (crafting_quality.dm), and the suit
// laced from them is an assembly of those parts.

/obj/item/armor_part
	icon = 'icons/obj/materials.dmi'
	w_class = ITEM_SIZE_NORMAL
	/// The armour tier (code/__defines/damage.dm) a piece laced from this part reaches.
	var/part_tier = 0

/obj/item/armor_part/lames
	name = "set of lames"
	desc = "A set of small armour plates, punched for lacing."

/obj/item/armor_part/lames/leather
	name = "set of leather lames"
	desc = "Small plates of leather soaked, shaped and dried hard, punched for lacing. Lace them into leather lamellar."
	icon_state = "sheet-leather_2"
	part_tier = ARMOR_TIER_LACED
	flammable = TRUE

/// Metal lames: any of these pays for a metal lamellar or scale suit.
/obj/item/armor_part/lames/metal
	name = "set of metal lames"
	w_class = ITEM_SIZE_NORMAL

/obj/item/armor_part/lames/metal/bronze
	name = "set of bronze lames"
	desc = "Small bronze plates, punched for lacing. Lace them onto a leather backing as lamellar or scale."
	icon_state = "sheet-bronze_2"
	part_tier = ARMOR_TIER_BRONZE

/obj/item/armor_part/lames/metal/iron
	name = "set of iron lames"
	desc = "Small iron plates, punched for lacing. Lace them onto a leather backing as lamellar or scale."
	icon_state = "sheet-iron_2"
	part_tier = ARMOR_TIER_IRON

/obj/item/armor_part/lames/metal/steel
	name = "set of steel lames"
	desc = "Small steel plates, punched for lacing. Lace them onto a leather backing as lamellar or scale."
	icon_state = "sheet-plasteel_2"
	part_tier = ARMOR_TIER_STEEL

/// What craft_needs_pay records of a part it uses up: list(type, maker quality, masterwork).
/proc/armor_part_record(obj/item/armor_part/P)
	return list(P.type, P.maker_quality, P.masterwork ? 1 : 0)

/// The tier of the weakest lames among parts (armor_part_record() lists), or 0.
/proc/armour_parts_tier(list/parts)
	var/tier = 0
	for (var/list/record in parts)
		if (record.len < 1 || !ispath(record[1], /obj/item/armor_part/lames))
			continue
		var/obj/item/armor_part/lames/L = record[1]
		var/part_tier = initial(L.part_tier)
		if (part_tier > 0 && (!tier || part_tier < tier))
			tier = part_tier
	return tier

/// A lamellar piece laced by hand takes its tier from its lames.
/proc/armour_parts_crafted(obj/item/clothing/C, list/parts)
	if (!istype(C) || C.armor_family != ARMOR_FAMILY_LAMELLAR)
		return FALSE
	var/tier = armour_parts_tier(parts)
	if (!tier)
		return FALSE
	C.armor_tier = tier
	return TRUE
