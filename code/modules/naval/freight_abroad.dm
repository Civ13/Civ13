// ============================================================
// Freight to other lands (docs/freight-abroad.md): hired hauling
// ------------------------------------------------------------
// At a freight depot or mooring post a sender has goods sealed in a bale,
// addressed to a person or a faction in another land, with the haulier's pay
// sealed inside. Whoever takes the bale leaves the deposit the sender asked
// for, in coins, and carries it there by any road a traveller has.
//
// Handed over whole, at any depot or post of that land or to the person it is
// addressed to, the bale pays its haulier on the spot and a receipt is signed.
// The receipt, brought or sent back to the board the bale left from, gets the
// deposit back for whoever holds it. When the time the sender allowed is up
// and no receipt has come, the sender may keep the deposit.
//
// Nothing is told from land to land except by what is carried: the bale and
// the receipt are ordinary items holding the real goods and plain text, so
// they cross like anything else (region_travel_generic.dm) and are saved like
// anything else. A bale is one person's load; a cart takes several.
// ============================================================

#define FREIGHT_BALE_SPACE 28 // summed w_class, as the largest backpack holds
#define FREIGHT_BALE_ITEMS 20
#define FREIGHT_BALE_REACH 2 // tiles from the board, as for crates
#define FREIGHT_ABROAD_MAX 6 // contracts one board holds
#define FREIGHT_ABROAD_WAITING_MAX 20 // bales one board keeps for collection
#define FREIGHT_ABROAD_DEPOSIT_MAX 500
#define FREIGHT_ABROAD_DAY 864000 // deciseconds
#define FREIGHT_ADDRESS_MAX 60

// ---------------------------------------------------------------- names

/// Returns the lands of the group a bale can be addressed to, as region ids.
/proc/freight_abroad_lands()
	. = list()
	if (!shard_group || !shard_group.enabled || !islist(land_stages))
		return
	for (var/land in land_stages)
		if (land != shard_group.region && (land in shard_group.peers))
			. += land

/// Returns this land's region id, or an empty text outside a group.
/proc/freight_abroad_here()
	return (shard_group && shard_group.enabled && istext(shard_group.region)) ? shard_group.region : ""

/// Reduces a name to what two spellings of it share, so an address matches however it was typed.
/proc/freight_address_key(text)
	if (!istext(text))
		return ""
	var/plain = html_decode(text)
	return ckey(plain) || lowertext(trim(plain))

/// Returns TRUE when a parcel addressed to the given name is meant for H: by their own name or their faction's.
/proc/freight_addressed_to(address, mob/living/human/H)
	var/wanted = freight_address_key(address)
	if (!length(wanted) || !istype(H))
		return FALSE
	if (freight_address_key(H.real_name) == wanted)
		return TRUE
	return H.civilization && H.civilization != "none" && freight_address_key(H.civilization) == wanted

// ---------------------------------------------------------------- the bale

// The pay, kept apart from the goods.
/obj/item/freight_pay
	name = "haulier's pay"
	desc = "The pay sealed in with a bale of freight."
	icon = 'icons/obj/bureaucracy.dmi'
	icon_state = "deliverypackage"

/obj/item/freight_bale
	name = "sealed bale"
	desc = "Goods wrapped and sealed for carriage to another land."
	icon = 'icons/obj/bureaucracy.dmi'
	icon_state = "deliverypackage"
	item_state = "deliverypackage"
	w_class = ITEM_SIZE_GARGANTUAN
	throw_range = 1
	var/contract_id = ""
	var/seal_code = ""     // Copied onto the receipt; the board it left from compares it.
	var/origin_region = ""
	var/origin_name = ""   // The board and its land, as the label reads.
	var/dest_region = ""
	var/dest_name = ""
	var/address = ""
	var/sender = ""
	var/delivered = FALSE  // Handed over: no seal, pay or receipt any more.

/obj/item/freight_bale/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("The label reads: for [address], [dest_name]. From [sender], [origin_name]."))
	if (!delivered)
		to_chat(user, SPAN_NOTICE("The seal is whole. The pay inside is [pay_text()]. Hand it in at a freight depot or mooring post in [dest_name], or give it to [address] in person."))

/// Returns the holder of the haulier's pay, or null when there is none.
/obj/item/freight_bale/proc/pay_holder()
	return locate(/obj/item/freight_pay) in contents

/// Returns the pay sealed in the bale as readable text.
/obj/item/freight_bale/proc/pay_text()
	var/obj/item/freight_pay/P = pay_holder()
	var/list/named = list()
	if (P)
		for (var/obj/item/I in P.contents)
			var/obj/item/stack/S = I
			named += (istype(S) && S.amount > 1) ? "[S.amount] [I.name]" : "\a [I]"
	return named.len ? jointext(named, ", ") : "nothing"

