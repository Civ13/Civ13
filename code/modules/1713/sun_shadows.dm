// The sun's path through the day (docs/sun-and-shadows.md). The day already
// moves in coarse phases (code/__defines/time_of_day.dm), so the sun takes one
// position per daylight phase, worked out from the map's latitude and the
// season: it rises in the east, stands highest at Midday (south of overhead in
// the northern hemisphere, north of it in the southern) and sets in the west.
// Summer suns climb higher and stay up longer; near the poles a winter sun may
// not rise at all, and a summer one may stay up through the night.
//
// The sun colours daylight and gives trees, bushes and rocks a ground shadow
// pointing away from it, long when it is low and short when it is high. Maps opt in with
// sun_latitude (the continent maps set it; see map_metadata).

// Daylight phase -> share of the day from sunrise (0) to sunset (1) at which
// that phase's sun is drawn. Night stands at the end of the day, so its sun is
// on the horizon or below unless it never sets. Phases not listed are sunless.
var/global/list/sun_phase_day_share = list(
	"Early Morning" = 0.1,
	"Morning" = 0.3,
	"Midday" = 0.5,
	"Afternoon" = 0.7,
	"Evening" = 0.9,
	"Night" = 0)

// Tilt of the earth's axis: the sun's declination at midsummer. Another world
// sets its own on its map (sun_axial_tilt).
#define SUN_AXIAL_TILT 23.44
// A sun lower than this many degrees casts no shadow.
#define SUN_MIN_ELEVATION 2

/obj/map_metadata
	// Degrees north (+) or south (-) for the sun's path; null keeps the old,
	// sunless daylight. Continents, the Moon, Mars and expedition lands set it.
	var/sun_latitude = null
	// The world's axial tilt in degrees: how far the noon sun moves with the seasons.
	var/sun_axial_tilt = SUN_AXIAL_TILT
	// SUN_SKY_*: how the daylight is coloured as the sun sinks.
	var/sun_sky = SUN_SKY_AIR

// Map data, not world state: never saved.
/obj/map_metadata/persistence_runtime_var(var/key)
	if (key == "sun_latitude" || key == "sun_axial_tilt" || key == "sun_sky")
		return TRUE
	return ..(key)

// TRUE when this map's daylight follows a sun.
/// Returns TRUE when the current map has a sun latitude, so sun shadows apply.
/proc/sun_enabled()
	return map && !isnull(map.sun_latitude)

// The sun's declination for the season, signed so that the local summer sun
// stands high in either hemisphere. Wet seasons are the tropical summer.
/// Returns the sun's declination for the given latitude and season.
/proc/sun_declination(latitude, season_name)
	var/hemisphere = latitude < 0 ? -1 : 1
	var/tilt = map ? map.sun_axial_tilt : SUN_AXIAL_TILT
	switch (season_name)
		if (SEASON_SUMMER, SEASON_WET)
			return tilt * hemisphere
		if (SEASON_WINTER, SEASON_DRY)
			return -tilt * hemisphere
	return 0

// list(azimuth in degrees clockwise from north, elevation in degrees) of the
// sun at a share of the day from sunrise to sunset, or null below the horizon.
// A midnight sun treats the whole 24 hours as the day.
/// Returns the sun's position for the given latitude, declination and share of the day, or null if it does not rise.
/proc/sun_position(latitude, declination, day_share)
	var/rise = -tan(latitude) * tan(declination)
	if (rise >= 1)
		return null
	var/half_day = rise <= -1 ? 180 : arccos(rise)
	var/hour = -half_day + 2 * half_day * day_share
	var/elevation = arcsin(clamp(sin(latitude) * sin(declination) + cos(latitude) * cos(declination) * cos(hour), -1, 1))
	// Azimuth measured from the south toward the west, then turned to north-clockwise.
	var/from_south = arctan(cos(hour) * sin(latitude) - tan(declination) * cos(latitude), sin(hour))
	var/azimuth = (from_south + 180) % 360
	if (azimuth < 0)
		azimuth += 360
	return list(round(azimuth, 1) % 360, round(elevation, 1))

var/global/list/sun_angles_cache = list()

// The sun for a time of day on this map now, or null when there is none.
/// Returns the sun's angles for the time of day tod, or null if the sun is disabled.
/proc/sun_angles(tod = time_of_day)
	if (!sun_enabled())
		return null
	var/share = sun_phase_day_share[tod]
	if (isnull(share))
		return null
	var/key = "[map.sun_latitude]|[map.sun_axial_tilt]|[season]|[tod]"
	if (key in sun_angles_cache)
		return sun_angles_cache[key]
	var/list/angles = sun_position(map.sun_latitude, sun_declination(map.sun_latitude, season), share)
	if (angles && angles[2] < SUN_MIN_ELEVATION)
		angles = null
	sun_angles_cache[key] = angles
	return angles

