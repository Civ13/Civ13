// Lifting: heavy things need a hoist, and the shear legs that hoist them.
//
// A ladder no longer carries an anvil, furnace, kiln, machine, cannon or
// vehicle part along with the climber. Shear legs - two timbers lashed at
// the head with a block and tackle - move one unfastened object between a
// level and the one above or below it, through open air beside the legs.
// Nothing is stored inside the legs and nothing ticks: a haul is one wait.


// Too heavy to drag up or down a ladder.
var/global/list/hoist_only_types = list(
	/obj/structure/anvil,
	/obj/structure/furnace,
	/obj/structure/oven,
	/obj/structure/sawmill,
	/obj/structure/mill,
	/obj/structure/workshop_machine,
	/obj/structure/engine,
	/obj/structure/vehicleparts,
	/obj/structure/cannon,
	/obj/structure/drill,
	/obj/structure/printingpress,
	/obj/structure/factory_fabricator,
	/obj/structure/tanning_drum,
	/obj/structure/research_forge,
	/obj/structure/rocket_section,
)
// Light enough to carry on a ladder although their parent type is listed.
var/global/list/hoist_exempt_types = list(
	/obj/structure/workshop_machine/bellows,
	/obj/structure/workshop_machine/shear_legs,
)

/// Returns TRUE when atom A is heavy enough to need a hoist to move between levels.
/proc/needs_hoist(atom/movable/A)
	if (!isobj(A))
		return FALSE
	for (var/light in hoist_exempt_types)
		if (istype(A, light))
			return FALSE
	for (var/heavy in hoist_only_types)
		if (istype(A, heavy))
			return TRUE
	return FALSE

// Wheeled loads roll on the flat and cannot be bumped up steps.
var/global/list/wheeled_load_types = list(
	/obj/structure/shopping_cart,
	/obj/structure/bed/chair/wheelchair,
	/obj/structure/closet/crate/cart,
	/obj/structure/vehicle/carriage,
)

/// Returns TRUE when atom A is a wheeled load.
/proc/is_wheeled_load(atom/movable/A)
	for (var/wheeled in wheeled_load_types)
		if (istype(A, wheeled))
			return TRUE
	return FALSE

// Why a pulled thing cannot come along between levels, or null when it can.
// Stairs take what a body can drag up steps: people, animals, crates and
// loose items, but not the hoist-only heavy things or wheeled carts. A ladder
// needs both hands on the rungs, so only a person, a small animal or a loose
// item can be hauled up or down one; crates, furniture and big animals cannot.
// A ramp (ramps.dm) carries what stairs do, and with carries at RAMP_WHEELS
// wheeled loads too; at RAMP_HEAVY a hoist-only load goes up with a helper
// beside the hauler.
/// Returns text explaining why load A cannot be moved between levels, or null if it can.
/proc/level_change_load_problem(atom/movable/A, ladder = FALSE, carries = 0, mob/living/hauler = null)
	if (!A)
		return null
	if (isliving(A))
		var/mob/living/L = A
		if (ladder && L.mob_size > MOB_MEDIUM)
			return "\The [A] is too big to haul up or down a ladder. Lead it round by the stairs."
		return null
	if (!isobj(A))
		return null
	if (needs_hoist(A))
		if (carries >= RAMP_HEAVY)
			if (ramp_haul_helper(hauler, A))
				return null
			return "\The [A] is too heavy to haul up the ramp alone. Someone has to stand beside you or the load and help."
		return "\The [A] is far too heavy to haul [ladder ? "on a ladder" : "up or down stairs"]. Set up shear legs beside the drop and hoist it."
	if (is_wheeled_load(A) && carries < RAMP_WHEELS)
		return "\The [A] runs on wheels and can't be dragged up or down [ladder ? "a ladder" : "steps"]. Wheels need a timber or stone ramp."
	if (ladder && !isitem(A))
		return "You need both hands for the rungs, so you can't drag \the [A] up or down a ladder. Take it by the stairs, or hoist it with shear legs or a lift."
	return null

