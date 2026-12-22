// ============================================================
// Spacecraft (docs/craft-core.md, docs/orbital-stations-plan.md)
// ------------------------------------------------------------
// A spacecraft is habitat modules with an orbital helm in one of them: the
// module the helm stands in and every module docked to it, up to
// SPACECRAFT_MAX_MODULES. Her body is a turf body (craft/turf_body.dm), so
// her walls, floors, hatches, air, machines and crew all move as one.
//
// The helm (craft/chart_helm.dm) steers her token on the orbit chart
// (orbit_chart.dm):
//
//  - A burn or a course laid while she lies off a station takes her into the
//    lanes: lots the plane pool keeps for craft in flight, where she has a
//    slot to herself while her token crosses the chart.
//  - When a course brings her token to a station, the arrival beacon or a
//    site (orbit_sites.dm) she is moved into clear space in that lot. A
//    station takes her in when her party owns it or one of its docking
//    ports welcomes her party.
//  - Lying off a station her thrusters move her a tile at a time, a unit of
//    propellant a tile, to bring a hatch near. She keeps to her lot.
//
// Where she is on the chart is read from the lot her hull lies in, so the
// helm saves only her name, her tank, her party and (with the base console)
// her token's place and motion. Nothing here stores world.time.
// ============================================================

// SPACECRAFT_MAX_MODULES, SPACECRAFT_MAX_TOTAL_MODULES, SPACECRAFT_MAX_DECKS:
// code/__defines/space.dm (spacecraft plans use them too).
#define SPACECRAFT_TANK 120
#define SPACECRAFT_THRUST 50
// Propellant a chart step at full burn costs.
#define SPACECRAFT_BURN_PER_STEP 0.1
#define SPACECRAFT_STEP_DELAY 5
#define SPACECRAFT_MAX_THRUST_TILES 8
#define SPACECRAFT_BURN_PER_TILE 1
// Clear tiles kept round a hull that arrives somewhere.
#define SPACECRAFT_BERTH_CLEAR 2
#define SPACECRAFT_LANES "transit"

var/global/list/spacecraft_helms = list()

// The core of the module whose floor T is, or null.
// storey: the deck (orbit_decks.dm), 0 for the main deck.
/// Returns the habitat core near turf T on storey, or null when T is not habitat floor.
/proc/spacecraft_core_at(turf/T, storey = 0)
	if (!istype(T, /turf/floor/habitat))
		return null
	for (var/obj/structure/habitat_core/C in range(HABITAT_MODULE_RADIUS - 1, T))
		if (!QDELETED(C) && C.storey_fitting == storey)
			return C
	return null

// ---------------------------------------------------------------- the body

/datum/craft_body/turfs/spacecraft
	hull_name = "spacecraft"
	open_turf = /turf/floor/space/orbit
	var/obj/structure/chart_helm/orbit/helm
	var/list/cores = list()
	var/list/core_decks = list()  // core = the deck it is on (0 is the helm's).
	var/tmp/deck_tiles = 0        // Tiles of her other decks, which weigh like hull.
	var/fault = ""                // Why she cannot fly as she is built.
	var/tmp/berth_lot = 0         // The lot she is being fitted into, while berth_on() looks.

/datum/craft_body/turfs/spacecraft/Destroy()
	helm = null
	cores = null
	core_decks = null
	return ..()

/datum/craft_body/turfs/spacecraft/placed()
	return helm && !QDELETED(helm) && isturf(helm.loc) && helm.z == z && ..()

// ---- What she is and does, for her hull and for her plan alike ----
// A spacecraft plan (spacecraft_figures.dm) says what the ship built from it
// will do. These are the sums the ship herself uses, so the two cannot differ.

// Docked modules share the wall between them, so a tile counts once.
/// Returns the hull offsets, list(x, y) or list(x, y, deck), of modules centred on each list(x, y, deck) of centres.
/proc/spacecraft_footprint(list/centres)
	. = list()
	var/list/seen = list()
	var/r = HABITAT_MODULE_RADIUS
	for (var/list/C in centres)
		for (var/dx = -r, dx <= r, dx++)
			for (var/dy = -r, dy <= r, dy++)
				var/key = "[C[1] + dx],[C[2] + dy],[C[3]]"
				if (seen[key])
					continue
				seen[key] = TRUE
				. += list(C[3] ? list(C[1] + dx, C[2] + dy, C[3]) : list(C[1] + dx, C[2] + dy))

/// Returns the tiles of hull of modules standing in each list(col, row, deck) of slots, one module pitch apart.
/proc/spacecraft_slot_tiles(list/slots)
	var/list/centres = list()
	for (var/list/S in slots)
		centres += list(list(S[1] * HABITAT_MODULE_SPACING, -S[2] * HABITAT_MODULE_SPACING, S[3]))
	return length(spacecraft_footprint(centres))

