// Away workers who carry freight to another land and come back.
//
// An officer picks a bale at a freight board (naval/freight_abroad.dm) for a
// member to carry. A member at work (faction_away_work.dm) whose player turned on
// Travel takes it as anyone else would, deposit and all, walks to the shared map
// edge and over it, hands the bale in at a depot there, brings the receipt back
// and goes to bed. They use the ordinary crossing (persistence/region_edge.dm),
// with its refusals. A bale asked for by truck, ship or plane goes with one of the
// faction's vehicles instead (faction_away_haulage.dm, faction_away_sailing.dm,
// faction_away_flying.dm).
//
// The trip is kept on the body (away_errand) and in its travel record, so the next
// land, a restart or a later log off carries on with it. What comes next is read
// from the land they are in and what they still hold.
//
// Player and character stay one: the crossing moves the account's home, so a
// player who joins is sent to the land their character is in and takes over there.

#define AWAY_TRIP_LEG 48           // tiles covered by one planned walk
#define AWAY_TRIP_LEG_REACH 6      // how close to a leg's end counts
#define AWAY_TRIP_NODES 9000       // tiles one search may settle
#define AWAY_TRIP_RETRY (20 SECONDS)
#define AWAY_TRIP_TRIES 12         // failed walks before they turn back
#define AWAY_TRIP_LOOK (15 SECONDS)
#define AWAY_TRIP_BORDER_TRIES 8
#define AWAY_TRIP_WAKE_MAX (6 HOURS)

/// The trip under way: list("contract", "seal", "origin", "dest", "turned", "since"). Saved, and carried between lands.
/mob/living/human/var/list/away_errand = null

/datum/agent_character/disconnect/away
	var/errand_tries = 0
	var/next_errand_at = 0
	var/next_errand_look = 0
	var/obj/craft_contract/abroad/errand_offer // the bale they are going to fetch
	var/list/leg_avoid // tiles they could not step onto, forgotten after a while
	var/leg_avoid_until = 0
	var/turf/errand_border // the border tile they are about to step on

/obj/craft_contract/abroad/var/ordered_by = "" // the faction whose away members are asked to carry it
/obj/craft_contract/abroad/var/by_truck = FALSE // with one of the faction's vehicles

// --- The player's choice --------------------------------------------------------

/// TRUE when this character may travel to other lands while their player is away.
/proc/character_away_travels(account, slot)
	return character_away_setting(account, slot, "away_travel", FALSE)

/// Records the choice. Returns TRUE when it was a change.
/proc/character_away_choose_travel(account, slot, travels)
	account = ckey(account)
	if (!length(account) || !isnum(slot) || slot != round(slot) || slot < 1 || slot > character_slots_max)
		return FALSE
	travels = travels ? 1 : 0
	if (character_away_travels(account, slot) == travels)
		return FALSE
	return !!shared_records.add(account, "away_travel", list("slot" = slot, "works" = travels), account)

/// TRUE when H's player lets them travel while away.
/proc/away_travel_allowed(mob/living/human/H)
	var/account = character_away_account(H.persistence_owner_ckey)
	var/slot = owner_key_slot(H.persistence_owner_ckey)
	return account && character_away_works(account, slot) && character_away_travels(account, slot)

/// The two travel rows of the While Away menu (character_away.dm).
/proc/away_travel_options(travels)
	return list(
		picker_option("Travel", "If they work, they may also carry a bale to a neighbouring land and come back. They can be hurt or robbed on the way, and you may find them in the other land when you return.", /obj/item/freight_bale, travels ? list("Chosen now") : null, null, "travel"),
		picker_option("Stay in this land", "They never leave this land without you.", /obj/item/weapon/paper, travels ? null : list("Chosen now"), null, "stay"))

// --- The record of a trip ---------------------------------------------------------

