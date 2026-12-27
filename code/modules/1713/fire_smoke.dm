// Spreading fire smoke and fire compartments (Val, 2026-11-16).
//
// A burning tile puts out smoke. Smoke has a thickness from 1 to 5 and spreads
// to the neighbouring tiles every two seconds, thinning one step each tile it
// travels, so a fire fills the room it is in. Walls and shut windows stop it.
// An ordinary shut door lets a thin wisp seep round it when the smoke against
// it is thick; a
// shut, rated fire door (fire_doors.dm) keeps it out entirely, so a building
// split by fire doors into compartments keeps the smoke where the fire is.
// Open doors, empty frames and open casements let it through. Under the open
// sky it clears quickly; indoors it lingers until the fire is out.
//
// Thick smoke blinds (it blocks sight at 4 and up) and chokes: anyone breathing
// it coughs, and from thickness 3 loses breath, unless they wear a gas mask.

#define FIRE_SMOKE_MAX 5
#define FIRE_SMOKE_OPAQUE 4

/obj/effect/fire_smoke
	name = "smoke"
	desc = "Thick, choking smoke from a fire."
	icon = 'icons/effects/effects.dmi'
	icon_state = "smoke"
	anchored = TRUE
	mouse_opacity = FALSE
	layer = 6
	should_save = FALSE
	var/thickness = 0
	var/settle = 0			// ticks indoors before it thins one step

/obj/effect/fire_smoke/New(_loc, amount = 1)
	..(_loc)
	set_thickness(amount)
	processing_objects |= src

/obj/effect/fire_smoke/Destroy()
	processing_objects -= src
	// Smoke removed while still thick must hand back the sight and light it blocked.
	if (opacity)
		var/turf/T = loc
		opacity = FALSE
		if (istype(T))
			T.recalc_atom_opacity()
			T.reconsider_lights()
			for (var/turf/adjacent in orange(1, T))
				adjacent.reconsider_lights()
		los_invalidate(src, TRUE)
	return ..()

/// Draws the smoke as a round feathered wisp in the open air, where the square indoor state showed its edges, and as that state indoors.
/obj/effect/fire_smoke/proc/show_open_air(open_air)
	if (open_air == (icon_state == "haze"))
		return
	if (open_air)
		icon = 'icons/effects/fire_haze.dmi'
		icon_state = "haze"
		// The wisp is two tiles wide; this centres it on its tile.
		pixel_x = -16
		pixel_y = -16
	else
		icon = initial(icon)
		icon_state = initial(icon_state)
		pixel_x = 0
		pixel_y = 0

/// Sets the smoke thickness to amount, updating its opacity, or deletes it when none is left.
/obj/effect/fire_smoke/proc/set_thickness(amount)
	thickness = clamp(round(amount), 0, FIRE_SMOKE_MAX)
	// Under the open sky it blows away before it is thick enough to hide anything.
	var/open_air = isturf(loc) && !door_turf_indoors(loc)
	if (thickness >= FIRE_SMOKE_OPAQUE && open_air)
		thickness = FIRE_SMOKE_OPAQUE - 1
	show_open_air(open_air)
	if (thickness <= 0)
		qdel(src)
		return
	alpha = 50 + thickness * 40
	var/opaque = thickness >= FIRE_SMOKE_OPAQUE
	if (opacity != opaque)
		opacity = opaque
		var/turf/T = loc
		if (istype(T))
			T.recalc_atom_opacity()
			T.reconsider_lights()
			if (!T.has_opaque_atom)
				// An occluded tile can drop a light that still reaches its neighbors.
				for (var/turf/adjacent in orange(1, T))
					adjacent.reconsider_lights()
		los_invalidate(src, TRUE)

// Thicken the smoke on a tile, making it there if needed.
/// Adds amount of smoke to turf T, thickening existing smoke. Returns the smoke, or null if it cannot be placed.
/proc/add_fire_smoke(turf/T, amount = 1)
	if (!T || T.density || amount <= 0)
		return null
	var/obj/effect/fire_smoke/S = locate() in T // any storey: fire smoke fills the whole tile, one cloud per tile
	if (S)
		S.set_thickness(S.thickness + amount)
		return QDELETED(S) ? null : S
	return new /obj/effect/fire_smoke(T, amount)

/// Returns the smoke thickness on turf T, or 0.
/proc/fire_smoke_at(turf/T)
	var/obj/effect/fire_smoke/S = T ? locate(/obj/effect/fire_smoke) in T : null // any storey: fire smoke fills the whole tile, one cloud per tile
	return S ? S.thickness : 0

// How smoke may pass from one tile to the next: 2 freely, 1 leaking (an
// ordinary shut door), 0 not at all (walls, shut windows, rated fire doors).
/// Returns how easily smoke passes from one turf to turf T, 0 if blocked.
/proc/fire_smoke_passage(turf/from, turf/T)
	if (!T || T.density)
		return 0
	. = 2
	for (var/turf/side in list(from, T))
		for (var/obj/O in side) // any storey: the smoke fills the whole tile
			if (istype(O, /obj/structure/simple_door))
				var/obj/structure/simple_door/D = O
				if (!D.density)
					continue
				if (D.fire_door_rated())
					return 0
				if (D.judas_open)
					continue
				. = min(., 1)
			else if (side == T && O.density && istype(O, /obj/structure/window))
				return 0
			else if (side == T && istype(O, /obj/covers))
				var/obj/covers/C = O
				if (C.wall && C.density)
					return 0

