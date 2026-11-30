// Native probe for Greek fire (code/modules/1713/greek_fire.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/greek_fire/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 15
	maxy = 15
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/greek_fire_failures = 0
var/greek_fire_runtime_error = FALSE
/proc/greek_fire_check(condition, label)
	if (!condition)
		greek_fire_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	greek_fire_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		greek_fire_probe_run()
	catch(var/exception/e)
		greek_fire_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = greek_fire_failures, "runtime_error" = greek_fire_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/greek_fire_probe_run()
	var/turf/floor/beach/water/deep/W = locate(8, 8, 1)
	W = W.ChangeTurf(/turf/floor/beach/water/deep)
	greek_fire_check(istype(greek_fire_ignite(W), /obj/effect/fire/greek), "Greek fire burns on deep water")
	var/obj/item/weapon/greek_fire_pot/P = new(locate(3, 3, 1))
	greek_fire_check(!P.burst(), "an empty pot spreads no fire")
	var/obj/item/weapon/greek_fire_pot/filled/F = new(locate(3, 12, 1))
	greek_fire_check(F.burst() == 9, "a full pot bursts into a 3x3 sheet of fire")
	var/obj/structure/greek_fire_siphon/S = new(locate(12, 2, 1))
	S.set_dir(NORTH)
	greek_fire_check(!S.pump(null), "an empty siphon pumps nothing")
	S.reagents.add_reagent("greek_fire", 20)
	greek_fire_check(S.pump(null) == 5, "a jet of fire reaches five tiles")
	greek_fire_check(round(S.reagents.get_reagent_amount("greek_fire")) == 10, "a jet spends ten units")
	greek_fire_check(!S.pump(null), "the pump needs time to draw the next charge")
	var/datum/chemical_reaction/greek_fire/R = new
	greek_fire_check(R.required_reagents["resin"] == 2 && R.required_reagents["sulfur"] == 1 && R.result == "greek_fire", "Greek fire is mixed from resin, sulphur and charcoal")
