// Wireless networking, phone apps and the smart hub service (phase 5 of the
// modern computers plan).
//
// A wireless access point stands on data cable and carries that cable's
// network to machines with a wireless card within COMPUTER_AP_RANGE tiles on
// its own level, up to COMPUTER_AP_CLIENTS of them. A cell tower with data
// cable under it does the same for cellular cards (2026 smartphones) across
// its own range. Which radio a machine uses is worked out each time it is
// used, strongest signal first, so carrying a phone about needs nothing to tick.
//
// The signal loses one point a tile and more for each wall, shut door and
// storey floor on the straight line between the radio and the machine
// (computer_wireless_signal); natural rock stops it. Radio bounces, so a
// signal walled off on the straight line may still go round by doorways and
// corridors, losing a little more for the reflection. A 2026 mesh access point
// reaches further, serves more machines and, off cable, carries the network
// of a cabled mesh point it can hear.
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
		if (!radio || radio.data_radio_network() != N)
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

/// Returns the network this radio carries: the one on the cable under it.
/obj/structure/proc/data_radio_network()
	return computer_lan_network_at(loc, storey_of_own(src))

/// Returns what each storey floor between this radio and a machine on storey costs its signal.
/obj/structure/proc/data_radio_floor_cost(storey)
	return COMPUTER_SIGNAL_FLOOR

// --- Signal through walls and storeys ------------------------------------------

/// Returns what a wall cover of material costs a signal passing through it.
/proc/computer_wireless_material_cost(material)
	switch (lowertext("[material]"))
		if ("steel", "iron", "metal", "bronze", "copper", "aluminium", "titanium")
			return COMPUTER_SIGNAL_METAL
		if ("stone", "brick", "marble", "sandstone", "concrete", "cement", "granite", "basalt")
			return COMPUTER_SIGNAL_STONE
	return COMPUTER_SIGNAL_LIGHT

/// Returns what walls, shut doors and rock on T cost a signal crossing it on storey, or COMPUTER_SIGNAL_BLOCKED.
/proc/computer_wireless_turf_cost(turf/T, storey)
	if (!T || istype(T, /turf/wall/rockwall))
		return COMPUTER_SIGNAL_BLOCKED
	. = 0
	if (storey)
		// On a storey only that storey's own walls and doors stand in the way.
		var/obj/structure/loft/L = loft_at(T, storey)
		if (storey < 0 && (!L || rock_face_at(T, storey)))
			// Undug earth or rock below ground: nothing there has been dug out.
			return COMPUTER_SIGNAL_BLOCKED
		// A wall stands on its storey's floor: both are on the tile.
		for (var/obj/structure/loft/W in T)
			if (!QDELETED(W) && W.blocks && W.storey == storey)
				. += W.wooden ? COMPUTER_SIGNAL_LIGHT : COMPUTER_SIGNAL_STONE
		for (var/obj/structure/simple_door/D in T) // any storey: the storey is checked below
			if (D.density && D.storey_fitting == storey)
				. += COMPUTER_SIGNAL_LIGHT
		return
	if (istype(T, /turf/wall))
		return COMPUTER_SIGNAL_METAL
	for (var/obj/O in T) // any storey: the storey is checked below
		if (!O.density || O.storey_fitting)
			continue
		if (istype(O, /obj/covers))
			var/obj/covers/C = O
			if (C.wall)
				. += computer_wireless_material_cost(C.material)
		else if (istype(O, /obj/structure/simple_door))
			. += COMPUTER_SIGNAL_LIGHT

/// Returns the storey a wireless machine is on, following a phone to whoever holds it.
/proc/computer_wireless_storey(atom/movable/A)
	return isturf(A.loc) ? storey_of_own(A) : storey_of(A.loc)

/// Returns the signal radio leaves at T on storey within range: 0 or more links, below 0 does not.
/proc/computer_wireless_signal(obj/structure/radio, turf/T, storey, range)
	var/turf/R = get_turf(radio)
	if (!R || !T || R.z != T.z || range <= 0)
		return -1
	var/radio_storey = storey_of_own(radio)
	var/budget = range - abs(storey - radio_storey) * radio.data_radio_floor_cost(storey)
	. = budget - get_dist(R, T)
	if (. < 0 || R == T)
		return
	var/clear = .
	var/list/line = getline(R, T, TRUE)
	line -= T
	for (var/turf/step in line)
		. -= computer_wireless_path_cost(step, radio_storey, storey)
		if (. < 0)
			break
	// Walled off or weakened on the straight line: the wave may bounce round.
	if (. < clear && range <= COMPUTER_SIGNAL_BOUNCE_RANGE)
		. = max(., computer_wireless_bounce(R, T, radio_storey, storey, budget))

