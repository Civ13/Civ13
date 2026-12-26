// What the walls and roofs of a tilted screen are built of (tilt.dm).
//
// A raised wall is one face in the wall's colour. The picture of its material lies over it and is multiplied with it, so the
// light on the face stays as it is. The pictures (icons/effects/tilt_walls.dmi, tests/sprites/create_wall_sides.py) are one storey
// high; of a lower face only the part that is left shows. There is one look a material and height, so a face that hasn't changed
// is not sent again (raised_keep()).

#define WALL_PICTURE 64 // pixels a picture is high

/// Returns the picture of what this is built of, as a state of tilt_walls.dmi, or null for one plain colour.
/atom/proc/tilt_texture()
	return null

/turf/wall/tilt_texture()
	return "render"

/turf/wall/brick/tilt_texture()
	return "brick"

/turf/wall/concrete_blocks/tilt_texture()
	return "blocks"

/turf/wall/old_stone/tilt_texture()
	return "stone"

/turf/wall/stone/tilt_texture()
	return "stone"

/turf/wall/stone/marble/tilt_texture()
	return "tiles"

/turf/wall/stone/stonebrick/tilt_texture()
	return "stone"

/turf/wall/sandstone/tilt_texture()
	return "stone"

/turf/wall/fortress/tilt_texture()
	return "stone"

/turf/wall/wood/tilt_texture()
	return "planks"

/turf/wall/abashiri/tilt_texture()
	return "siding"

/turf/wall/tiles/tilt_texture()
	return "tiles"

/turf/wall/backrooms/tilt_texture()
	return null

/turf/wall/rockwall/tilt_texture()
	return null

/turf/wall/void/tilt_texture()
	return null

/turf/wall/indestructable/tilt_texture()
	return null

/turf/wall/habitat_shell/tilt_texture()
	return "plates"

/turf/wall/sub_bulkhead/tilt_texture()
	return "plates"

/turf/wall/sub_hull/tilt_texture()
	return "plates"

/obj/covers/brick_wall/tilt_texture()
	return "brick"

/obj/covers/stone_wall/tilt_texture()
	return "stone"

/obj/covers/sandstone_wall/tilt_texture()
	return "stone"

/obj/covers/sandstone_smooth_wall/tilt_texture()
	return "render"

/obj/covers/marble_wall/tilt_texture()
	return "tiles"

/obj/covers/tiled_wall/tilt_texture()
	return "tiles"

/obj/covers/dirt_wall/blocks/tilt_texture()
	return "blocks"

/obj/covers/snow_wall/blocks/tilt_texture()
	return "blocks"

/obj/covers/sovietwall/tilt_texture()
	return "blocks"

/obj/covers/cement_wall/tilt_texture()
	return "render"

/obj/covers/adobe_wall/tilt_texture()
	return "render"

/obj/covers/clay_wall/tilt_texture()
	return "render"

/obj/covers/cob_wall/tilt_texture()
	return "render"

/obj/covers/wood_wall/tilt_texture()
	return "planks"

/obj/covers/wood_wall/log/tilt_texture()
	return "logs"

/obj/covers/wood_wall/log_build/tilt_texture()
	return "logs"

/obj/covers/wood_wall/bamboo/tilt_texture()
	return "upright"

/obj/covers/wood_wall/shoji/tilt_texture()
	return null

/obj/covers/wood_wall/particle_board/tilt_texture()
	return "render"

/obj/roof/wood/tilt_texture()
	return "shingles"

/obj/roof/clay/tilt_texture()
	return "shingles"

// A wall on an upper storey only knows its icon, which is the plain wood or stone one.
/obj/structure/loft/wall/built/tilt_texture()
	return "planks"

/obj/structure/loft/wall/built/stone/tilt_texture()
	return "stone"

/// Returns list(material, colour, material inside, colour inside, colour of the roof) for the building on tile x, y, or null to go by its walls.
/datum/ground_source/proc/wall_style(x, y)
	return null

/// Returns what the walls and roof on T look like when the ground they came with says so (wall_style()), or null.
/proc/tilt_wall_style(turf/T, atom/wall)
	return streamed_ground?.source && istype(wall, /turf/wall) ? streamed_ground.source.wall_style(T.x, T.y) : null

var/global/list/tilt_wall_cuts = null // lazy: state and rows = that part of the picture

/// Returns rows first to last of a picture of tilt_walls.dmi, counted from the ground.
/proc/tilt_wall_cut(state, first, last)
	LAZYINITLIST(tilt_wall_cuts)
	var/key = "[state][first]-[last]"
	. = tilt_wall_cuts[key]
	if (.)
		return
	var/icon/I = icon('icons/effects/tilt_walls.dmi', state)
	I.Crop(1, first, 32, last)
	tilt_wall_cuts[key] = I
	return I

var/global/list/tilt_wall_overlays = null // lazy: "state first-last" = shared mutable_appearance for tilt_wall_cover()
var/global/list/tilt_wall_direct_overlays = null // lazy: "state first-last" = shared BLEND_DEFAULT mutable_appearance inheriting parent I.color

