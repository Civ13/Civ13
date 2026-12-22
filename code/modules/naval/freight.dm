// ============================================================
// Freight contracts (docs/craft-core.md): crates carried between harbours
// ------------------------------------------------------------
// The first kind of contract (craft/contract.dm). At a mooring post a player
// offers a closed crate for carriage to another harbour, with whatever they
// hold in their hand as the reward. The post takes both in. A registered
// crew whose ship lies within reach of the post takes the contract: the
// crate comes out sealed, set down beside them. Whoever hands the sealed crate in at the
// destination post is paid the reward there by the harbour.
//
// Opening a sealed crate breaks the seal. A crate handed in with a broken
// seal earns nothing: the reward goes back to wait for whoever offered it,
// as it does when the crate was lost and they write it off.
//
// The record and its reward lie in the post, the crate remembers its
// contract by id, and nothing is a timer, so all of it is kept by the world
// save.
// ============================================================

#define FREIGHT_REACH 2
#define FREIGHT_BOARD_MAX 6

var/global/list/freight_crates = list()    // contract id = sealed crate

// The same player, party and board must still be present after a menu wait.
/datum/freight_board_menu
	var/obj/structure/board
	var/turf/site
	var/mob/living/human/user
	var/client/connection
	var/had_connection
	var/obj/map_metadata/region
	var/datum/admission
	var/party
	var/owner_party
	var/welcome
	var/harbour

/datum/freight_board_menu/New(obj/structure/S, mob/living/human/H)
	if (!istype(S) || !istype(H))
		return
	board = S
	site = S.loc
	user = H
	connection = H.client
	had_connection = !!connection
	region = map
	admission = persistence_admission_identity
	party = party_train_party_of(H)
	var/obj/structure/berth/quay/Q = S
	if (istype(Q))
		owner_party = Q.owner_party
		welcome = Q.welcome
		harbour = Q.harbour

/// Checks that the original board and player can still transact.
/datum/freight_board_menu/proc/current()
	if (!site || QDELETED(board) || board.loc != site || region != map || admission != persistence_admission_identity || QDELETED(user))
		return FALSE
	if (user.client != connection || (had_connection && (!connection || connection.mob != user)))
		return FALSE
	return user.z == site.z && within_reach(user, board) && !user.incapacitated() && party_train_party_of(user) == party

/// Checks that the post's administration still matches the displayed settings.
/datum/freight_board_menu/proc/settings_current()
	var/obj/structure/berth/quay/Q = board
	return istype(Q) && current() && owner_party == Q.owner_party && welcome == Q.welcome && harbour == Q.harbour

/obj/craft_contract/freight
	name = "freight contract"
	kind = "freight"
	var/origin_name = ""
	var/dest_name = ""
	var/dest_x = 0
	var/dest_y = 0
	var/dest_z = 0
	var/crate_name = ""        // What the crate was called before it was sealed.
	var/seal_broken = 0

// The mooring post the crate is bound for, or null when it is gone.
/// Returns the destination quay of this freight contract, or null.
/obj/craft_contract/freight/proc/destination()
	var/turf/T = locate(dest_x, dest_y, dest_z)
	return T ? (locate(/obj/structure/berth/quay) in T) : null // any storey: the quay at saved coordinates

// The crate: in the record while the contract is on offer, out in the world
// once it is taken, null when it has been destroyed.
/// Returns the sealed crate of this contract, or null when it is lost.
/obj/craft_contract/freight/proc/crate()
	var/obj/structure/closet/crate/C = locate(/obj/structure/closet/crate) in contents
	if (C)
		return C
	C = freight_crates[contract_id]
	if (C && !QDELETED(C) && C.freight_id == contract_id)
		return C
	return null

/obj/craft_contract/freight/describe(turf/from)
	var/turf/T = locate(dest_x, dest_y, dest_z)
	var/where = ""
	if (from && T && from.z == T.z)
		where = ", [get_dist(from, T)] tiles [submarine_bearing(from, T)]"
	. = "A crate for [dest_name][where], offered by [party_train_party_name(poster_party)]. Reward: [reward_text()]."
	switch (state)
		if (CONTRACT_TAKEN)
			. += " Carried by the [taker_craft] ([taker_name])."
		if (CONTRACT_RETURNED)
			. += " Ended: [returned_why]. The reward waits here for [party_train_party_name(poster_party)]."

