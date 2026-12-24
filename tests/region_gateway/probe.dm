// Gateway region fixture: the real region_gateway.dm, shard_group.dm and
// region_home.dm procs on a small world with a hand-made group. The transfer
// agent is a stub subtype that answers /account with canned verdicts. No client
// joins: the login forward, the relay route and the link are not driven.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	area = /area/caribbean
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Closed gateway region fixture"

var/global/list/gateway_probe_checks = list()
var/global/list/gateway_probe_failed = list()
var/global/gateway_probe_runtime_error = FALSE

/world/Error(exception/E)
	gateway_probe_runtime_error = TRUE
	world.log << "Unexpected fixture runtime: [E] at [E.file]:[E.line]"
	return ..()

/proc/gateway_probe_check(label, passed)
	gateway_probe_checks += list(list("label" = label, "passed" = !!passed))
	if (!passed)
		gateway_probe_failed += label

// The gateway's transfer agent: the next /account answer, and what was asked.
/datum/transfer_bridge/gateway_probe
	var/list/next_answer = null
	var/list/custody_answer
	var/list/escrow_answer
	var/list/escrow_request
	var/list/asked = list()

/datum/transfer_bridge/gateway_probe/enabled()
	return TRUE

/datum/transfer_bridge/gateway_probe/request(path, list/body)
	asked += list(list("path" = path, "body" = body))
	if (path == "/chart/request")
		return list("ok" = TRUE, "result" = list())
	if (path == "/lobby/account-status")
		return custody_answer
	if (path == "/escrow")
		escrow_request = body
		return escrow_answer
	return next_answer

/datum/transfer_bridge/gateway_probe/first_join/request(path, list/body)
	if (path == "/account" && body["op"] == "managed_revival")
		asked += list(list("path" = path, "body" = body))
		if (fexists("source-retired-revival.json"))
			var/list/response = json_decode(file2text("source-retired-revival.json"))
			if (body["ckey"] != response["record"]["owner"] || json_encode(body["record"]) != json_encode(response["record"]))
				return list("ok" = FALSE)
			return response["reply"]
		return list("ok" = TRUE, "result" = list("allowed" = TRUE))
	if (path == "/lobby/account-status" && revive_source_on_lookup)
		var/list/bodies = map_storage.local_character_bodies(body["ckey"])
		var/mob/living/human/H = bodies.len == 1 ? bodies[1] : null
		if (H?.stat == DEAD && H.managed_source_death)
			// Use the same ordinary revival proc as an in-game revival kit.
			H.revive()
			revive_source_on_lookup = FALSE
	if (path == "/save" || path == "/load")
		asked += list(list("path" = path, "body" = body))
		return list("ok" = TRUE, "result" = list("ledger_seq" = 0, "replay" = list()))
	return ..()

/datum/transfer_bridge/gateway_probe/first_join/var/revive_source_on_lookup = FALSE

/proc/gateway_probe_group(region)
	return json_encode(list("group" = "earth", "region" = region, "mainland" = "gaia", "start_region" = "gaia",
		"regions" = list(
			list("id" = "gateway", "name" = "Gateway", "kind" = "GATEWAY", "address" = "play.example:1714"),
			list("id" = "gaia", "name" = "Gaia", "kind" = "SURFACE", "address" = "play.example:1771"),
			list("id" = "northamerica", "name" = "North America", "kind" = "SURFACE", "address" = "play.example:1744"),
			list("id" = "tutorial", "name" = "Tutorial", "kind" = "TUTORIAL", "address" = "play.example:1760"))))

/proc/gateway_probe_answer(verdict, home)
	return list("ok" = TRUE, "result" = list("verdict" = verdict, "home" = home))

/obj/map_metadata/gateway_probe/New()
	return

/obj/map_metadata/gateway_probe/managed/uses_durable_metadata()
	return persistence

/obj/map_metadata/gateway/gateway_probe/New()
	return

// Use the real config parser, startup check and character registry. The map
// supplies a late-join turf even when the guard should refuse to use it.
/proc/gateway_probe_autospawn(datum/transfer_bridge/gateway_probe/bridge)
	var/agent_name = "lifecycle_fixture"
	var/owner = agent_account_for(agent_name)
	var/turf/start = locate(7, 7, 1)
	latejoin_turfs = list("JoinLate" = list(start))
	text2file("agent [agent_name] fixture_only_unused_value_00000000 characters\nautospawn [agent_name] Rowan\n", "config/agent-control.txt")
	map = new /obj/map_metadata/gateway/gateway_probe
	shard_group.configure(gateway_probe_group("gateway"))
	agent_control.autospawn_all()
	gateway_probe_check("autospawn/empty_gateway", length(agent_control.autospawns) == 1 && !agent_characters.len && !region_home_living_body(owner))
	shard_group.enabled = FALSE
	agent_control.autospawn_all()
	gateway_probe_check("autospawn/gateway_map_without_directory", !agent_characters.len && !region_home_living_body(owner))
	map = new /obj/map_metadata/gateway_probe
	map.persistence = TRUE
	shard_group.configure(gateway_probe_group("gaia"))
	var/requests = bridge.asked.len
	agent_control.autospawn_all()
	gateway_probe_check("autospawn/fresh_gaia_stays_empty", !agent_characters.len && !region_home_living_body(owner))
	bridge.next_answer = gateway_probe_answer("TRAVELLING", "northamerica")
	agent_control.autospawn_all()
	gateway_probe_check("autospawn/no_spawn_or_claim_during_escrow", !agent_characters.len && bridge.asked.len == requests)
	text2file("{", "config/shard_region.json")
	shard_group.configure(file2text("config/shard_region.json"))
	agent_control.autospawn_all()
	gateway_probe_check("autospawn/unreadable_group_stays_empty", !agent_characters.len && !region_home_living_body(owner))
	fdel("config/shard_region.json")
	agent_control.autospawn_all()
	gateway_probe_check("autospawn/standalone_stays_empty", !agent_characters.len && !region_home_living_body(owner))
	var/datum/agent_identity/identity = agent_control.agents[agent_name]
	var/spawn_refused = FALSE
	try
		agent_control.act_character_spawn(identity, list("target" = "turf:[start.x],[start.y],[start.z]"))
	catch (var/exception/E)
		spawn_refused = E.name == "agent_control_error"
	gateway_probe_check("autospawn/direct_spawn_is_refused", spawn_refused && !agent_characters.len && !region_home_living_body(owner))

	// The test constructs a saved legacy body out of band. This is no proof
	// of a fresh, authenticated Join or of migration from a real account.
	var/mob/living/human/H = new(start)
	H.take_persistence_ownership(owner)
	H.persistence_restored = TRUE
	H.fully_replace_character_name(H.real_name, "Legacy Fixture")
	var/obj/item/keepsake = new /obj/item/stack/material/cloth(H)
	shard_group.configure(gateway_probe_group("gaia"))
	agent_control.autospawn_all()
	var/list/characters = agent_control.act_character_list(identity, list())
	gateway_probe_check("autospawn/legacy_body_is_not_adopted", !agent_character_for(H) && !length(characters["characters"]))
	gateway_probe_check("autospawn/legacy_body_wait_preserves_the_save", H.persistence_owner_ckey == owner && H.real_name == "Legacy Fixture" && keepsake.loc == H && region_home_living_body(owner) == H)
	var/datum/agent_character/previous_controller = new
	previous_controller.body = H
	previous_controller.owner_agent = agent_name
	gateway_probe_check("autospawn/previous_synthetic_controller_cannot_drive", !previous_controller.can_drive(identity))
	agent_characters[H] = previous_controller
	text2file("# Reload the managed setting.\n", "config/agent-control.txt")
	agent_control.reload()
	gateway_probe_check("autospawn/reload_disarms_a_legacy_queue", !agent_character_for(H) && previous_controller.queue_generation > 0)
	gateway_probe_check("autospawn/legacy_body_does_not_claim_or_route", bridge.asked.len == requests)
	H.set_stat(DEAD)
	agent_control.autospawn_all()
	gateway_probe_check("autospawn/death_does_not_create_another_life", !region_home_living_body(owner) && !agent_character_for(H))

