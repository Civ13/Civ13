// Turf-built vessels: ships too large for the modular vehicle system (which
// caps a vehicle at 25 frames). A vessel is a template of cells on one or more
// stacked levels, written onto the map as turfs. It sails by hopping: every
// VESSEL_HOP_INTERVAL the whole block moves along its heading, carrying
// everything standing on it, and the sea it left is put back.
//
// The submarine module's hull, bulkhead and deck turfs do the damage control;
// each vessel owns one flooding controller (flooding_controller.dm), found
// from a deck tile through vessel_at().

var/global/list/naval_vessels = list()

// The vessel whose footprint holds T on T's level, or null.
/// Returns the vessel that occupies turf T, or null.
/proc/vessel_at(turf/T)
	if (!T)
		return null
	for (var/datum/vessel/V in naval_vessels)
		if (V.contains(T))
			return V
	return null

// One deck: a grid of template characters, `length` columns (stern to bow)
// by `beam` rows (port to starboard), on one z-level. '.' is not part of the
// ship. The legend maps each other character to its turf type and the
// structures spawned on it.
/datum/vessel_level
	var/z = 0
	var/dz = 0                 // Level offset from the vessel's base level.
	var/list/rows = list()     // beam strings of length characters.
	var/list/legend = list()   // char -> list("turf" = type, "spawn" = list of types)
	var/list/originals = list() // "x,y" -> the turf type found before the ship arrived.
	var/list/allowed = list()  // Turf types the ship may move onto.
	// A deck above the surface laid as a storey of the surface deck
	// (vessel_storeys.dm) where there is no level above to put it on: its
	// floor and fittings are things on the surface cells under it. 0 for a
	// deck on a level of its own.
	var/storey = 0

/// Returns the cell spec at column u, row v of this level, or null outside the plan.
/datum/vessel_level/proc/spec_at(u, v)
	if (v < 0 || v >= rows.len)
		return null
	var/row = rows[v + 1]
	if (u < 0 || u >= length(row))
		return null
	var/c = copytext(row, u + 1, u + 2)
	if (c == ".")
		return null
	return legend[c]

/datum/vessel
	var/name = "vessel"
	var/length = 1             // Along the bow axis.
	var/beam = 1               // Across.
	var/dir = EAST             // Where the bow points: a cardinal direction.
	var/ox = 0                 // South-west corner of the footprint's bounding box.
	var/oy = 0
	var/base_z = 0             // The level of dz = 0 (the surface deck).
	var/list/levels = list()   // /datum/vessel_level
	var/datum/flooding_controller/flooding
	var/placed = FALSE
	var/speed = VESSEL_SPEED_STOP
	var/anchored = TRUE
	// Fuel oil in the bunkers; every hop burns VESSEL_FUEL_PER_STEP per step.
	var/fuel = 0
	var/fuel_capacity = VESSEL_FUEL_CAPACITY
	// The fastest telegraph step she makes undamaged; a sailing ship tops
	// out below full ahead.
	var/top_speed = VESSEL_SPEED_FULL
	// Flooding lists the ship: each flooded compartment takes a telegraph
	// step off her (recomputed every second by damage_tick()).
	var/max_speed = VESSEL_SPEED_FULL
	var/sunk = FALSE
	var/deck_lights_on = TRUE
	var/hop_timer = 0
	var/tmp/sailing_interval = 0
	var/tmp/helm_exposure_at = 0
	var/tmp/helm_exposure_warn_at = 0
	var/last_hop_ms = 0        // Wall time the last relocation took, for the probe.
	var/last_refusal = ""
	var/tmp/relocating = FALSE
	var/tmp/list/path_markers = list() // The water marked ahead of the next move.
	var/tmp/warn_timer = 0
	var/tmp/turning_to = 0             // A turn ordered at the wheel, waiting out its warning.
	var/tmp/turn_held_for_save = FALSE // The crew was told a turn waits for a save.

/datum/vessel/New()
	..()
	naval_vessels += src
	flooding = new /datum/flooding_controller(src)

/datum/vessel/Destroy()
	stop_sailing()
	clear_path()
	naval_vessels -= src
	// Her craft goes with her (craft_of_vessel() no longer answers for a
	// vessel being deleted).
	for (var/datum/craft/C in crafts)
		var/datum/craft_body/template/B = C.body
		if (istype(B) && B.vessel == src)
			qdel(C)
	if (flooding)
		global.flooding_controllers -= flooding
		flooding = null
	return ..()

// Fuel oil one hop burns at a telegraph step. A ship under sail burns none.
/// Returns the fuel burned per hop at the given speed.
/datum/vessel/proc/fuel_burn(at_speed)
	return at_speed * VESSEL_FUEL_PER_STEP

// Whether a breached compartment lets its air out. A hangar deck below the
// waterline keeps its pocket like a submerged hull.
/// Returns whether this vessel breaches vents. FALSE by default.
/datum/vessel/proc/breaches_vent()
	return FALSE

// ---- Geometry ----

// Bounding box width and height for the current heading.
/// Returns the width of the vessel's bounding box for its current heading.
/datum/vessel/proc/box_w()
	return (dir == EAST || dir == WEST) ? length : beam

/// Returns the height of the vessel's bounding box for its current heading.
/datum/vessel/proc/box_h()
	return (dir == EAST || dir == WEST) ? beam : length

