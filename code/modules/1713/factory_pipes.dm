// Pipe networks (phase 1 of docs/chemistry-automation-design.md).
//
// Pipes join machines into a network. Pipes hold no reagents: a network is
// only the list of machines next to its pipes. Every two seconds, while a
// powered pump is on the network, machines that want a reagent pull it from
// machines that offer it, one tier down: sources (oil wells, water intakes,
// refinery output, draining barrel stations) feed buffers (holding tanks) and
// sinks (refinery feed, engine fuel tanks, filling barrel stations); buffers
// feed sinks. Tanks never trade with tanks, so nothing sloshes back and forth.
// Transfers move one reagent at a time and keep its data. Storage is inert.

#define FLUID_STEP_INTERVAL 2 // factory process ticks (seconds) per network step
#define FLUID_PUMP_RATE 20 // units each powered pump moves per step on its network
#define FLUID_TANK_VOLUME 1000
#define FLUID_INTAKE_RATE 10 // units of water an intake draws per step
#define FLUID_NETWORK_LIMIT 600 // pipes walked into one network
#define FLUID_IDLE_RECHECK 5 // an idle network looks again every this many steps
#define FLUID_AUDIT_STEPS 30 // nominal steps between the starts of safety sweeps
#define FLUID_AUDIT_BUDGET 32 // inspect at most this many registered pipes per step

// Factory pipe tiers: code/__defines/factory.dm

var/global/list/fluid_pipes = list()
var/global/list/fluid_pumps = list()
var/global/list/fluid_networks = list()
var/global/fluid_networks_dirty = TRUE
var/global/fluid_barrel_fittings_pending = FALSE
var/global/fluid_tick = 0
var/global/fluid_steps_since_audit = 0
var/global/fluid_audit_index = 0
var/global/obj/structure/fluid_pipe/valve/fluid_dirty_valve
var/global/fluid_step_serial = 0

/// Marks all fluid networks as needing a rebuild.
/proc/fluid_mark_dirty()
	fluid_networks_dirty = TRUE
	fluid_dirty_valve = null

// A single valve only changes connectivity on the runs it touches. If another
// edit is already pending, do not assume either edit can be handled alone.
/// Marks fluid networks as needing a rebuild, remembering valve V when only that valve changed.
/proc/fluid_mark_valve_dirty(obj/structure/fluid_pipe/valve/V)
	if (fluid_networks_dirty)
		fluid_mark_dirty()
	else
		fluid_networks_dirty = TRUE
		fluid_dirty_valve = V

//////////////////////////////////////////////////////////////////////////////
// Machine roles. A machine offers reagents from fluid_supply_holder() at
// fluid_supply_tier(), and takes them through fluid_demand()/fluid_receive()
// at fluid_demand_tier(). Zero tiers mean no role.

/// Returns the supply priority tier this object has on a fluid network. Zero by default.
/obj/proc/fluid_supply_tier()
	return 0

/// Returns the demand priority tier this object has on a fluid network. Zero by default.
/obj/proc/fluid_demand_tier()
	return 0

/// Returns the reagents holder this object supplies a fluid network from, or null.
/obj/proc/fluid_supply_holder()
	return null

// Whether pipes join this object. Items stay out unless they opt in, like a
// steel barrel fitted with a wrench (piped_barrel.dm).
/// Returns TRUE when this object may join the given fluid pipe.
/obj/proc/fluid_pipe_joinable(obj/structure/fluid_pipe/pipe)
	return !istype(src, /obj/item)

// Whether this machine lets reagent id out through pipes.
/// Returns TRUE when this object can supply reagent id to a fluid network.
/obj/proc/fluid_supplies(id)
	return TRUE

// Units of reagent id this machine would take now.
/// Returns how much of reagent id this object wants from a fluid network. Zero by default.
/obj/proc/fluid_demand(id)
	return 0

// Take amount units of reagent id. Returns the units taken.
/// Receives amount of reagent id with data from a fluid network. Returns the amount taken, zero by default.
/obj/proc/fluid_receive(id, amount, data)
	return 0

// Pipes move reagents with add/remove rather than trans_to, so carry the
// food toxin origin across by hand for the swallow log.
/// Carries the food toxin cause from source S and reagents R over to destination D.
/proc/fluid_carry_toxin_origin(obj/S, datum/reagents/R, obj/D)
	var/obj/from = isobj(R.my_atom) ? R.my_atom : S
	var/cause = food_toxin_cause(from, TRUE)
	if (!cause && from != S)
		cause = food_toxin_cause(S, TRUE)
	if (cause)
		D.note_food_toxin("[cause], piped from [S.name]")