// ---- Daylight strength ----
// The phase table (time_of_day2luminosity) is the light of a spring day at 45
// degrees. On a map with a sun, a lower sun than that dims its phase a little,
// a phase whose sun is below the horizon gets only twilight, and a sun that
// never sets lights the night.
// The least share of its table light a phase keeps while the sun is up.
#define SUN_LIGHT_FLOOR 0.7
// Light with the sun on the horizon, fading to the night's by SUN_TWILIGHT_DEPTH degrees below it.
#define SUN_TWILIGHT_LIGHT 0.25
#define SUN_TWILIGHT_DEPTH 12
// Light of a phase whose sun should have set but has not.
#define SUN_MIDNIGHT_LIGHT 0.5
// Light a full moon adds to the night. A new moon leaves the table's night.
#define SUN_FULL_MOON_LIGHT 0.08

// Phase -> sine of the sun's height at 45 degrees on a spring day.
var/global/list/sun_phase_usual_height = list(
	"Early Morning" = 0.22,
	"Morning" = 0.57,
	"Midday" = 0.71,
	"Afternoon" = 0.57,
	"Evening" = 0.22,
	"Night" = 0.22)

// Degrees above (or, negative, below) the horizon, or null for a phase with no
// sun. Where the sun never rises or never sets the phases spread over 24 hours.
/// Returns the sun's height in degrees for the latitude, season and time of day tod, negative below the horizon.
/proc/sun_height_at(latitude, season_name, tod)
	var/share = sun_phase_day_share[tod]
	if (isnull(share))
		return null
	var/declination = sun_declination(latitude, season_name)
	var/hour = 180
	if (tod != "Night")
		var/rise = -tan(latitude) * tan(declination)
		var/half_day = abs(rise) >= 1 ? 180 : arccos(rise)
		hour = -half_day + 2 * half_day * share
	return arcsin(clamp(sin(latitude) * sin(declination) + cos(latitude) * cos(declination) * cos(hour), -1, 1))

/// Returns the share (0 to 1) of its usual strength the sun has at tod, 0 when it is below the horizon.
/proc/sun_strength_at(latitude, season_name, tod)
	var/height = sun_height_at(latitude, season_name, tod)
	if (isnull(height) || height <= 0)
		return 0
	return min(1, sin(height) / sun_phase_usual_height[tod])

/// Returns the daylight (0 to 1) for the latitude, season and time of day tod, with moon (0 to 1) of the moon lit.
/proc/sun_light_at(latitude, season_name, tod, moon = 0)
	var/usual = time_of_day2luminosity[tod]
	var/height = sun_height_at(latitude, season_name, tod)
	if (isnull(height))
		return usual
	if (height <= 0)
		var/night = time_of_day2luminosity["Night"] + SUN_FULL_MOON_LIGHT * moon
		return round(night + (SUN_TWILIGHT_LIGHT - night) * max(0, 1 + height / SUN_TWILIGHT_DEPTH), 0.01)
	if (tod == "Night")
		usual = SUN_MIDNIGHT_LIGHT
	return round(usual * (SUN_LIGHT_FLOOR + (1 - SUN_LIGHT_FLOOR) * sun_strength_at(latitude, season_name, tod)), 0.01)

var/global/daylight_level_now = 0
var/global/daylight_level_key = null

// Every daylight reader asks here. The server's own daylight is baked into each
// tile, so there a new season waits for the next phase, when every tile is redone.
// The moon is read once a phase too, so every tile of one night has the same light.
/// Returns the daylight (0 to 1) on open ground now.
/proc/daylight_level()
	if (!sun_enabled())
		return time_of_day2luminosity[time_of_day]
	var/key = daylight_on_client() ? "[map.sun_latitude]|[map.sun_axial_tilt]|[map.sun_sky]|[time_of_day]|[season]" : "[map.sun_latitude]|[map.sun_axial_tilt]|[map.sun_sky]|[time_of_day]"
	if (key != daylight_level_key)
		daylight_level_key = key
		daylight_level_now = sun_light_at(map.sun_latitude, season, time_of_day, map.sun_sky == SUN_SKY_AIR ? moon_fullness() : 0)
	return daylight_level_now

/// Returns TRUE when no sun stands in the sky: all day in a polar winter, and at night except in a polar summer.
/proc/sun_is_down(tod = time_of_day)
	if (sun_enabled() && !isnull(sun_phase_day_share[tod]))
		return !sun_angles(tod)
	return tod == "Night" || tod == "Dark Night"

#undef SUN_LIGHT_FLOOR
#undef SUN_TWILIGHT_LIGHT
#undef SUN_TWILIGHT_DEPTH
#undef SUN_MIDNIGHT_LIGHT
#undef SUN_FULL_MOON_LIGHT

