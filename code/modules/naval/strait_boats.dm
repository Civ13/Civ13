// ============================================================
// Small boats over a narrows (docs/ocean-regions.md, "Small boats over the Bering Strait")
// ------------------------------------------------------------
// Most sea edges of the earth group lead into open ocean, where only a
// seaworthy ship goes (ship_edge_crossing.dm). A few links in the world links
// table are narrows with small_boats set (world_small_boat_links(), written
// from tools/world_links/world_links.json): the Bering Strait between Asia's
// north-east and North America's north-west. There a raft, canoe, outrigger
// or boat paddled or motored against the edge crosses with the one at her
// helm, as a walker crosses a land edge (region_edge.dm): the hidden gate of
// the walk asks and sends them, and she goes in their payload as a cargo
// record of the kind a ship's deck uses (ship_crossing_cargo.dm), empty but
// for her own fittings. The far side builds her on the water a few tiles in,
// facing away from the edge, with them at the helm again.
//
// She goes only with nobody else aboard and nothing on her deck; a turned
// back crossing puts her back where she lay with them at the helm.
// ============================================================

// Briefly suppress repeated attempts while she is held against the edge.
#define STRAIT_BOAT_ASK_COOLDOWN 30
// How far in from the edge, and along it, an arriving boat may be put.
#define STRAIT_BOAT_ARRIVAL_INSET 3
#define STRAIT_BOAT_ARRIVAL_DEPTH 20
#define STRAIT_BOAT_ARRIVAL_ALONG 30

/obj/structure/region_gate/land_edge
	// The small boat the traveller sits at the helm of, until it is recorded.
	var/obj/structure/vehicle/strait_boat = null
	var/turf/strait_boat_from = null
	var/strait_boat_held = FALSE
	var/mob/living/human/strait_boat_helm = null
	// Her deck cargo (ontop_o), held with her while her helm is asked and sent.
	var/list/strait_boat_cargo = null
	// The payload extras for her: deck cargo records, crossing id and engine state.
	var/list/strait_boat_extras = null

/obj/structure/vehicle
	// Matches a small boat that crossed to her saved copy when a departure is replayed.
	var/strait_crossing_id = null