/// Returns the units of rocket propellant a spacecraft's tank holds.
/proc/spacecraft_tank_units()
	return SPACECRAFT_TANK

/// Returns the chart squares a second a second her main engine gives a hull of that many tiles.
/proc/spacecraft_full_accel(tiles)
	return SPACECRAFT_THRUST / max(1, tiles) * CHART_ACCEL_PER_THRUST

/// Returns the propellant her main engine burns in one chart step at that share of full power.
/proc/spacecraft_step_burn(share = 1)
	return clamp(share, 0, 1) * SPACECRAFT_BURN_PER_STEP

/// Returns the propellant that many seconds of full burn take.
/proc/spacecraft_burn_units(seconds)
	return seconds / CHART_STEP_SECONDS * spacecraft_step_burn(1)

/// Returns the propellant one tile on her thrusters takes.
/proc/spacecraft_thruster_tile_burn()
	return SPACECRAFT_BURN_PER_TILE

/// Returns the tiles a second she makes on her thrusters.
/proc/spacecraft_thruster_pace()
	return 10 / SPACECRAFT_STEP_DELAY

/// Returns the most tiles one firing of her thrusters moves her.
/proc/spacecraft_thruster_reach()
	return SPACECRAFT_MAX_THRUST_TILES

// Reads the hull again from the module the helm stands in: that module,
// every module docked to it and every deck joined to them through node
// shafts. Sets fault when she cannot fly as built.
/// Surveys the craft connected to the start core, collecting its modules and decks and recording any fault.
/datum/craft_body/turfs/spacecraft/proc/survey(obj/structure/habitat_core/start)
	fault = ""
	var/list/found = list(start)
	var/list/deck_of = list()
	deck_of[start] = 0
	var/list/queue = list(start)
	while (queue.len)
		var/obj/structure/habitat_core/C = queue[1]
		queue.Cut(1, 2)
		var/list/next = list()
		for (var/d in cardinal)
			var/turf/far = get_turf(C)
			for (var/i in 1 to HABITAT_MODULE_SPACING)
				far = far ? get_step(far, d) : null
			if (!far)
				continue
			for (var/obj/structure/habitat_core/N in far) // any storey: the storey is checked below
				if (!QDELETED(N) && N.storey_fitting == C.storey_fitting)
					next[N] = deck_of[C]
		// A node shaft joins the deck beyond it (orbit_decks.dm).
		var/obj/structure/habitat_core/node/node = C
		var/obj/structure/deck_hatch/hatch = istype(node) ? node.deck_hatch() : null
		if (hatch)
			for (var/direction in list("up", "down"))
				var/obj/structure/deck_hatch/P = hatch.partner(direction)
				var/obj/structure/habitat_core/N = P ? P.core() : null
				if (N && !QDELETED(N))
					next[N] = deck_of[C] + (direction == "up" ? 1 : -1)
		for (var/obj/structure/habitat_core/N in next)
			if (N in found)
				continue
			found += N
			deck_of[N] = next[N]
			queue += N
	cores = found
	core_decks = deck_of
	z = start.z
	px = start.x
	py = start.y
	// Her decks are storeys over and under her main deck (orbit_decks.dm),
	// standing within its footprint: the hull she moves is the main deck's
	// tiles, and her decks ride on them.
	var/list/centres = list()
	var/list/per_deck = list()
	var/low = 0
	var/high = 0
	for (var/obj/structure/habitat_core/C in found)
		var/deck = deck_of[C]
		low = min(low, deck)
		high = max(high, deck)
		per_deck["[deck]"] = (per_deck["[deck]"] || 0) + 1
		if (!C.storey_fitting)
			centres += list(list(C.x - px, C.y - py, 0))
	set_offsets(spacecraft_footprint(centres))
	// Her other decks weigh what the same modules would on her main deck.
	var/list/deck_centres = list()
	for (var/obj/structure/habitat_core/C in found)
		if (C.storey_fitting)
			deck_centres += list(list(C.x - px, C.y - py, C.storey_fitting))
	deck_tiles = length(spacecraft_footprint(deck_centres))
	for (var/deck in per_deck)
		if (per_deck[deck] > SPACECRAFT_MAX_MODULES)
			fault = "she is [per_deck[deck]] modules on one deck, and more than [SPACECRAFT_MAX_MODULES] is a station, not a ship"
			return
	if (found.len > SPACECRAFT_MAX_TOTAL_MODULES)
		fault = "she is [found.len] modules, and more than [SPACECRAFT_MAX_TOTAL_MODULES] is a station, not a ship"
		return
	if (high - low + 1 > SPACECRAFT_MAX_DECKS)
		fault = "she has [high - low + 1] decks, and a ship has at most [SPACECRAFT_MAX_DECKS]"
		return
	for (var/obj/structure/habitat_core/C in found)
		if (C.z != z || C.storey_fitting - start.storey_fitting != deck_of[C])
			fault = "her decks do not lie one over another"
			return
		if (C.storey_fitting && !orbit_deck_core_on(get_turf(C), orbit_deck_toward_main(C.storey_fitting)))
			fault = "a module on her [C.storey_fitting > 0 ? "upper" : "lower"] deck has nothing under it"
			return
		for (var/turf/T in C.ring())
			var/obj/structure/habitat_core/other = orbit_other_ring_core(T, C)
			if (other && !(other in found))
				fault = "her hull is built into another module at [T.x],[T.y]"
				return
		for (var/turf/T in C.interior())
			if (storey_locate(/obj/structure/region_gate, T, C))
				fault = "a gate aboard is fixed where it stands"
				return

