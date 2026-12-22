// Voyage islands: every island on the captain's chart is one place, picked when
// the chart is drawn and the same on every visit. A few cells hold the hand-made
// places in maps/zones/voyage; the rest are generated on arrival from their own
// seed, in the shape their chart mark shows. See docs/voyage-islands.md.

#define VOYAGE_STRIP_WIDTH 75
#define VOYAGE_STRIP_DEPTH 25 // rows of an island strip, counted from the ship outwards
#define VOYAGE_CLEAR_ROWS 3 // rows beside the hull that stay deep water
#define VOYAGE_LANDING_X 34 // middle of the columns the ship's grappling hooks reach
#define VOYAGE_LANDING_ROW 9 // middle row of the landing beach, inside hook range (12)
#define VOYAGE_SHALLOWS -0.2 // ground values from here up to 0 are wadeable
#define VOYAGE_NORTH_Y 50 // y of row 0 of the northern strip
#define VOYAGE_SOUTH_Y 26 // y of row 0 of the southern strip

#define VOYAGE_DEEP 0
#define VOYAGE_SHALLOW 1
#define VOYAGE_BEACH 2
#define VOYAGE_LAND 3
#define VOYAGE_FRESH 4
#define VOYAGE_ROCK 5
#define VOYAGE_LAVA 6

/obj/map_metadata/voyage
	/// "lat,lon" = list("map", "side", "mark", "seed", "visited"); map is null for a generated island.
	var/list/island_places = list()

/// Decides what each island on the chart is. Every chart has a pirate town and two of the other hand-made places.
/obj/map_metadata/voyage/proc/chart_islands()
	var/list/made = shuffle(list(
		list("island1", "north"), // native village
		list("island2", "north"), // land of dinosaurs
		list("island3", "north"), // plantation
		list("island2", "south"))) // old temple
	made.Cut(3)
	made.Insert(1, null)
	made[1] = list("piratetown", pick("north", "south"))
	var/list/cells = shuffle(islands.Copy())
	for (var/i = 1 to cells.len)
		var/list/cell = cells[i]
		if (i <= made.len)
			cell[1] = "island1" // the hand-made places are single islands
		var/list/place = new_island_place(cell[1])
		if (i <= made.len)
			place["map"] = made[i][1]
			place["side"] = made[i][2]
		island_places["[cell[2]],[cell[3]]"] = place

/// Returns a new generated place drawn on the chart as mark.
/obj/map_metadata/voyage/proc/new_island_place(mark)
	return list("map" = null, "side" = pick("north", "south"), "mark" = mark, "seed" = rand(1, 50000), "visited" = FALSE)

/// Returns the place at the given chart position.
/obj/map_metadata/voyage/proc/island_place(lat, lon)
	var/list/place = island_places["[lat],[lon]"]
	if (!place)
		place = new_island_place("island1")
		island_places["[lat],[lon]"] = place
	return place

/// Lays the place beside the ship. A generated island keeps its ground, but what was found there is gone after the first visit.
/obj/map_metadata/voyage/proc/load_place(list/place)
	if (place["map"])
		load_map(place["map"], place["side"])
	else
		var/datum/voyage_island/island = new(place["seed"], place["mark"])
		island.generate()
		island.build(place["side"], !place["visited"])
	place["visited"] = TRUE

/// One generated island strip. Tiles are (x, row), with row 1 beside the ship.
/datum/voyage_island
	var/seed
	var/draw_state
	var/mark
	var/theme
	var/list/ground // tile index = VOYAGE_* kind
	var/list/height // tile index = ground value: below 0 is sea, 1 is far inland
	var/list/turfs // tile index = turf path
	var/list/things // tile index = plant or rock path
	var/list/landing // tile index = distance from the middle of the landing beach, 1 at its edge
	var/list/blocked // tile index = TRUE where nobody can walk
	var/list/reached // tile index = steps on foot from the landing beach
	var/list/finds // list(kind, x, row)
	var/list/animals // list(path, x, row)

/datum/voyage_island/New(new_seed, new_mark)
	seed = new_seed
	mark = new_mark
	draw_state = new_seed % 53125
	for (var/i = 1 to 4)
		draw(2)

