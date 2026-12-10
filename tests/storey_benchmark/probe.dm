// Phase 3 benchmark (docs/rock-storeys.md): rock storeys versus cave
// z-levels on a Gaia-sized map (500 x 350). Digs 10k, 50k and 150k gallery
// tiles across the rock storeys and, at each count, measures memory, how many
// objects that makes, a savefile estimate, how long the digging took and the
// per-call cost of the storey work that runs while people are down there:
// sight in the rock (blanks and dark), lights in reach, the route index and
// loft lookups on the busiest tile. Then adds one cave z-level with its
// lighting, as a cave plane costs today, for comparison. Writes receipt.json.
/world
	hub = ""
	visibility = 0
	maxx = 500
	maxy = 350
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_bench_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_bench_probe/New()
	map = src

/turf/floor/plating/storey_bench_probe
	is_diggable = TRUE

/mob/living/human/storey_bench_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_bench_seed = 1789

/// Seeded 0..1 for the benchmark layout (the same every run).
/proc/storey_bench_rand(salt, n)
	return hex2num(copytext(md5("bench:[storey_bench_seed]:[salt]:[n]"), 1, 7)) / 16777215

/// Resident memory of this DreamDaemon in kB (Linux /proc), or -1.
/proc/storey_bench_rss()
	fdel("rss.txt")
	shell("grep VmRSS /proc/[world.process]/status > rss.txt")
	var/text = file2text("rss.txt")
	var/list/parts = splittext(text, regex("\\s+"))
	for (var/p in parts)
		var/n = text2num(p)
		if (isnum(n))
			return n
	return -1

/// Storey for the n-th room: most galleries are shallow, few go deep.
/proc/storey_bench_storey(n)
	var/r = storey_bench_rand("band", n)
	if (r < 0.6)
		return -3 - round(storey_bench_rand("s1", n) * 6)
	if (r < 0.85)
		return -9 - round(storey_bench_rand("s2", n) * 8)
	if (r < 0.95)
		return -17 - round(storey_bench_rand("s3", n) * 8)
	return -25 - round(storey_bench_rand("s4", n) * 9)

var/storey_bench_rooms = 0
// Profiled digging seconds so far, the deep base included.
var/storey_bench_dig_total = 0
var/storey_bench_dug = 0
// The densest spot (a base dug deep under one place) for the per-call costs.
var/turf/storey_bench_hot = null
var/storey_bench_hot_storey = -3
var/storey_bench_lamps_done = FALSE

/// Digs one room: a gallery 2 wide and 6-14 long, then a chamber 5x5 to 9x9 at its end.
/proc/storey_bench_room()
	var/n = ++storey_bench_rooms
	var/storey = storey_bench_storey(n)
	var/x0 = 20 + round(storey_bench_rand("x", n) * (world.maxx - 40))
	var/y0 = 20 + round(storey_bench_rand("y", n) * (world.maxy - 40))
	var/len = 6 + round(storey_bench_rand("len", n) * 8)
	var/side = 5 + round(storey_bench_rand("side", n) * 4)
	var/dir = pick(NORTH, SOUTH, EAST, WEST)
	var/dx = (dir == EAST) ? 1 : (dir == WEST ? -1 : 0)
	var/dy = (dir == NORTH) ? 1 : (dir == SOUTH ? -1 : 0)
	for (var/i in 0 to len - 1)
		for (var/w in 0 to 1)
			storey_bench_dig(x0 + dx * i + (dy ? w : 0), y0 + dy * i + (dx ? w : 0), storey)
	var/cx = x0 + dx * len
	var/cy = y0 + dy * len
	for (var/ix in 0 to side - 1)
		for (var/iy in 0 to side - 1)
			storey_bench_dig(cx + ix - round(side / 2), cy + iy - round(side / 2), storey)

/proc/storey_bench_dig(x, y, storey)
	var/turf/T = locate(x, y, 1)
	if (!T || T.x <= 2 || T.y <= 2 || T.x >= world.maxx - 1 || T.y >= world.maxy - 1)
		return
	if (loft_at(T, storey))
		return
	rock_storey_open(T, storey)
	storey_bench_dug++

