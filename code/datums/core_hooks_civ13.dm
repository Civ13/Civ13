// Civ13's answers to the shared core (core/datums/hooks.dm), which asks the game through one datum.
/datum/core_hooks/civ13

// Set while globals initialise: map objects are made, and may be qdel()d, before /world/New().
var/global/civ13_core_hooks_set = civ13_core_hooks_choose()

/proc/civ13_core_hooks_choose()
	core_hook_type = /datum/core_hooks/civ13
	world_topic_router_type = /datum/world_topic_router/civ13
	host_countdown_type = /datum/host_countdown/civ13
	chat_translator_type = /datum/chat_translator/civ13
	mfd_frame_type = /datum/mfd_frame/civ13
	discord_bridge_type = /datum/discord_bridge/civ13
	discord_link_type = /datum/discord_link/civ13
	discord_tickets_type = /datum/discord_tickets/civ13
	discord_voice_type = /datum/discord_voice/civ13
	player_help_type = /datum/player_help/civ13
	region_directory_type = /datum/shard_group
	return TRUE

/datum/core_hooks/civ13/world_id()
	return game_id || "w"

/datum/core_hooks/civ13/log_core(message)
	if (!diary) // the region group reads its settings before the logs are open
		world.log << message
		return
	log_game(message)

/datum/core_hooks/civ13/tell(target, message)
	to_chat(target, SPAN_NOTICE(message))

/datum/core_hooks/civ13/caught_error(exception/E, where)
	if (!istype(E))
		return ..()
	log_game("[where] failed; the error follows.")
	world.Error(E)

/datum/core_hooks/civ13/alert_staff(message)
	log_game(message)
	message_admins(html_encode(message))

// ---------------------------------------------------------------- saving

/datum/core_hooks/civ13/load_in_progress()
	return persistence_load_holds_life()

/datum/core_hooks/civ13/save_in_progress()
	return persistence_save_active()

// ---------------------------------------------------------------- HTTP to host helpers

/datum/core_hooks/civ13/http_post(url, body, list/headers)
	return core_http_request(RUSTG_HTTP_METHOD_POST, url, body, headers)

/datum/core_hooks/civ13/http_get(url, list/headers)
	// Each helper counts on its own, so one that hangs never holds up the others.
	var/list/parts = splittext(url, "/")
	return core_http_request(RUSTG_HTTP_METHOD_GET, url, "", headers, service = parts.len > 2 ? parts[3] : "other")

// Requests given up on that rust_g still holds, by service. Past the limit nothing new is sent to that
// service until one ends; a service that hangs never holds up the others.
var/global/list/core_http_abandoned = null
var/global/core_http_missing = FALSE // rust_g could not be called; said once
#define CORE_HTTP_ABANDONED_LIMIT 4

/// One HTTP request through rust_g. Returns the body as text, or null when it could not be sent, did
/// not answer within ticks deciseconds or answered with an error status. service names who is asked. Sleeps.
/proc/core_http_request(method, url, body, list/headers, ticks = 50, service = "other")
	var/list/abandoned = core_http_abandoned?[service]
	for (var/datum/http_request/stale in abandoned?.Copy())
		if (stale.is_complete())
			abandoned -= stale
	if (length(abandoned) >= CORE_HTTP_ABANDONED_LIMIT)
		return null
	var/datum/http_request/R = new
	R.prepare(method, url, body, headers || list())
	try
		R.begin_async()
	catch // the rust_g library is missing
		if (!core_http_missing)
			core_http_missing = TRUE
			world.log << "HTTP: rust_g is unavailable; Discord, voice and chat translation are off."
		return null
	// Real time: a busy world's own clock would make the wait longer.
	var/deadline = world.timeofday + ticks
	while (!R.is_complete())
		if (world.timeofday > deadline || world.timeofday < deadline - ticks * 2)
			if (!abandoned)
				abandoned = list()
				LAZYSET(core_http_abandoned, service, abandoned)
			abandoned += R
			return null
		sleep(1)
	var/datum/http_response/response = R.into_response()
	if (response.error || !istext(response.body) || response.status_code < 200 || response.status_code > 299)
		return null
	return response.body

#undef CORE_HTTP_ABANDONED_LIMIT

// ---------------------------------------------------------------- destroying things (code/processes/garbage.dm)

/datum/core_hooks/civ13/qdel_destroy(datum/D, force)
	return garbage_destroy(D, force)

/datum/core_hooks/civ13/qdel_finish(datum/D, hint)
	garbage_finish(D, hint)

// ---------------------------------------------------------------- storeys (code/modules/multiz/loft_storeys.dm)

/datum/core_hooks/civ13/storeys_in_use()
	return length(loft_pieces) || storey_things_laid || aloft_any()

/datum/core_hooks/civ13/storey_of(atom/movable/A)
	return civ_storey_of(A)

/datum/core_hooks/civ13/storey_range(turf/T)
	var/low = 0
	var/high = 0
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L))
			low = min(low, L.storey)
			high = max(high, L.storey)
	return list(low, high)

// The floor of the upper storey is the barrier: a loft piece of storey s + 1 for s >= 0, the
// crawlspace piece itself (its floorboards) for s < 0.
/datum/core_hooks/civ13/storey_floor_between(turf/T, storey)
	return length(loft_pieces) && loft_at(T, storey >= 0 ? storey + 1 : storey) ? TRUE : FALSE

// Stairs belong to both ends, and a trapdoor over stairs is in reach of whoever stands on them (storey_trapdoors.dm).
/datum/core_hooks/civ13/storey_connector(atom/A, atom/other)
	return istype(A, /obj/structure/loft_stairs) || storey_trapdoor_reach(A, other)
