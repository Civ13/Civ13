// A plain tool survives its first job: sawing logs broke every saw after one log.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/tool_materials/first_wear_probe.dm
/world
	maxx = 3
	maxy = 1
	maxz = 1
	turf = /turf/floor/plating

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/first_wear_runtime_error = null
/world/Error(exception/e)
	first_wear_runtime_error = "[e] [e.file]:[e.line]"
	world.log << "runtime error [first_wear_runtime_error]"

/proc/first_wear_check(condition, label)
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition ? 0 : 1

/obj/map_metadata/first_wear_fixture/New()
	map = src

/obj/map_metadata/first_wear_fixture/book_research_enabled()
	return TRUE

// No start-up, skills or inventory: the test is about the saw.
/mob/living/human/first_wear_tester/New()
	return

/mob/living/human/first_wear_tester/getStatCoeff(statname)
	return 60 // a log takes a tick

/obj/item/stack/material/wood/first_wear/log_cutting_valid(obj/item/tool, mob/living/human/user, atom/source_loc, turf/site, cost)
	return !QDELETED(tool) && tool.loc == user && amount >= cost

/world/New()
	OpenPort("none")
	sleep(1)
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	populate_material_list()
	new /obj/map_metadata/first_wear_fixture
	var/failures = 0
	var/turf/site = locate(2, 1, 1)
	var/mob/living/human/first_wear_tester/H = new(site)
	for (var/material_name in list("iron", "steel", "bronze", "copper"))
		var/obj/item/weapon/saw/S = new(H)
		S.set_tool_material(material_name)
		failures += first_wear_check(S.tool_material == material_name && isnull(S.health), "a new [material_name] saw has no health yet")
		var/obj/item/stack/material/wood/first_wear/logs = new(site)
		logs.amount = 6
		var/cut = 0
		for (var/i in 1 to 5)
			if (!QDELETED(S) && logs.cut_logs(S, H))
				cut++
		failures += first_wear_check(cut == 5 && !QDELETED(S), "[material_name] saw cuts five logs in a row (cut [cut], health [S.health]/[S.maxhealth])")
		failures += first_wear_check(S.wear_fraction() > 0.95 && S.wear_fraction() < 1, "[material_name] saw is a little worn")
		if (!QDELETED(S))
			S.health = 0.1
			logs.cut_logs(S, H)
		failures += first_wear_check(QDELETED(S), "a worn-out [material_name] saw breaks")
		qdel(logs)

	// Any plain tool, by any job that wears it.
	var/plain = 0
	for (var/path in typesof(/obj/item))
		var/obj/item/kind = path
		if (!initial(kind.tool_noun))
			continue
		plain++
		var/obj/item/I = new path(site)
		tool_apply_work_wear(I, 1)
		if (QDELETED(I) || I.health <= 0)
			failures += first_wear_check(FALSE, "[path] survives its first job")
		if (!QDELETED(I))
			qdel(I)
	failures += first_wear_check(plain >= 12, "tried [plain] kinds of plain tool")

	// Something without health that is no plain tool stays without it.
	var/obj/item/weapon/horn/other = new(site)
	other.apply_wear(1, WEAR_WORK)
	failures += first_wear_check(isnull(other.health) && !QDELETED(other), "an item without health does not wear")
	text2file(json_encode(list("failures" = failures, "runtime_error" = first_wear_runtime_error)), "result.json")
	del(world)
