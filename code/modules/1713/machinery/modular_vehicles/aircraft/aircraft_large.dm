// ============================================================
// Large planes: medium and heavy bombers and transports
// ------------------------------------------------------------
// The same airframe sections as the smaller planes, laid wider: a cabin three
// sections across between wings seven or nine sections wide (art:
// tests/sprites/create_aircraft_skins.py). A seven-section wing is 6 to 8 long and
// carries two engines; a nine-section wing is 7 to 9 long and carries four.
// The hangar builds the models at the end of this file, and a builder can lay
// one out by hand (aircraft_assembly.dm) or on a vehicle sheet
// (craft/vehicle_draught.dm). Facing north, rows from the nose:
//
//   nose
//   cockpit       the pilot sits anywhere in this row
//   cabin         only when 8 or 9 long
//   wing row      wing tips, a nacelle behind each engine, the cabin between
//   cabin         as many rows as the length leaves
//   aft cabin
//   tail          the tailplane two or three sections out each side
//
// The engines stand on the wings ahead of the wing row. Doors are on the
// right of each cabin row. Everything else beside the cabin is open air.
// How she flies comes from her wings, weight and power (aircraft_aero.dm).
// ============================================================

#define AIRCRAFT_MEDIUM_SPAN 7
#define AIRCRAFT_HEAVY_SPAN 9
#define AIRCRAFT_MEDIUM_LENGTH_MIN 6
#define AIRCRAFT_MEDIUM_LENGTH_MAX 8
#define AIRCRAFT_HEAVY_LENGTH_MIN 7
#define AIRCRAFT_HEAVY_LENGTH_MAX 9

/// Returns TRUE when that wingspan is a large plane's.
/proc/aircraft_large_span(span)
	return span == AIRCRAFT_MEDIUM_SPAN || span == AIRCRAFT_HEAVY_SPAN

/// Returns TRUE when a large plane may be that wide and long.
/proc/aircraft_large_size_ok(span, length)
	if (span == AIRCRAFT_MEDIUM_SPAN)
		return length >= AIRCRAFT_MEDIUM_LENGTH_MIN && length <= AIRCRAFT_MEDIUM_LENGTH_MAX
	return span == AIRCRAFT_HEAVY_SPAN && length >= AIRCRAFT_HEAVY_LENGTH_MIN && length <= AIRCRAFT_HEAVY_LENGTH_MAX

/// Returns the large planes' sizes in words, for a builder.
/proc/aircraft_large_sizes_text()
	return "[AIRCRAFT_MEDIUM_SPAN] wide and [AIRCRAFT_MEDIUM_LENGTH_MIN] to [AIRCRAFT_MEDIUM_LENGTH_MAX] long, or [AIRCRAFT_HEAVY_SPAN] wide and [AIRCRAFT_HEAVY_LENGTH_MIN] to [AIRCRAFT_HEAVY_LENGTH_MAX] long"

/// Returns the row of a large plane's wings, counted from the nose.
/proc/aircraft_large_wing_row(length)
	return length > 7 ? 4 : 3

/// Returns the columns of a large plane's engines, counted from its left.
/proc/aircraft_large_engine_cols(span)
	return span == AIRCRAFT_HEAVY_SPAN ? list(2, 3, 7, 8) : list(2, 6)

/// Returns the weight a large plane's wings bear.
/proc/aircraft_large_wing_load(span, length)
	if (span == AIRCRAFT_HEAVY_SPAN)
		return 5200 + 200 * (length - AIRCRAFT_HEAVY_LENGTH_MIN)
	return 2800 + 200 * (length - AIRCRAFT_MEDIUM_LENGTH_MIN)

// The piece for row (1 = nose) of rows and column (1 = the plane's left) of a
// span: the wing carries through the cabin in the wing row.
/// Returns the aircraft section type for a grid position of a large plane.
/proc/aircraft_large_section_type(row, rows, col, span)
	if (row < 1 || row > rows || col < 1 || col > span)
		return null
	var/centre = (span + 1) / 2
	var/off = col - centre
	var/side = off < 0 ? "left" : (off > 0 ? "right" : "center")
	var/wing = aircraft_large_wing_row(rows)
	if (abs(off) <= 1)
		var/kind = "fuselage/[side]/big"
		if (row == 1)
			kind = "nose/[side]/big"
		else if (row == 2)
			kind = "cockpit/big_[side]"
		else if (row == wing)
			kind = "fuselage/[side]/big_root"
		else if (row == rows - 1)
			kind = "fuselage/[side]/big_aft"
		else if (row == rows)
			kind = "tail/[side]/big"
		return text2path("/obj/structure/vehicleparts/frame/car/aircraft/[kind]")
	if (row == wing && (col == 1 || col == span))
		return text2path("/obj/structure/vehicleparts/frame/car/aircraft/wing/big_tip/[side]")
	if (row == wing || row == wing - 1)
		if (col in aircraft_large_engine_cols(span))
			return row == wing ? /obj/structure/vehicleparts/frame/car/aircraft/wing/big_nacelle : /obj/structure/vehicleparts/frame/car/aircraft/twin_engine/big
	if (row == rows)
		var/reach = span == AIRCRAFT_HEAVY_SPAN ? 3 : 2
		if (abs(off) == reach)
			return text2path("/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/[side]/big_tip")
		if (abs(off) < reach)
			return text2path("/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/[side]/big")
	return /obj/structure/vehicleparts/frame/car/aircraft/twin_open

