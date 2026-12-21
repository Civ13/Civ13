// Stained glass (home decoration plan, phase 4, C5; Val 2026-11-16). A glass
// cartoon is designed in the painting editor, one pixel to a pane of coloured
// glass in a five by five leaded window, then set into an empty window frame.
// By day a stained window between the open air and a room glows into the room
// in its colours. It counts as art for a home, and toward the land's picture
// cap like every finished picture. Art by Fable (icons/obj/stained_glass.dmi:
// stained_frame, stained_lead, stained_shine, glass_cartoon;
// tests/sprites/create_stained_glass.py).

#define STAINED_CELLS 5
#define STAINED_FIT_TIME 50
#define STAINED_GLOW_RANGE 3

var/global/list/stained_glass_windows // lazy; laid stained windows, for the time of day

// colour name -> hex
/// Returns the table of named stained glass colours and their hex values.
/proc/stained_glass_colour_table()
	var/static/list/colours
	if (!colours)
		colours = list("clear glass" = "#d9e6e4", "cobalt glass" = "#2f56b0", "sky glass" = "#6f9fd8",
			"turquoise glass" = "#3d9a7a", "green glass" = "#3f7a3a", "gold glass" = "#d6a832",
			"amber glass" = "#c27a2a", "ruby glass" = "#b52b3a", "rose glass" = "#d77a8e",
			"purple glass" = "#5e3a8c", "smoke glass" = "#4a4a52")
	return colours

/obj/item/canvas/stained_glass
	name = "glass cartoon"
	desc = "A paper design with the coloured glass cut to it. Use it in hand to lay out the window, then set it into an empty window frame."
	icon = 'icons/obj/stained_glass.dmi'
	icon_state = "glass_cartoon"
	w_class = ITEM_SIZE_NORMAL
	format = "stained_glass"
	format_weight = 0.25
	needs_easel = FALSE
	uses_pigments = FALSE
	base_colour = "#d9e6e4"
	canvas_w = STAINED_CELLS
	canvas_h = STAINED_CELLS
	art_w = STAINED_CELLS
	art_h = STAINED_CELLS
	value = 4

// Carried, it is a rolled design; the glass shows once set.
/obj/item/canvas/stained_glass/update_icon()
	overlays.Cut()

/obj/item/canvas/stained_glass/extra_colours(mob/user)
	var/list/out = list()
	var/list/table = stained_glass_colour_table()
	for (var/name in table)
		out |= painting_hex(table[name])
	return out

/obj/item/canvas/stained_glass/painting_name_text()
	return title ? "\"[title]\"" : "an untitled stained glass window"

/obj/item/canvas/stained_glass/attack_self(mob/user)
	if (finished)
		painting_show_full(user, src)
		return
	painting_open_editor(user, src)

// "#rgb" shrunk copy -> list of 25 "#rrggbb", top row first.
/// Parses a stained glass design string small into a list of cell colours, or null if it is malformed.
/proc/stained_glass_cells(small)
	if (!istext(small) || length(small) != STAINED_CELLS * STAINED_CELLS * 3)
		return null
	var/list/out = list()
	for (var/i = 1, i <= length(small), i += 3)
		var/r = copytext(small, i, i + 1)
		var/g = copytext(small, i + 1, i + 2)
		var/b = copytext(small, i + 2, i + 3)
		out += "#[r][r][g][g][b][b]"
	return out

// The window drawn with its design: frame, coloured cells, lead and shine.
/// Builds, and caches, the icon for a stained glass design string.
/proc/stained_glass_build_icon(small)
	var/key = "stained|[small]"
	var/icon/cached = painting_icon_cache[key]
	if (cached)
		return cached
	var/list/cells = stained_glass_cells(small)
	if (!cells)
		return null
	var/icon/I = icon('icons/obj/stained_glass.dmi', "stained_frame")
	var/i = 1
	for (var/row = 0, row < STAINED_CELLS, row++)
		for (var/col = 0, col < STAINED_CELLS, col++)
			// Image cell (4+5c..7+5c, 3+5r..6+5r) from the top left, in BYOND's 1-based, y-up pixels.
			I.DrawBox(cells[i], 5 + 5 * col, 26 - 5 * row, 8 + 5 * col, 29 - 5 * row)
			i++
	I.Blend(icon('icons/obj/stained_glass.dmi', "stained_lead"), ICON_OVERLAY)
	I.Blend(icon('icons/obj/stained_glass.dmi', "stained_shine"), ICON_OVERLAY)
	painting_icon_cache[key] = I
	return I

// The mean colour of the glass, for the light it casts.
/// Returns the colour a stained glass design glows with in daylight, or null if the design is invalid.
/proc/stained_glass_glow_colour(small)
	var/list/cells = stained_glass_cells(small)
	if (!cells)
		return null
	var/r = 0
	var/g = 0
	var/b = 0
	for (var/hex in cells)
		var/list/rgb = rgb2num(hex)
		r += rgb[1]
		g += rgb[2]
		b += rgb[3]
	return rgb(round(r / cells.len), round(g / cells.len), round(b / cells.len))

