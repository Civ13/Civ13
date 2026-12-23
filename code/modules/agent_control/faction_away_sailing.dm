// Freight shipped to another land by an away worker, with one of the faction's
// ships (faction_vehicles.dm).
//
// An officer asks at a mooring post for a bale to go by ship
// (faction_away_travel.dm) while a ship built for the faction lies there. A member
// climbs aboard over her side with the bale, sets it down on deck, fetches more
// bales asked for the same way, and gives her helm a voyage plan to that land
// (naval/voyage_plan.dm). They stay aboard over each sea on the way, make for the
// nearest mooring post there, hand the bales in and sail home with the receipts once
// a crew may put to sea again.
//
// They use the helm, the sides and the berths as a player does. What to do next is
// read from what is in hand and on deck, so a restart, a crossing or a visit by the
// player needs no repair.

#define AWAY_SAIL_LOOK (5 SECONDS) // between looks at a ship under way
#define AWAY_SAIL_REST (30 SECONDS) // between looks while her crew rest after a landfall
#define AWAY_SAIL_TRIES 6 // failed steps before they turn back
#define AWAY_SAIL_OFF 14 // tiles off a post that they first steer her for

/obj/craft_contract/abroad/var/by_ship = FALSE // with one of the faction's ships

// --- The ship of a trip ---------------------------------------------------------------

/// The tiller of the ship H's trip is made with when she is afloat in this land, or null.
/mob/living/human/proc/away_errand_ship()
	var/id = length(away_errand) ? away_errand["ship"] : null
	if (!id)
		return null
	for (var/datum/craft/C in crafts)
		var/obj/structure/hull_tiller/T = berth_breakup_tiller(C)
		if (T && T.faction_ship_id == id && T.z == z)
			return T

/// TRUE when H stands on the ship of the trip they are on.
/mob/living/human/proc/away_errand_sailing()
	var/obj/structure/hull_tiller/T = isturf(loc) && !buckled ? away_errand_ship() : null
	return !!T?.craft && craft_at(loc) == T.craft

/// TRUE when H sails a ship to another land while their player is away. Hook (crossing_player_present()): they count as her crew.
/proc/away_sailor(mob/living/human/H)
	return istype(H) && length(H.away_errand) && H.away_errand["ship"] && !!away_travel_account(H)

/// The bales and receipts of the trip H is on that lie on the deck of the ship steered at T.
/mob/living/human/proc/away_errand_on_deck(obj/structure/hull_tiller/T)
	. = list()
	var/datum/craft_body/built/B = T?.body()
	if (!B)
		return
	for (var/turf/cell in B.cells())
		for (var/obj/item/I in storey_contents_at(cell, 0))
			if (away_errand_due(I))
				. += I

// --- Is there a ship for it? ------------------------------------------------------------

/// Why faction cannot ask for freight from post Q to be shipped to the land id, or null.
/proc/away_ship_order_refusal(obj/structure/berth/quay/Q, faction, id)
	if (!istype(Q) || !Q.takes_ships)
		return "ships only load at a mooring post"
	if (!sea_edge_travel_on() || !length(voyage_route(shard_group.region, id)))
		return "no way there over the sea is known from here"
	if (!away_moored_ship(Q, faction))
		return "no ship built for [faction] lies at this post"
	return null

/// The tiller of the ship built for faction that lies at post Q, or null.
/proc/away_moored_ship(obj/structure/berth/quay/Q, faction)
	var/obj/structure/hull_tiller/T = Q.occupant ? berth_breakup_tiller(Q.occupant) : null
	if (!T || !T.faction_ship_id || T.craft?.berth != Q)
		return null
	for (var/list/row in map.faction_vehicles(faction))
		if (row["ship"] && !row["air"] && row["id"] == T.faction_ship_id)
			return T

/// TRUE when every land on the way to the land id reads a trip by ship. A sleeping one is asked again once she is under way.
/proc/away_ship_peers_ready(id)
	var/list/route = shard_group.enabled ? voyage_route(shard_group.region, id) : null
	if (!length(route))
		return FALSE
	for (var/on in route)
		var/list/peer = shard_group.peers[on]
		if (!islist(peer) || (peer["state"] == "UP" && !peer["away_ship"]))
			return FALSE
	return TRUE

/// The tiller of the ship moored where C is on offer that this member can take, or null.
/datum/agent_character/disconnect/away/proc/find_ship(obj/craft_contract/abroad/C)
	var/mob/living/human/H = body
	if (!may_do("vehicles"))
		return null
	var/obj/structure/hull_tiller/T = away_moored_ship(C.loc, H.civilization)
	return T && ship_fit(T) && !has_failed(T) && length(ship_ways(T)) && !ship_on_trip(T) ? T : null