// ---- Daylight colour ----
// list(red, green, blue) multipliers on the daylight term, used by both
// daylight paths (lighting_overlay.dm on the server, plane_master.dm on the
// client). The colour follows the sun's height, not the phase's name: a high
// sun is neutral white and the light warms as the sun sinks, so dawn and dusk
// glow, a winter noon is a little warmer than a summer one, and a phase with
// no sun (night, a polar winter day) is cool. Kept close to 1 so the
// ground and the water stay readable.
// The sun is neutral from this many degrees up.
#define SUN_TINT_NEUTRAL_ELEVATION 40
// The warmest light, reached with the sun on the horizon.
#define SUN_TINT_LOW_RED 1.18
#define SUN_TINT_LOW_GREEN 1.00
#define SUN_TINT_LOW_BLUE 0.78
// Mars: dust in the air warms the high sun and scatters blue forward round a low one.
#define SUN_TINT_DUST_HIGH_RED 1.08
#define SUN_TINT_DUST_HIGH_GREEN 1.00
#define SUN_TINT_DUST_HIGH_BLUE 0.90
#define SUN_TINT_DUST_LOW_RED 0.95
#define SUN_TINT_DUST_LOW_GREEN 0.98
#define SUN_TINT_DUST_LOW_BLUE 1.10
// A little cool moonlight at night.
var/global/list/sun_night_tint = list(0.84, 0.93, 1.14)
// Elevation -> its colour, so the same sun always hands out the same list.
var/global/list/sun_tint_cache = list()

/// Returns the cached tint for the given sun elevation under the map's sky.
/proc/sun_elevation_tint(elevation)
	var/sky = map ? map.sun_sky : SUN_SKY_AIR
	if (sky == SUN_SKY_NONE)
		elevation = SUN_TINT_NEUTRAL_ELEVATION // nothing between the ground and the sun to colour it
	var/key = "[sky]|[elevation]"
	var/list/tint = sun_tint_cache[key]
	if (!tint)
		var/low = min(max((SUN_TINT_NEUTRAL_ELEVATION - elevation) / SUN_TINT_NEUTRAL_ELEVATION, 0), 1)
		if (sky == SUN_SKY_DUST)
			tint = list(
				round(SUN_TINT_DUST_HIGH_RED + (SUN_TINT_DUST_LOW_RED - SUN_TINT_DUST_HIGH_RED) * low, 0.01),
				round(SUN_TINT_DUST_HIGH_GREEN + (SUN_TINT_DUST_LOW_GREEN - SUN_TINT_DUST_HIGH_GREEN) * low, 0.01),
				round(SUN_TINT_DUST_HIGH_BLUE + (SUN_TINT_DUST_LOW_BLUE - SUN_TINT_DUST_HIGH_BLUE) * low, 0.01))
		else
			tint = list(
				round(1 + (SUN_TINT_LOW_RED - 1) * low, 0.01),
				round(1 + (SUN_TINT_LOW_GREEN - 1) * low, 0.01),
				round(1 + (SUN_TINT_LOW_BLUE - 1) * low, 0.01))
		sun_tint_cache[key] = tint
	return tint

// The daylight colour now, or null for the usual grey.
/// Returns the daylight tint for the time of day tod, or null if the sun is disabled.
/proc/sun_daylight_tint(tod = time_of_day)
	if (!sun_enabled())
		return null
	var/list/angles = sun_angles(tod)
	return angles ? sun_elevation_tint(angles[2]) : sun_night_tint

// ---- Tree, bush and rock shadows ----
// Bushes, ferns, bamboo, stumps and rocks cast their own outline instead (the
// "silhouette" shape, see Silhouette shadows below). Ground cover that lies
// flat (grass, flowers, twigs, pebbles) casts none.
// Each tree shows one soft shadow sprite (icons/effects/sun_shadow.dmi, drawn
// by tests/sprites/create_sun_tree_shadow.py) on the floor plane: above the
// ground and its slope shading, below every object, never clickable. The
// shadow is a shared effect object in the tree's vis_contents, not an overlay:
// the client hit-tests an overlay as part of its owner whatever the overlay's
// own mouse_opacity, so a shadow overlay made the tree hoverable and clickable
// across its whole shadow. A vis_contents object with mouse_opacity 0 is
// skipped by the mouse and the cursor reaches whatever lies under it.
// The sprite lies straight up from its bottom centre; a matrix stretches it by
// the sun's height, turns it away from the sun and pins the bottom centre to
// the trunk base. Under a high sun that shadow is short and hides behind the
// tree, so the image also carries a soft pool of shade around the trunk's foot
// (the "pool" state), stronger the higher the sun, which the stretch and turn
// leave alone. Shadows are shared per (shape, size, trunk position, sun), so a
// phase change is one vis_contents swap per tree.
#define SUN_TREE_SHADOW_LAYER 2.036
// The shadow sprite's size in pixels.
#define SUN_TREE_SHADOW_SPRITE 64
// The pool's width is the tree's height times this, up to the cap in tiles.
#define SUN_TREE_POOL_WIDTH 0.85
#define SUN_TREE_POOL_MAX 1.7
// The pool slides this many pixels away from the sun.
#define SUN_TREE_POOL_SHIFT 3

