// Chimneys carry a hearth's heat upstairs. A stone chimney built on the floor
// straight above a fireplace, oven or brazier, or above another chimney, gives
// the room it stands in half the heat of the fire below it, a storey at a time
// (building_heat_power in building_insulation.dm), so the bedroom over the
// kitchen is the warm room in winter. Nothing is saved but the chimney; the
// heat is worked out when a room's warmth is asked for.
//
// Beside a wall (Val 2026-12-13) a chimney is a breast built into that wall,
// not a pillar in the room: built there it backs onto the wall like a plumbing
// fixture (wall_mount.dm) and draws the wall's own picture through the breast
// mask under its shading, so it is brick by a brick wall and logs by a log
// wall. A chimney stacked over a breast takes the same wall side. With no wall
// picture to borrow it is fieldstone; with no wall at all it stands free as a
// column, as before.
//
// Art: icons/obj/storey_fittings.dmi, drawn by Fable with
// tests/sprites/create_storey_fittings.py.

#define CHIMNEY_CARRY 0.5          /// share of the heat below that reaches each storey
#define CHIMNEY_MAX_STOREYS 6
#define CHIMNEY_SMOKE_CHECK 10     /// seconds between looks at the fire below

/obj/structure/chimney
	name = "chimney"
	desc = "A stone flue rising through the floor, built into the wall beside it where there is one. Built over a hearth, it carries the fire's warmth up into the rooms above."
	icon = 'icons/obj/storey_fittings.dmi'
	icon_state = "chimney_top"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = FALSE
	wall_mountable = TRUE
	wall_fixture = TRUE
	var/tmp/smoking = FALSE

/obj/structure/chimney/persistence_runtime_var(key)
	return key == "smoking" || ..()

/obj/structure/chimney/New()
	..()
	chimney_refresh_column()

/obj/structure/chimney/after_load()
	..()
	chimney_refresh_column()

/obj/structure/chimney/Destroy()
	object_wake_cancel(src)
	var/turf/T = get_turf(src)
	var/storey = storey_of_own(src)
	var/datum/carrier = storey_heat_carrier(src)
	. = ..()
	chimney_refresh_below(T, storey, carrier)

/obj/structure/chimney/storey_fitting_put(storey)
	var/turf/T = get_turf(src)
	var/old_storey = storey_of_own(src)
	var/datum/carrier = storey_heat_carrier(src)
	. = ..()
	chimney_refresh_column()
	if (old_storey != storey)
		chimney_refresh_below(T, old_storey, carrier)

/// Returns the turf directly above T on the next level up, or null.
/proc/chimney_turf_above(turf/T)
	var/level = T ? multiz_level_above(T.z) : 0
	return level ? locate(T.x, T.y, level) : null

/// Returns the turf directly below T on the next level down, or null.
/proc/chimney_turf_below(turf/T)
	var/level = T ? multiz_level_below(T.z) : 0
	return level ? locate(T.x, T.y, level) : null

/// Returns a live chimney on the requested deck and carrier, or a floor of the land.
/proc/chimney_on_deck(turf/T, storey, datum/carrier)
	for (var/obj/structure/chimney/C in T) // any storey: the storey is checked below
		if (!QDELETED(C) && storey_of_own(C) == storey && storey_heat_carrier(C) == carrier)
			return C

/// Returns an adjacent chimney in this column, including legacy physical levels.
/obj/structure/chimney/proc/chimney_neighbour(direction)
	var/turf/T = get_turf(src)
	if (!T)
		return null
	var/storey = storey_of_own(src)
	var/datum/carrier = storey_heat_carrier(src)
	var/obj/structure/chimney/C = chimney_on_deck(T, storey + direction, carrier)
	if (C || storey || carrier)
		return C
	var/turf/other = direction > 0 ? chimney_turf_above(T) : chimney_turf_below(T)
	return chimney_on_deck(other, 0, null)

/// Refreshes both lower neighbors: either can lose a cap when a storey-0 chimney is fitted here.
/proc/chimney_refresh_below(turf/T, storey, datum/carrier)
	var/obj/structure/chimney/logical = chimney_on_deck(T, storey - 1, carrier)
	if (logical)
		logical.chimney_refresh()
	if (!storey && !carrier)
		var/obj/structure/chimney/physical = chimney_on_deck(chimney_turf_below(T), 0, null)
		if (physical)
			physical.chimney_refresh()

/// This chimney and those beneath it look again at how they join.
/obj/structure/chimney/proc/chimney_refresh_column()
	chimney_refresh()
	chimney_refresh_below(get_turf(src), storey_of_own(src), storey_heat_carrier(src))

/// Returns TRUE when no other chimney sits directly above this one.
/obj/structure/chimney/proc/is_top()
	return !chimney_neighbour(1)

// The breast pictures meet the tile edge on the wall's side, so the chimney does not move.
/obj/structure/chimney/wall_mount_pixels(side)
	return 0

/obj/structure/chimney/wall_mount_apply(side)
	..()
	update_icon()

/obj/structure/chimney/wall_mount_release()
	..()
	update_icon()

