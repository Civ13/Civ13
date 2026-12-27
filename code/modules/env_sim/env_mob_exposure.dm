// ============================================================
// Environmental simulation - Human atmospheric & radiation exposure
// ------------------------------------------------------------
// Implements the 3 Civ13 exposure hook procs invoked from
// code/modules/space/outside_exposure.dm when core_hooks().env_sim_enabled()
// is active on the current z-level:
//   - /proc/env_atmos_exposure_step(mob/living/human/H, turf/T)
//   - /proc/env_atmos_temperature_c(turf/T, storey = 0)
//   - /proc/env_radiation_exposure_step(mob/living/human/H, turf/T)
// ============================================================

#define ENV_MOB_HYPOXIA_OXYLOSS 7
#define ENV_MOB_DROWN_OXYLOSS 8
#define ENV_MOB_VACUUM_BRUTE 4
#define ENV_MOB_LOWP_BRUTE 1.5
#define ENV_MOB_CO2_TOX 3
#define ENV_MOB_CO2_OXY 2
#define ENV_MOB_TOXIC_MULT 4
#define ENV_MOB_HIGHP_BRUTE 2
#define ENV_MOB_CRUSH_BRUTE_MIN 5
#define ENV_MOB_CRUSH_BRUTE_MAX 20
#define ENV_MOB_RESP_O2_MOL 0.01
#define ENV_MOB_SEALED_RAD_MULT 0.8

/// Returns an active breathing tank with oxygen carried or worn by H, or null.
/proc/env_human_breathing_tank(mob/living/human/H)
	if (!istype(H))
		return null
	var/obj/item/env_breathing_tank/T = H.back
	if (istype(T) && T.has_breathable_gas())
		return T
	T = H.belt
	if (istype(T) && T.has_breathable_gas())
		return T
	T = H.r_hand
	if (istype(T) && T.has_breathable_gas())
		return T
	T = H.l_hand
	if (istype(T) && T.has_breathable_gas())
		return T
	return null

/// Returns the maximum external hydrostatic pressure in kPa that a pressure suit withstands.
/proc/env_suit_pressure_rating_kpa(obj/item/clothing/suit/pressure_suit/S)
	if (!istype(S) || S.integrity <= 0)
		return ENV_PRESSURE_HIGH_KPA
	switch (S.depth_rating)
		if (SEA_ZONE_ABYSS)
			return 6500
		if (SEA_ZONE_DEEP)
			return 3500
		if (SEA_ZONE_OPEN)
			return 1200
		if (SEA_ZONE_SHELF)
			return 400
	return 350

