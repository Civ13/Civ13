// Native probe: area effects across storeys (mood_tame_animal_near in mood_living.dm,
// acquire_nearby_disease storey gate in severe_disease.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_area_effects/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 24
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/scn_probe/New()
	return
/mob/living/human/scn_fixture/New()
	return
/mob/living/human/scn_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/scn_fixture/update_icons()
	return
/mob/living/human/scn_fixture/regenerate_icons()
	return
var/scn_failures = 0
var/scn_runtime_error = FALSE
/proc/scn_check(condition, label)
	if (!condition)
		scn_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	scn_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/scn_probe
		scn_checks()
	catch(var/exception/e)
		scn_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = scn_failures, "runtime_error" = scn_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/scn_human(x, y)
	var/mob/living/human/scn_fixture/H = new
	H.loc = locate(x, y, 1)
	return H

/proc/scn_piece(x, y, storey, type = /obj/structure/loft)
	var/obj/structure/loft/L = new type(locate(x, y, 1))
	L.storey = storey
	if (!(L in loft_pieces))
		L.loft_register()
	return L

/mob/living/simple_animal/scn_pet
	domesticable = TRUE
	wild = FALSE
/mob/living/simple_animal/scn_pet/New()
	return
/mob/living/simple_animal/scn_pet/Life()
	return

/proc/scn_checks()
	// Loft boards at (5,5) storey 1; open loft floor at (6,5) beside it.
	var/obj/structure/loft/F = scn_piece(5, 5, 1)
	var/mob/living/human/up = scn_human(5, 5)
	up.loft_floor = F
	var/mob/living/simple_animal/scn_pet/P = new
	P.loc = locate(5, 5, 1)
	scn_check(!up.mood_tame_animal_near(), "pet_under_boards_no_comfort")
	P.loc = locate(6, 5, 1)
	scn_check(up.mood_tame_animal_near(), "pet_below_open_loft_floor_comforts")
	var/mob/living/human/down = scn_human(5, 5)
	P.loc = locate(5, 5, 1)
	scn_check(down.mood_tame_animal_near(), "pet_same_storey_comforts")
	P.loft_floor = F
	scn_check(up.mood_tame_animal_near(), "pet_on_loft_comforts_loft")
	scn_check(!down.mood_tame_animal_near(), "pet_on_loft_no_comfort_below")
	// Contagion: a dead plague victim on the loft boards over a healthy person.
	var/mob/living/human/sick = scn_human(5, 5)
	sick.loft_floor = F
	sick.disease = TRUE
	sick.disease_type = "plague"
	sick.stat = DEAD
	var/caught = 0
	for (var/i = 1 to 300)
		down.disease = FALSE
		down.acquire_nearby_disease()
		if (down.disease)
			caught++
	scn_check(caught == 0, "plague_blocked_by_boards")
