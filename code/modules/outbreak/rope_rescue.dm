// The helicopter takes people up on a rope: at the end of a scenario with a pick-up (scenario_round.dm), or anywhere with
// outbreak_rope_rescue(), as for a film.
//
// It hovers low and keeps still with its side to the north, so that the flat map shows the rope under it. A rope comes down, the
// first person walks to it and takes hold, and it is wound in with them on it until they are inside. Then it comes down for the
// next one. The rope comes to whoever can't get to it. When nobody is left the helicopter flies off.
//
// Somebody on the rope stays on their tile and is drawn on the way up: a storey_climb raises them in the tilted view, and the flat
// map moves them up the picture. Inside, they are in an outbreak_cabin, which stays at the place they left and lets them watch.

#define ROPE_FALLS 7 // deciseconds the rope takes to come down
#define ROPE_RISES 16 // and to be wound in; as long as its pictures in outbreak_rope.dmi take
#define ROPE_HOLD 4 // deciseconds between taking hold and going up
#define ROPE_LOOK 8 // the same for somebody who looks back first
#define ROPE_FADE 2.5 // deciseconds in which they fade out as they get in
#define ROPE_KEEP 10 // most deciseconds after that until they are inside
#define ROPE_FLAT 56 // pixels that the flat map moves them up; as in outbreak_rope.dmi
#define ROPE_WALK 2.5 // deciseconds a step to the rope takes
#define ROPE_WAITS (5 SECONDS) // how long the rope waits for somebody before it goes to them
#define RESCUE_LONGEST (4 MINUTES)
#define RESCUE_WATCH (3 SECONDS) // how long the helicopter has been leaving before the end is told

/// Has the helicopter of the county take people, in that order, up on a rope that comes down on T, and fly off with them. looks: person = what they look back at before they go up. holds: person = deciseconds they stay on the ground with the rope in their hands. Returns the rescue.
/proc/outbreak_rope_rescue(turf/T, list/people, list/looks = null, list/holds = null)
	var/datum/outbreak_rescue/R = new(outbreak(), T)
	R.named = people.Copy()
	R.looks = looks
	R.holds = holds
	R.start()
	return R

/datum/outbreak_rescue
	should_save = FALSE
	var/tmp/datum/outbreak/world_state // holder
	/// The scenario it ends, or null.
	var/tmp/datum/outbreak_scenario/story = null // holder
	/// Those it takes when it ends no scenario.
	var/tmp/list/named = null
	var/tmp/list/looks = null
	var/tmp/list/holds = null
	/// Where the rope comes down.
	var/tmp/turf/spot
	var/tmp/obj/effect/outbreak_rope/rope = null // owned
	var/tmp/obj/effect/outbreak_cabin/cabin = null
	/// Those who are walking to the rope now, and those it has to go to.
	var/tmp/list/walking = list()
	var/tmp/list/stuck = list()
	/// Everybody it has taken up, and TRUE once the helicopter leaves.
	var/tmp/list/taken = list()
	var/tmp/gone = FALSE

/datum/outbreak_rescue/New(datum/outbreak/O, turf/T)
	..()
	world_state = O
	spot = T

/datum/outbreak_rescue/Destroy()
	QDEL_NULL(rope)
	world_state = null
	story = null
	SET_WEAK(cabin, null)
	named = null
	looks = null
	holds = null
	walking = null
	stuck = null
	taken = null
	spot = null
	return ..()

/// Returns those who are still to be taken up, in their order.
/datum/outbreak_rescue/proc/waiting()
	. = list()
	for (var/mob/living/human/H as anything in (story ? story.at_pickup(spot) : named))
		if (!QDELETED(H) && H.stat != DEAD && isturf(H.loc) && H.z == spot.z && !H.taken_by_rope())
			. += H

