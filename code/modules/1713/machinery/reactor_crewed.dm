// ============================================================
// Crewed reactors (crew submarine plan, wave 2)
// ------------------------------------------------------------
// One way for a crew to run any kind of reactor from a reactor desk
// (code/modules/naval/hull_reactor_desk.dm). Each kind answers the same few
// questions, so the desk and its REACTOR page never need to know the kind:
//
// - crewed_reactor_gauges(): the gauges for this kind, each a list of
//   "name", "value", "unit", "warn" (and "max" for a bar). A kind adds its own
//   gauges by extending this proc on its own type.
// - crewed_reactor_controls(): the keys the desk shows for it now.
// - crewed_reactor_order(key, user): works one key; returns why not, or null.
// - crewed_reactor_state(): one word for the board: running, shut down,
//   scrammed, ruined.
//
// Two kinds answer today: the shared fission core (/obj/structure/reactor_core,
// reactors.dm), and the naval reactor plant (reactor_compact.dm), below.
//
// The naval plant left alone runs on its own as it always has: its rods
// follow the turbine and it only heats if its coolant pumps stop. From the
// desk a crew can take the rods in hand:
//
// - Heat comes from the rods (or the turbine's load, on automatic) plus decay
//   heat after running. The turbine carries heat away as it is worked; the
//   coolant pumps carry away the rest. Core temperature settles toward what
//   that balance gives, on the same 0 to 100% scale as every reactor.
// - Water in the plant's compartment shorts its coolant pumps (its breaker,
//   hull_electrics.dm): the core heats until the room is dry and the breaker
//   is reset.
// - High temperature sounds an alarm to the crew; at the scram temperature
//   the rods drop in and the plant stops. Once the core has cooled a scram is
//   reset from the desk, or resets itself while the rods are on automatic. Left hotter still, the core burns out: it gives no
//   power until it has cooled and been welded back together.
// Nothing runs on a timer while the plant is cold and idle.
// ============================================================

#define PLANT_TEMP_FULL 30 // core temperature at full power with pumps and turbine working
#define PLANT_ALARM_TEMP 45
#define PLANT_SCRAM_TEMP 60
#define PLANT_BURN_TEMP 80 // the core takes damage above this
#define PLANT_RESET_TEMP 30 // a scram may be reset below this
#define PLANT_REPAIR_TEMP 15 // a burnt-out core may be welded below this
#define PLANT_PUMP_SHARE 0.5 // heat share the coolant pumps carry away
#define PLANT_TURBINE_SHARE 0.35 // heat share the turbine carries away at full load
#define PLANT_TEMP_FOLLOW 0.98 // share of the gap to its settling temperature left after a second
#define PLANT_DECAY_SHARE 0.07
#define PLANT_DECAY_FADE 0.99
#define PLANT_MAX_STEP 600 // seconds settled at once at most

// ---- What every crewed reactor answers ----

/// Returns TRUE when a reactor desk can run this.
/obj/structure/proc/crewed_reactor()
	return FALSE

/// Returns this reactor's gauges, each list("name", "value", "unit", "warn"), with "max" added where a gauge has a ceiling.
/obj/structure/proc/crewed_reactor_gauges()
	return list()

/// Returns the desk keys for this reactor now.
/obj/structure/proc/crewed_reactor_controls()
	return list()

/// Works desk key for user. Returns why not, or null.
/obj/structure/proc/crewed_reactor_order(key, mob/user)
	return "That key does nothing here."

/// Returns one word for how this reactor stands: running, shut down, scrammed or ruined.
/obj/structure/proc/crewed_reactor_state()
	return "shut down"

/// Returns one gauge for a reactor desk. A core temperature gauge may add bands: list(full power, alarm, scram, burn), null where a reactor has no such mark.
/proc/crewed_gauge(name, value, unit = "", warn = FALSE, max = null, list/bands = null)
	. = list("name" = name, "value" = value, "unit" = unit, "warn" = warn ? TRUE : FALSE)
	if (!isnull(max))
		.["max"] = max
	if (bands)
		.["bands"] = bands

// ---- The shared fission core ----

