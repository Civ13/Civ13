// Prototype tuning. All supported actions use the body's existing stamina stat.
#define EFFORT_RESERVE 12
#define EFFORT_PUSH_COST 1.5
#define EFFORT_CONSERVE_COST 0.65
#define EFFORT_PUSH_OUTPUT 1.2
#define EFFORT_CONSERVE_OUTPUT 0.8
#define EFFORT_RECOVERY_TICKS 3

/mob/living/human
	// Absent settings on an older character mean Balanced. Only overrides are stored.
	var/list/stamina_weights
	var/stamina_reserve_spent = 0
	var/stamina_conserve_ticks = 0

/// Returns the selected effort for this activity, including the legacy default.
/mob/living/human/proc/stamina_weight(activity)
	var/value = islist(stamina_weights) && activity ? stamina_weights[activity] : null
	return value == "Conserve" || value == "Push" ? value : "Balanced"

/// Changes one row without touching either pool or its recovery.
/mob/living/human/proc/set_stamina_weight(activity, weight)
	if (!(activity in list("Work", "Movement", "Power", "Footwork")) || !(weight in list("Conserve", "Balanced", "Push")))
		return FALSE
	if (weight == "Balanced")
		if (stamina_weights)
			stamina_weights -= activity
	else
		if (!islist(stamina_weights))
			stamina_weights = list()
		stamina_weights[activity] = weight
	return TRUE

/// Checks a complete effort record before a region accepts custody of the body.
/proc/region_travel_stamina_valid(list/effort)
	if (!islist(effort) || effort.len != 3)
		return FALSE
	var/list/weights = effort["weights"]
	var/spent = effort["reserve_spent"]
	var/ticks = effort["conserve_ticks"]
	if (!islist(weights) || weights.len > 4)
		return FALSE
	if (!isnum(spent) || spent < 0 || spent > EFFORT_RESERVE)
		return FALSE
	if (!isnum(ticks) || ticks != round(ticks) || ticks < 0 || ticks > EFFORT_RECOVERY_TICKS)
		return FALSE
	for (var/activity in weights)
		if (!(activity in list("Work", "Movement", "Power", "Footwork")) || !(weights[activity] in list("Conserve", "Push")))
			return FALSE
	return TRUE

/// Returns the remaining shared reserve in stamina points.
/mob/living/human/proc/stamina_reserve_left()
	return clamp(EFFORT_RESERVE - stamina_reserve_spent, 0, EFFORT_RESERVE)

/// Positions the HUD notch under the ordinary stamina bar while reserve is in use.
/mob/living/human/proc/stamina_reserve_marker(width)
	return stamina_reserve_spent > 0 ? round((width - 1) * stamina_reserve_left() / EFFORT_RESERVE) : -1

/// Quotes an action's cost without spending stamina or changing recovery.
/mob/living/human/proc/weighted_stamina_cost(activity, base)
	switch (stamina_weight(activity))
		if ("Push")
			return base * EFFORT_PUSH_COST
		if ("Conserve")
			return base * EFFORT_CONSERVE_COST
	return base

/// Checks affordability without changing the character, including any available Push reserve.
/mob/living/human/proc/can_exert(activity, base)
	var/available = max(0, stats["stamina"][1])
	if (stamina_weight(activity) == "Push")
		available += stamina_reserve_left()
	return available >= weighted_stamina_cost(activity, base)

/// Returns the output available for this action without reserving or spending anything.
/mob/living/human/proc/quoted_stamina_effort(activity, base)
	if (base <= 0)
		return 1
	if (!can_exert(activity, base))
		return 0
	switch (stamina_weight(activity))
		if ("Push")
			return EFFORT_PUSH_OUTPUT
		if ("Conserve")
			return EFFORT_CONSERVE_OUTPUT
	return 1

/// Pays the whole cost once. Returns the output multiplier purchased, or zero on exhaustion.
/mob/living/human/proc/exert_stamina(activity, base)
	if (base <= 0)
		return 1
	var/output = quoted_stamina_effort(activity, base)
	if (!output)
		return 0
	var/cost = weighted_stamina_cost(activity, base)
	var/normal = min(max(0, stats["stamina"][1]), cost)
	stats["stamina"][1] = max(0, stats["stamina"][1] - normal)
	if (cost > normal)
		stamina_reserve_spent = min(EFFORT_RESERVE, stamina_reserve_spent + (cost - normal))
	if (output < 1)
		stamina_conserve_ticks = EFFORT_RECOVERY_TICKS
	return output

// Pay once at action start; exhaustion slows work rather than blocking it.
/proc/resource_power_delay(mob/user, delay, base_cost)
	var/mob/living/human/H = user
	if (!istype(H) || !H.may_do_after || H.incapacitated())
		return delay
	var/effort = H.exert_stamina("Power", base_cost)
	if (effort)
		return delay / effort
	if (H.stamina_weight("Power") == "Push" && H.exert_stamina(null, base_cost))
		to_chat(H, SPAN_NOTICE("You're too winded to push, so you work at your usual pace."))
		return delay
	to_chat(H, SPAN_NOTICE("You're winded, so you take the work slowly."))
	return delay / EFFORT_CONSERVE_OUTPUT