/// Returns the next whole number from 1 to n of the island's own sequence, which is the same for the same seed.
/datum/voyage_island/proc/draw(n)
	draw_state = (draw_state * 171 + 11213) % 53125
	return 1 + round(draw_state * n / 53125)

/// Returns one of the arguments.
/datum/voyage_island/proc/draw_pick()
	return args[draw(args.len)]

/// Returns a smooth random field over the strip, from -1 to 1, with features about grain tiles wide.
/datum/voyage_island/proc/field(grain)
	var/columns = round(VOYAGE_STRIP_WIDTH / grain) + 2
	var/rows = round(VOYAGE_STRIP_DEPTH / grain) + 2
	var/list/knots = new(columns * rows)
	for (var/i = 1 to knots.len)
		knots[i] = draw(201) / 100 - 1.01
	. = new /list(VOYAGE_STRIP_WIDTH * VOYAGE_STRIP_DEPTH)
	var/i = 0
	for (var/row = 1 to VOYAGE_STRIP_DEPTH)
		var/gy = round((row - 1) / grain)
		var/ty = (row - 1) / grain - gy
		ty = ty * ty * (3 - 2 * ty)
		for (var/x = 1 to VOYAGE_STRIP_WIDTH)
			var/gx = round((x - 1) / grain)
			var/tx = (x - 1) / grain - gx
			tx = tx * tx * (3 - 2 * tx)
			var/k = gy * columns + gx + 1
			var/near = knots[k] + (knots[k + 1] - knots[k]) * tx
			var/far = knots[k + columns] + (knots[k + columns + 1] - knots[k + columns]) * tx
			.[++i] = near + (far - near) * ty

/// Mixes a coarse field with a finer one, so patches have ragged edges. Returns the coarse list, changed.
/datum/voyage_island/proc/blend(list/coarse, list/finer)
	for (var/i = 1 to coarse.len)
		coarse[i] = coarse[i] * 0.75 + finer[i] * 0.4 + (draw(100) - 50) * 0.003
	return coarse

/// Returns the ovals of land, each list(x, row, half width, half depth), for the island's chart mark.
/datum/voyage_island/proc/lobes()
	switch (mark)
		if ("island2") // three islets
			return list(list(33 + draw(4), 13, 13, 9), list(7 + draw(4), 13 + draw(5), 9, 7), list(59 + draw(5), 11 + draw(6), 11, 8))
		if ("island3") // a cove between two capes
			return list(list(37, 24, 39, 15), list(9 + draw(6), 13, 13, 10), list(57 + draw(6), 13, 14, 10))
		if ("island4") // one island and two islets
			return list(list(35 + draw(4), 18, 24, 12), list(4 + draw(4), 7 + draw(12), 6, 5), list(66 + draw(5), 7 + draw(12), 7, 6))
		if ("island5") // two islands
			return list(list(29 + draw(6), 15, 21, 10), list(61 + draw(5), 13 + draw(4), 11, 9))
	return list(list(33 + draw(8), 19, 34 + draw(6), 15))

/// Works out the whole island. The same seed and mark always give the same one.
/datum/voyage_island/proc/generate()
	theme = draw_pick("palm", "jungle", "scrub", "marsh", "crag", "volcano")
	shape()
	cover()
	plant()
	walk_reach()
	choose_finds()
	choose_animals()

