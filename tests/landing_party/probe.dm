// The flown landing on its own map: how the lander flies, how a landing is judged, who may do what aboard, and what stands on
// the ground afterwards (code/modules/landing_party/descent*.dm, party_map.dm). Run by hand:
//   python3 tests/ecology_spawning/run_linux.py . tests/landing_party/probe.dm 400
#include "../../maps/landing_party/landing_party.dmm"
/world
	hub = ""
	hub_password = ""
	turf = /turf/floor/dirt/dust/regolith
	area = /area/caribbean/nomads/barren
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/landing_failures = 0
var/landing_runtimes = 0

/world/Error(exception/e)
	landing_runtimes++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/landing_check(condition, label)
	if (!condition)
		landing_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/mob/living/human/landing_probe/Life()
	return

/// A lander nobody has to be connected for, which flies only when it is told to.
/obj/structure/descent_craft/by_hand/hands()
	. = list()
	for (var/mob/living/human/H in crew())
		if (H.stat == CONSCIOUS)
			. += H
/obj/structure/descent_craft/by_hand/flown()
	return pilot && pilot.loc == src && pilot.stat == CONSCIOUS
/obj/structure/descent_craft/by_hand/keep_going()
	return

/proc/landing_person(name)
	var/mob/living/human/landing_probe/H = new(locate(20, 20, 1))
	H.real_name = name
	H.name = name
	return H

/// A lander over the tile at x, y that hangs still.
/proc/landing_craft(x, y)
	var/obj/structure/descent_craft/by_hand/C = new(locate(x, y, 1))
	C.drift_x = 0
	C.drift_y = 0
	return C

/// Flies C on until it is down or the time is up, a tenth of a second at a time. Returns the seconds it took.
/proc/landing_fly(obj/structure/descent_craft/C, most = 400)
	. = 0
	while (C.height > 0 && . < most)
		C.fly(0.1)
		. += 0.1

/// Flies C to (x, y) with the keys a pilot has, as someone does who hears the height. Returns the seconds it took.
/proc/landing_pilot(obj/structure/descent_craft/C, x, y)
	. = 0
	while (C.height > 0 && . < 400)
		var/off_x = clamp((x - C.ground_x) / 6, -7, 7) - C.drift_x
		var/off_y = clamp((y - C.ground_y) / 6, -7, 7) - C.drift_y
		C.push_x = abs(off_x) > 0.4 ? sign(off_x) : 0
		C.push_y = abs(off_y) > 0.4 ? sign(off_y) : 0
		C.sink_step = C.sink_rates().Find(C.height > 250 ? 22 : (C.height > 120 ? 11 : (C.height > 50 ? 7 : (C.height > 15 ? 4 : 2))))
		C.fly(0.1)
		. += 0.1

/proc/landing_grade_of(obj/structure/descent_craft/C, ground = DESCENT_GROUND_GOOD)
	return descent_grade(C.sink, C.drift(), C.lean(), ground, C.legs)

/proc/landing_flight_checks()
	var/obj/structure/descent_craft/C = landing_craft(150, 130)
	C.fly(0.1)
	landing_check(C.height < DESCENT_START && C.height > DESCENT_START - 3, "it sinks from [DESCENT_START] metres")
	var/time = landing_fly(C)
	landing_check(time > 20 && time < 40 && landing_grade_of(C) == DESCENT_WRECK, "with nobody at the controls it crashes after [time] seconds")
	qdel(C)

	C = landing_craft(150, 130)
	C.drift_x = DESCENT_START_DRIFT
	time = landing_pilot(C, 158, 95)
	C.legs = TRUE
	var/miss = max(abs(C.ground_x - 158), abs(C.ground_y - 95))
	landing_check(landing_grade_of(C) == DESCENT_SOFT, "a careful pilot lands softly (sink [C.sink], drift [C.drift()], lean [C.lean()])")
	landing_check(miss < 4, "[miss] tiles from the mark")
	landing_check(time > 45 && time < 150 && C.fuel > DESCENT_FUEL * 0.2 && C.fuel < DESCENT_FUEL * 0.7, "in [time] seconds, with [C.fuel_share()]% of the fuel left")
	C.legs = FALSE
	landing_check(landing_grade_of(C) == DESCENT_HARD, "the same landing with the legs up is a hard one")
	qdel(C)

	C = landing_craft(150, 130)
	C.sink_step = length(C.sink_rates())
	for (var/i in 1 to 300)
		C.fly(0.1)
	landing_check(abs(C.sink) < 0.05 && C.height > 100, "set to hover, it hangs still")
	var/before = C.fuel
	for (var/i in 1 to 100)
		C.fly(0.1)
	landing_check(abs(before - C.fuel - 37.1) < 1, "which burns 3.71 units a second, as the callers' page says ([before - C.fuel])")
	C.fuel = 0
	landing_fly(C)
	landing_check(!C.thrust || C.thrust < 0.05, "without fuel the engine stops")
	landing_check(landing_grade_of(C) == DESCENT_WRECK, "and it crashes")
	qdel(C)

	C = landing_craft(20, 20)
	C.sink_step = length(C.sink_rates())
	C.push_x = -1
	C.push_y = -1
	for (var/i in 1 to 600)
		C.fly(0.1)
	landing_check(C.ground_x >= 1 && C.ground_y >= 1, "flown at the edge of the map, it stays on it ([C.ground_x], [C.ground_y])")
	C.push_x = 0
	C.push_y = 0
	for (var/i in 1 to 300)
		C.fly(0.1)
	landing_check(C.ground_x > 3 && C.ground_y > 3, "and is pushed back when they let go ([C.ground_x], [C.ground_y])")
	qdel(C)

