// ============================================================
// Station steward (smart home phases 4 and 5)
// ------------------------------------------------------------
// A smart hub built as a station console. It watches every habitat module
// joined to its own through hatches (habitat_modules.dm): air, breaches,
// flooding, and battery time on its cable grid. New problems are announced
// through the console and every smart speaker on its network, and buzz the
// crew's phones; it says so again when every module is safe.
//
// Voice takes fixed commands only for reading and for sealing: "steward, air
// status", "seal module 3", "how long on batteries". It never opens a hatch.
// Docking ports and reboost thrusters (orbit_docking.dm, orbit_upkeep.dm) are
// worked only with a button press at the console, each with its own
// confirmation and the same party checks as the port or thruster itself;
// voice, routines and the language model cannot reach them. Life support
// machines pair like plugs, so "steward, scrubber off" works, but the model
// can never switch them (smart_home_assistant.dm).
//
// A station that grows up and down through node modules (orbit_decks.dm) is
// watched on every deck: modules behind deck hatches count as the station's,
// and devices, speakers and battery banks on another deck reach the steward
// through cable risers (cable_risers.dm), which join the same grid.
//
// Module pods (orbit_pods.dm) near the station can be steered on their RCS
// thrusters from the console, with the pod's own party and propellant checks.
//
// The station's attitude (orbit_attitude.dm) is read by voice ("steward,
// attitude") and warned about when it goes badly off; its attitude hold is
// switched only with a button at the console.
//
// Nothing here is saved beyond the hub's own settings: what it last warned
// about is runtime only, so a reload announces any problem still standing.
// ============================================================

#define STEWARD_MODULE_LIMIT 32
#define STEWARD_RANGE 20
#define STEWARD_CHECK_TICKS 5
#define STEWARD_MIN_OXYGEN 16
#define STEWARD_MAX_CO2 2
#define STEWARD_MIN_PRESSURE 60
#define STEWARD_BATTERY_WARN_MINUTES 10
#define STEWARD_REBOOST_DELAY 50
#define STEWARD_POD_RANGE 12
#define STEWARD_SCAN_RANGE 12

// Hooks the plain hub leaves empty.
/// Hook for station commands spoken to the hub. Returns null by default.
/obj/structure/smart_hub/proc/station_command(mob/M, level, list/kept, phrase, routine)
	return null

/// Hook run on each station tick. Does nothing by default.
/obj/structure/smart_hub/proc/station_step()
	return

/obj/structure/smart_hub/steward
	name = "station steward"
	desc = "A station console with a speaker grille. It watches the air, breaches, flooding and battery time of every habitat module joined to its own, and warns the crew through the smart speakers on its cable network. Say its name, then a command. Docking and thrusters are worked here by hand."
	icon = 'icons/obj/smart_home.dmi'
	icon_state = "station_steward"
	density = TRUE
	powerneeded = 5
	hub_name = "steward"
	// What it last warned about: "module:issue" = text. Null until its first check.
	var/tmp/list/warned = null
	var/tmp/check_count = 0

/obj/structure/smart_hub/steward/smart_icon_base()
	return "station_steward"

/obj/structure/smart_hub/steward/New()
	..()
	processing_objects |= src

/obj/structure/smart_hub/steward/needs_processing()
	return TRUE

/obj/structure/smart_hub/steward/help_text()
	return "Say \"[hub_name]\" then: air status, modules, life support, how long on batteries, seal module 2, seal all, docking status, altitude, attitude, plus every smart hub command. Hatches open, ports dock, pods steer and thrusters fire only at this console."

/obj/structure/smart_hub/steward/station_step()
	check_count++
	if (check_count % STEWARD_CHECK_TICKS)
		return
	station_check()

// ---------------------------------------------------------------- modules

