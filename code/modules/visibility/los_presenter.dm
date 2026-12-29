// Conservative geometric presentation on top of BYOND's native visibility.
// It never grants gameplay authority. A denied root/tree is owned
// by root_tree_presenter; terrain masking stays below canopies, not on a screen
// plane that would clip an otherwise visible whole tree.
/client/var/tmp/datum/los_presenter/los_presenter

/datum/los_presenter
	should_save = FALSE
	var/client/owner
	var/datum/los_context/context
	var/list/images = list()
	// Image keys map to TRUE for membership checks during refresh.
	var/list/owned_images = list()
	var/list/visible_targets = list()
	var/list/tree_images = list()
	var/list/tree_appearances = list()
	var/retired = FALSE
	var/dirty = TRUE
	var/last_policy
	var/last_refresh = -1
	// What the hull under the viewer carries (los_deck), or null. Her deck is
	// drawn off her tiles, so black laid on the tiles would stand still while
	// she slides over it: the hidden parts of her deck are black themselves.
	var/list/deck

/datum/los_presenter/New(client/C, datum/los_context/V)
	..()
	if(!CIV13_GEOMETRIC_LOS_CORE || !C || !V || C.los_context != V || V.owner != C)
		retired = TRUE
		return
	if(C.los_presenter)
		C.los_presenter.retire()
	owner = C
	context = V
	owner.los_presenter = src
	// A fresh presenter has published nothing; the audit may not skip it.
	context.clear_audit_scene()

// Movement/opacity hooks mark the local viewport dirty. The shared process
// supplies a fresh capture; this owner never starts its own sleeping driver.
/datum/los_presenter/proc/invalidate(atom/changed, possible_opacity = FALSE, viewer_refresh = FALSE)
	if(retired || !owner || !context || !context.body)
		return
	dirty = TRUE
	owner.los_dirty = TRUE
	// Her masks stay as they are until all of the hull has moved (los_held_at).
	if(owner.los_held_at == world.time)
		return
	// Only the non-yielding post-move refresh may retain an unchanged lease.
	// Pre-write invalidation, opaque movers and unknown contexts still withdraw.
	if(viewer_refresh && changed == context.body && !possible_opacity && !changed.opacity)
		return
	// Allowed fallback canopies can span several physical cells. Withdraw
	// their copies conservatively before a blocker or viewer/context change;
	// the ordinary root-footprint filter below cannot cover every owned edge.
	if(!changed || changed == context.body || possible_opacity || changed.opacity)
		for(var/atom/A in tree_images.Copy())
			var/image/tree_mask = hidden_image(A)
			images[A] = tree_mask
			owned_images[tree_mask] = TRUE
			owner.images |= tree_mask
	// Before a blocker write/move, withdraw only content potentially behind
	// that cell. Do not leave previously visible content exposed until the
	// budgeted refresh, and do not shutter unrelated map regions or the HUD.
	if(!changed || (!possible_opacity && !changed.opacity))
		return
	var/turf/cell = get_turf(changed)
	if(!cell || changed == context.body || cell.z != context.body.z)
		return
	// Ground blockers above a cellar/rock gallery or beneath an upstairs floor
	// are skipped by capture(); avoid flickering black masks over those storeys.
	if(ishuman(context.body))
		var/mob/living/human/H = context.body
		if(H.loft_floor && !QDELETED(H.loft_floor) && (H.loft_floor.earth_bound || los_under_own_floor(H, cell)))
			return
	var/ex = context.body.x
	var/ey = context.body.y
	var/cx = cell.x - ex
	var/cy = cell.y - ey
	if(ismovable(changed))
		var/atom/movable/blocker = changed
		cx += blocker.step_x / 32
		cy += blocker.step_y / 32
	// A blocker between two tiles, or on a hull under way, stands elsewhere than its tile says.
	var/on_tile = !deck && cx == cell.x - ex && cy == cell.y - ey
	for(var/atom/A in visible_targets)
		if(!A || !owns_atom(A) || A.z != cell.z)
			continue
		var/tx = A.x - ex
		var/ty = A.y - ey
		if(ismovable(A) && !ishuman(A))
			var/atom/movable/target = A
			tx += target.step_x / 32
			ty += target.step_y / 32
		// A blocker does not conceal content rooted on its own native tile.
		// Step offsets do not change tile ownership; other blockers still mask it.
		if(get_turf(A) == cell)
			continue
		if(los_footprint_hits_cell(0, 0, tx, ty, 0.5, cx, cy))
			// What the refresh would show again at once must not go black until then.
			if(on_tile && still_seen_past(A, tx, ty, cell))
				continue
			var/image/I = hidden_image(A)
			images[A] = I
			if(!owned_images[I])
				owned_images[I] = TRUE
				owner.images |= I
			owner.creature_depth_sight(A, FALSE)

