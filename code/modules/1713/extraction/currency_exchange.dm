// The currency exchange in the safe house: live prices, a week of history and a
// quote that holds for two minutes, whatever the market does meanwhile. It also
// moves money between the cash box and notes or coins to carry into a raid.
// Rates: code/modules/1713/exchange_rates.dm. Tests: tests/extraction/traders_probe.dm.

#define EXTRACTION_EXCHANGE_FEE_BPS 500
#define EXTRACTION_EXCHANGE_DAILY 5000 // euros of value for one account in one day
#define EXTRACTION_EXCHANGE_QUOTE_LIFETIME 1200
#define EXTRACTION_BOX_MAX 10000000 // of each currency; matches extraction_money_valid()

/datum/extraction_session
	var/tmp/exchange_quote // a quote list, or text saying why there is none

/// Returns the euros of value session S may still change today.
/obj/map_metadata/extraction_survival/proc/exchange_left(datum/extraction_session/S)
	var/list/used = S.profile["exchange"]
	return EXTRACTION_EXCHANGE_DAILY - (islist(used) && used["day"] == exchange_rate_today() ? used["used"] : 0)

// amount is in counted units: whole money, or millionths of a Bitcoin.
/// Works out what changing amount of one currency into another gives H now. Returns the quote, or text saying why not.
/obj/map_metadata/extraction_survival/proc/exchange_quote(mob/living/human/H, amount, from, target)
	var/list/currencies = real_currencies()
	if (!currencies[from] || !currencies[target] || from == target) return "Pick two different currencies."
	if (!isnum(amount) || amount < 1 || round(amount) != amount || amount % currencies[from]["step"]) return from == "RUB" ? "Enter an amount in tens of roubles." : "Enter a whole amount."
	if (!trader_ready(H)) return "Stand at your house terminal with your stash saved."
	for (var/currency in list(from, target))
		if (!exchange_rates.rate(currency, TRUE)) return "There is no recent price for [lowertext(currencies[currency]["name"])], so changing it is paused. It resumes when prices are back."
	var/datum/extraction_session/S = H.extraction_session
	if (money_total(S, from) < amount) return "You have [currency_text(from, money_total(S, from))]."
	var/value = -round(-amount / exchange_rates.rate(from, TRUE))
	if (value > exchange_left(S)) return "That is worth €[grouped_number(value)]. You can change €[grouped_number(exchange_left(S))] more today."
	var/out = exchange_rates.convert(amount, from, target, EXTRACTION_EXCHANGE_FEE_BPS)
	if (out < 1) return "That is too little to change."
	if (cash_box(S, target) + out > EXTRACTION_BOX_MAX) return "Your cash box holds at most [currency_text(target, EXTRACTION_BOX_MAX)]."
	return list("amount" = amount, "from" = from, "target" = target, "out" = out, "value" = value, "expires" = world.time + EXTRACTION_EXCHANGE_QUOTE_LIFETIME, "rates" = exchange_rates.receipt_id())

/// Settles a quote for H at exactly the amounts it named. Returns TRUE, or text saying why not.
/obj/map_metadata/extraction_survival/proc/exchange_settle(mob/living/human/H, list/quote)
	if (!islist(quote) || world.time > quote["expires"]) return "That quote has expired."
	if (!trader_ready(H)) return "Stand at your house terminal with your stash saved."
	var/datum/extraction_session/S = H.extraction_session
	var/from = quote["from"]
	var/target = quote["target"]
	var/amount = quote["amount"]
	var/out = quote["out"]
	if (money_total(S, from) < amount) return "You no longer have [currency_text(from, amount)]."
	if (quote["value"] > exchange_left(S)) return "That is over today's limit."
	var/list/plan = money_payment(S, from, amount)
	var/list/money = plan["money"]
	money[target] = out
	var/list/fields = list("exchange" = list("day" = exchange_rate_today(), "used" = EXTRACTION_EXCHANGE_DAILY - exchange_left(S) + quote["value"]))
	if (!trader_commit(S, plan["take"], list(), list(), 0, fields, money)) return "Your cash box holds at most [currency_text(target, EXTRACTION_BOX_MAX)]."
	log_game("EXTRACTION EXCHANGE: [S.owner] changed [currency_text(from, amount)] into [currency_text(target, out)]; rates [quote["rates"]]")
	return TRUE

