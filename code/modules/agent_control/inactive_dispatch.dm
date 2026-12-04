// Characters sends typed requests through the existing private transfer agent.
// The home polls only while running. This path never spawns, travels or wakes a body.

/datum/character_slot_window/proc/dispatch_inactive_job(client/C, account, slot, action)
	set waitfor = FALSE
	if (!C || directory[account] != C)
		return
	var/list/state = character_slot_state(account, TRUE)
	var/active = C.character_slot
	// Reclaim and status only ask the home about a job already granted, so they need
	// the transfer agent, not this world's own job authority (the gateway has none).
	var/remote_ok = (action in list("reclaim", "status")) ? transfer_bridge?.enabled() : inactive_slot_world_key()
	if (!remote_ok || inactive_slot_local_world() || slot == active || !character_slot_open(state, slot))
		to_chat(C, SPAN_WARNING("The character selection or home directory is unavailable."))
		return
	if (action in list("gather_flint", "study_toolmaking", "complete_work_orders"))
		var/mob/living/human/H = C.mob
		if (active != state["active"] || !istype(H) || H.stat == DEAD || H.client != C || H.persistence_owner_ckey != owner_key_for(account, active))
			to_chat(C, SPAN_WARNING("Join as your active character before assigning an inactive job."))
			return
		agent_control.reload()
		var/refusal = agent_player_link_refusal(account, null, TRUE)
		if (!agent_control.inactive_slot_controller() || refusal)
			to_chat(C, SPAN_WARNING(refusal || "Inactive character jobs are disabled on this server."))
			return
	var/owner = owner_key_for(account, slot)
	var/list/command = list("id" = md5("inactive-dispatch|[world.realtime]|[owner]|[rand(1, 1000000000)]"), "owner" = owner, "active" = owner_key_for(account, active), "action" = action, "selection" = state["selection"])
	var/result = inactive_dispatch_submit(command)
	if (directory[account] == C)
		to_chat(C, SPAN_NOTICE(inactive_dispatch_message(result)))

/proc/inactive_dispatch_submit(list/command)
	var/started = world.timeofday
	var/list/reply = transfer_bridge.request("/inactive-dispatch/submit", command)
	if (reply?["result"]?["state"] != "QUEUED")
		return reply?["result"]?["state"]
	while (world.timeofday >= started && world.timeofday - started < 14 SECONDS)
		sleep(5)
		reply = transfer_bridge.request("/inactive-dispatch/status", command)
		var/state = reply?["result"]?["state"]
		if (state != "WAITING")
			return state
	return null

/proc/inactive_dispatch_message(result)
	switch (result)
		if ("ASSIGNED")
			return "The character's home accepted the AI job. Check AI job to see its current status."
		if ("RECLAIMED")
			return "You reclaimed AI control of that character."
		if ("WAITING_WORKER")
			return "The job is waiting for the configured AI worker."
		if ("WORKING")
			return "The AI job is in progress."
		if ("NO_JOB")
			return "That character has no active AI job."
		if ("UNLINKED")
			return "AI jobs require a current linked Discord account."
		if ("VERIFIER_UNAVAILABLE")
			return "The character's home could not check Discord verification."
		if ("DISABLED")
			return "Inactive character jobs are disabled in that land."
		if ("OFFLINE")
			return "The character's home is offline or its job service is unavailable. No wake was requested."
		if ("NO_HOME")
			return "This character has no confirmed home."
		if ("PENDING", "TRAVELLING")
			return "The character is travelling or awaiting custody. Try after arrival."
		if ("ACTIVE_SLOT")
			return "Your active character selection changed. Reopen Characters and try again."
		if ("BUSY")
			return "An inactive job or request is already running. Check its status or reclaim it."
		if ("INELIGIBLE")
			return "The job needs an eligible awake character and its normal requirements in the home land."
	return "The home directory or job reply could not be confirmed. Use Check AI job before trying again."

