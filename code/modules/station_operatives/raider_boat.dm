// ============================================================
// The raider boat (Station Crew: Boarding Operatives)
// ------------------------------------------------------------
// A small craft built from code when raiders come (operatives.dm), so the
// station map carries nothing of it and a round without raiders never has it.
// She is a turf body (craft/turf_body.dm) on the ground storey, the deck the
// reactor stands on, with her bow west, her engines east and a hatch amidships
// on her north and south sides.
//
// She waits at the edge of open space, out of sight of the station. From her
// flight console she swings wide around the station to the column of a
// boarding place, then flies straight in at the hull a tile at a time and
// latches on with a hatch against it. The hatch makes a seal: raiders cut the
// hull from her doorway and the room's air stays in. She backs out the same
// way.
//
// Boarding places are worked out from the map (raider_boat_places): a stretch
// of outer hull she can reach from the north or south edge in a straight
// line, with a room behind the wall her hatch meets. The station shuttle's
// dock and lane are kept clear by RAIDER_BOAT_LANE_GAP tiles, so she can never
// lie in the shuttle's way.
//
// Nobody holds her up (craft/turf_body_way.dm): people in her way are shoved
// ahead or crushed. Something built in her way makes her wait, then turn back.
// Nothing ticks: every step is one timer.
// ============================================================

#define RAIDER_BOAT_STEP 10 // ticks per tile flown
#define RAIDER_BOAT_SWING (15 SECONDS) // the time she takes around the station, out of sight
#define RAIDER_BOAT_WAIT (15 SECONDS) // how long something in her way holds her before she turns back
#define RAIDER_BOAT_MARGIN 2 // the nearest tile to the map's edge she uses
#define RAIDER_BOAT_LANE_GAP 3 // tiles kept clear around the station shuttle's dock and lane
#define RAIDER_BOAT_CONTACT 16 // tiles from the hull at which the station's traffic console sees her

// Her plan, north at the top: # hull, = windscreen, H hatch, E engine, blank open space, and the
// fittings raider_boat_fitting() names. Each row is one string of the same length.
/proc/raider_boat_plan()
	var/static/list/plan = null
	if (!plan)
		plan = list(
			"  ###H###  ",
			" ##s,,,g##E",
			"##s.,,,.s##",
			"=KC.,,X.m#E",
			"##s.,,,.s##",
			" ##b,,,t##E",
			"  ###H###  ")
	return plan

/// Returns what stands on a tile of the plan marked mark, or null.
/proc/raider_boat_fitting(mark)
	switch (mark)
		if ("=")
			return /obj/structure/window/clean/reinforced/metal/raider_boat
		if ("H")
			return /obj/structure/simple_door/habitat_hatch/raider_boat
		if ("E")
			return /obj/structure/raider_engine
		if ("K")
			return /obj/structure/raider_helm
		if ("C")
			return /obj/structure/bed/chair/comfy/black
		if ("s")
			return /obj/structure/closet/dive_locker/raider
		if ("g")
			return /obj/structure/closet/dive_locker/raider_arms
		if ("b")
			return /obj/structure/closet/crate/raider_breaching
		if ("t")
			return /obj/structure/closet/crate/raider_tools
		if ("m")
			return /obj/structure/closet/crate/raider_medical
		if ("X")
			return /obj/structure/scuttling_charge
	return null

/turf/wall/sub_bulkhead/sub_shielding/raider_boat
	name = "boat hull"
	desc = "The dark plating of a small spacecraft. It carries no name and no number."
	color = "#6c7079"

/turf/floor/plating/dark/raider_boat
	name = "boat deck"

/obj/structure/window/clean/reinforced/metal/raider_boat
	name = "windscreen"
	desc = "Thick armoured glass at the bow of a small spacecraft."
	dir = 5

/obj/structure/raider_engine
	name = "boat engine"
	desc = "A rocket engine at the stern of a small spacecraft."
	icon = 'icons/obj/rocket_sections.dmi'
	icon_state = "section_v"
	anchored = TRUE
	density = TRUE
	flammable = FALSE

