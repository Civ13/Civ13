// The craft core (docs/craft-core.md).
//
// A craft is an identity: its name, its crew register, its token on a chart,
// the berth it lies at and the crafts it carries. It has no shape of its own.
// How it physically moves is its body (/datum/craft_body) and what pushes it
// are its drives (/datum/craft_drive), so a new kind of craft is a new body or
// drive and never a second copy of the crew, berth and chart code.
//
// Turf-built vessels (naval/vessel.dm) are the first body: a template body
// wraps a /datum/vessel and forwards to it, so the carrier and the slipway
// ships are crafts without any change to how they sail or save.
//
// Nothing here stores world.time. Crafts are rebuilt from their bodies after
// a load; what must outlive a restart lives in the saved objects that own
// them (a helm's vessel_state, a register's saved fields).

var/global/list/crafts = list()

/datum/craft
	var/name = "craft"
	var/datum/craft_body/body
	var/list/drives = list()             // /datum/craft_drive
	var/datum/craft_register/register
	var/datum/chart_token/token
	var/obj/structure/berth/berth        // Where it lies, or null when under way.
	var/datum/berth_ticket/ticket        // A docking in progress.
	var/datum/craft/carrier              // The craft carrying this one, if any.
	var/list/carried = list()            // Crafts berthed aboard this one.
	// Everything marked aboard her apart from the ground: up in the sky storey
	// (naval/air_hull_sky.dm) or dived on the water storeys (naval/hull_sea_storeys.dm).
	var/tmp/list/aloft_aboard

/datum/craft/New(datum/craft_body/new_body)
	..()
	crafts += src
	if (new_body)
		set_body(new_body)

/datum/craft/Destroy()
	crafts -= src
	if (voyage_plan) // naval/voyage_plan.dm
		qdel(voyage_plan)
	if (passage)
		passage.finish(null)
	chart_clear() // naval/sea_passage.dm
	stop_sailing()
	turning_to = 0
	clear_path()
	if (tow_out)
		tow_out.release()
	if (tow_in)
		tow_in.release()
	tow_ignore_craft = null
	if (grapple)
		grapple.release()
	if (ticket)
		ticket.release()
	if (berth && berth.occupant == src)
		berth.occupant = null
	berth = null
	if (carrier)
		carrier.carried -= src
		carrier = null
	for (var/datum/craft/C in carried)
		C.carrier = null
	carried.Cut()
	if (body)
		body.craft = null
		body = null
	for (var/datum/craft_drive/D in drives)
		D.craft = null
	drives.Cut()
	if (token)
		token.craft = null
		token = null
	register = null
	return ..()

/// Replaces this craft's body with new_body and takes its name.
/datum/craft/proc/set_body(datum/craft_body/new_body)
	if (body)
		body.craft = null
	body = new_body
	if (body)
		body.craft = src
		name = body.craft_name() || name

/// Adds drive D to this craft. Returns FALSE when it is missing or already fitted.
/datum/craft/proc/add_drive(datum/craft_drive/D)
	if (!D || (D in drives))
		return FALSE
	drives += D
	D.craft = src
	return TRUE

/// Removes drive D from this craft. Returns FALSE when it was not fitted.
/datum/craft/proc/remove_drive(datum/craft_drive/D)
	if (!(D in drives))
		return FALSE
	drives -= D
	D.craft = null
	return TRUE

// The party that owns it, or null while nobody has registered it.
/// Returns the party that registered this craft, or null.
/datum/craft/proc/party()
	return register ? register.party : null

// Tiles of hull: what the drives have to push. Water in her bilge weighs
// like more of them (naval/hull_ledger.dm).
/// Returns the craft's mass in tiles, including structure weight, water, load and fouling.
/datum/craft/proc/mass()
	. = body ? max(1, body.tile_count()) : 1
	// Her floors past plank weight, and her other decks (naval/hull_weight.dm).
	. = max(1, . + structure_weight)
	if (ledger)
		. += ledger.water_weight() + ledger.load_weight() + ledger.foul_weight()

// Push from every drive that is switched on and has fuel.
/// Returns the total thrust of the craft's drives.
/datum/craft/proc/thrust()
	. = 0
	for (var/datum/craft_drive/D in drives)
		. += D.push()

