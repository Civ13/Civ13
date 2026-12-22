// Wired LAN for modular computers (phase 3 of the modern computers plan).
// The physical layer is the land, sealed and seabed data cable from
// physical_data_lan.dm. A network is whatever cable players have joined:
// computed once when someone first uses it after a change and cached on every
// segment, so a message costs a lookup, not a graph walk. Laying, cutting,
// wrenching or loading cable, and fastening, fitting or removing a machine,
// bump one revision number; the next use rebuilds.
//
// Two machines share a bare cable. Three or more need a network switch: the
// network carries as many machines as its powered switches have ports.
// Each network card has a saved hostname; the short numeric address is the
// machine's place on its network, ordered by position so it never depends on
// which cable a rebuild started from.
//
// Nothing ticks. Mail and board posts are saved records on the server's
// drive, so whoever takes the drive takes the data; chat is runtime only.

// One runtime-only global (the global initialiser is at its size limit):
// "revision" is bumped by computer_lan_changed(); "sends" maps a key to the
// world.time of its last send and "posts" to its board posts this hour.
var/global/list/computer_lan_state = null

/// Marks the LAN state as changed by bumping its revision.
/proc/computer_lan_changed()
	LAZYINITLIST(computer_lan_state)
	computer_lan_state["revision"] = computer_lan_revision() + 1

/// Returns the current LAN revision number.
/proc/computer_lan_revision()
	return computer_lan_state && computer_lan_state["revision"] ? computer_lan_state["revision"] : 0

/// Returns the named table of the LAN state, creating it when missing.
/proc/computer_lan_table(name)
	LAZYINITLIST(computer_lan_state)
	var/list/L = computer_lan_state[name]
	if (!L)
		L = list()
		computer_lan_state[name] = L
	return L

/obj/structure/data_lan_cable/var/tmp/datum/data_network/lan_network = null

/datum/data_network
	var/revision = 0
	var/list/segments = null
	// Machines with a network card, in address order.
	var/list/hosts = null
	var/list/switches = null
	// Routers with either side on this network (router.dm).
	var/list/routers = null
	// Smart hubs standing on this network's cable (wireless.dm).
	var/list/hubs = null
	// Modems standing on this network's cable (modem.dm).
	var/list/modems = null
	// Region uplinks standing on this network's cable (uplink.dm).
	var/list/uplinks = null
	// Satellite data dishes standing on this network's cable (satellite_data.dm).
	var/list/dishes = null
	// Copper (not fibre) cable segments: a long copper run needs a repeater.
	var/copper = 0

// Machines the network can carry: two on bare cable, else the powered ports.
/// Returns the number of hosts this network's working switches can serve.
/datum/data_network/proc/capacity()
	var/ports = 0
	for (var/obj/structure/data_switch/W in switches)
		if (!QDELETED(W) && W.working())
			ports += W.ports
	return max(COMPUTER_LAN_FREE_HOSTS, ports)

// Whether anything here can carry traffic to another network.
/// Returns TRUE when this network has a router, modem or dish bridging it elsewhere.
/datum/data_network/proc/has_bridges()
	return routers.len || modems.len || dishes.len

/// Returns TRUE when this network has more hosts than its capacity, or its copper run has faded.
/datum/data_network/proc/overloaded()
	return hosts.len > capacity() || faded()

// Copper loses the signal over a long run: past COMPUTER_COPPER_RUN segments a
// powered switch or router on the network must repeat it. Fibre carries the
// whole network without one.
/// Returns TRUE when the network's copper run is too long for its signal with no repeater.
/datum/data_network/proc/faded()
	if (copper <= COMPUTER_COPPER_RUN)
		return FALSE
	for (var/obj/structure/data_switch/W in switches)
		if (!QDELETED(W) && W.working())
			return FALSE
	for (var/obj/structure/data_router/R in routers)
		if (!QDELETED(R) && R.working())
			return FALSE
	return TRUE

/// Returns text saying why the network carries no traffic, or an empty string.
/datum/data_network/proc/fault_text()
	if (faded())
		return "The signal fades over [copper] copper cable segments. Add a powered network switch to repeat it, or lay fibre."
	if (hosts.len > capacity())
		return "The network has [hosts.len] computers but room for [capacity()]. Add a powered network switch."
	return ""

