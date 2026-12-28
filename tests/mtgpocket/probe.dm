// Two people without a client (as from the Discord page) play at one card table against a running mtgpocket server.
// native_probe.py builds and runs this.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

/obj/map_metadata/mtg_probe/New()
	return

var/list/mtg_probe_failures = list()
var/mtg_probe_checks = 0

/world/Error(exception/e)
	mtg_probe_failures += "[e] [e.file]:[e.line]"

/proc/mtg_probe_check(accepted, label)
	mtg_probe_checks++
	world.log << "[accepted ? "PASS" : "FAIL"]: [label]"
	if (!accepted)
		mtg_probe_failures += label

/// Someone playing from Discord, whose window data is kept here in place of a page.
/datum/agent_character/discord/mtg_probe
	var/list/shown = list()

/datum/agent_character/discord/mtg_probe/New(mob/living/human/H, id)
	body = H
	discord = id
	agent_characters[H] = src

/datum/agent_character/discord/mtg_probe/still_playing()
	return TRUE

/datum/agent_character/discord/mtg_probe/page_data(window, json)
	var/list/told = json_decode(json)
	shown = told["data"]

/datum/agent_character/discord/mtg_probe/proc/game()
	return shown["view"] || list()

/datum/agent_character/discord/mtg_probe/proc/pocket()
	return shown["pocket"] || list()

/// Presses a button of the open window, as the page does.
/datum/agent_character/discord/mtg_probe/proc/press_button(obj/structure/mtg_table/table, type, list/params)
	for (var/datum/nanoui/tgui/ui in table.open_windows())
		if (ui.user != body)
			continue
		usr = body
		var/list/sent = list("window_id" = ui.window_id, "generation" = "[ui.render_generation]", "type" = type)
		if (params)
			sent["payload"] = json_encode(params)
		ui.Topic(list2params(sent), sent)
		return TRUE
	return FALSE

/datum/agent_character/discord/mtg_probe/proc/play(obj/structure/mtg_table/table, list/command)
	command["expectedSeq"] = game()["seq"]
	return press_button(table, "act/command", list("payload" = json_encode(command)))

/// Takes the plainest answer to whatever is asked. Returns FALSE when nothing is.
/datum/agent_character/discord/mtg_probe/proc/play_on(obj/structure/mtg_table/table)
	var/list/view = game()
	var/list/prompt = view["prompt"]
	if (view["stage"] == "over" || !prompt || prompt["kind"] == "wait")
		return FALSE
	var/list/values = list()
	switch (prompt["kind"])
		if ("priority")
			var/list/legal = view["legalActions"]
			var/list/plays = legal["plays"]
			if (length(plays))
				return play(table, list("type" = "play", "cardId" = plays[1]["id"], "how" = plays[1]["how"]))
			return play(table, list("type" = "pass"))
		if ("attack")
			return play(table, list("type" = "declare_attackers", "attackerIds" = list(), "targets" = list()))
		if ("block")
			return play(table, list("type" = "declare_blockers", "blocks" = list()))
		if ("mulligan")
			values += "#keep"
		else
			for (var/list/option in prompt["options"])
				if (values.len < max(1, prompt["min"]))
					values += option["value"]
			if (!values.len)
				for (var/list/button in prompt["buttons"])
					values = list(button["value"])
	return play(table, list("type" = "answer", "promptId" = prompt["id"], "values" = values))