// Called first by window_frame/attackby (window.dm).
/// Fits the finished stained glass canvas C into window frame F for user. Returns TRUE when handled.
/proc/stained_glass_fit(obj/item/canvas/stained_glass/C, obj/structure/window_frame/F, mob/user)
	if (!C.finished)
		to_chat(user, SPAN_WARNING("Lay out the design first: use \the [C] in hand."))
		return TRUE
	if (storey_locate(/obj/structure/window, get_turf(F), F))
		to_chat(user, SPAN_WARNING("The frame already holds glass."))
		return TRUE
	if (storey_locate(/obj/structure/simple_door/key_door/anyone/casement, get_turf(F), F))
		to_chat(user, SPAN_WARNING("The frame already holds a casement. Take it down first."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts leading a stained glass window into the frame."), SPAN_NOTICE("You start setting [C.painting_name_text()] into the frame."))
	if (!do_after(user, STAINED_FIT_TIME, F) || QDELETED(C) || QDELETED(F) || QDELETED(user) || C.loc != user)
		return TRUE
	var/turf/T = get_turf(F)
	if ((storey_locate(/obj/structure/window, T, F)) || (storey_locate(/obj/structure/simple_door/key_door/anyone/casement, T, F)))
		to_chat(user, SPAN_WARNING("The frame is no longer empty. You keep the design."))
		return TRUE
	var/mob/living/glazier = user
	if (!istype(glazier) || !glazier.canUnEquip(C))
		return TRUE
	var/obj/structure/window/classic/stained/W = new(T)
	if (!glazier.transfer_held_item_to(C, W))
		qdel(W)
		return TRUE
	W.frame_type = F.type
	W.dir = F.dir
	W.update_icon()
	W.daylight_glow()
	qdel(F)
	to_chat(user, SPAN_NOTICE("You set [C.painting_name_text()] into the frame."))
	log_game("[key_name(user)] set the stained glass window [C.painting_name_text()] at ([T.x],[T.y],[T.z]).")
	return TRUE

// Every stained window rechecks its light when the time of day changes (lighting_system.dm).
/// Updates the daylight glow on every stained glass window.
/proc/stained_glass_daylight_step()
	for (var/obj/structure/window/classic/stained/W in stained_glass_windows)
		W.daylight_glow()

/////////////////////////////// A set window ///////////////////////////////

/obj/structure/window/classic/stained
	name = "stained glass window"
	desc = "A window of coloured glass held in lead."
	icon = 'icons/obj/stained_glass.dmi'
	icon_state = "stained_frame"
	basestate = "stained_frame"
	flammable = FALSE
	maxhealth = 30.0
	var/frame_type = /obj/structure/window_frame

/obj/structure/window/classic/stained/New()
	..()
	LAZYADD(stained_glass_windows, src)

/obj/structure/window/classic/stained/after_load()
	..()
	update_icon()
	daylight_glow()

/obj/structure/window/classic/stained/persistence_runtime_var(key)
	return key == "overlays" || ..()

/// Returns the stained glass canvas held in this window, if any.
/obj/structure/window/classic/stained/proc/held_canvas()
	return locate(/obj/item/canvas/stained_glass) in contents

/obj/structure/window/classic/stained/update_icon()
	var/obj/item/canvas/stained_glass/C = held_canvas()
	overlays.Cut()
	var/icon/I = C ? stained_glass_build_icon(C.small) : null
	if (I)
		overlays += image(I)
	else
		overlays += image(icon, "stained_lead")
	name = C && C.title ? "\"[C.title]\" (stained glass)" : initial(name)

// Lit from behind: daylight on one side, a roofed room on the other.
/// Returns TRUE when daylight is shining on the window from outside toward an indoor side.
/obj/structure/window/classic/stained/proc/lit_from_behind()
	if (time_of_day2luminosity[time_of_day] < time_of_day2luminosity["Early Morning"])
		return FALSE
	var/outside = FALSE
	var/inside = FALSE
	for (var/d in cardinal)
		var/turf/T = get_step(src, d)
		if (!T || T.density)
			continue
		var/area/A = get_area(T)
		if (!A)
			continue
		if (A.location == AREA_OUTSIDE)
			outside = TRUE
		else
			inside = TRUE
	return outside && inside

/// Updates the window's coloured light, which glows only when it holds a canvas and is lit from behind.
/obj/structure/window/classic/stained/proc/daylight_glow()
	var/obj/item/canvas/stained_glass/C = held_canvas()
	var/colour = C ? stained_glass_glow_colour(C.small) : null
	if (colour && lit_from_behind())
		set_light(STAINED_GLOW_RANGE, 1, colour)
	else
		set_light(0)

/obj/structure/window/classic/stained/examine(mob/user)
	..()
	var/obj/item/canvas/C = held_canvas()
	if (C)
		to_chat(user, "\"[C.title ? html_encode(C.title) : "Untitled"]\"[C.author_name ? ", leaded by [html_encode(C.author_name)]" : ""].")
		if (lit_from_behind())
			to_chat(user, SPAN_NOTICE("Daylight behind it throws its colours into the room."))

// Broken, the glass is lost and the bare frame is left.
/obj/structure/window/classic/stained/shatter(var/display_message = TRUE)
	playsound(get_turf(src), "shatter", 70, TRUE)
	if (display_message)
		visible_message(SPAN_WARNING("[src] shatters!"))
		new /obj/item/weapon/material/shard/glass(loc)
	var/obj/item/canvas/C = held_canvas()
	if (C)
		qdel(C)
	var/path = ispath(frame_type, /obj/structure/window_frame) ? frame_type : /obj/structure/window_frame
	new path(loc)
	qdel(src)

/obj/structure/window/classic/stained/Destroy()
	LAZYREMOVE(stained_glass_windows, src)
	set_light(0)
	for (var/obj/item/canvas/C in contents)
		C.forceMove(get_turf(src))
	return ..()

// A stained window counts as art (mood_living.dm).
/// Returns TRUE when S is a stained glass window holding a canvas.
/proc/stained_glass_is_art(obj/S)
	var/obj/structure/window/classic/stained/W = S
	return istype(W) && !isnull(W.held_canvas())

#undef STAINED_CELLS
#undef STAINED_FIT_TIME
#undef STAINED_GLOW_RANGE
