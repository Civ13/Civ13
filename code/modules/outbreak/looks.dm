// What the dead look like: body, skin, hair, beard, what they lack and what they wear.
//
// There are DEAD_LOOKS people the dead are drawn from, each always dressed the same in the same kind of place. A street
// full of them shows few of a kind, and the server still cuts moving limbs (walker_limbs.dm) for a few hundred looks only.
// Who died in this world and rose keeps their own hair. A body on the ground (body.dm) looks as its walker did.

/// How many people the dead are drawn from.
#define DEAD_LOOKS 48

/// Somebody the dead are drawn from.
/datum/outbreak_look
	/// Which body: 1 the usual, 2 heavy, 3 slight.
	var/build = 1
	var/woman = FALSE
	/// Hair, its colour, beard and the colour of the skin before it rotted, as text for outbreak_head() and outbreak_skin().
	var/face = ""
	/// Parts missing.
	var/list/lacks = null
	var/shoes = null

/// Returns look number n, from 1 to DEAD_LOOKS.
/proc/outbreak_look(n)
	var/static/list/kept = null
	if (!kept)
		kept = list()
		for (var/i in 1 to DEAD_LOOKS)
			kept += outbreak_make_look(i)
	return kept[(n - 1) % DEAD_LOOKS + 1]

/// Returns the number of a look anybody may have.
/proc/outbreak_any_look()
	return rand(1, DEAD_LOOKS)

/// Works out look number n.
/proc/outbreak_make_look(n)
	var/datum/outbreak_look/L = new
	L.woman = n % 2
	var/half = round(n / 2) // the nth man or woman
	L.build = list(1, 3, 1, 2, 1, 3, 2)[half % 7 + 1]
	var/hair
	var/beard = ""
	var/list/colours = list("#2b211b", "#4a3526", "#1c1a1a", "#6b4a2c", "#8c6d42", "#5a2f1c", "#3a2c22")
	var/colour = colours[half % colours.len + 1]
	if (L.woman)
		var/list/styles = list("hair_ponytail_s", "hair_bobcut_s", "hair_longfringe_s", "hair_bun_s", "hair_vlong_s", "hair_bobcurl_s", "hair_himecut_s", "hair_longbraid_s", "hair_scully_s")
		hair = styles[half % styles.len + 1]
	else
		var/list/styles = list("hair_a_s", "hair_crewcut_s", "bald_s", "hair_bedhead_s", "hair_parted_s", "hair_buzzcut_s", "hair_mulder_s", "hair_business_s", "hair_c_s", "hair_thinning_s", "hair_d_s")
		hair = styles[half % styles.len + 1]
		var/list/beards = list("", "facial_fullbeard_s", "", "facial_selleck_s", "facial_5oclock_s", "", "facial_smallbeard_s", "")
		beard = beards[half % beards.len + 1]
	if (half % 6 == 5)
		// Old.
		colour = half % 4 == 1 ? "#d2cfc8" : "#9a9791"
		if (!L.woman)
			hair = "hair_combover_s"
	var/list/skins = list("#ffffff", "#e8dcc6", "#ffffff", "#b08f72", "#dfe4d2", "#8a6a54")
	L.face = "[hair];[colour];[beard];[skins[half % skins.len + 1]]"
	switch (n % 12)
		if (4)
			L.lacks = list("l_hand_s")
		if (7)
			L.lacks = list("r_arm_s", "r_hand_s")
		if (10)
			L.lacks = list("l_arm_s", "l_hand_s")
	var/list/shoes = list(/obj/item/clothing/shoes/black, /obj/item/clothing/shoes/laceup, null, /obj/item/clothing/shoes/workboots, /obj/item/clothing/shoes/leather)
	if (L.woman)
		shoes = list(/obj/item/clothing/shoes/black, /obj/item/clothing/shoes/leather, null, /obj/item/clothing/shoes/sandal)
	L.shoes = shoes[half % shoes.len + 1]
	return L

/// Returns the picture file of a build.
/proc/outbreak_body_icon(build)
	return build == 2 ? 'icons/mob/zombie2.dmi' : (build == 3 ? 'icons/mob/zombie3.dmi' : 'icons/mob/zombie1.dmi')

/// Returns the parts of a whole body.
/proc/outbreak_body_parts()
	return list("chest_s", "head_s", "l_leg_s", "r_leg_s", "l_foot_s", "r_foot_s", "l_arm_s", "r_arm_s", "l_hand_s", "r_hand_s")

/// Returns the pictures of parts of a body of that build, with the skin of face, rot (0 to 1) gone.
/proc/outbreak_skin(build, list/parts, face, rot)
	. = list()
	var/file = outbreak_body_icon(build)
	var/list/read = splittext(face, ";")
	var/skin = outbreak_mixed(outbreak_rot_colour(rot), read.len > 3 ? read[4] : null)
	for (var/part in parts)
		var/image/limb = image(file, part)
		limb.color = skin
		. += limb

/// Returns the pictures of the hair and beard of face. The dirt of all that time lies on them too.
/proc/outbreak_head(face, rot)
	. = list()
	var/list/read = splittext(face, ";")
	if (read.len < 3)
		return
	for (var/state in list(read[3], read[1]))
		if (!state || state == "bald_s")
			continue
		var/image/hair = image(outbreak_hair(state, read[2]))
		hair.color = rgb(round(235 - 70 * rot), round(230 - 70 * rot), round(215 - 80 * rot))
		. += hair

