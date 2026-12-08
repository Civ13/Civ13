// Slice 14 storey reach probe.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/sr14_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/sr14_probe/New()
	map = src

/turf/floor/plating/sr14_probe

/mob/living/human/sr14_probe/human_subtile_authority(client/owner)
	return TRUE

var/sr14_hit = 0
/mob/living/human/sr14_probe/can_use_hands()
	sr14_hit = 1
	return FALSE
/obj/structure/vehicleparts/axis/sr14_probe/get_weight()
	sr14_hit = 1
	return 0
/obj/structure/vehicleparts/frame/sr14_probe/canopy_refit(obj/item/I, mob/living/human/H)
	sr14_hit = 1
	return TRUE
var/sr14_checks = 0
var/list/sr14_failed = list()
/proc/sr14_assert(ok, label)
	sr14_checks++
	if (!ok)
		sr14_failed += label
/proc/sr14_actor(tx, ty)
	var/mob/living/human/sr14_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	return H
/proc/sr14_run()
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
	map = new /obj/map_metadata/sr14_probe
	var/obj/structure/loft_stairs/S = new(locate(10, 10, 1))
	S.dir = NORTH
	for (var/x = 8 to 12)
		for (var/y = 11 to 13)
			new /obj/structure/loft(locate(x, y, 1))
	var/turf/T = locate(10, 12, 1)
	var/mob/living/human/sr14_probe/up = sr14_actor(10, 12)
	up.loft_board(loft_at(T))
	var/mob/living/human/sr14_probe/down = sr14_actor(10, 12)
	sr14_assert(up.loft_floor && !down.loft_floor, "setup_storeys")
	// within_reach: ship wheel Topic (ships/wheels.dm)
	var/obj/structure/vehicleparts/shipwheel/W = new(T)
	sr14_hit = 0
	usr = up
	W.Topic("", list())
	sr14_assert(!sr14_hit, "wheel_refuses_loft_user")
	sr14_hit = 0
	usr = down
	W.Topic("", list())
	sr14_assert(sr14_hit, "wheel_takes_ground_user")
	// in_range: frame examine weight (frame.dm)
	var/obj/structure/vehicleparts/frame/sr14_probe/F = new(T)
	F.axis = new /obj/structure/vehicleparts/axis/sr14_probe(locate(20, 20, 1))
	sr14_hit = 0
	F.examine(up)
	sr14_assert(!sr14_hit, "frame_weight_hidden_from_loft")
	sr14_hit = 0
	F.examine(down)
	sr14_assert(sr14_hit, "frame_weight_shown_below")
	// storey filter on the same-turf branch: breach_attackby (vehicle_breaches.dm)
	var/obj/item/I = new /obj/item(locate(25, 25, 1))
	sr14_hit = 0
	F.breach_attackby(I, up)
	sr14_assert(!sr14_hit, "breach_refuses_loft_user")
	sr14_hit = 0
	F.breach_attackby(I, down)
	sr14_assert(sr14_hit, "breach_takes_ground_user")
	// storey filter on an item search: spare blades (aircraft_maintenance.dm)
	var/obj/item/aircraft_blades/B = new(T)
	B.condition = 100
	var/datum/vehicle_jobs/Q = new(up, null)
	sr14_assert(!Q.spare_blades(B.blade_kind, 0), "loft_worker_cannot_take_blades_below")
	Q.worker = down
	sr14_assert(Q.spare_blades(B.blade_kind, 0) == B, "ground_worker_takes_blades")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sr14_run()
		if (sr14_failed.len)
			error = jointext(sr14_failed, ",")
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sr14_checks, "error" = error, "failures" = error ? 1 : 0)), "result.json")
	del(world)
