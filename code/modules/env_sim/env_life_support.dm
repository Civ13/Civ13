// ============================================================
// Environmental simulation - Zone-attached Life Support Machinery
// ------------------------------------------------------------
// Compact machines that attach to /datum/env_zone (Z.devices) and step
// via env_step(dt) only when the zone is awake and the machine is operational,
// idling at zero work once targets are satisfied.
// Zero per-turf loops; zero CanPass/CheckExit/parent_type overrides.
// ============================================================

#define ENV_VENT_DEFAULT_RATE_MOL 200
#define ENV_VENT_INTERNAL_O2 400
#define ENV_VENT_INTERNAL_N2 1500
#define ENV_SCRUB_DEFAULT_RATE_MOL 25
#define ENV_SCRUB_CO2_TARGET_KPA 0.5
#define ENV_SCRUB_TOX_TARGET_KPA 0
#define ENV_SCRUB_FILTER_CAP_MOL 500
#define ENV_THERMAL_DEFAULT_RATE_K 6
#define ENV_BILGE_DEFAULT_RATE_TILES 0.5

// ---------------------------------------------------------------- Shared helpers

/// Returns TRUE when electrical power is available to machine M.
/proc/env_machine_has_power(obj/M, requires_cable = FALSE)
	if (!istype(M) || !M.powered)
		return FALSE
	if (M.powersource)
		return M.draw_cable_power()
	return !requires_cable

/// Cables machine M to a power cable placed from coil CC by user. Returns TRUE when handled.
/proc/env_machine_cable_attackby(obj/M, obj/item/W, mob/user)
	if (!istype(W, /obj/item/stack/cable_coil))
		return FALSE
	if (M.powersource)
		to_chat(user, SPAN_WARNING("The unit is already cabled."))
		return TRUE
	var/obj/item/stack/cable_coil/CC = W
	var/obj/structure/cable/CB = CC.place_turf(get_turf(M), user, turn(get_dir(user, M), 180))
	if (!CB)
		return TRUE
	SET_LAZY_ON(M, powersource, CB)
	CB.connections |= M
	for (var/obj/structure/cable/N in range(1, CB))
		if (N != CB && N.cable_color == CB.cable_color && N.tiledir == CB.tiledir && ((CB.tiledir == "horizontal" && N.y == CB.y) || (CB.tiledir == "vertical" && N.x == CB.x)))
			CB.connections |= N
			N.connections |= CB
	CB.rebuild_supply()
	to_chat(user, SPAN_NOTICE("You cable \the [M]."))
	return TRUE

/// Registers device D in zone Z (detaching from old_zone if different) and wakes Z when wake_now is TRUE.
/proc/env_device_bind_zone(datum/D, datum/env_zone/old_zone, datum/env_zone/Z, wake_now = FALSE)
	if (istype(old_zone) && old_zone != Z && islist(old_zone.devices))
		old_zone.devices -= D
	if (!istype(Z) || QDELETED(Z))
		return null
	if (!islist(Z.devices))
		Z.devices = list()
	Z.devices |= D
	if (wake_now)
		Z.wake()
	return Z

/// Resolves the live zone for atom A, automatically rebinding after topology splits/merges.
/proc/env_device_resolve_zone(atom/A, datum/env_zone/current_zone, wake_now = FALSE)
	var/turf/T = get_turf(A)
	if (isturf(T))
		var/datum/env_zone/found = env_zone_at(T, storey_of(A), FALSE)
		if (istype(found) && !QDELETED(found))
			if (found != current_zone)
				return env_device_bind_zone(A, current_zone, found, wake_now)
			if (!islist(found.devices))
				found.devices = list()
			found.devices |= A
			return found
	if (istype(current_zone) && !QDELETED(current_zone))
		return current_zone
	if (isturf(T))
		var/datum/env_zone/built = env_zone_at(T, storey_of(A), TRUE)
		return env_device_bind_zone(A, current_zone, built, wake_now)
	return null

