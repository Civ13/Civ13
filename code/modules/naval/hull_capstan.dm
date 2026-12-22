// ============================================================
// Weighing anchor and trimming sail (docs/hull-ledger.md)
// ------------------------------------------------------------
// Life-at-sea phase 1b: two more jobs for a ship's crew.
//
// - Weighing anchor. "Weigh anchor" at the tiller of a boat or ship used to
//   be instant. Now whoever gives the order heaves her anchors up, which
//   takes HULL_WEIGH_PER_TILE deciseconds per tile of holding (a killick 8
//   seconds, an iron anchor 20). A capstan on her deck shares the work: every
//   other person standing beside a capstan when the order is given adds a
//   pair of hands. Lines to a mooring alone are cast off at once, and small
//   craft are not held up at all.
// - Trimming sail. When a hull under sail comes about, her set sails are
//   taken aback: each pushes HULL_ABACK_PUSH of what it did until a hand
//   trims it at its mast. Setting, reefing or furling a sail trims it too.
// ============================================================

#define HULL_WEIGH_PER_TILE 2
#define HULL_ABACK_PUSH 0.5
#define HULL_TRIM_TIME 20
#define SHANTY_BEAT (2 SECONDS)
#define SHANTY_VERSE_BEATS 6
#define SHANTY_HEARING_RANGE 5
#define SHANTY_HEARING_CHECK 5

/obj/structure/hull_capstan
	name = "capstan"
	desc = "A wooden drum on an upright spindle, with bars for the crew to heave on. Built on a ship's deck, it shares the work of weighing her anchors: everyone standing beside it when the anchor is weighed adds a pair of hands."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "capstan"
	layer = 3.1
	density = TRUE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE
	flammable = TRUE

/obj/structure/hull_capstan/examine(mob/user, distance = -1)
	. = ..()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	if (L && L.craft)
		to_chat(user, SPAN_NOTICE("Aboard the [L.craft.name]. Weighing her anchors by hand takes [round(L.weigh_time() / 10)] seconds; each hand beside a capstan shares it."))
	else
		to_chat(user, SPAN_NOTICE("It turns nothing here. A capstan has to be built on the deck of a commissioned hull."))

/obj/structure/hull_capstan/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	if (!L || !L.craft || !L.craft.anchored || L.weigh_time() <= 0)
		return ..()
	L.toggle_shanty_hand(H, src)

/datum/hull_ledger
	var/tmp/datum/anchor_shanty/anchor_shanty
	// Hands who answer her shanties, each with the capstan they stand at.
	// Joining before the call is allowed; walking away from it drops out.
	var/tmp/list/shanty_hands

/// Returns TRUE when H is fit and near capstan C on the hull's deck to join the shanty.
/datum/hull_ledger/proc/shanty_hand_ready(mob/living/human/H, obj/structure/hull_capstan/C)
	return !QDELETED(H) && !QDELETED(C) && !H.stat && !H.lying && !H.restrained() && deck_holds(get_turf(H)) && H.z == C.z && within_reach(H, C) && hull_ledger_at(get_turf(C)) == src

/// Has H join or leave the capstan shanty chorus.
/datum/hull_ledger/proc/toggle_shanty_hand(mob/living/human/H, obj/structure/hull_capstan/C)
	if (anchor_shanty && anchor_shanty.leader == H)
		to_chat(H, SPAN_NOTICE("You are already leading the shanty."))
		return
	if (!shanty_hand_ready(H, C))
		return
	if (shanty_hands && (H in shanty_hands))
		shanty_hands -= H
		to_chat(H, SPAN_NOTICE("You drop out of the shanty chorus."))
		return
	LAZYINITLIST(shanty_hands)
	shanty_hands[H] = C
	to_chat(H, SPAN_NOTICE(anchor_shanty ? "You join the shanty chorus." : "You will answer the next anchor shanty."))

// Session-only and cosmetic. The browser owns the verse, audio and mute setting.
/datum/anchor_shanty
	var/datum/hull_ledger/ledger
	var/obj/structure/hull_tiller/helm
	var/mob/living/human/leader
	var/session
	var/deadline
	var/beat = 0
	var/timer
	var/hearing_timer
	var/beat_ends
	// Set when the anchor comes up: let the last line finish on its own.
	var/quiet_end = FALSE
	var/list/listeners = list()

/datum/anchor_shanty/New(datum/hull_ledger/L, obj/structure/hull_tiller/T, mob/living/human/H, duration)
	..()
	ledger = L
	helm = T
	leader = H
	session = md5("[world.realtime]|[world.time]|\ref[src]|[rand(1, 1000000000)]")
	deadline = world.time + duration

/datum/anchor_shanty/Destroy()
	if (timer)
		deltimer(timer)
	if (hearing_timer)
		deltimer(hearing_timer)
	if (!quiet_end)
		for (var/client/C in listeners)
			C.chat?.send_shanty_cue(session, 0, 0)
	if (ledger && ledger.anchor_shanty == src)
		ledger.anchor_shanty = null
	listeners = null
	ledger = null
	helm = null
	leader = null
	return ..()

