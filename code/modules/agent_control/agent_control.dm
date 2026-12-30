// Authenticated agent control over world/Topic (docs/agent-control.md).
//
// Disabled unless config/agent-control.txt exists with at least one agent line.
// Every request needs a named agent and its secret token, comes from an allowed
// address (loopback only unless the file names another address) and is limited
// to the scopes that agent was granted. Tokens never enter any log. Mutating
// actions are written to the admin log and announced to online admins; reads go
// to the game log.

#define AGENT_CONTROL_CONFIG "config/agent-control.txt"
#define AGENT_CONTROL_MAX_RESPONSE 60000
#define AGENT_CONTROL_MAX_FAILURES 5
#define AGENT_CONTROL_LOCKOUT 6000
#define AGENT_CONTROL_RATE_PER_SECOND 30
#define AGENT_CONTROL_RATE_PLAY 480 // the page inside Discord reads each viewer's next frame 20 times a second
// BYOND keeps a reply of up to 4096 bytes back for a tenth of a second before sending it, and
// sends a longer one at once. A request with swift=1 has its short replies filled up with blanks.
#define AGENT_CONTROL_SWIFT_BYTES 4200
#define AGENT_CONTROL_MAX_JOBS 64
#define AGENT_CONTROL_MAX_TEXT 4096
// Agent control list cap: code/__defines/agent_control.dm

var/global/datum/agent_control/agent_control = new

// Mobs an agent may drive, keyed by the mob. Read on hot message paths, so it
// stays a plain associative list and is checked with .len first.
var/global/list/agent_characters = list()

/datum/agent_identity
	var/name
	var/token
	var/list/scopes = list()
	var/rights = 0
	var/rate_window = 0
	var/rate_count = 0
	var/mob/agent_proxy/proxy // owned
	var/scripted = FALSE // an away worker's own steps (faction_away_work.dm): nobody reads their results or logs

/// Returns TRUE when this agent has the given scope or all scopes.
/datum/agent_identity/proc/has_scope(scope)
	return ("*" in scopes) || (scope in scopes)

/// Returns this agent's proxy mob, creating it if needed.
/datum/agent_identity/proc/get_proxy()
	if (!proxy)
		proxy = new /mob/agent_proxy(src)
	return proxy

/datum/agent_control
	var/config_text
	var/swift = FALSE // whether the request being answered asked for its reply at once
	var/swift_blanks
	var/list/agents = list()
	var/list/allowed_addresses = list("127.0.0.1")
	var/allow_handover = FALSE
	var/disconnect_protection_agent
	var/list/disconnect_protection_leases
	var/list/disconnect_bed_settling
	var/inactive_slot_agent
	var/list/inactive_slot_jobs
	var/max_characters = 4
	var/list/autospawns = list() // managed agent names from the legacy setting
	var/list/player_binding_owners = list() // worker -> exact slot owner, or FALSE for invalid/conflicted configuration
	var/list/player_bindings = list() // exact slot owner -> worker and world group
	var/list/managed_sessions = list() // worker -> dedicated enrollment, or FALSE on error
	var/list/managed_session_workers = list() // exact dedicated slot owner -> worker, or FALSE on conflict
	var/list/managed_first_joins = list() // slot -> active managed Join admission
	var/list/last_watch = list() // agent name -> world.time it last listed its characters
	var/list/failures = list()
	var/list/locked_until = list()
	var/list/jobs = list()
	var/next_job = 1
	var/datum/agent_identity/current_agent
	var/current_actor // who is behind the current request (the optional actor field), for the logs

/// Reloads the settings and returns TRUE when at least one agent is configured.
/datum/agent_control/proc/enabled()
	reload()
	return agents.len > 0

