// Native probe for diagonal water joins (water_diagonal_joins in code/game/turfs/floor_icon.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/river_flow/diagonal_join_probe.dm
// With CIV13_PROBE_RENDER_DIR set it also writes before/after PNGs of the river.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 7
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/diagonal_join_probe/New()
	return
var/dj_failures = 0
var/dj_runtime_error = FALSE
var/dj_joins_off = FALSE
/proc/dj_check(condition, label)
	if (!condition)
		dj_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	dj_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/diagonal_join_probe
		dj_checks()
	catch(var/exception/e)
		dj_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = dj_failures, "runtime_error" = dj_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Lets the probe draw the "before" picture with the joins switched off.
/turf/floor/water_diagonal_joins()
	if (dj_joins_off)
		return
	..()

/proc/dj_redraw()
	for (var/turf/floor/F in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		F.update_icon()

/proc/dj_checks()
	// A river that runs only diagonally, a straight bit, and a deep tile pinched to shallow.
	for (var/xy in list("1,1", "2,2", "3,3", "4,4", "5,5", "6,5", "7,6"))
		var/list/p = splittext(xy, ",")
		new /turf/floor/beach/water(locate(text2num(p[1]), text2num(p[2]), 1))
	new /turf/floor/beach/water/deep(locate(8, 7, 1))
	dj_joins_off = TRUE
	dj_redraw()
	var/list/before = list()
	for (var/turf/floor/F in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		before[F] = F.overlays.len
	vc_render_block(1, 1, 9, 7, 1, "diagonal-river-before")
	dj_joins_off = FALSE
	dj_redraw()
	vc_render_block(1, 1, 9, 7, 1, "diagonal-river-after")

	var/turf/floor/A = locate(2, 2, 1)
	var/turf/floor/B = locate(3, 3, 1)
	var/turf/floor/E = locate(3, 2, 1)
	var/turf/floor/N = locate(2, 3, 1)
	dj_check(A.overlays.len == before[A] + 2, "a water tile pinched on two corners gets two joins ([before[A]] -> [A.overlays.len])")
	dj_check(B.overlays.len == before[B] + 2, "the next water tile gets its two joins ([before[B]] -> [B.overlays.len])")
	dj_check(E.overlays.len == before[E] + 1, "the bank east of the pinch gets a water tip ([before[E]] -> [E.overlays.len])")
	dj_check(N.overlays.len == before[N] + 1, "the bank north of the pinch gets a water tip ([before[N]] -> [N.overlays.len])")
	var/turf/floor/S5 = locate(5, 5, 1)
	var/turf/floor/S6 = locate(6, 5, 1)
	dj_check(S5.overlays.len == before[S5] + 1, "a tile joined straight on one side only joins its diagonal ([before[S5]] -> [S5.overlays.len])")
	dj_check(S6.overlays.len == before[S6] + 1, "the straight neighbour joins its own diagonal ([before[S6]] -> [S6.overlays.len])")
	var/turf/floor/G = locate(6, 4, 1)
	dj_check(G.overlays.len == before[G], "ground beside a straight run gets no tip ([before[G]] -> [G.overlays.len])")
	var/turf/floor/D7 = locate(7, 6, 1)
	var/turf/floor/D8 = locate(8, 7, 1)
	dj_check(D7.overlays.len == before[D7] + 2 && D8.overlays.len == before[D8] + 1, "shallow and deep water join across a corner ([D7.overlays.len - before[D7]], [D8.overlays.len - before[D8]])")
	var/turf/floor/T87 = locate(8, 6, 1)
	var/turf/floor/T77 = locate(7, 7, 1)
	dj_check(T87.overlays.len == before[T87] + 1 && T77.overlays.len == before[T77] + 1, "both banks of a shallow/deep pinch get a tip")

	// The joined water keeps the water's animation frames.
	var/icon/cut = icon(A.icon, A.icon_state)
	cut.Blend(icon('icons/turf/water_diagonal_join.dmi', "join_ne"), ICON_MULTIPLY)
	dj_check(length(icon_states(cut)) == 1, "the cut water is a single state")
	var/icon/last = icon(cut, "", SOUTH, 12)
	dj_check(last && last.Width() == 32, "the cut water keeps its 12th animation frame")

	// Filling the pinch with ground clears the joins and tips again.
	new /turf/floor/grass(locate(3, 3, 1))
	dj_redraw()
	dj_check(A.overlays.len == before[A] + 1, "removing a diagonal water tile drops its join ([before[A]] -> [A.overlays.len])")
	dj_check(E.overlays.len == before[E], "and the bank's tip ([before[E]] -> [E.overlays.len])")
	dj_check(!dj_runtime_error, "no runtime errors")

#include "../visible_connections/render.dm"