/// Puts all loose money in H's room into the cash box. Returns TRUE when anything moved.
/obj/map_metadata/extraction_survival/proc/store_money(mob/living/human/H)
	if (!trader_ready(H)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/list/take = list()
	var/list/money = list()
	for (var/currency in real_currencies())
		for (var/obj/item/stack/note in money_roots(S, currency))
			var/face = extraction_note_face(note)
			if (cash_box(S, currency) + money[currency] + face > EXTRACTION_BOX_MAX) continue
			take[note] = note.amount
			money[currency] += face
	return take.len && trader_commit(S, take, list(), list(), 0, null, money)

/// Takes an amount out of H's cash box as notes or coins in the room. Returns TRUE, or text saying why not.
/obj/map_metadata/extraction_survival/proc/take_money(mob/living/human/H, amount, currency)
	var/face = extraction_smallest_face(currency)
	if (!face) return "Pick a currency."
	if (!isnum(amount) || amount < face || amount % face) return "Take out at least [currency_text(currency, face)], in whole notes or coins."
	if (!trader_ready(H)) return "Stand at your house terminal with your stash saved."
	var/datum/extraction_session/S = H.extraction_session
	if (cash_box(S, currency) < amount) return "Your cash box holds [currency_text(currency, cash_box(S, currency))]."
	var/list/notes = extraction_make_notes(currency, amount)
	if (!notes) return "Take out less at once."
	if (trader_commit(S, list(), list(), notes, 0, null, list("[currency]" = -amount))) return TRUE
	for (var/obj/item/I in notes) qdel(I)
	return "Your stash has no space for [notes.len] stack\s of money."

/// Returns the smallest note or coin of a currency, or 0 when it has none.
/proc/extraction_smallest_face(currency)
	. = 0
	var/list/notes = extraction_currency_notes()
	for (var/path in notes)
		if (notes[path]["currency"] == currency && (!. || notes[path]["face"] < .)) . = notes[path]["face"]

/// Opens the currency exchange for H.
/obj/map_metadata/extraction_survival/proc/manage_exchange(mob/living/human/H)
	if (!trader_ready(H)) return
	H.extraction_session.exchange_quote = null
	H.extraction_session.house.ui_interact(H)

// ---------------------------------------------------------------- window

/// Returns the panel sections of the currency exchange for session S.
/obj/map_metadata/extraction_survival/proc/exchange_sections(datum/extraction_session/S)
	. = list()
	var/list/currencies = real_currencies()
	var/list/quote = S.exchange_quote
	if (islist(quote) && world.time <= quote["expires"])
		. += list(panel_section("Your quote", list("Change [currency_text(quote["from"], quote["amount"])] into [currency_text(quote["target"], quote["out"])]. The 5% fee is included. This price holds for another [max(1, round((quote["expires"] - world.time) / 10))] seconds."),
			buttons = list(panel_button("Accept", "accept"), panel_button("Decline", "decline"))))
	else if (istext(quote))
		. += list(panel_section("No quote", list(quote)))
	var/list/money = list()
	var/list/box_options = list()
	var/loose_total = 0
	for (var/currency in currencies)
		var/boxed = cash_box(S, currency)
		var/loose = money_total(S, currency) - boxed
		loose_total += loose
		if (boxed >= extraction_smallest_face(currency)) box_options += list(panel_option(currency, currencies[currency]["name"]))
		money += list(panel_row(currencies[currency]["name"], "[currency_text(currency, boxed)][loose ? ", and [currency_text(currency, loose)] in the room" : ""]"))
	. += list(panel_section("Your cash box", list("Money in the box takes no stash space and stays home when you raid."), rows = money,
		buttons = loose_total ? list(panel_button("Put away loose money", "store")) : null,
		forms = box_options.len ? list(panel_form("", "take", 1, list(panel_field("amount", "Amount", ""), panel_field("from", "of", box_options[1]["id"], "choice", box_options)), "Take out")) : null))
	var/list/from_options = list()
	var/list/target_options = list()
	for (var/currency in currencies)
		if (!exchange_rates.rate(currency, TRUE)) continue
		if (money_total(S, currency)) from_options += list(panel_option(currency, currencies[currency]["name"]))
		target_options += list(panel_option(currency, currencies[currency]["name"]))
	if (from_options.len && target_options.len > 1)
		. += list(panel_section("Change money", list("You get a quote first. The fee is 5%. You can change €[grouped_number(exchange_left(S))] worth today."), forms = list(panel_form("", "quote", 1, list(
			panel_field("amount", "Amount", ""), panel_field("from", "of", from_options[1]["id"], "choice", from_options), panel_field("target", "into", from_options[1]["id"] == "BTC" ? "RUB" : "BTC", "choice", target_options)), "Get a quote"))))
	else . += list(panel_section("Change money", list(from_options.len ? "Prices are on their way." : "You have no money that can be changed right now.")))
	var/list/lines = list()
	for (var/currency in currencies)
		if (currency == "EUR") continue
		var/units = exchange_rates.rate(currency)
		lines += list(list(currencies[currency]["name"], units ? currency_price_text(currency, 1 / units) : "-", exchange_change_cell(currency, "day"), exchange_change_cell(currency, "week"), exchange_rates.rate(currency, TRUE) ? panel_cell("Open", "good") : panel_cell("Paused", "warn")))
	. += list(panel_section("Prices in euros", list(exchange_rates.describe()), table = panel_table(list("Currency", "Price", "Day", "Week", "Trading"), lines)))
	for (var/currency in currencies)
		var/list/past = exchange_rates.history(currency)
		var/units = exchange_rates.rate(currency)
		if (!past || !units) continue
		var/list/points = past["points"].Copy()
		if (currencies[currency]["source"] == "live") points += 1 / units
		var/low = points[1]
		var/high = points[1]
		for (var/point in points)
			low = min(low, point)
			high = max(high, point)
		if (high <= low) continue
		// The chart starts at zero, so draw the week's range and name its ends.
		var/list/drawn = list()
		for (var/point in points) drawn += round(6 + 94 * (point - low) / (high - low), 0.1)
		. += list(panel_section(null, chart = panel_chart(list(panel_series("[currencies[currency]["name"]]: low [currency_price_text(currency, low)], high [currency_price_text(currency, high)]", points[points.len] >= points[1] ? "good" : "warn", drawn)), drawn.len, "", "A week ago", "Now")))

/// Returns a table cell with the change of a currency since "day" or "week" ago.
/obj/map_metadata/extraction_survival/proc/exchange_change_cell(currency, since)
	var/change = exchange_rates.change(currency, since)
	if (isnull(change)) return "-"
	return panel_cell("[change > 0 ? "+" : ""][change]%", change > 0 ? "good" : change < 0 ? "warn" : "muted")

/obj/effect/extraction_house_marker/ui_actions(ui_key)
	return list("quote", "accept", "decline", "store", "take")

/obj/effect/extraction_house_marker/ui_action_fields(ui_key, action)
	if (action == "quote")
		return list("amount", "from", "target")
	if (action == "take")
		return list("amount", "from")
	return ..()

/obj/effect/extraction_house_marker/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE, datum/nanoui/master_ui = null, datum/topic_state/state = default_state)
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(M) || !ishuman(user) || !interaction_current(user, session))
		ui?.close()
		return
	exchange_rates.poll(TRUE)
	open_panel(user, "Money desk", 520, 700, M.exchange_sections(session), ui = ui, force_open = force_open, state = state, auto_update = TRUE)

