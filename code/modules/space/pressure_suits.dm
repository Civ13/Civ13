// ============================================================
// Pressure suits (space settlement phase 4)
// ------------------------------------------------------------
// A pressure suit, its helmet and an air tank on the back keep the outside
// out (sealed_against_outside() in outside_exposure.dm). Each breath taken
// on unbreathable ground draws on the tank; the suit's heater holds the
// wearer at room temperature while its battery lasts. Hits wear down the
// suit's integrity and so does scrambling over crater rubble; at zero the
// suit no longer seals until it is patched. A badly worn suit leaks, so the
// tank empties faster.
//
// The tank refills from a habitat module's air (it takes the oxygen out of
// that module's ledger) or from a landed lander's reserve; the heater
// recharges at a powered habitat heater. Everything is a plain number on
// the items, so a restart or a region transfer keeps what was left.
// Reuses existing sprites; no new art.
// ============================================================

#define SUIT_INTEGRITY_MAX 100
#define SUIT_LEAKY_INTEGRITY 25
#define SUIT_LEAK_MULTIPLIER 3
#define SUIT_PATCH_INTEGRITY 50
#define SUIT_HIT_MIN_DAMAGE 3
#define SUIT_TANK_SECONDS 1800
#define SUIT_HEATER_SECONDS 7200
#define SUIT_LOW_TANK_SECONDS 300
#define SUIT_EMPTY_TANK_SECONDS 60
#define SUIT_LOW_HEATER_SECONDS 600
#define SUIT_ROOM_C 20
// Minimum ambient temperature below which the suit heater runs.
#define SUIT_HEATER_MIN_C 10
// Seconds of suit heater charge restored per second of source power.
#define SUIT_SERVICE_POWER_RATIO 10
// An unheated sealed suit still insulates against this much of the cold.
#define SUIT_UNHEATED_INSULATION_C 30
// One human life tick (code/processes/mob.dm runs Life() once a second).
#define SUIT_LIFE_SECONDS 1
// Chance, per step onto crater rubble, of a scrape.
#define SUIT_RUBBLE_SCRAPE_CHANCE 4

/obj/item/clothing/suit/pressure_suit
	name = "pressure suit"
	desc = "A layered, airtight suit with a battery heater, for working outside a habitat. Wear it with the matching helmet and an air tank on your back."
	icon_state = "astronaut"
	item_state = "astronaut"
	body_parts_covered = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS|FEET|HANDS
	cold_protection = UPPER_TORSO|LOWER_TORSO|LEGS|ARMS|FEET|HANDS
	min_cold_protection_temperature = 235
	armor = list(melee = 10, arrow = 5, gun = FALSE, energy = 5, bomb = 20, bio = 100, rad = 60)
	ripable = FALSE
	w_class = ITEM_SIZE_LARGE
	slowdown = 1
	var/integrity = SUIT_INTEGRITY_MAX
	var/heater_charge = SUIT_HEATER_SECONDS
	// FALSE for suits with no battery heater (diving dress): they only insulate.
	var/has_heater = TRUE
	// The deepest sea zone (seabed.dm) the suit stands up to; 0 = not for diving.
	var/depth_rating = 0

/obj/item/clothing/suit/pressure_suit/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Integrity [round(integrity)]%.[has_heater ? " Heater battery [round(100 * heater_charge / SUIT_HEATER_SECONDS)]%." : ""]"))
	if (integrity <= 0)
		to_chat(user, SPAN_DANGER("It is torn open and will not seal until it is patched."))
	else if (integrity <= SUIT_LEAKY_INTEGRITY)
		to_chat(user, SPAN_WARNING("It is badly worn and leaks."))

/obj/item/clothing/suit/pressure_suit/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/pressure_suit_patch))
		var/obj/item/pressure_suit_patch/P = W
		P.patch(src, user)
		return
	return ..()

// Takes damage off the suit's integrity. Returns TRUE when this tore it open.
/// Wears the suit down by amount. Returns TRUE when it has no integrity left.
/obj/item/clothing/suit/pressure_suit/proc/wear_down(amount)
	if (amount <= 0 || integrity <= 0)
		return FALSE
	integrity = max(0, integrity - amount)
	return integrity <= 0

