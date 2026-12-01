// Isolated native smoke test for religion, divine and taboo state carried between regions.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/travel_faith_probe.dm 300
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
/obj/map_metadata/travel_faith_probe/New()
	return
var/travel_faith_failures = 0
var/travel_faith_runtime_error = FALSE
/proc/travel_faith_check(condition, label)
	if (!condition)
		travel_faith_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	travel_faith_runtime_error = TRUE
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
		map = new /obj/map_metadata/travel_faith_probe
		Master.start_timer_loop()
		travel_faith_checks()
	catch(var/exception/e)
		travel_faith_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = travel_faith_failures, "runtime_error" = travel_faith_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/travel_faith_checks()
	map.persistence = FALSE
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/H = new(T)
	H.persistence_owner_ckey = "faithtest"
	H.real_name = "Ada Marsh"
	H.gender = FEMALE
	H.age = 30
	var/list/plain = json_decode(H.region_travel_payload(list()))
	travel_faith_check(!("faith" in plain) && !("divine" in plain), "a character with no faith or god carries neither block")
	faith_register("Order of the Ash", "Knowledge", "Monks", "Tree", "#112233", "#AABBCC", H)
	H.religion = "Order of the Ash"
	H.religion_type = "Knowledge"
	H.religion_style = "Monks"
	H.religious_clergy = "Monks"
	H.religious_leader = TRUE
	H.religious_title = "Father"
	H.divine_patron = "The Ember"
	H.divine_known = list("mercy", "omen", "not a prayer")
	H.divine_slot_spent = TRUE
	H.divine_ask = list("omen")
	H.divine_joined_at = 3000
	H.divine_policy_version = 4
	H.taboo_acts = list("open_grave" = 2, "not an act" = 5)
	H.taboo_seen = list("grave|1,2,3", "grave|4,5,6")
	H.taboo_titles = list("first_grave", "not a title")
	H.taboo_stain = 15
	H.taboo_last_act_at = 6000
	H.taboo_stain_by = list("ckey" = "SomeVictim", "act" = "desecrate_dead", "at" = 7000)
	H.divine_spent_realtime = 5000
	H.arcane_renounced = TRUE
	H.arcane_apostate_of = "the old flame"
	H.arcane_apostate_at = 4000
	H.arcane_apostate_uses = list("mercy" = 3)
	H.arcane_apostate_fades = list("mercy" = 9000)
	H.arcane_gathers_spent = 2
	H.arcane_gathers_since = 4500
	H.arcane_communed_at = 4600
	H.heteromorph_id = "dragonoid"
	H.heteromorph_colour = "ash"
	H.heteromorph_granted_by = "somestaff"
	H.heteromorph_cooldown_until = 7000
	// A shrine left standing at home, and a worn repository carried along.
	var/obj/item/shrine = new /obj/item/weapon/branch(locate(7, 7, 1))
	shrine.magic_repo_id = "1-111111"
	shrine.magic_repo_tier = 2
	magic_repo_index["1-111111"] = shrine
	shrine.magic_repo_check_home()
	travel_faith_check(shrine.magic_repo_home_land == "gaia" && !shrine.magic_repo_astray, "a shrine's home records its land")
	var/obj/item/worn = new /obj/item/weapon/branch(H)
	worn.magic_repo_id = "3-333333"
	worn.magic_repo_tier = 1
	magic_repo_index["3-333333"] = worn
	var/obj/item/stone = new /obj/item/weapon/branch(locate(8, 8, 1))
	worn.magic_repo_targets = list("t:5,5,1" = "faithtest|1|a place", "[magic_tie_key(stone)]" = "faithtest|1|a stone")
	worn.before_save()
	travel_faith_check(worn.magic_repo_target_lands["t:5,5,1"] == "gaia" && worn.magic_repo_target_lands["m:[stone.magic_tie_id]"] == "gaia", "a save marks a repository's ties with the land their targets are in")
	H.magic_tie_id = "tie-of-ada"
	shrine.magic_repo_targets = list("m:tie-of-ada" = "faithtest|1|Ada")
	H.magic_kept_repos = list("1-111111", "3-333333")
	H.magic_registered_repos = list("1-111111", "2-222222")
	H.arcane_altar_spots = list("3,3,1")
	var/payload = H.region_travel_payload(list())
	travel_faith_check(H.magic_kept_repos.len == 2 && !H.magic_elsewhere && !H.magic_repo_lands, "building a payload leaves the traveller unchanged")
	travel_faith_check(shrine.magic_repo_target_lands["m:tie-of-ada"] == "away", "ties on a person who leaves wait for their return")
	var/list/decoded = region_travel_decode(payload)
	travel_faith_check(islist(decoded) && islist(decoded["faith"]) && islist(decoded["divine"]), "faith and divine blocks ride the travel wire format")
	travel_faith_check(decoded && decoded["faith"]["rank"] == "head", "the faith rank rides along")
	travel_faith_check(decoded && decoded["divine"]["repo_lands"]["1-111111"] == "gaia" && decoded["divine"]["repo_lands"]["3-333333"] == "carried", "kept repositories travel with where they are")
	travel_faith_check(decoded && !("not a prayer" in decoded["divine"]["known"]), "an invocation this world does not know is dropped")
	// Arrive in another land that has never heard of the faith; the shrine and
	// the stone stay behind, the worn repository arrives with the character.
	faith_registry_cache = list() // a land with its own registry, which never heard of the faith
	magic_repo_index -= "1-111111"
	magic_repo_index -= "3-333333"
	magic_tie_index -= stone.magic_tie_id
	stone.magic_tie_id = null
	shard_group.enabled = TRUE
	shard_group.region = "atlantic"
	var/mob/living/human/A = decoded ? region_travel_build(decoded, T) : null
	travel_faith_check(A && A.religion == "Order of the Ash" && A.religion_type == "Knowledge" && A.religion_style == "Monks" && A.religious_clergy == "Monks" && A.religious_leader && A.religious_title == "Father", "the religion, clergy rank and title arrive")
	var/list/row = faith_get("Order of the Ash")
	travel_faith_check(islist(row) && row["symbol"] == "Tree" && row["color1"] == "#112233" && row["style"] == "Monks" && row["focus"] == "Knowledge", "a land that never heard of the faith learns it from the traveller")
	travel_faith_check(A && A.divine_patron == "The Ember" && ("mercy" in A.divine_known) && ("omen" in A.divine_known) && A.divine_slot_spent && A.divine_spent_realtime == 5000, "the patron, taught invocations and spent slot arrive")
	travel_faith_check(A && A.taboo_acts && A.taboo_acts["open_grave"] == 2 && !("not an act" in A.taboo_acts) && length(A.taboo_seen) == 2 && length(A.taboo_titles) == 1 && ("first_grave" in A.taboo_titles) && A.taboo_stain == 15 && A.taboo_last_act_at == 6000 && A.taboo_stain_by && A.taboo_stain_by["ckey"] == "somevictim" && A.taboo_stain_by["act"] == "desecrate_dead", "taboo acts, titles and Stain arrive; unknown ones are dropped")
	travel_faith_check(A && length(A.divine_ask) == 1 && ("omen" in A.divine_ask) && A.divine_joined_at == 3000 && A.divine_policy_version == 4, "uses needing approval and the applied policy arrive")
	travel_faith_check(A && A.arcane_renounced && A.arcane_apostate_of == "the old flame" && A.arcane_apostate_at == 4000 && A.arcane_apostate_uses["mercy"] == 3 && A.arcane_apostate_fades["mercy"] == 9000, "apostate state arrives")
	travel_faith_check(A && A.arcane_gathers_spent == 2 && A.arcane_gathers_since == 4500 && A.arcane_communed_at == 4600, "attunement and communion rests arrive")
	travel_faith_check(A && A.heteromorph_id == "dragonoid" && A.heteromorph_colour == "ash" && A.heteromorph_granted_by == "somestaff" && A.heteromorph_cooldown_until == 7000, "a granted true form arrives")
	travel_faith_check(A && A.magic_tie_id == "tie-of-ada", "a tied character keeps their tie id")
	// The worn repository is rebuilt here (the item round trip is tests/travel_roundtrip).
	worn.forceMove(A)
	magic_repo_index["3-333333"] = worn
	var/list/kept_here = A ? A.magic_repos_kept() : list()
	travel_faith_check(A && (worn in kept_here) && kept_here.len == 1 && ("1-111111" in A.magic_kept_repos) && A.magic_repo_lands["3-333333"] == "atlantic" && A.magic_repo_lands["1-111111"] == "gaia", "the carried repository is kept here and the shrine left at home stays kept")
	travel_faith_check(A && A.magic_kept_elsewhere() == 1 && A.magic_repos_kept().len + A.magic_kept_elsewhere() == 2, "a repository in another land still counts against the allowance")
	worn.magic_repo_prune_ties()
	travel_faith_check(worn.magic_repo_targets.len == 2 && !worn.magic_repo_live_targets().len && !ward_target_registered(worn, locate(5, 5, 1)), "ties on what was left behind are kept but cannot reach across lands")
	travel_faith_check(A && !length(A.arcane_altar_spots) && islist(A.magic_elsewhere) && islist(A.magic_elsewhere["gaia"]) && A.magic_elsewhere_count("altars") == 1, "altars wait in the land they stand in and still count")
	shrine.magic_repo_check_home()
	travel_faith_check(shrine.magic_repo_astray, "a shrine in another land is far from home")
	// Back home: the altars set aside there are handed back.
	var/list/home = region_travel_decode(A.region_travel_payload(list()))
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	magic_repo_index["1-111111"] = shrine
	var/mob/living/human/B = home ? region_travel_build(home, T) : null
	travel_faith_check(B && ("1-111111" in B.magic_kept_repos) && ("3-333333" in B.magic_kept_repos) && ("2-222222" in B.magic_registered_repos) && ("3,3,1" in B.arcane_altar_spots) && !B.magic_elsewhere, "returning home hands back that land's altars and keeps every repository")
	shrine.magic_repo_check_home()
	travel_faith_check(!shrine.magic_repo_astray, "a shrine back home wakes")
	travel_faith_check(worn.magic_tie_here("t:5,5,1") && ("t:5,5,1" in worn.magic_repo_live_targets()), "ties reach again once back in their land")
	shrine.magic_repo_prune_ties()
	travel_faith_check(("m:tie-of-ada" in shrine.magic_repo_targets) && shrine.magic_repo_target_lands["m:tie-of-ada"] == "gaia", "a tie on a person who came back holds")
	var/list/bad = json_decode(payload)
	bad["divine"] = list("patron" = "The Ember", "known" = list("mercy", 5), "form" = "griffin", "elsewhere" = list("gaia" = "nothing"), "kept" = list(7, "1-111111"), "repo_lands" = list("1-111111" = 3))
	bad["faith"] = list("religion" = "Order of the Ash", "look" = list("focus" = "Knowledge", "symbol" = "Tree", "color1" = "red", "color2" = "#AABBCC", "clergy" = "Monks"))
	var/list/cleaned = region_travel_decode(json_encode(bad))
	travel_faith_check(islist(cleaned) && cleaned["divine"]["known"].len == 1 && !("form" in cleaned["divine"]) && !("elsewhere" in cleaned["divine"]) && cleaned["divine"]["kept"].len == 1 && !("repo_lands" in cleaned["divine"]) && !("look" in cleaned["faith"]), "bad entries are dropped, never the character")
	bad["faith"] = "devout"
	travel_faith_check(isnull(region_travel_decode(json_encode(bad))), "a faith block that is not a list refuses the payload")
