/// Makes this mob speak. Does nothing by default.
/mob/proc/say()
	return

/// Verb for whispering. Does nothing by default.
/mob/verb/whisper()
	set name = "Whisper"
	set category = "IC"
	return

/// Verb that makes this mob say message aloud, unless speech is disabled.
/mob/verb/say_verb(message as text)
	set name = "Say"
	set category = "IC"
	if (usr == src && client)
		client.agent_human_input()
	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, SPAN_RED("Speech is currently admin-disabled."))
		return

	set_typing_indicator(0)
	if (dd_hasprefix(message, "*scream") && isobserver(src))
		to_chat(usr, SPAN_WARNING("You can't scream, because you're dead."))
		return

	usr.say(message)
	if (usr.key) webhook_send_ic(usr.key, "__**\[[time_stamp()]] ([map.ID]) IC:**__ **[usr.name]/[usr.key]:** [message]")

/// Verb that makes a human howl message.
/mob/living/human/verb/howl_verb(message as text)
	set name = "Howl"
	set category = "IC"
	if (usr == src && client)
		client.agent_human_input()
	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, SPAN_RED("Speech is currently admin-disabled."))
		return


	set_typing_indicator(0)
	if (dd_hasprefix(message, "*scream") && isobserver(src))
		to_chat(usr, SPAN_WARNING("You can't scream, because you're dead."))
		return

	if (!wolfman)
		to_chat(usr, SPAN_WARNING("You can't howl."))
		return

	usr.say(message, TRUE)

/// Verb that shows message as an emote from this mob.
/mob/verb/me_verb(message as text)
	set name = "Me"
	set category = "IC"
	if (usr == src && client)
		client.agent_human_input()
	if (ishuman(src))
		var/mob/living/human/H = src
		if ((H.werewolf || H.gorillaman) && H.body_build.name != "Default")
			if (map && !map.tribes && map.ID != MAP_NOMADS_NEW_WORLD)
				to_chat(usr, SPAN_RED("You can't emote."))
				return
	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, SPAN_RED("Speech is currently admin-disabled."))
		return


	message = sanitize(message)

	set_typing_indicator(0)
	if (use_me)
		usr.emote("me",usr.emote_type,message,TRUE)
	else
		usr.emote(message)

/// Sends message to the dead chat channel, subject to global and admin mute settings.
/mob/proc/say_dead(var/message)
	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, SPAN_DANGER("Speech is currently admin-disabled."))
		return
	if (client)
		if (!client.holder)
			if (!config.dsay_allowed)
				to_chat(src, SPAN_DANGER("Deadchat is globally muted."))
				return

	if (!is_preference_enabled(/datum/client_preference/show_dsay))
		to_chat(usr, SPAN_DANGER("You have deadchat muted."))
		return

	say_dead_direct("[pick("complains","moans","whines","laments","blubbers")], <span class='message'>\"[message]\"</span>", src)

/// Returns TRUE when this mob understands other speaking the given language.
/mob/proc/say_understands(var/mob/other,var/datum/language/speaking = null)

	if (stat == 2)		//Dead
		return TRUE

	//Universal speak makes everything understandable, for obvious reasons.
	else if (universal_speak || universal_understand)
		return TRUE

	//Languages are handled after.
	if (!speaking)
		if (!other)
			return TRUE
		if (other.universal_speak)
			return TRUE
		if (istype(other, type) || istype(src, other.type))
			return TRUE
		return FALSE

	if (speaking.flags & INNATE)
		return TRUE

	//Language check.
	// Known, but only understood whole once fluent (proficiency.dm); below that
	// the hearer gets the share of words their score lets through.
	for (var/datum/language/L in languages)
		if (speaking.name == L.name)
			return language_score(L) >= LANGUAGE_FLUENT

	return FALSE

/*
   ***Deprecated***
   let this be handled at the hear_say or hear_radio proc
   There is no language handling build into it however there is at the /mob level so we accept the call
   for it but just ignore it.
*/

/// Returns the final character of spoken text, ignoring its display markup.
/proc/speech_final_character(message)
	return copytext_char(strip_html_properly(message), -1)

/// Returns the speech verb for message, such as asks or exclaims, chosen by its final punctuation.
/mob/proc/say_quote(var/message, var/datum/language/speaking = null)
		var/verb = "says"
		var/ending = speech_final_character(message)
		if (ending=="!")
				verb=pick("exclaims","shouts","yells")
		else if (ending=="?")
				verb="asks"

		return verb


/// Performs emote act for this mob. The act me runs a custom emote with message.
/mob/proc/emote(var/act, var/type, var/message, var/typed = FALSE)
	if (act == "me")
		return custom_emote(type, message, null, typed)

/// Returns the location on the map from which this mob hears things.
/mob/proc/get_ear()
	// returns an atom representing a location on the map from which this
	// mob can hear things

	// should be overloaded for all mobs whose "ear" is separate from their "mob"

	return get_turf(src)

/// Returns the text 1 for text ending in a question mark, 2 for an exclamation mark and 0 otherwise.
/mob/proc/say_test(var/text)
	if (!text || !length_char(text))
		return "0"
	var/ending = speech_final_character(text)
	if (ending == "?")
		return "1"
	else if (ending == "!")
		return "2"
	return "0"

///parses the language code (e.g. :j) from text, such as that supplied to say.
///returns the language object only if the code corresponds to a language that src can speak, otherwise null.
/mob/proc/parse_language(var/message)
	var/prefix = copytext(message,1,2)
	if (length_char(message) >= 1 && prefix == "!")
		return all_languages["Noise"]

	if (length_char(message) >= 3 && is_language_prefix(prefix))
		var/language_prefix = lowertext(copytext(message, 2, 4))
		var/datum/language/L = language_keys[language_prefix]
		if (can_speak(L))
			return L

	return null
