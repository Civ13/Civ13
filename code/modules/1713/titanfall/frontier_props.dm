// How the Frontier's things look: cover, stations, terminals, the drop pod, the evacuation ship and the energy wall.
//
// The pictures come from tests/sprites/create_frontier_structures.py, flat and from every side. A big flat picture is
// centred on its tile by pixel_w and pixel_z, which tilt_model_hung() gives back for the pictures from every side.
// Nothing here decides when a pod or a ship arrives or who gets out: frontier_ai.dm and frontier_maps.dm do.

#define POD_FALL_TIME 9
#define SHIP_FLIGHT_TIME 32
#define SHIP_CLIMB_TIME 34
#define SHIP_HEIGHT 620 // pixels up, more than half a screen
#define FRONTIER_WATCH_RANGE 20 // tiles from which somebody sees a pod come down

/// Shows another picture of a thing that also has them from every side.
/obj/proc/frontier_look(state)
	if (icon_state == state)
		return
	icon_state = state
	free_views_changed(src)

/// Returns TRUE when a player is near enough to T to see what comes down there.
/proc/frontier_watched(turf/T)
	if (!isturf(T))
		return FALSE
	for (var/client/C in clients)
		var/turf/at = get_turf(C.eye)
		if (at && at.z == T.z && get_dist(at, T) <= FRONTIER_WATCH_RANGE)
			return TRUE
	return discord_watcher_near(T)

// ---- Cover ----

/obj/structure/frontier_barricade
	icon = 'icons/obj/frontier/structures.dmi'
	icon_state = "half"
	pixel_w = -8
	tilt_icon = 'icons/obj/frontier/structures.dmi'
	tilt_state = "="
	tilt_foot = 16

/obj/structure/frontier_barricade/full
	icon_state = "full"
	layer = MOB_LAYER + 0.1 // it hides whoever stands behind it

/obj/structure/frontier_barricade/tilt_model_hung()
	return list(-8, 0)

/// Shows how much of it is left.
/obj/structure/frontier_barricade/proc/wear_drawn()
	var/left = health / max(1, max_health)
	frontier_look("[full_cover ? "full" : "half"][left > 0.66 ? "" : (left > 0.33 ? "-worn" : "-torn")]")

/// Draws it breaking apart.
/obj/structure/frontier_barricade/proc/break_drawn()
	if (isturf(loc))
		new /obj/effect/frontier/small/puff(loc)

// ---- Stations and terminals ----

/obj/structure/frontier_med_dispenser
	icon = 'icons/obj/frontier/structures.dmi'
	icon_state = "dispenser3"
	pixel_w = -8
	tilt_icon = 'icons/obj/frontier/structures.dmi'
	tilt_state = "="
	tilt_foot = 16

/obj/structure/frontier_med_dispenser/tilt_model_hung()
	return list(-8, 0)

/// Lights as many of its lamps as it has charges.
/obj/structure/frontier_med_dispenser/proc/charges_drawn()
	frontier_look("dispenser[clamp(charges, 0, 3)]")

/obj/structure/frontier_objective
	icon = 'icons/obj/frontier/structures.dmi'
	icon_state = "conduit"
	pixel_w = -8
	tilt_icon = 'icons/obj/frontier/structures.dmi'
	tilt_state = "="
	tilt_foot = 16

/obj/structure/frontier_objective/intel_terminal
	icon_state = "intel"

/obj/structure/frontier_objective/tilt_model_hung()
	return list(-8, 0)

/obj/structure/extraction_hideout_prop
	icon = 'icons/obj/frontier/structures.dmi'
	icon_state = "racks1"
	pixel_w = -8
	tilt_icon = 'icons/obj/frontier/structures.dmi'
	tilt_state = "="
	tilt_foot = 16

/obj/structure/extraction_hideout_prop/tilt_model_hung()
	return list(-8, 0)

/// Shows the station of its room at the level it has.
/obj/structure/extraction_hideout_prop/proc/level_drawn()
	frontier_look("[room_id][clamp(room_level, 1, 3)]")

