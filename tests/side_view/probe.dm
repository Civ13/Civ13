// Full-source probe: the side view inset (code/modules/1713/side_view.dm). A
// slope with a three storey house at its foot: which tiles, people and storeys
// the picture holds, how high it draws them, which way they face, and when the
// ground and buildings are worked out again.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/side_view_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/side_view_probe
	terrain_height_file = "side_view_heights.txt"
/obj/map_metadata/side_view_probe/New()
	map = src

/turf/floor/plating/side_view_probe

/mob/living/human/side_view_probe/New()
	return

/mob/living/human/side_view_probe/human_subtile_authority(client/owner)
	return TRUE

var/side_view_probe_checks = 0

/proc/side_view_probe_assert(ok, label)
	side_view_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/side_view_probe_person(x, y, d, state)
	var/mob/living/human/side_view_probe/H = new(locate(x, y, 1))
	H.icon = 'icons/mob/human.dmi'
	H.icon_state = state
	H.stat = CONSCIOUS
	H.set_dir(d)
	return H

/proc/side_view_probe_upstairs(type, x, y, storey)
	var/obj/structure/loft/L = new type(locate(x, y, 1))
	L.storey = storey
	L.hide_level = storey_hide_level(storey)
	L.invisibility = L.hide_level
	L.loft_register()
	return L

/// Returns the copies in picture drawn from icon_state (and icon when given).
/proc/side_view_probe_find(list/picture, icon_state, icon)
	. = list()
	for (var/mutable_appearance/drawn in picture)
		var/mutable_appearance/M = drawn
		if (!M.icon && length(M.overlays)) // someone with clothes, inside a holder
			M = new /mutable_appearance(M.overlays[1])
		if (M.icon_state == icon_state && (!icon || M.icon == icon))
			. += M

