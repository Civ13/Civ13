// ============================================================
// The docking view (docs/docking-view.md)
// ------------------------------------------------------------
// An instrument for closing the last few metres in orbit: a scope and a set
// of readouts for whoever flies a module pod or stands at a spacecraft's
// orbital helm. A tile is a metre, so 32 pixels of drift a second read as one
// metre a second.
//
// - A module pod (orbit_pods.dm) picks one of the free docking sites round the
//   module cores near it: the tile its centre must rest on, one module pitch
//   out from a core. The view reads the offset to it east and north, the
//   range, the closing speed, how far the pod is off a square heading and off
//   its tile, and a lamp for each thing a hard dock asks for.
// - A spacecraft (spacecraft.dm) picks one of her own outer hatches and a
//   docking port on the plane she lies on (orbit_docking.dm). The view reads
//   the tiles to go until her hatch stands against the port's. Where the port
//   has a lit docking beacon (space_traffic/docking_beacon.dm) it also reads
//   how far she is off the corridor's centre line and the safe closing speed,
//   and her autopilot can fly her in (space_traffic/spacecraft_autodock.dm).
//
// The same window fires the thrusters, through the pod's and the helm's own
// procs, so every party check, cost and refusal is theirs. Readings are worked
// out afresh each time; nothing here is saved.
//
// The window is docking_view_page() (docking_view_page.dm). It sends
// ?src=REF;dv=<order>;v=<value> and the server answers with dvData(json of
// reading()) and dvSay(text).
// ============================================================

#define DOCKING_VIEW_WINDOW "docking_view"
#define DOCKING_VIEW_STEP 5        // deciseconds between readings
#define DOCKING_VIEW_SCAN_EVERY 4  // the scope's picture is read again every this many readings
#define DOCKING_VIEW_RADIUS 16     // tiles the scope sees each way
#define DOCKING_VIEW_RANGE 40      // tiles a site or port may be away and still be listed
#define DOCKING_VIEW_SITES 8       // sites or ports listed at most
#define DOCKING_VIEW_ORDER_GAP 3   // deciseconds between orders from one window: a held key fires as often as a rider's
#define DOCKING_VIEW_PX 32         // pixels to the metre

// mob -> /datum/docking_view. A proc with a static list, not a global: the
// world's global init proc has no room for more.
/// Returns the static list of open docking views.
/proc/docking_views()
	var/static/list/open
	if (!open)
		open = list()
	return open

// ---------------------------------------------------------------- sums

// The way from one point to another and how fast the gap closes, for a mover
// at (x, y) with velocity (vx, vy). All in the same unit; closing is positive
// while the gap shrinks.
/// Returns list(dx, dy, range, closing) from a mover at x, y with velocity vx, vy to the point tx, ty.
/proc/docking_view_solution(x, y, vx, vy, tx, ty)
	var/dx = tx - x
	var/dy = ty - y
	var/range = sqrt(dx * dx + dy * dy)
	var/closing = range > 0 ? (vx * dx + vy * dy) / range : 0
	return list(dx, dy, range, closing)

/// Returns the signed degrees from heading to the nearest of north, east, south and west.
/proc/docking_view_square_error(heading)
	heading = orbit_heading_normal(heading)
	return orbit_heading_delta(heading, round(heading, 90))

// One row of the scope for each tile row, north first, a character a tile:
// "#" hull, "_" deck, "h" a hatch, "D" a docking port, "w" the viewer's own
// hull, "o" her deck, "O" one of her hatches, "t" a truss, "x" anything else in the way and
// " " open space. Pods and satellites are sent apart, as they sit at any
// angle between tiles.
/// Returns the scope picture round centre as a list of text rows, north first.
/proc/docking_view_scan(turf/centre, radius, datum/craft_body/own)
	var/list/rows = list()
	if (!centre)
		return rows
	for (var/dy = radius, dy >= -radius, dy--)
		var/row = ""
		for (var/dx = -radius, dx <= radius, dx++)
			var/turf/T = locate(centre.x + dx, centre.y + dy, centre.z)
			row += docking_view_cell(T, own)
		rows += row
	return rows

