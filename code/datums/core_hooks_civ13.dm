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

/datum/core_hooks/civ13/free_view_edge_plane()
	return VIEW_COVER_PLANE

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

/datum/core_hooks/civ13/free_view_on_tilt_changed(client/C, on)
	C.weather_ground_changed()
	C.refresh_ambient_occlusion()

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
	var/obj/screen/plane_master/P = H ? H.plane_masters["[HUD_PLANE]"] : null
	if (P)
		C.screen |= P // plane_master/hud/wanted()
	return P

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
	// One with pictures of its own from every side is drawn by those (free_view/models.dm).
	if (L.tilt_own_model())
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
	if (C && isobserver(C.mob))
		var/mob/observer/ghost/G = C.mob
		return G.storey_view_blanks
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

// ---------------------------------------------------------------- environmental simulation (core/modules/env_sim/)

/datum/core_hooks/civ13/env_sim_enabled(z = 0)
	return istype(map) && map.env_sim_enabled(z)

/datum/core_hooks/civ13/env_ambient_id_at(turf/T, storey = 0)
	if (!istype(T))
		return null
	var/area/A = get_area(T)
	if (A && A.env_ambient_id)
		return A.env_ambient_id
	var/mapped = istype(map) ? map.env_ambient_profile_at(T, storey) : null
	if (mapped && mapped != ENV_AMBIENT_EARTH)
		return mapped
	if (istype(T, /turf/floor/space))
		return ENV_AMBIENT_ORBIT_VACUUM
	return mapped || ENV_AMBIENT_EARTH

/datum/core_hooks/civ13/env_cell_sealed(turf/T, storey = 0)
	if (!istype(T))
		return TRUE
	if (storey == 0)
		if (istype(T, /turf/wall/sub_hull))
			var/turf/wall/sub_hull/SH = T
			return !SH.breached
		if (istype(T, /turf/wall/sub_bulkhead))
			var/turf/wall/sub_bulkhead/SB = T
			return SB.watertight ? TRUE : FALSE
		if (T.density)
			return TRUE
	for (var/obj/O in T) // any storey: storey_fitting and loft storey checked below
		if (QDELETED(O))
			continue
		if (storey != 0 && istype(O, /obj/structure/loft))
			var/obj/structure/loft/L = O
			if (L.storey == storey && L.blocks)
				return TRUE
		if (O.storey_fitting == storey && compartment_seals(O))
			return TRUE
	return FALSE

/datum/core_hooks/civ13/env_cell_is_exterior(turf/T, storey = 0)
	if (!istype(T))
		return TRUE
	if (storey != 0)
		var/obj/structure/loft/L = loft_at(T, storey)
		if (L)
			if (L.blocks)
				return FALSE
			return L.compartment_vacuum() ? TRUE : FALSE
		if (istype(T, /turf/floor/space) || T.compartment_vacuum())
			return TRUE
		if (storey < 0 && is_liquid_water(T))
			return TRUE
		return FALSE
	if (T.density)
		return FALSE
	if (istype(T, /turf/floor/space) || T.compartment_vacuum())
		return TRUE
	if (is_liquid_water(T))
		return TRUE
	var/has_overhead = storey_floor_between(T, 0)
	if (!has_overhead)
		for (var/obj/roof/RF in T)
			if (!QDELETED(RF) && !istype(RF, /obj/roof/canopy))
				has_overhead = TRUE
				break
	if (T.barren_open_ground())
		return !has_overhead
	var/area/A = get_area(T)
	if (!A)
		return FALSE
	if (A.is_void_area)
		return TRUE
	if (A.env_ambient_id && A.location == AREA_OUTSIDE && !has_overhead)
		if (istype(T, /turf/floor/habitat) || istype(T, /turf/floor/sub_deck))
			return FALSE
		return TRUE
	return FALSE

/datum/core_hooks/civ13/env_zone_starts_aired(turf/T, storey = 0)
	return istype(map) ? map.rooms_start_aired() : TRUE

/datum/core_hooks/civ13/env_cell_has_floor(turf/T, storey = 0)
	if (!istype(T))
		return FALSE
	if (storey > 0)
		return storey_floor_between(T, storey - 1)
	if (storey < 0)
		return storey_floor_between(T, storey)
	if (istype(T, /turf/floor/space) || T.compartment_vacuum())
		return FALSE
	if (is_liquid_water(T))
		return T.iscovered() ? TRUE : FALSE
	return TRUE

