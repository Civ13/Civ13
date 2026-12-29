// Headless probe for walking to a clicked spot from the browser page, by a player with no game client:
// a plain click on far ground walks there, a click with something to use from afar does not, a held key
// takes over, and the route's steps keep the pace of a held key.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/click_route/page_probe.dm
/world
	maxx = 40
	maxy = 30
	maxz = 1
	turf = /turf/floor/dirt

/obj/map_metadata/page_route_probe/New()
	map = src

/datum/agent_character/discord/route_probe/still_playing()
	return TRUE

/datum/agent_character/discord/route_probe/held_still()
	return null

var/page_route_failures = 0
var/page_route_runtime_error = FALSE
/proc/page_route_check(condition, label)
	if (!condition)
		page_route_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	page_route_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/page_route_probe
		makeDatumRefLists()
	catch(var/exception/e)
		page_route_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn (1)
		try
			page_route_run()
		catch(var/exception/e2)
			page_route_check(FALSE, "exception [e2] [e2.file]:[e2.line] [e2.desc]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = page_route_failures, "runtime_error" = page_route_runtime_error, "byond_build" = world.byond_build)), "result.json")
		del(world)

/// Waits until the page's walk is over, for at most limit deciseconds. Returns how long it took.
/proc/page_route_wait(datum/discord_watch/W, limit = 300)
	var/began = world.time
	while (W.walking && world.time < began + limit)
		sleep(world.tick_lag)
	return world.time - began

/// Puts H on (x, 10), free to click and at rest.
/proc/page_route_reset(mob/living/human/H, datum/discord_watch/W, x = 5)
	W.steer(0, discord_activity())
	page_route_wait(W, 30)
	H.click_route_cancel()
	H.forceMove(locate(x, 10, 1))
	H.click_route_last = null
	H.velocity = 0
	H.m_intent = "walk"

/proc/page_route_run()
	var/mob/living/human/H = new(locate(5, 10, 1))
	H.next_calculate_tally = -1
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	H.a_intent = I_HELP
	page_route_check(!H.click_route_to(locate(12, 10, 1)) && !H.click_route, "somebody nobody plays does not walk at a click")

	var/datum/agent_character/discord/route_probe/play = new
	play.body = H
	play.hands = new
	play.hands.name = "discord"
	play.hands.scripted = TRUE
	agent_characters[H] = play
	var/datum/discord_activity/page = discord_activity()
	var/datum/discord_watch/civ13/W = page.new_watch()
	W.set_target(H)
	W.playing = TRUE
	page.watches = list("111111111111111111" = W)
	play.watch = W

	// The pace of a held key, to hold the route's against.
	page_route_reset(H, W)
	var/held_from = world.time
	while (H.x < 11 && world.time < held_from + 300)
		W.steer(EAST, page)
		sleep(world.tick_lag)
	var/held_time = world.time - held_from
	page_route_check(H.x >= 11 && held_time >= 12, "a held key walks six tiles in [held_time] ds")

	page_route_reset(H, W)
	page.apply_play_input(W, H, list("do" = "click", "button" = "left", "x" = 11, "y" = 10))
	page_route_check(W.walk_routed && H.click_route, "a plain click on far ground starts a walk")
	var/walk_from = world.time
	while (H.x < 11 && W.walking)
		sleep(world.tick_lag)
	var/walk_time = world.time - walk_from
	page_route_wait(W)
	page_route_check(H.loc == locate(11, 10, 1) && H.click_route_last == "arrived" && !H.click_route && !W.walk_routed, "it ends there ([H.x],[H.y] [H.click_route_last])")
	page_route_check(abs(walk_time - held_time) <= max(4, held_time * 0.25), "at the pace of a held key ([walk_time] ds, [held_time] held)")

	page_route_reset(H, W)
	page.apply_play_input(W, H, list("do" = "click", "button" = "left", "ctrl" = 1, "x" = 9, "y" = 13))
	page_route_wait(W)
	page_route_check(H.loc == locate(9, 13, 1), "Ctrl+click walks as in the game ([H.x],[H.y])")

	page_route_reset(H, W)
	var/obj/structure/oven/fireplace/fire = new(locate(8, 10, 1))
	fire.on = TRUE
	page.apply_play_input(W, H, list("do" = "walkto", "x" = 11, "y" = 10))
	var/burnt = FALSE
	while (W.walking)
		burnt ||= H.loc == fire.loc
		sleep(world.tick_lag)
	page_route_check(!burnt && H.loc == locate(11, 10, 1), "Walk here goes round a fire ([H.x],[H.y] [H.click_route_last])")
	qdel(fire)

	page_route_reset(H, W)
	page.apply_play_input(W, H, list("do" = "walkto", "x" = 11, "y" = 10))
	sleep(5)
	page.apply_play_input(W, H, list("do" = "walk", "dir" = SOUTH))
	page_route_check(!H.click_route && !W.walk_routed, "a held key takes over")
	sleep(4)
	page_route_check(H.y < 10, "and walks its own way ([H.x],[H.y])")

	page_route_reset(H, W)
	page.apply_play_input(W, H, list("do" = "walkto", "x" = 11, "y" = 10))
	sleep(3)
	H.adjustBruteLoss(10)
	H.updatehealth()
	page_route_wait(W)
	page_route_check(H.x < 11 && findtext(H.click_route_last, "hurt"), "somebody hurt on the way stops ([H.click_route_last])")
	H.revive()

	page_route_reset(H, W)
	var/turf/far = locate(12, 10, 1)
	page_route_check(discord_click_walks(H, far), "far ground is walked to with empty hands")
	page_route_check(!discord_click_walks(H, locate(6, 10, 1)), "ground in reach is clicked")
	H.a_intent = I_HARM
	page_route_check(!discord_click_walks(H, far), "a click to fight is no walk")
	H.a_intent = I_HELP
	H.in_throw_mode = TRUE
	page_route_check(!discord_click_walks(H, far), "nor one to throw")
	H.in_throw_mode = FALSE
	var/obj/item/camera/camera = new(H)
	H.hand = FALSE
	H.r_hand = camera
	page_route_check(!discord_click_walks(H, far), "nor one with a camera in hand")
	H.r_hand = null
	page_route_check(page.offers_walk_to(W, H, far) && !page.offers_walk_to(W, H, H), "the menu offers the walk to a spot, not to oneself")
	H.r_hand = null
	agent_characters -= H
