// Extraction money: central bank and live rates, notes, payment and change, the
// currency exchange, and whole trades through a real private-room account.
/obj/map_metadata/extraction_survival
	var/test_trade_confirmation = TRUE
	confirm_trade(mob/living/human/H, title, text)
		return test_trade_confirmation

	confirm_market(mob/living/human/H, text)
		return test_trade_confirmation

/// Central bank rates for a date, with four older days in front of a trailing one.
/proc/traders_ecb_xml(date, gbp, usd = "1.0812")
	. = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><gesmes:Envelope><Cube><Cube time=\"[date]\"><Cube currency=\"USD\" rate=\"[usd]\"/><Cube currency=\"JPY\" rate=\"173.05\"/><Cube currency=\"GBP\" rate=\"[gbp]\"/></Cube>"
	for (var/i in 1 to 6)
		. += "<Cube time=\"2026-10-0[9 - i]\"><Cube currency=\"USD\" rate=\"1.1000\"/><Cube currency=\"GBP\" rate=\"0.8000\"/></Cube>"
	. += "</Cube></gesmes:Envelope>"

/// A CoinGecko answer; updated is seconds after Unix time 1,700,000,000.
/proc/traders_live_json(updated, eur = 40000, rub = 3600000, xau = 12)
	var/text = num2text(updated % 100000, 12)
	while (length(text) < 5) text = "0[text]"
	return "{\"bitcoin\":{\"eur\":[num2text(eur, 12)],\"rub\":[num2text(rub, 12)],\"xau\":[num2text(xau, 12)],\"last_updated_at\":[17000 + round(updated / 100000)][text]}}"

/// Rates of today: €1 is $1.0812, £0.8771 and 90 roubles; a gold coin is about €107, a Bitcoin €40,000.
/proc/traders_rates()
	var/datum/exchange_rates/fx = new
	fx.fetching = FALSE
	fx.cache_loaded = TRUE
	equipment_assert(fx.accept_ecb(fx.parse_ecb(traders_ecb_xml(time2text(world.realtime, "YYYY-MM-DD"), "0.87710"), "probe"), FALSE), "fixture central bank rates accepted")
	equipment_assert(fx.accept_live(fx.parse_live(traders_live_json(round(exchange_rate_now())), "probe"), FALSE), "fixture live rates accepted")
	return fx

/// Whether two numbers agree to within a thousandth of a percent.
/proc/traders_close(a, b)
	return isnum(a) && abs(a - b) <= abs(b) * 0.00001

/proc/traders_notes_total(list/items, currency)
	. = 0
	for (var/obj/item/I in items)
		var/list/spec = extraction_currency_notes()[I.type]
		if (spec && spec["currency"] == currency) . += extraction_note_face(I)

