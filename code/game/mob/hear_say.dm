/// At minimum every mob has a hear_say proc.
/mob/var/next_language_learn = -1
/mob/proc/hear_say(var/message, var/verb = "says", var/datum/language/language = null, var/alt_name = "",var/italics = FALSE, var/mob/speaker = null, var/sound/speech_sound, var/sound_vol, var/alt_message = null, var/animal = FALSE, var/original_message = "", var/muffled = FALSE)
	if (!client && !agent_character_for(src))
		return

	if (speaker && !speaker.client && isghost(src) && ghost_hears_everywhere() && !(speaker in view(src)))
			//Does the speaker have a client?  It's either random stuff that observers won't care about (Experiment 97B says, 'EHEHEHEHEHEHEHE')
			//Or someone snoring.  So we make it where they won't hear it.
		return

	if (language && !istype(language, /datum/language))
		if (ismob(language))
			var/mob/living/M = language
			language = M.get_default_language()
		else
			language = null

	if (!alt_message)
		alt_message = message

	//make sure the air can transmit speech - hearer's side
	original_message = message
	// Chat translation (docs/chat-translation.md) only reads speech this
	// listener fully understood; garbled speech is marked as untranslatable.
	var/understood = !muffled

	if (sleeping || stat == TRUE)
		hear_sleep(message)
		return

	//non-verbal languages are garbled if you can't see the speaker. Yes, this includes if they are inside a closet.
	if (language && (language.flags & NONVERBAL))
		if (!speaker || ((sdisabilities & BLIND) || blinded || find_trait("Blind")) || !(speaker in view(src)))
			message = stars(message)
			understood = FALSE

	if (!(language && (language.flags & INNATE))) // skip understanding checks for INNATE languages
		// A speaker hears their own words as they came out, gaps and all.
		if (speaker != src && !say_understands(speaker,language))
			understood = FALSE
			if (istype(speaker,/mob/living/simple_animal))
				var/mob/living/simple_animal/S = speaker
				if (S && S.speak.len)
					message = pick(S.speak)
			else
				if (language)
					alt_message = language.scramble(alt_message, src)
					message = alt_message
				else
					message = stars(message)

	var/speaker_name = speaker.name
	if (istype(speaker, /mob/living/human))
		var/mob/living/human/H = speaker
		if (names_masked())
			// Each hearer names the speaker as they know them (recognition.dm).
			speaker_name = recognition_speaker_name(H)
			read_badge(H) // recognition_badges.dm
			if (understood)
				H.introduction_heard(src)
		else if (H.special_job_title != null)
			speaker_name = H.GetVoice()
		else
			speaker_name = "[H.GetVoice()] (N/A)"
		var/obj/structure/vehicleparts/frame/speaker_frame = locate(/obj/structure/vehicleparts/frame) in speaker.loc
		if (speaker_frame)
			for (var/obj/structure/vehicleparts/frame/F1 in speaker.loc)
				for (var/obj/structure/vehicleparts/frame/F2 in src.loc)
					if (F1.axis == F2.axis)
						speaker_name = "<font color='yellow'>[speaker_name] (CREW)</font>"
						for (var/obj/structure/bed/chair/commander/D in storey_contents(speaker.loc, speaker))
							speaker_name = "<big><font color='yellow'>[speaker_name] (COMMANDER)</font></big>"
						for (var/obj/structure/bed/chair/drivers/D in storey_contents(speaker.loc, speaker))
							speaker_name = "<font color='yellow'>[speaker_name] (DRIVER)</font>"
						for (var/obj/structure/bed/chair/gunner/D in storey_contents(speaker.loc, speaker))
							speaker_name = "<font color='yellow'>[speaker_name] (GUNNER)</font>"
						for (var/obj/structure/bed/chair/loader/D in storey_contents(speaker.loc, speaker))
							speaker_name = "<font color='yellow'>[speaker_name] (LOADER)</font>"
	// Capitalize here when a language formats it: format_message() would
	// otherwise only see the marker's tag.
	if (language && !animal)
		message = capitalize(message)
	// Use the words this listener actually receives, before chat adds HTML wrappers.
	var/progressive_caption = understood && !italics && !animal && ishuman(speaker) && !(language && (language.flags & NONVERBAL))
	var/caption = (progressive_caption || !understood) ? message : alt_message
	// Tags such as [R3]: links in chat, plain words over the speaker's head (recognition_references.dm).
	if (understood && speaker?.pending_references)
		message = hear_references(message, speaker.pending_references)
		caption = hear_references(caption, speaker.pending_references, TRUE)
	var/sender = null
	if (understood && !italics && !animal && speaker != src && ishuman(speaker))
		var/mob/living/human/H = speaker
		// Match the identity actually spoken under, not the account. Italic
		// whispers can already be masked before this proc and get no tag.
		var/public_voice = istype(H.original_job, /datum/job/civilian/prisoner) ? H.name : H.GetVoice()
		sender = H.chat_translate_ic_sender(public_voice)
	message = chat_translate_mark(message, understood, sender)
	if (italics)
		message = "<i>[message]</i>"
	alt_name = speaker_name
	if (ishuman(speaker))
		var/mob/living/human/H = speaker
		if (istype(H.original_job, /datum/job/civilian/prisoner))
			alt_name = speaker.name

	if (animal)
		language = null
	var/track = null
	if (language && !istype(language, /datum/language))
		if (ismob(language))
			var/mob/living/M = language
			language = M.get_default_language()
		else
			language = null

	if (isghost(src))
		if (italics && is_preference_enabled(/datum/client_preference/ghost_radio))
			return
		if (speaker_name != speaker.real_name && speaker.real_name && !is_spirit_observer() && !ghost_names_masked())
			speaker_name = "[speaker.real_name] ([speaker_name])"
		track = "([ghost_follow_link(speaker, src)]) "
		if (ghost_hears_everywhere() && (speaker in view(src)))
			message = "<b>[message]</b>"

	if ((sdisabilities & DEAF) || ear_deaf || find_trait("Deaf"))
		if (!language || !(language.flags & INNATE)) // INNATE is the flag for audible-emote-language, so we don't want to show an "x talks but you cannot hear them" message if it's set
			if (speaker == src)
				to_chat(src, "<span class='warning'>You cannot hear yourself speak!</span>")
			else
				to_chat(src, "<span class='name'>[alt_name]</span> talks but you cannot hear.")
	else
		var/accent = ""
		if (language && ishuman(speaker))
			var/mob/living/human/accented = speaker
			accent = accented.language_accent(language)
		// Mark only the body already displayed to this listener. The browser
		// decides whether to read it; overlays and alternate text are not inputs.
		// Whisper italics also mark eavesdropping, which can mask words upstream.
		if (understood && !italics && !animal && !accent && ishuman(src) && ishuman(speaker) && !(language && (language.flags & NONVERBAL)))
			message = "<span class='chat-local-voice'>[message]</span>"
		if (language)
			on_hear_say("<span class='name'>[alt_name] <span class = 'small_message'>([language.name][accent])</span> </span> [track][language.format_message(message, verb)]",speaker, progressive_caption ? "" : caption)
		else
			on_hear_say("<span class='name'>[alt_name]</span> [track][verb], \"[message]\"",speaker, progressive_caption ? "" : caption)
		if (progressive_caption)
			show_audible_speech_caption(speaker, caption, TRUE)
		if (speech_sound && (get_dist(speaker, src) <= 7 && z == speaker.z))
			var/turf/source = speaker? get_turf(speaker) : get_turf(src)
			playsound_local(source, speech_sound, sound_vol, TRUE)

	// Hearing a language slowly teaches it (proficiency.dm).
	if (!muffled && language && ishuman(src) && speaker)
		var/mob/living/human/H = src
		H.language_exposure(language, speaker)
		H.language_drift_heard(language, speaker)
		H.people_heard(speaker)


