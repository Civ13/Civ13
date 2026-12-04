/proc/gateway_probe_managed_death(datum/transfer_bridge/gateway_probe/first_join/bridge)
	gateway_probe_first_join_engine()
	gateway_probe_first_join_land(bridge)
	text2file("agent managed fixture_managed_value_0000000000 managed_character\nmanaged_session managed earth firstada 2\n", "config/agent-control.txt")
	var/owner = owner_key_for("managed@firstada", 2)
	var/list/status = list("state" = "CLEAR", "epoch" = "fixture-death-epoch", "rev" = 1, "group" = "earth", "region" = "gaia", "home_ttl" = 300)
	bridge.custody_answer = list("ok" = TRUE, "result" = status)
	bridge.next_answer = gateway_probe_answer("PENDING", null)
	var/list/setup = list("setup" = list("name" = "Ada First Life", "age" = 31))
	gateway_probe_session_request("character_join", "managed", setup)
	status["home"] = "gaia"
	var/list/r = gateway_probe_session_request("character_join", "managed", setup)
	sleep(8)
	var/mob/living/human/H = region_home_living_body(owner)
	var/list/resume = list("resume" = TRUE)
	var/list/session = gateway_probe_session_request("character_session", "managed", resume)
	var/grant = session?["result"]?["character"]
	var/datum/agent_character/C = agent_character_for(H)
	gateway_probe_check("managed_death/normal_join_and_control_before_death", r?["result"]?["state"] == "created" && H && grant && C && ordinary_map_respawn_delay() == 0)
	if (!H || !grant || !C)
		return
	gateway_probe_save_memory_observation("first-life-observation.json", grant)
	var/generation = C.queue_generation
	H.known_recipe_nodes |= "basic_tools"
	// A short real Competitive cooldown uses the ordinary configurable delay.
	map.gamemode = "Competitive"
	map.respawn_delay = 120
	config.no_respawn_delays = FALSE
	var/delay = ordinary_map_respawn_delay()
	H.death()
	var/wait_ds = H.managed_respawn_at ? nomad_respawn_wait(H.managed_respawn_at) : 0
	gateway_probe_check("managed_death/real_death_records_same_map_delay", H.stat == DEAD && delay == map.respawn_delay && wait_ds > 0 && wait_ds <= delay)
	gateway_probe_check("managed_death/control_and_learned_life_end", !agent_character_for(H) && C.queue_generation != generation && !H.knows_recipe_node("basic_tools") && !region_home_living_body(owner))
	r = gateway_probe_session_request("character_session", "managed", resume)
	var/receipt = r?["result"]?["reenter"]
	gateway_probe_check("managed_death/watcher_stops_on_exact_dead_slot", r?["result"]?["reason"] == "ordinary_reentry_required" && receipt && r["result"]["wait_ds"] > 0 && !agent_character_for(H))
	r = gateway_probe_session_request("character_observe", "managed", list("character" = grant))
	gateway_probe_check("managed_death/dead_handle_cannot_act", !r?["ok"])
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_death/first_join_cannot_replace_dead_slot", r?["result"]?["reason"] == "ordinary_join_unavailable" && !region_home_living_body(owner))
	setup["reenter"] = receipt
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_death/explicit_join_obeys_cooldown", r?["result"]?["reason"] == "respawn_delay" && r["result"]["wait_ds"] > 0 && length(map_storage.local_character_bodies(owner)) == 1 && !region_home_living_body(owner))
	text2file(json_encode(list("receipt" = receipt, "deadline" = H.managed_respawn_at, "grant" = grant, "slot" = session["result"]["slot"])), "death-fixture.json")
	gateway_probe_check("managed_death/ordinary_disk_save", map_storage.Save_World() && fexists("map_saves/save_complete.txt"))

