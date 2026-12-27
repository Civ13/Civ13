// ============================================================
// The cockpit's displays (docs/vehicle-mfd.md "Aircraft")
// ------------------------------------------------------------
// The pages an aircraft offers the shared multi-function display frame
// (code/modules/mfd/mfd.dm) for whoever flies in her:
//
// - FLIGHT: the height panel laid out large: flight state, height against
//   the ground, the target and the ceiling, heading, throttle against the
//   stall and landing gears, ground speed, fuel and endurance, every warning,
//   and a key for each of the pilot's controls (throttle, turns, Climb,
//   Descend). The keys call the control column's own procs.
// - ILS: the receiver: every approach she can tune (click one to tune it),
//   the cross-pointer for the tuned one, distance to touchdown, the markers,
//   and approach mode's lamps: armed, localizer and glide slope captured,
//   flare, go-arounds. Keys arm or disconnect approach mode, switch the
//   receiver off and send word ahead to a land over the edge.
// - AUTO (fixed wing only): the autopilot and flight plans. A plot of the
//   land with her, its runways and the edge the plan flies for; the plan's
//   legs; and the runways a plan can end on, here or lands away. Picking one
//   reckons the trip and its fuel before it is set; a plan the tank will not
//   cover needs a second press.
// - TRAFFIC: the aircraft near her that answer her transponder, a warning
//   when one is close at her height, and the last call from a control tower
//   with keys for the pilot's answers (aircraft_traffic.dm).
//
// - WEAPONS: every rack with what hangs in it, the kind of bomb to drop and
//   how one press lets them go, where the next bomb would land, and keys for
//   the bombs, guns, rockets and flares (aircraft_bombs.dm).
//
// Anyone aboard may watch; only the pilot at the controls, with the key,
// works them. Everything goes through the same procs as the control column,
// the HUD and the ILS menu, so their rules and refusals stand. Nothing here
// is saved.
// ============================================================

#define AIRCRAFT_MFD_DEST_AGE (15 SECONDS) // how long the AUTO page keeps its list of runways before reckoning it again
#define AIRCRAFT_MFD_APPROACHES 12          // approaches the ILS page lists, nearest first

/obj/structure/vehicleparts/axis/aircraft/mfd_kind()
	return "aircraft"

/obj/structure/vehicleparts/axis/aircraft/mfd_pages(mob/user)
	if (istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter))
		return list("FLIGHT", "ILS", "TRAFFIC", "WEAPONS")
	return list("FLIGHT", "ILS", "AUTO", "TRAFFIC", "WEAPONS")

/obj/structure/vehicleparts/axis/aircraft/mfd_usable(mob/user)
	if (!isliving(user))
		return FALSE
	return user == driver || (user in transporting)

/obj/structure/vehicleparts/axis/aircraft/mfd_reading(page, mob/user, datum/mfd/view)
	var/list/R
	switch (page)
		if ("FLIGHT")
			R = mfd_flight()
		if ("ILS")
			R = mfd_ils()
		if ("AUTO")
			R = mfd_auto(view)
		if ("TRAFFIC")
			R = mfd_traffic()
		if ("WEAPONS")
			R = mfd_weapons()
		else
			R = list()
	R["pilot"] = mfd_pilot_ok(user)
	return R

// TRUE when user may work the controls: at them, awake, with the key.
/// Returns TRUE when user may work this aircraft's controls from a display.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_pilot_ok(mob/user)
	var/mob/living/L = user
	return istype(L) && L == driver && !L.incapacitated() && key_access(L)

