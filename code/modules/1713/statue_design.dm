// Designed statues and figurines (home decoration plan, phase 4, C2; Val
// 2026-11-16). A statue is carved in a pose: standing (the old figure, with
// era clothing and held objects), seated, one arm raised, kneeling or on
// horseback, the last four with an optional robe. Each takes a name, a
// description and an inscription cut into its base, and remembers who carved
// it. Small figurines in the same poses are carved from wood, stone, marble,
// bronze and other materials and set on tables and shelves; one standing
// loose in a room counts as art for mood and for a home. Art by Fable
// (icons/obj/statue_poses.dmi: pose_<pose>, pose_<pose>_drape,
// figurine_<pose>; tests/sprites/create_statue_poses.py). Statues and
// figurines are tinted by their material, as statues always were.

#define STATUE_INSCRIPTION_MAX 80

// pose -> list(label, era it needs or null)
/// Returns the cached table of statue poses.
/proc/statue_pose_table()
	var/static/list/poses = statue_design_poses_table()
	return poses

/// Builds the table of statue poses and their descriptions.
/proc/statue_design_poses_table()
	return list(
		"standing" = list("standing", null),
		"seated" = list("seated on a block", null),
		"raised" = list("standing with one arm raised", null),
		"kneeling" = list("kneeling", null),
		"riding" = list("on horseback", 1),
	)

// label -> pose, for the poses this era allows.
/// Returns the statue pose choices offered to players, grouped by era.
/proc/statue_pose_choices()
	var/list/eras = list()
	var/list/poses = statue_pose_table()
	for (var/pose in poses)
		var/list/P = poses[pose]
		eras[P[1]] = P[2]
	var/list/choices = list()
	for (var/label in era_options(eras))
		for (var/pose in poses)
			if (poses[pose][1] == label)
				choices[label] = pose
	return choices

/// Returns TRUE when pose is a known statue pose.
/proc/statue_pose_known(pose)
	return istext(pose) && (pose in statue_pose_table())

// An inscription as typed: one line, no markup, at most STATUE_INSCRIPTION_MAX.
/// Cleans a statue inscription into a single trimmed line. Returns null if text is not valid text.
/proc/statue_clean_inscription(text)
	if (!istext(text))
		return null
	text = trim(replacetext(replacetext(text, "\n", " "), "\t", " "))
	if (!length(text))
		return null
	return sanitize(copytext(text, 1, STATUE_INSCRIPTION_MAX + 1), STATUE_INSCRIPTION_MAX)

/// Asks user for an inscription to cut into the base of what and returns it cleaned.
/proc/statue_ask_inscription(mob/user, what)
	var/text = player_input(user, "What to cut into the base of [what]? Leave it blank for none (at most [STATUE_INSCRIPTION_MAX] letters).", "Inscription", "", "text", null, TRUE)
	return statue_clean_inscription(text)

// --- Statues -------------------------------------------------------------------

/obj/structure/religious/statue
	var/statue_pose = "standing"
	var/statue_inscription = null
	var/statue_author = null

// Asked once, right after the statue is carved (stack.dm).
/// Lets user choose the pose, clothing and other design details of the statue.
/obj/structure/religious/statue/proc/statue_design(mob/user)
	if (!user)
		return
	var/list/poses = statue_pose_choices()
	var/label = WWinput(user, "How should the figure stand?", "Statue", poses[1], poses)
	var/pose = poses[label]
	statue_pose = statue_pose_known(pose) ? pose : "standing"
	statue_layers = list()
	if (statue_pose == "standing")
		var/list/possible_clothes = era_options(list("none" = null, "toga" = null, "tunic" = 1, "medieval" = 2, "king" = 2,
			"templar" = 2, "knight" = 2, "colonial" = 3, "modern civilian" = 4, "modern military" = 5))
		var/inpc = WWinput(user, "What clothing to add?", "Statue", "none", possible_clothes)
		var/list/possible_objects = era_options(list("none" = null, "spear" = null, "spear and roman shield" = 1,
			"spear and oval shield" = 1, "spear and semioval shield" = 2, "sword and roman shield" = 2,
			"sword and oval shield" = 2, "sword and semioval shield" = 2, "flag" = 2, "rifle" = 3,
			"pistol" = list(4, 6), "assault rifle" = 7))
		var/inpo = WWinput(user, "What object or objects to add?", "Statue", "none", possible_objects)
		if (inpc != "none" && (inpc in possible_clothes))
			statue_layers += "cl_[inpc]"
		if (inpo != "none" && (inpo in possible_objects))
			if (findtext(inpo, " and "))
				if (findtext(inpo, "spear"))
					statue_layers += "obj_spear"
				else if (findtext(inpo, "sword"))
					statue_layers += "obj_sword"
				if (findtext(inpo, "roman shield"))
					statue_layers += "obj_shield1"
				else if (findtext(inpo, "semioval shield"))
					statue_layers += "obj_shield2"
				else if (findtext(inpo, "oval shield"))
					statue_layers += "obj_shield3"
			else
				statue_layers += "obj_[inpo]"
	else if (WWinput(user, "Carve the figure in a robe?", "Statue", "Yes", list("Yes", "No")) == "Yes")
		statue_layers += "drape"
	statue_inscription = statue_ask_inscription(user, "the statue")
	statue_author = user.real_name
	update_icon()