/proc/side_view_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	// Six levels of slope from x 1 down to flat ground at x 13.
	var/row = "66554433221100000000000000000"
	var/text = "civ13-terrain-heights 1\nsize 30 30\nz 1\n"
	for (var/i in 1 to 30)
		text += "[row]0\n"
	text2file(text, "side_view_heights.txt")
	map = new /obj/map_metadata/side_view_probe
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	side_view_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	side_view_probe_assert(terrain_height_at(locate(1, 5, 1)) == 6 && !terrain_height_at(locate(20, 5, 1)), "slope_loaded")

	// A house of three storeys, x 17 to 21, y 16 to 19, with a window at its middle.
	for (var/x in 17 to 21)
		for (var/y in 16 to 19)
			var/turf/T = locate(x, y, 1)
			var/rim = (x == 17 || x == 21 || y == 16 || y == 19)
			if (x == 19 && y == 16)
				new /obj/structure/simple_door/key_door/anyone/wood(T)
			else if (rim)
				new /obj/covers/wood_wall(T)
			else
				new /obj/covers/wood(T)
			for (var/s in 1 to 2)
				side_view_probe_upstairs(/obj/structure/loft/built, x, y, s)
				if (rim)
					side_view_probe_upstairs(/obj/structure/loft/wall, x, y, s)
			new /obj/roof/wood(T)
	var/mob/living/human/me = side_view_probe_person(15, 14, NORTH, "human_m_s")
	var/mob/living/human/walker = side_view_probe_person(12, 15, EAST, "human_f_s")
	var/mob/living/human/indoors = side_view_probe_person(19, 18, WEST, "husk_s")
	var/mob/living/human/upstairs = side_view_probe_person(18, 18, WEST, "corpse_map_state")
	upstairs.loft_floor = loft_at(get_turf(upstairs), 1)
	upstairs.invisibility = upstairs.loft_floor.hide_level

	var/datum/side_view/V = new(me, null)
	var/list/seen = V.seen_turfs(get_turf(me))
	side_view_probe_assert(seen[locate(19, 16, 1)] && !seen[locate(19, 18, 1)], "sight_stops_at_the_wall")
	var/list/picture = V.picture()

	// People: those in sight, facing as they do, and nobody behind the wall.
	var/list/found = side_view_probe_find(picture, "human_f_s")
	side_view_probe_assert(found.len == 1, "someone_in_sight")
	var/mutable_appearance/M = found[1]
	side_view_probe_assert(M.dir == EAST, "facing_kept")
	var/list/mine = side_view_probe_find(picture, "human_m_s")
	var/mutable_appearance/self = mine[1]
	side_view_probe_assert(self.dir == NORTH, "own_facing")
	side_view_probe_assert(!length(side_view_probe_find(picture, "husk_s")) && !length(side_view_probe_find(picture, "corpse_map_state")), "nobody_behind_the_wall")

	// The house, two rows back: three storeys of wall, evenly spaced and smaller than the 40 pixels of the player's own row.
	var/list/heights = list()
	var/nearest = 0 // the nearest layer
	for (var/mutable_appearance/drawn in picture)
		if (drawn.icon == 'icons/turf/walls.dmi')
			nearest = max(nearest, drawn.layer)
	var/scale = 0
	for (var/mutable_appearance/drawn in picture)
		if (drawn.icon == 'icons/turf/walls.dmi' && drawn.layer > nearest - 1) // the front wall
			heights |= drawn.pixel_y
			scale = drawn.transform.a
	side_view_probe_assert(heights.len == 3 && scale < 1 && scale > 0.8, "three_storeys_of_wall ([json_encode(heights)] [scale])")
	side_view_probe_assert(abs(abs(heights[2] - heights[1]) - abs(heights[3] - heights[2])) <= 1 && abs(heights[2] - heights[1]) < 40, "farther_storeys_are_smaller")
	side_view_probe_assert(self.transform.a == 1 && M.transform.a < 1, "farther_people_are_smaller")

	// Clothes keep their place over the body: the copy stays on its map layer, inside a holder.
	walker.overlays += image(icon = 'icons/mob/uniform.dmi', icon_state = "civuni3", layer = MOB_LAYER + 0.5)
	picture = V.picture()
	var/worn = 0
	for (var/mutable_appearance/drawn in picture)
		if (drawn.icon || !length(drawn.overlays))
			continue
		var/mutable_appearance/body = new(drawn.overlays[1])
		if (body.icon_state == "human_f_s")
			worn++
			side_view_probe_assert(body.layer < MOB_LAYER + 0.5 && drawn.layer > 20 && drawn.blend_mode == BLEND_INSET_OVERLAY, "clothes_over_the_body")
	side_view_probe_assert(worn == 1, "clothed_person_drawn_once")

	// Someone whose limbs are drawn by a rig is hidden on the map, and still shows here and in the squad camera.
	var/obj/effect/dance_rig/rig = new(null, walker)
	side_view_probe_assert(walker.alpha == 0, "rig_hides_the_body")
	picture = V.picture()
	found = side_view_probe_find(picture, "human_f_s")
	side_view_probe_assert(found.len == 1 && found[1]:alpha == 255, "rigged_person_shows")
	side_view_probe_assert(squad_camera_copy(walker, 0, 0, 4).alpha == 255, "rigged_person_in_the_squad_camera")
	qdel(rig)

	// A house on a slope stands level, at its door.
	new /obj/roof/wood(locate(4, 20, 1))
	new /obj/roof/wood(locate(5, 20, 1))
	new /obj/roof/wood(locate(6, 20, 1))
	side_view_probe_assert(terrain_height_at(locate(4, 20, 1)) != terrain_height_at(locate(6, 20, 1)), "slope_under_the_house")
	V.levels = null
	var/stands = V.building_level(locate(4, 20, 1))
	side_view_probe_assert(stands == V.building_level(locate(6, 20, 1)) && isnull(V.building_level(locate(8, 20, 1))), "house_stands_level")
	new /obj/structure/simple_door/key_door/anyone/wood(locate(6, 20, 1))
	V.levels = null
	side_view_probe_assert(V.building_level(locate(4, 20, 1)) == terrain_height_at(locate(6, 20, 1)), "house_stands_at_its_door")

	// Looking the other way, the house is behind the camera.
	V.look = SOUTH
	picture = V.picture()
	for (var/mutable_appearance/drawn in picture)
		side_view_probe_assert(drawn.icon != 'icons/turf/walls.dmi', "house_behind_the_camera")
	V.look = EAST
	picture = V.picture()
	M = side_view_probe_find(picture, "human_m_s")[1]
	side_view_probe_assert(M.dir == WEST, "facing_turned_to_the_camera")
	V.look = NORTH

	// The ground and buildings are kept while nothing changes, and made again on a step.
	V.picture()
	var/list/shell = V.shell
	V.picture()
	side_view_probe_assert(V.shell == shell, "shell_kept")
	me.loc = locate(16, 14, 1)
	V.picture()
	side_view_probe_assert(V.shell != shell, "shell_made_again")
	// A walker who leaves shows at once without it.
	shell = V.shell
	walker.loc = locate(3, 3, 1)
	picture = V.picture()
	side_view_probe_assert(V.shell == shell && !length(side_view_probe_find(picture, "human_f_s")), "people_copied_fresh")

	// Indoors, the room and its stairs; upstairs, that storey's people and not the ground's.
	var/obj/structure/loft_stairs/built/S = new(locate(20, 17, 1))
	S.set_dir(EAST)
	me.loc = locate(19, 17, 1)
	picture = V.picture()
	side_view_probe_assert(length(side_view_probe_find(picture, "husk_s")) && !length(side_view_probe_find(picture, "corpse_map_state")), "ground_storey_people")
	found = side_view_probe_find(picture, "stairs_side")
	side_view_probe_assert(found.len == 1, "stairs_drawn_from_the_side")
	me.loft_floor = loft_at(get_turf(me), 1)
	me.invisibility = me.loft_floor.hide_level
	me.see_invisible = loft_see_invisible(me)
	picture = V.picture()
	side_view_probe_assert(!length(side_view_probe_find(picture, "husk_s")) && length(side_view_probe_find(picture, "corpse_map_state")), "upper_storey_people")
	side_view_probe_assert(indoors.loc && upstairs.loc, "nobody_moved")

	// In a cellar, someone in the row behind shows in front of the dark room.
	for (var/x in 18 to 20)
		for (var/y in 17 to 18)
			side_view_probe_upstairs(/obj/structure/loft/cellar, x, y, -1)
	for (var/mob/living/human/H in list(me, indoors))
		H.loft_floor = loft_at(get_turf(H), -1)
		H.invisibility = H.loft_floor.hide_level
	me.see_invisible = loft_see_invisible(me)
	picture = V.picture()
	found = side_view_probe_find(picture, "husk_s")
	side_view_probe_assert(found.len == 1, "cellar_company")
	var/room = -INFINITY
	for (var/mutable_appearance/drawn in picture)
		if (drawn.icon_state == "white" && drawn.color == "#2a2622")
			room = max(room, drawn.layer)
	side_view_probe_assert(found.len && room > -INFINITY && found[1]:layer > room, "cellar_room_behind_everyone")

	// Something with a colour of its own darkens too.
	var/mutable_appearance/tinted = new
	tinted.color = "#ff8000"
	V.fit(tinted, 1, 0.5)
	side_view_probe_assert(rgb2num(tinted.color)[1] < 140, "own_colour_darkens")

	// A window upstairs takes the colour of the wall beside it, and land out of sight darkens with the day.
	var/obj/structure/pane = new /obj/structure/window/classic/joined(locate(6, 6, 1))
	pane.storey_fitting = 1
	var/obj/structure/loft/beside = side_view_probe_upstairs(/obj/structure/loft/wall, 7, 6, 1)
	side_view_probe_assert(V.wall_beside(get_turf(pane), 1) == beside, "upstairs_window_in_its_wall")
	// A room's wall that meets it from behind is another one.
	side_view_probe_upstairs(/obj/structure/loft/wall, 6, 7, 1)
	side_view_probe_upstairs(/obj/structure/loft/wall, 5, 6, 1)
	side_view_probe_assert(V.wall_beside(get_turf(pane), 1) in list(beside, V.wall_at(locate(5, 6, 1), 1)), "window_keeps_to_its_own_wall")

	me.blinded = TRUE
	side_view_probe_assert(!V.can_see(), "blind_sees_nothing")
	me.blinded = null
	side_view_probe_assert(V.can_see(), "sight_back")

	// Inset and window.
	side_view_probe_assert(findtext(V.screen.screen_loc, "WEST") == 1, "inset_in_the_corner")
	side_view_probe_assert(V.screen.screen_loc == "WEST,NORTH-6", "picture_fits_the_view_before_scaling")
	V.set_popout(TRUE)
	side_view_probe_assert(findtext(V.screen.screen_loc, "side_view_map") == 1 && !V.frame.icon, "picture_in_its_window")
	V.set_popout(FALSE)
	side_view_probe_assert(findtext(V.screen.screen_loc, "WEST") == 1 && V.frame.icon, "picture_back_in_the_corner")
	// The 2.5D view: the same people, a farther row higher by a whole tile depth and at full size.
	me.loft_floor = null
	me.invisibility = 0
	me.see_invisible = SEE_INVISIBLE_LIVING
	me.loc = locate(15, 14, 1)
	walker.loc = locate(12, 15, 1)
	var/datum/side_view/tilted/W = new(me, null)
	picture = W.picture()
	mine = side_view_probe_find(picture, "human_m_s")
	found = side_view_probe_find(picture, "human_f_s")
	side_view_probe_assert(mine.len == 1 && found.len == 1, "tilted_people")
	self = mine[1]
	M = found[1]
	side_view_probe_assert(M.transform.a == 1 && M.pixel_y > self.pixel_y, "tilted_rows_climb_at_full_size")
	side_view_probe_assert(!length(side_view_probe_find(picture, "husk_s")), "tilted_nobody_behind_the_wall")
	side_view_probe_assert(W.screen.screen_loc == "WEST,NORTH-10" && W.frame.screen_loc == "WEST:4,NORTH-5:12", "tilted_inset_fits_the_view")
	// Indoors the storeys above and the roof are taken off.
	var/roofed = length(side_view_probe_find(picture, "white"))
	me.loc = locate(19, 17, 1)
	picture = W.picture()
	side_view_probe_assert(roofed && W.own == W.buildings[locate(19, 17, 1)], "tilted_knows_its_own_building")
	for (var/list/tile in W.tiles)
		var/turf/T = tile[1]
		side_view_probe_assert(abs(T.x - 19) <= 7 && T.y >= 14 && T.y <= 27, "tilted_tiles_in_range")
	qdel(W)
	qdel(V)
	side_view_probe_assert(!V.viewer && !V.parts && !V.shell, "closed_clean")
/world/New()
	OpenPort("none")
	var/error = null
	try
		side_view_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = side_view_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
