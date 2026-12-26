// What goes on in an Outbreak county without the survivors: a helicopter that
// passes over once, noises from far off, and an emergency station on the air.
// The dead follow all the noise, and so may the living.

/// Tiles the dead hear the helicopter, how long it stays, and how it flies.
#define COPTER_REACH 100
#define COPTER_STAYS (4 MINUTES)
#define COPTER_STEP 2
#define COPTER_STEP_TIME 2
/// Tiles a far noise is away, and carries.
#define FAR_NEAREST 70
#define FAR_FURTHEST 130
#define FAR_REACH 70
/// What the emergency station sends on, in kHz, and how often.
#define STATION_FREQUENCY 2182
#define STATION_EVERY (7 MINUTES)
/// Game days before the station falls silent.
#define STATION_DAYS 45

/datum/outbreak
	/// TRUE once the helicopter has been. Kept in the world's record.
	var/copter_been = FALSE
	/// The helicopter over the county now.
	var/obj/effect/outbreak_copter/copter
	var/next_far = 0
	var/next_word = 0
	var/words_sent = 0

/// Runs the events. Called every second.
/datum/outbreak/proc/work_events()
	if (!next_far)
		next_far = world.time + rand(40, 100) MINUTES
		next_word = world.time + 1 MINUTES
	if (world.time > next_word)
		next_word = world.time + STATION_EVERY
		send_word()
	if (settings.events != "yes" || !dead.people.len)
		return
	if (world.time > next_far)
		next_far = world.time + rand(60, 180) MINUTES
		far_noise(pick(dead.people))
	if (!copter_been && !copter && days() >= copter_day())
		var/mob/living/human/H = someone_outside()
		if (H)
			send_copter(H)

/// Returns the game day the helicopter comes.
/datum/outbreak/proc/copter_day()
	return 5 + ground_hash(streamed_ground.source.seed, 1, 3, 130) % 40 / 10

/// Returns someone out of doors, near T when given, or null.
/datum/outbreak/proc/someone_outside(turf/T = null)
	var/list/found = list()
	for (var/mob/living/human/H as anything in dead.people)
		var/area/place = get_area(H)
		if (place?.location != AREA_INSIDE && (!T || get_dist(T, H) <= 90))
			found += H
	return found.len ? pick(found) : null

// ---------------------------------------------------------------- the helicopter

/// Sends the helicopter to H. Returns it.
/datum/outbreak/proc/send_copter(mob/living/human/H)
	var/turf/T = get_turf(H)
	var/way = pick(1, -1)
	SET_WEAK(copter, new /obj/effect/outbreak_copter(locate(clamp(T.x + 100 * way, 10, streamed_ground.width - 10), clamp(T.y + rand(-60, 60), 10, streamed_ground.height - 10), T.z)))
	copter.follow(H)
	copter_been = TRUE
	write_world()
	log_game("Outbreak: the helicopter came for [key_name(H)] on day [round(days())].")
	return copter

/obj/effect/outbreak_copter
	name = "helicopter"
	desc = "It is far too high up to hear you."
	icon = 'icons/obj/vehicles/huey.dmi'
	icon_state = "uh1"
	mouse_opacity = 0
	anchored = TRUE
	density = FALSE
	should_save = FALSE
	plane = ROOF_PLANE
	layer = 21
	pixel_x = -128
	pixel_y = -56
	var/tmp/obj/effect/huey_shadow/shadow // owned
	/// Whom it follows. Let go of when they are gone (SET_WEAK).
	var/tmp/mob/living/human/followed = null
	var/tmp/until = 0
	var/tmp/next_noise = 0
	var/tmp/next_beat = 0
	/// Where it is flying to.
	var/tmp/goal_x = 0
	var/tmp/goal_y = 0
	var/tmp/fly_timer

/obj/effect/outbreak_copter/New()
	..()
	free_view_plane_used(ROOF_PLANE)
	overlays += image(icon, "uh1_tailrotor")
	overlays += image(icon, "uh1_rotor")
	shadow = new(loc)
	until = world.time + COPTER_STAYS
	fly_timer = addtimer(CALLBACK(src, PROC_REF(fly)), COPTER_STEP_TIME, TIMER_STOPPABLE | TIMER_LOOP)

/obj/effect/outbreak_copter/Destroy()
	if (fly_timer)
		deltimer(fly_timer)
		fly_timer = null
	QDEL_NULL(shadow)
	SET_WEAK(followed, null)
	var/datum/outbreak/O = outbreak()
	if (O?.copter == src)
		SET_WEAK_ON(O, copter, null)
	return ..()

/// Makes it circle over H.
/obj/effect/outbreak_copter/proc/follow(mob/living/human/H)
	SET_WEAK(followed, H)
	pick_goal()

/// Picks the next place to fly to: near whom it follows, or away once its time is up.
/obj/effect/outbreak_copter/proc/pick_goal()
	if (hovers)
		goal_x = clamp(hovers[1] + rand(-2, 2), 10, streamed_ground.width - 10)
		goal_y = clamp(hovers[2] + rand(-2, 2), 10, streamed_ground.height - 10)
		return
	if (world.time > until)
		goal_x = x + (x > streamed_ground.width / 2 ? -400 : 400)
		goal_y = y
		return
	var/area/place = followed ? get_area(followed) : null
	if (!followed || followed.stat == DEAD || place?.location == AREA_INSIDE)
		// It lost them. Whoever else shows themselves will do.
		var/mob/living/human/other = outbreak()?.someone_outside(loc)
		if (other)
			SET_WEAK(followed, other)
	var/turf/T = followed ? get_turf(followed) : loc
	goal_x = clamp(T.x + rand(-14, 14), 10, streamed_ground.width - 10)
	goal_y = clamp(T.y + rand(-14, 14), 10, streamed_ground.height - 10)