// World offset of ship cell (u, v) for a heading, relative to the box corner.
// Port (v = 0) is to the left of the bow.
/// Returns the world x offset of plan cell u, v for the given heading.
/datum/vessel/proc/cell_dx(u, v, heading)
	switch (heading)
		if (EAST) return u
		if (WEST) return length - 1 - u
		if (NORTH) return v
		if (SOUTH) return beam - 1 - v
	return u

/// Returns the world y offset of plan cell u, v for the given heading.
/datum/vessel/proc/cell_dy(u, v, heading)
	switch (heading)
		if (EAST) return beam - 1 - v
		if (WEST) return v
		if (NORTH) return u
		if (SOUTH) return length - 1 - u
	return v

// Inverse of cell_dx/cell_dy.
/// Returns the plan column u for the world offset dx, dy at the given heading.
/datum/vessel/proc/cell_u(dx, dy, heading)
	switch (heading)
		if (EAST) return dx
		if (WEST) return length - 1 - dx
		if (NORTH) return dy
		if (SOUTH) return length - 1 - dy
	return dx

/// Returns the plan row v for the world offset dx, dy at the given heading.
/datum/vessel/proc/cell_v(dx, dy, heading)
	switch (heading)
		if (EAST) return beam - 1 - dy
		if (WEST) return dy
		if (NORTH) return dx
		if (SOUTH) return beam - 1 - dx
	return dy

/// Returns the vessel level on world level z, or null.
/datum/vessel/proc/level_for_z(z)
	for (var/datum/vessel_level/L in levels)
		if (L.z == z && !L.storey)
			return L
	return null

/// Returns TRUE when the placed vessel covers turf T.
/datum/vessel/proc/contains(turf/T)
	if (!placed || !T)
		return FALSE
	var/datum/vessel_level/L = level_for_z(T.z)
	if (!L)
		return FALSE
	return L.spec_at(cell_u(T.x - ox, T.y - oy, dir), cell_v(T.x - ox, T.y - oy, dir)) != null

// The world turf of ship cell (u, v) on level L at a given box corner and heading.
/// Returns the world turf for plan cell u, v of level L with the origin at x, y and the given heading.
/datum/vessel/proc/cell_turf(datum/vessel_level/L, u, v, x, y, heading)
	return locate(x + cell_dx(u, v, heading), y + cell_dy(u, v, heading), L.z)

// Every turf of the ship as it stands.
/// Returns the list of turfs the placed vessel covers on all its levels.
/datum/vessel/proc/cells()
	. = list()
	if (!placed)
		return
	for (var/datum/vessel_level/L in levels)
		if (L.storey)
			continue
		for (var/v = 0, v < beam, v++)
			for (var/u = 0, u < length, u++)
				if (!L.spec_at(u, v))
					continue
				var/turf/T = cell_turf(L, u, v, ox, oy, dir)
				if (T)
					. += T

/// Returns the list of deck floor turfs of the vessel.
/datum/vessel/proc/deck_turfs()
	. = list()
	for (var/turf/floor/sub_deck/T in cells())
		. += T

/// Returns the list of living mobs aboard the vessel.
/datum/vessel/proc/crew()
	. = list()
	for (var/turf/T in cells())
		for (var/mob/living/M in T) // any storey: a hull carries everything on her, whatever deck it is on
			. += M

/// Sends text to every aboard mob that has a client.
/datum/vessel/proc/crew_message(text)
	for (var/mob/living/M in crew())
		if (M.client)
			to_chat(M, text)

// ---- Placement ----

// Lays the ship down with its box corner at (x, y) on level z, bow to heading.
// Returns TRUE, or FALSE with the reason in last_refusal.
/// Places the vessel with its origin at x, y, z facing heading. Returns TRUE on success.
/datum/vessel/proc/place(x, y, z, heading = EAST)
	if (placed)
		last_refusal = "already afloat"
		return FALSE
	if (!assign_levels(z))
		return FALSE
	return relocate(x, y, heading)

// Gives each deck its place around surface level z: the surface deck lies on
// z, and every deck above or below it is a storey of z (vessel_storeys.dm,
// vessel_lower_storeys.dm). No vessel lays a deck on another level.
/// Assigns each vessel level its world z and storey around base level z. Returns TRUE.
/datum/vessel/proc/assign_levels(z)
	base_z = z
	for (var/datum/vessel_level/L in levels)
		L.z = z
		L.storey = L.dz
	return TRUE

// Whether an unplaced ship could be laid down with its box corner at (x, y)
// on level z, bow to heading, without writing anything. The reason it could
// not is in last_refusal.
/// Returns TRUE when the unplaced vessel would fit at x, y, z facing heading.
/datum/vessel/proc/fits(x, y, z, heading = EAST)
	if (placed)
		last_refusal = "already afloat"
		return FALSE
	if (!assign_levels(z))
		return FALSE
	return plan_move(x, y, heading, list(), list(), list())

// Takes the ship off the map, putting back what was under it. Whatever stood
// on it is left where it was.
/// Removes the vessel from the world, restoring the turfs it covered.
/datum/vessel/proc/remove()
	if (!placed)
		return
	stop_sailing()
	var/list/old_cells = cells()
	for (var/turf/floor/sub_deck/T in old_cells)
		flooding.unregister_turf(T)
	clear_storey_decks()
	placed = FALSE
	var/old_bulk = wall_bulk_placement
	wall_bulk_placement = TRUE
	for (var/turf/T in old_cells)
		var/datum/vessel_level/L = level_for_z(T.z)
		var/original = L ? L.originals["[T.x],[T.y]"] : null
		if (original)
			T.ChangeTurf(original)
	wall_bulk_placement = old_bulk
	for (var/datum/vessel_level/L in levels)
		L.originals = list()

