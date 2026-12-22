// The exchange board (docs/bank-exchange.md): a page on a network terminal
// that gathers the posted rates of every bank on the same network, what the
// money there really traded for, and offers between banks.
//
// A bank is on the network when a powered terminal stands within two tiles of
// its counter. Its page is only as wide as its cables: nothing here reaches a
// bank that nobody wired up. The market rate is the average of recent trades,
// weighted by size; with no trades there is none. Offers are notices. Banks
// settle them by moving the coin or notes themselves.
//
// Saved with the counter: `exchange_trades` and `exchange_offers`.

#define BOARD_TRADES_MAX 100     // kept by each bank
#define BOARD_TRADE_DAYS 14      // how far back the chart goes
#define BOARD_MARKET_DAYS 3      // trades that count towards the market rate
#define BOARD_OFFERS_MAX 5       // for each bank
#define BOARD_OFFER_UNITS_MAX 1000000

/obj/structure/closet/crate/bank_counter
	var/list/exchange_trades = list() // list(money key, silver for 100, silver worth, day)
	var/list/exchange_offers = list() // list(key given, amount, key wanted, amount)

// ---- What a bank keeps ----

/// Notes that the bank traded the money under key at rate, for a silver worth.
/obj/structure/closet/crate/bank_counter/proc/note_trade(key, rate, worth)
	exchange_trades += list(list(key, rate, worth, bank_today()))
	if (exchange_trades.len > BOARD_TRADES_MAX)
		exchange_trades.Cut(1, exchange_trades.len - BOARD_TRADES_MAX + 1)

/// Drops saved trades and offers that no longer make sense.
/obj/structure/closet/crate/bank_counter/proc/clean_board()
	var/list/saved = islist(exchange_trades) ? exchange_trades : list()
	exchange_trades = list()
	for (var/list/trade in saved)
		if (trade.len >= 4 && istext(trade[1]) && isnum(trade[2]) && isnum(trade[3]) && isnum(trade[4]) && trade[2] > 0 && trade[3] > 0)
			exchange_trades += list(trade)
	saved = islist(exchange_offers) ? exchange_offers : list()
	exchange_offers = list()
	for (var/list/offer in saved)
		if (offer.len >= 4)
			post_offer(offer[1], offer[2], offer[3], offer[4])

/// Posts an offer to give one money for another. Returns FALSE when it is refused.
/obj/structure/closet/crate/bank_counter/proc/post_offer(give_key, give, want_key, want)
	if (!istext(give_key) || !istext(want_key) || give_key == want_key || !isnum(give) || !isnum(want) || exchange_offers.len >= BOARD_OFFERS_MAX)
		return FALSE
	give = round(give)
	want = round(want)
	if (give < 1 || want < 1 || give > BOARD_OFFER_UNITS_MAX || want > BOARD_OFFER_UNITS_MAX)
		return FALSE
	exchange_offers += list(list(give_key, give, want_key, want))
	return TRUE

/// Takes down the first offer written as mark. Returns FALSE when the bank has none.
/obj/structure/closet/crate/bank_counter/proc/remove_offer(mark)
	for (var/i = 1 to exchange_offers.len)
		if (offer_mark(exchange_offers[i]) == mark)
			exchange_offers.Cut(i, i + 1)
			return TRUE
	return FALSE

/// Returns an offer's terms as one text. Another open page may show the list as it was, so buttons name the offer and not its place.
/proc/offer_mark(list/offer)
	return "[offer[1]]|[num2text(offer[2], 7)]|[offer[3]]|[num2text(offer[4], 7)]"

// ---- The network ----

/// Returns this terminal and every other powered terminal it can reach.
/obj/structure/telecom/terminal/proc/linked_terminals()
	var/list/linked = list()
	if (!operational())
		return linked
	linked += src
	for (var/obj/structure/telecom/terminal/T in civ_telecom_devices)
		if (T != src && !istype(T, /obj/structure/telecom/terminal/data_lan) && T.operational() && civ_network_connected(T))
			linked += T
	return linked

/obj/structure/telecom/terminal/data_lan/linked_terminals()
	var/list/linked = list()
	var/list/component = operational() ? civ_data_lan_component(data_endpoint()) : null
	if (!component)
		return linked
	for (var/obj/structure/telecom/terminal/data_lan/T in civ_telecom_devices)
		var/obj/structure/data_lan_cable/C = T.data_endpoint()
		if (C && component[C] && T.operational())
			linked += T
	return linked

/// Returns the kept bank counters within two tiles of this terminal.
/obj/structure/telecom/terminal/proc/terminal_banks()
	var/list/banks = list()
	for (var/obj/structure/closet/crate/bank_counter/B in range(2, src))
		if (length(B.owner_account) && !storey_out_of_reach(src, B))
			banks += B
	return banks

