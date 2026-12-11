// Smart home phase 2: sensors, readings and routines, all without a language
// model. A hub reads motion sensors, doorbell cameras, thermostats, fridges,
// hydroponics trays and factory monitors paired to it, keeps the heating at a
// setpoint, sounds an alarm when a stranger passes a sensor while it is armed,
// and runs simple routines ("at dusk, porch light on", "when the hall sensor
// sees someone at night, call me").
//
// Routines and settings are saved as plain text and numbers on the hub; what
// a sensor last saw and the time of day the hub last noticed are runtime only,
// so a reload never replays an old event. A routine runs with a resident's
// rights but can never unlock a door, toggle a device or disarm the alarm.
#define SMART_ROUTINE_LIMIT 8
#define SMART_SENSOR_RANGE 3
#define SMART_CAMERA_RANGE 2
#define SMART_ALARM_GAP 300
#define SMART_HEATING_HOLD 600
#define SMART_HEATING_MIN 5
#define SMART_HEATING_MAX 30
#define SMART_LISTED_ITEMS 8
#define SMART_HEATER_RANGE 2

/// Returns TRUE when the smart device kind can be switched on and off.
/proc/smart_switchable_kind(kind)
	return kind in list("light", "plug", "fridge", "garden", "heater")

// Monitors that need no cable of their own; they pair by being near the hub.
/// Returns TRUE when the smart device kind is read-only and cannot be controlled.
/proc/smart_read_only_kind(kind)
	return kind == "factory"

/obj/structure/closet/fridge/smart_kind()
	return powerneeded > 0 ? "fridge" : null

/obj/structure/hydroponics_tray/smart_kind()
	return powerneeded > 0 ? "garden" : null

/obj/structure/factory_monitor/smart_kind()
	return "factory"

/obj/structure/life_support/heater/smart_kind()
	return "heater"

// Times of day as players say them.
/// Converts a period word such as dawn or sunrise into its standard period name.
/proc/smart_period(word)
	switch (word)
		if ("dawn", "sunrise", "daybreak")
			return "dawn"
		if ("morning")
			return "morning"
		if ("noon", "midday")
			return "noon"
		if ("afternoon")
			return "afternoon"
		if ("dusk", "sunset", "evening")
			return "dusk"
		if ("night", "midnight", "nightfall")
			return "night"
	return null

/// Returns the current period of the day as a smart home period name.
/proc/smart_period_now()
	switch (time_of_day)
		if ("Early Morning")
			return "dawn"
		if ("Morning")
			return "morning"
		if ("Midday")
			return "noon"
		if ("Afternoon")
			return "afternoon"
		if ("Evening")
			return "dusk"
	return "night"

/// Returns TRUE when it is currently night.
/proc/smart_night()
	return smart_period_now() == "night"

// ---------------------------------------------------------------- devices

// Smart devices drawn in icons/obj/smart_home.dmi show whether they are
// working: the hub and steward go dark, a sensor's LED and a heater's glow
// light up. Called wherever a device checks its own power.
/// Updates the icon state of this smart device to show whether it is lit or powered.
/obj/structure/proc/smart_lit(lit)
	var/base = smart_icon_base()
	if (!base || icon != 'icons/obj/smart_home.dmi')
		return
	var/want = base
	switch (base)
		if ("smart_hub", "station_steward")
			want = lit ? base : "[base]_off"
		if ("motion_sensor", "smart_heater")
			want = lit ? "[base]_on" : base
	if (icon_state != want)
		icon_state = want

/// Returns the base icon state name for this smart device. Null by default.
/obj/structure/proc/smart_icon_base()
	return null

/obj/structure/smart_hub/smart_icon_base()
	return "smart_hub"

/obj/structure/smart_sensor/smart_icon_base()
	return "motion_sensor"

/obj/structure/smart_sensor/doorbell/smart_icon_base()
	return null

/obj/structure/smart_heater/smart_icon_base()
	return "smart_heater"

/obj/structure/smart_sensor
	name = "motion sensor"
	desc = "A small cabled sensor that tells its smart hub when someone moves within three tiles, in light or dark. Drag an adjacent laid cable onto it to power it, then pair it at a smart hub."
	icon = 'icons/obj/smart_home.dmi'
	icon_state = "motion_sensor"
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	powerneeded = 0.2
	var/sensor_range = SMART_SENSOR_RANGE
	// Who stood in range at the hub's last look; null until its first look.
	var/tmp/list/last_seen = null