/// A copy of errand with only valid fields, or null.
/proc/away_errand_clean(list/errand)
	if (!islist(errand))
		return null
	. = list()
	for (var/field in list("contract", "seal", "origin", "dest"))
		var/value = errand[field]
		if (!istext(value) || !length(value) || length(value) > 64)
			return null
		.[field] = value
	.["turned"] = errand["turned"] ? 1 : 0
	.["since"] = isnum(errand["since"]) ? errand["since"] : 0
	. += away_haul_clean(errand)

/// The account H travels under while at work without their player, or null.
/proc/away_travel_account(mob/living/human/H)
	if (!istype(H) || H.client || !length(H.away_errand) || !H.away_worker?.still_registered())
		return null
	return H.persistence_owner_ckey == H.away_worker.owner ? H.persistence_owner_ckey : null

/// TRUE when the land id reads a trip that arrives there, on foot or by truck.
/proc/away_travel_peer_ready(id, by_truck = FALSE)
	var/list/peer = shard_group.enabled ? shard_group.peers[id] : null
	return islist(peer) && (peer["state"] != "UP" || (by_truck ? peer["away_truck"] : peer["away_travel"]))

/// The account H drives to the land id under without a player, or null.
/proc/away_crossing_account(mob/living/human/H, id)
	return agent_travel_account(H) || (away_travel_peer_ready(id, TRUE) ? away_travel_account(H) : null)

/// How many characters are travelling through this land while their players are away, or live here played by an agent. The host keeps such a land awake.
/proc/away_travellers()
	. = agent_awake_characters()
	for (var/mob/living/human/H in human_mob_list)
		if (length(H.away_errand) && H.away_worker && world.time - H.away_worker.started_at < AWAY_TRIP_WAKE_MAX)
			.++

/datum/agent_character/disconnect/away/var/started_at = 0

/datum/agent_character/disconnect/away/New()
	..()
	started_at = world.time

// --- Setting off --------------------------------------------------------------------

/// Returns the sides of this land whose edge leads on foot to the land id.
/proc/away_travel_sides(id)
	. = list()
	for (var/side in list("north", "south", "east", "west"))
		if ((id in region_edge_destinations(side)) && region_edge_span(side, id))
			. += side

/// Returns why members cannot be asked to carry contract C, or null when they can.
/proc/away_travel_order_refusal(obj/craft_contract/abroad/C, faction = null)
	if (!istype(C) || C.state != CONTRACT_OPEN)
		return "that bale is no longer on offer"
	if (C.by_ship)
		return away_ship_order_refusal(C.loc, faction || C.ordered_by, C.dest_region)
	if (C.by_plane)
		return away_plane_order_refusal(faction || C.ordered_by, C.dest_region)
	if (!length(away_travel_sides(C.dest_region)))
		return "nobody can walk to [C.dest_name] from here"
	return null

/// The coins H carries that would cover the deposit of C, or null.
/datum/agent_character/disconnect/away/proc/errand_deposit(obj/craft_contract/abroad/C)
	var/mob/living/human/H = body
	for (var/obj/item/stack/S in list(H.get_active_hand(), H.get_inactive_hand(), H.l_store, H.r_store))
		if (istype(S, region_travel_coins[C.coin]) && S.amount >= C.deposit)
			return S

/// Looks for a bale their faction wants carried. Returns TRUE when there is one they can take.
/datum/agent_character/disconnect/away/proc/find_errand()
	var/mob/living/human/H = body
	if (errand_offer && errand_offer.state == CONTRACT_OPEN && errand_offer.ordered_by == H.civilization)
		return TRUE
	SET_WEAK(errand_offer, null)
	if (world.time < next_errand_look)
		return FALSE
	next_errand_look = world.time + AWAY_TRIP_LOOK
	if (!shard_group.enabled || !may_do("hauling") || !away_travel_allowed(H))
		return FALSE
	for (var/obj/structure/berth/quay/Q in sea_harbours)
		if (Q.z != H.z || storey_of(Q) || !within_leash(Q) || has_failed(Q))
			continue
		for (var/obj/craft_contract/abroad/C in Q.abroad_contracts(CONTRACT_OPEN))
			if (C.ordered_by != H.civilization || away_travel_order_refusal(C) || !C.away_way_ready() || (C.deposit && !errand_deposit(C)) || errand_claimed(C))
				continue
			if (((C.by_truck || C.by_plane) && !find_haul_truck(C)) || (C.by_ship && !find_ship(C)))
				continue
			SET_WEAK(errand_offer, C)
			return TRUE
	return FALSE

