// Crafting quality (Val 2026-12-06): who makes a thing matters.
//
// Every crafted item carries:
// - crafting_quality: its overall quality. Hand weapons scale their damage by
//   it (material_weapons.dm); fine steel, the quench tub, case-hardening and
//   clay-hardening raise it. Armour scales its protection by it, a little.
// - maker_quality: the skill factor of whoever made or assembled it. Wear is
//   divided by it (apply_wear), so good work lasts longer, and hardening steps
//   that set quality to a fixed level multiply by it, so a skilled smith's
//   quenched blade still beats a novice's.
// - crafted_by: the maker's character name, shown on examine.
// - masterwork: TRUE when a top crafter's roll came out exceptional.
//
// A part (tool head, handle, lame, gear) keeps its own quality. When parts
// are assembled, the result averages the parts' maker quality and the
// assembler's skill nudges it up or down by half as much as making it would.
// All four are plain numbers and text, so world saves and region travel
// carry them.

#define CRAFT_SKILL_MIN 0.5 // effective crafting coefficient floor for quality
#define CRAFT_SKILL_MAX 2.5 // and ceiling
#define CRAFT_SPREAD 5 // +/- percent random spread on a maker's roll
#define CRAFT_MASTERWORK_FROM 1.75 // coefficient a masterwork becomes possible at
#define CRAFT_MASTERWORK_BONUS 0.1 // added to a masterwork roll
#define CRAFT_ASSEMBLY_SHARE 0.5 // an assembler's skill counts half as much as a maker's
#define CRAFT_WEAR_WEIGHT 2 // maker quality 1.1 wears 1 / 1.2 as fast
#define CRAFT_ARMOR_WEIGHT 0.5 // share of quality above or below 1 armour protection follows
#define CRAFT_ARMOR_SWING 0.1 // at most +/- 10% protection from quality

/obj/item/var/crafting_quality = 1
/obj/item/var/maker_quality = 1
/obj/item/var/crafted_by = null
/obj/item/var/masterwork = FALSE

/// The crafting coefficient that quality uses for H, clamped. 1 for anyone who is not a human.
/proc/crafting_skill_coeff(mob/living/human/H)
	if (!istype(H))
		return 1
	var/coeff = H.getStatCoeff("crafting")
	if (!isnum(coeff) || coeff <= 0)
		return 1
	return clamp(coeff, CRAFT_SKILL_MIN, CRAFT_SKILL_MAX)

/// H's average quality factor without the random spread: 0.95 at the floor,
/// 1.0 for an ordinary crafter, 1.15 at the ceiling. Also used where a fit
/// must not be random (machine parts fitted by hand).
/proc/crafting_skill_factor(mob/living/human/H)
	return round(0.9 + 0.1 * crafting_skill_coeff(H), 0.001)

/// One maker's roll for H: list(factor, masterwork). The factor is the
/// skill factor with a small random spread; a top crafter sometimes makes a
/// masterwork, which adds CRAFT_MASTERWORK_BONUS.
/proc/crafting_skill_roll(mob/living/human/H)
	var/coeff = crafting_skill_coeff(H)
	var/factor = crafting_skill_factor(H) + rand(-CRAFT_SPREAD, CRAFT_SPREAD) / 100
	var/master = FALSE
	if (coeff >= CRAFT_MASTERWORK_FROM && prob(round((coeff - 1.5) * 20)))
		master = TRUE
		factor += CRAFT_MASTERWORK_BONUS
	if (istype(H))
		factor += H.divine_craft_bonus() // divine_domains.dm
	return list(round(factor, 0.01), master)

/// TRUE when I should take a maker's quality: a single crafted item, not a stack.
/proc/crafting_quality_applies(obj/item/I)
	return istype(I) && !QDELETED(I) && !istype(I, /obj/item/stack)

/// Stamps a freshly made item I with H's skill: rolls a maker factor,
/// multiplies the item's quality by it and records the maker. Returns the factor.
/proc/apply_maker_quality(mob/living/human/H, obj/item/I)
	if (!crafting_quality_applies(I) || !istype(H))
		return 1
	var/list/roll = crafting_skill_roll(H)
	I.set_crafted_quality(roll[1], roll[2], H.real_name)
	return roll[1]