/// The deep base: a 9x9 chamber on every rock storey from -3 to -20 under one place.
/proc/storey_bench_deep_base()
	set background = TRUE
	storey_bench_hot = locate(250, 175, 1)
	for (var/storey in -3 to -20 step -1)
		for (var/ix in -4 to 4)
			for (var/iy in -4 to 4)
				storey_bench_dig(250 + ix, 175 + iy, storey)

/proc/storey_bench_count(path)
	set background = TRUE
	. = 0
	for (var/obj/O in world)
		if (istype(O, path) && !QDELETED(O))
			.++

/// The probe runs no garbage collector: counts the faces dug away that the collector would have freed (their memory is still in the RSS figure).
/proc/storey_bench_collect()
	set background = TRUE
	. = 0
	for (var/obj/structure/rock_face/F in world)
		if (QDELETED(F))
			.++

/// Bytes per object of path, as a native savefile holds the scalar fields persistence saves (get_saved_vars), over count of them: an estimate, not the save format.
/// Links and lists are written as a short tag. Returns list(bytes, field names of the last one, overlays per object).
/proc/storey_bench_save_bytes(path, count)
	fdel("bench.sav")
	var/savefile/F = new("bench.sav")
	var/written = 0
	var/overlays = 0
	var/names = ""
	for (var/obj/O in world)
		if (!istype(O, path) || QDELETED(O))
			continue
		written++
		var/list/fields = O.get_saved_vars()
		names = jointext(fields, ",")
		overlays += length(O.overlays)
		for (var/k in fields)
			var/v = O.vars[k]
			if (!isnull(v) && !isnum(v) && !istext(v) && !ispath(v))
				v = islist(v) ? "list:[length(v)]" : "ref"
			F["o[written]/[k]"] << v
		if (written >= count)
			break
	F = null
	var/size = length(file("bench.sav"))
	fdel("bench.sav")
	return list(written ? round(size / written, 0.1) : 0, names, written ? round(overlays / written, 0.01) : 0)

// Each measured job is its own proc so the profiler times it alone.
/proc/storey_bench_job_blanks(mob/living/human/H, n)
	for (var/i in 1 to n)
		H.loft_walls_hidden_turfs(9, 8)

/proc/storey_bench_job_lights(turf/T, storey, n)
	for (var/i in 1 to n)
		rock_sight_lights(T, storey, 9 + 7)

/proc/storey_bench_job_dark(mob/living/human/H, n)
	var/list/lights = list()
	for (var/i in 1 to n)
		H.rock_storey_dark_alphas(9, 8, lights)

/proc/storey_bench_job_dark_lit(mob/living/human/H, n)
	// The torch in hand and the lamp three tiles off (storey_bench_lamps_put), as the index finds them.
	var/list/lights = rock_sight_lights(get_turf(H), storey_bench_hot_storey, 9 + 7)
	for (var/i in 1 to n)
		H.rock_storey_dark_alphas(9, 8, lights)

/// Puts a lit torch in H's hand and a lamp on the gallery floor three tiles east of T, once: real lights filed in the index.
/proc/storey_bench_lamps_put(mob/living/human/H, turf/T)
	if (storey_bench_lamps_done)
		return
	storey_bench_lamps_done = TRUE
	var/obj/item/flashlight/torch = new(T)
	torch.loft_item_put_up(storey_bench_hot_storey)
	H.put_in_hands(torch)
	torch.set_light(5, 1)
	var/obj/item/flashlight/lamp = new(locate(T.x + 3, T.y, T.z))
	lamp.loft_item_put_up(storey_bench_hot_storey)
	lamp.set_light(4, 1)

/proc/storey_bench_job_routes(turf/T, n)
	for (var/i in 1 to n)
		storey_routes_near(T.z, T.x - 20, T.x + 20, T.y - 20, T.y + 20)

