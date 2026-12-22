// Extraction money and specialist traders. Traders deal in real currencies at
// real exchange rates (code/modules/1713/exchange_rates.dm), as required by
// docs/extraction-economy-contract.md ("Real-world currency valuation").
//
// Prices are written as base values in euros. Credit mapping
// civ13.extraction.credit-base.v1: one account credit is one euro of base value.
// Credits only settle the shared market; players are paid and pay in roubles.
// Trader spreads and the exchange fee are separate from the recorded rate.

#define EXTRACTION_CREDIT_BASE "civ13.extraction.credit-base.v1"
#define EXTRACTION_TRADE_QUOTE_LIFETIME 1200
// Largest single trade in euros of base value, and the largest whole amount of
// any currency (a 32-bit float still counts ones exactly up to 16 million).
#define EXTRACTION_TRADE_MAX_BASE 50000
#define EXTRACTION_MONEY_MAX 10000000

var/datum/extraction_trade_policy/extraction_trader_policy = new

// Explicit allowlist: item type -> currency and face value of one item.
// Stack count multiplies the face value; sprites never do. A Bitcoin coin holds
// 10,000 millionths (0.01 BTC).
/// Returns the cached table of money item types with their currency and face value.
/proc/extraction_currency_notes()
	var/static/list/notes = currency_traders_notes_table()
	return notes

/// Builds the table of money item types with their currency and face value.
/proc/currency_traders_notes_table()
	return list(
		/obj/item/stack/money/european/britpound = list("currency" = "GBP", "face" = 1),
		/obj/item/stack/money/european/britpound5 = list("currency" = "GBP", "face" = 5),
		/obj/item/stack/money/european/britpound10 = list("currency" = "GBP", "face" = 10),
		/obj/item/stack/money/european/britpound20 = list("currency" = "GBP", "face" = 20),
		/obj/item/stack/money/european/britpound50 = list("currency" = "GBP", "face" = 50),
		/obj/item/stack/money/european/euro = list("currency" = "EUR", "face" = 1),
		/obj/item/stack/money/european/euro2 = list("currency" = "EUR", "face" = 2),
		/obj/item/stack/money/european/euro5 = list("currency" = "EUR", "face" = 5),
		/obj/item/stack/money/european/euro10 = list("currency" = "EUR", "face" = 10),
		/obj/item/stack/money/european/euro20 = list("currency" = "EUR", "face" = 20),
		/obj/item/stack/money/european/euro50 = list("currency" = "EUR", "face" = 50),
		/obj/item/stack/money/european/euro100 = list("currency" = "EUR", "face" = 100),
		/obj/item/stack/money/european/euro200 = list("currency" = "EUR", "face" = 200),
		/obj/item/stack/money/european/euro500 = list("currency" = "EUR", "face" = 500),
		/obj/item/stack/money/modern/usd1 = list("currency" = "USD", "face" = 1),
		/obj/item/stack/money/modern/usd5 = list("currency" = "USD", "face" = 5),
		/obj/item/stack/money/modern/usd10 = list("currency" = "USD", "face" = 10),
		/obj/item/stack/money/modern/usd20 = list("currency" = "USD", "face" = 20),
		/obj/item/stack/money/modern/usd50 = list("currency" = "USD", "face" = 50),
		/obj/item/stack/money/modern/usd100 = list("currency" = "USD", "face" = 100),
		/obj/item/stack/money/modern/rub10 = list("currency" = "RUB", "face" = 10),
		/obj/item/stack/money/modern/rub50 = list("currency" = "RUB", "face" = 50),
		/obj/item/stack/money/modern/rub100 = list("currency" = "RUB", "face" = 100),
		/obj/item/stack/money/modern/rub500 = list("currency" = "RUB", "face" = 500),
		/obj/item/stack/money/modern/rub1000 = list("currency" = "RUB", "face" = 1000),
		/obj/item/stack/money/modern/rub5000 = list("currency" = "RUB", "face" = 5000),
		/obj/item/stack/money/modern/gold = list("currency" = "XAU", "face" = 1),
		/obj/item/stack/money/modern/bitcoin = list("currency" = "BTC", "face" = 10000))

/// Returns the total face value of note stack I, or 0 if it is not a banknote.
/proc/extraction_note_face(obj/item/I)
	if (!istype(I, /obj/item/stack)) return 0
	var/list/spec = extraction_currency_notes()[I.type]
	if (!spec) return 0
	var/obj/item/stack/S = I
	return S.amount * spec["face"]

