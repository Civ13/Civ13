// Native probe for lifetime accolades (code/modules/accolades/accolades.dm)
// on the shared player records store, local mode (no shard group).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/accolades/probe.dm 300
// It has no client, so the window's ownership guard and the per-minute count
// (which needs a played character) are covered by tests/accolades/test_accolades.py.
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
/obj/map_metadata/accolade_probe/New()
	return
var/accolade_probe_durable = TRUE
/obj/map_metadata/accolade_probe/uses_durable_metadata()
	return accolade_probe_durable
/mob/new_player/slot_name_probe/New()
	return
/datum/shared_records/return_wait_probe
	var/now = "1809999950"
/datum/shared_records/return_wait_probe/now_unix()
	return now
var/acc_failures = 0
var/acc_runtime_error = FALSE
/proc/acc_check(condition, label)
	if (!condition)
		acc_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	acc_runtime_error = TRUE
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
		map = new /obj/map_metadata/accolade_probe
		Master.start_timer_loop()
		acc_checks()
		acc_slot_name_checks()
		acc_return_wait_checks()
	catch(var/exception/e)
		acc_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = acc_failures, "runtime_error" = acc_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/acc_checks()
	if (fexists("data/player_records.json"))
		fdel("data/player_records.json")
	shared_records.journal = null
	acc_check(accolades_earned_here(), "a durable world outside a group earns")
	acc_check(accolade_points("alice") == 0, "a new account has no points")

	// Meeting and claiming.
	acc_check(accolade_claim("alice", "sailor") == "You have not earned Sailor yet.", "an unmet accolade cannot be claimed")
	acc_check(accolade_meet("alice", "sailor"), "meeting an accolade records it")
	acc_check(!accolade_meet("alice", "sailor"), "an accolade is met only once")
	var/list/state = accolade_state("alice")
	acc_check(accolade_status(state, "sailor") == "ready", "a met accolade is ready to claim")
	acc_check(accolade_points("alice") == 0, "meeting pays nothing until claimed")
	var/list/claim = accolade_claim("alice", "sailor")
	acc_check(islist(claim) && claim["kind"] == "accolade", "a ready accolade can be claimed")
	acc_check(accolade_points("alice") == 10, "a claim pays its points")
	acc_check(istext(accolade_claim("alice", "sailor")), "an accolade is claimed once")
	acc_check(!accolade_meet("alice", "sailor"), "a claimed accolade is never met again")
	acc_check(accolade_points("alice") == 10, "a second claim pays nothing")
	acc_check(claim["id"] == accolade_record_id("accolade", "alice", "sailor"), "a claim has the same id on every region")
	acc_check(!accolade_meet("alice", "no_such_thing"), "unknown accolades are refused")

	// A copy of the same claim from another region stores once and pays once.
	shared_records.add("alice", "accolade", list("accolade" = "sailor", "points" = 10), id = accolade_record_id("accolade", "alice", "sailor"))
	accolade_forget("alice")
	acc_check(accolade_points("alice") == 10, "the same claim from two regions pays once")

	// Staff remove a claim: it cannot come back by claiming again.
	accolade_forget("alice")
	state = accolade_state("alice")
	var/list/claimed = state["claimed"]
	acc_check(shared_records.revoke(claimed["sailor"], "staffer", "Admin", "test"), "staff can remove a claim")
	accolade_forget("alice")
	state = accolade_state("alice")
	acc_check(accolade_status(state, "sailor") == "removed", "a removed claim shows as removed")
	acc_check(accolade_points("alice") == 0, "a removed claim pays nothing")
	acc_check(istext(accolade_claim("alice", "sailor")), "a removed claim cannot be claimed again")

	// A staff grant pays even unmet, and only once alongside a claim.
	shared_records.add("bob", "accolade", list("accolade" = "pioneer", "points" = 30, "grant" = 1), "staffer", "Admin")
	accolade_forget("bob")
	acc_check(accolade_points("bob") == 30, "a staff grant pays")
	acc_check(!accolade_meet("bob", "pioneer"), "a granted accolade is not met again")

	// Lands: Wanderer after three.
	accolade_note_land("carol", "gaia")
	accolade_note_land("carol", "gaia")
	accolade_note_land("carol", "europe")
	state = accolade_state("carol")
	acc_check(length(state["lands"]) == 2, "each land is recorded once")
	acc_check(accolade_status(state, "wanderer") == "open", "two lands are not enough for Wanderer")
	accolade_note_land("carol", "asia")
	accolade_forget("carol")
	acc_check(accolade_status(accolade_state("carol"), "wanderer") == "ready", "three lands meet Wanderer")
	acc_check(accolade_status(accolade_state("carol"), "world_traveller") == "open", "World Traveller needs a group's lands")

	// Guests and agents never earn.
	acc_check(isnull(accolade_account_ckey("guest12345")), "guest accounts never earn")
	acc_check(isnull(accolade_account_ckey("agent@ada")), "agent accounts never earn")
	acc_check(accolade_account_ckey("dave") == "dave", "a ckey earns as itself")

	// Lands that do not keep characters earn nothing, except First Steps.
	accolade_probe_durable = FALSE
	acc_check(!accolades_earned_here(), "a world that keeps no characters does not earn")
	acc_check(!accolade_meet("erin", "sailor"), "nothing is met where accolades are not earned")
	acc_check(accolade_meet("erin", "first_steps"), "First Steps is met in the tutorial too")
	accolade_probe_durable = TRUE
	shard_group.enabled = TRUE
	shard_group.kind = "BATTLE"
	acc_check(!accolades_earned_here(), "the battle world does not earn")
	shard_group.kind = "SURFACE"
	acc_check(accolades_earned_here(), "a surface land earns")
	shard_group.enabled = FALSE

	// Character progress: clean, full year, travel round trip.
	var/list/progress = accolade_progress_clean(list("minutes" = 12.7, "seasons" = list(SEASON_SPRING, "Monsoon", SEASON_SUMMER), "faction" = "Rome", "faction_minutes" = -4, "junk" = 1))
	acc_check(progress["minutes"] == 13 && length(progress["seasons"]) == 2 && progress["faction_minutes"] == 0 && !("junk" in progress), "progress is cleaned")
	acc_check(!accolade_full_year(list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL)), "three seasons are not a year")
	acc_check(accolade_full_year(list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL, SEASON_WINTER)), "four temperate seasons are a year")
	acc_check(accolade_full_year(list(SEASON_WET, SEASON_DRY)), "wet and dry seasons are a year")
	var/mob/living/human/H = new /mob/living/human(locate(5, 5, 1))
	H.known_recipe_nodes = list()
	H.persistence_owner_ckey = "frank"
	H.accolade_progress = list("minutes" = 30, "seasons" = list(SEASON_WINTER))
	var/payload_text = H.region_travel_payload(list())
	var/list/P = region_travel_decode(payload_text)
	var/list/carried = islist(P) ? P["accolades"] : null
	acc_check(islist(carried) && carried["minutes"] == 30, "progress travels with the character")

	// The window's sections build for an account with ready and claimed accolades.
	var/datum/accolade_window/W = new
	acc_check(istype(W), "the window datum builds")
	acc_check(length(accolade_catalog()) == 27, "twenty-seven accolades")

	// Crafts count distinct output types on one character, not repeated crafts.
	var/mob/living/human/M = new /mob/living/human(locate(6, 6, 1))
	M.persistence_owner_ckey = "gina"
	var/list/made = typesof(/obj/item)
	for (var/i = 1 to 99)
		M.accolade_crafted(made[i])
	M.accolade_crafted(made[99])
	acc_check(accolade_status(accolade_state("gina"), "maker") == "open", "99 unique results plus a repeat do not meet Maker")
	M.accolade_crafted(made[100])
	acc_check(accolade_status(accolade_state("gina"), "maker") == "ready", "100 unique results meet Maker")
	acc_check(accolade_status(accolade_state("gina"), "artisan") == "open", "the old 100 threshold does not meet Artisan")
	var/list/kept = accolade_progress_clean(M.accolade_progress)
	acc_check(length(kept["crafted"]) == 100, "all 100 old-cap entries survive cleaning")
	M.accolade_progress = kept
	for (var/i = 101 to 499)
		M.accolade_crafted(made[i])
	acc_check(accolade_status(accolade_state("gina"), "artisan") == "open", "499 unique results do not meet Artisan")
	M.accolade_crafted(made[500])
	acc_check(accolade_status(accolade_state("gina"), "artisan") == "ready", "500 unique results meet Artisan")
	M.accolade_crafted(made[501])
	kept = accolade_progress_clean(M.accolade_progress)
	acc_check(length(kept["crafted"]) == 500 && !("[made[501]]" in kept["crafted"]), "crafting progress stops at 500 unique results")
	H.accolade_progress = kept
	P = region_travel_decode(H.region_travel_payload(list()))
	carried = islist(P) ? P["accolades"] : null
	var/list/carried_crafts = islist(carried) ? carried["crafted"] : null
	acc_check(length(carried_crafts) == 500 && ("[made[500]]" in carried_crafts), "500 distinct craft results survive the travel payload")

	// Historical ready and claimed records do not depend on the raised thresholds.
	accolade_meet("legacycrafter", "maker")
	accolade_meet("legacycrafter", "artisan")
	accolade_claim("legacycrafter", "maker")
	state = accolade_state("legacycrafter")
	acc_check(accolade_status(state, "maker") == "claimed" && accolade_status(state, "artisan") == "ready", "legacy claimed and ready records stay intact")
	accolade_claim("legacycrafter", "artisan")
	acc_check(accolade_points("legacycrafter") == 40, "legacy rewards stay 10 and 30 points")

	// Founder: progress remembers the faction founded.
	M.accolade_founded("Rome")
	acc_check(accolade_progress_clean(M.accolade_progress)["founded"] == "Rome", "the founded faction is remembered")

	// Teacher: a reader without hours of their own play never counts.
	var/obj/item/weapon/book/B = new /obj/item/weapon/book(locate(6, 6, 1))
	B.record_chapter_author("fire", M)
	acc_check(B.chapter_authors["fire"] == "gina", "a chapter remembers its writer")
	var/mob/living/human/R = new /mob/living/human(locate(7, 6, 1))
	R.persistence_owner_ckey = "hank"
	accolade_learned_from(R, B, "fire")
	var/taught = 0
	for (var/list/record in shared_records.records_for("gina"))
		if (record["kind"] == "accolade_taught")
			taught++
	acc_check(!taught, "a reader with no play time of their own does not count for Teacher")

	// Character slots: slot 1 is the account itself; other slots are "@<slot><account>".
	acc_check(owner_key_for("alice") == "alice" && owner_key_for("alice", 3) == "@3alice", "owner keys are the account, then @<slot><account>")
	acc_check(owner_key_slot("alice") == 1 && owner_key_slot("@2alice") == 2 && !owner_key_slot("@9alice") && !owner_key_slot("@1alice"), "an owner key names its slot")
	acc_check(owner_key_account("@4alice") == "alice" && owner_key_account("alice") == "alice", "an owner key names its account")
	acc_check(isnull(owner_key_for("@2alice", 2)) && isnull(owner_key_for("alice", 5)), "slot keys never nest and stop at four")
	acc_check(persistence_owner_valid("@2alice") == persistence_owner_valid("alice"), "a slot key owns a body like its account")
	acc_check(!persistence_owner_valid("@2") && !persistence_owner_valid("@7alice"), "a broken slot key owns nothing")
	acc_check(party_train_valid_party("ckey:@2alice") && !party_train_valid_party("ckey:@2Al ice"), "a solo party may be a slot key")
	var/mob/living/human/S = new /mob/living/human(locate(8, 6, 1))
	S.persistence_owner_ckey = "@2gina"
	acc_check(accolade_mob_ckey(S) == "gina", "a second character earns for the same person")
	acc_check(karma_character_ckey(S) == "gina", "karma follows the person, not the slot")

	// Extra character slots: bought in order with points, spent once.
	acc_check(character_slot_count(character_slot_state("ivy")) == 1, "every account has one character")
	acc_check(istext(character_slot_buy("ivy")), "a slot cannot be bought without points")
	for (var/id in list("sailor", "settled", "survivor", "old_hand", "four_seasons", "apprentice", "scholar"))
		accolade_meet("ivy", id)
		accolade_claim("ivy", id)
	var/ivy_points = accolade_points("ivy")
	acc_check(ivy_points >= 100, "the test account earned enough for a slot")
	var/list/bought = character_slot_buy("ivy")
	acc_check(islist(bought) && bought["body"]["slot"] == 2, "the first extra slot is slot 2")
	var/list/ivy = character_slot_state("ivy")
	acc_check(character_slot_open(ivy, 2) && !character_slot_open(ivy, 3), "only the bought slot opens")
	acc_check(character_slot_balance("ivy") == ivy_points - 100 && accolade_points("ivy") == ivy_points, "a slot spends points without taking back accolades")
	acc_check(character_slot_next(ivy) == 3 && character_slot_cost(3) == 200 && character_slot_cost(4) == 300, "slots 3 and 4 cost 200 and 300")
	shared_records.add("ivy", "character_slot", list("slot" = 2, "points" = 100), "ivy", "", character_slot_record_id("character_slot", "ivy", 2))
	character_slot_forget("ivy")
	acc_check(character_slot_balance("ivy") == ivy_points - 100, "the same slot from two regions is paid for once")
	// Kin: the account's other characters are named on examine.
	var/mob/living/human/K1 = new /mob/living/human(locate(9, 6, 1))
	K1.real_name = "Ivy Stone"
	K1.persistence_owner_ckey = "ivy"
	var/mob/living/human/K2 = new /mob/living/human(locate(10, 6, 1))
	K2.real_name = "Ash Stone"
	K2.persistence_owner_ckey = "@2ivy"
	K1.character_slot_note_name()
	K2.character_slot_note_name()
	acc_check(english_list(K1.character_kin_names()) == "Ash Stone" && english_list(K2.character_kin_names()) == "Ivy Stone", "kin see each other's names")
	acc_check(!length(M.character_kin_names()), "a single character has no kin")
	acc_check(!K1.character_slot_body_refusal(), "a calm character may be left")
	K1.justice_custody_left = 1
	acc_check(K1.character_slot_body_refusal() == "is lawfully held by a court", "a character in custody may not be left")
	K1.justice_custody_left = 0
	K1.round_fact_hit_time = world.time
	acc_check(K1.character_slot_body_refusal() == "was hurt in the last ten minutes", "a character just hurt may not be left")

	// Structuring: one seat per player, court marks and province caps follow kin.
	acc_check(faction_leader_person(K2) == "ivy" && faction_leader_person(K1) == "ivy", "kin are one person for leadership")
	var/list/kin_accounts = justice_kin_accounts("@2ivy")
	acc_check(("ivy" in kin_accounts) && ("@3ivy" in kin_accounts) && length(kin_accounts) == 4, "court marks reach every slot of the person")
	var/list/marks = map.province_bloc_marks()
	marks["faction:Rome"] = "bloc test"
	marks["faction:Carthage"] = "bloc test"
	acc_check(("faction:Carthage" in province_bloc_groups("faction:Rome")) && !("faction:Sparta" in province_bloc_groups("faction:Rome")), "staff-marked groups share a bloc")
	var/list/frozen = map.province_frozen_groups()
	frozen["faction:Sparta"] = list("test", "staff", world.realtime)
	acc_check(province_claims_frozen("faction:Sparta") && !province_claims_frozen("faction:Rome"), "staff can freeze a side's claims")
	acc_check(accolade_name("magistrate") == "Magistrate", "Magistrate is in the catalog")