// Her stern faces east; the sprite's nozzle points down.
/obj/structure/raider_engine/New()
	..()
	transform = matrix(-90, MATRIX_ROTATE)

// ---------------------------------------------------------------- the hull

/datum/craft_body/turfs/raider_boat
	hull_name = "boat"
	glides = TRUE

/datum/craft_body/turfs/raider_boat/takes_along(atom/movable/M)
	return !storey_of(M)

// A place on the hull the boat can latch on to.
/datum/boarding_place
	var/name = ""
	var/x = 0 // the west column of her box
	var/latch_y = 0 // the south row of her box when latched
	var/hold_y = 0 // the same row out at the edge of open space
	var/hatch_side = "north" // the hatch that meets the hull
	var/way_in = 2 // raider_boat_way_in() behind the wall

// Those of a round's raider boat, or null: list(boat).
/proc/raider_boat_holder()
	var/static/list/holder = null
	if (!holder)
		holder = list(null)
	return holder

/// Returns this round's raider boat, or null when there is none.
/proc/raider_boat()
	var/list/holder = raider_boat_holder()
	var/datum/raider_boat/B = holder[1]
	return QDELETED(B) ? null : B

/datum/raider_boat
	var/datum/craft_body/turfs/raider_boat/body = null
	var/list/datum/boarding_place/places = list()
	// "holding" (out at the edge), "swinging" (on her way around), "closing", "latched" or "backing".
	var/leg = "holding"
	var/datum/boarding_place/lane = null // the place whose column she lies in
	var/datum/boarding_place/bound = null // the place she is flying to, null to lie off
	var/tmp/step_timer = null
	var/tmp/held_since = 0 // when something first blocked this step, or 0

/datum/raider_boat/persistence_runtime_var(key)
	return (key in list("step_timer", "held_since")) || ..(key)

/datum/raider_boat/Destroy()
	if (step_timer)
		deltimer(step_timer)
		step_timer = null
	var/list/holder = raider_boat_holder()
	if (holder[1] == src)
		holder[1] = null
	QDEL_NULL(body)
	lane = null
	bound = null
	places.Cut()
	return ..()

// ---------------------------------------------------------------- where she can board

/// TRUE when the boat could lie on T: open space with nothing standing in it on any storey.
/proc/raider_boat_open(turf/T)
	return istype(T, /turf/floor/space) && !(locate(/obj/structure) in T) // any storey: nothing may hang over her either

/// Returns the station shuttle's dock and lane as list(west, south, east, north), or null when there is no shuttle.
/proc/raider_boat_shuttle_lane()
	var/datum/station_shuttle/F = station_shuttle()
	if (!F || !F.marker)
		return null
	var/obj/structure/station_shuttle_hull/M = F.marker
	return list(M.dock_x, M.dock_y, M.dock_x + F.lane + M.width - 1, M.dock_y + M.height - 1)

/// Returns the name of the ground storey room around T without the deck a map may put before it ("Deck 1 - "), or null.
/proc/raider_boat_room_name(turf/T)
	var/datum/compartment/C = compartment_at(T)
	if (!C)
		return null
	for (var/obj/structure/room_description/D in room_description_markers)
		if (length(D.room_name) && isturf(D.loc) && !D.room_storey && compartment_get(D.loc) == C)
			var/deck = findtext(D.room_name, " - ")
			return deck ? copytext(D.room_name, deck + 3) : D.room_name
	return null

/// Returns how well hull wall W can be boarded with a room's floor at inside: 2 with clear floor behind it, 1 with only a loose thing there (a crate to shove aside), 0 for no way in.
/proc/raider_boat_way_in(turf/W, turf/inside)
	if (!istype(W, /turf/wall/sub_bulkhead/hull) || !inside || inside.density || !compartment_at(inside))
		return 0
	. = 2
	for (var/obj/O in inside) // any storey: the storey is checked below
		if (!O.density || storey_of(O))
			continue
		if (O.anchored)
			return 0
		. = 1