// Push per tile of hull: what speed and acceleration are worked out from.
/// Returns the craft's thrust divided by its mass.
/datum/craft/proc/thrust_per_tile()
	return thrust() / mass()

// TRUE when this mob may take the helm. A craft nobody registered is open.
/// Returns TRUE when user may steer this craft.
/datum/craft/proc/may_steer(mob/user)
	return register ? register.may_steer(user) : TRUE

// Every craft carried aboard, and those carried by them, nearest first.
/// Returns every craft carried aboard this one, including those carried by carried crafts.
/datum/craft/proc/all_carried()
	. = list()
	var/list/queue = carried.Copy()
	while (queue.len)
		var/datum/craft/C = queue[1]
		queue.Cut(1, 2)
		if (C in .)
			continue
		. += C
		queue += C.carried

// Hooks for subtypes and for the systems built on the core. Called by the body
// after a move or a turn it made.
/// Called after the craft moves from old_origin: casts it off its berth and updates its token.
/datum/craft/proc/on_hop(turf/old_origin)
	// A craft that moves has left her berth.
	if (berth)
		cast_off()
	if (token)
		token.follow_craft()
	// Her wiping wears off and a degaussing coil draws power as she goes
	// (naval/degaussing.dm), then the mines near the water she just crossed
	// feel her (naval/naval_mines.dm).
	var/turf/now = body ? body.origin() : null
	if (old_origin && now && old_origin.z == now.z)
		magnetic_moved(get_dist(old_origin, now))
	if (naval_mines.len)
		check_naval_mines()
	// What she carries in her cradles came with her (deck_berth.dm).
	if (carried.len)
		tell_carried()
	// Dived on the water storeys, what is aboard stays hidden from the surface (naval/hull_sea_storeys.dm).
	if (aloft_aboard && !istype(src, /datum/craft/air))
		sea_dived_redraw()

/// Called when the craft turns by angle: casts it off its berth and affects its sails.
/datum/craft/proc/on_turn(angle)
	if (berth)
		cast_off()
	// Her set sails are taken aback (naval/hull_capstan.dm).
	if (angle && ledger)
		ledger.sails_taken_aback()
	// Vehicles left loose on her deck slide (craft/vehicle_lashing.dm).
	if (angle)
		slide_loose_vehicles()

// ---------------------------------------------------------------- bodies

// How a craft physically exists and moves. Subtypes: a template body (a
// turf-built vessel), later a built body (a player hull) and object bodies
// (pods, vehicles, train consists).
/datum/craft_body
	var/datum/craft/craft
	var/last_refusal = ""
	var/last_move_ms = 0

/datum/craft_body/Destroy()
	if (craft && craft.body == src)
		craft.body = null
	craft = null
	return ..()

/// Returns the name this body gives its craft, or null. Overridden by subtypes.
/datum/craft_body/proc/craft_name()
	return null

// TRUE while the body stands on the map.
/// Returns TRUE when the body is placed in the world. FALSE by default.
/datum/craft_body/proc/placed()
	return FALSE

// Every turf of the body, all levels.
/// Returns the turfs the body occupies. Empty by default.
/datum/craft_body/proc/cells()
	return list()

/// Returns how many tiles the body occupies.
/datum/craft_body/proc/tile_count()
	return length(cells())

/// Returns TRUE when turf T is one of the body's cells.
/datum/craft_body/proc/contains(turf/T)
	return T in cells()

// TRUE when T is one of her tiles on any deck she has (built hulls carry
// decks above and below their own level).
/// Returns TRUE when turf T is carried along with the body.
/datum/craft_body/proc/carries(turf/T)
	return contains(T)

// The south-west corner of the body's box on its main level, or null.
/// Returns the turf the body is positioned from, or null.
/datum/craft_body/proc/origin()
	return null

// Where the bow points: a cardinal direction.
/// Returns the body's heading. North by default.
/datum/craft_body/proc/heading()
	return NORTH

// Along the bow axis and across it, in tiles.
/// Returns the body's length in tiles.
/datum/craft_body/proc/length_tiles()
	return 1

/// Returns the body's width in tiles.
/datum/craft_body/proc/beam_tiles()
	return 1