/proc/landing_grade_checks()
	landing_check(descent_grade(2, 0, 0, DESCENT_GROUND_GOOD, TRUE) == DESCENT_SOFT, "2 m/s on level ground is soft")
	landing_check(descent_grade(2, 0, 0, DESCENT_GROUND_SLOPE, TRUE) <= DESCENT_FIRM, "on a slope at most firm")
	landing_check(descent_grade(2, 0, 0, DESCENT_GROUND_ROCKS, TRUE) >= DESCENT_FIRM, "among rocks no longer soft")
	landing_check(descent_grade(4, 0, 0, DESCENT_GROUND_GOOD, TRUE) == DESCENT_FIRM, "4 m/s is firm")
	landing_check(descent_grade(7, 0, 0, DESCENT_GROUND_GOOD, TRUE) == DESCENT_HARD, "7 m/s is hard")
	landing_check(descent_grade(16, 0, 0, DESCENT_GROUND_GOOD, TRUE) == DESCENT_WRECK, "16 m/s is a crash")
	landing_check(descent_grade(2, 5, 0, DESCENT_GROUND_GOOD, TRUE) > DESCENT_SOFT && descent_grade(2, 0, 20, DESCENT_GROUND_GOOD, TRUE) > DESCENT_SOFT, "drifting or leaning costs a grade")

/// The callers' chart must say what the landing says.
/proc/landing_chart_checks()
	var/icon/chart = new('icons/landing/landing_party_slopes.dmi')
	var/list/colours = list()
	var/list/count = list(0, 0, 0, 0)
	var/list/mixed = list()
	var/list/wanted = list("teal", "amber", "red") // level, sloping, steep or rocky
	for (var/x = 4, x < world.maxx - 3, x += 3)
		for (var/y = 4, y < world.maxy - 3, y += 3)
			var/kind = descent_ground(locate(x, y, 1))
			count[kind + 1]++
			var/hue = landing_hue(chart.GetPixel(x, y))
			// Steep ground and rocks are both red on it.
			var/group = min(kind, DESCENT_GROUND_STEEP)
			if (!colours["[hue]"])
				colours["[hue]"] = list(0, 0, 0)
			colours["[hue]"][group + 1]++
	for (var/hue in colours)
		var/list/of = colours[hue]
		var/most = max(of[1], of[2], of[3])
		if (most < of[1] + of[2] + of[3] || of[wanted.Find(hue)] != most)
			mixed += "[hue]: [json_encode(of)]"
	landing_check(length(colours) == 3 && !length(mixed), "on the chart level ground is teal, slopes are amber, and steep ground and rocks are red ([json_encode(colours)])")
	landing_check(count[1] > count[2] + count[3] + count[4], "most of the map is level enough to land on ([json_encode(count)])")

/// Returns "teal", "amber" or "red" for a colour of the chart, whatever its shade.
/proc/landing_hue(colour)
	var/list/c = rgb2num(colour)
	if (c[2] > c[1])
		return "teal"
	return c[2] > c[1] * 0.55 ? "amber" : "red"

