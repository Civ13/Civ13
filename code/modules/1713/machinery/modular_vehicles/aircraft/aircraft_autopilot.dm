// ============================================================
// The autopilot: approaches, landings and flight plans
// ------------------------------------------------------------
// Approach mode (aircraft_ils.dm) couples the autopilot to a tuned approach:
// a runway's own or a localizer's (aircraft_runways.dm). From anywhere in the
// land it flies her round to the approach at cruise height, out to an
// intercept point on the centreline, turns her down it, captures the course,
// slows to landing gear, follows the glide path, flares at minimums and lands
// on the runway, braking to a stop. If she is not down by the end of the
// runway it goes around and tries again, twice at most.
//
// A flight plan chains that to the map edges: pick a runway here or in
// another land, and the autopilot flies her across each land to the stretch
// of edge that leads on toward it (aircraft_edge.dm), over the edge, and in
// the last land down the approach to that runway. The plan rides in her
// crossing record (aircraft_crossing.dm), so it carries on after each
// crossing. Setting it up reckons the fuel for the whole trip and warns when
// the tank will not cover it.
//
// The autopilot steers with the control column's own turns and throttle, so
// it flies only with a pilot at the controls. Climb, Descend or a turn of
// the pilot's own takes the controls back. Everything here runs on the
// movement loop's own steps and the once-a-second flight watch.
// ============================================================

// Tiles out along the centreline the autopilot joins the approach at.
#define AUTOPILOT_INTERCEPT 24
// Join the course straight away when already pointing down it this far out.
#define AUTOPILOT_JOIN_MIN 10
// Tiles of slack when lining up on a point before turning toward it.
#define AUTOPILOT_LEAD 2
// Height the autopilot crosses the land at, over the rooftops.
#define AUTOPILOT_CRUISE_HEIGHT (AIRCRAFT_SURFACE_CEILING + 2)
// Go-arounds before the autopilot hands the landing back.
#define AUTOPILOT_GO_AROUNDS 2
// Borders a flight plan may cross.
#define FLIGHT_PLAN_LEGS_MAX 8
// Tiles a land is reckoned across when it has not told its size.
#define FLIGHT_PLAN_LAND_GUESS 300
// Extra tiles reckoned for flying round to an approach and down it.
#define FLIGHT_PLAN_APPROACH_TILES (AUTOPILOT_INTERCEPT * 3)

/obj/structure/vehicleparts/axis/aircraft
	// The flight plan being flown, or null:
	// list("to" = region or null here, "place", "runway" = approach name,
	// "land" = landing dir, "tx", "ty" = touchdown, "legs" = list(list(region, side, fraction))).
	var/tmp/list/flight_plan = null
	// The heading the autopilot last left her on: any other means the pilot turned.
	var/tmp/autopilot_dir = null
	// The height a flight plan's leg last left her at: any other means the pilot climbed or descended.
	var/tmp/autopilot_height = null
	var/tmp/autopilot_go_arounds = 0

// ---------------------------------------------------------------- controls

/// Notes the heading the autopilot takes over on.
/obj/structure/vehicleparts/axis/aircraft/proc/autopilot_engaged()
	autopilot_dir = dir
	autopilot_go_arounds = 0

// TRUE when the pilot has turned her since the autopilot last did: the
// autopilot lets go of everything.
/// Returns TRUE and disconnects the autopilot when the pilot turned the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/autopilot_overridden()
	if (!driver)
		if (ils_coupled || flight_plan)
			flight_plan_clear()
			ils_disconnect("The autopilot lets go: nobody is at the controls.")
		return TRUE
	if (isnull(autopilot_dir) || dir == autopilot_dir)
		return FALSE
	var/was = ils_coupled || flight_plan
	flight_plan_clear()
	ils_disconnect()
	if (was)
		pilot_message(SPAN_WARNING("The autopilot disconnects: you turned her yourself."))
	return TRUE

