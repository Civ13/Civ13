// Helicopter pilot's instrument panel: the tiles under the vehicle HUD's turn
// and gear rows that show while the driver's seat belongs to a helicopter, in
// place of a plane's height buttons and ILS dial (hud_aircraft.dm).
//
//   row 13: collective down | collective lever | collective up
//   row 12: rotor tachometer | vertical speed and height | fuel
//   row 11: slip left | caution lamps | slip right
//
// The caution lamps sit two by two: engine out (red) top left, low rotor
// speed (red) top right, low fuel (amber) bottom left, terrain ahead (amber)
// bottom right.
//
// Under the caution lamps hang lines of text: heading and speed, and the map
// edge ahead when edge travel is on. The reading comes from
// helicopter_panel_reading() (helicopter_controls.dm). Icon states are drawn
// by tests/sprites/create_helicopter_hud.py.

#define HELO_HUD_TACH_NEEDLES 20 // tach_0 to tach_20 over 0 to 110 percent
#define HELO_HUD_TACH_TOP 110
#define HELO_HUD_VSI_MAX 6 // vsi_0 (sinking 6 or more) to vsi_12 (climbing 6 or more)
#define HELO_HUD_FUEL_NEEDLES 10 // fuel_0 to fuel_10

// The panel's tile types, in the order the vehicle HUD adds them.
/// Returns the list of helicopter instrument and control HUD types.
/proc/helicopter_hud_tiles()
	return list(
		/obj/screen/vehicle/flight/helo/coll_down, /obj/screen/vehicle/flight/helo/coll, /obj/screen/vehicle/flight/helo/coll_up,
		/obj/screen/vehicle/flight/helo/tach, /obj/screen/vehicle/flight/helo/vsi, /obj/screen/vehicle/flight/helo/fuel,
		/obj/screen/vehicle/flight/helo/slide_left, /obj/screen/vehicle/flight/helo/caution, /obj/screen/vehicle/flight/helo/slide_right)

/// Returns the compass letter text for direction d, such as N or SE.
/proc/helicopter_heading_name(d)
	switch (d)
		if (NORTH)
			return "N"
		if (SOUTH)
			return "S"
		if (EAST)
			return "E"
		if (WEST)
			return "W"
		if (NORTHEAST)
			return "NE"
		if (NORTHWEST)
			return "NW"
		if (SOUTHEAST)
			return "SE"
		if (SOUTHWEST)
			return "SW"
	return "-"

/obj/screen/vehicle/flight/helo
	icon = 'icons/mob/screen/helicopter.dmi'
	icon_state = "blank"
	var/shown_overlays = ""

/obj/screen/vehicle/flight/helo/shows_for(obj/structure/vehicleparts/axis/aircraft/A)
	return istype(A, /obj/structure/vehicleparts/axis/aircraft/helicopter)

/obj/screen/vehicle/flight/helo/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/H = A
	show(H.helicopter_panel_reading())

/// Hook to display the readout list R. Does nothing by default.
/obj/screen/vehicle/flight/helo/proc/show(list/R)
	return

// Lays states over the tile, rebuilding only when they change.
/// Sets the overlays to the given icon states, skipping the change when they are already shown.
/obj/screen/vehicle/flight/helo/proc/lay(list/states)
	var/wanted = jointext(states, " ")
	if (wanted == shown_overlays)
		return
	shown_overlays = wanted
	overlays.Cut()
	for (var/state in states)
		overlays += state

// A short figure along the bottom of a gauge (the dials leave their lowest
// eleven pixels clear for it).
/// Sets the small outlined readout text in the given colour when it changed.
/obj/screen/vehicle/flight/helo/proc/figure(text, colour = "#ffffff")
	text = "<span style='font-size:6pt;color:[colour];text-align:center;-dm-text-outline:1px #000000'>[text]</span>"
	if (maptext != text)
		maptext = text

/// Returns the helicopter the viewer can pilot with their key, or null.
/obj/screen/vehicle/flight/helo/proc/pilot_helicopter()
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/H = flown_aircraft()
	if (!istype(H) || !parentmob || !H.key_access(parentmob))
		return null
	return H

// ---- Row 13: the collective ----

/obj/screen/vehicle/flight/helo/coll_down
	name = "lower the collective"
	icon_state = "coll_down"
	screen_loc = "13,13"

/obj/screen/vehicle/flight/helo/coll_down/Click()
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/H = pilot_helicopter()
	if (H)
		H.descend(parentmob)

/obj/screen/vehicle/flight/helo/coll_up
	name = "raise the collective"
	icon_state = "coll_up"
	screen_loc = "15,13"

/obj/screen/vehicle/flight/helo/coll_up/Click()
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/H = pilot_helicopter()
	if (H)
		H.climb(parentmob)

/obj/screen/vehicle/flight/helo/coll
	name = "collective"
	icon_state = "coll"
	screen_loc = "14,13"
	maptext_y = 3
	maptext_height = 32

/obj/screen/vehicle/flight/helo/coll/show(list/R)
	lay(list("coll_[R["collective"] + HELICOPTER_COLLECTIVE_MAX]"))
	if (!R["airborne"])
		figure(R["spooling"] ? "SPOOL" : (R["engine"] ? "IDLE" : "OFF"), "#b0b0b0")
	else if (R["collective"] == 0)
		figure("HOVER", "#80ff80")
	else
		figure(R["collective"] > 0 ? "+[R["collective"]]" : "[R["collective"]]")