/mob/proc/on_hear_say(var/message, var/mob/speaker = null, var/message2 = "")
	to_chat(src, CHAT_TYPED(CHAT_IC, message))
	show_audible_speech_caption(speaker, message2)

/mob/proc/show_audible_speech_caption(var/mob/speaker, var/caption, var/progressive = FALSE)
	if (client && speaker && caption && (speaker == src || (speaker in view(7, src))))
		show_chat_overlay(speaker, caption, progressive_speech = progressive)


/// Device speech shares comprehension, not presentation or ordinary speech learning.
/// A one-element list means deliver (even if its message is null/empty); null means
/// suppress an unintelligible animal with no vocabulary, matching the old callers.
/mob/proc/comprehend_device_speech(var/message, var/datum/language/language, var/mob/speaker)
	//non-verbal languages are garbled if you can't see the speaker. Yes, this includes if they are inside a closet.
	if (language && (language.flags & NONVERBAL))
		if (!speaker || (sdisabilities & BLIND) || blinded || find_trait("Blind") || !(speaker in view(src)))
			message = stars(message)

	if (!(language && (language.flags & INNATE))) // skip understanding checks for INNATE languages
		if (!say_understands(speaker,language))
			if (istype(speaker,/mob/living/simple_animal))
				var/mob/living/simple_animal/S = speaker
				if (S.speak && S.speak.len)
					message = pick(S.speak)
				else
					return
			else
				if (language)
					message = language.scramble(message, src)
				else
					message = stars(message)

	return list(message)

