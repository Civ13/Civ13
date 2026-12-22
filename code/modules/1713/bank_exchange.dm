// A bank's exchange desk (docs/bank-exchange.md). The keeper of a bank counter
// (banking.dm) posts what the bank pays and charges for each kind of money: a
// faction's struck coin, unmarked coin, or a currency printed on a money
// printer (fiatcurrency.dm). Anyone may then change one posted money for
// another. The bank pays from its vault and keeps the difference between its
// two rates. No money is made here and no rate comes from the game: a printed
// note is worth what somebody will give for it.
//
// Rates are silver for 100: for coin, 100 silver of its weighed worth
// (weighed_money.dm), so the rate reads as a percentage; for printed money,
// 100 notes. A bank never sells a money for less than it buys it, so nobody
// can drain the vault by changing money back and forth.
//
// The customer hands over only what the vault can pay for, and keeps the rest.
// A bank beside a telegraph can read the rates of banks along the same line.
//
// Saved with the counter: `exchange` and `exchange_reserve`. Nothing sleeps
// except the prompts, which recheck after.

#define EXCHANGE_RATE_MAX 100000  // silver for 100
#define EXCHANGE_HOLD_MAX 1000000 // notes of one currency
#define EXCHANGE_CURRENCIES_MAX 20
#define EXCHANGE_WIRE_POLES_MAX 2000

/obj/structure/closet/crate/bank_counter
	var/list/exchange = list()  // money key -> list("buy", "sell", "hold"); 0 for buy or sell means it doesn't
	var/exchange_reserve = 0    // silver worth of coin the desk never pays out

// ---- Kinds of money ----

/// Returns the key a bank posts rates under for money M, or null when a bank can't change it.
/proc/exchange_key(obj/item/stack/money/M)
	if (!istype(M))
		return null
	if (M.is_metal_coin())
		return "coin:[M.issuer]"
	var/obj/item/stack/money/fiat/F = M
	if (!istype(F) || !length(F.fiat_id))
		return null
	// A note from another land can carry the id of a different currency here.
	var/list/record = fiat.currency_list[F.fiat_id]
	return islist(record) && record[1] == F.name ? "note:[F.fiat_id]" : null

/// Returns TRUE when key names a printed currency rather than coin.
/proc/exchange_is_note(key)
	return copytext(key, 1, 6) == "note:"

/// Returns the player-facing name of the money under key.
/proc/exchange_label(key)
	var/id = copytext(key, 6)
	if (!exchange_is_note(key))
		return changer_issuer_label(id)
	var/list/record = fiat.currency_list[id]
	return islist(record) ? record[1] : "unknown notes"

/// Returns an amount of the money under key as text: a number of notes, or the weighed worth of coin.
/proc/exchange_amount_text(key, units)
	return exchange_is_note(key) ? "[num2text(round(units), 12)] [exchange_label(key)]" : "[weighed_silver_text(units)] in [exchange_label(key)]"

/// Returns how much rate units one piece of money M counts for: its weighed worth for a coin, 1 for a note.
/proc/exchange_piece(obj/item/stack/money/M)
	return M.is_metal_coin() ? M.value : 1

// ---- The vault ----

/// Returns the stacks of the money under key in the vault.
/obj/structure/closet/crate/bank_counter/proc/exchange_stock(key)
	var/list/stacks = list()
	var/atom/holder = opened ? loc : src
	for (var/obj/item/stack/money/M in holder)
		if (M.amount > 0 && M.value >= 0 && exchange_key(M) == key)
			stacks += M
	return stacks

/// Returns how much of the money under key the vault holds: notes, or weighed worth for coin.
/obj/structure/closet/crate/bank_counter/proc/exchange_held(key)
	. = 0
	for (var/obj/item/stack/money/M in exchange_stock(key))
		. += M.amount * exchange_piece(M)
	. = round(., 0.1)

/// Returns the posted buy or sell rate for key, in silver for 100, or 0 when there is none.
/obj/structure/closet/crate/bank_counter/proc/exchange_rate(key, side)
	var/list/rate = exchange[key]
	return islist(rate) ? rate[side] : 0