/proc/gateway_probe_run()
	makeDatumRefLists()
	var/datum/transfer_bridge/gateway_probe/bridge = new
	transfer_bridge = bridge

	gateway_probe_check("config/accepts_gateway", shard_group.configure(gateway_probe_group("gateway")) && shard_group.kind == "GATEWAY")
	gateway_probe_check("here", region_gateway_here())
	gateway_probe_check("kind_text", shard_kind_text("GATEWAY", "gateway") == "gateway")

	gateway_probe_check("room/no_return_link_at_gateway", !region_gateway_lobby_room_url())

	// Every account goes on: the home the agent names, or the start region for a new one.
	bridge.next_answer = gateway_probe_answer("ELSEWHERE", "northamerica")
	var/list/where = region_gateway_destination("Somebody")
	gateway_probe_check("home/elsewhere", where["home"] == "northamerica")
	var/list/sent = bridge.asked[bridge.asked.len]
	gateway_probe_check("home/claim_without_body", sent["path"] == "/account" && sent["body"]["op"] == "claim" && sent["body"]["ckey"] == "somebody" && isnull(sent["body"]["body"]))
	bridge.next_answer = gateway_probe_answer("ELSEWHERE", "gaia")
	where = region_gateway_destination("Newcomer")
	gateway_probe_check("home/new_player_start_region", where["home"] == "gaia")
	bridge.next_answer = gateway_probe_answer("PENDING", null)
	where = region_gateway_destination("Somebody")
	gateway_probe_check("wait/pending", isnull(where["home"]) && findtext(where["wait"], "settled"))
	bridge.next_answer = gateway_probe_answer("TRAVELLING", "northamerica")
	where = region_gateway_destination("Somebody")
	gateway_probe_check("wait/travelling", isnull(where["home"]) && findtext(where["wait"], "on its way"))
	bridge.next_answer = null
	where = region_gateway_destination("Somebody")
	gateway_probe_check("wait/agent_silent", isnull(where["home"]) && findtext(where["wait"], "not answering"))
	bridge.next_answer = gateway_probe_answer("ELSEWHERE", "atlantis")
	where = region_gateway_destination("Somebody")
	gateway_probe_check("wait/unknown_home", isnull(where["home"]) && findtext(where["wait"], "not known"))
	bridge.next_answer = gateway_probe_answer("HOME", "gateway")
	where = region_gateway_destination("Somebody")
	gateway_probe_check("wait/home_here_is_a_mistake", isnull(where["home"]) && findtext(where["wait"], "admin"))
	bridge.next_answer = gateway_probe_answer("ELSEWHERE", "land:3,4")
	var/before = bridge.asked.len
	where = region_gateway_destination("Sailor")
	sent = bridge.asked[bridge.asked.len]
	gateway_probe_check("wait/parked_land_summoned", isnull(where["home"]) && bridge.asked.len == before + 2 && sent["path"] == "/chart/request" && sent["body"]["op"] == "summon")
	before = bridge.asked.len
	where = region_gateway_destination("Guest-12345")
	gateway_probe_check("guest/start_region_unasked", where["home"] == "gaia" && bridge.asked.len == before)
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "HOME", "region" = "northamerica"))
	where = region_gateway_destination("Somebody", 3, TRUE)
	sent = bridge.asked[bridge.asked.len]
	gateway_probe_check("roster/looks_up_exact_owner", where["home"] == "northamerica" && sent["path"] == "/lobby/home" && sent["body"]["ckey"] == "@3somebody" && isnull(sent["body"]["op"]))
	bridge.next_answer["result"] = list("state" = "NO_HOME", "region" = "gaia")
	where = region_gateway_destination("Somebody", 3, TRUE)
	gateway_probe_check("roster/directory_confirms_start", where["home"] == "gaia")
	bridge.next_answer["result"] = list("state" = "NO_HOME", "region" = "northamerica")
	where = region_gateway_destination("Somebody", 3, TRUE)
	gateway_probe_check("roster/refuses_false_start", isnull(where["home"]) && where["wait"])
	bridge.next_answer["result"] = list("state" = "TRAVELLING", "region" = "northamerica")
	where = region_gateway_destination("Somebody", 3, TRUE)
	gateway_probe_check("roster/escrow_no_handoff", isnull(where["home"]) && findtext(where["wait"], "on its way"))
	bridge.next_answer = null
	where = region_gateway_destination("Somebody", 3, TRUE)
	gateway_probe_check("roster/agent_unavailable_no_fallback", isnull(where["home"]) && findtext(where["wait"], "cannot confirm"))
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "PARKED", "home" = "land:4,6"))
	before = bridge.asked.len
	where = region_gateway_destination("Somebody", 3, TRUE)
	sent = bridge.asked[bridge.asked.len]
	gateway_probe_check("roster/confirmed_parked_returns_no_route_or_wake", isnull(where["home"]) && where["parked"] == "land:4,6" && bridge.asked.len == before + 1 && sent["path"] == "/lobby/home" && sent["body"]["ckey"] == "@3somebody")
	bridge.next_answer = gateway_probe_answer("ELSEWHERE", "northamerica")
	where = region_gateway_destination("Somebody", 3)
	sent = bridge.asked[bridge.asked.len]
	gateway_probe_check("home/normal_connect_uses_exact_slot", where["home"] == "northamerica" && sent["path"] == "/account" && sent["body"]["ckey"] == "@3somebody")

	// The cartographer's room: a new account (no home yet) stops there, and an
	// account with a character in the world goes straight on. Both ask only the
	// read-only home lookup, for the exact active slot.
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "NO_HOME", "region" = "gaia"))
	gateway_probe_check("room/new_account_stops", region_gateway_room_stop("newcomer", 1))
	sent = bridge.asked[bridge.asked.len]
	gateway_probe_check("room/read_only_lookup", sent["path"] == "/lobby/home" && sent["body"]["ckey"] == "newcomer" && isnull(sent["body"]["op"]))
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "HOME", "region" = "northamerica"))
	gateway_probe_check("room/character_in_world_goes_on", !region_gateway_room_stop("somebody", 2))
	sent = bridge.asked[bridge.asked.len]
	gateway_probe_check("room/exact_slot_owner", sent["body"]["ckey"] == "@2somebody")
	bridge.next_answer = null
	gateway_probe_check("room/silent_directory_goes_on", !region_gateway_room_stop("somebody", 1))
	var/obj/item/canvas/room_painting = region_gateway_room_painting()
	gateway_probe_check("room/painting_is_a_full_canvas", room_painting.finished && !(room_painting in painting_registry) && length(painting_unpack(room_painting.paint_data, 64 * 64)) == 64 * 64 && length(painting_palette_list(room_painting.palette)) <= 16)
	var/room_page = region_gateway_room_page("byond://?gateway_room=overview", "", "Guests have no characters.", "byond://?gateway_room=wake", "")
	gateway_probe_check("room/page_cards", findtext(room_page, "World Overview") && findtext(room_page, "Guests have no characters.") && !findtext(room_page, "gateway_room=characters") && findtext(room_page, "gateway_room=wake"))

	// Character sheets: a real body's portrait is valid painting data, and a
	// tampered one is refused.
	// Startup hooks don't run in this fixture; the sheet's flavour text needs the pronouns.
	for (var/gender_type in typesof(/datum/gender))
		var/datum/gender/pronouns = new gender_type
		gender_datums[pronouns.key] = pronouns
	var/mob/living/human/sheet_body = new(locate(5, 5, 1))
	var/list/sheet = sheet_body.character_summary_body(1)
	var/list/sheet_portrait = sheet["portrait"]
	gateway_probe_check("sheet/portrait_from_body", islist(sheet_portrait) && islist(character_summary_portrait_ok(sheet_portrait)))
	var/list/portraits = sheet_body.character_portraits_body(1)
	// The fixture body has no sprite, so its portraits are empty and skipped.
	gateway_probe_check("sheet/empty_body_writes_no_portraits", isnull(portraits))
	var/icon/canvas = icon('icons/obj/paintings.dmi', "frame_wall")
	canvas.Blend("#00000000", ICON_MULTIPLY)
	canvas.DrawBox("#ff0000", 1, 1, 32, 16)
	var/list/two_tone = character_portrait_encode(canvas)
	gateway_probe_check("sheet/portrait_encodes_rows", islist(two_tone) && two_tone[1] == "#ff0000" && two_tone[2] == "0~512.1~512.")
	var/icon/busy = icon('icons/obj/paintings.dmi', "frame_wall")
	busy.Blend("#00000000", ICON_MULTIPLY)
	for(var/px = 1, px <= 32, px++)
		for(var/py = 1, py <= 3, py++)
			busy.DrawBox(rgb(px * 7, py * 60, 100), px, py)
	var/list/many = character_portrait_encode(busy)
	gateway_probe_check("sheet/portrait_caps_colours", islist(many) && length(splittext(many[1], ",")) == 63 && length(many[2]) < 1100)
	gateway_probe_check("sheet/transparent_icon_is_no_portrait", isnull(character_portrait_encode(icon('icons/obj/paintings.dmi', "frame_wall") * "#00000000")))
	gateway_probe_check("sheet/portrait_runs_packed", character_portrait_pack(list("0", "0", "0", "0", "a", "b", "b")) == "0~4.abb")
	gateway_probe_check("sheet/skills_listed", islist(sheet["skills"]) && length(sheet["skills"]) == length(character_local_body_skills()))
	gateway_probe_check("sheet/tampered_portrait_refused", !character_summary_portrait_ok(list(32, 32, "#000000');alert(1)//", "0~1024.")) && !character_summary_portrait_ok(list(32, 32, "#000000", "1~1024.")) && !character_summary_portrait_ok(list(32, 32, "#000000", "0~1000.")))
	var/icon/red_portrait = region_gateway_room_portrait_icon(list(32, 32, "#30271e,#ff0000", "1~1024."))
	var/icon/blue_portrait = region_gateway_room_portrait_icon(list(32, 32, "#30271e,#0000ff", "1~1024."))
	gateway_probe_check("room/portraits_are_independent", red_portrait?.GetPixel(16, 16) == "#ff0000" && blue_portrait?.GetPixel(16, 16) == "#0000ff")
	gateway_probe_check("room/empty_portrait_keeps_volcano", isnull(region_gateway_room_portrait_icon(list(32, 32, "#30271e", "0~1024."))))
	var/sign_sheet = region_gateway_roster_sheet(list("sign" = "the Ox", "sign_text" = "Born under the Ox, in early spring: a ploughman."), "x")
	gateway_probe_check("sheet/sign_named_once", findtext(sign_sheet, "In early spring: a ploughman.") && !findtext(sign_sheet, "Born under the Ox,"))
	gateway_probe_check("sheet/saved_date", character_summary_saved_text("1795953600") == "29 Nov 2026" && isnull(character_summary_saved_text("abc")))
	qdel(sheet_body)

	// Nobody plays here, not even a guest.
	var/mob/new_player/lobby = new
	gateway_probe_check("join/refused", !region_home_admit(lobby))
	qdel(lobby)

	// While a land cannot be reached, the practice rooms are offered when the tutorial is up,
	// and the gateway never opens in-world rooms of its own.
	var/list/tutorial = shard_group.peers["tutorial"]
	tutorial["state"] = "DOWN"
	gateway_probe_check("practice/none_without_tutorial", region_gateway_practice_link() == "" && !practice_room_available())
	tutorial["state"] = "UP"
	gateway_probe_check("practice/offered", findtext(region_gateway_practice_link(), "gateway_practice=1") && tutorial_region_peer() == "tutorial" && practice_room_available())

	// Unchecked peers are not a confirmed zero at startup.
	gateway_probe_check("hub/unchecked", !findtext(region_gateway_hub_status(), "Players across regions"))
	shard_group.record("gaia", list("group" = "earth", "region" = "gaia", "map" = "Gaia", "players" = 3), world.time)
	shard_group.record("northamerica", list("group" = "earth", "region" = "northamerica", "players" = 2), world.time)
	shard_group.record("tutorial", list("group" = "earth", "region" = "tutorial", "players" = 1), world.time)
	var/list/population = region_gateway_population()
	gateway_probe_check("players/across_regions", population["players"] == 6 && population["unknown"] == 0)
	var/hub = region_gateway_hub_status()
	gateway_probe_check("hub/mainland_and_players", findtext(hub, "Mainland:") && findtext(hub, "Gaia") && findtext(hub, "Players across regions:</b> 6<br>"))

	// A TDM front door names the battle map instead of the waiting room.
	tutorial["kind"] = "BATTLE"
	shard_group.record("tutorial", list("group" = "earth", "region" = "tutorial", "map" = "Karak", "players" = 1), world.time)
	hub = region_gateway_hub_status()
	gateway_probe_check("hub/battle_map", findtext(hub, "<b>Battle:</b> Karak<br>") && !findtext(hub, "Mainland:"))
	tutorial["kind"] = "TUTORIAL"
	gateway_probe_check("hub/mainland_again", findtext(region_gateway_hub_status(), "<b>Mainland:</b> Gaia<br>"))

	shard_group.record_sleeping("tutorial", list("state" = "asleep"), world.time)
	gateway_probe_check("players/sleeping_zero", region_gateway_population()["players"] == 5 && region_gateway_population()["unknown"] == 0)
	shard_group.record_sleeping("northamerica", list("state" = "stopped"), world.time)
	gateway_probe_check("players/stopped_zero", region_gateway_population()["players"] == 3 && region_gateway_population()["unknown"] == 0)
	shard_group.record_sleeping("tutorial", list("state" = "waking"), world.time)
	gateway_probe_check("hub/partial_waking", findtext(region_gateway_hub_status(), "Players across regions:</b> 3<br>"))
	shard_group.record("northamerica", list("group" = "other", "region" = "northamerica", "players" = 50), world.time)
	gateway_probe_check("hub/partial_mismatch", findtext(region_gateway_hub_status(), "Players across regions:</b> 3<br>") && region_gateway_population()["unknown"] == 2)
	shard_group.record("gaia", list("group" = "earth", "region" = "gaia", "players" = 99), world.time - (4 MINUTES))
	gateway_probe_check("hub/stale_unavailable", region_gateway_population()["players"] == 0 && !findtext(region_gateway_hub_status(), "Players across regions"))
	shard_group.record("gaia", list("group" = "earth", "region" = "gaia", "players" = -5), world.time)
	shard_group.record("northamerica", list("group" = "earth", "region" = "northamerica", "players" = 0.5), world.time)
	gateway_probe_check("players/invalid_ignored", region_gateway_population()["unknown"] == 3)
	shard_group.record("gaia", list("group" = "earth", "region" = "gaia", "players" = 0), world.time)
	shard_group.record_sleeping("northamerica", list("state" = "asleep", "cold" = TRUE), world.time)
	shard_group.record_sleeping("tutorial", list("state" = "stopped"), world.time)
	gateway_probe_check("hub/confirmed_zero", findtext(region_gateway_hub_status(), "Players across regions:</b> 0<br>"))

	// The public overview is a projection of cached fixed-world peers.
	var/list/public_gaia = shard_group.peers["gaia"]
	gateway_probe_check("overview/confirmed_zero", region_gateway_public_players(public_gaia, region_gateway_public_state(public_gaia, world.time)) == "0")
	var/list/stale = list("checked" = world.time - (3 MINUTES), "state" = "UP", "players" = 71)
	gateway_probe_check("overview/stale_not_zero", region_gateway_public_state(stale, world.time) == "Unknown" && region_gateway_public_players(stale, "Unknown") == "&mdash;")
	gateway_probe_check("overview/rejects_invalid_count", region_gateway_public_players(list("players" = 1.5), "Online") == "&mdash;")
	public_gaia["ordinal_age"] = 0
	gateway_probe_check("overview/online_epoch", region_gateway_public_epoch(public_gaia, "Online") == "Stone Age")
	gateway_probe_check("overview/invalid_or_stale_epoch", region_gateway_public_epoch(list("ordinal_age" = 1000), "Online") == "&mdash;" && region_gateway_public_epoch(public_gaia, "Unknown") == "&mdash;")
	public_gaia["name"] = "Gaia <public>"
	shard_group.peers["pacific"] = list("name" = "Pacific Ocean", "kind" = "OCEANIC", "checked" = world.time, "state" = "UP", "players" = 1, "address" = "private-host.example:1791", "train_stations" = list("Private Platform"))
	shard_group.peers["test_private_expedition"] = list("name" = "Private Expedition", "kind" = "EXPEDITION", "address" = "private-host.example:1792")
	shard_group.order += "pacific"
	shard_group.order += "test_private_expedition"
	before = bridge.asked.len
	var/chart = region_gateway_overview_html(null)
	gateway_probe_check("overview/land_and_ocean", findtext(chart, "Gaia") && findtext(chart, "Pacific Ocean") && findtext(chart, "Ocean"))
	gateway_probe_check("overview/escapes_name", findtext(chart, "Gaia &lt;public&gt;") && !findtext(chart, "Gaia <public>"))
	gateway_probe_check("overview/suppresses_private_and_service", !findtext(chart, "Private Expedition") && !findtext(chart, ">Tutorial<") && !findtext(chart, ">Gateway<"))
	gateway_probe_check("overview/no_addresses_stations_or_travel", !findtext(chart, "private-host.example") && !findtext(chart, "Private Platform") && !findtext(chart, "region_go="))
	gateway_probe_check("overview/no_agent_queries", before == bridge.asked.len)

	gateway_probe_check("overview/no_character_defaults_to_gaia", findtext(chart, "Gaia &lt;public&gt; <span class='gw-detail'>(Default continent)") && !findtext(chart, "(Last known continent)"))
	gateway_probe_check("overview/current_sheet_uses_region_id", region_gateway_overview_continent(list("region" = "northamerica", "land" = "Gaia &lt;public&gt;")) == "northamerica")
	gateway_probe_check("overview/legacy_sheet_resolves_escaped_name", region_gateway_overview_continent(list("land" = "Gaia &lt;public&gt;")) == "gaia")
	gateway_probe_check("overview/unmapped_or_ocean_defaults", !region_gateway_overview_continent(list("region" = "pacific", "land" = "Gaia &lt;public&gt;")) && !region_gateway_overview_continent(list("land" = "Private Expedition")))
	var/list/other_land = shard_group.peers["northamerica"]
	other_land["name"] = "Gaia <public>"
	gateway_probe_check("overview/ambiguous_old_name_defaults", !region_gateway_overview_continent(list("land" = "Gaia &lt;public&gt;")))
	other_land["name"] = "North America"

	// Seen from a land: no Join link, no edge crossing, nobody sent there.
	gateway_probe_check("config/land_view", shard_group.configure(gateway_probe_group("gaia")) && !region_gateway_here())
	// Model a configured front door without starting a relay or loading a token.
	shard_group.gate = "gateway"
	var/list/peer = shard_group.peers["gateway"]
	peer["state"] = "UP"
	gateway_probe_check("room/return_link_from_land", region_gateway_lobby_room_url() == "byond://play.example:1714?gateway_room=1")
	peer["kind"] = "BARRACKS"
	gateway_probe_check("room/no_return_link_without_persistence_gateway", !region_gateway_lobby_room_url())
	peer["kind"] = "GATEWAY"
	shard_group.peers["northamerica"]["state"] = "UP"
	var/panel = shard_group.panel_html()
	gateway_probe_check("panel/no_join", !findtext(panel, "play.example:1714") && findtext(panel, "play.example:1744"))
	var/list/southern_edge = world_links["northamerica"]["south"]
	gateway_probe_check("edges/no_gateway", southern_edge["southamerica"] && !southern_edge["gateway"] && !world_links["gateway"])
	gateway_probe_check("admin_send/refused", findtext(region_admin_send_kind_refusal(peer), "never keeps a character"))
	shard_group.enabled = FALSE

