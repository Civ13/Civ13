// Forever Winter-inspired living warzone ecology:
// - Bounded faction-vs-faction NPC skirmishes ("imc" vs "militia" vs "scav_raider")
//   managed by a lazy singleton /datum/warzone_director (no eager global lists, no spawn()).
// - Scav stealth & threat-profile rules (5-tile detection for quiet Scavs vs 10 for loud Pilots,
//   0 Titan Meter + standing penalty when Pilots attack non-hostile Scavs, hostile flip on Scav
//   attacks against Pilots or Titan rodeo attempts).
// - Battlefield salvage drops for cleared pods, Reapers, and Boss Titans.

#define WARZONE_MAX_ACTIVE_PODS 8
#define WARZONE_MAX_ACTIVE_NPCS 24
#define WARZONE_DETECT_SCAV_RANGE 5
#define WARZONE_DETECT_PILOT_RANGE 10
#define WARZONE_MIN_SKIRMISH_TICK 30
#define WARZONE_SCAV_PENALTY_STANDING -6
#define WARZONE_DROP_RADIUS 8

/mob/living/human
	/// Active Forever Winter career profile: "pilot" (loud Jumpkit Pilot) or "scav" (quiet Scav).
	var/tmp/frontier_career = "pilot"
	/// Set TRUE when a Scav shoots a Pilot or attempts a Titan rodeo battery pull.
	var/tmp/warzone_hostile_flag = FALSE
	/// Cumulative round-local standing delta from cross-career infractions (also applied to extraction standing when active).
	var/tmp/warzone_standing_delta = 0

/// Battlefield intel valuable dropped by defeated warzone pods, Reapers, and Titans.
/obj/item/extraction_valuable/frontier_intel
	name = "encrypted frontier intel"
	desc = "A captured tactical data core from the active warzone. Valuable to both Scavs and Pilots."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "intel_core"
	item_state = "intel_core"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
	)
	w_class = ITEM_SIZE_SMALL

/// Returns the cached list of opposing warzone NPC factions.
/proc/warzone_factions()
	var/static/list/factions
	if (!factions)
		factions = list("imc", "militia", "scav_raider")
	return factions

/// Returns a display label for a warzone faction id.
/proc/warzone_faction_label(faction_id)
	switch (faction_id)
		if ("imc") return "IMC"
		if ("militia") return "Militia"
		if ("scav_raider") return "Raider"
	return "IMC"

/// Returns TRUE when M is a human Scav who has not flipped hostile.
/proc/warzone_is_quiet_scav(mob/living/M)
	if (!istype(M, /mob/living/human))
		return FALSE
	var/mob/living/human/H = M
	return H.frontier_career == "scav" && !H.warzone_hostile_flag

/// Returns TRUE when M is a human Scav whose hostile flag is active.
/proc/warzone_is_hostile_scav(mob/living/M)
	if (!istype(M, /mob/living/human))
		return FALSE
	var/mob/living/human/H = M
	return H.frontier_career == "scav" && !!H.warzone_hostile_flag

/// Returns TRUE when M is a human Frontier Pilot (any career other than "scav").
/proc/warzone_is_pilot(mob/living/M)
	if (!istype(M, /mob/living/human))
		return FALSE
	var/mob/living/human/H = M
	return H.frontier_career != "scav"

/// Returns the AI pod detection range in tiles for target:
/// quiet Scavs are detected at 5 tiles; loud Pilots, hostile Scavs, and NPCs at 10 tiles.
/proc/warzone_detection_range(mob/living/target)
	if (warzone_is_quiet_scav(target))
		return WARZONE_DETECT_SCAV_RANGE
	return WARZONE_DETECT_PILOT_RANGE

/// Flips warzone_hostile_flag = TRUE on a Scav who commits a hostile act against Pilots or Titans.
/proc/warzone_mark_scav_hostile(mob/living/human/scav, reason = "hostile action")
	if (!istype(scav) || scav.frontier_career != "scav")
		return FALSE
	if (scav.warzone_hostile_flag)
		return FALSE
	scav.warzone_hostile_flag = TRUE
	to_chat(scav, SPAN_WARNING("Your Scav neutrality is broken ([reason]). Pilots and automated defenses now treat you as hostile."))
	return TRUE

/// Applies a standing penalty to Pilot H (both round-local delta and Fence standing when an extraction session is active).
/proc/warzone_apply_standing_penalty(mob/living/human/pilot, amount = WARZONE_SCAV_PENALTY_STANDING)
	if (!istype(pilot) || !isnum(amount) || amount >= 0)
		return 0
	pilot.warzone_standing_delta += amount
	if (pilot.extraction_session && pilot.extraction_session.active())
		var/list/candidate = pilot.extraction_session.copy_profile()
		extraction_change_standing(candidate, "fence", amount)
		pilot.extraction_session.commit(candidate)
	return amount