/obj/item/clothing/head/pressure_helmet
	name = "pressure helmet"
	desc = "A sealed helmet with a tinted visor and headlamp that locks onto a pressure suit collar."
	icon_state = "astronaut"
	item_state = "astronaut"
	body_parts_covered = HEAD|FACE|EYES
	cold_protection = HEAD|FACE|EYES
	min_cold_protection_temperature = 235
	item_flags = BLOCK_GAS_SMOKE_EFFECT
	flags_inv = HIDEFACE|BLOCKHAIR
	ripable = FALSE
	brightness_on = 5
	action_button_name = "Toggle helmet lamp"
	armor = list(melee = 15, arrow = 10, gun = 5, energy = 5, bomb = 20, bio = 100, rad = 60)
	w_class = ITEM_SIZE_NORMAL

/obj/item/pressure_tank
	name = "suit air tank"
	desc = "A compressed-air bottle that feeds a sealed pressure suit. Wear it on your back. Refill it at a habitat module's core or a landed lander."
	icon = 'icons/obj/cans.dmi'
	icon_state = "small_can_o2"
	slot_flags = SLOT_BACK
	w_class = ITEM_SIZE_NORMAL
	var/air_seconds = SUIT_TANK_SECONDS

/obj/item/pressure_tank/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("About [round(air_seconds / 60)] minute\s of air left."))

// The oxygen (kPa-tiles of a habitat ledger) that tops this tank up.
/// Returns the amount of oxygen needed to fill the tank.
/obj/item/pressure_tank/proc/refill_need()
	return max(0, SUIT_TANK_SECONDS - air_seconds) * HABITAT_BREATH_PER_SECOND

/// Returns the share of a full tank this tank is missing, from 0 to 1.
/obj/item/pressure_tank/proc/missing_fraction()
	return clamp((SUIT_TANK_SECONDS - air_seconds) / SUIT_TANK_SECONDS, 0, 1)

// Adds air bought with this much oxygen; returns the oxygen used.
/// Refills the tank from the given oxygen. Returns the amount used.
/obj/item/pressure_tank/proc/refill(oxygen)
	var/used = min(max(0, oxygen), refill_need())
	air_seconds = min(SUIT_TANK_SECONDS, air_seconds + used / HABITAT_BREATH_PER_SECOND)
	// Plain air turns a mixed tank back into air (dive_gas_mixes.dm).
	if (used > 0 && gas_mix != DIVE_MIX_AIR)
		set_gas_mix(DIVE_MIX_AIR)
	return used

/obj/item/pressure_suit_patch
	name = "suit patch kit"
	desc = "Adhesive patches and sealant for a torn pressure suit. Use it on the suit, or on someone wearing one."
	icon = 'icons/obj/patch_kits.dmi'
	icon_state = "suit"
	w_class = ITEM_SIZE_SMALL

/obj/item/pressure_suit_patch/attack(mob/living/M as mob, mob/living/user as mob)
	var/mob/living/human/H = M
	if (istype(H) && istype(H.wear_suit, /obj/item/clothing/suit/pressure_suit))
		patch(H.wear_suit, user)
		return TRUE
	return ..()

/// Uses this patch on suit S as user, after a delay. Returns TRUE when it patched the suit.
/obj/item/pressure_suit_patch/proc/patch(obj/item/clothing/suit/pressure_suit/S, mob/user)
	if (!istype(S))
		return FALSE
	if (S.integrity >= SUIT_INTEGRITY_MAX)
		to_chat(user, SPAN_NOTICE("\The [S] has nothing to patch."))
		return FALSE
	// A worn suit moves with its wearer, so wait on the wearer, not the suit.
	var/atom/wait_target = S
	var/mob/living/human/wearer = S.loc
	if (istype(wearer) && wearer.wear_suit == S)
		wait_target = wearer
	else
		wearer = null
	to_chat(user, SPAN_NOTICE("You start patching \the [S]..."))
	if (!do_after(user, 30, wait_target) || QDELETED(src) || QDELETED(S))
		return FALSE
	if (wearer && (QDELETED(wearer) || S.loc != wearer || wearer.wear_suit != S || !user.Adjacent(wearer)))
		return FALSE
	S.integrity = min(SUIT_INTEGRITY_MAX, S.integrity + SUIT_PATCH_INTEGRITY)
	user.visible_message(SPAN_NOTICE("[user] patches \the [S]."))
	qdel(src)
	return TRUE

// ---------------------------------------------------------------- refilling

/obj/structure/habitat_core/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/pressure_tank))
		pressure_tank_refill_from_ledger(W, air(), user, src)
		store_air()
		return
	// Deep hull plating raises a seabed module's rating (habitat_water.dm).
	if (istype(W, /obj/item/sub_hull_plating) && plate_hull(W, user))
		return
	return ..()

