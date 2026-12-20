// Modular computer chassis. A chassis is only a case with slots: hardware
// modules (modules.dm) inside it grant capabilities, the OS (os.dm) decides
// the window's look and bundled programs, and files live on the drive. Nothing
// here ticks; the computer acts only when a player uses it.
// This is a separate family from the legacy /obj/structure/computer machines
// on TDM maps, which keep their own programs.
/obj/structure/modular_computer
	name = "minicomputer"
	desc = "A cabinet computer with a teletype console. Open the case with a screwdriver to fit parts; drag a power cable to it."
	icon = 'icons/obj/computers.dmi'
	icon_state = "1980_computer_off"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 3
	var/base_icon = "1980_computer"
	var/os_id = "unga_cli"
	// Lowest ordinal age it belongs to (7 = 1969).
	var/chassis_age = 7
	var/enabled = FALSE
	var/case_open = FALSE
	// A laptop sits wherever it is unfolded: no wrench, it folds instead.
	var/portable = FALSE
	var/tmp/active_program = ""
	// File open in the editor: -1 none, 0 a new unsaved file, else its index.
	var/tmp/open_file = -1
	var/tmp/status_line = ""
	// Services this machine hosts for its network (network.dm), saved.
	var/list/hosted_services = null
	// Which server the mail, chat and board programs are looking at, and the
	// open message or thread. Runtime only.
	var/tmp/view_server = ""
	var/tmp/view_item = ""
	// A chat server's scrollback: never saved.
	var/tmp/list/chat_lines = null

/obj/structure/modular_computer/persistence_runtime_var(var_name)
	if (var_name in list("active_program", "open_file", "status_line"))
		return TRUE
	return ..()

// Slots per chassis; later chassis override this.
/// Returns how many modules fit in the given slot type.
/obj/structure/modular_computer/proc/slot_capacity(slot)
	switch (slot)
		if (COMPUTER_SLOT_CPU, COMPUTER_SLOT_DRIVE, COMPUTER_SLOT_MEDIA, COMPUTER_SLOT_NET)
			return 1
		if (COMPUTER_SLOT_EXPANSION)
			return 2
	return 0

/// Returns the display label for the given slot type.
/obj/structure/modular_computer/proc/slot_label(slot)
	switch (slot)
		if (COMPUTER_SLOT_CPU)
			return "Processor"
		if (COMPUTER_SLOT_DRIVE)
			return "Storage"
		if (COMPUTER_SLOT_MEDIA)
			return "Diskette drive"
		if (COMPUTER_SLOT_EXPANSION)
			return "Expansion"
		if (COMPUTER_SLOT_NET)
			return "Network"
		if (COMPUTER_SLOT_POWER)
			return "Battery"
	return "Slot"

/// Returns the list of modules installed in slots.
/obj/structure/modular_computer/proc/modules()
	. = list()
	for (var/obj/item/computer_module/M in contents)
		if (M.slot)
			. += M

/// Returns the module installed in the given slot, or null.
/obj/structure/modular_computer/proc/module_in(slot)
	for (var/obj/item/computer_module/M in contents)
		if (M.slot == slot)
			return M
	return null

/// Returns how many modules are installed in the given slot.
/obj/structure/modular_computer/proc/modules_in(slot)
	. = 0
	for (var/obj/item/computer_module/M in contents)
		if (M.slot == slot)
			.++

/// Returns the combined capabilities of all installed modules.
/obj/structure/modular_computer/proc/capabilities()
	. = list()
	for (var/obj/item/computer_module/M in modules())
		if (M.capabilities)
			. |= M.capabilities

/// Returns the processor tier, or 0 with no processor.
/obj/structure/modular_computer/proc/cpu_tier()
	var/obj/item/computer_module/processor/P = module_in(COMPUTER_SLOT_CPU)
	return P ? P.tier : 0

/// Returns the installed storage drive module, or null.
/obj/structure/modular_computer/proc/drive()
	return module_in(COMPUTER_SLOT_DRIVE)

/// Returns the disk in the media reader, or null.
/obj/structure/modular_computer/proc/disk()
	var/obj/item/computer_module/media_reader/R = module_in(COMPUTER_SLOT_MEDIA)
	return R ? R.disk() : null