// Posts the rates for key. Rates of 0 both ways take it off the desk.
/// Posts what the bank pays and charges for the money under key. Returns FALSE when the rates are refused.
/obj/structure/closet/crate/bank_counter/proc/post_rate(key, buy, sell, hold = EXCHANGE_HOLD_MAX)
	if (!istext(key) || !isnum(buy) || !isnum(sell) || !isnum(hold))
		return FALSE
	buy = clamp(round(buy, 0.1), 0, EXCHANGE_RATE_MAX)
	sell = clamp(round(sell, 0.1), 0, EXCHANGE_RATE_MAX)
	if (!buy && !sell)
		exchange -= key
		return TRUE
	if (buy && sell && sell < buy)
		return FALSE
	if (!(key in exchange) && exchange.len >= EXCHANGE_CURRENCIES_MAX)
		return FALSE
	exchange[key] = list("buy" = buy, "sell" = sell, "hold" = clamp(round(hold), 0, EXCHANGE_HOLD_MAX))
	return TRUE

/// Drops saved rates that no longer make sense.
/obj/structure/closet/crate/bank_counter/proc/clean_exchange()
	var/list/saved = islist(exchange) ? exchange : list()
	exchange = list()
	for (var/key in saved)
		var/list/rate = istext(key) ? saved[key] : null
		if (islist(rate))
			post_rate(key, rate["buy"], rate["sell"], rate["hold"])
	exchange_reserve = isnum(exchange_reserve) ? max(0, exchange_reserve) : 0
	clean_board()

// ---- Changing money ----

// What the bank gives in out_key for M: list("take" = pieces of M it needs,
// "pay" = units of out_key), or null when it can't trade. The vault may only
// cover part of M; the customer keeps the pieces it doesn't need.
/// Returns what the desk would take of M and pay in the money under out_key, or null.
/obj/structure/closet/crate/bank_counter/proc/exchange_quote(obj/item/stack/money/M, out_key)
	var/in_key = exchange_key(M)
	if (!in_key || in_key == out_key || M.amount < 1)
		return null
	var/buy = exchange_rate(in_key, "buy")
	var/sell = exchange_rate(out_key, "sell")
	if (buy <= 0 || sell <= 0)
		return null
	var/list/in_rate = exchange[in_key]
	var/pieces = M.amount
	if (exchange_is_note(in_key))
		pieces = min(pieces, in_rate["hold"] - exchange_held(in_key))
	var/piece_price = exchange_piece(M) * buy // in hundredths of a silver
	if (pieces < 1 || piece_price <= 0)
		return null
	var/pay = pieces * piece_price / sell
	if (exchange_is_note(out_key))
		pay = min(round(pay + 0.0001), exchange_held(out_key))
	else
		pay = coin_pay_from(exchange_stock(out_key), min(pay, vault_worth() - exchange_reserve), null, TRUE)
	if (pay <= 0)
		return null
	// Rounded up: the bank is never paid less than it asked.
	var/take = -round(-(pay * sell / piece_price - 0.0001))
	return list("take" = clamp(take, 1, pieces), "pay" = pay)

/// Pays count notes of the currency under key from the vault to user. Returns the number paid.
/obj/structure/closet/crate/bank_counter/proc/pay_notes(key, count, mob/living/human/user)
	. = 0
	for (var/obj/item/stack/money/fiat/F in exchange_stock(key))
		var/part = min(F.amount, count - .)
		if (part <= 0)
			break
		var/obj/item/stack/money/fiat/out = part < F.amount ? F.split(part) : F
		if (!out)
			continue
		out.forceMove(get_turf(user))
		user.put_in_hands(out)
		. += part

/// Puts money M in the vault, onto a pile of the same money when there is one.
/obj/structure/closet/crate/bank_counter/proc/take_in(obj/item/stack/money/M)
	M.forceMove(opened ? loc : src)
	for (var/obj/item/stack/money/S in exchange_stock(exchange_key(M)))
		if (S != M && S.type == M.type && S.amount < S.max_amount && S.stack_compatible(M))
			M.merge(S)
			if (QDELETED(M) || M.amount <= 0)
				return