/proc/inactive_dispatch_current(list/command, list/state)
	var/elapsed = world.timeofday - command["started"]
	return elapsed >= 0 && elapsed < command["remaining_ds"] && state["selection"] == command["selection"] && state["active"] == owner_key_slot(command["active"])

/datum/transfer_bridge/proc/poll_inactive_dispatch()
	set waitfor = FALSE
	while (src == transfer_bridge && enabled())
		sleep(2 SECONDS)
		if (src != transfer_bridge || !ready() || region_gateway_here() || persistence_save_active())
			continue
		agent_control.reload()
		if (!agent_control.inactive_slot_agent && !length(agent_control.inactive_slot_jobs))
			continue
		process_one_inactive_dispatch()

/datum/transfer_bridge/proc/process_one_inactive_dispatch()
	var/started = world.timeofday
	var/list/reply = request("/inactive-dispatch/take", list())
	var/list/command = reply?["result"]?["command"]
	if (islist(command))
		command["started"] = started
		agent_control.execute_inactive_dispatch(src, command)

/datum/agent_control/proc/execute_inactive_dispatch(datum/transfer_bridge/bridge, list/command)
	set waitfor = FALSE
	var/owner = command["owner"]
	var/account = owner_key_account(owner)
	var/slot = owner_key_slot(owner)
	var/active = command["active"]
	var/active_slot = owner_key_slot(active)
	var/action = command["action"]
	var/grant = command["grant"]
	var/result = "UNAVAILABLE"
	if (bridge == transfer_bridge && account && slot && active_slot && slot != active_slot && owner_key_account(active) == account && istext(grant) && length(grant) == 32)
		result = apply_inactive_dispatch(command, account, slot, active_slot, action)
	var/list/reply = bridge.request("/inactive-dispatch/finish", list("id" = command["id"], "grant" = grant, "state" = result))
	// A lost or expired receipt cannot leave an assignment running unseen.
	if (result == "ASSIGNED")
		var/datum/agent_character/inactive_slot/J = inactive_slot_jobs?[account]
		if (J?.owner != owner || J.grant_id != grant || J.status != "assigning")
			return
		if (!reply?["result"]?["accepted"] || !inactive_dispatch_current(command, character_slot_state(account, TRUE)))
			J.finish_job("stopped", "The Characters request could not be confirmed.")
			return
		J.activate()
		J.current()

/datum/agent_control/proc/apply_inactive_dispatch(list/command, account, slot, active_slot, action)
	if (action == "status" || action == "reclaim")
		var/datum/agent_character/inactive_slot/J = inactive_slot_jobs?[account]
		if (J?.owner != command["owner"] || J.grant_id != command["grant"])
			return "NO_JOB"
		if (action == "reclaim")
			return reclaim_inactive_slot(J.owner) ? "RECLAIMED" : "NO_JOB"
		if (J.status == "assigning" || J.current())
			return J.status == "working" ? "WORKING" : "WAITING_WORKER"
		return "NO_JOB"
	if (!(action in list("gather_flint", "study_toolmaking", "complete_work_orders")) || command["grant"] != command["id"])
		return "UNAVAILABLE"
	if (!isnum(command["remaining_ds"]) || command["remaining_ds"] < 55)
		return "UNAVAILABLE"
	if (!inactive_dispatch_current(command, character_slot_state(account, TRUE)) || directory[account]?.character_slot == slot)
		return "ACTIVE_SLOT"
	if (!inactive_slot_controller())
		return "DISABLED"
	if (!agent_player_links_current(TRUE))
		return "VERIFIER_UNAVAILABLE"
	if (!agent_player_discord_link(account))
		return "UNLINKED"
	var/datum/agent_character/inactive_slot/live = inactive_slot_jobs?[account]
	if (live?.status == "assigning" || live?.current())
		return "BUSY"
	return start_inactive_slot_job(account, active_slot, slot, action, null, command) ? "INELIGIBLE" : "ASSIGNED"