/datum/core_hooks/civ13/env_cell_hull_rating_kpa(turf/T, storey = 0)
	if (!istype(T))
		return 1000
	if (storey == 0 && T.density)
		if (istype(T, /turf/wall/indestructable))
			return 10000
		if (istype(T, /turf/wall/sub_hull) || istype(T, /turf/wall/sub_bulkhead/hull/reinforced) || istype(T, /turf/wall/sub_bulkhead/sub_shielding))
			return 6500
		if (istype(T, /turf/wall/sub_bulkhead))
			return 3500
		if (istype(T, /turf/wall/habitat_shell))
			return 1500
		if (istype(T, /turf/wall/printed))
			return 1000
		if (istype(T, /turf/wall/iron) || istype(T, /turf/wall/diamond) || istype(T, /turf/wall/gold) || istype(T, /turf/wall/silver))
			return 1200
		if (istype(T, /turf/wall/cement) || istype(T, /turf/wall/concrete_blocks) || istype(T, /turf/wall/stone) || istype(T, /turf/wall/old_stone) || istype(T, /turf/wall/sandstone) || istype(T, /turf/wall/fortress) || istype(T, /turf/wall/brick) || istype(T, /turf/wall/tiles) || istype(T, /turf/wall/generic_wall) || istype(T, /turf/wall/rockwall))
			return 600
		if (istype(T, /turf/wall/wood))
			return 200
		if (istype(T, /turf/wall))
			var/turf/wall/W = T
			var/mname = W.material ? lowertext(W.material.name) : null
			switch (mname)
				if ("submarine hull")
					return 6500
				if ("steel")
					return 3500
				if ("iron")
					return 1200
				if ("concrete", "stone", "stonebrick", "marble", "brick", "sandstone")
					return 600
				if ("wood", "hardwood", "straw")
					return 200
		return 800
	var/barrier_rating = null
	for (var/obj/O in T) // any storey: storey_fitting and loft storey checked below
		if (QDELETED(O))
			continue
		if (storey != 0 && istype(O, /obj/structure/loft))
			var/obj/structure/loft/L = O
			if (L.storey == storey && L.blocks)
				var/lr = L.wooden ? 200 : 3500
				barrier_rating = isnull(barrier_rating) ? lr : min(barrier_rating, lr)
			continue
		if (O.storey_fitting != storey || !compartment_seals(O))
			continue
		var/r = 800
		if (istype(O, /obj/structure/simple_door/habitat_hatch) || istype(O, /obj/structure/simple_door/blast))
			r = 3500
		else if (istype(O, /obj/structure/simple_door))
			var/obj/structure/simple_door/D = O
			var/dmat = D.material ? lowertext(D.material.name) : null
			if (dmat == "steel" || dmat == "submarine hull")
				r = 3500
			else if (dmat == "iron")
				r = 1200
			else if (dmat == "wood" || dmat == "hardwood")
				r = 200
		else if (istype(O, /obj/covers/metal))
			r = 1500
		else if (istype(O, /obj/covers/cement_wall) || istype(O, /obj/covers/stone_wall) || istype(O, /obj/covers/marble_wall))
			r = 600
		else if (istype(O, /obj/covers/wood_wall) || istype(O, /obj/covers/straw_wall))
			r = 200
		else if (istype(O, /obj/structure/window))
			var/obj/structure/window/WIN = O
			r = WIN.reinf ? 1500 : 400
		barrier_rating = isnull(barrier_rating) ? r : min(barrier_rating, r)
	if (!isnull(barrier_rating))
		return barrier_rating
	if (istype(T, /turf/floor/sub_deck))
		return 3500
	if (istype(T, /turf/floor/habitat))
		return 1500
	return 1000

/datum/core_hooks/civ13/env_cell_rad_shield(turf/T, storey = 0)
	if (!istype(T))
		return 0
	var/shield = 0
	var/area/A = get_area(T)
	if (storey < 0)
		shield = max(shield, 0.85)
	if ((A && istype(A, /area/caribbean/void/caves)) || istype(T, /turf/floor/dirt/underground))
		shield = max(shield, 0.95)
	if (storey_floor_between(T, storey))
		var/obj/structure/loft/above = loft_at(T, storey >= 0 ? storey + 1 : storey)
		shield = max(shield, (above && !above.wooden) ? 0.75 : 0.35)
	for (var/obj/roof/R in T)
		if (QDELETED(R))
			continue
		if (istype(R, /obj/roof/concrete))
			shield = max(shield, 0.8)
		else if (istype(R, /obj/roof/printed))
			shield = max(shield, 1.0)
		else if (istype(R, /obj/roof/sandstone) || istype(R, /obj/roof/mayan) || istype(R, /obj/roof/clay) || istype(R, /obj/roof/sheet_metal))
			shield = max(shield, 0.6)
		else if (istype(R, /obj/roof/wood))
			shield = max(shield, 0.35)
		else if (istype(R, /obj/roof/thatch) || istype(R, /obj/roof/palm))
			shield = max(shield, 0.2)
		else if (istype(R, /obj/roof/glass) || istype(R, /obj/roof/canopy))
			shield = max(shield, 0.1)
		else
			shield = max(shield, 0.4)
	if (locate(/obj/covers/lead_sheet) in T)
		shield = max(shield, 0.85)
	if (istype(T, /turf/wall/printed))
		shield = max(shield, 0.55)
	if (istype(T, /turf/floor/sub_deck))
		shield = max(shield, 0.85)
	else if (istype(T, /turf/floor/lander_deck))
		shield = max(shield, 0.8)
	else if (istype(T, /turf/floor/habitat))
		shield = max(shield, 0.7)
	if (A && A.location == AREA_INSIDE)
		shield = max(shield, 0.6)
	return clamp(shield, 0, 1)

/datum/core_hooks/civ13/env_cell_rad_wall_atten(turf/T, storey = 0)
	if (!istype(T))
		return 0
	var/atten = 0
	if (storey == 0 && T.density)
		if (istype(T, /turf/wall/sub_bulkhead/sub_shielding) || istype(T, /turf/wall/indestructable))
			atten = 0.95
		else if (istype(T, /turf/wall/sub_hull) || istype(T, /turf/wall/sub_bulkhead/hull/reinforced))
			atten = 0.75
		else if (istype(T, /turf/wall/rockwall))
			atten = 0.65
		else if (istype(T, /turf/wall/iron) || istype(T, /turf/wall/gold) || istype(T, /turf/wall/silver) || istype(T, /turf/wall/diamond))
			atten = 0.6
		else if (istype(T, /turf/wall/sub_bulkhead) || istype(T, /turf/wall/habitat_shell) || istype(T, /turf/wall/printed))
			atten = 0.55
		else if (istype(T, /turf/wall/cement) || istype(T, /turf/wall/concrete_blocks) || istype(T, /turf/wall/fortress) || istype(T, /turf/wall/stone) || istype(T, /turf/wall/old_stone) || istype(T, /turf/wall/sandstone) || istype(T, /turf/wall/brick) || istype(T, /turf/wall/tiles) || istype(T, /turf/wall/generic_wall))
			atten = 0.5
		else if (istype(T, /turf/wall/wood))
			atten = 0.15
		else if (istype(T, /turf/wall))
			var/turf/wall/W = T
			var/mname = W.material ? lowertext(W.material.name) : null
			switch (mname)
				if ("lead")
					atten = 0.9
				if ("steel", "submarine hull")
					atten = 0.65
				if ("iron")
					atten = 0.55
				if ("concrete", "stone", "stonebrick", "marble", "brick", "sandstone")
					atten = 0.5
				if ("wood", "hardwood", "straw")
					atten = 0.15
				else
					atten = 0.35
		else
			atten = 0.35
	for (var/obj/O in T) // any storey: storey_fitting and loft storey checked below
		if (QDELETED(O))
			continue
		if (istype(O, /obj/covers/lead_sheet))
			atten = max(atten, 0.4)
			continue
		if (storey != 0 && istype(O, /obj/structure/loft))
			var/obj/structure/loft/L = O
			if (L.storey == storey && L.blocks)
				atten = max(atten, L.wooden ? 0.15 : 0.55)
			continue
		if (!O.density || O.storey_fitting != storey)
			continue
		if (istype(O, /obj/covers/metal))
			atten = max(atten, 0.55)
		else if (istype(O, /obj/covers/cement_wall) || istype(O, /obj/covers/stone_wall) || istype(O, /obj/covers/marble_wall))
			atten = max(atten, 0.45)
		else if (istype(O, /obj/covers/wood_wall) || istype(O, /obj/covers/straw_wall))
			atten = max(atten, 0.15)
		else if (istype(O, /obj/structure/lander_hull))
			atten = max(atten, 0.65)
		else if (istype(O, /obj/structure/simple_door/blast) || istype(O, /obj/structure/simple_door/habitat_hatch))
			atten = max(atten, 0.55)
		else if (istype(O, /obj/structure/simple_door))
			atten = max(atten, 0.25)
	return clamp(atten, 0, 0.98)

