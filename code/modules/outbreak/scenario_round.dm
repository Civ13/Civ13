// Scenarios: one bad day in a smaller county, played as a round. The vote at
// the start picks which (scenarios.dm). Everyone starts in one place, nobody
// gets a second life, and it ends when its goal is met, its time is up or the
// last of them has died. Its files are thrown away before the next one.

/// Minutes in which people may still join, and tiles around the start they are put on.
#define SCENARIO_JOIN 10
#define SCENARIO_START_REACH 6
/// How far the pick-up is from the start, and how near to it one has to be, in tiles.
#define PICKUP_NEAREST 130
#define PICKUP_FURTHEST 190
#define PICKUP_REACH 6
/// Minutes before it leaves that the helicopter can be heard.
#define PICKUP_WAITS 2

/obj/map_metadata/nomads/outbreak
	/// Where the world and its people are written down.
	var/record_folder = "map_saves/outbreak/"

/obj/map_metadata/nomads/outbreak/scenario
	ID = MAP_OUTBREAK_SCENARIO
	title = "Outbreak: One Bad Day"
	description = "A short story from the county of the dead, chosen by vote. Everyone starts together and has one life."
	battle_name = "the day"
	mission_start_message = "<big>Everyone starts together. Nobody gets a second life.</big>"
	streamed_width = OUTBREAK_CELL * 3
	streamed_height = OUTBREAK_CELL * 3
	streamed_folder = "map_saves/ground_scenario/"
	streamed_fresh = TRUE
	record_folder = "map_saves/outbreak_scenario/"

/obj/map_metadata/nomads/outbreak/scenario/round_types()
	. = list()
	for (var/name in outbreak_scenarios())
		var/datum/outbreak_scenario/S = outbreak_scenarios()[name]
		.[name] = initial(S.least)

/obj/map_metadata/nomads/outbreak/scenario/default_round_type(players)
	var/list/open = list()
	var/list/types = round_types()
	for (var/name in types)
		if (players >= types[name])
			open += name
	return pick(open)

/obj/map_metadata/nomads/outbreak/scenario/round_type_words(name)
	var/datum/outbreak_scenario/S = outbreak_scenarios()[name]
	return S ? initial(S.words) : null

/obj/map_metadata/nomads/outbreak/scenario/late_spawn_refusal(mob/new_player/lobby, rank)
	. = ..()
	if (!.)
		var/datum/outbreak_scenario/S = outbreak()?.scenario
		return S ? S.join_refusal(lobby?.client?.owner_key()) : "The day has not begun yet. Try again in a moment."

/obj/map_metadata/nomads/outbreak/scenario/join_spot(mob/living/human/H)
	return outbreak()?.scenario?.join_spot() || ..()

/// Returns every scenario by name.
/proc/outbreak_scenarios()
	var/static/list/scenarios
	if (!scenarios)
		scenarios = list()
		for (var/path in subtypesof(/datum/outbreak_scenario))
			var/datum/outbreak_scenario/S = path
			scenarios[initial(S.name)] = path
	return scenarios

/datum/outbreak
	/// The scenario being played, or null in a lasting world.
	var/datum/outbreak_scenario/scenario = null // owned

/// Begins the scenario the vote picked, once the round has begun. Called every second.
/datum/outbreak/proc/work_scenario()
	if (scenario)
		scenario.work()
		return
	if (!istype(map, /obj/map_metadata/nomads/outbreak/scenario) || !ticker || ticker.current_state != GAME_STATE_PLAYING)
		return
	start_scenario(outbreak_scenarios()[map.gamemode] || outbreak_scenarios()[map.default_round_type(clients.len)])

/// Begins scenario path. Nobody may be in the county yet.
/datum/outbreak/proc/start_scenario(path)
	scenario = new path(src)
	settings.use_preset("The usual")
	var/list/changed = scenario.settings()
	for (var/name in changed)
		if (!settings.set_to(name, changed[name]))
			stack_trace("[path] sets [name] to [changed[name]], which is no choice")
	began_at = ground_minute() - scenario.day * GROUND_DAY_MINUTES
	season_from = scenario.season_from
	season = season_now()
	if (scenario.hour && time_of_day != scenario.hour)
		update_lighting(scenario.hour, announce = FALSE)
	to_chat(world, "<font size=3><b>[scenario.name]</b></font><br>[scenario.words]<br>[scenario.goal_words()]")
	log_game("Outbreak: the scenario [scenario.name] begins.")

