// Cam drum and relay panel (vehicle circuits, step 2).
//
// Both are lever boards (vehicle_part_groups.dm): they throw levers, set up
// groups and give seats buttons, and each adds one thing.
//
// Cam drum (clockwork): a drum pegged with up to eight steps, each turning a
// lever's parts on or off, or working them, a set number of seconds after the
// step before. The drum is itself a part a lever can work, so a seat button or
// another lever can start it. It runs on timers while it turns and costs
// nothing at rest.
//
// Relay panel (electricity): up to six rules "when SENSOR comes on, turn LEVER
// on/off/work it". It checks its sensors every few seconds, only while it has
// rules and the vehicle's battery has charge, and acts once each time a sensor
// comes on. Relays cannot tell friend from foe: "someone near" means anyone.

#define CAM_DRUM_STEPS 8
#define CAM_DRUM_MAX_GAP 30
#define RELAY_PANEL_RULES 6
#define RELAY_PANEL_CHECK 20 // ds between sensor checks
#define RELAY_FUEL_LOW 0.2
#define RELAY_NEAR_RANGE 5

/// Returns the words for a panel action: on, off or work.
/proc/vehicle_panel_action_words(action, name)
	switch (action)
		if ("on")
			return "turn the [name] lever's parts on"
		if ("off")
			return "turn the [name] lever's parts off"
	return "throw the [name] lever"

/// Carries out action (on, off or work) on group name of vehicle A. Returns the number of parts that moved.
/proc/vehicle_panel_act(obj/structure/vehicleparts/axis/A, name, action)
	if (!A)
		return 0
	switch (action)
		if ("on")
			return A.vehicle_group_set(name, TRUE)
		if ("off")
			return A.vehicle_group_set(name, FALSE)
	return A.vehicle_group_work(name)

/// Asks user for a lever on A and an action for it. Returns list(name, action) or null.
/obj/structure/vehicle_lever_board/proc/panel_pick_action(obj/structure/vehicleparts/axis/A, mob/user, title)
	var/list/names = A.vehicle_group_names()
	if (!names.len)
		to_chat(user, SPAN_WARNING("Set up a lever first."))
		return null
	var/list/options = list()
	for (var/name in names)
		options += list(picker_option(name, "Act on the parts of this lever.", src, null, FALSE, name))
	var/name = pick_option(user, "Which lever?", title, options)
	if (!name)
		return null
	var/list/actions = list(
		picker_option("Turn on", "Open or switch on every part of the [name] lever.", src, null, FALSE, "on"),
		picker_option("Turn off", "Shut or switch off every part of the [name] lever.", src, null, FALSE, "off"),
		picker_option("Throw", "Work the [name] lever as a hand would.", src, null, FALSE, "work"))
	var/action = pick_option(user, "What should happen to the [name] lever's parts?", title, actions)
	if (!action)
		return null
	return list(name, action)

// ---- the vehicle port (code/modules/wiremod/shell/vehicle_port.dm) ----------------

/// Returns what a circuit reads of the vehicle on turf T: speed, moving, engine, heading (a direction), fuel and battery percentages, riders and the distance to target. Null off a vehicle.
/proc/vehicle_port_reading(turf/T, atom/target)
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(T)
	if (!A)
		return null
	var/moving = A.moving && A.currentspeed > 0
	var/cap = A.fuel_capacity_units()
	var/riders = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		for (var/mob/living/L in get_turf(F)) // any storey: vehicle_ground_leaves() checks the storey
			if (L.stat != DEAD && !vehicle_ground_leaves(L, get_turf(F), A))
				riders++
	var/turf/here = get_turf(A)
	var/turf/there = get_turf(target)
	return list(
		"speed" = moving ? A.currentspeed : 0,
		"moving" = moving ? TRUE : FALSE,
		"engine" = (A.engine && A.engine.on) ? TRUE : FALSE,
		"heading" = A.dir,
		"fuel" = cap > 0 ? round(100 * A.fuel_left() / cap) : 0,
		"battery" = A.uses_starter() ? round(max(0, A.battery_charge)) : 0,
		"riders" = riders,
		"distance" = (here && there && here.z == there.z) ? max(0, get_dist(here, there)) : null)