/obj/structure/smart_sensor/smart_kind()
	return "sensor"

/obj/structure/smart_sensor/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/// Returns TRUE when the sensor is anchored and powered, and updates its lit icon.
/obj/structure/smart_sensor/proc/watching()
	. = anchored && isturf(loc) && draw_cable_power()
	smart_lit(.)

// Living people in range. hearers() ignores darkness, like an infrared sensor.
/// Returns a list of living humans within the sensor's range.
/obj/structure/smart_sensor/proc/people()
	. = list()
	for (var/mob/living/human/H in hearers(sensor_range, src))
		if (H.stat != DEAD && !storey_sight_hidden(src, H))
			. += H

// The doorbell camera: a sensor with a short range and a bell push.
/obj/structure/smart_sensor/doorbell
	name = "doorbell camera"
	desc = "A cabled doorbell with a small camera. Ringing it tells its smart hub, which says who is at the door and buzzes the residents' phones."
	icon_state = "doorbell_camera"
	powerneeded = 0.3
	sensor_range = SMART_CAMERA_RANGE
	var/tmp/next_ring = 0

/obj/structure/smart_sensor/doorbell/persistence_runtime_var(var_name)
	return var_name == "next_ring" || ..()

/obj/structure/smart_sensor/doorbell/smart_kind()
	return "camera"

/// Returns a list of the visible names of people near the doorbell.
/obj/structure/smart_sensor/doorbell/proc/visitors()
	. = list()
	for (var/mob/living/human/H in people())
		. += names_masked() ? H.name : H.get_visible_name()

/obj/structure/smart_sensor/doorbell/attack_hand(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || !within_reach(user, src) || world.time < next_ring)
		return
	next_ring = world.time + 50
	user.visible_message("[user] rings \the [src].", "You ring \the [src].")
	playsound(get_turf(src), 'sound/effects/deskbell.ogg', 60, TRUE)
	ring(user)

/// Rings the doorbell for user and notifies the hub. Returns TRUE when the hub was reached.
/obj/structure/smart_sensor/doorbell/proc/ring(mob/living/human/user)
	var/obj/structure/smart_hub/hub = smart_hub_by_id(smart_hub_id)
	if (!hub || !watching() || !hub.operational() || !hub.reaches(src))
		return FALSE
	hub.doorbell(src, user)
	return TRUE

/obj/structure/smart_thermostat
	name = "smart thermostat"
	desc = "A cabled wall thermometer for a smart hub. The hub reads it to keep paired heaters at the temperature you ask for."
	icon = 'icons/obj/smart_home.dmi'
	icon_state = "smart_thermostat"
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	powerneeded = 0.1

/obj/structure/smart_thermostat/smart_kind()
	return "thermostat"

/obj/structure/smart_thermostat/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/// Returns TRUE when the thermostat is anchored and powered.
/obj/structure/smart_thermostat/proc/working()
	return anchored && isturf(loc) && draw_cable_power()

/// Returns the rounded temperature at the thermostat.
/obj/structure/smart_thermostat/proc/reading()
	return round(get_temp(src))

/obj/structure/smart_thermostat/examine(mob/user)
	..()
	if (working())
		to_chat(user, "It reads [reading()] C.")

// An electric heater: warms people within two tiles while it has power, like
// a lit brazier. A hub switches it like a plug and runs it from a thermostat.
/obj/structure/smart_heater
	name = "smart heater"
	desc = "A cabled electric panel heater that warms anyone within two tiles. Switch it on by hand, or pair it at a smart hub to run it from a thermostat. Drag an adjacent laid cable onto it to power it."
	icon = 'icons/obj/smart_home.dmi'
	icon_state = "smart_heater"
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	powerneeded = 4
	var/on = TRUE

/obj/structure/smart_heater/smart_kind()
	return "heater"

/obj/structure/smart_heater/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/obj/structure/smart_heater/attack_hand(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || !within_reach(user, src))
		return
	on = !on
	if (!on && powersource)
		powersource.update_power(-powerneeded, 1, src)
	to_chat(user, "You switch \the [src] [on ? "on" : "off"].")

