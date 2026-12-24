// Freight driven to another land by an away worker, with one of the faction's
// trucks (faction_vehicles.dm).
//
// An officer asks at the freight board for a bale to go by truck
// (faction_away_travel.dm). A member takes the truck's key and fuels it as for a
// trip after loose goods (faction_away_trips.dm), drives to the board, puts the
// bale on the truck, takes more bales asked for the same way, and drives over the
// border by the crossing a player at the wheel uses (ground_crossing.dm). Over
// there they drive to the nearest board, hand the bales in and drive back with the
// receipts.
//
// Bales lie on an open tile of the truck, since they are too big for a cargo hold.
// Receipts that fit no pocket go into a hold. What to do next is read from what is
// in hand and aboard, so a restart, a border or a visit by the player needs no
// repair. Where the truck cannot go on they finish the trip on foot.
//
// A trip by plane is made the same way, but for the way between the lands
// (faction_away_flying.dm).

#define AWAY_HAUL_PARK 8 // tiles from the board that count as parked at it
#define AWAY_HAUL_FIND 10 // tiles round its last place to look for the truck
#define AWAY_HAUL_ABROAD 100 // tiles they reckon with beyond the border
#define AWAY_HAUL_SPARE 4 // fuel for that way there and back, in low gear and with detours
#define AWAY_HAUL_TRIES 3 // drives that fail before they go on on foot
#define AWAY_HAUL_RETRY (40 SECONDS) // past the wait after a refused crossing
#define AWAY_HAUL_GOALS 3 // places at the border they try to drive to
#define AWAY_HAUL_APART 12 // tiles between those
#define AWAY_HAUL_INLAND 6 // tiles in from the border they line up at
#define AWAY_HAUL_WALK 40 // farther than this is walked in legs

/datum/agent_character/disconnect/away
	var/haul_tries = 0
	var/list/haul_from // where the truck stood before the trip

// --- The record -----------------------------------------------------------------------

/// The valid truck or ship fields of errand: "truck" (its lock id) or "ship" (her id in the faction's record), "air" for a plane, "at" and "home" (list(x, y)), "stuck" and "more" (contract = seal).
/proc/away_haul_clean(list/errand)
	. = list()
	var/kind = errand["ship"] ? "ship" : "truck"
	if (!istext(errand[kind]) || !length(errand[kind]) || length(errand[kind]) > 64)
		return
	.[kind] = errand[kind]
	.["stuck"] = errand["stuck"] ? 1 : 0
	.["air"] = errand["air"] ? 1 : 0
	for (var/field in list("at", "home"))
		var/list/spot = errand[field]
		if (islist(spot) && spot.len == 2 && isnum(spot[1]) && isnum(spot[2]))
			.[field] = spot.Copy()
	var/list/more = list()
	if (islist(errand["more"]))
		for (var/contract in errand["more"])
			if (more.len >= AWAY_HAUL_BALES - 1)
				break
			if (!istext(contract) || !length(contract) || length(contract) > 64)
				continue
			var/seal = errand["more"][contract]
			if (istext(seal) && length(seal) && length(seal) <= 64)
				more[contract] = seal
	.["more"] = more

/// The truck of the trip H is on, when it stands under them or near its last place in this land, or null.
/mob/living/human/proc/away_errand_truck()
	var/id = length(away_errand) ? away_errand["truck"] : null
	if (!id)
		return null
	for (var/obj/structure/vehicleparts/frame/F in loc)
		if (F.axis && F.axis.keyed_vehicle_id == id)
			return F.axis
	var/list/at = away_errand["at"]
	if (!at)
		return null
	for (var/obj/structure/vehicleparts/axis/A in range(AWAY_HAUL_FIND, locate(at[1], at[2], map.edge_crossing_z)))
		if (A.keyed_vehicle_id == id && !QDELETED(A))
			return A

/// TRUE when H stands on A.
/mob/living/human/proc/away_errand_riding(obj/structure/vehicleparts/axis/A)
	if (!A || !isturf(loc))
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in loc)
		if (F.axis == A)
			return TRUE
	return FALSE

/// The bales and receipts of the trip H is on that lie on A or in its holds.
/mob/living/human/proc/away_errand_aboard(obj/structure/vehicleparts/axis/A)
	. = list()
	if (QDELETED(A))
		return
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		for (var/obj/item/I in F.loc) // any storey: the vehicle frame carries its whole tile
			if (away_errand_due(I))
				. += I
	for (var/obj/structure/cargo_hold/hold in away_truck_holds(A, src))
		for (var/obj/item/weapon/paper/freight_receipt/R in hold.storage)
			if (away_errand_due(R))
				. += R

