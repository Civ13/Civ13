// Lifts: a platform that rides up and down a shaft between storeys, carrying
// whoever and whatever stands on it.
//
// The shaft is a column of open air through the floors over a patch of ground.
// The platform stands at the bottom, or on the open air of any storey it has
// been raised to, and is floor while it is there (castle_trapdoor_holds in
// castle_traps.dm). Click it while standing on it to ride to another storey.
//
// What winds it decides how fast it goes and whether it comes when called:
// - nothing: the rider winds it up by hand, a storey at a time, slowly;
// - a treadwheel, horse gin, mill wheel or windmill turning beside the shaft
//   on any storey winds it faster (mechanical_power.dm);
// - a steam lift engine beside the shaft winds it fast, burning a little fuel
//   for each storey;
// - an electric lift motor beside the shaft, connected to a powered cable,
//   winds it fastest.
// A lift bell beside the shaft rings for the rider of a hand-wound lift; with
// any other drive, it, or a lift call button, brings the platform to that floor.
//
// A wooden platform carries people and what they can carry; an iron lift car
// also takes the heavy machines that otherwise need a hoist (lifting_machines.dm).
// Nothing ticks and nothing but the objects themselves is saved.
//
// Art: icons/obj/lifts.dmi, drawn by Fable with tests/sprites/create_lifts.py.

#define LIFT_HAND_TIME 60        // deciseconds a storey, wound by hand
#define LIFT_STEAM_FACTOR 0.35   // share of the hand time with a steam engine
#define LIFT_ELECTRIC_TIME 8     // deciseconds a storey with an electric motor
#define LIFT_MIN_TIME 8
#define LIFT_MAX_STOREYS 8       // levels searched up and down a shaft
#define LIFT_DRIVE_HAND 0
#define LIFT_DRIVE_MOVER 1
#define LIFT_DRIVE_STEAM 2
#define LIFT_DRIVE_ELECTRIC 3

/obj/structure/lift_platform
	name = "wooden lift"
	desc = "A heavy timber platform hung on ropes in a shaft between storeys. Stand on it and click it to ride up or down."
	icon = 'icons/obj/lifts.dmi'
	icon_state = "lift_wood"
	anchored = TRUE
	density = FALSE
	layer = TURF_LAYER + 0.3 // a floor: under people and things on it
	not_movable = TRUE
	not_disassemblable = FALSE
	flammable = TRUE
	var/carries_heavy = FALSE
	var/tmp/moving = FALSE

/obj/structure/lift_platform/iron
	name = "lift car"
	desc = "An iron-framed lift car with a railing, hung on cables in a shaft between storeys. It takes heavy machines as well as people. Hand-push one uncoupled mining cart straight on from the landing rails. Click to ride or wind loaded freight from beside it. Iron rails fit a shaft guide down to an excavated floor."
	icon_state = "lift_iron"
	flammable = FALSE
	carries_heavy = TRUE

/obj/structure/lift_platform/persistence_runtime_var(key)
	return key == "moving" || ..()

// ---- the shaft -----------------------------------------------------------------------

// The turf at the same x and y on level z, or null.
/// Returns the turf at the same x and y as T on level z, or null.
/proc/lift_turf_on(turf/T, z)
	return (T && z) ? locate(T.x, T.y, z) : null

// TRUE when a lift can stand on T in a shaft: open air with nothing laid over
// it (the platform rides through), or the ground at the bottom of the shaft.
/// Returns TRUE when turf T is open enough for a lift to stop at.
/proc/lift_stop_open(turf/T)
	if (!T || T.density || trapdoor_shut_at(T))
		return FALSE
	if (building_open_turf(T) && ((locate(/obj/covers) in T) || (locate(/obj/structure/castle_trapdoor) in T))) // any storey: a lift shaft runs through every storey of the tile
		return FALSE
	for (var/atom/movable/A in T) // any storey: a lift shaft runs through every storey of the tile
		if (A.density && !ismob(A))
			return FALSE
	return TRUE

// A dirt tile can have a real shaft mouth without becoming an open-air turf.
/// Returns TRUE when the shaft can pass from T to the physical level below.
/proc/lift_shaft_open(turf/T)
	if (!T || T.density || trapdoor_shut_at(T) || (locate(/obj/covers) in T) || (locate(/obj/structure/castle_trapdoor) in T)) // any storey: a lift shaft runs through every storey of the tile
		return FALSE
	if (building_open_turf(T))
		return TRUE
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/hole = locate() in T // any storey: the storey is checked below
	if (QDELETED(hole) || hole.leaf_covered || hole.storey_fitting)
		return FALSE
	var/turf/below = lift_turf_on(T, multiz_level_below(T.z))
	if (!below || below.density || (locate(/obj/roof) in below) || multiz_level_above(below.z) != T.z)
		return FALSE
	// Fixed obstructions block the mouth; loose cargo may leave on the lift.
	for (var/atom/movable/A in T) // any storey: a lift shaft runs through every storey of the tile
		if (A.anchored && A.density && !ismob(A))
			return FALSE
	return TRUE

