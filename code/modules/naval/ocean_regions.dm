// ============================================================
// The ocean regions (docs/ocean-regions.md)
// ------------------------------------------------------------
// Five oceans fill the water between the lands of the earth group, so every
// sea edge of every land leads somewhere: the Atlantic, the Pacific, the
// Indian, the Arctic and the Southern Ocean. Each is its own world: one level
// of deep salt water written by tools/ocean_maps/generate.py from
// tools/world_links/world_links.json, which also lists which stretch of which
// ocean edge meets which coast (world_sea_links in world_links.dm).
//
// An ocean is cheap on purpose: no underground, no open-air level, no
// heights, no plants and no land animals. The only land drawn is a small rock
// in the middle, where a traveller with nowhere better to stand is put down.
// Island lands that lie inside an ocean (Gaia and Greenland in the Atlantic)
// are insets: a block of breakers no ship sails through, whose sides lead to
// that land's coasts.
// ============================================================

/area/caribbean/nomads/ocean
	name = "Open Ocean"
	base_turf = /turf/floor/beach/water/deep/saltwater
	icon_state = "blue1"
	ambience = list("sound/ambience/ship1.ogg")
	climate = "sea"

/area/caribbean/nomads/ocean/cold
	name = "Cold Ocean"
	climate = "tundra"
	ambience = list("sound/ambience/winter.ogg")

// The waters round an island land inside an ocean (world_insets). Ships do
// not sail through them; they cross to the land at their edge.
/turf/floor/beach/water/deep/saltwater/breakers
	name = "breakers"
	desc = "White water breaking over the shoals off a coast. Land lies beyond."
	density = TRUE

/turf/floor/beach/water/deep/saltwater/breakers/CanPass(atom/movable/mover)
	return istype(mover, /obj/effect/effect/smoke) || istype(mover, /obj/item/projectile)

/turf/floor/beach/water/deep/saltwater/breakers/attackby(obj/item/C as obj, mob/user as mob)
	to_chat(user, SPAN_WARNING("The breakers would tear it away."))

/turf/floor/beach/water/deep/saltwater/breakers/fish_cast(obj/item/W, mob/living/human/user)
	to_chat(user, SPAN_WARNING("No line holds in the breakers."))

// TRUE on an ocean world.
/// Returns TRUE when the current map is the ocean map.
/proc/ocean_world()
	return istype(map, /obj/map_metadata/nomads/ocean)

// This world's ocean id, or null.
/// Returns the ocean's id on the ocean map, or null.
/proc/ocean_id()
	var/obj/map_metadata/nomads/ocean/O = map
	return istype(O) ? O.ocean : null

// Open-ocean cruising changes cadence, never the telegraph or distance moved
// per collision check. Full ahead drops to 0.8 ds/tile in calm open ocean
// and 1.2 ds/tile in storms for both built hulls and turf carriers.
#define OCEAN_CRUISE_BUFFER 8

/datum/craft_body/built
	var/tmp/ocean_clear_x = 0
	var/tmp/ocean_clear_y = 0
	var/tmp/ocean_clear_z = 0
	var/tmp/list/ocean_clear_offsets = null
	var/tmp/ocean_clear_until = 0
	var/tmp/ocean_clear_cache = FALSE
	var/tmp/list/ocean_clear_places = null // The same for places she may sail to, by how far off they lie, "dx,dy" = result,
	var/tmp/ocean_clear_from = null        // from where she lay then,
	var/tmp/ocean_clear_places_until = 0   // looked at again after this world.time.

// Reuse the terrain result between pixel pulses. Position, level and shape
// changes invalidate it; stationary geometry is rechecked after one second.
/// Returns TRUE when the hull is clear of terrain and edges for fast cruising. The result is cached briefly.
/datum/craft_body/built/proc/ocean_cruise_clear()
	if (ocean_clear_x == px && ocean_clear_y == py && ocean_clear_z == z && ocean_clear_offsets == offsets && world.time < ocean_clear_until)
		return ocean_clear_cache
	ocean_clear_x = px
	ocean_clear_y = py
	ocean_clear_z = z
	ocean_clear_offsets = offsets
	ocean_clear_until = world.time + 10
	ocean_clear_cache = ocean_cruise_check_terrain()
	return ocean_clear_cache