// ---- Row 12: the gauges ----

/obj/screen/vehicle/flight/helo/tach
	name = "rotor tachometer"
	icon_state = "tach"
	screen_loc = "13,12"
	maptext_y = 3
	maptext_height = 32

/obj/screen/vehicle/flight/helo/tach/show(list/R)
	var/rpm = round(R["rpm"])
	lay(list("tach_[round(clamp(rpm / HELO_HUD_TACH_TOP, 0, 1) * HELO_HUD_TACH_NEEDLES, 1)]"))
	figure("[rpm]", R["lamp_rpm"] ? "#ff6060" : "#ffffff")

/obj/screen/vehicle/flight/helo/vsi
	name = "vertical speed and height"
	icon_state = "vsi"
	screen_loc = "14,12"
	maptext_y = 3
	maptext_height = 32

/obj/screen/vehicle/flight/helo/vsi/show(list/R)
	var/vs = clamp(round(R["vs"]), -HELO_HUD_VSI_MAX, HELO_HUD_VSI_MAX)
	lay(list("vsi_[vs + HELO_HUD_VSI_MAX]"))
	figure(R["airborne"] ? "ALT [R["altitude"]]" : "GND")

/obj/screen/vehicle/flight/helo/fuel
	name = "fuel"
	icon_state = "fuel"
	screen_loc = "15,12"
	maptext_y = 3
	maptext_height = 32

/obj/screen/vehicle/flight/helo/fuel/show(list/R)
	var/share = R["fuel"]
	if (isnull(share))
		lay(list("fuel_0"))
		figure("NO TANK", "#ff6060")
		return
	lay(list("fuel_[round(share * HELO_HUD_FUEL_NEEDLES, 1)]"))
	figure("[round(share * 100)]%", R["lamp_fuel"] ? "#ffc040" : "#ffffff")

// Clicking the gauge reads it out (vehicle_fuel_gauge.dm).
/obj/screen/vehicle/flight/helo/fuel/Click()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (A)
		A.fuel_report(parentmob)

// ---- Row 11: the cyclic's side-slips and the caution lamps ----

/obj/screen/vehicle/flight/helo/slide_left
	name = "slip left"
	icon_state = "slide_left"
	screen_loc = "13,11"

/obj/screen/vehicle/flight/helo/slide_left/Click()
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/H = pilot_helicopter()
	if (H)
		H.cyclic_slide(-1, parentmob)

/obj/screen/vehicle/flight/helo/slide_right
	name = "slip right"
	icon_state = "slide_right"
	screen_loc = "15,11"

/obj/screen/vehicle/flight/helo/slide_right/Click()
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/H = pilot_helicopter()
	if (H)
		H.cyclic_slide(1, parentmob)

// The lamps, and the text hung under the panel: heading and speed, the
// height above the ground, and the map edge ahead.
/obj/screen/vehicle/flight/helo/caution
	name = "caution panel"
	icon_state = "caution"
	screen_loc = "14,11"
	maptext_width = 96
	maptext_height = 48
	maptext_x = -32
	maptext_y = -48

/obj/screen/vehicle/flight/helo/caution/show(list/R)
	var/list/states = list()
	for (var/lamp in list("lamp_eng", "lamp_rpm", "lamp_fuel", "lamp_terr"))
		if (R[lamp])
			states += lamp
	lay(states)
	var/list/lines = list()
	var/speed = R["speed"]
	lines += "HDG [helicopter_heading_name(R["heading"])] - [speed ? "[R["reverse"] ? "BACK" : "FWD"] [speed]" : "STOPPED"]"
	if (R["airborne"])
		lines += "[R["clearance"]] ABOVE GROUND"
	if (R["lamp_eng"])
		lines += "<span style='color:#ff6060'>ENGINE OUT - COLL DOWN</span>"
	else if (R["lamp_terr"])
		lines += "<span style='color:#ffc040'>TERRAIN AHEAD</span>"
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	var/list/approach = A && A.edge_approach_reading()
	if (approach)
		lines += helicopter_edge_line(approach)
	var/text = "<span style='font-size:7pt;color:#ffffff;text-align:center;vertical-align:top;-dm-text-outline:1px #000000'>[jointext(lines, "<br>")]</span>"
	if (maptext != text)
		maptext = text

// The map edge ahead, as the planes' ILS dial shows it.
/// Returns the coloured status line shown on the helicopter HUD for an airfield approach state.
/proc/helicopter_edge_line(list/approach)
	var/word = "READY"
	var/colour = "#80ff80"
	switch (approach["state"])
		if ("WAKING")
			var/eta = round(approach["eta"])
			word = eta > 0 ? "WAKE [min(eta, 999)]S" : "WAKING"
			colour = "#ffc040"
		if ("CLOSED")
			word = "CLOSED"
			colour = "#ff6060"
	var/rest = " [round(approach["tiles"])] [word]"
	var/room = max(4, min(8, 18 - length(rest)))
	return "<span style='color:[colour]'>[html_encode(uppertext(copytext("[approach["place"]]", 1, room + 1)))][rest]</span>"

#undef HELO_HUD_TACH_NEEDLES
#undef HELO_HUD_TACH_TOP
#undef HELO_HUD_VSI_MAX
#undef HELO_HUD_FUEL_NEEDLES
