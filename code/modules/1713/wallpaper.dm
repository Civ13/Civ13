// Era wall upgrades, layer 3: wallpaper and glazed wall tiles (docs/wall-layers.md).
//
// Wallpaper: use a pigment on a sheet of paper to print a roll in one of the
// patterns you know (twelve, from painted cloth with Tailoring to vinyl with
// Synthetic Fabrics), tinted the pigment's colour. Paste the roll in a
// container holding wallpaper paste (flour and water), then hang it on a
// plastered or wooden wall, not on harm intent. A papered wall counts as
// finished for home comfort. In a damp room (draughty, open to the weather, or
// unheated in winter or the wet season) the paper peels a stage every few real
// days, checked when someone judges or sleeps in the room. Badly peeling paper
// no longer counts; hang a fresh roll over it.
//
// Wall tiles: 2 terracotta set on a plastered or masonry wall (Glassworking),
// in square, metro or small mosaic tiles. They count as finished and never
// peel; a pigment tints the glaze.
//
// A crowbar strips paper or tiles first, then plaster (wall_layers.dm). Paint
// does not go over paper or tiles. Fable 5.2 drew icons/obj/wallpaper.dmi
// (tests/sprites/create_wallpaper.py); patterns are masked to the wall's own
// shape at run time.

#define WALLPAPER_PASTE 5
#define WALLPAPER_TILE_COST 2
#define WALLPAPER_PEEL_STEP (3 * 24 * 36000)
#define WALLPAPER_TILE_GLAZE "#ece9e2"

/obj/covers
	var/wall_surface = null        // "wallpaper" or "tiles"
	var/wall_surface_style = null  // icon state in icons/obj/wallpaper.dmi
	var/wall_surface_color = null
	var/wall_surface_name = null   // pattern or tile name for examine
	var/wall_peel = 0              // 0 sound, 1 peeling, 2 peeling badly
	var/wall_peel_checked = 0      // world.realtime of the last damp check

/// Returns the wallpaper patterns: name = list(icon state, research node).
/proc/wallpaper_patterns_table()
	return list(
		"painted cloth" = list("wallpaper_painted_cloth", "tailoring"),
		"fleur-de-lis" = list("wallpaper_fleur", "tailoring"),
		"damask" = list("wallpaper_damask", "printing_currency"),
		"toile" = list("wallpaper_toile", "printing_currency"),
		"chinoiserie" = list("wallpaper_chinoiserie", "printing_currency"),
		"regency stripe" = list("wallpaper_regency_stripe", "printing_currency"),
		"floral" = list("wallpaper_victorian_floral", "factories"),
		"trellis" = list("wallpaper_trellis", "factories"),
		"leaf" = list("wallpaper_leafy", "factories"),
		"art deco" = list("wallpaper_art_deco", "modern_construction"),
		"geometric" = list("wallpaper_geometric", "industrial_plastics"),
		"vinyl" = list("wallpaper_vinyl", "synthetics"))

/// Returns the tile styles: name = icon state.
/proc/wallpaper_tiles_table()
	return list("square tiles" = "tiles_square", "metro tiles" = "tiles_metro", "mosaic tiles" = "tiles_small")

/// Returns the names of the wallpaper patterns user knows.
/proc/wallpaper_known_patterns(mob/user)
	. = list()
	var/list/table = wallpaper_patterns_table()
	for (var/name in table)
		var/list/entry = table[name]
		if (research_node_known(user, entry[2]))
			. += name

/datum/reagent/wallpaper_paste
	name = "Wallpaper Paste"
	id = "wallpaper_paste"
	description = "Flour cooked into a thin paste with water, for hanging paper."
	taste_description = "stale bread"
	reagent_state = LIQUID
	color = "#e8e0c8"

/datum/chemical_reaction/wallpaper_paste
	name = "Wallpaper Paste"
	id = "wallpaper_paste"
	result = "wallpaper_paste"
	required_reagents = list("flour" = 1, "water" = 2)
	inhibitors = list("enzyme" = 1) // leaves flour, water and enzyme to brew wheat beer
	result_amount = 3

/obj/item/wallpaper_roll
	name = "wallpaper roll"
	desc = "A roll of printed paper for a wall. Paste it in a container of wallpaper paste, then hang it on a plastered or wooden wall."
	icon = 'icons/obj/wallpaper.dmi'
	icon_state = "wallpaper_roll"
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE
	var/pattern = "damask"
	var/pasted = FALSE

/obj/item/wallpaper_roll/proc/update_roll_name()
	name = "[pasted ? "pasted " : ""][pattern] wallpaper roll"

