// Trips with the faction's truck by an away worker (faction_away_work.dm): when
// loose goods lie far from the stockpiles, they take the key of a vehicle the
// faction has recorded (faction_vehicles.dm), fuel it from the stockpiles, drive
// out (faction_away_driving.dm), load its cargo holds, drive back, carry the goods
// to the stockpiles and put the key back. Whoever does vehicles and hauling in the
// faction's work details does this.
//
// Each step is worked out afresh from where the truck stands and what is in it, so
// a trip that night, danger or a returning player breaks off is taken up again by
// the next worker. Goods left aboard are brought home before any more are fetched.

#define AWAY_TRIP_FAR 12 // tiles from the stockpiles before a load is worth driving for
#define AWAY_TRIP_LOADS 8 // such loads lying together before a trip is worth it
#define AWAY_TRIP_GATHER 8 // tiles round the truck they gather from
#define AWAY_TRIP_BESIDE 5 // tiles from the truck that count as there
#define AWAY_TRIP_MAX 110 // farthest load they drive for
#define AWAY_TRIP_POUR (1 SECOND)
#define AWAY_TRIP_AGAIN (10 MINUTES) // after a drive that did not get there

/datum/agent_character/disconnect/away
	var/obj/item/vehicle_key/trip_key
	var/turf/trip_goal // where the goods lie
	var/trip_step // "key", "fuel", "out", "load", "home" or "unload"
	var/next_trip_look = 0
	var/trip_put_off = 0 // no trips before this time
	var/trips = 0

// --- The truck ---------------------------------------------------------------------

/// The cargo holds aboard A that open to H.
/proc/away_truck_holds(obj/structure/vehicleparts/axis/A, mob/living/human/H)
	. = list()
	for (var/obj/structure/cargo_hold/hold in A.vehicle_store(TRUE))
		if (hold.storage && vehicle_store_open_to(hold, H))
			. += hold

/// The nearest tile of A's to T, in tiles.
/proc/away_truck_dist(obj/structure/vehicleparts/axis/A, turf/T)
	. = INFINITY
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		. = min(., get_dist(F, T))

/// What lies in A's holds and has a place in a stockpile.
/datum/agent_character/disconnect/away/proc/trip_cargo(obj/structure/vehicleparts/axis/A)
	. = list()
	for (var/obj/structure/cargo_hold/hold in away_truck_holds(A, body))
		for (var/obj/item/I in hold.storage)
			if (!has_failed(I) && store_for(I))
				. += I

/// A hold aboard A with room for I (any load when null), or null.
/datum/agent_character/disconnect/away/proc/trip_room(obj/structure/vehicleparts/axis/A, obj/item/I)
	for (var/obj/structure/cargo_hold/hold in away_truck_holds(A, body))
		if (I ? hold.storage.can_be_inserted(I, TRUE) : hold.storage.contents.len < hold.max_storage)
			return hold
	return null

/// A's key: carried, else in a stockpile.
/datum/agent_character/disconnect/away/proc/find_vehicle_key(obj/structure/vehicleparts/axis/A)
	for (var/obj/item/vehicle_key/K in body.contents + stored_items())
		if (K.matches(A) && !has_failed(K) && (K.loc == body || !claimed(K)))
			return K
	return null

/// TRUE when a worker may take the truck A out, and it has a hold for goods.
/datum/agent_character/disconnect/away/proc/truck_usable(obj/structure/vehicleparts/axis/A)
	return !istype(A, /obj/structure/vehicleparts/axis/aircraft) && !istype(A, /obj/structure/vehicleparts/axis/ship/submarine) && vehicle_free(A) && length(away_truck_holds(A, body))

/// TRUE when a worker may take A out: whole, standing empty, and nobody playing is by it.
/datum/agent_character/disconnect/away/proc/vehicle_free(obj/structure/vehicleparts/axis/A)
	if (QDELETED(A) || !isturf(A.loc) || A.z != body.z || has_failed(A) || claimed(A) || !A.engine || A.moving || A.tipped || (A.driver && A.driver != body))
		return FALSE
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	return seat && (!seat.buckled_mob || seat.buckled_mob == body) && !away_player_near(get_turf(A))

// --- Is there a trip to make? ------------------------------------------------------------