/proc/landing_crew_checks()
	var/turf/level = null
	for (var/turf/T in range(30, locate(158, 95, 1)))
		if (descent_ground(T) == DESCENT_GROUND_GOOD)
			level = T
			break
	var/obj/structure/descent_craft/C = landing_craft(150, 130)
	var/list/people = list()
	for (var/i in 1 to 7)
		people += landing_person("Crew [i]")
	var/aboard = 0
	for (var/mob/living/human/H in people)
		aboard += C.board(H)
	landing_check(aboard == 6 && length(C.crew()) == 6, "six fit aboard, the seventh doesn't ([aboard])")
	var/mob/living/human/pilot = people[1]
	var/mob/living/human/helper = people[2]
	var/mob/living/human/outside = people[7]
	landing_check(!C.press(helper, "start") && C.phase == DESCENT_ORBIT, "nobody starts it without the controls")
	landing_check(!C.press(outside, "fly") && !C.pilot, "someone outside can't take them")
	landing_check(C.press(pilot, "fly") && C.pilot == pilot, "one of the crew takes them")
	landing_check(!C.press(helper, "fly") && C.pilot == pilot, "nobody else can while they have them")
	landing_check(C.press(pilot, "fly") && !C.pilot && C.press(pilot, "fly"), "in orbit they can let go again")
	landing_check(C.press(pilot, "start") && C.phase == DESCENT_FLYING, "the pilot starts the descent")
	landing_check(!C.press(pilot, "fly") && C.pilot == pilot, "and has the controls until it is down")
	var/step = C.sink_step
	landing_check(C.press(pilot, "slower") && C.sink_step == step + 1 && !C.press(helper, "slower"), "only the pilot sets the sink rate")
	C.corner_key(pilot, SOUTHWEST)
	landing_check(C.sink_step == step, "the corner keys do the same")
	landing_check(!C.corner_key(pilot, NORTHEAST) && !C.corner_key(pilot, SOUTHEAST) && C.sink_step == step, "the other two are left to do what they always do")
	for (var/i in 1 to 20)
		C.press(pilot, "slower")
	landing_check(C.sink_rates()[C.sink_step] == 0, "it ends at hover")
	landing_check(!C.press(pilot, "legs") && !C.legs && C.press(helper, "legs") && C.legs, "a caller lowers the legs, not the pilot")
	landing_check(C.press(helper, "call_height") && findtext(C.call_text, "metres, sinking") && C.call_until > world.time, "a call shows on every screen ([C.call_text])")
	landing_check(!C.mark_place(level, pilot) && C.mark_place(level, helper) && C.marked[1] == level.x && findtext(C.call_text, "level ground"), "a caller marks the place to land ([C.call_text])")
	landing_check(C.press(helper, "clear") && !C.marked, "and takes the mark away")
	pilot.stat = UNCONSCIOUS
	landing_check(!C.flown() && !C.press(pilot, "slower") && C.press(helper, "fly") && C.pilot == helper, "someone else takes over from a pilot who passed out")
	pilot.stat = CONSCIOUS
	var/datum/habitat_ledger/air = C.sealed_cabin()
	landing_check(air && air.oxygen > 0 && !air.co2, "the cabin has air")
	landing_check(!los_sight_body(pilot) && (pilot.sight & SEE_TURFS), "ridges hide nothing from up there")
	for (var/mob/living/human/H in people - outside)
		H.forceMove(locate(20, 20, 1))
	landing_check(C.board(outside) && C.press(outside, "fly") && C.press(outside, "legs"), "someone alone has everything")
	qdel(C)
	landing_check(isturf(outside.loc), "nobody is lost with the lander")
	for (var/mob/living/human/H in people)
		qdel(H)
	landing_check(descent_heading(0, 3) == "north" && descent_heading(2, -2) == "south-east" && descent_heading(-1, 0) == "west", "a drift is named by the compass")

/// Sets a crew of three down at x, y as grade says. Returns the Kettle.
/proc/landing_set_down(x, y, sink, legs, list/people)
	var/obj/structure/descent_craft/C = landing_craft(x, y)
	for (var/i in 1 to 3)
		var/mob/living/human/H = landing_person("Crew [i]")
		people += H
		C.board(H)
	C.phase = DESCENT_FLYING
	C.height = 0
	C.sink = sink
	C.legs = legs
	C.touchdown()
	landing_check(C.phase == DESCENT_DOWN && !C.has_room(), "touched down, nobody can board any more")
	for (var/i in 1 to 40)
		sleep(1)
		if (QDELETED(C))
			break
	landing_check(QDELETED(C), "the flying lander is gone")
	return locate(/obj/structure/landed_lander/kettle) in range(16, locate(x, y, 1))

