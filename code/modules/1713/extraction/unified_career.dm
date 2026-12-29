// Unified "Forever Winter"-inspired dual career selector, shared Warzone Black Market
// ledger, and safehouse Water/Power reserve loop shared by EftSafehouseTerminal
// and DaggerShuttleTerminal.

#define WARZONE_RESERVE_MAX 100
#define WARZONE_RESERVE_DEFAULT 60
#define WARZONE_LEDGER_CAP 24

// ---------------------------------------------------------------------------
// 1. Dual Career / Staging Selector
// ---------------------------------------------------------------------------

/// Returns the static dual-career catalog shared by Hideout and Dagger Shuttle terminals.
/proc/warzone_career_catalog()
	var/static/list/catalog
	if (!catalog)
		catalog = list(
			list(
				"id" = "scav",
				"name" = "Scav / Mercenary (Hideout)",
				"short_label" = "Scav / Mercenary",
				"summary" = "Stealth looting, lower sensor signature, hidden sewer extracts, and Trader Tasks.",
				"perks" = list(
					"Lower AI sensor range (5 tiles)",
					"Hidden sewer and manhole extracts",
					"Hideout crafting and Trader Tasks")),
			list(
				"id" = "pilot",
				"name" = "Frontier Pilot (Dagger Shuttle)",
				"short_label" = "Frontier Pilot",
				"summary" = "4-Pilot Commando fireteam, Jumpkit mobility, orbital Titans, and mission contracts.",
				"perks" = list(
					"4-Pilot Commando fireteam",
					"Jumpkit and tactical rig",
					"Orbital Titans and mission contracts")))
	return catalog

/// Returns H's active warzone career ("scav" or "pilot"), reading optional profile P as fallback.
/proc/warzone_get_career(mob/living/human/H, list/P = null)
	if (istype(H) && (H.frontier_career in list("scav", "pilot")))
		return H.frontier_career
	if (islist(P) && (P["career"] in list("scav", "pilot")))
		return P["career"]
	return "scav"

/// Switches H's warzone career to "scav" or "pilot", resetting hostile flags at staging and
/// persisting the preference onto extraction session S when safe.
/proc/warzone_set_career(mob/living/human/H, career, datum/extraction_session/S = null)
	if (!istype(H) || !(career in list("scav", "pilot")))
		return FALSE
	H.frontier_career = career
	H.warzone_hostile_flag = FALSE
	if (S && islist(S.profile) && !S.transitioning && S.profile["state"] == "home")
		var/list/candidate = S.copy_profile()
		candidate["career"] = career
		S.commit(candidate)
	if (career == "scav")
		to_chat(H, SPAN_NOTICE("Career staged: Scav / Mercenary (Hideout). Lower sensor profile and hidden sewer extracts active."))
	else
		to_chat(H, SPAN_NOTICE("Career staged: Frontier Pilot (Dagger Shuttle). Commando fireteam, Jumpkit, and orbital Titans active."))
	return TRUE

/// Returns TGUI state payload for the Dual Career / Staging Selector.
/proc/warzone_career_tgui_data(mob/living/human/H, list/P = null)
	return list(
		"active_career" = warzone_get_career(H, P),
		"careers" = warzone_career_catalog())

// ---------------------------------------------------------------------------
// 2. Shared Warzone Black Market (lazy singleton ledger, NO eager global lists)
// ---------------------------------------------------------------------------

/// Returns the lazy singleton Shared Warzone Black Market ledger.
/proc/warzone_shared_market()
	RETURN_TYPE(/datum/warzone_shared_market)
	var/static/datum/warzone_shared_market/market
	if (!market)
		market = new
	return market

/datum/warzone_shared_market
	var/tmp/list/catalog
	var/tmp/list/stock
	var/tmp/list/ledger
	var/tmp/list/delivery_lockers