/// Adds amount of reagent id with data to R, limited by free space. Returns how much was added.
/proc/fluid_add_to(datum/reagents/R, id, amount, data)
	if (!R || amount <= 0)
		return 0
	amount = min(amount, R.get_free_space())
	if (amount <= 0)
		return 0
	R.add_reagent(id, amount, data)
	return amount

//////////////////////////////////////////////////////////////////////////////
// Networks.

/datum/fluid_network
	var/list/pipes = list()
	var/list/members = list()
	var/idle_steps = 0
	var/rotation = 0
	var/last_moved = 0

/// Returns the total rate the network's running powered pumps supply.
/datum/fluid_network/proc/pumped_rate()
	var/rate = 0
	for (var/obj/structure/fluid_pump/P in members)
		if (P.on && P.powered && !QDELETED(P))
			rate += FLUID_PUMP_RATE
	return rate

/// Returns TRUE when O is a valid network member on a turf.
/datum/fluid_network/proc/member_ok(obj/O)
	return O && !QDELETED(O) && isturf(O.loc)

// Move up to the pumped rate from lower-tier suppliers to higher-tier demanders.
/// Moves fluid between suppliers and consumers for one step. Returns the amount moved.
/datum/fluid_network/proc/network_step()
	// Water towers feed sinks by gravity, pump or no pump (water_treatment.dm).
	last_moved = water_tower_step() + desalinator_network_step()
	var/budget = pumped_rate()
	if (budget <= 0)
		return last_moved
	var/list/suppliers = list()
	var/list/demanders = list()
	for (var/obj/O in members)
		if (!member_ok(O))
			continue
		if (O.fluid_supply_tier() && O.fluid_supply_holder())
			suppliers += O
		if (O.fluid_demand_tier())
			demanders += O
	if (!suppliers.len || !demanders.len)
		return last_moved
	// Rotate the starting supplier so equal sources share the work.
	rotation = (rotation % suppliers.len) + 1
	var/list/ordered = suppliers.Copy(rotation) + suppliers.Copy(1, rotation)
	for (var/tier in list(FLUID_TIER_SINK, FLUID_TIER_BUFFER))
		for (var/obj/D in demanders)
			if (D.fluid_demand_tier() != tier)
				continue
			for (var/obj/S in ordered)
				if (S == D || S.fluid_supply_tier() >= tier)
					continue
				var/datum/reagents/R = S.fluid_supply_holder()
				if (!R)
					continue
				for (var/datum/reagent/reagent in R.reagent_list.Copy())
					var/id = reagent.id
					if (!S.fluid_supplies(id))
						continue
					var/amount = min(budget, reagent.volume, D.fluid_demand(id))
					if (amount <= 0)
						continue
					// A charged chlorinator kills germs where they come in (water_treatment.dm).
					if (id == "cholera" && kill_germs(amount))
						R.remove_reagent(id, amount, exact = TRUE)
						continue
					var/data = R.get_data(id)
					var/is_toxin = istype(reagent, /datum/reagent/toxin)
					// Debit the entry being credited, not every alcohol (#6870).
					R.remove_reagent(id, amount, exact = TRUE)
					var/taken = D.fluid_receive(id, amount, data)
					if (taken > 0 && is_toxin)
						fluid_carry_toxin_origin(S, R, D)
					if (taken < amount)
						// Anything refused goes back where it came from.
						R.add_reagent(id, amount - taken, data)
					budget -= taken
					last_moved += taken
					if (budget <= 0)
						return last_moved
	return last_moved

/// Returns the pipes and fluid devices that connect to pipe P.
/proc/fluid_pipe_neighbours(obj/structure/fluid_pipe/P, ignore_origin_state = FALSE)
	var/list/found = list()
	if (!isturf(P.loc) || (!ignore_origin_state && !P.fluid_open()))
		return found
	// Only pipes on the same storey join side by side (storey_plumbing.dm).
	var/storey = storey_of(P)
	for (var/d in cardinal)
		var/turf/T = get_step(P, d)
		if (!T)
			continue
		for (var/obj/structure/fluid_pipe/N in T) // any storey: the storey is checked below
			if (N.fluid_open() && !QDELETED(N) && storey_of(N) == storey)
				found += N
	// Floor sleeves join pipes at the same spot one storey up or down, both ways,
	// or on the next native level from the ground.
	var/turf/here = get_turf(P)
	var/obj/structure/floor_sleeve/S = floor_sleeve_at(here, storey)
	for (var/up in list(TRUE, FALSE))
		if (floor_sleeve_storey_partner(S, up))
			var/other = storey + (up ? 1 : -1)
			for (var/obj/structure/fluid_pipe/N in here) // any storey: the storey is checked below
				if (N != P && N.fluid_open() && !QDELETED(N) && storey_of(N) == other)
					found += N
			continue
		if (storey)
			continue
		var/turf/T = floor_sleeve_link(here, up)
		if (!T)
			continue
		for (var/obj/structure/fluid_pipe/N in T) // any storey: the storey is checked below
			if (N.fluid_open() && !QDELETED(N) && !storey_of(N))
				found += N
	return found