/datum/core_hooks/civ13/env_atom_breach_pull(atom/movable/AM, turf/toward, delta_kpa)
	if (!istype(AM) || !istype(toward) || QDELETED(AM) || !isturf(AM.loc))
		return FALSE
	if (AM.anchored || AM.invisibility >= 101 || istype(AM, /obj/effect) || istype(AM, /mob/observer))
		return FALSE
	if (isliving(AM))
		var/mob/living/L = AM
		if (L.buckled)
			return FALSE
		if (ishuman(L))
			var/mob/living/human/H = L
			if (orbit_magboots_on(H) || H.Check_Shoegrip())
				return FALSE
		else if (L.Check_Shoegrip())
			return FALSE
	if (AM.loc == toward)
		return FALSE
	var/step_dir = get_dir(AM.loc, toward)
	if (!step_dir)
		return FALSE
	var/turf/next = get_step(AM.loc, step_dir)
	if (!next || next.density)
		return FALSE
	return AM.Move(next, step_dir) ? TRUE : FALSE

/datum/core_hooks/civ13/env_rad_profile_at(z = 0)
	return istype(map) ? map.env_rad_profile_at(z) : null

/datum/core_hooks/civ13/env_gravity_base_at(turf/T, storey = 0)
	if (!istype(T))
		return null
	var/area/A = get_area(T)
	if (A && !isnull(A.env_gravity))
		return A.env_gravity
	if (istype(map))
		var/g = map.env_gravity_at(T, storey)
		if (!isnull(g))
			return g
	if (A && !A.has_gravity)
		return 0
	return null

/datum/core_hooks/civ13/env_movable_has_traction(atom/movable/AM, turf/T)
	if (!istype(AM) || QDELETED(AM))
		return FALSE
	if (!istype(T))
		T = get_turf(AM)
	if (!istype(T))
		return FALSE
	if (AM.anchored)
		return TRUE
	var/storey = storey_of(AM)
	if (isliving(AM))
		var/mob/living/L = AM
		if (L.buckled)
			return TRUE
		if (ishuman(L))
			var/mob/living/human/H = L
			if ((orbit_magboots_on(H) || H.Check_Shoegrip()) && env_cell_has_floor(T, storey))
				return TRUE
		else if (L.Check_Shoegrip() && env_cell_has_floor(T, storey))
			return TRUE
	for (var/obj/O in T) // any storey: storey_fitting checked below
		if (O == AM || QDELETED(O) || O.invisibility >= 101 || istype(O, /obj/effect) || istype(O, /obj/item))
			continue
		if (O.storey_fitting != storey)
			continue
		if (istype(O, /obj/structure/orbit_truss) || (O.anchored && O.density))
			return TRUE
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		if (storey == 0 && N.density)
			return TRUE
		for (var/obj/O in N) // any storey: storey_fitting and loft storey checked below
			if (O == AM || QDELETED(O) || O.invisibility >= 101 || istype(O, /obj/effect) || istype(O, /obj/item))
				continue
			if (storey != 0 && istype(O, /obj/structure/loft))
				var/obj/structure/loft/L = O
				if (L.storey == storey && L.blocks)
					return TRUE
			if (O.storey_fitting == storey && (O.density || (O.anchored && istype(O, /obj/structure/orbit_truss))))
				return TRUE
	return FALSE

// ---------------------------------------------------------------- ocean dynamics (core/modules/env_sim/ss_env_ocean.dm)

/datum/core_hooks/civ13/env_ocean_enabled(z = 0)
	// Streamed ground is not there yet when a grid is surveyed, so its grid would hold no water, in a million cells.
	if (!istype(map) || !weather_air || streamed_ground)
		return FALSE
	if (!isnum(z) || z <= 0)
		return TRUE
	return z == map.ocean_surface_z() || (ocean_world() && z == 1)

/datum/core_hooks/civ13/env_ocean_wrap_x(z = 0)
	return istype(map) ? map.ocean_wraps_x() : FALSE

