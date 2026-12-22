// What raids and traders deal in: valuables that are only worth selling, base
// values in euros, and what each kind of container can hold.

/// A find whose only use is its price.
/obj/item/extraction_valuable
	name = "valuable"
	icon = 'icons/obj/device.dmi'
	w_class = ITEM_SIZE_SMALL

/obj/item/extraction_valuable/phone
	name = "smartphone"
	desc = "A locked phone with a cracked screen. It still has good parts."
	icon_state = "cellphone"

/obj/item/extraction_valuable/radio
	name = "handheld radio"
	desc = "The battery contacts are corroded and it won't switch on."
	icon_state = "portable_radio2"

/obj/item/extraction_valuable/camera
	name = "digital camera"
	desc = "A camera with a good lens and a dead battery."
	icon_state = "camera_modern"

/obj/item/extraction_valuable/video_camera
	name = "video camera"
	desc = "A professional video camera with its memory card missing."
	icon_state = "video_camera"
	w_class = ITEM_SIZE_NORMAL

/obj/item/extraction_valuable/geiger_counter
	name = "broken geiger counter"
	desc = "The needle is stuck, but the tube inside is worth money."
	icon_state = "geiger_off"

/obj/item/extraction_valuable/graphics_card
	name = "graphics card"
	desc = "A computer graphics card, still in demand."
	icon = 'icons/obj/computers.dmi'
	icon_state = "card_video"

/obj/item/extraction_valuable/memory
	name = "memory module"
	desc = "Computer memory pulled from an office machine."
	icon = 'icons/obj/computers.dmi'
	icon_state = "card_ram"

/obj/item/extraction_valuable/processor
	name = "computer processor"
	desc = "A processor wrapped in an anti-static bag."
	icon = 'icons/obj/computers.dmi'
	icon_state = "cpu_chip"

/obj/item/extraction_valuable/battery
	name = "laptop battery"
	desc = "A laptop battery that holds a charge."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "laptop_battery"

// Traders sell for at least twice these values and buy for half of them.
/// Returns the cached table of base values: item type text -> category and value of one unit.
/proc/extraction_goods_values()
	var/static/list/values = extraction_goods_values_table()
	return values

/// Adds paths to values, each path mapped to what one unit is worth in category.
/proc/extraction_goods_value(list/values, category, list/paths)
	for (var/path in paths)
		values["[path]"] = list("category" = category, "value" = paths[path])