/// Returns TRUE when the hull would be clear for fast cruising dx and dy tiles from where she lies. Kept for ten seconds, as a chart asks about every leg of its line.
/datum/craft_body/built/proc/ocean_cruise_clear_off(dx, dy)
	if (!dx && !dy)
		return ocean_cruise_clear()
	var/from = "[px],[py],[z],[dir]"
	if (!ocean_clear_places || ocean_clear_from != from || world.time >= ocean_clear_places_until)
		ocean_clear_places = list()
		ocean_clear_from = from
		ocean_clear_places_until = world.time + 100
	. = ocean_clear_places["[dx],[dy]"]
	if (isnull(.))
		. = ocean_cruise_check_terrain(dx, dy)
		ocean_clear_places["[dx],[dy]"] = .

/// Checks the sea around the hull, or dx and dy tiles from there, for terrain or map edges that rule out fast cruising.
/datum/craft_body/built/proc/ocean_cruise_check_terrain(dx = 0, dy = 0)
	var/list/B = box(offsets)
	var/x0 = px + dx + B[1] - OCEAN_CRUISE_BUFFER
	var/y0 = py + dy + B[2] - OCEAN_CRUISE_BUFFER
	var/x1 = px + dx + B[3] + OCEAN_CRUISE_BUFFER
	var/y1 = py + dy + B[4] + OCEAN_CRUISE_BUFFER
	// All map edges are slow, including exits and wraparound passages.
	if (x0 <= 1 || y0 <= 1 || x1 >= world.maxx || y1 >= world.maxy)
		return FALSE
	// The same buffer around the whole hull protects approaches from all sides,
	// including the interior Gaia and Greenland breaker boxes.
	for (var/turf/T in block(locate(x0, y0, z), locate(x1, y1, z)))
		if (!is_open_sea(T) || T.density)
			return FALSE
	return TRUE

// Any part of the hull in a moving storm loses the bonus, even bow-on or
// before the sea is heavy enough to damage the hull. The first broad check
// avoids walking hull tiles for systems elsewhere on a large ocean.
/// Returns TRUE when extreme weather or a storm lies over the hull, or would dx and dy tiles from there.
/datum/craft_body/built/proc/ocean_cruise_storm(dx = 0, dy = 0)
	var/px = src.px + dx
	var/py = src.py + dy
	var/area/A = get_area(locate(px, py, z))
	if (A?.weather == WEATHER_EXTREME)
		return TRUE
	if (!weather_storm_count)
		return FALSE
	var/list/B = box(offsets)
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind != WEATHER_SYSTEM_STORM || S.power() <= 0)
			continue
		var/x = S.centre_x()
		var/y = S.centre_y()
		if (abs(x - clamp(x, px + B[1], px + B[3])) >= S.radius_x * 1.1 || abs(y - clamp(y, py + B[2], py + B[4])) >= S.radius_y * 1.1)
			continue
		for (var/list/O in offsets)
			if (S.strength_at(px + O[1], py + O[2]) > 0)
				return TRUE
	return FALSE

/// Returns the sail step interval for the craft, shortened in clear open ocean and otherwise baseline. With at, as it would be with her middle there.
/datum/craft/proc/ocean_sail_interval(baseline, turf/at = null)
	if (!ocean_world() || (dead_slow && !astern))
		return baseline
	var/datum/craft_body/built/B = body
	if (!istype(B) || istype(B, /datum/craft_body/built/air) || !B.placed() || !B.glides || ledger?.dived || ledger?.sinking || ledger?.grounded || ledger?.depth_disabled)
		return baseline
	var/turf/here = at ? centre() : null
	var/dx = here ? at.x - here.x : 0
	var/dy = here ? at.y - here.y : 0
	if (!B.ocean_cruise_clear_off(dx, dy))
		return baseline
	var/divisor = B.ocean_cruise_storm(dx, dy) ? VESSEL_STORM_CRUISE_DIV : VESSEL_OCEAN_CRUISE_DIV
	return max(world.tick_lag, round(CEILING(baseline / divisor - 0.001, world.tick_lag), 0.1))

