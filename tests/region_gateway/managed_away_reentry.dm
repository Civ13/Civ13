// The native worlds use ordinary land travel and the real loopback directory.
// The bed assignment is a fixture input equivalent to prior player Sleep.
/proc/gateway_away_wait_for(marker)
	for (var/attempt in 1 to 160)
		if (fexists(marker))
			return TRUE
		sleep(2)
	return FALSE

// Obtain an unused, genuine death receipt for another slot of the same
// enrolled account through ordinary first Join and death in the start land.
/proc/gateway_away_create_other_slot_receipt()
	var/owner = owner_key_for("managed@voyageada", 3)
	var/list/setup = list("setup" = list("name" = "Fixture Sibling"))
	for (var/attempt in 1 to 70)
		var/list/result = gateway_probe_session_request("character_join", "sibling", setup)?["result"]
		if (result?["state"] == "created")
			break
		sleep(2)
	var/mob/living/human/body = region_home_living_body(owner)
	if (!body)
		return null
	var/obj/structure/bed/bed = new /obj/structure/bed/wood(locate(4, 4, 2))
	bed.persistence_bed_owner_ckey = owner
	body.death()
	var/list/status = gateway_probe_session_request("character_session", "sibling", list())?["result"]
	gateway_probe_check("managed_away/sibling_slot_has_its_own_unused_receipt", status?["reason"] == "ordinary_reentry_required" && status["reenter"] && body.stat == DEAD && body.persistence_owner_ckey == owner)
	return status?["reenter"]

/proc/gateway_probe_away_start_land(owner, list/setup, other_receipt)
	var/routed = gateway_away_wait_for("watch-returned")
	var/list/status = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
	gateway_probe_check("managed_away/no_bed_death_routes_watcher_to_start", routed && status?["reason"] == "ordinary_creation_required" && !length(map_storage.local_character_bodies(owner)))
	var/list/r = gateway_managed_fixture_call("character_join", setup)
	setup["reenter"] = md5("no local death evidence")
	var/list/with_receipt = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/routed_home_alone_does_not_authorize_new_life", r?["reason"] == "existing_slot_requires_continue" && with_receipt?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))
	var/spent_receipt = gateway_away_wait_for("spent-receipt.json") ? json_decode(file2text("spent-receipt.json")) : null
	setup["reenter"] = spent_receipt
	r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/spent_receipt_cannot_be_replayed_at_new_home", agent_memory_incarnation_valid(spent_receipt) && r?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))

	setup["reenter"] = other_receipt
	r = gateway_managed_fixture_call("character_join", setup)
	var/list/sibling = gateway_probe_session_request("character_session", "sibling", list())?["result"]
	gateway_probe_check("managed_away/other_slot_receipt_remains_unused", other_receipt && r?["reason"] == "ordinary_reentry_unavailable" && sibling?["reenter"] == other_receipt && !length(map_storage.local_character_bodies(owner)))

	setup["source_death"] = list("region" = "southamerica", "ready" = TRUE)
	var/list/asserted = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("managed_away/worker_cannot_supply_source_death_assertion", asserted?["error"] == "invalid_args" && !length(map_storage.local_character_bodies(owner)))
	setup.Remove("source_death")

	if (world.params["managed_live_death"])
		gateway_away_live_start(owner, setup)
		return
	text2file("ready", "check-missing-remains")
	var/missing = gateway_away_wait_for("away-remains-lost")
	setup["reenter"] = spent_receipt
	r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/loss_of_away_remains_still_refuses_join", missing && r?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))
	var/saved = map_storage.Save_World()
	gateway_probe_check("managed_away/return_home_saves_without_a_replacement", saved && !length(map_storage.local_character_bodies(owner)) && fexists("map_saves/save_complete.txt"))
	text2file(json_encode(list("owner" = owner, "join" = setup)), "bedless-restart.json")