/datum/core_hooks/civ13/env_ocean_cell_water_frac(cx, cy, z, cell_size)
	if (!isnum(cx) || !isnum(cy) || !isnum(z) || z < 1 || z > world.maxz)
		return 0
	var/csize = (isnum(cell_size) && cell_size >= 1) ? round(cell_size) : ENV_OCEAN_CELL_SIZE
	var/base_x = (round(cx) - 1) * csize
	var/base_y = (round(cy) - 1) * csize
	var/x_lo = base_x + 1
	var/y_lo = base_y + 1
	if (x_lo < 1 || y_lo < 1 || x_lo > world.maxx || y_lo > world.maxy)
		return 0
	var/x_hi = min(base_x + csize, world.maxx)
	var/y_hi = min(base_y + csize, world.maxy)
	var/span_x = x_hi - x_lo + 1
	var/span_y = y_hi - y_lo + 1
	var/x1 = x_lo + round(span_x * 0.25)
	var/x2 = min(x_hi, x_lo + round(span_x * 0.75))
	var/y1 = y_lo + round(span_y * 0.25)
	var/y2 = min(y_hi, y_lo + round(span_y * 0.75))
	var/total = 0
	var/turf/T = locate(x1, y1, z)
	if (T && !T.density && sea_water_at(T) && !istype(T, /turf/floor/beach/water/ice))
		total += istype(T, /turf/floor/beach/water/deep) ? 1.0 : 0.6
	T = locate(x2, y1, z)
	if (T && !T.density && sea_water_at(T) && !istype(T, /turf/floor/beach/water/ice))
		total += istype(T, /turf/floor/beach/water/deep) ? 1.0 : 0.6
	T = locate(x1, y2, z)
	if (T && !T.density && sea_water_at(T) && !istype(T, /turf/floor/beach/water/ice))
		total += istype(T, /turf/floor/beach/water/deep) ? 1.0 : 0.6
	T = locate(x2, y2, z)
	if (T && !T.density && sea_water_at(T) && !istype(T, /turf/floor/beach/water/ice))
		total += istype(T, /turf/floor/beach/water/deep) ? 1.0 : 0.6
	return clamp(total * 0.25, 0, 1)

/datum/core_hooks/civ13/env_ocean_base_current(cx, cy, z, cell_size)
	if (!istype(map) || !isnum(cx) || !isnum(cy))
		return null
	var/csize = (isnum(cell_size) && cell_size >= 1) ? round(cell_size) : ENV_OCEAN_CELL_SIZE
	var/tx = clamp((cx - 0.5) * csize + 0.5, 1, max(1, world.maxx))
	var/ty = clamp((cy - 0.5) * csize + 0.5, 1, max(1, world.maxy))
	var/u = clamp((tx - 0.5) / max(1, world.maxx), 0, 1)
	var/v = clamp((ty - 0.5) / max(1, world.maxy), 0, 1)
	var/vx = 0
	var/vy = 0
	var/basin = map.ocean_basin_id()
	switch (basin)
		if ("atlantic")
			// North Atlantic clockwise gyre (Gulf Stream west, NA Drift north, Canary east, NEC equator)
			// and South Atlantic counter-clockwise gyre (Brazil west, Benguela east, SEC equator).
			if (v >= 0.45)
				var/vn = (v - 0.45) / 0.55
				var/west_boost = 1 + 0.55 * max(0, 1 - u * 2.5)
				vx = -0.12 * cos(180 * vn) * (0.45 + 0.55 * sin(180 * u))
				vy = 0.11 * cos(180 * u) * sin(180 * vn) * west_boost
			else
				var/vs = v / 0.45
				var/sw_boost = 1 + 0.35 * max(0, 1 - u * 2.5)
				vx = 0.12 * cos(180 * vs) * (0.45 + 0.55 * sin(180 * u))
				vy = -0.10 * cos(180 * u) * sin(180 * vs) * sw_boost
		if ("pacific")
			// North Pacific clockwise gyre (Kuroshio west, California east), South Pacific counter-clockwise
			// gyre (East Australian west, Humboldt east), plus eastward Equatorial Counter-Current near v = 0.48.
			if (v >= 0.45)
				var/vn = (v - 0.45) / 0.55
				var/kuro_boost = 1 + 0.6 * max(0, 1 - u * 2.5)
				vx = -0.12 * cos(180 * vn) * (0.45 + 0.55 * sin(180 * u))
				vy = 0.11 * cos(180 * u) * sin(180 * vn) * kuro_boost
			else
				var/vs = v / 0.45
				var/eac_boost = 1 + 0.4 * max(0, 1 - u * 2.5)
				vx = 0.12 * cos(180 * vs) * (0.45 + 0.55 * sin(180 * u))
				vy = -0.10 * cos(180 * u) * sin(180 * vs) * eac_boost
			var/eq_dist = abs(v - 0.48)
			if (eq_dist < 0.07)
				var/eq_band = 0.5 * (1 + cos(180 * eq_dist / 0.07))
				vx += 0.22 * eq_band * (0.5 + 0.5 * sin(180 * u))
		if ("indian")
			// Northern Indian Ocean reverses seasonally between SW Monsoon (SUMMER/Wet -> NE flow)
			// and NE Monsoon (WINTER/Dry -> SW flow); Southern Indian Gyre carries the southward Agulhas Current.
			if (v >= 0.5)
				var/vn = (v - 0.5) / 0.5
				var/monsoon_sign = 1
				if (season == SEASON_WINTER || season == SEASON_DRY || findtext(season, "Dry"))
					monsoon_sign = -1
				else if (season == SEASON_FALL)
					monsoon_sign = -0.45
				else if (season == SEASON_SPRING)
					monsoon_sign = 0.45
				var/somali = max(0, 1 - u * 2.2)
				vx = monsoon_sign * (0.12 * (0.55 + 0.45 * sin(180 * vn)) + 0.03 * sin(180 * u))
				vy = monsoon_sign * (0.04 + 0.11 * somali * (0.4 + 0.6 * sin(180 * vn)))
			else
				var/vs = v / 0.5
				var/agulhas_boost = 1 + 0.55 * max(0, 1 - u * 2.5)
				vx = 0.12 * cos(180 * vs) * (0.45 + 0.55 * sin(180 * u))
				vy = -0.11 * cos(180 * u) * sin(180 * vs) * agulhas_boost
		if ("arctic")
			// Strictly periodic in u for wrap_x: clockwise Beaufort Gyre + Transpolar Drift toward Fram Strait.
			var/ang_b = 360 * (u - 0.22)
			vx = -0.11 * cos(180 * v) - 0.03 * cos(ang_b)
			vy = -0.09 * sin(ang_b) * (0.35 + 0.65 * sin(180 * v))
		if ("southern")
			// Strictly periodic in u for wrap_x: eastward Antarctic Circumpolar Current (ACC) + westward coastal counter-current.
			if (v < 0.22)
				var/ct = v / 0.22
				vx = -0.10 * cos(90 * ct)
				vy = 0.015 * cos(360 * u) * sin(180 * ct)
			else
				var/at = (v - 0.22) / 0.78
				vx = 0.16 * sin(140 * at) + 0.015 * sin(720 * u) * sin(180 * at)
				vy = 0.02 * cos(720 * u) * sin(180 * at)
		if ("gaia")
			var/hemi = map.ocean_hemisphere_sign()
			vx = hemi * (-0.09 * cos(180 * v) * (0.55 + 0.45 * sin(180 * u))) + 0.03
			vy = hemi * (0.09 * cos(180 * u) * (0.55 + 0.45 * sin(180 * v))) + 0.02
		else
			// Earth / Americas / continental coastal hemisphere gyre: clockwise in NH (+1), counter-clockwise in SH (-1).
			var/hemi = map.ocean_hemisphere_sign()
			vx = hemi * (-0.11 * cos(180 * v) * (0.5 + 0.5 * sin(180 * u)))
			vy = hemi * (0.11 * cos(180 * u) * (0.5 + 0.5 * sin(180 * v)))
	var/spd = sqrt(vx * vx + vy * vy)
	var/cap = min(0.18, ENV_OCEAN_MAX_CURRENT)
	if (spd > cap)
		var/scale = cap / spd
		vx *= scale
		vy *= scale
	return list("x" = vx, "y" = vy)

