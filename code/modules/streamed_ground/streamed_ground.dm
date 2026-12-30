// Streamed ground (docs/streamed-ground.md): a map far larger than memory could
// hold filled in, on one z level. The whole grid exists, but a tile nobody is
// near is bare filler, which costs the engine a few bytes and runs no code.
//
// The map is cut into squares. A square is loaded around every visitor (a
// living, active player) and taken away a little after the last one has gone.
// Loading makes its ground from the map's seed (ground_source.dm) and puts back
// what was written down about it; unloading writes down what differs from the
// seed's ground (ground_record.dm) and leaves filler.
//
// The compiled map is small: the grid grows to its full size at the end of
// startup, after every startup sweep over the whole map has run.

/obj/map_metadata
	/// Full size of the streamed ground, in tiles. 0 for an ordinary map.
	var/streamed_width = 0
	var/streamed_height = 0
	/// The /datum/ground_source that makes this map's ground.
	var/streamed_source = null
	/// Where what changed on it is written, and TRUE for ground that begins anew every round.
	var/streamed_folder = "map_saves/ground/"
	var/streamed_fresh = FALSE
	/// Optional Sapphire SPK archive path mounted by the 64-bit sidecar (e.g. Knox County tile pack).
	var/streamed_spk = null

/// The running streamed ground, or null on every other map.
var/global/datum/streamed_ground/streamed_ground = null
/// TRUE while ground is being placed or taken away: a tile's constructor leaves the lists of all turfs and the lighting to the loader.
var/global/ground_placing = FALSE

/atom/movable
	/// The tile a loader made it on: ground_square.mark + the tile's number. Things made any other way have none.
	var/tmp/ground_mark = 0

/datum/ground_square
	var/cx
	var/cy
	/// 0-based physical square coordinates on the z-level (matches cx, cy when not virtualized).
	var/phys_cx
	var/phys_cy
	/// Its tiles and everything on them are in place.
	var/ready = FALSE
	/// Its things are gone and its tiles are being turned to filler.
	var/clearing = FALSE
	/// Load what is left without giving up any more ticks.
	var/hurry = FALSE
	/// world.time a visitor was last near.
	var/wanted_at = 0
	/// world.time its changes were last written down.
	var/checked_at = 0
	/// Tile number as text -> what the seed put on that tile, as one text (ground_record.dm). Null until someone comes close enough to change it.
	var/list/prints
	/// Compact C tile fingerprints from outbreak_shim_print_square(): flat list(idx1, h1, h2, h3, ...).
	var/list/c_prints
	/// Rows of tiles that are in place, and tiles whose recorded things are back.
	var/rows = 0
	var/restored = 0
	/// How many things its making put on it.
	var/things = 0
	/// How many of them are on each tile, by tile number, or -1 for a tile something was on before, until prints is made.
	var/list/made
	/// What the ground_mark of the things its making put on it starts from. No two loaded squares share one.
	var/mark = 0
	/// Lamps on it, while it is being made.
	var/list/lamps
	/// TRUE when any /obj/roof was placed while making this square.
	var/has_roofs = FALSE
	/// TRUE when any /turf/wall was placed while making this square.
	var/has_walls = FALSE
	/// TRUE when any /obj/structure/table was placed while making this square.
	var/has_tables = FALSE
	/// Tile number as text -> the record that stands for it on disk.
	var/list/saved
	/// The vehicles written down for it, as list(x, y, record), counted from its first tile (ground_vehicles.dm).
	var/list/parked = list()
	/// The vehicles its making put on it, and how many of parked it has seen to.
	var/list/cars_made
	var/cars_done = 0
	/// TRUE once any non-ignored atom, turf, floor, or stocked container on this square may have changed since making.
	var/possibly_dirty = FALSE
	/// Why it cannot be unloaded now, or null.
	var/held
	/// Percent of a tick the work on it has taken, and the tick usage when this stretch of it began.
	var/spent = 0
	var/began = 0

/datum/ground_square/New(new_cx, new_cy, new_phys_cx = null, new_phys_cy = null)
	cx = new_cx
	cy = new_cy
	phys_cx = isnull(new_phys_cx) ? new_cx : new_phys_cx
	phys_cy = isnull(new_phys_cy) ? new_cy : new_phys_cy
	made = new /list(GROUND_SQUARE * GROUND_SQUARE)

/// Its first tile's physical x on the z-level.
/datum/ground_square/proc/left()
	return phys_cx * GROUND_SQUARE + 1

/// Its first tile's physical y on the z-level.
/datum/ground_square/proc/bottom()
	return phys_cy * GROUND_SQUARE + 1

/// Its first tile's logical x in the county world.
/datum/ground_square/proc/world_left()
	return cx * GROUND_SQUARE + 1

/// Its first tile's logical y in the county world.
/datum/ground_square/proc/world_bottom()
	return cy * GROUND_SQUARE + 1

/datum/streamed_ground
	var/width
	var/height
	var/z = 1
	var/seed
	/// TRUE when disconnected loaded clusters pack into virtual Sparse Bubble Atlas slots instead of 1:1 physical coordinates.
	var/use_bubble_atlas = TRUE
	var/datum/sparse_bubble_atlas/atlas = null
	var/datum/ground_source/source
	/// "cx,cy" -> the square, for every square that is loaded, loading or being cleared.
	var/list/squares = list()
	/// The last thing tile_record() could not write, or null.
	var/unwritable = null
	/// The area filler belongs to.
	var/area/filler_area
	var/folder = "map_saves/ground/"
	/// Turfs that count as visitors besides the players (tests).
	var/list/extra_visitors = list()
	/// Ckey -> TRUE for people who count as online besides the clients (tests).
	var/list/extra_online = list()
	/// Visitor -> list(x, y, world.time) at the last look.
	var/list/last_seen = list()
	var/busy = FALSE
	/// Things taken off the map with their ground that still have to be deleted (sweep()).
	var/list/leavings = list()
	/// Squares someone has come close to that are not noted yet (print_square()) -> how close, in tiles.
	var/list/unprinted = list()
	/// The mark given to the last square made.
	var/last_mark = 0
	/// Lighting overlays taken off tiles, for the next lamp.
	var/list/spare_overlays = list()
	/// Clean zombie_city roofs parked off-map, keyed by exact roof type, for the next load.
	var/list/spare_roofs = list()
	/// Clean live_tree objects parked off-map for the next load.
	var/list/spare_trees = list()
	/// Vehicle -> its parts standing on the ground, and each of those -> its vehicle (ground_vehicles.dm).
	var/list/cars = list()
	var/list/aboard = list()
	// Counters for the status line and tests.
	var/loads = 0
	var/unloads = 0
	var/urgent_loads = 0
	var/written = 0
	var/refills = 0
	var/load_ms = 0
	var/unload_ms = 0
	/// Loaded squares that skipped full unload scanning because possibly_dirty stayed FALSE.
	var/tmp/clean_unloads = 0
	/// The most of one tick the loader has taken in one go, in percent.
	var/longest = 0
	/// Target grid size and world.time when excess grid tiles first became eligible to shrink.
	var/tmp/shrink_target_x = 0
	var/tmp/shrink_target_y = 0
	var/tmp/shrink_since = 0
	var/tmp/grid_grows = 0
	var/tmp/grid_shrinks = 0

/// Starts streamed ground when the running map asks for it. Returns TRUE when it did.
/proc/streamed_ground_start()
	if (streamed_ground || !map || !map.streamed_width || !map.streamed_height)
		return FALSE
	var/datum/streamed_ground/G = new
	G.folder = map.streamed_folder
	if (map.streamed_fresh)
		fdel(G.folder)
	if (!G.begin(map.streamed_width, map.streamed_height, map.streamed_source))
		return FALSE
	return TRUE

/// Reads the map's own record and grows the grid. Returns TRUE when the ground is ready for visitors.
/datum/streamed_ground/proc/begin(new_width, new_height, source_path)
	width = new_width - new_width % GROUND_SQUARE
	height = new_height - new_height % GROUND_SQUARE
	if (!ispath(source_path, /datum/ground_source) || width < world.maxx || height < world.maxy)
		log_game("Streamed ground: a map of [new_width] x [new_height] made by [source_path || "nothing"] cannot start.")
		return FALSE
	if (!read_map_record(source_path))
		return FALSE
	source = new source_path(seed, width, height)
	var/filler = world.turf
	var/started = world.timeofday
	var/started_realtime = world.realtime
	streamed_ground = src
	if (world.params["bubble_atlas"] == "0")
		use_bubble_atlas = FALSE
	if (use_bubble_atlas)
		atlas = new /datum/sparse_bubble_atlas(z, SPARSE_ATLAS_MODE_VIRTUAL, width, height, GROUND_SQUARE, SPARSE_ATLAS_MICRO_SLOT_SQUARES, 2, min(width, GROUND_GRID_MIN))
		atlas.grid_step = SPARSE_ATLAS_DEFAULT_GRID_STEP
		atlas.grid_rim = SPARSE_ATLAS_DEFAULT_GRID_RIM
		sparse_atlas_ss().register_atlas(atlas)
	filler_area = locate(world.area)
	if (!filler_area || filler_area.type != world.area)
		filler_area = new world.area
	ground_placing = TRUE
	try
		// The compiled corner becomes filler like the rest; world.maxx and world.maxy grow on demand as ground loads.
		for (var/turf/T as anything in block(1, 1, z, world.maxx, world.maxy, z))
			strip_lighting(T)
			if (T.loc != filler_area)
				filler_area.contents += T
			new filler(T)
	catch (var/exception/E)
		ground_placing = FALSE
		throw E
	ground_placing = FALSE
	open_sidecar()
	follow_daylight()
	read_homes()
	if (begun_low)
		read_raised()
	world.log << "Streamed ground: [width] x [height] ready (grid [world.maxx] x [world.maxy]) in [wall_clock_elapsed(started, started_realtime, world.timeofday, world.realtime) / 10] s, seed [num2text(seed, 9)]."
	return TRUE