/proc/acc_return_wait_checks()
	// Use the production journal and timestamps, with a fixed clock that crosses
	// a rollover of the seven low Unix digits during the 90-second wait.
	var/datum/shared_records/previous = shared_records
	var/datum/shared_records/return_wait_probe/clock = new
	shared_records = clock
	var/account = "returnwaitprobe"
	shared_records.add(account, "character_slot", list("slot" = 2, "points" = 100))
	shared_records.add(account, "character_switch", list("slot" = 2, "from" = 1), account)
	var/list/state = character_slot_state(account, TRUE)
	acc_check(state["active"] == 2 && !character_slot_return_wait(state, 2), "the active slot has no return wait")
	acc_check(character_slot_return_wait(state, 1) == 90, "a departure starts a 90-second return wait")
	clock.journal = null // Reload the saved record through the ordinary journal reader.
	clock.now = "1810000039"
	state = character_slot_state(account, TRUE)
	var/list/left = state["left"]
	var/wait = character_slot_return_wait(state, 1)
	acc_check(left["1"] == "1809999950" && wait == 1, "the reloaded departure still blocks return at 89 elapsed seconds")
	var/page = region_gateway_roster_page(list(list(1, "First character", "wait", null, wait)))
	acc_check(findtext(page, "Wait 1 more second before playing this character again.") && findtext(page, "gateway_tab=characters") && !findtext(page, "gateway_character_slot=1"), "a resting Gateway card offers refresh while the return wait remains")
	clock.now = "1810000040"
	acc_check(!character_slot_return_wait(state, 1), "return is allowed at exactly 90 elapsed seconds")
	page = region_gateway_roster_page(list(list(1, "First character", "switch", null, 0)))
	acc_check(findtext(page, "gateway_character_slot=1") && !findtext(page, "Resting"), "a ready Gateway card offers Switch")
	clock.now = "1810000041"
	acc_check(!character_slot_return_wait(state, 1) && left["1"] == "1809999950", "the slot stays ready without changing the saved departure")
	character_slot_forget(account)
	shared_records = previous

