// Resting on the ground: sitting, lounging and lying about wherever there is a bare tile.
//
// "Sit on the Ground", the emotes *sit, *sitback, *kneesup, *kneel, *lounge and
// *lieback, and rest_on_ground("legs out") in code all do it; "Get up", *getup and
// rise_from_ground() end it. The ways are the core's, limb_floor_ways() in
// core/core/modules/limbs/limb_moves_floor.dm. To the rules of the game these
// people still stand: it is not "Rest", which lies down helpless, nor going prone.
//
// They talk, eat, drink, make music and do small work with their hands there. A
// step, a pull, a blow given or taken, a seat and all heavier work bring them up.

/// Deciseconds between two looks at somebody on the ground, near a player and out of sight.
#define GROUND_REST_LOOK 2
#define GROUND_REST_LOOK_UNSEEN 20

/mob/living/human
	/// The way this person rests on the ground, one of limb_floor_ways(), or null.
	var/tmp/ground_rest = null
	/// Serial of the active ground_rest_watch() loop.
	var/tmp/ground_rest_id = 0

/// Sits or lies down on the ground in the way of this name, or shifts to it from another. Returns TRUE when they do.
/mob/living/human/proc/rest_on_ground(way = "cross-legged")
	if (!limb_floor_ways()[way] || !can_rest_on_ground())
		return FALSE
	if (ground_rest == way)
		return TRUE
	var/fresh = !ground_rest
	ground_rest = way
	if (fresh)
		if (dancing())
			start_dance(null)
		ground_rest_watch()
	else if (dance_rig?.low)
		dance_rig.settle_down(way)
	return TRUE

/// Gets up from the ground. With at_once they jump up to do something else. Returns TRUE when they were down.
/mob/living/human/proc/rise_from_ground(at_once = FALSE)
	if (!ground_rest)
		return FALSE
	ground_rest = null
	ground_rest_id++
	var/obj/effect/dance_rig/R = dance_rig
	if (!R)
		return TRUE
	if (!at_once && R.mode == LIMBS_SEAT && R.low)
		R.get_up()
		return TRUE
	R.leave_floor()
	if (R.mode == LIMBS_SEAT)
		R.rest(2)
	else if (R.mode == LIMBS_WORK || R.mode == LIMBS_MUSIC)
		R.strike_all(list(), 2, "out", "lower") // goes on with it on straight legs
	return TRUE

/// Returns TRUE while this person can stay on the ground or go down on it.
/mob/living/human/proc/can_rest_on_ground()
	if (stat || lying || prone || buckled || riding || pulledby || weakened || stunned || paralysis || !isturf(loc))
		return FALSE
	return !limb_control() && !water_overlay && !drowning && !free_diving && !water_slide_state

/// Keeps somebody on the ground on limbs of their own while a player is near enough to see them.
/mob/living/human/proc/ground_rest_watch()
	set waitfor = FALSE
	var/me = ++ground_rest_id
	var/fresh = TRUE
	var/turf/spot = loc
	while (ground_rest && me == ground_rest_id && !QDELETED(src))
		// Their own steps bring them up in limb_moved(); a deck carries them along.
		if (!can_rest_on_ground() || (loc != spot && !limb_carried()))
			rise_from_ground(TRUE)
			return
		spot = loc
		var/obj/effect/dance_rig/R = dance_rig
		if (!body_motion_watched() || !limbs_can())
			if (R && R.low)
				qdel(R)
			fresh = FALSE
			sleep(GROUND_REST_LOOK_UNSEEN)
			continue
		// Drawn at another height since: the pieces are made again.
		if (R && R.mode == LIMBS_SEAT && R.base_layer != creature_depth_true_layer(src))
			qdel(R)
			R = null
		if (!R || R.mode == LIMBS_IDLE || R.mode == LIMBS_GAIT)
			R = limbs()
			R?.settle_down(ground_rest, fresh ? null : 0)
		else if (R.mode == LIMBS_SEAT && R.low && !R.acting && R.facing != limb_facing(dir))
			R.settle_down(ground_rest, 0)
			R.hold_shown = null
		fresh = FALSE
		sleep(GROUND_REST_LOOK)

/// Puts limbs that were only just made down on the ground with whoever rests there, before they work or play.
/mob/living/human/proc/ground_rest_first(obj/effect/dance_rig/R)
	if (ground_rest && R.mode == LIMBS_IDLE)
		R.settle_down(ground_rest, 0)

/obj/effect/dance_rig/floor_mode()
	return LIMBS_SEAT

/obj/effect/dance_rig/stays_on_ground(new_mode, datum/limb_routine/what)
	return new_mode == LIMBS_WORK || new_mode == LIMBS_MUSIC || ..()

/// Returns TRUE for work that people do where they sit. For anything else they get up.
/proc/limb_ground_work(kind)
	var/static/list/kinds = null
	if (!kinds)
		kinds = list("eat", "drink", "feed", "pour", "read", "write", "sew", "treat", "tinker", "search", "stir", "grind", "gather", "chisel", "kindle", "pray", "scrub", "spin thread", "load", "fish")
	return kind in kinds

// ---- For players ----

/// Verb that asks how to rest on the ground.
/mob/living/human/verb/sit_on_ground()
	set name = "Sit on the Ground"
	set desc = "Sit, lounge or lie down where you are, change how you sit, or get up again."
	set category = "IC"
	if (!can_rest_on_ground())
		to_chat(src, "<span class = 'warning'>You can't sit down on the ground right now.</span>")
		return
	var/list/choices = list()
	if (ground_rest)
		choices += "Get up"
	for (var/way in limb_floor_ways())
		if (way != ground_rest)
			choices += capitalize(way)
	var/choice = player_input(src, "How do you want to rest?", "Sit on the Ground", null, "anything", choices, TRUE)
	if (choice == "Get up")
		emote("getup")
	else if (choice)
		emote(ground_rest_emote(lowertext(choice)))

/// Returns the ways to rest on the ground by the names of their emotes.
/proc/ground_rest_emotes()
	var/static/list/emotes = null
	if (!emotes)
		emotes = list("sit" = "cross-legged", "sitback" = "legs out", "kneesup" = "knees up", "kneel" = "kneeling", "lounge" = "lounging", "lieback" = "on the back")
	return emotes

/// Returns the name of the emote for a way to rest on the ground.
/proc/ground_rest_emote(way)
	for (var/act in ground_rest_emotes())
		if (ground_rest_emotes()[act] == way)
			return act

#undef GROUND_REST_LOOK
#undef GROUND_REST_LOOK_UNSEEN
