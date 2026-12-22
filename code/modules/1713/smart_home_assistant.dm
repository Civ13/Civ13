// Smart home phase 3: open questions go to the Ask for help model.
//
// A line the fixed commands do not know becomes a Player Help request of the
// "assistant" kind: the question, the hub's devices and their states, and the
// actions the speaker may have the hub take. It uses the speaker's own account,
// so the usual per-account limits apply. The model answers in plain text and may
// name ONE action from that short list (switch a light or plug, set a timer, set
// the heating). The hub checks the action again here before running it: the
// speaker must still be a resident, the device must still be paired and of a
// kind the model may switch. Doors, hatches, airlocks, life support, docking,
// thrusters and the alarm are never reachable this way.
//
// When the helper is offline or slow the hub says so in one line, names the
// fixed commands that match the question's words, and points to Ask for help.
#define SMART_ASSISTANT_SPOKEN 400
#define SMART_ASSISTANT_DEVICES 24

// Devices the model may switch on or off.
/// Returns TRUE when the assistant is allowed to switch structure S on or off.
/proc/smart_assistant_switchable(obj/structure/S)
	if (!S || !smart_switchable_kind(S.smart_kind()))
		return FALSE
	if (istype(S, /obj/structure/life_support) || istype(S, /obj/structure/simple_door) || istype(S, /obj/structure/habitat_core) || istype(S, /obj/structure/orbit_thruster) || istype(S, /obj/structure/docking_port))
		return FALSE
	return TRUE

/// Returns the list of actions the smart home assistant can perform.
/proc/smart_assistant_actions()
	return list("switch_on", "switch_off", "timer", "heating")

/// Builds the list of hub, device and action information sent to the help assistant for the given access level.
/obj/structure/smart_hub/proc/assistant_context(level)
	var/list/rows = list()
	for (var/obj/structure/S in devices())
		if (rows.len >= SMART_ASSISTANT_DEVICES)
			break
		rows += list(list("label" = S.smart_label, "kind" = S.smart_kind(), "state" = copytext("[device_state(S)]", 1, 61), "switchable" = smart_assistant_switchable(S) ? TRUE : FALSE))
	var/list/context = list("version" = 1, "hub_name" = hub_name, "access" = level >= SMART_RESIDENT ? "resident" : "guest", "time_of_day" = smart_period_now())
	context["devices"] = level >= SMART_RESIDENT ? rows : list()
	context["actions"] = level >= SMART_RESIDENT ? smart_assistant_actions() : list()
	if (!isnull(heating_target))
		context["heating_target"] = heating_target
	return context

// Called by run_command for a line no fixed command matched.
/// Sends command from M to the help assistant service and returns a reply text, or null while waiting for the answer.
/obj/structure/smart_hub/proc/assistant_ask(mob/M, command)
	if (!M || !M.client || !command)
		return assistant_offline(command)
	if (assistant_slot)
		return "I'm still thinking about the last question."
	var/result = player_help_service.enqueue_assistant(M.client, command, assistant_context(access_level(M)))
	if (!islist(result))
		return istext(result) ? result : assistant_offline(command)
	var/list/sent = result
	assistant_slot = sent["slot"]
	assistant_id = sent["id"]
	assistant_deadline = sent["deadline"]
	SET_WEAK(assistant_asker, M)
	processing_objects |= src
	return "Let me think."

// The fixed commands that share a word with the question.
/// Returns a reply suggesting built-in commands when the assistant is unavailable for command.
/obj/structure/smart_hub/proc/assistant_offline(command)
	var/list/hints = list()
	var/list/table = list(
		"light" = "lights on", "lamp" = "lights on", "dark" = "lights on",
		"door" = "lock up", "lock" = "lock up",
		"timer" = "timer 5 minutes", "minute" = "timer 5 minutes",
		"warm" = "heating 20", "cold" = "heating 20", "heat" = "heating 20", "temperature" = "temperature",
		"fridge" = "what's in the fridge", "food" = "what's in the fridge",
		"plant" = "do the plants need water", "water" = "do the plants need water", "garden" = "do the plants need water",
		"who" = "who's at the door", "visitor" = "who's at the door",
		"alarm" = "arm alarm", "intruder" = "arm alarm",
		"factory" = "factory status", "machine" = "factory status",
		"routine" = "routines", "dusk" = "routines")
	for (var/word in splittext(smart_clean_text(command, 200), " "))
		for (var/key in table)
			if (findtext(word, key) == 1 && !(table[key] in hints))
				hints += table[key]
	var/reply = "I can't answer questions right now."
	if (hints.len)
		reply += " Try: [jointext(hints.Copy(1, min(hints.len, 3) + 1), ", ")]."
	else
		reply += " Say \"[hub_name], help\" for my commands."
	return "[reply] You can still use Ask for help."