// The trade itself, at today's quote. Both sides were checked by the caller.
/// Changes money M for the money under out_key. Returns the quote that was paid, or null.
/obj/structure/closet/crate/bank_counter/proc/exchange_money(obj/item/stack/money/M, out_key, mob/living/human/user)
	var/list/quote = exchange_quote(M, out_key)
	if (!quote)
		return null
	var/in_key = exchange_key(M)
	var/obj/item/stack/money/given = M
	if (quote["take"] < M.amount)
		given = M.split(quote["take"])
		if (!given)
			return null
		M.update_icon()
	else if (user)
		user.drop_from_inventory(M)
	var/worth = quote["take"] * exchange_piece(given) * exchange_rate(in_key, "buy") / 100
	note_trade(in_key, exchange_rate(in_key, "buy"), worth) // exchange_board.dm
	note_trade(out_key, exchange_rate(out_key, "sell"), worth)
	// Paid out first, so the bank never hands back what it was just given.
	if (exchange_is_note(out_key))
		pay_notes(out_key, quote["pay"], user)
	else
		coin_pay_from(exchange_stock(out_key), quote["pay"], user)
	take_in(given)
	log_game("[key_name(user)] changed [quote["take"]] of [in_key] for [quote["pay"]] of [out_key] at [bank_title()] kept by [owner_name] ([x],[y],[z]).")
	return quote

/// Offers user every money the bank would give for M and makes the trade they pick.
/obj/structure/closet/crate/bank_counter/proc/exchange_menu(obj/item/stack/money/M, mob/living/human/user)
	var/in_key = exchange_key(M)
	if (exchange_rate(in_key, "buy") <= 0)
		to_chat(user, SPAN_WARNING("[capitalize(bank_title())] doesn't buy [in_key ? exchange_label(in_key) : "that money"]."))
		return
	var/list/quotes = list()
	var/list/options = list()
	for (var/out_key in exchange)
		var/list/quote = exchange_quote(M, out_key)
		if (!quote)
			continue
		var/row = "[exchange_amount_text(out_key, quote["pay"])] for [quote["take"]] of your [M.amount]"
		options[row] = out_key
		quotes[out_key] = quote
	if (!options.len)
		to_chat(user, SPAN_WARNING("[capitalize(bank_title())] has nothing in its vault to give for your [M.name] right now."))
		return
	var/amount = M.amount
	var/pick = WWinput(user, "[capitalize(bank_title())] [exchange_rate_text(in_key, "buy")]. Take which money for your [amount] [M.name]?", "Change money", "Cancel", options + "Cancel")
	if (!pick || pick == "Cancel" || !(pick in options))
		return
	if (QDELETED(src) || QDELETED(M) || M.amount != amount || !user.Adjacent(src) || !(M in list(user.get_active_hand(), user.get_inactive_hand())))
		return
	// The rates and the vault may have changed while the customer chose.
	var/out_key = options[pick]
	var/list/offered = quotes[out_key]
	var/list/now = exchange_quote(M, out_key)
	if (!now || now["take"] != offered["take"] || now["pay"] != offered["pay"])
		to_chat(user, SPAN_WARNING("[capitalize(bank_title())] can no longer make that trade. Ask again for a new offer."))
		return
	exchange_money(M, out_key, user)
	visible_message(SPAN_NOTICE("[user] changes money at [bank_title()]."))
	to_chat(user, SPAN_NOTICE("You hand over [now["take"]] and get [exchange_amount_text(out_key, now["pay"])]."))

// ---- Reading the rates ----

/// Returns one side of the posted rate for key as text, such as "buys 100 Reales for 5 silver".
/obj/structure/closet/crate/bank_counter/proc/exchange_rate_text(key, side)
	var/rate = exchange_rate(key, side)
	var/verb_text = side == "buy" ? "buys" : "sells"
	if (exchange_is_note(key))
		return "[verb_text] 100 [exchange_label(key)] for [weighed_silver_text(rate)]"
	return "[verb_text] [exchange_label(key)] at [rate]% of its weighed worth"

