// What people left behind in the Outbreak county: by the container it is in
// and the building around it. ground_loot.dm decides when a container fills.

/// Returns the table called name, as type -> weight, or null.
/proc/outbreak_loot_table(name)
	var/static/list/tables
	if (!tables)
		tables = outbreak_loot_tables()
	return tables[name]

/// Builds every loot table: name -> list(type = weight).
/proc/outbreak_loot_tables()
	. = list()
	.["fridge"] = list(
		/obj/item/weapon/reagent_containers/food/snacks/meat = 8,
		/obj/item/weapon/reagent_containers/food/snacks/egg = 8,
		/obj/item/weapon/reagent_containers/food/snacks/cheesewedge = 8,
		/obj/item/weapon/reagent_containers/food/snacks/butter = 6,
		/obj/item/weapon/reagent_containers/food/snacks/sausage = 6,
		/obj/item/weapon/reagent_containers/food/snacks/tofu = 2,
		/obj/item/weapon/reagent_containers/food/snacks/sandwich = 4,
		/obj/item/weapon/reagent_containers/food/drinks/can/cola = 8,
		/obj/item/weapon/reagent_containers/food/drinks/can/lemonade = 5,
		/obj/item/weapon/reagent_containers/food/drinks/can/ice_tea = 5,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/small/beer = 7,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water = 6)
	.["kitchen"] = list(
		/obj/item/weapon/can/filled = 12,
		/obj/item/weapon/reagent_containers/food/snacks/cracker = 9,
		/obj/item/weapon/reagent_containers/food/snacks/chocolatebar = 6,
		/obj/item/weapon/reagent_containers/food/snacks/ramen = 7,
		/obj/item/weapon/reagent_containers/food/snacks/cookie = 5,
		/obj/item/weapon/material/kitchen/utensil/knife = 7,
		/obj/item/weapon/material/kitchen/utensil/knife/butcher = 3,
		/obj/item/weapon/material/kitchen/utensil/knife/bread = 4,
		/obj/item/weapon/material/kitchen/utensil/fork = 5,
		/obj/item/weapon/material/kitchen/utensil/spoon = 5,
		/obj/item/weapon/material/kitchen/rollingpin = 3,
		/obj/item/weapon/reagent_containers/glass/small_pot = 4,
		/obj/item/weapon/reagent_containers/glass/bucket = 2,
		/obj/item/kitchen/plate = 5,
		/obj/item/alarm_device = 3,
		/obj/item/weapon/reagent_containers/glass/bottle/bleach = 2,
		/obj/item/weapon/storage/bag/plasticbag = 5,
		/obj/item/weapon/storage/bag/trash = 4,
		/obj/item/weapon/flame/lighter/random = 4,
		/obj/item/weapon/flame/candle = 4,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/wine = 3,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/whiskey = 2)
	.["household"] = list(
		/obj/item/outbreak_book/novel = 7,
		/obj/item/outbreak_book/skill = 3,
		/obj/item/outbreak_tape = 2,
		/obj/item/outbreak_sewing_kit = 3,
		/obj/item/taperoll = 3,
		/obj/item/weapon/storage/fancy/cigarettes/randompack = 3,
		/obj/item/weapon/newspaper = 8,
		/obj/item/weapon/deck/cards = 4,
		/obj/item/weapon/dice = 3,
		/obj/item/cassette = 5,
		/obj/item/weapon/pen = 7,
		/obj/item/weapon/paper = 6,
		/obj/item/weapon/flame/lighter/random = 5,
		/obj/item/weapon/flame/candle = 5,
		/obj/item/flashlight/flashlight = 5,
		/obj/item/weapon/battery = 4,
		/obj/item/stack/material/cloth = 7,
		/obj/item/weapon/screwdriver = 4,
		/obj/item/weapon/hammer/modern = 3,
		/obj/item/weapon/melee/baseball_bat = 3,
		/obj/item/weapon/radio/walkietalkie = 1,
		/obj/item/weapon/cartography_map = 3,
		/obj/item/weapon/cartography_map/town = 3,
		/obj/item/weapon/storage/backpack/satchel = 2,
		/obj/item/clothing/gloves/watch/watch = 2,
		/obj/item/stack/farming/seeds/tomato = 1,
		/obj/item/stack/farming/seeds/potato = 1)
	.["wardrobe"] = list(
		/obj/item/clothing/under/modern1 = 5,
		/obj/item/clothing/under/modern2 = 5,
		/obj/item/clothing/under/modern3 = 5,
		/obj/item/clothing/under/modern4 = 5,
		/obj/item/clothing/under/modern7 = 5,
		/obj/item/clothing/under/modern8 = 5,
		/obj/item/clothing/under/sundress/blue = 3,
		/obj/item/clothing/under/blue_shorts = 4,
		/obj/item/clothing/suit/storage/jacket/charcoal_suit = 3,
		/obj/item/clothing/suit/storage/jacket/bluevest = 3,
		/obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown = 2,
		/obj/item/clothing/shoes/leather = 5,
		/obj/item/clothing/shoes/workboots = 3,
		/obj/item/clothing/shoes/winterboots = 2,
		/obj/item/clothing/shoes/slippers = 3,
		/obj/item/clothing/gloves/thick/leather = 3,
		/obj/item/clothing/head/black_beanie = 3,
		/obj/item/clothing/head/cap = 3,
		/obj/item/clothing/head/cowboyhat = 1,
		/obj/item/clothing/mask/balaclava = 1,
		/obj/item/weapon/storage/backpack/civbag = 2,
		/obj/item/weapon/storage/backpack/duffel = 1,
		/obj/item/weapon/storage/belt/leather = 2)
	.["medicine"] = list(
		/obj/item/stack/medical/bruise_pack = 10,
		/obj/item/stack/medical/bruise_pack/gauze = 8,
		/obj/item/weapon/storage/pill_bottle/paracetamol = 7,
		/obj/item/weapon/reagent_containers/pill/aspirin = 6,
		/obj/item/stack/medical/splint = 3,
		/obj/item/clothing/mask/sterile = 4,
		/obj/item/weapon/soap = 5,
		/obj/item/weapon/reagent_containers/glass/rag = 5)
	.["pharmacy"] = list(
		/obj/item/stack/medical/bruise_pack = 10,
		/obj/item/stack/medical/bruise_pack/gauze = 10,
		/obj/item/stack/medical/advanced/bruise_pack = 4,
		/obj/item/stack/medical/advanced/ointment = 4,
		/obj/item/weapon/storage/pill_bottle/paracetamol = 9,
		/obj/item/weapon/storage/pill_bottle/penicillin = 3,
		/obj/item/weapon/storage/pill_bottle/citalopram = 2,
		/obj/item/weapon/storage/pill_bottle/tramadol = 2,
		/obj/item/weapon/reagent_containers/pill/aspirin = 6,
		/obj/item/stack/medical/splint = 3,
		/obj/item/clothing/mask/sterile = 5,
		/obj/item/clothing/gloves/sterile = 4,
		/obj/item/weapon/soap = 4,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water = 4)
	.["medical"] = list(
		/obj/item/stack/medical/bruise_pack/gauze = 9,
		/obj/item/stack/medical/advanced/bruise_pack = 7,
		/obj/item/stack/medical/advanced/ointment = 6,
		/obj/item/stack/medical/splint = 5,
		/obj/item/weapon/storage/pill_bottle/penicillin = 4,
		/obj/item/weapon/storage/pill_bottle/tramadol = 3,
		/obj/item/weapon/reagent_containers/syringe/antitoxin = 3,
		/obj/item/weapon/reagent_containers/syringe/morphine = 3,
		/obj/item/weapon/reagent_containers/syringe/adrenaline = 2,
		/obj/item/clothing/mask/sterile = 6,
		/obj/item/clothing/gloves/sterile = 6,
		/obj/item/clothing/under/scrubs = 4,
		/obj/item/clothing/head/surgical_cap = 2,
		/obj/item/weapon/storage/firstaid = 2)
	.["grocery"] = list(
		/obj/item/weapon/storage/fancy/cigarettes/randompack = 5,
		/obj/item/weapon/newspaper = 4,
		/obj/item/weapon/can/filled = 18,
		/obj/item/weapon/reagent_containers/food/snacks/cracker = 9,
		/obj/item/weapon/reagent_containers/food/snacks/ramen = 8,
		/obj/item/weapon/reagent_containers/food/snacks/chocolatebar = 7,
		/obj/item/weapon/reagent_containers/food/snacks/cookie = 5,
		/obj/item/weapon/reagent_containers/food/snacks/pickle = 3,
		/obj/item/weapon/reagent_containers/food/drinks/can/cola = 7,
		/obj/item/weapon/reagent_containers/food/drinks/can/monster = 4,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water = 9,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water = 4,
		/obj/item/weapon/storage/bag/plasticbag = 5,
		/obj/item/weapon/flame/lighter/random = 3,
		/obj/item/weapon/soap = 3,
		/obj/item/weapon/battery = 3)
	.["hardware"] = list(
		/obj/item/outbreak_book/skill = 2,
		/obj/item/taperoll = 6,
		/obj/item/stack/cable_coil = 5,
		/obj/item/stack/material/wood = 14,
		/obj/item/stack/material/iron = 6,
		/obj/item/stack/material/steel = 5,
		/obj/item/stack/material/glass = 4,
		/obj/item/stack/material/rope = 6,
		/obj/item/stack/material/barbwire = 3,
		/obj/item/weapon/hammer/modern = 8,
		/obj/item/weapon/crowbar = 7,
		/obj/item/weapon/wrench = 7,
		/obj/item/weapon/screwdriver = 7,
		/obj/item/weapon/wirecutters = 6,
		/obj/item/weapon/material/hatchet/steel = 4,
		/obj/item/weapon/material/shovel/steel = 4,
		/obj/item/weapon/material/pickaxe/steel = 1,
		/obj/item/weapon/weldingtool = 2,
		/obj/item/portable_generator/petrol/used = 2,
		/obj/item/flashlight/flashlight = 5,
		/obj/item/weapon/battery = 5,
		/obj/item/clothing/gloves/thick/leather = 5,
		/obj/item/clothing/head/helmet/modern/hardhat/yellow = 2,
		/obj/item/fitted_lock/tumbler = 2,
		/obj/item/fitted_lock/padlock = 3,
		/obj/item/stack/farming/seeds/carrot = 2,
		/obj/item/stack/farming/seeds/cabbage = 2,
		/obj/item/stack/farming/seeds/corn = 2)
	.["garage"] = list(
		/obj/item/outbreak_book/recipes/manual = 5,
		/obj/item/car_exhaust = 4,
		/obj/item/alarm_device/loud = 1,
		/obj/item/outbreak_book/skill = 1,
		/obj/item/taperoll = 5,
		/obj/item/machine_part/spring = 3,
		/obj/item/stack/cable_coil = 4,
		/obj/item/weapon/wrench = 10,
		/obj/item/weapon/screwdriver = 8,
		/obj/item/weapon/crowbar = 8,
		/obj/item/weapon/hammer/modern = 5,
		/obj/item/weapon/weldingtool = 4,
		/obj/item/portable_generator/petrol/used = 3,
		/obj/item/car_battery = 4,
		/obj/item/weapon/reagent_containers/glass/barrel/jerrycan = 5,
		/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline = 3,
		/obj/item/stack/material/iron = 7,
		/obj/item/stack/material/steel = 6,
		/obj/item/stack/material/rope = 5,
		/obj/item/weapon/reagent_containers/glass/rag = 6,
		/obj/item/clothing/under/mechanic_outfit = 3,
		/obj/item/clothing/gloves/thick/leather = 4,
		/obj/item/flashlight/flashlight = 4)
	// The boot of a car.
	.["car"] = list(
		/obj/item/weapon/wrench = 6,
		/obj/item/weapon/screwdriver = 3,
		/obj/item/taperoll = 3,
		/obj/item/car_battery = 2,
		/obj/item/weapon/reagent_containers/glass/barrel/jerrycan = 5,
		/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline = 2,
		/obj/item/flashlight/flashlight = 5,
		/obj/item/weapon/reagent_containers/glass/rag = 6,
		/obj/item/weapon/storage/bag/plasticbag = 6,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water = 6,
		/obj/item/weapon/can/filled = 3,
		/obj/item/weapon/melee/baseball_bat = 2,
		/obj/item/stack/material/rope = 3,
		/obj/item/weapon/newspaper = 5,
		/obj/item/weapon/tent = 1)
	.["shed"] = list(
		/obj/item/stack/material/wood = 10,
		/obj/item/stack/material/rope = 5,
		/obj/item/weapon/hammer/modern = 6,
		/obj/item/weapon/material/hatchet/steel = 4,
		/obj/item/weapon/material/shovel/steel = 5,
		/obj/item/weapon/screwdriver = 4,
		/obj/item/weapon/wrench = 3,
		/obj/item/weapon/reagent_containers/glass/bucket = 5,
		/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline = 1,
		/obj/item/weapon/melee/baseball_bat = 3,
		/obj/item/weapon/storage/bag/trash = 5,
		/obj/item/stack/farming/seeds/potato = 3,
		/obj/item/stack/farming/seeds/beans = 3,
		/obj/item/stack/farming/seeds/pumpkin = 2,
		/obj/item/weapon/bedroll = 2,
		/obj/item/weapon/tent = 1,
		/obj/item/weapon/storage/backpack/rucksack = 1)
	.["police"] = list(
		/obj/item/outbreak_book/recipes = 1,
		/obj/item/weapon/gun/projectile/pistol/glock17 = 5,
		/obj/item/weapon/gun/projectile/pistol/m9beretta = 3,
		/obj/item/weapon/gun/projectile/shotgun/pump/remington870 = 3,
		/obj/item/ammo_magazine/glock17 = 9,
		/obj/item/ammo_magazine/m9beretta = 6,
		/obj/item/ammo_magazine/shellbox = 7,
		/obj/item/weapon/melee/classic_baton = 6,
		/obj/item/clothing/head/helmet/kevlarhelmet = 2,
		/obj/item/clothing/accessory/armor/coldwar/pasgt = 1,
		/obj/item/clothing/under/police = 5,
		/obj/item/weapon/storage/belt/police/modern = 4,
		/obj/item/weapon/handcuffs = 4,
		/obj/item/flashlight/militarylight = 4,
		/obj/item/weapon/radio/walkietalkie = 5,
		/obj/item/stack/medical/bruise_pack/gauze = 5)
	.["guns"] = list(
		/obj/item/outbreak_book/recipes = 1,
		/obj/item/weapon/gun/projectile/pistol/m1911 = 4,
		/obj/item/weapon/gun/projectile/pistol/m9beretta = 4,
		/obj/item/weapon/gun/projectile/revolver/coltpolicepositive = 5,
		/obj/item/weapon/gun/projectile/shotgun/pump/remington870 = 4,
		/obj/item/weapon/gun/projectile/boltaction/springfield = 3,
		/obj/item/weapon/gun/projectile/semiautomatic/ar15 = 1,
		/obj/item/ammo_magazine/m1911 = 9,
		/obj/item/ammo_magazine/m9beretta = 9,
		/obj/item/ammo_magazine/c38 = 9,
		/obj/item/ammo_magazine/shellbox = 10,
		/obj/item/ammo_magazine/ar15 = 3,
		/obj/item/weapon/material/kitchen/utensil/knife/survival = 5,
		/obj/item/weapon/storage/backpack/rucksack = 3)
	.["fire"] = list(
		/obj/item/weapon/material/hatchet/steel = 9,
		/obj/item/weapon/crowbar = 8,
		/obj/item/clothing/under/firefighter = 7,
		/obj/item/clothing/gloves/thick/firefighter = 7,
		/obj/item/clothing/mask/gas = 4,
		/obj/item/weapon/reagent_containers/glass/fire_extinguisher = 6,
		/obj/item/stack/material/rope = 5,
		/obj/item/flashlight/flashlight = 6,
		/obj/item/weapon/radio/walkietalkie = 4,
		/obj/item/weapon/storage/firstaid = 4,
		/obj/item/clothing/shoes/workboots = 5)
	.["clothes"] = .["wardrobe"] + list(
		/obj/item/outbreak_sewing_kit = 6,
		/obj/item/stack/material/cloth = 6,
		/obj/item/stack/material/leather = 4,
		/obj/item/outbreak_book/recipes = 1,
		/obj/item/weapon/storage/backpack/duffel/black = 2,
		/obj/item/weapon/storage/backpack/rucksack = 2,
		/obj/item/clothing/gloves/motorist = 3,
		/obj/item/clothing/suit/storage/jacket/highvis = 2)
	.["books"] = list(
		/obj/item/outbreak_book/skill = 26,
		/obj/item/outbreak_book/novel = 14,
		/obj/item/outbreak_book/recipes = 3,
		/obj/item/outbreak_tape = 5,
		/obj/item/weapon/newspaper = 10,
		/obj/item/weapon/pen = 8,
		/obj/item/weapon/paper = 9,
		/obj/item/weapon/cartography_map/town = 8,
		/obj/item/weapon/cartography_map = 6,
		/obj/item/weapon/deck/cards = 4,
		/obj/item/cassette = 6,
		/obj/item/cassette/black = 4,
		/obj/item/weapon/storage/backpack/satchel = 3)
	.["laundry"] = list(
		/obj/item/weapon/reagent_containers/glass/bottle/bleach = 9,
		/obj/item/outbreak_sewing_kit = 5,
		/obj/item/weapon/soap = 9,
		/obj/item/weapon/reagent_containers/glass/rag = 9,
		/obj/item/stack/material/cloth = 7,
		/obj/item/clothing/under/modern1 = 5,
		/obj/item/clothing/under/modern4 = 5,
		/obj/item/clothing/under/modern8 = 5,
		/obj/item/weapon/reagent_containers/glass/bucket = 4)
	.["diner"] = .["fridge"] + list(
		/obj/item/weapon/can/filled = 10,
		/obj/item/weapon/material/kitchen/utensil/knife/butcher = 6,
		/obj/item/weapon/material/kitchen/utensil/knife = 5,
		/obj/item/weapon/reagent_containers/glass/small_pot = 5,
		/obj/item/kitchen/plate = 6)
	.["church"] = list(
		/obj/item/weapon/flame/candle = 12,
		/obj/item/weapon/can/filled = 6,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/wine = 5,
		/obj/item/stack/material/cloth = 5,
		/obj/item/weapon/paper = 5,
		/obj/item/clothing/suit/storage/jacket/chaplain = 1,
		/obj/item/stack/medical/bruise_pack = 3)
	.["storage"] = .["household"] + list(
		/obj/item/outbreak_book/recipes = 1,
		/obj/item/portable_generator/petrol/used = 3,
		/obj/item/stack/material/wood = 6,
		/obj/item/weapon/bedroll = 3,
		/obj/item/weapon/tent = 2,
		/obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown = 3,
		/obj/item/weapon/storage/backpack/duffel = 3,
		/obj/item/weapon/material/kitchen/utensil/knife/survival = 1,
		/obj/item/weapon/gun/projectile/boltaction/springfield = 1)
	.["register"] = list(
		/obj/item/stack/money/dollar = 10,
		/obj/item/stack/money/dollar/five = 8,
		/obj/item/stack/money/dollar/ten = 6,
		/obj/item/weapon/pen = 4)
	.["safe"] = list(
		/obj/item/stack/money/dollar/twenty = 6,
		/obj/item/stack/money/dollar/onehundy = 4,
		/obj/item/weapon/gun/projectile/revolver/coltpolicepositive = 4,
		/obj/item/weapon/gun/projectile/pistol/m1911 = 3,
		/obj/item/ammo_magazine/c38 = 5,
		/obj/item/ammo_magazine/m1911 = 4,
		/obj/item/clothing/gloves/watch/goldwatch = 3)
	.["camp"] = list(
		/obj/item/weapon/can/filled = 10,
		/obj/item/weapon/bedroll = 5,
		/obj/item/weapon/tent = 3,
		/obj/item/weapon/material/kitchen/utensil/knife/survival = 4,
		/obj/item/weapon/material/hatchet/steel = 4,
		/obj/item/weapon/flame/lighter/zippo = 4,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen = 4,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/water = 5,
		/obj/item/stack/material/rope = 5,
		/obj/item/weapon/storage/backpack/rucksack = 2,
		/obj/item/flashlight/lantern = 3)
	.["survivor"] = list(
		/obj/item/weapon/can/filled = 14,
		/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water = 8,
		/obj/item/stack/medical/bruise_pack/gauze = 6,
		/obj/item/weapon/storage/pill_bottle/penicillin = 3,
		/obj/item/stack/material/wood = 7,
		/obj/item/weapon/hammer/modern = 4,
		/obj/item/weapon/melee/baseball_bat/barbed = 3,
		/obj/item/weapon/melee/baseball_bat/nailed = 3,
		/obj/item/weapon/material/hatchet/steel = 4,
		/obj/item/weapon/gun/projectile/pistol/m9beretta = 3,
		/obj/item/weapon/gun/projectile/shotgun/pump/remington870 = 3,
		/obj/item/ammo_magazine/m9beretta = 6,
		/obj/item/ammo_magazine/shellbox = 6,
		/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/gasoline = 3,
		/obj/item/weapon/storage/backpack/rucksack = 3,
		/obj/item/weapon/radio/walkietalkie = 3,
		/obj/item/weapon/battery = 4)
	.["rubbish"] = list(
		/obj/item/stack/material/rags = 5,
		/obj/item/weapon/storage/bag/trash = 6,
		/obj/item/weapon/newspaper = 6,
		/obj/item/weapon/reagent_containers/glass/rag = 5,
		/obj/item/weapon/can/large = 5,
		/obj/item/stack/material/cloth = 3,
		/obj/item/stack/material/iron = 2)