/// Puts rows first to last of picture state on M, laid over a face of 32 by 32 pixels: in pieces of one tile each, since the client turns and stretches every picture round its own middle, which for a taller one is not that of the face.
/proc/tilt_wall_fit(mutable_appearance/M, state, first, last)
	var/share = 32 / (last - first + 1) // pixels of the face a row takes
	var/list/parts = list()
	for (var/low = first, low <= last, low += 32)
		var/icon/cut = tilt_wall_cut(state, low, min(low + 31, last))
		if (last < low + 31)
			cut = icon(cut)
			cut.Crop(1, 1, 32, 32) // nothing over the last row
		var/mutable_appearance/part = new
		part.icon = cut
		part.appearance_flags = M.appearance_flags
		part.blend_mode = M.blend_mode
		part.plane = FLOAT_PLANE
		part.layer = FLOAT_LAYER
		var/matrix/fit = matrix()
		fit.Scale(1, share)
		fit.Translate(0, 16 * share - 16 + (low - first) * share)
		part.transform = fit
		parts += part
	M.overlays = parts

/// Returns the cached material overlay for a raised face from up to up + tall, or flat when tall is 0.
/proc/tilt_wall_overlay(state, up, tall)
	var/first = 1
	var/last = 32
	if (tall)
		first = clamp(round(up) % WALL_PICTURE + 1, 1, WALL_PICTURE)
		last = clamp(first + round(tall) - 1, first, WALL_PICTURE)
	LAZYINITLIST(tilt_wall_overlays)
	var/key = "[state][first]-[last]"
	var/mutable_appearance/M = tilt_wall_overlays[key]
	if (!M)
		M = new
		M.appearance_flags = RESET_COLOR
		M.blend_mode = BLEND_MULTIPLY // on the light, which is the piece itself
		M.plane = FLOAT_PLANE
		M.layer = FLOAT_LAYER
		tilt_wall_fit(M, state, first, last)
		tilt_wall_overlays[key] = M
	return M

/// Returns a cached single-pass BLEND_DEFAULT wall material overlay that inherits the parent image's uniform tint color directly (no tilt_face, no BLEND_MULTIPLY).
/proc/tilt_wall_direct_overlay(state, up, tall)
	var/first = 1
	var/last = 32
	if (tall)
		first = clamp(round(up) % WALL_PICTURE + 1, 1, WALL_PICTURE)
		last = clamp(first + round(tall) - 1, first, WALL_PICTURE)
	LAZYINITLIST(tilt_wall_direct_overlays)
	var/key = "[state][first]-[last]"
	var/mutable_appearance/M = tilt_wall_direct_overlays[key]
	if (!M)
		M = new
		M.appearance_flags = 0
		M.blend_mode = BLEND_DEFAULT
		M.plane = FLOAT_PLANE
		M.layer = FLOAT_LAYER
		tilt_wall_fit(M, state, first, last)
		tilt_wall_direct_overlays[key] = M
	return M

/// Lays a material on a raised face from up to up + tall, or on something flat when tall is 0.
/proc/tilt_wall_cover(image/I, state, up, tall)
	tilt_cover(I, tilt_wall_overlay(state, up, tall))

// The face of a covered piece is the first of its overlays, and the piece itself has neither picture nor colour. So the light on
// it is not part of every step that the piece moves in (run_shown()), and is no part of what the client does to it while it moves:
// a colour that changes on the way would only be seen at the end of it.

/image/free_view_picture
	var/faced = FALSE // whether its face is the first of its overlays
	var/list/tex_info = null // list(texture_state, wall_up, tall) for textured walls/roofs that toggle 1-pass uniform <-> 2-pass gradient
	var/list/floor_info = null // list(floor_icon, paint_colour) for lit upper floors that toggle 1-pass uniform <-> 2-pass gradient
	var/tilt_key = null // cached "[side],[up],[tall]" or solid place key for draw_raised_fast()
	var/plain_pos = FALSE // TRUE when pixel_x/y/w/z and icon_dx/dy are all zero

/// Lays M, which is multiplied with it, on the face of raised piece I.
/proc/tilt_cover(image/free_view_picture/I, mutable_appearance/M)
	if (!I.faced)
		var/face = tilt_face(I.color)
		I.faced = TRUE
		I.icon = null
		I.icon_state = ""
		I.color = null
		I.overlays += face
	I.overlays += M

/// Returns the face of a covered piece in a colour.
/proc/tilt_face(colour)
	var/mutable_appearance/M = new
	M.icon = 'icons/effects/tilt_ground.dmi'
	M.icon_state = "light"
	M.color = colour
	M.appearance_flags = RESET_COLOR
	M.plane = FLOAT_PLANE
	M.layer = FLOAT_LAYER
	return M

/// Returns what lies on the face of piece I.
/proc/tilt_laid(image/free_view_picture/I)
	var/list/laid = I.overlays.Copy()
	if (istype(I) && I.faced)
		laid.Cut(1, 2)
	return laid

/// Returns the colour of the face of piece I.
/proc/tilt_shade_of(image/free_view_picture/I)
	if (!istype(I) || !I.faced)
		return I.color
	var/mutable_appearance/M = I.overlays[1]
	return M.color

