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
			shield = max(shield, 0.7)
		else if (istype(R, /obj/roof/sandstone) || istype(R, /obj/roof/mayan) || istype(R, /obj/roof/clay))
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
