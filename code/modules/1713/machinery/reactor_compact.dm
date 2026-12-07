// Compact sealed reactors (PR 8 of the nuclear and steam power plan).
//
// A sealed core of enriched fuel runs for twelve months of full power and is
// then swapped whole; nothing in it is handled by hand. Two machines use it:
//
// - The compact reactor is a skid-mounted heat source for places where fuel
//   is hard to bring: Antarctic stations, underwater bases, islands. Set
//   boilers against it, like any reactor.
// - The naval reactor plant is a ship's engine: a sealed core and a geared
//   steam turbine in one unit. It drives a ship like any engine, burning its
//   core only as hard as it is worked, and needs no fuel, air or furnace, so
//   it runs submerged. Swap its core while it is stopped.
// From 2026 cores run hotter: both give twice the power.

#define SEALED_CORE_LIFE 31104000 // twelve months of full power
#define COMPACT_HEAT 150 // kW
#define NAVAL_POWER 150
#define COMPACT_MODERN_FACTOR 2 // from the 2026 age
#define COMPACT_MODERN_AGE 9

/// Returns how many times their first rating compact reactors give in this world.
/proc/compact_reactor_factor()
	return (map && map.ordinal_age >= COMPACT_MODERN_AGE) ? COMPACT_MODERN_FACTOR : 1

/obj/item/reactor_fuel_element/sealed_core
	name = "sealed reactor core"
	desc = "A heavy welded canister holding a whole compact reactor core of enriched fuel. It is never opened: when it is spent the whole core is swapped."
	icon_state = "sealed_core"
	base_state = "sealed_core"
	w_class = ITEM_SIZE_HUGE
	life = SEALED_CORE_LIFE
	fuel_left = SEALED_CORE_LIFE

/obj/item/reactor_fuel_element/sealed_core/initial_cooling()
	return 7200

//////////////////////////////////////////////////////////////////////////////
// Compact reactor: a heat source for remote bases

/obj/structure/reactor_core/compact
	name = "compact reactor"
	desc = "A heavily shielded reactor on a skid, built around one sealed core that runs for a year of full power. Set boilers against it; grid-powered pumps carry its heat away after shutdown. Swap the core while it is shut down and cooled."
	icon_state = "compact_reactor"
	base_state = "compact_reactor"
	rated_heat = COMPACT_HEAT
	slots = 1
	fuel_type = /obj/item/reactor_fuel_element/sealed_core
	online_refuel = FALSE
	air_cooling = 15
	air_cooling_powered = 30
	powerneeded = 10
	meltdown_reach = 2

/obj/structure/reactor_core/compact/New()
	..()
	rated_heat = COMPACT_HEAT * compact_reactor_factor()

/obj/structure/reactor_core/compact/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/obj/structure/reactor_core/compact/verb/swap_core()
	set name = "Take Out Core"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated() || !can_refuel(L))
		return
	var/list/fuel = loaded_fuel()
	if (!fuel.len)
		to_chat(L, SPAN_WARNING("No core is loaded."))
		return
	for (var/obj/item/reactor_fuel_element/F in fuel)
		discharge(F)
	to_chat(L, SPAN_NOTICE("You hoist the core out of \the [src]."))

//////////////////////////////////////////////////////////////////////////////
// Naval reactor plant: a ship's engine

/obj/structure/engine/external/steam/nuclear
	name = "naval reactor plant"
	desc = "A ship's nuclear propulsion plant: a shielded reactor compartment around one sealed core, and a geared steam turbine. It needs no fuel, air or furnace, so it runs submerged, and its core lasts a year of full power, burning only as hard as the ship is driven. Swap the core while it is stopped."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "naval_reactor"
	maxpower = NAVAL_POWER
	weight = 400
	var/core_left = 0 // seconds of full-power running left in the loaded core; -1 with none loaded
	var/core_loaded = FALSE

/obj/structure/engine/external/steam/nuclear/New()
	..()
	defaultmaxpower = NAVAL_POWER * compact_reactor_factor()

/obj/structure/engine/external/steam/nuclear/after_load()
	. = ..()
	core_left = clamp(core_left, 0, SEALED_CORE_LIFE)

/// A sealed core needs no boiler or steam line.
/obj/structure/engine/external/steam/nuclear/uses_boiler_steam()
	return FALSE

/obj/structure/engine/external/steam/nuclear/fluid_demand_tier()
	return 0

/obj/structure/engine/external/steam/nuclear/external_heat_power(draw = TRUE)
	if (!core_loaded || core_left <= 0)
		return 0
	if (draw)
		// Burns a second of running, scaled by how hard it is worked.
		var/load = defaultmaxpower > 0 ? clamp(currentpower / defaultmaxpower, 0.1, 1) : 1
		core_left = max(0, core_left - load)
	return defaultmaxpower

/obj/structure/engine/external/steam/nuclear/update_icon()
	..()
	icon = initial(icon)
	icon_state = on ? "naval_reactor_on" : "naval_reactor"

/obj/structure/engine/external/steam/nuclear/examine(mob/user, distance)
	..(user, distance)
	if (!core_loaded)
		to_chat(user, SPAN_WARNING("No core is loaded."))
	else if (core_left <= 0)
		to_chat(user, SPAN_WARNING("Its core is spent. Stop it and swap the core."))
	else
		to_chat(user, SPAN_NOTICE("Its core has about [round(core_left / 86400)] days of full-power running left."))

/obj/structure/engine/external/steam/nuclear/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/reactor_fuel_element/sealed_core))
		var/obj/item/reactor_fuel_element/sealed_core/C = W
		if (on)
			to_chat(user, SPAN_WARNING("Stop \the [src] before swapping its core."))
			return
		if (core_loaded)
			to_chat(user, SPAN_WARNING("A core is already loaded. Take it out first."))
			return
		if (C.fuel_left <= 0)
			to_chat(user, SPAN_WARNING("\The [C] is spent."))
			return
		if (!do_after(user, 50, src) || core_loaded || on)
			return
		core_left = C.fuel_left
		core_loaded = TRUE
		qdel(C)
		user.visible_message(SPAN_NOTICE("[user] lowers a sealed core into \the [src]."), SPAN_NOTICE("You seat the sealed core."))
		return
	return ..()

/obj/structure/engine/external/steam/nuclear/verb/take_out_core()
	set name = "Take Out Core"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated() || !core_loaded)
		return
	if (on)
		to_chat(L, SPAN_WARNING("Stop \the [src] first."))
		return
	if (!do_after(L, 50, src) || !core_loaded || on)
		return
	var/obj/item/reactor_fuel_element/sealed_core/C = new(get_turf(src))
	C.fuel_left = core_left
	if (C.fuel_left <= 0)
		C.cooling_left = C.initial_cooling()
	C.update_icon()
	core_loaded = FALSE
	core_left = 0
	to_chat(L, SPAN_NOTICE("You hoist the core out of \the [src]."))

#undef SEALED_CORE_LIFE
#undef COMPACT_HEAT
#undef NAVAL_POWER
#undef COMPACT_MODERN_FACTOR
#undef COMPACT_MODERN_AGE
