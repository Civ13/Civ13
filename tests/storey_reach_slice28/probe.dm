// Slice 28 probe: research bench, trade teacher and site inspection keep to one storey.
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

/obj/map_metadata/sr28_probe/New()
	map = src

/mob/living/human/sr28_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/sr28_probe_log = list()

/proc/sr28_probe_check(ok, label)
	sr28_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr28_probe_human(x, y)
	var/mob/living/human/sr28_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/mob/living/human/sr28_probe/research_presence()
	return TRUE

/mob/living/human/sr28_probe/knows_recipe_node(node_id)
	return TRUE

/mob/living/human/sr28_probe/incapacitated()
	return FALSE

/proc/sr28_probe_run()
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
	map = new /obj/map_metadata/sr28_probe
	var/obj/structure/loft/L = new(locate(5, 5, 1))
	var/mob/living/human/sr28_probe/up = sr28_probe_human(5, 5)
	up.loft_floor = L
	var/mob/living/human/sr28_probe/below = sr28_probe_human(5, 6)
	var/obj/structure/research_bench/B = new(locate(6, 6, 1))
	// within_reach kind: assisting at a bench
	sr28_probe_check(below.can_assist_research_at(B), "below_can_assist")
	sr28_probe_check(!up.can_assist_research_at(B), "loft_cannot_assist_bench_below")
	// storey filter kind: trade teacher from range()
	sr28_probe_check(below.trade_teacher("x") != up, "loft_person_not_teacher")
	var/mob/living/human/sr28_probe/mate = sr28_probe_human(6, 5)
	sr28_probe_check(below.trade_teacher("x") == mate, "same_storey_teacher")
	// condition kind: site inspection topic state
	var/datum/topic_state/site_inspect/S = new
	sr28_probe_check(S.can_use_topic(B, below) == STATUS_INTERACTIVE, "inspect_same_storey")
	sr28_probe_check(S.can_use_topic(B, up) != STATUS_INTERACTIVE, "inspect_cross_storey_not_interactive")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sr28_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sr28_probe_log.len, "log" = sr28_probe_log, "error" = error)), "receipt.json")
	del(world)