/// Stamps an item I that H assembled from parts. Its maker quality is the
/// average of the parts' maker quality, nudged by H's skill at half strength;
/// its overall quality (already set from the parts, as fit_tool_components
/// does) is nudged the same way. Returns the assembler's factor.
/proc/apply_assembly_quality(mob/living/human/H, obj/item/I, list/parts)
	var/list/qualities = list()
	var/any_master = FALSE
	for (var/obj/item/P in parts)
		qualities += P.maker_quality
		if (P.masterwork)
			any_master = TRUE
	return apply_assembly_quality_values(H, I, qualities, any_master)

/// apply_assembly_quality from the parts' maker qualities as numbers, for
/// parts already used up (craft_needs_pay records them).
/proc/apply_assembly_quality_values(mob/living/human/H, obj/item/I, list/qualities, any_master = FALSE)
	if (!crafting_quality_applies(I) || !istype(H))
		return 1
	var/list/roll = crafting_skill_roll(H)
	var/assembler = round(1 + (roll[1] - 1) * CRAFT_ASSEMBLY_SHARE, 0.01)
	var/total = 0
	for (var/q in qualities)
		total += isnum(q) ? q : 1
	var/base = length(qualities) ? total / length(qualities) : 1
	I.maker_quality = 1
	I.set_crafted_quality(round(base * assembler, 0.01), roll[2] || any_master, H.real_name, assembler)
	return assembler

/// Hand crafting: an item built from armour parts (armor_part_record() in
/// parts) is an assembly of them; anything else takes a maker's roll.
/proc/apply_crafted_quality(mob/living/human/H, obj/item/I, list/parts)
	var/list/qualities = list()
	var/any_master = FALSE
	for (var/list/record in parts)
		if (record.len >= 3 && ispath(record[1], /obj/item/armor_part))
			qualities += record[2]
			if (record[3])
				any_master = TRUE
	if (qualities.len)
		return apply_assembly_quality_values(H, I, qualities, any_master)
	return apply_maker_quality(H, I)

/// Records the maker on this item. factor becomes its maker quality; its
/// overall quality is multiplied by quality_factor (factor when not given).
/obj/item/proc/set_crafted_quality(factor, is_masterwork, maker_name, quality_factor = null)
	maker_quality = clamp(factor, 0.5, 2)
	crafting_quality = clamp(crafting_quality * (isnull(quality_factor) ? factor : quality_factor), 0.5, 2)
	masterwork = is_masterwork ? TRUE : FALSE
	if (maker_name)
		crafted_by = copytext("[maker_name]", 1, 64)
	crafted_quality_changed()

/// Hook: refresh whatever the item derives from crafting_quality.
/obj/item/proc/crafted_quality_changed()
	return

/obj/item/weapon/material/crafted_quality_changed()
	if (material)
		update_force()

/// Wear amount after the maker's quality: good work wears more slowly.
/obj/item/proc/crafted_wear(amount)
	if (maker_quality == 1 || !isnum(maker_quality) || amount <= 0)
		return amount
	return amount / max(0.25, 1 + (maker_quality - 1) * CRAFT_WEAR_WEIGHT)

/// Factor on armour protection from this piece's quality: 0.9 to 1.1.
/obj/item/clothing/proc/crafted_armor_factor()
	if (crafting_quality == 1 || !isnum(crafting_quality))
		return 1
	return 1 + clamp((crafting_quality - 1) * CRAFT_ARMOR_WEIGHT, -CRAFT_ARMOR_SWING, CRAFT_ARMOR_SWING)

/// The quality band players read on examine.
/proc/crafting_quality_band(quality, is_masterwork = FALSE)
	if (is_masterwork)
		return "Masterwork"
	if (quality <= 0.85)
		return "Very Crude"
	if (quality <= 0.95)
		return "Below Average"
	if (quality <= 1.15)
		return "Decent"
	return "Excellent"

/// Examine line for crafted work: quality band (hand weapons print their
/// own) and the maker.
/obj/item/proc/crafted_examine(mob/user)
	if (!crafted_by)
		return
	if (istype(src, /obj/item/weapon/material))
		to_chat(user, masterwork ? "<b>A masterwork</b>, made by [crafted_by]." : "Made by [crafted_by].")
		return
	to_chat(user, "<b>Quality:</b> [crafting_quality_band(crafting_quality, masterwork)], made by [crafted_by].")

#undef CRAFT_SKILL_MIN
#undef CRAFT_SKILL_MAX
#undef CRAFT_SPREAD
#undef CRAFT_MASTERWORK_FROM
#undef CRAFT_MASTERWORK_BONUS
#undef CRAFT_ASSEMBLY_SHARE
#undef CRAFT_WEAR_WEIGHT
#undef CRAFT_ARMOR_WEIGHT
#undef CRAFT_ARMOR_SWING