/// Returns the lines describing every posted rate, optionally with what the vault holds.
/obj/structure/closet/crate/bank_counter/proc/exchange_lines(with_stock = TRUE)
	var/list/lines = list()
	for (var/key in exchange)
		var/list/parts = list()
		for (var/side in list("buy", "sell"))
			if (exchange_rate(key, side) > 0)
				parts += exchange_rate_text(key, side)
		var/line = capitalize(jointext(parts, ", ")) + "."
		if (with_stock)
			line += " In the vault: [exchange_is_note(key) ? "[num2text(exchange_held(key), 12)] notes" : weighed_silver_text(exchange_held(key))]."
			var/list/rate = exchange[key]
			if (exchange_is_note(key) && rate["buy"] > 0 && rate["hold"] < EXCHANGE_HOLD_MAX)
				line += " It holds at most [num2text(rate["hold"], 12)]."
		var/common = exchange_is_note(key) ? null : nation_currency_names(copytext(key, 6))
		if (common)
			line += " Common money of [common]."
		lines += line
	return lines

// ---- Rates by wire ----

/// Returns the telegraph this bank can use, or null.
/obj/structure/closet/crate/bank_counter/proc/bank_telegraph()
	for (var/obj/structure/telegraph/T in range(2, src))
		if (!storey_out_of_reach(src, T))
			return T
	return null

// Walks the poles as /obj/structure/phoneline/proc/transmit() does, but in a
// list, because a long line is deeper than BYOND lets a proc call itself.
/// Returns every other telegraph on the same line as T.
/proc/telegraph_line_stations(obj/structure/telegraph/T)
	var/list/stations = list()
	var/list/poles = list()
	for (var/obj/structure/phoneline/P in range(2, T))
		poles[P] = TRUE
	for (var/i = 1, i <= poles.len && i <= EXCHANGE_WIRE_POLES_MAX, i++)
		var/obj/structure/phoneline/P = poles[i]
		for (var/turf/next in list(locate(P.x - 3, P.y, P.z), locate(P.x + 3, P.y, P.z), locate(P.x, P.y + 3, P.z), locate(P.x, P.y - 3, P.z)))
			for (var/obj/structure/phoneline/other in storey_contents(next, P))
				poles[other] = TRUE
		for (var/obj/structure/phoneline/other in range(1, P))
			poles[other] = TRUE
		for (var/obj/structure/telegraph/station in range(2, P))
			if (station != T)
				stations |= station
	return stations

/// Returns the other banks with posted rates that keep a telegraph on this bank's line.
/obj/structure/closet/crate/bank_counter/proc/banks_by_wire()
	var/list/banks = list()
	var/obj/structure/telegraph/T = bank_telegraph()
	if (!T)
		return banks
	var/list/stations = telegraph_line_stations(T)
	for (var/obj/structure/closet/crate/bank_counter/B in bank_counters)
		if (B != src && length(B.owner_account) && B.exchange.len && (B.bank_telegraph() in stations))
			banks += B
	return banks

/// Tells user the rates of the other banks on the telegraph line.
/obj/structure/closet/crate/bank_counter/proc/read_wire_rates(mob/living/human/user)
	var/obj/structure/telegraph/T = bank_telegraph()
	if (!T)
		return
	playsound(T.loc, 'sound/machines/telegraph.ogg', 65)
	var/list/lines = list()
	for (var/obj/structure/closet/crate/bank_counter/B in banks_by_wire())
		lines += "<b>[B.bank_title()]</b><br>[jointext(B.exchange_lines(FALSE), "<br>")]"
	to_chat(user, SPAN_NOTICE(lines.len ? jointext(lines, "<br>") : "No other bank on this line posts exchange rates."))

// ---- The keeper ----

/// Returns the kinds of money the keeper can post a rate for, as label -> key.
/obj/structure/closet/crate/bank_counter/proc/exchange_choices(mob/living/human/user)
	var/list/keys = list()
	for (var/key in exchange)
		keys |= key
	var/atom/holder = opened ? loc : src
	for (var/obj/item/stack/money/M in holder.contents + list(user.get_active_hand(), user.get_inactive_hand()))
		var/key = exchange_key(M)
		if (key)
			keys |= key
	keys |= "coin:"
	for (var/civ in map ? map.custom_civs : list())
		if (civ != "none")
			keys |= "coin:[civ]"
	var/list/choices = list()
	for (var/key in keys)
		var/label = exchange_label(key)
		if (label in choices) // two currencies printed under one name
			label = "[label] ([copytext(key, 6)])"
		choices[label] = key
	return choices