// The house's and the hub's stations are effects, which have no tilt_icon.
/obj/effect/extraction_hub_terminal/tilt_own_model()
	return list('icons/obj/frontier/structures.dmi', "=", null, 16)

/obj/effect/extraction_hub_terminal/tilt_model_hung()
	return list(-8, 0)

/obj/effect/extraction_house_marker/tilt_own_model()
	return list('icons/obj/frontier/structures.dmi', "=", null, 16)

/obj/effect/extraction_house_marker/tilt_model_hung()
	return list(-8, 0)

/obj/effect/extraction_drop_box/tilt_own_model()
	return list('icons/obj/frontier/structures.dmi', "=", null, 16)

/obj/effect/extraction_drop_box/tilt_model_hung()
	return list(-8, 0)

/obj/effect/extraction_hub_guide/tilt_own_model()
	return list('icons/obj/frontier/structures.dmi', "=", null, 16)

/obj/effect/extraction_hub_guide/tilt_model_hung()
	return list(-8, 0)

/obj/effect/extraction_shooting_range_console/tilt_own_model()
	return list('icons/obj/frontier/structures.dmi', "=", null, 16)

/obj/effect/extraction_shooting_range_console/tilt_model_hung()
	return list(-8, 0)

// ---- The energy wall ----

/obj/structure/pilot_awall
	icon = 'icons/obj/frontier/structures.dmi'
	icon_state = "wall"
	pixel_w = -8
	layer = MOB_LAYER + 0.1
	tilt_icon = 'icons/obj/frontier/structures.dmi'
	tilt_state = "="
	tilt_foot = 16
	tilt_turns = TRUE
	tilt_glows = TRUE

/obj/structure/pilot_awall/tilt_model_hung()
	return list(-8, 0)

// ---- The drop pod ----

/obj/structure/frontier_drop_pod
	icon = 'icons/obj/frontier/drop_pod.dmi'
	icon_state = "pod"
	pixel_w = -24
	pixel_z = -16
	layer = MOB_LAYER + 0.1
	tilt_icon = 'icons/obj/frontier/drop_pod.dmi'
	tilt_state = "="
	tilt_foot = 32
	/// Whether it is still on its way down.
	var/tmp/falling = FALSE
	/// Who gets out once it is down. Lazy.
	var/tmp/list/aboard = null

/obj/structure/frontier_drop_pod/tilt_model_hung()
	return list(-24, -16)

/// Shows it coming down onto its tile, when anybody is there to see it.
/obj/structure/frontier_drop_pod/proc/fall_in()
	if (!frontier_watched(loc))
		return
	falling = TRUE
	invisibility = 101
	new /obj/effect/frontier/falling/pod(loc)
	addtimer(CALLBACK(src, PROC_REF(landed)), POD_FALL_TIME)

/// Stands it on the ground, in place of the picture that fell, and opens it when its squad is waiting in it.
/obj/structure/frontier_drop_pod/proc/landed()
	falling = FALSE
	invisibility = initial(invisibility)
	for (var/obj/effect/frontier/falling/pod/F in loc) // any storey: the fall ends on this tile
		qdel(F)
	if (isturf(loc))
		new /obj/effect/frontier/dust(loc)
		new /obj/effect/frontier/ground/scorch(loc)
	if (deployed)
		opened()

/// Shows unit getting out: once the pod is down, if it is still falling.
/obj/structure/frontier_drop_pod/proc/lets_out(mob/living/simple_animal/hostile/human/frontier/unit)
	if (falling)
		unit.inside = TRUE
		unit.invisibility = 101
	LAZYADD(aboard, unit)

/// Opens its hatches, and has everyone in it step out to where they stand.
/obj/structure/frontier_drop_pod/proc/opened()
	if (falling)
		return
	frontier_look("pod-open")
	for (var/mob/living/simple_animal/hostile/human/frontier/unit in aboard)
		unit.inside = FALSE
		unit.invisibility = initial(unit.invisibility)
	creature_depth_update() // a tilted view has no picture of them yet
	for (var/mob/living/simple_animal/hostile/human/frontier/unit in aboard)
		if (!QDELETED(unit) && unit.loc != loc && isturf(loc))
			unit.set_dir(get_dir(loc, unit.loc))
			unit.step_drawn(loc)
	aboard = null