// The module the steward stands in, or the nearest within three tiles.
/// Returns the habitat core under the steward, or the nearest one within three tiles.
/obj/structure/smart_hub/steward/proc/home_core()
	var/obj/structure/habitat_core/home = habitat_core_of(src)
	if (home)
		return home
	var/obj/structure/habitat_core/best = null
	for (var/obj/structure/habitat_core/C in range(3, src))
		if (!QDELETED(C) && C.storey_fitting == storey_of(src) && (!best || get_dist(src, C) < get_dist(src, best)))
			best = C
	return best

// Every module joined to the steward's own through a hatch, open or shut,
// starting with its own.
/// Returns the list of habitat cores joined to the home core through hatches, up to the module limit.
/obj/structure/smart_hub/steward/proc/station_cores()
	var/obj/structure/habitat_core/start = home_core()
	if (!start)
		return list()
	var/list/found = list(start)
	var/i = 1
	while (i <= found.len && found.len < STEWARD_MODULE_LIMIT)
		var/obj/structure/habitat_core/C = found[i]
		i++
		for (var/turf/T in C.ring())
			if (!C.hatch_at(T))
				continue
			var/obj/structure/habitat_core/N = C.neighbour_through(T)
			if (N && !(N in found))
				found += N
		// Decks above and below, through a node's deck hatch, open or shut.
		if (istype(C, /obj/structure/habitat_core/node))
			var/obj/structure/habitat_core/node/node = C
			var/obj/structure/deck_hatch/H = node.deck_hatch()
			if (H)
				for (var/direction in list("up", "down"))
					var/obj/structure/deck_hatch/P = H.partner(direction)
					var/obj/structure/habitat_core/N = P ? P.core() : null
					if (N && !QDELETED(N) && !(N in found))
						found += N
	return found

// The storeys the station's modules stand on (space/orbit_decks.dm), the
// steward's own first.
/// Returns the storeys (decks) the station's modules occupy.
/obj/structure/smart_hub/steward/proc/station_decks()
	. = list(storey_of(src))
	for (var/obj/structure/habitat_core/C in station_cores())
		. |= C.storey_fitting

// Everything of type within range of the steward on every deck.
/// Returns all live atoms of the given type within distance of the steward on every station deck.
/obj/structure/smart_hub/steward/proc/deck_scan(type, distance)
	. = list()
	var/list/decks = station_decks()
	for (var/atom/A in range(distance, get_turf(src)))
		if (istype(A, type) && !QDELETED(A) && (storey_of(A) in decks))
			. += A

// Devices on another deck reach the steward when a cable riser joins their
// grid to its own.
/obj/structure/smart_hub/steward/reaches(obj/structure/D)
	if (!D || QDELETED(D) || storey_of(D) == storey_of(src))
		return ..()
	if (!D.anchored || !isturf(D.loc) || D.z != z || !(storey_of(D) in station_decks()))
		return FALSE
	if (smart_read_only_kind(D.smart_kind()))
		return FALSE
	if (!powersource || !D.powersource || !(D in D.powersource.connections) || !D.cable_reach(D.powersource))
		return FALSE
	return powersource.component_id && D.powersource.component_id == powersource.component_id

/obj/structure/smart_hub/steward/devices()
	. = list()
	if (!hub_id)
		return
	for (var/obj/structure/S in deck_scan(/obj/structure, STEWARD_SCAN_RANGE))
		if (S.smart_hub_id == hub_id && S.smart_label && S.smart_kind())
			. += S

/obj/structure/smart_hub/steward/pairable()
	. = list()
	for (var/obj/structure/S in deck_scan(/obj/structure, STEWARD_SCAN_RANGE))
		if (!S.smart_kind() || (S.smart_hub_id && smart_hub_by_id(S.smart_hub_id)))
			continue
		if (reaches(S))
			. += S

