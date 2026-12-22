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
			// What earlier checks left up here.
			for (var/obj/O in T) // any storey: clears the fixture's tiles
				qdel(O)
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
		A.section_damage = list("fuselage" = 2, "wings" = 5)
		A.target_altitude = 3
		var/obj/structure/vehicleparts/frame/car/aircraft/first = A.components[1]
		first.blade_condition = 35
		first.canopy_cracked = TRUE
		var/wings = length(A.wing_engines())
		// What hangs in her racks and rides in her sections comes along.
		for (var/obj/structure/vehicleparts/frame/car/aircraft/rack in A.components)
			if (rack.rack_room() - rack.rack_used() >= 2)
				var/obj/item/weapon/aircraft_bomb/heavy/bomb = new(rack)
				bomb.filled = TRUE
				break
		var/fitted = aircraft_models_fitted(A)
		var/list/rec = aircraft_models_pack(A, list(pilot))
		aircraft_check(islist(rec), "[model] packs for a crossing ([islist(rec) ? "ok" : rec])")
		if (islist(rec))
			var/datum/extraction_vehicle_codec/C = new
			C.ignore_ground = TRUE
			C.allow_sky = TRUE
			var/obj/structure/vehicleparts/axis/aircraft/B = C.decode(rec, locate(10, 46, 2))
			aircraft_check(B && B.components.len == A.components.len && !!B.engine == !!A.engine, "[model] is rebuilt with all [A.components.len] frames")
			aircraft_check(B && aircraft_models_fitted(B) == fitted, "[model] keeps what is fitted and hung ([B ? aircraft_models_fitted(B) : "gone"] against [fitted], record [length(json_encode(rec))])")
			aircraft_check(B && length(B.wing_engines()) == wings, "[model] keeps her [wings] wing engines")
			aircraft_check(B && B.airframe_damage == 7 && B.target_altitude == 3, "[model] keeps airframe damage and set altitude")
			var/obj/structure/vehicleparts/frame/car/aircraft/first_back = B ? B.components[1] : null
			aircraft_check(B && B.section_damage?["wings"] == 5 && B.section_damage["fuselage"] == 2 && first_back?.blade_condition == 35 && first_back.canopy_cracked, "[model] keeps where its damage lies, blade wear and a cracked canopy")
			// An old record without the optional aircraft fields still loads.
			if (!wings)
				var/list/legacy = rec.Copy()
				legacy -= "aircraft"
				aircraft_check(C.validate(legacy), "[model] record without aircraft fields stays valid")
			aircraft_models_clear(B)
		qdel(pilot)
		aircraft_models_clear(A)
	// Refused with a reason: a grounded plane. A crate aboard travels.
	var/obj/structure/vehicleparts/axis/aircraft/G = build_light_plane(locate(12, 30, 2))
	var/obj/structure/bed/chair/drivers/gseat = G.wheel.drivingchair
	var/mob/living/human/gp = aircraft_recovery_sailor(get_turf(gseat), "modelsground")
	gseat.buckle_mob(gp)
	var/r = aircraft_models_pack(G, list(gp))
	aircraft_check(istext(r) && findtext(r, "not airborne"), "a grounded plane is refused with a reason ([r])")
	G.set_flight_state(AIRCRAFT_CRUISE)
	// A shut crate rides along whole, with what it holds.
	var/turf/crate_at = get_turf(gseat)
	for (var/obj/structure/vehicleparts/frame/CF in G.frames())
		var/turf/CT = get_turf(CF)
		if (CT != crate_at && !(locate(/obj/structure/bed) in CT) && !(locate(/obj/structure/engine) in CT) && !(locate(/obj/item) in CT))
			crate_at = CT
			break
	var/obj/structure/closet/crate/crate = new(crate_at)
	crate.name = "pilot's stores"
	new /obj/item/stack/material/steel(crate)
	crate.close()
	var/list/crate_rec = aircraft_models_pack(G, list(gp))
	aircraft_check(islist(crate_rec) && length(crate_rec["structures"]) == 1, "a shut crate aboard packs with the plane ([islist(crate_rec) ? "ok" : crate_rec])")
	if (islist(crate_rec))
		var/datum/extraction_vehicle_codec/CC = new
		var/list/crate_wire = json_decode(json_encode(crate_rec))
		aircraft_check(CC.validate(crate_wire), "the record with a crate validates")
		var/list/off_board = json_decode(json_encode(crate_rec))
		off_board["structures"][1]["dx"] = 6
		off_board["structures"][1]["dy"] = 6
		aircraft_check(!CC.validate(off_board), "a crate off the plane's tiles is refused")
		var/list/legacy_crate = crate_rec.Copy()
		legacy_crate -= "structures"
		aircraft_check(CC.validate(legacy_crate), "a record without crates still loads")
		CC.ignore_ground = TRUE
		CC.allow_sky = TRUE
		var/obj/structure/vehicleparts/axis/aircraft/GB = CC.decode(crate_wire, locate(10, 46, 2))
		var/turf/plane_was = get_turf(G)
		var/turf/plane_now = GB ? get_turf(GB) : null
		var/turf/crate_back = plane_now ? locate(plane_now.x + crate_at.x - plane_was.x, plane_now.y + crate_at.y - plane_was.y, plane_now.z) : null
		var/obj/structure/closet/crate/crate2 = crate_back ? (locate(/obj/structure/closet/crate) in crate_back) : null
		aircraft_check(crate2 && crate2.name == "pilot's stores" && (locate(/obj/item/stack/material/steel) in crate2), "the crate comes back on its own tile with its name and contents")
		aircraft_models_clear(GB)
	crate.open()
	r = aircraft_models_pack(G, list(gp))
	aircraft_check(istext(r) && findtext(r, "close"), "an open crate is refused until it is shut ([r])")
	crate.close()
	var/list/extra_crates = list()
	for (var/i in 1 to 4)
		extra_crates += new /obj/structure/closet/crate(crate_at)
	r = aircraft_models_pack(G, list(gp))
	aircraft_check(istext(r) && findtext(r, "at most 4"), "more than four crates are refused with a count ([r])")
	for (var/obj/O in extra_crates)
		qdel(O)
	qdel(crate)
	qdel(gp)
	aircraft_models_clear(G)

// The kinds of items inside her sections and whether bombs are filled, in order.
/proc/aircraft_models_fitted(obj/structure/vehicleparts/axis/A)
	var/list/kinds = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.components)
		for (var/obj/item/I in F)
			if (I == A.wheel)
				continue
			var/obj/item/weapon/aircraft_bomb/bomb = I
			kinds += "[I.type][istype(bomb) && bomb.filled ? " filled" : ""]"
	return jointext(sortList(kinds), ", ")
