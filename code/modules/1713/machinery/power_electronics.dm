// Power electronics (docs/power-grid-service.md, "Power electronics").
//
// Static converters with no moving parts, under the Power Electronics node: a
// solid-state rectifier and an inverter at low voltage, and HVDC converter
// stations that put a high-voltage AC grid onto a direct-current line and
// take it off again at the far end, so two AC grids that are not in step can
// trade power over a long line or a subsea cable. A grid control panel shows
// one grid's state, switchgear and converters on a display and opens or
// closes its breakers and isolators from the control room.

// ---------------------------------------------------------------- registries

// Every protective device and converter, so a control panel can find those on
// its grid. Procs with static lists: the world's global init has no room.
/// Returns the static list of protective devices in the world.
/proc/power_protection_devices()
	var/static/list/devices
	if (!devices)
		devices = list()
	return devices

/// Returns the static list of power converters in the world.
/proc/power_converters()
	var/static/list/converters
	if (!converters)
		converters = list()
	return converters

// ---------------------------------------------------------------- converters

/obj/structure/civ_generator/power_converter/solid_state_rectifier
	name = "solid-state rectifier"
	desc = "A cabinet of silicon diodes and thyristors on heat sinks: it turns alternating current into direct current with almost no loss and nothing to wear. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on."
	icon_state = "solid_state_rectifier"
	base_state = "solid_state_rectifier"
	input_current = POWER_AC
	power_current = POWER_DC
	efficiency = 0.97
	rating = 1000
	reversible = FALSE
	spinning = FALSE

/obj/structure/civ_generator/power_converter/inverter
	name = "inverter"
	desc = "Transistor bridges switching direct current back and forth to make alternating current for the grid. Batteries, solar panels and DC lines can feed an AC grid through it, but it has no spinning mass to carry the grid through a sudden shortfall. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on."
	icon_state = "inverter"
	base_state = "inverter"
	input_current = POWER_DC
	power_current = POWER_AC
	efficiency = 0.95
	rating = 500
	reversible = FALSE
	spinning = FALSE

/obj/structure/civ_generator/power_converter/hvdc_station
	name = "HVDC converter station"
	desc = "Valve halls of thyristor stacks that turn a high-voltage AC grid into a high-voltage direct-current line, or the line back into AC at the far end. A DC line loses less than an AC one and joins grids that are not in step. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on. As built it sends AC onto the line; Alt-click it while it is off to receive instead."
	icon_state = "hvdc_station"
	base_state = "hvdc_station"
	input_current = POWER_AC
	power_current = POWER_DC
	input_tier = POWER_TIER_HV
	output_tier = POWER_TIER_HV
	efficiency = 0.985
	rating = 50000
	reversible = TRUE
	spinning = FALSE

// ---------------------------------------------------------------- subsea HVDC cable

/obj/structure/cable/subsea/high_voltage
	name = "subsea HVDC cable"
	desc = "Thick armoured, oil-filled high-voltage cable for the seabed, carrying a direct-current line between HVDC converter stations across water; it joins only high-voltage cable."
	voltage_tier = POWER_TIER_HV

/obj/structure/cable/subsea/high_voltage/New()
	..()
	cable_color = "subsea_hv"

/obj/item/stack/cable_coil/subsea/high_voltage
	name = "subsea HVDC cable"
	singular_name = "subsea HVDC cable piece"
	desc = "A drum of armoured high-voltage cable for the seabed. Lay it where you stand like any cable; it also splices a cut subsea cable."
	cable_color = "subsea_hv"
	cable_type = /obj/structure/cable/subsea/high_voltage

/obj/item/stack/cable_coil/subsea/high_voltage/update_icon()
	..()
	name = amount < 3 ? "subsea HVDC cable piece" : "subsea HVDC cable"

// ---------------------------------------------------------------- remote switching

/// Opens or closes this device for user from afar. Returns a refusal text, or null.
/obj/structure/power_protection/proc/remote_switch(mob/user)
	if (user)
		var/mob/living/human/H = user
		if (!istype(H) || H.lying || H.incapacitated() || H.restrained() || !H.can_use_hands())
			return "You cannot work the switches like this."
	if (!hand_switch)
		return "\The [src] cannot be switched: a fuse only blows."
	if (!in_service())
		return "\The [src] is not secured on a cable."
	if (!open)
		open = TRUE
		tripped = FALSE
		hand_switched()
		apply_state()
		return null
	if (!close_in_sync(user))
		return "\The [src] closed out of step and tripped open again."
	open = FALSE
	tripped = FALSE
	hand_switched()
	apply_state()
	return null

/// Returns TRUE when this device sits on, or borders, the grid with this identity.
/obj/structure/power_protection/proc/on_grid(identity)
	var/obj/structure/cable/C = powersource
	if (!identity || !C || QDELETED(C))
		return FALSE
	if (C.conducts())
		return C.component_id == identity
	for (var/obj/structure/cable/N in C.connections | (C.riser_links || list()))
		if (!QDELETED(N) && N.conducts() && N.component_id == identity)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- control panel

/obj/structure/grid_panel
	name = "grid control panel"
	desc = "A control-room desk with a one-line diagram of the grid lit up on its screen. Secure it on a cable with a wrench, then use it to watch that grid's supply, frequency, switchgear and converters, and to open or close its breakers and isolators from here."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "grid_panel"
	anchored = FALSE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/grid_panel/persistence_runtime_var(key)
	return key == "powersource_ref" || ..()