/// Returns the picture of hair or a beard in a colour, which is added to it as people's is.
/proc/outbreak_hair(state, colour)
	var/static/list/kept = list()
	var/key = "[state] [colour]"
	if (!kept[key])
		var/icon/hair = icon('icons/mob/human_face.dmi', state)
		hair.Blend(colour, ICON_ADD)
		kept[key] = fcopy_rsc(hair)
	return kept[key]

/// Returns colour one seen through colour two.
/proc/outbreak_mixed(one, two)
	if (!two)
		return one
	var/list/A = rgb2num(one)
	var/list/B = rgb2num(two)
	return rgb(A[1] * B[1] / 255, A[2] * B[2] / 255, A[3] * B[3] / 255)

/// Returns how rotten the dead look, in tenths, so that those who rot alike share their pictures.
/proc/outbreak_rot_shown()
	return round(outbreak()?.rot() || 0, 0.1)

/// Returns the hair, beard and skin of H as the text of a face.
/proc/outbreak_face_of(mob/living/human/H)
	var/datum/sprite_accessory/hair = hair_styles_list[H.h_style]
	var/datum/sprite_accessory/beard = facial_hair_styles_list[H.f_style]
	return "[hair?.icon_state ? "[hair.icon_state]_s" : "bald_s"];[rgb(H.r_hair, H.g_hair, H.b_hair)];[beard?.icon_state && beard.icon_state != "bald" ? "[beard.icon_state]_s" : ""];#ffffff"

// ---------------------------------------------------------------- clothes

/// Returns the clothes of someone of look number n who died at x, y, as a list of types worn from the skin out.
/datum/ground_source/outbreak/proc/outfit_at(x, y, n)
	. = outfit_for(place_at(x, y), n)

/// Returns the clothes of look number n in a kind of place.
/datum/ground_source/outbreak/proc/outfit_for(place, n)
	var/datum/outbreak_look/L = outbreak_look(n)
	var/list/worn = dress_for(place, n, L)
	if (L.shoes)
		worn += L.shoes
	return worn

/datum/ground_source/outbreak/proc/dress_for(place, n, datum/outbreak_look/L)
	. = list()
	// The same for the same person in the same kind of place.
	var/roll = ground_hash(seed, n, length(place), 140) % 100
	var/other = ground_hash(seed, n, length(place), 141) % 100
	if (roll < 3)
		. += /obj/item/clothing/under/police
		if (other < 50)
			. += /obj/item/clothing/head/traffic_police
		return
	switch (place)
		if ("hospital")
			if (roll < 50)
				return list(one_of(list(/obj/item/clothing/under/scrubs, /obj/item/clothing/under/scrubs/blue, /obj/item/clothing/under/scrubs/navy, /obj/item/clothing/under/paramedic), other))
			if (roll < 65)
				return list(/obj/item/clothing/under/scrubs/navy, /obj/item/clothing/suit/storage/jacket/doctor)
		if ("police")
			if (roll < 60)
				. += /obj/item/clothing/under/police
				if (other < 40)
					. += /obj/item/clothing/suit/storage/jacket/police
				return
			if (roll < 75)
				return list(/obj/item/clothing/under/prisoner)
		if ("industrial", "garage", "hardware")
			if (roll < 65)
				. += one_of(list(/obj/item/clothing/under/industrial1, /obj/item/clothing/under/industrial2, /obj/item/clothing/under/industrial3, /obj/item/clothing/under/mechanic_outfit), roll)
				if (other < 40)
					. += one_of(list(/obj/item/clothing/suit/storage/jacket/highvis, /obj/item/clothing/head/helmet/modern/hardhat/yellow, /obj/item/clothing/head/helmet/modern/hardhat/orange), other)
				return
		if ("downtown")
			if (roll < 30 && !L.woman)
				return list(one_of(list(/obj/item/clothing/under/expensive/blue, /obj/item/clothing/under/expensive/red, /obj/item/clothing/under/expensive/green, /obj/item/clothing/under/expensive), other))
		if ("country", "lot")
			if (roll < 45)
				. += /obj/item/clothing/under/farmer_outfit
				if (other < 30)
					. += /obj/item/clothing/head/cowboyhat
				return
			if (roll < 52)
				return list(/obj/item/clothing/under/firefighter)
	if (L.woman)
		. += one_of(list(/obj/item/clothing/under/sundress/blue, /obj/item/clothing/under/modern8, /obj/item/clothing/under/modern3, /obj/item/clothing/under/sundress/red, /obj/item/clothing/under/modern1, /obj/item/clothing/under/sundress/purple, /obj/item/clothing/under/modern7, /obj/item/clothing/under/sundress/orange), roll)
	else
		. += one_of(list(/obj/item/clothing/under/modern1, /obj/item/clothing/under/modern2, /obj/item/clothing/under/trackpants, /obj/item/clothing/under/modern3, /obj/item/clothing/under/modern4, /obj/item/clothing/under/blue_shorts, /obj/item/clothing/under/modern7, /obj/item/clothing/under/red_shorts), roll)
	if (other < 30)
		. += one_of(list(/obj/item/clothing/suit/storage/jacket/charcoal_suit, /obj/item/clothing/suit/storage/jacket/navy_suit, /obj/item/clothing/suit/storage/jacket/bluevest, /obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown), other)
	else if (other > 91)
		. += one_of(list(/obj/item/weapon/storage/backpack/satchel, /obj/item/weapon/storage/backpack/duffel, /obj/item/weapon/storage/backpack/civbag), other)

/// Returns the entry of choices that number n falls on.
/datum/ground_source/outbreak/proc/one_of(list/choices, n)
	return choices[n % choices.len + 1]

#undef DEAD_LOOKS
