// Where the dead of the county are when the world begins, and what they wear.

/// What the dead on a square of ground number, by what stands there; a square varies from a third to more than twice that.
/proc/outbreak_density(place)
	switch (place)
		if ("hospital", "police")
			return 9
		if ("downtown")
			return 7
		if ("commercial", "hardware", "garage")
			return 5
		if ("industrial")
			return 4
		if ("residential")
			return 3
		if ("lot")
			return 1.5
	return 0.12

/// Returns what stands at x, y: a special building's kind, a town district, "lot" beside a highway, or "country".
/datum/ground_source/outbreak/proc/place_at(x, y)
	var/datum/outbreak_cell/C = cell_at(round((x - 1) / OUTBREAK_CELL), round((y - 1) / OUTBREAK_CELL))
	if (C?.columns && x >= C.x1 && x <= C.x2 && y >= C.y1 && y <= C.y2)
		var/column = 0
		var/row = 0
		for (var/n in 1 to C.columns.len - 1)
			if (x >= C.columns[n][1])
				column = n
		for (var/n in 1 to C.rows.len - 1)
			if (y >= C.rows[n][1])
				row = n
		if (column && row)
			return C.specials["[column],[row]"] || district_at(C, column, row)
	for (var/list/lot in C?.lots)
		if (x >= lot[1] - 8 && x <= lot[3] + 8 && y >= lot[2] - 8 && y <= lot[4] + 8)
			return "lot"
	return "country"

/// Returns how many of the dead square cx, cy starts with.
/datum/ground_source/outbreak/proc/dead_in(cx, cy)
	var/key = "[cx],[cy]"
	if (!isnull(dead_counts[key]))
		return dead_counts[key]
	if (!cell_at(round(cx * GROUND_SQUARE / OUTBREAK_CELL), round(cy * GROUND_SQUARE / OUTBREAK_CELL)))
		return 0 // off the map
	if (dead_counts.len > 6000)
		dead_counts.Cut()
	// Four spots of the square, as a block is about as large as one.
	. = 0
	for (var/n in 0 to 3)
		. += outbreak_density(place_at(cx * GROUND_SQUARE + 8 + (n % 2) * 16, cy * GROUND_SQUARE + 8 + round(n / 2) * 16)) / 4
	var/roll = ground_hash(seed, cx, cy, 120) % 1000
	if (. < 0.5 && roll < 12)
		// A horde out in the fields.
		. = 8 + roll
	else
		. *= 0.3 + (roll / 1000) ** 2 * 2.1
	dead_counts[key] = .

/// Returns the clothes of someone who died at x, y, as a list of types worn from the skin out.
/datum/ground_source/outbreak/proc/outfit_at(x, y)
	. = list()
	var/place = place_at(x, y)
	var/roll = rand(1, 100)
	if (roll <= 3)
		. += /obj/item/clothing/under/police
		if (prob(50))
			. += /obj/item/clothing/head/traffic_police
		return
	switch (place)
		if ("hospital")
			if (roll < 50)
				return list(pick(/obj/item/clothing/under/scrubs, /obj/item/clothing/under/scrubs/blue, /obj/item/clothing/under/scrubs/navy, /obj/item/clothing/under/paramedic))
			if (roll < 65)
				return list(/obj/item/clothing/under/doctor, /obj/item/clothing/suit/storage/jacket/doctor)
		if ("police")
			if (roll < 60)
				. = list(/obj/item/clothing/under/police)
				if (prob(40))
					. += /obj/item/clothing/suit/storage/jacket/police
				return
			if (roll < 75)
				return list(/obj/item/clothing/under/prisoner)
		if ("industrial", "garage", "hardware")
			if (roll < 65)
				. = list(pick(/obj/item/clothing/under/industrial1, /obj/item/clothing/under/industrial2, /obj/item/clothing/under/industrial3, /obj/item/clothing/under/mechanic_outfit))
				if (prob(40))
					. += pick(/obj/item/clothing/suit/storage/jacket/highvis, /obj/item/clothing/head/helmet/modern/hardhat/yellow, /obj/item/clothing/head/helmet/modern/hardhat/orange)
				return
		if ("country", "lot")
			if (roll < 45)
				. = list(/obj/item/clothing/under/farmer_outfit)
				if (prob(30))
					. += /obj/item/clothing/head/cowboyhat
				return
			if (roll < 52)
				return list(/obj/item/clothing/under/firefighter)
	. = list(pick(/obj/item/clothing/under/modern1, /obj/item/clothing/under/modern2, /obj/item/clothing/under/modern3, /obj/item/clothing/under/modern4, /obj/item/clothing/under/modern7, /obj/item/clothing/under/modern8, /obj/item/clothing/under/sundress/blue, /obj/item/clothing/under/sundress/red, /obj/item/clothing/under/blue_shorts, /obj/item/clothing/under/red_shorts))
	if (prob(25))
		. += pick(/obj/item/clothing/suit/storage/jacket/charcoal_suit, /obj/item/clothing/suit/storage/jacket/navy_suit, /obj/item/clothing/suit/storage/jacket/bluevest, /obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown)
	if (prob(8))
		. += pick(/obj/item/weapon/storage/backpack/satchel, /obj/item/weapon/storage/backpack/duffel, /obj/item/weapon/storage/backpack/civbag)
