// Hull construction (code/modules/hull_construction) in a running world:
// lattice, plating, girders, staged and reinforced walls, and the room
// compartment that seals and breaches as the wall goes up and comes down.
/obj/map_metadata/hull_fixture/New()
	return

/obj/map_metadata/hull_fixture/room_compartments()
	return TRUE

/proc/hull_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "hull_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 8
	maxz = 1
	fps = 20
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Hull fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "hull_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/hull_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	// A hull box from 2,2 to 6,6 with a gap in its east wall at 6,4.
	for (var/turf/T in block(locate(2, 2, 1), locate(6, 6, 1)))
		if (T.x == 6 && T.y == 4)
			continue
		if (T.x == 2 || T.x == 6 || T.y == 2 || T.y == 6)
			T.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
		else
			T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	compartment_flush()
	var/datum/compartment/R = compartment_at(locate(4, 4, 1))
	hull_check(R && R.turfs.len == 9 && R.breaches == 1, "the gap breaches the room")

	var/turf/floor/space/orbit/gap = locate(6, 4, 1)
	var/obj/structure/hull_lattice/L = new(gap)
	hull_check(gap.orbit_handhold(), "a lattice is a handhold")
	var/turf/floor/plating/P = L.hull_lay_plating()
	hull_check(istype(P, /turf/floor/plating) && !(locate(/obj/structure/hull_lattice) in P), "steel on a lattice lays plating")
	var/obj/structure/hull_girder/G = P.hull_raise_girder()
	hull_check(G && !P.hull_raise_girder(), "steel on plating raises one girder")
	compartment_flush()
	R = compartment_at(locate(4, 4, 1))
	hull_check(R.breaches == 1 && R.turfs.len == 10, "a girder lets air through")
	var/turf/wall/sub_bulkhead/hull/W = G.hull_plate_wall()
	compartment_flush()
	R = compartment_at(locate(4, 4, 1))
	hull_check(istype(W) && R.breaches == 0 && R.turfs.len == 9, "plating the girder closes the room")

	W.set_stage(1)
	hull_check(W.stage == 1, "a wrench loosens the panel bolts")
	var/turf/wall/sub_bulkhead/hull/reinforced/RW = W.hull_reinforce()
	hull_check(istype(RW) && RW.stage == 0 && RW.max_health > 200, "rods reinforce a hull wall")
	RW.set_stage(2)
	var/turf/wall/sub_bulkhead/hull/plain = RW.hull_pry_cover()
	hull_check(istype(plain) && !istype(plain, /turf/wall/sub_bulkhead/hull/reinforced) && (locate(/obj/item/stack/rods) in plain), "prying the cut cover leaves a hull wall and its rods")
	var/turf/floor/plating/back = plain.hull_strip_to_girder()
	G = locate(/obj/structure/hull_girder) in back
	compartment_flush()
	R = compartment_at(locate(4, 4, 1))
	hull_check(G && (locate(/obj/item/stack/material/steel) in back) && R.breaches == 1, "cutting the panels leaves the girder and breaches the room")
	G.hull_take_apart()
	for (var/obj/item/I in back)
		qdel(I)
	var/turf/open = back.hull_pry_plating()
	hull_check(istype(open, /turf/floor/space/orbit) && (locate(/obj/structure/hull_lattice) in open), "prying plating leaves bare lattice over vacuum")

	text2file("PASS: hull walls go up and come down by stages", "hull_result.txt")
	del(world)