// Re-parse only when the file text changes. Invalid lines are ignored and
// reported to the server log by line number, never by content.
/// Reloads the agent settings from the config file if it changed.
/datum/agent_control/proc/reload()
	var/text = fexists(AGENT_CONTROL_CONFIG) ? file2text(AGENT_CONTROL_CONFIG) : ""
	if (text == config_text)
		return
	config_text = text
	var/list/old_agents = agents
	agents = list()
	allowed_addresses = list("127.0.0.1")
	allow_handover = FALSE
	disconnect_protection_agent = null
	inactive_slot_agent = null
	max_characters = 4
	autospawns = list()
	player_binding_owners = list()
	player_bindings = list()
	managed_sessions = list()
	managed_session_workers = list()
	var/line_number = 0
	for (var/raw in splittext(text, "\n"))
		line_number++
		var/line = trim(replacetext(raw, ascii2text(13), ""))
		if (!length(line) || copytext(line, 1, 2) == "#")
			continue
		var/list/parts = splittext(line, " ")
		var/list/words = list()
		for (var/part in parts)
			if (length(part))
				words += part
		switch (lowertext(words[1]))
			if ("agent")
				if (words.len < 4 || !agent_control_valid_name(words[2]) || !agent_control_valid_token(words[3]))
					world.log << "agent-control: ignored invalid agent line [line_number]"
					continue
				var/datum/agent_identity/A = new
				A.name = words[2]
				A.token = words[3]
				for (var/scope in splittext(lowertext(words[4]), ","))
					if (scope in agent_control_scopes())
						A.scopes += scope
				if (words.len >= 5)
					A.rights = agent_control_parse_rights(words[5])
				var/datum/agent_identity/previous = old_agents[A.name]
				if (previous)
					A.proxy = previous.proxy
					if (A.proxy)
						A.proxy.identity = A
				agents[A.name] = A
			if ("allow_address")
				if (words.len >= 2)
					allowed_addresses |= words[2]
			if ("allow_handover")
				allow_handover = TRUE
			if ("allow_disconnect_protection")
				if (words.len == 2 && agent_control_valid_name(words[2]))
					disconnect_protection_agent = words[2]
				else
					world.log << "agent-control: ignored invalid disconnect protection line [line_number]"
			if ("allow_inactive_slot_jobs")
				if (words.len == 2 && agent_control_valid_name(words[2]))
					inactive_slot_agent = words[2]
			if ("max_characters")
				if (words.len >= 2)
					max_characters = clamp(round(text2num(words[2])), 0, 32)
			// Recognize autospawn <agent> <name> [goal...] without authorizing a spawn.
			if ("autospawn")
				if (words.len < 3 || !agent_control_valid_name(words[2]))
					world.log << "agent-control: ignored invalid autospawn line [line_number]"
					continue
				autospawns[words[2]] = TRUE
			if ("player_binding")
				if (!read_player_binding(words))
					world.log << "agent-control: invalid or conflicting player binding on line [line_number]"
			if ("managed_session")
				if (!read_managed_session(words))
					world.log << "agent-control: invalid or conflicting managed session on line [line_number]"
			else
				world.log << "agent-control: ignored unknown line [line_number]"
	for (var/mob/living/M in agent_characters.Copy())
		var/datum/agent_character/C = agent_characters[M]
		if (C?.owner_agent && autospawns[C.owner_agent])
			C.cancel_queue("cancelled: an ordinary player character is required")
			agent_characters -= M
		if (C?.session_agent && !managed_session_owner(C.session_agent))
			C.end_handover("cancelled: managed session enrollment changed")
	for (var/client/C in clients)
		C.disconnect_protection_owner = null
		update_handover_verbs(C)
	if (disconnect_protection_leases)
		for (var/account in disconnect_protection_leases.Copy())
			revoke_disconnect_protection(account)
	if (disconnect_bed_settling)
		for (var/account in disconnect_bed_settling.Copy())
			revoke_disconnect_protection(account)

// player_binding <worker> <group> <BYOND ckey> <slot>
/datum/agent_control/proc/read_player_binding(list/words)
	if (words.len < 2 || !agent_control_valid_name(words[2]))
		return FALSE
	var/worker = words[2]
	var/worker_seen = (worker in player_binding_owners)
	autospawns[worker] = TRUE
	player_binding_owners[worker] = FALSE
	if (words.len != 5 || !region_id_valid(words[3]) || !persistence_owner_valid(words[4]) || ckey(words[4]) != words[4])
		return FALSE
	var/slot = text2num(words[5])
	if (!(slot in 1 to character_slots_max) || "[slot]" != words[5])
		return FALSE
	var/owner = owner_key_for(words[4], slot)
	var/owner_seen = (owner in player_bindings)
	player_bindings[owner] = FALSE
	if (worker_seen || owner_seen)
		return FALSE
	player_binding_owners[worker] = owner
	player_bindings[owner] = list("worker" = worker, "group" = words[3])
	return TRUE

/datum/agent_control/proc/managed_worker(owner)
	var/list/binding = player_bindings[owner]
	if (!islist(binding) || binding["group"] != shard_group?.group)
		return null
	var/worker = binding["worker"]
	var/datum/agent_identity/A = agents[worker]
	return !(worker in managed_sessions) && player_binding_owners[worker] == owner && A?.has_scope("characters") ? worker : null

