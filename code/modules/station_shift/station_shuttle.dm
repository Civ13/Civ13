// ============================================================
// The station shuttle (Station Crew)
// ------------------------------------------------------------
// The station shuttle is a hull of its own: a turf body (craft/turf_body.dm)
// laid on the map docked against the Escape Shuttle Dock, marked by a
// /obj/structure/station_shuttle_hull on one of its tiles. Its deck may be a
// storey (the station's dock is on Deck 3): her tiles are open space on the
// ground and her floors, walls, hatches and seats are pieces of that storey,
// carried with her like any cargo.
//
// When she leaves (station_shift.dm) she flies a straight lane out to a
// holding point in open space, a tile at a step, and back again when it is
// time to dock. Whoever rides with her moves with her. The join points
// aboard and the cabin box (escape_dock) move with her, so newcomers always
// join inside her, wherever she is.
//
// She is built from the marker the first time anyone asks for her, and her
// dock is kept on the marker, so a world saved while she was away still
// knows where to bring her back. A tile in her way (someone floating in the
// lane) holds her until it clears.
// ============================================================

#define STATION_SHUTTLE_STEP 5   // Ticks per tile flown.
#define STATION_SHUTTLE_BY_EYE 15 // Ticks per tile flying in with no lit approach beacon at her dock (station_traffic.dm).
#define STATION_SHUTTLE_LANE 14  // Tiles from the dock to the holding point.
#define STATION_SHUTTLE_SWING (20 SECONDS) // How long something in her lane holds her before she swings wide around it.

/obj/structure/station_shuttle_hull
	name = "station shuttle hull"
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "x2"
	invisibility = 101
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	flammable = FALSE
	// Her box: west and south are the tiles from this marker to her south-west corner.
	var/west = 0
	var/south = 0
	var/width = 1
	var/height = 1
	// Her corner when docked, set the first time she is built.
	var/dock_x = 0
	var/dock_y = 0

/obj/structure/station_shuttle_hull/New()
	..()
	icon = null // seen only in the map editor
	var/list/all = station_shuttle_hulls()
	all |= src

/obj/structure/station_shuttle_hull/Destroy()
	var/list/all = station_shuttle_hulls()
	all -= src
	return ..()

/obj/structure/station_shuttle_hull/ex_act(severity)
	return

/obj/structure/station_shuttle_hull/attackby(obj/item/W, mob/user)
	return

/// Every station shuttle hull marker.
/proc/station_shuttle_hulls()
	var/static/list/hulls = null
	if (!hulls)
		hulls = list()
	return hulls

/datum/craft_body/turfs/station_shuttle
	hull_name = "station shuttle"
	glides = TRUE
	// Her deck's storey: the storeys above and below her (other decks' airlocks and ports) stay put.
	var/deck = 0

/datum/craft_body/turfs/station_shuttle/takes_along(atom/movable/M)
	return !deck || storey_of(M) == deck

/datum/station_shuttle
	LAZY_VAR(/obj/structure/station_shuttle_hull, marker)
	var/datum/craft_body/turfs/station_shuttle/body = null
	var/lane = STATION_SHUTTLE_LANE
	var/tmp/target_x = 0
	var/tmp/datum/callback/on_arrival = null
	var/tmp/step_timer = null
	var/tmp/held = FALSE    // Waiting for a tile in her way to clear.
	var/tmp/held_since = 0
	var/tmp/told_admins = FALSE
	var/tmp/pace = STATION_SHUTTLE_STEP // Ticks per tile on this trip.
	var/broken = null       // Why she could not be built, or null.

/datum/station_shuttle/persistence_runtime_var(key)
	return (key in list("target_x", "on_arrival", "step_timer", "held", "held_since", "told_admins", "pace")) || ..(key)

/datum/station_shuttle_holder
	var/datum/station_shuttle/shuttle = null

/proc/station_shuttle_holder()
	var/static/datum/station_shuttle_holder/holder = null
	if (!holder)
		holder = new
	return holder