/// Builds the table of base values.
/proc/extraction_goods_values_table()
	. = list()
	extraction_goods_value(., "tools", list(/obj/item/flashlight = 5))
	extraction_goods_value(., "weapons", list(
		/obj/item/weapon/gun/projectile/pistol/makarov = 25,
		/obj/item/weapon/gun/projectile/pistol/mp443 = 40,
		/obj/item/weapon/gun/projectile/pistol/glock17 = 45,
		/obj/item/weapon/gun/projectile/submachinegun/skorpion = 50,
		/obj/item/weapon/gun/projectile/submachinegun/mp40/mp5 = 90,
		/obj/item/weapon/gun/projectile/shotgun/pump/remington870 = 60,
		/obj/item/weapon/gun/projectile/semiautomatic/sks = 40,
		/obj/item/weapon/gun/projectile/submachinegun/ak74m = 75,
		/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4 = 110,
		/obj/item/weapon/gun/projectile/semiautomatic/svd = 180,
		/obj/item/weapon/grenade/modern/f1 = 20,
		/obj/item/weapon/grenade/modern/impact/rgo = 30,
		/obj/item/weapon/grenade/coldwar/m26 = 20,
		/obj/item/weapon/grenade/coldwar/m67 = 22,
		/obj/item/weapon/grenade/coldwar/rgd5 = 18,
		/obj/item/weapon/grenade/flashbang/m84 = 18,
		/obj/item/weapon/grenade/smokebomb/m18smoke = 10,
		/obj/item/weapon/grenade/smokebomb/rdg2 = 8,
		/obj/item/weapon/attachment/scope/adjustable/advanced/reddot = 60,
		/obj/item/weapon/attachment/scope/adjustable/advanced/holographic = 70,
		/obj/item/weapon/attachment/scope/adjustable/sniper_scope/acog = 120,
		/obj/item/weapon/attachment/scope/adjustable/sniper_scope/pso1 = 90,
		/obj/item/weapon/attachment/scope/adjustable/advanced/nvs = 250,
		/obj/item/weapon/attachment/silencer/pistol = 45,
		/obj/item/weapon/attachment/silencer/rifle = 80,
		/obj/item/weapon/attachment/under/foregrip = 20,
		/obj/item/weapon/attachment/under/laser = 30,
		/obj/item/weapon/attachment/under/weapon_light = 20))
	extraction_goods_value(., "ammunition", list(
		/obj/item/ammo_magazine/makarov = 4,
		/obj/item/ammo_magazine/mp443 = 6,
		/obj/item/ammo_magazine/glock17 = 6,
		/obj/item/ammo_magazine/skorpion = 7,
		/obj/item/ammo_magazine/mp40/mp5 = 9,
		/obj/item/ammo_magazine/shellbox = 12,
		/obj/item/ammo_magazine/shellbox/slug = 14,
		/obj/item/ammo_magazine/sks = 5,
		/obj/item/ammo_magazine/ak74/ak74m = 11,
		/obj/item/ammo_magazine/m16 = 13,
		/obj/item/ammo_magazine/svd = 16))
	extraction_goods_value(., "armor", list(
		/obj/item/clothing/head/helmet/modern/ach = 35,
		/obj/item/clothing/head/helmet/modern/lwh = 35,
		/obj/item/clothing/head/helmet/modern/ssh_68 = 12,
		/obj/item/clothing/accessory/armor/nomads/civiliankevlar = 25,
		/obj/item/clothing/accessory/armor/nomads/kevlarblack = 30,
		/obj/item/clothing/accessory/armor/nomads/pcarriertan = 40,
		/obj/item/clothing/accessory/armor/coldwar/plates/b5 = 60,
		/obj/item/weapon/storage/backpack/civbag = 12,
		/obj/item/weapon/storage/backpack/duffel = 15,
		/obj/item/weapon/storage/backpack/rucksack = 20))
	extraction_goods_value(., "medical", list(
		/obj/item/stack/medical/bruise_pack/gauze = 2,
		/obj/item/stack/medical/advanced/bruise_pack = 4,
		/obj/item/stack/medical/advanced/ointment = 4,
		/obj/item/stack/medical/advanced/sulfa = 3,
		/obj/item/stack/medical/splint/small = 1,
		/obj/item/weapon/reagent_containers/syringe/morphine = 8,
		/obj/item/weapon/reagent_containers/syringe/adrenaline = 8,
		/obj/item/weapon/reagent_containers/syringe/penicillin = 8,
		/obj/item/weapon/reagent_containers/syringe/combat = 25,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/morphine = 12,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/adrenaline = 12,
		/obj/item/weapon/reagent_containers/syringe/autoinjector/clotting = 14,
		/obj/item/weapon/reagent_containers/pill/paracetamol = 1,
		/obj/item/weapon/reagent_containers/pill/tramadol = 2,
		/obj/item/weapon/reagent_containers/pill/antitox = 2,
		/obj/item/weapon/reagent_containers/pill/potassium_iodide = 2,
		/obj/item/weapon/pill_pack/paracetamol = 1,
		/obj/item/weapon/pill_pack/tramadol = 1,
		/obj/item/weapon/pill_pack/antitox = 1,
		/obj/item/weapon/pill_pack/potassium_iodide = 1,
		/obj/item/weapon/storage/firstaid/ifak = 6))
	extraction_goods_value(., "food", list(
		/obj/item/weapon/reagent_containers/food/drinks/can/water = 2,
		/obj/item/weapon/reagent_containers/food/drinks/can/cola = 2,
		/obj/item/weapon/reagent_containers/food/drinks/can/tonic = 2,
		/obj/item/weapon/reagent_containers/food/drinks/can/ice_tea = 2,
		/obj/item/weapon/reagent_containers/food/drinks/can/lemonade = 2,
		/obj/item/weapon/reagent_containers/food/drinks/can/monster = 3,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water = 2,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water = 4,
		/obj/item/weapon/reagent_containers/food/snacks/rice = 1,
		/obj/item/weapon/reagent_containers/food/snacks/driedmeat = 2,
		/obj/item/weapon/reagent_containers/food/snacks/boiledrice = 3,
		/obj/item/weapon/reagent_containers/food/snacks/pemmican = 6,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/british = 6,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/french = 6,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american = 6,
		/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian/modern = 6))
	extraction_goods_value(., "valuables", list(
		/obj/item/weapon/dogtag = 8,
		/obj/item/clothing/gloves/watch/watch = 15,
		/obj/item/clothing/gloves/watch/goldwatch = 90,
		/obj/item/clothing/gloves/rings/silver = 30,
		/obj/item/clothing/accessory/necklace/silver = 25,
		/obj/item/clothing/accessory/necklace/gold = 70,
		/obj/item/extraction_valuable/phone = 25,
		/obj/item/extraction_valuable/radio = 20,
		/obj/item/extraction_valuable/camera = 40,
		/obj/item/extraction_valuable/video_camera = 80,
		/obj/item/extraction_valuable/geiger_counter = 35,
		/obj/item/extraction_valuable/graphics_card = 200,
		/obj/item/extraction_valuable/memory = 30,
		/obj/item/extraction_valuable/processor = 60,
		/obj/item/extraction_valuable/battery = 15))