/// Fills height: ovals of land bent by noise, sandbars between them and a landing beach within reach of the ship.
/datum/voyage_island/proc/shape()
	var/list/broad = field(11)
	var/list/fine = field(4)
	var/list/ragged = field(3)
	landing = new /list(VOYAGE_STRIP_WIDTH * VOYAGE_STRIP_DEPTH)
	var/list/ovals = lobes()
	var/list/main = ovals[1]
	height = new /list(VOYAGE_STRIP_WIDTH * VOYAGE_STRIP_DEPTH)
	var/i = 0
	for (var/row = 1 to VOYAGE_STRIP_DEPTH)
		for (var/x = 1 to VOYAGE_STRIP_WIDTH)
			i++
			var/h = -1
			for (var/list/O in ovals)
				var/dx = (x - O[1]) / O[3]
				var/dy = (row - O[2]) / O[4]
				h = max(h, 1 - sqrt(dx * dx + dy * dy))
			h += broad[i] * 0.3 + fine[i] * 0.13 + ragged[i] * 0.08
			for (var/k = 2 to ovals.len)
				var/list/O = ovals[k]
				var/along = (x - main[1]) / (O[1] - main[1])
				if (along > 0 && along < 1 && abs(row - main[2] - (O[2] - main[2]) * along - broad[i] * 3) < 1.6)
					h = max(h, -0.1)
			var/lx = (x - VOYAGE_LANDING_X) / 7.5
			var/ly = (row - VOYAGE_LANDING_ROW) / 3.2
			landing[i] = sqrt(lx * lx + ly * ly) - ragged[i] * 0.25
			if (landing[i] < 1)
				h = max(h, 0.04)
			height[i] = row <= VOYAGE_CLEAR_ROWS ? -1 : h
	// The landing always joins the island behind it.
	for (var/x = VOYAGE_LANDING_X - 1 to VOYAGE_LANDING_X + 1)
		for (var/row = VOYAGE_LANDING_ROW to round(main[2]))
			i = (row - 1) * VOYAGE_STRIP_WIDTH + x
			height[i] = max(height[i], 0.04)

/// Returns the turf paths of the theme: beach, common ground, second ground, bare ground.
/datum/voyage_island/proc/palette()
	switch (theme)
		if ("jungle")
			return list(/turf/floor/beach/sand, /turf/floor/grass/jungle, /turf/floor/dirt/jungledirt, /turf/floor/dirt/jungledirt)
		if ("scrub")
			return list(/turf/floor/beach/sand, /turf/floor/dirt/dust, /turf/floor/grass/jungle/savanna, /turf/floor/beach/sand)
		if ("marsh")
			return list(/turf/floor/beach/sand/dark, /turf/floor/dirt/jungledirt, /turf/floor/grass/jungle, /turf/floor/dirt/jungledirt)
		if ("crag")
			return list(/turf/floor/beach/sand, /turf/floor/grass/jungle/savanna, /turf/floor/grass/jungle, /turf/floor/dirt/dust)
		if ("volcano")
			return list(/turf/floor/beach/sand/dark, /turf/floor/grass/jungle, /turf/floor/dirt/dust, /turf/floor/dirt/dry_lava)
	return list(/turf/floor/beach/sand, /turf/floor/grass/jungle/savanna, /turf/floor/beach/sand, /turf/floor/beach/sand)

/// Gives every tile its kind and turf.
/datum/voyage_island/proc/cover()
	var/list/patches = blend(field(7), field(3))
	var/list/rough = blend(field(6), field(3))
	var/list/paths = palette()
	var/tiles = height.len
	ground = new /list(tiles)
	turfs = new /list(tiles)
	var/list/top = highest()
	var/i = 0
	for (var/row = 1 to VOYAGE_STRIP_DEPTH)
		for (var/x = 1 to VOYAGE_STRIP_WIDTH)
			i++
			var/h = height[i]
			ground[i] = VOYAGE_LAND
			if (h < VOYAGE_SHALLOWS)
				ground[i] = VOYAGE_DEEP
			else if (h < 0)
				ground[i] = VOYAGE_SHALLOW
				turfs[i] = /turf/floor/beach/water/shallowsaltwater
			else if (landing[i] < 1.3 || h < (theme == "palm" ? 0.2 : 0.1) + patches[i] * 0.07)
				ground[i] = VOYAGE_BEACH
				turfs[i] = paths[1]
			else if (patches[i] > 0.62)
				turfs[i] = paths[4]
			else
				turfs[i] = patches[i] < -0.25 ? paths[3] : paths[2]
			if (ground[i] != VOYAGE_LAND)
				continue
			switch (theme)
				if ("crag")
					if (h > 0.2 && rough[i] > 0.38)
						ground[i] = VOYAGE_ROCK
				if ("marsh")
					if (rough[i] > 0.2)
						ground[i] = VOYAGE_FRESH
						turfs[i] = /turf/floor/beach/water/swamp
				if ("volcano")
					var/dx = x - top[1]
					var/dy = row - top[2]
					var/away = sqrt(dx * dx + dy * dy) + rough[i] * 1.2
					if (away < 2.2)
						ground[i] = VOYAGE_LAVA
						turfs[i] = /turf/floor/lava/permanent
					else if (away < 4.6)
						ground[i] = VOYAGE_ROCK
					else if (away < 7)
						turfs[i] = /turf/floor/dirt/dry_lava
	if (theme != "volcano" && theme != "marsh")
		spring()