/// TRUE when another worker is on the way to fetch C.
/datum/agent_character/disconnect/away/proc/errand_claimed(obj/craft_contract/abroad/C)
	for (var/mob/living/human/H in human_mob_list)
		if (H.away_worker && H.away_worker != src && H.away_worker.errand_offer == C)
			return TRUE
	return FALSE

/// Hook (work()): goes for a bale the faction wants carried. Returns TRUE while that is the work.
/datum/agent_character/disconnect/away/proc/fetch_errand()
	var/mob/living/human/H = body
	// A drive with the faction's truck, or a job with something in hand, is finished first.
	if ((haul_load && haul_load.loc == H) || tool || seeds || (stock && task != "errand") || (task == "trip" && work_spot) || !find_errand())
		return FALSE
	var/obj/craft_contract/abroad/C = errand_offer
	var/obj/structure/berth/quay/Q = C.loc
	if (!istype(Q) || !hand_free())
		SET_WEAK(errand_offer, null)
		haul_cancel()
		return FALSE
	if (C.by_ship && !find_ship(C))
		SET_WEAK(errand_offer, null)
		return FALSE
	if (C.by_truck || C.by_plane)
		var/ready = haul_ready(C, Q)
		if (!ready)
			return TRUE
		if (ready < 0)
			SET_WEAK(errand_offer, null)
			haul_cancel()
			return FALSE
	if (!at_board(Q))
		if (errand_tries >= 3)
			errand_tries = 0
			note_failed(Q)
			SET_WEAK(errand_offer, null)
			haul_cancel()
			return FALSE
		walk_far(get_turf(Q), 1)
		return TRUE
	SET_WEAK(errand_offer, null)
	var/obj/structure/hull_tiller/ship = C.by_ship ? find_ship(C) : null
	if (!take_offer(C))
		note_failed(Q)
		haul_cancel()
		return FALSE
	H.away_errand = list("contract" = C.contract_id, "seal" = C.seal_code, "origin" = freight_abroad_here(), "dest" = C.dest_region, "turned" = 0, "since" = world.realtime)
	if (C.by_truck || C.by_plane)
		haul_begin()
	if (ship)
		ship_begin(ship, Q)
	errand_tries = 0
	log_game("Away travel: [owner]'s character [H.real_name] took freight [C.contract_id] for [C.dest_region] at [Q.x],[Q.y],[Q.z].")
	return TRUE

/// Takes the bale of C at its board against the deposit. Returns TRUE when it is in hand.
/datum/agent_character/disconnect/away/proc/take_offer(obj/craft_contract/abroad/C)
	var/mob/living/human/H = body
	var/asked = C.ordered_by
	if (!count_out_deposit(C) || !C.take(H))
		return FALSE
	for (var/obj/item/freight_bale/B in storey_contents(get_turf(H), H))
		// It slipped to the ground: no trip without the bale, so it goes back on offer.
		if (C.bring_back(H, B))
			C.ordered_by = asked
			return FALSE
	return TRUE