/obj/craft_contract/freight/take_refusal(mob/living/human/H, datum/craft/C)
	. = ..()
	if (!. && !destination())
		return "the destination board is gone"

/obj/craft_contract/freight/take(mob/living/human/H, datum/craft/C)
	var/obj/structure/closet/crate/box = locate(/obj/structure/closet/crate) in contents
	if (!box)
		last_refusal = "the crate is gone"
		return FALSE
	if (!..())
		return FALSE
	box.forceMove(freight_set_down(H))
	return TRUE

// Where a crate handed to this character is set down: a clear tile beside
// them, or the one they stand on when there is none.
/// Sets down freight carried by H on a free neighbouring turf.
/proc/freight_set_down(mob/H)
	var/turf/here = get_turf(H)
	for (var/d in cardinal)
		var/turf/T = get_step(here, d)
		if (!T || T.density || istype(T, /turf/floor/beach/water))
			continue
		var/blocked = FALSE
		for (var/atom/movable/M in storey_contents(T, H))
			if (M.density)
				blocked = TRUE
				break
		if (!blocked)
			return T
	return here

// Takes the seal off the crate and forgets it.
/// Removes the contract's seal from the given crate and restores its name.
/obj/craft_contract/freight/proc/unseal(obj/structure/closet/crate/box)
	if (!box)
		return
	freight_crates -= contract_id
	if (box.freight_id == contract_id)
		box.freight_id = ""
		if (length(crate_name))
			box.name = crate_name

// The sealed crate arrives at its harbour. Returns TRUE when the reward was
// paid; FALSE with last_refusal set when it was not.
/// Delivers the crate at quay and pays H. Returns FALSE when it is not due there or the seal is broken.
/obj/craft_contract/freight/proc/deliver(mob/living/human/H, obj/structure/berth/quay/at)
	var/obj/structure/closet/crate/box = crate()
	if (state != CONTRACT_TAKEN || !box || !at || at != destination())
		last_refusal = "that crate is not due here"
		return FALSE
	unseal(box)
	if (seal_broken)
		give_back("the crate reached [dest_name] with its seal broken")
		last_refusal = "the seal is broken, so nothing is paid"
		return FALSE
	log_game("[key_name(H)] delivered freight [contract_id] from [origin_name] to [dest_name] ([reward_text()]).")
	pay(H)
	qdel(src)
	return TRUE

// The poster takes an offer down: crate and reward come back out.
/// Lets the poster H withdraw an open contract and take the crate back. Returns TRUE on success.
/obj/craft_contract/freight/proc/withdraw(mob/living/human/H)
	if (state != CONTRACT_OPEN || !istype(H) || party_train_party_of(H) != poster_party)
		return FALSE
	var/obj/structure/closet/crate/box = crate()
	if (box)
		unseal(box)
		box.forceMove(freight_set_down(H))
	pay(H)
	qdel(src)
	return TRUE

// The poster can close freight whose crate or destination has been lost.
/// Returns why a taken contract can be written off, or null when it cannot.
/obj/craft_contract/freight/proc/write_off_reason()
	if (!crate())
		return "the crate was lost"
	if (!destination())
		return "the destination board is gone"
	return null

/// Lets the poster H write off a lost taken contract. Returns TRUE on success.
/obj/craft_contract/freight/proc/write_off(mob/living/human/H)
	if (state != CONTRACT_TAKEN || !istype(H) || party_train_party_of(H) != poster_party)
		return FALSE
	var/reason = write_off_reason()
	if (!reason)
		return FALSE
	unseal(crate())
	give_back(reason)
	return TRUE

// Everything comes out where the board stood.
/// Spills the crate and rewards onto turf T and deletes the contract.
/obj/craft_contract/freight/proc/spill(turf/T)
	var/obj/structure/closet/crate/box = crate()
	unseal(box)
	if (box && box.loc == src && T)
		box.forceMove(T)
	for (var/obj/item/I in reward_items())
		if (T)
			I.forceMove(T)
	qdel(src)

