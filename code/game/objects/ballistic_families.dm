// Ballistic armour families (Val 2026-12-06, armour matchups plan). A piece's
// "gun" rating counts differently against each bullet kind (bullet_kinds.dm):
// - Soft (silk, resin cloth, flak, aramid): stops pistol rounds, shot and
//   fragments well; rifle rounds go through.
// - Hard (steel plate): fair against almost everything, heavy.
// - Ceramic (modern plates): best against rifle rounds, but each rifle or
//   heavy round it takes cracks it (four times the wear).
// Plate-family armour is hard metal by default. Pre-modern armour with no gun
// rating to speak of still turns some shot and fragments, from its melee tier.
// A round that soft or hard armour stops still bruises (backface trauma).
//
// A bullet checks the armour key "gun:<kind>" (gun_armor_key); every other
// reader of "gun" (examine bands, steel grades) is unchanged.

#define BALLISTIC_CRACK_WEAR 4
#define PREMODERN_SHOT_SHARE 0.4
#define PREMODERN_FRAGMENT_SHARE 0.5

/obj/item/clothing/var/ballistic_family = null
/obj/item/weapon/armorplates/var/ballistic_family = BALLISTIC_CERAMIC

/// How much a ballistic family's gun rating counts against one bullet kind.
/proc/ballistic_factor(family, kind)
	switch (family)
		if (BALLISTIC_SOFT)
			switch (kind)
				if (BULLET_BALL, BULLET_PISTOL)
					return 1.2
				if (BULLET_SHOT)
					return 1.4
				if (BULLET_INTERMEDIATE)
					return 0.6
				if (BULLET_RIFLE)
					return 0.4
				if (BULLET_HEAVY)
					return 0.2
				if (BULLET_FRAGMENT)
					return 1.5
		if (BALLISTIC_HARD)
			switch (kind)
				if (BULLET_BALL, BULLET_FRAGMENT)
					return 1.2
				if (BULLET_SHOT)
					return 1.4
				if (BULLET_PISTOL)
					return 1.1
				if (BULLET_INTERMEDIATE)
					return 0.9
				if (BULLET_RIFLE)
					return 0.8
				if (BULLET_HEAVY)
					return 0.4
		if (BALLISTIC_CERAMIC)
			switch (kind)
				if (BULLET_INTERMEDIATE, BULLET_RIFLE)
					return 1.15
				if (BULLET_HEAVY)
					return 0.6
				if (BULLET_FRAGMENT)
					return 0.8
	return 1

/// The armour key a bullet of this kind checks.
/proc/gun_armor_key(kind)
	return kind ? "gun:[kind]" : "gun"

/// The bullet kind inside a "gun:<kind>" key, or null for any other key.
/proc/gun_armor_kind(type)
	if (istext(type) && length(type) > 4 && copytext(type, 1, 5) == "gun:")
		return copytext(type, 5)
	return null

/// Backface trauma: the share of a stopped round's damage that still bruises.
/proc/ballistic_bruise_share(family)
	switch (family)
		if (BALLISTIC_SOFT)
			return 0.15
		if (BALLISTIC_HARD)
			return 0.08
		if (BALLISTIC_CERAMIC)
			return 0.04
	return 0

/// This piece's ballistic family: its own, or hard metal for plate armour.
/obj/item/clothing/proc/get_ballistic_family()
	if (ballistic_family)
		return ballistic_family
	if (armor_family == ARMOR_FAMILY_PLATE)
		return BALLISTIC_HARD
	return null

/// This piece's protection against a bullet of one kind.
/obj/item/clothing/proc/ballistic_armor_value(kind)
	var/base = armor_rating(armor, "gun")
	if (!isnum(base))
		base = 0
	var/family = get_ballistic_family()
	var/value = base
	if (family)
		value = round(base * ballistic_factor(family, kind), 1)
	else if (armor_family && armor_tier > 0 && !armor_underlayer)
		// Mail, lamellar, padding and leather turn some shot and fragments.
		if (kind == BULLET_SHOT)
			value = max(base, round(armor_tier * PREMODERN_SHOT_SHARE, 1))
		else if (kind == BULLET_FRAGMENT)
			value = max(base, round(armor_tier * PREMODERN_FRAGMENT_SHARE, 1))
	var/factor = crafted_armor_factor()
	if (factor != 1 && value > 0)
		value = round(value * factor, 1)
	return value

/// A loose ballistic plate's protection against one armour key.
/obj/item/weapon/armorplates/proc/plate_protection(type)
	var/kind = gun_armor_kind(type)
	if (kind)
		return round(protection * ballistic_factor(ballistic_family, kind), 1)
	if (type == "melee" || is_melee_hit_kind(type) || type == "arrow" || type == "gun")
		return protection
	return 0