// Cabled machines, then the wireless ones its access points and cell towers
// serve right now (wireless.dm). Worked out on each use: phones move.
/// Returns this network's hosts plus its wireless members.
/datum/data_network/proc/members()
	return hosts + computer_wireless_members(src)

// The cached network under a cable segment, rebuilt when anything changed.
// Null when the cable is unusable or the network is past the rebuild cap.
/// Returns the data network that LAN cable C belongs to, rebuilding it when needed, or null.
/proc/computer_lan_network(obj/structure/data_lan_cable/C)
	if (!C || !C.valid_segment())
		return null
	var/revision = computer_lan_revision()
	var/datum/data_network/N = C.lan_network
	if (N && N.revision == revision)
		return N
	var/list/component = civ_data_lan_component(C, COMPUTER_LAN_MAX_SEGMENTS)
	if (!component)
		C.lan_network = null
		return null
	N = new
	N.revision = revision
	N.segments = component
	N.hosts = list()
	N.switches = list()
	N.routers = list()
	N.hubs = list()
	N.modems = list()
	N.uplinks = list()
	N.dishes = list()
	var/list/keys = list()
	for (var/obj/structure/data_lan_cable/S in component)
		S.lan_network = N
		if (!istype(S, /obj/structure/data_lan_cable/fibre))
			N.copper++
		for (var/obj/structure/modular_computer/M in S.loc) // any storey: the storey is checked below
			var/obj/item/computer_module/network_card/card = M.network_card()
			if (M.anchored && M.storey_fitting == S.storey_fitting && card && !card.wireless)
				N.hosts += M
				keys += (M.z * 1000000) + (M.y * 1000) + M.x
		for (var/obj/structure/data_switch/W in S.loc) // any storey: the storey is checked below
			if (W.anchored && W.storey_fitting == S.storey_fitting)
				N.switches += W
		for (var/obj/structure/data_router/R in S.loc) // any storey: the storey is checked below
			if (R.anchored && R.storey_fitting == S.storey_fitting)
				N.routers |= R
		for (var/obj/structure/smart_hub/H in S.loc) // any storey: the storey is checked below
			if (H.anchored && H.storey_fitting == S.storey_fitting)
				N.hubs += H
		for (var/obj/structure/data_modem/D in S.loc) // any storey: the storey is checked below
			if (D.anchored && D.storey_fitting == S.storey_fitting)
				N.modems += D
		for (var/obj/structure/data_uplink/U in S.loc) // any storey: the storey is checked below
			if (U.anchored && U.storey_fitting == S.storey_fitting)
				N.uplinks += U
		for (var/obj/structure/data_dish/D in S.loc) // any storey: the storey is checked below
			if (D.anchored && D.storey_fitting == S.storey_fitting)
				N.dishes += D
		// Microwave link dishes bridge like satellite dishes (microwave.dm).
		for (var/obj/structure/data_microwave/D in S.loc) // any storey: the storey is checked below
			if (D.anchored && D.storey_fitting == S.storey_fitting)
				N.dishes += D
		for (var/side in list(NORTH, SOUTH, EAST, WEST))
			for (var/obj/structure/data_router/R in get_step(S, side)) // any storey: the storey is checked below
				if (R.anchored && R.storey_fitting == S.storey_fitting && get_step(R, R.dir) == S.loc)
					N.routers |= R
	// Insertion sort by position: addresses stay put across rebuilds.
	for (var/i = 2 to N.hosts.len)
		var/j = i
		while (j > 1 && keys[j - 1] > keys[j])
			keys.Swap(j - 1, j)
			N.hosts.Swap(j - 1, j)
			j--
	return N

// The network under a tile's data cable, or null.
/// Returns the data network of the LAN cable on turf T, or null.
/proc/computer_lan_network_at(turf/T, storey = null)
	// With a storey, only the cable of that storey (multiz/storey_data_lan.dm).
	return isturf(T) ? computer_lan_network(civ_data_lan_at(T, storey)) : null

/// Returns name cleaned up for use as a computer host name.
/proc/computer_clean_hostname(name)
	name = uppertext(sanitize(copytext("[name]", 1, COMPUTER_HOSTNAME_MAX * 2)))
	var/clean = ""
	for (var/i = 1 to length(name))
		var/c = copytext(name, i, i + 1)
		if (findtext("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-", c))
			clean += c
	return copytext(clean, 1, COMPUTER_HOSTNAME_MAX + 1)

