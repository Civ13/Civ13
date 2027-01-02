var/global/list/cable_colors = list(
	"yellow" = "#ffff00",
	"green" = "#00aa00",
	"blue" = "#1919c8",
	"pink" = "#ff3cc8",
	"orange" = "#ff8000",
	"cyan" = "#00ffff",
	"white" = "#ffffff",
	"red" = "#ff0000"
	)

///////////////////////////////
//CABLE STRUCTURE
///////////////////////////////


////////////////////////////////
// Definitions
////////////////////////////////

/* Cable directions (d1 and d2)


  9   1   5
	\ | /
  8 - 0 - 4
	/ | \
  10  2   6

If d1 = 0 and d2 = 0, there's no cable
If d1 = 0 and d2 = dir, it's a O-X cable, getting from the center of the tile to dir (knot cable)
If d1 = dir1 and d2 = dir2, it's a full X-X cable, getting from dir1 to dir2
By design, d1 is the smallest direction and d2 is the highest
*/

/obj/structure/cable
	name = "power cable"
	desc = "A flexible, superconducting insulated cable for power transfer."
	icon = 'icons/obj/machines/cables.dmi'
	icon_state = "horizontal" // or "vertical", or a corner such as "1-4" (cable_shapes.dm)
	layer = 1.95
	anchored = TRUE
	var/d1 = 0   // cable direction 1 (see above); a corner's first end
	var/d2 = 1   // cable direction 2 (see above); a corner's second end
	var/list/connections = list()
	not_movable = FALSE
	not_disassemblable = FALSE
	crushable = FALSE
	var/cable_color = "red"
	color = "#ff0000"
	var/usesound = 'sound/items/Wirecutter.ogg'
	var/powerflow = 0 //maximum powerflow in the network (total maxpower of all engines connected)
	var/list/power_consumers = list() // consumer => reserved demand
	var/currentflow = 0 //reserved demand in this connected component
	var/tilepos = "under"
	var/tiledir = "horizontal" // "horizontal", "vertical" or "corner" (cable_shapes.dm)
	LAZY_VAR(/obj/structure/vehicleparts/frame, wiring_frame)

/obj/structure/cable/verb/hiding()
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
		if (storey_fitting)
			storey_fitting_show()
		else
			layer = MOB_LAYER - 0.1
		return

/obj/structure/cable/storey_fitting_show()
	..()
	if (tilepos == "under")
		layer = 1.95

/obj/structure/cable/yellow
	cable_color = "yellow"
	color = "#ffff00"

/obj/structure/cable/green
	cable_color = "green"
	color = "#00aa00"

/obj/structure/cable/blue
	cable_color = "blue"
	color = "#1919c8"

/obj/structure/cable/pink
	cable_color = "pink"
	color = "#ff3cc8"

/obj/structure/cable/orange
	cable_color = "orange"
	color = "#ff8000"

/obj/structure/cable/cyan
	cable_color = "cyan"
	color = "#00ffff"

/obj/structure/cable/white
	cable_color = "white"
	color = "#ffffff"

/// Returns TRUE for ordinary cable types that can be rebuilt during a crossing.
/proc/wire_crossing_cable_path(path)
	return path in list(/obj/structure/cable, /obj/structure/cable/yellow, /obj/structure/cable/green, /obj/structure/cable/blue, /obj/structure/cable/pink, /obj/structure/cable/orange, /obj/structure/cable/cyan, /obj/structure/cable/white)

// the power cable object
/obj/structure/cable/New()
	..()

	if (!cable_color)
		cable_color = pick(cable_colors)

	update_icon()

/obj/structure/cable/Destroy()					// called when a cable is deleted
	if (!isemptylist(connections))
		disconnect()
	return ..()									// then go ahead and delete the cable

/obj/structure/cable/Del()
	disconnect()
	..()

/obj/structure/cable/examine(mob/user)
	. = ..()
	rebuild_supply()
	to_chat(user, "Supply capacity: [power_text(powerflow)]. Reserved demand: [power_text(currentflow)]. Connected cables: [component_size].")
	grid_current_examine(user)
	grid_voltage_examine(user)
	grid_rating_examine(user)
	grid_frequency_examine(user)
	if (cable_shorted(src))
		to_chat(user, "<span class='warning'>Bare cable on the open seabed shorts out in the sea and carries nothing. Lay subsea cable here.</span>")

// FALSE while the cable carries nothing (subsea_cable.dm).
/// Returns TRUE when the cable is not shorted out and so carries power.
/obj/structure/cable/proc/conducts()
	// Loose cable on the ground or above it is never in open water.
	if (!wiring_frame && storey_fitting >= 0)
		return !protection_open
	return (!wiring_frame || mounted_axis()) && !cable_shorted(src) && !protection_open


///////////////////////////////////
// General procedures
///////////////////////////////////

/obj/structure/cable/update_icon()
	icon_state = tiledir == "corner" ? "[d1]-[d2]" : tiledir

