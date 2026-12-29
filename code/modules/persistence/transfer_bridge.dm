// Bridge between world saves and the region's transfer agent
// (tools/transfer_storage/agent.py, design in
// tools/server-management/TRANSFER-STORAGE-SQLITE.md).
//
// Off unless config/transfer_agent.json names a loopback port and token file.
// Transfer effects (escrow removal, import credit, return) are applied only
// after the agent records them as tentative; the world save lists the applied
// effects so a committed save confirms them and a crash voids the rest.
// Character effects travel fast instead: the agent journals them as confirmed at
// once, and a load whose save lacks one gets it back to replay.

// A stalled agent must not cost the world one rust_g thread per poll.
#define TRANSFER_BRIDGE_ABANDONED_LIMIT 4

var/global/datum/transfer_bridge/transfer_bridge = new

/datum/transfer_bridge
	var/list/managed_join_attempts
	var/port = 0
	var/token = null
	// Ledger sequence the agent last acknowledged; null until the loaded
	// world has been reconciled, and no effect may be applied before that.
	var/ledger_base = null
	// Effect ids applied in memory since ledger_base was acknowledged.
	var/list/applied = list()
	// Volatile notices keyed by the source removal effect, published on save acknowledgement.
	var/list/deferred_agent_departures
	// Imported keys may run the engine immediately, but cannot be rekeyed or
	// handed off again until the save that contains the vehicle is confirmed.
	var/list/pending_imported_key_effects
	var/list/unapplied_key_cancellations
	// Exact claims retained across missed HTTP replies, never across world loads.
	var/list/ship_placement_claims = list()
	var/list/ship_placement_applied = list()
	var/list/ship_placement_capture
	// The transfer capture of the loaded save, repeated by saves made before
	// reconciliation succeeds (no effect can happen in between).
	var/list/loaded_capture = null
	// Observations from that completed load, never carried into a later save.
	var/list/loaded_source_death_candidates
	var/hold_reason = null
	var/list/carried_capture = null // the loaded save's transfer state, kept by a world that runs without its agent
	// world.time before which the admins are not reminded of the hold again.
	var/hold_warned_until = 0
	var/reconcile_pending = FALSE
	// Regions this world may send goods to (config "peers"); the agent still
	// refuses any peer the operator has not enrolled.
	var/list/peers = list()
	var/polling = FALSE
	var/poll_busy = FALSE
	var/next_pigeon_poll = 0
	// TRUE once the agent says it handles homing pigeons (pigeon_flights.dm).
	var/pigeon_route = FALSE
	// Deciseconds between arrival polls (config "poll_seconds", 0.2-300).
	var/poll_interval = 10
	// Requests that missed their deadline. rust_g keeps a thread for each one
	// until it finishes and is checked, so they are checked again later and no
	// new request is sent while too many are still out.
	var/list/abandoned = list()
	// TRUE once the agent says it can settle a request whose answer was lost (/effect/settle).
	var/settles = FALSE
	// Ids of fast requests that got no answer. Each may have been recorded: nothing else
	// leaves or arrives until the agent has said (settle_lost_effects).
	var/list/unsettled = list()
	// world.time before which nothing leaves, after a lost departure was applied late.
	var/lost_departure_until = 0
	var/request_serial = 0

/datum/transfer_bridge/New()
	..()
	if(!fexists("config/transfer_agent.json")) return
	var/list/settings
	try
		settings = json_decode(file2text("config/transfer_agent.json"))
	catch
		world.log << "Transfer bridge: config/transfer_agent.json is not valid JSON; transfers stay off."
		return
	if(!islist(settings) || !isnum(settings["port"]) || settings["port"] < 1024 || settings["port"] > 65535 || !istext(settings["token_file"]))
		world.log << "Transfer bridge: config/transfer_agent.json needs a port and token_file; transfers stay off."
		return
	var/secret = fexists(settings["token_file"]) ? trim(file2text(settings["token_file"])) : null
	if(!istext(secret) || length(secret) < 32)
		world.log << "Transfer bridge: the token file is missing or shorter than 32 characters; transfers stay off."
		return
	port = settings["port"]
	token = secret
	if(isnum(settings["poll_seconds"]) && settings["poll_seconds"] >= 0.2 && settings["poll_seconds"] <= 300)
		poll_interval = max(2, round(settings["poll_seconds"] * 10))
	if(islist(settings["peers"]))
		for(var/peer in settings["peers"])
			if(istext(peer) && length(peer) <= 64 && ckey(peer) == peer && !(peer in peers))
				peers += peer

/datum/transfer_bridge/proc/enabled()
	return port && token

/datum/transfer_bridge/proc/ready()
	return enabled() && !isnull(ledger_base) && !hold_reason

// TRUE while this land's agent refuses transfers until an operator clears it
// (a loaded save the store does not recognise). Other lands are told
// (shard_group describe()), so they stop sending travellers here.
/datum/transfer_bridge/proc/held()
	return enabled() && hold_reason ? TRUE : FALSE

