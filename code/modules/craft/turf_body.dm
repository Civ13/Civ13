// ============================================================
// Turf bodies (docs/craft-core.md): a hull made of the map itself
// ------------------------------------------------------------
// Some crafts are not floors laid over water but walls and floors that are
// turfs: a spacecraft is habitat modules. A turf body is the set of tiles
// such a hull stands on, kept as offsets from a pivot. A move takes the kind
// of every tile and everything standing on it to the matching tile of the
// new place, on this level or another, and leaves open_turf behind.
//
// The body keeps no template. The hull is whatever its tiles are when it
// moves, so what the crew build aboard goes with it. It does not turn: a
// wall has no facing to carry, and what is aboard keeps its own.
//
// Every level a turf body moves between shares one area, so areas are left
// alone.
//
// A body can have decks: an offset may carry a third number, the deck it is
// on counted from the main deck (1 above, -1 below). Deck d of a body on
// level z lies on the level d links above or below z (multiz_level_above,
// multiz_level_below; on an orbit world the plane registry). Every deck moves
// in the same step, and a place without a level for each deck refuses her.
// ============================================================

/datum/craft_body/turfs
	var/hull_name = "hull"
	var/z = 0
	var/px = 0                    // The pivot.
	var/py = 0
	var/list/offsets = list()     // list(dx, dy) or list(dx, dy, deck) from the pivot, one per tile.
	var/tmp/list/offset_index = list() // "dx,dy,deck" -> TRUE, for contains().
	var/tmp/list/deck_levels = list() // "deck" -> the level that deck lies on now.
	var/tmp/moving = FALSE
	var/open_turf = null          // What she stands in and leaves behind her.

/datum/craft_body/turfs/craft_name()
	return hull_name

/datum/craft_body/turfs/placed()
	return z > 0 && offsets.len > 0

/// Sets the hull's cell offsets and rebuilds the offset index and deck levels.
/datum/craft_body/turfs/proc/set_offsets(list/new_offsets)
	offsets = new_offsets
	offset_index = list()
	for (var/list/O in offsets)
		offset_index["[O[1]],[O[2]],[craft_offset_deck(O)]"] = TRUE
	deck_levels = (z && stack_levels(z)) || list()

// The deck an offset is on: 0 for the main deck.
/// Returns the deck number of an offset entry, or 0 when it has none.
/proc/craft_offset_deck(list/O)
	return O.len >= 3 ? O[3] : 0

// Every deck she has.
/// Returns the distinct deck numbers used by the hull's offsets.
/datum/craft_body/turfs/proc/decks()
	. = list()
	for (var/list/O in offsets)
		var/d = craft_offset_deck(O)
		if (!(d in .))
			. += d

/// Returns how many decks the hull has, at least 1.
/datum/craft_body/turfs/proc/deck_count()
	return max(1, length(decks()))

// The level deck lies on when her main deck is on level, or 0 when there is
// no level there.
/// Returns the z level that lies deck decks above or below level, or null when there is none.
/datum/craft_body/turfs/proc/stack_level(level, deck)
	while (deck > 0 && level)
		level = multiz_level_above(level)
		deck--
	while (deck < 0 && level)
		level = multiz_level_below(level)
		deck++
	return level

// "deck" = level for every deck with her main deck on level, or null with
// last_refusal set when a deck has no level to lie on.
/// Returns the z levels of every deck of the hull when sitting at level, keyed by deck number.
/datum/craft_body/turfs/proc/stack_levels(level)
	. = list("0" = level)
	for (var/d in decks())
		var/at = stack_level(level, d)
		if (!at)
			last_refusal = "there is no level [d > 0 ? "above" : "below"] for her [d > 0 ? "upper" : "lower"] deck"
			return null
		.["[d]"] = at

// The turf of an offset where she lies now, or null.
/// Returns the turf under offset entry O at the hull's current position, or null.
/datum/craft_body/turfs/proc/offset_turf(list/O)
	var/level = deck_levels["[craft_offset_deck(O)]"]
	return level ? locate(px + O[1], py + O[2], level) : null

/datum/craft_body/turfs/cells()
	. = list()
	if (!placed())
		return
	for (var/list/O in offsets)
		var/turf/T = offset_turf(O)
		if (T)
			. += T

/datum/craft_body/turfs/tile_count()
	return offsets.len

/datum/craft_body/turfs/contains(turf/T)
	if (!T || !placed())
		return FALSE
	for (var/d in deck_levels)
		if (deck_levels[d] == T.z && offset_index["[T.x - px],[T.y - py],[d]"])
			return TRUE
	return FALSE

// The box around the hull: list(min dx, min dy, max dx, max dy).
/// Returns the bounding box of the hull's offsets as min x, min y, max x, max y.
/datum/craft_body/turfs/proc/box()
	. = list(0, 0, 0, 0)
	var/first = TRUE
	for (var/list/O in offsets)
		if (first)
			. = list(O[1], O[2], O[1], O[2])
			first = FALSE
			continue
		.[1] = min(.[1], O[1])
		.[2] = min(.[2], O[2])
		.[3] = max(.[3], O[1])
		.[4] = max(.[4], O[2])

/datum/craft_body/turfs/origin()
	if (!placed())
		return null
	var/list/B = box()
	return locate(px + B[1], py + B[2], z)

/datum/craft_body/turfs/length_tiles()
	var/list/B = box()
	return B[4] - B[2] + 1

/datum/craft_body/turfs/beam_tiles()
	var/list/B = box()
	return B[3] - B[1] + 1

