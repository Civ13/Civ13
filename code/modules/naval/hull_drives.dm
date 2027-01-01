// ============================================================
// Drives for player-built hulls (docs/craft-core.md)
// ------------------------------------------------------------
// What pushes a built hull is whatever drive stands on her floors. Each
// thing aboard is asked for a drive (craft_drive()); the craft adds up their
// push against her tiles of hull to find the best telegraph step she makes:
//
//   - slow ahead needs nothing: a hull can always be poled along;
//   - half ahead needs CRAFT_THRUST_HALF of push for every tile of hull;
//   - full ahead needs CRAFT_THRUST_FULL per tile from drives that can make
//     full ahead at all. Sails cannot.
//
// A ship mast (15 planks) with a sail rigged on it is the first drive: one
// rigged mast pushes CRAFT_SAIL_THRUST tiles of hull at half ahead on a reach,
// less running before the wind and much less beating into it
// (points_of_sail.dm).
//
// A manned rowing bench is the third (rowing_bench.dm): it can make full
// ahead, and its rower's stamina is the fuel.
//
// Any engine standing aboard and running is the second: it pushes its power
// output, can make full ahead, and burns from its own fuel tank at every hop
// by the telegraph step (an external engine's boiler fire is its fuel).
// ============================================================

// CRAFT_THRUST_HALF, CRAFT_THRUST_FULL and CRAFT_SAIL_THRUST live in
// code/__defines/naval.dm: the ship and airship sheets reckon with them too.

/datum/craft_drive
	// The fastest telegraph step this kind of drive can make.
	var/top_step = VESSEL_SPEED_FULL
	// What the helm calls it.
	var/kind = "drive"
	// FALSE for a drive that tires (oars): a voyage on the world chart is
	// paced by the drives that can keep it up for days.
	var/sustained = TRUE

// Told when the craft gets under way or stops, for sails and smoke.
/// Hook for showing whether the drive is working under way. Does nothing by default.
/datum/craft_drive/proc/under_way(state)
	return

// A drive that is a thing standing aboard.
/datum/craft_drive/fitted
	var/atom/movable/source

/datum/craft_drive/fitted/New(atom/movable/new_source)
	..()
	source = new_source
	if (source)
		name = source.name

/datum/craft_drive/fitted/Destroy()
	source = null
	return ..()

/datum/craft_drive/fitted/ready()
	return enabled && source && !QDELETED(source) && craft && craft.body && craft.body.carries(get_turf(source)) && isturf(source.loc)

// The drive this thing gives a craft it stands on, or null.
/// Returns the craft drive this object provides, or null when it is not a drive.
/atom/movable/proc/craft_drive()
	return null

// ---- Sails ----

/datum/craft_drive/fitted/sail
	kind = "sail"
	thrust = CRAFT_SAIL_THRUST
	top_step = VESSEL_SPEED_HALF

/datum/craft_drive/fitted/sail/ready()
	var/obj/structure/vehicleparts/movement/sail/M = source
	return ..() && istype(M) && M.sails && !M.broken

/// Returns the wind-strength thrust multiplier for built-hull sails when weather_air is active (1.0 when weather_air is off).
/proc/sail_wind_strength_push_factor(atom/at)
	if (!weather_air || !at)
		return 1
	switch (weather_wind_at(at))
		if (0)
			return 0
		if (1)
			return 0.8
		if (2)
			return 1
		if (3)
			return 1.25
	return 1.4

// A sail pushes as the wind stands to her bow, scaled by wind strength when live weather runs.
/datum/craft_drive/fitted/sail/push()
	if (!ready())
		return 0
	var/turf/at = craft && craft.body ? (craft.reckon_at || craft.body.origin()) : null
	// The wind stands to her course, which may lie at any angle (hull_course.dm),
	// or to the way and place asked about while her pace there is reckoned (course_reckoning.dm).
	var/angle = !craft ? 0 : isnum(craft.reckon_angle) ? craft.reckon_angle : craft.course_way_angle()
	var/wind_scale = sail_wind_strength_push_factor(at)
	return round((thrust * wind_scale) / sail_point_delay_factor(point_of_sail_angle(angle, at ? weather_wind_dir_at(at) : null)))