/// Attaches node N to pipe network net (detaching from old_net if different).
/proc/env_device_bind_pipe(datum/node, datum/env_pipe_net/old_net, datum/env_pipe_net/net)
	if (istype(old_net) && old_net != net && islist(old_net.nodes))
		old_net.nodes -= node
	if (!istype(net) || QDELETED(net))
		return null
	if (!islist(net.nodes))
		net.nodes = list()
	net.nodes |= node
	return net

// ---------------------------------------------------------------- Air Vent

/obj/machinery/env_vent
	name = "air vent"
	desc = "Supplies breathable air into a sealed room up to its target pressure."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "vent"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	powerneeded = 5
	powered = TRUE
	var/enabled = TRUE
	var/requires_cable = FALSE
	/// Target room pressure in kPa.
	var/target_pressure_kpa = ENV_ONE_ATM_KPA
	/// Maximum molar supply rate (mol/s).
	var/supply_rate_mol = ENV_VENT_DEFAULT_RATE_MOL
	/// Supply gas temperature (K) when drawing from the internal reserve.
	var/target_temp_k = ENV_T20C
	/// Internal O2 reserve (moles) used when no pipe_net is connected.
	var/internal_o2 = ENV_VENT_INTERNAL_O2
	/// Internal N2 reserve (moles) used when no pipe_net is connected.
	var/internal_n2 = ENV_VENT_INTERNAL_N2
	/// Desired O2 mole fraction when drawing from the internal reserve.
	var/o2_ratio = 0.21
	var/tmp/datum/env_zone/attached_zone = null
	var/tmp/datum/env_pipe_net/pipe_net = null

/obj/machinery/env_vent/persistence_runtime_var(key)
	return (key in list("attached_zone", "pipe_net")) || ..()

/obj/machinery/env_vent/New()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()

/obj/machinery/env_vent/after_load()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()

/obj/machinery/env_vent/Destroy()
	detach_zone()
	pipe_net = env_device_bind_pipe(src, pipe_net, null)
	return ..()

/obj/machinery/env_vent/proc/has_power()
	return env_machine_has_power(src, requires_cable)

/obj/machinery/env_vent/proc/is_operational()
	return enabled && anchored && has_power()

/obj/machinery/env_vent/proc/attach_zone(datum/env_zone/Z = null)
	if (!istype(Z))
		var/turf/T = get_turf(src)
		if (isturf(T))
			Z = env_zone_at(T, storey_of(src), TRUE)
	attached_zone = env_device_bind_zone(src, attached_zone, Z, is_operational())
	return attached_zone

/obj/machinery/env_vent/proc/detach_zone()
	attached_zone = env_device_bind_zone(src, attached_zone, null, FALSE)

/obj/machinery/env_vent/proc/resolve_zone()
	attached_zone = env_device_resolve_zone(src, attached_zone, is_operational())
	return attached_zone

/obj/machinery/env_vent/proc/connect_pipe_net(datum/env_pipe_net/N)
	pipe_net = env_device_bind_pipe(src, pipe_net, N)
	var/datum/env_zone/Z = resolve_zone()
	if (Z && is_operational())
		Z.wake()
	return pipe_net

/obj/machinery/env_vent/proc/set_enabled(state)
	enabled = state ? TRUE : FALSE
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return enabled

/obj/machinery/env_vent/proc/set_powered(state)
	powered = state ? TRUE : FALSE
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return powered

