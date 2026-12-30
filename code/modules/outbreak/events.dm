// What goes on in an Outbreak county without the survivors: a helicopter that
// passes over once, noises from far off, and an emergency station on the air.
// The dead follow all the noise, and so may the living.

/// Tiles the dead hear the helicopter, how long it stays, and how it flies.
#define COPTER_REACH 100
#define COPTER_STAYS (4 MINUTES)
#define COPTER_STEP 2
#define COPTER_STEP_TIME 2
#define COPTER_TURN 16 // degrees it turns in a step at most
#define COPTER_TRAILS 0.8 // how much longer a step is drawn than it takes, in deciseconds
#define COPTER_DRIFT 16 // how long it takes to drift a tile while it hovers, in deciseconds
#define COPTER_GETS_AWAY 8 // steps it takes to get up speed when it leaves
#define COPTER_HIGH 144 // pixels it flies over the ground in a tilted view, over the roof of a house of two storeys
#define COPTER_LOW 100 // and where it hovers to pick people up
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
	work_npc_encounters()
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
	var/hwx = streamed_ground.world_x(T)
	var/hwy = streamed_ground.world_y(T)
	var/cx = clamp(hwx + 100 * way, 10, streamed_ground.width - 10)
	var/cy = clamp(hwy + rand(-60, 60), 10, streamed_ground.height - 10)
	if (streamed_ground.use_bubble_atlas && streamed_ground.atlas && T)
		var/datum/atlas_bubble/TB = streamed_ground.atlas.bubble_at_phys_tile(T.x, T.y)
		if (TB)
			if (hwx + 100 * way < TB.log_x1 + 4 || hwx + 100 * way > TB.log_x2 - 4)
				way = -way
			cx = clamp(hwx + 100 * way, max(10, TB.log_x1 + 4), min(streamed_ground.width - 10, TB.log_x2 - 4))
			cy = clamp(hwy + rand(-60, 60), max(10, TB.log_y1 + 4), min(streamed_ground.height - 10, TB.log_y2 - 4))
	var/turf/start_t = streamed_ground.turf_at(cx, cy, TRUE)
	if (!start_t)
		start_t = T
	SET_WEAK(copter, new /obj/effect/outbreak_copter(start_t))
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
	animate_movement = NO_STEPS // glide_to() draws every step
	/// Where it is, in tiles and parts of one: between two tiles its picture stands off the nearer one, so that it flies straight.
	var/tmp/true_x = 0
	var/tmp/true_y = 0
	/// How many pixels east and north of there it was drawn when its last slide began, when that was, and for how long it runs.
	var/tmp/list/slide = null
	var/tmp/obj/effect/huey_shadow/shadow // owned
	/// Whom it follows. Let go of when they are gone (SET_WEAK).
	var/tmp/mob/living/human/followed = null
	var/tmp/until = 0
	var/tmp/next_noise = 0
	var/tmp/next_beat = 0
	/// Where it is flying to.
	var/tmp/goal_x = 0
	var/tmp/goal_y = 0
	/// Which way its nose points, in degrees clockwise from north. Its flat picture faces south and is turned that way.
	var/tmp/heading = 180
	/// Where on its circle round whom it follows it goes next, in degrees anticlockwise from east.
	var/tmp/circling = 0
	/// When it drifts next while it hovers, or flies the next of the steps that are slower than the rest.
	var/tmp/next_drift = 0
	/// TRUE while it keeps still over the very place it hovers at, with its side to the north, for a rope.
	var/tmp/holding = FALSE
	/// Which way its nose points then: 90 or 270.
	var/tmp/hold_heading = 90
	/// How many steps it has flown since it left with the people it picked up, or null.
	var/tmp/left_for = null
	var/tmp/fly_timer

/obj/effect/outbreak_copter/New()
	..()
	free_view_plane_used(ROOF_PLANE)
	overlays += image(icon, "uh1_tailrotor")
	overlays += image(icon, "uh1_rotor")
	shadow = new(loc)
	shadow.animate_movement = NO_STEPS
	true_x = x
	true_y = y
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
	circling = arctan(x - H.x, y - H.y)
	pick_goal()
	heading = arctan(goal_y - y, goal_x - x)
	show_heading(0)