/// Works out every place on level z the boat can latch on to, one for each room and side.
/proc/raider_boat_places(z)
	. = list()
	var/list/plan = raider_boat_plan()
	var/wide = length(plan[1])
	var/tall = plan.len
	var/hatch = round(wide / 2) // columns from her west side to her hatches: round() with one number rounds down, so 5 of 11
	// How far her hull reaches up and down in each of her columns.
	var/list/top = list()
	var/list/bottom = list()
	for (var/c in 1 to wide)
		top += 0
		bottom += tall
		for (var/row in 1 to tall)
			if (copytext(plan[row], c, c + 1) == " ")
				continue
			top[c] = max(top[c], tall - row)
			bottom[c] = min(bottom[c], tall - row)
	// The first row something stands in, coming from the south edge and from the north edge.
	var/first = RAIDER_BOAT_MARGIN
	var/last = world.maxy + 1 - RAIDER_BOAT_MARGIN
	var/list/south = list()
	var/list/north = list()
	for (var/x in 1 to world.maxx)
		var/y = first
		while (y <= last && raider_boat_open(locate(x, y, z)))
			y++
		south += y
		y = last
		while (y >= first && raider_boat_open(locate(x, y, z)))
			y--
		north += y
	var/list/shuttle = raider_boat_shuttle_lane()
	var/list/found = list() // "room side" = list of places, west to east
	for (var/x in RAIDER_BOAT_MARGIN to world.maxx + 1 - RAIDER_BOAT_MARGIN - wide + 1)
		var/from_south = world.maxy
		var/from_north = 1
		for (var/c in 1 to wide)
			from_south = min(from_south, south[x + c - 1] - 1 - top[c])
			from_north = max(from_north, north[x + c - 1] + 1 - bottom[c])
		for (var/side in list("north", "south"))
			var/up = side == "north" // her north hatch meets the station's south face
			var/latch = up ? from_south : from_north
			var/hold = up ? first : last - tall + 1
			if (up ? latch <= hold : latch >= hold)
				continue
			if (shuttle && x <= shuttle[3] + RAIDER_BOAT_LANE_GAP && x + wide - 1 >= shuttle[1] - RAIDER_BOAT_LANE_GAP)
				if (min(latch, hold) <= shuttle[4] + RAIDER_BOAT_LANE_GAP && max(latch, hold) + tall - 1 >= shuttle[2] - RAIDER_BOAT_LANE_GAP)
					continue
			var/turf/wall = locate(x + hatch, up ? latch + tall : latch - 1, z)
			var/turf/inside = locate(x + hatch, up ? latch + tall + 1 : latch - 2, z)
			var/way = raider_boat_way_in(wall, inside)
			if (!way)
				continue
			var/room = raider_boat_room_name(inside)
			if (!room)
				continue
			var/datum/boarding_place/P = new
			P.x = x
			P.latch_y = latch
			P.hold_y = hold
			P.hatch_side = side
			P.way_in = way
			P.name = "[room], [up ? "south" : "north"] side"
			var/list/datum/boarding_place/run = found[P.name]
			var/datum/boarding_place/best = run ? run[1] : null
			if (!best || best.way_in < way) // clear floor before a crate
				found[P.name] = list(P)
			else if (best.way_in == way)
				run += P
	for (var/name in found)
		var/list/run = found[name]
		. += run[round((run.len + 1) / 2)] // the middle of the room's wall

// ---------------------------------------------------------------- building her

/// Builds the raider boat out at the edge of open space on level z. Returns her, or null when the station has no place to board or a boat is out already.
/proc/raider_boat_launch(z)
	if (raider_boat())
		return null
	var/list/places = raider_boat_places(z)
	if (!places.len)
		return null
	var/datum/raider_boat/B = new
	B.places = places
	B.lane = pick(places)
	var/list/holder = raider_boat_holder()
	holder[1] = B
	B.build(z)
	return B

