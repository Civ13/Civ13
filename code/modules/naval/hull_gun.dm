// ============================================================
// Hull guns of a built submarine (crew submarine plan, wave 3)
// ------------------------------------------------------------
// A mode-only fitting: no real submarine carried a gun that fires under the
// water, so Persistence never gets it. A map turns it on by listing
// "hull_guns" in its part_families (map_part_family_on), which is what lets
// the slipway build the sheet pieces HG (hull gun) and GU (gunnery station).
//
// - A hull gun stands on the edge of any of her decks facing out. Load it by
//   hand with hull gun slugs. Cabled to power, it fires a slug straight out
//   along the water storey of its deck while she is dived, up to
//   HULL_GUN_RANGE tiles or the first rock: the first sea animal, dived
//   submarine or submersible in the way is hit. A built hull takes a breach on
//   the deck struck (hull_storey_breaches.dm), a frame-built boat springs a
//   leak, a submersible is rammed and an animal is wounded.
// - The gunnery station aboard fires any of her guns, and sets them to fire
//   on their own at anything in their line that does not answer with one of
//   its friend codes. Animals never do. A submarine answers with the code set
//   on its sonar station's acoustic transponder; a submersible with the IFF
//   badges of the people in it (circuit_turret.dm).
// Guns on their own are checked at each step of her ledger.
// ============================================================

#define HULL_GUN_RANGE 12
#define HULL_GUN_AMMO_MAX 12
#define HULL_GUN_GAP (3 SECONDS)
#define HULL_GUN_ANIMAL_DAMAGE 45
// Her highest deck above her main deck (hull_storeys.dm).
#define HULL_GUN_TOP_DECK 2

/obj/map_metadata
	// Mode-only part families this map lets players build, such as "hull_guns". Null: none.
	var/list/part_families = null

/// Returns TRUE when this world lets players build the mode-only part family.
/proc/map_part_family_on(family)
	return map && islist(map.part_families) && (family in map.part_families)

/obj/item/hull_gun_slug
	name = "hull gun slug"
	desc = "A finned steel slug for a submarine's hull gun."
	icon = 'icons/obj/cannon_ball.dmi'
	icon_state = "shell"
	w_class = ITEM_SIZE_NORMAL

/obj/structure/hull_gun
	name = "hull gun"
	desc = "A short pressure-proof barrel through the hull, with a breech inside. It fires a steel slug straight out through the water."
	icon = 'icons/obj/naval_gear.dmi'
	icon_state = "torpedo_tube"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE
	powerneeded = 40
	var/ammo = 0
	var/auto_fire = FALSE
	var/list/friend_codes = null
	var/tmp/next_shot = 0

/// Returns the hull ledger of the dived-capable hull this gun is aboard, or null.
/obj/structure/hull_gun/proc/ledger()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	return (L && L.craft) ? L : null

/// Returns the water storey the gun fires along: its deck's, at her depth.
/obj/structure/hull_gun/proc/fire_storey()
	var/datum/hull_ledger/L = ledger()
	return L ? L.dive_storey + storey_fitting : 0

/// Returns why the gun cannot fire now, or null.
/obj/structure/hull_gun/proc/gun_refusal()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		return "It serves no hull here."
	if (!L.dived || L.dive_storey >= 0)
		return "It only fires while she is dived."
	if (ammo <= 0)
		return "It is not loaded."
	if (world.time < next_shot)
		return "It is still reloading."
	if (!hull_breaker_closed())
		return "Its breaker has tripped."
	if (!draw_cable_power())
		return "It has no power. Cable it to a powered grid."
	return null

/// Returns what lies first in the gun's line: list(target, turf), or null. target is a sea animal, a craft, a frame-built submarine or a submersible.
/obj/structure/hull_gun/proc/line_target()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		return null
	var/storey = fire_storey()
	var/turf/T = get_turf(src)
	for (var/i in 1 to HULL_GUN_RANGE)
		T = get_step(T, dir)
		if (!T)
			return null
		if (L.craft.body.contains(T))
			continue
		var/datum/hull_ledger/other = sea_dived_ledger_at(T)
		if (other && other != L && hull_gun_deck_at(other, T, storey - other.dive_storey))
			return list(other.craft, T)
		for (var/obj/structure/vehicleparts/axis/ship/submarine/S in sea_dived_hulls)
			if (!QDELETED(S) && S.storey_dived() && S.dive_storey == storey && get_dist(S.boat_turf(), T) <= 1)
				return list(S, T)
		for (var/obj/structure/submersible/P in T) // any storey: the target storey is checked below
			if (P.submerged() && P.storey_fitting == storey)
				return list(P, T)
		for (var/mob/living/simple_animal/sea/A in T) // any storey: the target storey is checked below
			if (A.stat != DEAD && storey_of(A) == storey)
				return list(A, T)
		if (!sea_storey_is_water(T, storey))
			return null
	return null