// Another person who can help haul a heavy load up a gentle ramp: awake,
// free and standing beside the hauler or the load.
/// Returns a helper who can assist hauler with moving a load up a ramp, or null.
/proc/ramp_haul_helper(mob/living/hauler, atom/movable/load)
	if (!hauler || !load || !isturf(hauler.loc))
		return null
	for (var/mob/living/human/H in range(1, hauler) | range(1, load))
		if (H == hauler || H == load || H.stat || H.lying || H.restrained() || H.buckled || H.z != hauler.z || storey_out_of_reach(hauler, H))
			continue
		return H
	return null

// TRUE, with the reason told to the climber, when what they pull cannot go
// on a ladder. Every ladder climb in multiz/structures.dm asks this before
// and after the wait.
/// Returns TRUE and warns when M is pulling a load a ladder will not take.
/proc/ladder_refuses_load(mob/M)
	if (!M || !M.pulling)
		return FALSE
	var/problem = level_change_load_problem(M.pulling, TRUE)
	if (!problem)
		return FALSE
	to_chat(M, SPAN_WARNING("[problem] Let go of it to climb."))
	return TRUE

// Stairs or a ramp, before the climber moves: let go of what cannot come
// along, with the reason, and keep hold of what can.
/// Checks whether the load M is pulling can use the stairs to destination, and drops it if not.
/proc/stairs_check_load(mob/living/M, turf/destination, obj/covers/route = null)
	if (!M || !M.pulling)
		return
	var/atom/movable/load = M.pulling
	var/problem = isturf(load.loc) ? level_change_load_problem(load, FALSE, route ? route.ramp_carries : 0, M) : "You lose your hold on \the [load]."
	if (!problem && !persistence_movement_allowed(load, destination))
		problem = "\The [load] can't come with you there."
	if (!problem)
		return
	to_chat(M, SPAN_WARNING("[problem] You let go of it."))
	M.stop_pulling()

// Stairs, after the climber has moved: what they still pull lands on their
// tile, so the pull holds and the next step drags it on. Someone sitting in a
// pulled chair comes with it.
/// Brings the load M is pulling, and any rider, along after M takes the stairs.
/proc/stairs_bring_load(mob/living/M)
	if (!M || !M.pulling || !isturf(M.loc) || QDELETED(M.pulling))
		return
	var/atom/movable/load = M.pulling
	var/mob/living/rider = isobj(load) ? load:buckled_mob : null
	if (!load.forceMove(M.loc))
		M.stop_pulling()
		return
	if (rider && rider.buckled == load && rider.loc != load.loc)
		rider.forceMove(load.loc)

//////////////////////////////////////////////////////////////////////////////
// Shear legs

/obj/structure/workshop_machine/shear_legs
	name = "shear legs"
	desc = "Two timbers lashed at the head, with a block and tackle. Drag an unfastened object next to them onto the legs to raise it to the level above or lower it to the level below, through open air. Click them with an empty hand to haul up something lying below. Anvils, furnaces, kilns, machines, cannon and vehicle parts cannot go on a ladder and need a hoist like this."
	icon = 'icons/obj/lifting_machines.dmi'
	icon_state = "shear_legs"
	var/reach = 2 // tiles from the legs a load can land or be picked up below
	var/lift_levels = 1
	var/storey_levels = 1 // storeys it raises or lowers a load at once (multiz/storey_hoists.dm)
	var/haul_time = 60
	var/heavy_time = 100 // a hoist-only load
	var/base_state = "shear_legs"

// Why this cannot be slung, or null when it can.
/// Returns the reason A cannot be slung from the shear legs, or null if it can.
/obj/structure/workshop_machine/shear_legs/proc/sling_problem(atom/movable/A)
	if (A == src || !isturf(A.loc) || !(istype(A, /obj/item) || istype(A, /obj/structure)))
		return "That cannot be slung from \the [src]."
	if (A.anchored)
		return "\The [A] is fastened down. Unfasten it first."
	if (locate(/mob/living) in A)
		return "Someone is inside \the [A]."
	return null