/obj/structure/vehicleparts/axis/aircraft/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (!mfd_pilot_ok(user))
		return user == driver ? "You cannot work the controls like this." : "Only the pilot at the controls can do that."
	switch (order)
		if ("control")
			if (page != "FLIGHT")
				return null
			return mfd_control(value, user)
		if ("tune")
			if (page != "ILS")
				return null
			for (var/datum/ils_approach/P in ils_tunable())
				if (mfd_approach_key(P) == value)
					ils_tune(P)
					return null
			return "That approach is not to be had here any more."
		if ("ils_off")
			if (page != "ILS")
				return null
			flight_plan_clear()
			ils_tune(null)
			return null
		if ("approach")
			if (page != "ILS")
				return null
			if (ils_coupled)
				flight_plan_clear()
				ils_disconnect("You disconnect approach mode.")
				return null
			if (!ils_tuned_approach())
				return "Tune an approach first."
			if (istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter))
				return "A helicopter flies its approaches by hand."
			ils_couple(user)
			return null
		if ("call")
			if (page != "ILS")
				return null
			var/list/places = air_call_ahead_places()
			var/id = null
			for (var/label in places)
				if (places[label] == value)
					id = value
			if (!id)
				return "No land over the edge answers to that."
			var/why = edge_call_ahead_refusal(user)
			if (why)
				return why
			edge_call_ahead_send(user, id)
			return null
		if ("refresh")
			if (page != "AUTO")
				return null
			view.set_setting("AUTO_dests_at", null)
			view.set_setting("AUTO_pick", null)
			return null
		if ("pick")
			if (page != "AUTO")
				return null
			var/list/D = mfd_destination(view, value)
			if (!D)
				return "That runway is not on the list any more."
			view.set_setting("AUTO_pick", value)
			return null
		if ("set", "force")
			if (page != "AUTO" || istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter))
				return null
			var/key = view.setting("AUTO_pick")
			var/list/D = mfd_destination(view, key)
			if (!D)
				return "Pick a runway first."
			var/list/K = flight_plan_reckon(D)
			if (K[5] && order != "force")
				return "Not enough fuel: she would run dry on the way. Refuel, or press SET ANYWAY and land on the way."
			flight_plan_apply(D, user, K[6])
			view.set_setting("AUTO_pick", null)
			return null
		if ("weapon")
			if (page != "WEAPONS")
				return null
			return mfd_weapon(value, user)
		if ("bomb_kind")
			if (page != "WEAPONS")
				return null
			var/list/kinds = bomb_kinds()
			bomb_choice = kinds[value] ? value : null
			update_bomb_sight()
			return null
		if ("bomb_mode")
			if (page != "WEAPONS")
				return null
			var/list/modes = aircraft_bomb_modes()
			if (!modes[value])
				return "The release has no such setting."
			bomb_release = value
			return null
		if ("answer")
			if (page != "TRAFFIC")
				return null
			return traffic_answer(value, user)
		if ("cancel")
			if (page != "AUTO")
				return null
			if (!flight_plan && !ils_coupled)
				return "No flight plan is set."
			flight_plan_clear("You cancel the flight plan.")
			ils_disconnect()
			return null
	return "The display makes nothing of that."

/////////////////////////////////////////////////////////////////////////////
// FLIGHT

// The pilot's controls: what each key does, through the column's own procs.
/// Works the named cockpit control for user. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_control(name, mob/living/user)
	switch (name)
		if ("climb")
			climb(user)
			return null
		if ("descend")
			descend(user)
			return null
		if ("flaps")
			return set_flaps(!flaps_down, user)
		if ("jump")
			return set_jump_light(!jump_light, user)
	if (!wheel)
		return "She has no control column."
	switch (name)
		if ("throttle_up")
			wheel.attack_self(user)
		if ("throttle_down")
			wheel.secondary_attack_self(user)
		if ("left")
			wheel.turndir(user, "left")
		if ("right")
			wheel.turndir(user, "right")
		else
			return "There is no such control."
	return null