/// Rounds need up to the next GROUND_GRID_STEP tile boundary, bounded by GROUND_GRID_MIN and limit.
/datum/streamed_ground/proc/quantize_grid(need, limit)
	if (need <= GROUND_GRID_MIN)
		return min(limit, GROUND_GRID_MIN)
	return min(limit, CEILING(need, GROUND_GRID_STEP))

/// Grows world.maxx and world.maxy on demand so coordinates up to need_x, need_y plus GROUND_GRID_RIM exist.
/datum/streamed_ground/proc/ensure_grid(need_x, need_y)
	var/tx = quantize_grid(clamp(round(need_x) + GROUND_GRID_RIM, GROUND_GRID_MIN, width), width)
	var/ty = quantize_grid(clamp(round(need_y) + GROUND_GRID_RIM, GROUND_GRID_MIN, height), height)
	shrink_since = 0
	if (tx <= world.maxx && ty <= world.maxy)
		return FALSE
	var/target_x = max(world.maxx, tx)
	var/target_y = max(world.maxy, ty)
	ground_placing = TRUE
	try
		if (target_y < target_x)
			if (world.maxy != target_y)
				world.maxy = target_y
			if (world.maxx != target_x)
				world.maxx = target_x
		else
			if (world.maxx != target_x)
				world.maxx = target_x
			if (world.maxy != target_y)
				world.maxy = target_y
	catch (var/exception/E)
		ground_placing = FALSE
		throw E
	ground_placing = FALSE
	grid_grows++
	return TRUE

/// Converts an atom or turf on z to its logical county X coordinate (O(1) via Sparse Bubble Atlas).
/datum/streamed_ground/proc/world_x(atom/A)
	if (!istype(A))
		return 0
	var/turf/T = isturf(A) ? A : (isturf(A.loc) ? A.loc : get_turf(A))
	if (!T)
		return A.x
	if (use_bubble_atlas && atlas && T.z == z)
		return atlas.world_x_from_phys(T.x, T.y)
	return T.x

/// Converts an atom or turf on z to its logical county Y coordinate (O(1) via Sparse Bubble Atlas).
/datum/streamed_ground/proc/world_y(atom/A)
	if (!istype(A))
		return 0
	var/turf/T = isturf(A) ? A : (isturf(A.loc) ? A.loc : get_turf(A))
	if (!T)
		return A.y
	if (use_bubble_atlas && atlas && T.z == z)
		return atlas.world_y_from_phys(T.x, T.y)
	return T.y

/// Returns logical county list(wx, wy) for atom or turf A on z, or null if A lies inside a virtual void gutter.
/datum/streamed_ground/proc/world_xy(atom/A)
	if (!istype(A))
		return null
	var/turf/T = isturf(A) ? A : (isturf(A.loc) ? A.loc : get_turf(A))
	if (!T || T.z != z)
		return null
	if (use_bubble_atlas && atlas)
		return atlas.phys_to_world_xy(T.x, T.y)
	return list(T.x, T.y)

/// Ensures logical tile x, y is mapped inside the physical z-level (when create_bubble is TRUE) and returns its /turf, or null when unmapped/out of bounds.
/datum/streamed_ground/proc/turf_at(x, y, create_bubble = TRUE)
	if (!isnum(x) || !isnum(y) || x < 1 || y < 1 || x > width || y > height)
		return null
	if (use_bubble_atlas && atlas)
		return atlas.turf_at_world(x, y, create_bubble)
	if (!create_bubble && (x > world.maxx || y > world.maxy))
		return null
	if (x > world.maxx || y > world.maxy)
		ensure_grid(x, y)
	return locate(x, y, z)

/// Returns TRUE when no squares are loaded and no visitors, clients, agents or online homes need ground.
/datum/streamed_ground/proc/is_idle()
	if (squares.len || extra_visitors.len || leavings.len || clients.len)
		return FALSE
	for (var/mob/living/L in agent_characters)
		if (L.stat != DEAD && discord_play_session(L))
			return FALSE
	if (has_online_homes())
		return FALSE
	return TRUE

/// Returns an estimate of active online visitors/players on streamed ground for population-scaled pools.
/datum/streamed_ground/proc/active_visitor_count()
	var/count = extra_visitors.len
	for (var/client/C in clients)
		var/mob/living/L = C.mob
		if (istype(L) && L.stat != DEAD && C.inactivity < GROUND_IDLE)
			count++
	if (length(agent_characters))
		for (var/mob/living/L in agent_characters)
			if (L.stat != DEAD && discord_play_session(L))
				count++
	return max(0, count)

/// Computes a population-scaled pool capacity bounded by min_cap and max_cap.
/datum/streamed_ground/proc/scaled_pool_cap(per_visitor, min_cap, max_cap)
	var/v = active_visitor_count()
	if (v <= 0)
		return min_cap
	return clamp(min_cap + v * per_visitor, min_cap, max_cap)

/// Trims spare lighting overlays, trees, roofs, and source block-plan caches to current population-scaled caps.
/datum/streamed_ground/proc/trim_spare_pools()
	var/was_placing = ground_placing
	ground_placing = TRUE
	var/overlay_cap = scaled_pool_cap(128, 64, GROUND_SPARE_OVERLAYS)
	while (spare_overlays.len > overlay_cap)
		var/atom/movable/lighting_overlay/O = spare_overlays[spare_overlays.len]
		spare_overlays.len--
		if (O && !QDELETED(O))
			qdel(O)
	var/tree_cap = scaled_pool_cap(192, 64, GROUND_SPARE_TREES)
	while (spare_trees.len > tree_cap)
		var/obj/structure/wild/tree/live_tree/TR = spare_trees[spare_trees.len]
		spare_trees.len--
		if (TR && !QDELETED(TR))
			qdel(TR)
	var/roof_cap = scaled_pool_cap(160, 64, GROUND_SPARE_ROOFS)
	for (var/rtype in spare_roofs)
		var/list/rpool = spare_roofs[rtype]
		if (!islist(rpool))
			continue
		while (rpool.len > roof_cap)
			var/obj/roof/R = rpool[rpool.len]
			rpool.len--
			if (R && !QDELETED(R))
				qdel(R)
	ground_placing = was_placing
	source?.trim_caches(active_visitor_count())

/// Releases parked object pools, source caches and ephemeral weather grids once an empty server shrinks to GROUND_GRID_MIN.
/datum/streamed_ground/proc/drain_pools()
	ground_placing = TRUE
	for (var/rtype in spare_roofs)
		var/list/rpool = spare_roofs[rtype]
		for (var/obj/roof/R as anything in rpool)
			if (R && !QDELETED(R))
				qdel(R)
	spare_roofs.Cut()
	for (var/obj/structure/wild/tree/live_tree/TR as anything in spare_trees)
		if (TR && !QDELETED(TR))
			qdel(TR)
	spare_trees.Cut()
	for (var/atom/movable/lighting_overlay/O as anything in spare_overlays)
		if (O && !QDELETED(O))
			qdel(O)
	spare_overlays.Cut()
	ground_placing = FALSE
	source?.release_caches()
	weather_air_hibernate()

