// Electrochemical devices are cable-only sources, never mechanical engines.
/obj/structure/battery
	name = "Baghdad-style jar cell"
	desc = "A clay jar holding an iron rod in grape juice. It gives a weak current. Replace the iron and the juice when it runs flat; it cannot be recharged."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "clayvase"
	anchored = FALSE
	not_disassemblable = TRUE
	not_movable = FALSE
	var/stored_energy = 0 // abstract power-unit seconds (PU s)
	var/energy_capacity = 600
	var/discharge_rate = 1 // PU; one interval is one second (10 deciseconds)
	var/charge_rate = 0
	var/rechargeable = FALSE
	var/assembled = FALSE
	var/commissioned = FALSE
	var/electrodes_ready = FALSE
	var/electrode_cost = 1
	var/electrolyte_cost = 10
	var/tmp/mode = "off"
	var/tmp/starts_live = FALSE // set on a map: it discharges as soon as the map's cables reach it
	var/tmp/output_power = 0
	var/tmp/output_until = 0
	var/tmp/last_tick = -1
	var/tmp/retired = FALSE
	var/tmp/lent_power = 0 // this second's output lent to a converter
	var/tmp/lent_epoch = -1

/obj/structure/battery/pile
	name = "iron-copper voltaic-style pile"
	desc = "A stack of iron and copper discs with grape juice between them. It wears down its iron and juice and cannot be recharged."
	assembled = TRUE
	energy_capacity = 3000
	discharge_rate = 5
	electrode_cost = 5
	electrolyte_cost = 50

/obj/structure/battery/lead_acid
	name = "lead-acid accumulator"
	desc = "A rechargeable nineteenth-century storage battery. Commission it with sulfuric acid, then select charge or discharge. It is built empty."
	assembled = TRUE
	rechargeable = TRUE
	energy_capacity = 12000
	discharge_rate = 10
	charge_rate = 10
	electrolyte_cost = 20

// Digital Age (2026): a sealed lithium-ion bank ships commissioned, so it
// needs no electrolyte, and it stores four times a lead-acid accumulator.
/obj/structure/battery/lithium_ion
	name = "lithium-ion battery bank"
	desc = "A sealed, rechargeable lithium-ion storage bank. It arrives commissioned and empty; cable it, then select charge or discharge."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "smes2"
	assembled = TRUE
	commissioned = TRUE
	rechargeable = TRUE
	energy_capacity = 48000
	discharge_rate = 40
	charge_rate = 40
	power_current = POWER_FOLLOW // its own inverter and charger suit either kind

var/global/list/battery_banks = null // every battery in the world, null while there is none
var/global/battery_banks_epoch = null

/obj/structure/battery/New()
	..()
	LAZYADD(battery_banks, src)
	spawn(10)
		battery_loop()

/// Runs the battery's once per second loop until it is retired.
/obj/structure/battery/proc/battery_loop()
	while (!retired)
		if (!world_stands_still()) // persistence/map_record.dm
			settle_batteries()
			settle_tick() // one placed since the others settled this second
		sleep(10)

// The first battery to wake each second settles them all, so a bank of them
// has its grid walked once and not once for each.
/// Settles every battery for the current second, once per second.
/proc/settle_batteries()
	var/epoch = round(world.time / 10)
	if (battery_banks_epoch == epoch)
		return
	battery_banks_epoch = epoch
	grid_settle_begin()
	for (var/obj/structure/battery/B in battery_banks)
		B.settle_tick()
	grid_settle_end()

/obj/structure/battery/Destroy()
	retired = TRUE
	LAZYREMOVE(battery_banks, src)
	mode = "off"
	output_power = 0
	if (powersource)
		var/obj/structure/cable/CB = powersource
		CB.connections -= src
		SET_LAZY(powersource, null)
		CB.rebuild_supply()
	return ..()


/// Switches the battery off and detaches it from its cable.
/obj/structure/battery/proc/disconnect_battery()
	mode = "off"
	output_power = 0
	if (powersource)
		var/obj/structure/cable/CB = powersource
		CB.connections -= src
		SET_LAZY(powersource, null)
		CB.rebuild_supply()

/obj/structure/battery/Move()
	var/atom/previous = loc
	. = ..()
	if (. && loc != previous) disconnect_battery()

