// ============================================================
// Deck berths (docs/craft-core.md): boats carried on ships
// ------------------------------------------------------------
// A boat davit is a berth that stands on a ship's deck. Its cradle is a
// rectangle of her deck ahead of it. A boat of ship frames lying in the
// water near the ship is hoisted into the cradle whole, with whoever and
// whatever is in it, and lowered again over any side that has open water.
//
// Whatever modular vehicle stands wholly in a cradle - a hoisted boat, an
// aircraft or a car parked there - is berthed aboard: its craft's carrier is
// the ship and the ship's carried list holds it. It rides the deck as cargo
// like any vehicle aboard (vehicle_aboard.dm); the link is what the ship's
// chart, her papers and later systems read. A carried craft may carry
// others, and a ship tells everything she carries, in nesting order, after
// each hop.
//
// Nothing here is saved but the davit's own size and facing: the occupant is
// found again from what stands in the cradle.
// ============================================================

var/global/list/deck_berths = list()

// ---- Carrying, on the craft ----

// Takes another craft aboard. FALSE when that would make a ring.
/// Takes craft C aboard this craft as carried cargo. Returns TRUE on success.
/datum/craft/proc/take_aboard(datum/craft/C)
	if (!C || C == src || QDELETED(C) || (src in C.all_carried()))
		return FALSE
	if (C.carrier == src)
		return TRUE
	if (C.carrier)
		C.carrier.set_down(C)
	C.carrier = src
	carried += C
	return TRUE

/// Sets the carried craft C down off this craft. Returns TRUE on success.
/datum/craft/proc/set_down(datum/craft/C)
	if (!C || C.carrier != src)
		return FALSE
	carried -= C
	C.carrier = null
	return TRUE

// The craft that carries the craft that carries this one, and so on up.
/// Returns the outermost craft that carries this one, or this craft if none does.
/datum/craft/proc/top_carrier()
	. = src
	var/datum/craft/C = src
	var/guard = 0
	while (C.carrier && guard++ < 16)
		C = C.carrier
		. = C
	return .

// Called on a ship after she hopped: everything she carries came with her.
/// Refreshes the berths and carrier links of every craft carried aboard.
/datum/craft/proc/tell_carried()
	for (var/datum/craft/C in carried.Copy())
		var/obj/structure/berth/deck/D = C.berth
		if (istype(D))
			D.refresh()
		if (C.carrier == src)
			C.on_carried()

// Called on a carried craft after its carrier moved it.
/// Called when this craft is carried: makes its token follow it and refreshes what it carries.
/datum/craft/proc/on_carried()
	if (token)
		token.follow_craft()
	tell_carried()

// Every davit on her decks.
/// Returns the deck berths (davits) belonging to this craft.
/datum/craft/proc/davits()
	. = list()
	for (var/obj/structure/berth/deck/D in deck_berths)
		if (D.ship() == src)
			. += D

// What she carries in her davits' cradles, by name, looked at afresh.
/// Returns the names of the craft held in this craft's deck berths.
/datum/craft/proc/carried_names()
	. = list()
	for (var/obj/structure/berth/deck/D in davits())
		var/datum/craft/C = D.refresh()
		if (C)
			. += C.name

// ---- The davit ----

/obj/structure/berth/deck
	name = "boat davit"
	desc = "A capstan and a pair of davits for a ship's boat. Built on a ship's deck, it hoists a boat lying in the water nearby into the cradle of deck ahead of it and lowers it again. Click it to hoist, lower, turn the cradle or set its size."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "capstan"
	density = TRUE
	berth_length = 3
	berth_beam = 3
	var/tmp/hoisting = FALSE

/obj/structure/berth/deck/New()
	..()
	deck_berths += src

/obj/structure/berth/deck/Destroy()
	deck_berths -= src
	if (occupant)
		let_go()
	return ..()

/obj/structure/berth/deck/berth_name()
	var/datum/craft/S = ship()
	return S ? "a davit of the [S.name]" : "a boat davit"

// The ship whose deck it stands on, or null.
/// Returns the ship craft whose deck the davit stands on.
/obj/structure/berth/deck/proc/ship()
	return craft_at(get_turf(src))

// The way the cradle lies from the davit.
/// Returns the direction the cradle extends, defaulting to south if not cardinal.
/obj/structure/berth/deck/proc/ahead()
	return (dir in cardinal) ? dir : SOUTH

