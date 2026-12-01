// ============================================================
// Living aboard: sea legs, seasickness and scurvy (docs/hull-ledger.md)
// ------------------------------------------------------------
// Life-at-sea phase 3a.
//
// - Sea legs. Every half minute aboard a hull of your own building while she
//   is under way earns a little: from none to full in SEA_LEGS_FULL_MINUTES.
//   Ashore they fade, a point every SEA_LEGS_FADE_MINUTES (worked out the next
//   time you are aboard, nothing ticks ashore).
// - Seasickness. Under way in a strong wind, someone without their sea legs
//   may turn queasy, and now and then be sick over the side, at most once in
//   SEASICK_GAP. It costs a little mood. With sea legs past half nobody is
//   sick, and the more you have the rarer it is.
// - Scurvy. Where a balanced diet matters (diet.dm), a body whose vitamins
//   have run down to depleted builds scurvy, one point a life tick. At
//   SCURVY_ONSET (about an hour) it shows: sore bleeding gums, aching old
//   bruises, and stamina comes back three quarters as fast. At SCURVY_SEVERE
//   it comes back half as fast. Fruit and vegetables that bring the vitamins
//   back to adequate clear it four times as fast as it came. Pine bark tea
//   (pine_tea.dm) lifts the vitamins to just past adequate, so it cures too.
//
// Sea legs and scurvy belong to the character and travel between regions
// (region_travel_condition.dm).
// ============================================================

#define SEA_LEGS_MAX 100
#define SEA_LEGS_FULL_MINUTES 100
#define SEA_LEGS_FADE_MINUTES 20
#define SEA_LEGS_SAFE 50
#define SEASICK_WIND 3
// Percent chance a half minute, for each point of sea legs short of SEA_LEGS_SAFE.
#define SEASICK_CHANCE 0.4
#define SEASICK_GAP (5 MINUTES)
#define SEASICK_MOOD -3
#define SCURVY_ONSET 3600
#define SCURVY_SEVERE 7200
#define SCURVY_MAX 9000
#define SCURVY_CURE 4

/mob/living/human
	var/sea_legs = 0
	var/sea_legs_at = 0 // world.realtime of the last step aboard
	var/scurvy = 0
	var/tmp/seasick_next = 0

// ---- Sea legs and seasickness ----

// Sea legs as of now: what faded ashore since the last step aboard is taken off.
/// Returns the current sea legs value, fading it with time spent ashore.
/mob/living/human/proc/sea_legs_now()
	if (sea_legs <= 0)
		return 0
	if (sea_legs_at > 0 && world.realtime > sea_legs_at + 1 MINUTE)
		var/minutes = (world.realtime - sea_legs_at) / (1 MINUTE)
		sea_legs = max(0, sea_legs - minutes / SEA_LEGS_FADE_MINUTES)
		sea_legs_at = world.realtime
	return sea_legs

// One step aboard for H: sea legs grow, and in rough water someone without
// them may be sick. seconds: the length of the step.
/// Builds up sea legs for the given seconds aboard, telling the player when they have found them.
/mob/living/human/proc/sea_step(seconds, rough)
	if (stat || inducedSSD)
		return
	var/was = sea_legs_now()
	sea_legs = min(SEA_LEGS_MAX, sea_legs + SEA_LEGS_MAX * seconds / (SEA_LEGS_FULL_MINUTES * 60))
	if (was < SEA_LEGS_SAFE && sea_legs >= SEA_LEGS_SAFE)
		to_chat(src, SPAN_NOTICE("You have found your sea legs: the roll of the deck no longer turns your stomach."))
	sea_legs_at = world.realtime
	if (rough)
		seasick_roll(seconds)

// TRUE when H was sick just now.
/// Rolls for seasickness over the given seconds. Returns TRUE when the mob is sick.
/mob/living/human/proc/seasick_roll(seconds)
	if (sea_legs >= SEA_LEGS_SAFE || world.time < seasick_next)
		return FALSE
	if (!prob((SEA_LEGS_SAFE - sea_legs) * SEASICK_CHANCE * seconds / 30))
		return FALSE
	seasick_next = world.time + SEASICK_GAP
	to_chat(src, SPAN_WARNING(pick("The deck heaves under you and your stomach heaves with it.", "You go green as she rolls. You have not found your sea legs yet.", "The endless pitching turns your stomach.")))
	adjust_mood(SEASICK_MOOD, "seasick")
	vomit()
	return TRUE