/// Takes the deposit of C in the active hand and leaves the other hand, or this one afterwards, free for the bale.
/// Change goes to a pocket when the other hand is full. Returns FALSE when that cannot be done.
/datum/agent_character/disconnect/away/proc/count_out_deposit(obj/craft_contract/abroad/C)
	if (!C.deposit)
		return TRUE
	var/mob/living/human/H = body
	var/obj/item/stack/S = errand_deposit(C)
	if (!S || !bring_to_hand(S))
		return FALSE
	if (S.amount == C.deposit || !H.get_inactive_hand())
		return TRUE
	var/obj/item/stack/part = S.split(C.deposit)
	if (!part)
		return FALSE
	S.update_icon()
	if ((H.equip_to_slot_if_possible(S, slot_l_store, FALSE, TRUE) || H.equip_to_slot_if_possible(S, slot_r_store, FALSE, TRUE)) && H.put_in_active_hand(part))
		return TRUE
	part.transfer_to(S)
	S.update_icon()
	return FALSE

/// Hook (away_work_start()): puts a body that is in the middle of a trip back to work. Returns the worker, or null.
/proc/away_travel_resume(mob/living/human/H)
	var/owner = H.persistence_owner_ckey
	if (H.away_worker || !owner || !persistence_owner_valid(owner) || H.last_played_realtime > world.realtime - 2 MINUTES)
		return null
	H.away_errand = away_errand_clean(H.away_errand)
	if (!H.away_errand)
		return null
	// Their player was here since and holds neither bale nor receipt: they ended the trip themselves.
	var/obj/structure/vehicleparts/axis/truck = H.away_errand_truck()
	if (H.last_played_realtime > H.away_errand["since"] && !H.away_errand_goods() && !length(H.away_errand_aboard(truck)) && !length(H.away_errand_on_deck(H.away_errand_ship())))
		H.away_errand = null
		return null
	// Someone in the lobby takes their own arrival (region_travel_offer()).
	var/pending = H.region_arrival_pending
	H.region_arrival_pending = FALSE
	if (!away_body_free(H, owner) || !(away_on_ground(H) || H.away_errand_riding(truck) || H.away_errand_sailing()) || H.inducedSSD && (!away_work_hours() || !H.release_protected_sleep_buckle() || !H.finish_wake_up()))
		H.region_arrival_pending = pending
		return null
	var/datum/agent_character/disconnect/away/W = new
	W.body = H
	W.owner = owner
	W.account = owner_key_account(owner)
	W.home = get_turf(H)
	W.controller = new
	W.controller.name = "away work"
	W.controller.scripted = TRUE
	H.away_worker = W
	W.errand_truck()
	W.old_intent = H.m_intent
	H.m_intent = "walk"
	H.sleeping = 0
	return W

// --- The way there and back ------------------------------------------------------------

/// Hook (think()): TRUE while the crossing itself has hold of them.
/datum/agent_character/disconnect/away/proc/crossing()
	var/mob/living/human/H = body
	return istype(H) && length(H.away_errand) && (H.region_edge_asking || H.travel_held())

/// The whole bale of the trip H is on, or else its signed receipt, if they still have it.
/mob/living/human/proc/away_errand_goods()
	for (var/obj/item/freight_bale/B in contents)
		if (away_errand_due(B))
			return B
	for (var/obj/item/weapon/paper/freight_receipt/R in GetAllContents())
		if (away_errand_due(R))
			return R

/// TRUE when I is a whole bale of this trip, or a signed receipt for one.
/mob/living/human/proc/away_errand_due(obj/item/I)
	var/obj/item/freight_bale/B = I
	var/obj/item/weapon/paper/freight_receipt/R = I
	if (istype(B))
		return !B.delivered && away_errand_seal(B.contract_id) == B.seal_code
	return istype(R) && away_errand_seal(R.contract_id) == R.seal_code

/// The seal of a contract carried on this trip, or null.
/mob/living/human/proc/away_errand_seal(contract)
	if (contract == away_errand["contract"])
		return away_errand["seal"]
	return length(away_errand["more"]) ? away_errand["more"][contract] : null

