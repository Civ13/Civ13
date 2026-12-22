// The boathouse: boat storage on the shore, the way a garage keeps cars, a
// hangar keeps planes and a rail warehouse keeps rolling stock.
//
// The slip is the 7x7 square of water diagonally next to the office, on the
// side the office faces (a wrench turns it while the boathouse is empty).
// Sail a stopped, empty boat wholly into the slip and put it away: the boat,
// every part of it and whatever lies on its deck are moved into holders inside
// the office. Nothing of it is on the map, rendered or simulated while it is
// stored, and world saves carry it as ordinary nested contents of the office,
// cargo, fuel, names and paint included. Taking it out puts every piece back
// on the same tiles of the slip.
//
// Two kinds of boat are kept:
// - modular boats: a rudder axis with ship frames (hand-built boats, the
//   Scout and Explorer submarines);
// - small boats: one object, such as a raft, an outrigger or a RHIB.
// Built hulls and slipway ships are far bigger than a slip and stay at a berth.

#define BOATHOUSE_SLIP 7
#define BOATHOUSE_TIME 50

/obj/structure/boathouse
	name = "boathouse"
	desc = "A shipwright's boathouse on the shore. The 7x7 square of water diagonally next to it, on the side it faces, is its slip: sail a stopped, empty boat wholly into the slip to put it away, and it waits here, out of the water, until you take it out again. A wrench turns it to face another corner while it is empty."
	icon = 'icons/obj/boathouse.dmi'
	icon_state = "boathouse"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/capacity = 3
	// Which diagonal the slip lies on from the office.
	var/slip_dir = NORTHEAST
	var/tmp/busy = FALSE
	// Mooring piles marking the slip's three far corners; never saved.
	var/tmp/list/piles = list()

/obj/structure/boathouse/persistence_runtime_var(key)
	return key == "busy" || key == "piles" || ..(key)

/obj/structure/boathouse/New()
	..()
	place_piles()

/obj/structure/boathouse/Destroy()
	clear_piles()
	return ..()

// A mooring pile just outside a corner of the slip, so boats never carry it.
/obj/effect/boathouse_pile
	name = "mooring pile"
	desc = "Tarred piles lashed together, marking a corner of a boathouse slip."
	icon = 'icons/obj/boathouse.dmi'
	icon_state = "slip_pile"
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	layer = 2.9
	should_save = FALSE

/obj/effect/boathouse_pile/craft_left_behind()
	return TRUE

/// Deletes the boathouse's pile markers.
/obj/structure/boathouse/proc/clear_piles()
	for (var/obj/effect/boathouse_pile/P in piles)
		qdel(P)
	piles = list()

/// Places pile markers at the corners of the slip.
/obj/structure/boathouse/proc/place_piles()
	clear_piles()
	if (!isturf(loc))
		return
	var/far = BOATHOUSE_SLIP + 1
	var/list/corners = list(list(far, far), list(far, 0), list(0, far))
	for (var/list/C in corners)
		var/turf/T = locate(x + C[1] * slip_x(), y + C[2] * slip_y(), z)
		if (!T || T.density)
			continue
		var/obj/effect/boathouse_pile/P = new(T)
		if (C[1] == far && C[2] == far)
			P.icon_state = "slip_pile_lit"
		piles += P

/obj/structure/boathouse/after_load()
	..()
	busy = FALSE
	if (!(slip_dir in cornerdirs))
		slip_dir = NORTHEAST
	place_piles()
	// A stored boat's axis registers itself as it is made; it is not afloat.
	for (var/obj/structure/boathouse_stored/B in contents)
		B.forget_axis()

// A boat packed away with its deck cargo.
/obj/structure/boathouse_stored
	name = "stored boat"
	icon = null
	anchored = TRUE
	density = FALSE
	var/boat_name = "boat"

// One tile of a stored boat: what stood on the slip tile at dx, dy from the office.
/obj/structure/boathouse_stored_tile
	name = "stored boat tile"
	icon = null
	anchored = TRUE
	density = FALSE
	var/off_x = 0
	var/off_y = 0

// The boat's axis or small boat, found in the holders (no saved references).
/// Returns the boat held in this stored record, or null if there is none.
/obj/structure/boathouse_stored/proc/boat()
	// An axis stands on its tile or rides inside one of its frames.
	for (var/obj/structure/boathouse_stored_tile/H in contents)
		for (var/obj/structure/vehicleparts/axis/A in H)
			return A
		for (var/obj/structure/vehicleparts/frame/F in H)
			for (var/obj/structure/vehicleparts/axis/A in F)
				return A
	for (var/obj/structure/boathouse_stored_tile/H in contents)
		for (var/obj/structure/vehicle/V in H)
			if (boathouse_is_small_boat(V))
				return V
	return null

