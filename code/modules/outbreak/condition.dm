// How a survivor is holding up: panic, stress, boredom, tiredness, sore
// muscles, load and the cold. One pass a second for everybody who is awake in
// the world. What it does to them goes through three small hooks: skills
// (outbreak_skill_share()), pace (outbreak_drag()) and mood
// (outbreak_mood_parts()).
//
// The figures are for a game day of two real hours: somebody who works all day
// is tired after about a day and a quarter and rested after five minutes in a
// bed.

/// Seconds awake until somebody is as tired as can be, and asleep until they are rested.
#define TIRED_IN 9000
#define RESTED_IN 300
/// Seconds until the worst soreness is gone, awake and asleep.
#define SORE_FOR 2400
#define SORE_ASLEEP 420
/// Seconds without anything to do until somebody is bored stiff.
#define BORED_IN 4500
/// What an ordinary person carries before it slows them, in points of outbreak_weight().
#define LOAD_USUAL 46

/// Everyone's condition. Called every second.
/datum/outbreak/proc/work_condition()
	for (var/mob/living/human/H as anything in dead.people)
		if (H.survivor)
			H.outbreak_feel()
			if (TICK_USAGE_REAL > 70)
				sleep(world.tick_lag)

/// One second of this person's life.
/mob/living/human/proc/outbreak_feel()
	var/datum/outbreak_survivor/S = survivor
	if (stat == DEAD)
		return
	var/datum/outbreak/O = outbreak()
	var/asleep = sleeping || stat == UNCONSCIOUS
	var/turf/T = get_turf(src)
	var/area/A = T?.loc
	var/outside = A && A.location == AREA_OUTSIDE && !storey_of(src)
	if (T != S.stood_on)
		S.stood_on = T
		S.walked_at = world.time
	if (world.time >= S.next_load)
		S.next_load = world.time + 4 SECONDS
		S.load = outbreak_carried() / outbreak_can_carry()
	if (world.time >= S.next_trait)
		S.next_trait = world.time + 1 MINUTE
		outbreak_change_traits()
	if (asleep)
		outbreak_sleep(S, O)
	else
		outbreak_awake(S, O, T, outside)
	S.sore = max(0, S.sore - 100 / (asleep ? SORE_ASLEEP : SORE_FOR) / (S.has("Slow healer") ? 2 : 1))
	if (S.has("Fast healer") && prob(asleep ? 40 : 15))
		heal_overall_damage(0.2, 0.1)
	outbreak_catch_cold(S, asleep)
	S.drag = outbreak_slowness(S)
	outbreak_show_condition()