/// Evaluates atmospheric, hydrostatic, and drowning exposure for H at T.
/// Returns FALSE when environmental simulation is disabled on T.z (preserving legacy fallback).
/proc/env_atmos_exposure_step(mob/living/human/H, turf/T)
	if (!istype(H) || !istype(T) || H.stat == DEAD)
		return FALSE
	if (!core_hooks().env_sim_enabled(T.z))
		return FALSE

	var/storey = storey_of(H)
	var/datum/env_zone/Z = env_zone_at(T, storey, TRUE)

	var/p_kpa = ENV_ONE_ATM_KPA
	var/o2_kpa = 21
	var/co2_kpa = 0
	var/toxic_kpa = 0
	var/water_fill = 0
	var/is_submerged = FALSE

	if (Z)
		p_kpa = Z.pressure_kpa()
		o2_kpa = Z.o2_kpa()
		co2_kpa = Z.co2_kpa()
		toxic_kpa = Z.toxic_kpa()
		water_fill = Z.water_fill()
		is_submerged = (water_fill >= ENV_WATER_DROWN_FILL)
		if (is_submerged)
			p_kpa = max(p_kpa, env_hydrostatic_kpa(T, storey))
	else
		var/datum/env_ambient_profile/P = env_profile_at(T, storey)
		if (!P)
			return FALSE
		is_submerged = P.is_liquid ? TRUE : FALSE
		if (is_submerged)
			p_kpa = max(P.hydrostatic_kpa, env_hydrostatic_kpa(T, storey))
			o2_kpa = 0
			co2_kpa = 0
			toxic_kpa = 0
			water_fill = 1
		else
			p_kpa = P.pressure_kpa
			o2_kpa = p_kpa * P.o2_frac
			co2_kpa = p_kpa * P.co2_frac
			toxic_kpa = p_kpa * P.toxic_frac
			water_fill = 0

	var/obj/item/env_breathing_tank/env_tank = env_human_breathing_tank(H)
	var/obj/item/clothing/suit/pressure_suit/suit = istype(H.wear_suit, /obj/item/clothing/suit/pressure_suit) ? H.wear_suit : null
	var/suit_intact = istype(suit) && suit.integrity > 0 && istype(H.head, /obj/item/clothing/head/pressure_helmet)
	var/pressure_sealed = H.pressure_suit_sealed()
	var/scuba_sealed = H.scuba_ready()
	var/has_sealed_suit = pressure_sealed || (suit_intact && istype(env_tank))
	var/has_breathing = pressure_sealed || scuba_sealed || istype(env_tank)

	var/air_hazardous = is_submerged || (o2_kpa < ENV_O2_MIN_KPA) || (p_kpa < ENV_PRESSURE_LOW_KPA) || (co2_kpa >= ENV_CO2_TOX_KPA) || (toxic_kpa >= ENV_TOXIC_WARN_KPA)
	if (air_hazardous)
		if (istype(env_tank))
			env_tank.consume_breath()
		else if (pressure_sealed)
			H.pressure_suit_breathe()
		else if (scuba_sealed)
			H.scuba_breathe(T)
	else if (Z && !has_breathing && Z.mol_o2 > ENV_MOB_RESP_O2_MOL * 2)
		Z.remove_specific_gas(ENV_MOB_RESP_O2_MOL, 0, 0, 0)
		Z.add_gas(0, 0, ENV_MOB_RESP_O2_MOL, 0, Z.temp_k)

	// 1. Underwater drowning
	if (is_submerged)
		var/drown_protected = has_sealed_suit || scuba_sealed || (istype(env_tank) && env_tank.mitigates_drowning)
		if (!drown_protected)
			H.losebreath = max(H.losebreath + 1, 1)
			H.adjustOxyLoss(ENV_MOB_DROWN_OXYLOSS)
			if (prob(15))
				to_chat(H, SPAN_DANGER("Water fills the compartment and cuts off your air."))

	// 2. Hypoxia (low O2 partial pressure)
	if (!is_submerged && o2_kpa < ENV_O2_MIN_KPA && !has_breathing)
		var/deficit = clamp((ENV_O2_MIN_KPA - o2_kpa) / ENV_O2_MIN_KPA, 0.25, 1)
		H.losebreath = max(H.losebreath + 1, 1)
		H.adjustOxyLoss(ENV_MOB_HYPOXIA_OXYLOSS * deficit)
		if (prob(10))
			to_chat(H, SPAN_DANGER("The air here is too thin to breathe."))

	// 3. Vacuum / low-pressure barotrauma
	if (!is_submerged && p_kpa < ENV_PRESSURE_LOW_KPA && !has_sealed_suit)
		var/tank_mitigates = istype(env_tank) && env_tank.mitigates_low_pressure
		if (p_kpa < ENV_PRESSURE_VACUUM_KPA)
			var/baro = tank_mitigates ? (ENV_MOB_VACUUM_BRUTE * 0.25) : ENV_MOB_VACUUM_BRUTE
			H.adjustBruteLoss(baro)
			if (!has_breathing)
				H.losebreath = max(H.losebreath + 1, 1)
				H.adjustOxyLoss(3)
			if (prob(12))
				to_chat(H, SPAN_DANGER("The low pressure tears at your lungs and skin."))
		else if (!tank_mitigates)
			H.adjustBruteLoss(ENV_MOB_LOWP_BRUTE)

	// 4. Hypercapnia (CO2) and toxic gas inhalation
	if (!is_submerged && !has_breathing)
		if (co2_kpa >= ENV_CO2_TOX_KPA)
			var/co2_scale = clamp((co2_kpa - ENV_CO2_TOX_KPA) / 10 + 1, 1, 3)
			H.adjustToxLoss(ENV_MOB_CO2_TOX * co2_scale)
			H.adjustOxyLoss(ENV_MOB_CO2_OXY)
			if (prob(12))
				to_chat(H, SPAN_WARNING("The air is heavy with carbon dioxide."))
		if (toxic_kpa >= ENV_TOXIC_WARN_KPA)
			var/tox_dmg = clamp(toxic_kpa * ENV_MOB_TOXIC_MULT, 1, 15)
			H.adjustToxLoss(tox_dmg)
			if (prob(15))
				to_chat(H, SPAN_DANGER("Toxic gas burns your lungs."))

	// 5. High-pressure / underwater hydrostatic crush
	if (p_kpa >= ENV_PRESSURE_HIGH_KPA)
		var/max_safe_kpa = ENV_PRESSURE_HIGH_KPA
		if (has_sealed_suit)
			max_safe_kpa = env_suit_pressure_rating_kpa(suit)
			if (istype(env_tank) && istype(suit) && suit.depth_rating > 0)
				max_safe_kpa = max(max_safe_kpa, env_tank.max_depth_kpa)
		else if (istype(env_tank) && env_tank.mitigates_drowning)
			max_safe_kpa = max(max_safe_kpa, min(env_tank.max_depth_kpa, 1200))

		if (p_kpa > max_safe_kpa)
			var/over_kpa = p_kpa - max_safe_kpa
			if (p_kpa >= ENV_PRESSURE_CRUSH_KPA)
				var/crush = clamp(ENV_MOB_CRUSH_BRUTE_MIN + (over_kpa / 300), ENV_MOB_CRUSH_BRUTE_MIN, ENV_MOB_CRUSH_BRUTE_MAX)
				if (istype(suit) && suit.integrity > 0)
					suit.wear_down(max(1, round(over_kpa / 250)))
					if (prob(20))
						to_chat(H, SPAN_WARNING("The surrounding pressure strains your suit."))
				H.adjustBruteLoss(crush)
				if (prob(15))
					to_chat(H, SPAN_DANGER("The surrounding pressure crushes against your body."))
			else
				H.adjustBruteLoss(ENV_MOB_HIGHP_BRUTE)

	return TRUE

