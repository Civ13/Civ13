// Wireless networking, phone apps and the smart hub service (phase 5 of the
// modern computers plan).
//
// A wireless access point stands on data cable and carries that cable's
// network to machines with a wireless card within COMPUTER_AP_RANGE tiles on
// its own level, up to COMPUTER_AP_CLIENTS of them. A cell tower with data
// cable under it does the same for cellular cards (2026 smartphones) across
// its own range. Which radio a machine uses is worked out each time it is
// used, nearest first, so carrying a phone about needs nothing to tick.
//
// A smartphone carries a small computer inside it, made the first time its
// apps are opened: a multicore chip, a solid-state drive and a cellular card
// running Unga Mobile. Each thing done in its apps spends a little of the
// phone's battery. Its drive saves with the phone.
//
// The Smart Home program lists the smart hubs standing on the networks the
// machine reaches and sends them typed commands. The hub's own access rules
// decide what each player may do, exactly as when they speak to it.

// --- Registries (folded into computer_lan_state: no new globals) -----------

// Access points and cell towers.
/// Registers radio S so wireless networks can find it.
/proc/computer_radio_register(obj/structure/S)
	var/list/radios = computer_lan_table("radios")
	radios |= S

/// Removes radio S from the wireless registry.
/proc/computer_radio_unregister(obj/structure/S)
	var/list/radios = computer_lan_table("radios")
	radios -= S

// Machines with a wireless card.
/// Registers computer M as a wireless client if it has a wireless card.
/proc/computer_wireless_register(obj/structure/modular_computer/M)
	if (M && M.wireless_card())
		var/list/clients = computer_lan_table("wireless")
		clients |= M

// The wireless machines a network's radios serve right now, in the order they
// joined, each radio serving at most as many as it can.
/// Returns the wireless clients that are members of network N.
/proc/computer_wireless_members(datum/data_network/N)
	. = list()
	var/list/clients = computer_lan_table("wireless")
	if (!clients.len)
		return
	var/list/served = list()
	for (var/obj/structure/modular_computer/M in clients.Copy())
		if (QDELETED(M) || !M.wireless_card())
			clients -= M
			continue
		var/obj/structure/radio = M.wireless_link()
		if (!radio || computer_lan_network_at(radio.loc) != N)
			continue
		var/count = served[radio] ? served[radio] : 0
		if (count >= radio.data_radio_clients())
			continue
		served[radio] = count + 1
		. += M

// What a structure offers wireless cards: tiles it reaches for this card
// (0 = none) and how many machines it serves.
/// Returns the wireless range this structure offers card. None by default.
/obj/structure/proc/data_radio_range(obj/item/computer_module/network_card/card)
	return 0

/// Returns how many wireless clients this structure serves. None by default.
/obj/structure/proc/data_radio_clients()
	return 0

// --- Wireless machines -------------------------------------------------------

/// Returns the network card if it is wireless, otherwise null.
/obj/structure/modular_computer/proc/wireless_card()
	var/obj/item/computer_module/network_card/card = network_card()
	return card && card.wireless ? card : null

// The nearest access point or cell tower serving this machine, or null.
/// Returns the best access point or tower in range of this computer, or null.
/obj/structure/modular_computer/proc/wireless_link()
	var/obj/item/computer_module/network_card/card = wireless_card()
	var/turf/T = get_turf(src)
	if (!card || !T)
		return null
	var/obj/structure/best = null
	var/best_distance = 0
	for (var/obj/structure/S in computer_lan_table("radios"))
		if (QDELETED(S) || S.z != T.z)
			continue
		var/distance = get_dist(S, T)
		if (distance > S.data_radio_range(card))
			continue
		if (!best || distance < best_distance)
			best = S
			best_distance = distance
	return best

/// Returns text explaining why the wireless link fails, or an empty string.
/obj/structure/modular_computer/proc/wireless_fault()
	var/obj/item/computer_module/network_card/card = wireless_card()
	var/obj/structure/radio = wireless_link()
	if (!radio)
		return card.cellular ? "No signal: no cell tower or access point is in range." : "No wireless access point is in range."
	var/datum/data_network/N = computer_lan_network_at(radio.loc)
	if (!N)
		return "The network is too large: no more than [COMPUTER_LAN_MAX_SEGMENTS] cable segments."
	if (N.overloaded())
		return "The network has [N.hosts.len] computers but room for [N.capacity()]. Add a powered network switch."
	if (!(src in computer_wireless_members(N)))
		return "\The [radio] is serving as many machines as it can."
	return ""

/obj/item/computer_module/network_card/wireless
	name = "wireless network card"
	desc = "A network card with a small aerial. Fitted to a computer near a working wireless access point, it joins that point's network without cable."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "card_wireless"
	module_age = 8
	tier = 2
	wireless = TRUE

