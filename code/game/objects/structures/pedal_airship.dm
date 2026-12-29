// Pedal airship: a one-person gas bag with a pedal-driven propeller. It shares
// the bicycle's seat, load and stamina rules (bicycle.dm) and the planes' sky:
// aloft it rides in the sky storey of the level it rose from, as the planes do
// (aircraft_surface_flight.dm), over the people, trees and low walls on the
// ground and stopped by roofs, upper storeys and cliffs. One already up on an
// open-air level from before rides on there until it comes down. It is
// buoyant, not winged: it rises and sinks on the spot, hovers when the rider
// stops or tires, and drifts down by itself if it ever loses its rider. No
// engine, fuel or crash damage.

// Carried load, as a share of carrying capacity, above which it cannot lift.
#define PEDAL_AIRSHIP_LIFT_LIMIT 1
// Stamina spent pedaling up to flying height.
#define PEDAL_AIRSHIP_RISE_COST 5
#define PEDAL_AIRSHIP_RISE_TIME 30
#define PEDAL_AIRSHIP_SINK_TIME 20
// How far (in tiles) a forced descent looks for clear ground.
#define PEDAL_AIRSHIP_SET_DOWN_SEARCH 6

var/global/list/aloft_pedal_airships = list()

// Open air holds an airship that is aloft and its rider (aircraft_holds).
/// Returns TRUE when A is aboard a pedal airship that is aloft over turf T.
/proc/pedal_airship_holds(turf/T, atom/movable/A)
	for (var/obj/structure/vehicle/bicycle/airship/S in T) // any storey: the storey is checked below
		if (S.aloft && (A == S || (A in S.ontop)))
			return TRUE
	return FALSE

/// Returns TRUE when a pedal airship can lift the given load ratio.
/proc/pedal_airship_can_lift(load_ratio)
	return load_ratio <= PEDAL_AIRSHIP_LIFT_LIMIT

/obj/item/vehicleparts/wheel/handle/bicycle/airship
	name = "airship tiller"
	desc = "Use to start or stop pedaling the propeller. The secondary action brakes, and when you are stopped it rises from the ground or sinks back to it. Direction keys steer."

/obj/structure/vehicle/bicycle/airship
	name = "pedal airship"
	desc = "A gas bag over a one-seat gondola with a pedal-driven propeller. Drag yourself onto it, then use the tiller's secondary action to rise, use the tiller to pedal, and stop and use the secondary action again to sink back down. It cannot lift more than you could carry on foot, and a load makes it slow."
	icon = 'icons/obj/vehicles/pedal_airship.dmi'
	icon_state = "airship"
	pixel_x = -16
	overlay_state = "airship_overlay"
	control_type = /obj/item/vehicleparts/wheel/handle/bicycle/airship
	pedal_fastest = 3
	pedal_slowest = 12
	// The rider stands in the basket.
	rider_lift = 0
	vehicle_m_delay = 2
	var/aloft = FALSE
	var/tmp/changing_height = FALSE
	var/tmp/obj/effect/aircraft_shadow/shadow // owned
	var/tmp/turf/shadow_turf
	var/tmp/crosswind_accum = 0
	var/tmp/airship_tick_due = 0
	// It and its rider, marked aboard it in the sky storey (aircraft_surface_flight.dm).
	var/tmp/list/aloft_aboard

/obj/structure/vehicle/bicycle/airship/persistence_runtime_var(key)
	return (key in list("aloft", "changing_height", "shadow", "shadow_turf", "crosswind_accum", "airship_tick_due", "aloft_aboard")) || ..()

/// Returns TRUE when it is aloft in the sky storey of its own level rather than over an open-air level.
/obj/structure/vehicle/bicycle/airship/proc/aloft_on_surface()
	return aloft && isturf(loc) && !istype(loc, /turf/sky)

