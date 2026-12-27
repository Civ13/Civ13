// ============================================================
// Masts cast sun shadows (docs/sun-and-shadows.md)
// ------------------------------------------------------------
// A mast, on a built hull's deck or fitted to a workshop ship's frame, casts
// a shadow away from the sun, so a sailor who knows the hour can read the
// sun's bearing off the deck. Mast sprites are drawn from above: the pole
// stands at the sprite's middle and the yard and sail spread across it. So
// the shadow is the pole's, a dark stick from the middle away from the sun as
// long as the mast's height lets the sun throw it, and the yard's, the
// sprite itself in black, lying as the yard lies and slid that far along the
// sun as the yard hangs high. The shadow rides in the vis_contents of
// whatever draws the mast (the mast itself on a deck, or the frame it is
// fitted to), so it moves with the ship. Night takes it away. On a frame ship
// (the mast stands on her frame's tile or is fitted to the frame) the shadow
// is drawn just above the deck frames (SUN_MAST_DECK_SHADOW_LAYER): at the
// ground shadow layer the frames, drawn on the same plane, would cover it.
//
// Each mast keeps one shadow object of its own, painted anew as she leans,
// turns or the sun moves, and each player whose map is turned keeps one
// picture on it. A new object and a picture on it sent in the same tick can
// reach a client in the wrong order: the shadow then fell the wrong way for a
// moment. The shared shadows are only what the masts' own are painted from.
//
// A mast joins the casters the first time it draws itself (update_icon calls
// sun_mast_shadow_update), and every sun phase refreshes them all.
// ============================================================

var/global/list/sun_mast_casters // lazy (GLOBALS RULE)
var/global/list/sun_mast_deck_shadows // lazy: ground shadow = the same shadow drawn over deck frames
var/global/list/sun_mast_tilted_shadows // lazy: "shadow ref|degrees" = that shadow cast by a mast drawn turned that far

// Over a ship's deck frames (2.98), under her masts (2.99).
#define SUN_MAST_DECK_SHADOW_LAYER 2.985
// The darkest a mast's shadow gets, under a high sun, and how much of that a low sun's long shadow keeps (as a bush's, sun_shadows.dm).
#define SUN_MAST_SHADOW_ALPHA 150
#define SUN_MAST_SHADOW_LOW 0.7

/obj/structure/vehicleparts/movement/sail
	var/tmp/obj/effect/sun_tree_shadow/sun_shadow_shown = null // this mast's own shadow
	var/tmp/obj/effect/sun_tree_shadow/sun_shadow_cast = null // holder: the shared shadow it is painted as (sun_tree_shadow_images and the lists above keep them)
	var/tmp/atom/movable/sun_shadow_holder = null
	var/tmp/sun_shadow_swing_until = 0 // world.time her quarter-turn swing is drawn until: the shadow swinging with the mast is kept till then
	var/tmp/sun_shadow_swinging = FALSE // The shadow is turning with her swing (sun_mast_shadow_swing()).
	var/tmp/list/sun_swing_state = null // that swing: list(world.time it began, time, steps, spin)
	var/tmp/list/sun_turned_pictures = null // lazy: client whose map is turned = its image of the shadow
	// How high the mast stands over her deck (a crow's nest tops it 8 higher), and how high on it her yard hangs, in pixels.
	var/sun_mast_height = 48
	var/sun_yard_height = 36

// A bowsprit is a spar laid out over the bow, not a pole: only its spar and jib shade the water, from just over the deck.
/obj/structure/vehicleparts/movement/sail/bowsprit
	sun_mast_height = 0
	sun_yard_height = 6

/// Draws a restored mast's shadow once its saved fields are back.
/obj/structure/vehicleparts/movement/sail/after_load()
	..()
	sun_mast_shadow_update()

