// Learning names by ear (recognition.dm). Saying "My name is Bob", "Call me
// Bob" or "I'm Bob Hart" in local speech teaches that name to everyone who
// hears it, understands the language and can see the speaker's face.
// "I'm ..." only counts with the speaker's own name, so "I'm Fine" is not a
// name; the explicit phrasings accept any name, so aliases spread too.
// [fn], [ln] and [name] in speech become the speaker's first, last and full
// name and always count as that introduction.

/mob/living/human/var/tmp/list/pending_introduction = null

/// Returns the first word of this character's real name.
/mob/living/human/proc/first_name()
	var/list/words = splittext(trim(real_name), " ")
	return words.len ? words[1] : real_name

/// Returns the last word of this character's real name.
/mob/living/human/proc/last_name()
	var/list/words = splittext(trim(real_name), " ")
	return words.len ? words[words.len] : real_name

/// Returns the introduction a raw spoken line makes, as list(part = name), or null. Also reads the shorthand.
/mob/living/human/proc/spoken_introduction(text)
	if (!istext(text) || !names_masked())
		return null
	. = list()
	if (findtext(text, "\[fn]"))
		.["f"] = first_name()
	if (findtext(text, "\[ln]") && last_name() != first_name())
		.["l"] = last_name()
	if (findtext(text, "\[name]"))
		.["n"] = real_name
	var/lower = lowertext(text)
	for (var/phrase in list("my name is ", "my name's ", "call me ", "name's ", "i am ", "i'm "))
		var/at = findtext(lower, phrase)
		if (!at || (at > 1 && !(copytext(lower, at - 1, at) in list(" ", ",", ".", "!", "?", "\"", "-"))))
			continue
		var/said = recognition_spoken_name(copytext(text, at + length(phrase)))
		if (!said)
			continue
		var/list/words = splittext(said, " ")
		if (phrase in list("i am ", "i'm "))
			if (said != real_name && said != first_name() && said != last_name())
				continue
		if (words.len >= 2)
			.["n"] = said
		else if (said == last_name() && said != first_name())
			.["l"] = said
		else
			.["f"] = said
		break
	if (!length(.))
		return null

/// Returns up to three capitalised name words from the start of text, or null.
/proc/recognition_spoken_name(text)
	var/list/kept = list()
	for (var/word in splittext(text, " "))
		var/stripped = word
		var/ended = FALSE
		while (length(stripped) && (copytext(stripped, -1) in list(".", ",", "!", "?", ";", ":", "\"")))
			stripped = copytext(stripped, 1, -1)
			ended = TRUE
		if (!recognition_name_word(stripped))
			break
		kept += stripped
		if (ended || kept.len >= 3)
			break
	return kept.len ? jointext(kept, " ") : null

/// Returns TRUE for a word that looks like a name: 2-24 letters, apostrophes or hyphens, starting with a capital.
/proc/recognition_name_word(word)
	var/n = length(word)
	if (n < 2 || n > 24)
		return FALSE
	var/first = text2ascii(word, 1)
	if (first < 65 || first > 90)
		return FALSE
	for (var/i in 2 to n)
		var/c = text2ascii(word, i)
		if (!((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 39 || c == 45))
			return FALSE
	return TRUE

/// Returns text with `[fn]`, `[ln]` and `[name]` replaced by this character's own name.
/mob/living/human/proc/fill_name_shorthand(text)
	if (!istext(text) || !findtext(text, "\["))
		return text
	text = replacetext(text, "\[fn]", first_name())
	text = replacetext(text, "\[ln]", last_name())
	text = replacetext(text, "\[name]", real_name)
	return text

/// Called for each hearer of a line that carried an introduction: they learn the name if they understood and can see the face.
/mob/living/human/proc/introduction_heard(mob/living/human/hearer)
	if (!pending_introduction || !istype(hearer) || hearer == src || face_hidden())
		return
	if (hearer.stat != CONSCIOUS || is_blind(hearer) || !(src in view(hearer)))
		return
	for (var/part in pending_introduction)
		hearer.learn_name(src, part, pending_introduction[part])

/// Tells one person, or everyone nearby who can see your face, your name or another name.
/mob/living/human/verb/introduce_yourself()
	set name = "Introduce Yourself"
	set category = "IC"
	set desc = "Quietly tell someone nearby your name, or a name you choose."
	if (usr != src || stat != CONSCIOUS)
		return
	if (!names_masked())
		to_chat(src, SPAN_NOTICE("Everyone already knows names here."))
		return
	if (face_hidden())
		to_chat(src, SPAN_WARNING("Nobody could put a name to your face while it is hidden."))
		return
	var/list/choices = list("Everyone who can see me")
	for (var/mob/living/human/H in view(world.view, src))
		if (H != src && H.stat == CONSCIOUS && (H.client || agent_character_for(H)))
			choices[known_name_of(H, FALSE)] = H
	var/pick = player_input(src, "Who do you introduce yourself to?", "Introduce Yourself", null, "anything", choices, TRUE)
	if (!pick || usr != src || stat != CONSCIOUS)
		return
	var/list/parts = list("Your first name ([first_name()])" = list("f", first_name()), "Your full name ([real_name])" = list("n", real_name), "Another name" = null)
	var/given = player_input(src, "What do you tell them?", "Introduce Yourself", null, "anything", parts, TRUE)
	if (!given)
		return
	var/list/said = parts[given]
	if (!said)
		var/typed = player_input(src, "Which name? (Capitalised, up to three words.)", "Introduce Yourself", null, "text", null, TRUE)
		var/other = recognition_spoken_name(typed)
		if (!other)
			to_chat(src, SPAN_WARNING("That does not sound like a name."))
			return
		said = list(length(splittext(other, " ")) > 1 ? "n" : "f", other)
	if (stat != CONSCIOUS || face_hidden())
		return
	var/list/targets = list()
	if (pick == "Everyone who can see me")
		for (var/mob/living/human/H in view(world.view, src))
			if (H != src)
				targets += H
	else if (choices[pick])
		targets += choices[pick]
	var/told = 0
	for (var/mob/living/human/H in targets)
		if (H.stat != CONSCIOUS || is_blind(H) || !(src in view(H)) || get_dist(H, src) > world.view)
			continue
		to_chat(H, SPAN_NOTICE("[H.known_name_of(src)] introduces [src.gender == MALE ? "himself" : (src.gender == FEMALE ? "herself" : "themself")] to you as [said[2]]."))
		H.learn_name(src, said[1], said[2])
		told++
	to_chat(src, told ? SPAN_NOTICE("You introduce yourself as [said[2]].") : SPAN_WARNING("Nobody there can see you well enough."))
