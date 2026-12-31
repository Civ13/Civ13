///////////////////////INTERNAL//////////////////////////////////////////////

//two-stroke (small gasoline gasoline)
//four-stroke (otto gasoline)
//six-stroke (experimental?)
//diesel (compression-ignition, two-stroke)
//hot-bulb/crude oil
//hesselman (hybrid, low compression and spark-ignition)
//rotary (Wankel)
//Turbine

/obj/structure/engine/internal
	name = "internal combustion engine"
	desc = "A basic engine."
	enginetype = "internal"
	var/list/fuels = list() //accepted fuels (can be more than one)
	var/fuelefficiency = 0 //fuel consumption on max power. Lower is better. The default value is per 1000 cc (liter)
	var/enginesize = 1000 //in cubic centimeters (cc)
	// Earliest map.ordinal_age at which the engine maker or a workshop builds
	// this engine (5 = 1903, 6 = 1943, 7 = 1969, 8 = 2013). Engines already in
	// the world keep running.
	var/min_age = 0
	var/tmp/datum/travel_hold/air_departure_hold

/obj/structure/engine/internal/persistence_runtime_var(key)
	return key == "air_departure_hold" || ..(key)

/obj/structure/engine/internal/bullet_act(var/obj/item/projectile/proj)
	if (istype(proj, /obj/item/projectile/shell))
		var/obj/item/projectile/shell/S = proj
		if (S.atype == "HE")
			if (prob(90))
				visible_message("<span class = 'warning'>\The [src] explodes!</span>")
				explosion(loc, 1, 2, 2, 0)
				qdel(src)
			else
				visible_message("<span class = 'warning'>\The [src] breaks down!</span>")
				broken = TRUE
				on = FALSE
				new/obj/effect/decal/cleanable/blood/oil(loc)
				update_icon()
		else
			if (prob(20))
				visible_message("<span class = 'warning'>\The [src] explodes!</span>")
				explosion(loc, 1, 1, 2, 0)
				qdel(src)
			else if (prob(75))
				visible_message("<span class = 'warning'>\The [src] breaks down!</span>")
				broken = TRUE
				on = FALSE
				new/obj/effect/decal/cleanable/blood/oil(loc)
				update_icon()
/obj/structure/engine/internal/New()
	..()
	if("gasoline" in fuels)
		fuels = fuels.Copy()
		fuels += "enginefuel"
	weight = 20*(enginesize/1000)
	name = "[enginesize]cc [name]"
	maxpower *= (enginesize/1000)
	fuelefficiency *= (enginesize/1000)

/obj/structure/engine/internal/attackby(obj/item/W as obj, mob/user as mob)
	// The engine maker converts it to a sister type (engine_retrofit.dm).
	if (istype(W, /obj/item/weapon/enginemaker))
		engine_retrofit(src, user)
		return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers/glass/barrel) && fueltank == null)
		user.drop_from_inventory(W)
		SET_LAZY(fueltank, W)
		W.anchored = TRUE
		to_chat(user, "You connect \the [W] to the [src].")
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		return
	else
		..()

/obj/structure/engine/internal/verb/remove_fueltank()
	set category = null
	set name = "Remove Fueltank"
	set src in range(1)

	if (!ishuman(usr))
		return

	if (fueltank == null)
		return

	else
		if (map && map.ID == MAP_THE_ART_OF_THE_DEAL)
			if (usr.original_job_title == "Mechanic")
				on = FALSE
				power_off_connections()
				fueltank.anchored = FALSE
				to_chat(usr, "You disconnect the fuel tank from the [src].")
				SET_LAZY(fueltank, null)
				update_icon()
				return
			else
				to_chat(usr, SPAN_WARNING("You do not know how to do this."))
				return

		on = FALSE
		power_off_connections()
		fueltank.anchored = FALSE
		to_chat(usr, "You disconnect the fuel tank from the [src].")
		SET_LAZY(fueltank, null)
		update_icon()
		return