// Checks every destination cell of a move to (x, y, heading) and fills
// dest_turfs (turf -> spec) and dest_source (turf -> the cell it comes from,
// or null for a cell the ship did not cover). Cells in old_cells are the
// ship's own and need no terrain check. Returns FALSE with last_refusal set.
/// Checks whether the vessel can move to x, y facing heading, filling the turf lists. Returns TRUE when it can.
/datum/vessel/proc/plan_move(x, y, heading, list/old_cells, list/dest_turfs, list/dest_source)
	// A vehicle half on her deck would be torn in two (craft/vehicle_aboard.dm).
	if (placed && length(old_cells))
		var/overhang = craft_overhang_refusal(old_cells)
		if (overhang)
			last_refusal = overhang
			return FALSE
	for (var/datum/vessel_level/L in levels)
		if (L.storey)
			continue
		for (var/v = 0, v < beam, v++)
			for (var/u = 0, u < length, u++)
				var/list/spec = L.spec_at(u, v)
				if (!spec)
					continue
				var/turf/D = cell_turf(L, u, v, x, y, heading)
				if (!D)
					last_refusal = "the edge of the world"
					return FALSE
				if (!(D in old_cells))
					var/allowed = FALSE
					for (var/path in L.allowed)
						if (istype(D, path))
							allowed = TRUE
							break
					if (!allowed)
						last_refusal = "[D.name] ahead at [D.x],[D.y]"
						return FALSE
					for (var/atom/movable/M in D) // any storey: a building over the water is in the way, but not works under it
						if (M.loc == D && M.density && !istype(M, /atom/movable/lighting_overlay) && !sea_wildlife_in_water(M, D) && !storey_in_open_water(M))
							last_refusal = "[M.name] in the way at [D.x],[D.y]"
							return FALSE
				dest_turfs[D] = spec
				dest_source[D] = placed ? cell_turf(L, u, v, ox, oy, dir) : null
	return TRUE

