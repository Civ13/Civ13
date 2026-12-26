// Civ13's answers to the shared core (core/datums/hooks.dm), which asks the game through one datum.
/datum/core_hooks/civ13

// Set while globals initialise: map objects are made, and may be qdel()d, before /world/New().
var/global/civ13_core_hooks_set = civ13_core_hooks_choose()

/proc/civ13_core_hooks_choose()
	core_hook_type = /datum/core_hooks/civ13
	world_topic_router_type = /datum/world_topic_router/civ13
	host_countdown_type = /datum/host_countdown/civ13
	serverdata_writer_type = /datum/serverdata_writer/civ13
	chat_translator_type = /datum/chat_translator/civ13
	mfd_frame_type = /datum/mfd_frame/civ13
	discord_bridge_type = /datum/discord_bridge/civ13
	discord_link_type = /datum/discord_link/civ13
	discord_tickets_type = /datum/discord_tickets/civ13
	discord_voice_type = /datum/discord_voice/civ13
	discord_activity_type = /datum/discord_activity/civ13
	launcher_presence_type = /datum/launcher_presence/civ13
	player_help_type = /datum/player_help/civ13
	region_directory_type = /datum/shard_group
	return TRUE

/datum/core_hooks/civ13/world_id()
	return game_id || "w"

/datum/core_hooks/civ13/log_core(message)
	if (!diary) // the region group reads its settings before the logs are open
		world.log << message
		return
	log_game(message)

/datum/core_hooks/civ13/tell(target, message)
	to_chat(target, SPAN_NOTICE(message))

/datum/core_hooks/civ13/caught_error(exception/E, where)
	if (!istype(E))
		return ..()
	log_game("[where] failed; the error follows.")
	world.Error(E)

/datum/core_hooks/civ13/alert_staff(message)
	log_game(message)
	message_admins(html_encode(message))

// ---------------------------------------------------------------- saving

/datum/core_hooks/civ13/load_in_progress()
	return persistence_load_holds_life()

/datum/core_hooks/civ13/save_in_progress()
	return persistence_save_active()

/datum/core_hooks/civ13/persistence_scratch_dir()
	return config ? config.persistence_scratch_dir : null

// ---------------------------------------------------------------- HTTP to host helpers

/datum/core_hooks/civ13/http_post(url, body, list/headers)
	return core_http_request(RUSTG_HTTP_METHOD_POST, url, body, headers)

/datum/core_hooks/civ13/http_get(url, list/headers)
	// Each helper counts on its own, so one that hangs never holds up the others.
	var/list/parts = splittext(url, "/")
	return core_http_request(RUSTG_HTTP_METHOD_GET, url, "", headers, service = parts.len > 2 ? parts[3] : "other")

/datum/core_hooks/civ13/http_request(method, url, body = "", list/headers = null)
	return core_http_request(method, url, body, headers)

/// One HTTP request through the shared core HTTP client. Returns the body as text, or null when it
/// could not be sent, did not answer within ticks deciseconds or answered with an error status.
/// service names who is asked. Sleeps.
/proc/core_http_request(method, url, body = "", list/headers = null, ticks = 50, service = "other")
	return core_http_client().request(method, url, body, headers, ticks, service)

// ---------------------------------------------------------------- destroying things (code/processes/garbage.dm)

/datum/core_hooks/civ13/qdel_destroy(datum/D, force)
	return garbage_destroy(D, force)

/datum/core_hooks/civ13/qdel_finish(datum/D, hint)
	garbage_finish(D, hint)

// ---------------------------------------------------------------- storeys (code/modules/multiz/loft_storeys.dm)

/datum/core_hooks/civ13/storeys_in_use()
	return length(loft_pieces) || storey_things_laid || aloft_any()

/datum/core_hooks/civ13/storey_of(atom/movable/A)
	return civ_storey_of(A)

/datum/core_hooks/civ13/storey_range(turf/T)
	var/low = 0
	var/high = 0
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L))
			low = min(low, L.storey)
			high = max(high, L.storey)
	return list(low, high)

// The floor of the upper storey is the barrier: a loft piece of storey s + 1 for s >= 0, the
// crawlspace piece itself (its floorboards) for s < 0.
/datum/core_hooks/civ13/storey_floor_between(turf/T, storey)
	return length(loft_pieces) && loft_at(T, storey >= 0 ? storey + 1 : storey) ? TRUE : FALSE

// Stairs belong to both ends, and a trapdoor over stairs is in reach of whoever stands on them (storey_trapdoors.dm).
/datum/core_hooks/civ13/storey_connector(atom/A, atom/other)
	return istype(A, /obj/structure/loft_stairs) || storey_trapdoor_reach(A, other)

// ---------------------------------------------------------------- moving limbs (code/game/mob/living/carbon/human/dance_views.dm)

/datum/core_hooks/civ13/limb_active_quarters()
	return dance_active_quarters()

/datum/core_hooks/civ13/limb_tracks_watched()
	return agent_control && world.time < agent_control.discord_watched_until

