// Station events and the station goal (code/modules/station_events/station_events.dm)
// in a running world: debris on the ground and on a storey, a power surge, a
// radiation storm and the goal.
/obj/map_metadata/events_fixture/New()
	return

/obj/map_metadata/events_fixture/station_storm_shelter(storey)
	return storey == 1

/proc/ev_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "station_events_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Events fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "station_events_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/events_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	crew_roster_start(station_crew_departments())
	var/datum/station_shift/S = station_shift_start()
	var/datum/station_events/E = station_events()
	deltimer(E.timer_id) // events are run by hand here

	// Debris on the bottom deck: a hull wall beside open space.
	var/turf/hull = locate(6, 6, 1)
	hull.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	var/turf/space = locate(7, 6, 1)
	space.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	hull = locate(6, 6, 1)
	ev_check(hull in station_hull_spots(1, 0), "a hull wall beside open space is outer hull")
	var/turf/plain = locate(3, 3, 1)
	ev_check(!(plain in station_hull_spots(1, 0)), "plain floor is not hull")
	ev_check(E.debris_strike(list(hull), 0) == 1 && istype(locate(6, 6, 1), /turf/floor/plating) && (locate(/obj/structure/hull_girder) in locate(6, 6, 1)), "debris holes a bottom-deck hull wall down to its girder")

	// Debris on a storey: a loft wall piece beside nothing at all.
	var/obj/structure/loft/wall/built/stone/W = new(locate(10, 10, 1))
	ev_check(W.storey == 1 && (W in station_hull_spots(1, 1)), "a storey wall beside open space is outer hull")
	ev_check(station_hull_hole(W, 1) && QDELETED(W), "debris knocks a storey wall piece out")

	// Power surge: cable runs burn through.
	for (var/x in 2 to 5)
		new /obj/structure/cable/yellow(locate(x, 10, 1))
	ev_check(E.power_surge(), "a surge finds cable to burn")
	var/left = 0
	for (var/x in 2 to 5)
		for (var/obj/structure/cable/C in locate(x, 10, 1))
			if (!QDELETED(C))
				left++
	ev_check(left <= 2, "a surge burns two to four runs ([4 - left] burned)")

	// Radiation storm: the open decks are dosed, shelter storeys are not.
	var/mob/living/human/events_tester/open = new(locate(2, 2, 1))
	var/mob/living/human/events_tester/sheltered = new(locate(3, 2, 1))
	sheltered.loft_floor = new /obj/structure/loft/built(locate(3, 2, 1))
	ev_check(storey_of(sheltered) == 1, "the sheltered tester stands on storey 1")
	human_mob_list |= list(open, sheltered)
	E.storm_until = world.time + 100
	ev_check(E.storm_pulse() == 1 && open.dosed > 0 && !sheltered.dosed, "a radiation storm doses the open decks and spares shelter storeys")
	ev_check(E.waiting.len == 1, "and books the next pulse")

	// The station's time stands still: a storm under way and a warned strike wait with it.
	qdel(sheltered) // the lone loft floor under them falls in once timers run
	start_timers()
	var/turf/marked = locate(6, 3, 1)
	marked.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	E.book(CALLBACK(E, TYPE_PROC_REF(/datum/station_events, debris_strike), list(locate(6, 3, 1)), 0), 5)
	E.storm_until = world.time + 150
	E.pause()
	E.pause()
	open.dosed = 0
	sleep(120)
	ev_check(!open.dosed && istype(locate(6, 3, 1), /turf/wall/sub_bulkhead/hull), "nothing strikes while the station's time stands still")
	E.resume()
	ev_check(E.storm_until == world.time + 150 && E.waiting.len == 2, "the storm has as long to run as when it stopped")
	sleep(10)
	ev_check(istype(locate(6, 3, 1), /turf/floor/plating) && E.waiting.len == 1, "the strike lands once time goes on")
	sleep(110)
	ev_check(open.dosed > 0 && E.storm_until, "the storm doses the open decks again")
	sleep(100)
	ev_check(!E.waiting.len && !E.storm_until, "and then passes")

	// The station goal: goal goods earn a bonus and count, and the report says how it went.
	var/datum/station_goal/ship/G = new /datum/station_goal/ship(/obj/item/stack/material/electronics, "semiconductor crystals", 10)
	E.goal = G
	var/obj/item/stack/material/electronics/chips = new(locate(4, 4, 1))
	chips.amount = 6
	ev_check(cargo_sale_value(chips) > 6 * 2 && G.shipped == 6 && !G.met(), "the freighter counts and pays extra for goal goods")
	G.shipped = 10
	ev_check(G.met() && findtext(station_goal_report_line(), "met (10 of 10 shipped)"), "the report scores the goal")
	ev_check(istype(station_goal_pick(), /datum/station_goal), "a goal is always picked")
	S.shuttle = "gone"
	ev_check(isnull(E.fire("surge")), "no events once the shuttle has gone")

	text2file("PASS: debris, surges, storms and the station goal work", "station_events_result.txt")
	del(world)

/mob/living/human/events_tester
	var/dosed = 0

/mob/living/human/events_tester/New()
	return

/mob/living/human/events_tester/update_icons()
	return

/mob/living/human/events_tester/rad_act(amount)
	dosed += amount