// Why it cannot rise from or float onto T in the sky storey, or null: a roof,
// an upper storey, a ladder, a cliff or wall, or something else up there.
/// Returns a name for what blocks the sky storey at T for this airship, or null.
/obj/structure/vehicle/bicycle/airship/proc/sky_block(turf/T)
	if (!T)
		return "the edge of the world"
	if (locate(/obj/roof) in T)
		return "a roof"
	return air_sky_obstacle(T, src)

/obj/structure/vehicle/bicycle/airship/mount_hint()
	return "Use the tiller's secondary action to rise, the tiller to pedal, and click the airship to get off once it is back on the ground."

// Open air it can float in: no floor or roof, nothing solid.
/// Returns TRUE when turf T is open sky with nothing solid in the way of an airship.
/proc/pedal_airship_open_air(turf/T)
	if (!istype(T, /turf/sky/building) || (locate(/obj/covers) in T))
		return FALSE
	for (var/obj/O in storey_contents_at(T, 0))
		if (O.density && !istype(O, /obj/structure/vehicle/bicycle/airship))
			return FALSE
	return TRUE

// Why it cannot settle on ground tile G, or null when it can: dry, solid, clear.
/// Returns text describing what blocks landing on turf G, or null if it is clear.
/obj/structure/vehicle/bicycle/airship/proc/landing_block(turf/G)
	if (!G)
		return "nothing"
	if (!istype(G, /turf/floor) || G.density || istype(G, /turf/floor/broken_floor) || !G.aircraft_rough_ground())
		return "\the [G]"
	for (var/obj/O in G) // any storey: the storey is checked below
		if (O.density && O != src && O.aloft_in != src)
			return "\the [O]"
	for (var/mob/living/L in storey_contents_at(G, 0))
		if (L.density && !(L in ontop))
			return "[L]"
	return null

/// Returns the turf on the level below the airship, or the ground under it in the sky storey, or null.
/obj/structure/vehicle/bicycle/airship/proc/ground_turf()
	if (aloft_on_surface())
		return loc
	var/below = multiz_level_below(z)
	return below ? locate(x, y, below) : null

/// Sets whether the airship is aloft and tracks it in the aloft list.
/obj/structure/vehicle/bicycle/airship/proc/set_aloft(state)
	aloft = state
	if (state)
		aloft_pedal_airships |= src
		// In the sky storey it and its rider are aboard (aircraft_surface_flight.dm).
		if (aloft_on_surface())
			aloft_mark(src, src)
			for (var/mob/living/M in ontop)
				aloft_mark(M, src)
	else
		aloft_pedal_airships -= src
		for (var/atom/movable/M in (aloft_aboard ? aloft_aboard.Copy() : list()))
			if (M.aloft_in == src)
				aloft_unmark(M)
		aloft_aboard = null

// Moves the airship and whoever sits in it to T. Rising and sinking are whole
// tiles: one pedalled along by pixels squares on its tile first.
/// Moves the airship and its riders to turf T.
/obj/structure/vehicle/bicycle/airship/proc/float_to(turf/T)
	vehicle_offset_release()
	var/list/riders = ontop.Copy()
	release_carriage_glides()
	forceMove(T)
	for (var/mob/living/M in riders)
		M.forceMove(T)
	update_flight_visuals()
	update_icon()

/obj/structure/vehicle/bicycle/airship/secondary_control(mob/living/human/H)
	if (moving)
		stopmovementloop()
		to_chat(H, SPAN_NOTICE("You stop pedaling. The airship hangs where it is."))
		return
	if (aloft)
		descend(H)
	else
		ascend(H)

