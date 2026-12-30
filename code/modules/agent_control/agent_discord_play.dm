// Playing a character from the page inside Discord (tools/discord_activity; docs/agent-control.md,
// "Discord Activity"). A player starts it for one of their own characters that nobody is playing in
// the game. Their clicks, steps, words and menu choices then go through the same procs their own
// game client would reach, so range, cooldowns and every other rule stay the game's. Prompt queues,
// virtual window registries, chat/sound buffering, and action dispatch live on the shared core's
// /datum/discord_activity and /datum/discord_watch (core/core/modules/discord/discord_activity.dm);
// this file keeps Civ13's character play session, HUD, hotkeys, right-click menus, and actions.

#define DISCORD_PLAY_GONE 300 // deciseconds the page may be silent before the play ends
#define DISCORD_PLAY_CHECK 50
#define DISCORD_PLAY_INPUTS 12 // in one request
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
	var/tmp/datum/discord_watch/civ13/watch
	var/tmp/page_seen = 0
	var/waking_until = 0
	var/busy = FALSE // the player did something since the last frame
	var/tmp/list/saved_keybindings // cached hotkeymode overrides from saved preferences

/// Returns the play session of M when a player drives it from Discord, or null.
/proc/discord_play_session(mob/M)
	RETURN_TYPE(/datum/agent_character/discord)
	if (!agent_characters.len || !M || M.client)
		return null
	var/datum/agent_character/discord/play = agent_characters[M]
	return istype(play) ? play : null

/// How many people play a character here from Discord or visit Hotel Delphine. The world saves, sleeps and updates as if they were connected.
/proc/discord_players()
	. = 0
	for (var/mob/M in agent_characters)
		if (discord_play_session(M))
			.++
	if (hotel)
		. += hotel.guests.len

/// How many people play in this world, in the game or from Discord. Use it instead of clients.len where the world works only while someone plays.
/proc/people_playing()
	return length(clients) + discord_players()

/// The mob of everyone who plays in this world, in the game or from Discord. Use it instead of a walk over clients to find or tell the people near something.
/proc/people_mobs()
	. = list()
	for (var/client/C in clients)
		if (C.mob)
			. += C.mob
	for (var/mob/M in agent_characters)
		if (discord_play_session(M))
			. |= M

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
	var/mob/living/human/H = body
#ifdef CORE_HAS_DISCORD_VOICE
	if (H)
		discord_voice().detach_mob(H)
#endif
	if (!QDELETED(H))
		if (!H.client)
			GLOB.nanomanager.user_logout(H)
		if (ishuman(H))
			if (!H.client)
				H.s_active?.close(H)
				H.click_route_cancel()
				H.destroy_HUD()
			H.note_played_now()
			H.note_leaving()
	agent_characters -= body
	var/datum/discord_watch/civ13/W = watch || discord_activity().watches?[discord]
	var/mob/watched = W?.target_mob()
	if (W && (!watched || watched == body))
		discord_activity().close_watch(W, reason)
		W.asks?.Cut()
	watch = null
	game_log("AGENT", "[discord] stopped playing [body] from Discord: [reason]")

// --- What the page is told -----------------------------------------------------

/datum/agent_character/discord/capture(message)
	..()
	watch?.push_line(message)

/datum/agent_character/discord/note_window(html, options)
	if (!watch)
		return
	if (!isnull(html) && length("[html]") > DISCORD_PLAY_HTML)
		to_chat(body, SPAN_WARNING("That window is too large to show here."))
		return
	discord_activity().open_classic_window(watch, html, options)

/datum/agent_character/discord/proc/show_page(window, title, width, height, html, modern, owner_ref = null)
	if (!watch)
		return
	var/evict = (!(window in watch.pages) && watch.pages.len >= watch.max_windows) ? watch.pages[1] : null
	watch.open_page(window, title, width, height, html, modern, null, owner_ref)
	if (evict && !(evict in watch.pages))
		for (var/datum/nanoui/ui in agent_open_screens(body))
			if (ui.window_id == evict)
				ui.close()