/// Supplies O2/N2 into the attached zone up to target_pressure_kpa. Returns TRUE while active.
/obj/machinery/env_vent/proc/env_step(dt = 1)
	if (!is_operational() || !isnum(dt) || dt <= 0)
		return FALSE
	var/datum/env_zone/Z = resolve_zone()
	if (!Z)
		return FALSE
	var/cur_p = Z.pressure_kpa()
	var/deficit_p = target_pressure_kpa - cur_p
	if (deficit_p <= ENV_EPSILON_KPA)
		return FALSE

	var/supply_temp = pipe_net ? max(ENV_TCMB, pipe_net.temp_k) : max(ENV_TCMB, target_temp_k)
	var/need_mol = (deficit_p * Z.air_volume_m3() * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * supply_temp)
	var/want = min(need_mol, supply_rate_mol * dt)
	if (want <= 0)
		return FALSE

	if (pipe_net)
		var/list/removed = pipe_net.remove_gas(want)
		if (!islist(removed) || removed.len < 5)
			return FALSE
		var/got = removed[1] + removed[2] + removed[3] + removed[4]
		if (got <= 0)
			return FALSE
		Z.add_gas(removed[1], removed[2], removed[3], removed[4], removed[5])
		return TRUE

	var/avail = internal_o2 + internal_n2
	if (avail <= 0)
		return FALSE
	var/take = min(want, avail)
	var/want_o2 = take * clamp(o2_ratio, 0, 1)
	var/take_o2 = min(internal_o2, want_o2)
	var/take_n2 = min(internal_n2, take - take_o2)
	if (take_o2 + take_n2 < take)
		var/rem = take - (take_o2 + take_n2)
		if (internal_o2 - take_o2 > 0)
			var/extra_o2 = min(internal_o2 - take_o2, rem)
			take_o2 += extra_o2
			rem -= extra_o2
		if (rem > 0 && internal_n2 - take_n2 > 0)
			take_n2 += min(internal_n2 - take_n2, rem)
	if (take_o2 + take_n2 <= 0)
		return FALSE
	internal_o2 = max(0, internal_o2 - take_o2)
	internal_n2 = max(0, internal_n2 - take_n2)
	Z.add_gas(take_o2, take_n2, 0, 0, target_temp_k)
	return TRUE

/obj/machinery/env_vent/attackby(obj/item/W as obj, mob/user as mob)
	if (env_machine_cable_attackby(src, W, user))
		var/datum/env_zone/Z = resolve_zone()
		if (Z && is_operational())
			Z.wake()
		return
	return ..()

/obj/machinery/env_vent/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	set_enabled(!enabled)
	to_chat(user, SPAN_NOTICE("You switch \the [src] [enabled ? "on" : "off"]."))

/obj/machinery/env_vent/examine(mob/user, distance = -1)
	..(user, distance)
	var/supply_txt = pipe_net ? "pipe network ([round(pipe_net.pressure_kpa(), 0.1)] kPa)" : "internal reserve ([round(internal_o2 + internal_n2, 0.1)] mol)"
	to_chat(user, SPAN_NOTICE("Status: [enabled ? "enabled" : "disabled"]. Power: [has_power() ? "online" : "offline"]. Target pressure: [round(target_pressure_kpa, 0.1)] kPa. Supply: [supply_txt]."))

// ---------------------------------------------------------------- Air Scrubber

/obj/machinery/env_scrubber
	name = "air scrubber"
	desc = "Removes carbon dioxide and toxic gas from a sealed room."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "airfilter2"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	powerneeded = 5
	powered = TRUE
	var/enabled = TRUE
	var/requires_cable = FALSE
	/// Maximum scrubbing throughput (mol/s).
	var/scrub_rate_mol = ENV_SCRUB_DEFAULT_RATE_MOL
	/// Target CO2 partial pressure cap (kPa).
	var/co2_target_kpa = ENV_SCRUB_CO2_TARGET_KPA
	/// Target toxic partial pressure cap (kPa).
	var/toxic_target_kpa = ENV_SCRUB_TOX_TARGET_KPA
	var/scrub_co2 = TRUE
	var/scrub_toxic = TRUE
	/// Internal sorbent filter capacity when no waste pipe_net is attached.
	var/filter_capacity_mol = ENV_SCRUB_FILTER_CAP_MOL
	var/filter_stored_mol = 0
	var/tmp/datum/env_zone/attached_zone = null
	var/tmp/datum/env_pipe_net/pipe_net = null