/obj/structure/reactor_core/crewed_reactor()
	return TRUE

/obj/structure/reactor_core/crewed_reactor_state()
	if (melted)
		return "ruined"
	if (power > 0)
		return "running"
	return "shut down"

/obj/structure/reactor_core/crewed_reactor_gauges()
	. = list()
	. += list(crewed_gauge("Rods in", rods, "%", FALSE, 100))
	. += list(crewed_gauge("Power", round(power, 0.1), "kW", FALSE, rated_heat))
	. += list(crewed_gauge("Decay heat", round(decay_heat, 0.1), "kW"))
	. += list(crewed_gauge("Core temperature", round(core_temp), "%", core_temp >= scram_temp() * 0.75, 100, list(null, round(scram_temp() * 0.75), scram_temp(), 100)))
	. += list(crewed_gauge("Heat carried away", round(last_removed, 0.1), "kW"))
	. += list(crewed_gauge("Fresh fuel", round(fresh_fraction() * 100), "%", FALSE, 100))

/obj/structure/reactor_core/crewed_reactor_controls()
	if (melted)
		return list()
	return list("Rods in 10", "Rods out 10", "Scram")

/obj/structure/reactor_core/crewed_reactor_order(key, mob/user)
	if (melted)
		return "The core has melted."
	switch (key)
		if ("Rods in 10")
			rods = min(100, rods + 10)
		if ("Rods out 10")
			if (core_temp >= scram_temp())
				return "The core is too hot to draw the rods."
			rods = max(0, rods - 10)
		if ("Scram")
			scram("by hand from the desk")
		else
			return "That key does nothing here."
	return null

// ---- The naval reactor plant ----

/obj/structure/engine/external/steam/nuclear
	var/plant_manual = FALSE // the crew holds the rods; otherwise they follow the turbine
	var/plant_rods = 100 // control rod insertion in manual, 0 (out) to 100 (in)
	var/plant_pumps = TRUE // coolant pumps switched on
	var/plant_temp = 0 // core temperature, 0 to 100%
	var/plant_decay = 0 // decay heat, as a share of full power
	var/plant_scrammed = FALSE
	var/plant_damage = 0 // 0 to 100: burnt out at 100
	var/tmp/plant_settled = 0 // world.time of the last settle
	var/tmp/plant_alarm = FALSE
	var/tmp/plant_heat = 0 // share of full power the core made at the last settle

/obj/structure/engine/external/steam/nuclear/crewed_reactor()
	return TRUE

/// Returns TRUE when the plant's core has burnt out and needs welding.
/obj/structure/engine/external/steam/nuclear/proc/plant_burnt()
	return plant_damage >= 100

/// Returns TRUE when the coolant pumps are switched on and dry.
/obj/structure/engine/external/steam/nuclear/proc/plant_pumps_running()
	return plant_pumps && hull_breaker_closed()

/// Returns the share of full power the rods let the core make now.
/obj/structure/engine/external/steam/nuclear/proc/plant_fission_share()
	if (!core_loaded || core_left <= 0 || plant_scrammed || plant_burnt())
		return 0
	if (plant_manual)
		return (100 - plant_rods) / 100
	if (!on)
		return 0
	return defaultmaxpower > 0 ? clamp(currentpower / defaultmaxpower, 0.1, 1) : 1

/// Returns the share of full power the turbine carries away now.
/obj/structure/engine/external/steam/nuclear/proc/plant_turbine_share()
	if (!on || defaultmaxpower <= 0)
		return 0
	return PLANT_TURBINE_SHARE * clamp(currentpower / defaultmaxpower, 0, 1)

/// Returns the core temperature the plant settles toward now.
/obj/structure/engine/external/steam/nuclear/proc/plant_settling_temp()
	var/carried = (plant_pumps_running() ? PLANT_PUMP_SHARE : 0) + plant_turbine_share()
	var/full = PLANT_PUMP_SHARE + PLANT_TURBINE_SHARE + 0.15
	return PLANT_TEMP_FULL * (plant_heat + plant_decay) * full / (carried + 0.15)