/// Returns ambient or zone temperature in Celsius at (T, storey), or null when env_sim is disabled.
/proc/env_atmos_temperature_c(turf/T, storey = 0)
	if (!istype(T) || !core_hooks().env_sim_enabled(T.z))
		return null
	var/datum/env_zone/Z = env_zone_at(T, storey, TRUE)
	if (Z)
		var/tk = (Z.water_fill() >= ENV_WATER_DROWN_FILL) ? Z.water_temp_k : Z.temp_k
		return tk - 273.15
	var/datum/env_ambient_profile/P = env_profile_at(T, storey)
	if (!P)
		return null
	return P.temp_k - 273.15

/// Samples solar and local radiation at (T, storey_of(H)), applies suit shielding, routes dose into
/// Civ13's /mob/living/human/rad_act(), and returns the applied radiation dose.
/proc/env_radiation_exposure_step(mob/living/human/H, turf/T)
	if (!istype(H) || !istype(T) || H.stat == DEAD)
		return 0
	if (!core_hooks().env_sim_enabled(T.z))
		return 0
	var/list/sample = env_rad_sample_at(T, storey_of(H))
	if (!islist(sample))
		return 0
	var/rate = sample["total_rate"]
	if (!isnum(rate) || rate <= 0)
		return 0
	var/dose = rate
	var/obj/item/clothing/suit/pressure_suit/suit = istype(H.wear_suit, /obj/item/clothing/suit/pressure_suit) ? H.wear_suit : null
	if (H.pressure_suit_sealed() || (istype(suit) && suit.integrity > 0 && istype(H.head, /obj/item/clothing/head/pressure_helmet)))
		dose *= ENV_MOB_SEALED_RAD_MULT
	var/before_rad = H.radiation
	H.rad_act(dose)
	return max(0, H.radiation - before_rad)

#undef ENV_MOB_HYPOXIA_OXYLOSS
#undef ENV_MOB_DROWN_OXYLOSS
#undef ENV_MOB_VACUUM_BRUTE
#undef ENV_MOB_LOWP_BRUTE
#undef ENV_MOB_CO2_TOX
#undef ENV_MOB_CO2_OXY
#undef ENV_MOB_TOXIC_MULT
#undef ENV_MOB_HIGHP_BRUTE
#undef ENV_MOB_CRUSH_BRUTE_MIN
#undef ENV_MOB_CRUSH_BRUTE_MAX
#undef ENV_MOB_RESP_O2_MOL
#undef ENV_MOB_SEALED_RAD_MULT
