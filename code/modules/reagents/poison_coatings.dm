// Poison coatings on weapons (poisons plan, PR 2).
//
// Use an open glass container holding a poison on a blade, spear, arrow,
// crossbow bolt or blowgun dart to coat it. Bullets cannot be coated (Val,
// 2026-12-01).
// - Blades and spears: 6 units, delivered 2 at a time over 3 hits that cut
//   or stab through armour. The coating dries out in 30 minutes.
// - Arrows and bolts: 3 units on one hit. Darts: 5 units on one hit. The
//   coating on ammunition keeps for 2 hours.
// Coating is for Discord-verified accounts (the verified soft whitelist).
// Every coating and every poisoned hit is logged.

#define COAT_BLADE_UNITS 6
#define COAT_BLADE_HITS 3
#define COAT_ARROW_UNITS 3
#define COAT_DART_UNITS 5
#define COAT_BLADE_LIFE (30 MINUTES)
#define COAT_AMMO_LIFE (2 HOURS)

/obj/item
	var/coating_id = null // reagent id of a poison coating
	var/coating_units = 0 // units left on the item
	var/coating_hits = 0 // hits left before the coating is spent
	var/coating_dries_at = 0 // world.realtime when the coating stops working

/// Units and hits a fresh coating gives this item, as list(units, hits), or null if it cannot be coated.
/obj/item/proc/coating_capacity()
	return null

/obj/item/weapon/coating_capacity()
	if ((sharp || edge) && !istype(src, /obj/item/weapon/gun) && !istype(src, /obj/item/weapon/reagent_containers))
		return list(COAT_BLADE_UNITS, COAT_BLADE_HITS)
	return null

/obj/item/ammo_casing/coating_capacity()
	return null

/obj/item/ammo_casing/arrow/coating_capacity()
	return list(COAT_ARROW_UNITS, 1)

/obj/item/ammo_casing/bolt/coating_capacity()
	return list(COAT_ARROW_UNITS, 1)

/obj/item/ammo_casing/chemdart/coating_capacity()
	return list(COAT_DART_UNITS, 1)

/// TRUE while the coating on this item can still poison.
/obj/item/proc/coating_active()
	return coating_id && coating_units > 0 && coating_hits > 0 && world.realtime < coating_dries_at

/// Removes any coating from this item.
/obj/item/proc/clear_coating()
	coating_id = null
	coating_units = 0
	coating_hits = 0
	coating_dries_at = 0

/// Coats this item with units of poison id over hits hits, keeping for life deciseconds.
/obj/item/proc/apply_coating(id, units, hits, life)
	coating_id = id
	coating_units = units
	coating_hits = max(1, hits)
	coating_dries_at = world.realtime + life

// Ammunition passes its coating to the projectile it fires.
/obj/item/ammo_casing/apply_coating(id, units, hits, life)
	..()
	if (BB)
		BB.apply_coating(id, units, hits, life)

/obj/item/ammo_casing/clear_coating()
	..()
	if (BB)
		BB.clear_coating()

// A saved coating reaches the projectile rebuilt on load.
/obj/item/ammo_casing/after_load()
	..()
	if (BB && coating_id)
		BB.coating_id = coating_id
		BB.coating_units = coating_units
		BB.coating_hits = coating_hits
		BB.coating_dries_at = coating_dries_at

/// Examine line for a coated item. Called from /obj/item/examine().
/obj/item/proc/coating_examine(mob/user)
	if (!coating_active())
		return
	to_chat(user, SPAN_WARNING("It is smeared with a dark, sticky residue."))

/// The first poison in R with at least units, or null.
/proc/coating_poison_in(datum/reagents/R, units)
	if (!R)
		return null
	for (var/datum/reagent/each in R.reagent_list)
		if (each.volume >= units && medicine_is_poison(each))
			return each
	return null

/// Coats target with a poison from container C for user. Returns TRUE when it handled the click.
/// Called from /obj/item/weapon/reagent_containers/glass/attack_obj().
/proc/poison_coat_from_container(obj/item/weapon/reagent_containers/C, obj/item/target, mob/user)
	if (!istype(target) || !istype(C) || !C.reagents || !C.is_open_container())
		return FALSE
	if (istype(target, /obj/item/weapon/reagent_containers/food/snacks))
		return poison_lace_food(C, target, user) // poison_food.dm
	var/list/capacity = target.coating_capacity()
	if (!capacity)
		return FALSE
	var/units = capacity[1]
	var/hits = capacity[2]
	var/datum/reagent/poison = coating_poison_in(C.reagents, units)
	if (!poison)
		return FALSE // nothing poisonous enough here: let the click do what it normally does
	if (!poison_prep_allowed(user))
		return TRUE
	var/life = istype(target, /obj/item/ammo_casing) ? COAT_AMMO_LIFE : COAT_BLADE_LIFE
	user.visible_message(SPAN_NOTICE("[user] dips \the [target] into \the [C]."), SPAN_NOTICE("You coat \the [target] with [lowertext(poison.name)] from \the [C]."))
	if (!do_after(user, 20, target) || QDELETED(target) || QDELETED(C) || C.reagents.get_reagent_amount(poison.id) < units)
		return TRUE
	var/id = poison.id
	C.reagents.remove_reagent(id, units)
	target.apply_coating(id, units, hits, life)
	target.add_fingerprint(user)
	poison_prep_log(user, "a coating of [units] units of [id] on [target]", target)
	return TRUE

/// Delivers a share of weapon I's coating into this mob's blood after a cutting or stabbing hit.
/// Callers check that the hit was sharp or edged.
/// blocked is the armour result of the hit (0 none, 1 softened, 2 stopped).
/mob/living/proc/poison_coating_strike(obj/item/I, mob/user, blocked)
	if (!istype(I) || !I.coating_id)
		return FALSE
	if (!I.coating_active())
		I.clear_coating()
		return FALSE
	if (blocked >= 1)
		return FALSE
	var/dose = I.coating_units / I.coating_hits
	var/id = I.coating_id
	I.coating_units -= dose
	I.coating_hits--
	if (I.coating_hits <= 0 || I.coating_units <= 0)
		I.clear_coating()
	if (!ishuman(src))
		return FALSE
	var/mob/living/human/H = src
	if (!H.bloodstr)
		return FALSE
	H.bloodstr.add_reagent(id, dose)
	var/line = "[dose] units of [id] from a coated [I]"
	if (user && ismob(user))
		user.append_attack_log("\[[time_stamp()]\] <font color='red'>Poisoned [H.name] ([H.ckey]) with [line]</font>")
	H.append_attack_log("\[[time_stamp()]\] <font color='orange'>Poisoned with [line] by [user ? "[user.name] ([user.ckey])" : "unknown"]</font>")
	log_attack("[user ? key_name(user) : "unknown"] poisoned [key_name(H)] with [line]")
	return TRUE

#undef COAT_BLADE_UNITS
#undef COAT_BLADE_HITS
#undef COAT_ARROW_UNITS
#undef COAT_DART_UNITS
#undef COAT_BLADE_LIFE
#undef COAT_AMMO_LIFE
