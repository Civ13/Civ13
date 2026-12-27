//Lallander was here
/mob/living/human/whisper(message as text)
	var/alt_name = ""
	if (werewolf || gorillaman)
		if (map && map.ID != MAP_TRIBES && map.ID != MAP_THREE_TRIBES && map.ID != MAP_FOUR_KINGDOMS && map.ID != MAP_NOMADS_NEW_WORLD && !map.is_fantrace)
			to_chat(usr, "<span class = 'red'>You can't whisper.</span>")
			return
	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, "<span class = 'red'>Speech is currently admin-disabled.</span>")
		return

	message = fill_name_shorthand(message) // recognition_speech.dm
	message = sanitize(message)
	message = apply_dictionary_replacements(message)
	log_whisper("[real_name]/[key] : [message]")

	if (client)
		if (client.prefs.muted & MUTE_IC)
			to_chat(src, "<span class = 'red'>You cannot whisper (muted).</span>")
			return

		if (client.handle_spam_prevention(message,MUTE_IC))
			return

	if (stat == 2)
		return say_dead(message)

	if (stat)
		return

	if (name != GetVoice())
		alt_name = get_visible_name()

	//parse the language code and consume it
	var/datum/language/speaking = parse_language(message)

	if (speaking)
		message = copytext(message,2+length(speaking.key))
	else
		speaking = get_default_language()

	whisper_say(message, speaking, alt_name)


//This is used by both the whisper verb and human/say() to handle whispering
/mob/living/human/proc/whisper_say(var/message, var/datum/language/speaking = null, var/alt_name="", var/verb="whispers")

	if (istype(wear_mask, /obj/item/clothing/mask/muzzle) || istype(wear_mask, /obj/item/weapon/grenade))
		to_chat(src, "<span class='danger'>You're muzzled and cannot speak!</span>")
		return

	limb_speak(message, TRUE)
	var/message_range = TRUE
	var/eavesdropping_range = 2
	var/watching_range = 5
	var/italics = TRUE

	var/not_heard //the message displayed to people who could not hear the whispering
	if (speaking)
		if (speaking.whisper_verb)
			verb = speaking.whisper_verb
			not_heard = "[verb] something"
		else
			var/adverb = pick("quietly", "softly")
			verb = "[speaking.speech_verb] [adverb]"
			not_heard = "[speaking.speech_verb] something [adverb]"
	else
		not_heard = "[verb] something" //TODO get rid of the null language and just prevent speech if language is null

	message = capitalize(trim(message))

	if (speech_problem_flag)
		var/list/handle_r = handle_speech_problems(message)
		message = handle_r[1]
		if (handle_r[2])
			verb = handle_r[2]
			if (verb == "yells loudly")
				verb = "slurs emphatically"
			else
				var/adverb = pick("quietly", "softly")
				verb = "[verb] [adverb]"

		speech_problem_flag = handle_r[3]

	if (!message || message=="")
		return

	// A whisper does not carry through a floor (storey_hearing.dm).
	var/list/nearby = storey_same_floor_only(hearers(watching_range, src), src)
	var/list/listening = list(src)
	var/list/eavesdropping = list()
	var/list/watching = list()
	for (var/mob/M in nearby)
		if (M == src)
			continue
		var/dist = get_dist(src, M)
		if (dist <= message_range)
			listening |= M
		else if (dist <= eavesdropping_range)
			eavesdropping |= M
		else
			watching |= M

	//ghosts
	for (var/mob/M in dead_mob_list)	//does this include players who joined as observers as well?
		if (!M.client && !agent_character_for(M))
			continue
		if (M.ghost_hears_everywhere()) // spirit_observe.dm
			listening |= M

	//Pass whispers on to anything inside the immediate listeners.
	for (var/mob/L in listening)
		for (var/mob/C in L.contents)
			if (istype(C,/mob/living))
				listening |= C

	eavesdropping -= listening
	watching -= listening
	watching -= eavesdropping

	//pass on the message to objects that can hear us on the same floor.
	var/list/listening_objs = list()
	for (var/obj/O in view(message_range, src))
		if (O.hears_speech && !storey_blocks(O, src))
			listening_objs += O
	if (length(listening_objs))
		spawn (0)
			for (var/obj/O in listening_objs)
				if (!QDELETED(O))
					O.hear_talk(src, message, verb, speaking)

	//now mobs
	var/speech_bubble_test = say_test(message)
	var/image/speech_bubble = image('icons/mob/talk.dmi',src,"h[speech_bubble_test]")
	spawn(30) qdel(speech_bubble)

	for (var/mob/M in listening)
		to_chat(M, speech_bubble)
		M.hear_say(message, verb, speaking, alt_name, italics, src)

	if (eavesdropping.len)
		var/new_message = stars(message)	//hopefully passing the message twice through stars() won't hurt... I guess if you already don't understand the language, when they speak it too quietly to hear normally you would be able to catch even less.
		for (var/mob/M in eavesdropping)
			to_chat(M, speech_bubble)
			M.hear_say(new_message, verb, speaking, alt_name, italics, src, muffled = TRUE)

	if (watching.len)
		var/masked = names_masked()
		var/default_voice = GetVoice()
		for (var/mob/M in watching)
			var/seen_name = masked ? M.recognition_speaker_name(src) : default_voice
			M.show_message(CHAT_TYPED(CHAT_IC, "<span class='game say'><span class='name'>[seen_name]</span> [not_heard].</span>"), 2)