/obj/structure/battery/forceMove(atom/destination, var/special_event)
	var/atom/previous = loc
	. = ..()
	// A craft carries its wiring whole (craft/rigid_move.dm).
	if (. && loc != previous && !craft_carrying()) disconnect_battery()
// Only durable chemical state is saved. Output, mode and timers restart off,
// so loading cannot replay prepaid output. The cable link is not saved either,
// but the cable still lies on the battery's tile, so after_load rejoins it.
/obj/structure/battery/get_saved_vars()
	. = list("name", "dir", "anchored", "stored_energy", "assembled", "commissioned", "electrodes_ready")
	if (storey_fitting) // multiz/storey_fittings.dm
		. += "storey_fitting"

/obj/structure/battery/after_load()
	..()
	mode = "off"
	starts_live = FALSE
	output_power = 0
	output_until = 0
	SET_LAZY(powersource, restored_port_cable(src))
	if (powersource)
		powersource.rebuild_supply()

/obj/structure/battery/examine(mob/user)
	..()
	to_chat(user, "Energy: [energy_text(stored_energy)] of [energy_text(energy_capacity)]. Output limit: [power_text(discharge_rate)]. Mode: [mode].")
	source_current_examine(user)
	if (!assembled)
		to_chat(user, "Fit a fired clay vase first.")
	else if (!commissioned && rechargeable)
		to_chat(user, "Add [electrolyte_cost] units of sulfuric acid to commission this empty accumulator.")
	else if (!rechargeable && !stored_energy)
		to_chat(user, "Fit [electrode_cost] iron sheets, then add [electrolyte_cost] units of grape juice.")

/obj/structure/battery/attack_hand(mob/user)
	if (!anchored || !connected() || !commissioned)
		to_chat(user, "Secure, commission and cable the battery first.")
		return
	if (mode == "off")
		mode = rechargeable ? "charge" : "discharge"
	else if (mode == "charge")
		mode = "discharge"
	else
		mode = "off"
	output_power = 0
	powersource.rebuild_supply()
	to_chat(user, "Battery mode: [mode].")

/obj/structure/battery/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (powersource)
			to_chat(user, "Cut the cable first.")
			return
		anchored = !anchored
		return
	if (!assembled && istype(W, /obj/item/weapon/reagent_containers/food/drinks/clay/clayvase))
		assembled = TRUE
		qdel(W)
		to_chat(user, "You fit the ceramic casing.")
		return
	if (assembled && !rechargeable && !stored_energy && !electrodes_ready && istype(W, /obj/item/stack/material/iron))
		var/obj/item/stack/material/iron/I = W
		if (I.amount < electrode_cost)
			to_chat(user, "You need [electrode_cost] iron sheets.")
			return
		I.use(electrode_cost)
		electrodes_ready = TRUE
		return
	if (assembled && mode == "off" && W.reagents)
		var/id = rechargeable ? "sacid" : "grapejuice"
		if ((rechargeable && !commissioned) || (!rechargeable && !stored_energy && electrodes_ready))
			if (W.reagents.get_reagent_amount(id) < electrolyte_cost)
				to_chat(user, "You need [electrolyte_cost] units of [id].")
				return
			W.reagents.remove_reagent(id, electrolyte_cost)
			commissioned = TRUE
			if (!rechargeable)
				stored_energy = energy_capacity
				electrodes_ready = FALSE
			return
	if (istype(W, /obj/item/stack/cable_coil))
		if (!anchored || powersource)
			to_chat(user, "Secure the battery and remove its existing cable first.")
			return
		var/obj/item/stack/cable_coil/CC = W
		var/obj/structure/cable/CB = CC.place_turf(get_turf(src), user, turn(get_dir(user, src), 180))
		if (!CB) return
		SET_LAZY(powersource, CB)
		CB.connections |= src
		// Match existing straight cable attachment semantics.
		for (var/obj/structure/cable/N in range(1, CB))
			if (N != CB && CB.same_wiring_domain(N) && N.cable_color == CB.cable_color && N.tiledir == CB.tiledir && ((CB.tiledir == "horizontal" && N.y == CB.y) || (CB.tiledir == "vertical" && N.x == CB.x)))
				CB.connections |= N
				N.connections |= CB
		CB.rebuild_supply()
		return
	..()

