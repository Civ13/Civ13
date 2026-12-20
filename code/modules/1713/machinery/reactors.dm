// Fission reactors (PR 4 of the nuclear and steam power plan).
//
// A reactor is a heat source for the boilers in steam_power.dm. Control rods
// set the power it climbs toward; the fuel loaded in it limits the most it can
// give; the heat must go somewhere - into the boilers beside it, or its own
// cooling - or the core heats up, scrams itself, and past that melts down.
// Fuel burns only while the reactor makes heat and the world runs: there is no
// offline catch-up. Spent fuel comes out hot and must cool in a spent fuel
// pool before it goes into a lead safe or dry cask.
//
// This file has the shared core and the graphite pile (1943). Fuel elements,
// the uranium mill, fuel fabrication, the pool, casks and contamination live
// in reactor_fuel.dm.

#define REACTOR_MAX_STEP 5 // seconds settled in one process call at most
#define REACTOR_RISE_RATE 0.05 // share of rated power the reactor rises each second at most
#define REACTOR_FALL_RATE 0.2 // share of rated power it falls each second at most
#define REACTOR_DECAY_SHARE 0.07 // decay heat right after running, as a share of power
#define REACTOR_DECAY_FADE 0.99 // decay heat left after each second
#define REACTOR_HEAT_GAIN 2 // core temperature rise per second per rated power left unremoved
#define REACTOR_COOL_RATE 0.5 // core temperature fall per second while cooled
#define REACTOR_SCRAM_TEMP 60
#define REACTOR_MELT_TEMP 100
#define REACTOR_EMIT_PER_KW 0.05 // mSv a second, next to a running core, per kW
#define REACTOR_MELT_DEBRIS 4

/// Returns the kW of heat object O can take from a reactor next to it.
/proc/reactor_heat_sink_capacity(obj/O)
	if (istype(O, /obj/structure/steam_boiler))
		var/obj/structure/steam_boiler/B = O
		return (B.can_supply() && B.water > 0) ? B.heat_max : 0
	if (istype(O, /obj/structure/heat_radiator))
		var/obj/structure/heat_radiator/R = O
		return R.sink_kw()
	return 0

/obj/structure/reactor_core
	name = "reactor core"
	desc = "A fission reactor core."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "graphite_pile"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/base_state = "graphite_pile"
	var/rated_heat = 60 // kW at full power with a full load of fresh fuel
	var/slots = 8 // fuel elements it holds
	var/fuel_type = /obj/item/reactor_fuel_element // what it takes
	var/online_refuel = FALSE // takes fuel while running
	var/air_cooling = 0 // kW its own cooling removes without boilers
	var/air_cooling_powered = 0 // kW more with grid-powered fans
	var/rods = 100 // control rod insertion, 0 (out) to 100 (in)
	var/power = 0 // kW of fission heat now
	var/decay_heat = 0 // kW of decay heat now
	var/core_temp = 0 // 0 to 100: scram at 60, melt at 100
	var/melted = FALSE
	var/entombed = FALSE
	var/meltdown_reach = 2 // tiles debris scatters from a meltdown
	var/meltdown_blast = FALSE // a meltdown bursts the vessel with steam and hydrogen
	var/tmp/last_settle = 0
	var/tmp/last_removed = 0
	var/tmp/fans_on = FALSE

/obj/structure/reactor_core/New()
	..()
	last_settle = world.time
	processing_objects |= src

/obj/structure/reactor_core/Destroy()
	processing_objects -= src
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	return ..()

/obj/structure/reactor_core/persistence_runtime_var(key)
	return (key in list("last_settle", "last_removed", "fans_on", "powered")) || ..()

/obj/structure/reactor_core/after_load()
	. = ..()
	rods = clamp(rods, 0, 100)
	core_temp = clamp(core_temp, 0, REACTOR_MELT_TEMP)
	power = max(0, power)
	decay_heat = max(0, decay_heat)
	powered = FALSE
	last_settle = world.time
	processing_objects |= src
	update_icon()

/// Returns the fuel elements loaded in the core.
/obj/structure/reactor_core/proc/loaded_fuel()
	. = list()
	for (var/obj/item/reactor_fuel_element/F in contents)
		. += F

