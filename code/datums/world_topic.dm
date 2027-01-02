// Civ13's side of world/Topic. The shared core routes a request to its handler by keyword and guards
// against floods (core/core/modules/host/world_topic.dm); /world/Topic (code/world.dm) calls it.
// Other handlers sit beside their code: shard_region (shard_group.dm), event_* (region_event.dm) and
// tdm_* (tdm_link.dm).

/datum/world_topic_router/civ13
	max_length = 100

/datum/world_topic_router/civ13/trusts(host)
	return config ? (host in config.topic_filtering_whitelist) : ..()

/// The status fields the launcher, the bot and the hub list read.
/datum/world_topic_router/civ13/status_extra(list/out)
	out["version"] = GLOB.game_version
	out["respawn"] = GLOB.abandon_allowed
	out["enter"] = GLOB.enter_allowed
	out["vote"] = config.allow_vote_mode
	out["game_id"] = game_id
	out["players"] = length_char(clients)
	// A gateway (region_gateway.dm) is empty by design; say who plays behind it.
	if(region_gateway_here())
		out["gateway"] = TRUE
		var/list/population = region_gateway_population()
		out["group_players"] = population["players"]
		out["group_players_unknown_regions"] = population["unknown"]
	// The launcher may ask where its player is (launcher_presence.dm).
	out["launcher_presence"] = 1
	out["admins"] = admins.len
	out["map_name"] = map?.title || "Loading..."
	out["map_age"] = map?.age || "0000"
	out["map_gamemode"] = map?.gamemode || "Lobby"
	var/ticks = round_start_time ? world.time - round_start_time : 0
	out["round_duration"] = roundduration2text()
	out["round_duration_in_second"] = round(ticks * 10)
	out["round_duration_in_ticks"] = ticks

/datum/world_topic/players
	keyword = "players"

/datum/world_topic/players/Run(list/input)
	return "no."

// The host scripts' save, stop and handover requests. Private: they carry the host's token.
/datum/world_topic/nomads_lifecycle
	keyword = "nomads_lifecycle"
	private = TRUE

/datum/world_topic/nomads_lifecycle/Run(list/input, addr)
	return nomads_lifecycle.handle(input, addr)

// Agent API requests. Private: they carry the agent's token.
/datum/world_topic/agent_control
	keyword = "agent_control"
	private = TRUE

/datum/world_topic/agent_control/Run(list/input, addr)
	return agent_control.handle(input, addr)

/// Returns TRUE when a world/Topic peer address is loopback (127.0.0.1 or ::1).
/proc/topic_addr_is_loopback(addr)
	if (!istext(addr) || !length(addr))
		return FALSE
	var/list/parts = splittext(addr, ":")
	return parts.len && (parts[1] == "127.0.0.1" || addr == "::1" || copytext(addr, 1, 6) == "\[::1]")

/// Runs an immediate Discord IPC record poll outside world/Topic.
/proc/discord_poll_now()
	discord_bridge().poll()
	team_ooc_poll_discord()

// Event-driven wake from CivilizationBot right after appending SQL/discord2*.txt.
/datum/world_topic/discord_poll
	keyword = "discord_poll"
	private = TRUE

/datum/world_topic/discord_poll/Run(list/input, addr)
	if (!topic_addr_is_loopback(addr))
		return "denied"
	var/sent = input["token"]
	if (!istext(sent) || !length(sent))
		return "denied"
	var/valid = (config?.webhook_key && sent == config.webhook_key) || (config?.discord_bot_key && sent == config.discord_bot_key)
	if (!valid)
		return "denied"
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(discord_poll_now)), 0)
	return "ok"

// Event-driven wake from transfer_storage/agent.py when cross-region OOC/ASAY/announce lands in inbox.
/datum/world_topic/region_inbox
	keyword = "region_inbox"
	private = TRUE

/datum/world_topic/region_inbox/Run(list/input, addr)
	if (!topic_addr_is_loopback(addr))
		return "denied"
	var/sent = input["token"]
	if (!istext(sent) || !length(sent) || !transfer_bridge || !istext(transfer_bridge.token) || !length(transfer_bridge.token) || sent != transfer_bridge.token)
		return "denied"
	if (processes?.civ_radio_relay)
		addtimer(CALLBACK(processes.civ_radio_relay, TYPE_PROC_REF(/process/civ_radio_relay, wake_inbox)), 0)
	return "ok"