/// Built over a chimney that is a wall breast: this one goes on the same wall side, storey walls or not.
/obj/structure/chimney/proc/chimney_match_below()
	if (wall_mount_dir || !isturf(loc))
		return FALSE
	var/obj/structure/chimney/lower = chimney_neighbour(-1)
	if (!lower || !lower.wall_mount_dir)
		return FALSE
	for (var/obj/structure/S in storey_contents(loc, src))
		if (S != src && S.wall_mount_dir == lower.wall_mount_dir && storey_of_own(S) == storey_of_own(src))
			return FALSE
	wall_mount_apply(lower.wall_mount_dir)
	return TRUE

/// The wall whose picture the breast borrows: a finished built wall on the wall side, else a solid wall turf there.
/obj/structure/chimney/proc/chimney_wall_picture()
	var/turf/T = wall_mount_dir && isturf(loc) ? get_step(loc, wall_mount_dir) : null
	if (!T)
		return null
	for (var/obj/covers/C in T)
		if (C.wall && !C.incomplete && C.health > 0 && C.icon && C.icon_state)
			return C
	if (T.density && T.icon && T.icon_state)
		return T
	return null

/// Updates whether this chimney is smoking; the top one looks at the fire again every few seconds (object_wake.dm).
/obj/structure/chimney/proc/chimney_refresh()
	chimney_match_below()
	if (is_top())
		if (!object_wake_filed(src))
			object_wake_at(src, world.time + CHIMNEY_SMOKE_CHECK SECONDS)
		smoking = chimney_heat() > 0
	else
		object_wake_cancel(src)
		smoking = FALSE
	update_icon()

/obj/structure/chimney/update_icon()
	overlays.Cut()
	underlays.Cut()
	var/top = is_top()
	if (!wall_mount_dir)
		icon_state = top ? "chimney_top" : "chimney"
		if (smoking)
			overlays += image(icon, "chimney_smoke")
		return
	var/atom/wall = chimney_wall_picture()
	if (wall)
		// The wall's own picture, cut to the breast, under the shading.
		var/image/face = image(wall.icon, wall.icon_state, dir = wall.dir)
		face.filters = filter(type = "alpha", icon = icon(icon, "chimney_breast_mask", dir))
		underlays += face
		icon_state = top ? "chimney_breast_top" : "chimney_breast_shade"
	else
		icon_state = top ? "chimney_breast_capped" : "chimney_breast"
	if (smoking)
		// On a north wall the mouth is at the tile's top edge: borrow the plume drawn for the south-wall breast, lifted onto it.
		var/image/smoke = image(icon, "chimney_breast_smoke", dir = dir == SOUTH ? NORTH : dir)
		if (dir == SOUTH)
			smoke.pixel_y = 23
		overlays += smoke

/// Heat the fire below sends up into this chimney's room.
/obj/structure/chimney/proc/chimney_heat(depth = 0)
	if (depth >= CHIMNEY_MAX_STOREYS)
		return 0
	var/obj/structure/chimney/lower = chimney_neighbour(-1)
	if (lower)
		return lower.chimney_heat(depth + 1) * CHIMNEY_CARRY
	var/turf/T = get_turf(src)
	var/storey = storey_of_own(src)
	var/datum/carrier = storey_heat_carrier(src)
	var/below_storey = storey - 1
	var/turf/B = storey || carrier || loft_at(T, below_storey) ? T : chimney_turf_below(T)
	if (B != T)
		below_storey = 0
	var/power = 0
	for (var/obj/structure/S in B) // any storey: the fireplace stands on the storey below
		if (!QDELETED(S) && !istype(S, /obj/structure/chimney) && storey_of_own(S) == below_storey && storey_heat_carrier(S) == carrier)
			power += building_heat_power(S)
	return power * CHIMNEY_CARRY

/// Returns warmth from the strongest nearby chimney on the recipient's floor.
/proc/nearby_flue_heat(atom/A)
	if (!get_turf(A))
		return 0
	var/storey = storey_of_own(A)
	var/datum/carrier = storey_heat_carrier(A)
	. = 0
	for (var/obj/structure/chimney/C in range(1, A))
		if (!QDELETED(C) && storey_of_own(C) == storey && storey_heat_carrier(C) == carrier)
			. = max(., C.chimney_heat())

/// The top of a stack smokes while a fire burns below; it looks every few seconds.
/obj/structure/chimney/deadline_wake()
	if (QDELETED(src) || !is_top())
		return
	var/now = chimney_heat() > 0
	if (now != smoking)
		smoking = now
		update_icon()
	object_wake_at(src, world.time + CHIMNEY_SMOKE_CHECK SECONDS)

/obj/structure/chimney/examine(mob/user, distance = -1)
	..()
	if (!within_reach(user, src, 2))
		return
	var/heat = chimney_heat()
	if (heat > 0)
		to_chat(user, SPAN_NOTICE("It is warm to the touch: a fire burns below."))
	else if (!storey_of(src) && !chimney_turf_below(get_turf(src)))
		to_chat(user, SPAN_NOTICE("There is nothing below it to draw from."))
	else
		to_chat(user, SPAN_NOTICE("It is cold. Build it straight over a hearth, or over another chimney."))

#undef CHIMNEY_CARRY
#undef CHIMNEY_MAX_STOREYS
#undef CHIMNEY_SMOKE_CHECK