/// Returns the goods in the bale, without the pay.
/obj/item/freight_bale/proc/goods()
	. = list()
	for (var/obj/item/I in contents)
		if (!istype(I, /obj/item/freight_pay))
			. += I

/// Hands the pay to H, or leaves it on turf T.
/obj/item/freight_bale/proc/release_pay(mob/living/human/H, turf/T)
	var/obj/item/freight_pay/P = pay_holder()
	if (!P)
		return
	for (var/obj/item/I in P.contents)
		I.forceMove(T)
		if (istype(H))
			H.put_in_hands(I)
	qdel(P)

/// Opens the bale on turf T, leaving everything in it there.
/obj/item/freight_bale/proc/unpack(turf/T)
	release_pay(null, T)
	for (var/obj/item/I in goods())
		I.forceMove(T)
	qdel(src)

/// Settles the bale as handed over by H: the pay is H's, and so is the receipt signed by signer. Returns the receipt.
/obj/item/freight_bale/proc/deliver(mob/living/human/H, signer)
	if (delivered || !istype(H))
		return null
	var/turf/T = get_turf(H)
	delivered = TRUE
	name = "bale for [address]"
	// The receipt first: with one hand free it is the pay that lands at their feet, not the paper worth the deposit.
	var/obj/item/weapon/paper/freight_receipt/R = new(T)
	R.fill_in(src, H.real_name, signer)
	H.put_in_hands(R)
	release_pay(H, T)
	log_game("[key_name(H)] delivered freight [contract_id] from [origin_region] for [address] in [freight_abroad_here()], signed for by [signer].")
	return R

/obj/item/freight_bale/attack_self(mob/living/human/user)
	if (istype(user))
		open_by(user)

/// Asks user about breaking a whole seal, then unpacks the bale at their feet.
/obj/item/freight_bale/proc/open_by(mob/living/human/user)
	set waitfor = FALSE
	if (!delivered)
		var/list/rows = list(
			picker_option("Break the seal", "You get the goods and the pay. No receipt can be signed for the bale afterwards, so any deposit left for it is lost.", src, value = "break"),
			picker_option("Leave it sealed", "", src, value = "leave"))
		if (pick_option(user, "This bale is sealed for [address], [dest_name].", "Sealed bale", rows) != "break")
			return
	if (QDELETED(src) || QDELETED(user) || loc != user || !user.item_is_in_hands(src) || user.incapacitated())
		return
	var/turf/T = get_turf(user)
	if (!user.transfer_held_item_to(src, T))
		return
	if (!delivered)
		log_game("[key_name(user)] broke the seal of freight [contract_id] from [origin_region] for [address].")
	user.visible_message(SPAN_NOTICE("[user] opens \the [src]."), SPAN_NOTICE("You open \the [src]."))
	unpack(T)

// Held out to the person it is addressed to.
/obj/item/freight_bale/attack(mob/living/M, mob/living/user)
	var/mob/living/human/H = M
	if (delivered || user.a_intent != I_HELP || !istype(H) || H == user || !istype(user, /mob/living/human))
		return ..()
	if (!freight_addressed_to(address, H))
		to_chat(user, SPAN_WARNING("The bale is addressed to [address]."))
		return
	offer_to(H, user)

/// Asks the addressee H to sign for the bale carrier holds, then hands it over.
/obj/item/freight_bale/proc/offer_to(mob/living/human/H, mob/living/human/carrier)
	set waitfor = FALSE
	to_chat(carrier, SPAN_NOTICE("You hold out the bale to [H]."))
	var/list/rows = list(
		picker_option("Take it and sign the receipt", "The pay inside goes to [carrier].", src, value = "sign"),
		picker_option("Refuse it", "", src, value = "refuse"))
	var/answer = pick_option(H, "[carrier] has a sealed bale for you from [sender], [origin_name].", "Sealed bale", rows)
	if (QDELETED(src) || QDELETED(H) || QDELETED(carrier))
		return
	if (answer != "sign")
		to_chat(carrier, SPAN_NOTICE("[H] does not take the bale."))
		return
	if (!hand_to(H, carrier))
		to_chat(carrier, SPAN_WARNING("The bale could not be handed over."))

/// Hands the bale from carrier to the addressee H, who signs for it. Returns TRUE on success.
/obj/item/freight_bale/proc/hand_to(mob/living/human/H, mob/living/human/carrier)
	if (delivered || loc != carrier || H.incapacitated() || carrier.incapacitated() || !within_reach(carrier, H) || !freight_addressed_to(address, H))
		return FALSE
	if (!carrier.transfer_held_item_to(src, get_turf(H)))
		return FALSE
	deliver(carrier, H.real_name)
	H.put_in_hands(src)
	carrier.visible_message(SPAN_NOTICE("[H] takes a bale from [carrier] and signs for it."))
	return TRUE

