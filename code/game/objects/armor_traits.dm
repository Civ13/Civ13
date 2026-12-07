// Design traits (Val 2026-12-06, armour matchups plan). Families stay the main
// rule; a design may add one small strength paired with a matching weakness
// (at most +-10%), so no design simply wins. Applied to the family value
// before the cap (armor_families.dm). Examine names the trait in words.

/// The trait multiplier this design applies to one kind of hit.
/obj/item/clothing/proc/armor_trait_factor(kind)
	return 1

/// Examine text for this design's trait, or null.
/obj/item/clothing/proc/armor_trait_text()
	return null

/// Overlapping scales shed arrows but lift to a point driven upward.
/obj/item/clothing/suit/armor/ancient/scaled/armor_trait_factor(kind)
	switch (kind)
		if ("arrow")
			return 1.1
		if (HIT_PIERCE)
			return 0.9
	return 1
/obj/item/clothing/suit/armor/ancient/scaled/armor_trait_text()
	return "Scale: sheds arrows a little better, but a thrust can lift the scales."
/obj/item/clothing/suit/armor/ancient/scale/armor_trait_factor(kind)
	switch (kind)
		if ("arrow")
			return 1.1
		if (HIT_PIERCE)
			return 0.9
	return 1
/obj/item/clothing/suit/armor/ancient/scale/armor_trait_text()
	return "Scale: sheds arrows a little better, but a thrust can lift the scales."

/// Laced lamellar spreads a blow through its laces, but the laces can be cut.
/obj/item/clothing/suit/armor/samurai/armor_trait_factor(kind)
	switch (kind)
		if (HIT_BLUNT)
			return 1.1
		if (HIT_CUT)
			return 0.95
	return 1
/obj/item/clothing/suit/armor/samurai/armor_trait_text()
	return "Laced lamellar: the lacing spreads blunt blows, but a cut can sever it."
/obj/item/clothing/suit/armor/medieval/varangian/armor_trait_factor(kind)
	switch (kind)
		if (HIT_BLUNT)
			return 1.1
		if (HIT_CUT)
			return 0.95
	return 1
/obj/item/clothing/suit/armor/medieval/varangian/armor_trait_text()
	return "Laced lamellar: the lacing spreads blunt blows, but a cut can sever it."
/obj/item/clothing/suit/armor/ancient/bronze_lamellar/armor_trait_factor(kind)
	switch (kind)
		if (HIT_BLUNT)
			return 1.1
		if (HIT_CUT)
			return 0.95
	return 1
/obj/item/clothing/suit/armor/ancient/bronze_lamellar/armor_trait_text()
	return "Laced lamellar: the lacing spreads blunt blows, but a cut can sever it."

/// Heavy riveted mail resists a point bursting the rings.
/obj/item/clothing/suit/armor/medieval/hauberk/armor_trait_factor(kind)
	return kind == HIT_PIERCE ? 1.1 : 1
/obj/item/clothing/suit/armor/medieval/hauberk/armor_trait_text()
	return "Heavy riveted mail: resists a point bursting the rings."
/obj/item/clothing/suit/armor/medieval/emirate/armor_trait_factor(kind)
	return kind == HIT_PIERCE ? 1.1 : 1
/obj/item/clothing/suit/armor/medieval/emirate/armor_trait_text()
	return "Heavy riveted mail: resists a point bursting the rings."

/// Thick quilting soaks blows and arrows.
/obj/item/clothing/suit/armor/gambeson/armor_trait_factor(kind)
	return (kind == HIT_BLUNT || kind == "arrow") ? 1.1 : 1
/obj/item/clothing/suit/armor/gambeson/armor_trait_text()
	return "Thick quilting: soaks blunt blows and arrows a little better."

/// Small plates flex under a heavy blow.
/obj/item/clothing/suit/armor/brigandine/armor_trait_factor(kind)
	return kind == HIT_BLUNT ? 0.9 : 1
/obj/item/clothing/suit/armor/brigandine/armor_trait_text()
	return "Brigandine: light for plate, but its small plates give a little under heavy blows."

/// The samurai lord's armour is plate, not laced lamellar: no lacing trait.
/obj/item/clothing/suit/armor/samurai/lord/armor_trait_factor(kind)
	return 1
/obj/item/clothing/suit/armor/samurai/lord/armor_trait_text()
	return null
