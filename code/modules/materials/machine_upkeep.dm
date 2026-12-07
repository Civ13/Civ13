// Part wear in use for things built from machine parts by a recipe
// (machine_slots.dm, "Anything else built from machine parts"): wheeled carts,
// timepieces, locks, door closers, traps and power tools. Component wear
// part 3 (Val 2026-12-06): a worn-out part stops the thing or makes it hard
// work until a new part is fitted; the thing itself never breaks from it.
//
// Locks and door closers stop being items once fitted, so their one spring's
// wear (0 to MACHINE_PART_WORN_OUT) is kept as a number on the lock datum or
// the door, and handed back to the item when it comes off.

// Tiles a cart rolls for one job on its wheels: standard wooden wheels last
// about 20,000 tiles.
#define MACHINE_ROLL_TILES_PER_JOB 50
// A worn-out wheel drags like a full cart; a worn one a quarter more.
#define MACHINE_WORN_WHEEL_DRAG 3
#define MACHINE_WORN_WHEEL_FACTOR 1.25
// Turns of a key, dial or thumb-turn, and shuttings of a door, for one job on a spring.
#define MACHINE_SPRING_TURNS_PER_JOB 8
// Reading a watch or wall clock: a twentieth of a job.
#define MACHINE_TIMEPIECE_READ_JOBS 0.05
// A tower clock wears its train half a job each hour it strikes.
#define MACHINE_TOWER_CLOCK_HOUR_JOBS 0.5
// Jobs a sprung trap takes off its spring.
#define MACHINE_TRAP_SNAP_JOBS 2
// A power tool grinding on a worn-out part takes this much more wear itself.
#define MACHINE_POWER_TOOL_WORN_WEAR 4

// ---- things that change form ----------------------------------------------

/// The recipe a thing's parts come from: a structure set up from an item
/// (a turnspit over a fire) wears the parts of the item it was made from.
/proc/machine_recipe_alias(path)
	if (ispath(path, /obj/structure/turnspit))
		return /obj/item/weapon/turnspit
	return path

/// Hands the part state of from to dest, when one becomes the other.
/proc/machine_copy_parts(obj/from, obj/dest)
	if (!from || !dest)
		return
	dest.part_key = from.part_key
	dest.part_wear = from.part_wear
	dest.part_wear_high = from.part_wear_high
	dest.part_greased = from.part_greased
	dest.grease_castor = from.grease_castor

// ---- wheels ---------------------------------------------------------------

/// How much harder M is to pull for its wheels: 1 when sound or wheelless.
/proc/machine_wheel_drag(obj/M)
	var/list/slots = machine_slots(M)
	if (!slots || !slots["wheels"])
		return 1
	var/wear = machine_slot_wear(M, "wheels")
	if (wear >= MACHINE_PART_WORN_OUT)
		return MACHINE_WORN_WHEEL_DRAG
	return wear >= MACHINE_PART_WORN ? MACHINE_WORN_WHEEL_FACTOR : 1

/// One tile rolled: wears the wheels (and an axle shaft) of anything built on wheels.
/// Called from /obj/structure/Move after a real step.
/proc/machine_rolled(obj/structure/S)
	var/list/slots = machine_slots(S)
	if (!slots || !slots["wheels"] || !machine_has_recipe_slots(S))
		return
	machine_wear(S, 1 / MACHINE_ROLL_TILES_PER_JOB, list("wheels", "shaft", "bearing"))

// ---- springs kept as a number ----------------------------------------------

/// spring wear after turns more turns, at the rate of a standard spring.
/proc/machine_spring_turned(wear, turns = 1)
	var/expected = turns * MACHINE_PART_WORN_OUT / (MACHINE_PART_BASE_LIFE * MACHINE_SPRING_TURNS_PER_JOB)
	var/add = round(expected)
	if (prob((expected - add) * 100))
		add++
	return min(MACHINE_PART_WORN_OUT, max(0, wear) + add)

/// TRUE when a fitted lock of item type item_type has a spring (machine_slots.dm).
/proc/lock_item_has_spring(item_type)
	if (!ispath(item_type))
		return FALSE
	var/list/slots = machine_slots_from_recipe(item_type)
	return slots && slots["spring"]

/// A key, dial or thumb-turn worked lock L. FALSE (with a message) when its
/// worn-out spring will not catch: it still unlocks, but will not lock.
/proc/lock_spring_turn(datum/lock/L, atom/host, mob/user, locking)
	if (!L || !lock_item_has_spring(L.item_type))
		return TRUE
	if (locking && L.spring_wear >= MACHINE_PART_WORN_OUT)
		if (user)
			to_chat(user, SPAN_WARNING("The bolt of \the [L.name()] will not catch: its spring is worn out. Use a new spring on \the [host] to replace it."))
		return FALSE
	L.spring_wear = machine_spring_turned(L.spring_wear)
	return TRUE

/// TRUE when the fitted closer on D has a spring.
/obj/structure/simple_door/proc/door_closer_has_spring()
	return door_closer && lock_item_has_spring(door_fitting_item_type(door_closer))

/// TRUE when the door's closer spring is worn out and no longer shuts it.
/obj/structure/simple_door/proc/door_closer_worn_out()
	return door_closer_has_spring() && door_closer_wear >= MACHINE_PART_WORN_OUT && !door_closer_fixed()

