// Fast lookups for sight in the rock (docs/rock-storeys.md, "Benchmark").
//
// Every rock storey of a tile is one turf, so the tile's contents hold the
// floors and faces of every storey dug under it. Sight in the rock asked
// loft_at and rock_face_at (a walk over those contents) on every tile of the
// view and every step of every line of light, and looked for lights with
// range(), which walks every storey's floors and faces too. These keep:
//
// - on each turf, a bit per rock storey for "dug" (a loft piece of that
//   storey) and one for "face" (a rock face of it): rock_dug and rock_face_here
//   answer without touching contents;
// - per map cell, an epoch that goes up when the rock there is dug or falls
//   in, so only people near a dig work their sight out again;
// - per map cell, the light sources whose holder stands there, so the lights
//   near someone are found without range().
//
// Bits: storey -3 is bit 0 of the low word, -26 bit 0 of the high word (BYOND
// numbers hold 24 bits). Turf vars here are var/tmp: they are rebuilt from the
// floors and faces as those load (loft_register, rock face after_load).

#define ROCK_INDEX_CELL 16
#define ROCK_INDEX_WORD 23

/turf/var/tmp/rock_dug_lo = 0
/turf/var/tmp/rock_dug_hi = 0
/turf/var/tmp/rock_face_lo = 0
/turf/var/tmp/rock_face_hi = 0

/// Returns the bit index (0 up) of rock storey storey, or -1 for a storey that is not rock.
/proc/rock_index_bit(storey)
	if (!rock_storey(storey))
		return -1
	return -storey + ROCK_STOREY_TOP

/// Marks (on) or clears the dug bit of storey on T.
/proc/rock_index_dug(turf/T, storey, on)
	var/bit = rock_index_bit(storey)
	if (!T || bit < 0)
		return
	if (bit <= ROCK_INDEX_WORD)
		T.rock_dug_lo = on ? (T.rock_dug_lo | (1 << bit)) : (T.rock_dug_lo & ~(1 << bit))
	else
		bit -= ROCK_INDEX_WORD + 1
		T.rock_dug_hi = on ? (T.rock_dug_hi | (1 << bit)) : (T.rock_dug_hi & ~(1 << bit))

/// Marks (on) or clears the face bit of storey on T.
/proc/rock_index_face(turf/T, storey, on)
	var/bit = rock_index_bit(storey)
	if (!T || bit < 0)
		return
	if (bit <= ROCK_INDEX_WORD)
		T.rock_face_lo = on ? (T.rock_face_lo | (1 << bit)) : (T.rock_face_lo & ~(1 << bit))
	else
		bit -= ROCK_INDEX_WORD + 1
		T.rock_face_hi = on ? (T.rock_face_hi | (1 << bit)) : (T.rock_face_hi & ~(1 << bit))

/// Returns TRUE when rock storey storey of T is dug (a floor of that storey lies there).
/proc/rock_dug(turf/T, storey)
	var/bit = rock_index_bit(storey)
	if (!T || bit < 0)
		return FALSE
	if (bit <= ROCK_INDEX_WORD)
		return (T.rock_dug_lo & (1 << bit)) != 0
	return (T.rock_dug_hi & (1 << (bit - ROCK_INDEX_WORD - 1))) != 0

/// Returns TRUE when rock storey storey of T holds a rock face.
/proc/rock_face_here(turf/T, storey)
	var/bit = rock_index_bit(storey)
	if (!T || bit < 0)
		return FALSE
	if (bit <= ROCK_INDEX_WORD)
		return (T.rock_face_lo & (1 << bit)) != 0
	return (T.rock_face_hi & (1 << (bit - ROCK_INDEX_WORD - 1))) != 0

/// Returns TRUE when the bit of bit (rock_index_bit) lies in the high word.
/proc/rock_index_hi(bit)
	return bit > ROCK_INDEX_WORD

/// Returns the mask of bit (rock_index_bit) within its word. Loops over many tiles test
/// (hi ? T.rock_dug_hi : T.rock_dug_lo) & mask themselves, with no proc call per tile.
/proc/rock_index_mask(bit)
	if (bit < 0)
		return 0
	return 1 << (bit > ROCK_INDEX_WORD ? bit - ROCK_INDEX_WORD - 1 : bit)

//////// Sight epochs per cell ////////

// Cell key = how many times the rock there changed. Null until the first dig.
var/global/list/rock_sight_epochs = null

/// Returns the index key of the cell holding x, y on z.
/proc/rock_index_cell_key(z, x, y)
	return "[z]:[round((x - 1) / ROCK_INDEX_CELL)]:[round((y - 1) / ROCK_INDEX_CELL)]"

/// Notes that the rock on T changed, so people near it work their sight out again.
/proc/rock_sight_bump(turf/T)
	if (!T)
		return
	if (!rock_sight_epochs)
		rock_sight_epochs = list()
	var/key = rock_index_cell_key(T.z, T.x, T.y)
	rock_sight_epochs[key] = (rock_sight_epochs[key] || 0) + 1

/// Returns a line naming the epochs of the cells over the box on z, to tell when the rock there changed.
/proc/rock_sight_epochs_text(z, minx, maxx, miny, maxy)
	. = ""
	if (!rock_sight_epochs)
		return
	for (var/cx in round((minx - 1) / ROCK_INDEX_CELL) to round((maxx - 1) / ROCK_INDEX_CELL))
		for (var/cy in round((miny - 1) / ROCK_INDEX_CELL) to round((maxy - 1) / ROCK_INDEX_CELL))
			var/e = rock_sight_epochs["[z]:[cx]:[cy]"]
			if (e)
				. += "[cx]:[cy]=[e];"

//////// Lights per cell ////////

// Cell key = the light sources whose holder was there when last filed. Null until the first light.
var/global/list/rock_light_cells = null

/datum/light_source/var/tmp/rock_light_cell = null

/// Files this light under the cell its holder stands in (or takes it off, gone or not on the map).
/datum/light_source/proc/rock_light_file()
	var/turf/T = (!destroyed && top_atom) ? get_turf(top_atom) : null
	var/key = T ? rock_index_cell_key(T.z, T.x, T.y) : null
	if (key == rock_light_cell)
		return
	if (rock_light_cell && rock_light_cells)
		var/list/old = rock_light_cells[rock_light_cell]
		if (old)
			old -= src
			if (!old.len)
				rock_light_cells -= rock_light_cell
	rock_light_cell = key
	if (!key)
		return
	if (!rock_light_cells)
		rock_light_cells = list()
	var/list/cell = rock_light_cells[key]
	if (!cell)
		cell = list()
		rock_light_cells[key] = cell
	cell += src

#undef ROCK_INDEX_WORD
#undef ROCK_INDEX_CELL