/// Checks whether a runner at zero normal stamina can fund another ordinary step.
/mob/living/human/proc/can_run_on_reserve()
	return stamina_weight("Movement") == "Push" && can_exert("Movement", find_trait("Flat Footed") ? 2 : 1)

/// Quotes the running pace without consuming either pool.
/mob/living/human/proc/running_effort_quote(base)
	if (stamina_weight("Movement") == "Balanced")
		return 1
	var/pace = quoted_stamina_effort("Movement", base)
	return pace ? pace : 1

/// Pays for a running step. Exhausted runners keep the ordinary game's running pace.
/mob/living/human/proc/pay_running_effort(base)
	if (stamina_weight("Movement") != "Balanced")
		var/pace = exert_stamina("Movement", base)
		if (pace)
			return pace
	if (stats["stamina"][1] > 0)
		stats["stamina"][1] -= base
	return 1

/// Settles a normal Life recovery tick. The reserve starts refilling on a tick that began full.
/mob/living/human/proc/settle_stamina_recovery(before, recovering)
	if (!stamina_conserve_ticks && !stamina_reserve_spent)
		return
	var/factor = stamina_conserve_ticks > 0 ? 0.75 : 1
	stamina_conserve_ticks = max(0, stamina_conserve_ticks - 1)
	if (!recovering)
		return
	var/gain = stats["stamina"][1] - before
	if (gain > 0 && factor < 1)
		stats["stamina"][1] = before + gain * factor
	else if (stamina_reserve_spent && before >= diet_stamina_cap() && stats["stamina"][1] >= diet_stamina_cap())
		var/refill = round(stats["stamina"][2] * 0.02 * diet_recovery_factor())
		stamina_reserve_spent = max(0, stamina_reserve_spent - refill * factor)

/// Player verb that opens the independent stamina effort controls.
/mob/living/human/verb/stamina_menu()
	set name = "Stamina"
	set category = "IC"
	set desc = "Choose your effort for work, running, attacks and footwork."
	ui_interact(src, "stamina")

/// Builds the existing TGUI panel's rows for this body.
/mob/living/human/proc/stamina_sections()
	var/list/activities = list("Work" = "Carry someone at a run. Push also pumps more water per stroke.", "Movement" = "Running pace, including sprints.", "Power" = "Chopping and mining speed, and the force of deliberate melee swings. Push takes about 17% less time for 50% more stamina; Conserve takes 25% longer for 35% less.", "Footwork" = "Get up more slowly or quickly. Push can buy a better dodge attempt.")
	var/list/rows = list()
	for (var/activity in activities)
		var/list/buttons = list()
		for (var/weight in list("Conserve", "Balanced", "Push"))
			buttons += list(panel_button(weight, "effort_[lowertext(activity)]", weight, FALSE, weight == stamina_weight(activity)))
		rows += list(panel_item(activity, activities[activity], buttons))
	var/list/pools = list(panel_row("Stamina", "[round(stats["stamina"][1], 0.1)] / [diet_stamina_cap()]"), panel_row("Shared reserve", "[round(stamina_reserve_left(), 0.1)] / [EFFORT_RESERVE]"))
	return list(panel_section("Available effort", rows = pools, notes = list("The reserve refills after normal stamina. Push uses it only when ordinary stamina runs short.")), panel_section("Effort by activity", items = rows, notes = list("Conserve: trade speed or force for lower stamina cost. Recovery briefly slows after conserved effort. Balanced: work at a steady pace. Push: spend more stamina to finish sooner or hit harder.")))

/mob/living/human/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE, datum/nanoui/master_ui = null, datum/topic_state/state = default_state)
	if (ui_key != "stamina")
		return ..()
	if (user != src)
		return
	return open_tgui(user, ui_key, "panel.tmpl", "Stamina", 760, 620, list("sections" = stamina_sections()), ui, force_open, interactive_state, TRUE, TRUE)

/mob/living/human/ui_actions(ui_key)
	if (ui_key == "stamina")
		return list("effort_work", "effort_movement", "effort_power", "effort_footwork")
	return ..()

/mob/living/human/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (ui?.ui_key != "stamina")
		return ..()
	if (user != src || ui.user != src || ui.src_object != src || !(action in ui_actions("stamina")))
		return FALSE
	return set_stamina_weight(capitalize(copytext(action, 8)), params["value"])

#undef EFFORT_RESERVE
#undef EFFORT_PUSH_COST
#undef EFFORT_CONSERVE_COST
#undef EFFORT_PUSH_OUTPUT
#undef EFFORT_CONSERVE_OUTPUT
#undef EFFORT_RECOVERY_TICKS