/// Returns the station shuttle, building it from its marker the first time; null when the map has none.
/proc/station_shuttle()
	var/datum/station_shuttle_holder/H = station_shuttle_holder()
	if (H.shuttle && !QDELETED(H.shuttle.marker))
		return H.shuttle.broken ? null : H.shuttle
	H.shuttle = null
	var/list/hulls = station_shuttle_hulls()
	for (var/obj/structure/station_shuttle_hull/M in hulls)
		if (QDELETED(M) || !isturf(M.loc))
			continue
		var/datum/station_shuttle/S = new
		S.build(M)
		H.shuttle = S
		if (S.broken)
			log_game("Station shuttle: not built ([S.broken]).")
			return null
		return S
	return null

/// Makes her body from the marker's box. Sets broken when a tile of her box is not open space.
/datum/station_shuttle/proc/build(obj/structure/station_shuttle_hull/M)
	SET_LAZY(marker, M)
	var/turf/T = get_turf(M)
	var/turf/corner = locate(T.x - M.west, T.y - M.south, T.z)
	if (!corner)
		broken = "her box runs off the map"
		return
	if (!M.dock_x)
		M.dock_x = corner.x
		M.dock_y = corner.y
	body = new
	body.open_turf = corner.type
	body.deck = M.storey_fitting
	body.z = corner.z
	body.px = corner.x
	body.py = corner.y
	var/list/offsets = list()
	for (var/dx in 0 to M.width - 1)
		for (var/dy in 0 to M.height - 1)
			var/turf/D = locate(corner.x + dx, corner.y + dy, corner.z)
			if (!D || D.type != body.open_turf)
				broken = "her tile at [corner.x + dx],[corner.y + dy] is not open space"
				return
			offsets += list(list(dx, dy))
	body.set_offsets(offsets)

/// TRUE while she lies at her dock.
/datum/station_shuttle/proc/at_dock()
	return body.px == marker.dock_x && body.py == marker.dock_y && !step_timer

/// Returns TRUE when she is out at her holding point and not flying.
/datum/station_shuttle/proc/at_holding()
	return body.px == marker.dock_x + lane && !step_timer

/// The storey her deck is on.
/datum/station_shuttle/proc/deck_storey()
	return marker.storey_fitting

/// Returns the box she sweeps between her dock and her holding point, a tile over on every side, as list(west, south, east, north), or null.
/datum/station_shuttle/proc/lane_box()
	if (!marker || QDELETED(marker) || !body)
		return null
	return list(marker.dock_x + min(0, lane) - 1, marker.dock_y - 1, marker.dock_x + max(0, lane) + marker.width, marker.dock_y + marker.height)

/// Flies her out to the holding point, then calls back. She waits for her hatches to shut first.
/datum/station_shuttle/proc/fly_out(datum/callback/arrival)
	fly_to(marker.dock_x + lane, arrival, 2 SECONDS)

/// Flies her back to her dock, then calls back.
/datum/station_shuttle/proc/fly_home(datum/callback/arrival)
	var/by_eye = !station_approach_lit(src) // station_traffic.dm
	if (by_eye && body.px != marker.dock_x)
		var/datum/station_shift/S = station_shift()
		S?.tell_cabin("The autopilot finds no approach beacon at the dock and brings the shuttle in slowly.")
	fly_to(marker.dock_x, arrival, STATION_SHUTTLE_STEP, by_eye ? STATION_SHUTTLE_BY_EYE : STATION_SHUTTLE_STEP)

/// Returns TRUE when she is flying in slowly with no lit approach beacon at her dock.
/datum/station_shuttle/proc/by_eye()
	return pace > STATION_SHUTTLE_STEP

/// Flies her along her lane to column x and calls back on arrival (at once when she is there). She sets off after delay ticks and takes step ticks a tile.
/datum/station_shuttle/proc/fly_to(x, datum/callback/arrival, delay = STATION_SHUTTLE_STEP, step = STATION_SHUTTLE_STEP)
	// A trip cut short still ends: those riding out on it are gone (station_shift.dm).
	if (on_arrival)
		arrived()
	target_x = x
	on_arrival = arrival
	pace = max(STATION_SHUTTLE_STEP, step)
	clear_hold()
	if (step_timer)
		deltimer(step_timer)
		step_timer = null
	if (body.px == target_x)
		arrived()
		return
	step_timer = addtimer(CALLBACK(src, PROC_REF(fly_step)), delay, TIMER_STOPPABLE)

