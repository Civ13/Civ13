// The carrier's elevators when her hangar deck is a storey under her flight
// deck (vessel_lower_storeys.dm).
//
// With the hangar on a level of its own, an elevator moves its load to the
// same tiles one level down or up (carrier.dm). With the hangar as a storey
// the platform stays on the flight deck's tiles:
//   - crew, loose cargo and movable gear on the platform change storey where
//     they stand: down from the flight deck, or up from the hangar;
//   - an aircraft is struck below: it leaves the flight deck and is kept in
//     the hangar on the elevator's books, as a garage keeps a car
//     (vehicle_storage.dm), until either lever brings it back up onto the
//     platform, where it stood and facing as it did. Each elevator strikes
//     CARRIER_STRUCK_BELOW aircraft below. The record is kept by the lever
//     on the flight deck, so it is saved and sails with her, and is lost
//     with her if she sinks.
// The flight-deck lever lowers what stands on the platform; with nothing on
// it, it brings a struck-below aircraft up. The hangar lever raises who and
// what stands on the platform below; with nothing there, it brings an
// aircraft up.
// ============================================================

// How many aircraft one elevator strikes below.
#define CARRIER_STRUCK_BELOW 3

/obj/structure/vessel_lever/elevator
	// One JSON vehicle record per aircraft struck below by this elevator; saved with the lever on the flight deck.
	var/list/stored_vehicles = list()

/obj/structure/vessel_lever/elevator/after_load()
	..()
	if (!islist(stored_vehicles))
		stored_vehicles = list()

/// Returns her hangar deck when it is a storey under her flight deck, or null when it lies on a level of its own.
/obj/structure/vessel_lever/elevator/proc/storey_hangar()
	var/datum/vessel/V = ship()
	return V ? V.lower_storey_level() : null

/// Returns TRUE when this lever lowers the platform (it stands on the flight deck), FALSE when it raises it.
/obj/structure/vessel_lever/elevator/proc/lowers()
	if (storey_hangar())
		return storey_fitting >= 0
	return istype(get_turf(src), /turf/floor/plating/carrier_deck)

/// Returns the lever of this elevator that stands on the flight deck: the one that keeps its books.
/obj/structure/vessel_lever/elevator/proc/deck_lever()
	if (storey_fitting >= 0)
		return src
	for (var/obj/structure/vessel_lever/elevator/E in get_turf(src))
		if (E.storey_fitting >= 0 && !QDELETED(E))
			return E
	return null

/// Returns the names of the aircraft this elevator has struck below.
/obj/structure/vessel_lever/elevator/proc/struck_below_names()
	var/obj/structure/vessel_lever/elevator/E = deck_lever()
	return E ? vehicle_storage_names(E.stored_vehicles) : list()

/// Returns what to tell someone looking at this lever about the aircraft its elevator has struck below, or null on a carrier whose hangar is a level of its own.
/obj/structure/vessel_lever/elevator/proc/struck_below_text()
	if (!storey_hangar())
		return null
	var/list/names = struck_below_names()
	if (!names.len)
		return "No aircraft are struck below ([CARRIER_STRUCK_BELOW] spaces). An aircraft parked on the platform goes below when the lever on the flight deck is pulled."
	return "Struck below ([names.len]/[CARRIER_STRUCK_BELOW]): [english_list(names)]. Pull the lever with the platform clear to bring one up."

/// Returns the tile the stored positions of this elevator's aircraft are counted from: one south-west of the platform tiles.
/proc/carrier_platform_origin(list/tiles)
	var/turf/first = tiles[1]
	var/x = first.x
	var/y = first.y
	for (var/turf/T in tiles)
		x = min(x, T.x)
		y = min(y, T.y)
	return locate(x - 1, y - 1, first.z)

/// Returns why something of the flight deck stands in the way on platform tile T, or null when it is clear there.
/proc/carrier_platform_deck_blocker(turf/T)
	if (T.density)
		return T
	for (var/atom/movable/M in T)
		if (M.loc != T || QDELETED(M) || vessel_storey_apart(M))
			continue
		if (istype(M, /obj/structure/vehicleparts/frame))
			return M
		if (M.density && (ismob(M) || istype(M, /obj/structure) || istype(M, /obj/machinery) || istype(M, /obj/covers)))
			return M
	return null