/// Returns the scope character for turf T.
/proc/docking_view_cell(turf/T, datum/craft_body/own)
	if (!T)
		return "x"
	var/mine = own && own.contains(T)
	if (storey_locate_at(/obj/structure/simple_door/habitat_hatch, T, 0))
		if (storey_locate_at(/obj/structure/docking_port, T, 0))
			return "D"
		return mine ? "O" : "h"
	if (mine)
		return istype(T, /turf/wall/habitat_shell) ? "w" : "o"
	if (istype(T, /turf/wall/habitat_shell))
		return "#"
	if (istype(T, /turf/floor/habitat) || istype(T, /turf/floor/lander_deck))
		return "_"
	if (T.density)
		return "x"
	if (storey_locate_at(/obj/structure/orbit_truss, T, 0))
		return "t"
	return " "

// Pods and satellites near centre, for the scope: list(kind, dx px, dy px, heading).
/// Returns the free-floating bodies within radius tiles of centre, other than except.
/proc/docking_view_bodies(turf/centre, radius, atom/except)
	var/list/found = list()
	if (!centre)
		return found
	for (var/obj/structure/orbit_pod/P in orbit_pods)
		if (P == except || QDELETED(P) || P.z != centre.z || get_dist(P, centre) > radius + 2)
			continue
		var/list/at = docking_view_px(P)
		found += list(list("pod", at[1] - centre.x * DOCKING_VIEW_PX, at[2] - centre.y * DOCKING_VIEW_PX, P.orbit_heading))
	for (var/obj/structure/orbit_satellite/S in range(radius, centre))
		if (S == except || QDELETED(S))
			continue
		var/list/at = docking_view_px(S)
		found += list(list("sat", at[1] - centre.x * DOCKING_VIEW_PX, at[2] - centre.y * DOCKING_VIEW_PX, S.orbit_heading))
	return found

/// Returns where structure S is drawn, in pixels from the world's corner, as list(x, y).
/proc/docking_view_px(obj/structure/S)
	var/datum/vehicle_offset/drift/D = S.orbit_body_drift
	return list(S.x * DOCKING_VIEW_PX + (D ? D.ox : 0), S.y * DOCKING_VIEW_PX + (D ? D.oy : 0))

/// Returns the name of a cardinal direction for a readout.
/proc/docking_view_side(dir)
	switch (dir)
		if (NORTH)
			return "north"
		if (SOUTH)
			return "south"
		if (EAST)
			return "east"
		if (WEST)
			return "west"
	return "no"

// ---------------------------------------------------------------- pods

// A site is a tile a pod's centre can rest on to dock: one module pitch out
// from a core, with room for the pod's hull. list(id, name, turf, side).
/// Returns the free docking sites within range of the pod, nearest first.
/obj/structure/orbit_pod/proc/docking_sites()
	var/list/found = list()
	var/turf/here = get_turf(src)
	if (!here)
		return found
	for (var/obj/structure/habitat_core/C in habitat_cores)
		if (QDELETED(C) || C.z != here.z || get_dist(C, here) > DOCKING_VIEW_RANGE)
			continue
		for (var/d in cardinal)
			var/turf/T = get_turf(C)
			for (var/i in 1 to habitat_module_pitch())
				T = T ? get_step(T, d) : null
			if (!T || (T != here && orbit_pod_blocker(T, src)))
				continue
			found += list(list("[T.x],[T.y]", "[C.kind] module, [docking_view_side(d)] side", T, d))
	// Nearest first: a short insertion sort, the list is small.
	for (var/i in 2 to length(found))
		var/list/row = found[i]
		var/j = i - 1
		while (j >= 1)
			var/list/other = found[j]
			if (get_dist(other[3], here) <= get_dist(row[3], here))
				break
			found[j + 1] = other
			j--
		found[j + 1] = row
	if (length(found) > DOCKING_VIEW_SITES)
		found.Cut(DOCKING_VIEW_SITES + 1)
	return found