/// Returns what draws this mast on the map: the mast on a deck, the frame it is fitted to, or null.
/obj/structure/vehicleparts/movement/sail/proc/sun_shadow_drawer()
	if (isturf(loc))
		return src
	if (istype(loc, /obj/structure/vehicleparts/frame) && isturf(loc.loc))
		return loc
	return null

/// Gives this mast the shadow for the current sun. Returns TRUE when it changed.
/obj/structure/vehicleparts/movement/sail/proc/sun_mast_shadow_update()
	if (QDELETED(src))
		return FALSE
	LAZYINITLIST(sun_mast_casters)
	sun_mast_casters |= src
	// Swinging round with her: a redraw of her lean meanwhile must not cut the swing off.
	if (sun_shadow_swinging && sun_shadow_shown && world.time < sun_shadow_swing_until)
		return FALSE
	var/atom/movable/holder = sun_shadow_drawer()
	var/obj/effect/sun_tree_shadow/want = null
	if (holder && world.time >= sun_shadow_swing_until)
		want = sun_mast_shadow_want(holder)
	if (!want)
		if (!sun_shadow_cast)
			return FALSE
		sun_mast_shadow_clear()
		return TRUE
	if (!sun_shadow_swinging && want == sun_shadow_cast && holder == sun_shadow_holder)
		return FALSE
	var/swung = sun_shadow_swinging
	sun_mast_shadow_put(holder, want)
	// The client may still be drawing the end of the swing: a new look counts once another animation takes over.
	if (swung)
		animate(sun_shadow_shown, transform = want.transform, time = world.tick_lag)
	for (var/client/V in sun_shadow_turned_clients)
		if (V)
			sun_mast_turned_give(V, swung)
	return TRUE

/// Paints this mast's own shadow as shared shadow want and hangs it on holder, which draws the mast.
/obj/structure/vehicleparts/movement/sail/proc/sun_mast_shadow_put(atom/movable/holder, obj/effect/sun_tree_shadow/want)
	var/obj/effect/sun_tree_shadow/C = sun_shadow_shown
	if (!C)
		C = new /obj/effect/sun_tree_shadow(null)
		sun_shadow_shown = C
	C.appearance = want.appearance
	C.dir = want.dir // an atom's appearance copy leaves its own dir
	sun_shadow_cast = want
	sun_shadow_swinging = FALSE
	sun_swing_state = null
	if (holder != sun_shadow_holder)
		if (sun_shadow_holder && !QDELETED(sun_shadow_holder))
			sun_shadow_holder.vis_contents -= C
		holder.vis_contents += C
		sun_shadow_holder = holder

/// Returns the shadow this mast casts under the current sun as holder draws it now (deck layer, turned with her lean), or null.
/obj/structure/vehicleparts/movement/sail/proc/sun_mast_shadow_want(atom/movable/holder)
	if (!holder || !sun_tree_angles)
		return null
	var/obj/effect/sun_tree_shadow/want = sun_mast_shadow_image(icon, icon_state, dir, crows_nest ? sun_mast_height + 8 : sun_mast_height, sun_yard_height, sun_tree_angles)
	// Over a deck (a ship's frames or a built hull's planks) it is drawn above the deck, or the deck covers it.
	var/turf/at = get_turf(holder)
	want = cloud_softened_shadow(want, at) // 1713/cloud_shadows.dm
	if (want && (holder != src || storey_of(holder) > 0 || (locate(/obj/structure/vehicleparts/frame) in at) || (locate(/obj/covers) in at)))
		want = sun_mast_deck_shadow(want)
	// A mast drawn turned with her deck: its yard's shadow lies turned with it.
	var/matrix/T = holder.transform
	var/tilt = (T && (T.b || T.d)) ? round(arctan(T.a, T.b)) : 0
	if (want && tilt)
		want = sun_mast_tilted_shadow(want, tilt)
	return want