/// Returns TRUE when craft ledger L has a deck at T on rel, her storey counted from her main deck: an upper deck only where one is built there.
/proc/hull_gun_deck_at(datum/hull_ledger/L, turf/T, rel)
	if (rel < L.sea_lowest_deck() || rel > HULL_GUN_TOP_DECK)
		return FALSE
	if (rel <= 0)
		return TRUE
	for (var/obj/structure/loft/P in T)
		if (P.loc == T && !QDELETED(P) && P.storey == rel && !istype(P, /obj/structure/loft/sea_water))
			return TRUE
	return FALSE

/// Returns TRUE when target answers with one of this gun's friend codes.
/obj/structure/hull_gun/proc/friendly(target)
	if (!length(friend_codes))
		return FALSE
	if (istype(target, /datum/craft))
		for (var/code in hull_iff_codes(target))
			if (code in friend_codes)
				return TRUE
		return FALSE
	if (istype(target, /mob/living/simple_animal/sea))
		return FALSE
	return iff_friend(target, friend_codes)

/// Fires one slug for user (null: on its own). Returns why not, or null.
/obj/structure/hull_gun/proc/fire(mob/user)
	var/why = gun_refusal()
	if (why)
		return why
	ammo--
	next_shot = world.time + HULL_GUN_GAP
	playsound(loc, 'sound/weapons/thudswoosh.ogg', 60, TRUE)
	var/datum/hull_ledger/L = ledger()
	L.craft.crew_message(SPAN_NOTICE("<b>THUMP.</b> A hull gun fires[user ? "" : " on its own"]."))
	var/list/hit = line_target()
	if (!hit)
		return null
	hull_gun_strike(hit[1], hit[2], fire_storey())
	return null

/// A slug from a hull gun hits target at T, on water storey storey.
/proc/hull_gun_strike(target, turf/T, storey)
	if (istype(target, /datum/craft))
		var/datum/craft/C = target
		if (C.ledger)
			C.ledger.open_storey_breach(T, storey - C.ledger.dive_storey, "A hull gun slug")
		return
	if (istype(target, /obj/structure/vehicleparts/axis/ship/submarine))
		var/obj/structure/vehicleparts/axis/ship/submarine/S = target
		S.crew_message(SPAN_DANGER("Something punches into the hull with a bang!"))
		S.spring_leaks(1)
		return
	if (istype(target, /obj/structure/submersible))
		var/obj/structure/submersible/P = target
		P.take_ram()
		return
	if (istype(target, /mob/living/simple_animal/sea))
		var/mob/living/simple_animal/sea/A = target
		A.adjustBruteLoss(HULL_GUN_ANIMAL_DAMAGE)
		A.visible_message(SPAN_DANGER("A slug tears into \the [A]!"))

/// Fires the gun on its own when something unfriendly is in its line. Returns TRUE when it fired.
/obj/structure/hull_gun/proc/auto_step()
	if (!auto_fire || gun_refusal())
		return FALSE
	var/list/hit = line_target()
	if (!hit || friendly(hit[1]))
		return FALSE
	return isnull(fire(null))

/obj/structure/hull_gun/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("Loaded with [ammo] of [HULL_GUN_AMMO_MAX] slugs. [auto_fire ? "It fires on its own at anything that is not a friend." : "It fires only from the gunnery station."]"))
	var/breaker = hull_breaker_text()
	if (breaker)
		to_chat(user, SPAN_WARNING(breaker))

/obj/structure/hull_gun/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	if (istype(W, /obj/item/hull_gun_slug))
		if (ammo >= HULL_GUN_AMMO_MAX)
			to_chat(user, SPAN_WARNING("\The [src] is fully loaded."))
			return
		ammo++
		qdel(W)
		to_chat(user, SPAN_NOTICE("You load a slug into \the [src]. [ammo] of [HULL_GUN_AMMO_MAX]."))
		return
	return ..()

/obj/structure/hull_gun/attack_hand(mob/user)
	if (breaker_tripped && ishuman(user) && within_reach(user, src))
		var/why = hull_breaker_reset(user)
		if (why)
			to_chat(user, SPAN_WARNING(why))
		return
	return ..()

// ---- IFF on the sonar station's acoustic transponder ----

/obj/structure/hull_sonar_station
	var/iff_code = 0 // 0: none set

/// Returns the friend codes craft C answers with: those set on the sonar stations aboard.
/proc/hull_iff_codes(datum/craft/C)
	. = list()
	var/datum/craft_body/built/B = C ? C.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/obj/structure/hull_sonar_station/S in B.aboard())
		if (S.iff_code)
			. |= S.iff_code

// ---- The gunnery station ----

/obj/structure/hull_gunnery_station
	name = "gunnery station"
	desc = "A firing board for a submarine's hull guns: a lamp and a trigger for each, and a switch that lets them fire on their own."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE
	powerneeded = 10
	var/list/friend_codes = null

