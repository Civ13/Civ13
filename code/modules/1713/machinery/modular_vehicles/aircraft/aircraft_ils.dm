// Instrument landing system (ILS) for modular aircraft.
//
// Two ground stations, both wired to a powered cable like a radio:
// - The localizer stands on the centreline beyond the far end of a runway. Its
//   beam points (its dir) back down the runway and out over the approach: a
//   plane flying the other way, toward it, is on course when it is over the
//   beam's centreline. On its own it gives a localizer-only approach.
// - The glide slope antenna stands beside the runway where planes should touch
//   down. With it the beam also gives a glide path, rising from the touchdown
//   point at one height level for every ILS_GLIDE_TILES_PER_LEVEL tiles out.
//   It pairs with the localizer whose centreline passes within
//   ILS_GS_PAIR_OFFSET tiles of it.
//
// In the cockpit the pilot tunes an approach from the control column (Tune ILS)
// or the HUD instrument, which then shows how far the plane is off the
// centreline, how far above or below the glide path, and the distance to
// touchdown; the outer and middle markers sound on the way in. Approach mode
// couples the autopilot to the beam: once the plane points down the approach
// it slips back onto the centreline and follows the glide path down to the
// runway threshold, then hands the plane back for the landing. Climb, Descend
// or a turn off the approach disconnects it. Helicopters read the instrument
// but have no coupled approach (their own flight watch, helicopter.dm).
//
// Cost: one pass over the few ILS stations per reading, a reading once per
// tile flown and once a second while tuned.

// The beam's reach and width are ILS_APPROACH_* (code/__defines/aircraft.dm),
// shared with runway approaches (aircraft_runways.dm).
// How far out the glide path reaches from the touchdown point.
#define ILS_GS_RANGE 40
// A glide slope antenna this close to a localizer's centreline pairs with it.
#define ILS_GS_PAIR_OFFSET 5
// Tiles flown for each height level the glide path falls.
#define ILS_GLIDE_TILES_PER_LEVEL 2
// The glide slope is only read this close to the centreline.
#define ILS_GS_HALF_WIDTH 8
// Marker distances from touchdown.
#define ILS_OUTER_MARKER 20
#define ILS_MIDDLE_MARKER 6
// The coupled approach flares for the landing this many tiles before touchdown.
#define ILS_MINIMUMS 3
// Seconds between autopilot slips back toward the centreline.
#define ILS_SLIP_INTERVAL (2 SECONDS)
// How far a station's power reading is trusted before checking the cable again.
#define ILS_POWER_CACHE (1 SECOND)

// Every ILS station in the world; null until the first is built.
var/global/list/ils_stations

/obj/structure/ils
	name = "ILS station"
	desc = "Instrument landing equipment."
	icon = 'icons/obj/structures/ils.dmi'
	icon_state = "localizer_off"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	powerneeded = 5
	var/base_state = "localizer"
	var/tmp/powered_until = 0
	var/tmp/power_ok = FALSE

/obj/structure/ils/New()
	..()
	LAZYADD(ils_stations, src)
	update_icon()

/obj/structure/ils/Destroy()
	LAZYREMOVE(ils_stations, src)
	return ..()

// Powered by a cable, like a radio. The answer is kept for a second, so many
// planes reading one station check the grid once.
/// Returns TRUE when the ILS station has power, checking at most once per cache period.
/obj/structure/ils/proc/ils_powered()
	if (world.time < powered_until)
		return power_ok
	powered_until = world.time + ILS_POWER_CACHE
	var/was = power_ok
	power_ok = draw_cable_power() ? TRUE : FALSE
	if (was != power_ok)
		update_icon()
	return power_ok

/obj/structure/ils/update_icon()
	icon_state = power_ok ? base_state : "[base_state]_off"

/obj/structure/ils/examine(mob/user, distance)
	. = ..()
	to_chat(user, ils_powered() ? "Its lamp is lit: it is transmitting." : "It is dark: wire it to a powered cable to transmit.")

/obj/structure/ils/verb/rotate_ils()
	set name = "Rotate"
	set category = null
	set src in oview(1)
	if (!isliving(usr) || usr.incapacitated())
		return
	set_dir(turn(dir, -90))
	to_chat(usr, SPAN_NOTICE(ils_rotate_text()))

/// Returns the message shown when the station is turned.
/obj/structure/ils/proc/ils_rotate_text()
	return "You turn \the [src]."

