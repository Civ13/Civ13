// ============================================================
// The TRAFFIC page of spacecraft and module pods
// ------------------------------------------------------------
// A page of the context display (docking_view.dm has the DOCK page) for
// whoever stands at a spacecraft's helm or works a pod: what flies and drifts
// round her, north up.
//
// - Her transponder asks and theirs answer: a craft with one gives its name,
//   type, range and closing speed out to SPACE_TRAFFIC_RANGE tiles.
// - Her docking radar sees every hull, rock and satellite within
//   SPACE_TRAFFIC_NEAR tiles, transponder or not.
// - A running radar station that covers her passes on the bare blips it sees.
// - Out in the lanes the page is drawn from the orbit chart, with the asteroid
//   fields and storms on it, a chart square being orbit_chart_tiles() tiles.
//
// Anything whose path meets hers inside COLLISION_SOON seconds lights an amber
// warning, and a red one inside COLLISION_NOW.
//
// The page also carries the last call of the station's traffic control
// (space_tower.dm) with the keys to answer it, the switch of her transponder,
// and for a spacecraft the key that hands her to her docking autopilot.
//
// Nothing here ticks or is saved: the page is worked out when a display reads
// it.
// ============================================================

#define SPACE_TRAFFIC_RANGE 60
#define SPACE_TRAFFIC_NEAR 30
#define SPACE_TRAFFIC_LISTED 12 // contacts the page carries, nearest first
#define COLLISION_SOON 30
#define COLLISION_NOW 10

// ---------------------------------------------------------------- moving

/// Returns the speed of a drifting or flying structure as list(east, north) in tiles a second.
/obj/structure/proc/traffic_velocity()
	var/datum/vehicle_offset/drift/D = orbit_body_drift
	return D ? list(D.vel_x / world.icon_size, D.vel_y / world.icon_size) : list(0, 0)

/// Returns how far the craft's hull reaches from its middle, in tiles.
/obj/structure/proc/traffic_reach()
	return 1

/obj/structure/orbit_pod/traffic_reach()
	return 2.5

/obj/structure/chart_helm/orbit/traffic_velocity()
	if (!in_lanes())
		return thruster_velocity()
	var/n = orbit_chart_tiles()
	return token ? list(token.vx * n, token.vy * n) : list(0, 0)

/obj/structure/chart_helm/orbit/traffic_reach()
	var/datum/craft_body/turfs/B = ship ? ship.body : null
	return B ? max(B.beam_tiles(), B.length_tiles()) / 2 : 2.5

/obj/structure/station_shuttle_hull/traffic_reach()
	return max(width, height) / 2

// Two things moving straight on: list(seconds until they are nearest, how near).
/// Returns when and how near two bodies pass, from their offset and relative speed in tiles and seconds.
/proc/space_closest_approach(dx, dy, vx, vy)
	var/speed = vx * vx + vy * vy
	if (speed < 0.0001)
		return list(0, sqrt(dx * dx + dy * dy))
	var/t = max(0, -(dx * vx + dy * vy) / speed)
	var/x = dx + vx * t
	var/y = dy + vy * t
	return list(t, sqrt(x * x + y * y))

// 0 none, 1 on a path that meets hers, 2 about to.
/// Returns how grave a collision warning is for a body offset and moving that way against her, both hulls reaching reach tiles together.
/proc/space_collision_level(dx, dy, vx, vy, reach)
	if (abs(vx) + abs(vy) < 0.05)
		return 0
	var/list/pass = space_closest_approach(dx, dy, vx, vy)
	if (pass[2] > reach || pass[1] > COLLISION_SOON)
		return 0
	return pass[1] <= COLLISION_NOW ? 2 : 1

// ---------------------------------------------------------------- what she sees

/// Returns how far the craft's TRAFFIC page reaches, in tiles.
/obj/structure/proc/space_traffic_range()
	return SPACE_TRAFFIC_RANGE

/obj/structure/chart_helm/orbit/space_traffic_range()
	return in_lanes() ? SPACE_RADAR_RANGE : SPACE_TRAFFIC_RANGE

/// Returns TRUE when a running radar station sees both this craft and craft A.
/obj/structure/proc/space_radar_shares(obj/structure/A)
	for (var/obj/structure/radar_station/S in radar_stations())
		if (!QDELETED(S) && S.on && S.scope_seen && S.scope_seen[src] && S.scope_seen[A])
			return TRUE
	return FALSE

