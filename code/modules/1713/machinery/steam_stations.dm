// Steam power stations (PR 2 of the nuclear and steam power plan).
//
// Builds on the boilers in steam_power.dm:
// - a turbo-alternator turns boiler steam straight into grid power;
// - a steam turbine drives line shafts and workshop machines;
// - a cooling tower condenses steam away from open water, using make-up water;
// - a boiler firebox burns fuel fast for big boilers;
// - a geothermal well head heats boilers for free on hot ground;
// - a supercritical boiler takes a very big fire, but its feedwater controls need grid power.

#define TURBINE_RATING 200 // kW a turbo-alternator gives at most
#define TURBINE_BACK_PRESSURE 0.6 // share of the steam's work a turbine gets without a condenser
#define STEAM_TURBINE_DRAW 12 // kW-seconds of steam a shaft turbine uses each second
#define STEAM_DRAW_MAX_STEP 5 // seconds of steam drawn in one go at most
#define COOLING_TOWER_WATER 1000
#define COOLING_TOWER_MAKEUP 0.15 // make-up water lost per unit of water condensed
#define SEALED_CONDENSER_RETURN 0.98 // share of boiled water a sealed condenser returns
#define GEOTHERMAL_HEAT 40 // kW a well head gives on hot ground
#define GEOTHERMAL_LAVA_REACH 3
#define SUPERCRITICAL_CONTROL_POWER 5 // kW its feedwater controls draw

//////////////////////////////////////////////////////////////////////////////
// Turbo-alternator: steam to the cable grid.

/obj/structure/civ_generator/steam_turbine
	name = "turbo-alternator"
	desc = "A steam turbine coupled to an alternator on one bedplate. Set it beside a boiler or on its steam line and cable it, and it turns steam into grid power. It gets far more from the steam with a condenser on the line."
	icon = 'icons/obj/steam_power.dmi'
	icon_state = "turbo_alternator"
	min_age = 5

/obj/structure/civ_generator/steam_turbine/New()
	..()
	fluid_mark_dirty()

/obj/structure/civ_generator/steam_turbine/Destroy()
	fluid_mark_dirty()
	return ..()

// A pipe member, so a boiler down the steam line feeds it.
/obj/structure/civ_generator/steam_turbine/fluid_demand_tier()
	return anchored ? FLUID_TIER_SINK : 0

/// Returns the share of the steam's work this turbine turns into power.
/obj/structure/civ_generator/steam_turbine/proc/conversion()
	return steam_condenser_for(src) ? 1 : TURBINE_BACK_PRESSURE

/obj/structure/civ_generator/steam_turbine/rated_output()
	return round(min(TURBINE_RATING, steam_available_for(src) * conversion()), 0.1)

/obj/structure/civ_generator/steam_turbine/settle_generation()
	if (retired || output_epoch == round(world.time / 10))
		return
	..()
	// Spend the steam behind this second's output, once per second.
	if (output_power > 0)
		var/used = steam_draw_for(src, output_power / conversion())
		if (used <= 0)
			stop_generation()
	update_icon()

/obj/structure/civ_generator/steam_turbine/update_icon()
	icon_state = (enabled && output_power > 0) ? "turbo_alternator_on" : "turbo_alternator"

/obj/structure/civ_generator/steam_turbine/examine(mob/user)
	..()
	to_chat(user, steam_condenser_for(src) ? "A condenser takes its exhaust." : "It exhausts to the air: a condenser on the line would give [round(100 / TURBINE_BACK_PRESSURE - 100)]% more.")

//////////////////////////////////////////////////////////////////////////////
// Steam turbine: steam to line shafts.

/obj/structure/workshop_machine/mover/steam_turbine
	name = "steam turbine"
	desc = "A bladed rotor in a steel casing, spun by steam from a boiler beside it or along its steam line. It drives the fastened machines next to it, or a line shaft, very fast and smoothly, but with little torque at a time."
	icon = 'icons/obj/steam_power.dmi'
	icon_state = "steam_turbine"
	base_state = "steam_turbine"
	drive_factor = 0.3
	drive_capacity = 24
	drive_torque = 900
	flammable = FALSE
	var/tmp/last_steam_draw = 0