/datum/warzone_shared_market/New()
	..()
	catalog = list(
		"titan_battery" = list(
			"id" = "titan_battery",
			"name" = "Titan Battery",
			"category" = "Salvage",
			"type" = /obj/item/weapon/titan_battery,
			"buy_parts" = 2,
			"sell_parts" = 1,
			"buy_rub" = 3200,
			"sell_rub" = 2200,
			"initial_stock" = 2,
			"eft_storable" = FALSE,
			"desc" = "Pulled from Titans or battlefield wrecks. Restores shields, hull, and Core charge."),
		"workshop_part" = list(
			"id" = "workshop_part",
			"name" = "Salvaged Workshop Part",
			"category" = "Salvage",
			"type" = /obj/item/extraction_salvage,
			"buy_parts" = 1,
			"sell_parts" = 1,
			"buy_rub" = 1200,
			"sell_rub" = 900,
			"initial_stock" = 8,
			"eft_storable" = TRUE,
			"desc" = "Core crafting and black-market trade currency across Hideout and Dagger Shuttle."),
		"imc_intel" = list(
			"id" = "imc_intel",
			"name" = "IMC Recon Intel (Processor)",
			"category" = "Intel",
			"type" = /obj/item/extraction_valuable/processor,
			"buy_parts" = 3,
			"sell_parts" = 2,
			"buy_rub" = 4500,
			"sell_rub" = 3200,
			"initial_stock" = 2,
			"eft_storable" = TRUE,
			"desc" = "Recovered IMC telemetry chip prized by Frontier commanders and traders."),
		"frontier_intel" = list(
			"id" = "frontier_intel",
			"name" = "Frontier Combat Intel",
			"category" = "Intel",
			"type" = /obj/item/extraction_valuable/frontier_intel,
			"buy_parts" = 2,
			"sell_parts" = 2,
			"buy_rub" = 3800,
			"sell_rub" = 2800,
			"initial_stock" = 3,
			"eft_storable" = TRUE,
			"desc" = "Encrypted battlefield intel recovered from skirmish pods, Reapers, and Titans."),
		"weapon_mod_reddot" = list(
			"id" = "weapon_mod_reddot",
			"name" = "Red-Dot Optic Mod",
			"category" = "Mods",
			"type" = /obj/item/weapon/attachment/scope/adjustable/advanced/reddot,
			"buy_parts" = 3,
			"sell_parts" = 2,
			"buy_rub" = 5000,
			"sell_rub" = 3400,
			"initial_stock" = 2,
			"eft_storable" = TRUE,
			"desc" = "Compact optic attachment salvaged from skirmish loadouts."),
		"weapon_mod_silencer" = list(
			"id" = "weapon_mod_silencer",
			"name" = "Rifle Suppressor Mod",
			"category" = "Mods",
			"type" = /obj/item/weapon/attachment/silencer/rifle,
			"buy_parts" = 4,
			"sell_parts" = 2,
			"buy_rub" = 6500,
			"sell_rub" = 4200,
			"initial_stock" = 1,
			"eft_storable" = TRUE,
			"desc" = "Low-signature suppressor ideal for Scav stealth runs through interiors."),
		"fuel_cell" = list(
			"id" = "fuel_cell",
			"name" = "Shuttle Fuel Cell (+2 fuel)",
			"category" = "Shuttle",
			"type" = /obj/item/train_raid_fuel,
			"buy_parts" = 1,
			"sell_parts" = 1,
			"buy_rub" = 1500,
			"sell_rub" = 1000,
			"initial_stock" = 6,
			"eft_storable" = FALSE,
			"desc" = "Refuels the Dagger helm or tops up safehouse Power Reserve."),
		"lift_balloon" = list(
			"id" = "lift_balloon",
			"name" = "Lift Balloon",
			"category" = "Shuttle",
			"type" = /obj/item/train_raid_balloon,
			"buy_parts" = 1,
			"sell_parts" = 1,
			"buy_rub" = 1400,
			"sell_rub" = 950,
			"initial_stock" = 6,
			"eft_storable" = FALSE,
			"desc" = "Extracts one crate or item from the Hauler to shuttle stores."),
		"pass_coaches" = list(
			"id" = "pass_coaches",
			"name" = "Coaches Boarding Pass",
			"category" = "Shuttle",
			"type" = /obj/item/train_raid_pass/coaches,
			"buy_parts" = 3,
			"sell_parts" = 2,
			"buy_rub" = 4200,
			"sell_rub" = 2800,
			"initial_stock" = 3,
			"eft_storable" = FALSE,
			"desc" = "Clears lift balloons up to the crew coaches."),
		"pass_vault" = list(
			"id" = "pass_vault",
			"name" = "Vault Car Boarding Pass",
			"category" = "Shuttle",
			"type" = /obj/item/train_raid_pass/vault,
			"buy_parts" = 5,
			"sell_parts" = 3,
			"buy_rub" = 7200,
			"sell_rub" = 4800,
			"initial_stock" = 2,
			"eft_storable" = FALSE,
			"desc" = "Clears lift balloons up to the armoured vault car."),
		"water_can" = list(
			"id" = "water_can",
			"name" = "Clean Water Bottle (+20 reserve)",
			"category" = "Reserves",
			"type" = /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water,
			"buy_parts" = 1,
			"sell_parts" = 1,
			"buy_rub" = 600,
			"sell_rub" = 400,
			"initial_stock" = 6,
			"eft_storable" = TRUE,
			"desc" = "Purified water ration that can be turned in to refill safehouse Water Reserve."))
	stock = list()
	for (var/id in catalog)
		var/list/entry = catalog[id]
		stock[id] = entry["initial_stock"]
	ledger = list()

