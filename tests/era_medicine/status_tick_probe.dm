/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/status_tick_failures = 0
var/status_tick_checks = 0
var/status_tick_runtime_error = FALSE
/obj/map_metadata/status_tick_probe/New()
	return
/proc/status_tick_check(condition, label)
	status_tick_checks++
	if (!condition)
		status_tick_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	status_tick_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/status_tick_probe
		if (!all_species.len)
			makeDatumRefLists()
		var/mob/living/human/H = new(locate(12, 12, 1))
		var/datum/agent_character/C = new
		C.body = H
		C.owner_agent = "probe"
		agent_characters[H] = C
		H.SetStunned(4)
		H.SetWeakened(4)
		H.SetParalysis(4)
		status_tick_check(H.stunned == 4 && H.weakened == 4 && H.paralysis == 4, "human receives four ticks of each temporary effect")
		var/first_tick = H.life_tick
		for (var/tick in 1 to 5)
			H.Life()
			var/remaining = max(4 - tick, 0)
			world.log << "Life [tick]: stunned [H.stunned], weakened [H.weakened], paralysis [H.paralysis], stat [H.stat], canmove [H.canmove]"
			status_tick_check(H.life_tick == first_tick + tick, "normal human Life advances once per call ([tick])")
			status_tick_check(H.stunned == remaining && H.weakened == remaining && H.paralysis == remaining, "all three countdowns have [remaining] ticks remaining after Life [tick]")
			if (tick <= 4)
				status_tick_check(H.stat == UNCONSCIOUS && !H.canmove, "paralysis prevents acting through its fourth tick ([tick])")
			else
				status_tick_check(H.stat == CONSCIOUS && H.canmove && !H.incapacitated(), "the next Life tick restores consciousness and movement")
		H.SetStunned(2)
		H.Life()
		status_tick_check(H.stunned == 1 && !H.canmove, "stun alone still prevents movement with one tick left")
		H.Life()
		status_tick_check(!H.stunned && H.stat == CONSCIOUS && H.canmove, "stun alone expires and permits movement on the second tick")

		var/original_flags = H.species.flags
		H.species.flags |= NO_PAIN
		H.SetStunned(4)
		H.Life()
		status_tick_check(!H.stunned && H.canmove, "a pain-immune human clears stun immediately")
		H.species.flags = original_flags

		H.stat = DEAD
		H.SetStunned(3)
		H.SetWeakened(3)
		H.SetParalysis(3)
		H.Life()
		status_tick_check(H.stat == DEAD && H.stunned == 2 && H.weakened == 2 && H.paralysis == 2, "a dead human still gets the inherited countdown")

		var/mob/living/other = new(locate(13, 12, 1))
		other.stunned = 3
		other.weakened = 3
		other.paralysis = 3
		other.handle_status_effects()
		status_tick_check(other.stunned == 2 && other.weakened == 2 && other.paralysis == 2, "the generic living mob countdown spends one tick")
	catch(var/exception/e)
		status_tick_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = status_tick_checks, "failures" = status_tick_failures, "runtime_error" = status_tick_runtime_error)), "result.json")
	del(world)