// Tells the admins once when the hold starts, and again every half hour while
// it lasts: a held land looks healthy from inside, and travellers cannot come.
/datum/transfer_bridge/proc/warn_held()
	if(!held() || world.time < hold_warned_until) return
	hold_warned_until = world.time + 18000
	message_admins("Travel into [shard_group.enabled ? shard_group.name : "this land"] is paused: its transfer agent is on hold ([hold_reason]). Nobody can arrive, and other lands will not send anyone, until an operator clears the hold.")
	log_game("Transfer bridge: on hold ([hold_reason]).")

// One request to the agent. Returns the decoded answer, or null when the agent
// cannot be reached within five seconds.
/datum/transfer_bridge/proc/request(path, list/body, list/http_meta)
	if(!enabled()) return null
	for(var/datum/http_request/stale in abandoned.Copy())
		if(stale.is_complete())
			abandoned -= stale
	if(length(abandoned) >= TRANSFER_BRIDGE_ABANDONED_LIMIT) return null
	var/datum/http_request/R = new
	// An empty DM list encodes as a JSON array; the agent wants an object.
	var/payload = length(body) ? json_encode(body) : "{}"
	R.prepare(RUSTG_HTTP_METHOD_POST, "http://127.0.0.1:[port][path]", payload, list("Content-Type" = "application/json", "X-Transfer-Token" = token))
	R.begin_async()
	var/started = world.timeofday
	var/subtick_polls = 0
	while(!R.is_complete())
		var/elapsed = world.timeofday - started
		if(elapsed < 0)
			elapsed += 864000 // midnight wrap
		if(elapsed >= 50)
			abandoned += R
			return null
		if(++subtick_polls <= 2)
			sleep(0)
		else
			sleep(1)
	var/datum/http_response/response = R.into_response()
	if(islist(http_meta))
		http_meta["status"] = response.status_code
	if(response.error || !istext(response.body)) return null
	var/list/answer
	try
		answer = json_decode(response.body)
	catch
		return null
	if(!islist(answer)) return null
	if(answer["held"])
		hold_reason = answer["error"]
		warn_held()
	return answer

// Managed agents apply the same check again at escrow. An older agent has no
// preflight route; keep its existing travel behavior until the host refreshes it.
/datum/transfer_bridge/proc/travel_build_problem(peer)
	var/list/answer = request("/travel/build", list("peer" = peer))
	var/list/result = answer && answer["ok"] ? answer["result"] : null
	return islist(result) && istext(result["problem"]) ? result["problem"] : null

// -- world effects ---------------------------------------------------------

// Each returns the agent's result list, or null when the effect must not be
// applied. Callers change the world only after a non-null result, and must
// not sleep between the call and the world change.
/datum/transfer_bridge/proc/begin_escrow(peer, list/payloads, fast = FALSE, list/return_scholars = null, datum/callback/guard, obj/structure/vehicleparts/axis/locked_vehicle)
	// A land whose own agent is on hold refuses everything sent to it, so what
	// leaves here would wait in this land's escrow with nobody to tell. Every
	// way of leaving (trail, ship, aircraft, train, admin send, trade) passes
	// through here, so nothing sets off for a held land.
	if(shard_group.peer_transfers_held(peer)) return null
	// All trips (including every passenger's payload) share this boundary. Do
	// not record custody before the actual destination confirms it can keep
	// the birth record: an older receiver would silently keep just the sign.
	var/needs_birth_chart = FALSE
	var/needs_immunization = FALSE
	var/needs_airship = FALSE
	var/needs_sea_berth = FALSE
	var/needs_stamina = FALSE
	var/needs_mastery = FALSE
	for(var/payload in payloads)
		// Only authoritative world-created payloads reach this point.
		if(!istext(payload))
			continue
		if(findtextEx(payload, "\"chart_record\""))
			needs_birth_chart = TRUE
		if(findtextEx(payload, "\"immunization_record\":"))
			needs_immunization = TRUE
		if(findtextEx(payload, "\"airship\":"))
			needs_airship = TRUE
		if(findtextEx(payload, "\"sea_berth\":"))
			needs_sea_berth = TRUE
		if(findtextEx(payload, "\"skill_mastery\":"))
			needs_mastery = TRUE
		if(findtextEx(payload, "\"stamina_effort\":"))
			needs_stamina = TRUE
	if(needs_airship || needs_mastery || needs_stamina || needs_sea_berth)
		if(!shard_group.poll_peer(peer) || shard_group.peer_transfers_held(peer))
			return null
		var/list/receiver = shard_group.peers[peer]
		if(needs_sea_berth && receiver["sea_berth_passage"] != TRUE)
			return null
		if(needs_stamina && receiver["stamina_effort_records"] != TRUE)
			return null
		if((needs_airship && receiver["airship_voyages"] != TRUE) || (needs_mastery && receiver["skill_mastery_records"] != TRUE) || (needs_birth_chart && receiver["birth_chart_records"] != TRUE) || (needs_immunization && receiver["immunization_records"] != TRUE))
			return null
	else if(needs_immunization)
		if(!shard_group.peer_accepts_immunization_records(peer, needs_birth_chart) || shard_group.peer_transfers_held(peer))
			return null
	else if(needs_birth_chart)
		if(!shard_group.peer_accepts_birth_chart_records(peer) || shard_group.peer_transfers_held(peer))
			return null
	if(guard && !guard.Invoke())
		return null
	var/list/body = list("peer" = peer, "payloads" = payloads, "fast" = fast ? 1 : 0)
	if(return_scholars) body["return_scholars"] = return_scholars
	if(locked_vehicle?.keyed_vehicle_id)
		return escrow_keyed_vehicle(peer, payloads, body, guard, locked_vehicle)
	return begin_effect("/escrow", body)