// How far from the hoist a load on its own level can be slung. A rail crane
// picks up anywhere under its jib (train_crane.dm).
/// Returns how many tiles away the shear legs can sling a load from.
/obj/structure/workshop_machine/shear_legs/proc/sling_reach()
	return 1

/// Returns TRUE when H is close and able enough to work the shear legs.
/obj/structure/workshop_machine/shear_legs/proc/hauler_ready(mob/living/human/H)
	return !QDELETED(src) && anchored && istype(H) && within_reach(src, H) && H.z == z && !H.incapacitated() && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required

// The nearest clear, supported turf within reach of the legs on that level.
// With below_open_air the tile over it on the legs' own level must be open
// air, so a load is never lowered through a floor.
/// Returns the best clear turf on the given level to land a load, or null.
/obj/structure/workshop_machine/shear_legs/proc/landing_on(level, below_open_air = FALSE)
	var/turf/centre = level ? locate(x, y, level) : null
	if (!centre)
		return null
	var/turf/best = null
	var/best_dist = 0
	for (var/turf/T in range(reach, centre))
		if (!ledge_landing_clear(T))
			continue
		if (below_open_air && !edge_open_air(locate(T.x, T.y, z)))
			continue
		var/d = get_dist(T, centre)
		if (!best || d < best_dist)
			best = T
			best_dist = d
	return best

// Where a load beside the legs would go: list("Raise ..." = turf, ...).
/// Returns the destinations the given load can be hauled to.
/obj/structure/workshop_machine/shear_legs/proc/haul_choices(atom/movable/load, list/destination_checks = null)
	var/list/choices = list()
	// Between storeys of this level (multiz/storey_hoists.dm): label = list(turf, storey).
	storey_haul_choices(load, choices)
	if (storey_of(src) || storey_of(load))
		return choices
	var/up = multiz_level_above(z)
	if (storey_level_allowed(up) && edge_open_air(locate(load.x, load.y, up)))
		var/turf/top = landing_on(up)
		if (top)
			choices["Raise it to the level above"] = top
	var/turf/bottom = landing_on(multiz_level_below(z), TRUE)
	if (bottom)
		choices["Lower it to the level below"] = bottom
	return choices

// Powered cranes can admit a narrower recovery route without changing ordinary hoists.
/// Returns TRUE when the column below the source turf is open air.
/obj/structure/workshop_machine/shear_legs/proc/haul_below_column(turf/source)
	return edge_open_air(locate(source.x, source.y, z))

/// Returns TRUE when the load below may be hauled. True by default.
/obj/structure/workshop_machine/shear_legs/proc/haul_below_load(obj/load, turf/source)
	return TRUE

/// Returns TRUE when the load can be hauled from where it is to the destination.
/obj/structure/workshop_machine/shear_legs/proc/haul_route_valid(obj/load, turf/destination)
	var/turf/source = load.loc
	if (!istype(source))
		return FALSE
	if (destination.z != z)
		if (source.z != z)
			return FALSE
		// Raising uses the column above the load. Lowering uses the column
		// above the landing. The shaft can change while the tackle is moving.
		var/level = z
		for (var/i = 1 to lift_levels)
			level = multiz_level_above(level)
			if (!level || !edge_open_air(locate(source.x, source.y, level)))
				break
			if (level == destination.z)
				return TRUE
		level = z
		for (var/i = 1 to lift_levels)
			if (!edge_open_air(locate(destination.x, destination.y, level)))
				break
			level = multiz_level_below(level)
			if (!level)
				break
			if (level == destination.z)
				return TRUE
		return FALSE
	if (source.z == z)
		return TRUE
	if (source.z != multiz_level_below(z) || abs(source.x - x) > reach || abs(source.y - y) > reach || abs(destination.x - x) > reach || abs(destination.y - y) > reach)
		return FALSE
	return haul_below_column(source) && haul_below_load(load, source)

