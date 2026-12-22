// ============================================================
// The international grid: interconnector stations (step 7 of the underwater
// bases plan)
// ------------------------------------------------------------
// An interconnector station is a cable landing station for a subsea cable
// that runs out to the edge of the world, into another land's waters. Two
// lands that each build one, run their subsea cable to the edge and give
// their stations the same link key trade power across it:
//
// - once a minute each station tells the other what its grid can spare and
//   what it lacks (its offer and its want), riding the region's transfer
//   agent on the reserved channel SUBSEA_INTERCONNECTOR_CHANNEL, the same way
//   long-range radio relays talk;
// - the flow each way is the smaller of one side's offer and the other's
//   want, up to the cable's rating. Both stations work out the same figures
//   from the same two messages, so what one land sends the other receives;
// - the receiving station feeds its share into its grid like a generator,
//   and the sending station draws its share from its grid like a load.
//
// A station is ready when it is built, cabled and switched on, keyed, in
// repair, and its subsea cable reaches the edge of the world unbroken. It
// wears while it trades and is repaired with electronics or copper. Nothing
// is stored or replayed: if no word comes from the other land for a few
// minutes, the flow stops.
//
// For the computers thread's data interconnector: interconnector_ready() and
// interconnector_peer() (the other land's region id, or null), with live
// stations in the lazy registry subsea_interconnectors.
// ============================================================

#define INTERCONNECTOR_RATING 300
#define INTERCONNECTOR_SEND_INTERVAL (60 SECONDS)
#define INTERCONNECTOR_PEER_TTL (3 MINUTES)
// Subsea cable within this many tiles of the world's edge reaches it.
#define INTERCONNECTOR_EDGE_REACH 2
#define INTERCONNECTOR_WEAR_INTERVAL (10 MINUTES)
#define INTERCONNECTOR_REPAIR_ELECTRONICS 25
#define INTERCONNECTOR_REPAIR_COPPER 10
#define INTERCONNECTOR_QUEUE_LIMIT 50

// Built interconnector stations. Lazy: null until the first is built.
var/global/list/subsea_interconnectors

/obj/structure/civ_generator/interconnector
	name = "interconnector station"
	desc = "A shore station for a subsea cable run to the edge of the world, into another land's waters. Keyed to the same link as a station there, it trades the power each grid can spare."
	icon = 'icons/obj/computers.dmi'
	icon_state = "power_screen"
	power_current = POWER_FOLLOW // it trades whatever its grid carries
	not_movable = TRUE
	flammable = FALSE
	// Shared with a station in the other land: 1 to 16 of a-z, 0-9, - and _.
	var/link_key = ""
	var/condition = 100
	var/tmp/peer_source = null
	var/tmp/peer_offer = 0
	var/tmp/peer_want = 0
	var/tmp/peer_at = -1
	// What this grid could spare and what it lacked at the last exchange.
	var/tmp/offer = 0
	var/tmp/want = 0
	// The settled flows: fed into this grid, and drawn from it for the other land.
	var/tmp/import = 0
	var/tmp/export = 0
	var/tmp/exporting = FALSE
	var/tmp/reaches_edge = FALSE
	var/tmp/next_exchange = 0
	var/tmp/wear_due = 0

/obj/structure/civ_generator/interconnector/New()
	..()
	LAZYINITLIST(subsea_interconnectors)
	subsea_interconnectors |= src
	cable_landing_join(loc, src)

// One built on another storey only knows its storey now, after New().
/obj/structure/civ_generator/interconnector/on_runtime_spawn()
	..()
	cable_landing_join(loc, src)

/obj/structure/civ_generator/interconnector/Destroy()
	if (subsea_interconnectors)
		subsea_interconnectors -= src
	return ..()

/obj/structure/civ_generator/interconnector/after_load()
	. = ..()
	LAZYINITLIST(subsea_interconnectors)
	subsea_interconnectors |= src
	cable_landing_join(loc, src)