// Why the hull cannot move at all now, or null. Subtypes add their reasons.
/// Returns the reason the hull cannot move now, or null when it is ready.
/datum/craft_body/turfs/proc/ready_refusal()
	if (!placed())
		return "she has no hull"
	if (length(deck_levels) < length(decks()))
		return "her decks no longer lie over one another"
	return null

// Why a tile the hull does not already cover cannot take it, or null.
/// Returns the reason turf D blocks the hull, or null when the tile is clear.
/datum/craft_body/turfs/proc/tile_refusal(turf/D)
	return blocker(D)

// What stands in a tile that is not open space, as a reason, or null.
/// Returns the reason something at D blocks the hull, or null when nothing does.
/datum/craft_body/turfs/proc/blocker(turf/D)
	if (open_turf && D.type != open_turf)
		return "[D.name] in the way at [D.x],[D.y]"
	for (var/atom/movable/M in D)
		if (M.loc != D || istype(M, /atom/movable/lighting_overlay) || istype(M, /atom/movable/lighting_fullbright) || isobserver(M))
			continue
		if (istype(M, /obj/structure/strait_boom) && !M.density) // a lowered or broken boom (naval/strait_boom.dm)
			continue
		if (sea_wildlife_in_water(M, D))
			continue
		if (M.density || isliving(M) || istype(M, /obj/structure))
			return "[M.name] in the way at [D.x],[D.y]"
	return null

// Plans a move that puts the box corner at (x, y) on a level, her other
// decks on the levels linked to it. Returns list(new px, new py, destination
// turfs in offset order, deck levels), or null with last_refusal set. Writes
// nothing.
/// Plans moving the hull to x, y, level and returns the plan, or null with last_refusal set.
/datum/craft_body/turfs/proc/plan(x, y, level)
	var/why = ready_refusal()
	if (why)
		last_refusal = why
		return null
	var/list/B = box()
	var/nx = x - B[1]
	var/ny = y - B[2]
	var/list/levels = stack_levels(level)
	if (!levels)
		return null
	var/list/dest = list()
	for (var/list/O in offsets)
		var/turf/D = locate(nx + O[1], ny + O[2], levels["[craft_offset_deck(O)]"])
		if (!D)
			last_refusal = "the edge of the world"
			return null
		if (!contains(D))
			why = tile_refusal(D)
			if (why)
				last_refusal = why
				return null
		dest += D
	return list(nx, ny, dest, levels)

/datum/craft_body/turfs/can_move_to(x, y, heading)
	return !isnull(plan(x, y, z))

/datum/craft_body/turfs/move_to(x, y, heading)
	return shift(x, y, z)

/datum/craft_body/turfs/turn_to(heading)
	last_refusal = "she keeps the attitude she was built in"
	return FALSE

// Moves the hull so its box corner lies at (x, y) on a level.
/// Moves the hull to x, y, level. Returns TRUE on success and sets last_refusal otherwise.
/datum/craft_body/turfs/proc/shift(x, y, level)
	if (moving)
		last_refusal = "already moving"
		return FALSE
	// Never rewrite a level while the world save is capturing it.
	if (persistence_save_in_progress)
		last_refusal = "the world is being saved"
		return FALSE
	var/started = world.timeofday
	var/list/P = plan(x, y, level)
	if (!P)
		return FALSE
	var/list/old = list()
	for (var/list/O in offsets)
		old += offset_turf(O)
	var/list/dest = P[3]
	var/turf/old_origin = origin()
	moving = TRUE
	var/list/carry = null
	// A step of one tile on her own level is shown as a glide (glide.dm).
	var/gliding = (glide_time > 0 && level == z && abs(P[1] - px) + abs(P[2] - py) == 1) ? glide_time : 0
	var/step_x = P[1] - px
	var/step_y = P[2] - py
	try
		// What every tile is and what stands on it, before anything changes.
		var/list/kinds = list()
		var/list/facings = list()
		var/list/cargo = list()
		var/list/everything = list()
		for (var/turf/S in old)
			kinds += S.type
			facings += S.dir
			var/list/riders = list()
			for (var/atom/movable/M in S)
				if (M.loc != S || QDELETED(M) || !M.craft_cargo())
					continue
				riders += M
			cargo += list(riders)
			everything += riders
		// The hull is there before anyone steps onto it.
		for (var/i = 1, i <= dest.len, i++)
			var/turf/D = dest[i]
			D.ChangeTurf(kinds[i], FALSE, FALSE)
			if (D.dir != facings[i])
				D.set_dir(facings[i])
		// Wiring aboard keeps its links while she carries it (rigid_move.dm).
		carry = craft_rigid_begin(everything)
		for (var/i = 1, i <= old.len, i++)
			var/turf/S = old[i]
			var/turf/D = dest[i]
			if (S == D)
				continue
			for (var/atom/movable/M in cargo[i])
				if (!QDELETED(M) && M.loc == S)
					craft_step_move(M, D, step_x, step_y, gliding)
		craft_rigid_settle(carry)
		carry = null
		glide_keep(gliding ? everything : null)
		// Her tiles are drawn where they were and slid into place with her.
		if (gliding)
			for (var/turf/D in dest)
				glide_slide(D, step_x, step_y, gliding)
		// Open space closes where she was.
		if (open_turf)
			for (var/turf/S in old)
				if (!(S in dest))
					S.ChangeTurf(open_turf, FALSE, FALSE)
		px = P[1]
		py = P[2]
		z = level
		deck_levels = P[4]
	catch (var/exception/e)
		moving = FALSE
		craft_rigid_settle(carry)
		throw e
	moving = FALSE
	last_move_ms = (world.timeofday - started) * 100
	if (craft)
		craft.on_hop(old_origin)
	return TRUE
