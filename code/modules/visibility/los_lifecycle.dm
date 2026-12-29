// Client-owned presentation is rebuilt, never persisted or transferred between bodies.
/client/var/tmp/los_enabled = TRUE
/client/var/tmp/los_dirty = TRUE
/client/var/tmp/los_last_policy
/client/var/tmp/los_next_audit = 0
// The tick in which a hull under way moves its parts one by one under this
// viewer: what they see is decided once, when all of her is there. It lapses
// with the tick, so an interrupted move cannot leave it on.
/client/var/tmp/los_held_at = -1
/client/var/tmp/los_last_error
/client/var/tmp/los_camera_radius_x = 0
/client/var/tmp/los_camera_radius_y = 0
/client/var/tmp/los_camera_pan_x = 0
/client/var/tmp/los_camera_pan_y = 0
/client/var/tmp/los_camera_union_until = -1
// Transparent movables that moved in this viewer's range since its last
// publication. Only their own masks can change, so they are re-decided alone.
/client/var/tmp/list/los_pending_movers
// The viewer's turf at its last full publication; a step since then skips
// recording the audit scene.
/client/var/tmp/turf/los_published_turf
// The viewer's eye quadrant offset at its last full publication.
/client/var/tmp/los_published_bucket

// Note a transparent mover for a clean viewer; a long queue falls back to one
// full refresh instead.
/client/proc/los_note_mover(atom/movable/A)
	if(los_dirty)
		return
	if(!los_pending_movers)
		los_pending_movers = list()
	if(los_pending_movers.len >= 64)
		los_pending_movers = null
		los_dirty = TRUE
		return
	los_pending_movers[A] = TRUE

// Re-decide only the queued movers against one fresh capture. FALSE means the
// caller must take the full refresh.
/client/proc/los_refresh_pending_movers(datum/los_context/V)
	var/list/movers = los_pending_movers
	los_pending_movers = null
	if(!los_presenter || los_presenter.retired || los_presenter.dirty)
		return FALSE
	// Skip the capture entirely when every queued mover is invisible to this
	// viewer (for example moving on another storey) or off-turf and carries no
	// existing mask or visible record.
	var/list/active = null
	for(var/atom/movable/mover in movers)
		if(!mover)
			continue
		if(mover.opacity)
			return FALSE
		if(los_presenter.images[mover] || los_presenter.visible_targets[mover] || los_presenter.owns_atom(mover))
			if(!active)
				active = list()
			active += mover
	if(!active)
		return TRUE
	// refresh_targets() refuses a missing capture.
	return los_presenter.refresh_targets(V.capture(TRUE), active)

// animate() changes endpoint vars immediately. Preserve the previous viewport
// and every still-active endpoint until the declared animation finishes. This
// is client-owned so rebuilding the HUD/context cannot drop the in-flight sweep.
/client/proc/los_prepare_camera_pan(target_x, target_y, animation_time, previous_view)
	var/list/old_dimensions = getviewsize(previous_view)
	var/list/new_dimensions = getviewsize(view)
	if(!old_dimensions || old_dimensions.len != 2 || !new_dimensions || new_dimensions.len != 2)
		return
	var/view_x = max(round(old_dimensions[1] / 2), round(new_dimensions[1] / 2))
	var/view_y = max(round(old_dimensions[2] / 2), round(new_dimensions[2] / 2))
	var/pan_x = max(-round(-abs(pixel_x) / 32), -round(-abs(target_x) / 32))
	var/pan_y = max(-round(-abs(pixel_y) / 32), -round(-abs(target_y) / 32))
	if(world.time <= los_camera_union_until)
		// Retain view and pan separately: a new larger viewport also applies
		// to the old pan while interpolation is still crossing that endpoint.
		view_x = max(view_x, los_camera_radius_x - los_camera_pan_x)
		view_y = max(view_y, los_camera_radius_y - los_camera_pan_y)
		pan_x = max(pan_x, los_camera_pan_x)
		pan_y = max(pan_y, los_camera_pan_y)
	los_camera_pan_x = pan_x
	los_camera_pan_y = pan_y
	los_camera_radius_x = view_x + pan_x
	los_camera_radius_y = view_y + pan_y
	// One decisecond margin also covers tick quantization at the endpoint.
	los_camera_union_until = max(los_camera_union_until, world.time + max(0, animation_time) + 1)
	los_dirty = TRUE

// Players can turn the root tree compositor off: it adds several full-screen
// render passes. Trees then use the existing per-tree fallback presentation.
/client/proc/root_tree_compositor_enabled()
#if !CIV13_ROOT_TREE_PRESENTATION
	return FALSE