/// Returns the FLIGHT page reading.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_flight()
	var/up = airborne()
	var/heading = ils_heading()
	var/fuel = fuel_left()
	var/tank = fuel_capacity_units()
	var/endurance_raw = (up && engine && engine.on) ? flight_endurance() : null
	var/endurance = (isnum(endurance_raw) && endurance_raw < 100000) ? endurance_raw : null
	var/terrain = up ? highest_ground_ahead(heading) : null
	var/list/R = list(
		"heli" = istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter),
		"state" = flight_state == AIRCRAFT_CRUISE ? "HIGH" : (flight_state == AIRCRAFT_LOW ? "LOW" : (takeoff_armed ? "TAKEOFF" : (moving && currentspeed > 0 ? "TAXI" : "PARKED"))),
		"airborne" = up,
		"alt" = up ? altitude : 0,
		"target" = up ? target_altitude : 0,
		"ground" = up ? ground_level() : 0,
		"clear" = up ? clearance() : 0,
		"ceiling" = aircraft_ceiling(),
		"heading" = uppertext(ils_dir_name(heading)),
		"hdg_rwy" = aircraft_runway_number(heading),
		"gear" = currentspeed,
		"top" = top_gear(),
		"stall" = istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter) ? 0 : stall_gear,
		"land" = landing_gear,
		"reverse" = !!reverse,
		"tps" = (moving && currentspeed > 0 && vehicle_m_delay > 0) ? round(10 / vehicle_m_delay, 0.1) : 0,
		"engine" = !!(engine && engine.on),
		"fuel" = round(fuel, 0.1),
		"tank" = round(tank, 0.1),
		"endurance" = endurance,
		"auto" = ils_coupled ? "APPROACH" : (flight_plan ? "PLAN" : null))
	if (up)
		R["terrain"] = terrain
	R["warn"] = mfd_flight_warnings(terrain, endurance_raw, fuel, tank, TRUE)
	R["aero"] = mfd_aero()
	R["jump"] = (up && length(static_line)) ? list(jumpers_ready(), jump_light) : null
	return R

// Seconds of flight left, or null on the ground or when nothing burns.
/// Returns the seconds of flight left for the FLIGHT page, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_endurance()
	if (!airborne() || !engine || !engine.on)
		return null
	var/left = flight_endurance()
	return (isnum(left) && left < 100000) ? left : null

// Every warning the pilot should see, the gravest first: list(text, colour).
/// Returns the cockpit warnings of this aircraft, the gravest first.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_flight_warnings(terrain = null, endurance = null, fuel = null, capacity = null, precomputed = FALSE)
	var/list/W = list()
	var/up = airborne()
	if (!precomputed)
		terrain = up ? highest_ground_ahead(ils_heading()) : null
		endurance = (up && engine && engine.on) ? flight_endurance() : null
		fuel = fuel_left()
		capacity = fuel_capacity_units()
	if (up && stall_seconds > 0)
		W += list(list("STALL - THROTTLE UP", "#ff6060"))
	if (up && gliding)
		W += list(list("NO POWER - GLIDING", "#ff6060"))
	if (up && isnum(terrain) && terrain >= altitude)
		W += list(list("TERRAIN AHEAD", "#ff6060"))
	var/traffic = traffic_alert()
	if (traffic)
		W += list(list(traffic > 1 ? "TRAFFIC CLOSE" : "TRAFFIC NEAR", traffic > 1 ? "#ff6060" : "#ffc040"))
	if (!engine)
		W += list(list("NO ENGINE", "#ff6060"))
	else if (!engine.on)
		W += list(list("ENGINE OFF", up ? "#ff6060" : "#b0b0b0"))
	if (landing_gear_broken())
		W += list(list("LANDING GEAR BROKEN", "#ff6060"))
	if (capacity > 0 && (fuel / capacity < 0.2 || (up && engine && engine.on && isnum(endurance) && endurance < 60)))
		W += list(list("LOW FUEL", "#ffc040"))
	if (up && edge_blocked)
		W += list(list("EDGE - CANNOT CROSS", "#ffc040"))
	if (up && currentspeed > landing_gear)
		W += list(list("TOO FAST TO LAND", "#b0b0b0"))
	if (!up)
		var/why = flight_part_refusal()
		if (why)
			W += list(list("CANNOT FLY: [uppertext(why)]", "#ffc040"))
	return W

/////////////////////////////////////////////////////////////////////////////
// ILS

// An approach's name for the display's orders: it stays the same while the
// approach does, though the datum is made afresh on each list.
/// Returns the key the displays know approach P by.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_approach_key(datum/ils_approach/P)
	return copytext("[P.approach_name()]@[P.ox],[P.oy],[P.beam_dir]", 1, 60)