/// Lifts the airship one level up with rider H. Returns FALSE when it cannot.
/obj/structure/vehicle/bicycle/airship/proc/ascend(mob/living/human/H)
	if (changing_height || aloft || !rider_ready())
		return FALSE
	// It rises into the sky storey of its own level (aircraft_surface_flight.dm).
	if (flight_on_surface(z) && !istype(loc, /turf/sky))
		return ascend_to_sky_storey(H)
	var/up = multiz_level_above(z)
	var/turf/sky = up ? locate(x, y, up) : null
	if (!sky || !istype(sky, /turf/sky/building))
		to_chat(H, SPAN_WARNING("There is no open sky above this place to fly into."))
		return FALSE
	if ((locate(/obj/roof) in loc) || !pedal_airship_open_air(sky))
		to_chat(H, SPAN_WARNING("Something overhead is in the way. Rise from open ground."))
		return FALSE
	if (bag_too_holed())
		to_chat(H, SPAN_WARNING("The gas bag is too badly holed to lift anything. Patch it with cloth."))
		return FALSE
	if (!pedal_airship_can_lift(bicycle_load_ratio(bicycle_carried_weight(H), H.getStatCoeff("strength")) / max(0.01, bag_lift())))
		to_chat(H, SPAN_WARNING("The airship strains but cannot lift you. Carry less[bag_holes ? ", or patch the gas bag" : ""]."))
		return FALSE
	if (H.getStat("stamina") < PEDAL_AIRSHIP_RISE_COST)
		to_chat(H, SPAN_WARNING("You are too tired to pedal it off the ground."))
		return FALSE
	changing_height = TRUE
	H.visible_message(SPAN_NOTICE("[H] pedals hard and \the [src] starts to lift."), SPAN_NOTICE("You pedal hard and \the [src] starts to lift."))
	var/done = do_after(H, PEDAL_AIRSHIP_RISE_TIME, src)
	changing_height = FALSE
	// The rider, the load and the sky may all have changed during the climb.
	if (!done || aloft || !rider_ready() || multiz_level_above(z) != up || (locate(/obj/roof) in loc) || !pedal_airship_open_air(sky))
		return FALSE
	if (bag_too_holed() || !pedal_airship_can_lift(bicycle_load_ratio(bicycle_carried_weight(H), H.getStatCoeff("strength")) / max(0.01, bag_lift())) || H.getStat("stamina") < PEDAL_AIRSHIP_RISE_COST)
		return FALSE
	H.stats["stamina"][1] = max(0, H.stats["stamina"][1] - PEDAL_AIRSHIP_RISE_COST)
	visible_message(SPAN_NOTICE("\The [src] floats up and away."))
	set_aloft(TRUE)
	float_to(sky)
	to_chat(H, SPAN_NOTICE("You are aloft. Use the tiller to pedal; stop and use its secondary action to sink back down."))
	return TRUE

/// Checks whether rider H can lift it now, telling H why not. Returns TRUE when it can.
/obj/structure/vehicle/bicycle/airship/proc/rise_ready(mob/living/human/H)
	var/hit = sky_block(loc)
	if (hit)
		to_chat(H, SPAN_WARNING("Something overhead is in the way: [hit]. Rise from open ground."))
		return FALSE
	if (bag_too_holed())
		to_chat(H, SPAN_WARNING("The gas bag is too badly holed to lift anything. Patch it with cloth."))
		return FALSE
	if (!pedal_airship_can_lift(bicycle_load_ratio(bicycle_carried_weight(H), H.getStatCoeff("strength")) / max(0.01, bag_lift())))
		to_chat(H, SPAN_WARNING("The airship strains but cannot lift you. Carry less[bag_holes ? ", or patch the gas bag" : ""]."))
		return FALSE
	if (H.getStat("stamina") < PEDAL_AIRSHIP_RISE_COST)
		to_chat(H, SPAN_WARNING("You are too tired to pedal it off the ground."))
		return FALSE
	return TRUE