/obj/item/wallpaper_roll/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag || !istype(target, /obj/item/weapon/reagent_containers))
		return ..()
	var/obj/item/weapon/reagent_containers/C = target
	if (pasted)
		to_chat(user, SPAN_NOTICE("\The [src] is already pasted."))
		return TRUE
	if (!C.reagents || !C.is_open_container() || !C.reagents.has_reagent("wallpaper_paste", WALLPAPER_PASTE))
		to_chat(user, SPAN_WARNING("You need an open container with [WALLPAPER_PASTE] units of wallpaper paste: flour stirred into water."))
		return TRUE
	C.reagents.remove_reagent("wallpaper_paste", WALLPAPER_PASTE)
	pasted = TRUE
	update_roll_name()
	to_chat(user, SPAN_NOTICE("You brush paste onto the back of \the [src]."))
	return TRUE

/// Prints a wallpaper roll from paper P with pigment G for user. TRUE when it handled the click.
/proc/wallpaper_print_roll(obj/item/pigment/G, obj/item/weapon/paper/P, mob/user)
	if (!istype(G) || !istype(P) || !user)
		return FALSE
	var/list/known = wallpaper_known_patterns(user)
	if (!known.len)
		to_chat(user, SPAN_WARNING("You don't know how to print wallpaper. Painted cloth patterns come with Tailoring."))
		return TRUE
	if (G.pigment_uses <= 0 || !G.pigment_colors.len)
		to_chat(user, SPAN_WARNING("\The [G] is used up."))
		return TRUE
	var/pattern = WWinput(user, "Which pattern do you print?", "Wallpaper", known[1], known + "Cancel")
	if (!pattern || pattern == "Cancel" || QDELETED(P) || QDELETED(G) || G.loc != user)
		return TRUE
	var/colour = G.pigment_colors[1]
	if (G.pigment_colors.len > 1)
		colour = WWinput(user, "Which colour?", "Wallpaper", colour, G.pigment_colors)
		if (!colour || QDELETED(P) || G.loc != user)
			return TRUE
	user.visible_message(SPAN_NOTICE("[user] prints a pattern across a sheet of paper."), SPAN_NOTICE("You print [pattern] wallpaper."))
	if (!do_after(user, 30, P) || QDELETED(P) || QDELETED(G) || G.pigment_uses <= 0)
		return TRUE
	var/turf/T = get_turf(P)
	qdel(P)
	G.pigment_uses--
	var/obj/item/wallpaper_roll/R = new(T)
	R.pattern = pattern
	R.color = colour
	R.update_roll_name()
	user.put_in_hands(R)
	return TRUE

/// Whether this wall can be papered: plastered, or timber.
/obj/covers/proc/wall_takes_paper()
	return wall && !incomplete && (wall_plaster || wood)

/// Whether this wall can be tiled: plastered, or masonry.
/obj/covers/proc/wall_takes_tiles()
	return wall && !incomplete && (wall_plaster || !wood)

/// Hangs the wallpaper roll R on this wall for user.
/obj/covers/proc/wall_hang_paper(obj/item/wallpaper_roll/R, mob/living/user)
	if (!wall_takes_paper())
		to_chat(user, SPAN_WARNING("Paper needs a plastered or wooden wall to hang on."))
		return
	if (wall_surface == "tiles")
		to_chat(user, SPAN_WARNING("Prise the tiles off \the [src] with a crowbar first."))
		return
	if (!R.pasted)
		to_chat(user, SPAN_WARNING("Paste \the [R] first: dip it in a container of wallpaper paste."))
		return
	var/list/entry = wallpaper_patterns_table()[R.pattern]
	if (!entry)
		return
	user.visible_message(SPAN_NOTICE("[user] starts hanging paper on \the [src]."), SPAN_NOTICE("You start hanging \the [R] on \the [src]."))
	if (!do_after(user, 40, src) || QDELETED(src) || QDELETED(R) || wall_surface == "tiles")
		return
	wall_surface = "wallpaper"
	wall_surface_style = entry[1]
	wall_surface_color = R.color
	wall_surface_name = R.pattern
	wall_peel = 0
	wall_peel_checked = world.realtime
	finish_color = null
	finish_kind = null
	qdel(R)
	update_icon()
	to_chat(user, SPAN_NOTICE("You smooth the paper flat on \the [src]."))