/// Finds the lift platform that can cover a hole on the specified storey.
/proc/lift_platform_on_storey(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/lift_platform/P in T) // any storey: the storey is checked below
		if (!QDELETED(P) && P.storey_fitting == storey)
			return P
	return null

// The levels this platform can stop at, bottom first: up through open air and
// down to the ground under it. Every stop between keeps the shaft clear.
/// Returns the z levels the lift can reach through its open shaft.
/obj/structure/lift_platform/proc/shaft_levels()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/list/below = list()
	var/turf/T = here
	var/z = multiz_level_below(T.z)
	// Down: each opening leads from the current cell to the stop below it.
	while (z && below.len < LIFT_MAX_STOREYS && lift_shaft_open(T))
		var/turf/B = lift_turf_on(here, z)
		if (!lift_stop_open(B))
			break
		below.Insert(1, z)
		T = B
		z = multiz_level_below(z)
	. += below
	. += here.z
	z = multiz_level_above(here.z)
	var/count = 0
	while (z && count < LIFT_MAX_STOREYS)
		// Where storeys replace the upper levels, the shaft goes up through storeys instead (storey_lifts.dm).
		if (storeys_replace_levels() && storey_retired_level(z))
			break
		var/turf/U = lift_turf_on(here, z)
		if (!lift_shaft_open(U) || !lift_stop_open(U))
			break
		. += z
		count++
		z = multiz_level_above(z)

// Every cell of the shaft, on each level it can stop at.
/// Returns the shaft turfs on every level the lift can reach.
/obj/structure/lift_platform/proc/shaft_turfs()
	. = list()
	var/turf/here = get_turf(src)
	for (var/z in shaft_levels())
		. += lift_turf_on(here, z)

// ---- drives --------------------------------------------------------------------------

/obj/structure/lift_drive
	name = "lift drive"
	icon = 'icons/obj/lifts.dmi'
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/base_state = ""

/// Returns TRUE when the lift drive can run. FALSE by default.
/obj/structure/lift_drive/proc/ready()
	return FALSE

// Spend what one trip of storeys costs; FALSE when it cannot.
/// Spends the drive's effort for a trip of storeys. Returns TRUE if it can run.
/obj/structure/lift_drive/proc/spend(storeys)
	return ready()

/// Sets the drive's icon to show it running or stopped, depending on on.
/obj/structure/lift_drive/proc/run_icon(on)
	icon_state = on ? "[base_state]_on" : base_state

// A drive saved mid-trip keeps its running icon; no trip survives a reload.
/obj/structure/lift_drive/after_load()
	..()
	run_icon(FALSE)

/// Returns the kind of drive this is. Hand-driven by default.
/obj/structure/lift_drive/proc/lift_drive_kind()
	return LIFT_DRIVE_HAND

// Steam lift engine: burns solid fuel, a haul's worth a storey.
/obj/structure/lift_drive/steam
	name = "steam lift engine"
	desc = "A small boiler and winding drum that winds a lift up and down its shaft. Load coal, charcoal or wood; each storey burns a little."
	icon_state = "steam_lift_engine"
	base_state = "steam_lift_engine"
	var/fuel = 0
	var/fuel_limit = 40

/obj/structure/lift_drive/steam/lift_drive_kind()
	return LIFT_DRIVE_STEAM

/obj/structure/lift_drive/steam/ready()
	return anchored && fuel >= 1

/obj/structure/lift_drive/steam/spend(storeys)
	if (!anchored || fuel < storeys)
		return FALSE
	fuel -= storeys
	return TRUE

/obj/structure/lift_drive/steam/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE("It has fuel for [round(fuel)] of [fuel_limit] storeys."))

/obj/structure/lift_drive/steam/attackby(obj/item/I, mob/living/human/H)
	if (is_tool(I, TOOL_WRENCH))
		toggle_anchor(H)
		return
	var/obj/item/stack/S = I
	var/each = istype(S) ? solid_fuel_unit_value(S, steam_crane_fuel_rates) : 0
	if (!each || !istype(H))
		return ..()
	var/moved = min(S.amount, round((fuel_limit - fuel) / each))
	if (moved <= 0)
		to_chat(H, SPAN_WARNING("\The [src]'s bunker is full."))
		return
	record_wood_fuel(S, moved * each)
	S.use(moved)
	fuel += moved * each
	visible_message(SPAN_NOTICE("[H] stokes \the [src]."))