// Bypass only the client seam in the fixture. Custody, verified identity,
// registry membership and queue generation are checked by production code.
/datum/agent_character/gateway_player_probe/handover_owner_current()
	var/mob/living/human/H = body
	return istype(H) && !QDELETED(H) && H.stat != DEAD && H.persistence_owner_ckey == handover_owner

/proc/gateway_probe_binding_travel(datum/transfer_bridge/gateway_probe/bridge, datum/agent_character/gateway_player_probe/C, list/status)
	var/mob/living/human/H = C.body
	var/owner = C.handover_owner
	var/turf/start = get_turf(H)
	H.age = 32
	H.fully_replace_character_name(H.real_name, "Rowan Fixture")
	H.stats["crafting"] = list(160, 160)
	build_research_tree() // The closed fixture omits the normal startup hooks.
	H.known_recipe_nodes = list("basic_tools")
	H.recipe_knowledge_initialized = TRUE
	var/obj/item/weapon/paddle/paddle = new(start)
	H.put_in_l_hand(paddle)
	var/obj/structure/region_gate/gate = new(start)
	gate.destination = "northamerica"
	bridge.peers = list(gate.destination)
	shard_group.peers[gate.destination]["state"] = "UP"
	C.queue = list(list("id" = 1, "request_id" = "fixture", "do" = "wait"))
	var/generation = C.queue_generation
	bridge.escrow_answer = null
	var/refusal = gate.depart(H)
	gateway_probe_check("binding_travel/refused_escrow_keeps_session", bridge.escrow_request?["peer"] == gate.destination && refusal != "departed" && H.loc == start && H.l_hand == paddle && C.handover_current(generation) && C.queue.len == 1)
	bridge.escrow_answer = list("ok" = TRUE, "result" = list("effect_id" = "fixture-departure"))
	var/departure = gate.depart(H)
	var/list/payloads = bridge.escrow_request?["payloads"]
	gateway_probe_check("binding_travel/normal_escrow_removes_source", departure == "departed" && ("fixture-departure" in bridge.applied) && QDELETED(H) && QDELETED(paddle) && !region_home_living_body(owner))
	var/list/receipt = C.queue_results.len == 1 ? C.queue_results[1] : null
	gateway_probe_check("binding_travel/departure_releases_old_grant", !agent_character_for(H) && !C.handover_current(generation) && C.queue_generation > generation && !C.queue.len && receipt?["ok"] == FALSE && receipt?["detail"] == "cancelled: character departed")
	var/list/record = length(payloads) == 1 ? region_travel_decode(payloads[1]) : null
	gateway_probe_check("binding_travel/escrow_contains_exact_player_slot", record?["owner"] == owner && record?["from"] == "gaia" && !("agent_memory_incarnation" in record))

	// Replay the recorded transfer in the destination role on the closed world.
	shard_group.configure(gateway_probe_group("northamerica"))
	status["home"] = "northamerica"
	status["region"] = "northamerica"
	gate.destination = "gaia"
	var/list/entries = list(list("effect_id" = "fixture-arrival", "kind" = "credit", "payloads" = payloads))
	bridge.replay(entries)
	var/mob/living/human/arrived = region_travel_waiting_body(owner)
	var/list/bodies = map_storage.local_character_bodies(owner)
	gateway_probe_check("binding_travel/arrival_waits_for_exact_slot", arrived && arrived != H && arrived.region_arrival_pending && arrived.loc == start && bodies.len == 1 && bodies[1] == arrived && !region_travel_waiting_body(owner_key_for("adafixture", 1)))
	gateway_probe_check("binding_travel/arrival_preserves_name_and_skill", arrived?.real_name == "Rowan Fixture" && arrived.age == 32 && arrived.stats["crafting"][1] == 160)
	gateway_probe_check("binding_travel/arrival_preserves_learned_research", arrived?.knows_recipe_node("basic_tools"))
	gateway_probe_check("binding_travel/arrival_preserves_carried_item", istype(arrived?.l_hand, /obj/item/weapon/paddle))
	bridge.replay(entries)
	gateway_probe_check("binding_travel/replay_keeps_one_arrival", ("fixture-arrival" in bridge.applied) && arrived && region_travel_waiting_body(owner) == arrived && length(map_storage.local_character_bodies(owner)) == 1)
	var/datum/agent_identity/worker = agent_control.agents[C.managed_worker]
	var/list/characters = agent_control.act_character_list(worker, list())
	gateway_probe_check("binding_travel/arrival_does_not_restore_grant", arrived && !agent_character_for(arrived) && !length(characters["characters"]) && !agent_managed_body_local(arrived, owner))