/// Brings the plant's core up to now: heat, temperature, alarm, scram and damage. Returns the share of full power it makes.
/obj/structure/engine/external/steam/nuclear/proc/plant_settle()
	if (!plant_settled)
		plant_settled = world.time
	var/seconds = min(PLANT_MAX_STEP, (world.time - plant_settled) / 10)
	plant_settled = world.time
	plant_heat = plant_fission_share()
	if (seconds > 0)
		plant_decay = max(plant_decay * (PLANT_DECAY_FADE ** seconds), plant_heat * PLANT_DECAY_SHARE)
		if (plant_decay < 0.001)
			plant_decay = 0
		var/target = plant_settling_temp()
		plant_temp = clamp(target + (plant_temp - target) * (PLANT_TEMP_FOLLOW ** seconds), 0, 100)
		if (plant_temp > PLANT_BURN_TEMP && !plant_burnt())
			plant_damage = min(100, plant_damage + (plant_temp - PLANT_BURN_TEMP) * 0.5 * seconds)
			if (plant_burnt())
				plant_burn_out()
	if (plant_scrammed && !plant_manual && !on && !plant_burnt() && plant_temp < PLANT_RESET_TEMP)
		// On automatic the plant resets its own scram once cool; it waits for the turbine to be started again.
		plant_scrammed = FALSE
		visible_message(SPAN_NOTICE("\The [src] clicks: its scram resets and it is ready to start again."))
	if (plant_temp >= PLANT_SCRAM_TEMP && !plant_scrammed && plant_heat > 0)
		plant_scram("high core temperature")
		plant_heat = 0
	plant_sound_alarm()
	plant_watch()
	return plant_heat

/// Warns the crew once each time the core climbs past the alarm temperature.
/obj/structure/engine/external/steam/nuclear/proc/plant_sound_alarm()
	if (plant_temp >= PLANT_ALARM_TEMP && !plant_alarm)
		plant_alarm = TRUE
		visible_message(SPAN_DANGER("An alarm sounds on \the [src]: core temperature high!"))
		plant_crew_message("Reactor alarm: core temperature [round(plant_temp)]% and rising. The rods scram at [PLANT_SCRAM_TEMP]%.")
	else if (plant_temp < PLANT_ALARM_TEMP - 5)
		plant_alarm = FALSE

/// Tells the crew of the vessel the plant is aboard, if any.
/obj/structure/engine/external/steam/nuclear/proc/plant_crew_message(text)
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	if (L && L.craft)
		L.craft.crew_message(text)

/// Keeps the plant watched while it is hot or making heat, so it settles on its own once the turbine stops (a scram, a stall or a shutdown).
/obj/structure/engine/external/steam/nuclear/proc/plant_watch()
	if (plant_temp >= 1 || plant_heat > 0 || plant_decay > 0.001)
		processing_objects |= src
	else
		processing_objects -= src

// Starting the turbine says why the core gives no heat, instead of asking for a furnace.
/obj/structure/engine/external/steam/nuclear/turn_on(mob/user = null)
	if (!on && user && core_loaded && core_left > 0 && !waterlogged && !ship_engine_wet(src) && plant_power(FALSE) <= 0)
		if (plant_burnt())
			to_chat(user, SPAN_WARNING("Its core has burnt out. Let it cool, then weld it."))
		else if (plant_scrammed)
			to_chat(user, SPAN_WARNING(plant_manual ? "It has scrammed. Reset the scram from the reactor desk once the core is below [PLANT_RESET_TEMP]%." : "It has scrammed. It resets itself once the core is below [PLANT_RESET_TEMP]% (now [round(plant_temp)]%), or reset it from the reactor desk."))
		else
			to_chat(user, SPAN_WARNING("Its rods are all in. Draw them out from the reactor desk, or put them on automatic."))
		return
	return ..()

/obj/structure/engine/external/steam/nuclear/process()
	if (on)
		return // a running turbine settles the plant on each draw
	plant_settle()

/obj/structure/engine/external/steam/nuclear/Destroy()
	processing_objects -= src
	return ..()