// Moves the block so its box corner is at (x, y) with the bow to heading.
// Refuses, leaving the ship where it is, when any destination tile is missing,
// is not water, sea or sky the ship may use, or holds something solid that is
// not ours. One call does the whole move and never sleeps, so nobody sees a
// half-moved ship.
/// Moves the whole vessel to x, y facing heading in one step. Returns TRUE on success.
/datum/vessel/proc/relocate(x, y, heading)
	// The whole block is written in this one call: anything aboard that
	// slept here would let a save begin between decks.
	SHOULD_NOT_SLEEP(TRUE)
	if (relocating)
		last_refusal = "already moving"
		return FALSE
	// Never rewrite a level while the world save is capturing it, whoever
	// asked for the move (a hop, a turn ordered before the save, a launch).
	if (persistence_save_in_progress)
		last_refusal = "holding for a world save"
		return FALSE
	// Cost of this call in milliseconds: it never sleeps, so the tick usage
	// it adds is all its own (world.timeofday only counts tenths of seconds).
	var/started_usage = world.tick_usage
	var/list/old_cells = placed ? cells() : list()
	// Keyed copy of the old footprint: list membership by `in` is a linear
	// search, which made every hop grow with the square of the hull.
	var/list/old_set = list()
	for (var/turf/S in old_cells)
		old_set[S] = TRUE
	// Where she was, for the craft hooks after the move.
	var/turf/old_origin = placed ? locate(ox, oy, base_z) : null
	var/turned = placed ? craft_turn_angle(dir, heading) : 0
	// Destinations with the spec that goes there and the cell it comes from.
	var/list/dest_turfs = list()
	var/list/dest_source = list()
	if (!plan_move(x, y, heading, old_cells, dest_turfs, dest_source))
		return FALSE
	clear_path()
	relocating = TRUE
	var/old_bulk = wall_bulk_placement
	wall_bulk_placement = TRUE
	var/list/carry = null
	try
		// What each old cell carries and how damaged it is, keyed by position.
		var/list/states = list()
		var/list/cargo = list()
		for (var/turf/S in old_cells)
			states[S] = S.vessel_capture()
			var/list/aboard = list()
			for (var/atom/movable/M in S) // any storey: a hull or vehicle carries its whole tile
				if (M.loc != S || QDELETED(M))
					continue
				if (!M.craft_cargo())
					continue
				// A plane or airship flying over her deck is not aboard (aircraft_surface_flight.dm).
				if (M.aloft_in && aloft_carrier_up(M.aloft_in))
					continue
				aboard += M
			cargo[S] = aboard
		// What lay under the ship before, per level, and what lies under the
		// new footprint: cells the ship keeps covering carry their record over.
		var/list/prior = list()
		var/list/next = list()
		for (var/datum/vessel_level/L in levels)
			if (L.storey)
				continue
			prior[L] = L.originals
			next[L] = list()
		for (var/turf/D in dest_turfs)
			var/datum/vessel_level/L = level_for_z(D.z)
			var/list/mine = next[L]
			var/list/was = prior[L]
			var/key = "[D.x],[D.y]"
			mine[key] = old_set[D] ? was[key] : D.type
		var/list/air = flooding.air_snapshot()
		// The ship now stands at the new place: vessel_at() must find it from
		// the constructors of the turfs written below.
		ox = x
		oy = y
		dir = heading
		placed = TRUE
		for (var/datum/vessel_level/L in levels)
			if (!L.storey)
				L.originals = next[L]
		// Write the decks.
		var/list/moved_to = list()
		for (var/turf/D in dest_turfs)
			var/list/spec = dest_turfs[D]
			var/turf/S = dest_source[D]
			var/turf/N = D.ChangeTurf(spec["turf"])
			if (!N)
				N = D
			if (S)
				if (states[S])
					N.vessel_restore(states[S])
				moved_to[N] = S
			else if (spec["spawn"])
				for (var/path in spec["spawn"])
					new path(N)
		// Carry everything across. Turf references are positional, so the
		// cargo lists were taken before any turf changed.
		// Wiring aboard keeps its links while she carries it
		// (craft/rigid_move.dm).
		// A new ship lays the floors and fittings of her storey decks.
		if (!old_cells.len)
			lay_storey_decks()
		var/list/everything = list()
		for (var/turf/S in cargo)
			everything += cargo[S]
		carry = craft_rigid_begin(everything)
		for (var/turf/N in moved_to)
			var/turf/S = moved_to[N]
			if (S == N)
				continue
			for (var/atom/movable/M in cargo[S])
				if (QDELETED(M) || M.loc != S)
					continue
				M.forceMove(N)
		craft_rigid_settle(carry)
		carry = null
		// Put the sea back where the ship was.
		for (var/turf/S in old_cells)
			if (dest_turfs[S])
				continue
			var/datum/vessel_level/L = level_for_z(S.z)
			var/list/was = L ? prior[L] : null
			var/original = was ? was["[S.x],[S.y]"] : null
			if (original)
				S.ChangeTurf(original)
		flooding.rebind_turfs(deck_turfs(), air)
		// Everything aboard comes about with the hull.
		if (turned)
			var/datum/craft/C = craft_of_vessel(src)
			for (var/turf/N in moved_to)
				for (var/atom/movable/M in N) // any storey: a hull or vehicle carries its whole tile
					if (M.loc != N || !M.craft_cargo())
						continue
					M.craft_turned(C, turned)
		for (var/turf/N in moved_to)
			for (var/obj/O in N) // any storey: a hull or vehicle carries its whole tile
				O.update_icon()
	catch (var/exception/e)
		relocating = FALSE
		wall_bulk_placement = old_bulk
		craft_rigid_settle(carry)
		throw e
	wall_bulk_placement = old_bulk
	relocating = FALSE
	last_hop_ms = round((world.tick_usage - started_usage) * world.tick_lag, 0.1)
	if (old_origin)
		var/datum/craft/C = craft_of_vessel(src)
		if (C)
			C.on_hop(old_origin)
			if (turned)
				C.on_turn(turned)
	return TRUE

// ---- Sailing ----

/// Returns the base delay per tile in deciseconds for the vessel's current telegraph speed.
/datum/vessel/proc/base_tile_delay()
	switch (speed)
		if (VESSEL_SPEED_FULL)
			return VESSEL_BASE_DELAY_FULL
		if (VESSEL_SPEED_HALF)
			return VESSEL_BASE_DELAY_HALF
		if (VESSEL_SPEED_SLOW)
			return VESSEL_BASE_DELAY_SLOW
	return VESSEL_HOP_INTERVAL

/// Returns the repeating hop interval in deciseconds, aligned to world.tick_lag.
/datum/vessel/proc/vessel_step_interval()
	if (speed <= 0)
		return VESSEL_HOP_INTERVAL
	var/per_tile = ocean_vessel_interval(base_tile_delay())
	var/tiles = speed * VESSEL_TILES_PER_STEP
	return max(world.tick_lag, round(CEILING(per_tile * tiles - 0.001, world.tick_lag), 0.1))

/// Starts the repeating sailing timer for the vessel, or restarts it if the step interval changed.
/datum/vessel/proc/start_sailing()
	var/interval = vessel_step_interval()
	if (hop_timer)
		if (sailing_interval == interval)
			return
		deltimer(hop_timer)
		hop_timer = 0
	sailing_interval = interval
	hop_timer = addtimer(CALLBACK(src, PROC_REF(sail_tick)), interval, TIMER_LOOP | TIMER_STOPPABLE)
	schedule_path_warning()

/// Stops the sailing and warning timers.
/datum/vessel/proc/stop_sailing()
	if (hop_timer)
		deltimer(hop_timer)
		hop_timer = 0
	sailing_interval = 0
	if (warn_timer)
		deltimer(warn_timer)
		warn_timer = 0
	if (!turning_to)
		clear_path()

// ---- The warning ahead of a move ----

// Marks the water a hop or a turn is about to cover, a few seconds ahead, so
// swimmers and small boats can get clear. Something solid still in the way
// stops the ship as before.
/obj/effect/vessel_path
	name = "ship's path"
	desc = "A ship is about to move over this water. Get clear."
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	color = "#ffd23f"
	alpha = 90
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	layer = 2.1
	should_save = FALSE