/obj/structure/engine/internal/turn_on(var/mob/user = null)
	if (!ship_engine_start_allowed(user))
		return
	if (key_axis && !key_axis.key_access(user)) return
	if (on)
		return
	if (broken)
		to_chat(user, "\The [src] is broken, you can't turn it on!")
		return
	// Worn bearing or springs (materials/machine_slots.dm).
	if (machine_work_refusal(src, user))
		return
	if (!engine_has_air())
		to_chat(user, SPAN_WARNING("There is no air here for \the [src] to burn."))
		return
	// A start that fails on fuel says why instead of doing nothing.
	var/refusal = fuel_start_refusal()
	if (refusal)
		// Without a tank the starter only clicks; on the wrong fuel, or too
		// little, it turns over and dies with the engine's run-down sound.
		playsound(loc, fueltank ? ending_snd : 'sound/machines/click.ogg', 35, FALSE, 3)
		if (user)
			to_chat(user, SPAN_WARNING(refusal))
		return
	// A car starts from its battery, or by hand crank (vehicle_electrics.dm).
	if (!vehicle_starter(user) || on)
		return
	if (user)
		visible_message("[user] turns the [src] on.","You turn the [src] on.")
		on = TRUE
	playsound(loc, starting_snd, 35, FALSE, 3)
	var/generation = ++run_generation
	spawn(starting_snd_len)
		if (!on || waterlogged || generation != run_generation)
			return // switched off and on again before this start finished
		running_sound(generation)
		update_icon() //Having the update_icon here means that the icon for it being on doesn't start until after the spawn which is arguably a downside, maybe patchable
		running()
		for (var/obj/structure/cable/CB in connections)
			CB.power_on(maxpower)
	return

// Fuel a start takes: a few seconds of full-load burn, all of one accepted
// fuel. A bigger engine burns more, so it needs more in the tank to start.
/// Returns the units of one accepted fuel the engine needs in its tank to start.
/obj/structure/engine/internal/proc/start_fuel_needed()
	return engine_start_fuel(fuelefficiency)

// The same sums for an engine that is only drawn (craft/vehicle_figures.dm):
// efficiency is its full-load burn, as fuelefficiency holds it once built.
/// Returns the units of one fuel an engine of that full-load burn needs to start.
/proc/engine_start_fuel(efficiency)
	return efficiency * 5

// Real-world fuel economy (code/__defines/liquid_fuels.dm). Vehicles burn
// by the distance they go, not by the second: a tile is a metre and a unit
// a litre.
/// Returns the litres an engine of that full-load burn uses to drive one tile on a road, times factor (tracks, hulls).
/proc/engine_tile_fuel(efficiency, factor = 1)
	return max(0, efficiency) / ENGINE_REFERENCE_BURN * ENGINE_ROAD_LITRES / FUEL_TILES_PER_100KM * factor

// Driving a hull, on top of its own running (naval/air_figures.dm reckons a
// drawn airship's engines with it). A hop at share of full ahead covers that
// share of the full-ahead tiles, and each tile costs a hull's road burn.
/// Returns the fuel an engine of that full-load burn pays to drive a hull for seconds at share of full power.
/proc/engine_craft_fuel(efficiency, share = 1, seconds = 1)
	var/tiles = clamp(share, 0, 1) * VESSEL_SPEED_FULL * VESSEL_TILES_PER_STEP * seconds * 10 / VESSEL_HOP_INTERVAL
	return engine_tile_fuel(efficiency, ENGINE_HULL_FUEL_FACTOR) * tiles

// An engine with nothing to drive but itself idles and only sips; one
// working a load (a generator's cables) burns its share of a real engine's
// full-load burn by the hour (ENGINE_FULL_LOAD_LITRES_HOUR).
/// Returns the fuel an engine of that full-load burn uses a second at that share of its full power.
/proc/engine_fuel_per_second(efficiency, share = 1)
	share = clamp(share, 0, 1)
	if (share <= ENGINE_IDLE_POWER_SHARE)
		return efficiency * ENGINE_IDLE_FUEL_SHARE
	return efficiency / ENGINE_REFERENCE_BURN * ENGINE_FULL_LOAD_LITRES_HOUR / 3600 * share

