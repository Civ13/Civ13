// Where people are and have been on streamed ground (streamed_ground.dm), one
// number per square. Everyone there warms it by one a second and it halves
// every GROUND_HEAT_HALF. The loader takes warm squares first and gives cold
// ones up first. A horde can follow it: hottest_near() points at the busiest
// place around, and warm() takes a gunshot or an alarm as well as footsteps.
//
// Only squares someone has been near have an entry, so it costs nothing for
// the rest of the map, loaded or not.

/datum/streamed_ground
	/// "cx,cy" -> list(heat, world.time it was worked out).
	var/list/heat = list()
	var/heat_at = 0
	var/heat_pruned = 0

/// Returns the heat of the square with this key now.
/datum/streamed_ground/proc/heat_of(key)
	if (heat.len)
		var/list/entry = heat[key]
		if (entry)
			return entry[1] * 2 ** (-(world.time - entry[2]) / GROUND_HEAT_HALF)
	if (sidecar_open)
		var/comma = findtext(key, ",")
		if (comma)
			return sidecar_heat_get(text2num(copytext(key, 1, comma)), text2num(copytext(key, comma + 1))) / 1000
	return 0

/// Returns the heat of the square tile x, y lies in.
/datum/streamed_ground/proc/heat_at(x, y)
	var/cx = round((x - 1) / GROUND_SQUARE)
	var/cy = round((y - 1) / GROUND_SQUARE)
	if (sidecar_open && !heat.len)
		return sidecar_heat_get(cx, cy) / 1000
	return heat_of("[cx],[cy]")

/// Adds heat to the square tile x, y lies in: 1 is one person there for a second.
/datum/streamed_ground/proc/warm(x, y, amount = 1)
	var/cx = round((x - 1) / GROUND_SQUARE)
	var/cy = round((y - 1) / GROUND_SQUARE)
	if (sidecar_open)
		sidecar_warm(cx, cy, amount)
		return
	var/key = "[cx],[cy]"
	heat[key] = list(heat_of(key) + amount, world.time)

/// Lets visitors warm the ground they are on, and forgets places gone cold.
/datum/streamed_ground/proc/warm_visitors(list/visitors)
	var/since = world.time - heat_at
	if (since < GROUND_HEAT_EVERY)
		return
	heat_at = world.time
	var/amt = min(since, 50) / 10
	if (sidecar_open && outbreak_shim_has_batch && visitors.len > 1)
		var/amt_milli = round(amt * 1000)
		var/list/triples = list()
		for (var/V as anything in visitors)
			if (islist(V) && length(V) >= 2)
				triples += round((V[1] - 1) / GROUND_SQUARE)
				triples += round((V[2] - 1) / GROUND_SQUARE)
				triples += amt_milli
				continue
			var/atom/AV = V
			var/turf/T = get_turf(AV)
			if (T && T.z == z)
				triples += round((T.x - 1) / GROUND_SQUARE)
				triples += round((T.y - 1) / GROUND_SQUARE)
				triples += amt_milli
		if (triples.len)
			sidecar_warm_batch(triples)
	else
		for (var/V as anything in visitors)
			if (islist(V) && length(V) >= 2)
				warm(V[1], V[2], amt)
				continue
			var/atom/AV = V
			var/turf/T = get_turf(AV)
			if (T && T.z == z)
				warm(T.x, T.y, amt)
	if (world.time - heat_pruned < GROUND_HEAT_HALF)
		return
	heat_pruned = world.time
	if (sidecar_open)
		sidecar_heat_decay(1000)
	if (heat.len)
		for (var/key in heat)
			if (heat_of(key) < 1)
				heat -= key

/// Returns the middle tile, as list(x, y), of the warmest square within reach tiles of x, y, or null when all of it is cold.
/datum/streamed_ground/proc/hottest_near(x, y, reach = 200)
	if (sidecar_open && !heat.len)
		var/cx = round((x - 1) / GROUND_SQUARE)
		var/cy = round((y - 1) / GROUND_SQUARE)
		var/rad = round((reach + GROUND_SQUARE - 1) / GROUND_SQUARE)
		var/list/hot = sidecar_hottest(cx, cy, rad)
		if (islist(hot) && hot.len == 3 && hot[3] >= 1000)
			return list((hot[1] + 0.5) * GROUND_SQUARE, (hot[2] + 0.5) * GROUND_SQUARE)
		return null
	var/best = 1
	for (var/cx = max(0, round((x - 1 - reach) / GROUND_SQUARE)) to min(width / GROUND_SQUARE - 1, round((x - 1 + reach) / GROUND_SQUARE)))
		for (var/cy = max(0, round((y - 1 - reach) / GROUND_SQUARE)) to min(height / GROUND_SQUARE - 1, round((y - 1 + reach) / GROUND_SQUARE)))
			var/here = heat_of("[cx],[cy]")
			if (here > best)
				best = here
				. = list((cx + 0.5) * GROUND_SQUARE, (cy + 0.5) * GROUND_SQUARE)

/// Returns how long a square with pre-fetched warmth stays once nobody is near.
/datum/streamed_ground/proc/linger_from_heat(warmth)
	if (memory_tight())
		return 0
	return GROUND_LINGER + (GROUND_LINGER_WARM - GROUND_LINGER) * min(1, warmth / GROUND_HEAT_WARM)

/// Returns how long square key stays once nobody is near: longer where people keep coming, not at all when memory is short.
/datum/streamed_ground/proc/linger(key)
	if (memory_tight())
		return 0
	return GROUND_LINGER + (GROUND_LINGER_WARM - GROUND_LINGER) * min(1, heat_of(key) / GROUND_HEAT_WARM)
