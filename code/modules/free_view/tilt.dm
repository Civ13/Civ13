// Civ13 adapter for the shared 2.5D tilted view (core/core/modules/free_view/tilt.dm).
// Supplies Civ13's side_view reader, 4-corner lighting & daylight shading, storey hall hiding,
// wall/door/roof classification, and player tilt verbs.

#define TILT_UNSEEN -1
#define TILT_SEEN 1
#define TILT_STUB 8 // how tall a wall is that is cut low for the viewer, as in the core's tilt.dm

/datum/free_view
	var/datum/side_view/reader = null // owned

/// Works out the colour of the light on turf T: the mean of its four corners, with the daylight the client adds itself.
/proc/tilt_light(turf/T)
	var/atom/movable/lighting_overlay/O = T.lighting_overlay
	var/list/M = O ? O.color : null
	var/plain = T.plain_daylight()
	if (!plain && (!islist(M) || M.len < 15))
		return "#ffffff"
	var/red = plain ? 0 : (M[1] + M[5] + M[9] + M[13]) / 4
	var/green = plain ? 0 : (M[2] + M[6] + M[10] + M[14]) / 4
	var/blue = plain ? 0 : (M[3] + M[7] + M[11] + M[15]) / 4
	if (plain || daylight_on_client())
		var/day = daylight_lum(T.get_window_coeff())
		var/list/sun = sun_daylight_tint()
		red += sun ? day * sun[1] : day
		green += sun ? day * sun[2] : day
		blue += sun ? day * sun[3] : day
	return rgb(round(clamp(red, 0, 1) * 255, 5), round(clamp(green, 0, 1) * 255, 5), round(clamp(blue, 0, 1) * 255, 5))

/// Returns whether the player sees T, or the wall that stands on it, by the pictures their line of sight hides.
/proc/tilt_sight(turf/T, list/hidden)
	if (!hidden[T])
		return TILT_SEEN
	for (var/obj/A in T) // any storey
		var/opening = istype(A, /obj/structure/simple_door) || istype(A, /obj/structure/window) || istype(A, /obj/structure/window_frame)
		if (A.density && !hidden[A] && (opening || istype(A, /obj/covers)))
			return TILT_SEEN
		if (opening && !civ_storey_fast(A) && tilt_faces_seen(T, hidden))
			return TILT_SEEN
	return TILT_UNSEEN

/// Returns whether there is open ground in sight right beside T, so a wall on T would be seen.
/proc/tilt_faces_seen(turf/T, list/hidden)
	for (var/way in cardinal)
		var/turf/N = get_step(T, way)
		if (N && !hidden[N] && !N.density && !(locate(/obj/structure/simple_door) in N) && !(locate(/obj/structure/window) in N)) // any storey: a wall runs on that way
			return TRUE
	return FALSE

/// Returns whether A is a floor laid on an upper storey, which is drawn as that storey's floor (floor_piece()).
/proc/tilt_floor_up(atom/A)
	return istype(A, /obj/covers) && !A.density && civ_storey_fast(A) > 0 && !tilt_solid(A)

/// Returns whether A is a light on the wall beside its tile, the way it faces.
/proc/tilt_wall_light(obj/A)
	if (istype(A, /obj/structure/light_fixture))
		var/obj/structure/light_fixture/F = A
		return F.mount == "wall"
	return istype(A, /obj/structure/lamp/lamp_small) || istype(A, /obj/structure/lamp/lamp_big)

/// Returns how far up A hangs from the ceiling: the top of its picture is just under the floor above.
/proc/tilt_hang(atom/A)
	if (!isobj(A) || tilt_model(A))
		return 0
	var/ceiling = initial(A.layer) == LIGHT_FIXTURE_CEILING_LAYER
	if (istype(A, /obj/structure/light_fixture))
		var/obj/structure/light_fixture/F = A
		ceiling = F.mount == "ceiling"
	if (!ceiling)
		return 0
	var/obj/structure/S = A
	return TILT_STOREY - 34 - (istype(S) ? S.tilt_lower : 0)

/// Returns the highest storey of galleries this mob sees from the floor of a hall in a tilted view, or 0.
/mob/living/proc/galleries_seen()
	return client && client.free_view ? client.free_view.hall_top : 0