/// The truck of the trip under way, noted as what they work with so nobody else takes it. Null when there is none here.
/datum/agent_character/disconnect/away/proc/errand_truck()
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/A = H.away_errand_truck()
	if (A)
		SET_WEAK(work_spot, A)
		task = "errand"
		H.away_errand["at"] = list(A.x, A.y)
	else if (task == "errand")
		SET_WEAK(work_spot, null)
		task = null
	return A

// --- Is there a truck for it? -----------------------------------------------------------

/// Places to line up at for the drive over the border into the land id, nearest to A first: list of list(turf, direction).
/datum/agent_character/disconnect/away/proc/haul_goals(obj/structure/vehicleparts/axis/A, id)
	. = list()
	if (A.z != map.edge_crossing_z)
		return
	var/list/left = list()
	for (var/side in away_travel_sides(id))
		for (var/at in region_edge_dry(side, id))
			if (at <= AWAY_HAUL_INLAND || at > region_edge_length(side) - AWAY_HAUL_INLAND)
				continue
			var/turf/T = region_edge_turf(side, at, AWAY_HAUL_INLAND)
			if (region_edge_ground(T, TRUE))
				left[T] = region_edge_dir(side)
	while (left.len && length(.) < AWAY_HAUL_GOALS)
		var/turf/best
		for (var/turf/T as anything in left)
			if (!best || get_dist(T, A) < get_dist(best, A))
				best = T
		. += list(list(best, left[best]))
		for (var/turf/T as anything in left.Copy())
			if (get_dist(T, best) < AWAY_HAUL_APART)
				left -= T

/// TRUE when A holds too little fuel for the way to the land id and back.
/datum/agent_character/disconnect/away/proc/haul_short(obj/structure/vehicleparts/axis/A, id)
	if (istype(A, /obj/structure/vehicleparts/axis/aircraft))
		return plane_short(A, id)
	var/list/goals = haul_goals(A, id)
	if (!goals.len)
		return TRUE
	return A.drive_range_tiles() < (get_dist(A, goals[1][1]) + AWAY_HAUL_ABROAD) * AWAY_HAUL_SPARE

/// A truck, or a plane for a bale to be flown, of the faction's that can take C over the border, with its key and fuel at hand, or null.
/datum/agent_character/disconnect/away/proc/find_haul_truck(obj/craft_contract/abroad/C)
	var/mob/living/human/H = body
	if (!may_do("vehicles"))
		return null
	for (var/list/row in map.faction_vehicles(H.civilization))
		var/obj/structure/vehicleparts/axis/A = row["z"] == H.z ? faction_vehicle_axis(row) : null
		if (!A || istype(A, /obj/structure/vehicleparts/axis/aircraft) != C.by_plane || get_dist(A, H) > route_max || !haul_truck_fits(A) || !find_vehicle_key(A))
			continue
		if (C.by_plane ? !plane_runway(A, C.dest_region) || !plane_runway(A, flight_plan_here()) : !length(haul_goals(A, C.dest_region)))
			continue
		if (!haul_short(A, C.dest_region) || find_trip_fuel(A))
			return A
	return null

/// TRUE when A may be taken, can cross a border and has an open tile for bales.
/datum/agent_character/disconnect/away/proc/haul_truck_fits(obj/structure/vehicleparts/axis/A)
	if (istype(A, /obj/structure/vehicleparts/axis/aircraft))
		return plane_fits(A)
	return truck_usable(A) && A.keyed_vehicle_id && A.ground_crossing_kind() && extraction_vehicle_axis_path(A.type) && !haul_trailer(A) && haul_bed(A)

/// The trailer hitched to A, which could not cross with it, or null.
/proc/haul_trailer(obj/structure/vehicleparts/axis/A)
	for (var/obj/structure/closet/crate/rover_trailer/T in rover_trailers)
		if (!QDELETED(T) && T.hitch == A)
			return T

