// Real-world exchange rates, shared by every mode that trades real currencies.
//
// Everything is counted against the euro. The European Central Bank publishes
// the dollar and pound rates each working day; CoinGecko gives live Bitcoin
// prices in euros, roubles and gold, which also give the rouble and gold rates.
// Rates are only ever read from those sources. When one is unavailable or too
// old, the currencies that depend on it stop trading until it is back.
//
// A mode with its own prices (such as banks changing the money of two nations)
// can make its own /datum/exchange_rates, fill `ecb` or `live` itself and turn
// `fetching` off. Rules: docs/extraction-economy-contract.md.

#define FX_ECB_PROVIDER "European Central Bank"
#define FX_ECB_URL "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-hist-90d.xml"
#define FX_ECB_CACHE "data/exchange_rates_ecb.json"
// The ECB publishes on TARGET working days only, so a weekend plus a holiday
// leaves the newest rate four days old. Older rates are labelled out of date,
// and are refused once more than a week old.
#define FX_ECB_FRESH_DAYS 4
#define FX_ECB_MAX_DAYS 7
#define FX_ECB_EVERY 216000

#define FX_LIVE_PROVIDER "CoinGecko"
#define FX_LIVE_URL "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=eur,rub,xau&include_last_updated_at=true"
#define FX_LIVE_CHART_URL "https://api.coingecko.com/api/v3/coins/bitcoin/market_chart?days=7&vs_currency="
#define FX_LIVE_CACHE "data/exchange_rates_live.json"
#define FX_LIVE_EVERY 3000
#define FX_LIVE_CHART_EVERY 432000
// Seconds. A shop price may use a day-old rate; changing money needs a recent
// one. CoinGecko data is never kept for more than a day.
#define FX_LIVE_TRADE_AGE 900
#define FX_LIVE_MAX_AGE 86400

#define FX_RETRY 1200
#define FX_GRAMS_PER_OUNCE 31.1035
// Unix time minus this many seconds stays small enough for a 32-bit float.
#define FX_EPOCH 1700000000

var/datum/exchange_rates/exchange_rates = new

/// Returns the table of real currencies: name, name of one, source and the smallest amount money changes hands in.
/proc/real_currencies()
	var/static/list/currencies = real_currencies_table()
	return currencies

// step is the smallest amount used in prices and payouts. Bitcoin is counted in
// millionths so that every balance is a whole number.
/// Builds the table of real currencies.
/proc/real_currencies_table()
	return list(
		"RUB" = list("name" = "Roubles", "one" = "rouble", "source" = "live", "step" = 10),
		"EUR" = list("name" = "Euros", "one" = "euro", "source" = null, "step" = 1),
		"USD" = list("name" = "US dollars", "one" = "dollar", "source" = "ecb", "step" = 1),
		"GBP" = list("name" = "Pounds", "one" = "pound", "source" = "ecb", "step" = 1),
		"XAU" = list("name" = "Gold coins", "one" = "gold coin", "source" = "live", "step" = 1),
		"BTC" = list("name" = "Bitcoin", "one" = "Bitcoin", "source" = "live", "step" = 1))

/// Returns a whole number as text with a comma between every three digits.
/proc/grouped_number(amount)
	var/text = num2text(round(abs(amount)), 12)
	. = ""
	while (length(text) > 3)
		. = ",[copytext(text, length(text) - 2)][.]"
		text = copytext(text, 1, length(text) - 2)
	return "[amount < 0 ? "-" : ""][text][.]"

/// Returns an amount of a real currency as player facing text, such as €20 or 1,500 roubles.
/proc/currency_text(currency, amount)
	switch (currency)
		if ("EUR") return "€[grouped_number(amount)]"
		if ("GBP") return "£[grouped_number(amount)]"
		if ("USD") return "$[grouped_number(amount)]"
		if ("RUB") return "[grouped_number(amount)] roubles"
		if ("XAU") return "[grouped_number(amount)] gold coin[amount == 1 ? "" : "s"]"
		if ("BTC")
			var/whole = round(amount / 1000000)
			var/part = num2text(amount - whole * 1000000, 12)
			while (length(part) < 6) part = "0[part]"
			return "[grouped_number(whole)].[part] BTC"
	return "[amount]"

// Built from whole numbers: num2text would show 0.934 as 0.93399996.
/// Returns a positive number as text with exactly the given number of decimals.
/proc/fixed_number(number, decimals)
	var/scaled = round(number * 10 ** decimals, 1)
	var/whole = round(scaled / 10 ** decimals)
	var/fraction = "[scaled - whole * 10 ** decimals]"
	while (length(fraction) < decimals) fraction = "0[fraction]"
	return "[grouped_number(whole)].[fraction]"