/// Hook (decide()): one step of the trip. Returns FALSE when they are on none.
/datum/agent_character/disconnect/away/proc/travel_errand()
	var/mob/living/human/H = body
	var/list/E = H.away_errand
	if (!length(E))
		return FALSE
	if (world.time < next_errand_at)
		return TRUE
	if (world.time >= next_settings)
		next_settings = world.time + 1 MINUTES
		// Their player changed their mind: back home with whatever they have.
		if (!away_travel_allowed(H))
			E["turned"] = 1
	var/here = freight_abroad_here()
	var/obj/structure/hull_tiller/ship = H.away_errand_ship()
	if (ship)
		ship_errand(ship, here)
		return TRUE
	var/obj/structure/vehicleparts/axis/truck = errand_truck()
	if (truck && (E["air"] || (here in list(E["origin"], E["dest"]))))
		haul_errand(truck, here)
		return TRUE
	var/obj/item/due = H.away_errand_goods()
	var/obj/item/freight_bale/B = istype(due, /obj/item/freight_bale) ? due : null
	if (B && errand_tries >= AWAY_TRIP_TRIES && !E["turned"])
		E["turned"] = 1
		errand_tries = 0
	if (here == E["dest"])
		if (B && !E["turned"])
			visit_board(nearest_board(), B)
		else if ((E["ship"] || E["air"]) && !length(away_travel_sides(E["origin"])))
			end_errand() // their ship or plane is gone, and no road leads back
		else
			go_over(E["origin"])
		return TRUE
	if (here != E["origin"])
		end_errand()
		return TRUE
	if (B && !E["turned"] && !E["ship"])
		go_over(E["dest"])
		return TRUE
	var/obj/structure/berth/quay/Q = due && errand_tries < AWAY_TRIP_TRIES ? errand_board(due) : null
	if (Q)
		visit_board(Q, due)
	else
		go_home()
	return TRUE

/// The board of this land that holds the contract of due, a bale or receipt, or null.
/datum/agent_character/disconnect/away/proc/errand_board(obj/item/due)
	var/obj/item/freight_bale/B = due
	var/obj/item/weapon/paper/freight_receipt/R = due
	var/contract = istype(B) ? B.contract_id : R.contract_id
	var/mob/living/human/H = body
	for (var/obj/structure/berth/quay/Q in sea_harbours)
		if (Q.z != H.z || storey_of(Q))
			continue
		for (var/obj/craft_contract/abroad/C in Q.abroad_contracts(CONTRACT_TAKEN))
			if (C.contract_id == contract)
				return Q

/// The nearest board that can be walked to, or null.
/datum/agent_character/disconnect/away/proc/nearest_board()
	var/mob/living/human/H = body
	var/best = INFINITY
	for (var/obj/structure/berth/quay/Q in sea_harbours)
		if (Q.z != H.z || storey_of(Q) || has_failed(Q) || !isturf(Q.loc) || get_dist(Q, H) >= best)
			continue
		best = get_dist(Q, H)
		. = Q

/datum/agent_character/disconnect/away/proc/at_board(obj/structure/berth/quay/Q)
	return get_dist(body, Q) <= 1 && within_reach(body, Q)

/// Walks to Q and hands in I: the bale, or the receipt.
/datum/agent_character/disconnect/away/proc/visit_board(obj/structure/berth/quay/Q, obj/item/I)
	var/mob/living/human/H = body
	if (!Q)
		errand_failed()
		return
	if (!at_board(Q))
		walk_far(get_turf(Q), 1, Q)
		return
	var/done = FALSE
	var/list/earned
	if (istype(I, /obj/item/freight_bale))
		var/obj/item/freight_bale/B = I
		earned = B.pay_holder()?.contents.Copy()
		done = Q.hand_in_bale(H, I)
	else
		// With several to hand in, one already in hand goes first: the hands may be full.
		for (var/obj/item/weapon/paper/freight_receipt/R in list(H.get_inactive_hand(), H.get_active_hand()))
			if (H.away_errand_due(R) && errand_board(R) == Q)
				I = R
		if (bring_to_hand(I))
			done = Q.hand_in_receipt(H)
	if (!done)
		note_failed(Q)
		errand_failed()
		return
	errand_tries = 0
	log_game("Away travel: [owner]'s character [H.real_name] handed in \the [I] of freight [H.away_errand["contract"]] at [Q.x],[Q.y],[Q.z].")
	pocket_earnings()
	// Pay that did not fit in their hands lies at their feet.
	for (var/obj/item/P in earned)
		if (P.loc == get_turf(H) && !join_coins(P) && H.put_in_hands(P))
			pocket_earnings()

