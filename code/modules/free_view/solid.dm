// Civ13 furniture-shape catalog and solid-shape hooks for shared 2.5D solid furniture
// (core/core/modules/free_view/solid.dm).

#define SOLID_TABLE_UP 9 // pixels from the floor to a table's top
#define SOLID_LEGS 5 // rows of a bed's picture that show its legs; a table has its own number (tilt_legs)

/obj/structure/var/tilt_shape = null // Its shape on a tilted screen (TILT_SHAPE_...), over what tilt_solid_types() says; 0 for none.

/// Returns the faces of a thing with TILT_SHAPE_OWN, each as list(icon_state, how it stands: "lid" flat, "front" or "back" seen from that side only or "both", x, y, up), or null.
/// x and y are the middle of its foot from the tile's middle, and up its height over the floor, when the thing faces south.
/// Pictures are drawn at their own size: a flat one covers the tile, an upright one has its foot in its lowest row.
/obj/structure/proc/tilt_faces()
	return null

/// Returns type = its shape for the things that have one; a type below them has the same unless it is listed too.
/proc/tilt_solid_types()
	return list(
		/obj/structure/table = TILT_SHAPE_TABLE,
		/obj/structure/table/rack = TILT_SHAPE_BOX,
		/obj/structure/closet = TILT_SHAPE_BOX,
		/obj/structure/vending = TILT_SHAPE_BOX,
		/obj/structure/bookcase = TILT_SHAPE_BOX,
		/obj/structure/oven = TILT_SHAPE_BOX,
		/obj/structure/oven/fireplace = 0,
		/obj/structure/piano = TILT_SHAPE_BOX,
		/obj/structure/component_workbench = TILT_SHAPE_BOX,
		/obj/structure/chemical_dispenser = TILT_SHAPE_BOX,
		/obj/structure/props/slot_machine = TILT_SHAPE_BOX,
		/obj/structure/postwar_appliance = TILT_SHAPE_BOX,
		/obj/structure/hvac_unit = TILT_SHAPE_BOX,
		/obj/structure/bed = TILT_SHAPE_TABLE,
		/obj/structure/bed/bedroll = 0,
		/obj/structure/bed/hammock = 0,
		/obj/structure/bed/chair = TILT_SHAPE_CHAIR,
		/obj/structure/bed/chair/carseat = 0,
		/obj/structure/bed/chair/commander = 0,
		/obj/structure/bed/chair/drivers = 0,
		/obj/structure/bed/chair/gunner = 0,
		/obj/structure/bed/chair/loader = 0,
		/obj/structure/bed/chair/mgunner = 0,
		/obj/structure/bed/chair/wheelchair = 0,
		/obj/structure/bed/chair/sofa = TILT_SHAPE_SOFA,
		/obj/structure/bed/chair/comfy/diner_booth = TILT_SHAPE_SOFA,
		/obj/structure/bed/chair/comfy/fancy_sofa = TILT_SHAPE_SOFA,
		/obj/structure/medicalbed = TILT_SHAPE_TABLE,
		/obj/structure/optable = TILT_SHAPE_TABLE,
		/obj/structure/toilet = TILT_SHAPE_STOOL,
		/obj/structure/toilet/outhouse = 0,
		/obj/structure/toilet/pit_latrine = 0,
		/obj/structure/tent = TILT_SHAPE_OWN,
		/obj/structure/canopy = TILT_SHAPE_OWN,
		/obj/structure/vehicleparts/frame = TILT_SHAPE_CAR,
		/obj/structure/vehicleparts/movement = TILT_SHAPE_CAR,
		/obj/structure/vehicleparts/license_plate = TILT_SHAPE_CAR,
		/obj/structure/bedsheetbin = TILT_SHAPE_BOX,
		/obj/item/weapon/bedsheet = TILT_SHAPE_SHEET,
		/obj/structure/modular_computer/desktop = TILT_SHAPE_BOX,
		/obj/structure/bed/sofa = TILT_SHAPE_SOFA,
		/obj/structure/bed/custsofa = TILT_SHAPE_SOFA,
		/obj/structure/bed/custsofa/corner = 0,
		/obj/structure/props/sofa = TILT_SHAPE_SOFA,
		/obj/structure/loft_stairs = TILT_SHAPE_CLIMB,
		/obj/structure/multiz/ladder = TILT_SHAPE_CLIMB,
		/obj/structure/multiz/stairs = TILT_SHAPE_CLIMB,
		/obj/structure/multiz/stairs_wood = TILT_SHAPE_CLIMB,
		/obj/covers = TILT_SHAPE_CLIMB,
		/turf/floor/trench = TILT_SHAPE_PIT,
		/obj/structure/railing = TILT_SHAPE_EDGE,
		/obj/structure/boards = TILT_SHAPE_FACE,
		/obj/structure/simple_door = TILT_SHAPE_DOOR,
		/obj/structure/lift_platform = TILT_SHAPE_LIFT,
		/obj/structure/barricade/velvet_rope = TILT_SHAPE_FACE,
		/obj/structure/grille = TILT_SHAPE_FACE,
		/obj/structure/curtain = TILT_SHAPE_FACE,
		/obj/structure/storage_container/rack/clothes_rail = TILT_SHAPE_FACE,
		/obj/structure/storage_container/rack/tool_rack = TILT_SHAPE_FACE,
		/obj/structure/storage_container/rack/weapon_rack = TILT_SHAPE_FACE)