// ---------------------------------------------------------------- the crate

/obj/structure/closet/crate
	// The id of the freight contract whose seal this crate carries, or "".
	var/freight_id = ""

/obj/structure/closet/crate/after_load()
	..()
	if (length(freight_id))
		freight_crates[freight_id] = src

/obj/structure/closet/crate/Destroy()
	if (length(freight_id) && freight_crates[freight_id] == src)
		freight_crates -= freight_id
	return ..()

/obj/structure/closet/crate/open()
	var/was_shut = !opened
	. = ..()
	if (was_shut && opened && length(freight_id))
		var/obj/craft_contract/freight/F = craft_contract_by_id(freight_id)
		if (istype(F) && !F.seal_broken)
			F.seal_broken = 1
			visible_message(SPAN_WARNING("The freight seal on [src] breaks."))

/obj/structure/closet/crate/examine(mob/user)
	. = ..()
	if (!length(freight_id))
		return
	var/obj/craft_contract/freight/F = craft_contract_by_id(freight_id)
	if (istype(F))
		to_chat(user, SPAN_NOTICE("It carries a freight seal: bound for [F.dest_name] from [F.origin_name]. The seal is [F.seal_broken ? "broken" : "whole"]."))

// ---------------------------------------------------------------- the board

/obj/structure/berth/quay
	var/tmp/freight_refusal = ""
	// What this board calls itself and the place it stands in. A freight
	// depot on land (freight_depot.dm) is a board of the same kind.
	var/post_word = "mooring post"
	var/place_word = "harbour"

// The registered craft of this character that lies near enough to carry
// freight from here, or null.
/// Returns the craft H crews that is within dock range of this quay.
/obj/structure/berth/quay/proc/freight_crew_craft(mob/living/human/H)
	return craft_contract_crew_craft(H, get_turf(src), QUAY_DOCK_RANGE)

/// Returns the contracts on this board, optionally only those in state with_state.
/obj/structure/berth/quay/proc/contracts(with_state = null)
	. = list()
	for (var/obj/craft_contract/C in contents)
		if (istype(C, /obj/craft_contract/abroad)) // listed apart (freight_abroad.dm)
			continue
		if (isnull(with_state) || C.state == with_state)
			. += C

// Whether this party may offer contracts here: anyone at an unclaimed post,
// otherwise whoever the post welcomes.
/// Returns TRUE when the given party may post contracts at this quay.
/obj/structure/berth/quay/proc/may_post(party)
	if (!party)
		return FALSE
	if (!owner_party || party == owner_party || welcome == BERTH_WELCOME_EVERYONE)
		return TRUE
	return welcome == BERTH_WELCOME_GUESTS && (party in guests)

// A closed crate by the post that is not freight already: the one being
// pulled, else the nearest.
/// Returns the closed crate near the post that H would send, preferring one they are pulling.
/obj/structure/berth/quay/proc/crate_to_send(mob/living/human/H)
	var/obj/structure/closet/crate/best = null
	for (var/obj/structure/closet/crate/C in range(FREIGHT_REACH, src))
		if (C.opened || length(C.freight_id) || !isturf(C.loc))
			continue
		if (H && H.pulling == C)
			return C
		if (!best || get_dist(C, src) < get_dist(best, src))
			best = C
	return best

