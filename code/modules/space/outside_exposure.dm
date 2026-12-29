// ============================================================
// Outside exposure (space settlement)
// ------------------------------------------------------------
// The two turf hooks in barren_world.dm are read here, once per human life
// tick, by the breathing and temperature steps the mob already runs. No
// process scans turfs. On every shipped map both hooks answer "ordinary
// ground", so nothing changes until a barren region exists.
//
// A sealed pressure suit (pressure_suits.dm) keeps the outside out: the
// wearer breathes from the tank and the heater holds room temperature.
// Anyone else on unbreathable ground suffocates at HABITAT_SUFFOCATE_OXYLOSS
// per tick, which knocks a conscious person out in about a minute (decision
// D4) rather than killing them at once, so crewmates can drag them inside.
// Surface hazards (surface_hazards.dm) act on people on open ground here, and
// a sealed rover cabin (surface_rovers.dm) stands in for the ground's air.
// ============================================================

// TRUE while a sealed suit with air keeps the outside out.
/// Returns TRUE when this human is sealed against the outside, by a pressure suit.
/mob/living/human/proc/sealed_against_outside()
	return pressure_suit_sealed()

// The temperature this ground imposes on someone standing in the open, or
// null to keep the ordinary weather and climate temperature.
/// Returns the temperature in Celsius this human feels at turf T outside, or null when there is no outside.
/mob/living/human/proc/outside_temperature_c(turf/T)
	if (!istype(T))
		return null
	var/self_contained = istype(T, /turf/floor/lander_deck) || istype(T, /turf/floor/habitat)
	if (!self_contained)
		var/datum/habitat_ledger/shelter = !isturf(loc) ? sheltering_cabin() : rover_cabin()
		if (shelter && shelter.breathable())
			return shelter.temperature
		if (core_hooks().env_sim_enabled(T.z))
			var/env_c = env_atmos_temperature_c(T, storey_of(src))
			if (!isnull(env_c))
				if (T.barren_open_ground() && barren_cold_active())
					env_c = min(env_c, barren_ambient_c())
				return sealed_against_outside() ? pressure_suit_temperature_c(env_c) : env_c
	var/ambient = T.outside_ambient_c(src)
	if (isnull(ambient))
		return null
	var/datum/habitat_ledger/cabin = T.outside_air_breathable(src) ? null : rover_cabin()
	if (cabin)
		if (cabin.breathable())
			return cabin.temperature
		ambient = cabin.temperature
	if (!sealed_against_outside())
		return ambient
	return pressure_suit_temperature_c(ambient)

// One breath on this ground. Returns TRUE when the air could not be breathed.
/// Applies one step of outside exposure (air, cold and hazards) to this human at T. Returns FALSE when nothing happened.
/mob/living/human/proc/outside_exposure_step(turf/T)
	if (!istype(T) || stat == DEAD)
		return FALSE
	var/self_contained = istype(T, /turf/floor/lander_deck) || istype(T, /turf/floor/habitat)
	// A sealed rover cabin (surface_rovers.dm) or craft interior shelters and holds its own air.
	var/obj/structure/vehicleparts/axis/car/rover_sealed/rover = self_contained ? null : rover_axis()
	var/datum/habitat_ledger/cabin = null
	if (rover)
		if (core_hooks().env_sim_enabled(T.z) || !T.outside_air_breathable(src))
			cabin = rover.cabin()
	else if (!self_contained && !isturf(loc))
		if (core_hooks().env_sim_enabled(T.z) || !T.outside_air_breathable(src))
			cabin = sheltering_cabin()
	if (cabin)
		if (rover && rover.cabin_breaches() && T.barren_open_ground())
			barren_hazard_exposure(T)
		if (cabin.breathable())
			return FALSE
	if (!self_contained && core_hooks().env_sim_enabled(T.z))
		if (T.barren_open_ground())
			barren_hazard_exposure(T)
		env_radiation_exposure_step(src, T)
		return env_atmos_exposure_step(src, T)
	if (!cabin)
		if (T.barren_open_ground())
			barren_hazard_exposure(T)
		T.compartment_breath(storey_of(src)) // compartments.dm: this breath uses the room's oxygen
		if (T.outside_air_breathable(src))
			return FALSE
	if (sealed_against_outside())
		pressure_suit_breathe()
		return FALSE
	losebreath = max(losebreath + 1, 1)
	adjustOxyLoss(HABITAT_SUFFOCATE_OXYLOSS)
	if (prob(8))
		to_chat(src, SPAN_DANGER("There is nothing to breathe out here!"))
	return TRUE