/datum/craft_drive/fitted/sail/under_way(state)
	var/obj/structure/vehicleparts/movement/sail/M = source
	if (!istype(M) || QDELETED(M) || !M.sails)
		return
	M.sails_on = state ? TRUE : FALSE
	M.update_icon()

// A mast standing free on a deck (not fitted to a modular ship's frame).
/obj/structure/vehicleparts/movement/sail/craft_drive()
	return (isturf(loc) && !axis) ? new /datum/craft_drive/fitted/sail(src) : null

// ---- Engines ----

/datum/craft_drive/fitted/engine
	kind = "engine"
	var/tmp/wear_accum_ds = 0

/datum/craft_drive/fitted/engine/ready()
	var/obj/structure/engine/E = source
	return ..() && istype(E) && E.on && !E.broken && !E.waterlogged && E.engine_propulsion_ready(TRUE)

// An engine pushes what it puts out now: a steam engine with one fire lit
// under it pushes less than one with three.
/datum/craft_drive/fitted/engine/push()
	var/obj/structure/engine/E = source
	return ready() ? max(0, E.maxpower) * E.craft_push_factor(craft) : 0

/datum/craft_drive/fitted/engine/burn(share = 1)
	var/obj/structure/engine/E = source
	if (!ready())
		return 0
	var/fuel_seconds = VESSEL_HOP_INTERVAL / 10
	var/elapsed_ds = VESSEL_HOP_INTERVAL
	if (craft)
		if (isnum(craft.burn_fuel_seconds))
			fuel_seconds = craft.burn_fuel_seconds
		if (isnum(craft.burn_elapsed_ds))
			elapsed_ds = craft.burn_elapsed_ds
		else if (craft.glides())
			elapsed_ds = craft.ocean_sail_interval(craft.sail_interval()) * max(1, craft.speed * VESSEL_TILES_PER_STEP)
	wear_accum_ds += elapsed_ds
	while (wear_accum_ds >= VESSEL_HOP_INTERVAL)
		wear_accum_ds -= VESSEL_HOP_INTERVAL
		E.craft_hop_wear(craft)
	return E.craft_burn(share, fuel_seconds)

// Loose on a deck, not fitted to a vehicle's frame.
/obj/structure/engine/craft_drive()
	if (!isturf(loc) || (locate(/obj/structure/vehicleparts/frame) in loc))
		return null
	return new /datum/craft_drive/fitted/engine(src)

// ---- Fitting and speed ----

// Finds every drive aboard again. Called when the hull is commissioned or
// refitted, when a speed is rung and before each hop, so a mast that was
// raised, stripped or shot away counts at once.
/// Re-fits the craft's drives from the objects aboard and returns the result, also weighing the load.
/datum/craft/proc/fit_drives()
	for (var/datum/craft_drive/fitted/D in drives)
		D.under_way(FALSE)
		remove_drive(D)
		qdel(D)
	if (!body)
		return 0
	// The same walk weighs her load for the ledger (hull_load.dm).
	var/weighs = ledger && ledger.carries_load()
	var/weight = 0
	var/rigged = 0
	var/list/aboard = body.aboard()
	// The same walk weighs her floors (hull_weight.dm).
	count_structure(aboard)
	for (var/atom/movable/M in aboard)
		var/datum/craft_drive/D = M.craft_drive()
		if (D)
			add_drive(D)
			if (weighs && istype(D, /datum/craft_drive/fitted/sail) && D.ready())
				rigged++
		if (weighs)
			weight += M.hull_load()
	if (weighs)
		ledger.set_load(weight, rigged)
		ledger.survey_balance(aboard) // list and trim (hull_list.dm)
	return drives.len

