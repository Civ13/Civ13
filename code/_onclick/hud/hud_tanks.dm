// Tank crew instrument panel: a block of HUD tiles in the corner the vehicle
// buttons use, put up while its owner sits at one of a vehicle's crew
// stations (code/modules/1713/machinery/modular_vehicles/tank_crew_hud.dm
// works out the station and the reading).
//
// Driver, under the driving buttons: fuel, hull and engine, then warnings.
// Gunner: traverse left, gun bearing, traverse right; range down, range,
// range up; weapon, breech, fire; then the weapon and its load. Loader: the
// breech, then the weapon, its load and the rounds within reach. Commander:
// gun bearing, hull, crew; fuel, breech, engine; then warnings. Every station
// also has the display key, left of its top row, which opens a crew display
// window (code/modules/1713/machinery/modular_vehicles/vehicle_mfd.dm).
// Icon states are drawn by tests/sprites/create_tank_crew_hud.py.

#define TANK_HUD_NEEDLES 10 // the last fuel needle state: needle_0 to needle_10
#define TANK_HUD_LINE_CHARS 18 // what fits the 96 pixels of a text line

/datum/hud
	var/list/obj/screen/tank/tank_hud = list()
	// Where mymob's panel belongs: its station, the vehicle and the turret.
	var/tank_station = null
	var/obj/structure/vehicleparts/axis/tank_axis = null
	var/obj/structure/turret/tank_turret = null

// The tiles of each station and where they sit.
/// Returns the HUD tile types and screen locations for a tank crew station.
/proc/tank_hud_layout(station)
	switch (station)
		if (TANK_STATION_DRIVER)
			return list(
				/obj/screen/tank/display = "12,15",
				/obj/screen/tank/fuel = "13,13", /obj/screen/tank/hull = "14,13", /obj/screen/tank/engine = "15,13",
				/obj/screen/tank/notes = "14,12")
		if (TANK_STATION_GUNNER)
			return list(
				/obj/screen/tank/display = "12,15",
				/obj/screen/tank/control/traverse_left = "13,15", /obj/screen/tank/bearing = "14,15", /obj/screen/tank/control/traverse_right = "15,15",
				/obj/screen/tank/control/range_down = "13,14", /obj/screen/tank/range = "14,14", /obj/screen/tank/control/range_up = "15,14",
				/obj/screen/tank/control/weapon_switch = "13,13", /obj/screen/tank/breech = "14,13", /obj/screen/tank/control/fire = "15,13",
				/obj/screen/tank/notes = "14,12")
		if (TANK_STATION_LOADER)
			return list(
				/obj/screen/tank/display = "13,15", /obj/screen/tank/breech = "14,15",
				/obj/screen/tank/notes = "14,14")
		if (TANK_STATION_COMMANDER)
			return list(
				/obj/screen/tank/display = "12,15",
				/obj/screen/tank/bearing = "13,15", /obj/screen/tank/hull = "14,15", /obj/screen/tank/crew = "15,15",
				/obj/screen/tank/fuel = "13,14", /obj/screen/tank/breech = "14,14", /obj/screen/tank/engine = "15,14",
				/obj/screen/tank/notes = "14,13")
	return list()

/////////////////////////////////////////////////////////////////////////////
// Putting the panel up and taking it down

// Looked at each life tick: which station, if any, is H at?
/// Checks H's tank crew station and shows, changes or removes the tank HUD to match.
/datum/hud/proc/watch_tank_station(mob/living/human/H)
	var/list/S = H.stat == CONSCIOUS ? tank_crew_station(H) : null
	if (!S)
		remove_tank_hud(H)
		return
	if (S[1] != tank_station || S[2] != tank_axis || S[3] != tank_turret)
		remove_tank_hud(H)
		tank_station = S[1]
		tank_axis = S[2]
		tank_turret = S[3]
		add_tank_hud(H)
	else if (H.client && tank_hud.len && !(tank_hud[1] in H.client.screen))
		H.client.screen |= tank_hud
	refresh_tank_hud()

/// Adds the tank HUD tiles for the current station to H's screen.
/datum/hud/proc/add_tank_hud(mob/living/human/H)
	if (tank_hud.len)
		return
	var/list/layout = tank_hud_layout(tank_station)
	for (var/tile_type in layout)
		var/obj/screen/tank/T = new tile_type()
		T.parentmob = H
		T.screen_loc = layout[tile_type]
		tank_hud += T
	if (H && H.client)
		H.client.screen |= tank_hud