/proc/gateway_probe_away_cold()
	gateway_probe_first_join_engine()
	movementMachine = new
	var/datum/transfer_bridge/gateway_probe/managed_travel/bridge = new
	transfer_bridge = bridge
	var/datum/shard_group/gateway_managed_travel/directory = new
	shard_group = directory
	gateway_probe_first_join_land(bridge)
	shard_group.configure(directory.fixture_group("northamerica"))
	var/list/before = json_decode(file2text("bedless-restart.json"))
	var/owner = before["owner"]
	var/restored = gateway_probe_first_join_reload(bridge)
	var/list/status = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
	gateway_probe_check("managed_away/cold_home_retains_custody_with_no_body_or_grant", restored && status?["reason"] == "ordinary_creation_required" && !length(map_storage.local_character_bodies(owner)) && !agent_characters.len)
	var/list/setup = before["join"]
	var/list/replayed = gateway_managed_fixture_call("character_join", setup)
	setup.Remove("reenter")
	var/list/first = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/cold_replay_and_fresh_join_cannot_replace_missing_life", replayed?["reason"] == "ordinary_reentry_unavailable" && first?["reason"] == "existing_slot_requires_continue" && !length(map_storage.local_character_bodies(owner)))

/proc/gateway_probe_away_death(datum/transfer_bridge/gateway_probe/managed_travel/bridge, owner)
	var/mob/living/human/H = gateway_managed_fixture_pending(bridge, owner)
	gateway_probe_check("managed_away/ordinary_arrival_preserves_existing_life", H && H.region_arrival_pending && H.knows_recipe_node("basic_tools") && length(map_storage.local_character_bodies(owner)) == 1)
	text2file("ready", "settle-home")
	var/watched = gateway_away_wait_for("watch-arrived")
	var/old_grant = agent_character_for(H)?.session_ref
	gateway_probe_check("managed_away/watcher_takes_same_arrived_slot", watched && old_grant && H && !H.region_arrival_pending && H.persistence_owner_ckey == owner)
	if (!H || !old_grant)
		return
	gateway_probe_save_memory_observation("away-first-observation.json", old_grant)

	var/obj/structure/bed/B = new /obj/structure/bed/wood(locate(6, 6, 2))
	B.persistence_bed_owner_ckey = owner
	B.persistence_bed_assigned_at = death_legacy_now()
	gateway_probe_check("managed_away/assigned_bed_uses_ordinary_start_rules", region_home_bed(owner) == B && B.valid_start_bed(null))
	map.gamemode = "Competitive"
	map.respawn_delay = 160
	config.no_respawn_delays = FALSE
	H.death()
	var/list/status = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
	var/receipt = status?["reenter"]
	gateway_probe_check("managed_away/actual_death_keeps_home_and_exposes_receipt", H.stat == DEAD && receipt && status?["reason"] == "ordinary_reentry_required" && status["wait_ds"] > 0 && !region_home_stranded(owner))
	var/list/setup = list("setup" = list("name" = "Ada Returned", "age" = 33), "reenter" = receipt)
	var/list/r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/same_nomad_cooldown_refuses_early_join", r?["reason"] == "respawn_delay" && r["wait_ds"] > 0 && H.persistence_owner_ckey == owner && !region_home_living_body(owner))
	var/list/stale = gateway_probe_session_request("character_act", "managed", list("character" = old_grant, "do" = "face", "dir" = "east"))
	gateway_probe_check("managed_away/dead_life_grant_is_fenced", stale?["error"] == "forbidden" && !agent_character_for(H))
	gateway_probe_check("managed_away/watcher_waits_for_explicit_reentry", gateway_away_wait_for("watch-waiting") && !region_home_living_body(owner))

	var/mob/living/human/duplicate = new(locate(3, 3, 2))
	duplicate.persistence_owner_ckey = owner
	r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/ambiguous_save_refuses_reentry", r?["reason"] == "ordinary_join_unavailable" && length(map_storage.local_character_bodies(owner)) == 2)
	qdel(duplicate)
	H.persistence_owner_ckey = null
	r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/missing_save_refuses_even_a_prior_receipt", r?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))
	H.persistence_owner_ckey = owner

	B.anchored = FALSE
	r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/lost_bed_does_not_authorize_outdoor_spawn", r?["reason"] == "ordinary_join_unavailable" && H.persistence_owner_ckey == owner && !region_home_living_body(owner))
	B.anchored = TRUE
	for (var/attempt in 1 to 100)
		if (!nomad_respawn_wait(H.managed_respawn_at))
			break
		sleep(2)
	r = gateway_managed_fixture_call("character_join", setup)
	var/mob/living/human/replacement = region_home_living_body(owner)
	gateway_probe_check("managed_away/normal_join_creates_one_new_life_at_assigned_bed", r?["state"] == "created" && replacement && replacement != H && get_turf(replacement) == get_turf(B) && replacement.real_name == "Ada Returned" && replacement.original_job_title == "Nomad" && H.stat == DEAD && !QDELETED(H) && !H.persistence_owner_ckey && length(map_storage.local_character_bodies(owner)) == 1)
	var/restarted = gateway_away_wait_for("watch-reentered")
	var/datum/agent_character/C = agent_character_for(replacement)
	gateway_probe_check("managed_away/watcher_resumes_only_the_new_life", restarted && C?.session_owner == owner && C.session_ref != old_grant && !agent_character_for(H))
	gateway_probe_save_memory_observation("away-new-observation.json", C?.session_ref)
	r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/consumed_receipt_cannot_replace_living_slot", r?["state"] == "waiting" && replacement && region_home_living_body(owner) == replacement && length(map_storage.local_character_bodies(owner)) == 1)
	if (!replacement || !C)
		return
	// Now exercise the separate ordinary branch where there is no bed. Only
	// the real death sends a release. A remote death is not a local receipt.
	B.persistence_bed_owner_ckey = null
	text2file(json_encode(receipt), "spent-receipt.json")
	text2file("ready", "outbound")
	var/bedless_grant = C.session_ref
	replacement.death()
	gateway_probe_check("managed_away/no_bed_death_has_no_local_reentry_receipt", replacement.stat == DEAD && !replacement.managed_reentry_life && gateway_away_wait_for("watch-returned"))
	var/list/record = replacement.managed_source_death
	gateway_probe_check("managed_away/death_record_stays_with_the_source_life", record?["owner"] == owner && record["life"] == replacement.agent_memory_incarnation && record["region"] == "southamerica" && agent_memory_incarnation_valid(record["death"]))
	var/list/observed = gateway_probe_session_request("character_observe", "managed", list("character" = bedless_grant))
	var/list/action = gateway_probe_session_request("character_act", "managed", list("character" = bedless_grant, "do" = "face", "dir" = "east"))
	gateway_probe_check("managed_away/bedless_grant_cannot_act_or_provide_memory", observed?["error"] == "forbidden" && !observed?["result"] && action?["error"] == "forbidden")
	if (world.params["managed_live_death"])
		gateway_away_live_source(replacement, record)
		return
	gateway_probe_check("managed_away/real_save_keeps_exact_source_corpse", record && map_storage.Save_World() && fexists("map_saves/save_complete.txt"))
	text2file(json_encode(record), "bedless-source.json")
	if (gateway_away_wait_for("check-missing-remains"))
		qdel(replacement)
		if (!length(map_storage.local_character_bodies(owner)))
			text2file("ready", "away-remains-lost")