// BATTERY CONTRACTS: also compiled by the isolated fixture.
/// Returns TRUE when the battery is anchored and connected to its cable.
/obj/structure/battery/proc/connected()
	return anchored && isturf(loc) && powersource && isturf(powersource.loc) && get_dist(src, powersource) == 0 && (src in powersource.connections)

/// Returns the power the battery can currently supply, or 0 when not discharging.
/obj/structure/battery/proc/available_output()
	if (!connected() || mode != "discharge" || world.time >= output_until)
		return 0
	return max(0, output_power - (lent_epoch == round(world.time / 10) ? lent_power : 0))

/// Lends up to requested of this second's prepaid output to a converter. Returns the amount lent.
/obj/structure/battery/proc/lend_output(requested)
	var/epoch = round(world.time / 10)
	if (lent_epoch != epoch)
		lent_epoch = epoch
		lent_power = 0
	var/transfer = min(max(0, requested), available_output())
	lent_power += transfer
	return transfer

/// Settles the battery's stored energy for the current second, once per second.
/obj/structure/battery/proc/settle_tick()
	var/epoch = round(world.time / 10)
	if (last_tick == epoch || retired)
		return
	last_tick = epoch
	stored_energy = min(energy_capacity, max(0, stored_energy))
	output_power = 0
	if (!connected() || !commissioned)
		mode = "off"
		return
	if (starts_live)
		starts_live = FALSE
		mode = "discharge"
	if (mode == "discharge")
		// Prepay one second. Even idle output is consumed; disconnect/toggle
		// never refunds it. A partial final interval publishes reduced capacity.
		output_power = min(discharge_rate, stored_energy)
		stored_energy -= output_power
		output_until = world.time + 20 // a second's leeway, see /obj/structure/civ_generator/proc/settle_generation()
	else if (mode == "charge" && rechargeable && (supplied_current() == POWER_FOLLOW || !powersource.grid_current || powersource.grid_current == supplied_current()))
		stored_energy += powersource.reserve_battery_charge(min(charge_rate, energy_capacity - stored_energy))
	powersource.rebuild_supply()

// The cable a restored source or battery was attached to: one on its own tile
// that still lists it, or the only cable on that tile. The link itself is
// runtime state, and without this a restored battery or generator could not
// be re-cabled because its old cable already fills the tile.
/// Returns the single cable on the turf of O when it is anchored there, or null.
/proc/restored_port_cable(obj/O, allow_multiple = FALSE)
	if (!O || !O.anchored || !isturf(O.loc))
		return null
	var/obj/structure/cable/only = null
	var/count = 0
	var/obj/structure/vehicleparts/frame/mount = modular_wiring_frame(O.loc)
	for (var/obj/structure/cable/CB in O.loc)
		// A cable on another storey of the tile (multiz/storey_fittings.dm) is not beneath it.
		if (QDELETED(CB) || CB.wiring_frame != mount || storey_of(CB) != storey_of(O))
			continue
		if (O in CB.connections)
			return CB
		if (!only)
			only = CB
		count++
	if (!only || (!allow_multiple && count != 1))
		return null
	only.connections |= O
	return only

/// Returns the list of cables in this cable's network.
/obj/structure/cable/proc/battery_network()
	var/list/pending = list()
	if (!isturf(loc))
		return pending
	pending += src
	var/list/discovered = list()
	discovered[src] = TRUE
	var/index = 1
	while (index <= pending.len)
		var/obj/structure/cable/CB = pending[index++]
		if (CB.conducts())
			CB.enqueue_grid_neighbors(pending, discovered)
	return pending

