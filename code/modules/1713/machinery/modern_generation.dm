// Modern electrical sources. One scheduler owns updates; no machine sleepers.
#define CIV_GENERATOR_LIMIT 128

var/global/list/civ_generators = list()

// A portable generator is crafted as its carried item (portable_generators.dm)
// and gated like the generator it sets down into.
/// Returns the generator type a crafted result_type stands for: the deployed type of a portable generator item, else result_type itself.
/proc/civ_generation_built_type(result_type)
	if (ispath(result_type, /obj/item/portable_generator))
		var/obj/item/portable_generator/I = result_type
		return initial(I.deploy_type)
	return result_type

// Earliest map age for a generator type; renewables set their own min_age.
/// Returns the minimum map age needed to build the generator type result_type.
/proc/civ_generation_min_age(result_type)
	result_type = civ_generation_built_type(result_type)
	if (ispath(result_type, /obj/structure/civ_generator))
		var/obj/structure/civ_generator/G = result_type
		return initial(G.min_age)
	return 8

// These ordinary renewables already have specific crafting research. Match exact
// types so special variants do not inherit the Persistence exception.
/proc/civ_generation_research_only(result_type)
	if (!map || !map.persistence)
		return FALSE
	switch (result_type)
		if (/obj/structure/civ_generator/wind/charger, /obj/structure/civ_generator/wind/turbine, /obj/structure/civ_generator/waterwheel, /obj/structure/civ_generator/hydro_turbine, /obj/structure/civ_generator/solar, /obj/structure/civ_generator/solar/panel)
			return TRUE
	return FALSE

/obj/structure/civ_generator/proc/operating_era_allowed()
	return map && (persistence_era_gate_waived() || map.ordinal_age >= min_age || civ_generation_research_only(type))

/// Returns TRUE when this generation type is available under the map's progression rules.
/proc/civ_generation_era(result_type)
	result_type = civ_generation_built_type(result_type)
	return !(ispath(result_type, /obj/structure/civ_generator) || ispath(result_type, /obj/structure/reactor_fuel_processor)) || persistence_era_gate_waived() || civ_generation_research_only(result_type) || (map && map.ordinal_age >= civ_generation_min_age(result_type))

/// Returns TRUE when H may build the generation structure result_type.
/proc/civ_generation_can_build(mob/living/human/H, result_type)
	var/built_type = civ_generation_built_type(result_type)
	if (!(ispath(built_type, /obj/structure/civ_generator) || ispath(built_type, /obj/structure/reactor_fuel_processor)))
		return TRUE
	if (H && H.stat == CONSCIOUS && H.getStat("crafting") >= 105 && demonstration_kit_allowed(H, "[result_type]"))
		return TRUE // a crude experimental build for a demonstration (demonstrations.dm)
	return H && H.stat == CONSCIOUS && civ_generation_era(built_type) && H.getStat("crafting") >= 105 && crafting_node_allowed(H, get_recipe_node_req("[result_type]"))

/obj/structure/civ_generator
	name = "electrical generator"
	anchored = TRUE
	density = TRUE
	var/enabled = FALSE
	var/min_age = 8 // map.ordinal_age needed to build and run this source.
	var/tmp/registered = FALSE
	var/tmp/retired = FALSE
	var/tmp/output_power = 0
	var/tmp/output_until = 0
	var/tmp/output_epoch = -1
	var/tmp/charge_power = 0

/obj/structure/civ_generator/New()
	..()
	register_generator()

/// Registers the generator in the global list, within the limit. Returns TRUE when registered.
/obj/structure/civ_generator/proc/register_generator()
	if (registered || retired || civ_generators.len >= CIV_GENERATOR_LIMIT)
		return registered
	civ_generators |= src
	registered = TRUE
	return TRUE

/// Returns TRUE when the generator is anchored and connected to its cable.
/obj/structure/civ_generator/proc/connected()
	return !retired && registered && anchored && isturf(loc) && powersource && isturf(powersource.loc) && powersource.loc == loc && (src in powersource.connections)

/// Stops generation and clears its output.
/obj/structure/civ_generator/proc/stop_generation()
	enabled = FALSE
	output_power = 0
	output_until = 0
	// Keep this interval's charge ledger: toggling cannot mint another budget.

/// Stops generation and detaches the generator from its cable.
/obj/structure/civ_generator/proc/disconnect_generation()
	stop_generation()
	if (powersource)
		var/obj/structure/cable/CB = powersource
		CB.connections -= src
		CB.power_consumers -= src
		SET_LAZY(powersource, null)
		CB.rebuild_supply()
		CB.update_power_leads()

/// Retires the generator permanently and removes it from the list.
/obj/structure/civ_generator/proc/retire_generator()
	if (retired)
		return
	retired = TRUE
	civ_generators -= src
	registered = FALSE
	disconnect_generation()

/obj/structure/civ_generator/Destroy()
	retire_generator()
	return ..()

/obj/structure/civ_generator/Del()
	retire_generator()
	..()

/obj/structure/civ_generator/Move()
	var/atom/previous = loc
	. = ..()
	if (. && loc != previous)
		disconnect_generation()

/obj/structure/civ_generator/forceMove(atom/destination, special_event)
	var/atom/previous = loc
	. = ..()
	// A craft carries its wiring whole (craft/rigid_move.dm).
	if (. && loc != previous && !craft_carrying())
		disconnect_generation()

/obj/structure/civ_generator/persistence_runtime_var(key)
	return (key in list("enabled", "registered", "retired", "output_power", "output_until", "output_epoch", "charge_power", "powersource_ref", "min_age")) || ..()

