// Low-water fords (docs/river-flood.md, "Fords"). When a river runs low, the
// deep water along its banks falls far enough to wade: first the tiles beside
// the bank, then, in a real drought, two tiles out. A narrow river opens a
// crossing in the dry months and closes it again when the rains come. Nothing
// ticks: a reach's ford width is set with its stage, and a tile asks how far
// it is from the bank, once, when someone steps in.

// Flow against an ordinary year's at or under which the edge, and two tiles
// out, can be waded. A river with no rain settles at 0.5 (0.3 in summer and
// dry seasons), so a dry spell opens the edges and a dry season the wider fords.
#define FORD_RATIO_EDGE 0.42
#define FORD_RATIO_WIDE 0.33
// Step delay wading a ford, before footwear: slower than the shallows (3),
// far quicker than swimming (20).
#define FORD_STEP 8
// Tiles out from the bank the search looks: one more than the widest ford.
#define FORD_BANK_SEARCH 2

/datum/river_flood
	// Per reach: tiles out from the bank its deep water can be waded (0, 1 or 2).
	var/list/ford_width = null
	// TRUE while some reach can be waded anywhere.
	var/fords_open = FALSE

// Tiles from this deep water to the nearest bank or shallows, capped at 3. The
// banks of a river never move, so it is worked out once per tile.
/turf/floor/beach/water/deep/var/tmp/ford_bank = -1

/// Returns how far this deep water tile is from the nearest bank, cached after the first search.
/turf/floor/beach/water/deep/proc/ford_bank_distance()
	if (ford_bank >= 0)
		return ford_bank
	. = FORD_BANK_SEARCH + 1
	for (var/turf/T in range(FORD_BANK_SEARCH, src))
		// Cliffs and walls are no bank to wade out from.
		if (T.density || istype(T, /turf/floor/beach/water/deep))
			continue
		var/d = max(abs(T.x - x), abs(T.y - y))
		if (d < .)
			. = d
	ford_bank = .

// After every change to the stages (river_flood.dm, stages_changed()).
/// Updates how wide the fords are at each river reach from the flow, and whether any are open.
/datum/river_flood/proc/fords_update()
	if (!islist(ford_width) || ford_width.len != count)
		ford_width = new /list(count)
	fords_open = FALSE
	for (var/i in 1 to count)
		var/ratio = flow_ratio(i)
		var/w = ratio <= FORD_RATIO_WIDE ? 2 : (ratio <= FORD_RATIO_EDGE ? 1 : 0)
		ford_width[i] = w
		if (w)
			fords_open = TRUE

// TRUE when the river has fallen low enough here to wade instead of swim.
/// Returns TRUE when deep water turf T is currently shallow enough to ford.
/proc/river_ford_at(turf/T)
	var/turf/floor/beach/water/deep/D = T
	if (!istype(D) || D.salty || !map)
		return FALSE
	var/datum/river_flood/F = map.river_flood()
	if (!F || !F.fords_open || D.z != F.z_level || D.x > F.maxx || D.y > F.maxy)
		return FALSE
	var/r = F.reach_at(D.x, D.y)
	if (!r)
		return FALSE
	var/w = F.ford_width[r]
	return w && D.ford_bank_distance() <= w

/// Returns the movement delay when wading a ford.
/proc/river_ford_step_delay()
	return FORD_STEP

/turf/floor/beach/water/deep/examine(mob/user)
	. = ..()
	if (user && get_dist(src, user) <= 3 && river_ford_at(src))
		to_chat(user, SPAN_NOTICE("The river has fallen low here: you can see the gravel under the water, and could wade across without swimming."))

#undef FORD_RATIO_EDGE
#undef FORD_RATIO_WIDE
#undef FORD_STEP
#undef FORD_BANK_SEARCH