/// TRUE when another member is on a trip with the ship at T.
/datum/agent_character/disconnect/away/proc/ship_on_trip(obj/structure/hull_tiller/T)
	for (var/mob/living/human/other in human_mob_list)
		if (other != body && length(other.away_errand) && other.away_errand["ship"] == T.faction_ship_id)
			return TRUE
	return FALSE

/// TRUE when the ship at T can be sailed: free to them, nobody aboard, and with something that drives her or a sail to set.
/datum/agent_character/disconnect/away/proc/ship_fit(obj/structure/hull_tiller/T)
	var/datum/craft/C = T.craft
	if (!C || C.helm_access(body) != CRAFT_HELM_FREE || C.voyage_plan || C.gangplank_refusal() || C.grapple || T.voyage || T.crossing_hold_current())
		return FALSE
	var/datum/craft_body/built/B = T.body()
	for (var/mob/living/M in B?.aboard())
		if (M != body)
			return FALSE
	return ship_driven(C) || length(ship_furled(T))

/// TRUE when something ready to work drives C.
/datum/agent_character/disconnect/away/proc/ship_driven(datum/craft/C)
	C.fit_drives()
	for (var/datum/craft_drive/D in C.drives)
		if (D.ready())
			return TRUE
	return FALSE

/// The bale is in hand: the ship belongs to the trip from here on.
/datum/agent_character/disconnect/away/proc/ship_begin(obj/structure/hull_tiller/T, obj/structure/berth/quay/Q)
	var/mob/living/human/H = body
	H.away_errand["ship"] = T.faction_ship_id
	H.away_errand["home"] = list(Q.x, Q.y)
	H.away_errand["stuck"] = 0
	H.away_errand["more"] = list()

/// Another bale asked for by ship for the same land at post Q, or null.
/datum/agent_character/disconnect/away/proc/find_ship_more(obj/structure/hull_tiller/T, obj/structure/berth/quay/Q)
	var/mob/living/human/H = body
	var/list/E = H.away_errand
	if (!istype(Q) || length(E["more"]) >= AWAY_HAUL_BALES - 1)
		return null
	var/obj/item/freight_bale/first
	for (var/obj/item/freight_bale/B in H.away_errand_on_deck(T) + H.contents)
		if (!away_haul_pay_fits(B, first))
			return null
		if (!first || length(B.pay_holder()?.contents))
			first = B
	for (var/obj/craft_contract/abroad/C in Q.abroad_contracts(CONTRACT_OPEN))
		if (C.by_ship && C.ordered_by == H.civilization && C.dest_region == E["dest"] && !has_failed(C) && (!C.deposit || errand_deposit(C)) && !errand_claimed(C) && away_haul_pay_fits(C.bale(), first))
			return C

// --- The trip -----------------------------------------------------------------------------

/// One step of the trip with the ship at T in the land here.
/datum/agent_character/disconnect/away/proc/ship_errand(obj/structure/hull_tiller/T, here)
	var/mob/living/human/H = body
	var/list/E = H.away_errand
	var/datum/craft/C = T.craft
	var/aboard = craft_at(H.loc) == C
	// The helm is at work: they stay aboard.
	if (aboard && (C.voyage_plan || C.docking || C.turning_to || T.crossing_hold_current()))
		// Somebody has to stand at her helm, or she leaves her line.
		if (ship_at_helm(T))
			next_errand_at = world.time + AWAY_SAIL_LOOK
		return
	var/obj/item/freight_bale/held
	for (var/obj/item/freight_bale/B in H.contents)
		if (H.away_errand_due(B))
			held = B
	var/obj/item/freight_bale/bale
	var/obj/item/weapon/paper/freight_receipt/receipt
	for (var/obj/item/I in H.away_errand_on_deck(T))
		if (istype(I, /obj/item/freight_bale))
			bale = bale || I
		else
			receipt = receipt || I
	if (errand_tries >= AWAY_SAIL_TRIES && !E["turned"] && (held || bale))
		E["turned"] = 1
		errand_tries = 0
		log_game("Away travel: [owner]'s character [H.real_name] turns back with the [C.name] at [T.x],[T.y],[T.z].")
	var/outward = (held || bale) && !E["turned"]
	if (here != E["dest"] && here != E["origin"])
		ship_sail(T, outward ? E["dest"] : E["origin"])
		return
	if (here == E["dest"])
		if (outward)
			ship_hand_in(T, ship_harbour(C), held, held || bale)
		else if (held)
			ship_set_down(T, held)
		else if (receipt && hand_free())
			ship_take(T, receipt)
		else
			ship_sail(T, E["origin"])
		return
	if (outward)
		if (held)
			ship_set_down(T, held)
			return
		var/obj/structure/berth/quay/Q = C.berth
		var/obj/craft_contract/abroad/more = find_ship_more(T, Q)
		if (!more)
			ship_sail(T, E["dest"])
		else if (!at_board(Q))
			if (aboard)
				ship_cross_side(T)
			else
				walk_far(get_turf(Q), 1, Q)
		else if (take_offer(more))
			E["more"][more.contract_id] = more.seal_code
			log_game("Away travel: [owner]'s character [H.real_name] took freight [more.contract_id] for [more.dest_region] too.")
		else
			note_failed(more)
		return
	// Home again, or never got away: she is berthed, and what is left goes back to its board.
	var/obj/item/on_them = held || H.away_errand_goods()
	var/obj/item/due = on_them || receipt || bale
	var/obj/structure/berth/quay/home_post = ship_home_post(C)
	var/given_up = errand_tries >= AWAY_SAIL_TRIES * 2
	if (home_post && !ship_moored(C) && !given_up)
		ship_dock(T, home_post)
		return
	var/obj/structure/berth/quay/Q = due && !given_up ? errand_board(due) : null
	if (Q)
		ship_hand_in(T, Q, on_them, due)
	else if (aboard)
		ship_cross_side(T)
	else
		ship_end(T)