// managed_session <worker> <group> <dedicated-id> <slot>
/datum/agent_control/proc/read_managed_session(list/words)
	if (words.len < 2 || !agent_control_valid_name(words[2]))
		return FALSE
	var/worker = words[2]
	var/worker_seen = (worker in managed_sessions)
	managed_sessions[worker] = FALSE
	autospawns[worker] = TRUE
	if (words.len != 5 || !region_id_valid(words[3]) || !is_managed_player_account("managed@[words[4]]"))
		return FALSE
	var/slot = text2num(words[5])
	if (!(slot in 1 to character_slots_max) || "[slot]" != words[5])
		return FALSE
	var/owner = owner_key_for("managed@[words[4]]", slot)
	var/owner_seen = (owner in managed_session_workers)
	managed_session_workers[owner] = FALSE
	if (worker_seen || owner_seen)
		return FALSE
	managed_sessions[worker] = list("owner" = owner, "group" = words[3])
	managed_session_workers[owner] = worker
	return TRUE

/datum/agent_control/proc/managed_session_owner(datum/agent_identity/A)
	if (!A || agents[A.name] != A || A.rights || A.scopes.len != 1 || !("managed_character" in A.scopes) || (A.name in player_binding_owners))
		return null
	var/list/enrollment = managed_sessions[A.name]
	if (!islist(enrollment) || !shard_group?.enabled || enrollment["group"] != shard_group.group)
		return null
	var/owner = enrollment["owner"]
	return managed_session_workers[owner] == A.name ? owner : null

/// Returns the list of scope names an agent can be given.
/proc/agent_control_scopes()
	return list("*", "observe", "vars_read", "vars_write", "call_proc", "admin_verbs", "message", "moderation", "server", "spawn", "characters", "managed_character", "visits", "ooc", "bug_report", "discord_bridge", "discord_watch", "discord_plan", "discord_play", "hotel")

/// Returns TRUE when name is a valid agent name (1 to 32 letters, digits, dashes or underscores).
/proc/agent_control_valid_name(name)
	if (!istext(name) || length(name) < 1 || length(name) > 32)
		return FALSE
	var/static/regex/allowed = regex(@"^[A-Za-z0-9_-]+$")
	return allowed.Find(name)

/// Returns TRUE when token has a valid shape and length.
/proc/agent_control_valid_token(token)
	if (!istext(token) || length(token) < 32 || length(token) > 128)
		return FALSE
	var/static/regex/allowed = regex(@"^[A-Za-z0-9_-]+$")
	return allowed.Find(token)

// Accepts a rank name from config/admin_ranks.txt or a number of R_* flags.
/// Converts value, a number or an admin rank name, into a rights value.
/proc/agent_control_parse_rights(value)
	if (!istext(value))
		return 0
	var/number = text2num(value)
	if (!isnull(number))
		return clamp(round(number), 0, 0xFFFF)
	var/rank_rights = admin_ranks[ckeyEx(value)]
	if (istext(rank_rights))
		rank_rights = text2num(rank_rights)
	return isnum(rank_rights) ? rank_rights : 0

