// Prototype tuning. All supported actions use the body's existing stamina stat.
#define EFFORT_LEGACY_RESERVE_MAX 12
#define EFFORT_PUSH_COST 2
#define EFFORT_CONSERVE_COST 0.65
#define EFFORT_PUSH_OUTPUT 1.4
#define EFFORT_CONSERVE_OUTPUT 0.8
#define EFFORT_RECOVERY_TICKS 3

/mob/living/human
	// Absent settings on an older character mean Balanced. Only overrides are stored.
	var/list/stamina_weights
	var/stamina_conserve_ticks = 0
	// Stamina the current mining or chopping action paid when it started, for the
	// well-fed refund when it finishes (resource_work_finished). Never saved.
	var/tmp/resource_stamina_paid = 0
	// Until when that action runs; while it does, its calories are paid by
	// refilling the stamina it spent, not by the heavy-labour rate (human_life.dm).
	var/tmp/resource_stamina_until = 0

/// Returns the selected effort for this activity, including the legacy default.
/mob/living/human/proc/stamina_weight(activity)
	var/value = islist(stamina_weights) && activity ? stamina_weights[activity] : null
	return value == "Conserve" || value == "Push" ? value : "Balanced"

/// Changes one row without spending stamina or changing recent exertion.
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
	var/legacy_spent = effort["reserve_spent"] // required wire field for mixed-version travel; never applied
	var/ticks = effort["conserve_ticks"]
	if (!islist(weights) || weights.len > 4)
		return FALSE
	if (!isnum(legacy_spent) || legacy_spent < 0 || legacy_spent > EFFORT_LEGACY_RESERVE_MAX)
		return FALSE
	if (!isnum(ticks) || ticks != round(ticks) || ticks < 0 || ticks > EFFORT_RECOVERY_TICKS)
		return FALSE
	for (var/activity in weights)
		if (!(activity in list("Work", "Movement", "Power", "Footwork")) || !(weights[activity] in list("Conserve", "Push")))
			return FALSE
	return TRUE

/// Quotes an action's cost without spending stamina or changing recovery.
/mob/living/human/proc/weighted_stamina_cost(activity, base)
	switch (stamina_weight(activity))
		if ("Push")
			return base * EFFORT_PUSH_COST
		if ("Conserve")
			return base * EFFORT_CONSERVE_COST
	return base

/// Checks affordability against ordinary stamina without changing the character.
/mob/living/human/proc/can_exert(activity, base)
	return max(0, stats["stamina"][1]) >= weighted_stamina_cost(activity, base)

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
	stats["stamina"][1] = max(0, stats["stamina"][1] - weighted_stamina_cost(activity, base))
	if (output < 1)
		stamina_conserve_ticks = EFFORT_RECOVERY_TICKS
	return output

// Pay once at action start; exhaustion slows work rather than blocking it.
/proc/resource_power_delay(mob/user, delay, base_cost)
	var/mob/living/human/H = user
	if (!istype(H) || !H.may_do_after || H.incapacitated())
		return delay
	var/before = max(0, H.stats["stamina"][1])
	. = resource_power_pay(H, delay, base_cost)
	H.resource_stamina_paid = max(0, before - max(0, H.stats["stamina"][1]))
	H.resource_stamina_until = world.time + . + 2 SECONDS

/proc/resource_power_pay(mob/living/human/H, delay, base_cost)
	var/effort = H.exert_stamina("Power", base_cost)
	if (effort)
		return delay / effort
	if (H.stamina_weight("Power") == "Push" && H.exert_stamina(null, base_cost))
		to_chat(H, SPAN_NOTICE("You're too winded to push, so you work at your usual pace."))
		return delay
	// Allow basic survival work even exhausted, but spend the stamina that remains.
	H.stats["stamina"][1] = 0
	to_chat(H, SPAN_NOTICE("You're winded, so you take the work slowly."))
	return delay / EFFORT_CONSERVE_OUTPUT

// Call once when a mining or chopping action paid through resource_power_delay
// completes. A well-fed worker gets up to a tenth of what it cost back
// (diet/diet.dm); cancelled work gets nothing.
/proc/resource_work_finished(mob/user)
	var/mob/living/human/H = user
	if (!istype(H))
		return 0
	var/paid = H.resource_stamina_paid
	H.resource_stamina_paid = 0
	if (paid <= 0 || H.stat != CONSCIOUS)
		return 0
	var/refund = paid * H.diet_work_refund_share()
	if (refund <= 0)
		return 0
	var/before = H.stats["stamina"][1]
	H.stats["stamina"][1] = min(before + refund, max(before, H.diet_stamina_cap()))
	return H.stats["stamina"][1] - before

/// Quotes the running pace without consuming stamina.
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
		stats["stamina"][1] = max(0, stats["stamina"][1] - base)
	return 1

/// Advances the temporary recovery penalty after conserved effort.
/mob/living/human/proc/settle_stamina_recovery(before, recovering)
	if (!stamina_conserve_ticks)
		return
	stamina_conserve_ticks = max(0, stamina_conserve_ticks - 1)
	var/gain = stats["stamina"][1] - before
	if (recovering && gain > 0)
		stats["stamina"][1] = before + gain * 0.75

/// Player verb that opens the independent stamina effort controls.
/mob/living/human/verb/stamina_menu()
	set name = "Stamina"
	set category = "IC"
	set desc = "Choose your effort for work, running, attacks and footwork."
	ui_interact(src, "stamina")

/// Builds the existing TGUI panel's rows for this body.
/mob/living/human/proc/stamina_sections()
	var/list/activities = list(
		"Work" = "Push removes the extra delay of carrying someone at a run and pumps 40% more water per stroke.",
		"Movement" = "Push cuts the running part of each step's delay by about 29%. Terrain can still slow you.",
		"Power" = "Push chops and mines about 29% sooner. Paid melee swings hit 40% harder and recover 20% sooner. Conserve takes 25% longer for 35% less stamina.",
		"Footwork" = "Push gets you up about 29% sooner, cuts the retry cooldown to 10 seconds, and can add 20 points to dodge chance.",
	)
	var/list/rows = list()
	for (var/activity in activities)
		var/list/buttons = list()
		for (var/weight in list("Conserve", "Balanced", "Push"))
			buttons += list(panel_button(weight, "effort_[lowertext(activity)]", weight, FALSE, weight == stamina_weight(activity)))
		rows += list(panel_item(activity, activities[activity], buttons))
	var/list/pools = list(panel_row("Stamina", "[round(stats["stamina"][1], 0.1)] / [diet_stamina_cap()]"))
	return list(panel_section("Available effort", rows = pools, notes = list("All four activities spend from this same stamina bar.")), panel_section("Effort by activity", items = rows, notes = list("Conserve: trade speed or force for lower stamina cost. Recovery briefly slows after conserved effort. Balanced: work at a steady pace. Push: pay double stamina for a stronger burst. Unfunded Push falls back to ordinary effort when possible. Mining and chopping spend Power stamina, and recovery pauses while you work.", "Sitting in a chair or on a bench recovers stamina faster; a padded seat recovers it faster still.")))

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

#undef EFFORT_LEGACY_RESERVE_MAX
#undef EFFORT_PUSH_COST
#undef EFFORT_CONSERVE_COST
#undef EFFORT_PUSH_OUTPUT
#undef EFFORT_CONSERVE_OUTPUT
#undef EFFORT_RECOVERY_TICKS
