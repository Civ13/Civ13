// ============================================================
// The Loom's air unit, and finding what keeps a room open
// ------------------------------------------------------------
// The unit stands on the floor of a printed room. While its room is closed
// (compartments.dm) it fills it: oxygen out of its own bottle, the rest
// filtered from the thin air outside, and it warms the room and takes out the
// carbon dioxide. The bottle starts full, enough to fill a room of fourteen
// tiles once, and a transfer hose (space/tank_transfer.dm) fills it again from
// an oxygen tank or a landed lander.
//
// While the room is open it holds the bottle back, says what is missing and
// where, and lets a puff of mist out at each open place it finds.
//
// The room settles its own air and runs the unit's work() then; the unit
// only looks at it every few seconds to say when something changed.
// ============================================================

#define AIR_UNIT_BOTTLE 300
// What a full room holds, in kPa.
#define AIR_UNIT_OXYGEN 21
#define AIR_UNIT_INERT 80
// kPa-tiles a second: nine tiles fill in about a minute.
#define AIR_UNIT_OXYGEN_RATE 3.4
#define AIR_UNIT_INERT_RATE 13
#define AIR_UNIT_WARM_RATE 1.5
#define AIR_UNIT_WARM_C 20
#define AIR_UNIT_SCRUB_RATE 0.2
#define AIR_UNIT_CO2 0.4
// The least that can be breathed (habitat_ledger.dm), for the time it says is left.
#define AIR_UNIT_BREATHE_OXYGEN 16
#define AIR_UNIT_BREATHE_KPA 60
// Warm enough to say the air is good, and what it may fall to before that is taken back.
#define AIR_UNIT_GOOD_C 10
#define AIR_UNIT_CHILLED_C 5
#define AIR_UNIT_LOOK 20
#define AIR_UNIT_LOOK_STEADY 60
#define AIR_UNIT_HATCH_TIME 50 // a hatch may stand open this long before it says so
#define AIR_UNIT_PUFFS 4
#define AIR_UNIT_NAMED 3

// ---------------------------------------------------------------- what is open

/// Returns the open places of the room turf T is in on storey, nearest first, as list(turf, what is missing). Empty when it is closed.
/proc/room_leaks(turf/T, storey = 0)
	. = list()
	if (!istype(T))
		return
	var/datum/compartment/R = compartment_at(T, storey)
	if (!R)
		var/turf/floor/printed/F = T
		. += list(list(T, istype(F) || printed_side_at(T) ? "no roof" : (T.barren_open_ground() ? "no floor and roof" : "nothing around it")))
		return
	if (!R.breaches)
		return
	var/list/found = list()
	for (var/list/V in R.vents)
		var/turf/inside = V[1]
		if (printed_open_hatch_at(inside, V[2]))
			found[inside] = "open hatch"
			continue
		for (var/d in cardinal)
			var/turf/N = get_step(inside, d)
			if (!N || found[N] || !compartment_cell_vacuum(N, V[2]))
				continue
			found[N] = room_leak_kind(N, inside, V[2])
	// Nearest first: that is where someone reading the unit can start.
	while (found.len)
		var/turf/nearest = null
		var/least = INFINITY
		for (var/turf/N in found)
			var/far = (N.x - T.x) ** 2 + (N.y - T.y) ** 2
			if (far < least)
				least = far
				nearest = N
		. += list(list(nearest, found[nearest]))
		found -= nearest

/// Returns what is missing at turf N, open to the room's tile inside.
/proc/room_leak_kind(turf/N, turf/inside, storey)
	if (printed_open_hatch_at(N, storey))
		return "open hatch"
	if (storey_locate_at(/obj/structure/window_frame/printed, N, storey) || storey_locate_at(/obj/structure/window_frame/printed, inside, storey))
		return "broken window"
	return istype(N, /turf/floor/printed) ? "no roof" : "no wall"

/// Returns the open hatch or door on turf T's storey, or null.
/proc/printed_open_hatch_at(turf/T, storey)
	var/obj/structure/simple_door/D = storey_locate_at(/obj/structure/simple_door, T, storey)
	return D && !D.density ? D : null