// New note stacks worth exactly `total`, largest notes first, outside the world.
/// Returns a list of banknote items totalling total in currency, or null when the total is invalid.
/proc/extraction_make_notes(currency, total)
	. = list()
	if (!isnum(total) || total < 0 || total > EXTRACTION_MONEY_MAX || round(total) != total) return null
	var/list/faces = list()
	var/list/notes = extraction_currency_notes()
	for (var/path in notes)
		if (notes[path]["currency"] == currency) faces[path] = notes[path]["face"]
	while (total > 0)
		var/best
		for (var/path in faces)
			if (faces[path] <= total && (!best || faces[path] > faces[best])) best = path
		if (!best) return null
		var/count = min(500, round(total / faces[best]))
		var/obj/item/stack/S = new best(null, count, FALSE)
		S.amount = count
		. += S
		total -= count * faces[best]

// Which notes to hand over for `price`: smallest notes first, whole notes only.
// Returns list("take" = list(note = count), "paid" = face, "change" = face) or null.
/// Plans which banknote stacks to spend to pay price. Returns the plan, or null when it cannot be paid.
/proc/extraction_payment_plan(list/notes, price)
	if (!isnum(price) || price < 1 || price > EXTRACTION_MONEY_MAX || round(price) != price) return null
	var/list/sorted = list()
	for (var/obj/item/stack/S in notes)
		var/list/spec = extraction_currency_notes()[S.type]
		if (!spec || S.amount < 1) continue
		var/position = sorted.len + 1
		for (var/i in 1 to sorted.len)
			var/obj/item/stack/other = sorted[i]
			if (extraction_currency_notes()[other.type]["face"] > spec["face"])
				position = i
				break
		sorted.Insert(position, S)
	var/list/take = list()
	var/remaining = price
	for (var/obj/item/stack/S in sorted)
		if (remaining <= 0) break
		var/face = extraction_currency_notes()[S.type]["face"]
		var/count = min(S.amount, -round(-remaining / face))
		take[S] = count
		remaining -= count * face
	if (remaining > 0) return null
	return list("take" = take, "paid" = price - remaining, "change" = -remaining)

// Trader table. Prices are base values in euros; the traders charge the converted
// amount rounded up, and pay rounded down.
/// Returns the cached table of specialist traders.
/proc/extraction_specialist_traders()
	var/static/list/traders = currency_traders_traders_table()
	return traders

