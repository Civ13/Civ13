// Server-local callers share economic planning and the actual conservation
// journal. This response adapter has no transport, linking or enabled spool.
// The journal settles in account credits (one euro of base value each); players
// see and handle roubles, moved in and out of credits around each trade.
/datum/extraction_ipc_service/native_market
	New()
		..(null)
		key = extraction_sha256("localquote\n\ref[src]\n[world.realtime]\n[rand(1, 1000000)]")
	response(list/request, status, reason, list/data)
		return list("request_id" = request["request_id"], "request_digest" = request["request_digest"], "actor_owner" = request["actor_owner"], "action" = request["action"], "status" = status, "reason" = reason, "data" = islist(data) ? data : list())

/datum/extraction_native_market_offer
	var/owner
	var/list/request
	var/list/candidate = list("quotes" = list())
	var/list/result
	var/datum/extraction_ipc_service/native_market/adapter = new
	var/used = FALSE

/// Builds a trade quote for the selected items in payload and returns the offer datum, or null when the player cannot trade or the quote fails.
/obj/map_metadata/extraction_survival/proc/native_market_quote(mob/living/human/H, list/payload)
	if (!extraction_market_payload_valid(payload) || !supply_access(H) || !save_home(H.extraction_session)) return null
	var/datum/extraction_session/S = H.extraction_session
	var/datum/extraction_ipc_economy/economy = new(accounts)
	if (!economy.ready()) return null
	var/datum/extraction_native_market_offer/offer = new
	offer.owner = S.owner
	var/id = "native:[S.owner]:[S.profile["revision"]]:\ref[offer]"
	offer.request = list("request_id" = id, "request_digest" = extraction_sha256(id), "actor_owner" = S.owner, "action" = "trade.quote", "payload" = json_decode(json_encode(payload)))
	offer.result = economy.quote(offer.adapter, offer.request, offer.candidate, S.profile, extraction_ipc_now())
	return offer

/// Confirms a previously quoted market offer for H and commits the trade. Returns the result list, or null when the offer is unusable.
/obj/map_metadata/extraction_survival/proc/native_market_confirm(mob/living/human/H, datum/extraction_native_market_offer/offer)
	if (!supply_access(H) || !offer || offer.used || offer.owner != H.extraction_session.owner || offer.result?["reason"] != "quote_created") return null
	var/datum/extraction_session/S = H.extraction_session
	var/list/actual = records(home_roots(S))
	var/list/garage = garage_snapshot(S)
	if (!actual || isnull(garage) || json_encode(actual) != json_encode(S.profile["stash"]) || json_encode(garage) != json_encode(S.profile["garage"])) return list("status" = "rejected", "reason" = "stale_equipment", "data" = list())
	var/list/current = json_decode(json_encode(S.profile))
	var/list/data = offer.result["data"]
	var/list/request = json_decode(json_encode(offer.request))
	request["request_id"] = "[request["request_id"]]:confirm"
	request["request_digest"] = extraction_sha256(request["request_id"])
	request["action"] = data["confirm_action"]
	request["payload"] = list("confirmation_token" = data["confirmation_token"])
	// The modal review has finished. No yielding between retirement and submit.
	S.transitioning = TRUE
	for (var/obj/item/I in home_roots(S))
		if (I.loc == H) H.unEquip(I, TRUE)
	if (!release(S, FALSE, FALSE))
		S.transitioning = FALSE
		return null
	offer.used = TRUE
	var/datum/extraction_ipc_economy/economy = new(accounts)
	var/list/result = economy.confirm(offer.adapter, request, offer.candidate, current, extraction_ipc_now())
	if (!admit(H))
		to_chat(H, "Your market result is [result?["status"]]: [result?["reason"]]. Your private storage is frozen until staff sort it out.")
		return result
	to_chat(H, "Market result [result?["status"]]: [result?["reason"]]. Receipt [request["request_id"]].")
	return result

/// Returns one page of the market catalog for H, or null when H cannot reach the terminal or page is invalid.
/obj/map_metadata/extraction_survival/proc/native_market_catalog(mob/living/human/H, page = 0)
	if (!supply_access(H) || !isnum(page) || page < 0 || page > 15 || round(page) != page) return null
	var/datum/extraction_ipc_economy/economy = new(accounts)
	var/datum/extraction_ipc_service/native_market/adapter = new
	return economy.market_catalog(adapter, list("payload" = list("page" = page)), H.extraction_session.profile)

