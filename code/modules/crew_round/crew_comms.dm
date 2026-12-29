// ============================================================
// Crew radio channels (round maps with crews, such as a station)
// ------------------------------------------------------------
// Every crew member gets a crew headset when they join. It sits on the crew's
// common channel and also hears its department's channel; heads also hear
// the command channel. Start a message with ; to talk on the common channel,
// or with : and a department's key (":e engine is hot") to talk on that
// department's channel, if the headset carries it.
//
// Channels are named frequencies (text), so the band rules (radio_bands.dm)
// do not cut them short inside the round map; jammers still do. A move,
// a new post or a lost post rewrites the headset like the badge (access.dm).
// ============================================================

#define CREW_COMMON_CHANNEL "Crew"

/datum/department
	// The letter that sends to this department's channel after ":" (crew_comms.dm), or null for none.
	var/radio_key = null

/// Returns the channel (a named frequency) of department D.
/proc/crew_channel_of(datum/department/D)
	return D ? D.name : null

/// Returns the department whose radio key is letter, or null.
/proc/crew_department_by_key(letter)
	var/datum/crew_roster/R = crew_roster()
	if (!R || !istext(letter))
		return null
	letter = lowertext(letter)
	for (var/id in R.departments)
		var/datum/department/D = R.departments[id]
		if (D.radio_key == letter)
			return D
	return null

/// Returns the channels crew member M's headset should hear, beside the common one.
/proc/crew_channels_for(datum/crew_member/M)
	. = list()
	if (!M || !M.department)
		return
	. += crew_channel_of(M.department)
	if (!M.head)
		return
	var/datum/crew_roster/R = crew_roster()
	for (var/id in R?.departments)
		var/datum/department/D = R.departments[id]
		if (D.top_authority || M.department.top_authority)
			. |= crew_channel_of(D)

// ---------------------------------------------------------------- headset

/obj/item/weapon/radio/walkietalkie/headset/crew
	name = "crew headset"
	desc = "A crew radio headset. Start a message with ; to talk to the whole crew, or with : and a department's key to talk on that department's channel."
	freq = CREW_COMMON_CHANNEL
	// Tuning offers the crew channel by name, so it can always be set back.
	multifreq = TRUE
	multifreqlist = list(CREW_COMMON_CHANNEL)
	multifreqlist_selectable = list(CREW_COMMON_CHANNEL, 150)
	// Department channels it hears and may send on, beside its own frequency.
	var/list/channels = list()
	var/tmp/datum/mind/owner = null

/obj/item/weapon/radio/walkietalkie/headset/crew/New()
	..()
	var/list/all = world_crew_headsets()
	all |= src

/obj/item/weapon/radio/walkietalkie/headset/crew/Destroy()
	var/list/all = world_crew_headsets()
	all -= src
	owner = null
	return ..()

/obj/item/weapon/radio/walkietalkie/headset/crew/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	var/list/keys = list()
	for (var/channel in channels)
		var/datum/department/D = crew_department_named(channel)
		if (D?.radio_key)
			keys += ":[D.radio_key] [channel]"
	if (keys.len)
		to_chat(user, SPAN_NOTICE("Channels: ; [freq], [jointext(keys, ", ")]."))

/// Every crew headset in the world, so the roster can rewrite them wherever they lie.
/proc/world_crew_headsets()
	var/static/list/headsets = list()
	return headsets

/// Returns the department named channel, or null.
/proc/crew_department_named(channel)
	var/datum/crew_roster/R = crew_roster()
	for (var/id in R?.departments)
		var/datum/department/D = R.departments[id]
		if (crew_channel_of(D) == channel)
			return D
	return null

// Called from check_freq (radio.dm): a crew headset also hears its department channels.
/// Returns TRUE when receiver is a crew headset that carries channel.
/proc/radio_crew_channel_matches(obj/receiver, channel)
	var/obj/item/weapon/radio/walkietalkie/headset/crew/H = receiver
	return istype(H) && istext(channel) && (channel in H.channels)

