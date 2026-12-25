// Playing a character from the page inside Discord (tools/discord_activity; docs/agent-control.md,
// "Discord Activity"). A player starts it for one of their own characters that nobody is playing in
// the game. Their clicks, steps, words and menu choices then go through the same procs their own
// game client would reach, so range, cooldowns and every other rule stay the game's. The page is
// shown what that client would have shown: the HUD, the chat, questions and windows
// (agent_discord_watch.dm sends them). It ends when they stop, close the page, die or join the
// game; the character is then an ordinary one whose player logged off.

#define DISCORD_PLAY_GONE 300 // deciseconds the page may be silent before the play ends
#define DISCORD_PLAY_CHECK 50
#define DISCORD_PLAY_HOLD 12 // how long one report of a held direction lasts
#define DISCORD_PLAY_ANSWER 1200 // how long the game waits for an answer
#define DISCORD_PLAY_INPUTS 12 // in one request
#define DISCORD_PLAY_LINES 120 // chat lines kept for a page that opens again
#define DISCORD_PLAY_LINE 6000
#define DISCORD_PLAY_WINDOWS 6
#define DISCORD_PLAY_HTML 1000000
#define DISCORD_PLAY_MENU 40 // things in one right-click menu
#define DISCORD_PLAY_HUD "ConsoleStyle"

/datum/agent_character/discord
	var/discord // the player's Discord user id
	var/owner // the character's durable slot
	var/device // the page's device id (agent_discord_entry.dm)
	var/tmp/next_recheck = 0
	var/datum/preferences/setup_choices // what a character born from the page was made with (agent_discord_lobby.dm)
	var/datum/agent_identity/hands // acts with no rights and writes no log for each step
	var/tmp/page_seen = 0
	var/walk_dir = 0
	var/walk_until = 0
	var/walking = FALSE
	var/waking_until = 0
	var/busy = FALSE // the player did something since the last frame
	var/serial = 0 // counts everything the page is told
	var/list/lines = list() // list(serial, html)
	var/list/asks = list() // "serial" -> what is asked
	var/list/answers = list() // "serial" -> the answer, while its asker waits
	var/list/pages = list() // window -> list(serial, title, width, height, html, modern, latest data, its serial, owner ref)
	var/list/pictures = list() // file name a window uses -> list(serial, icon file, state)
	var/tmp/list/saved_keybindings // cached hotkeymode overrides from saved preferences

/// Returns the play session of M when a player drives it from Discord, or null.
/proc/discord_play_session(mob/M)
	RETURN_TYPE(/datum/agent_character/discord)
	if (!agent_characters.len || !M || M.client)
		return null
	var/datum/agent_character/discord/play = agent_characters[M]
	return istype(play) ? play : null

/// How many people play a character here from Discord. The world saves, sleeps and updates as if they were connected.
/proc/discord_players()
	. = 0
	for (var/mob/M in agent_characters)
		if (discord_play_session(M))
			.++

/// Shows the people playing from Discord what every client in the game is told.
/proc/discord_players_hear(message)
	for (var/mob/M in agent_characters)
		var/datum/agent_character/discord/play = discord_play_session(M)
		play?.capture(message)

/// Returns TRUE when a person is looking at M's windows: in the game or on the page inside Discord.
/proc/window_viewer(mob/M)
	return M && (M.client || discord_play_session(M)) ? TRUE : FALSE

/datum/agent_character/discord/can_drive(datum/agent_identity/A)
	return A == hands && still_playing()

/datum/agent_character/discord/handover_current(generation, force = FALSE)
	return still_playing()

/// Returns TRUE while the player still drives this character, and ends the play when they can't.
/datum/agent_character/discord/proc/still_playing()
	if (!still_registered())
		return FALSE
	if (QDELETED(body) || body.stat == DEAD)
		finish("Your character has died.")
	else if (body.client)
		finish("You joined the game with this character.")
	else if (!agent_control.discord_play_owned(discord, body, owner) && !linking())
		finish("This character is no longer yours to play here.")
	else if (page_away())
		finish("You were away for a while.")
	else
		return TRUE
	return FALSE

/// Whether a BYOND account was linked while they play, and the character has no slot of it yet (discord_adoption.dm).
/datum/agent_character/discord/proc/linking()
	var/mob/living/human/H = body
	return owner == "d:[discord]" && ishuman(H) && H.persistence_owner_ckey == owner && !discord_character_settled(owner)

/// Whether the page has been silent for too long.
/datum/agent_character/discord/proc/page_away()
	return world.time - page_seen > DISCORD_PLAY_GONE

/datum/agent_character/discord/proc/watch_page()
	if (!still_playing())
		return
	if (world.time > next_recheck)
		recheck_entry()
	addtimer(CALLBACK(src, PROC_REF(watch_page)), DISCORD_PLAY_CHECK)

/// Lets go of the character. Whatever the game was still asking is left unanswered.
/datum/agent_character/discord/proc/finish(reason)
	if (!still_registered())
		return
	walk_dir = 0
	var/mob/living/human/H = body
	if (!QDELETED(H))
		if (!H.client)
			GLOB.nanomanager.user_logout(H)
		if (ishuman(H))
			if (!H.client)
				H.s_active?.close(H)
				H.click_route_cancel()
				H.destroy_HUD()
			H.note_played_now()
	agent_characters -= body
	asks.Cut()
	pages.Cut()
	var/datum/agent_discord_watch/W = agent_control.discord_watches?[discord]
	W?.ended = reason
	game_log("AGENT", "[discord] stopped playing [body] from Discord: [reason]")

// --- What the page is told -----------------------------------------------------

/datum/agent_character/discord/capture(message)
	..()
	if (!istext(message))
		message = "[message]"
	if (!length(trim(message)))
		return
	if (length(message) > DISCORD_PLAY_LINE)
		message = copytext_char(message, 1, DISCORD_PLAY_LINE)
	lines += list(list(++serial, message))
	if (lines.len > DISCORD_PLAY_LINES)
		lines.Cut(1, 2)

/datum/agent_character/discord/note_window(html, options)
	var/window = agent_window_name(options)
	if (isnull(html))
		pages -= window
		return
	html = "[html]"
	if (length(html) > DISCORD_PLAY_HTML)
		to_chat(body, SPAN_WARNING("That window is too large to show here."))
		return
	var/list/size = splittext("[params2list("[options]")["size"]]", "x")
	var/static/regex/title_rx = regex(@"<title>([\s\S]*?)</title>", "i")
	show_page(window, title_rx.Find(html) ? trim(agent_plain_text(title_rx.group[1])) : null, text2num(size[1]), size.len > 1 ? text2num(size[2]) : null, html, FALSE)

/datum/agent_character/discord/proc/show_page(window, title, width, height, html, modern, owner_ref = null)
	pages -= window
	pages[window] = list(++serial, title, width, height, html, modern, null, 0, istext(owner_ref) && length(owner_ref) ? owner_ref : null)
	while (pages.len > DISCORD_PLAY_WINDOWS)
		close_page(pages[1])

