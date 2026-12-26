// Native probe and before/after benchmark for fastAstar vs cirrAstar and
// human_mob_list vs world scans on a 128x128 turf world.
/world
	hub = ""
	visibility = 0
	maxx = 128
	maxy = 128
	maxz = 2
	fps = 10
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

var/list/fast_astar_log = list()

/proc/fast_astar_assert(ok, label)
	fast_astar_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/fast_astar_path_cost(list/path)
	if (!path || path.len < 2)
		return 0
	var/cost = 0
	for (var/i = 2 to path.len)
		var/turf/a = path[i - 1]
		var/turf/b = path[i]
		var/terrain = 1 + (b.move_delay ? b.move_delay / 10 : 0)
		var/step_scale = (a.x == b.x || a.y == b.y) ? 1 : 1.414
		cost += step_scale * terrain
	return cost

/proc/fast_astar_verify_path(list/path, turf/start, turf/goal, min_dist)
	if (!path || !path.len)
		return FALSE
	if (path[1] != start)
		return FALSE
	var/turf/end = path[path.len]
	if (get_dist(end, goal) > min_dist)
		return FALSE
	for (var/i = 2 to path.len)
		var/turf/a = path[i - 1]
		var/turf/b = path[i]
		if (!checkTurfPassable(b))
			return FALSE
		if (abs(a.x - b.x) > 1 || abs(a.y - b.y) > 1 || a.z != b.z)
			return FALSE
		if (a.x != b.x && a.y != b.y)
			var/turf/c1 = locate(a.x, b.y, a.z)
			var/turf/c2 = locate(b.x, a.y, a.z)
			if (!checkTurfPassable(c1) || !checkTurfPassable(c2))
				return FALSE
	return TRUE

/proc/fast_astar_set_wall(x, y, z, dense)
	var/turf/T = locate(x, y, z)
	if (T)
		T.density = dense

/proc/fast_astar_clear_rect(x1, y1, x2, y2, z)
	for (var/x = x1 to x2)
		for (var/y = y1 to y2)
			var/turf/T = locate(x, y, z)
			if (T)
				T.density = FALSE

/proc/fast_astar_build_maze(z)
	// Build a deterministic 40x40 concave wall obstacle solvable within maxtraverse=500.
	fast_astar_clear_rect(1, 1, 45, 45, z)
	for (var/y = 10 to 30)
		fast_astar_set_wall(20, y, z, TRUE)
	for (var/x = 16 to 20)
		fast_astar_set_wall(x, 10, z, TRUE)
		fast_astar_set_wall(x, 30, z, TRUE)