// The localizer.
/obj/structure/ils/localizer
	name = "ILS localizer"
	desc = "A row of antennas that beams a runway's centreline out over its approach. Stand it on the centreline beyond the far end of the runway, facing back down it, and wire it to power. Pilots tune it from the control column and line up on it."
	icon_state = "localizer_off"
	base_state = "localizer"
	// Up to three letters the builder adds after the runway number, such as L or R.
	var/label = ""
	var/tmp/obj/structure/ils/glideslope/paired_gs = null
	var/tmp/paired_checked_at = -1

/obj/structure/ils/localizer/Destroy()
	SET_WEAK(paired_gs, null)
	return ..()

// The direction planes land in: toward the localizer, against its beam.
/// Returns the direction aircraft land in on this localizer.
/obj/structure/ils/localizer/proc/landing_dir()
	return OPPOSITE_DIR(dir)

// The runway number pilots know the approach by, from its landing heading.
/// Returns the runway number text for the landing direction.
/obj/structure/ils/localizer/proc/runway_number()
	return aircraft_runway_number(landing_dir())

/// Returns the approach name shown to pilots.
/obj/structure/ils/localizer/proc/approach_name()
	return "ILS [runway_number()][label]"

/obj/structure/ils/localizer/ils_rotate_text()
	return "You turn \the [src]. It now serves landings heading [ils_dir_name(landing_dir())]: [approach_name()]."

/obj/structure/ils/localizer/examine(mob/user, distance)
	. = ..()
	to_chat(user, "It serves landings heading [ils_dir_name(landing_dir())]: pilots tune it as [approach_name()]. [ils_glideslope() ? "A glide slope antenna is paired with it." : "No glide slope antenna is paired with it, so it gives the course only."]")

/obj/structure/ils/localizer/verb/label_approach()
	set name = "Name approach"
	set category = null
	set src in oview(1)
	if (!isliving(usr) || usr.incapacitated())
		return
	var/text = player_input(usr, "Up to three letters after the runway number, such as L or R for parallel runways (leave empty for none).", "Name approach", label, "text", null, TRUE)
	if (isnull(text) || !within_reach(usr, src) || QDELETED(src))
		return
	label = uppertext(copytext(sanitize(replacetext(text, " ", "")), 1, 4))
	to_chat(usr, SPAN_NOTICE("Pilots now tune it as [approach_name()]."))

// Along-course and cross-course position of a point, in tiles. along is how
// far out on the beam it is; cross is how far right of the centreline it is,
// looking the way planes land.
/// Converts world coordinates px and py to beam coordinates along and across the approach.
/obj/structure/ils/localizer/proc/beam_coords(px, py)
	var/bx = 0
	var/by = 0
	switch (dir)
		if (NORTH)
			by = 1
		if (SOUTH)
			by = -1
		if (EAST)
			bx = 1
		if (WEST)
			bx = -1
	var/dx = px - x
	var/dy = py - y
	return list(dx * bx + dy * by, dx * -by + dy * bx)

/// Returns TRUE when the position along and across the approach is inside the localizer beam.
/obj/structure/ils/localizer/proc/in_beam(along, cross)
	return along >= 1 && along <= ILS_APPROACH_RANGE && abs(cross) <= ILS_APPROACH_HALF_WIDTH + along / ILS_APPROACH_SPREAD

// The glide slope antenna on this localizer's course, checked every few
// seconds: the nearest one to the centreline.
/// Returns the glideslope station paired with this localizer, or null.
/obj/structure/ils/localizer/proc/ils_glideslope()
	if (paired_gs && !QDELETED(paired_gs) && world.time < paired_checked_at + 5 SECONDS)
		return paired_gs
	paired_checked_at = world.time
	SET_WEAK(paired_gs, null)
	var/best = ILS_GS_PAIR_OFFSET + 1
	for (var/obj/structure/ils/glideslope/G in ils_stations)
		if (G.z != z || QDELETED(G))
			continue
		var/list/c = beam_coords(G.x, G.y)
		if (c[1] < 1 || c[1] > ILS_APPROACH_RANGE || abs(c[2]) >= best)
			continue
		best = abs(c[2])
		SET_WEAK(paired_gs, G)
	return paired_gs

// The glide slope antenna.
/obj/structure/ils/glideslope
	name = "ILS glide slope antenna"
	desc = "A mast of antennas that beams a glide path up from a runway's touchdown point. Stand it beside the runway where planes should touch down, in line with an ILS localizer at the far end, and wire it to power."
	icon_state = "glideslope_off"
	base_state = "glideslope"