/// Sends a modern window its new data.
/datum/agent_character/discord/proc/page_data(window, json)
	var/list/page = pages[window]
	if (page)
		page[7] = json
		page[8] = ++serial

/// Names the picture a window uses under a file name. Returns FALSE when the icon isn't one of the game's files.
/datum/agent_character/discord/proc/show_picture(name, icon, state)
	if (pictures[name])
		return TRUE
	var/file = "[icon]"
	if (!length(file) || !istext(state) || !length(state))
		return FALSE
	pictures[name] = list(++serial, file, state)
	return TRUE

/// Closes one of the windows on the page, and the game window behind it.
/datum/agent_character/discord/proc/close_page(window)
	if (!pages[window])
		return
	pages -= window
	for (var/datum/nanoui/ui in agent_open_screens(body))
		if (ui.window_id == window)
			ui.close()

/// Returns the keys of the page that are on: the intent, stance and speed of the character, and whether they aim or keep facing one way.
/datum/agent_character/discord/proc/switched_on()
	. = list()
	var/mob/living/human/H = body
	if (!ishuman(H))
		return
	. += H.a_intent
	. += H.current_stance() == "stand" ? H.current_speed() : H.current_stance()
	if (H.aiming?.active)
		. += "aim"
	if (H.facing_dir)
		. += "face"

/// Returns a compact, client-free status snapshot for the Discord side drawer.
/datum/agent_character/discord/proc/status_snapshot()
	var/mob/living/human/H = body
	var/turf/T = get_turf(H)
	var/area/A = T ? get_area(T) : null
	var/obj/item/active = H.get_active_hand()
	var/obj/item/inactive = H.get_inactive_hand()
	var/condition = "Conscious"
	if (H.stat == DEAD)
		condition = "Dead"
	else if (H.stat == UNCONSCIOUS)
		condition = "Unconscious"
	else if (H.health <= 0)
		condition = "Critical"
	else if (H.health < round(H.maxHealth * 0.5))
		condition = "Injured"
	var/list/snap = list(
		"name" = H.real_name || H.name || "",
		"health" = round(H.health),
		"max_health" = round(H.maxHealth),
		"stat" = H.stat,
		"condition" = condition,
		"intent" = H.a_intent || "help",
		"zone" = H.targeted_organ || "chest",
		"active_hand" = active ? "[active.name]" : "",
		"inactive_hand" = inactive ? "[inactive.name]" : "",
		"active_side" = H.hand ? "Left" : "Right",
		"area" = A ? "[A.name]" : "",
		"resting" = H.resting ? 1 : 0,
		"pulling" = H.pulling ? "[H.pulling.name]" : "",
		"asleep" = (H.inducedSSD || H.sleeping) ? 1 : 0,
		"deep_sleep" = H.inducedSSD ? 1 : 0,
	)
	if (ishuman(H))
		snap["stance"] = H.current_stance()
		snap["speed"] = H.current_speed()
		if (H.max_nutrition > 0)
			snap["hunger"] = clamp(round(H.nutrition * 100 / H.max_nutrition), 0, 100)
		if (H.max_water > 0)
			snap["thirst"] = clamp(round(H.water * 100 / H.max_water), 0, 100)
		if (H.vessel && H.species?.blood_volume > 0)
			snap["blood"] = clamp(round(H.vessel.get_reagent_amount("blood") * 100 / H.species.blood_volume), 0, 100)
		var/list/stam = H.stats?["stamina"]
		if (islist(stam) && stam.len >= 2 && stam[2] > 0)
			snap["stamina"] = clamp(round(stam[1] * 100 / stam[2]), 0, 100)
	return snap

/// Returns the player's saved hotkeymode action keybindings without dereferencing a game client.
/datum/agent_character/discord/proc/keybindings_snapshot()
	if (islist(saved_keybindings))
		return saved_keybindings
	var/datum/preferences/P = setup_choices
	if (!istype(P))
		var/account = owner_key_account(owner)
		if (istext(account) && length(account) && !is_account_key(account))
			P = preferences_datums[account]
			if (!istype(P))
				var/datum/preferences/loaded = new
				loaded.client_ckey = account
				if (loaded.load_preferences())
					P = loaded
	var/list/out = list()
	if (istype(P))
		P.sanitize_action_keybindings()
		var/list/records = P.action_keybindings
		if (islist(records) && records.len)
			for (var/record in records)
				if (!istext(record))
					continue
				var/list/parts = splittext(record, "/")
				if (parts.len == 3 && parts[1] == "hotkeymode" && action_keybinding_entry(parts[2]))
					out[parts[2]] = parts[3]
	saved_keybindings = out
	return saved_keybindings

/// Returns what W's page has not been told yet, or null.
/datum/agent_character/discord/proc/news(datum/agent_discord_watch/W)
	var/list/state = list("stat" = body.stat, "waking" = waking_until > world.time ? round((waking_until - world.time) / 10) : 0,
		"throwing" = body.in_throw_mode ? 1 : 0, "on" = switched_on(), "status" = status_snapshot(), "keybindings" = ishuman(body) ? keybindings_snapshot() : list(), "loops" = loops, "asks" = asks, "open" = list())
	for (var/window in pages)
		state["open"] += window
	var/now = json_encode(state)
	if (W.told == serial && W.told_state == now)
		return null
	W.told_state = now
	if (W.told < serial)
		var/list/new_lines = list()
		for (var/list/line in lines)
			if (line[1] > W.told)
				new_lines += list(line[2])
		if (new_lines.len)
			state["lines"] = new_lines
		var/list/new_sounds = sounds_since(W.told)
		if (new_sounds.len)
			state["sounds"] = new_sounds
		var/list/new_pages = list()
		var/list/new_data = list()
		for (var/window in pages)
			var/list/page = pages[window]
			if (page[1] > W.told)
				new_pages[window] = list("title" = page[2], "width" = page[3], "height" = page[4], "html" = page[5], "modern" = page[6])
			if (page[8] > W.told)
				new_data[window] = page[7]
		if (new_pages.len)
			state["pages"] = new_pages
		if (new_data.len)
			state["data"] = new_data
		var/list/new_pictures = list()
		for (var/name in pictures)
			var/list/picture = pictures[name]
			if (picture[1] > W.told)
				new_pictures[name] = list(picture[2], picture[3])
		if (new_pictures.len)
			state["pictures"] = new_pictures
		W.told = serial
	return state

// --- Questions the game asks ---------------------------------------------------

/// Whether a person answers this character's questions, so the game can wait for them.
/datum/agent_character/proc/waits_for_answers()
	return FALSE

/datum/agent_character/discord/waits_for_answers()
	return TRUE