// Both worlds stay in the original DreamDaemon. The only interrupted call
// is the first proof publication, after the ordinary save was acknowledged.
/proc/gateway_away_live_source(mob/living/human/H, list/first)
	text2file(json_encode(first), "live-first-death.json")
	var/checked = gateway_away_wait_for("live-no-save-checked")
	var/life = H.agent_memory_incarnation
	var/revived = H.restart_from_death(null)
	var/owner = H.persistence_owner_ckey
	var/home
	for (var/attempt in 1 to 60)
		var/list/reply = transfer_bridge.request("/lobby/account-status", list("ckey" = owner))?["result"]
		home = reply?["state"] == "CLEAR" && reply?["home"] == shard_group.region
		if (home) break
		sleep(2)
	gateway_probe_check("bedless_live/ordinary_revival_wins_before_commitment", checked && revived && home && H.stat != DEAD && H.agent_memory_incarnation == life && !H.managed_source_death)
	if (!home || H.stat == DEAD)
		return
	H.death()
	var/list/record = H.managed_source_death
	gateway_probe_check("bedless_live/second_death_has_fresh_evidence_for_the_same_life", record && record["life"] == life && record["death"] != first["death"])
	if (!record)
		return
	text2file(json_encode(record), "live-second-death.json")
	if (!gateway_away_wait_for("live-second-routed"))
		return
	text2file("ready", "live-interrupt-proof")
	var/saved = map_storage.Save_World()
	var/dropped = gateway_away_wait_for("live-proof-interrupted")
	gateway_probe_check("bedless_live/ordinary_save_commits_before_interrupted_publication", saved && dropped && fexists("map_saves/save_complete.txt"))
	if (!gateway_away_wait_for("live-interruption-checked"))
		return
	gateway_probe_check("bedless_live/next_ordinary_save_captures_the_same_corpse", map_storage.Save_World() && H.stat == DEAD && H.managed_source_death == record)
	var/returned = gateway_away_wait_for("live-return-saved")
	gateway_probe_check("bedless_live/reservation_fences_revival_in_the_still_running_source", returned && H.revive() == FALSE && H.stat == DEAD && !region_home_living_body(owner))

