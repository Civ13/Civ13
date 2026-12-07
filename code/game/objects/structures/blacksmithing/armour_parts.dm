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
//
// Mail is the same idea with rings: bundles of iron or steel mail rings and a
// set of rivets, forged at the anvil, are riveted shut by hand with a hammer.
// A mail piece takes its tier from the weakest rings in it. Rivets are a
// shared part, so later riveted armour (coat of plates, brigandine) uses them.

/obj/item/armor_part
	icon = 'icons/obj/armour_parts.dmi'
	w_class = ITEM_SIZE_NORMAL
	/// The armour tier (code/__defines/damage.dm) a piece laced from this part reaches.
	var/part_tier = 0

/obj/item/armor_part/lames
	name = "set of lames"
	desc = "A set of small armour plates, punched for lacing."

/obj/item/armor_part/lames/leather
	name = "set of leather lames"
	desc = "Small plates of leather soaked, shaped and dried hard, punched for lacing. Lace them into leather lamellar."
	icon_state = "lames_leather"
	part_tier = ARMOR_TIER_LACED
	flammable = TRUE

/// Metal lames: any of these pays for a metal lamellar or scale suit.
/obj/item/armor_part/lames/metal
	name = "set of metal lames"
	w_class = ITEM_SIZE_NORMAL

/obj/item/armor_part/lames/metal/bronze
	name = "set of bronze lames"
	desc = "Small bronze plates, punched for lacing. Lace them onto a leather backing as lamellar or scale."
	icon_state = "lames_bronze"
	part_tier = ARMOR_TIER_BRONZE

/obj/item/armor_part/lames/metal/iron
	name = "set of iron lames"
	desc = "Small iron plates, punched for lacing. Lace them onto a leather backing as lamellar or scale."
	icon_state = "lames_iron"
	part_tier = ARMOR_TIER_IRON

/obj/item/armor_part/lames/metal/steel
	name = "set of steel lames"
	desc = "Small steel plates, punched for lacing. Lace them onto a leather backing as lamellar or scale."
	icon_state = "lames_steel"
	part_tier = ARMOR_TIER_STEEL

/// Mail rings: drawn wire cut into rings, ready to be linked and riveted.
/obj/item/armor_part/rings
	name = "bundle of mail rings"
	desc = "Open wire rings, flattened at the ends for rivets. Rivet them into mail with a hammer."
	icon_state = "rings_iron"

/obj/item/armor_part/rings/iron
	name = "bundle of iron mail rings"
	icon_state = "rings_iron"
	part_tier = ARMOR_TIER_IRON

/obj/item/armor_part/rings/steel
	name = "bundle of steel mail rings"
	icon_state = "rings_steel"
	part_tier = ARMOR_TIER_STEEL

/// Rivets close mail rings and fix plates to a backing. Any metal does.
/obj/item/armor_part/rivets
	name = "set of rivets"
	desc = "A handful of small soft rivets for mail rings and armour plates."
	icon_state = "rivets_iron"
	w_class = ITEM_SIZE_SMALL

/obj/item/armor_part/rivets/bronze
	name = "set of bronze rivets"
	icon_state = "rivets_bronze"

/obj/item/armor_part/rivets/iron
	name = "set of iron rivets"
	icon_state = "rivets_iron"

/obj/item/armor_part/rivets/steel
	name = "set of steel rivets"
	icon_state = "rivets_steel"

/// What craft_needs_pay records of a part it uses up: list(type, maker quality, masterwork).
/proc/armor_part_record(obj/item/armor_part/P)
	return list(P.type, P.maker_quality, P.masterwork ? 1 : 0)

/// The tier of the weakest part of kind (lames or rings) among parts (armor_part_record() lists), or 0.
/proc/armour_parts_tier(list/parts, kind = /obj/item/armor_part/lames)
	var/tier = 0
	for (var/list/record in parts)
		if (record.len < 1 || !ispath(record[1], kind))
			continue
		var/obj/item/armor_part/L = record[1]
		var/part_tier = initial(L.part_tier)
		if (part_tier > 0 && (!tier || part_tier < tier))
			tier = part_tier
	return tier

/// A lamellar or riveted plate piece takes its tier from its lames, a mail piece from its rings.
/proc/armour_parts_crafted(obj/item/clothing/C, list/parts)
	if (!istype(C))
		return FALSE
	var/kind
	switch (C.armor_family)
		if (ARMOR_FAMILY_LAMELLAR, ARMOR_FAMILY_PLATE)
			kind = /obj/item/armor_part/lames
		if (ARMOR_FAMILY_MAIL)
			kind = /obj/item/armor_part/rings
		else
			return FALSE
	var/tier = armour_parts_tier(parts, kind)
	if (!tier)
		return FALSE
	C.armor_tier = tier
	return TRUE

