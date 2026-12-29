// ============================================================
// Ships between worlds (boat expeditions, docs/ship-crossing.md)
// ------------------------------------------------------------
// A built hull (built_hull.dm) lying off the edge of the map can leave this
// world for a land across the sea (an EXPEDITION region, expedition_land.dm)
// or, from such a land, for the mainland. Like a crewed flight (lander.dm),
// the crew travel as ordinary region travellers (region_travel.dm). The ship
// itself goes as a record in the first crew member's payload: her floors,
// masts, chests and what lies on her deck, by type and by the travel kinds
// characters already use. The destination builds her from the record off its
// own sea edge, anchored, and the rest of the crew come aboard there.
//
// Animals, the dead and structures on deck (barrels, tables, troughs) go too
// (ship_crossing_cargo.dm). Packing is all or nothing: anything aboard that
// cannot be rebuilt exactly (an engine, a ridden animal, a player's animal)
// keeps her in port, and the crew are told what to put ashore. The ship and
// crew are held in place while escrow is recorded. Only the accepted party
// removes the ship from the water.
// ============================================================

#define SEA_CROSSING_EDGE 4
// The record is bounded twice: by tiles (BUILT_HULL_MAX_TILES) and by text.
#define SEA_CROSSING_RECORD_MAX 196608
#define SEA_CROSSING_ITEMS_MAX 400
#define SEA_CROSSING_CHEST_ITEMS_MAX 30
#define SEA_CROSSING_ANCHOR_DEPTH 60
// Animals, bodies and structures on her deck.
#define SEA_CROSSING_CARGO_MAX 40
// Entries for one tile: all her loose things may lie on one tile, each
// followed by a storey mark below deck, beside the hull's own parts.
#define SEA_CROSSING_TILE_ENTRIES_MAX 1000
// A name is typed in 40 letters, and a quote mark in it is saved as up to 6.
#define SEA_CROSSING_NAME_MAX 240
#define SEA_CROSSING_PAPERS_MAX 32768
// Tiles from her tiller to any tile of hers: a hull of 200 tiles may be one long line.
#define SEA_CROSSING_OFFSET_MAX (BUILT_HULL_MAX_TILES - 1)
// Deciseconds a hold outlives its deadline while a crossing is still busy with
// it, so a crossing that never came back cannot keep her bound for ever.
#define SEA_CROSSING_HOLD_GRACE 600

// ---------------------------------------------------------------- the gate

// The way a crossing crew leave: a hidden gate standing at the tiller.
/obj/structure/region_gate/sea_crossing
	name = "open sea"
	desc = "Open water beyond the edge of the chart."
	invisibility = 101
	icon = null
	should_save = FALSE
	var/tmp/obj/structure/hull_tiller/helm
	var/tmp/list/course_hold
	var/tmp/chart_voyage
	var/tmp/list/crew_tiles
	// The voyage fields each crew member carries (travel_extra()), by mob.
	var/tmp/list/pending
	var/tmp/datum/managed_sea_passage/managed_passage
	var/tmp/datum/sleep_sailing/berth_order
	var/tmp/mob/living/human/berth_pilot
	var/tmp/datum/agent_sea_crossing/agent_order

/obj/structure/hull_tiller/var/tmp/pending_arrival_save = FALSE

/obj/structure/region_gate/sea_crossing/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/sea_crossing/ship_crossing()
	return TRUE

/obj/structure/region_gate/sea_crossing/craft_cargo()
	return FALSE

/obj/structure/region_gate/sea_crossing/travel_extra(mob/living/human/H)
	return pending ? pending[H] : null

/obj/structure/region_gate/sea_crossing/departure_whole_party()
	return TRUE

/obj/structure/region_gate/sea_crossing/departure_in_place()
	return TRUE

/obj/structure/region_gate/sea_crossing/proc/managed_escrow_current()
	return !QDELETED(helm) && helm.crossing_continues(course_hold, chart_voyage) && managed_passage?.escrow_current()

/obj/structure/region_gate/sea_crossing/departure_already_held()
	// cross() already holds the exact sailor, the helm and every deck tile.
	return managed_passage?.current() || ..()

/obj/structure/region_gate/sea_crossing/departure_fast_escrow()
	return !agent_order

/obj/structure/region_gate/sea_crossing/departure_member_near(mob/living/human/H)
	return !QDELETED(helm) && !QDELETED(H) && isturf(H.loc) && H.loc == crew_tiles[H]

/obj/structure/region_gate/sea_crossing/departure_prepare_party(list/ready)
	if (QDELETED(helm) || !helm.crossing_continues(course_hold, chart_voyage))
		return "The crossing was called off."
	if (managed_passage && !managed_passage.escrow_current())
		return "The managed helm crossing is no longer authorized."
	var/list/lead = pending[ready[1]]
	var/reason = helm.crossing_refusal(null, islist(lead["sea_edge"]) ? destination : null)
	if (reason)
		return reason
	// The gate's remote checks can sleep. Pack the current hull and refuse if
	// anyone joined, left or was moved while the crew waited.
	var/list/packed = sea_crossing_pack(helm)
	if (istext(packed))
		return packed
	var/list/crew = packed["crew"]
	if (crew.len != ready.len || length(crew - ready))
		return "The crew changed. Set out again when everyone is ready."
	var/list/record = packed["record"]
	var/fault = sea_crossing_pack_fault(record)
	if (fault)
		return fault
	lead["ship"] = record
	if (agent_order)
		var/why = agent_order.refusal()
		if (why)
			return why
		lead["sea_berth"] = agent_order.berth_record()
	if (berth_order)
		var/why = berth_order.passage_refusal(berth_pilot, destination)
		if (why)
			return why
		lead["sea_berth"] = berth_order.berth_record()
	return null

/obj/structure/region_gate/sea_crossing/departure_escrow_guard(datum/travel_hold/hold)
	if (managed_passage)
		return CALLBACK(src, PROC_REF(managed_escrow_current))
	if (agent_order)
		var/list/lead = pending[agent_order.sailor]
		return CALLBACK(agent_order, TYPE_PROC_REF(/datum/agent_sea_crossing, seal), hold, course_hold, lead["sea_berth"])
	if (berth_order)
		berth_order.escrow_hold = hold
		var/list/lead = pending[berth_order.sailor]
		return CALLBACK(berth_order, TYPE_PROC_REF(/datum/sleep_sailing, seal_passage), berth_pilot, destination, course_hold, lead["sea_berth"], lead["sea_edge"], crew_tiles)
	return null

/obj/structure/region_gate/sea_crossing/departure_before_finish(mob/living/human/H, list/leave_behind, turf/origin)
	H.stop_pulling()
	if (H.buckled)
		H.buckled.unbuckle_mob()

/obj/structure/region_gate/sea_crossing/departure_party_finished()
	log_game("Sea crossing: the [helm.craft.name] left [x],[y],[z] for [destination] with [pending.len] aboard.")
	sea_crossing_strip(helm, TRUE)
	qdel(helm)

/obj/structure/region_gate/sea_crossing/attack_hand(mob/living/human/user)
	return

/obj/structure/region_gate/sea_crossing/attack_ghost(mob/user)
	return

// ---------------------------------------------------------------- where

// TRUE when one of the hull's tiles lies within SEA_CROSSING_EDGE of the map edge.
/// Returns TRUE when any tile of the hull is near a map edge.
/datum/craft_body/built/proc/at_map_edge()
	for (var/turf/T in cells())
		if (T.x <= SEA_CROSSING_EDGE || T.y <= SEA_CROSSING_EDGE || T.x > world.maxx - SEA_CROSSING_EDGE || T.y > world.maxy - SEA_CROSSING_EDGE)
			return TRUE
	return FALSE

// "Name" = region id of every land a ship can cross to from here, now.
/// Returns the list of places a ship can cross the sea to from here.
/proc/sea_crossing_destinations()
	. = list()
	if (!shard_group || !shard_group.enabled)
		return
	for (var/id in shard_group.peers)
		var/list/peer = shard_group.peers[id]
		if (shard_group.kind == "EXPEDITION")
			// From a land across the sea, home to the mainland.
			if (id != shard_group.mainland)
				continue
		else if (peer["kind"] != "EXPEDITION")
			continue
		// A free slot answers as plain "A New Land"; one holding a land names it.
		else if (peer["state"] == "UP" && peer["map"] == "A New Land")
			continue
		if (shard_group.peer_closed(id) || !(peer["state"] == "UP" || shard_group.peer_wakeable(id)))
			continue
		.["[peer["name"]]"] = id

// The sides of the map a ship arrives on: the coasts facing the continent
// she sailed from (sea_lanes.dm), a land's coasts, then the rest.
/// Returns the list of map sides from which a crossing may leave or arrive, including the land's coast.
/proc/sea_crossing_sides(from = null)
	. = sea_lane_sides(from)
	var/list/land = expedition_land()
	if (land && islist(land["coast"]))
		for (var/side in land["coast"])
			var/d = text2dir_side(side)
			if (d && !(d in .))
				. += d
	for (var/d in cardinal)
		if (!(d in .))
			. += d

/// Returns the direction for a side letter N, S, E or W, or null.
/proc/text2dir_side(side)
	switch (side)
		if ("N") return NORTH
		if ("S") return SOUTH
		if ("E") return EAST
		if ("W") return WEST
	return null

// A tile a ship can be built on: deep water with nothing standing in it.
/// Returns TRUE when turf T is free deep water a ship can arrive on.
/proc/sea_crossing_water(turf/T)
	if (!istype(T, /turf/floor/beach/water/deep))
		return FALSE
	if (locate(/obj/covers) in T)
		return FALSE
	if (vessel_at(T) || craft_at(T))
		return FALSE
	for (var/atom/movable/M in T) // any storey: she arrives with every deck, so the whole tile must be clear
		if (M.density && !istype(M, /atom/movable/lighting_overlay) && !sea_wildlife_in_water(M, T))
			return FALSE
	return TRUE

// Precomputes the reusable footprint geometry for an anchorage search:
// bounds, up to four extreme water-probe tiles, the remaining deck tiles,
// deduplicated exterior cardinal neighbors, and partitioned hold / upper decks.
/// Precomputes bounding box, extreme water probes, exterior neighbors and deck partitions for anchorage fit checks.
/proc/sea_crossing_fit_plan(list/offsets, list/hold = null, list/upper = null)
	var/list/deck = list()
	var/list/mine = list()
	var/list/B = null
	var/list/min_x_off = null
	var/list/max_x_off = null
	var/list/min_y_off = null
	var/list/max_y_off = null
	for (var/list/O in offsets)
		var/ox = O[1]
		var/oy = O[2]
		var/key = "[ox],[oy]"
		if (mine[key])
			continue
		mine[key] = TRUE
		var/list/cell = list(ox, oy)
		deck += list(cell)
		if (!B)
			B = list(ox, oy, ox, oy)
			min_x_off = cell
			max_x_off = cell
			min_y_off = cell
			max_y_off = cell
		else
			if (ox < B[1])
				B[1] = ox
				min_x_off = cell
			if (oy < B[2])
				B[2] = oy
				min_y_off = cell
			if (ox > B[3])
				B[3] = ox
				max_x_off = cell
			if (oy > B[4])
				B[4] = oy
				max_y_off = cell
	if (!B)
		B = list(0, 0, 0, 0)
	var/list/probes = list()
	var/list/probed = list()
	if (deck.len)
		for (var/list/P in list(min_x_off, max_x_off, min_y_off, max_y_off))
			var/pkey = "[P[1]],[P[2]]"
			if (!probed[pkey])
				probed[pkey] = TRUE
				probes += list(P)
	var/list/rest_deck = list()
	var/list/exterior = list()
	var/list/seen_ext = list()
	for (var/list/O in deck)
		var/ox = O[1]
		var/oy = O[2]
		if (!probed["[ox],[oy]"])
			rest_deck += list(O)
		for (var/d in cardinal)
			var/nx = ox + (d == EAST ? 1 : d == WEST ? -1 : 0)
			var/ny = oy + (d == NORTH ? 1 : d == SOUTH ? -1 : 0)
			var/nkey = "[nx],[ny]"
			if (mine[nkey] || seen_ext[nkey])
				continue
			seen_ext[nkey] = TRUE
			exterior += list(list(nx, ny))
	var/list/hold_offsets = list()
	var/list/seen_hold = list()
	for (var/list/O in hold)
		var/hkey = "[O[1]],[O[2]]"
		if (!seen_hold[hkey])
			seen_hold[hkey] = TRUE
			hold_offsets += list(list(O[1], O[2]))
	var/list/upper_1 = list()
	var/list/upper_2 = list()
	var/list/seen_u1 = list()
	var/list/seen_u2 = list()
	for (var/list/O in upper)
		var/ukey = "[O[1]],[O[2]]"
		// An offset of her second deck above is list(x, y, 2).
		if (O.len >= 3 && O[3] == 2)
			if (!seen_u2[ukey])
				seen_u2[ukey] = TRUE
				upper_2 += list(list(O[1], O[2]))
		else if (!seen_u1[ukey])
			seen_u1[ukey] = TRUE
			upper_1 += list(list(O[1], O[2]))
	return list(
		"bounds" = B,
		"probes" = probes,
		"deck" = rest_deck,
		"exterior" = exterior,
		"hold" = hold_offsets,
		"upper_1" = upper_1,
		"upper_2" = upper_2
	)