/// Returns where turf there is, seen from turf here, for players: "2 tiles north, 1 east" or "right here".
/proc/tile_offset_text(turf/here, turf/there)
	var/dx = there.x - here.x
	var/dy = there.y - here.y
	var/list/words = list()
	if (dy)
		words += "[abs(dy)] tile[abs(dy) == 1 ? "" : "s"] [dy > 0 ? "north" : "south"]"
	if (dx)
		words += dy ? "[abs(dx)] [dx > 0 ? "east" : "west"]" : "[abs(dx)] tile[abs(dx) == 1 ? "" : "s"] [dx > 0 ? "east" : "west"]"
	return words.len ? jointext(words, ", ") : "right here"

/// Returns list room_leaks() found, as seen from turf here, as a line for players: "no wall 2 tiles north; open hatch 1 tile east".
/proc/room_leak_text(turf/here, list/leaks)
	var/list/words = list()
	for (var/i in 1 to min(leaks.len, AIR_UNIT_NAMED))
		var/list/L = leaks[i]
		words += "[L[2]] [tile_offset_text(here, L[1])]"
	if (leaks.len > AIR_UNIT_NAMED)
		words += "and [leaks.len - AIR_UNIT_NAMED] more"
	return jointext(words, "; ")

/// A puff of mist that drifts off an open place in a room.
/obj/effect/effect/loom_puff
	name = "mist"
	icon = 'icons/obj/loom.dmi'
	icon_state = "puff"
	pixel_x = -16
	layer = MOB_LAYER + 0.1
	anchored = TRUE

// It is gone in seconds, so one caught by a save goes at once.
/obj/effect/effect/loom_puff/after_load()
	..()
	qdel(src)

/// Lets a puff of mist rise at turf T for everyone near it.
/proc/loom_puff_at(turf/T)
	var/obj/effect/effect/loom_puff/P = new(T)
	P.alpha = 0
	animate(P, alpha = 170, pixel_z = 4, time = 8, easing = SINE_EASING)
	animate(alpha = 0, pixel_z = 14, time = 17, easing = SINE_EASING)
	free_view_passing(P)
	QDEL_IN(P, 26)
	return P

// ---------------------------------------------------------------- the unit

/obj/structure/life_support/air_unit
	name = "air unit"
	desc = "Fills the closed room it stands in with air and keeps it warm. Its oxygen comes from the bottle on its back; the rest it filters from outside."
	icon = 'icons/obj/loom.dmi' // tests/sprites/create_loom.py
	icon_state = "air_open"
	pixel_x = -16
	tilt_icon = 'icons/obj/loom_tilt.dmi'
	tilt_state = "*"
	tilt_foot = 40
	density = FALSE
	powerneeded = 0 // a cell of its own
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	/// Oxygen left in its bottle, in kPa-tiles.
	var/bottle = AIR_UNIT_BOTTLE
	/// What it last said about its room: "open", "filling", "dry", "good" or null before it looked.
	var/tmp/told = null
	var/tmp/looking = FALSE
	/// TRUE when it found only a hatch open and waits to see it shut again.
	var/tmp/hatch_seen = FALSE

/obj/structure/life_support/air_unit/New()
	..()
	set_light(3, 1, "#ffe8c0")
	look_again(5)

/obj/structure/life_support/air_unit/after_load()
	..()
	look_again(5)

/obj/structure/life_support/air_unit/tilt_look()
	return icon_state

/// Turns it with its back to a wall beside it, or to face user where there is none.
/obj/structure/life_support/air_unit/proc/stand_to_wall(mob/user)
	var/turf/T = get_turf(src)
	for (var/d in list(NORTH, WEST, EAST, SOUTH))
		var/turf/N = get_step(T, d)
		if (N && (N.density || (printed_side_at(N) && !storey_locate_at(/obj/structure/simple_door, N, 0))))
			set_dir(turn(d, 180))
			return
	if (user && get_turf(user) != T)
		set_dir(get_carginal_dir(src, user))

/// Returns the sealed room it stands in as found so far, or null.
/obj/structure/life_support/air_unit/proc/room()
	var/datum/compartment/R = compartment_get(get_turf(src), storey_fitting)
	return R && !R.gone ? R : null

/// Returns TRUE when what it stands in is closed: its room, or a habitat module.
/obj/structure/life_support/air_unit/proc/room_closed()
	if (!isturf(loc))
		return FALSE
	var/datum/compartment/R = room()
	if (R)
		return !R.breaches
	var/obj/structure/habitat_core/C = habitat_core_of(src)
	return C ? !C.breaches() : FALSE

