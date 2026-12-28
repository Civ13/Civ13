// What flies or flashes by in a turned view (free_view.dm): shots, sparks, blasts and the marks over people's heads.
//
// The view looks round three times a second, and most of these are gone by then. So the code that makes one passes it to
// free_view_passing(), which draws it at once for everyone whose view is turned or tilted. On a tilted screen it is drawn
// at the height it flies (view_flies()). Its picture fades and drifts with the thing itself.
//
// Marks such as the bar of work in hand and the faction badges are on HUD_PLANE, which is not turned with the world. For
// these players they go on CHAT_PLANE, and the look keeps them upright like speech.

#define PASS_HEIGHT 3 // pixels over the middle of a person: a rifle at the shoulder

/// Returns how many pixels over the ground this flies on a tilted screen, or 0 for what is on the ground.
/atom/proc/view_flies()
	return 0

/// Returns TRUE for what flies over roofs and trees: it goes over everything on a tilted screen, and no wall or floor there hides it.
/atom/proc/view_overhead()
	return FALSE

/// Returns the colour of the light on A, which is over turf at: what flies over a roof is in the daylight up there, not in the light of the room below.
/datum/free_view/proc/light_over(atom/A, turf/at)
	if (!at || !A.view_overhead() || at.get_window_coeff() >= 1)
		return tile_light(at)
	var/day = daylight_lum()
	var/list/sun = sun_daylight_tint()
	return rgb(round(clamp(sun ? day * sun[1] : day, 0, 1) * 255, 5), round(clamp(sun ? day * sun[2] : day, 0, 1) * 255, 5), round(clamp(sun ? day * sun[3] : day, 0, 1) * 255, 5))

/datum/free_view/civ13/relight(atom/A, list/pic, turf/at)
	if (!A.view_overhead())
		return ..()
	var/image/I = pic[FREE_PIC_IMAGE]
	var/lit = tilt_lit(tilt_colour(A), light_over(A, at))
	if (I.color != lit)
		I.color = lit

/obj/item/projectile/view_flies()
	return PASS_HEIGHT

/obj/item/projectile/view_stands()
	return FALSE

/obj/effect/projectile/view_flies()
	return PASS_HEIGHT

/obj/effect/projectile/view_stands()
	// A flash or a tracer points along the shot; dust and smoke look the same from every side.
	return findtext(icon_state, "dust") ? TRUE : FALSE

/obj/effect/projectile/impact/view_stands()
	return TRUE

/obj/effect/expl_particles/view_flies()
	return PASS_HEIGHT

/// Returns the storey A is drawn on in a tilted view: smoke and shots keep their own.
/proc/free_view_storey(atom/A)
	if (istype(A, /obj/item/projectile))
		var/obj/item/projectile/shot = A
		return shot.loft_storey
	. = civ_storey_fast(A)
	if (. || !istype(A, /obj/effect))
		return
	if (istype(A, /obj/effect/effect/smoke))
		var/obj/effect/effect/smoke/S = A
		return S.smoke_storey
	if (istype(A, /obj/effect/projectile))
		var/obj/effect/projectile/P = A
		return P.shot_storey

/obj/effect/projectile/var/tmp/shot_storey = 0 // the storey its shot flew on

/// Draws A, which has just been made and will soon be gone, in every turned view near it.
/proc/free_view_passing(atom/movable/A)
	if (!isturf(A.loc))
		return
	for (var/client/C in clients)
		var/datum/free_view/V = C.free_view
		if (V && V.centre && V.centre.z == A.z && get_dist(V.centre, A) <= V.reach)
			V.show_passing(A)

/// Draws A at once, as it is now.
/datum/free_view/proc/show_passing(atom/movable/A)
	if (!owner || !owner.mob)
		return
	hide_thing(A) // one used again
	var/list/angles = leg_angles()
	var/way = way_drawn(A, angles[1] || angles.len > 1 || owner.view_squash != 1)
	if (!way)
		return
	var/list/pic = passing_picture(A, way == FREE_VIEW_STANDS, angles, leg_each(angles), list())
	owner.images += pic[FREE_PIC_IMAGE]
	shown[A] = pic
	straight_at[A] = free_view_place(A)