// Establish the exact receiving reservation before the world removes its
// vehicle. A missing response never grants a departure.
/datum/transfer_bridge/proc/escrow_keyed_vehicle(peer, list/payloads, list/body, datum/callback/guard, obj/structure/vehicleparts/axis/A)
	if(!shard_group.poll_peer(peer) || !shard_group.peers[peer]?["vehicle_lock_handoffs"])
		return null
	if(length(unapplied_key_cancellations) >= 64) return null
	if(QDELETED(A) || A.key_travel_pending || A.key_service_busy || !vehicle_key_service.ready_vehicle(A))
		return null
	var/vehicle = A.keyed_vehicle_id
	var/generation = A.key_generation
	var/trip = md5("vehicle-lock:[new_extraction_item_id()]:[peer]")
	var/list/reservation = list("peer" = peer, "trip" = trip, "payloads" = payloads)
	var/deadline = world.time + 150
	var/list/result
	A.key_travel_pending = TRUE
	while(world.time < deadline && ready() && !persistence_save_active())
		var/list/answer = request("/vehicle-lock/request", reservation)
		if(!answer || !answer["ok"] || QDELETED(A) || A.keyed_vehicle_id != vehicle || A.key_generation != generation || A.key_service_busy)
			break
		if(answer["result"]?["state"] == "ready")
			if(!shard_group.peer_transfers_held(peer) && (!guard || guard.Invoke()) && vehicle_key_service.ready_vehicle(A))
				body["vehicle_lock_trip"] = trip
				result = begin_effect("/escrow", body)
			break
		if(answer["result"]?["state"] != "pending")
			break
		sleep(1)
	if(result && pending_imported_key_effects)
		pending_imported_key_effects -= vehicle
	if(!result)
		var/list/cancel = request("/vehicle-lock/cancel", list("trip" = trip))
		if(!cancel?["ok"])
			LAZYINITLIST(unapplied_key_cancellations)
			unapplied_key_cancellations |= trip
	if(!QDELETED(A))
		A.key_travel_pending = FALSE
	return result

/datum/transfer_bridge/proc/begin_import(transfer_id, fast = FALSE)
	return begin_effect("/import", list("transfer_id" = transfer_id, "fast" = fast ? 1 : 0))

/datum/transfer_bridge/proc/begin_return(transfer_id, fast = FALSE)
	return begin_effect("/return", list("transfer_id" = transfer_id, "fast" = fast ? 1 : 0))

/datum/transfer_bridge/proc/begin_effect(path, list/body)
	// The save's capture holds at most TRANSFER_CAPTURE_MAX effect ids; keep
	// room for a replay and wait for the next save to clear the list.
	if(!ready() || persistence_save_active() || length(applied) >= TRANSFER_CAPTURE_MAX / 2) return null
	if(unsettled.len || (path == "/escrow" && world.time < lost_departure_until)) return null
	var/list/asked_under = loaded_capture
	var/ask = null
	if(body["fast"] && settles)
		ask = md5("[world.realtime]|[world.time]|[++request_serial]|[rand(1, 2147483647)]|[rand(1, 2147483647)]")
		body["request"] = ask
	var/list/answer = request(path, body)
	// No answer to a fast request leaves its outcome unknown: the agent may have
	// recorded it and sent the traveller on. Refusing it blindly would leave them in
	// both regions, or in neither, so ask what became of it.
	if(!answer && ask) answer = settle_request(ask)
	if(!answer || !answer["ok"]) return null
	var/list/result = answer["result"]
	if(!islist(result) || !istext(result["effect_id"])) return null
	// The world was loaded again meanwhile. Its reconciliation replays what was
	// recorded before it; the next poll finds out about anything recorded after.
	if(ask && (asked_under != loaded_capture || !ready() || (result["effect_id"] in applied)))
		unsettled |= ask
		return null
	// A save may have started while the request was in flight. An ordinary effect
	// is still tentative in the agent and will be voided, so refuse it here. A fast
	// one is already on its way: refusing it would leave the traveller or cargo in
	// both regions, so it waits for the save, which doesn't list it, to finish.
	if(persistence_save_active())
		if(!body["fast"]) return null
		while(persistence_save_active())
			sleep(10)
		// A world loaded meanwhile replays the effect, and a listed one is never applied twice.
		if(asked_under != loaded_capture || !ready() || (result["effect_id"] in applied)) return null
	applied += result["effect_id"]
	return result