/// Takes up the colour of full daylight now.
/datum/free_view/proc/look_day()
	var/day = daylight_lum()
	var/list/sun = sun_daylight_tint()
	day_red = sun ? day * sun[1] : day
	day_green = sun ? day * sun[2] : day
	day_blue = sun ? day * sun[3] : day

/// Hides what is on upper storeys anywhere but on the galleries shown across the hall.
/datum/free_view/proc/hall_hide(list/tiles, cuts_changed = FALSE)
	if (!ishuman(owner.mob))
		return
	var/mob/living/human/H = owner.mob
	var/see_inv = H.see_invisible
	var/list/los_hidden = owner.los_presenter ? owner.los_presenter.images : null
	var/list/kept_out = list()
	for (var/turf/T as anything in tiles)
		if (!site_parts(T))
			continue
		var/shown_to = hall_shown_to(T)
		for (var/atom/movable/A in T) // any storey
			if (A.invisibility > see_inv || los_hidden?[A])
				continue
			var/level = A.invisibility ? storey_from_hide_level(A.invisibility) : 0
			if (level > shown_to || level < 0)
				kept_out[A] = TRUE
	var/old_n = length(H.loft_under_blanks)
	H.loft_under_blanks = storey_sight_blanks_apply(owner, H.loft_under_blanks, kept_out)
	if (cuts_changed || length(H.loft_under_blanks) != old_n)
		hall_hide_rev++
	fade_creatures(H.loft_under_blanks)

/// Returns the highest storey of T whose people and things are shown to somebody on the floor of the hall.
/datum/free_view/proc/hall_shown_to(turf/T)
	var/cut = tilt_cut(T)
	return cut == 99 || cut <= view_storey ? 0 : cut

/// Hides A, which has just passed to another storey, or shows it, as hall_hide() would: that goes over them all only now and then.
/datum/free_view/proc/hall_passed(atom/movable/A)
	var/mob/living/human/H = owner?.mob
	var/turf/T = A.loc
	if (!istype(H) || A == H || !istype(T) || !scanned[T])
		return
	var/level = A.invisibility ? storey_from_hide_level(A.invisibility) : 0
	var/out = site_parts(T) && A.invisibility <= H.see_invisible && !owner.los_presenter?.images?[A] && (level > hall_shown_to(T) || level < 0)
	var/image/blank = H.loft_under_blanks?[A]
	if (!out == !blank)
		return
	if (out)
		blank = loft_sight_blank(A)
		LAZYSET(H.loft_under_blanks, A, blank)
		owner.images += blank
	else
		owner.images -= blank
		LAZYREMOVE(H.loft_under_blanks, A)
	var/mob/M = A
	if (istype(M) && M.creature_depth_hidden)
		owner.creature_depth_refresh() // it is drawn by a picture of it, which goes and comes with that

// ---------------------------------------------------------------------------
// /datum/free_view/civ13 tilted hooks & hot-path overrides

/datum/free_view/civ13/lift_of(atom/A)
	return (!owner || owner.view_squash == 1) ? 0 : TILT_FOOT + (!isnull(ground_base) ? fv_hill_lift(A) : 0) + civ_storey_fast(A) * TILT_STOREY + A.view_flies() + tilt_on_table(A) + tilt_on_seat(A) + tilt_on_deck(A) + tilt_aloft(A) + tilt_hang(A) + (climbs.len ? fv_on_climb(A) : 0) + (sills ? sills["\ref[A]"]?[3] : 0) - tilt_in_pit(A)

/// Nothing hides what flies over the roofs but a roof over the viewer.
/datum/free_view/civ13/left_out(atom/A, turf/T)
	if (!A.view_overhead())
		return ..()
	var/area/place = get_area(owner.eye)
	return place?.location == AREA_INSIDE

/datum/free_view/civ13/look_cut(list/tiles, bearing)
	if (!reader)
		reader = new /datum/side_view(null, null)
	return ..()

/datum/free_view/civ13/fv_has_reader()
	return !!reader

/datum/free_view/civ13/fv_is_inside_area(area/A)
	return A && A.location == AREA_INSIDE

/datum/free_view/civ13/fv_is_opening(atom/A)
	return (reader && reader.is_opening(A)) || istype(A, /obj/covers)

/datum/free_view/civ13/fv_is_door_atom(atom/A)
	return istype(A, /obj/structure/simple_door)