/// Returns a phrase describing how good the mob's sea legs are.
/mob/living/human/proc/sea_legs_name()
	var/legs = sea_legs_now()
	if (legs >= 90)
		return "an old salt's sea legs"
	if (legs >= SEA_LEGS_SAFE)
		return "your sea legs"
	if (legs >= 15)
		return "half your sea legs"
	return "no sea legs yet"

// Everyone aboard a hull that is under way (called from step_ledger).
/// Applies sea legs and seasickness to everyone aboard for the given seconds.
/datum/hull_ledger/proc/step_aboard(seconds)
	if (!craft || !craft.body || !under_way())
		return
	var/turf/at = craft.body.origin()
	var/rough = at && weather_wind_at(at) >= SEASICK_WIND
	for (var/mob/living/human/H in craft.body.aboard())
		H.sea_step(seconds, rough)

// ---- Scurvy ----

// One life tick of scurvy (called from handle_diet).
/// Advances or recovers scurvy according to vitamin reserves.
/mob/living/human/proc/handle_scurvy()
	if (!diet_penalties_active())
		return
	var/vitamins = diet_reserve("vitamins")
	var/was = scurvy
	if (vitamins < DIET_ADEQUATE / 3)
		scurvy = min(SCURVY_MAX, scurvy + 1)
	else if (vitamins >= DIET_ADEQUATE && scurvy > 0)
		scurvy = max(0, scurvy - SCURVY_CURE)
	if (was < SCURVY_ONSET && scurvy >= SCURVY_ONSET)
		to_chat(src, SPAN_WARNING("Your gums are sore and bleed, and old bruises ache. You have scurvy: you need fresh fruit or vegetables, or pine bark tea."))
	else if (was < SCURVY_SEVERE && scurvy >= SCURVY_SEVERE)
		to_chat(src, SPAN_DANGER("Your scurvy is getting worse. You tire easily and your teeth feel loose. Eat fruit or vegetables, or drink pine bark tea."))
	else if (was >= SCURVY_ONSET && scurvy < SCURVY_ONSET)
		to_chat(src, SPAN_NOTICE("Your gums have stopped bleeding. The scurvy has passed."))
	else if (scurvy >= SCURVY_ONSET && prob(0.2))
		to_chat(src, SPAN_WARNING(pick("Your gums bleed.", "Your joints ache.", "An old bruise throbs.")))

// Whether scurvy shows yet (the doctor's handbook, pine_tea.dm).
/// Returns TRUE when scurvy has reached the onset level.
/mob/living/human/proc/has_scurvy()
	return scurvy >= SCURVY_ONSET

// The share of stamina recovery scurvy leaves.
/// Returns the recovery multiplier for scurvy, lower when it is worse.
/mob/living/human/proc/scurvy_recovery_factor()
	if (scurvy >= SCURVY_SEVERE)
		return 0.5
	if (scurvy >= SCURVY_ONSET)
		return 0.75
	return 1

// A line for Check Diet, or null.
/// Returns a message describing the mob's scurvy, or null if none.
/mob/living/human/proc/scurvy_text()
	if (scurvy >= SCURVY_SEVERE)
		return "You have bad scurvy. Fruit or vegetables will cure it; pine bark tea helps."
	if (scurvy >= SCURVY_ONSET)
		return "You have scurvy. Fruit or vegetables will cure it; pine bark tea helps."
	return null

#undef SEA_LEGS_MAX
#undef SEA_LEGS_FULL_MINUTES
#undef SEA_LEGS_FADE_MINUTES
#undef SEA_LEGS_SAFE
#undef SEASICK_WIND
#undef SEASICK_CHANCE
#undef SEASICK_GAP
#undef SEASICK_MOOD
#undef SCURVY_ONSET
#undef SCURVY_SEVERE
#undef SCURVY_MAX
#undef SCURVY_CURE