// The sun the trees' shadows show now, list(azimuth, elevation) or null.
var/global/list/sun_tree_angles = null
// Shared shadow objects by key (see sun_tree_shadow_image).
var/global/list/sun_tree_shadow_images = list()
// Every object that can cast a sun shadow (registered in New, dropped in Destroy).
var/global/list/sun_shadow_casters = list()
// TRUE while a phase change is updating the shadows.
var/global/sun_shadows_busy = FALSE
// Bumped by every phase change so a newer pass supersedes an older yielding one.
var/global/sun_shadows_serial = 0
// Cached surface z-level for the active phase (0 until first queried).
var/global/sun_shadow_surface_z = 0

// Shadow sprite state, null for no shadow.
/obj/structure/wild/var/sun_shadow_shape = null
// The tree's height in tiles.
/obj/structure/wild/var/sun_shadow_size = 1.7
/obj/structure/wild/var/tmp/obj/effect/sun_tree_shadow/sun_shadow_overlay = null

// A tree's ground shadow, shown through the tree's vis_contents. One object is
// shared by every tree with the same shadow; it never takes the mouse, is never
// saved and keeps its own colour, alpha and transform.
/obj/effect/sun_tree_shadow
	icon = 'icons/effects/sun_shadow.dmi'
	layer = SUN_TREE_SHADOW_LAYER
	plane = FLOOR_PLANE
	mouse_opacity = 0
	// Keep the existing plane, but let the shadow use its own transparent
	// mouse mask. Movables normally inherit the vis parent's ID and mask.
	vis_flags = VIS_INHERIT_PLANE
	anchored = TRUE
	should_save = FALSE
	appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM

/obj/structure/wild/tree
	sun_shadow_shape = "canopy"
	sun_shadow_size = 1.1
/obj/structure/wild/tree/cactus
	sun_shadow_shape = "bare"
	sun_shadow_size = 1
/obj/structure/wild/tree/dead_tree
	sun_shadow_shape = "bare"
	sun_shadow_size = 1.7
/obj/structure/wild/tree/dead_tree/destroyed
	sun_shadow_size = 0.8
/obj/structure/wild/tree/live_tree
	sun_shadow_size = 1.7
/obj/structure/wild/tree/live_tree/pine
	sun_shadow_shape = "pine"
	sun_shadow_size = 2.5
/obj/structure/wild/palm
	sun_shadow_shape = "canopy"
	sun_shadow_size = 1.7
/obj/structure/wild/jungle
	sun_shadow_shape = "canopy"
	sun_shadow_size = 2.4

// Bushes, stumps and rocks cast their own outline.
/obj/structure/wild/bush
	sun_shadow_shape = "silhouette"
/obj/structure/wild/smallbush
	sun_shadow_shape = "silhouette"
/obj/structure/wild/berrybush
	sun_shadow_shape = "silhouette"
/obj/structure/wild/junglebush/cinchona
	sun_shadow_shape = "silhouette"
// The large ferns; the rock fields this type also draws lie flat (sun_shadow_state).
/obj/structure/wild/largejungle
	sun_shadow_shape = "silhouette"
/obj/structure/wild/bamboo
	sun_shadow_shape = "silhouette"
/obj/structure/wild/tree_stump
	sun_shadow_shape = "silhouette"
/obj/structure/wild/burnedtree
	sun_shadow_shape = "silhouette"
/obj/structure/wild/rock
	sun_shadow_shape = "silhouette"

// The pool of a leafless tree is this share of a leafy one's.
#define SUN_TREE_POOL_BARE 0.45

// Leafless sheets (autumn, winter, dead) cast the bare shadow.
/// Returns the shadow shape to draw for this plant, using bare branches for dead or winter trees.
/obj/structure/wild/proc/sun_shadow_state()
	if (sun_shadow_shape == "canopy")
		var/sheet = "[icon]"
		if (findtext(sheet, "dead") || findtext(sheet, "winter"))
			return "bare"
	// Burned twigs lie flat.
	else if (sun_shadow_shape == "silhouette" && findtext(icon_state, "burnedbush"))
		return null
	return sun_shadow_shape

// Scattered pebbles lie flat.
/obj/structure/wild/rock/sun_shadow_state()
	if (icon_state == "rock4" || icon_state == "rock5")
		return null
	return ..()

// So do this type's rock fields; only its ferns stand up.
/obj/structure/wild/largejungle/sun_shadow_state()
	if (!findtext(icon_state, "bush"))
		return null
	return ..()

