// ============================================================
// Standing requests (docs/standing-requests.md): "wanted" at a freight depot
// ------------------------------------------------------------
// From the industrial bridge (docs/1903-to-1943-industrial-bridge.md): a
// player posts a standing request at a freight depot for a quantity of one
// good (gasoline, diesel, steel, rubber, brass or cloth). Anyone may fill it,
// in part or in full, by handing the goods in at the depot. Whatever is handed
// in goes into the request's store and the request shrinks by exactly what was
// accepted. The poster collects the store at the depot.
//
// The request makes nothing. It creates no goods, no money and needs no buyer
// online: the only pay is what the poster put into it when posting (one stack,
// such as coins), paid out in shares as the goods come in. A fuel request is
// posted with the empty container that will hold the fuel.
//
// A request is a record object inside the depot, like a freight contract
// (craft/contract.dm), so the world save keeps it with its store and pay.
// Every field is plain text or a number. Nothing here sleeps.
// ============================================================

// Requests a depot holds, and requests one party may post at one depot.
#define STANDING_REQUESTS_MAX 12
#define STANDING_REQUESTS_PER_PARTY 3
// The largest quantity one request may ask for.
#define STANDING_REQUEST_MAX_AMOUNT 5000

// good key => list(what to call it, stack type) or list(what to call it, reagent id, TRUE).
/// Returns the table of goods a standing request can ask for, keyed by good name.
/proc/standing_request_goods()
	var/static/list/goods
	if (!goods)
		goods = list(
			"gasoline" = list("units of gasoline", "gasoline", TRUE),
			"diesel" = list("units of diesel", "diesel", TRUE),
			"steel" = list("steel sheets", /obj/item/stack/material/steel),
			"rubber" = list("rubber sheets", /obj/item/stack/material/rubber),
			"brass" = list("brass ingots", /obj/item/stack/material/brass),
			"cloth" = list("cloth", /obj/item/stack/material/cloth))
	return goods

/// Returns the display name of the requested good key, or key itself when unknown.
/proc/standing_request_good_name(key)
	var/list/G = standing_request_goods()[key]
	return G ? G[1] : key

/// Returns TRUE when the requested good key is a fuel measured in reagent units.
/proc/standing_request_is_fuel(key)
	var/list/G = standing_request_goods()[key]
	return G && G.len >= 3 && G[3]

// The store: what has been handed in, kept apart from the pay.
/obj/standing_request_store
	name = "request store"
	invisibility = 101
	anchored = TRUE
	density = FALSE

/obj/standing_request_store/ex_act(severity)
	return

/obj/standing_request
	name = "standing request"
	invisibility = 101
	anchored = TRUE
	density = FALSE
	var/request_id = ""
	var/good = ""
	var/asked = 0      // What was asked for when posted.
	var/wanted = 0     // What is still wanted.
	var/pay_total = 0  // The pay stack's size when posted.
	var/paid = 0       // Paid out so far.
	var/poster_party = ""
	var/poster_name = ""

/obj/standing_request/ex_act(severity)
	return

/// Returns the storage object holding delivered goods, creating it when needed.
/obj/standing_request/proc/store()
	var/obj/standing_request_store/S = locate() in contents
	if (!S)
		S = new(src)
	return S

/// Returns the payment stack held by this request, or null.
/obj/standing_request/proc/pay_stack()
	for (var/obj/item/stack/S in contents)
		return S
	return null

// The container a fuel request fills.
/// Returns the container holding delivered fuel, or null.
/obj/standing_request/proc/fuel_container()
	var/obj/standing_request_store/S = store()
	for (var/obj/item/weapon/reagent_containers/C in S.contents)
		return C
	return null

/// Returns the amount of the wanted good received so far.
/obj/standing_request/proc/received()
	if (standing_request_is_fuel(good))
		var/obj/item/weapon/reagent_containers/C = fuel_container()
		return C && C.reagents ? C.reagents.get_reagent_amount(standing_request_goods()[good][2]) : 0
	var/n = 0
	for (var/obj/item/stack/S in store().contents)
		n += S.amount
	return n

/// Returns the text describing the request, what is wanted and the payment.
/obj/standing_request/proc/describe()
	. = "[asked] [standing_request_good_name(good)] wanted by [party_train_party_name(poster_party)]"
	. += wanted > 0 ? ": [wanted] still wanted" : ": filled"
	var/obj/item/stack/P = pay_stack()
	if (pay_total && P)
		. += ", paying [P.amount] [P.name] for the rest"
	else if (!pay_total)
		. += ", unpaid"
	var/got = received()
	if (got)
		. += ". [got] waiting for collection"
	. += "."