/proc/extraction_traders_fx_probe()
	var/datum/exchange_rates/fx = new
	fx.fetching = FALSE
	fx.cache_loaded = TRUE
	var/day = fx.date_day("2026-11-06")
	equipment_assert(day == fx.date_day("2026-11-05") + 1 && fx.date_day("2000-01-01") == 0 && fx.date_day("2024-03-01") - fx.date_day("2024-02-28") == 2, "calendar day numbers count leap days")
	equipment_assert(currency_price_text("USD", 0.934) == "€0.9340" && currency_price_text("XAU", 108.19) == "€108.19" && currency_price_text("RUB", 0.0113) == "€1.13 per 100" && currency_price_text("GBP", 1.05) == "€1.0500" && currency_price_text("BTC", 0.042669) == "€42,669", "prices read as exact decimals")

	// A fetch that never answers is given up, so the next one can start.
	var/datum/exchange_rates/slow = new
	var/datum/http_request/lost = new
	lost.id = "0"
	lost.in_progress = TRUE
	slow.pending["live"] = lost
	slow.next_try["live"] = world.time + 100
	equipment_assert(slow.expired("live") == FALSE, "a recent fetch is still waited for")
	slow.next_try["live"] = world.time
	equipment_assert(slow.expired("live") && !slow.pending.len && slow.errors["live"], "an unanswered fetch stops blocking the next one")

	// Central bank rates.
	var/list/S = fx.parse_ecb(traders_ecb_xml("2026-11-06", "0.87710"), "2026-11-06 16:30:00")
	equipment_assert(S && S["rates"]["GBP"] == "0.87710" && S["rates"]["USD"] == "1.0812" && S["effective"] == "2026-11-06", "the newest day of the reference rates parses with its date and exact quotes")
	equipment_assert(!fx.parse_ecb(traders_ecb_xml("2026-11-06", "0"), "x") && !fx.parse_ecb(traders_ecb_xml("2026-11-06", "-0.8"), "x") && !fx.parse_ecb(traders_ecb_xml("2026-11-06", "abc"), "x") && !fx.parse_ecb(traders_ecb_xml("2026-13-06", "0.8771"), "x") && !fx.parse_ecb(traders_ecb_xml("2026-11-06", "0.8771", "9.5"), "x") && !fx.parse_ecb(replacetext(traders_ecb_xml("2026-11-06", "0.8771"), "GBP", "XXX"), "x") && !fx.parse_ecb("<html>error</html>", "x"), "zero, negative, malformed, misdated, absurd and missing rates are refused")
	var/list/tampered = json_decode(json_encode(S))
	tampered["rates"]["GBP"] = "1.00000"
	equipment_assert(!fx.valid_ecb(tampered) && fx.valid_ecb(json_decode(json_encode(S))), "a cached snapshot reloads, and an edited rate no longer matches its id")
	equipment_assert(isnull(fx.rate("GBP")) && fx.rate("EUR") == 1 && isnull(fx.rate("SUR")), "without rates only the euro has a price")
	equipment_assert(fx.accept_ecb(S, FALSE) && fx.rate("GBP", FALSE, 0, day + 3) == 0.8771 && !findtext(fx.describe(0, day + 3), "out of date"), "rates three days old are fresh")
	equipment_assert(fx.rate("USD", TRUE, 0, day + 6) && findtext(fx.describe(0, day + 6), "out of date"), "rates six days old still trade but are labelled out of date")
	equipment_assert(isnull(fx.rate("GBP", FALSE, 0, day + 8)) && isnull(fx.rate("GBP", FALSE, 0, day - 3)) && fx.rate("EUR", TRUE, 0, day + 8) == 1, "rates over a week old, or dated in the future, are refused")
	var/list/newer = fx.parse_ecb(traders_ecb_xml("2026-11-07", "0.90000"), "2026-11-07 16:30:00")
	equipment_assert(fx.accept_ecb(newer, FALSE) && fx.rate("GBP", FALSE, 0, day) == 0.9 && !fx.accept_ecb(S, FALSE) && fx.ecb == newer, "newer rates replace older ones and never the other way round")
	var/list/past = fx.history("GBP")
	equipment_assert(length(past["points"]) == 6 && traders_close(past["week"], 1.25) && traders_close(past["points"][6], 1 / 0.9), "the published days make a chart, oldest first")

	// Live rates.
	var/now = 98000000
	var/list/L = fx.parse_live(traders_live_json(now), "2026-12-22 04:00:00")
	equipment_assert(L && traders_close(text2num(L["rates"]["RUB"]), 90) && traders_close(text2num(L["rates"]["BTC"]), 25) && traders_close(1 / text2num(L["rates"]["XAU"]), 40000 / 12 / 31.1035) && abs(L["updated"] - now) < 16, "Bitcoin prices give the rouble, gold and Bitcoin rates")
	equipment_assert(!fx.parse_live(traders_live_json(now, 0), "x") && !fx.parse_live(traders_live_json(now, 40000, 40), "x") && !fx.parse_live(traders_live_json(now, 40000, 3600000, 9000), "x") && !fx.parse_live("{\"bitcoin\":{\"eur\":1}}", "x") && !fx.parse_live("Throttled", "x") && !fx.parse_live("{\"status\":{\"error_code\":429}}", "x"), "missing, zero and absurd live prices and error pages are refused")
	equipment_assert(!fx.accept_live(L, FALSE, now - 4000) && fx.accept_live(L, FALSE, now), "a price from the future is refused")
	equipment_assert(!fx.accept_live(fx.parse_live(traders_live_json(now - 600), "x"), FALSE, now), "an older live price never replaces a newer one")
	equipment_assert(fx.rate("RUB", TRUE, now + 600, day) && isnull(fx.rate("RUB", TRUE, now + 1200, day)) && isnull(fx.rate("BTC", TRUE, now + 1200, day)) && isnull(fx.rate("XAU", TRUE, now + 1200, day)), "changing money pauses once the live price is over fifteen minutes old")
	equipment_assert(fx.rate("RUB", FALSE, now + 80000, day) && isnull(fx.rate("RUB", FALSE, now + 90000, day)), "shop prices use the last live rate for a day, then stop")
	equipment_assert(findtext(fx.describe(now, day), "Powered by CoinGecko") && findtext(fx.describe(now, day), "European Central Bank"), "both sources are named")

	// Charts: euros per unit from three hourly Bitcoin price lists.
	for (var/list/unit in list(list("eur", 40000), list("rub", 3600000), list("xau", 12)))
		var/list/rows = list()
		for (var/i in 1 to 169) rows += list(list(i, unit[2] * (unit[1] == "eur" && i <= 145 ? 0.8 : 1)))
		equipment_assert(!fx.history("BTC") && fx.receive(unit[1], json_encode(list("prices" = rows))), "price list for [unit[1]] accepted")
	past = fx.history("BTC")
	equipment_assert(past && traders_close(past["week"], 0.032) && traders_close(past["day"], 0.032) && length(past["points"]) == 29 && traders_close(past["points"][29], 0.04), "a week of hourly prices becomes a short chart with its day and week marks")
	equipment_assert(traders_close(fx.history("RUB")["points"][29], 1 / 90) && !fx.receive("eur", "{\"prices\":\[]}"), "rouble history follows from the same lists, and an empty list is refused")

	// Prices: rounded up when you pay, down when you are paid.
	fx = traders_rates()
	equipment_assert(fx.charge("GBP", 120) == 106 && fx.payout("GBP", 30) == 26 && fx.charge("RUB", 10) == 900 && fx.charge("RUB", 10.01) == 910 && fx.payout("RUB", 10.09) == 900 && fx.charge("XAU", 105) == 1 && fx.charge("XAU", 210) == 2, "charges round up and payouts round down to money that exists")
	equipment_assert(currency_text("RUB", 1234560) == "1,234,560 roubles" && currency_text("BTC", 1050000) == "1.050000 BTC" && currency_text("BTC", 42) == "0.000042 BTC" && currency_text("XAU", 1) == "1 gold coin", "amounts read as money")
	equipment_assert(fx.convert(100, "EUR", "GBP", 500) == 83 && fx.convert(100, "GBP", "EUR", 500) == 108 && fx.convert(100, "EUR", "RUB", 500) == 8550 && fx.convert(1000000, "BTC", "EUR", 500) == 38000 && fx.convert(1000, "EUR", "BTC", 500) == 23750, "exchange converts at the market rate less 5%")
	equipment_assert(!fx.convert(100, "EUR", "EUR", 500) && !fx.convert(0, "EUR", "GBP", 500) && !fx.convert(2.5, "EUR", "GBP", 500) && !fx.convert(100, "EUR", "SUR", 500), "same-currency, empty, fractional and unknown exchanges are refused")
	for (var/from in real_currencies())
		for (var/target in real_currencies())
			if (from == target) continue
			for (var/i in 1 to 200)
				var/amount = i * real_currencies()[from]["step"] * (from == "BTC" ? 37 : 1)
				var/back = fx.convert(fx.convert(amount, from, target, 500), target, from, 500)
				if (back >= amount) equipment_assert(FALSE, "changing [amount] [from] to [target] and back made no loss ([back])")

