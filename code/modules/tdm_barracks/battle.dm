// The battle side of the TDM pair (shard kind BATTLE): live status, per-player
// results, the trip back to the barracks before a reboot and the map rotation.

// How long a reboot waits for the next voted map to compile.
#define TDM_ROTATION_WAIT 12000

var/global/datum/tdm_battle/tdm_battle = new

/datum/tdm_battle
	var/running = FALSE
	// ckey -> list("key", "name", "team", "kills", "deaths", "seconds")
	var/list/players = list()
	var/returning = FALSE
	var/results_sent = FALSE
	var/last_phase = null
	var/rotation_map = null
	// The round ended without a map vote: the update is built for the map it has.
	var/updating = FALSE
	// The Barracks voted this empty world onto a new map (barracks_map()).
	var/barracks_rotation = FALSE

/// Starts the battle status reporting loop if it is not already running.
/datum/tdm_battle/proc/start()
	if(running)
		return
	running = TRUE
	report_loop()

/// Reports battle status to the barracks periodically, sooner when the phase changes.
/datum/tdm_battle/proc/report_loop()
	set waitfor = FALSE
	while(tdm_battle_active())
		sample()
		var/phase = phase()
		tdm_link.report("status", status())
		last_phase = phase
		// Report a change of phase sooner than the usual interval.
		for(var/i = 1, i <= TDM_REPORT_INTERVAL / 10, i++)
			sleep(10)
			if(phase() != last_phase)
				break
	running = FALSE

/// Returns the current battle phase as text, such as pregame, playing or finished.
/datum/tdm_battle/proc/phase()
	if(returning || barracks_rotation)
		return rotation_map ? "rotating" : "returning"
	if(!ticker)
		return "starting"
	switch(ticker.current_state)
		if(GAME_STATE_PREGAME, GAME_STATE_SETTING_UP)
			return "pregame"
		if(GAME_STATE_PLAYING)
			return "playing"
		if(GAME_STATE_FINISHED)
			return "finished"
	return "starting"

/// Returns the display name of the team for the given faction.
/datum/tdm_battle/proc/team_name(faction)
	if(!map || isnull(faction))
		return "Unassigned"
	var/name = map.roundend_condition_def2army(faction)
	if(!name)
		name = map.roundend_condition_def2name(faction)
	return name ? "[name]" : "[faction]"

/// Returns the team name of human H, or null without a job.
/datum/tdm_battle/proc/team_of(mob/living/human/H)
	if(!H || !H.original_job)
		return null
	return team_name(H.original_job.base_type_flag())

/// Returns H's stats entry for this battle, creating it when missing.
/datum/tdm_battle/proc/entry(mob/living/human/H)
	if(!H || !H.ckey)
		return null
	var/list/E = players[H.ckey]
	if(!E)
		E = list("key" = H.key, "name" = H.real_name, "team" = team_of(H), "kills" = 0, "deaths" = 0, "seconds" = 0)
		players[H.ckey] = E
	return E

// Counts time played for everyone on a side, every report.
/// Updates each playing human's team, name and time played in the battle stats.
/datum/tdm_battle/proc/sample()
	if(!ticker || ticker.current_state != GAME_STATE_PLAYING)
		return
	sync_bots()
	for(var/mob/living/human/H in player_list)
		if(!H.original_job || !H.client)
			continue
		var/list/E = entry(H)
		if(!E)
			continue
		E["team"] = team_of(H)
		E["name"] = H.real_name
		if(H.stat != DEAD)
			E["seconds"] += TDM_REPORT_INTERVAL / 10

/// Records a death for H and a kill for the player who killed them.
/datum/tdm_battle/proc/record_death(mob/living/human/H)
	if(!ticker || ticker.current_state != GAME_STATE_PLAYING || !H.original_job)
		return
	var/list/victim = entry(H)
	if(!victim)
		return
	victim["deaths"]++
	var/mob/living/human/killer = H.last_harmed
	if(!ishuman(killer) && ishuman(H.lastattacker))
		killer = H.lastattacker
	if(!ishuman(killer) || killer == H || !killer.original_job)
		return
	// Team kills do not count.
	if(killer.original_job.base_type_flag() == H.original_job.base_type_flag())
		return
	var/list/K = entry(killer)
	if(K)
		K["kills"]++