// Her decks, counted from the main deck: storeys of her modules
// (orbit_decks.dm), not offsets of her hull, which is her main deck alone.
/// Returns the list of deck numbers her modules stand on, 0 being the main deck.
/datum/craft_body/turfs/spacecraft/proc/module_decks()
	. = list(0)
	for (var/obj/structure/habitat_core/C in core_decks)
		if (!(core_decks[C] in .))
			. += core_decks[C]

/datum/craft_body/turfs/spacecraft/deck_count()
	return length(module_decks())

// Her decks below and above the helm's: list(below, above).
/// Returns the number of decks below and above the bridge as a two-entry list.
/datum/craft_body/turfs/spacecraft/proc/deck_reach()
	. = list(0, 0)
	for (var/d in module_decks())
		.[1] = max(.[1], -d)
		.[2] = max(.[2], d)

/datum/craft_body/turfs/spacecraft/ready_refusal()
	if (length(fault))
		return fault
	return ..()

// She keeps to the lot she lies in, or the lot she is being berthed in, a
// tile in from its edges: the lot beside it is someone else's space.
/datum/craft_body/turfs/spacecraft/tile_refusal(turf/D)
	var/lot = berth_lot || orbit_lot_of(origin())
	if (lot && !orbit_lot_inside(D, lot, 1))
		return "the edge of the space she lies in"
	// A freighter stands on one tile and covers more (space_traffic/space_freighter.dm).
	if (space_freighter_hull_at(D))
		return "a freighter in the way at [D.x],[D.y]"
	return ..()

// Clear space for her in a lot, nearest its middle: list(x, y, level) for
// shift(), or null with last_refusal set.
/// Finds clear space for the craft in lot. Records the refusal reason when there is none.
/datum/craft_body/turfs/spacecraft/proc/berth_on(lot)
	var/why = ready_refusal()
	if (why)
		last_refusal = why
		return null
	var/list/box = orbit_lot_box(lot)
	var/turf/middle = orbit_lot_centre(lot)
	if (!box || !middle)
		last_refusal = "there is no space there"
		return null
	var/w = beam_tiles()
	var/h = length_tiles()
	var/cx = middle.x - round(w / 2)
	var/cy = middle.y - round(h / 2)
	var/reach = orbit_lot_size()
	var/c = SPACECRAFT_BERTH_CLEAR
	berth_lot = lot
	. = null
	for (var/d = 0, d <= reach && !., d += 4)
		for (var/dx = -d, dx <= d && !., dx += 4)
			for (var/dy = -d, dy <= d && !., dy += 4)
				if (max(abs(dx), abs(dy)) != d)
					continue
				var/x = cx + dx
				var/y = cy + dy
				if (x <= box[1] || y <= box[2] || x + w - 1 >= box[3] || y + h - 1 >= box[4])
					continue
				if (!plan(x, y, middle.z))
					continue
				// Her decks stand over her main deck, so its footprint is all
				// the room she needs.
				var/clear = TRUE
				for (var/turf/T in block(locate(max(box[1], x - c), max(box[2], y - c), middle.z), locate(min(box[3], x + w - 1 + c), min(box[4], y + h - 1 + c), middle.z)))
					if (contains(T))
						continue
					if (blocker(T))
						clear = FALSE
						break
				if (clear)
					. = list(x, y, middle.z)
	berth_lot = 0
	if (!.)
		last_refusal = "there is no clear space to lie in"

// The helm of the spacecraft whose hull T is part of, or null.
/// Returns the orbit helm of the spacecraft carrying turf T, or null.
/proc/spacecraft_carrying(turf/T)
	if (!T)
		return null
	for (var/obj/structure/chart_helm/orbit/O in spacecraft_helms)
		if (QDELETED(O) || !isturf(O.loc))
			continue
		var/datum/craft/S = O.helm_craft()
		if (S && S.body && S.body.contains(T))
			return O
	return null