/// Returns FALSE when a Pilot should earn 0 Titan Meter for attacking target (non-hostile Scav).
/proc/warzone_titan_meter_allowed(mob/living/human/attacker, mob/living/target)
	if (warzone_is_pilot(attacker) && warzone_is_quiet_scav(target))
		return FALSE
	return TRUE

/// Records a cross-career attack between humans/commandos and applies stealth/standing rules.
/proc/warzone_record_human_attack(mob/living/human/attacker, mob/living/target, reason = "combat")
	var/list/result = list("blocked_meter" = FALSE, "scav_flagged" = FALSE, "standing_penalty" = 0)
	if (!istype(attacker) || !istype(target) || attacker == target)
		return result
	if (attacker.frontier_career == "scav" && (warzone_is_pilot(target) || istype(target, /mob/living/simple_animal/hostile/human/frontier/commando)))
		result["scav_flagged"] = warzone_mark_scav_hostile(attacker, "attacked a Pilot")
		return result
	if (warzone_is_pilot(attacker) && warzone_is_quiet_scav(target))
		result["blocked_meter"] = TRUE
		result["standing_penalty"] = warzone_apply_standing_penalty(attacker, WARZONE_SCAV_PENALTY_STANDING)
		to_chat(attacker, SPAN_WARNING("Penalty: attacking a non-hostile Scav grants 0 Titan meter and reduces your standing."))
		return result
	return result

/// Marks a Scav hostile when attempting a Rodeo battery pull on any Titan.
/proc/warzone_record_rodeo_attempt(mob/living/human/rider, obj/structure/titan/target_titan = null)
	if (!istype(rider) || rider.frontier_career != "scav")
		return FALSE
	return warzone_mark_scav_hostile(rider, "Titan rodeo attempt")

/// Charges attacker's Titan Meter for hitting target, blocking gain and penalizing Pilots who hit quiet Scavs.
/proc/warzone_charge_titan_meter_vs(mob/living/human/attacker, mob/living/target, amount, reason = null)
	if (!istype(attacker))
		return 0
	if (!warzone_titan_meter_allowed(attacker, target))
		warzone_record_human_attack(attacker, target, reason ? reason : "combat")
		return 0
	if (attacker.frontier_career == "scav" && (warzone_is_pilot(target) || istype(target, /mob/living/simple_animal/hostile/human/frontier/commando)))
		warzone_mark_scav_hostile(attacker, "attacked a Pilot")
	return pilot_charge_titan_meter(attacker, amount, reason)

/// Drops battlefield salvage items at T for the given tier ("pod", "reaper", or "titan").
/proc/warzone_drop_salvage_at(turf/T, tier = "pod")
	var/list/dropped = list()
	if (!istype(T))
		return dropped
	var/salvage_count = 1
	var/drop_battery = FALSE
	var/drop_intel = TRUE
	var/drop_processor = FALSE
	switch (tier)
		if ("reaper")
			salvage_count = 2
			drop_battery = TRUE
		if ("titan")
			salvage_count = 3
			drop_battery = TRUE
			drop_processor = TRUE
	for (var/i in 1 to salvage_count)
		var/obj/item/extraction_salvage/part = new(T)
		part.extraction_found_in_raid = TRUE
		dropped += part
	if (drop_battery)
		var/obj/item/weapon/titan_battery/bat = new(T)
		bat.extraction_found_in_raid = TRUE
		dropped += bat
	if (drop_processor)
		var/obj/item/extraction_valuable/processor/proc_item = new(T)
		proc_item.extraction_found_in_raid = TRUE
		dropped += proc_item
	if (drop_intel)
		var/intel_path = (tier == "pod") ? pick(/obj/item/extraction_valuable/frontier_intel, /obj/item/extraction_valuable/radio, /obj/item/extraction_valuable/memory) : /obj/item/extraction_valuable/frontier_intel
		var/obj/item/intel = new intel_path(T)
		intel.extraction_found_in_raid = TRUE
		dropped += intel
	warzone_director().salvage_drops_total += dropped.len
	var/label = (tier == "titan") ? "Titan wreck" : ((tier == "reaper") ? "Reaper wreckage" : "enemy pod")
	for (var/mob/living/M in range(8, T))
		to_chat(M, SPAN_NOTICE("Salvage scattered from the defeated [label]!"))
	return dropped