/// Returns the accepted fuel in the tank with enough for a start, or null.
/obj/structure/engine/internal/proc/start_fuel()
	if (!fueltank || !fueltank.reagents)
		return null
	var/need = start_fuel_needed()
	for (var/F in fuels)
		if (fueltank.reagents.has_reagent(F, need))
			return F
	return null

/// Returns why the engine cannot start on the fuel in its tank, or null when it can.
/obj/structure/engine/internal/proc/fuel_start_refusal()
	if (!fueltank || !fueltank.reagents)
		return "\The [src] has no fuel tank connected."
	if (start_fuel())
		return null
	var/list/names = list()
	var/best = 0
	for (var/F in fuels)
		var/amount = fueltank.reagents.get_reagent_amount(F)
		best = max(best, amount)
		var/datum/reagent/R = islist(chemical_reagents_list) ? chemical_reagents_list[F] : null
		names |= R ? lowertext(R.name) : F
	if (best <= 0)
		return "\The [src] has no fuel it can burn in its tank. It runs on [english_list(names, and_text = " or ")]."
	return "\The [src] needs at least [round(start_fuel_needed(), 0.1)] units of one fuel in its tank to start, and the tank holds [round(best, 0.1)]. A bigger engine needs more fuel to start."


/obj/structure/engine/internal/running()
	if (on && air_departure_hold?.active())
		schedule_running_tick()
		return
	if (waterlogged && on)
		ship_waterlog()
		return
	if (on)
		var/done = FALSE
		var/fuelconsumption = engine_fuel_per_second(fuelefficiency, min(currentpower, maxpower)/maxpower) //fuelconsumption is based on current load
		for (var/F in fuels)
			if (fueltank && fueltank.reagents && fueltank.reagents.has_reagent(F, fuelconsumption) && done == FALSE)
				fueltank.reagents.remove_reagent(F, fuelconsumption)
				pollution_emit(src, fuelconsumption * 0.05, 2)
				done = TRUE
		if (broken || (done && machine_engine_worn_out(src)))
			on = FALSE
			power_off_connections()
			currentspeed = 0
			currentpower = 0
			update_icon()
			return
		if (done)
			machine_engine_running_wear(src)
		if (!done)
			visible_message("The engine stalls.")
			playsound(loc, ending_snd, 100, FALSE, 3)
			on = FALSE
			power_off_connections()
			currentspeed = 0
			currentpower = 0
			update_icon()
			return
		else
			currentpower = process_power_output()

		schedule_running_tick()
	return

/obj/structure/engine/internal/proc/schedule_running_tick()
	// Each start owns one fuel-consumption chain; callbacks from an earlier start stop.
	var/generation = run_generation
	spawn(10)
		if (!QDELETED(src) && on && generation == run_generation)
			running()

// Starts a fresh fuel-consumption chain, ending any earlier one.
/// Starts a new running generation for the engine.
/obj/structure/engine/internal/proc/start_running()
	run_generation++
	running()

// Driving a hull (naval/hull_drives.dm): pays for that many seconds at that
// share of full power, on top of what idling takes. Returns 1 when paid; an
// engine that cannot pay stalls and returns 0.
/// Returns the available propulsion fuel or heat reserve for this engine.
/obj/structure/engine/proc/engine_fuel_available()
	return (on && !broken && !waterlogged) ? max(0, maxpower) : 0

/// Returns TRUE when this engine is operational, bolted, dry, running and supplied with fuel.
/obj/structure/engine/proc/engine_propulsion_ready(require_anchored = TRUE)
	if (!on || broken || waterlogged)
		return FALSE
	if (require_anchored && !anchored)
		return FALSE
	return engine_fuel_available() > 0