/obj/effect/vessel_path/craft_turned(datum/craft/C, angle)
	return

/// Removes the path markers shown ahead of the vessel.
/datum/vessel/proc/clear_path()
	for (var/obj/effect/vessel_path/M in path_markers)
		qdel(M)
	path_markers = list()

// Where the next hop would put the box corner, as list(x, y), or null when
// she would not move. Writes nothing.
/// Returns the next hop as x, y, heading when the vessel can sail, or null when it cannot move.
/datum/vessel/proc/next_hop()
	if (!placed || anchored || speed <= 0 || turning_to || fuel < fuel_burn(speed))
		return null
	var/refusal_was = last_refusal
	var/list/old_cells = cells()
	for (var/tiles = speed * VESSEL_TILES_PER_STEP, tiles >= 1, tiles--)
		var/sx = 0
		var/sy = 0
		switch (dir)
			if (EAST) sx = tiles
			if (WEST) sx = -tiles
			if (NORTH) sy = tiles
			if (SOUTH) sy = -tiles
		if (plan_move(ox + sx, oy + sy, dir, old_cells, list(), list()))
			last_refusal = refusal_was
			return list(ox + sx, oy + sy)
	last_refusal = refusal_was
	return null

// Marks every tile a move to (x, y, heading) would newly cover. Returns the
// number of tiles marked, or 0 with last_refusal set when the move is refused.
/// Marks the path the vessel would take from x, y facing heading and returns how far it reaches.
/datum/vessel/proc/mark_path(x, y, heading)
	clear_path()
	if (!placed)
		return 0
	var/list/old_cells = cells()
	var/list/dest_turfs = list()
	if (!plan_move(x, y, heading, old_cells, dest_turfs, list()))
		return 0
	for (var/turf/D in dest_turfs)
		// Only the waterline is marked: nobody swims under the keel or
		// stands in the sky.
		if (D.z != base_z || (D in old_cells))
			continue
		path_markers += new /obj/effect/vessel_path(D)
		for (var/mob/living/M in storey_contents_at(D, 0))
			if (M.client)
				to_chat(M, SPAN_DANGER("The [name] is about to move over you. Get clear!"))
	return path_markers.len

/// Schedules the path warning shortly before the next hop.
/datum/vessel/proc/schedule_path_warning()
	if (warn_timer)
		deltimer(warn_timer)
	var/interval = vessel_step_interval()
	var/lead = max(1, min(VESSEL_PATH_WARNING, round(interval * 0.5)))
	warn_timer = addtimer(CALLBACK(src, PROC_REF(warn_tick)), max(world.tick_lag, interval - lead), TIMER_STOPPABLE)

// Runs shortly before each hop.
/// Timer callback that marks the path ahead shortly before the next hop.
/datum/vessel/proc/warn_tick()
	warn_timer = 0
	if (persistence_save_in_progress || turning_to)
		return 0
	var/list/hop = next_hop()
	if (!hop)
		return 0
	var/refusal_was = last_refusal
	. = mark_path(hop[1], hop[2], dir)
	last_refusal = refusal_was

/// Sets the vessel speed within the allowed cap and starts sailing when moving.
/datum/vessel/proc/set_speed(new_speed)
	speed = clamp(new_speed, VESSEL_SPEED_STOP, speed_cap())
	if (speed > 0 && !anchored)
		start_sailing()
	else if (speed <= 0)
		stop_sailing()

/// Sets whether the anchor is down, resuming sailing when raised at speed.
/datum/vessel/proc/set_anchor(down)
	anchored = down
	if (!anchored && speed > 0)
		start_sailing()
	else if (anchored)
		stop_sailing()

// The hop timer: one hop, then the warning for the next.
/// Timer callback that sails one hop and reschedules the path warning.
/datum/vessel/proc/sail_tick()
	. = sail_hop()
	if (hop_timer)
		if (vessel_step_interval() != sailing_interval)
			start_sailing()
		else
			schedule_path_warning()

// One hop along the heading. Returns TRUE when the ship moved.
/// Sails the vessel one hop forward, burning fuel. Returns TRUE when it moved.
/datum/vessel/proc/sail_hop()
	if (!placed || anchored || speed <= 0 || turning_to)
		return FALSE
	// Never rewrite a level while the world save is capturing it.
	if (persistence_save_in_progress)
		return FALSE
	var/burn = fuel_burn(speed)
	if (fuel < burn)
		last_refusal = "the bunkers are dry"
		crew_message(SPAN_WARNING("<b>All stop!</b> The bunkers are dry."))
		speed = VESSEL_SPEED_STOP
		stop_sailing()
		return FALSE
	var/step = speed * VESSEL_TILES_PER_STEP
	// A blocked full step tries shorter ones, so the ship closes up to an
	// obstacle instead of stopping short of it.
	for (var/tiles = step, tiles >= 1, tiles--)
		var/sx = 0
		var/sy = 0
		switch (dir)
			if (EAST) sx = tiles
			if (WEST) sx = -tiles
			if (NORTH) sy = tiles
			if (SOUTH) sy = -tiles
		if (relocate(ox + sx, oy + sy, dir))
			fuel -= burn
			step_helm_exposure()
			return TRUE
	crew_message(SPAN_WARNING("<b>All stop!</b> [capitalize(last_refusal)]."))
	speed = VESSEL_SPEED_STOP
	stop_sailing()
	return FALSE