// A machine attached from the next tile gets a visible lead: the cable's own
// half-span art pointing at it, and the matching half drawn on the machine's
// tile (an offset overlay, so the cable owns both and clears both). Machines on
// the cable's tile, and machines a power point serves, need none. Only
// recorded attachments draw one.
/// Redraws the leads from this cable to machines attached from neighbouring tiles.
/obj/structure/cable/proc/update_power_leads()
	var/dirs = 0
	if (!QDELETED(src) && isturf(loc))
		for (var/obj/O in connections)
			if (power_lead_to(O))
				dirs |= 1 << get_dir(src, O)
	if (dirs == power_lead_dirs)
		return
	power_lead_dirs = dirs
	if (power_lead_images)
		overlays -= power_lead_images
		power_lead_images = null
	for (var/d in alldirs)
		if (!(dirs & (1 << d)))
			continue
		var/image/I = image(icon, "0-[d]")
		I.mouse_opacity = 0
		var/image/far = image(icon, "0-[turn(d, 180)]")
		far.mouse_opacity = 0
		far.pixel_x = step_offset_x(d)
		far.pixel_y = step_offset_y(d)
		if (!power_lead_images)
			power_lead_images = list()
		power_lead_images += I
		power_lead_images += far
	if (power_lead_images)
		overlays += power_lead_images

/// Returns TRUE when O is attached to this cable from a neighbouring tile.
/obj/structure/cable/proc/power_lead_to(obj/O)
	return !QDELETED(O) && !istype(O, /obj/structure/cable) && O.powersource == src && !O.power_point && isturf(O.loc) && O.loc != loc && O.z == z && get_dist(src, O) == 1

// A restored world must not depend on the saved links between cables: Gaia
// came back from a save with every cable joined to nothing, so power never got
// past the tile under a generator. Every level entry is placed before
// after_load runs, and linking is symmetric, so each end finds its neighbour
// again the way map-placed wiring does (cable_shapes.dm).
/obj/structure/cable/after_load()
	..()
	link_end_neighbors(notify = FALSE)
	update_power_leads()

// Items usable on a cable :
//   - knife : cut it duh !
//   - Cable coil : merge cables
//   - Multitool : get the power currently passing through the cable
//
/obj/structure/cable/attackby(obj/item/W, mob/user, params)
	if(is_tool(W, TOOL_WIRECUTTER))
		var/mob/living/human/H = user
		if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.item_is_in_hands(W) || H.z != z || !within_reach(H, src) || !isturf(loc))
			return
		user.visible_message("[user] cuts the cable.", "<span class='notice'>You cut the cable.</span>")
		playsound(loc, usesound, 100, FALSE)
		var/coil_type = cable_coil_type(cable_color)
		var/obj/item/stack/cable_coil/salvage = new coil_type(loc)
		salvage.amount = 1
		salvage.cable_color = cable_color
		salvage.color = color
		salvage.update_icon()
		qdel(src)
		return
/*
	else if(W.tool_behaviour == TOOL_MULTITOOL)
		if(powernet && (powernet.avail > 0))		// is it powered?
			to_chat(user, "<span class='danger'>Total power: [DisplayPower(powernet.avail)]\nLoad: [DisplayPower(powernet.load)]\nExcess power: [DisplayPower(surplus())]</span>")
		else
			to_chat(user, "<span class='danger'>The cable is not powered.</span>")
		shock(user, 5, 0.2)
*/
	else
/*		if (connections.len >= 2)
			var/count = 0
			for(var/obj/structure/cable/CBL in connections)
				count+=1
			if (count >= 2)
				to_chat(user, "Too many connections! Use a connector.")
				return
*/
//		handlecable(W, user, params)
		return

//////////////////////////////////////////////
// Network handling helpers
//////////////////////////////////////////////

/// Finds and links matching cables nearby to this cable.
/obj/structure/cable/proc/get_connections()

	if (!isturf(loc))
		return
	var/turf/T
	//get matching cables nearby
	if(d1) //if not a node cable
		T = get_step(src, d1)
		if(T)
			for (var/obj/structure/cable/CB in range(1, src))
				if (cable_color == CB.cable_color && same_wiring_domain(CB))
					if (!(CB in connections))
						connections += CB
	return connections

// Only assembled, unambiguous deck tiles accept new onboard wiring. A
// cable already laid on the ground keeps its world ownership under a vehicle.
/proc/modular_wiring_frame(turf/site)
	var/obj/structure/vehicleparts/frame/mount
	for (var/obj/structure/vehicleparts/frame/F in site)
		if (F.loc != site || QDELETED(F) || !F.axis || QDELETED(F.axis) || !(F in F.axis.components))
			continue
		if (mount)
			return null
		mount = F
	return mount

