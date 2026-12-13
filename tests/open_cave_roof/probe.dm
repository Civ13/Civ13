// Native probe for opening dug-out rock to the sky (code/modules/1713/open_cave_roof.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/open_cave_roof/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/dirt/underground
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/open_cave_roof_probe/New()
	return
/mob/living/human/open_cave_roof_probe/New()
	return
/mob/living/human/open_cave_roof_probe/update_icons()
	return

var/open_roof_failures = 0
var/open_roof_runtime_error = FALSE
/proc/open_roof_check(condition, label)
	if (!condition)
		open_roof_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	open_roof_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/open_cave_roof_probe
		open_roof_probe_run()
	catch(var/exception/e)
		open_roof_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = open_roof_failures, "runtime_error" = open_roof_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/open_roof_mine(x, y)
	var/turf/T = locate(x, y, 1)
	T.ChangeTurf(/turf/floor/dirt)
	return locate(x, y, 1)

/proc/open_roof_probe_run()
	var/area/cave = get_area(locate(5, 5, 1))
	open_roof_check(istype(cave, /area/caribbean/void/caves) && cave.location == AREA_INSIDE, "fixture is cave rock")
	// Column x = 1 is open ground outside the mountain.
	var/area/caribbean/sky = new
	sky.location = AREA_OUTSIDE
	for (var/y = 1 to 10)
		var/turf/G = open_roof_mine(1, y)
		ChangeArea(G, sky)
	var/mob/living/human/open_cave_roof_probe/H = new(locate(1, 1, 1))

	var/turf/rock = locate(2, 5, 1)
	open_roof_check(findtext(rock.open_cave_roof_refusal(H), "Mine the rock"), "solid rock must be mined first")
	var/turf/edge = open_roof_mine(2, 5)
	var/turf/inner = open_roof_mine(3, 5)
	open_roof_check(isnull(edge.open_cave_roof_refusal(H)), "a mined tile touching open sky can be opened")
	open_roof_check(findtext(inner.open_cave_roof_refusal(H), "edge already open"), "a mined tile away from the sky cannot be opened yet")

	var/obj/structure/blocker = new /obj/structure(edge)
	open_roof_check(findtext(edge.open_cave_roof_refusal(H), "Clear"), "a structure on the tile blocks opening")
	qdel(blocker)
	var/obj/structure/mine_support/support = new(edge)
	open_roof_check(isnull(edge.open_cave_roof_refusal(H)), "a mine support does not block opening")
	qdel(support)
	var/mob/living/human/open_cave_roof_probe/other = new(edge)
	open_roof_check(findtext(edge.open_cave_roof_refusal(H), "Someone"), "someone standing there blocks opening")
	other.forceMove(locate(1, 10, 1))

	open_roof_check(edge.open_cave_roof(edge.open_cave_roof_sky_area()), "opening moves the tile into the outdoor area")
	open_roof_check(get_area(edge) == sky && sky.location == AREA_OUTSIDE, "the opened tile is outdoors")
	open_roof_check(isnull(inner.open_cave_roof_refusal(H)), "the next tile in can be opened from the newly opened one")
	open_roof_check(findtext(edge.open_cave_roof_refusal(H), "no rock overhead"), "an opened tile cannot be opened again")
	var/turf/floor/F = inner
	open_roof_check(F.mine_supported(), "a roofed tile next to the opening counts as supported")

	var/turf/ore = locate(2, 7, 1)
	ore.ChangeTurf(/turf/floor/mining)
	ore = locate(2, 7, 1)
	open_roof_check(!isnull(ore.open_cave_roof_refusal(H)), "an ore floor is refused")
	open_roof_probe_overhead(inner, sky, cave, H)