/datum/core_hooks/civ13/env_ocean_wind_at(cx, cy, z, cell_size)
	if (!weather_air || !isnum(cx) || !isnum(cy))
		return null
	var/datum/weather_air_grid/G = weather_air
	if (G.cols <= 0 || G.rows <= 0)
		return null
	var/csize = (isnum(cell_size) && cell_size >= 1) ? round(cell_size) : ENV_OCEAN_CELL_SIZE
	var/ux = (cx - 0.5) * csize + 0.5
	var/uy = (cy - 0.5) * csize + 0.5
	var/tx = clamp(ux, 1, max(1, weather_map_maxx()))
	var/ty = clamp(uy, 1, max(1, weather_map_maxy()))
	var/count = G.cols * G.rows
	var/icx = round(cx)
	var/icy = round(cy)
	var/direct_gi = (csize == G.cell && icx == cx && icy == cy && icx >= 1 && icx <= G.cols && icy >= 1 && icy <= G.rows && ux == tx && uy == ty) ? ((icy - 1) * G.cols + icx) : 0
	var/wx = 0
	var/wy = 0
	if (islist(G.wind_x) && islist(G.wind_y) && G.wind_x.len == count && G.wind_y.len == count)
		if (direct_gi)
			wx = G.wind_x[direct_gi]
			wy = G.wind_y[direct_gi]
		else
			wx = G.value_at(G.wind_x, tx, ty)
			wy = G.value_at(G.wind_y, tx, ty)
	else
		weather_background_wind_raw()
		wx = weather_wind_raw_x
		wy = weather_wind_raw_y
	var/p = ENV_OCEAN_REF_PRESSURE_HPA
	if (islist(G.pressure) && G.pressure.len == count)
		var/pv = direct_gi ? G.pressure[direct_gi] : G.value_at(G.pressure, tx, ty)
		if (isnum(pv) && pv > 0)
			p = pv
	return list(
		"x" = isnum(wx) ? wx : 0,
		"y" = isnum(wy) ? wy : 0,
		"pressure_hpa" = p,
	)

/datum/core_hooks/civ13/env_ocean_tide_stream_at(turf/T)
	if (!isturf(T))
		return null
	var/list/s = sea_tide_stream_at(T)
	if (!islist(s) || length(s) < 2)
		return null
	return list("x" = s[1], "y" = s[2])

// ---------------------------------------------------------------- asset streaming (core/modules/assets/)

/datum/core_hooks/civ13/asset_cdn_base_url()
	return config ? config.asset_cdn_base_url : null

/datum/core_hooks/civ13/asset_preload_policy()
	return config ? config.asset_preload_policy : 1

/datum/core_hooks/civ13/asset_manifest_path()
	return config ? config.asset_manifest_path : null

/datum/core_hooks/civ13/asset_ui_mode(C, group_id)
	return config ? config.asset_ui_mode : null

/datum/core_hooks/civ13/asset_client_context(C)
	return civ13_asset_client_context(C)

/datum/core_hooks/civ13/asset_pack_ids_for_context(C, list/context)
	return null

/datum/core_hooks/civ13/asset_files_for_pack(pack_id)
	return civ13_asset_files_for_pack(pack_id)

// ---------------------------------------------------------------- coarse weather field (core/modules/env_sim/ss_env_weather.dm)

/datum/core_hooks/civ13/env_weather_enabled(z = 0)
	if (!istype(map) || !weather_air || (streamed_ground && streamed_ground.is_idle()))
		return FALSE
	if (!isnum(z) || z <= 0)
		return TRUE
	return z == map.ocean_surface_z()

/datum/core_hooks/civ13/env_weather_wrap_x(z = 0)
	return istype(map) ? map.ocean_wraps_x() : FALSE

// ---------------------------------------------------------------- volumetric fog view (core/modules/env_sim/fog_view.dm)

/datum/core_hooks/civ13/fog_view_icon()
	return 'icons/effects/weather_fog.dmi'

/datum/core_hooks/civ13/fog_view_plane()
	return CHAT_PLANE