/// Computes the smallest quantized list(want_x, want_y) covering all loaded squares and live entities on z.
/datum/streamed_ground/proc/active_grid_bounds()
	if (use_bubble_atlas && atlas)
		var/list/ab = atlas.active_physical_bounds()
		var/want_px = ab[1]
		var/want_py = ab[2]
		var/max_px = 0
		var/max_py = 0
		for (var/key in squares)
			var/datum/ground_square/S = squares[key]
			if (S)
				max_px = max(max_px, (S.phys_cx + atlas.gutter_squares + 1) * GROUND_SQUARE)
				max_py = max(max_py, (S.phys_cy + atlas.gutter_squares + 1) * GROUND_SQUARE)
		for (var/V as anything in extra_visitors)
			if (isatom(V))
				var/atom/AV = V
				var/turf/T = isturf(AV) ? AV : (isturf(AV.loc) ? AV.loc : get_turf(AV))
				if (T && T.z == z)
					max_px = max(max_px, T.x + GROUND_KEEP_RANGE)
					max_py = max(max_py, T.y + GROUND_KEEP_RANGE)
		for (var/client/C in clients)
			var/turf/T = C.mob ? get_turf(C.mob) : null
			if (T && T.z == z)
				max_px = max(max_px, T.x + GROUND_KEEP_RANGE)
				max_py = max(max_py, T.y + GROUND_KEEP_RANGE)
		for (var/mob/living/human/H in human_mob_list)
			var/turf/T = isturf(H.loc) ? H.loc : get_turf(H)
			if (T && T.z == z && !QDELETED(H))
				max_px = max(max_px, T.x + 16)
				max_py = max(max_py, T.y + 16)
		for (var/mob/living/L in agent_characters)
			var/turf/T = get_turf(L)
			if (T && T.z == z && !QDELETED(L))
				max_px = max(max_px, T.x + GROUND_KEEP_RANGE)
				max_py = max(max_py, T.y + GROUND_KEEP_RANGE)
		for (var/obj/structure/vehicleparts/axis/AX as anything in cars)
			var/turf/T = isturf(AX?.loc) ? AX.loc : get_turf(AX)
			if (T && T.z == z && !QDELETED(AX))
				max_px = max(max_px, T.x + 16)
				max_py = max(max_py, T.y + 16)
		var/datum/outbreak/county_v = outbreak()
		var/atom/movable/cop_v = county_v?.copter
		if (cop_v && !QDELETED(cop_v) && cop_v.z == z)
			max_px = max(max_px, cop_v.x + 16)
			max_py = max(max_py, cop_v.y + 16)
		if (map && isturf(map.loc) && map.z == z && (map.x > GROUND_GRID_MIN || map.y > GROUND_GRID_MIN))
			max_px = max(max_px, map.x)
			max_py = max(max_py, map.y)
		if (max_px > want_px)
			want_px = min(width, atlas.quantize_dim(max_px + atlas.grid_rim))
		if (max_py > want_py)
			want_py = min(height, atlas.quantize_dim(max_py + atlas.grid_rim))
		return list(clamp(want_px, min(width, GROUND_GRID_MIN), width), clamp(want_py, min(height, GROUND_GRID_MIN), height))
	var/max_x = 0
	var/max_y = 0
	for (var/key in squares)
		var/datum/ground_square/S = squares[key]
		if (S)
			max_x = max(max_x, (S.cx + 1) * GROUND_SQUARE)
			max_y = max(max_y, (S.cy + 1) * GROUND_SQUARE)
	for (var/V as anything in extra_visitors)
		if (islist(V) && length(V) >= 2)
			max_x = max(max_x, V[1] + GROUND_KEEP_RANGE)
			max_y = max(max_y, V[2] + GROUND_KEEP_RANGE)
		else if (isatom(V))
			var/atom/AV = V
			var/turf/T = isturf(AV) ? AV : (isturf(AV.loc) ? AV.loc : get_turf(AV))
			if (T && T.z == z)
				max_x = max(max_x, T.x + GROUND_KEEP_RANGE)
				max_y = max(max_y, T.y + GROUND_KEEP_RANGE)
	for (var/client/C in clients)
		var/turf/T = C.mob ? get_turf(C.mob) : null
		if (T && T.z == z)
			max_x = max(max_x, T.x + GROUND_KEEP_RANGE)
			max_y = max(max_y, T.y + GROUND_KEEP_RANGE)
	for (var/mob/living/human/H in human_mob_list)
		var/turf/T = isturf(H.loc) ? H.loc : get_turf(H)
		if (T && T.z == z && !QDELETED(H))
			max_x = max(max_x, T.x + 16)
			max_y = max(max_y, T.y + 16)
	for (var/mob/living/L in agent_characters)
		var/turf/T = get_turf(L)
		if (T && T.z == z && !QDELETED(L))
			max_x = max(max_x, T.x + GROUND_KEEP_RANGE)
			max_y = max(max_y, T.y + GROUND_KEEP_RANGE)
	for (var/obj/structure/vehicleparts/axis/AX as anything in cars)
		var/turf/T = isturf(AX?.loc) ? AX.loc : get_turf(AX)
		if (T && T.z == z && !QDELETED(AX))
			max_x = max(max_x, T.x + 16)
			max_y = max(max_y, T.y + 16)
	var/datum/outbreak/county = outbreak()
	var/atom/movable/cop = county?.copter
	if (cop && !QDELETED(cop) && cop.z == z)
		max_x = max(max_x, cop.x + 16)
		max_y = max(max_y, cop.y + 16)
	if (map && isturf(map.loc) && map.z == z && (map.x > GROUND_GRID_MIN || map.y > GROUND_GRID_MIN))
		max_x = max(max_x, map.x)
		max_y = max(max_y, map.y)
	if (!max_x && !max_y)
		return list(min(width, GROUND_GRID_MIN), min(height, GROUND_GRID_MIN))
	return list(
		quantize_grid(clamp(max_x + GROUND_GRID_RIM, GROUND_GRID_MIN, width), width),
		quantize_grid(clamp(max_y + GROUND_GRID_RIM, GROUND_GRID_MIN, height), height))

/// Shrinks world.maxx and world.maxy when outer tiles have stayed unused past the linger threshold, or immediately when force is TRUE.
/datum/streamed_ground/proc/shrink_grid(force = FALSE)
	if (use_bubble_atlas && atlas)
		atlas.prune_and_shrink(FALSE)
	var/min_x = min(width, GROUND_GRID_MIN)
	var/min_y = min(height, GROUND_GRID_MIN)
	if (world.maxx <= min_x && world.maxy <= min_y)
		shrink_since = 0
		return FALSE
	var/list/bounds = active_grid_bounds()
	var/want_x = min(world.maxx, bounds[1])
	var/want_y = min(world.maxy, bounds[2])
	if (want_x >= world.maxx && want_y >= world.maxy)
		shrink_since = 0
		return FALSE
	var/to_empty = (want_x <= min_x && want_y <= min_y && is_idle())
	if (!force)
		if (!to_empty && (world.maxx * world.maxy - want_x * want_y) < GROUND_GRID_SHRINK_TILES)
			shrink_since = 0
			return FALSE
		if (!shrink_since || want_x > shrink_target_x || want_y > shrink_target_y)
			shrink_target_x = want_x
			shrink_target_y = want_y
			shrink_since = world.time
			return FALSE
		shrink_target_x = min(shrink_target_x, want_x)
		shrink_target_y = min(shrink_target_y, want_y)
		if (world.time - shrink_since < (to_empty ? GROUND_GRID_EMPTY_DELAY : GROUND_GRID_SHRINK_DELAY))
			return FALSE
	shrink_since = 0
	ground_placing = TRUE
	try
		if (want_y < world.maxy)
			world.maxy = want_y
		if (want_x < world.maxx)
			world.maxx = want_x
	catch (var/exception/E)
		ground_placing = FALSE
		throw E
	ground_placing = FALSE
	grid_shrinks++
	if (to_empty)
		drain_pools()
	return TRUE

/// Marks the loaded streamed-ground square holding where as possibly mutated.
/proc/ground_mark_turf_dirty(atom/where)
	if (ground_placing || !streamed_ground || !where)
		return
	var/turf/T = isturf(where) ? where : (isturf(where.loc) ? where.loc : get_turf(where))
	if (!T || T.z != streamed_ground.z)
		return
	var/datum/ground_square/S = streamed_ground.square_at_turf(T)
	if (S && !S.clearing)
		S.possibly_dirty = TRUE

/// Returns the loaded or loading square logical tile x, y belongs to, or null.
/datum/streamed_ground/proc/square_at(x, y)
	return squares["[round((x - 1) / GROUND_SQUARE)],[round((y - 1) / GROUND_SQUARE)]"]

/// Returns the loaded or loading square physical turf T belongs to, or null when T is unloaded or in a void gutter.
/datum/streamed_ground/proc/square_at_turf(turf/T)
	if (!T || T.z != z)
		return null
	if (use_bubble_atlas && atlas)
		var/list/w = atlas.phys_to_world_xy(T.x, T.y)
		return w ? square_at(w[1], w[2]) : null
	return square_at(T.x, T.y)

/// Returns FALSE when T is in a virtual void gutter or on ground that is being made or cleared.
/datum/streamed_ground/proc/may_enter(atom/movable/mover, turf/T)
	if (T.z != z || isobserver(mover))
		return TRUE
	if (use_bubble_atlas && atlas && !atlas.bubble_at_phys_tile(T.x, T.y))
		return FALSE
	var/datum/ground_square/S = square_at_turf(T)
	return !S || S.ready