// Turning swaps the long axis of the footprint about the box centre; the new
// box must be clear like any other move. The box corner after the turn:
/// Returns the new origin corner for turning the vessel about its centre to heading.
/datum/vessel/proc/turn_origin(heading)
	var/cx = ox + (box_w() - 1) / 2
	var/cy = oy + (box_h() - 1) / 2
	var/old_dir = dir
	dir = heading
	var/nx = round(cx - (box_w() - 1) / 2)
	var/ny = round(cy - (box_h() - 1) / 2)
	dir = old_dir
	return list(nx, ny)

/// Turns the vessel to heading at once. Returns TRUE on success.
/datum/vessel/proc/turn_to(heading)
	if (heading == dir)
		return TRUE
	var/list/corner = turn_origin(heading)
	return relocate(corner[1], corner[2], heading)

// A turn ordered at the wheel: the water she will swing over is marked, and
// she comes about VESSEL_PATH_WARNING later. Returns FALSE with last_refusal
// set when she cannot turn here.
/// Orders a turn to heading, which completes after a delay. Returns FALSE when refused.
/datum/vessel/proc/order_turn(heading)
	if (turning_to)
		last_refusal = "she is already coming about"
		return FALSE
	if (heading == dir)
		return TRUE
	var/list/corner = turn_origin(heading)
	if (!plan_move(corner[1], corner[2], heading, cells(), list(), list()))
		return FALSE
	mark_path(corner[1], corner[2], heading)
	turning_to = heading
	addtimer(CALLBACK(src, PROC_REF(finish_turn)), VESSEL_PATH_WARNING)
	return TRUE

/// Completes a pending turn, waiting while the world saves. Returns TRUE when the turn was made.
/datum/vessel/proc/finish_turn()
	var/heading = turning_to
	if (!heading)
		return FALSE
	// A turn that falls due while the world saves waits for the save to end
	// instead of rewriting the decks under it.
	if (persistence_save_in_progress && placed && !anchored && !sunk)
		if (!turn_held_for_save)
			turn_held_for_save = TRUE
			crew_message(SPAN_NOTICE("She holds her turn while the world saves."))
		addtimer(CALLBACK(src, PROC_REF(finish_turn)), VESSEL_PATH_WARNING)
		return FALSE
	turn_held_for_save = FALSE
	turning_to = 0
	if (!placed || anchored || sunk)
		clear_path()
		return FALSE
	. = turn_to(heading)
	if (!.)
		clear_path()
		crew_message(SPAN_WARNING("The ship cannot come about: [last_refusal]."))

// Switches every deck light aboard.
/// Turns the vessel's deck lamps on or off according to state.
/datum/vessel/proc/set_deck_lights(state)
	deck_lights_on = state
	for (var/turf/T in cells())
		for (var/obj/structure/lamp/lamp_small/alwayson/deck/L in T) // any storey: a hull carries everything on her, whatever deck it is on
			L.lit = state
			L.do_light()

// ---- Damage control ----

// The compartments the decks below the waterline are divided into.
/// Returns the list of compartment ids of the vessel.
/datum/vessel/proc/compartments()
	. = list()
	if (flooding)
		for (var/cid in flooding.compartment_turfs)
			if (cid)
				. += cid
	// Those of a deck below laid as a storey (vessel_lower_storeys.dm).
	. |= lower_compartments()

/// Returns how many compartments are flooded.
/datum/vessel/proc/flooded_compartments()
	. = 0
	for (var/cid in compartments())
		if ((flooding && flooding.is_compartment_flooded(cid)) || lower_compartment_flooded(cid))
			.++

/// Returns how many flooded compartments sink the vessel.
/datum/vessel/proc/sink_threshold()
	return VESSEL_SINK_COMPARTMENTS

// Called every second by the ship's flooding controller: the list grows
// with each flooded compartment, and at the threshold the ship goes down.
/// Periodic check that slows the vessel for flooding and sinks it when too many compartments flood.
/datum/vessel/proc/damage_tick()
	if (!placed || sunk)
		return
	lower_flood_tick()
	var/flooded = flooded_compartments()
	var/cap = max(VESSEL_SPEED_STOP, top_speed - flooded)
	if (cap != max_speed)
		var/list/speeds = list("all stop", "slow ahead", "half ahead", "full ahead")
		max_speed = cap
		if (flooded)
			crew_message(SPAN_WARNING("<b>The ship lists</b> with [flooded] compartment\s flooded: [speeds[cap + 1]] is all she will make."))
		else
			crew_message(SPAN_NOTICE("The ship rides level again."))
		if (speed > max_speed)
			speed = max_speed
			if (speed <= 0)
				stop_sailing()
	if (flooded >= sink_threshold())
		sink()