/// Returns the ILS page reading.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_ils()
	var/datum/ils_approach/tuned = ils_tuned_approach()
	var/list/R = list(
		"fixed" = !istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter),
		"airborne" = airborne(),
		"alt" = airborne() ? altitude : 0,
		"heading" = uppertext(ils_dir_name(ils_heading())),
		"coupled" = !!ils_coupled,
		"captured" = !!ils_captured,
		"gs_captured" = !!ils_gs_captured,
		"flare" = !!ils_flare,
		"marker" = ils_marker,
		"go_arounds" = autopilot_go_arounds,
		"plan" = !!flight_plan,
		"slow" = currentspeed <= landing_gear,
		"land_gear" = landing_gear)
	if (tuned)
		R["tuned"] = mfd_approach_key(tuned)
		R["land"] = uppertext(ils_dir_name(tuned.landing_dir()))
		R["has_gs"] = !!tuned.glide_point()
		var/list/I = ils_reading()
		if (I)
			for (var/k in I)
				R[k] = I[k]
		// Armed counts on the ground too; the receiver's own reading lights it only aloft.
		R["coupled"] = !!ils_coupled
	// What she can tune, nearest first.
	var/list/c = ils_centre()
	var/list/A = list()
	if (c)
		for (var/datum/ils_approach/P in ils_tunable())
			var/list/G = P.glide_point() || list(P.ox, P.oy)
			var/dist = round(max(abs(G[1] - c[1]), abs(G[2] - c[2])))
			var/list/E = list("key" = mfd_approach_key(P), "name" = P.approach_name(), "dist" = dist, "land" = uppertext(ils_dir_name(P.landing_dir())), "gs" = !isnull(P.tx), "lit" = !!P.signal_ok())
			var/i = 1
			while (i <= A.len)
				var/list/X = A[i]
				if (X["dist"] > dist)
					break
				i++
			A.Insert(i, null)
			A[i] = E
	if (A.len > AIRCRAFT_MFD_APPROACHES)
		A.Cut(AIRCRAFT_MFD_APPROACHES + 1)
	R["approaches"] = A
	var/list/places = air_call_ahead_places()
	var/list/calls = list()
	for (var/label in places)
		calls += list(list(label, places[label]))
	R["calls"] = calls
	var/list/E = edge_approach_reading()
	if (E)
		R["edge"] = list("place" = "[E["place"]]", "tiles" = round(E["tiles"]), "state" = E["state"], "eta" = round(E["eta"]))
	return R

/////////////////////////////////////////////////////////////////////////////
// AUTO

/// Returns an order key of at most 60 bytes for a flight plan destination key.
/proc/aircraft_mfd_dest_key(key)
	key = "[key]"
	return length(key) <= 60 ? key : "[copytext(key, 1, 47)]#[copytext(md5(key), 1, 13)]"

// The runways a plan can end on, kept a while: reckoning the routes over the
// edges to every land is too dear for every half-second reading.
/// Returns the AUTO page's list of destinations for view, reckoning it again when stale.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_destinations(datum/mfd/view)
	var/at = view ? view.setting("AUTO_dests_at") : null
	var/list/D = view ? view.setting("AUTO_dests") : null
	if (!islist(D) || isnull(at) || world.time > at + AIRCRAFT_MFD_DEST_AGE)
		var/list/raw = flight_plan_destinations()
		D = list()
		for (var/key in raw)
			D[aircraft_mfd_dest_key(key)] = raw[key]
		if (view)
			view.set_setting("AUTO_dests", D)
			view.set_setting("AUTO_dests_at", world.time)
	return D

/// Returns destination key from view's list, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_destination(datum/mfd/view, key)
	if (!istext(key))
		return null
	var/list/D = mfd_destinations(view)
	return D[key]

