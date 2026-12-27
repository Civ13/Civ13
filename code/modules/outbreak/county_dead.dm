// Where the dead of the county are when the world begins.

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