// ---------------------------------------------------------------- the receipt

/obj/item/weapon/paper/freight_receipt
	name = "freight receipt"
	var/contract_id = ""
	var/seal_code = ""
	var/origin_region = ""
	var/origin_name = ""

/// Writes the receipt for bale B, carried by haulier and signed for by signer.
/obj/item/weapon/paper/freight_receipt/proc/fill_in(obj/item/freight_bale/B, haulier, signer)
	contract_id = B.contract_id
	seal_code = B.seal_code
	origin_region = B.origin_region
	origin_name = B.origin_name
	info = "<b>Freight receipt</b><br>One bale from [B.sender], [B.origin_name], for [B.address], [B.dest_name]. Carried by [haulier] and handed over with its seal whole.<br>Signed: <i>[signer]</i><br><br>Whoever hands this in at [B.origin_name] is given the deposit."
	desc = "A signed receipt for a bale of freight. Hand it in at [origin_name] to get the deposit back."
	update_icon()

// ---------------------------------------------------------------- the contract

/obj/craft_contract/abroad
	name = "freight for another land"
	kind = "freight"
	var/seal_code = ""
	var/dest_region = ""
	var/dest_name = ""
	var/address = ""
	var/pay_named = ""     // The pay as text, kept while the bale is away.
	var/coin = ""          // Key in region_travel_coins.
	var/deposit = 0        // Coins asked for.
	var/days = 7           // Days allowed once taken.
	var/due = 0            // world.realtime when the sender may keep the deposit.

/// Returns the sealed bale while it lies at the board, or null.
/obj/craft_contract/abroad/proc/bale()
	return locate(/obj/item/freight_bale) in contents

/// Returns the coins left as the deposit, or null.
/obj/craft_contract/abroad/proc/deposit_stack()
	return locate(/obj/item/stack) in contents

/// Returns the deposit asked for as text.
/obj/craft_contract/abroad/proc/deposit_text()
	return deposit ? "[deposit] [freight_coin_name(coin)]" : "none"

/obj/craft_contract/abroad/reward_text()
	return pay_named

/obj/craft_contract/abroad/describe(turf/from)
	. = "A bale for [address], [dest_name], from [poster_name]. Pay: [pay_named]. Deposit: [deposit_text()]. Time allowed: [days] real day\s."
	if (length(ordered_by) && state == CONTRACT_OPEN)
		. += " Members of [ordered_by] are asked to carry it[way_text()]."
	if (state == CONTRACT_TAKEN)
		. += overdue() ? " Taken by [taker_name], and the time is up." : " Taken by [taker_name], [days_left()] real day\s left."

/// Returns the whole days left before the sender may keep the deposit.
/obj/craft_contract/abroad/proc/days_left()
	// world.realtime is only exact to a minute or two.
	return max(0, ceil((due - world.realtime) / FREIGHT_ABROAD_DAY - 0.01))

/// Returns TRUE when the time allowed has run out without a receipt.
/obj/craft_contract/abroad/proc/overdue()
	return state == CONTRACT_TAKEN && world.realtime >= due

// Any traveller may carry a bale: the deposit answers for it, not ship's papers.
/obj/craft_contract/abroad/take_refusal(mob/living/human/H, datum/craft/C)
	if (state != CONTRACT_OPEN || !bale())
		return "that bale is no longer on offer"
	if (!istype(H))
		return "nobody is there to take it"
	if (deposit)
		var/obj/item/stack/S = H.get_active_hand()
		if (!istype(S) || !istype(S, region_travel_coins[coin]) || S.amount < deposit)
			return "hold the deposit of [deposit_text()] in your active hand"
	return null

/// Gives H the bale against the deposit in their hand. Returns TRUE on success.
/obj/craft_contract/abroad/take(mob/living/human/H, datum/craft/C)
	last_refusal = take_refusal(H, C)
	if (last_refusal)
		return FALSE
	if (deposit)
		var/obj/item/stack/S = H.get_active_hand()
		if (S.amount > deposit)
			var/obj/item/stack/part = S.split(deposit)
			if (!part)
				last_refusal = "the deposit could not be counted out"
				return FALSE
			part.forceMove(src)
			S.update_icon()
		else if (!H.transfer_held_item_to(S, src))
			last_refusal = "you cannot let go of the deposit"
			return FALSE
	var/obj/item/freight_bale/B = bale()
	B.forceMove(get_turf(H))
	H.put_in_hands(B)
	state = CONTRACT_TAKEN
	taker_party = party_train_party_of(H)
	taker_name = H.real_name
	ordered_by = ""
	due = world.realtime + days * FREIGHT_ABROAD_DAY
	return TRUE

