// ============================================================
// Lightning and thunder (docs/weather-systems.md)
// ------------------------------------------------------------
// The heavy core of a rain storm throws lightning. Most bolts are only
// visual and audible. A rare ground strike can ignite exposed fuel, using
// the same fire, rain and firefighting rules as any other ground fire. A
// lightning rod in reach takes the strike instead (lightning_rod.dm).
// ============================================================

#define WEATHER_LIGHTNING_GROUND_CHANCE 1 // percent of flashes, not of weather ticks
#define WEATHER_THUNDER_RANGE 90 // tiles the flash and thunder carry
#define WEATHER_AIRBORNE_LIGHTNING_REACH 8 // tiles within which airborne airships or metal aircraft attract a strike

var/global/weather_lightning_count = 0 // strikes so far, for tests and reports

/obj/screen/weather_flash
	name = "lightning"
	icon = 'icons/effects/weather_roof.dmi'
	icon_state = "roof"
	screen_loc = "WEST,SOUTH to EAST,NORTH"
	plane = HUD_PLANE
	layer = -1
	mouse_opacity = 0
	alpha = 0
	should_save = FALSE
	var/tmp/over = 0 // when the last flash has gone clear

/client/var/tmp/obj/screen/weather_flash/weather_flash // owned

// Each storm strong enough rolls for one strike a step (2 s): about one
// every 20 s, or every 8 s in a severe storm.
/// Randomly strikes lightning in heavy storms each step.
/proc/weather_lightning_step()
	if (!weather_storm_count)
		return
	for (var/datum/weather_system/S in weather_systems)
		if (S.kind != WEATHER_SYSTEM_STORM || S.power() < WEATHER_BAND_HEAVY)
			continue
		if (!prob(S.severe ? 25 : 10))
			continue
		// Somewhere in the inner part of the oval, where the rain is heaviest.
		var/angle = rand(0, 359)
		var/out = rand(0, 55) / 100
		var/x = round(S.centre_x() + cos(angle) * S.radius_x * out)
		var/y = round(S.centre_y() + sin(angle) * S.radius_y * out)
		if (x < 1 || y < 1 || x > weather_map_maxx() || y > weather_map_maxy())
			continue
		if (streamed_ground && !streamed_ground.turf_at(x, y, FALSE))
			continue
		if (weather_airborne_lightning_target(x, y, underground_surface_z()))
			continue
		// A lightning rod in reach draws the strike to itself (lightning_rod.dm).
		var/obj/structure/lightning_rod/rod = lightning_rod_catching(x, y)
		if (rod)
			rod.take_strike()
			continue
		// A ship's mast in reach draws it next (naval/sea_weather.dm).
		var/obj/structure/vehicleparts/movement/sail/mast = sea_mast_catching(x, y)
		if (mast)
			sea_mast_strike(mast)
			continue
		weather_lightning(x, y)
		if (prob(WEATHER_LIGHTNING_GROUND_CHANCE))
			weather_lightning_fire(x, y)

/// Checks for airborne built airships or metal aircraft near (tx, ty) on tz and applies a lightning strike. Returns TRUE when an airborne craft took the strike.
/proc/weather_airborne_lightning_target(tx, ty, tz = 0)
	var/reach_sq = WEATHER_AIRBORNE_LIGHTNING_REACH * WEATHER_AIRBORNE_LIGHTNING_REACH
	for (var/datum/craft/air/C in air_hull_crafts)
		if (QDELETED(C) || !C.body || !C.body.placed())
			continue
		var/datum/craft_body/built/air/B = C.body
		if (!istype(B) || B.landed())
			continue
		if (tz && B.z != tz && C.ground_z() != tz)
			continue
		var/turf/O = B.origin()
		if (!O)
			continue
		var/dx = O.x - tx
		var/dy = O.y - ty
		if (dx * dx + dy * dy <= reach_sq && hascall(C, "lightning_strike_impact"))
			weather_lightning(O.x, O.y)
			call(C, "lightning_strike_impact")()
			return TRUE
	for (var/obj/structure/vehicleparts/axis/aircraft/A in airborne_aircraft)
		if (QDELETED(A) || !A.airborne() || !A.is_metal_airframe())
			continue
		if (tz && A.flight_z() != tz && A.ground_z() != tz)
			continue
		var/turf/T = A.footprint_centre() || get_turf(A)
		if (!T)
			continue
		var/dx = T.x - tx
		var/dy = T.y - ty
		if (dx * dx + dy * dy <= reach_sq)
			weather_lightning(T.x, T.y)
			A.lightning_strike_impact()
			return TRUE
	return FALSE

// TRUE when the storm over this tile is one that throws lightning: heavy
// rain, not snow or blowing sand.
/// Returns TRUE when the sky above T is in a heavy rain storm that can produce lightning.
/proc/weather_lightning_sky(turf/T)
	var/area/place = T ? T.loc : null
	if (!istype(place, /area/caribbean))
		return FALSE
	var/strength = weather_storm_strength(sparse_atlas_world_x(T), sparse_atlas_world_y(T))
	if (strength < WEATHER_BAND_HEAVY)
		return FALSE
	var/list/state = weather_storm_state(place.climate, strength, weather_storm_severe)
	return state && (state[1] == "monsoon" || findtext(state[1], "rain") == 1)