/// Removes the tank HUD tiles from H's screen.
/datum/hud/proc/remove_tank_hud(mob/living/human/H)
	tank_station = null
	tank_axis = null
	tank_turret = null
	if (!tank_hud.len)
		return
	if (H && H.client)
		H.client.screen -= tank_hud
	for (var/obj/screen/tank/T in tank_hud)
		T.parentmob = null
		qdel(T)
	tank_hud.Cut()

// Draws one reading on every tile.
/// Updates the tank HUD tiles with the latest crew readings.
/datum/hud/proc/refresh_tank_hud()
	if (!tank_hud.len || !tank_station)
		return
	if (tank_turret && QDELETED(tank_turret))
		return
	var/list/R = tank_crew_reading(tank_station, tank_axis && !QDELETED(tank_axis) ? tank_axis : null, tank_turret)
	for (var/obj/screen/tank/T in tank_hud)
		T.show(R)

/////////////////////////////////////////////////////////////////////////////
// The tiles

/obj/screen/tank
	icon = 'icons/mob/screen/tank.dmi'
	icon_state = "blank"
	layer = 20
	maptext_width = 32
	maptext_height = 32
	var/shown_overlays = ""

/obj/screen/tank/Destroy()
	parentmob = null
	return ..()

/// Hook to display the readout list R. Does nothing by default.
/obj/screen/tank/proc/show(list/R)
	return

// Lays states over the tile, rebuilding only when they change.
/// Sets the overlays to the given icon states, skipping the change when they are already shown.
/obj/screen/tank/proc/lay(list/states)
	var/wanted = jointext(states, " ")
	if (wanted == shown_overlays)
		return
	shown_overlays = wanted
	overlays.Cut()
	for (var/state in states)
		overlays += state

/// Sets the small outlined white readout text when it changed.
/obj/screen/tank/proc/figure(text)
	text = "<span style='font-size:6pt;color:#ffffff;text-align:center;-dm-text-outline:1px #000000'>[text]</span>"
	if (maptext != text)
		maptext = text

// The turret this tile's owner works, if they still may: conscious and in the seat.
/// Returns the turret worked by the viewer at the given crew station, or null when they are not operating one.
/obj/screen/tank/proc/worked_turret(station)
	if (!parentmob || usr != parentmob || parentmob.stat != CONSCIOUS || !parentmob.hud_used)
		return null
	var/datum/hud/HU = parentmob.hud_used
	if (HU.tank_station != station || !HU.tank_turret || QDELETED(HU.tank_turret))
		return null
	var/list/S = tank_crew_station(parentmob)
	if (!S || S[1] != station || S[3] != HU.tank_turret)
		return null
	return HU.tank_turret

/obj/screen/tank/fuel
	name = "fuel"
	icon_state = "dial_fuel"
	maptext_y = 3

/obj/screen/tank/fuel/show(list/R)
	var/share = R["fuel"]
	if (isnull(share))
		lay(list())
		figure("--")
		return
	lay(list("needle_[round(clamp(share, 0, 1) * TANK_HUD_NEEDLES, 1)]"))
	figure("[round(share * 100)]%")

// Clicking the dial reads the gauge out (vehicle_fuel_gauge.dm).
/obj/screen/tank/fuel/Click()
	var/list/S = tank_crew_station(parentmob)
	var/obj/structure/vehicleparts/axis/A = S ? S[2] : null
	if (A && !QDELETED(A))
		A.fuel_report(parentmob)

/obj/screen/tank/hull
	name = "hull and tracks"
	icon_state = "hull"

/obj/screen/tank/hull/show(list/R)
	var/list/states = list()
	var/list/hull = R["hull"]
	if (hull)
		for (var/side in list("front", "back", "left", "right"))
			if (!isnull(hull[side]))
				states += "hull_[side]_[hull[side]]"
	var/list/gear = R["gear"]
	if (gear)
		if (gear["left"])
			states += "track_left_out"
		if (gear["right"])
			states += "track_right_out"
	lay(states)

/obj/screen/tank/engine
	name = "engine"
	icon_state = "engine"
	maptext_y = 6

/obj/screen/tank/engine/show(list/R)
	switch (R["engine"])
		if ("on")
			lay(list("engine_on"))
		if ("broken")
			lay(list("engine_broken"))
		else
			lay(list("engine_off"))
	if (R["engine"] == "on")
		figure(R["speed"] ? "[R["reverse"] ? "R" : "F"][R["speed"]]" : "N")
	else
		figure("")