/obj/structure/engine/internal/engine_fuel_available()
	if (!fueltank || !fueltank.reagents)
		return 0
	var/total = 0
	for (var/F in fuels)
		total += max(0, fueltank.reagents.get_reagent_amount(F))
	return total

/// Returns 1 when the engine is on and in working order, else 0.
/obj/structure/engine/proc/craft_burn(share = 1, seconds = 1)
	return (on && !broken && !waterlogged) ? 1 : 0

/obj/structure/engine/internal/craft_burn(share = 1, seconds = 1)
	if (!on || broken || waterlogged)
		return 0
	var/need = engine_craft_fuel(fuelefficiency, share, seconds)
	for (var/F in fuels)
		if (fueltank && fueltank.reagents && fueltank.reagents.has_reagent(F, need))
			fueltank.reagents.remove_reagent(F, need)
			pollution_emit(src, need * 0.05, 2)
			return 1
	visible_message("The engine stalls.")
	playsound(loc, ending_snd, 100, FALSE, 3)
	on = FALSE
	power_off_connections()
	currentspeed = 0
	currentpower = 0
	update_icon()
	return 0

///////////////////////ENGINES//////////////////////////////////////////////
/obj/structure/engine/internal/hotbulb
	name = "hot bulb engine"
	desc = "A big, somewhat inefficient engine, that can run on pretty much any liquid fuel."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "hotbulb_static"
	engineclass = "hotbulb"

	maxpower = 66
	rated_rpm = 500
	peak_torque_rpm = 300
	torque_rise = 1.3
	fuelefficiency = 0.5
	fuels = ANY_ENGINE_FUELS

/obj/structure/engine/internal/gasoline
	name = "four-stroke gasoline engine"
	desc = "A relatively cheap four-stroke gasoline engine."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "gasoline_static"
	engineclass = "gasoline"

	maxpower = 100
	rated_rpm = 5000
	peak_torque_rpm = 3000
	torque_rise = 1.15
	fuelefficiency = 0.3
	fuels = list("gasoline")

	starting_snd = 'sound/machines/gasoline_starting.ogg'
	running_snd = 'sound/machines/gasoline_loop.ogg'
	ending_snd = 'sound/machines/gasoline_ending.ogg'

/obj/structure/engine/internal/gasoline/efficient
	name = "efficient four-stroke gasoline engine"
	min_age = 8
	desc = "A relatively expensive but efficient four-stroke gasoline engine."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "gasoline_static"
	engineclass = "gasoline"

	// Was 500 power on 0.001 fuel: five times a plain engine on 1/300th of
	// its fuel, which left fuel nothing to trade for.
	maxpower = 120
	rated_rpm = 5500
	peak_torque_rpm = 3500
	torque_rise = 1.25
	fuelefficiency = 0.2
	fuels = list("gasoline")

	starting_snd = 'sound/machines/gasoline_starting.ogg'
	running_snd = 'sound/machines/gasoline_loop.ogg'
	ending_snd = 'sound/machines/gasoline_ending.ogg'

/obj/structure/engine/internal/gasoline/twostroke
	name = "two-stroke gasoline engine"
	desc = "A cheap and simple two-stroke gasoline engine."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "gasoline_static"
	engineclass = "gasoline"

	maxpower = 90
	rated_rpm = 6500
	peak_torque_rpm = 5000
	torque_rise = 1.05
	fuelefficiency = 0.38
	fuels = list("gasoline")

/obj/structure/engine/internal/gasoline/sixstroke
	name = "six-stroke gasoline engine"
	min_age = 8
	desc = "A very efficient, although costly, gasoline engine. Good fuel efficiency."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "gasoline6_static"
	engineclass = "gasoline6"

	maxpower = 90
	rated_rpm = 5000
	peak_torque_rpm = 3000
	torque_rise = 1.2
	fuelefficiency = 0.25
	fuels = list("gasoline")

