// ============================================================
// Vehicle offsets (docs/vehicle-offset.md): a vehicle that moves by pixels
// ------------------------------------------------------------
// One shared sub-tile offset per vehicle, the way free-moving players move.
// Every pulse synchronizes step_x/step_y on everything the vehicle
// carries, so the hull, the riders and the cargo stay together to the pixel
// and the riders' views follow their own step offset. The vehicle's own
// whole-tile step runs only when the offset passes half a tile; the offset
// then wraps back by a tile, so every carried thing stays filed under the
// tile beneath its centre (offsets -16 to 15, as players since #4333).
//
// Tiles stay the truth for everything else: contents, saves, shots, sight.
// A save drops the offset (snap()); a loaded vehicle starts square on its
// tile. Nothing here is saved.
//
// Phase 0: the core and its native probe only (tests/vehicle_offset). No
// vehicle owns one yet, so nothing in play changes.
// ============================================================

#define VEHICLE_OFFSET_TILE 32
#define VEHICLE_OFFSET_HALF 16
// The longest single advance; a faster pulse is split so that no tile edge is skipped.
#define VEHICLE_OFFSET_CHUNK 15
// VEHICLE_OFFSET_WATCH_RECHECK and VEHICLE_OFFSET_WATCH_RANGE: code/__defines/vehicle_offset.dm.

// Every live vehicle offset, so that a save can drop them all at once.
var/global/list/vehicle_offsets = list()
// Everything a vehicle offset carries, to the offset carrying it.
var/global/list/vehicle_offset_riders = list()

// Pixels per tick that cover one tile in this many deciseconds.
/// Returns the offset speed in pixels per tick for a movement taking ds_per_tile per tile.
/proc/vehicle_offset_speed(ds_per_tile)
	if (!isnum(ds_per_tile) || ds_per_tile <= 0)
		return 0
	return VEHICLE_OFFSET_TILE * world.tick_lag / ds_per_tile

// Drops every vehicle offset before a save collects the world.
/// Snaps every vehicle offset mover back onto the tile grid.
/proc/vehicle_offset_snap_all()
	for (var/datum/vehicle_offset/O in vehicle_offsets)
		O.snap()
	// Frame vehicles drawn turned for free steering are drawn square (craft/vehicle_free_steer_frame.dm).
	steer_square_all_axes()

// The tiles an atom covers: its bounds, plus its step offset when with_step is set.
/// Returns the turfs that A covers, optionally including its pixel step.
/proc/vehicle_offset_tiles(atom/movable/A, with_step = FALSE)
	. = list()
	if (!A || !isturf(A.loc))
		return
	var/sx = with_step ? A.step_x : 0
	var/sy = with_step ? A.step_y : 0
	// round() with one argument is floor, so negative offsets reach the tile behind.
	var/x0 = A.x + round((A.bound_x + sx) / VEHICLE_OFFSET_TILE)
	var/y0 = A.y + round((A.bound_y + sy) / VEHICLE_OFFSET_TILE)
	var/x1 = A.x + round((A.bound_x + sx + A.bound_width - 1) / VEHICLE_OFFSET_TILE)
	var/y1 = A.y + round((A.bound_y + sy + A.bound_height - 1) / VEHICLE_OFFSET_TILE)
	for (var/tx = x0 to x1)
		for (var/ty = y0 to y1)
			var/turf/T = locate(tx, ty, A.z)
			if (T)
				. |= T

/datum/vehicle_offset
	var/atom/movable/owner = null // holder: The vehicle (an axis, a one-object vehicle).
	var/ox = 0                     // Shared offset, -16 to 15.
	var/oy = 0
	var/speed_x = 0                // Pixels per pulse, signed.
	var/speed_y = 0
	var/rest_x = 0                 // Fractions of a pixel carried to the next pulse.
	var/rest_y = 0
	var/list/carried = list()      // atom = list(own x, own y) on top of the shared offset.
	var/list/footprint = list()    // The carried things whose tiles are the vehicle's body.
	var/blocked_dir = 0            // The direction the last pulse was stopped in, or 0.
	var/pulses = 0
	var/crossings = 0
	var/snaps = 0                  // Counts snap(): a check or step that squared the vehicle ends the pulse.
	var/watch_checked = -1000
	var/watch_cached = FALSE
	var/write_changed_steps_only = FALSE