/proc/landing_ground_checks()
	var/list/people = list()
	var/obj/structure/landed_lander/kettle/K = landing_set_down(158, 95, 2, TRUE, people)
	landing_check(K && get_dist(K, locate(158, 95, 1)) <= 1, "the real Kettle stands where they came down")
	landing_check(K && !K.hull_breaches() && K.leg_condition >= 80, "whole, with sound legs ([K?.leg_condition])")
	var/on_deck = 0
	for (var/mob/living/human/H in people)
		on_deck += get_dist(H, K) <= 1 && isturf(H.loc) && !H.getBruteLoss() && los_sight_body(H)
	landing_check(on_deck == 3, "its crew stand on the deck, unhurt, and see as people do ([on_deck])")
	var/list/by = block(locate(K.x - 2, K.y - 3, 1), locate(K.x + 2, K.y - 3, 1))
	var/list/kept = list()
	for (var/turf/T in by)
		for (var/obj/O in T)
			kept |= O.type
	landing_check((/obj/structure/print_loom in kept) && (/obj/item/weapon/material/shovel/steel in kept) && (/obj/item/transfer_hose in kept) && (/obj/item/stack/ore/glass in kept), "the Loom, its feed, a shovel and the hose are at the hatch")
	landing_check(!(/obj/item/habitat_sealant in kept), "and no hull patch kits")
	var/obj/structure/lander_hull/hatch/door = locate() in range(2, K)
	var/mob/living/human/leaver = people[1]
	leaver.forceMove(locate(K.x, K.y - 1, 1))
	landing_check(door && door.way_clear(door.far_side(leaver)), "nothing stands in the way out of the hatch")
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	var/mob/living/human/late = landing_person("Late")
	landing_check(!M.craft() && M.join_spot(late) == get_turf(K) && !M.late_spawn_refusal(null, "Lander crew"), "late joiners start at the lander")
	qdel(late)
	for (var/mob/living/human/H in people)
		qdel(H)

	people = list()
	K = landing_set_down(200, 120, 20, FALSE, people)
	landing_check(K && K.hull_breaches() == 3 && !K.leg_condition, "a crash opens three panels and breaks the legs ([K?.hull_breaches()], [K?.leg_condition])")
	var/alive = 0
	var/hurt = 0
	for (var/mob/living/human/H in people)
		alive += H.stat != DEAD
		hurt += H.getBruteLoss() > 0
	landing_check(alive == 3 && hurt == 3, "it hurts the crew and kills nobody ([alive] alive, [hurt] hurt)")
	// Somebody who was badly hurt before a crash.
	var/mob/living/human/frail = people[1]
	var/obj/item/organ/brain/B = frail.internal_organs_by_name["brain"]
	B?.damage = 59
	var/obj/item/organ/external/arm = frail.organs_by_name["l_arm"]
	arm.brute_dam = arm.max_damage - 1
	var/head = frail.organs_by_name["head"]:brute_dam
	var/chest = frail.organs_by_name["chest"]:brute_dam
	for (var/i in 1 to 30)
		descent_shake(frail, DESCENT_WRECK)
	landing_check(B && frail.stat != DEAD && B.damage == 59 && arm.brute_dam == arm.max_damage - 1 && !arm.is_stump() && frail.organs_by_name["head"]:brute_dam == head && frail.organs_by_name["chest"]:brute_dam == chest, "not even someone badly hurt already, and it leaves the head, the chest and a ruined arm alone ([B?.damage], [arm.brute_dam])")
	var/kits = 0
	var/near = 0
	var/loom = 0
	for (var/obj/A in range(12, K))
		if (istype(A, /obj/item/habitat_sealant))
			kits++
		else if (istype(A, /obj/structure/print_loom))
			loom++
		else
			continue
		near += get_dist(A, K) <= 3
	landing_check(kits == 3 && loom == 1 && !near, "the cargo lies about, with a patch kit for each hole ([kits] kits, [loom] Loom, [near] at the hull)")
	for (var/mob/living/human/H in people)
		qdel(H)

	// Rocks and the edge of the map.
	var/turf/rocky = null
	for (var/turf/T in block(locate(60, 60, 1), locate(260, 260, 1)))
		if (descent_ground(T) == DESCENT_GROUND_ROCKS)
			rocky = T
			break
	var/turf/spot = descent_spot(rocky)
	landing_check(spot && space_deck_clear(spot.x, spot.y, spot.z, 3) && get_dist(spot, rocky) <= 16, "among rocks it comes to rest on the nearest open ground")
	spot = descent_spot(locate(1, 1, 1))
	landing_check(spot && spot.x > 3 && spot.y > 3, "in the corner of the map it stands wholly on it ([spot?.x], [spot?.y])")

