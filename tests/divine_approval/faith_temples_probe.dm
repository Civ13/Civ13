// Isolated native smoke test for temples (clergy rebuild PR 6).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_temples_probe.dm 300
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
/obj/map_metadata/faith_temples_probe/New()
	return
var/faith_temples_failures = 0
var/faith_temples_runtime_error = FALSE
/proc/faith_temples_check(condition, label)
	if (!condition)
		faith_temples_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	faith_temples_runtime_error = TRUE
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
		map = new /obj/map_metadata/faith_temples_probe
		Master.start_timer_loop()
		faith_temples_checks()
	catch(var/exception/e)
		faith_temples_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = faith_temples_failures, "runtime_error" = faith_temples_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/faith_temples_repo(id, god, mob/living/human/keeper, turf/T, path = /obj/item/weapon/branch)
	var/obj/R = new path(T)
	R.magic_repo_id = id
	R.magic_repo_tier = 1
	R.magic_repo_skill = 100
	R.magic_repo_deity = god
	R.magic_repo_keepers = list(keeper.magic_key())
	R.magic_repo_registrants = list(keeper.magic_key())
	magic_repo_index[id] = R
	R.magic_repo_tick()
	return R

/proc/faith_temples_checks()
	map.persistence = FALSE
	map.tribes = TRUE // religions are allowed
	var/god = divine_book_key("Sun Below")
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.ckey = "templehead"
	H.real_name = "Ida Vale"
	H.complete_religion_founding("Temple Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	H.divine_patron = "Sun Below"
	H.divine_known = list("repository")
	var/obj/structure/altar/stone/A = new(locate(6, 5, 1))
	A.religion = "Temple Faith"
	faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list()))
	faith_temples_check(faith_god_take_up(god, "Temple Faith") && A.arcane_altar_live() == god, "the god takes up the faith")
	var/obj/R = faith_temples_repo("1-200001", god, H, locate(7, 5, 1))
	var/obj/far = faith_temples_repo("1-200002", god, H, locate(11, 11, 1))
	var/list/found = H.faith_temple_candidates(A)
	faith_temples_check((R in found) && !(far in found), "only a repository near the altar can be the temple")
	faith_temples_check("Make this the faith's temple" in H.faith_temple_options(A), "the keeper is offered the temple")
	faith_temples_check(H.faith_temple_mark(A) && faith_temple_here("Temple Faith") == R && R.magic_repo_temple == "Temple Faith", "the keeper makes it the temple")
	var/list/F = faith_get("Temple Faith")
	faith_temples_check(F["temples"]["here"]["id"] == "1-200001", "the registry records the temple by land")
	faith_temples_check(!H.faith_temple_candidates(A).len || !(R in H.faith_temple_candidates(A)), "a temple is not offered again")
	faith_temples_check(faith_temple_lines("Temple Faith").len == 1, "the god sees the temple and its tier")
	// Feeds.
	R.magic_repo_charge = 0
	var/fed = faith_temple_worship(A, 4)
	faith_temples_check(fed > 0 && R.magic_repo_charge == fed, "worship feeds the temple ([fed])")
	var/obj/structure/religious/grave/G = new(locate(3, 3, 1))
	var/mob/living/human/D = new(G)
	D.religion = "Temple Faith"
	var/before = R.magic_repo_charge
	G.faith_temple_burial(H)
	faith_temples_check(R.magic_repo_charge > before && G.faith_temple_fed, "a member's burial mound feeds the temple")
	before = R.magic_repo_charge
	G.faith_temple_burial(H)
	faith_temples_check(R.magic_repo_charge == before, "a mound feeds the temple once")
	before = R.magic_repo_charge
	faith_temple_feast(H, list())
	faith_temples_check(R.magic_repo_charge > before, "a member's feast feeds the temple")
	faith_temples_check(!faith_temple_feed("Temple Faith", 10, "rite", R), "a feed never counts twice for the temple itself")
	// Forms.
	var/obj/structure/religious/totem_pole/P = new(locate(6, 6, 1))
	var/obj/structure/religious/totem_pole/P2 = new(locate(1, 11, 1))
	faith_temples_check(magic_repo_form_ceiling(P) == 5 && magic_repo_form_ceiling(P2) < 5, "a totem pole beside a faith altar holds every tier ([magic_repo_form_ceiling(P)], [magic_repo_form_ceiling(P2)])")
	// Desecration.
	var/mob/living/human/V = new(locate(6, 4, 1))
	V.ckey = "templevandal"
	R.magic_repo_charge = R.magic_repo_capacity
	before = R.magic_repo_charge
	A.faith_altar_broken(V)
	faith_temples_check(R.magic_repo_charge < before, "breaking the faith altar drains the temple")
	// Release.
	R.magic_repo_temple = null
	faith_temples_check(!faith_temple_here("Temple Faith"), "a repository no longer marked is no temple")
	F = faith_get("Temple Faith")
	faith_temples_check(!islist(F["temples"]) || !F["temples"]["here"], "the stale record is dropped")
