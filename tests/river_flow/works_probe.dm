// Native probe for low-water fords (flood_fords.dm) and for culverts and flood
// walls (flood_works.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/river_flow/works_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 6
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/flood_works_probe/New()
	return
var/works_failures = 0
var/works_runtime_error = FALSE
/proc/works_check(condition, label)
	if (!condition)
		works_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	works_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/flood_works_probe
		works_checks()
	catch(var/exception/e)
		works_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = works_failures, "runtime_error" = works_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// A river three tiles wide down the east (x 8-10); a basin (x 3-5, y 3-4) at
// level 1 inside a rim at level 3; ground at 1 elsewhere.
/proc/works_flood_text()
	var/list/lines = list("civ13-river-flood 2", "size 10 6", "z 1", "reaches 1", "r 1 0 9 3 60 60 18")
	for (var/r in 1 to 6)
		lines += "01010101010101010101"
	lines += list("1111111...", "1333331...", "1333331...", "1333331...", "1333331...", "1111111...")
	lines += list("hollows 1", "h 1 3 1 4 4 6 30 6,0,0,0", "hollow_rows 2")
	lines += list("3 00000101010000000000", "4 00000101010000000000")
	return jointext(lines, "\n")

/proc/works_checks()
	map.persistence = TRUE
	var/datum/terrain_heights/H = new
	H.maxx = 10
	H.maxy = 6
	H.rows_by_z["1"] = list("1111111000", "1333331000", "1311131000", "1311131000", "1333331000", "1111111000")
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = H
	var/datum/river_flood/F = river_flood_parse(works_flood_text(), 10, 6, 1)
	works_check(!F.error && F.hollow_count == 1, "the probe flood file parses ([F.error])")
	map.river_flood_cache = F
	map.river_flood_loaded = TRUE
	map.river_flood_state = list()
	F.published = map.river_flood_state
	for (var/y in 1 to 6)
		for (var/x in 8 to 10)
			var/turf/W = locate(x, y, 1)
			W.ChangeTurf(/turf/floor/beach/water/deep)
	ford_checks(F)
	culvert_checks(F)
	wall_checks(F)

/proc/ford_checks(datum/river_flood/F)
	var/turf/floor/beach/water/deep/edge = locate(8, 3, 1)
	var/turf/floor/beach/water/deep/middle = locate(9, 3, 1)
	var/turf/floor/beach/water/deep/far = locate(10, 3, 1)
	works_check(edge.ford_bank_distance() == 1 && middle.ford_bank_distance() == 2 && far.ford_bank_distance() == 3, "distance from the bank ([edge.ford_bank], [middle.ford_bank], [far.ford_bank])")
	var/mean = F.upstream[1] * 0.04
	F.flow[1] = mean
	F.stages_changed()
	works_check(!F.fords_open && !river_ford_at(edge), "an ordinary river has no fords")
	var/mob/M = new /mob(locate(1, 1, 1))
	works_check(!edge.CanPass(M, edge), "nobody wades deep water at an ordinary level")
	F.flow[1] = mean * 0.4
	F.stages_changed()
	works_check(F.fords_open && F.ford_width[1] == 1 && river_ford_at(edge) && !river_ford_at(middle), "a dry spell opens the water beside the bank")
	works_check(edge.CanPass(M, edge) && !middle.CanPass(M, middle), "a ford can be waded; the channel beyond it cannot")
	F.flow[1] = mean * 0.3
	F.stages_changed()
	works_check(F.ford_width[1] == 2 && river_ford_at(middle) && !river_ford_at(far), "a drought opens two tiles out")
	works_check(!river_ford_at(locate(5, 3, 1)), "dry land is no ford")
	far.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	works_check(!river_ford_at(locate(10, 3, 1)), "salt water never fords")
	F.flow[1] = mean
	F.stages_changed()
	works_check(!F.fords_open && !river_ford_at(middle), "the rains close the fords again")
	qdel(M)