/proc/gateway_probe_managed_reentry(datum/transfer_bridge/gateway_probe/first_join/bridge)
	gateway_probe_first_join_engine()
	var/owner = owner_key_for("managed@firstada", 2)
	var/list/before = json_decode(file2text("death-fixture.json"))
	var/list/setup = list("setup" = list("name" = "Ada Returned", "age" = 33), "reenter" = before["receipt"])
	shard_group.configure(gateway_probe_group("gateway"))
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "HOME", "region" = "gaia"))
	var/list/r = gateway_probe_session_request("character_join", "managed", setup)
	var/list/asked = bridge.asked.len ? bridge.asked[bridge.asked.len] : null
	gateway_probe_check("managed_reentry/gateway_routes_existing_slot_read_only", r?["result"]?["region"] == "gaia" && r["result"]["slot"] == before["slot"] && asked?["path"] == "/lobby/home" && asked["body"]["ckey"] == owner)
	gateway_probe_first_join_land(bridge)
	config.no_respawn_delays = FALSE
	var/list/status = list("state" = "TRAVELLING", "epoch" = "fixture-death-epoch", "rev" = 2, "group" = "earth", "region" = "gaia", "home" = "gaia", "home_ttl" = 300)
	bridge.custody_answer = list("ok" = TRUE, "result" = status)
	var/restored = gateway_probe_first_join_reload(bridge)
	var/list/bodies = map_storage.local_character_bodies(owner)
	var/mob/living/human/corpse = bodies.len == 1 ? bodies[1] : null
	gateway_probe_check("managed_reentry/cold_save_keeps_exact_dead_slot_and_deadline", restored && corpse?.stat == DEAD && corpse.managed_reentry_life == before["receipt"] && json_encode(corpse.managed_respawn_at) == json_encode(before["deadline"]) && !agent_character_for(corpse))
	if (!corpse)
		return
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_reentry/escrow_refusal_keeps_dead_slot", r?["result"]?["reason"] == "custody_unconfirmed" && corpse.persistence_owner_ckey == owner && !region_home_living_body(owner))
	status["state"] = "CLEAR"
	status["home"] = "northamerica"
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_reentry/stale_home_refusal_keeps_dead_slot", r?["result"]?["reason"] == "custody_unconfirmed" && corpse.persistence_owner_ckey == owner && !region_home_living_body(owner))
	status["home"] = null
	var/requests = bridge.asked.len
	r = gateway_probe_session_request("character_join", "managed", setup)
	asked = bridge.asked.len ? bridge.asked[bridge.asked.len] : null
	gateway_probe_check("managed_reentry/missing_home_cannot_recreate_enrollment", r?["result"]?["reason"] == "custody_unconfirmed" && bridge.asked.len == requests + 1 && asked?["path"] == "/lobby/account-status" && corpse.persistence_owner_ckey == owner && !region_home_living_body(owner))
	status["home"] = "gaia"
	var/list/stale = setup.Copy()
	stale["reenter"] = md5("wrong life")
	r = gateway_probe_session_request("character_join", "managed", stale)
	gateway_probe_check("managed_reentry/wrong_receipt_refusal_preserves_slot", r?["result"]?["reason"] == "ordinary_reentry_unavailable" && corpse.persistence_owner_ckey == owner && !region_home_living_body(owner))
	// Let the same wall clock used by ordinary Join expire the stored deadline.
	for (var/attempt in 1 to 80)
		if (!nomad_respawn_wait(corpse.managed_respawn_at))
			break
		sleep(2)
	ticker.players_can_join = FALSE
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_reentry/normal_round_lock_still_applies_after_wait", !nomad_respawn_wait(corpse.managed_respawn_at) && r?["result"]?["reason"] == "ordinary_join_unavailable" && corpse.persistence_owner_ckey == owner && !region_home_living_body(owner))
	ticker.players_can_join = TRUE
	r = gateway_probe_session_request("character_join", "managed", setup)
	var/mob/living/human/H = region_home_living_body(owner)
	gateway_probe_check("managed_reentry/ordinary_new_life_in_same_slot", r?["result"]?["state"] == "created" && H && H != corpse && H.real_name == "Ada Returned" && H.age == 33 && H.original_job_title == "Nomad" && !H.client && !H.key && !corpse.persistence_owner_ckey && !QDELETED(corpse) && length(map_storage.local_character_bodies(owner)) == 1)
	gateway_probe_check("managed_reentry/ordinary_outdoor_legacy_costs_apply", H && !H.knows_recipe_node("basic_tools") && H.death_weakness_left > 0 && !H.recipe_knowledge_exempt())
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_reentry/replayed_receipt_creates_no_duplicate", r?["result"]?["state"] == "waiting" && H && H == region_home_living_body(owner) && length(map_storage.local_character_bodies(owner)) == 1)
	var/initial_weakness = H?.death_weakness_left
	H?.handle_death_weakness()
	sleep(4)
	H?.handle_death_weakness()
	var/idle_weakness = H?.death_weakness_left
	r = gateway_probe_session_request("character_session", "managed", list("resume" = TRUE))
	gateway_probe_check("managed_reentry/resumes_same_slot_with_fresh_grant", r?["result"]?["state"] == "active" && r["result"]["slot"] == before["slot"] && r["result"]["character"] != before["grant"] && H && agent_character_for(H)?.session_owner == owner)
	gateway_probe_save_memory_observation("new-life-observation.json", r?["result"]?["character"])
	sleep(4)
	H?.handle_death_weakness()
	gateway_probe_check("managed_reentry/ordinary_weakness_expires_with_play", initial_weakness > 0 && idle_weakness == initial_weakness && H?.death_weakness_left < idle_weakness)
	var/reloaded = map_storage.Save_World() && gateway_probe_first_join_reload(bridge)
	var/mob/living/human/saved_life = region_home_living_body(owner)
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_reentry/reloaded_new_life_cannot_reuse_old_receipt", reloaded && saved_life && saved_life != H && saved_life.real_name == "Ada Returned" && !saved_life.managed_reentry_life && r?["result"]?["state"] == "waiting" && saved_life == region_home_living_body(owner) && length(map_storage.local_character_bodies(owner)) == 1)