/obj/structure/cable/proc/mounted_axis()
	if (!wiring_frame || QDELETED(wiring_frame) || wiring_frame.loc != loc)
		return null
	var/obj/structure/vehicleparts/axis/A = wiring_frame.axis
	return A && !QDELETED(A) && (wiring_frame in A.components) ? A : null

// Cables on different storeys of a tile (storey_fittings.dm) never touch:
// only a pair of cable risers joins storeys (cable_risers.dm), so their links
// pass across_storeys.
/obj/structure/cable/proc/same_wiring_domain(obj/structure/cable/other, across_storeys = FALSE)
	// Every traversal asks this of every link: loose cables on one storey need no more.
	if (!wiring_frame && !other.wiring_frame && !aloft_in && !other.aloft_in && storey_fitting == other.storey_fitting)
		return TRUE
	// Cables on the bottom of neighbouring tiles meet where it drops a storey (storey_sea_works.dm).
	if (!across_storeys && storey_of(other) != storey_of(src) && !seabed_storeys_meet(loc, storey_of(src), other.loc, storey_of(other)))
		return FALSE
	return matches_wiring_mount(other.wiring_frame) && (!other.wiring_frame || other.mounted_axis())

/obj/structure/cable/proc/matches_wiring_mount(obj/structure/vehicleparts/frame/mount)
	if (!mount)
		return !wiring_frame
	var/obj/structure/vehicleparts/axis/A = mounted_axis()
	return A && A == mount.axis

/obj/structure/cable/proc/wiring_reaches(obj/device)
	if (!wiring_frame)
		return TRUE
	var/obj/structure/vehicleparts/axis/A = mounted_axis()
	return A && modular_wiring_frame(get_turf(device))?.axis == A

/atom/movable/proc/modular_cargo_on(obj/structure/vehicleparts/frame/F)
	return TRUE

/obj/structure/cable/modular_cargo_on(obj/structure/vehicleparts/frame/F)
	return wiring_frame == F

/obj/item/connector/modular_cargo_on(obj/structure/vehicleparts/frame/F)
	return !anchored || wiring_frame == F

/obj/structure/vehicleparts/frame/proc/detach_deck_wiring(turf/site)
	for (var/obj/item/connector/J in site) // any storey: matched by the frame they are wired to
		if (J.wiring_frame != src)
			continue
		J.disconnect_cables()
		SET_LAZY_ON(J, wiring_frame, null)
		J.anchored = FALSE
	for (var/obj/structure/cable/C in site) // any storey: matched by the frame they are wired to
		if (C.wiring_frame != src)
			continue
		C.disconnect()
		SET_LAZY_ON(C, wiring_frame, null)

// A consumer reaches its cable when it stands on or next to it, or when a
// power point on that cable serves it from further away (power_points.dm).
/obj/var/tmp/obj/power_point = null
// Renewed by a connected, live draw, never by component meters or rebuilds.
/obj/var/tmp/grid_power_request_until = 0

/// Returns TRUE when this power point serves object O. FALSE by default.
/obj/proc/power_point_serves(obj/O)
	return FALSE

/// Returns TRUE when this object can reach cable C to draw power.
/obj/proc/cable_reach(obj/structure/cable/C)
	if (!C || !isturf(loc) || z != C.z || !C.wiring_reaches(src))
		return FALSE
	if (power_point && power_point.powersource == C)
		return power_point.power_point_serves(src)
	// A machine takes power only from a low-voltage cable on its own storey;
	// higher tiers reach it only through a transformer (power_voltage.dm).
	return get_dist(src, C) <= 1 && storey_of(src) == storey_of(C) && C.voltage_tier == POWER_TIER_LV

// Scalar identities contain no cable references. Refresh from the live graph,
// rather than retaining cached topology across disconnects or imports.
var/global/cable_identity_sequence = 0
/obj/structure/cable/var/tmp/grid_serial = 0
/obj/structure/cable/var/tmp/component_id = 0
/obj/structure/cable/var/tmp/component_size = 0
/obj/structure/cable/var/tmp/rebuild_visits = 0
// world.time of the last full traversal that published this cable's totals.
/obj/structure/cable/var/tmp/rebuild_time = -1
// Engines that powered the last traversal, shared by every cable it reached.
/obj/structure/cable/var/tmp/list/rebuild_engines = null
// Engines the last traversal found stopped, shared the same way.
/obj/structure/cable/var/tmp/list/rebuild_idle_engines = null
// Local refusals and the shared component snapshot. Neither reserves power.
/obj/structure/cable/var/tmp/list/grid_denials = null
/obj/structure/cable/var/tmp/list/component_denials = null
// Cables on the level above or below joined through a pair of cable risers
// (cable_risers.dm). Runtime only: risers rebuild it from their positions.
/obj/structure/cable/var/tmp/list/riser_links = null
/obj/structure/cable/var/tmp/list/power_lead_images = null
/obj/structure/cable/var/tmp/power_lead_dirs = 0

