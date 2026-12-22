// Wireless power (docs/power-grid-service.md, "Wireless power").
//
// No broadcast power: two narrow forms only.
//   - An inductive charging pad on a powered cable charges what lies on its
//     own tile: power cells, laptop batteries, and the battery of an electric
//     rover parked over it, at about 90%.
//   - A microwave power transmitter on one grid beams power to a rectenna on
//     another, by line of sight on one level (the microwave dish test,
//     computer_microwave_clear in microwave.dm): walls, rock and hills block
//     it. Less arrives the farther it goes. Anyone standing in the beam is
//     burnt, and the beam stops while they are in it.

#define POWER_PAD_DRAW 5 // kW while charging
#define POWER_PAD_EFFICIENCY 0.9
#define POWER_PAD_TICK 20 // deciseconds between charges
#define POWER_PAD_COMPUTER_STEP 1 // laptop battery charge each tick
#define POWER_PAD_ROVER_STEP 2 // rover battery units each tick
#define POWER_BEAM_RANGE 60 // tiles
#define POWER_BEAM_NEAR 0.85 // efficiency next to the transmitter
#define POWER_BEAM_FAR 0.4 // efficiency at full range
#define POWER_BEAM_BURN 15 // burn damage each second in the beam

// ---------------------------------------------------------------- inductive pad

/obj/structure/inductive_pad
	name = "inductive charging pad"
	desc = "A flat pad with a coil under its cover. Secure it on a powered cable with a wrench, then lay power cells or a laptop on it, or park an electric rover over it, and click it: it charges them through the cover with no plug, losing a tenth of the power."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "inductive_pad"
	anchored = FALSE
	density = FALSE
	layer = 2.6
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = POWER_PAD_DRAW
	var/tmp/charging = FALSE

/obj/structure/inductive_pad/persistence_runtime_var(key)
	return key == "charging" || key == "powersource_ref" || ..()

/obj/structure/inductive_pad/update_icon()
	icon_state = charging ? "inductive_pad_on" : "inductive_pad"

/// Joins the cable on this tile. Returns TRUE on success.
/obj/structure/inductive_pad/proc/attach_cable()
	if (!anchored || !isturf(loc))
		return FALSE
	var/obj/structure/cable/C = restored_port_cable(src, TRUE)
	if (!C)
		return FALSE
	SET_LAZY(powersource, C)
	C.connections |= src
	return TRUE

/// Leaves the cable on this tile and drops its reservation.
/obj/structure/inductive_pad/proc/detach_cable()
	var/obj/structure/cable/C = powersource
	SET_LAZY(powersource, null)
	charging = FALSE
	update_icon()
	if (C && !QDELETED(C))
		C.connections -= src
		C.update_power(0, 1, src)

/obj/structure/inductive_pad/after_load()
	..()
	SET_LAZY(powersource, null)
	attach_cable()

/obj/structure/inductive_pad/Destroy()
	detach_cable()
	return ..()

/// Returns the batteries on the pad's tile that can take charge.
/obj/structure/inductive_pad/proc/pad_targets()
	. = list()
	if (!isturf(loc))
		return
	for (var/obj/item/I in storey_contents(loc, src))
		var/list/held = I.GetAllContents()
		held += I
		for (var/obj/item/weapon/cell/C in held)
			if (C.charge < C.maxcharge)
				. += C
		for (var/obj/item/computer_module/battery/B in held)
			if (B.charge < B.max_charge)
				. += B
	for (var/obj/structure/vehicleparts/frame/F in loc)
		var/obj/structure/vehicleparts/axis/A = F.axis
		if (!A || !istype(A.engine, /obj/structure/engine/internal/electric_drive))
			continue
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T = A.engine.fueltank
		if (T && T.reagents && T.reagents.total_volume < T.reagents.maximum_volume && !(T in .))
			. += T

/// Charges what lies on the pad for one tick. Returns TRUE while something took charge.
/obj/structure/inductive_pad/proc/charge_tick()
	if (!anchored || !powersource || QDELETED(powersource))
		return FALSE
	var/list/targets = pad_targets()
	if (!targets.len)
		return FALSE
	if (!draw_cable_power())
		return FALSE
	// kW over the tick, as watt-hours, after the coil's loss, shared out.
	var/share = powerneeded * 1000 * (POWER_PAD_TICK / 10) / 3600 * POWER_PAD_EFFICIENCY / targets.len
	for (var/obj/O in targets)
		if (istype(O, /obj/item/weapon/cell))
			var/obj/item/weapon/cell/C = O
			C.give(share)
		else if (istype(O, /obj/item/computer_module/battery))
			var/obj/item/computer_module/battery/B = O
			B.charge = min(B.max_charge, B.charge + POWER_PAD_COMPUTER_STEP)
		else
			var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T = O
			T.reagents.add_reagent("rover_charge", POWER_PAD_ROVER_STEP)
	return TRUE