/datum/core_hooks/civ13/fog_view_density_at(mob/M)
	return isliving(M) ? weather_fog_at(M) : 0

/datum/core_hooks/civ13/fog_view_wind_at(mob/M)
	return M ? weather_wind_vector_at(M) : null

/datum/core_hooks/civ13/fog_view_tint(mob/M)
	return weather_fog_tint()

/datum/core_hooks/civ13/fog_view_light_beam(mob/M)
	return weather_fog_light_beam(M)

/datum/core_hooks/civ13/fog_view_client_prepare(client/C)
	if (C && C.free_view)
		C.free_view.text_plane_use(50)

/datum/core_hooks/civ13/env_weather_cell_target(cx, cy, z, cell_size)
	if (!weather_air || !isnum(cx) || !isnum(cy))
		return null
	var/datum/weather_air_grid/G = weather_air
	if (G.cols <= 0 || G.rows <= 0)
		return null
	var/csize = (isnum(cell_size) && cell_size >= 1) ? round(cell_size) : ENV_WEATHER_CELL_SIZE
	var/tx = clamp(round((cx - 0.5) * csize + 0.5), 1, max(1, weather_map_maxx()))
	var/ty = clamp(round((cy - 0.5) * csize + 0.5), 1, max(1, weather_map_maxy()))
	var/count = G.cols * G.rows
	var/gi = G.index(clamp(round((tx - 1) / G.cell), 0, G.cols - 1), clamp(round((ty - 1) / G.cell), 0, G.rows - 1))
	// Precompute the 4 bilinear cell indices and weights at (tx, ty) once across all 6 grid fields.
	var/fx = clamp((tx - 0.5) / G.cell - 0.5, 0, G.cols - 1)
	var/fy = clamp((ty - 0.5) / G.cell - 0.5, 0, G.rows - 1)
	var/c0 = floor(fx)
	var/r0 = floor(fy)
	var/c1 = min(c0 + 1, G.cols - 1)
	var/r1 = min(r0 + 1, G.rows - 1)
	var/ax = fx - c0
	var/ay = fy - r0
	var/ia = 1 - ax
	var/ib = 1 - ay
	var/w00 = ia * ib
	var/w10 = ax * ib
	var/w01 = ia * ay
	var/w11 = ax * ay
	var/row0 = r0 * G.cols + 1
	var/row1 = r1 * G.cols + 1
	var/i00 = row0 + c0
	var/i10 = row0 + c1
	var/i01 = row1 + c0
	var/i11 = row1 + c1
	var/temp_c = (islist(G.temp) && G.temp.len == count) ? (G.temp[i00] * w00 + G.temp[i10] * w10 + G.temp[i01] * w01 + G.temp[i11] * w11) : 20
	var/dew_c = (islist(G.dew) && G.dew.len == count) ? min(temp_c, G.dew[i00] * w00 + G.dew[i10] * w10 + G.dew[i01] * w01 + G.dew[i11] * w11) : min(temp_c, 10)
	var/pressure_hpa = (islist(G.pressure) && G.pressure.len == count) ? (G.pressure[i00] * w00 + G.pressure[i10] * w10 + G.pressure[i01] * w01 + G.pressure[i11] * w11) : ENV_WEATHER_SEA_LEVEL_HPA
	var/cloud = (islist(G.cloud) && G.cloud.len == count) ? clamp(G.cloud[i00] * w00 + G.cloud[i10] * w10 + G.cloud[i01] * w01 + G.cloud[i11] * w11, 0, 1) : 0
	var/wx = 0
	var/wy = 0
	if (islist(G.wind_x) && islist(G.wind_y) && G.wind_x.len == count && G.wind_y.len == count)
		wx = G.wind_x[i00] * w00 + G.wind_x[i10] * w10 + G.wind_x[i01] * w01 + G.wind_x[i11] * w11
		wy = G.wind_y[i00] * w00 + G.wind_y[i10] * w10 + G.wind_y[i01] * w01 + G.wind_y[i11] * w11
	else
		weather_background_wind_raw()
		wx = weather_wind_raw_x
		wy = weather_wind_raw_y
	var/water_frac = (islist(G.water) && G.water.len == count && G.water[gi]) ? 1 : 0
	var/elevation = (islist(G.heights) && G.heights.len == count && isnum(G.heights[gi])) ? G.heights[gi] : 0
	var/precip_rate = 0
	var/precip_kind = ENV_PRECIP_NONE
	if (weather_storm_count)
		var/storm = weather_storm_strength(tx, ty)
		if (storm >= WEATHER_BAND_LIGHT)
			precip_rate = clamp(storm, 0, 1)
			var/climate = (islist(G.climates) && G.climates.len == count) ? G.climates[gi] : null
			if (climate == "desert" && storm >= WEATHER_BAND_STEADY)
				precip_kind = ENV_PRECIP_SANDSTORM
			else
				var/intensity = storm >= WEATHER_BAND_HEAVY ? 3 : (storm >= WEATHER_BAND_STEADY ? 2 : 1)
				var/p_temp = temp_c - (G.has_heights ? elevation * 0.325 : 0)
				var/warm_aloft = p_temp <= 0 ? (weather_centres_temperature_at(tx, ty) >= 1) : FALSE
				var/rh = (p_temp >= 3 && intensity <= 1 && !weather_storm_convective) ? weather_relative_humidity(temp_c, dew_c) : 0
				var/kind_text = weather_precip_kind(p_temp, intensity, warm_aloft, weather_storm_convective, weather_storm_severe, storm, rh)
				switch (kind_text)
					if ("drizzle")
						precip_kind = ENV_PRECIP_DRIZZLE
					if ("sleet")
						precip_kind = ENV_PRECIP_SLEET
					if ("freezing_rain")
						precip_kind = ENV_PRECIP_FREEZING_RAIN
					if ("snow")
						precip_kind = ENV_PRECIP_SNOW
					else
						precip_kind = ENV_PRECIP_RAIN
	return list(
		"temp_c" = temp_c,
		"dew_c" = dew_c,
		"pressure_hpa" = pressure_hpa,
		"cloud" = cloud,
		"wind_x" = isnum(wx) ? wx : 0,
		"wind_y" = isnum(wy) ? wy : 0,
		"precip_rate" = precip_rate,
		"precip_kind" = precip_kind,
		"water_frac" = water_frac,
		"elevation" = elevation,
	)