// What a delivery of amount is paid: the share that brings the paid total
// to pay_total * delivered / asked, so the shares add up to the whole stack.
/// Returns the payment owed for delivering amount more of the good.
/obj/standing_request/proc/share_for(amount)
	if (!pay_total || asked <= 0)
		return 0
	var/delivered = asked - wanted + amount
	var/owed = (delivered >= asked) ? pay_total : round(pay_total * delivered / asked)
	return max(0, owed - paid)

// The good of key a held thing could fill, and how much of it it holds.
/// Returns how much of the requested good key item I offers, or 0 when it does not match.
/proc/standing_request_offer_amount(obj/item/I, key)
	var/list/G = standing_request_goods()[key]
	if (!G || !I)
		return 0
	if (standing_request_is_fuel(key))
		var/obj/item/weapon/reagent_containers/C = I
		return istype(C) && C.reagents ? C.reagents.get_reagent_amount(G[2]) : 0
	var/obj/item/stack/S = I
	return (istype(S) && istype(S, G[2])) ? S.amount : 0

// Hands goods in from I. Returns what was accepted (0 when nothing was).
// The goods move into the store; the pay share goes to H.
/// Fills the request from item I held by H. Returns the amount taken.
/obj/standing_request/proc/fill(mob/living/human/H, obj/item/I)
	if (wanted <= 0 || !istype(H) || !I)
		return 0
	var/have = standing_request_offer_amount(I, good)
	if (have <= 0)
		return 0
	var/take = min(have, wanted)
	if (standing_request_is_fuel(good))
		var/obj/item/weapon/reagent_containers/C = fuel_container()
		if (!C || !C.reagents)
			return 0
		take = min(take, round(C.reagents.get_free_space()))
		if (take <= 0)
			return 0
		var/id = standing_request_goods()[good][2]
		var/before = C.reagents.get_reagent_amount(id)
		I.reagents.trans_id_to(C, id, take)
		take = round(C.reagents.get_reagent_amount(id) - before)
		if (take <= 0)
			return 0
		I.update_icon()
		C.update_icon()
	else
		var/obj/item/stack/S = I
		var/obj/item/stack/moved = S
		if (take < S.amount)
			moved = S.split(take)
			if (!moved)
				return 0
		else
			H.remove_from_mob(S)
		var/obj/standing_request_store/store = store()
		for (var/obj/item/stack/kept in store.contents)
			if (kept != moved && kept.type == moved.type && kept.amount < kept.max_amount)
				moved.transfer_to(kept)
				if (QDELETED(moved))
					break
		if (!QDELETED(moved))
			moved.forceMove(store)
	var/share = share_for(take)
	wanted -= take
	if (share)
		var/obj/item/stack/P = pay_stack()
		if (P)
			share = min(share, P.amount)
			var/obj/item/stack/given = (share < P.amount) ? P.split(share) : P
			if (given)
				given.forceMove(get_turf(H))
				H.put_in_hands(given)
				paid += share
	return take

// Everything in the store goes to H. A fuel request's container goes with it
// only once the request has ended, since it holds what is still to come.
/// Hands the delivered goods to H. Returns the number of items given.
/obj/standing_request/proc/collect(mob/living/human/H, ending = FALSE)
	var/turf/T = get_turf(H)
	if (!T)
		return 0
	var/n = 0
	for (var/obj/item/I in store().contents)
		if (!ending && standing_request_is_fuel(good))
			continue
		I.forceMove(T)
		H.put_in_hands(I)
		n++
	return n

// The poster ends the request: the goods and the pay left come back.
/// Withdraws the request for H, giving back goods and payment, and deletes it.
/obj/standing_request/proc/withdraw(mob/living/human/H)
	collect(H, TRUE)
	var/obj/item/stack/P = pay_stack()
	if (P)
		P.forceMove(get_turf(H))
		H.put_in_hands(P)
	qdel(src)

// A depot that is destroyed leaves every request's goods and pay on the ground.
/// Spills the goods and payment onto turf T.
/obj/standing_request/proc/spill(turf/T)
	if (!T)
		return
	for (var/obj/item/I in store().contents)
		I.forceMove(T)
	var/obj/item/stack/P = pay_stack()
	if (P)
		P.forceMove(T)

// ---------- At the depot ----------

/// Returns the standing requests on this depot, optionally only those of the given party.
/obj/structure/berth/quay/depot/proc/standing_requests(party = null)
	. = list()
	for (var/obj/standing_request/R in contents)
		if (!party || R.poster_party == party)
			. += R

/// Spills and deletes every standing request on the depot.
/obj/structure/berth/quay/depot/proc/spill_standing_requests()
	var/turf/T = get_turf(src)
	for (var/obj/standing_request/R in contents)
		R.spill(T)
		qdel(R)

