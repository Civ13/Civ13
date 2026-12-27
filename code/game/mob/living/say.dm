

var/list/radio_prefixes = list(";", ":b", ":l", ":r", ":t", ":f",
	":B", ":L", ":R", ":T", ":F")

/// Returns TRUE when this mob can use the binary channel. FALSE by default.
/mob/living/proc/binarycheck()
	return FALSE

/// Returns the language this mob speaks by default.
/mob/living/proc/get_default_language()
	return default_language

/// Returns TRUE when this mob is muzzled. FALSE by default.
/mob/living/proc/is_muzzled()
	return FALSE

/// Hook that lets dental work change message. Returns it unchanged by default.
/mob/living/proc/dental_speech(message)
	return message

/// Returns the speech verb as the gas this mob breathes changes it; the verb itself when it changes nothing.
/mob/living/proc/speech_gas_verb(verb)
	return verb

/// Applies speech problems to message and returns the result with the speech verb, keeping radio prefixes.
/mob/living/proc/handle_speech_problems(var/message, var/verb)

	var/prefix = ""
	for (var/rp in radio_prefixes)
		if (dd_hasprefix(message, rp))
			prefix = copytext(message, 1, length(rp)+1)
			message = copytext(message, length(rp)+1, length(message)+1)

	var/list/returns[3]
	var/speech_problem_flag = FALSE

	if (slurring)
		message = slur(message)
		verb = pick("slobbers","slurs")
		speech_problem_flag = TRUE
	if (stuttering)
		message = stutter(message)
		verb = pick("stammers","stutters")
		speech_problem_flag = TRUE
	if (lisp)
		message = lisp(message, lisp)
		speech_problem_flag = TRUE
	message = dental_speech(message) // gaps in the teeth (dentistry.dm)
	var/gas_verb = speech_gas_verb(verb) // helium voice (saturation_diving.dm)
	if (gas_verb != verb)
		verb = gas_verb
		speech_problem_flag = TRUE

	returns[1] = prefix + message
	returns[2] = verb
	returns[3] = speech_problem_flag
	return returns

/// Returns a list of the sound and volume used for speech. Empty by default.
/mob/living/proc/handle_speech_sound()
	var/list/returns[2]
	returns[1] = null
	returns[2] = null
	return returns

/// Returns the speech verb for a message ending in ending, such as exclaims for an exclamation mark.
/mob/living/proc/get_speech_ending(verb, var/ending)
	if (ending=="!")
		return pick("exclaims","shouts","yells")
	if (ending=="?")
		return "asks"
	return verb

/mob/living/say(var/message, var/datum/language/speaking = null, var/verb="says", var/alt_name = "", var/alt_message=null, var/animal = FALSE, var/howl = FALSE, var/original_message = "")
	if (choked_by)
		to_chat(src, "<span class='warning'>You cannot speak while being choked!</span>")
		return

	if (client)
		if (client.prefs.muted & MUTE_IC)
			to_chat(src, "<span class = 'red'>You cannot speak in IC (Muted).</span>")
			return

	if (stat)
		if (stat == 2)
			return say_dead(message)
		return

	switch(copytext(message,1,2))
		if ("*") return emote(copytext(message,2))
		if ("^") return custom_emote(1, copytext(message,2), null, TRUE)

	message = trim_left(message)

	//parse the language code and consume it
	if (!speaking)
		speaking = parse_language(message)

	if (speaking)
		message = copytext(message,2+length_char(speaking.key))
		alt_message = copytext(alt_message,2+length_char(speaking.key))
	else
		speaking = get_default_language()

	// This is broadcast to all mobs with the language,
	// irrespective of distance or anything else.