/// Returns list(x, row) of the highest ground at least five tiles from the strip's edges and well behind the landing.
/datum/voyage_island/proc/highest()
	var/best = -1
	. = list(VOYAGE_LANDING_X, 18)
	for (var/row = 16 to VOYAGE_STRIP_DEPTH - 5)
		for (var/x = 6 to VOYAGE_STRIP_WIDTH - 5)
			var/h = height[(row - 1) * VOYAGE_STRIP_WIDTH + x]
			if (h > best)
				best = h
				. = list(x, row)

/// Digs a pool of fresh water inland and runs a stream from it down to the sea.
/datum/voyage_island/proc/spring()
	var/list/at = highest()
	var/x = at[1]
	var/row = at[2]
	for (var/dx = -2 to 2)
		for (var/dy = -1 to 1)
			if (abs(dx) + abs(dy) <= 2)
				wet(x + dx, row + dy)
	if (theme == "palm" || theme == "scrub") // small dry islands keep a pool alone
		return
	var/list/been = list()
	for (var/steps = 1 to 60)
		been["[x],[row]"] = TRUE
		var/best = 10
		var/nx
		var/nrow
		for (var/D in list(1, 2, 3, 4))
			var/tx = x + (D == 1) - (D == 2)
			var/trow = row + (D == 3) - (D == 4)
			if (tx < 1 || tx > VOYAGE_STRIP_WIDTH || trow < 1 || trow > VOYAGE_STRIP_DEPTH || been["[tx],[trow]"])
				continue
			var/h = height[(trow - 1) * VOYAGE_STRIP_WIDTH + tx] + draw(100) * 0.0012
			if (h < best)
				best = h
				nx = tx
				nrow = trow
		if (!nx)
			return
		x = nx
		row = nrow
		if (ground[(row - 1) * VOYAGE_STRIP_WIDTH + x] <= VOYAGE_SHALLOW)
			return
		wet(x, row)

/// Turns a tile of land to fresh water.
/datum/voyage_island/proc/wet(x, row)
	var/i = (row - 1) * VOYAGE_STRIP_WIDTH + x
	if (x < 1 || x > VOYAGE_STRIP_WIDTH || row < 1 || row > VOYAGE_STRIP_DEPTH || ground[i] <= VOYAGE_SHALLOW)
		return
	ground[i] = VOYAGE_FRESH
	turfs[i] = /turf/floor/beach/water

/// Scatters trees, bushes and loose rock. Trees stand in groves with open ground between them.
/datum/voyage_island/proc/plant()
	var/list/groves = field(7)
	things = new /list(height.len)
	blocked = new /list(height.len)
	for (var/i = 1 to height.len)
		var/kind = ground[i]
		blocked[i] = kind == VOYAGE_DEEP || kind == VOYAGE_ROCK || kind == VOYAGE_LAVA
		if (kind != VOYAGE_BEACH && kind != VOYAGE_LAND)
			continue
		var/chance = draw(1000)
		if (kind == VOYAGE_BEACH)
			if (landing[i] < 1.1)
				continue
			if (height[i] > 0.06 && chance <= (theme == "palm" ? 60 : 30))
				things[i] = /obj/structure/wild/palm
			else if (chance <= 75)
				things[i] = draw_pick(/obj/structure/wild/tallgrass2, /obj/structure/wild/rock, /obj/structure/wild/burnedbush)
			else if (theme == "palm" && chance <= 81)
				things[i] = /obj/item/weapon/reagent_containers/food/snacks/grown/coconut
		else
			if (turfs[i] == /turf/floor/dirt/dry_lava)
				if (chance <= 90)
					things[i] = /obj/structure/wild/rock/basalt
				continue
			var/thick = 40
			switch (theme)
				if ("jungle")
					thick = 170
				if ("palm", "marsh", "volcano")
					thick = 100
			if (chance <= thick * (1 + groves[i] * 1.6))
				things[i] = tree()
			else if (chance > 1000 - 110 * (1.2 - groves[i] * 0.5))
				things[i] = undergrowth()
		var/path = things[i]
		if (ispath(path, /obj/structure/wild/palm) || ispath(path, /obj/structure/wild/jungle) || ispath(path, /obj/structure/wild/largejungle) || ispath(path, /obj/structure/wild/tree))
			blocked[i] = TRUE