/// One tile along the lane. Waits a second when something is in her way.
/datum/station_shuttle/proc/fly_step()
	step_timer = null
	// She leaves her dock only once every hatch has finished closing.
	if (body.px == marker.dock_x && !escape_hatches_sealed())
		escape_hatches_open(FALSE)
		step_timer = addtimer(CALLBACK(src, PROC_REF(fly_step)), 5, TIMER_STOPPABLE)
		return
	var/dx = target_x > body.px ? 1 : -1
	clear_way(dx)
	var/list/old = body.cells()
	var/list/cabin_air = cabin_air()
	body.glide_time = pace
	var/moved = body.shift(body.px + dx, body.py, body.z)
	body.glide_time = 0
	if (!moved)
		if (!held)
			held = TRUE
			held_since = world.time
			log_game("Station shuttle: held at [body.px],[body.py] ([body.last_refusal]).")
			warn_lane(dx)
		if (world.time - held_since >= STATION_SHUTTLE_SWING && swing_wide())
			return
		step_timer = addtimer(CALLBACK(src, PROC_REF(fly_step)), 1 SECOND, TIMER_STOPPABLE)
		return
	clear_hold()
	moved_by(old, dx, cabin_air)
	if (body.px == target_x)
		arrived()
		return
	step_timer = addtimer(CALLBACK(src, PROC_REF(fly_step)), pace, TIMER_STOPPABLE)

/// Tells anyone on her deck in the tiles ahead of her to get clear.
/datum/station_shuttle/proc/warn_lane(dx)
	var/deck = deck_storey()
	for (var/turf/T in body.cells())
		var/turf/ahead = locate(T.x + dx, T.y, T.z)
		if (!ahead || body.contains(ahead))
			continue
		for (var/mob/living/M in ahead) // any storey: the storey is checked below
			if (storey_of(M) == deck)
				to_chat(M, SPAN_WARNING("The station shuttle is coming through. Get clear of her path!"))

/// Nobody holds her up: anyone in the tiles she steps into next is shoved a tile ahead of her, or crushed where there is no room.
/datum/station_shuttle/proc/clear_way(dx)
	for (var/turf/T in body.cells())
		var/turf/ahead = locate(T.x + dx, T.y, T.z)
		if (!ahead || body.contains(ahead))
			continue
		shove_from(ahead, locate(ahead.x + dx, ahead.y, ahead.z), dx, pace)

/// Shoves everyone she would hit on tile from onto tile onto (gliding over glide ticks), or crushes them when onto has no room.
/datum/station_shuttle/proc/shove_from(turf/from, turf/onto, dx, glide = 0)
	for (var/mob/living/M in from) // any storey: takes_along() checks her deck
		if (M.loc != from || QDELETED(M) || !body.takes_along(M))
			continue
		if (room_for(onto))
			body.craft_step_move(M, onto, dx, 0, glide)
			to_chat(M, SPAN_DANGER("The station shuttle slams into you and shoves you along!"))
			log_game("Station shuttle: shoved [key_name(M)] from [from.x],[from.y] to [onto.x],[onto.y].")
		else
			crush(M)

/// Returns TRUE when someone shoved by her can land on T: a tile outside her hull that nothing solid of her deck fills.
/datum/station_shuttle/proc/room_for(turf/T)
	if (!T || T.density || body.contains(T))
		return FALSE
	for (var/atom/movable/A in T) // any storey: takes_along() checks her deck
		if (A.density && !isliving(A) && body.takes_along(A))
			return FALSE
	return TRUE

/// Crushes M between her and something solid.
/datum/station_shuttle/proc/crush(mob/living/M)
	M.visible_message(SPAN_DANGER("[M] is crushed by the station shuttle!"), SPAN_DANGER("The station shuttle crushes you!"))
	log_game("Station shuttle: crushed [key_name(M)] at [M.x],[M.y].")
	M.gib()

/// Ends a hold: the next thing in her way starts a fresh wait, warning and admin notice.
/datum/station_shuttle/proc/clear_hold()
	held = FALSE
	held_since = 0
	told_admins = FALSE