/// Lays her hull and fittings at the outer end of her lane.
/datum/raider_boat/proc/build(z)
	var/list/plan = raider_boat_plan()
	var/list/offsets = list()
	body = new
	for (var/row in 1 to plan.len)
		for (var/c in 1 to length(plan[row]))
			var/mark = copytext(plan[row], c, c + 1)
			if (mark == " ")
				continue
			var/turf/T = locate(lane.x + c - 1, lane.hold_y + plan.len - row, z)
			if (!body.open_turf)
				body.open_turf = T.type
			T = T.ChangeTurf(mark == "#" ? /turf/wall/sub_bulkhead/sub_shielding/raider_boat : /turf/floor/plating/dark/raider_boat, FALSE, FALSE)
			var/fitting = raider_boat_fitting(mark)
			if (fitting)
				var/obj/O = new fitting(T)
				if (mark == "C") // the pilot faces the console and the windscreen
					O.set_dir(WEST)
			offsets += list(list(c - 1, plan.len - row))
	body.set_offsets(offsets)
	body.z = z
	body.px = lane.x
	body.py = lane.hold_y
	// Lamps hang on the wall tiles, facing in.
	for (var/list/at in list(list(3, 6, SOUTH), list(7, 6, SOUTH), list(3, 0, NORTH), list(7, 0, NORTH)))
		var/obj/structure/lamp/L = new /obj/structure/lamp/lamp_big/alwayson(locate(body.px + at[1], body.py + at[2], z))
		L.set_dir(at[3])
	compartment_at(cabin()) // her air is there before anyone opens a hatch

/// Takes her apart again with everything aboard, leaving open space. People aboard are left where they are.
/datum/raider_boat/proc/scrap()
	for (var/turf/T in body.cells())
		for (var/atom/movable/A in T) // any storey: takes_along() checks the storey
			if (!isliving(A) && !isobserver(A) && A.craft_cargo() && body.takes_along(A))
				qdel(A)
		T.ChangeTurf(body.open_turf, FALSE, FALSE)
	qdel(src)

/// Returns a tile in the middle of her cabin.
/datum/raider_boat/proc/cabin()
	return locate(body.px + 5, body.py + 3, body.z)

/// TRUE when room C is her cabin.
/datum/raider_boat/proc/is_cabin(datum/compartment/C)
	return C.turfs.len && !C.storeys[1] && body.contains(C.turfs[1])

/// Returns the clear tiles of her cabin, for people to start on.
/datum/raider_boat/proc/berths()
	. = list()
	for (var/turf/T in body.cells())
		if (T.density || !(T in range(2, cabin())))
			continue
		var/clear = TRUE
		for (var/atom/movable/A in T) // any storey: she lies on the ground storey, with nothing over her
			if (A.density)
				clear = FALSE
		if (clear)
			. += T

/// Returns her flight console, or null when it is gone.
/datum/raider_boat/proc/helm()
	for (var/turf/T in body.cells())
		. = locate(/obj/structure/raider_helm) in T // any storey: her own tiles, with nothing over them
		if (.)
			return

/// Returns TRUE when A is aboard her, a locker or crate in her included.
/datum/raider_boat/proc/carries(atom/A)
	var/atom/holder = A
	while (holder && holder.loc && !isturf(holder.loc))
		holder = holder.loc
	return holder && body.contains(get_turf(holder)) && !storey_of(holder)

/// Returns everyone living aboard her.
/datum/raider_boat/proc/aboard()
	. = list()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat != DEAD && carries(H))
			. += H

/// TRUE while she lies clear of the station's hull.
/datum/raider_boat/proc/cast_off()
	return leg != "latched"

/// Returns the minds of everyone alive aboard the raider boat while she is cast off, crew who took her included.
/proc/raider_boat_escapees()
	. = list()
	var/datum/raider_boat/B = raider_boat()
	if (!B || !B.cast_off())
		return
	for (var/mob/living/human/H in B.aboard())
		if (H.mind)
			. += H.mind