/proc/gateway_probe_player_binding(datum/transfer_bridge/gateway_probe/bridge)
	var/settings = "agent worker fixture_only_unused_value_00000000 characters\nagent other fixture_only_unused_other_00000000 characters\nallow_handover\nplayer_binding worker earth adafixture 2\n"
	fdel("config/agent-control.txt")
	text2file(settings, "config/agent-control.txt")
	agent_control.reload()
	shard_group.configure(gateway_probe_group("gaia"))
	bridge.ledger_base = 0
	var/owner = owner_key_for("adafixture", 2)
	gateway_probe_check("binding/exact_managed_worker", agent_control.managed_worker(owner) == "worker" && !agent_control.managed_worker("adafixture") && agent_control.autospawns["worker"])
	shard_group.group = "secondgroup"
	gateway_probe_check("binding/other_group_waits", !agent_control.managed_worker(owner))
	shard_group.group = "earth"
	var/datum/agent_character/gateway_player_probe/C = new
	C.handover_ckey = "adafixture"
	C.handover_owner = owner
	C.managed_worker = "worker"
	var/requests = bridge.asked.len
	gateway_probe_check("binding/absent_body_is_not_created", !C.refresh_managed_home() && !region_home_living_body(owner) && bridge.asked.len == requests)
	var/mob/living/human/H = new(locate(7, 7, 1))
	H.persistence_owner_ckey = owner
	H.persistence_restored = TRUE
	C.body = H
	var/list/status = list("state" = "CLEAR", "epoch" = "fixture-epoch", "rev" = 1, "group" = "earth", "region" = "gaia", "home" = "gaia", "home_ttl" = 300)
	bridge.custody_answer = list("ok" = TRUE, "result" = status)
	gateway_probe_check("binding/reuses_exact_restored_body_for_consent", C.refresh_managed_home() && C.managed_home_until > world.time && region_home_living_body(owner) == H && !agent_character_for(H))
	var/list/query = bridge.asked[bridge.asked.len]
	gateway_probe_check("binding/custody_is_read_only_for_exact_slot", bridge.asked.len == requests + 1 && query["path"] == "/lobby/account-status" && query["body"]?["ckey"] == owner)
	text2file("adafixture=100000000000000001", "SQL/approved.txt")
	reload_verified_access_list("approved")
	C.handover_discord_link = agent_player_discord_link(owner)
	gateway_probe_check("binding/verified_link_resolves_for_slot", C.handover_discord_link == "100000000000000001")
	agent_characters[H] = C // staged consent, with no equivalent action on a real account
	gateway_probe_check("binding/only_named_worker_can_drive", C.can_drive(agent_control.agents["worker"]) && !C.can_drive(agent_control.agents["other"]))
	persistence_save_in_progress = TRUE
	gateway_probe_check("binding/ordinary_save_preserves_same_live_grant", C.refresh_managed_home() && C.can_drive(agent_control.agents["worker"]))
	persistence_save_in_progress = FALSE
	var/generation = C.queue_generation
	C.managed_home_until = world.time
	gateway_probe_check("binding/expired_grant_releases_body_and_queue", !C.handover_current(generation) && !agent_character_for(H) && C.queue_generation > generation)
	fdel("SQL/approved.txt")
	status["home"] = "northamerica"
	gateway_probe_check("binding/home_elsewhere_waits", !C.refresh_managed_home())
	status["home"] = "gaia"
	status["state"] = "TRAVELLING"
	gateway_probe_check("binding/regional_escrow_waits", !C.refresh_managed_home())
	status["state"] = "CLEAR"
	H.region_arrival_pending = TRUE
	gateway_probe_check("binding/unclaimed_arrival_waits", !C.refresh_managed_home())
	H.region_arrival_pending = FALSE
	status["epoch"] = null
	gateway_probe_check("binding/unestablished_directory_waits", !C.refresh_managed_home())
	status["epoch"] = "fixture-epoch"
	status["home_ttl"] = 0
	gateway_probe_check("binding/stale_directory_waits", !C.refresh_managed_home())
	status["home_ttl"] = 300
	shard_group.configure(gateway_probe_group("northamerica"))
	status["home"] = "northamerica"
	status["region"] = "northamerica"
	gateway_probe_check("binding/new_authoritative_home_can_confirm_same_slot", C.refresh_managed_home() && H.persistence_owner_ckey == owner && !agent_character_for(H))
	var/mob/living/human/duplicate = new(locate(7, 8, 1))
	duplicate.persistence_owner_ckey = owner
	gateway_probe_check("binding/conflicting_bodies_wait", !C.refresh_managed_home())
	duplicate.persistence_owner_ckey = null
	H.set_stat(DEAD)
	gateway_probe_check("binding/death_never_mints_a_replacement", !C.refresh_managed_home() && !region_home_living_body(owner))
	qdel(H)
	// Independent departure case, staged with a fresh fixture-only consent.
	shard_group.configure(gateway_probe_group("gaia"))
	status["home"] = "gaia"
	status["region"] = "gaia"
	text2file("adafixture=100000000000000001", "SQL/approved.txt")
	reload_verified_access_list("approved")
	var/mob/living/human/traveller = new(locate(7, 7, 1))
	traveller.persistence_owner_ckey = owner
	C = new
	C.body = traveller
	C.handover_ckey = "adafixture"
	C.handover_owner = owner
	C.handover_discord_link = agent_player_discord_link(owner)
	C.managed_worker = "worker"
	agent_characters[traveller] = C
	gateway_probe_check("binding_travel/linked_source_can_drive", C.refresh_managed_home() && C.can_drive(agent_control.agents["worker"]))
	gateway_probe_binding_travel(bridge, C, status)
	fdel("SQL/approved.txt")
	text2file("player_binding other earth adafixture 2\n", "config/agent-control.txt")
	agent_control.reload()
	gateway_probe_check("binding/conflicting_workers_wait", !agent_control.managed_worker(owner) && agent_control.autospawns["other"])
	fdel("config/agent-control.txt")
	text2file(settings + "player_binding worker earth adafixture 3\n", "config/agent-control.txt")
	agent_control.reload()
	gateway_probe_check("binding/worker_with_two_slots_waits", !agent_control.managed_worker(owner) && !agent_control.managed_worker(owner_key_for("adafixture", 3)))