/// Returns the saved receipt for request_id as a list, or null when none exists or H lacks terminal access.
/obj/map_metadata/extraction_survival/proc/native_market_status(mob/living/human/H, request_id)
	if (!supply_access(H) || !istext(request_id) || length(request_id) > 256) return null
	var/list/receipt = H.extraction_session.profile["bot_receipts"]?[extraction_sha256(request_id)]
	return islist(receipt) ? json_decode(json_encode(receipt)) : null

/// Prompts H to pick up to sixteen stash items for the market. Returns the chosen item ids, or null when cancelled.
/obj/map_metadata/extraction_survival/proc/choose_market_items(mob/living/human/H, require_fir)
	var/datum/extraction_ipc_economy/economy = new(accounts)
	var/list/options = list()
	for (var/list/entry in H.extraction_session.profile["stash"])
		if (!economy.eligible(entry, require_fir) || !economy.price(entry)) continue
		var/obj/item/prototype = text2path(entry["equipment"]["nodes"][1]["type"])
		options["[initial(prototype.name)] - [entry["id"]], [currency_text("RUB", exchange_rates.payout("RUB", economy.price(entry) * (require_fir ? 2 : 1)))]"] = entry["id"]
	var/list/selected = list()
	while (options.len && selected.len < 16)
		var/choice = WWinput(H, "Pick up to sixteen items. [require_fir ? "Listings require found-in-raid gear." : "The vendor has a limited treasury."]", "Market items", "Cancel", options + list("Review quote", "Cancel"))
		if (!supply_access(H) || choice == "Cancel") return null
		if (choice == "Review quote") break
		if (!options[choice]) return null
		selected += options[choice]
		options -= choice
	return selected.len ? selected : null

// A purchase is paid in roubles. They become the credits the
// journal settles in just before the quote, and go back if the sale falls through.
/// Requests a quote for payload, shows its price to H in roubles and commits it on confirmation. Returns TRUE when the trade was committed.
/obj/map_metadata/extraction_survival/proc/review_native_market(mob/living/human/H, list/payload, price = 0)
	var/paid = 0
	if (payload["sale_kind"] == "player_purchase")
		if (!trader_ready(H) || !isnum(price) || price < 1) return FALSE
		// Credits still waiting for a payout would be spent by the purchase.
		if (game_credits(H.extraction_session))
			to_chat(H, "Money from the market is still on its way. Try again shortly.")
			return FALSE
		paid = exchange_rates.charge("RUB", price)
		var/list/plan = paid ? money_payment(H.extraction_session, "RUB", paid) : null
		if (!plan)
			to_chat(H, paid ? "That costs [currency_text("RUB", paid)]. You have [currency_text("RUB", money_total(H.extraction_session, "RUB"))]." : "The market has no rouble prices yet. Try again shortly.")
			return FALSE
		if (!trader_commit(H.extraction_session, plan["take"], list(), list(), price, null, plan["money"])) return FALSE
	. = finish_native_market(H, payload, paid)
	// Sales pay out now. A purchase that fell through gets its exact roubles back.
	if (owned(H) && save_home(H.extraction_session)) settle_credits(H.extraction_session, . ? 0 : paid)

/// Shows a market quote to H and commits it on confirmation. Returns TRUE when the trade was committed.
/obj/map_metadata/extraction_survival/proc/finish_native_market(mob/living/human/H, list/payload, paid)
	var/datum/extraction_native_market_offer/offer = native_market_quote(H, payload)
	if (!offer?.result) return FALSE
	if (offer.result["reason"] != "quote_created")
		to_chat(H, "Market quote [offer.result["status"]]: [offer.result["reason"]].")
		return FALSE
	var/list/data = offer.result["data"]
	var/roubles = currency_text("RUB", paid ? paid : exchange_rates.payout("RUB", data["price"]["amount"]))
	var/list/questions = list("trade.confirm" = "Sell [data["item_ids"].len] item\s to the vendor for [roubles]?", "market.list" = "List [data["item_ids"].len] item\s for [roubles]?", "market.buy" = "Buy this listing for [roubles]?", "market.cancel" = "Take this listing back?")
	if (!confirm_market(H, "[questions[data["confirm_action"]]] This quote holds until [data["expires_at"]]. Your gear is put away and brought back while the trade settles.")) return FALSE
	var/list/result = native_market_confirm(H, offer)
	if (!result) to_chat(H, "Market confirmation rejected; check terminal access and quote freshness.")
	return result?["status"] == "committed"