/// Returns the AUTO page reading for view.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_auto(datum/mfd/view)
	var/here = flight_plan_here()
	var/list/c = ils_centre() || list(0, 0)
	var/list/R = list(
		"airborne" = airborne(),
		"w" = world.maxx,
		"h" = world.maxy,
		"x" = round(c[1], 0.5),
		"y" = round(c[2], 0.5),
		"heading" = uppertext(ils_dir_name(ils_heading())),
		"coupled" = !!ils_coupled,
		"captured" = !!ils_captured,
		"gs_captured" = !!ils_gs_captured,
		"flare" = !!ils_flare,
		"go_arounds" = autopilot_go_arounds,
		"fuel" = round(fuel_left(), 0.1))
	// The runways of this land on the plot.
	var/list/strips = list()
	for (var/datum/ils_approach/P in ils_tunable())
		var/list/G = P.glide_point() || list(P.ox, P.oy)
		strips += list(list("name" = P.approach_name(), "x" = G[1], "y" = G[2], "land" = uppertext(ils_dir_name(P.landing_dir()))))
	R["strips"] = strips
	R["status"] = mfd_autopilot_status()
	if (flight_plan)
		var/list/legs = list()
		var/list/goal = null
		for (var/list/L in flight_plan["legs"])
			var/now = L[1] == here
			legs += list(list("place" = (L[1] == here) ? "This land" : sea_edge_place(L[1]), "side" = uppertext(L[2]), "now" = now))
			if (now)
				goal = flight_plan_edge_point(L[2], L[3], list(world.maxx, world.maxy))
		R["plan"] = list("place" = flight_plan["place"], "runway" = flight_plan["runway"], "land" = uppertext(ils_dir_name(flight_plan["land"])), "here" = flight_plan["to"] == here, "tx" = flight_plan["tx"], "ty" = flight_plan["ty"], "legs" = legs)
		if (goal)
			R["goal"] = list(round(goal[1]), round(goal[2]))
	var/list/D = mfd_destinations(view)
	var/list/dests = list()
	for (var/key in D)
		var/list/X = D[key]
		var/list/route = X[7]
		dests += list(list("key" = key, "place" = X[2] == "here" ? "This land" : X[2], "runway" = X[3], "crossings" = length(route)))
	R["dests"] = dests
	var/pick = view ? view.setting("AUTO_pick") : null
	var/list/P = istext(pick) ? D[pick] : null
	if (P)
		var/list/K = flight_plan_reckon(P)
		R["pick"] = list("key" = pick, "tiles" = K[1], "crossings" = K[2], "need" = K[3], "held" = K[4], "short" = !!K[5], "summary" = K[6])
	return R

// What the autopilot is doing now, in a few words.
/// Returns a short text of what the autopilot is doing.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_autopilot_status()
	if (ils_coupled)
		var/datum/ils_approach/P = ils_tuned_approach()
		var/name = P ? P.approach_name() : "the approach"
		if (ils_flare)
			return "FLARE: landing on [name]"
		if (ils_gs_captured)
			return "GLIDE SLOPE: down [name]"
		if (ils_captured)
			return "LOCALIZER: on course for [name]"
		return airborne() ? "POSITIONING: round to [name]" : "ARMED: take off first"
	if (flight_plan)
		if (!airborne())
			return "PLAN SET: take off and it takes over"
		var/here = flight_plan_here()
		for (var/list/L in flight_plan["legs"])
			if (L[1] == here)
				return "EN ROUTE: to the [L[2]] edge"
		return "EN ROUTE: to [flight_plan["runway"]]"
	return "OFF"

#undef AIRCRAFT_MFD_DEST_AGE
#undef AIRCRAFT_MFD_APPROACHES

// Anyone aboard can open a display to watch; the pilot also has the HUD button.
/obj/structure/vehicleparts/frame/car/aircraft/verb/cockpit_display_verb()
	set name = "Cockpit display"
	set category = null
	set src in view(0)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated())
		return
	var/obj/structure/vehicleparts/axis/aircraft/A = aircraft()
	if (!A)
		return
	var/why = vehicle_mfd_open(H, A)
	if (why)
		to_chat(H, SPAN_WARNING(why))