/obj/structure/landed_lander/attackby(obj/item/W as obj, mob/user as mob)
	// Legs and engine bell (lander_upkeep.dm).
	if (lander_upkeep_attackby(W, user))
		return
	if (istype(W, /obj/item/pressure_tank))
		var/obj/item/pressure_tank/A = W
		if (A.refill_need() <= 0)
			to_chat(user, SPAN_NOTICE("\The [A] is already full."))
			return
		cabin() // pull fresh oxygen from corner tanks before refilling
		var/used = A.refill(oxygen_reserve)
		if (used <= 0)
			to_chat(user, SPAN_WARNING("\The [src] has no oxygen left to spare."))
			return
		oxygen_reserve -= used
		to_chat(user, SPAN_NOTICE("You refill \the [A] from \the [src]'s reserve."))
		return
	if (istype(W, /obj/item/clothing/suit/pressure_suit))
		var/obj/item/clothing/suit/pressure_suit/S = W
		if (!S.has_heater || S.heater_charge >= SUIT_HEATER_SECONDS)
			to_chat(user, SPAN_NOTICE("\The [S]'s heater battery is already full."))
			return
		cabin()
		var/avail = max(0, power_seconds - 600)
		if (avail <= 0)
			to_chat(user, SPAN_WARNING("\The [src]'s battery is too low to recharge the suit heater."))
			return
		to_chat(user, SPAN_NOTICE("You plug \the [S] into \the [src]..."))
		if (!do_after(user, 30, src) || QDELETED(src) || QDELETED(S) || QDELETED(user) || !Adjacent(user) || user.get_active_hand() != S)
			return
		cabin()
		avail = max(0, power_seconds - 600)
		var/given = min(SUIT_HEATER_SECONDS - S.heater_charge, avail * SUIT_SERVICE_POWER_RATIO)
		if (given <= 0)
			to_chat(user, SPAN_WARNING("\The [src]'s battery is too low to finish charging."))
			return
		S.heater_charge = min(SUIT_HEATER_SECONDS, S.heater_charge + given)
		power_seconds = max(0, power_seconds - given / SUIT_SERVICE_POWER_RATIO)
		to_chat(user, SPAN_NOTICE("\The [S]'s heater battery is at [round(100 * S.heater_charge / SUIT_HEATER_SECONDS)]%."))
		return
	return ..()

/// Refills H's worn or held suit air tank from available_o2 and recharges their worn or held
/// pressure suit heater from available_power_seconds (10s of suit heat per 1s of source power).
/// Returns list("o2", "power", "o2_added", "heat_added", "msg").
/proc/pressure_suit_service(mob/living/human/H, obj/source, available_o2 = 0, available_power_seconds = 0)
	var/list/result = list("o2" = 0, "power" = 0, "o2_added" = 0, "heat_added" = 0, "msg" = "")
	if (!istype(H))
		return result
	var/obj/item/pressure_tank/tank = istype(H.back, /obj/item/pressure_tank) ? H.back : null
	if (!tank)
		var/obj/item/active = H.get_active_hand()
		var/obj/item/inactive = H.get_inactive_hand()
		if (istype(active, /obj/item/pressure_tank))
			tank = active
		else if (istype(inactive, /obj/item/pressure_tank))
			tank = inactive
	var/obj/item/clothing/suit/pressure_suit/suit = istype(H.wear_suit, /obj/item/clothing/suit/pressure_suit) ? H.wear_suit : null
	if (!suit)
		var/obj/item/active = H.get_active_hand()
		var/obj/item/inactive = H.get_inactive_hand()
		if (istype(active, /obj/item/clothing/suit/pressure_suit))
			suit = active
		else if (istype(inactive, /obj/item/clothing/suit/pressure_suit))
			suit = inactive
	var/list/notes = list()
	if (tank && available_o2 > 0)
		var/before_air = tank.air_seconds
		var/spent_o2 = tank.refill(available_o2)
		if (spent_o2 > 0)
			result["o2"] = spent_o2
			result["o2_added"] = tank.air_seconds - before_air
			notes += "air tank [round(tank.air_seconds / 60)] min"
	if (suit && suit.has_heater && available_power_seconds > 0)
		var/heat_need = max(0, SUIT_HEATER_SECONDS - suit.heater_charge)
		var/heat_given = min(heat_need, available_power_seconds * SUIT_SERVICE_POWER_RATIO)
		if (heat_given > 0)
			suit.heater_charge = min(SUIT_HEATER_SECONDS, suit.heater_charge + heat_given)
			result["power"] = heat_given / SUIT_SERVICE_POWER_RATIO
			result["heat_added"] = heat_given
			notes += "heater [round(100 * suit.heater_charge / SUIT_HEATER_SECONDS)]%"
	if (notes.len)
		result["msg"] = "Suit serviced from \the [source]: [jointext(notes, ", ")]."
	else if (!tank && !suit)
		result["msg"] = "Wear or hold a pressure suit or air tank to service it."
	else if ((tank && tank.refill_need() > 0 && available_o2 <= 0) || (suit && suit.has_heater && suit.heater_charge < SUIT_HEATER_SECONDS && available_power_seconds <= 0))
		result["msg"] = "\The [source] lacks oxygen or power to service your suit."
	else
		result["msg"] = "Your suit air tank and heater battery are already full."
	return result