/// Returns the catalog entry for item_id, or null.
/datum/warzone_shared_market/proc/get_entry(item_id)
	if (!istext(item_id) || !islist(catalog))
		return null
	return catalog[item_id]

/// Returns current shared stock for item_id.
/datum/warzone_shared_market/proc/get_stock(item_id)
	if (!istext(item_id) || !islist(stock))
		return 0
	return max(0, stock[item_id] || 0)

/// Collects candidate tradeable items from H (carried, backpack) and optional extra_roots.
/datum/warzone_shared_market/proc/collect_items(mob/living/human/H, list/extra_roots = null)
	var/list/found = list()
	if (istype(H))
		for (var/obj/item/I in H.contents)
			found |= I
		if (istype(H.back, /obj/item/weapon/storage))
			for (var/obj/item/I in H.back.contents)
				found |= I
	if (islist(extra_roots))
		for (var/obj/item/I in extra_roots)
			found |= I
	return found

/// Counts uninsured, non-secure salvaged workshop parts available to H.
/datum/warzone_shared_market/proc/count_parts(mob/living/human/H, list/extra_roots = null)
	var/count = 0
	for (var/obj/item/extraction_salvage/S in collect_items(H, extra_roots))
		if (!S.extraction_insurance_token && !S.extraction_secure_stored)
			count++
	return count

/// Counts matching sellable items for item_id held by H or in extra_roots.
/datum/warzone_shared_market/proc/count_matching(mob/living/human/H, item_id, list/extra_roots = null)
	var/list/entry = get_entry(item_id)
	if (!entry)
		return 0
	var/target_path = entry["type"]
	var/count = 0
	for (var/obj/item/I in collect_items(H, extra_roots))
		if (istype(I, target_path) && !I.extraction_insurance_token && !I.extraction_secure_stored)
			count++
	return count

/// Finds one matching sellable item for item_id held by H or in extra_roots.
/datum/warzone_shared_market/proc/find_matching(mob/living/human/H, item_id, list/extra_roots = null)
	var/list/entry = get_entry(item_id)
	if (!entry)
		return null
	var/target_path = entry["type"]
	for (var/obj/item/I in collect_items(H, extra_roots))
		if (istype(I, target_path) && !I.extraction_insurance_token && !I.extraction_secure_stored)
			return I
	return null

/// Consumes cost salvaged workshop parts from H or extra_roots. Returns TRUE on success.
/datum/warzone_shared_market/proc/take_parts(mob/living/human/H, cost, list/extra_roots = null)
	if (!isnum(cost) || cost <= 0)
		return TRUE
	var/list/parts = list()
	for (var/obj/item/extraction_salvage/S in collect_items(H, extra_roots))
		if (!S.extraction_insurance_token && !S.extraction_secure_stored)
			parts += S
			if (parts.len >= cost)
				break
	if (parts.len < cost)
		return FALSE
	for (var/obj/item/extraction_salvage/S in parts)
		if (istype(H) && S.loc == H)
			H.unEquip(S, TRUE)
		qdel(S)
	return TRUE