/// Lifts the airship with rider H into the sky storey over where it stands. Returns FALSE when it cannot.
/obj/structure/vehicle/bicycle/airship/proc/ascend_to_sky_storey(mob/living/human/H)
	if (!rise_ready(H))
		return FALSE
	var/turf/from = loc
	changing_height = TRUE
	H.visible_message(SPAN_NOTICE("[H] pedals hard and \the [src] starts to lift."), SPAN_NOTICE("You pedal hard and \the [src] starts to lift."))
	var/done = do_after(H, PEDAL_AIRSHIP_RISE_TIME, src)
	changing_height = FALSE
	// The rider, the load and the sky may all have changed during the climb.
	if (!done || aloft || !rider_ready() || loc != from || !rise_ready(H))
		return FALSE
	H.stats["stamina"][1] = max(0, H.stats["stamina"][1] - PEDAL_AIRSHIP_RISE_COST)
	visible_message(SPAN_NOTICE("\The [src] floats up and away."))
	set_aloft(TRUE)
	update_flight_visuals()
	update_icon()
	to_chat(H, SPAN_NOTICE("You are aloft. Use the tiller to pedal; stop and use its secondary action to sink back down."))
	return TRUE

/// Lowers the airship one level with rider H. Returns FALSE when it cannot.
/obj/structure/vehicle/bicycle/airship/proc/descend(mob/living/human/H)
	if (changing_height || !aloft || !rider_ready() || snagged)
		return FALSE
	var/turf/G = ground_turf()
	var/hit = landing_block(G)
	if (hit)
		to_chat(H, SPAN_WARNING("You cannot settle here: [hit] is right below you. Find dry, clear ground."))
		return FALSE
	changing_height = TRUE
	to_chat(H, SPAN_NOTICE("You let \the [src] sink."))
	var/done = do_after(H, PEDAL_AIRSHIP_SINK_TIME, src)
	changing_height = FALSE
	if (!done || !aloft || !rider_ready() || ground_turf() != G || landing_block(G))
		return FALSE
	set_aloft(FALSE)
	float_to(G)
	visible_message(SPAN_NOTICE("\The [src] settles onto the ground."))
	return TRUE

// A forced descent: no rider at the tiller, a save restored in mid air, or the
// airship coming apart. Straight down where that is clear, else the nearest
// clear ground, else straight down anyway. Nobody is hurt.
/// Sets the airship down on the ground. Returns FALSE when it is not aloft or is snagged.
/obj/structure/vehicle/bicycle/airship/proc/set_down()
	if (!aloft || snagged)
		return FALSE
	stopmovementloop()
	var/turf/G = ground_turf()
	var/turf/best = null
	if (G && !landing_block(G))
		best = G
	else if (G)
		for (var/r = 1, r <= PEDAL_AIRSHIP_SET_DOWN_SEARCH && !best, r++)
			for (var/turf/T in range(r, G))
				if (!landing_block(T))
					best = T
					break
	// Over a forest with no clear ground near: it snags in the tree below.
	var/obj/structure/wild/tree = (!best && G) ? air_hull_tree(G) : null
	if (tree)
		snag_in_tree(G, tree)
		return FALSE
	if (!best)
		best = G
	set_aloft(FALSE)
	if (!best)
		clear_flight_visuals()
		return FALSE
	// Anyone left on its tile comes down with it rather than hanging in the air
	// (in the sky storey whoever stands there is already on the ground).
	var/list/stranded = list()
	for (var/mob/living/M in storey_contents(loc, src))
		if (!(M in ontop) && istype(loc, /turf/sky))
			stranded += M
	float_to(best)
	for (var/mob/living/M in stranded)
		M.forceMove(best)
	visible_message(SPAN_NOTICE("\The [src] drifts down and settles on the ground."))
	return TRUE

// The propeller only pulls it through the air.
/obj/structure/vehicle/bicycle/airship/startmovementloop()
	if (changing_height || snagged)
		return
	if (!aloft)
		if (driver)
			to_chat(driver, SPAN_WARNING("The propeller only pulls it through the air. Use the tiller's secondary action to rise first."))
		return
	..()