// The tiles of the cradle: berth_length rows ahead of the davit, each
// berth_beam tiles to the right of that way. Fewer at the edge of the map.
/// Returns the list of deck turfs that make up the cradle.
/obj/structure/berth/deck/proc/cradle()
	. = list()
	var/way = ahead()
	var/side = turn(way, -90)
	var/turf/row = get_turf(src)
	for (var/i = 1, i <= berth_length, i++)
		row = row ? get_step(row, way) : null
		var/turf/T = row
		for (var/j = 1, j <= berth_beam, j++)
			if (!T)
				break
			. += T
			T = get_step(T, side)

// The frames of a vehicle that stand on the map.
/// Returns the live frame parts on axis A that sit on turfs.
/proc/deck_berth_frames(obj/structure/vehicleparts/axis/A)
	. = list()
	if (!A || QDELETED(A))
		return
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (!QDELETED(F) && isturf(F.loc) && F.axis == A)
			. += F

// The box around some atoms: list(min x, min y, max x, max y), or null.
/// Returns the bounding box of the given atoms' turfs, or null when there are none.
/proc/deck_berth_box(list/atoms)
	var/list/box = null
	for (var/atom/A in atoms)
		var/turf/T = get_turf(A)
		if (!T)
			continue
		if (!box)
			box = list(T.x, T.y, T.x, T.y)
			continue
		box[1] = min(box[1], T.x)
		box[2] = min(box[2], T.y)
		box[3] = max(box[3], T.x)
		box[4] = max(box[4], T.y)
	return box

// The vehicle standing wholly in the cradle, or null.
/// Returns the vehicle axis sitting wholly inside the cradle, or null.
/obj/structure/berth/deck/proc/vehicle_in()
	var/list/cells = cradle()
	var/list/seen = list()
	for (var/turf/T in cells)
		for (var/obj/structure/vehicleparts/frame/F in T)
			var/obj/structure/vehicleparts/axis/A = F.axis
			if (F.loc != T || !A || QDELETED(A) || seen[A])
				continue
			seen[A] = TRUE
			var/whole = TRUE
			for (var/obj/structure/vehicleparts/frame/O in deck_berth_frames(A))
				if (!(O.loc in cells))
					whole = FALSE
					break
			if (whole)
				return A
	return null

// The vehicle the davit holds: one wholly in the cradle of a davit on a ship.
/// Returns the vehicle held in the cradle, if the davit is on a ship.
/obj/structure/berth/deck/proc/held()
	return ship() ? vehicle_in() : null

/// Releases the current occupant craft from the cradle.
/obj/structure/berth/deck/proc/let_go()
	var/datum/craft/C = occupant
	occupant = null
	if (!C || QDELETED(C))
		return
	if (C.berth == src)
		C.berth = null
	if (C.carrier)
		C.carrier.set_down(C)

// Looks at the cradle and sets who lies in it. Returns the craft berthed
// here now, or null.
/// Re-checks what the cradle holds and updates the occupant. Returns the craft now held, or null.
/obj/structure/berth/deck/proc/refresh()
	var/datum/craft/parent = ship()
	var/obj/structure/vehicleparts/axis/A = parent ? vehicle_in() : null
	var/datum/craft/now = A ? craft_of_axis(A) : null
	if (occupant && occupant != now)
		let_go()
	if (!now)
		return null
	if (now.berth && now.berth != src)
		now.cast_off()
	SET_WEAK_ON(A, cradle, src)
	occupant = now
	now.berth = src
	if (!parent.take_aboard(now))
		let_go()
		return null
	return now

// The level her waterline is on: where a boat is hoisted from and lowered
// to. A davit may stand on a deck above it.
/// Returns the z level of the sea the ship floats on.
/obj/structure/berth/deck/proc/sea_z()
	var/datum/craft/parent = ship()
	var/turf/O = (parent && parent.body) ? parent.body.origin() : null
	return O ? O.z : z

/// Returns TRUE when T is open water for a deck berth.
/proc/deck_berth_water(turf/T)
	return is_open_water(T)

// Why a boat cannot be set down on this tile of water, or null.
/// Returns the reason T cannot hold a berth for axis A, or null when it is fine.
/proc/deck_berth_water_refusal(turf/T, obj/structure/vehicleparts/axis/A)
	if (!deck_berth_water(T))
		return "there is no water"
	if (locate(/obj/covers) in T)
		return "the water is built over"
	for (var/atom/movable/M in storey_contents_at(T, 0))
		if (M.loc != T || ismob(M))
			continue
		var/obj/structure/vehicleparts/frame/F = M
		if (istype(F))
			if (F.axis != A)
				return "another vessel lies there"
			continue
		if (M.density && !istype(M, /obj/structure/vehicleparts) && !istype(M, /obj/effect/pseudovehicle))
			return "\the [M] is in the way"
	return null