/// Returns this cable's grid identity number, assigning one if needed.
/obj/structure/cable/proc/grid_identity()
	if (!grid_serial)
		grid_serial = ++cable_identity_sequence
	return grid_serial

/obj/structure/cable/persistence_runtime_var(key)
	// Leads are redrawn from the restored attachments (update_power_leads).
	if (key in list("overlays", "grid_serial", "component_id", "component_size", "rebuild_visits", "rebuild_time", "rebuild_engines", "rebuild_idle_engines", "riser_links", "grid_wire_loss", "grid_denials", "component_denials", "grid_current", "grid_mixed_idle", "grid_storage_idle", "grid_rating", "grid_overload_since", "protection_open", "grid_frequency", "grid_inertia", "grid_sag_since"))
		return TRUE
	return ..()

// The map joins its cables and shares the power out again by itself.
/obj/structure/cable/persistence_map_rebuilt_var(key)
	return (key in list("connections", "power_consumers", "powered", "powerflow", "currentflow")) || ..()

// So does a power point with every machine in its reach. A machine on a cable
// of its own is wired as its save says.
/obj/persistence_map_rebuilt_var(key)
	if (key == "powersource")
		return power_point && power_point.powersource == powersource
	if (key == "powered")
		return !!powersource
	return ..()

// Track only recent renewals from real consumers, including reservations shed
// by the allocator. The caller removes the reservation independently.
/// Records that consumer was denied amount of power on this grid.
/obj/structure/cable/proc/record_grid_denial(obj/consumer, amount)
	if (amount <= 0 || consumer.grid_power_request_until <= world.time)
		return
	if (!grid_denials)
		grid_denials = list()
	grid_denials[consumer] = amount

// Reads the published set without walking the grid or touching allocations.
// Expired, disabled, disconnected or newly served requests stop counting even
// when no generator next causes a rebuild.
/// Sheds load to cover a grid shortage. Returns the amount shed.
/obj/structure/cable/proc/grid_shortage(now, list/failed)
	var/shed = 0
	for (var/obj/consumer in component_denials)
		var/obj/structure/cable/C = consumer.powersource
		if (!C || !component_id || C.component_id != component_id || consumer.grid_power_request_until <= now)
			continue
		if (!(consumer in C.connections) || !consumer.cable_reach(C) || consumer.smart_power_cut() || C.power_consumers[consumer])
			continue
		var/amount = C.grid_denials ? C.grid_denials[consumer] : 0
		if (amount <= 0)
			continue
		shed += amount
		if (failed && failed.len < 6)
			failed[consumer] = amount
	return shed

//needed as this can, unlike other placements, disconnect cables
/// Disconnects this cable from its neighbours and tries to reconnect those affected.
/obj/structure/cable/proc/disconnect()
	var/list/previous = connections.Copy()
	var/list/auto_retry = null
	if (riser_links)
		for (var/obj/structure/cable/linked in riser_links)
			if (linked.riser_links)
				linked.riser_links -= src
			previous |= linked
		riser_links = null
	connections.Cut()
	power_consumers.Cut()
	grid_denials = null
	component_denials = null
	powered = FALSE
	powerflow = 0
	currentflow = 0
	component_id = 0
	component_size = 0
	for (var/obj/OB in previous)
		if (istype(OB, /obj/structure/cable))
			var/obj/structure/cable/CB = OB
			CB.connections -= src
		else
			if (istype(OB, /obj/item/connector))
				var/obj/item/connector/J = OB
				J.forget_cable(src)
			if (OB.powersource == src)
				OB.grid_power_request_until = 0
				if (OB.power_point)
					if (!auto_retry)
						auto_retry = list()
					auto_retry += OB
				if (istype(OB, /obj/structure/civ_generator))
					var/obj/structure/civ_generator/G = OB
					G.stop_generation()
				OB.clear_cable_connection()
			if (istype(OB, /obj/structure/engine))
				var/obj/structure/engine/EN = OB
				EN.connections -= src
	for (var/obj/structure/cable/CB in previous)
		CB.rebuild_supply()
	for (var/obj/OB in auto_retry)
		OB.power_point_moved()

/// Clears this object's power source and marks it unpowered.
/obj/proc/clear_cable_connection()
	SET_LAZY(powersource, null)
	powered = FALSE

// One graph for delivery and storage. Ordinary cable links require local
// contact. Risers and overhead spans use reciprocal runtime links.
/// Adds this cable's connected neighbours that are not yet discovered to the pending list.
/obj/structure/cable/proc/enqueue_grid_neighbors(list/pending, list/discovered)
	for (var/obj/structure/cable/N in connections)
		if (discovered[N] || !isturf(N.loc) || N.z != z || get_dist(src, N) > 1 || !(src in N.connections) || !same_wiring_domain(N) || N.voltage_tier != voltage_tier)
			continue
		discovered[N] = TRUE
		pending += N
	for (var/obj/structure/cable/N in riser_links)
		if (discovered[N] || !isturf(N.loc) || !N.riser_links || !(src in N.riser_links) || !same_wiring_domain(N, TRUE) || N.voltage_tier != voltage_tier)
			continue
		discovered[N] = TRUE
		pending += N