/// Returns TRUE when O supplies, demands, pumps or stores fluid.
/proc/fluid_has_role(obj/O)
	return O.fluid_supply_tier() || O.fluid_demand_tier() || istype(O, /obj/structure/fluid_pump) || istype(O, /obj/structure/fluid_vessel)

/// Records the location, openness, neighbours and members of pipe P for change checks.
/proc/fluid_pipe_observe(obj/structure/fluid_pipe/P)
	var/list/state = list(P.loc, P.fluid_open(), null, null)
	if (!isturf(P.loc) || !state[2])
		return state
	state[3] = fluid_pipe_neighbours(P)
	var/list/members = list()
	var/storey = storey_of(P)
	for (var/turf/T in list(P.loc) + P.fluid_adjacent_turfs())
		for (var/obj/O in T) // any storey: the storey is checked below
			if (!istype(O, /obj/structure/fluid_pipe) && !QDELETED(O) && storey_of(O) == storey && O.fluid_pipe_joinable(P) && fluid_has_role(O))
				members |= O
	state[4] = members
	return state

/// Returns a list of weak references to the objects in targets.
/proc/fluid_weak_observations(list/targets)
	var/list/refs = list()
	for (var/datum/D in targets)
		refs += WEAKREF(D)
	return refs

/// Returns TRUE when two observed lists still hold the same live objects.
/proc/fluid_observed_list_matches(list/before, list/after)
	if (length(before) != length(after))
		return FALSE
	for (var/i in 1 to length(before))
		var/datum/D = after[i]
		if (before[i] != D.weak_reference || QDELETED(D))
			return FALSE
	return TRUE

// The safety sweep catches raw loc, anchor and role changes, including moved
// or deleted fittings missed by gameplay hooks. It neither recreates network
// datums nor redraws pipes when the topology is unchanged.
/// Periodically audits the pipes for changes. Returns TRUE when a network needs rebuilding.
/proc/fluid_audit_changed()
	if (!fluid_pipes.len)
		return FALSE
	fluid_steps_since_audit++
	if (!fluid_audit_index)
		if (fluid_steps_since_audit < FLUID_AUDIT_STEPS)
			return FALSE
		fluid_audit_index = 1
		fluid_steps_since_audit = 0
	var/edge = min(fluid_pipes.len, fluid_audit_index + FLUID_AUDIT_BUDGET - 1)
	while (fluid_audit_index <= edge)
		var/obj/structure/fluid_pipe/P = fluid_pipes[fluid_audit_index++]
		if (QDELETED(P) || !P.fluid_observation)
			return TRUE
		var/list/before = P.fluid_observation
		// Most motion checks can be settled without examining adjacent contents.
		if (before[1] != WEAKREF(P.loc) || before[2] != P.fluid_open())
			return TRUE
		var/list/after = fluid_pipe_observe(P)
		if (!fluid_observed_list_matches(before[3], after[3]) || !fluid_observed_list_matches(before[4], after[4]))
			return TRUE
	if (fluid_audit_index > fluid_pipes.len)
		fluid_audit_index = 0
	return FALSE

/// Builds fluid networks from connected pipe runs using the observations.
/proc/fluid_build_runs(list/starts, list/observations)
	var/list/networks = list()
	var/list/seen = list()
	for (var/obj/structure/fluid_pipe/start in starts)
		var/list/start_state = observations[start]
		if (seen[start] || !isturf(start_state[1]) || !start_state[2])
			continue
		var/datum/fluid_network/N = new
		var/list/queue = list(start)
		seen[start] = TRUE
		while (queue.len && N.pipes.len < FLUID_NETWORK_LIMIT)
			var/obj/structure/fluid_pipe/P = queue[queue.len]
			queue.len--
			N.pipes += P
			P.network = N
			var/list/state = observations[P]
			if (!state)
				state = fluid_pipe_observe(P)
			for (var/obj/structure/fluid_pipe/next in state[3])
				if (!seen[next])
					seen[next] = TRUE
					queue += next
			for (var/obj/O in state[4])
				N.members |= O
		networks += N
	return networks

/// Returns the observations of every pipe in pipes, keyed by pipe.
/proc/fluid_capture_runs(list/pipes)
	var/list/observations = list()
	for (var/obj/structure/fluid_pipe/P in pipes)
		observations[P] = fluid_pipe_observe(P)
	return observations