/proc/extraction_traders_money_probe(obj/map_metadata/extraction_survival/M)
	var/list/made = extraction_make_notes("GBP", 87)
	equipment_assert(traders_notes_total(made, "GBP") == 87 && made.len == 5, "£87 is paid out as 50, 20, 10, 5 and two 1s ([made.len] stacks)")
	for (var/obj/item/I in made) qdel(I)
	made = extraction_make_notes("EUR", 1234)
	equipment_assert(traders_notes_total(made, "EUR") == 1234, "large payouts use whole stacks of the largest notes")
	for (var/obj/item/I in made) qdel(I)
	for (var/currency in list("USD", "RUB", "XAU"))
		made = extraction_make_notes(currency, 6880)
		equipment_assert(traders_notes_total(made, currency) == 6880, "6,880 is paid out exactly in [currency]")
		for (var/obj/item/I in made)
			var/list/note_graph = M.codec.encode(I)
			equipment_assert(note_graph && M.codec.validate(note_graph) && (I.icon_state in icon_states(I.icon)), "[I] is stash equipment with a sprite")
			qdel(I)
	equipment_assert(!extraction_make_notes("RUB", 15), "roubles come in tens")
	equipment_assert(!extraction_make_notes("EUR", -1) && !extraction_make_notes("EUR", 1.5) && !length(extraction_make_notes("EUR", 0)), "negative and fractional payouts are refused")
	var/obj/item/stack/money/european/euro/ones = new(null, 3, FALSE)
	ones.amount = 3
	var/obj/item/stack/money/european/euro50/fifty = new(null, 1, FALSE)
	var/list/plan = extraction_payment_plan(list(fifty, ones), 10)
	equipment_assert(plan && plan["take"][ones] == 3 && plan["take"][fifty] == 1 && plan["paid"] == 53 && plan["change"] == 43, "smallest notes go first and change is owed")
	equipment_assert(!extraction_payment_plan(list(ones), 10) && !extraction_payment_plan(list(ones, fifty), 0), "short or empty payments are refused")
	var/list/graph = M.codec.encode(fifty)
	equipment_assert(graph && M.codec.validate(graph), "banknotes are stash equipment")
	var/list/bad = json_decode(json_encode(graph))
	bad["nodes"][1]["scalars"]["amount"] = 501
	equipment_assert(!M.codec.validate(bad), "an oversized note stack is refused")
	qdel(ones)
	qdel(fifty)
	// No trader sells anything for less than twice what any trader pays for it.
	var/list/traders = extraction_specialist_traders()
	for (var/seller in traders)
		for (var/list/entry in traders[seller]["stock"])
			var/obj/item/product = extraction_trader_product(entry)
			var/list/product_graph = M.codec.encode(product)
			equipment_assert(product_graph && M.codec.validate(product_graph), "[entry["label"]] is supported stash equipment")
			for (var/buyer in traders)
				var/value = 0
				for (var/list/node in product_graph["nodes"])
					value += traders[buyer]["policy"] ? extraction_trader_policy.value(node, traders[buyer]["policy"]) : 0
				equipment_assert(round(value * traders[buyer]["spread_bps"] / 10000) * 2 <= entry["price"], "[buyer] pays at most half of [seller]'s price for [entry["label"]]")
			qdel(product)