/// Returns the installed printer module, or null.
/obj/structure/modular_computer/proc/printer()
	return locate(/obj/item/computer_module/printer) in contents

/// Returns the operating system definition this computer runs.
/obj/structure/modular_computer/proc/os()
	return computer_os_def(os_id)

/// Returns the installed network card module, or null.
/obj/structure/modular_computer/proc/network_card()
	return locate(/obj/item/computer_module/network_card) in contents

/obj/structure/modular_computer/New()
	..()
	computer_lan_changed()
	var/list/all = world_modular_computers()
	all |= src

/obj/structure/modular_computer/Destroy()
	computer_lan_changed()
	var/list/all = world_modular_computers()
	all -= src
	uplink_lock(src) // uplink.dm: forget an uplink open here
	return ..()

/// Every modular computer in the world, so a program can refresh the windows showing it.
/proc/world_modular_computers()
	var/static/list/computers = null
	if (!computers)
		computers = list()
	return computers

/// Refreshes the window of every computer running program.
/proc/refresh_computers_running(program)
	for (var/obj/structure/modular_computer/M in world_modular_computers())
		if (M.active_program == program)
			M.refresh_windows()

/obj/structure/modular_computer/after_load()
	. = ..()
	computer_lan_changed()
	computer_wireless_register(src)

/obj/structure/modular_computer/anchor_toggled()
	computer_lan_changed()

// Why the computer cannot run, or "" when it can.
/// Returns text describing why the computer cannot run, or an empty string when it can.
/obj/structure/modular_computer/proc/fault()
	var/datum/computer_os/O = os()
	if (!O)
		return "It has no operating system."
	if (cpu_tier() < O.min_cpu)
		return cpu_tier() ? "Its processor is too slow for [O.name]." : "It has no processor."
	var/placement = placement_fault()
	if (placement != "")
		return placement
	if (!has_power())
		return "It has no power."
	return ""

// Why it cannot run where it is, or "". A phone (wireless.dm) runs in a pocket.
/// Returns a fault message when the computer is not fastened down, otherwise an empty string.
/obj/structure/modular_computer/proc/placement_fault()
	return anchored && isturf(loc) ? "" : "It must be fastened down."

// Whether H is close enough to work it: beside it, or holding the phone.
/// Returns TRUE when H is close enough to use the computer.
/obj/structure/modular_computer/proc/user_reaches(mob/living/human/H)
	return H.Adjacent(src)

// Power for running: cable power here; a laptop can also run off its battery.
/// Returns TRUE when the computer can draw power from a cable.
/obj/structure/modular_computer/proc/has_power()
	return draw_cable_power()

// Called once per window action on a running machine; FALSE stops it.
/// Spends power for an action. Always succeeds by default.
/obj/structure/modular_computer/proc/spend_power()
	return TRUE

/// Returns TRUE when the computer is on and has no fault.
/obj/structure/modular_computer/proc/operational()
	return enabled && fault() == ""

/obj/structure/modular_computer/update_icon()
	icon_state = "[base_icon]_[enabled && has_power() ? "on" : "off"]"

/obj/structure/modular_computer/examine(mob/user)
	..()
	var/list/parts = list()
	for (var/obj/item/computer_module/M in modules())
		parts += M.name
	to_chat(user, parts.len ? "Fitted: [english_list(parts)]." : "No parts are fitted.")
	if (case_open)
		to_chat(user, "The case is open.")
	if (wireless_card())
		var/strength = wireless_strength_text()
		to_chat(user, strength != "" ? strength : "Its wireless card has no signal here.")

/// Refreshes any open interface windows for this computer.
/obj/structure/modular_computer/proc/refresh_windows()
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)

/// Turns the computer off, closing its program and releasing its power draw.
/obj/structure/modular_computer/proc/power_down()
	enabled = FALSE
	active_program = ""
	open_file = -1
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	update_icon()
	if (GLOB.nanomanager)
		GLOB.nanomanager.close_uis(src)