/proc/mtg_probe_person(name, id, x)
	var/mob/living/human/H = new(locate(x, 5, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	return new /datum/agent_character/discord/mtg_probe(H, id)

/// Waits up to five seconds for view_stage to show in this window.
/proc/mtg_probe_wait_stage(datum/agent_character/discord/mtg_probe/who, view_stage)
	for (var/i in 1 to 50)
		if (who.game()["stage"] == view_stage)
			return TRUE
		sleep (1)
	return FALSE

/proc/mtg_probe_open(datum/agent_character/discord/mtg_probe/who, obj/structure/mtg_table/table)
	table.attack_hand(who.body)
	sleep (10)
	who.press_button(table, "ready")
	who.press_button(table, "ack")

/proc/mtg_probe_run()
	map = new /obj/map_metadata/mtg_probe
	makeDatumRefLists()
	GLOB.nanomanager = new
	start_timers()
	var/obj/structure/mtg_table/table = new(locate(5, 5, 1))
	var/datum/agent_character/discord/mtg_probe/ada = mtg_probe_person("Ada", "100000000000000011", 4)
	var/datum/agent_character/discord/mtg_probe/bram = mtg_probe_person("Bram", "100000000000000012", 6)
	var/bram_id = mtgpocket_player_id(bram.body)

	mtg_probe_open(ada, table)
	mtg_probe_open(bram, table)
	mtg_probe_check(islist(ada.shown["tables"]) && !ada.shown["offline"], "the window opens with the list of tables: [json_encode(ada.shown)]")

	ada.press_button(table, "act/create_match", list("value" = "table"))
	mtg_probe_check(ada.game()["stage"] == "waiting", "an opened table waits for a second player: [ada.shown["statusMessage"]]")
	mtg_probe_check(!length(bram.game()), "one player's game does not take over another's window")
	bram.press_button(table, "act/refresh", list())
	var/open_table = null
	for (var/list/listed in bram.shown["tables"])
		if (listed["joinable"] && listed["matchId"] == ada.game()["matchId"])
			open_table = listed["matchId"]
	mtg_probe_check(open_table, "the other player finds that table in the list")
	bram.press_button(table, "act/join_match", list("value" = open_table))
	mtg_probe_check(bram.game()["stage"] == "mulligan" && bram.game()["viewerSeat"] == 1, "joining takes the second seat: [bram.shown["statusMessage"]]")
	mtg_probe_check(mtg_probe_wait_stage(ada, "mulligan"), "the first player's window learns that the game began")
	for (var/list/player in ada.game()["players"])
		mtg_probe_check(length(player["hand"]) == (player["seat"] == 0 ? 7 : 0), "[player["name"]]'s hand is shown to its owner only")

	ada.play(table, list("type" = "play", "cardId" = 1, "how" = ""))
	mtg_probe_check(length(ada.shown["statusMessage"]) && !ada.shown["offline"], "a refused move is explained and does not close the table: [ada.shown["statusMessage"]]")
	ada.play_on(table)
	mtg_probe_check(!ada.shown["statusMessage"], "keeping the hand is taken: [ada.shown["statusMessage"]]")
	sleep (10) // until the other window has seen it, or the move would be refused as out of date
	bram.play_on(table)
	mtg_probe_check(mtg_probe_wait_stage(bram, "playing") && mtg_probe_wait_stage(ada, "playing"), "the game starts for both")
	var/moves = 0
	for (var/i in 1 to 120)
		if (ada.game()["turn"] >= 4)
			break
		if (ada.play_on(table) || bram.play_on(table))
			moves++
		sleep (1)
	mtg_probe_check(ada.game()["turn"] >= 4, "two players play on in one world: turn [ada.game()["turn"]] after [moves] moves, [ada.shown["statusMessage"]] [bram.shown["statusMessage"]]")

	// A move made outside this world, from the browser page, reaches the window as well.
	var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()
	bridge.send_command(open_table, bram_id, "{\"type\":\"concede\"}")
	mtg_probe_check(mtg_probe_wait_stage(ada, "over") && ada.game()["winner"] == 0, "a game given up elsewhere ends here too")
	ada.press_button(table, "act/leave", list())
	mtg_probe_check(!length(ada.game()) && islist(ada.shown["tables"]), "leaving shows the tables again")

	ada.press_button(table, "act/create_match", list("value" = "practice"))
	moves = 0
	while (ada.game()["stage"] != "over" && moves < 400 && ada.play_on(table))
		moves++
	mtg_probe_check(ada.game()["stage"] == "over", "a practice game is played to its end: turn [ada.game()["turn"]] after [moves] moves, [ada.shown["statusMessage"]]")

	// Between games: a starter deck, a pack, and a solo battle played with that deck.
	ada.press_button(table, "act/leave", list())
	mtg_probe_check(length(ada.pocket()["home"]), "the window has the player's packs, decks and battles: [ada.shown["statusMessage"]]")
	ada.press_button(table, "act/pocket", list("payload" = json_encode(list("do" = "starter", "starter" = "raid"))))
	mtg_probe_check(ada.pocket()["home"]?["starter"] == "raid", "a starter deck is taken: [ada.shown["statusMessage"]]")
	var/answered = ada.pocket()["nr"]
	ada.press_button(table, "act/pocket", list("payload" = json_encode(list("do" = "open_pack", "with" = "won"))))
	mtg_probe_check(length(ada.pocket()["pack"]?["cards"]) && ada.pocket()["nr"] > answered, "a pack is opened: [ada.shown["statusMessage"]]")
	ada.press_button(table, "act/pocket", list("payload" = json_encode(list("do" = "starter", "starter" = "skies"))))
	mtg_probe_check(length(ada.shown["statusMessage"]) && ada.pocket()["home"], "a second starter deck is refused in words: [ada.shown["statusMessage"]]")
	ada.press_button(table, "act/pocket", list("payload" = json_encode(list("do" = "use_lands", "lands" = "foundations", "land" = "Island"))))
	mtg_probe_check(length(ada.pocket()["looks"]?["looks"]) > 2 && ada.pocket()["looks"]?["lands"]?["Island"] == "foundations", "the card backs and lands are shown, and one is chosen: [ada.shown["statusMessage"]]")
	ada.press_button(table, "act/pocket", list("payload" = json_encode(list("do" = "use_back", "back" = "god"))))
	mtg_probe_check(length(ada.shown["statusMessage"]) && ada.pocket()["home"]?["back"] == "0aeebaf5-8c7d-4636-9e82-8c27447861f7", "a card back that is not unlocked is refused in words: [ada.shown["statusMessage"]]")
	mtg_probe_check(!length(bram.pocket()["home"]?["starter"]), "another player's cards stay their own")
	var/list/home = ada.pocket()["home"]
	var/games_before = home["wins"] + home["losses"] + home["draws"]
	ada.press_button(table, "act/create_match", list("value" = "battle:goblins"))
	mtg_probe_check(ada.game()["battle"]?["id"] == "goblins", "a solo battle starts: [ada.shown["statusMessage"]]")
	moves = 0
	while (ada.game()["stage"] != "over" && moves < 400 && ada.play_on(table))
		moves++
	mtg_probe_check(ada.game()["stage"] == "over" && islist(ada.game()["result"]), "the battle ends and says what it paid: [json_encode(ada.game()["result"])]")
	ada.press_button(table, "act/leave", list())
	home = ada.pocket()["home"]
	mtg_probe_check(home && home["wins"] + home["losses"] + home["draws"] == games_before + 1, "the battle is written down")

/world/New()
	..()
	spawn (5)
		try
			mtg_probe_run()
		catch (var/exception/e)
			mtg_probe_failures += "[e] [e.file]:[e.line]"
		text2file(json_encode(list("checks" = mtg_probe_checks, "failures" = mtg_probe_failures.len, "failed" = mtg_probe_failures)), "result.json")
		shutdown()