/// Tells those aboard her.
/datum/raider_boat/proc/tell_cabin(text)
	for (var/mob/living/human/H in aboard())
		to_chat(H, SPAN_NOTICE(text))

// ---------------------------------------------------------------- hatches

/// Returns her hatches.
/datum/raider_boat/proc/hatches()
	. = list()
	for (var/turf/T in body.cells())
		var/obj/structure/simple_door/habitat_hatch/raider_boat/D = locate() in T // any storey: her own tiles, with nothing over them
		if (D)
			. += D

/// Shuts her hatches. Returns why one cannot shut, or null.
/datum/raider_boat/proc/shut_hatches()
	for (var/obj/structure/simple_door/habitat_hatch/raider_boat/D in hatches())
		if (!D.density && !D.isSwitchingStates && D.door_doorway_blocked())
			return "Something in the hatchway keeps \the [D] from shutting."
	for (var/obj/structure/simple_door/habitat_hatch/raider_boat/D in hatches())
		if (!D.density && !D.isSwitchingStates)
			D.Close()
	return null

/// TRUE when every hatch she still has is shut.
/datum/raider_boat/proc/sealed()
	for (var/obj/structure/simple_door/D in hatches())
		if (!D.density || D.isSwitchingStates)
			return FALSE
	return TRUE

/// TRUE while she is moving, or about to.
/datum/raider_boat/proc/under_way()
	return leg != "holding" && leg != "latched"

/obj/structure/simple_door/habitat_hatch/raider_boat
	name = "boat hatch"
	desc = "A pressure hatch in the side of a small spacecraft. Latched on to a hull it seals against it. It stays shut while the boat is flying."

/// Returns TRUE when the hatch stays shut because the boat is under way.
/obj/structure/simple_door/habitat_hatch/raider_boat/proc/boat_refuses(mob/user)
	var/datum/raider_boat/B = raider_boat()
	if (state || !B || !B.under_way() || !B.carries(src))
		return FALSE
	if (user)
		to_chat(user, SPAN_WARNING("\The [src] stays shut while the boat is flying."))
	return TRUE

/obj/structure/simple_door/habitat_hatch/raider_boat/canOpen(mob/user)
	return !boat_refuses(user) && ..()

/obj/structure/simple_door/habitat_hatch/raider_boat/door_held_shut(mob/user)
	return boat_refuses(user) || ..()

// ---------------------------------------------------------------- flying

/// Sets her off to boarding place P. Returns why she cannot go, or null.
/datum/raider_boat/proc/fly_to(datum/boarding_place/P)
	if (!(P in places))
		return "The boat has no course to there."
	if (under_way())
		return "The boat is already under way."
	if (leg == "latched" && P == lane)
		return "The boat is latched on there already."
	return set_off(P)

/// Casts her off, or breaks off her approach, and takes her out to the edge of open space. Returns why she cannot go, or null.
/datum/raider_boat/proc/lie_off()
	switch (leg)
		if ("holding")
			return "The boat is lying off already."
		if ("swinging", "backing")
			bound = null
			return null
		if ("closing")
			bound = null
			leg = "backing"
			held_since = 0
			tell_cabin("The boat breaks off and backs away from the station.")
			return null
	return set_off(null)

/// Shuts her hatches and starts her toward P, or out to lie off.
/datum/raider_boat/proc/set_off(datum/boarding_place/P)
	var/why = shut_hatches()
	if (why)
		return why
	bound = P
	held_since = 0
	if (leg == "latched")
		leg = "backing"
		tell_cabin("The clamps let go and the boat backs away from the hull.")
	else if (P == lane)
		leg = "closing"
		tell_cabin("The boat turns in toward the station: [P.name].")
	else
		swing()
		return null
	next_step(2 SECONDS)
	return null