/// Builds the table of specialist traders with their stock, prices and accepted currencies.
/proc/currency_traders_traders_table()
	return list(
		"armourer" = list("name" = "Armourer", "policy" = "armorer", "takes" = list("EUR"), "pays" = list("EUR"), "spread_bps" = 5000,
			"about" = "Russian guns, magazines and grenades. Buys guns, magazines and armour. Euros only.",
			"stock" = list(
				list("label" = "AKM magazine", "type" = /obj/item/ammo_magazine/ak47, "price" = 20, "level" = 1),
				list("label" = "AKM rifle", "type" = /obj/item/weapon/gun/projectile/submachinegun/ak47, "price" = 120, "level" = 2),
				list("label" = "Makarov magazine", "type" = /obj/item/ammo_magazine/makarov, "price" = 8, "level" = 1),
				list("label" = "Makarov pistol", "type" = /obj/item/weapon/gun/projectile/pistol/makarov, "price" = 60, "level" = 1),
				list("label" = "MP-443 magazine", "type" = /obj/item/ammo_magazine/mp443, "price" = 12, "level" = 1),
				list("label" = "MP-443 pistol", "type" = /obj/item/weapon/gun/projectile/pistol/mp443, "price" = 95, "level" = 1),
				list("label" = "SKS clip", "type" = /obj/item/ammo_magazine/sks, "price" = 10, "level" = 1),
				list("label" = "SKS rifle", "type" = /obj/item/weapon/gun/projectile/semiautomatic/sks, "price" = 90, "level" = 1),
				list("label" = "AK-74M magazine", "type" = /obj/item/ammo_magazine/ak74/ak74m, "price" = 22, "level" = 1),
				list("label" = "AK-74M rifle", "type" = /obj/item/weapon/gun/projectile/submachinegun/ak74m, "price" = 175, "level" = 2),
				list("label" = "SVD magazine", "type" = /obj/item/ammo_magazine/svd, "price" = 32, "level" = 3),
				list("label" = "SVD rifle", "type" = /obj/item/weapon/gun/projectile/semiautomatic/svd, "price" = 400, "level" = 3),
				list("label" = "PSO-1 sight", "type" = /obj/item/weapon/attachment/scope/adjustable/sniper_scope/pso1, "price" = 180, "level" = 3),
				list("label" = "RDG-2 smoke grenade", "type" = /obj/item/weapon/grenade/smokebomb/rdg2, "price" = 16, "level" = 1),
				list("label" = "RGD-5 grenade", "type" = /obj/item/weapon/grenade/coldwar/rgd5, "price" = 36, "level" = 2),
				list("label" = "F1 grenade", "type" = /obj/item/weapon/grenade/modern/f1, "price" = 40, "level" = 2),
				list("label" = "SSh-68 helmet", "type" = /obj/item/clothing/head/helmet/modern/ssh_68, "price" = 24, "level" = 1),
				list("label" = "6B5 vest", "type" = /obj/item/clothing/accessory/armor/coldwar/plates/b5, "price" = 120, "level" = 3),
				list("label" = "RGO impact grenade", "type" = /obj/item/weapon/grenade/modern/impact/rgo, "price" = 60, "level" = 2, "standing" = 15))),
		"importer" = list("name" = "Importer", "policy" = "armorer", "takes" = list("USD"), "pays" = list("USD"), "spread_bps" = 5000,
			"about" = "Western guns, sights, grenades and armour. Buys guns, magazines and armour. US dollars only.",
			"stock" = list(
				list("label" = "M9 magazine", "type" = /obj/item/ammo_magazine/m9beretta, "price" = 10, "level" = 1),
				list("label" = "M9 pistol", "type" = /obj/item/weapon/gun/projectile/pistol/m9beretta, "price" = 80, "level" = 1),
				list("label" = "PASGT helmet", "type" = /obj/item/clothing/head/helmet/modern/pasgt, "price" = 50, "level" = 2),
				list("label" = "Carrier vest", "type" = /obj/item/clothing/accessory/armor/nomads/pcarrierblack, "price" = 80, "level" = 2),
				list("label" = "Red dot sight", "type" = /obj/item/weapon/attachment/scope/adjustable/advanced/reddot, "price" = 120, "level" = 2),
				list("label" = "Glock 17 magazine", "type" = /obj/item/ammo_magazine/glock17, "price" = 12, "level" = 1),
				list("label" = "Glock 17 pistol", "type" = /obj/item/weapon/gun/projectile/pistol/glock17, "price" = 105, "level" = 1),
				list("label" = "Box of buckshot", "type" = /obj/item/ammo_magazine/shellbox, "price" = 24, "level" = 1),
				list("label" = "Box of slugs", "type" = /obj/item/ammo_magazine/shellbox/slug, "price" = 28, "level" = 2),
				list("label" = "Remington 870 shotgun", "type" = /obj/item/weapon/gun/projectile/shotgun/pump/remington870, "price" = 130, "level" = 1),
				list("label" = "MP5 magazine", "type" = /obj/item/ammo_magazine/mp40/mp5, "price" = 18, "level" = 2),
				list("label" = "MP5 submachine gun", "type" = /obj/item/weapon/gun/projectile/submachinegun/mp40/mp5, "price" = 200, "level" = 2),
				list("label" = "M16 magazine", "type" = /obj/item/ammo_magazine/m16, "price" = 26, "level" = 2),
				list("label" = "M4 carbine", "type" = /obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4, "price" = 250, "level" = 3),
				list("label" = "Holographic sight", "type" = /obj/item/weapon/attachment/scope/adjustable/advanced/holographic, "price" = 140, "level" = 2),
				list("label" = "ACOG sight", "type" = /obj/item/weapon/attachment/scope/adjustable/sniper_scope/acog, "price" = 240, "level" = 3),
				list("label" = "Foregrip", "type" = /obj/item/weapon/attachment/under/foregrip, "price" = 40, "level" = 1),
				list("label" = "Weapon light", "type" = /obj/item/weapon/attachment/under/weapon_light, "price" = 40, "level" = 1),
				list("label" = "Pistol silencer", "type" = /obj/item/weapon/attachment/silencer/pistol, "price" = 90, "level" = 2),
				list("label" = "Rifle silencer", "type" = /obj/item/weapon/attachment/silencer/rifle, "price" = 160, "level" = 3),
				list("label" = "M18 smoke grenade", "type" = /obj/item/weapon/grenade/smokebomb/m18smoke, "price" = 20, "level" = 1),
				list("label" = "M84 stun grenade", "type" = /obj/item/weapon/grenade/flashbang/m84, "price" = 36, "level" = 2),
				list("label" = "M67 grenade", "type" = /obj/item/weapon/grenade/coldwar/m67, "price" = 44, "level" = 3),
				list("label" = "ACH helmet", "type" = /obj/item/clothing/head/helmet/modern/ach, "price" = 70, "level" = 3),
				list("label" = "Night vision sight", "type" = /obj/item/weapon/attachment/scope/adjustable/advanced/nvs, "price" = 500, "level" = 3, "standing" = 20))),
		"quartermaster" = list("name" = "Quartermaster", "policy" = "quartermaster", "takes" = list("GBP"), "pays" = list("GBP"), "spread_bps" = 5000,
			"about" = "Tools, building materials, food and bags. Buys those and armour. Pounds only.",
			"stock" = list(
				list("label" = "Wooden handle", "type" = /obj/item/weapon/material/handle, "price" = 10, "level" = 1),
				list("label" = "Iron pickaxe head", "type" = /obj/item/weapon/material/part/pickaxe, "material" = "iron", "price" = 20, "level" = 1),
				list("label" = "Iron shovel head", "type" = /obj/item/weapon/material/part/shovel, "material" = "iron", "price" = 20, "level" = 1),
				list("label" = "Wood bundle", "type" = /obj/item/stack/material/wood, "amount" = 10, "price" = 12, "level" = 1),
				list("label" = "Cloth bundle", "type" = /obj/item/stack/material/cloth, "amount" = 10, "price" = 20, "level" = 1),
				list("label" = "Binding cord", "type" = /obj/item/stack/material/rope, "amount" = 10, "price" = 20, "level" = 1),
				list("label" = "Steel sheets", "type" = /obj/item/stack/material/steel, "amount" = 10, "price" = 30, "level" = 2),
				list("label" = "Kevlar fabric", "type" = /obj/item/stack/material/kevlar, "amount" = 10, "price" = 100, "level" = 3),
				list("label" = "Flashlight", "type" = /obj/item/flashlight, "price" = 10, "level" = 1),
				list("label" = "Rice", "type" = /obj/item/weapon/reagent_containers/food/snacks/rice, "price" = 2, "level" = 1),
				list("label" = "Dried meat", "type" = /obj/item/weapon/reagent_containers/food/snacks/driedmeat, "price" = 4, "level" = 1),
				list("label" = "Can of water", "type" = /obj/item/weapon/reagent_containers/food/drinks/can/water, "price" = 4, "level" = 1),
				list("label" = "Large bottle of water", "type" = /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water, "price" = 8, "level" = 1),
				list("label" = "British ration pack", "type" = /obj/item/weapon/reagent_containers/food/snacks/MRE/generic/british, "price" = 14, "level" = 1),
				list("label" = "Civilian backpack", "type" = /obj/item/weapon/storage/backpack/civbag, "price" = 24, "level" = 1),
				list("label" = "Duffel bag", "type" = /obj/item/weapon/storage/backpack/duffel, "price" = 30, "level" = 1),
				list("label" = "Rucksack", "type" = /obj/item/weapon/storage/backpack/rucksack, "price" = 40, "level" = 2))),
		"medic" = list("name" = "Medic", "policy" = "medic", "takes" = list("RUB", "EUR"), "pays" = list("RUB"), "spread_bps" = 5000,
			"about" = "Bandages, painkillers and injectors. Buys unused medicine. Takes roubles or euros, pays in roubles.",
			"stock" = list(
				list("label" = "Cloth bandages", "type" = /obj/item/stack/medical/bruise_pack/bint, "amount" = 5, "price" = 15, "level" = 1),
				list("label" = "Splints", "type" = /obj/item/stack/medical/splint, "amount" = 2, "price" = 20, "level" = 1),
				list("label" = "Gauze", "type" = /obj/item/stack/medical/bruise_pack/gauze, "amount" = 5, "price" = 20, "level" = 1),
				list("label" = "Burn kits", "type" = /obj/item/stack/medical/advanced/ointment, "amount" = 5, "price" = 40, "level" = 1),
				list("label" = "Trauma kits", "type" = /obj/item/stack/medical/advanced/bruise_pack, "amount" = 5, "price" = 40, "level" = 2),
				list("label" = "Paracetamol pack", "type" = /obj/item/weapon/pill_pack/paracetamol, "price" = 25, "level" = 1),
				list("label" = "Tramadol pack", "type" = /obj/item/weapon/pill_pack/tramadol, "price" = 50, "level" = 2),
				list("label" = "Penicillin syringe", "type" = /obj/item/weapon/reagent_containers/syringe/penicillin, "price" = 16, "level" = 1),
				list("label" = "Morphine injector", "type" = /obj/item/weapon/reagent_containers/syringe/autoinjector/morphine, "price" = 24, "level" = 2),
				list("label" = "Adrenaline injector", "type" = /obj/item/weapon/reagent_containers/syringe/autoinjector/adrenaline, "price" = 24, "level" = 2),
				list("label" = "Clotting injector", "type" = /obj/item/weapon/reagent_containers/syringe/autoinjector/clotting, "price" = 28, "level" = 2),
				list("label" = "First-aid kit", "type" = /obj/item/weapon/storage/firstaid/ifak, "price" = 150, "level" = 2),
				list("label" = "Combat stimulant syringe", "type" = /obj/item/weapon/reagent_containers/syringe/combat, "price" = 50, "level" = 2, "standing" = 20))),
		"dealer" = list("name" = "Valuables dealer", "policy" = "dealer", "takes" = list(), "pays" = list("EUR", "USD"), "spread_bps" = 6000,
			"about" = "Buys electronics, watches, jewellery and dog tags, in euros or dollars.",
			"stock" = list()),
		"collector" = list("name" = "Gold collector", "policy" = null, "takes" = list("XAU"), "pays" = list(), "spread_bps" = 0,
			"about" = "Sells better gear than your house level allows elsewhere, for gold coins.",
			"stock" = list(
				list("label" = "Carrier vest", "type" = /obj/item/clothing/accessory/armor/nomads/pcarrierblack, "price" = 105, "level" = 1),
				list("label" = "Kevlar fabric", "type" = /obj/item/stack/material/kevlar, "amount" = 10, "price" = 200, "level" = 1),
				list("label" = "AKM rifle", "type" = /obj/item/weapon/gun/projectile/submachinegun/ak47, "price" = 210, "level" = 1))),
		"fence" = list("name" = "Fence", "policy" = "fence", "takes" = list("RUB"), "pays" = list("RUB", "EUR", "USD", "GBP"), "spread_bps" = 10000,
			"about" = "Buys anything cheaply, in roubles, euros, dollars or pounds. Sells to people Scavs trust.",
			"stock" = list(
				list("label" = "Secure room key", "type" = /obj/item/weapon/key/extraction_room, "price" = 60, "level" = 1, "standing" = 15),
				list("label" = "Skorpion magazine", "type" = /obj/item/ammo_magazine/skorpion, "price" = 16, "level" = 1, "standing" = 10),
				list("label" = "AKM rifle", "type" = /obj/item/weapon/gun/projectile/submachinegun/ak47, "price" = 115, "level" = 1, "standing" = 30))))