/proc/open_roof_probe_overhead(turf/edge, area/sky, area/cave, mob/living/human/H)
	// A retired compiled cave at z=2 sits between the surface and the two
	// building levels. Nothing reaches it, so the level over the surface is
	// z=3, not the next native z.
	map.retired_cave_z = 2
	building_compiled_maxz = 2
	world.maxz = 4
	underground_levels_refresh()
	open_roof_check(multiz_level_above(1) == 3 && !multiz_level_below(1) && multiz_level_below(3) == 1, "the overhead follows the column rather than numeric z")
	var/turf/intact = open_roof_mine(4, 5)
	var/turf/shaft = open_roof_mine(5, 5)
	var/turf/floored = open_roof_mine(6, 5)
	var/turf/grated = open_roof_mine(7, 5)
	var/turf/sky/building/edge_air = new(locate(edge.x, edge.y, 3))
	var/turf/sky/building/intact_air = new(locate(intact.x, intact.y, 3))
	var/turf/sky/building/shaft_air = new(locate(shaft.x, shaft.y, 3))
	var/turf/sky/building/floored_air = new(locate(floored.x, floored.y, 3))
	var/turf/sky/building/grated_air = new(locate(grated.x, grated.y, 3))
	var/turf/sky/building/outside_air = new(locate(1, 5, 3))
	var/turf/sky/building/higher_air = new(locate(edge.x, edge.y, 4))
	var/turf/sky/building/unformed/retired_cell = new(locate(edge.x, edge.y, 2))
	var/obj/structure/under_roof = new(edge)
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/pit = new(shaft_air)
	new /obj/covers/wood(floored_air)
	new /obj/covers/catwalk(grated_air)
	higher_air.open_air_view_refresh(wake = FALSE)
	intact_air.open_air_view_refresh(wake = FALSE)
	shaft_air.open_air_view_refresh(wake = FALSE)
	floored_air.open_air_view_refresh(wake = FALSE)
	grated_air.open_air_view_refresh(wake = FALSE)
	outside_air.open_air_view_refresh(wake = FALSE)
	retired_cell.open_air_view_refresh(wake = FALSE)
	var/obj/effect/open_air_view/roof_view = edge_air.open_air_view
	open_roof_check(roof_view?.icon_state == "rock" && !edge_air.icon && (roof_view in edge_air.vis_contents), "intact cave cover is drawn on the level above")
	open_roof_check(!roof_view?.shows && !under_roof.open_air_proxy && !length(roof_view?.vis_contents), "objects under the rock do not project through it")
	open_roof_check(building_open_turf(edge_air) && !edge_air.density && !edge_air.opacity && !edge_air.is_mineable && !roof_view?.loc && !roof_view?.mouse_opacity, "rock uses a visual-only effect over ordinary sky")
	var/image/lower_mask = look_up_projection_mask(edge_air)
	open_roof_check(roof_view?.layer > lower_mask.layer && roof_view?.layer < 1.99, "roof renders above the Look Up lower-floor mask and under upper flooring")
	open_roof_check((roof_view in higher_air.open_air_view.vis_contents), "a higher viewer sees the same intact roof through open air")
	open_roof_check(outside_air.open_air_view?.shows == locate(1, 5, 1) && !outside_air.open_air_view.icon, "open sky has no rock")
	open_roof_check(pit.dug_open_to_below(shaft) && shaft_air.open_air_view?.shows == shaft && !shaft_air.open_air_view.icon, "a real shaft stays open")
	open_roof_check(!floored_air.open_air_view && !retired_cell.open_air_view, "a real floor and an unformed retired-cave cell get no substitute rock")
	open_roof_check(grated_air.open_air_view?.icon_state == "rock" && !grated_air.open_air_view.shows, "a gapped catwalk shows rock through its gaps")
	var/obj/item/drop = new(locate(1, 1, 1))
	drop.forceMove(edge_air)
	open_roof_check(drop.loc == edge, "the visual does not become a floor that catches an item")
	qdel(drop)
	qdel(under_roof)
	open_roof_check(isnull(edge.open_cave_roof_refusal(H)) && edge.open_cave_roof(edge.open_cave_roof_sky_area()), "the normal edge-opening action clears the cover")
	open_roof_check(edge_air.open_air_view == roof_view && !roof_view?.icon && roof_view?.shows == edge, "clearing restores projection immediately without a new scan")
	open_roof_check((roof_view in higher_air.open_air_view.vis_contents) && intact_air.open_air_view?.icon_state == "rock", "the nested view updates immediately and the adjacent roof stays intact")
	open_roof_probe_restore(edge, intact, edge_air, intact_air, sky, cave)
	open_roof_probe_gaia_levels()