/// Returns the compass name of direction d.
/proc/ils_dir_name(d)
	switch (d)
		if (NORTH)
			return "north"
		if (SOUTH)
			return "south"
		if (EAST)
			return "east"
		if (WEST)
			return "west"
	return "nowhere"

// ---- The cockpit ----

/obj/structure/vehicleparts/axis/aircraft
	// The tuned approach (aircraft_runways.dm): a runway's own, or one wrapping
	// a localizer station, which it holds weakly so pulling the station down
	// never waits on planes.
	var/tmp/datum/ils_approach/ils_tuned = null
	// Approach mode: armed, and captured once she points down the approach.
	var/tmp/ils_coupled = FALSE
	var/tmp/ils_captured = FALSE
	var/tmp/ils_gs_captured = FALSE
	// Past minimums the autopilot flares and lands her (aircraft_autopilot.dm).
	var/tmp/ils_flare = FALSE
	// The height the autopilot last asked for: anything else means the pilot took over.
	var/tmp/ils_set_target = null
	var/tmp/ils_slip_at = 0
	// 0 outside the outer marker, 1 past it, 2 past the middle marker.
	var/tmp/ils_marker = 0
	var/tmp/ils_slow_warned = FALSE

/// Returns the approach the aircraft is tuned to, or null once what stands behind it is gone.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_tuned_approach()
	if (!ils_tuned)
		return null
	if (!ils_tuned.exists())
		ils_tuned = null
		return null
	ils_tuned.refresh()
	return ils_tuned

// Tunes an approach datum or a localizer station; null switches the receiver off.
/// Tunes the ILS receiver to approach target, a datum or a localizer. Returns the approach tuned.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_tune(target)
	var/datum/ils_approach/P = target
	if (istype(target, /obj/structure/ils/localizer))
		P = new /datum/ils_approach/localizer(target)
	if (P && ils_tuned && P.same_as(ils_tuned))
		return ils_tuned
	ils_disconnect()
	ils_tuned = istype(P) ? P : null
	ils_marker = 0
	return ils_tuned

// The middle of the airframe, unrounded.
/// Returns the x and y centre of the aircraft's frames, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_centre()
	var/list/F = frames()
	if (!F.len)
		var/turf/T = get_turf(src)
		return T ? list(T.x, T.y) : null
	var/min_x = world.maxx
	var/min_y = world.maxy
	var/max_x = 1
	var/max_y = 1
	for (var/obj/structure/vehicleparts/frame/FR in F)
		min_x = min(min_x, FR.x)
		max_x = max(max_x, FR.x)
		min_y = min(min_y, FR.y)
		max_y = max(max_y, FR.y)
	return list((min_x + max_x) / 2, (min_y + max_y) / 2)

// The level the stations stand on: the ground under her in the air, her own
// level when she is on it.
/// Returns the ground level used for instrument landing.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_ground_z()
	return airborne() ? ground_z() : flight_z()

// The way she is flying.
/// Returns the direction the aircraft moves in.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_heading()
	return reverse ? OPPOSITE_DIR(dir) : dir

// Approaches she can tune here: every runway in the land, and localizers on
// her ground level within twice the beam's reach, powered or not. A runway
// a localizer already serves is tuned by that localizer.
/// Returns the approaches the aircraft can tune to.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_tunable()
	. = list()
	var/z = ils_ground_z()
	var/list/c = ils_centre()
	if (!z || !c)
		return
	for (var/obj/structure/ils/localizer/L in ils_stations)
		if (L.z == z && !QDELETED(L) && max(abs(L.x - c[1]), abs(L.y - c[2])) <= ILS_APPROACH_RANGE * 2)
			. += new /datum/ils_approach/localizer(L)
	for (var/datum/ils_approach/runway/R in aircraft_runway_approaches())
		if (R.z == z && !aircraft_runway_has_localizer(R))
			. += R