var/global/list/tilt_solid_cache = null // lazy: type = its shape, or 0

/// Returns the shape of A on a tilted screen, or 0 when it has none.
/proc/tilt_solid(atom/A)
	LAZYINITLIST(tilt_solid_cache)
	. = tilt_solid_cache[A.type]
	if (isnull(.))
		. = 0
		var/nearest = null
		var/list/kinds = tilt_solid_types()
		for (var/kind in kinds)
			if (istype(A, kind) && (!nearest || ispath(kind, nearest)))
				nearest = kind
				. = kinds[kind]
		if (istype(A, /obj/structure))
			var/obj/structure/S = A
			if (!isnull(S.tilt_shape))
				. = S.tilt_shape
		if (. == TILT_SHAPE_CLIMB && istype(A, /obj/covers))
			var/obj/covers/C = A
			if (!C.stairs && !C.ramp_sections && !C.deck_height)
				. = 0 // most floors lie flat
		tilt_solid_cache[A.type] = .
	if (!. || tilt_model(A) || (. == TILT_SHAPE_CLIMB && !tilt_climb(A)))
		return 0
	if (. == TILT_SHAPE_OWN)
		return
	if (. == TILT_SHAPE_CAR)
		return tilt_car_part(A) ? . : 0
	var/list/size = free_view_icon_size(A.icon)
	if (size[1] != 32 || size[2] != 32)
		return 0
	if (istype(A, /obj/structure/table))
		var/obj/structure/table/T = A
		if (T.flipped)
			return 0
	if (istype(A, /obj/structure/bed))
		var/obj/structure/bed/B = A
		if (B.modular_furniture_shape)
			return 0

/// Returns how far up A stands because of the table it is on.
/proc/tilt_on_table(atom/A)
	if (!isitem(A) || !isturf(A.loc))
		return 0
	var/turf/at = A.loc
	var/obj/structure/table/T = locate() in at // any storey
	if (!T)
		return 0
	var/s = civ_storey_fast(A)
	if (civ_storey_fast(T) != s)
		T = null
		for (var/obj/structure/table/T2 in at) // any storey
			if (civ_storey_fast(T2) == s)
				T = T2
				break
	return T && tilt_solid(T) == TILT_SHAPE_TABLE ? SOLID_TABLE_UP : 0