// ---------------------------------------------------------------- the drive

/datum/craft_drive/spacecraft
	name = "main engine"
	thrust = SPACECRAFT_THRUST
	var/obj/structure/chart_helm/orbit/helm

/datum/craft_drive/spacecraft/Destroy()
	helm = null
	return ..()

/datum/craft_drive/spacecraft/fuel_left()
	return helm ? helm.propellant : 0

/datum/craft_drive/spacecraft/fuel_capacity()
	return SPACECRAFT_TANK

/datum/craft_drive/spacecraft/burn(share = 1)
	if (!ready())
		return 0
	// Worn thrusters burn more for the same push (spacecraft_upkeep.dm).
	var/need = spacecraft_step_burn(share) * helm.thruster_burn_factor()
	if (need <= 0)
		return 1
	if (helm.propellant >= need)
		helm.propellant -= need
		helm.thruster_wear(need)
		return 1
	. = helm.propellant / need
	helm.thruster_wear(helm.propellant)
	helm.propellant = 0

// ---------------------------------------------------------------- the token

/datum/chart_token/spacecraft
	var/obj/structure/chart_helm/orbit/helm // holder

/datum/chart_token/spacecraft/Destroy()
	helm = null
	return ..()

// A burn or a course takes her into the lanes first.
/datum/chart_token/spacecraft/set_burn(new_heading, new_throttle)
	if (new_throttle > 0 && helm)
		var/why = helm.depart()
		if (why)
			helm.tell_crew(SPAN_WARNING("She stays where she lies: [why]."))
			return
	..()

/datum/chart_token/spacecraft/lay_course(x, y, place_name = "")
	if (chart_distance(src.x, src.y, x, y) <= CHART_ARRIVE_RANGE)
		if (helm)
			helm.tell_crew(SPAN_NOTICE("She is there already."))
		return FALSE
	if (helm)
		var/why = helm.depart()
		if (why)
			helm.tell_crew(SPAN_WARNING("She stays where she lies: [why]."))
			return FALSE
	return ..()

/datum/chart_token/spacecraft/arrived()
	if (helm)
		helm.arrive()

// ---------------------------------------------------------------- the lanes

// The slot of the lanes a ship holds or is given: list(lot, n), or null.
// The lanes are lots the pool keeps for craft in flight, cut into slots;
// another lot is taken when every slot is held.
/// Reserves a slot of the orbit lanes for craft id. Returns list(lot, n), or null on failure.
/proc/spacecraft_lane_slot(id)
	var/datum/plane_pool/orbit/pool = orbit_pool()
	if (!pool || !istext(id) || !length(id))
		return null
	var/list/have = pool.slot_of(id)
	if (have)
		return have
	spacecraft_lanes_sweep()
	for (var/lot in orbit_owned_lots(SPACECRAFT_LANES))
		var/n = pool.claim_slot(id, lot)
		if (n)
			return list(lot, n)
	// Like a station's own lots, the lanes are not held up by the pause.
	var/fresh = orbit_claim_lot(SPACECRAFT_LANES)
	if (!fresh)
		return null
	var/n = pool.claim_slot(id, fresh)
	return n ? list(fresh, n) : null

// Gives back the slot a ship holds.
/// Releases the orbit lane slot held by craft id.
/proc/spacecraft_lane_release(id)
	var/datum/plane_pool/orbit/pool = orbit_pool()
	if (!pool || !istext(id) || !length(id))
		return
	var/list/table = pool.slot_table()
	for (var/key in table.Copy())
		if (table[key] == id)
			table -= key

// Gives back the slots of ships that are no longer in the lanes, and the
// lanes lots nobody holds a slot in once nothing is left on them.
/// Frees orbit lane slots whose craft are gone and lanes lots left empty.
/proc/spacecraft_lanes_sweep()
	var/datum/plane_pool/orbit/pool = orbit_pool()
	if (!pool)
		return
	var/list/flying = list()
	for (var/obj/structure/chart_helm/orbit/O in spacecraft_helms)
		if (!QDELETED(O) && isturf(O.loc) && O.in_lanes() && length(O.ship_id))
			flying[O.ship_id] = TRUE
	var/list/table = pool.slot_table()
	var/list/held = list()
	for (var/key in table.Copy())
		var/owner = table[key]
		if (istext(owner) && findtext(owner, "ship:") == 1 && !flying[owner])
			table -= key
			continue
		held[copytext(key, 1, findtext(key, ":"))] = TRUE
	for (var/lot in orbit_owned_lots(SPACECRAFT_LANES))
		if (!held["[lot]"] && orbit_lot_empty(lot))
			pool.release(lot)

