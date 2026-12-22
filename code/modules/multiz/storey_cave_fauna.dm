// Cave animals in natural caverns (storey_rock_caverns.dm, docs/rock-storeys.md).
//
// Bats roost in every cavern; brown bears den in the shallow ones. Like sea
// life they cost nothing until someone is there to meet them (Val,
// 2026-11-30): each ecology cycle (on_demand_cycle_all) this population
// - removes its animals when nobody is on their storey nearby, and
// - tops up a few around each player standing in a cavern, on a cavern floor
//   of that player's storey a little way off.
// They walk the cavern's floor as any animal walks a storey (storey_npcs.dm),
// see and are seen only on their own storey, and are never saved.

#define CAVE_FAUNA_SHARE 5      // cave animals kept around each player in a cavern
#define CAVE_FAUNA_LOCAL 16     // tiles within which they count toward that share
#define CAVE_FAUNA_KEEP 32      // farther than this from every player on their storey, they go
#define CAVE_FAUNA_NEAREST 3    // new animals appear at least this far from the player...
#define CAVE_FAUNA_FARTHEST 14  // ...and no farther
#define CAVE_FAUNA_CAP 60       // most cave animals alive at once on the map
#define CAVE_BEAR_BAND 1        // deepest depth band (rock_storey_depth) a bear dens in

/// TRUE for an animal made by the cave population: not saved, removed when nobody is near.
/mob/living/simple_animal/var/tmp/cave_fauna = FALSE

/mob/living/simple_animal/blackbat/cave
	name = "cave bat"
	desc = "A small black bat that roosts in the dark of natural caverns."

/mob/living/simple_animal/hostile/bear/boar/brown/cave
	name = "cave bear"
	desc = "A brown bear that has made its den in a cavern under the ground."

/datum/on_demand_population/cave_fauna
	name = "cave animals"
	mob_root = /mob/living/simple_animal
	keep_range = CAVE_FAUNA_KEEP
	local_range = CAVE_FAUNA_LOCAL
	local_share = CAVE_FAUNA_SHARE
	budget = 10

/datum/on_demand_population/cave_fauna/ready()
	return map && map.rock_caverns

/datum/on_demand_population/cave_fauna/owns(mob/living/simple_animal/A)
	return istype(A) && A.cave_fauna

/datum/on_demand_population/cave_fauna/cap()
	return CAVE_FAUNA_CAP

/datum/on_demand_kind/cave_bats
	name = "bats"
	path = /mob/living/simple_animal/blackbat/cave
	herd_min = 2
	herd_max = 4
	max_target = 50

/datum/on_demand_kind/cave_bear
	name = "cave bear"
	path = /mob/living/simple_animal/hostile/bear/boar/brown/cave
	max_target = 6

/datum/on_demand_population/cave_fauna/var/list/cave_kinds = null

/datum/on_demand_population/cave_fauna/kinds()
	if (!cave_kinds)
		cave_kinds = list(new /datum/on_demand_kind/cave_bats, new /datum/on_demand_kind/cave_bear)
	return cave_kinds

/// The storey M stands on when it is on a cavern floor, otherwise 0.
/proc/cave_fauna_cavern_storey(mob/living/M)
	var/obj/structure/loft/cellar/rock/cavern/C = M ? M.loft_floor : null
	if (!istype(C) || QDELETED(C) || get_turf(C) != get_turf(M))
		return 0
	return C.storey

// Players standing in a cavern: list(turf, storey) each.
/datum/on_demand_population/cave_fauna/proc/cavern_visitors()
	. = list()
	for (var/client/C in clients)
		var/mob/living/M = C.mob
		if (!istype(M) || M.stat == DEAD || istype(M, /mob/living/simple_animal))
			continue
		var/storey = cave_fauna_cavern_storey(M)
		if (storey)
			. += list(list(get_turf(M), storey))

/// TRUE when a player is on storey near T (within keep_range), so an animal there stays.
/datum/on_demand_population/cave_fauna/proc/watched(turf/T, storey)
	if (!T)
		return FALSE
	for (var/client/C in clients)
		var/mob/living/M = C.mob
		if (!istype(M) || M.stat == DEAD || M.z != T.z || storey_of(M) != storey)
			continue
		if (get_dist(M, T) <= keep_range)
			return TRUE
	return FALSE

