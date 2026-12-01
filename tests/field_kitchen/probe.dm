// Native probe for the field kitchen (code/modules/1713/field_kitchen.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/field_kitchen/probe.dm 300
// A fixture cannot build a full human, so cooking itself (cook_meal) is covered
// by the offline suite; this checks the firebox, capacity and batch size.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/field_kitchen_probe/New()
	return
var/fk_failures = 0
var/fk_runtime_error = FALSE
/proc/fk_check(condition, label)
	if (!condition)
		fk_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	fk_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/fk_fill(obj/structure/pot/P, count)
	for (var/i = 1, i <= count, i++)
		var/path = /obj/item/weapon/reagent_containers/food/snacks/grown/potato
		if (i % 3 == 1)
			path = /obj/item/weapon/reagent_containers/food/snacks/grown/carrot
		else if (i % 3 == 2)
			path = /obj/item/weapon/reagent_containers/food/snacks/meat
		new path(P)

/proc/fk_checks()
	var/obj/structure/pot/field_kitchen/K = new(locate(5, 5, 1))
	var/obj/structure/pot/P = new(locate(2, 2, 1))
	fk_check(!K.anchored && K.reagents.maximum_volume == 300, "a field kitchen stands on wheels and holds 300 units")
	fk_check(P.meal_batch(15) == 3, "a plain pot still serves three portions")
	fk_check(K.meal_batch(4) == 3 && K.meal_batch(15) == 9 && K.meal_batch(45) == 27 && K.meal_batch(60) == 27, "a field kitchen serves three portions per five ingredients, 3 to 27")

	// Recipe capacity: 30 ingredients are a meal in the kitchen, too many for a pot.
	K.fullness = 100
	K.state = STATE_WATER
	fk_fill(K, 30)
	P.fullness = 100
	P.state = STATE_WATER
	fk_fill(P, 30)
	fk_check(K.meal_recipe() >= 2, "a field kitchen takes 30 ingredients as one meal (quality [K.meal_recipe()])")
	fk_check(!P.meal_recipe(), "a plain pot refuses 30")

	// The firebox.
	fk_check(!K.meal_heat(), "a cold field kitchen gives no heat")
	K.fuel = 2
	K.burning = TRUE
	K.last_burn = world.time
	fk_check(K.meal_heat(), "a lit firebox heats the kettle")
	sleep(30)
	K.process()
	fk_check(K.fuel < 2 && K.fuel > 1.9, "the fire burns fuel by the minute ([K.fuel])")
	K.fuel = 0.001
	sleep(10)
	K.process()
	fk_check(!K.burning && !K.meal_heat(), "an empty firebox goes out")
	fk_check(K.overlays.len == 0, "the fire overlay is gone once it is out")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/field_kitchen_probe
	catch(var/exception/e)
		fk_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		try
			fk_checks()
		catch(var/exception/e2)
			fk_check(FALSE, "exception [e2] [e2.file]:[e2.line] [e2.desc]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fk_failures, "runtime_error" = fk_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