/obj/structure/vehicle/bicycle/airship/do_vehicle_check()
	if (!rider_ready() || changing_height || !aloft)
		return FALSE
	var/turf/T = get_step(src, driver.dir)
	// In the sky storey it floats over the ground; roofs, upper storeys, cliffs
	// and the map edge stop it.
	if (aloft_on_surface())
		return T && !sky_block(T)
	// It floats over open air only; upper storeys and the map edge stop it.
	return T && pedal_airship_open_air(T)

// Nothing on the ground reaches it: no rough ground, snow or slopes.
/obj/structure/vehicle/bicycle/airship/ground_ahead(turf/start, turf/target)
	return list(FALSE, FALSE, 0)

/obj/structure/vehicle/bicycle/airship/slope_delay(turf/start, turf/target, interval)
	return 0

/// Returns the calibrated flight delay in ds/tile, adjusted for headwind/tailwind.
/obj/structure/vehicle/bicycle/airship/proc/airship_flight_delay(raw_delay, m_dir)
	var/calibrated = raw_delay * 0.666
	var/turf/T = get_turf(src)
	var/wind_mult = vehicle_wind_groundspeed_factor(m_dir, T, 12, 0.65, 1.50)
	var/step_ds = round(CEILING(calibrated * wind_mult - 0.001, world.tick_lag), 0.1)
	return clamp(step_ds, 1.6, pedal_slowest)

/// Accumulates crosswind drift aloft and shifts one tile leeward when safe.
/obj/structure/vehicle/bicycle/airship/proc/airship_crosswind_step(m_dir)
	if (!aloft || changing_height || snagged || QDELETED(src) || !driver || !moving)
		return FALSE
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/drift_dir = vehicle_crosswind_drift_dir(m_dir, T, 5)
	if (!drift_dir)
		crosswind_accum = max(0, crosswind_accum - 0.25)
		return FALSE
	crosswind_accum += clamp(weather_wind_ms_at(T) / 5, 0.5, 2.5) * 0.2
	if (crosswind_accum < 1)
		return FALSE
	crosswind_accum -= 1
	var/turf/dest = get_step(src, drift_dir)
	if (!dest || dest.x < 1 || dest.y < 1 || dest.x > world.maxx || dest.y > world.maxy)
		crosswind_accum = 0
		return FALSE
	if (istype(dest, /turf/wall/indestructable/black))
		crosswind_accum = 0
		return FALSE
	if ((T.vehicle_transforming && !QDELETED(T.vehicle_transforming)) || (dest.vehicle_transforming && !QDELETED(dest.vehicle_transforming)))
		crosswind_accum = 0
		return FALSE
	var/area/A = get_area(dest)
	if (map && A && map.caribbean_blocking_area_types.Find(A.type))
		if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
			crosswind_accum = 0
			return FALSE
	if (map && map.check_caribbean_block(driver, dest))
		crosswind_accum = 0
		return FALSE
	if (aloft_on_surface() ? sky_block(dest) : !pedal_airship_open_air(dest))
		crosswind_accum = 0
		return FALSE
	float_to(dest)
	return TRUE

/obj/structure/vehicle/bicycle/airship/do_move(m_dir = null, interval = null)
	. = ..()
	if (.)
		var/raw = vehicle_m_delay
		var/calibrated = airship_flight_delay(raw, m_dir || driver?.dir)
		vehicle_m_delay = calibrated
		var/base_due = (airship_tick_due < world.time - raw) ? world.time : airship_tick_due
		airship_tick_due = CEILING(base_due + calibrated - 0.001, world.tick_lag)
		pedal_next_move = max(world.time, airship_tick_due - 0.01)
	if (aloft)
		if (.)
			airship_crosswind_step(m_dir || driver?.dir)
		update_flight_visuals()
		// What is aboard stays drawn over the roofs (aircraft_surface_flight.dm).
		for (var/atom/movable/M in aloft_aboard)
			aloft_draw(M)