// Full-condition base value of one stock entry as the trader policy sees it.
/// Creates the item described by a trader stock entry and returns it.
/proc/extraction_trader_product(list/entry)
	var/path = entry["type"]
	var/obj/item/I = new path(null, entry["material"])
	if (istype(I, /obj/item/stack)) I:amount = entry["amount"]
	return I

/// Asks H to accept or cancel a trade. Returns TRUE when accepted.
/obj/map_metadata/extraction_survival/proc/confirm_trade(mob/living/human/H, title, text)
	return WWinput(H, text, title, "Cancel", list("Accept", "Cancel")) == "Accept"

/// Returns the money stacks in the session's home that are in the given currency and not insured or locked away.
/obj/map_metadata/extraction_survival/proc/money_roots(datum/extraction_session/S, currency)
	. = list()
	for (var/obj/item/stack/I in home_roots(S))
		var/list/spec = extraction_currency_notes()[I.type]
		if (spec && spec["currency"] == currency && !I.extraction_insurance_token && !I.extraction_secure_stored) . += I

// Money at home is notes and coins lying in the room plus a cash box in the
// account ("money" in the profile, currency -> amount), which takes no stash
// space. Payments use both; change and earnings go into the box.
/// Returns what session S has of the given currency in their cash box.
/obj/map_metadata/extraction_survival/proc/cash_box(datum/extraction_session/S, currency)
	var/list/money = S.profile["money"]
	return islist(money) && money[currency] ? money[currency] : 0