/// Picks the next place to fly to: near whom it follows, or away once its time is up.
/obj/effect/outbreak_copter/proc/pick_goal()
	var/off_x = streamed_ground ? (x - streamed_ground.world_x(src)) : 0
	var/off_y = streamed_ground ? (y - streamed_ground.world_y(src)) : 0
	if (holding)
		var/turf/HT = streamed_ground ? streamed_ground.turf_at(hovers[1], hovers[2], TRUE) : locate(hovers[1], hovers[2], z)
		goal_x = HT ? HT.x : (hovers[1] + off_x)
		goal_y = HT ? HT.y : (hovers[2] + off_y)
		return
	if (hovers)
		var/turf/HT = streamed_ground ? streamed_ground.turf_at(hovers[1], hovers[2], TRUE) : locate(hovers[1], hovers[2], z)
		var/toff_x = HT ? (HT.x - hovers[1]) : off_x
		var/toff_y = HT ? (HT.y - hovers[2]) : off_y
		var/hwx = clamp(hovers[1] + rand(-2, 2), 10, streamed_ground.width - 10)
		var/hwy = clamp(hovers[2] + rand(-2, 2), 10, streamed_ground.height - 10)
		goal_x = hwx + toff_x
		goal_y = hwy + toff_y
		return
	if (world.time > until)
		var/cur_wx = x - off_x
		goal_x = x + (cur_wx > streamed_ground.width / 2 ? -400 : 400)
		goal_y = y
		return
	var/area/place = followed ? get_area(followed) : null
	if (!followed || followed.stat == DEAD || place?.location == AREA_INSIDE)
		// It lost them. Whoever else shows themselves will do.
		var/mob/living/human/other = outbreak()?.someone_outside(loc)
		if (other)
			SET_WEAK(followed, other)
	var/turf/T = followed ? get_turf(followed) : loc
	if (T && streamed_ground && streamed_ground.use_bubble_atlas && streamed_ground.atlas)
		var/datum/atlas_bubble/TB = streamed_ground.atlas.bubble_at_phys_tile(T.x, T.y)
		var/datum/atlas_bubble/SB = streamed_ground.atlas.bubble_at_phys_tile(x, y)
		if (TB && SB != TB)
			var/cur_wx = streamed_ground.world_x(src)
			var/cur_wy = streamed_ground.world_y(src)
			var/ewx = clamp(cur_wx, TB.log_x1 + 2, TB.log_x2 - 2)
			var/ewy = clamp(cur_wy, TB.log_y1 + 2, TB.log_y2 - 2)
			var/turf/ET = locate(ewx + TB.off_x, ewy + TB.off_y, T.z)
			if (ET)
				forceMove(ET)
				shadow?.forceMove(ET)
				true_x = ET.x
				true_y = ET.y
				slide = null
	var/twx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/twy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/toff_x = T.x - twx
	var/toff_y = T.y - twy
	circling = (circling + rand(35, 65)) % 360
	var/wide = rand(5, 12)
	var/gwx = clamp(round(twx + wide * cos(circling), 1), 10, streamed_ground.width - 10)
	var/gwy = clamp(round(twy + wide * sin(circling), 1), 10, streamed_ground.height - 10)
	if (T && streamed_ground && streamed_ground.use_bubble_atlas && streamed_ground.atlas)
		var/datum/atlas_bubble/TB2 = streamed_ground.atlas.bubble_at_phys_tile(T.x, T.y)
		if (TB2)
			gwx = clamp(gwx, TB2.log_x1 + 2, TB2.log_x2 - 2)
			gwy = clamp(gwy, TB2.log_y1 + 2, TB2.log_y2 - 2)
	goal_x = gwx + toff_x
	goal_y = gwy + toff_y

/// Flies one step, with the noise that goes with it.
/obj/effect/outbreak_copter/proc/fly()
	sound_off()
	// Put somewhere else by others.
	if (round(true_x, 1) != x || round(true_y, 1) != y)
		true_x = x
		true_y = y
		slide = null
	var/far = max(abs(goal_x - true_x), abs(goal_y - true_y))
	if (!far)
		if (holding)
			turn_towards(hold_heading, COPTER_STEP_TIME)
		else
			pick_goal()
		return
	var/leaves = !isnull(left_for)
	var/drifts = hovers && !holding && far <= 4
	if ((drifts || holding || leaves) && world.time < next_drift)
		return
	var/step = min(far, drifts || (hovers && far <= 10) || (leaves && left_for < COPTER_GETS_AWAY) ? 1 : COPTER_STEP)
	var/dx = (goal_x - true_x) * step / far
	var/dy = (goal_y - true_y) * step / far
	var/nx = round(true_x + dx, 1)
	var/ny = round(true_y + dy, 1)
	var/turf/next
	if (!leaves && world.time <= until && streamed_ground)
		if (streamed_ground.use_bubble_atlas && streamed_ground.atlas)
			var/datum/atlas_bubble/SB = streamed_ground.atlas.bubble_at_phys_tile(x, y)
			if (SB)
				var/px1 = SB.phys_cx1 * GROUND_SQUARE + 2
				var/py1 = SB.phys_cy1 * GROUND_SQUARE + 2
				var/px2 = (SB.phys_cx2 + 1) * GROUND_SQUARE - 1
				var/py2 = (SB.phys_cy2 + 1) * GROUND_SQUARE - 1
				next = locate(clamp(nx, px1, px2), clamp(ny, py1, py2), z)
			else
				next = locate(nx, ny, z)
		else
			next = streamed_ground.turf_at(nx, ny, TRUE)
	else
		next = locate(nx, ny, z)
	if (!next || world.time > until + 45 SECONDS)
		qdel(src)
		return
	var/time = drifts ? COPTER_DRIFT : COPTER_STEP_TIME
	if ((holding && far <= 3) || (leaves && left_for < 3))
		time *= 2
	if (leaves)
		left_for++
	next_drift = world.time + time
	var/way = arctan(goal_y - true_y, goal_x - true_x)
	glide_to(next, dx, dy, time)
	if (!drifts)
		turn_towards(holding && far <= 10 ? hold_heading : way, time)
	free_views_show(src)