/// Returns TRUE when node is medicine, food or drink that has been opened, used or emptied.
/proc/extraction_goods_used(list/node)
	var/path = text2path(node["type"])
	if (extraction_consumables()[path] != EXTRACTION_CARRY_REAGENTS) return FALSE
	var/list/scalars = node["scalars"]
	if (scalars["used"] || scalars["bitecount"]) return TRUE
	// Plastic bottles never seal, so a mostly full one counts as unopened.
	if (node["container_open"] && ispath(path, /obj/item/weapon/reagent_containers/food/drinks/can)) return TRUE
	var/volume = 0
	for (var/list/chemical in node["chemicals"])
		volume += chemical["volume"]
	var/obj/item/weapon/reagent_containers/container = path
	return !volume || (ispath(path, /obj/item/weapon/reagent_containers/food/drinks) && volume * 2 < initial(container.volume))

/// Returns TRUE when node is part of the item that holds it, so its price is already counted.
/proc/extraction_goods_built_in(list/node)
	var/path = text2path(node["type"])
	return node["parent"] && (ispath(path, /obj/item/ammo_casing) || ispath(path, /obj/item/projectile) || path == /obj/item/weapon/attachment/scope/iron_sights || path == /obj/item/weapon/storage/internal)

/// Returns one loot outcome. A weight is a share of the table's total; amount is the size of a money stack.
/proc/extraction_loot(path, weight, rarity = "common", quantity = 1, amount)
	. = list("type" = "[path]", "rarity" = rarity, "weight" = weight, "quantity" = quantity)
	if (amount) .["amount"] = amount

/// Returns the cached loot tables: container kind -> slots, chance of each slot in 10,000, and outcomes.
/proc/extraction_loot_tables()
	var/static/list/tables = extraction_loot_tables_build()
	return tables

