// Isolated native test for relics (playable gods expansion, step 5).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_relics_probe.dm 300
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
/obj/map_metadata/divine_relics_probe/New()
	return
var/divine_relics_failures = 0
var/divine_relics_runtime_error = FALSE
/proc/divine_relics_check(condition, label)
	if (!condition)
		divine_relics_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_relics_runtime_error = TRUE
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
		GLOB.nanomanager = new
		map = new /obj/map_metadata/divine_relics_probe
		Master.start_timer_loop()
		divine_relics_checks()
	catch(var/exception/e)
		divine_relics_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_relics_failures, "runtime_error" = divine_relics_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_relics_fund(god, amount)
	var/list/L = divine_reserve_load(TRUE)
	L[god] = list("charge" = amount, "fed" = 0, "day" = pantheon_today())
	account_whole_file_save(divine_reserve_path(), json_encode(L))

/proc/divine_relics_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	fdel("SQL/admins.txt")
	text2file("godplayer;God;0|||", "SQL/admins.txt")
	load_admins(TRUE)
	divine_identities = list("godplayer" = list("name" = "Pale Moon", "title" = "The Watcher"), "sunplayer" = list("name" = "Red Sun", "title" = "The Warm"))
	divine_identities_save()
	pantheon_data = null
	var/moon = divine_book_key("Pale Moon")
	pantheon_god(moon)
	pantheon_touch(moon, "godplayer")
	divine_reserve_data = null
	divine_reserve_pending = null
	approved_list = list("mira", "oren", "sela")
	approved_list_ready = TRUE
	divine_relics_check(magic_key_allowed("mira"), "the probe's followers are verified")
	divine_relics_check(findtext(divine_relic_refusal(moon), "your reserve holds less"), "an empty reserve makes nothing")
	divine_relics_fund(moon, 1000)

	pantheon_load(TRUE)["gods"][moon]["last_played"] = world.realtime
	var/sun = divine_book_key("Red Sun")
	pantheon_god(sun, TRUE)
	pantheon_touch(sun, "sunplayer")
	divine_relics_check(!!pantheon_god(sun, FALSE), "a second god stands")

	var/mob/living/human/H = new /mob/living/human(locate(5, 5, 1))
	H.real_name = "Mira"
	H.persistence_owner_ckey = "mira"
	H.divine_patron = "Pale Moon"
	human_mob_list |= H
	var/obj/item/weapon/material/hatchet/K = new(H.loc)
	var/was = K.name
	divine_relics_check(divine_relic_make_refusal(moon, H, K, "godplayer") == "they no longer hold it", "it must be in a follower's hand")
	H.put_in_hands(K)
	var/obj/item/stack/material/wood/pile = new(H.loc)
	divine_relics_check(divine_relic_item_refusal(pile) && divine_relic_item_refusal(null), "not a pile, nor nothing")
	divine_relics_check(!H.divine_relic_bearing(), "nobody bears a relic yet")
	var/before = divine_reserve_of(moon)
	divine_relics_check(divine_relic_make(moon, H, K, "Tidecutter", "godplayer"), "a relic is made ([divine_relic_make_refusal(moon, H, K, "godplayer")])")
	divine_relics_check(before - divine_reserve_of(moon) == divine_relic_cost() && pantheon_daily_count(moon, "relic") == 1, "paid from the reserve and counted")
	divine_relics_check(K.name == "Tidecutter" && K.relic_god == moon && K.relic_id, "it bears its name")
	divine_relics_check(divine_relic_make_refusal(moon, H, K, "godplayer") == "you have made a relic today already", "one a day")
	pantheon_data = null
	var/list/R = divine_relic_row(moon, K.relic_id)
	divine_relics_check(islist(R) && R["was"] == was && divine_relic_history(R) == "Held by Mira.", "its record survives a restart")
	divine_relics_check(!findtextEx(json_encode(R), "mira"), "and holds no account")

	// The bearer.
	var/list/parts = list()
	H.divine_favour_mood(parts)
	divine_relics_check(H.divine_relic_bearing() == K && parts.len == 1 && H.divine_favour_learning_m() > 1, "its bearer is favoured a little")
	H.divine_patron = "Red Sun"
	divine_relics_check(!H.divine_relic_bearing(), "not a follower of another god")
	H.divine_patron = "Pale Moon"

	// Stolen: the history and the holy war.
	var/mob/living/human/T = new /mob/living/human(locate(6, 5, 1))
	T.real_name = "Oren"
	T.persistence_owner_ckey = "oren"
	T.divine_patron = "Red Sun"
	human_mob_list |= T
	H.drop_from_inventory(K)
	divine_relics_check(!K.divine_relic_note(), "lying on the ground changes nothing")
	T.put_in_hands(K)
	divine_relics_check(K.divine_relic_carrier() == T && divine_relics_taken(sun, moon) == 0, "taken, and not yet written down")
	sleep(45)
	R = divine_relic_row(moon, K.relic_id)
	divine_relics_check(divine_relic_history(R) == "Held by Mira, then Oren." && R["holder_god"] == sun, "a few seconds later it is ([divine_relic_history(R)])")
	divine_relics_check(divine_relics_taken(sun, moon) == 1 && !divine_relics_taken(moon, moon + "x"), "it counts as taken")
	divine_relics_check(!T.divine_relic_bearing() && !H.divine_relic_bearing(), "the thief of another god gets no favour from it")
	pantheon_want_relation(moon, sun, "rival", "godplayer")
	var/list/W = divine_war_declare(sun, moon, 1, "sunplayer")
	divine_relics_check(islist(W) && divine_war_sites(W, "a") == 1 && divine_war_sites(W, "b") == 0, "an enemy's relic counts in a holy war")
	divine_war_end(W["id"], null, "time")
	var/list/L = pantheon_load(TRUE)
	W = L["wars"][1]
	divine_relics_check(W["winner"] == sun, "and decides one with no altar taken")

	// Travel keeps it whole.
	var/kind = region_travel_worn_kind(K)
	divine_relics_check(copytext(kind, 1, 6) == "item:" && findtext(kind, K.relic_id), "it travels whole")
	var/obj/item/arrived = region_travel_make_worn(kind, 1, locate(8, 8, 1))
	divine_relics_check(istype(arrived) && arrived.relic_id == K.relic_id && arrived.name == "Tidecutter" && (arrived in divine_relics_here), "and arrives a relic")
	qdel(arrived)
	divine_relics_check(!(arrived in divine_relics_here), "a destroyed relic is forgotten here")

	// Limits, letting go, off switch.
	var/list/row = L["gods"][moon]
	row["daily"] -= "relic"
	row["relics"] += list(list("id" = "b", "name" = "B"), list("id" = "c", "name" = "C"))
	pantheon_save()
	divine_relics_check(findtext(divine_relic_refusal(moon), "3 relics already"), "three at most")
	var/id = K.relic_id
	divine_relics_check(divine_relic_release(moon, id, "godplayer") && !K.relic_id && K.name == "Tidecutter" && !divine_relic_row(moon, id), "a god lets one go, and it is an ordinary object")
	K.relic_id = "gone"
	K.relic_god = moon
	K.divine_relic_note()
	divine_relics_check(!K.relic_id, "a relic let go in another land ends when it is next held")
	var/list/enabled = god_balance("enabled")
	enabled["relics"] = FALSE
	divine_relics_check(findtext(divine_relic_refusal(moon), "switched off"), "a kill switch")
	enabled["relics"] = TRUE
	map.persistence = FALSE
	map.tribes = FALSE
	divine_relics_check(findtext(divine_relic_refusal(moon), "persistent worlds"), "persistent worlds only")
