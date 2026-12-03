// Isolated native smoke test for physical hair length, cover and travel.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/razor_grooming/travel_condition_probe.dm 300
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
/obj/map_metadata/travel_condition_probe/New()
	return
var/travel_condition_failures = 0
var/travel_condition_runtime_error = FALSE
/proc/travel_condition_check(condition, label)
	if (!condition)
		travel_condition_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	travel_condition_runtime_error = TRUE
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
		map = new /obj/map_metadata/travel_condition_probe
		Master.start_timer_loop()
		travel_condition_checks()
		check_canceled_apprentice_travel()
		travel_condition_refused_trail()
	catch(var/exception/e)
		travel_condition_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = travel_condition_failures, "runtime_error" = travel_condition_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/travel_condition_checks()
	map.persistence = FALSE
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/H = new(T)
	H.persistence_owner_ckey = "conditiontest"
	H.real_name = "Ada Marsh"
	H.gender = FEMALE
	H.age = 30
	travel_condition_check(!("illness" in json_decode(H.region_travel_payload(list()))["condition"]), "a healthy body carries no illness")
	H.disease = TRUE
	H.disease_type = "typhus"
	H.disease_progression = 42
	H.disease_treatment = 3
	H.disease_course = 90
	H.disease_resist_checked = "typhus"
	H.disease_immunity = list("flu", "malaria")
	H.disease_resistance = list("cholera" = 55, "malaria" = 35)
	H.poison_exposure = list("arsenic" = 12)
	H.addictions["opioid"] = 70
	H.drug_tolerance = list("alcohol" = 30)
	H.mercury_burden = 18
	H.mercury_stage = 2
	H.mercury_cause = "cinnabar dust"
	H.mercury_told = TRUE
	H.hygiene = 77
	H.pending_deeds = list("hunt" = "felled a great bear")
	H.carved_deeds = list("war")
	H.studied_paper_sections = list("0123456789abcdef0123456789abcdef" = 3)
	H.circumcised = TRUE
	H.sea_legs = 64
	H.sea_legs_at = world.realtime
	H.scurvy = 4000
	H.calories = 12345
	H.malnourishment = 31
	H.diet_reserves = list("carbohydrate" = 90, "protein" = 0, "fat" = 55, "vitamins" = 120)
	// Nearby world.realtime values can collapse to one number in BYOND JSON.
	H.name_change_lock = world.realtime + 6000000
	if (region_travel_generic_exact_num(H.name_change_lock))
		H.name_change_lock += 1024
	H.study_field_lock = H.name_change_lock + 2048
	H.trade_lock = H.name_change_lock + 4096
	var/payload = H.region_travel_payload(list())
	var/list/decoded = region_travel_decode(payload)
	travel_condition_check(islist(decoded) && islist(decoded["condition"]), "the condition rides the travel wire format")
	var/mob/living/human/A = decoded ? region_travel_build(decoded, T) : null
	var/list/legacy = json_decode(payload)
	travel_condition_check(A && A.name_change_lock == H.name_change_lock && A.name_change_lock != legacy["name_change_lock"], "the arrival keeps the exact rename deadline lost by numeric JSON")
	travel_condition_check(A && A.trade_lock == H.trade_lock && A.study_field_lock == H.study_field_lock, "trade and study-field deadlines also survive the crossing exactly")
	for (var/field in list("name_change_lock", "trade_lock", "study_field_lock"))
		legacy -= "[field]_exact"
	var/list/old = region_travel_decode(json_encode(legacy))
	travel_condition_check(old && old["name_change_lock"] == legacy["name_change_lock"] && old["trade_lock"] == legacy["trade_lock"] && old["study_field_lock"] == legacy["study_field_lock"], "legacy transfers keep their numeric deadlines")
	legacy["name_change_lock_exact"] = "123"
	travel_condition_check(!region_travel_decode(json_encode(legacy)), "a conflicting precise rename deadline is refused")
	legacy -= "name_change_lock"
	travel_condition_check(!region_travel_decode(json_encode(legacy)), "a precise rename deadline requires its numeric counterpart")
	travel_condition_check(A && A.disease && A.disease_type == "typhus" && A.disease_progression == 42 && A.disease_treatment == 3 && A.disease_course == 90 && A.disease_resist_checked == "typhus", "the illness arrives as it was")
	travel_condition_check(A && ("flu" in A.disease_immunity) && ("malaria" in A.disease_immunity) && A.disease_resistance["malaria"] == 35 && A.disease_resistance["cholera"] == 55 && A.poison_exposure["arsenic"] == 12, "immunity, resistance and poison tolerance arrive")
	travel_condition_check(A && A.addictions["opioid"] == 70 && A.drug_tolerance["alcohol"] == 30, "addiction and drug tolerance arrive")
	travel_condition_check(A && A.mercury_burden == 18 && A.mercury_stage == 2 && A.mercury_cause == "cinnabar dust" && A.mercury_told, "mercury poisoning arrives")
	travel_condition_check(A && A.hygiene == 77 && A.circumcised, "hygiene and the body arrive")
	travel_condition_check(A && A.pending_deeds["hunt"] == "felled a great bear" && ("war" in A.carved_deeds), "deeds to carve and carved deeds arrive")
	travel_condition_check(A && A.studied_paper_sections["0123456789abcdef0123456789abcdef"] == 3, "studied papers arrive")
	travel_condition_check(A && round(A.sea_legs) == 64 && A.scurvy == 4000, "sea legs and scurvy arrive")
	travel_condition_check(A && A.calories == 12345 && A.malnourishment == 31, "the calorie store and malnourishment arrive")
	travel_condition_check(A && A.diet_reserves["carbohydrate"] == 90 && A.diet_reserves["protein"] == 0 && A.diet_reserves["fat"] == 55 && A.diet_reserves["vitamins"] == 120, "the four diet reserves arrive, an empty one too")
	for (var/kind in list("malaria", "worms", "zombie"))
		H.persistence_owner_ckey = "conditiontest"
		H.disease_type = kind
		H.disease_immunity = list()
		H.disease_resist_checked = kind
		var/list/traveller = region_travel_decode(H.region_travel_payload(list()))
		var/mob/living/human/arrival = traveller ? region_travel_build(traveller, T) : null
		travel_condition_check(arrival && arrival.disease && arrival.disease_type == kind && arrival.disease_progression == 42, "[kind] arrives with its progression")
	var/list/bad = json_decode(payload)
	bad["condition"] = list("illness" = list("type" = "dragon pox"), "addictions" = list("opioid" = 900, "glitter" = 5), "hygiene" = "clean", "sea" = list("legs" = 500, "scurvy" = -3),
		"food" = list("calories" = 999999, "malnourishment" = -5, "reserves" = list("protein" = 900, "mana" = 50)))
	var/list/cleaned = region_travel_decode(json_encode(bad))
	travel_condition_check(islist(cleaned) && cleaned["condition"]["food"]["calories"] == CALORIE_MAX && cleaned["condition"]["food"]["malnourishment"] == 0 && cleaned["condition"]["food"]["reserves"]["protein"] == 150 && !("mana" in cleaned["condition"]["food"]["reserves"]), "calories, malnourishment and reserves are clamped and unknown groups dropped")
	travel_condition_check(islist(cleaned) && !cleaned["condition"]["illness"] && cleaned["condition"]["addictions"]["opioid"] == 100 && !("glitter" in cleaned["condition"]["addictions"]) && !("hygiene" in cleaned["condition"]) && cleaned["condition"]["sea"]["legs"] == 100 && cleaned["condition"]["sea"]["scurvy"] == 0, "unknown entries are dropped and amounts clamped, never the character")
	bad["condition"] = "sick"
	travel_condition_check(isnull(region_travel_decode(json_encode(bad))), "a condition that is not a list refuses the payload")