/proc/gateway_probe_session_request(action, worker, list/args, token = "fixture_managed_value_0000000000")
	return json_decode(agent_control.handle(list("agent" = worker, "token" = token, "action" = action, "args" = json_encode(args)), "127.0.0.1"))

/proc/gateway_probe_save_memory_observation(path, grant, worker = "managed")
	var/list/observed = gateway_probe_session_request("character_observe", worker, list("character" = grant))
	text2file(json_encode(observed?["result"]), path)
	return observed?["ok"]

/proc/gateway_probe_managed_session(datum/transfer_bridge/gateway_probe/bridge)
	var/settings = "agent managed fixture_managed_value_0000000000 managed_character\nagent other fixture_managed_value_0000000000 managed_character\nagent broad fixture_managed_value_0000000000 managed_character,observe\nmanaged_session managed earth ada 2\nmanaged_session broad earth broad 1\n"
	fdel("config/agent-control.txt")
	text2file(settings, "config/agent-control.txt")
	var/owner = owner_key_for("managed@ada", 2)
	var/list/resume = list("resume" = TRUE)
	shard_group.configure(gateway_probe_group("gateway"))
	bridge.ledger_base = null // the roster route does not need a local world save
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "NO_HOME", "region" = "gaia"))
	var/requests = bridge.asked.len
	var/list/r = gateway_probe_session_request("character_session", "managed", resume)
	var/list/query = bridge.asked[bridge.asked.len]
	gateway_probe_check("session/gateway_routes_exact_reserved_slot", r?["ok"] && r["result"]["state"] == "gateway" && r["result"]["region"] == "gaia" && bridge.asked.len == requests + 1 && query["path"] == "/lobby/home" && query["body"]["ckey"] == owner && !region_home_living_body(owner))
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "TRAVELLING"))
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/gateway_waits_for_travel", r?["result"]?["state"] == "waiting" && !r["result"]["region"] && !region_home_living_body(owner))
	requests = bridge.asked.len
	var/list/unauthorized = gateway_probe_session_request("character_session", "managed", resume, token = "wrong_fixture_value_00000000")
	var/list/wrong = gateway_probe_session_request("character_session", "other", resume)
	var/list/broad = gateway_probe_session_request("character_session", "broad", resume)
	var/list/targeted = gateway_probe_session_request("character_session", "managed", list("owner" = "adafixture"))
	gateway_probe_check("session/only_explicit_scoped_worker_and_enrolled_slot", unauthorized?["error"] == "unauthorized" && wrong?["error"] == "forbidden" && broad?["error"] == "forbidden" && targeted?["error"] == "invalid_args" && bridge.asked.len == requests)
	shard_group.group = "elsewhere"
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/other_world_group_cannot_read_slot", r?["error"] == "forbidden" && bridge.asked.len == requests)

	map = new /obj/map_metadata/gateway_probe/managed
	map.persistence = TRUE
	shard_group.configure(gateway_probe_group("gaia"))
	bridge.ledger_base = 0
	persistence_player_restore_ready = TRUE
	var/list/status = list("state" = "CLEAR", "epoch" = "fixture-epoch", "rev" = 1, "group" = "earth", "region" = "gaia", "home" = "gaia", "home_ttl" = 300)
	bridge.custody_answer = list("ok" = TRUE, "result" = status)
	r = gateway_probe_session_request("character_session", "managed", resume)
	var/list/spawned = gateway_probe_session_request("character_spawn", "managed", list("target" = "turf:12,12,1"))
	gateway_probe_check("session/empty_slot_waits_for_ordinary_creation", r?["result"]?["reason"] == "ordinary_creation_required" && spawned?["error"] == "forbidden" && !region_home_living_body(owner))
	var/turf/site = locate(12, 12, 1)
	site = site.ChangeTurf(/turf/floor/dirt)
	// Fixture-only body, registered through the normal persistence load hook.
	var/mob/living/human/H = new(site)
	H.persistence_owner_ckey = owner
	H.persistence_restored = TRUE
	map_storage.register_restored_player(H)
	var/mob/living/human/sibling = new(locate(15, 15, 1))
	sibling.persistence_owner_ckey = "managed@ada"
	status["home_ttl"] = 0
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/stale_custody_cannot_attach", r?["result"]?["reason"] == "custody_unconfirmed" && !agent_character_for(H))
	status["home_ttl"] = 300
	status["home"] = "northamerica"
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/fresh_foreign_home_routes_without_attaching", r?["result"]?["state"] == "route" && r["result"]["region"] == "northamerica" && !agent_character_for(H))
	status["home"] = "gaia"
	var/list/read = gateway_probe_session_request("character_session", "managed", list())
	gateway_probe_check("session/status_does_not_attach", read?["result"]?["state"] == "ready" && !agent_character_for(H))
	r = gateway_probe_session_request("character_session", "managed", resume)
	var/grant = r?["result"]?["character"]
	var/datum/agent_character/C = agent_character_for(H)
	gateway_probe_check("session/restored_exact_slot_resumes_without_client", grant && C?.session_owner == owner && C.body == H && !H.client && !H.key && !agent_character_for(sibling) && !H.recipe_knowledge_exempt() && !persistence_restored_bodies[owner])
	var/wire = H.region_travel_payload(list())
	var/list/record = region_travel_decode(wire)
	gateway_probe_check("session/ordinary_travel_record_carries_owner_without_grant", record?["owner"] == owner && grant && !findtext(wire, grant))
	var/list/rows = gateway_probe_session_request("character_list", "managed", list())
	var/list/listed = rows?["result"]?["characters"]
	var/list/row = listed?.len == 1 ? listed[1] : null
	var/list/faced = gateway_probe_session_request("character_act", "managed", list("character" = grant, "do" = "face", "dir" = "east"))
	var/list/physical = gateway_probe_session_request("character_act", "managed", list("character" = agent_ref(H), "do" = "face", "dir" = "west"))
	gateway_probe_check("session/normal_actions_use_only_managed_grant", row?["ref"] == grant && row?["kind"] == "managed" && faced?["ok"] && H.dir == EAST && physical?["error"] == "forbidden")
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/renewal_keeps_same_grant_and_body", r?["result"]?["character"] == grant && agent_character_for(H) == C && length(map_storage.local_character_bodies(owner)) == 1)
	var/generation = C.queue_generation
	C.queue = list(list("id" = 1, "request_id" = "fixture", "do" = "wait"))
	status["state"] = "TRAVELLING"
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/custody_loss_releases_queued_authority", r?["result"]?["reason"] == "custody_unconfirmed" && !agent_character_for(H) && C.queue_generation > generation && !C.queue.len && C.queue_results.len == 1 && !C.queue_results[1]["ok"])
	status["state"] = "CLEAR"
	H.region_arrival_pending = TRUE
	r = gateway_probe_session_request("character_session", "managed", list())
	gateway_probe_check("session/arrival_status_does_not_consume_claim", r?["result"]?["state"] == "ready" && H.region_arrival_pending && !agent_character_for(H))
	H.region_arrival_pending = FALSE
	r = gateway_probe_session_request("character_session", "managed", resume)
	var/new_grant = r?["result"]?["character"]
	var/list/stale = gateway_probe_session_request("character_act", "managed", list("character" = grant, "do" = "face", "dir" = "west"))
	gateway_probe_check("session/reacquisition_fences_old_grant", new_grant && new_grant != grant && stale?["error"] == "forbidden" && H.dir == EAST && length(map_storage.local_character_bodies(owner)) == 1)
	sibling.persistence_owner_ckey = owner
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/conflicting_body_ends_current_grant", r?["result"]?["reason"] == "character_recovery" && !agent_character_for(H) && !agent_character_for(sibling))
	sibling.persistence_owner_ckey = "managed@ada"
	r = gateway_probe_session_request("character_session", "managed", resume)
	new_grant = r?["result"]?["character"]
	r = gateway_probe_session_request("character_release", "managed", list("character" = new_grant, "delete" = TRUE))
	gateway_probe_check("session/release_cannot_delete_durable_body", r?["result"]?["released"] && !r["result"]["deleted"] && !agent_character_for(H) && !QDELETED(H))
	r = gateway_probe_session_request("character_session", "managed", resume)
	C = agent_character_for(H)
	if (C)
		C.managed_home_until = world.time
		C.expire_managed_session()
	gateway_probe_check("session/expiry_releases_control_without_touching_body", C && !agent_character_for(H) && region_home_living_body(owner) == H)
	H.set_stat(DEAD)
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("session/death_waits_for_normal_reentry", r?["result"]?["reason"] == "ordinary_reentry_required" && !agent_character_for(H) && !region_home_living_body(owner) && length(map_storage.local_character_bodies(owner)) == 1)
	text2file("managed_session other earth ada 2\n", "config/agent-control.txt")
	r = gateway_probe_session_request("character_session", "managed", resume)
	wrong = gateway_probe_session_request("character_session", "other", resume)
	gateway_probe_check("session/duplicate_enrollment_fails_closed", r?["error"] == "forbidden" && wrong?["error"] == "forbidden")