/// Builds the loot tables for containers that need no key.
/proc/extraction_loot_tables_build()
	return list(
		"ammunition" = list("slots" = 2, "chance" = 8000, "outcomes" = list(
			extraction_loot(/obj/item/ammo_magazine/m9beretta, 900, quantity = 2),
			extraction_loot(/obj/item/weapon/key/extraction_room, 100, "rare"),
			extraction_loot(/obj/item/stack/money/modern/rub1000, 200, amount = 1),
			extraction_loot(/obj/item/stack/money/modern/usd20, 70, "rare", amount = 1),
			extraction_loot(/obj/item/ammo_magazine/makarov, 500, quantity = 2),
			extraction_loot(/obj/item/ammo_magazine/mp443, 350),
			extraction_loot(/obj/item/ammo_magazine/glock17, 400, quantity = 2),
			extraction_loot(/obj/item/ammo_magazine/skorpion, 250),
			extraction_loot(/obj/item/ammo_magazine/mp40/mp5, 250),
			extraction_loot(/obj/item/ammo_magazine/shellbox, 350),
			extraction_loot(/obj/item/ammo_magazine/shellbox/slug, 120, "rare"),
			extraction_loot(/obj/item/ammo_magazine/sks, 400, quantity = 2),
			extraction_loot(/obj/item/ammo_magazine/ak47, 350),
			extraction_loot(/obj/item/ammo_magazine/ak74/ak74m, 350),
			extraction_loot(/obj/item/ammo_magazine/m16, 250),
			extraction_loot(/obj/item/ammo_magazine/svd, 80, "rare"),
			extraction_loot(/obj/item/weapon/grenade/smokebomb/rdg2, 150),
			extraction_loot(/obj/item/weapon/grenade/coldwar/rgd5, 120, "rare"),
			extraction_loot(/obj/item/weapon/grenade/modern/f1, 80, "rare"),
			extraction_loot(/obj/item/weapon/grenade/flashbang/m84, 60, "rare"))),
		"workshop" = list("slots" = 3, "chance" = 7500, "outcomes" = list(
			extraction_loot(/obj/item/flashlight, 80),
			extraction_loot(/obj/item/extraction_salvage, 900),
			extraction_loot(/obj/item/weapon/attachment/scope/adjustable/advanced/reddot, 60, "rare"),
			extraction_loot(/obj/item/stack/money/modern/rub500, 120, amount = 3),
			extraction_loot(/obj/item/stack/money/modern/gold, 20, "rare", amount = 1),
			extraction_loot(/obj/item/stack/material/steel, 200, quantity = 2),
			extraction_loot(/obj/item/stack/material/copper, 150),
			extraction_loot(/obj/item/stack/cable_coil, 200),
			extraction_loot(/obj/item/stack/material/glass, 100),
			extraction_loot(/obj/item/extraction_valuable/battery, 120),
			extraction_loot(/obj/item/extraction_valuable/radio, 100),
			extraction_loot(/obj/item/extraction_valuable/memory, 70),
			extraction_loot(/obj/item/extraction_valuable/processor, 40, "rare"),
			extraction_loot(/obj/item/extraction_valuable/geiger_counter, 40, "rare"),
			extraction_loot(/obj/item/extraction_valuable/graphics_card, 12, "exceptional"),
			extraction_loot(/obj/item/weapon/attachment/under/weapon_light, 60),
			extraction_loot(/obj/item/weapon/attachment/under/foregrip, 50),
			extraction_loot(/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline, 80))),
		"armory" = list("slots" = 1, "chance" = 4500, "outcomes" = list(
			extraction_loot(/obj/item/weapon/gun/projectile/pistol/m9beretta, 500, "rare"),
			extraction_loot(/obj/item/weapon/attachment/scope/adjustable/advanced/reddot, 80, "exceptional"),
			extraction_loot(/obj/item/stack/money/modern/usd50, 80, "rare", amount = 2),
			extraction_loot(/obj/item/stack/money/modern/rub5000, 80, "rare", amount = 2),
			extraction_loot(/obj/item/stack/money/modern/gold, 40, "rare", amount = 2),
			extraction_loot(/obj/item/stack/money/modern/bitcoin, 12, "exceptional", amount = 1),
			extraction_loot(/obj/item/weapon/gun/projectile/pistol/makarov, 500, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/pistol/mp443, 300, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/pistol/glock17, 300, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/submachinegun/skorpion, 220, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/submachinegun/mp40/mp5, 120, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/shotgun/pump/remington870, 200, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/semiautomatic/sks, 250, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/submachinegun/ak47, 100, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/submachinegun/ak74m, 90, "rare"),
			extraction_loot(/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4, 50, "exceptional"),
			extraction_loot(/obj/item/weapon/gun/projectile/semiautomatic/svd, 20, "exceptional"),
			extraction_loot(/obj/item/clothing/head/helmet/modern/ssh_68, 200),
			extraction_loot(/obj/item/clothing/head/helmet/modern/ach, 90, "rare"),
			extraction_loot(/obj/item/clothing/accessory/armor/nomads/civiliankevlar, 160),
			extraction_loot(/obj/item/clothing/accessory/armor/nomads/pcarriertan, 70, "rare"),
			extraction_loot(/obj/item/clothing/accessory/armor/coldwar/plates/b5, 35, "exceptional"),
			extraction_loot(/obj/item/weapon/attachment/scope/adjustable/advanced/holographic, 40, "exceptional"),
			extraction_loot(/obj/item/weapon/attachment/scope/adjustable/sniper_scope/acog, 20, "exceptional"),
			extraction_loot(/obj/item/weapon/attachment/silencer/pistol, 60, "rare"),
			extraction_loot(/obj/item/weapon/attachment/silencer/rifle, 30, "exceptional"),
			extraction_loot(/obj/item/weapon/grenade/coldwar/m67, 80, "rare"))),
		"supplies" = list("slots" = 3, "chance" = 8500, "outcomes" = list(
			extraction_loot(/obj/item/flashlight, 120),
			extraction_loot(/obj/item/stack/material/cloth, 200, quantity = 2),
			extraction_loot(/obj/item/stack/material/rope, 150, quantity = 2),
			extraction_loot(/obj/item/stack/material/steel, 120, quantity = 2),
			extraction_loot(/obj/item/stack/material/wood, 120, quantity = 2),
			extraction_loot(/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline, 80, "rare"),
			extraction_loot(/obj/item/stack/money/modern/rub100, 150, amount = 6),
			extraction_loot(/obj/item/stack/money/modern/rub1000, 60, "rare", amount = 2),
			extraction_loot(/obj/item/stack/medical/bruise_pack/gauze, 120),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/water, 120),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/cola, 100),
			extraction_loot(/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american, 80),
			extraction_loot(/obj/item/weapon/storage/backpack/civbag, 60),
			extraction_loot(/obj/item/weapon/storage/backpack/duffel, 40),
			extraction_loot(/obj/item/clothing/gloves/watch/watch, 80),
			extraction_loot(/obj/item/extraction_valuable/phone, 90),
			extraction_loot(/obj/item/extraction_valuable/camera, 40, "rare"),
			extraction_loot(/obj/item/clothing/accessory/necklace/silver, 30, "rare"),
			extraction_loot(/obj/item/clothing/accessory/necklace/gold, 12, "exceptional"),
			extraction_loot(/obj/item/clothing/gloves/watch/goldwatch, 10, "exceptional"))),
		"medical" = list("slots" = 3, "chance" = 8000, "outcomes" = list(
			extraction_loot(/obj/item/stack/medical/bruise_pack/bint, 300, quantity = 2),
			extraction_loot(/obj/item/stack/medical/bruise_pack/gauze, 300),
			extraction_loot(/obj/item/stack/medical/splint, 200),
			extraction_loot(/obj/item/stack/medical/advanced/ointment, 120),
			extraction_loot(/obj/item/stack/medical/advanced/sulfa, 120),
			extraction_loot(/obj/item/stack/medical/advanced/bruise_pack, 100),
			extraction_loot(/obj/item/weapon/pill_pack/paracetamol, 250),
			extraction_loot(/obj/item/weapon/pill_pack/tramadol, 80, "rare"),
			extraction_loot(/obj/item/weapon/pill_pack/antitox, 80, "rare"),
			extraction_loot(/obj/item/weapon/pill_pack/potassium_iodide, 60, "rare"),
			extraction_loot(/obj/item/weapon/reagent_containers/syringe/penicillin, 90),
			extraction_loot(/obj/item/weapon/reagent_containers/syringe/autoinjector/morphine, 80, "rare"),
			extraction_loot(/obj/item/weapon/reagent_containers/syringe/autoinjector/adrenaline, 80, "rare"),
			extraction_loot(/obj/item/weapon/reagent_containers/syringe/autoinjector/clotting, 60, "rare"),
			extraction_loot(/obj/item/weapon/reagent_containers/syringe/combat, 12, "exceptional"),
			extraction_loot(/obj/item/weapon/storage/firstaid/ifak, 40, "rare"))),
		"food" = list("slots" = 3, "chance" = 8500, "outcomes" = list(
			extraction_loot(/obj/item/weapon/reagent_containers/food/snacks/rice, 150),
			extraction_loot(/obj/item/weapon/reagent_containers/food/snacks/driedmeat, 150),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/water, 250, quantity = 2),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/cola, 150),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/ice_tea, 100),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/lemonade, 100),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/tonic, 80),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/can/monster, 80),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water, 150),
			extraction_loot(/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water, 60),
			extraction_loot(/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/russian/modern, 120),
			extraction_loot(/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/american, 100),
			extraction_loot(/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/british, 80),
			extraction_loot(/obj/item/weapon/reagent_containers/food/snacks/MRE/generic/french, 60))),
		"valuables" = list("slots" = 2, "chance" = 6500, "outcomes" = list(
			extraction_loot(/obj/item/extraction_valuable/phone, 250),
			extraction_loot(/obj/item/extraction_valuable/radio, 150),
			extraction_loot(/obj/item/extraction_valuable/battery, 150),
			extraction_loot(/obj/item/extraction_valuable/memory, 120),
			extraction_loot(/obj/item/extraction_valuable/camera, 100, "rare"),
			extraction_loot(/obj/item/extraction_valuable/processor, 60, "rare"),
			extraction_loot(/obj/item/extraction_valuable/video_camera, 40, "rare"),
			extraction_loot(/obj/item/extraction_valuable/graphics_card, 25, "exceptional"),
			extraction_loot(/obj/item/clothing/gloves/watch/watch, 150),
			extraction_loot(/obj/item/clothing/gloves/watch/goldwatch, 40, "exceptional"),
			extraction_loot(/obj/item/clothing/gloves/rings/silver, 80, "rare"),
			extraction_loot(/obj/item/clothing/accessory/necklace/silver, 80, "rare"),
			extraction_loot(/obj/item/clothing/accessory/necklace/gold, 40, "exceptional"),
			extraction_loot(/obj/item/stack/money/modern/usd20, 100, "rare", amount = 2))))