/// Returns the board text listing the depot's standing requests.
/obj/structure/berth/quay/depot/proc/standing_requests_text()
	var/list/lines = list()
	for (var/obj/standing_request/R in standing_requests())
		lines += R.describe()
	return lines.len ? jointext(lines, "\n") : "No standing requests are posted here."

// Why H may not post a request here now, or null.
/// Returns why H cannot post a standing request here, or null.
/obj/structure/berth/quay/depot/proc/standing_request_refusal(mob/living/human/H)
	var/party = party_train_party_of(H)
	if (!party)
		return "you belong to no party that could collect it"
	if (!may_post(party))
		return "this depot takes postings from its owners only"
	if (standing_requests().len >= STANDING_REQUESTS_MAX)
		return "the depot's board is full"
	if (standing_requests(party).len >= STANDING_REQUESTS_PER_PARTY)
		return "your party has [STANDING_REQUESTS_PER_PARTY] requests here already"
	return null

// Posts a request. pay is a stack H holds (or null); container is the empty
// container a fuel request fills. Returns the request or null.
/// Posts a standing request for amount of the good key from H. Returns the request or null.
/obj/structure/berth/quay/depot/proc/post_standing_request(mob/living/human/H, key, amount, obj/item/stack/pay = null, obj/item/weapon/reagent_containers/container = null)
	if (!istype(H) || standing_request_refusal(H) || !(key in standing_request_goods()))
		return null
	amount = round(amount)
	if (standing_request_is_fuel(key))
		if (!istype(container) || !container.reagents || container.reagents.total_volume > 0 || container.reagents.maximum_volume < 1)
			return null
		amount = min(amount, round(container.reagents.maximum_volume))
	if (amount < 1 || amount > STANDING_REQUEST_MAX_AMOUNT)
		return null
	var/obj/standing_request/R = new(src)
	R.request_id = "r[rand(1, 99999999)]"
	R.good = key
	R.asked = amount
	R.wanted = amount
	R.poster_party = party_train_party_of(H)
	R.poster_name = H.real_name
	var/obj/standing_request_store/S = R.store()
	if (container)
		H.remove_from_mob(container)
		container.forceMove(S)
	if (istype(pay) && pay.amount > 0)
		H.remove_from_mob(pay)
		pay.forceMove(R)
		R.pay_total = pay.amount
	log_game("[key_name(H)] posted a standing request for [amount] [key] at the freight depot at [x],[y],[z] (pay [R.pay_total]).")
	return R

/// Returns the game sprite for a standing request good.
/proc/standing_request_picker_icon(key)
	if (standing_request_is_fuel(key))
		return /obj/item/weapon/reagent_containers/glass/barrel/jerrycan
	var/list/good = standing_request_goods()[key]
	return good ? good[2] : null

/// Captures a request's identity and displayed terms for an outstanding choice.
/obj/standing_request/proc/menu_terms()
	return json_encode(list(request_id, good, poster_party, describe()))

/// Selects the requested good before the existing native quantity prompt.
/obj/structure/berth/quay/depot/proc/post_standing_request_menu(datum/freight_board_menu/menu)
	var/mob/living/human/H = menu.user
	var/why = standing_request_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING("You can't post a request: [why]."))
		return
	var/list/rows = list()
	for (var/key in standing_request_goods())
		rows += list(picker_option(capitalize(standing_request_good_name(key)), "", standing_request_picker_icon(key), value = key))
	var/key = pick_option(H, "What do you want? Hold the pay (one stack, such as coins) in your hand to offer it. For fuel, hold an empty container in your active hand and the pay in your other hand.", "Standing requests", rows)
	if (!key || !menu.current())
		return
	var/obj/item/held = H.get_active_hand()
	var/obj/item/weapon/reagent_containers/container
	var/obj/item/stack/pay
	if (standing_request_is_fuel(key))
		container = held
		if (!istype(container) || !container.reagents || container.reagents.total_volume > 0)
			to_chat(H, SPAN_WARNING("Hold the empty container the fuel goes into."))
			return
		pay = H.get_inactive_hand()
	else
		pay = held
	if (!istype(pay))
		pay = null
	var/pay_amount = pay?.amount
	var/amount = player_input(H, "How many [standing_request_good_name(key)]? (1 to [STANDING_REQUEST_MAX_AMOUNT])", "Standing requests", 100, "num", null, TRUE)
	if (!isnum(amount) || !menu.current())
		return
	var/list/hands = list(H.l_hand, H.r_hand)
	if (!isnull(pay_amount) && (QDELETED(pay) || pay.loc != H || !(pay in hands) || pay.amount != pay_amount))
		return
	if (container && (QDELETED(container) || container.loc != H || !(container in hands)))
		return
	var/obj/standing_request/R = post_standing_request(H, key, amount, pay, container)
	if (!R)
		to_chat(H, SPAN_WARNING("The request could not be posted."))
		return
	to_chat(H, SPAN_NOTICE("You post a standing request: [R.describe()]"))

