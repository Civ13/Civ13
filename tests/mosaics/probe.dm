// Native probe of code/modules/1713/mosaics.dm,
// included by tests/ecology_spawning/run_linux.py, never by the game DME.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area/mosaic_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/area/mosaic_probe
	climate = "temperate"
/obj/map_metadata/mosaic_probe/New()
	map = src
/mob/living/human/mosaic_probe/New()
	species = new /datum/species/human
	body_build = new /datum/body_build
	icon_update = FALSE
/mob/living/human/mosaic_probe/update_icons()
	return
var/mosaic_failures = 0
var/mosaic_runtime_error = FALSE
/proc/mosaic_check(condition, label)
	if (!condition)
		mosaic_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	mosaic_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.name_set_event = new /decl/observ/name_set
	movementMachine = new
	new /obj/map_metadata/mosaic_probe
	try
		var/obj/item/canvas/mosaic/large/C = new(locate(2, 2, 1))
		var/cells = C.tiles * 8
		mosaic_check(C.canvas_w == cells && C.art_w == cells, "a 3x3 tray is 24 tesserae to an edge")
		var/list/foot = mosaic_footprint(locate(3, 3, 1), 3)
		var/turf/far_corner = locate(5, 5, 1)
		var/turf/beyond = locate(6, 5, 1)
		mosaic_check(foot.len == 9 && (far_corner in foot) && !(beyond in foot), "the footprint runs east and north")
		mosaic_check(!mosaic_footprint(locate(19, 19, 1), 3).len, "no footprint off the map edge")
		var/small = ""
		for (var/i = 1, i <= cells * cells, i++)
			small += (i % 2) ? "c42" : "25b"
		C.small = small
		C.finished = TRUE
		var/icon/I = mosaic_build_icon(small, 3)
		mosaic_check(I && I.Width() == 96 && I.Height() == 96, "a 3x3 mosaic draws 96 pixels square")
		mosaic_check(isnull(mosaic_build_icon("fff", 3)), "a short design draws nothing")
		mosaic_check(mosaic_build_icon(small, 3) == I, "the icon is cached")
		var/obj/structure/mosaic_floor/M = new(locate(3, 3, 1))
		C.forceMove(M)
		M.update_icon()
		mosaic_check(M.overlays.len == 1, "a laid mosaic shows its design")
		mosaic_check(mosaic_covers(locate(3, 3, 1)) && mosaic_covers(locate(5, 5, 1)) && !mosaic_covers(locate(6, 3, 1)) && !mosaic_covers(locate(2, 3, 1)), "a laid mosaic covers its own tiles only")
		mosaic_check(mosaic_tile_refusal(locate(4, 4, 1)) == "a mosaic already lies there", "no mosaic over another")
		mosaic_check(isnull(mosaic_tile_refusal(locate(10, 10, 1))), "an open floor takes a mosaic")
		mosaic_check(home_floor_covered(locate(5, 4, 1)) && !home_floor_covered(locate(10, 10, 1)), "a mosaic covers the floor for a home")
		mosaic_check(mood_is_art(M), "a laid mosaic is art")
		var/list/stone = mosaic_colour_table()["stone_masonry"]
		mosaic_check(stone.len == 6, "stone tesserae need no further research")
		qdel(M)
		mosaic_check(C.loc == locate(3, 3, 1), "breaking a mosaic leaves its tray")
		mosaic_hand_checks()
	catch(var/exception/e)
		mosaic_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = mosaic_failures, "runtime_error" = mosaic_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/mosaic_hand_checks()
	var/turf/site = locate(9, 10, 1)
	var/mob/living/human/mosaic_probe/H = new(locate(9, 9, 1))
	var/obj/item/canvas/mosaic/tray = new(H)
	tray.finished = TRUE
	H.r_hand = tray
	H.hand = 0
	tray.nodrop = TRUE
	mosaic_check(!mosaic_lay(H, tray, site) && tray.loc == H && H.r_hand == tray && !(locate(/obj/structure/mosaic_floor) in site), "a tray that cannot leave the hand does not create a fixture")
	if (tray.loc != H)
		return
	tray.nodrop = FALSE
	mosaic_check(mosaic_lay(H, tray, site), "releasing the same tray allows a normal retry")
	var/obj/structure/mosaic_floor/laid = locate() in site
	mosaic_check(laid?.held_canvas() == tray && !H.r_hand, "the placed mosaic owns the original tray and clears the hand")