/// Rebuilds the networks of the given pipes from their observations.
/proc/fluid_apply_runs(list/pipes, list/observations)
	for (var/obj/structure/fluid_pipe/P in pipes)
		P.network = null
	var/list/networks = fluid_build_runs(pipes, observations)
	for (var/obj/structure/fluid_pipe/P in pipes)
		var/list/state = observations[P]
		// Audit data must not keep retired machinery or replaced turfs alive.
		P.fluid_observation = list(WEAKREF(state[1]), state[2], fluid_weak_observations(state[3]), fluid_weak_observations(state[4]))
		P.update_icon()
	return networks

/// Rebuilds only the runs around valve V. Returns FALSE when it cannot.
/proc/fluid_rebuild_valve_runs(obj/structure/fluid_pipe/valve/V)
	if (QDELETED(V) || !isturf(V.loc) || fluid_barrel_fittings_pending || fluid_barrel_fitting_restore_blocked())
		return FALSE
	var/list/old_runs = list()
	if (V.network)
		old_runs += V.network
	var/list/touching = fluid_pipe_neighbours(V, TRUE)
	// Co-located pipes do not connect, but a barrel fitting can select either.
	for (var/obj/structure/fluid_pipe/P in storey_contents(V.loc, V))
		if (P != V && !QDELETED(P) && P.fluid_open())
			touching |= P
	for (var/obj/structure/fluid_pipe/P in touching)
		if (!P.network)
			return FALSE // suspect a raw edit or a component over the walk limit
		old_runs |= P.network
	var/list/affected = list()
	affected[V] = TRUE
	for (var/datum/fluid_network/N in old_runs)
		for (var/obj/structure/fluid_pipe/P in N.pipes)
			affected[P] = TRUE
			if (affected.len > FLUID_NETWORK_LIMIT)
				return FALSE // keep the original capped traversal for large components
	var/list/pipes = list()
	// Use registry order just as a full rebuild does, for traversal and flow order.
	for (var/obj/structure/fluid_pipe/P in fluid_pipes)
		if (affected[P])
			if (QDELETED(P))
				return FALSE
			pipes += P
	if (pipes.len != affected.len)
		return FALSE
	var/list/observations = fluid_capture_runs(pipes)
	for (var/obj/structure/fluid_pipe/P in pipes)
		var/list/state = observations[P]
		for (var/obj/structure/fluid_pipe/next in state[3])
			if (!observations[next])
				return FALSE // an unexpected connection needs full reconciliation
	fluid_apply_runs(pipes, observations)
	var/list/ordered = list()
	var/list/seen_runs = list()
	for (var/obj/structure/fluid_pipe/P in fluid_pipes)
		var/datum/fluid_network/N = P.network
		if (N && !seen_runs[N])
			seen_runs[N] = TRUE
			ordered += N
	fluid_networks = ordered
	return TRUE

/// Rebuilds the fluid networks, using the faster valve only rebuild when just one valve changed.
/proc/fluid_rebuild_networks()
	var/obj/structure/fluid_pipe/valve/V = fluid_dirty_valve
	fluid_dirty_valve = null
	fluid_networks_dirty = FALSE
	if (V && fluid_rebuild_valve_runs(V))
		return
	fluid_audit_index = 0
	fluid_steps_since_audit = 0
	for (var/obj/structure/fluid_pipe/P in fluid_pipes.Copy())
		if (QDELETED(P))
			fluid_pipes -= P
	fluid_networks = fluid_apply_runs(fluid_pipes, fluid_capture_runs(fluid_pipes))

/// Returns the fluid network that includes O, or null.
/proc/fluid_network_of(obj/O)
	for (var/datum/fluid_network/N in fluid_networks)
		if (O in N.members)
			return N
	return null

// One network step: pumps draw power, then each awake network moves reagents.
/// Runs one fluid step across all fluid networks, rebuilding them first if needed.
/proc/factory_fluids_step()
	fluid_step_serial++
	// A rebuild during import can clear its ordinary dirty flag. Reconcile
	// deferred barrel migrations on the first step that sees a complete map.
	if (fluid_barrel_fittings_pending && !fluid_barrel_fitting_restore_blocked())
		fluid_barrel_fittings_pending = FALSE
		fluid_mark_dirty()
	if (fluid_networks_dirty || fluid_audit_changed())
		fluid_rebuild_networks()
	for (var/obj/structure/fluid_pump/P in fluid_pumps.Copy())
		if (QDELETED(P))
			fluid_pumps -= P
			continue
		P.pump_step()
	for (var/obj/structure/fluid_vessel/V in fluid_vessels.Copy())
		if (QDELETED(V))
			fluid_vessels -= V
			continue
		V.vessel_step()
	factory_presses_step()
	gas_works_step()
	gas_compressors_step()
	sea_desalinators_step()
	for (var/datum/fluid_network/N in fluid_networks)
		if (N.idle_steps && N.idle_steps % FLUID_IDLE_RECHECK)
			N.idle_steps++
			continue
		if (N.network_step() > 0)
			N.idle_steps = 0
		else
			N.idle_steps++
	factory_meters_update()

