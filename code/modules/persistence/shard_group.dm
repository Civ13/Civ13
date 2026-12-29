// Region group (sharded servers). Each region is its own DreamDaemon world
// with its own map and saves; this world learns the other regions of its
// group from config/shard_region.json and shows them to players. It stays off
// while that file is missing or invalid. Built and run by
// scripts/shard-group/shard_group.py; see docs/sharded-worlds.md.
//
// The shared core's region directory (core/core/modules/regions/region_directory.dm)
// keeps the peers, polls them, asks the doorman and wakes them. This file holds what
// is Civ13's own: the settings file, the land kinds, what lands tell each other, the
// epoch, region saves and the Regions panel.

// The doorman refreshes every 30 s; an older entry means it lost the world.
#define SHARD_DOORMAN_FRESH_SECONDS 90
// A wake may have reached the doorman even if its reply was lost. Give it the
// same 30 seconds as the host's wake spacing before offering the action again.
#define SHARD_ADMIN_WAKE_RECHECK 300

var/global/datum/shard_group/shard_group = new

/datum/shard_group
	parent_type = /datum/region_directory
	var/gateway_verified_access = FALSE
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
	// Companion games hosted alongside this group (e.g. Fortress Mode) that the Gateway can route players into via the relay.
	var/list/companions = null

/datum/shard_group/New()
	..()
	// This runs while globals initialise: the core's hooks must be Civ13's before anything is logged.
	civ13_core_hooks_choose()
	if(!region_directory_instance)
		region_directory_instance = src
	if(fexists("config/shard_region.json"))
		configure(file2text("config/shard_region.json"))

// Takes the settings file's text, or settings already decoded.
/datum/shard_group/configure(settings)
	if(istext(settings))
		try
			settings = json_decode(settings)
		catch
			return refuse("config/shard_region.json is not valid JSON")
	if(!..(settings))
		return FALSE
	// The routing relay (region_relay.dm) is optional; a bad setting turns only it off.
	configure_relay(settings)
	configure_companions(settings)
	return TRUE

/datum/shard_group/kind_valid(kind)
	return kind in list("SURFACE", "OCEANIC", "UNDERGROUND", "RAILYARD", "RAID", "ORBIT", "OTHER", "BARRACKS", "BATTLE", "EVENT", "TUTORIAL", "EXPEDITION", "GATEWAY", "STATION", "OUTBREAK", "ROUNDS", "HOTEL")

/datum/shard_group/configure_game(list/settings, list/self)
	save_minutes = 0
	if(!isnull(settings["save_minutes"]))
		if(!isnum(settings["save_minutes"]) || settings["save_minutes"] < 0 || settings["save_minutes"] > 1440)
			return "save_minutes must be 0 to 1440"
		save_minutes = round(settings["save_minutes"])
	travel_save_seconds = 60
	if(!isnull(settings["travel_save_seconds"]))
		if(!isnum(settings["travel_save_seconds"]) || settings["travel_save_seconds"] < 10 || settings["travel_save_seconds"] > 3600)
			return "travel_save_seconds must be 10 to 3600"
		travel_save_seconds = round(settings["travel_save_seconds"])
	reset_minutes = 0
	if(!isnull(settings["reset_minutes"]) && settings["reset_minutes"] != 0)
		if(!isnum(settings["reset_minutes"]) || settings["reset_minutes"] < 30 || settings["reset_minutes"] > 1440)
			return "reset_minutes must be 0 or 30 to 1440"
		if(self["kind"] != "RAID")
			return "only a RAID region can reset"
		reset_minutes = round(settings["reset_minutes"])
	edge_travel_oceans = settings["edge_travel_oceans"] == TRUE || settings["edge_travel_oceans"] == 1
	mines = settings["mines"] == TRUE || settings["mines"] == 1
	ruins = settings["ruins"] == TRUE || settings["ruins"] == 1
	gateway_verified_access = settings["gateway_verified_access"] == TRUE
	return null

/datum/shard_group/proc/configure_companions(list/settings)
	companions = null
	var/list/raw = settings?["companions"]
	if(!islist(raw) || !raw.len)
		return FALSE
	var/list/clean = list()
	for(var/id in raw)
		if(!istext(id) || !length(id) || length(id) > 32)
			continue
		var/list/entry = raw[id]
		if(!islist(entry))
			continue
		var/port = entry["port"]
		var/addr = entry["address"]
		if(!isnum(port) || port != round(port) || port < 1024 || port > 65535)
			continue
		if(!region_address_valid(addr))
			continue
		clean[lowertext(id)] = list(
			"name" = istext(entry["name"]) && length(entry["name"]) ? copytext(entry["name"], 1, 65) : id,
			"description" = istext(entry["description"]) ? copytext(entry["description"], 1, 161) : "",
			"port" = port,
			"address" = addr
		)
	if(clean.len)
		companions = clean
	return !!companions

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
	var/list/settings = null
	try
		settings = json_decode(file2text("config/shard_region.json"))
	catch
		return "refused:not_json"
	return reload(settings)