// Asks what became of a fast request that got no answer, twice at most. Returns its
// effect as the request would have, or null when it was never recorded or the agent
// is still silent. A silent agent is asked again by the poll loop.
/datum/transfer_bridge/proc/settle_request(ask)
	for(var/attempt in 1 to 2)
		var/list/answer = request("/effect/settle", list("request" = ask))
		if(answer && answer["ok"] && islist(answer["result"]))
			// Null: nothing was recorded, and the agent refuses the request if it still arrives.
			return islist(answer["result"]["effect"]) ? list("ok" = TRUE, "result" = answer["result"]["effect"]) : null
		if(settling_unknown(answer)) return null
		sleep(10)
	unsettled |= ask
	log_game("Transfer bridge: a trip's record is unknown because the transfer agent does not answer. Trips wait until it does.")
	return null

// TRUE when an older agent has taken this one's place and cannot settle anything.
/datum/transfer_bridge/proc/settling_unknown(list/answer)
	if(!answer || answer["error"] != "unknown path") return FALSE
	settles = FALSE
	unsettled.Cut()
	return TRUE

// Applies trips that were recorded although the world never heard so.
/datum/transfer_bridge/proc/settle_lost_effects()
	for(var/ask in unsettled.Copy())
		var/polled_ledger = ledger_base
		var/list/polled_applied = applied
		var/list/answer = request("/effect/settle", list("request" = ask))
		if(settling_unknown(answer) || !answer || !answer["ok"] || !islist(answer["result"])) return
		// A save or a load in the meantime can make this answer old: ask again at the next poll.
		if(!ready() || polled_ledger != ledger_base || polled_applied != applied || persistence_active_operation || persistence_save_active()) return
		unsettled -= ask
		var/list/entry = answer["result"]["effect"]
		if(!islist(entry)) continue
		log_game("Transfer bridge: [entry["effect_id"]] was recorded although its answer was lost; it is applied now.")
		// A party packed before this departure must not be recorded a second time.
		if(entry["kind"] == "remove") lost_departure_until = world.time + 150
		replay(list(entry))

/datum/transfer_bridge/proc/status(list/freight_applied = null)
	var/list/body = islist(freight_applied) ? list("freight_applied" = freight_applied) : null
	var/list/answer = request("/status", body)
	return answer && answer["ok"] ? answer["result"] : null

/// Enqueues a durable cross-region message in SQLite without waking target_region.
/datum/transfer_bridge/proc/inbox_send(target_region, kind, list/payload, ttl = 0)
	if (!enabled() || !istext(target_region) || !length(target_region) || !istext(kind) || !length(kind))
		return null
	var/list/body = list("target_region" = target_region, "kind" = kind, "payload" = islist(payload) ? payload : list())
	if (isnum(ttl) && ttl > 0)
		body["ttl"] = ttl
	var/list/answer = request("/inbox/send", body)
	return answer && answer["ok"] ? answer["result"] : null

/// Drains unacknowledged durable messages queued for this region (or an explicit target).
/datum/transfer_bridge/proc/inbox_drain(limit = 50, kind = null, target_region = null)
	if (!enabled())
		return list()
	var/list/body = list("limit" = limit)
	if (istext(kind) && length(kind))
		body["kind"] = kind
	if (istext(target_region) && length(target_region))
		body["target_region"] = target_region
	var/list/answer = request("/inbox/drain", body)
	var/list/result = answer && answer["ok"] ? answer["result"] : null
	return islist(result) && islist(result["messages"]) ? result["messages"] : list()

/// Idempotently acknowledges processed durable inbox message ids.
/datum/transfer_bridge/proc/inbox_ack(list/ids, target_region = null)
	if (!enabled() || !islist(ids) || !ids.len)
		return 0
	var/list/body = list("ids" = ids)
	if (istext(target_region) && length(target_region))
		body["target_region"] = target_region
	var/list/answer = request("/inbox/ack", body)
	var/list/result = answer && answer["ok"] ? answer["result"] : null
	return islist(result) && isnum(result["acked"]) ? result["acked"] : 0

// -- save and load hooks ---------------------------------------------------

/datum/transfer_bridge/proc/defer_agent_departure(effect_id, list/row)
	LAZYINITLIST(deferred_agent_departures)
	var/list/rows = deferred_agent_departures[effect_id]
	if(!rows)
		rows = list()
		deferred_agent_departures[effect_id] = rows
	rows += list(row)

/datum/transfer_bridge/proc/capture(generation)
	// A world booted without its agent (the underground migration, a validator)
	// applied no effect, so its save repeats the loaded save's transfer state.
	// Dropping it would make the next real load look like a rollback to ledger 0
	// and put the land on hold.
	if(!enabled()) return carried_capture ? carried_capture.Copy() : null
	if(isnull(ledger_base))
		// Unreconciled: this save repeats the loaded save's transfer state.
		return loaded_capture ? loaded_capture.Copy() : null
	var/list/effects = applied.Copy()
	if(persistence_active_operation?.managed_join_effects)
		effects |= persistence_active_operation.managed_join_effects
	if(effects.len > TRANSFER_CAPTURE_MAX)
		throw EXCEPTION("Transfer receipt capture exceeded its save limit")
	return list("generation" = generation, "effects" = effects, "ledger_seq" = ledger_base)