/// Returns the smoke amount to spread from origin_t to target_t under outdoor wind (east, north in m/s), or 0 when suppressed.
/proc/fire_smoke_wind_amount(turf/origin_t, turf/target_t, thickness, wind_x, wind_y)
	var/existing = fire_smoke_at(target_t)
	var/cap = thickness - 1
	if (existing >= cap)
		return 0
	var/speed = sqrt(wind_x * wind_x + wind_y * wind_y)
	if (speed < 1 || !origin_t || !target_t)
		return 1
	var/dx = target_t.x - origin_t.x
	var/dy = target_t.y - origin_t.y
	var/dist = sqrt(dx * dx + dy * dy)
	if (!dist)
		return 1
	var/align = (dx * wind_x + dy * wind_y) / (dist * speed)
	var/strength = clamp((speed - 1) / 11, 0, 1)
	if (align > 0.25)
		// Downwind: carry thicker wisps up to the thinning cap so plumes stretch downwind.
		if (speed >= 3 && align >= 0.5 && cap - existing >= 2)
			return 2
		return 1
	if (align < -0.25)
		// Upwind: wind pushes back against smoke creeping upwind.
		var/chance = clamp(round(100 * (1 + align * strength * 0.85)), 10, 100)
		return prob(chance) ? 1 : 0
	var/cross_chance = clamp(round(100 - strength * 30), 60, 100)
	return prob(cross_chance) ? 1 : 0

/obj/effect/fire_smoke/process()
	var/turf/here = loc
	if (!isturf(here))
		qdel(src)
		return PROCESS_KILL
	var/indoors = door_turf_indoors(here)
	var/wind_x = 0
	var/wind_y = 0
	if (!indoors && thickness >= 2)
		var/list/wind = weather_wind_vector_at(here)
		if (islist(wind) && wind.len >= 2)
			wind_x = wind[1]
			wind_y = wind[2]
	// Spread: each neighbour is brought up to one step thinner than here.
	if (thickness >= 2)
		for (var/direction in cardinal)
			var/turf/T = get_step(here, direction)
			var/passage = fire_smoke_passage(here, T)
			if (!passage)
				continue
			if (passage == 1)
				// A shut door: thick smoke seeps round its edges to the far side.
				if (thickness < FIRE_SMOKE_OPAQUE || !prob(30))
					continue
				var/turf/beyond = (locate(/obj/structure/simple_door) in T) ? get_step(T, direction) : T // any storey: fire smoke fills the whole tile, one cloud per tile
				if (beyond && !beyond.density && !fire_smoke_at(beyond))
					add_fire_smoke(beyond, 1)
				continue
			if (fire_smoke_at(T) < thickness - 1)
				var/amount = indoors ? 1 : fire_smoke_wind_amount(here, T, thickness, wind_x, wind_y)
				if (amount > 0)
					add_fire_smoke(T, amount)
	// Thin smoke cannot affect breathing; retain per-human checks once started.
	if (!(thickness < 2))
		for (var/mob/living/human/H in here) // any storey: the smoke fills the whole tile
			fire_smoke_breathe(H, thickness)
	// Clearing: fast in the open, slowly indoors once nothing feeds it.
	if (!indoors)
		set_thickness(thickness - 2)
	else if (!(locate(/obj/effect/fire) in here)) // any storey: a fire on any storey feeds the tile's smoke
		settle++
		if (settle >= 5)
			settle = 0
			set_thickness(thickness - 1)
	if (QDELETED(src))
		return PROCESS_KILL

// Smoke fills the ground storey of its tile. Like a z-level floor, loft
// boards keep it out of the loft above and crawlspace boards out of the
// crawlspace below; it only reaches another storey where the floors between
// are open on that tile (loft_storeys.dm storey_column_open).
/// Returns TRUE when smoke on A's tile reaches A.
/proc/fire_smoke_reaches(atom/A)
	if (!length(loft_pieces))
		return TRUE
	var/s = storey_of(A)
	if (s == 0)
		return TRUE
	return storey_column_open(get_turf(A), min(s, 0), max(s, 0))

/// Applies the effects of breathing smoke of the given thickness to H, unless they wear a gas mask.
/proc/fire_smoke_breathe(mob/living/human/H, thickness)
	if (!H || H.stat == DEAD || thickness < 2)
		return
	if (!fire_smoke_reaches(H))
		return
	if (H.wear_mask && istype(H.wear_mask, /obj/item/clothing/mask/gas))
		return
	if (thickness >= 3)
		H.adjustOxyLoss(thickness - 2)
	if (prob(10 * thickness))
		H.emote("cough")

#undef FIRE_SMOKE_MAX
#undef FIRE_SMOKE_OPAQUE
