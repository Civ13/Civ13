// Mosaics (home decoration plan, phase 4, C4; Val 2026-11-16). A tray of
// tesserae is designed in the painting editor, one pixel to a tessera, eight
// tesserae to a tile edge, then set into the floor from its tile to the east
// and north: one tile, 2x2, 3x3 or 5x5. The colours are stone tesserae
// (stone masonry), marble (monuments and statuary) and glass (glassworking).
// A laid mosaic counts as art and floor cover for a home, and it is lifted
// again with a crowbar. Like every finished picture it counts toward the
// land's picture cap. Art by Fable (icons/obj/mosaics.dmi: tesserae,
// mosaic_grout, mosaic_edge_<dir>; tests/sprites/create_mosaics.py).

#define MOSAIC_MORTAR "#a69c88"
#define MOSAIC_CELL 4 // pixels to a tessera
#define MOSAIC_PER_TILE 8 // tesserae to a tile edge

// research node -> list(colour name -> hex)
/// Returns the table of mosaic tile colours available for each crafting skill.
/proc/mosaic_colour_table()
	var/static/list/colours
	if (!colours)
		colours = list(
			"stone_masonry" = list("limestone" = "#d8d0c0", "grey stone" = "#8f8b84", "basalt" = "#4a4744",
				"sandstone" = "#b88a5a", "terracotta" = "#9c4a32", "black stone" = "#2b2724"),
			"monuments" = list("white marble" = "#efece6", "green marble" = "#5f8a6e", "pink marble" = "#c98d8d", "porphyry" = "#8a3a3a"),
			"glassworking" = list("cobalt glass" = "#2f56b0", "turquoise glass" = "#3d9a7a", "gold glass" = "#d6a832",
				"ruby glass" = "#b52b3a", "purple glass" = "#5e3a8c"),
		)
	return colours

/obj/item/canvas/mosaic
	name = "tray of tesserae"
	desc = "Cut stone, marble and glass cubes for a one-tile mosaic. Use it in hand to lay out the design, then set it into a floor."
	icon = 'icons/obj/mosaics.dmi'
	icon_state = "tesserae"
	w_class = ITEM_SIZE_NORMAL
	format = "mosaic_1"
	format_weight = 0.25
	needs_easel = FALSE
	uses_pigments = FALSE
	base_colour = MOSAIC_MORTAR
	canvas_w = 8
	canvas_h = 8
	art_w = 8
	art_h = 8
	value = 3
	var/tiles = 1 // tiles to an edge when laid

/obj/item/canvas/mosaic/medium
	name = "tray of tesserae (2x2)"
	desc = "Cut stone, marble and glass cubes for a mosaic two tiles by two. Use it in hand to lay out the design, then set it into a floor from its south-west tile."
	format = "mosaic_2"
	format_weight = 0.5
	canvas_w = 16
	canvas_h = 16
	art_w = 16
	art_h = 16
	tiles = 2

/obj/item/canvas/mosaic/large
	name = "tray of tesserae (3x3)"
	desc = "Cut stone, marble and glass cubes for a mosaic three tiles by three. Use it in hand to lay out the design, then set it into a floor from its south-west tile."
	w_class = ITEM_SIZE_LARGE
	format = "mosaic_3"
	format_weight = 1
	canvas_w = 24
	canvas_h = 24
	art_w = 24
	art_h = 24
	tiles = 3
	value = 5

/obj/item/canvas/mosaic/grand
	name = "crate of tesserae (5x5)"
	desc = "Cut stone, marble and glass cubes for a great mosaic five tiles by five. Use it in hand to lay out the design, then set it into a floor from its south-west tile."
	w_class = ITEM_SIZE_HUGE
	format = "mosaic_5"
	format_weight = 1.5
	canvas_w = 40
	canvas_h = 40
	art_w = 40
	art_h = 40
	tiles = 5
	value = 8

// Carried, it is a tray of cubes; the design shows once laid.
/obj/item/canvas/mosaic/update_icon()
	overlays.Cut()

/obj/item/canvas/mosaic/framed_overlays()
	var/icon/I = small ? mosaic_build_icon(small, tiles) : null
	return I ? list(image(I)) : list()

// The tesserae this mosaicist knows how to cut.
/obj/item/canvas/mosaic/extra_colours(mob/user)
	var/list/out = list()
	var/list/table = mosaic_colour_table()
	for (var/node in table)
		if (node != "stone_masonry" && !(ishuman(user) && research_node_known(user, node)))
			continue
		for (var/name in table[node])
			out |= painting_hex(table[node][name])
	return out