// ---- The sections ----

// Each is its smaller namesake with a larger skin, so walls and doors come
// with it. The nose has no engine in it: a bomb aimer's place.
/obj/structure/vehicleparts/frame/car/aircraft/nose/left/big
	hull_state = "big_nose_left"
	engine_section = FALSE
/obj/structure/vehicleparts/frame/car/aircraft/nose/center/big
	hull_state = "big_nose_center"
	engine_section = FALSE
	prop_state = null
	prop_spin_state = null
/obj/structure/vehicleparts/frame/car/aircraft/nose/right/big
	hull_state = "big_nose_right"
	engine_section = FALSE

/obj/structure/vehicleparts/frame/car/aircraft/cockpit/big_left
	hull_state = "big_cockpit_left"
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/cockpit/big_center
	hull_state = "big_cockpit_center"
/obj/structure/vehicleparts/frame/car/aircraft/cockpit/big_right
	hull_state = "big_cockpit_right"
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left/big
	name = "cabin section"
	hull_state = "big_cabin_left"
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center/big
	name = "cabin section"
	hull_state = "big_cabin_center"
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right/big
	name = "cabin section"
	hull_state = "big_cabin_right"

/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left/big_root
	name = "wing root"
	hull_state = "big_root_left"
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center/big_root
	name = "wing root"
	hull_state = "big_root_center"
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right/big_root
	name = "wing root"
	hull_state = "big_root_right"
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left/big_aft
	name = "aft cabin section"
	hull_state = "big_aft_left"
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center/big_aft
	name = "aft cabin section"
	hull_state = "big_aft_center"
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right/big_aft
	name = "aft cabin section"
	hull_state = "big_aft_right"

// A large plane's belly takes a bay the whole width of her cabin.
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left/big
	takes_bay = TRUE

/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right/big
	takes_bay = TRUE

/obj/structure/vehicleparts/frame/car/aircraft/tail/left/big
	hull_state = "big_tail_left"
/obj/structure/vehicleparts/frame/car/aircraft/tail/center/big
	hull_state = "big_tail_center"
/obj/structure/vehicleparts/frame/car/aircraft/tail/right/big
	hull_state = "big_tail_right"

/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/left/big
	hull_state = "big_tailplane_left"
/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/right/big
	hull_state = "big_tailplane_right"
/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/left/big_tip
	hull_state = "big_tailplane_tip_left"
/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/right/big_tip
	hull_state = "big_tailplane_tip_right"

/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/big
	hull_state = "big_engine"
	prop_state = "big_prop"
	prop_spin_state = "big_prop_spin"
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)

// Stores hang under a large plane's nacelle sections too: they are wing.
/obj/structure/vehicleparts/frame/car/aircraft/wing/big_nacelle
	name = "wing nacelle"
	desc = "A light metal wing section with a bay behind the engine."
	hull_state = "big_nacelle"
	noroof = FALSE

// A large plane's wing is deeper from front to back than a small one's.
/obj/structure/vehicleparts/frame/car/aircraft/wing/big_nacelle
	lifts = 1.6
/obj/structure/vehicleparts/frame/car/aircraft/wing/big_tip
	lifts = 1.6

/obj/structure/vehicleparts/frame/car/aircraft/wing/big_tip/left
	hull_state = "big_wing_tip_left"
/obj/structure/vehicleparts/frame/car/aircraft/wing/big_tip/right
	hull_state = "big_wing_tip_right"

// ---- The hangar's models ----

/obj/structure/engine/internal/gasoline/premade/v6/aircraft/radial
	name = "radial aero engine"
	desc = "An air-cooled radial engine for a large plane."
	maxpower = 145

/obj/structure/vehicleparts/axis/aircraft/large
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"

/obj/structure/vehicleparts/axis/aircraft/large/troop_transport
	name = "troop transport"
	desc = "The controls of a twin-engine troop transport."
	maxpower = 3200
	takeoff_roll = 14
	rough_takeoff_roll = 26

/obj/structure/vehicleparts/axis/aircraft/large/medium_bomber
	name = "medium bomber"
	desc = "The controls of a twin-engine medium bomber."
	maxpower = 3000
	takeoff_roll = 16
	rough_takeoff_roll = 30