/proc/gateway_away_live_start(owner, list/setup)
	if (!gateway_away_wait_for("live-first-death.json"))
		return
	var/list/first = json_decode(file2text("live-first-death.json"))
	setup["reenter"] = first["death"]
	var/list/result = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("bedless_live/exact_unsaved_death_refuses_ordinary_join", result?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))
	gateway_probe_check("bedless_live/empty_home_has_an_ordinary_saved_generation", map_storage.Save_World() && !length(map_storage.local_character_bodies(owner)))
	text2file("ready", "live-no-save-checked")
	if (!gateway_away_wait_for("live-second-death.json"))
		return
	var/list/record = json_decode(file2text("live-second-death.json"))
	var/routed
	for (var/attempt in 1 to 60)
		var/list/reply = transfer_bridge.request("/lobby/account-status", list("ckey" = owner))?["result"]
		routed = reply?["state"] == "CLEAR" && reply?["home"] == shard_group.region
		if (routed) break
		sleep(2)
	if (!routed)
		return
	text2file("ready", "live-second-routed")
	if (!gateway_away_wait_for("live-proof-interrupted"))
		return
	setup["reenter"] = record["death"]
	result = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("bedless_live/interrupted_publication_has_no_join_authority", result?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))
	text2file("ready", "live-interruption-checked")
	setup["reenter"] = first["death"]
	result = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("bedless_live/prior_revived_death_cannot_create_a_life", result?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))
	setup["reenter"] = record["death"]
	for (var/attempt in 1 to 160)
		result = gateway_managed_fixture_call("character_join", setup)
		if (result?["state"] == "created") break
		sleep(2)
	var/mob/living/human/H = region_home_living_body(owner)
	gateway_probe_check("bedless_live/ordinary_join_uses_the_committed_successor_once", result?["state"] == "created" && H?.original_job_title == "Nomad" && H.agent_memory_incarnation != record["life"] && length(map_storage.local_character_bodies(owner)) == 1)
	if (!H)
		return
	var/reentry_life = H.agent_memory_incarnation
	var/saved = map_storage.Save_World()
	var/list/active
	for (var/attempt in 1 to 80)
		active = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
		if (active?["state"] == "active") break
		sleep(2)
	result = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("bedless_live/ordinary_save_resumes_same_life_and_replayed_join_cannot_replace_it", saved && active?["state"] == "active" && result?["state"] == "waiting" && H.agent_memory_incarnation == reentry_life && length(map_storage.local_character_bodies(owner)) == 1)
	text2file("ready", "live-return-saved")