/// Something in her lane has held her too long: she swings wide around it and comes in at the end of her trip at once.
/// Returns TRUE when she got there; FALSE when she cannot move there now, usually because the end of her trip is blocked too
/// (admins are told once per hold), or because the world is saving.
/datum/station_shuttle/proc/swing_wide()
	var/list/old = body.cells()
	var/list/cabin_air = cabin_air()
	var/from_x = body.px
	clear_landing(target_x - from_x)
	if (!body.shift(target_x, body.py, body.z))
		if (!told_admins)
			told_admins = TRUE
			message_admins("The station shuttle is stuck at [body.px],[body.py] and cannot reach column [target_x]: [body.last_refusal]")
		return FALSE
	clear_hold()
	log_game("Station shuttle: swung wide from [from_x] to [target_x] around something in her lane.")
	moved_by(old, target_x - from_x, cabin_air)
	arrived()
	return TRUE

/// Before a swing of dx tiles: anyone standing where she will come in is shoved out past her far edge, or crushed.
/datum/station_shuttle/proc/clear_landing(dx)
	var/way = dx > 0 ? 1 : -1
	var/list/rows = list()
	for (var/turf/T in body.cells())
		var/turf/L = locate(T.x + dx, T.y, T.z)
		if (!L || body.contains(L))
			continue
		var/key = "[L.y]"
		if (!rows[key] || (way > 0 ? L.x > rows[key] : L.x < rows[key]))
			rows[key] = L.x
	for (var/turf/T in body.cells())
		var/turf/L = locate(T.x + dx, T.y, T.z)
		if (!L || body.contains(L))
			continue
		shove_from(L, locate(rows["[L.y]"] + way, L.y, L.z), way)

/datum/station_shuttle/proc/arrived()
	var/datum/callback/C = on_arrival
	on_arrival = null
	C?.Invoke()

/// Returns her sealed cabin's air before a step (list of tiles, oxygen, co2, inert, temperature), or null when it is not a sealed room yet.
/datum/station_shuttle/proc/cabin_air()
	var/datum/compartment/C = compartment_get(get_turf(marker), deck_storey()) // compartments.dm
	if (!C || C.gone || C.breaches)
		return null
	C.settle()
	return list(C.turfs.len, C.air.oxygen, C.air.co2, C.air.inert, C.air.temperature)

/// After a step of dx: her join points follow her, the rooms she left and entered are found again, and her sealed cabin keeps its own air.
/datum/station_shuttle/proc/moved_by(list/old, dx, list/cabin_air = null)
	var/list/was = list()
	for (var/turf/T in old)
		was[T] = TRUE
	latejoin_points_moved(was, dx, 0)
	for (var/turf/T in old)
		compartment_barrier_changed(T) // compartments.dm
	for (var/turf/T in body.cells())
		compartment_barrier_changed(T)
	if (!cabin_air)
		return
	// Rooms are found by tile, so the cabin's air would be shared out by where it was: it goes with her instead.
	compartment_flush()
	var/datum/compartment/C = compartment_at(get_turf(marker), deck_storey())
	if (!C || C.breaches || C.turfs.len != cabin_air[1])
		return
	C.air.oxygen = cabin_air[2]
	C.air.co2 = cabin_air[3]
	C.air.inert = cabin_air[4]
	C.air.temperature = cabin_air[5]
	C.settled_at = world.time

/// Moves every join point standing on one of the turfs in was by dx, dy, with its storey (a hull carrying them moved).
/proc/latejoin_points_moved(list/was, dx, dy)
	var/list/storeys = latejoin_storeys() // storey_spawns.dm
	for (var/name in latejoin_turfs)
		var/list/spots = latejoin_turfs[name]
		if (!islist(spots))
			continue
		var/list/storey_of_spot = storeys[name]
		var/list/moved_storeys = list()
		for (var/i in 1 to spots.len)
			var/turf/T = spots[i]
			if (!was[T])
				continue
			var/turf/N = locate(T.x + dx, T.y + dy, T.z)
			if (!N)
				continue
			spots[i] = N
			if (storey_of_spot && storey_of_spot[T])
				moved_storeys[N] = storey_of_spot[T]
				storey_of_spot -= T
		for (var/turf/N in moved_storeys)
			storey_of_spot[N] = moved_storeys[N]

#undef STATION_SHUTTLE_STEP
#undef STATION_SHUTTLE_BY_EYE
#undef STATION_SHUTTLE_LANE
#undef STATION_SHUTTLE_SWING