/datum/transfer_bridge/proc/saved(list/capture, list/source_deaths)
	set waitfor = FALSE
	train_escrow_saved()
	train_arrival_saved()
	report_completed_save(capture, source_deaths)

/datum/transfer_bridge/proc/report_completed_save(list/capture, list/source_deaths)
	set waitfor = FALSE
	// An older base is fine: the previous save's report may still be in
	// flight or lost, and the agent skips effects it already confirmed.
	if(isnull(ledger_base) || capture["ledger_seq"] > ledger_base) return
	for(var/effect_id in capture["effects"])
		if(ship_placement_applied[effect_id])
			ship_placement_capture = capture
			break
	var/list/placement_batch = ship_placement_applied
	var/list/answer = request("/save", capture)
	if(placement_batch != ship_placement_applied) return
	var/list/result = answer && answer["ok"] ? answer["result"] : null
	if(!islist(result) || !isnum(result["ledger_seq"])) return
	if(ship_placement_capture == capture) ship_placement_capture = null
	ledger_base = max(ledger_base, result["ledger_seq"])
	applied -= capture["effects"]
	for(var/vehicle_id in pending_imported_key_effects?.Copy())
		if(pending_imported_key_effects[vehicle_id] in capture["effects"])
			pending_imported_key_effects -= vehicle_id
	var/list/unlocked_crew
	for(var/effect_id in capture["effects"])
		var/list/arrival = ship_placement_applied[effect_id]
		if(!arrival) continue
		ship_placement_applied -= effect_id
		var/obj/structure/hull_tiller/helm = arrival["helm"]
		if(!QDELETED(helm)) helm.pending_arrival_save = FALSE
		for(var/mob/living/human/H in arrival["crew"])
			if(QDELETED(H) || !H.pending_ship_arrival_save) continue
			H.pending_ship_arrival_save = FALSE
			LAZYINITLIST(unlocked_crew)
			unlocked_crew |= H
	if(length(unlocked_crew))
		region_travel_wake_ship_crew(unlocked_crew)
	for(var/effect_id in capture["effects"])
		var/list/rows = deferred_agent_departures?[effect_id]
		if(!rows)
			continue
		deferred_agent_departures -= effect_id
		for(var/list/row in rows)
			agent_publish_departure(row)
	if(source_deaths?.len && source_deaths.len <= 64 && result["ledger_seq"] == capture["ledger_seq"] + 1)
		publish_saved_source_deaths(capture["generation"], result["ledger_seq"], source_deaths)

/datum/transfer_bridge/proc/publish_saved_source_deaths(generation, seq, list/candidates)
	if(seq != ledger_base || !fexists("map_saves/save_complete.txt") || trim(file2text("map_saves/save_complete.txt")) != generation) return
	var/list/view = managed_source_death_home_view(current_managed_source_deaths(candidates))
	if(!view || seq != ledger_base || !fexists("map_saves/save_complete.txt") || trim(file2text("map_saves/save_complete.txt")) != generation) return
	// The home read can yield through a newer save or an ordinary revival.
	var/list/records = current_managed_source_deaths(candidates)
	if(!records.len) return
	view["records"] = records
	request("/save", list("generation" = generation, "ledger_seq" = seq, "managed_source_deaths" = view))

/datum/transfer_bridge/proc/loaded(list/round_state)
	deferred_agent_departures = null
	pending_imported_key_effects = null
	unapplied_key_cancellations = null
	ship_placement_claims = list()
	ship_placement_applied = list()
	map_storage.ship_placement_fault = FALSE
	ship_placement_capture = null
	managed_join_attempts = null
	loaded_source_death_candidates = null
	if(!enabled())
		var/list/kept = islist(round_state) ? round_state["transfer"] : null
		carried_capture = valid_transfer_capture(kept) ? kept.Copy() : null
		return
	ledger_base = null
	applied = list()
	var/list/capture = islist(round_state) ? round_state["transfer"] : null
	if(valid_transfer_capture(capture))
		if(capture["generation"] == round_state["generation"])
			loaded_source_death_candidates = managed_source_death_candidates()
	else
		var/generation = islist(round_state) && istext(round_state["generation"]) ? round_state["generation"] : "unsaved"
		capture = list("generation" = generation, "effects" = list(), "ledger_seq" = 0)
	// A resetting raid world never saves: each boot is a new map that adopts
	// the agent's ledger (region_raid_reset.dm).
	if(region_raid_resets())
		capture = list("generation" = "raid-[world.realtime]-[rand(1, 999999)]", "effects" = list(), "ledger_seq" = 0, "fresh" = 1)
	loaded_capture = capture
	if(!reconcile_pending)
		reconcile_pending = TRUE
		spawn(0)
			reconcile_loop()