/datum/free_view/civ13/fv_is_open_door(atom/A)
	if (istype(A, /obj/structure/simple_door))
		var/obj/structure/simple_door/D = A
		return !D.door_looks_shut()
	return FALSE

/datum/free_view/civ13/fv_door_looks_shut(atom/A)
	if (istype(A, /obj/structure/simple_door))
		var/obj/structure/simple_door/D = A
		return D.door_looks_shut()
	return A.density

/datum/free_view/civ13/fv_is_window_frame(atom/A)
	return istype(A, /obj/structure/window_frame)

/// Returns whether A is a window frame without any glass left in it.
/proc/tilt_frame_empty(atom/A)
	var/obj/structure/window_frame/F = A
	return istype(F) && !F.jagged

// The core draws every frame with shards in it. One without gets an icon in which that picture has none (tests/sprites/create_wall_sides.py).
/datum/free_view/civ13/tilt_opening_overlay(atom/opening, tall, light, walls_ic = null)
	return ..(opening, tall, light, tilt_frame_empty(opening) ? 'icons/effects/tilt_empty_window.dmi' : walls_ic)

// Glass that is knocked out changes nothing on the frame's own icon.
/datum/free_view/civ13/site_stamp(turf/T, list/parts)
	. = ..()
	for (var/obj/structure/window_frame/F in T) // any storey
		. += "[F.jagged]"

// ---- Windows in a wall cut low ----

/datum/free_view/civ13/raised_pieces(turf/T, cut, skip_blanks = FALSE, seen_sides = 0)
	. = ..()
	var/list/parts = site_parts(T)
	var/atom/opening = parts ? parts[2]["[cut]"] : null
	if (opening && !fv_is_door_atom(opening))
		. += low_window_pieces(T, opening, cut)

/// Returns whether the wall on storey s of T runs north and south.
/datum/free_view/proc/wall_upright(turf/T, s)
	var/turf/north = get_step(T, NORTH)
	var/turf/south = get_step(T, SOUTH)
	var/turf/east = get_step(T, EAST)
	var/turf/west = get_step(T, WEST)
	return (north && walled(north, s)) + (south && walled(south, s)) > (east && walled(east, s)) + (west && walled(west, s))

/// Returns the pieces that show the window or empty frame opening on top of its wall, which is cut low on storey s: the sill, and the foot of the glass (icons/effects/tilt_low_windows.dmi).
/datum/free_view/civ13/proc/low_window_pieces(turf/T, atom/opening, s)
	var/upright = wall_upright(T, s)
	var/kind = !fv_is_window_frame(opening) ? "window" : (tilt_frame_empty(opening) ? "empty" : "broken")
	var/atom/hung = s ? fv_carrier(T) : opening
	var/up = s * TILT_STOREY + TILT_STUB
	var/list/sill = solid_piece(hung, 'icons/effects/tilt_low_windows.dmi', "[kind]_[upright ? "ns" : "ew"]", "#ffffff", flat_place(0, 0), up, 0, s, -0.02)
	var/list/pane = solid_piece(hung, 'icons/effects/tilt_low_windows.dmi', "[kind]_edge", "#ffffff", upright ? upright_place(0, 0, 0, 1) : upright_place(0, 0, 1, 0), up, 32, s, -0.01)
	return list(sill, pane)

/// Draws the walls on and round T at once, where a window was set in, broken or taken out. Until then they would hang on the one that is gone, and leave a gap.
/datum/free_view/proc/walls_show(turf/T)
	if (!scanned[T])
		return
	tile_changed(T)
	if (!owner || !centre || T.z != centre.z || raised_for != order_key())
		return
	var/list/hidden = fv_los_hidden()
	var/list/round_it = list()
	for (var/turf/N in list(T, get_step(T, NORTH), get_step(T, SOUTH), get_step(T, EAST), get_step(T, WEST)))
		if (raised[N] && (!hidden || fv_tile_sight(N, hidden) != TILT_UNSEEN))
			round_it += N
	if (round_it.len)
		var/list/angles = leg_angles()
		look_raised(round_it, reach, angles, leg_each(angles))

/// Tells every tilted view that a window or window frame on T came or went.
/proc/free_views_window_changed(turf/T)
	if (!T || !clients.len)
		return
	for (var/client/C in clients)
		if (C.view_squash != 1 && C.free_view)
			C.free_view.walls_show(T)