/obj/item/canvas/mosaic/painting_name_text()
	return title ? "\"[title]\"" : "an untitled mosaic"

/obj/item/canvas/mosaic/attack_self(mob/user)
	if (finished)
		painting_show_full(user, src)
		return
	painting_open_editor(user, src)

/obj/item/canvas/mosaic/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag || !finished)
		return
	mosaic_lay(user, src, get_turf(target))

// The tiles a mosaic laid at T covers: T and those east and north of it.
/// Returns the list of turfs a mosaic of the given tiles size covers, starting at T. Empty if it would leave the map.
/proc/mosaic_footprint(turf/T, tiles)
	var/list/out = list()
	if (!T)
		return out
	for (var/dx = 0, dx < tiles, dx++)
		for (var/dy = 0, dy < tiles, dy++)
			var/turf/S = locate(T.x + dx, T.y + dy, T.z)
			if (!S)
				return list()
			out += S
	return out

// Why a mosaic cannot be laid on this tile, or null.
/// Returns the reason a mosaic cannot be laid on T, or null when the tile is fine.
/proc/mosaic_tile_refusal(turf/T, atom/who = null)
	if (!istype(T, /turf/floor) || T.density || istype(T, /turf/floor/beach/water) || painting_is_wall_turf(T))
		return "a mosaic is set into a floor"
	if (mosaic_covers(T, who))
		return "a mosaic already lies there"
	return null

/// Lays the mosaic canvas C held by user onto the floor at T. Returns TRUE when it was placed.
/proc/mosaic_lay(mob/user, obj/item/canvas/mosaic/C, turf/T)
	var/mob/living/holder = user
	if (!istype(holder) || QDELETED(C) || !T || !within_reach(holder, T) || C.loc != holder || !holder.item_is_in_hands(C))
		return FALSE
	var/list/spots = mosaic_footprint(T, C.tiles)
	if (spots.len != C.tiles * C.tiles)
		to_chat(user, SPAN_WARNING("There is no room for it there."))
		return FALSE
	for (var/turf/S in spots)
		var/why = mosaic_tile_refusal(S, user)
		if (why)
			to_chat(user, SPAN_WARNING("It reaches [S == T ? "here" : "a tile to the east or north"]: [why]."))
			return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts setting a mosaic into the floor."), SPAN_NOTICE("You start setting [C.painting_name_text()] into the floor."))
	if (!do_after(user, min(150, 30 * C.tiles), T) || QDELETED(C) || C.loc != user)
		return FALSE
	for (var/turf/S in spots)
		if (mosaic_tile_refusal(S, user))
			return FALSE
	var/obj/structure/mosaic_floor/M = new(T)
	if (!holder.transfer_held_item_to(C, M))
		qdel(M)
		return FALSE
	M.update_icon()
	to_chat(user, SPAN_NOTICE("You set [C.painting_name_text()] into the floor."))
	log_game("[key_name(user)] laid the mosaic [C.painting_name_text()] at ([T.x],[T.y],[T.z]).")
	return TRUE

// The design at MOSAIC_CELL pixels a tessera, with grout and an outer edge.
/// Builds and caches the icon for a mosaic from its colour data small and size in tiles. Returns null if the data is malformed.
/proc/mosaic_build_icon(small, tiles)
	var/key = "mosaic|[tiles]|[small]"
	var/icon/cached = painting_icon_cache[key]
	if (cached)
		return cached
	var/cells = tiles * MOSAIC_PER_TILE
	if (!istext(small) || length(small) != cells * cells * 3)
		return null
	var/size = tiles * 32
	var/icon/I = icon('icons/obj/mosaics.dmi', "mosaic_grout")
	I.Blend("#00000000", ICON_MULTIPLY)
	if (tiles > 1)
		I.Scale(size, size)
	var/i = 1
	for (var/ty = 0, ty < cells, ty++)
		var/top = size - ty * MOSAIC_CELL
		for (var/tx = 0, tx < cells, tx++)
			var/colour = "#[copytext(small, i, i + 1)][copytext(small, i, i + 1)][copytext(small, i + 1, i + 2)][copytext(small, i + 1, i + 2)][copytext(small, i + 2, i + 3)][copytext(small, i + 2, i + 3)]"
			I.DrawBox(colour, tx * MOSAIC_CELL + 1, top - MOSAIC_CELL + 1, tx * MOSAIC_CELL + MOSAIC_CELL, top)
			i += 3
	var/icon/grout = icon('icons/obj/mosaics.dmi', "mosaic_grout")
	for (var/x = 0, x < tiles, x++)
		for (var/y = 0, y < tiles, y++)
			I.Blend(grout, ICON_OVERLAY, x * 32 + 1, y * 32 + 1)
			if (y == tiles - 1)
				I.Blend(icon('icons/obj/mosaics.dmi', "mosaic_edge_north"), ICON_OVERLAY, x * 32 + 1, y * 32 + 1)
			if (y == 0)
				I.Blend(icon('icons/obj/mosaics.dmi', "mosaic_edge_south"), ICON_OVERLAY, x * 32 + 1, y * 32 + 1)
			if (x == tiles - 1)
				I.Blend(icon('icons/obj/mosaics.dmi', "mosaic_edge_east"), ICON_OVERLAY, x * 32 + 1, y * 32 + 1)
			if (x == 0)
				I.Blend(icon('icons/obj/mosaics.dmi', "mosaic_edge_west"), ICON_OVERLAY, x * 32 + 1, y * 32 + 1)
	painting_icon_cache[key] = I
	return I

