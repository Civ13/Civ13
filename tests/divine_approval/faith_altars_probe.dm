// Isolated native smoke test for faith altars and worship (clergy rebuild PR 5).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_altars_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/faith_altars_probe/New()
	return
var/faith_altars_failures = 0
var/faith_altars_runtime_error = FALSE
/proc/faith_altars_check(condition, label)
	if (!condition)
		faith_altars_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	faith_altars_runtime_error = TRUE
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
		map = new /obj/map_metadata/faith_altars_probe
		Master.start_timer_loop()
		faith_altars_checks()
	catch(var/exception/e)
		faith_altars_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = faith_altars_failures, "runtime_error" = faith_altars_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/faith_altars_checks()
	map.persistence = FALSE
	map.tribes = TRUE // religions are allowed
	var/god = divine_book_key("Sun Below")
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/H = new(T)
	H.ckey = "faithaltarhead"
	H.real_name = "Ida Vale"
	H.complete_religion_founding("Altar Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	var/obj/structure/altar/stone/A = new(locate(6, 5, 1))
	A.religion = "Altar Faith"
	var/obj/structure/altar/stone/plain = new(locate(4, 5, 1))
	faith_altars_check(arcane_altar_surface(A) && arcane_altar_surface(plain), "altars are altar surfaces")
	faith_altars_check(A.arcane_altar_fixed() && !plain.arcane_altar_fixed(), "only a faith's altar is fixed to its faith")
	faith_altars_check(!A.arcane_altar_live(), "a faith with no god leaves its altar undedicated")
	faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list()))
	faith_altars_check(faith_god_take_up(god, "Altar Faith"), "the god takes up the faith")
	faith_altars_check(A.arcane_altar_live() == god && A.arcane_altar_standing() == 1 && !A.arcane_altar_by, "the faith's altar follows its god, one step up")
	// Worship feeds the emptiest tied repository of each attending follower.
	var/mob/living/human/M = new(locate(5, 6, 1))
	M.ckey = "faithaltarnovice"
	M.real_name = "Bo Reed"
	M.faith_join("Altar Faith")
	M.faith_set_rank("novice")
	M.divine_patron = "Sun Below"
	var/obj/item/full = new /obj/item/weapon/branch(locate(8, 8, 1))
	var/obj/item/empty = new /obj/item/weapon/branch(locate(8, 9, 1))
	for (var/obj/item/R in list(full, empty))
		R.magic_repo_id = R == full ? "1-100001" : "1-100002"
		R.magic_repo_tier = 1
		R.magic_repo_deity = god
		R.magic_repo_registrants = list(M.magic_key())
		magic_repo_index[R.magic_repo_id] = R
	full.magic_repo_tick()
	empty.magic_repo_tick()
	full.magic_repo_charge = 50
	empty.magic_repo_charge = 0
	M.magic_registered_repos = list("1-100001", "1-100002")
	var/list/attendees = list(M, H)
	var/fed = H.faith_god_worship(A, attendees, faith_worship_weight(list(M)))
	faith_altars_check(fed > 0 && empty.magic_repo_charge == fed && full.magic_repo_charge == 50, "worship feeds the emptiest repository ([fed])")
	faith_altars_check(faith_worship_weight(list(M)) == 2, "a novice counts double")
	faith_altars_check(M.ckey in A.arcane_altar_worshippers, "worship counts as altar worship")
	var/again = H.faith_god_worship(A, attendees, 2)
	faith_altars_check(fed + again <= 40, "a follower's worship feeds are capped each day")
	// Uplifted mood.
	faith_altars_check(M.faith_uplift() && !M.faith_uplift(), "uplifted at most once every 6 hours")
	var/list/parts = list()
	M.faith_uplift_mood(parts)
	faith_altars_check(parts["being uplifted by worship"] == 3, "uplift raises where mood settles")
	M.faith_uplifted_at = world.realtime - 72001
	parts = list()
	M.faith_uplift_mood(parts)
	faith_altars_check(!parts.len, "uplift lasts 2 hours")
	var/list/F = M.region_travel_faith()
	faith_altars_check(F["uplifted"] == M.faith_uplifted_at, "uplift travels")
	// Letting go ends the dedication.
	faith_change("Altar Faith", /proc/faith_god_set, null, "let go")
	faith_altars_check(!A.arcane_altar_live() && !A.arcane_altar_deity, "the dedication ends when the god lets the faith go")