/// Drops the rods in and stops the plant.
/obj/structure/engine/external/steam/nuclear/proc/plant_scram(reason)
	plant_scrammed = TRUE
	plant_rods = 100
	visible_message(SPAN_DANGER("\The [src] scrams[reason ? ": [reason]" : ""]! The control rods drop in."))
	plant_crew_message("Reactor scram[reason ? ": [reason]" : ""]. She has no power from the plant until the scram is reset.")
	log_game("[src] scrammed ([reason]) at ([x],[y],[z]).")

/// The core has burnt out: it gives nothing until welded.
/obj/structure/engine/external/steam/nuclear/proc/plant_burn_out()
	plant_scrammed = TRUE
	plant_rods = 100
	visible_message(SPAN_DANGER("Steam bursts from \the [src]: its core has burnt out!"))
	plant_crew_message("The reactor core has burnt out. Let it cool, then weld it back together.")
	log_game("[src] burnt out at ([x],[y],[z]).")
	var/datum/effect/effect/system/spark_spread/S = new
	S.set_up(4, 1, get_turf(src))
	S.start()

/// Hook from external_heat_power: returns the kW the plant gives this second. draw FALSE only asks whether it could start.
/obj/structure/engine/external/steam/nuclear/proc/plant_power(draw)
	if (!draw)
		if (plant_manual)
			return defaultmaxpower * plant_fission_share()
		return (core_loaded && core_left > 0 && !plant_scrammed && !plant_burnt()) ? defaultmaxpower : 0
	var/share = plant_settle()
	if (plant_manual)
		if (share <= 0)
			return 0
		core_left = max(0, core_left - share)
		return defaultmaxpower * share
	// On automatic the core follows the turbine, burning at least a tenth.
	if (plant_scrammed || plant_burnt())
		return 0
	core_left = max(0, core_left - (defaultmaxpower > 0 ? clamp(currentpower / defaultmaxpower, 0.1, 1) : 1))
	return defaultmaxpower

/// Hook from attackby: welds a burnt-out core. Returns TRUE when W was used.
/obj/structure/engine/external/steam/nuclear/proc/plant_weld(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_WELDER) || plant_damage <= 0)
		return FALSE
	plant_settle()
	if (on)
		to_chat(user, SPAN_WARNING("Stop \the [src] first."))
		return TRUE
	if (plant_temp >= PLANT_REPAIR_TEMP)
		to_chat(user, SPAN_WARNING("The core is too hot to work on: [round(plant_temp)]%. Let it cool below [PLANT_REPAIR_TEMP]%."))
		return TRUE
	if (!do_after(user, 100, src) || on || plant_damage <= 0)
		return TRUE
	plant_settle()
	if (plant_temp >= PLANT_REPAIR_TEMP)
		to_chat(user, SPAN_WARNING("The core has heated up while you worked: [round(plant_temp)]%. Let it cool below [PLANT_REPAIR_TEMP]%."))
		return TRUE
	plant_damage = max(0, plant_damage - 25)
	user.visible_message(SPAN_NOTICE("[user] welds up part of \the [src]'s core."), SPAN_NOTICE(plant_damage > 0 ? "You weld up part of the core. More to do." : "You weld the last of the core back together."))
	return TRUE

/// Hook from examine: the plant's crewed state.
/obj/structure/engine/external/steam/nuclear/proc/plant_examine(mob/user)
	plant_settle()
	to_chat(user, SPAN_NOTICE("Core temperature [round(plant_temp)]% (scram at [PLANT_SCRAM_TEMP]%). Rods [plant_manual ? "held by hand, [plant_rods]% in" : "on automatic"]. Coolant pumps [plant_pumps_running() ? "running" : "stopped"]."))
	if (plant_scrammed)
		to_chat(user, SPAN_WARNING(plant_manual ? "It has scrammed: reset the scram from a reactor desk once the core has cooled." : "It has scrammed. It resets itself once the core has cooled."))
	if (plant_damage > 0)
		to_chat(user, SPAN_WARNING(plant_burnt() ? "Its core has burnt out. Weld it while it is stopped and cold." : "Its core is [round(plant_damage)]% burnt. Weld it while it is stopped and cold."))
	if (breaker_tripped)
		to_chat(user, SPAN_WARNING("Its coolant pumps' breaker has tripped: reset it once the room is dry."))