/// TRUE when C lies at a mooring post.
/datum/agent_character/disconnect/away/proc/ship_moored(datum/craft/C)
	return istype(C.berth, /obj/structure/berth/quay)

/// The post the trip began at, or else the nearest that takes C. Null when there is none.
/datum/agent_character/disconnect/away/proc/ship_home_post(datum/craft/C)
	var/mob/living/human/H = body
	var/list/at = H.away_errand["home"]
	if (at)
		for (var/obj/structure/berth/quay/Q in locate(at[1], at[2], H.z)) // any storey: a post holds the whole tile
			if (C.berth == Q || !Q.refusal(C))
				return Q
	return ship_harbour(C)

/// The post C lies at, or the nearest she can lie at, or null.
/datum/agent_character/disconnect/away/proc/ship_harbour(datum/craft/C)
	if (ship_moored(C))
		return C.berth
	var/turf/here = C.centre()
	var/best = INFINITY
	for (var/obj/structure/berth/quay/Q in sea_harbours)
		if (!isturf(Q.loc) || Q.z != here.z || !Q.takes_ships || has_failed(Q) || Q.refusal(C) || !Q.water_side() || get_dist(here, Q) >= best || !sea_same_waters(here, get_turf(Q)))
			continue
		best = get_dist(here, Q)
		. = Q

/// Berths the ship at Q, goes ashore with due and hands it in there.
/datum/agent_character/disconnect/away/proc/ship_hand_in(obj/structure/hull_tiller/T, obj/structure/berth/quay/Q, obj/item/carried, obj/item/due)
	var/mob/living/human/H = body
	if (!Q)
		errand_failed()
	else if (!ship_moored(T.craft))
		ship_dock(T, Q)
	else if (!carried)
		ship_take(T, due)
	else if (!at_board(Q) && craft_at(H.loc) == T.craft)
		ship_cross_side(T)
	else
		visit_board(Q, carried)

/// Sets bale B down on deck.
/datum/agent_character/disconnect/away/proc/ship_set_down(obj/structure/hull_tiller/T, obj/item/freight_bale/B)
	var/mob/living/human/H = body
	if (craft_at(H.loc) != T.craft)
		ship_cross_side(T)
	else if (!H.unEquip(B))
		errand_failed()

/// Takes I up from the deck.
/datum/agent_character/disconnect/away/proc/ship_take(obj/structure/hull_tiller/T, obj/item/I)
	if (!hand_free() || has_failed(I))
		errand_failed()
	else if (craft_at(body.loc) != T.craft)
		ship_cross_side(T)
	else
		fetch(I)

/// The ship is done with; the rest of the trip is the walk home.
/datum/agent_character/disconnect/away/proc/ship_end(obj/structure/hull_tiller/T)
	var/mob/living/human/H = body
	for (var/list/row in map.faction_vehicles(H.civilization))
		if (row["id"] == T.faction_ship_id)
			faction_ship_tiller(row)
	H.away_errand -= "ship"
	errand_tries = 0

// --- Over her side ---------------------------------------------------------------------------