/// While her quarter turn is drawn swinging round over time in steps pieces (turn_swing()), with the mast's picture turned back
/// by spin degrees at first: the shadow is drawn through the swing, its yard turning with the mast about the pole while the pole
/// and the throw stay on the sun's bearing.
/obj/structure/vehicleparts/movement/sail/proc/sun_mast_shadow_swing(time, steps, spin)
	sun_shadow_swing_until = max(sun_shadow_swing_until, world.time + time)
	var/atom/movable/holder = sun_shadow_drawer()
	// The mast's transform already reads the end of its swing, so this is the shadow as she will lie.
	var/obj/effect/sun_tree_shadow/rest = holder ? sun_mast_shadow_want(holder) : null
	if (!rest)
		sun_mast_shadow_clear()
		return
	sun_mast_shadow_put(holder, rest)
	sun_mast_swing_draw(sun_shadow_shown, rest.transform, time, steps, spin)
	sun_shadow_swinging = TRUE
	sun_swing_state = list(world.time, time, steps, spin)
	// The views aboard turn after her and ask for theirs then (naval/sea_view.dm, camera_align_release()).
	for (var/client/V in sun_shadow_turned_clients)
		if (V)
			sun_mast_turned_give(V)

/// Draws target (a mast's swinging shadow, or a turned view's image of it) through her swing: base is the shadow as she will
/// lie, turned back about the pole by spin at first and brought to base in steps pieces over time, of which elapsed is already gone.
/proc/sun_mast_swing_draw(target, matrix/base, time, steps, spin, elapsed = 0)
	if (steps < 1 || time <= 0 || elapsed >= time)
		var/matrix/rest = matrix(base)
		if (istype(target, /image))
			var/image/I = target
			I.transform = rest
		else
			var/atom/movable/A = target
			A.transform = rest
		return
	var/tilt = (base.b || base.d) ? round(arctan(base.a, base.b)) : 0
	var/k0 = 0
	var/gone = 0
	var/list/piece0 = null
	while (k0 < steps)
		piece0 = turn_swing_piece(k0 + 1, steps, time)
		if (gone + piece0[1] > elapsed)
			break
		gone += piece0[1]
		k0++
	var/into = (k0 < steps && elapsed > gone) ? elapsed - gone : 0 // deciseconds into piece k0 + 1 already gone
	var/done = k0
	if (into && piece0)
		done += turn_swing_eased(into / max(piece0[1], world.tick_lag), piece0[2])
	var/matrix/start = matrix()
	start.Turn(tilt + spin * (steps - done) / steps)
	start.Translate(base.c, base.f)
	if (istype(target, /image))
		var/image/I = target
		I.transform = start
	else
		var/atom/movable/A = target
		A.transform = start
	for (var/k = k0 + 1, k <= steps, k++)
		var/list/piece = k == k0 + 1 ? piece0 : turn_swing_piece(k, steps, time)
		var/matrix/T = matrix()
		T.Turn(tilt + spin * (steps - k) / steps)
		T.Translate(base.c, base.f)
		if (k == k0 + 1)
			if (into)
				animate(target, transform = T, time = max(piece[1] - into, world.tick_lag), easing = LINEAR_EASING)
			else
				animate(target, transform = T, time = piece[1], easing = piece[2])
		else
			animate(transform = T, time = piece[1], easing = piece[2])

/// Returns where a shadow swinging to base (as sun_mast_swing_draw()) is drawn elapsed deciseconds into the swing: part-way through a piece, as far as that piece's easing has got.
/proc/sun_mast_swing_pose(matrix/base, time, steps, spin, elapsed)
	if (steps < 1 || time <= 0 || elapsed >= time)
		return matrix(base)
	var/tilt = (base.b || base.d) ? round(arctan(base.a, base.b)) : 0
	var/done = 0 // pieces done, with the eased share of the one under way
	var/gone = 0
	if (elapsed > 0)
		for (var/k = 1, k <= steps, k++)
			var/list/piece = turn_swing_piece(k, steps, time)
			if (gone + piece[1] > elapsed)
				if (elapsed > gone)
					done += turn_swing_eased((elapsed - gone) / max(piece[1], world.tick_lag), piece[2])
				break
			gone += piece[1]
			done++
	var/matrix/T = matrix()
	T.Turn(tilt + spin * (steps - done) / steps)
	T.Translate(base.c, base.f)
	return T

