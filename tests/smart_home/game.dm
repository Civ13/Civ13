// Smart hub fixture (code/modules/1713/smart_home.dm): pairing, rights,
// fixed voice commands, smart locks, timers and a native save round trip.
var/smart_failures = 0
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 12
	maxz = 2
	turf = /turf
	visibility = 0
/world/OpenPort(port)
	return port == "none" ? ..() : FALSE
/obj/map_metadata/smart_fixture/New()
	return
/mob/living/human/smart_fixture
	var/fixture_identity = null
/mob/living/human/smart_fixture/New()
	species = new /datum/species/human
	body_build = new /datum/body_build
	bloodstr = new /datum/reagents/metabolism(1000, src, CHEM_BLOOD)
	ingested = new /datum/reagents/metabolism(1000, src, CHEM_INGEST)
	touching = new /datum/reagents/metabolism(1000, src, CHEM_TOUCH)
	reagents = bloodstr
	vessel = new /datum/reagents(1000, src)
/mob/living/human/smart_fixture/smart_hub_identity()
	return fixture_identity
// A thermostat whose reading the fixture sets, so heating checks need no climate.
/obj/structure/smart_thermostat/fixture
	var/fixed_reading = 10
/obj/structure/smart_thermostat/fixture/reading()
	return fixed_reading
/proc/smart_check(condition, label)
	if (!condition)
		smart_failures++
	world.log << "[condition ? "PASS" : "FAIL:"] [label]"
/world/Error(exception/e)
	smart_failures++
	world.log << "runtime error: [e] [e.file]:[e.line]"
/proc/smart_fixture_person(x, identity, name)
	var/mob/living/human/smart_fixture/P = new(locate(x, 5, 1))
	P.fixture_identity = identity
	P.real_name = name
	P.name = name
	P.stat = CONSCIOUS
	return P