/// Returns the battle status list sent to the barracks, with phase, map, players and win condition.
/datum/tdm_battle/proc/status()
	. = list("phase" = phase(), "map" = map ? map.title : null, "age" = map ? map.age : null,
		"gamemode" = map ? map.gamemode : null, "players" = length(clients))
	if(ticker && ticker.current_state < GAME_STATE_PLAYING && isnum(ticker.pregame_timeleft))
		.["pregame_seconds"] = ticker.pregame_timeleft
	if(round_start_time && ticker && ticker.current_state >= GAME_STATE_PLAYING)
		.["round_seconds"] = round((world.time - round_start_time) / 10)
	if(rotation_map)
		.["next_map"] = rotation_map
	if(!map)
		return
	.["condition"] = map.current_win_condition
	.["winner"] = map.current_winner
	var/bots_now = active_bot_count()
	if(bots_now)
		.["bots"] = bots_now
	var/list/teams = list()
	for(var/faction in map.faction_organization)
		var/alive = 0
		var/total = 0
		for(var/mob/living/human/H in player_list)
			if(!H.original_job || H.original_job.base_type_flag() != faction)
				continue
			total++
			if(H.stat != DEAD)
				alive++
		teams += list(list("name" = team_name(faction), "alive" = alive, "total" = total))
	.["teams"] = teams
	var/list/scores = list()
	for(var/name in map.scores)
		if(istext(name) && isnum(map.scores[name]))
			scores[name] = map.scores[name]
	if(length(scores))
		.["scores"] = scores

// Every player's round, once, when the round ends.
/// Sends the final per-player results of the battle to the barracks once.
/datum/tdm_battle/proc/send_results()
	if(results_sent)
		return
	results_sent = TRUE
	sample()
	var/winner = map ? map.current_winner : null
	var/list/rows = list()
	for(var/ckey in players)
		var/list/E = players[ckey]
		var/list/row = E.Copy()
		row["ckey"] = ckey
		row["result"] = !winner ? "draw" : (E["team"] == winner ? "win" : "loss")
		rows += list(row)
	var/list/data = list("map" = map ? map.title : null, "winner" = winner,
		"round_seconds" = round_start_time ? round((world.time - round_start_time) / 10) : 0, "players" = rows)
	if(!tdm_link.report("results", data))
		log_game("TDM battle: the barracks did not take this round's results.")

// Before the world reboots: everyone goes back to the barracks, then the
// reboot waits for a voted map that is still compiling. Sleeps.
/// Sends results if a round ran, tells players the battle is over and prepares to return to the barracks.
/datum/tdm_battle/proc/before_reboot()
	if(returning)
		return
	clear_all_bots()
	// A reboot before any round began (the Barracks map vote) has no results.
	if(ticker && ticker.current_state >= GAME_STATE_PLAYING)
		send_results()
	else
		results_sent = TRUE
	returning = TRUE
	tdm_link.report("status", status())
	for(var/client/C in clients)
		to_chat(C, SPAN_NOTICE("<big>The battle is over. Back to the barracks!</big>"))
		shard_group.send_player_soon(C, tdm_link.barracks_id)
	// Val (2026-11-18): the battle takes the latest update between rounds. A voted map is
	// built at the latest revision anyway; a round that ended without a vote builds it alone.
	if(!rotation_map && ticker && ticker.finished)
		update_between_rounds()
	var/deadline = world.time + TDM_ROTATION_WAIT
	while((rotation_map || updating) && world.time < deadline)
		var/list/state = rotation_state()
		if(!state || state["state"] != "building")
			break
		sleep(50)
		tdm_link.report("status", status())

/// Starts a game update between rounds. Returns FALSE when it cannot.
/datum/tdm_battle/proc/update_between_rounds()
	if(!shell())
		return FALSE
	var/list/state = rotation_state()
	var/list/building = list("state" = "building", "time" = world.realtime)
	// Keep the voted map the world runs, so the update builds it again.
	if(state && (state["state"] == "ready" || state["state"] == "building") && istext(state["map"]))
		building["map"] = state["map"]
	// A fixed battle map (BATTLE_FIXED_MAP) is the one to build, whatever the last vote was.
	var/fixed = tdm_fixed_battle_map()
	if(fixed)
		building["map"] = fixed
	fdel("data/shard-host/rotation.json")
	text2file(json_encode(building), "data/shard-host/rotation.json")
	updating = TRUE
	if(world.system_type == UNIX)
		shell("python3 scripts/shard-group/battle_mapswap.py --update > data/shard-host/rotation.log 2>&1 &")
	else
		shell("start \"\" /b python scripts\\shard-group\\battle_mapswap.py --update > data\\shard-host\\rotation.log 2>&1")
	return TRUE

