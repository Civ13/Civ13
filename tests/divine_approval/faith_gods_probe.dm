// Isolated native smoke test for gods taking up faiths (clergy rebuild PR 4).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_gods_probe.dm 300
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
/obj/map_metadata/faith_gods_probe/New()
	return
var/faith_gods_failures = 0
var/faith_gods_runtime_error = FALSE
/proc/faith_gods_check(condition, label)
	if (!condition)
		faith_gods_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	faith_gods_runtime_error = TRUE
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
		map = new /obj/map_metadata/faith_gods_probe
		Master.start_timer_loop()
		faith_gods_checks()
	catch(var/exception/e)
		faith_gods_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = faith_gods_failures, "runtime_error" = faith_gods_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/faith_gods_checks()
	map.persistence = FALSE
	map.tribes = TRUE // religions are allowed
	var/god = divine_book_key("Sun Below")
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/H = new(T)
	H.ckey = "faithgodhead"
	H.real_name = "Ida Vale"
	H.complete_religion_founding("Probe Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	faith_gods_check(H.religious_leader && !faith_god_of("Probe Faith"), "a new faith has no god")
	faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("traditions" = list("Priests"))))
	faith_gods_check(!faith_god_take_up(god, "Probe Faith") && !faith_god_of("Probe Faith"), "a faith that misses a requirement is refused")
	faith_gods_check(findtext(english_list(faith_god_missing("Probe Faith", god)), "tradition"), "the refusal lists what is missing")
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("traditions" = list("Shamans", "Priests"), "bogus" = list(1))))
	faith_gods_check(!("bogus" in faith_god_rules_of(god)), "rules outside the catalogue are dropped")
	faith_gods_check(faith_god_take_up(god, "Probe Faith") && faith_god_of("Probe Faith") == god, "a complying faith is taken up")
	// The god tightens its rules: 3 days of grace, then the faith is dropped.
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("traditions" = list("Shamans"), "head_follower" = list())))
	faith_gods_check(faith_god_check("Probe Faith").len == 1 && faith_god_of("Probe Faith") == god, "a faith out of compliance keeps its god through the grace")
	var/list/F = faith_get("Probe Faith")
	faith_gods_check(isnum(F["grace_from"]) && islist(F["missing"]), "the grace is recorded")
	H.divine_patron = "Sun Below"
	faith_gods_check(!faith_god_check("Probe Faith").len, "complying again ends the grace")
	F = faith_get("Probe Faith")
	faith_gods_check(!("grace_from" in F), "the grace mark is cleared")
	H.divine_patron = null
	faith_god_check("Probe Faith")
	faith_change("Probe Faith", /proc/faith_gods_age_grace)
	faith_god_check("Probe Faith")
	faith_gods_check(!faith_god_of("Probe Faith"), "after 3 days of grace the faith is dropped")
	// Taken up again; a follower who leaves has their gifts fall dormant.
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("traditions" = list("Shamans"))))
	faith_gods_check(faith_god_take_up(god, "Probe Faith"), "a dropped faith can be taken up again at once")
	var/mob/living/human/M = new(T)
	M.ckey = "faithgodmember"
	M.real_name = "Bo Reed"
	M.divine_patron = "Sun Below"
	M.divine_known = list()
	M.faith_join("Probe Faith")
	M.complete_religion_leave()
	faith_gods_check(M.faith_god_dormant() && M.faith_dormant_of == god, "leaving the god's faith makes the gifts dormant")
	faith_gods_check(findtext(M.divine_problem("mercy"), "silent") && !findtext(M.divine_problem() || "", "silent"), "casting is refused while dormant, renouncing is not")
	M.faith_join("Probe Faith")
	faith_gods_check(!M.faith_god_dormant(), "rejoining wakes them")
	M.complete_religion_leave()
	M.divine_joined(god)
	faith_gods_check(!M.faith_god_dormant(), "any god taking them in wakes them")
	// Rank rows in the god's policy.
	M.faith_join("Probe Faith")
	var/list/L = divine_permissions_load()
	L[god] = list("rank:member" = divine_permissions_clean_row(list("modes" = list("mercy" = "ask"), "teach" = list("affliction", "omen"))))
	faith_gods_check(M.divine_default_mode("mercy", god) == "ask" && M.divine_default_mode("affliction", god) == "free", "the member rank row sets the default modes")
	faith_gods_check(L[god]["rank:member"]["teach"].len == 1, "omen is never taught by rank")
	// The registry keeps the god fields; the payload carries dormancy.
	var/list/again = faith_clean(faith_get("Probe Faith"), "Probe Faith")
	faith_gods_check(again["god"] == god && isnum(again["god_since"]), "the god survives a clean")
	M.faith_dormant_of = god
	var/list/D = M.region_travel_divine()
	faith_gods_check(D && D["faith_dormant"] == god, "dormancy travels")
	// Review fixes: a blank title restores the default; the head observation is only of that head.
	faith_change("Probe Faith", /proc/faith_set_title, "clergy", "Seer")
	faith_change("Probe Faith", /proc/faith_set_title, "clergy", "")
	var/list/titled = faith_get("Probe Faith")
	faith_gods_check(!islist(titled["titles"]) || !("clergy" in titled["titles"]), "a blank rank title restores the tradition's own")
	faith_change("Probe Faith", /proc/faith_god_head_note, god)
	titled = faith_get("Probe Faith")
	faith_gods_check(titled["head_follows_of"] == titled["head"], "the head observation names its head")
	titled["head"] = "someoneelse"
	faith_gods_check(!faith_god_head_follows(titled, god), "a new head does not inherit the old head's observation")
	// Letting go.
	faith_change("Probe Faith", /proc/faith_god_set, null, "let go")
	faith_gods_check(!faith_god_of("Probe Faith"), "a god lets a faith go")

/proc/faith_gods_age_grace(list/F)
	F["grace_from"] -= 864000 * 4
	return TRUE