/// Returns every bank on this terminal's network.
/obj/structure/telecom/terminal/proc/board_banks()
	var/list/banks = list()
	for (var/obj/structure/telecom/terminal/T in linked_terminals())
		banks |= T.terminal_banks()
	return banks

// ---- Sums ----

/// Returns the average silver for 100 the money under key traded at over the last days, weighted by size, or null.
/proc/board_market_rate(list/banks, key, days = BOARD_MARKET_DAYS)
	var/silver = 0
	var/total = 0
	var/since = bank_today() - days
	for (var/obj/structure/closet/crate/bank_counter/B in banks)
		for (var/list/trade in B.exchange_trades)
			if (trade[1] == key && trade[4] >= since)
				silver += trade[3]
				total += trade[2] * trade[3]
	return silver > 0 ? round(total / silver, 0.1) : null

// One figure a day, oldest first. A day without trades repeats the last one,
// and days before the first trade are left out.
/// Returns the daily market rates of the money under key.
/proc/board_history(list/banks, key)
	var/list/silver = new /list(BOARD_TRADE_DAYS)
	var/list/total = new /list(BOARD_TRADE_DAYS)
	var/today = bank_today()
	for (var/obj/structure/closet/crate/bank_counter/B in banks)
		for (var/list/trade in B.exchange_trades)
			var/slot = BOARD_TRADE_DAYS - round(max(0, today - trade[4]))
			if (trade[1] == key && slot >= 1)
				silver[slot] += trade[3]
				total[slot] += trade[2] * trade[3]
	var/list/points = list()
	for (var/slot = 1 to BOARD_TRADE_DAYS)
		if (silver[slot] > 0)
			points += round(total[slot] / silver[slot], 0.1)
		else if (points.len)
			points += points[points.len]
	return points

/// Returns the best posted rate for key among banks as list(rate, bank), or null. side is "buy" or "sell".
/proc/board_best(list/banks, key, side)
	var/list/best = null
	for (var/obj/structure/closet/crate/bank_counter/B in banks)
		var/rate = B.exchange_rate(key, side)
		if (rate > 0 && (!best || (side == "buy" ? rate > best[1] : rate < best[1])))
			best = list(rate, B)
	return best

/// Returns every money posted, traded or offered at these banks.
/proc/board_keys(list/banks)
	var/list/keys = list()
	for (var/obj/structure/closet/crate/bank_counter/B in banks)
		for (var/key in B.exchange)
			keys |= key
		for (var/list/trade in B.exchange_trades)
			keys |= trade[1]
	return keys

// ---- The page ----

/obj/structure/telecom/terminal
	var/tmp/board_key = "" // the money whose chart is on screen
	var/tmp/board_message = ""

/// Returns TRUE when H can use this terminal's exchange board.
/obj/structure/telecom/terminal/proc/board_ready(mob/living/human/H)
	return istype(H) && H.stat == CONSCIOUS && H.can_use_hands() && H.z == z && within_reach(H, src) && operational()

/// Returns the bank beside this terminal that H keeps, or null.
/obj/structure/telecom/terminal/proc/board_own_bank(mob/living/human/H)
	for (var/obj/structure/closet/crate/bank_counter/B in terminal_banks())
		if (B.is_keeper(H))
			return B
	return null

/// Opens the exchange board for H.
/obj/structure/telecom/terminal/proc/open_board(mob/living/human/H)
	if (!operational())
		to_chat(H, SPAN_WARNING("\The [src] has no power."))
		return
	board_message = ""
	ui_interact(H)