/proc/storey_bench_job_loft_at(turf/T, storey, n)
	for (var/i in 1 to n)
		loft_at(T, storey)

/proc/storey_bench_job_contents(turf/T, n)
	for (var/i in 1 to n)
		for (var/obj/O in T)
			if (O.density)
				break

/proc/storey_bench_job_dig(count)
	set background = TRUE
	while (storey_bench_dug < count)
		storey_bench_room()

/proc/storey_bench_job_level()
	world.maxz++

/// Lights a new level as startup does (create_lighting): corners first, then overlays, then the corners go active.
/proc/storey_bench_job_level_lighting(z)
	set background = TRUE
	var/list/fresh = create_lighting_corners_zlevel(z, TRUE)
	create_lighting_overlays_zlevel(z)
	for (var/datum/lighting_corner/C in fresh)
		C.update_active(TRUE)
	return length(fresh)

/// Seconds the profiler gave proc name (its total, callees included).
/proc/storey_bench_profiled(list/rows, name)
	for (var/list/row in rows)
		if (row["name"] == name)
			return row["total"]
	return 0

/proc/storey_bench_profile_rows()
	var/list/rows = json_decode(world.Profile(PROFILE_REFRESH, null, "json"))
	world.Profile(PROFILE_STOP)
	return islist(rows) ? rows : list()

