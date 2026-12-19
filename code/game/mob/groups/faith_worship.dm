// ============================================================
// Worship sessions at a faith's altar (clergy rebuild, PR 5).
// ------------------------------------------------------------
// Clergy (or the head) of a faith hold a worship session at one of the faith's
// altars: one minute, and the members within 3 tiles at the start who are
// still there at the end take part. Everyone who took part (the leader too)
// is Uplifted for 2 hours, at most once every 6 hours, which raises where
// their mood settles. Novices count double towards the size of the session.
// No one is uplifted by a session nobody else stayed for.
// ============================================================

#define FAITH_WORSHIP_TIME 600            // one minute
#define FAITH_WORSHIP_RANGE 3
#define FAITH_UPLIFT_LASTS 72000          // 2 hours of real time, in deciseconds
#define FAITH_UPLIFT_EVERY 216000         // 6 hours of real time, in deciseconds
#define FAITH_UPLIFT_MOOD 3

/mob/living/human/var/faith_uplifted_at = 0 // saved: world.realtime this character was last uplifted by worship

/mob/living/human/proc/faith_uplifted()
	return faith_uplifted_at && world.realtime >= faith_uplifted_at && world.realtime - faith_uplifted_at < faith_uplift_length(FAITH_UPLIFT_LASTS) // faith_houses.dm: longer in a finer house

// Called from collect_mood_rest_parts (mood_living.dm).
/mob/living/human/proc/faith_uplift_mood(list/parts)
	if (faith_uplifted())
		parts["being uplifted by worship"] = FAITH_UPLIFT_MOOD
	faith_pride_mood(parts) // faith_houses.dm
	divine_favour_mood(parts) // divine_favour.dm

/mob/living/human/proc/faith_uplift()
	if (faith_uplifted_at && world.realtime >= faith_uplifted_at && world.realtime - faith_uplifted_at < FAITH_UPLIFT_EVERY)
		return FALSE
	faith_uplifted_at = world.realtime
	next_mood_rest_check = 0
	to_chat(src, SPAN_NOTICE("You leave the worship uplifted."))
	return TRUE

// Who may take part: conscious members of the faith not barred from worship.
/obj/structure/altar/proc/faith_worshippers()
	. = list()
	for (var/mob/living/human/A in range(FAITH_WORSHIP_RANGE, loc))
		if (A.stat == CONSCIOUS && A.religion == religion && A.faith_may_worship())
			. += A

// Novices count double towards the size of the session.
/proc/faith_worship_weight(list/attendees)
	. = 0
	for (var/mob/living/human/A in attendees)
		. += A.faith_rank_now() == "novice" ? 2 : 1

/mob/living/human/proc/faith_hold_worship(obj/structure/altar/A)
	if (!istype(A) || QDELETED(A) || A.religion != religion)
		return FALSE
	if (!(faith_rank_now() in list("clergy", "head")) || !faith_may_worship())
		return FALSE
	if (faith_interdicted(religion, get_turf(A)))
		to_chat(src, SPAN_WARNING("An interdict forbids worship of the [religion] faith here."))
		return FALSE
	if (A.session)
		to_chat(src, SPAN_WARNING("A worship session is already being held here."))
		return FALSE
	if (!A.faith_site_ready(src)) // faith_holy_sites.dm
		return FALSE
	A.session = TRUE
	A.visible_message("[src] starts holding a worshipping session of the [religion] religion...")
	var/list/start = A.faith_worshippers()
	var/held = A.faith_site_hold(src, FAITH_WORSHIP_TIME, start)
	A.session = FALSE
	if (!held || QDELETED(A))
		A.visible_message("[src] breaks off the worship.")
		return FALSE
	var/list/attendees = list()
	for (var/mob/living/human/M in A.faith_worshippers())
		if (M != src && (M in start) && A.faith_site_took_part(M))
			attendees += M
	attendees = A.faith_site_cap(attendees)
	A.visible_message("[src] finishes the worshipping session of the [religion] religion.")
	if (!attendees.len)
		to_chat(src, SPAN_NOTICE("No one stayed to worship with you."))
		return FALSE
	var/weight = faith_worship_weight(attendees)
	attendees += src
	for (var/mob/living/human/M in attendees)
		M.need_note_prayer() // needs_focus.dm
		if (M.faith_uplift())
			divine_trial_note(M, "worship", 1, A) // divine_trials.dm
			divine_trial_note(M, "pilgrimage", 1, A)
		M.faith_sanct_note_worship() // faith_sanctity.dm
		M.faith_penance_worship(attendees.len)
	log_game("[key_name(src)] held a worship session of [religion] at [A.x],[A.y],[A.z] with [attendees.len - 1] attendee\s (weight [weight]).")
	faith_house_after_worship(A) // faith_houses.dm
	faith_god_worship(A, attendees, weight) // faith_altars.dm
	return TRUE

#undef FAITH_WORSHIP_TIME
#undef FAITH_WORSHIP_RANGE
#undef FAITH_UPLIFT_LASTS
#undef FAITH_UPLIFT_EVERY
#undef FAITH_UPLIFT_MOOD