/datum/vehicle_offset/New(atom/movable/vehicle)
	..()
	owner = vehicle
	vehicle_offsets += src

/datum/vehicle_offset/Destroy()
	vehicle_offsets -= src
	snap()
	for (var/atom/movable/A in carried)
		if (vehicle_offset_riders[A] == src)
			vehicle_offset_riders -= A
	carried = list()
	footprint = list()
	owner = null
	return ..()

// Carries A; its own offset now (minus the shared one) is kept on top of the shared offset.
/// Starts carrying A, keeping its current offset from the vehicle.
/datum/vehicle_offset/proc/carry(atom/movable/A, body = FALSE)
	if (!A)
		return
	carry_at(A, A.step_x - ox, A.step_y - oy, body)

// Carries A at a fixed place on the vehicle: a seated rider sits at (0, 0).
// Each entry is list(own x, own y, drawn x, drawn y): the last two are where
// draw() last put A, in absolute pixels, so that settle() can tell when A
// moved by itself (a person walking on the deck).
/// Starts carrying A at the given own offset. Counts it in the footprint when body is set.
/datum/vehicle_offset/proc/carry_at(atom/movable/A, own_x = 0, own_y = 0, body = FALSE)
	if (!A)
		return
	carried[A] = list(own_x, own_y, A.x * VEHICLE_OFFSET_TILE + A.step_x, A.y * VEHICLE_OFFSET_TILE + A.step_y)
	vehicle_offset_riders[A] = src
	if (body)
		footprint |= A

// Drawn at once: settle() reads a thing's own offset from where it stands, so one
// left undrawn until the next pulse would be read as standing short of its tile.
/// Starts carrying A square on its tile of the vehicle and draws it there.
/datum/vehicle_offset/proc/seat_square(atom/movable/A, body = FALSE)
	carry_at(A, 0, 0, body)
	if (free_view_straights)
		free_view_raised_dirty = TRUE
	draw_one(A)

// Stops carrying A. With keep_place it stays where it is drawn (a rider getting
// off steps off where the vehicle is); otherwise it gets its own offset back.
/// Stops carrying A, optionally leaving it where it stands.
/datum/vehicle_offset/proc/drop(atom/movable/A, keep_place = FALSE)
	if (!(A in carried))
		return
	var/list/own = carried[A]
	carried -= A
	footprint -= A
	if (vehicle_offset_riders[A] == src)
		vehicle_offset_riders -= A
	if (!QDELETED(A) && !keep_place)
		if (free_view_straights)
			free_view_raised_dirty = TRUE
		A.step_x = own[1]
		A.step_y = own[2]

// Writes the shared offset on everything carried. Direct writes: no Move(), no turf events.
/// Redraws every carried thing at the current offset.
/datum/vehicle_offset/proc/draw()
	if (free_view_straights && carried.len)
		free_view_raised_dirty = TRUE
	for (var/atom/movable/A in carried)
		if (QDELETED(A))
			carried -= A
			footprint -= A
			continue
		draw_one(A)

/// Writes the current offset onto one carried thing.
/datum/vehicle_offset/proc/draw_one(atom/movable/A)
	var/list/own = carried[A]
	if (write_changed_steps_only)
		var/target_x = ox + own[1]
		var/target_y = oy + own[2]
		if (A.step_x != target_x)
			A.step_x = target_x
		if (A.step_y != target_y)
			A.step_y = target_y
	else
		A.step_x = ox + own[1]
		A.step_y = oy + own[2]
	own[3] = A.x * VEHICLE_OFFSET_TILE + A.step_x
	own[4] = A.y * VEHICLE_OFFSET_TILE + A.step_y
	if (ismob(A))
		A.vehicle_offset_drawn()