/// Returns whether A, seen until now at (tx, ty) from the viewer's tile, stays in sight with cell blocking it, by the rules of decision_snapshot().
/datum/los_presenter/proc/still_seen_past(atom/A, tx, ty, turf/cell)
	var/ex = los_eye_x(context.body) / 32
	var/ey = los_eye_y(context.body) / 32
	var/cx = cell.x - context.body.x - ex
	var/cy = cell.y - context.body.y - ey
	var/half_size = 0.25
	if(A.opacity)
		half_size = 0
	if(!los_footprint_hits_cell(0, 0, tx - ex, ty - ey, half_size, cx, cy))
		return TRUE
	if((!A.opacity && !los_open_doorway(A, los_upstairs_storey(context.body))) || root_tree_family(A))
		return FALSE
	// A wall, or a doorway in it, is seen from the open ground beside it (opaque_borders_visible()).
	for(var/way in alldirs)
		var/turf/N = get_step(A, way)
		if(!N || N == cell || !visible_targets[N] || images[N] || los_turf_blocks_sight(N))
			continue
		if(!los_footprint_hits_cell(0, 0, N.x - context.body.x - ex, N.y - context.body.y - ey, 0.25, cx, cy))
			return TRUE
	return FALSE

/datum/los_presenter/proc/owns_atom(atom/A)
	if(!A || A.gcDestroyed || A.gc_destroyed)
		return FALSE
	if(A == context.body)
		return FALSE
	// Drawn above what this viewer sees (another storey, a hidden piece): BYOND
	// never sends it to them, so a mask would only cost a decision and an image.
	// see_invisible is part of the policy key, so a change refreshes them all.
	if(A.invisibility > context.body.see_invisible)
		return FALSE
	if(istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright) || istype(A, /obj/screen))
		return FALSE
	if(owner.root_tree_presenter && !owner.root_tree_presenter.retired && owner.root_tree_presenter.scene_active && owner.root_tree_presenter.owns_tree(A))
		return FALSE
	// Drawn above the roofs in a tilted view, whatever its tile is behind.
	if(owner.view_squash != 1 && A.view_overhead())
		return FALSE
	// Only world roots; carried items and HUD appearances retain their normal
	// owner-specific visibility and must not be blanked through their loc chain.
	return isturf(A) || isturf(A.loc)

/datum/los_presenter/proc/hidden_image(atom/A)
	// A newly concealed item immediately loses its viewer-local menu label.
	if (owner && owner.item_pile_images && owner.item_pile_images[A])
		owner.images -= owner.item_pile_images[A]
		owner.item_pile_images -= A
	withdraw_tree_image(A)
	// A turned view's own picture of it would show it again.
	if(owner && owner.free_view)
		owner.free_view.hide_thing(A)
	var/image/I = images[A]
	if(I)
		return I
	I = image(null, A)
	I.override = TRUE
	I.mouse_opacity = 0
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	var/black = isturf(A)
	if(isturf(A))
		// Weather is drawn on the lighting plane, over the turf's own plane,
		// so the black alone would leave rain and snow falling on a tile the
		// viewer cannot see. This piece of the roof mask cuts it away there.
		I.overlays += los_weather_cut()
		if(deck && los_deck_floor(deck, A))
			black = FALSE
	else if(deck && istype(A, /obj/covers) && deck[A])
		black = TRUE
	if(black)
		I.icon = 'icons/turf/areas.dmi'
		I.icon_state = "black"
		lay_black(I, A)
		I.alpha = 255
		I.color = "#000000"
	// A blank override keeps the real atom's interaction identity, but removes
	// its icon and all nested appearances for this viewer only.
	return I