/datum/agent_character/discord/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (!still_playing() || (kind == "anything" && !length(choices)))
		return null
	var/key = "[++serial]"
	var/list/ask = list("title" = "[title]", "text" = "[message]", "kind" = kind, "cancel" = can_cancel ? 1 : 0)
	if (kind == "anything")
		var/list/names = list()
		for (var/choice in choices)
			names += "[choice]"
		ask["choices"] = names
		ask["default"] = isnull(default) ? null : "[default]"
	else if (!isnull(default))
		ask["default"] = default
	asks[key] = ask
	var/until = world.time + DISCORD_PLAY_ANSWER
	while (asks[key] && !answers[key] && world.time < until && still_playing())
		sleep(1)
	asks -= key
	var/list/said = answers[key]
	answers -= key
	if (!said)
		return null
	var/answer = said[1]
	if (isnull(answer))
		return null
	switch (kind)
		if ("num")
			return isnum(answer) ? answer : text2num("[answer]")
		if ("color")
			var/static/regex/hex = regex(@"^#[0-9a-fA-F]{6}$")
			return hex.Find("[answer]") ? answer : null
		if ("anything")
			return isnum(answer) && answer >= 1 && answer <= choices.len && answer == round(answer) ? choices[answer] : null
	return copytext_char("[answer]", 1, kind == "message" ? 4000 : 400)

/// Files the answer to question key. A null answer cancels it where the game allows that.
/datum/agent_character/discord/proc/answer(key, value)
	key = "[key]"
	if (asks[key] && !answers[key])
		answers[key] = list(value)

// --- The HUD -------------------------------------------------------------------

/// Builds the HUD a game client would have for this character, without the parts that need one.
/datum/agent_character/discord/proc/build_hud()
	var/mob/living/human/H = body
	H.destroy_HUD()
	H.defaultHUD = DISCORD_PLAY_HUD
	H.create_HUDinventory()
	H.create_HUDneed()
	H.create_HUDfrippery()
	H.inventory_shown = TRUE
	// create_HUDtech without the vision cone and the aiming cross, which follow a client's pointer.
	var/datum/hud/human/style = global.HUDdatums[H.defaultHUD]
	for (var/name in style.HUDoverlays - list("aim_cross", "fov"))
		var/list/row = style.HUDoverlays[name]
		var/type = row["type"]
		var/obj/screen/overlay = new type(name, row["loc"], H, row["icon"] || style.icon, row["icon_state"])
		H.HUDtech[overlay.name] += overlay
		if (overlay.process_flag)
			H.HUDprocess += overlay
	for (var/obj/screen/part in H.HUDprocess)
		part.process()

/// Returns what the character's screen shows now.
/datum/agent_character/discord/proc/screen_objects()
	var/mob/living/human/H = body
	if (!length(H.HUDinventory) || !length(H.HUDneed))
		build_hud() // a new body shape rebuilds its slots
	H.sync_inventory_screen_locs()
	. = list()
	for (var/name in H.HUDtech)
		. += H.HUDtech[name]
	. += H.HUDfrippery
	. += H.HUDinventory
	for (var/name in H.HUDneed)
		if (name != "hover name" && name != "context display")
			. += H.HUDneed[name]
	for (var/obj/item/I in H.contents)
		if (I.screen_loc)
			. += I
	var/obj/item/weapon/storage/bag = H.s_active
	if (bag)
		if (QDELETED(bag) || !bag.Adjacent(H))
			bag?.close(H)
			return
		if (bag.storage_slots)
			. += bag.boxes
		else
			. += list(bag.storage_start, bag.storage_continue, bag.storage_end)
		. += bag.closer
		. += bag.contents

// --- What the player does --------------------------------------------------------

/// Why the character can't act at all right now, or null.
/datum/agent_character/discord/proc/held_still()
	if (persistence_frozen_levels.len)
		var/turf/T = get_turf(body)
		if (T && persistence_frozen_levels["[T.z]"])
			return "Your level is being saved. You can look around and chat, but not act, until it finishes in a moment."
	return null

/datum/agent_character/discord/proc/steer(d)
	walk_dir = (d in alldirs) ? d : 0
	walk_until = world.time + DISCORD_PLAY_HOLD
	if (walk_dir)
		body.click_route_cancel()
		keep_walking()

/datum/agent_character/discord/proc/keep_walking()
	set waitfor = FALSE
	if (walking)
		return
	walking = TRUE
	while (walk_dir && world.time <= walk_until && still_playing())
		if (world.time < next_action)
			sleep(world.tick_lag)
			continue
		var/mob/living/human/H = body
		var/d = walk_dir
		usr = H
		if (travel_hold_input(H))
			break
		next_action = world.time + 1
		try
			if (H.driver && H.driver_vehicle)
				if (d in cornerdirs)
					d &= NORTH|SOUTH
				agent_control.agent_drive_step(hands, src, H.driver_vehicle, d)
			else
				agent_control.agent_walk_step(hands, src, d, TRUE)
		catch (var/exception/E)
			if (E.name != "agent_control_error")
				walking = FALSE
				throw E
			next_action = world.time + 3
		sleep(world.tick_lag)
	walking = FALSE

/// The thing or tile an input names, if the page was shown it.
/datum/agent_character/discord/proc/target(datum/agent_discord_watch/W, number, x, y)
	if (number)
		return W.thing(number)
	if (!isnum(x) || !isnum(y))
		return null
	var/turf/T = locate(round(x), round(y), body.z)
	return T && (T in view(world.view, body)) ? T : null

/// The parameters a game client's click carries.
/proc/discord_click_params(list/row)
	var/button = row["button"]
	if (!(button in list("left", "right", "middle")))
		button = "left"
	var/list/params = list("icon-x=[clamp(round(text2num("[row["ix"]]") || 16), 1, 960)]", "icon-y=[clamp(round(text2num("[row["iy"]]") || 16), 1, 960)]", "[button]=1", "button=[button]")
	for (var/key in list("shift", "ctrl", "alt"))
		if (row[key])
			params += "[key]=1"
	if (isnum(row["sx"]) && isnum(row["sy"]))
		var/sx = clamp(round(row["sx"]), 0, 479)
		var/sy = clamp(round(row["sy"]), 0, 479)
		params += "screen-loc=[round(sx / 32) + 1]:[sx % 32 + 1],[round(sy / 32) + 1]:[sy % 32 + 1]"
	return jointext(params, ";")

/// Carries out one thing the player did.
/datum/agent_character/discord/proc/act(datum/agent_discord_watch/W, list/row)
	set waitfor = FALSE
	var/mob/living/human/H = body
	usr = H
	var/what = row["do"]
	switch (what)
		if ("walk")
			return steer(text2num("[row["dir"]]"))
		if ("answer")
			return answer(row["ask"], row["value"])
		if ("close")
			return close_page(row["window"])
		if ("say", "emote")
			var/said = istext(row["text"]) ? trim(copytext_char(row["text"], 1, 1025)) : null
			if (!length(said) || world.time < next_speech)
				return
			next_speech = world.time + 5
			if (what == "say")
				H.say_verb(said)
			else
				H.me_verb(said)
			return
		if ("link")
			return follow(row["window"], row["href"])
	var/why = held_still()
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	if (travel_hold_input(H))
		return
	switch (what)
		if ("click", "double")
			var/atom/A = target(W, row["id"], row["x"], row["y"])
			if (!A)
				return
			if (istype(A, /obj/screen/drop))
				return press("drop")
			if (what == "click")
				A.Click(isturf(A) ? A : A.loc, "mapwindow.map", discord_click_params(row))
			else
				A.DblClick(isturf(A) ? A : A.loc, "mapwindow.map", discord_click_params(row))
		if ("drag")
			var/atom/A = target(W, row["id"], row["x"], row["y"])
			var/atom/over = target(W, row["to"], row["tx"], row["ty"])
			if (A && over && A != over)
				A.MouseDrop(over, isturf(A) ? A : A.loc, isturf(over) ? over : over.loc, "mapwindow.map", "mapwindow.map", discord_click_params(row))
		if ("press")
			press(row["key"])
		if ("verb")
			choose_verb(W, row)