// TRUE when a lot takes in a ship of this party: her own station, a lot
// nobody's station owns, or a docking port that welcomes her.
/// Returns TRUE when party may arrive in lot, which is true unless another party holds the station there.
/proc/spacecraft_welcome(lot, party)
	var/station = orbit_station_party(lot)
	if (!station || station == party)
		return TRUE
	if (!party)
		return FALSE
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (!QDELETED(P) && P.owner() == station && P.welcomes(party))
			return TRUE
	return FALSE

// ---------------------------------------------------------------- the helm

/obj/structure/chart_helm/orbit
	var/ship_name = ""
	var/ship_id = ""
	var/propellant = 0
	// The party of whoever last gave her an order: who she arrives as.
	var/party = null
	var/tmp/datum/craft/ship = null
	var/tmp/fault = ""
	var/tmp/thrust_left = 0
	var/tmp/thrust_dir = 0

/obj/structure/chart_helm/orbit/New()
	..()
	spacecraft_helms |= src

/obj/structure/chart_helm/orbit/Destroy()
	spacecraft_helms -= src
	thrust_left = 0
	if (ship)
		qdel(ship)
		ship = null
	if (autodock) // space_traffic/spacecraft_autodock.dm
		qdel(autodock)
		autodock = null
	space_transponder_remove(src) // space_traffic/spacecraft_transponder.dm
	return ..()

/// Deletes the helm's ship craft and chart token, if any.
/obj/structure/chart_helm/orbit/proc/drop_ship()
	if (ship)
		qdel(ship)
		ship = null
	if (token)
		qdel(token)
		token = null

// The ship this helm steers, with her hull read again, or null with fault
// saying why there is none.
/obj/structure/chart_helm/orbit/helm_craft()
	var/turf/here = get_turf(src)
	var/obj/structure/habitat_core/C = isturf(loc) ? spacecraft_core_at(here, storey_of(src)) : null
	if (!C || !orbit_world())
		fault = "It must stand on the floor of a habitat module in orbit."
		drop_ship()
		return null
	for (var/obj/structure/chart_helm/orbit/O in spacecraft_helms)
		if (O != src && !QDELETED(O) && O.ship && !QDELETED(O.ship) && O.ship.body && O.ship.body.contains(here))
			fault = "The [O.ship.name] already has a helm."
			drop_ship()
			return null
	var/datum/craft_body/turfs/spacecraft/B
	if (!ship || QDELETED(ship) || !ship.body)
		ship = null
		B = new
		B.helm = src
		if (length(ship_name))
			B.hull_name = ship_name
		B.survey(C)
		ship = new /datum/craft(B)
		var/datum/craft_drive/spacecraft/D = new
		D.helm = src
		ship.add_drive(D)
		if (!length(ship_id))
			ship_id = "ship:[rand(100000, 999999)][rand(100, 999)]"
	else
		B = ship.body
		B.survey(C)
	ship.structure_weight = B.deck_tiles
	fault = B.fault
	return ship

/// Returns TRUE when the ship is in the open lanes between places.
/obj/structure/chart_helm/orbit/proc/in_lanes()
	return orbit_lot_owner(orbit_lot_of(src)) == SPACECRAFT_LANES

// The token of the place her hull lies off, or null in the lanes.
/// Returns the chart place the ship lies at, or null when it is not on a turf or has no chart.
/obj/structure/chart_helm/orbit/proc/lies_at()
	var/datum/chart/orbit/C = orbit_chart()
	if (!C || !isturf(loc))
		return null
	return C.place_of_owner(orbit_lot_owner(orbit_lot_of(src)))

/obj/structure/chart_helm/orbit/helm_token()
	var/datum/craft/S = helm_craft()
	if (!S)
		return null
	if (!token)
		var/datum/chart_token/spacecraft/fresh = new
		fresh.helm = src
		token = fresh
	. = ..()
	if (!token || !.)
		return
	token.sensor_range = ORBIT_CHART_SENSOR_RANGE
	token.craft = S
	S.token = token
	token.name = S.name
	// Lying off a place, she is where the place is.
	var/datum/chart_token/place = lies_at()
	if (place)
		token.x = place.x
		token.y = place.y
		token.vx = 0
		token.vy = 0
		token.throttle = 0
		token.stopping = FALSE
		token.on_course = FALSE

/// Sends text to the ship's crew if the ship exists.
/obj/structure/chart_helm/orbit/proc/tell_crew(text)
	if (ship && !QDELETED(ship))
		ship.crew_message(text)