/// Returns TRUE when T is filler (or unallocated beyond the current physical grid): nothing but the loader may put anything there.
/datum/streamed_ground/proc/is_filler(turf/T)
	return !T || T.type == world.turf

// ---------------------------------------------------------------- visitors

/// Returns everyone who keeps ground loaded: list of mobs and test turfs.
/datum/streamed_ground/proc/visitors()
	. = extra_visitors.Copy()
	for (var/client/C in clients)
		var/mob/living/L = C.mob
		if (istype(L) && L.stat != DEAD && C.inactivity < GROUND_IDLE)
			. += L
	for (var/mob/living/L in agent_characters)
		if (L.stat != DEAD && discord_play_session(L))
			. |= L

/// Returns TRUE when any active visitor (or extra_visitor) currently lies within range logical tiles of square S.
/datum/streamed_ground/proc/visitor_near_square(datum/ground_square/S, range)
	var/x0 = S.world_left() - range
	var/x1 = S.world_left() + GROUND_SQUARE - 1 + range
	var/y0 = S.world_bottom() - range
	var/y1 = S.world_bottom() + GROUND_SQUARE - 1 + range
	for (var/V as anything in extra_visitors)
		if (islist(V) && length(V) >= 2)
			var/vx = V[1]
			var/vy = V[2]
			if (vx >= x0 && vx <= x1 && vy >= y0 && vy <= y1)
				return TRUE
			continue
		var/atom/AV = V
		var/list/w = world_xy(AV)
		if (w && w[1] >= x0 && w[1] <= x1 && w[2] >= y0 && w[2] <= y1)
			return TRUE
	for (var/client/C in clients)
		var/mob/living/L = C.mob
		if (istype(L) && L.stat != DEAD && C.inactivity < GROUND_IDLE)
			var/list/w = world_xy(L)
			if (w && w[1] >= x0 && w[1] <= x1 && w[2] >= y0 && w[2] <= y1)
				return TRUE
	for (var/mob/living/L in agent_characters)
		if (L.stat != DEAD && discord_play_session(L))
			var/list/w = world_xy(L)
			if (w && w[1] >= x0 && w[1] <= x1 && w[2] >= y0 && w[2] <= y1)
				return TRUE
	return FALSE

/// Marks the squares near visitors as wanted. Returns the ones to load as key -> distance in tiles.
/datum/streamed_ground/proc/wanted()
	var/list/missing = list()
	var/list/seen = list()
	var/across = width / GROUND_SQUARE - 1
	var/up = height / GROUND_SQUARE - 1
	var/keep = memory_tight() ? GROUND_LOAD_RANGE : GROUND_KEEP_RANGE
	var/now = world.time
	var/list/visitors = visitors()
	warm_visitors(visitors)
	for (var/V as anything in visitors)
		var/tx
		var/ty
		if (islist(V) && length(V) >= 2)
			tx = V[1]
			ty = V[2]
		else
			var/atom/AV = V
			var/list/w = world_xy(AV)
			if (!w)
				continue
			tx = w[1]
			ty = w[2]
		seen[V] = list(tx, ty, now)
		mark(tx, ty, across, up, missing, 0, keep, now)
		// Someone moving fast also gets the ground they will be on in a few seconds.
		var/list/before = last_seen[V]
		if (before && now > before[3] && (tx != before[1] || ty != before[2]))
			var/share = 60 / (now - before[3])
			var/dx = (tx - before[1]) * share
			var/dy = (ty - before[2]) * share
			if (max(abs(dx), abs(dy)) > GROUND_SQUARE / 2 && max(abs(dx), abs(dy)) < 400)
				mark(clamp(round(tx + dx), 1, width), clamp(round(ty + dy), 1, height), across, up, missing, GROUND_URGENT_RANGE + 1, keep, now)
	last_seen = seen
	mark_homes(missing)
	return missing

/// Marks the squares around x, y. Adds those to load to missing, no nearer than floor_distance.
/datum/streamed_ground/proc/mark(x, y, across, up, list/missing, floor_distance, keep = null, now = null)
	if (isnull(keep))
		keep = memory_tight() ? GROUND_LOAD_RANGE : GROUND_KEEP_RANGE
	if (isnull(now))
		now = world.time
	var/first_cx = max(0, round((x - 1 - keep) / GROUND_SQUARE))
	var/last_cx = min(across, round((x - 1 + keep) / GROUND_SQUARE))
	var/first_cy = max(0, round((y - 1 - keep) / GROUND_SQUARE))
	var/last_cy = min(up, round((y - 1 + keep) / GROUND_SQUARE))
	var/list/sq = squares
	var/list/unp = unprinted
	for (var/cx = first_cx to last_cx)
		var/away_x = max(0, cx * GROUND_SQUARE + 1 - x, x - (cx + 1) * GROUND_SQUARE)
		var/cy_lo = first_cy * GROUND_SQUARE + 1
		for (var/cy = first_cy to last_cy)
			var/away = max(away_x, cy_lo - y, y - (cy_lo + GROUND_SQUARE - 1))
			cy_lo += GROUND_SQUARE
			var/key = "[cx],[cy]"
			var/datum/ground_square/S = sq[key]
			if (S && !S.clearing)
				S.wanted_at = now
				if ((away <= 4 || (S.possibly_dirty && away <= GROUND_TOUCH_RANGE)) && S.ready && !S.prints && (isnull(unp[S]) || unp[S] > away))
					unp[S] = away
				continue
			if (away > GROUND_LOAD_RANGE)
				continue
			away = max(away, floor_distance)
			if (isnull(missing[key]) || missing[key] > away)
				missing[key] = away

// ---------------------------------------------------------------- the round of work

/// Loads what visitors need, nearest first and warm ground before cold; with nothing to load, unloads or writes down one square.
/datum/streamed_ground/proc/work()
	if (busy)
		return
	busy = TRUE
	try
		follow_daylight()
		check_va_pressure()
		sidecar_maybe_compact()
		if (homes_retry_at && world.time > homes_retry_at)
			write_homes()
		var/until = world.time + 1 SECOND
		var/round = 0
		var/list/missing = null
		var/list/missing_heats = null
		var/wanted_at_t = -1
		var/give_up_skip_until = 0
		do
			var/now = world.time
			if (!missing || now - wanted_at_t >= 5)
				missing = wanted()
				missing_heats = null
				wanted_at_t = now
			if (unprinted.len)
				note_unprinted()
			// Ground is given up between loads too, or people on the move would only ever add to it.
			var/tight = memory_tight()
			if (!missing.len || !(++round % (tight ? 1 : 3)))
				if (tight || world.time >= give_up_skip_until)
					if (world.tick_usage > GROUND_TICK_SHARE)
						pause(null)
					if (!give_up_one() && !tight)
						give_up_skip_until = world.time + 5
			if (!missing.len)
				if (world.time > wanted_at_t)
					missing = wanted()
					missing_heats = null
					wanted_at_t = world.time
					if (!missing.len)
						break
				else
					break
			var/best = null
			var/best_score
			// If any missing square is within GROUND_URGENT_RANGE, no non-urgent square can outscore it via heat.
			var/min_raw = 999999
			for (var/key in missing)
				var/d = missing[key]
				if (d < min_raw)
					min_raw = d
					if (d <= GROUND_URGENT_RANGE)
						best = key
						best_score = d
			if (min_raw > GROUND_URGENT_RANGE)
				if (!missing_heats && sidecar_open && outbreak_shim_has_batch && !heat.len && missing.len > 1)
					var/list/coords = list()
					var/list/batch_keys = list()
					for (var/key in missing)
						var/comma = findtext(key, ",")
						if (comma)
							batch_keys += key
							coords += text2num(copytext(key, 1, comma))
							coords += text2num(copytext(key, comma + 1))
					if (coords.len)
						var/list/bh = sidecar_heat_batch(coords)
						if (islist(bh) && bh.len == batch_keys.len)
							missing_heats = list()
							for (var/i in 1 to batch_keys.len)
								missing_heats[batch_keys[i]] = bh[i] / 1000
				if (missing_heats)
					for (var/key in missing)
						var/score = missing[key]
						var/w = missing_heats[key] || 0
						if (w > 0)
							score -= (score - GROUND_URGENT_RANGE) / 2 * min(1, w / GROUND_HEAT_WARM)
						if (isnull(best) || score < best_score)
							best = key
							best_score = score
				else
					for (var/key in missing)
						var/score = missing[key]
						score -= (score - GROUND_URGENT_RANGE) / 2 * min(1, heat_of(key) / GROUND_HEAT_WARM)
						if (isnull(best) || score < best_score)
							best = key
							best_score = score
			var/best_dist = missing[best]
			missing -= best
			if (best_dist > GROUND_HURRY_RANGE)
				pause(null)
			var/comma = findtext(best, ",")
			load_square(text2num(copytext(best, 1, comma)), text2num(copytext(best, comma + 1)), best_dist <= GROUND_HURRY_RANGE)
		while (world.time < until)
		if (use_bubble_atlas && atlas)
			atlas.maintain_virtual_bubbles()
		if (!missing || !missing.len)
			trim_spare_pools()
			shrink_grid(FALSE)
	catch (var/exception/E)
		log_game("Streamed ground: [E.name] ([E.file]:[E.line]).")
		world.log << "Streamed ground: [E.name] ([E.file]:[E.line])."
		// A square that was cut short is made again. Until then nothing walks onto it.
		for (var/key in squares)
			var/datum/ground_square/S = squares[key]
			if (!S.ready)
				S.clearing = TRUE
	busy = FALSE