// Runs the elevator of a carrier whose hangar is a storey. Returns null when
// done, else the reason it stayed.
/// Runs the elevator for user when the hangar deck is a storey under the flight deck. Returns a refusal text on failure.
/obj/structure/vessel_lever/elevator/proc/operate_storey(mob/user)
	var/datum/vessel/V = ship()
	var/datum/vessel_level/L = storey_hangar()
	if (!V || !L)
		return "There is no deck to move the platform to."
	var/list/tiles = platform()
	if (!tiles.len)
		return "The lever is not connected to a platform."
	var/down = lowers()
	var/obj/structure/vessel_lever/elevator/books = deck_lever()
	if (!books)
		return "The elevator's lever on the flight deck is gone."
	for (var/turf/T in tiles)
		if (below_deck_flood_share(T, L.storey) >= 1)
			return "The hangar is flooded: the platform will not move."
	// Who and what rides: on the flight deck going down, on the hangar deck going up.
	var/from = down ? 0 : L.storey
	var/list/aircraft = list()
	var/list/loose = list()
	for (var/turf/T in tiles)
		for (var/atom/movable/M in T)
			if (M.loc != T || QDELETED(M) || !M.craft_cargo() || vessel_storey_piece(M) || istype(M, /obj/structure/vessel_lever))
				continue
			if (istype(M, /obj/structure/vehicleparts/frame))
				// Going up, what is parked on the flight deck is only in the way (below).
				if (!down)
					continue
				var/obj/structure/vehicleparts/frame/F = M
				var/obj/structure/vehicleparts/axis/aircraft/A = F.axis
				if (!istype(A))
					return "[F.name] is not an aircraft; only aircraft, crew and cargo ride the elevator."
				aircraft |= A
				continue
			if (istype(M, /obj/structure/vehicleparts) || storey_of(M) != from)
				continue
			if (ishuman(M) || istype(M, /obj/item))
				loose += M
			else if (istype(M, /obj/structure))
				var/obj/structure/S = M
				if (!S.anchored && !S.not_movable)
					loose += S
	for (var/obj/structure/vehicleparts/axis/aircraft/A in aircraft)
		if (A.airborne() || A.moving)
			return "[A.name] must be parked before the elevator moves."
		for (var/obj/structure/vehicleparts/frame/F in A.frames())
			if (!(get_turf(F) in tiles))
				return "[A.name] is not fully on the platform."
		if (!A.key_access(user))
			return "You need the key of [A.name] to strike it below."
	if (!aircraft.len && !loose.len)
		// An empty platform fetches an aircraft from the hangar.
		if (!books.stored_vehicles.len)
			return down ? "Nothing stands on the platform, and no aircraft is struck below to bring up." : "Nothing stands on the platform down here, and no aircraft is struck below to bring up."
		return bring_up(user, books, tiles)
	if (books.stored_vehicles.len + aircraft.len > CARRIER_STRUCK_BELOW)
		return "The hangar under this elevator is full: it holds [CARRIER_STRUCK_BELOW] aircraft. Bring one up first, or use the other elevator."
	for (var/atom/movable/M in loose)
		var/turf/T = get_turf(M)
		if (down)
			var/obj/structure/loft/floor = vessel_lower_floor_at(T, L.storey)
			if (!floor || (ishuman(M) && !loft_walkable(T, M, L.storey)) || (M.density && !ishuman(M) && storey_fitting_blocks(T, L.storey)))
				return "The hangar is blocked under [M.name]."
		else
			var/atom/blocker = carrier_platform_deck_blocker(T)
			if (blocker)
				return "[capitalize("[blocker]")] is in the way of [M.name] on the flight deck."
	busy = TRUE
	var/struck = 0
	for (var/obj/structure/vehicleparts/axis/aircraft/A in aircraft)
		var/refusal = strike_below(user, books, tiles, A)
		if (refusal)
			busy = FALSE
			return refusal
		struck++
	for (var/atom/movable/M in loose)
		var/turf/T = get_turf(M)
		if (QDELETED(M) || !(T in tiles) || storey_of(M) != from)
			continue
		if (ishuman(M))
			var/mob/living/human/H = M
			if (down)
				var/obj/structure/loft/floor = vessel_lower_floor_at(T, L.storey)
				// The platform carried them down: they climbed no ladder.
				var/said = floor.climb_text
				floor.climb_text = "The platform carries you down into the hangar."
				H.loft_board(floor)
				floor.climb_text = said
			else
				H.loft_leave(null, "moved")
				to_chat(H, SPAN_NOTICE("The platform carries you up onto the flight deck."))
		else if (istype(M, /obj/item))
			var/obj/item/I = M
			if (down)
				I.loft_item_put_up(L.storey)
			else
				I.loft_item_lift()
		else
			var/obj/O = M
			O.storey_fitting_put(down ? L.storey : 0)
	busy = FALSE
	for (var/turf/T in tiles)
		T.visible_message(SPAN_NOTICE("The elevator platform [down ? "sinks to the hangar" : "rises to the flight deck"]."))
		break
	if (user)
		to_chat(user, SPAN_NOTICE("You pull the lever and the platform [down ? "sinks to the hangar" : "rises to the flight deck"] with [struck] aircraft and [loose.len] other thing\s on it."))
	return null