/// A second awake.
/mob/living/human/proc/outbreak_awake(datum/outbreak_survivor/S, datum/outbreak/O, turf/T, outside)
	// Panic: how many of the dead one sees, and how near.
	var/fear = 0
	S.seen_dead = 0
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in O.dead.walkers)
		var/far = get_dist(src, Z)
		if (far > 10 || Z.stat == DEAD || !outbreak_sees_who(src, Z))
			continue
		S.seen_dead++
		fear += far <= 2 ? 26 : (far <= 5 ? 15 : 8)
	// Whoever has put down many is harder to frighten.
	fear *= 1 - min(0.6, S.kills / 500)
	if (S.has("Brave"))
		fear *= 0.35
	if (S.has("Cowardly"))
		fear *= 2
	if (S.has("Steady nerves"))
		fear = 0
	if (S.has("Fear of open places") && outside)
		fear += outbreak_near_wall(T) ? 10 : 45
	else if (S.has("Fear of small rooms") && !outside)
		fear += 40
	var/bodies = 0
	for (var/obj/structure/outbreak_body/B in range(4, T))
		bodies++
	if (S.has("Fear of blood") && (bodies || outbreak_bleeding()))
		fear += 45
	fear = min(100, fear)
	if (fear > S.panic)
		S.panic = min(fear, S.panic + 12)
		if (S.panic >= 60 && world.time > S.next_warning)
			S.next_warning = world.time + 1 MINUTE
			to_chat(src, SPAN_DANGER(pick("Your heart is hammering.", "Your hands won't stop shaking.", "You can hardly think.")))
	else
		S.panic = max(fear, S.panic - 2)
	if (S.has("Keen ears"))
		outbreak_listen(S, O)

	// Stress: what does not let go of them.
	var/strain = -0.012
	if (S.panic > 40)
		strain += 0.06
	if (bodies && !S.has("Used to death"))
		strain += min(0.05, bodies * 0.015)
	if (S.has("Smoker"))
		var/obj/item/clothing/mask/smokable/smoke = wear_mask
		if (istype(smoke) && smoke.lit)
			S.smoked_at = ground_minute()
			strain -= 0.5
		else if (ground_minute() - S.smoked_at > 60)
			strain += 0.025
	S.stress = clamp(S.stress + strain, 0, 100)

	// Boredom: standing about indoors.
	var/dull = -0.03
	if (!outside && S.panic < 10 && world.time - S.walked_at > 30 SECONDS)
		dull = 100 / BORED_IN * (S.has("Easily bored") ? 2 : 1)
	else if (!outside)
		dull = -0.01
	S.boredom = clamp(S.boredom + dull, 0, 100)

	// Tiredness.
	if (O.settings.sleep == "no")
		S.tired = 0
		return
	var/toll = 100 / TIRED_IN
	if (S.has("Sleepyhead"))
		toll *= 1.33
	if (S.has("Light sleeper"))
		toll *= 0.67
	if (m_intent == "run" && world.time - S.walked_at < 2 SECONDS)
		toll *= 1.6
	else if (buckled && S.tired > 30)
		toll *= 0.3 // Sitting down puts it off.
	if (reagents?.has_reagent("coffee"))
		toll = -0.08
	var/before = S.tired
	S.tired = clamp(S.tired + toll, 0, 100)
	if (before < 60 && S.tired >= 60)
		to_chat(src, SPAN_WARNING("You are getting tired. Find a bed behind a door that locks."))
	else if (before < 85 && S.tired >= 85)
		to_chat(src, SPAN_DANGER("You can hardly keep your eyes open."))
	if (S.tired >= 95 && S.panic < 30 && prob(1))
		to_chat(src, SPAN_DANGER("You nod off on your feet."))
		Sleeping(6)

/// A second asleep.
/mob/living/human/proc/outbreak_sleep(datum/outbreak_survivor/S, datum/outbreak/O)
	var/good = 100 / RESTED_IN
	var/obj/structure/bed/bed = storey_locate(/obj/structure/bed, loc, src)
	if (!bed)
		good *= 0.6
	else if (istype(bed, /obj/structure/bed/chair))
		good *= 0.75 // A car seat will do for a night.
	var/area/around = get_area(src)
	if (around?.location == AREA_OUTSIDE && !(locate(/obj/roof) in loc)) // any storey: a roof or a canopy
		good *= 0.75
	if (S.has("Restless sleeper"))
		good *= 0.5
	S.panic = max(0, S.panic - 3)
	S.stress = max(0, S.stress - 0.12)
	S.boredom = max(0, S.boredom - 0.1)
	S.tired = max(0, S.tired - good)
	if (!inducedSSD)
		S.dreamt = FALSE
		return
	if (!S.dreamt)
		S.dreamt = TRUE
		if (outbreak_disturbed(S, O))
			return
	if (S.has("Light sleeper"))
		for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in O.dead.walkers)
			if (get_dist(src, Z) <= 7 && Z.stat != DEAD)
				outbreak_wake(SPAN_DANGER("Something is moving out there. You are awake at once."))
				return
	if (S.tired <= 0)
		outbreak_wake(SPAN_NOTICE("You wake up rested."))

/// Wakes them from an Outbreak sleep.
/mob/living/human/proc/outbreak_wake(text)
	if (!inducedSSD)
		return
	survivor?.dreamt = FALSE
	finish_wake_up()
	to_chat(src, text)