/// Flies one step, with the noise that goes with it.
/obj/effect/outbreak_copter/proc/fly()
	var/dx = clamp(goal_x - x, -COPTER_STEP, COPTER_STEP)
	var/dy = clamp(goal_y - y, -COPTER_STEP, COPTER_STEP)
	if (!dx && !dy)
		pick_goal()
		return
	var/turf/next = locate(x + dx, y + dy, z)
	if (!next || world.time > until + 45 SECONDS)
		qdel(src)
		return
	dir = abs(goal_x - x) >= abs(goal_y - y) ? (dx > 0 ? EAST : WEST) : (dy > 0 ? NORTH : SOUTH)
	forceMove(next)
	glide_slide(src, dx, dy, COPTER_STEP_TIME)
	shadow.dir = dir
	shadow.forceMove(next)
	glide_slide(shadow, dx, dy, COPTER_STEP_TIME)
	if (world.time > next_beat)
		next_beat = world.time + 26 SECONDS
		playsound(loc, 'sound/effects/aircraft/uh1.ogg', 80, FALSE, 60)
	if (world.time > next_noise)
		next_noise = world.time + 20 SECONDS
		outbreak()?.dead.noise(loc, COPTER_REACH)
		for (var/mob/living/human/H as anything in outbreak()?.dead.people)
			if (get_dist(H, src) <= COPTER_REACH && H.stat == CONSCIOUS && !(H in told))
				told += H
				to_chat(H, SPAN_WARNING("A helicopter is coming from the [weather_bearing(x - H.x, y - H.y)]. The dead for miles around will follow the noise."))

/obj/effect/outbreak_copter
	/// Everyone who has been told of it.
	var/tmp/list/told = list()

// ---------------------------------------------------------------- far noises

/// Something happens far from H, and the dead round there go to see.
/datum/outbreak/proc/far_noise(mob/living/human/H)
	var/turf/T = get_turf(H)
	var/angle = rand(0, 359)
	var/far = rand(FAR_NEAREST, FAR_FURTHEST)
	var/turf/there = locate(clamp(round(T.x + far * cos(angle)), 1, streamed_ground.width), clamp(round(T.y + far * sin(angle)), 1, streamed_ground.height), T.z)
	var/list/kinds = list(
		list("A shot", list('sound/weapons/WW2/explo_distant02.ogg', 'sound/weapons/WW2/explo_distant04.ogg')),
		list("Several shots", list('sound/weapons/WW2/explo_distant06.ogg', 'sound/weapons/WW2/explo_distant08.ogg')),
		list("Someone screams", list('sound/voice/screams/scream1.ogg', 'sound/voice/screams/scream5.ogg')),
		list("A dog barks", list('sound/animals/dog/dogbark1.ogg', 'sound/animals/dog/dogbark2.ogg')))
	var/list/kind = pick(kinds)
	var/file = pick(kind[2])
	dead.noise(there, FAR_REACH)
	for (var/mob/living/human/other as anything in dead.people)
		if (other.stat != CONSCIOUS || other.ear_deaf || get_dist(other, there) > FAR_FURTHEST)
			continue
		other << sound(file, volume = 22)
		to_chat(other, "<i>[kind[1]], far off to the [weather_bearing(there.x - other.x, there.y - other.y)].</i>")
	return there

// ---------------------------------------------------------------- the emergency station

/// Returns what the emergency station says next, or null once it is silent.
/datum/outbreak/proc/station_words()
	if (days() >= STATION_DAYS)
		return null
	var/list/words = list("This is the county emergency station. The time is [clock_time()].")
	if (dead.people.len)
		var/mob/living/human/H = pick(dead.people)
		var/turf/T = get_turf(H)
		var/datum/ground_source/outbreak/county = streamed_ground.source
		words += "Weather for [county.place_name(T.x, T.y)]: [weather_forecast_line(T)]"
	var/last = power_day()
	if (!isnull(last))
		if (days() >= last)
			words += "Power is out across the county. Do not wait for it to come back."
		else if (days() >= last - 2)
			words += "The power station is running without its crew. Expect the lights to go out within two days."
	if (!mains_water())
		words += "The water works have stopped. Boil what you take from rivers."
	if (settings.events == "yes" && !copter_been && days() >= copter_day() - 1)
		words += "Aircraft are expected over the county. Stay indoors while you hear them."
	words += pick("Stay quiet, and stay out of the towns after dark.", "Do not approach the sick. Do not let them bite you.", "Do not burn anything indoors.", "If you can hear this, stay where you are.", "This message repeats.")
	return jointext(words, " ")

/// Puts the emergency station on the air once.
/datum/outbreak/proc/send_word()
	var/words = station_words()
	if (!words)
		return
	words_sent++
	global_broadcast(STATION_FREQUENCY, words)

/// Tells who looks at a radio where to find the emergency station.
/proc/outbreak_radio_words(mob/user)
	if (streamed_ground && outbreak())
		to_chat(user, "A sticker on it says: Emergencies, [STATION_FREQUENCY] kHz.")

#undef COPTER_REACH
#undef COPTER_STAYS
#undef COPTER_STEP
#undef COPTER_STEP_TIME
#undef FAR_NEAREST
#undef FAR_FURTHEST
#undef FAR_REACH
#undef STATION_FREQUENCY
#undef STATION_EVERY
#undef STATION_DAYS