// ---------------------------------------------------------------- gameplay recording & TDM deathcams

/datum/core_hooks/civ13/recording_deathcam_enabled(mob/victim, mob/killer)
	if (!config || !config.tdm_deathcam_enabled)
		return FALSE
	if (tdm_battle_active())
		return TRUE
	if (map && istext(map.gamemode) && findtext(map.gamemode, "TDM"))
		return TRUE
	return FALSE

/datum/core_hooks/civ13/recording_deathcam_seconds(mob/victim, mob/killer)
	return config ? clamp(round(config.tdm_deathcam_seconds || 10), 3, 30) : 10

/datum/core_hooks/civ13/recording_viewer_url(clip_id)
	if (!config || !istext(config.recording_viewer_base_url) || !length(config.recording_viewer_base_url))
		return null
	if (copytext(lowertext(config.recording_viewer_base_url), 1, 9) != "https://")
		return null
	var/sep = findtext(config.recording_viewer_base_url, "?") ? "&" : "?"
	return "[config.recording_viewer_base_url][sep]id=[url_encode(clip_id)]"

/datum/core_hooks/civ13/recording_should_include_movable(atom/movable/A, atom/center, see_invis, mode)
	if (!istype(A) || !isturf(A.loc))
		return FALSE
	var/effective_see = (mode == RECORDING_MODE_PLAYER || mode == RECORDING_MODE_DEATHCAM) ? 0 : see_invis
	if (A.invisibility > effective_see)
		return FALSE
	if (istype(A, /atom/movable/lighting_overlay))
		return FALSE
	return TRUE

/datum/core_hooks/civ13/recording_on_deathcam_ready(victim_ckey, list/manifest)
	civ13_deathcam_ui().offer_clip(victim_ckey, manifest)

/datum/core_hooks/civ13/recording_on_deathcam_saved(victim_ckey, list/result)
	civ13_deathcam_ui().notify_saved(victim_ckey, result)

// ---------------------------------------------------------------- sparse bubble atlas (core/modules/sparse_atlas/)

/// Returns TRUE when z is an active surface, ocean, orbit, or playable level for 1:1 OVERLAY bubble tracking.
/proc/civ13_sparse_atlas_overlay_enabled(z = 1)
	if (!istype(map) || !isnum(z) || z < 1 || z > world.maxz)
		return FALSE
	if (streamed_ground && z == streamed_ground.z)
		return FALSE
	if (map.use_sparse_atlas_overlay == FALSE)
		return FALSE
	if (map.use_sparse_atlas_overlay == TRUE)
		return TRUE
	if (world.params["tested_commit"] || ("probe_guard_checks" in global.vars))
		return FALSE
	if (orbit_world())
		return z == 1
	if (open_sea_world())
		return z == open_sea_level() || z == 1
	if (ocean_world())
		return z == 1
	if (map.persistence)
		return z == map.ocean_surface_z() || world.maxz == 1
	if (world.maxx * world.maxy >= 150000)
		return z == map.ocean_surface_z()
	return FALSE

/datum/core_hooks/civ13/sparse_atlas_mode(z = 1)
	if (streamed_ground && z == streamed_ground.z)
		return streamed_ground.use_bubble_atlas ? SPARSE_ATLAS_MODE_VIRTUAL : SPARSE_ATLAS_MODE_OVERLAY
	if (civ13_sparse_atlas_overlay_enabled(z))
		return SPARSE_ATLAS_MODE_OVERLAY
	return SPARSE_ATLAS_MODE_DISABLED

/datum/core_hooks/civ13/sparse_atlas_logical_size(z = 1)
	if (streamed_ground && z == streamed_ground.z)
		return list(streamed_ground.width, streamed_ground.height)
	return list(max(1, world.maxx), max(1, world.maxy))

/datum/core_hooks/civ13/sparse_atlas_overlay_radius(z = 1)
	return 128

/datum/core_hooks/civ13/sparse_atlas_hibernates_env(z = 1)
	return sparse_atlas_mode(z) != SPARSE_ATLAS_MODE_DISABLED

/datum/core_hooks/civ13/sparse_atlas_cull_dormant_env(z = 1)
	return sparse_atlas_mode(z) != SPARSE_ATLAS_MODE_DISABLED

/datum/core_hooks/civ13/sparse_atlas_interest_points(z = 1)
	if (!isnum(z) || z < 1 || z > world.maxz)
		return null
	var/list/points = list()
	var/list/online_owners = list()
	for (var/client/C as anything in clients)
		if (C.ckey)
			online_owners[C.owner_key()] = TRUE
			online_owners[C.ckey] = TRUE
		var/mob/M = C.mob
		if (!M || istype(M, /mob/new_player))
			continue
		var/turf/T = isturf(M.loc) ? M.loc : get_turf(M)
		if (T && T.z == z)
			points += list(list(T.x, T.y, 128))
	if (length(agent_characters))
		for (var/mob/M in agent_characters)
			if (QDELETED(M))
				continue
			var/datum/agent_character/AC = agent_characters[M]
			if (AC)
				for (var/owner_id in list(AC.handover_owner, AC.handover_ckey, AC.session_owner))
					if (istext(owner_id) && length(owner_id))
						online_owners[owner_id] = TRUE
						online_owners[owner_key_account(owner_id)] = TRUE
			var/turf/T = isturf(M.loc) ? M.loc : get_turf(M)
			if (T && T.z == z)
				points += list(list(T.x, T.y, 128))
	if (online_owners.len && length(all_beds))
		for (var/obj/structure/bed/B as anything in all_beds)
			if (QDELETED(B) || !B.persistence_bed_owner_ckey || !B.anchored || !isturf(B.loc))
				continue
			if (!online_owners[B.persistence_bed_owner_ckey])
				continue
			var/turf/BT = B.loc
			if (BT.z == z)
				points += list(list(BT.x, BT.y, 96))
	if (length(crafts))
		for (var/datum/craft/CR in crafts)
			if (QDELETED(CR) || !CR.body || !CR.body.placed())
				continue
			var/turf/O = CR.body.origin()
			if (!O || O.z != z)
				continue
			if (online_owners.len || open_sea_world() || ocean_world())
				points += list(list(O.x, O.y, 96))
	if (open_sea_world() && (z == open_sea_level() || z == 1) && online_owners.len)
		var/datum/plane_pool/sea/SP = sea_pool()
		if (SP)
			var/list/hb = sea_cell_outer(sea_home_cell())
			if (hb)
				points += list(hb)
			for (var/n in SP.all_planes())
				if (SP.owner_of(n))
					var/list/cb = sea_cell_outer(n)
					if (cb)
						points += list(cb)
	if (orbit_world() && z == 1 && online_owners.len && orbit_registry && !QDELETED(orbit_registry) && islist(orbit_registry.owners))
		for (var/lkey in orbit_registry.owners)
			var/lot = text2num(lkey)
			var/list/lb = orbit_lot_box(lot)
			if (lb)
				points += list(lb)
	return points.len ? points : null