/// Returns the table for container O in a building that holds table.
/proc/outbreak_loot_for(obj/O, table)
	if (istype(O, /obj/structure/closet/fridge))
		return table == "medical" ? "pharmacy" : "fridge"
	if (istype(O, /obj/structure/closet/cabinet/first_aid))
		return (table in list("medical", "pharmacy")) ? table : "medicine"
	if (istype(O, /obj/structure/closet/wardrobe))
		return "wardrobe"
	if (istype(O, /obj/structure/closet/safe))
		return (table in list("police", "guns")) ? table : "safe"
	if (istype(O, /obj/structure/closet/crate/cash_register))
		return "register"
	if (istype(O, /obj/structure/closet/crate/dumpster))
		return "rubbish"
	if (table == "residential")
		if (istype(O, /obj/structure/closet/crate) || O.type == /obj/structure/closet)
			return "shed"
		// Cupboards stand in kitchens and in living rooms.
		return (O.x + O.y) % 2 ? "kitchen" : "household"
	return table

/// Puts what table holds into or onto where, the more the higher tier (1 to 3) is. Returns the things made.
/proc/outbreak_roll_loot(atom/where, table, tier = 1)
	. = list()
	var/list/choices = outbreak_loot_table(table)
	if (!choices)
		return
	var/plenty = outbreak()?.settings.loot || 1
	// A third of what one looks through has been emptied already.
	if (prob(35 / plenty))
		return
	var/few = rand(1, 2 + round(tier / 2)) * plenty
	for (var/n in 1 to min(round(few) + (prob((few - round(few)) * 100) ? 1 : 0), 8))
		var/path = pickweight(choices)
		var/obj/item/I = path == /obj/item/weapon/cartography_map/town ? outbreak_found_map(where) : new path(where)
		. += I
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			if (S.max_amount > 1)
				S.amount = clamp(rand(1, 3) * (istype(S, /obj/item/stack/material/wood) ? 2 : 1), 1, S.max_amount)
				S.update_icon()
