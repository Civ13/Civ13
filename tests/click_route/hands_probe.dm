// Headless probe for the browser page's clicks on what a character holds and wears, by a player with no game client:
// a click uses what is in hand on the thing, Shift+click examines, a drag moves it, and the Worn tab names the thing, the hand
// and the slot for them. Drags go out of a shut bag, onto an empty hand, from tile to tile, and take a cable to a machine.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/click_route/hands_probe.dm
/world
	maxx = 40
	maxy = 30
	maxz = 1
	turf = /turf/floor/dirt

/obj/map_metadata/page_hands_probe/New()
	map = src

/datum/agent_character/discord/hands_probe/still_playing()
	return TRUE

/datum/agent_character/discord/hands_probe/held_still()
	return null

var/page_hands_failures = 0
var/page_hands_runtime_error = FALSE
/proc/page_hands_check(condition, label)
	if (!condition)
		page_hands_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	page_hands_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/page_hands_probe
		makeDatumRefLists()
		ticker = new
		ticker.current_state = GAME_STATE_PLAYING
	catch(var/exception/e)
		page_hands_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn (1)
		try
			page_hands_run()
		catch(var/exception/e2)
			page_hands_check(FALSE, "exception [e2] [e2.file]:[e2.line] [e2.desc]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = page_hands_failures, "runtime_error" = page_hands_runtime_error, "byond_build" = world.byond_build)), "result.json")
		del(world)

/// Sends one input of the page and lets the character's click delay pass.
/proc/page_hands_send(datum/discord_watch/W, mob/living/human/H, list/row)
	discord_activity().apply_play_input(W, H, row)
	sleep(10)

/// The row of slot on the Worn tab.
/proc/page_hands_slot(datum/discord_watch/W, mob/living/human/H, slot)
	var/datum/discord_activity/civ13/page = discord_activity()
	for (var/list/row as anything in page.page_worn(W, H))
		if (row[1] == slot)
			return row
	return null

/proc/page_hands_run()
	var/mob/living/human/H = new(locate(5, 10, 1))
	H.next_calculate_tally = -1
	H.a_intent = I_HELP
	H.hand = FALSE
	var/obj/item/clothing/gloves/thick/gloves = new(H)
	var/obj/item/weapon/storage/backpack/satchel/satchel = new(H)
	var/obj/item/weapon/wirecutters/cutters = new(H)
	H.equip_to_slot_if_possible(gloves, slot_gloves)
	H.equip_to_slot_if_possible(satchel, slot_back)
	H.equip_to_slot_if_possible(cutters, slot_r_hand)
	page_hands_check(H.gloves == gloves && H.back == satchel && H.r_hand == cutters, "gloves and a satchel are worn, wirecutters are in hand")

	page_hands_check(!discord_play_session(H), "nobody plays them yet")
	var/datum/agent_character/discord/hands_probe/play = new
	play.body = H
	play.hands = new
	play.hands.name = "discord"
	play.hands.scripted = TRUE
	agent_characters[H] = play
	var/datum/discord_activity/civ13/page = discord_activity()
	var/datum/discord_watch/civ13/W = page.new_watch()
	W.set_target(H)
	W.playing = TRUE
	page.watches = list("111111111111111111" = W)
	play.watch = W
	play.build_hud()

	var/list/row = page_hands_slot(W, H, slot_gloves)
	page_hands_check(W.resolve_thing(row[5][1]) == gloves && !row[7], "the Worn tab names worn gloves for clicks")
	page_hands_send(W, H, list("do" = "click", "id" = row[5][1], "button" = "left"))
	page_hands_check(gloves.clipped && H.gloves == gloves && H.r_hand == cutters, "a click with wirecutters in hand cuts the worn gloves")

	var/lines = W.serial
	page_hands_send(W, H, list("do" = "click", "id" = row[5][1], "button" = "left", "shift" = 1))
	page_hands_check(W.serial > lines && H.gloves == gloves, "Shift+click examines worn gloves")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/apple/apple = new(locate(6, 10, 1))
	lines = W.serial
	page_hands_send(W, H, list("do" = "click", "id" = W.menu_id(apple), "button" = "left", "shift" = 1))
	page_hands_check(W.serial > lines && isturf(apple.loc), "Shift+click examines a thing on the ground")

	page_hands_send(W, H, list("do" = "click", "id" = W.menu_id(satchel), "button" = "left"))
	page_hands_check(cutters.loc == satchel && !H.r_hand, "a click on the worn satchel puts the wirecutters in")
	page_hands_send(W, H, list("do" = "click", "id" = W.menu_id(satchel), "button" = "left"))
	page_hands_check(H.s_active == satchel && H.back == satchel, "with an empty hand it opens")
	page_hands_send(W, H, list("do" = "click", "id" = W.menu_id(gloves), "button" = "left"))
	page_hands_check(H.r_hand == gloves && !H.gloves, "and a click on the gloves takes them off")

	var/list/right = page_hands_slot(W, H, slot_r_hand)
	var/list/left = page_hands_slot(W, H, slot_l_hand)
	page_hands_check(right[7] == 2 && left[7] == 1 && !left[5], "the Worn tab tells which hand is in use")
	page_hands_send(W, H, list("do" = "drag", "id" = W.menu_id(gloves), "to" = left[8]))
	page_hands_check(H.l_hand == gloves && !H.r_hand, "a drag onto the other hand's slot moves the gloves there")
	page_hands_send(W, H, list("do" = "set", "part" = "wear", "value" = slot_l_hand))
	page_hands_check(H.hand && H.l_hand == gloves, "a press on a hand's slot takes that hand into use")

	// Drags: out of a bag nobody opened, as the Bag tab shows it, onto an empty place there, between tiles, and of a cable.
	H.hand = FALSE
	if (H.s_active)
		H.s_active.close(H)
	var/list/free = page.page_free(W, H, list(slot_r_hand, slot_l_hand))
	page_hands_check(length(free) == 1 && W.resolve_thing(free[1])?:slot_id == slot_r_hand, "the Bag tab names the hand that is empty")
	page_hands_send(W, H, list("do" = "drag", "id" = W.menu_id(cutters), "to" = free[1]))
	page_hands_check(H.r_hand == cutters && !H.s_active, "a drag takes the wirecutters out of the shut satchel into it")
	page_hands_send(W, H, list("do" = "drag", "id" = W.menu_id(cutters), "to" = W.menu_id(satchel)))
	page_hands_check(cutters.loc == satchel, "and back into the satchel")
	var/obj/item/weapon/evidencebag/evidence = new(H)
	H.equip_to_slot_if_possible(evidence, slot_r_hand)
	page_hands_send(W, H, list("do" = "drag", "id" = W.menu_id(evidence), "to" = W.menu_id(cutters)))
	page_hands_check(cutters.loc == evidence, "an evidence bag takes a thing out of the satchel")
	var/mob/living/human/other = new(locate(4, 10, 1))
	var/obj/item/weapon/storage/backpack/satchel/theirs = new(other)
	other.equip_to_slot_if_possible(theirs, slot_back)
	var/obj/item/weapon/wirecutters/their_cutters = new(theirs)
	qdel(evidence)
	page_hands_send(W, H, list("do" = "drag", "id" = W.menu_id(their_cutters), "to" = free[1]))
	page_hands_check(their_cutters.loc == theirs, "nothing comes out of somebody else's shut satchel")

	var/obj/structure/cable/cable = new(locate(5, 9, 1))
	var/obj/structure/smart_heater/heater = new(locate(6, 9, 1))
	page_hands_send(W, H, list("do" = "drag", "id" = W.menu_id(cable), "to" = W.menu_id(heater)))
	page_hands_check(heater.powersource == cable, "a cable dragged onto a heater powers it")
	H.persistence_owner_ckey = "handsprobe"
	wall_marking_start(H, "T")
	page_hands_send(W, H, list("do" = "drag", "x" = 3, "y" = 12, "tx" = 7, "ty" = 12))
	var/marks = 0
	for (var/x in 3 to 7)
		if (locate(/obj/effect/build_marker) in locate(x, 12, 1))
			marks++
	page_hands_check(marks == 5, "a drag from tile to tile marks out a wall ([marks] of 5 marks)")
	wall_marking_stop(build_marker_key(H), TRUE)
	agent_characters -= H