// Puts aircraft A, parked on the platform, on the books of the lever on the
// flight deck and takes it off the deck. Returns null when done, else why not.
/// Strikes aircraft A on platform tiles below for user, onto the books of lever books. Returns a refusal text on failure.
/obj/structure/vessel_lever/elevator/proc/strike_below(mob/user, obj/structure/vessel_lever/elevator/books, list/tiles, obj/structure/vehicleparts/axis/aircraft/A)
	// Encode marks parts unsaved even when it refuses; give the flags back.
	var/list/flags = list()
	for (var/obj/O in vehicle_storage_objects(A.components | A.transporting))
		flags[O] = O.should_save
	for (var/turf/T in tiles)
		for (var/obj/O in vehicle_storage_objects(T.contents))
			if (!(O in flags))
				flags[O] = O.should_save
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/record = codec.encode(A)
	var/datum/extraction_vehicle_transfer/transfer = new
	transfer.ignore_ground = TRUE
	if (!record || !transfer.capture(A, TRUE))
		for (var/obj/O in flags)
			if (!QDELETED(O))
				O.should_save = flags[O]
		var/reason = codec.last_error ? codec.last_error : transfer.last_error
		return "[A.name] can't be struck below[reason ? ": [reason]" : ""]. Stop the engine, get everyone out and clear loose items off it."
	var/turf/at = get_turf(A)
	var/turf/origin = carrier_platform_origin(tiles)
	var/label = vehicle_storage_label(A)
	books.stored_vehicles += json_encode(list("name" = label, "rx" = at.x - origin.x, "ry" = at.y - origin.y, "record" = record))
	for (var/obj/item/I in transfer.cargo)
		qdel(I)
	for (var/obj/O in transfer.parts - transfer.cargo)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		// A whole frame deleted here is put away, not wrecked.
		if (istype(O, /obj/structure/vehicleparts/frame))
			var/obj/structure/vehicleparts/frame/F = O
			F.broken = TRUE
		qdel(O)
	log_game("[key_name(user)] struck [label] below on [ship()] at [x],[y],[z].")
	return null

// Brings one of the aircraft on the books back up onto the platform: the one
// user picks when there are several. Returns null when done, else why not.
/// Brings an aircraft struck below back up onto platform tiles for user, from the books of lever books. Returns a refusal text on failure.
/obj/structure/vessel_lever/elevator/proc/bring_up(mob/user, obj/structure/vessel_lever/elevator/books, list/tiles)
	var/list/records = books.stored_vehicles
	var/list/snapshot = records.Copy()
	var/index = 1
	if (snapshot.len > 1 && user && user.client)
		var/list/rows = list()
		for (var/i in 1 to snapshot.len)
			var/list/listed = vehicle_storage_entry(snapshot[i])
			rows += list(picker_option("[i]. [listed ? listed["name"] : "Unreadable record"]", null, vehicle_storage_preview(listed, books), null, null, i))
		busy = TRUE
		index = pick_option(user, "Choose the aircraft to bring up onto the platform.", "Elevator: bring up", rows)
		busy = FALSE
		if (!isnum(index))
			return null
		if (QDELETED(src) || QDELETED(books) || QDELETED(user) || !Adjacent(user) || records != books.stored_vehicles || records.len != snapshot.len || index < 1 || index > records.len || records[index] != snapshot[index])
			return "The elevator's load changed. Pull the lever again."
		// She may have sailed on while they chose.
		tiles = platform()
		if (!tiles.len)
			return "The lever is not connected to a platform."
	var/list/entry = vehicle_storage_entry(records[index])
	if (!entry)
		return "That aircraft's record is unreadable."
	if (user && !vehicle_storage_key_held(user, entry["record"]))
		return "You need the key for [entry["name"]] to bring it up."
	var/turf/origin = carrier_platform_origin(tiles)
	var/turf/destination = locate(origin.x + entry["rx"], origin.y + entry["ry"], origin.z)
	if (!destination || !(destination in tiles))
		return "[entry["name"]] no longer fits on the platform."
	for (var/list/node in entry["record"]["nodes"])
		if (islist(node) && !node["parent"] && isnum(node["dx"]) && isnum(node["dy"]))
			var/turf/target = locate(destination.x + node["dx"], destination.y + node["dy"], destination.z)
			if (!(target in tiles))
				return "[entry["name"]] no longer fits on the platform."
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/obj/structure/vehicleparts/axis/A = codec.decode(entry["record"], destination)
	if (!A)
		return "Clear the platform on the flight deck of people, objects and other aircraft first."
	records.Cut(index, index + 1)
	// Decode builds account-owned parts; a world vehicle is saved with the map.
	var/datum/extraction_vehicle_transfer/transfer = new
	transfer.ignore_ground = TRUE
	if (transfer.capture(A, TRUE))
		for (var/obj/O in vehicle_storage_objects(transfer.parts))
			O.should_save = initial(O.should_save)
	A.should_save = initial(A.should_save)
	A.add_transporting(FALSE)
	log_game("[key_name(user)] brought [entry["name"]] up on [ship()] at [x],[y],[z].")
	for (var/turf/T in tiles)
		T.visible_message(SPAN_NOTICE("The elevator platform rises to the flight deck with [entry["name"]] on it."))
		break
	if (user)
		to_chat(user, SPAN_NOTICE("You pull the lever and the platform rises to the flight deck with [entry["name"]] on it."))
	return null

#undef CARRIER_STRUCK_BELOW
