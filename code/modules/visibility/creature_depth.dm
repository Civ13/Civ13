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
#define CREATURE_DEPTH_INSIDE 0.2 // of a row, for where in its tile a creature stands
#define CREATURE_DEPTH_WRAP 64
/// Tiles past the edge of the view that are already covered, so a creature walking in has its image before it shows.
#define CREATURE_DEPTH_MARGIN 3
/// Creatures whose own layer is further than this from MOB_LAYER (flying insects, hidden snakes) keep their own layer.
#define CREATURE_DEPTH_BAND 0.05

/// Direction as text = image of this mob for players whose map is turned that way, made on first use.
/mob/var/tmp/list/creature_depth_images = null
/// TRUE while this mob is drawn only through depth images.
/mob/var/tmp/creature_depth_hidden = FALSE
/// TRUE while it is hidden if its clothes are not usually drawn in one piece with it: a view turned part way turns the piece, and clothes left out of it would lean.
/mob/var/tmp/creature_depth_loose = FALSE
/// TRUE if the mob was drawn in one piece before its moving limbs came, and is again once they are gone.
/mob/var/tmp/limbs_grouped = FALSE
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

/// Returns how much of a tile nearer the bottom of a screen turned to d creature A stands than the middle of its own, small enough to stay in its row.
/proc/creature_depth_inside(atom/movable/A, d)
	switch (d)
		if (SOUTH)
			. = A.step_y
		if (EAST)
			. = -A.step_x
		if (WEST)
			. = A.step_x
		else
			. = -A.step_y
	return clamp(. / 32, -1, 1) * CREATURE_DEPTH_INSIDE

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
	return creature_depth_layer_at(A, creature_depth_key(A, d)) + creature_depth_inside(A, d) * CREATURE_DEPTH_STEP

/// Returns the layer A's depth image takes for a depth of depth tiles down the screen, whole or not.
/proc/creature_depth_layer_at(atom/A, depth)
	var/key = ((depth %% CREATURE_DEPTH_WRAP) + CREATURE_DEPTH_WRAP) %% CREATURE_DEPTH_WRAP
	var/own = creature_depth_true_layer(A)
	var/band = creature_depth_band(own)
	return band + (key - CREATURE_DEPTH_WRAP / 2) * CREATURE_DEPTH_STEP + (own - band) * CREATURE_DEPTH_SUBLAYER

/// Returns the layer around which creatures on layer own are ordered: people up on a storey are over its floor, those on top of a vehicle over that, everyone else on the ground.
/proc/creature_depth_band(own)
	if (abs(own - LOFT_WALKER_LAYER) <= CREATURE_DEPTH_BAND)
		return LOFT_WALKER_LAYER
	return abs(own - VEHICLE_DECK_LAYER) <= CREATURE_DEPTH_BAND ? VEHICLE_DECK_LAYER : MOB_LAYER

/// Returns TRUE when M can be drawn through depth images.
/proc/creature_depth_fits(mob/living/M)
	if (QDELETED(M) || !isturf(M.loc) || M.plane != GAME_PLANE || !M.icon)
		return FALSE
	// Something else already draws this mob through a render target, or shows it to the storey above.
	if ((M.render_target && !M.creature_depth_hidden) || M.open_air_proxy)
		return FALSE
	var/own = creature_depth_true_layer(M)
	return abs(own - creature_depth_band(own)) <= CREATURE_DEPTH_BAND

/// Returns how many tiles around its eye this client must cover.
/client/proc/creature_depth_radius()
	var/list/size = getviewsize(view)
	return max(round(size[1] / 2), round(size[2] / 2)) + CREATURE_DEPTH_MARGIN

/// Returns the turf this client's view is centred on, or null.
/client/proc/creature_depth_centre()
	return eye ? get_turf(eye) : null

/// Returns the direction at the top of this client's screen, to the nearest quarter.
/client/proc/creature_depth_top()
	return free_view ? angle2dir(free_view.quarter) : dir

/// Returns the hidden picture this mob is drawn to while depth images show it, as players see it who have d at the top of their screen.
/mob/proc/creature_depth_source(d = NORTH)
	return render_target

/// Points every depth image of this hidden mob that a player sees at the picture it is drawn to now.
/mob/proc/creature_depth_retarget()
	if (!creature_depth_hidden)
		return
	for (var/client/C in clients)
		var/image/I = C.creature_depth_shown ? C.creature_depth_shown[src] : null
		if (I && C.free_view)
			C.free_view.aim_person(src, I)
		else if (I)
			creature_depth_aim(I, C.creature_depth_top())

/// Points depth image I of this hidden mob at the picture for a screen with d at the top.
/mob/proc/creature_depth_aim(image/I, d)
	var/source = creature_depth_source(d)
	if (I.render_source != source)
		I.render_source = source

/// Returns a new live picture of this hidden mob, for one player or for every player turned the same way.
/mob/proc/creature_depth_picture(d)
	var/image/I = image(null, src)
	I.render_source = creature_depth_source(d)
	// An image on an atom inherits its colour, alpha and transform like an overlay, but the target already has them.
	// The mob is kept in one piece (creature_depth_hide()), and the picture apart from it, or it would be drawn into its own source.
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | KEEP_TOGETHER | KEEP_APART
	I.overlays += creature_depth_after()
	return I

