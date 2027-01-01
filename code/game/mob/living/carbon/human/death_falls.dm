// How somebody goes down who is struck down or gives out, and how they lie until they are moved or get up
// (docs/death-falls.md). The core works out the fall (core/core/modules/limbs/limb_falls.dm); this file tells it what the
// game knows, plays it with the body's own turn (body_motion.dm) and the moving limbs (dancing.dm), and at the end has
// the pose drawn on the body as still overlays (limb_lay.dm), so that nothing moves, waits or costs anything any more.
//
// Most people who die are knocked out first and die lying, so the fall belongs to being struck down. Death keeps the pose.
// Whoever lies down on purpose, or is buckled to a bed, lies straight as ever.

/// Tenths of a second after a step in which somebody still has its momentum.
#define FALL_MOMENTUM 4
/// Tenths of a second between two tries to draw the pose, and how many there are: a new outfit takes a second or two to cut, longer when many fall at once.
#define FALL_LAY_AGAIN 5
#define FALL_LAY_TRIES 40

/mob/living/human
	/// How this body lies, as text for a save (/datum/limb_fall/proc/written()), or null.
	var/fall_rest = null
	/// The fall going on, until the body is still.
	var/tmp/datum/limb_fall/fall = null
	/// The pose this body lies in, or null for one that stands or lies straight; the side that shows, the degrees it is turned and the pixels it lies off its tile.
	var/tmp/list/fall_pose = null
	var/tmp/fall_shown = SOUTH
	var/tmp/fall_angle = 90
	var/tmp/fall_bearing = null
	var/tmp/fall_x = 0
	var/tmp/fall_y = 0
	/// The pose as pictures, what they were made from, and what could not be drawn.
	var/tmp/list/fall_pictures = null
	var/tmp/fall_look = null
	var/tmp/fall_look_failed = null
	/// How many more tries there are to draw it, or 0 when none is waiting.
	var/tmp/fall_tries = 0
	/// The last step: when, which way in degrees clockwise from north, and how fast (0.5 walking, 1 running, 2 sprinting).
	var/tmp/fall_moved_at = -100
	var/tmp/fall_moved_way = 0
	var/tmp/fall_moved_speed = 0

/// Returns TRUE when this server has people fall each in their own way.
/proc/death_falls_on()
	return (!config || config.death_falls) && body_motion_level() >= BODY_MOTION_FULL

/// Returns TRUE when this body can lie as it fell: on the ground, not in water, a bed, a box or somebody's arms.
/mob/living/human/proc/fall_can()
	return lying && isturf(loc) && !buckled && !drowning && !water_overlay && !free_diving && stand_icon && !species?.prone_icon && !drawn_faint

/// Brings the fall in line with how this body is now: starts one for whoever has just gone down, and ends it for whoever is up. Called before the body is drawn. Returns TRUE when the body was drawn in pieces and now has to be drawn whole.
/mob/living/human/proc/fall_sync()
	if (fall_pose)
		if (!fall_can() || (!stat && resting))
			. = !!fall_pictures
			fall_end()
		return
	if (!lying || !death_falls_on() || !fall_can())
		return
	if (fall_rest)
		// Out of a save.
		fall_restore()
		if (fall_pose)
			return
	if (isnull(body_motion_drawn_turned))
		return // drawn for the first time, put there lying
	if (stat != DEAD && body_motion_lying_by_choice())
		return
	if (!body_motion_drawn_turned)
		fall_begin()
	else if (stat)
		fall_begin(TRUE) // they lay or crawled already, and now go limp

/// Forgets how this body lay.
/mob/living/human/proc/fall_end()
	if (lying && fall_tries && dance_rig)
		qdel(dance_rig) // it still held the pose; whoever gets up uses it to rise
	fall = null
	fall_pose = null
	fall_bearing = null
	fall_rest = null
	fall_pictures = null
	fall_look = null
	fall_look_failed = null
	fall_tries = 0

/// Ends the fall of somebody who starts to crawl, and draws them lying as usual.
/mob/living/human/proc/fall_crawls()
	if (!fall_pose || stat || pulledby)
		return
	fall_end()
	update_icons()

/// Notes a step of dx, dy pixels, for the momentum of a fall.
/mob/living/human/proc/fall_note_step(dx, dy)
	fall_moved_at = world.time
	fall_moved_way = arctan(dy, dx)
	fall_moved_speed = m_intent == "run" ? (is_sprinting() ? 2 : 1) : (m_intent == "stealth" ? 0.3 : 0.5)