// Offers a crate for carriage to another harbour. Returns the contract, or
// null with freight_refusal set.
/// Posts a freight contract for box bound for dest. Returns the contract, or null with a refusal set.
/obj/structure/berth/quay/proc/offer_freight(mob/living/human/H, obj/structure/closet/crate/box, obj/structure/berth/quay/dest, obj/item/reward)
	freight_refusal = ""
	var/party = party_train_party_of(H)
	if (!may_post(party))
		freight_refusal = "this [place_word] does not take contracts from your party"
	else if (contracts().len >= FREIGHT_BOARD_MAX)
		freight_refusal = "the board is full"
	else if (!istype(box) || QDELETED(box) || box.opened || length(box.freight_id) || get_dist(box, src) > FREIGHT_REACH)
		freight_refusal = "a closed crate must stand within [FREIGHT_REACH] tiles of the post"
	else if (!istype(dest) || QDELETED(dest) || dest == src || !(dest in sea_harbours))
		freight_refusal = "it must be bound for another harbour or depot"
	else if (reward && (!istype(reward) || reward.loc != H))
		freight_refusal = "the reward must be in your hand"
	if (freight_refusal)
		return null
	if (reward)
		H.remove_from_mob(reward)
		if (reward.loc == H)
			freight_refusal = "you cannot let go of [reward]"
			return null
	var/obj/craft_contract/freight/F = new(src)
	F.contract_id = craft_contract_new_id()
	F.poster_party = party
	F.poster_name = H.real_name
	F.origin_name = berth_name()
	F.dest_name = dest.berth_name()
	F.dest_x = dest.x
	F.dest_y = dest.y
	F.dest_z = dest.z
	F.crate_name = box.name
	if (H.pulling == box)
		H.stop_pulling()
	box.freight_id = F.contract_id
	box.name = "freight crate for [F.dest_name]"
	freight_crates[F.contract_id] = box
	box.forceMove(F)
	if (reward)
		reward.forceMove(F)
	log_game("[key_name(H)] offered freight [F.contract_id] at [x],[y],[z] for [F.dest_name] ([F.reward_text()]).")
	return F

// Hands in every sealed crate by the post that is due here. Returns how many
// were paid for; freight_refusal says why the last one was not.
/// Takes in sealed crates bound for this quay and pays H. Returns the number delivered.
/obj/structure/berth/quay/proc/hand_in(mob/living/human/H)
	. = 0
	freight_refusal = "no sealed crate bound for this [place_word] stands within [FREIGHT_REACH] tiles of the post"
	var/list/due = freight_due()
	for (var/obj/structure/closet/crate/C in due)
		var/obj/craft_contract/freight/F = due[C]
		if (C.opened)
			freight_refusal = "close the crate first"
			continue
		if (F.deliver(H, src))
			.++
		else
			freight_refusal = F.last_refusal

/// Finds the nearby crates and taken contracts due at this post.
/obj/structure/berth/quay/proc/freight_due()
	. = list()
	for (var/obj/structure/closet/crate/C in range(FREIGHT_REACH, src))
		if (!length(C.freight_id) || !isturf(C.loc))
			continue
		var/obj/craft_contract/freight/F = craft_contract_by_id(C.freight_id)
		if (istype(F) && F.state == CONTRACT_TAKEN && F.destination() == src)
			.[C] = F

/// Captures the identities and seals the bulk hand-in would process.
/obj/structure/berth/quay/proc/freight_due_snapshot()
	var/list/due = freight_due()
	. = list()
	for (var/obj/structure/closet/crate/C in due)
		var/obj/craft_contract/freight/F = due[C]
		. += "[REF(C)]:[REF(F)]:[C.opened]:[F.seal_broken]"

/// Returns the board text listing freight at this quay, with distances from the given turf.
/obj/structure/berth/quay/proc/freight_text(turf/from)
	var/list/all = contracts()
	if (!all.len)
		return "No freight is on the board."
	var/list/lines = list("Freight at [berth_name()]:")
	for (var/obj/craft_contract/C in all)
		lines += C.describe(from)
	return jointext(lines, "\n")

/obj/structure/berth/quay/Destroy()
	var/turf/T = get_turf(src)
	for (var/obj/craft_contract/freight/F in contents)
		F.spill(T)
	spill_abroad(T)
	return ..()

// Contracts of this party on the board in a state, by a line to pick from.
/// Returns an assoc list of numbered contract descriptions to contracts for a menu.
/obj/structure/berth/quay/proc/contract_choices(with_state, party = null, lost_only = FALSE)
	. = list()
	var/n = 0
	for (var/obj/craft_contract/freight/F in contracts(with_state))
		if (party && F.poster_party != party)
			continue
		if (lost_only && !F.write_off_reason())
			continue
		n++
		.["[n]. [F.describe(get_turf(src))]"] = F