/// The tile of A that bales are set down on: open, not a seat, and near the middle in a plane, which must stay in balance. Null when there is none.
/datum/agent_character/disconnect/away/proc/haul_bed(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/axis/aircraft/plane = A
	var/list/middle = istype(plane) ? plane.ils_centre() : null
	var/best = INFINITY
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (!isturf(F.loc) || !route_step_safe(F.loc))
			continue
		var/open = TRUE
		for (var/obj/O in F.loc) // any storey: the vehicle frame carries its whole tile
			if (istype(O, /obj/structure/bed) || (O.density && !istype(O, /obj/structure/vehicleparts)))
				open = FALSE
				break
		if (open && !middle)
			return F.loc
		var/off = middle ? abs(F.x - middle[1]) + abs(F.y - middle[2]) : 0
		if (open && off < best)
			best = off
			. = F.loc

/// Gives the truck up before the trip has begun.
/datum/agent_character/disconnect/away/proc/haul_cancel()
	if (task != "errand")
		return
	drop_site()
	task = null
	haul_from = null

/// Gets the truck to board Q for C, one step at a time; a plane stays where it is. Returns TRUE when it stands there ready, FALSE while that takes, and -1 when it cannot be done.
/datum/agent_character/disconnect/away/proc/haul_ready(obj/craft_contract/abroad/C, obj/structure/berth/quay/Q)
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/A = task == "errand" && !QDELETED(work_spot) ? work_spot : null
	if (!A)
		A = find_haul_truck(C)
		if (!A)
			return -1
		SET_WEAK(work_spot, A)
		SET_WEAK(trip_key, find_vehicle_key(A))
		task = "errand"
		haul_tries = 0
		haul_from = list(A.x, A.y)
	if (!haul_truck_fits(A) || QDELETED(trip_key))
		return -1
	if (trip_key.loc != H)
		if (has_failed(trip_key))
			return -1
		fetch(trip_key)
		return FALSE
	// In a pocket it leaves both hands for the wheel and the bales.
	if (H.item_is_in_hands(trip_key) && !H.equip_to_slot_if_possible(trip_key, slot_l_store, FALSE, TRUE) && !H.equip_to_slot_if_possible(trip_key, slot_r_store, FALSE, TRUE))
		return -1
	if (haul_short(A, C.dest_region))
		if (!find_trip_fuel(A))
			return -1
		trip_fuel(A)
		return FALSE
	if (put_away_stock())
		return FALSE
	if (!C.by_plane && away_truck_dist(A, get_turf(Q)) > AWAY_HAUL_PARK)
		if (haul_tries >= AWAY_HAUL_TRIES)
			return -1
		if (world.time >= next_errand_at)
			haul_drive(A, get_turf(Q))
		return FALSE
	return TRUE

/// The first bale is in hand: the truck belongs to the trip from here on.
/datum/agent_character/disconnect/away/proc/haul_begin()
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/A = work_spot
	H.away_errand["truck"] = A.keyed_vehicle_id
	H.away_errand["air"] = istype(A, /obj/structure/vehicleparts/axis/aircraft)
	H.away_errand["at"] = list(A.x, A.y)
	H.away_errand["home"] = haul_from
	H.away_errand["stuck"] = 0
	H.away_errand["more"] = list()
	haul_tries = 0

/// TRUE when the pay in bale B is nothing, or coins of the kind in first (when given).
/proc/away_haul_pay_fits(obj/item/freight_bale/B, obj/item/freight_bale/first)
	var/list/pay = B?.pay_holder()?.contents
	if (!length(pay))
		return !!B
	var/obj/item/stack/money/coins = pay[1]
	if (pay.len > 1 || !istype(coins))
		return FALSE
	var/obj/item/other = length(first?.pay_holder()?.contents) ? first.pay_holder().contents[1] : null
	return !other || other.type == coins.type

/// Another bale asked for the same way for the same land, at a board near A, or null. Its coins must be the kind they
/// already carry, or they would run out of pockets.
/datum/agent_character/disconnect/away/proc/find_haul_more(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	var/list/E = H.away_errand
	var/plane = istype(A, /obj/structure/vehicleparts/axis/aircraft)
	if (length(E["more"]) >= AWAY_HAUL_BALES - 1 || (plane && away_plane_full(A)))
		return null
	var/obj/item/freight_bale/first
	for (var/obj/item/freight_bale/B in H.away_errand_aboard(A) + H.contents)
		if (!away_haul_pay_fits(B, first))
			return null
		if (!first || length(B.pay_holder()?.contents))
			first = B
	for (var/obj/structure/berth/quay/Q in sea_harbours)
		if (Q.z != H.z || storey_of(Q) || has_failed(Q) || away_truck_dist(A, get_turf(Q)) > (plane ? route_max : AWAY_HAUL_PARK))
			continue
		for (var/obj/craft_contract/abroad/C in Q.abroad_contracts(CONTRACT_OPEN))
			if ((plane ? C.by_plane : C.by_truck) && C.ordered_by == H.civilization && C.dest_region == E["dest"] && !has_failed(C) && (!C.deposit || errand_deposit(C)) && !errand_claimed(C) && away_haul_pay_fits(C.bale(), first))
				return C
	return null

// --- The trip ------------------------------------------------------------------------------

/// One step of the trip with truck A in the land here.
/datum/agent_character/disconnect/away/proc/haul_errand(obj/structure/vehicleparts/axis/A, here)
	var/mob/living/human/H = body
	var/list/E = H.away_errand
	var/obj/item/freight_bale/held
	for (var/obj/item/freight_bale/B in H.contents)
		if (H.away_errand_due(B))
			held = B
	var/obj/item/freight_bale/bale
	var/obj/item/weapon/paper/freight_receipt/receipt
	for (var/obj/item/I in H.away_errand_aboard(A))
		if (istype(I, /obj/item/freight_bale))
			bale = bale || I
		else
			receipt = receipt || I
	if (haul_tries >= AWAY_HAUL_TRIES && !E["stuck"])
		E["stuck"] = 1
		haul_tries = 0
		log_game("Away travel: [owner]'s character [H.real_name] could not drive [A.name] on from [A.x],[A.y],[A.z] and goes on on foot.")
	if (errand_tries >= AWAY_HAUL_TRIES * 4 && !E["turned"] && (held || bale))
		E["turned"] = 1
		errand_tries = 0
	var/outward = (held || bale) && !E["turned"]
	if (here != E["dest"] && here != E["origin"]) // down in a land on the way
		haul_over(A, E[outward ? "dest" : "origin"])
		return
	if (here == E["dest"])
		if (outward)
			haul_hand_in(A, nearest_board(), held, held || bale)
		else if (held)
			haul_set_down(A, held)
		else if (E["stuck"] && receipt && hand_free())
			haul_take(A, receipt)
		else if (!E["stuck"] && haul_paper())
			haul_stow(A, haul_paper())
		else
			haul_over(A, E["origin"])
		return
	if (outward && !E["stuck"])
		if (held)
			haul_set_down(A, held)
			return
		var/obj/craft_contract/abroad/C = find_haul_more(A)
		if (!C)
			haul_over(A, E["dest"])
		else if (!at_board(C.loc))
			walk_far(get_turf(C.loc), 1, C.loc)
		else if (take_offer(C))
			E["more"][C.contract_id] = C.seal_code
			log_game("Away travel: [owner]'s character [H.real_name] took freight [C.contract_id] for [C.dest_region] too.")
		else
			note_failed(C)
		return
	// Home again, or never got away: what is left goes back to its board.
	if (outward)
		E["turned"] = 1
	var/obj/item/on_them = held || H.away_errand_goods()
	var/obj/item/due = on_them || receipt || bale
	var/obj/structure/berth/quay/Q = due && errand_tries < AWAY_HAUL_TRIES * 4 ? errand_board(due) : null
	if (Q)
		haul_hand_in(A, Q, on_them, due)
	else if (!E["stuck"] && E["home"] && get_dist(A, locate(E["home"][1], E["home"][2], A.z)) > AWAY_HAUL_PARK / 2)
		haul_drive(A, locate(E["home"][1], E["home"][2], A.z))
	else if (!haul_key_back(A) && !step_off(A))
		haul_end(A)

/// Brings the truck to board Q and hands in due there: carried by them already, or still aboard.
/datum/agent_character/disconnect/away/proc/haul_hand_in(obj/structure/vehicleparts/axis/A, obj/structure/berth/quay/Q, obj/item/carried, obj/item/due)
	var/mob/living/human/H = body
	if (!Q)
		errand_failed()
	else if (!carried && !H.away_errand["stuck"] && !H.away_errand["air"] && away_truck_dist(A, get_turf(Q)) > AWAY_HAUL_PARK)
		haul_drive(A, get_turf(Q))
	else if (carried)
		visit_board(Q, carried)
	else if (!hand_free() && haul_paper())
		haul_stow(A, haul_paper())
	else if (!hand_free())
		errand_failed()
	else
		haul_take(A, due)

/// A receipt in hand, or null.
/datum/agent_character/disconnect/away/proc/haul_paper()
	var/mob/living/human/H = body
	for (var/obj/item/weapon/paper/freight_receipt/R in list(H.get_active_hand(), H.get_inactive_hand()))
		return R

/// Walks up to the truck's tile T from far off. Returns TRUE when they are close enough for a short walk.
/datum/agent_character/disconnect/away/proc/haul_near(turf/T)
	if (get_dist(body, T) <= AWAY_HAUL_WALK)
		return TRUE
	walk_far(T, AWAY_HAUL_WALK / 2)
	return FALSE

/// Sets B, a bale or a receipt, down on the truck.
/datum/agent_character/disconnect/away/proc/haul_set_down(obj/structure/vehicleparts/axis/A, obj/item/B)
	var/mob/living/human/H = body
	var/turf/T = haul_bed(A)
	if (!T || has_failed(A))
		errand_failed()
	else if (stands_on(T))
		H.unEquip(B)
	else if (haul_near(T))
		walk_short_route(T, A)

/// Takes I off the truck, from its bed or a hold.
/datum/agent_character/disconnect/away/proc/haul_take(obj/structure/vehicleparts/axis/A, obj/item/I)
	if (has_failed(I))
		errand_failed()
		return
	if (!haul_near(get_turf(I)))
		return
	if (isturf(I.loc))
		fetch(I)
		return
	for (var/obj/structure/cargo_hold/hold in away_truck_holds(A, body))
		if ((I in hold.storage) && trip_beside(hold) && !bring_to_hand(I))
			note_failed(I)

/// Puts I, in hand, into a hold of the truck, or on the floor of a plane without one.
/datum/agent_character/disconnect/away/proc/haul_stow(obj/structure/vehicleparts/axis/A, obj/item/I)
	var/mob/living/human/H = body
	var/obj/structure/cargo_hold/hold = trip_room(A, I)
	if (!hold && H.away_errand["air"])
		haul_set_down(A, I)
		return
	if (!hold || has_failed(hold))
		errand_failed()
		return
	if (!haul_near(get_turf(hold)) || !trip_beside(hold))
		return
	if (!bring_to_hand(I))
		errand_failed()
		return
	usr = H
	H.use_by_hand(hold, I)
	if (I.loc == H)
		errand_failed()

/// Over the border into the land id: with the truck or plane, or on foot when it is stuck.
/datum/agent_character/disconnect/away/proc/haul_over(obj/structure/vehicleparts/axis/A, id)
	var/mob/living/human/H = body
	if (H.away_errand["stuck"])
		if (H.away_errand["air"] && !length(away_travel_sides(id)))
			end_errand() // no road leads there: they stay where the plane left them
		else
			go_over(id)
	else if (H.away_errand["air"] ? !away_plane_peers_ready(id) : !away_travel_peer_ready(id, TRUE))
		errand_failed()
	else
		haul_drive(A, null, id)

// --- At the wheel --------------------------------------------------------------------------

/// Goes to the wheel, then drives A in the background: near goal, or over the border into the land over_id.
/datum/agent_character/disconnect/away/proc/haul_drive(obj/structure/vehicleparts/axis/A, turf/goal, over_id)
	var/mob/living/human/H = body
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	if (!seat || (seat.buckled_mob && seat.buckled_mob != H) || has_failed(seat) || away_player_near(get_turf(A)))
		haul_failed()
		return
	if (H.get_active_hand() && H.get_inactive_hand())
		// Coins stay in hand; one hand is for the wheel.
		if (haul_paper())
			haul_stow(A, haul_paper())
		else
			errand_failed()
		return
	if (!stands_on(seat.loc))
		if (haul_near(seat.loc))
			walk_short_route(seat.loc, seat)
		return
	haul_roll(A, goal, over_id)

/// Notes a drive that got nowhere.
/datum/agent_character/disconnect/away/proc/haul_failed()
	haul_tries++
	next_errand_at = world.time + AWAY_HAUL_RETRY

/// Drives, from the seat's tile, until A is there, over the border or stuck. A plane for another land is left in the air, on its way.
/datum/agent_character/disconnect/away/proc/haul_roll(obj/structure/vehicleparts/axis/A, turf/goal, over_id)
	set waitfor = FALSE
	busy = TRUE
	try
		var/mob/living/human/H = body
		usr = H
		var/there = FALSE
		var/started = world.time
		if (H.get_active_hand())
			H.swap_hand()
		var/flown = FALSE
		if (take_the_wheel(A))
			if (over_id && H.away_errand["air"])
				flown = plane_set_off(A, over_id)
			else if (over_id)
				for (var/list/spot in haul_goals(A, over_id))
					if (drive_to(A, spot[1], 0, spot[2], over_id))
						there = drive_over(A)
						break
					if (!at_the_wheel(A))
						break
				// The crossing has hold of them: they come out on the far side, or stay here.
				while (there && !QDELETED(A) && A.ground_edge_asking)
					sleep(2)
				there = FALSE
				if (!QDELETED(A) && A.ground_edge_refused_at >= started)
					log_game("Away travel: [owner]'s character could not drive [A.name] on into [over_id]: [A.ground_edge_refused_why]")
			else
				there = drive_to(A, goal, AWAY_HAUL_PARK / 2)
		if (still_registered() && !QDELETED(A) && !flown)
			leave_the_wheel(A)
			if (there)
				haul_tries = 0
			else
				haul_failed()
	catch (var/exception/E)
		busy = FALSE
		away_drive_stop(A)
		throw E
	busy = FALSE

// --- Home again ------------------------------------------------------------------------------

/// Carries the truck's key back to a stockpile. Returns FALSE when that is done or cannot be.
/datum/agent_character/disconnect/away/proc/haul_key_back(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	var/obj/item/vehicle_key/K
	for (var/obj/item/vehicle_key/each in H.contents)
		if (each.matches(A))
			K = each
	if (!K || has_failed(K) || errand_tries >= AWAY_HAUL_TRIES * 4)
		return FALSE
	// They may have come home far from their bed; the stockpiles are reckoned from it.
	find_own_bed()
	if (bed)
		home = get_turf(bed)
	var/list/row = any_store_for(K, TRUE)
	var/list/tiles = row ? store_tiles(row, K) : null
	if (!length(tiles))
		return FALSE
	if (storey_of(H) || !(H.loc in tiles))
		walk_far(tiles[1], 0, K)
		return TRUE
	if (!bring_to_hand(K) || !H.unEquip(K))
		note_failed(K)
	return TRUE

/// Gets them off A, which nobody gets up from again. Returns FALSE when they are off or can't.
/datum/agent_character/disconnect/away/proc/step_off(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	if (!H.away_errand_riding(A) || has_failed(A))
		return FALSE
	walk_short_route(vehicle_exits(A, home || get_turf(A)), A)
	return TRUE

/// The truck is done with; the rest of the trip is the walk home.
/datum/agent_character/disconnect/away/proc/haul_end(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	for (var/list/row in map.faction_vehicles(H.civilization))
		if (row["id"] == A.keyed_vehicle_id)
			faction_vehicle_axis(row, A)
	H.away_errand -= "truck"
	errand_truck()
	errand_tries = 0

/// What a player who joins on the way should know, or null when the trip has no truck here.
/datum/agent_character/disconnect/away/proc/haul_text()
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/A = H.away_errand_truck()
	if (!A)
		return null
	var/bales = 0
	var/receipts = 0
	for (var/obj/item/I in H.away_errand_aboard(A) + H.GetAllContents())
		if (H.away_errand_due(I))
			if (istype(I, /obj/item/freight_bale))
				bales++
			else
				receipts++
	var/what = bales ? "[bales] bale\s for [safehouse_forward_land_name(H.away_errand["dest"])]" : (receipts ? "[receipts] signed receipt\s to bring back to [safehouse_forward_land_name(H.away_errand["origin"])]" : "nothing left to deliver")
	return " You are on a trip with \the [A] and have [what]. Your character carries on when you leave. To send them home instead, choose Stay in this land under While Away."

#undef AWAY_HAUL_PARK
#undef AWAY_HAUL_FIND
#undef AWAY_HAUL_ABROAD
#undef AWAY_HAUL_SPARE
#undef AWAY_HAUL_TRIES
#undef AWAY_HAUL_RETRY
#undef AWAY_HAUL_GOALS
#undef AWAY_HAUL_APART
#undef AWAY_HAUL_INLAND
#undef AWAY_HAUL_WALK
