// Isolated native smoke test for houses of worship and faith points (clergy rebuild PR 10).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_houses_probe.dm 300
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
/obj/map_metadata/faith_houses_probe/New()
	return
var/faith_houses_failures = 0
var/faith_houses_runtime_error = FALSE
/proc/faith_houses_check(condition, label)
	if (!condition)
		faith_houses_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	faith_houses_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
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
		map = new /obj/map_metadata/faith_houses_probe
		Master.start_timer_loop()
		faith_houses_checks()
	catch(var/exception/e)
		faith_houses_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = faith_houses_failures, "runtime_error" = faith_houses_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/faith_houses_checks()
	map.persistence = FALSE
	map.tribes = TRUE // religions are allowed
	var/mob/living/human/H = new(locate(3, 3, 1))
	H.ckey = "househead"
	H.real_name = "Ida Vale"
	H.complete_religion_founding("House Faith", null, "Priests", "Sun", "#000000", "#FFFFFF")
	// A 5x5 room under a roof, walled in rough stone, with the altar in the middle.
	for (var/turf/T in block(locate(7, 7, 1), locate(13, 13, 1)))
		if (T.x == 7 || T.x == 13 || T.y == 7 || T.y == 13)
			new /obj/covers/stone_wall(T)
		else
			new /obj/roof(T)
	var/obj/structure/altar/stone/A = new(locate(10, 10, 1))
	A.religion = "House Faith"
	var/list/S = faith_house_survey(A)
	faith_houses_check(S["size"] == 25, "the house is the roofed floor inside its walls ([S["size"]])")
	faith_houses_check(S["quality"] > 1 && S["quality"] < 2, "stone walls and earth floors give middling quality ([S["quality"]])")
	faith_houses_check(faith_house_grade_of_score(S["score"]) == 0, "a small stone room is a shrine ([S["score"]])")
	var/obj/structure/altar/stone/open = new(locate(4, 17, 1))
	open.religion = "House Faith"
	var/list/O = faith_house_survey(open)
	faith_houses_check(O["size"] == 49, "an altar in the open takes its precinct ([O["size"]])")
	faith_houses_check(faith_house_record(A, TRUE) && faith_house_grade("House Faith") == 0, "the house is recorded and the faith has a grade")
	faith_houses_check(faith_house_at("House Faith", locate(9, 9, 1)) && !faith_house_at("House Faith", locate(2, 2, 1)), "the house knows its bounds")
	var/list/F = faith_get("House Faith")
	var/key = faith_house_key(A)
	var/list/row = F["houses"][key]
	row = row.Copy()
	row["score"] = 30
	faith_change("House Faith", /proc/faith_house_set, key, row)
	faith_houses_check(faith_house_grade("House Faith") == 2, "a church grade is shared through the faith record")
	faith_houses_check(H.faith_uplift_length(72000) == 108000, "worship uplifts for longer in a church")
	var/list/parts = list()
	H.faith_pride_mood(parts)
	faith_houses_check(parts.len == 1 && parts[parts[1]] == 2, "every member takes pride in the church")
	row["tended"] = world.realtime - 12096000 - 36000
	faith_change("House Faith", /proc/faith_house_set, key, row)
	faith_houses_check(faith_house_grade("House Faith") == 1, "a neglected house counts one grade lower")

	faith_houses_check(H.faith_points_add(5, null) == 5 && H.faith_points_now() == 5, "points are earned")
	faith_houses_check(H.faith_points_add(30, null) == 15 && H.faith_points_now() == 20, "at most 20 a day")
	H.faith_points["today"] = 0
	faith_houses_check(H.faith_points_add(1, null, "b:here:9,9,1") == 1 && !H.faith_points_add(1, null, "b:here:9,9,1"), "a tile credits once")
	H.faith_points["today"] = 0
	var/obj/covers/stone_wall/W = new(locate(11, 11, 1))
	var/got = faith_house_built(H, W)
	faith_houses_check(got == 2 && W.faith_credit_by == "househead", "building in stone on the house earns its tier ([got])")
	var/before = H.faith_points_now()
	qdel(W)
	faith_houses_check(H.faith_points_now() == before - 2, "taking the piece down takes the points back")
	faith_houses_check(faith_points_title(49) == null && faith_points_title(50) == "Benefactor" && faith_points_title(500) == "Pillar of the faith", "roster titles")
	H.faith_points["points"] = 100
	faith_houses_check(H.faith_points_gift_mult() == 1.04, "a follower's own gifts rise with their points")
	var/list/T = faith_points_clean(list("faith" = "House Faith", "points" = 12, "tiles" = list("b:here:1,1,1" = world.realtime, "old" = 1)))
	faith_houses_check(T["points"] == 12 && T["tiles"].len == 1, "points travel, and stale tile credits are dropped")
	H.faith_points = list("faith" = "Other Faith", "points" = 300)
	faith_houses_check(H.faith_points_now() == 0, "points of another faith are frozen")