// Refills a tank from a module's air, keeping the module breathable.
/// Refills air tank A from spare gas in ledger L. Returns the amount used, or 0.
/proc/pressure_tank_refill_from_ledger(obj/item/pressure_tank/A, datum/habitat_ledger/L, mob/user, atom/source)
	if (!istype(A) || !L)
		return 0
	if (A.refill_need() <= 0)
		to_chat(user, SPAN_NOTICE("\The [A] is already full."))
		return 0
	var/oxygen_spare = L.oxygen - HABITAT_MIN_OXYGEN_KPA * L.volume
	var/pressure_spare = L.oxygen + L.co2 + L.inert - HABITAT_MIN_PRESSURE_KPA * L.volume
	var/spare = max(0, min(oxygen_spare, pressure_spare))
	var/used = A.refill(spare)
	if (used <= 0)
		to_chat(user, SPAN_WARNING("\The [source] has no oxygen to spare; fill the module first."))
		return 0
	L.oxygen -= used
	to_chat(user, SPAN_NOTICE("You refill \the [A] from \the [source]."))
	return used

/obj/structure/life_support/heater/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !Adjacent(H))
		return ..()
	var/obj/item/clothing/suit/pressure_suit/S = H.wear_suit
	if (!istype(S) || !S.has_heater)
		return ..()
	if (S.heater_charge >= SUIT_HEATER_SECONDS)
		to_chat(H, SPAN_NOTICE("\The [S]'s heater battery is already full."))
		return
	if (!has_power())
		to_chat(H, SPAN_WARNING("\The [src] has no power to charge it."))
		return
	to_chat(H, SPAN_NOTICE("You plug \the [S] into \the [src]..."))
	if (!do_after(H, 30, src) || QDELETED(src) || QDELETED(S) || QDELETED(H) || !Adjacent(H) || H.wear_suit != S)
		return
	if (!has_power())
		to_chat(H, SPAN_WARNING("\The [src] lost power before charging finished."))
		return
	S.heater_charge = SUIT_HEATER_SECONDS
	to_chat(H, SPAN_NOTICE("\The [S]'s heater battery is full."))

/obj/structure/life_support/heater/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/clothing/suit/pressure_suit))
		var/obj/item/clothing/suit/pressure_suit/S = W
		if (S.heater_charge >= SUIT_HEATER_SECONDS)
			to_chat(user, SPAN_NOTICE("\The [S]'s heater battery is already full."))
			return
		if (!has_power())
			to_chat(user, SPAN_WARNING("\The [src] has no power to charge it."))
			return
		to_chat(user, SPAN_NOTICE("You plug \the [S] into \the [src]..."))
		if (!do_after(user, 30, src) || QDELETED(src) || QDELETED(S) || QDELETED(user) || !Adjacent(user) || user.get_active_hand() != S)
			return
		if (!has_power())
			to_chat(user, SPAN_WARNING("\The [src] lost power before charging finished."))
			return
		S.heater_charge = SUIT_HEATER_SECONDS
		to_chat(user, SPAN_NOTICE("\The [S]'s heater battery is full."))
		return
	return ..()

// ---------------------------------------------------------------- wearer

/// Returns TRUE when this human wears a sound pressure suit, helmet and a tank with air.
/mob/living/human/proc/pressure_suit_sealed()
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	if (!istype(S) || S.integrity <= 0)
		return FALSE
	if (!istype(head, /obj/item/clothing/head/pressure_helmet))
		return FALSE
	var/obj/item/pressure_tank/A = back
	return istype(A) && A.air_seconds > 0

/// Returns TRUE when a value fell from above threshold to at or below it.
/proc/pressure_crossed(before, after, threshold)
	return before > threshold && after <= threshold

/// Returns the tank seconds this human's sealed suit uses a second, more when it leaks.
/mob/living/human/proc/pressure_suit_air_rate()
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	return istype(S) && S.integrity <= SUIT_LEAKY_INTEGRITY ? SUIT_LEAK_MULTIPLIER : 1