// Text a player typed for a record: sanitised, filtered, no tabs, capped.
/// Returns text cleaned and shortened to max_length for use on the computer network.
/proc/computer_clean_text(text, max_length)
	text = replacetext(replacetext("[text]", "\t", " "), ascii2text(13), "")
	return trim(sanitize(apply_dictionary_replacements(text), max_length))

// --- The wired network card ------------------------------------------------

/obj/item/computer_module/network_card
	name = "network interface card"
	desc = "A board with a data cable socket. Fitted to a computer standing on data cable, it joins that cable's network."
	icon_state = "card_red"
	slot = COMPUTER_SLOT_NET
	capabilities = list(COMPUTER_CAP_NET)
	var/hostname = ""
	// A wireless card joins an access point's network (wireless.dm), not the cable.
	var/wireless = FALSE
	// A cellular card also reaches cell towers.
	var/cellular = FALSE

// A random hostname is first-spawn work: a load restores the saved one, and a
// fresh roll in New() would replace it on every load (restore_contract.dm).
/obj/item/computer_module/network_card/on_runtime_spawn()
	..()
	if (!hostname)
		hostname = "HOST[rand(100, 999)]"

/obj/item/computer_module/network_card/detail_text()
	return "hostname [hostname]"

/obj/item/computer_module/network_card/examine(mob/user)
	..()
	to_chat(user, "Its hostname is [hostname].")

// --- Network switch ------------------------------------------------------------

/obj/structure/data_switch
	name = "network switch"
	desc = "A powered box of data ports. Stand it on data cable and drag a power cable to it: each port lets one more computer share the network."
	icon = 'icons/obj/machines/servers.dmi'
	icon_state = "hub_off"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 1
	var/ports = 8

/obj/structure/data_switch/New()
	..()
	computer_lan_changed()

/obj/structure/data_switch/Destroy()
	computer_lan_changed()
	return ..()

/obj/structure/data_switch/after_load()
	. = ..()
	computer_lan_changed()
	update_icon()

/obj/structure/data_switch/anchor_toggled()
	computer_lan_changed()
	update_icon()

/// Returns TRUE when the switch is fastened on data cable and powered.
/obj/structure/data_switch/proc/working()
	return anchored && civ_data_lan_under(src) && draw_cable_power()

/obj/structure/data_switch/update_icon()
	icon_state = working() ? "hub" : "hub_off"

/obj/structure/data_switch/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/data_switch/attack_hand(mob/user)
	update_icon()
	examine(user)

/obj/structure/data_switch/examine(mob/user)
	..()
	var/obj/structure/data_lan_cable/C = civ_data_lan_under(src)
	if (!C)
		to_chat(user, "It is not standing on data cable.")
		return
	if (!working())
		to_chat(user, "It is not working: it needs to be fastened down and powered.")
		return
	var/datum/data_network/N = computer_lan_network(C)
	if (!N)
		to_chat(user, "Its network is too large to work out: split it with fewer cable segments.")
		return
	to_chat(user, "Its network has [N.hosts.len] computer\s and room for [N.capacity()].")

/obj/structure/data_switch/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	return ..()

// --- Rate limits and logs -------------------------------------------------------

// "" when key may send now; records the send. Board posts also count per hour.
/// Returns text explaining why key cannot send now, or null when it can.
/proc/computer_send_refusal(key, post = FALSE)
	if (!key)
		return "Nobody is signed in to send that."
	var/list/sends = computer_lan_table("sends")
	var/last = sends[key]
	if (isnum(last) && world.time < last + COMPUTER_SEND_DELAY)
		return "Wait a moment before sending again."
	if (post)
		var/list/posts = computer_lan_table("posts")
		var/list/times = posts[key]
		if (!times)
			times = list()
			posts[key] = times
		while (times.len && times[1] < world.time - (1 HOURS))
			times.Cut(1, 2)
		if (times.len >= COMPUTER_POSTS_PER_HOUR)
			return "You have posted too much this hour."
		times += world.time
	sends[key] = world.time
	return ""

/// Writes a computer network entry for key to the game log.
/proc/computer_log(key, text)
	log_game("COMPUTER: [key] [text]")