/// Notes what stands on the squares people have come close to: those they are about to step on now, one more of the others each time.
/datum/streamed_ground/proc/note_unprinted()
	var/spared = FALSE
	var/done = 0
	for (var/datum/ground_square/S as anything in unprinted)
		var/near = unprinted[S] <= GROUND_TOUCH_RANGE / 3
		if (!near)
			if (spared)
				continue
			spared = TRUE
		if (done && world.tick_usage > GROUND_TICK_SHARE)
			pause(null)
		unprinted -= S
		if (S.ready && !S.prints)
			S.began = TICK_USAGE_REAL
			print_square(S, near)
			longest = max(longest, TICK_USAGE_REAL - S.began)
			done++

/// Unloads the coldest square nobody needs any more, or else writes down the one that has waited longest. Returns TRUE when it did work.
/datum/streamed_ground/proc/give_up_one()
	var/datum/ground_square/coldest = null
	var/coldest_heat
	var/datum/ground_square/oldest = null
	var/now = world.time
	var/tight = memory_tight()
	var/min_linger = tight ? 0 : GROUND_LINGER
	var/list/candidates = null
	for (var/key in squares)
		var/datum/ground_square/S = squares[key]
		if (!S.ready)
			continue
		// Skip heat RPCs completely for squares still within minimum linger (all active player squares).
		if (now - S.wanted_at > min_linger && !(S.held && now - S.checked_at < GROUND_LINGER))
			if (!candidates)
				candidates = list()
			candidates += S
		else if (now - S.checked_at > GROUND_CHECKPOINT && (!oldest || S.checked_at < oldest.checked_at))
			oldest = S
	if (candidates)
		var/list/batch_heats = null
		if (sidecar_open && outbreak_shim_has_batch && !heat.len && candidates.len > 1)
			var/list/coords = list()
			for (var/datum/ground_square/S as anything in candidates)
				coords += S.cx
				coords += S.cy
			batch_heats = sidecar_heat_batch(coords)
		for (var/i in 1 to candidates.len)
			var/datum/ground_square/S = candidates[i]
			var/warmth = islist(batch_heats) ? (batch_heats[i] / 1000) : heat_of("[S.cx],[S.cy]")
			var/need_linger = tight ? 0 : (GROUND_LINGER + (GROUND_LINGER_WARM - GROUND_LINGER) * min(1, warmth / GROUND_HEAT_WARM))
			if (now - S.wanted_at > need_linger)
				if (!coldest || warmth < coldest_heat)
					coldest = S
					coldest_heat = warmth
			else if (now - S.checked_at > GROUND_CHECKPOINT && (!oldest || S.checked_at < oldest.checked_at))
				oldest = S
	if (coldest)
		if (visitor_near_square(coldest, tight ? GROUND_LOAD_RANGE : GROUND_KEEP_RANGE))
			coldest.wanted_at = now
			return TRUE
		unload_square(coldest, TRUE)
		return TRUE
	else if (oldest)
		oldest.began = TICK_USAGE_REAL
		write_square(oldest)
		return TRUE
	return FALSE

/// Gives the tick back when the loader has had its share, unless square S is needed at once.
/datum/streamed_ground/proc/pause(datum/ground_square/S)
	if (S && S.hurry)
		return
	while (world.tick_usage > GROUND_TICK_SHARE)
		sleep(world.tick_lag)
		if (S && S.hurry)
			return

/// Makes the ground under and next to x, y stand now, whatever the loader was doing. Never sleeps.
/datum/streamed_ground/proc/require(x, y)
	for (var/near_x in list(max(1, x - GROUND_HURRY_RANGE), min(width, x + GROUND_HURRY_RANGE)))
		for (var/near_y in list(max(1, y - GROUND_HURRY_RANGE), min(height, y + GROUND_HURRY_RANGE)))
			var/cx = round((near_x - 1) / GROUND_SQUARE)
			var/cy = round((near_y - 1) / GROUND_SQUARE)
			var/datum/ground_square/S = squares["[cx],[cy]"]
			if (S?.ready)
				S.wanted_at = world.time
			else
				load_square(cx, cy, TRUE)

// ---------------------------------------------------------------- loading

/// Gives up the tick when the loader has had its share of it, counting only its own time in load_ms or unload_ms.
/datum/streamed_ground/proc/breathe(datum/ground_square/S)
	if (S.hurry || world.tick_usage <= GROUND_TICK_SHARE)
		return
	longest = max(longest, TICK_USAGE_REAL - S.began)
	S.spent += TICK_USAGE_REAL - S.began
	pause(S)
	S.began = TICK_USAGE_REAL

/// Loads square cx, cy, or what is left of it when it is being loaded already. With urgent set it does so within this tick.
/datum/streamed_ground/proc/load_square(cx, cy, urgent = FALSE)
	if (cx < 0 || cy < 0 || (cx + 1) * GROUND_SQUARE > width || (cy + 1) * GROUND_SQUARE > height)
		return
	var/key = "[cx],[cy]"
	var/datum/ground_square/S = squares[key]
	if (S?.ready)
		return
	var/pcx = cx
	var/pcy = cy
	if (use_bubble_atlas && atlas)
		var/datum/atlas_bubble/B = atlas.ensure_bubble_for_square(cx, cy, TRUE)
		if (!B)
			return
		pcx = cx + B.off_cx
		pcy = cy + B.off_cy
		if (S && !S.clearing)
			S.phys_cx = pcx
			S.phys_cy = pcy
	else
		ensure_grid((cx + 1) * GROUND_SQUARE, (cy + 1) * GROUND_SQUARE)
	if (!S || S.clearing)
		// Replaces a square that was being cleared: its rows are made again.
		S = new(cx, cy, pcx, pcy)
		// Whole numbers stay exact up to 16777216.
		last_mark = (last_mark + GROUND_SQUARE * GROUND_SQUARE) % (16000 * GROUND_SQUARE * GROUND_SQUARE)
		S.mark = last_mark
		S.checked_at = world.time
		S.saved = read_square(S)
		squares[key] = S
	S.hurry = urgent
	S.wanted_at = world.time
	S.began = TICK_USAGE_REAL
	if (!make_square(S))
		return
	S.ready = TRUE
	S.hurry = FALSE
	loads++
	if (urgent)
		urgent_loads++
	longest = max(longest, TICK_USAGE_REAL - S.began)
	load_ms += (S.spent + TICK_USAGE_REAL - S.began) * world.tick_lag

