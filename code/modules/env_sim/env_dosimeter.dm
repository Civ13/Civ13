// ============================================================
// Environmental simulation - Personal dosimeter / Geiger counter
// ------------------------------------------------------------
// Pure pull-based radiation detector: samples env_rad_sample_at() on demand
// (click, examine, or explicit sample() call), applies LPFILTER smoothing via
// env_rad_geiger_smooth(), and classifies into ENV_RAD_TIER_*.
// Zero always-on per-tick polling loops or timers.
// ============================================================

/obj/item/env_dosimeter
	name = "personal dosimeter"
	desc = "Measures local and solar radiation rates on demand."
	icon = 'icons/obj/device.dmi'
	icon_state = "geiger_off"
	item_state = "multitool"
	slot_flags = SLOT_BELT | SLOT_POCKET
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE
	/// Smoothed total dose rate from env_rad_geiger_smooth().
	var/smoothed_rate = 0
	/// Most recent instantaneous total dose rate.
	var/last_raw_rate = 0
	/// Most recent instantaneous solar dose rate.
	var/last_solar_rate = 0
	/// Most recent instantaneous local-source dose rate.
	var/last_local_rate = 0
	/// Most recent shielding attenuation fraction (0..1).
	var/last_shield = 0
	/// Most recent solar state (ENV_SOLAR_*).
	var/last_solar_state = ENV_SOLAR_CALM
	/// Most recent discrete tier (ENV_RAD_TIER_*).
	var/last_tier = ENV_RAD_TIER_SAFE
	/// Cumulative dose integrated across on-demand samples.
	var/cumulative_dose = 0
	/// Runtime timestamp of last sample (not persisted).
	var/tmp/last_sample_time = 0

/obj/item/env_dosimeter/persistence_runtime_var(key)
	return (key == "last_sample_time") || ..()

/// Returns the human-readable label for a discrete ENV_RAD_TIER_* value.
/obj/item/env_dosimeter/proc/tier_label(tier = last_tier)
	switch (tier)
		if (ENV_RAD_TIER_ELEVATED)
			return "elevated"
		if (ENV_RAD_TIER_HAZARD)
			return "hazard"
		if (ENV_RAD_TIER_CRITICAL)
			return "critical"
	return "safe"

/// Returns the human-readable label for an ENV_SOLAR_* state.
/obj/item/env_dosimeter/proc/solar_label(state = last_solar_state)
	switch (state)
		if (ENV_SOLAR_ELEVATED)
			return "elevated"
		if (ENV_SOLAR_CME_WARNING)
			return "CME warning"
		if (ENV_SOLAR_CME_STORM)
			return "CME storm"
	return "calm"

/// Pulls a fresh radiation reading at the dosimeter's current turf and storey,
/// smooths it with env_rad_geiger_smooth(), updates tier and icon, and returns the sample list.
/obj/item/env_dosimeter/proc/sample(dt = null)
	var/turf/T = get_turf(src)
	if (!isturf(T))
		return null
	var/step_dt = dt
	if (!isnum(step_dt) || step_dt <= 0)
		step_dt = last_sample_time ? clamp((world.time - last_sample_time) / 10, 0.1, 30) : 1
	last_sample_time = world.time

	var/list/S = env_rad_sample_at(T, storey_of(src))
	if (!islist(S))
		return null
	last_solar_rate = isnum(S["solar_rate"]) ? S["solar_rate"] : 0
	last_local_rate = isnum(S["local_rate"]) ? S["local_rate"] : 0
	last_raw_rate = isnum(S["total_rate"]) ? S["total_rate"] : (last_solar_rate + last_local_rate)
	last_shield = isnum(S["shield"]) ? S["shield"] : 0
	last_solar_state = isnum(S["solar_state"]) ? S["solar_state"] : ENV_SOLAR_CALM

	smoothed_rate = env_rad_geiger_smooth(smoothed_rate, last_raw_rate, step_dt)
	cumulative_dose += max(0, last_raw_rate) * step_dt
	last_tier = env_rad_classify_tier(smoothed_rate)
	update_icon()
	return S

/// Pulls a fresh reading on demand and returns the smoothed dose rate scalar.
/obj/item/env_dosimeter/proc/sample_now(dt = null)
	sample(dt)
	return smoothed_rate

/// Resets the smoothed reading and accumulated dose counter.
/obj/item/env_dosimeter/proc/reset_reading()
	smoothed_rate = 0
	last_raw_rate = 0
	last_solar_rate = 0
	last_local_rate = 0
	last_shield = 0
	last_solar_state = ENV_SOLAR_CALM
	last_tier = ENV_RAD_TIER_SAFE
	cumulative_dose = 0
	last_sample_time = 0
	update_icon()

/obj/item/env_dosimeter/update_icon()
	switch (last_tier)
		if (ENV_RAD_TIER_CRITICAL)
			icon_state = "geiger_on_5"
		if (ENV_RAD_TIER_HAZARD)
			icon_state = "geiger_on_4"
		if (ENV_RAD_TIER_ELEVATED)
			icon_state = "geiger_on_2"
		else
			icon_state = last_sample_time ? "geiger_on_1" : "geiger_off"
	..()

/// Takes an on-demand sample and prints the radiation readout to user.
/obj/item/env_dosimeter/proc/report_to(mob/user)
	if (!user)
		return
	var/list/S = sample()
	if (!islist(S))
		to_chat(user, SPAN_WARNING("The dosimeter cannot take a reading here."))
		return
	var/msg = "Radiation: [round(smoothed_rate, 0.01)] (raw [round(last_raw_rate, 0.01)], solar [round(last_solar_rate, 0.01)], local [round(last_local_rate, 0.01)]). Tier: [tier_label()]. Shielding: [round(last_shield * 100)]%. Solar activity: [solar_label()]. Cumulative dose: [round(cumulative_dose, 0.01)]."
	if (last_tier >= ENV_RAD_TIER_HAZARD)
		to_chat(user, SPAN_DANGER(msg))
	else if (last_tier == ENV_RAD_TIER_ELEVATED)
		to_chat(user, SPAN_WARNING(msg))
	else
		to_chat(user, SPAN_NOTICE(msg))

/obj/item/env_dosimeter/attack_self(mob/user)
	report_to(user)

/obj/item/env_dosimeter/examine(mob/user, distance = -1)
	..(user, distance)
	if (user && (distance == -1 || within_reach(src, user, 3)))
		report_to(user)