//	if (speaking && (speaking.flags & HIVEMIND))
//		speaking.broadcast(src,trim(message))
//		return TRUE

	verb = say_quote(message, speaking)

	// A language only half known comes out with gaps (proficiency.dm).
	if (speaking && ishuman(src))
		var/mob/living/human/learner = src
		// Only a learned language: one spoken without being in the list is left alone.
		if (learner.knows_language(speaking) && learner.language_score(speaking) < LANGUAGE_FLUENT)
			if (alt_message)
				var/spoken = learner.garble_own_speech(alt_message, speaking)
				message = findtext(message, alt_message) ? replacetext(message, alt_message, spoken) : spoken
				alt_message = spoken
			else
				message = learner.garble_own_speech(message, speaking)

	if (is_muzzled())
		to_chat(src, "<span class='danger'>You're muzzled and cannot speak!</span>")
		return

	original_message = message

	message = trim_left(message)

	if (!(speaking && (speaking.flags & NO_STUTTER)))

		if (slurring || stuttering || lisp)
			if (alt_message)
				message = alt_message // use the message with no HTML, because it gets fucked up

		var/list/handle_s = handle_speech_problems(message, verb)
		message = handle_s[1]
		verb = handle_s[2]

	if (!message || message == "")
		return FALSE

	var/list/handle_v = handle_speech_sound()
	var/sound/speech_sound = handle_v[1]
	var/sound_vol = handle_v[2]

	var/italics = FALSE
	var/message_range = 7

	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.wolfman && howl)
			message_range = 30
	message_range = speech_range_bonus(message_range)

	var/list/listening = list()
	var/list/listening_obj = list()
	var/turf/T = get_turf(src)

	//handle nonverbal and sign languages here
	if (speaking)
		if (speaking.flags & NONVERBAL)
			if (prob(30))
				custom_emote(1, "[pick(speaking.signlang_verb)].")

		if (speaking.flags & SIGNLANG)
			return say_signlang(message, pick(speaking.signlang_verb), speaking)

	// Integrated circuits with a Voice Activator hear the same spoken words, at
	// the same range, as everyone else. Signing is silent and never reaches them.
	wiremod_speech_heard(src, message, message_range)

	if (T)
		//DO NOT FUCKING CHANGE THIS TO GET_OBJ_OR_MOB_AND_BULLSHIT() -- Hugs and Kisses ~Ccomp
		var/list/hear = hear(message_range,T)
		if (!animal && recording_tape_recorders.len)
			tape_recorders_hear(src, message, verb, speaking, hear)
		if (!animal && LAZYLEN(listening_bugs))
			listening_bugs_hear(src, message, verb, speaking, hear)
		var/list/hearturfs = list()

		for (var/I in hear)
			if (ismob(I))
				var/mob/M = I
				listening |= M
				if (M.locs.len)
					hearturfs[M.locs[1]] = TRUE
			else if (isobj(I))
				var/obj/O = I
				if (O.locs.len)
					hearturfs[O.locs[1]] = TRUE
				if (O.hears_speech)
					listening_obj |= O

		for (var/mob/M in player_list)
			if (M.ghost_hears_everywhere()) // spirit_observe.dm
				listening |= M
				continue
			if (M.loc && M.locs.len && hearturfs[M.locs[1]])
				listening |= M

	var/speech_bubble_test = say_test(message)
	var/image/speech_bubble = image('icons/mob/talk.dmi',src,"h[speech_bubble_test]")
	spawn(30) qdel(speech_bubble)

	// Tags such as [R3] become each hearer's own link (recognition_references.dm).
	pending_references = spoken_references(message)
	if (howl)
		verb = "howls"
		if (ishuman(src))
			var/mob/living/human/howler = src
			howler.limb_act("howl")
	for (var/mob/M in listening)
		var/turf/ear = get_turf(M)
		if (ear && T && ear.z == T.z && !M.ghost_hears_everywhere() && storey_speech_isolated(M, src))
			continue
		to_chat(M, speech_bubble)
		// Through a floor the words come muffled (storey_hearing.dm). A ghost that hears another level hears it plainly.
		if (ear && T && ear.z == T.z && storey_out_of_reach(M, src))
			var/muffled = storey_blocks(M, src)
			M.hear_say(storey_heard_words(M, src, message), verb, speaking, alt_name, italics, src, speech_sound, sound_vol, null, animal, original_message, muffled = muffled)
		else
			M.hear_say(message, verb, speaking, alt_name, italics, src, speech_sound, sound_vol, alt_message, animal, original_message)

	pending_references = null
	if (length(listening_obj))
		var/obj_verb = verb
		spawn(0)
			for (var/obj/O in listening_obj)
				if (!QDELETED(O)) //It's possible that it could be deleted in the meantime.
					O.hear_talk(src, message, obj_verb, speaking)
	if (client)
		log_say("[real_name]/[key] : [message]")
	if (map.ID == MAP_PAPERS_PLEASE)
		if (ishuman(src))
			var/mob/living/human/H = src
			if (H.original_job_title == "Inspector")
				playsound(src, "sound/voice/speech/inspector.ogg", 75)
			if (H.original_job_title == "Entrant")
				playsound(src, "sound/voice/speech/inspector.ogg", 75)
	return TRUE

/// Sends message as sign language to everyone who can see this mob.
/mob/living/proc/say_signlang(var/message, var/verb="gestures", var/datum/language/language)
	for (var/mob/O in viewers(src, null))
		O.hear_signlang(message, verb, language, src)
	return TRUE

/obj/effect/speech_bubble
	var/mob/parent

/// Returns the name this mob's voice is heard as.
/mob/living/proc/GetVoice()
	return name