/// Sends a modern window its new data.
/datum/agent_character/discord/proc/page_data(window, json)
	watch?.update_page_data(window, json)

/// Names the picture a window uses under a file name. Returns FALSE when the icon isn't one of the game's files.
/datum/agent_character/discord/proc/show_picture(name, icon, state)
	return watch ? watch.show_picture(name, icon, state) : FALSE

/// Closes one of the windows on the page, and the game window behind it.
/datum/agent_character/discord/proc/close_page(window)
	if (!watch || !(window in watch.pages))
		return
	watch.close_page(window)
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
/datum/agent_character/discord/proc/news(datum/discord_watch/civ13/W)
	return discord_activity().build_play_news(W, body)

// --- Questions the game asks ---------------------------------------------------

/// Whether a person answers this character's questions, so the game can wait for them.
/datum/agent_character/proc/waits_for_answers()
	return FALSE

/datum/agent_character/discord/waits_for_answers()
	return TRUE

/datum/agent_character/discord/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (!still_playing() || !watch)
		return null
	return watch.answer_prompt(message, title, default, kind, choices, can_cancel)

/// Files the answer to question key. A null answer cancels it where the game allows that.
/datum/agent_character/discord/proc/answer(key, value)
	watch?.submit_answer(key, value)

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
	if (watch)
		H.fit_fullscreen_overlays(list(discord_activity().reach_across(watch) * 2 + 1, 15))
	. = list()
	for (var/name in H.HUDtech)
		. += H.HUDtech[name]
	// The side tabs show what the character holds, wears and means to do (agent_discord_page.dm).
	var/tabs = !isnull(watch?.panel)
	if (!tabs)
		. += H.HUDfrippery
		. += H.HUDinventory
	for (var/name in H.HUDneed)
		if (name != "hover name" && name != "context display" && name != "hud lock" && !(tabs && discord_page_shows(name)))
			. += H.HUDneed[name]
	if (!tabs)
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

/datum/agent_character/discord/proc/steer(datum/discord_watch/civ13/W, d, steps = 0)
	if (d)
		body.click_route_cancel()
	return W?.steer(d, discord_activity(), steps)

/// Starts the page's steps along the route M has just been given (click_route.dm). Returns FALSE when no page shows M.
/proc/discord_walk_route(mob/M)
	var/datum/discord_watch/W = discord_activity().watch_for_mob(M)
	return W ? W.follow_route(discord_activity()) : FALSE

/// TRUE when a plain click by H on A means "walk there": bare ground out of reach, with nothing in hand that is used from afar.
/proc/discord_click_walks(mob/living/human/H, atom/A)
	if (!istype(H) || !isturf(A) || A.density || A.Adjacent(H) || !isturf(H.loc))
		return FALSE
	if (H.a_intent != I_HELP || H.in_throw_mode || H.using_object || H.using_drone || H.looking_up_at || H.football || wall_marking_of(H))
		return FALSE
	if (H.click_route_refusal())
		return FALSE
	var/static/list/from_afar = list(
		/obj/item/weapon/gun,
		/obj/item/weapon/flamethrower,
		/obj/item/weapon/fire_nozzle,
		/obj/item/weapon/reagent_containers/glass/fire_extinguisher,
		/obj/item/weapon/harpoon_gun,
		/obj/item/weapon/grapnel,
		/obj/item/weapon/attachment/scope,
		/obj/item/weapon/material/magic,
		/obj/item/wizard_fire,
		/obj/item/vehicleparts/wheel,
		/obj/item/camera,
	)
	return !is_type_in_list(H.get_active_hand(), from_afar)

/// The thing or tile an input names, if the page was shown it.
/datum/agent_character/discord/proc/target(datum/discord_watch/civ13/W, number, x, y)
	if (number)
		return W.resolve_thing(number)
	if (!isnum(x) || !isnum(y))
		return null
	var/turf/T = locate(round(x), round(y), body.z)
	return T && (T in view(W.sight_from(body), body)) ? T : null

/// The parameters a game client's click carries.
/proc/discord_click_params(list/row)
	return discord_activity_click_params(row)

