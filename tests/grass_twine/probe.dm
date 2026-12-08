// Run: python3 tests/ecology_spawning/run_linux.py . tests/grass_twine/probe.dm 240
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 3
	maxy = 2
	maxz = 1
	turf = /turf
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/grass_twine_fixture/New()
	species = new /datum/species/human
	icon_update = FALSE
	return

var/twine_checks = 0
var/twine_runtime_error = FALSE

/proc/twine_check(condition, label)
	twine_checks++
	if (!condition)
		throw EXCEPTION(label)
	world.log << "PASS: [label]"

/world/Error(exception/e)
	twine_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	var/failures = 0
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		var/turf/site = locate(1, 1, 1)
		var/mob/living/human/grass_twine_fixture/H = new(site)
		H.hand = TRUE
		var/obj/item/stack/grass_cuttings/grass = new(H, 6, FALSE)
		var/obj/item/stack/crude_twine/bundle = new(H, 4, FALSE)
		H.l_hand = grass
		H.r_hand = bundle
		grass.attack_self(H)
		twine_check(grass.amount == 4 && bundle.amount == 5 && H.r_hand == bundle && !(locate(/obj/item/stack/crude_twine) in site), "twisting adds one binding to the held bundle and consumes two cuttings")
		bundle.amount = bundle.max_amount
		grass.attack_self(H)
		var/obj/item/stack/crude_twine/spill = locate() in site
		twine_check(grass.amount == 2 && bundle.amount == bundle.max_amount && H.r_hand == bundle && spill?.amount == 1, "a full held bundle leaves exactly one new binding on the ground")
		qdel(spill)
		bundle.amount = 3
		grass.attack_self(H)
		twine_check(QDELETED(grass) && bundle.amount == 4 && !(locate(/obj/item/stack/crude_twine) in site), "the last two cuttings add one binding without spilling")
	catch(var/exception/e)
		failures++
		world.log << "FAIL: [e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = twine_checks, "failures" = failures, "runtime_error" = twine_runtime_error)), "result.json")
	del(world)