/// Picks an exact request to fill or withdraw and checks the terms again after waiting.
/obj/structure/berth/quay/depot/proc/choose_standing_request(datum/freight_board_menu/menu, withdrawing = FALSE)
	var/mob/living/human/H = menu.user
	var/obj/item/held = withdrawing ? null : H.get_active_hand()
	var/list/rows = list()
	var/list/terms = list()
	var/list/available_goods = list()
	for (var/obj/standing_request/R in standing_requests(withdrawing ? menu.party : null))
		if (!withdrawing)
			var/amount = standing_request_offer_amount(held, R.good)
			if (R.wanted <= 0 || amount <= 0)
				continue
			available_goods[R] = amount
		terms[R] = R.menu_terms()
		rows += list(picker_option("[length(rows) + 1]. [R.describe()]", "", standing_request_picker_icon(R.good), value = R))
	if (!withdrawing && !length(rows))
		to_chat(H, SPAN_WARNING("Put a stack of the requested goods or a container of the requested fuel in your active hand."))
		return
	var/message = withdrawing ? "Withdraw which request? What was handed in and the pay left come back to you." : "Fill which request?"
	var/obj/standing_request/R = pick_option(H, message, "Standing requests", rows)
	if (QDELETED(R) || !menu.current() || R.loc != src || terms[R] != R.menu_terms())
		return
	if (withdrawing)
		if (R.poster_party != menu.party)
			return
		R.withdraw(H)
		log_game("[key_name(H)] withdrew a standing request at [x],[y],[z].")
		to_chat(H, SPAN_NOTICE("You take the request down."))
		return
	if (QDELETED(held) || held.loc != H || H.get_active_hand() != held || standing_request_offer_amount(held, R.good) != available_goods[R])
		return
	var/took = R.fill(H, held)
	if (!took)
		to_chat(H, SPAN_WARNING("The request took nothing."))
		return
	log_game("[key_name(H)] filled [took] [R.good] of a standing request at [x],[y],[z].")
	to_chat(H, SPAN_NOTICE("You hand in [took] [standing_request_good_name(R.good)]."))

/// Collects only the posting party's requests shown when the board opened.
/obj/structure/berth/quay/depot/proc/collect_standing_requests(datum/freight_board_menu/menu, list/terms)
	var/list/current_requests = standing_requests(menu.party)
	if (length(current_requests) != length(terms))
		to_chat(menu.user, SPAN_NOTICE("The requests on this board have changed. Open it again."))
		return
	for (var/obj/standing_request/R in current_requests)
		if (terms[R] != R.menu_terms())
			to_chat(menu.user, SPAN_NOTICE("The requests on this board have changed. Open it again."))
			return
	var/mob/living/human/H = menu.user
	var/n = 0
	for (var/obj/standing_request/R in current_requests)
		n += R.collect(H)
		if (R.wanted <= 0 && R.received() <= 0 && !R.fuel_container() && !R.pay_stack())
			qdel(R)
		else if (R.wanted <= 0 && standing_request_is_fuel(R.good))
			R.withdraw(H)
			n++
	to_chat(H, n ? SPAN_NOTICE("You collect what was handed in.") : SPAN_WARNING("Nothing has been handed in yet."))

/// Opens the standing requests picker from the same depot and party.
/obj/structure/berth/quay/depot/proc/standing_requests_menu(datum/freight_board_menu/menu)
	if (!menu || menu.board != src || !menu.current())
		return
	var/list/rows = list(picker_option("Post a request", "", src, value = "post"))
	var/list/requests = standing_requests()
	if (length(requests))
		rows += list(picker_option("Fill a request", "", /obj/structure/closet/crate, value = "fill"))
	var/list/terms = list()
	if (menu.party)
		for (var/obj/standing_request/R in requests)
			if (R.poster_party == menu.party)
				terms[R] = R.menu_terms()
	if (length(terms))
		rows += list(picker_option("Collect deliveries", "", /obj/structure/closet/crate, value = "collect"))
		rows += list(picker_option("Withdraw a request", "", src, value = "withdraw"))
	var/action = pick_option(menu.user, standing_requests_text(), "Standing requests", rows)
	if (!action || !menu.current())
		return
	switch (action)
		if ("post")
			post_standing_request_menu(menu)
		if ("fill", "withdraw")
			choose_standing_request(menu, action == "withdraw")
		if ("collect")
			collect_standing_requests(menu, terms)

#undef STANDING_REQUESTS_MAX
#undef STANDING_REQUESTS_PER_PARTY
#undef STANDING_REQUEST_MAX_AMOUNT