/// Acts on lever name of the vehicle on turf T. Returns the number of parts that moved, or null off a vehicle.
/proc/vehicle_port_work(turf/T, name, action)
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(T)
	if (!A)
		return null
	return vehicle_panel_act(A, name, action)

// ---- cam drum ---------------------------------------------------------------------------

/obj/structure/vehicle_lever_board/cam_drum
	name = "clockwork cam board"
	desc = "A lever board driven by a wound clockwork drum. Peg the drum with steps, each working a lever's parts a set number of seconds after the one before, then start it to play them in order."
	icon = 'icons/obj/contraptions.dmi'
	icon_state = "cam_drum"
	flammable = FALSE
	var/list/drum_steps = null // list(group, action, gap in seconds) per peg
	var/tmp/drum_running = FALSE

/obj/structure/vehicle_lever_board/cam_drum/persistence_runtime_var(key)
	return key == "drum_running" || ..()

/obj/structure/vehicle_lever_board/cam_drum/vehicle_group_functions()
	return list("drum" = "[name]")

/obj/structure/vehicle_lever_board/cam_drum/vehicle_group_state(function)
	return null

/obj/structure/vehicle_lever_board/cam_drum/vehicle_group_apply(function, on)
	if (function != "drum" || on == FALSE)
		return FALSE
	return start_drum()

/obj/structure/vehicle_lever_board/cam_drum/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("Its drum has [length(drum_steps)] peg\s[drum_running ? " and is turning" : ""]."))

/obj/structure/vehicle_lever_board/cam_drum/panel_options(obj/structure/vehicleparts/axis/A)
	. = list()
	. += list(picker_option("Start the drum", "Play the pegged steps in order: [drum_summary()].", src, null, !length(drum_steps) || drum_running, "drum_start"))
	. += list(picker_option("Peg a step", "Add a step at the end of the drum.", src, null, length(drum_steps) >= CAM_DRUM_STEPS, "drum_peg"))
	. += list(picker_option("Clear the drum", "Pull every peg out.", src, null, !length(drum_steps) || drum_running, "drum_clear"))

/obj/structure/vehicle_lever_board/cam_drum/panel_choice(obj/structure/vehicleparts/axis/A, choice, mob/user)
	switch (choice)
		if ("drum_start")
			if (start_drum())
				to_chat(user, SPAN_NOTICE("You wind and release the drum."))
		if ("drum_clear")
			if (!drum_running)
				drum_steps = null
				to_chat(user, SPAN_NOTICE("You pull every peg out of the drum."))
		if ("drum_peg")
			var/list/picked = panel_pick_action(A, user, name)
			if (!picked)
				return
			var/gap = player_input(user, "Seconds after the step before (0 to [CAM_DRUM_MAX_GAP]):", name, 2, "num", null, TRUE)
			if (isnull(gap) || QDELETED(src) || !Adjacent(user))
				return
			if (peg_step(picked[1], picked[2], gap))
				to_chat(user, SPAN_NOTICE("You peg a step to [vehicle_panel_action_words(picked[2], picked[1])] after [clamp(round(gap), 0, CAM_DRUM_MAX_GAP)] second\s."))

/// Returns the drum's steps in words.
/obj/structure/vehicle_lever_board/cam_drum/proc/drum_summary()
	if (!length(drum_steps))
		return "none"
	var/list/words = list()
	for (var/list/step in drum_steps)
		words += "[step[3]]s: [step[2]] [step[1]]"
	return jointext(words, ", ")

/// Adds a step to the drum. Returns TRUE when it was pegged.
/obj/structure/vehicle_lever_board/cam_drum/proc/peg_step(name, action, gap)
	if (length(drum_steps) >= CAM_DRUM_STEPS || !name || !(action in list("on", "off", "work")))
		return FALSE
	LAZYADD(drum_steps, list(list("[name]", action, clamp(round(gap), 0, CAM_DRUM_MAX_GAP))))
	return TRUE

/// Starts the drum turning. Returns TRUE when it started.
/obj/structure/vehicle_lever_board/cam_drum/proc/start_drum()
	if (drum_running || !length(drum_steps) || !vehicle_axis_at(get_turf(src)))
		return FALSE
	drum_running = TRUE
	playsound(get_turf(src), 'sound/machines/click.ogg', 40, TRUE)
	queue_step(1)
	return TRUE