/// Returns how far up someone is because of what they sit or lie on.
/proc/tilt_on_seat(atom/A)
	if (!ismob(A))
		return 0
	var/mob/M = A
	if (!M.buckled || tilt_car_over(M.buckled.loc)) // a car's seat is as low as its roof asks for
		return 0
	if (istype(M.buckled, /obj/item/weapon/barstool))
		return 11
	if (istype(M.buckled, /obj/structure/bed/chair/office))
		return 6
	if (tilt_model(M.buckled))
		return 6
	if (is_stool(M.buckled))
		return 5
	switch (tilt_solid(M.buckled))
		if (TILT_SHAPE_SOFA, TILT_SHAPE_CHAIR, TILT_SHAPE_STOOL)
			return 6
		if (TILT_SHAPE_TABLE)
			return SOLID_TABLE_UP

/// Returns the world-pixel horizontal offset list(x, y) placing a buckled sitter forward onto the cushion (and inboard away from a sofa end armrest), or null.
/proc/tilt_seat_offset(atom/A)
	if (!ismob(A))
		return null
	var/mob/M = A
	var/atom/seat = M.buckled
	if (!seat)
		if (ishuman(M))
			var/mob/living/human/H = M
			return H.pilot_wallrun_offset()
		return null
	var/way = seat.dir & (seat.dir - 1) ? seat.dir & (NORTH | SOUTH) : seat.dir
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/ahead = 0
	var/inboard = 0
	var/shape = tilt_solid(seat)
	if (shape == TILT_SHAPE_SOFA)
		ahead = 4
		var/list/art = tilt_sofa_art(seat)
		if (art && art["arm"])
			inboard = -art["arm"] * 3
	else if (shape == TILT_SHAPE_CHAIR || (istype(seat, /obj/structure/bed/chair) && tilt_model(seat)))
		ahead = 2
	if (!ahead && !inboard)
		return null
	return list(fx * ahead - fy * inboard, fy * ahead + fx * inboard)

/// Returns the world pixel_y added by a bar stool or roller bed buckle so free_view cancels it before rotating with the camera.
/proc/tilt_seat_pixel_y(atom/A)
	if (!ismob(A))
		return 0
	var/mob/M = A
	if (!M.buckled)
		return 0
	if (istype(M.buckled, /obj/item/weapon/barstool) || istype(M.buckled, /obj/structure/bed/roller))
		return M.pixel_y
	return 0

/// Returns TRUE when A is a mob lying buckled on a bed or medical bed (not a floor or sofa).
/proc/tilt_bed_lying(atom/A)
	if (!ismob(A))
		return FALSE
	var/mob/M = A
	if (!M.lying || !M.buckled)
		return FALSE
	return (istype(M.buckled, /obj/structure/bed) || istype(M.buckled, /obj/structure/medicalbed)) && M.buckled.buckle_lying

/// Returns whether the tile to one side of A has another of its shape on A's storey.
/proc/tilt_joined(atom/A, way, kind)
	var/turf/N = get_step(A, way)
	if (!N)
		return FALSE
	var/obj/found = locate(kind) in N // any storey
	if (!found)
		return FALSE
	var/s = civ_storey_fast(A)
	if (civ_storey_fast(found) == s)
		return TRUE
	for (var/obj/O in N) // any storey
		if (istype(O, kind) && civ_storey_fast(O) == s)
			return TRUE
	return FALSE

/// Returns whether A has a front and a back but is drawn from the front only, so that a turned view has to find out which way it faces (stand_way()).
/proc/tilt_one_front(atom/A)
	var/list/model = tilt_model(A)
	if (model)
		var/obj/structure/S = A
		if (istype(S) && S.tilt_one_sided)
			return TRUE
		return !model[5] && (istype(A, /obj/structure/reagent_dispensers/fountain) || istype(A, /obj/structure/table/rack/shelf/store) || istype(A, /obj/structure/modular_computer/desktop) || istype(A, /obj/structure/props/slot_machine) || istype(A, /obj/machinery/washing_machine))
	return tilt_solid(A) == TILT_SHAPE_BOX