/datum/core_hooks/civ13/sparse_atlas_can_relocate_bubble(z, datum/B)
	if (streamed_ground && z == streamed_ground.z)
		return streamed_ground.can_relocate_bubble(B)
	return TRUE

/datum/core_hooks/civ13/sparse_atlas_relocate_square(z, cx, cy, old_px0, old_py0, new_px0, new_py0, sq_size)
	if (streamed_ground && z == streamed_ground.z)
		streamed_ground.relocate_square_phys(cx, cy, old_px0, old_py0, new_px0, new_py0, sq_size)

/datum/core_hooks/civ13/sparse_atlas_on_bubble_shifted(z, datum/B, dx_tiles, dy_tiles, old_x1, old_y1, old_x2, old_y2)
	if (streamed_ground && z == streamed_ground.z)
		streamed_ground.on_bubble_shifted(B, dx_tiles, dy_tiles, old_x1, old_y1, old_x2, old_y2)

/datum/core_hooks/civ13/sparse_atlas_before_grid_resize(z, target_x, target_y)
	if (streamed_ground && z == streamed_ground.z)
		ground_placing = TRUE

/datum/core_hooks/civ13/sparse_atlas_on_grid_resized(z, old_x, old_y, new_x, new_y)
	if (streamed_ground && z == streamed_ground.z)
		ground_placing = FALSE
		if (new_x > old_x || new_y > old_y)
			streamed_ground.grid_grows++
		else if (new_x < old_x || new_y < old_y)
			streamed_ground.grid_shrinks++

/// Compact diagnostic summary of active Sparse Bubble Atlases for lifecycle telemetry.
/proc/civ13_sparse_atlas_telemetry()
	if (!SSsparse_atlas || QDELETED(SSsparse_atlas) || !length(SSsparse_atlas.atlases))
		return list("active" = FALSE, "levels" = 0, "bubbles" = 0)
	var/total_bubbles = 0
	var/list/by_z = list()
	for (var/zkey in SSsparse_atlas.atlases)
		var/datum/sparse_bubble_atlas/A = SSsparse_atlas.atlases[zkey]
		if (!istype(A) || QDELETED(A))
			continue
		var/bc = A.bubble_count()
		total_bubbles += bc
		by_z[zkey] = list(
			"mode" = A.mode == SPARSE_ATLAS_MODE_VIRTUAL ? "virtual" : "overlay",
			"idle" = A.is_idle(),
			"bubbles" = bc,
			"pinned_squares" = A.pinned_square_count(),
			"logical" = list(A.logical_width, A.logical_height),
			"recenters" = A.recenters,
			"expansions" = A.expansions,
			"compactions" = A.compactions,
			"merges" = A.merges,
		)
	return list(
		"active" = TRUE,
		"levels" = length(by_z),
		"bubbles" = total_bubbles,
		"physical" = list(world.maxx, world.maxy),
		"atlases" = by_z,
	)

// ---------------------------------------------------------------- area-driven lazy daylight (core/modules/lighting/lazy_daylight.dm)

/datum/core_hooks/civ13/lazy_daylight_enabled(z = 1)
	return civ13_lazy_daylight_enabled_for_z(z)

/datum/core_hooks/civ13/lazy_daylight_state_key()
	var/list/tint = sun_daylight_tint()
	return "[time_of_day],[daylight_level()],[daylight_on_client()],[tint ? tint.Join(",") : ""]"

/datum/core_hooks/civ13/lazy_daylight_area_dynamic(area/A)
	return civ13_lazy_daylight_area_is_dynamic(A)

/datum/core_hooks/civ13/lazy_daylight_make_area_image(area/A)
	return civ13_lazy_daylight_make_image(A)

/datum/core_hooks/civ13/lazy_daylight_update_area_image(area/A, image/I)
	civ13_lazy_daylight_draw_image(A, I)

/datum/core_hooks/civ13/lazy_daylight_light_turf(turf/T, datum/controller)
	var/datum/lazy_daylight/LD = controller
	return civ13_lazy_light_turf(T, LD)

/datum/core_hooks/civ13/lazy_daylight_unlight_turf(turf/T, datum/controller)
	var/datum/lazy_daylight/LD = controller
	return civ13_lazy_unlight_turf(T, LD)

/datum/core_hooks/civ13/lazy_daylight_active_visitors()
	var/count = 0
	for (var/client/C as anything in clients)
		if (C.mob && !istype(C.mob, /mob/new_player))
			count++
	if (length(agent_characters))
		for (var/mob/living/L in agent_characters)
			if (L.stat != DEAD && discord_play_session(L))
				count++
	return count