/proc/landing_join_checks()
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	var/obj/structure/descent_craft/C = M.craft()
	landing_check(C && M.craft() == C && C.phase == DESCENT_ORBIT && C.height == DESCENT_START, "the map has one lander, waiting in orbit")
	landing_check(descent_ground(C.loc) != null && C.x > 90 && C.x < 230 && C.y > 90 && C.y < 230, "over the middle of the map")
	var/list/people = list()
	for (var/i in 1 to 6)
		var/mob/living/human/H = landing_person("Crew [i]")
		H.lander_outfit()
		people += H
		H.forceMove(M.join_spot(H))
	landing_check(findtext(M.late_spawn_refusal(null, "Lander crew"), "full"), "six on their way aboard have their seats kept")
	// One who slipped in all the same waits for the landing.
	var/mob/living/human/extra = landing_person("Extra")
	extra.forceMove(M.join_spot(extra))
	sleep(5)
	landing_check(!length(M.boarding) && isturf(extra.loc), "a seventh who got in finds no room")
	var/obj/structure/landed_lander/kettle/K = new(locate(200, 200, 1))
	SET_WEAK_ON(M, lander, K)
	sleep(15)
	landing_check(extra.loc == K.loc, "and is brought to the lander once it is down")
	SET_WEAK_ON(M, lander, null)
	qdel(extra)
	qdel(K)
	landing_check(length(C.crew()) == 6, "six join and start aboard ([length(C.crew())])")
	var/dressed = 0
	for (var/mob/living/human/H in people)
		dressed += H.w_uniform && H.wear_suit && H.head && H.back && H.pressure_suit_sealed()
	landing_check(dressed == 6, "each in a sealed suit with a tank ([dressed])")
	var/datum/job/civilian/civnomad/lander_crew/J = new
	landing_check(M.nomad_role() == J.title && (M.ID in J.allowed_maps) && (J.title in M.availablefactions), "the lobby's Join button makes them [J.title]")
	landing_check(findtext(M.late_spawn_refusal(null, "Lander crew"), "full"), "a seventh is told to wait")
	var/list/drawn = icon_states('icons/landing/descent_craft.dmi')
	landing_check(("up" in drawn) && ("down" in drawn), "the lander is drawn with its legs up and with them down")
	for (var/mob/living/human/H in people)
		qdel(H)
	landing_check(!M.late_spawn_refusal(null, "Lander crew"), "with room again they may join")
	qdel(C)
	landing_check(!M.descent && M.craft() != C, "a lander that is gone is made anew")
	qdel(M.descent)

/proc/landing_picture_checks()
	var/list/missing = list()
	for (var/state in list("plume", "shadow", "mark", "dust", "haze"))
		if (!(state in icon_states('icons/landing/descent_fx.dmi')))
			missing += state
	for (var/state in list("caller", "pilot", "frame"))
		if (!(state in icon_states('icons/landing/descent_panel.dmi')))
			missing += state
	for (var/state in list("button", "button_lit", "tab", "tab_lit", "cross", "spot", "bar"))
		if (!(state in icon_states('icons/landing/descent_button.dmi')))
			missing += state
	for (var/path in list(/obj/item/habitat_sealant, /obj/item/pressure_suit_patch))
		var/obj/item/I = new path(locate(20, 20, 1))
		if (!(I.icon_state in icon_states(I.icon)))
			missing += I.icon_state
		qdel(I)
	landing_check(!length(missing), "no picture is missing ([jointext(missing, ", ")])")
	landing_check(descent_scale(30) == 32 && descent_scale(100) == 16 && descent_scale(DESCENT_START) < 4, "the ground is life size near it and small from orbit")

/proc/landing_run_checks()
	try
		landing_picture_checks()
		landing_flight_checks()
		landing_grade_checks()
		landing_chart_checks()
		landing_crew_checks()
		landing_join_checks()
		landing_ground_checks()
	catch(var/exception/e)
		landing_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = landing_failures, "runtime_error" = landing_runtimes > 0, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		fcopy('maps/heights/space_landing-1.txt', "maps/heights/space_landing-1.txt")
		map = locate(/obj/map_metadata/nomads/barren/landing_party) in world
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		start_timers()
	catch(var/exception/e)
		landing_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		landing_run_checks()
