// ============================================================
// Barren world ground and area (space settlement phase 0, inactive)
// ------------------------------------------------------------
// Outdoor ground for the barren-world region: cold, dry and without
// breathable air. No shipped map uses these turfs yet. "Outside" is a
// turf property, so the open surface costs nothing per tick; only sealed
// habitats carry air (see habitat_ledger.dm).
// Reuses the dry-dirt sprite with a tint; no new art.
// ============================================================

#define BARREN_AMBIENT_C -60
#define BARREN_COLD_SNAP_DROP_C 35

// Whether a person standing here in the open could breathe. Habitat
// modules (phase 3) answer for the turfs they enclose.
/// Returns TRUE when the air outside on this turf is breathable (for breather, when given).
/turf/proc/outside_air_breathable(mob/breather = null)
	// A sealed room on a station map (compartments.dm) answers from its air.
	var/room = compartment_breathable(breather ? storey_of(breather) : 0)
	if (!isnull(room))
		return room
	return !istype(loc, /area/caribbean/nomads/barren)

// The open-air temperature this ground imposes, or null to keep the
// ordinary weather and climate rules.
/// Returns the ambient temperature in Celsius outside on this turf (for breather, when given), or null for the world default.
/turf/proc/outside_ambient_c(mob/breather = null)
	var/room = compartment_temperature_c(breather ? storey_of(breather) : 0)
	if (!isnull(room))
		return room
	return istype(loc, /area/caribbean/nomads/barren) ? barren_ambient_c() : null

// TRUE for unsheltered barren ground, where surface hazards reach people.
/// Returns TRUE when this turf is open ground on a barren world.
/turf/proc/barren_open_ground()
	if (!istype(loc, /area/caribbean/nomads/barren))
		return FALSE
	return istype(src, /turf/floor) && !istype(src, /turf/floor/lander_deck) && !istype(src, /turf/floor/habitat) && !istype(src, /turf/floor/printed)

/// Returns the default open regolith turf type for the current barren world.
/proc/barren_regolith_turf()
	return moon_world() ? /turf/floor/dirt/dust/regolith/lunar : /turf/floor/dirt/dust/regolith

// The barren surface temperature now: the world's base (colder on the Moon,
// moon_world.dm), driven lower for a while by a cold snap (surface_hazards.dm).
/// Returns the ambient temperature of a barren world, colder during a cold snap.
/proc/barren_ambient_c()
	return space_world_base_ambient_c() - (barren_cold_seconds > 0 ? BARREN_COLD_SNAP_DROP_C : 0)

// Pale sand under the tints below: the brown dry-dirt picture stays dark whatever colour goes over it.
/decl/flooring/dust/rust
	name = "regolith"
	desc = "Rusty dust and grit."
	icon_base = "sand"

// Seen from a lander coming down (tests/sprites/create_descent_ground.py) each kind has these colours too.
/turf/floor/dirt/dust/regolith
	name = "regolith"
	desc = "Loose, rusty dust and grit over bare rock. Nothing grows in it."
	icon_state = "sand"
	initial_flooring = /decl/flooring/dust/rust
	color = "#ef9565"
	uses_winter_overlay = FALSE
	may_become_muddy = FALSE
	soil_nutrition = 0
	max_soil_nutrition = 0

/turf/floor/dirt/dust/regolith/crater
	name = "crater floor"
	desc = "Dark, packed grit at the bottom of an old impact."
	color = "#aa6346"

// Ground the generated worlds are drawn with (tools/procedural_maps/bodies.py).
/turf/floor/dirt/dust/regolith/crater/channel
	name = "dry channel floor"
	desc = "Dark silt and rounded stones where water ran long ago."
	color = "#985a43"

/turf/floor/dirt/dust/regolith/dark
	name = "dark plain"
	desc = "Dark volcanic sand blown thin over bare rock."
	color = "#c57856"

/turf/floor/dirt/dust/regolith/dune
	name = "dune sand"
	desc = "Fine, pale sand heaped up by the wind."
	color = "#ffac72"

// Bare rock standing out of that ground, in its colours.
/turf/floor/dirt/underground/rust
	name = "rust-stained rock"
	desc = "Dark rock under a skin of rust. Can be mined."
	icon_state = "sandyrocky"
	initial_flooring = /decl/flooring/dirt/underground/rust
	color = "#f2a8d1"

/turf/floor/dirt/underground/rust/tilt_texture()
	return "rock"

// The sand of the ground beside it lies over its edge, and keeps its own colour there.
/turf/floor/dirt/underground/rust/get_flooring_overlay(cache_key, icon_base, icon_dir = FALSE, edge_icon)
	if (icon_base == "sandyrocky_edges")
		return ..()
	cache_key = "rust-[cache_key]"
	. = flooring_cache[cache_key]
	if (.)
		return
	var/image/I = ..()
	I.appearance_flags |= RESET_COLOR
	I.color = /turf/floor/dirt/dust/regolith::color
	return I

// The map is seeded with the desert climate's plants at round start
// (roundstart_etc.dm). None of them live here.
/turf/floor/dirt/dust/regolith/plant()
	return

/turf/floor/dirt/dust/regolith/outside_air_breathable()
	return FALSE

/turf/floor/dirt/dust/regolith/outside_ambient_c()
	return barren_ambient_c()

/turf/floor/dirt/dust/regolith/barren_open_ground()
	return TRUE

// Outdoor area for a barren-world region map, which is Mars. The desert
// climate's extreme weather is a dust storm; its map metadata allows no
// wet weather, so no rain falls here.
/area/caribbean/nomads/barren
	name = "Red Plain"
	base_turf = /turf/floor/dirt/dust/regolith
	icon_state = "red3"
	ambience = list("sound/ambience/desert.ogg")
	climate = "desert"

// Map settings for a barren-world region (maps/space/barren.dmm), which is
// Mars. A nomads world in every rule except weather (dust storms only, no
// rain); the name and arrival text let the server list and lobby name it
// instead of "Nomads (Temperate)". The id stays "barren" for saves and travel.
/obj/map_metadata/nomads/barren
	title = "Mars"
	// The surface is the only level. The retired cave level that lay under it
	// as z 1 was cut from the map file; a save from before that is moved onto
	// this map by the retired level cut (multiz/retired_level_cut.dm). The Moon
	// inherits this.
	cut_retired_levels = 1
	// The surface (z 1) is the level walked over a linked edge (space_body_links.dm).
	edge_crossing_z = 1
	season_dry_min_z = 1
	description = "A cold red world with thin, unbreathable air. Settlers live in sealed habitats and walk the surface in pressure suits."
	battle_name = "settlement of Mars"
	mission_start_message = "<big>A cold red world with thin, unbreathable air. Settlers who land here live in sealed habitats and walk the surface in pressure suits.</big>"
	valid_weather_types = list(WEATHER_NONE, WEATHER_EXTREME)
	ambience = list()
	// The Martian sun (sun_shadows.dm). Every colony shares it.
	sun_latitude = 25
	sun_axial_tilt = 25.19
	sun_sky = SUN_SKY_DUST

/obj/map_metadata/nomads/barren/seeds_plants()
	return FALSE

/obj/map_metadata/nomads/barren/season_schedule_loop()
	return

/obj/map_metadata/nomads/barren/wind()
	return
