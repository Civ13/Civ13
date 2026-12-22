// Direct and alternating current on the cable grid (docs/power-grid-service.md,
// "Current").
//
// Every source supplies one kind: dynamos, cells, batteries, solar panels and
// small wind chargers give direct current (DC); alternators, turbines and
// reactor plants give alternating current (AC). A grid carries the kind with
// the most live output. Sources of the other kind on the same cable idle and
// the grid reports them: nothing is damaged. Storage that follows its grid
// (an inverter battery bank, an interconnector) adds to either kind.
//
// Consumers take either kind by default. A few take only one; on a grid of
// the other kind they are refused, not shed. A converter (power_conversion.dm)
// joins a grid of one kind to a grid of the other.

/// What a consumer runs on: POWER_ANY, or only POWER_DC or POWER_AC.
/obj/var/power_current_need = POWER_ANY

// Published by rebuild_supply() on every cable of the grid. Runtime only.
/obj/structure/cable/var/tmp/grid_current = 0 // POWER_DC, POWER_AC or 0 with no source
/obj/structure/cable/var/tmp/grid_mixed_idle = 0 // live output of the other kind left idle
/obj/structure/cable/var/tmp/grid_storage_idle = 0 // DC storage output left idle on an AC grid

/// Returns the current kind this source supplies: POWER_DC, POWER_AC or POWER_FOLLOW.
/obj/proc/supplied_current()
	return POWER_FOLLOW

// An engine wired straight to a cable drives a generator on its shaft: a
// dynamo (DC) unless someone fits an alternator (AC). Saved with the engine.
/obj/structure/engine/var/generator_current = POWER_DC

/obj/structure/engine/supplied_current()
	return generator_current == POWER_AC ? POWER_AC : POWER_DC

/obj/structure/civ_generator/var/power_current = POWER_AC

/obj/structure/civ_generator/supplied_current()
	return power_current

// A vehicle inlet passes on whatever the shore grid carries.
/obj/structure/civ_generator/shore_port/inlet/supplied_current()
	var/obj/structure/cable/shore = peer?.powersource
	return shore ? shore.grid_current : POWER_FOLLOW

/obj/structure/battery/var/power_current = POWER_DC

/obj/structure/battery/supplied_current()
	return power_current

// A plug-in adapter (power_strips.dm) lets a one-kind appliance run on the
// other kind, drawing a tenth more while it does. Saved with the appliance.
/obj/var/power_adapter = FALSE

/// Returns TRUE when this consumer runs on current of the given kind (0: no source yet).
/obj/proc/runs_on_current(kind)
	return !kind || (power_current_need & kind) || power_adapter

/// Returns the power this consumer reserves on its cable: its need, plus the adapter's loss on the wrong current.
/obj/proc/cable_power_need()
	if (!power_adapter || powerneeded <= 0)
		return powerneeded
	var/obj/structure/cable/C = powersource
	if (!istype(C) || !C.grid_current || (power_current_need & C.grid_current))
		return powerneeded
	return round(powerneeded * POWER_ADAPTER_DRAW, 0.01)

/// Returns a player-facing name for a current kind.
/proc/power_current_text(kind)
	switch (kind)
		if (POWER_AC)
			return "alternating current (AC)"
		if (POWER_DC)
			return "direct current (DC)"
		if (POWER_ANY)
			return "AC or DC"
	return "no current"

// Live output decides the kind; ties go to AC. With nothing live, DC storage
// decides, then whichever kind is connected at all, then the last kind. A bank
// with its own inverter keeps up the kind its grid was built for, so AC
// machinery still runs off it when every generator stops; alone, it gives DC.
/// Returns the current kind a grid carries from its live output by kind and the kinds connected.
/proc/power_grid_current(ac_capacity, dc_capacity, storage_capacity, follow_capacity, present, previous = 0)
	if (ac_capacity > 0 || dc_capacity > 0)
		return ac_capacity >= dc_capacity ? POWER_AC : POWER_DC
	if (storage_capacity > 0)
		return POWER_DC
	if (present == POWER_AC || present == POWER_DC)
		return present
	if (present == POWER_ANY)
		return previous ? previous : POWER_AC
	return follow_capacity > 0 ? POWER_DC : 0

/// Tells user what current a source supplies.
/obj/proc/source_current_examine(mob/user)
	var/kind = supplied_current()
	if (kind == POWER_FOLLOW)
		to_chat(user, "Current: follows its grid (AC or DC).")
		return
	to_chat(user, "Current: [power_current_text(kind)].")
	var/obj/structure/cable/C = powersource
	if (istype(C) && C.grid_current && C.grid_current != kind)
		to_chat(user, SPAN_WARNING("Its grid carries [power_current_text(C.grid_current)], so it sits idle. Put it on a grid of its own kind, or join the two through a converter."))

/// Tells user what current a consumer runs on and whether its grid suits it.
/obj/proc/consumer_current_examine(mob/user)
	if (power_current_need == POWER_ANY)
		return
	if (power_adapter)
		to_chat(user, "Runs on [power_current_text(power_current_need)], with a plug-in adapter fitted for [power_current_text(power_current_need == POWER_DC ? POWER_AC : POWER_DC)].")
		return
	to_chat(user, "Runs on [power_current_text(power_current_need)] only.")
	var/obj/structure/cable/C = powersource
	if (istype(C) && C.grid_current && !runs_on_current(C.grid_current))
		to_chat(user, SPAN_WARNING("Its grid carries [power_current_text(C.grid_current)]. Fit a plug-in adapter to it, or join it to the grid through a converter."))

/// Tells user what current a cable's grid carries and what sits idle.
/obj/structure/cable/proc/grid_current_examine(mob/user)
	to_chat(user, "Current: [power_current_text(grid_current)].")
	if (grid_mixed_idle > 0)
		to_chat(user, SPAN_WARNING("[power_text(grid_mixed_idle)] of [power_current_text(grid_current == POWER_AC ? POWER_DC : POWER_AC)] generation on this grid is idle: AC and DC sources cannot feed one grid. Split them, or join them through a converter."))
	if (grid_storage_idle > 0)
		to_chat(user, SPAN_WARNING("DC storage on this AC grid is idle. Batteries need a converter to an AC grid."))

// ---------------------------------------------------------------- engines

/obj/structure/engine/verb/switch_generator_current()
	set category = null
	set name = "Swap Generator (AC/DC)"
	set src in range(1)

	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (on)
		to_chat(H, SPAN_WARNING("Stop the engine before you swap its generator."))
		return
	generator_current = supplied_current() == POWER_AC ? POWER_DC : POWER_AC
	to_chat(H, "You couple [generator_current == POWER_AC ? "an alternator (AC)" : "a dynamo (DC)"] to [src]'s shaft.")
	for (var/obj/structure/cable/C in connections)
		C.rebuild_supply()

// A shore outlet supplies nothing itself; the vehicle inlet passes power on.
/obj/structure/civ_generator/shore_port/outlet/supplied_current()
	return POWER_FOLLOW