/datum/free_view/civ13/fv_door_closed_state(atom/A)
	if (istype(A, /obj/structure/simple_door))
		var/obj/structure/simple_door/D = A
		return D.door_looks_shut() ? D.basic_icon : D.icon_state
	return A.icon_state

/datum/free_view/civ13/fv_is_roof_top_floor(atom/A)
	return istype(A, /obj/structure/loft/built/roof_top)

/datum/free_view/civ13/fv_is_upper_deck(atom/A)
	return istype(A, /obj/structure/loft/upper_deck)

/datum/free_view/civ13/fv_is_lift_car(atom/A)
	return istype(A, /obj/structure/loft/lift_car)

/datum/free_view/civ13/fv_lift_pieces(atom/A, seen, up, storey)
	return lift_pieces(A, seen, up, storey)

/datum/free_view/civ13/fv_is_blankable_raised(atom/A)
	return istype(A, /obj/structure/loft) || istype(A, /obj/roof) || istype(A, /obj/effect/loft_shade) || istype(A, /obj/effect/loft_ghost) || floor_up(A)

/datum/free_view/civ13/fv_is_upper_floor_cover(atom/A)
	return tilt_floor_up(A)

/datum/free_view/civ13/fv_wall_light(atom/A)
	return tilt_wall_light(A)

/datum/free_view/civ13/fv_atom_hang(atom/A)
	return tilt_hang(A)

/datum/free_view/civ13/fv_ceiling_atom(atom/A)
	if (istype(A, /obj/structure))
		var/obj/structure/S = A
		return !!S.tilt_ceiling
	return FALSE

/datum/free_view/civ13/fv_wall_style(turf/T, atom/wall)
	return tilt_wall_style(T, wall)

/datum/free_view/civ13/fv_wall_top(turf/T, atom/wall)
	return tilt_wall_top(wall)

/datum/free_view/civ13/fv_roof_style(turf/T, atom/roof)
	return streamed_ground?.source?.wall_style(streamed_ground.world_x(T), streamed_ground.world_y(T))

/datum/free_view/civ13/fv_wall_texture(atom/A)
	return A ? A.tilt_texture() : null

/datum/free_view/civ13/fv_roof_texture(atom/A)
	return A ? A.tilt_texture() : null

/datum/free_view/civ13/fv_tile_has_roof(turf/T)
	return !!(locate(/obj/roof) in T)

/datum/free_view/civ13/fv_tile_sight(turf/T, list/hidden)
	return tilt_sight(T, hidden)

/datum/free_view/civ13/fv_building_id(turf/T)
	if (!reader)
		reader = new /datum/side_view(null, null)
	if (!isnull(reader.building_level(T)))
		return reader.buildings[T]
	if (istype(T, /turf/wall/printed) || (istype(T, /turf/floor/printed) && printed_side_at(T)))
		for (var/d in cardinal)
			var/turf/N = get_step(T, d)
			if (N && (locate(/obj/roof/printed) in N) && !isnull(reader.building_level(N))) // any storey: a roof covers its whole tile
				return reader.buildings[N]
		var/static/list/diag_dirs = list(NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST)
		for (var/d in diag_dirs)
			var/turf/N = get_step(T, d)
			if (N && (locate(/obj/roof/printed) in N) && !isnull(reader.building_level(N))) // any storey: a roof covers its whole tile
				return reader.buildings[N]
	return null

/datum/free_view/civ13/fv_wall_beside(turf/T, s)
	if (!reader)
		reader = new /datum/side_view(null, null)
	return reader.wall_beside(T, s)

/datum/free_view/civ13/fv_tile_parts(turf/T)
	if (!reader)
		reader = new /datum/side_view(null, null)
	return reader.tile_parts(T, 0)

/datum/free_view/civ13/fv_tile_light(turf/T)
	return tilt_light(T)

/datum/free_view/civ13/fv_tile_has_lighting(turf/T)
	return T && (T.lighting_overlay || T.plain_daylight())

/datum/free_view/civ13/fv_light_sky_key()
	if (!daylight_on_client())
		return "[time_of_day]"
	var/list/tint = sun_daylight_tint()
	if (!tint)
		return "[time_of_day]null"
	return "[time_of_day]\[[tint[1]],[tint[2]],[tint[3]]\]"

/datum/free_view/civ13/fv_light_changed_at(turf/T)
	var/atom/movable/lighting_overlay/O = T.lighting_overlay
	return O ? O.changed_at : -1

