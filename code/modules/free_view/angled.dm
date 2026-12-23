// People on a turned screen, seen from the bearing it is turned to and not only from the nearest quarter.
//
// A person's icon has four ways, and the client picks the one for the quarter its map is turned to. For what lies between, the
// shared core puts a body together from the two ways beside it (core/core/modules/limbs/limb_between.dm): standing still it is
// one picture, moving it is limbs of its own. Every player's picture of a person is pointed at the one for their bearing.
// Animals, people lying down and clothes that can't be cut into limbs keep the quarter.

#define PERSON_STEP 22.5 // degrees between the ways people are drawn
#define PERSON_STEP_QUICK 45 // and while the view turns faster than PERSON_QUICK degrees a decisecond
#define PERSON_QUICK 2
#define PERSON_BUSY 70 // how full a tick, in percent, may be before the rest of a crowd waits for the next
#define PERSON_LEAST 8 // and how many of it each tick takes all the same

/datum/free_view
	var/list/person_sources = list() // creature = the hidden picture this player's picture of it shows
	var/person_way = null // the bearing people were last shown from
	var/person_run = 0 // which going over them is the last,
	var/person_busy = FALSE // and whether it is still under way

/// Returns the bearing people are shown from now.
/datum/free_view/proc/person_bearing()
	if (flat())
		return quarter
	var/quick = turn_time > 0 && rate > PERSON_QUICK && world.time < turn_start + turn_time
	return round(bearing_now(), quick ? PERSON_STEP_QUICK : PERSON_STEP) %% 360

/// Shows everybody from where the view has turned to, a crowd over several ticks. Called at every look.
/datum/free_view/proc/aim_people()
	set waitfor = FALSE
	var/way = "[person_bearing()] [quarter]"
	if (way == person_way && (person_busy || looks % 3))
		return // now and then all the same: a view that is not asked for is given up
	person_way = way
	person_busy = TRUE
	var/run = ++person_run
	for (var/mob/M in person_sources)
		if (!creatures[M])
			person_sources -= M
	var/done = 0
	for (var/mob/living/L in creatures)
		if (!(++done % PERSON_LEAST) && world.tick_usage > PERSON_BUSY)
			sleep(world.tick_lag)
			if (!owner || run != person_run)
				return
		if (creatures[L])
			aim_person(L, creatures[L])
	person_busy = FALSE

/// Points picture I of creature L at how L looks from here. The picture is in the middle of a movement while the view turns, and the client takes up what it draws then only with its next one, but what lies on it at once.
/datum/free_view/proc/aim_person(mob/living/L, image/I)
	var/bearing = person_bearing()
	var/source = bearing %% 90 ? L.creature_depth_between(bearing, quarter, owner.ckey) : null
	if (!source)
		source = L.creature_depth_source(owner.creature_depth_top())
	if (person_sources[L] == source)
		return
	person_sources[L] = source
	var/mutable_appearance/seen = new
	seen.render_source = source
	seen.plane = FLOAT_PLANE
	seen.layer = FLOAT_LAYER
	seen.appearance_flags = PIXEL_SCALE
	I.overlays = list(seen, creature_depth_after())

/// Returns the hidden picture of this mob for a screen turned to bearing, whose map is turned to quarter, for player who, or null when it only has those for the quarters.
/mob/living/proc/creature_depth_between(bearing, quarter, who)
	return null

/mob/living/human/creature_depth_between(bearing, quarter, who)
	if (lying || (!dance_rig && buckled) || !icon)
		return null
	return limbs_seen_between(bearing, quarter, who)

/mob/living/human/limbs_view_changed()
	creature_depth_retarget()

/mob/living/human/set_dir()
	. = ..()
	if (limb_stills)
		limbs_turned()

/obj/effect/limb_between
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	/// world.time until which lean_views() moves this view apart from the body it hangs on.
	var/tmp/lean_until = 0

/obj/effect/limb_still
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

#undef PERSON_STEP
#undef PERSON_STEP_QUICK
#undef PERSON_QUICK
#undef PERSON_BUSY
#undef PERSON_LEAST
