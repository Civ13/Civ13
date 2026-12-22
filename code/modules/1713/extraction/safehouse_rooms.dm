// Safe-house rooms for Extraction accounts. Rooms are built up with workshop
// parts, materials and money from the private room, are kept in the account
// profile, and take on timed work that runs in real time, even while offline.

/// Returns the cached table of safehouse rooms.
/proc/extraction_safehouse_rooms()
	var/static/list/rooms = safehouse_rooms_rooms_table()
	return rooms

/// Builds the table of safehouse rooms with their descriptions and upgrade costs.
/proc/safehouse_rooms_rooms_table()
	return list(
		"racks" = list("name" = "Storage racks", "about" = "8 more stash spaces per level, up to 64.", "costs" = list(
			list("/obj/item/extraction_salvage" = 3, "/obj/item/stack/material/wood" = 10),
			list("/obj/item/extraction_salvage" = 6, "/obj/item/stack/material/steel" = 10),
			list("/obj/item/extraction_salvage" = 10, "/obj/item/stack/material/steel" = 20))),
		"workbench" = list("name" = "Workbench", "about" = "Makes tool parts, magazines and armour.", "costs" = list(
			list("/obj/item/extraction_salvage" = 3, "/obj/item/stack/material/wood" = 10),
			list("/obj/item/extraction_salvage" = 6, "/obj/item/stack/material/steel" = 10),
			list("/obj/item/extraction_salvage" = 10, "/obj/item/stack/material/kevlar" = 10, "EUR" = 200))),
		"medstation" = list("name" = "Medical station", "about" = "Makes bandages and splints.", "costs" = list(
			list("/obj/item/extraction_salvage" = 3, "/obj/item/stack/material/cloth" = 10),
			list("/obj/item/extraction_salvage" = 6, "EUR" = 100))),
		"contacts" = list("name" = "Contacts desk", "about" = "Traders pay 5% more of an item's value and charge 5% less per level.", "costs" = list(
			list("EUR" = 100),
			list("/obj/item/extraction_salvage" = 5, "GBP" = 150),
			list("EUR" = 400, "GBP" = 300))),
		"pouch" = list("name" = "Secure pouch", "about" = "2 more spaces per level in the pouch that keeps its contents when you die in a raid.", "costs" = list(
			list("/obj/item/stack/material/cloth" = 10, "EUR" = 150),
			list("/obj/item/stack/material/kevlar" = 10, "EUR" = 500))),
		"generator" = list("name" = "Generator", "about" = "Work in the other rooms takes 25%, 40% or 50% less time while it has fuel. A can of petrol is enough for 10 jobs.", "costs" = list(
			list("/obj/item/extraction_salvage" = 5, "/obj/item/stack/material/steel" = 5),
			list("/obj/item/extraction_salvage" = 10, "EUR" = 150),
			list("/obj/item/extraction_salvage" = 15, "/obj/item/stack/material/copper" = 10, "EUR" = 300))),
		"kitchen" = list("name" = "Kitchen", "about" = "Cooks food, and you leave for raids well fed.", "costs" = list(
			list("/obj/item/extraction_salvage" = 3, "/obj/item/stack/material/wood" = 10),
			list("/obj/item/extraction_salvage" = 6, "/obj/item/stack/material/steel" = 5, "EUR" = 80))),
		"water" = list("name" = "Water collector", "about" = "Fills bottles through a cloth filter, and you leave for raids with no thirst.", "costs" = list(
			list("/obj/item/extraction_salvage" = 3, "/obj/item/stack/material/cloth" = 5),
			list("/obj/item/extraction_salvage" = 6, "/obj/item/stack/material/steel" = 5))),
		"range" = list("name" = "Shooting range", "about" = "10% better with pistols, rifles and machine guns per level, on every raid.", "costs" = list(
			list("/obj/item/extraction_salvage" = 5, "/obj/item/stack/material/wood" = 20),
			list("/obj/item/extraction_salvage" = 10, "/obj/item/stack/material/steel" = 10, "EUR" = 200),
			list("/obj/item/extraction_salvage" = 15, "/obj/item/stack/material/kevlar" = 10, "EUR" = 500))))

/// Returns the cached table of workbench recipes.
/proc/extraction_safehouse_recipes()
	var/static/list/recipes = safehouse_rooms_recipes_table()
	return recipes

