// Native check of concurrent wrenching on an ordinary vending machine.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	fps = 20
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/vend_anchor_probe/New()
	map = src

var/vend_anchor_failures = 0
var/vend_anchor_runtime = FALSE

/proc/vend_anchor_check(ok, label)
	if (!ok)
		vend_anchor_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	vend_anchor_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		makeDatumRefLists()
		movementMachine = new
		new /obj/map_metadata/vend_anchor_probe
		vend_anchor_case(3, TRUE)
		vend_anchor_case(6, FALSE)
	catch (var/exception/e)
		vend_anchor_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = vend_anchor_failures, "runtime_error" = vend_anchor_runtime)), "result.json")
	del(world)

/proc/vend_anchor_case(x, was_anchored)
	var/turf/site = locate(x, 4, 1)
	var/obj/structure/vending/V = new(site)
	V.anchored = was_anchored
	var/mob/living/human/first = new(get_step(site, SOUTH))
	var/mob/living/human/second = new(get_step(site, NORTH))
	first.hand = 0
	second.hand = 0
	var/obj/item/weapon/wrench/A = new(first.loc)
	var/obj/item/weapon/wrench/B = new(second.loc)
	vend_anchor_check(first.put_in_r_hand(A) && second.put_in_r_hand(B), "both workers hold their tools")
	var/list/attempt = list(FALSE)
	spawn(3)
		vend_anchor_check(!first.may_do_after && V.anchored == was_anchored, "the second wrench action begins before the first one ends")
		V.attackby(B, second)
		attempt[1] = TRUE
	V.attackby(A, first)
	sleep(8)
	vend_anchor_check(attempt[1], "the second wrench action ended")
	vend_anchor_check(V.anchored == !was_anchored, "two workers attempting to [was_anchored ? "unsecure" : "secure"] the machine do not undo each other")
	V.attackby(A, first)
	vend_anchor_check(V.anchored == was_anchored, "a new wrench action can intentionally reverse the result")