/obj/machinery/env_scrubber/persistence_runtime_var(key)
	return (key in list("attached_zone", "pipe_net")) || ..()

/obj/machinery/env_scrubber/New()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()
	update_icon()

/obj/machinery/env_scrubber/after_load()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()
	update_icon()

/obj/machinery/env_scrubber/Destroy()
	detach_zone()
	pipe_net = env_device_bind_pipe(src, pipe_net, null)
	return ..()

/obj/machinery/env_scrubber/proc/has_power()
	return env_machine_has_power(src, requires_cable)

/obj/machinery/env_scrubber/proc/is_operational()
	return enabled && anchored && has_power()

/obj/machinery/env_scrubber/proc/attach_zone(datum/env_zone/Z = null)
	if (!istype(Z))
		var/turf/T = get_turf(src)
		if (isturf(T))
			Z = env_zone_at(T, storey_of(src), TRUE)
	attached_zone = env_device_bind_zone(src, attached_zone, Z, is_operational())
	return attached_zone

/obj/machinery/env_scrubber/proc/detach_zone()
	attached_zone = env_device_bind_zone(src, attached_zone, null, FALSE)

/obj/machinery/env_scrubber/proc/resolve_zone()
	attached_zone = env_device_resolve_zone(src, attached_zone, is_operational())
	return attached_zone

/obj/machinery/env_scrubber/proc/connect_pipe_net(datum/env_pipe_net/N)
	pipe_net = env_device_bind_pipe(src, pipe_net, N)
	var/datum/env_zone/Z = resolve_zone()
	if (Z && is_operational())
		Z.wake()
	return pipe_net

/obj/machinery/env_scrubber/proc/set_enabled(state)
	enabled = state ? TRUE : FALSE
	update_icon()
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return enabled

/obj/machinery/env_scrubber/proc/set_powered(state)
	powered = state ? TRUE : FALSE
	update_icon()
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return powered

/obj/machinery/env_scrubber/update_icon()
	icon_state = is_operational() ? "airfilter2" : "airfilter0"

/// Scrubs excess CO2 and toxic gas from the attached zone into waste pipe_net or internal filter.
/obj/machinery/env_scrubber/proc/env_step(dt = 1)
	if (!is_operational() || !isnum(dt) || dt <= 0)
		return FALSE
	var/datum/env_zone/Z = resolve_zone()
	if (!Z)
		return FALSE

	var/denom = ENV_R_IDEAL_GAS * max(ENV_TCMB, Z.temp_k)
	var/vol_l = Z.air_volume_m3() * ENV_LITERS_PER_M3
	var/excess_co2 = scrub_co2 ? max(0, Z.mol_co2 - (co2_target_kpa * vol_l / denom)) : 0
	var/excess_tox = scrub_toxic ? max(0, Z.mol_toxic - (toxic_target_kpa * vol_l / denom)) : 0
	var/total_excess = excess_co2 + excess_tox
	if (total_excess <= 0.0001)
		return FALSE

	var/budget = scrub_rate_mol * dt
	if (!pipe_net)
		budget = min(budget, max(0, filter_capacity_mol - filter_stored_mol))
	if (budget <= 0)
		return FALSE

	var/take = min(total_excess, budget)
	var/rm_co2 = min(Z.mol_co2, take * (excess_co2 / total_excess))
	var/rm_tox = min(Z.mol_toxic, take - rm_co2)
	if (rm_co2 + rm_tox <= 0)
		return FALSE

	var/list/removed = Z.remove_specific_gas(0, 0, rm_co2, rm_tox)
	var/got_co2 = (islist(removed) && removed.len >= 5) ? removed[3] : rm_co2
	var/got_tox = (islist(removed) && removed.len >= 5) ? removed[4] : rm_tox
	var/got_temp = (islist(removed) && removed.len >= 5) ? removed[5] : Z.temp_k
	if (pipe_net)
		pipe_net.add_gas(0, 0, got_co2, got_tox, got_temp)
	else
		filter_stored_mol += got_co2 + got_tox
	return TRUE