/// Lets a night go wrong now and then: a bad dream, or one of the dead in a house that stands open. Returns TRUE when it woke them.
/mob/living/human/proc/outbreak_disturbed(datum/outbreak_survivor/S, datum/outbreak/O)
	if (prob(S.has("Bad dreams") ? 35 : (S.stress > 60 ? 15 : 4)))
		S.panic = 80
		S.stress = min(100, S.stress + 8)
		outbreak_wake(SPAN_DANGER("You wake up screaming. It was only a dream."))
		outbreak_noise(src, 8)
		return TRUE
	if (!prob(6) || O.dead.still)
		return FALSE
	// Only where it could have walked in.
	var/turf/way_in = outbreak_open_door()
	if (!way_in)
		return FALSE
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = O.dead.make(way_in)
	if (!Z)
		return FALSE
	Z.notice(src)
	outbreak_wake(SPAN_DANGER("<b>A floorboard creaks. Something is in the house.</b>"))
	return TRUE

/// Returns a tile just inside a door that stands open, or a window without glass or boards, that leads outdoors near this person. Null when the house is shut.
/mob/living/human/proc/outbreak_open_door()
	if (storey_of(src))
		return null
	for (var/turf/T in range(8, src))
		if (T.density || !istype(T.loc, /area) || get_dist(T, src) < 3)
			continue
		var/open = FALSE
		var/obj/structure/simple_door/D = storey_locate(/obj/structure/simple_door, T, src)
		if (D)
			open = !D.density
		else if (storey_locate(/obj/structure/window_frame, T, src))
			open = !(storey_locate(/obj/structure/window, T, src))
		if (!open || boards_over(T))
			continue
		var/inside = null
		var/outdoors = FALSE
		for (var/way in list(NORTH, SOUTH, EAST, WEST))
			var/turf/N = get_step(T, way)
			var/area/A = N?.loc
			if (!A || N.density)
				continue
			if (A.location == AREA_OUTSIDE)
				outdoors = TRUE
			else
				inside = N
		if (outdoors && inside)
			return inside
	return null

/// Tells someone with keen ears where the dead they cannot see come from.
/mob/living/human/proc/outbreak_listen(datum/outbreak_survivor/S, datum/outbreak/O)
	if (S.seen_dead || world.time < S.next_warning || ear_deaf)
		return
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in O.dead.walkers)
		if (Z.stat != DEAD && get_dist(src, Z) <= 12 && Z.pose != WALKER_LYING)
			S.next_warning = world.time + 25 SECONDS
			to_chat(src, SPAN_WARNING("You hear shuffling to the [dir2text(get_dir(src, Z))]."))
			return

/// Returns TRUE when a wall or a tree is within two tiles of T.
/proc/outbreak_near_wall(turf/T)
	for (var/turf/near in range(2, T))
		if (near.density || near.opacity)
			return TRUE
	return FALSE

/// Returns TRUE when an open wound is bleeding.
/mob/living/human/proc/outbreak_bleeding()
	for (var/obj/item/organ/external/part in organs)
		if (part.status & ORGAN_BLEEDING)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- load and pace

/// Returns how much I and what is in it weigh on someone, in points: a hammer is 3, a rifle 5.
/proc/outbreak_weight(obj/item/I)
	. = I.w_class
	if (istype(I, /obj/item/stack))
		var/obj/item/stack/S = I
		if (S.max_amount > 1)
			. *= 0.4 + 0.6 * S.amount / S.max_amount
		if (istype(S, /obj/item/stack/material/iron) || istype(S, /obj/item/stack/material/steel) || istype(S, /obj/item/stack/material/lead))
			. *= 3
		else if (istype(S, /obj/item/stack/material/wood))
			. *= 2
	for (var/obj/item/inside in I)
		. += outbreak_weight(inside)

/// Returns what this person carries. Clothes they wear count for a third, for they hang on the whole body.
/mob/living/human/proc/outbreak_carried()
	. = 0
	for (var/obj/item/I in contents)
		if (istype(I, /obj/item/organ) || I.nodrop)
			continue
		var/weight = outbreak_weight(I)
		if (I == wear_suit || I == w_uniform || I == shoes || I == head || I == gloves || I == wear_mask)
			weight -= I.w_class * 0.67
		else if (I == back)
			weight *= 0.75 // A bag on the back is the best way to carry things.
		. += weight