/// Gives the deposit to H.
/obj/craft_contract/abroad/proc/pay_deposit(mob/living/human/H)
	var/obj/item/stack/S = deposit_stack()
	if (S)
		S.forceMove(get_turf(H))
		H.put_in_hands(S)

/// Takes the untouched bale back from H: the deposit is returned and the bale is on offer again. Returns TRUE on success.
/obj/craft_contract/abroad/proc/bring_back(mob/living/human/H, obj/item/freight_bale/B)
	if (state != CONTRACT_TAKEN || !B || B.delivered || B.contract_id != contract_id || B.seal_code != seal_code)
		return FALSE
	if (B.loc == H ? !H.transfer_held_item_to(B, src) : !B.forceMove(src))
		return FALSE
	pay_deposit(H)
	state = CONTRACT_OPEN
	taker_party = ""
	taker_name = ""
	due = 0
	return TRUE

/// Settles the contract for whoever brings its signed receipt. Returns TRUE on success.
/obj/craft_contract/abroad/proc/settle(mob/living/human/H, obj/item/weapon/paper/freight_receipt/R)
	if (state != CONTRACT_TAKEN || !istype(R) || R.contract_id != contract_id || R.seal_code != seal_code || !H.item_is_in_hands(R))
		return FALSE
	if (!H.transfer_held_item_to(R, get_turf(H)))
		return FALSE
	qdel(R)
	pay_deposit(H)
	log_game("[key_name(H)] handed in the receipt of freight [contract_id] ([deposit_text()]).")
	qdel(src)
	return TRUE

/// Lets the sender keep the deposit of a contract whose time is up. Returns TRUE on success.
/obj/craft_contract/abroad/proc/claim_deposit(mob/living/human/H)
	if (!overdue() || !istype(H) || party_train_party_of(H) != poster_party)
		return FALSE
	pay_deposit(H)
	log_game("[key_name(H)] kept the deposit of freight [contract_id] ([deposit_text()]).")
	qdel(src)
	return TRUE

/// Lets the sender take back a bale nobody has taken. Returns TRUE on success.
/obj/craft_contract/abroad/proc/withdraw(mob/living/human/H)
	if (state != CONTRACT_OPEN || !istype(H) || party_train_party_of(H) != poster_party)
		return FALSE
	var/obj/item/freight_bale/B = bale()
	if (B)
		B.unpack(get_turf(H))
	qdel(src)
	return TRUE

/// Leaves what the contract holds on turf T and ends it.
/obj/craft_contract/abroad/proc/spill(turf/T)
	var/obj/item/freight_bale/B = bale()
	var/obj/item/stack/S = deposit_stack()
	if (T)
		B?.unpack(T)
		S?.forceMove(T)
	qdel(src)

/// Returns the plural name of a coin key.
/proc/freight_coin_name(key)
	switch (key)
		if ("copper_coin")
			return "copper coins"
		if ("silver_coin")
			return "silver coins"
		if ("gold_coin")
			return "gold coins"
	return "coins"

// ---------------------------------------------------------------- the board

/// Returns this board's contracts for other lands, optionally only those in a state or of a party.
/obj/structure/berth/quay/proc/abroad_contracts(with_state = null, party = null)
	. = list()
	for (var/obj/craft_contract/abroad/C in contents)
		if ((isnull(with_state) || C.state == with_state) && (!party || C.poster_party == party))
			. += C

/// Returns the delivered bales waiting here, optionally only those H may collect.
/obj/structure/berth/quay/proc/bales_waiting(mob/living/human/H = null)
	. = list()
	for (var/obj/item/freight_bale/B in contents)
		if (!H || freight_addressed_to(B.address, H) || freight_addressed_to(B.sender, H))
			. += B

/// Returns TRUE when freight for other lands can be handled here at all.
/obj/structure/berth/quay/proc/handles_abroad()
	return length(freight_abroad_lands()) || length(abroad_contracts()) || length(bales_waiting())

/// Returns the board text for freight to other lands.
/obj/structure/berth/quay/proc/abroad_text()
	var/list/lines = list()
	for (var/obj/craft_contract/abroad/C in abroad_contracts())
		lines += C.describe()
	for (var/obj/item/freight_bale/B in bales_waiting())
		lines += "A bale from [B.sender], [B.origin_name], is waiting for [B.address]."
	return lines.len ? jointext(lines, "\n") : "No freight for other lands is on the board."

/// Leaves everything held for other lands on turf T.
/obj/structure/berth/quay/proc/spill_abroad(turf/T)
	for (var/obj/craft_contract/abroad/C in contents)
		C.spill(T)
	if (T)
		for (var/obj/item/freight_bale/B in contents)
			B.forceMove(T)

