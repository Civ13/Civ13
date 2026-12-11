// ============================================================
// Diving a player-built hull: large submarines (step 6 of the underwater
// bases plan)
// ------------------------------------------------------------
// A commissioned hull from the slipway can dive when she is built for it:
//
// - ballast tanks on her deck that trim every tile of her hull (each tank
//   trims HULL_BALLAST_TILES);
// - a diving station on her deck to dive and surface her;
// - a sealed hull: every tile of her main deck and of every storey under it
//   inside a pressure compartment (steel deck, plated or concrete overhead,
//   watertight bulkheads and doors shut: hull_pressure.dm, sub_storeys.dm).
//   Her decks above and below her main deck are storeys of her own tiles and
//   go down with her; rooms above her main deck that are not sealed flood.
//   An old hold on the level under her is refused.
//
// Diving moves her decks one level down onto the sea layer, the way a
// foundering hull goes down (hull_depth.dm), but under control. A dived hull
// is depth_disabled, so her compartments, breathing, crew movement and wet
// engines follow the same rules as a sunken one, and dived marks that she is
// trimmed: she still makes way (at most half ahead, on her motors) and turns.
//
// Her air bank tops up her sealed compartments while she is down. It fills
// on the surface, and under water only from a cabled, powered diving station.
// Blowing her tanks to surface takes a breath of air for every tile of hull:
// with too little air she stays down until power refills the bank.
//
// She keeps to water no deeper than her hull is rated for. Too much water in
// her and she loses her trim: she settles on the bottom like any foundered
// hull and is raised by patching and pumping her out.
// ============================================================

#define HULL_BALLAST_TILES 40
// Breaths a powered diving station adds to her bank every ledger step.
#define HULL_AIR_BANK_POWERED 10
// Compartment cells are topped up when they fall below this many breaths.
#define HULL_AIR_TOP_UP_BELOW 20
#define HULL_DIVE_MAX_FILL 0.20
#define HULL_DIVE_FOUNDER_FILL 0.80
// Tiles of hull one sheet of deep hull plating covers.
#define HULL_DIVE_PLATE_TILES 40
#define HULL_DIVE_PLATING_TIME (10 SECONDS)

/datum/hull_ledger/var/dived = FALSE
// Breaths of compressed air in her bank.
/datum/hull_ledger/var/air_bank = HULL_AIR_BANK_MAX
// The deepest sea zone her hull is built for.
/datum/hull_ledger/var/dive_rating = SEA_ZONE_OPEN
// Sheets of deep hull plating riveted on toward her deep rating.
/datum/hull_ledger/var/dive_plates = 0

// Sheets of deep hull plating it takes to rate her for the deep.
/// Returns the number of plates the hull needs to be rated for the deep.
/datum/hull_ledger/proc/plates_needed()
	return max(1, CEILING(tiles / HULL_DIVE_PLATE_TILES, 1))

// Rivets one sheet of deep hull plating on her. Returns why not, or null.
/// Adds a dive plate to the hull. Returns a refusal text, or null on success.
/datum/hull_ledger/proc/add_plating()
	if (dive_rating >= SEA_ZONE_DEEP)
		return "She is already rated for the deep."
	if (depth_disabled)
		return "Fit the plating on the surface."
	dive_plates++
	if (dive_plates >= plates_needed())
		dive_plates = 0
		dive_rating = SEA_ZONE_DEEP
	return null

// Tiles of hull her ballast tanks trim.
/// Returns the ballast the hull carries, counted in tiles.
/datum/hull_ledger/proc/ballast()
	. = 0
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	for (var/obj/structure/hull_ballast/T in B.aboard())
		if (!QDELETED(T) && deck_holds(get_turf(T)))
			. += HULL_BALLAST_TILES

/// Returns the dive station aboard the hull, or null if there is none.
/datum/hull_ledger/proc/dive_station()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return null
	for (var/obj/structure/hull_dive_station/S in B.aboard())
		if (!QDELETED(S) && deck_holds(get_turf(S)))
			return S
	return null

// TRUE when she is built to dive: tanks for every tile and a diving station.
/// Returns TRUE when the hull has a dive station and ballast for all its tiles.
/datum/hull_ledger/proc/submersible()
	return dive_station() && ballast() >= tiles