// Each as list("name", "type", "dx", "dy" (tiles east and north of her),
// "dist", "closing", "vx", "vy", "bare", "plan", "level"), nearest first.
/// Returns the craft this craft's TRAFFIC page shows.
/obj/structure/proc/space_traffic_contacts()
	. = list()
	var/list/at = traffic_at()
	if (!at)
		return
	var/list/mine = traffic_velocity()
	var/asks = !!transponder()
	var/list/near = space_traffic_near(at[1], at[2], traffic_z(), space_traffic_range())
	near -= src
	sortTim(near, /proc/cmp_numeric_asc, TRUE)
	for (var/obj/structure/A in near)
		if (length(.) >= SPACE_TRAFFIC_LISTED)
			break
		var/list/there = A.traffic_at()
		var/dx = there[1] - at[1]
		var/dy = there[2] - at[2]
		var/dist = sqrt(dx * dx + dy * dy)
		var/list/reply = asks ? A.transponder_reply() : null
		if (!reply && dist > SPACE_TRAFFIC_NEAR && !space_radar_shares(A))
			continue
		var/list/theirs = A.traffic_velocity()
		var/vx = theirs[1] - mine[1]
		var/vy = theirs[2] - mine[2]
		. += list(list(
			"name" = reply ? A.traffic_name(traffic_side()) : "Unidentified",
			"type" = reply ? reply[1] : "",
			"dx" = round(dx, 0.1), "dy" = round(dy, 0.1), "dist" = round(dist),
			"closing" = dist > 0 ? round(-(vx * dx + vy * dy) / dist, 0.1) : 0,
			"vx" = round(theirs[1], 0.1), "vy" = round(theirs[2], 0.1),
			"bare" = reply ? 0 : 1,
			"plan" = reply ? A.traffic_plan() : "",
			"level" = space_collision_level(dx, dy, vx, vy, traffic_reach() + A.traffic_reach())))

// Each as list(dx, dy, radius, kind, level).
/// Returns the rocks and satellites this craft's docking radar sees.
/obj/structure/proc/space_traffic_rocks()
	. = list()
	var/list/at = traffic_at()
	if (!at)
		return
	var/list/mine = traffic_velocity()
	for (var/obj/structure/S in space_debris_near(at[1], at[2], traffic_z(), SPACE_TRAFFIC_NEAR))
		var/dx = S.x - at[1]
		var/dy = S.y - at[2]
		var/list/theirs = S.traffic_velocity()
		. += list(list(round(dx, 0.1), round(dy, 0.1), S.traffic_reach(), istype(S, /obj/structure/orbit_satellite) ? "sat" : "rock",
			space_collision_level(dx, dy, theirs[1] - mine[1], theirs[2] - mine[2], traffic_reach() + S.traffic_reach())))

// Off a station: its modules, as squares. Each as list(dx, dy, radius).
/// Returns the station modules round this craft, other than her own.
/obj/structure/proc/space_traffic_modules()
	. = list()
	var/list/at = traffic_at()
	var/reach = space_traffic_range()
	for (var/obj/structure/habitat_core/C in habitat_cores)
		if (QDELETED(C) || C.z != traffic_z() || C.storey_fitting || space_traffic_own(C))
			continue
		var/dx = C.x - at[1]
		var/dy = C.y - at[2]
		if (max(abs(dx), abs(dy)) <= reach)
			. += list(list(round(dx, 0.1), round(dy, 0.1), HABITAT_MODULE_RADIUS + 0.5))

/// Returns TRUE when habitat core C is part of this craft.
/obj/structure/proc/space_traffic_own(obj/structure/habitat_core/C)
	return FALSE

/obj/structure/chart_helm/orbit/space_traffic_own(obj/structure/habitat_core/C)
	var/datum/craft_body/turfs/spacecraft/B = ship ? ship.body : null
	return B && (C in B.cores)

/// Returns the lit docking corridors near this craft, each as list(dx1, dy1, dx2, dy2, port name).
/obj/structure/proc/space_traffic_corridors()
	. = list()
	var/list/at = traffic_at()
	var/reach = space_traffic_range()
	for (var/list/C in space_corridors(orbit_world() ? src : null))
		if (max(abs(C[1] - at[1]), abs(C[2] - at[2])) <= reach)
			. += list(list(round(C[1] - at[1], 0.1), round(C[2] - at[2], 0.1), round(C[3] - at[1], 0.1), round(C[4] - at[2], 0.1), C[5]))