// Takes her from the place she lies off into the lanes. Returns null when
// she is there (or was already), else why she cannot leave.
/// Tries to send the ship into the lanes. Returns a refusal text, or null when it can depart.
/obj/structure/chart_helm/orbit/proc/depart()
	var/datum/craft/S = helm_craft()
	if (!S)
		return fault
	if (in_lanes())
		return null
	if (autodock_running())
		autodock_manual()
	if (docked_refusal()) // spacecraft_docking.dm
		return docked_refusal()
	var/datum/craft_body/turfs/spacecraft/B = S.body
	var/why = B.ready_refusal()
	if (why)
		return why
	if (thrust_left > 0)
		return "her thrusters are still firing"
	if (propellant <= 0)
		return "her tank is dry"
	var/datum/plane_pool/orbit/pool = orbit_pool()
	var/list/slot = spacecraft_lane_slot(ship_id)
	var/list/box = (pool && slot) ? pool.slot_box(slot[1], slot[2]) : null
	if (!box)
		return "the lanes are full"
	var/x = box[1] + round((pool.slot_size - B.beam_tiles()) / 2)
	var/y = box[2] + round((pool.slot_size - B.length_tiles()) / 2)
	B.berth_lot = slot[1]
	var/moved = B.shift(x, y, box[5])
	B.berth_lot = 0
	if (!moved)
		spacecraft_lane_release(ship_id)
		return B.last_refusal
	S.crew_message(SPAN_NOTICE("The [S.name] pulls away into open space."))
	return null

// The place her token has reached, or null.
/// Returns the station token within arrival range of the ship's token, or null if none.
/obj/structure/chart_helm/orbit/proc/landfall()
	var/datum/chart/orbit/C = orbit_chart()
	if (!C || !token)
		return null
	for (var/datum/chart_token/station/O in C.tokens)
		if (chart_distance(token.x, token.y, O.x, O.y) <= CHART_ARRIVE_RANGE)
			return O
	return null

// The lot a place on the chart is, or 0.
/// Returns the orbit lot of place, or 0 when it has none.
/obj/structure/chart_helm/orbit/proc/lot_of(datum/chart_token/station/place)
	if (!place)
		return 0
	if (place.owner == "arrival")
		return orbit_arrival_lot()
	var/list/owned = orbit_owned_lots(place.owner)
	return owned.len ? owned[1] : 0

// Her token has reached the end of its course: she closes the place there.
// TRUE when she lies off it.
/// Brings the ship out of the lanes at the place it is near. Returns TRUE on success, FALSE otherwise.
/obj/structure/chart_helm/orbit/proc/arrive()
	var/datum/craft/S = helm_craft()
	if (!S || !token || !in_lanes())
		return FALSE
	var/datum/chart_token/station/place = landfall()
	// A site is built when the first ship reaches it (orbit_sites.dm).
	var/datum/chart_token/station/site/found = place
	if (istype(found) && found.site)
		var/why = found.site.load()
		if (why)
			S.crew_message(SPAN_WARNING("The [S.name] cannot close [place.name]: [why]. She holds off in open space."))
			return FALSE
	var/lot = lot_of(place)
	if (!lot)
		S.crew_message(SPAN_NOTICE("The [S.name] lies still in open space."))
		return FALSE
	if (!spacecraft_welcome(lot, party))
		S.crew_message(SPAN_WARNING("[capitalize(place.name)] does not answer: no docking port there welcomes you. The [S.name] holds off in open space."))
		return FALSE
	var/datum/craft_body/turfs/spacecraft/B = S.body
	var/list/at = B.berth_on(lot)
	var/moved = FALSE
	if (at)
		B.berth_lot = lot
		moved = B.shift(at[1], at[2], at[3])
		B.berth_lot = 0
	if (!moved)
		S.crew_message(SPAN_WARNING("The [S.name] cannot close [place.name]: [B.last_refusal]. She holds off in open space."))
		return FALSE
	spacecraft_lane_release(ship_id)
	helm_token()
	if (istype(found) && found.site)
		found.site.charted = TRUE
		found.site.visited = TRUE
	S.crew_message(SPAN_NOTICE("The [S.name] lies off [place.name]."))
	autodock_arrived() // space_traffic/spacecraft_autodock.dm
	return TRUE

// ---- Thrusters ----

/// Returns the reason the ship cannot fire thrusters now, or null when it can.
/obj/structure/chart_helm/orbit/proc/thrust_refusal()
	var/datum/craft/S = helm_craft()
	if (!S)
		return fault
	if (in_lanes())
		return "there is nothing near to steer by out here"
	. = docked_refusal() // spacecraft_docking.dm
	if (.)
		return
	var/datum/craft_body/turfs/spacecraft/B = S.body
	. = B.ready_refusal()
	if (.)
		return
	if (thrust_left > 0)
		return "her thrusters are already firing"
	if (propellant < SPACECRAFT_BURN_PER_TILE)
		return "her tank is dry"
	return null