// TRUE when z and its adjoining hold / building levels can host plan at all.
/proc/sea_crossing_plan_z_ok(list/plan, z)
	if (!islist(plan))
		return FALSE
	var/list/probes = plan["probes"]
	if (probes.len && (z < 1 || z > world.maxz))
		return FALSE
	var/list/hold = plan["hold"]
	if (hold.len && !multiz_level_below(z))
		return FALSE
	var/list/upper_1 = plan["upper_1"]
	var/list/upper_2 = plan["upper_2"]
	if (upper_1.len || upper_2.len)
		var/uz = building_upper_z(z)
		if (!uz)
			return FALSE
		if (upper_2.len && !building_upper_z(uz))
			return FALSE
	return TRUE

/// Returns TRUE when a precomputed hull fit plan fits on water at x, y, z.
/proc/sea_crossing_fits_plan(list/plan, x, y, z)
	if (!islist(plan))
		return FALSE
	var/list/B = plan["bounds"]
	var/list/probes = plan["probes"]
	if (probes.len && (z < 1 || z > world.maxz || x + B[1] < 1 || y + B[2] < 1 || x + B[3] > world.maxx || y + B[4] > world.maxy))
		return FALSE
	var/list/hold = plan["hold"]
	var/lz = 0
	if (hold.len)
		lz = multiz_level_below(z)
		if (!lz)
			return FALSE
	var/list/upper_1 = plan["upper_1"]
	var/list/upper_2 = plan["upper_2"]
	var/uz = 0
	var/tz = 0
	if (upper_1.len || upper_2.len)
		uz = building_upper_z(z)
		if (!uz)
			return FALSE
		if (upper_2.len)
			tz = building_upper_z(uz)
			if (!tz)
				return FALSE
	for (var/list/O in probes)
		var/turf/T = locate(x + O[1], y + O[2], z)
		if (!T || !sea_crossing_water(T))
			return FALSE
	var/list/rest_deck = plan["deck"]
	for (var/list/O in rest_deck)
		var/turf/T = locate(x + O[1], y + O[2], z)
		if (!T || !sea_crossing_water(T))
			return FALSE
	// A floor beside her would join her to another hull or the shore,
	// and she could not be commissioned (built_hull_survey()).
	var/list/exterior = plan["exterior"]
	for (var/list/N in exterior)
		var/turf/T = locate(x + N[1], y + N[2], z)
		if (T && hull_floor_in(T))
			return FALSE
	for (var/list/O in hold)
		if (!sea_crossing_hold_ground(locate(x + O[1], y + O[2], lz)))
			return FALSE
	for (var/list/O in upper_1)
		if (built_hull_upper_refusal(locate(x + O[1], y + O[2], uz)))
			return FALSE
	for (var/list/O in upper_2)
		if (built_hull_upper_refusal(locate(x + O[1], y + O[2], tz)))
			return FALSE
	return TRUE

// TRUE when every offset round (x, y, z) is free deep water inside the map,
// with no floor beside her.
// hold: offsets of her hold, which must also find rock or deep water free on
// the level below (sea_crossing_hold_ground). upper: offsets of her upper
// deck, which must find open air free on the building level above.
/// Returns TRUE when a hull with the given offsets fits on water at x, y, z, with optional hold and upper tiles.
/proc/sea_crossing_fits(list/offsets, x, y, z, list/hold = null, list/upper = null)
	return sea_crossing_fits_plan(sea_crossing_fit_plan(offsets, hold, upper), x, y, z)

// The offsets of a record's hold tiles, or an empty list.
/// Returns the hold tile offsets from a ship record R.
/proc/sea_crossing_hold_offsets(list/R)
	. = list()
	if (islist(R) && islist(R["hold"]))
		for (var/list/tile in R["hold"])
			. += list(list(tile[1], tile[2]))

// The offsets of a record's upper deck tiles, then of her second deck above
// as list(x, y, 2), or an empty list.
/// Returns the upper deck tile offsets from a ship record R.
/proc/sea_crossing_upper_offsets(list/R)
	. = list()
	if (islist(R) && islist(R["upper"]))
		for (var/list/tile in R["upper"])
			. += list(list(tile[1], tile[2]))
	if (islist(R) && islist(R["top"]))
		for (var/list/tile in R["top"])
			. += list(list(tile[1], tile[2], 2))

// Where a ship with these offsets is built: off the first side in sides that
// has room, as near the edge as she fits. Returns a turf for her pivot, or null.
/// Finds an anchorage on the given sides for a hull with the given offsets, or null.
/proc/sea_crossing_anchorage(list/offsets, list/sides, list/hold = null, list/upper = null)
	var/list/plan = sea_crossing_fit_plan(offsets, hold, upper)
	var/list/pb = plan["bounds"]
	var/list/probes = plan["probes"]
	var/list/B = probes.len ? list(min(0, pb[1]), min(0, pb[2]), max(0, pb[3]), max(0, pb[4])) : list(0, 0, 0, 0)
	// The sea directly under a blocked coast can also be deep water.
	var/z = map ? map.edge_crossing_z : 1
	if (!sea_crossing_plan_z_ok(plan, z))
		return null
	for (var/side in sides)
		for (var/depth = 2, depth <= SEA_CROSSING_ANCHOR_DEPTH, depth += 2)
			var/along_max = (side == NORTH || side == SOUTH) ? world.maxx : world.maxy
			var/start = rand(0, 4)
			for (var/a = 1 + start, a <= along_max, a += 5)
				var/x
				var/y
				switch (side)
					if (NORTH)
						x = a
						y = world.maxy - depth - B[4]
					if (SOUTH)
						x = a
						y = 1 + depth - B[2]
					if (EAST)
						x = world.maxx - depth - B[3]
						y = a
					else
						x = 1 + depth - B[1]
						y = a
				if (x + B[1] < 1 || y + B[2] < 1 || x + B[3] > world.maxx || y + B[4] > world.maxy)
					continue
				var/turf/P = locate(x, y, z)
				if (!P || !sea_crossing_water(P))
					continue
				if (sea_crossing_fits_plan(plan, x, y, z))
					return P
	return null

// ---------------------------------------------------------------- the record

// What an item on her deck or in a chest records, list(kind, amount), or null
// when it cannot cross. Anything a traveller could carry can (region_travel_gear.dm).
/// Returns the saved travel entry for item I.
/proc/sea_crossing_item_entry(obj/item/I)
	return region_travel_worn_entry(I)

/// Returns TRUE when path is a closet type that may cross, excluding body bags.
/proc/sea_crossing_closet_ok(path)
	return ispath(path, /obj/structure/closet) && !ispath(path, /obj/structure/closet/body_bag)

/// Returns TRUE when path is a cover type that may cross, excluding boarding ropes.
/proc/sea_crossing_cover_ok(path)
	return ispath(path, /obj/covers) && !ispath(path, /obj/covers/repairedfloor/rope/boarding)

/// Returns TRUE when path is a roof type.
/proc/sea_crossing_roof_ok(path)
	return ispath(path, /obj/roof)

/// Returns TRUE when path is a sail type.
/proc/sea_crossing_sail_ok(path)
	return ispath(path, /obj/structure/vehicleparts/movement/sail)

/// Returns TRUE when path is a rowing bench type.
/proc/sea_crossing_bench_ok(path)
	return ispath(path, /obj/structure/bed/chair/wood/rowing_bench)

// Her gunwales, bulwarks and any other built railing cross as part of her
// hull, not as cargo (hull_sides.dm).
/// Returns TRUE when path is a built railing type.
/proc/sea_crossing_rail_ok(path)
	return ispath(path, /obj/structure/railing/built)

// Her belt armour is part of her hull, not cargo (hull_armour.dm).
/// Returns TRUE when path is a hull armour type.
/proc/sea_crossing_armour_ok(path)
	return ispath(path, /obj/structure/hull_armour)

/// Returns TRUE when path is a tiller type.
/proc/sea_crossing_helm_ok(path)
	return ispath(path, /obj/structure/hull_tiller)

// Her storeys (a cabin or hold below deck, decks above, their ladders and
// walls) cross as part of her hull, not as cargo (below_deck.dm, hull_storeys.dm).
/// Returns TRUE when path is below-deck planking or a companionway.
/proc/sea_crossing_below_deck_ok(path)
	return ispath(path, /obj/structure/loft/below_deck) || ispath(path, /obj/structure/loft_stairs/below_deck) || ispath(path, /obj/structure/loft/upper_deck) || ispath(path, /obj/structure/loft_stairs/deck_ladder) || ispath(path, /obj/structure/loft/wall)

// Ladders that cross with her, rebuilt in pairs between her deck and hold.
/// Returns TRUE when path is a ladder type that may cross.
/proc/sea_crossing_ladder_ok(path)
	return path in list(/obj/structure/multiz/ladder, /obj/structure/multiz/ladder/up, /obj/structure/multiz/ladder/placed, /obj/structure/multiz/ladder/up/placed)

// Packs the hull of tiller T: list("record" = record, "crew" = humans aboard)
// or a text reason. Writes nothing. Her hold (hull_hold.dm) packs as
// record["hold"], tile by tile like her deck, and her upper deck (the upper
// faces of the roofs over her deck, built_body.dm) as record["upper"].
/// Packs the ship at the tiller into a record for crossing, or returns a refusal text.
/proc/sea_crossing_pack(obj/structure/hull_tiller/tiller)
	var/datum/craft/C = tiller.craft
	var/datum/craft_body/built/B = C ? C.body : null
	if (!istype(B) || !B.placed())
		return "She is not commissioned."
	// crew: humans aboard; refused: what stays, by name; blocking: what is
	// marked on deck for a moment so the crew can find it.
	var/list/S = list("crew" = list(), "refused" = list(), "blocking" = list(), "items" = 0, "cargo" = 0, "electrical" = list())
	var/list/tiles = list()
	var/list/hold = list()
	var/list/upper = list()
	var/list/top = list()
	var/list/deck = B.cells()
	var/list/lower = B.lower_cells(deck)
	var/list/above = B.upper_cells(deck)
	var/list/atop = B.top_cells(above)
	// Cars, trucks and light planes parked on her deck go whole (ship_crossing_cargo.dm).
	// Her deck tiles with no floor left on them.
	var/list/holes = list()
	var/list/vehicles = sea_crossing_pack_vehicles(deck + lower + above + atop, deck, get_turf(tiller))
	if (istext(vehicles))
		return "She cannot cross yet: [vehicles]."
	var/list/claimed = list()
	for (var/atom/movable/M in vehicles["claimed"])
		claimed[M] = TRUE
	S["claimed"] = claimed
	var/list/carried_vehicles = vehicles["vehicles"]
	S["cargo"] = carried_vehicles.len
	for (var/i = 1, i <= B.offsets.len, i++)
		var/list/O = B.offsets[i]
		var/turf/T = deck[i]
		if (!T)
			return "Part of her lies off the map."
		var/list/packed_tile = sea_crossing_pack_tile(T, tiller, S)
		if (!sea_crossing_entries_floored(packed_tile))
			holes += T
		tiles += list(list(O[1], O[2], packed_tile))
		var/turf/L = lower[i]
		if (L)
			hold += list(list(O[1], O[2], sea_crossing_pack_tile(L, tiller, S)))
		var/turf/U = above[i]
		if (U)
			// A roof here carries her second deck above, which goes too.
			upper += list(list(O[1], O[2], sea_crossing_pack_tile(U, tiller, S, T, atop[i])))
		var/turf/A = atop[i]
		if (A)
			top += list(list(O[1], O[2], sea_crossing_pack_tile(A, tiller, S, U)))
	var/list/refused = S["refused"]
	if (refused.len)
		sea_crossing_mark(S["blocking"])
		return "Put these ashore first, they cannot make the crossing (arrows on deck mark them): [english_list(refused.len > 8 ? refused.Copy(1, 9) + list("and more") : refused)]."
	// The far shore builds her from her floors, so a holed hull is mended first.
	if (holes.len)
		sea_crossing_mark(holes)
		var/list/places = list()
		for (var/turf/T in holes)
			if (places.len >= 8)
				places += "and more"
				break
			places += "[T.x], [T.y]"
		return "A floor is missing from her hull at [jointext(places, "; ")] (an arrow marks each place). To patch one, stand on the deck beside it with a hammer in one hand and use wood on the open water. If you took a floor off her edge, you can drop anchor and refit the hull at the tiller instead."
	if (S["items"] > SEA_CROSSING_ITEMS_MAX)
		return "She carries too much loose cargo to cross. Stow it in chests or put some ashore."
	if (S["cargo"] > SEA_CROSSING_CARGO_MAX)
		return "She carries too many animals, bodies, carts and fittings to cross. Put some ashore."
	var/list/record = list("v" = 1, "name" = copytext("[B.hull_name]", 1, SEA_CROSSING_NAME_MAX + 1), "dir" = B.dir, "from" = list(B.px, B.py, B.z),
		"papers" = (C.register && C.register.party) ? C.register.register_state() : "", "tiles" = tiles, "helm" = "[tiller.type]")
	// Her row in the record of the faction she was built for (faction_vehicles.dm).
	if (tiller.faction_ship_id)
		record["faction_ship"] = tiller.faction_ship_id
	if (istext(C.colours) && length(C.colours))
		record["colours"] = copytext(C.colours, 1, 100)
	if (C.piracy > 0)
		record["piracy"] = clamp(round(C.piracy), 0, 1000)
	if (C.magnetic_wipe > 0)
		record["magnetic_wipe"] = round(clamp(C.magnetic_wipe, 0, 100), 0.01)
	if (C.running_dark)
		record["running_dark"] = 1
	if (isnum(tiller.health) && tiller.health > 0)
		record["tiller_health"] = clamp(round(tiller.health), 1, 1000000)
	var/obj/item/weapon/cartography_map/chart = tiller.sea_chart()
	if (chart)
		var/list/chart_record = list("name" = chart.name, "routes" = chart.sea_routes)
		if (!sea_chart_record_valid(chart_record))
			return "The chart in her station cannot travel."
		record["sea_chart"] = chart_record
	if (hold.len)
		record["hold"] = hold
	if (upper.len)
		record["upper"] = upper
	if (top.len)
		record["top"] = top
	if (carried_vehicles.len)
		record["vehicles"] = carried_vehicles
	// The voyage plan she sets out on (voyage_plan.dm).
	var/list/plan = C.voyage_plan ? C.voyage_plan.record() : null
	if (plan)
		record["plan"] = plan
	// Her bilge, seams, patches and bottom cross with her (hull_ledger.dm).
	if (C.ledger)
		record["ledger"] = C.ledger.to_list()
	var/wiring = sea_wiring_pack(record, S["electrical"])
	if (istext(wiring))
		return "She cannot cross yet: [wiring]."
	if (length(wiring))
		record["v"] = 2
		record["wiring"] = wiring
		if (!sea_wiring_valid(record))
			return "She cannot cross yet: her wiring layout cannot be carried."
	if (length(json_encode(record)) > SEA_CROSSING_RECORD_MAX)
		return "She is too big and too laden to cross. Put some of her cargo ashore."
	return list("record" = record, "crew" = S["crew"])