// Square on the tile again, everything with it. A walk made on the deck since
// the last pulse is taken in first, so squaring does not undo it.
/// Snaps the vehicle and everything it carries back onto whole tiles and stops its motion.
/datum/vehicle_offset/proc/snap()
	var/list/walkers = walks_in_step()
	settle()
	snaps++
	speed_x = 0
	speed_y = 0
	rest_x = 0
	rest_y = 0
	if (ox || oy)
		ox = 0
		oy = 0
		draw()
	vehicle_offset_rebase_walks(walkers)

// TRUE when a player is close enough to see the pixels; cached for two seconds.
/// Returns TRUE when a player is near enough to see the vehicle move. The result is cached briefly.
/datum/vehicle_offset/proc/watched()
	if (world.time < watch_checked + VEHICLE_OFFSET_WATCH_RECHECK)
		return watch_cached
	watch_checked = world.time
	watch_cached = FALSE
	var/turf/here = get_turf(owner)
	if (here)
		for (var/client/C in clients)
			for (var/turf/there in vehicle_offset_view_turfs(C))
				if (there.z == here.z && get_dist(here, there) <= VEHICLE_OFFSET_WATCH_RANGE)
					watch_cached = TRUE
					break
			if (watch_cached)
				break
	return watch_cached

// Where a client sees from: its body, and where its view is when that is elsewhere (a camera, a scope, a ghost's eye).
/// Returns the turfs client C sees from: its mob's turf and, when different, its eye's turf.
/proc/vehicle_offset_view_turfs(client/C)
	. = list()
	var/turf/body = get_turf(C.mob)
	if (body)
		. += body
	var/turf/eye = C.eye ? get_turf(C.eye) : null
	if (eye && eye != body)
		. += eye

// The tiles the body would newly cover one step in dir.
/// Returns the turfs the footprint would enter moving in dir, or null if blocked.
/datum/vehicle_offset/proc/tiles_ahead(dir)
	var/list/body = list()
	for (var/atom/movable/A in footprint)
		body |= vehicle_offset_tiles(A, TRUE)
	. = list()
	for (var/turf/T in body)
		var/turf/next = get_step(T, dir)
		if (!next)
			return null
		if (!(next in body))
			. |= next

// TRUE when the body may start to overlap the tiles ahead in dir.
// Vehicles with their own rules (crashes, water, rails) override this.
// People and animals are the vehicle's own business (run over, shoved, a
// crash), so only walls and dense objects stop it here.
/// Returns TRUE when the vehicle can move a tile in dir without hitting anything dense.
/datum/vehicle_offset/proc/can_cover(dir)
	var/list/ahead = tiles_ahead(dir)
	if (!ahead)
		return FALSE
	for (var/turf/T in ahead)
		if (T.density)
			return FALSE
		// Only what is on the vehicle's own storey (storey_world_queries.dm).
		for (var/atom/movable/O in storey_contents(T, owner))
			if (O.density && !ismob(O) && !(O in carried))
				return FALSE
	return TRUE

// The whole-tile step. TRUE when everything carried moved one tile in dir.
// Vehicles override this with their own step (axis do_move, vehicle do_move).
/// Moves every carried thing one tile in dir. Returns FALSE when it cannot.
/datum/vehicle_offset/proc/commit(dir)
	var/list/destinations = list()
	for (var/atom/movable/A in carried)
		if (!isturf(A.loc))
			return FALSE
		var/turf/T = get_step(A.loc, dir)
		if (!T)
			return FALSE
		destinations[A] = T
	for (var/atom/movable/A in destinations)
		A.forceMove(destinations[A])
	return TRUE

