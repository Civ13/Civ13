// Civ13 adapter for the shared freely turned / 2.5D view (core/core/modules/free_view/free_view.dm).
// Wires /datum/free_view/civ13 and /datum/map_turn/free_view/civ13 onto Civ13's LOS, HUD,
// storeys, vehicles, weather planes, controls, and player turn keybindings.

/// Returns the bearing at the top of this client's screen, in degrees clockwise from north, part way through a turn too.
/client/proc/view_angle()
	if (free_view)
		return free_view.bearing_now()
	var/turned = orbit_map_turn ? orbit_map_turn.angle_now() : 0
	return orbit_heading_normal(dir2angle(dir) - turned)

/// Returns TRUE while this client's view is turned off north, however little.
/client/proc/view_turned()
	return free_view || dir != NORTH

/// Returns how far down a screen whose top is at bearing the middle of A's tile lies, in tiles: larger is nearer the viewer.
/proc/view_depth_key(atom/A, bearing)
	return -(A.x * sin(bearing) + A.y * cos(bearing))

var/global/list/free_view_never_drawn = null // lazy: kinds of thing a turned view has no picture of its own for
var/global/list/free_view_never_tilted = null // lazy: and a tilted one, which raises upper floors and roofs itself

/// Returns type = TRUE for the kinds of thing this view never draws one by one.
/proc/free_view_never(tilted)
	if (!free_view_never_drawn)
		free_view_never_drawn = list()
		free_view_never_tilted = list()
		for (var/path in typesof(/atom/movable/lighting_overlay) + typesof(/obj/effect/sun_tree_shadow) + typesof(/obj/effect/sun_wall_shadow))
			free_view_never_drawn[path] = TRUE
			free_view_never_tilted[path] = TRUE
		for (var/path in typesof(/obj/roof) + typesof(/obj/structure/loft) + typesof(/obj/effect/loft_shade) + typesof(/obj/effect/loft_ghost))
			free_view_never_tilted[path] = TRUE
	return tilted ? free_view_never_tilted : free_view_never_drawn

/// Returns TRUE for things whose pictures for each player are sent by the code that owns them.
/proc/free_view_drawn_elsewhere(atom/A)
	return istype(A, /obj/effect/sun_tree_shadow) || istype(A, /obj/effect/sun_wall_shadow)

/// Returns TRUE for a floor or wall whose picture shows which way it lies; earth, grass, sand, snow and water look the same every way.
/proc/free_view_turf_shows(turf/T)
	if (istype(T, /turf/wall))
		return TRUE
	if (!istype(T, /turf/floor) || T.overlays.len)
		return FALSE
	if (istype(T, /turf/floor/plating/concrete) && (T.icon_state == "concrete6" || T.icon_state == "concrete7"))
		return FALSE
	return !(istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt) || istype(T, /turf/floor/beach) || istype(T, /turf/floor/winter))

/// Returns TRUE when client C may turn its view freely: not where it follows a pod.
/proc/free_view_allowed(client/C)
	if (!C || !C.mob || !isturf(get_turf(C.eye)))
		return FALSE
	return !C.orbit_map_turn || istype(C.orbit_map_turn, /datum/map_turn/free_view)

// ---------------------------------------------------------------------------
// Civ13 map-turn holder for free_view (keeps client.orbit_map_turn synchronized + Wave 2 plane gating)

/datum/map_turn/free_view/civ13

/datum/map_turn/free_view/civ13/New(client/C)
	if (C && C.orbit_map_turn_made && C.orbit_map_turn_made != src && !QDELETED(C.orbit_map_turn_made))
		qdel(C.orbit_map_turn_made)
	..()
	if (C)
		C.orbit_map_turn_made = src

/datum/map_turn/free_view/civ13/Destroy()
	var/client/C = owner
	. = ..()
	if (C)
		if (C.orbit_map_turn == src)
			C.orbit_map_turn = null
		if (C.orbit_map_turn_made == src)
			C.orbit_map_turn_made = null

/datum/map_turn/free_view/civ13/turned_planes()
	// Dynamically include only world planes that have live content for this client/round (base orbit_map_turn_planes() stays untouched).
	. = list(FLOOR_PLANE, GAME_PLANE)
	var/datum/free_view/civ13/V = owner?.free_view
	if (!istype(V) || !V.ground_light_on)
		. += LIGHTING_MASK_PLANE
	if (!owner || !owner.free_view || owner.free_view.text_plane_on)
		. += CHAT_PLANE
	if (owner && owner.view_squash != 1)
		. += TILT_PLANE
	if (orbit_world() || (owner && owner.orbit_sky))
		. += SPACE_PLANE
	if (free_view_underfloor_count > 0)
		. += UNDERFLOOR_PLANE
	if (free_view_roof_plane_count > 0)
		. += ROOF_PLANE
	if (free_view_concert_light_count > 0)
		. += CONCERT_LIGHT_PLANE
	if (weather_plane_needed(owner))
		. += LIGHTING_PLANE
	if (owner && ishuman(owner.mob))
		var/mob/living/human/H = owner.mob
		if (H.rock_dark_images)
			. += STOREY_DARK_PLANE