// Turns her one step toward heading want, with the control column's own turn.
/// Turns the aircraft toward direction want. Returns TRUE when she already heads that way.
/obj/structure/vehicleparts/axis/aircraft/proc/autopilot_turn(want)
	var/now = ils_heading()
	if (now == want)
		return TRUE
	if (!wheel || !driver)
		return FALSE
	if (wheel.turndir(driver, want == TURN_RIGHT(now) ? "right" : "left"))
		autopilot_dir = dir
	return FALSE

// Sets the throttle to gear, never below a flying speed.
/// Sets the aircraft's gear for the autopilot, between the stall gear and the top gear.
/obj/structure/vehicleparts/axis/aircraft/proc/autopilot_set_gear(gear)
	gear = clamp(gear, stall_gear, top_gear())
	if (currentspeed == gear)
		return
	currentspeed = gear
	vehicle_m_delay = get_speed()

// Sets the height the autopilot flies at; approach mode notes it as its own.
/// Sets the target altitude for the autopilot.
/obj/structure/vehicleparts/axis/aircraft/proc/autopilot_set_height(height)
	target_altitude = clamp(height, ground_level() + 1, aircraft_ceiling())
	autopilot_height = target_altitude
	if (ils_coupled)
		ils_set_target = target_altitude

// ---------------------------------------------------------------- approach

// Before the course is captured: round to the intercept point at cruise
// height, then down the centreline. Works in the approach's own frame:
// along is how far out on the beam, cross how far right of the centreline.
/// Steers the aircraft round to the tuned approach until it captures the course.
/obj/structure/vehicleparts/axis/aircraft/proc/autopilot_position(list/R)
	var/datum/ils_approach/P = ils_tuned_approach()
	var/list/c = ils_centre()
	if (!P || !c)
		return
	var/list/b = P.beam_coords(c[1], c[2])
	var/along = b[1]
	var/cross = b[2]
	var/land = P.landing_dir()
	var/heading = ils_heading()
	// Out beyond the runway's near end.
	var/threshold = P.threshold_along()
	autopilot_set_gear(landing_gear + 1)
	// Already pointing down the course and far enough out: the watch captures it.
	if (heading == land && P.in_beam(along, cross) && abs(cross) <= ILS_CAPTURE_WIDTH && along >= threshold + AUTOPILOT_JOIN_MIN)
		return
	// Round to the approach over the rooftops.
	if (target_altitude < AUTOPILOT_CRUISE_HEIGHT)
		autopilot_set_height(AUTOPILOT_CRUISE_HEIGHT)
	var/want
	if (along < threshold + AUTOPILOT_INTERCEPT - AUTOPILOT_LEAD)
		// Too close in, or past the runway: out along the course first.
		want = P.beam_dir
	else if (abs(cross) > AUTOPILOT_LEAD)
		// Abeam the intercept point: across to the centreline.
		want = cross > 0 ? TURN_LEFT(land) : TURN_RIGHT(land)
	else
		want = land
	autopilot_turn(want)

// Minimums: she slows to landing gear and comes down to the runway.
/// Starts the flare at minimums.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_flare_begin()
	ils_flare = TRUE
	autopilot_set_gear(landing_gear)
	autopilot_set_height(ground_level() + 1)
	pilot_message(SPAN_NOTICE("Minimums: the autopilot flares to land."))

// Each tile of the flare: down onto the runway, or round again if it runs out.
/// Lands the aircraft during the flare, or goes around when the runway runs out.
/obj/structure/vehicleparts/axis/aircraft/proc/ils_flare_step(list/R)
	autopilot_set_gear(landing_gear)
	autopilot_set_height(ground_level() + 1)
	var/down = landing_level()
	if (down && clearance() <= AIRCRAFT_LANDING_CLEARANCE && runway_share(down) >= 0.5 && !clear_at_level(down))
		var/datum/ils_approach/P = ils_tuned_approach()
		var/mob/pilot = driver
		if (descend(pilot) && !airborne())
			currentspeed = 0
			moving = FALSE
			var/arrived = flight_plan ? flight_plan["place"] : null
			flight_plan = null
			pilot_message(SPAN_NOTICE("Touchdown on [P ? P.approach_name() : "the runway"][arrived ? " at [arrived]" : ""]. The autopilot brakes her to a stop and hands back the controls."))
			return
	// Past the end of the runway, or off the course: round again.
	if (!R || !R["signal"] || (!isnull(R["to_touchdown"]) && R["to_touchdown"] < -ILS_APPROACH_RANGE / 2) || (runway_share(down) < 0.5 && !isnull(R["to_touchdown"]) && R["to_touchdown"] < 0))
		autopilot_go_around()