// Unfastened objects on the level below, under open air within reach.
/// Returns the list of loads on the level below that can be hauled up.
/obj/structure/workshop_machine/shear_legs/proc/loads_below()
	var/list/found = list()
	var/down = multiz_level_below(z)
	var/turf/centre = down ? locate(x, y, down) : null
	if (!centre)
		return found
	for (var/turf/T in range(reach, centre))
		if (!haul_below_column(T))
			continue
		for (var/obj/O in T) // any storey: these are on the level below
			if (!sling_problem(O) && haul_below_load(O, T))
				found["[O.name] ([length(found) + 1])"] = O
	return found

/obj/structure/workshop_machine/shear_legs/MouseDrop_T(atom/movable/dropping, mob/living/human/user)
	if (!istype(user) || !istype(dropping) || ismob(dropping) || user.incapacitated() || !within_reach(src, user))
		return
	if (busy)
		to_chat(user, SPAN_WARNING("\The [src] are already hauling a load."))
		return
	if (!anchored)
		to_chat(user, SPAN_WARNING("Fasten \the [src] down first."))
		return
	if (!within_reach(src, dropping, sling_reach()) || dropping.z != z)
		to_chat(user, SPAN_WARNING(sling_reach() > 1 ? "\The [dropping] is out of \the [src]'s reach. Bring it within [sling_reach()] tiles." : "Bring \the [dropping] right beside \the [src] first."))
		return
	var/problem = sling_problem(dropping)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	var/list/destination_checks = list()
	var/list/choices = haul_choices(dropping, destination_checks)
	if (!length(choices))
		to_chat(user, SPAN_WARNING("There is nowhere to hoist \the [dropping] to. Raising needs open air above the load and a clear floor within [reach] tiles of \the [src] on the level above; lowering needs open air beside \the [src] with clear ground under it."))
		return
	var/choice = length(choices) == 1 ? choices[1] : player_input(user, "Where should \the [dropping] go?", "Shear legs", null, "anything", choices, TRUE)
	if (!choice || busy || !hauler_ready(user) || sling_problem(dropping) || !within_reach(src, dropping, sling_reach()) || dropping.z != z)
		return
	var/list/to_storey = choices[choice]
	if (islist(to_storey)) // a storey of this level (multiz/storey_hoists.dm)
		var/s = to_storey[2]
		var/turf/spot = storey_pick_landing(user, dropping, to_storey[1], s, storey_of(dropping))
		if (!spot || busy || !hauler_ready(user) || sling_problem(dropping) || !within_reach(src, dropping, sling_reach()))
			return
		haul(user, dropping, spot, s)
		return
	haul(user, dropping, choices[choice], null, destination_checks[choice])

/obj/structure/workshop_machine/shear_legs/attack_hand(mob/living/human/H)
	if (!istype(H))
		return
	if (busy)
		to_chat(H, SPAN_WARNING("\The [src] are already hauling a load."))
		return
	if (!anchored)
		to_chat(H, SPAN_WARNING("Fasten \the [src] down first."))
		return
	// Up on a storey: haul from the storey below (multiz/storey_hoists.dm).
	if (storey_attack_hand(H))
		return
	var/list/loads = loads_below()
	if (!length(loads))
		to_chat(H, SPAN_NOTICE("Nothing unfastened lies below within reach. To raise or lower something on this level, drag it onto \the [src]."))
		return
	var/turf/landing = landing_on(z)
	if (!landing)
		to_chat(H, SPAN_WARNING("Clear a floor tile within [reach] tiles of \the [src] to land the load on."))
		return
	var/choice = player_input(H, "What should the legs haul up?", "Shear legs", null, "anything", loads, TRUE)
	var/obj/load = choice ? loads[choice] : null
	if (!load || busy || !hauler_ready(H) || QDELETED(load) || sling_problem(load))
		return
	var/turf/source = load.loc
	if (!istype(source) || source.z != multiz_level_below(z) || !haul_route_valid(load, landing))
		return
	haul(H, load, landing)