// ---------------------------------------------------------------------------
// /datum/free_view/civ13 solid furniture hooks

/datum/free_view/civ13/fv_solid_shape(atom/A)
	return tilt_solid(A)

/datum/free_view/civ13/fv_solid_is_table(atom/A)
	return istype(A, /obj/structure/table)

/datum/free_view/civ13/fv_solid_table_legs(atom/A)
	if (istype(A, /obj/structure/table))
		var/obj/structure/table/T = A
		return T.tilt_legs
	return SOLID_LEGS

/datum/free_view/civ13/fv_solid_table_alone(atom/A)
	return initial(A.icon_state)

/datum/free_view/civ13/fv_solid_is_double_front_box(atom/A)
	return istype(A, /obj/structure/table/rack) || istype(A, /obj/structure/closet/crate)

/datum/free_view/civ13/fv_solid_joined(atom/A, way, shape)
	return tilt_joined(A, way, shape == TILT_SHAPE_TABLE ? /obj/structure/table : A.type)

/datum/free_view/civ13/fv_solid_one_front(atom/A)
	return tilt_one_front(A)

/datum/free_view/civ13/fv_solid_own_faces(atom/A)
	if (istype(A, /obj/structure))
		var/obj/structure/S = A
		return S.tilt_faces()
	return null

/datum/free_view/civ13/fv_solid_own_glows(atom/A)
	if (istype(A, /obj/structure))
		var/obj/structure/S = A
		return !!S.tilt_glows
	return FALSE

/datum/free_view/civ13/fv_solid_own_shine(atom/A)
	if (istype(A, /obj/structure))
		var/obj/structure/S = A
		return S.tilt_shine()
	return null

/datum/free_view/civ13/fv_solid_extra_key(atom/A, shape)
	. = ""
	if (shape == TILT_SHAPE_PIT)
		. += pit_key(A)
	if (shape == TILT_SHAPE_CAR)
		. += car_key(A)
	if (istype(A, /obj/structure/closet/crate/dumbwaiter))
		. += shaft_key(A)
	if (shape == TILT_SHAPE_LIFT)
		. += ",[civ_storey_fast(A)],[!!lift_ride_of(A)]"
	if (istype(A, /obj/structure/curtain))
		. += curtain_key(A)
	else if (istype(A, /obj/structure/boards))
		. += boards_key(A)
	if (shape == TILT_SHAPE_SHEET)
		. += sheet_key(A)

/datum/free_view/civ13/fv_solid_extra_pieces(atom/A, shape, seen, lift, storey)
	switch (shape)
		if (TILT_SHAPE_PIT)
			return pit_pieces(A, seen)
		if (TILT_SHAPE_CAR)
			return car_pieces(A, seen, lift, storey)
		if (TILT_SHAPE_LIFT)
			return lift_pieces(A, seen, lift, storey)
		if (TILT_SHAPE_SHEET)
			return sheet_pieces(A, seen, lift, storey)
	return list()

/datum/free_view/civ13/fv_solid_box_extra_pieces(atom/A, front, seen, lift, storey, y, deep, top_h)
	if (istype(A, /obj/structure/closet/crate/dumbwaiter))
		return shaft_pieces(A, front, seen, lift, storey, y, deep, top_h)
	return list()

/datum/free_view/civ13/fv_solid_on_table(atom/A)
	return tilt_on_table(A)

/datum/free_view/civ13/fv_solid_on_seat(atom/A)
	return tilt_on_seat(A)

/datum/free_view/civ13/fv_seat_pixel_y(mob/M)
	return tilt_seat_pixel_y(M) + (tilt_aloft(M) ? M.pixel_y : 0) // up a mast, tilt_aloft() has all of its lift

#undef SOLID_TABLE_UP
#undef SOLID_LEGS