// Electric lift motor: draws from a powered cable while it winds.
/obj/structure/lift_drive/electric
	name = "electric lift motor"
	desc = "An electric motor and cable drum that winds a lift up and down its shaft. Bolt it down with a wrench and connect a powered cable to it."
	icon_state = "lift_motor"
	base_state = "lift_motor"
	powerneeded = 10

/obj/structure/lift_drive/electric/lift_drive_kind()
	return LIFT_DRIVE_ELECTRIC

/obj/structure/lift_drive/electric/ready()
	return anchored && powersource && powersource.powered

/obj/structure/lift_drive/electric/spend(storeys)
	if (!anchored || !powersource)
		return FALSE
	return draw_cable_power()

/obj/structure/lift_drive/electric/run_icon(on)
	..()
	if (!on && powersource)
		powersource.update_power(-powerneeded, 1, src)

/obj/structure/lift_drive/electric/attackby(obj/item/I, mob/living/human/H)
	if (is_tool(I, TOOL_WRENCH))
		if (powersource)
			to_chat(H, SPAN_NOTICE("Remove the cables first."))
			return
		toggle_anchor(H)
		return
	if (istype(I, /obj/item/stack/cable_coil))
		if (!anchored)
			to_chat(H, SPAN_NOTICE("Bolt \the [src] down with a wrench first."))
			return
		connect_cable(H, I)
		return
	return ..()

/obj/structure/lift_drive/electric/examine(mob/user, distance = -1)
	..()
	to_chat(user, ready() ? SPAN_NOTICE("Its switch box lamp shows power.") : SPAN_WARNING("It has no power."))

// The best drive working this platform's shaft: an electric motor, a steam
// engine, then a turning prime mover, beside any stop of the shaft.
/// Returns the best ready drive near the shaft, a mover marker if only a mechanical mover is present, or null.
/obj/structure/lift_platform/proc/best_drive()
	var/obj/structure/lift_drive/best = null
	var/mover = FALSE
	for (var/turf/T in shaft_turfs())
		for (var/obj/structure/lift_drive/D in range(1, T))
			if (D.ready() && !machine_parts_stopped(D) && (!best || D.lift_drive_kind() > best.lift_drive_kind()))
				best = D
		if (!mover && mechanical_drive_factor(T) < 1)
			mover = TRUE
	if (best)
		return best
	return mover ? LIFT_DRIVE_MOVER : null

/// Returns TRUE when drive (from best_drive) leaves the lift wound by hand.
/obj/structure/lift_platform/proc/hand_wound(drive)
	return drive_kind(drive) == LIFT_DRIVE_HAND

/// Returns the kind of lift drive that drive represents.
/obj/structure/lift_platform/proc/drive_kind(drive)
	if (istype(drive, /obj/structure/lift_drive))
		var/obj/structure/lift_drive/D = drive
		return D.lift_drive_kind()
	return drive == LIFT_DRIVE_MOVER ? LIFT_DRIVE_MOVER : LIFT_DRIVE_HAND

// Deciseconds to travel this many storeys with drive.
/// Returns how long a trip of storeys takes with the given drive.
/obj/structure/lift_platform/proc/travel_time(drive, storeys)
	switch (drive_kind(drive))
		if (LIFT_DRIVE_ELECTRIC)
			return max(LIFT_MIN_TIME, LIFT_ELECTRIC_TIME * storeys)
		if (LIFT_DRIVE_STEAM)
			return max(LIFT_MIN_TIME, round(LIFT_HAND_TIME * LIFT_STEAM_FACTOR * storeys))
		if (LIFT_DRIVE_MOVER)
			var/factor = 1
			for (var/turf/T in shaft_turfs())
				factor = min(factor, mechanical_drive_factor(T))
			return max(LIFT_MIN_TIME, round(LIFT_HAND_TIME * factor * storeys))
	return LIFT_HAND_TIME * storeys

// ---- riding --------------------------------------------------------------------------

// Storeys counted from the bottom of the shaft (1 is the bottom).
/// Returns the label of the stop at level z among levels.
/obj/structure/lift_platform/proc/storey_label(list/levels, z)
	var/index = levels.Find(z)
	return index ? "[building_storey_name(index)] stop" : "stop"

// The iron car has a built-in travelling rail. It is not fixed network
// track: engines and full consists cannot route through a lift shaft.
/// Returns TRUE if a hand-pushed cart may use this lift's deck rail.
/obj/structure/lift_platform/proc/freight_rail_ready()
	return carries_heavy && !in_motion() && !QDELETED(src)

/// Returns why this mining cart cannot ride a lift, or null.
/obj/structure/trains/storage/miningcart/proc/freight_lift_refusal()
	if (moving_train || automovement || roll_speed || connected || lead_car())
		return "Stop and uncouple the mining cart before loading it on a lift."
	return null