// The deck entries for what stands on tile T of her deck, hold or upper deck.
// S holds what the whole packing gathers (see sea_crossing_pack). below: for
// a tile of her upper deck, the deck tile under it, whose roof the floor here
// is the upper face of.
/// Packs the contents of tile T into entries for the crossing record, noting crew and refused items in S.
/proc/sea_crossing_pack_tile(turf/T, obj/structure/hull_tiller/tiller, list/S, turf/below = null, turf/carried_above = null)
	var/list/entries = list()
	var/list/crew = S["crew"]
	var/list/refused = S["refused"]
	var/list/blocking = S["blocking"]
	var/list/claimed = S["claimed"]
	// A structure built on a storey (storey_fittings.dm), or a thing put down
	// on one, is followed by a list("y", storey) entry, so it is put back
	// on that storey.
	var/fitting_storey = 0
	var/fitting_at = 0
	for (var/atom/movable/M in T) // any storey: a hull or vehicle carries its whole tile
		if (fitting_storey && entries.len > fitting_at)
			entries += list(list("y", fitting_storey))
		fitting_storey = 0
		if (M.loc != T || QDELETED(M) || M == tiller)
			continue
		if (istype(M, /obj/structure/loft))
			// A storey piece notes its storey only when it is not its kind's own
			// (a wall of her second deck).
			var/obj/structure/loft/piece = M
			if (piece.storey != initial(piece.storey))
				fitting_storey = piece.storey
				fitting_at = entries.len
		else if (istype(M, /obj/structure) || istype(M, /obj/item))
			fitting_storey = storey_of(M)
			fitting_at = entries.len
		// A vehicle's parts and boot cargo are in its own record.
		if (claimed && claimed[M])
			continue
		// Flick animations and speech bubbles (both named "overlay") can be left lying on a tile; they are not cargo.
		// Ghosts and admin observers float over the deck; they are not aboard (craft_cargo.dm).
		if (region_travel_ignorable(M) || !M.craft_cargo())
			continue
		if (isobj(M))
			var/obj/O = M
			if ((O.powersource || istype(O, /obj/structure/cable) || (istype(O, /obj/item/connector) && O.anchored)) && !sea_hull_wiring_kind(O.type))
				refused |= "[O.name] (unsupported electrical fitting)"
				blocking |= O
				continue
		if (ishuman(M))
			var/mob/living/human/H = M
			if (H.stat != DEAD)
				crew += H
				continue
			// The dead are carried home (ship_crossing_cargo.dm).
			var/body = sea_crossing_body_entry(H)
			if (istext(body))
				refused |= body
				blocking |= H
				continue
			S["cargo"] = S["cargo"] + 1
			entries += list(body)
			continue
		if (ismob(M))
			var/animal = sea_crossing_cargo_entry(M)
			if (istext(animal))
				refused |= animal
				blocking |= M
				continue
			S["cargo"] = S["cargo"] + 1
			entries += list(animal)
			continue
		if (sea_crossing_cover_ok(M.type))
			var/obj/covers/F = M
			// The upper face of the roof below is built again on that roof ("f").
			var/obj/roof/face_of = below ? F.building_roof() : null
			entries += list(list((face_of && face_of.loc == below) ? "f" : "c", "[F.type]", F.dir, clamp(round(F.health), 0, 1000000)))
			continue
		// A roof goes as a roof; the floor on top of a roof over her deck goes
		// with her upper deck, and the floor on a roof on her upper deck with
		// her second deck above. A storey above that would be left in the air.
		if (sea_crossing_roof_ok(M.type))
			var/obj/roof/RF = M
			if (below && RF.building_floor() && (!carried_above || RF.building_floor().loc != carried_above))
				refused |= "the floor above \the [RF.name] on her upper deck"
				blocking |= RF
				continue
			entries += list(list("u", "[RF.type]", clamp(round(RF.health), 0, 100000)))
			continue
		if (sea_crossing_sail_ok(M.type))
			var/obj/structure/vehicleparts/movement/sail/SL = M
			if (SL.axis)
				refused |= SL.name
				blocking |= SL
				continue
			// How her sail is carried and whether it is torn go with her (hull_rigging.dm).
			// A nest built on a plain mast crosses as a mast with one.
			entries += list(list("s", "[SL.crows_nest ? /obj/structure/vehicleparts/movement/sail/crows_nest : SL.type]", SL.dir, SL.sails ? 1 : 0, SL.broken ? 1 : 0, SL.canvas, SL.torn ? 1 : 0, round(SL.chafe, 0.01)))
			continue
		if (sea_crossing_bench_ok(M.type))
			entries += list(list("o", "[M.type]", M.dir))
			continue
		if (sea_crossing_rail_ok(M.type))
			var/obj/structure/railing/built/R = M
			entries += list(isnum(R.health) ? list("r", "[M.type]", M.dir, clamp(round(R.health), 1, 1000000)) : list("r", "[M.type]", M.dir))
			continue
		if (sea_crossing_armour_ok(M.type))
			entries += list(list("a", "[M.type]"))
			continue
		// The planking of a cabin below deck and its companionway (below_deck.dm).
		if (sea_crossing_below_deck_ok(M.type))
			// Steel plating on a storey's planking or deckhead (sub_storeys.dm) goes as a fourth field.
			var/plated = istype(M, /obj/structure/loft) ? sub_storey_plating_flags(M) : 0
			entries += list(plated ? list("d", "[M.type]", M.dir, plated) : list("d", "[M.type]", M.dir))
			continue
		// A ladder between her deck and hold is built again in pairs.
		if (sea_crossing_ladder_ok(M.type))
			entries += list(list("l", "[M.type]", M.dir))
			continue
		if (sea_crossing_closet_ok(M.type))
			var/obj/structure/closet/K = M
			var/list/held = list()
			for (var/atom/movable/inside in K)
				if (region_travel_ignorable(inside))
					continue
				var/list/entry = istype(inside, /obj/item) ? sea_crossing_item_entry(inside) : null
				if (!entry)
					refused |= "[inside.name] in \the [K.name]"
					blocking |= K
					continue
				held += list(entry)
			if (held.len > SEA_CROSSING_CHEST_ITEMS_MAX)
				refused |= "\the [K.name] holds more than [SEA_CROSSING_CHEST_ITEMS_MAX] things; move some out"
				blocking |= K
			S["items"] = S["items"] + held.len
			// Optional fifth field: lock, code, weld, name and wear (older records have four).
			var/list/kstate = list("name" = K.name, "locked" = K.locked ? 1 : 0, "custom_code" = isnum(K.custom_code) ? K.custom_code : 0, "welded" = K.welded ? 1 : 0, "opened" = K.opened ? 1 : 0, "health" = K.health)
			// A chest built below deck as furniture stays below (storey_fittings.dm).
			if (K.storey_fitting)
				kstate["storey"] = K.storey_fitting
			entries += list(list("k", "[K.type]", K.dir, held, kstate))
			continue
		if (istype(M, /obj/item))
			var/list/entry = sea_crossing_item_entry(M)
			if (!entry)
				refused |= M.name
				blocking |= M
				continue
			S["items"] = S["items"] + 1
			var/list/item = list("i", entry[1], entry[2])
			sea_wiring_note(S, M, item)
			entries += list(item)
			continue
		// An engine goes whole, with where its fuel tank stands beside it, so
		// the two are coupled again on arrival (sea_crossing_couple_tanks).
		if (istype(M, /obj/structure/engine))
			var/list/engine = sea_crossing_engine_entry(M)
			if (istext(engine))
				refused |= engine
				blocking |= M
				continue
			S["cargo"] = S["cargo"] + 1
			sea_wiring_note(S, M, engine)
			entries += list(engine)
			continue
		// A barrel, a table, a cart, a canoe, a machine: anything else goes whole.
		var/structure = sea_crossing_cargo_entry(M)
		if (istext(structure))
			refused |= structure
			blocking |= M
			continue
		S["cargo"] = S["cargo"] + 1
		sea_wiring_note(S, M, structure)
		entries += list(structure)
	if (fitting_storey && entries.len > fitting_at)
		entries += list(list("y", fitting_storey))
	return entries

// Points an arrow over each thing that stops a crossing, for a few seconds,
// as a player points (Point To). At most once every few seconds per tile.
var/global/list/sea_crossing_marked = list()
/// Briefly marks each blocking object or tile on deck so the crew can find what cannot cross.
/proc/sea_crossing_mark(list/blocking)
	for (var/atom/M in blocking)
		var/turf/T = get_turf(M)
		if (!T || world.time < sea_crossing_marked[T])
			continue
		sea_crossing_marked[T] = world.time + 100
		var/obj/effect/decal/point/P = new(T)
		P.name = "[M.name] (cannot make the crossing)"
		QDEL_IN(P, 100)
	// Forget old marks so the list stays small.
	if (sea_crossing_marked.len > 200)
		sea_crossing_marked.Cut()

// Measures what crossing would carry now, without moving anything: the
// refusal text, or the share of the record budget she fills, 0 to 100. A
// voyage asks before she sails (ship_voyage.dm), so a ship too big or too
// laden is told at the tiller, not at landfall minutes later. The tile caps
// bind long before this budget does: a 200-tile battleship with a full hold,
// turrets, racks and crates fills about an eighth of it
// (tests/naval_carrier/passage_probe.dm), so a record never needs splitting.
/// Returns how full the crossing record would be as a percent, or a refusal text.
/proc/sea_crossing_load(obj/structure/hull_tiller/tiller)
	var/list/packed = sea_crossing_pack(tiller)
	if (istext(packed))
		return packed
	return sea_crossing_pack_fault(packed["record"]) || round(100 * length(json_encode(packed["record"])) / SEA_CROSSING_RECORD_MAX)

// Packing names everything it knows must stay, so a record that fails the far
// shore's check is a fault in the packing. The crew and the log are both told
// which part failed: one message for every cause left nothing to go on
// (live report 2026-12-23, a boat that could not leave Gaia).
/// Returns what to tell the crew when freshly packed record R fails the arrival check, logging it, or null.
/proc/sea_crossing_pack_fault(list/R)
	var/fault = sea_crossing_record_fault(R)
	if (!fault)
		return null
	var/list/from = R["from"]
	log_game("Sea crossing: the [R["name"]] made a record that does not pass its own check at [islist(from) ? jointext(from, ",") : "no place"]: [fault]; she stays.")
	return "She cannot be made ready for the crossing: [fault]. Tell an admin."

// TRUE when a record could be built: types, numbers and items all as packing makes them.
/// Returns TRUE when R is a valid saved ship record.
/proc/sea_crossing_record_ok(list/R)
	return isnull(sea_crossing_record_fault(R))