// A refused party returns both local lives regardless of manifest order.
// The same payloads on an accepted arrival carry no source-region authority.
/proc/check_canceled_apprentice_travel()
	var/turf/T = locate(2,2,1)
	var/mob/living/human/master = new(T)
	var/mob/living/human/pupil = new(T)
	master.real_name = "Mentor Vale"
	master.age = 36
	master.persistence_owner_ckey = "tripmentor"
	pupil.real_name = "Pupil Vale"
	pupil.age = 26
	pupil.persistence_owner_ckey = "@2trippupil"
	pupil.scholar_master = master.scholar_identity()
	var/list/records = region_travel_scholar_returns(list(pupil, master))
	var/list/passengers = list(pupil.region_travel_payload(list()), master.region_travel_payload(list()))
	region_travel_replay_departure(passengers)
	region_travel_arrive(passengers, FALSE, T, TRUE, records)
	master = region_travel_waiting_body("tripmentor")
	pupil = region_travel_waiting_body("@2trippupil")
	travel_condition_check(master && pupil && pupil.is_apprentice_of(master), "a refused party restores the mentor even when the pupil is rebuilt first")
	if(!master || !pupil) return
	var/list/pupil_trip = list(passengers[1])
	region_travel_replay_departure(pupil_trip)
	master.take_new_name("Mentor Linden", "chose a new name")
	var/mob/living/human/spare = new(T)
	spare.real_name = "Mentor Vale"
	spare.persistence_owner_ckey = master.persistence_owner_ckey
	var/mob/living/human/legacy = new(T)
	legacy.scholar_master = spare.scholar_identity()
	travel_condition_check(!legacy.local_scholar_master(), "a reused legacy label with two known claimants cannot identify a mentor")
	qdel(legacy)
	region_travel_arrive(pupil_trip, FALSE, T, TRUE, records)
	pupil = region_travel_waiting_body("@2trippupil")
	travel_condition_check(pupil && pupil.scholar_master == master.scholar_identity() && pupil.is_apprentice_of(master) && !pupil.is_apprentice_of(spare), "return finds the renamed mentor and rejects the new holder of the old name and slot")
	// The two return journals can also arrive on different crossings. The
	// archived pupil record still has the mentor's original name.
	var/list/mentor_trip = list(master.region_travel_payload(list()))
	var/list/mentor_record = region_travel_scholar_returns(list(master))
	spare.persistence_owner_ckey = "@3tripmentor"
	region_travel_replay_departure(pupil_trip)
	region_travel_replay_departure(mentor_trip)
	region_travel_arrive(pupil_trip, FALSE, T, TRUE, records)
	pupil = region_travel_waiting_body("@2trippupil")
	if(!pupil)
		travel_condition_check(FALSE, "the separately returning pupil exists")
		return
	var/departing_label = pupil.scholar_master
	pupil.note_revival_window()
	spare.take_new_name("Borrower Pine", "chose a new name")
	travel_condition_check(pupil.scholar_master == departing_label && pupil.revival_scholar_master == departing_label && !pupil.is_apprentice_of(spare), "renaming the borrower cannot rewrite a certified live or revival label")
	region_travel_arrive(mentor_trip, FALSE, T, TRUE, mentor_record)
	master = region_travel_waiting_body("tripmentor")
	travel_condition_check(master && pupil.is_apprentice_of(master) && pupil.scholar_master == master.scholar_identity() && pupil.revival_scholar_master == master.scholar_identity(), "the separately returning mentor supplies their current name to both local records")
	// The record may have been written while the mentor had a live ckey.
	pupil.scholar_master = "tripmentor:[master.real_name]"
	pupil.note_revival_window()
	master.take_new_name("Mentor Hawthorn", "chose a new name")
	travel_condition_check(pupil.scholar_master == master.scholar_identity() && pupil.revival_scholar_master == master.scholar_identity(), "a verified life updates both labels across a change of account prefix")
	region_travel_replay_departure(pupil_trip)
	region_travel_arrive(pupil_trip, TRUE, T, TRUE, records)
	pupil = region_travel_waiting_body("@2trippupil")
	travel_condition_check(pupil && !pupil.scholar_master && !pupil.scholar_master_life_id && !pupil.is_apprentice_of(master), "accepted travel leaves the home apprenticeship behind")
	// A legacy label cannot identify an absent mentor, even if the returning
	// pupil has their own certified life.
	var/mob/living/human/legacy_pupil = new(T)
	legacy_pupil.persistence_owner_ckey = "legacytraveller"
	legacy_pupil.scholar_master = "npc:Absent Mentor"
	legacy_pupil.ensure_scholar_life_id()
	var/list/legacy_record = region_travel_scholar_returns(list(legacy_pupil))
	var/list/legacy_trip = list(legacy_pupil.region_travel_payload(list()))
	region_travel_replay_departure(legacy_trip)
	region_travel_arrive(legacy_trip, FALSE, T, TRUE, legacy_record)
	legacy_pupil = region_travel_waiting_body("legacytraveller")
	travel_condition_check(legacy_pupil && legacy_pupil.scholar_life_id && !legacy_pupil.scholar_master && !legacy_pupil.scholar_master_life_id, "an absent legacy mentor cannot be assigned from a name alone on return")
	qdel(legacy_pupil)
	qdel(master)
	qdel(spare)
	qdel(pupil)