/// Shows user the keeper's menu for the exchange desk.
/obj/structure/closet/crate/bank_counter/proc/exchange_keeper_menu(mob/living/human/user)
	var/choice = WWinput(user, "Post rates for the currencies your bank changes. To add a printed currency, hold a note of it or put one in the vault.", "Exchange desk", "Cancel", list("Set a rate", "Stop changing a currency", "Keep coin back", "Cancel"))
	if (!choice || choice == "Cancel" || !user.Adjacent(src) || !is_keeper(user))
		return
	switch (choice)
		if ("Set a rate")
			set_rate_menu(user)
		if ("Stop changing a currency")
			var/list/options = list()
			var/list/choices = exchange_choices(user)
			for (var/label in choices)
				if (choices[label] in exchange)
					options[label] = choices[label]
			if (!options.len)
				to_chat(user, SPAN_NOTICE("The bank changes no money."))
				return
			var/pick = WWinput(user, "Stop changing which currency?", "Exchange desk", "Cancel", options + "Cancel")
			if (pick && (pick in options) && user.Adjacent(src) && is_keeper(user))
				post_rate(options[pick], 0, 0)
				to_chat(user, SPAN_NOTICE("The bank no longer changes [pick]."))
		if ("Keep coin back")
			var/worth = player_input(user, "How much coin should the exchange desk leave in the vault, in silver? Keep enough to pay your depositors.", "Exchange desk", exchange_reserve, "num", null, TRUE)
			if (isnum(worth) && user.Adjacent(src) && is_keeper(user))
				exchange_reserve = max(0, round(worth, 0.1))
				to_chat(user, SPAN_NOTICE("The exchange desk leaves [weighed_silver_text(exchange_reserve)] of coin in the vault."))

/// Asks the keeper for the rates of one kind of money and posts them.
/obj/structure/closet/crate/bank_counter/proc/set_rate_menu(mob/living/human/user)
	var/list/choices = exchange_choices(user)
	var/pick = WWinput(user, "Set the rate for which currency?", "Exchange desk", "Cancel", choices + "Cancel")
	if (!pick || !(pick in choices))
		return
	var/key = choices[pick]
	var/is_note = exchange_is_note(key)
	var/unit = is_note ? "for 100 notes, in silver" : "in percent of its weighed worth"
	var/buy = player_input(user, "What does the bank pay for [pick], [unit]? 0 if it doesn't buy it.", "Exchange desk", exchange_rate(key, "buy"), "num", null, TRUE)
	if (!isnum(buy))
		return
	var/sell = player_input(user, "What does the bank charge for [pick], [unit]? 0 if it doesn't sell it.", "Exchange desk", exchange_rate(key, "sell"), "num", null, TRUE)
	if (!isnum(sell))
		return
	var/list/old = exchange[key]
	var/hold = islist(old) ? old["hold"] : EXCHANGE_HOLD_MAX
	if (is_note && buy > 0)
		hold = player_input(user, "How many of these notes will the bank hold at most? It stops buying them there, so a printer can't empty your vault.", "Exchange desk", islist(old) ? hold : 1000, "num", null, TRUE)
		if (!isnum(hold))
			return
	if (QDELETED(src) || !user.Adjacent(src) || !is_keeper(user))
		return
	if (buy > 0 && sell > 0 && sell < buy)
		to_chat(user, SPAN_WARNING("The bank would lose coin on every trade. Charge at least what you pay."))
		return
	if (!post_rate(key, buy, sell, hold))
		to_chat(user, SPAN_WARNING("The desk can't post more than [EXCHANGE_CURRENCIES_MAX] currencies."))
		return
	if (!(key in exchange))
		to_chat(user, SPAN_NOTICE("The bank doesn't change [pick]."))
		return
	to_chat(user, SPAN_NOTICE("Posted. [capitalize(bank_title())] [buy > 0 ? exchange_rate_text(key, "buy") : "doesn't buy [pick]"] and [sell > 0 ? exchange_rate_text(key, "sell") : "doesn't sell it"]."))

#undef EXCHANGE_RATE_MAX
#undef EXCHANGE_HOLD_MAX
#undef EXCHANGE_CURRENCIES_MAX
#undef EXCHANGE_WIRE_POLES_MAX