/// Records a bounded transaction entry into the shared Black Market ledger.
/datum/warzone_shared_market/proc/record_tx(actor_name, kind, item_name, venue, note = "")
	LAZYINITLIST(ledger)
	var/list/tx = list(
		"actor" = actor_name || "Operator",
		"kind" = kind,
		"item" = item_name,
		"venue" = venue,
		"note" = note)
	ledger.Insert(1, list(tx))
	if (ledger.len > WARZONE_LEDGER_CAP)
		ledger.Cut(WARZONE_LEDGER_CAP + 1)

/// Buys one unit of item_id from the shared market using salvaged workshop parts.
/// When route_shuttle_locker is TRUE, Frontier/Titan gear routes to the player's Dagger delivery locker
/// so EFT Hideout stash serialization stays clean.
/datum/warzone_shared_market/proc/buy_with_parts(mob/living/human/H, item_id, list/extra_roots = null, venue = "Shared Market", atom/spawn_loc = null, route_shuttle_locker = FALSE)
	var/list/entry = get_entry(item_id)
	if (!istype(H) || !entry)
		to_chat(H, SPAN_WARNING("Unknown Warzone Black Market catalog entry."))
		return FALSE
	var/cur_stock = get_stock(item_id)
	if (cur_stock <= 0)
		to_chat(H, SPAN_WARNING("[entry["name"]] is currently out of stock. Sell salvage to restock the shared ledger."))
		return FALSE
	var/cost = entry["buy_parts"]
	var/have = count_parts(H, extra_roots)
	if (have < cost)
		to_chat(H, SPAN_WARNING("[entry["name"]] costs [cost] salvaged workshop part[cost == 1 ? "" : "s"] (have [have])."))
		return FALSE
	if (!take_parts(H, cost, extra_roots))
		return FALSE
	stock[item_id] = cur_stock - 1
	if (route_shuttle_locker && !entry["eft_storable"])
		queue_delivery(H, item_id)
		record_tx(H.real_name || H.name, "BUY", entry["name"], venue, "[cost] part[cost == 1 ? "" : "s"] (locker)")
		to_chat(H, SPAN_NOTICE("Purchased [entry["name"]] for [cost] salvaged workshop part[cost == 1 ? "" : "s"]. Sent to your Dagger Shuttle delivery locker."))
		return TRUE
	var/item_path = entry["type"]
	var/turf/dest = get_turf(spawn_loc ? spawn_loc : H)
	var/obj/item/spawned = new item_path(dest)
	spawned.should_save = FALSE
	H.put_in_hands(spawned)
	record_tx(H.real_name || H.name, "BUY", entry["name"], venue, "[cost] part[cost == 1 ? "" : "s"]")
	to_chat(H, SPAN_NOTICE("Purchased [entry["name"]] from the Shared Black Market for [cost] salvaged workshop part[cost == 1 ? "" : "s"]."))
	return TRUE

/// Returns the delivery locker key for H.
/datum/warzone_shared_market/proc/locker_key(mob/living/human/H)
	if (!istype(H))
		return ""
	return H.ckey ? H.ckey : "\ref[H]"

/// Queues a purchased Frontier/Titan item into H's Dagger delivery locker.
/datum/warzone_shared_market/proc/queue_delivery(mob/living/human/H, item_id)
	var/key = locker_key(H)
	if (!length(key))
		return FALSE
	LAZYINITLIST(delivery_lockers)
	var/list/pending = delivery_lockers[key]
	if (!islist(pending))
		pending = list()
	pending += item_id
	delivery_lockers[key] = pending
	return TRUE

/// Returns the count of pending Dagger delivery items queued for H.
/datum/warzone_shared_market/proc/pending_delivery_count(mob/living/human/H)
	var/key = locker_key(H)
	if (!length(key) || !islist(delivery_lockers))
		return 0
	var/list/pending = delivery_lockers[key]
	return islist(pending) ? pending.len : 0