/obj/structure/vehicleparts/axis/aircraft/large/heavy_bomber
	name = "heavy bomber"
	desc = "The controls of a four-engine heavy bomber."
	maxpower = 5600
	takeoff_roll = 20
	rough_takeoff_roll = 38

/obj/structure/vehicleparts/axis/aircraft/large/heavy_transport
	name = "heavy transport"
	desc = "The controls of a four-engine heavy transport."
	maxpower = 5600
	takeoff_roll = 18
	rough_takeoff_roll = 34

// What each kind carries: "bay" lists its bomb bay sections and "seats" its
// cabin seats, as "column from the middle,row" facing north.
/// Returns list(wingspan, length, seat cells, bomb bay cells) of a large hangar model, or null.
/proc/aircraft_large_model(model)
	switch (model)
		if ("Troop transport")
			return list(7, 8, list("1,2", "-1,3", "1,3", "-1,4", "1,4", "-1,5", "1,5", "-1,6", "1,6", "-1,7", "1,7"), list())
		if ("Medium bomber")
			return list(7, 7, list("1,2", "0,1", "0,6"), list("0,3", "0,4"))
		if ("Heavy bomber")
			return list(9, 9, list("1,2", "0,1", "-1,3", "0,8"), list("0,4", "0,5", "-1,5", "1,5"))
		if ("Heavy transport")
			return list(9, 9, list("1,2", "-1,3", "0,3", "1,3", "-1,4", "1,4", "-1,5", "0,5", "1,5", "-1,6", "0,6", "1,6", "-1,7", "0,7", "1,7", "-1,8", "1,8"), list())
	return null

// Laid out from aircraft_large_section_type(), so a hangar's plane and one
// built by hand have the same sections. Built facing south, so "1,1" is the
// plane's right.
/// Returns the cached section layout of a large hangar model, or null.
/proc/aircraft_large_layout(model)
	var/static/list/layouts = list()
	if (layouts[model])
		return layouts[model]
	var/list/M = aircraft_large_model(model)
	if (!M)
		return null
	var/span = M[1]
	var/length = M[2]
	var/centre = (span + 1) / 2
	var/wing = aircraft_large_wing_row(length)
	var/list/engines = aircraft_large_engine_cols(span)
	var/list/layout = list()
	for (var/row in 1 to length)
		for (var/col in 1 to span)
			var/list/parts = list(aircraft_large_section_type(row, length, col, span))
			if (row == wing - 1 && (col in engines))
				parts += /obj/structure/engine/internal/gasoline/premade/v6/aircraft/radial
				parts += /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline
			if (row == 2 && col == centre)
				parts += /obj/structure/bed/chair/drivers/aircraft
			if ("[col - centre],[row]" in M[3])
				parts += /obj/structure/bed/chair/carseat/aircraft_cabin
			if (row == 1 && (col == 1 || col == span))
				parts += /obj/structure/vehicleparts/movement
			if (row == length && (col == 1 || col == span))
				parts += /obj/structure/vehicleparts/movement/reversed
			layout["[span + 1 - col],[row]"] = parts
	layouts[model] = layout
	return layout

// The bombers leave the hangar with their bays and sight, and every large
// plane with flaps.
/// Fits what a large hangar model comes with inside its sections.
/proc/aircraft_large_fit(obj/structure/vehicleparts/axis/aircraft/A, model, turf/origin)
	var/list/M = aircraft_large_model(model)
	if (!A || !M || !origin)
		return
	var/centre = (M[1] + 1) / 2
	var/size = max(M[1], M[2])
	for (var/cell in M[4])
		var/list/C = splittext(cell, ",")
		var/turf/T = locate(origin.x + size - (centre + text2num(C[1])), origin.y + text2num(C[2]) - 1, origin.z)
		for (var/obj/structure/vehicleparts/frame/F in T) // any storey: a vehicle's parts share its frame's tile
			if (F.axis == A)
				new /obj/item/aircraft_bomb_bay(F)
	A.refresh_skin() // a bomber once it has its bays
	var/obj/structure/vehicleparts/frame/nose = A.nose_frame()
	if (!nose)
		return
	if (length(M[4]))
		new /obj/item/aircraft_bombsight(nose)
	new /obj/item/aircraft_flaps(nose)

#undef AIRCRAFT_MEDIUM_SPAN
#undef AIRCRAFT_HEAVY_SPAN
#undef AIRCRAFT_MEDIUM_LENGTH_MIN
#undef AIRCRAFT_MEDIUM_LENGTH_MAX
#undef AIRCRAFT_HEAVY_LENGTH_MIN
#undef AIRCRAFT_HEAVY_LENGTH_MAX