/mob/proc/hear_radio(var/message, var/verb="says", var/datum/language/language=null, var/mob/speaker = null, var/obj/destination=null, var/obj/origin=null)

	if ((!client && !agent_character_for(src)) || !message)
		return

	if (!destination && origin)
		destination = origin

	// Jammers and voice scramblers between two sets (secure_comms.dm).
	if (origin && destination && origin != destination && !isghost(src))
		if (radio_jammed(origin) || radio_jammed(destination))
			return
		// The band decides how far it carries and what it gets through (radio_bands.dm).
		if (radio_band_blocked(origin, destination))
			return
		message = radio_scrambled_text(origin, destination, message)

	message = capitalize(message)
	message = replacetext(message, "&#39", "'")

	if (sleeping || stat== UNCONSCIOUS) //If unconscious or sleeping
		hear_sleep(message)
		return

	var/track = null

	var/as_spoken = message // chat translation reads only words heard as spoken
	var/list/comprehended = comprehend_device_speech(message, language, speaker)
	if (isnull(comprehended))
		return
	message = comprehended[1]

	var/speaker_name = speaker.name

	if (isghost(src))
		if (speaker_name != speaker.real_name) //Announce computer and various stuff that broadcasts doesn't use it's real name but AI's can't pretend to be other mobs.
			speaker_name = "[speaker.real_name] ([speaker_name])"
		track = ghost_names_masked() ? "([ghost_follow_link(speaker, src)])" : "[speaker_name] ([ghost_follow_link(speaker, src)])"

	/*
	var/formatted
	if(language)
		formatted = language.format_message_radio(message, verb)
	else
		formatted = "[verb], <span class=\"body\">\"[message]\"</span>"
	*/

	if (dd_hasprefix(message, " "))
		message = copytext(message, 2)
	if (findtext(message,"10-") || findtext(message," 10-"))
		message = ten_code(message, speaker)
	if (findtext(message,"reploc") || findtext(message," reploc"))
		message = reploc(message, speaker)

	message = chat_translate_mark(message, comprehended[1] == as_spoken)
	if ((sdisabilities & DEAF) || ear_deaf || find_trait("Deaf"))
		if (prob(20))
			to_chat(src, "<span class='warning'>You feel the radio vibrate but can hear nothing from it!</span>")
	else
		var/fontsize = 2
		var/full_message = ""
		var/lang_name = language ? "<span class = 'small_message'>([language.name])</span> " : ""
		if (destination)
			if (istype(destination, /obj/structure/radio))
				var/obj/structure/radio/RD = destination
				var/khz = "([RD.freq] kHz)"
				if (RD)
					if(!isnum(RD.freq))
						khz = "([RD.freq])"
				if (RD)
					full_message = "<font size = [fontsize] color=#FFAE19><b>[destination.name], <i>[khz]</i>:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [lang_name]\"[message]\"</font>"
					if (track)
						full_message = "<font size = [fontsize] color=#FFAE19><b>[destination.name], <i>[khz]</i>:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [track] [lang_name]\"[message]\"</font>"
			else
				var/obj/item/weapon/radio/RD = destination
				// A crew headset hearing a department channel names that channel (crew_comms.dm).
				var/heard = radio_heard_freq(RD, origin)
				var/khz = "([heard] kHz)"
				if (RD)
					if(!isnum(heard))
						khz = "([heard])"
				if (RD)
					full_message = "<font size = [fontsize] color=#FFAE19><b>[destination.name], <i>[khz]</i>:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [lang_name]\"[message]\"</font>"
					if (track)
						full_message = "<font size = [fontsize] color=#FFAE19><b>[destination.name], <i>[khz]</i>:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [track] [lang_name]\"[message]\"</font>"
		else
			full_message = "<font size = [fontsize] color=#FFAE19><b>Radio:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [lang_name]\"[message]\"</font>"
			if (track)
				full_message = "<font size = [fontsize] color=#FFAE19><b>Radio:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [track] [lang_name]\"[message]\"</font>"


		on_hear_radio(destination, full_message)

