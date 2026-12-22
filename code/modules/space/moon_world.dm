// ============================================================
// The Moon (space settlement, second world)
// ------------------------------------------------------------
// The Moon is a barren world like Mars (barren_world.dm) with its own
// ground, area and map settings. It is a subtype of each barren type, so
// landers, habitat modules, mining, hazards and meteorites treat it as
// barren ground with no extra checks. Only three things differ:
//
// - the ground is grey and colder (MOON_AMBIENT_C instead of -60 C);
// - there is no air at all, so no weather and no dust storms;
// - its region id is "moon" (maps/space/moon.dmm, config/space/survey/moon.json).
//
// Every Moon region map uses /obj/map_metadata/nomads/barren/moon, so
// later Moon colonies (docs/connected-regions-plan.md) are more region maps
// of the same type with their own region ids.
// ============================================================

#define MOON_AMBIENT_C -100

// TRUE when this world is the Moon (or a Moon colony region).
/// Returns TRUE when the current map is the moon.
/proc/moon_world()
	return istype(map, /obj/map_metadata/nomads/barren/moon)

// The open-ground temperature of this barren world before any cold snap.
/// Returns the base ambient temperature in Celsius for the current space world.
/proc/space_world_base_ambient_c()
	if (orbit_world())
		return orbit_ambient_c()
	return moon_world() ? MOON_AMBIENT_C : BARREN_AMBIENT_C

// Only a world with an atmosphere raises dust storms.
/// Returns TRUE when the current space world has dust storms.
/proc/space_world_has_dust_storms()
	return !moon_world() && !orbit_world()

// Grey dust: the brown dry-dirt sprite never tints to grey.
/decl/flooring/dust/lunar
	name = "lunar regolith"
	desc = "Fine grey dust."
	icon_base = "dust2"
	flags = 0

/turf/floor/dirt/dust/regolith/lunar
	name = "lunar regolith"
	icon_state = "dust2"
	initial_flooring = /decl/flooring/dust/lunar
	desc = "Fine grey dust over bare rock, unmarked by wind or water. Nothing grows in it."
	color = "#e6e4de"

/turf/floor/dirt/dust/regolith/lunar/crater
	name = "crater floor"
	desc = "Dark, packed grey grit at the bottom of an old impact."
	color = "#8a8886"

/turf/floor/dirt/dust/regolith/lunar/crater/rille
	name = "rille floor"
	desc = "The floor of a winding trench that lava cut long ago."
	color = "#767578"

/turf/floor/dirt/dust/regolith/lunar/mare
	name = "dark plain"
	desc = "Smooth, dark dust over an old lava flow."
	color = "#a5a4a6"

/turf/floor/dirt/dust/regolith/lunar/ejecta
	name = "bright ejecta"
	desc = "Pale, broken rock thrown out by an impact."
	color = "#ffffff"

// Outdoor area for a Moon region map.
/area/caribbean/nomads/barren/moon
	name = "Grey Plain"
	base_turf = /turf/floor/dirt/dust/regolith/lunar
	ambience = list()

// Map settings for a Moon region (maps/space/moon.dmm).
/obj/map_metadata/nomads/barren/moon
	title = "The Moon"
	description = "A grey, airless world under a black sky. Settlers live in sealed habitats and walk the surface in pressure suits."
	battle_name = "settlement of the Moon"
	mission_start_message = "<big>A grey, airless world under a black sky. Settlers who land here live in sealed habitats and walk the surface in pressure suits.</big>"
	valid_weather_types = list(WEATHER_NONE)
	ambience = list()
	// The Moon hardly leans, so its sun takes the same path all year.
	sun_latitude = 45
	sun_axial_tilt = 1.54
	sun_sky = SUN_SKY_NONE