/// Returns what this person can carry before it slows them.
/mob/living/human/proc/outbreak_can_carry()
	. = LOAD_USUAL * (0.7 + 0.05 * outbreak_level("strength") + 0.3)
	if (survivor.has("Pack mule"))
		. *= 1.33
	if (survivor.has("Badly packed"))
		. *= 0.67
	if (survivor.has("Weak"))
		. *= 0.85

/// Works out how much slower all of it makes them, in the units of movement_delay().
/mob/living/human/proc/outbreak_slowness(datum/outbreak_survivor/S)
	. = 0
	if (S.load > 1)
		. += min(3, (S.load - 1) * 4)
	if (S.tired > 70)
		. += (S.tired - 70) / 40
	if (S.has("Heavy"))
		. += 0.25
	if (istype(wear_suit) && wear_suit.w_class >= ITEM_SIZE_LARGE && !wear_suit.slowdown)
		. += 0.2 // A thick coat over everything.
	if (!shoes && !storey_of(src) && isturf(loc) && !istype(loc, /turf/floor/carpet))
		. += 0.3
	if (S.has("Thrill seeker") && S.panic >= 50)
		. -= 0.6

/// Hook of movement_delay(): how much slower, or faster below 0, this person is.
/mob/living/human/proc/outbreak_drag()
	return survivor ? survivor.drag : 0

/// Makes arms sore from swinging W.
/mob/living/human/proc/outbreak_swing(obj/item/W)
	if (!survivor)
		return
	var/strain = (W ? 0.35 * W.w_class : 0.5) * (1 - 0.06 * outbreak_level("strength")) * (1 - 0.03 * outbreak_level("swords"))
	survivor.sore = min(100, survivor.sore + max(0.1, strain))
	survivor.tired = min(100, survivor.tired + 0.03)

// ---------------------------------------------------------------- mood, colds, sleep

/// Adds what stress and boredom do to where mood settles.
/mob/living/human/proc/outbreak_mood_parts(list/parts)
	if (!survivor)
		return
	if (survivor.stress >= 25)
		parts["stress"] = -round(survivor.stress / 5)
	if (survivor.boredom >= 40)
		parts["boredom"] = -round((survivor.boredom - 20) / 8)
	if (survivor.tired >= 60)
		parts["tiredness"] = -round((survivor.tired - 40) / 6)

/// Whatever lifts the mood (music, a game, a smoke, a good meal) takes the edge off stress and boredom.
/mob/living/human/proc/outbreak_cheered(amount)
	if (!survivor || amount <= 0)
		return
	survivor.boredom = max(0, survivor.boredom - amount * 2)
	survivor.stress = max(0, survivor.stress - amount)

/// Being wet and cold for long gives them a cold, whose cough the dead hear.
/mob/living/human/proc/outbreak_catch_cold(datum/outbreak_survivor/S, asleep)
	if (disease || cold_wetness < 0.3)
		S.chill = max(0, S.chill - 0.1)
		return
	S.chill += bodytemperature < 308 ? 0.25 : 0.06
	if (S.chill < 100)
		return
	S.chill = 0
	if (find_trait("Strong Immune System") && prob(70))
		return
	to_chat(src, SPAN_WARNING("Your throat is sore. You have caught a cold."))
	disease = TRUE
	disease_type = "flu"
	disease_progression = 0
	disease_treatment = 0

/// Returns why this person cannot lie down to sleep now in an Outbreak world, or null.
/mob/living/human/proc/outbreak_sleep_problem()
	if (!survivor)
		return null
	if (survivor.panic >= 30)
		return "You are far too frightened to sleep."
	if (survivor.tired < 15)
		return "You are not tired."
	return null

/// Lets somebody nobody can wake otherwise be woken by a blow.
/mob/living/human/proc/outbreak_struck()
	if (survivor && inducedSSD)
		outbreak_wake(SPAN_DANGER("<b>Something has hold of you!</b>"))

// ---------------------------------------------------------------- on screen