/// Returns TRUE when H is able and aboard the hull.
/datum/anchor_shanty/proc/fit_aboard(mob/living/human/H)
	return !QDELETED(H) && !H.stat && !H.lying && !H.restrained() && ledger.deck_holds(get_turf(H))

/// Returns TRUE while the anchor shanty should continue, with the helm, ledger and crew still in place.
/datum/anchor_shanty/proc/working()
	return !QDELETED(helm) && !QDELETED(ledger) && helm.craft == ledger.craft && ledger.craft?.anchored && !helm.voyage && !helm.crossing_hold_current() && fit_aboard(leader) && leader.z == helm.z && within_reach(leader, helm) && world.time < deadline

// Use the singer for a call and only the capstans actually answering for a
// response. A chorus heard from multiple capstans is still one voice cue.
/// Returns the sources of the current beat: the leader on odd beats, the chorus capstans otherwise.
/datum/anchor_shanty/proc/beat_sources()
	if (beat % 2)
		return list(leader)
	. = list()
	for (var/mob/living/human/H in ledger.shanty_hands)
		var/obj/structure/hull_capstan/C = ledger.shanty_hands[H]
		if (H == leader || !ledger.shanty_hand_ready(H, C))
			ledger.shanty_hands -= H
		else if (H.client)
			. |= C

/// Returns how loudly mob M hears the shanty from source, or 0 if they cannot hear it.
/datum/anchor_shanty/proc/listener_volume(atom/source, mob/living/M)
	var/turf/origin = get_turf(source)
	var/turf/target = get_turf(M)
	if (!origin || !target || origin.z != target.z || !istype(M) || M.stat || M.ear_deaf > 0 || !ledger.deck_holds(target))
		return 0
	// get_dist returns -1 for the same turf, not zero.
	return local_performance_volume(origin == target ? 0 : get_dist(origin, target), SHANTY_HEARING_RANGE)

// Check only the recipients of the current beat between cues. The full
// earshot query runs again for the next beat. A stale client or deck departure
// doesn't stay subscribed to the rest of the song.
/// Drops listeners that are out of range of the shanty and ends it if the work stopped.
/datum/anchor_shanty/proc/check_listener_range()
	hearing_timer = null
	if (!working())
		qdel(src)
		return
	var/list/sources = beat_sources()
	for (var/client/C in listeners.Copy())
		var/in_range = FALSE
		for (var/atom/source in sources)
			if (listener_volume(source, C.mob))
				in_range = TRUE
				break
		if (!in_range)
			C.chat?.send_shanty_cue(session, 0, 0)
			listeners -= C
	if (listeners.len && world.time + SHANTY_HEARING_CHECK < beat_ends)
		hearing_timer = addtimer(CALLBACK(src, PROC_REF(check_listener_range)), SHANTY_HEARING_CHECK, TIMER_STOPPABLE)

/// Advances the shanty to its next beat, or ends it if the work stopped.
/datum/anchor_shanty/proc/next_beat()
	timer = null
	if (hearing_timer)
		deltimer(hearing_timer)
		hearing_timer = null
	if (!working())
		qdel(src)
		return
	if (beat >= SHANTY_VERSE_BEATS)
		// Sing the verse again while the work lasts, as a new cue session.
		beat = 0
		session = md5("[session]|[world.time]|[rand(1, 1000000000)]")
	beat++
	// Clients accept whole deciseconds only; never send a fractional last beat.
	var/duration = max(1, round(min(SHANTY_BEAT, deadline - world.time)))
	beat_ends = world.time + duration
	var/list/nearby = list()
	for (var/atom/source in beat_sources())
		for (var/mob/living/M in hearers(SHANTY_HEARING_RANGE, source))
			if (!M.client)
				continue
			var/volume = listener_volume(source, M)
			if (volume && (!nearby[M.client] || volume > nearby[M.client]))
				nearby[M.client] = volume
	for (var/client/C in listeners - nearby)
		C.chat?.send_shanty_cue(session, 0, 0)
	listeners = nearby
	for (var/client/C in listeners)
		C.chat?.send_shanty_cue(session, beat, duration, listeners[C])
	if (listeners.len && duration > SHANTY_HEARING_CHECK)
		hearing_timer = addtimer(CALLBACK(src, PROC_REF(check_listener_range)), SHANTY_HEARING_CHECK, TIMER_STOPPABLE)
	timer = addtimer(CALLBACK(src, PROC_REF(next_beat)), duration, TIMER_STOPPABLE)

// ---- Weighing anchor ----

// Deciseconds one person takes to weigh her anchors, or 0 when it is instant.
/// Returns the time needed to weigh anchor, from the hull's holding power.
/datum/hull_ledger/proc/weigh_time()
	if (!needs_anchor() || grounded)
		return 0
	var/power = holding()
	return power * HULL_WEIGH_PER_TILE