/// Sets glazed tiles from the terracotta stack S on this wall for user.
/obj/covers/proc/wall_set_tiles(obj/item/stack/S, mob/living/user)
	if (!wall_takes_tiles())
		to_chat(user, SPAN_WARNING("Tiles need a plastered or masonry wall to set into."))
		return
	if (wall_surface)
		to_chat(user, SPAN_WARNING("Strip \the [src] with a crowbar first."))
		return
	if (!research_node_known(user, "glassworking"))
		to_chat(user, SPAN_WARNING("You don't know how to glaze and set wall tiles."))
		return
	if (S.amount < WALLPAPER_TILE_COST)
		to_chat(user, SPAN_WARNING("You need [WALLPAPER_TILE_COST] [S.name] to tile \the [src]."))
		return
	var/list/styles = wallpaper_tiles_table()
	var/style = WWinput(user, "Which tiles?", "Wall Tiles", "square tiles", styles + "Cancel")
	if (!style || style == "Cancel" || !styles[style])
		return
	user.visible_message(SPAN_NOTICE("[user] starts setting tiles on \the [src]."), SPAN_NOTICE("You start setting [style] on \the [src]."))
	if (!do_after(user, 60, src) || QDELETED(src) || QDELETED(S) || wall_surface || S.amount < WALLPAPER_TILE_COST)
		return
	S.use(WALLPAPER_TILE_COST)
	wall_surface = "tiles"
	wall_surface_style = styles[style]
	wall_surface_color = WALLPAPER_TILE_GLAZE
	wall_surface_name = style
	wall_peel = 0
	finish_color = null
	finish_kind = null
	update_icon()
	to_chat(user, SPAN_NOTICE("\The [src] is tiled."))

/// Strips paper or tiles off this wall for user.
/obj/covers/proc/wall_strip_surface(mob/living/user)
	if (!wall_surface)
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts stripping \the [src]."), SPAN_NOTICE("You start stripping the [wall_surface == "tiles" ? "tiles" : "paper"] off \the [src]."))
	if (!do_after(user, 40, src) || QDELETED(src) || !wall_surface)
		return TRUE
	wall_surface = null
	wall_surface_style = null
	wall_surface_color = null
	wall_surface_name = null
	wall_peel = 0
	update_icon()
	return TRUE

/// Tints a tiled wall's glaze with pigment G for user. TRUE when it handled the click.
/obj/covers/proc/wall_tint_tiles(obj/item/pigment/G, mob/user)
	if (wall_surface != "tiles")
		return FALSE
	if (G.pigment_uses <= 0 || !G.pigment_colors.len)
		to_chat(user, SPAN_WARNING("\The [G] is used up."))
		return TRUE
	var/colour = G.pigment_colors[1]
	if (G.pigment_colors.len > 1)
		colour = WWinput(user, "Which colour of glaze?", "Wall Tiles", colour, G.pigment_colors)
		if (!colour || G.loc != user)
			return TRUE
	G.pigment_uses--
	wall_surface_color = colour
	update_icon()
	to_chat(user, SPAN_NOTICE("You colour the glaze on \the [src]."))
	return TRUE

/// Whether this wall's paper or tiles count as a finished wall.
/obj/covers/proc/wall_surface_finished()
	return wall_surface && wall_peel < 2

/// Peels this wall's paper a stage when the room inside it is damp. Checked at most every few real days.
/obj/covers/proc/wall_surface_weather(turf/inside)
	if (wall_surface != "wallpaper" || wall_peel >= 2)
		return
	if (world.realtime - wall_peel_checked < WALLPAPER_PEEL_STEP)
		return
	wall_peel_checked = world.realtime
	if (!wallpaper_room_damp(building_room_at(inside)))
		return
	wall_peel++
	update_icon()

/// Whether room R is damp enough to lift paper: open, draughty, or cold and unheated in winter or the wet season.
/proc/wallpaper_room_damp(datum/building_room/R)
	if (!R || R.draughty)
		return TRUE
	return R.heat <= 0 && (season == SEASON_WINTER || season == SEASON_WET)

/// The examine line for this wall's paper or tiles, or null.
/obj/covers/proc/wall_surface_examine()
	if (wall_surface == "tiles")
		return "It is set with [wall_surface_name]."
	if (wall_surface != "wallpaper")
		return null
	var/text = "It is papered in [wall_surface_name] wallpaper."
	if (wall_peel == 1)
		text += " The paper is starting to peel in the damp."
	else if (wall_peel >= 2)
		text += " The paper is peeling badly; hang a fresh roll over it."
	return text

/// Returns the overlay images for this wall's paper or tiles, masked to the wall's own shape.
/obj/covers/proc/wall_surface_overlays()
	if (!wall_surface || !wall_surface_style || !icon || !icon_state)
		return null
	. = list()
	var/icon/shape = icon(icon, icon_state, dir)
	var/image/P = image('icons/obj/wallpaper.dmi', wall_surface_style, layer = layer + 0.006)
	P.color = wall_surface_color
	P.filters += filter(type = "alpha", icon = shape)
	if (wall_peel > 0)
		P.filters += filter(type = "alpha", icon = icon('icons/obj/wallpaper.dmi', "wallpaper_gone[wall_peel]"))
		var/image/curl = image('icons/obj/wallpaper.dmi', "wallpaper_peel[wall_peel]", layer = layer + 0.007)
		curl.color = wall_surface_color
		curl.filters += filter(type = "alpha", icon = shape)
		. += curl
	. += P

#undef WALLPAPER_PASTE
#undef WALLPAPER_TILE_COST
#undef WALLPAPER_PEEL_STEP
#undef WALLPAPER_TILE_GLAZE