// What the view shows of a pod: every figure in metres, metres a second and
// degrees. site_id picks the site read against (the nearest by default).
// known is a list of sites found a moment ago, to save looking again.
/// Returns the docking reading of the pod for user, against the site with site_id.
/obj/structure/orbit_pod/proc/docking_reading(mob/user, site_id = null, list/known = null)
	var/datum/vehicle_offset/drift/D = orbit_body_drift
	var/list/at = docking_view_px(src)
	var/vx = D ? D.vel_x : 0
	var/vy = D ? D.vel_y : 0
	var/list/reading = list(
		"kind" = "pod",
		"name" = name,
		"propellant" = round(propellant, 0.1),
		"tank" = orbit_pod_tank(),
		"frame" = integrity,
		"heading" = orbit_heading,
		"spin" = D ? round(D.spin, 0.1) : 0,
		"vx" = round(vx / DOCKING_VIEW_PX, 0.01),
		"vy" = round(vy / DOCKING_VIEW_PX, 0.01),
		"speed" = round(sqrt(vx * vx + vy * vy) / DOCKING_VIEW_PX, 0.01),
		"ox" = D ? D.ox : 0,
		"oy" = D ? D.oy : 0,
		"square" = docking_view_square_error(orbit_heading),
		"ram" = round(orbit_pod_ram_speed() / DOCKING_VIEW_PX, 0.01),
	)
	reading["at"] = list(x, y)
	var/list/sites = list()
	var/list/chosen = null
	for (var/list/S in (known || docking_sites()))
		var/turf/T = S[3]
		var/list/sol = docking_view_solution(at[1], at[2], vx, vy, T.x * DOCKING_VIEW_PX, T.y * DOCKING_VIEW_PX)
		var/list/row = list("id" = S[1], "name" = S[2], "side" = S[4], "dx" = round(sol[1] / DOCKING_VIEW_PX, 0.01), "dy" = round(sol[2] / DOCKING_VIEW_PX, 0.01),
			"range" = round(sol[3] / DOCKING_VIEW_PX, 0.1), "closing" = round(sol[4] / DOCKING_VIEW_PX, 0.01))
		sites += list(row)
		if (S[1] == site_id || (!chosen && !site_id))
			chosen = row
	if (!chosen && length(sites))
		chosen = sites[1]
	reading["targets"] = sites
	reading["target"] = chosen
	reading["lamps"] = docking_lamps(user)
	var/why = burn_refusal(user)
	reading["dead"] = why ? "[why]" : ""
	var/list/warn = list()
	if (propellant < orbit_pod_tank() * 0.15)
		warn += "Propellant low"
	if (integrity < 100)
		warn += "Frame [integrity]%"
	if (chosen && chosen["closing"] > reading["ram"])
		warn += "Closing too fast: a bump at this speed buckles the frame"
	reading["warn"] = warn
	return reading

// ---------------------------------------------------------------- ships

// Her hatches that open on space, list(id, name, turf, way out, deck).
/// Returns the spacecraft's outer hatches on every deck.
/obj/structure/chart_helm/orbit/proc/docking_hatches()
	var/list/found = list()
	var/datum/craft/S = helm_craft()
	var/datum/craft_body/turfs/spacecraft/B = S ? S.body : null
	if (!B)
		return found
	for (var/obj/structure/habitat_core/C in B.cores)
		if (QDELETED(C) || C.z != z)
			continue
		for (var/d in cardinal)
			var/turf/T = get_step(get_step(C, d), d)
			if (!T || !(storey_locate(/obj/structure/simple_door/habitat_hatch, T, C)))
				continue
			var/turf/out = get_step(T, d)
			// Not space alone: lying hatch to hatch, a port's hatch is beyond it.
			if (!out || B.contains(out))
				continue
			found += list(list("[T.x - x],[T.y - y][C.storey_fitting ? ",[C.storey_fitting]" : ""]", "[C.kind] module, [docking_view_side(d)] hatch", T, d, C.storey_fitting))
	return found

