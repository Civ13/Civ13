// Protected cultivation (docs/protected-cultivation.md, issue #3049).
// A crop under a glass roof keeps growing out of season, at half speed, as long
// as its climate suits it. The roof grants nothing else: no water (there is no
// rain under a roof), no soil nutrition and no growth in an unsuitable climate.
// Every roof already shelters crops from storms, because roofs make an indoor
// area; opaque roofs are unchanged. Trees and mushrooms keep their own rules.
//
// Powered cultivation also supplies light in caves and replaces unsuitable
// climate only on sheltered plots. Soil, water and pollution still apply.

/// Returns TRUE when a glass roof covers T.
/proc/greenhouse_glass_over(turf/T)
	return istype(T) && (locate(/obj/roof/glass) in T)

// TRUE when the glass roof is what lets this crop grow right now.
/// Returns TRUE when a greenhouse glass roof lets this plant grow outside its normal season.
/obj/structure/farming/plant/proc/greenhouse_extends_season()
	if (vstatic || stage > readyStageMax || istype(src, /obj/structure/farming/plant/tree))
		return FALSE
	var/turf/T = get_turf(src)
	if (!greenhouse_glass_over(T))
		return FALSE
	var/area/A = get_area(T)
	if (!A || !(A.climate in biomes))
		return FALSE
	return !(season in seasons)

/obj/structure/farming/plant/advance_stage_if_allowed(allow_stage)
	if (!wild && !vstatic && !istype(src, /obj/structure/farming/plant/tree))
		var/turf/T = get_turf(src)
		var/area/A = get_area(T)
		if (istype(A, /area/caribbean/void/caves) && !istype(src, /obj/structure/farming/plant/mushroom) && !istype(src, /obj/structure/farming/plant/mushroompsy))
			// No free daylight for young plants underground. Ripe crops
			// still age, so disconnecting equipment does not preserve them.
			if (stage >= readyStageMin)
				return ..(TRUE)
			if (!greenhouse_has_crop_light(T))
				return ..(FALSE)
		if (!allow_stage && greenhouse_controls_climate())
			allow_stage = TRUE
	if (!allow_stage && greenhouse_extends_season() && prob(50))
		allow_stage = TRUE
	return ..(allow_stage)

/obj/structure/farming/plant/farming_diagnostics(farming_skill)
	. = ..()
	if (greenhouse_controls_climate())
		. += "Powered greenhouse equipment gives this plot a suitable climate and light. It still needs water and good soil."
	else if (greenhouse_extends_season())
		. += "The glass roof keeps \the [src] growing out of season, at half speed. It still needs watering."

// Both appliances use the existing cable, bulb, and lamp lifecycle. Crops read
// the current reservation instead of asking the grid to rebuild for each tile.
/obj/structure/lamp/grow_light
	parent_type = /obj/structure/lamp/lamp_small
	name = "grow light"
	desc = "An electric cultivation lamp. Connect it to power to light plots up to three tiles away."
	brightness_color = "#e2c8ff"
	powerneeded = 3

/obj/structure/lamp/grow_light/climate_controller
	name = "greenhouse climate controller"
	desc = "An electric heater and humidistat with a status bulb. It conditions sheltered plots up to three tiles away. Crops still need daylight or a separate grow light."
	brightness_color = "#c8efdf"
	powerneeded = 6
	light_amt = 1

/// Returns TRUE when the grow light is fitted, intact and properly powered.
/obj/structure/lamp/grow_light/proc/greenhouse_has_power()
	var/obj/structure/cable/C = powersource
	return anchored && lamp_inside && !lamp_broken && C && !QDELETED(C) && C.powered && C.currentflow <= C.powerflow && C.power_consumers[src] == powerneeded && (src in C.connections) && cable_reach(C) && !smart_power_cut() && C.reservation_engines_running()

/// Returns TRUE when T is under a roof or underground and so is sheltered.
/proc/greenhouse_sheltered(turf/T)
	var/area/A = get_area(T)
	return A && !A.no_air && A.has_gravity && (istype(A, /area/caribbean/void/caves) || (locate(/obj/roof) in T))

/// Returns TRUE when T is open for greenhouse light, not blocked by dense doors, windows or covers.
/proc/greenhouse_open_tile(turf/T, climate)
	if (!T || T.density || (climate && !greenhouse_sheltered(T)))
		return FALSE
	for (var/obj/O in T)
		if (O.density && (istype(O, /obj/structure/simple_door) || istype(O, /obj/structure/window) || istype(O, /obj/structure/gate) || istype(O, /obj/covers)))
			return FALSE
	return TRUE

// Short, same-level path. Refuse a diagonal that would thread a closed corner;
// climate equipment cannot condition a plot through a wall, door or a gap in
// the roof. No flood fill or world search is needed.
/// Returns TRUE when there is a clear line of open tiles within 3 tiles from source to target.
/proc/greenhouse_clear_path(turf/source, turf/target, climate)
	if (!source || !target || source.z != target.z || get_dist(source, target) > 3)
		return FALSE
	if (!greenhouse_open_tile(source, climate))
		return FALSE
	var/turf/previous = source
	for (var/turf/T in getline(source, target, TRUE))
		if (!greenhouse_open_tile(T, climate))
			return FALSE
		if (T.x != previous.x && T.y != previous.y)
			if (!greenhouse_open_tile(locate(T.x, previous.y, T.z), climate) && !greenhouse_open_tile(locate(previous.x, T.y, T.z), climate))
				return FALSE
		previous = T
	return TRUE

/// Returns TRUE when a powered grow light with a clear path is within 3 tiles of T.
/proc/greenhouse_powered_near(turf/T, climate = FALSE)
	if (!T || (climate && !greenhouse_sheltered(T)))
		return FALSE
	for (var/obj/structure/lamp/grow_light/device in range(3, T))
		if (climate != istype(device, /obj/structure/lamp/grow_light/climate_controller))
			continue
		if (isturf(device.loc) && greenhouse_clear_path(device.loc, T, climate) && device.greenhouse_has_power())
			return TRUE
	return FALSE

/// Returns TRUE when T gets light for crops from glass overhead or a powered grow light.
/proc/greenhouse_has_crop_light(turf/T)
	var/area/A = get_area(T)
	if (!A || A.no_air || !A.has_gravity)
		return FALSE
	if (!istype(A, /area/caribbean/void/caves) && greenhouse_glass_over(T))
		return TRUE
	return greenhouse_powered_near(T)

/// Returns TRUE when a greenhouse with light and power controls the climate for this plant.
/obj/structure/farming/plant/proc/greenhouse_controls_climate()
	if (wild || vstatic || stage > readyStageMax || istype(src, /obj/structure/farming/plant/tree))
		return FALSE
	var/turf/T = get_turf(src)
	return istype(T, /turf/floor/dirt/ploughed) && greenhouse_has_crop_light(T) && greenhouse_powered_near(T, TRUE)
