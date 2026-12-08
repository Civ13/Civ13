// Depot jobs finish only on the same engines still standing within reach.
/world
	hub = ""
	hub_password = ""
	maxx = 14
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/depot_receiver_probe/New()
	map = src

/mob/living/human/depot_receiver_probe/New()
	icon_update = FALSE

var/depot_receiver_failures = 0
var/depot_receiver_runtime = FALSE

/proc/depot_receiver_check(ok, label)
	if (!ok)
		depot_receiver_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	depot_receiver_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/depot_receiver_probe
		depot_receiver_case(/obj/structure/rail_depot/sand_bin, "sand")
		depot_receiver_case(/obj/structure/rail_depot/coal_stage, "fuel")
	catch(var/exception/e)
		depot_receiver_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = depot_receiver_failures, "runtime_error" = depot_receiver_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/depot_receiver_case(depot_type, stock)
	var/y = stock == "sand" ? 4 : 9
	var/turf/berth = locate(5, y, 1)
	var/turf/away = locate(11, y, 1)
	var/obj/structure/rail_depot/D = new depot_type(locate(4, y, 1))
	var/mob/living/human/depot_receiver_probe/H = new(locate(4, y - 1, 1))
	var/obj/structure/trains/locomotive/coal/first = new(berth)
	var/obj/structure/trains/locomotive/coal/replacement = new(away)
	first.vars[stock] = 0
	replacement.vars[stock] = 0
	D.vars[stock] = 10
	spawn(2)
		depot_receiver_check(D.busy, "[stock]: the locomotive changes while the timed load is underway")
		first.forceMove(away)
		replacement.forceMove(berth)
	D.attack_hand(H)
	depot_receiver_check(first.vars[stock] == 0 && replacement.vars[stock] == 0 && D.vars[stock] == 10, "[stock]: a replacement engine receives none of the previous load")
	replacement.vars[stock] = 0
	D.vars[stock] = 10
	spawn(2)
		replacement.rail_speed = 1
	D.attack_hand(H)
	depot_receiver_check(replacement.vars[stock] == 0 && D.vars[stock] == 10, "[stock]: a locomotive that begins rolling is not filled")
	replacement.rail_speed = 0
	D.attack_hand(H)
	depot_receiver_check(replacement.vars[stock] == 10 && D.vars[stock] == 0, "[stock]: a fresh load fills a stationary locomotive and pays the depot stock")
