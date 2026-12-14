// Voltage tiers on the cable grid (docs/power-grid-service.md, "Voltage").
//
// Ordinary cable is low voltage (LV): machines, outlets and buildings. Medium
// voltage (MV) cable carries power across a town with a hundredth of the loss,
// and high voltage (HV) a hundredth again. Cables of different tiers never
// join, even end to end or over an overhead wire. Machines draw only from LV
// cable, or from MV cable through a distribution transformer. A step-up
// transformer (a converter, power_conversion.dm) carries alternating current
// between tiers; direct current cannot be transformed.
//
// Every tile of cable loses a little of the supply, more as the grid's load
// rises (resistive loss): POWER_LV_LOSS_PER_TILE at full load on LV copper.
// Direct current loses less of it on the same cable than alternating current
// (no reactive or skin loss), but only AC steps up through a transformer: AC
// goes further by changing voltage, DC goes further on a given line, which is
// what makes HVDC links (power_electronics.dm) worth their converter stations.

/obj/structure/cable/var/voltage_tier = POWER_TIER_LV

/// Returns the share of the supply one cable tile of a tier loses at full load.
/proc/power_tier_loss(tier)
	switch (tier)
		if (POWER_TIER_MV)
			return POWER_LV_LOSS_PER_TILE / POWER_TIER_LOSS_STEP
		if (POWER_TIER_HV)
			return POWER_LV_LOSS_PER_TILE / (POWER_TIER_LOSS_STEP * POWER_TIER_LOSS_STEP)
	return POWER_LV_LOSS_PER_TILE

/// Returns the share of a line's AC loss that a grid carrying current kind loses.
/proc/power_current_line_factor(kind)
	return kind == POWER_DC ? POWER_DC_LINE_LOSS_FACTOR : 1

/// Returns a player-facing name for a voltage tier.
/proc/power_tier_text(tier)
	switch (tier)
		if (POWER_TIER_MV)
			return "medium voltage (11 kV)"
		if (POWER_TIER_HV)
			return "high voltage (132 kV)"
	return "low voltage (230 V)"

/// Returns a short label for a voltage tier.
/proc/power_tier_short(tier)
	switch (tier)
		if (POWER_TIER_MV)
			return "MV"
		if (POWER_TIER_HV)
			return "HV"
	return "LV"

/// Returns the coil type for cable of a higher tier's colour, or null for ordinary cable.
/proc/cable_tier_coil_type(cable_color)
	switch (cable_color)
		if ("mv")
			return /obj/item/stack/cable_coil/medium_voltage
		if ("hv")
			return /obj/item/stack/cable_coil/high_voltage
		if ("subsea_hv")
			return /obj/item/stack/cable_coil/subsea/high_voltage
	return null

/// Tells user the cable's tier and the grid's line loss.
/obj/structure/cable/proc/grid_voltage_examine(mob/user)
	to_chat(user, "Voltage: [power_tier_text(voltage_tier)]. Line loss on this grid: [round(grid_wire_loss * 100, 0.1)]%.")
	if (voltage_tier != POWER_TIER_LV)
		to_chat(user, "Machines cannot draw from it directly: feed them through a distribution transformer or step it down to low voltage.")

// ---------------------------------------------------------------- MV cable

/obj/structure/cable/medium_voltage
	name = "medium-voltage cable"
	desc = "A thick, heavily insulated cable for distributing power across a town at medium voltage. It joins only other medium-voltage cable; step the power up to it, and down from it, with transformers."
	cable_color = "mv"
	color = "#3a3226"
	voltage_tier = POWER_TIER_MV

/obj/item/stack/cable_coil/medium_voltage
	name = "medium-voltage cable coil"
	singular_name = "medium-voltage cable piece"
	desc = "A coil of thick, heavily insulated medium-voltage cable. Lay it like any cable. It joins only medium-voltage cable."
	cable_color = "mv"
	color = "#3a3226"
	cable_type = /obj/structure/cable/medium_voltage

// ---------------------------------------------------------------- transformers

// A distribution transformer (power_points.dm) steps medium voltage down for
// the machines around it; outlets and poles serve low-voltage cable only.
/// Returns TRUE when this power point can serve machines from cable of the given tier.
/obj/structure/power_point/proc/steps_down_from(tier)
	return FALSE

/obj/structure/power_point/transformer/steps_down_from(tier)
	return tier == POWER_TIER_MV

/// Tells user when this power point cannot serve from its cable's tier.
/obj/structure/power_point/proc/voltage_examine(mob/user)
	if (!powersource || powersource.voltage_tier == POWER_TIER_LV)
		return
	if (steps_down_from(powersource.voltage_tier))
		to_chat(user, "It steps the [power_tier_text(powersource.voltage_tier)] under it down for the machines around it.")
	else
		to_chat(user, SPAN_WARNING("It stands on [power_tier_text(powersource.voltage_tier)] cable and cannot feed machines from it."))

/obj/structure/civ_generator/power_converter/transformer
	name = "step-up transformer"
	desc = "An oil-filled power transformer: alternating current in, alternating current out at another voltage. Secure it, lay its input cable on the tile behind it and its output cable under it, then switch it on. As built it steps low voltage up to medium voltage; Alt-click it while it is off to step down instead."
	icon_state = "step_up_transformer"
	base_state = "step_up_transformer"
	input_current = POWER_AC
	power_current = POWER_AC
	input_tier = POWER_TIER_LV
	output_tier = POWER_TIER_MV
	efficiency = 0.98
	rating = 500
	reversible = TRUE
	has_on_state = FALSE

// ---------------------------------------------------------------- concrete pole

/obj/structure/power_point/pole/concrete
	name = "concrete pole"
	desc = "A reinforced concrete pole with a crossarm and insulators for overhead lines. Secure it on a cable with a wrench; it feeds machines within three tiles of low-voltage cable, and a cable coil runs an overhead wire to another pole up to twelve tiles away (wires reach only as far as the shorter pole allows)."
	icon = 'icons/obj/power_grid.dmi'
	icon_state = "concrete_pole"
	base_state = ""

/obj/structure/power_point/pole/concrete/secured
	anchored = TRUE

/obj/structure/power_point/pole/concrete/span_reach()
	return 12

/obj/structure/power_point/pole/concrete/max_pole_height()
	return 3
