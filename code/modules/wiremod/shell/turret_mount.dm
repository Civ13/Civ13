// The turret mount: a circuit shell that lets an integrated circuit lay and
// fire the gun on its tile, a gun rest or a turret (code/modules/1713/
// circuit_turret.dm). It holds fire on targets carrying an IFF badge, or
// aircraft with a transponder, set to one of the codes in Codes.

/obj/item/circuit_shell/turret_mount
	name = "turret mount"
	desc = "A steel box with servo leads and a challenge radio, for an integrated circuit. Set it on the tile of a gun rest or turret: the circuit can lay the gun on a target and fire it, and the radio holds fire on anyone whose IFF badge answers with a code wired into it. Insert an integrated circuit to use it, Alt-click to edit the circuit, or use a screwdriver to remove it."
	icon = 'icons/obj/science/circuits.dmi'
	icon_state = "setup_stationary"
	w_class = ITEM_SIZE_SMALL
	// The circuit it holds is live graph state and is not written to saves.
	should_save = FALSE
	var/setter = null // ckey of whoever set it down, for the shot log
	var/obj/item/circuit_component/turret_mount/mount_component // owned

/obj/item/circuit_shell/turret_mount/New()
	. = ..()
	mount_component = new /obj/item/circuit_component/turret_mount(src)
	mount_component.shell = src

/obj/item/circuit_shell/turret_mount/Destroy()
	QDEL_NULL(mount_component)
	return ..()

/obj/item/circuit_shell/turret_mount/dropped(mob/user)
	. = ..()
	if (user)
		setter = user.ckey

/obj/item/circuit_shell/turret_mount/circuit_installed(obj/item/integrated_circuit/installed, mob/user)
	if (mount_component?.parent == installed)
		return TRUE
	if (mount_component?.parent)
		mount_component.parent.remove_component(mount_component, src)
	for (var/obj/item/circuit_component/turret_mount/existing in installed.attached_components)
		if (existing != mount_component)
			to_chat(user, "<span class='warning'>[installed] already has a turret mount.</span>")
			return FALSE
	return installed.add_component(mount_component, user)

/obj/item/circuit_shell/turret_mount/circuit_uninstalled(obj/item/integrated_circuit/removed, mob/user)
	if (mount_component?.parent == removed)
		removed.remove_component(mount_component, src)

/obj/item/circuit_component/turret_mount
	display_name = "Turret Mount"
	desc = "The gun on the mount's tile. A signal on Fire lays the gun on Target and fires one shot, unless Target is out of sight, more than ten tiles off, or carries an IFF badge (or flies an aircraft whose transponder is) set to a number in Codes: then Held Fire sends a signal instead. Fired sends a signal after a shot. A signal on Check fills Ammo with the live rounds left."
	removable = FALSE

	var/datum/port/input/target_input
	var/datum/port/input/codes_input
	var/datum/port/input/fire_input
	var/datum/port/input/check_input
	var/datum/port/output/fired_output
	var/datum/port/output/held_output
	var/datum/port/output/ammo_output
	var/obj/item/circuit_shell/turret_mount/shell // holder

/obj/item/circuit_component/turret_mount/populate_ports()
	target_input = add_input_port("Target", PORT_TYPE_ENTITY, trigger = null)
	codes_input = add_input_port("Codes", PORT_TYPE_LIST, trigger = null)
	fire_input = add_input_port("Fire", PORT_TYPE_SIGNAL, trigger = PROC_REF(fire_gun))
	check_input = add_input_port("Check", PORT_TYPE_SIGNAL, trigger = PROC_REF(check_ammo))
	fired_output = add_output_port("Fired", PORT_TYPE_SIGNAL)
	held_output = add_output_port("Held Fire", PORT_TYPE_SIGNAL)
	ammo_output = add_output_port("Ammo", PORT_TYPE_NUMBER)

/obj/item/circuit_component/turret_mount/Destroy()
	shell = null
	return ..()

/// Lays and fires the gun on Target, or signals Held Fire for a friend or a target out of sight.
/obj/item/circuit_component/turret_mount/proc/fire_gun(datum/port/input/input)
	if (!shell || QDELETED(shell) || !isturf(shell.loc))
		return
	var/list/codes = islist(codes_input.value) ? codes_input.value : null
	var/result = turret_mount_fire(shell.loc, wiremod_entity(target_input.value), codes, shell.setter || "a circuit", shell)
	if (result == "fired")
		fired_output.set_output(COMPONENT_SIGNAL)
	else if (result == "friend" || result == "unseen")
		held_output.set_output(COMPONENT_SIGNAL)

/// Fills Ammo with the live rounds left in the gun.
/obj/item/circuit_component/turret_mount/proc/check_ammo(datum/port/input/input)
	ammo_output.set_output((shell && isturf(shell.loc)) ? turret_mount_ammo(shell.loc, shell) : null)
