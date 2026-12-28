// What the Outbreak county adds to the zombie city's buildings: more kinds of
// shop, places a town has one of, stocked shelves, lone places by the road,
// and what happened to each building before anybody came (locked, alarmed,
// held by survivors who did not make it).

/datum/zombie_city_building
	/// OUTBREAK_LOCKED and so on (outbreak/homes.dm).
	var/marks = 0
	/// What wall_style() says of it, once that was asked (outbreak/homes.dm).
	var/list/look = null

/datum/zombie_city_generator/block/choose_kind(district, lot_width)
	var/roll = rng.between(1, 100)
	if (district == "commercial" && lot_width < 18)
		return roll <= 22 ? "grocery" : (roll <= 32 ? "pharmacy" : (roll <= 45 ? "hardware_store" : (roll <= 58 ? "clothes" : (roll <= 71 ? "diner" : (roll <= 79 ? "books" : (roll <= 87 ? "laundry" : (roll <= 91 ? "guns" : "apartment")))))))
	if (district == "downtown")
		return roll <= 30 ? "office" : (roll <= 60 ? "apartment" : (roll <= 70 ? "grocery" : (roll <= 77 ? "pharmacy" : (roll <= 87 ? "clothes" : (roll <= 95 ? "diner" : "books")))))
	return ..()

/datum/zombie_city_generator/block/new_building(datum/zombie_city_block/B, x1, y1, x2, y2, kind)
	var/datum/zombie_city_building/D = ..()
	switch (kind)
		if ("clothes", "diner", "books", "laundry", "church")
			D.table = kind
		if ("guns", "firestation")
			D.table = kind == "guns" ? "guns" : "fire"
			D.tier = 2
		if ("storage")
			D.table = "storage"
			D.tier = 2
	return D

/datum/zombie_city_generator/block/floor_code(kind)
	switch (kind)
		if ("clothes", "church")
			return ZC_FLOOR_WOOD
		if ("diner", "books", "laundry", "guns")
			return ZC_FLOOR_TILE
	return ..()

/datum/zombie_city_generator/block/wall_code(kind, district)
	if (kind == "storage" || kind == "firestation")
		return ZC_WALL_BLOCKS
	return ..()

/// A church stands on a lawn and a garage behind its forecourt; the other special buildings fill their block.
/datum/zombie_city_generator/block/fill_block(datum/zombie_city_block/B)
	if (B.special == "garage" && w >= 14 && h >= 20)
		fill_rect(2, 2, w - 1, h - 1, ZC_PARKING)
		layout.pois["garage"] = add_lone(B, 3, 10, w - 2, h - 2, "garage", SOUTH)
		return
	if (B.special != "church" || w < 20 || h < 24)
		return ..()
	fill_rect(2, 2, w - 1, h - 1, ZC_YARD_GRASS)
	var/left = round(w / 2) - 6
	var/low = round(h / 2) - 8
	layout.pois["church"] = add_lone(B, left, low, left + 12, low + 16, "church", SOUTH)
	for (var/n in 1 to 10)
		plant(rng.between(2, w - 1), rng.between(2, h - 1))

/// Lays out the kinds of building the zombie city does not have.
/datum/zombie_city_generator/block/proc/furnish_other(datum/zombie_city_building/D, datum/zombie_city_block/B)
	var/ix1 = D.x1 + 1
	var/ix2 = D.x2 - 1
	var/depth = D.y2 - D.y1 - 1
	var/width = ix2 - ix1 + 1
	switch (D.kind)
		if ("clothes", "books", "guns", "diner")
			layout_shop(D, B, ix1, ix2, width, depth)
		if ("laundry")
			add_room(D, ix1, depth_row(D, 0), ix2, depth_row(D, depth - 1), "laundry")
		if ("firestation")
			layout_garage(D, B, ix1, ix2, width, depth)
			for (var/k = 2, k < depth - 1, k += 2)
				if (!beside_door(ix1, depth_row(D, k)))
					set_prop(ix1, depth_row(D, k), /obj/structure/closet)
		if ("storage")
			layout_warehouse(D, B, ix1, ix2, width, depth)
			for (var/k = 2 to depth - 2)
				for (var/x in list(ix1, ix2))
					if (rng.chance(55) && !beside_door(x, depth_row(D, k)) && !props[index(x, depth_row(D, k))] && passable(cell(x, depth_row(D, k))))
						set_prop(x, depth_row(D, k), /obj/structure/closet/crate)
		if ("church")
			var/datum/zombie_city_room/nave = add_room(D, ix1, depth_row(D, 0), ix2, depth_row(D, depth - 1), "nave")
			var/middle = round((ix1 + ix2) / 2)
			// Pews on both sides of the aisle, all looking at the altar at the far end.
			for (var/k = 3, k <= depth - 5, k += 2)
				for (var/x in ix1 + 1 to ix2 - 1)
					if (x != middle && !beside_door(x, depth_row(D, k)))
						set_prop(x, depth_row(D, k), /obj/structure/bed/chair/wood, FALSE)
						facing[index(x, depth_row(D, k))] = D.facing == NORTH ? SOUTH : NORTH
			set_prop(middle, depth_row(D, depth - 2), /obj/structure/table/wood)
			set_prop(middle, depth_row(D, depth - 1), /obj/structure/cross, FALSE)
			set_prop(nave.x1, depth_row(D, depth - 1), /obj/structure/closet/cabinet)
			set_prop(nave.x2, depth_row(D, depth - 1), /obj/structure/closet/crate)
		else
			return FALSE
	clear_door_approaches(D)
	furnish_level(D, B)
	return TRUE