/// Returns what is wrong with this person now, the worst first: a list of list(words, how bad from 1 to 3).
/mob/living/human/proc/outbreak_conditions()
	var/datum/outbreak_survivor/S = survivor
	. = list()
	if (outbreak_bleeding())
		. += list(list("Bleeding", 3))
	. += outbreak_step(S.panic, list("Uneasy", "Panicking", "Terrified"), 15, 45, 75)
	. += outbreak_step(S.tired, list("Tired", "Very tired", "Exhausted"), 50, 70, 88)
	. += outbreak_step(halloss + getBruteLoss() * 0.5, list("In pain", "In bad pain", "In agony"), 20, 45, 75)
	. += outbreak_step(100 - 100 * nutrition / max(1, max_nutrition), list("Hungry", "Very hungry", "Starving"), 65, 82, 95)
	. += outbreak_step(100 - water / 4, list("Thirsty", "Very thirsty", "Parched"), 55, 75, 88)
	. += outbreak_step((S.load - 1) * 100, list("Heavy load", "Very heavy load", "Overloaded"), 1, 25, 50)
	. += outbreak_step(310 - bodytemperature, list("Chilly", "Cold", "Freezing"), 3, 8, 18)
	. += outbreak_step(bodytemperature - 310, list("Warm", "Hot", "Overheating"), 4, 9, 16)
	. += outbreak_step(cold_wetness * 100, list("Damp", "Wet", "Soaked"), 15, 45, 80)
	. += outbreak_step(S.stress, list("On edge", "Stressed", "At breaking point"), 25, 50, 80)
	. += outbreak_step(S.sore, list("Sore arms", "Aching arms", "Arms on fire"), 25, 50, 80)
	. += outbreak_step(S.boredom, list("Bored", "Very bored", "Bored stiff"), 40, 65, 90)
	if (disease)
		. += list(list(disease_type == "flu" ? "Has a cold" : "Ill", 2))
	if (slurring)
		. += list(list("Drunk", 1))
	// The worst first, and otherwise in the order above.
	var/list/sorted = list()
	for (var/bad in list(3, 2, 1))
		for (var/list/one in .)
			if (one[2] == bad)
				sorted += list(one)
	return sorted

/// Returns list(list(words, step)) for value, or an empty list below the first step.
/proc/outbreak_step(value, list/words, first, second, third)
	if (value < first)
		return list()
	var/step = value >= third ? 3 : (value >= second ? 2 : 1)
	return list(list(words[step], step))

/// The words at the left edge of the map that say how a survivor is holding up. Click them for the survivor sheet.
/obj/screen/outbreak_condition
	name = "condition"
	desc = "How you are holding up. Click for your survivor sheet."
	icon = null
	screen_loc = "WEST:6,CENTER-2"
	maptext_width = 160
	maptext_height = 128
	mouse_opacity = 1
	plane = HUD_PLANE
	layer = HUD_LAYER

/obj/screen/outbreak_condition/Click()
	var/mob/living/human/H = usr
	if (istype(H))
		H.outbreak_sheet()
	return TRUE

/mob/living/human/var/tmp/obj/screen/outbreak_condition/outbreak_words = null // owned

/// Brings the words on the screen up to date.
/mob/living/human/proc/outbreak_show_condition()
	if (!client)
		return
	if (!outbreak_words)
		outbreak_words = new
	if (!(outbreak_words in client.screen))
		client.screen += outbreak_words
	var/list/lines = list()
	var/story = outbreak()?.scenario?.screen_line(src)
	if (story)
		lines += "<span style='color:#a8d8ff'>[story]</span>"
	for (var/list/one in outbreak_conditions())
		if (lines.len >= 7)
			break
		var/colour = one[2] == 3 ? "#ff9a8a" : (one[2] == 2 ? "#ffd27a" : "#ffffff")
		lines += "<span style='color:[colour]'>[one[1]][one[2] == 3 ? "!" : ""]</span>"
	var/text = lines.len ? "<span style='font-family:Arial;font-size:8pt;-dm-text-outline:1px #000000;vertical-align:top'>[jointext(lines, "<br>")]</span>" : ""
	if (outbreak_words.maptext != text)
		outbreak_words.maptext = text

#undef TIRED_IN
#undef RESTED_IN
#undef SORE_FOR
#undef SORE_ASLEEP
#undef BORED_IN
#undef LOAD_USUAL