/// Returns the goods H would send: what a closed crate by the board holds, or the item in H's inactive hand.
/obj/structure/berth/quay/proc/goods_to_send(mob/living/human/H)
	. = list()
	var/obj/item/held = H.get_inactive_hand()
	if (held)
		. += held
		return
	// The crate being pulled, else the nearest one with something in it.
	var/obj/structure/closet/crate/box = null
	for (var/obj/structure/closet/crate/C in range(FREIGHT_BALE_REACH, src))
		if (C.opened || C.locked || C.welded || length(C.freight_id) || !isturf(C.loc) || storey_out_of_reach(C, src) || !(locate(/obj/item) in C.contents))
			continue
		if (H.pulling == C)
			box = C
			break
		if (!box || get_dist(C, src) < get_dist(box, src))
			box = C
	if (box)
		for (var/obj/item/I in box.contents)
			. += I

/// Returns why these goods do not make up a bale, or null.
/proc/freight_bale_refusal(list/goods)
	if (!length(goods))
		return "there is nothing to send"
	var/space = 0
	var/list/refused = list()
	for (var/obj/item/I in goods)
		space += I.w_class
		if (!region_travel_worn_kind(I))
			refused |= I.name
	if (refused.len)
		return "[english_list(refused)] cannot travel between lands"
	if (goods.len > FREIGHT_BALE_ITEMS || space > FREIGHT_BALE_SPACE)
		return "that is more than one person can carry in a bale; split it into several"
	return null

// Seals goods and pay into a bale and offers it. Goods come from H's hand or
// a crate by the board. Returns the contract, or null with freight_refusal set.
/// Posts a bale of goods for address in the land dest. Returns the contract, or null with a refusal set.
/obj/structure/berth/quay/proc/offer_abroad(mob/living/human/H, list/goods, obj/item/pay, dest, address, coin, deposit, days)
	freight_refusal = ""
	var/party = party_train_party_of(H)
	address = trim(copytext("[address]", 1, FREIGHT_ADDRESS_MAX + 1))
	deposit = isnum(deposit) ? round(deposit) : 0
	if (!may_post(party))
		freight_refusal = "this [place_word] does not take contracts from your party"
	else if (length(abroad_contracts()) >= FREIGHT_ABROAD_MAX)
		freight_refusal = "the board is full"
	else if (!(dest in freight_abroad_lands()))
		freight_refusal = "bales cannot be sent to that land"
	else if (!length(freight_address_key(address)))
		freight_refusal = "the bale needs an address"
	else if (deposit < 0 || deposit > FREIGHT_ABROAD_DEPOSIT_MAX || (deposit && !(coin in region_travel_coins)) || !(days in list(3, 7, 14)))
		freight_refusal = "those terms cannot be written down"
	else if (pay && (!istype(pay) || pay.loc != H || !H.item_is_in_hands(pay) || (pay in goods)))
		freight_refusal = "the pay must be in your active hand"
	else if (pay && !region_travel_worn_kind(pay))
		freight_refusal = "[pay] cannot travel between lands"
	else
		freight_refusal = freight_bale_refusal(goods)
	if (freight_refusal)
		return null
	var/obj/item/freight_bale/B = new(src)
	B.contract_id = craft_contract_new_id()
	B.seal_code = md5("freight|[world.realtime]|[rand(1, 1000000000)]|[REF(B)]")
	B.origin_region = freight_abroad_here()
	B.origin_name = "[berth_name()], [safehouse_forward_land_name(B.origin_region)]"
	B.dest_region = dest
	B.dest_name = safehouse_forward_land_name(dest)
	B.address = address
	B.sender = H.real_name
	var/list/from = list()
	if (pay)
		var/obj/item/freight_pay/P = new(B)
		if (!H.transfer_held_item_to(pay, P))
			freight_refusal = "you cannot let go of [pay]"
	if (!freight_refusal)
		for (var/obj/item/I in goods)
			var/atom/was = I.loc
			if (was == H ? !H.transfer_held_item_to(I, B) : !I.forceMove(B))
				freight_refusal = "you cannot let go of [I]"
				break
			from[I] = was
	// The whole bale must cross, not only each thing in it.
	if (!freight_refusal && !region_travel_generic_kind(B))
		freight_refusal = "that is too much for one bale; split it into several"
	if (freight_refusal)
		for (var/obj/item/I in from)
			var/atom/was = from[I]
			I.forceMove(was == H ? get_turf(H) : was)
			if (was == H)
				H.put_in_hands(I)
		B.release_pay(H, get_turf(H))
		qdel(B)
		return null
	var/obj/craft_contract/abroad/C = new(src)
	C.contract_id = B.contract_id
	C.seal_code = B.seal_code
	C.dest_region = dest
	C.dest_name = B.dest_name
	C.address = address
	C.poster_party = party
	C.poster_name = H.real_name
	C.pay_named = B.pay_text()
	C.coin = deposit ? coin : ""
	C.deposit = deposit
	C.days = days
	B.forceMove(C)
	log_game("[key_name(H)] offered freight [C.contract_id] at [x],[y],[z] for [address] in [dest] (pay [C.pay_named], deposit [C.deposit_text()]).")
	return C