/obj/structure/modular_computer/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/modular_computer/attack_hand(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !user_reaches(H))
		return
	if (!enabled)
		var/reason = fault()
		if (reason != "")
			to_chat(H, "<span class='notice'>[reason]</span>")
			return
		enabled = TRUE
		status_line = ""
		update_icon()
		playsound(loc, 'sound/machines/computer/key_enter.ogg', 20, TRUE)
	else if (!operational())
		to_chat(H, "<span class='notice'>[fault()]</span>")
		power_down()
		return
	ui_interact(H)

/obj/structure/modular_computer/attackby(obj/item/W, mob/living/human/H)
	if (!istype(H) || !H.Adjacent(src))
		return
	if (is_tool(W, TOOL_SCREWDRIVER))
		case_open = !case_open
		playsound(loc, 'sound/items/Screwdriver.ogg', 50, TRUE)
		to_chat(H, "You [case_open ? "open" : "close"] the case of \the [src].")
		refresh_windows()
		return
	if (is_tool(W, TOOL_WRENCH) && !portable)
		if (enabled)
			to_chat(H, "<span class='notice'>Turn it off first.</span>")
			return
		toggle_anchor(H)
		return
	if (istype(W, /obj/item/computer_module/disk))
		var/obj/item/computer_module/media_reader/R = module_in(COMPUTER_SLOT_MEDIA)
		if (!R)
			to_chat(H, "<span class='notice'>It has no diskette drive.</span>")
			return
		if (R.disk())
			to_chat(H, "<span class='notice'>There is already a diskette in the drive.</span>")
			return
		H.drop_from_inventory(W, R)
		playsound(loc, 'sound/machines/computer/floppydisk.ogg', 50, TRUE)
		to_chat(H, "You insert \the [W].")
		refresh_windows()
		return
	if (istype(W, /obj/item/computer_module))
		install_module(W, H)
		return
	if (istype(W, /obj/item/weapon/paper))
		var/obj/item/computer_module/printer/P = printer()
		var/obj/item/weapon/paper/sheet = W
		if (!P)
			return ..()
		if (length(sheet.info) || sheet.type != /obj/item/weapon/paper)
			to_chat(H, "<span class='notice'>The printer only takes blank paper.</span>")
			return
		if (P.paper >= COMPUTER_PRINTER_MAX_PAPER)
			to_chat(H, "<span class='notice'>The printer is full.</span>")
			return
		P.paper++
		H.drop_from_inventory(sheet)
		qdel(sheet)
		to_chat(H, "You load a sheet into the printer ([P.paper] loaded).")
		refresh_windows()
		return
	return ..()

/// Installs module M into its slot for H. Returns FALSE if the case is closed or the slot is unavailable.
/obj/structure/modular_computer/proc/install_module(obj/item/computer_module/M, mob/living/human/H)
	if (!case_open)
		to_chat(H, "<span class='notice'>Open the case with a screwdriver first.</span>")
		return FALSE
	if (!M.slot)
		to_chat(H, "<span class='notice'>That does not fit in a slot.</span>")
		return FALSE
	if (modules_in(M.slot) >= slot_capacity(M.slot))
		to_chat(H, "<span class='notice'>The [lowertext(slot_label(M.slot))] slot is full.</span>")
		return FALSE
	if (H)
		H.drop_from_inventory(M, src)
	else
		M.forceMove(src)
	to_chat(H, "You fit \the [M] into \the [src].")
	if (M.slot == COMPUTER_SLOT_NET)
		computer_lan_changed()
		computer_wireless_register(src)
	refresh_windows()
	return TRUE

/// Removes module M from the open case for H. Returns FALSE if it cannot be removed.
/obj/structure/modular_computer/proc/remove_module(obj/item/computer_module/M, mob/living/human/H)
	if (!case_open || !(M in modules()))
		return FALSE
	if (M == module_in(COMPUTER_SLOT_DRIVE) || M.slot == COMPUTER_SLOT_MEDIA)
		open_file = -1
		if (active_program == "files")
			active_program = ""
	M.forceMove(loc)
	if (H)
		H.put_in_hands(M)
	if (M.slot == COMPUTER_SLOT_NET)
		computer_lan_changed()
		if (active_program in computer_lan_programs())
			active_program = ""
	if (enabled && !operational())
		power_down()
	status_line = "Removed [M.name]."
	return TRUE
