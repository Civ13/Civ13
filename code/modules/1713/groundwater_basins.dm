// Groundwater basins (docs/groundwater.md; underground storeys plan, phase 2c).
//
// On the continents the water under the ground is a shared supply, not a
// bottomless tank. Every 32x32 tile cell is one basin, laid out from the map
// seed: wetter climates hold more, deserts less. Every well, waterhole and
// spring over a basin draws on it.
//
// - A dug well's recharge comes out of its basin (dug_settle), and a spring's
//   flow does too (ground_spring_flow).
// - As a basin is drawn down, the water table under all of it sinks, up to
//   GROUNDWATER_DRAWDOWN spits when it is empty (well_water_table): a
//   neighbour's shallow well goes dry while a deep one still holds water.
// - Below GROUNDWATER_SPRING_FAILS of its capacity, its springs stop running.
// - Rain and rivers refill it slowly: an empty basin is full again after about
//   GROUNDWATER_REFILL_HOURS of real time in ordinary weather. A river running
//   high or rain overhead refills it faster; a low river, a dry season or a
//   heat wave slower (groundwater_recharge_factor).
//
// So heavy drawing (many wells, hand pumps, a busy town) is felt by everyone
// on the basin. A prospector's auger and a well digger can read the table.
//
// State: one saved /obj/structure/groundwater_basin per basin that anything
// has drawn on, at its anchor tile on the surface level. Untouched basins are
// full and cost nothing. Lands that are not continents keep endless springs.

#define GROUNDWATER_CELL 32
#define GROUNDWATER_CAPACITY 60000      // units a temperate basin holds
#define GROUNDWATER_REFILL_HOURS 36     // hours of real time to refill an empty basin in ordinary weather
#define GROUNDWATER_WEATHER_HOURS 1     // hours of real time the weather now is taken to have lasted
#define GROUNDWATER_STAGE_SWING 0.5     // change in the refill rate per level of river stage
#define GROUNDWATER_RAIN_GAIN 0.4       // added to the refill rate per point of rain overhead
#define GROUNDWATER_RECHARGE_MIN 0.25
#define GROUNDWATER_RECHARGE_MAX 2.5
#define GROUNDWATER_DRAWDOWN 4          // spits the table sinks under an empty basin
#define GROUNDWATER_SPRING_FAILS 0.2    // share below which springs stop running
#define GROUNDWATER_SALT 7717

/// Returns TRUE when this land has groundwater basins (the continents).
/proc/groundwater_enabled()
	return land_oil_enabled() // land_oil_fields.dm

/// Returns the basin cell number a map coordinate falls in.
/proc/groundwater_cell(coordinate)
	return round((coordinate - 1) / GROUNDWATER_CELL)

/// Returns the anchor turf of basin bx, by on the surface level, or null off the map.
/proc/groundwater_anchor(bx, by)
	if (bx < 0 || by < 0 || 1 + bx * GROUNDWATER_CELL > world.maxx || 1 + by * GROUNDWATER_CELL > world.maxy)
		return null
	return locate(1 + bx * GROUNDWATER_CELL, 1 + by * GROUNDWATER_CELL, underground_surface_z()) // dug_underground.dm

/// Returns the turf in the middle of basin bx, by on the surface level.
/proc/groundwater_middle(bx, by)
	return locate(min(world.maxx, 1 + bx * GROUNDWATER_CELL + GROUNDWATER_CELL / 2), min(world.maxy, 1 + by * GROUNDWATER_CELL + GROUNDWATER_CELL / 2), underground_surface_z())

/// Returns the units basin bx, by holds when full: by the climate at its middle and the map seed.
/proc/groundwater_layout_capacity(bx, by)
	var/turf/M = groundwater_middle(bx, by)
	var/area/A = M ? get_area(M) : null
	var/factor = 1
	switch (A ? A.climate : null)
		if ("desert")
			factor = 0.35
		if ("semiarid")
			factor = 0.6
		if ("savanna")
			factor = 0.8
		if ("tundra")
			factor = 0.7
		if ("jungle")
			factor = 1.4
	var/h = offshore_field_hash(land_oil_seed() + GROUNDWATER_SALT, bx, by, 0) // offshore_rig.dm
	return round(GROUNDWATER_CAPACITY * factor * (0.5 + (h % 100) / 100))