// What the cockpit instrument shows, or null when nothing is tuned.
/// Returns a list reading of the tuned approach, with signal, deviation and distance, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_reading()
	var/datum/ils_approach/P = ils_tuned_approach()
	if (!P)
		return null
	. = list("name" = P.approach_name(), "signal" = FALSE, "loc_dev" = 0, "gs" = FALSE, "gs_dev" = 0, "dist" = 0, "heading_ok" = FALSE, "coupled" = ils_coupled && airborne())
	var/list/c = ils_centre()
	if (!c || P.z != ils_ground_z() || !P.signal_ok())
		return
	var/list/b = P.beam_coords(c[1], c[2])
	.["along"] = b[1]
	.["cross"] = b[2]
	if (!P.in_beam(b[1], b[2]))
		return
	.["signal"] = TRUE
	.["loc_dev"] = b[2]
	.["dist"] = round(b[1])
	.["heading_ok"] = ils_heading() == P.landing_dir()
	var/list/G = P.glide_point()
	if (!G)
		return
	var/list/g = P.beam_coords(G[1], G[2])
	var/to_touchdown = b[1] - g[1]
	.["to_touchdown"] = to_touchdown
	if (to_touchdown < 0 || to_touchdown > ILS_GS_RANGE || abs(b[2]) > ILS_GS_HALF_WIDTH)
		return
	.["gs"] = TRUE
	.["dist"] = round(to_touchdown)
	.["gs_path"] = ils_glide_path(G[3], to_touchdown)
	.["gs_dev"] = altitude - .["gs_path"]

// The glide path's height this many tiles from touchdown.
/// Returns the glide path height at the given distance to the touchdown turf.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_glide_path(turf/touchdown, to_touchdown)
	return terrain_height_at(touchdown) + max(1, round(to_touchdown / ILS_GLIDE_TILES_PER_LEVEL))

// The tuning menu: control column verb and HUD instrument.
/// Shows user the approach menu for tuning an approach and setting the autopilot.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_menu(mob/user)
	if (!user)
		return
	var/list/options = list()
	var/list/by_name = list()
	var/list/c = ils_centre()
	var/datum/ils_approach/tuned = ils_tuned_approach()
	for (var/datum/ils_approach/P in ils_tunable())
		var/list/G = P.glide_point() || list(P.ox, P.oy)
		var/key = "[P.approach_name()] ([round(max(abs(G[1] - c[1]), abs(G[2] - c[2])))] tiles away)"
		if (by_name[key])
			key = "[key] #[options.len + 1]"
		by_name[key] = P
		options += key
	var/fixed_wing = !istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter)
	if (tuned && fixed_wing)
		options += (ils_coupled ? "Disconnect approach mode" : "Approach mode: fly to [tuned.approach_name()] and land")
	if (tuned)
		options += "Switch the ILS off"
	// Runway to runway, here or lands away (aircraft_autopilot.dm).
	if (fixed_wing)
		options += (flight_plan ? "Cancel the flight plan" : "Flight plan")
	// Wake the land she is bound for before setting out (edge_approach.dm).
	if (air_edge_travel_on())
		options += "Send word ahead"
	var/choice = WWinput(user, tuned ? "Tuned to [tuned.approach_name()]. Tune another approach, set the autopilot to fly this one and land, or plan a flight." : "Tune an approach: every runway in the land, and any ILS localizer in range. The instrument then shows its centreline and glide path.", "ILS", "Cancel", options + list("Cancel"))
	if (!choice || choice == "Cancel" || QDELETED(src) || driver != user)
		return
	if (findtext(choice, "Approach mode: ") == 1)
		ils_couple(user)
		return
	switch (choice)
		if ("Disconnect approach mode")
			flight_plan_clear()
			ils_disconnect("You disconnect approach mode.")
		if ("Flight plan")
			flight_plan_menu(user)
		if ("Cancel the flight plan")
			flight_plan_clear("You cancel the flight plan.")
		if ("Send word ahead")
			edge_call_ahead(user, air_call_ahead_places(), "Send word ahead")
		if ("Switch the ILS off")
			flight_plan_clear()
			ils_tune(null)
			to_chat(user, SPAN_NOTICE("You switch the ILS receiver off."))
		else
			var/datum/ils_approach/P = by_name[choice]
			if (!P || !P.exists())
				return
			ils_tune(P)
			var/list/R = ils_reading()
			to_chat(user, SPAN_NOTICE("You tune [P.approach_name()]: land heading [ils_dir_name(P.landing_dir())]. [R && R["signal"] ? (R["gs"] ? "Course and glide path received." : "Course received.") : "No signal here yet: fly into the beam over the approach, or set approach mode to fly there."]"))

