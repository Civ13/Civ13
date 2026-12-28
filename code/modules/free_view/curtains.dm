// Curtains in the 2.5D view.
//
// A curtain on the tile of a window, or on the panes of a door, hangs on the room side of that wall. From the other side
// only what the panes show of it is drawn. When the wall is cut low for the viewer the curtain goes with the window, while
// a door still stands there and keeps its own. A curtain in the open stays an upright face through the middle of its tile,
// in line with the walls beside it.
// The pictures are 32 x 64, with the floor in their lowest row (tests/sprites/create_curtains.py).

#define CURTAIN_ON_WALL 16.5 // pixels from the tile's middle to a curtain on a wall
#define CURTAIN_ON_DOOR 1 // and to one on a door that stands alone, its wall cut low

/// Returns how curtain C hangs: list(the way its room lies, the kind of panes it covers, how far out it hangs), FALSE when it isn't drawn, or null when it hangs in the open.
/datum/free_view/civ13/proc/curtain_hangs(obj/structure/curtain/C)
	if (!fv_has_reader() || abs(C.pixel_x) >= 16 || abs(C.pixel_y) >= 16) // the map drew it over to the next tile
		return null
	var/turf/T = map_turn_atom_turf(C)
	var/obj/structure/over = curtain_opening(T, C.storey_fitting)
	if (!over)
		return null
	var/s = max(0, fv_storey_of(C))
	var/out = CURTAIN_ON_WALL
	if (istype(over, /obj/structure/simple_door))
		if (!fv_door_looks_shut(over))
			return FALSE
		if (!door_in_wall(over))
			if (s > round(tilt_cut(T)))
				return FALSE
			out = CURTAIN_ON_DOOR
	else if (!walled(T, s))
		return null
	else if (tilt_cut(T) <= s)
		return FALSE
	var/way = door_way(over)
	var/back = turn(way, 180)
	var/inside = fv_is_inside_area(free_view_atom_area(get_step(T, way)))
	if (inside == fv_is_inside_area(free_view_atom_area(get_step(T, back))) ? C.dir == back : !inside)
		way = back
	return list(way, over.pane_kind(), out)

/// Returns the way a curtain in the open faces: along the curtains beside it, or else along the walls.
/datum/free_view/civ13/proc/curtain_way(obj/structure/curtain/C)
	var/across = fv_solid_joined(C, EAST, TILT_SHAPE_FACE) || fv_solid_joined(C, WEST, TILT_SHAPE_FACE)
	var/along = fv_solid_joined(C, NORTH, TILT_SHAPE_FACE) || fv_solid_joined(C, SOUTH, TILT_SHAPE_FACE)
	return across == along ? door_way(C) : along ? EAST : SOUTH

/// Returns what the pieces of curtain C depend on besides its own look and place.
/datum/free_view/civ13/proc/curtain_key(obj/structure/curtain/C)
	var/list/hangs = curtain_hangs(C)
	return hangs ? ",[hangs[1]],[hangs[2]],[hangs[3]]" : isnull(hangs) ? ",[curtain_way(C)]" : ",gone"

/// Returns the pieces that curtain C is drawn in.
/datum/free_view/civ13/proc/curtain_pieces(obj/structure/curtain/C, seen)
	. = list()
	var/storey = fv_storey_of(C)
	var/lift = storey * TILT_STOREY
	var/list/hangs = curtain_hangs(C)
	if (isnull(hangs))
		var/way = curtain_way(C)
		var/turned = seen & way ? 1 : -1
		var/list/art = tilt_art(C.icon, C.icon_state, SOUTH)
		var/list/place = way == SOUTH ? upright_place(0, 0, turned, 0) : upright_place(0, 0, 0, turned)
		return list(solid_piece(C, C, null, null, place, lift - (art ? art[3] - 1 : 0), 32, storey, 0, 0, TRUE))
	if (!hangs)
		return list(blank_piece(C))
	var/turf/T = map_turn_atom_turf(C)
	var/out = hangs[3]
	var/state = C.is_drawn() ? "closed" : "open"
	for (var/side in list(hangs[1], turn(hangs[1], 180)))
		if (!(seen & side))
			continue
		var/in_room = side == hangs[1]
		var/kind = in_room && hangs[2] == "broken" ? "window" : hangs[2]
		var/fx = side == EAST ? 1 : side == WEST ? -1 : 0
		var/fy = side == NORTH ? 1 : side == SOUTH ? -1 : 0
		var/list/piece = solid_piece(C, 'icons/effects/tilt_curtains.dmi', "[kind]_[state][in_room ? "" : "_glass"]", null, upright_place(fx * out, fy * out, -fy, fx), lift + 16, 32, storey, 0.02, out == CURTAIN_ON_WALL ? 0.45 : 0.02, !length(.))
		var/image/free_view_picture/I = piece[1]
		I.icon_dy = 16
		I.pixel_z = -16
		I.pixel_x = -C.pixel_x
		I.pixel_y = -C.pixel_y
		I.plain_pos = FALSE
		if (!in_room)
			I.mouse_opacity = 0 // it is behind the glass, which can be clicked
		if (out == CURTAIN_ON_WALL) // it gets the light of the side it is seen from, as its wall does
			var/turf/lit_by = get_step(T, side) || T
			piece[8] = lit_by
			piece[9] = tile_light(lit_by)
			I.color = tilt_lit(C.color || "#ffffff", piece[9])
		. += list(piece)
	if (!length(.)) // seen exactly from its edge
		. += list(blank_piece(C))

/datum/free_view/civ13/solid_pieces(atom/A, shape, seen)
	return istype(A, /obj/structure/curtain) ? curtain_pieces(A, seen) : ..()

/// Draws the curtains among things anew where the wall or the door they hang on changed.
/datum/free_view/civ13/proc/look_curtains(list/things, list/angles, each)
	var/list/fresh = list()
	var/list/gone = list()
	var/list/sets = null
	var/seen = 0
	for (var/obj/structure/curtain/C in things)
		if (!solids[C] || QDELETED(C) || !C.loc)
			continue
		if (!sets)
			sets = raised_sets_for(angles)
			seen = sides_seen()
		solid_look(C, TILT_SHAPE_FACE, seen, solids, angles, each, sets, fresh, gone, FALSE)
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh

/datum/free_view/civ13/look_doors(list/angles, each)
	..()
	look_curtains(solids, angles, each)

/datum/free_view/civ13/door_show(atom/A)
	..()
	var/turf/T = map_turn_atom_turf(A)
	if (T && solids[A] && owner && centre && raised_for == order_key())
		var/list/angles = leg_angles()
		look_curtains(T.contents, angles, leg_each(angles))

#undef CURTAIN_ON_WALL
#undef CURTAIN_ON_DOOR