/// Removes the stored boat from the global ship and submarine lists.
/obj/structure/boathouse_stored/proc/forget_axis()
	var/obj/structure/vehicleparts/axis/A = boat()
	if (!istype(A))
		return
	ship_axes -= A
	if (istype(A, /obj/structure/vehicleparts/axis/ship/submarine))
		player_submarines -= A

/// Returns the stored tile holders in this record.
/obj/structure/boathouse_stored/proc/tiles()
	. = list()
	for (var/obj/structure/boathouse_stored_tile/H in contents)
		. += H

// ---- The slip ----

/// Returns 1 or -1 for which way the slip extends in x.
/obj/structure/boathouse/proc/slip_x()
	return (slip_dir & EAST) ? 1 : -1

/// Returns 1 or -1 for which way the slip extends in y.
/obj/structure/boathouse/proc/slip_y()
	return (slip_dir & NORTH) ? 1 : -1

/// Returns the turfs that make up the boathouse slip.
/obj/structure/boathouse/proc/slip()
	. = list()
	if (!isturf(loc))
		return
	for (var/i in 1 to BOATHOUSE_SLIP)
		for (var/j in 1 to BOATHOUSE_SLIP)
			var/turf/T = locate(x + i * slip_x(), y + j * slip_y(), z)
			if (T)
				. += T

/// Returns the boats stored in the boathouse.
/obj/structure/boathouse/proc/stored_boats()
	. = list()
	for (var/obj/structure/boathouse_stored/B in contents)
		. += B

/// Returns the names of the boats stored in the boathouse.
/obj/structure/boathouse/proc/stored_names()
	. = list()
	for (var/obj/structure/boathouse_stored/B in stored_boats())
		. += B.boat_name

/// Returns TRUE when axis A belongs to a boat or ship.
/proc/boathouse_is_boat_axis(obj/structure/vehicleparts/axis/A)
	if (!A || QDELETED(A))
		return FALSE
	if (istype(A, /obj/structure/vehicleparts/axis/ship))
		return TRUE
	for (var/obj/structure/vehicleparts/frame/ship/F in A.components)
		return TRUE
	return FALSE

/// Returns TRUE when M is a small boat or raft.
/proc/boathouse_is_small_boat(atom/movable/M)
	return istype(M, /obj/structure/vehicle/boat) || istype(M, /obj/structure/vehicle/raft)

