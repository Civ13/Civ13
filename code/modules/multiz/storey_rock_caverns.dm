// Natural caverns in the rock storeys (phase 2 of the underground storeys
// plan, docs/rock-storeys.md).
//
// Some rock is hollow: a natural cavern no one dug. Like the rock itself it is
// not there until someone reaches it. Each tile of each rock storey is a
// cavern tile or not by the land's seed (rock_cavern_cell), so the same rock
// always holds the same caverns. When digging opens a tile beside a cavern
// tile, the whole cavern opens at once (rock_cavern_open): its floor is laid,
// what lies in it appears, and rock faces close it in. One break-in opens at
// most ROCK_CAVERN_LIMIT tiles; the rest of a bigger cavern waits behind faces
// and opens when someone breaks through again.
//
// What a cavern holds, by the seed too:
// - underground pools of water (/obj/structure/sink/puddle/nomosquitoes/cave)
//   that fill containers, slowly refill, and are unsafe to drink unboiled;
// - in the deepest rock (depth 4, storey -25 and down) pools of molten rock
//   (/obj/structure/cave_lava) that block the way and light the cavern.
//
// tests/storey_rock/probe.dm checks the caverns.

#define ROCK_CAVERN_NOISE 0.8   // cavern noise above this is hollow
#define ROCK_CAVERN_RAGGED 0.7  // and its tile's jitter below this
#define ROCK_CAVERN_LIMIT 200   // most cavern tiles one break-in opens
#define ROCK_POOL_NOISE 0.68    // pool noise above this holds water
#define ROCK_LAVA_NOISE 0.72    // lava noise above this is molten, in the deepest rock
#define ROCK_LAVA_DEPTH 4       // rock depth band where molten rock is found

// A map whose rock holds no caverns sets this FALSE.
/obj/map_metadata/var/rock_caverns = TRUE

// TRUE while a cavern is opening, so the faces round it don't open it again.
var/global/rock_cavern_opening = FALSE
// Cavern tiles opened since it was last cleared (rock_face_mine reads it).
var/global/rock_cavern_opened = 0
// The flooded passage the opening cavern's water joins, and how full it starts (storey_rock_floods.dm).
var/global/rock_cavern_passage = null
var/global/rock_cavern_flood_share = 1

/// Returns a repeatable value from 0 to 1 for salt on the rock of storey at x, y.
/proc/rock_cavern_jitter(salt, x, y, storey)
	var/hash = md5("[dug_underground_seed()]:[salt]:[storey]:[x]:[y]")
	return text2num(copytext(hash, 1, 5), 16) / 65536

/// TRUE when the rock of storey at T is a natural cavern no one has opened yet.
/proc/rock_cavern_cell(turf/T, storey)
	if (!T || !rock_storey(storey) || !map || !map.rock_caverns)
		return FALSE
	if (dug_underground_noise("rockcave[storey]", T.x, T.y) <= ROCK_CAVERN_NOISE)
		return FALSE
	if (rock_cavern_jitter("rockcave", T.x, T.y, storey) >= ROCK_CAVERN_RAGGED)
		return FALSE
	return isnull(rock_storey_dig_refusal(T, storey))

/// Returns what the cavern tile of storey at T holds: "lava", "pool" or null.
/proc/rock_cavern_feature(turf/T, storey)
	if (!T)
		return null
	if (rock_storey_depth(storey) >= ROCK_LAVA_DEPTH && dug_underground_noise("rocklava[storey]", T.x, T.y) > ROCK_LAVA_NOISE)
		return "lava"
	if (dug_underground_noise("rockpool[storey]", T.x, T.y) > ROCK_POOL_NOISE)
		return "pool"
	return null

/// Opens the cavern of storey that start belongs to, up to ROCK_CAVERN_LIMIT tiles, closing it in with faces. Returns the tiles opened.
/proc/rock_cavern_open(turf/start, storey)
	if (rock_cavern_opening || !rock_cavern_cell(start, storey))
		return 0
	rock_cavern_opening = TRUE
	rock_cavern_passage = "[start.x],[start.y],[storey]"
	rock_cavern_flood_share = rock_flood_start_share(start, storey)
	var/opened = 0
	try
		var/list/queue = list(start)
		var/list/seen = list()
		seen[start] = TRUE
		// Every cell the cavern opens or closes in: sight there is worked out again, once per cell.
		var/list/bumped = list()
		var/i = 1
		while (i <= queue.len)
			var/turf/T = queue[i++]
			var/cell = rock_index_cell_key(T.z, T.x, T.y)
			if (!bumped[cell])
				bumped[cell] = TRUE
				rock_sight_bump(T)
			if (opened >= ROCK_CAVERN_LIMIT || !rock_cavern_cell(T, storey))
				if (!loft_at(T, storey))
					rock_face_make(T, storey)
				continue
			rock_cavern_lay(T, storey)
			opened++
			for (var/turf/N in orange(1, T))
				if (seen[N])
					continue
				seen[N] = TRUE
				if (!loft_at(N, storey))
					queue += N
	catch (var/exception/e)
		rock_cavern_opening = FALSE
		throw e
	rock_cavern_opening = FALSE
	rock_cavern_opened += opened
	return opened

