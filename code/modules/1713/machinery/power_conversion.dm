// Converters between direct and alternating current (power_current.dm,
// docs/power-grid-service.md, "Current").
//
// A converter joins two grids. Its output is its own tile's cable, where it
// works as a source of its output kind; its input is the cable on the tile
// behind it (the side it does not face). Once a second it works out what the
// output grid wants beyond its other sources, borrows that (over its
// efficiency) from the input grid's spare generation or discharging storage,
// and publishes it on the output. The two grids never share cables: the link
// between its input and output cables is cut, but a second run that joins
// the two sides makes them one grid, and it stops.

#define CONVERTER_IDLE_SHARE 0.05 // standing offer, as a share of its rating

/obj/structure/civ_generator/power_converter
	name = "motor-generator set"
	desc = "An electric motor and a generator on one bed: either side can drive the other. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on. Alt-click it to swap which side is the motor."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "mg_set"
	min_age = 5
	density = TRUE
	flammable = FALSE
	power_current = POWER_DC // what it puts out
	var/input_current = POWER_AC
	var/efficiency = 0.85
	var/rating = 50 // most it puts out, in kW
	var/reversible = TRUE
	var/base_state = "mg_set"
	var/has_on_state = TRUE // its sprite has a running "_on" state
	// Voltage tiers it joins (power_voltage.dm); converters work at low voltage.
	var/input_tier = POWER_TIER_LV
	var/output_tier = POWER_TIER_LV
	var/tmp/last_output = 0
	var/tmp/input_draw = 0
	var/tmp/status = ""

/obj/structure/civ_generator/power_converter/rotary
	name = "rotary converter"
	desc = "One machine with slip rings at one end and a commutator at the other: it turns alternating current into direct current more efficiently than a motor-generator set. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on."
	icon_state = "rotary_converter"
	base_state = "rotary_converter"
	efficiency = 0.9
	rating = 200
	reversible = FALSE

/obj/structure/civ_generator/power_converter/New()
	..()
	var/list/registry = power_converters()
	registry |= src
	update_icon()

/obj/structure/civ_generator/power_converter/Destroy()
	var/list/registry = power_converters()
	registry -= src
	return ..()

/obj/structure/civ_generator/power_converter/persistence_runtime_var(key)
	return (key in list("last_output", "input_draw", "status")) || ..()

/obj/structure/civ_generator/power_converter/rated_output()
	return rating

/obj/structure/civ_generator/power_converter/update_icon()
	icon_state = (has_on_state && enabled && output_power > 0) ? "[base_state]_on" : base_state

/// Returns the cable this converter takes its input from: the one behind it, or null.
/obj/structure/civ_generator/power_converter/proc/converter_input()
	if (!anchored || !isturf(loc))
		return null
	var/turf/T = get_step(src, turn(dir, 180))
	if (!T)
		return null
	var/obj/structure/vehicleparts/frame/mount = powersource ? powersource.wiring_frame : null
	for (var/obj/structure/cable/C in T) // any storey: the storey is checked below
		if (!QDELETED(C) && storey_of(C) == storey_of(src) && C.wiring_frame == mount && C.conducts())
			return C
	return null

/// Returns why the converter cannot work this second, or "" when it can.
/obj/structure/civ_generator/power_converter/proc/converter_refusal()
	if (!enabled)
		return "Switched off."
	if (!connected())
		return "Secure it and cable its output under it."
	if (!operating_era_allowed())
		return "Your era cannot run it yet."
	var/obj/structure/cable/IN = converter_input()
	if (!IN)
		return "No input cable on the tile behind it, to its [dir2text(turn(dir, 180))]."
	// The converter stands between its two cables: they never touch directly.
	if ((IN in powersource.connections) || (powersource in IN.connections))
		IN.connections -= powersource
		powersource.connections -= IN
		IN.rebuild_supply(at_once = TRUE)
		powersource.rebuild_supply(at_once = TRUE)
	if (IN.rebuild_time < 0 || world.time - IN.rebuild_time >= 10)
		IN.rebuild_supply(at_once = TRUE)
	if (IN.component_id && IN.component_id == powersource.component_id)
		return "Its input and output are one grid: another cable run joins them."
	if (!IN.grid_current)
		return "Its input grid has no source."
	if (IN.grid_current != input_current)
		return "Its input grid carries [power_current_text(IN.grid_current)]; it takes [power_current_text(input_current)]."
	if (IN.voltage_tier != input_tier)
		return "Its input cable is [power_tier_text(IN.voltage_tier)]; it takes [power_tier_text(input_tier)]."
	if (powersource.voltage_tier != output_tier)
		return "Its output cable is [power_tier_text(powersource.voltage_tier)]; it puts out [power_tier_text(output_tier)]."
	return ""