// The actor field is a transport field like request_id: a client that acts for a
// person (the launcher's phone panel names the phone) puts it beside the token,
// never in args. It only labels log lines and grants nothing.
/// Returns the actor name cut to letters, digits, spaces and - _ . ' and 40 characters, or null.
/proc/agent_control_clean_actor(value)
	if (!istext(value))
		return null
	var/out = ""
	for (var/i = 1, i <= length(value) && length(out) < 40, i++)
		var/c = text2ascii(value, i)
		if ((c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 32 || c == 45 || c == 95 || c == 46 || c == 39)
			out += ascii2text(c)
	out = trim(out)
	return length(out) ? out : null

// Same-length comparison that does not stop at the first difference.
/// Returns TRUE when the two tokens are identical, comparing every character.
/proc/agent_control_token_matches(supplied, expected)
	if (!istext(supplied) || !istext(expected) || length(supplied) != length(expected))
		return FALSE
	var/diff = 0
	for (var/i = 1, i <= length(expected), i++)
		if (text2ascii(supplied, i) != text2ascii(expected, i))
			diff++
	return diff == 0

/// Returns the JSON text of payload, with request_id attached, or an error if it is too large.
/datum/agent_control/proc/respond(list/payload, request_id)
	if (request_id)
		payload["request_id"] = request_id
	var/text = json_encode(payload)
	while (length(text) > AGENT_CONTROL_MAX_RESPONSE && agent_look_shortened(payload["result"]))
		text = json_encode(payload)
	if (length(text) > AGENT_CONTROL_MAX_RESPONSE)
		var/list/short = list("ok" = FALSE, "error" = "response_too_large", "detail" = "Narrow the request (fewer vars, smaller radius or limit).")
		if (request_id)
			short["request_id"] = request_id
		text = json_encode(short)
	if (swift && length(text) < AGENT_CONTROL_SWIFT_BYTES)
		text += copytext(swift_blanks, length(text) + 1)
	return text

/// Returns the JSON text of an error response with the given code and detail.
/datum/agent_control/proc/error(code, detail, request_id)
	var/list/payload = list("ok" = FALSE, "error" = code)
	if (detail)
		payload["detail"] = "[detail]"
	return respond(payload, request_id)

// Entry point from /world/Topic. Credentials stay out of the generic Topic log.
/// Handles one request from an agent, checking its address and credentials. Returns the JSON response text.
/datum/agent_control/proc/handle(list/input, addr)
	var/request_id = input["request_id"]
	if (!istext(request_id) || length(request_id) > 64)
		request_id = null
	swift = input["swift"] ? TRUE : FALSE
	if (swift && !swift_blanks)
		swift_blanks = jointext(new /list(AGENT_CONTROL_SWIFT_BYTES + 1), " ")
	if (!enabled())
		return error("disabled", null, request_id)
	var/list/peer = istext(addr) ? splittext(addr, ":") : list("")
	var/host = peer[1]
	if (!(host in allowed_addresses))
		return error("address_not_allowed", null, request_id)
	if (locked_until[host] && world.time < locked_until[host])
		return error("locked_out", "Too many failed authentications; try again later.", request_id)
	var/datum/agent_identity/A = agents[input["agent"]]
	if (!A || !agent_control_token_matches(input["token"], A.token))
		failures[host] = (failures[host] || 0) + 1
		game_log("AGENT", "Failed agent authentication from [host] (attempt [failures[host]]).")
		if (failures[host] >= AGENT_CONTROL_MAX_FAILURES)
			locked_until[host] = world.time + AGENT_CONTROL_LOCKOUT
			failures[host] = 0
			log_admin("AGENT: authentication locked out [host] after repeated failures.")
		if (failures.len > 256)
			failures.Cut(1, 2)
		if (locked_until.len > 256)
			locked_until.Cut(1, 2)
		return error("unauthorized", null, request_id)
	failures -= host
	var/action = input["action"]
	var/now = world.timeofday
	if (now - A.rate_window >= 10 || now < A.rate_window)
		A.rate_window = now
		A.rate_count = 0
	if (++A.rate_count > ((("discord_play" in A.scopes) || ("hotel" in A.scopes) || action == "panel_watch") ? AGENT_CONTROL_RATE_PLAY : AGENT_CONTROL_RATE_PER_SECOND))
		return error("rate_limited", null, request_id)

	var/list/req = list()
	if (istext(input["args"]) && length(input["args"]))
		try
			req = json_decode(input["args"])
		catch
			return error("invalid_args", "args must be a JSON object", request_id)
		if (!islist(req))
			return error("invalid_args", "args must be a JSON object", request_id)
	var/list/spec = agent_control_actions()[action]
	if (!spec)
		return error("unknown_action", "Use the discover action for the catalog.", request_id)
	// A dedicated credential never becomes a general character or admin
	// credential, even if its enrollment is removed or configured incorrectly.
	if ("managed_character" in A.scopes)
		if (spec["scope"] != "characters" || action == "character_spawn" || !managed_session_owner(A))
			return error("forbidden", "This credential is limited to its enrolled managed session.", request_id)
	else if (!A.has_scope(spec["scope"]))
		game_log("AGENT", "[A.name] denied [action]: missing scope [spec["scope"]].")
		return error("forbidden", "Requires scope [spec["scope"]].", request_id)
	// An agent that can change the world counts as playing it (unplayed_since_load.dm).
	if (!(action in list("character_session", "character_join", "orders_list", "ai_slots", "ai_request", "ai_result", "mail_list", "plans_list", "hotel_read", "discord_view", "discord_watch", "discord_plan")) && !(spec["scope"] in list("observe", "vars_read")))
		persistence_note_played("agent [A.name] used [action]")

	// Transport metadata is never accepted from the action's JSON arguments.
	req["_request_id"] = request_id
	current_agent = A
	current_actor = agent_control_clean_actor(input["actor"])
	var/result
	try
		result = dispatch(action, A, req)
	catch(var/exception/E)
		current_agent = null
		current_actor = null
		if (istype(E))
			if (E.name == "agent_control_error")
				return error(E.desc ? copytext(E.desc, 1, findtext(E.desc, ":")) : "failed", copytext(E.desc, findtext(E.desc, ":") + 1), request_id)
			game_log("AGENT", "[A.name] [action] raised [E.name] ([E.file]:[E.line]).")
			return error("runtime_error", "[E.name] ([E.file]:[E.line])", request_id)
		return error("runtime_error", "[E]", request_id)
	current_agent = null
	current_actor = null
	return respond(list("ok" = TRUE, "action" = action, "result" = result), request_id)

// Raised inside actions; handle() turns it into {"ok": false}.
/// Aborts the current agent request with an error code and detail.
/proc/agent_fail(code, detail = "")
	var/exception/E = new("agent_control_error")
	E.desc = "[code]:[detail]"
	throw E

// Audit helpers. Mutating actions always reach the admin log.
/// Logs an agent action to the admin log, and tells admins unless notify_admins is FALSE.
/datum/agent_control/proc/audit(datum/agent_identity/A, action, detail, notify_admins = TRUE)
	var/line = "AGENT [agent_label(A)]: [action][detail ? " - [detail]" : ""]"
	log_admin(line)
	if (notify_admins)
		message_admins(html_encode(line))

/// Logs a read-only agent action to the game log without notifying admins.
/datum/agent_control/proc/audit_read(datum/agent_identity/A, action, detail)
	game_log("AGENT", "[agent_label(A)]: [action][detail ? " - [detail]" : ""]")

/// The agent's name for logs, with the person behind the current request when the client named one.
/datum/agent_control/proc/agent_label(datum/agent_identity/A)
	return current_actor && A == current_agent ? "[A.name] ([current_actor])" : "[A.name]"

// The action catalog. Keep in sync with tools/agent-control/catalog.py; the
// offline test compares the two.
/// Returns the cached table of agent actions and their required scopes.
/proc/agent_control_actions()
	var/static/list/actions = agent_control_actions_table()
	return actions


/// Builds the table of agent actions and their required scopes.
/proc/agent_control_actions_table()
	return list(
		"discover" = list("scope" = "observe"),
		"status" = list("scope" = "observe"),
		"players" = list("scope" = "observe"),
		"inspect" = list("scope" = "observe"),
		"look" = list("scope" = "observe"),
		"context_menu" = list("scope" = "observe"),
		"find" = list("scope" = "observe"),
		"logs" = list("scope" = "observe"),
		"job" = list("scope" = "observe"),
		"get_vars" = list("scope" = "vars_read"),
		"extract" = list("scope" = "vars_read"),
		"extract_read" = list("scope" = "vars_read"),
		"save_record" = list("scope" = "observe"),
		"processes" = list("scope" = "observe"),
		"set_var" = list("scope" = "vars_write"),
		"call_proc" = list("scope" = "call_proc"),
		"list_verbs" = list("scope" = "admin_verbs"),
		"call_verb" = list("scope" = "admin_verbs"),
		"announce" = list("scope" = "message"),
		"admin_pm" = list("scope" = "message"),
		"narrate" = list("scope" = "message"),
		"asay" = list("scope" = "message"),
		"kick" = list("scope" = "moderation"),
		"start_round" = list("scope" = "server"),
		"restart" = list("scope" = "server"),
		"spawn_atom" = list("scope" = "spawn"),
		"delete_atom" = list("scope" = "spawn"),
		"character_spawn" = list("scope" = "characters"),
		"character_list" = list("scope" = "characters"),
		"land_wake" = list("scope" = "characters"),
		"character_session" = list("scope" = "characters"),
		"character_join" = list("scope" = "characters"),
		"character_observe" = list("scope" = "characters"),
		"character_view" = list("scope" = "characters"),
		"character_act" = list("scope" = "characters"),
		"character_queue" = list("scope" = "characters"),
		"character_route" = list("scope" = "characters"),
		"gear_sheet" = list("scope" = "characters"),
		"character_release" = list("scope" = "characters"),
		"visit_status" = list("scope" = "visits"),
		"visit_order" = list("scope" = "visits"),
		"visit_start" = list("scope" = "visits"),
		"orders_list" = list("scope" = "discord_bridge"),
		"orders_post" = list("scope" = "discord_bridge"),
		"orders_cancel" = list("scope" = "discord_bridge"),
		"ai_slots" = list("scope" = "discord_bridge"),
		"ai_request" = list("scope" = "discord_bridge"),
		"ai_result" = list("scope" = "discord_bridge"),
		"mail_list" = list("scope" = "discord_bridge"),
		"mail_send" = list("scope" = "discord_bridge"),
		"plans_list" = list("scope" = "discord_bridge"),
		"plans_answer" = list("scope" = "discord_bridge"),
		"discord_view" = list("scope" = "discord_bridge"),
		"discord_watch" = list("scope" = "discord_watch"),
		"discord_plan" = list("scope" = "discord_plan"),
		"discord_play" = list("scope" = "discord_play"),
		"hotel_read" = list("scope" = "hotel"),
		"hotel_do" = list("scope" = "hotel"),
		"panel_view" = list("scope" = "observe"),
		"panel_watch" = list("scope" = "observe"),
	)

// Direct calls, not call(): BYOND does not propagate agent_fail() exceptions
// out of procs started with call().
/// Runs the named agent action for agent A with request req and returns its result.
/datum/agent_control/proc/dispatch(action, datum/agent_identity/A, list/req)
	switch (action)
		if ("discover") return act_discover(A, req)
		if ("status") return act_status(A, req)
		if ("players") return act_players(A, req)
		if ("inspect") return act_inspect(A, req)
		if ("look") return act_look(A, req)
		if ("context_menu") return act_context_menu(A, req)
		if ("find") return act_find(A, req)
		if ("logs") return act_logs(A, req)
		if ("job") return act_job(A, req)
		if ("get_vars") return act_get_vars(A, req)
		if ("extract") return act_extract(A, req)
		if ("extract_read") return act_extract_read(A, req)
		if ("save_record") return act_save_record(A, req)
		if ("processes") return act_processes(A, req)
		if ("set_var") return act_set_var(A, req)
		if ("call_proc") return act_call_proc(A, req)
		if ("list_verbs") return act_list_verbs(A, req)
		if ("call_verb") return act_call_verb(A, req)
		if ("announce") return act_announce(A, req)
		if ("admin_pm") return act_admin_pm(A, req)
		if ("narrate") return act_narrate(A, req)
		if ("asay") return act_asay(A, req)
		if ("kick") return act_kick(A, req)
		if ("start_round") return act_start_round(A, req)
		if ("restart") return act_restart(A, req)
		if ("spawn_atom") return act_spawn_atom(A, req)
		if ("delete_atom") return act_delete_atom(A, req)
		if ("character_spawn") return act_character_spawn(A, req)
		if ("character_list") return act_character_list(A, req)
		if ("land_wake") return act_land_wake(A, req)
		if ("character_session") return act_character_session(A, req)
		if ("character_join") return act_character_join(A, req)
		if ("character_observe") return act_character_observe(A, req)
		if ("character_view") return act_character_view(A, req)
		if ("character_act") return act_character_act(A, req)
		if ("character_queue") return act_character_queue(A, req)
		if ("character_route") return act_character_route(A, req)
		if ("gear_sheet") return act_gear_sheet(A, req)
		if ("character_release") return act_character_release(A, req)
		if ("visit_status") return act_visit_status(A, req)
		if ("visit_order") return act_visit_order(A, req)
		if ("visit_start") return act_visit_start(A, req)
		if ("orders_list") return act_orders_list(A, req)
		if ("orders_post") return act_orders_post(A, req)
		if ("orders_cancel") return act_orders_cancel(A, req)
		if ("ai_slots") return act_ai_slots(A, req)
		if ("ai_request") return act_ai_request(A, req)
		if ("ai_result") return act_ai_result(A, req)
		if ("mail_list") return act_mail_list(A, req)
		if ("mail_send") return act_mail_send(A, req)
		if ("plans_list") return act_plans_list(A, req)
		if ("plans_answer") return act_plans_answer(A, req)
		if ("discord_view") return act_discord_view(A, req)
		if ("discord_watch") return act_discord_watch(A, req)
		if ("discord_plan") return act_discord_plan(A, req)
		if ("discord_play") return act_discord_play(A, req)
		if ("hotel_read") return act_hotel_read(A, req)
		if ("hotel_do") return act_hotel_do(A, req)
		if ("panel_view") return act_panel_view(A, req)
		if ("panel_watch") return act_panel_watch(A, req)
	agent_fail("unknown_action")

// ---------------------------------------------------------------------------
// Value encoding. Everything leaving the server is JSON-safe and bounded.

/// Returns the reference text of datum D, used to identify it in agent requests.
/proc/agent_ref(datum/D)
	return "\ref[D]"

/// Converts value into a form that can be sent to agents as JSON, to the given depth.
/proc/agent_encode(value, depth = 0)
	if (isnull(value))
		return null
	if (isnum(value))
		if (value != value)
			return "NaN"
		if (value == 1.#INF || value == -1.#INF)
			return value > 0 ? "Infinity" : "-Infinity"
		return value
	if (istext(value))
		return length(value) > AGENT_CONTROL_MAX_TEXT ? copytext(value, 1, AGENT_CONTROL_MAX_TEXT + 1) : value
	if (ispath(value))
		return list("type" = "[value]")
	if (value == world)
		return list("ref" = "world", "type" = "/world")
	if (istype(value, /client))
		var/client/C = value
		return list("ref" = agent_ref(C), "type" = "/client", "ckey" = C.ckey)
	if (istype(value, /datum))
		var/datum/D = value
		var/list/out = list("ref" = agent_ref(D), "type" = "[D.type]")
		if (isatom(D))
			var/atom/A = D
			out["name"] = A.name
			var/turf/T = get_turf(A)
			if (T)
				out["x"] = T.x
				out["y"] = T.y
				out["z"] = T.z
		return out
	if (islist(value))
		var/list/L = value
		if (depth >= 2)
			return list("list_len" = L.len)
		var/list/items = list()
		var/assoc = FALSE
		var/count = 0
		for (var/key in L)
			if (++count > AGENT_CONTROL_MAX_LIST)
				break
			var/assoc_value = null
			if (!isnum(key))
				assoc_value = L[key]
			if (!isnull(assoc_value))
				assoc = TRUE
			items += list(list(agent_encode(key, depth + 1), agent_conceals(key, assoc_value) ? list("protected" = TRUE) : agent_encode(assoc_value, depth + 1)))
		var/list/out = list("list_len" = L.len, "truncated" = L.len > AGENT_CONTROL_MAX_LIST)
		var/list/flat = list()
		for (var/list/pair in items)
			flat += list(assoc ? pair : pair[1])
		out[assoc ? "assoc" : "list"] = flat
		return out
	return "[value]"

// Arguments arriving from agents. Scalars pass through; objects describe refs:
//   {"ref": "[0x...]"}  {"type": "/obj/item"}  {"ckey": "name"}
//   {"turf": [x, y, z]}  {"list": [...]}  {"text": "literal"}
/// Converts a decoded request value back into a game value, resolving references, paths and clients.
/proc/agent_decode(value)
	if (!islist(value))
		return value
	var/list/L = value
	if (istext(L["ref"]))
		return agent_resolve_target(L["ref"])
	if (istext(L["type"]))
		var/path = text2path(L["type"])
		if (!path)
			agent_fail("bad_type", L["type"])
		return path
	if (istext(L["ckey"]))
		return agent_resolve_target("ckey:[L["ckey"]]")
	if (islist(L["turf"]))
		var/list/c = L["turf"]
		if (c.len != 3)
			agent_fail("bad_turf", "turf needs \[x, y, z]")
		var/turf/T = locate(c[1], c[2], c[3])
		if (!T)
			agent_fail("bad_turf", "no turf there")
		return T
	if ("text" in L)
		return "[L["text"]]"
	if (islist(L["list"]))
		var/list/out = list()
		for (var/item in L["list"])
			out += list(agent_decode(item))
		return out
	agent_fail("bad_value", "Objects must be ref, type, ckey, turf, text or list.")

// Targets: "world", "global", "global:<var>", "[0x...]" refs, "ckey:<ckey>"
// (that player's mob), "client:<ckey>", "turf:x,y,z".
/// Returns the object, client, world or global that the target text names. Fails if it does not exist.
/proc/agent_resolve_target(target)
	if (!istext(target) || !length(target))
		agent_fail("bad_target", "target is required")
	if (target == "world")
		return world
	if (target == "global")
		return "global"
	if (copytext(target, 1, 8) == "global:")
		var/name = copytext(target, 8)
		if (!(name in global.vars))
			agent_fail("bad_target", "no global [name]")
		var/datum/D = global.vars[name]
		if (!istype(D))
			agent_fail("bad_target", "global [name] is not an object")
		return D
	if (copytext(target, 1, 6) == "ckey:" || copytext(target, 1, 8) == "client:")
		var/is_client = copytext(target, 1, 8) == "client:"
		var/ckey = ckey(copytext(target, is_client ? 8 : 6))
		var/client/C = directory[ckey]
		if (is_client)
			if (!C)
				agent_fail("not_found", "no client [ckey]")
			return C
		if (C && C.mob)
			return C.mob
		var/mob/M = get_mob_by_key(ckey)
		if (!M)
			agent_fail("not_found", "no mob for [ckey]")
		return M
	if (copytext(target, 1, 6) == "turf:")
		var/list/c = splittext(copytext(target, 6), ",")
		if (c.len != 3)
			agent_fail("bad_target", "turf:x,y,z")
		var/turf/T = locate(text2num(c[1]), text2num(c[2]), text2num(c[3]))
		if (!T)
			agent_fail("not_found", "no turf there")
		return T
	if (copytext(target, 1, 4) == "\[0x")
		var/datum/D = locate(target)
		if (!D || (istype(D) && QDELETED(D)))
			agent_fail("not_found", "ref [target] no longer exists")
		return D
	agent_fail("bad_target", "Use world, global, global:<var>, a ref, ckey:, client: or turf:x,y,z")

// ---------------------------------------------------------------------------
// The proxy mob is the agent's usr while it runs admin verbs and procs. It has
// no client, location or life; check_rights reads its configured rights and
// to_chat output sent to it is kept for the job result.

/mob/agent_proxy
	name = "agent"
	// Lives in nullspace for one agent session; never part of a world save.
	should_save = FALSE
	invisibility = 101
	density = FALSE
	anchored = TRUE
	var/datum/agent_identity/identity
	var/datum/admins/agent_holder
	var/list/agent_output = list()

/mob/agent_proxy/New(datum/agent_identity/A)
	// Deliberately skip /mob/New: no mob lists, life processing or location.
	identity = A
	name = "AGENT:[A.name]"
	real_name = name
	agent_holder = new /datum/admins("Agent", A.rights, "agent-[lowertext(A.name)]")
	admin_datums -= "agent-[lowertext(A.name)]"

/// Returns TRUE when the agent proxy has the required rights, or any rights if none are required.
/mob/agent_proxy/proc/has_rights(rights_required)
	if (!identity)
		return FALSE
	agent_holder.rights = identity.rights
	if (!rights_required)
		return identity.rights != 0
	return (identity.rights & rights_required) != 0

/// Stores a message received by the proxy as plain text, keeping only the latest ones.
/mob/agent_proxy/proc/capture(message)
	if (agent_output.len >= 50)
		agent_output.Cut(1, 2)
	agent_output += agent_plain_text(message)

/// Returns message with tags removed and shortened to 1024 characters.
/proc/agent_plain_text(message)
	var/static/regex/tags = regex(@"<[^>]*>", "g")
	var/text = html_decode(tags.Replace("[message]", ""))
	return length(text) > 1024 ? copytext(text, 1, 1025) : text

// ---------------------------------------------------------------------------
// Jobs: procs and verbs run without blocking the Topic reply. A call that
// finishes immediately returns its result; one that sleeps returns a job id.

/datum/agent_job
	var/id
	var/agent
	var/label
	var/done = FALSE
	var/result
	var/error
	var/list/output = list()
	var/started

/// Returns a list reporting this job's state, result, error and output.
/datum/agent_job/proc/report()
	var/list/out = list("job" = id, "label" = label, "done" = done)
	if (done)
		out["result"] = agent_encode(result)
		if (error)
			out["error"] = error
	if (output.len)
		out["output"] = output.Copy()
	return out

/// Starts a background job calling procref on target with arguments for agent A. Fails when too many are running.
/datum/agent_control/proc/run_job(datum/agent_identity/A, label, target, procref, list/arguments)
	if (jobs.len >= AGENT_CONTROL_MAX_JOBS)
		for (var/id in jobs)
			var/datum/agent_job/old = jobs[id]
			if (old.done)
				jobs -= id
				break
	if (jobs.len >= AGENT_CONTROL_MAX_JOBS)
		agent_fail("busy", "Too many unfinished jobs.")
	var/datum/agent_job/J = new
	J.id = "[next_job++]"
	J.agent = A.name
	J.label = label
	J.started = world.time
	jobs[J.id] = J
	var/mob/agent_proxy/P = A.get_proxy()
	P.has_rights(0) // refresh holder rights from the identity
	P.agent_output.Cut()
	execute_job(J, P, target, procref, arguments)
	return J.report()

/// Runs the job's proc call as the agent proxy and stores its result, error and output.
/datum/agent_control/proc/execute_job(datum/agent_job/J, mob/agent_proxy/P, target, procref, list/arguments)
	set waitfor = FALSE
	usr = P
	try
		if (target == "global" || isnull(target))
			J.result = call(procref)(arglist(arguments))
		else
			J.result = call(target, procref)(arglist(arguments))
	catch(var/exception/E)
		J.error = istype(E) ? "[E.name] ([E.file]:[E.line])" : "[E]"
	J.output = P.agent_output.Copy()
	J.done = TRUE

#undef AGENT_CONTROL_CONFIG
#undef AGENT_CONTROL_MAX_RESPONSE
#undef AGENT_CONTROL_MAX_FAILURES
#undef AGENT_CONTROL_LOCKOUT
#undef AGENT_CONTROL_RATE_PER_SECOND
#undef AGENT_CONTROL_RATE_PLAY
#undef AGENT_CONTROL_SWIFT_BYTES
#undef AGENT_CONTROL_MAX_JOBS
