// ============================================================
// Worship sessions, private prayer, and pastoral rites at a faith's altar.
// ------------------------------------------------------------
// Active movable services (30s for Priests, 45s otherwise): Liturgy, Procession,
// Sacred Feast, and Funeral. The leader may move within 3 tiles of the altar.
// Lay participation builds Fervor (1.0x to 1.5x Uplifted duration and temple
// feed). Private reflection/prayer restores +200 NEED_PRAY (30m cooldown); a
// communal service restores full NEED_PRAY (+400).
// ============================================================

#define FAITH_WORSHIP_TIME 450            // 45 seconds (30s for Priests)
#define FAITH_PRIEST_WORSHIP_TIME 300
#define FAITH_WORSHIP_RANGE 3
#define FAITH_PRIEST_RANGE 5
#define FAITH_CULTIST_RANGE 2
#define FAITH_UPLIFT_LASTS 72000          // 2 hours of real time, in deciseconds
#define FAITH_UPLIFT_EVERY 216000         // 6 hours of real time, in deciseconds
#define FAITH_UPLIFT_MOOD 3
#define FAITH_PRIEST_UPLIFT_MOOD 5
#define FAITH_PRIVATE_PRAY_CD 18000       // 30 minutes
#define FAITH_COUNSEL_CD 216000           // 6 hours
#define FAITH_LAST_RITES_WINDOW 6000      // 10 minutes
#define FAITH_SERVICE_STEP 50             // 5s active ticks (no frozen do_after)

/mob/living/human
	var/faith_uplifted_at = 0 // saved: world.realtime this character was last uplifted by worship
	var/faith_uplift_fervor = 1 // saved: fervor multiplier (1.0-1.5x) from last worship service
	var/last_rites_until = 0  // saved: world.realtime expiry of active Last Rites window
	var/last_rites_by_priest = FALSE
	var/tmp/faith_private_pray_next = 0
	var/tmp/faith_counsel_next = 0
	var/tmp/faith_wheel_mood_next = 0
	var/tmp/faith_canon_mood_next = 0
	var/tmp/faith_vigil_feed_next = 0

/// Strips active Last Rites (called on Track 1 Tier 3-5 deliberate erasure).
/mob/living/human/proc/strip_last_rites()
	last_rites_until = 0
	last_rites_by_priest = FALSE

/// TRUE when this character holds a valid Last Rites grace window.
/mob/living/human/proc/has_last_rites()
	return last_rites_until && world.realtime < last_rites_until

/mob/living/human/proc/faith_uplifted()
	var/mult = isnum(faith_uplift_fervor) ? clamp(faith_uplift_fervor, 1, 1.5) : 1
	return faith_uplifted_at && world.realtime >= faith_uplifted_at && world.realtime - faith_uplifted_at < faith_uplift_length(FAITH_UPLIFT_LASTS) * mult // faith_houses.dm: longer in a finer house

// Called from collect_mood_rest_parts (mood_living.dm).
/mob/living/human/proc/faith_uplift_mood(list/parts)
	if (faith_uplifted())
		var/mood_bonus = religion_style == "Priests" ? FAITH_PRIEST_UPLIFT_MOOD : FAITH_UPLIFT_MOOD
		parts["being uplifted by worship"] = mood_bonus
	faith_pride_mood(parts) // faith_houses.dm
	divine_favour_mood(parts) // divine_favour.dm

/mob/living/human/proc/faith_uplift(fervor = 1)
	if (faith_uplifted_at && world.realtime >= faith_uplifted_at && world.realtime - faith_uplifted_at < FAITH_UPLIFT_EVERY)
		return FALSE
	faith_uplifted_at = world.realtime
	faith_uplift_fervor = clamp(isnum(fervor) ? fervor : 1, 1, 1.5)
	next_mood_rest_check = 0
	to_chat(src, SPAN_NOTICE("You leave the worship uplifted."))
	return TRUE

// Tradition-aware sanctuary reach.
/obj/structure/altar/proc/faith_service_range(mob/living/human/leader = null)
	var/style = (istype(leader) && leader.religion_style) ? leader.religion_style : faith_style(religion)
	if (style == "Priests")
		return FAITH_PRIEST_RANGE
	if (style == "Cultists")
		return FAITH_CULTIST_RANGE
	return FAITH_WORSHIP_RANGE

// Who may take part: conscious members of the faith not barred from worship.
/obj/structure/altar/proc/faith_worshippers(mob/living/human/leader = null)
	. = list()
	var/reach = faith_service_range(leader)
	for (var/mob/living/human/A in range(reach, loc))
		if (A.stat == CONSCIOUS && A.religion == religion && A.faith_may_worship())
			. += A

