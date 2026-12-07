// Squad camera showcase: a small staged scene, run headless, that writes one
// character-view dump per tenth of a second (tests/squad_camera/showcase.py
// renders them with byond-devtools and joins them into a video).
//
// A sergeant stands at a sandbag post by a road. Three of his squad wear
// helmet cameras: one runs past him and clears a house he cannot see into,
// one walks the road by the river far to the east, one patrols a wood far to
// the north-west. He switches the squad camera on, steps through the three
// and switches it off again. Nothing here is drawn by hand: every frame is
// the game's own appearances, the inset included.
// Paths: one step every three tenths of a second.
#define SHOWCASE_HOUSE_PATH "EEEEEEEEEEEEEEESSSSSSWWWWWWWNNEE.SS.EE"
#define SHOWCASE_ROAD_PATH "EEEEEEE..N.NN..SSS.WWWWWWW..EEEEEEE..N.NN..SSS.WWWWWWW"
#define SHOWCASE_WOOD_PATH "NNEENNEEENNEESSEESSWWSSWWWSSWWWW..NNEENNEEENNEESSEESS"

/world
	hub = ""
	hub_password = ""
	maxx = 48
	maxy = 42
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/showcase_runtime_error = FALSE
var/list/showcase_events = list()

/obj/map_metadata/squad_camera_showcase/New()
	return

/world/Error(exception/e)
	showcase_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// The sergeant counts as played, so the inset goes up without a network client.
/mob/living/human/showcase_viewer/squad_camera_connected()
	return TRUE

/world/New()
	OpenPort("none")
	var/frames = 0
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/squad_camera_showcase
		map.civilizations = FALSE
		if (!all_species.len)
			makeDatumRefLists()
		showcase_scene()
		frames = showcase_run()
	catch(var/exception/e)
		showcase_runtime_error = TRUE
		world.log << "exception [e] [e.file]:[e.line]"
	text2file(json_encode(list("frames" = frames, "events" = showcase_events, "failures" = showcase_runtime_error ? 1 : 0, "runtime_error" = showcase_runtime_error)), "result.json")
	del(world)

/proc/showcase_fill(x1, y1, x2, y2, type)
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		T.ChangeTurf(type, FALSE, FALSE)

/proc/showcase_put(type, x, y)
	return new type(locate(x, y, 1))

/proc/showcase_scene()
	showcase_fill(1, 1, 48, 42, /turf/floor/grass)
	// The road, and the river it runs to in the east.
	showcase_fill(1, 13, 48, 14, /turf/floor/plating/cobblestone)
	showcase_fill(42, 1, 48, 42, /turf/floor/beach/water)
	showcase_fill(41, 1, 41, 12, /turf/floor/dirt)
	showcase_fill(41, 15, 41, 42, /turf/floor/dirt)
	showcase_fill(42, 13, 48, 14, /turf/floor/wood)
	// The sandbag post north of the road.
	for (var/x = 14 to 18)
		showcase_put(/obj/structure/window/barrier/sandbag, x, 17)
	showcase_put(/obj/structure/window/barrier/sandbag, 13, 16)
	showcase_put(/obj/structure/window/barrier/sandbag, 13, 15)
	showcase_put(/obj/structure/closet/crate/wood, 17, 16)
	showcase_put(/obj/structure/closet/crate/steel, 14, 16)
	// The house: brick walls, a wooden floor and a doorway on its far (east) side, south of the road.
	showcase_fill(19, 6, 25, 11, /turf/wall/brick)
	showcase_fill(20, 7, 24, 10, /turf/floor/wood)
	showcase_fill(25, 8, 25, 8, /turf/floor/wood)
	showcase_put(/obj/structure/bed, 24, 10)
	showcase_put(/obj/structure/closet/crate/wood, 20, 7)
	showcase_put(/obj/structure/closet/crate/barrel, 24, 7)
	showcase_put(/obj/structure/closet/crate/barrel, 23, 7)
	// Scrub and trees round the post and along the road.
	for (var/list/at in list(list(10, 18), list(11, 20), list(30, 9), list(12, 9), list(27, 22), list(29, 17), list(9, 11), list(18, 20), list(23, 19), list(21, 3)))
		showcase_put(/obj/structure/wild/tree, at[1], at[2])
	for (var/list/at in list(list(11, 16), list(21, 12), list(26, 16), list(15, 10), list(17, 9), list(28, 20), list(34, 15), list(37, 11), list(39, 16), list(36, 16)))
		showcase_put(/obj/structure/wild/bush, at[1], at[2])
	for (var/list/at in list(list(38, 15), list(40, 11), list(40, 17), list(35, 11)))
		showcase_put(/obj/structure/wild/rock, at[1], at[2])
	// The wood in the north-west: a tree on most tiles off the patrol path.
	var/list/path_tiles = list()
	var/turf/walker = locate(5, 31, 1)
	for (var/char in showcase_steps(SHOWCASE_WOOD_PATH))
		path_tiles += walker
		if (char != ".")
			walker = get_step(walker, showcase_dir(char))
	path_tiles += walker
	var/seed = 7
	for (var/x = 1 to 14)
		for (var/y = 27 to 40)
			var/turf/T = locate(x, y, 1)
			seed = (seed * 73 + 41) % 1009
			if ((T in path_tiles) || seed % 10 > 5)
				continue
			if (seed % 10 > 2)
				showcase_put(/obj/structure/wild/tree, x, y)
			else if (seed % 10 > 0)
				showcase_put(/obj/structure/wild/bush, x, y)
			else
				showcase_put(/obj/structure/wild/rock, x, y)