// Why the davit cannot work at all, or null.
/// Returns the reason the cradle cannot be worked (off the deck, over the edge, below the waterline), or null.
/obj/structure/berth/deck/proc/cradle_refusal()
	var/datum/craft/parent = ship()
	if (!parent || !parent.body)
		return "the davit must stand on a ship's deck"
	var/list/cells = cradle()
	if (cells.len < berth_length * berth_beam)
		return "the cradle runs off the edge of the sea"
	for (var/turf/T in cells)
		if (craft_at(T) != parent)
			return "the cradle reaches past her deck at [T.x], [T.y]: turn it or make it smaller"
	if (z < sea_z())
		return "the davit is below her waterline"
	if (parent.making_way())
		return "she must be stopped"
	return null

// Why this character may not work the davit, or null. A ship nobody
// registered is worked by anyone.
/// Returns the reason H may not work the davit (not of the ship's crew), or null.
/obj/structure/berth/deck/proc/hand_refusal(mob/living/human/H)
	var/datum/craft/parent = ship()
	var/datum/craft_register/R = parent ? parent.register : null
	if (R && R.party && !R.is_crew(H))
		return "you are not of her crew"
	return null

// Plans hoisting a boat into the cradle. Returns list(dx, dy) or, in plain
// words, why not. Writes nothing.
/// Checks whether boat axis A can be hoisted into the cradle. Returns a refusal text, or the plan list when it can.
/obj/structure/berth/deck/proc/hoist_plan(obj/structure/vehicleparts/axis/A)
	var/why = cradle_refusal()
	if (why)
		return why
	if (occupant && refresh())
		return "the cradle holds [occupant.name]"
	var/list/frames = deck_berth_frames(A)
	if (!frames.len)
		return "there is no hull to hoist"
	if (A.moving)
		return "the boat is under way"
	var/turf/at = get_turf(A)
	if (!at || at.z != sea_z() || get_dist(at, src) > DECK_BERTH_REACH)
		return "the boat lies out of reach: bring it within [DECK_BERTH_REACH] tiles"
	var/list/cells = cradle()
	var/list/box = deck_berth_box(frames)
	var/list/room = deck_berth_box(cells)
	var/wide = box[3] - box[1] + 1
	var/tall = box[4] - box[2] + 1
	var/room_wide = room[3] - room[1] + 1
	var/room_tall = room[4] - room[2] + 1
	if (wide > room_wide || tall > room_tall)
		return "the boat is too big as it lies: [wide] by [tall] against a cradle of [room_wide] by [room_tall] (east-west by north-south)"
	for (var/turf/T in cells)
		if (T.density)
			return "the cradle is not clear at [T.x], [T.y]"
		for (var/atom/movable/M in T) // any storey: the storey is checked below
			// What stands on another storey of the deck (a blast door in the hangar below) is not in the cradle.
			if (M.loc != T || M == src || ismob(M) || storey_of(M) != storey_of(src))
				continue
			if (istype(M, /obj/structure/vehicleparts))
				return "another vehicle stands in the cradle"
			if (M.density)
				return "\the [M] stands in the cradle"
	return list(room[1] - box[1], room[2] - box[2])

// Plans lowering the held vehicle over the side that way. Returns
// list(dx, dy, z) or why not. Writes nothing.
/// Checks whether the held boat A can be lowered in direction way. Returns a refusal text, or the plan list when it can.
/obj/structure/berth/deck/proc/launch_plan(obj/structure/vehicleparts/axis/A, way)
	var/datum/craft/parent = ship()
	if (!parent || !parent.body)
		return "the davit must stand on a ship's deck"
	if (parent.making_way())
		return "she must be stopped"
	var/list/frames = deck_berth_frames(A)
	if (!frames.len)
		return "there is nothing to lower"
	var/vx = (way == EAST) ? 1 : ((way == WEST) ? -1 : 0)
	var/vy = (way == NORTH) ? 1 : ((way == SOUTH) ? -1 : 0)
	if (!vx && !vy)
		return "there is no such side"
	var/level = sea_z()
	var/outside = 0
	for (var/k = 1, k <= world.maxx, k++)
		var/overlap = FALSE
		var/clear = TRUE
		for (var/obj/structure/vehicleparts/frame/F in frames)
			var/turf/D = locate(F.x + k * vx, F.y + k * vy, level)
			if (!D)
				return "the edge of the sea is too near to the [dir2text(way)]"
			if (craft_at(D))
				overlap = TRUE
			else if (deck_berth_water_refusal(D, A))
				clear = FALSE
		if (overlap)
			// Still over a deck; water beyond a second ship is out of reach.
			if (outside)
				break
			continue
		outside++
		if (clear)
			return list(k * vx, k * vy, level)
		if (outside >= DECK_BERTH_SWING)
			break
	return "there is no open water within reach to the [dir2text(way)]"