/proc/storey_bench_measure(list/receipt, label, target, mob/living/human/H)
	set background = TRUE
	var/list/tier = list()
	world.Profile(PROFILE_CLEAR)
	world.Profile(PROFILE_START)
	storey_bench_job_dig(target)
	var/list/rows = storey_bench_profile_rows()
	tier["dug_tiles"] = storey_bench_dug
	tier["rooms"] = storey_bench_rooms
	tier["dig_seconds_since_last_tier"] = storey_bench_profiled(rows, "/proc/storey_bench_job_dig")
	storey_bench_dig_total += tier["dig_seconds_since_last_tier"]
	tier["dig_seconds_total"] = round(storey_bench_dig_total, 0.01)
	tier["faces_dug_away_uncollected"] = storey_bench_collect()
	tier["rss_kb"] = storey_bench_rss()
	tier["floors"] = storey_bench_count(/obj/structure/loft/cellar/rock)
	tier["faces"] = storey_bench_count(/obj/structure/rock_face)
	tier["loft_wall_epoch"] = loft_wall_epoch
	// The busiest surface tile and how much stands on it.
	var/turf/T = storey_bench_hot
	tier["hot_tile_objects"] = length(T.contents)
	var/total = 0
	var/tiles = 0
	var/most = 0
	for (var/turf/U in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		var/c = length(U.contents)
		if (c)
			total += c
			tiles++
			most = max(most, c)
	tier["tiles_with_storey_things"] = tiles
	tier["objects_per_such_tile"] = tiles ? round(total / tiles, 0.01) : 0
	tier["most_objects_on_a_tile"] = most
	// Per-call costs for someone down in the deep base.
	var/obj/structure/loft/cellar/rock/R = loft_at(T, storey_bench_hot_storey)
	H.forceMove(T)
	H.loft_floor = R
	storey_bench_lamps_put(H, T)
	tier["lights_found"] = length(rock_sight_lights(T, storey_bench_hot_storey, 9 + 7))
	if (tier["lights_found"] != 2)
		CRASH("the index found [tier["lights_found"]] lights, not the torch and the lamp")
	world.Profile(PROFILE_CLEAR)
	world.Profile(PROFILE_START)
	storey_bench_job_blanks(H, 200)
	storey_bench_job_lights(T, storey_bench_hot_storey, 200)
	storey_bench_job_dark(H, 200)
	storey_bench_job_dark_lit(H, 100)
	storey_bench_job_routes(T, 2000)
	storey_bench_job_loft_at(T, -20, 2000)
	storey_bench_job_contents(T, 2000)
	rows = storey_bench_profile_rows()
	tier["ms_per_sight_blanks"] = round(storey_bench_profiled(rows, "/proc/storey_bench_job_blanks") * 1000 / 200, 0.001)
	tier["ms_per_lights_in_reach"] = round(storey_bench_profiled(rows, "/proc/storey_bench_job_lights") * 1000 / 200, 0.001)
	tier["ms_per_dark_alphas"] = round(storey_bench_profiled(rows, "/proc/storey_bench_job_dark") * 1000 / 200, 0.001)
	tier["ms_per_dark_alphas_two_lights"] = round(storey_bench_profiled(rows, "/proc/storey_bench_job_dark_lit") * 1000 / 100, 0.001)
	tier["ms_per_routes_near"] = round(storey_bench_profiled(rows, "/proc/storey_bench_job_routes") * 1000 / 2000, 0.0001)
	tier["ms_per_loft_at_hot_tile"] = round(storey_bench_profiled(rows, "/proc/storey_bench_job_loft_at") * 1000 / 2000, 0.0001)
	tier["ms_per_contents_loop_hot_tile"] = round(storey_bench_profiled(rows, "/proc/storey_bench_job_contents") * 1000 / 2000, 0.0001)
	receipt[label] = tier

/proc/storey_bench_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_bench_probe
	map.rock_caverns = FALSE
	var/list/receipt = list("engine" = "[world.byond_version].[world.byond_build]", "map" = "[world.maxx]x[world.maxy]")
	rand_seed(storey_bench_seed)
	receipt["rss_kb_start"] = storey_bench_rss()
	var/mob/living/human/storey_bench_probe/H = new(locate(10, 10, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	// The baseline for every memory figure: before any rock is dug, the deep base included.
	receipt["rss_kb_before_digging"] = storey_bench_rss()
	world.Profile(PROFILE_CLEAR)
	world.Profile(PROFILE_START)
	storey_bench_deep_base()
	storey_bench_dig_total = storey_bench_profiled(storey_bench_profile_rows(), "/proc/storey_bench_deep_base")
	receipt["deep_base_tiles"] = storey_bench_dug
	receipt["deep_base_seconds"] = storey_bench_dig_total
	storey_bench_measure(receipt, "storeys_10k", 10000, H)
	storey_bench_measure(receipt, "storeys_50k", 50000, H)
	storey_bench_measure(receipt, "storeys_150k", 150000, H)
	receipt["save_floor"] = storey_bench_save_bytes(/obj/structure/loft/cellar/rock, 2000)
	receipt["save_face"] = storey_bench_save_bytes(/obj/structure/rock_face, 2000)
	// One cave z-level as the planes cost it: the level, then its lighting.
	var/before = storey_bench_rss()
	world.Profile(PROFILE_CLEAR)
	world.Profile(PROFILE_START)
	storey_bench_job_level()
	var/list/rows = storey_bench_profile_rows()
	var/after_level = storey_bench_rss()
	receipt["plane_level_seconds"] = storey_bench_profiled(rows, "/proc/storey_bench_job_level")
	receipt["plane_level_rss_kb"] = after_level - before
	// A failure here throws: the run fails rather than pass without the comparison.
	world.Profile(PROFILE_CLEAR)
	world.Profile(PROFILE_START)
	receipt["plane_lighting_corners"] = storey_bench_job_level_lighting(world.maxz)
	rows = storey_bench_profile_rows()
	receipt["plane_lighting_seconds"] = storey_bench_profiled(rows, "/proc/storey_bench_job_level_lighting")
	receipt["plane_lighting_rss_kb"] = storey_bench_rss() - after_level
	receipt["rss_kb_end"] = storey_bench_rss()
	return receipt

/world/New()
	OpenPort("none")
	var/list/receipt
	try
		receipt = storey_bench_run()
		text2file("PASS", "result.txt")
	catch (var/exception/e)
		receipt = list("error" = "[e] [e.file]:[e.line]")
		text2file("FAIL [e] [e.file]:[e.line]", "result.txt")
	text2file(json_encode(receipt), "receipt.json")
	del(world)