/// Purges the internal sorbent filter back to empty.
/obj/machinery/env_scrubber/proc/empty_filter()
	filter_stored_mol = 0
	var/datum/env_zone/Z = resolve_zone()
	if (Z && is_operational())
		Z.wake()

/obj/machinery/env_scrubber/attackby(obj/item/W as obj, mob/user as mob)
	if (env_machine_cable_attackby(src, W, user))
		update_icon()
		var/datum/env_zone/Z = resolve_zone()
		if (Z && is_operational())
			Z.wake()
		return
	return ..()

/obj/machinery/env_scrubber/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	set_enabled(!enabled)
	to_chat(user, SPAN_NOTICE("You switch \the [src] [enabled ? "on" : "off"]."))

/obj/machinery/env_scrubber/examine(mob/user, distance = -1)
	..(user, distance)
	var/out_txt = pipe_net ? "waste pipe" : "internal filter ([round(filter_stored_mol, 0.1)]/[filter_capacity_mol] mol)"
	to_chat(user, SPAN_NOTICE("Status: [enabled ? "enabled" : "disabled"]. Power: [has_power() ? "online" : "offline"]. Scrub rate: [scrub_rate_mol] mol/s. Output: [out_txt]."))

// ---------------------------------------------------------------- Thermal Regulator

/obj/machinery/env_thermal_regulator
	name = "thermal regulator"
	desc = "Heats or cools a sealed room toward a set temperature."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "smes2"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	powerneeded = 10
	powered = TRUE
	var/enabled = TRUE
	var/requires_cable = FALSE
	/// Target zone temperature in Kelvin.
	var/target_temp_k = ENV_T20C
	/// Maximum temperature change rate (K/s).
	var/max_rate_k_per_sec = ENV_THERMAL_DEFAULT_RATE_K
	var/can_heat = TRUE
	var/can_cool = TRUE
	var/tmp/datum/env_zone/attached_zone = null

/obj/machinery/env_thermal_regulator/persistence_runtime_var(key)
	return (key == "attached_zone") || ..()

/obj/machinery/env_thermal_regulator/New()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()

/obj/machinery/env_thermal_regulator/after_load()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()

/obj/machinery/env_thermal_regulator/Destroy()
	detach_zone()
	return ..()

/obj/machinery/env_thermal_regulator/proc/has_power()
	return env_machine_has_power(src, requires_cable)

/obj/machinery/env_thermal_regulator/proc/is_operational()
	return enabled && anchored && has_power()

/obj/machinery/env_thermal_regulator/proc/attach_zone(datum/env_zone/Z = null)
	if (!istype(Z))
		var/turf/T = get_turf(src)
		if (isturf(T))
			Z = env_zone_at(T, storey_of(src), TRUE)
	attached_zone = env_device_bind_zone(src, attached_zone, Z, is_operational())
	return attached_zone

/obj/machinery/env_thermal_regulator/proc/detach_zone()
	attached_zone = env_device_bind_zone(src, attached_zone, null, FALSE)

/obj/machinery/env_thermal_regulator/proc/resolve_zone()
	attached_zone = env_device_resolve_zone(src, attached_zone, is_operational())
	return attached_zone

/obj/machinery/env_thermal_regulator/proc/set_enabled(state)
	enabled = state ? TRUE : FALSE
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return enabled

/obj/machinery/env_thermal_regulator/proc/set_powered(state)
	powered = state ? TRUE : FALSE
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return powered