#else
	// Its planes and relays stay square; a freely turned view draws trees itself.
	if(free_view)
		return FALSE
	if(!prefs)
		return TRUE
	return is_preference_enabled(/datum/client_preference/root_lit_trees)
#endif

/client/proc/set_geometric_los(enabled)
	los_enabled = !!enabled
	if(!los_enabled)
		if(los_context)
			los_context.retire()
		if(root_tree_presenter)
			root_tree_presenter.retire()
		if(los_presenter)
			los_presenter.retire()
	los_dirty = TRUE
	los_last_policy = null
	los_pending_movers = null
	los_published_turf = null
	los_published_bucket = null

// A living human, or an admin ghost that chose to see as a living body
// (Toggle Aghost Sight, admin_spectate.dm), gets line-of-sight presentation.
/proc/los_sight_body(mob/M)
	if(ishuman(M))
		return !istype(M.loc, /obj/structure/descent_craft) // seen from above, no ridge hides anything (landing_party/descent.dm)
	var/mob/observer/ghost/G = M
	return istype(G) && G.admin_body_sight()

/client/proc/reconcile_geometric_los()
	if(los_held_at == world.time)
		los_dirty = TRUE
		return TRUE
	if(!CIV13_GEOMETRIC_LOS_CORE || !los_enabled || !los_sight_body(mob))
		if(los_context)
			los_context.retire()
		los_height_sight_revoke(mob)
		los_last_policy = null
		los_dirty = TRUE
		los_pending_movers = null
		los_published_turf = null
		los_published_bucket = null
		if(water_overlay_uses_los())
			clear_water_overlays()
		return
	if(los_context && (los_context.body != mob || los_context.retired))
		los_context.retire()
		los_last_policy = null
		los_dirty = TRUE
		los_pending_movers = null
	if(!los_context)
		new /datum/los_context(src)
	var/datum/los_context/V = los_context
	if(!V)
		if(water_overlay_uses_los())
			clear_water_overlays()
		return
	// A temporary capture suspension is not an observer/camera exemption.
	// Ordinary saves allow read-only geometry refresh as players still move.
	// World reconstruction/mutation retains denied masks rather than exposing
	// native corner leaks while fresh capture is unavailable.
	if(((persistence_active_operation && persistence_active_operation.kind != "save") || V.mutations.len) && V.eligible())
		if(root_tree_presenter)
			root_tree_presenter.invalidate()
		los_dirty = TRUE
		los_height_sight_revoke(mob)
		if(water_overlay_uses_los())
			clear_water_overlays()
		return
	var/key = V.presentation_key()
	if(!key || !mob.hud_used)
		// Native blindness, observer/camera vision and loading retain their own
		// policy. Never leave stale tree/weather leases on a replaced HUD.
		if(root_tree_presenter)
			root_tree_presenter.retire()
		if(los_presenter)
			los_presenter.retire()
		los_height_sight_revoke(mob)
		los_last_policy = null
		los_dirty = TRUE
		los_pending_movers = null
		if(water_overlay_uses_los())
			clear_water_overlays()
		return
	if(!los_dirty && key == los_last_policy && length(los_pending_movers))
		if(los_refresh_pending_movers(V))
			return TRUE
		los_dirty = TRUE
	if(!los_dirty && key == los_last_policy && world.time < los_next_audit)
		return TRUE
	// Only an unchanged, already published presentation may renew its audit
	// without a refresh; every dirty or policy-changed viewer refreshes.
	var/audit_only = !los_dirty && key == los_last_policy
	var/use_compositor = root_tree_compositor_enabled()
	if(root_tree_presenter && (!use_compositor || !root_tree_presenter.planes_admitted()))
		root_tree_presenter.retire()
	if(!root_tree_presenter && use_compositor)
		new /datum/root_tree_presenter(src, V)
	if(use_compositor && !root_tree_presenter)
		los_last_error = "root compositor admission failed"
		los_dirty = TRUE
		clear_water_overlays()
		return
	if(!los_presenter)
		new /datum/los_presenter(src, V)
	var/datum/los_snapshot/S = V.capture(TRUE)
	if(!S)
		// Deferred viewer publication is safe only with a fresh snapshot.
		if(root_tree_presenter)
			root_tree_presenter.invalidate()
		if(los_presenter)
			los_presenter.invalidate()
		los_height_sight_revoke(mob)
		los_dirty = TRUE
		clear_water_overlays()
		return
	if(audit_only && V.audit_scene_unchanged(S))
		los_next_audit = world.time + 10
		return TRUE
	var/published = TRUE
	if(root_tree_presenter && !root_tree_presenter.refresh(S))
		published = FALSE
	if(los_presenter && !los_presenter.refresh(S))
		published = FALSE
	if(!published)
		los_height_sight_revoke(mob)
		los_dirty = TRUE
		clear_water_overlays()
		return
	los_last_error = null
	los_last_policy = key
	los_dirty = FALSE
	los_pending_movers = null
	V.movement_turf = get_turf(mob)
	V.movement_bucket = los_eye_bucket(mob)
	var/stepped = V.movement_turf != los_published_turf || V.movement_bucket != los_published_bucket
	los_published_turf = V.movement_turf
	los_published_bucket = V.movement_bucket
	// Every atom the viewer cannot see is masked now; only then may BYOND send
	// what lies behind walls it can see over.
	los_height_sight_update(mob, S)
	present_water_overlays(S)
	// Recheck raw opacity/art writers which have no central setter. This is a
	// presentation audit, not an information-release lease: reads capture fresh.
	// The recorded scene lets an unchanged audit skip the presenter refresh.
	// A viewer that just stepped a tile refreshes again on its next step, so
	// recording (a range(view + 6) appearance scan) every step was wasted; the
	// first audit after it stops records once.
	if(stepped)
		V.clear_audit_scene()
	else
		V.record_audit_scene(S)
	los_next_audit = world.time + 10
	return TRUE