/obj/structure/workshop_machine/mover/steam_turbine/New()
	..()
	fluid_mark_dirty()

/obj/structure/workshop_machine/mover/steam_turbine/Destroy()
	fluid_mark_dirty()
	return ..()

/obj/structure/workshop_machine/mover/steam_turbine/persistence_runtime_var(key)
	return key == "last_steam_draw" || ..()

/obj/structure/workshop_machine/mover/steam_turbine/fluid_demand_tier()
	return anchored ? FLUID_TIER_SINK : 0

/obj/structure/workshop_machine/mover/steam_turbine/idle_reason()
	var/seconds = last_steam_draw ? clamp((world.time - last_steam_draw) / 10, 0, STEAM_DRAW_MAX_STEP) : 0
	last_steam_draw = world.time
	if (steam_available_for(src) <= 0)
		return "No steam reaches it. Set it beside a fired boiler or on the boiler's steam line."
	steam_draw_for(src, max(1, seconds * STEAM_TURBINE_DRAW))
	return null

//////////////////////////////////////////////////////////////////////////////
// Cooling tower: a condenser that needs no open water.

/obj/structure/steam_condenser/cooling_tower
	name = "cooling tower"
	desc = "A tall concrete tower that cools spent steam in a draught of air. It works like a condenser anywhere, but some of the water drifts away as vapour, so keep it topped up with water by bucket or pipe."
	icon_state = "cooling_tower"
	var/water = 0

/obj/structure/steam_condenser/cooling_tower/working()
	return anchored && isturf(loc) && !QDELETED(src) && water > 0

/obj/structure/steam_condenser/cooling_tower/condense(amount)
	water = max(0, water - amount * COOLING_TOWER_MAKEUP)

/obj/structure/steam_condenser/cooling_tower/after_load()
	. = ..()
	water = clamp(water, 0, COOLING_TOWER_WATER)

/obj/structure/steam_condenser/cooling_tower/fluid_demand(id)
	return (id == "water" && anchored) ? max(0, COOLING_TOWER_WATER - water) : 0

/obj/structure/steam_condenser/cooling_tower/fluid_receive(id, amount, data)
	var/taken = min(amount, fluid_demand(id))
	if (taken <= 0)
		return 0
	water += taken
	return taken

/obj/structure/steam_condenser/cooling_tower/condenser_status()
	return water > 0 ? SPAN_NOTICE("Its basin holds [round(water)] of [COOLING_TOWER_WATER] units of water.") : SPAN_WARNING("Its basin is dry; it cools nothing.")

/obj/structure/steam_condenser/cooling_tower/attackby(obj/item/W, mob/user)
	if (W.reagents && W.reagents.get_reagent_amount("water") >= 1 && W.is_open_container())
		var/transfer = min(COOLING_TOWER_WATER - water, W.reagents.get_reagent_amount("water"))
		if (transfer <= 0)
			to_chat(user, SPAN_WARNING("\The [src]'s basin is full."))
			return
		W.reagents.remove_reagent("water", transfer)
		water += transfer
		to_chat(user, SPAN_NOTICE("You pour [round(transfer)] units of water into \the [src]'s basin."))
		return
	return ..()

//////////////////////////////////////////////////////////////////////////////
// Sealed condenser: a space station's, with no water or air outside to cool it.

/obj/structure/steam_condenser/sealed
	name = "sealed condenser"
	desc = "A condenser cooled by a closed loop that carries the heat out to radiator panels on the hull. It needs no open water and gives nearly all the water back to the steam generators."

/obj/structure/steam_condenser/sealed/working()
	return anchored && isturf(loc) && !QDELETED(src)

/obj/structure/steam_condenser/sealed/water_return()
	return SEALED_CONDENSER_RETURN

/obj/structure/steam_condenser/sealed/condenser_status()
	return SPAN_NOTICE("Its closed cooling loop is running.")

//////////////////////////////////////////////////////////////////////////////
// Boiler firebox: a big, hungry fire.