/datum/shard_group/reload_game(list/settings)
	configure_relay(settings)
	configure_companions(settings)
	// The shared admins file follows the gate (admins_file()).
	admins_file_path = null
	load_admins()
	world.log << "Region group: the front door is [gate ? gate : mainland]."

// Whatever answered on the old port was another world: what it could take no longer holds.
/datum/shard_group/forget_game(id, list/peer)
	for(var/field in list("birth_chart_records", "immunization_records", "skill_mastery_records", "stamina_effort_records", "airship_voyages", "sea_berth_passage", "pigeon_post", "away_travel", "away_truck", "away_ship", "away_plane", "vehicle_lock_handoffs"))
		peer[field] = FALSE

// The world CivilizationBot watches: it posts other regions' OOC and admin
// lines to Discord and its admins file is the group's. That is the front door
// players join (the relay's gate), else the mainland, so the host can move the
// mainland while the bot and the gate stay put.
/datum/shard_group/proc/discord_region()
	return gate || mainland

/datum/shard_group/clients_count()
	return length(clients) + (kind == "HOTEL" && hotel ? hotel.guests.len : 0)

// What a peer, the host tool or a player sees of this region, beside the core's fields.
/datum/shard_group/describe_game(list/answer)
	answer["map"] = map ? map.title : null
	// Without book research other regions follow the mainland's epoch (follow_mainland_epoch).
	if(map)
		answer["ordinal_age"] = map.ordinal_age
	answer["train_stations"] = train_route_advertisements()
	// Where this land's railway lines meet the map edge (train_edge_crossing.dm).
	answer["railheads"] = train_edge_railheads()
	answer["rail_journeys"] = rail_journey_advert()
	// The runways a flight plan can end on here (aircraft_runways.dm).
	answer["air_strips"] = aircraft_runway_advert()
	// Decoder capability, independent of whether this world records new births.
	answer["birth_chart_records"] = TRUE
	// Launcher presence (launcher_presence.dm): hashed ids of the players here.
	if(launcher_presence_instance)
		answer["presence"] = launcher_presence_instance.peer_ids()
	answer["immunization_records"] = TRUE
	answer["skill_mastery_records"] = TRUE
	answer["stamina_effort_records"] = TRUE
	answer["airship_voyages"] = TRUE
	answer["sea_berth_passage"] = TRUE
	answer["pigeon_post"] = TRUE
	answer["away_travel"] = TRUE
	answer["away_truck"] = TRUE
	answer["away_ship"] = TRUE
	answer["away_plane"] = TRUE
	answer["vehicle_lock_handoffs"] = save_minutes > 0 && !reset_minutes
	// Nothing can arrive while the agent here is on hold (transfer_bridge.dm).
	if(transfer_bridge && transfer_bridge.held())
		answer["transfers_held"] = 1
		transfer_bridge.warn_held()
	// Stations ask before sending a new party (party_train.dm).
	if(kind == "RAILYARD")
		answer["free_berths"] = party_train_free_berths()
	// Launch offices ask before founding a station (space/orbit_world.dm).
	if(kind == "ORBIT")
		answer["free_planes"] = length(orbit_free_lots())
		// Rockets pick a free berth before they launch (space/orbit_docking.dm).
		answer["docking_ports"] = orbit_docking_advertisements()
		// Ground stations drop satellites that swung off pointing (space/orbit_satellites.dm).
		answer["satellites"] = orbit_satellite_advertisements()
	// The host tool and launcher show what the TDM battle is doing (tdm_barracks).
	if(kind == "BATTLE" && tdm_battle_active())
		answer["battle_phase"] = tdm_battle.phase()
	if(kind == "BARRACKS" && tdm_barracks_active())
		answer["battle_phase"] = tdm_barracks.status_fresh() ? tdm_barracks.status["phase"] : null
	// The host tool and launcher show how many characters wait here while their
	// players are at an event (region_event.dm).
	if(kind != "EVENT")
		answer["event_away"] = length(event_stashes())
	// The launcher's region board shows each region's local time (world_calendar.dm).
	var/list/calendar = world_calendar_status()
	if(calendar)
		answer["calendar"] = calendar