/// Checks whether the assistant has answered or timed out, and speaks the reply if it has.
/obj/structure/smart_hub/proc/assistant_poll()
	if (!assistant_slot)
		return
	var/list/response = player_help_service.matching_response(assistant_slot, assistant_id)
	if (islist(response))
		var/reply = assistant_answer(response)
		player_help_service.clear_slot(assistant_slot)
		assistant_done()
		if (reply && operational())
			speak(reply, assistant_voice && !QDELETED(assistant_voice) ? assistant_voice : src)
	else if (world.time >= assistant_deadline)
		player_help_service.clear_slot(assistant_slot)
		assistant_done()
		if (operational())
			speak("Sorry, that took too long. Ask again later, or use Ask for help.")

/// Clears the hub's pending assistant request.
/obj/structure/smart_hub/proc/assistant_done()
	assistant_slot = null
	assistant_id = null
	SET_WEAK(assistant_asker, null)

// The spoken reply to a helper response, after running at most one action.
/// Turns an assistant response into the text the hub speaks, running any requested action.
/obj/structure/smart_hub/proc/assistant_answer(list/response)
	if (!islist(response))
		return null
	if (response["status"] == "rate_limited" || response["status"] == "busy" || response["status"] == "pending")
		return "I'm busy. Ask me again in a moment."
	var/answer = response["answer"]
	if (response["status"] != "ok" || !istext(answer) || !length(answer))
		return "I couldn't answer that. Try Ask for help."
	answer = trim(replacetext(replacetext(answer, "\n", " "), ascii2text(13), " "))
	if (length(answer) > SMART_ASSISTANT_SPOKEN)
		answer = copytext(answer, 1, SMART_ASSISTANT_SPOKEN - 2) + "..."
	var/done = assistant_action(response["action"], assistant_asker)
	return html_encode(done ? "[answer] [done]" : answer)

// Runs one action named by the model, re-checked from scratch. Returns what
// happened, or null when there was no usable action.
/// Runs the action requested by the assistant on behalf of asker, if they are a resident. Returns reply text or null.
/obj/structure/smart_hub/proc/assistant_action(list/action, mob/asker)
	if (!islist(action) || !(action["name"] in smart_assistant_actions()))
		return null
	if (!asker || QDELETED(asker) || access_level(asker) < SMART_RESIDENT)
		return "Only residents can have me switch things."
	switch (action["name"])
		if ("switch_on", "switch_off")
			var/target = action["target"]
			if (!istext(target))
				return null
			for (var/obj/structure/S in devices())
				if (S.smart_label == target)
					if (!smart_assistant_switchable(S))
						return "I can't switch [S.smart_label] for you."
					S.smart_off = action["name"] == "switch_off"
					return "[capitalize(S.smart_label)] [S.smart_off ? "off" : "on"]."
			return "I can't find [target]."
		if ("timer")
			var/seconds = action["value"]
			if (!isnum(seconds) || seconds != round(seconds) || seconds < 1 || seconds > 3600)
				return null
			return timer_command(list("[seconds]", "seconds"))
		if ("heating")
			var/target = action["value"]
			if (!isnum(target))
				return null
			return set_heating(target)
	return null

// Player Help: queue a hub's question. Returns list(slot, id, deadline) or a
// refusal line for the hub to say.
/// Queues a smart home assistant question from client C with its context. Returns null if it cannot be queued.
/datum/player_help_service/proc/enqueue_assistant(client/C, question, list/context)
	if (!C || !istext(question) || !length(question))
		return null
	if (!available())
		return null
	if (length(question) > 500)
		return "Please ask something shorter."
	var/account = account_key(C)
	var/slot = reserve(account)
	if (!isnum(slot))
		return slot
	serial++
	var/id = "[world.realtime]-[rand(1, 999999)]-[serial]"
	var/list/request = list("id" = id, "account" = account, "question" = question, "game_context" = game_context(C.mob), "assistant" = context)
	if (request_size(request) > 16384)
		clear_slot(slot)
		return "That is too much to ask at once."
	fdel("[root][slot].ready")
	fdel("[root][slot].request.json")
	fdel("[root][slot].response.json")
	if (!write_request(slot, request))
		clear_slot(slot)
		return null
	var/deadline = world.time + request_timeout_seconds * 10
	pending["[slot]"] = list("id" = id, "account" = account, "assistant" = TRUE, "deadline" = deadline)
	return list("slot" = slot, "id" = id, "deadline" = deadline)

#undef SMART_ASSISTANT_SPOKEN
#undef SMART_ASSISTANT_DEVICES
