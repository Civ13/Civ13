// ============================================================
// Fuel tanks and bolted gear on a ship's draught (docs/ship-draught.md,
// "Fuel tanks and fitted gear")
// ------------------------------------------------------------
// A ship's draught (ship_draught.dm) can carry everything a hull is fitted
// with by hand: fuel tanks for her engines, her capstan, strongbox and
// searchlight, and a warship's turret, shell rack, belt armour, depth charge
// rack, hydrophone, sweeps and degaussing coil.
//
// - A fuel tank drawn beside an engine (any of the eight tiles round it) is
//   that engine's tank: tank_pairs() says which goes with which, and the
//   slipway couples them as she is launched, the same as a hand who clicks
//   the engine with the tank. The sheet's fuel figures (ship_figures.dm) are
//   for the tanks drawn.
// - A "bolted" piece is bolted to her deck as it is built.
// ============================================================

/// Returns the x and y of the sheet cell key as a list.
/proc/ship_draught_key_xy(key)
	var/list/xy = splittext(key, ",")
	return list(text2num(xy[1]), text2num(xy[2]))

/// Returns the piece row of the fuel tank drawn on main deck cell key, or null.
/datum/ship_draught/proc/tank_row(key)
	var/list/C = cells[key]
	if (!C || !C[2])
		return null
	var/list/P = ship_draught_pieces()[C[2]]
	return (P && P["tank"]) ? P : null

/// Returns the units a fuel tank piece row P holds.
/proc/ship_draught_tank_units(list/P)
	if (!P || !P["tank"])
		return 0
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K = P["path"]
	return initial(K.volume)

// Which tank each engine that burns fuel is coupled to: engine cell key =
// tank cell key. Engines are taken from her stern row forward and west to
// east, and each takes the biggest tank beside it that no engine before it
// took, so the sheet and the slipway always pair them the same way.
/// Returns an assoc list of engine cell key to the cell key of the fuel tank drawn beside it.
/datum/ship_draught/proc/tank_pairs()
	. = list()
	var/list/engines = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (!C[2])
			continue
		var/list/P = ship_draught_pieces()[C[2]]
		if (P && P["drive"] == "engine" && P["cc"])
			engines += key
	var/list/taken = list()
	while (engines.len)
		var/first = null
		var/first_rank = 0
		for (var/key in engines)
			var/list/xy = ship_draught_key_xy(key)
			var/rank = xy[2] * 1000 + xy[1]
			if (isnull(first) || rank < first_rank)
				first = key
				first_rank = rank
		engines -= first
		var/list/at = ship_draught_key_xy(first)
		var/best = null
		var/best_units = 0
		for (var/dy = -1, dy <= 1, dy++)
			for (var/dx = -1, dx <= 1, dx++)
				if (!dx && !dy)
					continue
				var/next = "[at[1] + dx],[at[2] + dy]"
				if (taken[next])
					continue
				var/units = ship_draught_tank_units(tank_row(next))
				if (units > best_units)
					best = next
					best_units = units
		if (best)
			taken[best] = TRUE
			.[first] = best

/// Returns the cell keys of the fuel-burning engines with no fuel tank drawn beside them.
/datum/ship_draught/proc/untanked_engines()
	. = list()
	var/list/pairs = tank_pairs()
	for (var/key in cells)
		var/list/C = cells[key]
		if (!C[2] || pairs[key])
			continue
		var/list/P = ship_draught_pieces()[C[2]]
		if (P && P["drive"] == "engine" && P["cc"])
			. += key

/// Returns the cell keys of the fuel tanks drawn that no engine is coupled to.
/datum/ship_draught/proc/spare_tanks()
	. = list()
	var/list/pairs = tank_pairs()
	var/list/coupled = list()
	for (var/key in pairs)
		coupled[pairs[key]] = TRUE
	for (var/key in cells)
		if (tank_row(key) && !coupled[key])
			. += key

// The least fuel any coupled engine's tank holds, or 0 when no engine has a
// tank drawn beside it.
/// Returns the units in the smallest fuel tank coupled to one of her engines, or 0.
/datum/ship_draught/proc/coupled_tank_units()
	. = 0
	var/list/pairs = tank_pairs()
	for (var/key in pairs)
		var/units = ship_draught_tank_units(tank_row(pairs[key]))
		if (!. || units < .)
			. = units

// ---- On the slipway ----

// What the slipway does to a piece it has just built, on any deck: an engine
// is sized, and bolted gear is bolted down.
/// Finishes the piece M just built from piece row F: sizes an engine and bolts down bolted gear.
/proc/draught_fit_piece(atom/movable/M, list/F)
	if (!M || !F)
		return
	if (F["cc"] && istype(M, /obj/structure/engine/internal))
		draught_size_engine(M, F["cc"])
	if (F["drive"] == "engine" && istype(M, /obj/structure/engine))
		M.anchored = TRUE
	if (F["bolted"])
		M.anchored = TRUE

