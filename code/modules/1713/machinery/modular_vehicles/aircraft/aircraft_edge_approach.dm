// ============================================================
// Planes nearing a linked map edge (persistence/edge_approach.dm)
// ------------------------------------------------------------
// Where planes fly over the map edges (aircraft_edge.dm), the cockpit radio
// looks ahead along her heading once a second in the air. With the edge
// within edge_approach_range() tiles it names the land her heading leads to,
// sends word ahead so a sleeping land wakes before she arrives, and checks
// what would stop her at the edge: a tow line, too little fuel for the
// flight, a land closed to arrivals. The pilot is told when that changes,
// and the cockpit's ILS dial shows it (hud_aircraft.dm).
// ============================================================

/obj/structure/vehicleparts/axis/aircraft
	// What lies ahead over the edge, for the pilot and the HUD, or null:
	// list("place", "state" READY / WAKING / CLOSED, "eta", "why", "tiles", "id").
	var/tmp/list/air_approach = null
	// The last place and state the pilot was told of.
	var/tmp/air_approach_told = null

// The plane's footprint as list(min x, min y, max x, max y), or null.
/// Returns the bounding box of the aircraft's frames, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/air_approach_bounds()
	var/list/B = null
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		if (!T)
			continue
		if (!B)
			B = list(T.x, T.y, T.x, T.y)
			continue
		B[1] = min(B[1], T.x)
		B[2] = min(B[2], T.y)
		B[3] = max(B[3], T.x)
		B[4] = max(B[4], T.y)
	return B

// Once a second in the air (flight_watch_tick): what lies ahead over the edge.
/// Updates what lies ahead of the aircraft toward the edge of the land.
/obj/structure/vehicleparts/axis/aircraft/proc/air_approach_tick()
	if (!airborne() || !air_edge_travel_on() || air_crossing_asking)
		air_approach = null
		return
	var/side = air_edge_side(reverse ? OPPOSITE_DIR(dir) : dir)
	var/list/B = air_approach_bounds()
	if (!side || !B)
		air_approach = null
		return
	var/tiles = edge_approach_distance(B, side)
	if (tiles > edge_approach_range())
		air_approach = null
		air_approach_told = null
		return
	var/list/route = air_edge_route(shard_group.region, side, flight_plan_along(side, sea_edge_along(side, (B[1] + B[3]) / 2, (B[2] + B[4]) / 2)))
	var/list/S
	if (!islist(route))
		S = list("place" = "The edge", "state" = "CLOSED", "eta" = 0, "why" = route, "id" = null)
	else
		edge_approach_warm(route[1])
		S = edge_approach_state(route[1])
		S["id"] = route[1]
		var/why = air_approach_refusal(route)
		if (why && S["state"] != "CLOSED")
			S["state"] = "CLOSED"
			S["why"] = why
	S["tiles"] = tiles
	air_approach = S
	var/told = "[S["place"]] [S["state"]] [S["why"]]"
	if (told != air_approach_told)
		air_approach_told = told
		pilot_message(S["state"] == "CLOSED" ? SPAN_WARNING(islist(route) ? edge_approach_text(S, tiles) : "The edge of the land is [tiles] tile\s ahead, and you cannot fly on: [S["why"]]. Turn before you reach it.") : SPAN_NOTICE(edge_approach_text(S, tiles)))

// What would stop her flying over the edge on this route, or null. The
// crew's own checks still run at the edge.
/// Returns the reason the aircraft cannot make the flight along route, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/air_approach_refusal(list/route)
	if (tow_in || tow_out)
		return "cast off the tow line first"
	var/need = air_crossing_fuel_need(route[4], driver)
	if (!air_crossing_fuel(need))
		return "she has too little fuel for the flight: it needs about [need] units plus a reserve to fly on after arrival"
	for (var/mob/living/M in transporting)
		if (!ishuman(M))
			return "she cannot fly that far with [M] aboard"
	return null

// What the HUD shows, or null with no edge ahead.
/// Returns the current edge approach reading, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/edge_approach_reading()
	return air_approach

// The lands a pilot can call ahead to from the ILS menu (edge_approach.dm):
// over each edge, from where she stands along it. label => region id.
/// Returns the lands beyond this land's edges that the aircraft could fly on to, label => id.
/obj/structure/vehicleparts/axis/aircraft/proc/air_call_ahead_places()
	. = list()
	if (!air_edge_travel_on())
		return
	var/list/B = air_approach_bounds()
	if (!B)
		return
	var/cx = (B[1] + B[3]) / 2
	var/cy = (B[2] + B[4]) / 2
	for (var/side in list("north", "east", "south", "west"))
		var/list/route = air_edge_route(shard_group.region, side, sea_edge_along(side, cx, cy))
		if (!islist(route) || route[1] == shard_group.region)
			continue
		.["[sea_edge_place(route[1])], over the [side] edge"] = route[1]