/obj/structure/civ_generator/after_load()
	..()
	disconnect_generation()
	output_epoch = -1
	charge_power = 0
	// Constructors register the restored instance, but never start output.
	register_generator()
	// Rejoin the cable on this tile; the generator stays off until enabled.
	SET_LAZY(powersource, restored_port_cable(src))
	if (powersource)
		powersource.rebuild_supply()

/// Returns the rated output of the generator. Zero by default.
/obj/structure/civ_generator/proc/rated_output()
	return 0

/obj/structure/civ_generator/examine(mob/user)
	..()
	to_chat(user, "Generator: [enabled ? "enabled" : "off"]. Available output: [power_text(available_output())]. Maximum: [power_text(rated_output())].")
	source_current_examine(user)

/obj/structure/civ_generator/attack_hand(mob/user)
	if (!registered || !connected() || !operating_era_allowed())
		to_chat(user, "Secure and cable this generator first. The shared registry supports at most 128 generators.")
		return
	if (enabled)
		stop_generation()
	else
		enabled = TRUE
	// Enabling never resets an already spent interval or issues instant output.
	powersource.rebuild_supply()
	to_chat(user, "Generator [enabled ? "enabled" : "off"].")

/obj/structure/civ_generator/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (powersource)
			to_chat(user, "Cut the cable first.")
			return
		stop_generation()
		anchored = !anchored
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (!anchored || powersource || !registered)
			return
		var/obj/item/stack/cable_coil/CC = W
		var/obj/structure/cable/CB = CC.place_turf(get_turf(src), user, turn(get_dir(user, src), 180))
		if (!CB)
			return
		SET_LAZY(powersource, CB)
		CB.connections |= src
		for (var/obj/structure/cable/N in range(1, CB))
			if (N != CB && CB.same_wiring_domain(N) && N.z == CB.z && N.cable_color == CB.cable_color && N.tiledir == CB.tiledir && ((CB.tiledir == "horizontal" && N.y == CB.y) || (CB.tiledir == "vertical" && N.x == CB.x)))
				CB.connections |= N
				N.connections |= CB
		CB.rebuild_supply()
		return
	..()

/// Settles the generator's output for the current second, once per second.
/obj/structure/civ_generator/proc/settle_generation()
	var/epoch = round(world.time / 10)
	if (retired || output_epoch == epoch)
		return
	output_epoch = epoch
	charge_power = 0
	output_power = 0
	output_until = 0
	if (!enabled || !connected() || !operating_era_allowed())
		return
	output_power = max(0, rated_output())
	// A delayed scheduler expires output rather than backfilling missed energy.
	// The second's leeway keeps last second's output up until this source settles
	// again: without it the first source to settle found all the others expired,
	// and the grid shed its loads.
	output_until = world.time + 20
	powersource.rebuild_supply()

/// Returns the output still available this second, or 0 when it cannot supply.
/obj/structure/civ_generator/proc/available_output()
	if (!enabled || !connected() || !operating_era_allowed() || world.time >= output_until)
		return 0
	return max(0, output_power - charge_power)

/// Reserves up to requested power from the generator and returns the amount reserved.
/obj/structure/civ_generator/proc/reserve_charge(requested)
	var/transfer = min(max(0, requested), available_output())
	charge_power += transfer
	return transfer

/obj/structure/civ_generator/solar
	name = "solar array controller"
	desc = "Controls an integrated photovoltaic array. Outdoor daylight supplies the cable grid; storage must be charged before night."
	icon = 'icons/obj/solar_panels.dmi' // tests/sprites/create_solar_panels.py
	icon_state = "solar_array"
	power_current = POWER_DC
	var/peak_output = 30

// Saves written before the solar sheet may carry the old sprite names.
/obj/structure/civ_generator/solar/after_load()
	..()
	icon = initial(icon)
	icon_state = initial(icon_state)

// Share of the sun an orbit generator still catches; station wings lose it as the station turns (orbit_attitude.dm).
/// Returns the share (0 to 1) of its peak output this solar generator gets in orbit sunlight.
/obj/structure/civ_generator/solar/proc/orbit_sun_share()
	return 1

/obj/structure/civ_generator/solar/rated_output()
	// Out of doors, on a rooftop, and not in a cellar or under a floor (storey_sky.dm).
	if (!storey_open_sky(src))
		return 0
	// In orbit the sun follows the orbital day, with no weather (orbit_station.dm).
	if (orbit_world())
		return orbit_sunlit() ? peak_output * orbit_sun_share() : 0
	var/fraction = 0
	switch (time_of_day)
		if ("Early Morning") fraction = 0.25
		if ("Morning") fraction = 0.65
		if ("Midday") fraction = 1
		if ("Afternoon") fraction = 0.8
		if ("Evening") fraction = 0.15
	// Night, Dark Night and unknown labels deliberately produce no output.
	// A low sun gives less, and one below the horizon nothing (sun_shadows.dm).
	if (sun_enabled())
		if (time_of_day == "Night")
			fraction = 0.15 // only a midnight sun leaves any of it
		fraction *= sun_strength_at(map.sun_latitude, season, time_of_day)
	switch (weather_at(src))
		if (WEATHER_WET) fraction *= 0.5
		if (WEATHER_SMOG) fraction *= 0.35
		if (WEATHER_EXTREME) fraction *= 0.1
	fraction *= barren_solar_factor(storey_rooftop_sky(src) || get_area(src)) // dust storms on the barren surface
	return round(peak_output * fraction)

// Stack recipe guard: generators need their era, research and crafting skill 105.
/datum/craft_guard/skill_gate/civ_generation
	order = 10
	message = "This generator requires Modern research and crafting skill 105."

/datum/craft_guard/skill_gate/civ_generation/allowed(mob/living/human/H, result_type)
	return civ_generation_can_build(H, result_type)