/datum/outbreak_scenario
	should_save = FALSE
	var/name
	/// What the vote and the start say about it.
	var/words
	/// Players the vote needs before it offers it.
	var/least = 0
	/// Minutes until it ends.
	var/minutes = 45
	/// Game days since the dead got up, days the year is along besides, and the time of day it begins at (null for whatever it is).
	var/day = 5
	var/season_from = 12
	var/hour = null
	/// TRUE when a helicopter picks up whoever has got to it by the end.
	var/pickup = FALSE

	var/datum/outbreak/world_state // holder
	var/tmp/began = 0
	var/tmp/over = FALSE
	/// Owner key -> name of everyone who has played, and of those who are out of it alive.
	var/tmp/list/joined = list()
	var/tmp/list/saved = list()
	/// list(x, y) of where everyone starts and of the pick-up.
	var/tmp/list/base
	var/tmp/list/goal
	var/tmp/obj/effect/outbreak_pickup/marker = null // owned
	/// How the helicopter takes them up at the end.
	var/tmp/datum/outbreak_rescue/rescue = null // owned
	/// Minutes left that people have been told about.
	var/tmp/list/told = list()

/datum/outbreak_scenario/New(datum/outbreak/O)
	..()
	world_state = O
	began = world.time

/datum/outbreak_scenario/Destroy()
	QDEL_NULL(marker)
	QDEL_NULL(rescue)
	world_state = null
	return ..()

/// Returns the settings that differ from the usual, as name -> value.
/datum/outbreak_scenario/proc/settings()
	return list()

/// Returns list(x, y) of where everyone starts.
/datum/outbreak_scenario/proc/find_base(datum/ground_source/outbreak/county)
	return null

/// Gives H what this scenario starts people with.
/datum/outbreak_scenario/proc/equip(mob/living/human/H)
	return

/// What happens in it, called every second with the living.
/datum/outbreak_scenario/proc/second(list/living)
	return

/// Returns what there is to do, in a sentence.
/datum/outbreak_scenario/proc/goal_words()
	if (pickup)
		return "A helicopter comes for you in [minutes] minutes. Be at the pick-up by then."
	return "Stay alive for [minutes] minutes."

/// Returns TRUE when it is over before its time.
/datum/outbreak_scenario/proc/done(list/living)
	return FALSE

/// Returns TRUE when whoever is alive at the end has made it.
/datum/outbreak_scenario/proc/won()
	return TRUE

/// Returns the minutes that are left.
/datum/outbreak_scenario/proc/minutes_left()
	return minutes - (world.time - began) / 600

// ---------------------------------------------------------------- joining

/// Returns why the player with key may not join, or null.
/datum/outbreak_scenario/proc/join_refusal(key)
	if (over)
		return "It is over. The next round begins soon."
	if (key && joined[key])
		return "You have had your one life. Watch the others until it ends."
	if (joined.len && world.time - began > SCENARIO_JOIN MINUTES)
		return "It is too late to join them. Watch until it ends."
	return null

/// Returns a free tile where everybody starts, with the ground there in place.
/datum/outbreak_scenario/proc/join_spot()
	if (!base)
		base = find_base(streamed_ground.source)
		if (!base)
			var/turf/any = world_state.starting_place()
			base = any ? list(streamed_ground.world_x(any), streamed_ground.world_y(any)) : null
		if (!base)
			return null
		if (pickup)
			goal = find_goal()
	streamed_ground.require(base[1], base[2])
	var/turf/middle = streamed_ground.turf_at(base[1], base[2])
	var/turf/second_best = null
	for (var/turf/T in shuffle(block(middle.x - SCENARIO_START_REACH, middle.y - SCENARIO_START_REACH, middle.z, middle.x + SCENARIO_START_REACH, middle.y + SCENARIO_START_REACH, middle.z)))
		if (T.loc != middle.loc || world_state.turf_blocked(T))
			continue
		if (!storey_locate_at(/mob/living, T, 0))
			return T
		second_best = T
	return second_best || middle