// The way out of a port's hatch: away from the one module it is fitted on.
// Unlike the port's own outward(), this still answers with a hull lying
// hatch to hatch against it. 0 for a port on a hatch between two modules.
/// Returns the direction out of port P's hatch, or 0 when it is no outer hatch.
/proc/docking_view_port_way(obj/structure/docking_port/P)
	var/turf/T = P.loc
	if (!isturf(T) || !(storey_locate(/obj/structure/simple_door/habitat_hatch, T, P)))
		return 0
	var/way = 0
	for (var/d in cardinal)
		var/back = turn(d, 180)
		var/turf/inside = get_step(get_step(T, back), back)
		if (inside && (storey_locate(/obj/structure/habitat_core, inside, P)))
			if (way)
				return 0
			way = d
	return way

// A port she could close: on her plane, not her own, with a way out to
// space. list(id, name, the tile her hatch must stand on, the way her hatch
// must face, port).
/// Returns the docking ports within range of the spacecraft, nearest first.
/obj/structure/chart_helm/orbit/proc/docking_ports_near()
	var/list/found = list()
	var/datum/craft/S = helm_craft()
	var/datum/craft_body/B = S ? S.body : null
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (QDELETED(P) || !isturf(P.loc) || P.z != z || get_dist(P, src) > DOCKING_VIEW_RANGE || (B && B.contains(P.loc)))
			continue
		var/d = docking_view_port_way(P)
		if (!d)
			continue
		var/owner = P.owner()
		found += list(list(P.port_id || "[P.x],[P.y]", owner ? "[party_train_party_name(owner)], [docking_view_side(d)] port" : "[docking_view_side(d)] port", get_step(P.loc, d), turn(d, 180), P))
	for (var/i in 2 to length(found))
		var/list/row = found[i]
		var/j = i - 1
		while (j >= 1)
			var/list/other = found[j]
			if (get_dist(other[3], src) <= get_dist(row[3], src))
				break
			found[j + 1] = other
			j--
		found[j + 1] = row
	if (length(found) > DOCKING_VIEW_SITES)
		found.Cut(DOCKING_VIEW_SITES + 1)
	return found