// The ship goes down. Fittings (anchored structures) and vehicles are lost
// with her; crew and loose cargo on the lower decks come up to the surface
// water above them, those on the upper decks fall to it, and those on the
// surface deck find themselves swimming where the deck was. Wreckage floats
// where she sank; the sea, rock and sky come back as for remove().
/// Sinks the vessel, warning the crew to abandon ship.
/datum/vessel/proc/sink()
	if (sunk || !placed)
		return
	sunk = TRUE
	crew_message(SPAN_DANGER("<b>Abandon ship!</b> [capitalize(name)] is going down!"))
	stop_sailing()
	// Whoever is on a deck below laid as a storey comes up to her surface deck first.
	for (var/datum/vessel_level/L in levels)
		if (L.storey < 0)
			empty_lower_storey_deck(L)
	var/list/surface = list()
	var/list/swimmers = list()
	for (var/turf/T in cells())
		if (T.z == base_z)
			surface += T
		var/turf/above = T.z == base_z ? T : locate(T.x, T.y, base_z)
		for (var/atom/movable/M in T) // any storey: a hull carries everything on her, whatever deck it is on
			if (M.loc != T || QDELETED(M) || !M.craft_cargo())
				continue
			if (istype(M, /obj/structure/vehicleparts) || istype(M, /obj/effect/pseudovehicle))
				// The controls sit inside a frame: take them down with it.
				if (istype(M, /obj/structure/vehicleparts/frame))
					var/obj/structure/vehicleparts/frame/F = M
					if (F.axis && !QDELETED(F.axis))
						qdel(F.axis)
				qdel(M)
				continue
			if (istype(M, /obj/structure))
				var/obj/structure/S = M
				if (S.anchored || S.not_movable)
					qdel(S)
					continue
			if (isliving(M))
				swimmers += M
			if (above && above != T)
				M.forceMove(above)
	remove()
	var/wreckage = 0
	for (var/turf/T in shuffle(surface))
		if (wreckage >= 5)
			break
		if (istype(T, /turf/floor/beach/water))
			var/obj/structure/barricade/debris/D = new(T)
			D.name = "wreckage of the [name]"
			D.desc = "Splintered decking and twisted plating, all that floats of \the [name]."
			D.density = FALSE
			wreckage++
	for (var/mob/living/M in swimmers)
		if (M.client)
			to_chat(M, SPAN_DANGER("The sea closes over the decks and you are in the water."))
	qdel(src)

// Takes fuel oil into the bunkers; returns how much was taken.
/// Adds up to amount of fuel to the bunkers and returns how much was taken.
/datum/vessel/proc/bunker(amount)
	var/taken = clamp(amount, 0, fuel_capacity - fuel)
	fuel += taken
	return taken

/// Returns how many hops the current fuel allows at the present speed.
/datum/vessel/proc/hops_of_fuel()
	if (!fuel_burn(VESSEL_SPEED_SLOW))
		return INFINITY
	if (speed <= 0)
		return fuel >= VESSEL_FUEL_PER_STEP ? round(fuel / VESSEL_FUEL_PER_STEP) : 0
	return round(fuel / (speed * VESSEL_FUEL_PER_STEP))

// The first thing the surface deck would meet ahead of the bow within
// VESSEL_CHART_RANGE tiles, as "name, N tiles ahead", or null for open sea.
/// Returns text describing what lies ahead of the vessel, or null when not placed.
/datum/vessel/proc/ahead_text()
	if (!placed)
		return null
	var/datum/vessel_level/L = level_for_z(base_z)
	if (!L)
		return null
	var/dx = 0
	var/dy = 0
	switch (dir)
		if (EAST) dx = 1
		if (WEST) dx = -1
		if (NORTH) dy = 1
		if (SOUTH) dy = -1
	for (var/tiles = 1, tiles <= VESSEL_CHART_RANGE, tiles++)
		for (var/v = 0, v < beam, v++)
			var/u = length - 1
			if (!L.spec_at(u, v))
				continue
			var/turf/bow = cell_turf(L, u, v, ox, oy, dir)
			if (!bow)
				continue
			var/turf/T = locate(bow.x + dx * tiles, bow.y + dy * tiles, bow.z)
			if (!T)
				return "the edge of the world, [tiles] tile\s ahead"
			var/allowed = FALSE
			for (var/path in L.allowed)
				if (istype(T, path))
					allowed = TRUE
					break
			if (!allowed)
				return "[T.name], [tiles] tile\s ahead"
			for (var/atom/movable/M in T) // any storey: a building over the water is in the way, but not works under it
				if (M.loc == T && M.density && !istype(M, /atom/movable/lighting_overlay) && !sea_wildlife_in_water(M, T) && !storey_in_open_water(M))
					return "[M.name], [tiles] tile\s ahead"
	return null

// The chart and telegraph read at the helm.
/// Returns the chart report text for the vessel: position, heading, speed, anchor and fuel.
/datum/vessel/proc/chart_text()
	var/list/speeds = list("all stop", "slow ahead", "half ahead", "full ahead")
	var/list/lines = list()
	lines += "[capitalize(name)] at [ox + round((box_w() - 1) / 2)], [oy + round((box_h() - 1) / 2)], bow to the [dir2text(dir)], [speeds[speed + 1]], anchor [anchored ? "down" : "up"]."
	if (fuel_burn(VESSEL_SPEED_SLOW))
		lines += "Bunkers: [fuel] of [fuel_capacity] units of fuel oil, [hops_of_fuel()] hop\s at [speed > 0 ? speeds[speed + 1] : "slow ahead"]."
	else
		lines += "Under sail: she needs no fuel and makes [speeds[top_speed + 1]] at best."
	var/ahead = ahead_text()
	lines += ahead ? "Ahead: [ahead]." : "Ahead: open sea for [VESSEL_CHART_RANGE] tiles."
	var/list/comps = compartments()
	if (comps.len)
		var/flooded = flooded_compartments()
		lines += "Damage control: [flooded] of [comps.len] compartments flooded[flooded ? ", the ship lists and [speeds[max_speed + 1]] is all she will make; [sink_threshold()] flooded sinks her" : ""]."
	var/datum/craft/C = craft_of_vessel(src, FALSE)
	if (C)
		lines += C.magnetic_text()
	if (last_refusal)
		lines += "Last refusal: [last_refusal]."
	return jointext(lines, "<br>")