/// Puts in place what S still lacks. Returns FALSE when someone who could not wait (require()) finished it meanwhile.
/datum/streamed_ground/proc/make_square(datum/ground_square/S)
	var/wx0 = S.world_left()
	var/wy0 = S.world_bottom()
	var/rng = rand(1, 16777215)
	var/datum/ground_source/src_gen = source
	var/list/saved = S.saved
	var/has_saved = saved.len
	var/list/idx_keys = has_saved ? ground_index_keys() : null
	var/list/made = S.made
	var/mark_base = S.mark
	var/area/last_area = null
	while (S.rows < GROUND_SQUARE)
		// Re-read S.left() / S.bottom() each row in case an urgent load relocated S's bubble across a yield.
		var/x0 = S.left()
		var/y0 = S.bottom()
		var/x1 = x0 + GROUND_SQUARE - 1
		var/row_off = S.rows
		var/y = y0 + row_off
		var/wy = wy0 + row_off
		S.rows++
		src_gen.turn_to(S)
		// The same seed gives the same ground, whatever its things pick at random as they are made.
		rand_seed(ground_hash(seed, wx0, wy, 1))
		var/was_wall_bulk = wall_bulk_placement
		ground_placing = TRUE
		wall_bulk_placement = TRUE
		var/index = row_off * GROUND_SQUARE
		try
			for (var/turf/T as anything in block(x0, y, z, x1, y, z))
				index++
				var/wx = wx0 + (T.x - x0)
				var/list/record = has_saved ? saved[idx_keys[index]] : null
				var/early = 0
				var/path = record ? text2path(record["t"]) : null
				if (!path)
					path = src_gen.turf_path(wx, wy)
				// Something put here before its ground was is not the seed's doing: it counts as a change.
				if (T.contents.len && (locate(/atom/movable) in T)) // any storey
					early = tile_things(T)
				T = new path(T)
				if (istype(T, /turf/wall))
					S.has_walls = TRUE
				var/area/A = src_gen.area_at(wx, wy)
				if (T.loc != A)
					A.contents += T
				if (A != last_area)
					last_area = A
					if (!daylit[A])
						light_area(A)
				if (record)
					restore_turf(T, record)
				else
					src_gen.furnish(T)
				var/things = 0
				if (T.contents.len)
					for (var/atom/movable/AM as anything in T.contents) // any storey
						if (AM.loc != T)
							continue // a wide thing that stands on the next tile
						if (!ground_ignores(AM))
							things++
							AM.ground_mark = mark_base + index
						if (istype(AM, /obj/roof))
							S.has_roofs = TRUE
						else if (istype(AM, /obj/structure/table))
							S.has_tables = TRUE
						if (AM.light_sources)
							if (!S.lamps)
								S.lamps = list()
							S.lamps |= AM.light_sources
				if (things || early)
					S.things += things - early
					if (early)
						S.possibly_dirty = TRUE
					// With something there already the tile counts as changed.
					made[index] = early ? -1 : things
		catch (var/exception/E)
			wall_bulk_placement = was_wall_bulk
			ground_placing = FALSE
			rand_seed(rng)
			throw E
		wall_bulk_placement = was_wall_bulk
		ground_placing = FALSE
		rng = (rng * 13 + 7) % 16777213
		rand_seed(rng)
		breathe(S)
		if (S.ready)
			return FALSE
	finish_square_roofs(S)
	if (S.ready)
		return FALSE
	draw_walls(S)
	if (S.ready)
		return FALSE
	finish_square_tables(S)
	if (S.ready)
		return FALSE
	draw_floors(S)
	if (S.ready)
		return FALSE
	light_square(S)
	while (S.restored < S.saved.len)
		restore_things(S, text2num(S.saved[++S.restored]))
		breathe(S)
		if (S.ready)
			return FALSE
	while (S.cars_done < S.parked.len)
		restore_car(S, S.parked[++S.cars_done])
		breathe(S)
		if (S.ready)
			return FALSE
	return TRUE

/// Finishes roof border states and initial transparency for square S and its 1-tile rim in one pass.
/datum/streamed_ground/proc/finish_square_roofs(datum/ground_square/S)
	if (!S.has_roofs)
		return
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/x1 = x0 + GROUND_SQUARE - 1
	var/y1 = y0 + GROUND_SQUARE - 1
	for (var/turf/T as anything in block(max(1, x0 - 1), max(1, y0 - 1), z, min(world.maxx, x1 + 1), min(world.maxy, y1 + 1), z))
		if (!T.contents.len)
			continue
		var/obj/roof/R = locate(/obj/roof) in T
		if (!R)
			continue
		R.recalculate_borders(FALSE)
		if (T.x >= x0 && T.x <= x1 && T.y >= y0 && T.y <= y1)
			R.sync_initial_transparency()

/// Smooths wall junctions for square S and its 1-tile rim in one pass instead of twice per wall in New().
/datum/streamed_ground/proc/draw_walls(datum/ground_square/S)
	if (!S.has_walls)
		return
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/x1 = x0 + GROUND_SQUARE - 1
	var/y1 = y0 + GROUND_SQUARE - 1
	for (var/turf/wall/W in block(max(1, x0 - 1), max(1, y0 - 1), z, min(world.maxx, x1 + 1), min(world.maxy, y1 + 1), z))
		if (!istype(W, /turf/wall/rockwall))
			W.check_relatives(TRUE, FALSE)

/// Computes smoothed table icons for square S and its 1-tile rim in one synchronous pass (avoids per-table spawn(2) timers).
/datum/streamed_ground/proc/finish_square_tables(datum/ground_square/S)
	if (!S.has_tables)
		return
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/x1 = x0 + GROUND_SQUARE - 1
	var/y1 = y0 + GROUND_SQUARE - 1
	for (var/turf/T as anything in block(max(1, x0 - 1), max(1, y0 - 1), z, min(world.maxx, x1 + 1), min(world.maxy, y1 + 1), z))
		if (!T.contents.len)
			continue
		for (var/obj/structure/table/TB in T.contents) // any storey
			if (TB.loc == T && !TB.fixedsprite && !TB.flipped)
				TB.update_table_icon_now()

/// Spawns a zombie_city roof onto turf T, reusing a parked clean roof when available.
/datum/streamed_ground/proc/spawn_roof(path, turf/T)
	var/list/pool = spare_roofs[path]
	if (pool && pool.len)
		var/obj/roof/R = pool[pool.len]
		pool.len--
		if (R && !QDELETED(R))
			R.ground_unpark(T)
			return R
	return new path(T)

/// Spawns a live_tree onto turf T, reusing a parked clean tree when available.
/datum/streamed_ground/proc/spawn_live_tree(turf/T)
	if (spare_trees.len)
		var/obj/structure/wild/tree/live_tree/TR = spare_trees[spare_trees.len]
		spare_trees.len--
		if (TR && !QDELETED(TR))
			TR.ground_unpark(T)
			return TR
	return new /obj/structure/wild/tree/live_tree(T)

/// Makes the tile at x, y, number index of S, with its area and what the seed puts on it. A tile with a record gets its things later.
/datum/streamed_ground/proc/place_tile(datum/ground_square/S, x, y, index)
	var/turf/T = turf_at(x, y, FALSE)
	if (!T)
		return
	var/list/record = S.saved.len ? S.saved[ground_index_keys()[index]] : null
	var/early = 0
	var/path = record ? text2path(record["t"]) : null
	if (!path)
		path = source.turf_path(x, y)
	// Something put here before its ground was is not the seed's doing: it counts as a change.
	if (T.contents.len && (locate(/atom/movable) in T)) // any storey
		early = tile_things(T)
	T = new path(T)
	if (istype(T, /turf/wall))
		S.has_walls = TRUE
	var/area/A = source.area_at(x, y)
	if (T.loc != A)
		A.contents += T
	if (!daylit[A])
		light_area(A)
	if (record)
		restore_turf(T, record)
	else
		source.furnish(T)
	var/things = 0
	if (T.contents.len)
		for (var/atom/movable/AM as anything in T.contents) // any storey
			if (AM.loc != T)
				continue // a wide thing that stands on the next tile
			if (!ground_ignores(AM))
				things++
				AM.ground_mark = S.mark + index
			if (istype(AM, /obj/roof))
				S.has_roofs = TRUE
			else if (istype(AM, /obj/structure/table))
				S.has_tables = TRUE
			if (AM.light_sources)
				if (!S.lamps)
					S.lamps = list()
				S.lamps |= AM.light_sources
	if (things || early)
		S.things += things - early
		// With something there already the tile counts as changed.
		S.made[index] = early ? -1 : things

/// Lazy floor-type -> /decl/flooring cache for draw_floors() (avoids 48k effective_flooring/get_flooring_data calls).
var/global/list/ground_floor_type_decl = null
/// Lazy floor-type -> Rev 4 edge flags (0 = no decl, 1 = has decl no edges, 3 = has decl + TURF_HAS_EDGES).
var/global/list/ground_floor_edge_flags = null

/// Caches flooring decl and Rev 4 edge flags for floor turf F's type.
/proc/ground_cache_floor_type(turf/floor/F)
	if (!ground_floor_type_decl)
		ground_floor_type_decl = list()
	if (!ground_floor_edge_flags)
		ground_floor_edge_flags = list()
	var/kind = F.type
	var/decl/flooring/FL = ground_floor_type_decl[kind]
	if (isnull(FL))
		FL = F.initial_flooring ? get_flooring_data(F.initial_flooring) : FALSE
		ground_floor_type_decl[kind] = FL
		ground_floor_edge_flags[kind] = FL ? ((FL.flags & TURF_HAS_EDGES) ? 3 : 1) : 0
	return FL == FALSE ? null : FL