/obj/structure/hull_gunnery_station/New()
	..()
	update_icon()

/obj/structure/hull_gunnery_station/update_icon()
	overlays.Cut()
	overlays += image(icon = icon, icon_state = "targeting")

/// Returns the hull guns aboard the hull this station is on.
/obj/structure/hull_gunnery_station/proc/guns()
	. = list()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	var/datum/craft_body/built/B = (L && L.craft) ? L.craft.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/obj/structure/hull_gun/G in B.aboard())
		if (!QDELETED(G))
			. += G

/// Returns a name for gun G from this station: its deck and the way it faces.
/obj/structure/hull_gunnery_station/proc/gun_name(obj/structure/hull_gun/G)
	return "[capitalize(dir2text(G.dir))] gun, [hull_deck_word(G.storey_fitting)] ([G.ammo] slugs)"

/// Returns why the station cannot work now, or null.
/obj/structure/hull_gunnery_station/proc/station_refusal()
	if (!hull_ledger_at(get_turf(src)))
		return "It serves no hull here."
	if (!hull_breaker_closed())
		return "Its breaker has tripped."
	if (!draw_cable_power())
		return "The board is dark. Cable it to a powered grid."
	return null

/// Sets every gun aboard to fire on its own, or not, with this station's friend codes.
/obj/structure/hull_gunnery_station/proc/set_auto(on)
	for (var/obj/structure/hull_gun/G in guns())
		G.auto_fire = on
		G.friend_codes = friend_codes ? friend_codes.Copy() : null

/obj/structure/hull_gunnery_station/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/obj/structure/hull_gunnery_station/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return ..()
	if (breaker_tripped)
		var/why = hull_breaker_reset(H)
		if (why)
			to_chat(H, SPAN_WARNING(why))
		return
	var/why = station_refusal()
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	var/list/guns = guns()
	var/list/keys = list()
	var/n = 0
	for (var/obj/structure/hull_gun/G in guns)
		keys["Fire gun [++n]: [gun_name(G)]"] = G
	var/any_auto = FALSE
	for (var/obj/structure/hull_gun/G in guns)
		if (G.auto_fire)
			any_auto = TRUE
	var/list/choices = list()
	for (var/k in keys)
		choices += k
	choices += any_auto ? "Hold fire" : "Fire on their own"
	choices += "Set friend codes"
	var/choice = WWinput(H, "[length(guns)] hull gun\s aboard. Friend codes: [length(friend_codes) ? jointext(friend_codes, ", ") : "none"].", name, "Cancel", choices + "Cancel")
	if (choice == "Cancel" || !within_reach(H, src) || H.stat != CONSCIOUS)
		return
	if (keys[choice])
		var/obj/structure/hull_gun/G = keys[choice]
		why = station_refusal() || G.fire(H)
		if (why)
			to_chat(H, SPAN_WARNING(why))
		return
	switch (choice)
		if ("Hold fire")
			set_auto(FALSE)
			to_chat(H, SPAN_NOTICE("The guns hold fire until fired from here."))
		if ("Fire on their own")
			why = station_refusal()
			if (why)
				to_chat(H, SPAN_WARNING(why))
				return
			set_auto(TRUE)
			to_chat(H, SPAN_NOTICE("The guns now fire on their own at anything in their line that does not answer with a friend code."))
		if ("Set friend codes")
			var/text = player_input(H, "Friend codes, separated by commas (1 to 999). Anything that answers with one is not fired on.", name, length(friend_codes) ? jointext(friend_codes, ",") : "", "text", null, TRUE)
			if (isnull(text) || !within_reach(H, src) || H.stat != CONSCIOUS || H.incapacitated())
				return
			why = station_refusal()
			if (why)
				to_chat(H, SPAN_WARNING(why))
				return
			friend_codes = list()
			for (var/part in splittext("[text]", ","))
				var/code_num = text2num(trim(part))
				if (code_num && code_num >= 1 && code_num <= 999)
					friend_codes |= round(code_num)
			for (var/obj/structure/hull_gun/G in guns)
				G.friend_codes = friend_codes.Copy()
			to_chat(H, SPAN_NOTICE("Friend codes set: [length(friend_codes) ? jointext(friend_codes, ", ") : "none"]."))

// ---- Each step of her ledger ----

/// Lets her guns set to fire on their own fire.
/datum/hull_ledger/proc/step_hull_guns()
	if (!dived || dive_storey >= 0)
		return
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/obj/structure/hull_gun/G in B.aboard())
		if (G.auto_fire)
			G.auto_step()

#undef HULL_GUN_RANGE
#undef HULL_GUN_AMMO_MAX
#undef HULL_GUN_GAP
#undef HULL_GUN_ANIMAL_DAMAGE
#undef HULL_GUN_TOP_DECK