/// Climbs away from a missed landing and flies the approach again, or hands back after too many.
/obj/structure/vehicleparts/axis/aircraft/proc/autopilot_go_around()
	ils_flare = FALSE
	ils_captured = FALSE
	ils_gs_captured = FALSE
	autopilot_go_arounds++
	autopilot_set_gear(landing_gear + 1)
	autopilot_set_height(AUTOPILOT_CRUISE_HEIGHT)
	if (autopilot_go_arounds > AUTOPILOT_GO_AROUNDS)
		flight_plan_clear()
		ils_disconnect("The autopilot could not get her down: it climbs away and hands back the controls.")
		return
	pilot_message(SPAN_WARNING("Going around: the runway ran out. The autopilot climbs away and flies the approach again."))

// ---------------------------------------------------------------- flight plans

// Here, for a flight plan: this land's region, or null without a shard group.
/proc/flight_plan_here()
	return sea_edge_travel_on() ? shard_group.region : null

/// Clears the flight plan, telling the pilot the given text.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_clear(text)
	autopilot_height = null
	if (!flight_plan)
		return
	flight_plan = null
	if (text)
		pilot_message(SPAN_NOTICE(text))

// TRUE when a well formed flight plan of a crossing record.
/// Returns TRUE when the stored flight plan P is valid.
/proc/flight_plan_ok(list/P)
	if (!islist(P) || P.len > 8)
		return FALSE
	if (!isnull(P["to"]) && (!istext(P["to"]) || length(P["to"]) > 32))
		return FALSE
	if (!istext(P["place"]) || length(P["place"]) > 64 || !istext(P["runway"]) || length(P["runway"]) > 12)
		return FALSE
	if (!(P["land"] in cardinal) || !isnum(P["tx"]) || !isnum(P["ty"]) || P["tx"] < 1 || P["ty"] < 1 || P["tx"] > 4000 || P["ty"] > 4000)
		return FALSE
	var/list/legs = P["legs"]
	if (!islist(legs) || legs.len > FLIGHT_PLAN_LEGS_MAX)
		return FALSE
	for (var/entry in legs)
		var/list/L = entry
		if (!islist(L) || L.len != 3 || !istext(L[1]) || length(L[1]) > 32 || !region_edge_dir(L[2]) || !isnum(L[3]) || L[3] < 0 || L[3] > 1)
			return FALSE
	return TRUE

// Each tile in the air with a plan and no approach coupled: across the land
// toward the next edge, or into the approach at the end.
/// Flies the current leg of the flight plan.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_step()
	if (!airborne() || !driver || air_crossing_asking || air_departure_hold?.active())
		return
	// Taken over on her first tile in the air, so taxiing never counts as a turn of the pilot's.
	if (isnull(autopilot_dir))
		autopilot_engaged()
		autopilot_height = target_altitude
	if (autopilot_overridden())
		return
	if (!isnull(autopilot_height) && target_altitude != autopilot_height)
		flight_plan_clear("The autopilot disconnects: you took the controls. The flight plan is cancelled.")
		return
	var/here = flight_plan_here()
	for (var/list/L in flight_plan["legs"])
		if (L[1] == here)
			flight_plan_fly_leg(L[2], L[3])
			return
	if (flight_plan["to"] != here)
		flight_plan_clear("The autopilot is off its flight plan here: it hands back the controls.")
		return
	// The last land: the approach to the runway.
	var/datum/ils_approach/best = null
	var/best_dist = 0
	for (var/datum/ils_approach/P in ils_tunable())
		if (P.approach_name() != flight_plan["runway"] || P.landing_dir() != flight_plan["land"])
			continue
		var/list/G = P.glide_point() || list(P.ox, P.oy)
		var/d = abs(G[1] - flight_plan["tx"]) + abs(G[2] - flight_plan["ty"])
		if (!best || d < best_dist)
			best = P
			best_dist = d
	if (!best)
		flight_plan_clear("[flight_plan["runway"]] is not here any more: the autopilot hands back the controls.")
		return
	ils_tune(best)
	if (!ils_couple(driver))
		flight_plan_clear()