/// Returns what session S can spend of the given currency at home.
/obj/map_metadata/extraction_survival/proc/money_total(datum/extraction_session/S, currency)
	. = cash_box(S, currency)
	for (var/obj/item/I in money_roots(S, currency))
		. += extraction_note_face(I)

// Returns list("take" = stack -> count, "money" = currency -> change of the box) or null.
/// Plans how session S pays an amount from the cash box and then from loose money. Returns the plan, or null when they cannot.
/obj/map_metadata/extraction_survival/proc/money_payment(datum/extraction_session/S, currency, amount)
	if (!isnum(amount) || amount < 1 || round(amount) != amount) return null
	var/boxed = min(amount, cash_box(S, currency))
	if (boxed == amount) return list("take" = list(), "money" = list("[currency]" = -amount))
	var/list/plan = extraction_payment_plan(money_roots(S, currency), amount - boxed)
	return plan ? list("take" = plan["take"], "money" = list("[currency]" = plan["change"] - boxed)) : null

// What `trader_id` pays for `I`, as base value (euros), or 0 if refused.
/// Returns the base price trader_id offers for item I, or 0 if they will not buy it.
/obj/map_metadata/extraction_survival/proc/trader_base_offer(trader_id, obj/item/I, desk = 0)
	var/list/trader = extraction_specialist_traders()[trader_id]
	if (!trader || !length(trader["pays"]) || !I || I.extraction_insurance_token || I.extraction_secure_stored || extraction_currency_notes()[I.type]) return 0
	var/list/graph = codec.encode(I, FALSE, FALSE)
	if (!graph || !codec.validate(graph)) return 0
	var/total = 0
	for (var/list/node in graph["nodes"])
		if (node["insurance_token"]) return 0
		if (extraction_goods_built_in(node)) continue
		var/value = extraction_trader_policy.value(node, trader["policy"])
		if (!value) return 0
		total += value
	if (total > EXTRACTION_TRADE_MAX_BASE) return 0
	// A safe-house contacts desk adds 5% of the value per level.
	return round(total * (trader["spread_bps"] + desk * 500) / 10000)