/// Returns a tree of the theme.
/datum/voyage_island/proc/tree()
	switch (theme)
		if ("jungle", "volcano")
			return draw_pick(/obj/structure/wild/jungle, /obj/structure/wild/jungle, /obj/structure/wild/largejungle, /obj/structure/wild/palm)
		if ("marsh")
			return draw_pick(/obj/structure/wild/jungle, /obj/structure/wild/largejungle, /obj/structure/wild/tree/dead_tree)
		if ("scrub")
			return draw_pick(/obj/structure/wild/jungle/acacia, /obj/structure/wild/jungle/acacia, /obj/structure/wild/tree/dead_tree, /obj/structure/wild/palm)
		if ("crag")
			return draw_pick(/obj/structure/wild/jungle/acacia, /obj/structure/wild/palm)
	return /obj/structure/wild/palm

/// Returns a small plant or stone of the theme.
/datum/voyage_island/proc/undergrowth()
	if (draw(40) == 1)
		return draw_pick(/obj/structure/wild/berrybush/azul, /obj/structure/wild/berrybush/majo, /obj/structure/wild/berrybush/amar, /obj/structure/wild/junglebush/cinchona)
	switch (theme)
		if ("jungle", "marsh", "volcano")
			return draw_pick(/obj/structure/wild/tallgrass, /obj/structure/wild/junglebush, /obj/structure/wild/smallbush, /obj/structure/wild/bush, /obj/structure/wild/flowers)
		if ("scrub")
			return draw_pick(/obj/structure/wild/tallgrass2, /obj/structure/wild/burnedbush, /obj/structure/wild/smallbush, /obj/structure/wild/rock)
		if ("crag")
			return draw_pick(/obj/structure/wild/tallgrass2, /obj/structure/wild/smallbush, /obj/structure/wild/rock, /obj/structure/wild/rock/basalt)
	return draw_pick(/obj/structure/wild/tallgrass2, /obj/structure/wild/smallbush, /obj/structure/wild/flowers)

/// Fills reached: the steps on foot from the landing beach to every tile that can be walked to.
/datum/voyage_island/proc/walk_reach()
	reached = new /list(height.len)
	var/start = (VOYAGE_LANDING_ROW - 1) * VOYAGE_STRIP_WIDTH + VOYAGE_LANDING_X
	reached[start] = 1
	var/list/front = list(start)
	for (var/at = 1, at <= front.len, at++)
		var/i = front[at]
		var/x = (i - 1) % VOYAGE_STRIP_WIDTH + 1
		var/list/near = list()
		if (x > 1)
			near += i - 1
		if (x < VOYAGE_STRIP_WIDTH)
			near += i + 1
		if (i > VOYAGE_STRIP_WIDTH)
			near += i - VOYAGE_STRIP_WIDTH
		if (i <= height.len - VOYAGE_STRIP_WIDTH)
			near += i + VOYAGE_STRIP_WIDTH
		for (var/j in near)
			if (!reached[j] && !blocked[j])
				reached[j] = reached[i] + 1
				front += j

/// Returns a random tile index of kind that can be walked to in at least steps, or null. With clear, all nine tiles around it are dry open ground.
/datum/voyage_island/proc/spot(kind, steps, clear = FALSE)
	for (var/tries = 1 to 200)
		var/x = 2 + draw(VOYAGE_STRIP_WIDTH - 4)
		var/row = VOYAGE_CLEAR_ROWS + 1 + draw(VOYAGE_STRIP_DEPTH - VOYAGE_CLEAR_ROWS - 3)
		var/i = (row - 1) * VOYAGE_STRIP_WIDTH + x
		if (ground[i] != kind || reached[i] < steps)
			continue
		if (!clear)
			return i
		var/open = TRUE
		for (var/dx = -1 to 1)
			for (var/dy = -1 to 1)
				var/near = ground[i + dx + dy * VOYAGE_STRIP_WIDTH]
				if (near != VOYAGE_LAND && near != VOYAGE_BEACH)
					open = FALSE
		if (open)
			return i
	return null