// ---- Things put down ----

#define FREE_VIEW_PUT_MOST 12 // things drawn at once in a tick; a crate tipped out waits for the next look

var/global/list/free_view_put = null // lazy: what was put down in this tick, to be drawn at its end

/// Has A, which was just put down or made, drawn at the end of this tick in the turned views near it. Until the next look round the client would show it lying flat on the floor, under the table it was put on.
/proc/free_view_put_down(atom/movable/A)
	if (free_view_straights && LAZYLEN(free_view_put) < FREE_VIEW_PUT_MOST)
		LAZYDISTINCTADD(free_view_put, A)

/// Draws what was put down in this tick, where it lies now.
/proc/free_view_put_flush()
	var/list/things = free_view_put
	free_view_put = null
	for (var/atom/movable/A as anything in things)
		if (!QDELETED(A) && isturf(A.loc))
			free_views_show(A)

#undef FREE_VIEW_PUT_MOST

/// Returns the record of a picture of A that fades as A does and, on a tilted screen, is raised to where A flies.
/datum/free_view/proc/passing_picture(atom/A, stands, list/angles, each, list/sets)
	var/tilted = owner.view_squash != 1
	. = stands ? standing_picture(A) : lying_picture(A, !tilted, FALSE)
	var/image/I = .[FREE_PIC_IMAGE]
	I.appearance_flags &= ~RESET_ALPHA
	I.alpha = 255
	if (stands)
		raise_picture(A, ., angles, each, sets)
		return
	if (!tilted)
		return
	var/storey = free_view_storey(A)
	var/up = TILT_FOOT + hill_lift(A) + storey * TILT_STOREY + A.view_flies()
	I.plane = TILT_PLANE
	I.layer = tilt_layer(A, storey, TILT_CREATURES)
	var/matrix/lies = matrix(I.transform)
	var/list/M = list()
	for (var/k = 1 to angles.len)
		M += free_view_aloft(lies, up * tip_of(k), angles[k], squash_at(k))
	run_shown(I, M, angles, each)

/// Returns matrix lies of a picture flat on the ground, raised up pixels on a screen that is off degrees off its quarter.
/proc/free_view_aloft(matrix/lies, up, off, squash)
	var/matrix/M = matrix(lies)
	M.Translate(up / squash * sin(off), up / squash * cos(off))
	return M

// ---- Marks over things ----
/// A mark that hangs over a thing by its pixel_z, on every screen.
/image/map_mark

/// Returns the plane for a mark over something on the map, for this player alone: the one that is turned with the world, when theirs is.
/client/proc/map_mark_plane()
	return free_view ? CHAT_PLANE : HUD_PLANE

/// Tells every turned view that may come to show mark A within time deciseconds. Needed for a mark that is no overhead text (stand_text()).
/proc/free_view_mark_shown(atom/A, time)
	var/turf/T = get_turf(A)
	if (!T)
		return
	for (var/client/C in clients)
		var/datum/free_view/V = C.free_view
		if (V && V.centre && V.centre.z == T.z && get_dist(V.centre, T) <= V.reach * 2)
			V.text_plane_use(time)

/// Returns the faction badges in want as this player's screen can show them. Everyone shares the same image of a badge, so one on a turned view is a copy.
/datum/free_view/proc/badges(list/want)
	var/list/copies = list()
	. = list()
	for (var/image/own as anything in want)
		var/image/I = badge_copies[own]
		if (!I)
			I = new
		if (badge_looks[own] != own.appearance)
			I.appearance = own.appearance
			I.plane = CHAT_PLANE
			I.loc = own.loc
			badge_looks[own] = own.appearance
			stand_text(I)
		copies[own] = I
		.[I] = TRUE
	for (var/image/own as anything in badge_copies)
		if (!copies[own])
			badge_looks -= own
	badge_copies = copies

/datum/free_view
	var/list/badge_copies = list() // a faction badge = this player's own copy of it
	var/list/badge_looks = list() // and the appearance that was made from

#undef PASS_HEIGHT