/// Carries out one thing the player did.
/datum/agent_character/discord/proc/act(datum/discord_watch/civ13/W, list/row)
	set waitfor = FALSE
	var/mob/living/human/H = body
	usr = H
	var/what = row["do"]
	switch (what)
		if ("walk")
			return steer(W, text2num("[row["dir"]]"), text2num("[row["steps"]]") || 0)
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
			if (what == "click" && discord_activity_plain_click(row) && discord_click_walks(H, A))
				H.click_route_to(A)
				return
			if (what == "click")
				A.Click(isturf(A) ? A : A.loc, "mapwindow.map", discord_click_params(row))
			else
				A.DblClick(isturf(A) ? A : A.loc, "mapwindow.map", discord_click_params(row))
		if ("walkto")
			if (isnum(row["storey"]) && isnum(row["x"]) && isnum(row["y"])) // a leg of a walk over the map, which may go round a corner
				var/turf/T = locate(round(row["x"]), round(row["y"]), H.z)
				if (T && get_dist(H, T) <= 8)
					H.click_route_to(T, round(row["storey"]))
				return
			var/atom/A = target(W, row["id"], row["x"], row["y"])
			if (A)
				H.click_route_to(A)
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
	var/list/page = istext(window) ? watch?.pages?[window] : null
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
	else if (src_ref && watch)
		for (var/list/line in watch.lines)
			if (findtextEx(line[2], src_ref))
				shown = TRUE
				break
	if (!shown)
		return
	D.Topic(href, fields)

// --- Right-click menus ---------------------------------------------------------------

/// Returns the last part of a verb's path.
/proc/discord_verb_id(procpath/P)
	return discord_activity_verb_id(P)

/// Returns TRUE when the game's own menu would offer verb P of A to someone near it who isn't holding it.
/proc/discord_loose_verb(atom/A, procpath/P)
	// An item's verbs are for whoever holds it unless they say otherwise; these do
	// (tests/agent_control/test_discord_watch.py keeps the list whole).
	var/static/loose = " arm arm1 check_seals churn_butter deal_card disassemble draw_card hiding name_radio name_storage name_telephone open open_storage_window patch_verb recover_hemp_bundle remember_this retrieve rotate_left rotate_right set_APTFT smell take_out_food toggle_open turn_on verb_pickup write_label "
	var/static/other_people = " check_pulse desecrate_body faction_perms fist_bump high_five karma_remember recruit spirit_pray_for take_dog_tags triage_tag_verb name_pet remove_leash unfit_animal_tack remove_from_storage friend trade_with "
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
/datum/agent_character/discord/proc/menu(datum/discord_watch/civ13/W, list/req)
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
			if (A != H && isturf(A.loc) && (!AM.anchored || AM.pulls_free()) && A.Adjacent(H))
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
/datum/agent_character/discord/proc/carried_commands(datum/discord_watch/civ13/W)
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
	var/html = "<!DOCTYPE html><html><head><title>Help</title></head><body><h3>Controls</h3><ul><li>Move with WASD, arrow keys or the touch pad.</li><li>Click far ground to walk there.</li><li>Click a thing near you, or one you wear or hold, to use what is in your hand on it. Shift+click examines it.</li><li>Drag a thing onto another, a slot or a bag, or a laid cable onto a machine to power it.</li><li>Right-click or press and hold a tile or person to see its actions.</li><li>Press Tab or choose Commands to see character, item and session commands.</li><li>Press ? to list keyboard shortcuts.</li><li>Use Say or Emote in the chat bar to speak or act, and OOC, LOOC or Adminhelp under Session commands.</li></ul>[wiki]</body></html>"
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
	var/lasting = persistence_bed_return_enabled()
	var/refusal = lasting ? H.saved_bed_sleep_refusal() : null
	if (refusal)
		to_chat(H, SPAN_RED(refusal))
		return
	var/sleep_delay = H.survivor ? 10 SECONDS : (lasting ? H.saved_bed_sleep_delay() : 2 MINUTES)
	var/sleep_delay_text = sleep_delay == 10 SECONDS ? "ten seconds" : "two minutes"
	var/sleep_message = H.survivor ? "Lie down to sleep? You wake up when you are rested, after about five minutes, or when something disturbs you. Shut the door first." : "Are you sure you want to sleep for a while? This takes two minutes. Your body stays here and can be harmed, but you get hungry much more slowly."
	if (lasting)
		sleep_message = "Sleep here and make this your bed? You can have only one, so any other is given up. This takes [sleep_delay_text]. "
		sleep_message += sleep_delay == 2 MINUTES ? "Once you are asleep and have left the game, nobody can harm, rob or move you here." : "Your body stays here and can be harmed, but you get hungry much more slowly."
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
	if (lasting)
		var/previous_bed = H.saved_bed_assignment()
		if (!H.enter_saved_bed_sleep())
			to_chat(H, SPAN_WARNING(H.saved_bed_sleep_refusal() || "You could not fall asleep here. Try Sleep again."))
			return
		if (previous_bed == "elsewhere")
			to_chat(H, SPAN_NOTICE("This is now your bed. Your previous bed is no longer assigned to you."))
		else if (!previous_bed)
			to_chat(H, SPAN_NOTICE("This is now your bed."))
		H.sleep_sailing?.start(H.saved_sleep_bed())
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
/datum/agent_character/discord/proc/choose_verb(datum/discord_watch/civ13/W, list/row)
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
	play.watch = discord_activity().watches?[id]
	if (play.watch)
		play.watch.playing = TRUE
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