// Assembled designs (armour variety PR 3). Each is made by hand from parts:
// - Gambeson: quilted cloth over stuffing (wool, cotton or flax tow). Padded.
// - Coat of plates: lames riveted inside a leather coat. Plate, takes the
//   lames' tier (iron lames make iron, steel lames steel).
// - Brigandine: many small lames riveted inside a cloth cover, lighter than
//   plate for the cover it gives. Plate, takes the lames' tier.

/obj/item/clothing/suit/armor/gambeson
	name = "gambeson"
	desc = "A thick quilted jacket stuffed with wool or tow. Good against blunt blows and arrows, poor against a point."
	icon = 'icons/obj/clothing/crafted_armour.dmi'
	icon_state = "gambeson"
	item_state = "chainmail"
	item_icons = list(slot_wear_suit_str = 'icons/mob/crafted_armour.dmi')
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|ARMS
	armor = list(melee = 40, arrow = 35, gun = FALSE, energy = 10, bomb = 25, bio = 10, rad = FALSE)
	armor_family = ARMOR_FAMILY_PADDED
	armor_tier = ARMOR_TIER_LACED
	value = 20
	slowdown = 0.25
	health = 35
	flammable = TRUE
	flags = FALSE

/obj/item/clothing/suit/armor/coat_of_plates
	name = "coat of plates"
	desc = "Iron plates riveted inside a leather coat. Plate armour for the torso, cheaper than a breastplate."
	icon = 'icons/obj/clothing/crafted_armour.dmi'
	icon_state = "coat_of_plates"
	item_state = "chainmail"
	item_icons = list(slot_wear_suit_str = 'icons/mob/crafted_armour.dmi')
	body_parts_covered = UPPER_TORSO|LOWER_TORSO
	armor = list(melee = 65, arrow = 70, gun = 8, energy = 15, bomb = 45, bio = 20, rad = FALSE)
	armor_family = ARMOR_FAMILY_PLATE
	armor_tier = ARMOR_TIER_IRON
	value = 40
	slowdown = 0.9
	health = 55

/obj/item/clothing/suit/armor/brigandine
	name = "brigandine"
	desc = "Many small plates riveted inside a fabric cover. Plate armour for the torso that moves with you."
	icon = 'icons/obj/clothing/crafted_armour.dmi'
	icon_state = "brigandine"
	item_state = "chainmail"
	item_icons = list(slot_wear_suit_str = 'icons/mob/crafted_armour.dmi')
	body_parts_covered = UPPER_TORSO|LOWER_TORSO
	armor = list(melee = 75, arrow = 80, gun = 10, energy = 15, bomb = 50, bio = 20, rad = FALSE)
	armor_family = ARMOR_FAMILY_PLATE
	armor_tier = ARMOR_TIER_STEEL
	value = 50
	slowdown = 1.0
	health = 60

// Re-lacing: a worn lamellar or scale suit is re-laced by hand with one
// binding (sinew, rope or twine), winning back part of its condition. Lacing
// cannot mend broken plates, so it stops at three quarters of the suit's
// condition; the armourer's bench rebuilds the rest with metal or leather.
#define RELACE_CAP 0.75
#define RELACE_SHARE 0.3
#define RELACE_TIME 50

/obj/item/clothing/proc/relace_limit()
	return maxhealth * RELACE_CAP

/// How much condition one lacing gives back, scaled by the lacer's skill.
/obj/item/clothing/proc/relace_gain(mob/living/human/H)
	if (maxhealth <= 0)
		return 0
	return max(0, min(relace_limit(), health + maxhealth * RELACE_SHARE * crafting_skill_factor(H)) - health)

/// TRUE when this suit is laced armour and binding I can re-lace it now.
/obj/item/clothing/proc/can_relace(obj/item/I)
	return armor_family == ARMOR_FAMILY_LAMELLAR && is_tool_binding(I) && maxhealth > 0 && health < relace_limit()

/// Pays one binding and restores condition; no sleeps.
/obj/item/clothing/proc/commit_relace(obj/item/stack/S, mob/living/human/H)
	if (!can_relace(S))
		return 0
	var/gain = relace_gain(H)
	if (gain <= 0 || !S.use(1))
		return 0
	health = min(health + gain, maxhealth)
	return gain

/// Called from /obj/item/clothing/attackby. TRUE when the click was a re-lacing attempt.
/obj/item/clothing/proc/try_relace(obj/item/I, mob/user)
	if (armor_family != ARMOR_FAMILY_LAMELLAR || !is_tool_binding(I))
		return FALSE
	if (maxhealth <= 0 || health >= relace_limit())
		to_chat(user, SPAN_NOTICE("The lacing of [src] is sound. Worn plates need an armourer's bench."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You start re-lacing [src] with [I]."))
	if (!do_after(user, RELACE_TIME, src))
		return TRUE
	if (QDELETED(src) || QDELETED(I) || get_dist(user, src) > 1)
		return TRUE
	if (commit_relace(I, user))
		to_chat(user, SPAN_NOTICE("You re-lace [src]. Condition [round(health)]/[round(maxhealth)]."))
	return TRUE

#undef RELACE_CAP
#undef RELACE_SHARE
#undef RELACE_TIME