/// Works out how this body goes down, from what it did and what struck it. already is for somebody who lies there and only goes limp.
/mob/living/human/proc/fall_begin(already = FALSE)
	var/datum/limb_fall/F = new
	F.facing = limb_facing(dir)
	var/list/blow = fresh_blow()
	if (blow)
		F.kind = blow["kind"]
		F.blow = blow["way"]
		F.force = blow["force"]
		F.part = blow["part"]
	if (already)
		F.lie_as(posture_drawn_dir || SOUTH, prone && posture_side == WEST ? -90 : 90)
	else
		if (world.time <= fall_moved_at + FALL_MOMENTUM)
			F.moving = fall_moved_way
			F.speed = fall_moved_speed
		if (dance_rig?.on_ground)
			F.low = 2
		else if (m_intent == "stealth")
			F.low = 1
		F.blocked = fall_blocked()
	fall_ground(F)
	F.plan()
	fall_pose = F.rest
	fall_angle = F.angle
	fall_bearing = F.angle
	fall_x = F.x
	fall_y = F.y
	fall_rest = F.written()
	fall_shown = already ? F.shown : F.facing // it turns over on the way down (fall_down())
	fall_pictures = null
	fall_look = null
	fall_look_failed = null
	fall = F
	fall_lay_after(already ? 1 : F.moving_time() + 1)

/// Takes up the pose out of a save.
/mob/living/human/proc/fall_restore()
	var/list/read = limb_fall_read(fall_rest)
	if (!read)
		fall_rest = null
		return
	fall_shown = read[1]
	fall_angle = read[2]
	fall_bearing = read[2]
	fall_x = read[3]
	fall_y = read[4]
	fall_pose = read[5]
	fall_lay_after(10)

/// Tells a fall which way the ground goes down here, and how steeply. Floors, roads and upper storeys are level.
/mob/living/human/proc/fall_ground(datum/limb_fall/F)
	var/turf/here = loc
	if (!map || !map.terrain_height_file || here.terrain_smoothed() || (length(loft_pieces) && storey_of(src)))
		return
	var/datum/terrain_heights/H = map.terrain_heights()
	if (!H)
		return
	// Past the edge of the map there is no ground, which is no slope.
	var/east = (H.at(max(x - 1, 1), y, z) - H.at(min(x + 1, world.maxx), y, z)) / 2
	var/north = (H.at(x, max(y - 1, 1), z) - H.at(x, min(y + 1, world.maxy), z)) / 2
	var/grade = sqrt(east * east + north * north)
	if (grade < 0.2)
		return
	F.downhill = arctan(north, east)
	F.grade = grade

/// Returns the ways something solid stands beside this body, each as text of its degrees, or null.
/mob/living/human/proc/fall_blocked()
	. = null
	for (var/way = 0, way < 360, way += 45)
		var/turf/T = get_step(src, angle2dir(way))
		if (!T)
			continue
		var/solid = T.density
		if (!solid)
			for (var/obj/O in storey_contents(T, src))
				if (O.density && O.anchored)
					solid = TRUE
					break
		if (solid)
			LAZYSET(., "[way]", TRUE)

/// Returns the transform of this body as it lies.
/mob/living/human/proc/fall_transform()
	return limb_lying_matrix(fall_angle, fall_x, fall_y, size_multiplier != 1 ? matrix(size_multiplier, 0, 0, 0, size_multiplier, 0) : null)

/// Returns the current fall pose serialized for world saves, matching /datum/limb_fall/proc/written().
/mob/living/human/proc/fall_written()
	if (!fall_pose)
		return null
	var/list/numbers = list()
	for (var/k in fall_pose)
		if (fall_pose[k])
			numbers += "[k]=[fall_pose[k]]"
	return "1;[fall_shown];[round(fall_angle, 0.5)];[fall_x];[fall_y];[jointext(numbers, ",")]"

/// Rotates a fallen body with a turning deck or vehicle by angle degrees counter-clockwise.
/mob/living/human/proc/fall_carried_round(angle)
	if (!fall_pose || !angle)
		return
	var/nx = round(fall_x * cos(angle) - fall_y * sin(angle), 0.5)
	var/ny = round(fall_x * sin(angle) + fall_y * cos(angle), 0.5)
	fall_x = clamp(nx, -14, 14)
	fall_y = clamp(ny, -14, 14)
	var/shown_changed = FALSE
	if (!fall_pose["steady"] && abs(fall_angle) < 45)
		var/new_shown = limb_facing(turn(fall_shown, angle))
		if (new_shown != fall_shown)
			fall_shown = new_shown
			fall_pictures = null
			fall_look = null
			fall_look_failed = null
			shown_changed = TRUE
	else
		fall_bearing = limb_fall_fold((isnull(fall_bearing) ? fall_angle : fall_bearing) - angle)
		var/side = fall_bearing > 0 ? 1 : (fall_bearing < 0 ? -1 : (fall_angle >= 0 ? 1 : -1))
		fall_angle = round(side * clamp(abs(fall_bearing), 62, 118), 0.5)
	if (fall)
		fall.angle = fall_angle
		fall.x = fall_x
		fall.y = fall_y
		fall.shown = fall_shown
	fall_rest = fall_written()
	posture_drawn_dir = fall_shown
	dir = fall_shown
	if (shown_changed)
		update_icons()
	else
		update_posture_transform()