// Starts her moving up to tiles in a direction. Returns null or why not.
/// Starts thrusting the ship in direction for tiles steps. Returns a refusal text, or null when begun.
/obj/structure/chart_helm/orbit/proc/thrust(direction, tiles)
	autodock_manual() // the pilot has her: space_traffic/spacecraft_autodock.dm
	. = thrust_refusal()
	if (.)
		return
	if (!(direction in cardinal))
		return "pick a direction"
	thrust_left = clamp(round(tiles), 1, SPACECRAFT_MAX_THRUST_TILES)
	thrust_dir = direction
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(spacecraft_thrust_step), src), thrust_delay())
	return null

/// Returns the propellant one tile on her thrusters costs as they are now.
/obj/structure/chart_helm/orbit/proc/thruster_tile_cost()
	return SPACECRAFT_BURN_PER_TILE * thruster_burn_factor() // spacecraft_upkeep.dm

// Both the pilot's thrusters and her docking autopilot move her with this.
/// Moves the ship one tile in thrust_dir over delay deciseconds, paid from her tank. Returns TRUE when she moved.
/obj/structure/chart_helm/orbit/proc/thrust_tile(delay)
	var/datum/craft_body/turfs/spacecraft/B = ship ? ship.body : null
	var/turf/O = B ? B.origin() : null
	if (!O)
		return FALSE
	var/dx = (thrust_dir == EAST) - (thrust_dir == WEST)
	var/dy = (thrust_dir == NORTH) - (thrust_dir == SOUTH)
	// Each tile is shown as a glide lasting the step (craft/glide.dm).
	B.glide_time = delay
	. = B.move_to(O.x + dx, O.y + dy, NORTH)
	B.glide_time = 0
	if (!.)
		tile_took = 0
		return
	thrust_tile_at = world.time
	tile_took = delay
	var/cost = thruster_tile_cost()
	propellant = max(0, propellant - cost)
	thruster_wear(cost)

// One tile on her thrusters. TRUE when she moved.
/// Moves the ship one tile along its thrust direction, using propellant. Returns FALSE when it cannot move.
/obj/structure/chart_helm/orbit/proc/thrust_one()
	var/datum/craft/S = helm_craft()
	var/datum/craft_body/turfs/spacecraft/B = S ? S.body : null
	var/turf/O = B ? B.origin() : null
	if (!O || propellant < thruster_tile_cost())
		thrust_left = 0
		return FALSE
	var/delay = thrust_delay()
	if (!thrust_tile(delay))
		B.glide_rest(delay)
		thrust_left = 0
		S.crew_message(SPAN_WARNING("Her thrusters cut out: [B.last_refusal]."))
		return FALSE
	thrust_left = max(0, thrust_left - 1)
	if (propellant < thruster_tile_cost() && thrust_left > 0)
		thrust_left = 0
		S.crew_message(SPAN_WARNING("Her thrusters sputter out: the tank is dry."))
	if (thrust_left <= 0)
		B.glide_rest(delay)
	return TRUE

/// Advances a thrust burn of orbit helm H by one step and schedules the next while thrust remains.
/proc/spacecraft_thrust_step(obj/structure/chart_helm/orbit/H)
	if (!H || QDELETED(H) || H.thrust_left <= 0)
		return
	if (H.thrust_one() && H.thrust_left > 0)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(spacecraft_thrust_step), H), H.thrust_delay())

// ---- At the console ----

/obj/structure/chart_helm/orbit/read_text()
	if (!helm_craft())
		return fault
	. = ..()
	var/datum/chart_token/place = lies_at()
	. += "<br>[place ? "She lies off [place.name]." : "She is in open space, in the lanes."]"
	. += "<br>Propellant: [round(propellant, 0.1)]/[SPACECRAFT_TANK]."
	. += "<br>[thruster_text()]"
	. += "<br>Transponder: [transponder() ? "on" : (space_transponder_box(src) ? "off" : "none fitted")]."
	if (autodock_running())
		. += "<br>Autopilot: [autodock.doing()]."
	var/datum/craft_body/turfs/spacecraft/B = ship ? ship.body : null
	if (B && B.deck_count() > 1)
		. += "<br>Decks: [B.deck_count()]."
	if (length(fault))
		. += "<br>She cannot fly as she is: [fault]."

/obj/structure/chart_helm/orbit/attack_hand(mob/living/human/H)
	if (istype(H) && !helm_token())
		to_chat(H, SPAN_WARNING(fault))
		return
	mfd_context_station_used(H, src) // context_mfd.dm: the context display follows her helm
	return ..()

/obj/structure/chart_helm/orbit/extra_orders(mob/living/human/H)
	. = list("Docking view", "Thrusters", "Name her")
	// Hard docking to the port she lies against (spacecraft_docking.dm).
	if (length(docked_ports()))
		. += "Undock"
	else if (dock_candidate())
		. += "Hard dock"
	// Flying herself (space_traffic/spacecraft_autodock.dm).
	if (autodock_running() || fly_to_dock)
		. += "Take control"
	else
		. += "Fly and dock"
	if (space_transponder_box(src))
		. += transponder_on ? "Transponder off" : "Transponder on"

