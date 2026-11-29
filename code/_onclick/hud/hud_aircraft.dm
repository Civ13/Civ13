// Aircraft HUD: three buttons under the gear controls that only show while the driver's
// seat belongs to an aircraft: the height state, Climb and Descend. Under them sits the
// ILS cross-pointer indicator.

/obj/screen/vehicle/flight
	icon_state = "speed_off"
	maptext_width = 32
	maptext_height = 32
	maptext_y = 10
	process_flag = TRUE
	alpha = 0
	mouse_opacity = 0

/obj/screen/vehicle/flight/proc/flown_aircraft()
	var/obj/structure/vehicleparts/axis/aircraft/A = resolve_driver_axis()
	return istype(A) ? A : null

/obj/screen/vehicle/flight/proc/label(text)
	maptext = "<span style='font-size:7pt;color:#ffffff;text-align:center;-dm-text-outline:1px #000000'>[text]</span>"

/obj/screen/vehicle/flight/process()
	update_icon()

/obj/screen/vehicle/flight/update_icon()
	..()
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft()
	if (!A)
		alpha = 0
		mouse_opacity = 0
		maptext = null
		return
	alpha = 255
	mouse_opacity = 1
	refresh_label(A)

/obj/screen/vehicle/flight/proc/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	return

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

// ILS indicator: a cross-pointer dial under the height button with two or three lines of
// text below it. The pilot flies toward the needles: the vertical one is the runway
// centreline, the horizontal one the glide path. Icon states are drawn by
// tests/sprites/create_ils_hud.py. Clicking it opens the tuning menu.
#define ILS_HUD_LOC_MAX 5
#define ILS_HUD_GS_MAX 4

/obj/screen/vehicle/flight/ils
	name = "ILS"
	icon_state = "ils"
	screen_loc = "14,12"
	// Text spans columns 13-15 and hangs under the dial, over the row below.
	maptext_width = 96
	maptext_height = 36
	maptext_x = -32
	maptext_y = -36
	var/shown_overlays = ""

/obj/screen/vehicle/flight/ils/proc/text_line(text, colour = "#ffffff")
	return "<span style='color:[colour]'>[text]</span>"

/obj/screen/vehicle/flight/ils/refresh_label(obj/structure/vehicleparts/axis/aircraft/A)
	var/list/reading = A.ils_reading()
	var/list/states = list()
	var/list/lines = list()
	if (!reading)
		states += "ils_flag_loc"
		states += "ils_flag_gs"
		lines += text_line("ILS OFF", "#b0b0b0")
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
