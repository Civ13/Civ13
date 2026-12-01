// Bounded game-only currency and fixed offers. Private account snapshots own
// both payment and product; external bot balances are never read or written.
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

/// Returns the game credit balance of session S, or 0 when none is set.
/obj/map_metadata/extraction_survival/proc/game_credits(datum/extraction_session/S)
	return isnull(S.profile["credits"]) ? 0 : S.profile["credits"]

/// Asks H to confirm buying offer for price game credits. Returns the chosen answer.
/obj/map_metadata/extraction_survival/proc/confirm_supplies(mob/living/human/H, offer, price)
	return WWinput(H, "Buy [offer] for [price] game credits? Items arrive in your private room. These credits are separate from Discord currency.", "Safe-house supplies", "Cancel", list("Buy", "Cancel")) == "Buy"

/// Turns a spare salvage item in H's home into game credits. Returns TRUE when the exchange happened.
/obj/map_metadata/extraction_survival/proc/exchange_salvage(mob/living/human/H)
	if (!supply_access(H) || !save_home(H.extraction_session)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (game_credits(S) > 999990) return FALSE
	var/obj/item/extraction_salvage/payment
	for (var/obj/item/extraction_salvage/I in home_roots(S))
		if (!I.extraction_insurance_token && !I.contents.len)
			payment = I
			break
	if (!payment) return FALSE
	var/list/candidate = S.copy_profile()
	var/list/remaining = list()
	var/found = FALSE
	for (var/list/entry in candidate["stash"])
		if (entry["id"] == payment.extraction_item_id) found = TRUE
		else remaining += list(entry)
	if (!found) return FALSE
	candidate["stash"] = remaining
	candidate["credits"] = game_credits(S) + 10
	if (!S.commit(candidate)) return FALSE
	if (payment.loc == H) H.unEquip(payment, TRUE)
	qdel(payment)
	to_chat(H, "One workshop part exchanged. Balance: [game_credits(S)] game credits.")
	return TRUE

/// Buys the catalog entry choice for H, paying game credits and delivering the item to their stash. Returns TRUE on success.
/obj/map_metadata/extraction_survival/proc/buy_supplies(mob/living/human/H, choice)
	if (!supply_access(H) || !save_home(H.extraction_session)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/list/offer = supply_catalog()[choice]
	if (!islist(offer) || S.profile["level"] < offer["level"] || game_credits(S) < offer["price"] || S.profile["stash"].len >= S.capacity()) return FALSE
	var/digest = md5(json_encode(S.profile))
	if (!confirm_supplies(H, choice, offer["price"]) || !supply_access(H) || md5(json_encode(S.profile)) != digest || json_encode(records(home_roots(S))) != json_encode(S.profile["stash"])) return FALSE
	S.transitioning = TRUE
	var/path = offer["type"]
	var/obj/item/product = new path(null, offer["material"])
	if (istype(product, /obj/item/stack)) product:amount = offer["amount"]
	var/list/entry = record_item(product)
	if (!entry || !codec.validate(entry["equipment"]))
		if (product) qdel(product)
		S.transitioning = FALSE
		return FALSE
	var/list/candidate = S.copy_profile()
	candidate["credits"] = game_credits(S) - offer["price"]
	candidate["stash"] += list(entry)
	if (!S.commit(candidate))
		qdel(product)
		S.transitioning = FALSE
		return FALSE
	// The complete product graph is committed before its original atoms appear.
	product.forceMove(get_turf(S.house))
	S.transitioning = FALSE
	to_chat(H, "[choice] delivered. Balance: [game_credits(S)] game credits.")
	return TRUE

/// Opens the supply menu for H to buy supplies or use the market.
/obj/map_metadata/extraction_survival/proc/manage_supplies(mob/living/human/H)
	if (!supply_access(H)) return
	var/choice = WWinput(H, "Balance: [game_credits(H.extraction_session)] game credits. Buy supplies or use the shared vendor and player market. House level gates advanced gear and fuel.", "Safe-house supplies", "Cancel", list("Market", "Buy", "Cancel"))
	if (!supply_access(H)) return
	if (choice == "Market") manage_native_market(H)
	else if (choice == "Buy")
		var/list/offers = supply_catalog()
		var/list/options = list()
		for (var/label in offers) options["[label] - [offers[label]["price"]] credits, house [offers[label]["level"]]"] = label
		var/selected = WWinput(H, "Choose supplies. The final price is confirmed before payment.", "Supply catalog", "Cancel", options + list("Cancel"))
		if (options[selected]) buy_supplies(H, options[selected])