/// Drops salvage once for a cleared Frontier enemy pod.
/proc/warzone_drop_pod_salvage(datum/frontier_enemy_pod/pod)
	if (!istype(pod) || pod.salvage_dropped)
		return list()
	pod.salvage_dropped = TRUE
	var/turf/drop_t = isturf(pod.last_death_turf) ? pod.last_death_turf : pod.patrol_origin
	if (!isturf(drop_t))
		return list()
	var/tier = "pod"
	if (pod.pod_kind == "reaper")
		tier = "reaper"
	else if (pod.pod_kind == "boss_titan")
		tier = "titan"
	return warzone_drop_salvage_at(drop_t, tier)

/// Returns the lazy singleton living warzone director datum (no eager global lists).
/proc/warzone_director()
	RETURN_TYPE(/datum/warzone_director)
	var/static/datum/warzone_director/director
	if (!director)
		director = new
	return director

/// Maintains a bounded active pod cap of opposing NPC factions skirmishing across the sector.
/datum/warzone_director
	var/max_active_pods = WARZONE_MAX_ACTIVE_PODS
	var/max_active_npcs = WARZONE_MAX_ACTIVE_NPCS
	var/tmp/list/active_pods
	var/tmp/list/drop_anchors
	var/tmp/running = FALSE
	var/tmp/last_faction_idx = 0
	var/tmp/pods_deployed_total = 0
	var/tmp/pods_recycled_total = 0
	var/tmp/salvage_drops_total = 0

/// Registers a preferred orbital drop anchor turf for ongoing warzone skirmishes.
/datum/warzone_director/proc/register_anchor(turf/T)
	if (!istype(T) || T.density)
		return FALSE
	LAZYINITLIST(drop_anchors)
	drop_anchors |= T
	return TRUE

/// Tracks an active enemy pod inside the director's bounded cap.
/datum/warzone_director/proc/register_pod(datum/frontier_enemy_pod/pod)
	if (!istype(pod))
		return FALSE
	LAZYINITLIST(active_pods)
	active_pods |= pod
	return TRUE

/// Returns the next faction in rotation so opposing factions continuously drop against each other.
/datum/warzone_director/proc/pick_next_faction(preferred = null)
	var/list/factions = warzone_factions()
	if (preferred && (preferred in factions))
		return preferred
	last_faction_idx = (last_faction_idx % factions.len) + 1
	return factions[last_faction_idx]

/// Selects an appropriate squad composition for faction_id.
/datum/warzone_director/proc/pick_squad_kind(faction_id)
	switch (faction_id)
		if ("imc")
			return pick("grunt", "officer_squad", "spectre", "stalker")
		if ("militia")
			return pick("grunt", "officer_squad")
		if ("scav_raider")
			return pick("grunt", "stalker")
	return "grunt"

/// Counts living, non-hacked NPC units across all tracked active pods.
/datum/warzone_director/proc/live_npc_count()
	if (!islist(active_pods) || !active_pods.len)
		return 0
	var/total = 0
	for (var/datum/frontier_enemy_pod/pod in active_pods)
		if (!istype(pod) || !islist(pod.members))
			continue
		for (var/mob/living/simple_animal/hostile/human/frontier/M in pod.members)
			if (!QDELETED(M) && M.stat != DEAD && !length(M.hacked_owner_ckey))
				total++
	return total

/// Recycles cleared pods, dropping salvage once per pod if not already dropped.
/datum/warzone_director/proc/prune_dead_pods()
	if (!islist(active_pods) || !active_pods.len)
		return 0
	var/recycled = 0
	var/list/snapshot = active_pods.Copy()
	for (var/datum/frontier_enemy_pod/pod in snapshot)
		if (!istype(pod))
			active_pods -= pod
			recycled++
			continue
		if (pod.is_cleared())
			if (!pod.salvage_dropped)
				warzone_drop_pod_salvage(pod)
			active_pods -= pod
			pods_recycled_total++
			recycled++
	return recycled

/// Finds an open drop turf near preferred_turf, a registered anchor, or an active pod origin.
/datum/warzone_director/proc/find_drop_turf(turf/near = null)
	var/turf/anchor = near
	if (!istype(anchor) && islist(drop_anchors) && drop_anchors.len)
		anchor = pick(drop_anchors)
	if (!istype(anchor) && islist(active_pods) && active_pods.len)
		var/datum/frontier_enemy_pod/sample = pick(active_pods)
		if (istype(sample) && istype(sample.patrol_origin))
			anchor = sample.patrol_origin
	if (!istype(anchor))
		return null
	if (!anchor.density && !near)
		return anchor
	var/list/candidates = list()
	for (var/turf/cand in range(WARZONE_DROP_RADIUS, anchor))
		if (!cand.density)
			candidates += cand
	if (!candidates.len)
		return anchor.density ? null : anchor
	return pick(candidates)