/// Loose goods the truck could fetch: far from every stockpile that takes them, and out of everyone's way.
/datum/agent_character/disconnect/away/proc/far_goods(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	. = list()
	for (var/obj/item/I in map.faction_haul_goods(H.civilization, H.z))
		if (get_dist(I, A) > AWAY_TRIP_MAX || storey_of(I) || !away_goods_loose(I) || has_failed(I) || claimed(I) || away_player_near(I.loc))
			continue
		var/list/row = store_for(I)
		if (row && get_dist(I, locate(row["x1"], row["y1"], row["z"])) >= AWAY_TRIP_FAR)
			. += I

/// Where to drive for goods: the load with the most others round it, or null when too few lie together.
/datum/agent_character/disconnect/away/proc/find_trip_goal(obj/structure/vehicleparts/axis/A)
	var/list/goods = far_goods(A)
	var/most = AWAY_TRIP_LOADS - 1
	for (var/i in 1 to min(goods.len, 60))
		var/obj/item/I = goods[i]
		var/count = 0
		for (var/obj/item/other as anything in goods)
			if (get_dist(I, other) <= AWAY_TRIP_GATHER / 2)
				count++
		if (count > most)
			most = count
			. = I.loc

/// Finds a truck and something to do with it. Returns TRUE when the trip is set.
/datum/agent_character/disconnect/away/proc/find_trip()
	var/mob/living/human/H = body
	if (world.time < trip_put_off)
		return FALSE
	var/obj/item/vehicle_key/carried_key = trip_key?.loc == H ? trip_key : null
	SET_WEAK(work_spot, null)
	for (var/list/row in map.faction_vehicles(H.civilization))
		var/obj/structure/vehicleparts/axis/A = row["z"] == H.z ? faction_vehicle_axis(row) : null
		if (!A || get_dist(A, H) > route_max || !truck_usable(A))
			continue
		SET_WEAK(trip_key, find_vehicle_key(A))
		if (!trip_key)
			continue
		trip_goal = length(trip_cargo(A)) ? null : find_trip_goal(A)
		if (!plan_trip(A))
			continue
		SET_WEAK(work_spot, A)
		task = "trip"
		return TRUE
	// A key from the last trip is still to be put back (put_away_key()).
	SET_WEAK(trip_key, carried_key)
	return FALSE

/// Sets trip_step for A. Returns FALSE when the trip is over or cannot go on.
/datum/agent_character/disconnect/away/proc/plan_trip(obj/structure/vehicleparts/axis/A)
	trip_step = null
	if (!trip_key || QDELETED(trip_key))
		return FALSE
	var/list/cargo = trip_cargo(A)
	var/at_goal = trip_goal && away_truck_dist(A, trip_goal) <= AWAY_TRIP_BESIDE
	if (trip_goal && ((at_goal && !(stock && stock.loc == body) && !find_trip_load(A)) || !trip_room(A)))
		trip_goal = null
		at_goal = FALSE
	if (!trip_goal && !cargo.len)
		return FALSE
	// Nobody sets out for the key of a truck they could not fuel.
	var/short = trip_goal && !at_goal && !cargo.len && A.drive_range_tiles() < trip_range(A)
	if (short && !find_trip_fuel(A))
		return FALSE
	if (trip_key.loc != body)
		trip_step = "key"
		return TRUE
	if (trip_goal && (at_goal || !cargo.len))
		if (at_goal)
			trip_step = "load"
			return TRUE
		trip_step = short ? "fuel" : "out"
		return TRUE
	var/turf/place = trip_store_turf(cargo[1])
	if (!place)
		return FALSE
	trip_step = away_truck_dist(A, place) <= AWAY_TRIP_BESIDE ? "unload" : "home"
	return TRUE

/// Tiles of driving there must be fuel for before setting out: there, back and a way round.
/datum/agent_character/disconnect/away/proc/trip_range(obj/structure/vehicleparts/axis/A)
	return get_dist(A, trip_goal) * 6 + 60

/// The stockpile tile I goes to, or null.
/datum/agent_character/disconnect/away/proc/trip_store_turf(obj/item/I)
	var/list/row = store_for(I)
	var/list/tiles = row ? store_tiles(row, I) : null
	return length(tiles) ? tiles[1] : null

/// The nearest load to put aboard A, or null.
/datum/agent_character/disconnect/away/proc/find_trip_load(obj/structure/vehicleparts/axis/A)
	var/best = INFINITY
	for (var/obj/item/I in far_goods(A))
		var/dist = get_dist(I, body)
		if (dist < best && away_truck_dist(A, I.loc) <= AWAY_TRIP_GATHER && trip_room(A, I))
			best = dist
			. = I

/// A barrel in a stockpile, or in hand, with fuel that A's engine burns and that its tank can take without mixing.
/datum/agent_character/disconnect/away/proc/find_trip_fuel(obj/structure/vehicleparts/axis/A)
	var/obj/structure/engine/internal/E = A.engine
	if (!istype(E) || !E.fueltank?.reagents || !E.fueltank.reagents.get_free_space())
		return null
	var/list/held = E.fueltank.reagents.reagent_list
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in body.contents + stored_items())
		if (has_failed(B) || length(B.reagents?.reagent_list) != 1 || claimed(B))
			continue
		var/datum/reagent/R = B.reagents.reagent_list[1]
		if (!(R.id in E.fuels) || R.volume < 1)
			continue
		if (length(held))
			var/datum/reagent/in_tank = held[1]
			if (held.len > 1 || in_tank.id != R.id)
				continue
		return B
	return null