/// Asks H to confirm a market trade. Returns TRUE when accepted.
/obj/map_metadata/extraction_survival/proc/confirm_market(mob/living/human/H, text)
	return WWinput(H, text, "Market quote", "Cancel", list("Confirm", "Cancel")) == "Confirm"

/// Opens the market menu for H to sell gear, list gear, browse listings or inspect a receipt. Returns TRUE when an action completed.
/obj/map_metadata/extraction_survival/proc/manage_native_market(mob/living/human/H)
	if (!supply_access(H) || !save_home(H.extraction_session)) return FALSE
	if (!exchange_rates.rate("RUB"))
		to_chat(H, "The market has no rouble prices yet. Try again shortly.")
		return FALSE
	var/choice = WWinput(H, "Sell gear to the vendor, list found-in-raid gear for other players, browse listings or inspect a saved receipt. Online counterparties are busy until their private equipment is released.", "Safe-house market", "Cancel", list("Sell to vendor", "List gear", "Browse listings", "Inspect receipt", "Cancel"))
	if (!supply_access(H)) return FALSE
	if (choice in list("Sell to vendor", "List gear"))
		var/list/ids = choose_market_items(H, choice == "List gear")
		if (!ids) return FALSE
		return review_native_market(H, list("sale_kind" = choice == "List gear" ? "player_listing" : "server_buyback", "item_ids" = ids))
	if (choice == "Inspect receipt")
		var/list/options = list()
		for (var/id in H.extraction_session.profile["bot_receipts"])
			var/list/receipt = H.extraction_session.profile["bot_receipts"][id]
			options["[receipt["request_id"]]"] = receipt["request_id"]
		var/selected = WWinput(H, "Choose a receipt. An unfinished trade must be settled before another one.", "Market receipts", "Cancel", options + list("Cancel"))
		var/list/receipt = options[selected] ? native_market_status(H, options[selected]) : null
		if (receipt) to_chat(H, "Receipt [receipt["request_id"]]: [receipt["status"]], [receipt["reason"]].")
		return !!receipt
	if (choice != "Browse listings") return FALSE
	var/page = 0
	while (page <= 15 && supply_access(H))
		var/list/catalog = native_market_catalog(H, page)
		if (catalog?["status"] != "committed")
			to_chat(H, "Market catalog unavailable: [catalog?["reason"]].")
			return FALSE
		var/list/options = list()
		for (var/list/listing in catalog["data"]["listings"])
			options["[listing["listing_id"]] - [currency_text("RUB", exchange_rates.charge("RUB", listing["price"]["amount"]))], [listing["item_count"]] items"] = listing["listing_id"]
		var/list/navigation = list("Cancel")
		if (!isnull(catalog["data"]["next_page"])) navigation += "Next page"
		var/selected = WWinput(H, "Choose a listing to buy or cancel your own listing. Page [page + 1].", "Player listings", "Cancel", options + navigation)
		if (!supply_access(H)) return FALSE
		if (selected == "Next page")
			page = catalog["data"]["next_page"]
			continue
		if (!options[selected]) return FALSE
		var/price = 0
		for (var/list/listing in catalog["data"]["listings"])
			if (listing["listing_id"] != options[selected]) continue
			price = listing["price"]["amount"]
			for (var/list/projection in listing["roots"])
				if (islist(projection["root"])) to_chat(H, stash_node_text(projection["root"]))
		var/action = WWinput(H, "Buy this listing, or cancel it if you own it. The server checks ownership and price before payment.", "Listing action", "Cancel", list("Buy", "Cancel own listing", "Cancel"))
		if (!supply_access(H) || !(action in list("Buy", "Cancel own listing"))) return FALSE
		return review_native_market(H, list("sale_kind" = action == "Buy" ? "player_purchase" : "listing_cancel", "listing_id" = options[selected]), price)
	return FALSE