// Advances the offset along one axis by d pixels (sign = way). Returns the pixels moved.
/// Advances the offset by d pixels along one axis, committing whole tiles. Returns the distance moved.
/datum/vehicle_offset/proc/advance(d, horizontal)
	. = 0
	while (d)
		var/part = clamp(d, -VEHICLE_OFFSET_CHUNK, VEHICLE_OFFSET_CHUNK)
		var/now = horizontal ? ox : oy
		var/next = now + part
		var/way = horizontal ? (part > 0 ? EAST : WEST) : (part > 0 ? NORTH : SOUTH)
		var/serial = snaps
		// Starting to overlap the next tile: it has to be open.
		if ((now <= 0 && next > 0) || (now >= 0 && next < 0))
			if (!can_cover(way))
				next = 0
				blocked_dir |= way
				d = 0
			// Its checks squared it (a crash, a change of level): the pulse ends square.
			if (snaps != serial)
				return
		// Past half a tile: the vehicle's own tile step, then wrap back by a tile.
		if (next >= VEHICLE_OFFSET_HALF || next < -VEHICLE_OFFSET_HALF)
			var/stepped = commit(way)
			if (snaps != serial)
				if (stepped)
					crossings++
				return
			if (stepped)
				crossings++
				next += (next > 0) ? -VEHICLE_OFFSET_TILE : VEHICLE_OFFSET_TILE
				carried_crossed(way)
			else
				next = (next > 0) ? VEHICLE_OFFSET_HALF - 1 : -VEHICLE_OFFSET_HALF
				blocked_dir |= way
				d = 0
		. += abs(next - now) * (part > 0 ? 1 : -1)
		if (horizontal)
			ox = next
		else
			oy = next
		if (d)
			d -= part

// At a crossing everything aboard gets the next tile and an offset a tile back in one tick.
// Dream Seeker puts a NO_STEPS body (a clientless person or animal drawn by its own
// slides) on the new tile at once but still eases its offset over the tick, so the crew
// was drawn up to a tile ahead of the deck, half a tile in the middle frame (all modes
// video, Deep Crew boat). Their pixel offset takes that back over the same tick.
/// Draws the carried NO_STEPS bodies back by the tile the vehicle just crossed in dir, closing over one tick.
/datum/vehicle_offset/proc/carried_crossed(dir)
	var/dx = (dir & EAST) ? VEHICLE_OFFSET_TILE : ((dir & WEST) ? -VEHICLE_OFFSET_TILE : 0)
	var/dy = (dir & NORTH) ? VEHICLE_OFFSET_TILE : ((dir & SOUTH) ? -VEHICLE_OFFSET_TILE : 0)
	for (var/mob/living/L in carried)
		if (!QDELETED(L) && !L.client && L.animate_movement == NO_STEPS)
			L.vehicle_carry_crossed(dx, dy)

// Walking on a moving deck. Anything carried that moved by itself since the
// last draw (a person walking, a crate shoved) keeps where it went: its own
// offset is taken again from where it stands. It stays filed under the body
// tile beneath its centre as the body is drawn, so a person at the bow is never
// filed onto the water ahead while the body overlaps it. Someone whose centre
// has left every body tile has stepped off: they are dropped where they stand
// and filed by their own centre again. Runs at the start of every pulse;
// seated riders and cargo that did not move cost one comparison each.
/// Files carried things back onto the deck tiles beneath them after a move.
/datum/vehicle_offset/proc/settle()
	var/list/deck = null
	for (var/atom/movable/A in carried)
		if (QDELETED(A) || (A in footprint))
			continue
		var/list/own = carried[A]
		if (!isturf(A.loc))
			drop(A, TRUE)
			continue
		if (A.x * VEHICLE_OFFSET_TILE + A.step_x == own[3] && A.y * VEHICLE_OFFSET_TILE + A.step_y == own[4])
			// Drawn where it was left, but perhaps filed on another tile by its own step since (a walker who was
			// filed ahead on the deck and stepped back onto his old tile without getting anywhere): its own offset
			// is read from the tile it is on now, or the next draw would put it a tile away.
			own[1] = A.step_x - ox
			own[2] = A.step_y - oy
			continue
		if (!deck)
			deck = deck_tiles()
		// A whole-tile move of its own (a crate dragged, an animal's step, a step up on a loft): square on the deck tile it went to.
		if (deck[A.loc] && A.vehicle_offset_moved_square())
			own[1] = 0
			own[2] = 0
			draw_one(A)
			continue
		if (!file_on_deck(A, deck))
			drop(A, TRUE)
			vehicle_offset_refile(A)
			continue
		own[1] = A.step_x - ox
		own[2] = A.step_y - oy
		own[3] = A.x * VEHICLE_OFFSET_TILE + A.step_x
		own[4] = A.y * VEHICLE_OFFSET_TILE + A.step_y