// Emergency machines can voluntarily be designated priority at a meter.
// This is an operator setting, not part of saved machine or cable state.
/obj/var/tmp/grid_power_priority = FALSE

// Keep all-or-nothing machine loads; never round an indivisible load to a
// fractional grant. Under normal capacity this never walks allocations again.
/// Drops reserved power from loads of the given priority on the cables to cover the shortage. Returns the amount removed.
/obj/structure/cable/proc/shed_grid_reservations(list/cables, shortage, priority, obj/protected_load = null)
	var/removed = 0
	for (var/obj/structure/cable/C in cables)
		for (var/obj/load in C.power_consumers.Copy())
			if (load == protected_load || load.grid_power_priority != priority)
				continue
			var/amount = C.power_consumers[load]
			C.power_consumers -= load
			C.record_grid_denial(load, amount)
			load.powered = FALSE
			removed += amount
			if (removed >= shortage)
				return removed
	return removed

// Only preempt ordinary reservations when the priority load can really fit.
// A failed oversized request must not needlessly shut down other machines.
/// Returns TRUE when ordinary loads on the cables can be preempted to free the needed power.
/obj/structure/cable/proc/can_preempt_ordinary_loads(list/cables, needed)
	var/available = 0
	for (var/obj/structure/cable/C in cables)
		for (var/obj/load in C.power_consumers)
			if (load.grid_power_priority)
				continue
			available += C.power_consumers[load]
			if (available >= needed)
				return TRUE
	return FALSE

// Every source renews its output each second, and a big grid has dozens. While
// a settling pass is open, a grid asked to rebuild is only noted, and the end
// of the pass walks each noted grid once. A pass never outlives its tick.
var/global/list/grid_settle_waiting = null // cables of the grids to walk, while a pass is open
var/global/list/grid_settle_networks = null // what reserve_battery_charge found on each grid this pass
var/global/grid_settle_tick = null

/// Opens a settling pass: grids are walked once each when it ends.
/proc/grid_settle_begin()
	grid_settle_waiting = list()
	grid_settle_networks = list()
	grid_settle_tick = world.time

/// Closes the settling pass and walks every grid that asked for it, once.
/proc/grid_settle_end()
	var/list/waiting = grid_settle_waiting
	grid_settle_waiting = null
	grid_settle_networks = null
	var/list/walked = list()
	for (var/obj/structure/cable/C in waiting)
		if (C.component_id && C.rebuild_time == world.time && walked["[C.component_id]"])
			continue
		C.rebuild_supply()
		walked["[C.component_id]"] = TRUE

/// Returns TRUE while a settling pass opened this tick is still open.
/proc/grid_settling()
	return grid_settle_waiting && grid_settle_tick == world.time

