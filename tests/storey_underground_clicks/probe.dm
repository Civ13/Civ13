// Full-source probe: clicking down in a cellar and the rock (storey_cellars.dm,
// storey_rock_sight.dm). Things on the cellar floor take a held item's click,
// the solid earth round a cellar answers as earth (a shovel digs it out), and
// the dark of the rock is drawn on a plane no click lands on. Walls under the
// ground leave no faint picture on the ground.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_underground_clicks_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_underground_clicks_probe/New()
	map = src

/turf/floor/plating/storey_underground_clicks_probe
	is_diggable = TRUE

/mob/living/human/storey_underground_clicks_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_underground_clicks_probe_checks = 0

/proc/storey_underground_clicks_probe_assert(ok, label)
	storey_underground_clicks_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_underground_clicks_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_underground_clicks_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_underground_clicks_probe_run()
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
	map = new /obj/map_metadata/storey_underground_clicks_probe
	var/turf/A = locate(10, 10, 1)
	var/turf/B = locate(11, 10, 1)
	var/turf/C = locate(12, 10, 1)
	var/turf/D = locate(13, 10, 1)
	var/mob/living/human/storey_underground_clicks_probe/ann = storey_underground_clicks_probe_actor(10, 10, "Ann")
	ann.dir = EAST
	var/obj/structure/loft_stairs/cellar/S1 = storey_cellar_steps_make(A, EAST, 0)
	storey_cellar_lay(C, -1)
	storey_underground_clicks_probe_assert(ann.loft_climb(S1) && ann.loc == B && storey_of(ann) == -1, "down_in_the_cellar")
	ann.loft_hide_from_below()
	var/mob/living/human/storey_underground_clicks_probe/bob = storey_underground_clicks_probe_actor(5, 5, "Bob")

	// A held stack used on a stack lying on the cellar floor, where she stands and beside her.
	storey_underground_clicks_probe_assert(storey_underground_clicks_ore(bob, locate(5, 6, 1), FALSE), "ground_click_reaches")
	storey_underground_clicks_probe_assert(storey_underground_clicks_ore(ann, B, TRUE), "cellar_click_on_her_tile")
	storey_underground_clicks_probe_assert(storey_underground_clicks_ore(ann, C, TRUE), "cellar_click_beside_her")

	// The solid earth round the cellar.
	storey_underground_clicks_probe_assert(storey_earth_click(ann, D), "earth_click_answered")
	storey_underground_clicks_probe_assert(!storey_earth_click(ann, C), "dug_tile_is_not_earth")
	storey_underground_clicks_probe_assert(!storey_earth_click(bob, locate(5, 6, 1)), "not_from_the_ground")
	storey_underground_clicks_probe_assert(loft_reach_refused(ann, D), "earth_click_refused_through_the_hook")
	ann.drop_item()
	var/obj/item/weapon/material/shovel/spade = new(ann)
	ann.hand = FALSE
	ann.r_hand = spade
	ann.dir = NORTH
	// The dig itself waits on do_after; only the facing is checked here.
	spawn(0)
		storey_earth_click(ann, D)
	sleep(1)
	storey_underground_clicks_probe_assert(ann.dir == NORTH, "shovel_digs_only_beside_her")
	spawn(0)
		storey_earth_click(ann, locate(11, 9, 1))
	sleep(1)
	storey_underground_clicks_probe_assert(ann.dir == SOUTH, "shovel_faces_the_earth")

	// A wall built in the cellar, or one in the rock, shows no faint picture on the ground.
	ann.drop_item()
	var/obj/structure/loft/wall/built/W = new(C)
	storey_underground_clicks_probe_assert(storey_piece_settle(W, ann) && W.storey == -1 && W.invisibility == storey_hide_level(-1), "wall_built_in_the_cellar")
	storey_underground_clicks_probe_assert(!W.ghost && !(locate(/obj/effect/loft_ghost) in C), "no_picture_of_the_cellar_wall")
	var/obj/structure/loft/wall/built/stone/R = new(locate(20, 20, 1))
	R.storey = -3
	R.hide_level = storey_hide_level(-3)
	R.invisibility = R.hide_level
	R.loft_ghost_show()
	storey_underground_clicks_probe_assert(!R.ghost && !(locate(/obj/effect/loft_ghost) in R.loc), "no_picture_of_the_gallery_wall")
	var/obj/structure/loft/wall/built/up = new(locate(21, 20, 1))
	storey_underground_clicks_probe_assert(up.storey == 1 && up.ghost, "a_loft_wall_keeps_its_picture")

	// The rock's dark: its own plane, over the roofs, never clicked.
	var/obj/screen/plane_master/storey_dark/P = new
	storey_underground_clicks_probe_assert(P.plane == STOREY_DARK_PLANE && !P.mouse_opacity && (P.appearance_flags & PLANE_MASTER), "dark_plane_unclickable")
	storey_underground_clicks_probe_assert(STOREY_DARK_PLANE > ROOF_PLANE && STOREY_DARK_PLANE > ROOT_WEATHER_PLANE && STOREY_DARK_PLANE < CHAT_PLANE, "dark_plane_order")
	var/found = FALSE
	for (var/t in subtypesof(/obj/screen/plane_master))
		if (t == /obj/screen/plane_master/storey_dark)
			found = TRUE
	storey_underground_clicks_probe_assert(found, "every_hud_gets_the_dark_master")

/proc/storey_underground_clicks_ore(mob/living/human/H, turf/site, up)
	usr = H
	H.drop_item()
	var/obj/item/stack/ore/iron/ground = new(site, 3, FALSE)
	if (up)
		ground.loft_item_put_up(-1)
	var/obj/item/stack/ore/iron/held = new(H, 2, FALSE)
	H.hand = FALSE
	H.r_hand = held
	H.next_click = world.time - 1
	H.next_move = world.time
	H.ClickOn(ground, "left=1;icon-x=16;icon-y=16")
	var/merged = QDELETED(ground) || ground.amount != 3
	H.r_hand = null
	qdel(held)
	return merged

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_underground_clicks_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_underground_clicks_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