// One breath from the tank while sealed outside.
/// Uses up seconds of air from the suit's tank, with more lost through a leaky suit. Returns FALSE when no suit is worn.
/mob/living/human/proc/pressure_suit_breathe(seconds = SUIT_LIFE_SECONDS)
	var/obj/item/pressure_tank/A = back
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	if (!istype(A) || !istype(S))
		return FALSE
	var/used = seconds * pressure_suit_air_rate()
	var/before = A.air_seconds
	A.air_seconds = max(0, A.air_seconds - used)
	if (A.air_seconds <= 0)
		to_chat(src, SPAN_DANGER("Your air tank is empty!"))
	else if (pressure_crossed(before, A.air_seconds, SUIT_EMPTY_TANK_SECONDS))
		to_chat(src, SPAN_DANGER("Your air tank is almost empty. Get inside now!"))
	else if (pressure_crossed(before, A.air_seconds, SUIT_LOW_TANK_SECONDS))
		to_chat(src, SPAN_WARNING("Your air tank is running low."))
	return TRUE

// The temperature a sealed wearer feels against this ambient.
/// Returns the temperature inside the suit given the ambient temperature, draining the heater.
/mob/living/human/proc/pressure_suit_temperature_c(ambient)
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	if (!istype(S) || ambient >= SUIT_HEATER_MIN_C)
		return ambient
	if (!S.has_heater || S.heater_charge <= 0)
		return min(SUIT_ROOM_C, ambient + suit_unheated_insulation(SUIT_UNHEATED_INSULATION_C)) // long_stays.dm
	var/before = S.heater_charge
	var/drain = suit_heater_drain(SUIT_LIFE_SECONDS) // long_stays.dm
	if (barren_cold_active())
		drain *= 2
	S.heater_charge = max(0, S.heater_charge - drain)
	if (S.heater_charge <= 0)
		to_chat(src, SPAN_DANGER("Your suit heater has run flat."))
	else if (pressure_crossed(before, S.heater_charge, SUIT_LOW_HEATER_SECONDS))
		to_chat(src, SPAN_WARNING("Your suit heater battery is running low."))
	return SUIT_ROOM_C

// Called by apply_damage for brute and burn hits.
/mob/living/human/handle_suit_punctures(var/damtype, var/damage, var/def_zone)
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	if (!istype(S) || damage < SUIT_HIT_MIN_DAMAGE)
		return ..()
	if (S.wear_down(damage / 2))
		to_chat(src, SPAN_DANGER("Your pressure suit tears open!"))
	return ..()

// Crater rubble scrapes suits on foot on the ground storey.
/turf/floor/dirt/dust/regolith/crater/Entered(atom/movable/A, atom/OldLoc)
	..()
	var/mob/living/human/H = A
	if (!istype(H) || storey_of(H) != 0 || H.buckled || H.rover_cabin() || !prob(SUIT_RUBBLE_SCRAPE_CHANCE))
		return
	var/obj/item/clothing/suit/pressure_suit/S = H.wear_suit
	if (istype(S) && S.integrity > 0)
		if (S.wear_down(2))
			to_chat(H, SPAN_DANGER("Sharp rubble tears your pressure suit open!"))
		else
			to_chat(H, SPAN_WARNING("Sharp rubble scrapes your pressure suit."))

// Suit readout in the Status panel.
/mob/living/human/Stat()
	. = ..()
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	if (!. || !istype(S) || !client.shows_status_tab())
		return
	var/obj/item/pressure_tank/A = back
	var/suit_note = S.integrity <= 0 ? " (TORN)" : (S.integrity <= SUIT_LEAKY_INTEGRITY ? " (LEAKING)" : "")
	client.add_stat("<b>Suit integrity:</b>", "[round(S.integrity)]%[suit_note]")
	if (S.has_heater)
		var/cold_note = barren_cold_active() ? " (cold snap 2x)" : ""
		client.add_stat("<b>Suit heater:</b>", "[round(100 * S.heater_charge / SUIT_HEATER_SECONDS)]%[cold_note]")
	client.add_stat("<b>Suit air:</b>", istype(A) ? "[round(A.air_seconds / 60)] min" : "no tank")
	if (radiation > 0 || barren_flare_seconds > 0)
		client.add_stat("<b>Radiation:</b>", "[round(radiation, 0.1)] rad[barren_flare_seconds > 0 ? " (SOLAR FLARE)" : ""]")

#undef SUIT_HEATER_MIN_C
#undef SUIT_SERVICE_POWER_RATIO
