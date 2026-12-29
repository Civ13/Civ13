// Opt-in War Coordinator backed by the existing Ask for Help LLM spool.
// Never blocks or lags the world: submits snapshots asynchronously via player_help()
// and polls for responses with addtimer() (no eager global lists, timer-driven only).
// Fail-closed: if Player Help is offline, disabled, rate-limited, or times out,
// the warzone keeps running on deterministic /datum/warzone_director AI with zero errors.

#define WARZONE_LLM_CHATTER_MAX 160
#define WARZONE_LLM_COOLDOWN 300
#define WARZONE_LLM_POLL_INTERVAL 20
#define WARZONE_LLM_IDLE_INTERVAL 100

/// Returns the allowlisted War Coordinator action names.
/proc/warzone_llm_actions()
	var/static/list/actions
	if (!actions)
		actions = list("reinforce_faction", "shift_skirmish", "trigger_airdrop", "escalate_threat", "hold_steady")
	return actions

/// Sanitizes an optional Frontier radio intercept to plain printable text with no em/en dashes.
/proc/warzone_sanitize_chatter(text, limit = WARZONE_LLM_CHATTER_MAX)
	if (!istext(text) || !length(text))
		return ""
	var/clean = replacetext(text, "\n", " ")
	clean = replacetext(clean, ascii2text(13), " ")
	clean = replacetext(clean, ascii2text(9), " ")
	clean = replacetext(clean, ascii2text(8212), "-")
	clean = replacetext(clean, ascii2text(8211), "-")
	clean = replacetext(clean, "<", "")
	clean = replacetext(clean, ">", "")
	clean = trim(clean)
	if (length(clean) > limit)
		clean = copytext(clean, 1, limit + 1)
	return clean

/// Returns the lazy singleton War Coordinator LLM datum (no eager global lists).
/proc/warzone_llm_coordinator()
	var/static/datum/warzone_llm_coordinator/coordinator
	if (!coordinator)
		coordinator = new
	return coordinator

/// Opt-in LLM War Coordinator that consumes Player Help spool replies without blocking.
/datum/warzone_llm_coordinator
	/// Opt-in flag; defaults FALSE so deterministic warzone AI runs unless enabled.
	var/enabled = FALSE
	/// Broadcast sanitized radio chatter intercepts when directives arrive.
	var/broadcast_chatter = TRUE
	var/tmp/running = FALSE
	var/tmp/pending_slot = null
	var/tmp/pending_id = null
	var/tmp/pending_deadline = 0
	var/tmp/last_request_time = -10000
	var/tmp/last_directive_time = 0
	var/tmp/service_account = null
	var/tmp/list/last_directive
	var/tmp/requests_sent = 0
	var/tmp/directives_applied = 0
	var/tmp/fallback_count = 0
	var/tmp/last_status = "idle"

/// Enables or disables the opt-in LLM War Coordinator.
/datum/warzone_llm_coordinator/proc/set_enabled(flag)
	enabled = !!flag
	if (!enabled)
		clear_pending("disabled")
	return enabled

/// Starts the non-blocking addtimer polling loop.
/datum/warzone_llm_coordinator/proc/start_loop()
	if (running)
		return FALSE
	enabled = TRUE
	running = TRUE
	addtimer(CALLBACK(src, PROC_REF(scheduled_tick)), WARZONE_LLM_IDLE_INTERVAL)
	return TRUE

/// Stops the polling loop and releases any pending spool slot.
/datum/warzone_llm_coordinator/proc/stop_loop()
	running = FALSE
	clear_pending("stopped")
	return TRUE

/// Timer callback driving async poll and periodic snapshot submission.
/datum/warzone_llm_coordinator/proc/scheduled_tick()
	if (!running)
		return
	tick()
	if (running)
		var/next_wait = pending_slot ? WARZONE_LLM_POLL_INTERVAL : WARZONE_LLM_IDLE_INTERVAL
		addtimer(CALLBACK(src, PROC_REF(scheduled_tick)), next_wait)