// The sealed-hull check: the first tile of her main deck outside a pressure
// compartment, or null when every tile is inside one.
/// Returns the first hull tile whose room is not sealed, or null when all are intact.
/datum/hull_ledger/proc/unsealed_tile()
	var/list/spot = unsealed_spot()
	return spot ? spot[1] : null

/// Returns the reason the hull cannot dive now, or null when it can.
/datum/hull_ledger/proc/dive_refusal()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return "She is not afloat."
	if (dived)
		return "She is already dived."
	if (depth_disabled || grounded || sinking)
		return "She has lost buoyancy. Patch and pump her out first."
	if (persistence_save_active() || persistence_active_operation || persistence_load_recovery_required)
		return "The world is being saved. Try again in a moment."
	if (holes > 0)
		return "Patch every hole in her hull first."
	if (fill() >= HULL_DIVE_MAX_FILL)
		return "Pump her bilge out first."
	if (!dive_station())
		return "She has no diving station."
	var/trim = ballast()
	if (trim < tiles)
		return "Her ballast tanks trim [trim] of her [tiles] tiles of hull. Build more ballast tanks on her deck."
	var/list/main = B.cells()
	for (var/turf/L in B.lower_cells(main))
		return "A submarine has no hold. Refit her without one."
	. = moon_pool_refusal() // hull_moon_pool.dm: an open well floods her
	if (.)
		return
	if (sea_storey_diving_on())
		. = sea_storey_dive_refusal(main) // hull_sea_storeys.dm: down the water storeys
		if (!.)
			var/list/open = unsealed_spot()
			if (open)
				return "Her hull is not sealed at [sub_storey_spot_text(open)]: every tile of her main deck and the decks under it must be inside a plated, roofed compartment with its watertight doors shut. Plate the deck over her main deck with steel."
		return
	var/z = sea_layer_z()
	if (!z || B.z != map.sea_layer_surface_z)
		return "She can dive only on the open sea."
	for (var/turf/T in main)
		if (!sea_layer_open_surface(T))
			return "She can dive only on the open sea, clear of the shallows."
		var/turf/below = locate(T.x, T.y, z)
		if (!sea_layer_cell(below))
			return "There is no open water under her to dive into."
		if (sea_zone_of(below) > dive_rating)
			return "The water here is deeper than her hull is built for. She is rated for [sea_zone_name(dive_rating)] at most."
	var/list/open = unsealed_spot()
	if (open)
		return "Her hull is not sealed at [sub_storey_spot_text(open)]: every tile of her main deck and the decks under it must be inside a plated, roofed compartment with its watertight doors shut. Plate the deck over her main deck with steel."
	return null

// Dives her. Returns null when she is down, else why not.
/// Dives the hull. Returns the refusal text if it cannot dive.
/datum/hull_ledger/proc/dive()
	var/why = dive_refusal()
	if (why)
		return why
	if (sea_storey_diving_on())
		return sea_storey_dive() // hull_sea_storeys.dm
	var/datum/craft_body/built/B = craft.body
	// On the surface her compressors fill the bank before she goes down.
	air_bank = HULL_AIR_BANK_MAX
	var/speed = craft.speed
	craft.set_speed(VESSEL_SPEED_STOP)
	if (!B.shift_foundering_level(sea_layer_z(), FALSE))
		if (speed > 0)
			craft.set_speed(speed)
		return "Something below is in her way."
	depth_disabled = TRUE
	dived = TRUE
	pressure_prepare_descent()
	craft.crew_message(SPAN_NOTICE("The [craft.name] floods her ballast tanks and dives. Ring ahead to make way on her motors."))
	return null

// Air it takes to blow her tanks.
/// Returns the air it costs to blow the hull's ballast tanks and surface.
/datum/hull_ledger/proc/blow_cost()
	return tiles

/// Returns the reason the hull cannot surface now, or null when it can.
/datum/hull_ledger/proc/surface_refusal()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return "She is not afloat."
	if (!dived)
		return "She is not dived."
	if (persistence_save_active() || persistence_active_operation || persistence_load_recovery_required)
		return "The world is being saved. Try again in a moment."
	if (air_bank < blow_cost())
		return "Her air bank holds [air_bank] of the [blow_cost()] it takes to blow her tanks. Power the diving station to refill it."
	if (dive_storey)
		return sea_surface_room() // hull_sea_storeys.dm
	return null