// The boats that lie where the davit could hoist them: name = axis.
/// Returns the boats within reach of the davit that can be hoisted, keyed by label.
/obj/structure/berth/deck/proc/boats_in_reach()
	. = list()
	var/on = sea_z()
	for (var/obj/structure/vehicleparts/axis/ship/S in ship_axes)
		if (QDELETED(S) || istype(S, /obj/structure/vehicleparts/axis/ship/submarine))
			continue
		var/turf/T = get_turf(S)
		if (!T || T.z != on || get_dist(T, src) > DECK_BERTH_REACH || craft_at(T))
			continue
		if (!deck_berth_frames(S).len)
			continue
		var/label = "[sea_contact_name(S)] ([get_dist(T, src)] tiles [dir2text(get_dir(src, T))])"
		while (.[label])
			label += " "
		.[label] = S
	return .

// Moves the boat by the plan and makes it fast in the cradle.
/// Hoists boat A into the cradle. Returns a refusal text on failure, or null on success.
/obj/structure/berth/deck/proc/hoist(obj/structure/vehicleparts/axis/A)
	var/list/plan = hoist_plan(A)
	if (!islist(plan))
		return plan
	A.moving = FALSE
	A.stopmovementloop()
	A.vehicle_offset_release()
	if (!A.shift_vehicle_level(z, plan[1], plan[2]))
		return "the falls foul and the boat stays where it is"
	A.anchor = TRUE
	if (!refresh())
		return "the boat does not sit in the cradle"
	return null

// Lowers the held vehicle over that side and lets it go.
/// Lowers the held boat into the sea in direction way. Returns a refusal text on failure, or null on success.
/obj/structure/berth/deck/proc/launch(way)
	var/obj/structure/vehicleparts/axis/A = held()
	if (!A)
		return "the cradle is empty"
	var/list/plan = launch_plan(A, way)
	if (!islist(plan))
		return plan
	if (!A.shift_vehicle_level(plan[3], plan[1], plan[2]))
		return "the falls foul and the boat stays where it is"
	SET_WEAK_ON(A, cradle, null)
	refresh()
	return null

/// Returns a text summary of the cradle, its occupant and why it cannot be worked.
/obj/structure/berth/deck/proc/status_text()
	var/list/lines = list()
	var/why = cradle_refusal()
	var/datum/craft/C = refresh()
	lines += "The cradle is the [berth_length] by [berth_beam] tiles of deck to the [dir2text(ahead())] of the davit."
	if (C)
		lines += "It holds [C.name]."
	else
		lines += "It is empty."
	if (why)
		lines += "It cannot be worked: [why]."
	return jointext(lines, " ")

/obj/structure/berth/deck/examine(mob/user)
	..()
	to_chat(user, status_text())

// Shows the cradle's tiles for a few seconds.
/// Briefly marks the cradle tiles with path effects.
/obj/structure/berth/deck/proc/mark_cradle()
	var/list/marks = list()
	for (var/turf/T in cradle())
		marks += new /obj/effect/vessel_path/cradle(T)
	spawn (40)
		for (var/obj/effect/E in marks)
			if (!QDELETED(E))
				qdel(E)

/obj/effect/vessel_path/cradle
	name = "davit's cradle"
	desc = "The deck a boat davit hoists a boat onto."

// The cradle, operator and carrier must survive each picker and capstan wait unchanged.
/datum/vehicle_bay_use/deck_davit
	var/datum/craft/carrier
	var/had_carrier
	var/obj/structure/vehicleparts/axis/held_boat
	var/had_boat
	var/facing
	var/cradle_length
	var/cradle_beam
	var/obj/map_metadata/region
	var/datum/admission