// A saved record of a basin once anything has drawn on it.
/obj/structure/groundwater_basin
	name = "groundwater basin"
	invisibility = INVISIBILITY_MAXIMUM
	mouse_opacity = 0
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = TRUE
	var/capacity = 0
	var/stored = 0
	var/stamped_at = 0 // world.realtime it was last brought up to date

/obj/structure/groundwater_basin/craft_cargo()
	return FALSE

/obj/structure/groundwater_basin/ex_act(severity)
	return FALSE

/obj/structure/groundwater_basin/fire_act(temperature)
	return FALSE

/// Returns the record of basin bx, by, creating it full when create is set.
/proc/groundwater_record(bx, by, create = FALSE)
	var/turf/A = groundwater_anchor(bx, by)
	if (!A)
		return null
	var/obj/structure/groundwater_basin/B = locate() in A // any storey: a hidden record, not something standing on a storey
	if (B || !create || persistence_admission_blocked())
		return B
	B = new(A)
	B.capacity = groundwater_layout_capacity(bx, by)
	B.stored = B.capacity
	B.stamped_at = world.realtime
	return B

// Rain and rivers refill a basin. Where a charted river (river_flood.dm) runs
// past its middle, the river's stage sets the pace: it already gathers the
// rain, the snowmelt and the season over its catchment. Elsewhere the season,
// rain overhead and a heat wave do.
/// Returns how fast basin bx, by is refilling now against ordinary weather: 1 is the plain rate.
/proc/groundwater_recharge_factor(bx, by)
	var/turf/M = groundwater_middle(bx, by)
	if (!M)
		return 1
	var/datum/river_flood/F = map ? map.river_flood() : null
	if (F && M.z == F.z_level && M.x <= F.maxx && M.y <= F.maxy)
		var/reach = F.reach_at(M.x, M.y)
		if (reach)
			return clamp(1 + F.stage[reach] * GROUNDWATER_STAGE_SWING, GROUNDWATER_RECHARGE_MIN, GROUNDWATER_RECHARGE_MAX)
	. = river_flood_season_factor()
	if (weather_anywhere())
		var/look = weather_look_at(M)
		var/intensity = weather_intensity_at(M)
		if (intensity && (findtext(look, "rain") || look == "monsoon"))
			. += GROUNDWATER_RAIN_GAIN * intensity
	if (weather_heat_at(M))
		. *= 0.5
	return clamp(., GROUNDWATER_RECHARGE_MIN, GROUNDWATER_RECHARGE_MAX)

// The weather now counts for the last GROUNDWATER_WEATHER_HOURS at most: a
// basin nobody has read for days refills at the plain rate for the rest.
/// Refills basin B for the real time since it was last brought up to date.
/proc/groundwater_catch_up(obj/structure/groundwater_basin/B)
	if (!B || B.capacity <= 0)
		return
	var/elapsed = max(0, world.realtime - B.stamped_at)
	B.stamped_at = world.realtime
	if (!elapsed || B.stored >= B.capacity)
		return
	var/weathered = min(elapsed, GROUNDWATER_WEATHER_HOURS * 36000)
	var/turf/anchor = get_turf(B)
	var/factor = anchor ? groundwater_recharge_factor(groundwater_cell(anchor.x), groundwater_cell(anchor.y)) : 1
	B.stored = min(B.capacity, B.stored + B.capacity * (weathered * factor + elapsed - weathered) / (GROUNDWATER_REFILL_HOURS * 36000))

/// Returns the record of the basin under T without creating one, brought up to date, or null.
/proc/groundwater_basin_at(turf/T)
	if (!T || !groundwater_enabled())
		return null
	var/obj/structure/groundwater_basin/B = groundwater_record(groundwater_cell(T.x), groundwater_cell(T.y))
	groundwater_catch_up(B)
	return B

/// Returns how full the basin under T is, 0 to 1: 1 where nothing has drawn on it or the land has none.
/proc/groundwater_share_at(turf/T)
	var/obj/structure/groundwater_basin/B = groundwater_basin_at(T)
	if (!B || B.capacity <= 0)
		return 1
	return clamp(B.stored / B.capacity, 0, 1)