// Surfaces her. Returns null when she is up, else why not.
/// Surfaces the hull, spending air from the bank. Returns the refusal text if it cannot.
/datum/hull_ledger/proc/surface()
	var/why = surface_refusal()
	if (why)
		return why
	if (dive_storey)
		return sea_storey_surface() // hull_sea_storeys.dm
	var/datum/craft_body/built/B = craft.body
	var/speed = craft.speed
	craft.set_speed(VESSEL_SPEED_STOP)
	if (!B.shift_foundering_level(multiz_level_above(B.z), TRUE))
		if (speed > 0)
			craft.set_speed(speed)
		return "Something above is in her way."
	air_bank -= blow_cost()
	dived = FALSE
	depth_disabled = FALSE
	pressure_clear()
	craft.crew_message(SPAN_NOTICE("The [craft.name] blows her tanks and breaks the surface."))
	return null

// One ledger step while she is dived (hull_ledger.dm).
/// Advances a dived hull by the given seconds: checks it is still submerged, and handles flooding and air.
/datum/hull_ledger/proc/step_dive(seconds)
	if (dive_storey)
		return sea_step_dive(seconds) // hull_sea_storeys.dm
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	var/turf/at = depth_reference_cell(B)
	// Raised some other way: she is a surface ship again.
	if (!at || !hull_depth_underwater(at))
		dived = FALSE
		depth_disabled = FALSE
		pressure_clear()
		return
	if (fill() >= HULL_DIVE_FOUNDER_FILL)
		dived = FALSE
		craft.set_speed(VESSEL_SPEED_STOP)
		craft.crew_message(SPAN_DANGER("The [craft.name] is too heavy with water to hold her trim and settles on the bottom. Patch and pump her out to raise her."))
		return
	var/obj/structure/hull_dive_station/S = dive_station()
	if (S && S.has_power())
		air_bank = min(HULL_AIR_BANK_MAX, air_bank + HULL_AIR_BANK_POWERED)
	top_up_air()

// Refills her sealed, dry compartments from the bank.
/// Tops up the air of the pressure rooms from the hull's air bank.
/datum/hull_ledger/proc/top_up_air()
	pressure_scan()
	for (var/key in pressure_rooms)
		if (air_bank <= 0)
			return
		var/now = pressure_air ? pressure_air[key] : null
		if (isnum(now) && now >= HULL_AIR_TOP_UP_BELOW)
			continue
		var/give = min(HULL_PRESSURE_CELL_BREATHS - (isnum(now) ? now : 0), air_bank)
		if (give <= 0)
			continue
		LAZYINITLIST(pressure_air)
		pressure_air[key] = (isnum(now) ? now : 0) + give
		air_bank -= give

// Why a dived hull cannot take seabed tile D (craft/built_body.dm), or null.
/// Returns the reason tile D is unfit for a dived hull, such as water too deep, or null.
/datum/hull_ledger/proc/dived_tile_refusal(turf/D)
	if (dive_storey)
		return sea_dived_tile_refusal(D) // hull_sea_storeys.dm
	if (!dived || !sea_layer_cell(D))
		return null
	if (sea_zone_of(D) > dive_rating)
		return "water deeper than her hull is built for at [D.x],[D.y]"
	return null

// A dived hull's deck above rides awash on the surface: open sea takes it.
/// Returns the reason the upper deck at D cannot fit when dived, or null when it can.
/datum/hull_ledger/proc/dived_upper_refusal(turf/D)
	if (!dived || !sea_layer_open_surface(D))
		return built_hull_upper_refusal(D)
	for (var/obj/covers/C in D)
		if (C.loc == D)
			return "a floor in the way of her upper deck at [D.x],[D.y]"
	var/datum/craft/other = craft_holding(D)
	if (other && other != craft)
		return "another ship over her at [D.x],[D.y]"
	for (var/atom/movable/M in D)
		if (M.loc == D && M.density && !istype(M, /atom/movable/lighting_overlay) && !sea_wildlife_in_water(M, D))
			return "[M.name] in the way of her upper deck at [D.x],[D.y]"
	return null