// Capacity is instantaneous engine output, not accumulated energy. Visit each
// cable and engine once, including when a network contains loops or branches.
/// Rebuilds the power supply of the grid, optionally for a requesting object, or waits for the end of a settling pass unless at_once. Returns TRUE on success.
/obj/structure/cable/proc/rebuild_supply(obj/requester, request = 0, at_once = FALSE)
	if (!requester && !at_once && grid_settling())
		grid_settle_waiting[src] = TRUE
		return powerflow
	if (requester && (request <= 0 || requester.powersource != src || !(requester in connections) || !requester.cable_reach(src)))
		return FALSE
	if (requester)
		requester.grid_power_request_until = world.time + 50 // five seconds of retry grace
	var/list/pending = list(src)
	var/list/cables = list()
	var/list/nonconducting = null
	var/list/discovered = list()
	discovered[src] = TRUE
	var/list/engines = list()
	var/list/batteries = list()
	var/list/generators = list()
	var/capacity = 0
	var/demand = 0
	// power_current.dm: live output by current kind; only the grid's kind counts.
	var/ac_capacity = 0
	var/dc_capacity = 0
	var/storage_capacity = 0 // DC storage, idle on an AC grid
	var/follow_capacity = 0 // sources that adopt either kind
	var/present = 0 // kinds connected at all, live or not
	var/list/ac_engines = list()
	var/list/dc_engines = list()
	var/list/idle_engines = null
	var/list/restricted = null // consumer => cable, for consumers of one kind only
	// power_protection.dm: the weakest cable rates the grid; devices may trip.
	var/rating = 0
	var/obj/structure/cable/weakest = null
	var/list/protections = null
	var/wire_loss = 0 // wire_materials.dm: cable that is not copper wastes supply
	var/line_loss = 0 // power_voltage.dm: every cable loses with its length and the load
	var/index = 1
	var/identity = 0 // the lowest identity among cables that conduct
	// A run is mostly one kind of cable: its figures are worked out once per kind.
	var/kind_tier = null
	var/kind_color = null
	var/kind_wire_loss = 0
	var/kind_line_loss = 0
	var/kind_rating = 0
	while (index <= pending.len)
		var/obj/structure/cable/CB = pending[index++]
		cables[CB] = TRUE
		if (CB.voltage_tier != kind_tier || CB.cable_color != kind_color)
			kind_tier = CB.voltage_tier
			kind_color = CB.cable_color
			kind_wire_loss = cable_wire_materials[kind_color] ? cable_wire_loss(kind_color) : 0
			kind_line_loss = power_tier_loss(kind_tier)
			kind_rating = CB.cable_rating()
		wire_loss += kind_wire_loss
		line_loss += kind_line_loss
		if (!isturf(CB.loc))
			continue
		// Bare cable on the open seabed shorts out, and a cut subsea cable
		// carries nothing (subsea_cable.dm): its loads lose their reservations.
		if (!CB.conducts())
			for (var/obj/consumer in CB.power_consumers)
				consumer.powered = FALSE
			CB.power_consumers.Cut()
			if (!nonconducting)
				nonconducting = list()
			nonconducting[CB] = TRUE
			continue
		// A cut cable joins neither side, so it never merges their identities.
		var/serial = CB.grid_serial || CB.grid_identity()
		identity = identity ? min(identity, serial) : serial
		if (!weakest || kind_rating < rating)
			rating = kind_rating
			weakest = CB
		for (var/obj/consumer in (CB.power_consumers.len ? CB.power_consumers.Copy() : null))
			if (consumer.powersource != CB || !(consumer in CB.connections) || !consumer.cable_reach(CB))
				CB.power_consumers -= consumer
			else
				demand += CB.power_consumers[consumer]
				if (consumer.power_current_need != POWER_ANY)
					if (!restricted)
						restricted = list()
					restricted[consumer] = CB
		for (var/obj/OB in CB.connections)
			if (istype(OB, /obj/structure/cable) || !isturf(OB.loc) || get_dist(CB, OB) > 1 || CB.z != OB.z || !CB.wiring_reaches(OB) || storey_of(OB) != storey_of(CB))
				continue
			if (istype(OB, /obj/structure/power_protection))
				var/obj/structure/power_protection/PD = OB
				if (PD.powersource == CB)
					if (!protections)
						protections = list()
					protections |= PD
			else if (istype(OB, /obj/structure/engine))
				var/obj/structure/engine/EN = OB
				if (!(EN in engines) && (CB in EN.connections))
					engines += EN
					var/kind = EN.supplied_current()
					present |= kind
					if (EN.on && !EN.broken && EN.maxpower > 0)
						var/charging = EN.battery_charge_epoch == round(world.time / 10) ? EN.battery_charge_power : 0
						if (kind == POWER_AC)
							ac_capacity += max(0, EN.maxpower - charging)
							ac_engines += EN
						else
							dc_capacity += max(0, EN.maxpower - charging)
							dc_engines += EN
					else
						LAZYADD(idle_engines, EN)
			else if (istype(OB, /obj/structure/civ_generator))
				var/obj/structure/civ_generator/G = OB
				if (!(G in generators) && G.powersource == CB)
					generators += G
					var/kind = G.supplied_current()
					present |= kind
					switch (kind)
						if (POWER_AC)
							ac_capacity += G.available_output()
						if (POWER_DC)
							dc_capacity += G.available_output()
						else
							follow_capacity += G.available_output()
			else if (istype(OB, /obj/structure/battery))
				var/obj/structure/battery/B = OB
				if (!(B in batteries) && B.powersource == CB)
					batteries += B
					if (B.supplied_current() == POWER_DC)
						storage_capacity += B.available_output()
					else
						follow_capacity += B.available_output()
		CB.enqueue_grid_neighbors(pending, discovered)
	var/current = power_grid_current(ac_capacity, dc_capacity, storage_capacity, follow_capacity, present, grid_current)
	var/list/running_engines = current == POWER_AC ? ac_engines : dc_engines
	var/mixed_idle = current == POWER_AC ? dc_capacity : ac_capacity
	var/storage_idle = current == POWER_AC ? storage_capacity : 0
	capacity = (current == POWER_AC ? ac_capacity : dc_capacity) + (current == POWER_AC ? 0 : storage_capacity) + follow_capacity
	// Consumers of one kind lose their reservations on a grid of the other.
	for (var/obj/consumer in restricted)
		if (consumer.runs_on_current(current))
			continue
		var/obj/structure/cable/C = restricted[consumer]
		demand -= C.power_consumers[consumer]
		C.power_consumers -= consumer
		consumer.powered = FALSE
	// Resistive loss grows with the load: scale the line's loss by how much of
	// the supply the reserved demand uses.
	if (capacity > 0 && line_loss > 0)
		wire_loss += line_loss * power_current_line_factor(current) * min(1, demand / capacity)
	if (wire_loss > 0)
		capacity = cable_delivered(capacity, wire_loss)
	grid_wire_loss = wire_loss
	// A source or connection can go away between draws. Reconcile the live
	// reservations immediately: standard loads go before priority loads.
	// power_frequency.dm: spinning machines carry a small shortfall for a few
	// seconds while an AC grid's frequency sags, before loads are shed.
	var/inertia = current == POWER_AC ? power_grid_inertia(running_engines, generators) : 0
	var/sag_since = current == POWER_AC ? power_grid_ride_through(demand, capacity, inertia) : 0
	if (demand > capacity && !sag_since)
		demand -= shed_grid_reservations(cables, demand - capacity, FALSE)
		if (demand > capacity)
			demand -= shed_grid_reservations(cables, demand - capacity, TRUE)
	var/accepted = FALSE
	if (requester && !requester.runs_on_current(current))
		// The wrong kind of current: refused, but not a shortage to shed for.
		demand -= power_consumers[requester]
		power_consumers -= requester
		if (grid_denials)
			grid_denials -= requester
		requester.powered = FALSE
	else if (requester)
		var/reserved = power_consumers[requester]
		var/shortage = request - (capacity - demand + reserved)
		if (shortage > 0 && requester.grid_power_priority && request <= capacity && can_preempt_ordinary_loads(cables, shortage))
			demand -= shed_grid_reservations(cables, shortage, FALSE, requester)
		// A load already running keeps its share while the frequency sags.
		if (capacity > 0 && (capacity - demand + reserved >= request || (sag_since && reserved > 0 && reserved >= request)))
			power_consumers[requester] = request
			if (grid_denials)
				grid_denials -= requester
			demand += request - reserved
			accepted = TRUE
		else
			power_consumers -= requester
			demand -= reserved
			record_grid_denial(requester, request)
	var/list/denials = null
	for (var/obj/structure/cable/CB in cables)
		if (nonconducting && nonconducting[CB])
			CB.grid_denials = null
			continue
		if (!CB.grid_denials)
			continue
		for (var/obj/consumer in CB.grid_denials.Copy())
			if (consumer.powersource != CB || !(consumer in CB.connections) || !consumer.cable_reach(CB) || consumer.grid_power_request_until <= world.time || CB.power_consumers[consumer])
				CB.grid_denials -= consumer
				continue
			if (!denials)
				denials = list()
			denials[consumer] = TRUE
		if (!CB.grid_denials.len)
			CB.grid_denials = null
	if (!identity)
		identity = grid_identity()
	var/frequency = current == POWER_AC ? power_grid_frequency(identity, demand, capacity, inertia) : 0
	for (var/obj/structure/cable/CB in cables)
		if (nonconducting && nonconducting[CB])
			CB.component_denials = null
			CB.currentflow = 0
			CB.powerflow = 0
			CB.powered = FALSE
			CB.component_id = 0
			CB.component_size = 0
			CB.rebuild_visits = cables.len
			CB.rebuild_time = world.time
			CB.rebuild_engines = null
			CB.rebuild_idle_engines = null
			CB.grid_current = 0
			CB.grid_mixed_idle = 0
			CB.grid_storage_idle = 0
			CB.grid_rating = 0
			CB.grid_inertia = 0
			CB.grid_sag_since = 0
			CB.grid_frequency = 0
			continue
		CB.component_denials = denials
		CB.currentflow = demand
		CB.powerflow = capacity
		CB.powered = capacity > 0
		CB.component_id = identity
		CB.component_size = cables.len
		CB.rebuild_visits = cables.len
		CB.rebuild_time = world.time
		CB.rebuild_engines = running_engines
		CB.rebuild_idle_engines = idle_engines
		CB.grid_current = current
		CB.grid_mixed_idle = mixed_idle
		CB.grid_storage_idle = storage_idle
		CB.grid_rating = rating
		CB.grid_inertia = inertia
		CB.grid_sag_since = sag_since
		CB.grid_frequency = frequency
	if (demand > 0 && (protections || (rating > 0 && demand > rating) || grid_overload_since))
		power_grid_protect(cables, protections, demand, rating, weakest)
	return requester ? accepted : capacity