/datum/core_hooks/civ13/limb_view_watched(atom/movable/V)
	if (!V?.render_target)
		return FALSE
	var/mob/who = null
	if (istype(V, /obj/effect/limb_between))
		var/obj/effect/limb_between/B = V
		who = B.main?.owner
	else if (istype(V, /obj/effect/limb_rig))
		var/obj/effect/limb_rig/R = V
		who = R.owner
	if (!who)
		return FALSE
	var/want = V.render_target
	for (var/client/C as anything in clients)
		var/datum/free_view/FV = C.free_view
		if (FV && FV.person_sources[who] == want)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- turned / 2.5D free view & creature depth (core/modules/free_view/)

/datum/core_hooks/civ13/free_view_clients()
	return clients

/datum/core_hooks/civ13/free_view_game_plane()
	return GAME_PLANE

/datum/core_hooks/civ13/free_view_hud_plane()
	return HUD_PLANE

/datum/core_hooks/civ13/free_view_tilt_plane()
	return TILT_PLANE

/datum/core_hooks/civ13/free_view_hill_plane()
	return TILT_HILL_PLANE

/datum/core_hooks/civ13/free_view_chat_plane()
	return CHAT_PLANE

/datum/core_hooks/civ13/free_view_tiles_icon()
	return 'core/core/icons/free_view_tiles.dmi'

/datum/core_hooks/civ13/free_view_walls_icon()
	return 'icons/effects/tilt_walls.dmi'

/datum/core_hooks/civ13/free_view_sofa_kinds()
	return tilt_sofa_kinds()

/datum/core_hooks/civ13/free_view_sofa_state(atom/A)
	if (istype(A, /obj/structure/bed))
		var/obj/structure/bed/B = A
		return B.base_icon
	return A.icon_state

/datum/core_hooks/civ13/free_view_new_view(client/C)
	if (C && !free_view_allowed(C))
		return null
	var/datum/free_view/civ13/V = new(C)
	if (C)
		C.free_view = V
		// The lit trees' drawing holds the map square: trees are drawn one by one until the view is square again (root_tree_compositor_enabled()).
		C.los_dirty = TRUE
		C.reconcile_geometric_los()
	return V

/datum/core_hooks/civ13/map_turn_on_zoom_released(client/C)
	if (C)
		C.fit_viewport_soon()

/datum/core_hooks/civ13/film_camera_hud_plane(client/C)
	var/datum/hud/H = C && C.mob ? C.mob.hud_used : null
	return H ? H.plane_masters["[HUD_PLANE]"] : null

/datum/core_hooks/civ13/creature_depth_band(own)
	if (abs(own - LOFT_WALKER_LAYER) <= CREATURE_DEPTH_BAND)
		return LOFT_WALKER_LAYER
	return abs(own - VEHICLE_DECK_LAYER) <= CREATURE_DEPTH_BAND ? VEHICLE_DECK_LAYER : MOB_LAYER

/datum/core_hooks/civ13/creature_depth_fits(mob/M)
	if (!isliving(M))
		return FALSE
	var/mob/living/L = M
	if (QDELETED(L) || !isturf(L.loc) || L.plane != GAME_PLANE || !L.icon)
		return FALSE
	// Something else already draws this mob through a render target, or shows it to the storey above.
	if ((L.render_target && !L.creature_depth_hidden) || L.open_air_proxy)
		return FALSE
	var/own = creature_depth_true_layer(L)
	return abs(own - creature_depth_band(own)) <= CREATURE_DEPTH_BAND

/datum/core_hooks/civ13/creature_depth_turned(client/C)
	return C && C.view_turned()

/datum/core_hooks/civ13/creature_depth_top(client/C)
	return C ? C.creature_depth_top() : NORTH

/datum/core_hooks/civ13/creature_depth_source(mob/M, d = NORTH)
	return M ? M.creature_depth_source(d) : null

/datum/core_hooks/civ13/creature_depth_blanked(client/C)
	if (C && ishuman(C.mob))
		var/mob/living/human/H = C.mob
		return H.loft_under_blanks
	return null

/datum/core_hooks/civ13/creature_depth_unseen(client/C)
	return C?.los_presenter?.images

/datum/core_hooks/civ13/creature_depth_resolve_mob(client/C, mob/M, d, list/blanked)
	if (!isliving(M))
		return null
	var/datum/free_view/FV = C.free_view
	if (blanked && blanked[M] && !(FV && FV.creature_leaves(M)))
		return null
	if (FV && FV.frustum_active && M != C.mob && !FV.creature_leaves(M))
		var/extra_bot = max(0, civ_storey_fast(M)) * TILT_STOREY / (32 * C.view_squash) + 2
		if (!FV.frustum_in(M.x, M.y, extra_bot))
			M.limbs_left_between(C.ckey)
			return null
	return FV ? FV.creature_picture(M) : M.creature_depth_image(d)

/datum/core_hooks/civ13/creature_depth_on_retarget(client/C, mob/M, image/I)
	if (C.free_view)
		C.free_view.aim_person(M, I)
		return TRUE
	return FALSE

/datum/core_hooks/civ13/creature_depth_on_refresh_done(client/C, list/want)
	var/datum/free_view/FV = C.free_view
	if (FV && FV.creatures)
		for (var/mob/M in FV.creatures)
			if (!want[M])
				FV.creatures -= M

/datum/core_hooks/civ13/creature_depth_on_hid(mob/M, is_hidden)
	if (M)
		M.creature_depth_hid()