// What the output grid asks for beyond its other sources, what storage took
// from it last second, and a small standing offer so new loads and charging
// batteries can start.
/// Returns the power the output grid wants from this converter this second.
/obj/structure/civ_generator/power_converter/proc/converter_wanted_output(last_charge)
	var/obj/structure/cable/O = powersource
	var/requested = O.currentflow + O.grid_shortage(world.time)
	var/others = max(0, O.powerflow - last_output)
	var/want = max(0, requested - others) + last_charge + max(0.5, rating * CONVERTER_IDLE_SHARE)
	return clamp(want, 0, rating)

/// Settles the converters that feed this one's input grid, so a chain of them passes power on within the second.
/obj/structure/civ_generator/power_converter/proc/settle_feeders()
	var/obj/structure/cable/IN = enabled ? converter_input() : null
	if (!IN || !IN.component_id)
		return
	for (var/obj/structure/civ_generator/power_converter/C in power_converters())
		if (C != src && C.enabled && C.powersource && C.powersource.component_id == IN.component_id)
			C.settle_generation()

/obj/structure/civ_generator/power_converter/settle_generation()
	var/epoch = round(world.time / 10)
	if (retired || output_epoch == epoch)
		return
	output_epoch = epoch
	settle_feeders()
	var/last_charge = charge_power
	last_output = output_power
	var/lapsed = world.time >= output_until
	charge_power = 0
	output_power = 0
	output_until = 0
	input_draw = 0
	status = converter_refusal()
	if (!status)
		var/obj/structure/cable/IN = converter_input()
		var/want = converter_wanted_output(last_charge)
		if (want > 0)
			input_draw = IN.reserve_battery_charge(want / efficiency, TRUE)
			output_power = round(input_draw * efficiency, 0.1)
			output_until = world.time + 20 // a second's leeway, see /obj/structure/civ_generator/proc/settle_generation()
			if (output_power <= 0)
				status = "Its input grid has no spare power."
		IN.rebuild_supply()
	// One that gives what it gave last second leaves its output grid as it was.
	// A change is published at once: the next converter on that grid works from it.
	if (connected() && (output_power > 0 || last_output > 0))
		if (output_power != last_output || last_charge > 0 || lapsed || world.time - powersource.rebuild_time >= 10)
			powersource.rebuild_supply(at_once = TRUE)
	update_icon()

/obj/structure/civ_generator/power_converter/stop_generation()
	..()
	input_draw = 0
	update_icon()

/obj/structure/civ_generator/power_converter/examine(mob/user)
	..()
	if (input_current == power_current)
		to_chat(user, "It turns [power_tier_text(input_tier)] from the cable behind it into [power_tier_text(output_tier)] on the cable under it, at [round(efficiency * 100)]% efficiency, up to [power_text(rating)].")
	else
		to_chat(user, "It turns [power_current_text(input_current)] from the cable behind it into [power_current_text(power_current)] on the cable under it, at [round(efficiency * 100)]% efficiency, up to [power_text(rating)].")
	if (enabled)
		to_chat(user, "Drawing [power_text(input_draw)], putting out [power_text(output_power)].")
	if (status && status != "Switched off.")
		to_chat(user, SPAN_WARNING(status))

/obj/structure/civ_generator/power_converter/AltClick(mob/user)
	if (!istype(user, /mob/living/human) || user.incapacitated() || !within_reach(user, src))
		return
	if (!reversible)
		to_chat(user, "[src] only works one way.")
		return
	if (enabled)
		to_chat(user, SPAN_WARNING("Switch [src] off first."))
		return
	var/swap = input_current
	input_current = power_current
	power_current = swap
	swap = input_tier
	input_tier = output_tier
	output_tier = swap
	if (input_current == power_current)
		to_chat(user, "You reconnect the windings: [src] now turns [power_tier_text(input_tier)] into [power_tier_text(output_tier)].")
	else
		to_chat(user, "You swap the machines over: [src] now turns [power_current_text(input_current)] into [power_current_text(power_current)].")
	if (powersource)
		powersource.rebuild_supply()

/obj/structure/civ_generator/power_converter/verb/rotate_converter()
	set category = null
	set name = "Rotate Converter"
	set src in range(1)

	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (anchored)
		to_chat(H, SPAN_WARNING("Unfasten [src] first."))
		return
	set_dir(turn(dir, 90))
	to_chat(H, "[src] now takes its input from the [dir2text(turn(dir, 180))].")

//////////////////////////////////////////////////////////////////////////////
// Alternator: the dynamo's sibling for alternating current (shaft_electric.dm).

/obj/structure/civ_generator/dynamo/alternator
	name = "alternator"
	desc = "A belt-driven alternator: a field spinning inside fixed windings, with slip rings in place of a commutator. Fasten it next to a prime mover, a belt pulley or a line shaft, cable it and switch it on, and it turns the drive's power into alternating current for the cable grid, four fifths of what it takes. Alt-click it to set its field."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "alternator"
	power_current = POWER_AC

/obj/structure/civ_generator/dynamo/alternator/update_icon()
	icon_state = (enabled && shaft_output > 0) ? "alternator_on" : "alternator"

#undef CONVERTER_IDLE_SHARE