// Reservations are keyed by the consumer, so repeated checks are idempotent.
/// Records or clears the power draw of a consumer on this cable and optionally rechecks the supply.
/obj/structure/cable/proc/update_power(var/powerval = 0, var/recheck = 0, obj/consumer)
	if (consumer)
		// An idle machine letting go of power it never held changes nothing the last traversal, under a second ago, published.
		if (powerval <= 0 && !power_consumers[consumer] && !(grid_denials && grid_denials[consumer]) && rebuild_time >= 0 && world.time - rebuild_time < 10)
			if (consumer.powersource == src)
				consumer.grid_power_request_until = 0
			return powerflow
		if (powerval > 0 && consumer.powersource == src && (consumer in connections))
			power_consumers[consumer] = powerval
		else
			power_consumers -= consumer
			if (grid_denials)
				grid_denials -= consumer
			if (consumer.powersource == src)
				consumer.grid_power_request_until = 0
	return rebuild_supply()

/// Draws the power this object needs from its cable. Returns TRUE when powered.
/obj/proc/draw_cable_power()
	if (outbreak_powered(src)) // outbreak/utilities.dm: a house on the mains or a generator
		return TRUE
	if (!powersource || !powersource.conducts())
		return FALSE
	// A smart hub switched this device off (smart_home.dm).
	if (smart_power_cut())
		powersource.update_power(-powerneeded, 1, src)
		return FALSE
	if (powerneeded <= 0)
		powersource.update_power(0, 1, src)
		return FALSE
	if (!(src in powersource.connections) || !cable_reach(powersource))
		powersource.update_power(-powerneeded, 1, src)
		return FALSE
	// A reservation that the last traversal, under a second ago, left within
	// capacity is still honoured. Sources and topology changes already
	// traverse at least once a second, so many consumers on one grid no longer
	// each walk the whole component every check. Anything else, including an
	// overloaded or unpowered component, takes the full traversal.
	var/need = cable_power_need() // power_current.dm: an adapter's loss
	if (powersource.power_consumers[src] == need && runs_on_current(powersource.grid_current) && powersource.rebuild_time >= 0 && world.time - powersource.rebuild_time < 10 && powersource.powerflow > 0 && powersource.currentflow <= powersource.powerflow && powersource.reservation_engines_running())
		grid_power_request_until = world.time + 50 // renew recent-demand telemetry on the fast path, too
		return TRUE
	// The same for a refusal: while that traversal's totals still leave no room
	// for this load, an overloaded or dead grid is not walked again for every
	// machine that asks. A priority load that others could make way for always
	// gets a traversal.
	if (powersource.grid_denials && powersource.grid_denials[src] == need && powersource.rebuild_time >= 0 && world.time - powersource.rebuild_time < 10 && powersource.powerflow - powersource.currentflow < need && (!grid_power_priority || powersource.powerflow < need) && powersource.idle_engines_still_stopped())
		grid_power_request_until = world.time + 50
		powered = FALSE
		return FALSE
	// Validate capacity and publish the reservation atomically in one traversal.
	return powersource.rebuild_supply(src, need)

