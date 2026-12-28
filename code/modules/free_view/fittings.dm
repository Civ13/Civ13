// Railings and nailed boards in the 2.5D view.
//
// A built railing is drawn on the map with its end posts as overlays that keep to the way it faces. In the 2.5D view it is
// always seen from its front or its back, so its picture is put together anew: the body, with a post at each end that has one.
// Boards over a window or a door lie flat on both sides of the wall it is in, and on the door itself where that stands alone.

#define BOARDS_ON_WALL 16.7 // pixels from the tile's middle to boards on a wall: over a curtain there
#define BOARDS_ON_DOOR 1.2 // and to those on a door that stands with no wall beside it
#define BOARDS_WINDOW_UP 14 // how high over the floor their picture starts at a window,
#define BOARDS_DOOR_UP 5 // and at a door

var/global/list/tilt_railing_pictures = null // lazy: icon, style and ends = the railing's picture from its front

/// Returns the picture of railing R from its front, or from its back when behind is TRUE: its body and the posts at its ends.
/proc/tilt_railing_picture(obj/structure/railing/built/R, behind)
	// From its front the post "a" is on the right, whichever way it faces, and from its back on the left. The picture of one
	// that faces south has "a" on the right.
	var/list/ends = list()
	for (var/end in list("a", "b"))
		if (end in R.railing_posts)
			ends += behind ? (end == "a" ? "b" : "a") : end
	var/key = "\ref[R.icon]|[R.icon_state]|[("a" in ends) ? "a" : ""][("b" in ends) ? "b" : ""]"
	LAZYINITLIST(tilt_railing_pictures)
	. = tilt_railing_pictures[key]
	if (.)
		return
	var/icon/I = icon(R.icon, R.icon_state, SOUTH, 1)
	for (var/end in ends)
		I.Blend(icon(R.icon, "[R.railing_style]_post_[end]", SOUTH, 1), ICON_OVERLAY)
	tilt_railing_pictures[key] = I
	return I

/// Returns the piece that built railing R is drawn in: upright on the side of its tile that it runs along.
/datum/free_view/civ13/proc/railing_pieces(obj/structure/railing/built/R, seen)
	var/storey = fv_storey_of(R)
	var/way = R.dir & (R.dir - 1) ? R.dir & (NORTH | SOUTH) : R.dir
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/front = !!(seen & way)
	var/turned = front ? 1 : -1
	var/icon/I = tilt_railing_picture(R, !front)
	var/list/art = tilt_art(I, "", SOUTH)
	var/lift = storey * TILT_STOREY + fv_on_climb(R) - (art ? art[3] - 1 : 0)
	return list(solid_piece(R, I, "", null, upright_place(fx * 15, fy * 15, -fy * turned, fx * turned), lift, 32, storey, 0, front ? 0.45 : -0.45, TRUE))

/// Returns how boards B lie: list(the ways they are seen from, how far out, how high up), FALSE when they aren't drawn, or null when they cover nothing in a wall.
/datum/free_view/civ13/proc/boards_lie(obj/structure/boards/B)
	var/turf/T = map_turn_atom_turf(B)
	if (!fv_has_reader() || !T)
		return null
	var/s = max(0, fv_storey_of(B))
	for (var/obj/structure/simple_door/D in storey_contents_at(T, fv_storey_of(B)))
		if (s > round(tilt_cut(T)))
			return FALSE
		var/way = door_way(D)
		return list(way, door_in_wall(D) || door_framed(D, way) ? BOARDS_ON_WALL : BOARDS_ON_DOOR, BOARDS_DOOR_UP)
	if (!walled(T, s))
		return null
	if (tilt_cut(T) <= s)
		return FALSE // gone with the glass
	return list(door_way(B), BOARDS_ON_WALL, BOARDS_WINDOW_UP)

/// Returns what the pieces of boards B depend on besides their own look and place.
/datum/free_view/civ13/proc/boards_key(obj/structure/boards/B)
	var/list/lie = boards_lie(B)
	return lie ? ",[lie[1]],[lie[2]],[lie[3]]" : isnull(lie) ? "" : ",gone"

/// Returns the pieces that boards B are drawn in, or null when they lie on nothing.
/datum/free_view/civ13/proc/boards_pieces(obj/structure/boards/B, seen)
	var/list/lie = boards_lie(B)
	if (isnull(lie))
		return null
	. = list()
	if (!lie)
		return list(blank_piece(B))
	var/storey = fv_storey_of(B)
	var/turf/T = map_turn_atom_turf(B)
	for (var/side in list(lie[1], turn(lie[1], 180)))
		if (!(seen & side))
			continue
		var/fx = side == EAST ? 1 : side == WEST ? -1 : 0
		var/fy = side == NORTH ? 1 : side == SOUTH ? -1 : 0
		var/list/piece = solid_piece(B, B.icon, B.icon_state, null, upright_place(fx * lie[2], fy * lie[2], -fy, fx), storey * TILT_STOREY + lie[3], 32, storey, 0.04, lie[2] == BOARDS_ON_WALL ? 0.45 : 0.04, !length(.))
		if (lie[2] == BOARDS_ON_WALL) // they get the light of the side they are seen from, as their wall does
			var/turf/lit_by = get_step(T, side) || T
			piece[8] = lit_by
			piece[9] = tile_light(lit_by)
			var/image/I = piece[1]
			I.color = tilt_lit(B.color || "#ffffff", piece[9])
		. += list(piece)
	if (!length(.)) // seen exactly from their edge
		. += list(blank_piece(B))

/datum/free_view/civ13/solid_pieces(atom/A, shape, seen)
	if (istype(A, /obj/structure/curtain))
		return curtain_pieces(A, seen)
	if (istype(A, /obj/structure/boards))
		return boards_pieces(A, seen) || ..()
	if (istype(A, /obj/structure/railing/built))
		var/obj/structure/railing/built/R = A
		if (R.railing_joins && !R.gate)
			return railing_pieces(R, seen)
	return ..()

#undef BOARDS_ON_WALL
#undef BOARDS_ON_DOOR
#undef BOARDS_WINDOW_UP
#undef BOARDS_DOOR_UP