/// Returns TRUE if a fixed rail on this floor points toward the next tile.
/proc/lift_freight_rail_at(turf/T, floor, heading)
	for (var/obj/structure/rails/R in T) // any storey: the storey is checked below
		if (!QDELETED(R) && R.storey_fitting == floor && (heading in R.exits()))
			return TRUE
	return FALSE

// Ground pushes unrelated to a lift return null and use their old path. Upper
// and lower storeys use the same mine-cart push, including fixed rail segments.
/// Hand-rolls one mining cart along fixed rails or onto/off a stopped lift.
/obj/structure/trains/storage/miningcart/proc/freight_lift_push(mob/living/H, heading, from_beside = FALSE)
	var/turf/start = get_turf(src)
	var/floor = storey_of(src)
	var/turf/target = start ? get_step(start, heading) : null
	if (!target)
		return floor ? FALSE : null
	var/obj/structure/lift_platform/from = lift_platform_on_storey(start, floor)
	var/obj/structure/lift_platform/target_lift = lift_platform_on_storey(target, floor)
	if (!floor && !from && !target_lift)
		return null
	if (!istype(H) || H.z != z || !storey_same_actual_floor(src, H) || !(heading in cardinal) || (heading != dir && heading != OPPOSITE_DIR(dir)))
		return FALSE
	if (from_beside ? (!from || !Adjacent(H)) : (get_step(start, OPPOSITE_DIR(heading)) != H.loc))
		return FALSE
	if ((from && !from.freight_rail_ready()) || (target_lift && !target_lift.freight_rail_ready()) || (from && target_lift) || freight_lift_refusal() || handbrake || H.mob_size < MOB_MEDIUM || H.incapacitated() || persistence_save_in_progress)
		return FALSE
	if ((!from && !lift_freight_rail_at(start, floor, heading)) || (!target_lift && !lift_freight_rail_at(target, floor, OPPOSITE_DIR(heading))))
		return FALSE
	if ((!floor && (target.density || (!target_lift && building_open_turf(target)))) || (floor && (!loft_at(target, floor) || loft_at(target, floor).blocks || storey_fitting_edge_blocks(start, target, floor))))
		return FALSE
	for (var/atom/movable/B in target) // any storey: the storey is checked below
		if (!QDELETED(B) && storey_of(B) == floor && (B.density || isliving(B)))
			return FALSE
	// The ordinary wagon Move gathers unrelated people from its old turf.
	// A freight push moves only the cart (and its existing internal storage).
	if ((movement_disabled && H.ckey != movement_disabled_exception) || (!floor && !target.Enter(src)) || !persistence_set_loc(target))
		return FALSE
	set_dir(heading)
	if (floor)
		storey_fitting_show()
	return TRUE

// A landing can have track only on the near side, so a worker can roll the
// cart out from beside the lift without stepping into the open shaft.
/// Rolls a mining cart out onto a chosen landing from the side.
/obj/structure/trains/storage/miningcart/verb/roll_off_freight_lift()
	set name = "Roll Off Freight Lift"
	set category = null
	set src in view(1)
	var/mob/living/user = usr
	var/obj/structure/lift_platform/P = lift_platform_on_storey(get_turf(src), storey_of(src))
	if (!istype(user) || !P || !Adjacent(user) || !storey_same_actual_floor(src, user))
		return
	var/list/choices = list()
	for (var/d in list(dir, OPPOSITE_DIR(dir)))
		if (lift_freight_rail_at(get_step(src, d), storey_of(src), OPPOSITE_DIR(d)))
			choices[capitalize(dir2text(d))] = d
	if (!choices.len)
		to_chat(user, SPAN_WARNING("There is no aligned landing track beside the car."))
		return
	var/pick = WWinput(user, "Roll onto which landing?", "Freight lift", null, choices)
	if (istext(pick) && (pick in choices) && !QDELETED(src) && !QDELETED(user) && !freight_lift_push(user, choices[pick], TRUE))
		to_chat(user, SPAN_WARNING("The cart cannot roll onto that landing. Clear the way and release its brake."))

// A real shaft uses an aligned ladder/shaft connector, never a bare overlap.
/// Returns TRUE when an existing shaft connector joins these shared storeys.
/obj/structure/lift_platform/proc/freight_shaft_link(low, high, open_only = TRUE)
	var/turf/T = get_turf(src)
	if (!T || high != low + 1)
		return FALSE
	if (open_only)
		if (!high && trapdoor_shut_at(T))
			return FALSE
		for (var/obj/structure/simple_door/D in T) // any storey: the storey is checked below
			if (!QDELETED(D) && D.storey_fitting == high && D.is_trapdoor() && !D.state)
				return FALSE
	for (var/obj/structure/loft_stairs/upper_ladder/S in T) // any storey: stairs carry the storeys they join
		if (QDELETED(S) || S.top_turf() != T)
			continue
		if (min(S.from_storey, S.storey) == low && max(S.from_storey, S.storey) == high && (!open_only || !storey_trapdoor_lid_refusal(S, TRUE)))
			return TRUE
	return FALSE