// Each step's slide begins where the last one has got to and runs a little longer than the step, so that it neither stops nor jumps
// between two steps, whether the next one comes early or late.
/// Moves it by dx, dy tiles, which brings it nearest to next, and draws it sliding there over time.
/obj/effect/outbreak_copter/proc/glide_to(turf/next, dx, dy, time)
	var/lag_x = -dx * world.icon_size
	var/lag_y = -dy * world.icon_size
	if (slide)
		var/left = max(0, 1 - slide_elapsed(slide[3], slide[4]) / slide[5])
		lag_x += slide[1] * left
		lag_y += slide[2] * left
	true_x += dx
	true_y += dy
	time += COPTER_TRAILS
	slide = list(lag_x, lag_y, world.time, world.timeofday, time)
	var/was_x = x * world.icon_size + pixel_x
	var/was_y = y * world.icon_size + pixel_y
	forceMove(next)
	shadow.forceMove(next)
	for (var/atom/movable/A as anything in list(src, shadow))
		var/rest_x = initial(A.pixel_x) + (true_x - x) * world.icon_size
		var/rest_y = initial(A.pixel_y) + (true_y - y) * world.icon_size
		A.pixel_x = rest_x + lag_x
		A.pixel_y = rest_y + lag_y
		animate(A, pixel_x = rest_x, pixel_y = rest_y, time = time)
	for (var/client/C in clients)
		C.free_view?.straight_glide(src, x * world.icon_size + pixel_x - was_x, y * world.icon_size + pixel_y - was_y, lag_x, lag_y, time)

/// Turns its nose towards way, as far as it can in time.
/obj/effect/outbreak_copter/proc/turn_towards(way, time)
	var/off = map_turn_fold(way - heading)
	if (!off)
		return
	off = clamp(off, -COPTER_TURN, COPTER_TURN)
	heading = map_turn_angle_norm(heading + off)
	show_heading(time, off)

/// Makes it stay over logical county coordinates x, y.
/obj/effect/outbreak_copter/proc/hover(x, y)
	if (streamed_ground)
		var/turf/HT = streamed_ground.turf_at(x, y, TRUE)
		if (HT && streamed_ground.use_bubble_atlas && streamed_ground.atlas)
			var/datum/atlas_bubble/HB = streamed_ground.atlas.bubble_at_phys_tile(HT.x, HT.y)
			var/datum/atlas_bubble/SB = streamed_ground.atlas.bubble_at_phys_tile(src.x, src.y)
			if (HB && SB != HB)
				var/cur_wx = streamed_ground.world_x(src)
				var/cur_wy = streamed_ground.world_y(src)
				var/ewx = clamp(cur_wx, HB.log_x1 + 2, HB.log_x2 - 2)
				var/ewy = clamp(cur_wy, HB.log_y1 + 2, HB.log_y2 - 2)
				var/turf/ET = locate(ewx + HB.off_x, ewy + HB.off_y, HT.z)
				if (ET)
					forceMove(ET)
					shadow?.forceMove(ET)
					true_x = ET.x
					true_y = ET.y
					slide = null
	SET_WEAK(followed, null)
	hovers = list(x, y)
	until = max(until, world.time + COPTER_STAYS)
	pick_goal()