// Commits one trade as a single account snapshot, then changes the world to match.
// take: stack -> count handed over; sold: items given up; given: new items;
// credits: delta; fields: other profile fields to set; money: currency -> change
// of the cash box.
/// Commits a trade for session S, removing taken and sold items, adding given items and changing credits and the cash box. Returns FALSE on failure.
/obj/map_metadata/extraction_survival/proc/trader_commit(datum/extraction_session/S, list/take, list/sold, list/given, credits = 0, list/fields, list/money)
	var/list/candidate = S.copy_profile()
	var/list/removed = list()
	var/list/replaced = list()
	for (var/obj/item/stack/note in take)
		if (take[note] >= note.amount)
			removed[note.extraction_item_id] = TRUE
			continue
		// Record the stack as it will be, pile sprite included.
		var/old = note.amount
		note.amount -= take[note]
		note.update_icon()
		var/list/entry = record_item(note)
		note.amount = old
		note.update_icon()
		if (!entry) return FALSE
		replaced[note.extraction_item_id] = entry
	for (var/obj/item/I in sold)
		removed[I.extraction_item_id] = TRUE
	var/list/stash = list()
	var/list/found = list()
	for (var/list/entry in candidate["stash"])
		if (removed[entry["id"]])
			found[entry["id"]] = TRUE
			continue
		if (replaced[entry["id"]])
			found[entry["id"]] = TRUE
			stash += list(replaced[entry["id"]])
		else stash += list(entry)
	if (found.len != removed.len + replaced.len) return FALSE
	for (var/obj/item/I in given)
		var/list/entry = record_item(I)
		if (!entry || !codec.validate(entry["equipment"])) return FALSE
		stash += list(entry)
	var/balance = game_credits(S) + credits
	if (balance < 0 || balance > 1000000) return FALSE
	candidate["stash"] = stash
	candidate["credits"] = balance
	for (var/key in fields)
		candidate[key] = fields[key]
	var/list/box = islist(candidate["money"]) ? candidate["money"] : list()
	for (var/currency in money)
		box[currency] += money[currency]
		if (!box[currency]) box -= currency
	candidate["money"] = box
	if (!extraction_money_valid(candidate) || stash.len > extraction_profile_capacity(candidate)) return FALSE
	S.transitioning = TRUE
	if (!S.commit(candidate))
		S.transitioning = FALSE
		return FALSE
	// The snapshot is durable; now make the room match it.
	var/mob/living/human/H = S.body
	for (var/obj/item/stack/note in take)
		if (take[note] >= note.amount)
			if (note.loc == H) H.unEquip(note, TRUE)
			qdel(note)
		else
			note.amount -= take[note]
			note.update_icon()
	for (var/obj/item/I in sold)
		if (I.loc == H) H.unEquip(I, TRUE)
		qdel(I)
	for (var/obj/item/I in given)
		I.forceMove(get_turf(S.house))
	S.transitioning = FALSE
	return TRUE

// Account credits come from the shared market and from accounts saved before
// roubles were used. They are paid out in roubles as soon as there is a rate;
// exact pays back a sum taken for a purchase that fell through.
/// Pays S's account credits into their cash box in roubles. Returns FALSE when that has to wait.
/obj/map_metadata/extraction_survival/proc/settle_credits(datum/extraction_session/S, exact = 0)
	var/owed = exact ? game_credits(S) : min(game_credits(S), EXTRACTION_TRADE_MAX_BASE)
	if (owed < 1) return TRUE
	var/pay = exact ? exact : exchange_rates.payout("RUB", owed)
	if (!pay || !trader_commit(S, list(), list(), list(), -owed, null, list("RUB" = pay))) return FALSE
	to_chat(S.body, "[currency_text("RUB", pay)] from your market account [exact ? "went back into" : "arrived in"] your cash box.")
	return TRUE

/// Logs a receipt of the trade text for session S with trader_id.
/obj/map_metadata/extraction_survival/proc/trade_receipt(datum/extraction_session/S, trader_id, text)
	log_game("EXTRACTION TRADE: [S.owner] with [trader_id]: [text]; [EXTRACTION_CREDIT_BASE]; rates [exchange_rates.receipt_id()]")