/// Returns TRUE when the shared-storey lift can use this clear shaft stop.
/obj/structure/lift_platform/proc/freight_stop_clear(floor)
	var/turf/T = get_turf(src)
	if (!T || (!floor && (T.density || trapdoor_shut_at(T))))
		return FALSE
	var/obj/structure/loft/L = floor ? loft_at(T, floor) : null
	if (floor && (!L || L.blocks || istype(L, /obj/structure/loft/sea_water)))
		return FALSE
	for (var/atom/movable/A in T) // any storey: the storey is checked below
		if (A != src && !QDELETED(A) && storey_of(A) == floor && (A.density || isliving(A) || istype(A, /obj/structure/lift_platform)))
			return FALSE
	return TRUE

/// Lists clear shared-storey destinations in this lift's shaft.
/obj/structure/lift_platform/proc/freight_stops()
	. = list()
	if (!carries_heavy || !length(loft_pieces))
		return
	var/from = storey_fitting
	for (var/delta in list(-1, 1))
		for (var/n in 1 to LIFT_MAX_STOREYS)
			var/stop = from + delta * n
			if (!freight_shaft_link(min(stop, stop - delta), max(stop, stop - delta)) || !freight_stop_clear(stop))
				break
			. += stop

// A newly excavated gallery can be linked by fitting a guide from the iron
// car with a pair of rails; a migrated in-line shaft ladder already works.
/obj/structure/lift_platform/iron/attackby(obj/item/I, mob/living/user)
	if (!istype(I, /obj/item/stack/rail_lengths) || istype(I, /obj/item/stack/rail_lengths/wooden))
		return ..()
	var/obj/item/stack/rail_lengths/guide = I
	var/turf/T = get_turf(src)
	var/from = storey_fitting
	var/obj/structure/loft/L = loft_at(T, from - 1)
	if (!istype(user) || user.incapacitated() || !Adjacent(user) || !storey_same_actual_floor(src, user) || !L || !L.earth_bound || L.blocks || freight_shaft_link(from - 1, from, FALSE) || moving || persistence_save_in_progress)
		return
	if (!do_after(user, 30, src) || QDELETED(src) || QDELETED(guide) || QDELETED(user) || user.get_active_hand() != guide || !Adjacent(user) || !storey_same_actual_floor(src, user) || T != loc || from != storey_fitting || loft_at(T, from - 1) != L || L.blocks || freight_shaft_link(from - 1, from, FALSE) || moving || persistence_save_in_progress || !guide.use(1))
		return
	var/obj/structure/loft_stairs/upper_ladder/shaft/S = new(T)
	S.from_storey = from
	S.storey = from - 1
	if (from)
		S.storey_fitting_put(from)
	to_chat(user, SPAN_NOTICE("You fit a freight shaft guide down to the excavated floor."))

/// Returns whether this operator can work the lift from aboard, or beside a loaded iron car.
/obj/structure/lift_platform/proc/freight_operator(mob/living/user)
	if (!istype(user) || user.incapacitated() || user.z != z || !storey_same_actual_floor(src, user))
		return FALSE
	if (get_turf(user) == get_turf(src))
		return TRUE
	if (!carries_heavy || !Adjacent(user))
		return FALSE
	for (var/obj/structure/trains/storage/miningcart/C in get_turf(src)) // any storey: the storey is checked below
		if (storey_same_actual_floor(src, C))
			return TRUE
	return FALSE

/// Moves the lift and existing load to a checked shared stop without changing native z.
/obj/structure/lift_platform/proc/freight_storey_arrive(floor)
	var/list/carried = riders()
	if (!(floor in freight_stops()) || load_refusal(carried) || persistence_save_in_progress)
		return FALSE
	// The platform establishes the floor before the load follows it.
	var/list/ordered = list(src) + carried
	if (!storey_load_transfer(ordered, get_turf(src), storey_fitting, floor))
		return FALSE
	playsound(src, 'sound/effects/ladder.ogg', 40, TRUE)
	return TRUE

/// Finds a powered lift drive on the same shaft and between the two shared stops.
/obj/structure/lift_platform/proc/freight_storey_drive(floor)
	var/obj/structure/lift_drive/best
	var/low = min(floor, storey_fitting)
	var/high = max(floor, storey_fitting)
	for (var/obj/structure/lift_drive/D in range(1, src))
		if (!QDELETED(D) && D.storey_fitting >= low && D.storey_fitting <= high && D.ready() && !machine_parts_stopped(D) && (!best || D.lift_drive_kind() > best.lift_drive_kind()))
			best = D
	return best