// Called by update_icon (religious.dm): a posed figure draws from the pose art.
/// Switches the statue to its pose icon. Returns FALSE when the statue is just standing and uses the default icon.
/obj/structure/religious/statue/proc/statue_pose_icon()
	if (!statue_pose_known(statue_pose) || statue_pose == "standing")
		icon = initial(icon)
		icon_state = initial(icon_state)
		return FALSE
	icon = 'icons/obj/statue_poses.dmi'
	icon_state = "pose_[statue_pose]"
	if ("drape" in statue_layers)
		overlays += image(icon, "pose_[statue_pose]_drape")
	return TRUE

/obj/structure/religious/statue/examine(mob/user)
	..()
	if (statue_inscription)
		to_chat(user, "Cut into its base: <i>\"[statue_inscription]\"</i>")
	if (statue_author)
		to_chat(user, SPAN_NOTICE("It was carved by [statue_author]."))

// --- Figurines -------------------------------------------------------------------

/obj/item/statue_figurine
	name = "figurine"
	desc = "A small carved figure, made to stand on a table or a shelf."
	icon = 'icons/obj/statue_poses.dmi'
	icon_state = "figurine_standing"
	w_class = ITEM_SIZE_SMALL
	value = 3
	var/figurine_pose = "standing"
	var/figurine_material = "wood"
	var/statue_inscription = null
	var/statue_author = null

/obj/item/statue_figurine/New()
	..()
	update_icon()

/obj/item/statue_figurine/after_load()
	..()
	update_icon()

/obj/item/statue_figurine/update_icon()
	icon_state = "figurine_[statue_pose_known(figurine_pose) ? figurine_pose : "standing"]"
	var/material/M = get_material_by_name(figurine_material)
	color = M ? M.icon_colour : null

// Asked once, right after the figurine is carved (stack.dm).
/// Sets the figurine's material and, if user is given, lets them choose its pose and name.
/obj/item/statue_figurine/proc/figurine_design(mob/user, material)
	if (istext(material) && get_material_by_name(material))
		figurine_material = material
	name = "[figurine_material] figurine"
	if (user)
		var/list/poses = statue_pose_choices()
		var/label = WWinput(user, "How should the figure stand?", "Figurine", poses[1], poses)
		var/pose = poses[label]
		figurine_pose = statue_pose_known(pose) ? pose : "standing"
		var/given = player_input(user, "Name the figurine, or leave it blank.", "Figurine", "", "text", null, TRUE)
		given = statue_clean_inscription(given)
		if (given)
			name = "[given] ([figurine_material] figurine)"
		statue_inscription = statue_ask_inscription(user, "the figurine")
		statue_author = user.real_name
	update_icon()

/obj/item/statue_figurine/examine(mob/user)
	..()
	to_chat(user, "A [figurine_material] figure, [statue_pose_known(figurine_pose) ? statue_pose_table()[figurine_pose][1] : "standing"].")
	if (statue_inscription)
		to_chat(user, "Cut into its base: <i>\"[statue_inscription]\"</i>")
	if (statue_author)
		to_chat(user, SPAN_NOTICE("It was carved by [statue_author]."))

#undef STATUE_INSCRIPTION_MAX