/// Paints client V's picture of this mast's shadow on its map's bearing, as far through a swing as she is, or takes it off when its map is not turned. swung is whether a swing has just ended.
/obj/structure/vehicleparts/movement/sail/proc/sun_mast_turned_give(client/V, swung = FALSE)
	if (!V)
		LAZYREMOVE(sun_turned_pictures, V)
		return
	var/image/I = sun_turned_pictures ? sun_turned_pictures[V] : null
	var/obj/effect/sun_tree_shadow/twin = V.sun_shadow_turn && sun_shadow_shown && sun_shadow_cast ? sun_shadow_cast.sun_turned_twin(V.sun_shadow_turn) : null
	if (!twin)
		if (I)
			V.images -= I
			LAZYREMOVE(sun_turned_pictures, V)
		return
	if (I)
		sun_turned_paint(I, twin)
	else
		I = sun_turned_override(sun_shadow_shown, twin)
		LAZYSET(sun_turned_pictures, V, I)
		V.images += I
	if (sun_shadow_swinging && sun_swing_state)
		sun_mast_swing_draw(I, twin.transform, sun_swing_state[2], sun_swing_state[3], sun_swing_state[4], world.time - sun_swing_state[1])
	else if (swung)
		animate(I, transform = twin.transform, time = world.tick_lag)

/// Paints every mast's shadow anew for this client's map turn.
/client/proc/sun_shadow_turn_masts()
	for (var/obj/structure/vehicleparts/movement/sail/S in sun_mast_casters)
		if (!QDELETED(S) && S.sun_shadow_shown)
			S.sun_mast_turned_give(src)

/// Returns the shadow I drawn over a ship's deck frames instead of on the ground under them.
/proc/sun_mast_deck_shadow(obj/effect/sun_tree_shadow/I)
	LAZYINITLIST(sun_mast_deck_shadows)
	var/obj/effect/sun_tree_shadow/D = sun_mast_deck_shadows[I]
	if (!D)
		D = new /obj/effect/sun_tree_shadow(null)
		D.appearance = I.appearance
		D.dir = I.dir // an atom's appearance copy leaves its own dir
		D.layer = SUN_MAST_DECK_SHADOW_LAYER
		D.sun_cast_by(list(I.sun_az, I.sun_el), list("deck", I))
		// Its light pool is an overlay with a layer of its own: raise it with the shadow, or the frames cover it.
		D.overlays.Cut()
		for (var/O in I.overlays)
			var/image/P = new
			P.appearance = O
			P.layer = SUN_MAST_DECK_SHADOW_LAYER
			D.overlays += P
		sun_mast_deck_shadows[I] = D
	return D