// Retries until the agent answers; until then no effect can be applied.
/datum/transfer_bridge/proc/reconcile_loop()
	var/list/witnessed_capture
	var/list/death_view
	for(var/attempt in 1 to 1000000)
		var/list/capture = loaded_capture
		var/list/candidates = loaded_source_death_candidates
		if(capture != witnessed_capture)
			witnessed_capture = capture
			death_view = managed_source_death_home_view(current_managed_source_deaths(candidates))
			if(capture != loaded_capture) continue
		// An expedition slot holds one land after another: the agent adopts a land
		// placed there since the last one it reconciled (region.py reconcile_load).
		// Not kept in the capture, which a save may repeat (valid_transfer_capture).
		var/list/asked = capture.Copy()
		if(death_view)
			var/list/records = current_managed_source_deaths(candidates)
			if(records.len)
				var/list/death_snapshot = death_view.Copy()
				death_snapshot["records"] = records
				asked["managed_source_deaths"] = death_snapshot
		if(shard_group && shard_group.kind == "EXPEDITION")
			var/list/land = expedition_land()
			asked["world"] = land ? "[land["key"]]|[land["placed"]]" : "free"
		var/list/answer = request("/load", asked)
		if(capture != loaded_capture) continue
		if(answer)
			reconcile_pending = FALSE
			loaded_source_death_candidates = null
			var/list/result = answer["ok"] ? answer["result"] : null
			if(islist(result) && isnum(result["ledger_seq"]))
				// A save running now must neither list replayed effects it did
				// not capture, nor capture replayed bodies under the loaded
				// generation; it reports the old generation, which the agent
				// ignores, and the replay waits for it. A load still restoring
				// the world is waited for too.
				while(persistence_active_operation || persistence_save_active())
					sleep(10)
				ledger_base = result["ledger_seq"]
				settles = result["settles"] ? TRUE : FALSE
				replay(result["replay"])
				if(!polling)
					polling = TRUE
					spawn(0)
						poll_inactive_dispatch(src)
						poll_loop()
			else
				hold_reason = answer["error"] || "reconcile refused"
				message_admins("Transfer agent refused the loaded save: [hold_reason]. Transfers stay paused until an operator resolves it.")
				warn_held()
			return
		sleep(600)
	reconcile_pending = FALSE
	loaded_source_death_candidates = null

// The directory version binds a death observation. Ordinary transfer
// reconciliation still works when the directory cannot be verified.
/datum/transfer_bridge/proc/managed_source_death_home_view(list/records)
	if(!records?.len) return null
	var/list/first = records[1]
	var/list/answer = request("/lobby/account-status", list("ckey" = first["owner"]))
	var/list/status = answer?["result"]
	if(!answer?["ok"] || !islist(status) || status["group"] != first["group"] || status["region"] != first["region"] || !istext(status["epoch"]) || !length(status["epoch"]) || !isnum(status["rev"]) || !isnum(status["home_ttl"]) || status["home_ttl"] <= 0) return null
	return list("epoch" = status["epoch"], "rev" = status["rev"])

// Applies journaled character effects that the loaded save does not hold, in
// the order they happened, and lists them for the next save. Called only when
// no world operation is running, and never sleeps, so no save sees a half-replayed world.
// Each effect is listed before its world change, like begin_effect, so a
// runtime in one cannot make the next load build it a second time.
/datum/transfer_bridge/proc/keyed_vehicle_id(list/payloads)
	if(!islist(payloads)) return null
	for(var/item in payloads)
		if(!istext(item)) continue
		var/list/P
		try
			P = json_decode(item)
		catch
			continue
		if(!islist(P) || P["kind"] != "character") continue
		for(var/field in list("vehicle", "plane"))
			var/list/V = P[field]
			var/list/record = islist(V) ? V["record"] : null
			var/list/nodes = islist(record) ? record["nodes"] : null
			var/list/root = islist(nodes) && nodes.len ? nodes[1] : null
			var/list/scalars = islist(root) ? root["scalars"] : null
			var/vid = islist(scalars) ? scalars["keyed_vehicle_id"] : null
			if(istext(vid) && length(vid) == 32) return vid
	return null

/datum/transfer_bridge/proc/replay(list/entries)
	if(!islist(entries)) return
	var/count = 0
	for(var/list/entry in entries)
		var/effect_id = entry["effect_id"]
		if(!istext(effect_id) || (effect_id in applied) || !islist(entry["payloads"])) continue
		var/kind = entry["kind"]
		if(!(kind in list("remove", "credit", "return"))) continue
		applied += effect_id
		count++
		var/keyed_id = keyed_vehicle_id(entry["payloads"])
		if(keyed_id)
			if(kind == "remove")
				if(pending_imported_key_effects)
					pending_imported_key_effects -= keyed_id
			else
				LAZYINITLIST(pending_imported_key_effects)
				pending_imported_key_effects[keyed_id] = effect_id
		try
			// An uncrewed freighter's flight (space/orbit_freight.dm).
			if(orbit_freight_payloads(entry["payloads"]))
				if(kind == "remove")
					orbit_freight_replay_departure(entry["payloads"])
				else
					orbit_freight_arrive(entry["payloads"], kind == "credit")
			else if(kind == "remove")
				region_travel_replay_departure(entry["payloads"])
			else
				region_travel_arrive(entry["payloads"], kind == "credit", region_travel_arrival_turf(), TRUE, entry["return_scholars"])
		catch(var/exception/E)
			message_admins("Transfer agent: replaying [effect_id] failed: [E]. Check the arrival point.")
			log_game("Transfer agent: replaying [effect_id] failed: [E]")
	if(count)
		message_admins("Transfer agent: replayed [count] character trip effect\s the loaded save did not hold yet.")