/// Draws the whole body going down (body_motion_posture_draw()).
/mob/living/human/proc/fall_draw()
	var/first = TRUE
	var/lean = vehicle_deck_lean(src) // as in posture_transform()
	for (var/list/key in fall.fall_keys(size_multiplier != 1 ? matrix(size_multiplier, 0, 0, 0, size_multiplier, 0) : null))
		var/matrix/M = key[1]
		if (lean)
			M.Turn(lean)
		if (first)
			animate(src, transform = M, time = key[2], easing = key[3], flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
			first = FALSE
		else
			animate(transform = M, time = key[2], easing = key[3])

/// Shows the side of the body it comes to lie on.
/mob/living/human/proc/fall_turn_over(shown)
	if (!fall_pose || fall_shown == shown)
		return
	fall_shown = shown
	posture_display_sync()

/// Plays the limbs of a fall, then holds the pose until it is drawn on the body itself (fall_lay()), which ends this rig.
/obj/effect/dance_rig/proc/fall_down(datum/limb_fall/F)
	set waitfor = FALSE
	var/me = start(LIMBS_ONCE)
	acting = FALSE
	face_all(limb_facing(owner.dir))
	var/done = 0
	for (var/list/move in F.moves)
		if (done == F.turn_after)
			dancer.fall_turn_over(F.shown)
			face_all(F.shown)
		strike_all(move[3], move[1], move[2])
		sleep(move[1])
		if (run != me || !dancer)
			return
		done++
	sleep(FALL_LAY_AGAIN * (FALL_LAY_TRIES + 2))
	if (run == me && dancer)
		rest(3)

/// Has the pose drawn on the body after a time, if somebody is near enough to see it.
/mob/living/human/proc/fall_lay_after(time)
	if (fall_tries)
		return
	fall_tries = FALL_LAY_TRIES
	// One waits for each body: an older one, from before it got up, would cut a new fall short.
	addtimer(CALLBACK(src, PROC_REF(fall_lay)), time, TIMER_UNIQUE | TIMER_OVERRIDE)

/// Returns a text that is the same as long as this body looks the same.
/mob/living/human/proc/fall_look_now()
	. = "\ref[stand_icon]"
	for (var/image/I in overlays_standing)
		. += "\ref[I.appearance]"

/// Draws the pose on the body itself and lets the moving limbs go. Tries again while the outfit is being cut.
/mob/living/human/proc/fall_lay()
	if (!fall_tries || QDELETED(src))
		return
	if (!fall_pose)
		fall_tries = 0
		return
	if (fall)
		fall_turn_over(fall.shown)
		fall = null
	if (!body_motion_watched())
		// Nobody is here to see it. It is drawn when something next changes on the body.
		fall_tries = 0
		if (dance_rig)
			qdel(dance_rig)
		return
	var/look = fall_look_now()
	var/list/made = limbs_laid(fall_pose, fall_shown, core_hooks().limb_state(src))
	if (!made)
		if (isnull(made) && --fall_tries > 0)
			addtimer(CALLBACK(src, PROC_REF(fall_lay)), FALL_LAY_AGAIN, TIMER_UNIQUE | TIMER_OVERRIDE)
			return
		// Something on it moves by itself, such as flames: it lies straight, but still the way it fell.
		fall_tries = 0
		fall_look_failed = look
		fall_pictures = null
		fall_look = null
	else
		fall_tries = 0
		fall_pictures = made
		fall_look = look
	if (dance_rig)
		qdel(dance_rig)
	update_icons()

/// Draws this body as it lies, in place of its own icon and overlays, and returns TRUE, or FALSE for one that is drawn as usual.
/mob/living/human/proc/fall_drawn()
	if (!fall_pose)
		return FALSE
	var/look = fall_look_now()
	if (look != fall_look && look != fall_look_failed)
		fall_lay_after(1) // clothes taken, a new wound: as it was until the new pictures are there
	if (!fall_pictures || look == fall_look_failed)
		return FALSE
	icon = 'icons/effects/dance_masks.dmi' // it has no such state, so only the pieces show
	overlays = fall_pictures
	return TRUE

#undef FALL_MOMENTUM
#undef FALL_LAY_AGAIN
#undef FALL_LAY_TRIES
