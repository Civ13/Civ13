// Full-source probe: pulls, grabs and buckling across storeys (loft_storeys.dm
// loft_let_go / loft_drag_pulled, grab.dm confirm, buckling.dm buckle_mob).
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_pull_probe/New()
	map = src

/mob/living/human/storey_pull_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_pull_probe_log = list()

/proc/storey_pull_probe_check(ok, label)
	storey_pull_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_pull_probe_human(x, y)
	var/mob/living/human/storey_pull_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_pull_probe_run()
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
	map = new /obj/map_metadata/storey_pull_probe

	for (var/x = 5 to 8)
		new /obj/structure/loft(locate(x, 5, 1))
	var/mob/living/human/storey_pull_probe/up = storey_pull_probe_human(6, 5)
	up.loft_floor = loft_at(locate(6, 5, 1), 1)
	var/mob/living/human/storey_pull_probe/below = storey_pull_probe_human(7, 5)

	// A grab held across storeys does not hold.
	var/mob/living/human/storey_pull_probe/g1 = storey_pull_probe_human(10, 10)
	var/mob/living/human/storey_pull_probe/g2 = storey_pull_probe_human(11, 10)
	var/obj/item/weapon/grab/G = new(g1, g2)
	storey_pull_probe_check(!QDELETED(G) && G.confirm(), "grab_same_storey_holds")
	g1.loft_floor = up.loft_floor
	storey_pull_probe_check(!G.confirm() && QDELETED(G), "grab_across_storeys_dropped")
	g1.loft_floor = null

	// A chair on the floor below takes nobody from the loft above it.
	var/obj/structure/bed/chair/C = new(locate(6, 5, 1))
	storey_pull_probe_check(!C.buckle_mob(up) && !up.buckled, "chair_below_refuses_loft_mob")
	var/mob/living/human/storey_pull_probe/sitter = storey_pull_probe_human(6, 5)
	storey_pull_probe_check(C.buckle_mob(sitter), "chair_takes_same_storey_mob")
	C.unbuckle_mob()

	// Pulling across a loft drags the pulled one along on the loft.
	var/mob/living/human/storey_pull_probe/up2 = storey_pull_probe_human(7, 5)
	up2.loft_floor = loft_at(locate(7, 5, 1), 1)
	usr = up
	up.start_pulling(up2)
	storey_pull_probe_check(up.pulling == up2, "pull_on_loft_started")
	up2.forceMove(locate(5, 5, 1))
	up2.loft_floor = loft_at(locate(5, 5, 1), 1)
	up.loft_step(EAST)
	storey_pull_probe_check(up.loc == locate(7, 5, 1), "puller_stepped")
	storey_pull_probe_check(up2.loc == locate(6, 5, 1) && up2.loft_floor == loft_at(locate(6, 5, 1), 1) && up.pulling == up2, "pulled_follows_on_loft")
	// A cupboard comes along on a slide of its own: forceMove alone drew it a whole tile on at once.
	var/obj/structure/closet/cupboard = new(locate(6, 5, 1))
	up2.forceMove(locate(15, 15, 1))
	up2.loft_floor = null
	cupboard.storey_fitting_put(1)
	up.pulling = cupboard
	cupboard.pulledby = up
	up.loft_step(EAST)
	storey_pull_probe_check(up.loc == locate(8, 5, 1) && cupboard.loc == locate(7, 5, 1) && up.human_tile_drag_ref == "\ref[cupboard]" && up.human_tile_drag_dx == 32 && !cupboard.pixel_w, "cupboard_slides_along_upstairs")
	up.stop_pulling()
	qdel(cupboard)
	up.forceMove(locate(7, 5, 1))
	up.loft_floor = loft_at(locate(7, 5, 1), 1)
	up2.forceMove(locate(6, 5, 1))
	up2.loft_floor = loft_at(locate(6, 5, 1), 1)
	// Something pulled that is not on this storey is let go.
	up.pulling = below
	below.pulledby = up
	below.forceMove(locate(6, 5, 1))
	up.loft_step(EAST)
	storey_pull_probe_check(!up.pulling && !below.pulledby && below.loc == locate(6, 5, 1) && !below.loft_floor, "other_storey_pull_let_go")

	// Leaving the storey lets go of pulls and grabs, both ways.
	var/obj/item/weapon/grab/G2 = new(up, up2)
	up.r_hand = G2
	up2.forceMove(locate(7, 5, 1))
	up2.loft_floor = loft_at(locate(7, 5, 1), 1)
	var/obj/item/weapon/grab/G3 = new(up2, up)
	up2.l_hand = G3
	up.loft_leave(null, "moved")
	storey_pull_probe_check(QDELETED(G2) && QDELETED(G3) && !up.loft_floor, "leaving_storey_drops_grabs")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_pull_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_pull_probe_log.len, "log" = storey_pull_probe_log, "error" = error)), "receipt.json")
	del(world)