/// Returns the spits the water table under T has sunk because its basin is drawn down.
/proc/groundwater_drawdown_at(turf/T)
	return round((1 - groundwater_share_at(T)) * GROUNDWATER_DRAWDOWN, 0.5)

/// Takes up to amount from the basin under T and returns what it gave: all of it where the land has no basins.
/proc/groundwater_draw(turf/T, amount)
	if (amount <= 0)
		return 0
	if (!T || !groundwater_enabled())
		return amount
	if (persistence_admission_blocked())
		return 0
	var/obj/structure/groundwater_basin/B = groundwater_record(groundwater_cell(T.x), groundwater_cell(T.y), TRUE)
	if (!B)
		return amount
	groundwater_catch_up(B)
	var/drawn = min(amount, max(0, B.stored))
	B.stored -= drawn
	return drawn

/// Returns a few words on how much ground water lies under T and how drawn down it is.
/proc/groundwater_text(turf/T)
	if (!T || !groundwater_enabled())
		return ""
	var/bx = groundwater_cell(T.x)
	var/by = groundwater_cell(T.y)
	var/capacity = groundwater_layout_capacity(bx, by)
	var/size = capacity >= GROUNDWATER_CAPACITY ? "plentiful" : (capacity >= GROUNDWATER_CAPACITY * 0.6 ? "fair" : "scarce")
	var/share = groundwater_share_at(T)
	var/state = share >= 0.9 ? "full" : (share >= 0.6 ? "somewhat drawn down" : (share >= GROUNDWATER_SPRING_FAILS ? "badly drawn down" : "nearly drained"))
	. = "Ground water hereabouts is [size], and [state]."
	if (share < 0.9)
		var/factor = groundwater_recharge_factor(bx, by)
		if (factor >= 1.4)
			. += " It is refilling fast in this wet weather."
		else if (factor <= 0.7)
			. += " It is refilling slowly in this dry weather."

// ---- springs ----------------------------------------------------------------

// A natural spring (a well or a puddle nobody dug) runs from its basin.
/// Returns how much of amount this source gets back when it refills. Kitchen sinks and the like get all of it.
/obj/structure/sink/proc/ground_spring_flow(amount)
	return amount

/obj/structure/sink/well/ground_spring_flow(amount)
	return dug_depth ? amount : groundwater_spring_draw(get_turf(src), amount)

/obj/structure/sink/puddle/ground_spring_flow(amount)
	return dug_depth ? amount : groundwater_spring_draw(get_turf(src), amount)

/// Returns what a spring at T gets of amount: nothing once its basin is nearly drained, otherwise what the basin gives.
/proc/groundwater_spring_draw(turf/T, amount)
	if (!T || !groundwater_enabled())
		return amount
	if (groundwater_share_at(T) < GROUNDWATER_SPRING_FAILS)
		return 0
	return groundwater_draw(T, amount)

/// Tells user how a natural spring is running, when its basin is drawn down.
/obj/structure/sink/proc/groundwater_spring_examine(mob/user)
	var/turf/T = get_turf(src)
	if (!T || !groundwater_enabled())
		return
	var/share = groundwater_share_at(T)
	if (share < GROUNDWATER_SPRING_FAILS)
		to_chat(user, SPAN_WARNING("The spring has stopped running: the ground water around here is nearly drained. Rain will bring it back, slowly."))
	else if (share < 0.6)
		to_chat(user, SPAN_NOTICE("The spring runs weakly: too much water is being drawn from the ground around here."))

#undef GROUNDWATER_CELL
#undef GROUNDWATER_CAPACITY
#undef GROUNDWATER_REFILL_HOURS
#undef GROUNDWATER_WEATHER_HOURS
#undef GROUNDWATER_STAGE_SWING
#undef GROUNDWATER_RAIN_GAIN
#undef GROUNDWATER_RECHARGE_MIN
#undef GROUNDWATER_RECHARGE_MAX
#undef GROUNDWATER_DRAWDOWN
#undef GROUNDWATER_SPRING_FAILS
#undef GROUNDWATER_SALT