/obj/structure/civ_generator/interconnector/map_cable_attach(obj/structure/cable/C)
	cable_landing_join(loc, src)

/obj/structure/civ_generator/interconnector/rated_output()
	return import

// TRUE when this station can trade: built, cabled, switched on, keyed, in
// repair, and its subsea cable reaching the edge of the world.
/// Returns TRUE when the interconnector is on, powered, in good condition, keyed, reaches the edge and the age allows it.
/obj/structure/civ_generator/interconnector/proc/interconnector_ready()
	return enabled && connected() && condition > 0 && civ_relay_key_valid(link_key) && reaches_edge && map && map.ordinal_age >= min_age

// The other land's region id while its station keeps in touch, else null.
/// Returns the recent peer source on the same key, or null when not ready or stale.
/obj/structure/civ_generator/interconnector/proc/interconnector_peer()
	if (!interconnector_ready() || !peer_source || peer_at < 0 || world.time - peer_at > INTERCONNECTOR_PEER_TTL)
		return null
	return peer_source

/// Surveys the cable run and records whether it reaches the world edge. Returns the survey.
/obj/structure/civ_generator/interconnector/proc/survey_edge()
	var/list/S = cable_landing_survey(loc, INTERCONNECTOR_EDGE_REACH, src)
	reaches_edge = S["edge"] ? TRUE : FALSE
	return S

/obj/structure/civ_generator/interconnector/settle_generation()
	if (world.time >= next_exchange)
		next_exchange = world.time + INTERCONNECTOR_SEND_INTERVAL
		exchange()
	..()
	// The other land's share is drawn from this grid like any load.
	powerneeded = (export > 0 && interconnector_ready()) ? export : 0
	exporting = draw_cable_power()

// Once a minute: measure this grid, send the offer, settle both flows.
/// Works out the power this station offers and wants from its grid. Returns FALSE when not ready.
/obj/structure/civ_generator/interconnector/proc/exchange()
	survey_edge()
	if (!interconnector_ready())
		offer = 0
		want = 0
		import = 0
		export = 0
		return FALSE
	var/obj/structure/cable/C = powersource
	C.rebuild_supply()
	// The grid without this station's own trade in it.
	var/supply = max(0, C.powerflow - import)
	// Loads the grid had to turn away count too, but not this station's own.
	var/turned_away = C.grid_shortage(world.time)
	if (C.grid_denials && isnum(C.grid_denials[src]))
		turned_away -= C.grid_denials[src]
	var/own = C.power_consumers[src]
	var/demand = max(0, C.currentflow - (isnum(own) ? own : 0) + max(0, turned_away))
	offer = clamp(round(supply - demand), 0, INTERCONNECTOR_RATING)
	want = clamp(round(demand - supply), 0, INTERCONNECTOR_RATING)
	send_offer()
	settle_flows()
	if (world.time >= wear_due)
		wear_due = world.time + INTERCONNECTOR_WEAR_INTERVAL
		if (import > 0 || export > 0)
			condition = max(0, condition - 1)
	return TRUE

/// Queues a relay message offering and requesting power to peers on the link key.
/obj/structure/civ_generator/interconnector/proc/send_offer()
	LAZYINITLIST(civ_relay_outbound_queue)
	civ_relay_outbound_queue += list(list(
		"key" = link_key,
		"frequency" = SUBSEA_INTERCONNECTOR_CHANNEL,
		"name" = copytext(name, 1, 33),
		"message" = "[offer]\t[want]",
		"language" = "-",
		"verb" = "offers",
		"relay" = "interconnector",
		"condition" = clamp(round(condition), 0, 100),
		"ckey" = "-"))
	if (civ_relay_outbound_queue.len > INTERCONNECTOR_QUEUE_LIMIT)
		civ_relay_outbound_queue.Cut(1, 2)

