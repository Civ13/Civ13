// Region group (sharded servers). Each region is its own DreamDaemon world
// with its own map and saves; this world learns the other regions of its
// group from config/shard_region.json and shows them to players. It stays off
// while that file is missing or invalid. Built and run by
// scripts/shard-group/shard_group.py; see docs/sharded-worlds.md.

#define SHARD_POLL_INTERVAL 600
#define SHARD_REFRESH_FLOOR 150
// The doorman refreshes every 30 s; an older entry means it lost the world.
#define SHARD_DOORMAN_FRESH_SECONDS 90
// How long one direct poll of a peer may take (deciseconds). world.Export to a
// frozen world on this host never returns: the suspended process holds its
// port open and never answers, which held the gateway's poll loop for ten
// hours (2026-11-22) and turned players bound for North America away.
#define SHARD_POLL_TIMEOUT 100
#define SHARD_MAX_REGIONS 512 // expedition slots grow without a cap; shard_group.py keeps other regions to 32
// A wake may have reached the doorman even if its reply was lost. Give it the
// same 30 seconds as the host's wake spacing before offering the action again.
#define SHARD_ADMIN_WAKE_RECHECK 300

var/global/datum/shard_group/shard_group = new

/proc/shard_id_valid(value)
	if(!istext(value) || !length(value) || length(value) > 32)
		return FALSE
	for(var/i = 1, i <= length(value), i++)
		var/c = text2ascii(value, i)
		if(!((c >= 48 && c <= 57) || (c >= 97 && c <= 122) || c == 45 || c == 95))
			return FALSE
	return TRUE