/datum/vehicle_bay_use/deck_davit/New(obj/structure/berth/deck/D, mob/living/human/H)
	..(D, H)
	if (!istype(D) || !istype(H))
		return
	carrier = D.ship()
	had_carrier = !!carrier
	held_boat = D.held()
	had_boat = !!held_boat
	facing = D.ahead()
	cradle_length = D.berth_length
	cradle_beam = D.berth_beam
	region = map
	admission = persistence_admission_identity

/datum/vehicle_bay_use/deck_davit/current()
	if (!..() || region != map || admission != persistence_admission_identity)
		return FALSE
	var/obj/structure/berth/deck/D = site
	if (D.hoisting || D.hand_refusal(operator) || D.ship() != carrier || (had_carrier && QDELETED(carrier)))
		return FALSE
	return D.ahead() == facing && D.berth_length == cradle_length && D.berth_beam == cradle_beam && D.held() == held_boat && (!had_boat || !QDELETED(held_boat))

/// Captures a boat's precise footprint and heading for a pending davit lift.
/proc/deck_berth_boat_snapshot(obj/structure/vehicleparts/axis/A)
	var/turf/origin = get_turf(A)
	var/list/positions = list(A.dir, origin?.x, origin?.y, origin?.z)
	for (var/obj/structure/vehicleparts/frame/F in deck_berth_frames(A))
		positions += list(list(REF(F), F.x, F.y, F.z, F.dir))
	return json_encode(positions)

/obj/structure/berth/deck/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	if (hoisting)
		to_chat(H, SPAN_WARNING("The davit is being worked."))
		return
	var/not_crew = hand_refusal(H)
	if (not_crew)
		to_chat(H, SPAN_WARNING("[status_text()] You cannot work it: [not_crew]."))
		return
	var/datum/vehicle_bay_use/deck_davit/menu = new(src, H)
	if (!menu.current())
		return
	var/list/rows = list()
	var/list/sides = list()
	var/held_footprint
	var/list/boats
	var/list/boat_footprints = list()
	if (menu.held_boat)
		held_footprint = deck_berth_boat_snapshot(menu.held_boat)
		for (var/way in cardinal)
			var/list/plan = launch_plan(menu.held_boat, way)
			if (islist(plan))
				sides["[way]"] = json_encode(plan)
				rows += list(picker_option("Lower it to the [dir2text(way)]", "", src, value = way))
	else
		if (!cradle_refusal())
			boats = boats_in_reach()
		if (length(boats))
			for (var/label in boats)
				var/obj/structure/vehicleparts/axis/A = boats[label]
				boat_footprints[A] = deck_berth_boat_snapshot(A)
			rows += list(picker_option("Hoist a boat aboard", "", src, value = "hoist"))
		rows += list(picker_option("Turn the cradle", "", src, value = "turn"))
		rows += list(picker_option("Set the cradle's size", "", src, value = "size"))
	rows += list(picker_option("Show the cradle", "", src, value = "show"))
	var/action = pick_option(H, status_text(), name, rows)
	if (!action || !menu.current())
		return
	switch (action)
		if ("show")
			mark_cradle()
		if ("turn")
			set_dir(turn(ahead(), -90))
			mark_cradle()
			to_chat(H, SPAN_NOTICE(status_text()))
		if ("size")
			var/long = player_input(H, "How many tiles should the cradle reach ahead of the davit? ([DECK_BERTH_MIN] to [DECK_BERTH_MAX])", name, berth_length, "num", null, TRUE)
			if (!isnum(long) || !menu.current())
				return
			var/broad = player_input(H, "How many tiles wide should it be? ([DECK_BERTH_MIN] to [DECK_BERTH_MAX])", name, berth_beam, "num", null, TRUE)
			if (!isnum(broad) || !menu.current())
				return
			berth_length = clamp(round(long), DECK_BERTH_MIN, DECK_BERTH_MAX)
			berth_beam = clamp(round(broad), DECK_BERTH_MIN, DECK_BERTH_MAX)
			mark_cradle()
			to_chat(H, SPAN_NOTICE(status_text()))
		if ("hoist")
			var/obj/structure/vehicleparts/axis/A = pick_davit_boat(H, boats)
			if (A)
				work(menu, A, null, boat_footprints[A])
		else
			if (sides["[action]"])
				work(menu, menu.held_boat, action, held_footprint, sides["[action]"])