/// Deploys one skirmish drop-pod if the bounded pod and NPC caps allow it.
/datum/warzone_director/proc/spawn_skirmish_pod(turf/origin = null, faction_override = null, squad_kind_override = null, count = 3)
	prune_dead_pods()
	var/current_pods = islist(active_pods) ? active_pods.len : 0
	if (current_pods >= max_active_pods)
		return null
	var/remaining = max_active_npcs - live_npc_count()
	if (remaining <= 0)
		return null
	var/actual_count = clamp(count, 1, min(3, remaining))
	var/turf/drop_t = origin
	if (!istype(drop_t) || drop_t.density)
		drop_t = find_drop_turf(origin)
	if (!istype(drop_t) || drop_t.density)
		return null
	var/faction_id = pick_next_faction(faction_override)
	var/squad_kind = squad_kind_override ? squad_kind_override : pick_squad_kind(faction_id)
	var/obj/structure/frontier_drop_pod/pod_obj = new(drop_t)
	pod_obj.warzone_faction = faction_id
	pod_obj.squad_kind = squad_kind
	pod_obj.deploy_squad(actual_count)
	pods_deployed_total++
	for (var/mob/living/M in range(12, drop_t))
		to_chat(M, SPAN_WARNING("Orbital drop-pod inbound: [warzone_faction_label(faction_id)] fireteam deployed!"))
	return pod_obj.spawned_pod

/// Seeds an immediate opposing-faction pair near origin for an active skirmish.
/datum/warzone_director/proc/ensure_skirmish_pair(turf/origin = null)
	var/list/spawned = list()
	var/datum/frontier_enemy_pod/pod_a = spawn_skirmish_pod(origin, "imc", "grunt", 3)
	if (pod_a)
		spawned += pod_a
	var/turf/second_t = origin
	if (istype(origin))
		for (var/turf/cand in range(6, origin))
			if (!cand.density && get_dist(cand, origin) >= 3)
				second_t = cand
				break
	var/datum/frontier_enemy_pod/pod_b = spawn_skirmish_pod(second_t, "militia", "grunt", 3)
	if (pod_b)
		spawned += pod_b
	return spawned

/// Runs one ecology maintenance cycle: recycles cleared pods and drops a fresh opposing pod when under cap.
/datum/warzone_director/proc/tick_ecology(turf/preferred_origin = null)
	var/recycled = prune_dead_pods()
	var/datum/frontier_enemy_pod/spawned = null
	var/current_pods = islist(active_pods) ? active_pods.len : 0
	if (current_pods < max_active_pods && live_npc_count() < max_active_npcs)
		spawned = spawn_skirmish_pod(preferred_origin)
	return list(
		"active_pods" = islist(active_pods) ? active_pods.len : 0,
		"active_npcs" = live_npc_count(),
		"recycled" = recycled,
		"spawned" = !!spawned)

/// Starts the addtimer-driven ecology loop (never uses spawn()).
/datum/warzone_director/proc/start_loop()
	if (running)
		return FALSE
	running = TRUE
	addtimer(CALLBACK(src, PROC_REF(scheduled_tick)), WARZONE_MIN_SKIRMISH_TICK)
	return TRUE

/// Stops the scheduled ecology loop.
/datum/warzone_director/proc/stop_loop()
	running = FALSE
	return TRUE

/// Timer callback for periodic skirmish pod recycling and reinforcement.
/datum/warzone_director/proc/scheduled_tick()
	if (!running)
		return
	tick_ecology()
	if (running)
		addtimer(CALLBACK(src, PROC_REF(scheduled_tick)), WARZONE_MIN_SKIRMISH_TICK)

/// Returns a snapshot summary of active warzone ecology state.
/datum/warzone_director/proc/status_summary()
	var/list/by_faction = list("imc" = 0, "militia" = 0, "scav_raider" = 0)
	if (islist(active_pods))
		for (var/datum/frontier_enemy_pod/pod in active_pods)
			if (istype(pod))
				by_faction[pod.warzone_faction] = (by_faction[pod.warzone_faction] || 0) + 1
	return list(
		"active_pods" = islist(active_pods) ? active_pods.len : 0,
		"max_active_pods" = max_active_pods,
		"active_npcs" = live_npc_count(),
		"max_active_npcs" = max_active_npcs,
		"pods_deployed_total" = pods_deployed_total,
		"pods_recycled_total" = pods_recycled_total,
		"salvage_drops_total" = salvage_drops_total,
		"by_faction" = by_faction)

#undef WARZONE_MAX_ACTIVE_PODS
#undef WARZONE_MAX_ACTIVE_NPCS
#undef WARZONE_DETECT_SCAV_RANGE
#undef WARZONE_DETECT_PILOT_RANGE
#undef WARZONE_MIN_SKIRMISH_TICK
#undef WARZONE_SCAV_PENALTY_STANDING
#undef WARZONE_DROP_RADIUS