/// Returns an empty picture to draw right after a depth image, so that a coloured one never is the last: the client then keeps hold of the target, and the next time its map changes size it loses every plane master (Direct3D 9 can't be reset while one is held).
/proc/creature_depth_after()
	var/static/mutable_appearance/after = null
	if (!after)
		after = new
		after.icon = 'icons/effects/effects.dmi'
		after.icon_state = "nothing"
		after.plane = FLOAT_PLANE
		after.layer = FLOAT_LAYER
		after.appearance_flags = KEEP_APART
		after.mouse_opacity = 0
	return after

/// Returns this mob's depth image for direction d, with its layer brought up to date.
/mob/proc/creature_depth_image(d)
	var/key = "[d]"
	var/image/I = creature_depth_images ? creature_depth_images[key] : null
	if (!I)
		I = creature_depth_picture(d)
		LAZYSET(creature_depth_images, key, I)
	else
		creature_depth_aim(I, d)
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
	creature_depth_loose = !(appearance_flags & KEEP_TOGETHER)
	appearance_flags |= KEEP_TOGETHER
	creature_depth_hid()

/// Called when this mob has just begun to be drawn through depth images, or has just stopped.
/mob/proc/creature_depth_hid()
	return

/// Sets this mob's layer, keeping it aside while the mob is drawn through depth images. Use it for layers set every tick, so overlays don't come apart until the next pass.
/mob/proc/creature_depth_set_layer(value)
	if (creature_depth_hidden && layer == FLOAT_LAYER)
		creature_depth_layer_kept = value
	else if (layer != value)
		layer = value

/// Sets whether this mob and its overlays are drawn in one piece. While depth images show it they always are, so then it only counts afterwards.
/mob/proc/creature_depth_keep_together(together)
	if (creature_depth_hidden)
		creature_depth_loose = !together
	else if (limb_rig)
		limbs_grouped = together // for when the moving limbs are gone (dancing.dm)
	else if (together)
		appearance_flags |= KEEP_TOGETHER
	else
		appearance_flags &= ~KEEP_TOGETHER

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
		if (creature_depth_loose)
			appearance_flags &= ~KEEP_TOGETHER
		if (layer == FLOAT_LAYER)
			layer = creature_depth_layer_kept
		creature_depth_hid()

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
/client/proc/creature_depth_refresh(list/near_mobs = null)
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
	var/list/candidates = near_mobs
	if (!candidates)
		candidates = list()
		for (var/mob/living/L in range(creature_depth_radius(), centre))
			candidates += L
	for (var/mob/living/L as anything in candidates)
		if (L.creature_depth_hidden && (!(blanked && blanked[L]) || free_view?.creature_leaves(L)))
			if (free_view && free_view.frustum_active && L != mob && !free_view.creature_leaves(L))
				var/extra_bot = max(0, civ_storey_fast(L)) * TILT_STOREY / (32 * view_squash) + 2
				if (!free_view.frustum_in(L.x, L.y, extra_bot))
					L.limbs_left_between(ckey)
					continue
			want[L] = free_view ? free_view.creature_picture(L) : L.creature_depth_image(d)
	var/list/gone = null
	if (creature_depth_shown)
		for (var/mob/M in creature_depth_shown)
			if (want[M] != creature_depth_shown[M])
				LAZYADD(gone, creature_depth_shown[M])
	var/list/fresh = null
	var/list/unseen = los_presenter?.images
	for (var/mob/M in want)
		if ((!creature_depth_shown || creature_depth_shown[M] != want[M]) && !unseen?[M])
			LAZYADD(fresh, want[M]) // else it comes when they do (creature_depth_sight())
	if (gone)
		images -= gone
	if (fresh)
		images += fresh
	if (free_view)
		for (var/mob/M in free_view.creatures)
			if (!want[M])
				free_view.creatures -= M
	creature_depth_shown = want.len ? want : null

/// Gives this client the picture it has of creature A as A comes into sight, or takes it away: moving limbs draw apart from the body that line of sight blanks, and would show through walls.
/client/proc/creature_depth_sight(atom/A, seen)
	var/image/I = creature_depth_shown?[A]
	if (!I)
		return
	if (seen)
		images |= I
	else
		images -= I

var/global/list/creature_depth_hidden_list = null // lazy: mob = TRUE for every creature drawn only through depth images now

/// Returns the list of creatures drawn only through depth images now.
/proc/creature_depth_hidden_mobs()
	LAZYINITLIST(creature_depth_hidden_list)
	return creature_depth_hidden_list

/// One pass for the whole world: hides the creatures near players whose map is turned, shows the rest, and brings every nearby player's images up to date. Called by /process/creature_depth.
/proc/creature_depth_update(list/hidden = creature_depth_hidden_mobs())
	// Creatures near a turned player.
	var/list/near = list()
	var/list/by_client = list()
	for (var/client/C in clients)
		if (!C.view_turned() || !C.mob)
			continue
		var/turf/centre = C.creature_depth_centre()
		if (!centre)
			continue
		var/list/seen = list()
		for (var/mob/living/L in range(C.creature_depth_radius(), centre))
			if (creature_depth_fits(L))
				near[L] = TRUE
				seen += L
		by_client[C] = seen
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
		else if (by_client[C])
			C.creature_depth_refresh(by_client[C])
		else if (C.view_turned() || C.creature_depth_shown || C.creature_depth_sees_any(hidden))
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
#undef CREATURE_DEPTH_INSIDE
#undef CREATURE_DEPTH_MARGIN
#undef CREATURE_DEPTH_BAND