/world/New()
	OpenPort("none")
	generate_gameid()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	movementMachine = new
	map = new /obj/map_metadata/smart_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.ordinal_age = 9
	try
		smart_check(smart_clean_text("What's the TIME, hub?!", 200) == "whats the time hub", "speech is cleaned to plain lowercase words")
		build_research_tree()
		var/datum/research_node/node = get_research_node("smart_home")
		smart_check(node && node.era_tier == 9 && ("consumer_electronics" in node.prereqs), "Smart Home node follows Consumer Electronics in 2026")
		smart_check(get_recipe_node_req("/obj/structure/smart_hub") == "smart_home" && get_recipe_node_req("/obj/structure/smart_speaker") == "smart_home" && get_recipe_node_req("/obj/item/weapon/smart_lock") == "smart_home", "smart home recipes need the Smart Home node")
		// One powered cable run along y = 3, a device on each tile.
		var/list/run = list()
		for (var/x = 3, x <= 8, x++)
			var/obj/structure/cable/link = new(locate(x, 3, 1))
			if (run.len)
				var/obj/structure/cable/previous = run[run.len]
				previous.connections |= link
				link.connections |= previous
			run += link
		var/obj/structure/cable/C3 = run[1]
		var/obj/structure/engine/E = new(C3.loc)
		E.on = TRUE
		E.maxpower = 100
		C3.connections |= E
		E.connections |= C3
		var/obj/structure/smart_hub/hub = new(locate(3, 3, 1))
		var/obj/structure/lamp/lamp_big/led/lamp = new(locate(4, 3, 1))
		var/obj/structure/simple_door/door = new(locate(5, 3, 1))
		var/obj/structure/telecom/radio = new(locate(6, 3, 1))
		var/obj/structure/smart_speaker/speaker = new(locate(8, 3, 1))
		radio.enabled = TRUE
		var/list/devices = list(hub, lamp, door, radio, speaker)
		for (var/i = 1, i <= devices.len, i++)
			var/obj/O = devices[i]
			var/obj/structure/cable/under = locate(/obj/structure/cable) in O.loc
			SET_LAZY_ON(O, powersource, under)
			under.connections |= O
		var/obj/item/weapon/smart_lock/lock = new(locate(5, 4, 1))
		door.smart_lock_fitted = TRUE
		door.powerneeded = 0.2
		qdel(lock)
		// A second, separate network a few tiles away.
		var/obj/structure/cable/far_cable = new(locate(12, 3, 1))
		var/obj/structure/engine/far_engine = new(far_cable.loc)
		far_engine.on = TRUE
		far_engine.maxpower = 100
		far_cable.connections |= far_engine
		far_engine.connections |= far_cable
		var/obj/structure/lamp/lamp_big/led/far_lamp = new(far_cable.loc)
		SET_LAZY_ON(far_lamp, powersource, far_cable)
		far_cable.connections |= far_lamp
		smart_check(hub.hub_id && hub.operational() && (hub in smart_hubs), "a powered hub runs and has an id")
		smart_check(far_lamp.draw_cable_power() && lamp.draw_cable_power() && door.draw_cable_power() && radio.draw_cable_power(), "every device draws power")
		smart_check(hub.reaches(lamp) && hub.reaches(door) && hub.reaches(radio) && !hub.reaches(far_lamp), "the hub reaches its own network only")
		smart_check(lamp.smart_kind() == "light" && door.smart_kind() == "lock" && radio.smart_kind() == "plug" && !speaker.smart_kind() && !hub.smart_kind(), "device kinds")
		var/list/pairable = hub.pairable()
		smart_check((lamp in pairable) && (door in pairable) && (radio in pairable) && !(far_lamp in pairable), "pairing offers only its network's devices")
		smart_check(hub.pair(lamp, "Kitchen Light") == "Paired kitchen light." && hub.pair(door, "front door") == "Paired front door." && hub.pair(radio, "radio") == "Paired radio.", "pair three devices")
		smart_check(hub.pair(far_lamp, "barn light") != "Paired barn light." && !far_lamp.smart_hub_id, "a device on another network is refused")
		smart_check(hub.devices().len == 3, "three paired devices")
		var/mob/living/human/smart_fixture/owner = smart_fixture_person(3, "owner", "Ola")
		var/mob/living/human/smart_fixture/resident = smart_fixture_person(4, "resident", "Remy")
		var/mob/living/human/smart_fixture/guest = smart_fixture_person(5, "guest", "Gus")
		hub.owner_ckey = "owner"
		hub.owner_name = "Ola"
		hub.residents["resident"] = "Remy"
		smart_check(hub.access_level(owner) == 2 && hub.access_level(resident) == 1 && hub.access_level(guest) == 0, "owner, resident and guest rights")
		smart_check(hub.strip_wake("Hub, lights off!") == "lights off" && hub.strip_wake("hey hub status") == "status" && hub.strip_wake("hub") == "", "wake name starts a command")
		smart_check(isnull(hub.strip_wake("the hub is broken")) && isnull(hub.strip_wake("Hubert, lights off")), "lines not starting with the name are ignored")
		smart_check(findtext(hub.run_command(guest, "kitchen light off"), "Only residents") && !lamp.smart_off, "a guest cannot switch devices")
		smart_check(hub.run_command(resident, "turn off the kitchen light") == "Kitchen light off." && lamp.smart_off, "a resident switches the light off")
		smart_check(!lamp.draw_cable_power() && !hub.reaches(far_lamp) && hub.reaches(lamp), "a switched-off light draws no power but stays reachable")
		smart_check(hub.run_command(resident, "lights on") == "Kitchen light on." && !lamp.smart_off && lamp.draw_cable_power(), "lights on")
		smart_check(hub.run_command(owner, "radio off") == "Radio off." && !radio.draw_cable_power() && !radio.operational(), "a plug cuts a machine's power")
		smart_check(hub.run_command(owner, "toggle radio") == "Radio on." && radio.draw_cable_power(), "toggle switches it back")
		smart_check(findtext(hub.run_command(owner, "lock the front door"), "Front door locked") && door.locked, "lock a door by voice")
		smart_check(!door.canOpen(guest) && door.door_hand_locked(guest), "a guest cannot open the locked door")
		smart_check(door.canOpen(resident) && !door.locked, "a resident's hand opens the smart lock")
		door.locked = TRUE
		E.on = FALSE
		smart_check(!hub.operational() && door.door_hand_locked(resident) && door.locked, "with no power the lock stays shut")
		E.on = TRUE
		smart_check(hub.run_command(resident, "unlock front door") == "Front door unlocked." && !door.locked, "unlock by voice")
		door.state = TRUE
		smart_check(findtext(hub.run_command(resident, "lock up"), "front door is open") && !door.locked, "an open door is not locked")
		door.state = FALSE
		smart_check(hub.run_command(resident, "lock up") == "Front door locked." && door.locked, "lock up")
		smart_check(findtext(hub.run_command(guest, "status"), "online") && findtext(hub.run_command(owner, "status"), "1 of 1 light on"), "status by rights")
		smart_check(findtext(hub.run_command(resident, "devices"), "front door locked"), "device list")
		smart_check(findtext(hub.run_command(guest, "what time is it"), "It is "), "time of day")
		smart_check(findtext(hub.run_command(guest, "sing a song"), "help"), "unknown requests point to help")
		smart_check(hub.run_command(resident, "set a timer for 5 minutes") == "Timer set for 5 minutes." && hub.timer_left.len == 1 && hub.timer_left[1] == 3000 && (hub in processing_objects), "set a timer")
		smart_check(findtext(hub.run_command(resident, "timer 2 hours"), "1 hour") && hub.timer_left.len == 1, "timers are capped at an hour")
		hub.advance_timers(600)
		smart_check(hub.timer_left[1] == 2400 && findtext(hub.run_command(resident, "timers"), "4 minutes left"), "a timer counts down")
		smart_check(hub.run_command(resident, "cancel timers") == "Cancelled 1 timer." && !hub.timer_left.len, "cancel timers")
		hub.run_command(resident, "timer 10 seconds")
		smart_check(hub.advance_timers(100) == PROCESS_KILL && !hub.timer_left.len, "a finished timer rings and stops processing")
		smart_check(hub.heard(resident, "Hub, status", hub) && !hub.heard(resident, "Hub, status", hub), "one reply per two seconds")
		hub.last_reply = -100
		smart_check(!hub.heard(resident, "lights off", hub) && !lamp.smart_off, "speech without the name is ignored")
		var/mob/living/human/smart_fixture/visitor = smart_fixture_person(9, "resident", "Remy far")
		visitor.loc = locate(9, 3, 1)
		smart_check(!hub.heard(visitor, "hub, lights off", hub) && !lamp.smart_off, "too far from the hub")
		speaker.hear_talk(visitor, "hub, lights off", "says", null)
		smart_check(lamp.smart_off, "a satellite speaker carries the command to the hub")
		hub.residents -= "resident"
		smart_check(hub.access_level(resident) == 0 && findtext(hub.run_command(resident, "lights on"), "Only residents"), "a removed resident loses access")
		hub.residents["resident"] = "Remy"
		resident.civilization = "Harbour"
		guest.civilization = "Harbour"
		hub.share_faction = TRUE
		hub.owner_faction = "Harbour"
		smart_check(hub.access_level(guest) == 1, "sharing with the owner's faction")
		hub.share_faction = FALSE
		smart_check(findtext(hub.pair(lamp, "radio"), "Another device") || findtext(hub.pair(lamp, "radio"), "not on"), "names stay unique")
		smart_check(hub.pair(far_lamp, "lights") == "Pick another name.", "reserved names are refused")
		hub.hub_name = "jarvis two"
		smart_check(hub.strip_wake("Jarvis two, lights on") == "lights on" && isnull(hub.strip_wake("hub, lights on")), "renamed hub answers its new name")
		// Phase 2: sensors, readings, alarm, heating and routines.
		var/obj/structure/smart_sensor/sensor = new(locate(7, 3, 1))
		var/obj/structure/smart_sensor/doorbell/camera = new(locate(6, 3, 1))
		var/obj/structure/smart_thermostat/fixture/thermostat = new(locate(4, 3, 1))
		var/obj/structure/smart_heater/heater = new(locate(4, 3, 1))
		var/obj/structure/closet/fridge/fridge = new(locate(5, 3, 1))
		var/obj/structure/hydroponics_tray/tray = new(locate(8, 3, 1))
		var/obj/structure/factory_monitor/monitor = new(locate(9, 6, 1))
		var/obj/structure/factory_monitor/far_monitor = new(locate(30, 10, 1))
		for (var/obj/O in list(sensor, camera, thermostat, heater, fridge, tray))
			var/obj/structure/cable/under = locate(/obj/structure/cable) in O.loc
			SET_LAZY_ON(O, powersource, under)
			under.connections |= O
		smart_check(sensor.smart_kind() == "sensor" && camera.smart_kind() == "camera" && thermostat.smart_kind() == "thermostat" && heater.smart_kind() == "heater" && fridge.smart_kind() == "fridge" && tray.smart_kind() == "garden" && monitor.smart_kind() == "factory", "phase 2 device kinds")
		smart_check(get_recipe_node_req("/obj/structure/smart_sensor") == "smart_home" && get_recipe_node_req("/obj/structure/smart_sensor/doorbell") == "smart_home" && get_recipe_node_req("/obj/structure/smart_thermostat") == "smart_home" && get_recipe_node_req("/obj/structure/smart_heater") == "smart_home", "phase 2 recipes need the Smart Home node")
		var/list/offered = hub.pairable()
		smart_check((monitor in offered) && !(far_monitor in offered), "a factory monitor pairs by being near the hub, not by cable")
		smart_check(hub.pair(sensor, "hall sensor") == "Paired hall sensor." && hub.pair(camera, "porch camera") == "Paired porch camera." && hub.pair(thermostat, "hall thermostat") == "Paired hall thermostat." && hub.pair(heater, "hall heater") == "Paired hall heater." && hub.pair(fridge, "fridge") == "Paired fridge." && hub.pair(tray, "tomato tray") == "Paired tomato tray." && hub.pair(monitor, "factory") == "Paired factory.", "pair seven phase 2 devices")
		smart_check(hub.devices().len == 10, "ten paired devices")
		guest.loc = locate(30, 5, 1)
		owner.loc = locate(31, 5, 1)
		resident.loc = locate(32, 5, 1)
		visitor.loc = locate(33, 5, 1)
		var/obj/item/weapon/smart_lock/spare = new(fridge)
		smart_check(findtext(hub.run_command(guest, "what's in the fridge"), "Only residents"), "a guest cannot read the fridge")
		smart_check(findtext(hub.run_command(resident, "what's in the fridge?"), "Fridge: smart lock."), "the fridge lists what is inside")
		qdel(spare)
		tray.crop = "tomato"
		tray.stage = 2
		tray.water_units = 0
		smart_check(findtext(hub.run_command(resident, "do the plants need water"), "tomato tray has tomato at stage 2 with 0 water, needs water"), "the garden sensor reports a thirsty tray")
		smart_check(findtext(hub.run_command(resident, "factory status"), "factory sees no machines"), "the factory link reads its monitor")
		smart_check(findtext(hub.run_command(resident, "temperature"), "Hall thermostat reads 10 C. The heating is off."), "the thermostat reading")
		smart_check(findtext(hub.run_command(guest, "heating 20"), "Only residents") && isnull(hub.heating_target), "a guest cannot set the heating")
		smart_check(hub.run_command(resident, "set the heating to 20") == "Heating to 20 C." && hub.heating_target == 20 && (hub in processing_objects), "set the heating")
		smart_check(findtext(hub.run_command(resident, "heating 90"), "from 5 to 30") && hub.heating_target == 20, "the heating has a sane range")
		heater.smart_off = TRUE
		hub.heating_step(hub.devices())
		smart_check(!heater.smart_off && heater.heating() && smart_heater_near(locate(4, 4, 1)) && !smart_heater_near(locate(4, 9, 1)), "a cold room turns the heater on and it warms the tiles near it")
		thermostat.fixed_reading = 23
		hub.heating_step(hub.devices())
		smart_check(!heater.smart_off, "the heater holds its state for a minute")
		hub.next_heating_switch = 0
		hub.heating_step(hub.devices())
		smart_check(heater.smart_off && !heater.heating() && !smart_heater_near(locate(4, 4, 1)), "a warm room turns the heater off")
		smart_check(hub.run_command(resident, "heating off") == "Heating off." && isnull(hub.heating_target), "heating off")
		smart_check(hub.run_command(resident, "warm the hall") == "Warming up hall heater." && !heater.smart_off, "warm a room by voice")
		smart_check(findtext(hub.run_command(guest, "at dusk kitchen light off"), "Only residents") && !hub.routines.len, "a guest cannot set routines")
		smart_check(hub.run_command(resident, "at dusk kitchen light off") == "Routine 1: at dusk, kitchen light off.", "a time-of-day routine")
		smart_check(hub.run_command(resident, "when the hall sensor sees someone at night call me") == "Routine 2: when hall sensor sees someone at night, call residents' phones.", "a sensor routine at night")
		smart_check(hub.run_command(resident, "when front door opens kitchen light on") == "Routine 3: when front door opens, kitchen light on.", "a door routine")
		smart_check(hub.run_command(resident, "when porch camera rings radio on") == "Routine 4: when porch camera rings, radio on.", "a doorbell routine")
		smart_check(findtext(hub.run_command(resident, "at dusk unlock the front door"), "cannot unlock") && hub.routines.len == 4, "a routine can never unlock a door")
		smart_check(findtext(hub.run_command(resident, "when the attic sensor sees someone lights on"), "can't find a sensor called attic sensor"), "a routine needs a real sensor")
		smart_check(findtext(hub.run_command(resident, "at teatime lights on"), "dawn, morning"), "a routine needs a time of day")
		smart_check(hub.run_command(null, "unlock front door", TRUE) == "Routines never unlock doors." && hub.run_command(null, "disarm alarm", TRUE) == "Routines never disarm the alarm.", "routine rights stop short of unlocking and disarming")
		smart_check(findtext(hub.run_command(resident, "routines"), "1: at dusk, kitchen light off"), "list routines")
		time_of_day = "Afternoon"
		lamp.smart_off = FALSE
		hub.routine_step()
		smart_check(!lamp.smart_off && hub.last_period == "afternoon", "the hub notes the time without firing")
		time_of_day = "Evening"
		hub.routine_step()
		smart_check(lamp.smart_off, "at dusk the routine switches the light off")
		smart_check(findtext(hub.run_command(resident, "arm the alarm"), "Alarm armed") && hub.armed, "arm the alarm")
		time_of_day = "Night"
		hub.routine_step()
		smart_check(!isnull(sensor.last_seen) && !sensor.last_seen.len, "the sensor's first look sees nobody")
		guest.loc = locate(7, 5, 1)
		hub.last_alert = null
		hub.routine_step()
		smart_check(hub.next_alarm > world.time && findtext(hub.last_alert, "Someone passed hall sensor"), "a stranger at night sounds the alarm and the routine calls the phones")
		hub.last_alert = null
		hub.routine_step()
		smart_check(isnull(hub.last_alert), "someone standing still does not set it off again")
		smart_check(hub.run_command(resident, "disarm alarm") == "Alarm disarmed." && !hub.armed, "disarm the alarm")
		door.locked = FALSE
		door.state = FALSE
		hub.routine_step()
		door.state = TRUE
		hub.routine_step()
		smart_check(!lamp.smart_off, "an opened smart door runs its routine")
		door.state = FALSE
		guest.loc = locate(6, 4, 1)
		radio.smart_off = TRUE
		hub.last_alert = null
		smart_check(camera.ring(guest) && findtext(hub.last_alert, "Doorbell at porch camera: Gus") && !radio.smart_off, "the doorbell names the visitor, buzzes phones and runs its routine")
		smart_check(findtext(hub.run_command(resident, "who's at the door?"), "at porch camera: Gus"), "who is at the door")
		smart_check(hub.run_command(resident, "forget routine 4") == "Forgot routine 4." && hub.routines.len == 3, "forget a routine")
		// Phase 3: questions for the Ask for help model and its one action.
		smart_check(findtext(hub.run_command(resident, "how do i make bronze"), "can't answer questions right now") && findtext(hub.run_command(resident, "how do i make bronze"), "Ask for help"), "with no helper the hub says so in one line")
		smart_check(findtext(hub.assistant_offline("my kitchen is too dark"), "Try: lights on"), "the offline reply names matching fixed commands")
		var/list/context = hub.assistant_context(SMART_RESIDENT)
		var/list/guest_context = hub.assistant_context(SMART_GUEST)
		var/list/context_devices = context["devices"]
		var/list/guest_devices = guest_context["devices"]
		var/list/guest_actions = guest_context["actions"]
		smart_check(context_devices.len == 10 && context["access"] == "resident" && !guest_devices.len && !guest_actions.len, "residents send devices and actions, guests send neither")
		var/obj/structure/life_support/heater/habitat_heater = new(locate(3, 3, 1))
		SET_LAZY_ON(habitat_heater, powersource, C3)
		C3.connections |= habitat_heater
		hub.pair(habitat_heater, "habitat heater")
		hub.assistant_asker = resident
		lamp.smart_off = FALSE
		door.locked = TRUE
		var/timers_before = hub.timer_left.len
		smart_check(hub.assistant_answer(list("status" = "ok", "answer" = "Sure.", "action" = list("name" = "switch_off", "target" = "kitchen light"))) == "Sure. Kitchen light off." && lamp.smart_off, "the model switches a light for a resident")
		smart_check(findtext(hub.assistant_answer(list("status" = "ok", "answer" = "Okay.", "action" = list("name" = "switch_off", "target" = "front door"))), "switch front door for you") && door.locked, "the model cannot touch a door")
		smart_check(findtext(hub.assistant_answer(list("status" = "ok", "answer" = "Okay.", "action" = list("name" = "switch_off", "target" = "habitat heater"))), "switch habitat heater for you") && !habitat_heater.smart_off, "the model cannot touch life support")
		smart_check(hub.assistant_answer(list("status" = "ok", "answer" = "Okay.", "action" = list("name" = "unlock", "target" = "front door"))) == "Okay." && door.locked, "an action off the list is ignored")
		smart_check(findtext(hub.assistant_answer(list("status" = "ok", "answer" = "Okay.", "action" = list("name" = "timer", "value" = 120))), "Timer set for 2 minutes") && hub.timer_left.len == timers_before + 1, "the model sets a timer")
		hub.timer_left.len = timers_before
		hub.timer_names.len = timers_before
		smart_check(findtext(hub.assistant_answer(list("status" = "ok", "answer" = "Okay.", "action" = list("name" = "heating", "value" = 19))), "Heating to 19 C") && hub.heating_target == 19, "the model sets the heating")
		// The answer comes in after the hub was switched off.
		var/datum/player_help/helper = player_help()
		lamp.smart_off = FALSE
		for (var/on in list(FALSE, TRUE))
			hub.assistant_slot = 1
			hub.assistant_id = "late"
			hub.assistant_deadline = world.time + 600
			fdel("[helper.root]1.response.json")
			text2file(json_encode(list("id" = "late", "status" = "ok", "answer" = "Sure.", "action" = list("name" = "switch_off", "target" = "kitchen light"))), "[helper.root]1.response.json")
			hub.enabled = on
			hub.assistant_poll()
			smart_check(!hub.assistant_slot && lamp.smart_off == on, on ? "one that is on does what the answer says" : "a hub switched off meanwhile does nothing with the answer")
			hub.assistant_asker = resident
		hub.assistant_asker = guest
		smart_check(findtext(hub.assistant_answer(list("status" = "ok", "answer" = "Okay.", "action" = list("name" = "switch_on", "target" = "kitchen light"))), "Only residents") && lamp.smart_off, "a guest's question never switches anything")
		smart_check(findtext(hub.assistant_answer(list("status" = "busy")), "busy") && findtext(hub.assistant_answer(list("status" = "unavailable")), "Ask for help"), "busy and failed answers")
		smart_check(hub.assistant_answer(list("status" = "ok", "answer" = "<b>Hi</b>")) == "&lt;b&gt;Hi&lt;/b&gt;", "model text is escaped before it is spoken")
		hub.assistant_done()
		hub.unpair(habitat_heater)
		qdel(habitat_heater)
		// Phases 4 and 5: the station steward on two docked habitat modules.
		var/obj/structure/habitat_core/core_one = habitat_unfold(locate(20, 6, 2), "quarters", /obj/structure/habitat_core, SOUTH, FALSE)
		var/obj/structure/habitat_core/core_two = habitat_unfold(locate(24, 6, 2), "greenhouse", /obj/structure/habitat_core, SOUTH, FALSE)
		var/obj/structure/simple_door/habitat_hatch/shared_hatch = locate() in locate(22, 6, 2)
		smart_check(core_one && core_two && shared_hatch && !core_one.breaches() && !core_two.breaches(), "two docked modules share a shut hatch")
		var/list/station_run = list()
		for (var/x = 21, x <= 25, x++)
			var/obj/structure/cable/link = new(locate(x, 7, 2))
			if (station_run.len)
				var/obj/structure/cable/previous = station_run[station_run.len]
				previous.connections |= link
				link.connections |= previous
			station_run += link
		var/obj/structure/cable/station_start = station_run[1]
		var/obj/structure/engine/station_engine = new(station_start.loc)
		station_engine.on = TRUE
		station_engine.maxpower = 100
		station_start.connections |= station_engine
		station_engine.connections |= station_start
		var/obj/structure/smart_hub/steward/steward = new(locate(21, 7, 2))
		var/obj/structure/smart_speaker/module_speaker = new(locate(25, 7, 2))
		var/obj/structure/life_support/scrubber/scrubber = new(locate(21, 7, 2))
		var/obj/structure/battery/lithium_ion/bank = new(locate(23, 7, 2))
		for (var/obj/O in list(steward, module_speaker, scrubber, bank))
			var/obj/structure/cable/under = locate(/obj/structure/cable) in O.loc
			SET_LAZY_ON(O, powersource, under)
			under.connections |= O
		steward.owner_ckey = "owner"
		steward.owner_name = "Ola"
		steward.residents["resident"] = "Remy"
		smart_check(get_recipe_node_req("/obj/structure/smart_hub/steward") == "smart_home" && steward.hub_name == "steward" && (steward in processing_objects) && steward.needs_processing(), "the steward is a Smart Home console that always watches")
		var/list/station = steward.station_cores()
		smart_check(station.len == 2 && station[1] == core_one && station[2] == core_two, "the steward finds its own module, then the one through the hatch")
		smart_check(findtext(steward.run_command(guest, "air status"), "All 2 modules are breathable"), "anyone hears the air status")
		smart_check(findtext(steward.run_command(resident, "modules"), "module 2 (greenhouse)"), "module list")
		smart_check(steward.operational() && scrubber.draw_cable_power() && module_speaker.draw_cable_power(), "the station grid powers the steward, a speaker and a scrubber")
		smart_check(steward.pair(scrubber, "scrubber") == "Paired scrubber." && steward.run_command(resident, "scrubber off") == "Scrubber off." && scrubber.smart_off && findtext(steward.run_command(resident, "life support"), "scrubber in module 1 switched off"), "life support pairs like a plug and reports")
		steward.run_command(resident, "scrubber on")
		steward.assistant_asker = resident
		smart_check(findtext(steward.assistant_answer(list("status" = "ok", "answer" = "Okay.", "action" = list("name" = "switch_off", "target" = "scrubber"))), "switch scrubber for you") && !scrubber.smart_off, "the model can never switch life support")
		steward.assistant_done()
		smart_check(findtext(steward.run_command(resident, "dock"), "button press at the steward console") && findtext(steward.run_command(resident, "reboost"), "button press") && findtext(steward.run_command(resident, "open module 2"), "Hatches open by hand"), "docking, thrusters and opening hatches never by voice")
		steward.station_check()
		smart_check(steward.warned && !steward.warned.len, "a healthy station raises no warning")
		var/datum/habitat_ledger/air_two = core_two.air()
		air_two.oxygen = 5 * air_two.volume
		steward.last_alert = null
		steward.station_check()
		smart_check(("2:oxygen" in steward.warned) && findtext(steward.last_alert, "Warning: module 2 (greenhouse) oxygen is low"), "low oxygen in module 2 is announced and buzzes phones")
		steward.last_alert = null
		steward.station_check()
		smart_check(isnull(steward.last_alert), "a standing warning is not repeated")
		smart_check(findtext(steward.run_command(guest, "oxygen"), "module 2 (greenhouse) oxygen is low"), "the air report names the problem")
		core_two.fill_fresh()
		steward.station_check()
		smart_check(steward.last_alert == "All modules are safe again." && !steward.warned.len, "the all-clear once it is fixed")
		var/turf/hull = locate(18, 6, 2)
		hull.ChangeTurf(/turf/floor/habitat, FALSE, FALSE)
		steward.station_check()
		smart_check(findtext(steward.last_alert, "module 1 (quarters) has 1 breach"), "a hull breach is announced")
		hull.ChangeTurf(/turf/wall/habitat_shell, FALSE, FALSE)
		steward.station_check()
		smart_check(findtext(steward.run_command(guest, "air"), "All 2 modules are breathable"), "a patched hull is breathable again")
		smart_check(findtext(steward.run_command(guest, "how long on batteries"), "Only the crew") && findtext(steward.run_command(resident, "how long on batteries"), "1 battery bank hold"), "battery report for the crew")
		bank.stored_energy = 600
		bank.mode = "discharge"
		var/list/power = steward.battery_state()
		smart_check(power && power["discharging"] && power["stored"] == 600 && findtext(steward.run_command(resident, "battery"), "lasts about"), "battery time while discharging")
		bank.mode = "off"
		shared_hatch.density = FALSE
		shared_hatch.state = TRUE
		smart_check(findtext(steward.run_command(resident, "modules"), "1 hatch open") && findtext(steward.run_command(guest, "seal module 2"), "Only the crew"), "an open hatch shows and guests cannot seal")
		smart_check(steward.run_command(resident, "seal module 2") == "Sealing module 2: 1 hatch closing." && shared_hatch.isSwitchingStates, "seal a module by voice")
		sleep(15)
		smart_check(!shared_hatch.is_open() && steward.run_command(resident, "seal all") == "The station is already sealed.", "the hatch shuts and the station is sealed")
		smart_check(steward.open_module(2) == "Opening 1 hatch of module 2." && shared_hatch.isSwitchingStates, "the console opens a module's hatches")
		sleep(15)
		smart_check(shared_hatch.is_open(), "the hatch is open")
		smart_check(findtext(steward.run_command(resident, "seal the station"), "1 hatch closing"), "seal the whole station")
		sleep(15)
		var/obj/structure/docking_port/port = new(locate(20, 9, 2))
		var/obj/structure/orbit_thruster/thruster = new(locate(26, 10, 2))
		smart_check((port in steward.station_ports()) && (thruster in steward.station_thrusters()) && findtext(steward.run_command(resident, "docking status"), "welcomes only its owners"), "the steward lists the station's docking ports")
		smart_check(steward.port_refusal(port, resident) == "That port stands on no station." && findtext(steward.altitude_report(), "not in orbit"), "ports and altitude off orbit are refused")
		qdel(port)
		qdel(thruster)
		smart_storey_checks()
		var/steward_hub_id = steward.hub_id
		hub.run_command(resident, "heating 18")
		hub.run_command(resident, "arm alarm")
		time_of_day = "Morning"
		guest.loc = locate(30, 5, 1)
		lamp.smart_off = TRUE
		door.locked = TRUE
		hub.run_command(resident, "timer 3 minutes")
		var/hub_id = hub.hub_id
		qdel(owner)
		qdel(resident)
		qdel(guest)
		qdel(visitor)
		smart_check(map_storage.Save_World() && map_storage.validate_world_save(), "native save")
		map_storage.ClearMap()
		smart_check(map_storage.Load_World(), "native reload")
		var/obj/structure/smart_hub/restored = locate(/obj/structure/smart_hub) in locate(3, 3, 1)
		var/obj/structure/lamp/lamp_big/led/restored_lamp = locate(/obj/structure/lamp/lamp_big/led) in locate(4, 3, 1)
		var/obj/structure/simple_door/restored_door = locate(/obj/structure/simple_door) in locate(5, 3, 1)
		smart_check(restored && restored.hub_id == hub_id && restored.owner_ckey == "owner" && restored.residents["resident"] == "Remy" && restored.hub_name == "jarvis two" && (restored in smart_hubs), "hub settings survive a save")
		smart_check(restored && restored.timer_left.len == 1 && restored.timer_left[1] == 1800 && (restored in processing_objects), "a running timer resumes after a load")
		smart_check(restored_lamp && restored_lamp.smart_hub_id == hub_id && restored_lamp.smart_label == "kitchen light" && restored_lamp.smart_off, "light pairing and state survive")
		smart_check(restored_door && restored_door.smart_lock_fitted && restored_door.locked && restored_door.smart_label == "front door", "smart lock survives")
		smart_check(restored && restored.operational() && restored.devices().len == 10 && restored.reaches(restored_lamp), "restored hub reaches its devices")
		smart_check(restored && restored.routines.len == 3 && restored.armed && restored.heating_target == 18 && isnull(restored.last_period), "routines, the alarm and the heating survive a save")
		var/obj/structure/smart_hub/steward/restored_steward = locate(/obj/structure/smart_hub/steward) in locate(21, 7, 2)
		smart_check(restored_steward && restored_steward.hub_id == steward_hub_id && (restored_steward in processing_objects) && isnull(restored_steward.warned) && restored_steward.station_cores().len == 2, "the steward and its station survive a save")
		var/obj/structure/smart_sensor/restored_sensor = locate(/obj/structure/smart_sensor) in locate(7, 3, 1)
		smart_check(restored_sensor && restored_sensor.smart_label == "hall sensor" && isnull(restored_sensor.last_seen), "a sensor keeps its pairing and forgets what it saw")
	catch (var/exception/e)
		smart_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = smart_failures, "byond_build" = world.byond_build)), "result.json")
	del(world)

