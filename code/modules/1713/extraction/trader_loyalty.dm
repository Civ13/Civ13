// EFT Trader Loyalty Levels (LL1-LL4), barter trades, restock windows,
// Flea Market fee/filter/auction helpers, and Fence uninsured-loot resale.

/// Returns the LL1-LL4 thresholds (level, standing, spend in EUR base) for traders.
/proc/extraction_loyalty_thresholds()
	var/static/list/thresholds = list(
		list("ll" = 1, "level" = 1, "standing" = -100, "spend" = 0),
		list("ll" = 2, "level" = 10, "standing" = 15, "spend" = 2500),
		list("ll" = 3, "level" = 20, "standing" = 35, "spend" = 8000),
		list("ll" = 4, "level" = 30, "standing" = 60, "spend" = 20000))
	return thresholds

/// Returns the current Loyalty Level (1..4) of profile P with trader_id.
/proc/extraction_trader_loyalty_level(list/P, trader_id)
	if (!islist(P) || !istext(trader_id))
		return 1
	var/lvl = extraction_raid_level(P)
	var/rep = extraction_standing(P, trader_id)
	var/raw_spend = islist(P["trader_spend"]) ? P["trader_spend"][trader_id] : 0
	var/spend = isnum(raw_spend) ? raw_spend : (istext(raw_spend) ? (text2num(raw_spend) || 0) : 0)
	var/best = 1
	for (var/list/row in extraction_loyalty_thresholds())
		if (lvl >= row["level"] && rep >= row["standing"] && spend >= row["spend"])
			best = row["ll"]
	return best

/// Records base EUR spend with trader_id inside candidate profile P.
/proc/extraction_record_trader_spend(list/P, trader_id, base_eur)
	if (!islist(P) || !istext(trader_id) || !isnum(base_eur) || base_eur <= 0)
		return
	var/list/spend = islist(P["trader_spend"]) ? P["trader_spend"] : list()
	var/raw_cur = spend[trader_id]
	var/cur = isnum(raw_cur) ? raw_cur : (istext(raw_cur) ? (text2num(raw_cur) || 0) : 0)
	spend[trader_id] = min(10000000, cur + round(base_eur))
	P["trader_spend"] = spend

/// Returns minutes remaining until the next global trader restock window.
/proc/extraction_trader_restock_remaining()
	var/now = extraction_minutes_now()
	var/rem = EXTRACTION_TRADER_RESTOCK_MINUTES - (now % EXTRACTION_TRADER_RESTOCK_MINUTES)
	return rem <= 0 ? EXTRACTION_TRADER_RESTOCK_MINUTES : rem

/// Returns the current restock cycle index so stock counters reset automatically.
/proc/extraction_trader_restock_cycle()
	return round(extraction_minutes_now() / EXTRACTION_TRADER_RESTOCK_MINUTES)

/// Returns the table of trader barter offers gated by trader_id and Loyalty Level.
/proc/extraction_trader_barters()
	var/static/list/barters = list(
		"armourer_ak74m" = list(
			"trader" = "armourer", "ll" = 1, "label" = "AK-74M Rifle",
			"give" = list(/obj/item/extraction_salvage = 4),
			"give_text" = "4 workshop parts",
			"reward" = /obj/item/weapon/gun/projectile/submachinegun/ak74m,
			"stock" = 3),
		"armourer_svd" = list(
			"trader" = "armourer", "ll" = 3, "label" = "SVD Marksman Rifle",
			"give" = list(/obj/item/extraction_valuable/processor = 2, /obj/item/extraction_salvage = 4),
			"give_text" = "2 processors, 4 workshop parts",
			"reward" = /obj/item/weapon/gun/projectile/semiautomatic/svd,
			"stock" = 1),
		"importer_m4" = list(
			"trader" = "importer", "ll" = 2, "label" = "M4 Carbine",
			"give" = list(/obj/item/extraction_valuable/phone = 2),
			"give_text" = "2 smartphones",
			"reward" = /obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4,
			"stock" = 2),
		"medic_cms" = list(
			"trader" = "medic", "ll" = 1, "label" = "CMS Surgical Kit",
			"give" = list(/obj/item/stack/medical/bruise_pack/gauze = 3),
			"give_text" = "3 gauze rolls",
			"reward" = /obj/item/weapon/extraction_surgery/cms,
			"stock" = 4),
		"medic_surv12" = list(
			"trader" = "medic", "ll" = 3, "label" = "Surv12 Field Surgical Kit",
			"give" = list(/obj/item/extraction_valuable/memory = 2, /obj/item/stack/medical/splint = 2),
			"give_text" = "2 memory modules, 2 splints",
			"reward" = /obj/item/weapon/extraction_surgery/surv12,
			"stock" = 2),
		"medic_propital" = list(
			"trader" = "medic", "ll" = 2, "label" = "Propital Combat Injector",
			"give" = list(/obj/item/weapon/pill_pack = 2),
			"give_text" = "2 pill packs",
			"reward" = /obj/item/weapon/reagent_containers/syringe/autoinjector/propital,
			"stock" = 5),
		"quartermaster_beta" = list(
			"trader" = "quartermaster", "ll" = 2, "label" = "Beta Secure Container (2x3)",
			"give" = list(/obj/item/extraction_valuable/processor = 2, /obj/item/extraction_valuable/memory = 3),
			"give_text" = "2 processors, 3 memory modules",
			"reward" = /obj/item/weapon/extraction_secure_container/beta,
			"stock" = 1),
		"dealer_epsilon" = list(
			"trader" = "dealer", "ll" = 4, "label" = "Epsilon Secure Container (2x4)",
			"give" = list(/obj/item/extraction_valuable/graphics_card = 1, /obj/item/extraction_valuable/processor = 2),
			"give_text" = "1 graphics card, 2 processors",
			"reward" = /obj/item/weapon/extraction_secure_container/epsilon,
			"stock" = 1))
	return barters