/// Builds the table of workbench recipes with their room, level, time and inputs.
/proc/safehouse_rooms_recipes_table()
	return list(
		"handle" = list("label" = "Wooden handle", "room" = "workbench", "level" = 1, "minutes" = 5, "inputs" = list("/obj/item/stack/material/wood" = 2), "type" = /obj/item/weapon/material/handle),
		"pickaxe" = list("label" = "Iron pickaxe head", "room" = "workbench", "level" = 1, "minutes" = 20, "inputs" = list("/obj/item/stack/material/iron" = 5), "type" = /obj/item/weapon/material/part/pickaxe, "material" = "iron"),
		"magazine" = list("label" = "AKM magazine", "room" = "workbench", "level" = 2, "minutes" = 30, "inputs" = list("/obj/item/stack/material/steel" = 4), "type" = /obj/item/ammo_magazine/ak47),
		"vest" = list("label" = "Carrier vest", "room" = "workbench", "level" = 3, "minutes" = 60, "inputs" = list("/obj/item/stack/material/kevlar" = 10, "/obj/item/stack/material/steel" = 5), "type" = /obj/item/clothing/accessory/armor/nomads/pcarrierblack),
		"bandages" = list("label" = "5 cloth bandages", "room" = "medstation", "level" = 1, "minutes" = 10, "inputs" = list("/obj/item/stack/material/cloth" = 4), "type" = /obj/item/stack/medical/bruise_pack/bint, "amount" = 5),
		"splints" = list("label" = "2 splints", "room" = "medstation", "level" = 1, "minutes" = 10, "inputs" = list("/obj/item/stack/material/wood" = 4), "type" = /obj/item/stack/medical/splint, "amount" = 2),
		"bandage_bale" = list("label" = "15 cloth bandages", "room" = "medstation", "level" = 2, "minutes" = 20, "inputs" = list("/obj/item/stack/material/cloth" = 8), "type" = /obj/item/stack/medical/bruise_pack/bint, "amount" = 15),
		"boiled_rice" = list("label" = "Boiled rice", "room" = "kitchen", "level" = 1, "minutes" = 10, "inputs" = list("/obj/item/weapon/reagent_containers/food/snacks/rice" = 1, "/obj/item/weapon/reagent_containers/food/drinks/can/water" = 1), "type" = /obj/item/weapon/reagent_containers/food/snacks/boiledrice),
		"pemmican" = list("label" = "Pemmican", "room" = "kitchen", "level" = 2, "minutes" = 30, "inputs" = list("/obj/item/weapon/reagent_containers/food/snacks/driedmeat" = 2), "type" = /obj/item/weapon/reagent_containers/food/snacks/pemmican),
		"water_bottle" = list("label" = "Large bottle of water", "room" = "water", "level" = 1, "minutes" = 40, "inputs" = list("/obj/item/stack/material/cloth" = 1), "type" = /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water),
		"water_bottle_fast" = list("label" = "Large bottle of water, fine filter", "room" = "water", "level" = 2, "minutes" = 20, "inputs" = list("/obj/item/stack/material/cloth" = 1), "type" = /obj/item/weapon/reagent_containers/food/drinks/bottle/plastic/large/water))

/// Returns player facing text listing the money and items in needs.
/proc/extraction_needs_text(list/needs)
	var/list/parts = list()
	for (var/key in needs)
		if (real_currencies()[key])
			parts += currency_text(key, needs[key])
			continue
		var/path = text2path(key)
		if (path == /obj/item/extraction_salvage)
			parts += "[needs[key]] workshop parts"
			continue
		var/atom/proto = path
		parts += "[needs[key]] [initial(proto.name)]"
	return jointext(parts, ", ")

// Finds what pays for `needs` among the room's own uninsured roots.
// Returns list("take" = stack -> count, "sold" = items, "money" = change of the cash box) or null.
/// Works out how to pay the needs list from the items in S's home. Returns a payment plan list, or null when it cannot be covered.
/obj/map_metadata/extraction_survival/proc/room_payment(datum/extraction_session/S, list/needs)
	var/list/take = list()
	var/list/sold = list()
	var/list/money = list()
	var/list/roots = home_roots(S)
	for (var/key in needs)
		var/count = needs[key]
		if (real_currencies()[key])
			var/list/plan = money_payment(S, key, count)
			if (!plan) return null
			for (var/note in plan["take"]) take[note] = plan["take"][note]
			money += plan["money"]
			continue
		var/path = text2path(key)
		if (path == /obj/item/extraction_salvage)
			for (var/obj/item/extraction_salvage/I in roots)
				if (count <= 0) break
				if (!I.extraction_insurance_token && !I.extraction_secure_stored && !I.contents.len)
					sold += I
					count--
		else if (!ispath(path, /obj/item/stack))
			for (var/obj/item/I in roots)
				if (count <= 0) break
				if (I.type == path && !I.extraction_insurance_token && !I.extraction_secure_stored && !(I in sold))
					sold += I
					count--
		else
			for (var/obj/item/stack/I in roots)
				if (count <= 0) break
				if (I.type == path && !I.extraction_insurance_token && !I.extraction_secure_stored && !take[I])
					take[I] = min(I.amount, count)
					count -= take[I]
		if (count > 0) return null
	return list("take" = take, "sold" = sold, "money" = money)