/// Waits for step index's gap, then plays it.
/obj/structure/vehicle_lever_board/cam_drum/proc/queue_step(index)
	if (index > length(drum_steps))
		drum_running = FALSE
		return
	var/list/step = drum_steps[index]
	var/gap = step[3] * 10
	// Only the first step plays at once; later steps wait at least a tick, so
	// drums that start each other never play a whole chain in one call.
	if (gap <= 0 && index == 1)
		play_step(index)
	else
		addtimer(CALLBACK(src, PROC_REF(play_step), index), max(1, gap))

/// Plays step index and queues the next one.
/obj/structure/vehicle_lever_board/cam_drum/proc/play_step(index)
	if (QDELETED(src) || !drum_running)
		return
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(get_turf(src))
	if (!A || index > length(drum_steps))
		drum_running = FALSE
		return
	var/list/step = drum_steps[index]
	vehicle_panel_act(A, step[1], step[2])
	queue_step(index + 1)

// ---- relay panel ------------------------------------------------------------------------

/obj/structure/vehicle_lever_board/relay_panel
	name = "relay panel"
	desc = "A lever board with a bank of electric relays. Wire a relay from a sensor to a lever: when the sensor comes on, the relay turns that lever's parts on or off or throws it. It runs off the vehicle's battery."
	icon = 'icons/obj/contraptions.dmi'
	icon_state = "relay_closed"
	flammable = FALSE
	var/list/relay_rules = null // list(sensor, group, action) per relay
	var/tmp/list/relay_last = null // sensor = last reading
	var/tmp/relay_timer = null

/obj/structure/vehicle_lever_board/relay_panel/persistence_runtime_var(key)
	return key == "relay_last" || key == "relay_timer" || ..()

/obj/structure/vehicle_lever_board/relay_panel/after_load()
	..()
	relay_wake()

/obj/structure/vehicle_lever_board/relay_panel/Destroy()
	if (relay_timer)
		deltimer(relay_timer)
		relay_timer = null
	return ..()

/obj/structure/vehicle_lever_board/relay_panel/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("[length(relay_rules)] of its relays [length(relay_rules) == 1 ? "is" : "are"] wired."))

/// Returns sensor = description for every sensor a relay panel reads.
/proc/relay_panel_sensors()
	return list(
		"moving" = "the vehicle is moving",
		"stopped" = "the vehicle stands still",
		"engine running" = "the engine is running",
		"fuel low" = "the tank is under a fifth full",
		"someone at a door" = "someone stands outside beside a door",
		"someone near" = "anyone stands within five tiles outside the vehicle")

/obj/structure/vehicle_lever_board/relay_panel/panel_options(obj/structure/vehicleparts/axis/A)
	. = list()
	var/list/sensors = relay_panel_sensors()
	for (var/i in 1 to length(relay_rules))
		var/list/rule = relay_rules[i]
		. += list(picker_option("Unwire: when [rule[1]], [rule[3]] [rule[2]]", "When [sensors[rule[1]]], [vehicle_panel_action_words(rule[3], rule[2])]. Pick it to take the wires off.", src, null, FALSE, "relay_cut:[i]"))
	. += list(picker_option("Wire a relay", "Join a sensor to a lever.", src, null, length(relay_rules) >= RELAY_PANEL_RULES, "relay_wire"))

/obj/structure/vehicle_lever_board/relay_panel/panel_choice(obj/structure/vehicleparts/axis/A, choice, mob/user)
	if (choice == "relay_wire")
		var/list/sensors = relay_panel_sensors()
		var/list/options = list()
		for (var/sensor in sensors)
			options += list(picker_option(sensor, "Comes on when [sensors[sensor]].", src, null, FALSE, sensor))
		var/sensor = pick_option(user, "Which sensor?", name, options)
		if (!sensor)
			return
		var/list/picked = panel_pick_action(A, user, name)
		if (!picked || QDELETED(src) || !Adjacent(user))
			return
		if (wire_relay(sensor, picked[1], picked[2]))
			to_chat(user, SPAN_NOTICE("You wire a relay: when [sensors[sensor]], it will [vehicle_panel_action_words(picked[2], picked[1])]."))
		return
	if (copytext(choice, 1, 11) == "relay_cut:")
		var/index = text2num(copytext(choice, 11))
		if (index >= 1 && index <= length(relay_rules))
			relay_rules.Cut(index, index + 1)
			if (!relay_rules.len)
				relay_rules = null
			to_chat(user, SPAN_NOTICE("You take the wires off that relay."))