/// Takes them all up, and ends.
/datum/outbreak_rescue/proc/start()
	set waitfor = FALSE
	var/give_up = world.time + RESCUE_LONGEST
	while (world.time < give_up)
		var/list/left = waiting()
		if (!left.len)
			break
		var/mob/living/human/H = left[1]
		if (!world_state.copter)
			world_state.send_copter(H)
		var/obj/effect/outbreak_copter/copter = world_state.copter
		if (stuck[H])
			spot = H.loc
		copter.hold_over(spot)
		while (!QDELETED(copter) && !copter.holds_still() && world.time < give_up)
			sleep(world.tick_lag)
			if (QDELETED(src))
				return
		if (QDELETED(copter) || world.time >= give_up)
			break
		walk_over(H)
		show_rope(/obj/effect/outbreak_rope/falls)
		sleep(ROPE_FALLS)
		if (QDELETED(src))
			return
		show_rope(/obj/effect/outbreak_rope)
		H = await_somebody()
		if (QDELETED(src))
			return
		var/hold = H ? take_hold(H) : 0
		sleep(hold)
		if (QDELETED(src))
			return
		show_rope(/obj/effect/outbreak_rope/rises)
		// The next one comes to the place while the rope goes up.
		sleep(ROPE_RISES / 2)
		if (QDELETED(src))
			return
		left = waiting()
		if (left.len && !stuck[left[1]])
			walk_over(left[1])
		sleep(ROPE_RISES / 2)
		if (QDELETED(src))
			return
		QDEL_NULL(rope)
		if (H && !QDELETED(H))
			bring_in(H)
	QDEL_NULL(rope)
	gone = TRUE
	world_state.copter?.fly_off()
	if (!story)
		return
	sleep(RESCUE_WATCH)
	if (!QDELETED(src))
		story.conclude(story.living())

/// Puts a rope of kind path under the helicopter in place of the one there.
/datum/outbreak_rescue/proc/show_rope(path)
	var/obj/effect/outbreak_rope/before = rope
	rope = new path(spot)
	free_views_show(rope)
	qdel(before)

/// Waits until somebody stands at the rope, and returns them. After a while it returns null, and the rope goes to the first in line next.
/datum/outbreak_rescue/proc/await_somebody()
	for (var/until = world.time + ROPE_WAITS, world.time < until, sleep(world.tick_lag))
		if (QDELETED(src))
			return null
		var/list/left = waiting()
		if (!left.len)
			return null
		for (var/mob/living/human/H as anything in left)
			if (H.loc == spot && !(H in walking))
				return H
		var/mob/living/human/first = left[1]
		if (!(first in walking))
			if (!may_walk(first))
				break
			walk_over(first)
	var/list/left = waiting()
	if (left.len)
		stuck[left[1]] = TRUE
	return null

/// Returns whether H can get to the rope by themselves.
/datum/outbreak_rescue/proc/may_walk(mob/living/human/H)
	return H.stat == CONSCIOUS && !H.lying && !H.prone && !H.stunned && !H.weakened && !storey_of(H)

/// Walks H to the rope.
/datum/outbreak_rescue/proc/walk_over(mob/living/human/H)
	set waitfor = FALSE
	if (H in walking)
		return
	walking += H
	H.buckled?.unbuckle_mob()
	H.stop_pulling()
	if (H.client && may_walk(H))
		walk_player(H)
	else if (!H.human_tile_slide_owned && H.loc != spot)
		// The client has to know that their steps are drawn here before the first one, or it draws that one too and they jump back.
		H.human_tile_slide_claim()
		sleep(world.tick_lag * 2)
	var/tries = 14
	while (!QDELETED(src) && !QDELETED(H) && isturf(H.loc) && H.loc != spot && tries-- > 0 && may_walk(H))
		var/turf/from = H.loc
		var/turf/next = get_step_to(H, spot, 0)
		if (!next)
			break
		var/way = get_dir(from, next)
		var/time = ROPE_WALK * ((way in cornerdirs) ? 1.4 : 1)
		H.human_tile_walking_step = TRUE // drawn below, at that pace
		H.human_tile_walk_time = time
		H.Move(next, way)
		H.human_tile_walking_step = FALSE
		if (H.loc == from)
			sleep(2)
			continue
		var/dx = (H.x - from.x) * world.icon_size
		var/dy = (H.y - from.y) * world.icon_size
		if (H.client)
			H.human_subtile_smooth_pulse(dx, dy, time)
			H.client.move_delay = max(H.client.move_delay, world.time + time)
		else
			H.human_tile_step_slide(dx, dy, time)
		sleep(time)
	// They are drawn a little behind themselves, so they aren't there yet when the last step is over.
	if (!QDELETED(H) && H.human_tile_slide_owned && isnum(H.human_tile_slide_start))
		sleep(max(0, H.human_tile_slide_time - slide_elapsed(H.human_tile_slide_start, H.human_tile_slide_start_tod)))
	if (!QDELETED(src))
		walking -= H