/// Returns a stable 32-char lowercase hex service account distinct from player accounts.
/datum/warzone_llm_coordinator/proc/account_id()
	if (!service_account)
		service_account = md5("warzone-coordinator-[world.realtime]-[rand(1, 1000000)]")
	return service_account

/// Releases the pending spool slot cleanly if still held.
/datum/warzone_llm_coordinator/proc/clear_pending(reason = "cleared")
	if (pending_slot && player_help_instance)
		player_help_instance.clear_slot(pending_slot)
	pending_slot = null
	pending_id = null
	pending_deadline = 0
	if (reason)
		last_status = reason

/// Builds a compact, role-free snapshot of active warzone state for the coordinator model.
/datum/warzone_llm_coordinator/proc/build_snapshot()
	var/datum/warzone_director/D = warzone_director()
	var/list/summary = D.status_summary()
	var/datum/frontier_mission/M = frontier_current_mission()
	var/list/mission = list(
		"contract_id" = M ? M.contract_id : "sabotage",
		"primary_done" = M ? M.primary_done : 0,
		"primary_target" = M ? M.primary_target : 0,
		"primary_complete" = (M && M.primary_complete) ? TRUE : FALSE,
		"evac_unlocked" = (M && M.evac_unlocked) ? TRUE : FALSE)
	var/pilots = 0
	var/scavs = 0
	var/hostile_scavs = 0
	if (islist(clients))
		for (var/client/C in clients)
			var/mob/living/human/H = C.mob
			if (!istype(H))
				continue
			if (H.frontier_career == "scav")
				scavs++
				if (H.warzone_hostile_flag)
					hostile_scavs++
			else
				pilots++
	return list(
		"version" = 1,
		"active_pods" = summary["active_pods"],
		"max_active_pods" = summary["max_active_pods"],
		"active_npcs" = summary["active_npcs"],
		"max_active_npcs" = summary["max_active_npcs"],
		"salvage_drops_total" = summary["salvage_drops_total"],
		"by_faction" = summary["by_faction"],
		"mission" = mission,
		"career_split" = list(
			"pilots" = pilots,
			"scavs" = scavs,
			"hostile_scavs" = hostile_scavs))

/// Validates and clamps a raw directive list against the strict allowlist.
/datum/warzone_llm_coordinator/proc/sanitize_directive(list/raw)
	if (!islist(raw))
		return list("action" = "hold_steady", "faction" = "imc", "radio_chatter" = "")
	var/action = raw["action"]
	if (!istext(action) || !(action in warzone_llm_actions()))
		action = "hold_steady"
	var/faction = raw["faction"]
	if (!istext(faction) || !(faction in warzone_factions()))
		faction = "imc"
	var/chatter = warzone_sanitize_chatter(raw["radio_chatter"], WARZONE_LLM_CHATTER_MAX)
	return list("action" = action, "faction" = faction, "radio_chatter" = chatter)

/// Broadcasts a sanitized diegetic Frontier radio intercept to connected players.
/datum/warzone_llm_coordinator/proc/broadcast_radio(chatter, faction)
	if (!broadcast_chatter || !length(chatter))
		return FALSE
	var/label = warzone_faction_label(faction)
	to_chat(world, SPAN_NOTICE("\[Frontier Radio - [label]\] [html_encode(chatter)]"))
	return TRUE