/obj/screen/tank/bearing
	name = "gun bearing"
	icon_state = "bearing"

/obj/screen/tank/bearing/show(list/R)
	if (isnull(R["bearing"]))
		lay(list())
		return
	lay(list("gun_[round(R["bearing"] / 22.5) % 16]"))

/obj/screen/tank/range
	name = "range"
	icon_state = "range"
	maptext_y = 12

/obj/screen/tank/range/show(list/R)
	figure(isnull(R["range"]) ? "--" : "[R["range"]]")

/obj/screen/tank/breech
	name = "breech"
	icon_state = "breech"

/obj/screen/tank/breech/show(list/R)
	var/list/W = R["weapon"]
	if (!W || !W["name"])
		lay(list("breech_empty"))
	else if (W["loading"])
		lay(list("breech_loading"))
	else
		lay(list(W["loaded"] ? "breech_loaded" : "breech_empty"))

// The gunner unloads (or works the autoloader); the loader takes a round out.
/obj/screen/tank/breech/Click()
	var/datum/hud/HU = parentmob ? parentmob.hud_used : null
	if (!HU || (HU.tank_station != TANK_STATION_GUNNER && HU.tank_station != TANK_STATION_LOADER))
		return
	var/obj/structure/turret/T = worked_turret(HU.tank_station)
	if (!T)
		return
	var/locked = vehicle_fitting_refusal(T, parentmob)
	if (locked)
		to_chat(parentmob, SPAN_WARNING(locked))
		return
	if (T.cycle_breech(parentmob))
		T.do_html(parentmob)

/obj/screen/tank/crew
	name = "crew"
	icon_state = "crew"

/obj/screen/tank/crew/show(list/R)
	var/list/crew = R["crew"]
	var/list/states = list()
	if (crew)
		for (var/station in list(TANK_STATION_DRIVER, TANK_STATION_GUNNER, TANK_STATION_LOADER, TANK_STATION_COMMANDER))
			switch (crew[station])
				if ("empty")
					states += "crew_[station]_0"
				if ("fit")
					states += "crew_[station]_1"
				if ("down")
					states += "crew_[station]_2"
	lay(states)

// The gunner's buttons. Each works the same control the keys or the weapons
// panel do, under the same rules.
/// Hook for operating turret T from this control. Does nothing by default.
/obj/screen/tank/control/proc/work(obj/structure/turret/T)
	return

/obj/screen/tank/control/Click()
	var/obj/structure/turret/T = worked_turret(TANK_STATION_GUNNER)
	if (!T)
		return
	var/locked = vehicle_fitting_refusal(T, parentmob)
	if (locked)
		to_chat(parentmob, SPAN_WARNING(locked))
		return
	work(T)
	parentmob.hud_used.refresh_tank_hud()

/obj/screen/tank/control/traverse_left
	name = "traverse left"
	icon_state = "traverse_left"

/obj/screen/tank/control/traverse_left/work(obj/structure/turret/T)
	T.increase_target_azimuth(-15)

/obj/screen/tank/control/traverse_right
	name = "traverse right"
	icon_state = "traverse_right"

/obj/screen/tank/control/traverse_right/work(obj/structure/turret/T)
	T.increase_target_azimuth(15)

/obj/screen/tank/control/range_down
	name = "range down"
	icon_state = "range_down"

/obj/screen/tank/control/range_down/work(obj/structure/turret/T)
	T.increase_target_distance(-1)

/obj/screen/tank/control/range_up
	name = "range up"
	icon_state = "range_up"

/obj/screen/tank/control/range_up/work(obj/structure/turret/T)
	T.increase_target_distance(1)

/obj/screen/tank/control/weapon_switch
	name = "switch weapon"
	icon_state = "weapon_switch"

/obj/screen/tank/control/weapon_switch/work(obj/structure/turret/T)
	T.switch_weapon()
	T.do_html(parentmob)

// One shot (or one burst) per click; holding the fire key still fires on.
/obj/screen/tank/control/fire
	name = "fire"
	icon_state = "fire"

/obj/screen/tank/control/fire/work(obj/structure/turret/T)
	if (!T.is_firing)
		T.fire()

// Opens a crew display (vehicle_mfd.dm): the first free one, so a second
// click opens a second window for another page. The proc checks the seat.
/obj/screen/tank/display
	name = "crew displays (click: open a display window)"
	icon_state = "mfd"

