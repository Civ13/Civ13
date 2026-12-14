// AC frequency and synchronising (docs/power-grid-service.md, "Frequency").
//
// An AC grid runs near 50 Hz. Its governors let the frequency droop a little
// as the load rises, and each grid drifts a few hundredths of a hertz from
// its neighbours. When supply suddenly falls short, the spinning machines on
// the grid (engines, turbines, alternators; not transformers or batteries)
// carry the gap from their momentum for a few seconds while the frequency
// sags: only then does under-frequency shedding drop ordinary loads, then
// priority loads. A gap larger than the spinning machines can carry sheds at
// once. Direct current has no frequency.
//
// Two live AC grids joined by closing a breaker or isolator must be in step.
// A synchroscope on the device's tile shows how far apart they are; closing
// out of step trips the device at once and wears the generators.

#define POWER_NOMINAL_HZ 50
#define POWER_DROOP_HZ 0.5 // governor droop at full load
#define POWER_DRIFT_HZ 0.015 // per step of a grid's own drift, -3 to +3 steps
#define POWER_SAG_PER_SHARE 10 // Hz lost per unit of shortage over spinning output
#define POWER_RIDE_SHARE 0.1 // shortage the spinning machines carry, as a share of their output
#define POWER_RIDE_TIME 50 // how long they carry it, in deciseconds
#define POWER_SYNC_ANGLE 20 // degrees either side of in step
#define POWER_SYNC_SLIP 0.2 // largest frequency difference that may close, in Hz
#define POWER_SYNC_WEAR 20 // jobs of wear on each engine for closing out of step

/obj/structure/cable/var/tmp/grid_frequency = 0
/obj/structure/cable/var/tmp/grid_inertia = 0
/obj/structure/cable/var/tmp/grid_sag_since = 0

// Spinning machines hold an AC grid's frequency; static ones do not.
/obj/structure/civ_generator/var/spinning = TRUE
/obj/structure/civ_generator/power_converter/transformer/spinning = FALSE
/obj/structure/civ_generator/power_converter/mercury_arc/spinning = FALSE
/obj/structure/civ_generator/shore_port/spinning = FALSE
/obj/structure/civ_generator/interconnector/spinning = FALSE

/// Returns the output of the spinning machines feeding an AC grid.
/proc/power_grid_inertia(list/engines, list/generators)
	. = 0
	for (var/obj/structure/engine/E in engines)
		if (E.on && !E.broken)
			. += max(0, E.maxpower)
	for (var/obj/structure/civ_generator/G in generators)
		if (G.spinning && G.supplied_current() == POWER_AC)
			. += G.available_output()

/// Returns the frequency of an AC grid with this load, in Hz, or 0 when it is dead.
/proc/power_grid_frequency(identity, demand, capacity, inertia)
	if (capacity <= 0)
		return 0
	var/hz = POWER_NOMINAL_HZ - POWER_DROOP_HZ * min(1, demand / capacity) + ((identity % 7) - 3) * POWER_DRIFT_HZ
	if (demand > capacity)
		hz -= min(4.5, POWER_SAG_PER_SHARE * (demand - capacity) / max(1, inertia))
	return round(hz, 0.01)

// Called with the grid's shortage before shedding. Returns the time the sag
// began while the spinning machines still carry the gap, or 0 to shed now.
/// Returns when this grid's ride-through began, or 0 when it must shed load now.
/obj/structure/cable/proc/power_grid_ride_through(demand, capacity, inertia)
	if (demand <= capacity || inertia <= 0 || demand - capacity > inertia * POWER_RIDE_SHARE)
		return 0
	var/since = grid_sag_since
	if (!since)
		since = world.time
		// Nothing else may draw before the time runs out: look again then.
		spawn (POWER_RIDE_TIME + 1)
			if (!QDELETED(src))
				rebuild_supply()
	if (world.time - since >= POWER_RIDE_TIME)
		return 0
	return since

/// Tells user the grid's frequency, if it carries alternating current.
/obj/structure/cable/proc/grid_frequency_examine(mob/user)
	if (grid_current != POWER_AC || grid_frequency <= 0)
		return
	to_chat(user, "Frequency: [grid_frequency] Hz.")
	if (grid_sag_since)
		to_chat(user, SPAN_WARNING("The frequency is sagging: the spinning machines are carrying a shortfall, and loads will be shed in a moment."))

/// Returns the phase of this cable's grid now, in degrees from 0 to 360.
/obj/structure/cable/proc/grid_phase()
	var/degrees = (component_id * 137) + 360 * (grid_frequency - POWER_NOMINAL_HZ) * world.time / 10
	return degrees - 360 * round(degrees / 360)

/// Returns the two live AC grids an open device would join, as two cables, or null.
/obj/structure/power_protection/proc/sync_sides()
	var/obj/structure/cable/C = powersource
	if (!C || QDELETED(C))
		return null
	var/list/sides = list()
	for (var/obj/structure/cable/N in C.connections | (C.riser_links || list()))
		if (QDELETED(N) || !N.conducts() || !N.component_id)
			continue
		var/seen = FALSE
		for (var/obj/structure/cable/S in sides)
			if (S.component_id == N.component_id)
				seen = TRUE
		if (!seen)
			sides += N
	if (sides.len != 2)
		return null
	for (var/obj/structure/cable/S in sides)
		if (S.grid_current != POWER_AC || S.powerflow <= 0 || S.grid_frequency <= 0)
			return null
	return sides

