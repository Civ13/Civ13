// Aircraft HUD: three buttons under the gear controls that only show while the driver's
// seat belongs to an aircraft: the height state, Climb and Descend. Under them sit the
// ILS cross-pointer indicator and, to its right, the fuel gauge. A helicopter shows its
// own instrument panel there instead (hud_helicopter.dm).
//
//   row 13: descend | height state | climb
//   row 12:         | ILS          | fuel

/obj/screen/vehicle/flight
	icon_state = "speed_off"
	maptext_width = 32
	maptext_height = 32
	maptext_y = 10
	process_flag = TRUE
	alpha = 0
	mouse_opacity = 0

/// Returns the aircraft the viewer is driving, or null.
/obj/screen/vehicle/flight/proc/flown_aircraft()
	var/obj/structure/vehicleparts/axis/aircraft/A = resolve_driver_axis()
	return istype(A) ? A : null

/// Sets the small outlined caption text on this flight display element.
/obj/screen/vehicle/flight/proc/label(text)
	maptext = "<span style='font-size:7pt;color:#ffffff;text-align:center;-dm-text-outline:1px #000000'>[text]</span>"

/obj/screen/vehicle/flight/process()
	update_icon()

/obj/screen/vehicle/flight/update_icon()
	..()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (!A || !shows_for(A))
		alpha = 0
		mouse_opacity = 0
		maptext = null
		return
	alpha = 255
	mouse_opacity = 1
	refresh_label(A)

/// Hook to refresh the caption from aircraft A. Does nothing by default.
/obj/screen/vehicle/flight/proc/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	return

// Whether this tile belongs on the panel of aircraft A. A helicopter has its
// own panel (hud_helicopter.dm) in place of the height buttons and the ILS.
/// Returns TRUE when this display applies to aircraft A, which excludes helicopters by default.
/obj/screen/vehicle/flight/proc/shows_for(obj/structure/vehicleparts/axis/aircraft/A)
	return !istype(A, /obj/structure/vehicleparts/axis/aircraft/helicopter)

/obj/screen/vehicle/flight/state
	name = "height"
	screen_loc = "14,13"

/obj/screen/vehicle/flight/state/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	switch (A.flight_state)
		if (AIRCRAFT_LOW)
			label("LOW [A.altitude]")
		if (AIRCRAFT_CRUISE)
			label("HIGH [A.altitude]")
		else
			// On the ground: lined up for takeoff, taxiing, or parked.
			label(A.takeoff_armed ? "TAKEOFF" : (A.moving && A.currentspeed > 0 ? "TAXI" : "PARKED"))

/obj/screen/vehicle/flight/climb
	name = "climb"
	screen_loc = "15,13"

/obj/screen/vehicle/flight/climb/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	label("CLIMB")

/obj/screen/vehicle/flight/climb/Click()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (A && parentmob && A.key_access(parentmob))
		A.climb(parentmob)

/obj/screen/vehicle/flight/descend
	name = "descend"
	screen_loc = "13,13"

/obj/screen/vehicle/flight/descend/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	label("DESCEND")

/obj/screen/vehicle/flight/descend/Click()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (A && parentmob && A.key_access(parentmob))
		A.descend(parentmob)

// Fuel gauge: the helicopter panel's dial (icons/mob/screen/helicopter.dmi, drawn by
// tests/sprites/create_helicopter_hud.py) to the right of the ILS, with the share of the
// tank left as a figure under the needle. The figure turns amber when the tank is low
// or, in the air, when under a minute of flight is left. Clicking it reads the gauge out
// (vehicle_fuel_gauge.dm).
#define PLANE_HUD_FUEL_NEEDLES 10 // fuel_0 to fuel_10
#define PLANE_HUD_LOW_FUEL 0.2 // share of the tank
#define PLANE_HUD_LOW_ENDURANCE 60 // seconds of flight

/obj/screen/vehicle/flight/fuel
	name = "fuel"
	icon = 'icons/mob/screen/helicopter.dmi'
	icon_state = "fuel"
	screen_loc = "15,12"
	// The dial leaves its lowest eleven pixels clear for the figure.
	maptext_y = 3
	var/shown_needle = ""

/// Sets the small outlined figure under the needle in the given colour when it changed.
/obj/screen/vehicle/flight/fuel/proc/figure(text, colour = "#ffffff")
	text = "<span style='font-size:6pt;color:[colour];text-align:center;-dm-text-outline:1px #000000'>[text]</span>"
	if (maptext != text)
		maptext = text

/// Lays the needle state over the dial, rebuilding only when it changes.
/obj/screen/vehicle/flight/fuel/proc/needle(state)
	if (state == shown_needle)
		return
	shown_needle = state
	overlays.Cut()
	overlays += state

/obj/screen/vehicle/flight/fuel/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	var/capacity = A.fuel_capacity_units()
	if (capacity <= 0)
		needle("fuel_0")
		figure("NO TANK", "#ff6060")
		return
	var/share = clamp(A.fuel_left() / capacity, 0, 1)
	needle("fuel_[round(share * PLANE_HUD_FUEL_NEEDLES, 1)]")
	var/low = share < PLANE_HUD_LOW_FUEL || (A.airborne() && A.flight_endurance() < PLANE_HUD_LOW_ENDURANCE)
	figure("[round(share * 100)]%", low ? "#ffc040" : "#ffffff")

/obj/screen/vehicle/flight/fuel/Click()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (A && parentmob)
		A.fuel_report(parentmob)