/// Adds the coins S to a stack of the same kind in hand or pocket. Returns TRUE when all of them went.
/datum/agent_character/disconnect/away/proc/join_coins(obj/item/stack/money/S)
	var/mob/living/human/H = body
	if (!istype(S))
		return FALSE
	for (var/obj/item/stack/money/own in list(H.l_store, H.r_store, H.get_active_hand(), H.get_inactive_hand()))
		if (own != S && own.type == S.type)
			S.transfer_to(own)
			if (QDELETED(S) || !S.amount)
				return TRUE
	return FALSE

/// Puts the coins and the receipt in hand away, so the hands are free and nothing is left lying about.
/datum/agent_character/disconnect/away/proc/pocket_earnings()
	var/mob/living/human/H = body
	// Coins first: a receipt left in hand can still be laid in the truck or plane.
	for (var/kind in list(/obj/item/stack/money, /obj/item/weapon/paper/freight_receipt))
		for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
			if (!istype(I, kind))
				continue
			if (!join_coins(I) && !H.equip_to_slot_if_possible(I, slot_l_store, FALSE, TRUE))
				H.equip_to_slot_if_possible(I, slot_r_store, FALSE, TRUE)

/// Notes that this step did not work and waits a while.
/datum/agent_character/disconnect/away/proc/errand_failed()
	errand_tries++
	next_errand_at = world.time + AWAY_TRIP_RETRY

/// The nearest dry border tiles that lead to the land id: list of list(border tile, tile before it, direction).
/datum/agent_character/disconnect/away/proc/border_spots(id)
	var/mob/living/human/H = body
	var/list/spots = list()
	. = spots
	if (H.z != map.edge_crossing_z)
		return
	var/list/score = list()
	for (var/side in away_travel_sides(id))
		for (var/at in region_edge_dry(side, id))
			var/turf/edge = region_edge_turf(side, at)
			var/turf/before = region_edge_turf(side, at, 1)
			if (has_failed(edge) || !region_edge_ground(before, TRUE) || !persistence_character_turf_safe(edge, H) || !route_step_safe(before))
				continue
			var/dist = get_dist(H, before)
			var/spot = spots.len + 1
			for (var/i in 1 to spots.len)
				if (score[i] > dist)
					spot = i
					break
			if (spot > AWAY_TRIP_BORDER_TRIES)
				continue
			spots.Insert(spot, null)
			spots[spot] = list(edge, before, region_edge_dir(side))
			score.Insert(spot, dist)
			if (spots.len > AWAY_TRIP_BORDER_TRIES)
				spots.len--
				score.len--

/// Walks to the border with the land id and over it, as a player does.
/datum/agent_character/disconnect/away/proc/go_over(id)
	var/mob/living/human/H = body
	var/turf/here = get_turf(H)
	if (!away_travel_peer_ready(id))
		errand_failed()
		return
	if (errand_border == here)
		// Turned back here before: this counts as a failed try, and they ask again later.
		errand_failed()
		var/side = region_edge_side(here)
		if (side)
			H.region_edge_step(region_edge_dir(side))
		return
	var/list/spots = border_spots(id)
	if (!spots.len)
		errand_failed()
		return
	var/list/spot = spots[1]
	if (here != spot[2])
		walk_far(spot[2], 0, spot[1])
		return
	errand_border = spot[1]
	// The crossing takes a moment to start; standing there longer means they were turned back.
	next_errand_at = world.time + 5 SECONDS
	if (!route_move(spot[1]) && get_turf(H) != errand_border)
		note_failed(spot[1])
		errand_border = null
		errand_failed()

