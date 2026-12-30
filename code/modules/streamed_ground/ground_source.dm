// Where streamed ground (streamed_ground.dm) comes from. A source answers what
// stands on any tile of the map from the seed alone, in any order, as often as
// it is asked: ground nobody changed is never saved, only made again.

/datum/ground_source
	var/seed
	var/width
	var/height
	/// The square prepare() was last called for.
	var/datum/ground_square/current

/datum/ground_source/New(new_seed, new_width, new_height)
	seed = new_seed
	width = new_width
	height = new_height

/// Makes sure what follows is asked about square S. Two squares can be under way at once.
/datum/ground_source/proc/turn_to(datum/ground_square/S)
	if (current != S)
		current = S
		prepare(S)

/// Called before tiles of square S are asked about, for what they share.
/datum/ground_source/proc/prepare(datum/ground_square/S)
	return

/// Returns the turf type at x, y.
/datum/ground_source/proc/turf_path(x, y)
	return /turf/floor/grass

/// Returns the area x, y belongs to.
/datum/ground_source/proc/area_at(x, y)
	return streamed_ground.filler_area

/// Places what stands on tile T. Must not sleep.
/datum/ground_source/proc/furnish(turf/T)
	return

/// Releases any optional in-memory caches when an empty streamed-ground server shrinks back to GROUND_GRID_MIN.
/datum/ground_source/proc/release_caches()
	current = null

/// Trims optional in-memory caches according to active_visitors count during low-traffic ticks.
/datum/ground_source/proc/trim_caches(active_visitors = 0)
	return

/// A whole number from 0 to 65520 that is always the same for the same four. Every step stays exact below 2^24.
/proc/ground_hash(seed, a, b, salt = 0)
	. = seed % 65521
	. = (. * 251 + a) % 65521
	. = (. * 251 + b) % 65521
	. = (. * 251 + salt) % 65521
	// Squaring breaks the straight line from one place to the next.
	. = ((. % 4093) * (. % 4093) % 65521 + . * 7) % 65521
	. = ((. % 4091) * (. % 4091) % 65521 + . * 11 + 17) % 65521

// Open country for trying the loader out: a grid of roads, woods, fields and
// farmhouses. A town's own source belongs to the mode that uses it.

/area/caribbean/open_country
	name = "Open Country"

/area/caribbean/open_country/indoors
	name = "Open Country (indoors)"
	location = AREA_INSIDE

#define COUNTRY_ROAD_EVERY 256
#define COUNTRY_ROAD_WIDE 6

/datum/ground_source/open_country
	var/area/outdoors
	var/area/indoors
	// The square being made.
	var/house_x = 0
	var/house_y = 0
	var/trees = 0
	/// Leaves out everything that stands on the ground (tests).
	var/bare = FALSE

/datum/ground_source/open_country/New()
	..()
	outdoors = locate(/area/caribbean/open_country)
	if (!outdoors || outdoors.type != /area/caribbean/open_country)
		outdoors = new /area/caribbean/open_country
	indoors = new /area/caribbean/open_country/indoors

/datum/ground_source/open_country/prepare(datum/ground_square/S)
	house_x = 0
	house_y = 0
	// Woods and fields change every four squares, thinly mixed.
	var/kind = ground_hash(seed, round(S.cx / 4), round(S.cy / 4), 2) % 100
	trees = kind < 45 ? 14 : 1
	if (ground_hash(seed, S.cx, S.cy, 3) % 100 < 25)
		house_x = S.world_left() + 10
		house_y = S.world_bottom() + 11

/datum/ground_source/open_country/proc/on_road(x, y)
	return (x - 1) % COUNTRY_ROAD_EVERY < COUNTRY_ROAD_WIDE || (y - 1) % COUNTRY_ROAD_EVERY < COUNTRY_ROAD_WIDE

/// Returns "wall", "door", "window", "floor" or null for a tile of the square's house, 12 by 10.
/datum/ground_source/open_country/proc/house_part(x, y)
	if (!house_x)
		return null
	var/hx = x - house_x
	var/hy = y - house_y
	if (hx < 0 || hy < 0 || hx > 11 || hy > 9)
		return null
	if (hx == 0 || hx == 11 || hy == 0 || hy == 9)
		if (hy == 0 && hx == 5)
			return "door"
		if ((hy == 0 || hy == 9) && (hx == 2 || hx == 9))
			return "window"
		return "wall"
	if (hx == 6 && hy != 4)
		return "wall"
	return "floor"

/datum/ground_source/open_country/turf_path(x, y)
	switch (house_part(x, y))
		if ("wall")
			return /turf/wall/wood
		if ("door", "window", "floor")
			return /turf/floor/wood
	return on_road(x, y) ? /turf/floor/plating/road : /turf/floor/grass

/datum/ground_source/open_country/area_at(x, y)
	return house_part(x, y) ? indoors : outdoors

/datum/ground_source/open_country/stock(obj/O)
	for (var/obj/item/I in zombie_city_roll_loot(O, "residential", 1))
		I.should_save = initial(I.should_save)

/datum/ground_source/open_country/furnish(turf/T)
	if (bare)
		return
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/part = house_part(wx, wy)
	switch (part)
		if ("door")
			new /obj/structure/simple_door/key_door/anyone/singledoor/housedoor(T)
		if ("window")
			new /obj/structure/window_frame/metal(T)
			new /obj/structure/window/classic/metal(T)
		if ("floor")
			switch ((wx - house_x) * 100 + wy - house_y)
				if (108, 1008)
					new /obj/structure/bed(T)
				if (102)
					new /obj/structure/table/wood(T)
				if (103, 1002)
					stock_first(new /obj/structure/closet/cabinet(T))
	if (part)
		if (part != "wall")
			if (streamed_ground)
				streamed_ground.spawn_roof(/obj/roof/wood/zombie_city, T)
			else
				new /obj/roof/wood/zombie_city(T)
		return
	if (trees && !on_road(wx, wy) && ground_hash(seed, wx, wy, 4) % 100 < trees)
		// Nothing grows against a house.
		if (house_x && wx > house_x - 3 && wx < house_x + 15 && wy > house_y - 3 && wy < house_y + 13)
			return
		if (streamed_ground)
			streamed_ground.spawn_live_tree(T)
		else
			new /obj/structure/wild/tree/live_tree(T)

#undef COUNTRY_ROAD_EVERY
#undef COUNTRY_ROAD_WIDE