// --- /datum/discord_activity/civ13 play hooks ------------------------------------------

/datum/discord_activity/civ13
	max_inputs = DISCORD_PLAY_INPUTS

/datum/discord_activity/civ13/mob_stat_value(mob/M)
	return M.stat

/datum/discord_activity/civ13/waking_seconds(datum/discord_watch/civ13/W, mob/M)
	var/datum/agent_character/discord/play = discord_play_session(M)
	return (play && play.waking_until > world.time) ? round((play.waking_until - world.time) / 10) : 0

/datum/discord_activity/civ13/is_mob_throwing(mob/M)
	return M.in_throw_mode ? 1 : 0

/datum/discord_activity/civ13/switched_on_keys(datum/discord_watch/civ13/W, mob/M)
	var/datum/agent_character/discord/play = discord_play_session(M)
	return play ? play.switched_on() : list()

/datum/discord_activity/civ13/status_snapshot(datum/discord_watch/civ13/W, mob/M)
	var/datum/agent_character/discord/play = discord_play_session(M)
	if (ishuman(M) && play)
		return play.status_snapshot()
	var/datum/agent_character/discord/lobby/L = discord_lobby(M)
	if (L)
		return list(
			"name" = L.setup?.real_name || M.name || "New character",
			"stat" = CONSCIOUS,
			"condition" = "Character setup",
			"area" = "",
			"asleep" = 0,
		)
	return ..()

/datum/discord_activity/civ13/keybindings_for(datum/discord_watch/civ13/W, mob/M)
	var/datum/agent_character/discord/play = discord_play_session(M)
	return (ishuman(M) && play) ? play.keybindings_snapshot() : list()

/datum/discord_activity/civ13/can_walk(datum/discord_watch/civ13/W, mob/M, d)
	var/datum/agent_character/discord/play = discord_play_session(M)
	return play && play.still_playing() && !travel_hold_input(M)

/datum/discord_activity/civ13/offers_walk_to(datum/discord_watch/civ13/W, mob/M, atom/A)
	var/mob/living/human/H = M
	return istype(H) && discord_play_session(H) && (isturf(A) || isturf(A.loc)) && A != H && get_turf(A) != get_turf(H) && !H.click_route_refusal()

/datum/discord_activity/civ13/walk_to_next(datum/discord_watch/civ13/W, mob/M)
	. = M.click_route ? M.click_route.agent_next_dir() : 0
	if (. == -1) // on the stairs
		W.next_move = world.time + 5