/obj/screen/tank/display/Click()
	if (!parentmob || usr != parentmob)
		return
	vehicle_crew_mfd_open(parentmob)

// The lines of text under the panel.
/obj/screen/tank/notes
	name = "notes"
	icon_state = "blank"
	mouse_opacity = 0
	maptext_width = 96
	maptext_height = 48
	maptext_x = -32
	maptext_y = -16

/// Returns a HUD line of text, uppercased and truncated, in the given colour.
/obj/screen/tank/notes/proc/line(text, colour = "#ffffff")
	return "<span style='color:[colour]'>[html_encode(uppertext(copytext("[text]", 1, TANK_HUD_LINE_CHARS + 1)))]</span>"

/obj/screen/tank/notes/show(list/R)
	var/list/lines = list()
	var/list/W = R["weapon"]
	switch (R["station"])
		if (TANK_STATION_GUNNER)
			lines += weapon_lines(W)
			if (R["traversing"])
				lines += line("TRAVERSING", "#ffc040")
			else
				lines += line("RANGE [R["range"]] OF [R["max_range"]]", "#b0b0b0")
		if (TANK_STATION_LOADER)
			lines += weapon_lines(W)
			if (W && W["cannon"])
				lines += line("[W["reach"]] IN RACKS", W["reach"] ? "#b0b0b0" : "#ff6060")
		if (TANK_STATION_COMMANDER)
			if (!isnull(R["bearing"]))
				lines += line("GUN [pad_bearing(R["bearing"])] RNG [R["range"]]")
			lines += vehicle_warnings(R, 1)
			var/list/crew = R["crew"]
			if (crew)
				for (var/station in crew)
					if (crew[station] == "down")
						lines += line("[station] DOWN", "#ff6060")
						break
		else
			lines += vehicle_warnings(R, 3)
			if (!lines.len)
				lines += line("ALL GOOD", "#80ff80")
	var/text = "<span style='font-size:6pt;color:#ffffff;text-align:center;vertical-align:top;-dm-text-outline:1px #000000'>[jointext(lines, "<br>")]</span>"
	if (maptext != text)
		maptext = text

/// Returns the bearing rounded and padded to three digits.
/obj/screen/tank/notes/proc/pad_bearing(bearing)
	bearing = round(bearing)
	return bearing < 10 ? "00[bearing]" : (bearing < 100 ? "0[bearing]" : "[bearing]")

/// Returns the HUD lines describing weapon W: its name and loading state.
/obj/screen/tank/notes/proc/weapon_lines(list/W)
	. = list()
	if (!W || !W["name"])
		. += line("NO WEAPON", "#b0b0b0")
		return
	. += line(W["name"])
	if (W["loading"])
		. += line("LOADING", "#ffc040")
	else if (W["loaded"])
		. += line(W["loaded"], "#80ff80")
	else
		. += line("EMPTY", "#ff6060")

// Up to most warnings about the engine, fuel, tracks and armour, worst first.
/// Returns HUD warning lines for the vehicle readout R, such as engine and fuel problems.
/obj/screen/tank/notes/proc/vehicle_warnings(list/R, most)
	var/list/out = list()
	switch (R["engine"])
		if ("broken")
			out += line("ENGINE BROKEN", "#ff6060")
		if ("none")
			out += line("NO ENGINE", "#ff6060")
	var/fuel = R["fuel"]
	if (!isnull(fuel))
		if (fuel <= 0)
			out += line("FUEL EMPTY", "#ff6060")
		else if (fuel < 0.15)
			out += line("FUEL LOW", "#ffc040")
	var/list/gear = R["gear"]
	if (gear && (gear["left"] || gear["right"]))
		out += line(gear["left"] && gear["right"] ? "TRACKS OUT" : (gear["left"] ? "LEFT TRACK OUT" : "RIGHT TRACK OUT"), "#ff6060")
	var/list/hull = R["hull"]
	if (hull)
		for (var/side in list("front", "left", "right", "back"))
			if (hull[side] == 3)
				out += line("[side] BREACHED", "#ff6060")
	if (R["engine"] == "off" && out.len < most)
		out += line("ENGINE OFF", "#b0b0b0")
	if (out.len > most)
		out.Cut(most + 1)
	return out

#undef TANK_HUD_NEEDLES
#undef TANK_HUD_LINE_CHARS