/// Notes the bed they go home to, when it stands in this land.
/datum/agent_character/disconnect/away/proc/find_own_bed()
	if (bed)
		return
	var/obj/structure/bed/B = persistence_assigned_return_bed(owner)
	if (B && B.z == body.z)
		SET_WEAK(bed, B)

/// Walks to their bed, where the trip ends and the ordinary worker takes over.
/datum/agent_character/disconnect/away/proc/go_home()
	find_own_bed()
	if (!bed || errand_tries >= AWAY_TRIP_TRIES * 2 || get_turf(body) == get_turf(bed))
		end_errand()
		return
	walk_far(get_turf(bed), 0)

/// The trip is over. The next scan sends them to bed.
/datum/agent_character/disconnect/away/proc/end_errand()
	var/mob/living/human/H = body
	log_game("Away travel: [owner]'s character [H.real_name] finished the trip for freight [H.away_errand["contract"]].")
	H.away_errand = null
	H.away_up = TRUE
	stop()

/// Hook (player_back()): what their player should know about a trip under way.
/datum/agent_character/disconnect/away/proc/errand_text()
	var/mob/living/human/H = body
	var/list/E = H.away_errand
	if (!length(E))
		return ""
	var/hauling = haul_text() || ship_text()
	if (hauling)
		return hauling
	var/obj/item/due = H.away_errand_goods()
	var/obj/item/freight_bale/B = istype(due, /obj/item/freight_bale) ? due : null
	var/what = B ? "You are carrying a bale for [B.address], [B.dest_name]." : (due ? "You are bringing a signed receipt back to [safehouse_forward_land_name(E["origin"])]." : "You were on your way home from a trip with a bale.")
	return " [what] [due ? "Your character carries on with the trip when you leave. To send them home instead, choose Stay in this land under While Away." : ""]"

// --- Long walks ----------------------------------------------------------------------------

/// Hook (route_step_safe()): TRUE for the border tile they are about to cross from.
/datum/agent_character/disconnect/away/proc/border_step_safe(turf/T)
	return T && T == errand_border && persistence_character_turf_safe(T, body) && !click_route_hazard_turf(T) && !justice_exile_refusal(body, T)

/// Walks one leg towards goal in the background. target is skipped for a while when there is no way.
/datum/agent_character/disconnect/away/proc/walk_far(turf/goal, reach, atom/target)
	set waitfor = FALSE
	if (route_running || !goal || !route_can_move())
		return
	route_running = TRUE
	try
		var/got = run_leg(goal, reach)
		if (got)
			errand_tries = 0
		else if (!isnull(got))
			errand_failed()
			if (target && errand_tries % 4 == 0)
				note_failed(target)
	catch (var/exception/E)
		route_running = FALSE
		throw E
	route_running = FALSE

/// A route for one leg: straight for the goal when it is near, else to open ground on the way, trying either side of what is in between.
/datum/agent_character/disconnect/away/proc/plan_leg(turf/goal, reach)
	var/turf/here = get_turf(body)
	var/dist = get_dist(here, goal)
	if (dist > AWAY_TRIP_LEG)
		var/dx = (goal.x - here.x) / dist
		var/dy = (goal.y - here.y) / dist
		for (var/off in list(0, 16, -16, 32, -32))
			var/turf/T = locate(clamp(round(here.x + dx * AWAY_TRIP_LEG - dy * off), 2, world.maxx - 1), clamp(round(here.y + dy * AWAY_TRIP_LEG + dx * off), 2, world.maxy - 1), here.z)
			var/list/path = agent_route_search(here, T, AWAY_TRIP_LEG_REACH, FALSE, AWAY_TRIP_NODES, leg_avoid)
			if (path)
				return path
			sleep(world.tick_lag)
	return agent_route_search(here, goal, reach, FALSE, AWAY_TRIP_NODES * 2, leg_avoid)