/// A key or button of the page (tools/discord_activity/public/keys.js). It does what that key does in the game.
/datum/agent_character/discord/proc/press(key)
	var/mob/living/human/H = body
	// Where each number pad key aims. Pressed again, it goes on to the next part.
	var/static/list/zones = list("zone8" = list("head", "mouth", "eyes"), "zone5" = list("chest"), "zone2" = list("groin"), "zone4" = list("r_arm", "r_hand"),
		"zone6" = list("l_arm", "l_hand"), "zone1" = list("r_leg", "r_foot"), "zone3" = list("l_leg", "l_foot"))
	var/list/parts = zones[key]
	if (parts)
		H.targeted_organ = parts[parts.Find(H.targeted_organ) % parts.len + 1]
		H.combat_stance_doll_clicked()
		for (var/name in list("damage zone", "random damage zone"))
			var/obj/screen/doll = H.HUDneed[name]
			doll?.update_icon()
		return
	switch (key)
		if ("drop")
			var/obj/item/held = H.get_active_hand()
			if (H.stat == CONSCIOUS && isturf(H.loc) && !(held && held.player_drop_refused(H)))
				H.drop_item()
		if ("swap")
			H.swap_hand()
		if ("use")
			H.mode()
		if ("throw")
			if (!H.stat && isturf(H.loc) && !H.restrained())
				H.toggle_throw_mode()
		if ("equip")
			H.equip_active_item()
		if ("resist")
			H.attempt_resist()
		if ("craft")
			H.open_crafting_within_reach()
		if ("unpull")
			H.stop_pulling()
		if ("help", "disarm", "grab", "harm")
			H.set_action_intent(key)
		if ("other")
			H.use_held_secondary()
		if ("run")
			H.set_speed(H.current_speed() == "walk" ? "run" : "walk")
		if ("sprint")
			H.set_speed(H.current_speed() == "sprint" ? "run" : "sprint")
		if ("crouch", "prone")
			H.set_stance(H.current_stance() == key ? "stand" : key)
		if ("aim")
			H.toggle_gun_mode()
		if ("sights")
			H.on_press_spacebar()
		if ("face")
			H.face_direction()
		if ("buckle")
			H.toggle_buckle_here()
		if ("attack")
			H.attack_ahead()
		if ("holster")
			H.toggle_worn_holster()
		if ("bag")
			H.open_back_storage()
		if ("belt")
			H.open_belt_storage()
		if ("pockets")
			H.open_clothing_storage()
		if ("mode", "tactic", "secondary attack")
			if (key == "secondary attack")
				H.attempt_resist() // as the game's own key does
			var/obj/screen/button = H.HUDneed[key]
			button?.Click(null, "mapwindow.map", "left=1")
		if ("wake")
			wake()

/// Wake Up, which takes its usual thirty seconds.
/datum/agent_character/discord/proc/wake()
	var/mob/living/human/H = body
	if (!H.inducedSSD || waking_until > world.time)
		return
	if (persistence_sleep_transfer_blocked())
		to_chat(H, SPAN_WARNING("Wait for the world save or load to finish before waking up."))
		return
	if (H.sleep_sailing && !H.sleep_sailing.stop("You chose to wake up."))
		return
	waking_until = world.time + 30 SECONDS
	to_chat(H, SPAN_NOTICE("You will wake up in 30 seconds."))
	sleep(30 SECONDS)
	if (still_playing() && H.inducedSSD)
		H.finish_wake_up()

/// Follows a link of a window, or with no window one of a chat line, that the player was shown.
/datum/agent_character/discord/proc/follow(window, href)
	var/list/page = istext(window) ? pages[window] : null
	href = istext(href) && length(href) <= 20000 ? agent_window_href_query(href) : null
	if (!href || (window && !page))
		return
	var/list/fields = params2list(href)
	var/datum/D = agent_window_target(fields, body)
	if (!D)
		return
	// Only what they were shown, as its own links would.
	var/src_ref = istext(fields["src"]) && length(fields["src"]) ? fields["src"] : null
	var/shown = page && fields["_src_"] ? TRUE : FALSE
	if (page)
		var/owner_ref = page.len >= 9 ? page[9] : null
		shown = shown || (src_ref && owner_ref && src_ref == owner_ref) || (src_ref && findtextEx(page[5], src_ref))
	else if (src_ref)
		for (var/list/line in lines)
			if (findtextEx(line[2], src_ref))
				shown = TRUE
				break
	if (!shown)
		return
	D.Topic(href, fields)

// --- Right-click menus ---------------------------------------------------------------

/// Returns the last part of a verb's path.
/proc/discord_verb_id(procpath/P)
	var/path = "[P]"
	return copytext(path, findlasttext(path, "/") + 1)

/// Returns TRUE when the game's own menu would offer verb P of A to someone near it who isn't holding it.
/proc/discord_loose_verb(atom/A, procpath/P)
	// An item's verbs are for whoever holds it unless they say otherwise; these do
	// (tests/agent_control/test_discord_watch.py keeps the list whole).
	var/static/loose = " arm arm1 check_seals churn_butter deal_card disassemble draw_card hiding name_radio name_storage name_telephone open open_storage_window patch_verb recover_hemp_bundle remember_this retrieve rotate_left rotate_right set_APTFT smell take_out_food toggle_open turn_on verb_pickup write_label "
	var/static/other_people = " check_pulse desecrate_body faction_perms fist_bump high_five karma_remember recruit spirit_pray_for take_dog_tags triage_tag_verb name_pet remove_leash unfit_animal_tack remove_from_storage friend "
	if (ismob(A))
		return findtextEx(other_people, " [discord_verb_id(P)] ") ? TRUE : FALSE
	return !isitem(A) || findtextEx(loose, " [discord_verb_id(P)] ") ? TRUE : FALSE

