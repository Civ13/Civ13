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