/// Counts a tick and runs a fluid step once enough ticks have passed.
/proc/factory_fluids_tick()
	if (++fluid_tick < FLUID_STEP_INTERVAL)
		return
	fluid_tick = 0
	factory_fluids_step()

//////////////////////////////////////////////////////////////////////////////
// Pipes connect to every adjacent pipe and machine. A closed valve joins
// nothing, splitting the network in two.

/obj/structure/fluid_pipe
	name = "fluid pipe"
	desc = "A steel pipe. It joins with pipes and machines on every side. Liquids and gases only flow through a network while a powered pump is connected to it."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "intact"
	anchored = TRUE
	density = FALSE
	layer = 2.8
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tilepos = "over"
	var/tmp/datum/fluid_network/network = null
	var/tmp/list/fluid_observation

/obj/structure/fluid_pipe/verb/hiding()
	set category = null
	set name = "Under/Over tiles"
	set src in range(1)

	if (!istype(usr, /mob/living/human))
		return
	if (tilepos == "over")
		tilepos = "under"
		layer = 1.95
		return
	else if (tilepos == "under")
		tilepos = "over"
		layer = initial(layer)
		return

/obj/structure/fluid_pipe/New()
	..()
	fluid_pipes |= src
	fluid_mark_dirty()

/obj/structure/fluid_pipe/Destroy()
	fluid_pipes -= src
	network = null
	fluid_observation = null
	fluid_mark_dirty()
	for (var/obj/structure/fluid_pipe/P in orange(1, src))
		P.update_icon()
	fluid_refresh_inlets_around(get_turf(src))
	return ..()

/obj/structure/fluid_pipe/Move()
	var/turf/previous = get_turf(src)
	. = ..()
	fluid_mark_dirty()
	if (. && get_turf(src) != previous)
		fluid_refresh_inlets_around(previous)

// Networks are rebuilt after load; a saved reference would pin a stale datum.
/obj/structure/fluid_pipe/persistence_runtime_var(key)
	if (key == "network" || key == "fluid_observation")
		return TRUE
	return ..()

/obj/structure/fluid_pipe/after_load()
	. = ..()
	layer = (tilepos == "under") ? 1.95 : initial(layer)
	fluid_pipes |= src
	fluid_mark_dirty()

// An unfastened pipe joins nothing until it is wrenched down again.
/// Returns TRUE when the pipe is anchored and so connects to neighbours.
/obj/structure/fluid_pipe/proc/fluid_open()
	return anchored

// Fastening or unfastening a pipe or fluid machine changes what networks
// reach, so any wrenched structure asks for a rebuild while pipes exist.
/obj/structure/anchor_changed()
	..()
	if (fluid_pipes.len)
		fluid_mark_dirty()

/// Returns the list of turfs next to the pipe in the four cardinal directions.
/obj/structure/fluid_pipe/proc/fluid_adjacent_turfs()
	var/list/turfs = list()
	for (var/d in cardinal)
		var/turf/T = get_step(src, d)
		if (T)
			turfs += T
	return turfs

// The directions this pipe visibly joins: open pipes and machines.
/// Returns the directions in which this pipe joins neighbouring pipes or fittings.
/obj/structure/fluid_pipe/proc/joined_dirs()
	var/list/dirs = list()
	if (!fluid_open())
		return dirs
	var/storey = storey_of(src)
	for (var/d in cardinal)
		var/turf/T = get_step(src, d)
		if (!T)
			continue
		for (var/obj/O in T) // any storey: the storey is checked below
			if (storey_of(O) != storey)
				continue
			if (istype(O, /obj/structure/fluid_pipe))
				var/obj/structure/fluid_pipe/P = O
				if (P.fluid_open())
					dirs |= d
					break
			else if (O.fluid_pipe_joinable(src) && fluid_has_role(O))
				dirs |= d
				break
	return dirs

/// Hook: redraws a fixture's pipe inlets after the pipes beside it change. Does nothing by default.
/obj/structure/proc/fluid_inlet_refresh()
	return

/// Refreshes the pipe inlets of the fixtures on the four tiles around T.
/proc/fluid_refresh_inlets_around(turf/T)
	if (!T)
		return
	for (var/d in cardinal)
		for (var/obj/structure/S in get_step(T, d)) // any storey: each fixture's refresh checks its own storey
			S.fluid_inlet_refresh()