// In an open room everything it let out would be gone at once, so it waits.
/obj/structure/life_support/air_unit/work(datum/habitat_ledger/L, seconds)
	if (seconds <= 0 || !room_closed())
		return FALSE
	var/oxygen = min(bottle, AIR_UNIT_OXYGEN_RATE * seconds, AIR_UNIT_OXYGEN * L.volume - L.oxygen)
	if (oxygen > 0)
		bottle -= oxygen
		L.add_gas(oxygen)
		. = TRUE
	var/inert = min(AIR_UNIT_INERT_RATE * seconds, AIR_UNIT_INERT * L.volume - L.inert)
	if (inert > 0)
		L.add_gas(0, 0, inert)
		. = TRUE
	var/foul = min(AIR_UNIT_SCRUB_RATE * seconds, L.co2 - AIR_UNIT_CO2 * L.volume)
	if (foul > 0)
		L.scrub_co2(foul)
		. = TRUE
	if (L.temperature < AIR_UNIT_WARM_C)
		L.temperature = min(AIR_UNIT_WARM_C, L.temperature + AIR_UNIT_WARM_RATE * seconds)
		. = TRUE

/// Returns the air of the room or module it stands in, brought up to now, or null.
/obj/structure/life_support/air_unit/proc/room_air()
	var/datum/compartment/R = compartment_of(src)
	if (R)
		return R.air()
	var/obj/structure/habitat_core/C = habitat_core_of(src)
	return C?.air()

/// Returns how its room is now: "open", "filling", "dry" (closed, with no oxygen to go on) or "good".
/obj/structure/life_support/air_unit/proc/room_state()
	var/datum/habitat_ledger/L = room_air()
	if (!L || !room_closed())
		return "open"
	if (L.breathable() && L.temperature >= (told == "good" ? AIR_UNIT_CHILLED_C : AIR_UNIT_GOOD_C))
		return "good"
	return bottle <= 0 && L.oxygen_kpa() < AIR_UNIT_OXYGEN - 1 ? "dry" : "filling"

/// Returns about how many seconds it needs until the air in ledger L is good.
/obj/structure/life_support/air_unit/proc/seconds_to_good(datum/habitat_ledger/L)
	return max(0, (AIR_UNIT_BREATHE_OXYGEN * L.volume - L.oxygen) / AIR_UNIT_OXYGEN_RATE, (AIR_UNIT_BREATHE_KPA * L.volume - L.oxygen - L.inert) / (AIR_UNIT_OXYGEN_RATE + AIR_UNIT_INERT_RATE), (AIR_UNIT_GOOD_C - L.temperature) / AIR_UNIT_WARM_RATE)

/// Returns the open places of its room (room_leaks()).
/obj/structure/life_support/air_unit/proc/leaks()
	return room_leaks(get_turf(src), storey_fitting)

/// Returns what its display says about the room in state (room_state()).
/obj/structure/life_support/air_unit/proc/report(state)
	var/datum/habitat_ledger/L = room_air()
	switch (state)
		if ("good")
			return "The air in here is good to breathe: [round(L.pressure_kpa())] kPa, [round(L.temperature)] C."
		if ("filling")
			return "The room is closed and filling: [round(L.pressure_kpa())] kPa, about [max(1, round(seconds_to_good(L), 5))] seconds to go."
		if ("dry")
			return "The room is closed, but the oxygen bottle is empty. Couple a transfer hose to the unit."
	if (!compartments_enabled())
		return "This is no place it can fill."
	return "The room isn't closed: [room_leak_text(get_turf(src), leaks())]."

