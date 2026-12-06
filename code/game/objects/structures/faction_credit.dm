// Credit before coin (docs/faction-credit.md). A faction's work board can
// pay in credit when the town has no coin, the way pre-coin towns kept
// accounts on split tally sticks.
//
// - Cutting: a work order that pays in credit cuts a notched stick on
//   delivery and splits it. The deliverer gets the stock (a bearer item: it can
//   be traded, given or stolen). The board's credit book keeps the foil.
// - Worth: one credit is a promise of one silver's worth, the treasury's
//   scale, so a faction that strikes coin later can honour it in coin.
// - Honouring: only the issuing faction's board honours its sticks. Officers
//   set a credit price for each good the board holds; anyone at the board can
//   hand in a stick for goods at those prices and gets a new stick for any
//   change. A stock pays only while its foil is in the book, and redeeming
//   removes the foil, so a stick pays once and a copy pays nothing.
// - Trust: the board shows the credits outstanding beside the goods it holds.
//   Nothing caps what a faction promises; players can see when it over-promises.
//
// Nothing here creates goods or coin. A credit is a debt between players.
// Sticks, foils and prices save with the world like work orders.

#define CREDIT_TALLY_MAX 5000 // credits on one stick
#define CREDIT_PRICE_MAX 500 // credits per unit of a good
#define CREDIT_FOILS_MAX 500 // foils one book keeps

/obj/structure/noticeboard
	var/credit_serial = 0
	var/list/credit_foils = null // tally id -> credits still owed on it
	var/list/credit_prices = null // commodity -> credits per unit, set by officers

/obj/item/tally_stick
	name = "tally stick"
	desc = "A notched stick, split down its length. Its other half is kept in a faction's credit book."
	icon = 'icons/obj/old_weapons.dmi'
	icon_state = "debranched_stick"
	item_state = "debranched_stick"
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE
	var/tally_id = ""
	var/issuer = ""
	var/credits = 0

/obj/item/tally_stick/proc/tally_update()
	name = issuer ? "[issuer] tally stick ([credits] credit[credits == 1 ? "" : "s"])" : initial(name)
	desc = issuer ? "A notched stick, split down its length: [credits] credit[credits == 1 ? "" : "s"] owed by [issuer]. Only [issuer]'s work board honours it, and only while it keeps the other half." : initial(desc)

/obj/item/tally_stick/after_load()
	..()
	tally_update()

/// Returns TRUE when a work order pays in credit (tally sticks) rather than coin.
/proc/faction_work_pays_credit(denomination)
	return denomination == "credit"

/// Returns the credits the board's faction still owes on its sticks.
/obj/structure/noticeboard/proc/credit_outstanding()
	var/total = 0
	for (var/id in credit_foils)
		var/owed = credit_foils[id]
		if (isnum(owed) && owed > 0)
			total += owed
	return total

/// Returns TRUE when the credit book has no room for another foil.
/obj/structure/noticeboard/proc/credit_book_full()
	return length(credit_foils) >= CREDIT_FOILS_MAX

/// Cuts a stick for `credits` and puts its stock in H's hands or at their feet. Returns the stock, or null.
/obj/structure/noticeboard/proc/credit_cut(mob/living/human/H, credits, reason)
	if (!work_order_faction || !isnum(credits) || credits < 1 || credits != round(credits) || credits > CREDIT_TALLY_MAX)
		return null
	if (credit_book_full())
		return null
	LAZYINITLIST(credit_foils)
	var/obj/item/tally_stick/T = new(get_turf(H) || get_turf(src))
	// The time keeps ids apart across a replaced board, whose serial starts again.
	T.tally_id = "[work_order_faction]-[num2text(world.realtime, 20)]-[++credit_serial]-[rand(1000, 9999)]"
	T.issuer = work_order_faction
	T.credits = credits
	T.tally_update()
	credit_foils[T.tally_id] = credits
	if (istype(H))
		H.put_in_hands(T)
	map.treasury_log(work_order_faction, "Cut tally [credit_serial] for [credits] credit[credits == 1 ? "" : "s"]: [reason]")
	return T

/// Returns null when stick T is good at this board, else why it is not.
/obj/structure/noticeboard/proc/credit_refusal(obj/item/tally_stick/T)
	if (!istype(T) || QDELETED(T))
		return "Hold a tally stick."
	// The foil decides, not the name cut on the stick: a faction that renames
	// itself still owes on the sticks it cut before.
	if (work_order_faction && credit_foils && credit_foils[T.tally_id] == T.credits)
		return null
	if (!work_order_faction || T.issuer != work_order_faction)
		return "Only [T.issuer || "its issuer"]'s work board honours that stick."
	return "Its other half is not in this board's credit book. The stick is worth nothing here."