/// Saves H's home and pays out waiting credits. Returns TRUE when H can trade.
/obj/map_metadata/extraction_survival/proc/trader_ready(mob/living/human/H)
	if (!supply_access(H) || !save_home(H.extraction_session)) return FALSE
	settle_credits(H.extraction_session)
	return TRUE

/// Returns TRUE when nothing in H's account or home changed since a quote and it has not expired. The quoted price stands even if rates moved.
/obj/map_metadata/extraction_survival/proc/trader_still_valid(mob/living/human/H, digest, expires)
	var/datum/extraction_session/S = H.extraction_session
	return supply_access(H) && world.time <= expires && md5(json_encode(S.profile)) == digest && json_encode(records(home_roots(S))) == json_encode(S.profile["stash"])

/// Returns text showing the base value in euros and the rate behind a price, or nothing for euros.
/proc/extraction_rate_text(currency, euros)
	if (currency == "EUR") return ""
	var/rate = currency_price_text(currency, 1 / exchange_rates.rate(currency))
	return " (€[fixed_number(euros, 2)] at [rate] [currency == "RUB" ? "roubles" : "a [real_currencies()[currency]["one"]]"])"

/// Takes price from session S and delivers the product described by entry, as one account snapshot. Returns FALSE on failure.
/obj/map_metadata/extraction_survival/proc/trader_deliver(datum/extraction_session/S, list/entry, price, currency)
	var/list/plan = money_payment(S, currency, price)
	if (!plan) return FALSE
	var/obj/item/product = extraction_trader_product(entry)
	if (trader_commit(S, plan["take"], list(), list(product), 0, null, plan["money"])) return TRUE
	qdel(product)
	return FALSE