/// A spring used on a door with a sprung closer or a lock with a spring
/// replaces that spring. TRUE when handled.
/proc/machine_fit_host_spring(atom/host, obj/item/machine_part/spring/P, mob/living/human/H)
	if (!istype(P) || !istype(H))
		return FALSE
	var/datum/lock/L = host_lock(host)
	var/obj/structure/simple_door/D = host
	var/door_spring = istype(D) && D.door_closer_has_spring() && D.door_closer_wear > 0
	var/lock_spring = L && lock_item_has_spring(L.item_type) && L.spring_wear > 0
	if (!door_spring && !lock_spring)
		return FALSE
	if (!P.rating() || P.wear >= MACHINE_PART_WORN_OUT)
		to_chat(H, SPAN_WARNING("\The [P] is no use."))
		return TRUE
	// The more worn of the two is the one that wants it.
	var/fix_lock = lock_spring && (!door_spring || L.spring_wear >= D.door_closer_wear)
	H.visible_message(SPAN_NOTICE("[H] starts fitting a new spring to \the [host]."))
	if (!do_after(H, 40, host) || QDELETED(host) || QDELETED(P) || P.loc != H)
		return TRUE
	if (fix_lock)
		if (host_lock(host) != L)
			return TRUE
		L.spring_wear = P.wear
		to_chat(H, SPAN_NOTICE("You fit a new spring to \the [L.name()]."))
	else
		D.door_closer_wear = P.wear
		to_chat(H, SPAN_NOTICE("You fit a new spring to \the [D.door_fitting_name(D.door_closer)]."))
		D.door_schedule_close()
	H.drop_from_inventory(P)
	qdel(P)
	return TRUE

// ---- hand-worked and driven structures ------------------------------------------

/// TRUE when a worn-out part has stopped O, a thing built from machine parts by a recipe.
/proc/machine_parts_stopped(obj/O)
	return machine_has_recipe_slots(O) && machine_broken_slot(O)

/// Someone set M to work by hand (a crank, treadle, pump handle or winch).
/// FALSE (with a message) when a worn-out or jamming part refuses; otherwise
/// wears its parts by jobs and returns TRUE. Things without recipe parts always work.
/proc/machine_hand_work(obj/M, mob/user, jobs = 1)
	if (!machine_has_recipe_slots(M))
		return TRUE
	if (machine_work_refusal(M, user))
		return FALSE
	machine_wear(M, jobs)
	return TRUE

/// One driven step of M (a drum, screw or lift drive): FALSE when a worn-out
/// part has stopped it, otherwise wears its parts by jobs and returns TRUE.
/proc/machine_driven_tick(obj/M, jobs)
	if (!machine_has_recipe_slots(M))
		return TRUE
	if (machine_broken_slot(M))
		return FALSE
	machine_wear(M, jobs)
	return TRUE

/// Why fire pump P will not throw a jet for its parts, or null.
/proc/machine_jet_refusal(obj/structure/fire_pump/P)
	var/broken = machine_has_recipe_slots(P) ? machine_broken_slot(P) : null
	if (!broken)
		return null
	var/list/slots = machine_slots(P)
	var/obj/item/machine_part/part = slots[broken][1]
	return "\The [P] will not pump: its [initial(part.part_noun)] is worn out. Fit a new one."

// ---- timepieces --------------------------------------------------------------

/// TRUE when O is a timepiece stopped by a worn-out part.
/proc/machine_timepiece_stopped(obj/O)
	return machine_parts_stopped(O)

/// Someone read timepiece O: a little wear on its train.
/proc/machine_timepiece_read(obj/O)
	if (machine_has_recipe_slots(O))
		machine_wear(O, MACHINE_TIMEPIECE_READ_JOBS)

/// A tower clock struck the hour: wear on its train. FALSE when a worn-out part has stopped it.
/proc/machine_tower_clock_hour(obj/structure/tower_clock/C)
	if (!machine_has_recipe_slots(C))
		return TRUE
	machine_wear(C, MACHINE_TOWER_CLOCK_HOUR_JOBS)
	return !machine_broken_slot(C)

// ---- traps -------------------------------------------------------------------

/// TRUE when trap T can be set; says why not when its spring is worn out.
/proc/machine_trap_settable(obj/item/T, mob/user)
	if (!machine_has_recipe_slots(T) || !machine_broken_slot(T))
		return TRUE
	if (user)
		to_chat(user, SPAN_WARNING("\The [T] will not set: its spring is worn out. Use a new spring on it."))
	return FALSE

/// Trap T went off: wear on its spring.
/proc/machine_trap_snapped(obj/item/T)
	if (machine_has_recipe_slots(T))
		machine_wear(T, MACHINE_TRAP_SNAP_JOBS)

// ---- power tools -------------------------------------------------------------

/// Item wear hook (item_wear.dm): a tool built from machine parts wears its
/// parts with each job, and grinding on a worn-out part wears the tool itself
/// MACHINE_POWER_TOOL_WORN_WEAR times as fast. Returns the item wear to apply.
/proc/machine_item_work_wear(obj/item/I, amount, cause)
	if (cause != WEAR_WORK || !machine_has_recipe_slots(I))
		return amount
	machine_wear(I)
	if (machine_broken_slot(I))
		if (ismob(I.loc) && prob(20))
			to_chat(I.loc, SPAN_WARNING("\The [I] grinds and rattles: a part is worn out. Fit a new one before it shakes itself apart."))
		return amount * MACHINE_POWER_TOOL_WORN_WEAR
	return amount

#undef MACHINE_ROLL_TILES_PER_JOB
#undef MACHINE_WORN_WHEEL_DRAG
#undef MACHINE_WORN_WHEEL_FACTOR
#undef MACHINE_SPRING_TURNS_PER_JOB
#undef MACHINE_TIMEPIECE_READ_JOBS
#undef MACHINE_POWER_TOOL_WORN_WEAR
#undef MACHINE_TOWER_CLOCK_HOUR_JOBS
#undef MACHINE_TRAP_SNAP_JOBS