/// Returns the sealed bales H could hand in: the one in hand and any lying by the board.
/obj/structure/berth/quay/proc/bales_at_hand(mob/living/human/H)
	. = list()
	for (var/obj/item/freight_bale/held in list(H.get_active_hand(), H.get_inactive_hand()))
		if (!held.delivered)
			. += held
	for (var/obj/item/freight_bale/B in range(FREIGHT_BALE_REACH, src))
		if (!B.delivered && isturf(B.loc) && !storey_out_of_reach(B, src))
			. += B

/// Takes in one sealed bale from H, whether it has arrived or is being brought back. Returns TRUE on success.
/obj/structure/berth/quay/proc/hand_in_bale(mob/living/human/H, obj/item/freight_bale/B)
	freight_refusal = ""
	if (!istype(B) || QDELETED(B) || B.delivered || !(B in bales_at_hand(H)))
		freight_refusal = "the bale is not here"
		return FALSE
	var/here = freight_abroad_here()
	if (B.origin_region == here)
		for (var/obj/craft_contract/abroad/C in abroad_contracts(CONTRACT_TAKEN))
			if (C.bring_back(H, B))
				return TRUE
	if (B.dest_region != here)
		freight_refusal = "that bale is bound for [B.dest_name]"
		return FALSE
	if (length(bales_waiting()) >= FREIGHT_ABROAD_WAITING_MAX)
		freight_refusal = "there is no room for another bale until some are collected"
		return FALSE
	if (B.loc == H ? !H.transfer_held_item_to(B, src) : !B.forceMove(src))
		freight_refusal = "you cannot let go of the bale"
		return FALSE
	B.deliver(H, capitalize(berth_name()))
	return TRUE

/// Settles the receipt H holds with the contract it belongs to. Returns TRUE on success.
/obj/structure/berth/quay/proc/hand_in_receipt(mob/living/human/H)
	freight_refusal = "hold the signed receipt in your hand"
	for (var/obj/item/weapon/paper/freight_receipt/R in list(H.get_active_hand(), H.get_inactive_hand()))
		for (var/obj/craft_contract/abroad/C in abroad_contracts(CONTRACT_TAKEN))
			if (C.settle(H, R))
				return TRUE
		freight_refusal = "that receipt settles nothing here. It is for [R.origin_name]"
	return FALSE

// ---------------------------------------------------------------- the menu

/// Asks for the terms of a bale and offers it.
/obj/structure/berth/quay/proc/offer_abroad_menu(datum/freight_board_menu/menu)
	var/mob/living/human/H = menu.user
	var/list/goods = goods_to_send(H)
	var/why = freight_bale_refusal(goods)
	if (why)
		to_chat(H, SPAN_WARNING("You can't send that: [why]. Hold the goods in your other hand, or stand a closed crate of them within [FREIGHT_BALE_REACH] tiles."))
		return
	var/obj/item/pay = H.get_active_hand()
	var/obj/item/stack/pay_stack = pay
	var/pay_amount = istype(pay_stack) ? pay_stack.amount : null
	var/list/rows = list()
	for (var/land in freight_abroad_lands())
		rows += list(picker_option(safehouse_forward_land_name(land), "", src, value = land))
	var/dest = pick_option(H, "Send [goods.len] item\s to which land? The pay is [pay ? "[pay], from your active hand" : "nothing: hold it in your active hand to offer some"].", "Freight for other lands", rows)
	if (!dest || !menu.current())
		return
	var/address = player_input(H, "Who is it for? Write the person's name, or their faction's.", "Freight for other lands", "", "text", null, TRUE)
	if (!istext(address) || !length(trim(address)) || !menu.current())
		return
	address = sanitize(copytext(address, 1, FREIGHT_ADDRESS_MAX + 1))
	rows = list(picker_option("No deposit", "", src, value = "none"))
	for (var/key in region_travel_coins)
		rows += list(picker_option(capitalize(freight_coin_name(key)), "", region_travel_coins[key], value = key))
	var/coin = pick_option(H, "What must the haulier leave here as a deposit? You keep it if no signed receipt comes back in time.", "Freight for other lands", rows)
	if (!coin || !menu.current())
		return
	var/deposit = 0
	if (coin != "none")
		deposit = player_input(H, "How many [freight_coin_name(coin)]? (1 to [FREIGHT_ABROAD_DEPOSIT_MAX])", "Freight for other lands", 20, "num", null, TRUE)
		if (!isnum(deposit) || deposit < 1 || !menu.current())
			return
	rows = list()
	for (var/count in list(3, 7, 14))
		rows += list(picker_option("[count] real days", "", src, value = count))
	var/days = pick_option(H, "How long may it take for the receipt to come back?", "Freight for other lands", rows)
	if (!days || !menu.current())
		return
	// The dialogs slept: the same goods and pay must still be there.
	var/list/now = goods_to_send(H)
	if (now.len != goods.len || length(now & goods) != goods.len || H.get_active_hand() != pay || (istype(pay_stack) && pay_stack.amount != pay_amount))
		to_chat(H, SPAN_WARNING("The goods or the pay have changed. Open the board again."))
		return
	var/obj/craft_contract/abroad/C = offer_abroad(H, goods, pay, dest, address, coin, deposit, days)
	if (!C)
		to_chat(H, SPAN_WARNING("The bale is not sent: [freight_refusal]."))
		return
	visible_message(SPAN_NOTICE("[H] has a bale for [C.dest_name] sealed at the [post_word]."))

