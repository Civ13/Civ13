// ============================================================
// Balance check (docs/design-checks.md "Balance"): where a design's weight sits
// ------------------------------------------------------------
// Every vehicle designer asks where the centre of mass of a drawn design
// lies and whether it is somewhere the vehicle can live with. The centre of
// mass is the weight-averaged tile of everything drawn, worked out from the
// same weights the designs already use for their totals:
//
//   - a vehicle sheet (car, heavy, plane): each frame with what stands on it,
//     its crew seated, and the axis in the middle;
//   - a ship's draught: each tile of hull and deck by its material, and the
//     load of every piece on every deck;
//   - a submarine sheet: each section and its fitting;
//   - an airship sheet: each tile of deck and its part, against where her
//     gas cells lift.
//
// What it is compared with depends on what holds the vehicle up:
//
//   - land vehicles stand on their four corner wheels or tracks, so the
//     whole rectangle; weight far to one side tips them in hard turns;
//   - ships and submarines float on their hull, so the middle of the hull's
//     own tiles; weight to one side lists her, weight to one end trims her;
//   - planes fly on their wings, so the wing rows;
//   - airships hang from their gas cells, so where the cells lift.
//
// The centre of mass is always reported as a note that names its tile, so
// the designer windows light it up as a marker. Badly placed weight is a
// warning: the design can still be built. Nothing here changes how a built
// vehicle behaves; that comes in later steps of the plan.
// ============================================================

#define BALANCE_CREW_WEIGHT 40       // a seated crewman, as the vehicle sheet counts him
#define BALANCE_LAND_SIDE_WARN 0.15   // land vehicles: share of half the width toward one side
#define BALANCE_LAND_END_WARN 0.75    // land vehicles: share of half the length toward one end
#define BALANCE_PLANE_SIDE_WARN 0.25  // planes: share of half the span toward one wing
#define BALANCE_PLANE_PITCH_WARN 1    // planes: rows ahead of or behind the wings
#define BALANCE_SHIP_MIN_TILES 4      // smaller hulls are too small to list
#define BALANCE_SHIP_LIST_WARN 0.15   // ships and submarines: share of half the beam
#define BALANCE_SHIP_TRIM_WARN 0.25   // ships and submarines: share of half the length
#define BALANCE_AIR_OFFSET_WARN 0.5    // airships: tiles between weight and lift

// A running weighted average of tile positions.
/datum/design_balance
	var/total = 0
	var/sum_x = 0
	var/sum_y = 0

/// Adds weight w at position x, y (fractions allowed).
/datum/design_balance/proc/add_at(x, y, w)
	if (!isnum(x) || !isnum(y) || !isnum(w) || w <= 0)
		return
	sum_x += x * w
	sum_y += y * w
	total += w

/// Adds weight w at the tile named by key ("x,y" or "col,row").
/datum/design_balance/proc/add(key, w)
	var/list/xy = design_balance_key(key)
	if (xy)
		add_at(xy[1], xy[2], w)

/// Returns the weighted x of everything added, or 0 when nothing weighs.
/datum/design_balance/proc/cx()
	return total ? sum_x / total : 0

/// Returns the weighted y of everything added, or 0 when nothing weighs.
/datum/design_balance/proc/cy()
	return total ? sum_y / total : 0

/// Returns the key of the tile the centre falls on.
/datum/design_balance/proc/tile_key()
	return "[round(cx(), 1)],[round(cy(), 1)]"

/// Returns list(x, y) for a grid key, or null when it is not one.
/proc/design_balance_key(key)
	if (!istext(key))
		return null
	var/list/xy = splittext(key, ",")
	if (xy.len != 2)
		return null
	var/x = text2num(xy[1])
	var/y = text2num(xy[2])
	if (!isnum(x) || !isnum(y))
		return null
	return list(x, y)

/// Returns list(min x, min y, max x, max y) of the given grid keys, or null.
/proc/design_balance_extent(list/keys)
	var/list/B = null
	for (var/key in keys)
		var/list/xy = design_balance_key(key)
		if (!xy)
			continue
		if (!B)
			B = list(xy[1], xy[2], xy[1], xy[2])
		else
			B[1] = min(B[1], xy[1])
			B[2] = min(B[2], xy[2])
			B[3] = max(B[3], xy[1])
			B[4] = max(B[4], xy[2])
	return B

/// Returns how far off is from centre as a share of half of span tiles (0 = on it, 1 = at the edge).
/proc/design_balance_share(off, span)
	if (!isnum(span) || span <= 1)
		return 0
	return abs(off) / (span / 2)

/// Returns a share as a whole percentage.
/proc/design_balance_percent(share)
	return round(share * 100, 1)

// ---- Vehicle sheets ----