// Everyone but H standing beside a capstan on her deck, awake and on their feet.
/// Returns the list of crew working the capstan, optionally including H.
/datum/hull_ledger/proc/capstan_hands(mob/living/human/H = null)
	. = list()
	if (!craft || !craft.body)
		return
	for (var/turf/T in craft.body.cells())
		var/obj/structure/hull_capstan/C = locate() in T // any storey: a hull carries everything on her, whatever deck it is on
		if (!C)
			continue
		for (var/mob/living/human/M in range(1, C))
			if (storey_out_of_reach(C, M))
				continue
			if (M == H || (M in .) || M.stat || M.lying || M.restrained() || !deck_holds(get_turf(M)))
				continue
			. += M

// H at the tiller orders her anchor weighed. TRUE once it is up.
/// Has H weigh the craft's anchor, faster with capstan hands. Returns TRUE when the anchor came up.
/obj/structure/hull_tiller/proc/weigh_anchor(mob/living/human/H, with_shanty = FALSE)
	var/datum/hull_ledger/L = craft ? craft.ledger : null
	var/time = L ? L.weigh_time() : 0
	if (time <= 0)
		craft.set_anchor(FALSE)
		return TRUE
	var/list/hands = L.capstan_hands(H)
	time = round(time / (1 + hands.len))
	if (hands.len)
		craft.crew_message(SPAN_NOTICE("[H] at the tiller: all hands to the capstan! [english_list(hands)] heave[hands.len == 1 ? "s" : ""] her anchor up."))
	else
		H.visible_message(SPAN_NOTICE("[H] starts hauling in the [craft.name]'s anchor cable."), SPAN_NOTICE("You start weighing her anchor alone. A capstan with hands beside it would make quicker work of it."))
	var/datum/anchor_shanty/verse
	if (with_shanty && L && !L.anchor_shanty)
		verse = new(L, src, H, time)
		L.anchor_shanty = verse
		to_chat(H, SPAN_NOTICE("You strike up a shanty. Hands beside a capstan can click it to answer the chorus."))
		for (var/mob/living/human/M in hands)
			if (!L.shanty_hands || !(M in L.shanty_hands))
				to_chat(M, SPAN_NOTICE("[H] strikes up a shanty. Click the capstan to join the chorus; click again to drop out."))
		verse.next_beat()
	var/done = hull_wait(H, time, src)
	if (verse && !QDELETED(verse))
		verse.quiet_end = done
		qdel(verse)
	if (!done || !craft || !craft.anchored || !within_reach(H, src))
		to_chat(H, SPAN_WARNING("Her anchor is still down."))
		return FALSE
	if (L && L.anchor_shanty)
		qdel(L.anchor_shanty)
	craft.set_anchor(FALSE)
	hull_duty_done(H)
	for (var/mob/living/human/M in hands)
		if (!QDELETED(M) && !M.stat)
			hull_duty_done(M)
	return TRUE

// ---- Trimming sail ----

/obj/structure/vehicleparts/movement/sail
	// Taken aback by her coming about, until a hand trims it.
	var/aback = FALSE

// Her set sails are taken aback when she comes about (from /datum/craft/on_turn).
/// Turns the hull's ready sails aback and returns how many were turned.
/datum/hull_ledger/proc/sails_taken_aback()
	. = 0
	if (!craft || hull_class() == HULL_CLASS_SMALL)
		return
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/M = D.source
		if (!istype(M) || QDELETED(M) || !M.handled_here() || M.aback || !D.ready())
			continue
		M.aback = TRUE
		.++
	if (.)
		craft.sail_trim()
		craft.crew_message(SPAN_WARNING("Coming about, the [craft.name]'s sails are taken aback: [.] sail\s pull[. == 1 ? "s" : ""] half as hard until trimmed at the mast."))

/// Returns the push multiplier of the sail, reduced when it is aback.
/obj/structure/vehicleparts/movement/sail/proc/aback_push()
	return aback ? HULL_ABACK_PUSH : 1

// H trims this sail. TRUE when it was done.
/// Has H trim an aback sail to the wind. Returns TRUE when it was trimmed.
/obj/structure/vehicleparts/movement/sail/proc/trim_sail(mob/living/human/H)
	if (!aback || !handled_here() || handling || !istype(H))
		return FALSE
	handling = TRUE
	H.visible_message(SPAN_NOTICE("[H] hauls on the sheets of \the [src]."), SPAN_NOTICE("You trim the sail to the wind."))
	var/done = hull_wait(H, HULL_TRIM_TIME, src)
	handling = FALSE
	if (!done || QDELETED(src) || !aback)
		return FALSE
	aback = FALSE
	var/datum/craft/C = isturf(loc) ? craft_at(loc) : null
	if (C && C.ledger)
		C.sail_trim()
	to_chat(H, SPAN_NOTICE("The sail draws again."))
	hull_duty_done(H)
	return TRUE

// Sails aback, for the ship's work.
/// Returns how many of the hull's sails are currently aback.
/datum/hull_ledger/proc/sails_aback()
	. = 0
	if (!craft)
		return
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/M = D.source
		if (istype(M) && !QDELETED(M) && M.aback)
			.++

#undef HULL_WEIGH_PER_TILE
#undef HULL_ABACK_PUSH
#undef HULL_TRIM_TIME

#undef SHANTY_BEAT
#undef SHANTY_VERSE_BEATS
#undef SHANTY_HEARING_RANGE
#undef SHANTY_HEARING_CHECK