/// Returns the keys of her diving board: Dive or Surface, and down the water storeys (hull_sea_storeys.dm) Deeper and Rise too.
/datum/hull_ledger/proc/dive_controls()
	if (dive_storey)
		return list("Deeper", "Rise", "Surface")
	return list(dived ? "Surface" : "Dive")

/// Works key value of her diving board. Returns why it did nothing, or null.
/datum/hull_ledger/proc/dive_order(value)
	switch (value)
		if ("Dive")
			return dive()
		if ("Deeper")
			return sea_deeper()
		if ("Rise")
			return sea_rise()
		if ("Surface")
			return surface()
	return "That valve is not to hand just now."

/// Returns text describing the hull's ballast, depth rating, dive plating and air bank.
/datum/hull_ledger/proc/dive_text()
	if (!dive_station() && !ballast())
		return ""
	. = " Her ballast tanks trim [ballast()] of her [tiles] tiles of hull."
	. += " Her hull is built for [sea_zone_name(dive_rating)]."
	if (dive_rating < SEA_ZONE_DEEP)
		. += " [dive_plates] of the [plates_needed()] sheets of deep hull plating that rate her for the deep are fitted."
	. += " Her air bank holds [air_bank] of [HULL_AIR_BANK_MAX]."
	if (dive_storey)
		. += " <b>She is [-dive_storey] storey\s under the surface, in [sea_zone_name(sea_zone_for_storey(dive_storey))].</b>"
		if (!dived)
			. += " <b>She lies on the bottom.</b>"
	else if (dived)
		. += " <b>She is dived.</b>"

// The DIVE page of her helm displays (hull_mfd.dm): her trim, air bank,
// rating and depth, and why she cannot dive or surface just now.
/// Returns the DIVE display reading of the hull as a list.
/datum/hull_ledger/proc/dive_reading()
	var/datum/craft_body/built/B = craft ? craft.body : null
	var/obj/structure/hull_dive_station/S = dive_station()
	var/list/R = list(
		"dived" = dived,
		"station" = !!S,
		"powered" = S ? S.has_power() : FALSE,
		"ballast" = ballast(),
		"tiles" = tiles,
		"rating" = sea_zone_name(dive_rating),
		"deep_rated" = dive_rating >= SEA_ZONE_DEEP,
		"plates" = dive_plates,
		"plates_needed" = plates_needed(),
		"air_bank" = air_bank,
		"air_max" = HULL_AIR_BANK_MAX,
		"blow_cost" = blow_cost(),
		"fill" = round(fill(), 0.01),
		"dive_fill" = HULL_DIVE_MAX_FILL,
		"founder_fill" = HULL_DIVE_FOUNDER_FILL,
		"holes" = holes,
		"lost_trim" = depth_disabled && !dived)
	// The water under her: where she lies when dived, else straight below.
	var/zone = 0
	if (istype(B) && B.placed())
		var/turf/at = depth_reference_cell(B)
		if (dive_storey) // hull_sea_storeys.dm: her storey's water
			zone = sea_zone_for_storey(dive_storey)
		else if (at && dived)
			zone = sea_zone_of(at)
		else if (at && sea_layer_z())
			zone = sea_zone_of(locate(at.x, at.y, sea_layer_z()))
	R["zone"] = zone ? sea_zone_name(zone) : null
	R["storey"] = dive_storey
	R["too_deep"] = zone > dive_rating
	var/list/rooms = list()
	if (dived)
		pressure_scan()
		for (var/key in pressure_rooms)
			var/now = pressure_air ? pressure_air[key] : null
			rooms += list(isnum(now) ? round(now, 0.1) : 0)
	R["rooms"] = rooms
	R["room_max"] = HULL_PRESSURE_CELL_BREATHS
	var/list/open = (istype(B) && B.placed() && !dived) ? unsealed_spot() : null
	R["unsealed"] = open ? sub_storey_spot_text(open) : null
	R["refusal"] = dived ? surface_refusal() : dive_refusal()
	return R

// ---------------------------------------------------------------- fittings

/obj/structure/hull_ballast
	name = "ballast tank"
	desc = "A steel tank that floods to take a hull down and is blown dry with compressed air to bring her up. Built on a commissioned hull's deck, each tank trims 40 tiles of her."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "ballast"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE

/obj/structure/hull_ballast/examine(mob/user)
	. = ..()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	if (L && L.craft)
		to_chat(user, SPAN_NOTICE("Aboard the [L.craft.name]: her tanks trim [L.ballast()] of her [L.tiles] tiles of hull."))
	else
		to_chat(user, SPAN_NOTICE("It trims nothing here. Build it on the deck of a commissioned hull."))

/obj/structure/hull_dive_station
	name = "diving station"
	desc = "The trim and diving board of a submarine: ballast valves, depth gauges and the air bank's controls. Built on a commissioned hull's deck, it dives and surfaces her. Cabled to power, it refills her air bank under water."
	icon = 'icons/obj/computers.dmi'
	icon_state = "sonar_screen"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE
	powerneeded = 50

/// Returns TRUE when the dive station can draw cable power.
/obj/structure/hull_dive_station/proc/has_power()
	return draw_cable_power()

/// Returns the hull ledger of the craft this station is aboard, or null.
/obj/structure/hull_dive_station/proc/ledger()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	return (L && L.craft) ? L : null

/obj/structure/hull_dive_station/examine(mob/user)
	. = ..()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		to_chat(user, SPAN_NOTICE("It serves no hull here. Build it on the deck of a commissioned hull."))
		return
	to_chat(user, SPAN_NOTICE("Aboard the [L.craft.name].[L.dive_text()]"))
	to_chat(user, SPAN_NOTICE(powersource ? "It is cabled to a power grid." : "Run a cable to it to refill her air bank under water."))

/obj/structure/hull_dive_station/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/sub_hull_plating))
		var/datum/hull_ledger/L = ledger()
		if (!L)
			to_chat(user, SPAN_WARNING("It serves no hull here."))
			return
		if (L.dive_rating >= SEA_ZONE_DEEP || L.depth_disabled)
			to_chat(user, SPAN_WARNING(L.add_plating()))
			return
		to_chat(user, SPAN_NOTICE("You start riveting the plating over her hull..."))
		if (!do_after(user, trade_time(user, HULL_DIVE_PLATING_TIME, "mechanic"), src) || QDELETED(W) || ledger() != L)
			return
		var/why = L.add_plating()
		if (why)
			to_chat(user, SPAN_WARNING(why))
			return
		qdel(W)
		to_chat(user, SPAN_NOTICE(L.dive_rating >= SEA_ZONE_DEEP ? "The [L.craft.name] is now rated for the deep." : "[L.dive_plates] of the [L.plates_needed()] sheets of plating are fitted."))
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return
		var/obj/item/stack/cable_coil/CC = W
		var/obj/structure/cable/CB = CC.place_turf(get_turf(src), user, turn(get_dir(user, src), 180))
		if (CB)
			powersource = CB
			CB.connections |= src
			to_chat(user, SPAN_NOTICE("You cable \the [src]."))
		return
	return ..()

/obj/structure/hull_dive_station/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return ..()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		to_chat(H, SPAN_WARNING("It serves no hull here. Build it on the deck of a commissioned hull."))
		return
	mfd_context_station_used(H, src) // context_mfd.dm: the context display follows a station worked
	var/choice = WWinput(H, "The [L.craft.name]:[L.dive_text()]", name, "Cancel", list("Diving displays") + L.dive_controls() + "Cancel")
	if (choice == "Cancel" || !within_reach(H, src) || H.stat != CONSCIOUS || ledger() != L)
		return
	if (choice == "Diving displays")
		var/shown = vehicle_mfd_open(H, src)
		if (shown)
			to_chat(H, SPAN_WARNING(shown))
		return
	var/why = (choice in L.dive_controls()) ? L.dive_order(choice) : null
	if (why)
		to_chat(H, SPAN_WARNING(why))

#undef HULL_BALLAST_TILES
#undef HULL_AIR_BANK_POWERED
#undef HULL_AIR_TOP_UP_BELOW
#undef HULL_DIVE_MAX_FILL
#undef HULL_DIVE_FOUNDER_FILL
#undef HULL_DIVE_PLATE_TILES
#undef HULL_DIVE_PLATING_TIME