/// Returns the display name of boat M, including its registration number if it has one.
/proc/boathouse_boat_name(atom/movable/M)
	if (istype(M, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = M
		var/label = sea_contact_name(A)
		if (findtext(label, "axis") || findtext(label, "rudder"))
			label = A.vehicle_type ? A.vehicle_type : "boat"
		if (A.reg_number)
			label = "[label] ([A.reg_number])"
		return label
	return M.name

// The boats lying wholly in the slip: modular axes and small boats.
/// Returns the boats lying wholly in the slip.
/obj/structure/boathouse/proc/boats_in_slip()
	. = list()
	var/list/cells = slip()
	var/list/seen = list()
	for (var/turf/T in cells)
		for (var/obj/structure/vehicleparts/frame/F in T)
			var/obj/structure/vehicleparts/axis/A = F.axis
			if (F.loc != T || !boathouse_is_boat_axis(A) || seen[A])
				continue
			seen[A] = TRUE
			var/list/frames = deck_berth_frames(A)
			var/whole = frames.len > 0
			for (var/obj/structure/vehicleparts/frame/O in frames)
				if (!(O.loc in cells))
					whole = FALSE
					break
			if (whole)
				. += A
		for (var/obj/structure/vehicle/V in storey_contents(T, src))
			if (V.loc != T || seen[V] || !boathouse_is_small_boat(V))
				continue
			seen[V] = TRUE
			var/whole = TRUE
			for (var/turf/L in V.locs)
				if (!(L in cells))
					whole = FALSE
					break
			if (whole)
				. += V

// Why this boat cannot be put away now, in plain words, or null.
/// Returns the reason the boat cannot be stored by H, or null if it can.
/obj/structure/boathouse/proc/store_problem(atom/movable/boat, mob/living/human/H)
	if (stored_boats().len >= capacity)
		return "\The [src] is full: it holds [capacity] boats."
	if (istype(boat, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = boat
		if (A.moving)
			return "Stop the boat first."
		if (A.engine && A.engine.on)
			return "Stop the engine first."
		if (A.tow_in || A.tow_out)
			return "Cast off the tow line first."
		if (H && !A.key_access(H))
			return "You need this boat's key to put it away."
		if (istype(A, /obj/structure/vehicleparts/axis/ship/submarine))
			var/obj/structure/vehicleparts/axis/ship/submarine/S = A
			if (S.submerged)
				return "Surface the submarine first."
			if (S.floodlights)
				return "Switch the floodlights off first."
		A.add_transporting(FALSE)
		for (var/mob/living/L in A.transporting)
			return "Get everyone off the boat first."
		return null
	var/obj/structure/vehicle/V = boat
	if (V.moving || V.driver || V.buckled_mob)
		return "Get everyone off the boat first."
	for (var/mob/living/L in V.ontop)
		return "Get everyone off the boat first."
	if (V.engine && V.engine.on)
		return "Stop the engine first."
	return null

// The holder tile for dx, dy in a stored boat, made when first needed.
/// Returns the stored tile holder at offset dx, dy, creating it if needed.
/obj/structure/boathouse_stored/proc/tile_at(dx, dy)
	for (var/obj/structure/boathouse_stored_tile/old in contents)
		if (old.off_x == dx && old.off_y == dy)
			return old
	var/obj/structure/boathouse_stored_tile/H = new(src)
	H.off_x = dx
	H.off_y = dy
	return H

// Packs the boat into a holder inside the office. Returns the holder or null.
/// Stores the boat in the boathouse, moving its parts into a stored record.
/obj/structure/boathouse/proc/store_boat(atom/movable/boat)
	var/obj/structure/boathouse_stored/B = new(src)
	B.boat_name = boathouse_boat_name(boat)
	var/list/movers = list()
	if (istype(boat, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = boat
		A.moving = FALSE
		A.stopmovementloop()
		A.add_transporting(FALSE)
		for (var/atom/movable/M in A.components)
			if (!QDELETED(M) && isturf(M.loc))
				movers |= M
		// Deck cargo: loose items and fittings, never the water's own effects.
		for (var/atom/movable/M in A.transporting)
			if (QDELETED(M) || !isturf(M.loc) || M.craft_left_behind() || istype(M, /obj/structure/wild))
				continue
			if (istype(M, /obj/item) || istype(M, /obj/structure))
				movers |= M
		movers |= A
	else
		movers += boat
	var/list/carry = craft_rigid_begin(movers)
	for (var/atom/movable/M in movers)
		var/turf/T = M.loc
		if (!isturf(T))
			continue
		M.forceMove(B.tile_at(T.x - x, T.y - y))
	craft_rigid_settle(carry)
	B.forget_axis()
	return B

// Why the stored boat cannot come out now, or null.
/// Returns the reason stored boat B cannot be brought out into the slip, or null if it can.
/obj/structure/boathouse/proc/retrieve_problem(obj/structure/boathouse_stored/B)
	for (var/obj/structure/boathouse_stored_tile/H in B.tiles())
		var/turf/T = locate(x + H.off_x, y + H.off_y, z)
		if (!T)
			return "[B.boat_name] no longer fits in the slip."
		if (T.density)
			return "Something solid stands in the slip at [T.x], [T.y]."
		for (var/atom/movable/M in T) // any storey: the slip must be clear on every storey
			if (M.loc != T || istype(M, /atom/movable/lighting_overlay))
				continue
			if (isliving(M))
				return "Clear the slip of people first."
			if (istype(M, /obj/structure/vehicleparts) || istype(M, /obj/structure/vehicle))
				return "Another boat is in the slip."
			if (M.density)
				return "\The [M] is in the way in the slip."
	return null

// Puts every piece back on the slip. Returns the axis or small boat.
/// Brings stored boat B out into the slip. Returns null if it cannot be retrieved.
/obj/structure/boathouse/proc/retrieve_boat(obj/structure/boathouse_stored/B)
	if (retrieve_problem(B))
		return null
	var/list/holders = B.tiles()
	var/atom/movable/boat = B.boat()
	var/list/movers = list()
	for (var/obj/structure/boathouse_stored_tile/H in holders)
		movers += H.contents
	var/list/carry = craft_rigid_begin(movers)
	// Frames first, so whatever stands on them arrives on a deck.
	for (var/obj/structure/boathouse_stored_tile/H in holders)
		var/turf/T = locate(x + H.off_x, y + H.off_y, z)
		for (var/obj/structure/vehicleparts/frame/F in H.contents.Copy())
			F.forceMove(T)
	for (var/obj/structure/boathouse_stored_tile/H in holders)
		var/turf/T = locate(x + H.off_x, y + H.off_y, z)
		for (var/atom/movable/M in H.contents.Copy())
			M.forceMove(T)
	craft_rigid_settle(carry)
	if (istype(boat, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = boat
		// Off-map batteries cannot resolve their lead during world load. Only
		// recover a link still recorded by a cable mounted on this boat.
		for (var/obj/structure/battery/cell in movers)
			if (!cell.anchored || cell.powersource)
				continue
			for (var/obj/structure/cable/lead in cell.loc) // any storey: only the cable already joined to this cell counts
				if ((cell in lead.connections) && lead.mounted_axis() == A)
					SET_LAZY_ON(cell, powersource, lead)
					break
		if (istype(A, /obj/structure/vehicleparts/axis/ship))
			ship_axes |= A
		if (istype(A, /obj/structure/vehicleparts/axis/ship/submarine))
			player_submarines |= A
		for (var/obj/O in A.components)
			O.update_icon()
		A.update_icon()
	else if (istype(boat, /obj))
		var/obj/O = boat
		O.update_icon()
	qdel(B)
	return boat

// ---- Players ----

// Use a deck tile for modular craft, whose control axis is not the hull sprite.
/// Returns a preview sprite for the boat, including when its frames are in storage.
/proc/boathouse_boat_preview(atom/movable/boat)
	if (!istype(boat, /obj/structure/vehicleparts/axis))
		return boat
	var/obj/structure/vehicleparts/axis/A = boat
	for (var/obj/structure/vehicleparts/frame/ship/F in A.components)
		if (!QDELETED(F))
			return F
	return /obj/structure/vehicleparts/frame/ship

/// Makes picker rows for the boats in the slip or the stored records.
/// Numbered labels also keep identical names distinct in the classic fallback.
/obj/structure/boathouse/proc/boat_picker_rows(list/boats, retrieving = FALSE)
	. = list()
	for (var/i in 1 to boats.len)
		var/atom/movable/entry = boats[i]
		var/atom/movable/boat = entry
		var/label
		var/list/details = list()
		if (retrieving)
			var/obj/structure/boathouse_stored/B = entry
			boat = B.boat()
			label = B.boat_name
			var/atom/holder = boat?.loc
			if (istype(holder, /obj/structure/vehicleparts/frame))
				holder = holder.loc
			var/obj/structure/boathouse_stored_tile/S = holder
			if (istype(S) && S.loc == B)
				details += "Returns to slip tile [x + S.off_x], [y + S.off_y]"
			else
				details += "Stored in this boathouse"
		else
			label = boathouse_boat_name(boat)
			var/turf/T = get_turf(boat)
			if (T)
				details += "Slip tile [T.x], [T.y]"
		var/description = null
		if (istype(boat, /obj/structure/vehicleparts/axis/ship/submarine))
			description = "A submarine kept with its fittings and cargo."
		else if (istype(boat, /obj/structure/vehicleparts/axis))
			description = "A modular boat kept with its fittings and cargo."
		. += list(picker_option("[i]. [label]", description, boathouse_boat_preview(boat), details, null, entry))


/obj/structure/boathouse/examine(mob/user, distance)
	..()
	var/list/names = stored_names()
	to_chat(user, names.len ? "Stored ([names.len]/[capacity]): [english_list(names)]." : "It is empty ([capacity] spaces).")
	to_chat(user, "Its slip is the 7x7 square of water to the [dir2text(slip_dir)].")

/obj/structure/boathouse/attackby(obj/item/W as obj, mob/user as mob)
	if (is_tool(W, TOOL_WRENCH))
		if (busy)
			return
		if (stored_boats().len)
			to_chat(user, SPAN_WARNING("Take the stored boats out before you turn \the [src]."))
			return
		slip_dir = turn(slip_dir, -90)
		place_piles()
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		to_chat(user, SPAN_NOTICE("\The [src] now faces [dir2text(slip_dir)]: its slip is the 7x7 square of water that way."))
		return
	..()

/obj/structure/boathouse/attack_hand(mob/living/human/H)
	if (busy || !istype(H) || !Adjacent(H))
		return
	var/datum/vehicle_bay_use/use = new(src, H)
	var/facing = slip_dir
	var/list/rows = list(picker_option("Put away a boat from the slip", "", src, null, null, "store"))
	var/list/stored = stored_boats()
	var/list/stored_boats_by_record = list()
	for (var/obj/structure/boathouse_stored/B in stored)
		stored_boats_by_record[B] = B.boat()
	if (stored.len)
		rows += list(picker_option("Take a boat out", "", src, null, null, "retrieve"))
	rows += list(picker_option("Survey her condition", "", null, null, null, "survey"))
	var/list/hull_tiles = list()
	var/hull_number = 0
	for (var/datum/craft/C in breakup_hulls())
		var/obj/structure/hull_tiller/T = berth_breakup_tiller(C)
		if (T)
			hull_tiles[C] = get_turf(T)
			hull_number++
			rows += list(picker_option("[hull_number]. Break up the [C.name] for parts", "", T, list("Slip tile [T.x], [T.y]"), null, C))
	var/list/names = stored_names()
	var/text = names.len ? "Stored ([names.len]/[capacity]): [english_list(names)]." : "Nothing is stored ([capacity] spaces)."
	var/choice = pick_option(H, "[text] The slip is the 7x7 square of water to the [dir2text(facing)] of the boathouse.", name, rows)
	if (!choice || !use.current() || facing != slip_dir || busy)
		return
	if (choice == "survey")
		show_condition(H)
	else if (choice == "store")
		choose_boat_to_store(H, use, facing)
	else if (choice == "retrieve")
		choose_boat_to_retrieve(H, use, facing, stored, stored_boats_by_record)
	else if (istype(choice, /datum/craft) && (choice in breakup_hulls()))
		var/obj/structure/hull_tiller/T = berth_breakup_tiller(choice)
		if (T && get_turf(T) == hull_tiles[choice])
			breakup_action(H, choice, use, facing)

/// Keeps a chosen boat in its original slip tile through selection and work.
/obj/structure/boathouse/proc/choose_boat_to_store(mob/living/human/H, datum/vehicle_bay_use/use, facing)
	var/list/boats = boats_in_slip()
	if (!boats.len)
		to_chat(H, SPAN_WARNING("Sail the boat wholly into the 7x7 slip to the [dir2text(slip_dir)] of \the [src] first."))
		return
	var/list/origins = list()
	for (var/atom/movable/M in boats)
		origins[M] = get_turf(M)
	var/atom/movable/boat = boats[1]
	if (boats.len > 1)
		boat = pick_option(H, "Choose the boat to put away.", "[name]: Put away", boat_picker_rows(boats))
	if (!use.current() || facing != slip_dir || busy || QDELETED(boat) || !(boat in boats_in_slip()) || get_turf(boat) != origins[boat])
		return
	var/why = store_problem(boat, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	busy = TRUE
	if (!do_after(H, BOATHOUSE_TIME, src) || !use.current() || facing != slip_dir || QDELETED(boat) || !(boat in boats_in_slip()) || get_turf(boat) != origins[boat])
		busy = FALSE
		return
	why = store_problem(boat, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		busy = FALSE
		return
	var/label = boathouse_boat_name(boat)
	store_boat(boat)
	log_game("[key_name(H)] stored [label] in [src] at [x],[y],[z].")
	to_chat(H, SPAN_NOTICE("You haul [label] out of the water into \the [src]."))
	busy = FALSE

/// Checks whether H can release this boat and whether there is room in the slip.
/obj/structure/boathouse/proc/retrieve_refusal(obj/structure/boathouse_stored/B, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/key_axis = B.boat()
	if (istype(key_axis) && !key_axis.key_access(H))
		return "You need the key for [B.boat_name] to take it out."
	return retrieve_problem(B)

/// Keeps retrieval tied to the exact record and boat shown in the original slip.
/obj/structure/boathouse/proc/choose_boat_to_retrieve(mob/living/human/H, datum/vehicle_bay_use/use, facing, list/stored, list/stored_boats_by_record)
	if (!stored.len)
		return
	var/obj/structure/boathouse_stored/B = stored[1]
	if (stored.len > 1)
		for (var/obj/structure/boathouse_stored/R in stored)
			if (QDELETED(R) || R.loc != src || R.boat() != stored_boats_by_record[R])
				return
		B = pick_option(H, "Choose the boat to put back in the water.", "[name]: Take out", boat_picker_rows(stored, TRUE))
	if (!use.current() || facing != slip_dir || busy || QDELETED(B) || B.loc != src || B.boat() != stored_boats_by_record[B])
		return
	var/why = retrieve_refusal(B, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	busy = TRUE
	if (!do_after(H, BOATHOUSE_TIME, src) || !use.current() || facing != slip_dir || QDELETED(B) || B.loc != src || B.boat() != stored_boats_by_record[B])
		busy = FALSE
		return
	why = retrieve_refusal(B, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		busy = FALSE
		return
	var/label = B.boat_name
	retrieve_boat(B)
	log_game("[key_name(H)] took [label] out of [src] at [x],[y],[z].")
	to_chat(H, SPAN_NOTICE("You run [label] back down into the water."))
	busy = FALSE

#undef BOATHOUSE_SLIP
#undef BOATHOUSE_TIME