/obj/item/computer_module/network_card/wireless/cellular
	name = "cellular modem"
	desc = "A phone's radio chip. It joins the network of a cell tower with data cable under it, or of a wireless access point."
	module_age = 9
	tier = 3
	cellular = TRUE

// --- Wireless access point -----------------------------------------------------

/obj/structure/data_access_point
	name = "wireless access point"
	desc = "A powered box with aerials. Stand it on data cable and drag a power cable to it: machines with a wireless card nearby join its network."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "access_point_off"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 1

/obj/structure/data_access_point/New()
	..()
	computer_radio_register(src)

/obj/structure/data_access_point/Destroy()
	computer_radio_unregister(src)
	return ..()

/obj/structure/data_access_point/after_load()
	. = ..()
	computer_radio_register(src)
	update_icon()

/obj/structure/data_access_point/anchor_toggled()
	update_icon()

/// Returns TRUE when the access point is anchored on data cable and powered.
/obj/structure/data_access_point/proc/working()
	return anchored && isturf(loc) && (locate(/obj/structure/data_lan_cable) in loc) && draw_cable_power()

/obj/structure/data_access_point/data_radio_range(obj/item/computer_module/network_card/card)
	return working() ? COMPUTER_AP_RANGE : 0

/obj/structure/data_access_point/data_radio_clients()
	return COMPUTER_AP_CLIENTS

/obj/structure/data_access_point/update_icon()
	icon_state = working() ? "access_point" : "access_point_off"

/obj/structure/data_access_point/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/data_access_point/attack_hand(mob/user)
	update_icon()
	examine(user)

/obj/structure/data_access_point/examine(mob/user)
	..()
	if (!working())
		to_chat(user, "It is not working: fasten it on data cable and power it.")
		return
	var/datum/data_network/N = computer_lan_network_at(loc)
	if (!N)
		to_chat(user, "Its network is too large to work out: split it with fewer cable segments.")
		return
	var/count = 0
	for (var/obj/structure/modular_computer/M in computer_wireless_members(N))
		if (M.wireless_link() == src)
			count++
	to_chat(user, "It reaches [COMPUTER_AP_RANGE] tiles and serves [count] of [COMPUTER_AP_CLIENTS] wireless machines.")

/obj/structure/data_access_point/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	return ..()

// --- Cell towers carry data -----------------------------------------------------

/obj/structure/cell_tower/New()
	..()
	computer_radio_register(src)

/obj/structure/cell_tower/Destroy()
	computer_radio_unregister(src)
	return ..()

/obj/structure/cell_tower/after_load()
	. = ..()
	computer_radio_register(src)

/obj/structure/cell_tower/data_radio_range(obj/item/computer_module/network_card/card)
	if (!card.cellular || !isturf(loc) || !(locate(/obj/structure/data_lan_cable) in loc))
		return 0
	return maxrange

/obj/structure/cell_tower/data_radio_clients()
	return 40

// --- Phone apps ---------------------------------------------------------------

/obj/structure/modular_computer/phone
	name = "smartphone"
	desc = "The computer inside a smartphone."
	icon = 'icons/obj/device.dmi'
	icon_state = "cellphone"
	os_id = "unga_mobile"
	chassis_age = 9
	anchored = FALSE
	density = FALSE
	portable = TRUE
	powerneeded = 0

/obj/structure/modular_computer/phone/slot_capacity(slot)
	switch (slot)
		if (COMPUTER_SLOT_CPU, COMPUTER_SLOT_DRIVE, COMPUTER_SLOT_NET)
			return 1
	return 0

/// Returns the smartphone handset holding this computer, or null.
/obj/structure/modular_computer/phone/proc/handset()
	return istype(loc, /obj/item/weapon/telephone/mobile/smartphone) ? loc : null

/obj/structure/modular_computer/phone/placement_fault()
	return handset() ? "" : "It is not in a phone."

/obj/structure/modular_computer/phone/has_power()
	var/obj/item/weapon/telephone/mobile/smartphone/P = handset()
	return P && P.torch_charge > 0

/obj/structure/modular_computer/phone/spend_power()
	var/obj/item/weapon/telephone/mobile/smartphone/P = handset()
	if (!P || P.torch_charge <= 0)
		return FALSE
	P.torch_charge = max(0, P.torch_charge - COMPUTER_PHONE_ACTION_COST)
	return TRUE

/obj/structure/modular_computer/phone/user_reaches(mob/living/human/H)
	return H.contains(src)

/obj/structure/modular_computer/phone/ui_state()
	return deep_inventory_state

/obj/structure/modular_computer/phone/battery_percent()
	var/obj/item/weapon/telephone/mobile/smartphone/P = handset()
	return P ? round(100 * max(0, P.torch_charge) / max(1, P.torch_max_charge)) : 0