/// Picks an exact boat, or returns the only boat without asking a second question.
/obj/structure/berth/deck/proc/pick_davit_boat(mob/living/human/H, list/boats)
	if (length(boats) == 1)
		return boats[boats[1]]
	var/list/rows = list()
	for (var/label in boats)
		var/obj/structure/vehicleparts/axis/A = boats[label]
		rows += list(picker_option("[length(rows) + 1]. [trim(label)]", "", boathouse_boat_preview(A), value = A))
	return pick_option(H, "Which boat?", name, rows)

/// Checks that the lift still concerns the pictured boat at its original footprint.
/obj/structure/berth/deck/proc/boat_still_at(obj/structure/vehicleparts/axis/A, way, boat_footprint)
	if (QDELETED(A) || deck_berth_boat_snapshot(A) != boat_footprint)
		return FALSE
	return way ? held() == A : (A in ship_axes) && !craft_at(get_turf(A))

/// Works the capstan only while the chosen boat and movement plan remain current.
/obj/structure/berth/deck/proc/work(datum/vehicle_bay_use/deck_davit/menu, obj/structure/vehicleparts/axis/A, way, boat_footprint, shown_plan)
	if (!menu || menu.site != src || !menu.current() || QDELETED(A))
		return FALSE
	var/mob/living/human/H = menu.operator
	if (!boat_still_at(A, way, boat_footprint))
		to_chat(H, SPAN_NOTICE("The boat has shifted. Open the davit again."))
		return FALSE
	var/list/plan = way ? launch_plan(A, way) : hoist_plan(A)
	if (!islist(plan))
		to_chat(H, SPAN_WARNING("The davit cannot [way ? "lower" : "hoist"] it: [plan]."))
		return FALSE
	var/expected_plan = json_encode(plan)
	if (way && shown_plan != expected_plan)
		to_chat(H, SPAN_NOTICE("The lowering position has changed. Open the davit again."))
		return FALSE
	hoisting = TRUE
	mark_cradle()
	visible_message(SPAN_NOTICE("[H] heaves at the davit's capstan[way ? " to lower \the [A]" : " to hoist \the [A] aboard"]."))
	playsound(loc, 'sound/effects/lever.ogg', 60, TRUE)
	var/done = do_after(H, DECK_HOIST_TIME, src)
	if (QDELETED(src))
		return FALSE
	hoisting = FALSE
	if (!done || !menu.current() || QDELETED(A))
		return FALSE
	if (!boat_still_at(A, way, boat_footprint))
		to_chat(H, SPAN_NOTICE("The boat has shifted. Open the davit again."))
		return FALSE
	var/list/current_plan = way ? launch_plan(A, way) : hoist_plan(A)
	if (!islist(current_plan))
		to_chat(H, SPAN_WARNING("The davit cannot [way ? "lower" : "hoist"] it: [current_plan]."))
		return FALSE
	if (json_encode(current_plan) != expected_plan)
		to_chat(H, SPAN_NOTICE("The destination has changed. Open the davit again."))
		return FALSE
	var/why = way ? launch(way) : hoist(A)
	if (why)
		to_chat(H, SPAN_WARNING("The davit cannot [way ? "lower" : "hoist"] it: [why]."))
		return FALSE
	var/datum/craft/parent = ship()
	visible_message(SPAN_NOTICE(way ? "\The [A] is lowered to the water." : "\The [A] is hoisted aboard[parent ? " the [parent.name]" : ""] and made fast."))
	log_game("[key_name(H)] [way ? "lowered" : "hoisted"] [A] at the davit at [x],[y],[z].")
	return TRUE

// ---- The vehicle ----

/obj/structure/vehicleparts/axis
	var/tmp/obj/structure/berth/deck/cradle

// The davit whose cradle holds this vehicle, or null.
/// Returns the deck davit cradle this vehicle currently sits in, or null.
/obj/structure/vehicleparts/axis/proc/in_cradle()
	if (cradle && (QDELETED(cradle) || cradle.held() != src))
		SET_WEAK(cradle, null)
	if (!cradle && deck_berths.len)
		for (var/obj/structure/berth/deck/D in deck_berths)
			if (D.z == z && get_dist(D, src) <= DECK_BERTH_MAX + 1 && D.held() == src)
				SET_WEAK(cradle, D)
				break
	return cradle

// A boat in a cradle is out of the water and does not sail off the deck.
/obj/structure/vehicleparts/axis/ship/do_vehicle_check()
	if (in_cradle())
		visible_message(SPAN_WARNING("\The [name] is made fast in a davit's cradle. Lower it to the water first."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	return ..()