/// Returns the shared tree shadow object for the given shape, size, base offsets and sun angles.
/proc/sun_tree_shadow_image(shape, size, base_x, base_y, list/angles)
	var/key = "[shape]|[size]|[base_x]|[base_y]|[angles[1]]|[angles[2]]"
	var/obj/effect/sun_tree_shadow/I = sun_tree_shadow_images[key]
	if (!I)
		var/el = angles[2]
		var/scale = size * world.icon_size / SUN_TREE_SHADOW_SPRITE
		var/matrix/M = matrix()
		// Transforms turn about the sprite's centre: bring the trunk base there first.
		M.Translate(0, SUN_TREE_SHADOW_SPRITE / 2)
		M.Scale(scale, scale * min(1 / tan(el), SUN_TREE_SHADOW_MAX))
		M.Turn(angles[1] + 180)
		M.Translate(base_x - SUN_TREE_SHADOW_SPRITE / 2, base_y + 1 - SUN_TREE_SHADOW_SPRITE / 2)
		I = new /obj/effect/sun_tree_shadow(null)
		I.sun_cast_by(angles, list("tree", shape, size, base_x, base_y))
		I.icon_state = shape
		I.transform = M
		// A low sun's long shadow is fainter than the short one under a high sun.
		I.alpha = round(185 + 70 * sin(el))
		I.overlays += sun_tree_pool_image(shape, size, base_x, base_y, angles)
		sun_tree_shadow_images[key] = I
	return I

// The shade pooled at the trunk's foot: the "pool" sprite (a soft flat ellipse
// about the sprite's centre) sized to the crown, centred on the trunk base and
// nudged away from the sun. It rides on the shadow image as an overlay.
/// Returns the image of the pool of shade under a tree for the given shape, size and sun angles.
/proc/sun_tree_pool_image(shape, size, base_x, base_y, list/angles)
	var/width = min(size * SUN_TREE_POOL_WIDTH, SUN_TREE_POOL_MAX)
	var/strength = 0.3 + 0.7 * sin(angles[2])
	if (shape == "bare")
		width *= 0.7
		strength *= SUN_TREE_POOL_BARE
	var/scale = width * world.icon_size / SUN_TREE_SHADOW_SPRITE
	var/matrix/M = matrix()
	M.Scale(scale, scale)
	M.Translate(base_x - SUN_TREE_SHADOW_SPRITE / 2 - SUN_TREE_POOL_SHIFT * sin(angles[1]), base_y + 1 - SUN_TREE_SHADOW_SPRITE / 2 - SUN_TREE_POOL_SHIFT * cos(angles[1]))
	var/image/P = image('icons/effects/sun_shadow.dmi', icon_state = "pool", layer = SUN_TREE_SHADOW_LAYER)
	P.plane = FLOOR_PLANE
	P.mouse_opacity = 0
	P.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	P.transform = M
	P.alpha = round(255 * strength)
	return P

// ---- Silhouette shadows ----
// A bush or rock casts its own sprite: the shadow object wears the caster's
// icon and state, coloured black, laid over away from the sun about the foot
// of the sprite and stretched by the sun's height, so the shadow's outline is
// the sprite's. Shadows are shared per (icon, state, sun). The foot and width
// of each sprite are read from its pixels once (sun_silhouette_fit).
// The darkest a silhouette shadow gets, under a high sun, and how much of
// that a low sun's long shadow keeps.
#define SUN_SILHOUETTE_ALPHA 150
#define SUN_SILHOUETTE_LOW 0.7
// "[icon]|[state]" -> list(foot x, foot y, width, height) in sprite pixels.
var/global/list/sun_silhouette_fits = null

/// Returns list(foot x, foot y, width, height) of a sprite's drawn pixels, or null for an empty sprite.
/proc/sun_silhouette_fit(icon_file, state)
	if (!sun_silhouette_fits)
		sun_silhouette_fits = list()
	var/key = "[icon_file]|[state]"
	if (key in sun_silhouette_fits)
		return sun_silhouette_fits[key]
	// A sheet name that is not an icon (some dead sheets are "none") draws nothing.
	if (!isfile(icon_file))
		sun_silhouette_fits[key] = null
		return null
	var/icon/I = icon(icon_file, state, SOUTH, 1)
	var/wide = I.Width()
	var/high = I.Height()
	var/left = 0
	var/right = 0
	var/bottom = 0
	var/top = 0
	// The foot is the middle of the lowest three drawn rows.
	var/foot_left = 0
	var/foot_right = 0
	for (var/y in 1 to high)
		for (var/x in 1 to wide)
			if (!I.GetPixel(x, y))
				continue
			if (!bottom)
				bottom = y
			top = y
			if (!left || x < left)
				left = x
			if (x > right)
				right = x
			if (y < bottom + 3)
				if (!foot_left || x < foot_left)
					foot_left = x
				if (x > foot_right)
					foot_right = x
	var/list/fit = null
	if (bottom)
		fit = list((foot_left + foot_right - 1) / 2, bottom - 1, right - left + 1, top - bottom + 1, wide, high)
	sun_silhouette_fits[key] = fit
	return fit