/obj/structure/fluid_pipe/update_icon()
	overlays.Cut()
	fluid_refresh_inlets_around(get_turf(src))
	var/list/dirs = joined_dirs()
	var/mask = 0
	for (var/d in dirs)
		mask |= d
	switch (dirs.len)
		if (0)
			icon_state = "intact"
			set_dir(NORTH)
		if (1)
			icon_state = "intact"
			set_dir((mask & (NORTH|SOUTH)) ? NORTH : EAST)
		if (2)
			icon_state = "intact"
			if (mask == (NORTH|SOUTH))
				set_dir(NORTH)
			else if (mask == (EAST|WEST))
				set_dir(EAST)
			else
				set_dir(mask)
		if (3)
			icon_state = "manifold"
			set_dir((NORTH|SOUTH|EAST|WEST) & ~mask)
		else
			icon_state = "manifold"
			set_dir(SOUTH)
			overlays += image(icon = icon, icon_state = "intact", dir = NORTH)

/obj/structure/fluid_pipe/examine(mob/user, distance)
	..(user, distance)
	if (network)
		to_chat(user, SPAN_NOTICE("Its network has [network.pipes.len] pipe\s and [network.members.len] connected machine\s[network.pumped_rate() ? ", and is pumping" : ", with no running pump"]."))

/obj/structure/fluid_pipe/valve
	name = "pipe valve"
	desc = "A steel pipe with a hand valve. Closed, it joins nothing and splits the network in two. Click it to open or close it."
	color = "#c08080"
	var/open = TRUE

/obj/structure/fluid_pipe/valve/New()
	..()
	color = open ? "#80c080" : "#c08080"

/obj/structure/fluid_pipe/valve/fluid_open()
	return open && anchored

/obj/structure/fluid_pipe/valve/after_load()
	. = ..()
	color = open ? "#80c080" : "#c08080"

/obj/structure/fluid_pipe/valve/attack_hand(mob/user)
	open = !open
	color = open ? "#80c080" : "#c08080"
	fluid_mark_valve_dirty(src)
	to_chat(user, SPAN_NOTICE("You [open ? "open" : "close"] \the [src]."))

/obj/structure/fluid_pipe/valve/update_icon()
	..()
	if (!open)
		icon_state = "intact"

//////////////////////////////////////////////////////////////////////////////
// Pump: a network moves liquids and gases only while a powered pump is next to one of
// its pipes. Each running pump adds FLUID_PUMP_RATE units a step.

/obj/structure/fluid_pump
	name = "fluid pump"
	desc = "An electric pump. Set next to a pipe and cabled, it moves liquids and gases through that pipe network while switched on."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "compressor"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 3
	var/on = FALSE

/obj/structure/fluid_pump/New()
	..()
	fluid_pumps |= src
	fluid_mark_dirty()

/obj/structure/fluid_pump/Destroy()
	fluid_pumps -= src
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	fluid_mark_dirty()
	return ..()

/obj/structure/fluid_pump/persistence_runtime_var(key)
	if (key == "powered")
		return TRUE
	return ..()

/obj/structure/fluid_pump/after_load()
	. = ..()
	powered = FALSE
	fluid_pumps |= src
	fluid_mark_dirty()

/obj/structure/fluid_pump/attack_hand(mob/user)
	on = !on
	if (!on)
		pump_stop()
	to_chat(user, SPAN_NOTICE("You switch \the [src] [on ? "on" : "off"]."))

/obj/structure/fluid_pump/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/obj/structure/fluid_pump/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It is [on ? "on" : "off"][on && !powered ? ", without power" : ""]."))

/// Releases the pump's power draw and marks it unpowered.
/obj/structure/fluid_pump/proc/pump_stop()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	powered = FALSE

/// Runs one pump update, drawing power and waking an idle network when power returns.
/obj/structure/fluid_pump/proc/pump_step()
	if (!on || !anchored || !isturf(loc))
		if (powered)
			pump_stop()
		return
	var/was = powered
	powered = draw_cable_power() ? TRUE : FALSE
	if (powered && !was)
		// A network that went idle for lack of power wakes now.
		var/datum/fluid_network/N = fluid_network_of(src)
		if (N)
			N.idle_steps = 0

//////////////////////////////////////////////////////////////////////////////
// Holding tank: an inert buffer. With a filter set it holds one reagent only.

/obj/structure/fluid_tank
	name = "holding tank"
	desc = "A fixed steel tank for a pipe network. It fills from sources and feeds machines that want what it holds. Hold a container and use Set Tank Filter to keep it to one reagent. Its contents are held inert."
	icon = 'icons/obj/barrel.dmi'
	icon_state = "air"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	flags = OPENCONTAINER | NOREACT
	var/filter_reagent = null