// Across the land to the stretch of edge side at fraction f, at cruise
// height and full throttle, then out over it.
/// Flies the aircraft toward the map edge side at fraction f along it.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_fly_leg(side, f)
	var/list/c = ils_centre()
	if (!c)
		return
	if (target_altitude < AUTOPILOT_CRUISE_HEIGHT)
		autopilot_set_height(AUTOPILOT_CRUISE_HEIGHT)
	autopilot_set_gear(top_gear())
	var/across = side == "north" || side == "south"
	var/length = across ? world.maxx : world.maxy
	var/goal = 1 + f * (length - 1)
	var/now = across ? c[1] : c[2]
	var/want = region_edge_dir(side)
	if (abs(now - goal) > AUTOPILOT_LEAD)
		want = across ? (now < goal ? EAST : WEST) : (now < goal ? NORTH : SOUTH)
	autopilot_turn(want)

// The autopilot holds the planned track out over the sea: a tile or two off it
// at the edge must not carry her past an island land.
/// Returns the fraction along edge side she leaves at: the planned one when the autopilot brought her there, else along, where she is.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_along(side, along)
	var/length = side == "north" || side == "south" ? world.maxx : world.maxy
	for (var/list/L in flight_plan ? flight_plan["legs"] : null)
		if (L[1] == flight_plan_here())
			return L[2] == side && abs(L[3] - along) * (length - 1) <= AUTOPILOT_LEAD + 4 ? L[3] : along
	return along

// Once a second: a plan stopped at the edge turns away and hands back, rather
// than stall there.
/// Turns the aircraft back from an edge the flight plan could not cross.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_tick()
	if (!flight_plan || !edge_blocked || air_crossing_asking || !airborne())
		return
	flight_plan_clear("The autopilot could not fly on over the edge: it turns her back and hands you the controls.")
	if (wheel && driver)
		wheel.turndir(driver, "left")
	autopilot_dir = null

// ---------------------------------------------------------------- planning

// What a land says of its runways and size (aircraft_runways.dm).
/// Returns the runway advert of region id: this land's own, or a peer's.
/proc/flight_plan_advert(id)
	if (id == flight_plan_here())
		return aircraft_runway_advert()
	var/list/peer = shard_group ? shard_group.peers[id] : null
	return islist(peer) ? peer["air_strips"] : null

/// Returns list(width, height) of region id, guessed when it has not said.
/proc/flight_plan_land_size(id)
	var/list/A = flight_plan_advert(id)
	var/list/S = islist(A) ? A["size"] : null
	return islist(S) ? S : list(FLIGHT_PLAN_LAND_GUESS, FLIGHT_PLAN_LAND_GUESS)

// The fractions along an edge worth trying: the middle of each stretch it
// links to, the middle of each island in the ocean over it, and a spread
// along it for the oceans a land is set inside.
/// Returns the fractions along side of region id that a plan tries.
/proc/flight_plan_samples(id, side)
	. = list()
	var/list/sides = world_sea_links[id]
	var/list/stretches = islist(sides) ? sides[side] : null
	if (islist(stretches))
		for (var/dest in stretches)
			var/list/S = stretches[dest]
			. |= round((S[1] + S[2]) / 2, 0.001)
			var/list/O = world_oceans[dest]
			var/list/islands = islist(O) ? world_insets[dest] : null
			for (var/land in islands)
				var/list/X = islands[land]
				var/across = side == "east" || side == "west"
				var/middle = across ? (X[2] + X[4]) / 2 : (X[1] + X[3]) / 2
				. |= round(S[1] + (S[2] - S[1]) * (middle - 1) / (O[across ? 2 : 1] - 1), 0.001)
	for (var/f = 0.1, f < 1, f += 0.2)
		. |= round(f, 0.001)