/// Returns the cable under the panel while it is secured, or null.
/obj/structure/grid_panel/proc/panel_cable()
	if (!anchored || !isturf(loc))
		return null
	for (var/obj/structure/cable/C in storey_contents(loc, src))
		if (!QDELETED(C) && C.conducts())
			return C
	return null

/obj/structure/grid_panel/update_icon()
	var/obj/structure/cable/C = panel_cable()
	icon_state = C && C.powerflow > 0 ? "grid_panel_on" : "grid_panel"

/obj/structure/grid_panel/mfd_kind()
	return "grid"

/obj/structure/grid_panel/mfd_pages(mob/user)
	return list("GRID")

/obj/structure/grid_panel/mfd_usable(mob/user)
	return istype(user, /mob/living/human) && user.stat == CONSCIOUS && !QDELETED(src) && within_reach(user, src)

/obj/structure/grid_panel/mfd_title(mob/user)
	return "Grid control"

/obj/structure/grid_panel/mfd_reading(page, mob/user, datum/mfd/view)
	var/obj/structure/cable/C = panel_cable()
	if (page != "GRID" || !C)
		return list("current" = "", "tier" = "LV", "supply" = 0, "demand" = 0, "rating" = 0, "loss" = 0, "frequency" = 0, "sagging" = 0, "overload" = 0, "idle" = 0, "devices" = list(), "converters" = list())
	var/identity = C.component_id
	var/list/devices = list()
	for (var/obj/structure/power_protection/D in power_protection_devices())
		if (QDELETED(D) || D.z != z || !D.on_grid(identity))
			continue
		var/list/sync = null
		if (D.open)
			var/list/sides = D.sync_sides()
			if (sides)
				var/obj/structure/cable/A = sides[1]
				var/obj/structure/cable/B = sides[2]
				sync = list("a" = A.grid_frequency, "b" = B.grid_frequency, "angle" = round(power_sync_angle(A, B)), "ok" = power_in_sync(A, B) ? 1 : 0)
		devices += list(list(
			"id" = "\ref[D]",
			"name" = "[D.name]",
			"kind" = istype(D, /obj/structure/power_protection/breaker) ? "breaker" : (istype(D, /obj/structure/power_protection/isolator) ? "isolator" : "fuse"),
			"open" = D.open ? 1 : 0,
			"tripped" = D.tripped ? 1 : 0,
			"setting" = D.auto_trip ? D.trip_rating : 0,
			"switchable" = D.hand_switch && D.in_service() ? 1 : 0,
			"dir" = get_turf(D) == get_turf(src) ? "here" : dir2text(get_dir(src, D)),
			"dist" = get_dist(src, D),
			"sync" = sync))
	var/list/converters = list()
	for (var/obj/structure/civ_generator/power_converter/X in power_converters())
		if (QDELETED(X) || X.z != z)
			continue
		var/side = null
		if (X.powersource && X.powersource.component_id == identity)
			side = "in"
		else
			var/obj/structure/cable/IN = X.converter_input()
			if (IN && IN.component_id == identity)
				side = "out"
		if (!side)
			continue
		converters += list(list(
			"name" = "[X.name]",
			"side" = side,
			"output" = X.output_power,
			"input" = X.input_draw,
			"rating" = X.rating,
			"status" = "[X.status]"))
	return list(
		"current" = C.grid_current == POWER_AC ? "AC" : (C.grid_current == POWER_DC ? "DC" : ""),
		"tier" = power_tier_short(C.voltage_tier),
		"supply" = round(C.powerflow, 0.1),
		"demand" = round(C.currentflow, 0.1),
		"rating" = C.grid_rating,
		"loss" = round(C.grid_wire_loss * 100, 0.1),
		"frequency" = C.grid_current == POWER_AC ? C.grid_frequency : 0,
		"sagging" = C.grid_sag_since ? 1 : 0,
		"overload" = C.grid_overload_since ? 1 : 0,
		"idle" = round(C.grid_mixed_idle, 0.1),
		"devices" = devices,
		"converters" = converters)

/obj/structure/grid_panel/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (user || view)
		var/mob/living/human/H = user
		if (!istype(H) || H.lying || H.incapacitated() || H.restrained() || !H.can_use_hands())
			return "You cannot work the panel like this."
	if (page != "GRID" || order != "toggle")
		return "Nothing answers."
	var/obj/structure/cable/C = panel_cable()
	if (!C)
		return "The panel is not secured on a cable."
	var/obj/structure/power_protection/D = locate(value) in power_protection_devices()
	if (!istype(D) || QDELETED(D) || D.z != z || !D.on_grid(C.component_id))
		return "That switch is not on this grid any more."
	return D.remote_switch(user)

/obj/structure/grid_panel/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (!panel_cable())
		to_chat(H, "Secure it on a cable with a wrench first.")
		return
	update_icon()
	mfd_context_station_used(H, src)
	var/why = vehicle_mfd_open(H, src)
	if (why)
		to_chat(H, SPAN_WARNING(why))

/obj/structure/grid_panel/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (is_tool(W, TOOL_WRENCH) && istype(H) && !H.incapacitated() && within_reach(H, src))
		if (!anchored && !(storey_locate(/obj/structure/cable, loc, src)))
			to_chat(H, "It needs a cable under it.")
			return
		anchored = !anchored
		to_chat(H, "You [anchored ? "secure" : "unfasten"] \the [src].")
		update_icon()
		return
	return ..()