/// Returns the commands of A the player may choose, as id -> name.
/datum/agent_character/discord/proc/verbs_of(atom/A)
	. = list()
	var/mob/living/human/H = body
	// The player's own commands that ask for a target or words come from the menu and the chat box.
	var/static/asking = " DisableClick DisableDblClick nudge_object aim_floor_key button_pressed_F11 say_verb me_verb interact examinate pulled pointed "
	if (!agent_verb_reach(H, A))
		return
	var/carried = A == H || !isturf(A) && !isturf(A.loc) // in their hands, on them or in a bag of theirs
	for (var/V in A.verbs)
		var/procpath/P = V
		// Names in small letters are what the keys call.
		if (!agent_verb_allowed(P) || lowertext(copytext(P.name, 1, 2)) == copytext(P.name, 1, 2) || (!carried && !discord_loose_verb(A, P)))
			continue
		var/id = discord_verb_id(P)
		if (A == H && (findtextEx(asking, " [id] ") || discord_loose_verb(H, P)))
			continue
		.[id] = P.name

/// Returns the right-click menu for a tile or one thing: what is there, and each thing's commands.
/datum/agent_character/discord/proc/menu(datum/agent_discord_watch/W, list/req)
	var/mob/living/human/H = body
	var/atom/at = target(W, req["id"], req["x"], req["y"])
	. = list()
	if (!at)
		return
	var/list/things = list()
	if (isturf(at) || isturf(at.loc))
		var/turf/T = get_turf(at)
		var/list/rows = storey_context_menu_rows(H, T)
		for (var/list/row in rows["menu"])
			var/atom/A = locate(row["ref"])
			if (A)
				things += A
	else
		things += at
	for (var/atom/A in things)
		if (length(.) >= DISCORD_PLAY_MENU)
			break
		if (istype(A, /obj/screen))
			continue
		var/list/commands = list("examinate" = "Examine")
		if (!isturf(A))
			if (isturf(A.loc))
				commands["pointed"] = "Point To"
			var/atom/movable/AM = A
			if (A != H && isturf(A.loc) && !AM.anchored && A.Adjacent(H))
				commands["pulled"] = "Pull"
			if (isobj(A) && isturf(A.loc) && A.Adjacent(H) && nudge_allowed(A))
				commands["nudge_object"] = "Nudge Object"
			if (ishuman(A) && A != H && A.Adjacent(H))
				if (H.get_active_hand() || H.get_inactive_hand())
					commands["give"] = "Give"
				if (recipe_book_actor_valid(H) && length(H.known_recipe_nodes))
					commands["teach_recipe_group"] = "Teach recipe group"
		else
			commands["pointed"] = "Point To"
		if (A != H && length(spot_scopes(H)))
			commands["spot_enemy"] = "Spot Enemy"
		commands += verbs_of(A)
		var/list/out = list("id" = isturf(A) ? 0 : W.menu_id(A), "x" = A.x, "y" = A.y, "name" = A == H ? "[A.name] (you)" : "[A.name]", "commands" = commands)
		if (A == at)
			out["here"] = 1
		if (A == H)
			out["me"] = 1
		. += list(out)

/// Returns the character's own commands by the game's tab names, plus allowlisted session commands.
/datum/agent_character/discord/proc/own_commands()
	. = list()
	var/list/mine = verbs_of(body)
	for (var/V in body.verbs)
		var/procpath/P = V
		var/id = discord_verb_id(P)
		if (!mine[id])
			continue
		var/tab = P.category || "Commands"
		LAZYINITLIST(.[tab])
		.[tab][id] = P.name
	.["Session"] = list(
		"discord_who" = "Who",
		"discord_ooc" = "OOC",
		"discord_looc" = "LOOC",
		"discord_help" = "Help",
		"discord_adminhelp" = "Adminhelp",
	)

/// Returns commands offered by items the character holds or wears, each carrying its watch menu_id.
/datum/agent_character/discord/proc/carried_commands(datum/agent_discord_watch/W)
	. = list()
	var/mob/living/human/H = body
	if (!W || !ishuman(H))
		return
	var/list/seen = list()
	var/list/items = list()
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()) | H.get_equipped_items())
		if (QDELETED(I) || seen[I])
			continue
		seen[I] = TRUE
		items += I
	for (var/obj/item/I in items)
		var/list/offered = verbs_of(I)
		if (!offered.len)
			continue
		var/item_id = W.menu_id(I)
		for (var/vid in offered)
			. += list(list("id" = item_id, "item" = "[I.name]", "verb" = vid, "name" = offered[vid], "label" = "[I.name]: [offered[vid]]"))
			if (length(.) >= DISCORD_PLAY_MENU * 2)
				return

/// Shows the connected players list without dereferencing usr.client.
/datum/agent_character/discord/proc/discord_session_who()
	var/list/names = list()
	for (var/client/C in clients)
		names += "<b>[C.key]</b>"
	var/msg = "<b>Current Players:</b>\n"
	for (var/entry in sortList(names))
		msg += "[entry]\n"
	msg += "<b>Total Players: [length(names)]</b>"
	to_chat(body, msg)

/// Returns the account key and display name used for OOC, LOOC and adminhelp messages.
/datum/agent_character/discord/proc/session_speaker()
	var/speaker_ckey = owner_key_account(owner)
	var/display = discord_linked_ckey(discord) || body.real_name || "Discord player"
	return list("ckey" = speaker_ckey, "name" = display)

/// Sends an out-of-character message from a Discord play session.
/datum/agent_character/discord/proc/discord_session_ooc()
	var/mob/living/human/H = body
	if (say_disabled)
		to_chat(H, SPAN_WARNING("Speech is currently admindisabled."))
		return
	if (!config.ooc_allowed)
		to_chat(H, SPAN_DANGER("OOC is globally muted."))
		return
	if (!config.dooc_allowed && H.stat == DEAD)
		to_chat(H, SPAN_DANGER("OOC for dead mobs has been turned off."))
		return
	var/list/speaker = session_speaker()
	if (quickBan_find_ban(speaker["ckey"], device, null, "OOC"))
		to_chat(H, SPAN_DANGER("You're banned from OOC."))
		return
	var/msg = player_input(H, "What do you want to say in OOC?", "OOC", null, "text", null, TRUE)
	if (!still_playing() || QDELETED(H) || !istext(msg))
		return
	msg = sanitize(trim(copytext_char(msg, 1, 513)))
	if (!length(msg) || world.time < next_speech)
		return
	if (findtext(msg, "byond://"))
		to_chat(H, "<b>Advertising other servers is not allowed.</b>")
		return
	next_speech = world.time + 5
	agent_ooc_say(speaker["name"], speaker["ckey"], msg)