/// Returns this boat's crossing id, making one when she has none.
/obj/structure/vehicle/proc/ensure_strait_crossing_id()
	if (!region_edge_bike_id_valid(strait_crossing_id))
		strait_crossing_id = md5("boat|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	return strait_crossing_id

// TRUE for a small boat that crosses a narrows: rafts, canoes, outriggers and
// boats. Their helm meets the edge in do_vehicle_check (small_craft_leaks.dm,
// dugout_canoe.dm).
/// Returns TRUE when path is a raft or boat type that can cross a strait.
/proc/strait_boat_ok(path)
	return ispath(path, /obj/structure/vehicle/raft) || ispath(path, /obj/structure/vehicle/boat)

// This world's narrows, in the shape of world_links, or null.
/// Returns the strait boat link table for this region, or null when none applies.
/proc/strait_boat_links()
	if (!shard_group || !shard_group.enabled || !istext(shard_group.region))
		return null
	var/list/all = world_small_boat_links()
	var/list/here = all[shard_group.region]
	return length(here) ? here : null

// list(first, last) positions of the stretch of a side whose narrows lead to id, or null.
/// Returns the lo, hi range along the given map side for strait link id, or null.
/proc/strait_boat_bounds(side, id)
	var/list/links = strait_boat_links()
	var/list/sides = links ? links[side] : null
	var/list/R = islist(sides) ? sides[id] : null
	if (!islist(R) || R.len != 2 || !isnum(R[1]) || !isnum(R[2]))
		// Any walk link of the side carries a boat on its water too.
		return region_edge_bounds(side, id)
	var/length = region_edge_length(side)
	var/lo = clamp(round(R[1] * length) + 1, 1, length)
	return list(lo, clamp(round(R[2] * length), lo, length))

// The region a small boat at position a along a side paddles on into, or null.
/// Returns the id of the strait link on side that covers position a along the edge, or null.
/proc/strait_boat_destination(side, a)
	var/list/links = strait_boat_links()
	var/list/sides = links ? links[side] : null
	if (islist(sides))
		for (var/id in sides)
			var/list/B = strait_boat_bounds(side, id)
			if (B && a >= B[1] && a <= B[2])
				return id
	// Otherwise the ordinary walk links of that side (region_edge.dm).
	for (var/id in region_edge_destinations(side))
		var/list/B = region_edge_bounds(side, id)
		if (B && a >= B[1] && a <= B[2])
			return id
	return null

// How far along the narrows T is, 0 to 1.
/// Returns how far along the link id on side the turf T lies, from 0 to 1.
/proc/strait_boat_fraction(side, id, turf/T)
	var/list/B = strait_boat_bounds(side, id)
	if (!B || B[2] <= B[1])
		return 0.5
	return round(clamp((region_edge_along(side, T) - B[1]) / (B[2] - B[1]), 0, 1), 0.001)

// The side whose narrows T lies on going that way, or null.
/// Returns the map side name T is on when heading direction can start a strait crossing there, else null.
/proc/strait_boat_side(turf/T, direction)
	if (!istype(T) || !(direction in cardinal) || T.z != (map ? map.edge_crossing_z : 1))
		return null
	var/side = null
	switch (direction)
		if (NORTH) side = T.y == world.maxy ? "north" : null
		if (SOUTH) side = T.y == 1 ? "south" : null
		if (EAST) side = T.x == world.maxx ? "east" : null
		if (WEST) side = T.x == 1 ? "west" : null
	if (!side || !strait_boat_destination(side, region_edge_along(side, T)))
		return null
	return side

// Why boat V cannot cross with H at her helm, or null.
/// Returns a message saying why vehicle V cannot cross with H, or null when it can.
/proc/strait_boat_refusal(obj/structure/vehicle/V, mob/living/human/H)
	if (!istype(V) || QDELETED(V) || !strait_boat_ok(V.type) || !isturf(V.loc))
		return "She cannot make the crossing."
	if (V.driver != H)
		return "Only the one at her helm can take her across."
	if (V.swamped())
		return "Bail \the [V] before crossing the strait."
	if (V.boat_moored)
		return "Weigh anchor before crossing the strait."
	for (var/mob/M in V.ontop)
		if (M != H)
			return "[M.name] must get off first: only the one at the helm paddles her across."
	// Deck cargo goes with her when it can be recorded, crates with their contents.
	for (var/atom/movable/O in V.ontop_o)
		if (QDELETED(O) || !isturf(O.loc))
			continue
		var/list/C = sea_crossing_cargo_entry(O)
		if (istext(C))
			return "[capitalize(C)]. Unload it from \the [V] first."
	if (V.buckled_mob && V.buckled_mob != H)
		return "[V.buckled_mob.name] must get off first."
	var/list/held = V.ontop_o
	V.ontop_o = list()
	var/list/E = sea_crossing_cargo_entry(V)
	V.ontop_o = held
	if (istext(E))
		return "[capitalize(E)]."
	return null

// TRUE when a payload's boat is well formed: a cargo record of a small boat.
/// Returns TRUE when record E describes valid cargo holding a boat that can cross a strait.
/proc/strait_boat_record_valid(list/E)
	if (!sea_crossing_cargo_valid(E))
		return FALSE
	var/list/R = region_travel_generic_record(E[2], TRUE)
	return R && strait_boat_ok(text2path(R["t"]))

// ---------------------------------------------------------------- the helm

// Puts H at V's helm at once, as getting aboard does (transports.dm MouseDrop_T).
/// Puts H at the helm of boat V. Returns FALSE when either is invalid or already driving.
/proc/strait_boat_board(obj/structure/vehicle/V, mob/living/human/H)
	if (!istype(V) || !istype(H) || QDELETED(V) || QDELETED(H) || V.driver || H.driver || H.buckled)
		return FALSE
	H.plane = GAME_PLANE
	H.forceMove(get_turf(V))
	H.settle_on_tile()
	if (V.wheeled && V.dwheel && V.dwheel.loc == V)
		H.put_in_active_hand(V.dwheel)
	H.driver = TRUE
	SET_LAZY_ON(H, driver_vehicle, V)
	SET_LAZY_ON(V, driver, H)
	V.ontop |= H
	V.buckle_mob(H)
	V.updatepassdir()
	V.update_overlay()
	V.update_icon()
	return TRUE

// Takes H from V's helm at once, the tiller or wheel left aboard.
/// Takes H off the helm of boat V and clears the driver state.
/proc/strait_boat_leave_helm(obj/structure/vehicle/V, mob/living/human/H)
	if (!istype(V) || !istype(H) || V.driver != H)
		return
	H.release_carriage_glide()
	V.ontop -= H
	H.pixel_x = 0
	H.pixel_y = 0
	H.driver = FALSE
	V.unbuckle_mob()
	SET_LAZY_ON(H, driver_vehicle, null)
	SET_LAZY_ON(V, driver, null)
	if (V.wheeled && V.dwheel && (H.l_hand == V.dwheel || H.r_hand == V.dwheel))
		H.remove_from_mob(V.dwheel)
		V.dwheel.forceMove(V)
	H.update_icons()
	V.update_overlay()
	V.update_icon()

// ---------------------------------------------------------------- leaving

// Called when a small boat's helm heads her against the edge of the map.
// TRUE when that edge is a narrows (her own step does not happen).
/// Handles a driven boat reaching the edge of a strait. Returns TRUE when handled.
/obj/structure/vehicle/proc/strait_edge_reached()
	var/mob/living/human/H = driver
	if (!istype(H) || !strait_boat_ok(type) || !isturf(loc))
		return FALSE
	var/side = strait_boat_side(strait_boat_bow(), H.dir)
	if (!side)
		return FALSE
	if (H.region_edge_asking || world.time < H.region_edge_asked_at + STRAIT_BOAT_ASK_COOLDOWN)
		return TRUE
	if (!H.client && !agent_travel_account(H))
		return FALSE
	H.region_edge_asking = TRUE
	H.region_edge_asked_at = world.time
	H.strait_boat_cross(side, src)
	return TRUE

// The tile of her footprint that leads heading her helm's way: a 2x2 boat
// meets the east and north edges with her far half (bound_width, bound_height).
/// Returns the leading turf of this vehicle's footprint in its helm's direction.
/obj/structure/vehicle/proc/strait_boat_bow()
	var/turf/T = get_turf(src)
	if (!T || !driver)
		return T
	var/w = max(1, round(bound_width / world.icon_size))
	var/h = max(1, round(bound_height / world.icon_size))
	switch (driver.dir)
		if (EAST)
			return locate(min(world.maxx, T.x + w - 1), T.y, T.z)
		if (NORTH)
			return locate(T.x, min(world.maxy, T.y + h - 1), T.z)
	return T

// Crosses asynchronously, like region_edge_cross() for a walker.
/// Carries the boat V across the strait on side with this mob at the helm, if the crossing is allowed.
/mob/living/human/proc/strait_boat_cross(side, obj/structure/vehicle/V)
	set waitfor = FALSE
	var/reason = strait_boat_refusal(V, src)
	var/turf/T = V.strait_boat_bow()
	var/id = T ? strait_boat_destination(side, region_edge_along(side, T)) : null
	if (reason || !id)
		if (reason)
			to_chat(src, SPAN_WARNING(reason))
		region_edge_asking = FALSE
		return
	V.moving = FALSE
	V.stopmovementloop()
	var/obj/structure/region_gate/land_edge/gate = new(T)
	gate.destination = id
	gate.crossing = list(side, strait_boat_fraction(side, id, T), id)
	gate.strait_boat = V
	gate.strait_boat_helm = src
	to_chat(src, SPAN_NOTICE("You make for the far shore of the strait."))
	gate.travel(src)
	// travel() returns once they left or were refused.
	if (QDELETED(src) && gate.strait_boat_held && gate.strait_boat && !QDELETED(gate.strait_boat))
		log_game("Region travel: the boat [gate.strait_boat.name] ([gate.strait_boat.type]) crossed the strait with her helm.")
		for (var/atom/movable/M in gate.strait_boat)
			qdel(M)
		for (var/atom/movable/M in gate.strait_boat_cargo)
			if (!QDELETED(M))
				qdel(M)
		gate.strait_boat_cargo = null
		qdel(gate.strait_boat)
		gate.strait_boat = null
		gate.strait_boat_held = FALSE
	if (!QDELETED(gate))
		qdel(gate)
	if (!QDELETED(src))
		region_edge_asking = FALSE
		region_edge_asked_at = world.time

// The boat's record as her helm leaves: they come off her, she is recorded
// and taken out of reach at once. Null when no boat goes.
/// Packs the strait boat of helmsman H for the crossing. Returns the packed record or null.
/obj/structure/region_gate/land_edge/proc/pack_strait_boat(mob/living/human/H)
	var/obj/structure/vehicle/V = strait_boat
	if (!V || QDELETED(V) || H != strait_boat_helm || strait_boat_refusal(V, H))
		return null
	strait_boat_from = get_turf(V)
	var/list/X = list()
	var/list/S = strait_boat_engine_state(V)
	if (S)
		X["boat_state"] = S
	var/list/cargo = list()
	var/list/records = list()
	for (var/atom/movable/O in V.ontop_o)
		if (QDELETED(O) || !isturf(O.loc))
			continue
		var/list/C = sea_crossing_cargo_entry(O)
		if (!islist(C))
			return null
		cargo += O
		records += list(C)
	strait_boat_leave_helm(V, H)
	var/list/held = V.ontop_o
	V.ontop_o = list()
	var/list/E = sea_crossing_cargo_entry(V)
	V.ontop_o = held
	if (!strait_boat_record_valid(E))
		strait_boat_board(V, H)
		return null
	if (records.len)
		X["boat_cargo"] = records
	X["boat_id"] = V.ensure_strait_crossing_id()
	for (var/atom/movable/O in cargo)
		O.forceMove(src)
	strait_boat_cargo = cargo
	strait_boat_extras = X
	V.forceMove(src)
	strait_boat_held = TRUE
	return E

// Adds her deck cargo, crossing id and engine state to payload P.
/// Copies the optional strait boat fields packed by pack_strait_boat into payload P.
/obj/structure/region_gate/land_edge/proc/strait_boat_extra(list/P)
	if (!islist(P) || !islist(strait_boat_extras))
		return
	for (var/key in strait_boat_extras)
		P[key] = strait_boat_extras[key]

// Whether her engine or outboard runs as she leaves, or null when it does not.
/// Returns list("on" = TRUE) when V's engine or motor is running, else null.
/proc/strait_boat_engine_state(obj/structure/vehicle/V)
	var/obj/structure/vehicle/raft/dugout/outrigger/O = V
	if (istype(O) && O.motor_on)
		return list("on" = TRUE)
	if (V.engine && V.engine.loc == V && V.engine.on)
		return list("on" = TRUE)
	return null

// A helm who stayed, or could not leave, gets the boat back where she lay.
/// Releases the held strait boat back to its starting turf and reboards its helmsman.
/obj/structure/region_gate/land_edge/proc/release_strait_boat()
	var/obj/structure/vehicle/V = strait_boat
	if (strait_boat_held && V && !QDELETED(V) && V.loc == src)
		V.forceMove(strait_boat_from || get_turf(src))
		for (var/atom/movable/O in strait_boat_cargo)
			if (!QDELETED(O) && O.loc == src)
				O.forceMove(get_turf(V))
		var/mob/living/human/H = strait_boat_helm
		if (istype(H) && !QDELETED(H) && H.stat != DEAD && get_turf(H) == get_turf(V))
			strait_boat_board(V, H)
	strait_boat_held = FALSE
	strait_boat = null
	strait_boat_helm = null
	strait_boat_cargo = null
	strait_boat_extras = null

// TRUE while H sits at the helm of the boat this gate takes across.
/// Returns TRUE when H is driving the strait boat of this edge.
/obj/structure/region_gate/land_edge/proc/strait_boat_aboard(mob/living/human/H)
	return strait_boat && H && strait_boat_helm == H && H.driver_vehicle == strait_boat

// ---------------------------------------------------------------- arriving

/// Returns TRUE when T is open water with no dense or vehicle objects on it.
/proc/strait_boat_water(turf/T)
	if (!istype(T, /turf/floor/beach/water) || T.density || istype(T, /turf/floor/beach/water/ice))
		return FALSE
	for (var/atom/movable/M in T) // any storey: a building over the water is in the way, but not works under it
		if (storey_in_open_water(M))
			continue
		if (M.density && !istype(M, /atom/movable/lighting_overlay))
			return FALSE
		if (istype(M, /obj/structure/vehicle))
			return FALSE
	return TRUE

// Where a boat that crossed comes out: open water at the matching place on
// the facing narrows here, a few tiles in. Null when there is none.
/// Finds the arrival turf for a boat described by P, for an incoming or outgoing crossing, or null.
/proc/strait_boat_arrival_turf(list/P, incoming)
	var/list/E = P["edge"]
	if (!islist(E))
		return null
	var/side = incoming ? region_edge_opposite(E[1]) : E[1]
	var/id = incoming ? P["from"] : E[3]
	var/list/B = istext(id) ? strait_boat_bounds(side, id) : null
	if (!B)
		return null
	var/at = B[1] + round(E[2] * (B[2] - B[1]))
	// Her whole footprint must lie on water (a 2x2 boat is bound_width 64).
	var/w = 1
	var/h = 1
	var/list/R = strait_boat_record_valid(P["boat"]) ? region_travel_generic_record(P["boat"][2], TRUE) : null
	var/obj/structure/vehicle/VP = R ? text2path(R["t"]) : null
	if (VP)
		w = max(1, round(initial(VP.bound_width) / world.icon_size))
		h = max(1, round(initial(VP.bound_height) / world.icon_size))
	for (var/depth = STRAIT_BOAT_ARRIVAL_INSET, depth <= STRAIT_BOAT_ARRIVAL_DEPTH, depth++)
		for (var/off = 0, off <= STRAIT_BOAT_ARRIVAL_ALONG, off++)
			for (var/sign in list(1, -1))
				if (!off && sign < 0)
					continue
				var/a = at + off * sign
				if (a < B[1] || a > B[2])
					continue
				var/turf/T = region_edge_turf(side, a, depth)
				if (strait_boat_footprint_water(T, w, h))
					return T
	return null

// TRUE when every tile of a w by h footprint from T is open water.
/// Returns TRUE when the w x h tiles starting at T are all open water for a boat.
/proc/strait_boat_footprint_water(turf/T, w = 1, h = 1)
	if (!istype(T))
		return FALSE
	for (var/dx = 0, dx < w, dx++)
		for (var/dy = 0, dy < h, dy++)
			if (!strait_boat_water(locate(T.x + dx, T.y + dy, T.z)))
				return FALSE
	return TRUE

// Builds the boat under them and puts them at her helm.
/// Rebuilds the arriving boat from record P and seats H at its helm after a strait crossing.
/proc/strait_boat_arrived(mob/living/human/H, list/P, side)
	if (!istype(H) || !strait_boat_record_valid(P["boat"]))
		return
	var/obj/structure/vehicle/V = sea_crossing_cargo_build(P["boat"], get_turf(H))
	if (!istype(V))
		return
	// She takes her heading from her helm (transports.dm update_icon).
	var/facing = turn(region_edge_dir(side), 180)
	V.dir = facing
	V.buckle_dir = facing
	if (region_edge_bike_id_valid(P["boat_id"]))
		V.strait_crossing_id = P["boat_id"]
	// Her deck cargo is set back aboard as loading puts it (transports.dm).
	for (var/list/C in P["boat_cargo"])
		var/obj/O = sea_crossing_cargo_build(C, get_turf(V))
		if (!istype(O))
			continue
		O.pixel_x = V.pixel_x + 16
		O.pixel_y = V.pixel_y + 16
		O.anchored = TRUE
		O.density = FALSE
		O.dir = facing
		V.ontop_o |= O
	if (strait_boat_board(V, H))
		H.set_dir(facing)
		strait_boat_restart(V, P["boat_state"])
		V.boat_moored = FALSE
		V.bilge_water = 0
		V.update_step_delay()
		V.update_icon()
		to_chat(H, SPAN_NOTICE("You brought \the [V] across the strait."))
	else
		to_chat(H, SPAN_NOTICE("\The [V] came across the strait with you."))

// An engine or outboard running as she left runs again, if she has fuel.
/// Restarts V's engine or motor when state S says it was running and fuel remains.
/proc/strait_boat_restart(obj/structure/vehicle/V, list/S)
	if (!islist(S) || !S["on"] || !V.engine || V.engine.loc != V)
		return
	var/obj/structure/vehicle/raft/dugout/outrigger/O = V
	if (istype(O))
		if (O.fueltank && O.motor_fuel())
			O.motor_on = TRUE
		return
	if (V.fueltank && V.fueltank.reagents && V.fueltank.reagents.total_volume > 0)
		V.engine.on = TRUE
		V.engine.update_icon()
		var/obj/structure/vehicle/boat/B = V
		if (istype(B))
			B.update_customdesc()

// TRUE when the optional strait boat fields of P are well formed.
/// Returns TRUE when P's boat_cargo, boat_id and boat_state are absent or valid.
/proc/strait_boat_extras_valid(list/P)
	if (isnull(P["boat"]) && (!isnull(P["boat_cargo"]) || !isnull(P["boat_id"]) || !isnull(P["boat_state"])))
		return FALSE
	if (!isnull(P["boat_id"]) && !region_edge_bike_id_valid(P["boat_id"]))
		return FALSE
	if (!isnull(P["boat_state"]))
		var/list/S = P["boat_state"]
		if (!islist(S) || S.len != 1 || !(S["on"] in list(TRUE, FALSE)))
			return FALSE
	if (!isnull(P["boat_cargo"]))
		var/list/L = P["boat_cargo"]
		if (!islist(L) || !L.len || L.len > 32)
			return FALSE
		for (var/list/C in L)
			if (!sea_crossing_cargo_valid(C))
				return FALSE
		for (var/C in L)
			if (!islist(C))
				return FALSE
	return TRUE

// A departure replayed after a reload: the save still holds the boat that left.
/// Re-seats H on a nearby matching boat after a replayed strait crossing, if the boat record P is valid.
/proc/strait_boat_replayed(mob/living/human/H, list/P)
	if (!istype(H) || !strait_boat_record_valid(P["boat"]))
		return
	var/list/R = region_travel_generic_record(P["boat"][2], TRUE)
	var/path = text2path(R["t"])
	var/id = P["boat_id"]
	// Only the boat that left: her crossing id, never a neighbour of her type.
	if (!region_edge_bike_id_valid(id))
		log_game("Region travel: skipped boat departure cleanup; legacy record has no boat ID.")
		return
	for (var/obj/structure/vehicle/V in range(STRAIT_BOAT_ARRIVAL_DEPTH, H))
		if (V.type == path && V.strait_crossing_id == id && (!V.driver || V.driver == H))
			log_game("Region travel: replayed the crossing of the boat [V.name]; she leaves again.")
			if (V.driver)
				strait_boat_leave_helm(V, H)
			for (var/atom/movable/M in V)
				qdel(M)
			for (var/atom/movable/M in V.ontop_o)
				if (!QDELETED(M) && !ismob(M))
					qdel(M)
			qdel(V)
			return

#undef STRAIT_BOAT_ASK_COOLDOWN
#undef STRAIT_BOAT_ARRIVAL_INSET
#undef STRAIT_BOAT_ARRIVAL_DEPTH
#undef STRAIT_BOAT_ARRIVAL_ALONG