/// Picks one of this board's contracts for other lands that is still as shown.
/obj/structure/berth/quay/proc/pick_abroad(datum/freight_board_menu/menu, message, list/choices)
	var/list/rows = list()
	var/list/states = list()
	for (var/obj/craft_contract/abroad/C in choices)
		states[C] = C.state
		rows += list(picker_option("[rows.len + 1]. [C.describe()]", "", /obj/item/freight_bale, value = C))
	var/obj/craft_contract/abroad/C = pick_option(menu.user, message, "Freight for other lands", rows)
	if (!C || QDELETED(C) || !menu.current() || C.loc != src || C.state != states[C])
		return null
	return C

/// Picks one of the listed bales, or the only one.
/obj/structure/berth/quay/proc/pick_bale(datum/freight_board_menu/menu, message, list/bales)
	if (bales.len == 1)
		return bales[1]
	var/list/rows = list()
	for (var/obj/item/freight_bale/B in bales)
		rows += list(picker_option("[rows.len + 1]. For [B.address], [B.dest_name], from [B.sender]", "", B, value = B))
	var/obj/item/freight_bale/B = pick_option(menu.user, message, "Freight for other lands", rows)
	return (B && !QDELETED(B) && menu.current()) ? B : null

/// Opens the board for freight to and from other lands.
/obj/structure/berth/quay/proc/abroad_menu(datum/freight_board_menu/menu)
	if (menu.board != src || !menu.current())
		return
	var/mob/living/human/H = menu.user
	var/party = menu.party
	var/list/overdue = list()
	for (var/obj/craft_contract/abroad/C in abroad_contracts(CONTRACT_TAKEN, party))
		if (party && C.overdue())
			overdue += C
	var/list/rows = list()
	if (may_post(party) && length(freight_abroad_lands()))
		rows += list(picker_option("Send goods", "", /obj/structure/closet/crate, value = "send"))
	if (length(abroad_contracts(CONTRACT_OPEN)))
		rows += list(picker_option("Take a bale", "", /obj/item/freight_bale, value = "take"))
	rows += list(picker_option("Hand in a bale", "", /obj/item/freight_bale, value = "deliver"))
	if (length(abroad_contracts(CONTRACT_TAKEN)))
		rows += list(picker_option("Hand in a receipt", "", /obj/item/weapon/paper, value = "receipt"))
	if (length(bales_waiting(H)))
		rows += list(picker_option("Collect a bale", "", /obj/item/freight_bale, value = "collect"))
	if (length(abroad_contracts(CONTRACT_OPEN)) && map.can_manage_stockpiles(H, H.civilization))
		rows += list(picker_option("Ask a member to carry one", "Members who work while their players are away, and whose players let them travel.", /obj/item/weapon/paper, value = "order"))
	if (party && length(abroad_contracts(CONTRACT_OPEN, party)))
		rows += list(picker_option("Withdraw a bale", "", src, value = "withdraw"))
	if (overdue.len)
		rows += list(picker_option("Keep an overdue deposit", "", src, value = "claim"))
	var/action = pick_option(H, abroad_text(), "Freight for other lands", rows)
	if (!action || !menu.current())
		return
	switch (action)
		if ("send")
			offer_abroad_menu(menu)
		if ("take")
			var/obj/craft_contract/abroad/C = pick_abroad(menu, "Take which bale? Hold its deposit in your active hand. The pay is sealed inside and is yours when you hand the bale over whole. Bring or send the signed receipt back here for the deposit.", abroad_contracts(CONTRACT_OPEN))
			if (!C)
				return
			if (!C.take(H))
				to_chat(H, SPAN_WARNING("You cannot take it: [C.last_refusal]."))
				return
			log_game("[key_name(H)] took freight [C.contract_id] at [x],[y],[z] for [C.address] in [C.dest_region] (deposit [C.deposit_text()]).")
			visible_message(SPAN_NOTICE("[H] takes a bale for [C.dest_name]."))
		if ("deliver")
			var/list/bales = bales_at_hand(H)
			if (!bales.len)
				to_chat(H, SPAN_WARNING("Hold a sealed bale, or set it down within [FREIGHT_BALE_REACH] tiles of the [post_word]."))
				return
			var/obj/item/freight_bale/B = pick_bale(menu, "Hand in which bale?", bales)
			if (!B)
				return
			if (!hand_in_bale(H, B))
				to_chat(H, SPAN_WARNING("The bale is not taken in: [freight_refusal]."))
				return
			visible_message(SPAN_NOTICE("[H] hands in a bale at the [post_word]."))
		if ("receipt")
			if (hand_in_receipt(H))
				visible_message(SPAN_NOTICE("[H] hands in a signed receipt at the [post_word]."))
			else
				to_chat(H, SPAN_WARNING("Nothing is settled: [freight_refusal]."))
		if ("collect")
			var/obj/item/freight_bale/B = pick_bale(menu, "Collect which bale?", bales_waiting(H))
			if (!B || B.loc != src || !(B in bales_waiting(H)))
				return
			B.forceMove(get_turf(H))
			H.put_in_hands(B)
			log_game("[key_name(H)] collected freight [B.contract_id] from [B.origin_region] at [x],[y],[z].")
			visible_message(SPAN_NOTICE("[H] collects a bale from the [post_word]."))
		if ("order")
			var/obj/craft_contract/abroad/C = pick_abroad(menu, "Ask members of [H.civilization] to carry which bale? One of them takes it by day while their player is away. They must have the deposit on them, if there is one. Pick a bale you asked about before to call it off.", abroad_contracts(CONTRACT_OPEN))
			if (!C)
				return
			var/how = null
			if (C.ordered_by != H.civilization)
				var/list/ways = list(
					picker_option("On foot", "One member carries this bale.", /obj/item/freight_bale, value = "foot"),
					picker_option("By truck", "One member drives one of your faction's trucks, and takes up to [AWAY_HAUL_BALES] bales you want driven to that land. The truck can be damaged or lost on the way.", /obj/item/vehicle_key, value = "truck"))
				if (takes_ships)
					ways += list(picker_option("By ship", "One member sails the ship built for your faction that lies at this post, and takes up to [AWAY_HAUL_BALES] bales you want shipped to that land. The ship can be damaged or lost on the way.", /obj/structure/hull_tiller, value = "ship"))
				if (away_faction_plane(H.civilization))
					ways += list(picker_option("By plane", "One member flies a plane built for your faction to a runway in that land, and takes up to [AWAY_HAUL_BALES] bales you want flown there. The plane can be damaged or lost on the way.", /obj/item/vehicleparts/wheel/modular/aircraft, value = "plane"))
				how = pick_option(H, "How should they carry the bale for [C.address]?", "Freight for other lands", ways)
				if (!how || QDELETED(C) || C.loc != src || !menu.current())
					return
			if (!order_abroad(H, C, how == "truck", how == "ship", how == "plane"))
				to_chat(H, SPAN_WARNING("They were not asked: [freight_refusal]."))
			else
				to_chat(H, C.ordered_by ? SPAN_NOTICE("Members of [C.ordered_by] who may travel are asked to carry the bale for [C.address][C.way_text()].") : SPAN_NOTICE("Nobody is asked to carry the bale for [C.address] any more."))
		if ("withdraw")
			var/obj/craft_contract/abroad/C = pick_abroad(menu, "Withdraw which bale? The goods and the pay come back to you.", abroad_contracts(CONTRACT_OPEN, party))
			if (C && C.withdraw(H))
				to_chat(H, SPAN_NOTICE("You take the bale back and unpack it."))
		if ("claim")
			var/obj/craft_contract/abroad/C = pick_abroad(menu, "Keep which deposit? A receipt that comes later gets nothing.", overdue)
			if (C && C.claim_deposit(H))
				to_chat(H, SPAN_NOTICE("The [place_word] hands you what was left as the deposit."))

#undef FREIGHT_BALE_SPACE
#undef FREIGHT_BALE_ITEMS
#undef FREIGHT_BALE_REACH
#undef FREIGHT_ABROAD_MAX
#undef FREIGHT_ABROAD_WAITING_MAX
#undef FREIGHT_ABROAD_DEPOSIT_MAX
#undef FREIGHT_ABROAD_DAY
#undef FREIGHT_ADDRESS_MAX
