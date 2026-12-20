// ============================================================
// Masts cast sun shadows (docs/sun-and-shadows.md)
// ------------------------------------------------------------
// A mast, on a built hull's deck or fitted to a workshop ship's frame, casts
// its own outline away from the sun the way a bush or rock does (silhouette
// shadows, sun_shadows.dm), so a sailor who knows the hour can read the sun's
// bearing off the deck. The shadow rides in the vis_contents of whatever
// draws the mast (the mast itself on a deck, or the frame it is fitted to), so
// it moves with the ship. Night takes it away. On a frame ship (the mast
// stands on her frame's tile or is fitted to the frame) the shadow is
// drawn just above the deck frames (SUN_MAST_DECK_SHADOW_LAYER): at the
// ground shadow layer the frames, drawn on the same plane, would cover it.
//
// A mast joins the casters the first time it draws itself (update_icon calls
// sun_mast_shadow_update), and every sun phase refreshes them all.
// ============================================================

var/global/list/sun_mast_casters // lazy (GLOBALS RULE)
var/global/list/sun_mast_deck_shadows // lazy: ground shadow = the same shadow drawn over deck frames
var/global/list/sun_mast_tilted_shadows // lazy: "shadow ref|degrees" = that shadow cast by a mast drawn turned that far

// Over a ship's deck frames (2.98), under her masts (2.99).
#define SUN_MAST_DECK_SHADOW_LAYER 2.985

/obj/structure/vehicleparts/movement/sail
	var/tmp/obj/effect/sun_tree_shadow/sun_shadow_shown = null
	var/tmp/atom/movable/sun_shadow_holder = null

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
	var/atom/movable/holder = sun_shadow_drawer()
	var/obj/effect/sun_tree_shadow/want = null
	if (holder && sun_tree_angles)
		want = sun_silhouette_shadow_image(icon, icon_state, sun_tree_angles)
		// Over a deck (a ship's frames or a built hull's planks) it is drawn above the deck, or the deck covers it.
		var/turf/at = get_turf(holder)
		if (want && (holder != src || (locate(/obj/structure/vehicleparts/frame) in at) || (locate(/obj/covers) in at)))
			want = sun_mast_deck_shadow(want)
		// A mast drawn turned with her deck casts its turned outline.
		var/matrix/T = holder.transform
		var/tilt = (T && (T.b || T.d)) ? round(arctan(T.a, T.b)) : 0
		if (want && tilt)
			want = sun_mast_tilted_shadow(want, tilt, icon, icon_state, sun_tree_angles)
	if (want == sun_shadow_shown && holder == sun_shadow_holder)
		return FALSE
	sun_mast_shadow_clear()
	if (want && holder)
		holder.vis_contents += want
		sun_shadow_shown = want
		sun_shadow_holder = holder
	return TRUE

/// Returns the shadow I drawn over a ship's deck frames instead of on the ground under them.
/proc/sun_mast_deck_shadow(obj/effect/sun_tree_shadow/I)
	LAZYINITLIST(sun_mast_deck_shadows)
	var/obj/effect/sun_tree_shadow/D = sun_mast_deck_shadows[I]
	if (!D)
		D = new /obj/effect/sun_tree_shadow(null)
		D.appearance = I.appearance
		D.layer = SUN_MAST_DECK_SHADOW_LAYER
		// Its light pool is an overlay with a layer of its own: raise it with the shadow, or the frames cover it.
		D.overlays.Cut()
		for (var/O in I.overlays)
			var/image/P = new
			P.appearance = O
			P.layer = SUN_MAST_DECK_SHADOW_LAYER
			D.overlays += P
		sun_mast_deck_shadows[I] = D
	return D

/// Returns shadow I (of sprite icon_file/state under the sun angles) as cast by its mast drawn turned tilt degrees clockwise: the outline is turned with the mast, then laid along the sun from the mast's turned foot.
/proc/sun_mast_tilted_shadow(obj/effect/sun_tree_shadow/I, tilt, icon_file, state, list/angles)
	var/key = "\ref[I]|[tilt]"
	LAZYINITLIST(sun_mast_tilted_shadows)
	var/obj/effect/sun_tree_shadow/D = sun_mast_tilted_shadows[key]
	if (!D)
		var/list/fit = sun_silhouette_fit(icon_file, state)
		if (!fit || !angles)
			return I
		var/icon/sheet = icon(icon_file, state, SOUTH, 1)
		// The foot from the sprite's middle, where the mast's turn about its middle takes it.
		var/fx = fit[1] - sheet.Width() / 2
		var/fy = fit[2] - sheet.Height() / 2
		var/tx = fx * cos(tilt) + fy * sin(tilt)
		var/ty = -fx * sin(tilt) + fy * cos(tilt)
		var/matrix/M = matrix()
		M.Turn(tilt)
		// Then the sun lays it down about that foot, as sun_silhouette_shadow_image() does about the square one.
		M.Translate(-tx, -ty)
		M.Scale(1, min(1 / tan(angles[2]), SUN_TREE_SHADOW_MAX))
		M.Turn(angles[1] + 180)
		M.Translate(tx, ty)
		D = new /obj/effect/sun_tree_shadow(null)
		D.appearance = I.appearance
		D.transform = M
		sun_mast_tilted_shadows[key] = D
	return D

/// Takes this mast's shadow off whatever showed it.
/obj/structure/vehicleparts/movement/sail/proc/sun_mast_shadow_clear()
	if (sun_shadow_holder && sun_shadow_shown)
		sun_shadow_holder.vis_contents -= sun_shadow_shown
	sun_shadow_shown = null
	sun_shadow_holder = null

/// Swaps every mast's shadow to the current sun (sun_shadows_phase calls it). Returns masts changed.
/proc/sun_mast_shadows_apply()
	. = 0
	// Turned shadows were cast by the last sun.
	sun_mast_tilted_shadows = null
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