/// Returns a display name for module number index of core C, noting if it is on another deck.
/obj/structure/smart_hub/steward/proc/module_name(index, obj/structure/habitat_core/C)
	if (C.storey_fitting != storey_of(src))
		var/deck = C.storey_fitting > storey_of(src) ? "above" : "below"
		return "module [index] ([C.kind], deck [deck])"
	return "module [index] ([C.kind])"

/// Returns the list of hatches around the module of core C.
/obj/structure/smart_hub/steward/proc/module_hatches(obj/structure/habitat_core/C)
	. = list()
	for (var/turf/T in C.ring())
		var/obj/structure/simple_door/habitat_hatch/H = C.hatch_at(T)
		if (H && !QDELETED(H))
			. += H

// "module:issue" = what to say, for every problem now.
/// Returns an assoc list of current station problems, such as flooding or breaches, keyed by issue.
/obj/structure/smart_hub/steward/proc/station_issues()
	. = list()
	var/list/cores = station_cores()
	for (var/i = 1, i <= cores.len, i++)
		var/obj/structure/habitat_core/C = cores[i]
		var/datum/habitat_ledger/L = C.air()
		var/label = module_name(i, C)
		if (C.flooded())
			.["[i]:flood"] = "[label] is flooding"
			continue
		var/holes = C.breaches()
		if (holes)
			.["[i]:breach"] = "[label] has [holes] breach[holes == 1 ? "" : "es"]"
		if (L.pressure_kpa() < STEWARD_MIN_PRESSURE)
			.["[i]:pressure"] = "[label] pressure is down to [round(L.pressure_kpa())] kPa"
		if (L.oxygen_kpa() < STEWARD_MIN_OXYGEN)
			.["[i]:oxygen"] = "[label] oxygen is low"
		if (L.co2_kpa() > STEWARD_MAX_CO2)
			.["[i]:co2"] = "[label] CO2 is high"
	var/list/power = battery_state()
	if (power && power["discharging"] && power["minutes"] < STEWARD_BATTERY_WARN_MINUTES)
		.["power"] = "the batteries have about [round(power["minutes"])] minutes left"
	// Turned off its facing (orbit_attitude.dm).
	var/party = orbit_station_party(src)
	if (party && orbit_attitude_bad(party))
		.["attitude"] = "the station is [round(abs(orbit_attitude_error(party)))] degrees off its facing[orbit_attitude_hold(party) ? "" : " with the attitude hold off"]"

// One check: announce what is new, and say when everything is safe again.
/// Checks the station for problems and announces any new ones. Does nothing when not operational.
/obj/structure/smart_hub/steward/proc/station_check()
	if (!operational())
		return
	var/list/issues = station_issues()
	var/list/fresh = list()
	for (var/key in issues)
		if (!warned || !(key in warned))
			fresh += issues[key]
	var/had_problems = warned && warned.len
	warned = issues
	if (fresh.len)
		var/text = "Warning: [jointext(fresh, "; ")]."
		playsound(get_turf(src), 'sound/effects/border_alarm.ogg', 60)
		announce(text)
		alert_phones(text)
	else if (had_problems && !issues.len)
		announce("All modules are safe again.")
		alert_phones("All modules are safe again.")

// Says it at the console and at every working smart speaker on its network.
/// Speaks message from the steward and from powered speakers in range.
/obj/structure/smart_hub/steward/proc/announce(message)
	speak(message)
	for (var/obj/structure/smart_speaker/S in deck_scan(/obj/structure/smart_speaker, STEWARD_RANGE))
		if (reaches(S) && S.draw_cable_power())
			speak(message, S)