/// Returns what T costs a signal between a radio on radio_storey and a machine on storey.
/proc/computer_wireless_path_cost(turf/T, radio_storey, storey)
	. = computer_wireless_turf_cost(T, radio_storey)
	if (storey != radio_storey && . < COMPUTER_SIGNAL_BLOCKED)
		. += computer_wireless_turf_cost(T, storey)

// The cheapest way round from R to T by cardinal steps through open tiles and
// walls, within budget: a bucket queue over small whole costs, so it visits
// at most the tiles within budget of R and stops at T.
/// Returns the signal left at T after the best bounced path from R within budget, or -1.
/proc/computer_wireless_bounce(turf/R, turf/T, radio_storey, storey, budget)
	budget -= COMPUTER_SIGNAL_BOUNCE_LOSS
	if (budget < 1)
		return -1
	var/list/best = list()
	best[R] = 0
	var/list/buckets = new /list(budget + 1)
	buckets[1] = list(R)
	for (var/cost = 0 to budget)
		var/list/here = buckets[cost + 1]
		if (!here)
			continue
		for (var/turf/U in here)
			if (best[U] != cost)
				continue
			if (U == T)
				return budget - cost
			for (var/dir in cardinal)
				var/turf/V = get_step(U, dir)
				if (!V)
					continue
				var/next = cost + 1
				if (V != T)
					next += computer_wireless_path_cost(V, radio_storey, storey)
				if (next > budget || (!isnull(best[V]) && best[V] <= next))
					continue
				best[V] = next
				var/list/bucket = buckets[next + 1]
				if (!bucket)
					bucket = list()
					buckets[next + 1] = bucket
				bucket += V
	return -1

/// Returns a word for a signal of strength out of range: strong, fair or weak.
/proc/computer_wireless_strength_word(strength, range)
	if (strength * 2 >= range)
		return "strong"
	return strength * 4 >= range ? "fair" : "weak"

// --- Wireless machines -------------------------------------------------------

/// Returns the network card if it is wireless, otherwise null.
/obj/structure/modular_computer/proc/wireless_card()
	var/obj/item/computer_module/network_card/card = network_card()
	return card && card.wireless ? card : null

// The nearest access point or cell tower serving this machine, or null.
/// Returns the access point or tower with the strongest signal at this computer, or null.
/obj/structure/modular_computer/proc/wireless_link()
	var/obj/item/computer_module/network_card/card = wireless_card()
	var/turf/T = get_turf(src)
	if (!card || !T)
		return null
	var/storey = computer_wireless_storey(src)
	var/obj/structure/best = null
	var/best_signal = -1
	for (var/obj/structure/S in computer_lan_table("radios"))
		if (QDELETED(S) || S.z != T.z)
			continue
		var/signal = computer_wireless_signal(S, T, storey, S.data_radio_range(card))
		if (signal > best_signal)
			best = S
			best_signal = signal
	return best

/// Returns the signal this computer has from its wireless link, or -1 with none.
/obj/structure/modular_computer/proc/wireless_signal()
	var/obj/structure/radio = wireless_link()
	if (!radio)
		return -1
	return computer_wireless_signal(radio, get_turf(src), computer_wireless_storey(src), radio.data_radio_range(wireless_card()))

/// Returns text naming this computer's signal strength, or an empty string with no link.
/obj/structure/modular_computer/proc/wireless_strength_text()
	var/obj/structure/radio = wireless_link()
	if (!radio)
		return ""
	return "[capitalize(computer_wireless_strength_word(wireless_signal(), radio.data_radio_range(wireless_card())))] signal from \the [radio]."

/// Returns text explaining why the wireless link fails, or an empty string.
/obj/structure/modular_computer/proc/wireless_fault()
	var/obj/item/computer_module/network_card/card = wireless_card()
	var/obj/structure/radio = wireless_link()
	if (!radio)
		return card.cellular ? "No signal: no cell tower or access point is in range." : "No wireless access point is in range."
	var/datum/data_network/N = radio.data_radio_network()
	if (!N)
		return "The network is too large: no more than [COMPUTER_LAN_MAX_SEGMENTS] cable segments."
	if (N.overloaded())
		return N.fault_text()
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
	return anchored && civ_data_lan_under(src) && draw_cable_power()