/// Returns an assoc list of numbered destination quays for a freight menu.
/obj/structure/berth/quay/proc/freight_destination_choices()
	. = list()
	var/n = 0
	for (var/obj/structure/berth/quay/Q in sea_harbours)
		if (Q == src || QDELETED(Q))
			continue
		var/where = Q.z == z ? ", [get_dist(src, Q)] tiles [submarine_bearing(get_turf(src), get_turf(Q))]" : ""
		n++
		.["[n]. [capitalize(Q.berth_name())][where] ([Q.x], [Q.y], level [Q.z])"] = Q

/// Selects a contract that still belongs to this board in the displayed state.
/obj/structure/berth/quay/proc/pick_freight_contract(datum/freight_board_menu/menu, message, with_state, party = null, lost_only = FALSE)
	var/list/choices = contract_choices(with_state, party, lost_only)
	var/list/rows = list()
	var/list/ids = list()
	var/list/destinations = list()
	for (var/label in choices)
		var/obj/craft_contract/freight/F = choices[label]
		ids[F] = F.contract_id
		destinations[F] = F.destination()
		rows += list(picker_option(label, "", /obj/structure/closet/crate, value = F))
	var/obj/craft_contract/freight/F = pick_option(menu.user, message, "Freight", rows)
	if (QDELETED(F) || !menu.current() || F.loc != src || F.contract_id != ids[F] || F.state != with_state)
		return null
	if ((party && F.poster_party != party) || (lost_only && !F.write_off_reason()))
		return null
	if (with_state == CONTRACT_OPEN && !party && F.destination() != destinations[F])
		return null
	return F

/// Checks that the same crate and destination are still available to offer.
/obj/structure/berth/quay/proc/freight_offer_current(datum/freight_board_menu/menu, obj/structure/closet/crate/box, turf/crate_site, obj/structure/berth/quay/dest, turf/dest_site)
	if (!menu.current() || !may_post(menu.party) || QDELETED(box) || !crate_site || box.loc != crate_site || box.opened || length(box.freight_id) || box.z != z || get_dist(box, src) > FREIGHT_REACH || storey_out_of_reach(box, src))
		return FALSE
	if (QDELETED(dest) || !dest_site || dest.loc != dest_site || !(dest in sea_harbours))
		return FALSE
	// The saved contract routes to the board at these coordinates.
	return (locate(/obj/structure/berth/quay) in dest_site) == dest // any storey: the quay at saved coordinates

/// Chooses the destination and preserves the direct offer confirmation.
/obj/structure/berth/quay/proc/freight_offer_menu(datum/freight_board_menu/menu)
	if (!may_post(menu.party))
		return
	var/mob/living/human/H = menu.user
	var/obj/structure/closet/crate/box = crate_to_send(H)
	if (!box)
		to_chat(H, SPAN_WARNING("Stand a closed crate within [FREIGHT_REACH] tiles of the post first. Whatever is in it is the freight."))
		return
	var/turf/crate_site = box.loc
	var/list/ports = freight_destination_choices()
	if (!ports.len)
		to_chat(H, SPAN_WARNING("There is no other harbour or depot to send it to."))
		return
	var/list/rows = list()
	var/list/sites = list()
	for (var/label in ports)
		var/obj/structure/berth/quay/Q = ports[label]
		sites[Q] = Q.loc
		rows += list(picker_option(label, "", Q, value = Q))
	var/obj/structure/berth/quay/dest = pick_option(H, "Send [box] where?", "Freight", rows)
	if (!dest || !freight_offer_current(menu, box, crate_site, dest, sites[dest]))
		return
	var/destination_name = dest.berth_name()
	var/obj/item/reward = H.get_active_hand()
	var/obj/item/stack/stack_reward = reward
	var/reward_amount = istype(stack_reward) ? stack_reward.amount : null
	var/terms = reward ? "The reward is [reward] in your hand: the [place_word] holds it and whoever hands the sealed crate in at [destination_name] is paid there." : "Your hand is empty, so there is no reward. Hold the reward in your active hand to offer one."
	if (WWinput(H, "[terms] The post takes the crate in until a crew takes the contract. Offer it?", "Freight", "No", list("Yes", "No")) != "Yes")
		return
	if (!freight_offer_current(menu, box, crate_site, dest, sites[dest]) || dest.berth_name() != destination_name || H.get_active_hand() != reward)
		return
	if (istype(stack_reward) && stack_reward.amount != reward_amount)
		return
	var/obj/craft_contract/freight/F = offer_freight(H, box, dest, reward)
	if (!F)
		to_chat(H, SPAN_WARNING("The contract is not posted: [freight_refusal]."))
		return
	visible_message(SPAN_NOTICE("[H] posts a freight contract for [F.dest_name] at the [post_word]."))