/// Returns the share of slots holding fuel that still has life in it.
/obj/structure/reactor_core/proc/fresh_fraction()
	var/fresh = 0
	for (var/obj/item/reactor_fuel_element/F in contents)
		if (F.fuel_left > 0)
			fresh++
	return slots > 0 ? min(1, fresh / slots) : 0

/// Returns the kW of fission heat the rods and fuel let the core climb toward.
/obj/structure/reactor_core/proc/target_power()
	if (melted)
		return 0
	return rated_heat * (100 - rods) / 100 * fresh_fraction()

/// Returns the boilers next to the core that can take its heat now.
/obj/structure/reactor_core/proc/heat_sinks()
	. = list()
	if (!isturf(loc))
		return
	for (var/obj/structure/O in range(1, src))
		if (O != src && reactor_heat_sink_capacity(O) > 0)
			. += O

/// Returns the kW the core's own cooling removes now.
/obj/structure/reactor_core/proc/own_cooling()
	fans_on = air_cooling_powered > 0 && powersource && draw_cable_power()
	return air_cooling + (fans_on ? air_cooling_powered : 0)

/// Settles seconds of running: power follows the rods, fuel burns, heat goes out or builds up.
/obj/structure/reactor_core/proc/settle(seconds)
	if (seconds <= 0 || melted)
		return
	var/target = target_power()
	if (power < target)
		power = min(target, power + rated_heat * REACTOR_RISE_RATE * seconds)
	else
		power = max(target, power - rated_heat * REACTOR_FALL_RATE * seconds)
	if (power > 0)
		for (var/obj/item/reactor_fuel_element/F in contents)
			if (F.fuel_left > 0)
				F.burn(seconds * power / rated_heat)
	irradiate(seconds)
	decay_heat = max(decay_heat * (REACTOR_DECAY_FADE ** seconds), power * REACTOR_DECAY_SHARE)
	if (decay_heat < 0.05)
		decay_heat = 0
	var/generated = power + decay_heat
	var/capacity = own_cooling()
	for (var/obj/O in heat_sinks())
		capacity += reactor_heat_sink_capacity(O)
	last_removed = min(generated, capacity)
	var/left = generated - last_removed
	if (left > 0)
		core_temp += left / rated_heat * REACTOR_HEAT_GAIN * seconds
	else
		core_temp = max(0, core_temp - REACTOR_COOL_RATE * seconds)
	if (core_temp >= REACTOR_SCRAM_TEMP && rods < 100)
		scram("high core temperature")
	if (core_temp >= REACTOR_MELT_TEMP)
		meltdown()

/// Hook: puts seconds of the core's neutrons to work. Research reactors irradiate capsules.
/obj/structure/reactor_core/proc/irradiate(seconds)
	return

/obj/structure/reactor_core/process()
	var/seconds = min(REACTOR_MAX_STEP, (world.time - last_settle) / 10)
	last_settle = world.time
	settle(seconds)
	emit_radiation(seconds)
	update_icon()

/// Gives a dose to people right next to a running or ruined core.
/obj/structure/reactor_core/proc/emit_radiation(seconds)
	if (entombed || !isturf(loc))
		return
	var/severity = melted ? rated_heat * REACTOR_EMIT_PER_KW * 4 : (power + decay_heat) * REACTOR_EMIT_PER_KW
	if (severity >= 0.5)
		radiation_pulse(get_turf(src), 2, severity * seconds, 1, FALSE, TRUE)

/// Returns the kW of heat a boiler next to the core gets: its share of what the core makes.
/obj/structure/reactor_core/boiler_heat_output()
	var/list/sinks = heat_sinks()
	if (!sinks.len)
		return 0
	return (power + decay_heat) / sinks.len

/// Returns the core temperature at which it scrams.
/obj/structure/reactor_core/proc/scram_temp()
	return REACTOR_SCRAM_TEMP

/// Drops every control rod in at once.
/obj/structure/reactor_core/proc/scram(reason)
	if (rods >= 100)
		return
	rods = 100
	visible_message(SPAN_DANGER("\The [src] scrams[reason ? ": [reason]" : ""]! The control rods drop in."))
	log_game("[src] scrammed ([reason]) at ([x],[y],[z]).")