// A fixed scan list lets the real routine/armed-alarm code run without changing
// the separate power graph fixture or assuming a cable passes through boards.
/obj/structure/smart_hub/storey_fixture
	var/obj/structure/simple_door/fixture_door
	var/fixture_opens = 0

/obj/structure/smart_hub/storey_fixture/operational()
	return TRUE

/obj/structure/smart_hub/storey_fixture/devices()
	return list(fixture_door)

/obj/structure/smart_hub/storey_fixture/fire_routines(event, target, message)
	if (event == "opens")
		fixture_opens++
	return ..()

/proc/smart_storey_checks()
	var/turf/site = locate(38, 5, 1)
	var/turf/neighbour = locate(37, 5, 1)
	var/obj/structure/loft/boards = new(site)
	var/obj/structure/loft/upper_neighbour = new(neighbour)
	var/obj/structure/smart_hub/storey_fixture/hub = new(site)
	var/obj/structure/simple_door/door = new(site)
	var/obj/structure/smart_sensor/doorbell/camera = new(site)
	var/obj/structure/smart_sensor/sensor = new(site)
	door.smart_lock_fitted = TRUE
	door.smart_label = "loft door"
	for (var/obj/O in list(hub, door, camera, sensor))
		O.storey_fitting_put(1)
	var/mob/living/human/smart_fixture/resident = smart_fixture_person(37, "loft_resident", "Loft Resident")
	resident.loft_floor = upper_neighbour
	var/mob/living/human/smart_fixture/stranger = smart_fixture_person(38, "loft_stranger", "Loft Stranger")
	hub.residents["loft_resident"] = "Loft Resident"
	hub.fixture_door = door
	hub.armed = TRUE
	hub.next_alarm = 0
	var/list/detected = sensor.people()
	var/list/names = camera.visitors()
	smart_check((resident in detected) && !(stranger in detected), "loft sensor sees the same floor but not through closed boards")
	smart_check(("Loft Resident" in names) && !("Loft Stranger" in names) && names.len == 1, "doorbell visitor list excludes downstairs names")
	door.state = FALSE
	hub.routine_step()
	door.state = TRUE
	hub.routine_step()
	smart_check(hub.fixture_opens == 1 && !hub.next_alarm, "resident by the loft door runs its open routine without a downstairs false alarm")
	door.state = FALSE
	hub.routine_step()
	stranger.loft_floor = boards
	door.state = TRUE
	hub.routine_step()
	smart_check(hub.fixture_opens == 2 && hub.next_alarm > world.time, "a stranger on the door's own floor still triggers the alarm and routine")
	stranger.loft_floor = null
	stranger.loc = locate(39, 5, 1)
	detected = sensor.people()
	smart_check(stranger in detected, "motion around an open loft edge is still visible")
	stranger.loc = locate(38, 5, 2)
	detected = sensor.people()
	smart_check(!(stranger in detected), "an unrelated physical z-level remains separate")
	for (var/atom/movable/A in list(resident, stranger, hub, door, camera, sensor, upper_neighbour, boards))
		qdel(A)