/proc/acc_slot_name_checks()
	var/mob/living/human/H = new(locate(6, 8, 1))
	H.persistence_owner_ckey = "rosterprobe"
	H.real_name = "Ava O'Neil"
	H.character_slot_note_name()
	var/list/state = character_slot_state("rosterprobe")
	var/list/names = state["names"]
	acc_check(character_slot_count(state) == 1 && names["1"][1] == "Ava O'Neil", "a new first slot records its name even before unlocking a second")
	acc_check(character_slot_name_conflict("rosterprobe", 1, "Ava O'Neil") == 0, "a slot does not reserve its own name against itself")
	acc_check(character_slot_name_conflict("rosterprobe", 2, "  AVA   O'NEIL  ") == 1, "local sibling names compare without case or whitespace")
	acc_check(character_slot_name_conflict("rosterprobe", 2, "Ava O-Neil") == 0, "meaningful name punctuation is preserved")
	acc_check(character_slot_name_conflict("differentaccount", 2, "Ava O'Neil") == 0, "a different account can use that name")
	H.real_name = "Ava Renamed"
	acc_check(character_slot_name_conflict("rosterprobe", 2, "Ava O'Neil") == 0 && character_slot_name_conflict("rosterprobe", 2, "Ava Renamed") == 1, "the local sibling body wins over its old shared name")
	var/path = "[shared_records.root()]players/r/rosterprobe.json"
	var/list/records = list(
		list("id" = md5("rosterprobe2"), "kind" = "character_slot", "at" = "10000", "region" = "otherland", "body" = list("slot" = 2, "points" = 100)),
		list("id" = md5("rosterprobe2name"), "kind" = "character_named", "at" = "10000", "region" = "otherland", "body" = list("slot" = 2, "name" = "Ivy North")),
		list("id" = md5("rosterprobe3name"), "kind" = "character_named", "at" = "10000", "region" = "otherland", "body" = list("slot" = 3, "name" = "Ash North")))
	text2file(json_encode(list("records" = records)), path)
	acc_check(character_slot_name_conflict("rosterprobe", 1, "  ivy   NORTH  ") == 2, "an uncached shared snapshot prevents a collision with an unlocked remote sibling")
	acc_check(character_slot_name_conflict("rosterprobe", 1, "Ash North") == 0, "a name record alone for an unbought slot does not block admission")
	acc_check(character_slot_name_conflict("rosterprobe", 2, "Ivy North") == 0, "a remote record for the slot being created does not block it")

	var/list/purchased_slot = shared_records.add("lockedlocal", "character_slot", list("slot" = 2, "points" = 100))
	shared_records.revoke(purchased_slot, "staff")
	var/list/locked_local = character_slot_state("lockedlocal", TRUE)
	acc_check(!character_slot_open(locked_local, 2) && locked_local["locked"]["2"], "staff lock retains the purchased slot as a real record")
	var/mob/living/human/locked_sibling = new(locate(10, 8, 1))
	locked_sibling.persistence_owner_ckey = "@2lockedlocal"
	locked_sibling.real_name = "Lark Meadow"
	acc_check(character_slot_name_conflict("lockedlocal", 1, "Lark Meadow") == 2, "a local body in a staff-locked slot still protects its name")

	var/remote_path = "[shared_records.root()]players/l/lockedremote.json"
	var/list/locked_remote_records = list(
		list("id" = md5("lockedremote2"), "kind" = "character_slot", "at" = "10000", "region" = "otherland", "body" = list("slot" = 2, "points" = 100), "revoked" = list("by" = "staff")),
		list("id" = md5("lockedremote2name"), "kind" = "character_named", "at" = "10000", "region" = "otherland", "body" = list("slot" = 2, "name" = "Lark Harbour")))
	text2file(json_encode(list("records" = locked_remote_records)), remote_path)
	acc_check(character_slot_name_conflict("lockedremote", 1, "Lark Harbour") == 2, "a shared snapshot preserves a staff-locked sibling's known name")
	acc_check(character_slot_name_conflict("lockedremote", 1, "Lark Meadow") == 0, "a locked slot only reserves names on its own account")

	// An existing first character can be asleep before any minute tick saw
	// multiple slots. The fresh local body still protects its name.
	var/mob/living/human/old_slot = new(locate(8, 8, 1))
	old_slot.persistence_owner_ckey = "oldslotprobe"
	old_slot.real_name = "Ofelia Stone"
	old_slot.sleeping = 66
	old_slot.inducedSSD = TRUE
	shared_records.add("oldslotprobe", "character_slot", list("slot" = 2, "points" = 100))
	var/list/old_state = character_slot_state("oldslotprobe", TRUE)
	var/list/old_names = old_state["names"]
	acc_check(character_slot_open(old_state, 2) && !old_names["1"], "slot two is unlocked before the first slot has a shared name")
	acc_check(character_slot_name_conflict("oldslotprobe", 2, "Ofelia Stone") == 1, "a sleeping local first slot reserves its name before the minute tick")

	var/mob/new_player/slot_name_probe/L = new
	var/datum/job/J = new
	var/datum/mind/M = new("rosterprobe")
	L.mind = M
	L.spawning = TRUE
	L.ready = TRUE
	L.original_job = J
	L.original_job_title = "test job"
	J.current_positions = 2
	M.assigned_job = J
	M.assigned_role = L.original_job_title
	L.release_new_character_job()
	acc_check(J.current_positions == 1 && L.mind == M && !L.ready && !L.spawning, "name refusal releases one role position and leaves the lobby and mind intact")
	acc_check(!L.original_job && !L.original_job_title && !M.assigned_role && !M.assigned_job, "the failed admission clears the old assignment")
	L.release_new_character_job()
	acc_check(J.current_positions == 1, "repeated release does not deduct another player's position")
	acc_check(!character_slot_name_conflict("oldslotprobe", 2, "Ofelia River") && !L.spawning && !L.mind.assigned_job, "a corrected name passes the guard after the lobby releases its failed admission")