/// Claims all pending Dagger delivery items for H at spawn_loc.
/datum/warzone_shared_market/proc/claim_deliveries(mob/living/human/H, atom/spawn_loc = null)
	var/key = locker_key(H)
	if (!length(key) || !islist(delivery_lockers))
		return 0
	var/list/pending = delivery_lockers[key]
	if (!islist(pending) || !pending.len)
		to_chat(H, SPAN_NOTICE("No pending Black Market deliveries in your Dagger locker."))
		return 0
	var/turf/dest = get_turf(spawn_loc ? spawn_loc : H)
	var/claimed = 0
	for (var/item_id in pending)
		var/list/entry = get_entry(item_id)
		if (!entry)
			continue
		var/item_path = entry["type"]
		var/obj/item/spawned = new item_path(dest)
		spawned.should_save = FALSE
		H.put_in_hands(spawned)
		claimed++
	delivery_lockers -= key
	to_chat(H, SPAN_NOTICE("Claimed [claimed] item[claimed == 1 ? "" : "s"] from your Dagger Shuttle Black Market locker."))
	return claimed

/// Sells one unit of item_id into the shared market, restocking it for both terminals.
/datum/warzone_shared_market/proc/sell_for_parts(mob/living/human/H, item_id, list/extra_roots = null, venue = "Shared Market", atom/spawn_loc = null)
	var/list/entry = get_entry(item_id)
	if (!istype(H) || !entry)
		to_chat(H, SPAN_WARNING("Unknown Warzone Black Market catalog entry."))
		return FALSE
	if (item_id == "workshop_part")
		to_chat(H, SPAN_WARNING("Deposit salvage items or trade other goods for parts."))
		return FALSE
	var/obj/item/target = find_matching(H, item_id, extra_roots)
	if (!target)
		to_chat(H, SPAN_WARNING("No [entry["name"]] found to sell."))
		return FALSE
	if (target.loc == H)
		H.unEquip(target, TRUE)
	qdel(target)
	stock[item_id] = get_stock(item_id) + 1
	var/payout = entry["sell_parts"]
	var/turf/dest = get_turf(spawn_loc ? spawn_loc : H)
	for (var/i in 1 to payout)
		var/obj/item/extraction_salvage/P = new(dest)
		P.should_save = FALSE
		H.put_in_hands(P)
	record_tx(H.real_name || H.name, "SELL", entry["name"], venue, "+[payout] part[payout == 1 ? "" : "s"]")
	to_chat(H, SPAN_NOTICE("Sold [entry["name"]] to the Shared Black Market for [payout] salvaged workshop part[payout == 1 ? "" : "s"]. Stock is now [stock[item_id]]."))
	return TRUE

/// Returns the compact legacy shuttle market_items list sourced from the shared catalog.
/datum/warzone_shared_market/proc/legacy_shuttle_items()
	var/list/items = list()
	for (var/id in list("fuel_cell", "lift_balloon", "pass_coaches", "pass_vault"))
		var/list/e = get_entry(id)
		if (e)
			items += list(list(
				"id" = e["id"],
				"name" = e["name"],
				"price" = e["buy_parts"],
				"desc" = e["desc"]))
	return items

/// Builds the TGUI payload for the Shared Warzone Black Market.
/datum/warzone_shared_market/proc/to_tgui_data(mob/living/human/H, list/extra_roots = null)
	var/list/entries = list()
	for (var/id in catalog)
		var/list/e = catalog[id]
		entries += list(list(
			"id" = e["id"],
			"name" = e["name"],
			"category" = e["category"],
			"desc" = e["desc"],
			"stock" = get_stock(id),
			"buy_parts" = e["buy_parts"],
			"sell_parts" = e["sell_parts"],
			"buy_rub" = e["buy_rub"],
			"sell_rub" = e["sell_rub"],
			"eft_storable" = !!e["eft_storable"],
			"can_sell" = (id == "workshop_part") ? 0 : count_matching(H, id, extra_roots)))
	var/list/recent = list()
	if (islist(ledger))
		for (var/i in 1 to min(6, ledger.len))
			recent += list(ledger[i])
	return list(
		"parts_available" = count_parts(H, extra_roots),
		"pending_deliveries" = pending_delivery_count(H),
		"entries" = entries,
		"ledger" = recent)

