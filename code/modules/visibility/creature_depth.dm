// Per-screen creature depth (plan: "Per-screen creature depth plan", Val 2026-12-20).
//
// Dream Seeker draws everything on one layer and plane in world-row order,
// south row last, whatever way the client's map is turned (client.dir). That
// is right north-up, where the south row is the nearest one, but wrong on a
// turned camera (sea_view.dm turns the map under a vessel or vehicle): there a
// creature farther away could be drawn over a nearer one. Layers belong to the
// atom, so one creature can't sit at a different layer for each player.
//
// So creatures near a player whose map is turned stop drawing themselves
// (render_target starting with "*") and every player near them sees them
// through an image instead: a plain image whose render_source is that target,
// so overlays, animation, glide and offsets follow live, layered by depth for
// that player's turn (the row or column nearer the bottom of their screen
// draws later). North-up players get the north image, which keeps the order
// they had. Away from turned players creatures draw themselves as before, so a
// world nobody turns in pays nothing.
//
// Dream Seeker 516 checks (tests/probe_support/depth_image_check.py): an
// override image of the creature's own render_target draws nothing, and so do
// vis_contents holders under a blank override; the "*" target with a plain
// image draws live and in depth order. The image must reset colour, alpha and
// transform, or a tinted creature is tinted twice. A creature's overlays
// (clothes, a rider's gear) sort at the creature's own layer, apart from the
// image, unless that layer is FLOAT_LAYER: so a hidden creature's own layer is
// FLOAT_LAYER and its real one is kept in creature_depth_layer_kept. Read a
// layer that may be a creature's with creature_depth_true_layer(). Saves and
// appearance copies (squad camera, orbit rider) undo the hiding.
//
// The images stay on the creature's plane, in a narrow band around MOB_LAYER
// (CREATURE_DEPTH_STEP per row, wrapping every CREATURE_DEPTH_WRAP rows, far
// more than a screen), so they still draw under anything above MOB_LAYER and
// over anything under it. A creature's own layer offset (lying, riding) is
// kept inside its row. Each creature has at most one image per direction,
// shared by every player on that turn. An image is drawn only where its
// creature is visible to the player, so sight, darkness and invisibility work
// as before; creatures the storey filter blanks for a player get no image.
//
// Only living mobs on the map. Big objects (carts, frames, statues) join in a
// later phase (Val 2026-12-20).

#define CREATURE_DEPTH_STEP 0.0002
#define CREATURE_DEPTH_SUBLAYER 0.004
#define CREATURE_DEPTH_WRAP 64
/// Tiles past the edge of the view that are already covered, so a creature walking in has its image before it shows.
#define CREATURE_DEPTH_MARGIN 3
/// Creatures whose own layer is further than this from MOB_LAYER (flying insects, hidden snakes) keep their own layer.
#define CREATURE_DEPTH_BAND 0.05

/// Direction ("[dir]") = image of this mob for players whose map is turned that way, made on first use.
/mob/var/tmp/list/creature_depth_images = null
/// TRUE while this mob is drawn only through depth images.
/mob/var/tmp/creature_depth_hidden = FALSE
/// This mob's real layer while it is hidden (its own layer is FLOAT_LAYER then).
/mob/var/tmp/creature_depth_layer_kept = MOB_LAYER
/// Mob = the image of it this client shows.
/client/var/tmp/list/creature_depth_shown = null

/// Returns how near the bottom of a screen turned to d the row or column of A is: larger is nearer.
/proc/creature_depth_key(atom/A, d)
	switch (d)
		if (SOUTH)
			return A.y
		if (EAST)
			return -A.x
		if (WEST)
			return A.x
	return -A.y

/// Returns A's layer, the real one for a creature drawn through depth images.
/proc/creature_depth_true_layer(atom/A)
	if (!A)
		return 0
	if (ismob(A))
		var/mob/M = A
		if (M.creature_depth_hidden && M.layer == FLOAT_LAYER)
			return M.creature_depth_layer_kept
	return A.layer

/// Returns the layer A's depth image takes on a screen turned to d.
/proc/creature_depth_layer(atom/A, d)
	var/key = ((creature_depth_key(A, d) % CREATURE_DEPTH_WRAP) + CREATURE_DEPTH_WRAP) % CREATURE_DEPTH_WRAP
	return MOB_LAYER + (key - CREATURE_DEPTH_WRAP / 2) * CREATURE_DEPTH_STEP + (creature_depth_true_layer(A) - MOB_LAYER) * CREATURE_DEPTH_SUBLAYER

/// Returns TRUE when M can be drawn through depth images.
/proc/creature_depth_fits(mob/living/M)
	if (QDELETED(M) || !isturf(M.loc) || M.plane != GAME_PLANE || !M.icon)
		return FALSE
	// Something else already draws this mob through a render target, or shows it to the storey above.
	if ((M.render_target && !M.creature_depth_hidden) || M.open_air_proxy)
		return FALSE
	return abs(creature_depth_true_layer(M) - MOB_LAYER) <= CREATURE_DEPTH_BAND

/// Returns how many tiles around its eye this client must cover.
/client/proc/creature_depth_radius()
	var/list/size = getviewsize(view)
	return max(round(size[1] / 2), round(size[2] / 2)) + CREATURE_DEPTH_MARGIN