// --- Making it --------------------------------------------------------------------------------

/// TRUE while the trip goes on.
/datum/agent_character/disconnect/away/proc/trip_wanted()
	return !QDELETED(work_spot) && may_do("vehicles") && may_do("hauling") && truck_usable(work_spot) && plan_trip(work_spot)

/// TRUE when they stand on the truck of the trip they are making.
/datum/agent_character/disconnect/away/proc/on_trip_truck()
	if (!(task in list("trip", "errand")) || QDELETED(work_spot) || !isturf(body.loc) || storey_of(body))
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in body.loc)
		if (F.axis == work_spot)
			return TRUE
	return FALSE

/// One step of the trip.
/datum/agent_character/disconnect/away/proc/work_trip()
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/A = work_spot
	if (tool && put_away_tool())
		return
	switch (trip_step)
		if ("key")
			if (!hand_free() && put_away_stock())
				return
			if (fetch(trip_key))
				// In a pocket it leaves both hands for the wheel and the goods.
				if (!H.l_store)
					H.equip_to_slot_if_possible(trip_key, slot_l_store, FALSE, TRUE)
				else if (!H.r_store)
					H.equip_to_slot_if_possible(trip_key, slot_r_store, FALSE, TRUE)
		if ("fuel")
			trip_fuel(A)
		if ("load")
			trip_load(A)
		if ("unload")
			trip_unload(A)
		if ("out", "home")
			if (put_away_stock())
				return
			var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
			if (!stands_on(seat.loc))
				walk_short_route(seat.loc, seat)
			else
				trip_drive(A)

/// Walks beside A thing that can't be stood on. Returns TRUE when there.
/datum/agent_character/disconnect/away/proc/trip_beside(atom/thing)
	if (body.Adjacent(thing) && (get_dist(body, thing) == 1 || get_turf(thing) == body.loc))
		return TRUE
	var/list/stands = list()
	for (var/d in cardinal)
		var/turf/T = get_step(thing, d)
		if (T && route_step_safe(T))
			stands += T
	if (stands.len)
		walk_short_route(stands, thing)
	else
		note_failed(thing)
	return FALSE

/// Fetches a barrel of fuel and pours it into the tank.
/datum/agent_character/disconnect/away/proc/trip_fuel(obj/structure/vehicleparts/axis/A)
	if (!stock || QDELETED(stock) || stock != find_trip_fuel(A))
		SET_WEAK(stock, find_trip_fuel(A))
	if (!stock)
		drop_site()
		return
	if (stock.loc != body)
		if (!hand_free())
			drop_site()
		else if (trip_beside(stock) && !bring_to_hand(stock))
			note_failed(stock)
		return
	if (!bring_to_hand(stock))
		note_failed(stock)
		return
	if (trip_beside(A.engine.fueltank))
		trip_pour(A)