/// Returns which part of ship record R could not be built, in words, or null when all of it could.
/proc/sea_crossing_record_fault(list/R)
	if (!islist(R) || !(R["v"] in list(1, 2)))
		return "her record is not a ship's record"
	if (!istext(R["name"]) || length(R["name"]) > SEA_CROSSING_NAME_MAX)
		return "her name is too long"
	if (!(R["dir"] in cardinal))
		return "she must head north, east, south or west"
	if (!istext(R["papers"]) || length(R["papers"]) > SEA_CROSSING_PAPERS_MAX)
		return "her ship's papers are too long"
	if (!isnull(R["sea_chart"]) && !sea_chart_record_valid(R["sea_chart"]))
		return "the chart in her station cannot travel"
	if (!isnull(R["helm"]) && (!istext(R["helm"]) || !sea_crossing_helm_ok(text2path(R["helm"]))))
		return "her tiller is not one that can travel"
	if (!isnull(R["faction_ship"]) && (!istext(R["faction_ship"]) || length(R["faction_ship"]) > 64))
		return "her faction's ship record is not readable"
	if (!isnull(R["colours"]) && (!istext(R["colours"]) || length(R["colours"]) > 100))
		return "her colours are not readable"
	if (!isnull(R["piracy"]) && (!isnum(R["piracy"]) || isnan(R["piracy"]) || R["piracy"] != round(R["piracy"]) || R["piracy"] < 0 || R["piracy"] > 1000))
		return "her piracy record is not readable"
	if (!isnull(R["magnetic_wipe"]) && (!isnum(R["magnetic_wipe"]) || isnan(R["magnetic_wipe"]) || R["magnetic_wipe"] < 0 || R["magnetic_wipe"] > 100))
		return "her magnetic wipe record is not readable"
	if (!isnull(R["running_dark"]) && !(R["running_dark"] in list(0, 1)))
		return "her running lights state is not readable"
	if (!isnull(R["tiller_health"]) && (!isnum(R["tiller_health"]) || isnan(R["tiller_health"]) || R["tiller_health"] < 1 || R["tiller_health"] > 1000000))
		return "her tiller damage is not readable"
	var/list/from = R["from"]
	if (!islist(from) || from.len != 3)
		return "her place on the map is not readable"
	for (var/v in from)
		// Coordinates, not sizes: the Americas maps run past 1000 tiles.
		if (!isnum(v) || v < 1 || v > 4096 || v != round(v))
			return "her place on the map is not readable"
	var/list/tiles = R["tiles"]
	if (!islist(tiles) || !tiles.len || tiles.len > BUILT_HULL_MAX_TILES)
		return "her hull has too many tiles, or none"
	if (!isnull(R["ledger"]) && !sea_crossing_ledger_ok(R["ledger"], tiles.len))
		return "the state of her bilge and hull is not readable"
	// counts: items, animals and structures, and whether her pivot is there.
	var/list/counts = list(0, 0, FALSE)
	// The first tile that failed, for the crew.
	var/list/why = list()
	var/list/seen = sea_crossing_tiles_ok(tiles, counts, TRUE, why)
	if (!seen)
		return sea_crossing_tile_fault_text("deck", why, from)
	// Her hold lies only under her own deck, one tile under each at most.
	if (!isnull(R["hold"]))
		var/list/hold = R["hold"]
		if (!islist(hold) || !hold.len || hold.len > tiles.len || tiles.len + hold.len > BUILT_HULL_MAX_DECK_TILES)
			return "her hold has too many tiles"
		var/list/below = sea_crossing_tiles_ok(hold, counts, TRUE, why)
		if (!below)
			return sea_crossing_tile_fault_text("hold", why, from)
		for (var/key in below)
			if (!seen[key])
				return "her hold runs out past her deck"
	// Her upper deck stands only over her own deck, and may be a ladder's top
	// with no floor.
	if (!isnull(R["upper"]))
		var/list/upper = R["upper"]
		var/list/hold_tiles = islist(R["hold"]) ? R["hold"] : list()
		if (!islist(upper) || !upper.len || upper.len > tiles.len || tiles.len + hold_tiles.len + upper.len > BUILT_HULL_MAX_DECK_TILES)
			return "her upper deck has too many tiles"
		var/list/up = sea_crossing_tiles_ok(upper, counts, FALSE, why)
		if (!up)
			return sea_crossing_tile_fault_text("upper deck", why, from)
		for (var/key in up)
			if (!seen[key])
				return "her upper deck runs out past her hull"
		// Her second deck above stands only over her upper deck.
		if (!isnull(R["top"]))
			var/list/top = R["top"]
			if (!islist(top) || !top.len || top.len > upper.len || tiles.len + hold_tiles.len + upper.len + top.len > BUILT_HULL_MAX_DECK_TILES)
				return "her second deck above has too many tiles"
			var/list/high = sea_crossing_tiles_ok(top, counts, FALSE, why)
			if (!high)
				return sea_crossing_tile_fault_text("second deck above", why, from)
			for (var/key in high)
				if (!up[key])
					return "her second deck above runs out past her upper deck"
	else if (!isnull(R["top"]))
		return "her second deck above has no upper deck under it"
	if (!sea_crossing_vehicles_ok(R))
		return "a vehicle on her deck cannot be carried"
	if (!voyage_plan_ok(R["plan"]))
		return "her voyage plan is not readable; drop it at the tiller"
	if (R["v"] == 2 ? !sea_wiring_valid(R) : !isnull(R["wiring"]))
		return "her wiring cannot be carried"
	if (!counts[3])
		return "her tiller stands off her deck"
	if (counts[1] > SEA_CROSSING_ITEMS_MAX)
		return "she carries too much loose cargo"
	if (counts[2] > SEA_CROSSING_CARGO_MAX)
		return "she carries too many animals, bodies, carts and fittings"
	return null

// why is what sea_crossing_tiles_ok() found: list(what, dx, dy) or list(what).
/// Returns the words for a tile that failed the check on the named deck of a ship whose tiller stands at from.
/proc/sea_crossing_tile_fault_text(deck, list/why, list/from)
	if (!why.len)
		return "her [deck] is not readable"
	return "[why[1]] on her [deck][why.len >= 3 ? " at [from[1] + why[2]], [from[2] + why[3]]" : ""]"

// Version 1 ledgers used only scalar fields. The only nested field is the
// compartment water map, keyed by a one-based index in the wire deck order.
/// Returns TRUE when the saved water ledger is valid for a hull of tile_count tiles.
/proc/sea_crossing_ledger_ok(list/ledger, tile_count)
	if (!islist(ledger) || ledger.len > 24)
		return FALSE
	var/capacity = hull_bilge_capacity(tile_count)
	for (var/key in ledger)
		if (!istext(key))
			return FALSE
		if (key == "storey_water")
			// Water on her storeys above her deck (sub_storey_water.dm): "storey,x,y" = share.
			var/list/rooms = ledger[key]
			if (!islist(rooms) || rooms.len > tile_count * 64)
				return FALSE
			for (var/room in rooms)
				var/share = rooms[room]
				if (!istext(room) || length(room) > 16 || !isnum(share) || isnan(share) || share < 0 || share > 1)
					return FALSE
			continue
		if (key == "pressure_air")
			var/list/air = ledger[key]
			if (!islist(air) || air.len > tile_count * 64)
				return FALSE
			for (var/room in air)
				var/amount = air[room]
				if (!istext(room) || length(room) > 16 || !isnum(amount) || isnan(amount) || isinf(amount) || amount < 0 || amount > 1000000)
					return FALSE
			continue
		if (key != "bays")
			if (!isnum(ledger[key]))
				return FALSE
			continue
		if (!isnull(ledger["bay_order_heading"]) && !(ledger["bay_order_heading"] in cardinal))
			return FALSE
		var/list/bays = ledger[key]
		if (!islist(bays) || bays.len < 2 || bays.len > tile_count)
			return FALSE
		for (var/bay in bays)
			if (!istext(bay) || length(bay) > length("[tile_count]"))
				return FALSE
			var/index = text2num(bay)
			if (!isnum(index) || isnan(index) || isinf(index) || index < 1 || index > tile_count || index != round(index) || bay != "[index]")
				return FALSE
			var/amount = bays[bay]
			if (!isnum(amount) || isnan(amount) || isinf(amount) || amount < 0 || amount > capacity)
				return FALSE
	return TRUE

// The tile keys of a record's deck, hold or upper deck tiles ("x,y" = TRUE),
// or null when any tile is not well formed. counts gathers items, animals and
// structures, and whether the pivot was seen: list(items, cargo, pivot).
// floored: every tile has a floor; a tile of her upper deck may be only the
// top of a ladder. why, when given, is filled with list(what, dx, dy) for the
// first tile that failed.
/// Validates the tile entries of a ship record and returns counts, or null when invalid.
/proc/sea_crossing_tiles_ok(list/tiles, list/counts, floored = TRUE, list/why = null)
	var/list/seen = list()
	var/has_pivot = FALSE
	// Items, animals and structures, and the floors of the tile in hand.
	var/list/tally = list(0, 0, 0)
	if (!why)
		why = list()
	why.Cut()
	for (var/list/tile in tiles)
		if (!islist(tile) || tile.len != 3 || !isnum(tile[1]) || !isnum(tile[2]) || abs(tile[1]) > SEA_CROSSING_OFFSET_MAX || abs(tile[2]) > SEA_CROSSING_OFFSET_MAX || tile[1] != round(tile[1]) || tile[2] != round(tile[2]))
			why += "a tile too far from her tiller"
			return null
		var/key = "[tile[1]],[tile[2]]"
		if (seen[key])
			why += list("a tile counted twice", tile[1], tile[2])
			return null
		seen[key] = TRUE
		if (!tile[1] && !tile[2])
			has_pivot = TRUE
		var/list/entries = tile[3]
		if (!islist(entries) || entries.len > SEA_CROSSING_TILE_ENTRIES_MAX)
			why += list("too many things on one tile", tile[1], tile[2])
			return null
		tally[3] = 0
		for (var/list/E in entries)
			if (!sea_crossing_entry_ok(E, tally))
				why += list(sea_crossing_entry_name(E), tile[1], tile[2])
				return null
		if (!tally[3] && floored)
			why += list("a missing floor", tile[1], tile[2])
			return null
	counts[1] += tally[1]
	counts[2] += tally[2]
	if (has_pivot)
		counts[3] = TRUE
	return seen

/// Returns TRUE when the packed entries of a tile hold a floor.
/proc/sea_crossing_entries_floored(list/entries)
	for (var/list/E in entries)
		if (E[1] == "c" || E[1] == "f")
			return TRUE
	return FALSE

/// Returns the name of what entry E of a ship record stands for.
/proc/sea_crossing_entry_name(list/E)
	if (!islist(E) || E.len < 2)
		return "something unreadable"
	if (E[1] == "b")
		return "a body"
	if (E[1] == "y")
		return "something on a storey out of reach"
	var/kind = istext(E[2]) ? E[2] : ""
	var/atom/path = text2path(kind)
	if (!path && (E[1] in list("g", "e", "i", "j")))
		var/list/record = region_travel_generic_record(kind, TRUE)
		path = record ? text2path(record["t"]) : null
	if (ispath(path, /atom))
		return "[initial(path.name)]"
	// A stack or a tool by its kind, without the record that follows it.
	return length(kind) ? html_encode(copytext(kind, 1, 40)) : "something unreadable"

// tally: list(items, animals and structures, floors), added to as E is read.
/// Returns TRUE when E is a well formed entry of a ship record's tile.
/proc/sea_crossing_entry_ok(list/E, list/tally)
	if (!islist(E) || !E.len)
		return FALSE
	switch (E[1])
		if ("c", "f")
			if (E.len != 4 || !sea_crossing_cover_ok(text2path(E[2])) || !(E[3] in alldirs + list(0)) || !isnum(E[4]) || E[4] < 0 || E[4] > 1000000)
				return FALSE
			tally[3]++
		if ("u")
			if (E.len != 3 || !sea_crossing_roof_ok(text2path(E[2])) || !isnum(E[3]) || E[3] < 0 || E[3] > 100000)
				return FALSE
		if ("s")
			// 5: before canvas and tears; 7: with them; 8: with her rigging's chafe (hull_rigging.dm).
			if ((E.len != 5 && E.len != 7 && E.len != 8) || !sea_crossing_sail_ok(text2path(E[2])) || !(E[3] in alldirs + list(0)) || !(E[4] in list(0, 1)) || !(E[5] in list(0, 1)))
				return FALSE
			if (E.len >= 7 && (!(E[6] in list(0, 1, 2)) || !(E[7] in list(0, 1))))
				return FALSE
			if (E.len == 8 && (!isnum(E[8]) || isnan(E[8]) || E[8] < 0 || E[8] > 1))
				return FALSE
		if ("o")
			if (E.len != 3 || !sea_crossing_bench_ok(text2path(E[2])) || !(E[3] in alldirs + list(0)))
				return FALSE
		if ("r")
			if ((E.len != 3 && E.len != 4) || !sea_crossing_rail_ok(text2path(E[2])) || !(E[3] in cardinal))
				return FALSE
			if (E.len == 4 && (!isnum(E[4]) || isnan(E[4]) || E[4] < 1 || E[4] > 1000000))
				return FALSE
		if ("a")
			if (E.len != 2 || !sea_crossing_armour_ok(text2path(E[2])))
				return FALSE
		if ("k")
			if ((E.len != 4 && E.len != 5) || (E.len == 5 && !islist(E[5])) || !sea_crossing_closet_ok(text2path(E[2])) || !(E[3] in alldirs + list(0)) || !islist(E[4]) || length(E[4]) > SEA_CROSSING_CHEST_ITEMS_MAX)
				return FALSE
			for (var/list/I in E[4])
				if (!islist(I) || I.len != 2 || !istext(I[1]) || !isnum(I[2]) || !region_travel_worn_valid(I[1], I[2]))
					return FALSE
				tally[1]++
		if ("i", "j")
			if (E.len != 3 || !istext(E[2]) || !isnum(E[3]) || !region_travel_worn_valid(E[2], E[3]))
				return FALSE
			tally[1]++
		if ("d")
			if ((E.len != 3 && E.len != 4) || !sea_crossing_below_deck_ok(text2path(E[2])) || !(E[3] in alldirs + list(0)))
				return FALSE
			if (E.len == 4 && !(E[4] in list(1, 2, 3)))
				return FALSE
		if ("y")
			if (E.len != 2 || !storey_hide_level(E[2]))
				return FALSE
		if ("g")
			if (!sea_crossing_cargo_valid(E))
				return FALSE
			tally[2]++
		if ("b")
			if (!sea_crossing_body_valid(E))
				return FALSE
			tally[2]++
		if ("l")
			if (E.len != 3 || !sea_crossing_ladder_ok(text2path(E[2])) || !(E[3] in alldirs + list(0)))
				return FALSE
		if ("e")
			if (!sea_crossing_engine_valid(E))
				return FALSE
			tally[2]++
		else
			return FALSE
	return TRUE