/obj/structure/smart_heater/examine(mob/user)
	..()
	to_chat(user, on ? (heating() ? "It is warm." : "It is switched on but has no power.") : "It is switched off.")

/// Returns TRUE when the heater is on, anchored and powered, and updates its lit icon.
/obj/structure/smart_heater/proc/heating()
	. = on && anchored && isturf(loc) && draw_cable_power()
	smart_lit(.)

// Called by nearby_heat_source() (weather.dm).
/// Returns TRUE when a heating smart heater is within range of A.
/proc/smart_heater_near(atom/A)
	for (var/obj/structure/smart_heater/SH in range(SMART_HEATER_RANGE, A))
		if (storey_heat_reaches(SH, A, SMART_HEATER_RANGE) && SH.heating())
			return TRUE
	return FALSE

/obj/structure/simple_door/var/tmp/smart_was_open = null

// ---------------------------------------------------------------- hub

/// Returns the state text for sensor-type device S, or null for other devices.
/obj/structure/smart_hub/proc/sensor_state(obj/structure/S)
	switch (S.smart_kind())
		if ("sensor", "camera")
			if (S.smart_off)
				return "off"
			var/obj/structure/smart_sensor/M = S
			return M.watching() ? "watching" : "no power"
		if ("thermostat")
			var/obj/structure/smart_thermostat/T = S
			return T.working() ? "[T.reading()] C" : "no power"
		if ("heater")
			if (S.smart_off)
				return "off"
			if (istype(S, /obj/structure/smart_heater))
				var/obj/structure/smart_heater/SH = S
				if (!SH.on)
					return "switched off by hand"
			return S.draw_cable_power() ? "on" : "on, no power"
		if ("fridge")
			var/count = 0
			for (var/obj/item/I in S.contents)
				count++
			return "[S.smart_off ? "off" : (S.draw_cable_power() ? "cold" : "no power")], [count] item[count == 1 ? "" : "s"]"
		if ("garden")
			var/obj/structure/hydroponics_tray/P = S
			return "[S.smart_off ? "off" : "on"], [P.crop ? P.crop : "empty"], [round(P.water_units)] water"
		if ("factory")
			var/obj/structure/factory_monitor/F = S
			var/list/rows = F.report_rows()
			return "[rows.len] machine[rows.len == 1 ? "" : "s"]"
	return null

// Commands for phase 2, or null to let the phase 1 parser carry on.
/// Handles sensor, routine, heating and report voice commands. Returns the reply text, or null if the command is not one of those.
/obj/structure/smart_hub/proc/sensor_command(mob/M, level, list/kept, phrase, routine)
	if (!kept.len)
		return null
	var/first = kept[1]
	var/switching = ("on" in kept) || ("off" in kept)
	if (first == "at" || first == "when" || first == "every")
		if (routine)
			return "Routines cannot make routines."
		if (level < SMART_RESIDENT)
			return "Only residents can set routines."
		return add_routine(kept)
	if (phrase in list("routines", "routine", "list routines", "what routines", "show routines", "which routines"))
		if (level < SMART_RESIDENT)
			return "Only residents can hear the routines."
		return routine_list()
	if ((first in list("forget", "clear", "delete", "remove", "cancel", "stop")) && kept.len >= 2 && (kept[2] == "routine" || kept[2] == "routines"))
		if (routine)
			return "Routines cannot change routines."
		if (level < SMART_RESIDENT)
			return "Only residents can change routines."
		return forget_routine(kept)
	if (("alarm" in kept) || first == "arm" || first == "disarm")
		if (level < SMART_RESIDENT)
			return "Only residents can use the alarm."
		var/arm = !(first == "disarm" || ("disarm" in kept) || ("off" in kept))
		if (routine && !arm)
			return "Routines never disarm the alarm."
		armed = arm
		if (armed)
			processing_objects |= src
			return "Alarm armed. I will sound it and buzz residents' phones when a stranger passes a sensor or opens a smart door."
		return "Alarm disarmed."
	var/number = null
	for (var/word in kept)
		var/n = text2num(word)
		if (isnum(n))
			number = n
			break
	if (("heating" in kept) || ("thermostat" in kept) || ((first == "heat" || first == "warm") && !isnull(number)))
		if (level < SMART_RESIDENT)
			return "Only residents can set the heating."
		return heating_command(kept, number)
	if (first == "heat" || first == "warm")
		if (level < SMART_RESIDENT)
			return "Only residents can switch devices."
		var/list/heaters = match_devices(jointext(kept.Copy(2), " "), "heater")
		if (!heaters.len)
			return "I can't find a heater there."
		var/obj/structure/first_heater = heaters[1]
		for (var/obj/structure/S in heaters)
			S.smart_off = FALSE
		return heaters.len == 1 ? "Warming up [first_heater.smart_label]." : "[heaters.len] heaters on."
	if (("temperature" in kept) || ((first == "how" || first == "whats") && (("warm" in kept) || ("cold" in kept) || ("hot" in kept))))
		if (level < SMART_RESIDENT)
			return "Only residents can hear the readings."
		return temperature_report()
	if (!switching && (findtext(phrase, "fridge") || findtext(phrase, "refrigerator")))
		if (level < SMART_RESIDENT)
			return "Only residents can hear the readings."
		return fridge_report()
	if (!switching && (("plants" in kept) || ("plant" in kept) || ("garden" in kept) || ("crops" in kept) || ("trays" in kept)))
		if (level < SMART_RESIDENT)
			return "Only residents can hear the readings."
		return garden_report()
	if ((first == "who" || first == "whos") && (findtext(phrase, "door") || findtext(phrase, "outside") || findtext(phrase, "there")))
		if (level < SMART_RESIDENT)
			return "Only residents can see the cameras."
		return camera_report()
	if (!switching && (("factory" in kept) || ("production" in kept) || ("machines" in kept)))
		if (level < SMART_RESIDENT)
			return "Only residents can hear the readings."
		return factory_report()
	return null