/// Where someone can get from the shore onto the ship at T or back: list of list(deck tile, tile ashore, the railing between or null).
/datum/agent_character/disconnect/away/proc/ship_ways(obj/structure/hull_tiller/T)
	. = list()
	var/datum/craft_body/built/B = T.body()
	if (!B)
		return
	var/list/deck = list()
	for (var/turf/cell in B.cells())
		deck[cell] = TRUE
	for (var/turf/cell in deck)
		if (!route_step_safe(cell))
			continue
		for (var/d in cardinal)
			var/turf/ashore = get_step(cell, d)
			// Over the side into water is no way ashore.
			if (!ashore || deck[ashore] || route_wades(ashore) || !route_step_safe(ashore) || craft_at(ashore))
				continue
			var/obj/structure/railing/R = null
			for (var/obj/structure/railing/each in storey_contents_at(cell, 0))
				if (each.dir == d && each.density)
					R = each
			if (R ? R.is_climbable_with_support() : click_route_can_step(body, ashore, cell))
				. += list(list(cell, ashore, R))

/// Goes from the shore onto the ship at T, or from her deck ashore: to the nearest place for it, then over her side. Returns FALSE when there is no way left to try.
/datum/agent_character/disconnect/away/proc/ship_cross_side(obj/structure/hull_tiller/T)
	var/mob/living/human/H = body
	var/aboard = craft_at(H.loc) == T.craft
	var/list/best
	var/turf/from
	for (var/list/way in ship_ways(T))
		var/turf/start = way[aboard ? 1 : 2]
		if (!has_failed(start) && (!best || get_dist(H, start) < get_dist(H, from)))
			best = way
			from = start
	if (!best)
		errand_failed()
		return FALSE
	. = TRUE
	if (!stands_on(from))
		if (aboard)
			walk_short_route(from, from)
		else
			walk_far(from, 0, from)
	else if (best[3])
		ship_climb(best[3], from)
	else if (!route_move(best[aboard ? 2 : 1]))
		note_failed(from)
		errand_failed()

/// Climbs over railing R from the tile from, as a player does.
/datum/agent_character/disconnect/away/proc/ship_climb(obj/structure/railing/R, turf/from)
	set waitfor = FALSE
	busy = TRUE
	try
		usr = body
		R.do_climb(body)
		if (still_registered() && get_turf(body) == from)
			note_failed(from)
			errand_failed()
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE

/// Hook (route_step_safe()): FALSE for a tile off the ship while she has way on or lies off the shore with them aboard.
/datum/agent_character/disconnect/away/proc/ship_step_safe(turf/T)
	var/mob/living/human/H = body
	if (!length(H.away_errand) || !H.away_errand["ship"])
		return TRUE
	var/datum/craft/C = craft_at(H.loc)
	return !C || ship_moored(C) || craft_at(T) == C

/// TRUE when T is the deck of a craft with room to stand. A rail stands on the side of its tile and is no obstacle on it.
/datum/agent_character/disconnect/away/proc/ship_deck_free(turf/T)
	if (!T || T.z != body.z || !craft_at(T) || !persistence_character_floor_usable(T) || click_route_hazard_turf(T))
		return FALSE
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (A != body && !(A.flags & ON_BORDER) && !istype(A, /obj/structure/vehicleparts/frame) && (A.density || isliving(A)))
			return FALSE
	return TRUE

// --- At the helm -------------------------------------------------------------------------------

/// Gets them to the helm at T. Returns TRUE when it is in reach.
/datum/agent_character/disconnect/away/proc/ship_at_helm(obj/structure/hull_tiller/T)
	if (craft_at(body.loc) != T.craft)
		ship_cross_side(T)
		return FALSE
	if (within_reach(body, T))
		return TRUE
	var/list/stands = list()
	for (var/turf/cell in range(1, T))
		if (craft_at(cell) == T.craft && route_step_safe(cell))
			stands += cell
	if (stands.len && !has_failed(T))
		walk_short_route(stands, T)
	else
		errand_failed()
	return FALSE

/// Gives the helm a voyage plan to the land id.
/datum/agent_character/disconnect/away/proc/ship_sail(obj/structure/hull_tiller/T, id)
	var/mob/living/human/H = body
	if (craft_at(H.loc) != T.craft)
		ship_cross_side(T)
		return
	if (T.landfall_rest_refusal() || T.pending_arrival_save)
		next_errand_at = world.time + AWAY_SAIL_REST
		return
	// Her sails first: a mast may stand out of reach of the helm.
	for (var/obj/structure/vehicleparts/movement/sail/S in ship_furled(T))
		ship_set_sail(S)
		return
	if (!ship_at_helm(T))
		return
	var/why
	if (!away_ship_peers_ready(id))
		why = "a land on the way cannot take the trip"
	else if (!ship_driven(T.craft))
		why = "nothing drives her"
	else
		why = T.craft.gangplank_refusal() || voyage_plan_start(T.craft, null, H, id)
	errand_failed() // counted until she has crossed: the next land starts afresh
	if (why)
		log_game("Away travel: [owner]'s character [H.real_name] could not sail the [T.craft.name] for [id]: [why]")
	else
		next_errand_at = world.time + AWAY_SAIL_LOOK
		log_game("Away travel: [owner]'s character [H.real_name] sails the [T.craft.name] for [id].")