// The legs from region from to region to, fewest first: list of
// list(region, side, fraction, arrival side, arrival fraction, ocean legs),
// or null when no way over the edges reaches it.
/// Returns the route of edge crossings from one land to another, or null.
/proc/flight_plan_route(origin, goal)
	if (!origin || !goal || origin == goal)
		return null
	var/list/reached = list()
	reached[origin] = TRUE
	var/list/came_by = list()
	var/list/frontier = list(origin)
	for (var/depth = 1 to FLIGHT_PLAN_LEGS_MAX)
		var/list/next = list()
		for (var/cur in frontier)
			for (var/side in list("north", "east", "south", "west"))
				for (var/f in flight_plan_samples(cur, side))
					var/list/route = air_edge_route(cur, side, f)
					if (!islist(route))
						continue
					var/dest = route[1]
					if (reached[dest] || (dest != goal && !(shard_group && shard_group.peers[dest])))
						continue
					reached[dest] = TRUE
					came_by[dest] = list(cur, side, f, route[2], route[3], route[4])
					next += dest
					if (dest == goal)
						var/list/legs = list()
						var/at = goal
						while (at != origin)
							var/list/L = came_by[at]
							legs.Insert(1, list(L))
							at = L[1]
						return legs
		if (!next.len)
			return null
		frontier = next
	return null

// The point along side of a land w by h tiles at fraction f, as list(x, y).
/proc/flight_plan_edge_point(side, f, list/size)
	var/w = size[1]
	var/h = size[2]
	switch (side)
		if ("north")
			return list(1 + f * (w - 1), h)
		if ("south")
			return list(1 + f * (w - 1), 1)
		if ("east")
			return list(w, 1 + f * (h - 1))
	return list(1, 1 + f * (h - 1))

// Tiles flown over land and legs of open sea for a plan from where she is:
// list(tiles, list of ocean legs per crossing).
/// Returns the tiles and ocean legs a flight plan along route to touchdown tx, ty in land dest covers.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_distance(list/route, dest, tx, ty)
	var/list/c = ils_centre() || list(1, 1)
	var/list/at = list(c[1], c[2])
	var/tiles = 0
	var/list/seas = list()
	for (var/i = 1 to length(route))
		var/list/L = route[i]
		var/list/size = L[1] == flight_plan_here() ? list(world.maxx, world.maxy) : flight_plan_land_size(L[1])
		var/list/out = flight_plan_edge_point(L[2], L[3], size)
		tiles += abs(out[1] - at[1]) + abs(out[2] - at[2])
		seas += L[6]
		// In over the next land's edge: the one after this leg, or the destination.
		var/list/N = i < length(route) ? route[i + 1] : null
		at = flight_plan_edge_point(L[4], L[5], flight_plan_land_size(N ? N[1] : dest))
	tiles += abs(tx - at[1]) + abs(ty - at[2]) + FLIGHT_PLAN_APPROACH_TILES
	return list(round(tiles), seas)

// list(fuel needed, fuel held) for a plan of these tiles and ocean legs.
/// Returns the fuel a plan needs and the fuel in the tank.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_fuel(tiles, list/seas)
	// Over land at cruise and full throttle (vehicle_fuel.dm), plus each crossing's charge.
	var/need = engine ? flight_fuel_for_tiles(tiles, TRUE) : 0
	for (var/legs in seas)
		need += engine ? air_crossing_fuel_need(legs, driver) : 0
	return list(round(need, 0.1), round(fuel_left(), 0.1))