/// Returns the docking reading of the spacecraft for user, from her hatch hatch_id to the port port_id.
/obj/structure/chart_helm/orbit/proc/docking_reading(mob/user, hatch_id = null, port_id = null)
	var/datum/craft/S = helm_craft()
	var/list/v = thruster_velocity()
	var/vx = v[1]
	var/vy = v[2]
	var/list/reading = list(
		"kind" = "ship",
		"name" = S ? S.name : name,
		"propellant" = round(propellant, 0.1),
		"tank" = spacecraft_tank_units(),
		"heading" = 0,
		"spin" = 0,
		"vx" = vx,
		"vy" = vy,
		"speed" = abs(vx) + abs(vy),
		"ox" = 0,
		"oy" = 0,
		"square" = 0,
		"burn" = round(spacecraft_thruster_tile_burn() * thruster_burn_factor(), 0.01),
		"run" = thrust_left,
		"pace" = spacecraft_paces()[thrust_pace],
		"auto" = autodock ? autodock.doing() : "",
		"auto_why" = (autodock && !autodock.running()) ? autodock.reason : "",
	)
	var/list/hatches = list()
	var/list/mine = null
	for (var/list/H in docking_hatches())
		var/turf/T = H[3]
		var/list/row = list("id" = H[1], "name" = H[2], "side" = H[4], "dx" = T.x - x, "dy" = T.y - y, "deck" = H[5])
		hatches += list(row)
		if (H[1] == hatch_id || (!mine && !hatch_id))
			mine = row
	if (!mine && length(hatches))
		mine = hatches[1]
	reading["hatches"] = hatches
	reading["hatch"] = mine
	var/list/ports = list()
	var/list/chosen = null
	reading["at"] = list(x + (mine ? mine["dx"] : 0), y + (mine ? mine["dy"] : 0))
	var/obj/structure/docking_port/port = null
	var/obj/structure/docking_port/first_port = null
	var/hx = x + (mine ? mine["dx"] : 0)
	var/hy = y + (mine ? mine["dy"] : 0)
	for (var/list/P in docking_ports_near())
		var/turf/T = P[3]
		var/obj/structure/docking_port/D = P[5]
		var/list/sol = docking_view_solution(hx, hy, vx, vy, T.x, T.y)
		var/list/row = list("id" = P[1], "name" = P[2], "side" = P[4], "dx" = sol[1], "dy" = sol[2], "range" = round(sol[3], 0.1), "closing" = round(sol[4], 0.01),
			"welcome" = (D.welcomes(party) || D.owner() == party) ? 1 : 0, "deck" = D.storey_fitting)
		ports += list(row)
		if (!first_port)
			first_port = D
		if (P[1] == port_id || (!chosen && !port_id))
			chosen = row
			port = D
	if (!chosen && length(ports))
		chosen = ports[1]
		port = first_port
	reading["targets"] = ports
	reading["target"] = chosen
	// The needles, while her hatch faces the way the port wants.
	reading["guide"] = (port && mine && mine["side"] == chosen["side"] && mine["deck"] == chosen["deck"]) ? port.approach_guidance(hx, hy, vx, vy) : null
	// The helm's place in the scope: the picture is centred on her hatch.
	reading["helm"] = list(-(mine ? mine["dx"] : 0), -(mine ? mine["dy"] : 0))
	var/list/lamps = list()
	if (chosen && mine)
		lamps += list(list("REST", (thrust_left <= 0 && !autodock_running()) ? 1 : 0, "Her thrusters are still firing."))
		lamps += list(list("FACING", mine["side"] == chosen["side"] ? 1 : 0, "Her [docking_view_side(mine["side"])] hatch cannot meet this port: it wants a hatch facing [docking_view_side(chosen["side"])]."))
		var/same_deck = mine["deck"] == chosen["deck"]
		lamps += list(list("LINED UP", (same_deck && !chosen["dx"] && !chosen["dy"]) ? 1 : 0, same_deck ? "Bring her hatch onto the marked tile, hard against the port." : "This port is on another deck. Choose a hatch on the port's deck."))
		lamps += list(list("WELCOME", chosen["welcome"], "This port does not welcome your party."))
		var/turned = port ? orbit_attitude_docking_refusal(port.owner()) : null
		lamps += list(list("STEADY", turned ? 0 : 1, turned || ""))
	reading["lamps"] = lamps
	// Latched to a port (spacecraft_docking.dm).
	reading["docked"] = length(docked_ports()) ? 1 : 0
	var/why = thrust_refusal()
	// Firing already is no fault: the buttons simply wait for her to stop.
	reading["dead"] = (why && thrust_left <= 0) ? "[capitalize(why)]." : ""
	var/list/warn = list()
	if (propellant < spacecraft_tank_units() * 0.15)
		warn += "Propellant low"
	if (length(fault))
		warn += "She cannot fly as she is: [fault]"
	var/list/guide = reading["guide"]
	if (guide && guide["lit"] && guide["fast"])
		warn += "Closing too fast: [guide["limit"]] m/s is the most this near the port"
	if (guide && guide["lit"] && guide["off"])
		warn += "Off the corridor"
	reading["warn"] = warn
	return reading

// ---------------------------------------------------------------- the view

/datum/docking_view
	var/mob/living/human/viewer = null
	var/obj/structure/orbit_pod/pod = null
	var/obj/structure/chart_helm/orbit/helm = null
	// Where the viewer works from when not at the pod itself: a console or a steward.
	var/atom/anchor = null
	var/site_id = null
	var/hatch_id = null
	var/timer = null
	// The pod's sites as last looked for: found again with each picture of the scope.
	var/list/sites = null
	var/readings = 0
	var/last_order = -100