/obj/structure/frontier_drop_pod/Destroy()
	falling = FALSE
	for (var/mob/living/simple_animal/hostile/human/frontier/unit in aboard)
		unit.inside = FALSE
		unit.invisibility = initial(unit.invisibility)
	aboard = null
	return ..()

/mob/living/simple_animal/hostile/human/frontier
	/// Whether it is still in a pod that is coming down.
	var/tmp/inside = FALSE

/obj/effect/frontier/falling/pod
	icon = 'icons/obj/frontier/drop_pod.dmi'
	icon_state = "pod-fall"
	pixel_w = -24
	pixel_z = -16
	foot = 32

// ---- The evacuation ship ----

/obj/structure/frontier_dropship
	icon = 'icons/obj/frontier/dropship.dmi'
	icon_state = "ship"
	pixel_w = -176
	pixel_z = -108
	animate_movement = NO_STEPS
	tilt_icon = 'icons/obj/frontier/dropship.dmi'
	tilt_state = "="
	tilt_foot = 124
	/// Whether it is on its way down.
	var/tmp/aloft = FALSE

/obj/structure/frontier_dropship/tilt_model_hung()
	return list(-176, -108)

/obj/structure/frontier_dropship/view_overhead()
	return aloft

/// Shows it coming in, to land as it is due in delay tenths of a second.
/obj/structure/frontier_dropship/proc/fly_in(delay)
	addtimer(CALLBACK(src, PROC_REF(arrival_drawn)), max(0, delay - SHIP_FLIGHT_TIME))

/// Draws its way down.
/obj/structure/frontier_dropship/proc/arrival_drawn()
	if (boarding_open || !isturf(loc))
		return
	aloft = TRUE
	mouse_opacity = FALSE
	icon_state = "ship-air"
	invisibility = 0
	layer = MOB_LAYER + 0.5
	free_views_changed(src)
	pixel_y = -SHIP_HEIGHT / 4
	pixel_z = -108 + SHIP_HEIGHT
	animate(src, pixel_y = 0, pixel_z = -108, time = SHIP_FLIGHT_TIME, easing = SINE_EASING | EASE_OUT)
	addtimer(CALLBACK(src, PROC_REF(downdraft)), SHIP_FLIGHT_TIME - 9)

/// Blows the dust from under it.
/obj/structure/frontier_dropship/proc/downdraft()
	for (var/turf/T in list(loc, get_step(get_step(loc, NORTH), NORTHWEST), get_step(get_step(loc, NORTH), NORTHEAST)))
		new /obj/effect/frontier/dust(T)

/// Shows it on the ground with its ramp down.
/obj/structure/frontier_dropship/proc/landed()
	aloft = FALSE
	mouse_opacity = initial(mouse_opacity)
	layer = initial(layer)
	icon_state = "ship"
	free_views_changed(src)

/// Leaves a picture of it that climbs away.
/obj/structure/frontier_dropship/proc/departure_drawn()
	if (!isturf(loc))
		return
	downdraft()
	new /obj/effect/frontier/leaving(loc)

/obj/effect/frontier/leaving
	icon = 'icons/obj/frontier/dropship.dmi'
	icon_state = "ship-air"
	pixel_w = -176
	pixel_z = -108
	foot = 124
	layer = MOB_LAYER + 0.5
	lasts = SHIP_CLIMB_TIME - 1

/obj/effect/frontier/leaving/view_overhead()
	return TRUE

/obj/effect/frontier/leaving/New()
	..()
	animate(src, pixel_y = SHIP_HEIGHT / 4, pixel_z = pixel_z + SHIP_HEIGHT, time = SHIP_CLIMB_TIME, easing = SINE_EASING | EASE_IN)
	animate(pixel_y = 0, pixel_z = initial(pixel_z), time = 0) // a tilted view reads where it ends; it is gone before it gets there

#undef POD_FALL_TIME
#undef SHIP_FLIGHT_TIME
#undef SHIP_CLIMB_TIME
#undef SHIP_HEIGHT
#undef FRONTIER_WATCH_RANGE