/// Stands mannequins about in a clothes shop.
/datum/zombie_city_generator/block/proc/place_mannequins(datum/zombie_city_building/D)
	if (D.kind != "clothes" || planning_upper)
		return
	var/left = rng.between(1, 3)
	for (var/n in 1 to 12)
		var/x = rng.between(D.x1 + 1, D.x2 - 1)
		var/y = rng.between(D.y1 + 1, D.y2 - 1)
		if (props[index(x, y)] || !passable(cell(x, y)) || is_door(cell(x, y)) || beside_door(x, y))
			continue
		if (props[index(x - 1, y)] || props[index(x + 1, y)] || props[index(x, y - 1)] || props[index(x, y + 1)])
			continue
		set_prop(x, y, /obj/structure/mannequin/shop)
		if (!--left)
			return

/// Returns what a workshop makes: list(loot table, list of bench types that stand side by side).
/datum/zombie_city_generator/block/proc/workshop_trade()
	switch (rng.between(1, 6))
		if (1, 2)
			return list("garage", list(/obj/structure/component_workbench/armor, /obj/structure/component_workbench/toolsmith, /obj/structure/anvil))
		if (3)
			return list("joinery", list(/obj/structure/component_workbench/joiner, /obj/structure/workshop_machine/lathe/pole))
		if (4)
			return list("pottery", list(/obj/structure/workshop_machine/potters_wheel, /obj/structure/workshop_machine/brick_bench, /obj/structure/furnace/kiln))
		if (5)
			return list("glassworks", list(/obj/structure/workshop_machine/glass_bench, /obj/structure/furnace/kiln, /obj/structure/anvil))
	return list("weaving", list(/obj/structure/spinning, /obj/structure/loom, /obj/structure/workshop_machine/sewing_machine))

/// Puts benches, or the bench of its trade, in the back of a shop or workshop that has them.
/datum/zombie_city_generator/block/proc/place_bench(datum/zombie_city_building/D, list/benches)
	if (planning_upper)
		return
	benches = benches || list(
		"guns" = list(/obj/structure/gunbench),
		"clothes" = list(/obj/structure/workshop_machine/sewing_machine),
		"laundry" = list(/obj/structure/workshop_machine/sewing_machine),
		"hardware" = list(/obj/structure/component_workbench/joiner),
		"garage" = list(/obj/structure/component_workbench/toolsmith, /obj/structure/anvil))[D.kind]
	if (!benches || !rng.chance(D.kind == "guns" || D.kind == "workshop" ? 70 : 35))
		return
	var/depth = D.y2 - D.y1 - 1
	for (var/k = depth - 1, k >= 1, k--)
		for (var/x in D.x1 + 1 to D.x2 - 1)
			var/y = depth_row(D, k)
			if (props[index(x, y)] || !passable(cell(x, y)) || is_door(cell(x, y)) || beside_door(x, y))
				continue
			set_prop(x, y, benches[1])
			benches.Cut(1, 2)
			if (!benches.len)
				return