/// Returns active shallow-water poling push for small surface boats when a crewman aboard holds a paddle or pole.
/datum/craft/proc/active_poling_push()
	if (!body || !body.placed() || istype(body, /datum/craft_body/built/air) || sea_dived())
		return 0
	if (body.tile_count() > HULL_SMALL_MAX_TILES)
		return 0
	var/in_shallows = FALSE
	for (var/turf/T in body.cells())
		if ((is_liquid_water(T) && !istype(T, /turf/floor/beach/water/deep)) || istype(T, /turf/floor/trench/flooded))
			in_shallows = TRUE
			break
	if (!in_shallows)
		return 0
	var/polers = 0
	for (var/mob/living/human/H in body.aboard())
		if (QDELETED(H) || H.stat != CONSCIOUS || H.restrained())
			continue
		if (istype(H.get_active_hand(), /obj/item/weapon/paddle) || istype(H.get_inactive_hand(), /obj/item/weapon/paddle))
			polers++
	return polers * CRAFT_POLING_THRUST

/// Returns total propulsion push from operational engines, deployed sails, active oars and active shallow-water poling.
/datum/craft/proc/total_propulsion_push()
	return thrust() + active_poling_push()

/datum/craft/max_speed()
	var/all = active_poling_push()
	var/fast = 0
	for (var/datum/craft_drive/D in drives)
		var/push = D.push()
		all += push
		if (D.top_step >= VESSEL_SPEED_FULL)
			fast += push
	if (all <= 0)
		return VESSEL_SPEED_STOP
	// Running dark (craft_signals.dm) she makes no more than slow ahead.
	if (running_dark)
		return VESSEL_SPEED_SLOW
	var/tiles = max(1, effective_hull_mass())
	var/cap = (tow_out && tow_out.towed) ? VESSEL_SPEED_HALF : VESSEL_SPEED_FULL
	if (fast / tiles >= CRAFT_THRUST_FULL)
		return min(cap, VESSEL_SPEED_FULL)
	if (all / tiles >= CRAFT_THRUST_HALF)
		return min(cap, VESSEL_SPEED_HALF)
	return VESSEL_SPEED_SLOW

// TRUE when drives that never tire can make full ahead: engines, not oars.
/// Returns TRUE when the craft's sustained drives can hold full ahead.
/datum/craft/proc/sustained_full_ahead()
	if (running_dark || (tow_out && tow_out.towed))
		return FALSE
	var/fast = 0
	for (var/datum/craft_drive/D in drives)
		if (D.sustained && D.top_step >= VESSEL_SPEED_FULL)
			fast += D.push()
	return fast / max(1, effective_hull_mass()) >= CRAFT_THRUST_FULL

// Sails are set while she is under way and furled when she is not.
/// Shows each drive as working or idle depending on whether the craft is under way.
/datum/craft/proc/show_drives()
	var/moving = speed > 0 && !anchored
	for (var/datum/craft_drive/D in drives)
		D.under_way(moving && D.ready())

// Every working drive pays for the distance just covered, normalized for smooth stepping.
/// Burns fuel of the craft's drives in proportion to its speed and tiles moved.
/datum/craft/proc/burn_drives(tiles_moved = null)
	var/eff_step = (dead_slow && !astern) ? 0.35 : speed
	var/share = clamp(eff_step / VESSEL_SPEED_FULL, 0, 1)
	var/target_tiles = max(1, speed * VESSEL_TILES_PER_STEP)
	var/actual_tiles = isnum(tiles_moved) ? tiles_moved : target_tiles
	var/step_interval = glides() ? ocean_sail_interval(sail_interval()) : VESSEL_HOP_INTERVAL
	burn_fuel_seconds = (VESSEL_HOP_INTERVAL / 10) * (actual_tiles / target_tiles)
	burn_elapsed_ds = glides() ? (step_interval * actual_tiles) : VESSEL_HOP_INTERVAL
	for (var/datum/craft_drive/D in drives)
		D.burn(share)
	burn_fuel_seconds = null
	burn_elapsed_ds = null