/datum/discord_activity/civ13/walk_to_blocked(datum/discord_watch/civ13/W, mob/M, d)
	for (var/obj/structure/simple_door/door in storey_contents(get_step(M, d), M))
		if (door.isSwitchingStates) // it is swinging open: the next step goes through
			return
	M.click_route?.replan("the way is blocked")

/datum/discord_activity/civ13/walk_to_end(datum/discord_watch/civ13/W, mob/M)
	M?.click_route_cancel()

/datum/discord_activity/civ13/is_working(datum/discord_watch/W, mob/M)
	return !M.may_do_after

/datum/discord_activity/civ13/stride_begins(datum/discord_watch/civ13/W, mob/living/M)
	if (!istype(M))
		return
	W.stride_health = M.health
	W.stride_beasts = click_route_hostiles_near(M)

/// A typed walk stops where a walk to a clicked spot would: when M is hurt, or a beast comes near that wasn't there before.
/datum/discord_activity/civ13/stride_danger(datum/discord_watch/civ13/W, mob/living/M)
	if (!istype(M))
		return null
	if (M.health < W.stride_health - 0.5)
		return SPAN_WARNING("You stop walking: you are hurt.")
	W.stride_health = M.health
	for (var/mob/living/simple_animal/A in click_route_hostiles_near(M))
		if (!(A in W.stride_beasts))
			return SPAN_WARNING("You stop walking: \the [A] is close.")
	return null

/datum/discord_activity/civ13/walk_step(datum/discord_watch/civ13/W, mob/M, d)
	var/datum/agent_character/discord/play = discord_play_session(M)
	var/mob/living/human/H = M
	if (!play || !ishuman(H))
		return FALSE
	W.next_move = world.time + 1
	try
		if (H.driver && H.driver_vehicle)
			if (d in cornerdirs)
				d &= NORTH|SOUTH
			agent_control.agent_drive_step(play.hands, play, H.driver_vehicle, d)
		else
			var/list/result = agent_control.agent_walk_step(play.hands, play, d, TRUE)
			W.next_move = max(W.next_move, play.next_action) // the character's own pace, not the page's
			return result["moved"]
		return TRUE
	catch (var/exception/E)
		if (E.name != "agent_control_error")
			W.walk_dir = 0
			throw E
		W.next_move = world.time + 3
	return FALSE

/datum/discord_activity/civ13/handle_play_pre_op(datum/A, list/req)
	if (req["op"] == "verify")
		var/id = extract_discord_id(req)
		return agent_control.discord_account_link(id, req)
	return null

/datum/discord_activity/civ13/check_play_access(datum/A, datum/discord_watch/civ13/W, mob/M, list/req)
	var/op = req["op"]
	var/id = W.discord_id
	var/mob/living/human/H = W.watched_body
	var/datum/agent_character/discord/play = ishuman(H) ? discord_play_session(H) : discord_lobby_of(id)
	if (play && (play.discord != id || !play.still_playing()))
		play = null
	if (op == "start")
		if (play)
			return null
		if (QDELETED(H) || H.stat == DEAD)
			fail("absent", "That character is not living in this land.")
		var/why = agent_control.discord_entry_refusal(id, H.persistence_owner_ckey, W.device) || agent_control.discord_play_refusal(id, H, W.device)
		if (why)
			fail("refused", why)
		if (watches?[id] != W)
			fail("watch_gone", "That watch has ended.")
		if (QDELETED(H) || H.stat == DEAD || W.watched_body != H || discord_play_session(H))
			fail("absent", "That character is not living in this land.")
		return null
	if (op == "stop" || op == "voice_detach")
		return null
	if (!play)
		fail("not_playing", W.ended || "You are not playing this character.")
	play.page_seen = world.time
	if (play.watch != W)
		play.watch = W
		W.told = 0
		W.told_state = null
		W.last_screen = null
		W.busy = TRUE
		play.busy = TRUE
	W.playing = TRUE
	return null