/// Opens the freight board for the same player who opened the quay or depot.
/obj/structure/berth/quay/proc/freight_menu(datum/freight_board_menu/menu)
	if (menu.board != src || !menu.current())
		return
	var/mob/living/human/H = menu.user
	var/party = menu.party
	var/list/due = freight_due_snapshot()
	var/list/rows = list()
	if (may_post(party))
		rows += list(picker_option("Offer a contract", "", src, value = "offer"))
	if (contracts(CONTRACT_OPEN).len)
		rows += list(picker_option("Take a contract", "", /obj/structure/closet/crate, value = "take"))
	rows += list(picker_option("Hand in freight", "", /obj/structure/closet/crate, value = "deliver"))
	if (party && contract_choices(CONTRACT_OPEN, party).len)
		rows += list(picker_option("Withdraw a contract", "", src, value = "withdraw"))
	if (party && contract_choices(CONTRACT_TAKEN, party, TRUE).len)
		rows += list(picker_option("Write off lost freight", "", src, value = "write_off"))
	if (party && contract_choices(CONTRACT_RETURNED, party).len)
		rows += list(picker_option("Collect a returned reward", "", src, value = "collect"))
	if (handles_abroad())
		rows += list(picker_option("Freight for other lands", "", /obj/item/freight_bale, value = "abroad"))
	var/action = pick_option(H, freight_text(get_turf(src)), "Freight", rows)
	if (!action || !menu.current())
		return
	switch (action)
		if ("offer")
			freight_offer_menu(menu)
		if ("abroad")
			abroad_menu(menu)
		if ("take")
			var/datum/craft/carrier = freight_crew_craft(H)
			var/obj/craft_contract/freight/F = pick_freight_contract(menu, "Take which contract? The sealed crate is set down beside you. Hand it in unopened where it is bound to be paid.", CONTRACT_OPEN)
			if (!F || freight_crew_craft(H) != carrier)
				return
			if (!F.take(H, carrier))
				to_chat(H, SPAN_WARNING("You cannot take it: [F.last_refusal]."))
				return
			log_game("[key_name(H)] took freight [F.contract_id] at [x],[y],[z] for the [F.taker_craft].")
			visible_message(SPAN_NOTICE("[H] takes the freight for [F.dest_name] aboard the [F.taker_craft]."))
		if ("deliver")
			if (!listequal(due, freight_due_snapshot()))
				to_chat(H, SPAN_NOTICE("The freight at the post has changed. Open the board again."))
				return
			var/paid = hand_in(H)
			if (paid)
				visible_message(SPAN_NOTICE("[H] hands in [paid] crate\s of freight and is paid by the [place_word]."))
			else
				to_chat(H, SPAN_WARNING("Nothing is paid: [freight_refusal]."))
		if ("withdraw")
			var/obj/craft_contract/freight/F = pick_freight_contract(menu, "Withdraw which contract? The crate and the reward come back to you.", CONTRACT_OPEN, party)
			if (F && F.withdraw(H))
				to_chat(H, SPAN_NOTICE("You take the contract down."))
		if ("write_off")
			var/obj/craft_contract/freight/F = pick_freight_contract(menu, "Write off which contract? Its crate or destination is gone. The reward comes back to the board for you.", CONTRACT_TAKEN, party, TRUE)
			if (F && F.write_off(H))
				to_chat(H, SPAN_NOTICE("The freight is written off. Collect the reward from the board."))
		if ("collect")
			var/obj/craft_contract/freight/F = pick_freight_contract(menu, "Collect which reward?", CONTRACT_RETURNED, party)
			if (F && F.collect(H))
				to_chat(H, SPAN_NOTICE("The [place_word] hands the reward back."))