/// Returns the goods this board deals in for credit, id -> label: the work-order
/// goods, plus research goods it has an open order for or a price on.
/obj/structure/noticeboard/proc/credit_goods_list()
	var/list/goods = faction_work_commodities()
	var/list/ids = list()
	for (var/obj/item/faction_work_order/O in contents)
		ids |= O.commodity
	for (var/id in credit_prices)
		ids |= id
	for (var/id in ids)
		if (goods[id])
			continue
		var/datum/research_work_good/good = faction_research_order_good(id)
		if (good)
			goods[id] = good.label
	return goods

/// Returns the units of `commodity` the board holds in its deliveries.
/obj/structure/noticeboard/proc/credit_goods_held(commodity)
	var/total = 0
	for (var/obj/item/faction_work_delivery/D in contents)
		for (var/obj/item/I in D)
			total += faction_work_item_units(I, commodity)
	return total

/// Officers set the credit price of one unit of a good; 0 stops selling it. Returns TRUE on success.
/obj/structure/noticeboard/proc/credit_set_price(mob/living/human/H, commodity, price)
	if (persistence_admission_blocked() || !work_orders_officer(H) || !istext(commodity) || (!(commodity in faction_work_commodities()) && !faction_research_order_good(commodity)))
		return FALSE
	if (!isnum(price) || price != round(price) || price < 0 || price > CREDIT_PRICE_MAX)
		return FALSE
	LAZYINITLIST(credit_prices)
	if (price)
		credit_prices[commodity] = price
	else
		credit_prices -= commodity
	map.treasury_log(work_order_faction, "[H.real_name] [price ? "priced [commodity] at [price] credit[price == 1 ? "" : "s"] a unit" : "stopped selling [commodity] for credit"].")
	return TRUE

/// Hands H `count` units of `commodity` from the deliveries. Returns the units given.
/obj/structure/noticeboard/proc/credit_give_goods(mob/living/human/H, commodity, count)
	var/given = 0
	var/turf/pickup = get_turf(H)
	for (var/obj/item/faction_work_delivery/D in contents.Copy())
		if (given >= count)
			break
		for (var/obj/item/I in D.contents.Copy())
			var/units = faction_work_item_units(I, commodity)
			if (units < 1 || given >= count)
				continue
			var/want = count - given
			var/obj/item/out = I
			if (units > want && istype(I, /obj/item/weapon/paper_bundle))
				// Blank sheets come off a delivered bundle one at a time.
				var/obj/item/weapon/paper_bundle/bundle = I
				for (var/obj/item/weapon/paper/sheet in bundle_blank_sheets(bundle))
					if (given >= count || !bundle_unclip_sheet(bundle, sheet))
						break
					sheet.forceMove(pickup)
					H.put_in_hands(sheet)
					given++
				continue
			if (units > want)
				var/obj/item/stack/S = I
				if (!istype(S))
					continue // a vessel travels whole
				out = S.split(want)
				if (!out)
					continue
				S.update_icon()
				units = want
			out.forceMove(pickup)
			H.put_in_hands(out)
			given += units
		if (!D.contents.len)
			qdel(D)
	return given

/// H hands in stick T for `count` units of `commodity`. Returns the units given, or 0.
/obj/structure/noticeboard/proc/credit_redeem(mob/living/human/H, obj/item/tally_stick/T, commodity, count)
	if (work_order_busy || persistence_admission_blocked() || !work_orders_local(H) || T?.loc != H || !H.item_is_in_hands(T) || credit_refusal(T))
		return 0
	var/price = credit_prices ? credit_prices[commodity] : 0
	if (!isnum(price) || price < 1 || !isnum(count) || count != round(count) || count < 1)
		return 0
	var/cost = price * count
	if (cost > T.credits || credit_goods_held(commodity) < count)
		return 0
	work_order_busy = TRUE
	var/change = T.credits - cost
	// Strike the foil first: whatever happens next, this stick never pays twice.
	credit_foils -= T.tally_id
	qdel(T)
	var/given = credit_give_goods(H, commodity, count)
	var/refund = (count - given) * price // goods that would not move are owed back
	if (change + refund > 0)
		credit_cut(H, change + refund, "change for [H.real_name]")
	work_order_busy = FALSE
	map.treasury_log(work_order_faction, "[H.real_name] redeemed [given * price] credit[given * price == 1 ? "" : "s"] for [given] [commodity].")
	return given

#undef CREDIT_TALLY_MAX
#undef CREDIT_PRICE_MAX
#undef CREDIT_FOILS_MAX