// Only sources of the grid's current kind lend (power_current.dm). A converter
// (power_conversion.dm) may also borrow discharging storage: lend_storage.
/// Reserves up to requested power from spare generation on this network. Returns the amount reserved.
/obj/structure/cable/proc/reserve_battery_charge(requested, lend_storage = FALSE)
	if (requested <= 0) return 0
	// Many batteries and converters on one grid ask in one settling pass: it is searched once.
	var/key = component_id && grid_settling() ? "[component_id] [grid_current] [lend_storage]" : null
	var/list/network = key ? grid_settle_networks[key] : null
	if (!network)
		network = battery_charge_network(lend_storage)
		if (key)
			grid_settle_networks[key] = network
	var/list/engines = network["engines"]
	var/list/generators = network["generators"]
	var/list/storage = network["storage"]
	var/demand = network["demand"]
	var/wire_loss = network["wire_loss"]
	var/available = 0
	for (var/obj/structure/engine/E in engines)
		available += max(0, E.maxpower - E.battery_charge_power)
	for (var/obj/structure/civ_generator/G in generators)
		available += G.available_output()
	for (var/obj/structure/battery/SB in storage)
		available += SB.available_output()
	// Leave room for the connected load after wire losses, not just against
	// raw generation. A storage reservation must not make a running grid shed.
	var/transfer = min(requested, max(0, cable_delivered(available, wire_loss) - demand))
	if (transfer > 0 && cable_delivered(available - transfer, wire_loss) < demand)
		return 0 // guard fractional demand at the delivery rounding boundary
	var/remaining = transfer
	for (var/obj/structure/engine/E in engines)
		var/draw = min(remaining, max(0, E.maxpower - E.battery_charge_power))
		E.battery_charge_power += draw
		remaining -= draw
	for (var/obj/structure/civ_generator/G in generators)
		remaining -= G.reserve_charge(remaining)
	for (var/obj/structure/battery/SB in storage)
		remaining -= SB.lend_output(remaining)
	return transfer

/// Returns what can lend power on this network ("engines", "generators", "storage"), the "demand" of its loads and its "wire_loss".
/obj/structure/cable/proc/battery_charge_network(lend_storage = FALSE)
	var/epoch = round(world.time / 10)
	var/kind = grid_current
	var/list/engines = list()
	var/list/generators = list()
	var/list/storage = list()
	var/list/loads = list()
	var/demand = 0
	var/wire_loss = 0
	for (var/obj/structure/cable/CB in battery_network())
		if (!CB.conducts())
			continue
		if (cable_wire_materials[CB.cable_color])
			wire_loss += cable_wire_loss(CB.cable_color)
		for (var/obj/OB in CB.connections)
			if (istype(OB, /obj/structure/engine))
				if (!isturf(OB.loc) || CB.z != OB.z || storey_blocks(CB, OB) || get_dist(CB, OB) > 1 || !CB.wiring_reaches(OB)) continue
				var/obj/structure/engine/E = OB
				if ((E in engines) || !(CB in E.connections) || !E.on || E.broken) continue
				if (kind && E.supplied_current() != kind) continue
				// Only single-port electrical generators can charge storage.
				// Mechanical loads and separate cable ports have no shared budget.
				var/ports = 0
				var/electrical_only = TRUE
				for (var/obj/device in E.connections)
					if (istype(device, /obj/structure/cable))
						ports++
					else
						electrical_only = FALSE
				if (!electrical_only || ports != 1) continue
				engines += E
				if (E.battery_charge_epoch != epoch)
					E.battery_charge_epoch = epoch
					E.battery_charge_power = 0
			else if (istype(OB, /obj/structure/civ_generator))
				if (!isturf(OB.loc) || CB.z != OB.z || storey_blocks(CB, OB) || get_dist(CB, OB) > 1 || !CB.wiring_reaches(OB)) continue
				var/obj/structure/civ_generator/G = OB
				var/G_kind = G.supplied_current()
				if (!(G in generators) && G.powersource == CB && (!kind || G_kind == kind || G_kind == POWER_FOLLOW))
					generators += G
			else if (lend_storage && istype(OB, /obj/structure/battery))
				var/obj/structure/battery/SB = OB
				var/SB_kind = SB.supplied_current()
				if (!(SB in storage) && SB.powersource == CB && isturf(SB.loc) && get_dist(CB, SB) == 0 && (!kind || SB_kind == kind || SB_kind == POWER_FOLLOW))
					storage += SB
			else if (!istype(OB, /obj/structure/cable) && !istype(OB, /obj/structure/battery) && OB.powersource == CB && OB.powerneeded > 0 && OB.cable_reach(CB) && !(OB in loads))
				loads += OB
				// Conservative reservation includes idle consumers.
				demand += max(0, OB.powerneeded)
	return list("engines" = engines, "generators" = generators, "storage" = storage, "demand" = demand, "wire_loss" = wire_loss)