/// Adds a relay rule. Returns TRUE when it was wired.
/obj/structure/vehicle_lever_board/relay_panel/proc/wire_relay(sensor, name, action)
	if (length(relay_rules) >= RELAY_PANEL_RULES || !(sensor in relay_panel_sensors()) || !name || !(action in list("on", "off", "work")))
		return FALSE
	LAZYADD(relay_rules, list(list(sensor, "[name]", action)))
	relay_wake()
	return TRUE

/// Starts the sensor checks if the panel has relays wired and none are running.
/obj/structure/vehicle_lever_board/relay_panel/proc/relay_wake()
	if (relay_timer || !length(relay_rules) || QDELETED(src))
		return
	relay_timer = addtimer(CALLBACK(src, PROC_REF(relay_tick)), RELAY_PANEL_CHECK, TIMER_STOPPABLE)

/obj/structure/vehicle_lever_board/relay_panel/proc/relay_tick()
	relay_timer = null
	if (QDELETED(src) || !length(relay_rules))
		return
	relay_check()
	relay_wake()

/// Returns TRUE when the panel has power from its vehicle's battery.
/obj/structure/vehicle_lever_board/relay_panel/proc/relay_powered(obj/structure/vehicleparts/axis/A)
	return A && A.uses_starter() && A.battery_charge > 0

/// Reads sensor on vehicle A. Returns TRUE when it is on.
/obj/structure/vehicle_lever_board/relay_panel/proc/relay_reading(obj/structure/vehicleparts/axis/A, sensor)
	switch (sensor)
		if ("moving")
			return A.moving && A.currentspeed > 0
		if ("stopped")
			return !(A.moving && A.currentspeed > 0)
		if ("engine running")
			return A.engine && A.engine.on
		if ("fuel low")
			var/cap = A.fuel_capacity_units()
			return cap > 0 && A.fuel_left() < cap * RELAY_FUEL_LOW
		if ("someone at a door")
			for (var/obj/structure/vehicleparts/frame/F in A.components)
				if (!F.has_hand_door())
					continue
				for (var/mob/living/human/H in range(1, F))
					if (H.stat != DEAD && vehicle_axis_at(get_turf(H)) != A)
						return TRUE
			return FALSE
		if ("someone near")
			// Measured from every frame, so the panel's place aboard does not matter.
			var/list/seen = list()
			for (var/obj/structure/vehicleparts/frame/F in A.components)
				for (var/mob/living/human/H in range(RELAY_NEAR_RANGE, get_turf(F)))
					if (seen[H])
						continue
					seen[H] = TRUE
					if (H.stat != DEAD && vehicle_axis_at(get_turf(H)) != A)
						return TRUE
			return FALSE
	return FALSE

/// Reads every wired sensor once and acts on each that has come on since the last check. Returns the number of relays that acted.
/obj/structure/vehicle_lever_board/relay_panel/proc/relay_check()
	. = 0
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(get_turf(src))
	if (!relay_powered(A))
		relay_last = null
		return
	var/list/now = list()
	for (var/list/rule in relay_rules)
		var/sensor = rule[1]
		if (isnull(now[sensor]))
			now[sensor] = relay_reading(A, sensor) ? TRUE : FALSE
		var/was = relay_last ? relay_last[sensor] : FALSE
		if (now[sensor] && !was)
			vehicle_panel_act(A, rule[2], rule[3])
			.++
	relay_last = now
	if (.)
		playsound(get_turf(src), 'sound/machines/click.ogg', 30, TRUE)

#undef CAM_DRUM_STEPS
#undef CAM_DRUM_MAX_GAP
#undef RELAY_PANEL_RULES
#undef RELAY_PANEL_CHECK
#undef RELAY_FUEL_LOW
#undef RELAY_NEAR_RANGE
