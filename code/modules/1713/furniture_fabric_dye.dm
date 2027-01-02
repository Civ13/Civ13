// Dyed furniture fabric: cloth padding on beds, chairs, sofas and stools, and
// cloth curtains, take a dye from the same list tailoring uses. Padding with
// cloth asks for a colour; using another cloth sheet on cloth padding or a cloth
// curtain re-dyes it for that sheet. See docs/home-finishes.md.

#define FABRIC_UNDYED "#ffffff"

/obj/structure/bed
	var/padding_color = null // dye on cloth padding, or null

/obj/item/weapon/stool
	var/padding_color = null

// Dye name -> hex this person can use on fabric, with undyed first; null asks
// for any colour (textile mills).
/// Asks user to pick a dye colour for what, offering the dyes they know. Returns the chosen colour.
/proc/furniture_choose_dye(mob/living/human/user, what, current)
	var/list/dyes = tailoring_known_dyes(user)
	if (!dyes)
		return WWinput(user, "Choose a colour for [what].", "Dye", current || FABRIC_UNDYED, "color")
	return tailoring_pick_dye(user, "Choose a dye for [what]. Learning more tailoring brings more dyes.", dyes, current)

/// Returns the dye name for a fabric colour, dyed for unknown dyes, or null when undyed.
/proc/fabric_dye_label(color)
	if (!color || lowertext(color) == FABRIC_UNDYED)
		return null
	var/name = tailoring_dye_name(color)
	return name ? name : "dyed"

/// Returns W if it is a cloth stack with at least one sheet, otherwise null.
/proc/fabric_cloth_sheet(obj/item/W)
	if (!istype(W, /obj/item/stack/material/cloth))
		return null
	var/obj/item/stack/material/cloth/C = W
	return C.amount >= 1 ? C : null

// The dye picker can yield while the user moves or the cloth sheet changes hands.
/// Returns TRUE when user can apply colour to target using the cloth sheet.
/proc/fabric_dye_can_apply(obj/target, mob/user, obj/item/stack/material/cloth/sheet, colour)
	if (!colour || !user.Adjacent(target) || sheet.loc != user || sheet.amount < 1)
		return FALSE
	return TRUE

/// Returns the cloth dye when set, otherwise the padding material colour.
/proc/furniture_padding_shade(material/padding_material, padding_color)
	if (padding_color && padding_material && padding_material.name == "cloth")
		return padding_color
	return padding_material ? padding_material.icon_colour : null

/// Returns the colour of the bed's padding, the dye for cloth or the material colour.
/obj/structure/bed/proc/padding_shade()
	return furniture_padding_shade(padding_material, padding_color)

/// Returns the colour of the stool's padding, the dye for cloth or the material colour.
/obj/item/weapon/stool/proc/padding_shade()
	return furniture_padding_shade(padding_material, padding_color)

/// Returns the padding material label, with the dye name for coloured cloth.
/proc/furniture_padding_label(material/padding_material, padding_color, use_name = FALSE)
	var/base = use_name ? padding_material.use_name : padding_material.display_name
	var/dye = padding_material.name == "cloth" ? fabric_dye_label(padding_color) : null
	return dye ? "[dye] [base]" : base

/// Returns the padding name for the bed, with its dye name for cloth. Uses use_name when set.
/obj/structure/bed/proc/padding_label(use_name = FALSE)
	return furniture_padding_label(padding_material, padding_color, use_name)

/// Returns the padding name for the stool, with its dye name for cloth. Uses use_name when set.
/obj/item/weapon/stool/proc/padding_label(use_name = FALSE)
	return furniture_padding_label(padding_material, padding_color, use_name)

// Returns TRUE when the click was a dye step.
/// Dyes the bed's cloth padding with cloth W for user. Returns TRUE when W was handled.
/obj/structure/bed/proc/fabric_dye_step(obj/item/W, mob/user)
	if (!ishuman(user) || !padding_material || padding_material.name != "cloth")
		return FALSE
	var/obj/item/stack/material/cloth/C = fabric_cloth_sheet(W)
	if (!C)
		return FALSE
	var/colour = furniture_choose_dye(user, "\the [src]'s padding", padding_color)
	if (!fabric_dye_can_apply(src, user, C, colour) || !padding_material || padding_material.name != "cloth")
		return TRUE
	C.use(1)
	padding_color = lowertext(colour) == FABRIC_UNDYED ? null : colour
	update_icon()
	to_chat(user, "<span class='notice'>You recover \the [src] in fresh cloth.</span>")
	return TRUE

