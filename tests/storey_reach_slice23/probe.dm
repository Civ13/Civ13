// Native probe: storey-aware medicine area checks (slice 23).
// Filth up on a loft must not count for the sickroom below (sickroom_care.dm).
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

/obj/map_metadata/sr23/New()
	map = src

/mob/living/human/sr23/human_subtile_authority(client/owner)
	return TRUE


/mob/living/human/sr23/human_subtile_authority(client/owner)
	return TRUE

var/list/sr23_log = list()

/proc/sr23_check(ok, label)
	sr23_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr23_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	for (var/x in 8 to 12)
		for (var/y in 8 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	var/turf/T = locate(10, 10, 1)
	// Filth on the loft over T, none on the ground.
	var/obj/effect/decal/cleanable/blood/B = new(locate(11, 10, 1))
	loft_decal_lay(B, 1)
	sr23_check(!call(/proc/sickroom_filth_near)(T, 2, 0), "loft_blood_not_ground_filth")
	sr23_check(call(/proc/sickroom_filth_near)(T, 2, 1) == B, "loft_blood_is_loft_filth")
	qdel(B)
	var/obj/item/weapon/reagent_containers/food/snacks/poo/P = new(locate(9, 10, 1))
	P.loft_item = TRUE
	P.invisibility = storey_hide_level(1)
	sr23_check(!call(/proc/sickroom_filth_near)(T, 2, 0), "loft_dung_not_ground_filth")
	qdel(P)
	var/obj/effect/decal/cleanable/blood/G = new(locate(11, 10, 1))
	sr23_check(call(/proc/sickroom_filth_near)(T, 2, 0) == G, "ground_blood_still_filth")
	qdel(G)

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			sr23_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = sr23_log.len, "log" = sr23_log, "error" = error)), "receipt.json")
		del(world)
