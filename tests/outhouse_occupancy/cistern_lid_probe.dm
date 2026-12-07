// Run: python3 tests/ecology_spawning/run_linux.py . tests/outhouse_occupancy/cistern_lid_probe.dm
/world
	hub = ""
	hub_password = ""
	visibility = 0
	fps = 20
	maxx = 6
	maxy = 6
	maxz = 1
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/cistern_lid_probe/New()
	map = src

var/cistern_lid_failures = 0
var/cistern_lid_runtime = FALSE

/proc/cistern_lid_check(ok, label)
	if (!ok)
		cistern_lid_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	cistern_lid_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		makeDatumRefLists()
		movementMachine = new
		new /obj/map_metadata/cistern_lid_probe

		cistern_lid_overlap(FALSE)
		cistern_lid_overlap(TRUE)
	catch (var/exception/e)
		cistern_lid_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cistern_lid_failures, "runtime_error" = cistern_lid_runtime)), "result.json")
	del(world)

/proc/cistern_lid_overlap(was_open)
	var/turf/site = locate(was_open ? 4 : 2, 3, 1)
	var/obj/structure/toilet/T = new(site)
	T.open = FALSE
	T.cistern = was_open
	T.update_icon()
	var/mob/living/human/first = new(get_step(site, SOUTH))
	var/mob/living/human/second = new(get_step(site, NORTH))
	first.hand = 0
	second.hand = 0
	var/obj/item/weapon/material/kitchen/utensil/knife/A = new(first.loc)
	var/obj/item/weapon/material/kitchen/utensil/knife/B = new(second.loc)
	cistern_lid_check(first.put_in_r_hand(A) && second.put_in_r_hand(B), "both players hold their tools")
	var/list/attempt = list(FALSE)
	spawn(3)
		cistern_lid_check(!first.may_do_after && T.cistern == was_open, "the second player clicks before the first finishes")
		T.attackby(B, second)
		attempt[1] = TRUE
	T.attackby(A, first)
	sleep(8)
	cistern_lid_check(attempt[1], "both normal timed actions complete")
	cistern_lid_check(T.cistern == !was_open, "two players attempting to [was_open ? "close" : "open"] the same lid do not reverse each other")
	cistern_lid_check(T.icon_state == "toilet0[!was_open]", "the cistern sprite shows the final state")
	cistern_lid_check(A.loc == first && B.loc == second && T.w_items == 0, "the lid actions do not stash either player's tool")
	T.attackby(A, first)
	cistern_lid_check(T.cistern == was_open, "a fresh lid action can intentionally reverse the result")