/proc/gateway_probe_first_join_engine()
	makeDatumRefLists()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	ticker = new /datum/controller/gameticker
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	processes.job_data = new
	processes.garbage = new
	processes.garbage.setup()
	global.game_id = "managed-first-join-fixture"
	time_of_day = "Morning"
	times_of_day = list("Morning")
	game_hour = 9
	season = "SPRING"
	GLOB.enter_allowed = TRUE
	build_research_tree()

/proc/gateway_probe_first_join_land(datum/transfer_bridge/gateway_probe/bridge)
	shard_group.configure(gateway_probe_group("gaia"))
	bridge.ledger_base = 0
	world.maxz = 2
	for (var/turf/T in block(locate(1, 1, 2), locate(world.maxx, world.maxy, 2)))
		T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	var/obj/map_metadata/nomads/land = new /obj/map_metadata/nomads/gaia(locate(1, 1, 1))
	land.new_player_start_z = 2 // the fixture's ground is its second level
	map = land
	map.persistence = TRUE
	job_master = new /datum/controller/occupations
	var/datum/job/civilian/civnomad/job = new
	job.total_positions = 10
	job_master.occupations = list(job)
	persistence_player_restore_ready = TRUE
	return job

/proc/gateway_probe_first_join_reload(datum/transfer_bridge/gateway_probe/bridge)
	var/datum/persistence_world_operation/operation = begin_persistence_operation(map_storage, "load")
	if (!operation || !map_storage.validate_world_save())
		return FALSE
	map_storage.suspend_durable_world()
	map_storage.ClearMap()
	if (!map_storage.run_world_operation("load", operation) || !map_storage.load_map_metadata())
		return FALSE
	map_storage.restore_durable_world()
	if (!operation.finish(TRUE) || !map_storage.finish_player_restoration())
		return FALSE
	for (var/attempt in 1 to 20)
		if (bridge.ready())
			break
		sleep(2)
	return TRUE