/proc/open_roof_probe_restore(turf/edge, turf/intact, turf/sky/building/edge_air, turf/sky/building/intact_air, area/sky, area/cave)
	// Exercise production zone descriptors and topology restore on a tiny saved
	// grid, while discarding the renderer exactly as an unloaded world would.
	sky.dynamic_lighting = FALSE
	cave.dynamic_lighting = FALSE
	initialize_persistence_zones()
	map_storage.zone_export_state = list("zones" = list())
	var/list/grid = list()
	for (var/z = 1 to world.maxz)
		for (var/y = 1 to world.maxy)
			for (var/x = 1 to world.maxx)
				grid += map_storage.capture_zone_descriptor(get_area(locate(x, y, z)))
	var/list/snapshot = list("zones" = map_storage.zone_export_state["zones"], "cells" = grid)
	text2file(json_encode(snapshot), "rock-overhead-zones.json")
	edge_air.open_air_view_clear()
	intact_air.open_air_view_clear()
	ChangeArea(edge, cave)
	ChangeArea(intact, sky)
	var/list/loaded = json_decode(file2text("rock-overhead-zones.json"))
	for (var/list/row in loaded["zones"])
		map_storage.validated_zones[row["id"]] = row
	map_storage.validated_zone_grid = loaded["cells"]
	for (var/id in map_storage.validated_zone_grid)
		if (!map_storage.validated_zones[id])
			throw EXCEPTION("Unknown persisted zone [id]")
	map_storage.validated_zone_state = list("schema" = 2)
	var/datum/persistence_world_operation/operation = begin_persistence_operation(map_storage, "load")
	map_storage.begin_zone_restore(operation)
	map_storage.restore_zone_topology()
	map_storage.verify_zone_topology()
	map_storage.clear_saved_zones()
	operation.withdraw()
	open_roof_check(get_area(edge) == sky && get_area(intact) == cave, "the saved zone grid restores both cover states")
	open_roof_check(!edge_air.open_air_view && !intact_air.open_air_view, "restoring membership does not load old render objects")
	edge_air.open_air_view_refresh(wake = FALSE)
	intact_air.open_air_view_refresh(wake = FALSE)
	open_roof_check(edge_air.open_air_view?.shows == edge && !edge_air.open_air_view.icon && intact_air.open_air_view?.icon_state == "rock", "rendering derives open and intact cells from the reloaded zones")

/proc/open_roof_probe_gaia_levels()
	// Gaia compiles a retired cave at z=1 and the surface at z=2.
	map.retired_cave_z = 1
	building_compiled_maxz = 2
	// The column cache keys on the levels, not on the retired cave, which no
	// map changes at runtime.
	multiz_column_cache = null
	underground_levels_refresh()
	var/turf/floor/dirt/cellar = new(locate(8, 6, 1))
	var/turf/sky/building/surface_shaft = new(locate(8, 6, 2))
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/pit = new(surface_shaft)
	var/turf/wall/rockwall/surface_rock = new(locate(7, 6, 2))
	var/turf/floor/dirt/surface_mine = new(locate(9, 6, 2))
	var/turf/sky/building/second_storey = new(locate(9, 6, 3))
	var/turf/wall/rockwall/upper_rock = new(locate(9, 7, 3))
	var/turf/floor/dirt/upper_floor = new(locate(9, 5, 3))
	var/obj/structure/upper_prop = new(upper_floor)
	surface_shaft.open_air_view_refresh(wake = FALSE)
	second_storey.open_air_view_refresh(wake = FALSE)
	open_roof_check(!multiz_level_below(2) && multiz_level_above(2) == 3, "Gaia topology leaves the retired cave out under the surface")
	var/list/surface_view = view(1, surface_shaft)
	open_roof_check(!pit.dug_open_to_below(cellar) && !surface_shaft.open_air_view && (surface_rock in surface_view), "Gaia surface shows real rock and nothing of the retired cave")
	var/list/upper_view = view(1, second_storey)
	open_roof_check(istype(surface_mine.loc, /area/caribbean/void/caves) && second_storey.open_air_view?.icon_state == "rock" && (upper_rock in upper_view) && (upper_prop in upper_view), "Gaia second storey shows natural cover alongside real rock and visible upper objects")