/// The furled sails on the deck of the ship at T.
/datum/agent_character/disconnect/away/proc/ship_furled(obj/structure/hull_tiller/T)
	. = list()
	var/datum/craft_body/built/B = T.body()
	for (var/turf/cell in B?.cells())
		for (var/obj/structure/vehicleparts/movement/sail/S in cell) // any storey: a mast stands through her decks
			if (S.canvas == SAIL_FURLED && !S.torn && S.handled_here() && !has_failed(S))
				. += S

/// Walks to S and sets it, as a player does.
/datum/agent_character/disconnect/away/proc/ship_set_sail(obj/structure/vehicleparts/movement/sail/S)
	set waitfor = FALSE
	if (!within_reach(body, S))
		var/list/stands = fireside_tiles(S)
		if (stands.len)
			walk_short_route(stands, S)
		else
			note_failed(S)
		return
	busy = TRUE
	try
		usr = body
		if (!S.handle_sail(body, SAIL_FULL))
			note_failed(S)
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE

/// Brings the ship to post Q: steered near it, then into its berth.
/datum/agent_character/disconnect/away/proc/ship_dock(obj/structure/hull_tiller/T, obj/structure/berth/quay/Q)
	var/mob/living/human/H = body
	var/datum/craft/C = T.craft
	if (!ship_at_helm(T))
		return
	next_errand_at = world.time + AWAY_SAIL_LOOK
	if (C.dock_in_reach(Q))
		if (C.order_dock(Q))
			C.crew_message(SPAN_NOTICE("[H] at the [T.name]: making for [Q.berth_name()]."))
			return
		if (C.passage && C.speed)
			return // still coming in: asked again from closer
		log_game("Away travel: [owner]'s character [H.real_name] could not berth the [C.name] at [Q.x],[Q.y],[Q.z]: [C.last_refusal].")
		note_failed(Q)
		errand_failed()
		return
	if (C.passage && C.speed)
		return
	var/turf/spot = ship_off_post(C, Q)
	if (!spot || C.gangplank_refusal() || !ship_driven(C))
		errand_failed()
		return
	if (C.anchored)
		C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_SLOW)
	if (!T.steer_for_spot(H, spot) || !C.passage)
		C.set_speed(VESSEL_SPEED_STOP)
		C.set_anchor(TRUE)
		note_failed(Q)
		errand_failed()
		return
	errand_tries++

/// Open water off post Q to steer C for first, or null.
/datum/agent_character/disconnect/away/proc/ship_off_post(datum/craft/C, obj/structure/berth/quay/Q)
	var/side = Q.water_side()
	var/turf/T = get_turf(Q)
	for (var/i in 1 to AWAY_SAIL_OFF)
		T = side ? get_step(T, side) : null
		if (!istype(T, /turf/floor/beach/water/deep))
			break
		if (craft_at(T) != C)
			. = T

/// What a player who joins on the way should know, or null when the trip has no ship here.
/datum/agent_character/disconnect/away/proc/ship_text()
	var/mob/living/human/H = body
	var/obj/structure/hull_tiller/T = H.away_errand_ship()
	if (!T?.craft)
		return null
	var/bales = 0
	var/receipts = 0
	for (var/obj/item/I in H.away_errand_on_deck(T) + H.GetAllContents())
		if (H.away_errand_due(I))
			if (istype(I, /obj/item/freight_bale))
				bales++
			else
				receipts++
	var/what = bales ? "[bales] bale\s for [safehouse_forward_land_name(H.away_errand["dest"])]" : (receipts ? "[receipts] signed receipt\s to bring back to [safehouse_forward_land_name(H.away_errand["origin"])]" : "nothing left to deliver")
	return " You are on a trip with the [T.craft.name] and have [what]. Your character carries on when you leave. To send them home instead, choose Stay in this land under While Away."

#undef AWAY_SAIL_LOOK
#undef AWAY_SAIL_REST
#undef AWAY_SAIL_TRIES
#undef AWAY_SAIL_OFF