/obj/structure/engine/external/steam/nuclear/verb/reset_pump_breaker()
	set name = "Reset Pump Breaker"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated())
		return
	var/why = hull_breaker_reset(L)
	if (why)
		to_chat(L, SPAN_WARNING(why))

/obj/structure/engine/external/steam/nuclear/crewed_reactor_state()
	plant_settle()
	if (plant_burnt())
		return "ruined"
	if (plant_scrammed)
		return "scrammed"
	return plant_heat > 0 ? "running" : "shut down"

/obj/structure/engine/external/steam/nuclear/crewed_reactor_gauges()
	plant_settle()
	. = list()
	. += list(crewed_gauge("Rods", plant_manual ? "[plant_rods]% in" : "automatic"))
	. += list(crewed_gauge("Core power", round(plant_heat * 100), "%", FALSE, 100))
	. += list(crewed_gauge("Core temperature", round(plant_temp), "%", plant_temp >= PLANT_ALARM_TEMP, 100, list(PLANT_TEMP_FULL, PLANT_ALARM_TEMP, PLANT_SCRAM_TEMP, PLANT_BURN_TEMP)))
	. += list(crewed_gauge("Turbine", round(currentpower), "kW", FALSE, defaultmaxpower))
	. += list(crewed_gauge("Coolant pumps", plant_pumps_running() ? "running" : (plant_pumps ? "shorted" : "off"), "", !plant_pumps_running()))
	. += list(crewed_gauge("Core damage", round(plant_damage), "%", plant_damage > 0, 100))
	. += list(crewed_gauge("Core life", core_loaded ? round(core_left / 86400) : 0, "days", !core_loaded || core_left <= 0))

/obj/structure/engine/external/steam/nuclear/crewed_reactor_controls()
	. = list()
	. += plant_manual ? "Rods to automatic" : "Take the rods by hand"
	if (plant_manual)
		. += list("Rods in 10", "Rods out 10")
	. += plant_pumps ? "Stop coolant pumps" : "Start coolant pumps"
	if (breaker_tripped)
		. += "Reset pump breaker"
	. += plant_scrammed ? "Reset the scram" : "Scram"

/obj/structure/engine/external/steam/nuclear/crewed_reactor_order(key, mob/user)
	plant_settle()
	switch (key)
		if ("Take the rods by hand")
			plant_manual = TRUE
			plant_rods = round(100 - plant_heat * 100, 10)
		if ("Rods to automatic")
			plant_manual = FALSE
		if ("Rods in 10")
			if (!plant_manual)
				return "The rods are on automatic."
			plant_rods = min(100, plant_rods + 10)
		if ("Rods out 10")
			if (!plant_manual)
				return "The rods are on automatic."
			if (plant_scrammed)
				return "Reset the scram first."
			plant_rods = max(0, plant_rods - 10)
		if ("Stop coolant pumps")
			plant_pumps = FALSE
		if ("Start coolant pumps")
			plant_pumps = TRUE
		if ("Reset pump breaker")
			return hull_breaker_reset(user)
		if ("Scram")
			plant_scram("by hand from the desk")
		if ("Reset the scram")
			if (!plant_scrammed)
				return "It has not scrammed."
			if (plant_burnt())
				return "The core has burnt out. Weld it first."
			if (plant_temp >= PLANT_RESET_TEMP)
				return "The core is still [round(plant_temp)]% hot. It can be reset below [PLANT_RESET_TEMP]%."
			plant_scrammed = FALSE
		else
			return "That key does nothing here."
	plant_settle()
	return null

#undef PLANT_TEMP_FULL
#undef PLANT_ALARM_TEMP
#undef PLANT_SCRAM_TEMP
#undef PLANT_BURN_TEMP
#undef PLANT_RESET_TEMP
#undef PLANT_REPAIR_TEMP
#undef PLANT_PUMP_SHARE
#undef PLANT_TURBINE_SHARE
#undef PLANT_TEMP_FOLLOW
#undef PLANT_DECAY_SHARE
#undef PLANT_DECAY_FADE
#undef PLANT_MAX_STEP