/// Winds the same platform to a shared stop, rechecking the shaft after the wait.
/obj/structure/lift_platform/proc/freight_storey_travel(mob/living/user, floor)
	if (in_motion() || QDELETED(user) || !freight_operator(user) || !(floor in freight_stops()) || load_refusal() || persistence_save_in_progress)
		return FALSE
	var/turf/start = get_turf(src)
	var/from = storey_fitting
	var/drive = freight_storey_drive(floor)
	var/steps = abs(floor - from)
	var/obj/structure/lift_drive/D = istype(drive, /obj/structure/lift_drive) ? drive : null
	if (D && !D.spend(steps))
		return FALSE
	moving = TRUE
	if (D)
		machine_driven_tick(D, steps * 0.25)
		D.run_icon(TRUE)
	var/done = do_after(user, travel_time(drive, steps), src)
	if (D && !QDELETED(D))
		D.run_icon(FALSE)
	moving = FALSE
	return done && !QDELETED(src) && !QDELETED(user) && get_turf(src) == start && storey_fitting == from && freight_operator(user) && freight_storey_arrive(floor)

// What on the platform's tile rides with it.
/// Returns the movable things riding on the lift platform.
/obj/structure/lift_platform/proc/riders()
	. = list()
	var/turf/T = get_turf(src)
	if (!T)
		return
	for (var/atom/movable/A in T) // any storey: the storey is checked below
		if (A == src || isobserver(A) || istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright) || istype(A, /obj/effect))
			continue
		if ((A.anchored && !ismob(A) && !istype(A, /obj/structure/trains/storage/miningcart)) || !storey_same_actual_floor(src, A))
			continue
		. += A
	// Keep a rider with their seat. Fixed furniture isn't part of the load.
	var/list/carried = .
	for (var/mob/living/M in carried.Copy())
		if (M.buckled && !(M.buckled in carried))
			carried -= M

// Why the platform refuses to carry what is on it, or null.
/// Returns the reason the platform cannot carry its load (too heavy), or null if it can.
/obj/structure/lift_platform/proc/load_refusal(list/carried = null)
	if (isnull(carried))
		carried = riders()
	var/carts = 0
	for (var/atom/movable/A in carried)
		if (istype(A, /obj/structure/trains/storage/miningcart))
			if (++carts > 1)
				return "Only one mining cart fits on the lift car."
			var/obj/structure/trains/storage/miningcart/C = A
			if (!carries_heavy)
				return "Only the iron lift car takes mining carts."
			var/refusal = C.freight_lift_refusal()
			if (refusal)
				return refusal
		if (!carries_heavy && needs_hoist(A))
			return "\The [A] is too heavy for \the [src]. An iron lift car or a hoist could take it."
	return null

// Seats precede their occupants; the platform moves after its load. The shared
// transfer admits every participant before touching anything on the platform.
/// Moves a lift and its load together to a checked physical level, or restores them on failure.
/obj/structure/lift_platform/proc/native_load_arrive(turf/here, turf/there, list/carried)
	var/list/ordered = list()
	var/list/seated = list()
	var/list/destinations = list()
	for (var/atom/movable/A in carried)
		if (QDELETED(A) || A.loc != here)
			return FALSE
		var/mob/living/M = A
		if (istype(M) && M.buckled)
			if (!(M.buckled in carried))
				return FALSE
			seated += M
		else
			ordered += A
		destinations[A] = there
	ordered += seated
	ordered += src
	destinations[src] = there
	if (!level_load_transfer(ordered, destinations))
		return FALSE
	playsound(there, 'sound/effects/ladder.ogg', 40, TRUE)
	return TRUE

// Moves the platform and its riders to level z. TRUE when it got there.
/// Moves the platform and its load to level z. Returns FALSE when any part cannot arrive.
/obj/structure/lift_platform/proc/arrive(z, list/carried = null)
	var/turf/here = get_turf(src)
	var/turf/there = lift_turf_on(here, z)
	if (!there || here == there || !lift_stop_open(there))
		return FALSE
	if (isnull(carried))
		carried = riders()
	else
		// Do not move a stale or caller-supplied rider from a different floor.
		carried = carried.Copy()
		for (var/atom/movable/A in carried.Copy())
			if (QDELETED(A) || A.loc != here || !storey_same_actual_floor(src, A))
				carried -= A
	if (load_refusal(carried))
		return FALSE
	for (var/obj/structure/trains/storage/miningcart/C in carried)
		for (var/mob/living/M in there) // any storey: the storey is checked below
			if (storey_same_actual_floor(src, M))
				return FALSE
		break
	return native_load_arrive(here, there, carried)