/// Notes that H plays it, and gives them what goes with it.
/datum/outbreak_scenario/proc/join(mob/living/human/H, key)
	joined[key || H.real_name] = H.real_name
	equip(H)
	H.add_note("Role", "[words] [goal_words()] You have one life.")

/// Puts thing in the bag or the hands of H, or at their feet.
/datum/outbreak_scenario/proc/hand(mob/living/human/H, path)
	var/obj/item/I = new path(get_turf(H))
	var/obj/item/weapon/storage/bag = H.back
	if (istype(bag) && bag.can_be_inserted(I, TRUE))
		bag.handle_item_insertion(I, TRUE)
	else
		H.put_in_hands(I)

// ---------------------------------------------------------------- the round

/// Returns everybody who plays it and is alive in the county.
/datum/outbreak_scenario/proc/living()
	. = list()
	for (var/key in joined)
		var/mob/living/human/H = world_state.present[key]
		if (H && !QDELETED(H) && H.stat != DEAD)
			. += H
	// Guests have no character to put away, so the county keeps no list of them.
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (IsGuestKey(C.key) && istype(H) && H.stat != DEAD && joined[C.owner_key()])
			. |= H

/// One second of it.
/datum/outbreak_scenario/proc/work()
	if (over)
		return
	var/list/living = living()
	if (!joined.len)
		began = world.time // the clock starts with the first of them
		return
	second(living)
	if (pickup)
		work_pickup()
	var/left = minutes_left()
	for (var/mark in list(20, 10, 5, 1))
		if (left <= mark && mark < minutes && !(mark in told))
			told += mark
			if (left > mark - 1)
				tell(living, "[mark] minute\s left.")
	// Whoever just joined is not in the county's list yet.
	if (left <= 0 || done(living) || (world.time - began > 20 SECONDS && !living().len))
		finish(living)

/// Says text to everybody in list living.
/datum/outbreak_scenario/proc/tell(list/living, text)
	for (var/mob/living/human/H as anything in living)
		to_chat(H, "<font size=3>[SPAN_NOTICE(text)]</font>")

/// Ends it. Where a helicopter comes for them, how it went is said once that has left.
/datum/outbreak_scenario/proc/finish(list/living)
	over = TRUE
	if (pickup)
		if (board())
			return
	else if (won())
		for (var/mob/living/human/H as anything in living)
			saved |= H.real_name
	conclude(living)

/// Says how it went and lets the round end.
/datum/outbreak_scenario/proc/conclude(list/living)
	to_chat(world, "<font size=4><b>[name]</b></font><br><font size=3>[result(living)]</font>")
	log_game("Outbreak: the scenario [name] ended with [saved.len] of [joined.len] through it.")
	if (map)
		map.win_condition_spam_check = TRUE
	if (ticker)
		ticker.finished = TRUE

/// Returns how it went, in a sentence or two.
/datum/outbreak_scenario/proc/result(list/living)
	if (saved.len)
		return "[saved.len] of [joined.len] made it: [english_list(saved)]."
	return living.len ? "Nobody made it in time." : "Nobody is left alive."

/// Returns the line about it at the top of the words on screen of H.
/datum/outbreak_scenario/proc/screen_line(mob/living/human/H)
	if (over)
		return null
	var/left = max(0, round(minutes_left() + 0.99))
	if (!goal)
		return "[left] min left"
	var/turf/T = get_turf(H)
	var/dx = goal[1] - streamed_ground.world_x(T)
	var/dy = goal[2] - streamed_ground.world_y(T)
	return max(abs(dx), abs(dy)) <= PICKUP_REACH ? "At the pick-up, [left] min" : "Pick-up: [max(abs(dx), abs(dy))] tiles [weather_bearing(dx, dy)], [left] min"

// ---------------------------------------------------------------- the pick-up