// list(stored PU s, draw PU, minutes, discharging) for battery banks on the
// steward's own grid, or null when there are none.
/// Returns a list describing the battery banks on the steward's grid, or null when it has no grid.
/obj/structure/smart_hub/steward/proc/battery_state()
	if (!powersource || !powersource.component_id)
		return null
	var/stored = 0
	var/banks = 0
	var/discharging = FALSE
	for (var/obj/structure/battery/B in deck_scan(/obj/structure/battery, STEWARD_RANGE))
		if (!B.powersource || B.powersource.component_id != powersource.component_id)
			continue
		banks++
		stored += max(0, B.stored_energy)
		if (B.mode == "discharge")
			discharging = TRUE
	if (!banks)
		return null
	var/draw = max(1, powersource.currentflow)
	return list("stored" = stored, "draw" = draw, "minutes" = stored / draw / 60, "discharging" = discharging, "banks" = banks)

// ---------------------------------------------------------------- voice

/obj/structure/smart_hub/steward/station_command(mob/M, level, list/kept, phrase, routine)
	if (!kept.len)
		return null
	var/first = kept[1]
	var/switching = ("on" in kept) || ("off" in kept)
	if (first in list("dock", "undock", "reboost", "boost", "burn", "fire", "bar", "unbar", "ferry", "launch", "steer", "rcs", "thrust", "hold"))
		return "Docking, pods, thrusters and the attitude hold need a button press at the steward console."
	if (("hold" in kept) && (("attitude" in kept) || switching))
		return "The attitude hold is switched only at the steward console."
	if (first in list("open", "unseal"))
		return "Hatches open by hand or at the steward console."
	if (first == "seal" || (first == "close" && (("hatches" in kept) || ("hatch" in kept) || ("module" in kept))))
		if (level < SMART_RESIDENT)
			return "Only the crew can seal modules."
		return seal_command(kept)
	if (("batteries" in kept) || ("battery" in kept))
		if (level < SMART_RESIDENT)
			return "Only the crew can hear the power readings."
		return power_report()
	if (switching)
		return null
	if (("air" in kept) || ("oxygen" in kept) || ("pressure" in kept) || ("breaches" in kept) || ("breach" in kept))
		return air_report()
	if (("modules" in kept) || ("module" in kept) || phrase == "station")
		return module_report()
	if (("life" in kept) && ("support" in kept))
		if (level < SMART_RESIDENT)
			return "Only the crew can hear the life support readings."
		return life_support_report()
	if (("power" in kept) || ("grid" in kept))
		if (level < SMART_RESIDENT)
			return "Only the crew can hear the power readings."
		return power_report()
	if (("docking" in kept) || ("ports" in kept) || ("port" in kept) || ("berths" in kept))
		if (level < SMART_RESIDENT)
			return "Only the crew can hear the docking readings."
		return docking_report()
	if (("attitude" in kept) || ("facing" in kept) || ("spin" in kept) || ("spinning" in kept))
		if (level < SMART_RESIDENT)
			return "Only the crew can hear the attitude readings."
		return orbit_attitude_report(orbit_station_party(src))
	if (("altitude" in kept) || ("orbit" in kept) || ("height" in kept))
		return altitude_report()
	return null

/// Returns the steward's spoken air report for the station, or its problems if any.
/obj/structure/smart_hub/steward/proc/air_report()
	var/list/cores = station_cores()
	if (!cores.len)
		return "I am not in a habitat module."
	var/list/problems = list()
	var/list/issues = station_issues()
	for (var/key in issues)
		if (key != "power")
			problems += issues[key]
	if (problems.len)
		return "[capitalize(jointext(problems, "; "))]."
	var/obj/structure/habitat_core/home = cores[1]
	var/datum/habitat_ledger/L = home.air()
	return "All [cores.len] module[cores.len == 1 ? " is" : "s are"] breathable. Here: [round(L.pressure_kpa())] kPa, [round(L.oxygen_kpa(), 0.1)] kPa oxygen, [round(L.co2_kpa(), 0.1)] kPa CO2, [round(L.temperature)] C."