// Rides to level z, worked by user (the rider, or whoever called it).
/// Starts a trip of the platform to level z for user. Returns FALSE if it cannot go.
/obj/structure/lift_platform/proc/travel(mob/living/user, z, rider = TRUE)
	if (in_motion() || storey_fitting || !z || z == src.z || (rider && !freight_operator(user)))
		return FALSE
	var/list/levels = shaft_levels()
	if (!(z in levels))
		to_chat(user, SPAN_WARNING("The shaft is blocked."))
		return FALSE
	var/refusal = load_refusal()
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return FALSE
	var/storeys = abs(levels.Find(z) - levels.Find(src.z))
	var/drive = best_drive()
	if (!rider && drive_kind(drive) == LIFT_DRIVE_HAND)
		return FALSE
	var/obj/structure/lift_drive/D = istype(drive, /obj/structure/lift_drive) ? drive : null
	if (D && !D.spend(storeys))
		to_chat(user, SPAN_WARNING("\The [D] can't wind that far."))
		return FALSE
	if (D)
		machine_driven_tick(D, storeys * 0.25) // machine_upkeep.dm
	var/turf/start = get_turf(src)
	moving = TRUE
	if (D)
		D.run_icon(TRUE)
	visible_message(SPAN_NOTICE(drive_kind(drive) == LIFT_DRIVE_HAND ? "[user] starts winding \the [src] [levels.Find(z) > levels.Find(src.z) ? "up" : "down"]." : "\The [src] starts to move [levels.Find(z) > levels.Find(src.z) ? "up" : "down"]."))
	var/done = do_after(user, travel_time(drive, storeys), rider ? src : user)
	if (D && !QDELETED(D))
		D.run_icon(FALSE)
	moving = FALSE
	if (QDELETED(src) || !done || get_turf(src) != start)
		return FALSE
	if (rider && !freight_operator(user))
		return FALSE
	return finish_travel(user, z, levels)

// Take one fresh snapshot after winding. Use it for both admission and arrival.
/// Completes a trip to level z, moving the load and announcing the stop. Returns TRUE on success.
/obj/structure/lift_platform/proc/finish_travel(mob/living/user, z, list/levels)
	var/list/carried = riders()
	var/refusal = load_refusal(carried)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return FALSE
	if (!(z in shaft_levels()) || !arrive(z, carried))
		to_chat(user, SPAN_WARNING("The shaft is blocked."))
		return FALSE
	visible_message(SPAN_NOTICE("\The [src] stops at the [storey_label(levels, z)]."))
	return TRUE

/obj/structure/lift_platform/attack_hand(mob/living/user)
	if (!isliving(user) || user.incapacitated())
		return
	if (!freight_operator(user))
		to_chat(user, SPAN_NOTICE("Stand on \the [src] to ride it, or beside a loaded freight car."))
		return
	if (in_motion())
		return
	var/list/levels = storey_fitting ? list() : shaft_levels()
	var/list/freight = freight_stops()
	var/list/storeys = storey_stops() // storey_lifts.dm
	if (levels.len < 2 && !freight.len && !storeys.len)
		to_chat(user, SPAN_WARNING("There is no open shaft above or below \the [src]. Keep the shaft clear and open any floor hatches; up through storeys, leave the floor over the lift unlaid and a landing beside it."))
		return
	var/list/choices = list()
	for (var/z in levels)
		if (z != src.z)
			choices[capitalize(storey_label(levels, z))] = z
	var/list/options = list()
	for (var/label in choices)
		options += label
	var/list/storey_choices = list()
	for (var/floor in freight)
		var/label = "Storey [floor] shaft stop"
		storey_choices[label] = floor
		options += label
	var/list/ride_choices = list()
	storey_stop_choices(options, ride_choices)
	options += "Cancel"
	var/pick = WWinput(user, "Which stop?", "Lift", "Cancel", options)
	if (!istext(pick) || QDELETED(src) || QDELETED(user) || !freight_operator(user))
		return
	if (pick in ride_choices)
		storey_travel(user, ride_choices[pick], TRUE)
	else if (pick in storey_choices)
		freight_storey_travel(user, storey_choices[pick])
	else if (pick in choices)
		travel(user, choices[pick], TRUE)

/obj/structure/lift_platform/examine(mob/user, distance = -1)
	..()
	if (get_dist(user, src) > 2)
		return
	var/list/levels = storey_fitting ? list() : shaft_levels()
	var/list/freight = freight_stops()
	var/list/storeys = storey_stops() // storey_lifts.dm
	if (storeys.len)
		var/list/names = list()
		for (var/s in storeys)
			names += storey_lift_stop_name(s)
		to_chat(user, SPAN_NOTICE("It is at the [storey_lift_stop_name(storey_fitting)]. Its shaft stops at the [english_list(names)]."))
	if (freight.len)
		to_chat(user, SPAN_NOTICE("Clear shared shaft stops: [jointext(freight, ", ")]. Use iron rails on the car to fit a guide down to an excavated storey."))
	if (levels.len < 2 && !freight.len && !storeys.len)
		to_chat(user, SPAN_NOTICE("There is no open shaft above or below it."))
	else if (levels.len >= 2)
		to_chat(user, SPAN_NOTICE("Its shaft has [levels.len] stops; it is at the [storey_label(levels, z)]."))
	switch (drive_kind(best_drive()))
		if (LIFT_DRIVE_ELECTRIC)
			to_chat(user, SPAN_NOTICE("An electric motor winds it."))
		if (LIFT_DRIVE_STEAM)
			to_chat(user, SPAN_NOTICE("A steam engine winds it."))
		if (LIFT_DRIVE_MOVER)
			to_chat(user, SPAN_NOTICE("A turning wheel beside the shaft winds it."))
		else
			to_chat(user, SPAN_NOTICE("It is wound by hand from the platform."))