/// Draws the floors of S, and the rim around it, whose edges its ground now touches. Placing them did not.
/datum/streamed_ground/proc/draw_floors(datum/ground_square/S)
	if (!ground_floor_type_decl)
		ground_floor_type_decl = list()
	if (!ground_floor_edge_flags)
		ground_floor_edge_flags = list()
	// The kinds of the square's tiles and of two more on every side, row by row.
	var/across = GROUND_SQUARE + 4
	var/x0 = S.left() - 2
	var/y0 = S.bottom() - 2
	var/filler = world.turf
	var/in_bounds = (x0 >= 1 && y0 >= 1 && x0 + across - 1 <= world.maxx && y0 + across - 1 <= world.maxy)
	var/list/grid
	if (in_bounds)
		grid = block(x0, y0, z, x0 + across - 1, y0 + across - 1, z)
	else
		grid = new /list(across * across)
		var/idx = 0
		for (var/y = y0 to y0 + across - 1)
			for (var/x = x0 to x0 + across - 1)
				grid[++idx] = locate(x, y, z)
	if (outbreak_shim_has_v4)
		var/list/scan = outbreak_shim_scan_floor_edges(grid, across, filler, ground_floor_edge_flags)
		if (islist(scan))
			var/list/unknown = scan[3]
			if (length(unknown))
				for (var/turf/floor/UF as anything in unknown)
					if (istype(UF))
						ground_cache_floor_type(UF)
				var/list/rescan = outbreak_shim_scan_floor_edges(grid, across, filler, ground_floor_edge_flags)
				if (islist(rescan))
					scan = rescan
			var/list/updates = scan[1]
			var/list/overrides = scan[2]
			var/u_count = 0
			for (var/turf/floor/F as anything in updates)
				var/edge_rng = rand(1, 16777215)
				rand_seed(ground_hash(seed, world_x(F), world_y(F), 2))
				F.update_icon()
				rand_seed(edge_rng)
				if (!(++u_count % 64))
					breathe(S)
					if (S.ready)
						return
			for (var/turf/floor/OF as anything in overrides)
				OF.icon_state = OF.flooring_override
			return
	var/list/decl_cache = ground_floor_type_decl
	var/list/kinds = new /list(across * across)
	for (var/i = 1 to grid.len)
		var/turf/T = grid[i]
		kinds[i] = T ? T.type : filler
	for (var/y = 1 to across - 2)
		breathe(S)
		if (S.ready)
			return
		var/row_base = y * across + 1
		for (var/x = 1 to across - 2)
			var/at = row_base + x
			var/turf/floor/F = grid[at]
			if (!istype(F))
				continue
			var/kind = kinds[at]
			var/decl/flooring/FL = F.flooring
			if (!FL && !F.flooring_stripped)
				FL = decl_cache[kind]
				if (isnull(FL))
					FL = ground_cache_floor_type(F) || FALSE
				if (FL == FALSE)
					FL = null
			if (!FL)
				continue
			var/needs_draw = FL.type != F.initial_flooring || F.decals || F.weather_snow || !isnull(F.broken) || !isnull(F.burnt) || F.radiation > 15
			if (!needs_draw && (FL.flags & TURF_HAS_EDGES))
				// Unloaded filler around the square's perimeter is not a real floor border.
				var/k
				if (((k = kinds[at - 1]) != kind && k != filler) \
					|| ((k = kinds[at + 1]) != kind && k != filler) \
					|| ((k = kinds[at - across]) != kind && k != filler) \
					|| ((k = kinds[at + across]) != kind && k != filler) \
					|| ((k = kinds[at - across - 1]) != kind && k != filler) \
					|| ((k = kinds[at - across + 1]) != kind && k != filler) \
					|| ((k = kinds[at + across - 1]) != kind && k != filler) \
					|| ((k = kinds[at + across + 1]) != kind && k != filler))
					needs_draw = TRUE
			if (needs_draw)
				var/edge_rng = rand(1, 16777215)
				rand_seed(ground_hash(seed, world_x(F), world_y(F), 2))
				F.update_icon()
				rand_seed(edge_rng)
			else if (F.flooring_override && !F.set_update_icon)
				F.icon_state = F.flooring_override

// ---------------------------------------------------------------- unloading

/// Writes down square S and turns it into filler. Returns FALSE, with S.held set, when something on it must stay.
/datum/streamed_ground/proc/unload_square(datum/ground_square/S, check_visitors = FALSE)
	S.spent = 0
	S.began = TICK_USAGE_REAL
	if (check_visitors && visitor_near_square(S, memory_tight() ? GROUND_LOAD_RANGE : GROUND_KEEP_RANGE))
		S.wanted_at = world.time
		return FALSE
	if (!write_square(S, TRUE))
		return FALSE
	if (check_visitors && visitor_near_square(S, GROUND_LOAD_RANGE))
		S.wanted_at = world.time
		return FALSE
	// From here to the last thing gone nothing else runs, so nothing walks in or out unrecorded.
	S.clearing = TRUE
	S.ready = FALSE
	S.hurry = FALSE
	var/filler = world.turf
	var/x0 = S.left()
	var/y0 = S.bottom()
	ground_placing = TRUE
	for (var/obj/structure/vehicleparts/axis/A as anything in cars_on(S))
		take_car(A)
	for (var/turf/T as anything in block(x0, y0, z, x0 + GROUND_SQUARE - 1, y0 + GROUND_SQUARE - 1, z))
		if (!T.contents.len)
			continue
		for (var/atom/movable/AM as anything in T.contents) // any storey
			if (AM.loc != T || istype(AM, /atom/movable/lighting_overlay) || isobserver(AM) || (extra_visitors.len && (AM in extra_visitors)))
				continue
			var/atype = AM.type
			if ((atype == /obj/roof/wood/zombie_city || atype == /obj/roof/concrete/zombie_city) && !QDELETED(AM))
				var/obj/roof/R = AM
				if (R.health == initial(R.health) && !R.onfire && !R.contents.len && !R.overlays.len \
					&& !R.underlays.len && !R.vis_contents.len && !R.filters.len \
					&& R.color == initial(R.color) && R.alpha == initial(R.alpha) && R.name == initial(R.name) \
					&& !R.storey_fitting && !R.pulledby && !R.throwing && !R.light_sources)
					var/list/rpool = spare_roofs[atype]
					if (!rpool)
						rpool = list()
						spare_roofs[atype] = rpool
					if (rpool.len < scaled_pool_cap(160, 64, GROUND_SPARE_ROOFS))
						R.ground_park()
						rpool += R
						continue
			else if (atype == /obj/structure/wild/tree/live_tree && spare_trees.len < scaled_pool_cap(192, 64, GROUND_SPARE_TREES) && !QDELETED(AM))
				var/obj/structure/wild/tree/live_tree/TR = AM
				if (TR.health == initial(TR.health) && TR.leaves == initial(TR.leaves) && TR.branches == initial(TR.branches) \
					&& TR.seedtimer == 1 && !TR.radiation && !TR.stored_unit \
					&& !TR.contents.len && !TR.overlays.len && !TR.underlays.len && !TR.filters.len \
					&& TR.vis_contents.len <= (TR.sun_shadow_overlay ? 1 : 0) \
					&& TR.color == initial(TR.color) && TR.alpha == initial(TR.alpha) && TR.dir == initial(TR.dir) \
					&& TR.opacity == initial(TR.opacity) && TR.density == initial(TR.density) \
					&& TR.name == initial(TR.name) && TR.desc == initial(TR.desc) \
					&& !TR.storey_fitting && !TR.pulledby && !TR.throwing && !TR.light_sources)
					TR.ground_park()
					spare_trees += TR
					continue
			AM.loc = null
			if (ismob(AM))
				qdel(AM)
			else
				leavings += AM
		if (storey_roof_shadows?[T])
			storey_shadow_refresh(T)
	ground_placing = FALSE
	sweep(S)
	var/has_wall_sun = !!wall_sun
	var/x1 = x0 + GROUND_SQUARE - 1
	var/skey = "[S.cx],[S.cy]"
	for (var/y = y0 to y0 + GROUND_SQUARE - 1)
		if (squares[skey] != S)
			return FALSE // needed again: load_square has taken over
		var/was_wall_bulk = wall_bulk_placement
		ground_placing = TRUE
		wall_bulk_placement = TRUE
		for (var/turf/T as anything in block(x0, y, z, x1, y, z))
			if (has_wall_sun)
				wall_sun.forget_turf(T)
			if (T.lighting_overlay || T.affecting_lights || T.corner_ne || T.corner_se || T.corner_sw || T.corner_nw)
				strip_lighting(T)
			if (T.overlays.len)
				T.overlays.Cut()
			if (T.loc != filler_area)
				filler_area.contents += T
			new filler(T)
		wall_bulk_placement = was_wall_bulk
		ground_placing = FALSE
		breathe(S)
	if (squares[skey] != S)
		return FALSE
	squares -= skey
	if (use_bubble_atlas && atlas)
		atlas.unpin_square(S.cx, S.cy)
	S.prints = null
	S.c_prints = null
	S.saved = null
	unloads++
	longest = max(longest, TICK_USAGE_REAL - S.began)
	unload_ms += (S.spent + TICK_USAGE_REAL - S.began) * world.tick_lag
	return TRUE

/// Deletes what S left behind, a little at a time: a street of houses holds thousands of things.
/datum/streamed_ground/proc/sweep(datum/ground_square/S)
	while (leavings.len)
		var/atom/movable/AM = leavings[leavings.len]
		leavings.len--
		ground_placing = TRUE
		qdel(AM)
		ground_placing = FALSE
		breathe(S)

// ---------------------------------------------------------------- status

