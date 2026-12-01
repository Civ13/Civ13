// Jewellery (home decoration plan, phase 4, C7; Val 2026-11-16). Rings,
// brooches and pendants (worn on clothing like necklaces) and circlets (worn
// on the head) are made from copper, bronze, brass, silver or gold and show
// their metal's colour. A cut stone is set with a chisel in the other hand
// and pried out with a chisel, as for any clothing (gemstones.dm); the
// setting shows it in the stone's colour. A knife engraves a short line that
// shows on examine. Art by Fable (icons/obj/jewellery.dmi,
// icons/mob/jewellery.dmi; tests/sprites/create_jewellery.py).

#define JEWELLERY_ENGRAVING_MAX 60

// The metals jewellery is made from: material name -> shown name.
/// Returns the list of metals jewellery can be made from.
/proc/jewellery_metals()
	var/static/list/metals
	if (!metals)
		metals = list("copper" = "copper", "bronze" = "bronze", "brass" = "brass", "silver" = "silver", "gold" = "gold")
	return metals

/// Returns the colour of the named metal, or null if unknown.
/proc/jewellery_metal_colour(metal)
	var/material/M = get_material_by_name(metal)
	return M ? M.icon_colour : null

/// Cleans engraving text, returning null if it is empty or not text.
/proc/jewellery_clean_engraving(text)
	if (!istext(text))
		return null
	text = trim(replacetext(text, "\n", " "))
	if (!length(text))
		return null
	return sanitize(copytext(text, 1, JEWELLERY_ENGRAVING_MAX + 1), JEWELLERY_ENGRAVING_MAX)

// The gem setting over a piece: the stone's colour, not the metal's.
/// Returns a tinted gem overlay image for the given icon state, or null without a colour.
/proc/jewellery_gem_image(icon_file, state, gem_colour)
	if (!gem_colour)
		return null
	var/image/G = image(icon_file, state)
	G.color = gem_colour
	G.appearance_flags = RESET_COLOR
	return G

// Asks for and keeps an engraving. Returns the engraving or null.
/// Asks user for engraving text and applies it to the jewellery piece.
/proc/jewellery_engrave(obj/item/clothing/piece, mob/user)
	var/text = jewellery_clean_engraving(player_input(user, "What should be engraved on \the [piece]? Leave it blank to smooth it off (at most [JEWELLERY_ENGRAVING_MAX] letters).", "Engraving", piece:engraving, "text", null, TRUE))
	if (QDELETED(piece) || !piece.Adjacent(user))
		return null
	piece:engraving = text
	piece.update_icon()
	to_chat(user, SPAN_NOTICE(text ? "You engrave \the [piece]." : "You smooth the engraving off \the [piece]."))
	return text

// --- Worn on clothing: rings, brooches and pendants ----------------------------

/obj/item/clothing/accessory/jewellery
	name = "ring"
	desc = "A plain metal ring. A cut stone can be set into it with a chisel, and a knife engraves it."
	icon = 'icons/obj/jewellery.dmi'
	icon_state = "ring"
	icon_override = 'icons/mob/jewellery.dmi'
	slot = "decor"
	w_class = ITEM_SIZE_TINY
	value = 3
	flags = CONDUCT
	var/piece = "ring" // the art's state name
	var/metal = "copper"
	var/engraving = null

/obj/item/clothing/accessory/jewellery/New(loc, material)
	..(loc)
	if (istext(material) && (material in jewellery_metals()))
		metal = material
		if (metal == "silver" || metal == "gold")
			value *= 3 // precious metal
	update_icon()

/obj/item/clothing/accessory/jewellery/after_load()
	..()
	mob_overlay = null
	inv_overlay = null
	update_icon()

/obj/item/clothing/accessory/jewellery/update_icon()
	if (!(metal in jewellery_metals()))
		metal = "copper"
	icon_state = piece
	name = "[metal] [initial(name)]"
	color = jewellery_metal_colour(metal)
	overlays.Cut()
	var/image/G = jewellery_gem_image(icon, "[piece]_gem", set_gem_colour)
	if (G)
		overlays += G
	if (engraving)
		var/image/E = image(icon, "engraved")
		E.appearance_flags = RESET_COLOR
		overlays += E
	mob_overlay = null
	inv_overlay = null