/obj/effect/extraction_house_marker/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(M) || !ishuman(user) || !interaction_current(user, session)) return TRUE
	var/datum/extraction_session/S = session
	var/amount = text2num("[params["amount"]]")
	// Bitcoin is typed in whole Bitcoins and counted in millionths.
	if (params["from"] == "BTC" && isnum(amount)) amount = amount > 10 ? null : round(amount * 1000000, 1)
	switch (action)
		if ("quote")
			S.exchange_quote = M.exchange_quote(user, amount, "[params["from"]]", "[params["target"]]")
		if ("accept")
			var/list/quote = S.exchange_quote
			S.exchange_quote = null
			if (!islist(quote)) return TRUE
			var/result = M.exchange_settle(user, quote)
			if (istext(result)) S.exchange_quote = result
			else to_chat(user, "Changed [currency_text(quote["from"], quote["amount"])] into [currency_text(quote["target"], quote["out"])].")
		if ("decline")
			S.exchange_quote = null
		if ("store")
			to_chat(user, M.store_money(user) ? "The loose money is in your cash box." : "The money could not be put away. Save your stash and try again.")
		if ("take")
			var/taken = M.take_money(user, amount, "[params["from"]]")
			to_chat(user, istext(taken) ? taken : "[currency_text(params["from"], amount)] taken out of your cash box.")
	return TRUE

#undef EXTRACTION_EXCHANGE_FEE_BPS
#undef EXTRACTION_EXCHANGE_DAILY
#undef EXTRACTION_EXCHANGE_QUOTE_LIFETIME
#undef EXTRACTION_BOX_MAX
