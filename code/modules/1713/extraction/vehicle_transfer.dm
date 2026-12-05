// Most crates and closets that ride one crossing vehicle.
#define EXTRACTION_VEHICLE_STRUCTURES 4

// Physical relocation foundation. Account ownership/garage persistence must
// commit separately before invoking this helper; it never credits an account.
// Footprint radius around the axis: 7x7 tiles fit cars, 13x13 fit the larger aircraft.
/proc/extraction_vehicle_reach(obj/structure/vehicleparts/axis/A)
	return istype(A, /obj/structure/vehicleparts/axis/aircraft) ? 6 : 3

// Extra engines aboard (an aircraft's wing engines), carried with their tanks.
/proc/extraction_vehicle_extra_engines(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/axis/aircraft/plane = A
	return istype(plane) ? plane.wing_engines() : list()

/datum/extraction_vehicle_transfer
	var/obj/structure/vehicleparts/axis/axis
	var/turf/origin
	var/list/parts = list()
	var/list/locations = list()
	var/list/tiles = list()
	var/consumed = FALSE
	var/last_error
	var/list/cargo = list()
	var/list/cargo_record
	var/with_cargo = FALSE
	var/list/cargo_roster
	// Crates and closets riding a crossing vehicle, kept whole with what they
	// hold as generic travel records (region_travel_generic.dm).
	var/list/structures = list()
	var/list/structure_record
	var/ignore_ground = FALSE
	var/include_wiring = FALSE
	// Occupants of a stopped ground vehicle held for a region crossing.
	var/tmp/list/ground_crew
	// Transient snapshot of an aircraft held in place for region travel.
	var/tmp/list/flight_crew
	persistence_runtime_var(key)
		if (key in list("axis", "origin", "parts", "locations", "tiles", "consumed", "last_error", "cargo", "cargo_record", "with_cargo", "cargo_roster", "structures", "structure_record", "ignore_ground", "include_wiring", "ground_crew", "flight_crew")) return TRUE
		return ..()
	proc/clear_cargo_snapshot()
		cargo_record = null
		cargo_roster = null
		structure_record = null
	proc/fail(message)
		last_error = message
		return FALSE
	proc/allowed(atom/movable/O)
		if (include_wiring && vehicle_crossing_wire_kind(O.type)) return TRUE
		return istype(O, /obj/structure/vehicleparts) || istype(O, /obj/structure/engine/internal) || istype(O, /obj/structure/engine/external/steam) || istype(O, /obj/structure/heatsource) || istype(O, /obj/structure/bed/chair) || istype(O, /obj/structure/table/carboot) || istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) || istype(O, /obj/effect/pseudovehicle)
	proc/linked(atom/movable/O, obj/structure/vehicleparts/axis/A)
		if ((O in cargo) || (O in structures)) return TRUE
		if (include_wiring && vehicle_crossing_wire_kind(O.type))
			return vehicle_crossing_wire_owned(O, A) || fail("[O.name] is not wired entirely aboard this vehicle")
		if (istype(O, /obj/structure/vehicleparts/frame) && O:axis != A) return fail("Frame belongs to another controller")
		if (istype(O, /obj/structure/vehicleparts/movement) && O:axis != A) return FALSE
		if (istype(O, /obj/structure/vehicleparts/license_plate) && O:axis != A) return FALSE
		if (istype(O, /obj/effect/pseudovehicle) && O:link != A) return FALSE
		var/list/extra = extraction_vehicle_extra_engines(A)
		if ((istype(O, /obj/structure/engine/internal) || istype(O, /obj/structure/engine/external/steam)) && O != A.engine && !(O in extra)) return fail("Engine [O] belongs to another vehicle")
		if (istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) && O != A.engine?.fueltank)
			var/own = FALSE
			for (var/obj/structure/engine/internal/E in extra)
				if (E.fueltank == O) own = TRUE
			if (!own) return fail("Fuel tank [O] is not fitted to this vehicle")
		var/list/crew = flight_crew || ground_crew
		if (istype(O, /obj/structure/bed/chair) && O:buckled_mob && (!crew || !(O:buckled_mob in crew))) return FALSE
		for (var/atom/movable/child in O.contents)
			if (istype(child, /atom/movable/lighting_overlay)) continue
			var/connected_wheel = istype(child, /obj/structure/vehicleparts/movement) && (child in A.wheels) && child:axis == A && child:connected == O
			if (child != A && child != A.wheel && !connected_wheel) return fail("Unexpected contained [child.type] in [O.type]")
			for (var/atom/movable/nested in child.contents)
				if (!istype(nested, /atom/movable/lighting_overlay)) return fail("Unexpected nested [nested.type] in [child.type]")
		return TRUE
	// Ordinary capture validates existing identity. Initial codec acquisition opts
	// into the legacy issuance path; its atomic issuance boundary remains deferred.
	proc/capture(obj/structure/vehicleparts/axis/A, include_cargo = FALSE, assign_new_ids = FALSE, mutate_persistence = FALSE)
		last_error = null
		axis = null
		parts.Cut()
		locations.Cut()
		tiles.Cut()
		consumed = FALSE
		cargo.Cut()
		structures.Cut()
		clear_cargo_snapshot()
		with_cargo = include_cargo
		if (A?.key_service_busy) return fail("Vehicle key service is reserved")
		if (!A) return fail("No vehicle")
		var/air = istype(A, /obj/structure/vehicleparts/axis/aircraft)
		var/reach = extraction_vehicle_reach(A)
		if (A.vehicle_type != "car") return fail("only cars, trucks, buses, rovers and aircraft can be carried, not this [A.vehicle_type]: it cannot cross yet")
		if (A.transforming_vehicle) return fail("the vehicle is being rebuilt")
		// A glider flies without an engine: aircraft may have none.
		if (!A.engine && !(air && flight_crew)) return fail("the vehicle has no engine")
		if (!A.components.len) return fail("the vehicle has no frame")
		if (A.components.len > (air ? 64 : 16)) return fail("the vehicle has too many parts ([A.components.len], at most [air ? 64 : 16])")
		if (flight_crew)
			var/obj/structure/vehicleparts/axis/aircraft/plane = A
			if (!istype(plane)) return fail("only aircraft can fly across")
			if (!plane.airborne()) return fail("she is not airborne")
			if (!plane.air_crossing_asking) return fail("no crossing was asked for")
			if (!(plane.driver in flight_crew)) return fail("the pilot is not aboard")
		else
			if (A.moving || A.currentspeed || A.movement_processes) return fail("the vehicle is still moving")
			if (ground_crew)
				if (!A.ground_crossing_kind() || !A.ground_edge_asking || !(A.driver in ground_crew)) return fail("the driver left the wheel")
			else if (A.driver || A.engine.on)
				return fail("stop the engine and leave the driving seat first")
		origin = get_turf(A)
		if (!origin) return fail("the vehicle is not on the map")
		for (var/atom/movable/component in A.components)
			var/turf/T = get_turf(component)
			if (!T || component.loc != T || T.z != origin.z || abs(T.x-origin.x) > reach || abs(T.y-origin.y) > reach || (T in tiles)) return fail("the vehicle is too big or its frame is broken (at most [reach * 2 + 1]x[reach * 2 + 1] tiles)")
			tiles += T
		var/list/crew = flight_crew || ground_crew
		for (var/mob/living/human/H in crew)
			if (!(H.loc in tiles) || (ground_crew && !H.travel_held()))
				return fail(flight_crew ? "A member of the crew left the aircraft" : "A member of the crew left the vehicle")
		for (var/turf/T in tiles)
			for (var/atom/movable/O in T)
				if (crew && (O in crew)) continue
				if (istype(O, /atom/movable/lighting_overlay) || (ignore_ground && vehicle_storage_ground(O))) continue
				if (include_wiring && istype(O, /obj/item/connector) && O.anchored)
					return fail("Unsupported installed connector [O.type]")
				// Loose items anywhere on the footprint ride as cargo, boot table or not.
				if (!allowed(O) && with_cargo && istype(O, /obj/item)) cargo += O
				if (istype(O, /obj/structure/closet))
					var/obj/structure/closet/box = O
					// A crossing takes standing crates and closets whole, shut, with what they hold.
					if (!with_cargo || !(ground_crew || flight_crew) || box.wall_mounted) return fail("Unsupported footprint atom [O.type]: \the [O] cannot travel on the vehicle, unload it first")
					if (box.opened) return fail("close \the [O] first")
					if (structures.len >= EXTRACTION_VEHICLE_STRUCTURES) return fail("at most [EXTRACTION_VEHICLE_STRUCTURES] crates and closets can travel aboard; unload \the [O] first")
					structures += O
				if (parts.len >= (air ? 256 : 96)) return fail("too many things aboard ([parts.len]); unload some first")
				if (!allowed(O) && !(O in cargo) && !(O in structures)) return fail("Unsupported footprint atom [O.type]: \the [O] cannot travel on the vehicle, unload it first")
				if (istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) && O != A.engine?.fueltank && !extraction_vehicle_own_extra_tank(A, O)) return fail("Unrelated part [O.type]: the spare [O.name] cannot travel, pour it into jerrycans or unload it first")
				if (!linked(O, A)) return fail(last_error ? last_error : "Unrelated part or occupied contents [O.type]")
				parts += O
				locations[O] = T
		axis = A
		var/datum/extraction_vehicle_cargo/C = new
		cargo_roster = list()
		cargo_record = C.encode(A, cargo, assign_new_ids, cargo_roster, mutate_persistence)
		if (isnull(cargo_record))
			clear_cargo_snapshot()
			return fail("Unsupported or over-capacity boot cargo[C.last_error ? ": [C.last_error]" : ""]")
		if (structures.len)
			structure_record = list()
			for (var/obj/structure/closet/box in structures)
				var/turf/at = locations[box]
				var/entry = sea_crossing_cargo_entry(box)
				if (!islist(entry))
					clear_cargo_snapshot()
					return fail("\the [box] cannot travel: [entry]; unload some of it or take it off")
				structure_record += list(list("dx" = at.x - origin.x, "dy" = at.y - origin.y, "entry" = entry))
		return TRUE
	proc/current()
		if (axis?.key_service_busy) return FALSE
		if (ground_crew || flight_crew) return FALSE
		if (!axis || consumed || !axis.engine || get_turf(axis) != origin || axis.moving || axis.currentspeed || axis.movement_processes || axis.transforming_vehicle || axis.driver || axis.engine.on) return FALSE
		var/count = 0
		for (var/turf/T in tiles)
			for (var/atom/movable/O in T)
				if (istype(O, /atom/movable/lighting_overlay) || (ignore_ground && vehicle_storage_ground(O))) continue
				if (!(O in parts) || locations[O] != T || !linked(O, axis)) return FALSE
				count++
		var/datum/extraction_vehicle_cargo/C = new
		var/list/live_roster = list()
		var/list/current_cargo = C.encode(axis, cargo, FALSE, live_roster, FALSE)
		return count == parts.len && !isnull(current_cargo) && C.same_roster(cargo_roster, live_roster) && json_encode(current_cargo) == json_encode(cargo_record)
	proc/destination_tiles(turf/destination)
		if (!destination || !current()) return null
		var/list/targets = list()
		for (var/turf/T in tiles)
			var/turf/target = locate(destination.x + T.x-origin.x, destination.y + T.y-origin.y, destination.z)
			if (!istype(target, /turf/floor) || target.density || (target in tiles)) return null
			for (var/atom/movable/O in target)
				if (!istype(O, /atom/movable/lighting_overlay)) return null
			targets[T] = target
		return targets
	proc/relocate(turf/destination)
		var/list/targets = destination_tiles(destination)
		if (!targets || axis?.key_service_busy) return FALSE
		// No waits or constructors after preflight. Keep the actual engine, tank,
		// damage, seats and nested steering/controller objects in the same graph.
		consumed = TRUE
		clear_cargo_snapshot()
		axis.transporting.Cut()
		axis.matrix_current_locs.Cut()
		for (var/atom/movable/O in parts) O.forceMove(targets[locations[O]])
		axis.check_corners()
		axis.check_matrix()
		return TRUE
	Destroy()
		clear_cargo_snapshot()
		return ..()

/// TRUE when fuel tank T is fitted to one of A's extra (wing) engines.
/proc/extraction_vehicle_own_extra_tank(obj/structure/vehicleparts/axis/A, obj/T)
	for (var/obj/structure/engine/internal/E in extraction_vehicle_extra_engines(A))
		if (E.fueltank == T) return TRUE
	return FALSE

#undef EXTRACTION_VEHICLE_STRUCTURES