/// Returns the paired devices of the given kind.
/obj/structure/smart_hub/proc/devices_of(kind)
	. = list()
	for (var/obj/structure/S in devices())
		if (S.smart_kind() == kind)
			. += S

/// Handles a heating command, turning heating off, reporting the temperature, or setting a target number.
/obj/structure/smart_hub/proc/heating_command(list/kept, number)
	if ("off" in kept)
		return set_heating(null)
	if (isnull(number))
		return temperature_report()
	return set_heating(number)

/// Sets the heating target temperature, or turns heating off if target is not a number. Returns the reply text.
/obj/structure/smart_hub/proc/set_heating(target)
	if (!isnum(target))
		heating_target = null
		for (var/obj/structure/S in devices_of("heater"))
			S.smart_off = TRUE
		return "Heating off."
	if (target < SMART_HEATING_MIN || target > SMART_HEATING_MAX)
		return "Pick a temperature from [SMART_HEATING_MIN] to [SMART_HEATING_MAX] C."
	if (!devices_of("thermostat").len || !devices_of("heater").len)
		return "Pair a thermostat and a heater first."
	heating_target = round(target)
	next_heating_switch = 0
	processing_objects |= src
	return "Heating to [heating_target] C."

/// Returns a text report of the temperature at each paired thermostat and the heating state.
/obj/structure/smart_hub/proc/temperature_report()
	var/list/parts = list()
	for (var/obj/structure/smart_thermostat/T in devices_of("thermostat"))
		parts += T.working() ? "[T.smart_label] reads [T.reading()] C" : "[T.smart_label] has no power"
	if (!parts.len)
		return "No thermostat is paired."
	return "[capitalize(jointext(parts, ", "))]. [isnull(heating_target) ? "The heating is off." : "Heating to [heating_target] C."]"

/// Returns a text report of the contents of paired fridges and what is spoiling.
/obj/structure/smart_hub/proc/fridge_report()
	var/list/fridges = devices_of("fridge")
	if (!fridges.len)
		return "No fridge is paired."
	var/list/parts = list()
	for (var/obj/structure/S in fridges)
		var/list/counts = list()
		var/list/spoiling = list()
		for (var/obj/item/I in S.contents)
			counts[I.name] = (counts[I.name] || 0) + 1
			if (istype(I, /obj/item/weapon/reagent_containers/food))
				var/obj/item/weapon/reagent_containers/food/F = I
				if (F.rotten || (F.decay > 0 && F.decaytimer >= F.decay * 0.75))
					spoiling |= F.name
		if (!counts.len)
			parts += "[capitalize(S.smart_label)] is empty."
			continue
		var/list/items = list()
		for (var/item_name in counts)
			if (items.len >= SMART_LISTED_ITEMS)
				items += "more"
				break
			items += counts[item_name] > 1 ? "[counts[item_name]] [item_name]" : "[item_name]"
		var/line = "[capitalize(S.smart_label)]: [jointext(items, ", ")]."
		if (spoiling.len)
			line += " Going off: [jointext(spoiling, ", ")]."
		if (S.smart_off || !S.draw_cable_power())
			line += " It is not cold."
		parts += line
	return jointext(parts, " ")