// The chart's asteroid fields and storms, while she crosses it. Each as
// list(dx, dy, radius, name, level).
/// Returns the chart hazards round this craft in the lanes.
/obj/structure/proc/space_traffic_hazards()
	return list()

/obj/structure/chart_helm/orbit/space_traffic_hazards()
	. = list()
	if (!in_lanes() || !helm_token() || !token.chart)
		return
	var/n = orbit_chart_tiles()
	var/reach = SPACE_RADAR_RANGE / n
	var/list/mine = traffic_velocity()
	for (var/datum/chart_hazard/H in token.chart.hazards)
		var/dx = H.x - token.x
		var/dy = H.y - token.y
		if (max(abs(dx), abs(dy)) - H.radius > reach)
			continue
		var/inside = H.covers(token.x, token.y)
		var/level = inside ? 2 : space_collision_level(dx * n, dy * n, -mine[1], -mine[2], H.radius * n)
		. += list(list(round(dx * n), round(dy * n), round((H.radius + 0.5) * n), "[H.name]", level))

// ---------------------------------------------------------------- the reading

/// Returns the TRAFFIC page reading of a spacecraft or a pod.
/obj/structure/proc/space_traffic_reading()
	var/list/contacts = space_traffic_contacts()
	var/list/rocks = space_traffic_rocks()
	var/list/hazards = space_traffic_hazards()
	var/worst = 0
	var/words = ""
	for (var/list/C in contacts)
		if (C["level"] > worst)
			worst = C["level"]
			words = "[C["bare"] ? "An unidentified craft" : capitalize(C["name"])], [C["dist"]] m off, is on a path that meets hers"
	for (var/list/D in rocks)
		if (D[5] > worst)
			worst = D[5]
			words = "A [D[4] == "sat" ? "satellite" : "rock"], [round(sqrt(D[1] * D[1] + D[2] * D[2]))] m off, is on a path that meets hers"
	for (var/list/Z in hazards)
		if (Z[5] > worst)
			worst = Z[5]
			words = Z[5] == 2 ? "She is in the [Z[4]]" : "The [Z[4]] lies on her course"
	traffic_call_stands()
	var/list/v = traffic_velocity()
	var/obj/structure/docking_port/given = tower_given_port()
	return list(
		"xpdr" = transponder() ? "on" : (space_transponder_box(src) ? "off" : "none"),
		"range" = space_traffic_range(),
		"near" = SPACE_TRAFFIC_NEAR,
		"vx" = round(v[1], 0.1), "vy" = round(v[2], 0.1),
		"contacts" = contacts,
		"rocks" = rocks,
		"hazards" = hazards,
		"modules" = space_traffic_modules(),
		"corridors" = space_traffic_corridors(),
		"alert" = worst,
		"alert_words" = words,
		"call" = tower_call,
		"answer" = tower_answer,
		"tower" = !!traffic_tower(),
		"port" = given ? given.approach_label() : "",
		"plan" = traffic_plan(),
		"auto" = traffic_doing(),
		"can_auto" = dock_pilot_offer())

// "" when she has no docking autopilot (a pod), else what its key does now.
/// Returns what this craft's autopilot key does: "in", "out", "stop" or "".
/obj/structure/proc/dock_pilot_offer()
	return ""

/obj/structure/chart_helm/orbit/dock_pilot_offer()
	if (autodock_running())
		return "stop"
	if (in_lanes())
		return ""
	return length(docked_ports()) ? "out" : "in"

/// Carries out an order from the TRAFFIC page. Returns a refusal text or null.
/obj/structure/proc/space_traffic_page_order(order, value, mob/user)
	switch (order)
		if ("answer")
			return traffic_answer(value, user)
		if ("xpdr")
			if (!space_transponder_box(src))
				return "No transponder is fitted. Use one on the helm or the pod."
			transponder_switch(!transponder())
			return null
	return "It makes nothing of that."

/obj/structure/chart_helm/orbit/space_traffic_page_order(order, value, mob/user)
	if (order != "auto")
		return ..()
	party = party_train_party_of(user)
	if (autodock_running())
		autodock_manual()
		return null
	. = length(docked_ports()) ? autodock_out(user) : autodock_in(user)
	return . ? "[capitalize(.)]." : null

#undef SPACE_TRAFFIC_RANGE
#undef SPACE_TRAFFIC_NEAR
#undef SPACE_TRAFFIC_LISTED
#undef COLLISION_SOON
#undef COLLISION_NOW