/datum/docking_view/Destroy()
	if (timer)
		deltimer(timer)
		timer = null
	var/list/open = docking_views()
	if (viewer && open[viewer] == src)
		open -= viewer
	viewer = null
	sites = null
	pod = null
	helm = null
	anchor = null
	return ..()

/// Returns the craft this view watches: the pod or the helm.
/datum/docking_view/proc/craft()
	return pod || helm

// The viewer must stay where they could work the thrusters by hand: clamped to
// the pod or beside it, beside the console they opened it from, or at the helm.
/// Returns TRUE while the viewer may keep reading and flying from this view.
/datum/docking_view/proc/usable()
	var/obj/structure/S = craft()
	if (!viewer || QDELETED(viewer) || !viewer.client || viewer.stat != CONSCIOUS || !S || QDELETED(S) || !isturf(S.loc))
		return FALSE
	if (pod)
		if (viewer == pod.buckled_mob)
			return TRUE
		var/atom/near = anchor || pod
		return !QDELETED(near) && near.z == viewer.z && within_reach(viewer, near) && pod.z == near.z
	return viewer.z == helm.z && within_reach(viewer, helm)

/// Returns what the window shows now, with the scope's picture when scan is set.
/datum/docking_view/proc/reading(scan = FALSE)
	if (pod && (scan || !sites))
		sites = pod.docking_sites()
	var/list/reading = pod ? pod.docking_reading(viewer, site_id, sites) : helm.docking_reading(viewer, hatch_id, site_id)
	if (scan)
		var/turf/centre = get_turf(craft())
		var/datum/craft/ship = helm ? helm.helm_craft() : null
		var/list/hatch = reading["hatch"]
		if (helm && hatch)
			centre = locate(helm.x + hatch["dx"], helm.y + hatch["dy"], helm.z)
		reading["scan"] = docking_view_scan(centre, DOCKING_VIEW_RADIUS, ship ? ship.body : null)
		reading["bodies"] = docking_view_bodies(centre, DOCKING_VIEW_RADIUS, pod)
		reading["radius"] = DOCKING_VIEW_RADIUS
		reading["sc"] = centre ? list(centre.x, centre.y) : list(0, 0)
	return reading

/// Sends a reading to the window.
/datum/docking_view/proc/send(scan = FALSE)
	viewer << output(list2params(list(json_encode(reading(scan)))), "[DOCKING_VIEW_WINDOW].browser:dvData")

/// Shows a line of text in the window.
/datum/docking_view/proc/say(text)
	viewer << output(list2params(list("[text]")), "[DOCKING_VIEW_WINDOW].browser:dvSay")

/// The timed reading: sends one and waits for the next, or shuts the view.
/datum/docking_view/proc/tick()
	timer = null
	if (!usable())
		if (viewer && viewer.client)
			show_browse(viewer, null, "window=[DOCKING_VIEW_WINDOW]")
		qdel(src)
		return
	send(readings % DOCKING_VIEW_SCAN_EVERY == 0)
	readings++
	timer = addtimer(CALLBACK(src, PROC_REF(tick)), DOCKING_VIEW_STEP, TIMER_STOPPABLE)