// Builds a ship from record R with her tiller at pivot. Returns the tiller,
// or null (nothing is left half built: a failed commission strips her again).
// Her hold is hollowed out under her deck where the ground below takes it
// (rock or deep water); where it does not, what the hold carried is stowed on
// the deck above instead and only its floor is lost.
/// Puts an item, structure or loft piece just built onto storey.
/proc/sea_crossing_put_on_storey(atom/movable/last_made, storey)
	if (istype(last_made, /obj/structure/loft))
		var/obj/structure/loft/piece = last_made
		piece.storey = storey
		piece.hide_level = storey_hide_level(storey)
		piece.invisibility = piece.hide_level
		piece.loft_ghost_show()
	else if (istype(last_made, /obj/structure))
		var/obj/structure/S = last_made
		S.storey_fitting_put(storey)
	else if (istype(last_made, /obj/item))
		var/obj/item/I = last_made
		I.loft_item_put_up(storey)

/// Rebuilds a ship from record R around pivot, returning its tiller or null on failure.
/proc/sea_crossing_build(list/R, turf/pivot, voyage = null, skip_mobs = FALSE)
	if (!sea_crossing_record_ok(R) || !istype(pivot))
		return null
	var/list/offsets = list()
	for (var/list/tile in R["tiles"])
		offsets += list(list(tile[1], tile[2]))
	var/list/electrical
	if (R["wiring"])
		if (!sea_crossing_fits(offsets, pivot.x, pivot.y, pivot.z, sea_crossing_hold_offsets(R), sea_crossing_upper_offsets(R)))
			return null
		electrical = list()
		for (var/list/N in sea_wiring_nodes(R))
			var/list/entry = N[5]
			electrical[entry] = TRUE
	else if (!sea_crossing_fits(offsets, pivot.x, pivot.y, pivot.z))
		return null
	var/list/made = list()
	var/list/engines = list()
	for (var/list/tile in R["tiles"])
		var/turf/T = locate(pivot.x + tile[1], pivot.y + tile[2], pivot.z)
		if (!T)
			for (var/atom/movable/A in made)
				qdel(A)
			return null
		var/atom/movable/last_made = null
		for (var/list/E in tile[3])
			// The thing just built stood on a storey (storey_fittings.dm).
			if (E[1] == "y")
				sea_crossing_put_on_storey(last_made, E[2])
				continue
			var/atom/movable/thing = sea_crossing_build_entry(E, T, skip_mobs, electrical = electrical, engines = engines)
			last_made = thing
			if (thing)
				made += thing
	var/list/hold_made = list()
	var/list/hollowed = list()
	var/lz = multiz_level_below(pivot.z)
	for (var/list/tile in R["hold"])
		var/turf/T = locate(pivot.x + tile[1], pivot.y + tile[2], pivot.z)
		var/turf/L = lz ? locate(T.x, T.y, lz) : null
		var/in_hold = L && sea_crossing_hold_ground(L)
		if (in_hold)
			hollowed[L] = "[L.type]"
		var/atom/movable/last_made = null
		for (var/list/E in tile[3])
			if (E[1] == "y")
				sea_crossing_put_on_storey(last_made, E[2])
				continue
			if (!in_hold && (E[1] == "c" || E[1] == "l"))
				last_made = null
				continue
			var/atom/movable/thing = sea_crossing_build_entry(E, in_hold ? L : T, skip_mobs, in_hold, electrical, engines)
			last_made = thing
			if (thing)
				hold_made += thing
	if (R["hold"] && !hollowed.len)
		log_game("Sea crossing: no ground for the hold of the [R["name"]] at [pivot.x],[pivot.y],[pivot.z]; her hold cargo is stowed on deck.")
	// Her upper deck goes on the roofs over her deck where the building level
	// above has open air for it; where it has none, the roofs stay roofs and
	// what stood up there is stowed on the deck below.
	var/list/upper_made = list()
	var/uz = building_upper_z(pivot.z)
	var/stowed_upper = FALSE
	for (var/list/tile in R["upper"])
		var/turf/T = locate(pivot.x + tile[1], pivot.y + tile[2], pivot.z)
		var/turf/U = uz ? locate(T.x, T.y, uz) : null
		var/room = U && !built_hull_upper_refusal(U)
		if (!room)
			stowed_upper = TRUE
		var/atom/movable/last_made = null
		for (var/list/E in tile[3])
			if (E[1] == "y")
				sea_crossing_put_on_storey(last_made, E[2])
				continue
			if (!room && (E[1] == "c" || E[1] == "f" || E[1] == "l"))
				last_made = null
				continue
			var/atom/movable/thing = sea_crossing_build_entry(E, room ? U : T, skip_mobs, electrical = electrical, engines = engines)
			last_made = thing
			if (!thing)
				continue
			upper_made += thing
			// The roof under her upper face takes it again (building_levels.dm).
			if (E[1] == "f")
				var/obj/roof/RF = locate(/obj/roof) in T
				if (!RF || RF.building_pair_id || !building_link(RF, thing))
					upper_made -= thing
					qdel(thing)
					last_made = null
				else if (istype(thing, /obj/covers/repairedfloor))
					var/obj/covers/face = thing
					face.building_take_upper_face(RF)
	if (stowed_upper)
		log_game("Sea crossing: no open air above the [R["name"]] at [pivot.x],[pivot.y],[pivot.z]; her upper deck cargo is stowed on deck.")
	// Her second deck above goes on the roofs on her upper deck the same way;
	// where either deck above could not be built, what stood up there is
	// stowed on her deck.
	var/tz = uz ? building_upper_z(uz) : 0
	var/stowed_top = FALSE
	for (var/list/tile in R["top"])
		var/turf/T = locate(pivot.x + tile[1], pivot.y + tile[2], pivot.z)
		var/turf/U = uz ? locate(T.x, T.y, uz) : null
		var/turf/A = tz ? locate(T.x, T.y, tz) : null
		var/obj/roof/RU = U ? (locate(/obj/roof) in U) : null
		var/room = A && RU && !RU.building_pair_id && !built_hull_upper_refusal(A)
		if (!room)
			stowed_top = TRUE
		var/atom/movable/last_made = null
		for (var/list/E in tile[3])
			if (E[1] == "y")
				sea_crossing_put_on_storey(last_made, E[2])
				continue
			if (!room && (E[1] == "c" || E[1] == "f" || E[1] == "l"))
				last_made = null
				continue
			var/atom/movable/thing = sea_crossing_build_entry(E, room ? A : T, skip_mobs, electrical = electrical, engines = engines)
			last_made = thing
			if (!thing)
				continue
			upper_made += thing
			if (E[1] == "f")
				if (!building_link(RU, thing))
					upper_made -= thing
					qdel(thing)
					last_made = null
				else if (istype(thing, /obj/covers/repairedfloor))
					var/obj/covers/face = thing
					face.building_take_upper_face(RU)
	if (stowed_top)
		log_game("Sea crossing: no open air two levels above the [R["name"]] at [pivot.x],[pivot.y],[pivot.z]; her second deck cargo is stowed on deck.")
	// Her vehicles are parked again once her deck is down.
	made += sea_crossing_build_vehicles(R, pivot)
	sea_crossing_couple_tanks(R, made + hold_made + upper_made, pivot, engines)
	// Re-dock any personal submersible sitting in an empty bay cradle on its tile.
	for (var/obj/structure/submersible/S in made + hold_made + upper_made)
		if (QDELETED(S) || S.docked || !isturf(S.loc))
			continue
		for (var/obj/structure/hull_sub_bay/bay in S.loc) // any storey: match storey below
			if (!QDELETED(bay) && storey_of(bay) == storey_of(S) && !submersible_in_bay(bay))
				SET_LAZY_ON(S, docked, bay)
				S.update_icon()
				break
	// Each ladder finds its other end; one with none (its hold could not be
	// hollowed or its upper deck built here) is taken down.
	for (var/obj/structure/multiz/ladder/LD in made + hold_made + upper_made)
		LD.find_target()
	for (var/obj/structure/multiz/ladder/LD in made + hold_made + upper_made)
		if (!LD.target)
			made -= LD
			hold_made -= LD
			upper_made -= LD
			qdel(LD)
	var/helm = istext(R["helm"]) ? text2path(R["helm"]) : null
	if (!sea_crossing_helm_ok(helm))
		helm = /obj/structure/hull_tiller
	var/obj/structure/hull_tiller/tiller = new helm(pivot)
	if (isnum(R["tiller_health"]) && isnum(initial(tiller.health)))
		tiller.health = min(initial(tiller.health), R["tiller_health"])
	var/list/ledger = R["ledger"]
	// After a turn, a fresh survey can discover the same tiles in a different
	// order. Bay keys refer to the source ship's order, not survey order.
	var/list/bay_offsets = (islist(ledger) && islist(ledger["bays"])) ? offsets : null
	var/wiring_ready = !electrical || sea_wiring_restore(R, electrical)
	var/problem = wiring_ready ? tiller.commission(R["name"], R["dir"], bay_offsets) : "Her wiring could not be rebuilt."
	if (problem && bay_offsets && wiring_ready)
		// A hull that surveys differently still arrives; only her compartment
		// water map is dropped, so the bilge keeps its total but evens out.
		log_game("Sea crossing: the [R["name"]] at [pivot.x],[pivot.y],[pivot.z] kept no compartment water map: [problem].")
		problem = tiller.commission(R["name"], R["dir"])
		if (!problem)
			ledger = ledger.Copy()
			ledger -= "bays"
			ledger -= "bay_order_heading"
	if (problem)
		log_game("Sea crossing: the [R["name"]] could not be commissioned at [pivot.x],[pivot.y],[pivot.z]: [problem].")
		qdel(tiller)
		for (var/atom/movable/A in upper_made + made + hold_made)
			if (QDELETED(A))
				continue
			if (istype(A, /obj/structure/closet) || istype(A, /mob))
				for (var/atom/movable/inside in A) // any storey: a hull or vehicle carries its whole tile
					qdel(inside)
			qdel(A)
		for (var/turf/L in hollowed)
			L.ChangeTurf(hull_hold_origin_path(hollowed[L]))
		return null
	sea_chart_restore(R["sea_chart"], tiller)
	tiller.craft.anchored = TRUE
	tiller.crossing_voyage = voyage
	tiller.faction_ship_id = R["faction_ship"]
	if (voyage)
		sea_crossing_tillers |= tiller
	if (length(R["papers"]))
		tiller.craft.register = craft_register_restore(R["papers"])
	if (istext(R["colours"]))
		tiller.craft.colours = copytext(R["colours"], 1, 100)
	if (isnum(R["piracy"]))
		tiller.craft.piracy = clamp(round(R["piracy"]), 0, 1000)
	if (isnum(R["magnetic_wipe"]))
		tiller.craft.magnetic_wipe = clamp(R["magnetic_wipe"], 0, 100)
	if (R["running_dark"])
		tiller.craft.set_dark(TRUE)
	tiller.craft.fit_drives()
	voyage_plan_restore(tiller.craft, null, R["plan"])
	// She arrives as she left: wet, worn and foul, or dry, tight and clean.
	if (islist(ledger) && tiller.craft.ledger)
		tiller.craft.ledger.from_list(ledger)
	return tiller

// Ground under her deck that can take her hold as she is built: rock or
// deep water with nothing standing in it (hull_hold.dm).
/// Returns TRUE when hold ground at L can be closed over, with nothing on it that needs the hold.
/proc/sea_crossing_hold_ground(turf/L)
	if (!L || !hull_hold_ground(L))
		return FALSE
	for (var/atom/movable/M in L) // any storey: her hold is on the level below
		if (M.loc == L && (istype(M, /obj/covers) || (M.density && M.craft_cargo())))
			return FALSE
	return TRUE

// Builds one deck entry E at T. in_hold: T is a tile of her hold, and a floor
// hollows it first. Returns what was made, or null.
/// Builds the object or mob for one saved entry E on turf T and returns it.
/proc/sea_crossing_build_entry(list/E, turf/T, skip_mobs = FALSE, in_hold = FALSE, list/electrical = null, list/engines = null)
	var/atom/movable/part
	if (electrical?[E] && E[1] == "i")
		// A standard riser normally searches its new surroundings in after_load.
		// A crossing restores only the connections recorded aboard this hull.
		part = sea_wiring_build_riser(E, T)
	else
		part = sea_crossing_make_entry(E, T, skip_mobs, in_hold)
	if (electrical?[E])
		electrical[E] = part
	if (engines && E[1] == "e" && part)
		engines[E] = part
	return part