/// Returns the steward's spoken report listing the modules and their open hatches.
/obj/structure/smart_hub/steward/proc/module_report()
	var/list/cores = station_cores()
	if (!cores.len)
		return "I am not in a habitat module."
	var/list/parts = list()
	for (var/i = 1, i <= cores.len, i++)
		var/obj/structure/habitat_core/C = cores[i]
		var/open = 0
		for (var/obj/structure/simple_door/habitat_hatch/H in module_hatches(C))
			if (H.is_open())
				open++
		parts += "[module_name(i, C)][open ? ", [open] hatch[open == 1 ? "" : "es"] open" : ""]"
	return "[capitalize(jointext(parts, "; "))]."

/// Returns the steward's spoken report on the station's life support machines.
/obj/structure/smart_hub/steward/proc/life_support_report()
	var/list/cores = station_cores()
	var/list/parts = list()
	for (var/i = 1, i <= cores.len, i++)
		var/obj/structure/habitat_core/C = cores[i]
		for (var/turf/T in C.interior())
			for (var/obj/structure/life_support/M in storey_contents(T, C))
				var/state = M.smart_off ? "switched off" : (M.has_power() ? "running" : "no power")
				parts += "[M.smart_label ? M.smart_label : M.name] in module [i] [state]"
	if (!parts.len)
		return "No life support machines are in the station's modules."
	return "[capitalize(jointext(parts, "; "))]."

/// Returns the steward's spoken report on battery charge and how long it will last.
/obj/structure/smart_hub/steward/proc/power_report()
	var/list/power = battery_state()
	if (!power)
		return "No battery bank is on my grid."
	var/text = "[power["banks"]] battery bank[power["banks"] == 1 ? "" : "s"] hold [round(power["stored"])] PU s."
	if (power["discharging"])
		text += " At [round(power["draw"], 0.1)] PU that lasts about [round(power["minutes"])] minutes."
	else
		text += " They are not being drawn on."
	return text

/// Returns the docking ports within the steward's range.
/obj/structure/smart_hub/steward/proc/station_ports()
	. = list()
	for (var/obj/structure/docking_port/P in range(STEWARD_RANGE, src))
		if (!QDELETED(P))
			. += P

/// Returns the orbit thrusters within the steward's range.
/obj/structure/smart_hub/steward/proc/station_thrusters()
	. = list()
	for (var/obj/structure/orbit_thruster/T in range(STEWARD_RANGE, src))
		if (!QDELETED(T))
			. += T

/// Returns a short spoken description of docking port P by direction and distance.
/obj/structure/smart_hub/steward/proc/port_label(obj/structure/docking_port/P)
	var/d = dir2text(get_dir(src, P))
	return "the port [d ? d : "here"], [get_dist(src, P)] tiles"

/// Returns the steward's spoken report on nearby docking ports and who they welcome.
/obj/structure/smart_hub/steward/proc/docking_report()
	var/list/ports = station_ports()
	if (!ports.len)
		return "No docking port is near me."
	var/list/parts = list()
	for (var/obj/structure/docking_port/P in ports)
		var/mode = P.welcome == "everyone" ? "every party" : (P.welcome == "guests" ? "guests" : "only its owners")
		parts += "[port_label(P)] welcomes [mode][P.barred_inside ? " and is barred from inside" : ""]"
	return "[capitalize(jointext(parts, "; "))]."

/// Returns the steward's spoken report of the station's orbital altitude.
/obj/structure/smart_hub/steward/proc/altitude_report()
	var/party = orbit_station_party(src)
	if (!party)
		return "This station is not in orbit."
	return "The station is at [round(orbit_station_altitude(party))] km."