// Opens the view on a pod or an orbital helm. anchor is the console or
// steward the pod is flown from, when not from the pod itself.
/// Opens the docking view of craft for H. Returns TRUE when the window opened.
/proc/docking_view_open(mob/living/human/H, obj/structure/craft, atom/anchor = null)
	if (!istype(H) || !H.client || QDELETED(craft))
		return FALSE
	var/list/open = docking_views()
	var/datum/docking_view/old = open[H]
	if (old)
		qdel(old)
	var/datum/docking_view/V = new
	V.viewer = H
	V.anchor = anchor
	if (istype(craft, /obj/structure/orbit_pod))
		V.pod = craft
	else if (istype(craft, /obj/structure/chart_helm/orbit))
		V.helm = craft
	if (!V.craft() || !V.usable())
		qdel(V)
		return FALSE
	open[H] = V
	var/list/data = list("REF" = "\ref[V]", "FIRST" = V.reading(TRUE))
	show_browse(H, replacetext(docking_view_page(), "@@DATA@@", json_encode(data)), "window=[DOCKING_VIEW_WINDOW];size=980x680")
	onclose(H, DOCKING_VIEW_WINDOW, V)
	V.readings = 1
	V.timer = addtimer(CALLBACK(V, TYPE_PROC_REF(/datum/docking_view, tick)), DOCKING_VIEW_STEP, TIMER_STOPPABLE)
	return TRUE

/datum/docking_view/Topic(href, list/href_list)
	var/mob/living/human/H = usr
	if (H != viewer || docking_views()[H] != src)
		return
	if (href_list["close"])
		qdel(src)
		return
	var/order = href_list["dv"]
	if (!order || !usable())
		return
	var/value = href_list["v"]
	// Choosing what to read against costs nothing and is never held back.
	if (order == "site" || order == "hatch")
		if (!istext(value) || length(value) > 40)
			return
		if (order == "site")
			site_id = value
		else
			hatch_id = value
		send(TRUE)
		return
	if (world.time < last_order + DOCKING_VIEW_ORDER_GAP)
		return
	last_order = world.time
	var/why = pod ? pod_order(H, order, value) : helm_order(H, order, value)
	say(why ? "[why]" : "")
	send()

// Orders to a pod: push (n, e, s, w along the plane or f ahead), with v2 the
// pixels a second; turn by degrees; face a heading; square to the nearest of
// the four; brake.
/// Carries out a pod order from the window. Returns a refusal text or null.
/datum/docking_view/proc/pod_order(mob/living/human/H, order, value)
	var/list/ways = list("n" = 0, "e" = 90, "s" = 180, "w" = 270)
	switch (order)
		if ("push", "nudge")
			var/px = order == "push" ? orbit_pod_key_push() : 2
			if (value == "f")
				return pod.push(px, null, H)
			if (value in ways)
				return pod.push(px, ways[value], H)
		if ("turn")
			var/deg = text2num(value)
			if (isnum(deg) && abs(deg) <= 90)
				return pod.rcs_turn(deg, H)
		if ("face")
			var/heading = text2num(value)
			if (isnum(heading))
				return pod.face(orbit_heading_normal(heading), H)
		if ("square")
			return pod.face(orbit_heading_normal(round(pod.orbit_heading, 90)), H)
		if ("brake")
			return pod.brake(null, H)
	return "The thrusters make nothing of that."

// Orders to a spacecraft: a tile on her thrusters, n, e, s or w; the pace they
// fire at; the collar; and her autopilot, on or off.
/// Carries out a helm order from the window. Returns a refusal text or null.
/datum/docking_view/proc/helm_order(mob/living/human/H, order, value)
	var/list/ways = list("n" = NORTH, "e" = EAST, "s" = SOUTH, "w" = WEST)
	helm.party = party_train_party_of(H)
	if (order == "pace")
		helm.next_pace()
		return null
	// Fly herself in or out, or give her back.
	if (order == "auto")
		if (helm.autodock_running())
			helm.autodock_manual()
			return null
		var/no = length(helm.docked_ports()) ? helm.autodock_out(H) : helm.autodock_in(H, site_id)
		return no ? "[capitalize(no)]." : null
	// The collar (spacecraft_docking.dm): latch on, or let go.
	if (order == "dock")
		var/refused = length(helm.docked_ports()) ? helm.undock(H) : helm.hard_dock(H)
		return refused ? "[capitalize(refused)]." : null
	if (order != "push" || !(value in ways))
		return "Her thrusters make nothing of that."
	var/why = helm.thrust(ways[value], 1)
	if (why)
		return "[capitalize(why)]."
	return null