// Both lands settle from the same two offers: each way, the smaller of one
// side's offer and the other's want, never past the cable's rating.
/// Sets the imported and exported power from the peer's offer and want.
/obj/structure/civ_generator/interconnector/proc/settle_flows()
	if (!interconnector_peer())
		import = 0
		export = 0
		return
	import = clamp(min(peer_offer, want), 0, INTERCONNECTOR_RATING)
	export = clamp(min(offer, peer_want), 0, INTERCONNECTOR_RATING)

// An offer from the other land's station (radio_relay.dm). Returns TRUE when
// a station here shares its key.
/// Handles an interconnector message envelope arriving from source. Returns FALSE when it cannot be used.
/proc/subsea_interconnector_receive(list/envelope, source)
	if (!subsea_interconnectors || !islist(envelope))
		return FALSE
	var/list/parts = splittext("[envelope["message"]]", "\t")
	if (parts.len != 2)
		return FALSE
	var/their_offer = text2num(parts[1])
	var/their_want = text2num(parts[2])
	if (!isnum(their_offer) || !isnum(their_want))
		return FALSE
	. = FALSE
	for (var/obj/structure/civ_generator/interconnector/I in subsea_interconnectors)
		if (QDELETED(I) || I.link_key != envelope["key"])
			continue
		I.peer_source = source
		I.peer_offer = clamp(round(their_offer), 0, INTERCONNECTOR_RATING)
		I.peer_want = clamp(round(their_want), 0, INTERCONNECTOR_RATING)
		I.peer_at = world.time
		. = TRUE

// Mail from another land over the subsea cable (radio_relay.dm): filed
// through the region uplinks beside a ready station on the same key.
/// Handles an interconnector data envelope arriving from region_name. Returns FALSE when it cannot be used.
/proc/subsea_interconnector_data_receive(list/envelope, region_name)
	if (!subsea_interconnectors || !islist(envelope))
		return FALSE
	var/list/uplinks = list()
	for (var/obj/structure/civ_generator/interconnector/I in subsea_interconnectors)
		if (QDELETED(I) || I.link_key != envelope["key"] || !I.interconnector_ready())
			continue
		for (var/obj/structure/data_uplink/U in range(1, I))
			if (U.powered())
				uplinks |= U
	return uplinks.len ? computer_uplink_deliver(uplinks, envelope, region_name) : FALSE

// TRUE while a station here is keyed and switched on: the radio process then
// reads the agent's inbox even with no relay on the air (radio_relay.dm).
/// Returns TRUE when at least one interconnector is enabled and has a link key set.
/proc/subsea_interconnector_listening()
	for (var/obj/structure/civ_generator/interconnector/I in subsea_interconnectors)
		if (!QDELETED(I) && I.enabled && length(I.link_key))
			return TRUE
	return FALSE

/// Returns the status board text: link key, condition, cable run, breaks and trading state.
/obj/structure/civ_generator/interconnector/proc/board_text()
	var/list/S = survey_edge()
	var/list/lines = list()
	lines += "Link key: [length(link_key) ? link_key : "none"]. Condition: [condition]%. [enabled ? "Switched on" : "Switched off"]."
	lines += "Cable on the run: [S["tiles"]] tiles, [S["subsea"]] of them subsea cable. [reaches_edge ? "It reaches the edge of the world." : "It does not reach the edge of the world: lay subsea cable out to it."]"
	var/list/breaks = S["breaks"]
	if (breaks.len)
		lines += "[breaks.len] break\s on the run. A diver mends a cut with subsea cable."
	var/peer = interconnector_peer()
	if (!peer)
		lines += interconnector_ready() ? "No word from a station in another land on this key." : "Not trading."
	else
		var/list/info = shard_group && shard_group.peers ? shard_group.peers[peer] : null
		var/land = islist(info) && info["name"] ? info["name"] : peer
		lines += "Linked to [land]. This grid offers [power_text(offer)] and wants [power_text(want)]; [land] offers [power_text(peer_offer)] and wants [power_text(peer_want)]."
		lines += "Flowing in: [power_text(import)]. Flowing out: [power_text(export)][export && !exporting ? " (this grid cannot carry it)" : ""]."
	return jointext(lines, "\n")