/// Puts the black I of hidden ground A over the weather in the 2.5D view, which draws that on the ground, and else where A itself is drawn.
/datum/los_presenter/proc/lay_black(image/I, atom/A)
	if(owner && owner.weather_on_ground())
		I.plane = GAME_PLANE
		I.layer = GROUND_UNSEEN_LAYER
		I.transform = matrix(33 / 32, 0, 0, 0, 33 / 32, 0) // in a turned view the rain would show between two tiles else
	else
		I.plane = A.plane
		I.layer = A.layer
		I.transform = null

/// Lays the black of all hidden ground again, after the 2.5D view was turned on or off.
/datum/los_presenter/proc/lay_blacks()
	for(var/atom/A in images)
		var/image/I = images[A]
		if(I && I.icon)
			lay_black(I, A)

/// Returns the shared piece of the weather roof mask laid over a hidden tile.
/proc/los_weather_cut()
	var/static/image/cut
	if(!cut)
		cut = image('icons/effects/weather_roof.dmi', icon_state = "roof")
		cut.plane = WEATHER_ROOF_PLANE
		cut.alpha = 255
		cut.color = null
		cut.mouse_opacity = 0
		cut.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	return cut

// Native fallback still needs an allowed per-client copy: /atom inherits
// TILE_BOUND, which would otherwise clip an admitted overhanging canopy.
// Keep the real atom, native light/plane and mouse identity; remove only the
// engine's tile clipping flag. Screen compositor ownership remains separate.
/datum/los_presenter/proc/native_tree_image(atom/A)
	var/image/I = tree_images[A]
	if(I && tree_appearances[A] == A.appearance)
		return I
	I = image(A.appearance, A)
	I.pixel_x = 0
	I.pixel_y = 0
	I.appearance_flags &= ~TILE_BOUND
	I.appearance_flags |= RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	I.override = TRUE
	I.mouse_opacity = A.mouse_opacity
	return I

/datum/los_presenter/proc/withdraw_tree_image(atom/A)
	var/image/I = tree_images[A]
	if(!I)
		return
	if(owner)
		owner.images -= I
	owned_images -= I
	tree_images -= A
	tree_appearances -= A