/datum/map_turn/free_view/civ13/existing_plane_master(mob/M, plane_num)
	var/datum/hud/HUD = M ? M.hud_used : null
	var/obj/screen/P = HUD ? HUD.plane_masters["[plane_num]"] : null
	if (!P && plane_num == SPACE_PLANE && owner && owner.orbit_sky && !QDELETED(owner.orbit_sky.space_mask))
		P = owner.orbit_sky.space_mask
	return P

/datum/map_turn/free_view/civ13/unturned_matrix(atom/movable/P)
	var/obj/screen/plane_master/own_master = P
	return istype(own_master) ? own_master.own_matrix() : ..()

/datum/map_turn/free_view/civ13/configure_own_plane(atom/movable/map_turn_plane/P, plane_num)
	if (plane_num == CONCERT_LIGHT_PLANE)
		P.blend_mode = BLEND_ADD

/datum/map_turn/free_view/civ13/on_view_changing()
	if (owner)
		owner.hover_name_view_changed()

/datum/map_turn/free_view/civ13/on_lay_hud()
	var/mob/living/human/H = owner ? owner.mob : null
	if (istype(H) && H.hud_used && owner.prefs)
		H.apply_hud_layout()

/datum/map_turn/free_view/civ13/on_zoom_failed()
	orbit_map_turn_zoom_failed(owner)

/datum/map_turn/free_view/civ13/is_hud_tile_pinned(atom/movable/A)
	return A.hud_tile_pinned()

// ---------------------------------------------------------------------------
// Civ13 /datum/free_view adapter subtype

/datum/free_view/civ13
	uses_roof_overlays = TRUE
	weather_plane = GAME_PLANE
	weather_layer = GROUND_WEATHER_LAYER

/// Returns TRUE while only whole quarters can be drawn: the screen is being arranged.
/datum/free_view/proc/flat()
	return owner && owner.hud_edit_mode

/// Drops the sight code's own copy of tree A, which would lean beside the one drawn here.
/datum/free_view/proc/take_tree(atom/A)
	if (owner?.los_presenter && owner.los_presenter.tree_images[A])
		owner.los_presenter.withdraw_tree_image(A)

/datum/free_view/civ13/fv_allowed()
	return free_view_allowed(owner)

/datum/free_view/civ13/fv_flat()
	return owner && owner.hud_edit_mode

/datum/free_view/civ13/fv_hard_pixels()
	return owner && owner.is_preference_enabled(/datum/client_preference/turned_view_hard)

/datum/free_view/civ13/fv_get_turner()
	return istype(owner?.orbit_map_turn, /datum/map_turn/free_view) ? owner.orbit_map_turn : turner

/datum/free_view/civ13/fv_make_turner()
	if (!owner)
		return null
	if (!istype(owner.orbit_map_turn, /datum/map_turn/free_view))
		var/datum/map_turn/free_view/civ13/T = new(owner)
		owner.orbit_map_turn = T
		owner.map_turn = T
	turner = owner.orbit_map_turn
	return turner

/datum/free_view/civ13/fv_on_destroy(client/C)
	if (ground_light_on)
		ground_light_drop(C, C.mob?.hud_used?.plane_masters["[LIGHTING_MASK_PLANE]"])
	C.weather_ground_changed()
	C.refresh_ambient_occlusion()
	if (istype(C.orbit_map_turn, /datum/map_turn/free_view))
		var/datum/map_turn/T = C.orbit_map_turn
		C.orbit_map_turn = null
		if (C.map_turn == T)
			C.map_turn = null
		if (!QDELETED(T))
			qdel(T)
	C.camera_align_update()
	// The lit trees come back.
	C.los_dirty = TRUE
	C.reconcile_geometric_los()

/datum/free_view/civ13/fv_on_cross(next)
	owner?.camera_align_update(FALSE)
	dance_viewed_at = -1

/datum/free_view/civ13/fv_on_leg_drawn()
	owner?.camera_align_apply()

/datum/free_view/civ13/fv_on_look_start()
	owner?.sync_weather_planes()
	if (quarter)
		owner?.turned_ground_update()
	weather_ground_look()
	ground_light_look()

/datum/free_view/civ13/fv_on_first_look()
	process_faction_hud(owner?.mob)