/// Heats or cools the attached zone toward target_temp_k at bounded rate. Returns TRUE while active.
/obj/machinery/env_thermal_regulator/proc/env_step(dt = 1)
	if (!is_operational() || !isnum(dt) || dt <= 0)
		return FALSE
	var/datum/env_zone/Z = resolve_zone()
	if (!Z)
		return FALSE

	var/goal_k = clamp(target_temp_k, ENV_TCMB, ENV_MAX_TEMP_K)
	var/diff = goal_k - Z.temp_k
	if (abs(diff) <= ENV_EPSILON_K)
		return FALSE
	if (diff > 0 && !can_heat)
		return FALSE
	if (diff < 0 && !can_cool)
		return FALSE

	var/max_step = max_rate_k_per_sec * dt
	var/delta = clamp(diff, -max_step, max_step)
	Z.apply_thermal(delta)
	return TRUE

/obj/machinery/env_thermal_regulator/attackby(obj/item/W as obj, mob/user as mob)
	if (env_machine_cable_attackby(src, W, user))
		var/datum/env_zone/Z = resolve_zone()
		if (Z && is_operational())
			Z.wake()
		return
	return ..()

/obj/machinery/env_thermal_regulator/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	set_enabled(!enabled)
	to_chat(user, SPAN_NOTICE("You switch \the [src] [enabled ? "on" : "off"]."))

/obj/machinery/env_thermal_regulator/examine(mob/user, distance = -1)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("Status: [enabled ? "enabled" : "disabled"]. Power: [has_power() ? "online" : "offline"]. Target temperature: [round(target_temp_k - 273.15, 0.1)] C."))

// ---------------------------------------------------------------- Bilge Pump

/obj/machinery/env_bilge_pump
	name = "bilge pump"
	desc = "Drains floodwater out of a sealed compartment."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "bilge_pump"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	powerneeded = 10
	powered = TRUE
	var/enabled = TRUE
	var/requires_cable = FALSE
	/// Water removed per second (in water_tiles units).
	var/drain_rate_tiles = ENV_BILGE_DEFAULT_RATE_TILES
	/// Cumulative water drained (tiles) for telemetry/readout.
	var/total_drained_tiles = 0
	var/tmp/datum/env_zone/attached_zone = null
	var/tmp/datum/env_pipe_net/pipe_net = null

/obj/machinery/env_bilge_pump/persistence_runtime_var(key)
	return (key in list("attached_zone", "pipe_net")) || ..()

/obj/machinery/env_bilge_pump/New()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()
	update_icon()

/obj/machinery/env_bilge_pump/after_load()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()
	update_icon()

/obj/machinery/env_bilge_pump/Destroy()
	detach_zone()
	pipe_net = env_device_bind_pipe(src, pipe_net, null)
	return ..()

/obj/machinery/env_bilge_pump/proc/has_power()
	return env_machine_has_power(src, requires_cable)

/obj/machinery/env_bilge_pump/proc/is_operational()
	return enabled && anchored && has_power()

/obj/machinery/env_bilge_pump/proc/attach_zone(datum/env_zone/Z = null)
	if (!istype(Z))
		var/turf/T = get_turf(src)
		if (isturf(T))
			Z = env_zone_at(T, storey_of(src), TRUE)
	attached_zone = env_device_bind_zone(src, attached_zone, Z, is_operational())
	return attached_zone

/obj/machinery/env_bilge_pump/proc/detach_zone()
	attached_zone = env_device_bind_zone(src, attached_zone, null, FALSE)

/obj/machinery/env_bilge_pump/proc/resolve_zone()
	attached_zone = env_device_resolve_zone(src, attached_zone, is_operational())
	return attached_zone

/obj/machinery/env_bilge_pump/proc/set_enabled(state)
	enabled = state ? TRUE : FALSE
	update_icon()
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return enabled

/obj/machinery/env_bilge_pump/proc/set_powered(state)
	powered = state ? TRUE : FALSE
	update_icon()
	if (is_operational())
		var/datum/env_zone/Z = resolve_zone()
		if (Z)
			Z.wake()
	return powered

/obj/machinery/env_bilge_pump/update_icon()
	icon_state = is_operational() ? "bilge_pump_on" : "bilge_pump"