/obj/item/clothing/accessory/jewellery/get_mob_overlay()
	if (!mob_overlay)
		if (!(piece in icon_states(icon_override)))
			mob_overlay = image(icon_override, "") // a ring does not show when worn
			return mob_overlay
		mob_overlay = image(icon_override, piece)
		mob_overlay.color = color
		var/image/G = jewellery_gem_image(icon_override, "[piece]_gem", set_gem_colour)
		if (G)
			mob_overlay.overlays += G
	return mob_overlay

/obj/item/clothing/accessory/jewellery/attackby(obj/item/I, mob/user)
	if (is_tool(I, TOOL_KNIFE) && !is_tool(I, TOOL_CHISEL))
		jewellery_engrave(src, user)
		return
	..()

/obj/item/clothing/accessory/jewellery/examine(mob/user)
	..()
	if (engraving)
		to_chat(user, "Engraved on it: <i>\"[engraving]\"</i>")

/obj/item/clothing/accessory/jewellery/brooch
	name = "brooch"
	desc = "A metal brooch pinned to clothing. A cut stone can be set into it with a chisel, and a knife engraves it."
	icon_state = "brooch"
	piece = "brooch"
	value = 4

/obj/item/clothing/accessory/jewellery/pendant
	name = "pendant"
	desc = "A metal pendant on a fine chain. A cut stone can be set into it with a chisel, and a knife engraves it."
	icon_state = "pendant"
	piece = "pendant"
	value = 4

// --- Worn on the head: circlets --------------------------------------------------

/obj/item/clothing/head/circlet
	name = "circlet"
	desc = "A slim metal band worn round the brow. A cut stone can be set into it with a chisel, and a knife engraves it."
	icon = 'icons/obj/jewellery.dmi'
	icon_state = "circlet"
	item_state = "circlet"
	icon_override = 'icons/mob/jewellery.dmi'
	flags_inv = 0 // hair shows under it
	body_parts_covered = 0
	w_class = ITEM_SIZE_TINY
	value = 5
	flags = CONDUCT
	var/metal = "copper"
	var/engraving = null

/obj/item/clothing/head/circlet/New(loc, material)
	..(loc)
	if (istext(material) && (material in jewellery_metals()))
		metal = material
		if (metal == "silver" || metal == "gold")
			value *= 3 // precious metal
	update_icon()

/obj/item/clothing/head/circlet/after_load()
	..()
	update_icon()

/obj/item/clothing/head/circlet/update_icon()
	if (!(metal in jewellery_metals()))
		metal = "copper"
	name = "[metal] circlet"
	color = jewellery_metal_colour(metal)
	overlays.Cut()
	var/image/G = jewellery_gem_image(icon, "circlet_gem", set_gem_colour)
	if (G)
		overlays += G
	if (engraving)
		var/image/E = image(icon, "engraved")
		E.appearance_flags = RESET_COLOR
		overlays += E
	if (ismob(loc))
		var/mob/M = loc
		M.update_inv_head()

// The worn circlet's metal tint and stone (update_inv_head, update_icons.dm).
/// Adds the circlet colour and gem overlay to the worn image standing.
/obj/item/clothing/head/circlet/proc/worn_layers(image/standing)
	standing.color = color
	var/image/G = jewellery_gem_image(icon_override, "circlet_gem", set_gem_colour)
	if (G)
		standing.overlays += G

/obj/item/clothing/head/circlet/attackby(obj/item/I, mob/user)
	if (is_tool(I, TOOL_KNIFE) && !is_tool(I, TOOL_CHISEL))
		jewellery_engrave(src, user)
		return
	..()

/obj/item/clothing/head/circlet/examine(mob/user)
	..()
	if (engraving)
		to_chat(user, "Engraved on it: <i>\"[engraving]\"</i>")

#undef JEWELLERY_ENGRAVING_MAX
