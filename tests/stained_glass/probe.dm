// Native probe of code/modules/1713/stained_glass.dm,
// included by tests/ecology_spawning/run_linux.py, never by the game DME.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area/stained_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/obj/map_metadata/stained_glazing_probe/New()
	map = src

/area/stained_probe
	climate = "temperate"
	location = AREA_OUTSIDE
/area/stained_room
	climate = "temperate"
	location = AREA_INSIDE
var/stained_failures = 0
var/stained_runtime_error = FALSE
/proc/stained_check(condition, label)
	if (!condition)
		stained_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	stained_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	initialize_chemical_reagents()
	movementMachine = new
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	new /obj/map_metadata/stained_glazing_probe
	try
		var/area/room = locate(/area/stained_room) || new /area/stained_room
		for (var/x = 1, x <= 20, x++)
			for (var/y = 1, y <= 4, y++)
				room.contents += locate(x, y, 1)
		var/obj/item/canvas/stained_glass/C = new(locate(2, 2, 1))
		stained_check(C.canvas_w == 5 && C.art_w == 5, "a cartoon is five panes square")
		var/small = ""
		for (var/i = 1, i <= 25, i++)
			small += (i <= 5) ? "f00" : "00f"
		C.small = small
		C.finished = TRUE
		var/list/cells = stained_glass_cells(small)
		stained_check(cells.len == 25 && cells[1] == "#ff0000" && cells[25] == "#0000ff", "the design reads row by row")
		stained_check(isnull(stained_glass_cells("fff")), "a short design is refused")
		var/icon/I = stained_glass_build_icon(small)
		stained_check(I && I.Width() == 32 && I.Height() == 32, "the window draws 32 pixels square")
		var/list/top = I ? rgb2num(I.GetPixel(6, 28)) : list(0, 0, 0)
		var/list/low = I ? rgb2num(I.GetPixel(6, 8)) : list(0, 0, 0)
		stained_check(top[1] > top[3] && low[3] > low[1], "the top row is drawn at the top ([I ? I.GetPixel(6, 28) : null], [I ? I.GetPixel(6, 8) : null])")
		stained_check(stained_glass_glow_colour(small) == rgb(51, 0, 204), "the glow is the mean colour ([stained_glass_glow_colour(small)])")
		// Row y = 5 is the wall line: outside to the north, the room to the south.
		var/obj/structure/window_frame/F = new(locate(8, 5, 1))
		var/obj/structure/window/classic/stained/W = new(locate(8, 5, 1))
		W.frame_type = F.type
		C.forceMove(W)
		qdel(F)
		W.update_icon()
		stained_check(W.overlays.len == 1 && W.held_canvas() == C, "a set window shows its design")
		stained_check(mood_is_art(W), "a stained window is art")
		stained_check(W in stained_glass_windows, "a stained window is listed for the time of day")
		time_of_day = "Midday"
		stained_check(W.lit_from_behind(), "by day, open air on one side and a room on the other lights it")
		W.daylight_glow()
		stained_check(W.light_range == 3 && W.light_color == rgb(51, 0, 204), "it glows in its colours ([W.light_range], [W.light_color])")
		time_of_day = "Night"
		stained_glass_daylight_step()
		stained_check(!W.lit_from_behind() && !W.light_range, "at night it is dark")
		time_of_day = "Midday"
		var/obj/structure/window/classic/stained/W2 = new(locate(14, 10, 1))
		stained_check(!W2.lit_from_behind(), "out in the open nothing is behind it")
		qdel(W2)
		W.shatter(FALSE)
		stained_check(QDELETED(C) && (locate(/obj/structure/window_frame) in locate(8, 5, 1)), "broken, the glass is lost and the frame is left")
		stained_check(!(W in stained_glass_windows), "a broken window leaves the list")
		stained_glazing_cases(small)
	catch(var/exception/e)
		stained_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = stained_failures, "runtime_error" = stained_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/stained_glazing_cases(design)
	var/turf/stand = locate(11, 10, 1)
	var/mob/living/human/H = new(stand)
	for (var/stained in list(FALSE, TRUE))
		var/turf/site = locate(11, 11 + stained, 1)
		H.forceMove(get_step(site, SOUTH))
		var/obj/structure/window_frame/F = new(site)
		var/obj/item/glazing
		if (stained)
			var/obj/item/canvas/stained_glass/C = new(get_turf(H))
			C.small = design
			C.finished = TRUE
			glazing = C
		else
			glazing = new /obj/item/stack/material/glass(get_turf(H), 3, FALSE)
		stained_check(H.put_in_active_hand(glazing), "the glazier holds [glazing]")
		spawn(5)
			stained_check(!H.may_do_after && !window_door_build_refusal(site, /obj/structure/simple_door/key_door/anyone/casement), "a casement can be installed before the glazing is done")
			new /obj/structure/simple_door/key_door/anyone/casement(site)
		F.attackby(glazing, H)
		var/obj/structure/simple_door/key_door/anyone/casement/casement = locate() in site
		var/obj/structure/window/early_pane = locate() in site
		stained_check(!QDELETED(F) && casement?.loc == site && !early_pane && H.get_active_hand() == glazing, "a new casement stops [stained ? "stained" : "plain"] glazing without using the held materials (frame [!QDELETED(F)], casement [!!casement], pane [!!early_pane], held [H.get_active_hand() == glazing])")
		qdel(casement)
		if (early_pane)
			qdel(early_pane)
		if (QDELETED(F))
			F = new(site)
		if (H.get_active_hand() != glazing)
			if (stained)
				var/obj/item/canvas/stained_glass/new_canvas = new(get_turf(H))
				new_canvas.small = design
				new_canvas.finished = TRUE
				glazing = new_canvas
			else
				glazing = new /obj/item/stack/material/glass(get_turf(H), 3, FALSE)
			H.put_in_active_hand(glazing)
		F.attackby(glazing, H)
		var/obj/structure/window/pane = locate() in site
		stained_check(QDELETED(F) && pane, "glazing an empty frame still works after the casement is gone")
		if (stained && istype(pane, /obj/structure/window/classic/stained))
			var/obj/structure/window/classic/stained/W = pane
			stained_check(W.held_canvas() == glazing && H.get_active_hand() != glazing, "the installed pane holds the exact design and releases the hand")

	var/turf/blocked_site = locate(13, 12, 1)
	H.forceMove(locate(13, 11, 1))
	var/obj/structure/window_frame/blocked_frame = new(blocked_site)
	var/obj/item/canvas/stained_glass/blocked_design = new(get_turf(H))
	blocked_design.small = design
	blocked_design.finished = TRUE
	blocked_design.nodrop = TRUE
	stained_check(H.put_in_active_hand(blocked_design), "the protected design starts in hand")
	blocked_frame.attackby(blocked_design, H)
	stained_check(!QDELETED(blocked_frame) && H.get_active_hand() == blocked_design && blocked_design.loc == H && !(locate(/obj/structure/window) in blocked_site), "a design that cannot leave the hand does not replace the frame")
