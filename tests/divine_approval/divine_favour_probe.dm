// Isolated native smoke test for the divine reserve and favour (staff gods plan PR 3).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_favour_probe.dm 300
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
/obj/map_metadata/divine_favour_probe/New()
	return
var/divine_favour_failures = 0
var/divine_favour_runtime_error = FALSE
/proc/divine_favour_check(condition, label)
	if (!condition)
		divine_favour_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_favour_runtime_error = TRUE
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
		map = new /obj/map_metadata/divine_favour_probe
		Master.start_timer_loop()
		divine_favour_checks()
	catch(var/exception/e)
		divine_favour_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_favour_failures, "runtime_error" = divine_favour_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_favour_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	new /datum/admins("Host", R_ADMIN, "sunplayer")
	new /datum/admins("Host", R_ADMIN, "moonplayer")
	divine_identities = list("sunplayer" = list("name" = "Sun Below", "title" = "The Deep"), "moonplayer" = list("name" = "Moon Above", "title" = "The High"))
	divine_identities_save()
	pantheon_data = null
	var/sun = divine_book_key("Sun Below")
	pantheon_god(sun)
	pantheon_touch(sun, "sunplayer")
	var/moon = divine_book_key("Moon Above")
	pantheon_god(moon)
	approved_list = list("p1", "p2", "p3")
	approved_list_ready = TRUE
	divine_favour_check(god_feature_enabled("favour") && god_balance_num("reserve_daily", 0) == 1000 && god_balance_num("reserve_share", 0) == 0.2, "balance file: favour on, 1000 a day, 20% share")
	var/list/T = divine_favour_tiers()
	divine_favour_check(T.len == 4 && T[1]["cost"] == 25 && T[2]["cost"] == 75 && T[3]["cost"] == 200 && T[4]["cost"] == 500, "four tiers at 25/75/200/500")
	divine_favour_check(divine_favour_name(3, -1) == "High disfavour", "disfavour names mirror favour")
	// Reserve.
	fdel(divine_reserve_path())
	divine_reserve_data = null
	divine_reserve_pending = null
	divine_favour_check(divine_reserve_of(sun) == 0, "an empty reserve")
	divine_reserve_feed(sun, 300)
	divine_favour_check(divine_reserve_of(sun) == 300, "a feed lands in the reserve")
	divine_reserve_feed(sun, 5000)
	divine_favour_check(divine_reserve_of(sun) == 1000, "the daily cap holds feeds to 1000")
	divine_reserve_feed(sun, 50)
	divine_favour_check(divine_reserve_of(sun) == 1000, "nothing more today")
	var/list/L = divine_reserve_load(TRUE)
	L[sun]["day"] = round(world.realtime / 864000) - 1
	account_whole_file_save(divine_reserve_path(), json_encode(L))
	divine_reserve_data = null
	divine_reserve_feed(sun, 5000)
	divine_favour_check(divine_reserve_of(sun) == 2000, "a new day feeds again, up to capacity 2000")
	divine_reserve_data = null
	divine_favour_check(divine_reserve_of(sun) == 2000, "the reserve is saved")
	divine_favour_check(!divine_reserve_spend(sun, 5000, "sunplayer", "test", null) && divine_reserve_of(sun) == 2000, "a spend larger than the reserve takes nothing")
	divine_favour_check(divine_reserve_spend(sun, 100, "sunplayer", "test", null) && divine_reserve_of(sun) == 1900, "a spend takes from the reserve")
	divine_favour_check(divine_reserve_move(sun, moon, 0.1, "sunplayer") == 190 && divine_reserve_of(sun) == 1710 && divine_reserve_of(moon) == 190, "10% moves to another god")
	divine_favour_check(pantheon_fall(moon, "sunplayer") && pantheon_god_fallen(moon), "the god falls ([pantheon_status(moon)])")
	divine_favour_check(!divine_reserve_feed(moon, 50), "a fallen god takes no feeds")
	pantheon_restore(moon, "sunplayer")
	// Temple share.
	var/obj/R = new /obj/item/weapon/branch(locate(2, 2, 1))
	R.magic_repo_deity = sun
	R.magic_repo_temple = "Sun Faith"
	L = divine_reserve_load(TRUE)
	L[sun]["fed"] = 0
	account_whole_file_save(divine_reserve_path(), json_encode(L))
	divine_reserve_data = null
	var/before = divine_reserve_of(sun)
	divine_reserve_from_temple(R, 100)
	divine_favour_check(divine_reserve_of(sun) - before == 20, "a temple gives 20% of what it takes in")
	R.magic_repo_temple = null
	divine_favour_check(!divine_reserve_from_temple(R, 100), "a repository that is not a temple gives nothing")
	// Offerings.
	var/obj/item/stack/material/gold/G = new(locate(3, 3, 1))
	G.amount = 3
	divine_favour_check(divine_offering_value(G) == 15, "gold is worth 5 a sheet")
	var/obj/item/stack/money/goldcoin/C = new(locate(3, 3, 1))
	C.amount = 10
	divine_favour_check(divine_offering_value(C) == C.value * 10 && C.value > 0, "metal coins by metal content")
	var/obj/item/stack/money/dollar/D = new(locate(3, 3, 1))
	divine_favour_check(divine_offering_value(D) == 0, "paper or trade money is no offering")
	var/obj/item/weapon/branch/stick = new(locate(3, 3, 1))
	divine_favour_check(divine_offering_value(stick) == 0, "a stick is worth nothing")
	// Favour.
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.ckey = "p1"
	H.real_name = "Ida"
	divine_favour_check(divine_favour_refusal(sun, H, 1, "sunplayer") == null, "a verified mortal may be favoured")
	divine_favour_check(divine_favour_refusal(sun, H, -1, "sunplayer") != null, "a stranger may not be cursed")
	var/mob/living/human/U = new(locate(6, 5, 1))
	U.ckey = "unverified"
	divine_favour_check(divine_favour_refusal(sun, U, 1, "sunplayer") == "they are not Discord-verified", "unverified players are refused")
	divine_favour_check(divine_favour_refusal(sun, H, 1, "p1") == "that is your own character", "never a god's own character")
	H.justice_custody_kind = "holding"
	divine_favour_check(divine_favour_refusal(sun, H, 1, "sunplayer") == "they are in custody", "never anyone in custody")
	H.justice_custody_kind = null
	var/stat_before = H.getStat("strength")
	before = divine_reserve_of(sun)
	divine_favour_check(divine_favour_lay(sun, H, 1, 1, "sunplayer") && H.divine_favour_tier(1) == 1, "favour is laid")
	divine_favour_check(before - divine_reserve_of(sun) == round(magic_era_cost(25)), "and paid from the reserve")
	var/list/parts = list()
	H.divine_favour_mood(parts)
	divine_favour_check(parts["a strange good fortune"] >= 1, "favour lifts mood")
	divine_favour_check(H.divine_favour_learning_m() == 1 && H.divine_favour_damage_m() == 1 && H.getStat("strength") == stat_before, "tier 1 gives only mood")
	divine_favour_check(divine_favour_refusal(sun, H, 1, "sunplayer") == "they already carry a favour", "one favour at a time")
	divine_favour_check(H.divine_favour_lift(sun, "sunplayer") && !H.divine_favour_now(), "a god can lift its favour")
	divine_favour_check(divine_favour_lay(sun, H, 4, 1, "sunplayer"), "true favour is laid")
	divine_favour_check(H.divine_favour_learning_m() > 1 && H.divine_favour_hunger_m() < 1 && H.divine_favour_damage_m() < 1, "true favour: learning, hunger, damage")
	divine_favour_check(H.getStat("strength") > stat_before, "true favour raises stats")
	divine_favour_check(pantheon_daily_count(sun, "favour_high") == 1, "a high favour counts toward today's 3")
	var/list/carried = divine_favour_clean(H.divine_favour)
	divine_favour_check(islist(carried) && carried["tier"] == 4 && carried["god"] == sun, "favour travels between regions")
	divine_favour_check(!divine_favour_clean(list("god" = sun, "tier" = 2, "sign" = 1, "until" = world.realtime - 10)), "a passed favour does not travel")
	H.divine_favour["until"] = world.realtime - 1
	divine_favour_check(!H.divine_favour_now() && H.getStat("strength") == stat_before, "favour passes when its time is up")
	// Disfavour only on its own.
	H.divine_patron = "Sun Below"
	divine_favour_check(divine_favour_refusal(sun, H, -1, "sunplayer") == null, "a god may curse its own follower")
	divine_favour_check(divine_favour_refusal(moon, H, -1, "sunplayer") != null, "but not another god's")
	H.divine_patron = null
	H.divine_renounced_by = sun
	divine_favour_check(divine_favour_refusal(sun, H, -1, "sunplayer") == null, "or one it renounced")
	divine_favour_check(divine_favour_lay(sun, H, 3, -1, "sunplayer") && H.divine_favour_damage_m() > 1 && H.divine_favour_hunger_m() > 1, "high disfavour: more hunger and damage")
	H.divine_favour = null
	// Daily high cap and a short reserve.
	divine_favour_check(pantheon_daily_count(sun, "favour_high") == 2, "high disfavour counts toward the same 3")
	divine_favour_check(divine_favour_lay(sun, H, 3, 1, "sunplayer"), "third high favour or disfavour")
	H.divine_favour = null
	divine_favour_check(!divine_favour_lay(sun, H, 3, 1, "sunplayer") && divine_favour_lay(sun, H, 2, 1, "sunplayer"), "no fourth high today, but lower tiers still work")
	H.divine_favour = null
	L = divine_reserve_load(TRUE)
	L[sun]["charge"] = 1
	account_whole_file_save(divine_reserve_path(), json_encode(L))
	divine_reserve_data = null
	divine_favour_check(!divine_favour_lay(sun, H, 1, 1, "sunplayer") && !H.divine_favour, "nothing laid on a short reserve")
	map.persistence = FALSE
	divine_favour_check(divine_favour_refusal(sun, H, 1, "sunplayer") != null, "persistent worlds only")