/// Returns where the weight of the drawn vehicle sits: col across, row along (row 1 is the front).
/datum/vehicle_draught/proc/balance()
	var/datum/design_balance/B = new
	var/list/A = vehicle_draught_axes[axis]
	if (A)
		B.add_at((width + 1) / 2, (length + 1) / 2, 5 + vehicle_draught_path_weight(A["path"]))
	for (var/key in cells)
		var/list/C = cells[key]
		if (!C[1])
			continue
		var/list/F = vehicle_draught_frames[C[1]]
		var/w = 10 + (F ? vehicle_draught_path_weight(F["path"]) : 0)
		if (C[3])
			w += part_weight(C[3])
			var/list/P = vehicle_draught_parts[C[3]]
			if (P && P["crew"])
				w += P["crew"] * BALANCE_CREW_WEIGHT
		B.add(key, w)
	return B

/// Returns the mean row of the plane's wing sections, or null when it has none.
/datum/vehicle_draught/proc/wing_row()
	var/sum = 0
	var/n = 0
	for (var/row = 1, row <= length, row++)
		for (var/col = 1, col <= width, col++)
			if (wing_cell(col, row))
				sum += row
				n++
	return n ? sum / n : null

/datum/design_check/vehicle_sheet/balance
	order = 90

/datum/design_check/vehicle_sheet/balance/sheet_check(datum/vehicle_draught/D, datum/design_report/R)
	var/datum/design_balance/B = D.balance()
	if (!B.total)
		return
	var/list/at = list(B.tile_key())
	var/side_off = B.cx() - (D.width + 1) / 2
	var/side = design_balance_share(side_off, D.width)
	var/side_word = side_off > 0 ? "right" : "left"
	R.note("Its centre of mass is on the marked tile, [design_balance_percent(side)]% of the way out toward its [side_word] side. Heavy parts (engine, full tanks, turret, crew) move it.", at)
	if (D.plane())
		if (side > BALANCE_PLANE_SIDE_WARN)
			R.warning("It is heavier on its [side_word] wing ([design_balance_percent(side)]% of the way out). It rolls toward that wing in the air. Move heavy parts or stores toward the middle, or hang stores on both wings alike.", at)
		var/wings = D.wing_row()
		if (isnum(wings))
			var/pitch = B.cy() - wings
			if (abs(pitch) > BALANCE_PLANE_PITCH_WARN)
				R.warning("Its weight sits [round(abs(pitch), 0.1)] rows [pitch < 0 ? "ahead of" : "behind"] its wings, so it is [pitch < 0 ? "nose" : "tail"]-heavy and needs a longer take-off roll. Move the engine, tanks or seats toward the wing rows.", at)
		return
	if (D.width >= 2 && side > BALANCE_LAND_SIDE_WARN)
		R.warning("It is heavy on its [side_word] side ([design_balance_percent(side)]% of the way out). It can tip over in hard turns at speed. Move the engine, tanks or turret toward the middle, or put weight on the other side.", at)
	var/end_off = B.cy() - (D.length + 1) / 2
	var/end = design_balance_share(end_off, D.length)
	if (D.length >= 2 && end > BALANCE_LAND_END_WARN)
		R.warning("Most of its weight is over its [end_off < 0 ? "front" : "rear"] wheels ([design_balance_percent(end)]% of the way out). It can pitch over on steep slopes and hard stops. Move heavy parts toward the middle.", at)

// ---- Ships ----

/// Returns where the weight of the drawn ship sits: x across (higher is starboard), y along (higher is toward the bow).
/datum/ship_draught/proc/balance()
	var/datum/design_balance/B = new
	var/list/pieces = ship_draught_pieces()
	for (var/key in cells)
		var/list/C = cells[key]
		var/w = hull_material_weight(C[1] == "s" ? "steel" : "wood")
		if (C[2])
			w += ship_draught_piece_load(pieces[C[2]])
		B.add(key, w)
	for (var/level in decks)
		var/list/L = decks[level]
		var/deck_weight = hull_material_weight(text2num(level) < 0 ? "steel" : "wood")
		for (var/key in L)
			var/list/E = L[key]
			var/w = deck_weight
			if (E[1])
				w += ship_draught_piece_load(pieces[E[1]])
			B.add(key, w)
	return B

/// Returns the middle of her hull's own tiles, where she floats from.
/datum/ship_draught/proc/buoyancy()
	var/datum/design_balance/B = new
	for (var/key in cells)
		B.add(key, 1)
	return B

/datum/design_check/ship/balance
	order = 90

/datum/design_check/ship/balance/ship_check(datum/ship_draught/D, datum/design_report/R)
	if (D.cells.len < BALANCE_SHIP_MIN_TILES)
		return
	var/list/E = D.extent()
	if (!E)
		return
	var/datum/design_balance/W = D.balance()
	var/datum/design_balance/F = D.buoyancy()
	if (!W.total || !F.total)
		return
	var/list/at = list(W.tile_key())
	var/list_off = W.cx() - F.cx()
	var/list_share = design_balance_share(list_off, E[3] - E[1] + 1)
	var/trim_off = W.cy() - F.cy()
	var/trim_share = design_balance_share(trim_off, E[4] - E[2] + 1)
	R.note("Her centre of mass is on the marked tile. Weight off her middle makes her list to one side or sit down at one end.", at)
	if (list_share > BALANCE_SHIP_LIST_WARN)
		R.warning("She lists to [list_off > 0 ? "starboard" : "port"]: her weight sits [design_balance_percent(list_share)]% of the way out to that side. Move heavy pieces (engines, tanks, guns) toward her middle or match them on the other side.", at)
	if (trim_share > BALANCE_SHIP_TRIM_WARN)
		R.warning("She sits [trim_off > 0 ? "down by the bow" : "down by the stern"]: her weight sits [design_balance_percent(trim_share)]% of the way toward that end. Move heavy pieces toward her middle.", at)