#undef DOCKING_VIEW_WINDOW
#undef DOCKING_VIEW_STEP
#undef DOCKING_VIEW_SCAN_EVERY
#undef DOCKING_VIEW_RADIUS
#undef DOCKING_VIEW_RANGE
#undef DOCKING_VIEW_SITES
#undef DOCKING_VIEW_ORDER_GAP
#undef DOCKING_VIEW_PX

// ---------------------------------------------------------------- the context display
// A thin adapter so the context display (code/modules/mfd/context_mfd.dm)
// follows a character into a pod or onto an orbital helm: a DOCK page with
// the docking view's own reading, and OPEN for the docking view itself, which
// stays the one place the thrusters are worked; and a TRAFFIC page
// (space_traffic/space_traffic_page.dm). Kind "spacecraft".

/obj/structure/orbit_pod/mfd_kind()
	return "spacecraft"

// Clamped to the pod, or where its RCS can be worked by hand.
/obj/structure/orbit_pod/mfd_usable(mob/user)
	if (!istype(user, /mob/living/human) || user.stat != CONSCIOUS || QDELETED(src) || !isturf(loc))
		return FALSE
	return user == buckled_mob || (user.z == z && within_reach(user, src))

/obj/structure/orbit_pod/mfd_pages(mob/user)
	return mfd_usable(user) ? list("DOCK", "TRAFFIC") : null

/obj/structure/orbit_pod/mfd_title(mob/user)
	return "[name]"

/obj/structure/orbit_pod/mfd_reading(page, mob/user, datum/mfd/view)
	if (page == "TRAFFIC" && mfd_usable(user))
		return space_traffic_reading()
	if (page != "DOCK" || !mfd_usable(user))
		return list()
	var/list/R = docking_reading(user)
	R["clamped"] = user == buckled_mob ? 1 : 0
	R["can_open"] = 1
	return R

/obj/structure/orbit_pod/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || H.restrained())
		return "You cannot work the controls like this."
	if (page == "TRAFFIC" && mfd_usable(user))
		return space_traffic_page_order(order, value, user)
	if (page != "DOCK" || order != "open")
		return "The pod makes nothing of that."
	return docking_view_open(user, src) ? null : "The docking view would not open."

/obj/structure/chart_helm/orbit/mfd_kind()
	return "spacecraft"

// At her helm, as the docking view asks.
/obj/structure/chart_helm/orbit/mfd_usable(mob/user)
	return istype(user, /mob/living/human) && user.stat == CONSCIOUS && !QDELETED(src) && isturf(loc) && user.z == z && within_reach(user, src)

/obj/structure/chart_helm/orbit/mfd_pages(mob/user)
	return mfd_usable(user) ? list("DOCK", "TRAFFIC") : null

/obj/structure/chart_helm/orbit/mfd_title(mob/user)
	var/datum/craft/S = helm_craft()
	return S ? "[S.name]" : "[name]"

/obj/structure/chart_helm/orbit/mfd_reading(page, mob/user, datum/mfd/view)
	if (page == "TRAFFIC" && mfd_usable(user))
		helm_token() // her place on the chart, while she crosses it
		return space_traffic_reading()
	if (page != "DOCK" || !mfd_usable(user))
		return list()
	var/list/R = docking_reading(user)
	var/lanes = in_lanes()
	R["lanes"] = lanes ? 1 : 0
	R["can_open"] = lanes ? 0 : 1
	R["can_auto"] = dock_pilot_offer()
	return R

/obj/structure/chart_helm/orbit/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || H.restrained())
		return "You cannot work the helm like this."
	if (!mfd_usable(user))
		return "She is flown from her helm."
	if (page == "TRAFFIC" || (page == "DOCK" && order == "auto"))
		return space_traffic_page_order(order, value, user)
	if (page != "DOCK" || order != "open")
		return "Her helm makes nothing of that."
	if (in_lanes())
		return "There is nothing near to dock with out here."
	return docking_view_open(user, src) ? null : "The docking view would not open."