/// Sends a local out-of-character message to nearby viewers and admins from a Discord play session.
/datum/agent_character/discord/proc/discord_session_looc()
	var/mob/living/human/H = body
	if (say_disabled)
		to_chat(H, SPAN_DANGER("Speech is currently admindisabled."))
		return
	if (!config.looc_allowed)
		to_chat(H, SPAN_DANGER("LOOC is globally muted."))
		return
	if (!config.dooc_allowed && H.stat == DEAD)
		to_chat(H, SPAN_DANGER("OOC for dead mobs has been turned off."))
		return
	var/list/speaker = session_speaker()
	if (quickBan_find_ban(speaker["ckey"], device, null, "OOC"))
		to_chat(H, SPAN_DANGER("You're banned from OOC."))
		return
	var/msg = player_input(H, "What do you want to say in Local OOC?", "LOOC", null, "text", null, TRUE)
	if (!still_playing() || QDELETED(H) || !istext(msg))
		return
	msg = sanitize(trim(copytext_char(msg, 1, 513)))
	if (!length(msg) || world.time < next_speech)
		return
	if (findtext(msg, "byond://"))
		to_chat(H, "<b>Advertising other servers is not allowed.</b>")
		return
	next_speech = world.time + 5
	var/display_name = H.stat != DEAD ? H.name : speaker["name"]
	log_ooc("(LOCAL) [H.name]/[speaker["name"]] : [msg]")
	var/turf/T = get_turf(H.get_looc_source())
	var/list/sent_clients = list()
	var/list/sent_mobs = list()
	var/translate_sender = null
	if (ishuman(H) && H.stat != DEAD)
		translate_sender = H.chat_translate_ic_sender(display_name)
	else if (H.stat == DEAD)
		translate_sender = chat_translate_ooc_sender(display_name)
	if (T)
		for (var/mob/M in hear(7, T))
			if (M.client && M.is_preference_enabled(/datum/client_preference/show_looc) && !sent_clients[M.client])
				sent_clients[M.client] = TRUE
				var/admin_stuff = (M.client in admins) ? "/([speaker["name"]])([admin_jump_link(H, M.client.holder)])" : ""
				to_chat(M.client, "<span class='ooc'><span class='looc'>" + create_text_tag("looc", "LOOC:", M.client) + " <EM>[display_name][admin_stuff]:</EM> [chat_translate_mark(msg, TRUE, translate_sender, TRUE)]</span></span>")
				M.show_chat_overlay(H, "[speaker["name"]] (LOOC): [msg]", "#A8D8FF")
			else if (discord_play_session(M) && !sent_mobs[M])
				sent_mobs[M] = TRUE
				to_chat(M, "<span class='ooc'><span class='looc'><b>LOOC:</b> <EM>[display_name]:</EM> [msg]</span></span>")
	if (!sent_mobs[H])
		to_chat(H, "<span class='ooc'><span class='looc'><b>LOOC:</b> <EM>[display_name]:</EM> [msg]</span></span>")
	for (var/client/adm in admins)
		if (!sent_clients[adm])
			var/admin_stuff = "/([speaker["name"]])([admin_jump_link(H, adm.holder)])"
			to_chat(adm, "<span class='ooc'><span class='looc'>" + create_text_tag("looc", "LOOC:", adm) + " <span class='prefix'>(R)</span><EM>[display_name][admin_stuff]:</EM> [chat_translate_mark(msg, TRUE, translate_sender, TRUE)]</span></span>")
			if (adm.mob)
				adm.mob.show_chat_overlay(H, "[speaker["name"]] (LOOC): [msg]", "#A8D8FF")

/// Opens a quick help window for Discord players using show_browse().
/datum/agent_character/discord/proc/discord_session_help()
	var/wiki = config.wikiurl ? "<p>Guides and recipes: [html_encode(config.wikiurl)]</p>" : ""
	var/html = "<!DOCTYPE html><html><head><title>Help</title></head><body><h3>Controls</h3><ul><li>Move with WASD, arrow keys or the touch pad.</li><li>Right-click or press and hold a tile or person to see its actions.</li><li>Press Tab or choose Commands to see character, item and session commands.</li><li>Press ? to list keyboard shortcuts.</li><li>Use Say or Emote in the chat bar to speak or act, and OOC, LOOC or Adminhelp under Session commands.</li></ul>[wiki]</body></html>"
	show_browse(body, html, "window=help;size=420x320")

/// Sends an adminhelp message from a Discord play session through the adminhelp helper.
/datum/agent_character/discord/proc/discord_session_adminhelp()
	var/mob/living/human/H = body
	if (say_disabled)
		to_chat(H, "<span class = 'red'>Speech is currently admin-disabled.</span>")
		return
	var/msg = player_input(H, "What do you need help with? Leave empty to cancel.", "Adminhelp", null, "text", null, TRUE)
	if (!still_playing() || QDELETED(H) || !istext(msg))
		return
	msg = trim(copytext_char(msg, 1, 513))
	if (!length(msg) || world.time < next_speech)
		return
	next_speech = world.time + 5
	var/list/speaker = session_speaker()
	discord_adminhelp_send(H, speaker["ckey"], speaker["name"], msg)

/// Offers the character's held item to a nearby living mob, working for both game and Discord recipients.
/datum/agent_character/discord/proc/discord_give(mob/living/target)
	var/mob/living/human/H = body
	if (H.incapacitated() || !istype(target) || target == H || target.incapacitated() || !window_viewer(target))
		return
	if (!H.Adjacent(target))
		to_chat(H, SPAN_WARNING("You need to stay next to \the [target] to give an item."))
		return
	var/obj/item/I = H.get_active_hand() || H.get_inactive_hand()
	if (!I)
		to_chat(H, SPAN_WARNING("You don't have anything in your hands to give to \the [target]."))
		return
	H.face_atom(target)
	H.limb_hold("give", I, 150)
	var/client/receiver_client = target.client
	var/datum/agent_character/discord/receiver_play = discord_play_session(target)
	var/answer = player_alert(target, "[H] wants to give you \a [I]. Will you accept it?", "Give", list("Yes", "No"))
	if (!QDELETED(H))
		H.limb_release("give")
	if (QDELETED(H) || QDELETED(target) || QDELETED(I) || !still_playing() || target.client != receiver_client || discord_play_session(target) != receiver_play)
		return
	if (answer == "No")
		target.visible_message(SPAN_NOTICE("\The [H] tried to hand \the [I] to \the [target], but \the [target] didn't want it."))
		return
	if (answer != "Yes")
		return
	H.give_held_item(I, target)