/// Returns the tiles this access point reaches when working.
/obj/structure/data_access_point/proc/base_range()
	return COMPUTER_AP_RANGE

/obj/structure/data_access_point/data_radio_range(obj/item/computer_module/network_card/card)
	return working() ? base_range() : 0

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
		to_chat(user, "It is not working: [not_working_text()]")
		return
	var/datum/data_network/N = data_radio_network()
	if (!N)
		to_chat(user, "Its network is too large to work out: split it with fewer cable segments.")
		return
	var/count = 0
	for (var/obj/structure/modular_computer/M in computer_wireless_members(N))
		if (M.wireless_link() == src)
			count++
	to_chat(user, "It reaches [base_range()] tiles in the open and serves [count] of [data_radio_clients()] wireless machines. Walls, shut doors and floors between storeys shorten its reach; rock stops it.")
	var/turf/T = get_turf(user)
	if (T && T.z == z)
		var/signal = computer_wireless_signal(src, T, storey_of_own(user), base_range())
		to_chat(user, signal < 0 ? "Where you stand, its signal does not reach." : "Where you stand, its signal is [computer_wireless_strength_word(signal, base_range())].")

/// Returns what to do to make this access point work.
/obj/structure/data_access_point/proc/not_working_text()
	return "fasten it on data cable and power it."

/obj/structure/data_access_point/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	return ..()

// --- Mesh access point (2026) ------------------------------------------------------

// Reaches further and serves more machines. Off cable it still works if it can
// hear, within COMPUTER_MESH_HOPS mesh points, one that stands on cable: it
// then carries that one's network.
/obj/structure/data_access_point/mesh
	name = "mesh access point"
	desc = "A powered disc with hidden aerials. On data cable it works like any access point; off cable it carries the network of a cabled mesh point it can hear, through others like it."
	icon = 'icons/obj/network_routing.dmi'
	icon_state = "mesh_ap_off"

/obj/structure/data_access_point/mesh/update_icon()
	icon_state = working() ? "mesh_ap" : "mesh_ap_off"

/obj/structure/data_access_point/mesh/base_range()
	return COMPUTER_MESH_RANGE

/obj/structure/data_access_point/mesh/data_radio_clients()
	return COMPUTER_MESH_CLIENTS

/obj/structure/data_access_point/mesh/working()
	return anchored && draw_cable_power() && (civ_data_lan_under(src) || mesh_root())

/obj/structure/data_access_point/mesh/not_working_text()
	return "fasten it, power it and put it on data cable or within hearing of a cabled mesh point."

/obj/structure/data_access_point/mesh/data_radio_network()
	if (civ_data_lan_under(src))
		return ..()
	var/obj/structure/data_access_point/mesh/root = mesh_root()
	return root ? root.data_radio_network() : null

/// Returns the nearest powered mesh point on data cable this one hears through other mesh points, or null.
/obj/structure/data_access_point/mesh/proc/mesh_root()
	if (!anchored)
		return null
	var/list/seen = list(src)
	var/list/frontier = list(src)
	for (var/hop = 1 to COMPUTER_MESH_HOPS)
		var/list/next = list()
		for (var/obj/structure/data_access_point/mesh/from in frontier)
			var/turf/from_turf = get_turf(from)
			for (var/obj/structure/data_access_point/mesh/M in computer_lan_table("radios"))
				if (QDELETED(M) || (M in seen) || !M.anchored || M.z != from.z || !M.draw_cable_power())
					continue
				if (computer_wireless_signal(M, from_turf, storey_of_own(from), COMPUTER_MESH_RANGE) < 0)
					continue
				if (civ_data_lan_under(M))
					return M
				seen += M
				next += M
		if (!next.len)
			return null
		frontier = next
	return null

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
	if (!card.cellular || !civ_data_lan_under(src))
		return 0
	return maxrange

/obj/structure/cell_tower/data_radio_clients()
	return 40

// A tower stands over the rooftops: only floors below the ground cost its signal.
/obj/structure/cell_tower/data_radio_floor_cost(storey)
	return storey < 0 ? COMPUTER_SIGNAL_FLOOR : 0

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