/// Starts charging until nothing on the pad needs it or the power fails.
/obj/structure/inductive_pad/proc/start_charging()
	if (charging)
		return TRUE
	if (!charge_tick())
		return FALSE
	charging = TRUE
	update_icon()
	spawn (POWER_PAD_TICK)
		while (!QDELETED(src) && charging && charge_tick())
			sleep(POWER_PAD_TICK)
		if (!QDELETED(src))
			charging = FALSE
			update_icon()
			if (powersource && !QDELETED(powersource))
				powersource.update_power(0, 1, src)
	return TRUE

/obj/structure/inductive_pad/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (!powersource)
		to_chat(H, "Fasten the pad on a cable with a wrench before charging anything.")
		return
	if (charging)
		to_chat(H, "It is charging [pad_targets().len] thing\s.")
		return
	if (!pad_targets().len)
		to_chat(H, "Nothing on it needs charging.")
		return
	if (start_charging())
		to_chat(H, SPAN_NOTICE("The pad's coil lights up: it is charging."))
	else
		to_chat(H, SPAN_WARNING("The cable under it has no power to spare."))

/obj/structure/inductive_pad/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (is_tool(W, TOOL_WRENCH))
		if (anchored)
			detach_cable()
			anchored = FALSE
			to_chat(H, "You unfasten \the [src].")
			return
		anchored = TRUE
		if (!attach_cable())
			anchored = FALSE
			to_chat(H, "It needs a cable under it.")
			return
		to_chat(H, "You secure \the [src] on the cable.")
		return
	// Anything else is laid on the pad, and charging starts.
	if (anchored && H.unEquip(W, FALSE, loc))
		to_chat(H, "You lay \the [W] on \the [src].")
		start_charging()
		return
	return ..()

// ---------------------------------------------------------------- beam transmitter

/// Returns the static list of power beam transmitters.
/proc/power_beam_transmitters()
	var/static/list/transmitters
	if (!transmitters)
		transmitters = list()
	return transmitters

/obj/structure/power_beam_transmitter
	name = "microwave power transmitter"
	desc = "A dish with a magnetron cabinet behind it that turns alternating current into a tight microwave beam. Secure it on a cable with a wrench, face it at a rectenna up to sixty tiles away with a clear line of sight (a screwdriver turns it), and the rectenna feeds the beam's power into its own grid. Less arrives the farther it goes, and the beam burns anyone who stands in it."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "power_beam_transmitter"
	anchored = FALSE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/beaming_until = 0

/obj/structure/power_beam_transmitter/New()
	..()
	var/list/registry = power_beam_transmitters()
	registry |= src

/obj/structure/power_beam_transmitter/Destroy()
	var/list/registry = power_beam_transmitters()
	registry -= src
	return ..()

/obj/structure/power_beam_transmitter/persistence_runtime_var(key)
	return key == "beaming_until" || ..()

/obj/structure/power_beam_transmitter/update_icon()
	icon_state = beaming_until > world.time ? "power_beam_transmitter_on" : "power_beam_transmitter"

/// Returns the conducting cable under the transmitter while it is secured, or null.
/obj/structure/power_beam_transmitter/proc/beam_cable()
	if (!anchored || !isturf(loc))
		return null
	for (var/obj/structure/cable/C in storey_contents(loc, src))
		if (!QDELETED(C) && C.conducts())
			return C
	return null

/obj/structure/power_beam_transmitter/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (is_tool(W, TOOL_WRENCH))
		if (!anchored && !(storey_locate(/obj/structure/cable, loc, src)))
			to_chat(H, "It needs a cable under it.")
			return
		toggle_anchor(H)
		return
	if (is_tool(W, TOOL_SCREWDRIVER))
		set_dir(turn(dir, 90))
		update_icon()
		to_chat(H, "You turn \the [src] to face [dir2text(dir)].")
		return
	return ..()

/// Returns the height of a ground-level dish's beam above the level's zero.
/proc/power_beam_height(atom/A)
	return terrain_height_at(get_turf(A)) + 1 + max(0, storey_of_own(A))