/// Returns the price of one unit of a currency in euros as text, given euros per counted unit.
/proc/currency_price_text(currency, euros)
	switch (currency)
		if ("RUB") return "€[fixed_number(euros * 100, 2)] per 100"
		if ("BTC") return "€[grouped_number(round(euros * 1000000, 1))]"
		if ("XAU") return "€[fixed_number(euros, 2)]"
	return "€[fixed_number(euros, 4)]"

/// Converts a calendar date into a day count since 2000-01-01.
/proc/exchange_rate_day(year, month, day)
	// Days since 2000-01-01 in the proleptic Gregorian calendar.
	if (month <= 2) year--
	var/era = round(year / 400)
	var/yoe = year - era * 400
	var/doy = round((153 * (month + (month > 2 ? -3 : 9)) + 2) / 5) + day - 1
	var/doe = yoe * 365 + round(yoe / 4) - round(yoe / 100) + doy
	return era * 146097 + doe - 719468 - 10957

/// Returns today's day number used for exchange rates.
/proc/exchange_rate_today()
	return round(world.realtime / 864000)

/// Returns the current Unix time in seconds less FX_EPOCH, accurate to about two minutes.
/proc/exchange_rate_now()
	return world.realtime / 10 - (FX_EPOCH - 946684800)

/datum/exchange_rates
	var/list/ecb // newest central bank snapshot
	var/list/live // newest CoinGecko snapshot
	var/list/live_history = list() // currency -> list("points", "day", "week"), euros per unit
	var/live_history_at
	var/fetching = TRUE
	var/cache_loaded = FALSE
	var/list/errors = list() // feed -> last failure
	var/tmp/list/pending = list() // feed -> request
	var/tmp/list/next_try = list() // feed -> world.time
	var/tmp/list/chart_prices = list() // eur, rub and xau price lists waiting for each other
	var/tmp/checking = FALSE

	// ------------------------------------------------ central bank

	proc/date_day(effective)
		if (!istext(effective) || length(effective) != 10) return null
		var/regex/R = regex("^(\[0-9]{4})-(\[0-9]{2})-(\[0-9]{2})$")
		if (!R.Find(effective)) return null
		var/year = text2num(R.group[1])
		var/month = text2num(R.group[2])
		var/day = text2num(R.group[3])
		if (year < 2000 || month < 1 || month > 12 || day < 1 || day > 31) return null
		return exchange_rate_day(year, month, day)

	// Parses the ECB reference rate XML, newest day first. Returns a snapshot or null.
	proc/parse_ecb(body, fetched_text)
		if (!istext(body) || length(body) > 262144) return null
		var/list/days = splittext(body, "<Cube time=")
		if (days.len < 2) return null
		var/list/snapshot = list("provider" = FX_ECB_PROVIDER, "fetched" = fetched_text, "rates" = list(), "history" = list("USD" = list(), "GBP" = list()))
		for (var/i in 2 to min(days.len, 7))
			var/regex/when = regex("^\[\"'](\[0-9]{4}-\[0-9]{2}-\[0-9]{2})\[\"']")
			if (!when.Find(days[i])) return null
			if (i == 2) snapshot["effective"] = when.group[1]
			for (var/currency in snapshot["history"])
				var/regex/rate = regex("currency=\[\"'][currency]\[\"']\\s+rate=\[\"'](\[0-9]+\\.\[0-9]+)\[\"']")
				if (!rate.Find(days[i])) return null
				if (i == 2) snapshot["rates"][currency] = rate.group[1]
				var/value = text2num(rate.group[1])
				if (!value) return null
				snapshot["history"][currency] = list(1 / value) + snapshot["history"][currency]
		snapshot["id"] = snapshot_id(snapshot)
		return valid_ecb(snapshot) ? snapshot : null

	proc/valid_ecb(list/snapshot)
		if (!islist(snapshot) || snapshot["provider"] != FX_ECB_PROVIDER || !istext(snapshot["fetched"]) || !istext(snapshot["id"]) || !islist(snapshot["rates"]) || !islist(snapshot["history"])) return FALSE
		if (isnull(date_day(snapshot["effective"]))) return FALSE
		// Sanity band only; the provider's number is never adjusted.
		if (!rate_within(snapshot, "USD", 0.2, 5) || !rate_within(snapshot, "GBP", 0.2, 5)) return FALSE
		return snapshot["id"] == snapshot_id(snapshot)

	proc/ecb_age(today = exchange_rate_today())
		var/day = islist(ecb) ? date_day(ecb["effective"]) : null
		return isnull(day) ? null : today - day

	proc/accept_ecb(list/snapshot, persist = TRUE)
		if (!valid_ecb(snapshot)) return FALSE
		if (ecb && date_day(ecb["effective"]) > date_day(snapshot["effective"])) return FALSE
		ecb = snapshot
		if (persist) store(FX_ECB_CACHE, snapshot)
		return TRUE

	// ------------------------------------------------ CoinGecko

	// Parses the live Bitcoin prices into units per euro. Returns a snapshot or null.
	proc/parse_live(body, fetched_text)
		if (!istext(body) || length(body) > 4096) return null
		var/list/data
		try
			data = json_decode(body)
		catch
			return null
		var/list/prices = islist(data) ? data["bitcoin"] : null
		// Read the time as text: a Unix time does not fit a 32-bit float exactly.
		var/regex/when = regex("\"last_updated_at\":\\s*(\[0-9]{5})(\[0-9]{5})\\b")
		if (!islist(prices) || !when.Find(body)) return null
		for (var/key in list("eur", "rub", "xau"))
			if (!isnum(prices[key]) || prices[key] <= 0) return null
		var/list/snapshot = list("provider" = FX_LIVE_PROVIDER, "fetched" = fetched_text, "rates" = list())
		snapshot["updated"] = (text2num(when.group[1]) - FX_EPOCH / 100000) * 100000 + text2num(when.group[2])
		snapshot["rates"]["RUB"] = num2text(prices["rub"] / prices["eur"], 9)
		snapshot["rates"]["XAU"] = num2text(prices["xau"] * FX_GRAMS_PER_OUNCE / prices["eur"], 9)
		snapshot["rates"]["BTC"] = num2text(1000000 / prices["eur"], 9)
		snapshot["id"] = snapshot_id(snapshot)
		return valid_live(snapshot) ? snapshot : null

	proc/valid_live(list/snapshot)
		if (!islist(snapshot) || snapshot["provider"] != FX_LIVE_PROVIDER || !istext(snapshot["fetched"]) || !istext(snapshot["id"]) || !isnum(snapshot["updated"]) || !islist(snapshot["rates"])) return FALSE
		// Sanity bands: 10 to 1,000 roubles per euro, €10 to €1,000 per gram of
		// gold, €1,000 to €10 million per Bitcoin.
		if (!rate_within(snapshot, "RUB", 10, 1000) || !rate_within(snapshot, "XAU", 0.001, 0.1) || !rate_within(snapshot, "BTC", 0.1, 1000)) return FALSE
		return snapshot["id"] == snapshot_id(snapshot)

	proc/live_age(now = exchange_rate_now())
		return islist(live) ? max(0, now - live["updated"]) : null

	proc/accept_live(list/snapshot, persist = TRUE, now = exchange_rate_now())
		// Five minutes of clock difference is normal, more is a bad timestamp.
		if (!valid_live(snapshot) || snapshot["updated"] > now + 300) return FALSE
		if (live && live["updated"] > snapshot["updated"]) return FALSE
		live = snapshot
		if (persist) store(FX_LIVE_CACHE, snapshot)
		return TRUE

	// One week of hourly Bitcoin prices in one currency, oldest first.
	proc/parse_chart(body)
		if (!istext(body) || length(body) > 262144) return null
		var/list/data
		try
			data = json_decode(body)
		catch
			return null
		var/list/rows = islist(data) ? data["prices"] : null
		if (!islist(rows) || rows.len < 48 || rows.len > 400) return null
		. = list()
		for (var/i in 1 to rows.len)
			var/list/row = rows[i]
			if (!islist(row) || row.len != 2 || !isnum(row[2]) || row[2] <= 0) return null
			. += row[2]

	// Turns the three price lists into euros per rouble, gram and millionth of a Bitcoin.
	proc/build_live_history()
		var/list/eur = chart_prices["eur"]
		var/list/rub = chart_prices["rub"]
		var/list/xau = chart_prices["xau"]
		if (!eur || !rub || !xau) return FALSE
		var/span = min(eur.len, rub.len, xau.len) - 1
		var/list/made = list("RUB" = list(), "XAU" = list(), "BTC" = list())
		for (var/currency in made)
			var/list/points = list()
			var/day_ago
			for (var/back = 0, back <= span, back++)
				if (back % 6 && back != 24) continue
				var/value = eur[eur.len - back]
				if (currency == "RUB") value /= rub[rub.len - back]
				else if (currency == "XAU") value /= xau[xau.len - back] * FX_GRAMS_PER_OUNCE
				else value /= 1000000
				points.Insert(1, value)
				if (back == 24) day_ago = value
			made[currency] = list("points" = points, "day" = day_ago, "week" = points[1])
		live_history = made
		live_history_at = world.time
		chart_prices = list()
		return TRUE

	// ------------------------------------------------ shared

	proc/rate_within(list/snapshot, currency, low, high)
		var/text = snapshot["rates"][currency]
		var/regex/shape = regex("^\[0-9]+(\\.\[0-9]+)?$")
		if (!istext(text) || length(text) > 16 || !shape.Find(text)) return FALSE
		var/value = text2num(text)
		return isnum(value) && value > low && value < high

	proc/snapshot_id(list/snapshot)
		var/text = "[snapshot["provider"]]|[snapshot["effective"]]|[isnull(snapshot["updated"]) ? "" : num2text(snapshot["updated"], 12)]"
		for (var/currency in snapshot["rates"])
			text += "|[currency]=[snapshot["rates"][currency]]"
		return copytext(md5(text), 1, 13)

	proc/store(path, list/snapshot)
		fdel(path)
		text2file(json_encode(snapshot), path)

	proc/load_cache()
		cache_loaded = TRUE
		for (var/path in list(FX_ECB_CACHE, FX_LIVE_CACHE))
			if (!fexists(path)) continue
			var/list/snapshot
			try
				snapshot = json_decode(file2text(path))
			catch
				continue
			if (path == FX_ECB_CACHE) accept_ecb(snapshot, FALSE)
			else if (!accept_live(snapshot, FALSE) || live_age() > FX_LIVE_MAX_AGE)
				live = null
				fdel(path)

	/// Returns units of currency per euro, or null when no usable rate exists. trading asks for a rate recent enough to change money at.
	proc/rate(currency, trading = FALSE, now = exchange_rate_now(), today = exchange_rate_today())
		if (currency == "EUR") return 1
		var/list/spec = real_currencies()[currency]
		if (!spec) return null
		if (spec["source"] == "ecb")
			var/days = ecb_age(today)
			return isnum(days) && days >= -1 && days <= FX_ECB_MAX_DAYS ? text2num(ecb["rates"][currency]) : null
		var/age = live_age(now)
		return isnum(age) && age <= (trading ? FX_LIVE_TRADE_AGE : FX_LIVE_MAX_AGE) ? text2num(live["rates"][currency]) : null

	/// Returns the price of a base value in euros, rounded up to money that exists, or null without a rate.
	proc/charge(currency, euros)
		var/units = rate(currency)
		if (isnull(units)) return null
		var/step = real_currencies()[currency]["step"]
		return -round(-euros * units / step) * step

	/// Returns what a base value in euros pays out, rounded down to money that exists, or null without a rate.
	proc/payout(currency, euros)
		var/units = rate(currency)
		if (isnull(units)) return null
		var/step = real_currencies()[currency]["step"]
		return round(euros * units / step) * step

	/// Returns how much target currency an amount buys after a fee in hundredths of a percent, rounded down, or 0.
	proc/convert(amount, from, target, fee_bps = 0)
		var/from_rate = rate(from, TRUE)
		var/target_rate = rate(target, TRUE)
		if (from == target || !from_rate || !target_rate || !isnum(amount) || amount < 1 || round(amount) != amount) return 0
		var/step = real_currencies()[target]["step"]
		return round(amount / from_rate * target_rate * (10000 - fee_bps) / 10000 / step) * step

	/// Returns the recent history of a currency as list(points, day, week) in euros per unit, or null.
	proc/history(currency)
		var/list/spec = real_currencies()[currency]
		if (spec?["source"] == "live")
			return live_history_at && world.time - live_history_at < FX_LIVE_MAX_AGE * 10 ? live_history[currency] : null
		if (spec?["source"] != "ecb" || !ecb) return null
		var/list/points = ecb["history"][currency]
		if (length(points) < 2) return null
		return list("points" = points, "day" = points[points.len - 1], "week" = points[1])

	/// Returns the percentage change since "day" or "week" ago, or null when unknown.
	proc/change(currency, since)
		var/list/past = history(currency)
		var/units = rate(currency)
		if (!past || !past[since] || !units) return null
		return round((1 / units / past[since] - 1) * 100, 0.1)

	/// Returns a line naming the sources and the age of their rates.
	proc/describe(now = exchange_rate_now(), today = exchange_rate_today())
		. = "Dollar and pound: [FX_ECB_PROVIDER] reference rates"
		if (isnull(rate("USD", FALSE, now, today))) . += ", unavailable"
		else . += " of [ecb["effective"]][ecb_age(today) > FX_ECB_FRESH_DAYS ? " (out of date)" : ""]"
		. += ". Rouble, gold and Bitcoin: Powered by CoinGecko"
		var/age = live_age(now)
		if (isnull(rate("RUB", FALSE, now, today))) . += ", unavailable"
		else if (age < 180) . += ", up to date"
		else . += ", [age < 7200 ? "[round(age / 60)] minutes" : "[round(age / 3600)] hours"] old"
		. += "."

	/// Returns the snapshot ids behind the current rates, for receipts.
	proc/receipt_id()
		return "ECB [ecb ? ecb["id"] : "none"], CoinGecko [live ? live["id"] : "none"]"

	// ------------------------------------------------ fetching

	/// Fetches whatever is due in the background. Call it while someone looks at prices; it never waits.
	proc/poll(charts = FALSE)
		if (!cache_loaded) load_cache()
		if (!fetching) return
		collect()
		request("ecb", FX_ECB_URL)
		request("live", FX_LIVE_URL)
		if (charts)
			for (var/unit in list("eur", "rub", "xau"))
				request(unit, "[FX_LIVE_CHART_URL][unit]")
		watch()

	proc/request(feed, url)
		if (pending[feed] || (next_try[feed] && world.time < next_try[feed])) return
		// Counted before the answer, so a lost request also waits its turn.
		next_try[feed] = world.time + FX_RETRY
		var/list/headers = list("User-Agent" = "game-server/1.0", "Accept" = "*/*")
		if (feed != "ecb" && config && config.coingecko_api_key) headers["x-cg-demo-api-key"] = config.coingecko_api_key
		var/datum/http_request/R = new
		R.prepare(RUSTG_HTTP_METHOD_GET, url, "", headers)
		R.begin_async()
		pending[feed] = R

	/// Gives up a fetch that has not answered by the time its next try is due. Returns TRUE when it did.
	proc/expired(feed)
		if (world.time < next_try[feed]) return FALSE
		pending -= feed
		if (errors[feed] != "timed out") log_game("Exchange rates: [feed] fetch failed (timed out)")
		errors[feed] = "timed out"
		return TRUE

	proc/collect()
		for (var/feed in pending.Copy())
			var/datum/http_request/R = pending[feed]
			if (!R.is_complete())
				expired(feed)
				continue
			pending -= feed
			var/datum/http_response/answer = R.into_response()
			var/problem
			if (answer.error || answer.status_code != 200) problem = answer.status_code ? "status [answer.status_code]" : "no answer"
			else if (!receive(feed, answer.body)) problem = "no usable rates"
			if (problem)
				if (errors[feed] != problem) log_game("Exchange rates: [feed] fetch failed ([problem])")
				errors[feed] = problem
				continue
			errors -= feed
			next_try[feed] = world.time + (feed == "ecb" ? FX_ECB_EVERY : feed == "live" ? FX_LIVE_EVERY : FX_LIVE_CHART_EVERY)

	proc/receive(feed, body)
		var/fetched = time2text(world.realtime, "YYYY-MM-DD hh:mm:ss")
		if (feed == "ecb") return accept_ecb(parse_ecb(body, fetched))
		if (feed == "live") return accept_live(parse_live(body, fetched))
		var/list/prices = parse_chart(body)
		if (!prices) return FALSE
		chart_prices[feed] = prices
		build_live_history()
		return TRUE

	// Picks answers up even when nobody asks again. Stops by itself.
	proc/watch()
		if (checking || !pending.len) return
		checking = TRUE
		addtimer(CALLBACK(src, PROC_REF(watch_tick)), 20)

	proc/watch_tick()
		checking = FALSE
		collect()
		watch()

#undef FX_ECB_PROVIDER
#undef FX_ECB_URL
#undef FX_ECB_CACHE
#undef FX_ECB_FRESH_DAYS
#undef FX_ECB_MAX_DAYS
#undef FX_ECB_EVERY
#undef FX_LIVE_PROVIDER
#undef FX_LIVE_URL
#undef FX_LIVE_CHART_URL
#undef FX_LIVE_CACHE
#undef FX_LIVE_EVERY
#undef FX_LIVE_CHART_EVERY
#undef FX_LIVE_TRADE_AGE
#undef FX_LIVE_MAX_AGE
#undef FX_RETRY
#undef FX_GRAMS_PER_OUNCE
#undef FX_EPOCH
