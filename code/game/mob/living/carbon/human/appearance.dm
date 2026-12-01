/// Opens the appearance changer window for user, limited to the given appearance flags.
/mob/living/human/proc/change_appearance(var/flags = APPEARANCE_ALL_HAIR, var/location = src, var/mob/user = src, var/check_species_whitelist = TRUE, var/list/species_whitelist = list(), var/list/species_blacklist = list(), var/datum/topic_state/_state = default_state)
	var/datum/nano_module/appearance_changer/AC = new(location, src, check_species_whitelist, species_whitelist, species_blacklist)
	AC.flags = flags
	AC.ui_interact(user, _state = _state)

/// Changes this human to new_species if it exists and differs from the current one.
/mob/living/human/proc/change_species(var/new_species)
	if (!new_species)
		return

	if (species == new_species)
		return

	if (!(new_species in all_species))
		return

	set_species(new_species)
	reset_hair()
	return TRUE

/// Changes this human's gender to _gender, resetting hair and updating the body. Returns TRUE when changed.
/mob/living/human/proc/change_gender(var/_gender)
	if (gender == _gender)
		return

	gender = _gender
	reset_hair()
	update_body()
	update_dna()
	return TRUE

/// Sets this human's hair style to hair_style when it is valid. Returns TRUE when changed.
/mob/living/human/proc/change_hair(var/hair_style)
	if (!hair_style)
		return

	if (h_style == hair_style)
		return

	if (!(hair_style in hair_styles_list))
		return

	h_style = hair_style

	update_hair()
	return TRUE

/// Sets this human's facial hair style to facial_hair_style when it is valid. Returns TRUE when changed.
/mob/living/human/proc/change_facial_hair(var/facial_hair_style)
	if (body_build.nofacialhair) return

	if (!facial_hair_style)
		return

	if (f_style == facial_hair_style)
		return

	if (!(facial_hair_style in facial_hair_styles_list))
		return

	f_style = facial_hair_style

	update_hair()
	return TRUE

/// Picks a random valid hair and facial hair style for this human.
/mob/living/human/proc/reset_hair()
	var/list/valid_hairstyles = generate_valid_hairstyles()
	var/list/valid_facial_hairstyles = generate_valid_facial_hairstyles()

	if (valid_hairstyles.len && !find_trait("Baldness"))
		h_style = pick(valid_hairstyles)
	else
		//this shouldn't happen
		h_style = "Bald"

	if (valid_facial_hairstyles.len)
		f_style = pick(valid_facial_hairstyles)
	else
		//this shouldn't happen
		f_style = "Shaved"

	update_hair()

/// Sets this human's eye colour to the given red, green and blue values and updates the body.
/mob/living/human/proc/change_eye_color(var/red, var/green, var/blue)
	if (red == r_eyes && green == g_eyes && blue == b_eyes)
		return

	r_eyes = red
	g_eyes = green
	b_eyes = blue

	update_eyes()
	update_body()
	return TRUE

/// Sets this human's hair colour to the given red, green and blue values.
/mob/living/human/proc/change_hair_color(var/red, var/green, var/blue)
	if (red == r_hair && green == g_hair && blue == b_hair)
		return

	r_hair = red
	g_hair = green
	b_hair = blue

	force_update_limbs()
	update_body()
	update_hair()
	return TRUE

/// Sets this human's facial hair colour to the given red, green and blue values.
/mob/living/human/proc/change_facial_hair_color(var/red, var/green, var/blue)
	if (red == r_facial && green == g_facial && blue == b_facial)
		return

	r_facial = red
	g_facial = green
	b_facial = blue

	update_hair()
	return TRUE

/// Sets this human's skin colour when the species supports it.
/mob/living/human/proc/change_skin_color(var/red, var/green, var/blue)
	if (red == r_skin && green == g_skin && blue == b_skin || !(species.appearance_flags & HAS_SKIN_COLOR))
		return

	r_skin = red
	g_skin = green
	b_skin = blue

	force_update_limbs()
	update_body()
	return TRUE

/// Sets this human's skin tone when the species supports it. Returns TRUE when changed.
/mob/living/human/proc/change_skin_tone(var/tone)
	if (s_tone == tone || !(species.appearance_flags & HAS_SKIN_TONE))
		return

	s_tone = tone

	force_update_limbs()
	update_body()
	return TRUE

/// Refreshes this human's DNA record from their current appearance.
/mob/living/human/proc/update_dna()
	check_dna()
	dna.ready_dna(src)

/// Returns the list of species names this human may choose, optionally filtered by whitelist and blacklist.
/mob/living/human/proc/generate_valid_species(var/check_whitelist = TRUE, var/list/whitelist = list(), var/list/blacklist = list())
	var/list/valid_species = new()
	for (var/current_species_name in all_species)
		var/datum/species/current_species = all_species[current_species_name]

		if (check_whitelist && !check_rights(R_ADMIN, FALSE, src)) //If we're using the whitelist, make sure to check it!
			if (!(current_species.spawn_flags & CAN_JOIN))
				continue
			if (whitelist.len && !(current_species_name in whitelist))
				continue
			if (blacklist.len && (current_species_name in blacklist))
				continue

		valid_species += current_species_name

	return valid_species

/// Returns the hair styles valid for this human's gender and, when growth is set, their hair growth.
/mob/living/human/proc/generate_valid_hairstyles(var/check_gender = TRUE, var/growth = FALSE)
	var/list/valid_hairstyles = new()
	for (var/hairstyle in hair_styles_list)
		var/datum/sprite_accessory/S = hair_styles_list[hairstyle]

		if (check_gender && gender == MALE && S.gender == FEMALE)
			continue
		if (check_gender && gender == FEMALE && S.gender == MALE)
			continue
		if (growth && h_growth < S.growth)
			continue
		if (!(species.get_bodytype() in S.species_allowed))
			continue
		valid_hairstyles += hairstyle

	return valid_hairstyles

/// Sets this human's custom hair design, or clears it when design is null. Returns TRUE when changed.
/mob/living/human/proc/set_hair_design(list/design)
	if (design && !grooming_can_style(design))
		return FALSE
	if (!hair_design && !design)
		return FALSE
	hair_design = design?.Copy()
	update_hair()
	update_body()
	return TRUE

/// Returns the facial hair styles valid for this human's gender and, when growth is set, their facial hair growth.
/mob/living/human/proc/generate_valid_facial_hairstyles(var/growth = FALSE)
	var/list/valid_facial_hairstyles = new()
	for (var/facialhairstyle in facial_hair_styles_list)
		var/datum/sprite_accessory/S = facial_hair_styles_list[facialhairstyle]

		if (gender == MALE && S.gender == FEMALE)
			continue
		if (gender == FEMALE && S.gender == MALE)
			continue
		if (growth && f_growth < S.growth)
			continue
		if (!(species.get_bodytype() in S.species_allowed))
			continue

		valid_facial_hairstyles += facialhairstyle

	return valid_facial_hairstyles

/// Refreshes the colour and icon of every external organ, then redraws the body.
/mob/living/human/proc/force_update_limbs()
	for (var/obj/item/organ/external/O in organs)
		O.sync_colour_to_human(src)
		O.update_icon()
	update_body(0)