/// A cavern floor on storey a little way from V with nobody standing on it, or null.
/datum/on_demand_population/cave_fauna/proc/cavern_site(turf/V, storey)
	var/list/sites = list()
	for (var/turf/T in block(locate(max(1, V.x - CAVE_FAUNA_FARTHEST), max(1, V.y - CAVE_FAUNA_FARTHEST), V.z), locate(min(world.maxx, V.x + CAVE_FAUNA_FARTHEST), min(world.maxy, V.y + CAVE_FAUNA_FARTHEST), V.z)))
		if (get_dist(T, V) < CAVE_FAUNA_NEAREST)
			continue
		var/obj/structure/loft/cellar/rock/cavern/C = loft_at(T, storey)
		if (!istype(C) || !loft_walkable(T, null, storey))
			continue
		var/taken = FALSE
		for (var/mob/living/L in T) // any storey: the storey is checked below
			if (storey_of(L) == storey)
				taken = TRUE
				break
		if (!taken)
			sites += C
	return length(sites) ? pick(sites) : null

/// Makes an animal of kind K standing on cavern floor C. Returns it.
/datum/on_demand_population/cave_fauna/proc/make_on(datum/on_demand_kind/K, obj/structure/loft/C)
	var/mob/living/simple_animal/A = new K.path(get_turf(C))
	A.cave_fauna = TRUE
	A.should_save = FALSE
	A.npc_loft_board(C)
	// Born down there: never seen from the room above, not even for a moment.
	A.invisibility = C.hide_level
	return A

// Its own cycle: storey by storey rather than turf by turf.
/datum/on_demand_population/cave_fauna/cycle(list/visitors = null)
	if (!ready())
		last_report = "not running here"
		return 0
	if (isnull(visitors))
		visitors = cavern_visitors()
	var/list/alive = list()
	var/list/counts = list()
	var/removed = 0
	for (var/mob/living/simple_animal/A in living_mob_list)
		if (!A.cave_fauna || A.stat == DEAD || A.client)
			continue
		var/storey = storey_of(A)
		if (!A.pulledby && (!storey || !watched(get_turf(A), storey)))
			qdel(A)
			removed++
			continue
		alive += A
		counts["[A.type]"] += 1
	var/total = alive.len
	var/left = budget
	var/placed = 0
	for (var/list/visit in shuffle(visitors.Copy()))
		var/turf/V = visit[1]
		var/storey = visit[2]
		var/near = 0
		for (var/mob/living/simple_animal/A in alive)
			if (A.z == V.z && storey_of(A) == storey && get_dist(A, V) <= local_range)
				near++
		for (var/datum/on_demand_kind/K in kinds())
			if (ispath(K.path, /mob/living/simple_animal/hostile/bear) && rock_storey_depth(storey) > CAVE_BEAR_BAND)
				continue
			// A bear dens in only a few caverns: the same cavern always has one or never.
			if (ispath(K.path, /mob/living/simple_animal/hostile/bear) && rock_cavern_jitter("bear", round(V.x / 16), round(V.y / 16), storey) > 0.25)
				continue
			var/herd = min(rand(K.herd_min, K.herd_max), local_share - near, K.max_target - counts["[K.path]"], CAVE_FAUNA_CAP - total, left)
			if (herd <= 0)
				continue
			var/obj/structure/loft/C = cavern_site(V, storey)
			if (!C)
				continue
			for (var/n = 1 to herd)
				var/mob/living/simple_animal/A = make_on(K, C)
				alive += A
				counts["[K.path]"] += 1
				near++
				total++
				placed++
				left--
	last_report = "[total]/[CAVE_FAUNA_CAP] [name] around [visitors.len] player\s in caverns, +[placed] -[removed]"
	return placed

#undef CAVE_FAUNA_SHARE
#undef CAVE_FAUNA_LOCAL
#undef CAVE_FAUNA_KEEP
#undef CAVE_FAUNA_NEAREST
#undef CAVE_FAUNA_FARTHEST
#undef CAVE_FAUNA_CAP
#undef CAVE_BEAR_BAND