/// Melts the core: it is ruined for good and contaminates the ground around it.
/obj/structure/reactor_core/proc/meltdown()
	if (melted)
		return
	melted = TRUE
	power = 0
	rods = 100
	visible_message(SPAN_DANGER("\The [src] melts down! Steam and smoke pour from the ruined core."))
	log_game("[src] melted down at ([x],[y],[z]).")
	message_admins("[src] melted down at ([x],[y],[z]).")
	for (var/obj/item/reactor_fuel_element/F in contents)
		F.fuel_left = 0
		F.cooling_left = F.initial_cooling()
	var/list/spots = list()
	for (var/turf/T in range(meltdown_reach, src))
		if (!T.density)
			spots += T
	if (meltdown_blast)
		explosion(get_turf(src), 0, 1, 3, 5)
	for (var/i in 1 to min(REACTOR_MELT_DEBRIS + round(rated_heat / 200), spots.len))
		var/turf/T = pick_n_take(spots)
		new /obj/structure/radioactive_debris(T)
	radiation_pulse(get_turf(src), 3 + meltdown_reach, rated_heat * 10, 1, TRUE, TRUE)
	update_icon()

/obj/structure/reactor_core/update_icon()
	if (melted)
		icon_state = entombed ? "[base_state]_entombed" : "[base_state]_melted"
	else if (power > 0)
		icon_state = "[base_state]_on"
	else
		icon_state = base_state

/obj/structure/reactor_core/examine(mob/user, distance)
	..(user, distance)
	if (melted)
		to_chat(user, entombed ? SPAN_NOTICE("It is sealed under concrete.") : SPAN_DANGER(ruin_text()))
		return
	core_report(user)

/// Hook: what a ruined, unsealed core looks like.
/obj/structure/reactor_core/proc/ruin_text()
	return "The core has melted. It is ruined and dangerously radioactive. Seal it under 20 concrete sheets."

/// Hook: tells user how the core stands. Kinds with their own gauges replace it.
/obj/structure/reactor_core/proc/core_report(mob/user)
	var/list/fuel = loaded_fuel()
	var/spent = 0
	for (var/obj/item/reactor_fuel_element/F in fuel)
		if (F.fuel_left <= 0)
			spent++
	to_chat(user, SPAN_NOTICE("Rods: [rods]% in. Power: [round(power, 0.1)] of [rated_heat] kW, decay heat [round(decay_heat, 0.1)] kW. Core temperature: [round(core_temp)]% (scram at [REACTOR_SCRAM_TEMP]%)."))
	to_chat(user, SPAN_NOTICE("Fuel: [fuel.len] of [slots] elements loaded, [spent] spent. Heat carried away: [round(last_removed, 0.1)] kW[fans_on ? ", cooling fans running" : ""]."))
	if (fuel.len)
		var/obj/item/reactor_fuel_element/F = fuel[1]
		to_chat(user, SPAN_NOTICE("The first element has [F.life_text()] of full-power running left."))

/obj/structure/reactor_core/verb/set_control_rods()
	set name = "Set Control Rods"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated() || melted)
		return
	var/value = player_input(L, "Rod insertion, 0 (all out) to 100 (all in):", "Control rods", rods, "num", null, TRUE)
	if (isnull(value) || L.incapacitated() || !within_reach(L, src) || melted)
		return
	if (core_temp >= REACTOR_SCRAM_TEMP && value < rods)
		to_chat(L, SPAN_WARNING("The rods are locked in until the core cools below [REACTOR_SCRAM_TEMP]%."))
		return
	rods = clamp(round(value), 0, 100)
	log_game("[key_name(L)] set the control rods of [src] at ([x],[y],[z]) to [rods]%.")
	L.visible_message(SPAN_NOTICE("[L] sets \the [src]'s control rods to [rods]% in."), SPAN_NOTICE("You set the control rods to [rods]% in."))

/obj/structure/reactor_core/verb/press_scram()
	set name = "Scram Reactor"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated())
		return
	scram("by hand")

/// Returns TRUE when fuel can be loaded or taken out now.
/obj/structure/reactor_core/proc/can_refuel(mob/user)
	if (melted)
		to_chat(user, SPAN_WARNING("The core is ruined."))
		return FALSE
	if (!online_refuel && (power > 0 || decay_heat > 1))
		to_chat(user, SPAN_WARNING("Shut \the [src] down and let it cool before opening it."))
		return FALSE
	return TRUE