/obj/structure/fluid_tank/New()
	..()
	create_reagents(FLUID_TANK_VOLUME)
	fluid_mark_dirty()

/obj/structure/fluid_tank/Destroy()
	fluid_mark_dirty()
	return ..()

/obj/structure/fluid_tank/fluid_supply_tier()
	return anchored ? FLUID_TIER_BUFFER : 0

/obj/structure/fluid_tank/fluid_demand_tier()
	return anchored ? FLUID_TIER_BUFFER : 0

/obj/structure/fluid_tank/fluid_supply_holder()
	return reagents

/obj/structure/fluid_tank/fluid_demand(id)
	if (filter_reagent && id != filter_reagent)
		return 0
	return reagents.get_free_space()

/obj/structure/fluid_tank/fluid_receive(id, amount, data)
	if (fluid_demand(id) <= 0)
		return 0
	return fluid_add_to(reagents, id, amount, data)

/obj/structure/fluid_tank/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It holds [round(reagents.total_volume)] of [reagents.maximum_volume] units[reagents.total_volume ? ", mostly [reagents.get_master_reagent_name()]" : ""]."))
	if (filter_reagent)
		var/datum/reagent/R = chemical_reagents_list[filter_reagent]
		to_chat(user, SPAN_NOTICE("It only takes [R ? R.name : filter_reagent]."))

/obj/structure/fluid_tank/verb/set_tank_filter()
	set name = "Set Tank Filter"
	set category = null
	set src in oview(1)
	if (loft_reach_refused(usr, src))
		return
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated())
		return
	var/obj/item/held = L.get_active_hand()
	if (!held || !held.reagents || !held.reagents.total_volume)
		filter_reagent = null
		to_chat(L, SPAN_NOTICE("\The [src] now takes anything. Hold a filled container to keep it to one reagent."))
		return
	filter_reagent = held.reagents.get_master_reagent_id()
	var/datum/reagent/R = chemical_reagents_list[filter_reagent]
	to_chat(L, SPAN_NOTICE("\The [src] now only takes [R ? R.name : filter_reagent]."))

//////////////////////////////////////////////////////////////////////////////
// Water intake: set beside open water, it draws water for its network as a
// person filling a container there would get it, sickness, salt and all.

/obj/structure/fluid_intake
	name = "water intake"
	desc = "A screened pipe inlet. Set beside open water, it supplies that water to its pipe network."
	icon = 'icons/obj/machines/pipes.dmi'
	icon_state = "inlet"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/drawn_step = -1

/obj/structure/fluid_intake/New()
	..()
	create_reagents(FLUID_INTAKE_RATE)
	flags |= NOREACT
	fluid_mark_dirty()

/obj/structure/fluid_intake/Destroy()
	fluid_mark_dirty()
	return ..()

/// Returns an adjacent non-ice water turf the intake can draw from, or null.
/obj/structure/fluid_intake/proc/water_turf()
	for (var/d in cardinal)
		var/turf/floor/beach/water/W = get_step(src, d)
		if (istype(W) && !istype(W, /turf/floor/beach/water/ice))
			return W
	return null

// Draw this step's water: the same mix a person gets filling a container.
/// Draws water from the adjacent water turf into the intake, carrying germs and salt with it.
/obj/structure/fluid_intake/proc/draw_water()
	var/turf/floor/beach/water/W = water_turf()
	// A low river gives less each step (river_yield_share, river_flood.dm).
	var/amount = W ? min(reagents.get_free_space(), FLUID_INTAKE_RATE * river_yield_share(W)) : 0
	if (!W || amount <= 0)
		return
	var/other = 0
	var/germs = W.water_germ_level()
	if (germs > 0)
		reagents.add_reagent("cholera", amount * germs * 0.05)
		other += amount * germs * 0.05
		note_food_toxin("unboiled [W.name] water drawn by [name] at ([x],[y],[z])")
	if (W.salty)
		reagents.add_reagent("sodiumchloride", amount * 0.04)
		other += amount * 0.04
	reagents.add_reagent(W.radiation > 0 ? "irradiated_water" : "water", max(0, amount - other))

/obj/structure/fluid_intake/fluid_supply_tier()
	return anchored ? FLUID_TIER_SOURCE : 0

// Draw once per network step, so an intake never supplies more than its rate.
/obj/structure/fluid_intake/fluid_supply_holder()
	if (drawn_step != fluid_step_serial)
		drawn_step = fluid_step_serial
		draw_water()
	return reagents

/obj/structure/fluid_intake/persistence_runtime_var(key)
	if (key == "drawn_step")
		return TRUE
	return ..()