/// Returns the share of the beamed power that arrives across span tiles.
/proc/power_beam_efficiency(span)
	return POWER_BEAM_NEAR - (POWER_BEAM_NEAR - POWER_BEAM_FAR) * clamp(span / POWER_BEAM_RANGE, 0, 1)

// ---------------------------------------------------------------- rectenna

/obj/structure/civ_generator/power_converter/rectenna
	name = "rectenna"
	desc = "A frame of small dipole antennas, each with its own diode, that turns a microwave power beam into direct current. Secure it on a cable, face it at a microwave power transmitter with a clear line of sight (Rotate Converter while it is unfastened) and switch it on."
	icon_state = "rectenna"
	base_state = "rectenna"
	input_current = POWER_AC
	power_current = POWER_DC
	efficiency = POWER_BEAM_NEAR
	rating = 500
	reversible = FALSE
	spinning = FALSE
	var/tmp/obj/structure/power_beam_transmitter/beam_source = null

/obj/structure/civ_generator/power_converter/rectenna/persistence_runtime_var(key)
	return key == "beam_source" || ..()

/// Returns the nearest working transmitter facing this rectenna with a clear beam, or null.
/obj/structure/civ_generator/power_converter/rectenna/proc/beam_partner()
	if (!anchored || !isturf(loc))
		return null
	var/obj/structure/power_beam_transmitter/best = null
	var/best_span = 0
	for (var/obj/structure/power_beam_transmitter/T in power_beam_transmitters())
		if (QDELETED(T) || T.z != z || !T.beam_cable())
			continue
		var/span = get_dist(src, T)
		if (span < 1 || span > POWER_BEAM_RANGE || (best && span >= best_span))
			continue
		if (!(get_dir(T, src) & T.dir) || !(get_dir(src, T) & dir))
			continue
		if (!computer_microwave_clear(get_turf(T), power_beam_height(T), loc, power_beam_height(src)))
			continue
		best = T
		best_span = span
	return best

/// Returns the living things standing in the beam from T, between the two dishes.
/obj/structure/civ_generator/power_converter/rectenna/proc/in_beam(obj/structure/power_beam_transmitter/T)
	. = list()
	var/list/line = getline(get_turf(T), loc, TRUE)
	line -= loc
	for (var/turf/tile in line)
		for (var/mob/living/L in tile) // any storey: the storey is checked below
			if (L.stat != DEAD && storey_of(L) == storey_of(src))
				. += L

/obj/structure/civ_generator/power_converter/rectenna/converter_input()
	var/obj/structure/power_beam_transmitter/T = beam_source
	if (!T || QDELETED(T))
		return null
	efficiency = power_beam_efficiency(get_dist(src, T))
	return T.beam_cable()

/obj/structure/civ_generator/power_converter/rectenna/converter_refusal()
	if (!enabled || !connected() || !operating_era_allowed())
		SET_WEAK(beam_source, null)
		return ..()
	var/obj/structure/power_beam_transmitter/T = beam_partner()
	SET_WEAK(beam_source, T)
	if (!T)
		return "No microwave power transmitter within [POWER_BEAM_RANGE] tiles faces it with a clear line of sight."
	var/list/blocking = in_beam(T)
	if (blocking.len)
		// The beam was on: whoever stepped into it is burnt as it cuts out.
		if (last_output > 0 || output_power > 0)
			for (var/mob/living/L in blocking)
				L.apply_damage(POWER_BEAM_BURN, BURN)
				to_chat(L, SPAN_DANGER("A searing heat washes through you: you are standing in a microwave power beam!"))
		return "Someone is standing in the beam."
	. = ..()
	if (!.)
		T.beaming_until = world.time + 15
		T.update_icon()

/obj/structure/civ_generator/power_converter/rectenna/examine(mob/user)
	..()
	if (beam_source && !QDELETED(beam_source))
		to_chat(user, "It is receiving from \the [beam_source] [get_dist(src, beam_source)] tiles away, at [round(efficiency * 100)]% over that distance.")

#undef POWER_PAD_DRAW
#undef POWER_PAD_EFFICIENCY
#undef POWER_PAD_TICK
#undef POWER_PAD_COMPUTER_STEP
#undef POWER_PAD_ROVER_STEP
#undef POWER_BEAM_RANGE
#undef POWER_BEAM_NEAR
#undef POWER_BEAM_FAR
#undef POWER_BEAM_BURN
