// Unaligned-house perks (player houses plan, PR 4): a registered house that
// belongs to no faction is a small faction of its own kin. It may take arms
// (one of the banner shapes and two tinctures) and raise them on a cloth
// banner where a faction would raise its own. A house in a faction flies the
// faction's banner instead, and keeps its arms for when it leaves.
// - Arms need a verified account (the verified soft whitelist) and may be
//   changed once a day.
// - Arms live on the house record in player_houses_state, so they save with
//   the land like the house itself.
// - No treasury, recruiting or chat: a house is one account.
// Nothing here sleeps.

#define HOUSE_ARMS_CHANGE_GAP (24 * 60 * 60 * 10)

// Heraldic tinctures offered for house arms, name = colour.
/// Returns the heraldic tinctures with their colours.
/proc/house_arms_tinctures()
	return list(
		"Or (gold)" = "#D4AF37",
		"Argent (silver)" = "#E8E8E8",
		"Gules (red)" = "#B22222",
		"Azure (blue)" = "#1F4E9A",
		"Vert (green)" = "#2E7D32",
		"Purpure (purple)" = "#6A1B9A",
		"Sable (black)" = "#202020",
		"Tenne (orange)" = "#C0661C",
	)

/// Returns the tincture name of colour, or null.
/proc/house_arms_tincture_name(colour)
	var/list/tinctures = house_arms_tinctures()
	for (var/name in tinctures)
		if (tinctures[name] == colour)
			return name
	return "plain"

// TRUE when arms is a well-formed list(shape, field colour, charge colour).
/// Returns TRUE when arms is a valid shape and two tinctures.
/proc/house_arms_valid(list/arms)
	if (!islist(arms) || arms.len != 3 || !(arms[1] in faction_symbol_shapes))
		return FALSE
	var/list/colours = list()
	var/list/tinctures = house_arms_tinctures()
	for (var/name in tinctures)
		colours += tinctures[name]
	return (arms[2] in colours) && (arms[3] in colours) && arms[2] != arms[3]

// The arms of house id in this land, or null.
/// Returns the arms of the player house id, or null when it has none or they are invalid.
/obj/map_metadata/proc/player_house_arms(id)
	var/list/house = id ? player_houses_state[id] : null
	if (!islist(house))
		return null
	var/list/arms = house["arms"]
	return house_arms_valid(arms) ? arms : null

// The house a character raises arms for: registered, and not in a faction.
/// Returns the player house of H when they belong to no faction, else null.
/proc/house_arms_unaligned_house(mob/living/human/H)
	if (!istype(H) || !map || (H.civilization && H.civilization != "none"))
		return null
	return map.player_house_of(H)

/// Returns the text describing arms, or null when they are not valid.
/proc/house_arms_blazon(list/arms)
	if (!house_arms_valid(arms))
		return null
	return "a [lowertext(house_arms_tincture_name(arms[3]))] [arms[1]] on [lowertext(house_arms_tincture_name(arms[2]))]"

// The banner as it will fly: the cloth, its two tinted halves and the charge,
// the layers /obj/structure/banner/faction lays down. Stacked by the picker window.
/// Returns the picker picture of a banner bearing shape in charge colour on field colour.
/proc/heraldry_picture(shape, field, charge)
	var/banners = 'icons/obj/banners.dmi'
	return picker_layers(list(list(banners, "banner_a", null), list(banners, "banner_a_1", charge), list(banners, "banner_a_2", field), list(banners, "b_[replacetext(shape, " ", "_")]", charge)))