// ---------------------------------------------------------------------------
// 3. Forever Winter Water & Power Reserve
// ---------------------------------------------------------------------------

/// Lazy runtime store for Dagger shuttle Water/Power reserves keyed by shuttle/crew id.
/proc/warzone_shuttle_reserves_store()
	var/static/list/store
	if (!store)
		store = list()
	return store

/// Returns the current Water and Power reserve levels (0..100) for a profile P or shuttle_key.
/proc/warzone_get_reserves(list/P = null, shuttle_key = "")
	var/water = WARZONE_RESERVE_DEFAULT
	var/power = WARZONE_RESERVE_DEFAULT
	if (islist(P))
		if (isnum(P["water_reserve"]))
			water = clamp(round(P["water_reserve"]), 0, WARZONE_RESERVE_MAX)
		if (isnum(P["power_reserve"]))
			power = clamp(round(P["power_reserve"]), 0, WARZONE_RESERVE_MAX)
	else if (length(shuttle_key))
		var/list/store = warzone_shuttle_reserves_store()
		var/list/rec = store[shuttle_key]
		if (islist(rec))
			if (isnum(rec["water"]))
				water = clamp(round(rec["water"]), 0, WARZONE_RESERVE_MAX)
			if (isnum(rec["power"]))
				power = clamp(round(rec["power"]), 0, WARZONE_RESERVE_MAX)
	return list("water" = water, "power" = power, "max" = WARZONE_RESERVE_MAX)

/// Applies a delta to Water/Power reserves on profile S (if safe) and/or shuttle_key.
/proc/warzone_adjust_reserves(water_delta = 0, power_delta = 0, datum/extraction_session/S = null, shuttle_key = "")
	var/list/cur = warzone_get_reserves(S?.profile, shuttle_key)
	var/new_water = clamp(cur["water"] + round(water_delta), 0, WARZONE_RESERVE_MAX)
	var/new_power = clamp(cur["power"] + round(power_delta), 0, WARZONE_RESERVE_MAX)
	if (S && islist(S.profile) && !S.transitioning && S.profile["state"] == "home")
		var/list/candidate = S.copy_profile()
		candidate["water_reserve"] = new_water
		candidate["power_reserve"] = new_power
		S.commit(candidate)
	if (length(shuttle_key))
		var/list/store = warzone_shuttle_reserves_store()
		store[shuttle_key] = list("water" = new_water, "power" = new_power)
	return list("water" = new_water, "power" = new_power, "max" = WARZONE_RESERVE_MAX)

/// Returns the water reserve refill value for item I, or 0 if I is not a water supply item.
/proc/warzone_water_item_value(obj/item/I)
	if (!istype(I))
		return 0
	if (istype(I, /obj/item/weapon/reagent_containers/glass/barrel/water))
		return 40
	if (istype(I, /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water))
		return 20
	if (istype(I, /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water) || istype(I, /obj/item/weapon/reagent_containers/food/drinks/can/water))
		return 10
	return 0

/// Returns the power reserve refill value for item I, or 0 if I is not a fuel/power supply item.
/proc/warzone_power_item_value(obj/item/I)
	if (!istype(I))
		return 0
	if (istype(I, /obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline) || istype(I, /obj/item/weapon/reagent_containers/glass/barrel/jerrycan/diesel))
		return 40
	if (istype(I, /obj/item/weapon/reagent_containers/glass/barrel/jerrycan))
		if (I.reagents && (I.reagents.has_reagent("gasoline") || I.reagents.has_reagent("diesel")))
			return 40
		return 0
	if (istype(I, /obj/item/weapon/titan_battery))
		return 35
	if (istype(I, /obj/item/train_raid_fuel))
		return 25
	return 0