/// Returns the shared shadow of a mast sprite (icon_file, state, dir) under the sun angles: its pole a dark stick pole pixels high from the sprite's middle, its yard the sprite in black yard pixels up. Null for an empty sprite.
/proc/sun_mast_shadow_image(icon_file, state, dir, pole, yard, list/angles)
	var/key = "mast|[icon_file]|[state]|[dir]|[pole]|[yard]|[angles[1]]|[angles[2]]"
	if (key in sun_tree_shadow_images)
		return sun_tree_shadow_images[key]
	var/obj/effect/sun_tree_shadow/I = null
	if (sun_silhouette_fit(icon_file, state))
		var/el = angles[2]
		// How far along the ground the sun throws a point one pixel up, and which way.
		var/reach = min(1 / tan(el), SUN_TREE_SHADOW_MAX)
		var/away_x = -sin(angles[1])
		var/away_y = -cos(angles[1])
		I = new /obj/effect/sun_tree_shadow(null)
		I.sun_cast_by(angles, list("mast", icon_file, state, dir, pole, yard))
		I.icon = icon_file
		I.icon_state = state
		I.dir = dir
		// Shade only: black never tints the black beyond line of sight.
		I.color = "#000000"
		I.alpha = round(SUN_MAST_SHADOW_ALPHA * (SUN_MAST_SHADOW_LOW + (1 - SUN_MAST_SHADOW_LOW) * sin(el)))
		I.transform = matrix(1, 0, away_x * yard * reach, 0, 1, away_y * yard * reach)
		if (pole > 0)
			var/icon/sheet = icon(icon_file, state, dir, 1)
			var/length = max(pole * reach, 1)
			// A plain square made a 2 pixel stick standing up from its middle, turned away from the sun, then set on the mast's middle.
			var/matrix/M = matrix()
			M.Scale(2 / world.icon_size, length / world.icon_size)
			M.Translate(0, length / 2)
			M.Turn(angles[1] + 180)
			var/sw = sheet.Width() || world.icon_size
			var/sh = sheet.Height() || world.icon_size
			M.Translate((sw - world.icon_size) / 2, (sh - world.icon_size) / 2)
			var/image/P = image('icons/effects/effects.dmi', icon_state = "white", layer = I.layer)
			// Drawn on whatever plane the shadow is: a set floor plane would put it under a ship's deck frames.
			P.plane = FLOAT_PLANE
			P.mouse_opacity = 0
			P.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
			P.color = "#000000"
			P.alpha = I.alpha
			P.transform = M
			I.overlays += P
	sun_tree_shadow_images[key] = I
	return I

/// Returns mast shadow I as cast by its mast drawn turned tilt degrees clockwise: the yard's shadow turns with the mast about the pole, which stands where it stood.
/proc/sun_mast_tilted_shadow(obj/effect/sun_tree_shadow/I, tilt)
	var/key = "\ref[I]|[tilt]"
	LAZYINITLIST(sun_mast_tilted_shadows)
	var/obj/effect/sun_tree_shadow/D = sun_mast_tilted_shadows[key]
	if (!D)
		var/matrix/along = I.transform
		var/matrix/M = matrix()
		M.Turn(tilt)
		M.Translate(along.c, along.f)
		D = new /obj/effect/sun_tree_shadow(null)
		D.appearance = I.appearance
		D.dir = I.dir
		D.transform = M
		D.sun_cast_by(list(I.sun_az, I.sun_el), list("tilted", I, tilt))
		sun_mast_tilted_shadows[key] = D
	return D

/// Takes this mast's shadow off whatever showed it.
/obj/structure/vehicleparts/movement/sail/proc/sun_mast_shadow_clear()
	if (sun_shadow_holder && sun_shadow_shown && !QDELETED(sun_shadow_holder))
		sun_shadow_holder.vis_contents -= sun_shadow_shown
	sun_shadow_shown = null
	sun_shadow_cast = null
	sun_shadow_holder = null
	sun_shadow_swinging = FALSE
	sun_shadow_swing_until = 0
	sun_swing_state = null
	if (sun_turned_pictures)
		for (var/client/V in sun_turned_pictures)
			if (V)
				V.images -= sun_turned_pictures[V]
		sun_turned_pictures = null

/// Swaps every mast's shadow to the current sun (sun_shadows_phase calls it). Returns masts changed.
/proc/sun_mast_shadows_apply()
	. = 0
	// Turned and deck shadows were cast by the last sun.
	sun_mast_tilted_shadows = null
	sun_mast_deck_shadows = null
	if (!sun_mast_casters)
		return
	for (var/obj/structure/vehicleparts/movement/sail/S in sun_mast_casters.Copy())
		if (QDELETED(S))
			sun_mast_casters -= S
			continue
		if (S.sun_mast_shadow_update())
			.++
		CHECK_TICK

#undef SUN_MAST_DECK_SHADOW_LAYER
#undef SUN_MAST_SHADOW_ALPHA
#undef SUN_MAST_SHADOW_LOW