/datum/los_presenter/proc/refresh(datum/los_snapshot/S)
	if(retired || !owner || owner.los_presenter != src || !context || owner.los_context != context)
		return FALSE
	if(!context.eligible())
		clear_images()
		last_policy = null
		return FALSE
	if(!S)
		S = context.capture(TRUE)
	if(!S || S.policy != context.policy_key())
		invalidate()
		// Keep previous conservative masks while a mutation is in flight. Do not
		// black out the screen or publish a partial fresh geometry decision.
		dirty = TRUE
		return FALSE
	// Masks made for a deck at rest do not fit one under way, nor the reverse.
	if((deck && !S.deck) || (S.deck && !deck))
		images = list()
	deck = S.deck
	var/list/next = list()
	var/list/next_owned = list()
	// Keyed set: membership is checked for every movable in the viewport, so a
	// plain list made each refresh quadratic in the number of visible atoms.
	var/list/next_visible = list()
	var/list/next_trees = list()
	var/list/next_appearances = list()
	var/list/storey_blanked = null
	if(ishuman(context.body))
		var/mob/living/human/H = context.body
		storey_blanked = H.loft_under_blanks
	context.begin_snapshot_pass(S)
	var/body_x = context.body.x
	var/body_y = context.body.y
	// Two extra root tiles cover ordinary non-tree oversized art. Trees have
	// their own appearance-aware discovery and whole-root ownership.
	var/low_x = max(1, body_x-S.radius_x-2)
	var/high_x = min(world.maxx, body_x+S.radius_x+2)
	var/low_y = max(1, body_y-S.radius_y-2)
	var/high_y = min(world.maxy, body_y+S.radius_y+2)
	for(var/cx = low_x, cx <= high_x, cx++)
		for(var/cy = low_y, cy <= high_y, cy++)
			var/turf/T = locate(cx, cy, S.eye_z)
			if(!T)
				continue
			// The water under a wall of a hull under way is hidden with what lies
			// beyond: the wall slides off it by up to half a tile.
			if(context.decision_snapshot(T, S, "visual") == LOS_DENY || (deck && los_deck_walled(deck, T)))
				var/image/turf_mask = hidden_image(T)
				next[T] = turf_mask
				next_owned[turf_mask] = TRUE
			else
				next_visible[T] = TRUE
			for(var/atom/movable/A in T) // any storey: every storey the client may draw is masked
				// Native contents repeats atoms whose bounds overlap turfs.
				if(next_visible[A] || next[A])
					continue
				if(!owns_atom(A))
					continue
				var/visual_operation = A.opacity && root_tree_family(A) ? "visual_tree" : "visual"
				if(context.decision_snapshot(A, S, visual_operation) == LOS_DENY)
					var/image/atom_mask = hidden_image(A)
					next[A] = atom_mask
					next_owned[atom_mask] = TRUE
				else
					next_visible[A] = TRUE
					if(visual_operation == "visual_tree" && !(storey_blanked && storey_blanked[A]) && !(owner.free_view && owner.free_view.shown[A]))
						var/image/tree_image = native_tree_image(A)
						next_trees[A] = tree_image
						next_appearances[A] = A.appearance
						next_owned[tree_image] = TRUE
	// Without an active root compositor (player opt-out or fallback), opaque
	// trees rooted outside the ring above can still overhang the view. Match
	// the compositor's radius + 6 discovery for those roots only, so their
	// canopy keeps its unclipped copy or mask.
	if(!owner.root_tree_presenter || !owner.root_tree_presenter.scene_active)
		var/edge_low_x = max(1, body_x-S.radius_x-6)
		var/edge_high_x = min(world.maxx, body_x+S.radius_x+6)
		var/edge_low_y = max(1, body_y-S.radius_y-6)
		var/edge_high_y = min(world.maxy, body_y+S.radius_y+6)
		for(var/cx = edge_low_x, cx <= edge_high_x, cx++)
			var/inside_core_x = cx >= low_x && cx <= high_x
			for(var/cy = edge_low_y, cy <= edge_high_y, cy++)
				if(inside_core_x && cy >= low_y && cy <= high_y)
					continue
				var/turf/T = locate(cx, cy, S.eye_z)
				if(!T)
					continue
				for(var/atom/movable/A in T) // any storey: every storey the client may draw is masked
					if(!A.opacity || !root_tree_family(A) || next_visible[A] || next[A] || !owns_atom(A))
						continue
					if(context.decision_snapshot(A, S, "visual_tree") == LOS_DENY)
						var/image/edge_mask = hidden_image(A)
						next[A] = edge_mask
						next_owned[edge_mask] = TRUE
					else
						next_visible[A] = TRUE
						if((storey_blanked && storey_blanked[A]) || (owner.free_view && owner.free_view.shown[A]))
							continue
						var/image/edge_tree = native_tree_image(A)
						next_trees[A] = edge_tree
						next_appearances[A] = A.appearance
						next_owned[edge_tree] = TRUE
	context.end_snapshot_pass()
	if(S.policy != context.policy_key() || S.revision != context.revision)
		invalidate()
		dirty = TRUE
		return FALSE
	// This non-sleeping publication removes stale masks and adds only changed
	// ones. Existing image identities are reused instead of resent each tick.
	// Both ownership lists are keyed sets, so membership needs no list scan.
	var/list/stale_images = null
	for(var/I in owned_images)
		if(!next_owned[I])
			if(!stale_images)
				stale_images = list()
			stale_images += I
	var/list/new_images = null
	for(var/I in next_owned)
		if(!owned_images[I])
			if(!new_images)
				new_images = list()
			new_images += I
	if(stale_images)
		owner.images -= stale_images
	if(new_images)
		owner.images |= new_images
	visible_targets = next_visible
	images = next
	tree_images = next_trees
	tree_appearances = next_appearances
	owned_images = next_owned
	last_policy = S.policy
	last_refresh = world.time
	dirty = FALSE
	for(var/image/I in new_images)
		if(images[I.loc] == I)
			owner.creature_depth_sight(I.loc, FALSE)
	// What just came into sight is drawn turned from its first frame.
	for(var/image/I in stale_images)
		if(!images[I.loc])
			owner.creature_depth_sight(I.loc, TRUE)
			if(ishuman(I.loc))
				var/mob/living/human/H = I.loc
				H.limbs_revealed()
			if(owner.free_view)
				owner.free_view.show_thing(I.loc)
	if(stale_images && owner.free_view)
		var/datum/free_view/civ13/V = owner.free_view
		V.ground_light_look() // so are the floors that a lamp lights
	return TRUE

