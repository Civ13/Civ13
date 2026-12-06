// Flavour text placeholders. Players write [hair color], [eye color], [he] and
// so on in their flavour text; each examine fills them from the character's
// current look, so a haircut, dye or birthday never leaves the text stale.
// A character with no flavour text of their own shows default_flavor_text(),
// which is written with the same placeholders.

/// Returns this mob's flavour text with placeholders filled, HTML-encoded like the stored text, or "" when there is none.
/mob/proc/shown_flavor_text()
	var/source = flavor_text ? html_decode(flavor_text) : default_flavor_text()
	if (!source)
		return ""
	return html_encode(fill_flavor_placeholders(source))

/// Returns the placeholder text shown when the player has written no flavour text of their own.
/mob/proc/default_flavor_text()
	return ""

/// Returns the value of one lower-case placeholder name, or null when this mob has no such placeholder.
/mob/proc/flavor_placeholder(token)
	var/datum/gender/T = gender_datums[gender] || gender_datums[PLURAL]
	switch (token)
		if ("he", "she", "they")
			return T.he
		if ("him", "them")
			return T.him
		if ("his", "her", "their")
			return T.his
		if ("is", "are")
			return T.is
		if ("has", "have")
			return T.has
		if ("does", "do")
			return T.does
		if ("looks", "look")
			return T.key == "plural" ? "look" : "looks"
	return null

/// Returns text with every known placeholder in square brackets replaced. Unknown brackets are left as written.
/mob/proc/fill_flavor_placeholders(text)
	if (!istext(text) || !findtext(text, "\["))
		return text
	. = ""
	var/pos = 1
	var/end = length(text)
	while (pos <= end)
		var/open = findtext(text, "\[", pos)
		if (!open)
			break
		var/close = findtext(text, "]", open + 1)
		if (!close)
			break
		var/token = copytext(text, open + 1, close)
		var/value = length(token) <= 32 ? flavor_placeholder(flavor_placeholder_key(token)) : null
		if (isnull(value))
			. += copytext(text, pos, open + 1)
			pos = open + 1
			continue
		var/first = copytext(token, 1, 2)
		if (first != lowertext(first))
			value = capitalize(value)
		. += copytext(text, pos, open) + value
		pos = close + 1
	. += copytext(text, pos)

/// Returns the lookup name of a placeholder as written: lower case, single spaces, "color" spelling.
/proc/flavor_placeholder_key(token)
	. = lowertext(trim(token))
	. = replacetext(., "_", " ")
	. = replacetext(., "-", " ")
	. = replacetext(., "colour", "color")

/// Returns a lower-case colour name for an RGB value: the exact entry in named, else the nearest named or basic colour.
/proc/flavor_color_name(red, green, blue, list/named)
	var/actual = lowertext(rgb(red, green, blue))
	for (var/color_name in named)
		if (lowertext(named[color_name]) == actual)
			return lowertext(color_name)
	var/list/choices = list("white" = "#f0f0f0", "black" = "#101010", "grey" = "#808080",
		"red" = "#b02020", "orange" = "#d07020", "yellow" = "#d0c030", "green" = "#309030",
		"blue" = "#3060c0", "purple" = "#703090", "pink" = "#e080b0", "brown" = "#5a3a20")
	for (var/color_name in named)
		choices[lowertext(color_name)] = named[color_name]
	var/best = "grey"
	var/best_distance = INFINITY
	for (var/color_name in choices)
		var/list/parts = rgb2num(choices[color_name])
		var/distance = (parts[1] - red) ** 2 + (parts[2] - green) ** 2 + (parts[3] - blue) ** 2
		if (distance < best_distance)
			best = color_name
			best_distance = distance
	return best

/mob/living/human/default_flavor_text()
	. = "\[He] \[has] \[hair], \[eye color] eyes and \[skin] skin."
	if (has_visible_beard())
		. += " \[He] \[has] \[beard]."
	. += " \[He] \[is] \[age]."

/// Returns TRUE when this character grows facial hair and is not shaved.
/mob/living/human/proc/has_visible_beard()
	if (body_build && body_build.nofacialhair)
		return FALSE
	return f_style && f_style != "Shaved" && (f_style in facial_hair_styles_list)

/mob/living/human/flavor_placeholder(token)
	switch (token)
		if ("hair")
			return flavor_hair_phrase()
		if ("hair color")
			return flavor_color_name(r_hair, g_hair, b_hair, hair_colors)
		if ("hair style")
			return flavor_style_name(h_style)
		if ("beard")
			if (!has_visible_beard())
				return "no beard"
			var/style = flavor_style_name(f_style)
			var/phrase = "[flavor_color_name(r_facial, g_facial, b_facial, hair_colors)] [style]"
			return copytext(style, -1) == "s" ? phrase : "a [phrase]"
		if ("beard color", "facial hair color")
			return flavor_color_name(r_facial, g_facial, b_facial, hair_colors)
		if ("beard style", "facial hair style")
			return has_visible_beard() ? flavor_style_name(f_style) : "clean-shaven"
		if ("eye color", "eyes")
			return flavor_color_name(r_eyes, g_eyes, b_eyes, eye_colors)
		if ("skin", "skin tone", "skin color")
			return flavor_skin_phrase()
		if ("age")
			return flavor_age_phrase()
		if ("age years")
			return "[age]"
	return ..()

/// Returns a lower-case style name without "hair", "alt" or a trailing number.
/proc/flavor_style_name(style)
	var/list/words = splittext(lowertext("[style]"), " ")
	var/list/kept = list()
	for (var/word in words)
		if (!word || word == "hair" || word == "alt" || isnum(text2num(word)))
			continue
		kept += word
	return kept.len ? jointext(kept, " ") : "plain"

/// Returns how the head hair reads, such as "short brown hair" or "brown hair in a ponytail".
/mob/living/human/proc/flavor_hair_phrase()
	if ((body_build && body_build.nohair) || h_growth <= 0 || !h_style || (h_style in list("Bald", "Shaved", "Skinhead")))
		return "a bald head"
	var/hair_color = flavor_color_name(r_hair, g_hair, b_hair, hair_colors)
	var/style = flavor_style_name(h_style)
	if (findtext(h_style, "Hair"))
		return "[style] [hair_color] hair"
	return "[hair_color] hair in a [style]"

/// Returns a word for skin tone or skin colour.
/mob/living/human/proc/flavor_skin_phrase()
	if (species && (species.appearance_flags & HAS_SKIN_TONE))
		switch (s_tone)
			if (30 to INFINITY)
				return "very pale"
			if (20 to 30)
				return "pale"
			if (5 to 20)
				return "fair"
			if (-10 to 5)
				return "light"
			if (-25 to -10)
				return "tanned"
			if (-45 to -25)
				return "olive"
			if (-65 to -45)
				return "brown"
			if (-100 to -65)
				return "dark brown"
		return "very dark"
	return flavor_color_name(r_skin, g_skin, b_skin, null)

/// Returns how old the character looks, as a phrase that follows "is".
/mob/living/human/proc/flavor_age_phrase()
	switch (age)
		if (-INFINITY to 12)
			return "a child"
		if (12 to 18)
			return "a teenager"
		if (18 to 30)
			return "a young adult"
		if (30 to 45)
			return "an adult"
		if (45 to 60)
			return "middle-aged"
		if (60 to 70)
			return "getting on in years"
	return "elderly"
