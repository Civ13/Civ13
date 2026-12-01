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
	map.custom_religions["Order of the Ash"] = list(H, "Knowledge", 12, "Tree", "#112233", "#AABBCC", "Monks")
	map.custom_religion_nr += "Order of the Ash"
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
	H.magic_kept_repos = list("1-111111")
	H.magic_registered_repos = list("1-111111", "2-222222")
	H.arcane_altar_spots = list("3,3,1")
	var/payload = H.region_travel_payload(list())
	travel_faith_check(H.magic_kept_repos.len == 1 && !H.magic_elsewhere, "building a payload leaves the traveller unchanged")
	var/list/decoded = region_travel_decode(payload)
	travel_faith_check(islist(decoded) && islist(decoded["faith"]) && islist(decoded["divine"]), "faith and divine blocks ride the travel wire format")
	travel_faith_check(decoded && !("not a prayer" in decoded["divine"]["known"]), "an invocation this world does not know is dropped")
	// Arrive in another land that has never heard of the faith.
	map.custom_religions = list()
	map.custom_religion_nr = list()
	shard_group.enabled = TRUE
	shard_group.region = "atlantic"
	var/mob/living/human/A = decoded ? region_travel_build(decoded, T) : null
	travel_faith_check(A && A.religion == "Order of the Ash" && A.religion_type == "Knowledge" && A.religion_style == "Monks" && A.religious_clergy == "Monks" && A.religious_leader && A.religious_title == "Father", "the religion, clergy rank and title arrive")
	var/list/row = map.custom_religions["Order of the Ash"]
	travel_faith_check(islist(row) && row.len == 7 && row[1] == A && row[4] == "Tree" && row[5] == "#112233" && row[7] == "Monks" && ("Order of the Ash" in map.custom_religion_nr), "a land that never heard of the faith learns it from the traveller")
	travel_faith_check(A && A.divine_patron == "The Ember" && ("mercy" in A.divine_known) && ("omen" in A.divine_known) && A.divine_slot_spent && A.divine_spent_realtime == 5000, "the patron, taught invocations and spent slot arrive")
	travel_faith_check(A && A.taboo_acts && A.taboo_acts["open_grave"] == 2 && !("not an act" in A.taboo_acts) && length(A.taboo_seen) == 2 && length(A.taboo_titles) == 1 && ("first_grave" in A.taboo_titles) && A.taboo_stain == 15 && A.taboo_last_act_at == 6000, "taboo acts, titles and Stain arrive; unknown ones are dropped")
	travel_faith_check(A && length(A.divine_ask) == 1 && ("omen" in A.divine_ask) && A.divine_joined_at == 3000 && A.divine_policy_version == 4, "uses needing approval and the applied policy arrive")
	travel_faith_check(A && A.arcane_renounced && A.arcane_apostate_of == "the old flame" && A.arcane_apostate_at == 4000 && A.arcane_apostate_uses["mercy"] == 3 && A.arcane_apostate_fades["mercy"] == 9000, "apostate state arrives")
	travel_faith_check(A && A.arcane_gathers_spent == 2 && A.arcane_gathers_since == 4500 && A.arcane_communed_at == 4600, "attunement and communion rests arrive")
	travel_faith_check(A && A.heteromorph_id == "dragonoid" && A.heteromorph_colour == "ash" && A.heteromorph_granted_by == "somestaff" && A.heteromorph_cooldown_until == 7000, "a granted true form arrives")
	travel_faith_check(A && !length(A.magic_kept_repos) && !length(A.arcane_altar_spots) && islist(A.magic_elsewhere) && islist(A.magic_elsewhere["gaia"]) && A.magic_elsewhere_count("kept") == 1 && A.magic_elsewhere_count("altars") == 1, "repositories and altars wait in the land they stand in and still count")
	// Back home: what was set aside there is handed back.
	var/list/home = region_travel_decode(A.region_travel_payload(list()))
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	var/mob/living/human/B = home ? region_travel_build(home, T) : null
	travel_faith_check(B && ("1-111111" in B.magic_kept_repos) && ("2-222222" in B.magic_registered_repos) && ("3,3,1" in B.arcane_altar_spots) && !B.magic_elsewhere && B.magic_elsewhere_count("kept") == 0, "returning home hands back that land's repositories and altars")
	var/list/bad = json_decode(payload)
	bad["divine"] = list("patron" = "The Ember", "known" = list("mercy", 5), "form" = "griffin", "elsewhere" = list("gaia" = "nothing"))
	bad["faith"] = list("religion" = "Order of the Ash", "look" = list("focus" = "Knowledge", "symbol" = "Tree", "color1" = "red", "color2" = "#AABBCC", "clergy" = "Monks"))
	var/list/cleaned = region_travel_decode(json_encode(bad))
	travel_faith_check(islist(cleaned) && cleaned["divine"]["known"].len == 1 && !("form" in cleaned["divine"]) && !("elsewhere" in cleaned["divine"]) && !("look" in cleaned["faith"]), "bad entries are dropped, never the character")
	bad["faith"] = "devout"
	travel_faith_check(isnull(region_travel_decode(json_encode(bad))), "a faith block that is not a list refuses the payload")