/obj/structure/engine/internal/gasoline/ethanol
	name = "four-stroke gasoline-ethanol engine"
	desc = "A relatively cheap four-stroke gasoline engine, converted to use ethanol too. Can run on both fuels, but its around 15% less efficient."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "gasoline_static"
	engineclass = "gasoline"

	maxpower = 86
	rated_rpm = 5000
	peak_torque_rpm = 3000
	torque_rise = 1.1
	fuelefficiency = 0.35
	fuels = list("gasoline","pethanol")

/obj/structure/engine/internal/gasoline/wankel
	name = "Wankel rotary gasoline engine"
	min_age = 7
	desc = "A somewhat complex rotary engine. Very high Power-To-Weight ratio, but bad fuel economy."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "wankel_static"
	engineclass = "wankel"

	maxpower = 150
	rated_rpm = 7000
	peak_torque_rpm = 4500
	torque_rise = 1.05
	fuelefficiency = 0.37
	fuels = list("gasoline")

	starting_snd = 'sound/machines/gasoline_starting.ogg'
	running_snd = 'sound/machines/gasoline_loop.ogg'
	ending_snd = 'sound/machines/gasoline_ending.ogg'

/obj/structure/engine/internal/turbine
	name = "turbine engine"
	min_age = 6
	desc = "A turbine engine using an air compressor. High Power-To-Weight ratio and can run on a lot of fuels, but has bad fuel economy."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "turbine_static"
	engineclass = "turbine"

	maxpower = 136
	rated_rpm = 6000
	peak_torque_rpm = 0
	torque_rise = 1.5
	fuelefficiency = 0.4
	fuels = ANY_ENGINE_FUELS

	starting_snd = 'sound/machines/atomic_turbine_exterior_starting.ogg'
	running_snd = 'sound/machines/atomic_turbine_exterior_loop.ogg'
	ending_snd = 'sound/machines/atomic_turbine_exterior_ending.ogg'

	starting_snd_len = 39
	running_snd_len = 37

/obj/structure/engine/internal/diesel
	name = "diesel engine"
	desc = "A heavy diesel engine, using compression instead of spark plugs. High torque and fuel efficiency."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "diesel_static"
	engineclass = "diesel"

	maxpower = 80
	rated_rpm = 2200
	peak_torque_rpm = 1400
	torque_rise = 1.35
	fuelefficiency = 0.22
	fuels = list("diesel")

/obj/structure/engine/internal/diesel/biodiesel
	name = "diesel engine"
	desc = "A heavy diesel engine, using compression instead of spark plugs. High torque and fuel efficiency. Converted to accept Biodiesel too, but has 10% lower efficiency."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "diesel_static"
	engineclass = "diesel"

	maxpower = 72
	rated_rpm = 2200
	peak_torque_rpm = 1400
	torque_rise = 1.3
	fuelefficiency = 0.245
	fuels = list("diesel","biodiesel")

/obj/structure/engine/internal/hesselman
	name = "Hesselman engine"
	min_age = 6
	desc = "A hybrid gasoline and diesel engine. Better Power-To-Weight ratio than diesel but less efficient. Can run on Gasoline, Diesel, and Biodiesel."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "diesel_static"
	engineclass = "diesel"

	maxpower = 86
	rated_rpm = 2400
	peak_torque_rpm = 1600
	torque_rise = 1.25
	fuelefficiency = 0.37
	fuels = list("diesel","biodiesel","gasoline")


// TRUE when engine type path may be built on this map's era.
/// Returns TRUE when the current map age allows building the engine type path.
/proc/engine_age_allowed(path)
	if (!ispath(path, /obj/structure/engine/internal))
		return TRUE
	var/obj/structure/engine/internal/E = path
	return design_age() >= initial(E.min_age)

// "the 1943 era" for an engine type's earliest era.
/// Returns text naming the era in which the engine type path becomes available.
/proc/engine_age_text(path)
	if (!ispath(path, /obj/structure/engine/internal))
		return "a later era"
	var/obj/structure/engine/internal/E = path
	var/year = ordinal_age_year(initial(E.min_age))
	return year ? "the [year] era" : "a later era"
