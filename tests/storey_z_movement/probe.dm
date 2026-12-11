// Full-source probe: a thrown item crosses storeys only through open loft
// floor, falling mid-flight as over open_space (loft_storeys.dm).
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

/obj/map_metadata/storey_zmove_probe/New()
	map = src

/mob/living/human/storey_zmove_probe/human_subtile_authority(client/owner)
	return TRUE

/obj/storey_zmove_probe_block
	density = TRUE
	anchored = TRUE
	var/hits = 0

/obj/storey_zmove_probe_block/hitby(atom/movable/AM, speed)
	hits++

var/list/storey_zmove_probe_log = list()

/proc/storey_zmove_probe_check(ok, label)
	storey_zmove_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_zmove_probe_run()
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
	map = new /obj/map_metadata/storey_zmove_probe

	var/turf/A = locate(5, 5, 1)
	var/turf/B = locate(6, 5, 1)
	var/turf/G = locate(7, 5, 1)
	var/turf/C = locate(8, 5, 1)
	new /obj/structure/loft(A)
	new /obj/structure/loft(B)
	new /obj/structure/loft(C)
	var/obj/structure/loft/top = new(B)
	top.storey = 2
	top.hide_level = storey_hide_level(2)

	// Blocked: over boards, mid-flight, it stays on its storey.
	var/obj/item/I = new /obj/item(A)
	I.loft_item_put_up(1)
	I.throwing = TRUE
	I.hit_check(1)
	storey_zmove_probe_check(I.loft_item && storey_of(I) == 1, "flight_over_boards_stays_up")
	// Connector: over open loft floor mid-flight it falls, as over open_space.
	I.forceMove(G)
	I.hit_check(1)
	storey_zmove_probe_check(!I.loft_item && storey_of(I) == 0, "flight_over_open_floor_falls")
	// It does not come back up on boards past the gap.
	I.forceMove(C)
	I.hit_check(1)
	I.throwing = FALSE
	I.throw_land_storey(C)
	storey_zmove_probe_check(!I.loft_item && storey_of(I) == 0, "no_hop_back_up_past_gap")

	// From storey 2 past its edge: lands on the storey 1 boards below, not the room.
	var/obj/item/J = new /obj/item(B)
	J.loft_item_put_up(2)
	storey_zmove_probe_check(storey_of(J) == 2, "put_up_storey2")
	J.forceMove(A)
	J.throw_land_storey(A)
	storey_zmove_probe_check(J.loft_item && storey_of(J) == 1, "storey2_falls_onto_storey1_floor")
	// And on its own boards it stays.
	var/obj/item/K = new /obj/item(B)
	K.loft_item_put_up(2)
	K.throw_land_storey(B)
	storey_zmove_probe_check(storey_of(K) == 2, "storey2_on_own_boards_stays")
	for (var/l in storey_zmove_probe_log)
		world.log << "PASS: [l]"

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_zmove_probe_run()
	catch (var/exception/probe_error)
		world.log << "FAIL: [probe_error.name]"
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(json_encode(list("failures" = error ? 1 : 0, "checks" = storey_zmove_probe_log.len, "log" = storey_zmove_probe_log, "error" = error)), "result.json")
	del(world)