/// Returns the shared silhouette shadow object for a sprite under the given sun, or null for an empty sprite.
/proc/sun_silhouette_shadow_image(icon_file, state, list/angles)
	var/key = "silhouette|[icon_file]|[state]|[angles[1]]|[angles[2]]"
	if (key in sun_tree_shadow_images)
		return sun_tree_shadow_images[key]
	var/obj/effect/sun_tree_shadow/I = null
	var/list/fit = sun_silhouette_fit(icon_file, state)
	if (fit)
		var/el = angles[2]
		var/half_x = fit[5] / 2
		var/half_y = fit[6] / 2
		var/matrix/M = matrix()
		// Transforms turn about the sprite's centre: bring its foot there first.
		M.Translate(half_x - fit[1], half_y - fit[2])
		M.Scale(1, min(1 / tan(el), SUN_TREE_SHADOW_MAX))
		M.Turn(angles[1] + 180)
		M.Translate(fit[1] - half_x, fit[2] - half_y)
		I = new /obj/effect/sun_tree_shadow(null)
		I.sun_cast_by(angles, list("silhouette", icon_file, state))
		I.icon = icon_file
		I.icon_state = state
		// Shade only: black never tints the black beyond line of sight.
		I.color = "#000000"
		I.transform = M
		I.alpha = round(SUN_SILHOUETTE_ALPHA * (SUN_SILHOUETTE_LOW + (1 - SUN_SILHOUETTE_LOW) * sin(el)))
		I.overlays += sun_tree_pool_image("silhouette", fit[3] / world.icon_size, fit[1], fit[2], angles)
	sun_tree_shadow_images[key] = I
	return I

/// Returns TRUE when this wild caster stands under the open sky (not underground, covered by an upper storey, or under a roof).
/obj/structure/wild/proc/sun_shadow_under_sky(surface_z = 0)
	if (!isturf(loc))
		return FALSE
	if (!surface_z)
		if (!sun_shadow_surface_z)
			sun_shadow_surface_z = multiz_top_z()
		surface_z = sun_shadow_surface_z
	if (z < surface_z || storey_covered(src))
		return FALSE
	var/turf/T = loc
	if (locate(/obj/roof) in T) // any storey: a roof covers the ground beneath it
		return FALSE
	return TRUE

// Gives this tree the shadow for the current sun. Returns TRUE when it changed.
/// Updates the sun shadow overlay of this plant. Returns TRUE when it changed.
/obj/structure/wild/proc/sun_shadow_update(surface_z = 0)
	var/obj/effect/sun_tree_shadow/want = null
	if (sun_tree_angles && sun_shadow_shape && sun_shadow_under_sky(surface_z))
		var/shape = sun_shadow_state()
		if (shape == "silhouette")
			want = sun_silhouette_shadow_image(icon, icon_state, sun_tree_angles)
		else if (shape)
			want = sun_tree_shadow_image(shape, sun_shadow_size, trunk_center_x || 16, trunk_base_y, sun_tree_angles)
		want = cloud_softened_shadow(want, loc) // cloud_shadows.dm
	if (want == sun_shadow_overlay)
		return FALSE
	if (sun_shadow_overlay)
		vis_contents -= sun_shadow_overlay
	sun_shadow_overlay = want
	if (want)
		vis_contents += want
		sun_shadow_shown_now(want)
	return TRUE

/// Registers this plant as a sun shadow caster and draws its shadow.
/obj/structure/wild/proc/sun_shadow_register()
	if (sun_shadow_shape)
		sun_shadow_casters += src
		sun_shadow_caster_index = sun_shadow_casters.len
		if (sun_tree_angles)
			sun_shadow_update()
			// These pick their sprite after registering: fit the outline again.
			if (sun_shadow_shape == "silhouette")
				addtimer(CALLBACK(src, PROC_REF(sun_shadow_update)), 1)

// Swaps every caster's shadow to the current sun. Returns casters changed.
/// Applies the current sun's tree shadows to every shadow caster. Returns the count handled.
/proc/sun_tree_shadows_apply(serial = 0)
	. = 0
	var/surface_z = sun_shadow_surface_z || multiz_top_z()
	var/list/casters = sun_shadow_casters.Copy()
	for (var/i in 1 to casters.len)
		if (serial && serial != sun_shadows_serial)
			return
		var/obj/structure/wild/W = casters[i]
		if (!QDELETED(W) && W.sun_shadow_update(surface_z))
			.++
		CHECK_TICK

// Called when the time of day settles (apply_time_of_day_effects) and when the
// season turns. Shadows follow the new sun; at night they are taken away.
/// Updates sun shadows for the time of day tod, running asynchronously.
/proc/sun_shadows_phase(tod = time_of_day)
	set waitfor = FALSE
	var/list/angles = sun_angles(tod)
	// The hills keep the last sun through the night (sun_hills.dm).
	sun_hills_phase(angles, sun_next_tod(tod))
	if (sun_same_angles(angles, sun_tree_angles))
		return
	var/serial = ++sun_shadows_serial
	sun_shadow_surface_z = multiz_top_z()
	sun_tree_angles = angles
	sun_shadow_turned_reset()
	if (wall_sun)
		wall_sun.set_phase(angles)
	sun_shadows_busy = TRUE
	sun_tree_shadows_apply(serial)
	if (serial != sun_shadows_serial)
		return
	sun_mast_shadows_apply() // naval/sea_shadows.dm
	if (serial != sun_shadows_serial)
		return
	sun_ambient_shadow_refresh()
	if (serial == sun_shadows_serial)
		sun_shadows_busy = FALSE