/proc/gateway_probe_first_join(datum/transfer_bridge/gateway_probe/bridge)
	gateway_probe_first_join_engine()
	var/settings = "agent managed fixture_managed_value_0000000000 managed_character\nmanaged_session managed earth firstada 2\n"
	text2file(settings, "config/agent-control.txt")
	var/owner = owner_key_for("managed@firstada", 2)
	var/list/choices = list("name" = "Ada Fixture", "gender" = FEMALE, "age" = 31, "blood" = "O+")
	var/list/setup = list("setup" = choices)
	var/list/resume = list("resume" = TRUE)
	shard_group.configure(gateway_probe_group("gateway"))
	var/list/r = gateway_probe_session_request("character_join", "managed", list("setup" = list("name" = "123")))
	gateway_probe_check("first_join/gateway_checks_ordinary_name", r?["error"] == "invalid_setup" && !bridge.asked.len)
	bridge.next_answer = list("ok" = TRUE, "result" = list("state" = "NO_HOME", "region" = "gaia"))
	r = gateway_probe_session_request("character_join", "managed", setup)
	var/list/asked = bridge.asked.len ? bridge.asked[bridge.asked.len] : null
	gateway_probe_check("first_join/gateway_routes_without_claiming", r?["result"]?["region"] == "gaia" && asked?["path"] == "/lobby/home" && asked["body"]["ckey"] == owner && !region_home_living_body(owner))
	if (!r?["ok"])
		world.log << "First Join Gateway fixture response: [json_encode(r)]"
	var/datum/job/job = gateway_probe_first_join_land(bridge)
	var/list/status = list("state" = "CLEAR", "epoch" = "fixture-birth-epoch", "rev" = 1, "group" = "earth", "region" = "gaia", "home" = null, "home_ttl" = 300)
	bridge.custody_answer = list("ok" = TRUE, "result" = status)
	bridge.next_answer = gateway_probe_answer("PENDING", null)
	ticker.players_can_join = FALSE
	var/requests = bridge.asked.len
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("first_join/normal_join_lock_precedes_claim", r?["result"]?["reason"] == "ordinary_join_unavailable" && bridge.asked.len == requests && !region_home_living_body(owner))
	ticker.players_can_join = TRUE
	status["home_ttl"] = 0
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("first_join/stale_directory_precedes_claim", r?["result"]?["reason"] == "custody_unconfirmed" && bridge.asked.len == requests + 1 && !region_home_living_body(owner))
	status["home_ttl"] = 300
	r = gateway_probe_session_request("character_join", "managed", setup)
	asked = bridge.asked.len ? bridge.asked[bridge.asked.len] : null
	gateway_probe_check("first_join/enrolled_slot_uses_ordinary_home_claim", r?["result"]?["reason"] == "home_claim_pending" && asked?["path"] == "/account" && asked["body"]["op"] == "claim" && asked["body"]["ckey"] == owner && !("body" in asked["body"]) && !region_home_living_body(owner))
	status["state"] = "PENDING"
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("first_join/pending_claim_cannot_spawn", r?["result"]?["reason"] == "home_claim_pending" && !region_home_living_body(owner))
	status["state"] = "CLEAR"
	status["home"] = "gaia"
	status["rev"] = 2
	r = gateway_probe_session_request("character_join", "managed", setup)
	if (r?["result"]?["state"] != "created")
		world.log << "First Join destination fixture response: [json_encode(r)]"
	sleep(8) // let the normal birthplace and body initialization finish
	var/mob/living/human/H = region_home_living_body(owner)
	var/obj/map_metadata/nomads/land = map
	gateway_probe_check("first_join/ordinary_nomad_is_constructed_at_safe_start", r?["result"]?["state"] == "created" && H && H.z == land.new_player_start_z && H.original_job == job && H.mind?.assigned_job == job && job.current_positions == 1 && !H.client && !H.key && !agent_character_for(H))
	gateway_probe_check("first_join/ordinary_choices_and_research_apply", H?.real_name == "Ada Fixture" && H.gender == FEMALE && H.age == 31 && H.b_type == "O+" && H.recipe_knowledge_initialized && !H.recipe_knowledge_exempt())
	r = gateway_probe_session_request("character_join", "managed", setup)
	gateway_probe_check("first_join/repeat_joins_leave_exactly_one_body", r?["result"]?["state"] == "waiting" && region_home_living_body(owner) == H && length(map_storage.local_character_bodies(owner)) == 1 && !region_home_living_body("managed@firstada"))
	var/list/active = gateway_probe_session_request("character_session", "managed", resume)
	var/grant = active?["result"]?["character"]
	gateway_probe_check("first_join/ordinary_session_resumes_the_new_body", grant && agent_character_for(H)?.session_owner == owner)
	gateway_probe_save_memory_observation("first-life-observation.json", grant)
	var/saved = map_storage.Save_World()
	if (!saved)
		world.log << "First Join disk save did not finish: [map_storage.last_error]"
	gateway_probe_check("first_join/real_disk_save", saved && fexists("map_saves/save_complete.txt"))
	var/restored = saved && gateway_probe_first_join_reload(bridge)
	var/mob/living/human/reloaded = restored ? region_home_living_body(owner) : null
	if (!restored)
		world.log << "First Join disk reload did not finish: [map_storage.last_error]"
	gateway_probe_check("first_join/real_disk_reload_preserves_slot", restored && reloaded && reloaded != H && reloaded.real_name == "Ada Fixture" && reloaded.gender == FEMALE && reloaded.age == 31 && length(map_storage.local_character_bodies(owner)) == 1)
	status["state"] = "TRAVELLING"
	r = gateway_probe_session_request("character_session", "managed", resume)
	if (r?["result"]?["reason"] != "custody_unconfirmed")
		world.log << "First Join reload held-custody response: [json_encode(r)]"
	gateway_probe_check("first_join/reloaded_body_waits_for_custody", reloaded && r?["result"]?["reason"] == "custody_unconfirmed" && !agent_character_for(reloaded))
	status["state"] = "CLEAR"
	r = gateway_probe_session_request("character_session", "managed", resume)
	if (r?["result"]?["state"] != "active")
		world.log << "First Join reload resume response: [json_encode(r)]"
	var/new_grant = r?["result"]?["character"]
	gateway_probe_check("first_join/reloaded_body_uses_fresh_session", reloaded && new_grant && new_grant != grant && agent_character_for(reloaded)?.session_owner == owner)
	qdel(reloaded)
	r = gateway_probe_session_request("character_join", "managed", setup)
	if (r?["result"]?["reason"] != "existing_slot_requires_continue")
		world.log << "First Join reload replay response: [json_encode(r)]"
	gateway_probe_check("first_join/homed_empty_slot_cannot_repeat_creation", r?["result"]?["reason"] == "existing_slot_requires_continue" && !region_home_living_body(owner))

