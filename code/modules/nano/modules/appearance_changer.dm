/datum/nano_module/appearance_changer
	name = "Appearance Editor"
	should_save = FALSE
	var/flags = APPEARANCE_ALL_HAIR
	var/mob/living/human/owner = null
	var/list/valid_species = list()
	var/list/valid_hairstyles = list()
	var/list/valid_facial_hairstyles = list()

	var/check_whitelist
	var/list/whitelist
	var/list/blacklist

/datum/nano_module/appearance_changer/New(var/location, var/mob/living/human/H, var/check_species_whitelist = TRUE, var/list/species_whitelist = list(), var/list/species_blacklist = list())
	..()
	owner = H
	check_whitelist = check_species_whitelist
	whitelist = species_whitelist
	blacklist = species_blacklist

/datum/nano_module/appearance_changer/Topic(ref, href_list, var/datum/topic_state/state = default_state)
	if (..())
		return TRUE

	if (href_list["race"])
		if (can_change(APPEARANCE_RACE) && (href_list["race"] in valid_species))
			if (owner.change_species(href_list["race"]))
				cut_and_generate_data()
				return TRUE
	if (href_list["gender"])
		if (can_change(APPEARANCE_GENDER) && (href_list["gender"] in owner.species.genders))
			if (owner.change_gender(href_list["gender"]))
				cut_and_generate_data()
				return TRUE
	if (href_list["skin_tone"])
		if (can_change_skin_tone())
			var/new_s_tone = player_input(usr, "Choose your character's skin-tone:\n(Light TRUE - 220 Dark)", "Skin Tone", -owner.s_tone + 35, "num", null, TRUE)
			if (isnum(new_s_tone) && can_still_topic(state))
				new_s_tone = 35 - max(min( round(new_s_tone), 220),1)
				return owner.change_skin_tone(new_s_tone)
	if (href_list["skin_color"])
		if (can_change_skin_color())
			var/new_skin = player_input(usr, "Choose your character's skin colour: ", "Skin Color", rgb(owner.r_skin, owner.g_skin, owner.b_skin), "color", null, TRUE)
			if (new_skin && can_still_topic(state))
				var/r_skin = hex2num(copytext(new_skin, 2, 4))
				var/g_skin = hex2num(copytext(new_skin, 4, 6))
				var/b_skin = hex2num(copytext(new_skin, 6, 8))
				if (owner.change_skin_color(r_skin, g_skin, b_skin))
					update_dna()
					return TRUE
	if (href_list["hair"])
		if (can_change(APPEARANCE_HAIR) && (href_list["hair"] in valid_hairstyles))
			if (owner.change_hair(href_list["hair"]))
				update_dna()
				return TRUE
	if (href_list["hair_color"])
		if (can_change(APPEARANCE_HAIR_COLOR))
			/* New hair system, no more anime character hair - Kachnov */
			var/new_hair = player_input(owner, "Please select a hair color.", "Hair Color", null, "anything", hair_colors, FALSE)
			if (new_hair == "Cancel")
				return
			var/hex_hair = hair_colors[new_hair]
			if (hex_hair && can_still_topic(state))
				var/r_hair = hex2num(copytext(hex_hair, 2, 4))
				var/g_hair = hex2num(copytext(hex_hair, 4, 6))
				var/b_hair = hex2num(copytext(hex_hair, 6, 8))
				if (owner.change_hair_color(r_hair, g_hair, b_hair))
					update_dna()
					return TRUE

	if (href_list["facial_hair"])
		if (can_change(APPEARANCE_FACIAL_HAIR) && (href_list["facial_hair"] in valid_facial_hairstyles))
			if (owner.change_facial_hair(href_list["facial_hair"]))
				update_dna()
				return TRUE
	if (href_list["facial_hair_color"])
		if (can_change(APPEARANCE_FACIAL_HAIR_COLOR))
			var/new_facial = player_input(usr, "Please select facial hair color.", "Facial Hair Color", null, "anything", hair_colors, FALSE)
			new_facial = hair_colors[new_facial]
			if (new_facial && can_still_topic(state))
				var/r_facial = hex2num(copytext(new_facial, 2, 4))
				var/g_facial = hex2num(copytext(new_facial, 4, 6))
				var/b_facial = hex2num(copytext(new_facial, 6, 8))
				if (owner.change_facial_hair_color(r_facial, g_facial, b_facial))
					update_dna()
					return TRUE
	if (href_list["eye_color"])
		if (can_change(APPEARANCE_EYE_COLOR))
			var/new_eyes = player_input(usr, "Please select eye color.", "Eye Color", rgb(owner.r_eyes, owner.g_eyes, owner.b_eyes), "color", null, TRUE)
			if (new_eyes && can_still_topic(state))
				var/r_eyes = hex2num(copytext(new_eyes, 2, 4))
				var/g_eyes = hex2num(copytext(new_eyes, 4, 6))
				var/b_eyes = hex2num(copytext(new_eyes, 6, 8))
				if (owner.change_eye_color(r_eyes, g_eyes, b_eyes))
					update_dna()
					return TRUE

	return FALSE