// The time of day after tod in this map's cycle.
/// Returns the time of day that follows tod, or null if unknown.
/proc/sun_next_tod(tod)
	var/i = times_of_day.Find(tod)
	return i ? times_of_day[i % times_of_day.len + 1] : null

/// Returns TRUE when two sun angle lists match, or both are empty.
/proc/sun_same_angles(list/a, list/b)
	if (!a || !b)
		return !a && !b
	return a[1] == b[1] && a[2] == b[2]

// ---- Turned views ----
// A client whose map is turned (client.dir, the bow-up view at sea in
// naval/sea_view.dm) sees every tile where it lies turned, but a picture's
// transform is drawn on the screen, not on the map: a shared shadow would
// keep its screen bearing while the map turned under it. Such a client is
// sent, for each shadow the current sun casts, an override image of the same
// shadow cast by a sun turned back by the view's turn, so it lies on the
// map's bearing again. Each shadow remembers how it was cast (sun_cast_by)
// to cast that twin.
// Shared shadows the current sun casts, shadow = TRUE (lazy: GLOBALS RULE).
var/global/list/sun_shadow_current = null
// Clients whose map is turned (lazy).
var/global/list/sun_shadow_turned_clients = null

/obj/effect/sun_tree_shadow/var/tmp/sun_az = 0
/obj/effect/sun_tree_shadow/var/tmp/sun_el = 0
/obj/effect/sun_tree_shadow/var/tmp/list/sun_cast = null // how it was cast: list(kind, arguments...), see sun_turned_twin()
/obj/effect/sun_tree_shadow/var/tmp/list/sun_turned_images = null // lazy: "degrees" = override image for a view turned that far

/client/var/tmp/sun_shadow_turn = 0 // degrees clockwise the map was turned when this client was sent its turned shadows
/client/var/tmp/list/sun_shadow_turned_shown = null // lazy: the turned shadow images sent

/// Records that this shadow was cast by the sun angles list(azimuth, elevation) in the way cast describes (sun_turned_twin()).
/obj/effect/sun_tree_shadow/proc/sun_cast_by(list/angles, list/cast)
	sun_az = angles[1]
	sun_el = angles[2]
	sun_cast = cast

/// Returns this shadow as cast by a sun turned back by a degrees: how a map turned a degrees clockwise must draw it. Null if it cannot be cast again.
/obj/effect/sun_tree_shadow/proc/sun_turned_twin(a)
	if (!sun_cast)
		return null
	var/az = ((sun_az - a) % 360 + 360) % 360
	var/list/angles = list(az, sun_el)
	switch (sun_cast[1])
		if ("tree")
			return sun_tree_shadow_image(sun_cast[2], sun_cast[3], sun_cast[4], sun_cast[5], angles)
		if ("silhouette")
			return sun_silhouette_shadow_image(sun_cast[2], sun_cast[3], angles)
		if ("mast")
			return sun_mast_shadow_image(sun_cast[2], sun_cast[3], sun_cast[4], sun_cast[5], sun_cast[6], angles)
		if ("cloud")
			var/obj/effect/sun_tree_shadow/crisp = sun_cast[2]
			var/obj/effect/sun_tree_shadow/turned = crisp.sun_turned_twin(a)
			return turned ? turned.cloud_softened(sun_cast[3]) : null
		if ("deck", "tilted")
			var/obj/effect/sun_tree_shadow/base = sun_cast[2]
			var/obj/effect/sun_tree_shadow/twin = base ? base.sun_turned_twin(a) : null
			if (!twin)
				return null
			return sun_cast[1] == "deck" ? sun_mast_deck_shadow(twin) : sun_mast_tilted_shadow(twin, sun_cast[3])
	return null

/// Returns the override image that draws this shadow for a client whose map is turned a degrees clockwise, or null.
/obj/effect/sun_tree_shadow/proc/sun_turned_image(a)
	var/image/I = sun_turned_images ? sun_turned_images["[a]"] : null
	if (I)
		return I
	var/obj/effect/sun_tree_shadow/twin = sun_turned_twin(a)
	if (!twin)
		return null
	I = sun_turned_override(src, twin)
	LAZYINITLIST(sun_turned_images)
	sun_turned_images["[a]"] = I
	return I

/// Returns an image drawing shadow twin in place of shadow S for whoever is sent it.
/proc/sun_turned_override(obj/effect/sun_tree_shadow/S, obj/effect/sun_tree_shadow/twin)
	var/image/I = new
	sun_turned_paint(I, twin)
	I.loc = S
	return I

