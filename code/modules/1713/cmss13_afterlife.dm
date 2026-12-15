// Death notices for ghosts, last words when succumbing and the time since
// death on a body. Ideas from CM-SS13 (cmss13-devs/cmss13, AGPL-3.0): the
// observer death announcements, last words on succumb and the "dead for"
// line when examining a corpse. Reimplemented for Civ13.

//////////////////////////////////////////////////////////////////////////////
// DEATH NOTICES: ghosts hear who died and where, with a link to follow.
//////////////////////////////////////////////////////////////////////////////

/client/var/tmp/no_death_notices = FALSE

/// Returns the death notice text that ghosts see when H dies.
/proc/death_notice_text(mob/living/human/H, mob/observer/ghost/G)
	if (G && G.is_spirit()) // spirit_observe.dm: spirits learn who, not where
		return "<span class='deadsay'><b>[names_masked() ? capitalize(G.known_name_of(H, FALSE)) : H.get_visible_name()]</b> has died.</span>"
	var/area/A = get_area(H)
	var/where = A ? " in [A.name]" : ""
	var/link = G ? " (<a href='?src=\ref[G];track=\ref[H]'>follow</a>)" : ""
	// On masked worlds only admin ghosts learn the real name (recognition.dm).
	var/who = (G && names_masked()) ? capitalize(G.known_name_of(H, FALSE)) : round_fact_name(H)
	return "<span class='deadsay'><b>[who]</b> has died[where].[link]</span>"

// Only player characters: a body with a mind or a key.
/// Returns TRUE when a death notice should be sent for H.
/proc/death_notice_wanted(mob/living/human/H)
	return istype(H) && !istype(H, /mob/living/human/corpse) && (H.mind || H.ckey)

/// Sends a death notice for H to every ghost that wants one. Returns the number sent.
/proc/send_death_notices(mob/living/human/H)
	var/n = 0
	if (!death_notice_wanted(H))
		return n
	for (var/mob/observer/ghost/G in dead_mob_list)
		if (!G.client || G.client.no_death_notices)
			continue
		if (G.mind && G.mind.current == H)
			continue
		to_chat(G, death_notice_text(H, G))
		n++
	return n

/// Death hook that sends ghosts a notice that H died. Always returns TRUE.
/hook/death/proc/ghost_death_notices(mob/living/human/H, gibbed)
	send_death_notices(H)
	return TRUE

/// Ghost verb that toggles hearing who dies and where.
/mob/observer/ghost/verb/toggle_death_notices()
	set name = "Toggle Death Notices"
	set category = "Ghost"
	set desc = "Hear who dies and where while you watch."
	if (!client)
		return
	client.no_death_notices = !client.no_death_notices
	to_chat(src, "<span class='notice'>Death notices [client.no_death_notices ? "off" : "on"].</span>")

//////////////////////////////////////////////////////////////////////////////
// LAST WORDS: succumbing lets you say one final line to those nearby.
//////////////////////////////////////////////////////////////////////////////

#define LAST_WORDS_MAX 120

/datum/fallen_roll/var/list/last_words = list() // name -> text, team rounds

/// Returns text cleaned and trimmed as last words, or null when empty.
/proc/clean_last_words(text)
	text = trim(sanitize(text, LAST_WORDS_MAX))
	return length(text) ? text : null

/// Makes this mob speak their last words to people within three tiles and records them for the fallen roll.
/mob/living/human/proc/say_last_words(text)
	text = clean_last_words(text)
	if (!text)
		return null
	for (var/mob/M in hearers(3, get_turf(src)))
		var/who = names_masked() ? capitalize(M.known_name_of(src)) : real_name
		to_chat(M, "<span class='notice'><b>[who]</b> whispers with a last breath, \"[text]\"</span>")
	if (team_round_active() && fallen_roll && faction_text)
		fallen_roll.last_words[round_fact_name(src)] = text
	log_say("[key_name(src)] last words: [text]")
	return text

/mob/living/human/succumb()
	if (map && map.ID == MAP_WIZARD_BOY)
		var/area/H_area = get_area(src)
		if (H_area && istype(H_area, /area/caribbean/houses/nml_three))
			to_chat(src, "<span class = 'notice'>You cannot succumb while in prison.</span>")
			return
	if (getTotalDmg() <= 50)
		to_chat(src, "<span class = 'notice'>You can only succumb when you are badly hurt (more than 50 total damage). You have [round(getTotalDmg())].</span>")
		return
	if (WWinput(src, "Are you sure you want to succumb? You only live once.", "", "Cancel", list("Succumb", "Cancel")) != "Succumb")
		return
	if (stat == DEAD)
		return
	var/words = player_input(src, "Any last words? Leave it empty to say nothing.", "Last Words", null, "text", null, TRUE)
	if (stat == DEAD)
		return
	if (words)
		say_last_words(words)
	adjustBrainLoss(300)
	death()
	to_chat(src, "<span class = 'notice'>You have given up life and succumbed to death.</span>")

/// Returns the last words lines shown for the fallen roll, capped to a few entries.
/datum/fallen_roll/proc/last_words_lines()
	var/list/out = list()
	var/shown = 0
	for (var/name in last_words)
		if (++shown > 6)
			break
		out += "<b>[name]</b>: \"[last_words[name]]\""
	return out

/// Round end hook that announces the fallen roll's last words.
/hook/roundend/proc/announce_last_words()
	if (!fallen_roll)
		return TRUE
	var/list/lines = fallen_roll.last_words_lines()
	if (lines.len)
		to_chat(world, "<br><span class='notice'><big><b>Last words</b></big></span>")
		for (var/line in lines)
			to_chat(world, "<span class='notice'>[line]</span>")
	return TRUE

#undef LAST_WORDS_MAX

//////////////////////////////////////////////////////////////////////////////
// TIME SINCE DEATH: examining a body gives a rough time; medics also learn
// whether a defibrillator could still help.
//////////////////////////////////////////////////////////////////////////////

/// Returns readable text for how long ago something happened, given deciseconds.
/proc/time_since_death_text(deciseconds)
	var/minutes = round(deciseconds / 600)
	if (minutes < 1)
		return "moments ago"
	if (minutes < 60)
		return "about [minutes] minute\s ago"
	var/hours = round(minutes / 60)
	return "about [hours] hour\s ago"

// FALSE when nothing can bring them back; wounds or blood loss that only
// need treating first still count as revivable (resuscitation.dm).
/// Returns TRUE when this mob is dead and nothing prevents reviving them.
/mob/living/human/proc/revivable_now()
	return stat == DEAD && !resuscitation_blocker(FALSE)

/// Returns lines describing how long ago this mob died and whether they can be revived, for user.
/mob/living/human/proc/death_time_lines(mob/user)
	var/list/out = list()
	if (stat != DEAD || !timeofdeath || timeofdeath > world.time)
		return out
	out += "[src] died [time_since_death_text(world.time - timeofdeath)]."
	if (ishuman(user) && can_triage(user))
		if (!revivable_now())
			out += "It is too late to revive them."
		else
			var/reason = resuscitation_blocker()
			out += reason ? "[reason] CPR or a defibrillator might then bring them back." : "CPR or a defibrillator might still bring them back."
	return out

/mob/living/human/examine(mob/user)
	. = ..()
	if (user && user != src && within_reach(user, src))
		for (var/line in death_time_lines(user))
			to_chat(user, "<span class='notice'>[line]</span>")