/proc/culvert_checks(datum/river_flood/F)
	F.stage[1] = 0
	works_check(abs(F.hollow_volume_for(1, 2) - 6) < 0.001 && abs(F.hollow_volume_for(1, 1.5) - 3) < 0.001 && abs(F.hollow_volume_for(1, 9) - F.hollow_capacity(1)) < 0.001, "hollow_volume_for is the inverse of hollow_level_for")
	F.restore_hollows(list(1, 6))
	var/obj/structure/culvert/C = new /obj/structure/culvert(locate(4, 4, 1))
	C.clog_chance = 0
	works_check((C in flood_culverts) && C.culvert_hollow(F) == 1, "a culvert in a hollow is listed and finds it")
	F.drain_hollows()
	works_check(abs(F.hollow_volume[1] - 4) < 0.001, "a stone culvert carries two tile-levels a minute ([F.hollow_volume[1]])")
	F.drain_hollows()
	F.drain_hollows()
	works_check(!F.hollow_volume[1] && F.hollow_level[1] == F.hollow_bottom[1], "it empties the hollow down to its mouth ([F.hollow_volume[1]])")
	F.restore_hollows(list(1, 6))
	C.set_clogged(TRUE)
	F.drain_hollows()
	works_check(abs(F.hollow_volume[1] - 6) < 0.001 && C.icon_state == "culvert_stone_clogged", "a clogged culvert carries nothing")
	C.set_clogged(FALSE)
	// The river outside stands above the water: it runs back in.
	F.restore_hollows(list(1, 0))
	F.stage[1] = 1.8
	F.drain_hollows()
	works_check(abs(F.hollow_volume[1] - 2) < 0.001, "the river backs up an ungated culvert ([F.hollow_volume[1]])")
	F.drain_hollows()
	F.drain_hollows()
	works_check(abs(F.hollow_volume[1] - 4.8) < 0.001, "until the hollow stands as high as the river ([F.hollow_volume[1]])")
	var/obj/structure/sewer_flap_gate/G = new /obj/structure/sewer_flap_gate(locate(4, 4, 1))
	F.restore_hollows(list(1, 0))
	F.drain_hollows()
	works_check(!F.hollow_volume[1], "a flap gate shuts it against the river")
	qdel(G)
	// It drains no lower than the river outside.
	F.stage[1] = 1.5
	F.restore_hollows(list(1, 6))
	for (var/i in 1 to 4)
		F.drain_hollows()
	works_check(abs(F.hollow_volume[1] - 3) < 0.001, "it lets water out only down to the river's level ([F.hollow_volume[1]])")
	F.stage[1] = 0
	qdel(C)
	var/obj/structure/culvert/iron/I = new /obj/structure/culvert/iron(locate(3, 3, 1))
	I.clog_chance = 0
	F.restore_hollows(list(1, 6))
	F.drain_hollows()
	works_check(!F.hollow_volume[1] && !(C in flood_culverts), "an iron culvert carries six a minute; a removed culvert is delisted")
	qdel(I)

/proc/wall_checks(datum/river_flood/F)
	var/turf/A = locate(2, 1, 1)
	var/turf/B = locate(3, 1, 1)
	var/turf/D = locate(4, 1, 1)
	var/ground = flood_tile_ground(A)
	F.dirty_windows = list()
	var/obj/structure/flood_wall/W = new /obj/structure/flood_wall(A)
	works_check(abs(flood_tile_ground(A) - ground - 2) < 0.001 && W.density && F.dirty_windows.len == 1, "a brick flood wall holds two levels and marks the ground changed")
	var/obj/structure/flood_wall/concrete/CW = new /obj/structure/flood_wall/concrete(B)
	works_check(abs(flood_tile_ground(B) - ground - 2.5) < 0.001, "a concrete flood wall holds two and a half")
	works_check(W.icon_state == "flood_wall_stone4" && CW.icon_state == "flood_wall_concrete8", "walls side by side join up ([W.icon_state], [CW.icon_state])")
	var/obj/structure/flood_wall/barrier/BR = new /obj/structure/flood_wall/barrier(D)
	works_check(abs(flood_tile_ground(D) - ground - 2) < 0.001 && BR.density && BR.icon_state == "flood_barrier8" && CW.icon_state == "flood_wall_concrete12", "a fitted barrier holds two and joins the wall ([BR.icon_state], [CW.icon_state])")
	F.dirty_windows = list()
	BR.set_fitted(FALSE)
	works_check(abs(flood_tile_ground(D) - ground) < 0.001 && !BR.density && BR.icon_state == "flood_barrier_stowed" && F.dirty_windows.len == 1, "taken down, it lets water and people through")
	works_check(CW.icon_state == "flood_wall_concrete12", "the sockets still line up with the wall")
	BR.set_fitted(TRUE)
	works_check(BR.density && abs(flood_tile_ground(D) - ground - 2) < 0.001, "fitted again, it holds")
	qdel(CW)
	works_check(W.icon_state == "flood_wall_stone0" && BR.icon_state == "flood_barrier0", "breaking a wall leaves its neighbours as lone ends")