// Whole tile steps throw a player's view about. A walk to a clicked place goes at their own pace, a few pixels at a time.
/// Walks H, who has a player, to the rope as if they had clicked there, and waits until they stop.
/datum/outbreak_rescue/proc/walk_player(mob/living/human/H)
	var/list/route = H.loc == spot || H.click_route_refusal() ? null : click_route_plan(H, H.loc, spot)
	if (!islist(route) || !route.len)
		return
	H.click_route_cancel()
	var/datum/click_route/R = new(H, spot, route)
	H.click_route = R
	R.steer()
	var/give_up = world.time + ROPE_WAITS
	while (!QDELETED(H) && H.click_route == R && world.time < give_up)
		sleep(world.tick_lag)
	if (!QDELETED(H) && H.click_route == R)
		H.click_route_cancel()

/// Puts the rope in the hands of H, who goes up with it from then on. Returns after how many deciseconds they leave the ground.
/datum/outbreak_rescue/proc/take_hold(mob/living/human/H)
	var/atom/back = looks?[H]
	. = holds?[H] || (back ? ROPE_LOOK : ROPE_HOLD)
	var/datum/storey_climb/rope/C = new
	C.from_storey = storey_of(H)
	C.to_storey = C.from_storey
	C.started = world.time
	C.lay(., world_state.copter ? world_state.copter.view_flies() : 0)
	H.step_slide_take() // the last of their step; they are as good as there
	H.storey_climb_end()
	H.storey_climb = C
	H.anchored = TRUE
	H.density = FALSE
	if (H.client)
		H.client.move_delay = max(H.client.move_delay, world.time + C.time)
	H.storey_climb_limbs(C)
	C.slide_flat(H)
	H.storey_climb_fade(C)
	for (var/client/viewer in clients)
		var/turf/there = get_turf(viewer.eye)
		if (viewer.free_view && viewer.view_squash != 1 && there && there.z == H.z && get_dist(there, H) <= BODY_MOTION_WATCH_RANGE)
			viewer.free_view.ride_look(H.loc, list(H), FALSE)
	if (back)
		addtimer(CALLBACK(src, PROC_REF(look_back), H, back), ROPE_HOLD / 2)

/// Turns H, who holds the rope, to look at A.
/datum/outbreak_rescue/proc/look_back(mob/living/human/H, atom/A)
	if (!QDELETED(H) && !QDELETED(A) && H.taken_by_rope())
		H.set_dir(get_dir(H, A) || H.dir)

/// Takes H off the rope and into the helicopter.
/datum/outbreak_rescue/proc/bring_in(mob/living/human/H)
	if (!cabin)
		SET_WEAK(cabin, new /obj/effect/outbreak_cabin(spot))
	animate(H)
	H.storey_climb_end()
	H.pixel_z = 0
	H.anchored = FALSE
	H.density = TRUE
	H.forceMove(cabin)
	H.reset_view()
	taken += H
	if (H.stat == DEAD)
		return
	if (story)
		story.saved |= H.real_name
	to_chat(H, SPAN_NOTICE("You are pulled into the helicopter."))

// ---------------------------------------------------------------- on the rope

/// The way up on the rope. Each point of path has one more number, as those of a lift do: how many pixels up the flat map shows the body.
/datum/storey_climb/rope
	fades_in = FALSE
	/// How long after its start they are at the top, and wait to be let in.
	var/top = 0