// Closes every open hatch of one module, or of the whole station. Never opens.
/// Handles a spoken seal command for the modules named in kept. Returns the reply text.
/obj/structure/smart_hub/steward/proc/seal_command(list/kept)
	var/list/cores = station_cores()
	if (!cores.len)
		return "I am not in a habitat module."
	var/list/targets = list()
	var/index = null
	for (var/word in kept)
		var/n = text2num(word)
		if (isnum(n))
			index = n
			break
	if (!isnull(index))
		if (index < 1 || index > cores.len || index != round(index))
			return "There is no module [index]."
		targets += cores[index]
	else
		targets = cores
	var/closing = 0
	var/blocked = 0
	for (var/obj/structure/habitat_core/C in targets)
		for (var/obj/structure/simple_door/habitat_hatch/H in module_hatches(C))
			if (!H.is_open() || H.isSwitchingStates)
				continue
			if (H.door_doorway_blocked())
				blocked++
				continue
			H.Close()
			closing++
	var/what = isnull(index) ? "the station" : "module [index]"
	if (!closing && !blocked)
		return "[capitalize(what)] is already sealed."
	var/reply = "Sealing [what]: [closing] hatch[closing == 1 ? "" : "es"] closing."
	if (blocked)
		reply += " [blocked] hatch[blocked == 1 ? " is" : "es are"] blocked."
	return reply

// ---------------------------------------------------------------- console

/obj/structure/smart_hub/steward/attack_hand(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !within_reach(H, src))
		return
	var/level = access_level(H)
	var/list/choices = list("Air report")
	if (level >= SMART_RESIDENT)
		choices += list("Open a module's hatches", "Seal a module", "Docking ports", "Fire a reboost thruster", "Steer a module pod", "Attitude hold")
	choices += list("Hub settings", "Cancel")
	var/choice = WWinput(H, "Station steward \"[hub_name]\". [operational() ? air_report() : "It has no power."]", name, "Cancel", choices)
	if (!steward_user_ok(H))
		return
	switch (choice)
		if ("Air report")
			to_chat(H, operational() ? air_report() : "The steward has no power.")
		if ("Hub settings")
			..()
		if ("Seal a module")
			var/index = pick_module(H, "Seal which module?")
			if (index && steward_user_ok(H, TRUE))
				to_chat(H, seal_command(list("seal", "[index]")))
		if ("Open a module's hatches")
			var/index = pick_module(H, "Open the hatches of which module? Check the air on both sides first.")
			if (!index || !steward_user_ok(H, TRUE))
				return
			if (WWinput(H, "Open every closed hatch of module [index]?", name, "Cancel", list("Open", "Cancel")) != "Open" || !steward_user_ok(H, TRUE))
				return
			to_chat(H, open_module(index))
		if ("Docking ports")
			docking_console(H)
		if ("Fire a reboost thruster")
			reboost_console(H)
		if ("Steer a module pod")
			pod_console(H)
		if ("Attitude hold")
			attitude_console(H)

/// Returns TRUE when H can use the steward, being conscious, adjacent and, if crew, a resident.
/obj/structure/smart_hub/steward/proc/steward_user_ok(mob/living/human/H, crew = FALSE)
	if (!H || QDELETED(src) || H.stat != CONSCIOUS || !H.can_use_hands() || !within_reach(H, src))
		return FALSE
	if (crew && (access_level(H) < SMART_RESIDENT || !operational()))
		return FALSE
	return TRUE

/// Asks H to pick one of the station's modules. Returns its index, or null.
/obj/structure/smart_hub/steward/proc/pick_module(mob/living/human/H, message)
	var/list/cores = station_cores()
	if (!cores.len)
		to_chat(H, "The steward is not in a habitat module.")
		return null
	var/list/options = list()
	for (var/i = 1, i <= cores.len, i++)
		options[capitalize(module_name(i, cores[i]))] = i
	var/picked = player_input(H, message, name, null, "anything", options, TRUE)
	return options[picked]

// Console only: opens every closed, unlocked hatch of one module.
/// Opens the closed hatches of module number index. Returns a reply text.
/obj/structure/smart_hub/steward/proc/open_module(index)
	var/list/cores = station_cores()
	if (index < 1 || index > cores.len)
		return "There is no module [index]."
	var/opening = 0
	for (var/obj/structure/simple_door/habitat_hatch/H in module_hatches(cores[index]))
		if (H.is_open() || H.isSwitchingStates || H.locked)
			continue
		H.Open()
		opening++
	return opening ? "Opening [opening] hatch[opening == 1 ? "" : "es"] of module [index]." : "Module [index] has no closed hatch to open."

