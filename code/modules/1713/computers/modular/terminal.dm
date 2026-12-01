// Video terminal: a cheap seat on a timesharing computer. It has only a
// network card slot; the processor, drive and operating system it uses are a
// host's on the same network, one that hosts terminals (Network program). A
// host serves four terminals per processor tier, so a single mainframe can
// seat a whole office.
/obj/structure/modular_computer/terminal
	name = "video terminal"
	desc = "A screen and keyboard with no processor of its own. Fit a network card, stand it on data cable and it borrows a terminal host's processor and drive."
	icon_state = "terminal"
	base_icon = "terminal"
	powerneeded = 1

/obj/structure/modular_computer/terminal/slot_capacity(slot)
	return slot == COMPUTER_SLOT_NET ? 1 : 0

/obj/structure/modular_computer/terminal/update_icon()
	icon_state = enabled && has_power() ? "terminal_on" : "terminal"

// The working host this terminal runs on, or null. Hosts are never terminals,
// so working this out never asks another terminal for its host.
/// Returns the operational host computer on the network offering terminals, or null.
/obj/structure/modular_computer/terminal/proc/host()
	if (!network_card() || lan_fault() != "")
		return null
	var/datum/data_network/N = lan()
	for (var/obj/structure/modular_computer/M in N.hosts)
		if (!istype(M, /obj/structure/modular_computer/terminal) && !QDELETED(M) && (COMPUTER_SERVICE_TERMINALS in M.hosted_services) && M.operational())
			return M
	return null

/// Returns how many other terminals on the network are switched on.
/obj/structure/modular_computer/terminal/proc/seats_taken(obj/structure/modular_computer/host)
	. = 0
	var/datum/data_network/N = lan()
	for (var/obj/structure/modular_computer/terminal/T in N.hosts)
		if (T != src && T.enabled)
			.++

/obj/structure/modular_computer/terminal/fault()
	if (!network_card())
		return "It has no network card."
	var/lan_reason = lan_fault()
	if (lan_reason != "")
		return lan_reason
	var/obj/structure/modular_computer/host = host()
	if (!host)
		return "No terminal host answers on the network."
	if (!enabled && seats_taken(host) >= host.cpu_tier() * COMPUTER_SEATS_PER_TIER)
		return "All [host.cpu_tier() * COMPUTER_SEATS_PER_TIER] seats on [host.hostname()] are taken."
	if (!anchored || !isturf(loc))
		return "It must be fastened down."
	if (!has_power())
		return "It has no power."
	return ""

/obj/structure/modular_computer/terminal/os()
	var/obj/structure/modular_computer/host = host()
	return host ? host.os() : null

/obj/structure/modular_computer/terminal/cpu_tier()
	var/obj/structure/modular_computer/host = host()
	return host ? host.cpu_tier() : 0

/obj/structure/modular_computer/terminal/drive()
	var/obj/structure/modular_computer/host = host()
	return host ? host.drive() : null

/obj/structure/modular_computer/terminal/capabilities()
	. = ..()
	var/obj/structure/modular_computer/host = host()
	if (host)
		for (var/cap in host.capabilities())
			if (cap == COMPUTER_CAP_CPU || cap == COMPUTER_CAP_STORAGE)
				. |= cap