// Each phase runs in a new DreamDaemon with the same completed generation
// or the next one. The transfer agent and coordinator remain authoritative.
/proc/gateway_probe_bedless_return_phase(phase)
	gateway_probe_first_join_engine()
	movementMachine = new
	var/datum/transfer_bridge/gateway_probe/managed_travel/bridge = new
	transfer_bridge = bridge
	var/datum/shard_group/gateway_managed_travel/directory = new
	shard_group = directory
	gateway_probe_first_join_land(bridge)
	var/is_source = phase == "source" || phase == "source-retired"
	shard_group.configure(directory.fixture_group(is_source ? "southamerica" : "northamerica"))
	var/list/record = json_decode(file2text("bedless-source.json"))
	var/owner = record["owner"]
	var/restored = gateway_probe_first_join_reload(bridge)
	var/list/bodies = map_storage.local_character_bodies(owner)
	var/mob/living/human/H = bodies.len == 1 ? bodies[1] : null
	if (is_source)
		var/same_corpse = restored && H?.stat == DEAD && H.agent_memory_incarnation == record["life"] && H.managed_source_death?["death"] == record["death"]
		gateway_probe_check("bedless/[phase]_restores_exact_source", same_corpse)
		if (phase == "source-retired")
			gateway_probe_check("bedless/accepted_return_refuses_old_life_revival", same_corpse && H.revive() == FALSE && H.stat == DEAD && !agent_character_for(H))
		return

	var/list/setup = list("setup" = list("name" = "Ada Returned Home"), "reenter" = record["death"])
	var/list/expected = fexists("successor.json") ? json_decode(file2text("successor.json")) : null
	if (phase == "replay")
		var/list/active = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
		gateway_probe_check("bedless/complete_save_reconciles_and_resumes_the_same_successor", restored && H && H.stat != DEAD && H.agent_memory_incarnation == expected?["life"] && active?["state"] == "active" && !H.managed_destination_receipt)
		var/list/repeat = gateway_managed_fixture_call("character_join", setup)
		gateway_probe_check("bedless/consumed_receipt_cannot_create_a_duplicate", repeat?["state"] == "waiting" && map_storage.local_character_bodies(owner).len == 1 && region_home_living_body(owner) == H)
		return

	gateway_probe_check("bedless/[phase]_interrupted_save_starts_with_empty_exact_slot", restored && !bodies.len)
	var/list/joined
	for (var/attempt in 1 to 140)
		joined = gateway_managed_fixture_call("character_join", setup)
		if (joined?["state"] == "created")
			break
		sleep(2)
	H = region_home_living_body(owner)
	gateway_probe_check("bedless/[phase]_ordinary_join_creates_exactly_one_nomad", joined?["state"] == "created" && H?.original_job_title == "Nomad" && H.real_name == "Ada Returned Home" && H.agent_memory_incarnation != record["life"] && agent_memory_incarnation_valid(H.managed_destination_receipt) && map_storage.local_character_bodies(owner).len == 1)
	if (!H)
		return
	var/list/repeat = gateway_managed_fixture_call("character_join", setup)
	var/list/waiting = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
	gateway_probe_check("bedless/[phase]_holds_the_successor_and_refuses_a_second_join", waiting?["reason"] == "managed_return_save_pending" && !agent_character_for(H) && repeat?["state"] == "waiting" && map_storage.local_character_bodies(owner).len == 1)
	if (phase == "before-save")
		text2file(json_encode(list("life" = H.agent_memory_incarnation, "claim" = H.managed_destination_receipt)), "successor.json")
	else
		gateway_probe_check("bedless/ordinary_join_after_a_pre_save_crash_reuses_the_claimed_life", expected && H.agent_memory_incarnation == expected["life"] && H.managed_destination_receipt == expected["claim"])
		gateway_probe_check("bedless/destination_save_writes_the_body_receipt", map_storage.Save_World() && fexists("map_saves/save_complete.txt"))