// Novices count double towards the size of the session.
/proc/faith_worship_weight(list/attendees)
	. = 0
	for (var/mob/living/human/A in attendees)
		. += A.faith_rank_now() == "novice" ? 2 : 1

// Active movable service loop: leader may move within 3 tiles of the altar.
/obj/structure/altar/proc/faith_hold_movable(mob/living/human/leader, duration)
	var/elapsed = 0
	var/turf/anchor = get_turf(src)
	while (elapsed < duration)
		sleep(FAITH_SERVICE_STEP)
		elapsed += FAITH_SERVICE_STEP
		if (QDELETED(src) || QDELETED(leader) || leader.stat != CONSCIOUS || leader.incapacitated())
			return FALSE
		if (!anchor || leader.z != anchor.z || get_dist(leader, anchor) > FAITH_WORSHIP_RANGE)
			return FALSE
	return TRUE

// Fervor multiplier (1.0x to 1.5x) from active congregation size and nearby candles/fires.
/obj/structure/altar/proc/faith_compute_fervor(list/attendees)
	var/bonus = min(0.3, 0.05 * max(0, attendees.len - 1))
	for (var/obj/item/weapon/flame/candle/C in range(3, loc))
		if (C.lit)
			bonus += 0.05
			break
	for (var/obj/structure/oven/O in range(3, loc))
		if (O.on)
			bonus += 0.05
			break
	return clamp(1 + bonus, 1, 1.5)

/mob/living/human/proc/faith_hold_worship(obj/structure/altar/A, form = "Liturgy")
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
	var/hushed = religion_style == "Cultists"
	var/duration = religion_style == "Priests" ? FAITH_PRIEST_WORSHIP_TIME : FAITH_WORSHIP_TIME
	A.session = TRUE
	if (hushed)
		to_chat(src, SPAN_NOTICE("You begin hushed rites of [religion]."))
	else
		A.visible_message("[src] starts holding a [lowertext(form)] of the [religion] religion.")
	var/list/start = A.faith_worshippers(src)
	var/held = istype(A, /obj/structure/altar/holy_site/stupa) ? A.faith_site_hold(src, duration, start) : A.faith_hold_movable(src, duration)
	A.session = FALSE
	if (!held || QDELETED(A))
		if (!hushed)
			A.visible_message("[src] breaks off the [lowertext(form)].")
		return FALSE
	var/list/attendees = list()
	for (var/mob/living/human/M in A.faith_worshippers(src))
		if (M != src && (M in start) && A.faith_site_took_part(M))
			attendees += M
	attendees = A.faith_site_cap(attendees)
	if (!hushed)
		A.visible_message("[src] finishes the [lowertext(form)] of the [religion] religion.")
	if (!attendees.len)
		to_chat(src, SPAN_NOTICE("No one stayed to worship with you."))
		return FALSE
	var/fervor = A.faith_compute_fervor(attendees)
	var/weight = faith_worship_weight(attendees) * fervor
	if (religion_style == "Priests")
		weight *= 1.25
	attendees += src
	for (var/mob/living/human/M in attendees)
		M.need_note_prayer(NEED_VALUE_MAX) // needs_focus.dm: full communal satisfaction
		if (M.faith_uplift(fervor))
			divine_trial_note(M, "worship", 1, A) // divine_trials.dm
			divine_trial_note(M, "pilgrimage", 1, A)
		M.faith_sanct_note_worship() // faith_sanctity.dm
		M.faith_penance_worship(attendees.len)
		if (form == "Procession")
			M.adjust_mood(1, "pilgrim's stride")
	log_game("[key_name(src)] held a [lowertext(form)] of [religion] at [A.x],[A.y],[A.z] with [attendees.len - 1] attendee\s (weight [round(weight, 0.1)], fervor [round(fervor, 0.01)]x).")
	faith_house_after_worship(A, attendees) // faith_houses.dm
	faith_god_worship(A, attendees, round(weight)) // faith_altars.dm
	SEND_SIGNAL(divine_signal_bus_get(), COMSIG_FAITH_SERVICE_DONE, src, A, attendees, weight, fervor)
	return TRUE

/// Private reflection or prayer (10s, +200 NEED_PRAY, 30m cooldown).
/mob/living/human/proc/faith_private_prayer(atom/focus = null)
	if (stat != CONSCIOUS || incapacitated())
		return FALSE
	if (world.time < faith_private_pray_next)
		to_chat(src, SPAN_NOTICE("You have already taken a quiet moment recently."))
		return FALSE
	to_chat(src, SPAN_NOTICE("You pause for quiet reflection and prayer..."))
	if (!do_after(src, 100, focus || src) || stat != CONSCIOUS || incapacitated() || world.time < faith_private_pray_next)
		return FALSE
	faith_private_pray_next = world.time + FAITH_PRIVATE_PRAY_CD
	need_note_prayer(200)
	to_chat(src, SPAN_NOTICE("You finish your quiet reflection."))
	return TRUE