/// One line on what is loaded and what the work has cost.
/datum/streamed_ground/proc/status()
	var/held = 0
	for (var/key in squares)
		var/datum/ground_square/S = squares[key]
		if (S.held)
			held++
	var/binfo = (use_bubble_atlas && atlas) ? ", [atlas.bubble_count()] bubbles ([atlas.recenters] recenters, [atlas.expansions] expands, [atlas.compactions] compacts, [atlas.merges] merges)" : ""
	return "[squares.len] squares loaded ([held] held)[binfo], [loads] loads ([urgent_loads] urgent, [loads ? round(load_ms / loads, 0.1) : 0] ms each), [unloads] unloads ([unloads ? round(unload_ms / unloads, 0.1) : 0] ms each), [written] files written, at most [round(longest * world.tick_lag)] ms in one go"

// ---------------------------------------------------------------- sparse bubble relocation

/// Returns FALSE while any square inside bubble B is mid-build or mid-clear so relocation waits for a clean boundary.
/datum/streamed_ground/proc/can_relocate_bubble(datum/atlas_bubble/B)
	if (!B || !length(B.squares))
		return TRUE
	for (var/key in B.squares)
		var/datum/ground_square/S = squares[key]
		if (S && (!S.ready || S.clearing))
			return FALSE
	return TRUE

/// Moves one resident square (cx, cy) from physical (old_px0, old_py0) to empty filler (new_px0, new_py0) without disk I/O.
/datum/streamed_ground/proc/relocate_square_phys(cx, cy, old_px0, old_py0, new_px0, new_py0, sq_size)
	if (old_px0 == new_px0 && old_py0 == new_py0)
		return
	var/datum/ground_square/S = squares["[cx],[cy]"]
	if (S)
		S.phys_cx = round((new_px0 - 1) / sq_size)
		S.phys_cy = round((new_py0 - 1) / sq_size)
	var/filler = world.turf
	var/has_wall_sun = !!wall_sun
	var/was_placing = ground_placing
	var/was_wall_bulk = wall_bulk_placement
	ground_placing = TRUE
	wall_bulk_placement = TRUE
	var/list/lamps = null
	try
		for (var/dy in 0 to sq_size - 1)
			var/list/src_row = block(old_px0, old_py0 + dy, z, old_px0 + sq_size - 1, old_py0 + dy, z)
			var/list/dst_row = block(new_px0, new_py0 + dy, z, new_px0 + sq_size - 1, new_py0 + dy, z)
			for (var/dx in 1 to sq_size)
				var/turf/src_T = src_row[dx]
				var/turf/dst_T = dst_row[dx]
				if (!src_T || !dst_T || src_T == dst_T)
					continue
				if (src_T.snowfall_ground_index)
					src_T.snowfall_ground_unregister()
				if (has_wall_sun)
					wall_sun.forget_turf(src_T)
				if (storey_roof_shadows?[src_T])
					storey_roof_shadows -= src_T
				if (src_T.lighting_overlay || src_T.affecting_lights || src_T.corner_ne || src_T.corner_se || src_T.corner_sw || src_T.corner_nw)
					strip_lighting(src_T)
				if (dst_T.lighting_overlay || dst_T.affecting_lights || dst_T.corner_ne || dst_T.corner_se || dst_T.corner_sw || dst_T.corner_nw)
					strip_lighting(dst_T)
				var/area/src_A = src_T.loc
				var/src_type = src_T.type
				var/was_floor = istype(src_T, /turf/floor)
				var/decl/flooring/src_fl = null
				var/src_stripped = FALSE
				var/src_snow = src_T.weather_snow
				var/list/src_changes = ground_turf_changes(src_T, was_floor ? ground_turf_has_flooring(src_T) : FALSE)
				if (was_floor)
					var/turf/floor/SF = src_T
					src_fl = SF.flooring
					src_stripped = SF.flooring_stripped
				dst_T = new src_type(dst_T)
				if (src_A && dst_T.loc != src_A)
					src_A.contents += dst_T
				if (was_floor && istype(dst_T, /turf/floor))
					var/turf/floor/DF = dst_T
					DF.flooring = src_fl
					DF.flooring_stripped = src_stripped
					if (src_stripped && DF.initial_flooring && DF.icon != DF.base_icon)
						DF.icon = DF.base_icon
				if (src_changes)
					for (var/vkey in src_changes)
						dst_T.vars[vkey] = src_changes[vkey]
				if (src_snow > 0)
					dst_T.weather_snow = src_snow
					dst_T.snowfall_ground_icon()
				if (src_T.overlays.len)
					dst_T.overlays = src_T.overlays.Copy()
				else if (istype(dst_T, /turf/floor))
					var/turf/floor/DF2 = dst_T
					if (DF2.flooring_override && !DF2.set_update_icon)
						DF2.icon_state = DF2.flooring_override
				// Move all movables anchored at src_T directly via .loc = dst_T (no Enter/Exited side effects).
				if (src_T.contents.len)
					for (var/atom/movable/AM as anything in src_T.contents.Copy())
						if (AM.loc != src_T)
							continue
						if (istype(AM, /atom/movable/lighting_overlay))
							continue
						AM.loc = dst_T
						if (AM.light_sources)
							if (!lamps)
								lamps = list()
							lamps |= AM.light_sources
				if (src_T.overlays.len)
					src_T.overlays.Cut()
				if (src_T.loc != filler_area)
					filler_area.contents += src_T
				new filler(src_T)
	catch (var/exception/E)
		wall_bulk_placement = was_wall_bulk
		ground_placing = was_placing
		throw E
	wall_bulk_placement = was_wall_bulk
	ground_placing = was_placing
	if (S)
		if (lamps)
			S.lamps = lamps
		if (S.has_walls)
			draw_walls(S)
		if (S.has_roofs)
			finish_square_roofs(S)
		light_square(S)

/// Updates cached physical coordinates (test turf visitors, walker goals, helicopter, and client 2.5D views) after bubble B shifts by (dx_tiles, dy_tiles).
/datum/streamed_ground/proc/on_bubble_shifted(datum/atlas_bubble/B, dx_tiles, dy_tiles, old_x1, old_y1, old_x2, old_y2)
	if (!dx_tiles && !dy_tiles)
		return
	var/new_x1 = old_x1 + dx_tiles
	var/new_y1 = old_y1 + dy_tiles
	var/new_x2 = old_x2 + dx_tiles
	var/new_y2 = old_y2 + dy_tiles
	if (extra_visitors.len)
		for (var/i in 1 to extra_visitors.len)
			var/V = extra_visitors[i]
			if (isturf(V))
				var/turf/VT = V
				if (VT.z == z && VT.x >= old_x1 && VT.x <= old_x2 && VT.y >= old_y1 && VT.y <= old_y2)
					var/turf/NT = locate(VT.x + dx_tiles, VT.y + dy_tiles, z)
					if (NT)
						extra_visitors[i] = NT
						if (last_seen[VT])
							last_seen[NT] = last_seen[VT]
							last_seen -= VT
	var/datum/outbreak/OB = outbreak()
	if (OB)
		if (OB.dead && length(OB.dead.walkers))
			for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in OB.dead.walkers)
				if (QDELETED(Z) || Z.z != z)
					continue
				if (Z.x >= new_x1 && Z.x <= new_x2 && Z.y >= new_y1 && Z.y <= new_y2 && Z.goal_until > world.time)
					Z.goal_x += dx_tiles
					Z.goal_y += dy_tiles
		if (length(OB.ringing))
			for (var/list/alarm in OB.ringing)
				var/turf/AT = alarm[1]
				if (isturf(AT) && AT.z == z && AT.x >= old_x1 && AT.x <= old_x2 && AT.y >= old_y1 && AT.y <= old_y2)
					var/turf/NAT = locate(AT.x + dx_tiles, AT.y + dy_tiles, z)
					if (NAT)
						alarm[1] = NAT
		if (OB.copter && !QDELETED(OB.copter) && OB.copter.z == z)
			var/obj/effect/outbreak_copter/CP = OB.copter
			if (CP.x >= old_x1 && CP.x <= old_x2 && CP.y >= old_y1 && CP.y <= old_y2)
				var/turf/CT = locate(CP.x + dx_tiles, CP.y + dy_tiles, z)
				if (CT)
					CP.loc = CT
					if (CP.shadow)
						CP.shadow.loc = CT
					CP.true_x += dx_tiles
					CP.true_y += dy_tiles
					CP.slide = null
	for (var/client/C as anything in clients)
		var/turf/CT = C.eye ? get_turf(C.eye) : (C.mob ? get_turf(C.mob) : null)
		if (CT && CT.z == z)
			if (C.free_view)
				C.free_view.centre = null
				C.free_view.looked_from = null
				C.free_view.tiles_cached_centre = null
			C.los_dirty = TRUE

/// Loads and unloads streamed ground around the players. Idle on every other map.
/process/streamed_ground/setup()
	name = "streamed ground"
	schedule_interval = 2
	start_delay = 1 SECONDS
	priority = PROCESS_PRIORITY_HIGH
	fires_at_gamestates = list(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP, GAME_STATE_PLAYING, GAME_STATE_FINISHED)

/process/streamed_ground/fire()
	streamed_ground?.work()