/// Constructs one validated deck entry during arrival.
/proc/sea_crossing_make_entry(list/E, turf/T, skip_mobs, in_hold)
	var/path = (E[1] == "i" || E[1] == "j") ? null : text2path(E[2])
	switch (E[1])
		if ("u")
			var/obj/roof/RF = new path(T)
			RF.health = min(initial(RF.health), E[3])
			return RF
		if ("c", "f")
			// A floor of her hold hollows its tile first (hull_hold.dm).
			var/obj/covers/F = (in_hold && !istype(T, /turf/floor/plating/ship_hold)) ? hull_hold_lay(T, path) : new path(T)
			if (!F)
				return null
			F.dir = E[3]
			F.health = min(F.maxhealth, E[4])
			F.updateturf()
			return F
		if ("s")
			var/obj/structure/vehicleparts/movement/sail/S = new path(T)
			S.dir = E[3]
			if (S.sails)
				qdel(S.sails)
				S.sails = null
			if (E[4])
				S.sails = new /obj/item/sail(S)
			S.broken = E[5] ? TRUE : FALSE
			if (E.len >= 7)
				S.canvas = E[6]
				S.torn = E[7] ? TRUE : FALSE
			if (E.len >= 8 && isnum(E[8]))
				S.chafe = clamp(E[8], 0, 1)
			S.update_icon()
			return S
		if ("o")
			var/obj/structure/bed/chair/wood/rowing_bench/O = new path(T)
			O.set_dir(E[3])
			return O
		if ("r")
			var/obj/structure/railing/R = new path(T)
			R.set_dir(E[3])
			if (E.len >= 4 && isnum(R.maxhealth))
				R.health = min(R.maxhealth, E[4])
			return R
		if ("a")
			return new path(T)
		if ("k")
			var/obj/structure/closet/K = new path(T)
			K.dir = E[3]
			// A premade chest fills itself; only what crossed goes in.
			for (var/atom/movable/inside in K)
				qdel(inside)
			for (var/list/I in E[4])
				var/obj/item/made_item = region_travel_make_worn(I[1], I[2], T)
				if (made_item)
					made_item.forceMove(K)
			if (E.len >= 5 && islist(E[5]))
				var/list/kstate = E[5]
				if (istext(kstate["name"]) && length(kstate["name"]) && length(kstate["name"]) <= MAX_NAME_LEN)
					K.name = kstate["name"]
				K.locked = kstate["locked"] ? 1 : 0
				if (isnum(kstate["custom_code"]))
					K.custom_code = kstate["custom_code"]
				K.welded = kstate["welded"] ? TRUE : FALSE
				if (isnum(kstate["health"]) && kstate["health"] > 0)
					K.health = min(kstate["health"], initial(K.health))
				if (!isnull(kstate["opened"]))
					K.opened = kstate["opened"] ? TRUE : FALSE
				if (isnum(kstate["storey"]) && kstate["storey"] && abs(kstate["storey"]) <= 3)
					K.storey_fitting_put(kstate["storey"])
				K.update_icon()
			return K
		if ("i")
			var/obj/item/loose = region_travel_make_worn(E[2], E[3], T)
			if (loose)
				return loose
		if ("j")
			var/obj/item/below = region_travel_make_worn(E[2], E[3], T)
			if (below)
				below.loft_item_put_up(-1)
				return below
		if ("d")
			var/obj/structure/D = new path(T)
			D.set_dir(E[3])
			if (E.len == 4 && istype(D, /obj/structure/loft))
				sub_storey_plating_restore(D, E[4])
			return D
		if ("g")
			if (skip_mobs && sea_crossing_entry_mob(E))
				return null
			var/atom/movable/thing = sea_crossing_cargo_build(E, T)
			if (thing)
				return thing
		if ("e")
			return sea_crossing_engine_build(E, T)
		if ("l")
			var/obj/structure/multiz/ladder/LD = new path(T)
			LD.set_dir(E[3])
			return LD
		if ("b")
			if (skip_mobs)
				return null
			var/mob/living/human/body = sea_crossing_body_build(E, T)
			if (body)
				return body
	return null

// Everything a record holds, put down at T when no ship can be built: her
// floors and masts are lost, nothing carried is, the animals and dead included.
/// Leaves a ship's wreck and cargo at T when it cannot be brought in.
/proc/sea_crossing_wreck(list/R, turf/T, skip_mobs = FALSE)
	if (!islist(R) || !istype(T))
		return
	var/list/hold = islist(R["hold"]) ? R["hold"] : list()
	var/list/upper = islist(R["upper"]) ? R["upper"] : list()
	var/list/top = islist(R["top"]) ? R["top"] : list()
	var/list/risers = list()
	if (R["wiring"])
		for (var/list/N in sea_wiring_nodes(R))
			if (N[1] == "riser")
				risers[N[5]] = TRUE
	sea_chart_restore(R["sea_chart"], T)
	sea_crossing_wreck_vehicles(R, T)
	for (var/list/tile in R["tiles"] + hold + upper + top)
		for (var/list/E in tile[3])
			if (E[1] == "k")
				for (var/list/I in E[4])
					region_travel_make_worn(I[1], I[2], T)
			else if (E[1] == "j")
				region_travel_make_worn(E[2], E[3], T)
			else if (E[1] == "i")
				if (risers[E])
					sea_wiring_build_riser(E, T, TRUE)
				else
					region_travel_make_worn(E[2], E[3], T)
			else if (E[1] == "g" && !(skip_mobs && sea_crossing_entry_mob(E)))
				sea_crossing_cargo_build(E, T)
			else if (E[1] == "e")
				sea_crossing_engine_build(E, T)
			else if (E[1] == "b" && !skip_mobs)
				sea_crossing_body_build(E, T)

// Takes the packed ship off the water: every floor, mast, chest and thing on her deck.
// The tiller itself and any gate stay; the caller deals with them. cargo: the
// animals and dead she packed go too (her living crew are never on deck then).
// hold: they wait inside it instead, until the crossing is known to have gone
// (sea_crossing_cargo_gone) or failed; returns them, each with the turf it left.
/// Removes the ship's deck, hold and contents when it crosses. Returns the list of parked objects.
/proc/sea_crossing_strip(obj/structure/hull_tiller/tiller, cargo = FALSE, atom/movable/hold = null)
	var/list/parked = list()
	var/datum/craft_body/built/B = tiller.body()
	if (!istype(B))
		return parked
	var/list/deck = B.cells()
	// Her upper deck goes first, so nothing up there falls to a deck already
	// cleared; her hold goes too, and the ground it was hollowed from closes
	// again (hull_hold.dm).
	var/list/turfs = list()
	var/list/above = B.upper_cells(deck)
	for (var/turf/A in B.top_cells(above))
		turfs += A
	for (var/turf/U in above)
		turfs += U
	turfs += deck
	var/list/origin = list()
	for (var/turf/L in B.lower_cells(deck))
		var/obj/covers/HC = hull_hold_cover(L)
		origin[L] = HC ? HC.hold_origin : "[/turf/wall/rockwall]"
		turfs += L
	var/obj/item/weapon/cartography_map/chart = tiller.sea_chart()
	if (chart)
		qdel(chart)
	tiller.sea_chart_clear_course()
	tiller.decommission()
	sea_crossing_strip_vehicles(turfs)
	for (var/turf/T in turfs)
		// What stands on a tile first, then its floors and roofs.
		for (var/pass = 1, pass <= 2, pass++)
			for (var/atom/movable/M in T) // any storey: a hull carries everything on her, whatever deck it is on
				if ((pass == 2) != (istype(M, /obj/covers) || istype(M, /obj/roof)))
					continue
				if (cargo && M.loc == T && sea_crossing_packed_mob(M))
					if (hold)
						parked[M] = T
						M.forceMove(hold)
					else
						sea_crossing_cargo_gone(M)
					continue
				if (M.loc != T || M == tiller || ismob(M) || istype(M, /obj/structure/region_gate) || !M.craft_cargo())
					continue
				if (istype(M, /obj/structure))
					sea_crossing_empty(M, T)
				if (istype(M, /obj/covers) || istype(M, /obj/roof) || istype(M, /obj/item) || istype(M, /obj/structure) || istype(M, /obj/effect) || istype(M, /obj/machinery))
					qdel(M)
	var/old_bulk = wall_bulk_placement
	wall_bulk_placement = TRUE
	for (var/turf/L in origin)
		L.ChangeTurf(hull_hold_origin_path(origin[L]))
	wall_bulk_placement = old_bulk
	return parked

// Deletes what structure M holds before M itself goes: it crossed in M's
// record, and many structures put their contents down as they are deleted,
// which would leave a second copy behind. A creature inside is put out at T.
/// Empties M onto T, moving mobs out and deleting other contents.
/proc/sea_crossing_empty(atom/movable/M, turf/T)
	for (var/atom/movable/inside in M)
		if (ismob(inside))
			inside.forceMove(T)
		else
			qdel(inside)

// An animal or body that crossed is removed from here. A player still in
// their dead body watches it go as a ghost.
/// Removes mob L from the world when it crosses as cargo, ghosting any client.
/proc/sea_crossing_cargo_gone(mob/living/L)
	if (QDELETED(L))
		return
	if (L.client)
		L.ghostize()
	qdel(L)

// TRUE for a deck entry that rebuilds a creature: a body, or an animal's record.
/// Returns TRUE when entry E is a body or generic mob.
/proc/sea_crossing_entry_mob(list/E)
	if (E[1] == "b")
		return TRUE
	if (E[1] != "g")
		return FALSE
	var/list/R = region_travel_generic_record(E[2], TRUE)
	return R && ispath(text2path(R["t"]), /mob)

// TRUE for a mob a crossing packed as cargo: an animal nobody plays, or a body.
/// Returns TRUE when M is a mob that may cross as cargo: a clientless animal or a dead human.
/proc/sea_crossing_packed_mob(atom/movable/M)
	if (!ismob(M) || region_travel_ignorable(M))
		return FALSE
	var/mob/living/L = M
	if (istype(L, /mob/living/simple_animal))
		var/mob/living/simple_animal/A = L
		return !A.client && !A.ckey && !agent_characters[A] && !A.rider
	return ishuman(L) && L.stat == DEAD

// ---------------------------------------------------------------- leaving

/obj/structure/hull_tiller
	// The voyage a ship built from a crossing came on, so her crew find her.
	var/crossing_voyage = null
	// The crossing she is bound to while a world is woken for her, or null:
	// "op", "region", "voyage", "state" ("plotting" a voyage's course,
	// "asking" the doorman, "committed" once it took the wake or did not
	// answer, "departing"), "until" (world.time) and "busy" (a crossing is
	// at work on it). Nothing else may send her anywhere meanwhile.
	var/tmp/list/crossing_hold = null
	var/tmp/datum/managed_sea_passage/managed_passage
	// An admin is sending her (region_admin_send.dm): she may leave from
	// anywhere on the water, and who sent her rides with the crew.
	var/tmp/admin_crossing = FALSE
	var/tmp/admin_crossing_by = null

// Why she cannot leave the map now, or null.
/// Returns why the ship cannot cross to another land now, or null when she can.
/obj/structure/hull_tiller/proc/crossing_refusal(mob/living/human/H, edge_destination = null)
	if (pending_arrival_save)
		return "Wait for the harbour to record her arrival before crossing again."
	if (craft?.ledger?.dived)
		return "Surface her before leaving these waters."
	if (craft?.ledger?.depth_disabled)
		return "She has lost buoyancy and must be refloated before leaving these waters."
	if (!craft)
		return "She is not commissioned."
	var/datum/craft_body/built/B = craft.body
	if (!istype(B))
		return "She is not commissioned."
	if (!admin_crossing)
		if (!isnull(edge_destination))
			var/list/route = B.sea_edge_link()
			if (!islist(route) || route[1] != edge_destination)
				return "She is no longer at the crossing to that coast."
		else if (!B.at_map_edge())
			return "She must lie off the edge of the chart, within [SEA_CROSSING_EDGE] tiles of open sea's end, to leave these waters."
	if (craft.speed || craft.turning_to)
		return "Ring all stop first."
	if (craft.grapple)
		return craft.grapple_refusal()
	if (!transfer_bridge.ready())
		return "No word can be sent across the sea right now."
	if (persistence_save_active())
		return "Wait a moment: the world is being saved."
	return null