/proc/showcase_soldier(x, y, name, type = /mob/living/human)
	var/mob/living/human/H = new type(locate(x, y, 1))
	H.name = name
	H.real_name = name
	H.faction_text = "Blue"
	var/datum/job/J = new
	J.uses_squads = TRUE
	H.original_job = J
	H.squad = 4
	H.equip_to_slot_or_del(new /obj/item/clothing/under/us_uni/us_camo(H), slot_w_uniform)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/blackboots(H), slot_shoes)
	H.equip_to_slot_or_del(new /obj/item/clothing/head/helmet/modern/ushelmet(H), slot_head)
	H.put_in_hands(new /obj/item/weapon/gun/projectile/submachinegun/m16(H))
	H.fit_helmet_camera()
	return H

/proc/showcase_steps(text)
	var/list/L = list()
	for (var/i = 1 to length(text))
		L += copytext(text, i, i + 1)
	return L

/proc/showcase_dir(char)
	switch (char)
		if ("N")
			return NORTH
		if ("S")
			return SOUTH
		if ("E")
			return EAST
		if ("W")
			return WEST
	return 0

// One step of an actor's path: a letter is a step that way, a dot is a pause.
/proc/showcase_walk(mob/living/human/H, list/path, index)
	if (index > path.len)
		return
	var/dir = showcase_dir(path[index])
	if (!dir)
		return
	var/turf/T = get_step(H, dir)
	H.dir = dir
	step(H, dir)
	if (H.loc != T)
		H.forceMove(T)
	H.dir = dir

/proc/showcase_frame(mob/living/human/viewer, n)
	var/datum/squad_camera/cam = viewer.squad_camera
	var/list/dump = agent_view_dump(viewer, 7, cam ? cam.parts : null)
	// The staged scene has no lighting cells, so the lighting planes have nothing to compose.
	dump["plane_masters"] = list()
	var/name = "frames/f[n < 10 ? "00" : (n < 100 ? "0" : "")][n].json"
	text2file(json_encode(dump), name)

/proc/showcase_event(t, text)
	showcase_events += list(list("frame" = t, "text" = text))

/proc/showcase_run()
	var/mob/living/human/showcase_viewer/sergeant = showcase_soldier(16, 15, "Sgt. Hale", /mob/living/human/showcase_viewer)
	sergeant.dir = NORTH
	var/mob/living/human/reyes = showcase_soldier(12, 14, "Cpl. Reyes")
	var/mob/living/human/lind = showcase_soldier(33, 13, "Pvt. Lind")
	var/mob/living/human/okoro = showcase_soldier(5, 31, "Pvt. Okoro")
	var/list/actors = list()
	actors[reyes] = showcase_steps(SHOWCASE_HOUSE_PATH)
	actors[lind] = showcase_steps(SHOWCASE_ROAD_PATH)
	actors[okoro] = showcase_steps(SHOWCASE_WOOD_PATH)
	var/last = 164
	for (var/t = 0 to last)
		if (t % 3 == 0)
			var/index = t / 3 + 1
			for (var/mob/living/human/H in actors)
				showcase_walk(H, actors[H], index)
		switch (t)
			if (14)
				sergeant.toggle_squad_camera()
				showcase_event(t, "Squad Camera on: the first squadmate's helmet camera")
			if (88)
				sergeant.squad_camera.step_feed(1)
				showcase_event(t, "Next camera")
			if (118)
				sergeant.squad_camera.step_feed(1)
				showcase_event(t, "Next camera")
			if (140)
				sergeant.squad_camera.step_feed(-1)
				showcase_event(t, "Previous camera")
			if (156)
				sergeant.toggle_squad_camera()
				showcase_event(t, "Squad Camera off")
		if (sergeant.squad_camera && t % 3 == 0)
			sergeant.squad_camera.tick()
		showcase_frame(sergeant, t)
		sleep(1)
	return last + 1

#undef SHOWCASE_HOUSE_PATH
#undef SHOWCASE_ROAD_PATH
#undef SHOWCASE_WOOD_PATH