/datum/free_view/civ13/fv_look_day()
	look_day()

/datum/free_view/civ13/piece_shade(list/piece)
	var/image/I = piece[1]
	var/turf/T = isturf(I.loc) ? I.loc : get_turf(I.loc)
	var/turf/lit_by = piece[8]
	LAZYINITLIST(tilt_rgb_norm)
	var/cname = piece[7]
	var/list/norm = tilt_rgb_norm[cname]
	if (!norm)
		var/list/colour = rgb2num(cname)
		norm = list(colour[1] / 255, colour[2] / 255, colour[3] / 255)
		tilt_rgb_norm[cname] = norm
	var/red = norm[1]
	var/green = norm[2]
	var/blue = norm[3]
	var/plain = lit_by && lit_by.plain_daylight()
	var/bare = plain || (T && T.plain_daylight())
	if (!T || !lit_by || (!plain && (!lit_by.lighting_overlay || (!bare && !T.corner_ne))))
		return list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,1, red,green,blue,0)
	var/key = "[quarter][piece[2]]"
	var/list/at = shade_corners[key]
	if (!at)
		at = piece_corners(piece[2])
		shade_corners[key] = at
	if (isnull(day_red))
		look_day()
	var/day = lit_by.get_window_coeff()
	var/dr = day * day_red
	var/dg = day * day_green
	var/db = day * day_blue
	var/datum/lighting_corner/C
	var/r
	var/g
	var/b
	var/share
	var/k1 = at[1]
	C = k1 == 1 ? T.corner_ne : (k1 == 2 ? T.corner_se : (k1 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l1 = max(0, r) * share * red
	var/l2 = max(0, g) * share * green
	var/l3 = max(0, b) * share * blue
	var/k2 = at[2]
	C = k2 == 1 ? T.corner_ne : (k2 == 2 ? T.corner_se : (k2 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l4 = max(0, r) * share * red
	var/l5 = max(0, g) * share * green
	var/l6 = max(0, b) * share * blue
	if (at.len == 2)
		return list(l4 - l1, l5 - l2, l6 - l3, 0, 0,0,0,0, 0,0,0,0, 0,0,0,1, l1, l2, l3, 0)
	var/k3 = at[3]
	C = k3 == 1 ? T.corner_ne : (k3 == 2 ? T.corner_se : (k3 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l7 = max(0, r) * share * red
	var/l8 = max(0, g) * share * green
	var/l9 = max(0, b) * share * blue
	var/k4 = at[4]
	C = k4 == 1 ? T.corner_ne : (k4 == 2 ? T.corner_se : (k4 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l10 = max(0, r) * share * red
	var/l11 = max(0, g) * share * green
	var/l12 = max(0, b) * share * blue
	return list(l4 - l1, l5 - l2, l6 - l3, 0, l7 - l1, l8 - l2, l9 - l3, 0,\
		l1 + l10 - l4 - l7, l2 + l11 - l5 - l8, l3 + l12 - l6 - l9, 0, 0,0,0,1, l1, l2, l3, 0)

/datum/free_view/civ13/fv_piece_shade(list/piece)
	return piece_shade(piece)

/datum/free_view/civ13/fv_on_hall_look(top)
	if (!ishuman(owner?.mob))
		return
	var/mob/living/human/H = owner.mob
	if (top)
		H.see_invisible = max(H.see_invisible, storey_hide_level(top))
		H.loft_under_sight_resend_soon()
	else
		H.update_sight()
		H.loft_under_sight_clear()

/datum/free_view/civ13/fv_hall_hide(list/tiles, cuts_changed = FALSE)
	hall_hide(tiles, cuts_changed)

// ---- Turning it on ----
/// Tilts this client's view, or looks straight down again.
/client/proc/tilt_view(on)
	if (on && !free_view_allowed(src))
		return
	free_view_tilt(on)

/client/verb/tilt_view_verb()
	set name = "Tilted View"
	set category = "OOC"
	set desc = "Look at the world from above at an angle, with walls and roofs standing up."
	var/on = !tilt_on()
	tilt_tip(on ? 1 : 0, TIP_TIME)
	tilt_chosen(on)
	if (on && tilt_on())
		to_chat(src, SPAN_NOTICE(view_turn_keys()))

#undef TILT_UNSEEN
#undef TILT_SEEN
#undef TILT_STUB