/// Returns the turf this client's view is centred on, or null.
/client/proc/creature_depth_centre()
	return eye ? get_turf(eye) : null

/// Returns this mob's depth image for direction d, with its layer brought up to date.
/mob/proc/creature_depth_image(d)
	var/key = "[d]"
	var/image/I = creature_depth_images ? creature_depth_images[key] : null
	if (!I)
		I = image(null, src)
		I.render_source = render_target
		// An image on an atom inherits its colour, alpha and transform like an overlay, but the target already has them.
		I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | KEEP_TOGETHER
		LAZYSET(creature_depth_images, key, I)
	if (I.plane != plane)
		I.plane = plane
	var/want = creature_depth_layer(src, d)
	if (I.layer != want)
		I.layer = want
	return I

/// Stops this mob drawing itself; only depth images show it from now on. Called again each pass to take up a layer game code set meanwhile.
/mob/proc/creature_depth_hide()
	if (layer != FLOAT_LAYER)
		creature_depth_layer_kept = layer
		layer = FLOAT_LAYER
	if (creature_depth_hidden)
		return
	creature_depth_hidden = TRUE
	render_target = "*creature-\ref[src]"

/// Sets this mob's layer, keeping it aside while the mob is drawn through depth images. Use it for layers set every tick, so overlays don't come apart until the next pass.
/mob/proc/creature_depth_set_layer(value)
	if (creature_depth_hidden && layer == FLOAT_LAYER)
		creature_depth_layer_kept = value
	else if (layer != value)
		layer = value

/// Lets this mob draw itself again and takes its depth images off every client.
/mob/proc/creature_depth_show()
	if (creature_depth_images)
		for (var/client/C in clients)
			if (C.creature_depth_shown && C.creature_depth_shown[src])
				C.images -= C.creature_depth_shown[src]
				C.creature_depth_shown -= src
				if (!C.creature_depth_shown.len)
					C.creature_depth_shown = null
		creature_depth_images = null
	if (creature_depth_hidden)
		creature_depth_hidden = FALSE
		render_target = null
		if (layer == FLOAT_LAYER)
			layer = creature_depth_layer_kept

// A save keeps the creature as it draws itself; the next pass hides it again.
/mob/before_save()
	. = ..()
	creature_depth_show()

/// Takes every depth image off this client.
/client/proc/creature_depth_clear()
	if (!creature_depth_shown)
		return
	for (var/mob/M in creature_depth_shown)
		images -= creature_depth_shown[M]
	creature_depth_shown = null

/// Gives this client the depth image of every hidden creature around its eye, for its turn, and drops the rest.
/client/proc/creature_depth_refresh()
	var/turf/centre = creature_depth_centre()
	if (!mob || !centre)
		creature_depth_clear()
		return
	var/d = dir
	// What the storey filter blanks for this player stays out of sight.
	var/list/blanked = null
	if (ishuman(mob))
		var/mob/living/human/H = mob
		blanked = H.loft_under_blanks
	var/list/want = list()
	for (var/mob/living/L in range(creature_depth_radius(), centre))
		if (L.creature_depth_hidden && !(blanked && blanked[L]))
			want[L] = L.creature_depth_image(d)
	if (creature_depth_shown)
		for (var/mob/M in creature_depth_shown)
			if (want[M] != creature_depth_shown[M])
				images -= creature_depth_shown[M]
	for (var/mob/M in want)
		if (!creature_depth_shown || creature_depth_shown[M] != want[M])
			images += want[M]
	creature_depth_shown = want.len ? want : null

/// One pass for the whole world: hides the creatures near players whose map is turned, shows the rest, and brings every nearby player's images up to date. Called by /process/creature_depth.
/proc/creature_depth_update(list/hidden)
	// Creatures near a turned player.
	var/list/near = list()
	for (var/client/C in clients)
		if (C.dir == NORTH || !C.mob)
			continue
		var/turf/centre = C.creature_depth_centre()
		if (!centre)
			continue
		for (var/mob/living/L in range(C.creature_depth_radius(), centre))
			if (creature_depth_fits(L))
				near[L] = TRUE
	// The ones that no longer qualify draw themselves again; their images go in the same tick.
	for (var/mob/M in hidden)
		if (!near[M] || QDELETED(M))
			hidden -= M
			if (!QDELETED(M))
				M.creature_depth_show()
	for (var/mob/M in near)
		hidden[M] = TRUE
		M.creature_depth_hide()
	// Everyone who can see a hidden creature needs its image, north-up players too.
	for (var/client/C in clients)
		if (!hidden.len)
			C.creature_depth_clear()
		else if (C.dir != NORTH || C.creature_depth_shown || C.creature_depth_sees_any(hidden))
			C.creature_depth_refresh()

/// Returns TRUE when a hidden creature is within this client's reach.
/client/proc/creature_depth_sees_any(list/hidden)
	var/turf/centre = creature_depth_centre()
	if (!centre)
		return FALSE
	var/radius = creature_depth_radius()
	for (var/mob/M in hidden)
		if (M.z == centre.z && get_dist(M, centre) <= radius)
			return TRUE
	return FALSE

#undef CREATURE_DEPTH_STEP
#undef CREATURE_DEPTH_SUBLAYER
#undef CREATURE_DEPTH_WRAP
#undef CREATURE_DEPTH_MARGIN
#undef CREATURE_DEPTH_BAND
