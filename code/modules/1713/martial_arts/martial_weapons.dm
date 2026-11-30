// Weapon schools (martial arts plan, Val 2026-11-30). They share the one
// school slot with the unarmed schools: a character follows one school of
// either kind, with the same ranks, training, 7-day change wait and travel.
//
// A weapon school drills one family of weapons. With that family in the
// active hand, from Student on:
//   - its hits do up to +15% damage at Master (+5% a rank above Novice);
//     for archery, bows shoot up to 15% more accurately instead
//   - its parry reflex can turn an incoming melee attack aside, by rank like
//     the unarmed reflexes (combat_reactions.dm); shield and short sword
//     parries a little more often with a shield in the other hand
// Forms are drilled with the school's weapon in hand, and landing hits with
// it counts like landing punches does for an unarmed school (the daily fight
// cap still applies to fights with people).

// The weapon family a school drills, or null for an unarmed school.
/proc/martial_school_weapon(school_id)
	switch (school_id)
		if ("spear")
			return "spear"
		if ("shield_sword")
			return "sword"
		if ("longsword")
			return "longsword"
		if ("archery")
			return "bow"
		if ("fencing")
			return "fencing"
		if ("bayonet")
			return "bayonet"
		if ("knife")
			return "knife"
	return null

/proc/martial_weapon_family_name(family)
	switch (family)
		if ("spear")
			return "spears and staves"
		if ("sword")
			return "one-handed swords"
		if ("longsword")
			return "longswords"
		if ("bow")
			return "bows"
		if ("fencing")
			return "rapiers and sabres"
		if ("bayonet")
			return "rifles with a fixed bayonet"
		if ("knife")
			return "knives and daggers"
	return null

// The weapon family of I, or null. A training sword drills any sword family.
/proc/martial_weapon_families(obj/item/I)
	if (!I)
		return null
	if (istype(I, /obj/item/weapon/material/spear) || istype(I, /obj/item/weapon/material/twohanded/spear) || istype(I, /obj/item/weapon/material/quarterstaff) || istype(I, /obj/item/weapon/material/pike) || istype(I, /obj/item/weapon/material/pilum) || istype(I, /obj/item/weapon/material/naginata) || istype(I, /obj/item/weapon/material/halberd))
		return list("spear")
	if (istype(I, /obj/item/weapon/material/sword/training))
		return list("sword", "longsword", "fencing")
	if (istype(I, /obj/item/weapon/material/sword/rapier) || istype(I, /obj/item/weapon/material/sword/smallsword) || istype(I, /obj/item/weapon/material/sword/spadroon) || istype(I, /obj/item/weapon/material/sword/sabre))
		return list("fencing")
	if (I.type == /obj/item/weapon/material/sword || istype(I, /obj/item/weapon/material/sword/longsword) || istype(I, /obj/item/weapon/material/sword/zweihander) || istype(I, /obj/item/weapon/material/sword/claymore) || istype(I, /obj/item/weapon/material/sword/katana) || istype(I, /obj/item/weapon/material/sword/broadsword) || istype(I, /obj/item/weapon/material/sword/longclaw))
		return list("longsword")
	if (istype(I, /obj/item/weapon/material/sword))
		return list("sword")
	if (istype(I, /obj/item/weapon/gun/projectile/bow))
		if (istype(I, /obj/item/weapon/gun/projectile/bow/sling) || istype(I, /obj/item/weapon/gun/projectile/bow/crossbow))
			return null
		return list("bow")
	if (istype(I, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = I
		if (G.bayonet && !istype(G.bayonet, /obj/item/weapon/attachment/bayonet/flag))
			return list("bayonet")
		return null
	if (is_tool(I, TOOL_KNIFE))
		if (istype(I, /obj/item/weapon/material/kitchen/utensil/knife/sickle) || istype(I, /obj/item/weapon/material/kitchen/utensil/knife/flint_sickle))
			return null
		return list("knife")
	if (istype(I, /obj/item/weapon/attachment/bayonet) && !istype(I, /obj/item/weapon/attachment/bayonet/flag))
		return list("knife")
	return null

/mob/living/human/proc/martial_weapon_school()
	return martial_school_weapon(martial_school)

// TRUE when I is a weapon of the followed weapon school.
/mob/living/human/proc/martial_school_weapon_ok(obj/item/I)
	var/family = martial_weapon_school()
	if (!family || !I)
		return FALSE
	var/list/families = martial_weapon_families(I)
	return islist(families) && (family in families)

// The school weapon in the active hand, or null.
/mob/living/human/proc/martial_held_school_weapon()
	var/obj/item/I = get_active_hand()
	return martial_school_weapon_ok(I) ? I : null

// Damage (or, for bows, accuracy) multiplier for user's school with I.
/proc/martial_weapon_mult(mob/living/user, obj/item/I)
	var/mob/living/human/H = user
	if (!istype(H) || !H.martial_school_weapon_ok(I))
		return 1
	return 1 + 0.05 * H.martial_move_tier()

// A landed hit with I: practice for its school and the damage multiplier.
/proc/martial_weapon_hit(mob/living/user, obj/item/I, mob/living/target)
	var/mob/living/human/H = user
	if (!istype(H) || !H.martial_school_weapon_ok(I) || !isliving(target) || target == H || target.stat == DEAD)
		return 1
	var/mob/living/human/sparring = ishuman(target) ? target : null
	H.martial_practice(0.25, sparring)
	return martial_weapon_mult(user, I)

// Shield and short sword parries more often behind a shield.
/mob/living/human/proc/martial_reflex_bonus()
	if (martial_school == "shield_sword" && istype(get_inactive_hand(), /obj/item/weapon/shield))
		return 10
	return 0

// What a weapon school's forms need in the hands, or null when ready.
/mob/living/human/proc/martial_weapon_forms_refusal()
	var/family = martial_weapon_school()
	if (!martial_held_school_weapon())
		return "Hold one of your school's weapons ([martial_weapon_family_name(family)]) in your active hand to drill its forms."
	var/obj/item/off = get_inactive_hand()
	if (off && !(martial_school == "shield_sword" && istype(off, /obj/item/weapon/shield)))
		return "Empty your other hand to drill your forms."
	return null

// Why a drill with weapon on training gear can't start, or null.
/mob/living/human/proc/martial_weapon_drill_refusal(obj/item/weapon)
	if (get_active_hand() != weapon || !martial_school_weapon_ok(weapon))
		return "Drill with your school's weapon in your active hand."
	return exercise_refusal()

// A landed bayonet thrust (gun.dm): practice and damage for Bayonet Drill.
/proc/martial_bayonet_damage(mob/living/user, obj/item/weapon/gun/G, mob/living/target, damage)
	return damage * martial_weapon_hit(user, G, target)