// Each mode runs in a fresh DreamDaemon with one of the actual completed
// generations. Gaia's small fixture map stands in for the source land here.
/proc/gateway_probe_managed_source_death(datum/transfer_bridge/gateway_probe/first_join/bridge, mode)
	gateway_probe_first_join_engine()
	gateway_probe_first_join_land(bridge)
	if (mode != "source-other-land")
		shard_group.configure(gateway_probe_group("northamerica"))
	bridge.next_answer = gateway_probe_answer("PENDING", "northamerica")
	bridge.custody_answer = list("ok" = TRUE, "result" = list("group" = "earth", "region" = "northamerica", "epoch" = "fixture-death-homes", "rev" = 4, "home" = "gaia", "state" = "CLEAR", "home_ttl" = 200))
	bridge.revive_source_on_lookup = mode == "source-revived-during-lookup"
	var/owner = owner_key_for("managed@firstada", 2)
	var/restored = gateway_probe_first_join_reload(bridge)
	var/list/request
	for (var/list/asked in bridge.asked)
		if (asked["path"] == "/load")
			request = asked["body"]
	var/list/snapshot = request?["managed_source_deaths"]
	var/list/bodies = restored ? map_storage.local_character_bodies(owner) : null
	var/mob/living/human/H = bodies?.len == 1 ? bodies[1] : null
	var/life = agent_memory_incarnation_valid(H?.agent_memory_incarnation) ? H.agent_memory_incarnation : null
	var/wanted_life = mode == "source-unsaved" ? life : json_decode(file2text("source-life.json"))
	if (mode == "source-retired")
		var/list/proof = json_decode(file2text("source-retired-revival.json"))
		var/list/retired_death = H?.managed_source_death
		gateway_probe_check("source_death/retired_cold_save_is_exact_source_life", life && life == wanted_life && H.stat == DEAD && json_encode(retired_death) == json_encode(proof["record"]))
		var/denied = H && H.revive() == FALSE && H.stat == DEAD && H.managed_source_death == retired_death
		gateway_probe_check("source_death/retired_life_refuses_ordinary_revival", denied)
		var/blocked = H && H.rejuvenate() == FALSE && H.set_stat(CONSCIOUS) == FALSE && H.stat == DEAD && H.managed_source_death == retired_death
		var/count = 0
		for (var/list/asked in bridge.asked)
			if (asked["path"] == "/account" && asked["body"]["op"] == "managed_revival" && asked["body"]["record"] == retired_death)
				count++
		gateway_probe_check("source_death/all_direct_revival_paths_consult_the_same_source", blocked && count == 3)
		return
	if (mode == "source-revived-during-lookup")
		var/passed = life && life == wanted_life && H.stat != DEAD && !H.managed_source_death && request && !snapshot && !bridge.revive_source_on_lookup
		if (!passed)
			world.log << "Source lookup revival: restored=[restored] bodies=[bodies?.len] same_life=[life == wanted_life] stat=[H?.stat] has_record=[!!H?.managed_source_death] loaded=[!!request] sent_record=[!!snapshot] lookup_pending=[bridge.revive_source_on_lookup]"
		gateway_probe_check("source_death/live_revival_during_lookup_keeps_life_and_withholds_record", passed)
		return
	if (mode == "source-other-land")
		gateway_probe_check("source_death/other_land_cannot_keep_source_record", life && life == wanted_life && H.stat == DEAD && !H.managed_source_death && request && !snapshot)
		return
	if (mode == "source-dead" || mode == "source-revived")
		var/list/expected = json_decode(file2text("source-death.json"))
		if (mode == "source-dead")
			gateway_probe_check("source_death/cold_restores_committed_death_for_exact_life", life && life == wanted_life && H.stat == DEAD && expected?["death"] && expected["life"] == life && json_encode(H.managed_source_death) == json_encode(expected) && !H.managed_reentry_life)
			var/list/records = snapshot?["records"]
			gateway_probe_check("source_death/load_report_pins_the_actual_saved_record_and_home_view", snapshot?["epoch"] == "fixture-death-homes" && snapshot["rev"] == 4 && records?.len == 1 && json_encode(records[1]) == json_encode(expected) && request["generation"] == trim(file2text("map_saves/save_complete.txt")))
			text2file(json_encode(request), "source-death-load.json")
		else
			gateway_probe_check("source_death/cold_restores_revived_life_without_death", life && life == wanted_life && H.stat != DEAD && !H.managed_source_death && !H.managed_reentry_life && request && !snapshot)
		return

	var/generation = trim(file2text("map_saves/save_complete.txt"))
	gateway_probe_check("[mode]/living_checkpoint_has_exact_life_and_no_death", life && life == wanted_life && H.stat != DEAD && !H.managed_source_death && generation && request && !snapshot)
	if (!life || H.stat == DEAD)
		return
	map.gamemode = "Competitive"
	map.respawn_delay = 160
	world_calendar_test_now = list(9500, 863920) // cross midnight using the ordinary deadline calculation
	H.death()
	var/list/record = H.managed_source_death
	var/list/deadline = record?["deadline"]
	gateway_probe_check("[mode]/actual_death_records_exact_slot_life_and_ordinary_deadline", H.stat == DEAD && record?["owner"] == owner && record["v"] == 1 && record["life"] == life && record["group"] == "earth" && record["region"] == "northamerica" && agent_memory_incarnation_valid(record["death"]) && deadline?[1] == 9501 && deadline[2] == 80 && !H.managed_reentry_life && !H.managed_respawn_at)
	if (mode == "source-unsaved")
		text2file(json_encode(life), "source-life.json")
		gateway_probe_check("source_death/uncommitted_death_leaves_old_generation", generation == trim(file2text("map_saves/save_complete.txt")))
		return

	text2file(json_encode(record), "source-death.json")
	var/saved_dead = map_storage.Save_World()
	var/dead_generation = trim(file2text("map_saves/save_complete.txt"))
	gateway_probe_check("source_death/dead_save_commits_new_generation", saved_dead && dead_generation && dead_generation != generation)
	var/revived = H.restart_from_death(null)
	gateway_probe_check("source_death/ordinary_resuscitation_supersedes_death", revived && H.stat != DEAD && H.persistence_owner_ckey == owner && H.agent_memory_incarnation == life && !H.managed_source_death)
	gateway_probe_check("source_death/revived_generation_keeps_dead_backup", revived && map_storage.Save_World() && trim(file2text("map_saves/save_complete.txt")) != dead_generation && trim(file2text("map_backups/save_complete.txt")) == dead_generation)