/obj/structure/modular_computer/phone/update_icon()
	return

// The phone's computer, fitted out the first time it is asked for.
/// Returns the phone's built-in apps computer, creating it if needed.
/obj/item/weapon/telephone/mobile/smartphone/proc/apps_computer()
	var/obj/structure/modular_computer/phone/C = locate(/obj/structure/modular_computer/phone) in contents
	if (C)
		return C
	C = new(src)
	C.case_open = TRUE
	// Parts start beside the computer: install_module counts what is already inside.
	C.install_module(new /obj/item/computer_module/processor/multicore(src), null)
	C.install_module(new /obj/item/computer_module/storage/solid_state(src), null)
	var/obj/item/computer_module/network_card/wireless/cellular/card = new(src)
	if (phonenumber)
		card.hostname = "PHONE[phonenumber]"
	C.install_module(card, null)
	C.case_open = FALSE
	return C

/// Opens the phone's apps screen for H if they are able to use it.
/obj/item/weapon/telephone/mobile/smartphone/proc/open_apps(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.contains(src))
		return
	var/obj/structure/modular_computer/phone/C = apps_computer()
	C.attack_hand(H)

/obj/item/weapon/telephone/mobile/smartphone/verb/phone_apps()
	set name = "Phone Apps"
	set category = null
	set src in usr
	open_apps(usr)

/obj/item/weapon/telephone/mobile/smartphone/AltClick(mob/user)
	if (ishuman(user) && user.contains(src))
		open_apps(user)
		return
	return ..()

// --- Smart Home program -----------------------------------------------------------

// Working smart hubs on the networks this machine reaches.
/// Returns the smart home hubs reachable from this computer.
/obj/structure/modular_computer/proc/reachable_hubs()
	. = list()
	if (lan_fault() != "")
		return
	var/datum/data_network/start = lan()
	var/list/networks = start.has_bridges() ? computer_lan_reach(start, hostname()) : list(start)
	for (var/datum/data_network/N in networks)
		for (var/obj/structure/smart_hub/hub in N.hubs)
			if (!QDELETED(hub) && hub.operational())
				. += hub

/// Returns the smart home hub being viewed, or the first reachable one.
/obj/structure/modular_computer/proc/viewed_hub()
	var/list/hubs = reachable_hubs()
	for (var/obj/structure/smart_hub/hub in hubs)
		if (hub.hub_id && hub.hub_id == view_server)
			return hub
	return hubs.len ? hubs[1] : null

/// Returns the display name for a smart home access level.
/proc/computer_smart_access_name(level)
	switch (level)
		if (SMART_OWNER)
			return "owner"
		if (SMART_RESIDENT)
			return "resident"
	return "guest"

/// Builds the interface data for the smart home program for user.
/obj/structure/modular_computer/proc/smarthome_data(mob/user)
	var/list/hubs = list()
	var/obj/structure/smart_hub/chosen = viewed_hub()
	for (var/obj/structure/smart_hub/hub in reachable_hubs())
		hubs += list(list("id" = hub.hub_id, "name" = hub.hub_name, "owner" = hub.owner_name ? hub.owner_name : "", "access" = computer_smart_access_name(hub.access_level(user))))
	var/list/devices = list()
	var/level = chosen ? chosen.access_level(user) : SMART_GUEST
	if (chosen && level >= SMART_RESIDENT)
		for (var/obj/structure/S in chosen.devices())
			devices += list(list("label" = S.smart_label, "kind" = S.smart_kind(), "state" = chosen.device_state(S)))
	return list("hubs" = hubs, "hub" = chosen ? chosen.hub_id : "", "access" = computer_smart_access_name(level), "devices" = devices,
		"help" = chosen ? chosen.help_text() : "", "max_command" = COMPUTER_CHAT_LINE_MAX)

/// Handles a smart home program action from H, returning an error message on failure.
/obj/structure/modular_computer/proc/smarthome_action(action, list/params, mob/living/human/H, key)
	switch (action)
		if ("home_hub")
			view_server = "[params ? params["value"] : ""]"
			return ""
		if ("home_command")
			var/obj/structure/smart_hub/hub = viewed_hub()
			if (!hub)
				return "No smart hub answers on the network."
			var/command = computer_clean_text(params["text"], COMPUTER_CHAT_LINE_MAX)
			if (!length(command))
				return "Type a command for [hub.hub_name]."
			var/refusal = computer_send_refusal(key)
			if (refusal != "")
				return refusal
			var/reply = hub.run_command(H, command)
			computer_log(key, "sent smart hub [hub.hub_name] ([hub.hub_id]) from [hostname()]: [command]")
			return "[capitalize(hub.hub_name)]: [reply]"
	return ""