/obj/structure/vehicle/bicycle/airship/attack_hand(mob/living/human/user)
	if (aloft && (user in ontop))
		if (!retake_controls(user))
			to_chat(user, SPAN_WARNING("You cannot get off up here. Stop, then use the tiller's secondary action to sink to the ground."))
		return
	..()

/obj/structure/vehicle/bicycle/airship/attackby(obj/item/weapon/W, mob/living/human/user)
	if (istype(W, /obj/item/stack/material/cloth) && bag_holes && patch_bag(W, user))
		return
	if (aloft && (user in ontop) && istype(W, /obj/item/vehicleparts/wheel))
		to_chat(user, SPAN_WARNING("You cannot get off up here. Stop, then use the tiller's secondary action to sink to the ground."))
		return
	..()

// Losing its rider in the air, however that happens, brings it down first.
/obj/structure/vehicle/bicycle/airship/unbuckle_mob()
	set_down()
	. = ..()
	// Whoever got off (thrown out over a tree) is no longer aboard it.
	for (var/atom/movable/M in (aloft_aboard ? aloft_aboard.Copy() : list()))
		if (M != src && M.aloft_in == src && !(M in ontop))
			aloft_unmark(M)

/obj/structure/vehicle/bicycle/airship/driver_died(mob/living/human/H)
	if (H == driver)
		set_down()
	return ..()

/obj/structure/vehicle/bicycle/airship/safety_check()
	..()
	if (aloft && !driver && !gcDestroyed)
		set_down()

/obj/structure/vehicle/bicycle/airship/persistence_restore_finished()
	..()
	if (istype(loc, /turf/sky/building))
		set_aloft(TRUE)
		addtimer(CALLBACK(src, PROC_REF(set_down)), 1)

/obj/structure/vehicle/bicycle/airship/Destroy()
	. = ..()
	set_aloft(FALSE)
	clear_flight_visuals()

// The airship's shadow on the ground. Like the planes' (aircraft_view.dm), it
// lives in nullspace and is drawn through turf vis_contents, which saves never
// record. The rider sees the ground through the open-air view every upper level
// has (open_air_view.dm); a second view of ground turfs drew over it washed out
// and kept resending those turfs.
/// Updates the shadow and other visuals shown while the airship is aloft.
/obj/structure/vehicle/bicycle/airship/proc/update_flight_visuals()
	var/turf/here = get_turf(src)
	var/turf/below = aloft ? ground_turf() : null
	if (!here || !below || (!istype(here, /turf/sky/building) && !aloft_on_surface()))
		clear_flight_visuals()
		return
	if (!shadow)
		shadow = new
		shadow.loc = null
	shadow.appearance = appearance
	shadow.name = "shadow"
	shadow.mouse_opacity = 0
	shadow.appearance_flags = KEEP_TOGETHER | RESET_TRANSFORM
	shadow.color = "#000000"
	shadow.alpha = 90
	shadow.plane = FLOOR_PLANE
	shadow.layer = TURF_LAYER + 0.05
	shadow.pixel_x = pixel_x + 12
	shadow.pixel_y = -12
	if (shadow_turf != below)
		if (shadow_turf)
			shadow_turf.vis_contents -= shadow
		shadow_turf = below
		below.vis_contents += shadow

/// Removes the airship's flight shadow visuals.
/obj/structure/vehicle/bicycle/airship/proc/clear_flight_visuals()
	if (shadow_turf)
		shadow_turf.vis_contents -= shadow
	shadow_turf = null
	if (shadow)
		qdel(shadow)
	shadow = null

#undef PEDAL_AIRSHIP_SET_DOWN_SEARCH
#undef PEDAL_AIRSHIP_SINK_TIME
#undef PEDAL_AIRSHIP_RISE_TIME
#undef PEDAL_AIRSHIP_RISE_COST
#undef PEDAL_AIRSHIP_LIFT_LIMIT