/// Consumes one carried/stashed water or power supply item to refill safehouse reserves.
/proc/warzone_turn_in_reserve_item(mob/living/human/H, kind, datum/extraction_session/S = null, list/extra_roots = null, shuttle_key = "")
	if (!istype(H) || !(kind in list("water", "power")))
		return FALSE
	var/list/cur = warzone_get_reserves(S?.profile, shuttle_key)
	var/current_val = (kind == "water") ? cur["water"] : cur["power"]
	if (current_val >= WARZONE_RESERVE_MAX)
		to_chat(H, SPAN_NOTICE("Safehouse [kind] reserve is already full ([WARZONE_RESERVE_MAX]/[WARZONE_RESERVE_MAX])."))
		return FALSE
	var/datum/warzone_shared_market/M = warzone_shared_market()
	for (var/obj/item/I in M.collect_items(H, extra_roots))
		if (I.extraction_insurance_token || I.extraction_secure_stored)
			continue
		var/gain = (kind == "water") ? warzone_water_item_value(I) : warzone_power_item_value(I)
		if (gain <= 0)
			continue
		var/label = I.name
		if (I.loc == H)
			H.unEquip(I, TRUE)
		qdel(I)
		var/list/updated = warzone_adjust_reserves((kind == "water") ? gain : 0, (kind == "power") ? gain : 0, S, shuttle_key)
		var/new_val = (kind == "water") ? updated["water"] : updated["power"]
		to_chat(H, SPAN_NOTICE("Turned in [label]: [kind] reserve is now [new_val]/[WARZONE_RESERVE_MAX] (+[gain])."))
		return TRUE
	to_chat(H, SPAN_WARNING(kind == "water" ? "No water barrel, bottle, or can found to turn in." : "No fuel barrel, jerrycan, fuel cell, or Titan battery found to turn in."))
	return FALSE

/// Emergency reserve recharge using 1 salvaged workshop part (+20 water or power).
/proc/warzone_recharge_reserve(mob/living/human/H, kind, datum/extraction_session/S = null, list/extra_roots = null, shuttle_key = "")
	if (!istype(H) || !(kind in list("water", "power")))
		return FALSE
	var/list/cur = warzone_get_reserves(S?.profile, shuttle_key)
	var/current_val = (kind == "water") ? cur["water"] : cur["power"]
	if (current_val >= WARZONE_RESERVE_MAX)
		to_chat(H, SPAN_NOTICE("Safehouse [kind] reserve is already full ([WARZONE_RESERVE_MAX]/[WARZONE_RESERVE_MAX])."))
		return FALSE
	var/datum/warzone_shared_market/M = warzone_shared_market()
	if (!M.take_parts(H, 1, extra_roots))
		to_chat(H, SPAN_WARNING("Emergency [kind] recharge requires 1 salvaged workshop part."))
		return FALSE
	var/list/updated = warzone_adjust_reserves((kind == "water") ? 20 : 0, (kind == "power") ? 20 : 0, S, shuttle_key)
	var/new_val = (kind == "water") ? updated["water"] : updated["power"]
	to_chat(H, SPAN_NOTICE("Recharged safehouse [kind] reserve to [new_val]/[WARZONE_RESERVE_MAX] using 1 salvaged workshop part."))
	return TRUE

/// Awards automatic Water/Power reserve top-ups when a player extracts barrels from a raid.
/proc/warzone_extract_reserve_bonus(mob/living/human/H, list/extracted_items, datum/extraction_session/S = null, shuttle_key = "")
	if (!islist(extracted_items))
		return list("water" = 0, "power" = 0)
	var/water_gain = 0
	var/power_gain = 0
	for (var/obj/item/I in extracted_items)
		water_gain += warzone_water_item_value(I)
		power_gain += warzone_power_item_value(I)
	if (water_gain > 0 || power_gain > 0)
		warzone_adjust_reserves(water_gain, power_gain, S, shuttle_key)
		if (istype(H))
			to_chat(H, SPAN_NOTICE("Extracted supplies topped up safehouse reserves: +[water_gain] water, +[power_gain] power."))
	return list("water" = water_gain, "power" = power_gain)

#undef WARZONE_RESERVE_MAX
#undef WARZONE_RESERVE_DEFAULT
#undef WARZONE_LEDGER_CAP