// host:port with a plain host name or IPv4 address; no scheme, path or query.
/proc/shard_address_valid(value)
	if(!istext(value) || length(value) > 80)
		return FALSE
	var/colon = findlasttext(value, ":")
	if(colon < 2)
		return FALSE
	var/port = text2num(copytext(value, colon + 1))
	if(!isnum(port) || port < 1 || port > 65535 || "[port]" != copytext(value, colon + 1))
		return FALSE
	for(var/i = 1, i < colon, i++)
		var/c = text2ascii(value, i)
		if(!((c >= 48 && c <= 57) || (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 45 || c == 46))
			return FALSE
	return TRUE

// The port of a host:port address.
/proc/shard_address_port(address)
	return text2num(copytext(address, findlasttext(address, ":") + 1))

/datum/shard_group
	var/enabled = FALSE
	var/gateway_verified_access = FALSE
	var/group = null
	var/region = null
	var/name = null
	var/kind = null
	var/address = null
	// The group's main region: every other region follows its epoch.
	var/mainland = null
	// Where new characters start, and fallen ones whose bed does not keep their
	// home (the host's start_region, the mainland unless it names another). The
	// world directory's answer (land_stages_refresh) keeps it current.
	var/start_region = null
	// id -> list(name, kind, address, state, players, map, checked)
	var/list/peers = list()
	var/list/order = list()
	var/polling = FALSE
	// world.time the peers were last asked (0: not yet), for the panel's Refresh.
	var/last_poll = 0
	var/last_error = null
	// Periodic world saves (minutes, 0 = off) and how soon a save follows a
	// departure (seconds). A traveller can only arrive after the region they
	// left has saved without them.
	var/save_minutes = 0
	var/travel_save_seconds = 60
	// A resetting raid world (region_raid_reset.dm): minutes between resets, 0 = never.
	var/reset_minutes = 0
	// Ships sail over linked map edges (naval/ship_edge_crossing.dm). Off until
	// the host turns it on for the group, with the oceans running.
	var/edge_travel_oceans = FALSE
	// Small mines may be dug (mine_heads.dm): the host's group option mines.
	var/mines = FALSE
	// Treasure maps to buried sites (docs/buried-sites.md): the host's group option ruins.
	var/ruins = FALSE
	var/saving_loop = FALSE
	// host:port of the host's doorman (scripts/gaia-host/doorman.py), which knows
	// which regions are asleep. Null when the host runs none. A sleeping peer is
	// never polled directly, because a connection to it wakes it.
	var/doorman = null
	// FALSE once the doorman has stopped answering, so the log hears it once.
	var/doorman_answering = TRUE
	// region id -> the direct poll still waiting on it (/datum/shard_peer_poll).
	var/list/polls_waiting = null
	// Successful reloads invalidate pending polls, including a move away and back.
	var/directory_generation = 0

/datum/shard_group/New()
	..()
	if(fexists("config/shard_region.json"))
		configure(file2text("config/shard_region.json"))

/datum/shard_group/proc/refuse(reason)
	enabled = FALSE
	peers = list()
	order = list()
	last_error = reason
	world.log << "Region group: [reason]; this world runs on its own."
	return FALSE

/datum/shard_group/proc/configure(text)
	var/list/settings
	try
		settings = json_decode(text)
	catch
		return refuse("config/shard_region.json is not valid JSON")
	if(!islist(settings) || !shard_id_valid(settings["group"]) || !shard_id_valid(settings["region"]) || !islist(settings["regions"]))
		return refuse("config/shard_region.json needs group, region and regions")
	var/list/regions = settings["regions"]
	if(regions.len < 1 || regions.len > SHARD_MAX_REGIONS)
		return refuse("a group has 1 to [SHARD_MAX_REGIONS] regions")
	var/list/found = list()
	var/list/seen_addresses = list()
	var/list/self = null
	for(var/list/entry in regions)
		if(!islist(entry) || !shard_id_valid(entry["id"]) || (entry["id"] in found))
			return refuse("every region needs a unique id")
		if(!istext(entry["name"]) || !length(entry["name"]) || length(entry["name"]) > 64)
			return refuse("region [entry["id"]] needs a name of 1 to 64 characters")
		if(!(entry["kind"] in list("SURFACE", "OCEANIC", "UNDERGROUND", "RAILYARD", "RAID", "ORBIT", "OTHER", "BARRACKS", "BATTLE", "EVENT", "TUTORIAL", "EXPEDITION", "GATEWAY", "STATION")))
			return refuse("region [entry["id"]] has an unknown kind")
		if(!shard_address_valid(entry["address"]) || (entry["address"] in seen_addresses))
			return refuse("region [entry["id"]] needs a unique host:port address")
		found += entry["id"]
		seen_addresses += entry["address"]
		if(entry["id"] == settings["region"])
			self = entry
	if(!self)
		return refuse("this region is not in its own region list")
	save_minutes = 0
	if(!isnull(settings["save_minutes"]))
		if(!isnum(settings["save_minutes"]) || settings["save_minutes"] < 0 || settings["save_minutes"] > 1440)
			return refuse("save_minutes must be 0 to 1440")
		save_minutes = round(settings["save_minutes"])
	travel_save_seconds = 60
	if(!isnull(settings["travel_save_seconds"]))
		if(!isnum(settings["travel_save_seconds"]) || settings["travel_save_seconds"] < 10 || settings["travel_save_seconds"] > 3600)
			return refuse("travel_save_seconds must be 10 to 3600")
		travel_save_seconds = round(settings["travel_save_seconds"])
	reset_minutes = 0
	if(!isnull(settings["reset_minutes"]) && settings["reset_minutes"] != 0)
		if(!isnum(settings["reset_minutes"]) || settings["reset_minutes"] < 30 || settings["reset_minutes"] > 1440)
			return refuse("reset_minutes must be 0 or 30 to 1440")
		if(self["kind"] != "RAID")
			return refuse("only a RAID region can reset")
		reset_minutes = round(settings["reset_minutes"])
	doorman = null
	edge_travel_oceans = settings["edge_travel_oceans"] == TRUE || settings["edge_travel_oceans"] == 1
	mines = settings["mines"] == TRUE || settings["mines"] == 1
	ruins = settings["ruins"] == TRUE || settings["ruins"] == 1
	if(!isnull(settings["doorman"]))
		if(!shard_address_valid(settings["doorman"]))
			return refuse("doorman must be a host:port address")
		doorman = settings["doorman"]
	// The mainland defaults to the first region, as shard_group.py does.
	var/list/first = regions[1]
	mainland = first["id"]
	if(!isnull(settings["mainland"]))
		if(!(settings["mainland"] in found))
			return refuse("mainland must be one of the region ids")
		mainland = settings["mainland"]
	start_region = mainland
	if(!isnull(settings["start_region"]))
		if(!(settings["start_region"] in found))
			return refuse("start_region must be one of the region ids")
		start_region = settings["start_region"]
	group = settings["group"]
	region = self["id"]
	name = self["name"]
	kind = self["kind"]
	address = self["address"]
	peers = list()
	order = list()
	for(var/list/entry in regions)
		if(entry["id"] == region)
			continue
		order += entry["id"]
		peers[entry["id"]] = list("name" = entry["name"], "kind" = entry["kind"], "address" = entry["address"], "state" = "UNKNOWN", "players" = null, "map" = null, "checked" = null)
	// The routing relay (region_relay.dm) is optional; a bad setting turns only it off.
	configure_relay(settings)
	gateway_verified_access = settings["gateway_verified_access"] == TRUE
	enabled = TRUE
	last_error = null
	return TRUE

// The host moved a region to another port, or made another region the front door
// (scripts/shard-group/group_ports.py), and rewrote config/shard_region.json while
// this world kept running. Takes the new addresses, the gate and the relay from
// the file without a restart: what is known of each peer (state, players) stays.
// A file for another group or region, or one that does not validate, changes
// nothing. Returns "reloaded" or "refused:<reason>".
/datum/shard_group/proc/reload_directory()
	if(!enabled)
		return "refused:not_in_a_group"
	if(!fexists("config/shard_region.json"))
		return "refused:no_file"
	var/list/settings
	try
		settings = json_decode(file2text("config/shard_region.json"))
	catch
		return "refused:not_json"
	if(!islist(settings) || settings["group"] != group || settings["region"] != region || !islist(settings["regions"]))
		return "refused:another_region"
	var/list/regions = settings["regions"]
	if(regions.len < 1 || regions.len > SHARD_MAX_REGIONS)
		return "refused:region_count"
	var/list/found = list()
	var/list/seen_addresses = list()
	for(var/list/entry in regions)
		if(!islist(entry) || !shard_id_valid(entry["id"]) || (entry["id"] in found) || !istext(entry["name"]) || !length(entry["name"]) || length(entry["name"]) > 64)
			return "refused:bad_region"
		if(!shard_address_valid(entry["address"]) || (entry["address"] in seen_addresses))
			return "refused:bad_address"
		found += entry["id"]
		seen_addresses += entry["address"]
	if(!(region in found))
		return "refused:another_region"
	directory_generation++
	for(var/list/entry in regions)
		if(entry["id"] == region)
			address = entry["address"]
			continue
		var/list/peer = peers[entry["id"]]
		if(!peer)
			// A region added since this world started.
			order += entry["id"]
			peers[entry["id"]] = list("name" = entry["name"], "kind" = entry["kind"], "address" = entry["address"], "state" = "UNKNOWN", "players" = null, "map" = null, "checked" = null)
			continue
		if(peer["address"] != entry["address"])
			peer["address"] = entry["address"]
			// Whatever answered on the old port was another world: ask again.
			peer["state"] = "UNKNOWN"
			peer["checked"] = null
			peer["birth_chart_records"] = FALSE
			peer["immunization_records"] = FALSE
			peer["skill_mastery_records"] = FALSE
			peer["stamina_effort_records"] = FALSE
			peer["airship_voyages"] = FALSE
			peer["sea_berth_passage"] = FALSE
			peer["pigeon_post"] = FALSE
			peer["away_travel"] = FALSE
			peer["away_truck"] = FALSE
			peer["vehicle_lock_handoffs"] = FALSE
	if(istext(settings["mainland"]) && (settings["mainland"] in found))
		mainland = settings["mainland"]
	if(istext(settings["start_region"]) && (settings["start_region"] in found))
		start_region = settings["start_region"]
	configure_relay(settings)
	// The shared admins file follows the gate (admins_file()).
	admins_file_path = null
	load_admins()
	world.log << "Region group: directory reloaded; the front door is [gate ? gate : mainland]."
	return "reloaded"

// TRUE when region id last said its transfer agent is on hold: it would
// refuse anything sent, so nothing may leave for it (transfer_bridge.dm).
/datum/shard_group/proc/peer_transfers_held(id)
	var/list/peer = peers[id]
	return islist(peer) && peer["transfers_held"] ? TRUE : FALSE

// A region's display name: this one, a peer's, or the id when unknown.
/datum/shard_group/proc/region_name(id)
	if(id == region)
		return name
	var/list/peer = peers[id]
	return peer ? peer["name"] : id

// The world CivilizationBot watches: it posts other regions' OOC and admin
// lines to Discord and its admins file is the group's. That is the front door
// players join (the relay's gate), else the mainland, so the host can move the
// mainland while the bot and the gate stay put.
/datum/shard_group/proc/discord_region()
	return gate || mainland

// What a peer, the host tool or a player sees of this region.
/datum/shard_group/proc/describe()
	. = list("group" = group, "region" = region, "name" = name, "kind" = kind, "players" = length(clients), "map" = map ? map.title : null)
	// Without book research other regions follow the mainland's epoch (follow_mainland_epoch).
	if(map)
		.["ordinal_age"] = map.ordinal_age
	.["train_stations"] = train_route_advertisements()
	// Where this land's railway lines meet the map edge (train_edge_crossing.dm).
	.["railheads"] = train_edge_railheads()
	.["rail_journeys"] = rail_journey_advert()
	// The runways a flight plan can end on here (aircraft_runways.dm).
	.["air_strips"] = aircraft_runway_advert()
	// Decoder capability, independent of whether this world records new births.
	.["birth_chart_records"] = TRUE
	// Launcher presence (launcher_presence.dm): hashed ids of the players here.
	if(launcher_presence)
		.["presence"] = launcher_presence.peer_ids()
	.["immunization_records"] = TRUE
	.["skill_mastery_records"] = TRUE
	.["stamina_effort_records"] = TRUE
	.["airship_voyages"] = TRUE
	.["sea_berth_passage"] = TRUE
	.["pigeon_post"] = TRUE
	.["away_travel"] = TRUE
	.["away_truck"] = TRUE
	.["vehicle_lock_handoffs"] = save_minutes > 0 && !reset_minutes
	// Nothing can arrive while the agent here is on hold (transfer_bridge.dm).
	if(transfer_bridge && transfer_bridge.held())
		.["transfers_held"] = 1
		transfer_bridge.warn_held()
	// Stations ask before sending a new party (party_train.dm).
	if(kind == "RAILYARD")
		.["free_berths"] = party_train_free_berths()
	// Launch offices ask before founding a station (space/orbit_world.dm).
	if(kind == "ORBIT")
		.["free_planes"] = length(orbit_free_lots())
		// Rockets pick a free berth before they launch (space/orbit_docking.dm).
		.["docking_ports"] = orbit_docking_advertisements()
		// Ground stations drop satellites that swung off pointing (space/orbit_satellites.dm).
		.["satellites"] = orbit_satellite_advertisements()
	// The host tool and launcher show what the TDM battle is doing (tdm_barracks).
	if(kind == "BATTLE" && tdm_battle_active())
		.["battle_phase"] = tdm_battle.phase()
	if(kind == "BARRACKS" && tdm_barracks_active())
		.["battle_phase"] = tdm_barracks.status_fresh() ? tdm_barracks.status["phase"] : null
	// The host tool and launcher show how many characters wait here while their
	// players are at an event (region_event.dm).
	if(kind != "EVENT")
		.["event_away"] = length(event_stashes())
	// The launcher's region board shows each region's local time (world_calendar.dm).
	var/list/calendar = world_calendar_status()
	if(calendar)
		.["calendar"] = calendar

// Reads one peer's answer to the shard_region topic. A world that answers for
// another group or region id is never shown as that region.
/datum/shard_group/proc/record(id, answer, now)
	var/list/peer = peers[id]
	if(!peer)
		return FALSE
	peer["checked"] = now
	var/list/reply = null
	if(islist(answer)) // the doorman's copy of the peer's answer (poll_once)
		reply = answer
	else if(istext(answer))
		try
			reply = json_decode(answer)
		catch
			reply = null
	if(!islist(reply))
		peer["state"] = "DOWN"
		peer["players"] = null
		return FALSE
	var/was_held = peer["transfers_held"]
	peer["transfers_held"] = reply["transfers_held"] ? TRUE : FALSE
	if(peer["transfers_held"] && !was_held)
		message_admins("Travel to [peer["name"]] is paused: its transfer agent is on hold. Nobody will be sent there from here until an operator clears it.")
	if(reply["group"] != group || reply["region"] != id)
		peer["state"] = "MISMATCH"
		peer["players"] = null
		return FALSE
	peer["state"] = "UP"
	peer["birth_chart_records"] = (reply["birth_chart_records"] == TRUE)
	peer["immunization_records"] = (reply["immunization_records"] == TRUE)
	peer["skill_mastery_records"] = (reply["skill_mastery_records"] == TRUE)
	peer["stamina_effort_records"] = (reply["stamina_effort_records"] == TRUE)
	peer["airship_voyages"] = (reply["airship_voyages"] == TRUE)
	peer["sea_berth_passage"] = (reply["sea_berth_passage"] == TRUE)
	peer["pigeon_post"] = (reply["pigeon_post"] == TRUE)
	peer["away_travel"] = (reply["away_travel"] == TRUE)
	peer["away_truck"] = (reply["away_truck"] == TRUE)
	peer["vehicle_lock_handoffs"] = (reply["vehicle_lock_handoffs"] == TRUE)
	peer["players"] = isnum(reply["players"]) ? reply["players"] : null
	peer["free_berths"] = isnum(reply["free_berths"]) ? reply["free_berths"] : null
	peer["free_planes"] = isnum(reply["free_planes"]) ? reply["free_planes"] : null
	peer["docking_ports"] = orbit_docking_clean_advertisements(reply["docking_ports"])
	peer["satellites"] = orbit_satellite_clean_advertisements(reply["satellites"])
	peer["train_stations"] = train_route_clean_advertisements(reply["train_stations"])
	peer["railheads"] = train_edge_clean_railheads(reply["railheads"])
	peer["rail_journeys"] = rail_journey_clean_advert(reply["rail_journeys"], peer["railheads"])
	peer["air_strips"] = aircraft_runway_clean_advert(reply["air_strips"])
	peer["map"] = istext(reply["map"]) ? copytext(reply["map"], 1, 65) : null
	peer["presence"] = launcher_presence_clean_ids(reply["presence"])
	peer["ordinal_age"] = isnum(reply["ordinal_age"]) ? reply["ordinal_age"] : null
	if(id == mainland)
		follow_mainland_epoch(reply["ordinal_age"])
	if(map)
		map.region_peer_epoch(id, reply["ordinal_age"])
	return TRUE

// A peer region's epoch, as each poll reads it. Lands keep their own or the
// mainland's (follow_mainland_epoch); a mine keeps its origin land's (mine_world.dm).
/obj/map_metadata/proc/region_peer_epoch(id, ordinal)
	return FALSE

// Every region keeps the mainland's epoch (Val, 2026-11-05): a fresh region
// would otherwise start at the persistence floor (1943) while the mainland is
// further on. The epoch only moves forward, and the region's own save keeps it.
// With book research each land keeps the era its own books hold instead
// (Val, 2026-11-23; era_loss.dm), so nothing follows the mainland.
/datum/shard_group/proc/follow_mainland_epoch(ordinal)
	if(!map || region == mainland || map.book_research_enabled() || !isnum(ordinal) || ordinal != round(ordinal))
		return FALSE
	if(ordinal <= map.ordinal_age || ordinal >= epoch_names.len)
		return FALSE
	if(!map.set_epoch(ordinal))
		return FALSE
	log_game("Region group: following the mainland [mainland] to the epoch [map.age].")
	to_chat(world, "<big>The Epoch has been changed to <b>[map.age]</b>, as on the mainland.</big>")
	return TRUE

// Whether this world starts its round on its own instead of waiting in the
// lobby for an admin: every region except the mainland does, but only after
// any save load has finished. A world holding a save it did not restore waits
// for an admin rather than starting a fresh round over it.
/datum/shard_group/proc/autostarts_round()
	// A TDM battle world waits for players like any TDM server; the barracks
	// (tdm_barracks) is always playing, mainland or not, and so is a station
	// that is a game of its own (station_persistence).
	if(enabled && kind == "BATTLE")
		return FALSE
	if(!enabled || !region || (region == mainland && !(kind in list("BARRACKS", "STATION"))))
		return FALSE
	if(persistence_restart.startup_hold || map_storage.round_restored)
		return FALSE
	if(fexists("map_saves/map.txt") || fexists("map_saves/round.json") || fexists("map_saves/save_complete.txt"))
		log_game("Region group: a save is present but was not restored, so the round waits for an admin.")
		return FALSE
	return TRUE

// Called by the lobby once any restart load has finished. Waits for world
// setup, then lets the round start on the ordinary countdown as if an admin
// had pressed Start Now. The TDM Barracks skips the countdown entirely.
/proc/region_round_autostart(datum/controller/gameticker/T)
	if(!T || !shard_group.autostarts_round())
		return FALSE
	// Checked every tick: the round (and a gateway's first forward) starts as soon as setup ends.
	while(!world_setup_finished)
		sleep(1)
	if(!shard_group.autostarts_round())
		return FALSE
	T.admin_started = TRUE
	// The Barracks is an always-on lobby: no pregame countdown.
	if(shard_group.kind in list("BARRACKS", "TUTORIAL", "GATEWAY", "STATION"))
		T.skip_pregame_countdown = TRUE
	log_game("Region group: [shard_group.region] starts its round on its own.")
	return TRUE

// A peer the doorman reports as not awake: ASLEEP (frozen), COLD (stopped
// after a power-down, started from its save on wake), WAKING or DOWN.
/datum/shard_group/proc/record_sleeping(id, list/entry, now)
	var/list/peer = peers[id]
	if(!peer)
		return FALSE
	peer["checked"] = now
	peer["players"] = 0
	// A traveller's wake starts a stopped land (Val, 2026-11-22): the doorman says whether
	// it may ("startable": not kept down on purpose) and whether it is being prepared now.
	peer["startable"] = entry["startable"] ? TRUE : FALSE
	peer["preparing"] = entry["preparing"] ? TRUE : FALSE
	peer["phase"] = istext(entry["phase"]) ? copytext(entry["phase"], 1, 41) : null
	peer["cold"] = entry["cold"] ? TRUE : FALSE
	switch(entry["state"])
		if("asleep")
			peer["state"] = entry["cold"] ? "COLD" : "ASLEEP"
		if("waking")
			peer["state"] = "WAKING"
		if("stopped") // the host knows it but it is not running
			peer["state"] = "STOPPED"
			peer["players"] = null
		else
			peer["state"] = "DOWN"
			peer["players"] = null
	return TRUE

// One GET of a host helper on this machine (the doorman or the routing relay)
// as a list, or null. Over HTTP with rust_g: world.Export("byond://...") opens a
// BYOND world handshake that these Python helpers cannot answer. Sleeps; gives
// up after five seconds.
/proc/shard_local_query(address, query)
	if(!istext(address) || copytext(address, 1, 11) != "127.0.0.1:")
		return null
	var/datum/http_request/R = new
	R.prepare(RUSTG_HTTP_METHOD_GET, "http://[address]/?[query]", "", list())
	R.begin_async()
	var/deadline = world.timeofday + 50
	while(!R.is_complete())
		if(world.timeofday > deadline || world.timeofday < deadline - 100)
			return null
		sleep(1)
	var/datum/http_response/response = R.into_response()
	if(response.error || !istext(response.body))
		return null
	var/list/reply = null
	try
		reply = json_decode(response.body)
	catch
		reply = null
	return islist(reply) ? reply : null

// The doorman's answer as a list, or null when there is none.
/datum/shard_group/proc/ask_doorman(query)
	if(!doorman)
		return null
	return shard_local_query(doorman, query)

// "port" -> the doorman's entry for every world it hosts, or null.
/datum/shard_group/proc/doorman_states()
	var/list/reply = ask_doorman("host_status=1")
	if(!reply || !islist(reply["instances"]))
		return null
	var/list/by_port = list()
	for(var/list/entry in reply["instances"])
		if(isnum(entry["port"]))
			by_port["[entry["port"]]"] = entry
	return by_port

// Where this world reaches a peer. Regions of a group sharing this world's
// public host run on the same machine, so they are asked over loopback: a call
// to the public address arrives from the public address, and world/Topic bans
// any non-loopback caller that asks more than once every two minutes, which a
// once-a-minute poll always does.
/datum/shard_group/proc/peer_address(list/peer)
	var/target = peer ? peer["address"] : null
	if(!istext(target) || !istext(address))
		return target
	var/host = copytext(address, 1, findlasttext(address, ":"))
	if(host == copytext(target, 1, findlasttext(target, ":")))
		return "127.0.0.1:[shard_address_port(target)]"
	return target

// Asks one peer directly; TRUE when it answered as itself. A peer that does
// not answer within SHARD_POLL_TIMEOUT (a frozen world never does) keeps its
// last known state, and is not asked again until that call ends.
/datum/shard_group/proc/poll_peer(id)
	var/list/peer = peers[id]
	if(!peer)
		return FALSE
	var/polled_generation = directory_generation
	var/polled_address = peer_address(peer)
	var/datum/shard_peer_poll/waiting = polls_waiting ? polls_waiting[id] : null
	if(waiting && !waiting.done)
		return FALSE
	var/datum/shard_peer_poll/poll = new
	LAZYSET(polls_waiting, id, poll)
	poll.ask("byond://[polled_address]?shard_region=1&format=json")
	var/deadline = world.time + SHARD_POLL_TIMEOUT
	while(!poll.done && world.time < deadline)
		sleep(1)
	if(!poll.done)
		log_game("Region group: [id] did not answer a direct poll within [SHARD_POLL_TIMEOUT / 10] seconds; it keeps its last state.")
		return FALSE
	// Another poll may have replaced this completed one before we resumed.
	if(!polls_waiting || polls_waiting[id] != poll)
		return FALSE
	LAZYREMOVE(polls_waiting, id)
	var/list/current = peers[id]
	if(current != peer || directory_generation != polled_generation || peer_address(current) != polled_address)
		return FALSE
	return record(id, poll.answer, world.time)

// Only a fresh, identity-matched answer from the actual receiving world can
// admit an escrow with a detailed birth chart. The doorman cache may outlive a
// worker, and poll_peer keeps stale state on a timeout: neither is a receipt.
/datum/shard_group/proc/peer_accepts_birth_chart_records(id)
	if(!poll_peer(id))
		return FALSE
	var/list/peer = peers[id]
	return islist(peer) && peer["state"] == "UP" && peer["birth_chart_records"] == TRUE

// Poll once even if the travellers require both optional-record fields.
/datum/shard_group/proc/peer_accepts_immunization_records(id, needs_birth_chart = FALSE)
	if(!poll_peer(id))
		return FALSE
	var/list/peer = peers[id]
	return islist(peer) && peer["state"] == "UP" && peer["immunization_records"] == TRUE && (!needs_birth_chart || peer["birth_chart_records"] == TRUE)

// One world.Export to a peer, run apart so the caller can stop waiting.
/datum/shard_peer_poll
	var/answer = null
	var/done = FALSE

/datum/shard_peer_poll/proc/ask(target)
	set waitfor = FALSE
	var/result = null
	try
		result = world.Export(target)
	catch
		result = null
	answer = result
	done = TRUE

// Reads one peer's state afresh before a player is sent there: from the
// doorman for a world on this host, which knows whether it sleeps or is
// stopped, and directly only when it is awake or not the doorman's. A stale
// DOWN (an old poll that failed) otherwise refused a land the doorman could
// wake. TRUE when the peer answers as up. Sleeps.
/datum/shard_group/proc/refresh_peer(id)
	var/list/peer = peers[id]
	if(!peer)
		return FALSE
	var/list/hosted = doorman ? doorman_states() : null
	var/list/entry = hosted ? hosted["[shard_address_port(peer["address"])]"] : null
	if(islist(entry) && entry["state"] != "awake")
		record_sleeping(id, entry, world.time)
		return FALSE
	return poll_peer(id)

/datum/shard_group/proc/poll_once()
	last_poll = world.time
	var/list/hosted = doorman_states()
	// Without the doorman a sleeping peer cannot be told from a stopped one;
	// both fail a direct poll and read as down.
	if(doorman && (hosted ? !doorman_answering : doorman_answering))
		doorman_answering = !!hosted
		log_game(hosted ? "Region group: the host doorman at [doorman] answers again." : "Region group: the host doorman at [doorman] does not answer; sleeping regions read as down until it does.")
	for(var/id in order.Copy())
		var/list/peer = peers[id]
		if(!peer)
			continue
		var/list/entry = hosted ? hosted["[shard_address_port(peer["address"])]"] : null
		// Asleep or stopped: a direct poll would wake it. A waking world is
		// asked directly, so it reads as up as soon as it answers.
		if(islist(entry) && entry["state"] != "awake" && (entry["state"] != "waking" || !poll_peer(id)))
			record_sleeping(id, entry, world.time)
			continue
		// An awake peer on this host: the doorman asked it within the last
		// half minute, so its answer is read from there. world.Export blocks
		// this world for the whole round trip, spawn() or not (2026-11-07).
		if(islist(entry) && entry["state"] == "awake" && islist(entry["region"]) && isnum(entry["cached_age"]) && entry["cached_age"] <= SHARD_DOORMAN_FRESH_SECONDS)
			record(id, entry["region"], world.time)
			continue
		if(!islist(entry) || entry["state"] == "awake")
			poll_peer(id)

// The Regions panel's Refresh: asks the peers again unless they were asked in
// the last SHARD_REFRESH_FLOOR (or are being asked now), so many players
// pressing it cost at most one poll; a direct poll blocks this world. Sleeps.
/datum/shard_group/proc/refresh_now()
	if(!enabled || (last_poll && world.time - last_poll < SHARD_REFRESH_FLOOR))
		return FALSE
	poll_once()
	return TRUE

// A peer that is asleep, or stopped but not kept down, and can be woken (or
// started) through the doorman.
/datum/shard_group/proc/peer_wakeable(id)
	var/list/peer = peers[id]
	if(!doorman || !peer)
		return FALSE
	return (peer["state"] in list("ASLEEP", "COLD", "WAKING")) || peer["state"] == "STOPPED" && peer["startable"]

// A peer that is stopped and that no traveller may start: kept down on purpose,
// busy with another host action, or without a doorman to start it.
/datum/shard_group/proc/peer_closed(id)
	var/list/peer = peers[id]
	return peer && peer["state"] == "STOPPED" && !peer_wakeable(id)

// Asks the doorman to wake a sleeping peer, without waiting for it. A list:
// "result" is "up" (it already answers), "refused" (a definite no: nothing was
// woken, "reason" says why), "accepted" (the doorman is waking it; "eta" in
// seconds) or "ambiguous" (no reply came: it may be waking, so treat it as
// accepted and wake nothing else). Sleeps while the doorman is asked.
/datum/shard_group/proc/ask_wake(id)
	var/list/peer = peers[id]
	if(!peer)
		return list("result" = "refused", "reason" = "That land is not known here.")
	if(peer["state"] == "UP")
		return list("result" = "up")
	if(peer_closed(id))
		return list("result" = "refused", "reason" = "[peer["name"]] is closed for now: its land is not running, so the trail cannot take anyone there. It opens again once the land is back.")
	if(!peer_wakeable(id))
		return list("result" = "refused", "reason" = "Nobody seems to be coming back from [peer["name"]] right now.")
	// start=1: a stopped land is started for the traveller; one already being prepared is
	// only waited on, so many travellers cost one start and one compile.
	var/list/reply = ask_doorman("wake=1&port=[shard_address_port(peer["address"])]&start=1")
	if(!islist(reply))
		log_game("Region travel: no reply from the doorman to waking [id]; it may be waking.")
		return list("result" = "ambiguous", "eta" = 60)
	if(!reply["ok"])
		log_game("Region travel: waking [id] was refused: [reply["error"]][reply["reason"] ? " ([reply["reason"]])" : ""].")
		switch(reply["error"])
			if("low memory")
				return list("result" = "refused", "reason" = "[peer["name"]] cannot be reached while this land's host is short of memory. Try again later.")
			if("kept down")
				peer["startable"] = FALSE
				return list("result" = "refused", "reason" = "[peer["name"]] is closed for now: its land is not running, so the trail cannot take anyone there. It opens again once the land is back.")
			if("not startable")
				if(peer["state"] == "STOPPED")
					peer["startable"] = FALSE
				return list("result" = "refused", "reason" = "[peer["name"]] cannot be made ready right now. Ask an admin.")
		return list("result" = "refused", "reason" = "[peer["name"]] cannot be woken right now. Ask an admin.")
	var/was_stopped = peer["state"] == "STOPPED"
	peer["state"] = "WAKING"
	peer["preparing"] = reply["preparing"] ? TRUE : FALSE
	if(peer["preparing"] && was_stopped)
		log_game("Region travel: [id] was not running; the host is preparing it for a traveller.")
		message_admins("[html_encode(peer["name"])] was not running, so it is being started for a traveller.")
	var/eta_cap = peer["preparing"] ? 1800 : 900
	return list("result" = "accepted", "eta" = isnum(reply["eta"]) ? Clamp(reply["eta"], 0, eta_cap) : 60, "preparing" = peer["preparing"])

// Asks a waking peer every two seconds until it answers or deadline
// (world.time) passes; TRUE once it answers. A failed poll is not the end.
// still_wanted: optional callback; the wait stops (FALSE) once it returns FALSE.
// notify: a mob that hears how the land is getting on, about every minute
// (Val, 2026-11-22: waiting players see its status and how long is left), from
// eta seconds after started (world.time) on.
/datum/shard_group/proc/await_peer(id, deadline, datum/callback/still_wanted = null, mob/notify = null, eta = 0, started = 0)
	var/asks = 0
	var/said = null
	var/said_at = world.time
	while(world.time < deadline)
		sleep(20)
		if(still_wanted && !still_wanted.Invoke())
			return FALSE
		if(poll_peer(id))
			return TRUE
		// Every half minute the doorman is asked too: a land whose start ended without
		// it (a failed build) reads stopped again, and nobody waits out the deadline.
		if(++asks % 15 == 0)
			if(peer_start_ended(id))
				return FALSE
			if(notify && notify.client)
				var/line = wait_status(id, eta, started)
				if(line != said || world.time - said_at >= 600)
					said = line
					said_at = world.time
					to_chat(notify, SPAN_NOTICE(line))
					wake_panel(notify, id, "waking", line)
	return FALSE

// What a waiting player hears: the land's state and how long is left.
/datum/shard_group/proc/wait_status(id, eta, started)
	var/list/peer = peers[id]
	var/name = peer ? peer["name"] : id
	var/left = round(eta - (world.time - started) / 10)
	var/when = left > 90 ? "About [round(left / 60, 1)] minutes left." : left > 0 ? "Less than two minutes left." : "Taking longer than expected; still waiting."
	return "[name]: [peer_wait_state(id)]. [when]"

// The state of a land being woken or prepared, in words.
/datum/shard_group/proc/peer_wait_state(id)
	var/list/peer = peers[id]
	if(!peer)
		return "not answering"
	var/phase = peer["phase"]
	if(peer["preparing"] && istext(phase))
		if(findtext(phase, "waiting"))
			return "waiting its turn to be built"
		if(findtext(phase, "compil") || findtext(phase, "checking out") || findtext(phase, "install"))
			return "being built"
		if(findtext(phase, "start") || findtext(phase, "save"))
			return "starting up"
		return "being prepared"
	if(peer["preparing"])
		return "being prepared"
	if(peer["state"] == "COLD" || peer["cold"])
		return "waking from a deep sleep"
	return "waking up"

// Tells a waiting player the land is ready, and after a wait long enough to have
// looked away (waited, in deciseconds), flashes their window.
/datum/shard_group/proc/ready_notice(id, mob/notify, waited = 0)
	if(!notify || !notify.client)
		return
	var/list/peer = peers[id]
	to_chat(notify, SPAN_NOTICE("<b>[peer ? peer["name"] : id] is ready.</b>"))
	wake_panel(notify, id, "ready", "[peer ? peer["name"] : id] is ready.")
	if(waited >= 600)
		winset(notify.client, "mainwindow", "flash=2;")

// TRUE when the doorman reads a peer as stopped again (its start failed or was undone).
/datum/shard_group/proc/peer_start_ended(id)
	var/list/peer = peers[id]
	var/list/hosted = peer ? doorman_states() : null
	var/list/entry = hosted ? hosted["[shard_address_port(peer["address"])]"] : null
	if(!islist(entry) || entry["state"] != "stopped")
		return FALSE
	record_sleeping(id, entry, world.time)
	return TRUE

// The words a player hears while a peer is woken for them.
/datum/shard_group/proc/wake_notice(id, eta, mob/notify = null)
	var/list/peer = peers[id]
	var/name = peer ? peer["name"] : id
	// A player in the gateway lobby is sent on by itself; a traveller waits where they stand.
	var/stay = istype(notify, /mob/new_player) ? "You are sent on as soon as it is ready." : "Stay where you are."
	var/when = eta >= 60 ? " It may take up to [round(eta / 60) + 1] minutes." : ""
	if(peer && peer["preparing"])
		return "[name] is not ready yet: it is [peer_wait_state(id)] for you.[when] [stay]"
	return "[name] lies quiet: it is [peer_wait_state(id)].[when] [stay]"

// Wakes a sleeping peer through the doorman and waits until it answers.
// Null once it is up, otherwise why not. Sleeps; notify hears how long.
/datum/shard_group/proc/wake_peer(id, mob/notify = null)
	. = wake_peer_answer(id, notify)
	if(.)
		wake_panel(notify, id, "failed", .)

/datum/shard_group/proc/wake_peer_answer(id, mob/notify = null)
	var/list/asked = ask_wake(id)
	switch(asked["result"])
		if("up")
			return null
		if("refused")
			return asked["reason"]
		if("ambiguous")
			return "Nobody answers the call to [peers[id]["name"]] right now. Try again in a while."
	var/eta = asked["eta"]
	if(notify)
		to_chat(notify, SPAN_NOTICE(wake_notice(id, eta, notify)))
		wake_panel(notify, id, "waking", wake_notice(id, eta, notify))
	var/started = world.time
	if(await_peer(id, world.time + (eta + 60) * 10, null, notify, eta, started))
		ready_notice(id, notify, world.time - started)
		return null
	if(peers[id]["state"] == "STOPPED")
		return "[peers[id]["name"]] could not be made ready. Ask an admin."
	return "[peers[id]["name"]] did not answer in time. Try again in a while."

// A player in the gateway lobby also sees the wake on the cartographer's
// room's wake panel (region_gateway_wake.dm): the land's actual state as the
// doorman reports it, never a guessed progress.
/datum/shard_group/proc/wake_panel(mob/notify, id, phase, line)
	if(!istype(notify, /mob/new_player) || !notify.client)
		return
	var/list/peer = peers[id]
	region_gateway_wake_panel(notify, peer ? peer["name"] : id, phase, line)

/datum/shard_group/proc/start_polling()
	if(!enabled || polling)
		return
	polling = TRUE
	spawn(0)
		while(enabled)
			poll_once()
			// Land stages ride the same loop (land_stage.dm).
			land_stages_refresh_due()
			land_sample_post()
			nations_refresh_due() // nation.dm
			sleep(SHARD_POLL_INTERVAL)
		polling = FALSE

// Region saves use the world's own persistence save loop (start_persistence_loop
// in world.dm), only sooner: at most save_minutes apart, and travel_save_seconds
// after a departure. A traveller can only arrive after the region they left has
// saved without them.
/datum/shard_group/proc/start_saving()
	if(!enabled || saving_loop || !save_minutes)
		return
	saving_loop = TRUE
	spawn(0)
		while(enabled && save_minutes)
			// A restart transaction or a running save sets its own schedule.
			if(nextsave && !persistence_restart.busy && !persistence_save_active() && nextsave - world.realtime > save_minutes * 600)
				nextsave = world.realtime + save_minutes * 600
			sleep(100)
		saving_loop = FALSE

// Moves the next save closer after a departure, never later than planned.
/datum/shard_group/proc/request_save_soon()
	if(!enabled || !save_minutes)
		return
	var/soon = world.realtime + travel_save_seconds * 10
	if(!nextsave || nextsave > soon)
		nextsave = soon

/hook/startup/proc/shard_group_startup()
	// The generated rail yard map uses the plain Nomads metadata; name the
	// world for what it is in the server list and the Regions verb.
	if(shard_group.enabled && shard_group.kind == "RAILYARD" && map && map.type == /obj/map_metadata/nomads)
		map.title = "Rail Yard"
	shard_group.start_polling()
	shard_group.start_saving()
	return TRUE

/datum/world_topic/shard_region
	keyword = "shard_region"

/datum/world_topic/shard_region/Run(list/input)
	if(!shard_group.enabled)
		return list("group" = null)
	var/list/answer = shard_group.describe()
	// The host tool asks for the peer view to check that regions see each other.
	if(input["peers"])
		var/list/seen = list()
		for(var/id in shard_group.order)
			var/list/peer = shard_group.peers[id]
			seen[id] = peer["state"]
		answer["peers"] = seen
	return answer

/datum/shard_group/proc/panel_html(wake_token, wake_feedback)
	var/list/lines = list("<p>Region group <b>[html_encode(group)]</b>. You are in <b>[html_encode(name)]</b>.</p>")
	if(wake_feedback)
		lines += "<p role='status'>[html_encode(wake_feedback)]</p>"
	lines += "<table class='regions'><tr><th>Region</th><th>Kind</th><th>Settled</th><th>State</th><th>Players</th><th></th></tr>"
	lines += "<tr class='here'><td>[html_encode(name)]</td><td>[shard_kind_text(kind, region)]</td><td>[land_stage_column(region, kind)]</td><td>up, you are here</td><td>[length(clients)]</td><td></td></tr>"
	for(var/id in order)
		var/list/peer = peers[id]
		var/state = peer["state"]
		var/players = isnum(peer["players"]) ? "[peer["players"]]" : "-"
		// Joining a frozen world wakes it at once; a cold one takes minutes, so it is woken from a trail.
		// Event regions are reached only when an admin sends players there (region_event.dm).
		// Lands across the sea only by ship (expedition_land.dm).
		var/join = (state == "UP" || state == "ASLEEP") && peer["kind"] != "EVENT" && peer["kind"] != "EXPEDITION" && peer["kind"] != "GATEWAY" ? "<a href='[player_href(id)]'>Join</a>" : ""
		var/actions = join
		if(wake_token && admin_wake_available(peer))
			if(peer["admin_wake_pending_until"] > world.time)
				actions += " Checking wake status"
			else
				actions = "<span class='region-links'>[join][join ? " " : ""]<a aria-label=\"Wake [html_encode(peer["name"])]\" href='byond://?region_wake=[id];region_directory=[directory_generation];region_wake_token=[wake_token]'>Wake</a></span>"
		lines += "<tr class='[lowertext(state)]'><td>[html_encode(peer["name"])]</td><td>[shard_kind_text(peer["kind"], id)]</td><td>[land_stage_column(id, peer["kind"])]</td><td>[shard_state_text(state, peer)]</td><td>[players]</td><td>[actions]</td></tr>"
	lines += "</table>"
	if(!order.len)
		lines += "<p>This is the only region in the group.</p>"
	else
		lines += "<p>Your character lives in one region. New characters start in [html_encode(region_name(start_region))] and reach the others by travelling.</p>"
	var/checked = last_poll ? "Checked [round((world.time - last_poll) / 10)] seconds ago." : "Not checked yet."
	lines += "<p><a href='byond://?region_refresh=1'>Refresh</a> [checked]</p>"
	return jointext(lines, "")

// Admins use the wake-only doorman route, which can thaw or resume a saved
// sleeper. Unlike travel, this action cannot start a stopped server.
/datum/shard_group/proc/admin_wake_available(list/peer)
	return enabled && peer && (peer["state"] == "ASLEEP" || peer["state"] == "COLD") && doorman && doorman_answering && copytext(doorman, 1, 11) == "127.0.0.1:" && copytext(peer_address(peer), 1, 11) == "127.0.0.1:"

/datum/shard_group/proc/admin_wake_selection_current(id, generation, list/peer, target)
	return shard_group == src && enabled && generation == "[directory_generation]" && peers[id] == peer && peer["address"] == target

// An awake port is not a verified peer. Only promote it with the same
// identity-checked report the normal poll uses.
/datum/shard_group/proc/record_admin_wake_state(id, list/entry)
	if(entry["state"] != "awake")
		record_sleeping(id, entry, world.time)
		return
	if(islist(entry["region"]) && isnum(entry["cached_age"]) && entry["cached_age"] <= SHARD_DOORMAN_FRESH_SECONDS)
		record(id, entry["region"], world.time)
		return
	var/list/peer = peers[id]
	if(peer["state"] != "UP" && peer["state"] != "MISMATCH")
		peer["state"] = "UNKNOWN"
		peer["players"] = null

// What the panel shows of the host, for admins: why every peer may read as down.
/datum/shard_group/proc/panel_admin_html()
	if(!doorman)
		return "<p class='note'>No host doorman is set, so sleeping regions read as down.</p>"
	if(!doorman_answering)
		return "<p class='note'>The host doorman at [html_encode(doorman)] does not answer, so sleeping regions read as down. Check that the host service runs.</p>"
	return ""

/proc/shard_kind_text(kind, id)
	switch(kind)
		if("SURFACE") return "surface"
		if("OCEANIC") return "ocean"
		if("UNDERGROUND") return "underground"
		if("RAILYARD") return "rail yard"
		if("RAID") return "raid"
		if("ORBIT") return "orbit"
		if("BARRACKS") return "barracks"
		if("BATTLE") return "battle"
		if("EVENT") return "event"
		if("TUTORIAL") return "practice rooms"
		if("GATEWAY") return "gateway"
		if("STATION") return "station"
		if("EXPEDITION") return "land across the sea"
	// Mars and the Moon are OTHER regions with a surveyed surface (space/survey.dm).
	if(kind == "OTHER" && survey_region_ok(id) && get_space_survey_map(id))
		return "off-world"
	return "special"

/proc/shard_state_text(state, list/peer = null)
	if(state == "STOPPED" && peer && peer["startable"])
		return "not running, starts when someone travels there"
	if(state == "WAKING" && peer && peer["preparing"])
		return "being prepared"
	switch(state)
		if("UP") return "up"
		if("ASLEEP") return "asleep, wakes when someone arrives"
		if("COLD") return "asleep, slow to wake"
		if("WAKING") return "waking up"
		if("STOPPED") return "stopped"
		if("UNKNOWN") return "not checked yet"
		if("MISMATCH") return "wrong server"
	return "not answering"

// Use the instance's existing host account declaration.
/proc/regions_wake_host_ckey()
	var/host_file = "config/host.txt"
	if(!fexists(host_file) || length(file(host_file)) > 128)
		return null
	var/host_key = trim(file2text(host_file))
	if(!host_key || findtext(host_key, "\n") || findtext(host_key, ascii2text(13)) || IsGuestKey(host_key))
		return null
	return ckey(host_key)

/proc/regions_wake_grant_digest(account)
	var/policy_file = "config/regions-admin-wake.txt"
	var/policy = fexists(policy_file) ? file2text(policy_file) : null
	if(!policy)
		return null
	var/list/lines = splittext(replacetext(policy, "[ascii2text(13)]\n", "\n"), "\n")
	if(lines[1] != "enabled")
		return null
	var/granted = FALSE
	for(var/i = 2, i <= lines.len, i++)
		var/line = lines[i]
		if(!length(line) || copytext(line, 1, 2) == "#")
			continue
		var/grantee = copytext(line, 7)
		if(copytext(line, 1, 7) != "allow " || !grantee || ckey(grantee) != grantee)
			return null
		if(grantee == account)
			granted = TRUE
	return granted ? md5(policy) : null

/client/verb/view_regions()
	set name = "Regions"
	set category = "OOC"
	show_regions()

/client/var/tmp/region_wake_nonce
/client/var/tmp/region_wake_authority

// Recheck the current authority on each use, including after a status reply.
// Links issued as host cannot be reused under a delegated grant.
/client/proc/regions_wake_token()
	var/account = ckey(key)
	var/authority
	if(account && !IsGuestKey(key) && account == regions_wake_host_ckey())
		authority = "host:[account]"
	else if(account && holder && holder.owner == src && check_rights(R_SERVER, FALSE, src))
		var/digest = regions_wake_grant_digest(account)
		if(digest)
			authority = "delegate:[account]:[digest]"
	if(authority != region_wake_authority)
		region_wake_authority = authority
		region_wake_nonce = null
	if(!authority)
		return null
	if(!region_wake_nonce)
		region_wake_nonce = md5("[world.realtime]-[REF(src)]-[rand(1, 1000000000)]")
	return region_wake_nonce

/client/proc/show_regions(wake_feedback)
	if(!shard_group.enabled)
		to_chat(src, SPAN_NOTICE("This server is not part of a region group."))
		return
	var/html = shard_group.panel_html(regions_wake_token(), wake_feedback)
	if(holder)
		html += shard_group.panel_admin_html()
	// A bare fragment is shown as plain text by the 516 client: browse it as a whole page.
	var/datum/browser/popup = new(mob, "shard_regions", shard_group.name, 560, 440)
	popup.add_head_content("<style>table.regions{border-collapse:collapse;width:100%}table.regions th,table.regions td{padding:3px 6px;text-align:left;border-bottom:1px solid #444}.region-links{white-space:nowrap}tr.here td{font-weight:bold}tr.down td,tr.stopped td{opacity:0.6}p.note{color:#c96}</style>")
	popup.set_content(html)
	popup.open(FALSE)

/client/proc/wake_region_from_panel(id, generation, token)
	if(!istext(token) || token != regions_wake_token())
		return
	var/datum/shard_group/G = shard_group
	var/list/peer = shard_id_valid(id) ? G.peers[id] : null
	if(generation != "[G.directory_generation]" || !G.admin_wake_available(peer))
		show_regions("That region can no longer be woken from this selection.")
		return
	if(peer["admin_wake_pending_until"] > world.time)
		show_regions("A wake request for [peer["name"]] is already being checked.")
		return
	var/mob/requester = mob
	var/datum/admins/authorizer = holder
	var/target = peer["address"]
	var/port = shard_address_port(target)
	peer["admin_wake_pending_until"] = world.time + SHARD_ADMIN_WAKE_RECHECK
	show_regions("Checking whether [peer["name"]] can be woken.")
	var/list/hosted = G.doorman_states()
	var/list/entry = hosted ? hosted["[port]"] : null
	// The status call yields. Rights and the selected directory entry must
	// still belong to this client and this region before the wake is sent.
	if(!requester || mob != requester || requester.client != src || holder != authorizer || token != regions_wake_token() || !G.admin_wake_selection_current(id, generation, peer, target))
		peer["admin_wake_pending_until"] = null
		if(requester && mob == requester && holder == authorizer)
			show_regions("The region selection changed. Select it again from the refreshed list.")
		return
	if(!entry)
		peer["admin_wake_pending_until"] = null
		show_regions("The host could not confirm that [peer["name"]] is asleep.")
		return
	var/list/identity = entry["region"]
	if(islist(identity) && (identity["group"] != G.group || identity["region"] != id))
		peer["admin_wake_pending_until"] = null
		G.record(id, identity, world.time)
		show_regions("The host reports a different region at the selected address.")
		return
	G.record_admin_wake_state(id, entry)
	if(entry["state"] != "asleep" || !G.admin_wake_available(peer))
		peer["admin_wake_pending_until"] = null
		show_regions("[peer["name"]] [entry["state"] == "waking" ? "is already waking up" : entry["state"] == "awake" ? "is already awake" : "is no longer available to wake"].")
		return
	log_admin("[key_name(requester)] requested a wake for region [id] from the Regions panel.")
	var/list/reply = G.ask_doorman("wake=1&port=[port]")
	var/status = "The host did not confirm the wake request for [peer["name"]]. Refresh to check its state."
	if(!reply || isnull(reply["ok"]) || (reply["ok"] && reply["port"] != port))
		peer["admin_wake_pending_until"] = world.time + SHARD_ADMIN_WAKE_RECHECK
	else
		if(!reply["ok"])
			peer["admin_wake_pending_until"] = null
			switch(reply["error"])
				if("low memory") status = "The host refused to wake [peer["name"]] because it is low on free memory."
				if("byond signed out") status = "The host refused to wake [peer["name"]] because BYOND on the host is signed out."
				else status = "The host refused to wake [peer["name"]]."
		else if(G.admin_wake_selection_current(id, generation, peer, target))
			// A terminal wake reply names a port and state. Read the full host
			// status for identity, player count, and stopped-world travel flags.
			if(reply["state"] == "awake" || reply["state"] == "stopped")
				hosted = G.doorman_states()
				entry = hosted ? hosted["[port]"] : null
				if(entry && G.admin_wake_selection_current(id, generation, peer, target))
					G.record_admin_wake_state(id, entry)
			else if(reply["state"] == "waking")
				reply["cold"] = entry["cold"]
				G.record_sleeping(id, reply, world.time)
			switch(reply["state"])
				if("waking") status = "[peer["name"]] is waking up. Refresh to check when it is ready."
				if("awake") status = "The host reports that [peer["name"]] is awake."
				if("asleep") status = "The host reports that [peer["name"]] is still asleep."
				if("stopped") status = "[peer["name"]] is stopped. No wake was performed."
			// The host may report an asleep peer again while a wake is settling.
			peer["admin_wake_pending_until"] = world.time + SHARD_ADMIN_WAKE_RECHECK
		else
			peer["admin_wake_pending_until"] = null
	if(requester && mob == requester && holder == authorizer && token == regions_wake_token())
		show_regions(status)

#undef SHARD_POLL_INTERVAL
#undef SHARD_REFRESH_FLOOR
#undef SHARD_DOORMAN_FRESH_SECONDS
#undef SHARD_POLL_TIMEOUT
#undef SHARD_MAX_REGIONS
#undef SHARD_ADMIN_WAKE_RECHECK