/obj/structure/chart_helm/orbit/ordered(mob/living/human/H, choice)
	party = party_train_party_of(H)
	// Any order that steers her takes her off the autopilot.
	if (choice in list("Burn", "Cut the engines", "Full stop", "Lay a course", "Hard dock", "Undock", "Take control"))
		autodock_manual()

/obj/structure/chart_helm/orbit/extra_order(mob/living/human/H, choice)
	// The docking view (docking_view.dm): ranges to the ports near her and her thrusters a tile at a time.
	if (choice == "Docking view")
		if (in_lanes())
			to_chat(H, SPAN_WARNING("There is nothing near to dock with out here."))
			return
		docking_view_open(H, src)
		return
	if (choice == "Take control")
		return
	if (choice == "Transponder on" || choice == "Transponder off")
		transponder_switch(choice == "Transponder on")
		to_chat(H, SPAN_NOTICE(transponder_on ? "Her transponder answers radar again." : "Her transponder is off: radar sees a bare blip."))
		return
	if (choice == "Fly and dock")
		autodock_order(H)
		return
	if (choice == "Hard dock" || choice == "Undock")
		var/refused = choice == "Undock" ? undock(H) : hard_dock(H)
		if (refused)
			to_chat(H, SPAN_WARNING("[capitalize(refused)]."))
		return
	if (choice == "Name her")
		var/new_name = player_input(H, "Name her.", name, ship_name || "spacecraft", "text", null, TRUE)
		if (!new_name || QDELETED(src) || !within_reach(H, src))
			return
		new_name = sanitize(copytext(new_name, 1, 40))
		if (!length(new_name))
			return
		set_ship_name(new_name)
		to_chat(H, SPAN_NOTICE("She is the [ship_name]."))
		return
	var/why = thrust_refusal()
	if (why)
		to_chat(H, SPAN_WARNING("[capitalize(why)]."))
		return
	var/list/dirs = list("North" = NORTH, "East" = EAST, "South" = SOUTH, "West" = WEST)
	var/pick = WWinput(H, "Fire her thrusters which way? Each tile costs a unit of propellant ([round(propellant)] left).", name, "Cancel", list("North", "East", "South", "West", "Cancel"))
	if (!dirs[pick] || QDELETED(src) || !within_reach(H, src))
		return
	var/tiles = player_input(H, "How many tiles (1 to [SPACECRAFT_MAX_THRUST_TILES])?", name, 1, "num", null, TRUE)
	if (!tiles || QDELETED(src) || !within_reach(H, src))
		return
	why = thrust(dirs[pick], tiles)
	if (why)
		to_chat(H, SPAN_WARNING("[capitalize(why)]."))
		return
	tell_crew(SPAN_NOTICE("[H] fires the [ship ? ship.name : "ship"]'s thrusters."))

/// Renames the ship, its hull and its chart token to new_name.
/obj/structure/chart_helm/orbit/proc/set_ship_name(new_name)
	ship_name = new_name
	if (!helm_craft())
		return
	var/datum/craft_body/turfs/spacecraft/B = ship.body
	B.hull_name = new_name
	ship.name = new_name
	if (token)
		token.name = new_name

/obj/structure/chart_helm/orbit/attackby(obj/item/W, mob/user)
	// A spacecraft plan or blank paper (spacecraft_plan.dm).
	if (ishuman(user) && plan_sheet_used(W, user))
		return
	if (space_transponder_fit(src, W, user)) // space_traffic/spacecraft_transponder.dm
		return
	if (is_tool(W, TOOL_SCREWDRIVER) && space_transponder_remove(src, user))
		return
	// A welder with steel in the other hand refits her thrusters (spacecraft_upkeep.dm).
	if (thruster_refit_attackby(W, user))
		return
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		var/amount = min(SPACECRAFT_TANK - propellant, W.reagents.get_reagent_amount("rocket_propellant"))
		if (amount <= 0)
			to_chat(user, SPAN_WARNING(propellant >= SPACECRAFT_TANK ? "Her tank is full." : "Her tank takes only rocket propellant."))
			return
		W.reagents.remove_reagent("rocket_propellant", amount)
		propellant += amount
		to_chat(user, SPAN_NOTICE("You fill her tank ([round(propellant)]/[SPACECRAFT_TANK])."))
		return
	return ..()

// A spacecraft lying off a station, the beacon or a site is out of reach of
// the chart's hazards (craft/chart_hazards.dm); in the lanes she is not.
/datum/chart_token/spacecraft/exposed()
	return !helm || helm.in_lanes()
