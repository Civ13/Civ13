// Native probe for wall linings and plaster (code/modules/1713/wall_layers.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/wall_layers/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 30
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/wall_layers_probe/New()
	return
var/vr_failures = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	if (!condition)
		vr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/wall_layers_probe
		Master.start_timer_loop()
		vr_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/obj/covers/wood_wall/wl_wall/New()
	return

/proc/vr_checks()
	// Linings by era.
	vr_check(building_lining_kind(new /obj/item/stack/material/leaf) == "leaf matting", "leaves line a wall as matting")
	vr_check(building_lining_kind(new /obj/item/stack/material/pelt) == "fur", "pelts line a wall as fur")
	vr_check(building_lining_kind(new /obj/item/stack/material/fiberglass) == "mineral wool", "fibreglass lines a wall as mineral wool")
	vr_check(building_lining_kind(new /obj/item/stack/material/plastic) == "foam board", "plastic lines a wall as foam board")
	vr_check(building_lining_bonus("foam board") > building_lining_bonus("mineral wool") && building_lining_bonus("mineral wool") > building_lining_bonus("wool") && building_lining_bonus("fur") > building_lining_bonus("straw") && building_lining_bonus("straw") > building_lining_bonus("leaf matting"), "later linings hold more warmth")
	vr_check(!wall_lining_node("straw") && wall_lining_node("mineral wool") == "modern_construction" && wall_lining_node("foam board") == "synthetics", "modern linings need research")

	// Plaster kinds.
	vr_check(wall_plaster_kind(new /obj/item/stack/material/clay) == "daub" && wall_plaster_kind(new /obj/item/stack/ore/quicklime) == "lime" && wall_plaster_kind(new /obj/item/stack/material/particle_board) == "wallboard", "clay, quicklime and particle board plaster a wall")
	vr_check(!wall_plaster_node("daub") && wall_plaster_node("lime") == "stone_masonry" && wall_plaster_node("wallboard") == "modern_construction", "lime plaster and wallboard need research")

	// Layers on a wall's insulation.
	var/obj/covers/wood_wall/wl_wall/W = new(locate(5, 5, 1))
	var/bare = building_insulation_edge_base(get_turf(W))
	W.insulation_lining = "mineral wool"
	var/uncovered = building_insulation_edge_base(get_turf(W))
	W.wall_plaster = "lime"
	var/covered = building_insulation_edge_base(get_turf(W))
	vr_check(uncovered > bare, "bare mineral wool helps ([bare] -> [uncovered])")
	vr_check(covered - bare >= 0.45 - 0.001, "plastered mineral wool holds its full value plus the plaster ([covered])")
	vr_check(findtext(W.wall_layer_examine(), "lime plastered"), "examine names the plaster")
	W.wall_plaster = null
	vr_check(findtext(W.wall_layer_examine(), "plastered over"), "bare mineral wool asks to be plastered over")

	// Plaster seals an unchinked log wall.
	var/obj/covers/wood_wall/log/L = new(locate(7, 5, 1))
	L.chinked = FALSE
	var/gappy = building_insulation_edge_base(get_turf(L))
	L.wall_plaster = "daub"
	vr_check(building_insulation_edge_base(get_turf(L)) >= gappy + 0.3, "daub seals an unchinked log wall")

	// Lime plaster keeps rain off cob like limewash.
	var/obj/covers/cob_wall/C = new(locate(9, 5, 1))
	var/bare_rate = C.seasonal_construction_rate()
	C.wall_plaster = "lime"
	vr_check(C.seasonal_construction_rate() * 2 == bare_rate, "lime plaster halves bare cob weathering")
	C.wall_plaster = "daub"
	vr_check(C.seasonal_construction_rate() == bare_rate, "clay daub does not")

	// Plaster shows when there is no paint.
	W.wall_plaster = "lime"
	W.update_icon()
	vr_check(W.overlays.len >= 1, "a plastered wall shows its plaster")
