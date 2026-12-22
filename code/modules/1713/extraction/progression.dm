// Fixed supply offers, priced in roubles from a base value in euros. Private
// account snapshots own both payment and product; external bot balances are
// never read or written.
/// Returns the full list of supplies offered at the safe-house vendor, including those gated by house level.
/obj/map_metadata/extraction_survival/proc/supply_catalog()
	var/list/offers = basic_supply_catalog()
	offers["Glass sheets"] = list("type" = /obj/item/stack/material/glass, "amount" = 6, "price" = 20, "level" = 2)
	offers["Workshop cable"] = list("type" = /obj/item/stack/cable_coil, "amount" = 10, "price" = 30, "level" = 2)
	offers["Standard wheel"] = list("type" = /obj/item/extraction_wheel_crate, "price" = 40, "level" = 2)
	offers["Private generator kit"] = list("type" = /obj/item/extraction_generator_kit, "price" = 200, "level" = 2)
	offers["Carved planks"] = list("type" = /obj/item/stack/material/woodplank, "amount" = 10, "price" = 30, "level" = 1)
	offers["Copper sheets"] = list("type" = /obj/item/stack/material/copper, "amount" = 10, "price" = 40, "level" = 2)
	offers["Gold research stock"] = list("type" = /obj/item/stack/material/gold, "amount" = 5, "price" = 150, "level" = 3)
	offers["Kevlar fabric"] = list("type" = /obj/item/stack/material/kevlar, "amount" = 10, "price" = 100, "level" = 3)
	return offers

/// Returns the basic list of supplies offered by the safe-house vendor, keyed by label.
/obj/map_metadata/extraction_survival/proc/basic_supply_catalog()
	return list("Wooden handle" = list("type" = /obj/item/weapon/material/handle, "price" = 10, "level" = 1), "Iron pickaxe head" = list("type" = /obj/item/weapon/material/part/pickaxe, "material" = "iron", "price" = 20, "level" = 1), "Iron shovel head" = list("type" = /obj/item/weapon/material/part/shovel, "material" = "iron", "price" = 20, "level" = 1), "Iron hatchet head" = list("type" = /obj/item/weapon/material/part/axehead/hatchet, "material" = "iron", "price" = 20, "level" = 1), "Cloth bundle" = list("type" = /obj/item/stack/material/cloth, "amount" = 10, "price" = 20, "level" = 1), "Binding cord" = list("type" = /obj/item/stack/material/rope, "amount" = 10, "price" = 20, "level" = 1), "Steel sheets" = list("type" = /obj/item/stack/material/steel, "amount" = 10, "price" = 30, "level" = 2), "Wood bundle" = list("type" = /obj/item/stack/material/wood, "amount" = 10, "price" = 10, "level" = 1), "AKM rifle" = list("type" = /obj/item/weapon/gun/projectile/submachinegun/ak47, "price" = 120, "level" = 2), "AKM magazine" = list("type" = /obj/item/ammo_magazine/ak47, "price" = 20, "level" = 1), "M9 magazine" = list("type" = /obj/item/ammo_magazine/m9beretta, "price" = 10, "level" = 1), "PASGT helmet" = list("type" = /obj/item/clothing/head/helmet/modern/pasgt, "price" = 50, "level" = 2), "Carrier vest" = list("type" = /obj/item/clothing/accessory/armor/nomads/pcarrierblack, "price" = 80, "level" = 2), "Gasoline jerrycan" = list("type" = /obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline, "price" = 30, "level" = 2))

/// Returns TRUE when H is conscious, at home and next to their house, so they may use the supply terminal.
/obj/map_metadata/extraction_survival/proc/supply_access(mob/living/human/H)
	if (!owned(H) || H.stat != CONSCIOUS) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	return !S.transitioning && S.profile["state"] == "home" && S.house && H.z == S.house.z && H.Adjacent(S.house)

/// Returns the unpaid market credits of session S, or 0 when none are set. settle_credits() pays them out in roubles.
/obj/map_metadata/extraction_survival/proc/game_credits(datum/extraction_session/S)
	return isnull(S.profile["credits"]) ? 0 : S.profile["credits"]