/obj/structure/workshop_machine/shear_legs/attackby(obj/item/I, mob/living/human/H)
	if (!istype(H))
		return
	if (handle_machine_tool(I, H))
		return
	return ..()

/// Returns TRUE when a load may land on destination at the end of a haul. A vehicle crane also lands loads on vehicle decks (vehicle_joints.dm).
/obj/structure/workshop_machine/shear_legs/proc/haul_landing_clear(turf/destination)
	return ledge_landing_clear(destination)

// One haul: the load leaves its tile only when the whole wait succeeds.
/// Hauls load to the destination turf for H. Returns TRUE on success.
// to_storey: the storey of this level the load goes to (multiz/storey_hoists.dm), or null between levels.
/obj/structure/workshop_machine/shear_legs/proc/haul(mob/living/human/H, obj/load, turf/destination, to_storey = null, datum/callback/destination_check = null)
	if (busy || !hauler_ready(H) || !destination || !(isnull(to_storey) ? haul_route_valid(load, destination) : storey_route_valid(load, destination, to_storey)) || !persistence_movement_allowed(load, destination))
		return FALSE
	if (destination_check && !destination_check.Invoke())
		to_chat(H, SPAN_WARNING("The chosen landing spot is no longer ready."))
		return FALSE
	var/turf/start = load.loc
	busy = TRUE
	icon_state = "[base_state]_haul"
	visible_message(SPAN_NOTICE("[H] slings \the [load] from \the [src] and starts to haul on the tackle."))
	playsound(src, 'sound/effects/doorcreaky.ogg', 40, TRUE)
	var/done = do_after(H, driven_time(needs_hoist(load) ? heavy_time : haul_time), src)
	busy = FALSE
	if (QDELETED(src))
		return FALSE
	icon_state = base_state
	if (!done || !hauler_ready(H) || QDELETED(load) || load.loc != start || sling_problem(load) || !(isnull(to_storey) ? haul_route_valid(load, destination) : storey_route_valid(load, destination, to_storey)) || (isnull(to_storey) && !haul_landing_clear(destination)) || (destination_check && !destination_check.Invoke()))
		to_chat(H, SPAN_WARNING("The load settles back where it was."))
		return FALSE
	if (load.pulledby)
		load.pulledby.stop_pulling()
	if (!load.persistence_set_loc(destination))
		to_chat(H, SPAN_WARNING("The load settles back where it was."))
		return FALSE
	if (!isnull(to_storey))
		storey_load_set(load, to_storey)
	playsound(destination, 'sound/effects/drop_wood.ogg', 60, TRUE)
	visible_message(SPAN_NOTICE("[H] hoists \the [load] [destination.z == z ? "up beside \the [src]" : "away on \the [src]"]."))
	load.visible_message(SPAN_NOTICE("\The [load] is set down from a hoist."))
	return TRUE

//////////////////////////////////////////////////////////////////////////////
// Treadwheel crane: the same hoist with a longer jib. Like the shear legs it
// hauls faster with a treadwheel, horse gin, mill wheel or windmill turning
// next to it (mechanical_power.dm).

/obj/structure/workshop_machine/shear_legs/crane
	name = "treadwheel crane"
	desc = "A timber crane with a long jib and a winding drum. It hoists like shear legs, but reaches three tiles: drag an unfastened object next to it onto the crane to raise or lower it one level through open air, or click it with an empty hand to haul up something lying below. A treadwheel or other prime mover turning next to it speeds the haul."
	icon_state = "treadwheel_crane"
	base_state = "treadwheel_crane"
	reach = 3
	storey_levels = 2