/// Pours from the barrel in hand until the tank is full or the barrel empty.
/datum/agent_character/disconnect/away/proc/trip_pour(obj/structure/vehicleparts/axis/A)
	set waitfor = FALSE
	busy = TRUE
	try
		var/mob/living/human/H = body
		usr = H
		var/obj/item/weapon/reagent_containers/glass/barrel/B = stock
		var/obj/item/weapon/reagent_containers/tank = A.engine.fueltank
		if (!B.is_open_container())
			B.attack_self(H)
		while (still_registered() && can_drive(controller) && !QDELETED(B) && !QDELETED(tank) && B.loc == H && H.Adjacent(tank))
			var/before = tank.reagents.total_volume
			if (!B.reagents.total_volume || !tank.reagents.get_free_space())
				break
			B.attack_obj(tank, H)
			if (tank.reagents.total_volume <= before)
				note_failed(B)
				break
			sleep(AWAY_TRIP_POUR)
		if (still_registered() && !QDELETED(B) && B.loc == H)
			SET_WEAK(stock, null)
			// The barrel goes back where there is room, or stays by the truck.
			stash_anywhere(B)
			if (haul_load != B)
				H.unEquip(B)
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE

/// Puts one load after another into the holds.
/datum/agent_character/disconnect/away/proc/trip_load(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	if (stock && (QDELETED(stock) || (stock.loc != H && (!away_goods_loose(stock) || has_failed(stock) || away_player_near(stock.loc)))))
		SET_WEAK(stock, null)
	if (!stock)
		SET_WEAK(stock, find_trip_load(A))
	if (!stock)
		return // plan_trip() turns for home
	if (stock.loc != H)
		if (hand_free())
			fetch(stock)
		else
			drop_site()
		return
	var/obj/structure/cargo_hold/hold = trip_room(A, stock)
	if (!hold || !bring_to_hand(stock))
		var/obj/item/left = stock
		SET_WEAK(stock, null)
		note_failed(left)
		H.unEquip(left)
		return
	if (!trip_beside(hold))
		return
	usr = H
	var/obj/item/I = stock
	SET_WEAK(stock, null)
	H.use_by_hand(hold, I)
	if (!QDELETED(I) && I.loc == H)
		note_failed(I)
		H.unEquip(I)

/// Takes one load out of the holds; deliver() carries it to its stockpile.
/datum/agent_character/disconnect/away/proc/trip_unload(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	if (put_away_stock())
		return
	var/list/cargo = trip_cargo(A)
	if (!cargo.len || !hand_free())
		drop_site()
		return
	var/obj/item/I = cargo[1]
	var/obj/structure/cargo_hold/hold = null
	for (var/obj/structure/cargo_hold/each in away_truck_holds(A, H))
		if (I in each.storage)
			hold = each
	if (!hold || !trip_beside(hold))
		return
	if (!bring_to_hand(I))
		note_failed(I)
		return
	stashing = FALSE
	store = store_for(I)
	SET_WEAK(haul_load, I)
	if (cargo.len == 1)
		trips++

/// Drives A to the goods or home in the background.
/datum/agent_character/disconnect/away/proc/trip_drive(obj/structure/vehicleparts/axis/A)
	set waitfor = FALSE
	busy = TRUE
	try
		usr = body
		var/turf/goal = trip_goal
		if (trip_step == "home")
			var/list/cargo = trip_cargo(A)
			goal = cargo.len ? trip_store_turf(cargo[1]) : null
		var/there = goal && take_the_wheel(A) && drive_to(A, goal, trip_step == "home" ? 3 : 2)
		leave_the_wheel(A)
		if (still_registered() && !there)
			note_failed(A)
			trip_put_off = world.time + AWAY_TRIP_AGAIN
	catch (var/exception/E)
		busy = FALSE
		away_drive_stop(A)
		throw E
	busy = FALSE

/// Takes the key back to a stockpile once the trip is over. Returns TRUE while there is one to carry.
/datum/agent_character/disconnect/away/proc/put_away_key()
	var/obj/item/vehicle_key/K = trip_key
	SET_WEAK(trip_key, null)
	trip_goal = null
	if (QDELETED(K) || K.loc != body || !hand_free() && !(K in list(body.get_active_hand(), body.get_inactive_hand())))
		return FALSE
	if (!bring_to_hand(K))
		return FALSE
	stash_anywhere(K)
	return haul_load == K

#undef AWAY_TRIP_FAR
#undef AWAY_TRIP_LOADS
#undef AWAY_TRIP_GATHER
#undef AWAY_TRIP_BESIDE
#undef AWAY_TRIP_MAX
#undef AWAY_TRIP_POUR
#undef AWAY_TRIP_AGAIN