/// Drains water_tiles from the attached underwater zone, waking it while draining.
/obj/machinery/env_bilge_pump/proc/env_step(dt = 1)
	if (!is_operational() || !isnum(dt) || dt <= 0)
		return FALSE
	var/datum/env_zone/Z = resolve_zone()
	if (!Z || Z.water_tiles <= ENV_EPSILON_WATER)
		return FALSE

	var/drain = min(Z.water_tiles, drain_rate_tiles * dt)
	if (drain <= 0)
		return FALSE
	Z.remove_water(drain)
	total_drained_tiles += drain
	Z.wake()
	return TRUE

/obj/machinery/env_bilge_pump/attackby(obj/item/W as obj, mob/user as mob)
	if (env_machine_cable_attackby(src, W, user))
		update_icon()
		var/datum/env_zone/Z = resolve_zone()
		if (Z && is_operational())
			Z.wake()
		return
	return ..()

/obj/machinery/env_bilge_pump/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	set_enabled(!enabled)
	to_chat(user, SPAN_NOTICE("You switch \the [src] [enabled ? "on" : "off"]."))

/obj/machinery/env_bilge_pump/examine(mob/user, distance = -1)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("Status: [enabled ? "enabled" : "disabled"]. Power: [has_power() ? "online" : "offline"]. Drain rate: [drain_rate_tiles] tiles/s. Total drained: [round(total_drained_tiles, 0.01)] tiles."))

// ---------------------------------------------------------------- Atmospheric Alarm

/obj/machinery/env_atmos_alarm
	name = "atmospheric alarm"
	desc = "Monitors room pressure, gas mix, and flooding."
	icon = 'icons/obj/structures/airlock_panel.dmi'
	icon_state = "air_alarm"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	powerneeded = 1
	powered = TRUE
	var/enabled = TRUE
	var/requires_cable = FALSE
	/// Current computed tier: "nominal", "warning", "hazard", "breach", or "flooded".
	var/status = "nominal"
	var/last_pressure_kpa = 0
	var/last_o2_kpa = 0
	var/last_co2_kpa = 0
	var/last_toxic_kpa = 0
	var/last_water_fill = 0
	var/tmp/datum/env_zone/attached_zone = null

/obj/machinery/env_atmos_alarm/persistence_runtime_var(key)
	return (key == "attached_zone") || ..()

/obj/machinery/env_atmos_alarm/New()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()
	update_icon()

/obj/machinery/env_atmos_alarm/after_load()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_zone()
	update_icon()

/obj/machinery/env_atmos_alarm/Destroy()
	detach_zone()
	return ..()

/obj/machinery/env_atmos_alarm/proc/has_power()
	return env_machine_has_power(src, requires_cable)

/obj/machinery/env_atmos_alarm/proc/is_operational()
	return enabled && anchored && has_power()

/obj/machinery/env_atmos_alarm/proc/attach_zone(datum/env_zone/Z = null)
	if (!istype(Z))
		var/turf/T = get_turf(src)
		if (isturf(T))
			Z = env_zone_at(T, storey_of(src), TRUE)
	attached_zone = env_device_bind_zone(src, attached_zone, Z, FALSE)
	return attached_zone

/obj/machinery/env_atmos_alarm/proc/detach_zone()
	attached_zone = env_device_bind_zone(src, attached_zone, null, FALSE)

/obj/machinery/env_atmos_alarm/proc/resolve_zone()
	attached_zone = env_device_resolve_zone(src, attached_zone, FALSE)
	return attached_zone

