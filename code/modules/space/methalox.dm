// ============================================================
// Methane-oxygen propellant (orbital stations, stage D)
// ------------------------------------------------------------
// Methalox is a cleaner rocket fuel than the hydrazine mix. It can be made
// two ways:
//
// - In a chemistry lab: carbon dioxide and hydrogen give methane, and methane
//   with oxygen gives methalox.
// - In a methalox plant, which cracks water ice like the propellant plant
//   (self_sufficiency.dm) and joins it with carbon dioxide. On Mars it draws
//   the CO2 from the open air; inside a habitat module, anywhere, it takes the
//   CO2 the crew breathe out of the module's air, so it also helps the
//   scrubber.
//
// The reusable rocket and the cargo freighter burn it; on methalox the
// reusable booster wears half as much (orbit_reusable.dm). A craft's tank
// holds one fuel at a time (crewed_lander.fuels in lander.dm).
// ============================================================

// CO2 (ledger units) one batch of methalox takes from a module's air.
#define METHALOX_CO2_PER_BATCH 1
#define PROPELLANT_HOSE_WATER_PER_ICE 20
#define PROPELLANT_HOSE_ICE_MAX 100

/datum/reagent/methane
	name = "Methane"
	id = "methane"
	description = "A light, odourless fuel gas, kept cold and under pressure as a liquid."
	taste_description = "nothing at all"
	reagent_state = GAS
	color = "#d8e8f0"

/datum/reagent/methane/touch_mob(var/mob/living/L, var/amount)
	if (istype(L))
		L.adjust_fire_stacks(amount / 4)

/datum/reagent/methalox
	name = "Methalox"
	id = "methalox"
	description = "Liquid methane and liquid oxygen, a clean-burning rocket propellant."
	taste_description = "frost"
	reagent_state = LIQUID
	color = "#b8d0f8"

/datum/reagent/methalox/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.adjustToxLoss(3 * removed)

/datum/reagent/methalox/touch_mob(var/mob/living/L, var/amount)
	if (istype(L))
		L.adjust_fire_stacks(amount / 2)

/datum/chemical_reaction/methane
	name = "Methane"
	id = "methane"
	result = "methane"
	required_reagents = list("carbon_dioxide" = 1, "hydrogen" = 4)
	result_amount = 1

/datum/chemical_reaction/methalox
	name = "Methalox"
	id = "methalox"
	result = "methalox"
	required_reagents = list("methane" = 1, "oxygen" = 2)
	result_amount = 3

// ---------------------------------------------------------------- plant

/obj/structure/reagent_dispensers/propellant_plant/methalox
	name = "methalox plant"
	desc = "Cracks water ice and joins the hydrogen with carbon dioxide into methane, then chills it with the oxygen into methalox. On Mars it breathes the open air; inside a habitat module it takes the CO2 the crew breathe out. Load ice, cable it, and draw methalox with a container."
	product = "methalox"
	product_name = "Methalox"

/obj/structure/reagent_dispensers/propellant_plant/methalox/examine(mob/user)
	..()
	var/source = co2_source()
	if (source == "air")
		to_chat(user, SPAN_NOTICE("It draws carbon dioxide from the open air."))
	else if (istype(source, /datum/habitat_ledger) || istype(source, /datum/env_zone))
		to_chat(user, SPAN_NOTICE("It takes carbon dioxide from the room's air."))
	else
		to_chat(user, SPAN_WARNING("There is no carbon dioxide here. Set it up inside a crewed habitat room, or outside on Mars."))

// Where the CO2 comes from: "air" on open Martian ground, the module's or
// sealed printed room's ledger/zone indoors, or null.
/// Returns the carbon dioxide source for the plant: a module/compartment ledger, an env_sim zone, the barren air, or null.
/obj/structure/reagent_dispensers/propellant_plant/methalox/proc/co2_source()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	var/obj/structure/habitat_core/C = habitat_core_of(src)
	if (C)
		return C.air()
	if (core_hooks().env_sim_enabled(T.z))
		var/datum/env_zone/Z = env_zone_at(T, storey_of(src), TRUE)
		if (Z && Z.sealed && !length(Z.breach_portals()))
			return Z
	else if (compartments_enabled())
		var/datum/compartment/R = compartment_of(src)
		if (R && !R.breaches)
			return R.air()
	if (istype(T, /turf/floor/habitat) || istype(T, /turf/floor/printed))
		return null
	if (barren_world() && !moon_world() && !orbit_world())
		return "air"
	return null

/obj/structure/reagent_dispensers/propellant_plant/methalox/feedstock_ready()
	var/source = co2_source()
	if (source == "air")
		return TRUE
	if (istype(source, /datum/env_zone))
		var/datum/env_zone/Z = source
		return Z.mol_co2 >= METHALOX_CO2_PER_BATCH
	var/datum/habitat_ledger/L = source
	return istype(L) && L.co2 >= METHALOX_CO2_PER_BATCH

/obj/structure/reagent_dispensers/propellant_plant/methalox/use_feedstock()
	var/source = co2_source()
	if (istype(source, /datum/env_zone))
		var/datum/env_zone/Z = source
		Z.remove_specific_gas(0, 0, METHALOX_CO2_PER_BATCH, 0)
		return
	var/datum/habitat_ledger/L = source
	if (istype(L))
		L.scrub_co2(METHALOX_CO2_PER_BATCH)

// ---------------------------------------------------------------- hoses (tank_transfer.dm)

/obj/structure/reagent_dispensers/propellant_plant/var/water_buffer = 0

/obj/structure/reagent_dispensers/propellant_plant/hose_fits()
	return TRUE

/obj/structure/reagent_dispensers/propellant_plant/hose_kind()
	return product

/obj/structure/reagent_dispensers/propellant_plant/hose_level(id)
	return id == product && reagents ? reagents.get_reagent_amount(product) : 0

/obj/structure/reagent_dispensers/propellant_plant/hose_room(id)
	if (id != "water")
		return 0
	return max(0, (PROPELLANT_HOSE_ICE_MAX - ice) * PROPELLANT_HOSE_WATER_PER_ICE - water_buffer)

/obj/structure/reagent_dispensers/propellant_plant/hose_move(id, amount)
	if (id == product && amount < 0 && reagents)
		reagents.remove_reagent(product, -amount)
		return
	if (id == "water" && amount > 0)
		water_buffer += amount
		var/added = min(PROPELLANT_HOSE_ICE_MAX - ice, round(water_buffer / PROPELLANT_HOSE_WATER_PER_ICE))
		if (added > 0)
			ice += added
			water_buffer = max(0, water_buffer - added * PROPELLANT_HOSE_WATER_PER_ICE)

#undef METHALOX_CO2_PER_BATCH
#undef PROPELLANT_HOSE_WATER_PER_ICE
#undef PROPELLANT_HOSE_ICE_MAX
