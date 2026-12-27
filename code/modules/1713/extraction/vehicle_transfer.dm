// Most crates and closets that ride one crossing vehicle.
#define EXTRACTION_VEHICLE_STRUCTURES 4
// Most crates, closets, fittings (shell racks, radios, lamps) and loose things
// the boot cargo cannot hold (ammunition belts) together.
#define EXTRACTION_VEHICLE_FITTINGS 16
// Most turrets on one crossing vehicle.
#define EXTRACTION_VEHICLE_TURRETS 2

// Most bombs, pods, kits and guns fitted into an aircraft's sections.
#define EXTRACTION_AIRCRAFT_FITTED 48

// Physical relocation foundation. Account ownership/garage persistence must
// commit separately before invoking this helper; it never credits an account.
// Footprint radius around the axis: 11x11 tiles fit 5x5 land vehicles/buses/trucks, 17x17 fit the larger aircraft.
/proc/extraction_vehicle_reach(obj/structure/vehicleparts/axis/A)
	return (istype(A, /obj/structure/vehicleparts/axis/aircraft) || istype(A, /obj/structure/vehicleparts/axis/ship)) ? 8 : 5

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
	// Turrets aboard a crossing vehicle and the crew seats fitted to them,
	// carried as one record each with the guns mounted in them (vehicle_turrets.dm).
	var/list/turrets = list()
	var/list/turret_seats = list()
	var/list/turret_record
	// What an aircraft carries inside her sections (racks, bays, the nose gun),
	// each a generic travel record of its own.
	var/list/fitted = list()
	var/list/fitted_record
	var/ignore_ground = FALSE
	// Streamed ground (ground_vehicles.dm) writes a vehicle down where it stands, driven or not. What lies in it
	// belongs to the tiles: only the parts the codec given here takes are the vehicle.
	var/datum/extraction_vehicle_codec/in_place
	var/include_wiring = FALSE
	// Packed as deck cargo on a crossing ship: stopped, unmanned, and allows heavy/ship/glider/turrets/crates.
	var/deck_cargo = FALSE
	// Occupants of a stopped ground vehicle held for a region crossing.
	var/tmp/list/ground_crew
	// Transient snapshot of an aircraft held in place for region travel.
	var/tmp/list/flight_crew
	persistence_runtime_var(key)
		if (key in list("axis", "origin", "parts", "locations", "tiles", "consumed", "last_error", "cargo", "cargo_record", "with_cargo", "cargo_roster", "structures", "structure_record", "turrets", "turret_seats", "turret_record", "fitted", "fitted_record", "ignore_ground", "in_place", "include_wiring", "deck_cargo", "ground_crew", "flight_crew")) return TRUE
		return ..()
	proc/clear_cargo_snapshot()
		cargo_record = null
		cargo_roster = null
		structure_record = null
		turret_record = null
		fitted_record = null
	proc/fail(message)
		last_error = message
		return FALSE
	proc/allowed(atom/movable/O)
		if (include_wiring && vehicle_crossing_wire_kind(O.type)) return TRUE
		return istype(O, /obj/structure/vehicleparts) || istype(O, /obj/structure/engine/internal) || istype(O, /obj/structure/engine/external/steam) || istype(O, /obj/structure/heatsource) || istype(O, /obj/structure/bed/chair) || istype(O, /obj/structure/table/carboot) || istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) || istype(O, /obj/effect/pseudovehicle) || istype(O, /obj/structure/emergency_lights) || istype(O, /obj/structure/vehicle_stairs) || istype(O, /obj/structure/vehicle_lever_board) || istype(O, /obj/structure/vehicle_joint)
	proc/linked(atom/movable/O, obj/structure/vehicleparts/axis/A)
		if ((O in cargo) || (O in structures) || (O in turrets) || (O in turret_seats)) return TRUE
		if (include_wiring && vehicle_crossing_wire_kind(O.type))
			return vehicle_crossing_wire_owned(O, A) || fail("[O.name] is not wired entirely aboard this vehicle")
		if (istype(O, /obj/structure/vehicleparts/frame) && O:axis != A) return fail("Frame belongs to another controller")
		if (istype(O, /obj/structure/vehicleparts/movement) && O:axis != A) return FALSE
		if (istype(O, /obj/structure/vehicleparts/license_plate) && O:axis != A) return FALSE
		if (istype(O, /obj/structure/emergency_lights) && O:control && O:control:axis != A) return fail("Emergency lights belong to another vehicle")
		if (istype(O, /obj/structure/vehicle_joint))
			var/obj/structure/vehicle_joint/J = O
			if (!J.is_stowed()) return fail("Stow \the [J] first")
		if (istype(O, /obj/effect/pseudovehicle) && O:link != A) return FALSE
		if (istype(O, /obj/structure/vehicleparts/shipwheel) && O:ship != A) return fail("[O.name] steers another ship")
		if ((istype(O, /obj/structure/vehicleparts/sub_station) || istype(O, /obj/structure/vehicleparts/sub_fitting)) && O:boat() != A) return fail("[O.name] belongs to another submarine")
		var/list/extra = extraction_vehicle_extra_engines(A)
		if ((istype(O, /obj/structure/engine/internal) || istype(O, /obj/structure/engine/external/steam)) && O != A.engine && !(O in extra)) return fail("Engine [O] belongs to another vehicle")
		if (istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) && O != A.engine?.fueltank)
			var/own = FALSE
			for (var/obj/structure/engine/internal/E in extra)
				if (E.fueltank == O) own = TRUE
			if (!own) return fail("Fuel tank [O] is not fitted to this vehicle")
		var/list/crew = flight_crew || ground_crew
		if (istype(O, /obj/structure/bed/chair) && O:buckled_mob && !in_place && (!crew || !(O:buckled_mob in crew))) return FALSE
		for (var/atom/movable/child in O.contents)
			if (extraction_light_drawing(child)) continue
			// A mast standing on deck keeps its sail rolled inside it.
			if (istype(O, /obj/structure/vehicleparts/movement/sail) && child == O:sails && (O in A.masts)) continue
			// Built-in seat equipment (commander periscope, mounted seat MG) travels with its seat.
			if (istype(O, /obj/structure/bed/chair/commander) && child == O:periscope) continue
			if (istype(O, /obj/structure/bed/chair/mgunner) && child == O:mg)
				var/obj/item/weapon/gun/projectile/MG = child
				if (!in_place && istype(MG) && (MG.ammo_magazine || MG.chambered || length(MG.loaded)))
					return fail("Unload \the [MG] first")
				continue
			var/connected_wheel = istype(child, /obj/structure/vehicleparts/movement) && ((child in A.wheels) || (child in A.masts)) && child:axis == A && child:connected == O
			if (istype(O, /obj/structure/vehicleparts/frame/car/aircraft) && istype(child, /obj/item) && child != A.wheel) continue
			if (child != A && child != A.wheel && !connected_wheel) return fail("Unexpected contained [child.type] in [O.type]")
			for (var/atom/movable/nested in child.contents)
				// A mast keeps its sail rolled inside it.
				if (istype(child, /obj/structure/vehicleparts/movement/sail) && nested == child:sails) continue
				if (!extraction_light_drawing(nested)) return fail("Unexpected nested [nested.type] in [child.type]")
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
		turrets.Cut()
		turret_seats.Cut()
		fitted.Cut()
		clear_cargo_snapshot()
		with_cargo = include_cargo
		if (A?.key_service_busy) return fail("Vehicle key service is reserved")
		if (!A) return fail("No vehicle")
		var/air = istype(A, /obj/structure/vehicleparts/axis/aircraft)
		var/ship = istype(A, /obj/structure/vehicleparts/axis/ship)
		var/big = air || ship
		var/reach = extraction_vehicle_reach(A)
		if (!extraction_vehicle_axis_path(A.type)) return fail("only cars, trucks, buses, rovers, tanks, aircraft and frame ships can be carried, not this [A.vehicle_type]: it cannot cross yet")
		// Tanks and armoured cars travel only by crossing a border or as ship deck cargo, never into storage.
		if (istype(A, /obj/structure/vehicleparts/axis/heavy) && !ground_crew && !in_place && !deck_cargo) return fail("tanks and armoured vehicles cannot be stored")
		// Frame ships cross the sea or ride as ship deck cargo; a boathouse keeps them (boathouse.dm).
		if (ship && !ground_crew && !deck_cargo) return fail("ships cannot be stored here; use a boathouse")
		if (istype(A, /obj/structure/vehicleparts/axis/ship/submarine))
			var/obj/structure/vehicleparts/axis/ship/submarine/sub = A
			if (sub.submerged) return fail("surface first")
			if (sub.floodlights) return fail("put her floodlights out first")
		if (A.transforming_vehicle) return fail("the vehicle is being rebuilt")
		// A glider flies and a sailing ship sails without an engine.
		if (!A.engine && !(air && (flight_crew || deck_cargo)) && !ship) return fail("the vehicle has no engine")
		if (!A.components.len) return fail("the vehicle has no frame")
		if (A.components.len > (big ? 96 : (in_place ? 36 : 25))) return fail("the vehicle has too many parts ([A.components.len], at most [big ? 96 : 25])")
		if (flight_crew)
			var/obj/structure/vehicleparts/axis/aircraft/plane = A
			if (!istype(plane)) return fail("only aircraft can fly across")
			if (!plane.airborne()) return fail("she is not airborne")
			if (!plane.air_crossing_asking) return fail("no crossing was asked for")
			if (!(plane.driver in flight_crew)) return fail("the pilot is not aboard")
		else if (!in_place)
			if (A.moving || A.currentspeed || A.movement_processes) return fail("the vehicle is still moving")
			if (ground_crew)
				if (!(A.ground_crossing_kind() || ship) || !A.ground_edge_asking || !(A.crossing_driver() in ground_crew)) return fail("the driver left the wheel")
			else if (A.driver || A.engine?.on)
				return fail("stop the engine and leave the driving seat first")
		origin = get_turf(A)
		if (!origin) return fail("the vehicle is not on the map")
		for (var/atom/movable/component in A.components)
			var/turf/T = get_turf(component)
			if (!T || component.loc != T || T.z != origin.z || abs(T.x-origin.x) > reach || abs(T.y-origin.y) > reach || (T in tiles)) return fail("the vehicle is too big or its frame is broken (at most [reach * 2 + 1]x[reach * 2 + 1] tiles)")
			tiles += T
		var/list/crew = flight_crew || ground_crew
		// What the boot cargo already holds, so a crossing sends the rest whole.
		var/list/cargo_members = list()
		for (var/mob/living/human/H in crew)
			if (!(H.loc in tiles) || (ground_crew && !H.travel_held()))
				return fail(flight_crew ? "A member of the crew left the aircraft" : "A member of the crew left the vehicle")
		for (var/turf/T in tiles)
			for (var/atom/movable/O in T) // any storey: the vehicle is stored with every deck
				if (crew && (O in crew)) continue
				if (extraction_light_drawing(O) || (ignore_ground && vehicle_storage_ground(O))) continue
				if (in_place)
					if (!allowed(O) || !in_place.supported(O.type) || !linked(O, A)) continue
					parts += O
					locations[O] = T
					continue
				if (include_wiring && istype(O, /obj/item/connector) && O.anchored)
					return fail("Unsupported installed connector [O.type]")
				// Loose items anywhere on the footprint ride as cargo, boot table or not.
				if (!allowed(O) && with_cargo && istype(O, /obj/item))
					// What the boot cargo cannot hold still crosses as a whole travel record.
					if ((ground_crew || flight_crew || deck_cargo) && !extraction_vehicle_cargo_carries(O, cargo_members))
						if (structures.len >= EXTRACTION_VEHICLE_FITTINGS) return fail("too many racks, crates and fittings aboard; take \the [O] off first")
						structures += O
					else
						cargo += O
				if (istype(O, /obj/structure/turret))
					var/obj/structure/turret/U = O
					// A crossing takes a turret whole: its guns, their loads and its seats.
					if (!with_cargo || !(ground_crew || flight_crew || deck_cargo)) return fail("Unsupported footprint atom [O.type]: \the [O] cannot travel on the vehicle, unload it first")
					if (!extraction_turret_on(U, A)) return fail("\the [O] is not fitted to this vehicle")
					if (turrets.len >= EXTRACTION_VEHICLE_TURRETS) return fail("at most [EXTRACTION_VEHICLE_TURRETS] turrets can travel aboard")
					turrets += U
				else if (extraction_turret_of_seat(O))
					var/obj/structure/turret/seat_turret = extraction_turret_of_seat(O)
					if (!(get_turf(seat_turret) in tiles) || get_turf(O) != get_turf(seat_turret)) return fail("\the [O] has come away from its turret")
					if (O:buckled_mob && (!crew || !(O:buckled_mob in crew))) return fail("[O:buckled_mob] is sitting in \the [O]")
					turret_seats += O
				else if (extraction_vehicle_fitting_path(O.type) && !(include_wiring && vehicle_crossing_wire_kind(O.type)))
					// Shell racks, radios and lamps ride whole, with what they hold.
					if (!with_cargo || !(ground_crew || flight_crew || deck_cargo)) return fail("Unsupported footprint atom [O.type]: \the [O] cannot travel on the vehicle, unload it first")
					if (structures.len >= EXTRACTION_VEHICLE_FITTINGS) return fail("too many racks, crates and fittings aboard; take \the [O] off first")
					structures += O
				if (istype(O, /obj/structure/closet))
					var/obj/structure/closet/box = O
					// A crossing takes standing crates and closets whole, shut, with what they hold.
					if (!with_cargo || !(ground_crew || flight_crew || deck_cargo) || box.wall_mounted) return fail("Unsupported footprint atom [O.type]: \the [O] cannot travel on the vehicle, unload it first")
					if (box.opened) return fail("close \the [O] first")
					var/closets = 0
					for (var/obj/structure/closet/aboard in structures) closets++
					if (closets >= EXTRACTION_VEHICLE_STRUCTURES) return fail("at most [EXTRACTION_VEHICLE_STRUCTURES] crates and closets can travel aboard; unload \the [O] first")
					if (structures.len >= EXTRACTION_VEHICLE_FITTINGS) return fail("too many racks, crates and fittings aboard; take \the [O] off first")
					structures += O
				if (parts.len >= (big ? 256 : 128)) return fail("too many things aboard ([parts.len]); unload some first")
				if (!allowed(O) && !(O in cargo) && !(O in structures) && !(O in turrets) && !(O in turret_seats)) return fail("Unsupported footprint atom [O.type]: \the [O] cannot travel on the vehicle, unload it first")
				if (istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) && O != A.engine?.fueltank && !extraction_vehicle_own_extra_tank(A, O)) return fail("Unrelated part [O.type]: the spare [O.name] cannot travel, pour it into jerrycans or unload it first")
				if (!linked(O, A)) return fail(last_error ? last_error : "Unrelated part or occupied contents [O.type]")
				parts += O
				locations[O] = T
		for (var/obj/S in turret_seats)
			if (!(extraction_turret_of_seat(S) in turrets)) return fail("\the [S] has come away from its turret")
		axis = A
		var/datum/extraction_vehicle_cargo/C = new
		cargo_roster = list()
		cargo_record = C.encode(A, cargo, assign_new_ids, cargo_roster, mutate_persistence)
		if (isnull(cargo_record))
			clear_cargo_snapshot()
			return fail("Unsupported or over-capacity boot cargo[C.last_error ? ": [C.last_error]" : ""]")
		if (structures.len)
			structure_record = list()
			for (var/atom/movable/box in structures)
				var/turf/at = locations[box]
				var/entry = sea_crossing_cargo_entry(box)
				if (!islist(entry))
					clear_cargo_snapshot()
					return fail("\the [box] cannot travel: [entry]; unload some of it or take it off")
				structure_record += list(list("dx" = at.x - origin.x, "dy" = at.y - origin.y, "entry" = entry))
		if (turrets.len)
			turret_record = list()
			for (var/obj/structure/turret/U in turrets)
				var/entry = extraction_turret_entry(U, origin, crew)
				if (!islist(entry))
					clear_cargo_snapshot()
					return fail("\the [U] cannot travel: [entry]")
				turret_record += list(entry)
		fitted = fitted_items(A)
		if (fitted.len > EXTRACTION_AIRCRAFT_FITTED)
			clear_cargo_snapshot()
			return fail("at most [EXTRACTION_AIRCRAFT_FITTED] stores and fittings can travel in her racks; take some off")
		if (fitted.len)
			fitted_record = list()
			for (var/obj/item/I in fitted)
				var/entry = sea_crossing_cargo_entry(I)
				if (!islist(entry))
					clear_cargo_snapshot()
					return fail("\the [I] cannot travel: [entry]; take it off")
				fitted_record += list(list("dx" = I.loc.x - origin.x, "dy" = I.loc.y - origin.y, "entry" = entry))
		return TRUE
	// The items inside an aircraft's sections, in order.
	proc/fitted_items(obj/structure/vehicleparts/axis/A)
		. = list()
		for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.components)
			for (var/obj/item/I in F)
				if (I != A.wheel)
					. += I
	proc/current()
		if (axis?.key_service_busy) return FALSE
		if (ground_crew || flight_crew) return FALSE
		if (!axis || consumed || !axis.engine || get_turf(axis) != origin || axis.moving || axis.currentspeed || axis.movement_processes || axis.transforming_vehicle || axis.driver || axis.engine.on) return FALSE
		var/list/fitted_now = fitted_items(axis)
		if (fitted_now.len != fitted.len || length(fitted_now & fitted) != fitted.len) return FALSE
		var/count = 0
		for (var/turf/T in tiles)
			for (var/atom/movable/O in T) // any storey: nothing foreign may be over the vehicle either
				if (extraction_light_drawing(O) || (ignore_ground && vehicle_storage_ground(O))) continue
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
			for (var/atom/movable/O in target) // any storey: it arrives with every deck, so the whole tile must be clear
				if (!extraction_light_drawing(O)) return null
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

/// Returns TRUE when A only draws a tile's light: the shade, or the full light of a map that is always bright.
/proc/extraction_light_drawing(atom/movable/A)
	return istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright)

/// TRUE when fuel tank T is fitted to one of A's extra (wing) engines.
/proc/extraction_vehicle_own_extra_tank(obj/structure/vehicleparts/axis/A, obj/T)
	for (var/obj/structure/engine/internal/E in extraction_vehicle_extra_engines(A))
		if (E.fueltank == T) return TRUE
	return FALSE

#undef EXTRACTION_VEHICLE_STRUCTURES
#undef EXTRACTION_VEHICLE_FITTINGS
#undef EXTRACTION_AIRCRAFT_FITTED
#undef EXTRACTION_VEHICLE_TURRETS