/obj/structure/civ_generator/interconnector/examine(mob/user)
	..()
	if (within_reach(user, src))
		to_chat(user, board_text())

/obj/structure/civ_generator/interconnector/attack_hand(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !within_reach(H, src))
		return
	var/choice = player_input(H, board_text(), name, null, "anything", list(enabled ? "Switch off" : "Switch on", "Link key", "Cancel"), FALSE)
	if (!H || H.stat != CONSCIOUS || !within_reach(H, src) || !H.can_use_hands())
		return
	if (choice == "Switch on" || choice == "Switch off")
		if (choice == "Switch on" && (!registered || !connected()))
			to_chat(H, SPAN_WARNING("Fasten it and run a cable into it first."))
			return
		if (choice == "Switch off")
			stop_generation()
			import = 0
			export = 0
		else
			enabled = TRUE
			next_exchange = 0
		powersource?.rebuild_supply()
		to_chat(H, "You switch [src] [enabled ? "on" : "off"].")
	else if (choice == "Link key")
		var/value = player_input(H, "Link key: 1 to 16 lowercase letters, digits, - or _. Only stations with the same key trade power.", name, link_key, "text", null, TRUE)
		if (isnull(value) || !H || !within_reach(H, src) || H.stat != CONSCIOUS || !H.can_use_hands())
			return
		value = lowertext(trim(value))
		if (!length(value))
			link_key = ""
			to_chat(H, "[src] is unkeyed.")
		else if (civ_relay_key_valid(value))
			link_key = value
			peer_source = null
			peer_at = -1
			to_chat(H, "[src] is keyed to <b>[link_key]</b>.")
		else
			to_chat(H, SPAN_WARNING("A key is 1 to 16 lowercase letters, digits, - or _."))

/obj/structure/civ_generator/interconnector/attackby(obj/item/W, mob/living/human/H)
	var/restore = 0
	if (istype(W, /obj/item/stack/material/electronics))
		restore = INTERCONNECTOR_REPAIR_ELECTRONICS
	else if (istype(W, /obj/item/stack/material/copper))
		restore = INTERCONNECTOR_REPAIR_COPPER
	if (restore)
		if (!istype(H) || !within_reach(H, src))
			return
		if (condition >= 100)
			to_chat(H, "[src] is in good repair.")
			return
		var/obj/item/stack/S = W
		if (!do_after(H, 5 SECONDS, src) || QDELETED(S) || !S.use(1))
			return
		condition = min(100, condition + restore)
		to_chat(H, SPAN_NOTICE("You repair [src]. Condition: [condition]%."))
		return
	if (istype(W, /obj/item/stack/cable_coil) && powersource)
		// More cable into the station: it joins the cable already there.
		var/obj/item/stack/cable_coil/CC = W
		if (CC.place_turf(get_turf(src), H, turn(get_dir(H, src), 180)))
			cable_landing_join(loc, src)
			to_chat(H, SPAN_NOTICE("You run the cable into the station."))
		return
	. = ..()
	if (istype(W, /obj/item/stack/cable_coil))
		cable_landing_join(loc, src)

#undef INTERCONNECTOR_RATING
#undef INTERCONNECTOR_SEND_INTERVAL
#undef INTERCONNECTOR_PEER_TTL
#undef INTERCONNECTOR_EDGE_REACH
#undef INTERCONNECTOR_WEAR_INTERVAL
#undef INTERCONNECTOR_REPAIR_ELECTRONICS
#undef INTERCONNECTOR_REPAIR_COPPER
#undef INTERCONNECTOR_QUEUE_LIMIT