/datum/free_view/civ13/fv_storey_of(atom/A)
	return civ_storey_fast(A)

/datum/free_view/civ13/fv_los_hidden()
	return owner?.los_presenter ? owner.los_presenter.images : null

/datum/free_view/civ13/fv_los_owned()
	return owner?.los_presenter ? owner.los_presenter.owned_images : null

/datum/free_view/civ13/fv_los_tree_images()
	return owner?.los_presenter ? owner.los_presenter.tree_images : null

/datum/free_view/civ13/fv_los_rev()
	return owner?.los_presenter ? owner.los_presenter.last_refresh : 0

/datum/free_view/civ13/fv_take_tree(atom/A)
	take_tree(A)

/datum/free_view/civ13/fv_is_tall_tree(atom/A)
	return (A.opacity && root_tree_family(A)) || A.view_overhead() || istype(A, /obj/structure/vehicleparts/movement/sail) // it reaches into the screen from a tile below it

/datum/free_view/civ13/fv_never_drawn(tilted)
	return free_view_never(tilted)

/datum/free_view/civ13/fv_item_pile_images()
	return owner ? owner.item_pile_images : null

/datum/free_view/civ13/fv_loft_blanked()
	if (owner && ishuman(owner.mob))
		var/mob/living/human/H = owner.mob
		return H.loft_under_blanks
	return null

/datum/free_view/civ13/fv_loft_wall_blanked(atom/A)
	if (owner && ishuman(owner.mob))
		var/mob/living/human/H = owner.mob
		return !!(H.loft_wall_blanks && H.loft_wall_blanks[A])
	return FALSE

/datum/free_view/civ13/fv_text_rise(image/I)
	return istype(I, /image/map_mark) ? I.pixel_z : 0

/datum/free_view/civ13/fv_roof_overlay_of(atom/A)
	if (istype(A, /obj/roof))
		var/obj/roof/R = A
		return R.roof_overlay
	return null

/datum/free_view/civ13/fv_roof_hidden_set()
	if (owner && ishuman(owner.mob))
		var/mob/living/human/H = owner.mob
		return H.roofs_hidden
	return null

/datum/free_view/civ13/fv_roof_lifted_set()
	if (owner && ishuman(owner.mob))
		var/mob/living/human/H = owner.mob
		return H.rock_roofs_lifted
	return null

/datum/free_view/civ13/fv_atom_stands(atom/A)
	return A.view_stands()

/datum/free_view/civ13/fv_atom_turns_itself(atom/A)
	return A.view_turns_itself()

/datum/free_view/civ13/fv_atom_same_every_way(atom/A)
	return A.view_same_every_way()

/datum/free_view/civ13/fv_atom_keeps_picture(atom/A)
	return A.view_keeps_picture()

/datum/free_view/civ13/fv_atom_covers_floor(atom/A)
	return istype(A, /obj/covers) && A.view_covers_floor()

/datum/free_view/civ13/fv_atom_flies(atom/A)
	return A.view_flies()

/datum/free_view/civ13/fv_is_floor_turf(turf/T)
	return istype(T, /turf/floor)

/datum/free_view/civ13/fv_is_wall_turf(turf/T)
	return istype(T, /turf/wall)

/datum/free_view/civ13/fv_turf_shows(turf/T)
	return free_view_turf_shows(T)

/datum/free_view/civ13/fv_turf_always_check(turf/T)
	return istype(T, /turf/floor/trench)

/datum/free_view/civ13/fv_is_item(atom/A)
	return isitem(A)

/datum/free_view/civ13/fv_weather_area_stands(area/A)
	return is_wet_weather_icon(A.icon_state)

/datum/free_view/civ13/fv_weather_shows(area/A)
	return A.plane == LIGHTING_PLANE && A.icon_state && !owner?.weather_out_of_sight()

/datum/free_view/civ13/fv_drawn_elsewhere(atom/A)
	return free_view_drawn_elsewhere(A)

/datum/free_view/civ13/fv_passing_picture(atom/A, stands, list/angles, each, list/sets)
	return passing_picture(A, stands, angles, each, sets)

// ---- Civ13 game-content delegates (controls, riding, hauling, pits, models, vehicles) ----

/datum/free_view/civ13/fv_walk_turned()
	walk_turned()

/datum/free_view/civ13/fv_draw_north(list/angles, each)
	draw_north(angles, each)

/datum/free_view/civ13/fv_drop_north()
	drop_north()

/datum/free_view/civ13/fv_north_known()
	return north_known()

/datum/free_view/civ13/fv_carrier(turf/T)
	return free_view_carrier(T)

/datum/free_view/civ13/fv_ride_passes()
	ride_passes()

/datum/free_view/civ13/fv_ride_floor()
	return ride_floor()