// What drives she has, for the helm.
/// Returns text describing the craft's ready drives and the speeds available.
/datum/craft/proc/drives_text()
	var/list/speeds = list("all stop", "slow ahead", "half ahead", "full ahead")
	var/sails = 0
	var/engines = 0
	var/oars = 0
	for (var/datum/craft_drive/D in drives)
		if (!D.ready())
			continue
		switch (D.kind)
			if ("sail")
				sails++
			if ("oars")
				oars++
			else
				engines++
	if (!sails && !engines && !oars)
		if (active_poling_push() > 0)
			return "No sail is rigged, no engine is running and nobody is at the oars: her crew pole her along in the shallows at slow ahead."
		return "No sail is rigged, no engine is running and nobody is at the oars: she has no propulsion and makes no way under her own power."
	var/list/under = list()
	if (sails)
		under += "[sails] sail[sails == 1 ? "" : "s"]"
	if (oars)
		under += "[oars] manned bench[oars == 1 ? "" : "es"] of oars"
	if (engines)
		under += "[engines] engine[engines == 1 ? "" : "s"]"
	var/tiles = mass()
	. = "Under [english_list(under)]: [speeds[max_speed() + 1]] at best. Her drives push [thrust()]; [tiles] tile[tiles == 1 ? "" : "s"] of hull need [tiles * CRAFT_THRUST_HALF] for half ahead and [tiles * CRAFT_THRUST_FULL] from engines or oars for full ahead."
	if (sails && body)
		var/turf/at = body.origin()
		. += " Her sails are [point_of_sail_angle_name(course_way_angle(), at ? weather_wind_dir_at(at) : null)]."

// Afloat, bilge exposure is local to the engine's compartment. A loose
// engine in uncovered sea-layer water is wet without a ledger. Built decks
// need their own check because iscovered() also considers their floor.
#define HULL_ENGINE_FLOOD_SHARE 0.75
/// Returns TRUE when engine E aboard a hull is under water or the hull is awash.
/proc/ship_engine_wet(obj/structure/engine/E, datum/hull_ledger/L = null)
	if (QDELETED(E))
		return FALSE
	var/turf/T = get_turf(E)
	if (!T)
		return FALSE
	if (!L)
		for (var/datum/hull_ledger/candidate in hull_ledgers)
			var/datum/craft_body/built/check = candidate.craft?.body
			if (istype(check) && check.carries(T))
				L = candidate
				break
	var/datum/craft_body/built/B = L?.craft?.body
	if (!istype(B))
		return FALSE
	// Sunk, not dived: an engine is wet unless an air pocket holds the sea off.
	// Dived, only the water in its own room counts, so a breach or a lock-out
	// elsewhere aboard does not drown the plant.
	var/storey = storey_of_own(E)
	if (L.depth_disabled && !L.dived && hull_depth_underwater(T) && !sunken_hull_pressure_sheltered(T, storey))
		return TRUE
	if (T.z == B.upper_z() || T.z == B.top_z())
		return FALSE
	if (storey > 0)
		return L.storey_water_at(T, storey) >= HULL_ENGINE_FLOOD_SHARE
	var/bay = L.bay_at(T)
	var/cap = bay ? L.bay_capacity(bay) : L.capacity()
	return cap > 0 && L.water_at(T) >= cap * HULL_ENGINE_FLOOD_SHARE

// No new world scan or process. Only the existing awake ledger considers
// its own engines, and a dry hull at the surface needs no cargo walk.
/// Waterlogs the engines aboard that are wet and not running.
/datum/hull_ledger/proc/step_waterlogged_engines()
	var/datum/craft_body/built/B = craft?.body
	if (!istype(B) || !B.placed() || (!water && !length(storey_water) && !depth_disabled))
		return
	for (var/obj/structure/engine/E in B.aboard())
		if ((!E.waterlogged || E.on) && ship_engine_wet(E, src) && E.ship_waterlog() && craft)
			craft.crew_message(SPAN_WARNING("Water has reached \the [E] and stopped it. Pump its room dry, then service it with a wrench."))
#undef HULL_ENGINE_FLOOD_SHARE