/mob/proc/hear_phone(var/message, var/verb="says", var/datum/language/language=null, var/mob/speaker = null, var/obj/item/weapon/telephone/origin, var/obj/item/weapon/telephone/destination)

	if ((!client && !agent_character_for(src)) || !message)
		return

	if (!destination && origin)
		destination = origin

	message = capitalize(message)
	message = replacetext(message, "&#39", "'")

	if (sleeping || stat==1) //If unconscious or sleeping
		hear_sleep(message)
		return

	var/track = null

	var/as_spoken = message // chat translation reads only words heard as spoken
	var/list/comprehended = comprehend_device_speech(message, language, speaker)
	if (isnull(comprehended))
		return
	message = comprehended[1]

	var/speaker_name = speaker.name

	if (isghost(src))
		if (speaker_name != speaker.real_name) //Announce computer and various stuff that broadcasts doesn't use it's real name but AI's can't pretend to be other mobs.
			speaker_name = "[speaker.real_name] ([speaker_name])"
		track = /*"[speaker_name] */"([ghost_follow_link(speaker, src)])"

	if (dd_hasprefix(message, " "))
		message = copytext(message, 2)

	message = chat_translate_mark(message, comprehended[1] == as_spoken)
	if ((sdisabilities & DEAF) || ear_deaf || find_trait("Deaf"))
		if (prob(20))
			to_chat(src, "<span class='warning'>You feel the telephone vibrate but can hear nothing from it!</span>")
	else
		var/fontsize = 2
		var/contactname = " "
		var/lang_name = language ? "<span class = 'small_message'>([language.name])</span> " : ""
		for (var/list/L in origin.contacts)
			if (L[2] == origin.phonenumber)
				contactname = "[L[1]] "
				break
		var/full_message = "<font size = [fontsize] color=#FFAE19><b>[contactname]([destination.phonenumber]):</font></b><font size = [fontsize]> [lang_name]\"[message]\"</font>"
		if (track)
			full_message = "<font size = [fontsize] color=#FFAE19><b>[contactname]([destination.phonenumber]):</font></b><font size = [fontsize]> [track] [lang_name]\"[message]\"</font>"
		on_hear_radio(destination, full_message)

/mob/proc/hear_voicepipe(var/message, var/verb="says", var/datum/language/language=null, var/mob/speaker = null, var/obj/structure/voyage/voicepipe/destination=null, var/obj/structure/voyage/voicepipe/origin=null)

	if ((!client && !agent_character_for(src)) || !message)
		return

	if (!destination && origin)
		destination = origin
	
	message = capitalize(message)
	message = replacetext(message, "&#39", "'")

	if (sleeping || stat==1) //If unconscious or sleeping
		hear_sleep(message)
		return

	var/track = null

	var/as_spoken = message // chat translation reads only words heard as spoken
	var/list/comprehended = comprehend_device_speech(message, language, speaker)
	if (isnull(comprehended))
		return
	message = comprehended[1]

	var/speaker_name = speaker.name

	if (isghost(src))
		if (speaker_name != speaker.real_name) //Announce computer and various stuff that broadcasts doesn't use it's real name but AI's can't pretend to be other mobs.
			speaker_name = "[speaker.real_name] ([speaker_name])"
		track = /*"[speaker_name] */"([ghost_follow_link(speaker, src)])"

	if (dd_hasprefix(message, " "))
		message = copytext(message, 2)

	message = replacetext(message,";","")
	message = chat_translate_mark(message, comprehended[1] == as_spoken)
	if ((sdisabilities & DEAF) || ear_deaf || find_trait("Deaf"))
		if (prob(20))
			to_chat(src, "<span class='warning'>You feel the voicepipe vibrate but can hear nothing from it!</span>")
	else
		var/fontsize = 2
		var/full_message = ""
		var/lang_name = language ? "<span class = 'small_message'>([language.name])</span> " : ""
		if (destination)
			var/obj/structure/voyage/voicepipe/RD = destination
			if (RD)
				full_message = "<font size = [fontsize] color=#FFAE19><b>[destination.vp_reference]:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [lang_name]\"[message]\"</font>"
				if (track)
					full_message = "<font size = [fontsize] color=#FFAE19><b>[destination.vp_reference]:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [track] [lang_name]\"[message]\"</font>"
		else
			full_message = "<font size = [fontsize] color=#FFAE19><b>Voicepipe:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [lang_name]\"[message]\"</font>"
			if (track)
				full_message = "<font size = [fontsize] color=#FFAE19><b>Voicepipe:</font></b><font size = [fontsize]> <b>[voice_name_of(speaker)]</b> [track] [lang_name]\"[message]\"</font>"


		on_hear_radio(destination, full_message)