// Someone sat down or stepped a whole tile on the deck, and stands square on
// their tile: they stand square on the deck as it is drawn, at once. Nothing
// is changed for anyone not carried, or no longer on a deck tile.
/// Puts A, if a vehicle offset carries it, square on the deck tile it is on.
/proc/vehicle_offset_square_on_deck(atom/movable/A)
	var/datum/vehicle_offset/O = vehicle_offset_riders[A]
	if (!O || !isturf(A.loc) || (A in O.footprint) || !O.deck_tiles()[A.loc])
		return
	O.seat_square(A)

/// Returns TRUE when this stands square on its tile after a move of its own, not part way through a walk by pixels.
/atom/movable/proc/vehicle_offset_moved_square()
	return !step_x && !step_y

// A player walking by pixels can pass through the middle of a tile; one seated or up on a loft or a vehicle's top moves by whole tiles.
/mob/living/human/vehicle_offset_moved_square()
	if (step_x || step_y || human_subtile_transaction)
		return FALSE
	return !client || !human_subtile_enabled || buckled || loft_floor || vehicle_deck

// The tiles the body is filed on (its drawn offset aside).
/// Returns an assoc list of the turfs under the footprint.
/datum/vehicle_offset/proc/deck_tiles()
	. = list()
	for (var/atom/movable/F in footprint)
		for (var/turf/T in vehicle_offset_tiles(F))
			.[T] = TRUE

// Files A under the body tile beneath its centre as the body is drawn, keeping
// where A is drawn. FALSE when no body tile is under its centre.
/// Moves A onto its deck tile when it stands on one. Returns TRUE when it did.
/datum/vehicle_offset/proc/file_on_deck(atom/movable/A, list/deck)
	if (!isturf(A.loc) || A.bound_x || A.bound_y || A.bound_width != VEHICLE_OFFSET_TILE || A.bound_height != VEHICLE_OFFSET_TILE)
		return FALSE
	var/turf/T = vehicle_offset_turf_under(A, ox, oy)
	if (!T || !deck[T])
		return FALSE
	if (A.loc != T)
		// A direct loc write, as human_subtile_anchor(): no turf events, and
		// the pixel position, collision and covered turfs stay as they were.
		var/px = (A.x - T.x) * VEHICLE_OFFSET_TILE + A.step_x
		var/py = (A.y - T.y) * VEHICLE_OFFSET_TILE + A.step_y
		A.loc = T
		if (free_view_straights)
			free_view_raised_dirty = TRUE
		A.step_x = px
		A.step_y = py
	return TRUE

// The logical tile underneath A's centre on a body drawn at (ox, oy).
// This read-only inverse is also used by placement; never refile its caller.
/// Returns the turf under A once the offset ox, oy is taken off, or null.
/proc/vehicle_offset_turf_under(atom/movable/A, ox, oy)
	if (!isturf(A?.loc))
		return null
	// round() with one argument is floor.
	var/cx = A.x + round((A.step_x - ox + VEHICLE_OFFSET_HALF) / VEHICLE_OFFSET_TILE)
	var/cy = A.y + round((A.step_y - oy + VEHICLE_OFFSET_HALF) / VEHICLE_OFFSET_TILE)
	return locate(cx, cy, A.z)

/// Returns the tile under a barrel's centre, relative to a deck with an optional pixel offset.
/proc/craft_barrel_footing(obj/item/weapon/reagent_containers/glass/barrel/B, ox = 0, oy = 0)
	if (!isturf(B.loc))
		return null
	if (B.bound_x || B.bound_y || B.bound_width != VEHICLE_OFFSET_TILE || B.bound_height != VEHICLE_OFFSET_TILE)
		return B.loc
	return vehicle_offset_turf_under(B, ox, oy)

// A dragged barrel can be centred on deck while BYOND files its lower-left corner over water.
// Test the centre, since the footprint can also overlap barrels that are still ashore.
/// Finds the loose barrels centred on the supplied deck tiles before a turn.
/proc/craft_turn_barrels(list/deck, ox = 0, oy = 0)
	. = list()
	for (var/turf/T in deck)
		for (var/obj/item/weapon/reagent_containers/glass/barrel/B in T) // any storey: the storey is checked below
			if (!QDELETED(B) && craft_barrel_footing(B, ox, oy) == T && !vehicle_ground_leaves(B, T))
				.[B] = T