/datum/raider_boat/proc/next_step(delay)
	if (step_timer)
		deltimer(step_timer)
	step_timer = addtimer(CALLBACK(src, PROC_REF(fly_step)), delay, TIMER_STOPPABLE)

/// Takes her around the station, far out, to the lane of the place she is bound for.
/datum/raider_boat/proc/swing()
	leg = "swinging"
	held_since = 0
	tell_cabin("The boat swings wide around the station. It takes [RAIDER_BOAT_SWING / 10] seconds.")
	next_step(RAIDER_BOAT_SWING)

/// One step of her flight.
/datum/raider_boat/proc/fly_step()
	step_timer = null
	if (!under_way())
		return
	// She moves only once every hatch has finished closing.
	if (!sealed())
		var/why = shut_hatches()
		if (why)
			// Whoever stands there keeps her where she is.
			leg = body.py == lane.latch_y ? "latched" : "holding"
			bound = null
			tell_cabin("[why] The boat stays where she is.")
			return
		next_step(5)
		return
	if (leg == "swinging")
		if (!bound) // called off on the way
			leg = "holding"
			tell_cabin("The boat lies off the station.")
			return
		if (move_to(bound.x, bound.hold_y))
			lane = bound
			leg = "closing"
			tell_cabin("The boat turns in toward the station: [lane.name].")
			next_step(RAIDER_BOAT_STEP)
		else
			blocked()
		return
	var/goal = leg == "closing" ? lane.latch_y : lane.hold_y
	if (body.py != goal)
		var/dy = goal > body.py ? 1 : -1
		body.clear_way(0, dy, RAIDER_BOAT_STEP)
		if (!move_to(body.px, body.py + dy, RAIDER_BOAT_STEP))
			blocked()
			return
	if (body.py == goal)
		arrived()
	else
		next_step(RAIDER_BOAT_STEP)

/// Moves her so the south-west corner of her box is at x, y, with her cabin's own air. Returns FALSE when she is blocked.
/datum/raider_boat/proc/move_to(x, y, glide = 0)
	var/list/old = body.cells()
	var/list/air = body.cabin_air(cabin())
	body.glide_time = glide
	. = body.shift(x, y, body.z)
	body.glide_time = 0
	if (!.)
		return
	held_since = 0
	body.cabin_moved(old, air, cabin())

/// Something stands in her way: she waits, then turns back, or swings clear of it when she was backing out.
/datum/raider_boat/proc/blocked()
	if (!held_since)
		held_since = world.time
		log_game("Raider boat: held at [body.px],[body.py] ([body.last_refusal]).")
		tell_cabin("The boat stops: [body.last_refusal].")
	if (world.time - held_since >= RAIDER_BOAT_WAIT)
		switch (leg)
			if ("swinging")
				leg = "holding"
				bound = null
				tell_cabin("The way in stays blocked. The boat lies off where she was.")
				return
			if ("closing")
				leg = "backing"
				bound = null
				held_since = 0
				tell_cabin("The way in stays blocked. The boat turns back.")
			if ("backing")
				if (move_to(lane.x, lane.hold_y))
					arrived()
					return
	next_step(1 SECOND)

/// She has reached the end of this leg.
/datum/raider_boat/proc/arrived()
	if (leg == "closing")
		leg = "latched"
		bound = null
		log_game("Raider boat: latched on at [lane.name].")
		tell_cabin("The boat latches on to the hull at the [lane.name]. Open the [lane.hatch_side] hatch and cut through the wall.")
		return
	if (bound && bound != lane)
		swing()
		return
	if (bound) // sent back in to the place she had just left
		leg = "closing"
		next_step(RAIDER_BOAT_STEP)
		return
	leg = "holding"
	tell_cabin(status())

/// Returns the tiles between her and the hull she is off, or null while she is too far out for the station's traffic console to see.
/datum/raider_boat/proc/tiles_off()
	if (leg == "swinging")
		return null
	. = abs(lane.latch_y - body.py)
	// Always out of sight at the outer end, however short her lane is.
	if (. > min(RAIDER_BOAT_CONTACT, abs(lane.latch_y - lane.hold_y) - 1))
		return null