/// The ballistic family of the strongest gun armour covering this organ, or null.
/mob/living/human/proc/zone_ballistic_family(obj/item/organ/external/organ, kind)
	if (!organ)
		return null
	var/best = 0
	var/best_family = null
	var/key = gun_armor_key(kind)
	for (var/obj/item/clothing/C in list(head, wear_mask, wear_suit, w_uniform, gloves, shoes))
		if (!(C.body_parts_covered & organ.body_part))
			continue
		var/list/pieces = list(C)
		for (var/obj/item/clothing/accessory/AC in C.accessories)
			if (AC.body_parts_covered & organ.body_part)
				pieces += AC
		for (var/obj/item/clothing/piece in pieces)
			var/value = piece.armor_value(key)
			if (value > best && piece.get_ballistic_family())
				best = value
				best_family = piece.get_ballistic_family()
		var/obj/item/clothing/accessory/armor/coldwar/plates/carrier = locate() in C.accessories
		if (carrier && (carrier.body_parts_covered & organ.body_part))
			for (var/obj/item/weapon/armorplates/plate in carrier.hold)
				if (plate.plate_protection(key) > best)
					best = plate.plate_protection(key)
					best_family = plate.ballistic_family
	return best_family

/// A ceramic plate that takes a rifle or heavy round cracks: more wear.
/mob/living/human/proc/ballistic_crack_wear(obj/item/projectile/P, def_zone, wear)
	var/kind = P.get_bullet_kind()
	if (wear <= 0 || (kind != BULLET_RIFLE && kind != BULLET_HEAVY))
		return wear
	if (zone_ballistic_family(get_organ(def_zone), kind) == BALLISTIC_CERAMIC)
		return wear * BALLISTIC_CRACK_WEAR
	return wear

/// A round the armour stopped still bruises the body behind it.
/mob/living/human/proc/ballistic_bruise(obj/item/projectile/P, def_zone, damage_in)
	if (!(damage_in > 0) || P.damage_type != BRUTE || P.check_armor != "gun")
		return FALSE
	var/obj/item/organ/external/organ = get_organ(def_zone)
	var/share = ballistic_bruise_share(zone_ballistic_family(organ, P.get_bullet_kind()))
	if (!organ || share <= 0)
		return FALSE
	apply_damage(round(damage_in * share, 0.1), BRUTE, def_zone, 0, used_weapon = P)
	to_chat(src, "<span class='warning'>The round slams into your armour and bruises your [organ.name].</span>")
	return TRUE

/// Examine: what a ballistic piece is good and bad against.
/obj/item/clothing/proc/ballistic_note()
	if (armor_rating(armor, "gun") <= 0)
		return null
	switch (get_ballistic_family())
		if (BALLISTIC_SOFT)
			return "Soft ballistic armour: best against pistol rounds, shot and fragments; rifle rounds go through."
		if (BALLISTIC_HARD)
			return "Steel ballistic armour: fair against every round, weaker against rifles and heavy rounds."
		if (BALLISTIC_CERAMIC)
			return "Ceramic ballistic armour: best against rifle rounds, but it cracks when it takes them."
	return null

// Families. Fantasy and science-fiction gear keeps its single rating.
/obj/item/clothing/head/helmet/modern
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/head/helmet/modern/stahlhelm
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/modern/ushelmet
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/modern/vchelmet
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/modern/ssh_68
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/modern/chi_korea_helmet
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/modern/sovietfacehelmet
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/ww
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/ww2
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/korean
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/head/helmet/kevlarhelmet
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/head/helmet/swat
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/head/helmet/swat_new
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/head/helmet/ft1
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/suit/armor/scrap
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/suit/armor/zgz1
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/suit/swat_new
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/suit/police
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/suit/storage/jacket/police/black
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/accessory/armor/coldwar
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/accessory/armor/coldwar/plates
	ballistic_family = BALLISTIC_CERAMIC
/// The 6B5 carries steel and titanium plates.
/obj/item/clothing/accessory/armor/coldwar/plates/b5
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/accessory/armor/nomads
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/accessory/armor/nomads/pcarriertan
	ballistic_family = BALLISTIC_CERAMIC
/obj/item/clothing/accessory/armor/nomads/pcarrierblack
	ballistic_family = BALLISTIC_CERAMIC
/obj/item/clothing/accessory/armor/nomads/thickcarrier
	ballistic_family = BALLISTIC_CERAMIC
/// WWI and WWII steel plates, the Dayfield and its heavy pattern.
/obj/item/clothing/accessory/armor/modern
	ballistic_family = BALLISTIC_HARD
/obj/item/clothing/accessory/armor/modern/resin_shield
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/accessory/armor/legguards
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/accessory/armor/armguards
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/accessory/armor/knee_protections
	ballistic_family = BALLISTIC_SOFT
/obj/item/clothing/accessory/armor/elbow_protections
	ballistic_family = BALLISTIC_SOFT

#undef BALLISTIC_CRACK_WEAR
#undef PREMODERN_SHOT_SHARE
#undef PREMODERN_FRAGMENT_SHARE