/// Applies a validated directive using /datum/warzone_director hooks.
/datum/warzone_llm_coordinator/proc/apply_directive(list/raw)
	var/list/directive = sanitize_directive(raw)
	last_directive = directive
	last_directive_time = world.time
	directives_applied++
	var/action = directive["action"]
	var/faction = directive["faction"]
	var/chatter = directive["radio_chatter"]
	var/datum/warzone_director/D = warzone_director()
	var/applied = FALSE
	switch (action)
		if ("reinforce_faction")
			var/datum/frontier_enemy_pod/pod = D.spawn_skirmish_pod(null, faction, null, 3)
			applied = !!pod
		if ("shift_skirmish")
			var/turf/target_t = D.find_drop_turf()
			var/list/pair = D.ensure_skirmish_pair(target_t)
			applied = islist(pair) && pair.len > 0
		if ("trigger_airdrop")
			var/turf/drop_t = D.find_drop_turf()
			if (istype(drop_t))
				var/list/dropped = warzone_drop_salvage_at(drop_t, "pod")
				applied = islist(dropped) && dropped.len > 0
		if ("escalate_threat")
			var/heavy_kind = pick("spectre", "stalker", "reaper")
			var/datum/frontier_enemy_pod/heavy = D.spawn_skirmish_pod(null, faction, heavy_kind, heavy_kind == "reaper" ? 1 : 2)
			applied = !!heavy
		if ("hold_steady")
			applied = TRUE
	if (length(chatter))
		broadcast_radio(chatter, faction)
	last_status = "applied:[action]"
	return list("action" = action, "faction" = faction, "radio_chatter" = chatter, "applied" = applied)

/// Handles one response payload from the Player Help spool, failing closed on error.
/datum/warzone_llm_coordinator/proc/handle_response(list/response)
	if (!islist(response) || response["status"] != "ok")
		fallback_count++
		last_status = "fallback:unavailable"
		return null
	var/list/raw_directive = response["directive"]
	if (!islist(raw_directive))
		fallback_count++
		return apply_directive(list("action" = "hold_steady", "faction" = "imc", "radio_chatter" = ""))
	return apply_directive(raw_directive)

/// Submits one warzone snapshot to the Player Help spool if enabled and available.
/datum/warzone_llm_coordinator/proc/request_directive()
	if (!enabled || pending_slot)
		return FALSE
	if (world.time - last_request_time < WARZONE_LLM_COOLDOWN)
		return FALSE
	if (!player_help_instance || !player_help_instance.root)
		fallback_count++
		last_status = "fallback:offline"
		return FALSE
	var/datum/player_help/civ13/PH = player_help()
	if (!istype(PH) || !PH.available())
		fallback_count++
		last_status = "fallback:offline"
		return FALSE
	var/list/sent = PH.enqueue_war_coordinator(account_id(), build_snapshot())
	if (!islist(sent))
		fallback_count++
		last_status = "fallback:rejected"
		return FALSE
	pending_slot = sent["slot"]
	pending_id = sent["id"]
	pending_deadline = sent["deadline"]
	last_request_time = world.time
	requests_sent++
	last_status = "pending"
	return TRUE

/// Non-blocking poll cycle: collects ready replies, handles timeouts, or queues next snapshot.
/datum/warzone_llm_coordinator/proc/tick()
	if (!enabled)
		return FALSE
	if (pending_slot)
		var/datum/player_help/civ13/PH = player_help()
		var/list/response = PH ? PH.matching_response(pending_slot, pending_id) : null
		if (islist(response))
			clear_pending("received")
			handle_response(response)
			return TRUE
		if (world.time >= pending_deadline)
			clear_pending("fallback:timeout")
			fallback_count++
			return FALSE
		return FALSE
	return request_directive()

/// Queues a role-free war_coordinator snapshot onto Player Help's shared spool.
/// Returns list("slot", "id", "deadline"), or null if unavailable, busy, or rate-limited.
/datum/player_help/civ13/proc/enqueue_war_coordinator(account, list/snapshot)
	if (!istext(account) || length(account) != 32)
		return null
	if (!available())
		return null
	var/slot = reserve(account)
	if (!isnum(slot))
		return null
	var/list/entry = list("external" = TRUE)
	var/list/request = list(
		"kind" = "war_coordinator",
		"question" = "Issue one warzone coordinator directive from the snapshot.",
		"war_coordinator" = islist(snapshot) ? snapshot : list("version" = 1))
	var/id = send(slot, account, request, entry)
	if (!id)
		return null
	return list("slot" = slot, "id" = id, "deadline" = entry["deadline"])

#undef WARZONE_LLM_CHATTER_MAX
#undef WARZONE_LLM_COOLDOWN
#undef WARZONE_LLM_POLL_INTERVAL
#undef WARZONE_LLM_IDLE_INTERVAL