// Null when H's party may work this port's settings, else why not.
/// Returns the reason H may not work docking port P, or null when allowed.
/obj/structure/smart_hub/steward/proc/port_refusal(obj/structure/docking_port/P, mob/living/human/H)
	if (!P || QDELETED(P) || P.z != z)
		return "That port is gone."
	var/owner = P.owner()
	if (!owner)
		return "That port stands on no station."
	if (party_train_party_of(H) != owner)
		return "Only the station's own party can work its ports."
	return null

/// Lets H choose a nearby docking port and change its settings.
/obj/structure/smart_hub/steward/proc/docking_console(mob/living/human/H)
	var/list/options = list()
	for (var/obj/structure/docking_port/P in station_ports())
		options[capitalize(port_label(P))] = P
	if (!options.len)
		to_chat(H, "No docking port is near the steward.")
		return
	var/picked = player_input(H, "Which docking port?", name, null, "anything", options, TRUE)
	var/obj/structure/docking_port/P = options[picked]
	if (!P || !steward_user_ok(H, TRUE))
		return
	var/reason = port_refusal(P, H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	var/choice = WWinput(H, "[capitalize(port_label(P))]. [P.berth_text()]", name, "Cancel", list(P.barred_inside ? "Unbar it from inside" : "Bar it from inside", "Who may dock", "Cancel"))
	if (!steward_user_ok(H, TRUE) || port_refusal(P, H))
		return
	switch (choice)
		if ("Bar it from inside", "Unbar it from inside")
			var/bar = choice == "Bar it from inside"
			if (WWinput(H, "[bar ? "Bar" : "Unbar"] [port_label(P)] from inside?", name, "Cancel", list("Confirm", "Cancel")) != "Confirm" || !steward_user_ok(H, TRUE) || port_refusal(P, H))
				return
			P.set_bar(H, "inside", bar)
			announce("[capitalize(port_label(P))] is [bar ? "barred" : "unbarred"] from inside.")
		if ("Who may dock")
			var/mode = WWinput(H, "Who may dock at [port_label(P)]?", name, "Cancel", list("Only us", "Our guests", "Everyone", "Cancel"))
			if (mode == "Cancel" || !steward_user_ok(H, TRUE) || port_refusal(P, H))
				return
			if (WWinput(H, "Let [lowertext(mode)] dock at [port_label(P)]?", name, "Cancel", list("Confirm", "Cancel")) != "Confirm" || !steward_user_ok(H, TRUE) || port_refusal(P, H))
				return
			P.welcome = mode == "Everyone" ? "everyone" : (mode == "Our guests" ? "guests" : "owners")
			log_game("Station steward: [key_name(H)] set the port at [P.x],[P.y],[P.z] to welcome [P.welcome].")
			announce("[capitalize(port_label(P))] now welcomes [lowertext(mode)].")

// Module pods on the steward's deck that this person may steer.
/// Returns an assoc list of module pods near the steward that H may steer, keyed by description.
/obj/structure/smart_hub/steward/proc/station_pods(mob/living/human/H)
	. = list()
	for (var/obj/structure/orbit_pod/P in orbit_pods)
		if (QDELETED(P) || P.z != z || get_dist(P, src) > STEWARD_POD_RANGE || P.burn_refusal(H))
			continue
		var/d = dir2text(get_dir(src, P))
		.["[capitalize(P.name)] ([P.kind]) [d ? d : "here"], [get_dist(src, P)] tiles, [round(P.propellant)] propellant"] = P

// Console only: one RCS burn, through the pod's own steering checks.
/// Lets H choose a nearby module pod and steer it.
/obj/structure/smart_hub/steward/proc/pod_console(mob/living/human/H)
	var/list/options = station_pods(H)
	if (!options.len)
		to_chat(H, "No module pod you may steer is near the steward.")
		return
	var/picked = player_input(H, "Steer which pod?", name, null, "anything", options, TRUE)
	var/obj/structure/orbit_pod/P = options[picked]
	if (!P || QDELETED(P) || !steward_user_ok(H, TRUE))
		return
	// The docking view (docking_view.dm): its burns are the pod's own.
	orbit_pod_steer(P, H, src)
	log_game("Station steward: [key_name(H)] took the thrusters of a [P.kind] pod at [P.x],[P.y],[P.z].")
	announce("Pod under control from the steward. Keep clear of the [P.kind] pod.")

/// Shows H the station's attitude and lets them switch its attitude hold.
/obj/structure/smart_hub/steward/proc/attitude_console(mob/living/human/H)
	var/party = orbit_station_party(src)
	if (!party)
		to_chat(H, "This station is not in orbit.")
		return
	if (!party_train_may_board(H, party))
		to_chat(H, SPAN_WARNING("The attitude hold answers only to [party_train_party_name(party)]."))
		return
	var/on = orbit_attitude_hold(party)
	var/choice = WWinput(H, orbit_attitude_report(party), name, "Cancel", list(on ? "Switch the hold off" : "Switch the hold on", "Cancel"))
	if (choice == "Cancel" || !steward_user_ok(H, TRUE) || !party_train_may_board(H, party))
		return
	if (WWinput(H, "[on ? "Switch the attitude hold off? The station will keep turning after every knock." : "Switch the attitude hold on? RCS jets burn propellant and gyroscopes draw power to hold it."]", name, "Cancel", list("Confirm", "Cancel")) != "Confirm" || !steward_user_ok(H, TRUE))
		return
	orbit_set_attitude_hold(party, !on)
	log_game("Station steward: [key_name(H)] switched the attitude hold of [party] [on ? "off" : "on"].")
	announce("Attitude hold [on ? "off" : "on"].")

/// Lets H choose a nearby reboost thruster and fire it.
/obj/structure/smart_hub/steward/proc/reboost_console(mob/living/human/H)
	var/list/options = list()
	for (var/obj/structure/orbit_thruster/T in station_thrusters())
		var/d = dir2text(get_dir(src, T))
		options["[capitalize(T.name)] [d ? d : "here"], [get_dist(src, T)] tiles"] = T
	if (!options.len)
		to_chat(H, "No reboost thruster is near the steward.")
		return
	var/picked = player_input(H, "Fire which thruster?", name, null, "anything", options, TRUE)
	var/obj/structure/orbit_thruster/T = options[picked]
	if (!T || !steward_user_ok(H, TRUE))
		return
	var/reason = T.reboost_refusal(H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	if (WWinput(H, "Fire \the [T]? It burns rocket propellant to lift the station.", name, "Cancel", list("Fire", "Cancel")) != "Fire" || !steward_user_ok(H, TRUE))
		return
	announce("Reboost burn starting. Hold on.")
	if (!do_after(H, STEWARD_REBOOST_DELAY, src))
		return
	reason = T.reboost_refusal(H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	var/km = T.reboost()
	if (km)
		announce("Reboost complete. The station is at [round(km)] km.")

#undef STEWARD_MODULE_LIMIT
#undef STEWARD_RANGE
#undef STEWARD_CHECK_TICKS
#undef STEWARD_MIN_OXYGEN
#undef STEWARD_MAX_CO2
#undef STEWARD_MIN_PRESSURE
#undef STEWARD_BATTERY_WARN_MINUTES
#undef STEWARD_REBOOST_DELAY
#undef STEWARD_POD_RANGE
#undef STEWARD_SCAN_RANGE