/proc/fast_astar_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new

	// 1. Open grid 40x40
	fast_astar_clear_rect(1, 1, 45, 45, 1)
	var/turf/open_start = locate(2, 2, 1)
	var/turf/open_goal = locate(39, 39, 1)
	var/list/p_cirr_open = cirrAstar(open_start, open_goal, 1, 500)
	var/list/p_fast_open = fastAstar(open_start, open_goal, 1, 500)
	fast_astar_assert(fast_astar_verify_path(p_cirr_open, open_start, open_goal, 1), "cirr_open_valid")
	fast_astar_assert(fast_astar_verify_path(p_fast_open, open_start, open_goal, 1), "fast_open_valid")
	fast_astar_assert(fast_astar_path_cost(p_fast_open) <= fast_astar_path_cost(p_cirr_open) + 0.01, "fast_open_cost_parity")

	// 2. Diagonal corner-cutting prevention
	fast_astar_set_wall(10, 11, 1, TRUE)
	fast_astar_set_wall(11, 10, 1, TRUE)
	var/list/p_pinch_fast = fastAstar(locate(10, 10, 1), locate(11, 11, 1), 0, 50)
	var/list/p_pinch_cirr = cirrAstar(locate(10, 10, 1), locate(11, 11, 1), 0, 50)
	fast_astar_assert(p_pinch_fast.len > 2 && fast_astar_verify_path(p_pinch_fast, locate(10, 10, 1), locate(11, 11, 1), 0), "corner_cut_detour_fast")
	fast_astar_assert(p_pinch_cirr.len > 2 && fast_astar_verify_path(p_pinch_cirr, locate(10, 10, 1), locate(11, 11, 1), 0), "corner_cut_detour_cirr")
	fast_astar_set_wall(12, 11, 1, TRUE)
	fast_astar_set_wall(11, 12, 1, TRUE)
	var/list/p_diag_fast = fastAstar(locate(10, 10, 1), locate(11, 11, 1), 0, 50)
	var/list/p_diag_cirr = cirrAstar(locate(10, 10, 1), locate(11, 11, 1), 0, 50)
	fast_astar_assert(p_diag_fast.len == 0 && p_diag_cirr.len == 0, "corner_cut_blocked")
	fast_astar_clear_rect(9, 9, 13, 13, 1)

	// 3. Unreachable enclosed box
	for (var/x = 5 to 9)
		fast_astar_set_wall(x, 5, 1, TRUE)
		fast_astar_set_wall(x, 9, 1, TRUE)
	for (var/y = 5 to 9)
		fast_astar_set_wall(5, y, 1, TRUE)
		fast_astar_set_wall(9, y, 1, TRUE)
	var/list/p_unreach = fastAstar(locate(2, 2, 1), locate(7, 7, 1), 0, 200)
	fast_astar_assert(p_unreach.len == 0, "unreachable_returns_empty")
	fast_astar_clear_rect(5, 5, 9, 9, 1)

	// 4. Cross-z fast exit
	var/list/p_crossz = fastAstar(locate(2, 2, 1), locate(2, 2, 2), 1, 50)
	fast_astar_assert(p_crossz.len == 0, "cross_z_fast_exit")

	// 5. min_dist and maxtraverse checks
	var/list/p_mindist = fastAstar(locate(5, 5, 1), locate(8, 7, 1), 3, 50)
	fast_astar_assert(p_mindist.len == 1 && p_mindist[1] == locate(5, 5, 1), "min_dist_start_hit")
	var/list/p_maxtrav = fastAstar(locate(2, 2, 1), locate(40, 40, 1), 1, 5)
	fast_astar_assert(p_maxtrav.len == 0, "maxtraverse_stops")

	// 6. Obstacle maze correctness & cost parity
	fast_astar_build_maze(1)
	var/turf/maze_start = locate(2, 20, 1)
	var/turf/maze_goal = locate(38, 20, 1)
	var/list/p_cirr_maze = cirrAstar(maze_start, maze_goal, 1, 500)
	var/list/p_fast_maze = fastAstar(maze_start, maze_goal, 1, 500)
	fast_astar_assert(fast_astar_verify_path(p_cirr_maze, maze_start, maze_goal, 1), "cirr_maze_valid_len_[p_cirr_maze.len]")
	fast_astar_assert(fast_astar_verify_path(p_fast_maze, maze_start, maze_goal, 1), "fast_maze_valid_len_[p_fast_maze.len]")
	fast_astar_assert(fast_astar_path_cost(p_fast_maze) <= fast_astar_path_cost(p_cirr_maze) + 0.01, "fast_maze_cost_parity")

	// 7. human_mob_list vs in world parity (with non-human mobs & objs on map)
	var/list/spawned_humans = list()
	for (var/i = 1 to 20)
		var/mob/living/human/H = new(locate(50 + i, 50, 1))
		spawned_humans += H
	for (var/i = 1 to 200)
		new /mob/living/simple_animal(locate(50 + (i % 40), 55 + round(i / 40), 1))
	for (var/i = 1 to 500)
		new /obj(locate(50 + (i % 50), 65 + round(i / 50), 1))
	var/world_count = 0
	for (var/mob/living/human/W in world)
		if (W && !QDELETED(W) && ishuman(W))
			world_count++
	var/list_count = 0
	for (var/mob/living/human/L in human_mob_list)
		if (L && !QDELETED(L) && ishuman(L))
			list_count++
	fast_astar_assert(world_count == 20 && list_count == 20, "human_mob_list_parity")

	// 8. Reproducible Before/After Benchmarks (fps = 10 => 1 tick_usage = 1.0 ms)
	var/open_iters = 50
	var/maze_iters = 25
	var/scan_iters = 500

	// Open-field 40x40 benchmark
	fast_astar_clear_rect(1, 1, 45, 45, 1)
	sleep(1)
	var/t0_tod = world.timeofday
	var/t0_tu = world.tick_usage
	for (var/i = 1 to open_iters)
		cirrAstar(open_start, open_goal, 1, 500)
	var/cirr_open_tu = world.tick_usage - t0_tu
	var/cirr_open_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/i = 1 to open_iters)
		fastAstar(open_start, open_goal, 1, 500)
	var/fast_open_tu = world.tick_usage - t0_tu
	var/fast_open_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	// Obstacle-maze 40x40 benchmark
	fast_astar_build_maze(1)
	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/i = 1 to maze_iters)
		cirrAstar(maze_start, maze_goal, 1, 500)
	var/cirr_maze_tu = world.tick_usage - t0_tu
	var/cirr_maze_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/i = 1 to maze_iters)
		fastAstar(maze_start, maze_goal, 1, 500)
	var/fast_maze_tu = world.tick_usage - t0_tu
	var/fast_maze_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	// 128x128x2 world human scan vs human_mob_list benchmark
	var/dummy_sum = 0
	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/i = 1 to scan_iters)
		for (var/mob/living/human/W in world)
			if (W && !QDELETED(W) && ishuman(W))
				dummy_sum++
	var/world_scan_tu = world.tick_usage - t0_tu
	var/world_scan_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/i = 1 to scan_iters)
		for (var/mob/living/human/L in human_mob_list)
			if (L && !QDELETED(L) && ishuman(L))
				dummy_sum++
	var/list_scan_tu = world.tick_usage - t0_tu
	var/list_scan_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	fast_astar_assert(dummy_sum == 20 * scan_iters * 2, "scan_sum_sanity")

	var/list/bench = list(
		"fps" = world.fps,
		"tick_lag_ds" = world.tick_lag,
		"open_iters" = open_iters,
		"cirr_open_tick_usage" = cirr_open_tu,
		"fast_open_tick_usage" = fast_open_tu,
		"cirr_open_tod_ms" = cirr_open_tod_ms,
		"fast_open_tod_ms" = fast_open_tod_ms,
		"maze_iters" = maze_iters,
		"cirr_maze_tick_usage" = cirr_maze_tu,
		"fast_maze_tick_usage" = fast_maze_tu,
		"cirr_maze_tod_ms" = cirr_maze_tod_ms,
		"fast_maze_tod_ms" = fast_maze_tod_ms,
		"scan_iters" = scan_iters,
		"world_scan_tick_usage" = world_scan_tu,
		"list_scan_tick_usage" = list_scan_tu,
		"world_scan_tod_ms" = world_scan_tod_ms,
		"list_scan_tod_ms" = list_scan_tod_ms
	)
	text2file(json_encode(bench), "bench.json")

/world/New()
	OpenPort("none")
	var/error = null
	try
		fast_astar_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = fast_astar_log.len, "log" = fast_astar_log, "error" = error)), "receipt.json")
	del(world)
