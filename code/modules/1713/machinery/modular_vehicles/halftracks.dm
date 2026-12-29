// Half-tracks and the ground under a land vehicle
// ------------------------------------------------------------
// The ground under a land vehicle's running gear changes its pace, on the
// same ground model people walk on (agent_ground_delay): snow cover, mud,
// flooded ground, standing water and sand are soft. On soft ground wheels
// bog down, tracks spread the weight and keep their pace, and a half-track
// (steering wheels at the front, driven tracks at the back) sits between
// them. On firm ground a half-track pays for its tracks: slower than the
// same vehicle on wheels, still faster than a fully tracked one. Grass, dirt
// and roads are firm, so most ground drives as before.
//
// A vehicle is a half-track when its corners carry both wheels and tracks:
// draw wheels on the front corners and tracks on the back ones (by hand, on
// a vehicle sheet), or build the armoured half-track at the automobile
// workshop (Mechanized Warfare, craft/vehicle_works.dm).
// ============================================================

// Time per tile multipliers (docs/vehicle-speeds.md).
#define HALFTRACK_FIRM_FACTOR 1.25 // a half-track on firm ground
#define HALFTRACK_SOFT_FACTOR 1.3  // a half-track on soft ground
#define WHEELS_SOFT_FACTOR 1.6     // wheels on soft ground

// TRUE where wheels sink in: snow, mud, flooding, sand. A road, floor or
// bridge laid over the ground (a cover) is always firm.
/// Returns TRUE when this turf is soft ground that vehicles sink into.
/turf/proc/vehicle_soft_ground()
	return FALSE

/turf/floor/vehicle_soft_ground()
	if (locate(/obj/covers) in src)
		return FALSE
	if (istype(src, /turf/floor/beach/water/ice))
		return FALSE
	if (has_snow_cover() || muddy || standing_water_delay(src) > 0)
		return TRUE
	return istype(src, /turf/floor/beach/sand) || istype(src, /turf/floor/beach/water) || istype(src, /turf/floor/dirt/underground/mud) || istype(src, /turf/floor/dirt/underground/sandy) || istype(src, /turf/floor/dirt/flooded) || istype(src, /turf/floor/dirt/ploughed/flooded) || istype(src, /turf/floor/trench/flooded)

// Tracks: track configs, and the older track types, which load a wheel's
// config (movement_compatibility.dm) but are tracks all the same.
/// Returns TRUE when this movement part is a track.
/obj/structure/vehicleparts/movement/proc/is_track()
	return ntype == "track" || istype(src, /obj/structure/vehicleparts/movement/tracks)

// "wheels", "tracks" or "halftrack", from what runs on the corners.
/// Returns the kind of running gear the vehicle uses, such as halftrack or tracks.
/obj/structure/vehicleparts/axis/proc/running_gear()
	var/track_count = 0
	var/wheel_count = 0
	for (var/obj/structure/vehicleparts/movement/MV in wheels)
		if (istype(MV, /obj/structure/vehicleparts/movement/sail))
			continue
		if (MV.is_track())
			track_count++
		else
			wheel_count++
	if (track_count && wheel_count)
		return "halftrack"
	return track_count ? "tracks" : "wheels"

// How much longer a tile takes here than on firm ground for this running
// gear. Called by get_speed() (vehicles.dm) for land vehicles, so a moving
// vehicle reads the ground under it on every step.
/// Returns the speed factor for the terrain under the vehicle's wheels, 1 meaning no penalty.
/obj/structure/vehicleparts/axis/proc/terrain_speed_factor()
	if (!uses_load_factor() || !length(wheels))
		return 1
	var/gear = running_gear()
	if (gear == "tracks")
		var/glaze_total = 0
		var/glaze_count = 0
		for (var/obj/structure/vehicleparts/movement/MV in wheels)
			var/turf/T = get_turf(MV)
			if (!T)
				continue
			glaze_count++
			glaze_total += MV.glaze_delay_mult(T)
		return glaze_count ? (glaze_total / glaze_count) : 1
	var/count = 0
	var/soft = 0
	var/total = 0
	var/glaze_sum = 0
	for (var/obj/structure/vehicleparts/movement/MV in wheels)
		var/turf/T = get_turf(MV)
		if (!T)
			continue
		count++
		var/is_soft = T.vehicle_soft_ground()
		if (is_soft)
			soft++
		var/g_mult = MV.glaze_delay_mult(T)
		glaze_sum += g_mult
		// Snow chains and mud tyres change a wheel's share (vehicle_wheel_upgrades.dm).
		total += MV.upgrade_ground_factor(T, is_soft ? WHEELS_SOFT_FACTOR : 1) * g_mult
	var/share = count ? soft / count : 0
	if (gear == "halftrack")
		var/glaze_avg = count ? (glaze_sum / count) : 1
		return (HALFTRACK_FIRM_FACTOR + (HALFTRACK_SOFT_FACTOR - HALFTRACK_FIRM_FACTOR) * share) * glaze_avg
	return count ? total / count : 1

// Plain words for examine.
/// Returns a description of how the vehicle's running gear handles terrain, or null.
/obj/structure/vehicleparts/axis/proc/running_gear_description()
	switch (running_gear())
		if ("halftrack")
			return "It runs on wheels at the front and tracks at the back: slower than wheels on firm ground, much surer in mud, snow and sand."
		if ("tracks")
			return "It runs on tracks, which keep their pace in mud, snow and sand."
	return null

// The back track of a half-track: the generic armoured track.
/obj/structure/vehicleparts/movement/tracks/halftrack
	name = "half-track bogie"

/obj/structure/vehicleparts/movement/tracks/halftrack/New()
	..()
	wconfig = get_wheel_config("track_standard_reversed")
	load_config(wconfig)

/obj/structure/vehicleparts/axis/car/halftrack
	name = "armoured half-track"
	desc = "The powered axis of an armoured half-track: steering wheels at the front, driven tracks at the back."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	speeds = 5
	maxpower = 1600
	speed_class = "car"
	turntimer = 8
	reg_number = ""
	color = "#4B5235"

// A 1940s armoured personnel half-track: a driver and commander up front,
// an open troop compartment behind them, tracks under the back.
/obj/effects/premadevehicles/apc/halftrack
	name = "armoured half-track"
	icon_state = "4x4"
	custom_color = "#4B5235"
	axis = /obj/structure/vehicleparts/axis/car/halftrack
	tocreate = list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/rf/armored, /obj/structure/vehicleparts/movement/armored),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/lf/armored, /obj/structure/engine/internal/gasoline/premade/v6, /obj/structure/vehicleparts/movement/armored),

	"1,2" = list(/obj/structure/vehicleparts/frame/car/rf/truck/armored, /obj/structure/bed/chair/carseat/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/lf/truck/armored, /obj/structure/bed/chair/drivers/car),

	"1,3" = list(/obj/structure/vehicleparts/frame/car/right/armored, /obj/structure/bed/chair/carseat/right),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/left/armored, /obj/structure/bed/chair/carseat/left),

	"1,4" = list(/obj/structure/vehicleparts/frame/car/rb/armored, /obj/structure/vehicleparts/movement/tracks/halftrack, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/lb/armored, /obj/structure/vehicleparts/movement/tracks/halftrack),
	)

#undef HALFTRACK_FIRM_FACTOR
#undef HALFTRACK_SOFT_FACTOR
#undef WHEELS_SOFT_FACTOR