/obj/structure/heatsource/boiler_firebox
	name = "boiler firebox"
	desc = "A brick-lined firebox with a forced draught. It takes any fuel an iron furnace takes but burns it four times as fast, and throws four times the heat into a boiler beside it."
	icon = 'icons/obj/steam_power.dmi'
	burn_rate = 4
	heat_output = 60

//////////////////////////////////////////////////////////////////////////////
// Geothermal well head: free heat on hot ground.

/obj/structure/geothermal_well
	name = "geothermal well head"
	desc = "A cased bore with a valve head, sunk into hot rock. On hot ground, hot deep ground or near lava, it brings up steam and scalding water that heat a boiler beside it, with no fuel at all."
	icon = 'icons/obj/steam_power.dmi'
	icon_state = "geothermal_well"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

/// Returns TRUE when the well head stands on hot deep ground or within reach of lava.
/obj/structure/geothermal_well/proc/hot_ground()
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	if (istype(T, /turf/floor/dirt/underground/hot))
		return TRUE
	// Hot or scalding ground on the continents (geothermal_ground.dm).
	if (geothermal_heat_at(T) >= 2)
		return TRUE
	for (var/turf/N in range(GEOTHERMAL_LAVA_REACH, T))
		// Lava led here in a trench does as well as a crater's (liquids/loose_liquid.dm).
		if (istype(N, /turf/floor/lava) || liquid_lava_at(N))
			return TRUE
	return FALSE

/obj/structure/geothermal_well/boiler_heat_output()
	return (anchored && hot_ground()) ? GEOTHERMAL_HEAT : 0

/obj/structure/geothermal_well/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, hot_ground() ? SPAN_NOTICE("Steam hisses at its valve: the rock below is hot.") : SPAN_WARNING("The rock below is cold. It needs hot ground, hot deep ground or lava nearby."))

/obj/structure/geothermal_well/update_icon()
	icon_state = (anchored && hot_ground()) ? "geothermal_well_on" : "geothermal_well"

/obj/structure/geothermal_well/New()
	..()
	update_icon()

/obj/structure/geothermal_well/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (timed_toggle_anchor(user))
			update_icon()
		return
	return ..()

//////////////////////////////////////////////////////////////////////////////
// Supercritical boiler: the biggest fire, run by powered controls.

/obj/structure/steam_boiler/supercritical
	name = "supercritical boiler"
	desc = "A once-through boiler: feedwater is driven through its tubes past the point where water and steam are one. It takes a huge fire and gives the most steam of any boiler, but holds almost no water, and its feedwater controls need grid power or it shuts its fires out."
	icon_state = "supercritical_boiler"
	base_state = "supercritical_boiler"
	water_max = 100
	steam_max = 1500
	heat_max = 360
	efficiency = 2
	powerneeded = SUPERCRITICAL_CONTROL_POWER

/obj/structure/steam_boiler/supercritical/heat_input()
	if (!draw_cable_power())
		return 0
	return ..()

/obj/structure/steam_boiler/supercritical/Destroy()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	return ..()

/obj/structure/steam_boiler/supercritical/after_load()
	. = ..()
	powered = FALSE

/obj/structure/steam_boiler/supercritical/persistence_runtime_var(key)
	return key == "powered" || ..()

/obj/structure/steam_boiler/supercritical/examine(mob/user, distance)
	..(user, distance)
	if (!powersource)
		to_chat(user, SPAN_WARNING("Its feedwater controls are not cabled to the grid."))

/obj/structure/steam_boiler/supercritical/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

#undef TURBINE_RATING
#undef TURBINE_BACK_PRESSURE
#undef STEAM_TURBINE_DRAW
#undef STEAM_DRAW_MAX_STEP
#undef COOLING_TOWER_WATER
#undef COOLING_TOWER_MAKEUP
#undef SEALED_CONDENSER_RETURN
#undef GEOTHERMAL_HEAT
#undef GEOTHERMAL_LAVA_REACH
#undef SUPERCRITICAL_CONTROL_POWER