// Couples each engine to the tank drawn beside it, as a hand does who clicks
// the engine with the tank (internal_combustion.dm). An engine that already
// has a tank, and a tank someone carried off, are left alone.
/// Couples the fuel tanks of draught D on this slipway's berth to their engines. Returns how many were coupled.
/obj/structure/slipway/proc/couple_draught_tanks(datum/ship_draught/D)
	. = 0
	if (!D)
		return
	var/list/pairs = D.tank_pairs()
	for (var/key in pairs)
		var/list/at = ship_draught_key_xy(key)
		var/list/tank_at = ship_draught_key_xy(pairs[key])
		var/turf/engine_turf = draught_turf(D, at[1], at[2])
		var/turf/tank_turf = draught_turf(D, tank_at[1], tank_at[2])
		if (!engine_turf || !tank_turf)
			continue
		var/obj/structure/engine/internal/E = locate() in engine_turf // any storey: her engine may sit in the hold
		if (!E || E.fueltank)
			continue
		for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K in tank_turf) // any storey: her tank may sit in the hold
			if (K.anchored)
				continue
			SET_LAZY_ON(E, fueltank, K)
			K.anchored = TRUE
			.++
			break

// ---- Checks ----

// An engine with no tank drawn beside it is built bare, and a tank beside no
// engine feeds nothing.
/datum/design_check/ship/fuel_tanks
	order = 52

/datum/design_check/ship/fuel_tanks/ship_check(datum/ship_draught/D, datum/design_report/R)
	var/list/bare = D.untanked_engines()
	var/list/pairs = D.tank_pairs()
	if (pairs.len)
		var/list/tanks = list()
		for (var/key in pairs)
			tanks += pairs[key]
		var/list/first = D.cells[tanks[1]]
		R.note("[pairs.len == 1 ? "Her fuel tank is" : "[pairs.len] fuel tanks are"] coupled to the engine beside [pairs.len == 1 ? "it" : "each"] as she is launched: fill [pairs.len == 1 ? "it" : "them"] before you start her.", tanks, first[2])
	if (bare.len && (pairs.len || D.spare_tanks().len))
		var/list/first = D.cells[bare[1]]
		R.warning("[bare.len == 1 ? "An engine has" : "[bare.len] engines have"] no fuel tank beside [bare.len == 1 ? "it" : "them"]: draw a tank on a tile touching each engine, one tank an engine.", bare, first[2])
	var/list/spare = D.spare_tanks()
	if (spare.len)
		var/list/first = D.cells[spare[1]]
		R.note("[spare.len == 1 ? "A fuel tank stands" : "[spare.len] fuel tanks stand"] beside no engine that wants one: [spare.len == 1 ? "it is" : "they are"] built loose, to be carried or coupled by hand.", spare, first[2])

// What a warship's fittings want around them.
/datum/design_check/ship/war_fittings
	order = 86

/datum/design_check/ship/war_fittings/ship_check(datum/ship_draught/D, datum/design_report/R)
	// A turret's shells come up from a shell rack right under it.
	var/list/hungry = list()
	for (var/key in D.piece_cells("GT"))
		var/list/xy = ship_draught_key_xy(key)
		var/list/below = D.deck_cell(-1, xy[1], xy[2])
		if (!below || below[1] != "SR")
			hungry += key
	if (hungry.len)
		R.note("[hungry.len == 1 ? "A gun turret has" : "[hungry.len] gun turrets have"] no shell rack in her hold right under [hungry.len == 1 ? "it" : "them"]: without one each shell is carried up and loaded by hand.", hungry, "GT")
	// A depth charge rolls off the rack's end onto the sea.
	var/list/inboard = list()
	for (var/key in D.piece_cells("DC"))
		var/list/C = D.cells[key]
		if (D.cells[ship_draught_step_key(key, C[3])])
			inboard += key
	if (inboard.len)
		R.warning("[inboard.len == 1 ? "A depth charge rack points" : "[inboard.len] depth charge racks point"] onto her own deck: stand [inboard.len == 1 ? "it" : "them"] at her edge, usually her stern, facing out over the water.", inboard, "DC")
	// Belt armour is a belt along her sides.
	var/list/amidships = list()
	for (var/key in D.piece_cells("AP"))
		var/edge = FALSE
		for (var/d in cardinal)
			if (!D.cells[ship_draught_step_key(key, d)])
				edge = TRUE
				break
		if (!edge)
			amidships += key
	if (amidships.len)
		R.note("[amidships.len == 1 ? "A belt armour plate lies" : "[amidships.len] belt armour plates lie"] away from her sides: a plate guards only the floor of its own tile and the hold under it, and shells come in at her sides.", amidships, "AP")