/// Dyes the stool's cloth padding with cloth W for user. Returns TRUE when W was handled.
/obj/item/weapon/stool/proc/fabric_dye_step(obj/item/W, mob/user)
	if (!ishuman(user) || !padding_material || padding_material.name != "cloth")
		return FALSE
	var/obj/item/stack/material/cloth/C = fabric_cloth_sheet(W)
	if (!C)
		return FALSE
	var/colour = furniture_choose_dye(user, "\the [src]'s padding", padding_color)
	if (!fabric_dye_can_apply(src, user, C, colour) || !padding_material || padding_material.name != "cloth")
		return TRUE
	C.use(1)
	padding_color = lowertext(colour) == FABRIC_UNDYED ? null : colour
	update_icon()
	to_chat(user, "<span class='notice'>You recover \the [src] in fresh cloth.</span>")
	return TRUE

/obj/structure/bed/attackby(obj/item/weapon/W, mob/user)
	if (modular_upholstery_click(W, user))
		return TRUE
	if (fabric_dye_step(W, user))
		return TRUE
	var/had = padding_material
	. = ..()
	if (!had && padding_material && padding_material.name == "cloth" && ishuman(user))
		var/colour = furniture_choose_dye(user, "the new padding", null)
		if (colour && lowertext(colour) != FABRIC_UNDYED && padding_material)
			padding_color = colour
			update_icon()

/obj/item/weapon/stool/attackby(obj/item/weapon/W, mob/user)
	if (fabric_dye_step(W, user))
		return TRUE
	var/had = padding_material
	. = ..()
	if (!had && padding_material && padding_material.name == "cloth" && ishuman(user))
		var/colour = furniture_choose_dye(user, "the new padding", null)
		if (colour && lowertext(colour) != FABRIC_UNDYED && padding_material)
			padding_color = colour
			update_icon()

/obj/structure/bed/after_load()
	..()
	// The first draft used the legacy one-piece cloth field.
	if (modular_furniture_shape && !furniture_upholstery_a && padding_material?.name == "cloth")
		furniture_upholstery_a = furniture_upholstery_record("cloth", padding_color)
		padding_material = null
		padding_color = null
	if (padding_color || modular_furniture_shape)
		update_icon()

/obj/item/weapon/stool/after_load()
	..()
	if (padding_color)
		update_icon()

// A cloth curtain re-dyed for one sheet of cloth.
/obj/structure/curtain/attackby(obj/item/weapon/W, mob/user)
	var/obj/item/stack/material/cloth/C = fabric_cloth_sheet(W)
	if (!C || !ishuman(user) || istype(src, /obj/structure/curtain/leather))
		return ..()
	if (istype(src, /obj/structure/curtain/medical))
		to_chat(user, SPAN_NOTICE("This plastic curtain cannot be dyed with cloth."))
		return TRUE
	var/colour = furniture_choose_dye(user, "\the [src]", color)
	if (!fabric_dye_can_apply(src, user, C, colour))
		return TRUE
	C.use(1)
	color = lowertext(colour) == FABRIC_UNDYED ? null : colour
	var/dye = fabric_dye_label(colour)
	name = dye ? "[dye] curtain" : initial(name)
	to_chat(user, "<span class='notice'>You hang a freshly dyed cloth on \the [src].</span>")
	return TRUE

/// Returns the RGB hex colour this atom was dyed with, or null if not dyed.
/atom/proc/dye_inspect_color()
	if (!istext(color) || length(color) < 7 || copytext(color, 1, 2) != "#")
		return null
	var/lower = lowertext(copytext(color, 1, 8))
	if (lower == FABRIC_UNDYED || lower == lowertext("[initial(color)]"))
		return null
	return lower

/obj/structure/bed/dye_inspect_color()
	return padding_color ? lowertext(copytext(padding_color, 1, 8)) : ..()

/obj/item/weapon/stool/dye_inspect_color()
	return padding_color ? lowertext(copytext(padding_color, 1, 8)) : ..()

/// Offers a clickable link on examine to inspect the exact hex and RGB values of a dyed atom.
/atom/proc/examine_dye_prompt(mob/user)
	if (!user || !dye_inspect_color())
		return
	to_chat(user, "<a href='byond://?src=\ref[src];inspect_dye=1'>Examine the dye closer.</a>")

/atom/Topic(href, list/href_list)
	. = ..()
	if (href_list && href_list["inspect_dye"])
		var/mob/M = usr
		if (!ismob(M) || QDELETED(src))
			return
		if (!(src in view(M)) && !(src in M.GetAllContents()))
			return
		var/hex = dye_inspect_color()
		if (!hex)
			return
		var/r = GetRedPart(hex)
		var/g = GetGreenPart(hex)
		var/b = GetBluePart(hex)
		to_chat(M, SPAN_NOTICE("Dye colour of \the [src]: <b>[uppertext(hex)]</b> (RGB: [r], [g], [b])."))

#undef FABRIC_UNDYED