/datum/nano_module/appearance_changer/ui_actions(ui_key)
	return list("race", "gender", "skin_tone", "skin_color", "hair", "hair_color", "facial_hair", "facial_hair_color", "eye_color")

/datum/nano_module/appearance_changer/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE, var/datum/topic_state/_state = default_state)
	if (!owner || !owner.species)
		return

	generate_data(check_whitelist, whitelist, blacklist)
	var/list/data = host.initial_data()

	data["specimen"] = owner.species.name
	data["gender"] = owner.gender
	data["change_race"] = can_change(APPEARANCE_RACE)
	if (data["change_race"])
		var/species[0]
		for (var/specimen in valid_species)
			species[++species.len] =  list("specimen" = specimen)
		data["species"] = species

	data["change_gender"] = can_change(APPEARANCE_GENDER)
	if (data["change_gender"])
		var/genders[0]
		for (var/gender_key in owner.species.genders)
			genders[++genders.len] = list("gender_name" = capitalize(gender_key), "gender_key" = gender_key)
		data["genders"] = genders
	data["change_skin_tone"] = can_change_skin_tone()
	data["change_skin_color"] = can_change_skin_color()
	data["change_eye_color"] = can_change(APPEARANCE_EYE_COLOR)
	data["change_hair"] = can_change(APPEARANCE_HAIR)
	if (data["change_hair"])
		var/hair_styles[0]
		for (var/hair_style in valid_hairstyles)
			hair_styles[++hair_styles.len] = list("hairstyle" = hair_style)
		data["hair_styles"] = hair_styles
		data["hair_style"] = owner.h_style

	data["change_facial_hair"] = can_change(APPEARANCE_FACIAL_HAIR)
	if (data["change_facial_hair"])
		var/facial_hair_styles[0]
		for (var/facial_hair_style in valid_facial_hairstyles)
			facial_hair_styles[++facial_hair_styles.len] = list("facialhairstyle" = facial_hair_style)
		data["facial_hair_styles"] = facial_hair_styles
		data["facial_hair_style"] = owner.f_style

	data["change_hair_color"] = can_change(APPEARANCE_HAIR_COLOR)
	data["change_facial_hair_color"] = can_change(APPEARANCE_FACIAL_HAIR_COLOR)
	open_tgui(user, ui_key, "appearance_changer.tmpl", name, 800, 450, data, ui, force_open, _state, auto_update = TRUE)

/// Updates the owner's DNA if the changer allows it.
/datum/nano_module/appearance_changer/proc/update_dna()
	if (owner && (flags & APPEARANCE_UPDATE_DNA))
		owner.update_dna()

/// Returns TRUE when the changer allows changing flag.
/datum/nano_module/appearance_changer/proc/can_change(var/flag)
	return owner && (flags & flag)

/// Returns TRUE when the owner's skin tone can be changed.
/datum/nano_module/appearance_changer/proc/can_change_skin_tone()
	return owner && (flags & APPEARANCE_SKIN) && owner.species.appearance_flags & HAS_SKIN_TONE

/// Returns TRUE when the owner's skin colour can be changed.
/datum/nano_module/appearance_changer/proc/can_change_skin_color()
	return owner && (flags & APPEARANCE_SKIN) && owner.species.appearance_flags & HAS_SKIN_COLOR

/// Clears the cached hairstyle lists and regenerates the window data.
/datum/nano_module/appearance_changer/proc/cut_and_generate_data()
	// Making the assumption that the available species remain constant
	valid_facial_hairstyles.Cut()
	valid_facial_hairstyles.Cut()
	generate_data()

/// Builds the window data from the owner's species and appearance options.
/datum/nano_module/appearance_changer/proc/generate_data()
	if (!owner)
		return
	if (!valid_species.len)
		valid_species = owner.generate_valid_species(check_whitelist, whitelist, blacklist)
	if (!valid_hairstyles.len || !valid_facial_hairstyles.len)
		valid_hairstyles = owner.generate_valid_hairstyles(check_gender = FALSE)
		valid_facial_hairstyles = owner.generate_valid_facial_hairstyles()
