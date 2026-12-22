// ============================================================
// Fuel feed (Space Engineers-style vehicle plan, shared onboard cargo)
// ------------------------------------------------------------
// A fuel transfer pump (Combustion Engine) set aboard a frame vehicle joins
// her engine's tank to the store (vehicle_store.dm). When the engine's tank
// runs below a quarter, the pump tops it up from barrels, drums and reserve
// fuel tanks aboard holding a fuel the engine burns. Without a pump a crew
// member refuels by hand, as before. Fuel and power lines along a hitch let
// the pump draw from the vehicle hitched to her too (vehicle_tow.dm).
//
// The pump has no hand on it, so a barrel whose fitted lock holds gives it
// nothing. It looks for fuel only when the tank is low, at most every
// VEHICLE_FUEL_FEED_WAIT ticks, as the vehicle burns a tile's fuel.
// ============================================================

#define VEHICLE_FUEL_FEED_WAIT 50
#define VEHICLE_FUEL_FEED_LOW 0.25

/obj/structure/fuel_pump
	name = "fuel transfer pump"
	desc = "A small engine-driven pump with hose leads. Set it on a vehicle's floor: when her engine's tank runs below a quarter, it tops it up from barrels and reserve tanks aboard holding a fuel the engine burns. It cannot draw from a locked barrel."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "compressor"
	density = FALSE
	anchored = FALSE

/obj/structure/vehicleparts/axis
	var/tmp/next_fuel_feed = 0

/// Returns the fuel transfer pump aboard this vehicle, or null.
/obj/structure/vehicleparts/axis/proc/fuel_pump_aboard()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F) || !F.loc)
			continue
		for (var/obj/structure/fuel_pump/P in F.loc) // any storey: store_aboard() checks the storey
			if (store_aboard(P, F))
				return P
	return null

/// Tops up the engine's tank from the store when a pump is aboard and the tank is below a quarter. Returns the units moved.
/obj/structure/vehicleparts/axis/proc/fuel_feed(force = FALSE)
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !E.fueltank || !E.fueltank.reagents || !length(E.fuels))
		return 0
	var/datum/reagents/tank = E.fueltank.reagents
	if (tank.total_volume >= tank.maximum_volume * VEHICLE_FUEL_FEED_LOW)
		return 0
	if (!force && world.time < next_fuel_feed)
		return 0
	next_fuel_feed = world.time + VEHICLE_FUEL_FEED_WAIT
	if (!fuel_pump_aboard())
		return 0
	. = 0
	// Fuel and power lines reach the stores of the vehicles hitched to her (vehicle_tow.dm).
	var/list/sources = vehicle_store().Copy()
	for (var/obj/structure/vehicleparts/axis/partner in line_partners())
		sources |= partner.vehicle_store()
	for (var/obj/O in sources)
		if (O == E.fueltank || !O.reagents || !vehicle_store_open_to(O, null))
			continue
		for (var/F in E.fuels)
			var/space = tank.maximum_volume - tank.total_volume
			if (space <= 0)
				return
			var/have = O.reagents.get_reagent_amount(F)
			if (have <= 0)
				continue
			var/moved = O.reagents.trans_id_to(E.fueltank, F, min(have, space))
			if (moved)
				. += moved
	if (.)
		playsound(get_turf(E), 'sound/effects/refill.ogg', 30, TRUE)

#undef VEHICLE_FUEL_FEED_WAIT
#undef VEHICLE_FUEL_FEED_LOW
