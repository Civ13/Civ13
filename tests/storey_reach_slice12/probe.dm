// Slice 12 storey reach probe: machine and bench checks keep to one storey.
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

/obj/map_metadata/sr12_probe/New()
	map = src

/mob/living/human/sr12_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/sr12_probe_log = list()

/proc/sr12_probe_check(ok, label)
	sr12_probe_log += ok ? label : "FAILED [label]"
	if (!ok)
		sr12_probe_failed = TRUE

var/sr12_probe_failed = FALSE

/proc/sr12_probe_human(x, y)
	var/mob/living/human/sr12_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/sr12_probe_run()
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
	map = new /obj/map_metadata/sr12_probe


	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	var/mob/living/human/sr12_probe/up = sr12_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/sr12_probe/below = sr12_probe_human(5, 6)
	var/mob/living/human/sr12_probe/below2 = sr12_probe_human(5, 4)
	// within_reach kind: sewing machine ready_for.
	var/obj/structure/workshop_machine/sewing_machine/SM = new(locate(6, 5, 1))
	SM.anchored = TRUE
	sr12_probe_check(SM.ready_for(below) && !SM.ready_for(up), "sewing_machine_keeps_to_storey")
	// storey filter kind: gun bench search.
	var/obj/structure/repair/gun/GB = new(locate(4, 5, 1))
	GB.anchored = TRUE
	var/obj/item/weapon/gun/G = new /obj/item/weapon/gun(null)
	sr12_probe_check(G.configuration_bench(below2) == GB && !G.configuration_bench(up), "gun_bench_keeps_to_storey")
	// storey_out_of_reach on a raw get_dist: flax.
	sr12_probe_check(flax_worker_can_reach(below, SM) && !flax_worker_can_reach(up, SM), "flax_keeps_to_storey")
	// loft_reach_refused kind: verb set src in range(1).
	var/obj/structure/pot/field_kitchen/FK = new(locate(5, 6, 1))
	FK.burning = TRUE
	usr = up
	FK.douse_fire()
	sr12_probe_check(FK.burning, "verb_refused_from_loft")
	usr = below
	FK.douse_fire()
	sr12_probe_check(!FK.burning, "verb_works_same_storey")
	if (sr12_probe_failed)
		throw EXCEPTION("checks failed")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sr12_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sr12_probe_log.len, "log" = sr12_probe_log, "error" = error)), "receipt.json")
	del(world)