/// Evaluates zone Z (or the attached zone) and returns the computed alarm tier string.
/obj/machinery/env_atmos_alarm/proc/evaluate_zone(datum/env_zone/Z = null)
	if (!istype(Z))
		Z = resolve_zone()
	if (!istype(Z) || QDELETED(Z))
		status = "breach"
		last_pressure_kpa = 0
		last_o2_kpa = 0
		last_co2_kpa = 0
		last_toxic_kpa = 0
		last_water_fill = 0
		update_icon()
		return status

	last_pressure_kpa = Z.pressure_kpa()
	last_o2_kpa = Z.o2_kpa()
	last_co2_kpa = Z.co2_kpa()
	last_toxic_kpa = Z.toxic_kpa()
	last_water_fill = Z.water_fill()

	var/has_breach = !Z.sealed
	if (!has_breach && islist(Z.portals))
		for (var/datum/env_portal/P in Z.portals)
			if (istype(P) && (P.flags & ENV_PORTAL_BREACH))
				has_breach = TRUE
				break

	if (last_water_fill >= ENV_WATER_DROWN_FILL)
		status = "flooded"
	else if (has_breach || last_pressure_kpa < ENV_PRESSURE_VACUUM_KPA)
		status = "breach"
	else if (last_pressure_kpa < ENV_PRESSURE_LOW_KPA || last_pressure_kpa >= ENV_PRESSURE_CRUSH_KPA || last_o2_kpa < ENV_O2_MIN_KPA || last_co2_kpa >= ENV_CO2_TOX_KPA || last_toxic_kpa >= ENV_TOXIC_WARN_KPA || last_water_fill >= ENV_WATER_WADE_FILL)
		status = "hazard"
	else if (last_pressure_kpa < 80 || last_pressure_kpa >= ENV_PRESSURE_HIGH_KPA || last_o2_kpa < 18 || last_co2_kpa >= ENV_CO2_WARN_KPA || last_water_fill >= 0.1)
		status = "warning"
	else
		status = "nominal"

	update_icon()
	return status

/obj/machinery/env_atmos_alarm/update_icon()
	icon_state = (status == "nominal" || !is_operational()) ? "air_alarm" : "air_alarm_alert"

// Passive observer: updates status when the zone wakes, but returns FALSE so steady rooms sleep.
/obj/machinery/env_atmos_alarm/proc/env_step(dt = 1)
	if (!is_operational())
		return FALSE
	evaluate_zone()
	return FALSE

/obj/machinery/env_atmos_alarm/proc/report_to(mob/user)
	if (!user)
		return
	var/datum/env_zone/Z = resolve_zone()
	evaluate_zone(Z)
	if (!Z)
		to_chat(user, SPAN_DANGER("Status: breach. No sealed room detected at this location."))
		return
	var/msg = "Status: [status]. Pressure: [round(last_pressure_kpa, 0.1)] kPa. O2: [round(last_o2_kpa, 0.1)] kPa. CO2: [round(last_co2_kpa, 0.1)] kPa. Temperature: [round(Z.temp_k - 273.15, 0.1)] C. Flooding: [round(last_water_fill * 100)]%."
	if (status == "breach" || status == "flooded" || status == "hazard")
		to_chat(user, SPAN_DANGER(msg))
	else if (status == "warning")
		to_chat(user, SPAN_WARNING(msg))
	else
		to_chat(user, SPAN_NOTICE(msg))

/obj/machinery/env_atmos_alarm/attackby(obj/item/W as obj, mob/user as mob)
	if (env_machine_cable_attackby(src, W, user))
		update_icon()
		return
	return ..()

/obj/machinery/env_atmos_alarm/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	report_to(user)

/obj/machinery/env_atmos_alarm/examine(mob/user, distance = -1)
	..(user, distance)
	if (user && (distance == -1 || within_reach(src, user, 3)))
		report_to(user)

#undef ENV_VENT_DEFAULT_RATE_MOL
#undef ENV_VENT_INTERNAL_O2
#undef ENV_VENT_INTERNAL_N2
#undef ENV_SCRUB_DEFAULT_RATE_MOL
#undef ENV_SCRUB_CO2_TARGET_KPA
#undef ENV_SCRUB_TOX_TARGET_KPA
#undef ENV_SCRUB_FILTER_CAP_MOL
#undef ENV_THERMAL_DEFAULT_RATE_K
#undef ENV_BILGE_DEFAULT_RATE_TILES