/// Returns what her console says she is doing.
/datum/raider_boat/proc/status()
	switch (leg)
		if ("holding")
			return "The boat lies off the station, out of sight."
		if ("swinging")
			return "The boat is swinging wide around the station[bound ? " to the [bound.name]" : ""]."
		if ("closing")
			return "The boat is closing on the [lane.name], [abs(lane.latch_y - body.py)] tile\s off."
		if ("latched")
			return "The boat is latched on at the [lane.name]. Her [lane.hatch_side] hatch is against the hull."
	return "The boat is backing away from the [lane.name][bound ? ", bound for the [bound.name]" : ""]."

// ---------------------------------------------------------------- the console

/obj/item/boat_key
	name = "boat key"
	desc = "The starting key of a small spacecraft, on a plain steel tag. Her flight console works only for someone carrying one."
	icon = 'icons/obj/structures/scuttling_charge.dmi'
	icon_state = "boat_key"
	item_state = "key"
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_POCKET
	dropsound = 'sound/effects/drop_knife.ogg'

/obj/structure/raider_helm
	name = "flight console"
	desc = "Flies the boat, which has no transponder. Pick a place on the station's hull and she latches on there, or have her cast off and lie out of sight."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	flammable = FALSE

/obj/structure/raider_helm/New()
	..()
	overlays += image('icons/obj/computers.dmi', "radar_screen")
	space_traffic_register(src)

/obj/structure/raider_helm/Destroy()
	space_traffic_unregister(src)
	return ..()

// A radar sees the boat no sooner than the traffic control console does (station_contacts.dm).
/obj/structure/raider_helm/traffic_flying()
	var/datum/raider_boat/B = raider_boat()
	return B && !isnull(B.tiles_off())

/obj/structure/raider_helm/examine(mob/user, distance)
	..()
	var/datum/raider_boat/B = raider_boat()
	if (B)
		to_chat(user, SPAN_NOTICE(B.status()))

/// Returns TRUE when user carries a key to the boat.
/obj/structure/raider_helm/proc/has_key(mob/living/user)
	return objective_holds_type(user, /obj/item/boat_key) // antagonists/objective.dm

/// Returns the orders the console takes now: each label = the boarding place it flies to, or null to lie off.
/obj/structure/raider_helm/proc/orders(datum/raider_boat/B)
	. = list()
	if (B.leg == "latched")
		.["Cast off and lie out of sight"] = null
	else if (B.under_way())
		.["Break off and lie out of sight"] = null
		return
	for (var/datum/boarding_place/P in B.places)
		if (B.leg != "latched" || P != B.lane)
			.["Board at the [P.name]"] = P

/obj/structure/raider_helm/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	var/datum/raider_boat/B = raider_boat()
	if (!B || !B.carries(src))
		to_chat(user, SPAN_WARNING("\The [src] is dead."))
		return
	to_chat(user, SPAN_NOTICE(B.status()))
	if (!has_key(user))
		to_chat(user, SPAN_WARNING("The console needs one of the boat's keys."))
		return
	var/list/choices = orders(B)
	var/pick = player_input(user, "[B.status()] Where to?", name, null, "anything", choices, TRUE)
	if (!pick || QDELETED(B) || user.incapacitated() || !within_reach(user, src) || !has_key(user))
		return
	var/datum/boarding_place/P = choices[pick]
	var/why = P ? B.fly_to(P) : B.lie_off()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return
	log_game("Raider boat: [key_name(user)] ordered \"[pick]\".")

#undef RAIDER_BOAT_STEP
#undef RAIDER_BOAT_SWING
#undef RAIDER_BOAT_WAIT
#undef RAIDER_BOAT_MARGIN
#undef RAIDER_BOAT_LANE_GAP
#undef RAIDER_BOAT_CONTACT