// The fire belongs to one tile on the physical surface, not to each viewer's
// z-level. Rain extinguishes it through the usual fire callbacks.
/// Tries to start a ground fire at x, y from a strike. Returns the fire, or null when it cannot start.
/proc/weather_lightning_fire(x, y)
	if (persistence_save_in_progress || persistence_active_operation)
		return null
	var/turf/T = sparse_atlas_turf_at(x, y, underground_surface_z(), FALSE)
	var/area/place = get_area(T)
	if (!istype(T, /turf/floor) || T.density || !place || place.location != AREA_OUTSIDE)
		return null
	if (!weather_lightning_sky(T) || istype(T, /turf/floor/beach/water) || is_open_water(T) || flood_douses(T))
		return null
	// A monsoon core puts a ground fire out on its first burn tick.
	if (weather_at(T) == WEATHER_EXTREME)
		return null
	for (var/level = multiz_level_above(T.z), level, level = multiz_level_above(level))
		if (!istype(locate(x, y, level), /turf/sky))
			return null
	if (locate(/obj/effect/fire) in T) // any storey: lightning strikes the tile from above
		return null
	if (lightning_rod_catching(x, y))
		return null
	if (!istype(T, /turf/floor/grass) && !istype(T, /turf/floor/wood))
		var/fuel = FALSE
		for (var/obj/O in T) // any storey: lightning strikes the tile from above
			if (O.flammable && !QDELETED(O))
				fuel = TRUE
				break
		if (!fuel)
			return null
	var/soil_moisture = clamp(weather_soil_moisture_at(T), 0, 1)
	if (soil_moisture > 0 && !prob(round(100 * (1 - soil_moisture), 0.1)))
		return null
	var/obj/effect/fire/F = fire_spread_to(T)
	if (F)
		T.visible_message(SPAN_DANGER("Lightning strikes the ground and starts a fire!"))
	return F

// One strike at x,y on every level under that sky. Returns how many players
// saw or heard it.
/// Shows a lightning bolt at x, y to nearby clients and plays thunder.
/proc/weather_lightning(x, y)
	. = 0
	weather_lightning_count++
	arcane_note_strike(x, y)
	outbreak_thunder(x, y) // outbreak/storms.dm
	var/look = "bolt[rand(1, 4)]"
	var/list/bolts = list() // "z" = image
	for (var/client/C in clients)
		var/mob/M = C.mob
		var/turf/T = M ? get_turf(M) : null
		if (!T)
			continue
		var/turf/strike = sparse_atlas_turf_at(x, y, T.z, FALSE)
		if (!weather_lightning_sky(strike))
			continue
		var/dx = x - sparse_atlas_world_x(T)
		var/dy = y - sparse_atlas_world_y(T)
		var/distance = sqrt(dx * dx + dy * dy)
		if (distance > WEATHER_THUNDER_RANGE)
			continue
		.++
		var/area/place = T.loc
		var/outside = istype(place) && place.location == AREA_OUTSIDE
		var/near = 1 - distance / WEATHER_THUNDER_RANGE
		// The sky lights up: a soft wash of white that fades in half a second.
		if (!C.weather_flash)
			C.weather_flash = new
		C.screen |= C.weather_flash
		var/flash = round((outside ? 70 : 25) * near)
		animate(C.weather_flash, alpha = flash, time = 1)
		animate(alpha = round(flash / 3), time = 1)
		animate(alpha = flash, time = 1)
		animate(alpha = 0, time = 5)
		weather_flash_clear(C, C.weather_flash)
		// The bolt itself, if it lands where this player can see.
		var/list/size = getviewsize(C.view)
		if (abs(dx) <= round(size[1] / 2) + 1 && abs(dy) <= round(size[2] / 2) + 5)
			var/image/bolt = bolts["[T.z]"]
			if (!bolt)
				bolt = image('icons/effects/weather_bolt.dmi', strike, look)
				bolt.plane = CHAT_PLANE
				bolt.pixel_x = -16
				bolt.mouse_opacity = 0
				bolt.appearance_flags = RESET_COLOR | RESET_ALPHA
				animate(bolt, alpha = 110, time = 1)
				animate(alpha = 255, time = 1)
				animate(alpha = 0, time = 4)
				bolts["[T.z]"] = bolt
			C.images += bolt
			if (C.free_view)
				C.free_view.text_plane_use()
			weather_bolt_clear(C, bolt)
		if (outside && distance <= 6 && isliving(M) && !M.stat)
			to_chat(M, "<span class='danger'>Lightning strikes close by!</span>")
		weather_thunder(M, distance, outside)

/// Takes the flash off C's screen once the last one is over: the client draws it over the whole window also while it is clear.
/proc/weather_flash_clear(client/C, obj/screen/weather_flash/F)
	set waitfor = FALSE
	var/over = world.time + 9
	F.over = over
	sleep(9)
	if (C && F.over == over)
		C.screen -= F

/// Removes the lightning bolt image from client C after a short delay.
/proc/weather_bolt_clear(client/C, image/bolt)
	set waitfor = FALSE
	sleep(8)
	if (C)
		C.images -= bolt

// Thunder follows the flash: a third of a second for every ten tiles.
/// Plays thunder to M after a delay based on distance. Louder outdoors.
/proc/weather_thunder(mob/M, distance, outside)
	set waitfor = FALSE
	sleep(round(distance / 3))
	if (!M || !M.client || M.ear_deaf > 0)
		return
	var/volume = round((outside ? 85 : 45) * (1 - distance / (WEATHER_THUNDER_RANGE * 1.2)))
	if (volume <= 0)
		return
	var/sound/S = sound(distance <= 25 ? 'sound/effects/thunder_near.ogg' : 'sound/effects/thunder_far.ogg')
	S.wait = FALSE
	S.channel = 0
	S.volume = volume
	S.frequency = rand(90, 110) / 100
	M << S

#undef WEATHER_AIRBORNE_LIGHTNING_REACH
#undef WEATHER_THUNDER_RANGE
#undef WEATHER_LIGHTNING_GROUND_CHANCE