/// The tiles round vehicle A that can be stood on, nearest to goal first. The long routes take no account of its doors and walls.
/datum/agent_character/disconnect/away/proc/vehicle_exits(obj/structure/vehicleparts/axis/A, turf/goal)
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		for (var/d in cardinal)
			var/turf/T = get_step(F, d)
			if (!T || (T in .) || (locate(/obj/structure/vehicleparts/frame) in T) || !route_step_safe(T))
				continue
			var/spot = 1
			while (spot <= length(.) && get_dist(.[spot], goal) <= get_dist(T, goal))
				spot++
			var/list/exits = .
			exits.Insert(spot, T)

/// Walks one leg. Returns TRUE when they got somewhere, FALSE when there is no way, and null when something
/// new stopped them on the spot: that is worth another route at once, but it is no progress. stepped_off is set once they are off a vehicle.
/datum/agent_character/disconnect/away/proc/run_leg(turf/goal, reach, stepped_off = FALSE)
	var/mob/living/human/H = body
	if (storey_of(H))
		return run_short_route(storey_exits(goal), goal, null, 0)
	var/obj/structure/vehicleparts/frame/F = locate() in H.loc
	if (F?.axis && !stepped_off)
		return run_short_route(vehicle_exits(F.axis, goal), goal, null, 0) && run_leg(goal, reach, TRUE)
	if (world.time >= leg_avoid_until)
		leg_avoid = null
		leg_avoid_until = world.time + 1 MINUTES
	var/list/path = plan_leg(goal, reach)
	if (!path)
		leg_avoid = null
		return FALSE
	var/last_health = H.health
	var/steps = 0
	for (var/i in 2 to path.len)
		if (next_action > world.time)
			sleep(next_action - world.time)
		// Danger ends the walk; the next think runs from it.
		if (!route_can_move() || active_threat() || H.health < last_health - 0.5)
			return TRUE
		if (length(click_route_hostiles_near(H)))
			return steps > 0
		if (!route_move(path[i]))
			// Someone or something is in the way: the next route goes around that tile.
			leg_avoid = leg_avoid || list()
			var/known = (path[i] in leg_avoid)
			leg_avoid |= path[i]
			if (steps)
				return TRUE
			return known ? FALSE : null
		steps++
		last_health = H.health
	return TRUE

// --- The board's order -------------------------------------------------------------------------

/// Asks the members of H's faction who may travel to carry C, or calls that off. Returns TRUE on success.
/obj/structure/berth/quay/proc/order_abroad(mob/living/human/H, obj/craft_contract/abroad/C, by_truck = FALSE, by_ship = FALSE, by_plane = FALSE)
	freight_refusal = ""
	if (!map.can_manage_stockpiles(H, H.civilization) || !istype(C) || C.loc != src)
		freight_refusal = "only the leader or an officer with the stockpiles power can ask that"
	else if (C.ordered_by == H.civilization)
		C.ordered_by = ""
		return TRUE
	else
		C.by_ship = by_ship
		C.by_plane = by_plane
		freight_refusal = away_travel_order_refusal(C, H.civilization)
	if (freight_refusal)
		return FALSE
	C.ordered_by = H.civilization
	C.by_truck = by_truck && !by_ship && !by_plane
	log_game("[key_name(H)] asked [H.civilization]'s away members to carry freight [C.contract_id] to [C.dest_region][C.way_text()].")
	return TRUE

/// How C is to be carried, for the end of a sentence.
/obj/craft_contract/abroad/proc/way_text()
	return by_ship ? " by ship" : by_plane ? " by plane" : (by_truck ? " by truck" : "")

#undef AWAY_TRIP_LEG
#undef AWAY_TRIP_LEG_REACH
#undef AWAY_TRIP_NODES
#undef AWAY_TRIP_RETRY
#undef AWAY_TRIP_TRIES
#undef AWAY_TRIP_LOOK
#undef AWAY_TRIP_BORDER_TRIES
#undef AWAY_TRIP_WAKE_MAX