/// Last Rites (15s on crit/dying): grants a 10m window for Tier 0-2 deaths.
/mob/living/human/proc/faith_last_rites(mob/living/human/target)
	if (!istype(target) || target == src || target.stat == DEAD || !within_reach(src, target, 2))
		return FALSE
	if (!(faith_rank_now() in list("clergy", "head")) || !faith_may_worship())
		return FALSE
	visible_message(SPAN_NOTICE("[src] begins last rites for [target]."), SPAN_NOTICE("You begin last rites for [target]."))
	if (!do_after(src, 150, target) || QDELETED(target) || !within_reach(src, target, 2))
		return FALSE
	var/is_priest = religion_style == "Priests"
	target.last_rites_until = world.realtime + (is_priest ? FAITH_LAST_RITES_WINDOW * 2 : FAITH_LAST_RITES_WINDOW)
	target.last_rites_by_priest = is_priest
	to_chat(target, SPAN_NOTICE("You feel steadied by the last rites of [religion]."))
	to_chat(src, SPAN_NOTICE("You complete last rites for [target]."))
	log_game("[key_name(src)] gave last rites to [key_name(target)] ([religion]).")
	return TRUE

/// Pastoral Counsel / Confession (15s): eases grief/mood shock (6h CD).
/mob/living/human/proc/faith_pastoral_counsel(mob/living/human/target)
	if (!istype(target) || target == src || target.stat != CONSCIOUS || !within_reach(src, target, 2))
		return FALSE
	if (!(faith_rank_now() in list("clergy", "head")) || !faith_may_worship())
		return FALSE
	if (world.time < target.faith_counsel_next)
		to_chat(src, SPAN_NOTICE("[target.real_name] has received counsel recently."))
		return FALSE
	visible_message(SPAN_NOTICE("[src] speaks quietly in counsel with [target]."), SPAN_NOTICE("You offer counsel to [target]."))
	if (!do_after(src, 150, target) || QDELETED(target) || !within_reach(src, target, 2))
		return FALSE
	target.faith_counsel_next = world.time + FAITH_COUNSEL_CD
	var/relief = religion_style == "Priests" ? 4 : 2
	target.adjust_mood(relief, "pastoral counsel")
	to_chat(target, SPAN_NOTICE("You feel lighter after speaking with [src]."))
	return TRUE

/obj/item/weapon/paper
	var/oath_witnessed = FALSE // saved: stamped only by faith_witness_oath()

/// Sworn Oath before clergy over an altar: creates a signed Oath Charter paper.
/mob/living/human/proc/faith_witness_oath(mob/living/human/A, mob/living/human/B, oath_text)
	if (!istype(A) || !istype(B) || A == B || !length(trim(oath_text)))
		return FALSE
	if (!(faith_rank_now() in list("clergy", "head")) || !faith_may_worship())
		return FALSE
	if (!within_reach(src, A, 3) || !within_reach(src, B, 3))
		return FALSE
	var/obj/item/weapon/paper/charter = new /obj/item/weapon/paper(get_turf(src))
	charter.name = "Oath Charter: [A.real_name] & [B.real_name]"
	charter.oath_witnessed = TRUE
	charter.info = "<b>Sworn Oath before [html_encode(religion)]</b><br>[html_encode(A.real_name)] and [html_encode(B.real_name)] swear:<br><i>[html_encode(copytext(trim(oath_text), 1, 241))]</i><br>Witnessed by [html_encode(real_name)]."
	put_in_hands(charter)
	visible_message(SPAN_NOTICE("[src] witnesses a sworn oath between [A] and [B]."))
	log_game("[key_name(src)] witnessed an oath charter between [key_name(A)] and [key_name(B)] ([religion]).")
	SEND_SIGNAL(divine_signal_bus_get(), COMSIG_OATH_SWORN, src, A, B, charter)
	return charter

#undef FAITH_WORSHIP_TIME
#undef FAITH_PRIEST_WORSHIP_TIME
#undef FAITH_WORSHIP_RANGE
#undef FAITH_PRIEST_RANGE
#undef FAITH_CULTIST_RANGE
#undef FAITH_UPLIFT_LASTS
#undef FAITH_UPLIFT_EVERY
#undef FAITH_UPLIFT_MOOD
#undef FAITH_PRIEST_UPLIFT_MOOD
#undef FAITH_PRIVATE_PRAY_CD
#undef FAITH_COUNSEL_CD
#undef FAITH_LAST_RITES_WINDOW
#undef FAITH_SERVICE_STEP
