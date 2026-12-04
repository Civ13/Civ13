// The native worlds use ordinary land travel and the real loopback directory.
// The bed assignment is a fixture input equivalent to prior player Sleep.
/proc/gateway_away_wait_for(marker)
	for (var/attempt in 1 to 160)
		if (fexists(marker))
			return TRUE
		sleep(2)
	return FALSE

/proc/gateway_probe_away_start_land(owner, list/setup)
	var/routed = gateway_away_wait_for("watch-returned")
	var/list/status = gateway_managed_fixture_call("character_session", list("resume" = TRUE))
	gateway_probe_check("managed_away/no_bed_death_routes_watcher_to_start", routed && status?["reason"] == "ordinary_creation_required" && !length(map_storage.local_character_bodies(owner)))
	var/list/r = gateway_managed_fixture_call("character_join", setup)
	setup["reenter"] = md5("no local death evidence")
	var/list/with_receipt = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/routed_home_alone_does_not_authorize_new_life", r?["reason"] == "existing_slot_requires_continue" && with_receipt?["reason"] == "ordinary_reentry_unavailable" && !length(map_storage.local_character_bodies(owner)))

/proc/gateway_probe_away_death(datum/transfer_bridge/gateway_probe/managed_travel/bridge, owner)
	var/mob/living/human/H = gateway_managed_fixture_pending(bridge, owner)
	gateway_probe_check("managed_away/ordinary_arrival_preserves_existing_life", H && H.region_arrival_pending && H.knows_recipe_node("basic_tools") && length(map_storage.local_character_bodies(owner)) == 1)
	text2file("ready", "settle-home")
	var/watched = gateway_away_wait_for("watch-arrived")
	var/old_grant = agent_character_for(H)?.session_ref
	gateway_probe_check("managed_away/watcher_takes_same_arrived_slot", watched && old_grant && H && !H.region_arrival_pending && H.persistence_owner_ckey == owner)
	if (!H || !old_grant)
		return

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
	r = gateway_managed_fixture_call("character_join", setup)
	gateway_probe_check("managed_away/consumed_receipt_cannot_replace_living_slot", r?["state"] == "waiting" && replacement && region_home_living_body(owner) == replacement && length(map_storage.local_character_bodies(owner)) == 1)
	if (!replacement)
		return
	// Now exercise the separate ordinary branch where there is no bed. Only
	// the real death sends a release. A remote death is not a local receipt.
	B.persistence_bed_owner_ckey = null
	text2file("ready", "outbound")
	replacement.death()
	gateway_probe_check("managed_away/no_bed_death_has_no_local_reentry_receipt", replacement.stat == DEAD && !replacement.managed_reentry_life && gateway_away_wait_for("watch-returned"))