// Bullets and shrapnel cross a tile per step and are gone within a second.
// Treating each step as a scene change made every client in range rebuild its
// whole line-of-sight presentation on every bullet step, which was most of the
// server CPU in a firefight. They are still masked on the viewer's next
// refresh, and BYOND's own view never shows a tile the viewer cannot see.
/proc/los_presentation_exempt(atom/A)
	return istype(A, /obj/item/projectile) && !A.opacity

/proc/los_invalidate(atom/changed, possible_opacity = FALSE, viewer_refresh = FALSE)
	if(!CIV13_GEOMETRIC_LOS_CORE || !los_active_contexts)
		return
	if(los_presentation_exempt(changed))
		return
	var/turf/T = get_turf(changed)
	// Null-space HUD/helper retirement has no world neighborhood to invalidate.
	if(!T)
		return
	var/list/affected = list()
	for(var/datum/los_context/V in los_active_contexts)
		var/client/C = V.owner
		if(!C || !V.body)
			continue
		if(changed != V.body && T.z != V.body.z)
			continue
		var/list/radii = V.viewport_radii()
		if(T && changed != V.body && (!radii || abs(T.x-V.body.x) > radii[1]+6 || abs(T.y-V.body.y) > radii[2]+6))
			continue
		if((possible_opacity || changed.opacity) && ishuman(V.body))
			var/mob/living/human/H = V.body
			if(H.looking_up_at && C.eye == H.looking_up_at)
				H.queue_look_up_mask_refresh()
		affected |= V
		// A transparent movable is no blocker: for other viewers only its own
		// mask can change, so it is queued and re-decided alone.
		if(ismovable(changed) && !possible_opacity && !changed.opacity && changed != V.body && C.los_presenter)
			C.los_note_mover(changed)
			continue
		C.los_dirty = TRUE
		if(C.root_tree_presenter)
			C.root_tree_presenter.invalidate(changed, possible_opacity, viewer_refresh)
		if(C.los_presenter)
			C.los_presenter.invalidate(changed, possible_opacity, viewer_refresh)
	return affected

// Transparent player geometry is tile anchored. Before a movement attempt,
// neither its eye nor its target footprint has changed; failed/offset-only
// moves must not withdraw tree images or dirty every nearby viewer.
/proc/los_invalidate_movement(atom/movable/A)
	if(!CIV13_GEOMETRIC_LOS_CORE || !A)
		return
	if(ishuman(A) && !A.opacity)
		var/mob/living/human/H = A
		if(H.client && H.client.los_context && !H.client.los_context.retired && H.client.los_context.body == H && H.client.los_context.owner == H.client)
			return
	// Return the pre-move neighborhood to the call-local movement frame.
	// No atom/client runtime state or cross-move token is retained.
	return los_invalidate(A)

