// ============================================================
// Transponders of spacecraft, module pods and the station shuttle
// ------------------------------------------------------------
// The box an aircraft carries (aircraft_transponder.dm) fits a spacecraft's
// orbital helm and a module pod: use it on either. Switched on, every radar in
// reach reads her name, her type, her range and how fast she closes, and a
// control tower can call her. Switched off or not fitted, she is a bare blip.
//
// The switch is on her TRAFFIC page (space_traffic_page.dm) and in the helm's
// menu. A screwdriver takes the box out again. The station shuttle has a set
// of her own that is always on.
//
// The box lies in the helm's or the pod's contents, so it is saved with it,
// and a pod that unfolds into a module lays it out with the rest of its load.
// ============================================================

/// Returns the transponder box fitted to structure S, or null.
/proc/space_transponder_box(obj/structure/S)
	return locate(/obj/item/aircraft_transponder) in S

/// Fits transponder box W to craft S for user. Returns TRUE when the item was one.
/proc/space_transponder_fit(obj/structure/S, obj/item/W, mob/user)
	if (!istype(W, /obj/item/aircraft_transponder))
		return FALSE
	if (space_transponder_box(S))
		to_chat(user, SPAN_WARNING("\The [S] already has a transponder."))
		return TRUE
	if (!user.drop_from_inventory(W, S))
		return TRUE
	W.forceMove(S)
	S.transponder_switch(TRUE)
	user.visible_message(SPAN_NOTICE("[user] fits \the [W] to \the [S]."), SPAN_NOTICE("You fit \the [W] to \the [S] and switch it on. Radar now reads her name, range and closing speed."))
	return TRUE

/// Takes the transponder box out of craft S for user. Returns TRUE when there was one.
/proc/space_transponder_remove(obj/structure/S, mob/user)
	var/obj/item/aircraft_transponder/T = space_transponder_box(S)
	if (!T)
		return FALSE
	S.transponder_switch(FALSE)
	T.forceMove(get_turf(user) || get_turf(S))
	if (user)
		user.put_in_hands(T)
		user.visible_message(SPAN_NOTICE("[user] unscrews \the [T] from \the [S]."))
	return TRUE

/// Switches the craft's transponder on or off.
/obj/structure/proc/transponder_switch(state)
	return

// ---------------------------------------------------------------- spacecraft

/obj/structure/chart_helm/orbit
	var/transponder_on = FALSE

/obj/structure/chart_helm/orbit/transponder_switch(state)
	transponder_on = state ? TRUE : FALSE

/obj/structure/chart_helm/orbit/transponder()
	return transponder_on ? space_transponder_box(src) : null

/obj/structure/chart_helm/orbit/transponder_reply()
	return transponder() ? list("spacecraft", 0, traffic_speed()) : null

/// Returns the ship's speed over the region in tiles a second.
/obj/structure/chart_helm/orbit/proc/traffic_speed()
	if (in_lanes())
		return token ? round(token.speed() * orbit_chart_tiles(), 0.1) : 0
	var/list/v = thruster_velocity()
	return abs(v[1]) + abs(v[2])

/obj/structure/chart_helm/orbit/traffic_name(party = null)
	var/called = ship ? ship.name : (ship_name || "spacecraft")
	return (party && party == src.party) ? "[called] (ours)" : called

/obj/structure/chart_helm/orbit/traffic_side()
	return party

/obj/structure/chart_helm/orbit/traffic_heading()
	var/list/v = thruster_velocity()
	return (v[1] || v[2]) ? thrust_dir : 0

/obj/structure/chart_helm/orbit/traffic_hearers()
	. = list()
	if (ship && !QDELETED(ship) && ship.body)
		for (var/mob/living/M in ship.body.aboard())
			. += M

// The hull is read again only when it never was since the world started: a
// radar asks this of every helm on every sweep.
/obj/structure/chart_helm/orbit/traffic_flying()
	if (!isturf(loc))
		return FALSE
	if (!ship || QDELETED(ship))
		helm_craft()
	return ship && !length(fault) && !moored_port()

/// Returns the docking port the ship is latched to, from the hull as last read, or null.
/obj/structure/chart_helm/orbit/proc/moored_port()
	var/datum/craft_body/B = ship ? ship.body : null
	if (!B)
		return null
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (QDELETED(P) || !P.latched || P.z != z || !P.hard_docked())
			continue
		if (B.contains(get_turf(P.mated_hatch())))
			return P
	return null

// In the lanes she is where her token is on the chart, wherever the slot her
// hull lies in.
/obj/structure/chart_helm/orbit/traffic_at()
	if (in_lanes())
		if (!token && !helm_token())
			return null
		var/n = orbit_chart_tiles()
		return list(clamp((token.x - 0.5) * n, 1, world.maxx), clamp((token.y - 0.5) * n, 1, world.maxy))
	var/datum/craft_body/turfs/B = ship ? ship.body : null
	if (!B)
		return ..()
	var/list/box = B.box()
	return list(B.px + (box[1] + box[3]) / 2, B.py + (box[2] + box[4]) / 2)

/obj/structure/chart_helm/orbit/traffic_plan()
	var/obj/structure/docking_port/P = (autodock && autodock.running() && autodock.phase != "depart") ? autodock.port() : null
	if (P)
		return "port [P.approach_label()]"
	if (token && token.on_course)
		return token.course_name || "[round(token.course_x)], [round(token.course_y)]"
	return ""

// ---------------------------------------------------------------- pods

/obj/structure/orbit_pod
	var/transponder_on = FALSE

/obj/structure/orbit_pod/transponder_switch(state)
	transponder_on = state ? TRUE : FALSE

/obj/structure/orbit_pod/transponder()
	return transponder_on ? space_transponder_box(src) : null

/obj/structure/orbit_pod/transponder_reply()
	return transponder() ? list("module pod", 0, round(drift_speed() / world.icon_size, 0.1)) : null

/obj/structure/orbit_pod/traffic_name(party = null)
	return (party && party == src.party) ? "[name] (ours)" : name

/obj/structure/orbit_pod/traffic_side()
	return party

// A round map's pods hang in their davits until someone launches one.
/obj/structure/orbit_pod/traffic_flying()
	return isturf(loc) && (orbit_world() || under_way())

/obj/structure/orbit_pod/traffic_at()
	var/list/at = docking_view_px(src)
	return list(at[1] / world.icon_size, at[2] / world.icon_size)

/obj/structure/orbit_pod/traffic_hearers()
	. = list()
	if (isliving(buckled_mob))
		. += buckled_mob
	for (var/mob/living/M in range(1, src))
		if (M != buckled_mob && within_reach(M, src))
			. += M

// ---------------------------------------------------------------- the station shuttle

/obj/structure/station_shuttle_hull/transponder()
	return src

/obj/structure/station_shuttle_hull/transponder_reply()
	return list("shuttle", 0, 0)

/obj/structure/station_shuttle_hull/traffic_name(party = null)
	return "station shuttle"

/obj/structure/station_shuttle_hull/traffic_flying()
	var/datum/station_shuttle/F = station_shuttle()
	return F && F.marker == src && F.body && !F.at_dock()

/obj/structure/station_shuttle_hull/traffic_at()
	var/datum/station_shuttle/F = station_shuttle()
	if (!F || F.marker != src || !F.body)
		return null
	return list(F.body.px + (width - 1) / 2, F.body.py + (height - 1) / 2)

/obj/structure/station_shuttle_hull/traffic_plan()
	var/datum/station_shift/S = station_shift()
	return (S && S.ferry == "coming") ? "the dock" : ""