// One pulse at the current speed: x first, then y. Returns TRUE if anything moved.
/// Advances the vehicle by one pulse of its speed and redraws what it carries.
/datum/vehicle_offset/proc/pulse()
	pulses++
	var/list/walkers = walks_in_step()
	settle()
	if (speed_x || speed_y)
		blocked_dir = 0
	// round() with one argument is floor; the fraction waits for the next pulse.
	var/total_x = speed_x + rest_x
	var/total_y = speed_y + rest_y
	var/whole_x = round(total_x)
	var/whole_y = round(total_y)
	rest_x = total_x - whole_x
	rest_y = total_y - whole_y
	var/serial = snaps
	var/moved_x = whole_x ? advance(whole_x, TRUE) : 0
	var/moved_y = (whole_y && snaps == serial) ? advance(whole_y, FALSE) : 0
	if (blocked_dir & (EAST|WEST))
		speed_x = 0
		rest_x = 0
	if (blocked_dir & (NORTH|SOUTH))
		speed_y = 0
		rest_y = 0
	draw()
	vehicle_offset_rebase_walks(walkers)
	return moved_x || moved_y

// A frame vehicle (cars, trucks, tanks): the tile step is the axis's own
// do_move, which only goes the way the vehicle faces (or backs).
/datum/vehicle_offset/axis/commit(dir)
	var/obj/structure/vehicleparts/axis/A = owner
	if (!istype(A) || QDELETED(A))
		return FALSE
	// Steering at an angle, it faces each way it crosses into (craft/vehicle_free_steer_frame.dm).
	var/faced = A.steer_face(dir)
	if (dir != (A.reverse ? OPPOSITE_DIR(A.dir) : A.dir))
		A.steer_unface(faced)
		return FALSE
	try
		. = A.do_move() ? TRUE : FALSE
	catch (var/exception/E)
		A.steer_unface(faced)
		throw E
	A.steer_unface(faced)

// A one-object vehicle (motorcycle, boat): its own rules for the tile ahead
// (water, crashes, grace walls) when it heads that way, then walls beside.
/datum/vehicle_offset/single/can_cover(dir)
	var/obj/structure/vehicle/V = owner
	if (!istype(V) || QDELETED(V))
		return FALSE
	// Drawn part way across the next column or row, it must not cut a corner there (craft/vehicle_free_steer.dm).
	if (!V.steer_corner_open(src, dir))
		return FALSE
	// Corner sliding: a sideways crossing only grazes (craft/vehicle_free_steer.dm).
	var/graze = V.steer_graze(dir)
	if (!isnull(graze))
		return graze && ..()
	// Steering at an angle, it faces each way it crosses into (craft/vehicle_free_steer.dm).
	var/faced = V.steer_face(dir)
	var/refused = V.driver && V.driver.dir == dir && !V.do_vehicle_check()
	V.steer_unface(faced)
	if (refused)
		return FALSE
	return ..()

// Only single-tile boats opt into eliding unchanged native step assignments.
/datum/vehicle_offset/single/small_boat
	write_changed_steps_only = TRUE

// Its own do_move.
/datum/vehicle_offset/single/commit(dir)
	var/obj/structure/vehicle/V = owner
	if (!istype(V) || QDELETED(V) || !isturf(V.loc))
		return FALSE
	var/turf/was = V.loc
	var/faced = V.steer_face(dir)
	try
		V.do_move(dir)
	catch (var/exception/E)
		V.steer_unface(faced)
		throw E
	V.steer_unface(faced)
	return V.loc != was