// -- arrivals and returns ------------------------------------------------

// Imports goods that peers committed to this world, and takes back goods a peer
// refused, into the first trade post. Nothing happens without a trade post.
/datum/transfer_bridge/proc/poll_loop()
	while(enabled())
		sleep(poll_interval)
		if(ready() && !persistence_save_active())
			if(poll_busy) continue
			poll_busy = TRUE
			try
				if(unsettled.len) settle_lost_effects()
				poll_once()
			catch(var/exception/E)
				poll_busy = FALSE
				throw E
			poll_busy = FALSE
			if(world.time >= next_pigeon_poll)
				next_pigeon_poll = world.time + 50
				pigeon_flight_poll(src) // pigeon_flights.dm

/datum/transfer_bridge/proc/poll_now()
	if(!ready() || persistence_save_active() || poll_busy) return
	poll_busy = TRUE
	try
		if(unsettled.len) settle_lost_effects()
		poll_once()
	catch(var/exception/E)
		poll_busy = FALSE
		throw E
	poll_busy = FALSE

/datum/transfer_bridge/proc/poll_once()
	// Retry only trips the world never applied. The agent refuses to void a
	// removal once a save has confirmed it, even if the first reply was lost.
	var/list/cancellations = unapplied_key_cancellations
	if(length(cancellations))
		var/trip = cancellations[1]
		var/list/cancel = request("/vehicle-lock/cancel", list("trip" = trip))
		if(cancel?["ok"]) cancellations -= trip
	// Retry the exact latest completed save if its acknowledgement was lost.
	if(ship_placement_capture && !persistence_active_operation && fexists("map_saves/save_complete.txt") && trim(file2text("map_saves/save_complete.txt")) == ship_placement_capture["generation"])
		report_completed_save(ship_placement_capture, null)
	var/polled_ledger = ledger_base
	var/list/polled_applied = applied
	var/list/state = status(applied.Copy())
	if(!islist(state) || !islist(state["pending_transfers"]) || !islist(state["active"])) return
	pigeon_route = state["pigeon_route"] ? TRUE : FALSE
	// A save can acknowledge an effect or a load can replace the applied list
	// while the status reply is in flight. Wait for a fresh snapshot then.
	if(ready() && polled_ledger == ledger_base && polled_applied == applied && !persistence_active_operation && !persistence_save_active())
		recover_freight_credit(state["freight_credit"])
	var/list/directions = list()
	for(var/list/row in state["active"])
		if(istext(row["transfer_id"])) directions[row["transfer_id"]] = row["direction"]
	var/list/kinds = islist(state["pending_kinds"]) ? state["pending_kinds"] : list()
	var/list/key_locks = state["pending_vehicle_locks"]
	for(var/transfer_id in state["pending_transfers"])
		if(!istext(transfer_id)) continue
		var/list/transfer_kinds = kinds[transfer_id]
		if(directions[transfer_id] == "in" && islist(transfer_kinds) && ("ship_placement" in transfer_kinds))
			poll_ship_placement(transfer_id, state["pending_ship_attempts"]?[transfer_id])
			continue
		if(islist(transfer_kinds) && ("character" in transfer_kinds))
			poll_character(transfer_id, directions[transfer_id] == "in", key_locks?[transfer_id])
			continue
		if(islist(transfer_kinds) && ("freight" in transfer_kinds))
			poll_freight(transfer_id, directions[transfer_id] == "in")
			continue
		var/obj/structure/transfer_trade_post/post = transfer_trade_arrival_post()
		if(!post) return
		var/turf/post_turf = get_turf(post)
		var/incoming = directions[transfer_id] == "in"
		if(("[transfer_id]:[incoming ? "credit" : "return"]") in applied) continue
		var/list/result = incoming ? begin_import(transfer_id) : begin_return(transfer_id)
		if(!result) continue
		// The effect is recorded; credit it now, without sleeping.
		if(QDELETED(post)) post = transfer_trade_arrival_post() || new /obj/structure/transfer_trade_post(post_turf)
		transfer_trade_credit(post, result["payloads"], incoming)

// Travellers (region_travel.dm) arrive at a gate or a late-join point rather
// than a trade post. Nothing is imported while the world has neither.
/datum/transfer_bridge/proc/poll_character(transfer_id, incoming, list/vehicle_lock)
	if(("[transfer_id]:[incoming ? "credit" : "return"]") in applied) return
	var/turf/T = region_travel_arrival_turf()
	if(!T) return
	// Install the committed lock before importing/building the axis. If disk
	// provisioning fails, leave the entire transfer pending and uncredited.
	if(incoming && vehicle_lock && (!ready() || persistence_save_active() || !vehicle_key_service.accept_crossing_lock(transfer_id, vehicle_lock)))
		return
	var/list/result = incoming ? begin_import(transfer_id, TRUE) : begin_return(transfer_id, TRUE)
	if(!result) return
	// The effect is recorded; build the character now, without sleeping. If the
	// arrival point went away during the request, the build picks another.
	if(incoming && vehicle_lock)
		LAZYINITLIST(pending_imported_key_effects)
		pending_imported_key_effects[vehicle_lock["vehicle"]] = result["effect_id"]
	region_travel_arrive(result["payloads"], incoming, T, FALSE, result["return_scholars"])
	if(incoming && vehicle_lock)
		shard_group.request_save_soon()