/// Returns the panel sections of the exchange board as H sees them.
/obj/structure/telecom/terminal/proc/board_sections(mob/living/human/H)
	. = list()
	var/list/banks = board_banks()
	if (length(board_message))
		. += list(panel_section(null, list(board_message)))
	var/list/rows = list()
	var/list/items = list()
	var/list/keys = board_keys(banks)
	for (var/key in keys)
		var/list/buy = board_best(banks, key, "buy")
		var/list/sell = board_best(banks, key, "sell")
		var/obj/structure/closet/crate/bank_counter/buyer = buy ? buy[2] : null
		var/obj/structure/closet/crate/bank_counter/seller = sell ? sell[2] : null
		var/market = board_market_rate(banks, key)
		rows += list(list(exchange_label(key), isnull(market) ? "No trades" : market, buy ? "[buy[1]] at [buyer.bank_title()]" : "-", sell ? "[sell[1]] at [seller.bank_title()]" : "-"))
		items += list(panel_button(exchange_label(key), "chart", key, selected = key == board_key))
	. += list(panel_section("Rates", list("Silver for 100 notes, or for coin of 100 silver in weight. The market rate is the average of the last [BOARD_MARKET_DAYS] days' trades, weighted by size."),
		table = panel_table(list("Currency", "Market rate", "Best bank to sell to", "Best bank to buy from"), rows), empty = "No bank on this network posts exchange rates.", buttons = list(panel_button("Refresh", "refresh"))))
	if (items.len)
		. += list(panel_section("Past trades", list("Pick a currency to chart."), buttons = items))
	if (board_key in keys)
		var/list/points = board_history(banks, board_key)
		if (points.len)
			var/low = points[1]
			var/high = points[1]
			for (var/point in points)
				low = min(low, point)
				high = max(high, point)
			var/list/drawn = list()
			for (var/point in points) // the chart starts at zero, so draw the range and name its ends
				drawn += high > low ? round(6 + 94 * (point - low) / (high - low), 0.1) : 50
			if (drawn.len == 1)
				drawn += drawn[1]
			. += list(panel_section(null, chart = panel_chart(list(panel_series("[exchange_label(board_key)]: low [low], high [high]", points[points.len] >= points[1] ? "good" : "warn", drawn)), drawn.len, "", points.len > 1 ? "[points.len - 1] day[points.len == 2 ? "" : "s"] ago" : "", "Today")))
		else
			. += list(panel_section(null, list("[exchange_label(board_key)] has not traded in the last [BOARD_TRADE_DAYS] days.")))
	var/obj/structure/closet/crate/bank_counter/own = board_own_bank(H)
	var/list/offers = list()
	for (var/obj/structure/closet/crate/bank_counter/B in banks)
		for (var/list/offer in B.exchange_offers)
			offers += list(panel_item("[capitalize(B.bank_title())] gives [exchange_amount_text(offer[1], offer[2])]", "Wants [exchange_amount_text(offer[3], offer[4])]. Kept by [B.owner_name].", B == own ? list(panel_button("Take down", "takedown", offer_mark(offer))) : null))
	. += list(panel_section("Offers between banks", list("To take an offer, bring or send the money to that bank."), items = offers, empty = "No offers."))
	if (own && own.exchange.len > 1)
		var/list/options = list()
		for (var/key in own.exchange)
			options += list(panel_option(key, exchange_label(key)))
		. += list(panel_section("Post an offer from [own.bank_title()]", list("Notes are counted one by one, and coin by its weight in silver."), forms = list(panel_form("", "offer", 1, list(
			panel_field("give", "Give", ""), panel_field("give_key", "of", options[1]["id"], "choice", options), panel_field("want", "for", ""), panel_field("want_key", "of", options[2]["id"], "choice", options)), "Post"))))

/obj/structure/telecom/terminal/ui_actions(ui_key)
	return list("chart", "refresh", "offer", "takedown")

/obj/structure/telecom/terminal/ui_action_fields(ui_key, action)
	if (action == "offer")
		return list("give", "give_key", "want", "want_key")
	return ..()

/obj/structure/telecom/terminal/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (!board_ready(user))
		ui?.close()
		return
	open_panel(user, "Exchange board", 620, 700, board_sections(user), ui = ui, force_open = force_open)

/obj/structure/telecom/terminal/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!board_ready(user))
		return TRUE
	board_message = ""
	if ((action in list("offer", "takedown")) && (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required))
		board_message = "Offers can't be changed while the world is being saved or loaded."
		return TRUE
	switch (action)
		if ("chart")
			var/key = "[params["value"]]"
			if (key in board_keys(board_banks()))
				board_key = key
		if ("offer")
			var/obj/structure/closet/crate/bank_counter/own = board_own_bank(user)
			var/give_key = "[params["give_key"]]"
			var/want_key = "[params["want_key"]]"
			if (!own || !(give_key in own.exchange) || !(want_key in own.exchange))
				return TRUE
			if (own.exchange_offers.len >= BOARD_OFFERS_MAX)
				board_message = "A bank can post [BOARD_OFFERS_MAX] offers. Take one down first."
			else if (!own.post_offer(give_key, text2num("[params["give"]]"), want_key, text2num("[params["want"]]")))
				board_message = "Pick two different currencies and enter whole amounts."
		if ("takedown")
			var/obj/structure/closet/crate/bank_counter/own = board_own_bank(user)
			if (own && !own.remove_offer("[params["value"]]"))
				board_message = "That offer is already gone."
	return TRUE

#undef BOARD_TRADES_MAX
#undef BOARD_TRADE_DAYS
#undef BOARD_MARKET_DAYS
#undef BOARD_OFFERS_MAX
#undef BOARD_OFFER_UNITS_MAX
