// The laboratory burner's same-floor and cross-floor fuel/heat contract.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/sweep11_failures = 0
var/sweep11_runtime_error = FALSE

/proc/sweep11_check(condition, label)
	if (!condition)
		sweep11_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	sweep11_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		sweep11_checks()
	catch (var/exception/e)
		sweep11_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sweep11_failures, "runtime_error" = sweep11_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sweep11_checks()
	var/turf/bench_turf = locate(10, 10, 1)
	var/turf/burner_turf = locate(11, 10, 1)
	var/obj/structure/reaction_bench/B = new(bench_turf)
	B.collector = new /obj/item/weapon/reagent_containers/glass/beaker(B)
	var/obj/item/weapon/laboratory_burner/U = new(burner_turf)
	U.reagents.add_reagent("pethanol", 5)
	sweep11_check(U.heat_bench(B) && B.heated_until > world.time && U.reagents.get_reagent_amount("pethanol") == 4, "same-floor burner heats bench and spends one fuel")
	var/obj/structure/loft/loft_burner = new(burner_turf)
	var/obj/structure/loft/loft_bench = new(bench_turf)
	loft_burner.loft_register()
	loft_bench.loft_register()
	B.storey_fitting_put(1)
	B.heated_until = 0
	sweep11_check(storey_blocks(U, B), "solid loft separates the burner and bench")
	sweep11_check(!U.heat_bench(B) && !B.heated_until && U.reagents.get_reagent_amount("pethanol") == 4, "blocked bench stays cold without spending fuel")