/// Returns a text report of which paired hydroponics trays are empty or need water.
/obj/structure/smart_hub/proc/garden_report()
	var/list/trays = devices_of("garden")
	if (!trays.len)
		return "No hydroponics tray is paired."
	var/list/parts = list()
	var/thirsty = 0
	for (var/obj/structure/hydroponics_tray/P in trays)
		if (!P.crop)
			parts += "[P.smart_label] is empty"
			continue
		var/dry = P.water_units < 2
		if (dry)
			thirsty++
		parts += "[P.smart_label] has [P.crop] at stage [P.stage] with [round(P.water_units)] water[dry ? ", needs water" : ""]"
	return "[capitalize(jointext(parts, "; "))]. [thirsty ? "[thirsty] tray[thirsty == 1 ? " needs" : "s need"] water." : "Nothing needs water."]"

/// Returns a text report of the paired doorbell cameras and who they see.
/obj/structure/smart_hub/proc/camera_report()
	var/list/cameras = devices_of("camera")
	if (!cameras.len)
		return "No doorbell camera is paired."
	var/list/parts = list()
	for (var/obj/structure/smart_sensor/doorbell/C in cameras)
		if (C.smart_off || !C.watching())
			parts += "[C.smart_label] camera is off"
			continue
		var/list/who = C.visitors()
		parts += who.len ? "at [C.smart_label]: [jointext(who, ", ")]" : "nobody at [C.smart_label]"
	return "[capitalize(jointext(parts, "; "))]."

/// Returns a text report of the machines seen by paired factory monitors.
/obj/structure/smart_hub/proc/factory_report()
	var/list/monitors = devices_of("factory")
	if (!monitors.len)
		return "No factory monitor is paired."
	var/list/parts = list()
	for (var/obj/structure/factory_monitor/F in monitors)
		var/list/rows = F.report_rows()
		if (!rows.len)
			parts += "[F.smart_label] sees no machines"
			continue
		var/list/shown = list()
		for (var/list/row in rows)
			if (shown.len >= 4)
				shown += "[rows.len - 4] more"
				break
			shown += "[row[1]] [row[5]]"
		parts += "[F.smart_label]: [jointext(shown, ", ")]"
	return "[capitalize(jointext(parts, "; "))]."

// ---------------------------------------------------------------- routines

/// Returns a readable description of a stored routine entry.
/obj/structure/smart_hub/proc/routine_text(entry)
	var/list/parts = splittext(entry, "|")
	if (parts.len != 4)
		return "broken routine"
	var/action = parts[4] == "alert" ? "call residents' phones" : parts[4]
	if (parts[1] == "time")
		return "at [parts[2]], [action]"
	var/event = parts[1] == "opens" ? "opens" : (parts[1] == "rings" ? "rings" : "sees someone")
	return "when [parts[2]] [event][parts[3] == "night" ? " at night" : ""], [action]"

/// Returns a text listing the hub's routines, or a hint on how to make one.
/obj/structure/smart_hub/proc/routine_list()
	if (!routines.len)
		return "No routines. Say \"[hub_name], at dusk porch light on\" to make one."
	var/list/parts = list()
	for (var/i = 1, i <= routines.len, i++)
		parts += "[i]: [routine_text(routines[i])]"
	return "[jointext(parts, ". ")]."

/// Forgets a routine by number, or all routines, from the spoken words in kept. Returns the reply text.
/obj/structure/smart_hub/proc/forget_routine(list/kept)
	if (!routines.len)
		return "No routines are set."
	for (var/word in kept)
		var/n = text2num(word)
		if (isnum(n))
			if (n < 1 || n > routines.len || n != round(n))
				return "There is no routine [n]."
			routines.Cut(n, n + 1)
			return "Forgot routine [n]."
	if (kept[2] == "routines" || ("all" in kept))
		var/count = routines.len
		routines = list()
		return "Forgot [count] routine[count == 1 ? "" : "s"]."
	return "Say which routine, for example \"forget routine 1\"."