/// Paints image I, drawn in place of a shadow, as shadow twin.
/proc/sun_turned_paint(image/I, obj/effect/sun_tree_shadow/twin)
	I.appearance = twin.appearance
	I.dir = twin.dir
	I.override = TRUE
	// The shadow takes the plane of whatever shows it (VIS_INHERIT_PLANE): trees, masts and the frames they stand on are all on
	// the game plane. An image does not inherit it. On its own floor plane a mast shadow went under the ship's deck frames, and
	// on FLOAT_PLANE it was drawn over her sails and rails.
	I.plane = GAME_PLANE

/// Drops disconnected clients from sun_shadow_turned_clients and clears the list when empty.
/proc/sun_shadow_turned_prune()
	if (!sun_shadow_turned_clients)
		return
	for (var/i = sun_shadow_turned_clients.len, i >= 1, i--)
		if (!sun_shadow_turned_clients[i])
			sun_shadow_turned_clients.Cut(i, i + 1)
	if (!sun_shadow_turned_clients.len)
		sun_shadow_turned_clients = null

/// Notes that shared shadow S is shown under the current sun, and sends its turned picture to every client whose map is turned.
/proc/sun_shadow_shown_now(obj/effect/sun_tree_shadow/S)
	if (!S || (sun_shadow_current && sun_shadow_current[S]))
		return
	LAZYINITLIST(sun_shadow_current)
	sun_shadow_current[S] = TRUE
	if (!sun_shadow_turned_clients)
		return
	sun_shadow_turned_prune()
	if (!sun_shadow_turned_clients)
		return
	for (var/client/C in sun_shadow_turned_clients)
		C.sun_shadow_turned_give(S)

/// A new sun casts new shadows: takes the last sun's turned shadows off every turned client (the new ones are sent as they are shown).
/proc/sun_shadow_turned_reset()
	sun_shadow_current = null
	if (!sun_shadow_turned_clients)
		return
	sun_shadow_turned_prune()
	if (!sun_shadow_turned_clients)
		return
	for (var/client/C in sun_shadow_turned_clients)
		C.sun_shadow_turned_take()

/// Sends this client the turned picture of shadow S for its map's turn.
/client/proc/sun_shadow_turned_give(obj/effect/sun_tree_shadow/S)
	if (!sun_shadow_turn)
		return
	var/image/I = S.sun_turned_image(sun_shadow_turn)
	if (!I)
		return
	LAZYINITLIST(sun_shadow_turned_shown)
	sun_shadow_turned_shown |= I
	images |= I

/// Takes the turned pictures of shared shadows off this client (a swinging mast's own picture is taken by the mast, sun_mast_shadow_clear()).
/client/proc/sun_shadow_turned_take()
	if (sun_shadow_turned_shown)
		images -= sun_shadow_turned_shown
	sun_shadow_turned_shown = null

/// Brings this client's shadows in line with its map's turn (client.dir): call after the turn changes.
/client/proc/sun_shadow_turn_update()
	var/a = dir2angle(camera_align_top()) || 0
	if (a == sun_shadow_turn)
		return
	sun_shadow_turned_take()
	sun_wall_turned_take()
	sun_shadow_turn = a
	if (!a)
		if (sun_shadow_turned_clients)
			sun_shadow_turned_clients -= src
			sun_shadow_turned_prune()
		sun_shadow_turn_masts()
		return
	LAZYINITLIST(sun_shadow_turned_clients)
	sun_shadow_turned_prune()
	LAZYINITLIST(sun_shadow_turned_clients)
	sun_shadow_turned_clients |= src
	if (sun_shadow_current)
		for (var/obj/effect/sun_tree_shadow/S in sun_shadow_current)
			sun_shadow_turned_give(S)
	if (wall_sun && wall_sun.stamps && wall_sun.stamps.len)
		for (var/key in wall_sun.stamps)
			sun_wall_turned_give(wall_sun.stamps[key])
	sun_shadow_turn_masts()


// ---- Ambient shadow ----
// The game plane's soft drop shadow (plane_master.dm) leans away from the sun:
// west in the morning, straight down at noon, east in the evening.
/// Returns the horizontal offset of ambient tree shadows for the current sun.
/proc/sun_ambient_shadow_x()
	return sun_tree_angles ? round(-2 * sin(sun_tree_angles[1]), 1) : 0

/// Refreshes ambient occlusion for every connected client.
/proc/sun_ambient_shadow_refresh()
	for (var/client/C in clients)
		C.refresh_ambient_occlusion()

#undef SUN_AXIAL_TILT
#undef SUN_MIN_ELEVATION
#undef SUN_TREE_SHADOW_LAYER
#undef SUN_TREE_SHADOW_SPRITE
#undef SUN_TREE_POOL_WIDTH
#undef SUN_TREE_POOL_MAX
#undef SUN_TREE_POOL_SHIFT
#undef SUN_TREE_POOL_BARE
#undef SUN_SILHOUETTE_ALPHA
#undef SUN_SILHOUETTE_LOW
#undef SUN_TINT_NEUTRAL_ELEVATION
#undef SUN_TINT_LOW_RED
#undef SUN_TINT_LOW_GREEN
#undef SUN_TINT_LOW_BLUE