/obj/structure/fluid_intake/examine(mob/user, distance)
	..(user, distance)
	var/turf/W = water_turf()
	to_chat(user, W ? SPAN_NOTICE("It sits beside open water.") : SPAN_WARNING("There is no open water beside it."))
	var/low = river_yield_text(W) // river_flood.dm
	if (low)
		to_chat(user, SPAN_WARNING(low))

//////////////////////////////////////////////////////////////////////////////
// Phase 0 machines on pipes.

// Oil well: its barrel is the wellhead tank, and pipes draw petroleum from it.
/obj/structure/oilwell/fluid_supply_tier()
	return FLUID_TIER_SOURCE

/obj/structure/oilwell/fluid_supply_holder()
	load_barrel(FALSE)
	if (!work_barrel || work_barrel.loc != src)
		return null
	return work_barrel.reagents

/obj/structure/oilwell/fluid_supplies(id)
	return id == "petroleum"

// Dug and built wells: pipes beside a well draw from its water volume,
// carrying the same fouling or brine as filling a container by hand.
/obj/structure/sink/well/var/tmp/fluid_drawn_step = -1

/obj/structure/sink/well/fluid_supply_tier()
	return FLUID_TIER_SOURCE

/obj/structure/sink/well/fluid_supply_holder()
	if (heat_dried() || volume <= 0)
		return reagents
	if (fluid_drawn_step != fluid_step_serial)
		fluid_drawn_step = fluid_step_serial
		if (!reagents)
			create_reagents(FLUID_INTAKE_RATE)
			flags |= NOREACT
		var/amount = min(reagents.get_free_space(), FLUID_INTAKE_RATE, volume)
		if (amount > 0)
			if (!on_mains() && has_nearby_fecal_waste())
				dirty = TRUE
			flood_foul()
			var/other = 0
			if (dirty)
				var/cholera = amount * 0.05
				reagents.add_reagent("cholera", cholera)
				other += cholera
				note_food_toxin("unboiled water from a dirty [name] at ([x],[y],[z])")
			var/brine_salt = brine_fill(src, max(0, amount - other))
			other += brine_salt
			reagents.add_reagent("water", max(0, amount - other))
			volume = max(0, volume - amount)
			sink_wake()
			update_icon()
	return reagents

// Refineries take feedstock from pipes and offer their output barrel's contents.
/obj/structure/refinery/fluid_supply_tier()
	return FLUID_TIER_SOURCE

/obj/structure/refinery/fluid_demand_tier()
	return FLUID_TIER_SINK

/obj/structure/refinery/fluid_supply_holder()
	var/obj/item/weapon/reagent_containers/glass/barrel/B = factory_output_barrel()
	return B ? B.reagents : null

/obj/structure/refinery/fluid_demand(id)
	return (id in factory_feed_ids()) ? factory_feed_room() : 0

/obj/structure/refinery/fluid_receive(id, amount, data)
	if (fluid_demand(id) <= 0)
		return 0
	var/datum/reagents/feed = new /datum/reagents(amount)
	feed.add_reagent(id, amount, data)
	var/taken = factory_drain_feed(feed)
	qdel(feed)
	factory_try_start()
	return taken

// Engines fill their connected fuel tank with fuels they burn.
/obj/structure/engine/internal/fluid_demand_tier()
	return FLUID_TIER_SINK

/obj/structure/engine/internal/fluid_demand(id)
	if (!anchored || broken || !fueltank || !fueltank.reagents || !(id in fuels))
		return 0
	return fueltank.reagents.get_free_space()

/obj/structure/engine/internal/fluid_receive(id, amount, data)
	if (fluid_demand(id) <= 0)
		return 0
	return fluid_add_to(fueltank.reagents, id, amount, data)

// Barrel stations: draining stations supply their tank; filling stations take.
/obj/structure/reagent_dispensers/largebarrel/factory_station/fluid_supply_tier()
	return station_fill ? 0 : FLUID_TIER_SOURCE

/obj/structure/reagent_dispensers/largebarrel/factory_station/fluid_demand_tier()
	return station_fill ? FLUID_TIER_SINK : 0

/obj/structure/reagent_dispensers/largebarrel/factory_station/fluid_supply_holder()
	return anchored && !locked ? reagents : null

/obj/structure/reagent_dispensers/largebarrel/factory_station/fluid_demand(id)
	if (!anchored || locked || !station_fill)
		return 0
	return reagents.get_free_space()

/obj/structure/reagent_dispensers/largebarrel/factory_station/fluid_receive(id, amount, data)
	if (fluid_demand(id) <= 0)
		return 0
	return fluid_add_to(reagents, id, amount, data)

#undef FLUID_TANK_VOLUME
#undef FLUID_INTAKE_RATE
#undef FLUID_NETWORK_LIMIT
#undef FLUID_AUDIT_STEPS
#undef FLUID_AUDIT_BUDGET