#undef PLANE_HUD_FUEL_NEEDLES
#undef PLANE_HUD_LOW_FUEL
#undef PLANE_HUD_LOW_ENDURANCE

// ILS indicator: a cross-pointer dial under the height button with two or three lines of
// text below it. The pilot flies toward the needles: the vertical one is the runway
// centreline, the horizontal one the glide path. Icon states are drawn by
// tests/sprites/create_ils_hud.py. Clicking it opens the tuning menu.
#define ILS_HUD_LOC_MAX 5
#define ILS_HUD_GS_MAX 4
#define ILS_HUD_LINE_CHARS 18

/obj/screen/vehicle/flight/ils
	name = "ILS"
	icon_state = "ils"
	screen_loc = "14,12"
	// Text spans columns 13-15 and hangs under the dial, over the rows below: up to
	// three ILS lines and one line for the map edge ahead.
	maptext_width = 96
	maptext_height = 48
	maptext_x = -32
	maptext_y = -48
	var/shown_overlays = ""

/// Returns text wrapped in a span of the given colour.
/obj/screen/vehicle/flight/ils/proc/text_line(text, colour = "#ffffff")
	return "<span style='color:[colour]'>[text]</span>"

// One line for the linked map edge ahead, e.g. "EUROPE 12 READY": the place beyond it, the
// tiles left to the edge and whether that map is ready to take the plane. The place name is
// cut so the whole line stays within ILS_HUD_LINE_CHARS, which is what fits 96 pixels.
/// Builds the landing approach status line from the approach list, with its distance and state word.
/obj/screen/vehicle/flight/ils/proc/edge_line(list/approach)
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
	var/room = max(4, min(8, ILS_HUD_LINE_CHARS - length(rest)))
	return text_line("[html_encode(uppertext(copytext("[approach["place"]]", 1, room + 1)))][rest]", colour)

/obj/screen/vehicle/flight/ils/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	var/list/reading = A.ils_reading()
	var/list/approach = A.edge_approach_reading()
	var/list/states = list()
	var/list/lines = list()
	if (!reading)
		states += "ils_flag_loc"
		states += "ils_flag_gs"
		lines += text_line("ILS OFF", "#b0b0b0")
		// The edge line takes the hint's place, so an untuned dial stays two lines.
		if (!approach)
			lines += text_line("CLICK TO TUNE", "#b0b0b0")
	else if (!reading["signal"])
		states += "ils_flag_loc"
		states += "ils_flag_gs"
		lines += text_line("[html_encode(reading["name"])] - NO SIG", "#ff6060")
	else
		lines += text_line("[html_encode(reading["name"])] - DIST [round(reading["dist"])]")
		// Positive deviation: the plane is right of the centreline, so the needle sits left.
		var/off_line = max(-ILS_HUD_LOC_MAX, min(ILS_HUD_LOC_MAX, round(reading["loc_dev"], 1)))
		states += "ils_loc[ILS_HUD_LOC_MAX - off_line]"
		var/steer = off_line > 0 ? "LEFT [off_line]" : (off_line < 0 ? "RIGHT [-off_line]" : "CENTRE")
		var/path = "NO GS"
		if (reading["gs"])
			// Positive deviation: the plane is above the glide path, so the needle sits low.
			var/off_path = max(-ILS_HUD_GS_MAX, min(ILS_HUD_GS_MAX, round(reading["gs_dev"], 1)))
			states += "ils_gs[ILS_HUD_GS_MAX + off_path]"
			path = off_path > 0 ? "DOWN [off_path]" : (off_path < 0 ? "UP [-off_path]" : "ON PATH")
		else
			states += "ils_flag_gs"
		lines += text_line("[steer] - [path]")
		if (reading["coupled"])
			states += "ils_cpl"
			lines += text_line("AUTO APPROACH", "#80ff80")
		else if (!reading["heading_ok"])
			states += "ils_hdg"
			lines += text_line("TURN TO RUNWAY", "#ffc040")
	if (approach)
		lines += edge_line(approach)
	// Overlays are rebuilt only when the needles, flags or lamps change.
	var/wanted = jointext(states, " ")
	if (wanted != shown_overlays)
		shown_overlays = wanted
		overlays.Cut()
		for (var/state in states)
			overlays += state
	var/text = "<span style='font-size:7pt;color:#ffffff;text-align:center;vertical-align:top;-dm-text-outline:1px #000000'>[jointext(lines, "<br>")]</span>"
	if (maptext != text)
		maptext = text

/obj/screen/vehicle/flight/ils/Click()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (A && parentmob && A.key_access(parentmob))
		A.ils_menu(parentmob)

#undef ILS_HUD_LOC_MAX
#undef ILS_HUD_GS_MAX
#undef ILS_HUD_LINE_CHARS

// Opens a cockpit display (aircraft_mfd.dm) beside the turn buttons, as the
// train cab does: the first free one, so a second click opens a second window
// for another page. Planes and helicopters both show it. The button is the
// train cab's display key (icons/mob/screen/train.dmi "mfd").
/obj/screen/vehicle/flight/display
	name = "cockpit display (click: open a display window)"
	icon = 'icons/mob/screen/train.dmi'
	icon_state = "mfd"
	screen_loc = "12,15"

/obj/screen/vehicle/flight/display/shows_for(obj/structure/vehicleparts/axis/aircraft/A)
	return TRUE

/obj/screen/vehicle/flight/display/Click()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (!A || !parentmob || usr != parentmob)
		return
	var/why = vehicle_mfd_open(parentmob, A)
	if (why)
		to_chat(parentmob, SPAN_WARNING(why))