/////////////////////////////// A laid mosaic ///////////////////////////////

/obj/structure/mosaic_floor
	name = "mosaic"
	desc = "A picture set into the floor in small cubes of stone, marble and glass."
	icon = 'icons/obj/mosaics.dmi'
	icon_state = ""
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.04 // in the floor, under rugs and furniture
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/mosaic_floor/persistence_runtime_var(key)
	return key == "overlays" || ..()

/// Returns the mosaic canvas held in this floor, if any.
/obj/structure/mosaic_floor/proc/held_canvas()
	return locate(/obj/item/canvas/mosaic) in contents

/obj/structure/mosaic_floor/after_load()
	..()
	update_icon()

/obj/structure/mosaic_floor/update_icon()
	overlays.Cut()
	var/obj/item/canvas/mosaic/C = held_canvas()
	if (!C)
		return
	name = C.title ? "\"[C.title]\"" : "mosaic"
	overlays += C.framed_overlays()

/obj/structure/mosaic_floor/examine(mob/user)
	..()
	var/obj/item/canvas/C = held_canvas()
	if (C)
		to_chat(user, "\"[C.title ? html_encode(C.title) : "Untitled"]\"[C.author_name ? ", set by [html_encode(C.author_name)]" : ""].")
		painting_show_full(user, C)

/obj/structure/mosaic_floor/attackby(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_CROWBAR))
		return ..()
	var/obj/item/canvas/C = held_canvas()
	user.visible_message(SPAN_NOTICE("[user] starts lifting \the [src]."), SPAN_NOTICE("You start lifting \the [src] out of the floor."))
	if (!do_after(user, 60, src) || QDELETED(src) || !C || C.loc != src)
		return
	user.put_in_hands(C)
	to_chat(user, SPAN_NOTICE("You lift \the [src] back into its tray."))
	qdel(src)

/obj/structure/mosaic_floor/ex_act(severity)
	if (severity == 1)
		qdel(src)

var/global/mosaics_laid = FALSE // whether this world has had a mosaic floor

/obj/structure/mosaic_floor/New()
	mosaics_laid = TRUE
	..()

/obj/structure/mosaic_floor/Destroy()
	for (var/obj/item/canvas/C in contents)
		C.forceMove(get_turf(src))
	return ..()

// Whether a laid mosaic covers T (from its own tile, up to four tiles away).
/// Returns TRUE when a laid mosaic already covers turf T, on the storey of who, or on any storey without who.
/proc/mosaic_covers(turf/T, atom/who = null)
	if (!T)
		return FALSE
	if (!mosaics_laid)
		return FALSE // the search below goes over 25 tiles
	for (var/dx = 0, dx < 5, dx++)
		for (var/dy = 0, dy < 5, dy++)
			var/turf/from = locate(T.x - dx, T.y - dy, T.z)
			if (!from)
				continue
			for (var/obj/structure/mosaic_floor/M in (who ? storey_contents(from, who) : from))
				var/obj/item/canvas/mosaic/C = M.held_canvas()
				if (C && dx < C.tiles && dy < C.tiles)
					return TRUE
	return FALSE

#undef MOSAIC_MORTAR
#undef MOSAIC_CELL
#undef MOSAIC_PER_TILE