// Approach mode: the autopilot flies her to the approach from anywhere in the
// land, captures it, follows the glide path and lands (aircraft_autopilot.dm).
/// Couples the autopilot to the tuned approach for user. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_couple(mob/user)
	var/datum/ils_approach/P = ils_tuned_approach()
	if (!P || P.z != ils_ground_z() || !P.signal_ok())
		to_chat(user, SPAN_WARNING("Approach mode needs a signal: tune an approach in this land, and its localizer must be lit."))
		return FALSE
	if (!airborne())
		to_chat(user, SPAN_WARNING("Approach mode flies her once she is in the air. Take off first."))
		return FALSE
	if (istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter))
		return FALSE
	ils_coupled = TRUE
	ils_captured = FALSE
	ils_gs_captured = FALSE
	ils_flare = FALSE
	ils_set_target = null
	ils_slow_warned = FALSE
	autopilot_engaged()
	var/list/R = ils_reading()
	var/in_beam = R && R["signal"] && R["heading_ok"]
	to_chat(user, SPAN_NOTICE("Approach mode armed for [P.approach_name()]. [in_beam ? "The autopilot captures it, follows the glide path down and lands." : "The autopilot flies her round to the approach, then down the glide path to land."] Climb, Descend or a turn of your own takes the controls back."))
	return TRUE

/// Uncouples the approach, telling the pilot the given text.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_disconnect(text)
	if (!ils_coupled)
		return
	ils_coupled = FALSE
	ils_captured = FALSE
	ils_gs_captured = FALSE
	ils_flare = FALSE
	ils_set_target = null
	if (text)
		pilot_message(SPAN_WARNING(text))

// After each tile flown: the coupled approach steers, holds the glide path
// and lands. Runs before her altitude moves toward its target for the tile.
/// Updates the approach after each move, including markers, the autopilot and coupling.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_after_move()
	// A flight plan's legs over the land (aircraft_autopilot.dm).
	if (flight_plan && !ils_coupled)
		flight_plan_step()
	if (!ils_tuned)
		return
	var/list/R = ils_reading()
	ils_markers(R)
	if (!ils_coupled)
		return
	if (autopilot_overridden())
		return
	if (ils_flare)
		ils_flare_step(R)
		return
	if (!ils_captured)
		autopilot_position(R)
		return
	ils_fly_vertical(R)

// Once a second in the air (flight_watch_tick): markers, and the coupled
// approach's capture, course slips and the flare at minimums.
/// Runs the approach watch each tick.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_watch_tick()
	// What lies ahead over the edge of the land (aircraft_edge_approach.dm).
	air_approach_tick()
	// A flight plan held at an edge it cannot cross (aircraft_autopilot.dm).
	flight_plan_tick()
	// The cockpit reading can clear a removed station before this watch runs.
	if (!ils_coupled || autopilot_overridden())
		return
	var/datum/ils_approach/P = ils_tuned_approach()
	if (!P || !P.signal_ok() || P.z != ils_ground_z())
		flight_plan_clear()
		ils_disconnect("Approach mode disconnects: the approach's signal is lost.")
		return
	if (ils_set_target != null && target_altitude != ils_set_target)
		flight_plan_clear()
		ils_disconnect("Approach mode disconnects: you took the controls.")
		return
	if (ils_flare)
		return
	var/list/R = ils_reading()
	if (!ils_captured)
		if (R["signal"] && R["heading_ok"] && abs(R["loc_dev"]) <= ILS_CAPTURE_WIDTH && R["dist"] > ILS_MINIMUMS)
			ils_captured = TRUE
			pilot_message(SPAN_NOTICE("Localizer captured: the autopilot flies [R["name"]]."))
		return
	if (!R["signal"] || !R["heading_ok"])
		// Blown off the approach: the autopilot flies her round to it again.
		ils_captured = FALSE
		ils_gs_captured = FALSE
		pilot_message(SPAN_WARNING("Off the approach: the autopilot brings her round to [R["name"]] again."))
		return
	// With a glide path she flares at minimums; on the course alone, once she is over the runway.
	if (R["gs"] ? R["dist"] <= ILS_MINIMUMS : runway_share(ground_z()) >= 0.5)
		ils_flare_begin()
		return
	if (!R["gs"] && R["dist"] <= ILS_MINIMUMS + 2)
		ils_disconnect("Approach mode hands back at the end of the course: land by sight, or Climb to go around.")
		flight_plan_clear()
		return
	if (!ils_slow_warned && R["dist"] <= ILS_OUTER_MARKER && currentspeed > landing_gear)
		ils_slow_warned = TRUE
		autopilot_set_gear(landing_gear)
		pilot_message(SPAN_NOTICE("The autopilot throttles back to gear [landing_gear] for the landing."))
	if (abs(R["loc_dev"]) >= 1 && world.time >= ils_slip_at)
		ils_slip_at = world.time + ILS_SLIP_INTERVAL
		ils_slip(R["loc_dev"] > 0 ? -1 : 1)