/// Has H buy the stock item at index from trader_id, paying in currency. Returns FALSE on failure.
/obj/map_metadata/extraction_survival/proc/trader_buy(mob/living/human/H, trader_id, index, currency)
	var/list/trader = extraction_specialist_traders()[trader_id]
	if (!trader || !(currency in trader["takes"]) || !isnum(index) || index < 1 || index > length(trader["stock"]) || !trader_ready(H)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/list/entry = trader["stock"][index]
	if (S.profile["level"] < entry["level"]) return FALSE
	if (extraction_standing(S.profile, trader_id) < entry["standing"]) return FALSE
	var/discount = extraction_trader_discount(S.profile, trader_id)
	var/base_price = entry["price"] * (100 - discount) / 100
	var/price = exchange_rates.charge(currency, base_price)
	if (!price)
		to_chat(H, "The [lowertext(trader["name"])] has no exchange rate to price that with yet. Try again shortly.")
		return FALSE
	if (!money_payment(S, currency, price))
		to_chat(H, "That costs [currency_text(currency, price)]. You have [currency_text(currency, money_total(S, currency))].")
		return FALSE
	var/digest = md5(json_encode(S.profile))
	var/expires = world.time + EXTRACTION_TRADE_QUOTE_LIFETIME
	var/text = "[entry["label"]] for [currency_text(currency, price)][extraction_rate_text(currency, base_price)][discount ? ", with [discount]% off" : ""]. This price holds for two minutes."
	if (!confirm_trade(H, trader["name"], text) || !trader_still_valid(H, digest, expires)) return FALSE
	if (!trader_deliver(S, entry, price, currency))
		to_chat(H, "Make space in your stash first.")
		return FALSE
	trade_receipt(S, trader_id, "bought [entry["label"]] for [currency_text(currency, price)]")
	to_chat(H, "[entry["label"]] delivered to your room for [currency_text(currency, price)].")
	return TRUE

/// Has H sell item I to trader_id for currency. Returns FALSE on failure.
/obj/map_metadata/extraction_survival/proc/trader_sell(mob/living/human/H, trader_id, obj/item/I, currency)
	var/list/trader = extraction_specialist_traders()[trader_id]
	if (!trader || !(currency in trader["pays"]) || !trader_ready(H)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (!(I in home_roots(S))) return FALSE
	var/desk = extraction_room_level(S.profile, "contacts")
	var/base = trader_base_offer(trader_id, I, desk)
	var/pay = base < 1 ? 0 : exchange_rates.payout(currency, base)
	if (!pay) return FALSE
	var/digest = md5(json_encode(S.profile))
	var/expires = world.time + EXTRACTION_TRADE_QUOTE_LIFETIME
	var/text = "The [lowertext(trader["name"])] offers [currency_text(currency, pay)] for [I][extraction_rate_text(currency, base)][desk ? ", with [desk * 5]% of its value added for your contacts desk" : ""]. This offer holds for two minutes."
	if (!confirm_trade(H, trader["name"], text) || !trader_still_valid(H, digest, expires) || !(I in home_roots(S)) || trader_base_offer(trader_id, I, desk) != base) return FALSE
	if (!trader_commit(S, list(), list(I), list(), 0, null, list("[currency]" = pay))) return FALSE
	trade_receipt(S, trader_id, "sold for [currency_text(currency, pay)]")
	to_chat(H, "Sold for [currency_text(currency, pay)]. The money is in your cash box.")
	return TRUE

/// Returns a line listing the money session S has at home.
/obj/map_metadata/extraction_survival/proc/money_summary(datum/extraction_session/S)
	var/list/held = list()
	for (var/currency in real_currencies())
		var/total = money_total(S, currency)
		if (total) held += currency_text(currency, total)
	return held.len ? "You have [english_list(held)]." : "You have no money."

/// Asks H to pick one of the given currencies, or returns the only one without asking.
/obj/map_metadata/extraction_survival/proc/choose_currency(mob/living/human/H, list/currencies, prompt)
	if (currencies.len == 1) return currencies[1]
	var/list/options = list()
	for (var/currency in currencies)
		options[real_currencies()[currency]["name"]] = currency
	return options[WWinput(H, prompt, "Currency", "Cancel", options + list("Cancel"))]

/// Opens the trader menu for H.
/obj/map_metadata/extraction_survival/proc/manage_traders(mob/living/human/H)
	if (!supply_access(H)) return
	exchange_rates.poll()
	if (!trader_ready(H)) return
	var/datum/extraction_session/S = H.extraction_session
	var/list/traders = extraction_specialist_traders()
	var/list/names = list()
	for (var/id in traders)
		names["[traders[id]["name"]]: [traders[id]["about"]]"] = id
	var/wallet = money_summary(S)
	var/trader_id = names[WWinput(H, "[wallet] [exchange_rates.describe()]", "Traders", "Cancel", names + list("Cancel"))]
	if (!trader_id || !supply_access(H)) return
	var/list/trader = traders[trader_id]
	var/list/actions = list()
	if (length(trader["stock"])) actions += "Buy"
	if (length(trader["pays"])) actions += "Sell"
	for (var/id in extraction_tasks())
		if (extraction_tasks()[id]["trader"] == trader_id) actions |= "Tasks"
	var/action = WWinput(H, "[trader["about"]] [wallet]", trader["name"], "Cancel", actions + list("Cancel"))
	if (!supply_access(H)) return
	var/desk = extraction_room_level(S.profile, "contacts")
	switch (action)
		if ("Tasks") manage_tasks(H, trader_id)
		if ("Buy")
			var/currency = choose_currency(H, trader["takes"], "Pay in which currency?")
			if (!currency) return
			var/list/options = list()
			var/list/stock = trader["stock"]
			for (var/i in 1 to stock.len)
				var/list/entry = stock[i]
				var/price = exchange_rates.charge(currency, entry["price"] * (100 - extraction_trader_discount(S.profile, trader_id)) / 100)
				if (price && S.profile["level"] >= entry["level"] && extraction_standing(S.profile, trader_id) >= entry["standing"]) options["[entry["label"]] - [currency_text(currency, price)]"] = i
			if (!options.len)
				to_chat(H, "The [lowertext(trader["name"])] has nothing to sell you right now. [exchange_rates.describe()]")
				return
			var/index = options[WWinput(H, "Choose what to buy. You confirm the price before paying.", trader["name"], "Cancel", options + list("Cancel"))]
			if (index) trader_buy(H, trader_id, index, currency)
		if ("Sell")
			var/currency = choose_currency(H, trader["pays"], "Be paid in which currency?")
			if (!currency) return
			if (!exchange_rates.rate(currency))
				to_chat(H, "The [lowertext(trader["name"])] has no exchange rate for that yet. Try again shortly.")
				return
			var/list/options = list()
			for (var/obj/item/I in home_roots(S))
				var/base = trader_base_offer(trader_id, I, desk)
				var/pay = base ? exchange_rates.payout(currency, base) : 0
				if (pay) options["[I] - [currency_text(currency, pay)]"] = I
			if (!options.len)
				to_chat(H, "The [lowertext(trader["name"])] wants nothing in your room. Empty your bags first; insured and secure items are never bought.")
				return
			var/obj/item/I = options[WWinput(H, "Choose what to sell. You confirm the offer before the sale.", trader["name"], "Cancel", options + list("Cancel"))]
			if (I) trader_sell(H, trader_id, I, currency)

#undef EXTRACTION_CREDIT_BASE
#undef EXTRACTION_TRADE_QUOTE_LIFETIME
#undef EXTRACTION_TRADE_MAX_BASE
#undef EXTRACTION_MONEY_MAX