// ---- calling ----------------------------------------------------------------------------

/obj/structure/lift_call
	name = "lift bell"
	desc = "A bell on a bracket beside a lift shaft. Ring it to call the lift to this floor."
	icon = 'icons/obj/lifts.dmi'
	icon_state = "lift_bell"
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/lit_state = null

/obj/structure/lift_call/button
	name = "lift call button"
	desc = "A call button beside a lift shaft. Press it to bring the lift to this floor."
	icon_state = "lift_button"
	lit_state = "lift_button_lit"

// The platform of the shaft beside this call, on any level of its column.
/// Returns the lift platform this call button is next to, or null if none is found.
/obj/structure/lift_call/proc/find_platform()
	var/turf/here = get_turf(src)
	if (!here)
		return null
	for (var/turf/N in range(1, here))
		if (N == here)
			continue
		var/obj/structure/lift_platform/P = locate() in N // any storey: a lift shaft runs through every storey of the tile
		if (P)
			return P
		var/turf/T = N
		var/z = here.z
		var/count = 0
		while (count < LIFT_MAX_STOREYS)
			z = multiz_level_below(z)
			T = z ? lift_turf_on(N, z) : null
			if (!T)
				break
			for (var/obj/structure/lift_platform/candidate in T) // any storey: a lift shaft runs through every storey of the tile
				if (here.z in candidate.shaft_levels())
					return candidate
			count++
		z = here.z
		count = 0
		while (count < LIFT_MAX_STOREYS)
			z = multiz_level_above(z)
			T = z ? lift_turf_on(N, z) : null
			if (!T)
				break
			for (var/obj/structure/lift_platform/candidate in T) // any storey: a lift shaft runs through every storey of the tile
				if (here.z in candidate.shaft_levels())
					return candidate
			count++
	return null

/obj/structure/lift_call/attack_hand(mob/living/user)
	if (!isliving(user) || user.incapacitated() || !Adjacent(user))
		return
	var/obj/structure/lift_platform/P = find_platform()
	if (lit_state)
		flick(lit_state, src)
		playsound(src, 'sound/machines/button.ogg', 40, TRUE)
	else
		playsound(src, 'sound/effects/deskbell.ogg', 50, TRUE)
	if (!P)
		to_chat(user, SPAN_WARNING("There is no lift in the shaft beside \the [src]."))
		return
	if (P.z == z && storey_of(P) == storey_of(src))
		to_chat(user, SPAN_NOTICE("The lift is already here."))
		return
	// Up and down a shaft through storeys (storey_lifts.dm).
	if (storey_call(user, P))
		return
	if (P.z == z)
		to_chat(user, SPAN_NOTICE("The lift is already here."))
		return
	if (P.drive_kind(P.best_drive()) == LIFT_DRIVE_HAND)
		user.visible_message(SPAN_NOTICE("[user] rings \the [src]."), SPAN_NOTICE("You ring \the [src]. Whoever rides the lift must wind it here."))
		for (var/mob/living/M in get_turf(P)) // any storey: riders stand on the platform's tile
			to_chat(M, SPAN_NOTICE("You hear the lift bell ring at another floor."))
		return
	if (P.moving)
		to_chat(user, SPAN_NOTICE("The lift is already moving."))
		return
	to_chat(user, SPAN_NOTICE("You call the lift. Wait here for it."))
	var/turf/stop = lift_turf_on(get_turf(P), z)
	if (!stop || !(z in P.shaft_levels()))
		to_chat(user, SPAN_WARNING("The shaft doesn't reach this floor."))
		return
	P.travel(user, z, FALSE)

#undef LIFT_HAND_TIME
#undef LIFT_STEAM_FACTOR
#undef LIFT_ELECTRIC_TIME
#undef LIFT_MIN_TIME
#undef LIFT_MAX_STOREYS
#undef LIFT_DRIVE_HAND
#undef LIFT_DRIVE_MOVER
#undef LIFT_DRIVE_STEAM
#undef LIFT_DRIVE_ELECTRIC