/// Adds a routine from the spoken words in kept. Returns the reply text.
/obj/structure/smart_hub/proc/add_routine(list/kept)
	if (routines.len >= SMART_ROUTINE_LIMIT)
		return "I can only keep [SMART_ROUTINE_LIMIT] routines."
	var/list/rest = kept.Copy(2)
	var/event = null
	var/target = null
	var/when = ""
	var/list/action = list()
	if (kept[1] == "at" || kept[1] == "every")
		var/period = rest.len ? smart_period(rest[1]) : null
		if (!period)
			return "Say a time of day: dawn, morning, noon, afternoon, dusk or night."
		event = "time"
		target = period
		action = rest.Copy(2)
	else
		var/index = 0
		for (var/i = 1, i <= rest.len, i++)
			if (rest[i] in list("opens", "open", "opened", "sees", "detects", "senses", "spots", "notices", "motion", "moves", "rings", "rang", "rung", "buzzes"))
				index = i
				break
		if (index < 2)
			return "Say \"when\", a device name, then opens, sees someone or rings."
		var/word = rest[index]
		event = (word in list("opens", "open", "opened")) ? "opens" : ((word in list("rings", "rang", "rung", "buzzes")) ? "rings" : "sees")
		var/label = jointext(rest.Copy(1, index), " ")
		var/list/kinds = event == "opens" ? list("lock") : (event == "rings" ? list("camera") : list("sensor", "camera"))
		for (var/obj/structure/S in match_devices(label, null))
			if (S.smart_kind() in kinds)
				target = S.smart_label
				break
		if (!target)
			return "I can't find a [event == "opens" ? "smart door" : (event == "rings" ? "doorbell" : "sensor")] called [label]."
		var/j = index + 1
		while (j <= rest.len && (rest[j] in list("someone", "anyone", "somebody", "anybody", "movement", "motion", "visitor", "person")))
			j++
		if (j <= rest.len && rest[j] == "at")
			j++
		if (j <= rest.len && smart_period(rest[j]) == "night")
			when = "night"
			j++
		action = rest.Copy(j)
	if (!action.len)
		return "What should I do then? For example: porch light on, or call me."
	var/act = jointext(action, " ")
	if (act in list("call", "alert", "phone", "ring", "text", "warn", "tell", "call phone", "alert phone", "buzz", "buzz phone", "message"))
		act = "alert"
	else if (("unlock" in action) || ("toggle" in action) || ("disarm" in action) || (act in list("alarm off")))
		return "Routines cannot unlock doors, toggle devices or disarm the alarm."
	else if (!(("on" in action) || ("off" in action) || action[1] == "lock" || action[1] == "arm" || ("heating" in action)))
		return "A routine can switch things on or off, lock doors, arm the alarm, set the heating or call you."
	var/entry = "[event]|[target]|[when]|[act]"
	if (entry in routines)
		return "That routine is already set."
	routines += entry
	processing_objects |= src
	return "Routine [routines.len]: [routine_text(entry)]."

/// Shows H the routine list and lets them pick one to forget.
/obj/structure/smart_hub/proc/routine_panel(mob/living/human/H)
	if (!routines.len)
		to_chat(H, routine_list())
		return
	var/list/options = list()
	for (var/i = 1, i <= routines.len, i++)
		options["[i]. [routine_text(routines[i])]"] = routines[i]
	var/picked = player_input(H, "Routines. Pick one to forget it.", name, null, "anything", options, TRUE)
	var/entry = options[picked]
	if (entry && within_reach(H, src) && access_level(H) >= SMART_RESIDENT && (entry in routines))
		routines -= entry
		to_chat(H, "Forgot: [routine_text(entry)].")

/// Runs the routines that match the event and target, alerting phones with message or running their command.
/obj/structure/smart_hub/proc/fire_routines(event, target, message)
	for (var/entry in routines.Copy())
		var/list/parts = splittext(entry, "|")
		if (parts.len != 4 || parts[1] != event || parts[2] != target)
			continue
		if (parts[3] == "night" && !smart_night())
			continue
		if (parts[4] == "alert")
			alert_phones(message)
		else
			run_command(null, parts[4], TRUE)