/// Opens the crossing menu for H, listing known lands across the sea.
/obj/structure/hull_tiller/proc/crossing_menu(mob/living/human/H)
	var/reason = crossing_menu_refusal(H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	var/list/places = sea_crossing_destinations()
	if (!places.len)
		to_chat(H, SPAN_WARNING("No land across the sea is known from here."))
		return
	reason = landfall_rest_refusal()
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	var/choice = WWinput(H, "Leave these waters with everyone and everything aboard? Your crew go with her and carry on there.", craft.name, "Stay", places + list("Stay"))
	if (!choice || choice == "Stay" || !places[choice] || !within_reach(H, src))
		return
	// The prompt slept: another of her crew may have sent her somewhere meanwhile.
	reason = crossing_menu_refusal(H, places[choice])
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	// Leaving a land nobody settled or claimed, the captain may give it up (land_choices.dm).
	var/abandon = abandon_choice(H)
	var/by = H.ckey
	var/result = cross(places[choice], H)
	if (result)
		to_chat(H, SPAN_WARNING(result))
	else if (abandon)
		expedition_land_ask("abandon", by)

// Why "Leave these waters" cannot send her (to id) now, or null.
/// Returns why the crossing menu cannot be used by H now, or null.
/obj/structure/hull_tiller/proc/crossing_menu_refusal(mob/living/human/H, id = null)
	if (voyage)
		return "She is on a voyage. Her crew sail on with it."
	return crossing_refusal(H) || crossing_hold_refusal(id)

// ---------------------------------------------------------------- holding her course

// Her hold, dropped once it is past its deadline and nobody is at work on it.
/// Returns the ship's current crossing hold, clearing it first when it has expired.
/obj/structure/hull_tiller/proc/crossing_hold_current()
	var/list/hold = crossing_hold
	// Her crew leaving one by one can take a while: a departure is given longer.
	if (hold && world.time >= hold["until"] + (hold["busy"] ? (hold["state"] == "departing" ? SEA_CROSSING_HOLD_GRACE * 5 : SEA_CROSSING_HOLD_GRACE) : 0))
		log_game("Sea crossing: [craft ? "the [craft.name]" : "a ship"] stops holding her course for [hold["region"] || "her voyage"] (op [hold["op"]], [hold["state"]]).")
		crossing_hold = null
	return crossing_hold

// The name of the land she holds her course for.
/// Returns the display name of the land that the given hold is bound for.
/obj/structure/hull_tiller/proc/crossing_hold_name(list/hold)
	var/list/peer = hold && hold["region"] ? shard_group.peers[hold["region"]] : null
	return peer ? peer["name"] : (hold && hold["region"] ? hold["region"] : "her course")

// What her tiller says while she holds her course, or "".
/// Returns text describing the ship's current crossing hold, empty when there is none.
/obj/structure/hull_tiller/proc/crossing_hold_text()
	var/list/hold = crossing_hold_current()
	if (!hold)
		return ""
	var/name = crossing_hold_name(hold)
	switch (hold["state"])
		if ("plotting")
			return "Her course is being sent to the world chart."
		if ("asking")
			return "Word is being sent ahead to [name]. She holds her course for it."
		if ("departing")
			return "She is leaving for [name]."
	var/minutes = max(1, round((hold["until"] - world.time) / 600, 1))
	return "Bound for [name]: word was sent ahead and its harbour is made ready. She holds her course for it, about [minutes] minute\s more at most."

// Why she may not be sent to id now because of her hold, or null. Only the
// land she is bound for, and only once nobody is already at work on it.
/// Returns why a crossing to region id is refused by the current hold, or null.
/obj/structure/hull_tiller/proc/crossing_hold_refusal(id = null)
	var/list/hold = crossing_hold_current()
	if (!hold)
		return null
	if (hold["state"] == "plotting")
		return "Her course is being sent to the world chart. Wait a moment."
	var/name = crossing_hold_name(hold)
	if (id != hold["region"])
		return "She is bound for [name]: word was sent ahead. She holds her course until it answers."
	if (hold["busy"])
		return "She is already waiting on word from [name]."
	return null

/// Starts a crossing hold in the given state and returns it.
/obj/structure/hull_tiller/proc/crossing_hold_take(state, region = null, voyage_id = null, until = 600)
	crossing_hold = list("op" = "[num2text(world.time, 20)]-[rand(100000, 999999)]", "region" = region, "voyage" = voyage_id,
		"state" = state, "until" = world.time + until, "busy" = TRUE)
	return crossing_hold

// Lets go of hold if it is still hers; a stale continuation never clears a newer one.
/// Releases the given crossing hold if it is still the current one.
/obj/structure/hull_tiller/proc/crossing_hold_release(list/hold)
	if (hold && crossing_hold == hold)
		crossing_hold = null

/// Returns TRUE when the given hold is still the ship's current hold.
/obj/structure/hull_tiller/proc/crossing_hold_is(list/hold)
	return !QDELETED(src) && craft && crossing_hold == hold

// TRUE while hold is hers and, for a voyage, that voyage is still the one she sails.
/// Returns TRUE when the hold is current and matches the given voyage id.
/obj/structure/hull_tiller/proc/crossing_continues(list/hold, voyage_id)
	if (!crossing_hold_is(hold))
		return FALSE
	return !voyage_id || (islist(voyage) && voyage["id"] == voyage_id)

// TRUE while she should keep waiting on the land hold is bound for.
/// Returns TRUE when the crossing continues and the hold has not run out.
/obj/structure/hull_tiller/proc/crossing_waits(list/hold, voyage_id)
	return crossing_continues(hold, voyage_id) && world.time < hold["until"]

// Wakes region id for her crossing and holds her course for it. The hold,
// once the land answers; otherwise why not. Sleeps. A definite refusal before
// the doorman took the wake lets her go; once it took it (or did not answer,
// so it may have) she is bound there until it answers or the wake runs out.
/// Wakes the destination land id for a crossing and returns the hold, or an error string.
/obj/structure/hull_tiller/proc/crossing_wake(id, mob/living/human/notify, voyage_id)
	var/list/hold = crossing_hold_current()
	var/name = shard_group.peers[id]["name"]
	if (hold)
		// Bound here already: no second word is sent, she waits on the first.
		hold["busy"] = TRUE
		if (voyage_id)
			hold["voyage"] = voyage_id
	else
		hold = crossing_hold_take("asking", id, voyage_id)
		var/list/asked = shard_group.ask_wake(id)
		if (!crossing_continues(hold, voyage_id))
			return "The crossing was called off."
		switch (asked["result"])
			if ("up")
				return hold
			if ("refused")
				crossing_hold_release(hold)
				return asked["reason"]
		var/eta = asked["eta"]
		hold["state"] = "committed"
		hold["woke"] = TRUE
		hold["until"] = world.time + (eta + 60) * 10
		log_game("Sea crossing: the [craft.name] is bound for [id]: the wake was [asked["result"]] (op [hold["op"]], eta [eta] s[voyage_id ? ", voyage [voyage_id]" : ""]).")
		if (notify)
			to_chat(notify, SPAN_NOTICE(shard_group.wake_notice(id, eta)))
		craft.crew_message(SPAN_NOTICE("Word is sent ahead to [name]. The [craft.name] holds her course for it and waits."))
	if (shard_group.peers[id]["state"] == "UP" || shard_group.await_peer(id, hold["until"], still_wanted = CALLBACK(src, PROC_REF(crossing_waits), hold, voyage_id)))
		if (!crossing_continues(hold, voyage_id))
			return "The crossing was called off."
		return hold
	if (!crossing_continues(hold, voyage_id))
		return "The crossing was called off."
	// The wake ran out: the end of this hold. A voyage may ask again.
	log_game("Sea crossing: [id] did not answer the [craft.name] in time (op [hold["op"]]).")
	crossing_hold_release(hold)
	return "[name] did not answer in time. Try again in a while."

// Sends her to region id. Null when she left, else why not. Sleeps. voyage:
// the voyage she makes the crossing on (ship_voyage.dm), else a new one.
// Whatever she is bound for holds until she leaves or it ends (crossing_wake()).
/// Starts the crossing to land id. Returns an error string when it is refused.
/obj/structure/hull_tiller/proc/cross(id, mob/living/human/notify = null, voyage = null, list/sea_edge = null, datum/sleep_sailing/berth_order = null, datum/agent_sea_crossing/agent_order = null)
	if (agent_order)
		if (admin_crossing || voyage || berth_order || agent_order.helm != src || agent_order.sailor != notify || agent_order.route[1] != id || !agent_order.started)
			return "This is not the assigned AI character crossing."
		var/why = agent_order.refusal()
		if (why)
			return why
	if (berth_order)
		if (admin_crossing || voyage || !islist(sea_edge) || berth_order != craft?.sleep_sailing)
			return "This crossing does not take a sleeping passage order."
		var/why = berth_order.passage_refusal(notify, id)
		if (why)
			return why
	var/reason = crossing_refusal(notify, islist(sea_edge) ? id : null)
	if (reason)
		return reason
	var/list/peer = shard_group.peers[id]
	if (!peer)
		return "That land is not known here."
	var/datum/managed_sea_passage/passage = managed_passage
	if (passage && (passage.controller.body != notify || passage.destination != id || voyage || admin_crossing || berth_order || agent_order || !islist(sea_edge) || peer["state"] != "UP"))
		return "The managed character holds this helm for its crossing."
	if (shard_group.peer_transfers_held(id))
		return "No ship can make landfall there for now: that land is closed to arrivals. Ask an admin."
	// An admin's send (region_admin_send.dm) overrides what she was bound for.
	if (admin_crossing)
		crossing_hold = null
	else
		if (voyage ? (!islist(src.voyage) || src.voyage["id"] != voyage) : src.voyage)
			return voyage ? "That voyage is over." : "She is on a voyage. Her crew sail on with it."
		reason = crossing_hold_refusal(id)
		if (reason)
			return reason
	// Everyone aboard is held still and she is guarded, from here until she
	// leaves or stays (travel_hold.dm).
	var/datum/travel_hold/held = crossing_travel_hold(peer["name"])
	if (passage)
		passage.hold = held
		if (!passage.current())
			travel_hold_end(held)
			return "The managed helm crossing is no longer authorized."
	if (agent_order)
		agent_order.crossing_hold = held
	// A runtime part way must never leave her crew frozen or her helm locked
	// to a crossing that is no longer at work.
	if (berth_order)
		berth_order.passage_hold = held
		berth_order.passage_pilot_session = notify.client
	try
		. = cross_on(id, notify, voyage, sea_edge, berth_order, agent_order)
	catch(var/exception/e)
		log_game("Sea crossing: [craft ? "the [craft.name]" : "a ship"]'s crossing to [id] stopped part way: [e.name] ([e.file]:[e.line]).")
		if (!QDELETED(src))
			crossing_hold = null
		. = "The crossing could not be made. She stays here."
	if (berth_order)
		berth_order.end_passage(!!.)
	travel_hold_end(held)

// Everyone aboard her held still, her decks and tiller guarded.
/// Holds the ship's people and decks aboard for a crossing to where.
/obj/structure/hull_tiller/proc/crossing_travel_hold(where)
	var/list/aboard = list()
	var/list/decks = list()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (istype(B))
		var/list/main = B.cells()
		var/list/upper = B.upper_cells(main)
		decks = main + B.lower_cells(main) + upper + B.top_cells(upper)
		for (var/turf/T in decks)
			for (var/mob/living/human/H in T) // any storey: a hull carries everything on her, whatever deck it is on
				if (H.loc == T)
					aboard += H
	return travel_hold_begin(aboard, where, list(src), decks, preserve_pull = TRUE)

// The rest of cross(), with everyone aboard held still.
/// Continues a crossing to land id once it is awake. Returns an error string when it fails.
/obj/structure/hull_tiller/proc/cross_on(id, mob/living/human/notify, voyage, list/sea_edge, datum/sleep_sailing/berth_order, datum/agent_sea_crossing/agent_order)
	var/list/peer = shard_group.peers[id]
	if (managed_passage && !managed_passage.current())
		return "The managed helm crossing is no longer authorized."
	var/list/hold = null
	if (peer["state"] != "UP")
		if (berth_order || agent_order)
			return "The destination is no longer awake."
		var/woke = crossing_wake(id, notify, voyage)
		if (istext(woke))
			return woke
		hold = woke
		hold["state"] = "departing"
	else
		hold = crossing_hold_current() || crossing_hold_take("departing", id, voyage)
		hold["busy"] = TRUE
		hold["state"] = "departing"
	. = cross_away(id, voyage, hold, sea_edge, berth_order, notify, agent_order)
	if (. && crossing_hold_is(hold))
		// She stays, and her helm is her crew's again at once. Holding her
		// course until the wake ran out left the tiller locked for minutes
		// after a failed crossing (Val, 2026-12-02). The land she woke is up,
		// so a retry crosses without a second wake.
		crossing_hold_release(hold)
		// On a voyage she stands off and tries again (ship_voyage.dm).
		if (!voyage)
			craft.crew_message(SPAN_NOTICE("The [craft.name] did not leave for [peer["name"]]. She stays here and answers her tiller again."))

// The rest of a crossing, once the land answers: she is packed and her crew
// go. Null when she left, else why not.
/// Sends the ship away across the crossing under the given hold. Returns an error string on failure.
/obj/structure/hull_tiller/proc/cross_away(id, voyage, list/hold, list/sea_edge = null, datum/sleep_sailing/berth_order = null, mob/living/human/berth_pilot = null, datum/agent_sea_crossing/agent_order = null)
	var/build_problem = transfer_bridge.travel_build_problem(id)
	if (!crossing_continues(hold, voyage))
		return "The crossing was called off."
	if (build_problem)
		// No escrow was opened. An accepted wake must not keep the helm locked
		// to a crossing the agent has now refused.
		crossing_hold_release(hold)
		if (voyage)
			end_voyage(SPAN_WARNING("The [craft.name] turns back: [build_problem]"))
		return build_problem
	// Refresh the border before checking crew or touching the ship. The chart
	// request can also wait, so the hold must still belong to this crossing.
	if (!admin_crossing && island_access_destination(id))
		world_chart_refresh()
	if (!crossing_continues(hold, voyage))
		return "The crossing was called off."
	var/reason = crossing_refusal(null, islist(sea_edge) ? id : null)
	if (reason)
		return reason
	var/list/packed = sea_crossing_pack(src)
	if (istext(packed))
		return packed
	var/list/crew = packed["crew"]
	if (!crew.len)
		return "Nobody is aboard to sail her."
	var/datum/managed_sea_passage/passage = managed_passage
	if (passage && (!passage.current() || crew.len != 1 || crew[1] != passage.controller.body))
		return "The managed crossing needs its authorized sailor alone at the helm."
	if (agent_order && (crew.len != 1 || crew[1] != agent_order.sailor))
		return "The AI crossing order covers only the player's character."
	if (berth_order)
		if (!berth_order.refresh_custody() || !crossing_continues(hold, voyage))
			return "The sleeping passenger has no current custody proof."
		var/why = berth_order.passage_refusal(berth_pilot, id)
		if (why)
			return why
		if (!(berth_order.sailor in crew) || !(berth_pilot in crew))
			return "The passenger or awake sailor left the ship."
		// The berth passenger carries the ship record so their bed can be
		// validated without another body's packet or arrival order.
		crew -= berth_order.sailor
		crew.Insert(1, berth_order.sailor)
	// Who set out on her voyage (ship_voyage.dm): one of them who logged out at
	// sea still goes with her (live report 2026-11-19: a crew stuck off the
	// coast because a crewmate had logged out on the way).
	var/list/sailed = (voyage && islist(src.voyage) && islist(src.voyage["crew"])) ? src.voyage["crew"] : list()
	for (var/mob/living/human/H in crew)
		var/problem = null
		var/logged_out = !H.client && H.persistence_owner_ckey && (admin_crossing || (H.persistence_owner_ckey in sailed) || (agent_order?.sailor == H && agent_order.can_sail_unattended()))
		// An admin's crossing (region_admin_send.dm) also takes a logged-out player's body.
		if (H.client && IsGuestKey(H.client.key))
			problem = "[H.real_name] plays as a guest, and only players with a BYOND account can make the crossing"
		else if (!logged_out && !crossing_player_present(H) && passage?.controller.body != H && !agent_travel_account(H))
			problem = H.persistence_owner_ckey ? "[H.real_name] is logged out. Wake them or put them ashore" : "[H.real_name] has no player to go with them. Put them ashore"
		else if (((logged_out ? H.stat == DEAD : H.stat != CONSCIOUS) && H != berth_order?.sailor) || H.restrained())
			problem = "[H.real_name] cannot make the crossing like this"
		else
			var/list/items = H.region_travel_items()
			if (istext(items))
				problem = "[H.real_name]: [items]"
		// A faction's claimed island takes only those it lets land (island_access.dm).
		if (!problem && !admin_crossing)
			problem = island_access_departure_refusal(id, H)
		if (problem)
			return "She cannot leave: [problem]"
	var/chart_voyage = voyage
	if (!voyage)
		voyage = "[shard_group.region || "world"]-[num2text(world.realtime, 20)]-[rand(1000, 9999)]"
	var/obj/structure/region_gate/sea_crossing/gate = new(get_turf(src))
	gate.destination = id
	gate.admin_sent = admin_crossing
	SET_WEAK_ON(gate, helm, src)
	gate.course_hold = hold
	gate.chart_voyage = chart_voyage
	gate.managed_passage = passage
	gate.berth_order = berth_order
	SET_WEAK_ON(gate, berth_pilot, berth_pilot)
	gate.agent_order = agent_order
	gate.crew_tiles = list()
	gate.pending = list()
	for (var/mob/living/human/H in crew)
		if (H.client)
			H.record_persistence_owner()
		else if (agent_travel_account(H))
			H.persistence_owner_ckey = agent_travel_account(H)
		// A logged-out player's body keeps its owner (checked above).
		gate.crew_tiles[H] = H.loc
		var/list/extra = list("voyage" = voyage)
		if (admin_crossing_by)
			extra["admin_send"] = region_admin_send_crew_landing(H, id, admin_crossing_by)
		if (H == crew[1] && islist(sea_edge))
			extra["sea_edge"] = sea_edge
		gate.pending[H] = extra
	var/list/party
	try
		party = gate.depart_party(crew)
	catch(var/exception/e)
		qdel(gate)
		throw e
	qdel(gate)
	var/list/gone = party["departed"]
	if (gone.len == crew.len)
		return null
	var/list/refused = party["stayed"]
	for (var/mob/living/human/H in crew)
		var/result = refused[H]
		if (result)
			log_game("Sea crossing: [key_name(H)] stays aboard after refusal for [id]: [result]")
			to_chat(H, SPAN_WARNING("You stay aboard: [result]"))
	return "Nobody could make the crossing."

/obj/structure/hull_tiller/proc/crossing_player_present(mob/living/human/H)
	return !!H.client || away_sailor(H) // faction_away_sailing.dm

// ---------------------------------------------------------------- arriving

// TRUE when a travel payload's crossing fields are absent or well formed.
/// Returns TRUE when crossing payload P is well formed.
/proc/sea_crossing_payload_ok(list/P)
	if (isnull(P["voyage"]))
		return isnull(P["ship"]) && !("sea_berth" in P)
	if (!istext(P["voyage"]) || !length(P["voyage"]) || length(P["voyage"]) > 64)
		return FALSE
	return (isnull(P["ship"]) || sea_crossing_record_ok(P["ship"])) && sea_berth_payload_ok(P)

// Ships built from a crossing this round, so their crew find them.
var/global/list/sea_crossing_tillers = list()

/// Returns the tiller of the ship on the given voyage, or null.
/proc/sea_crossing_ship(voyage)
	for (var/obj/structure/hull_tiller/T in sea_crossing_tillers.Copy())
		if (QDELETED(T))
			sea_crossing_tillers -= T
		else if (T.crossing_voyage == voyage && T.craft)
			return T
	return null

// Finds a suitable hull footprint without placing, flattening or salvaging anything.
// A caller must check again at placement time unless a durable reservation holds it.
/proc/sea_crossing_arrival_anchorage(list/R, list/P, incoming, intact = FALSE)
	var/list/offsets = list()
	for (var/list/tile in R["tiles"])
		offsets += list(list(tile[1], tile[2]))
	var/turf/pivot = null
	var/list/hold = sea_crossing_hold_offsets(R)
	var/list/upper = sea_crossing_upper_offsets(R)
	var/wired = !!R["wiring"]
	var/need_levels = (wired || intact) && (hold.len || upper.len)
	// A crossing refused at the far side comes back where she left, if the water is still free.
	if (!incoming)
		var/list/from = R["from"]
		var/list/return_plan = sea_crossing_fit_plan(offsets, need_levels ? hold : null, need_levels ? upper : null)
		if (sea_crossing_fits_plan(return_plan, from[1], from[2], from[3]))
			pivot = locate(from[1], from[2], from[3])
	// Over a linked map edge (ship_edge_crossing.dm): the matching place on the facing edge.
	if (!pivot && incoming && islist(P["sea_edge"]))
		if (hold.len || upper.len)
			pivot = sea_edge_anchorage(offsets, P["sea_edge"], P["from"], hold, upper)
		if (!pivot && !need_levels)
			pivot = sea_edge_anchorage(offsets, P["sea_edge"], P["from"])
	var/list/sides = incoming ? sea_crossing_sides(P["from"]) : cardinal
	// Water with ground below for her hold and open air above for her
	// upper deck first; failing that, any water (what her hold or upper
	// deck carried is then stowed on deck).
	if (!pivot && (hold.len || upper.len))
		pivot = sea_crossing_anchorage(offsets, sides, hold, upper)
	if (!pivot && !need_levels)
		pivot = sea_crossing_anchorage(offsets, sides)
	return pivot

// Validate before the first world mutation. A blocked or refused commission
// leaves the whole manifest in the agent. Only the legacy arrival path salvages.
/proc/sea_crossing_place_claim(list/payloads)
	if (!islist(payloads) || !payloads.len)
		return null
	var/list/lead
	var/list/owners = list()
	for (var/payload in payloads)
		var/list/P = region_travel_decode(payload)
		if (!islist(P) || owners[P["owner"]] || sea_berth_already_arrived(P))
			return null
		owners[P["owner"]] = TRUE
		if (!lead)
			if (!islist(P["ship"]) || sea_crossing_ship(P["voyage"]))
				return null
			lead = P
		else if (P["voyage"] != lead["voyage"] || P["from"] != lead["from"] || !isnull(P["ship"]))
			return null
	var/turf/pivot = sea_crossing_arrival_anchorage(lead["ship"], lead, TRUE, intact = TRUE)
	if (!pivot)
		return null
	var/obj/structure/hull_tiller/helm = sea_crossing_build(lead["ship"], pivot, lead["voyage"])
	if (!helm)
		return null
	helm.landfall_at = world.time
	helm.pending_arrival_save = TRUE
	var/list/crew = list()
	region_travel_arrive(payloads, TRUE, pivot, pending_ship_crew = crew)
	if (crew.len != payloads.len)
		throw EXCEPTION("The arriving ship did not restore its full crew")
	return list("helm" = helm, "crew" = crew)

// Where an arriving (or refused) crew member of a crossing appears. The one
// carrying the ship builds her first; the rest come aboard her.
/// Returns the turf where the crossing described by P arrives, or null.
/proc/sea_crossing_arrival_turf(list/P, incoming)
	if (!islist(P) || !istext(P["voyage"]))
		return null
	var/obj/structure/hull_tiller/tiller = sea_crossing_ship(P["voyage"])
	if (!tiller && islist(P["ship"]))
		var/list/R = P["ship"]
		var/turf/pivot = sea_crossing_arrival_anchorage(R, P, incoming)
		if (pivot)
			tiller = sea_crossing_build(R, pivot, P["voyage"])
		if (tiller && incoming)
			tiller.landfall_at = world.time // her crew rest before the next voyage (ship_voyage.dm)
		if (tiller)
			log_game("Sea crossing: the [R["name"]] [incoming ? "made landfall" : "came back"] at [pivot.x],[pivot.y],[pivot.z] (voyage [P["voyage"]]).")
		else
			var/turf/ashore = region_travel_arrival_turf()
			if (ashore)
				sea_crossing_wreck(R, ashore)
			message_admins("Sea crossing: no anchorage for the [html_encode(R["name"])]; her cargo was put ashore and her hull lost.")
			log_game("Sea crossing: no anchorage for the [R["name"]] (voyage [P["voyage"]]); cargo put ashore.")
			return ashore
	if (!tiller)
		return null
	var/turf/berth_turf = sea_berth_turf(P, tiller, incoming)
	if (berth_turf)
		return berth_turf
	var/datum/craft_body/built/B = tiller.body()
	var/list/deck = B ? B.cells() : list()
	return deck.len ? pick(deck) : get_turf(tiller)

/// Tells H how the crossing in P ended on arrival.
/proc/sea_crossing_arrived(mob/living/human/H, list/P, incoming)
	if (!istype(H) || !islist(P) || !istext(P["voyage"]))
		return
	var/obj/structure/hull_tiller/tiller = sea_crossing_ship(P["voyage"])
	sea_berth_restore(H, P, tiller, incoming)
	if (tiller && tiller.craft && tiller.craft.voyage_plan)
		tiller.craft.voyage_plan.landed(H, incoming)
	if (tiller && get_dist(H, tiller) <= 30)
		to_chat(H, SPAN_NOTICE(incoming ? "The [tiller.craft.name] lies at anchor off [continent_place(P["from"]) ? "the coast" : "an unknown coast"]." : "The crossing was turned back. The [tiller.craft.name] lies at anchor where she set out."))
	else if (islist(P["ship"]))
		to_chat(H, SPAN_WARNING("There was no water to bring her in. What she carried is ashore here."))

// A departure replayed after a reload: the save still holds the ship that left.
/// Handles H returning for a replayed crossing in P.
/proc/sea_crossing_replayed(mob/living/human/H, list/P)
	if (!istype(H) || !islist(P) || !islist(P["ship"]))
		return
	var/list/R = P["ship"]
	var/list/from = R["from"]
	var/turf/T = locate(from[1], from[2], from[3])
	var/obj/structure/hull_tiller/tiller = T ? locate(/obj/structure/hull_tiller) in T : null // any storey: the helm is found by its craft
	if (tiller && tiller.craft && tiller.craft.name == R["name"])
		sea_crossing_strip(tiller, TRUE)
		qdel(tiller)
		log_game("Sea crossing: replayed the [R["name"]]'s departure; she leaves again.")

#undef SEA_CROSSING_EDGE
#undef SEA_CROSSING_RECORD_MAX
#undef SEA_CROSSING_ITEMS_MAX
#undef SEA_CROSSING_CHEST_ITEMS_MAX
#undef SEA_CROSSING_ANCHOR_DEPTH
#undef SEA_CROSSING_CARGO_MAX
#undef SEA_CROSSING_TILE_ENTRIES_MAX
#undef SEA_CROSSING_NAME_MAX
#undef SEA_CROSSING_PAPERS_MAX
#undef SEA_CROSSING_OFFSET_MAX
#undef SEA_CROSSING_HOLD_GRACE
