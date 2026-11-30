// Native probe for silt, retention ponds and flood bells (flood_extras.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/river_flow/extras_probe.dm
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
/obj/map_metadata/flood_extras_probe/New()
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
		map = new /obj/map_metadata/flood_extras_probe
		extras_checks()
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

/proc/extras_checks()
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
	pond_checks(F)
	silt_checks(F)
	bell_checks(F)

/proc/pond_checks(datum/river_flood/F)
	F.stage[1] = 0
	F.restore_hollows(list(1, 6))
	var/obj/structure/retention_pond/P = new /obj/structure/retention_pond(locate(4, 4, 1))
	works_check((P in retention_ponds) && P.pond_hollow(F) == 1 && P.icon_state == "retention_pond0", "a pond in a hollow is listed, finds it and starts dry")
	F.drain_hollows()
	works_check(abs(F.hollow_volume[1] - 4.5) < 0.001 && abs(P.held - 1.5) < 0.001, "a pond takes in a tile-level and a half a minute ([F.hollow_volume[1]], [P.held])")
	works_check(F.hollow_level[1] == F.hollow_level_for(1, F.hollow_volume[1]), "the hollow's level follows")
	for (var/i in 1 to 10)
		F.drain_hollows()
	works_check(P.held <= 6 && !F.hollow_volume[1], "it holds no more than six and empties a small hollow ([P.held], [F.hollow_volume[1]])")
	works_check(P.icon_state == "retention_pond3" || P.icon_state == "retention_pond2", "it looks full ([P.icon_state])")
	var/before = P.held
	F.drain_hollows()
	works_check(abs(before - P.held - 0.15) < 0.001, "with the hollow dry it soaks away slowly ([P.held])")
	var/obj/structure/retention_pond/Q = new /obj/structure/retention_pond(locate(1, 1, 1))
	F.restore_hollows(list(1, 6))
	Q.held = 0
	F.retention_ponds_minute()
	works_check(!Q.pond_hollow(F) && !Q.held, "a pond outside a hollow takes nothing")
	qdel(Q)
	qdel(P)
	works_check(!(P in retention_ponds), "a removed pond leaves the list")
	F.restore_hollows(list(1, 0))

/proc/silt_checks(datum/river_flood/F)
	F.stage[1] = 0
	F.peak[1] = 0
	F.stages_changed()
	works_check(!F.silt_showing, "no silt without a flood")
	// A flood topped the rim (level 3) by two levels and has gone down.
	F.peak[1] = 5
	F.stages_changed()
	works_check(F.silt_showing, "a flood that went down leaves silt")
	var/list/C = list()
	F.silt_candidates(C, 1, 1, 10, 6, 1)
	var/turf/inside = locate(4, 3, 1)
	var/found_inside = FALSE
	var/on_water = FALSE
	for (var/image/I in C)
		if (C[I] == inside && I.icon_state == "silt4")
			found_inside = TRUE
		if (istype(C[I], /turf/floor/beach/water))
			on_water = TRUE
	works_check(found_inside, "the basin floor four levels under the mark shows the deepest silt")
	works_check(!on_water, "no silt is drawn on the river")
	F.stage[1] = 5
	F.stages_changed()
	works_check(!F.silt_showing, "no silt while the flood still stands")
	F.stage[1] = 0
	F.peak[1] = 0
	F.stages_changed()

/proc/bell_checks(datum/river_flood/F)
	var/obj/structure/river_gauge/G = new /obj/structure/river_gauge(locate(7, 3, 1))
	works_check(G.gauge_reach(F) == 1, "the gauge stands by the river")
	var/obj/item/weapon/handbell/B = new(locate(7, 2, 1))
	G.attackby(B, null)
	works_check(!G.bell, "nobody hangs a bell")
	G.bell = TRUE
	G.gauge_bell_register()
	works_check(G in river_gauge_bells, "a gauge with a bell is listed")
	F.stage[1] = 0
	G.gauge_bell_minute()
	works_check(G.bell_alert == 0, "the bell is quiet at low water")
	F.stage[1] = 0.5
	works_check(G.gauge_alert_level() == 1, "close under the banks rings once ([F.effective_threshold(get_turf(G))])")
	F.stage[1] = 2
	works_check(G.gauge_alert_level() == 2, "over the banks rings again")
	G.gauge_bell_minute()
	works_check(G.bell_alert == 2, "the bell remembers it rang")
	F.stage[1] = 0
	G.gauge_bell_minute()
	works_check(G.bell_alert == 0, "it resets when the water falls")
	qdel(G)
	works_check(!(G in river_gauge_bells) && (locate(/obj/item/weapon/handbell) in locate(7, 3, 1)), "a removed gauge drops its bell")