/datum/free_view/civ13/fv_run_trip(image/free_view_picture/P, list/matrices, list/angles, each)
	run_trip(P, matrices, angles, each)

/datum/free_view/civ13/fv_tilt_model(atom/A)
	return tilt_model(A)

/datum/free_view/civ13/fv_model_picture(atom/A, list/model)
	return model_picture(A, model)

/datum/free_view/civ13/fv_run_model(atom/A, list/pic, list/angles, each, list/sets)
	run_model(A, pic, angles, each, sets)

/datum/free_view/civ13/fv_standing_layer(atom/A)
	return standing_layer(A)

/datum/free_view/civ13/fv_tilt_colour(atom/A)
	return tilt_colour(A)

/datum/free_view/civ13/fv_tilt_own_light(atom/A)
	return tilt_own_light(A)

/datum/free_view/civ13/fv_under_vehicle_roof(atom/A)
	return under_vehicle_roof(A)

/datum/free_view/civ13/fv_vehicle_roofs_note()
	vehicle_roofs_note()

/datum/free_view/civ13/fv_vehicle_tops_ahead(list/seen)
	return vehicle_tops_ahead(seen)

/datum/free_view/civ13/fv_vehicle_tops_update()
	vehicle_tops_update()

/datum/free_view/civ13/fv_vehicles_clear()
	vehicles_clear()

/datum/free_view/civ13/fv_car_opened(atom/A)
	return car_opened(A)

/datum/free_view/civ13/fv_car_over(turf/T)
	return tilt_car_over(T)

/datum/free_view/civ13/fv_on_deck(atom/A)
	return tilt_on_deck(A)

/datum/free_view/civ13/fv_in_pit(atom/A)
	return tilt_in_pit(A)

/datum/free_view/civ13/fv_has_vehicle_offset_riders()
	return !!length(vehicle_offset_riders)

/datum/free_view/civ13/fv_step_slide_pending(mob/M)
	if (isliving(M))
		var/mob/living/L = M
		return L.step_slide_pending()
	return FALSE

/datum/free_view/civ13/fv_swing_rows(list/was_at, angle, time, steps, px, py)
	swing_rows(was_at, angle, time, steps, px, py)

/datum/free_view/civ13/fv_rows_look(list/things)
	rows_look(things)

/datum/free_view/civ13/fv_row_look(atom/A)
	row_look(A)

/datum/free_view/civ13/fv_riders_look()
	riders_look()

/datum/free_view/civ13/fv_lowered_look(tilted)
	lowered_look(tilted)

/datum/free_view/civ13/fv_model_for(atom/A, list/model)
	return model_for(A, model)

/datum/free_view/civ13/fv_lying_wheels_off(atom/A)
	return lying_wheels_off(A)

/datum/free_view/civ13/fv_lying_pieces(atom/A)
	return lying_pieces(A)

/datum/free_view/civ13/fv_order_turns_in_tile(atom/A)
	return order_turns_in_tile(A)

/datum/free_view/civ13/fv_order_in_tile(atom/A, bearing)
	return order_in_tile(A, bearing)

/datum/free_view/civ13/fv_straight_loads(list/seen, list/angles, each)
	straight_loads(seen, angles, each)

/datum/free_view/civ13/fv_tilt_car_covers(atom/A)
	return tilt_car_covers(A)

// ---------------------------------------------------------------------------
// Keybinding verbs (pinned by tests/action_keybindings/test_keybindings.py)

/// Hidden verb: starts turning the view anticlockwise.
/client/verb/view_left_down()
	set name = "view-left-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_left", TRUE)
	if (!free_view && !free_view_allowed(src))
		to_chat(src, SPAN_NOTICE("You can't turn the view here."))
		return
	free_view_hold(-1)

/// Hidden verb: stops turning the view anticlockwise.
/client/verb/view_left_up()
	set name = "view-left-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_left", FALSE)
	free_view_hold(0, -1)

/// Hidden verb: starts turning the view clockwise.
/client/verb/view_right_down()
	set name = "view-right-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_right", TRUE)
	if (!free_view && !free_view_allowed(src))
		to_chat(src, SPAN_NOTICE("You can't turn the view here."))
		return
	free_view_hold(1)

/// Hidden verb: stops turning the view clockwise.
/client/verb/view_right_up()
	set name = "view-right-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_right", FALSE)
	free_view_hold(0, 1)

/// Squares the view to the nearest quarter, and a view that is square already to the north.
/client/verb/view_square_down()
	set name = "view-square-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_square", TRUE)
	free_view_square()

/// Hidden verb: releases the key that squares the view.
/client/verb/view_square_up()
	set name = "view-square-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_square", FALSE)