/// Lays the way out: hold deciseconds on the ground, and then up by high pixels.
/datum/storey_climb/rope/proc/lay(hold, high)
	top = hold + ROPE_RISES
	time = top + ROPE_KEEP
	path = list(list(0, 0, 0, 0, 0))
	for (var/when in list(0, 1, 2, 3, 4, ROPE_RISES - 4, ROPE_RISES - 3, ROPE_RISES - 2, ROPE_RISES - 1, ROPE_RISES, ROPE_RISES + ROPE_KEEP))
		var/share = when >= ROPE_RISES ? 1 : lift_ride_share(when, ROPE_RISES)
		path += list(list(hold + when, 0, 0, high * share, ROPE_FLAT * share))

/// Returns the same as on stairs, and then how many pixels up the flat map shows the body now, and at the end.
/datum/storey_climb/rope/at(later = 0)
	var/when = world.time - started + later
	var/list/last = path[1]
	for (var/k = 2 to path.len)
		var/list/next = path[k]
		if (when < next[1])
			var/part = max(0, (when - last[1]) / (next[1] - last[1]))
			return list(0, 0, last[4] + (next[4] - last[4]) * part, last[5] + (next[5] - last[5]) * part, ROPE_FLAT)
		last = next
	return list(0, 0, last[4], ROPE_FLAT, ROPE_FLAT)

// The camera of whoever goes up stays where it is, and sees the helicopter over them.
/datum/storey_climb/rope/view_left(later = 0)
	return 0

/datum/storey_climb/rope/order_storey(when)
	return 0

/datum/storey_climb/rope/limbs_do()
	return "on a rope"

/datum/storey_climb/rope/fade_keys(out = TRUE, in_ = TRUE)
	return list(list(0, 1, 0), list(top - ROPE_FADE, 1, 0), list(top, 0, 0), list(time - world.tick_lag, 0, 0), list(time, 1, 0))

/// Moves H up the flat map along it.
/datum/storey_climb/rope/proc/slide_flat(mob/living/human/H)
	var/last = 0
	for (var/k = 2 to path.len)
		var/list/point = path[k]
		if (point[1] <= last)
			continue
		if (last)
			animate(pixel_z = point[5], time = point[1] - last)
		else
			animate(H, pixel_z = point[5], time = point[1])
		last = point[1]

/// Returns whether this body is on the helicopter's rope, or in the helicopter. The dead can't get at it there.
/mob/living/human/proc/taken_by_rope()
	return istype(loc, /obj/effect/outbreak_cabin) || istype(storey_climb_now(), /datum/storey_climb/rope)

// ---------------------------------------------------------------- the rope and the cabin

/// The rope from the helicopter to the ground (tests/sprites/create_outbreak_rope.py).
/obj/effect/outbreak_rope
	name = "rope"
	desc = "It hangs from the helicopter, with a loop for the feet."
	icon = 'icons/effects/outbreak_rope.dmi'
	icon_state = "rope"
	anchored = TRUE
	mouse_opacity = 0
	should_save = FALSE
	layer = MOB_LAYER - 0.05

/obj/effect/outbreak_rope/view_stands()
	return TRUE

/obj/effect/outbreak_rope/tilt_own_model()
	return list(icon, "tilt_[icon_state]", null, 16)

/// It is let down.
/obj/effect/outbreak_rope/falls
	icon_state = "falls"

/// It is wound in.
/obj/effect/outbreak_rope/rises
	icon_state = "rises"

/// Where those the helicopter has taken up are. It is not seen, and their view stays with it.
/obj/effect/outbreak_cabin
	name = "helicopter"
	icon = null
	anchored = TRUE
	mouse_opacity = 0
	should_save = FALSE

#undef ROPE_FALLS
#undef ROPE_RISES
#undef ROPE_HOLD
#undef ROPE_LOOK
#undef ROPE_FADE
#undef ROPE_KEEP
#undef ROPE_FLAT
#undef ROPE_WALK
#undef ROPE_WAITS
#undef RESCUE_LONGEST
#undef RESCUE_WATCH
