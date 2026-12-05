// Every aircraft model packs for a crossing (vehicle_transfer.dm, vehicle_codec.dm):
// larger frames, wing engines with their own tanks, engineless gliders, and
// airframe state. Refusals carry a reason the pilot can act on.
/proc/aircraft_models_pack(obj/structure/vehicleparts/axis/aircraft/A, list/crew)
	A.air_crossing_asking = TRUE
	var/datum/extraction_vehicle_transfer/T = new
	T.ignore_ground = TRUE
	T.flight_crew = crew
	if (!T.capture(A, TRUE, TRUE))
		return "capture: [T.last_error]"
	var/datum/extraction_vehicle_codec/C = new
	var/list/rec = C.encode(A, T)
	return rec ? rec : "encode: [C.last_error]"

/proc/aircraft_models_clear(obj/structure/vehicleparts/axis/aircraft/A)
	if (!A)
		return
	var/list/turfs = list()
	for (var/obj/O in A.components)
		turfs |= get_turf(O)
	for (var/turf/T in turfs)
		for (var/atom/movable/M in T)
			if (M != A && !istype(M, /atom/movable/lighting_overlay))
				qdel(M)
	qdel(A)

/proc/aircraft_crossing_models_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 2)
			if (!istype(T, /turf/sky/building))
				new /turf/sky/building(T)
	for (var/model in aircraft_models())
		var/obj/structure/vehicleparts/axis/aircraft/A = build_aircraft_model(model, locate(12, 30, 2))
		aircraft_check(A, "[model] builds")
		if (!A)
			continue
		A.set_flight_state(AIRCRAFT_CRUISE)
		A.moving = TRUE
		A.currentspeed = A.speeds
		var/obj/structure/bed/chair/drivers/seat = A.wheel?.drivingchair
		var/mob/living/human/pilot = aircraft_recovery_sailor(seat ? get_turf(seat) : get_turf(A), "models[ckey(model)]")
		if (seat)
			seat.buckle_mob(pilot)
		A.add_transporting(FALSE)
		A.airframe_damage = 7
		A.target_altitude = 3
		var/wings = length(A.wing_engines())
		var/list/rec = aircraft_models_pack(A, list(pilot))
		aircraft_check(islist(rec), "[model] packs for a crossing ([islist(rec) ? "ok" : rec])")
		if (islist(rec))
			var/datum/extraction_vehicle_codec/C = new
			C.ignore_ground = TRUE
			C.allow_sky = TRUE
			var/obj/structure/vehicleparts/axis/aircraft/B = C.decode(rec, locate(10, 46, 2))
			aircraft_check(B && B.components.len == A.components.len && !!B.engine == !!A.engine, "[model] is rebuilt with all [A.components.len] frames")
			aircraft_check(B && length(B.wing_engines()) == wings, "[model] keeps her [wings] wing engines")
			aircraft_check(B && B.airframe_damage == 7 && B.target_altitude == 3, "[model] keeps airframe damage and set altitude")
			// An old record without the optional aircraft fields still loads.
			if (!wings)
				var/list/legacy = rec.Copy()
				legacy -= "aircraft"
				aircraft_check(C.validate(legacy), "[model] record without aircraft fields stays valid")
			aircraft_models_clear(B)
		qdel(pilot)
		aircraft_models_clear(A)
	// Still refused, with a reason: a grounded plane, and a crate aboard.
	var/obj/structure/vehicleparts/axis/aircraft/G = build_light_plane(locate(12, 30, 2))
	var/obj/structure/bed/chair/drivers/gseat = G.wheel.drivingchair
	var/mob/living/human/gp = aircraft_recovery_sailor(get_turf(gseat), "modelsground")
	gseat.buckle_mob(gp)
	var/r = aircraft_models_pack(G, list(gp))
	aircraft_check(istext(r) && findtext(r, "not airborne"), "a grounded plane is refused with a reason ([r])")
	G.set_flight_state(AIRCRAFT_CRUISE)
	var/obj/structure/closet/crate/crate = new(get_turf(gseat))
	r = aircraft_models_pack(G, list(gp))
	aircraft_check(istext(r) && findtext(r, "/obj/structure/closet/crate"), "a crate aboard is still refused by name ([r])")
	qdel(crate)
	qdel(gp)
	aircraft_models_clear(G)