// TRUE when the body could stand with its box corner at (x, y), bow to
// heading, writing nothing. The reason it could not is in last_refusal.
/// Returns whether the body can move to x, y facing heading. Refuses by default.
/datum/craft_body/proc/can_move_to(x, y, heading)
	last_refusal = "it cannot move"
	return FALSE

// Moves the whole body. TRUE when it moved; it then tells the craft.
/// Moves the body to x, y facing heading. Refuses by default.
/datum/craft_body/proc/move_to(x, y, heading)
	last_refusal = "it cannot move"
	return FALSE

/// Turns the body to face heading. Refuses by default.
/datum/craft_body/proc/turn_to(heading)
	last_refusal = "it cannot turn"
	return FALSE

// Everything movable aboard, for the move and turn hooks.
/// Returns the things on the body's cells that move with it.
/datum/craft_body/proc/aboard()
	. = list()
	for (var/turf/T in cells())
		for (var/atom/movable/M in T) // any storey: cargo_rides() leaves out what is not aboard
			if (M.loc != T || QDELETED(M))
				continue
			if (!M.craft_cargo() || !cargo_rides(M))
				continue
			. += M

// TRUE when M, standing on one of her tiles, rides with her: everything does,
// but an airship up in the sky storey carries only what is aboard her and
// passes over the ground under her (naval/air_hull_sky.dm).
/// Returns TRUE when M on one of this body's tiles is carried with it.
/datum/craft_body/proc/cargo_rides(atom/movable/M)
	// What flies over her in the sky storey (aircraft_surface_flight.dm) is not on her deck.
	return !M.aloft_in || !aloft_carrier_up(M.aloft_in)

// A turf-built vessel (naval/vessel.dm) as a body. The vessel keeps every
// rule it has; this only forwards.
/datum/craft_body/template
	var/datum/vessel/vessel

/datum/craft_body/template/New(datum/vessel/V)
	..()
	vessel = V

/datum/craft_body/template/Destroy()
	vessel = null
	return ..()

/datum/craft_body/template/craft_name()
	return vessel ? vessel.name : null

/datum/craft_body/template/placed()
	return vessel && vessel.placed

/datum/craft_body/template/cells()
	return placed() ? vessel.cells() : list()

/datum/craft_body/template/contains(turf/T)
	return placed() && vessel.contains(T)

/datum/craft_body/template/origin()
	return placed() ? locate(vessel.ox, vessel.oy, vessel.base_z) : null

/datum/craft_body/template/heading()
	return vessel ? vessel.dir : NORTH

/datum/craft_body/template/length_tiles()
	return vessel ? vessel.length : 1

/datum/craft_body/template/beam_tiles()
	return vessel ? vessel.beam : 1

/datum/craft_body/template/can_move_to(x, y, heading)
	if (!placed())
		last_refusal = "she is not afloat"
		return FALSE
	. = vessel.plan_move(x, y, heading, vessel.cells(), list(), list())
	if (!.)
		last_refusal = vessel.last_refusal

// The vessel itself tells its craft about every hop and turn
// (datum/vessel/relocate), whoever asked for the move.
/datum/craft_body/template/move_to(x, y, heading)
	if (!placed())
		last_refusal = "she is not afloat"
		return FALSE
	. = vessel.relocate(x, y, heading)
	last_move_ms = vessel.last_hop_ms
	if (!.)
		last_refusal = vessel.last_refusal

/datum/craft_body/template/turn_to(heading)
	if (!placed())
		last_refusal = "she is not afloat"
		return FALSE
	. = vessel.turn_to(heading)
	last_move_ms = vessel.last_hop_ms
	if (!.)
		last_refusal = vessel.last_refusal

// The counter-clockwise angle, as turn() takes it, from one cardinal heading
// to another: 90, 180, -90 or 0.
/// Returns the angle between two headings, in degrees, folded into the turning range.
/proc/craft_turn_angle(old_heading, new_heading)
	. = dir2angle(old_heading) - dir2angle(new_heading)
	if (. > 180)
		. -= 360
	else if (. < -90)
		. += 360