/// Returns TRUE when H can still use a room quote: same profile digest, same stash and not yet expired.
/obj/map_metadata/extraction_survival/proc/room_quote_current(mob/living/human/H, digest, expires)
	var/datum/extraction_session/S = H.extraction_session
	return supply_access(H) && world.time <= expires && md5(json_encode(S.profile)) == digest && json_encode(records(home_roots(S))) == json_encode(S.profile["stash"])

/// Upgrades the given room of H's house by one level, charging its cost. Returns TRUE on success.
/obj/map_metadata/extraction_survival/proc/room_upgrade(mob/living/human/H, room)
	if (!supply_access(H) || !save_home(H.extraction_session)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/list/spec = extraction_safehouse_rooms()[room]
	if (!spec) return FALSE
	var/level = extraction_room_level(S.profile, room) + 1
	if (level > length(spec["costs"]))
		to_chat(H, "The [lowertext(spec["name"])] is already at its highest level.")
		return FALSE
	if (level > S.profile["level"])
		to_chat(H, "Upgrade the house to level [level] first.")
		return FALSE
	var/list/needs = spec["costs"][level]
	if (!room_payment(S, needs))
		to_chat(H, "The [lowertext(spec["name"])] level [level] needs [extraction_needs_text(needs)] in your room.")
		return FALSE
	var/digest = md5(json_encode(S.profile))
	var/expires = world.time + 2 MINUTES
	if (!confirm_trade(H, "Safe house rooms", "Build the [lowertext(spec["name"])] to level [level] for [extraction_needs_text(needs)]? [spec["about"]]") || !room_quote_current(H, digest, expires)) return FALSE
	var/list/payment = room_payment(S, needs)
	if (!payment) return FALSE
	var/list/old_rooms = S.profile["rooms"]
	var/list/rooms = islist(old_rooms) ? old_rooms.Copy() : list()
	rooms[room] = level
	if (!trader_commit(S, payment["take"], payment["sold"], list(), 0, list("rooms" = rooms), payment["money"])) return FALSE
	to_chat(H, "The [lowertext(spec["name"])] is now level [level]. Stash capacity: [S.capacity()].")
	return TRUE

/// Returns how many minutes profile P needs for recipe, less with a generator that has fuel.
/proc/extraction_room_minutes(list/P, list/recipe)
	if (!P["generator_fuel"]) return recipe["minutes"]
	var/static/list/faster = list(75, 60, 50)
	var/level = extraction_room_level(P, "generator")
	return level ? ceil(recipe["minutes"] * faster[level] / 100) : recipe["minutes"]

/// Pours a full can of petrol from H's room into the generator. Returns TRUE on success.
/obj/map_metadata/extraction_survival/proc/room_refuel(mob/living/human/H)
	if (!supply_access(H) || !save_home(H.extraction_session)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/fuel = S.profile["generator_fuel"] || 0
	if (!extraction_room_level(S.profile, "generator")) return FALSE
	if (fuel + 10 > EXTRACTION_GENERATOR_TANK)
		to_chat(H, "The generator's tank is nearly full.")
		return FALSE
	for (var/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/can in home_roots(S))
		if (can.extraction_insurance_token || can.extraction_secure_stored || can.reagents.get_reagent_amount("gasoline") < 100) continue
		if (!trader_commit(S, list(), list(can), list(), 0, list("generator_fuel" = fuel + 10))) return FALSE
		to_chat(H, "The generator has fuel for [fuel + 10] jobs.")
		return TRUE
	to_chat(H, "Put a full can of petrol in your room first.")
	return FALSE

/// Gives H what their rooms do for them on a raid: a full stomach, no thirst and a steadier aim.
/obj/map_metadata/extraction_survival/proc/room_raid_benefits(mob/living/human/H)
	var/list/P = H.extraction_session.profile
	if (extraction_room_level(P, "kitchen")) H.nutrition = H.max_nutrition
	if (extraction_room_level(P, "water")) H.water = H.max_water
	for (var/skill in list("pistol", "rifle", "machinegun"))
		H.setStat(skill, STAT_NORMAL + extraction_room_level(P, "range") * 10)

/// Starts the room job for recipe_id for H, consuming its inputs. Returns TRUE when the job started.
/obj/map_metadata/extraction_survival/proc/room_start(mob/living/human/H, recipe_id)
	if (!supply_access(H) || !save_home(H.extraction_session)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/list/recipe = extraction_safehouse_recipes()[recipe_id]
	if (!recipe || extraction_room_level(S.profile, recipe["room"]) < recipe["level"]) return FALSE
	var/list/jobs = islist(S.profile["jobs"]) ? S.profile["jobs"] : list()
	for (var/list/job in jobs)
		if (job["room"] == recipe["room"])
			to_chat(H, "That room is still busy.")
			return FALSE
	if (jobs.len >= 4 || !room_payment(S, recipe["inputs"]))
		to_chat(H, "[recipe["label"]] needs [extraction_needs_text(recipe["inputs"])] in your room.")
		return FALSE
	var/minutes = extraction_room_minutes(S.profile, recipe)
	var/fuel = S.profile["generator_fuel"]
	var/digest = md5(json_encode(S.profile))
	var/expires = world.time + 2 MINUTES
	if (!confirm_trade(H, "Safe house work", "Make [recipe["label"]] from [extraction_needs_text(recipe["inputs"])]? It is ready in [minutes] minutes, even while you are away.") || !room_quote_current(H, digest, expires)) return FALSE
	var/list/payment = room_payment(S, recipe["inputs"])
	if (!payment) return FALSE
	var/list/new_jobs = json_decode(json_encode(jobs))
	new_jobs += list(list("id" = md5("[S.owner]:[recipe_id]:[S.profile["revision"]]:[world.realtime]"), "room" = recipe["room"], "recipe" = recipe_id, "done" = num2text(extraction_minutes_now() + minutes, 12)))
	if (!trader_commit(S, payment["take"], payment["sold"], list(), 0, fuel && minutes < recipe["minutes"] ? list("jobs" = new_jobs, "generator_fuel" = fuel - 1) : list("jobs" = new_jobs))) return FALSE
	to_chat(H, "[recipe["label"]] started. Collect it at the terminal in [minutes] minutes.")
	return TRUE

/// Collects finished room jobs for H and delivers their products. Returns the number of jobs collected.
/obj/map_metadata/extraction_survival/proc/room_collect(mob/living/human/H)
	if (!supply_access(H) || !save_home(H.extraction_session)) return 0
	var/datum/extraction_session/S = H.extraction_session
	var/list/jobs = islist(S.profile["jobs"]) ? S.profile["jobs"] : list()
	var/list/kept = list()
	var/list/given = list()
	var/now = extraction_minutes_now()
	for (var/list/job in jobs)
		if (text2num(job["done"]) > now)
			kept += list(job)
			continue
		var/list/recipe = extraction_safehouse_recipes()[job["recipe"]]
		given += extraction_trader_product(recipe)
	if (!given.len)
		to_chat(H, "Nothing is ready yet.")
		return 0
	if (!trader_commit(S, list(), list(), given, 0, list("jobs" = kept)))
		for (var/obj/item/I in given) qdel(I)
		to_chat(H, "Make space in your stash first.")
		return 0
	to_chat(H, "Collected [given.len] finished job\s. They are in your room.")
	return given.len

/// Opens the room management menu for H to upgrade rooms, start jobs and collect results.
/obj/map_metadata/extraction_survival/proc/manage_rooms(mob/living/human/H)
	if (!supply_access(H)) return
	var/datum/extraction_session/S = H.extraction_session
	var/list/rooms = extraction_safehouse_rooms()
	var/list/lines = list()
	var/list/options = list()
	var/now = extraction_minutes_now()
	for (var/id in rooms)
		var/level = extraction_room_level(S.profile, id)
		var/max_level = length(rooms[id]["costs"])
		lines += "[rooms[id]["name"]] level [level] of [max_level]"
		if (level < max_level) options["Build [rooms[id]["name"]] to level [level + 1] ([extraction_needs_text(rooms[id]["costs"][level + 1])])"] = list("upgrade", id)
	for (var/list/job in S.profile["jobs"])
		var/left = text2num(job["done"]) - now
		lines += "[extraction_safehouse_recipes()[job["recipe"]]["label"]]: [left > 0 ? "[left] min left" : "ready"]"
	for (var/recipe_id in extraction_safehouse_recipes())
		var/list/recipe = extraction_safehouse_recipes()[recipe_id]
		if (extraction_room_level(S.profile, recipe["room"]) >= recipe["level"]) options["Make [recipe["label"]] ([extraction_needs_text(recipe["inputs"])], [extraction_room_minutes(S.profile, recipe)] min)"] = list("start", recipe_id)
	if (extraction_room_level(S.profile, "generator"))
		lines += "Generator fuel for [S.profile["generator_fuel"] || 0] jobs"
		options["Refuel the generator (1 full can of petrol)"] = list("refuel")
	if (length(S.profile["jobs"])) options["Collect finished work"] = list("collect")
	var/list/choice = options[WWinput(H, "[jointext(lines, ". ")]. Rooms are paid for with what is in your room and cash box. Stash capacity: [S.capacity()].", "Safe house rooms", "Cancel", options + list("Cancel"))]
	if (!islist(choice) || !supply_access(H)) return
	switch (choice[1])
		if ("upgrade") room_upgrade(H, choice[2])
		if ("start") room_start(H, choice[2])
		if ("refuel") room_refuel(H)
		if ("collect") room_collect(H)