// Re-decide only these atoms against a fresh capture: transparent movers,
// which block nothing, so no other atom's verdict can have changed. Same
// region and rules as refresh(); FALSE asks for the full refresh instead.
/datum/los_presenter/proc/refresh_targets(datum/los_snapshot/S, list/targets)
	if(retired || dirty || !last_policy || !owner || owner.los_presenter != src || !context || owner.los_context != context || !context.eligible())
		return FALSE
	if(!S || S.policy != context.policy_key())
		return FALSE
	var/min_x = context.body.x - S.radius_x - 2
	var/max_x = context.body.x + S.radius_x + 2
	var/min_y = context.body.y - S.radius_y - 2
	var/max_y = context.body.y + S.radius_y + 2
	context.begin_snapshot_pass(S)
	for(var/atom/movable/A in targets)
		if(A.opacity)
			context.end_snapshot_pass()
			return FALSE
		var/turf/T = A.loc
		var/inside = owns_atom(A) && isturf(T) && T.z == S.eye_z && T.x >= min_x && T.x <= max_x && T.y >= min_y && T.y <= max_y
		var/image/old = images[A]
		if(inside && context.decision_snapshot(A, S, "visual") == LOS_DENY)
			var/image/mask = hidden_image(A)
			images[A] = mask
			owned_images[mask] = TRUE
			owner.images |= mask
			owner.creature_depth_sight(A, FALSE)
			visible_targets -= A
			continue
		if(old)
			owner.images -= old
			owned_images -= old
			images -= A
			owner.creature_depth_sight(A, TRUE)
			if(ishuman(A))
				var/mob/living/human/H = A
				H.limbs_revealed()
			if(owner.free_view)
				owner.free_view.show_thing(A)
		if(inside)
			visible_targets[A] = TRUE
		else
			visible_targets -= A
	context.end_snapshot_pass()
	if(S.policy != context.policy_key() || S.revision != context.revision)
		invalidate()
		dirty = TRUE
		return FALSE
	return TRUE

/datum/los_presenter/proc/clear_images()
	if(owner)
		owner.images -= owned_images
		for(var/atom/A in images)
			owner.creature_depth_sight(A, TRUE)
			if(ishuman(A))
				var/mob/living/human/H = A
				H.limbs_revealed()
			if(owner.free_view)
				owner.free_view.show_thing(A)
	images.Cut()
	tree_images.Cut()
	tree_appearances.Cut()
	visible_targets.Cut()
	owned_images.Cut()
	dirty = TRUE

/datum/los_presenter/proc/retire()
	if(retired)
		return
	retired = TRUE
	clear_images()
	if(owner && owner.los_presenter == src)
		owner.los_presenter = null
	// The replacement presenter must publish before any audit skip.
	if(context)
		context.clear_audit_scene()
	owner = null
	context = null

/datum/los_presenter/Destroy()
	retire()
	return ..()