/proc/gateway_probe_first_join_cold(datum/transfer_bridge/gateway_probe/first_join/bridge)
	gateway_probe_first_join_engine()
	gateway_probe_first_join_land(bridge)
	var/owner = owner_key_for("managed@firstada", 2)
	var/list/status = list("state" = "TRAVELLING", "epoch" = "fixture-birth-epoch", "rev" = 2, "group" = "earth", "region" = "gaia", "home" = "gaia", "home_ttl" = 300)
	bridge.custody_answer = list("ok" = TRUE, "result" = status)
	gateway_probe_check("cold_join/starts_without_body_or_join_authority", !region_home_living_body(owner) && !agent_control.managed_first_joins.len && !agent_characters.len)
	var/restored = gateway_probe_first_join_reload(bridge)
	var/mob/living/human/H = region_home_living_body(owner)
	gateway_probe_check("cold_join/ordinary_disk_import_preserves_first_slot", restored && H && H.real_name == "Ada Fixture" && H.original_job_title == "Nomad" && H.b_type == "O+" && H.age == 31 && !H.client && !agent_character_for(H))
	var/list/resume = list("resume" = TRUE)
	var/list/r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("cold_join/holds_until_custody_is_clear", r?["result"]?["reason"] == "custody_unconfirmed" && !agent_character_for(H))
	status["state"] = "CLEAR"
	r = gateway_probe_session_request("character_session", "managed", resume)
	gateway_probe_check("cold_join/resumes_imported_body_in_new_process", r?["result"]?["state"] == "active" && H && agent_character_for(H)?.session_owner == owner)
	gateway_probe_save_memory_observation("restored-life-observation.json", r?["result"]?["character"])
	r = gateway_probe_session_request("character_join", "managed", list("setup" = list("name" = "Second Fixture")))
	gateway_probe_check("cold_join/replay_cannot_replace_imported_body", r?["result"]?["state"] == "waiting" && H == region_home_living_body(owner) && length(map_storage.local_character_bodies(owner)) == 1)
	gateway_probe_memory_enrollments(H, resume, bridge)

// Exercise replacement enrollment and a different slot on the real handler.
// Even a copied life token on a different saved slot must not alias memory.
/proc/gateway_probe_memory_enrollments(mob/living/human/H, list/resume, datum/transfer_bridge/gateway_probe/bridge)
	var/old_grant = agent_character_for(H)?.session_ref
	var/settings = "agent managed fixture_managed_value_0000000000 managed_character\nagent replacement fixture_managed_value_0000000000 managed_character\n"
	fdel("config/agent-control.txt")
	text2file("[settings]managed_session replacement earth firstada 2\n", "config/agent-control.txt")
	var/list/denied = gateway_probe_session_request("character_observe", "managed", list("character" = old_grant))
	var/list/r = gateway_probe_session_request("character_session", "replacement", resume)
	var/worker_result = gateway_probe_save_memory_observation("replacement-worker-observation.json", r?["result"]?["character"], "replacement")
	gateway_probe_check("cold_join/replacement_worker_cannot_use_previous_grant", denied?["error"] == "forbidden" && worker_result)

	var/mob/living/human/sibling = new(locate(10, 10, 2))
	sibling.persistence_owner_ckey = owner_key_for("managed@firstada", 3)
	sibling.agent_memory_incarnation = H.agent_memory_incarnation
	fdel("config/agent-control.txt")
	text2file("[settings]managed_session managed earth firstada 3\n", "config/agent-control.txt")
	r = gateway_probe_session_request("character_session", "managed", resume)
	var/slot_result = gateway_probe_save_memory_observation("sibling-slot-observation.json", r?["result"]?["character"])
	gateway_probe_check("cold_join/another_slot_controls_only_its_body", slot_result && agent_character_for(sibling)?.session_owner == sibling.persistence_owner_ckey && !agent_character_for(H))

	var/list/group = json_decode(gateway_probe_group("gaia"))
	group["group"] = "another-world"
	shard_group.configure(json_encode(group))
	bridge.custody_answer["result"]["group"] = "another-world"
	denied = gateway_probe_session_request("character_session", "managed", resume)
	fdel("config/agent-control.txt")
	text2file("[settings]managed_session managed another-world firstada 2\n", "config/agent-control.txt")
	r = gateway_probe_session_request("character_session", "managed", resume)
	var/realm_result = gateway_probe_save_memory_observation("another-realm-observation.json", r?["result"]?["character"])
	gateway_probe_check("cold_join/another_realm_requires_its_own_enrollment", denied?["error"] == "forbidden" && realm_result && agent_character_for(H)?.session_owner == H.persistence_owner_ckey && !agent_character_for(sibling))

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	var/mode = world.params["managed_first_join"]
	var/route_region = world.params["managed_travel"]
	var/sea_region = world.params["managed_sea"]
	var/away_region = world.params["managed_away_reentry"]
	if (world.params["managed_away_cold"])
		gateway_probe_away_cold()
	else if (world.params["managed_bedless_cold"])
		gateway_probe_bedless_return_phase(world.params["managed_bedless_cold"])
	else if (sea_region)
		gateway_probe_managed_sea(sea_region)
	else if (away_region)
		gateway_probe_managed_travel(away_region, TRUE)
	else if (route_region)
		gateway_probe_managed_travel(route_region)
	else if (mode in list("1", "cold", "death", "reentry", "source-unsaved", "source-commit", "source-dead", "source-revived", "source-other-land", "source-revived-during-lookup", "source-retired"))
		var/datum/transfer_bridge/gateway_probe/first_join/bridge = new
		transfer_bridge = bridge
		if (mode == "cold")
			gateway_probe_first_join_cold(bridge)
		else if (mode == "death")
			gateway_probe_managed_death(bridge)
		else if (mode == "reentry")
			gateway_probe_managed_reentry(bridge)
		else if (copytext(mode, 1, 8) == "source-")
			gateway_probe_managed_source_death(bridge, mode)
		else
			gateway_probe_first_join(bridge)
	else
		gateway_probe_run()
		var/datum/transfer_bridge/gateway_probe/bridge = transfer_bridge
		gateway_probe_autospawn(bridge)
		gateway_probe_player_binding(bridge)
		gateway_probe_managed_session(bridge)
	var/cold_result = mode == "cold" || mode == "reentry"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "check_count" = gateway_probe_checks.len, "failed_labels" = gateway_probe_failed, "runtime_error" = gateway_probe_runtime_error, "checks" = gateway_probe_checks)), cold_result ? "result-cold.json" : "result.json")
	world.log << "COMPLETE gateway region fixture"
	del(world)