// The craft around a vessel, made the first time it is asked for.
/// Returns the craft for vessel V, creating it when make is TRUE. Returns null when V is missing.
/proc/craft_of_vessel(datum/vessel/V, make = TRUE)
	if (!V || QDELETED(V))
		return null
	for (var/datum/craft/C in crafts)
		var/datum/craft_body/template/B = C.body
		if (istype(B) && B.vessel == V)
			return C
	return make ? new /datum/craft(new /datum/craft_body/template(V)) : null

// The craft standing on this turf, or null.
/// Returns the craft at turf T, or null.
/proc/craft_at(turf/T)
	if (!T)
		return null
	var/datum/vessel/V = vessel_at(T)
	if (V)
		return craft_of_vessel(V)
	for (var/datum/craft/C in crafts)
		if (C.body && !istype(C.body, /datum/craft_body/template) && C.body.contains(T))
			return C
	return null

// Drops the crafts whose vessel is gone. Called by anything that lists crafts.
/// Deletes crafts whose vessel has gone.
/proc/crafts_prune()
	for (var/datum/craft/C in crafts)
		var/datum/craft_body/template/B = C.body
		if (istype(B) && (!B.vessel || QDELETED(B.vessel) || !(B.vessel in naval_vessels)))
			qdel(C)

// ---------------------------------------------------------------- drives

// One source of push: a sail, a bank of oars, an engine, a thruster.
/datum/craft_drive
	var/name = "drive"
	var/datum/craft/craft
	var/thrust = 0             // Push at full power.
	var/enabled = TRUE

/datum/craft_drive/Destroy()
	if (craft)
		craft.drives -= src
		craft = null
	return ..()

// Fuel it holds and can hold, in its own units; a drive that needs none
// (sails, oars) reports a full tank of 1.
/// Returns the fuel this drive has left. 1 by default.
/datum/craft_drive/proc/fuel_left()
	return 1

/// Returns the fuel capacity of this drive. 1 by default.
/datum/craft_drive/proc/fuel_capacity()
	return 1

/// Returns TRUE when the drive is enabled and has fuel.
/datum/craft_drive/proc/ready()
	return enabled && fuel_left() > 0

// The push it gives now.
/// Returns the thrust this drive gives now, or 0 when it is not ready.
/datum/craft_drive/proc/push()
	return ready() ? thrust : 0

// Takes fuel for a burn at that share of full power. Returns the share of
// the burn it could pay for, 0 to 1.
/// Burns fuel for the given share of a burn. Returns 1 when the drive is ready, else 0.
/datum/craft_drive/proc/burn(share = 1)
	return ready() ? 1 : 0

// ---------------------------------------------------------------- hooks aboard

// Called on everything aboard when its craft has turned. angle is
// counter-clockwise in degrees, as turn() takes it. Objects and creatures
// turn with the craft, so a cannon that pointed over the port rail still
// does. A type whose facing must not follow the hull overrides this.
/// Hook called when craft C turns by angle while this is aboard. Does nothing by default.
/atom/movable/proc/craft_turned(datum/craft/C, angle)
	return

/obj/craft_turned(datum/craft/C, angle)
	if (!angle)
		return
	set_dir(turn(dir, angle))
	deck_quartered(angle) // 1713/sawmill_facing.dm

// Loose things keep their place on the deck plank they lie on.
/obj/item/craft_turned(datum/craft/C, angle)
	..()
	if (!pixel_x && !pixel_y)
		return
	var/px = pixel_x
	var/py = pixel_y
	switch (angle)
		if (90)
			pixel_x = -py
			pixel_y = px
		if (-90)
			pixel_x = py
			pixel_y = -px
		if (180, -180)
			pixel_x = -px
			pixel_y = -py

/mob/craft_turned(datum/craft/C, angle)
	if (!angle)
		return
	carried_round(angle)
	camera_align_update(src)

/// Turns this mob with the deck or vehicle under it, which has just come round by angle, counter-clockwise in degrees.
/mob/proc/carried_round(angle)
	if (facing_dir)
		facing_dir = turn(facing_dir, angle)
	dir = turn(dir, angle)

// Called on something aboard after a move that carried it, by bodies that
// move things one at a time. A template body moves whole tiles and does not
// call it on a plain hop.
/// Hook called when craft C moves from old_loc while this is aboard. Does nothing by default.
/atom/movable/proc/craft_moved(datum/craft/C, turf/old_loc)
	return