/// Returns how far apart the two grids are, in degrees from -180 to 180.
/proc/power_sync_angle(obj/structure/cable/A, obj/structure/cable/B)
	var/angle = A.grid_phase() - B.grid_phase()
	angle -= 360 * round((angle + 180) / 360)
	return angle

/// Returns TRUE when the two grids may be joined now.
/proc/power_in_sync(obj/structure/cable/A, obj/structure/cable/B)
	return abs(A.grid_frequency - B.grid_frequency) <= POWER_SYNC_SLIP && abs(power_sync_angle(A, B)) <= POWER_SYNC_ANGLE

// Called as a hand closes the device. Returns FALSE when it was closed out
// of step: the device trips again and the engines on both grids take wear.
/// Returns TRUE when closing this device joins nothing out of step.
/obj/structure/power_protection/proc/close_in_sync(mob/user)
	var/list/sides = sync_sides()
	if (!sides)
		return TRUE
	var/obj/structure/cable/A = sides[1]
	var/obj/structure/cable/B = sides[2]
	if (power_in_sync(A, B))
		return TRUE
	visible_message(SPAN_DANGER("\The [src] slams shut on two grids out of step and trips open with a bang!"))
	new /obj/effect/sparks(get_turf(src))
	tripped = TRUE
	for (var/obj/structure/cable/S in sides)
		for (var/obj/structure/engine/E in S.rebuild_engines)
			machine_wear(E, POWER_SYNC_WEAR)
	update_icon()
	return FALSE

//////////////////////////////////////////////////////////////////////////////
// Synchroscope

/obj/structure/synchroscope
	name = "synchroscope"
	desc = "A panel meter with a needle that turns as two alternating-current grids slip past each other: slow when they are close in frequency, still when they match. Secure it on the tile of a circuit breaker or isolator switch with a wrench, then look at it before closing the switch: close it only while the needle is at twelve o'clock."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "synchroscope"
	anchored = FALSE
	density = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

/// Returns the switching device this synchroscope reads, or null.
/obj/structure/synchroscope/proc/watched_device()
	if (!anchored || !isturf(loc))
		return null
	for (var/obj/structure/power_protection/D in storey_contents(loc, src))
		if (D.hand_switch)
			return D
	return null

/obj/structure/synchroscope/update_icon()
	var/obj/structure/power_protection/D = watched_device()
	var/list/sides = D && D.open ? D.sync_sides() : null
	if (!sides)
		icon_state = "synchroscope"
	else
		icon_state = power_in_sync(sides[1], sides[2]) ? "synchroscope_sync" : "synchroscope_on"

/// Tells user what the synchroscope reads.
/obj/structure/synchroscope/proc/read_out(mob/user)
	update_icon()
	var/obj/structure/power_protection/D = watched_device()
	if (!D)
		to_chat(user, "It reads nothing: secure it on the tile of a circuit breaker or isolator switch.")
		return
	if (!D.open)
		to_chat(user, "\The [D] is closed: the needle rests.")
		return
	var/list/sides = D.sync_sides()
	if (!sides)
		to_chat(user, "There are not two live alternating-current grids on either side of \the [D]: it can be closed safely.")
		return
	var/obj/structure/cable/A = sides[1]
	var/obj/structure/cable/B = sides[2]
	var/angle = round(power_sync_angle(A, B))
	var/slip = round(A.grid_frequency - B.grid_frequency, 0.01)
	to_chat(user, "One side runs at [A.grid_frequency] Hz, the other at [B.grid_frequency] Hz. The needle stands [abs(angle)] degrees [angle >= 0 ? "fast" : "slow"] and turns [slip == 0 ? "not at all" : (abs(slip) <= POWER_SYNC_SLIP ? "slowly" : "too fast to close")].")
	if (power_in_sync(A, B))
		to_chat(user, SPAN_NOTICE("In step: close \the [D] now."))
	else
		to_chat(user, SPAN_WARNING("Out of step: closing \the [D] now would trip it."))

/obj/structure/synchroscope/examine(mob/user)
	..()
	read_out(user)

/obj/structure/synchroscope/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	read_out(H)

/obj/structure/synchroscope/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (is_tool(W, TOOL_WRENCH) && istype(H) && !H.incapacitated() && within_reach(H, src))
		anchored = !anchored
		to_chat(H, "You [anchored ? "secure" : "unfasten"] \the [src].")
		update_icon()
		return
	return ..()

#undef POWER_NOMINAL_HZ
#undef POWER_DROOP_HZ
#undef POWER_DRIFT_HZ
#undef POWER_SAG_PER_SHARE
#undef POWER_RIDE_SHARE
#undef POWER_RIDE_TIME
#undef POWER_SYNC_ANGLE
#undef POWER_SYNC_SLIP
#undef POWER_SYNC_WEAR