// Files A under the tile beneath its own centre again (offsets -16 to 15),
// keeping where it is drawn. For things a vehicle offset stops carrying.
/// Puts A back onto the tile grid after it was carried.
/proc/vehicle_offset_refile(atom/movable/A)
	if (!A || !isturf(A.loc) || A.bound_x || A.bound_y || A.bound_width != VEHICLE_OFFSET_TILE || A.bound_height != VEHICLE_OFFSET_TILE)
		return
	if (ishuman(A))
		var/mob/living/human/H = A
		H.human_subtile_anchor()
		H.human_subtile_offset_owned = !!(H.step_x || H.step_y)
		return
	var/px = A.x * VEHICLE_OFFSET_TILE + A.step_x
	var/py = A.y * VEHICLE_OFFSET_TILE + A.step_y
	var/cx = round((px + VEHICLE_OFFSET_HALF) / VEHICLE_OFFSET_TILE)
	var/cy = round((py + VEHICLE_OFFSET_HALF) / VEHICLE_OFFSET_TILE)
	var/turf/T = locate(cx, cy, A.z)
	if (!T)
		return
	if (A.loc != T)
		A.loc = T
	if (free_view_straights)
		free_view_raised_dirty = TRUE
	A.step_x = px - cx * VEHICLE_OFFSET_TILE
	A.step_y = py - cy * VEHICLE_OFFSET_TILE

// Called on every carried mob after each draw.
/// Hook called after this mover is redrawn by a vehicle offset. Does nothing by default.
/atom/movable/proc/vehicle_offset_drawn()
	return

// A person carried at an offset owns it for free movement, so they can walk
// on the deck by pixels; with free movement off they walk whole tiles.
/mob/living/human/vehicle_offset_drawn()
	if (human_subtile_enabled || human_subtile_default_pending)
		human_subtile_offset_owned = !!(step_x || step_y)

// A step under way checks that nobody else moved the walker since its last
// pulse. The deck carrying them is not somebody else: the step goes on from
// where the deck put them. Only a walk whose snapshot still matched before the
// deck moved is carried on, so a shove from anyone else still stops it.
/// Returns the carried humans who are in the middle of a walking step.
/datum/vehicle_offset/proc/walks_in_step()
	for (var/mob/living/human/H in carried)
		var/datum/human_subtile_transaction/T = H.human_subtile_transaction
		if (T && !T.cancelled && human_subtile_same(T.expected, H.human_subtile_snapshot()))
			LAZYADD(., H)

/// Updates the expected position of walkers so their steps stay valid after the vehicle moved.
/proc/vehicle_offset_rebase_walks(list/walkers)
	for (var/mob/living/human/H in walkers)
		var/datum/human_subtile_transaction/T = H.human_subtile_transaction
		if (T && !T.cancelled)
			T.expected = H.human_subtile_snapshot()

// Where M stands on the deck carrying it at an offset: list(offset, the part
// of the vehicle it is measured from, x, y in pixels from that part), or null
// when no offset carries M. A person who stays at the same place on a moving
// deck has not moved for a wait that needs them to stand still.
/// Returns list(vehicle offset, reference part, x, y) of where M stands on the vehicle carrying it, or null.
/proc/vehicle_offset_deck_place(atom/movable/M, list/was = null)
	if (!M || !isturf(M.loc))
		return null
	for (var/datum/vehicle_offset/O in vehicle_offsets)
		if (!(M in O.carried))
			continue
		var/atom/movable/V = was ? was[2] : O.owner
		if (!was && (!istype(V) || !isturf(V.loc)))
			// A built hull's offset belongs to her craft: measure from a part of her body instead.
			V = null
			for (var/atom/movable/A in O.footprint)
				if (A != M && isturf(A.loc))
					V = A
					break
		if (!istype(V) || QDELETED(V) || !isturf(V.loc) || V.z != M.z)
			return null
		return list(O, V, (M.x - V.x) * VEHICLE_OFFSET_TILE + M.step_x - V.step_x, (M.y - V.y) * VEHICLE_OFFSET_TILE + M.step_y - V.step_y)
	return null

/// TRUE when M still stands where place (from vehicle_offset_deck_place) put it on the same deck.
/proc/vehicle_offset_deck_still(atom/movable/M, list/place)
	if (!place)
		return FALSE
	var/list/now = vehicle_offset_deck_place(M, place)
	return now && now[1] == place[1] && now[3] == place[3] && now[4] == place[4]

#undef VEHICLE_OFFSET_CHUNK