/// Looks at its room, says so when it has changed, and looks again in a while.
/obj/structure/life_support/air_unit/proc/look()
	looking = FALSE
	if (QDELETED(src) || !isturf(loc))
		return
	var/state = room_state()
	// Someone going in or out is no news: the hatch shuts itself.
	if (state == "open" && told == "good" && !hatch_seen && only_hatch_open())
		hatch_seen = TRUE
		look_again(AIR_UNIT_HATCH_TIME)
		return
	hatch_seen = FALSE
	if (state == "open" && compartments_enabled())
		show_leaks()
	if (state != told)
		told = state
		update_icon()
		if (state == "good")
			var/datum/compartment/R = compartment_of(src)
			if (R)
				R.held_air = TRUE
				R.alarm_ready = TRUE // air_alarms.dm: from now on it is a fault when this air goes
		playsound(loc, state == "good" ? 'sound/machines/ping.ogg' : 'sound/machines/click.ogg', 40, TRUE)
		visible_message(state == "good" || state == "filling" ? SPAN_NOTICE("\The [src]: \"[report(state)]\"") : SPAN_WARNING("\The [src]: \"[report(state)]\""))
	look_again(state == "good" ? AIR_UNIT_LOOK_STEADY : AIR_UNIT_LOOK)

/// Returns TRUE when open hatches are all that keeps its room open.
/obj/structure/life_support/air_unit/proc/only_hatch_open()
	for (var/list/L in leaks())
		if (L[2] != "open hatch")
			return FALSE
	return TRUE

/// Has it look at its room again in delay.
/obj/structure/life_support/air_unit/proc/look_again(delay)
	if (looking || gcDestroyed)
		return
	looking = TRUE
	addtimer(CALLBACK(src, PROC_REF(look)), delay)

/// Lets mist out at the nearest open places of its room. Returns how many it showed.
/obj/structure/life_support/air_unit/proc/show_leaks()
	. = 0
	for (var/list/L in leaks())
		if (. >= AIR_UNIT_PUFFS)
			return
		loom_puff_at(L[1])
		.++

/obj/structure/life_support/air_unit/update_icon()
	icon_state = "air_[told == "good" || told == "filling" ? told : "open"]"

/obj/structure/life_support/air_unit/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Its bottle holds [round(bottle)] of [AIR_UNIT_BOTTLE] units of oxygen."))

/obj/structure/life_support/air_unit/attack_hand(mob/user)
	if (!ishuman(user) || user.incapacitated() || !within_reach(user, src))
		return
	var/state = room_state()
	to_chat(user, state == "good" || state == "filling" ? SPAN_NOTICE(report(state)) : SPAN_WARNING(report(state)))

/// Takes the unit up. Returns the piece it became, with what is left in its bottle.
/obj/structure/life_support/air_unit/proc/lift_piece()
	settle_owner_air()
	var/obj/item/stack/printed/air_unit/P = new(get_turf(src), 1)
	P.bottle = bottle
	qdel(src)
	return P

/obj/structure/life_support/air_unit/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/transfer_hose))
		return // the hose couples itself (afterattack)
	if (istype(W, /obj/item/stack/cable_coil))
		to_chat(user, SPAN_NOTICE("It has a cell of its own and needs no cable."))
		return TRUE
	if (!printed_loosening_tool(W))
		return ..()
	if (printed_work_loose(src, W, user))
		lift_piece()
	return TRUE

/obj/structure/life_support/air_unit/hose_fits()
	return TRUE

/obj/structure/life_support/air_unit/hose_room(id)
	return id == "oxygen" ? max(0, AIR_UNIT_BOTTLE - bottle) : 0

/obj/structure/life_support/air_unit/hose_move(id, amount)
	if (id == "oxygen" && amount > 0)
		settle_owner_air() // the time so far ran on what was in it
		bottle = min(AIR_UNIT_BOTTLE, bottle + amount)

#undef AIR_UNIT_BOTTLE
#undef AIR_UNIT_OXYGEN
#undef AIR_UNIT_INERT
#undef AIR_UNIT_OXYGEN_RATE
#undef AIR_UNIT_INERT_RATE
#undef AIR_UNIT_WARM_RATE
#undef AIR_UNIT_WARM_C
#undef AIR_UNIT_SCRUB_RATE
#undef AIR_UNIT_CO2
#undef AIR_UNIT_BREATHE_OXYGEN
#undef AIR_UNIT_BREATHE_KPA
#undef AIR_UNIT_GOOD_C
#undef AIR_UNIT_CHILLED_C
#undef AIR_UNIT_LOOK
#undef AIR_UNIT_LOOK_STEADY
#undef AIR_UNIT_HATCH_TIME
#undef AIR_UNIT_PUFFS
#undef AIR_UNIT_NAMED