/// Asks H to confirm buying offer for a price in roubles. Returns TRUE when accepted.
/obj/map_metadata/extraction_survival/proc/confirm_supplies(mob/living/human/H, offer, price)
	return WWinput(H, "Buy [offer] for [currency_text("RUB", price)]? It is delivered to your room.", "Safe-house supplies", "Cancel", list("Buy", "Cancel")) == "Buy"

/// Sells a spare workshop part in H's home for roubles. Returns TRUE when the exchange happened.
/obj/map_metadata/extraction_survival/proc/exchange_salvage(mob/living/human/H)
	if (!trader_ready(H)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/pay = exchange_rates.payout("RUB", 10)
	if (!pay)
		to_chat(H, "There is no rouble price to pay you at yet. Try again shortly.")
		return FALSE
	var/obj/item/extraction_salvage/payment
	for (var/obj/item/extraction_salvage/I in home_roots(S))
		if (!I.extraction_insurance_token && !I.contents.len)
			payment = I
			break
	if (!payment) return FALSE
	if (!trader_commit(S, list(), list(payment), list(), 0, null, list("RUB" = pay))) return FALSE
	to_chat(H, "One workshop part sold for [currency_text("RUB", pay)].")
	return TRUE

/// Buys the catalog entry choice for H, paid in roubles. Returns TRUE on success.
/obj/map_metadata/extraction_survival/proc/buy_supplies(mob/living/human/H, choice)
	var/list/offer = supply_catalog()[choice]
	if (!islist(offer) || !trader_ready(H)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/price = exchange_rates.charge("RUB", offer["price"])
	if (!price || S.profile["level"] < offer["level"]) return FALSE
	if (!money_payment(S, "RUB", price))
		to_chat(H, "[choice] costs [currency_text("RUB", price)]. You have [currency_text("RUB", money_total(S, "RUB"))].")
		return FALSE
	var/digest = md5(json_encode(S.profile))
	var/expires = world.time + 2 MINUTES
	if (!confirm_supplies(H, choice, price) || !trader_still_valid(H, digest, expires)) return FALSE
	if (!trader_deliver(S, offer, price, "RUB"))
		to_chat(H, "Make space in your stash first.")
		return FALSE
	trade_receipt(S, "supplies", "bought [choice] for [currency_text("RUB", price)]")
	to_chat(H, "[choice] delivered. You have [currency_text("RUB", money_total(S, "RUB"))] left.")
	return TRUE

/// Opens the supply menu for H to buy supplies, sell workshop parts or use the market.
/obj/map_metadata/extraction_survival/proc/manage_supplies(mob/living/human/H)
	if (!supply_access(H)) return
	exchange_rates.poll()
	if (!trader_ready(H)) return
	var/part = exchange_rates.payout("RUB", 10)
	if (!part)
		to_chat(H, "The supply terminal has no rouble prices yet. Try again shortly. [exchange_rates.describe()]")
		return
	var/list/actions = list("Buy" = "Buy", "Sell a workshop part for [currency_text("RUB", part)]" = "Sell", "Market" = "Market")
	var/choice = actions[WWinput(H, "[money_summary(H.extraction_session)] Supplies are sold for roubles; a higher house level unlocks better gear and fuel. The market trades with the vendor and other players. [exchange_rates.describe()]", "Safe-house supplies", "Cancel", actions + list("Cancel"))]
	if (!supply_access(H)) return
	if (choice == "Market") manage_native_market(H)
	else if (choice == "Sell")
		if (!exchange_salvage(H)) to_chat(H, "You have no spare workshop part in your room.")
	else if (choice == "Buy")
		var/list/offers = supply_catalog()
		var/list/options = list()
		for (var/label in offers)
			var/price = exchange_rates.charge("RUB", offers[label]["price"])
			if (price) options["[label] - [currency_text("RUB", price)], house level [offers[label]["level"]]"] = label
		var/selected = WWinput(H, "Choose supplies. You confirm the price before paying.", "Supply catalog", "Cancel", options + list("Cancel"))
		if (options[selected]) buy_supplies(H, options[selected])
