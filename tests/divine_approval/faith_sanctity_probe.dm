// Isolated native smoke test for sanctity and redemption (clergy rebuild PR 8).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/faith_sanctity_probe.dm 300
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
/obj/map_metadata/faith_sanctity_probe/New()
	return
var/faith_sanctity_failures = 0
var/faith_sanctity_runtime_error = FALSE
/proc/faith_sanctity_check(condition, label)
	if (!condition)
		faith_sanctity_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	faith_sanctity_runtime_error = TRUE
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
		map = new /obj/map_metadata/faith_sanctity_probe
		Master.start_timer_loop()
		faith_sanctity_checks()
	catch(var/exception/e)
		faith_sanctity_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = faith_sanctity_failures, "runtime_error" = faith_sanctity_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/faith_sanctity_human(ckey, name, x)
	var/mob/living/human/H = new(locate(x, 5, 1))
	H.ckey = ckey
	H.real_name = name
	H.taboo_last_act_at = world.realtime // no Stain decay while the probe runs
	return H

/proc/faith_sanctity_checks()
	map.persistence = FALSE
	map.tribes = TRUE // religions are allowed
	var/god = divine_book_key("Sun Below")
	var/list/catalogue = faith_god_catalogue()
	faith_sanctity_check(catalogue["sanctified_clergy"] && catalogue["consecration"] && catalogue["redemption"], "the god's catalogue offers sanctity and redemption")
	faith_sanctity_check(god_rule_weight("consecration", list("my Grant")) == 0 && god_rule_weight("redemption", list("penance")) == 0, "settings weigh nothing towards strictness")

	var/mob/living/human/H = faith_sanctity_human("sanctityhead", "Ida Vale", 5)
	H.complete_religion_founding("Sanct Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	H.divine_patron = "Sun Below"
	var/obj/structure/altar/stone/A = new(locate(6, 6, 1))
	A.religion = "Sanct Faith"
	faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("sanctified_clergy" = list(), "redemption" = list("penance", "petition")), "published" = 1))
	faith_sanctity_check(faith_god_take_up(god, "Sanct Faith"), "the god takes up the faith")
	faith_sanctity_check(faith_redeems_by("Sanct Faith", "penance") && faith_redeems_by("Sanct Faith", "petition") && !faith_consecrated_by_god("Sanct Faith"), "the god's settings are read")

	var/mob/living/human/C = faith_sanctity_human("sanctityclergy", "Jon Reed", 6)
	C.faith_join("Sanct Faith")
	C.faith_set_rank("clergy")
	faith_sanctity_check(H.faith_sanctified(), "the head is sanctified while unstained")
	faith_sanctity_check(!C.faith_sanctified() && C.faith_sanct_blocks(TRUE), "new clergy are not sanctified and cannot act for the god")
	faith_sanctity_check(findtext(english_list(faith_god_missing("Sanct Faith", god)), "sanctified"), "the faith misses the sanctified clergy requirement")
	faith_sanctity_check(!H.faith_consecrate(C), "clergy who have not worshipped and kept a vigil cannot be consecrated")
	C.faith_sanct_days = list(1, 2, 3)
	C.faith_sanct_vigil_at = world.realtime
	faith_sanctity_check(!length(C.faith_sanct_missing()), "three days of worship and a vigil meet the steps")
	faith_sanctity_check(H.faith_consecrate(C) && C.faith_sanctified() && !C.faith_sanct_blocks(TRUE), "the head consecrates the clergy member")
	faith_sanctity_check(!findtext(english_list(faith_god_missing("Sanct Faith", god)), "sanctified"), "the requirement is met once every clergy member is sanctified")
	faith_sanctity_check(("Hear a confession" in C.faith_sanctity_options("clergy")) && ("Petition for someone" in C.faith_sanctity_options("clergy")), "sanctified clergy may hear confessions and petition")

	C.taboo_threshold_accepted("probe", 1)
	var/list/F = faith_get("Sanct Faith")
	faith_sanctity_check(!(islist(F["sanctified"]) && F["sanctified"]["sanctityclergy"]) && !C.faith_sanct_vigil_at, "accepting a taboo threshold ends sanctity")
	C.faith_sanct_vigil_at = world.realtime
	H.faith_consecrate(C)
	C.taboo_stain = 30
	faith_sanctity_check(!C.faith_sanctified(), "Stain 25 ends sanctity")
	F = faith_get("Sanct Faith")
	faith_sanctity_check(!(islist(F["sanctified"]) && F["sanctified"]["sanctityclergy"]), "and it is struck from the faith's record")
	C.taboo_stain = 0

	var/mob/living/human/M = faith_sanctity_human("sanctitymember", "Ann Moor", 7)
	M.faith_join("Sanct Faith")
	M.taboo_stain = 20
	faith_sanctity_check(faith_band_of(20) == 1 && faith_band_of(55) == 3 && faith_band_of(80) == 4, "Stain bands")
	var/list/first = faith_penance_first(3)
	faith_sanctity_check(first.len == 3 && first[1] == "worship" && first[3] == "public_rite", "the god's penance at band 3 is three acts")
	faith_sanctity_check(M.faith_prescribe(list("worship", "public_rite"), H.ckey, H.real_name) && M.faith_penance_open(), "a penance is set")
	M.faith_penance_worship(2)
	faith_sanctity_check(M.faith_penance_open() && M.taboo_stain == 20, "a small worship is not a public rite")
	M.faith_penance_worship(3)
	faith_sanctity_check(!M.faith_penance && M.taboo_stain == 0, "a finished penance lifts Stain to its floor ([M.taboo_stain])")
	M.taboo_stain = 40
	M.faith_prescribe(list("worship", "vigil"), H.ckey, H.real_name)
	M.faith_penance["until"] = world.realtime - 36000 // realtime is a float: step well past it
	faith_sanctity_check(!M.faith_penance_open() && !M.faith_penance && M.taboo_stain == 40, "a lapsed penance costs nothing and lifts nothing ([M.taboo_stain], [json_encode(M.faith_penance)])")

	var/mob/living/human/S = faith_sanctity_human("sanctitystained", "Bo Kerr", 8)
	S.faith_join("Sanct Faith")
	S.taboo_stain = 60
	var/mult = faith_stain_feed_mult("Sanct Faith")
	faith_sanctity_check(mult > 0.9 && mult < 1, "badly stained members slow the temple's feeding ([mult])")

	var/list/T = faith_sanct_travel_clean(list("days" = list(5, "x", 6), "vigil" = 10, "penance" = list("faith" = "Sanct Faith", "acts" = list("worship" = 1, "steal" = 0), "until" = 50, "by" = "sanctityhead"), "penitent" = list("faith" = "Sanct Faith", "band" = 9, "until" = 1), "penitent_used" = list(2, 7)))
	faith_sanctity_check(T["days"] ~= list(5, 6) && T["vigil"] == 10 && T["penance"]["acts"] ~= list("worship" = 1) && T["penitent"]["band"] == 4 && T["penitent_used"] ~= list(2), "travel keeps only well-formed sanctity fields")
	M.faith_prescribe(list("worship", "vigil"), H.ckey, H.real_name)
	var/list/out = M.faith_sanct_travel()
	M.faith_penance = null
	M.faith_sanct_restore(out)
	faith_sanctity_check(islist(M.faith_penance) && M.faith_penance["by"] == "sanctityhead", "a penance travels with the character")

	var/list/followers = list("a" = list("kept" = list("sanctified_clergy")), "b" = list("kept" = list(), "out" = 1))
	faith_sanctity_check(god_strictness(god, followers) == 1, "excommunicated followers do not count towards strictness")