/// Runtime stock tracker per restock cycle (lazy static, never persisted).
/proc/extraction_barter_stock_table()
	var/static/list/state = list("cycle" = -1, "used" = list())
	var/cycle = extraction_trader_restock_cycle()
	if (state["cycle"] != cycle)
		state["cycle"] = cycle
		state["used"] = list()
	return state["used"]

/// Returns remaining stock for barter_id in the current restock cycle.
/proc/extraction_barter_remaining(barter_id)
	var/list/spec = extraction_trader_barters()[barter_id]
	if (!spec)
		return 0
	var/list/used = extraction_barter_stock_table()
	return max(0, spec["stock"] - (used[barter_id] || 0))

/// Executes a trader barter from H's private home stash. Returns TRUE on success.
/obj/map_metadata/extraction_survival/proc/execute_trader_barter(mob/living/human/H, barter_id)
	if (!supply_access(H) || !istext(barter_id))
		return FALSE
	var/list/spec = extraction_trader_barters()[barter_id]
	if (!spec)
		return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/ll = extraction_trader_loyalty_level(S.profile, spec["trader"])
	if (ll < spec["ll"])
		to_chat(H, "Requires loyalty level [spec["ll"]] with [spec["trader"]].")
		return FALSE
	if (extraction_barter_remaining(barter_id) <= 0)
		to_chat(H, "Out of stock until the next trader restock.")
		return FALSE
	var/list/roots = home_roots(S)
	var/list/consumed = list()
	for (var/req_path in spec["give"])
		var/need = spec["give"][req_path]
		var/found = 0
		for (var/obj/item/I in roots)
			if (I in consumed)
				continue
			if (istype(I, req_path))
				consumed += I
				found++
				if (found >= need)
					break
		if (found < need)
			to_chat(H, "Missing barter items: need [spec["give_text"]].")
			return FALSE
	var/reward_path = spec["reward"]
	var/obj/item/reward = new reward_path(get_turf(S.house))
	codec.set_raid_provenance(reward, FALSE)
	reward.should_save = FALSE
	for (var/obj/item/I in consumed)
		if (I.loc == H)
			H.unEquip(I, TRUE)
		qdel(I)
	var/list/used = extraction_barter_stock_table()
	used[barter_id] = (used[barter_id] || 0) + 1
	var/list/candidate = S.copy_profile()
	extraction_record_trader_spend(candidate, spec["trader"], 150)
	S.commit(candidate)
	save_home(S)
	to_chat(H, "Barter complete: received [reward.name].")
	return TRUE

/// Calculates the Flea Market listing fee in roubles, penalizing extreme overpricing.
/proc/extraction_flea_fee(base_rub, ask_rub)
	if (!isnum(base_rub) || base_rub <= 0 || !isnum(ask_rub) || ask_rub <= 0)
		return 0
	var/ratio = ask_rub / base_rub
	var/multiplier = ratio > 1 ? (1 + (ratio - 1) * 0.85) : 1
	return max(100, round(ask_rub * (EXTRACTION_FLEA_FEE_PERCENT / 100) * multiplier))

/// Runtime Fence uninsured-loot resale pool (bounded to 24 rotating items).
/proc/extraction_fence_uninsured_pool()
	var/static/list/pool = list()
	return pool

/// Adds an uninsured item left behind on a dead PMC to Fence's rotating resale table.
/proc/extraction_fence_capture_uninsured(obj/item/I)
	if (!istype(I) || I.extraction_insurance_token)
		return FALSE
	var/list/pool = extraction_fence_uninsured_pool()
	if (pool.len >= 24)
		pool.Cut(1, 2)
	var/base_eur = 60
	var/list/worth = extraction_goods_values()["[I.type]"]
	if (islist(worth) && isnum(worth["value"]))
		base_eur = max(20, worth["value"])
	pool += list(list(
		"id" = "fence_[world.time]_[rand(1000, 9999)]",
		"name" = I.name,
		"type" = "[I.type]",
		"price_rub" = max(500, round(base_eur * 115)),
		"condition" = rand(55, 92)))
	return TRUE

/// Purchases an item from Fence's uninsured resale pool into H's safehouse.
/obj/map_metadata/extraction_survival/proc/buy_fence_uninsured(mob/living/human/H, offer_id)
	if (!supply_access(H) || !istext(offer_id))
		return FALSE
	var/list/pool = extraction_fence_uninsured_pool()
	var/list/found = null
	var/found_idx = 0
	for (var/i in 1 to pool.len)
		if (pool[i]["id"] == offer_id)
			found = pool[i]
			found_idx = i
			break
	if (!found)
		to_chat(H, "That item is no longer available from Fence.")
		return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/price = found["price_rub"]
	var/list/plan = money_payment(S, "RUB", price)
	if (!plan)
		to_chat(H, "Need [currency_text("RUB", price)] to buy [found["name"]].")
		return FALSE
	var/path = text2path(found["type"])
	if (!ispath(path, /obj/item))
		return FALSE
	if (!trader_commit(S, plan["take"], list(), list(), 0, null, plan["money"]))
		return FALSE
	var/obj/item/bought = new path(get_turf(S.house))
	codec.set_raid_provenance(bought, FALSE)
	bought.should_save = FALSE
	pool.Cut(found_idx, found_idx + 1)
	save_home(S)
	to_chat(H, "Purchased [bought.name] from Fence for [currency_text("RUB", price)].")
	return TRUE