// Engines can be switched off by code that never notifies the grid, so the
// fast path still sees a cut engine at once instead of up to a second late.
/// Returns TRUE when every engine reserved for the rebuild is running.
/obj/structure/cable/proc/reservation_engines_running()
	for (var/obj/structure/engine/EN in rebuild_engines)
		if (!EN.on || EN.broken || !EN.loc)
			return FALSE
	return TRUE

/// Returns TRUE while every engine the last rebuild found stopped is still stopped.
/obj/structure/cable/proc/idle_engines_still_stopped()
	for (var/obj/structure/engine/EN in rebuild_idle_engines)
		if (EN.on)
			return FALSE
	return TRUE

/// Rebuilds the supply when power is switched on.
/obj/structure/cable/proc/power_on(var/maxpower = 0)
	return rebuild_supply()

/// Rebuilds the supply when power is switched off.
/obj/structure/cable/proc/power_off(var/maxpower = 0)
	return rebuild_supply()



/obj/structure/cable/Move()
	var/atom/previous_location = loc
	. = ..()
	if (. && loc != previous_location)
		SET_LAZY(wiring_frame, null)
		disconnect()

/obj/structure/cable/forceMove(atom/destination, var/special_event)
	var/atom/previous_location = loc
	. = ..()
	// A craft carries its wiring whole (craft/rigid_move.dm).
	if (. && loc != previous_location && !craft_carrying())
		SET_LAZY(wiring_frame, null)
		disconnect()

// Plastic insulation and copper are both paid before cable is created.
/// Makes one insulated cable from a plastic and a copper conductor. Returns TRUE on success.
/obj/item/stack/material/plastic/proc/make_insulated_cable(obj/item/stack/material/copper/conductor)
	var/turf/site = get_turf(src)
	if(gcDestroyed || gc_destroyed || !site || !can_use(1) || !conductor || conductor.gcDestroyed || conductor.gc_destroyed || !conductor.can_use(1))
		return FALSE
	conductor.use(1)
	use(1)
	new /obj/item/stack/cable_coil(site, 1)
	return TRUE

/obj/item/stack/material/plastic/attackby(obj/item/W, mob/user)
	if(istype(W, /obj/item/stack/material/copper))
		if(!user || user.stat)
			return
		if(make_insulated_cable(W))
			to_chat(user, SPAN_NOTICE("You make insulated cable from the plastic and copper."))
		else
			to_chat(user, SPAN_WARNING("You need one plastic sheet and one copper ingot."))
		return
	..()