// Called after authoritative movement callbacks, before the movement proc
// returns to a yielding locomotion loop. Native client timing remains tested
// separately; this avoids intentionally waiting for the next process tick.
/proc/los_refresh_moved_viewer(atom/movable/A, force_refresh = FALSE, list/previous_contexts)
	if(!CIV13_GEOMETRIC_LOS_CORE || !A)
		return
	var/turf/previous_turf = null
	var/turf/current_turf = get_turf(A)
	var/tile_changed = FALSE
	if(ishuman(A))
		var/mob/living/human/H = A
		// Release stale previews before admitting the destination LOS frame.
		H.reconcile_laddervision()
		if(H.looking_up_at)
			H.look_up_vision()
		if(H.client && H.client.los_context)
			var/datum/los_context/V = H.client.los_context
			var/turf/T = get_turf(H)
			if(!force_refresh && !H.opacity && !V.retired && V.body == H && V.owner == H.client && T && V.movement_turf == T)
				// Recover an invalidated viewer without dirtying neighboring viewers.
				// A transparent same-turf pulse changes no other viewer's geometry.
				// Crossing an eye quadrant boundary refreshes this viewer only.
				var/bucket = los_eye_bucket(H)
				var/eye_moved = V.movement_bucket != bucket
				V.movement_bucket = bucket
				if((H.client.los_dirty || eye_moved) && !H.client.reconcile_geometric_los())
					if(H.client.root_tree_presenter)
						H.client.root_tree_presenter.invalidate()
					if(H.client.los_presenter)
						H.client.los_presenter.invalidate()
				return
			previous_turf = V.movement_turf
			tile_changed = previous_turf != T
			V.movement_turf = T
			V.movement_bucket = los_eye_bucket(H)
	// Entered handles old/new tile neighborhoods. Blocker offsets still need
	// immediate withdrawal even without a native tile transition. Avoid another
	// post-move withdrawal for transparent viewers; native Entered can already
	// have invalidated their images before this hook.
	var/list/affected = los_invalidate(A, FALSE, !force_refresh)
	if(!affected)
		affected = list()
	if(previous_contexts)
		affected |= previous_contexts
	// Leaving a tile changes geometry only for an opaque mover.
	if(tile_changed && previous_turf && A.opacity)
		affected |= los_invalidate(previous_turf, A.opacity)
	var/mob/M = null
	if(ismob(A))
		M = A
	if(M && M.client && M.client.los_context)
		M.client.los_dirty = TRUE
		if(!M.client.reconcile_geometric_los())
			// Any early admission/capture/publication failure ends the deferred
			// lease, including mutation suspension and unavailable scene leases.
			if(M.client.root_tree_presenter)
				M.client.root_tree_presenter.invalidate()
			if(M.client.los_presenter)
				M.client.los_presenter.invalidate()
	// Reconcile only the old/new neighborhoods invalidated by this move.
	// Unrelated dirty/pending-light clients keep their scheduled refresh.
	if(A.opacity)
		for(var/datum/los_context/blocked_context in affected)
			var/client/blocked_client = blocked_context.owner
			if(blocked_client && blocked_client.los_context == blocked_context && blocked_client.los_dirty)
				blocked_client.reconcile_geometric_los()
	if(!M)
		return
	// A human's target footprint moved too. Refresh nearby other viewers at
	// this tile boundary before returning, so a previously visible character
	// cannot retain a visible image after entering a denied tile. Offset-only
	// pulses never enter this path; opaque actors retain blocker invalidation.
	if(tile_changed && M.client && los_active_contexts)
		for(var/datum/los_context/other_context in los_active_contexts.Copy())
			var/client/C = other_context.owner
			if(!C || C == M.client || !los_movement_affects_context(other_context, previous_turf, current_turf))
				continue
			// A transparent mover changes only its own mask for this viewer.
			if(M.opacity)
				C.los_dirty = TRUE
			else
				C.los_note_mover(M)
			C.reconcile_geometric_los()

/proc/los_movement_affects_context(datum/los_context/V, turf/old_turf, turf/new_turf)
	if(!V || !V.owner || !V.body)
		return FALSE
	var/bz = V.body.z
	var/old_same_z = old_turf && old_turf.z == bz
	var/new_same_z = new_turf && new_turf.z == bz
	if(!old_same_z && !new_same_z)
		return FALSE
	var/list/radii = V.viewport_radii()
	if(!radii)
		return FALSE
	var/bx = V.body.x
	var/by = V.body.y
	var/rx = radii[1] + 6
	var/ry = radii[2] + 6
	if(old_same_z && abs(old_turf.x - bx) <= rx && abs(old_turf.y - by) <= ry)
		return TRUE
	if(new_same_z && abs(new_turf.x - bx) <= rx && abs(new_turf.y - by) <= ry)
		return TRUE
	return FALSE