// An awake synthetic peer answers preflight, then declines the escrow. Only
// the transport is replaced, so positioning and refusal use the real gate.
/datum/transfer_bridge/refused_trail_fixture
	ledger_base = 0
	var/escrow_attempts = 0
	var/passenger_count = 0

/datum/transfer_bridge/refused_trail_fixture/enabled()
	return TRUE

/datum/transfer_bridge/refused_trail_fixture/request(path, list/body, list/http_meta)
	if (path == "/travel/build")
		return list("ok" = TRUE, "result" = list())
	if (path == "/escrow")
		escrow_attempts++
		passenger_count = length(body["payloads"])
		return list("ok" = FALSE)
	throw EXCEPTION("Unexpected fixture request: [path]")

/proc/travel_condition_refused_trail()
	var/datum/transfer_bridge/original_bridge = transfer_bridge
	var/datum/shard_group/original_group = shard_group
	var/datum/transfer_bridge/refused_trail_fixture/bridge = new
	bridge.peers = list("trailpeer")
	transfer_bridge = bridge
	shard_group = new
	shard_group.enabled = TRUE
	shard_group.region = "trailsource"
	shard_group.peers = list("trailpeer" = list("name" = "Test Trail", "state" = "UP"))
	var/obj/structure/region_gate/trail = new(locate(9, 9, 1))
	trail.destination = "trailpeer"
	var/turf/first_tile = locate(8, 9, 1)
	var/turf/second_tile = locate(9, 10, 1)
	var/mob/living/human/first = new(first_tile)
	var/mob/living/human/second = new(second_tile)
	first.persistence_owner_ckey = "@2trailtraveller"
	second.persistence_owner_ckey = "@3trailcompanion"
	first.real_name = "First Walker"
	second.real_name = "Second Walker"
	first.age = 24
	second.age = 32
	var/list/result = trail.depart_party(list(first, second))
	var/list/stayed = result["stayed"]
	travel_condition_check(bridge.escrow_attempts == 1 && bridge.passenger_count == 2, "both trail walkers reached the declined escrow")
	travel_condition_check(!length(result["departed"]) && length(stayed) == 2 && !trail.busy, "refusal releases the gate without departing either walker")
	travel_condition_check(first.persistence_owner_ckey == "@2trailtraveller" && second.persistence_owner_ckey == "@3trailcompanion" && !QDELETED(first) && !QDELETED(second), "both living source characters keep their original slots")
	travel_condition_check(first.loc == first_tile && second.loc == second_tile, "refused trail walkers return to their own starting tiles")
	var/datum/shard_group/fixture_group = shard_group
	shard_group = original_group
	transfer_bridge = original_bridge
	qdel(first)
	qdel(second)
	qdel(trail)
	qdel(bridge)
	qdel(fixture_group)