/datum/zombie_city_generator/block/room_furniture(kind)
	if (kind == "laundry")
		return list(list(/obj/machinery/washing_machine, TRUE), list(/obj/structure/closet/crate/bin, TRUE), list(/obj/machinery/washing_machine, TRUE))
	if (kind == "landing")
		return list(list(/obj/structure/bookcase, TRUE), list(/obj/structure/table/wood, TRUE), list(/obj/structure/closet, TRUE))
	return ..()

/// Decides what happened to every building before anybody came.
/datum/zombie_city_generator/block/proc/mark_buildings()
	for (var/datum/zombie_city_building/D in layout.buildings)
		if (D.kind == "house")
			if (rng.chance(3))
				D.marks = OUTBREAK_HELD | OUTBREAK_LOCKED
				D.table = "survivor"
				D.tier = 3
				lay_dead(D, rng.between(1, 2))
			else
				if (rng.chance(35))
					D.marks |= OUTBREAK_LOCKED
				if (rng.chance(4))
					D.marks |= OUTBREAK_ALARMED
				if (rng.chance(5))
					lay_dead(D, 1)
		else if (D.kind != "church" && D.kind != "apartment")
			if (rng.chance(30))
				D.marks |= OUTBREAK_LOCKED
			if (rng.chance(D.kind == "guns" ? 60 : 10))
				D.marks |= OUTBREAK_ALARMED

/// Lays count bodies on free floor in D.
/datum/zombie_city_generator/block/proc/lay_dead(datum/zombie_city_building/D, count)
	for (var/n in 1 to count * 6)
		var/x = rng.between(D.x1 + 1, D.x2 - 1)
		var/y = rng.between(D.y1 + 1, D.y2 - 1)
		if (props[index(x, y)] || !passable(cell(x, y)) || is_door(cell(x, y)))
			continue
		set_prop(x, y, /obj/structure/outbreak_body, FALSE)
		if (--count <= 0)
			return

/// Puts goods on the shelves of shops.
/datum/zombie_city_generator/block/proc/stock_shelves()
	for (var/datum/zombie_city_building/D in layout.buildings)
		for (var/x in D.x1 + 1 to D.x2 - 1)
			for (var/y in D.y1 + 1 to D.y2 - 1)
				if (props[index(x, y)] == /obj/structure/table/rack/shelf/store && rng.chance(30))
					loose[index(x, y)] = list(D.table, 1)

/// Plans the lone places that are neither house, station nor farm. Returns FALSE for a kind it does not know.
/datum/zombie_city_generator/block/proc/fill_other_lot(datum/zombie_city_block/B, kind, way)
	switch (kind)
		if ("camp")
			var/x = rng.between(9, w - 9)
			var/y = rng.between(8, h - 8)
			set_prop(x, y, /obj/structure/furnace/kiln/stone/campfire)
			for (var/list/place in list(list(-3, 1), list(3, -1), list(0, 3)))
				if (rng.chance(75))
					set_prop(x + place[1], y + place[2], /obj/structure/bed/bedroll/cloth, FALSE)
					if (rng.chance(60))
						tents["[index(x + place[1], y + place[2])]"] = TRUE
			set_prop(x + 2, y + 2, /obj/structure/closet/crate)
			tables[index(x + 2, y + 2)] = "camp"
			tiers[index(x + 2, y + 2)] = 2
			loose[index(x - 1, y - 2)] = list("camp", 1)
			if (rng.chance(50))
				set_prop(x - 2, y - 1, /obj/structure/outbreak_body, FALSE)
		if ("scrapyard")
			fill_rect(1, 1, w, h, ZC_YARD_DIRT)
			for (var/n in 1 to 14)
				set_prop(rng.between(2, w - 3), rng.between(2, h - 3), rng.chance(60) ? /obj/structure/props/car_wreck : /obj/structure/props/junk, rng.chance(60))
			add_lone(B, 3, way == SOUTH ? 3 : h - 11, 12, way == SOUTH ? 11 : h - 3, "workshop", way)
			set_prop(14, way == SOUTH ? 5 : h - 5, /obj/structure/closet/crate/rover_trailer/goods)
		if ("church")
			add_lone(B, 6, 3, 18, h - 2, "church", way)
			for (var/n in 1 to 4)
				plant(rng.between(1, w), rng.between(1, h))
		if ("storage")
			fill_rect(1, 1, w, h, ZC_PARKING)
			add_lone(B, 4, 4, w - 3, h - 4, "storage", way)
		else
			return FALSE
	return TRUE
