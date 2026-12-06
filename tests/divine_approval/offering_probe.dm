// Isolated native smoke test for the offering of the self (docs/ritual-offering-plan.md, PR 1).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/offering_probe.dm 300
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
/obj/map_metadata/offering_probe/New()
	return
var/offering_failures = 0
var/offering_runtime_error = FALSE
/proc/offering_check(condition, label)
	if (!condition)
		offering_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	offering_runtime_error = TRUE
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
		map = new /obj/map_metadata/offering_probe
		Master.start_timer_loop()
		offering_checks()
	catch(var/exception/e)
		offering_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = offering_failures, "runtime_error" = offering_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/offering_checks()
	map.persistence = TRUE
	map.recipe_books = TRUE
	shared_records.journal = null
	var/obj/structure/altar/A = new /obj/structure/altar(locate(5, 5, 1))
	A.religion = "Sunfaith"
	var/mob/living/human/H = new /mob/living/human(locate(5, 6, 1))
	H.real_name = "Mira"
	H.religion = "Sunfaith"
	H.persistence_owner_ckey = "offerprobe"
	var/mob/living/human/L = new /mob/living/human(locate(6, 6, 1))
	L.real_name = "Priest"
	L.religion = "Sunfaith"

	// Switched off by default.
	offering_balance_cache = list("enabled" = FALSE)
	offering_check(!offering_enabled(), "the rite ships switched off")
	offering_check(findtext(H.offering_refusal(), "not held"), "a switched-off rite refuses everyone")
	offering_balance_cache = list("enabled" = TRUE, "max_rank" = 5, "rank_bonus" = 0.04, "min_days" = 7, "min_hours" = 10, "min_subjects" = 15, "min_scholarship" = 50, "cooldown_days" = 14, "hurt_minutes" = 5)
	offering_check(offering_enabled(), "the config switches it on")
	offering_switch = FALSE
	offering_check(!offering_enabled(), "the staff kill switch stops it")
	offering_switch = null
	var/real_map = map
	map.persistence = FALSE
	offering_check(!offering_enabled(), "never on round maps")
	map = real_map
	map.persistence = TRUE
	offering_check(findtext(H.offering_refusal(), "verified"), "a character with no verified player can't offer")

	// Age, play time and knowledge are tracked and gated.
	var/list/K = H.offering_knowledge()
	offering_check(K[1] == 0 && K[2] == 0, "a fresh character knows nothing")
	H.known_recipe_nodes = list()
	for (var/i in 1 to 16)
		H.known_recipe_nodes += "node[i]"
	H.scholarship = list("letters" = 20, "nature" = 12.5)
	K = H.offering_knowledge()
	offering_check(K[1] == 16 && K[2] == 32.5, "subjects and scholarship are counted")

	// Revival and burial are separate checks.
	offering_check(!H.body_unrevivable() && !H.body_unburiable(), "an ordinary body can be revived and buried")
	H.offered_to_god = TRUE
	offering_check(H.body_unrevivable() && !H.body_unburiable(), "an offered body can't be revived but can be buried")
	H.offered_to_god = FALSE
	H.body_desecrated = TRUE
	offering_check(H.body_unrevivable() && H.body_unburiable(), "a desecrated body can be neither")
	H.body_desecrated = FALSE

	// Death legacy: nothing kept, marked offered, no weakness.
	H.offered_to_god = TRUE
	death_legacy_note(H, FALSE)
	var/list/record = death_legacies["offerprobe"]
	offering_check(islist(record) && record["kept"] == 0 && record["offered"] == 1 && record["weak"] == 0, "an offering keeps nothing, is marked offered and leaves no weakness")
	offering_check(!death_legacy_record("offerprobe"), "nothing is left to return to")
	H.offered_to_god = FALSE
	death_legacies -= "offerprobe"
	var/mob/living/human/S = new /mob/living/human(locate(7, 7, 1))
	S.persistence_owner_ckey = "plainprobe"
	S.died_by_own_hand = TRUE
	death_legacy_note(S, FALSE)
	record = death_legacies["plainprobe"]
	offering_check(islist(record) && record["kept"] == 0 && !record["offered"] && record["weak"] == 1, "a plain suicide keeps the weakness and is not marked offered")

	// The rite's end records the offering and the character dies of it.
	H.ckey = "offerprobe"
	offering_check(isnull(offering_since_last("offerprobe")), "no offering on record yet")
	offering_check(offering_complete(H, A, L), "the rite completes")
	offering_check(H.stat == DEAD && H.offered_to_god, "the offerer dies, marked offered")
	offering_check(islist(H.offering_memorial) && H.offering_memorial["name"] == "Mira" && H.offering_memorial["faith"] == "Sunfaith" && H.offering_memorial["account"] == burial_hash("offerprobe"), "the body carries its memorial")
	var/list/recs = offering_records("offerprobe")
	offering_check(recs.len == 1, "one offering is in the shared records")
	var/list/one = recs.len ? recs[1] : null
	var/list/rb = one ? one["body"] : null
	offering_check(islist(rb) && rb["faith"] == "Sunfaith" && rb["subjects"] == 16 && rb["character"] == "Mira", "the record says what was given")
	var/since = offering_since_last("offerprobe")
	offering_check(isnum(since) && since >= 0 && since < 60, "the account's last offering is now")
	record = death_legacies["offerprobe"]
	offering_check(islist(record) && record["offered"] == 1 && !record["kept"], "the death legacy of the rite keeps nothing")
	offering_check(H.body_unrevivable() && !H.body_unburiable(), "the offered body refuses revival and accepts burial")

	// Leader rules.
	offering_check(findtext(L.offering_leader_refusal(L), "clergy") || findtext(L.offering_leader_refusal(L), "own"), "a leader can't lead without rank or for themselves")

	// Offering rank (PR 2): one rank per offering, capped, a learning bonus.
	offering_check(offering_rank_of("offerprobe") == 1, "one offering gives rank 1")
	offering_check(offering_since_last("nobodyprobe") == null && offering_rank_of("nobodyprobe") == 0, "no offerings, no rank")
	for (var/i in 1 to 7)
		shared_records.add("rankprobe", "offering", list("at" = world.realtime, "faith" = "Sunfaith"))
	offering_check(offering_rank_of("rankprobe") == 5, "the rank stops at 5")
	var/mob/living/human/R = new /mob/living/human(locate(8, 8, 1))
	R.ckey = "rankprobe"
	offering_check(abs(R.offering_learning_m() - 1.2) < 0.001, "rank 5 learns 20% faster")
	var/mob/living/human/N = new /mob/living/human(locate(9, 9, 1))
	N.ckey = "nobodyprobe"
	offering_check(N.offering_learning_m() == 1, "no rank, no bonus")
	offering_check(abs(R.trait_scholarship_gain_mult("letters") / N.trait_scholarship_gain_mult("letters") - 1.2) < 0.001, "the bonus reaches scholarship gains")
	offering_check(abs(R.trait_skill_gain_mult("crafting") / N.trait_skill_gain_mult("crafting") - 1.2) < 0.001, "the bonus reaches skill gains")
	map.persistence = FALSE
	R.offering_rank_cached = null
	offering_check(R.offering_learning_m() == 1, "no bonus on round maps")
	map.persistence = TRUE

	// God favour (PR 3, hidden): only a god that accepts offerings gains.
	offering_check(faith_god_catalogue()["accepts_offerings"], "accepting offerings is a god requirement setting")
	faith_god_rules_cache = list()
	faith_god_rules_cache["sungod"] = faith_god_clean(list("rules" = list("accepts_offerings" = list())))
	offering_check(("accepts_offerings" in faith_god_rules_of("sungod")), "the setting survives the requirements cleaner")
	offering_check(!offering_god_accepting("Sunfaith"), "a faith with no god has no god to gain")
	offering_check(offering_god_favour(H, "Sunfaith", list(16, 32.5), "offerprobe") == 0, "nothing is fed without an accepting god")
	offering_check(offering_temple_charge(16, 32.5) == round(19.25 * magic_era_mult(), 1), "the temple charge is subjects plus scholarship over 10, by era")
	offering_check(offering_temple_charge(-5, -10) == 0, "never negative")

	// The heir (PR 4): a study blessing that travels with the faith.
	offering_balance_cache["heir_mult"] = 1.5
	N.inheritors_insight_until = world.realtime + 600
	N.offering_rank_cached = null
	offering_check(abs(N.offering_learning_m(TRUE) - 1.5) < 0.001 && N.offering_learning_m() == 1, "an heir studies 1.5 times faster, skills unchanged")
	N.inheritors_insight_until = world.realtime - 10
	offering_check(N.offering_learning_m(TRUE) == 1, "the blessing ends")
	offering_check(findtext(L.offering_heir_refusal(N), "member"), "an heir must share the faith")
	N.religion = "Sunfaith"
	N.inheritors_insight_until = world.realtime + 6000
	var/list/F = N.region_travel_faith()
	offering_check(islist(F) && F["insight"] == N.inheritors_insight_until, "the blessing rides the faith block")
	var/mob/living/human/T = new /mob/living/human(locate(10, 10, 1))
	T.region_travel_restore_faith(F)
	offering_check(T.inheritors_insight_until == N.inheritors_insight_until, "and arrives with the traveller")
	F["insight"] = "bogus"
	offering_check(!("insight" in region_travel_faith_clean(F)), "a malformed blessing is dropped")
	offering_check(isnull(offering_heir_since("nobodyprobe")), "no account was named heir yet")

	// Unwilling offerings (PR 5, hidden): double a killing, always taboo, no rank.
	var/list/sl = death_legacy_loss("sacrificed")
	var/list/pl = death_legacy_loss("player")
	offering_check(sl[2] == pl[2] * 2 && sl[4] == pl[4] * 2 && sl[1] == 0, "a sacrifice costs double a killing on return")
	offering_check(findtext(death_legacy_cause_text("sacrificed"), "against their will"), "the cause has its own words")
	offering_check(taboo_act_path("unwilling_offering") == "severed", "an unwilling offering is a Severed Thread act")
	offering_check(taboo_stance_exempt("unwilling_offering"), "no god's stance excuses it")
	var/mob/living/human/V = new /mob/living/human(locate(5, 4, 1))
	V.real_name = "Captive"
	V.ckey = "victimprobe"
	V.persistence_owner_ckey = "victimprobe"
	offering_check(!offering_helpless(V), "a free person standing is not helpless")
	V.sleeping = 10
	offering_check(offering_helpless(V), "a sleeping person is helpless")
	offering_check(findtext(N.offering_unwilling_refusal(V), "clergy"), "only clergy may offer the unwilling")
	offering_check(!offering_court_mark(V), "no death mark, no court sentence")
	offering_check(offering_unwilling_complete(V, A, L), "the unwilling offering completes")
	offering_check(V.stat == DEAD && V.offering_sacrificed && !V.offered_to_god, "the victim dies sacrificed, not offered")
	offering_check(!V.body_unrevivable() && !V.body_unburiable(), "the victim can still be revived and buried")
	offering_check(!length(offering_records("victimprobe")) && offering_rank_of("victimprobe") == 0, "an unwilling offering gives no rank")
	record = death_legacies["victimprobe"]
	offering_check(islist(record) && record["cause"] == "sacrificed" && record["kept"] == 1, "the death legacy keeps the rest, cause sacrificed")

	// Memorial funerals (PR 6): the offered body's memorial is buried, never its knowledge.
	var/obj/structure/religious/grave/G = new /obj/structure/religious/grave(locate(12, 12, 1))
	G.open = FALSE
	H.offering_memorial["faction"] = "Riverfolk"
	H.forceMove(G)
	offering_check((H in G.memorial_bodies()), "the grave holds the offered body's memorial")
	var/mob/living/human/B = new /mob/living/human(locate(12, 13, 1))
	B.ckey = "burierprobe"
	B.civilization = "Riverfolk"
	var/mob/living/human/B2 = new /mob/living/human(locate(13, 13, 1))
	B2.civilization = "Elsewhere"
	B2.ckey = "strangerprobe"
	offering_check(findtext(memorial_refusal(B2, H.offering_memorial), "faction"), "only the faction buries its own")
	offering_check(isnull(memorial_refusal(B, H.offering_memorial)), "a faction member on another account may bury it")
	offering_check(G.memorial_mark(B) == 1 && H.offering_memorial["level"] == 1 && H.offering_memorial["grave"] == "12,12,1", "filling the grave buries the memorial")
	offering_check(G.memorial_mark(B) == 0, "each memorial is buried once")
	offering_check(!length(G.memorial_rite_bodies(B)), "only clergy perform the rite")
	H.offering_memorial["level"] = 2
	H.offering_memorial["mourners"] = 3
	H.offering_memorial["rite_at"] = world.realtime
	offering_check(memorial_feast(get_turf(G)) == 0, "no feast completes a funeral on an unmarked grave")
	G.mound_raised = TRUE
	offering_check(memorial_feast(get_turf(G)) == 1 && H.offering_memorial["level"] == 3, "a feast completes the funeral")
	offering_check(H.body_unrevivable() && !death_legacy_record("offerprobe"), "nothing returns: no revival, no knowledge")
	G.memorial_examine(B)