// Slips the whole plane one tile sideways toward the centreline: side is +1
// to her right, -1 to her left (looking the way she lands).
/// Slips the aircraft sideways toward side to follow the localizer. Returns TRUE when it moved.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_slip(side)
	var/datum/ils_approach/P = ils_tuned_approach()
	if (!P)
		return FALSE
	var/d = P.landing_dir()
	var/dx = 0
	var/dy = 0
	switch (d)
		if (NORTH)
			dx = side
		if (SOUTH)
			dx = -side
		if (EAST)
			dy = -side
		if (WEST)
			dy = side
	var/z = flight_z()
	// On the surface level only the ground's height is in her way (below).
	if (!aloft_on_surface() && clear_at_level(z, dx, dy))
		return FALSE
	if (flight_state == AIRCRAFT_LOW)
		var/ground = ground_z()
		for (var/obj/structure/vehicleparts/frame/F in frames())
			var/turf/G = locate(F.x + dx, F.y + dy, ground)
			if (!G || aircraft_ground_top(G) >= altitude)
				return FALSE
	if (!aircraft_shift(z, dx, dy))
		return FALSE
	update_flight_visuals()
	return TRUE

// The glide path as her target height: down it from above, and holding
// height below it until it comes down to meet her, as a real capture does.
/// Adjusts the target altitude to follow the glide path from reading R.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_fly_vertical(list/R)
	if (!ils_captured || !R || !R["signal"] || !R["gs"] || !R["heading_ok"])
		return
	if (ils_set_target != null && target_altitude != ils_set_target)
		return
	// Never into what stands on the approach ahead.
	var/path = max(R["gs_path"], highest_ground_ahead(ils_heading()) + 1)
	if (!ils_gs_captured)
		if (altitude > path + 1)
			// Above the glide path: down to meet it.
			target_altitude = path
			ils_set_target = target_altitude
			return
		if (altitude < path - 1)
			target_altitude = altitude
			ils_set_target = target_altitude
			return
		ils_gs_captured = TRUE
		pilot_message(SPAN_NOTICE("Glide slope captured: the autopilot follows it down."))
	target_altitude = max(ground_level() + 1, path)
	ils_set_target = target_altitude

/// Announces passing the outer and middle markers from reading R.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_markers(list/R)
	if (!R || !R["signal"] || !R["gs"])
		return
	var/dist = R["dist"]
	if (ils_marker < 1 && dist <= ILS_OUTER_MARKER && dist > ILS_MIDDLE_MARKER)
		ils_marker = 1
		pilot_message(SPAN_NOTICE("Outer marker: [dist] tiles to touchdown, height [altitude] for a glide path at [R["gs_path"]]."))
		if (driver)
			driver << sound('sound/machines/ping.ogg', volume = 30)
	else if (ils_marker < 2 && dist <= ILS_MIDDLE_MARKER)
		ils_marker = 2
		pilot_message(SPAN_NOTICE("Middle marker: [dist] tiles to touchdown. [currentspeed <= landing_gear ? "Ready to land." : "Slow to gear [landing_gear] to land."]"))
		if (driver)
			driver << sound('sound/machines/ping.ogg', volume = 40)
	else if (dist > ILS_OUTER_MARKER)
		ils_marker = 0

// The control column's ILS verb.
/obj/item/vehicleparts/wheel/modular/aircraft/verb/tune_ils_verb()
	set name = "Tune ILS"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (A)
		A.ils_menu(usr)

#undef ILS_GS_RANGE
#undef ILS_GS_PAIR_OFFSET
#undef ILS_GLIDE_TILES_PER_LEVEL
#undef ILS_GS_HALF_WIDTH
#undef ILS_OUTER_MARKER
#undef ILS_MIDDLE_MARKER
#undef ILS_MINIMUMS
#undef ILS_SLIP_INTERVAL
#undef ILS_POWER_CACHE