/// Returns a flat "#rrggbb" midpoint string when 20-float shade matrix colour is uniform (within ~3/255 across corners, <=1.5/255 max midpoint error), or null when it has a visible gradient.
/proc/tilt_uniform_rgb(list/colour)
	if (!islist(colour) || colour.len < 19)
		return null
	if (abs(colour[1]) >= 0.012 || abs(colour[2]) >= 0.012 || abs(colour[3]) >= 0.012 || abs(colour[5]) >= 0.012 || abs(colour[6]) >= 0.012 || abs(colour[7]) >= 0.012 || abs(colour[9]) >= 0.012 || abs(colour[10]) >= 0.012 || abs(colour[11]) >= 0.012)
		return null
	var/r = colour[17] + 0.5 * colour[1] + 0.5 * colour[5] + 0.25 * colour[9]
	var/g = colour[18] + 0.5 * colour[2] + 0.5 * colour[6] + 0.25 * colour[10]
	var/b = colour[19] + 0.5 * colour[3] + 0.5 * colour[7] + 0.25 * colour[11]
	return rgb(round(clamp(r, 0, 1) * 255), round(clamp(g, 0, 1) * 255), round(clamp(b, 0, 1) * 255))

/// Gives the face of piece I a colour.
/proc/tilt_shade(image/free_view_picture/I, colour)
	if (istype(I) && I.floor_info)
		var/flat_f = istext(colour) ? colour : tilt_uniform_rgb(colour)
		if (flat_f)
			var/lit_f = tilt_lit(I.floor_info[2], flat_f)
			if (I.faced)
				I.faced = FALSE
				I.overlays = null
				I.icon = I.floor_info[1]
				I.icon_state = ""
			if (I.color != lit_f)
				I.color = lit_f
			return
		if (!I.faced)
			I.faced = TRUE
			I.icon = null
			I.icon_state = ""
			I.color = null
			var/mutable_appearance/FM = new
			FM.icon = I.floor_info[1]
			FM.color = I.floor_info[2]
			FM.appearance_flags = RESET_COLOR
			FM.blend_mode = BLEND_MULTIPLY
			FM.plane = FLOAT_PLANE
			FM.layer = FLOAT_LAYER
			I.overlays = list(tilt_face(colour), FM)
		else
			I.overlays = list(tilt_face(colour)) + tilt_laid(I)
		return
	if (istype(I) && I.tex_info)
		var/flat_t = istext(colour) ? colour : tilt_uniform_rgb(colour)
		var/is_roof = !I.tex_info[3]
		if (flat_t)
			if (is_roof)
				if (I.faced)
					I.faced = FALSE
					I.overlays = null
					I.icon = tilt_wall_cut(I.tex_info[1], 1, 32)
					I.icon_state = ""
				if (I.color != flat_t)
					I.color = flat_t
				return
			if (I.faced)
				var/list/ov = list(tilt_wall_direct_overlay(I.tex_info[1], I.tex_info[2], I.tex_info[3]))
				if (I.overlays.len >= 3)
					ov += I.overlays[3]
				I.faced = FALSE
				I.icon = null
				I.icon_state = ""
				I.overlays = ov
			if (I.color != flat_t)
				I.color = flat_t
			return
		if (!I.faced)
			var/list/ov = list(tilt_face(colour), tilt_wall_overlay(I.tex_info[1], I.tex_info[2], I.tex_info[3]))
			if (!is_roof && I.overlays.len >= 2)
				ov += I.overlays[2]
			I.faced = TRUE
			I.icon = null
			I.icon_state = ""
			I.color = null
			I.overlays = ov
		else
			I.overlays = list(tilt_face(colour)) + tilt_laid(I)
		return
	if (istype(I) && I.faced)
		I.overlays = list(tilt_face(colour)) + tilt_laid(I)
	else if (istext(colour))
		if (I.icon != 'icons/effects/effects.dmi' || I.icon_state != "white")
			I.icon = 'icons/effects/effects.dmi'
			I.icon_state = "white"
		I.color = colour
	else
		var/flat = tilt_uniform_rgb(colour)
		if (flat)
			if (I.icon != 'icons/effects/effects.dmi' || I.icon_state != "white")
				I.icon = 'icons/effects/effects.dmi'
				I.icon_state = "white"
			I.color = flat
		else
			if (I.icon != 'icons/effects/tilt_ground.dmi' || I.icon_state != "light")
				I.icon = 'icons/effects/tilt_ground.dmi'
				I.icon_state = "light"
			I.color = colour

/// Returns the wall that windows in a row on storey s are in, for one between two others.
/datum/free_view/proc/wall_along(turf/T, s)
	. = reader.wall_beside(T, s)
	if (.)
		return
	for (var/way in cardinal)
		var/turf/N = T
		for (var/n in 1 to 5)
			N = get_step(N, way)
			var/list/parts = N && site_parts(N)
			if (!parts || !parts[2]["[s]"])
				break
			. = reader.wall_beside(N, s)
			if (.)
				return

#undef WALL_PICTURE