/datum/discord_activity/civ13/on_play_start(datum/A, datum/discord_watch/civ13/W, mob/M, list/req)
	var/id = W.discord_id
	var/mob/living/human/H = W.watched_body
	var/datum/agent_character/discord/play = ishuman(H) ? discord_play_session(H) : discord_lobby_of(id)
	if (play && play.discord == id && play.still_playing())
		play.watch = W
		W.playing = TRUE
		return
	agent_control.reclaim_inactive_slot(H.persistence_owner_ckey)
	agent_control.revoke_disconnect_protection(owner_key_account(H.persistence_owner_ckey), agent_control.disconnect_character(H))
	W.worked = H.away_worker?.player_back(H)
	play = agent_control.discord_play_begin(id, H, H.persistence_owner_ckey, W.device)
	play.watch = W
	play.build_hud()
	agent_control.audit(A, "discord_play", "[id] is playing [H.real_name] ([H.persistence_owner_ckey]) from Discord", FALSE)

/datum/discord_activity/civ13/on_play_stop(datum/A, datum/discord_watch/civ13/W, mob/M, list/req)
	var/datum/agent_character/discord/play = discord_play_session(M) || discord_lobby_of(W.discord_id)
	play?.finish("You stopped playing.")
#ifdef CORE_HAS_DISCORD_VOICE
	discord_voice().detach_mob(M)
#endif

/datum/discord_activity/civ13/voice_account_ckey(datum/discord_watch/civ13/W, mob/M)
	var/mob/living/human/H = ishuman(M) ? M : W?.watched_body
	if (ishuman(H) && istext(H.persistence_owner_ckey))
		var/account = owner_key_account(H.persistence_owner_ckey)
		if (istext(account) && copytext(account, 1, 3) != "d:")
			var/clean = ckey(account)
			if (length(clean) && length(clean) <= 30)
				return clean
	return ..()

/datum/discord_activity/civ13/build_commands(datum/discord_watch/civ13/W, mob/M)
	var/datum/agent_character/discord/play = discord_play_session(M) || discord_lobby_of(W.discord_id)
	return list("tabs" = play.own_commands(), "items" = play.carried_commands(W))

/datum/discord_activity/civ13/build_menu_things(datum/discord_watch/civ13/W, mob/M, list/req)
	var/datum/agent_character/discord/play = discord_play_session(M) || discord_lobby_of(W.discord_id)
	return play.menu(W, req)

/datum/discord_activity/civ13/apply_play_input(datum/discord_watch/civ13/W, mob/M, list/row)
	var/datum/agent_character/discord/play = discord_play_session(M) || discord_lobby_of(W.discord_id)
	. = page_input(W, M, row)
	if (!isnull(.))
		play.busy = TRUE
		return
	play.act(W, row)
	play.busy = TRUE
	return TRUE

/datum/discord_activity/civ13/on_play_op(datum/A, datum/discord_watch/civ13/W, mob/M, op, list/req)
	var/datum/agent_character/discord/play = discord_play_session(M) || discord_lobby_of(W.discord_id)
	switch (op)
		if ("join")
			var/datum/agent_character/discord/lobby/L = play
			if (!istype(L))
				fail("invalid_args", "This character is already in the game.")
			if (istext(req["job"]) && length(req["job"]))
				L.chosen_job = copytext(req["job"], 1, 65)
			var/why = L.join()
			if (why)
				fail("refused", why)
			return list("playing" = 1)
		if ("setup")
			var/datum/agent_character/discord/lobby/L = play
			if (istype(L))
				usr = L.body
				L.setup.ui_interact(L.body)
			return list("playing" = 1)
	fail("invalid_args", "op must be start, stop, join, setup, input, menu, commands or verify")

/// Agent action: starts, feeds and ends a player's control of their own character from the page.
/datum/agent_control/proc/act_discord_play(datum/agent_identity/A, list/req)
	return discord_activity().handle_play(A, req)

#undef DISCORD_PLAY_GONE
#undef DISCORD_PLAY_CHECK
#undef DISCORD_PLAY_INPUTS
#undef DISCORD_PLAY_HTML
#undef DISCORD_PLAY_MENU
#undef DISCORD_PLAY_HUD