/proc/extraction_traders_session_probe(obj/map_metadata/extraction_survival/M)
	var/old = exchange_rates
	var/datum/exchange_rates/fx = traders_rates()
	exchange_rates = fx
	var/mob/living/human/H = new(locate(3,3,1))
	H.m_intent = "stealth"
	M.test_owners[H] = "currencytrader"
	equipment_assert(M.admit(H), "trader customer admitted to a private room")
	var/datum/extraction_session/S = H.extraction_session
	H.forceMove(get_turf(S.house))
	var/turf/room = get_turf(S.house)
	new /obj/item/stack/money/european/euro20(room, 2, FALSE)
	new /obj/item/stack/money/european/euro(room, 3, FALSE)
	equipment_assert(M.save_home(S) && M.money_total(S, "EUR") == 43 && M.money_total(S, "GBP") == 0, "loose euros in the room are counted")
	var/list/armourer = extraction_specialist_traders()["armourer"]
	equipment_assert(!M.trader_buy(H, "armourer", 1, "GBP") && !M.trader_buy(H, "quartermaster", 1, "GBP"), "the armourer refuses pounds and nobody takes money you lack")
	M.test_trade_confirmation = FALSE
	equipment_assert(!M.trader_buy(H, "armourer", 1, "EUR") && M.money_total(S, "EUR") == 43, "a declined quote takes nothing")
	M.test_trade_confirmation = TRUE
	var/stash_before = S.profile["stash"].len
	equipment_assert(M.trader_buy(H, "armourer", 1, "EUR"), "[armourer["stock"][1]["label"]] bought for euros")
	equipment_assert(M.money_total(S, "EUR") == 23, "the magazine cost exactly €20 and change came back (left [M.money_total(S, "EUR")])")
	var/obj/item/ammo_magazine/ak47/mag = locate() in room
	equipment_assert(mag && json_encode(M.records(M.home_roots(S))) == json_encode(S.profile["stash"]) && S.profile["stash"].len >= stash_before, "the purchase and the change are in the saved stash")
	equipment_assert(!M.trader_buy(H, "armourer", 2, "EUR"), "house level gates the rifle")

	// Selling wood to the quartermaster pays pounds at the reference rate.
	var/obj/item/stack/material/wood/wood = new(room, 10, FALSE)
	equipment_assert(M.save_home(S), "wood saved to the stash")
	equipment_assert(!M.trader_sell(H, "armourer", wood, "EUR") && !M.trader_sell(H, "quartermaster", wood, "EUR") && !M.trader_sell(H, "collector", wood, "XAU"), "the armourer won't buy wood, the quartermaster won't pay euros and the collector buys nothing")
	equipment_assert(M.trader_sell(H, "quartermaster", wood, "GBP") && QDELETED(wood), "wood sold to the quartermaster")
	equipment_assert(M.money_total(S, "GBP") == 4, "10 wood is worth €5 to him, paid as £4 at 0.8771 (got £[M.money_total(S, "GBP")])")

	// The exchange: quotes, exact settlement and the daily limit.
	equipment_assert(istext(M.exchange_quote(H, 100, "EUR", "GBP")) && istext(M.exchange_quote(H, 5, "EUR", "EUR")) && istext(M.exchange_quote(H, -5, "EUR", "GBP")) && istext(M.exchange_quote(H, 1.5, "EUR", "GBP")) && istext(M.exchange_quote(H, 5, "EUR", "SUR")) && istext(M.exchange_quote(H, null, "EUR", "GBP")), "money you lack, the same currency and bad amounts get no quote")
	var/list/quote = M.exchange_quote(H, 20, "EUR", "RUB")
	equipment_assert(islist(quote) && quote["out"] == 1710, "€20 is quoted at 1,710 roubles")
	equipment_assert(fx.accept_live(fx.parse_live(traders_live_json(round(exchange_rate_now()) + 60, 40000, 7200000), "probe"), FALSE) && fx.convert(20, "EUR", "RUB", 500) == 3420, "the rouble halves while the quote stands")
	equipment_assert(M.exchange_settle(H, quote) == TRUE && M.money_total(S, "RUB") == 1710 && M.money_total(S, "EUR") == 3, "the quote settles at exactly its own price")
	equipment_assert(json_encode(M.records(M.home_roots(S))) == json_encode(S.profile["stash"]) && M.exchange_left(S) == 4980, "the roubles are in the saved stash and €20 counts against today")
	equipment_assert(istext(M.exchange_settle(H, quote)) && M.money_total(S, "RUB") == 1710, "the same quote cannot settle once the money is gone")
	quote = M.exchange_quote(H, 1000, "RUB", "EUR")
	equipment_assert(islist(quote), "a thousand roubles get a quote ([istext(quote) ? quote : "list"])")
	quote["expires"] = world.time - 1
	equipment_assert(istext(M.exchange_settle(H, quote)) && istext(M.exchange_quote(H, 105, "RUB", "EUR")), "an expired quote and a part of ten roubles are refused")
	fx = traders_rates()
	exchange_rates = fx

	// The cash box takes loose money and gives it back as notes for a raid.
	var/obj/item/stack/money/modern/rub1000/thousands = new(room, 98, FALSE)
	thousands.amount = 98
	thousands.update_icon()
	var/obj/item/stack/money/modern/bitcoin/coins = new(room, 2, FALSE)
	coins.amount = 2
	equipment_assert(M.save_home(S) && M.money_total(S, "RUB") == 99710 && M.cash_box(S, "RUB") == 1710 && M.money_total(S, "BTC") == 20000, "loose notes and Bitcoin coins count beside the cash box")
	var/list/paid = M.money_payment(S, "RUB", 2000)
	equipment_assert(paid && paid["take"][thousands] == 1 && paid["money"]["RUB"] == -1000, "a payment empties the box first, breaks one note and boxes the change")
	quote = M.exchange_quote(H, 2000, "RUB", "EUR")
	equipment_assert(islist(quote) && M.exchange_settle(H, quote) == TRUE && thousands.amount == 97 && M.cash_box(S, "RUB") == 710, "the exchange pays the same way")
	equipment_assert(json_encode(M.records(M.home_roots(S))) == json_encode(S.profile["stash"]), "a broken stack matches the saved stash, sprite included")
	var/stacks = M.home_roots(S).len
	equipment_assert(M.store_money(H) && QDELETED(thousands) && QDELETED(coins) && M.cash_box(S, "RUB") == 97710 && M.cash_box(S, "BTC") == 20000 && M.home_roots(S).len < stacks && !M.store_money(H), "loose money goes into the box once and frees its stash space")
	equipment_assert(istext(M.take_money(H, 15, "RUB")) && istext(M.take_money(H, 97720, "RUB")) && istext(M.take_money(H, 5000, "BTC")) && istext(M.take_money(H, -10, "RUB")) && istext(M.take_money(H, null, "RUB")) && istext(M.take_money(H, 10, "SUR")), "parts of a note, money the box lacks and bad amounts stay in the box")
	equipment_assert(M.take_money(H, 7500, "RUB") == TRUE && M.cash_box(S, "RUB") == 90210 && M.money_total(S, "RUB") == 97710, "7,500 roubles come out as notes")
	var/obj/item/stack/money/modern/rub5000/five = locate() in room
	equipment_assert(five && five.amount == 1 && json_encode(M.records(M.home_roots(S))) == json_encode(S.profile["stash"]) && M.store_money(H), "largest notes first, saved in the stash, and back into the box")

	quote = M.exchange_quote(H, 5000, "BTC", "USD")
	equipment_assert(islist(quote) && quote["out"] == 205 && M.exchange_settle(H, quote) == TRUE && M.money_total(S, "USD") == 205 && M.money_total(S, "BTC") == 15000, "0.005 BTC changes into $205")
	quote = M.exchange_quote(H, 90000, "RUB", "BTC")
	equipment_assert(islist(quote) && quote["value"] == 1000 && M.exchange_settle(H, quote) == TRUE && M.money_total(S, "BTC") == 38750, "90,000 roubles buy 0.02375 BTC")

	// The daily limit counts value, not trades.
	var/list/rich = S.copy_profile()
	rich["money"]["BTC"] = 1000000
	equipment_assert(S.commit(rich), "fixture fills the box")
	var/left = M.exchange_left(S)
	equipment_assert(istext(M.exchange_quote(H, (left + 1) * 25, "BTC", "EUR")), "one euro over the daily limit gets no quote")
	quote = M.exchange_quote(H, left * 25, "BTC", "EUR")
	equipment_assert(islist(quote) && M.exchange_settle(H, quote) == TRUE && M.exchange_left(S) == 0 && istext(M.exchange_quote(H, 100, "BTC", "EUR")), "the rest of the limit changes in one go, then no more today")
	var/list/tomorrow = S.copy_profile()
	tomorrow["exchange"]["day"]--
	equipment_assert(S.commit(tomorrow) && M.exchange_left(S) == 5000, "the limit is back the next day")

	// Old credits become roubles.
	var/list/credited = S.copy_profile()
	credited["credits"] = 12
	var/roubles = M.money_total(S, "RUB")
	equipment_assert(S.commit(credited) && M.trader_ready(H) && !M.game_credits(S) && M.money_total(S, "RUB") == roubles + 1080, "12 saved credits are paid out once as 1,080 roubles")
	equipment_assert(M.trader_ready(H) && M.money_total(S, "RUB") == roubles + 1080, "they are not paid twice")

	// Outages.
	fx.live["updated"] -= 3600
	equipment_assert(istext(M.exchange_quote(H, 100, "RUB", "EUR")) && islist(M.exchange_quote(H, 20, "EUR", "GBP")) && fx.charge("RUB", 10) == 900, "an hour without live prices pauses rouble exchange but not euro exchange or rouble shops")
	fx.live = null
	var/held = M.money_total(S, "RUB")
	equipment_assert(!fx.charge("RUB", 10) && !M.trader_buy(H, "medic", 1, "RUB") && M.money_total(S, "RUB") == held && M.money_total(S, "BTC") > 0, "without any live price rouble shops close and nothing is lost")
	fx.ecb = fx.parse_ecb(traders_ecb_xml("2020-01-02", "0.85000"), "old")
	equipment_assert(!M.trader_buy(H, "importer", 1, "USD") && !M.trader_buy(H, "quartermaster", 1, "GBP") && M.trader_buy(H, "armourer", 1, "EUR"), "week-old reference rates stop dollar and pound traders; euro prices need no rate")
	var/list/sections = M.exchange_sections(S)
	equipment_assert(sections.len >= 3 && findtext(json_encode(sections), "Paused"), "the exchange window still opens and says trading is paused")
	exchange_rates = traders_rates()
	sections = M.exchange_sections(S)
	equipment_assert(findtext(json_encode(sections), "Powered by CoinGecko") && findtext(json_encode(sections), "Get a quote") && findtext(json_encode(sections), "chart"), "the exchange window shows the sources, the form and a chart")

	var/list/bad = S.copy_profile()
	bad["money"]["BTC"] = 10000001
	var/list/worse = S.copy_profile()
	var/list/foreign = S.copy_profile()
	foreign["money"]["SUR"] = 5
	worse["exchange"] = list("day" = 1, "used" = -5)
	equipment_assert(M.accounts.store.valid_profile(S.profile, S.owner) && !M.accounts.store.valid_profile(bad, S.owner) && !M.accounts.store.valid_profile(worse, S.owner) && !M.accounts.store.valid_profile(foreign, S.owner), "an oversized cash box and a negative daily total are refused")
	var/roubles_before = M.money_total(S, "RUB")
	equipment_assert(M.trader_commit(S, list(), list(), list(), 60000) && M.settle_credits(S, 1230) && !M.game_credits(S) && M.money_total(S, "RUB") == roubles_before + 1230, "a large failed purchase is refunded once, with no credits left over")
	var/euros = M.money_total(S, "EUR")
	var/bitcoin = M.money_total(S, "BTC")
	equipment_assert(M.release(S) && M.admit(H), "the money survives release and reload")
	S = H.extraction_session
	equipment_assert(M.money_total(S, "EUR") == euros && M.money_total(S, "BTC") == bitcoin && bitcoin, "the reloaded account holds the same euros and Bitcoin")
	equipment_assert(M.release(S), "trader fixture releases its account")
	M.round_participants -= "currencytrader"
	qdel(H)
	exchange_rates = old

/proc/extraction_traders_probe(obj/map_metadata/extraction_survival/M)
	extraction_traders_fx_probe()
	extraction_traders_money_probe(M)
	extraction_traders_session_probe(M)