/// Returns a cached flat icon for static overlay-free radio/phone/voicepipe devices to avoid per-recipient getFlatIcon() churn.
/proc/cached_radio_flat_icon(obj/destination)
	if (!destination)
		return null
	if (length(destination.overlays) || length(destination.underlays))
		return getFlatIcon(destination)
	var/static/list/icon_cache = list()
	var/key = "[destination.icon]|[destination.icon_state]|[destination.dir]|[destination.color]"
	var/icon/cached = icon_cache[key]
	if (!cached)
		cached = getFlatIcon(destination)
		if (icon_cache.len >= 256)
			icon_cache.Cut(1, 2)
		icon_cache[key] = cached
	return cached

/mob/proc/on_hear_radio(var/obj/destination = null, var/fullmessage)
	if (destination && client)
		to_chat(src, CHAT_TYPED(CHAT_RADIO, "\icon[cached_radio_flat_icon(destination)] [fullmessage]"))
	else
		to_chat(src, CHAT_TYPED(CHAT_RADIO, fullmessage))

/mob/proc/hear_signlang(var/message, var/verb = "gestures", var/datum/language/language, var/mob/speaker = null)
	if (!client && !agent_character_for(src))
		return

	if(say_understands(speaker, language))
		message = "<B>[capitalize(known_name_of(speaker))]</B> [verb], \"[message]\""
	else
		var/adverb
		var/length = length(message) * pick(0.8, 0.9, 1.0, 1.1, 1.2)	//Inserts a little fuzziness.
		switch(length)
			if(0 to 12) 	adverb = " briefly"
			if(12 to 30)	adverb = " a short message"
			if(30 to 48)	adverb = " a message"
			if(48 to 90)	adverb = " a lengthy message"
			else        	adverb = " a very lengthy message"
		message = "<B>[capitalize(known_name_of(speaker))]</B> [verb][adverb]."

	if (status_flags & PASSEMOTES)
		for (var/mob/living/M in contents)
			M.show_message(CHAT_TYPED(CHAT_IC, message))
	show_message(CHAT_TYPED(CHAT_IC, message))

/mob/proc/hear_sleep(var/message)
	var/heard = ""
	if (prob(15))
		var/list/punctuation = list(",", "!", ".", ";", "?")
		var/list/messages = splittext(message, " ")
		var/R = rand(1, messages.len)
		var/heardword = messages[R]
		if (copytext(heardword,1,2) in punctuation)
			heardword = copytext(heardword,2)
		if (copytext(heardword,-1) in punctuation)
			heardword = copytext(heardword,1,length(heardword))
		heard = "<span class = 'game_say'>...You hear something about...[heardword]</span>"

	else
		heard = "<span class = 'game_say'>...<i>You almost hear someone talking</i>...</span>"

	to_chat(src, CHAT_TYPED(CHAT_IC, heard))

/* How this works:
 * just like in real life, some languages have mutual intelligibility
 * for example:
   * a guy who knows only Polish understands ~75% Ukrainian
   * a guy who knows Polish + Russian understands ~88% Ukrainian
   * a guy who knows only Russian understands ~66% Ukrainian

	- Kachnov
*/

/mob/proc/get_mutual_intelligibility(var/datum/language/reference)
	. = 0
	var/best_language = null
	for (var/datum/language/L in languages)
		var/_new = language_kinship(L, reference)
		if (_new > .)
			. = _new
			best_language = L
	for (var/datum/language/L in languages)
		if (L != best_language)
			. += language_kinship(L, reference)/5
	. = round(.)
	return .