/datum/vessel
	var/tmp/ocean_clear_x = 0
	var/tmp/ocean_clear_y = 0
	var/tmp/ocean_clear_z = 0
	var/tmp/ocean_clear_dir = 0
	var/tmp/ocean_clear_until = 0
	var/tmp/ocean_clear_cache = FALSE

/// Returns TRUE when the turf-built vessel is clear of shores, breakers, ice and map edges for open-ocean cruising.
/datum/vessel/proc/ocean_cruise_clear()
	if (!placed || sunk)
		return FALSE
	if (ocean_clear_x == ox && ocean_clear_y == oy && ocean_clear_z == base_z && ocean_clear_dir == dir && world.time < ocean_clear_until)
		return ocean_clear_cache
	ocean_clear_x = ox
	ocean_clear_y = oy
	ocean_clear_z = base_z
	ocean_clear_dir = dir
	ocean_clear_until = world.time + 10
	var/x0 = ox - OCEAN_CRUISE_BUFFER
	var/y0 = oy - OCEAN_CRUISE_BUFFER
	var/x1 = ox + box_w() - 1 + OCEAN_CRUISE_BUFFER
	var/y1 = oy + box_h() - 1 + OCEAN_CRUISE_BUFFER
	if (x0 <= 1 || y0 <= 1 || x1 >= world.maxx || y1 >= world.maxy)
		ocean_clear_cache = FALSE
		return FALSE
	for (var/turf/T in block(locate(x0, y0, base_z), locate(x1, y1, base_z)))
		if (contains(T))
			continue
		if (!is_open_sea(T) || T.density)
			ocean_clear_cache = FALSE
			return FALSE
	ocean_clear_cache = TRUE
	return TRUE

/// Returns TRUE when extreme weather or a moving storm reaches this vessel.
/datum/vessel/proc/ocean_cruise_storm()
	if (!placed || sunk)
		return FALSE
	var/area/A = get_area(locate(ox, oy, base_z))
	if (A?.weather == WEATHER_EXTREME)
		return TRUE
	if (!weather_storm_count)
		return FALSE
	var/x0 = ox
	var/y0 = oy
	var/x1 = ox + box_w() - 1
	var/y1 = oy + box_h() - 1
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind != WEATHER_SYSTEM_STORM || S.power() <= 0)
			continue
		var/sx = S.centre_x()
		var/sy = S.centre_y()
		if (abs(sx - clamp(sx, x0, x1)) >= S.radius_x * 1.1 || abs(sy - clamp(sy, y0, y1)) >= S.radius_y * 1.1)
			continue
		for (var/tx in list(x0, round((x0 + x1) / 2), x1))
			for (var/ty in list(y0, round((y0 + y1) / 2), y1))
				if (S.strength_at(tx, ty) > 0)
					return TRUE
	return FALSE

/// Returns the per-tile step delay for this vessel, shortened on ocean maps when applicable.
/datum/vessel/proc/ocean_vessel_interval(baseline)
	return baseline

/datum/vessel/carrier/ocean_vessel_interval(baseline)
	if (!ocean_world() || !placed || sunk || !ocean_cruise_clear())
		return baseline
	var/divisor = ocean_cruise_storm() ? VESSEL_STORM_CRUISE_DIV : VESSEL_OCEAN_CRUISE_DIV
	return max(world.tick_lag, round(CEILING(baseline / divisor - 0.001, world.tick_lag), 0.1))

#undef OCEAN_CRUISE_BUFFER
