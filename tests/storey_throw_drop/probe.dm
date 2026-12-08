// Full-source probe: throwing, dropping, splitting, crafting and decals keep
// their storey (loft_storeys.dm).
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

/obj/map_metadata/storey_throw_probe/New()
	map = src

/mob/living/human/storey_throw_probe/human_subtile_authority(client/owner)
	return TRUE

/obj/storey_throw_probe_block
	density = TRUE
	anchored = TRUE
	var/hits = 0

/obj/storey_throw_probe_block/hitby(atom/movable/AM, speed)
	hits++

var/list/storey_throw_probe_log = list()

/proc/storey_throw_probe_check(ok, label)
	storey_throw_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_throw_probe_run()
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
	map = new /obj/map_metadata/storey_throw_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	var/mob/living/human/storey_throw_probe/up = new(locate(5, 5, 1))
	up.loft_floor = L1

	// Thrown up on the loft: lands on its boards, falls past the floor's edge.
	var/obj/item/I = new /obj/item(locate(5, 5, 1))
	I.loft_item_put_up(1)
	I.forceMove(locate(6, 5, 1))
	I.throw_land_storey(locate(6, 5, 1))
	storey_throw_probe_check(I.loft_item && storey_of(I) == 1, "thrown_onto_loft_stays_up")
	I.forceMove(locate(9, 9, 1))
	I.throw_land_storey(locate(9, 9, 1))
	storey_throw_probe_check(!I.loft_item && storey_of(I) == 0 && !I.invisibility, "thrown_off_loft_falls")

	// In flight up there: flies past what stands in the room under it.
	var/obj/storey_throw_probe_block/B = new(locate(6, 5, 1))
	var/obj/item/T = new /obj/item(locate(6, 5, 1))
	T.loft_item_put_up(1)
	T.throwing = TRUE
	T.hit_check(1)
	storey_throw_probe_check(B.hits == 0, "flight_skips_other_storey")
	T.loft_item_lift()
	T.hit_check(1)
	storey_throw_probe_check(B.hits == 1, "flight_hits_same_storey")
	T.throwing = FALSE

	// A stack split up there stays up there.
	var/obj/item/stack/S = new /obj/item/stack(locate(5, 5, 1), 10)
	S.loft_item_put_up(1)
	var/obj/item/stack/half = S.split(4)
	storey_throw_probe_check(half && half.loft_item && storey_of(half) == 1, "split_stays_up")

	// Made up there: put down on the boards.
	var/obj/item/C = new /obj/item(locate(5, 5, 1))
	storey_fitting_settle(C, up)
	storey_throw_probe_check(C.loft_item && storey_of(C) == 1, "crafted_item_stays_up")

	// Vomit up there lies on the loft.
	var/turf/VT = locate(5, 5, 1)
	VT.add_vomit_floor(up)
	var/obj/effect/decal/cleanable/vomit/V = locate() in VT
	storey_throw_probe_check(V && decal_storey(V) == 1, "vomit_on_loft")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_throw_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(json_encode(list("failures" = error ? 1 : 0, "checks" = storey_throw_probe_log.len, "log" = storey_throw_probe_log, "error" = error)), "result.json")
	del(world)