// The shared editor for house arms and national flags: one window that always
// shows the banner as designed so far, with a row for each thing to change.
/// Lets user design a charge on a field, starting from current. Returns list(shape, field colour, charge colour), or null when they cancel.
/proc/heraldry_edit(mob/user, title, list/current)
	var/list/tinctures = house_arms_tinctures()
	var/shape = house_arms_valid(current) ? current[1] : faction_symbol_shapes[1]
	var/field = house_arms_valid(current) ? current[2] : tinctures["Azure (blue)"]
	var/charge = house_arms_valid(current) ? current[3] : tinctures["Or (gold)"]
	while (TRUE)
		var/list/design = list(shape, field, charge)
		var/list/rows = list(
			picker_option("Charge", "The symbol the banner bears. Now a [shape].", heraldry_picture(shape, field, charge)),
			picker_option("Field tincture", "The colour behind the charge. Now [lowertext(house_arms_tincture_name(field))].", null, null, null, null, list(field)),
			picker_option("Charge tincture", "The colour of the [shape]. Now [lowertext(house_arms_tincture_name(charge))].", null, null, null, null, list(charge)),
			picker_option("Use this design", "Take [house_arms_blazon(design)].", heraldry_picture(shape, field, charge), null, null, null, list(field, charge)))
		var/step = pick_option(user, "Design the banner. Nothing is decided until you choose Use this design.", title, rows)
		switch (step)
			if ("Charge")
				var/list/shapes = list()
				for (var/offered in faction_symbol_shapes)
					shapes += list(picker_option(offered, null, heraldry_picture(offered, field, charge)))
				var/picked = pick_option(user, "Which charge does it bear?", title, shapes, shape)
				if (picked in faction_symbol_shapes)
					shape = picked
			if ("Field tincture", "Charge tincture")
				var/for_field = step == "Field tincture"
				var/list/colours = list()
				for (var/name in tinctures)
					var/colour = tinctures[name]
					var/taken = colour == (for_field ? charge : field)
					colours += list(picker_option(name, null, for_field ? heraldry_picture(shape, colour, charge) : heraldry_picture(shape, field, colour), null, taken ? "The [for_field ? "charge" : "field"] already has this tincture" : null, null, list(colour)))
				var/picked = pick_option(user, for_field ? "Which tincture is the field?" : "Which tincture is the [shape]?", title, colours, house_arms_tincture_name(for_field ? field : charge))
				if (picked && tinctures[picked] && tinctures[picked] != (for_field ? charge : field))
					if (for_field)
						field = tinctures[picked]
					else
						charge = tinctures[picked]
			if ("Use this design")
				return house_arms_valid(design) ? design : null
			else
				return null

// Called from the Player Houses verb once the house is known.
/// Opens the menu for choosing the arms of house id.
/mob/living/human/proc/house_arms_menu(id)
	var/obj/map_metadata/land = map
	if (!land || !id || !islist(land.player_houses_state[id]))
		return
	var/list/arms = land.player_house_arms(id)
	if (arms)
		to_chat(src, SPAN_NOTICE("Its arms are [house_arms_blazon(arms)]."))
	if (!house_arms_unaligned_house(src))
		if (civilization && civilization != "none")
			to_chat(src, SPAN_NOTICE("While your house belongs to [civilization] it flies that faction's banner. Its own arms return if it leaves."))
		return
	var/account = player_house_account(src)
	if (!account || !account_verified(account))
		to_chat(src, SPAN_NOTICE("An unaligned house may take arms and raise them on a cloth banner once its account is verified."))
		return
	var/list/house = land.player_houses_state[id]
	var/last = house["arms_set"]
	if (isnum(last) && world.realtime < last + HOUSE_ARMS_CHANGE_GAP)
		to_chat(src, SPAN_NOTICE("Your house's arms can be changed again in [round((last + HOUSE_ARMS_CHANGE_GAP - world.realtime) / 36000, 1)] hours. A cloth faction banner made by an unaligned house shows its arms."))
		return
	if (WWinput(src, arms ? "Change your house's arms?" : "Your house belongs to no faction, so it may take arms of its own and raise them on a cloth banner. Take arms now?", "House Arms", "No", list("Yes", "No")) != "Yes")
		return
	var/list/new_arms = heraldry_edit(src, "House Arms", arms)
	if (!new_arms)
		return
	// Everything may have changed while the menus were open.
	if (land != map || land.player_house_of(src) != id || house_arms_unaligned_house(src) != id || player_house_account(src) != account || persistence_admission_blocked())
		return
	house = land.player_houses_state[id]
	if (!islist(house))
		return
	if (!house_arms_valid(new_arms))
		return
	house["arms"] = new_arms
	house["arms_set"] = world.realtime
	log_game("[key_name(src)] set the arms of house [house["name"]] to [house_arms_blazon(new_arms)].")
	to_chat(src, SPAN_NOTICE("House [html_encode(house["name"])] now bears [house_arms_blazon(new_arms)]. Make a cloth faction banner to raise them."))

// Crafting hooks (stack.dm): an unaligned house with arms may make a faction
// banner, and the banner shows the house.
/// Returns TRUE when H's house has arms and may craft a house banner.
/proc/house_banner_may_craft(mob/living/human/H)
	var/id = house_arms_unaligned_house(H)
	return id && map.player_house_arms(id) ? TRUE : FALSE

/// Dresses banner FB with the arms of H's house. Returns TRUE when it was applied.
/proc/house_banner_dress(mob/living/human/H, obj/structure/banner/faction/FB)
	var/id = house_arms_unaligned_house(H)
	var/list/arms = id ? map.player_house_arms(id) : null
	if (!arms || !istype(FB))
		return FALSE
	var/list/house = map.player_houses_state[id]
	FB.faction = "House [house["name"]]"
	FB.house_arms = TRUE
	FB.symbol = arms[1]
	FB.color1 = arms[3]
	FB.color2 = arms[2]
	return TRUE

#undef HOUSE_ARMS_CHANGE_GAP