/// Puts a Discord-played character to sleep on an ordinary bed without requiring a game client.
/datum/agent_character/discord/proc/discord_sleep()
	var/mob/living/human/H = body
	if (persistence_sleep_transfer_blocked())
		to_chat(H, SPAN_RED("Wait for the world save or load to finish before sleeping."))
		return
	if (map && map.ID == MAP_VOYAGE)
		to_chat(H, SPAN_WARNING("You cannot sleep on this map."))
		return
	var/discomfort = H.outbreak_sleep_problem() || H.bed_sleep_discomfort()
	if (discomfort)
		to_chat(H, SPAN_RED(discomfort))
		return
	if (H.sleeping)
		to_chat(H, SPAN_RED("You are already sleeping."))
		return
	if (H.inducedSSD)
		H.inducedSSD = FALSE
		H.clear_rested_learning_sleep()
		H.grant_common_knowledge()
	var/turf/sleep_turf = get_turf(H)
	var/found = FALSE
	for (var/obj/structure/bed/B in storey_contents(sleep_turf, H))
		if (B && same_storey(B, H))
			found = TRUE
	if (!found)
		to_chat(H, SPAN_RED("You need to be over a bed."))
		return
	if (persistence_bed_return_enabled())
		to_chat(H, SPAN_WARNING("Assigning a saved bed requires playing in the game client."))
		return
	var/sleep_delay = H.survivor ? 10 SECONDS : 2 MINUTES
	var/sleep_delay_text = H.survivor ? "ten seconds" : "two minutes"
	var/sleep_message = H.survivor ? "Lie down to sleep? You wake up when you are rested, after about five minutes, or when something disturbs you. Shut the door first." : "Are you sure you want to sleep for a while? This takes two minutes. Your body stays here and can be harmed, but you get hungry much more slowly."
	if (player_alert(H, sleep_message, "Sleep", list("Yes", "No")) != "Yes")
		return
	if (!still_playing() || QDELETED(H) || held_still() || get_turf(H) != sleep_turf)
		return
	to_chat(H, SPAN_NOTICE("You will start sleeping in [sleep_delay_text]."))
	if (!do_after(H, sleep_delay, H, FALSE, incapacitation_flags = (INCAPACITATION_DEFAULT & ~INCAPACITATION_DISABLED) | INCAPACITATION_DISABLED_NO_REST))
		to_chat(H, SPAN_NOTICE("You stop trying to sleep"))
		return
	if (!still_playing() || QDELETED(H) || H.sleeping)
		return
	found = FALSE
	for (var/obj/structure/bed/B in storey_contents(get_turf(H), H))
		if (B && same_storey(B, H))
			found = TRUE
	if (!found)
		to_chat(H, SPAN_RED("You need to be over a bed."))
		return
	if (!H.enter_bed_sleep())
		to_chat(H, SPAN_RED("You could not fall asleep. Wait for any world save or load to finish, then try again."))

/// Prompts for a nearby or visible target matching type_filter when a targeted verb is launched without one.
/datum/agent_character/discord/proc/prompt_target(title, message, list/candidates)
	var/mob/living/human/H = body
	if (!length(candidates))
		to_chat(H, SPAN_WARNING("No valid target is nearby."))
		return null
	var/list/by_label = list()
	var/list/labels = list()
	for (var/atom/candidate in candidates)
		var/label = "[candidate.name]"
		if (by_label[label])
			var/n = 2
			while (by_label["[label] ([n])"])
				n++
			label = "[label] ([n])"
		by_label[label] = candidate
		labels += label
	var/picked = player_input(H, message, title, null, "anything", labels, TRUE)
	if (!still_playing() || QDELETED(H) || held_still() || !picked)
		return null
	return by_label[picked]

/// Runs a command the player chose from a menu.
/datum/agent_character/discord/proc/choose_verb(datum/agent_discord_watch/W, list/row)
	var/mob/living/human/H = body
	var/id = row["verb"]
	var/atom/A = row["own"] ? H : target(W, row["id"], row["x"], row["y"])
	if (!A || !istext(id))
		return
	switch (id)
		if ("examinate")
			return H.examinate(A)
		if ("pointed")
			return H.pointed(A)
		if ("pulled")
			return A.Adjacent(H) && ismovable(A) ? H.pulled(A) : null
		if ("nudge_object")
			return isobj(A) && A.Adjacent(H) ? H.nudge_object(A) : null
		if ("discord_who")
			return discord_session_who()
		if ("discord_ooc")
			return discord_session_ooc()
		if ("discord_looc")
			return discord_session_looc()
		if ("discord_help")
			return discord_session_help()
		if ("discord_adminhelp")
			return discord_session_adminhelp()
		if ("forage_for")
			var/list/focus_labels = foraging_labels()
			var/list/by_label = list()
			var/list/labels = list()
			for (var/focus in foraging_focuses())
				var/label = focus_labels[focus] || focus
				by_label[label] = focus
				labels += label
			var/picked = player_input(H, "What do you want to forage for?", "Forage For", null, "anything", labels, TRUE)
			if (!still_playing() || QDELETED(H) || held_still() || !picked || !by_label[picked])
				return
			return H.forage_for(by_label[picked])
		if ("add_memory")
			var/msg = player_input(H, "Write a note to remember:", "Add Note", null, "message", null, TRUE)
			if (!still_playing() || QDELETED(H) || !istext(msg) || !length(trim(msg)))
				return
			return H.add_memory(msg)
		if ("set_default_language")
			if (!length(H.languages))
				to_chat(H, SPAN_NOTICE("You do not know a language."))
				return
			var/list/by_name = list()
			var/list/names = list()
			for (var/datum/language/L in H.languages)
				by_name[L.name] = L
				names += L.name
			var/picked = player_input(H, "Choose your default language:", "Set Default Language", H.default_language?.name, "anything", names, TRUE)
			if (!still_playing() || QDELETED(H) || !picked || !by_name[picked])
				return
			return H.set_default_language(by_name[picked])
		if ("howl_verb")
			if (!H.wolfman)
				to_chat(H, SPAN_WARNING("You can't howl."))
				return
			var/msg = player_input(H, "What do you howl?", "Howl", null, "text", null, TRUE)
			if (!still_playing() || QDELETED(H) || !istext(msg) || !length(trim(msg)))
				return
			return H.howl_verb(msg)
		if ("mob_sleep")
			return discord_sleep()
		if ("mob_wakeup")
			if (!H.sleeping && !H.inducedSSD)
				to_chat(H, SPAN_RED("You are already awake."))
				return
			if (!H.inducedSSD)
				to_chat(H, SPAN_RED("You aren't asleep that deeply, just wait."))
				return
			if (persistence_sleep_transfer_blocked())
				to_chat(H, SPAN_RED("Wait for the world save or load to finish before waking up."))
				return
			if (player_alert(H, "Are you sure you want to wake up? This will take 30 seconds.", "Wake Up", list("Yes", "No")) != "Yes")
				return
			if (!still_playing() || QDELETED(H) || !H.inducedSSD)
				return
			return wake()
		if ("give")
			var/atom/onto = row["onto"] ? target(W, row["onto"], null, null) : (A != H ? A : null)
			if (!onto)
				var/list/near_mobs = list()
				for (var/mob/living/L in view(1, H) - H)
					if (H.Adjacent(L) && window_viewer(L))
						near_mobs += L
				onto = prompt_target("Give", "Who do you want to offer your held item to?", near_mobs)
			return istype(onto, /mob/living) ? discord_give(onto) : null
		if ("teach_recipe_group")
			var/atom/onto = row["onto"] ? target(W, row["onto"], null, null) : (A != H ? A : null)
			if (!onto)
				var/list/near_humans = list()
				for (var/mob/living/human/S in oview(1, H))
					if (H.Adjacent(S) && recipe_book_actor_valid(S))
						near_humans += S
				onto = prompt_target("Teach recipe group", "Who do you want to teach?", near_humans)
			if (ishuman(onto) && onto != H && H.Adjacent(onto))
				return H.teach_recipe_group(onto)
			return
		if ("spot_enemy")
			var/atom/onto = row["onto"] ? target(W, row["onto"], null, null) : (A != H ? A : null)
			if (!onto)
				var/list/visible_mobs = list()
				for (var/mob/living/L in oview(world.view, H))
					visible_mobs += L
				onto = prompt_target("Spot Enemy", "Which enemy do you want to spot?", visible_mobs)
			if (onto && (get_turf(onto) in view(world.view, H)))
				return H.spot_enemy(onto)
			return
	var/list/offered = verbs_of(A)
	if (!offered[id])
		return
	for (var/V in A.verbs)
		if (discord_verb_id(V) == id)
			if (A == H)
				call(A, V)()
			else
				call(A, V)(H) // a few name the person using them
			return