/// Makes it keep still right over T, for a rope.
/obj/effect/outbreak_copter/proc/hold_over(turf/T)
	var/twx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/twy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/way = twx - (streamed_ground ? streamed_ground.world_x(src) : x)
	if (!holding || abs(way) > 3)
		holding = TRUE
		hold_heading = (abs(way) > 3 ? way < 0 : sin(heading) < 0) ? 270 : 90 // from afar it arrives nose first
	hover(twx, twy)

/// Returns whether it does.
/obj/effect/outbreak_copter/proc/holds_still()
	var/off_x = streamed_ground ? (x - streamed_ground.world_x(src)) : 0
	var/off_y = streamed_ground ? (y - streamed_ground.world_y(src)) : 0
	var/hx = hovers[1] + off_x
	var/hy = hovers[2] + off_y
	return holding && true_x == hx && true_y == hy && x == hx && y == hy && heading == hold_heading && world.time >= next_drift

/// Makes it fly off the way its nose points, as low as it hovered, until it is over the edge of the map or has been gone for a while.
/obj/effect/outbreak_copter/proc/fly_off()
	goal_x = x + (hold_heading > 180 ? -400 : 400)
	goal_y = y
	hovers = null
	holding = FALSE
	left_for = 0
	until = world.time

/// Turns it and its shadow by degrees to the way its nose points now, in time.
/obj/effect/outbreak_copter/proc/show_heading(time, degrees = 0)
	var/matrix/M = matrix()
	M.Turn(heading - 180)
	animate(src, transform = M, time = time, flags = ANIMATION_PARALLEL)
	animate(shadow, transform = M, time = time, flags = ANIMATION_PARALLEL)
	for (var/client/C in clients)
		C.free_view?.turn_model(src, degrees, time, ANIMATION_PARALLEL)

/obj/effect/outbreak_copter/view_flies()
	return hovers || !isnull(left_for) ? COPTER_LOW : COPTER_HIGH

/obj/effect/outbreak_copter/view_overhead()
	return TRUE

/obj/effect/outbreak_copter/tilt_own_model()
	return list('icons/effects/tilt_helicopter.dmi', "huey", null, 96)

// The rest of its offset is where between two tiles it is.
/obj/effect/outbreak_copter/tilt_model_place()
	return list(initial(pixel_x), initial(pixel_y))

/obj/effect/outbreak_copter/tilt_over()
	return "huey_rotor"

/// Makes the noise it makes at every step, which the dead come after, and tells people of it the first time.
/obj/effect/outbreak_copter/proc/sound_off()
	if (world.time > next_beat)
		next_beat = world.time + 26 SECONDS
		playsound(loc, "sound/effects/aircraft/uh1.ogg", 80, FALSE, 60)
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
	var/hwx = streamed_ground.world_x(T)
	var/hwy = streamed_ground.world_y(T)
	var/nx = clamp(round(hwx + far * cos(angle)), 1, streamed_ground.width)
	var/ny = clamp(round(hwy + far * sin(angle)), 1, streamed_ground.height)
	var/turf/there = streamed_ground.turf_at(nx, ny, TRUE)
	var/list/kinds = list(
		list("A shot", list('sound/weapons/WW2/explo_distant02.ogg', 'sound/weapons/WW2/explo_distant04.ogg')),
		list("Several shots", list('sound/weapons/WW2/explo_distant06.ogg', 'sound/weapons/WW2/explo_distant08.ogg')),
		list("Someone screams", list('sound/voice/screams/scream1.ogg', 'sound/voice/screams/scream5.ogg')),
		list("A dog barks", list('sound/animals/dog/dogbark1.ogg', 'sound/animals/dog/dogbark2.ogg')))
	var/list/kind = pick(kinds)
	var/file = pick(kind[2])
	dead.noise(there, FAR_REACH)
	for (var/mob/living/human/other as anything in dead.people)
		if (other.stat != CONSCIOUS || other.ear_deaf)
			continue
		var/owx = streamed_ground.world_x(other)
		var/owy = streamed_ground.world_y(other)
		if (max(abs(nx - owx), abs(ny - owy)) > FAR_FURTHEST)
			continue
		other << sound(file, volume = 22)
		to_chat(other, "<i>[kind[1]], far off to the [weather_bearing(nx - owx, ny - owy)].</i>")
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
		words += "Weather for [county.place_name(streamed_ground.world_x(T), streamed_ground.world_y(T))]: [weather_forecast_line(T)]"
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
#undef COPTER_TURN
#undef COPTER_DRIFT
#undef COPTER_GETS_AWAY
#undef COPTER_HIGH
#undef COPTER_LOW
#undef FAR_NEAREST
#undef FAR_FURTHEST
#undef FAR_REACH
#undef STATION_FREQUENCY
#undef STATION_EVERY
#undef STATION_DAYS