// Retry a committed ship as one batch. No successful placement is exposed
// to players or acknowledged by the agent before a world save captures it.
/datum/transfer_bridge/proc/poll_ship_placement(transfer_id, list/ship_attempt = null)
	if(!ready() || map_storage.ship_placement_fault || persistence_active_operation || persistence_save_active() || length(applied) >= TRANSFER_CAPTURE_MAX / 2) return
	var/list/claims = ship_placement_claims
	var/list/claim = claims[transfer_id]
	if(!claim)
		var/list/next_attempt = (islist(ship_attempt) && istext(ship_attempt?["manifest_hash"]) && isnum(ship_attempt?["next_attempt"]) && istext(ship_attempt?["load_epoch"])) ? ship_attempt : null
		if(!next_attempt)
			var/list/answer = request("/ship/import-status", list("transfer_id" = transfer_id))
			var/list/result = answer?["result"]
			next_attempt = result?["attempt"]
		if(claims != ship_placement_claims || !ready() || !istext(next_attempt?["manifest_hash"]) || !isnum(next_attempt?["next_attempt"]) || !istext(next_attempt?["load_epoch"])) return
		claim = list("transfer_id" = transfer_id, "manifest_hash" = next_attempt["manifest_hash"], "attempt" = next_attempt["next_attempt"], "load_epoch" = next_attempt["load_epoch"], "nonce" = md5("[world.realtime]|[world.time]|[rand(1, 2147483647)]|[transfer_id]"))
		claims[transfer_id] = claim
	if(claim["release_pending"])
		var/list/released = request("/ship/import-release", claim)
		if(released?["ok"]) claims -= transfer_id
		return
	var/list/answer = request("/ship/import-claim", claim)
	if(claims != ship_placement_claims || !ready() || persistence_active_operation || persistence_save_active()) return
	if(!answer) return // The reply may be lost; retry the identical witness.
	if(!answer["ok"])
		claims -= transfer_id // A definitive refusal did not authorize placement.
		return
	var/list/result = answer["result"]
	var/effect_id = result?["effect_id"]
	if(!istext(effect_id)) return
	if(effect_id in applied)
		claims -= transfer_id
		return
	var/list/arrival
	try
		arrival = sea_crossing_place_claim(result["payloads"])
	catch(var/exception/error)
		// An unexpected partial build is not safe to release or save. A reload
		// of the preceding completed checkpoint voids the tentative credit.
		map_storage.ship_placement_fault = TRUE
		message_admins("Ship arrival hit an unexpected build error. Saves are held until the last complete checkpoint is reloaded.")
		log_game("Transfer bridge: ship placement failed ([error]); reload the last complete checkpoint.")
		return
	if(!arrival)
		claim["release_pending"] = TRUE
		var/list/released = request("/ship/import-release", claim)
		if(released?["ok"]) claims -= transfer_id
		return
	// Nothing below the agent call yields before the whole arrival is applied.
	ship_placement_applied[effect_id] = arrival
	applied += effect_id
	claims -= transfer_id
	shard_group.request_save_soon()

// An uncrewed freighter's cargo (space/orbit_freight.dm) lands at the party's
// station or launch complex, or comes back where it left.
/datum/transfer_bridge/proc/poll_freight(transfer_id, incoming)
	if(("[transfer_id]:[incoming ? "credit" : "return"]") in applied) return
	var/list/result = incoming ? begin_import(transfer_id, TRUE) : begin_return(transfer_id, TRUE)
	if(!result) return
	// The effect is recorded; unpack the cargo now, without sleeping.
	orbit_freight_arrive(result["payloads"], incoming)

/// Applies a journaled freight credit whose original reply was missed by the running world.
/datum/transfer_bridge/proc/recover_freight_credit(list/credit)
	if(!islist(credit) || credit["kind"] != "credit" || length(applied) >= TRANSFER_CAPTURE_MAX / 2) return
	var/effect_id = credit["effect_id"]
	var/list/payloads = credit["payloads"]
	if(!istext(effect_id) || (effect_id in applied) || !islist(payloads) || !orbit_freight_payloads(payloads)) return
	applied += effect_id
	orbit_freight_arrive(payloads, TRUE)

/map_storage/transfer_capture(generation)
	return transfer_bridge.capture(generation)

/map_storage/transfer_saved(list/capture)
	transfer_bridge.saved(capture, persistence_active_operation?.managed_saved_deaths)

/map_storage/transfer_loaded(list/round_state)
	transfer_bridge.loaded(round_state)