/// Lays the floor of one cavern tile of storey at T and what it holds. Returns the floor.
/proc/rock_cavern_lay(turf/T, storey)
	var/obj/structure/rock_face/F = rock_face_at(T, storey)
	if (F)
		qdel(F)
	var/obj/structure/loft/cellar/rock/cavern/R = new(T)
	R.rock_floor_on(storey)
	var/feature = rock_cavern_feature(T, storey)
	// Part of some caverns is under water (storey_rock_floods.dm).
	if (feature != "lava" && rock_flood_cell(T, storey))
		var/obj/structure/cave_floodwater/W = rock_flood_lay(T, storey, rock_cavern_passage, rock_cavern_flood_share)
		W.runs_out = TRUE
		return R
	switch (feature)
		if ("lava")
			var/obj/structure/cave_lava/L = new(T)
			L.storey_fitting_put(storey)
			L.molten_fill() // liquids/liquid_feeds.dm
		if ("pool")
			var/obj/structure/sink/puddle/nomosquitoes/cave/P = new(T)
			P.storey_fitting_put(storey)
		else
			cave_life_lay(T, storey) // guano and mushrooms (storey_cave_life.dm)
	return R

//////// Cavern floor ////////

/obj/structure/loft/cellar/rock/cavern
	name = "cave floor"
	desc = "The uneven rock floor of a natural cavern. No one dug it."
	color = "#6c6761"
	edge_text = "The cavern wall. Break the rock with a pickaxe."

//////// Underground pool ////////

/obj/structure/sink/puddle/nomosquitoes/cave
	name = "underground pool"
	desc = "Still, cold water gathered in a hollow of the cavern floor. It seeps back slowly once drawn. Boil it before drinking."
	max_volume = 1000
	volume = 1000

// When it last seeped back; runtime only.
/obj/structure/sink/puddle/nomosquitoes/cave/var/tmp/seeped_at = 0

// Seeps back from the rock slowly, 25 units a minute, worked out when someone
// next uses it instead of on a timer.
/obj/structure/sink/puddle/nomosquitoes/cave/refill()
	var/minutes = seeped_at ? round((world.time - seeped_at) / 600) : 0
	if (!seeped_at || minutes > 0)
		seeped_at = seeped_at ? seeped_at + minutes * 600 : world.time
	if (minutes > 0 && volume < max_volume && !well_pauses_recharge())
		volume = min(max_volume, volume + minutes * 25)

/obj/structure/sink/puddle/nomosquitoes/cave/attackby(obj/item/O, mob/user)
	refill()
	// Blind fish in the pool (storey_cave_life.dm).
	if (istype(O, /obj/item/weapon/fishing) && isliving(user))
		return cave_fish(O, user)
	return ..()

/obj/structure/sink/puddle/nomosquitoes/cave/attack_hand(mob/user)
	refill()
	return ..()

//////// Molten rock ////////

/obj/structure/cave_lava
	name = "molten rock"
	desc = "A pool of glowing molten rock deep in the earth. Nothing crosses it."
	icon = 'icons/turf/floors.dmi'
	icon_state = "lava0"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = 2.05

/obj/structure/cave_lava/New()
	..()
	set_light(3, 2, "#ff7a1a")

/obj/structure/cave_lava/after_load()
	..()
	set_light(3, 2, "#ff7a1a")

/obj/structure/cave_lava/attackby(obj/item/W, mob/user)
	to_chat(user, SPAN_WARNING("The heat drives you back."))
	return TRUE

/obj/structure/cave_lava/ex_act(severity)
	return

#undef ROCK_CAVERN_NOISE
#undef ROCK_CAVERN_RAGGED
#undef ROCK_CAVERN_LIMIT
#undef ROCK_POOL_NOISE
#undef ROCK_LAVA_NOISE
#undef ROCK_LAVA_DEPTH