// One look at the time, the sensors, the smart doors and the heating.
/// Periodic step that fires time-based routines and checks sensors and heating.
/obj/structure/smart_hub/proc/routine_step()
	if (!operational())
		return
	var/period = smart_period_now()
	if (isnull(last_period))
		last_period = period
	else if (period != last_period)
		last_period = period
		fire_routines("time", period, "It is [period].")
	if (!routines.len && !armed && isnull(heating_target))
		return
	var/list/current = devices()
	for (var/obj/structure/S in current)
		var/kind = S.smart_kind()
		if (kind == "sensor" || kind == "camera")
			var/obj/structure/smart_sensor/M = S
			var/list/seen = (!M.smart_off && M.watching()) ? M.people() : list()
			var/list/fresh = isnull(M.last_seen) ? list() : seen - M.last_seen
			M.last_seen = seen
			if (fresh.len)
				sensor_event(M, "sees", fresh)
		else if (kind == "lock")
			var/obj/structure/simple_door/D = S
			var/open = D.state ? TRUE : FALSE
			if (!isnull(D.smart_was_open) && open && !D.smart_was_open)
				var/list/near = list()
				// The opening routine still runs; people on other floors cannot be the opener.
				for (var/mob/living/human/H in range(1, D))
					if (H.stat != DEAD && !storey_out_of_reach(D, H))
						near += H
				sensor_event(D, "opens", near)
			D.smart_was_open = open
	heating_step(current)

/// Handles a sensor event on S, sounding the alarm if the hub is armed and a stranger is among people.
/obj/structure/smart_hub/proc/sensor_event(obj/structure/S, event, list/people)
	var/stranger = FALSE
	for (var/mob/living/human/H in people)
		if (access_level(H) < SMART_RESIDENT)
			stranger = TRUE
			break
	var/what = event == "opens" ? "opened [S.smart_label]" : "passed [S.smart_label]"
	if (armed && stranger && world.time >= next_alarm)
		next_alarm = world.time + SMART_ALARM_GAP
		playsound(get_turf(src), 'sound/effects/siren_once.ogg', 70)
		speak("Alarm! Someone [what].")
		alert_phones("Alarm: someone [what].")
	fire_routines(event, S.smart_label, "Someone [what].")

/// Announces a doorbell ring at C, alerts resident phones and fires matching routines.
/obj/structure/smart_hub/proc/doorbell(obj/structure/smart_sensor/doorbell/C, mob/living/human/user)
	var/list/who = C.visitors()
	var/text = who.len ? jointext(who, ", ") : "Someone"
	playsound(get_turf(src), 'sound/effects/elevatording.ogg', 50)
	speak("[text] [who.len > 1 ? "are" : "is"] at [C.smart_label].")
	alert_phones("Doorbell at [C.smart_label]: [text].")
	fire_routines("rings", C.smart_label, "Doorbell at [C.smart_label]: [text].")

/// Switches the paired heaters on or off to reach the heating target using the thermostat readings.
/obj/structure/smart_hub/proc/heating_step(list/current)
	if (isnull(heating_target) || world.time < next_heating_switch)
		return
	var/total = 0
	var/count = 0
	var/list/heaters = list()
	for (var/obj/structure/S in current)
		if (S.smart_kind() == "heater")
			heaters += S
		else if (istype(S, /obj/structure/smart_thermostat))
			var/obj/structure/smart_thermostat/T = S
			if (T.working())
				total += T.reading()
				count++
	if (!count || !heaters.len)
		return
	var/temperature = total / count
	var/want_on
	if (temperature < heating_target)
		want_on = TRUE
	else if (temperature >= heating_target + 2)
		want_on = FALSE
	else
		return
	var/changed = FALSE
	for (var/obj/structure/S in heaters)
		if (S.smart_off == want_on)
			S.smart_off = !want_on
			changed = TRUE
	if (changed)
		next_heating_switch = world.time + SMART_HEATING_HOLD

#undef SMART_ROUTINE_LIMIT
#undef SMART_SENSOR_RANGE
#undef SMART_CAMERA_RANGE
#undef SMART_ALARM_GAP
#undef SMART_HEATING_HOLD
#undef SMART_HEATING_MIN
#undef SMART_HEATING_MAX
#undef SMART_LISTED_ITEMS
#undef SMART_HEATER_RANGE