/// Returns the saved map rotation state list, or null when absent or unreadable.
/datum/tdm_battle/proc/rotation_state()
	if(!fexists("data/shard-host/rotation.json"))
		return null
	var/list/state = null
	try
		state = json_decode(file2text("data/shard-host/rotation.json"))
	catch
		state = null
	return islist(state) ? state : null

// The map vote's winner is compiled beside the running world
// (scripts/shard-group/battle_mapswap.py) and loaded by the next reboot.
/// Starts building the winning map id for the next round. Returns FALSE when the id is invalid or a build cannot start.
/datum/tdm_battle/proc/rotate(winner)
	if(!istext(winner) || !length(winner) || length(winner) > 64)
		return FALSE
	for(var/i = 1, i <= length(winner), i++)
		var/c = text2ascii(winner, i)
		if(!((c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95))
			return FALSE
	if(!shell() || updating)
		return FALSE // a late vote would build beside the update already running
	fdel("data/shard-host/rotation.json")
	text2file(json_encode(list("state" = "building", "map" = winner, "time" = world.realtime)), "data/shard-host/rotation.json")
	rotation_map = winner
	log_game("TDM battle: building the next map, [winner].")
	if(world.system_type == UNIX)
		shell("python3 scripts/shard-group/battle_mapswap.py [winner] > data/shard-host/rotation.log 2>&1 &")
	else
		shell("start \"\" /b python scripts\\shard-group\\battle_mapswap.py [winner] > data\\shard-host\\rotation.log 2>&1")
	return TRUE

// The Barracks map vote's winner (barracks_map_vote.dm). Only an empty world
// waiting for players takes it: it builds the map like a round-end vote's
// winner, then reboots onto it. The answer goes back to the Barracks.
/// Handles the barracks request to switch the battle map. Returns a reply list with ok and a reason on refusal.
/datum/tdm_battle/proc/barracks_map(map_id)
	if(!istext(map_id))
		return list("ok" = 0, "reason" = "that is not a battle map")
	map_id = uppertext(map_id)
	if(!(map_id in tdm_battle_map_choices()))
		return list("ok" = 0, "reason" = "that is not a battle map")
	if(returning || barracks_rotation || rotation_map || updating)
		return list("ok" = 0, "reason" = "the next map is already being prepared")
	if(!ticker || ticker.current_state != GAME_STATE_PREGAME || length(clients))
		return list("ok" = 0, "reason" = "a battle is forming")
	if(map && uppertext(map.ID) == map_id)
		return list("ok" = 1, "same" = 1)
	if(!rotate(map_id))
		return list("ok" = 0, "reason" = "the map could not be built")
	barracks_rotation = TRUE
	reboot_for_barracks_map()
	return list("ok" = 1)

/// Reboots the world onto the map the barracks voted for.
/datum/tdm_battle/proc/reboot_for_barracks_map()
	set waitfor = FALSE
	sleep(1) // the Barracks has its answer first
	log_game("TDM battle: the Barracks voted for [rotation_map]; rebooting onto it once it is built.")
	tdm_link.report("status", status())
	world.Reboot("Barracks battle map vote")

/// Verb: after confirmation, sends the player from the battle back to the barracks.
/client/proc/tdm_return_to_barracks()
	set name = "Return to Barracks"
	set category = "OOC"
	if(!tdm_battle_active())
		return
	if(WWinput(src, "Leave the battle and go back to the barracks?", "Return to Barracks", "Stay", list("Go back", "Stay")) != "Go back")
		return
	shard_group.send_player(src, tdm_link.barracks_id, TRUE)

/mob/new_player/Login()
	. = ..()
	if(!QDELETED(src) && client && client.mob == src && tdm_battle_active())
		client.verbs |= /client/proc/tdm_return_to_barracks

/// Death hook: records the death in the battle stats.
/hook/death/proc/tdm_battle_death(mob/living/human/H, gibbed)
	if(istype(H) && tdm_battle_active())
		tdm_battle.record_death(H)
	return TRUE

/// Round end hook: sends the battle results.
/hook/roundend/proc/tdm_battle_roundend()
	if(tdm_battle_active())
		tdm_battle.send_results_soon()
	return TRUE

/// Sends the battle results without blocking the caller.
/datum/tdm_battle/proc/send_results_soon()
	set waitfor = FALSE
	send_results()

#undef TDM_ROTATION_WAIT