/// Returns list(x, y) of open ground for the pick-up.
/datum/outbreak_scenario/proc/find_goal()
	for (var/attempt in 1 to 40)
		var/angle = rand(0, 359)
		var/far = rand(PICKUP_NEAREST, PICKUP_FURTHEST)
		var/x = round(base[1] + far * cos(angle))
		var/y = round(base[2] + far * sin(angle))
		if (x < 60 || y < 60 || x > streamed_ground.width - 60 || y > streamed_ground.height - 60)
			continue
		streamed_ground.require(x, y)
		var/turf/GT = streamed_ground.turf_at(x, y)
		if (!GT)
			continue
		var/open = 0
		for (var/turf/T as anything in block(GT.x - 2, GT.y - 2, streamed_ground.z, GT.x + 2, GT.y + 2, streamed_ground.z))
			var/area/A = T.loc
			if (A.location == AREA_OUTSIDE && !streamed_ground.is_filler(T) && !istype(T, /turf/floor/beach/water) && !world_state.turf_blocked(T))
				open++
		if (open >= 18)
			return list(x, y)
	return base

/// Keeps the flare burning while somebody is near enough for its ground to be there, and sends for the helicopter.
/datum/outbreak_scenario/proc/work_pickup()
	if (!goal)
		return
	var/turf/T = streamed_ground.turf_at(goal[1], goal[2], FALSE)
	if (QDELETED(marker) && T && !streamed_ground.is_filler(T) && streamed_ground.square_at(goal[1], goal[2])?.ready)
		marker = new /obj/effect/outbreak_pickup(T)
	if (minutes_left() > PICKUP_WAITS || !living().len)
		return
	if (!world_state.copter)
		world_state.send_copter(pick(living()))
	if (!world_state.copter.hovers) // it may be the one that passes over the county once
		world_state.copter.hover(goal[1], goal[2])

/// Returns everybody alive who is near enough to the pick-up to be taken, the nearest to T first.
/datum/outbreak_scenario/proc/at_pickup(turf/T)
	var/list/far = list()
	for (var/mob/living/human/H as anything in living())
		var/turf/there = H.loc
		if (goal && isturf(there) && there.z == streamed_ground.z && max(abs(streamed_ground.world_x(there) - goal[1]), abs(streamed_ground.world_y(there) - goal[2])) <= PICKUP_REACH)
			far[H] = T ? get_dist(there, T) : 0
	return sortTim(far, /proc/cmp_numeric_asc, TRUE)

/// Has the helicopter take everybody at the pick-up out of the county (rope_rescue.dm). Returns FALSE when nobody is there.
/datum/outbreak_scenario/proc/board()
	var/turf/flare = goal ? streamed_ground.turf_at(goal[1], goal[2]) : null
	var/list/there = at_pickup(flare)
	if (!there.len)
		return FALSE
	rescue = new(world_state, rope_spot(flare, there[1]))
	rescue.story = src
	tell(there, "The helicopter lets a rope down. It takes you up one at a time.")
	rescue.start()
	return TRUE

/// Returns the free tile beside the flare that is nearest to H, for the rope.
/datum/outbreak_scenario/proc/rope_spot(turf/flare, mob/living/human/H)
	. = flare
	var/least = INFINITY
	for (var/turf/T in orange(1, flare))
		var/far = get_dist(T, H) + (T.x != flare.x && T.y != flare.y ? 0.5 : 0)
		if (far < least && !world_state.turf_blocked(T))
			least = far
			. = T

/// The flare that marks the pick-up.
/obj/effect/outbreak_pickup
	name = "signal flare"
	desc = "Its light shows the helicopter where to come down."
	icon = 'icons/obj/lighting.dmi'
	icon_state = "flare-on"
	anchored = TRUE
	should_save = FALSE

/obj/effect/outbreak_pickup/New()
	..()
	overlays += "flare_flame"
	var/image/smoke = image('icons/effects/signal_smoke.dmi', "signal_plume", layer = 6)
	smoke.color = "#ff6a50"
	smoke.appearance_flags = RESET_TRANSFORM
	overlays += smoke
	set_light(7, 1, "#ff8a5c")

/obj/effect/outbreak_copter
	/// Where it hovers instead of following anybody, or null.
	var/tmp/list/hovers = null

#undef SCENARIO_JOIN
#undef SCENARIO_START_REACH
#undef PICKUP_NEAREST
#undef PICKUP_FURTHEST
#undef PICKUP_REACH
#undef PICKUP_WAITS
