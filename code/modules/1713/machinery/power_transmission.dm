// High-voltage transmission (docs/power-grid-service.md, "Transmission").
//
// High-voltage (HV) cable carries bulk power between regions with a hundredth
// of medium voltage's loss. It joins only other HV cable, on the ground (a
// buried run) or overhead between transmission pylons, which carry nothing
// else and feed no machines. A substation steps HV down to MV for a town, or
// MV up to HV at a power station. A mercury-arc rectifier turns a large AC
// supply into DC for electrolysis, plating and traction loads.

#define POWER_PYLON_SPAN 30 // longest line between two pylons, in tiles
#define POWER_PYLON_RISE 26 // middle crossarm's insulators above the tile centre

// ---------------------------------------------------------------- HV cable

/obj/structure/cable/high_voltage
	name = "high-voltage cable"
	desc = "A heavy aluminium-and-steel conductor for carrying bulk power between towns at high voltage. Lay it on the ground or buried, or string it overhead between transmission pylons. It joins only other high-voltage cable; reach it through a substation."
	cable_color = "hv"
	color = "#8a9098"
	voltage_tier = POWER_TIER_HV

/obj/item/stack/cable_coil/high_voltage
	name = "high-voltage cable coil"
	singular_name = "high-voltage cable piece"
	desc = "A drum of heavy high-voltage conductor. Lay it like any cable or string it between transmission pylons; it joins only high-voltage cable."
	cable_color = "hv"
	color = "#8a9098"
	cable_type = /obj/structure/cable/high_voltage

// ---------------------------------------------------------------- pylon

/obj/structure/power_point/pole/pylon
	name = "transmission pylon"
	desc = "A steel lattice tower carrying high-voltage lines on strings of insulators. Secure it on high-voltage cable with a wrench, then use a high-voltage cable coil on it and on another pylon up to thirty tiles away to string a line. Pylons feed no machines, so step the power down at a substation first."
	icon = 'icons/obj/power_pylon.dmi'
	icon_state = "pylon"
	base_state = ""
	reach = 0
	density = TRUE

/obj/structure/power_point/pole/pylon/secured
	anchored = TRUE

/obj/structure/power_point/pole/pylon/span_reach()
	return POWER_PYLON_SPAN

/obj/structure/power_point/pole/pylon/span_rise()
	return POWER_PYLON_RISE + (pole_height - 1) * 16

/obj/structure/power_point/pole/pylon/max_pole_height()
	return 4

/obj/structure/power_point/pole/pylon/carries_tier(tier)
	return tier == POWER_TIER_HV

/obj/structure/power_point/pole/pylon/span_coil_type()
	return /obj/item/stack/cable_coil/high_voltage

/obj/structure/power_point/pole/pylon/can_serve(obj/O)
	return FALSE

/obj/structure/power_point/pole/pylon/power_point_serves(obj/O)
	return FALSE

/obj/structure/power_point/pole/pylon/voltage_examine(mob/user)
	if (powersource && powersource.voltage_tier != POWER_TIER_HV)
		to_chat(user, SPAN_WARNING("It stands on [power_tier_text(powersource.voltage_tier)] cable: pylons carry only high-voltage lines."))

// ---------------------------------------------------------------- substation

/obj/structure/civ_generator/power_converter/transformer/substation
	name = "substation transformer"
	desc = "A large oil-filled transformer with bushings for high-voltage lines. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on. As built it steps high voltage down to medium voltage for a town; Alt-click it while it is off to step a power station's medium voltage up onto a transmission line instead."
	icon_state = "substation"
	base_state = "substation"
	input_tier = POWER_TIER_HV
	output_tier = POWER_TIER_MV
	efficiency = 0.99
	rating = 5000

// ---------------------------------------------------------------- rectifier

/obj/structure/civ_generator/power_converter/mercury_arc
	name = "mercury-arc rectifier"
	desc = "A glass bulb with a pool of mercury at its foot and a ring of anodes above: the arc inside lets current pass only one way, turning alternating current into direct current with no moving parts. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on."
	icon_state = "mercury_arc_rectifier"
	base_state = "mercury_arc_rectifier"
	input_current = POWER_AC
	power_current = POWER_DC
	efficiency = 0.95
	rating = 2000
	reversible = FALSE

#undef POWER_PYLON_SPAN
#undef POWER_PYLON_RISE