/// Picks one or two things to find on the island, away from the landing beach and from each other.
/datum/voyage_island/proc/choose_finds()
	finds = list()
	var/list/kinds = list("castaway", "pirates", "natives", "shrine", "wreck")
	for (var/n = 1 to 1 + (draw(2) == 1))
		var/kind = kinds[draw(kinds.len)]
		kinds -= kind
		var/i = spot(kind == "wreck" ? VOYAGE_BEACH : VOYAGE_LAND, 16, TRUE) || spot(VOYAGE_BEACH, 12, TRUE)
		if (!i)
			continue
		var/x = (i - 1) % VOYAGE_STRIP_WIDTH + 1
		var/row = round((i - 1) / VOYAGE_STRIP_WIDTH) + 1
		var/near_other = FALSE
		for (var/list/F in finds)
			if (abs(F[2] - x) < 7 && abs(F[3] - row) < 7)
				near_other = TRUE
		if (near_other)
			continue
		finds += list(list(kind, x, row))
		for (var/dx = -1 to 1)
			for (var/dy = -1 to 1)
				things[i + dx + dy * VOYAGE_STRIP_WIDTH] = null

/// Picks the island's animals and where they stand.
/datum/voyage_island/proc/choose_animals()
	animals = list()
	var/list/kinds
	var/count = 4 + draw(4)
	switch (theme)
		if ("jungle")
			kinds = list(/mob/living/simple_animal/hostile/panther, /mob/living/simple_animal/hostile/poison/snake, /mob/living/simple_animal/hostile/poison/snake/cobra, /mob/living/simple_animal/monkey, /mob/living/simple_animal/parrot)
		if ("scrub")
			kinds = list(/mob/living/simple_animal/lizard, /mob/living/simple_animal/goat, /mob/living/simple_animal/goat/female, /mob/living/simple_animal/hostile/poison/snake)
		if ("marsh")
			kinds = list(/mob/living/simple_animal/hostile/alligator, /mob/living/simple_animal/mosquito, /mob/living/simple_animal/mosquito, /mob/living/simple_animal/leech, /mob/living/simple_animal/hostile/poison/snake)
		if ("crag")
			kinds = list(/mob/living/simple_animal/goat, /mob/living/simple_animal/goat/female, /mob/living/simple_animal/seagull, /mob/living/simple_animal/hostile/panther)
		if ("volcano")
			kinds = list(/mob/living/simple_animal/lizard, /mob/living/simple_animal/boar_boar, /mob/living/simple_animal/boar_gilt, /mob/living/simple_animal/parrot)
		else
			kinds = list(/mob/living/simple_animal/seagull, /mob/living/simple_animal/crab/small, /mob/living/simple_animal/lizard)
	for (var/n = 1 to count)
		animal(kinds[draw(kinds.len)], VOYAGE_LAND)
	for (var/n = 1 to 2)
		animal(/mob/living/simple_animal/crab/small, VOYAGE_BEACH)
	if (theme == "palm")
		animal(/mob/living/simple_animal/sea_turtle, VOYAGE_BEACH)

/// Notes an animal at a random tile of kind.
/datum/voyage_island/proc/animal(path, kind)
	var/i = spot(kind, 10)
	if (i)
		animals += list(list(path, (i - 1) % VOYAGE_STRIP_WIDTH + 1, round((i - 1) / VOYAGE_STRIP_WIDTH) + 1))

/// Returns the turf of tile (x, row) on the given side of the ship. Islands lie on the map's second level, beside the deck.
/datum/voyage_island/proc/place(x, row, side)
	return locate(x, side == "north" ? VOYAGE_NORTH_Y + row : VOYAGE_SOUTH_Y - row, 2)

/// Builds the island on the open sea beside the ship. Without fresh its people and treasure are left out.
/datum/voyage_island/proc/build(side, fresh = TRUE)
	var/i = 0
	for (var/row = 1 to VOYAGE_STRIP_DEPTH)
		for (var/x = 1 to VOYAGE_STRIP_WIDTH)
			i++
			var/path = ground[i] == VOYAGE_ROCK ? /turf/wall/rockwall : turfs[i]
			if (!path)
				continue
			var/turf/T = place(x, row, side)
			if (T.type != path)
				T.ChangeTurf(path)
			path = things[i]
			if (path)
				new path(place(x, row, side))
		sleep(-1)
	for (var/list/F in finds)
		build_find(F[1], F[2], F[3], side, fresh)
	for (var/list/A in animals)
		var/path = A[1]
		new path(place(A[2], A[3], side))