/// Returns the frequency radio destination heard origin's message on: the department channel a crew headset sent on, else destination's own frequency.
/proc/radio_heard_freq(obj/item/weapon/radio/destination, obj/origin)
	// Any transmitter counts: a headset, a handheld or a standing radio set to a department channel.
	var/sent = (origin && origin != destination && ("freq" in origin.vars)) ? origin.vars["freq"] : null
	if (istext(sent) && radio_crew_channel_matches(destination, sent))
		return sent
	return destination?.freq

// ---------------------------------------------------------------- speaking

// Called at the start of human say (say.dm).
/// Returns the department whose channel message asks for (":e ..."), or null.
/proc/crew_channel_asked(message)
	if (length(message) < 2 || copytext(message, 1, 2) != ":")
		return null
	// The key is one letter followed by a space, so a language selector such as ":en" is left alone.
	var/after = copytext(message, 3, 4)
	if (after != "" && after != " ")
		return null
	return crew_department_by_key(copytext(message, 2, 3))

/// Sends message on department D's channel through a crew headset speaker wears. Returns TRUE when it went out.
/proc/crew_channel_send(mob/living/human/speaker, datum/department/D, message, verbage = "says")
	var/channel = crew_channel_of(D)
	for (var/obj/item/weapon/radio/walkietalkie/headset/crew/H in list(speaker.l_ear, speaker.r_ear))
		if (!H.transmitter || !H.transmitter_on || !(channel in H.channels))
			continue
		var/home = H.freq
		H.freq = channel
		radio_broadcast(H, message, speaker, verbage)
		if (!QDELETED(H))
			H.freq = home
		return TRUE
	to_chat(speaker, SPAN_WARNING("Your headset does not carry the [channel] channel."))
	return FALSE

// ---------------------------------------------------------------- roster

// Called by the roster (crew_roster.dm) after joining, assigning, taking away or moving a post.
/// Rewrites every crew headset registered to M's mind to hear their department's channels. Returns how many.
/proc/crew_comms_refresh(datum/crew_member/M)
	refresh_computers_running("manifest") // chassis.dm: open manifests show the change
	if (!M?.mind)
		return 0
	. = 0
	var/list/hear = crew_channels_for(M)
	for (var/obj/item/weapon/radio/walkietalkie/headset/crew/H in world_crew_headsets())
		if (H.owner == M.mind)
			H.channels = hear.Copy()
			civ_radio_register(H)
			.++

/// Gives M's body a crew headset registered to them when they carry none. Returns the headset.
/proc/crew_issue_headset(datum/crew_member/M)
	refresh_computers_running("manifest") // chassis.dm: a new member shows on open manifests
	var/mob/living/L = M?.mind?.current
	if (!L)
		return null
	// Reuse one only when this body carries it; one left behind (or on an old body) is replaced.
	for (var/obj/item/weapon/radio/walkietalkie/headset/crew/H in world_crew_headsets())
		if (H.owner != M.mind)
			continue
		var/atom/holder = H.loc
		while (holder && !ismob(holder) && !isturf(holder))
			holder = holder.loc
		if (holder == L)
			return H
	var/obj/item/weapon/radio/walkietalkie/headset/crew/H = new(get_turf(L))
	H.owner = M.mind
	H.channels = crew_channels_for(M)
	civ_radio_register(H)
	if (ishuman(L))
		var/mob/living/human/HU = L
		if (!HU.equip_to_slot_if_possible(H, slot_l_ear, FALSE, TRUE) && !HU.equip_to_slot_if_possible(H, slot_r_ear, FALSE, TRUE))
			HU.put_in_hands(H)
	if (H.loc != L && !ishuman(L))
		H.forceMove(L)
	return H

#undef CREW_COMMON_CHANNEL