// ---- Saved state ----

// Everything a world save needs to bring the ship back: its type, place,
// telegraph and fuel, and what lay under each cell. The decks themselves are
// saved as turfs; the helm keeps this text and rebuilds the datum on load.
/// Returns the vessel's state serialized as JSON text for saving.
/datum/vessel/proc/save_state()
	var/list/state = list("type" = "[type]", "ox" = ox, "oy" = oy, "base_z" = base_z, "dir" = dir, "speed" = speed, "anchored" = anchored, "fuel" = fuel, "deck_lights" = deck_lights_on)
	var/list/decks = list()
	for (var/datum/vessel_level/L in levels)
		var/list/originals = list()
		for (var/key in L.originals)
			originals[key] = "[L.originals[key]]"
		decks += list(list("dz" = L.dz, "storey" = L.storey, "originals" = originals))
	state["decks"] = decks
	if (length(lower_water))
		state["lower_water"] = lower_water
	return json_encode(state)

// Rebuilds a placed vessel from save_state() text over decks that are already
// on the map, or returns null when the text is unusable.
/// Rebuilds and returns a vessel from saved JSON text, or null when invalid.
/proc/vessel_restore_state(text)
	if (!text)
		return null
	var/list/state = json_decode(text)
	if (!islist(state))
		return null
	var/path = text2path(state["type"])
	if (!ispath(path, /datum/vessel))
		return null
	var/datum/vessel/V = new path
	V.ox = state["ox"]
	V.oy = state["oy"]
	V.base_z = state["base_z"]
	V.dir = state["dir"]
	V.speed = state["speed"]
	V.anchored = state["anchored"]
	V.fuel = state["fuel"]
	if (!isnull(state["deck_lights"]))
		V.deck_lights_on = state["deck_lights"]
	var/list/decks = state["decks"]
	for (var/datum/vessel_level/L in V.levels)
		L.z = V.base_z + L.dz
		L.storey = 0
		L.originals = list()
		for (var/list/deck in decks)
			if (deck["dz"] != L.dz)
				continue
			if (deck["storey"])
				L.z = V.base_z
				L.storey = deck["storey"]
			var/list/originals = deck["originals"]
			for (var/key in originals)
				var/original = text2path(originals[key])
				if (original)
					L.originals[key] = original
	var/list/lower_water = state["lower_water"]
	if (islist(lower_water) && lower_water.len)
		V.lower_water = lower_water
	V.placed = TRUE
	// A deck saved on a level of its own (from before vessels kept every deck as a storey) comes back as a storey of her surface deck.
	for (var/datum/vessel_level/L in V.levels)
		if (L.storey || !L.dz)
			continue
		L.z = V.base_z
		L.storey = L.dz
		L.originals = list()
		if (!V.storey_deck_laid(L))
			V.lay_storey_deck(L)
	// The deck tiles registered with whatever controller they found while
	// loading; they are the ship's now.
	for (var/turf/floor/sub_deck/T in V.deck_turfs())
		if (T.flooding_owner && T.flooding_owner != V.flooding)
			T.flooding_owner.unregister_turf(T)
	V.flooding.rebind_turfs(V.deck_turfs(), list())
	if (V.speed > 0 && !V.anchored)
		V.start_sailing()
	V.restored()
	return V

// ---- Turf state carried across a hop ----

/// Hook for capturing a turf's state when a vessel covers it. Returns null by default.
/turf/proc/vessel_capture()
	return null

/// Hook for restoring a turf's captured state from state. Does nothing by default.
/turf/proc/vessel_restore(list/state)
	return

/turf/wall/sub_hull/vessel_capture()
	return list("integrity" = hull_integrity, "breached" = breached, "shored" = shored, "inflow" = breach_inflow_rate)

/turf/wall/sub_hull/vessel_restore(list/state)
	hull_integrity = state["integrity"]
	breached = state["breached"]
	shored = state["shored"]
	breach_inflow_rate = state["inflow"]
	if (breached)
		overlays += image(icon = 'icons/obj/machines/submarine.dmi', icon_state = "breach_glow")

/turf/wall/sub_bulkhead/vessel_capture()
	return list("health" = health, "watertight" = watertight)

/turf/wall/sub_bulkhead/vessel_restore(list/state)
	health = state["health"]
	watertight = state["watertight"]
	if (health <= 0)
		icon_state = "damaged"

/turf/floor/sub_deck/vessel_capture()
	return list("water" = water_depth, "inflow" = water_inflow_rate, "fire" = fire_active, "fire_temperature" = fire_temperature, "fire_duration" = fire_duration)

/turf/floor/sub_deck/vessel_restore(list/state)
	water_depth = state["water"]
	water_inflow_rate = state["inflow"]
	fire_active = state["fire"]
	fire_temperature = state["fire_temperature"]
	fire_duration = state["fire_duration"]
	if (water_depth > 0)
		refresh_water_overlay()