// --- Requests ------------------------------------------------------------------------

/// Whether the character in this durable slot belongs to Discord user id.
/datum/agent_control/proc/discord_play_owned(id, mob/living/human/H, owner)
	return ishuman(H) && H.persistence_owner_ckey == owner && (owner_key_account(owner) in agent_discord_player_accounts(id))

/// Returns why Discord user id can't play H now from the page on device, or null.
/datum/agent_control/proc/discord_play_refusal(id, mob/living/human/H, device)
	if (H.client)
		return "You are playing this character in the game now."
	if (!istext(H.persistence_owner_ckey) || !discord_play_owned(id, H, H.persistence_owner_ckey))
		return "Only your own saved characters can be played here."
	// What they did would be lost: the updated world has already been given the save, or soon will be.
	if (world_moving)
		return "This land is moving to an updated server, and anything you did now would be lost. You can play again in a few minutes."
	if (persistence_sleep_transfer_blocked() || map_storage.character_recovery_unready())
		return "The world is saving or loading. Try again in a moment."
	var/list/ban = discord_ban(id, device)
	if (ban)
		return discord_ban_text(ban)
	var/datum/agent_character/driver = agent_character_for(H)
	if (driver && !istype(driver, /datum/agent_character/discord))
		return "The server is moving this character now. Try again later."
	if (H.travel_held())
		return "This character is leaving for another land."
	return null

/// Ends whatever Discord user id plays or sets up here.
/datum/agent_control/proc/discord_play_end(id, reason)
	for (var/mob/M in agent_characters.Copy())
		var/datum/agent_character/discord/other = agent_characters[M]
		if (istype(other) && other.discord == id)
			other.finish(reason)

/// Gives body M to Discord user id under session play.
/datum/agent_control/proc/discord_play_register(datum/agent_character/discord/play, id, mob/M, owner, device)
	play.discord = id
	play.owner = owner
	play.device = device
	play.body = M
	play.hands = new
	play.hands.name = "discord"
	play.hands.scripted = TRUE
	play.page_seen = world.time
	agent_characters[M] = play
	if (device)
		shared_records.note_connection("d:[id]", "", device)
	play.watch_page()

/// Starts Discord user id's play of their character H and returns the session.
/datum/agent_control/proc/discord_play_begin(id, mob/living/human/H, owner, device)
	RETURN_TYPE(/datum/agent_character/discord)
	for (var/mob/M in agent_characters.Copy())
		var/datum/agent_character/discord/other = agent_characters[M]
		if (istype(other) && other.discord == id && !istype(other, /datum/agent_character/discord/lobby))
			other.finish("You are playing another character now.")
	var/datum/agent_character/discord/play = new
	discord_play_register(play, id, H, owner, device)
	H.human_tile_slide_claim()
	H.note_played_now()
	play.hear_area(get_area(H))
	return play

/// Agent action: starts, feeds and ends a player's control of their own character from the page.
/datum/agent_control/proc/act_discord_play(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	if (req["op"] == "verify")
		return discord_account_link(id, req)
	var/datum/agent_discord_watch/W = discord_watches?[id]
	if (!W || text2num("[req["watch"]]") != W.id)
		agent_fail("watch_gone", "That watch has ended.")
	var/mob/living/human/H = W.watched_body
	var/datum/agent_character/discord/play = discord_play_session(H) || discord_lobby_of(id)
	if (play && (play.discord != id || !play.still_playing()))
		play = null
	switch (req["op"])
		if ("start")
			if (play)
				return list("playing" = 1)
			if (QDELETED(H) || H.stat == DEAD)
				agent_fail("absent", "That character is not living in this land.")
			var/why = discord_entry_refusal(id, H.persistence_owner_ckey, W.device) || discord_play_refusal(id, H, W.device)
			if (why)
				agent_fail("refused", why)
			if (discord_watches?[id] != W)
				agent_fail("watch_gone", "That watch has ended.")
			if (QDELETED(H) || H.stat == DEAD || W.watched_body != H || discord_play_session(H)) // the check above may have taken a while
				agent_fail("absent", "That character is not living in this land.")
			// Whatever kept the character busy or safe while its player was away ends, as on joining.
			reclaim_inactive_slot(H.persistence_owner_ckey)
			revoke_disconnect_protection(owner_key_account(H.persistence_owner_ckey), disconnect_character(H))
			H.away_worker?.player_back(H)
			play = discord_play_begin(id, H, H.persistence_owner_ckey, W.device)
			play.build_hud()
			W.told = 0
			W.ended = null
			audit(A, "discord_play", "[id] is playing [H.real_name] ([H.persistence_owner_ckey]) from Discord", FALSE)
			return list("playing" = 1)
		if ("stop")
			play?.finish("You stopped playing.")
			return list("playing" = 0)
	if (!play)
		agent_fail("not_playing", W.ended || "You are not playing this character.")
	play.page_seen = world.time
	switch (req["op"])
		if ("join")
			var/datum/agent_character/discord/lobby/L = play
			if (!istype(L))
				agent_fail("invalid_args", "This character is already in the game.")
			var/why = L.join()
			if (why)
				agent_fail("refused", why)
			return list("playing" = 1)
		if ("setup")
			var/datum/agent_character/discord/lobby/L = play
			if (istype(L))
				usr = L.body
				L.setup.ui_interact(L.body)
			return list("playing" = 1)
		if ("input")
			var/list/inputs = req["inputs"]
			if (!islist(inputs) || inputs.len > DISCORD_PLAY_INPUTS)
				agent_fail("invalid_args", "inputs must be a list of at most [DISCORD_PLAY_INPUTS]")
			for (var/list/row in inputs)
				play.act(W, row)
			play.busy = TRUE
			return list("done" = inputs.len)
		if ("menu")
			return list("things" = play.menu(W, req))
		if ("commands")
			return list("tabs" = play.own_commands(), "items" = play.carried_commands(W))
	agent_fail("invalid_args", "op must be start, stop, join, setup, input, menu, commands or verify")

#undef DISCORD_PLAY_GONE
#undef DISCORD_PLAY_CHECK
#undef DISCORD_PLAY_HOLD
#undef DISCORD_PLAY_ANSWER
#undef DISCORD_PLAY_INPUTS
#undef DISCORD_PLAY_LINES
#undef DISCORD_PLAY_LINE
#undef DISCORD_PLAY_WINDOWS
#undef DISCORD_PLAY_HTML
#undef DISCORD_PLAY_MENU
#undef DISCORD_PLAY_HUD