// ---- Submarines ----

/// Returns where the weight of the drawn submarine sits: col across (col 1 is starboard), row along (row 1 is the bow).
/datum/sub_draught/proc/balance()
	var/datum/design_balance/B = new
	for (var/key in cells)
		var/list/C = cells[key]
		var/w = 10
		var/list/P = C[2] ? sub_draught_fittings[C[2]] : null
		if (P)
			w += vehicle_draught_path_weight(P["path"])
		B.add(key, w)
	return B

/datum/design_check/sub/balance
	order = 90

/datum/design_check/sub/balance/sub_check(datum/sub_draught/D, datum/design_report/R)
	if (!D.cells.len)
		return
	var/datum/design_balance/W = D.balance()
	if (!W.total)
		return
	var/list/at = list(W.tile_key())
	var/list_off = W.cx() - (SUB_DRAUGHT_BEAM + 1) / 2
	var/list_share = design_balance_share(list_off, SUB_DRAUGHT_BEAM)
	var/trim_off = W.cy() - (D.length + 1) / 2
	var/trim_share = design_balance_share(trim_off, D.length)
	R.note("Her centre of mass is on the marked section. Fittings off her middle make her roll or dive at one end.", at)
	if (list_share > BALANCE_SHIP_LIST_WARN)
		R.warning("She lists to [list_off > 0 ? "port" : "starboard"]: her fittings sit [design_balance_percent(list_share)]% of the way out to that side. Spread heavy fittings (torpedo tubes, batteries) across both sides.", at)
	if (trim_share > BALANCE_SHIP_TRIM_WARN)
		R.warning("She is heavy [trim_off < 0 ? "at the bow" : "at the stern"]: her fittings sit [design_balance_percent(trim_share)]% of the way toward that end. Move heavy fittings toward her middle.", at)

// ---- Airships ----

/// Returns where the weight of the drawn airship sits: col across (col 1 is port), row along (row 1 is the bow).
/datum/air_draught/proc/balance()
	var/datum/design_balance/B = new
	var/list/decks = air_draught_decks()
	for (var/key in cells)
		var/list/C = cells[key]
		var/w = 0
		var/list/K = C[1] ? decks[C[1]] : null
		if (K)
			var/obj/covers/airship_deck/P = K["path"]
			w += initial(P.air_weight)
		if (C[3])
			w += part_air_load(C[3])
		B.add(key, w)
	return B

/// Returns where the drawn airship's gas cells lift her from.
/datum/air_draught/proc/lift_centre()
	var/datum/design_balance/B = new
	var/list/gas = air_draught_cells()
	for (var/key in cells)
		var/list/C = cells[key]
		var/list/G = C[2] ? gas[C[2]] : null
		if (G)
			var/obj/structure/airship_gas_cell/P = G["path"]
			B.add(key, initial(P.max_lift))
	return B

/datum/design_check/air_sheet/balance
	order = 90

/datum/design_check/air_sheet/balance/sheet_check(datum/air_draught/D, datum/design_report/R)
	var/datum/design_balance/W = D.balance()
	var/datum/design_balance/L = D.lift_centre()
	if (!W.total || !L.total)
		return
	var/list/at = list(W.tile_key())
	R.note("Her centre of mass is on the marked tile. She flies level when it hangs under the middle of her gas cells.", at)
	var/across = W.cx() - L.cx()
	var/along = W.cy() - L.cy()
	if (abs(along) > BALANCE_AIR_OFFSET_WARN)
		R.warning("She hangs [along < 0 ? "bow" : "stern"]-down: her weight sits [round(abs(along), 0.1)] rows [along < 0 ? "ahead of" : "behind"] the middle of her gas cells. Move heavy parts or gas cells so they line up.", at)
	if (abs(across) > BALANCE_AIR_OFFSET_WARN)
		R.warning("She hangs over to [across > 0 ? "starboard" : "port"]: her weight sits [round(abs(across), 0.1)] tiles off the middle of her gas cells. Move heavy parts or gas cells so they line up.", at)

#undef BALANCE_CREW_WEIGHT
#undef BALANCE_LAND_SIDE_WARN
#undef BALANCE_LAND_END_WARN
#undef BALANCE_PLANE_SIDE_WARN
#undef BALANCE_PLANE_PITCH_WARN
#undef BALANCE_SHIP_MIN_TILES
#undef BALANCE_SHIP_LIST_WARN
#undef BALANCE_SHIP_TRIM_WARN
#undef BALANCE_AIR_OFFSET_WARN