// What an up peer says of itself, beside the core's fields.
/datum/shard_group/record_game(id, list/peer, list/reply)
	peer["birth_chart_records"] = (reply["birth_chart_records"] == TRUE)
	peer["immunization_records"] = (reply["immunization_records"] == TRUE)
	peer["skill_mastery_records"] = (reply["skill_mastery_records"] == TRUE)
	peer["stamina_effort_records"] = (reply["stamina_effort_records"] == TRUE)
	peer["airship_voyages"] = (reply["airship_voyages"] == TRUE)
	peer["sea_berth_passage"] = (reply["sea_berth_passage"] == TRUE)
	peer["pigeon_post"] = (reply["pigeon_post"] == TRUE)
	peer["away_travel"] = (reply["away_travel"] == TRUE)
	peer["away_truck"] = (reply["away_truck"] == TRUE)
	peer["away_ship"] = (reply["away_ship"] == TRUE)
	peer["away_plane"] = (reply["away_plane"] == TRUE)
	peer["vehicle_lock_handoffs"] = (reply["vehicle_lock_handoffs"] == TRUE)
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
// lobby for an admin: every region except a non-persistent mainland does, and
// managed fresh persistent lands (including the mainland) also start once
// loading finishes. A world holding a save it did not restore waits for an
// admin rather than starting a fresh round over it.
/datum/shard_group/proc/autostarts_round()
	// A TDM battle world waits for players like any TDM server; the barracks
	// (tdm_barracks) is always playing, mainland or not, and so are a station
	// that is a game of its own (station_persistence) and an Outbreak county.
	// A server of rounds (round_server_active) is its group's mainland and has the ordinary lobby.
	if(enabled && kind == "BATTLE")
		return FALSE
	if(!enabled || !region || (region == mainland && !(kind in list("BARRACKS", "STATION", "OUTBREAK", "HOTEL")) && !(map && map.persistence)))
		return FALSE
	if(persistence_restart.startup_hold || map_storage.round_restored)
		return FALSE
	if(fexists("map_saves/map.txt") || fexists("map_saves/round.json") || fexists("map_saves/save_complete.txt"))
		log_game("Region group: a save is present but was not restored, so the round waits for an admin.")
		return FALSE
	return TRUE

/// Returns TRUE in a world that plays its one map round after round (region kind ROUNDS, such as a
/// Deep Crew server): no map vote ends its rounds, and it restarts onto the map it has.
/proc/round_server_active()
	return shard_group && shard_group.enabled && shard_group.kind == "ROUNDS"

// Called by the lobby once any restart load has finished. Waits for world
// setup, then lets the round start as if an admin had pressed Start Now.
// Always-on worlds and managed fresh persistent lands skip the countdown.
/proc/region_round_autostart(datum/controller/gameticker/T)
	if(!T || !shard_group.autostarts_round())
		return FALSE
	// Checked every tick: the round (and a gateway's first forward) starts as soon as setup ends.
	while(!world_setup_finished)
		sleep(1)
	if(!shard_group.autostarts_round())
		return FALSE
	T.admin_started = TRUE
	// The Barracks and managed fresh persistent lands have no pregame countdown.
	if((shard_group.kind in list("BARRACKS", "TUTORIAL", "GATEWAY", "STATION", "OUTBREAK", "HOTEL")) || (map && map.persistence))
		T.skip_pregame_countdown = TRUE
	log_game("Region group: [shard_group.region] starts its round on its own.")
	return TRUE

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

// The core tells the player; a player in the gateway lobby also sees the wake on the
// cartographer's room's wake panel (region_gateway_wake.dm): the land's actual state as
// the doorman reports it, never a guessed progress.
/datum/shard_group/wake_told(mob/notify, id, phase, line, waited = 0)
	..()
	if(istype(notify, /mob/new_player) && notify.client)
		region_gateway_wake_panel(notify, region_name(id), phase, line)

// A player in the gateway lobby is sent on by itself; a traveller waits where they stand.
/datum/shard_group/wake_notice(id, eta, mob/notify = null)
	return "[..()] [istype(notify, /mob/new_player) ? "You are sent on as soon as it is ready." : "Stay where you are."]"

// Rides the core's once-a-minute poll.
/datum/shard_group/polled()
	land_stages_refresh_due() // land_stage.dm
	land_sample_post()
	nations_refresh_due() // nation.dm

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
	persistence_note_progress()
	if(persistence_ship_landfall_waiting())
		persistence_request_ship_landfall_save()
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
				actions = "<span class='region-links'>[join][join ? " " : ""]<a aria-label=\"Wake [html_encode(peer["name"])]\" href='byond://?region_wake=[id];region_directory=[generation];region_wake_token=[wake_token]'>Wake</a></span>"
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

/datum/shard_group/proc/admin_wake_selection_current(id, selected_generation, list/peer, target)
	return shard_group == src && enabled && selected_generation == "[generation]" && peers[id] == peer && peer["address"] == target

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
		if("OUTBREAK") return "county"
		if("ROUNDS") return "rounds"
		if("HOTEL") return "hotel"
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
	var/list/peer = region_id_valid(id) ? G.peers[id] : null
	if(generation != "[G.generation]" || !G.admin_wake_available(peer))
		show_regions("That region can no longer be woken from this selection.")
		return
	if(peer["admin_wake_pending_until"] > world.time)
		show_regions("A wake request for [peer["name"]] is already being checked.")
		return
	var/mob/requester = mob
	var/datum/admins/authorizer = holder
	var/target = peer["address"]
	var/port = region_address_port(target)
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

#undef SHARD_DOORMAN_FRESH_SECONDS
#undef SHARD_ADMIN_WAKE_RECHECK