/// Pushes element F out of the core: into a spent fuel pool beside it if there is room, or onto the floor.
/obj/structure/reactor_core/proc/discharge(obj/item/reactor_fuel_element/F)
	for (var/obj/structure/spent_fuel_pool/P in range(1, src))
		if (P.take_element(F))
			return P
	F.forceMove(get_turf(src))
	visible_message(SPAN_DANGER("\A [F] drops out of \the [src] onto the floor!"))
	return null

/obj/structure/reactor_core/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/material/concrete) && melted && !entombed)
		var/obj/item/stack/material/concrete/C = W
		if (C.amount < 20)
			to_chat(user, SPAN_WARNING("You need 20 concrete sheets to seal the ruined core."))
			return
		if (!do_after(user, 150, src) || entombed || !C.use(20))
			return
		entombed = TRUE
		update_icon()
		user.visible_message(SPAN_NOTICE("[user] seals \the [src] under concrete."), SPAN_NOTICE("You seal the ruined core under concrete."))
		return
	if (istype(W, /obj/item/reactor_fuel_element))
		var/obj/item/reactor_fuel_element/F = W
		if (!istype(F, fuel_type))
			to_chat(user, SPAN_WARNING("\The [F] is not the fuel for \the [src]."))
			return
		if (F.fuel_left <= 0)
			to_chat(user, SPAN_WARNING("\The [F] is spent."))
			return
		if (!can_refuel(user))
			return
		var/list/fuel = loaded_fuel()
		if (fuel.len >= slots)
			if (!online_refuel)
				to_chat(user, SPAN_WARNING("\The [src] is full. Take out spent fuel first."))
				return
			// Pushing a new element in pushes the most burned one out the far side.
			var/obj/item/reactor_fuel_element/oldest = null
			for (var/obj/item/reactor_fuel_element/O in fuel)
				if (!oldest || O.fuel_left < oldest.fuel_left)
					oldest = O
			discharge(oldest)
		if (!user.unEquip(F, FALSE, src))
			return
		F.forceMove(src)
		user.visible_message(SPAN_NOTICE("[user] loads \a [F] into \the [src]."), SPAN_NOTICE("You load \the [F] into \the [src]."))
		return
	return ..()

/obj/structure/reactor_core/verb/unload_spent_fuel()
	set name = "Discharge Spent Fuel"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated() || !can_refuel(L))
		return
	var/count = 0
	for (var/obj/item/reactor_fuel_element/F in loaded_fuel())
		if (F.fuel_left <= 0)
			discharge(F)
			count++
	to_chat(L, count ? SPAN_NOTICE("You discharge [count] spent element\s.") : SPAN_NOTICE("No loaded element is spent."))

//////////////////////////////////////////////////////////////////////////////
// Graphite pile (1943)

/obj/structure/reactor_core/graphite_pile
	name = "graphite pile"
	desc = "A great stack of graphite blocks bored with channels, loaded with natural uranium slugs and set about with control rods, inside a thick concrete shield. Air blown through the channels cools it; set boilers against it and its heat raises steam. New slugs push the oldest out the far side, so set a spent fuel pool beside it."
	rated_heat = 60
	slots = 8
	fuel_type = /obj/item/reactor_fuel_element/natural_slug
	online_refuel = TRUE
	air_cooling = 10
	air_cooling_powered = 50
	powerneeded = 10

/obj/structure/reactor_core/graphite_pile/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/obj/structure/reactor_core/graphite_pile/examine(mob/user, distance)
	..(user, distance)
	if (!melted && !powersource)
		to_chat(user, SPAN_NOTICE("Cable it to the grid to run its cooling fans."))

#undef REACTOR_MAX_STEP
#undef REACTOR_RISE_RATE
#undef REACTOR_FALL_RATE
#undef REACTOR_DECAY_SHARE
#undef REACTOR_DECAY_FADE
#undef REACTOR_HEAT_GAIN
#undef REACTOR_COOL_RATE
#undef REACTOR_SCRAM_TEMP
#undef REACTOR_MELT_TEMP
#undef REACTOR_EMIT_PER_KW
#undef REACTOR_MELT_DEBRIS
