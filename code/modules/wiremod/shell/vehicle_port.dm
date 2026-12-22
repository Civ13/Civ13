// The vehicle port: a circuit shell that joins an integrated circuit to a
// modular vehicle (vehicle circuits, step 3). Set on one of the vehicle's
// tiles, it reads the vehicle (speed, heading, engine, fuel, battery, riders,
// distance to a target) and works its levers (code/modules/1713/machinery/
// modular_vehicles/vehicle_part_groups.dm) the same way a lever board, cam
// board or relay panel does. It never drives or steers.

/obj/item/circuit_shell/vehicle_port
	name = "vehicle port"
	desc = "A steel box with a bundle of leads, for an integrated circuit. Set it on the floor of a vehicle: the circuit can read the vehicle's speed, heading, engine, fuel, battery and riders, and work the levers set up on its lever board. Insert an integrated circuit to use it, Alt-click to edit the circuit, or use a screwdriver to remove it."
	icon = 'icons/obj/science/circuits.dmi'
	icon_state = "setup_stationary"
	w_class = ITEM_SIZE_SMALL
	// The circuit it holds is live graph state and is not written to saves.
	should_save = FALSE
	var/next_work = 0
	var/work_gap = 10 // deciseconds between lever throws
	var/obj/item/circuit_component/vehicle_port/port_component // owned

/obj/item/circuit_shell/vehicle_port/New()
	. = ..()
	port_component = new /obj/item/circuit_component/vehicle_port(src)
	port_component.shell = src

/obj/item/circuit_shell/vehicle_port/Destroy()
	QDEL_NULL(port_component)
	return ..()

/obj/item/circuit_shell/vehicle_port/examine(mob/user)
	. = ..()
	if (!isturf(loc) || !vehicle_port_reading(loc, null))
		to_chat(user, "Set it on the floor of a vehicle to join it to that vehicle.")

/obj/item/circuit_shell/vehicle_port/circuit_installed(obj/item/integrated_circuit/installed, mob/user)
	if (port_component?.parent == installed)
		return TRUE
	if (port_component?.parent)
		port_component.parent.remove_component(port_component, src)
	for (var/obj/item/circuit_component/vehicle_port/existing in installed.attached_components)
		if (existing != port_component)
			to_chat(user, "<span class='warning'>[installed] already has a vehicle port.</span>")
			return FALSE
	return installed.add_component(port_component, user)

/obj/item/circuit_shell/vehicle_port/circuit_uninstalled(obj/item/integrated_circuit/removed, mob/user)
	if (port_component?.parent == removed)
		removed.remove_component(port_component, src)

/// Works lever name with action (on, off or work), at most once a second. Returns the number of parts that moved, or null when refused.
/obj/item/circuit_shell/vehicle_port/proc/port_work(name, action)
	if (!isturf(loc) || !name || world.time < next_work)
		return null
	next_work = world.time + work_gap
	return vehicle_port_work(loc, "[name]", action)

/obj/item/circuit_component/vehicle_port
	display_name = "Vehicle Port"
	desc = "The vehicle the port lies on. A signal on Read fills the outputs: Speed is the gear it is in, Moving and Engine On are true or false, Heading is a compass direction, Fuel and Battery are percentages, Riders counts the living people aboard and Distance is how many tiles away Target is, or empty when it is on another level or gone. Read Done then sends a signal. A signal on Work acts on the lever named in Lever, at most once a second: Action on opens or switches on its parts, off shuts them, and throw works it like a hand. Worked says how many parts moved. Off a vehicle the outputs are empty and nothing is worked."
	removable = FALSE

	var/datum/port/input/read_input
	var/datum/port/input/target_input
	var/datum/port/input/lever_input
	var/datum/port/input/action_input
	var/datum/port/input/work_input
	var/datum/port/output/speed_output
	var/datum/port/output/moving_output
	var/datum/port/output/engine_output
	var/datum/port/output/heading_output
	var/datum/port/output/fuel_output
	var/datum/port/output/battery_output
	var/datum/port/output/riders_output
	var/datum/port/output/distance_output
	var/datum/port/output/read_done
	var/datum/port/output/worked_output
	var/obj/item/circuit_shell/vehicle_port/shell // holder

/obj/item/circuit_component/vehicle_port/populate_ports()
	read_input = add_input_port("Read", PORT_TYPE_SIGNAL, trigger = PROC_REF(read_vehicle))
	target_input = add_input_port("Target", PORT_TYPE_ENTITY, trigger = null)
	lever_input = add_input_port("Lever", PORT_TYPE_STRING, trigger = null)
	action_input = add_input_port("Action", PORT_TYPE_OPTION, trigger = null, options = list("throw", "on", "off"))
	work_input = add_input_port("Work", PORT_TYPE_SIGNAL, trigger = PROC_REF(work_lever))
	speed_output = add_output_port("Speed", PORT_TYPE_NUMBER)
	moving_output = add_output_port("Moving", PORT_TYPE_BOOLEAN)
	engine_output = add_output_port("Engine On", PORT_TYPE_BOOLEAN)
	heading_output = add_output_port("Heading", PORT_TYPE_STRING)
	fuel_output = add_output_port("Fuel", PORT_TYPE_NUMBER)
	battery_output = add_output_port("Battery", PORT_TYPE_NUMBER)
	riders_output = add_output_port("Riders", PORT_TYPE_NUMBER)
	distance_output = add_output_port("Distance", PORT_TYPE_NUMBER)
	read_done = add_output_port("Read Done", PORT_TYPE_SIGNAL)
	worked_output = add_output_port("Worked", PORT_TYPE_NUMBER)

/obj/item/circuit_component/vehicle_port/Destroy()
	shell = null
	return ..()

/// Fills the outputs from the vehicle the shell lies on, then signals Read Done.
/obj/item/circuit_component/vehicle_port/proc/read_vehicle(datum/port/input/input)
	var/list/reading = (shell && isturf(shell.loc)) ? vehicle_port_reading(shell.loc, wiremod_entity(target_input.value)) : null
	speed_output.set_output(reading ? reading["speed"] : null)
	moving_output.set_output(reading ? reading["moving"] : null)
	engine_output.set_output(reading ? reading["engine"] : null)
	heading_output.set_output(reading ? wiremod_compass_name(reading["heading"]) : null)
	fuel_output.set_output(reading ? reading["fuel"] : null)
	battery_output.set_output(reading ? reading["battery"] : null)
	riders_output.set_output(reading ? reading["riders"] : null)
	distance_output.set_output(reading ? reading["distance"] : null)
	read_done.set_output(COMPONENT_SIGNAL)

/// Acts on the lever named in Lever as Action says.
/obj/item/circuit_component/vehicle_port/proc/work_lever(datum/port/input/input)
	if (!shell || QDELETED(shell))
		return
	var/action = "work"
	switch (action_input.value)
		if ("on")
			action = "on"
		if ("off")
			action = "off"
	var/moved = shell.port_work(lever_input.value, action)
	if (!isnull(moved))
		worked_output.set_output(moved)