/// Builds one find around tile (x, row).
/datum/voyage_island/proc/build_find(kind, x, row, side, fresh)
	var/turf/C = place(x, row, side)
	var/turf/W = place(x - 1, row, side)
	var/turf/E = place(x + 1, row, side)
	var/turf/N = place(x, row + 1, side)
	var/turf/S = place(x, row - 1, side)
	switch (kind)
		if ("castaway")
			new /obj/structure/oven/fireplace(C)
			new /obj/structure/bed/bedroll(W)
			if (fresh)
				chest(E, list(/obj/item/weapon/reagent_containers/food/drinks/bottle/rum, /obj/item/stack/material/rope, /obj/item/weapon/material/machete1, /obj/item/stack/money/doubloon/ten))
				new /mob/living/simple_animal/hostile/human/voyage/pirate/friendly/blindman(S)
		if ("pirates")
			new /obj/structure/oven/fireplace(C)
			new /obj/structure/bed/bedroll(W)
			new /obj/structure/bed/bedroll(E)
			if (fresh)
				chest(N, list(/obj/item/stack/money/doubloon/ten, /obj/item/stack/money/doubloon/ten, /obj/item/stack/money/goldvaluables, /obj/item/stack/money/gems))
				new /mob/living/simple_animal/hostile/human/voyage/pirate(place(x - 1, row - 1, side))
				new /mob/living/simple_animal/hostile/human/voyage/pirate(place(x + 1, row - 1, side))
				new /mob/living/simple_animal/hostile/human/voyage/pirate/ranged(S)
		if ("natives")
			new /obj/structure/oven/fireplace(C)
			new /obj/structure/religious/totem(N)
			new /obj/structure/bed/bedroll(W)
			new /obj/structure/bed/bedroll(E)
			new /obj/item/flashlight/tiki_torch(place(x - 1, row + 1, side))
			if (fresh)
				new /obj/item/stack/money/gems(place(x + 1, row + 1, side))
				new /obj/item/stack/medical/advanced/herbs(W)
				new /mob/living/simple_animal/hostile/human/native(place(x - 1, row - 1, side))
				new /mob/living/simple_animal/hostile/human/native(place(x + 1, row - 1, side))
				new /mob/living/simple_animal/hostile/human/native/ranged(S)
		if ("shrine")
			new /obj/structure/religious/moai(W)
			new /obj/structure/religious/moai(E)
			if (fresh)
				new /obj/item/stack/money/goldvaluables(C)
				new /obj/item/stack/money/goldvaluables(C)
				new /obj/item/stack/money/gems(C)
				new /mob/living/simple_animal/hostile/poison/snake/cobra(N)
		if ("wreck")
			for (var/turf/T in list(C, W, E, N))
				new /obj/covers/wood_ship(T)
			if (fresh)
				new /obj/structure/closet/crate/rations/biscuits(W)
				new /obj/structure/closet/crate/cannonball(E)
				new /obj/structure/closet/crate/wood(N)
				new /obj/item/stack/material/cloth(C)

/// Puts a chest on T with one of each of contents inside.
/datum/voyage_island/proc/chest(turf/T, list/contents)
	var/obj/structure/closet/crate/chest/box = new(T)
	for (var/path in contents)
		new path(box)

#undef VOYAGE_STRIP_WIDTH
#undef VOYAGE_STRIP_DEPTH
#undef VOYAGE_CLEAR_ROWS
#undef VOYAGE_LANDING_X
#undef VOYAGE_LANDING_ROW
#undef VOYAGE_SHALLOWS
#undef VOYAGE_NORTH_Y
#undef VOYAGE_SOUTH_Y
#undef VOYAGE_DEEP
#undef VOYAGE_SHALLOW
#undef VOYAGE_BEACH
#undef VOYAGE_LAND
#undef VOYAGE_FRESH
#undef VOYAGE_ROCK
#undef VOYAGE_LAVA