// The runways a plan can end on: here, or in a land the edges lead to.
// key => list(region, place or "here", approach name, landing dir, tx, ty, route or null).
/// Returns the runways a flight plan can end on, label => destination.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_destinations()
	var/here = flight_plan_here()
	var/list/by_name = list()
	for (var/datum/ils_approach/P in ils_tunable())
		var/list/G = P.glide_point() || list(P.ox, P.oy)
		var/key = "Here: [P.approach_name()]"
		if (by_name[key])
			key = "[key] #[by_name.len + 1]"
		by_name[key] = list(here, "here", P.approach_name(), P.landing_dir(), G[1], G[2], null)
	if (here)
		for (var/id in shard_group.peers)
			var/list/A = flight_plan_advert(id)
			if (!islist(A) || !length(A["runways"]) || !continent_flight(id))
				continue
			var/list/route = flight_plan_route(here, id)
			if (!route)
				continue
			var/place = sea_edge_place(id)
			for (var/list/W in A["runways"])
				var/key = "[place]: [W[1]] ([route.len] crossing\s)"
				if (by_name[key])
					continue
				by_name[key] = list(id, place, W[1], W[2], W[3], W[4], route)
	return by_name

// The trip to destination D (flight_plan_destinations()): list(tiles over
// land, crossings, fuel needed, fuel held, TRUE when the tank is short, summary).
/// Returns the distance and fuel reckoning of a flight plan to destination D.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_reckon(list/D)
	var/list/route = D[7] || list()
	var/list/distance = flight_plan_distance(route, D[1], D[5], D[6])
	var/list/fuel = flight_plan_fuel(distance[1], distance[2])
	var/summary = "[D[3]] at [D[2] == "here" ? "this land" : D[2]]: about [distance[1]] tiles over land[route.len ? " and [route.len] crossing\s" : ""]. It needs about [fuel[1]] units of fuel; the tank holds [fuel[2]]."
	return list(distance[1], route.len, fuel[1], fuel[2], engine && fuel[1] > fuel[2], summary)

// Sets the plan to destination D, telling user what it will be.
/// Sets the flight plan to destination D for user, with the summary from flight_plan_reckon().
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_apply(list/D, mob/user, summary)
	var/list/legs = list()
	for (var/list/L in (D[7] || list()))
		legs += list(list(L[1], L[2], L[3]))
	flight_plan = list("to" = D[1], "place" = D[2] == "here" ? "this land" : D[2], "runway" = D[3], "land" = D[4], "tx" = D[5], "ty" = D[6], "legs" = legs)
	ils_disconnect()
	autopilot_dir = null
	autopilot_height = null
	to_chat(user, SPAN_NOTICE("Flight plan set: [summary] [airborne() ? "The autopilot has her." : "Take off: the autopilot takes over once she is in the air."]"))
	if (airborne())
		flight_plan_step()

// The plan menu: a runway here, or in a land the edges lead to.
/// Shows user the runways a flight plan can end on, checks fuel and sets the plan.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_plan_menu(mob/user)
	var/list/by_name = flight_plan_destinations()
	if (!by_name.len)
		to_chat(user, SPAN_WARNING("No runway is known here or in any land the edges lead to."))
		return
	var/list/options = list()
	for (var/key in by_name)
		options += key
	var/choice = WWinput(user, "Fly to which runway? The autopilot flies her there and lands once she is in the air.", "Flight plan", "Cancel", options + list("Cancel"))
	if (!choice || choice == "Cancel" || QDELETED(src) || driver != user || !by_name[choice])
		return
	var/list/D = by_name[choice]
	var/list/K = flight_plan_reckon(D)
	if (K[5])
		var/go = WWinput(user, "Not enough fuel: [K[6]] She will run dry before she gets there. Refuel, or set the plan anyway and land on the way.", "Flight plan", "Cancel", list("Set it anyway", "Cancel"))
		if (go != "Set it anyway" || QDELETED(src) || driver != user)
			return
	flight_plan_apply(D, user, K[6])

#undef AUTOPILOT_INTERCEPT
#undef AUTOPILOT_JOIN_MIN
#undef AUTOPILOT_LEAD
#undef AUTOPILOT_CRUISE_HEIGHT
#undef AUTOPILOT_GO_AROUNDS
#undef FLIGHT_PLAN_LEGS_MAX
#undef FLIGHT_PLAN_LAND_GUESS
#undef FLIGHT_PLAN_APPROACH_TILES
