// ============================================================
// An avatar's chosen look (staff-played gods plan, PR 4 follow-up). Hidden
// mechanic: keep it out of changelog lines, the wiki and the public Crafting
// Atlas.
// ------------------------------------------------------------
// A god chooses how its avatar looks: body, skin, hair, hair colour, beard and
// eyes, from fixed lists and the game's own hair styles (no new art). The look
// is saved in the god's pantheon record ("look"), so every region builds the
// same body, and it stays with the god through a handover. A god with no look
// keeps the plain default body.
// ============================================================

/proc/divine_look_skins()
	return list("very pale" = 30, "pale" = 15, "fair" = 0, "olive" = -40, "tan" = -70, "brown" = -110, "dark" = -150, "very dark" = -180)

/proc/divine_look_colours()
	return list("black" = "#111111", "dark brown" = "#3b2416", "brown" = "#6b4226", "auburn" = "#8d3a1c", "red" = "#b0391a", "blond" = "#d8b764", "ash" = "#b8b2a6", "grey" = "#8c8c8c", "white" = "#eeeeee", "gold" = "#e1b12c", "silver" = "#c9d1d9", "sea green" = "#2e8b74", "deep blue" = "#24418f", "violet" = "#6f3fa0", "amber" = "#c77d1e", "hazel" = "#8e7340")

/proc/divine_look_fields()
	return list("body", "skin", "hair", "hair_colour", "beard", "eyes")

// Keeps only the known values of a look, or null when none are left.
/proc/divine_look_clean(list/look)
	if (!islist(look))
		return null
	. = list()
	if (look["body"] in list("male", "female"))
		.["body"] = look["body"]
	if (look["skin"] in divine_look_skins())
		.["skin"] = look["skin"]
	if (istext(look["hair"]) && hair_styles_list[look["hair"]])
		.["hair"] = look["hair"]
	if (istext(look["beard"]) && facial_hair_styles_list[look["beard"]])
		.["beard"] = look["beard"]
	for (var/field in list("hair_colour", "eyes"))
		if (look[field] in divine_look_colours())
			.[field] = look[field]
	var/list/L = .
	if (!L.len)
		return null

/proc/divine_look_of(god)
	var/list/row = pantheon_god(god, FALSE)
	return row ? divine_look_clean(row["look"]) : null

// Sets one field of the god's look (value null clears it). TRUE when saved.
/proc/divine_look_set(god, field, value, actor)
	var/key = divine_book_key(god)
	if (!key || !pantheon_god(key) || !(field in divine_look_fields()))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	var/list/look = islist(row["look"]) ? row["look"].Copy() : list()
	if (isnull(value))
		look -= field
	else
		look[field] = value
		var/list/clean = divine_look_clean(look)
		if (!clean || clean[field] != value)
			return FALSE
	look = divine_look_clean(look)
	if (look)
		row["look"] = look
	else
		row -= "look"
	pantheon_save()
	divine_log_add(key, actor, "set avatar [field]", null, 0, isnull(value) ? "cleared" : "[value]")
	return TRUE

// divine_avatar_make() (divine_avatar.dm): dresses the new body in the god's look.
/mob/living/human/proc/divine_apply_look(god)
	var/list/look = divine_look_of(god)
	if (!look)
		return FALSE
	if (look["body"])
		gender = look["body"] == "female" ? FEMALE : MALE
	if (look["skin"])
		var/list/skins = divine_look_skins()
		s_tone = skins[look["skin"]]
	var/list/colours = divine_look_colours()
	if (look["hair"])
		h_style = look["hair"]
		h_growth = hair_styles_list[h_style].growth
	if (look["beard"] && gender == MALE)
		f_style = look["beard"]
		f_growth = facial_hair_styles_list[f_style].growth
	if (look["hair_colour"])
		var/hex = colours[look["hair_colour"]]
		r_hair = GetRedPart(hex)
		g_hair = GetGreenPart(hex)
		b_hair = GetBluePart(hex)
		r_facial = r_hair
		g_facial = g_hair
		b_facial = b_hair
	if (look["eyes"])
		var/hex = colours[look["eyes"]]
		r_eyes = GetRedPart(hex)
		g_eyes = GetGreenPart(hex)
		b_eyes = GetBluePart(hex)
	update_eyes()
	update_body()
	update_hair()
	return TRUE
