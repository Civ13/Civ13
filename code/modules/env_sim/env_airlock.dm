// ============================================================
// Environmental simulation - Airlock Controller
// ------------------------------------------------------------
// Wraps /datum/env_airlock_fsm ("vacuum" and "wet_dry" modes), linking
// interior/exterior doors, chamber zone, buffer /datum/env_pipe_net, and
// optional bilge pump / flood valve. Executes ENV_AIRLOCK_ACT_* bitmasks
// cleanly with strict dual-door interlock and molar conservation.
// Zero CanPass/CheckExit overrides; zero spawn().
// ============================================================

#define ENV_AIRLOCK_BUFFER_VOL_M3 20
#define ENV_AIRLOCK_BUFFER_SEED_KPA 500
#define ENV_AIRLOCK_DEFAULT_PUMP_MOL 250
#define ENV_AIRLOCK_DEFAULT_FLOOD_TILES 1.0
#define ENV_AIRLOCK_DEFAULT_DRAIN_TILES 1.0

/obj/machinery/env_airlock_controller
	name = "airlock controller"
	desc = "Cycles an airlock chamber between interior and exterior conditions."
	icon = 'icons/obj/structures/airlock_panel.dmi'
	icon_state = "panel_idle"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	powerneeded = 5
	powered = TRUE
	/// Operator switch (TRUE = operational when powered and anchored).
	var/enabled = TRUE
	/// When TRUE, requires a linked powered cable grid.
	var/requires_cable = FALSE
	/// Operating mode passed to /datum/env_airlock_fsm: "vacuum" or "wet_dry".
	var/mode = "vacuum"
	/// Target interior chamber pressure in kPa.
	var/target_pressure_kpa = ENV_ONE_ATM_KPA
	/// Gas pump rate (mol/s) between chamber and buffer pipe net.
	var/pump_rate_mol = ENV_AIRLOCK_DEFAULT_PUMP_MOL
	/// Flood valve rate (water_tiles/s) for wet/dry airlocks.
	var/flood_rate_tiles = ENV_AIRLOCK_DEFAULT_FLOOD_TILES
	/// Drain rate (water_tiles/s) when no external bilge pump is linked.
	var/drain_rate_tiles = ENV_AIRLOCK_DEFAULT_DRAIN_TILES
	/// Optional shared airlock_id for auto-discovering inner/outer /obj/structure/simple_door.
	var/airlock_id = null
	/// When TRUE, door state transitions update immediately without async swing delays.
	var/instant_doors = TRUE
	/// Runtime FSM and linked component references (not persisted).
	var/tmp/datum/env_airlock_fsm/fsm = null
	var/tmp/datum/env_zone/chamber_zone = null
	var/tmp/datum/env_pipe_net/buffer_net = null
	var/tmp/obj/structure/simple_door/inner_door = null
	var/tmp/obj/structure/simple_door/outer_door = null
	var/tmp/obj/machinery/env_bilge_pump/bilge_pump = null
	var/tmp/turf/exterior_turf = null
	var/tmp/last_actions = 0
	var/tmp/inner_door_commanded = FALSE
	var/tmp/outer_door_commanded = FALSE

/obj/machinery/env_airlock_controller/persistence_runtime_var(key)
	return (key in list("fsm", "chamber_zone", "buffer_net", "inner_door", "outer_door", "bilge_pump", "exterior_turf", "last_actions", "inner_door_commanded", "outer_door_commanded")) || ..()

/obj/machinery/env_airlock_controller/New()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		discover_links()
	update_icon()

/obj/machinery/env_airlock_controller/after_load()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		discover_links()
	update_icon()

/obj/machinery/env_airlock_controller/Destroy()
	if (chamber_zone && chamber_zone.devices)
		chamber_zone.devices -= src
	if (buffer_net && buffer_net.nodes)
		buffer_net.nodes -= src
	fsm = null
	chamber_zone = null
	buffer_net = null
	SET_WEAK(inner_door, null)
	SET_WEAK(outer_door, null)
	SET_WEAK(bilge_pump, null)
	exterior_turf = null
	return ..()

/// Returns TRUE when electrical power is available to this controller.
/obj/machinery/env_airlock_controller/proc/has_power()
	if (!powered)
		return FALSE
	if (powersource)
		return draw_cable_power()
	return !requires_cable

/// Returns TRUE when enabled, anchored, and powered.
/obj/machinery/env_airlock_controller/proc/is_operational()
	return enabled && anchored && has_power()

/// Ensures the underlying /datum/env_airlock_fsm and buffer /datum/env_pipe_net exist.
/obj/machinery/env_airlock_controller/proc/ensure_fsm()
	if (!istype(fsm))
		fsm = new /datum/env_airlock_fsm()
	fsm.mode = (mode == "wet_dry") ? "wet_dry" : "vacuum"
	fsm.target_pressure_kpa = target_pressure_kpa
	if (istype(chamber_zone) && !QDELETED(chamber_zone))
		fsm.chamber = chamber_zone
	if (!istype(buffer_net))
		buffer_net = new /datum/env_pipe_net()
		buffer_net.volume_m3 = ENV_AIRLOCK_BUFFER_VOL_M3
		var/seed_mol = (ENV_AIRLOCK_BUFFER_SEED_KPA * buffer_net.volume_m3 * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * ENV_T20C)
		buffer_net.add_gas(seed_mol * 0.21, seed_mol * 0.79, 0, 0, ENV_T20C)
		if (!islist(buffer_net.nodes))
			buffer_net.nodes = list()
		buffer_net.nodes |= src
	return fsm

/// Explicitly links chamber, doors, buffer pipe net, optional bilge pump, and exterior reference turf.
/obj/machinery/env_airlock_controller/proc/link_components(datum/env_zone/Z = null, obj/structure/simple_door/in_door = null, obj/structure/simple_door/out_door = null, datum/env_pipe_net/buf = null, obj/machinery/env_bilge_pump/pump = null, turf/ext_t = null)
	if (istype(Z) && !QDELETED(Z))
		if (chamber_zone && chamber_zone != Z && chamber_zone.devices)
			chamber_zone.devices -= src
		chamber_zone = Z
		if (!islist(chamber_zone.devices))
			chamber_zone.devices = list()
		chamber_zone.devices |= src
	if (istype(in_door))
		SET_WEAK(inner_door, in_door)
	if (istype(out_door))
		SET_WEAK(outer_door, out_door)
	if (istype(buf))
		if (buffer_net && buffer_net != buf && buffer_net.nodes)
			buffer_net.nodes -= src
		buffer_net = buf
		if (!islist(buffer_net.nodes))
			buffer_net.nodes = list()
		buffer_net.nodes |= src
	if (istype(pump))
		SET_WEAK(bilge_pump, pump)
	if (isturf(ext_t))
		exterior_turf = ext_t
	ensure_fsm()
	return TRUE

/// Auto-discovers chamber zone, matching airlock_id doors, and nearby bilge pump.
/obj/machinery/env_airlock_controller/proc/discover_links()
	var/turf/T = get_turf(src)
	if (!isturf(T))
		return FALSE
	var/s = storey_of(src)
	var/datum/env_zone/Z = env_zone_at(T, s, TRUE)
	if (istype(Z) && !QDELETED(Z))
		link_components(Z = Z)
	if (airlock_id)
		for (var/obj/structure/simple_door/D in range(4, T))
			if (QDELETED(D) || D.airlock_id != airlock_id || storey_of(D) != s)
				continue
			if (D.airlock_side == "inner" && !inner_door)
				SET_WEAK(inner_door, D)
			else if (D.airlock_side == "outer" && !outer_door)
				SET_WEAK(outer_door, D)
	if (!bilge_pump && istype(chamber_zone) && islist(chamber_zone.devices))
		for (var/obj/machinery/env_bilge_pump/P in chamber_zone.devices)
			if (!QDELETED(P))
				SET_WEAK(bilge_pump, P)
				break
	ensure_fsm()
	return TRUE

/// Switches controller mode between "vacuum" and "wet_dry".
/obj/machinery/env_airlock_controller/proc/set_mode(new_mode)
	mode = (new_mode == "wet_dry") ? "wet_dry" : "vacuum"
	if (istype(fsm))
		fsm.mode = mode
	return mode

/// Resolves exterior pressure (kPa), liquid flag, and temperature (K).
/obj/machinery/env_airlock_controller/proc/exterior_conditions()
	var/s = storey_of(src)
	var/turf/probe = exterior_turf
	if (!isturf(probe) && istype(outer_door))
		var/turf/dt = get_turf(outer_door)
		if (isturf(dt))
			for (var/d in cardinal)
				var/turf/cand = get_step(dt, d)
				if (isturf(cand) && core_hooks().env_cell_is_exterior(cand, s))
					probe = cand
					break
			if (!isturf(probe))
				probe = dt
	if (!isturf(probe))
		probe = get_turf(src)

	var/datum/env_ambient_profile/P = isturf(probe) ? env_profile_at(probe, s) : null
	if (istype(P))
		var/is_liq = P.is_liquid ? TRUE : FALSE
		var/p_kpa = is_liq ? max(P.hydrostatic_kpa, env_hydrostatic_kpa(probe, s)) : P.pressure_kpa
		return list("pressure_kpa" = p_kpa, "is_liquid" = is_liq, "temp_k" = P.temp_k)
	if (mode == "wet_dry")
		return list("pressure_kpa" = 300, "is_liquid" = TRUE, "temp_k" = 285)
	return list("pressure_kpa" = 0, "is_liquid" = FALSE, "temp_k" = ENV_TCMB)

/// Commands door D to open or close cleanly while notifying environmental topology.
/obj/machinery/env_airlock_controller/proc/set_door_open(obj/structure/simple_door/D, should_open)
	if (!istype(D) || QDELETED(D))
		return FALSE
	var/want = should_open ? TRUE : FALSE
	if (D == inner_door)
		inner_door_commanded = want
	else if (D == outer_door)
		outer_door_commanded = want
	if (instant_doors)
		if (D.state != want)
			D.state = want
			D.density = !want
			D.opacity = !want
			D.isSwitchingStates = FALSE
			D.update_icon()
			env_atmos_barrier_changed(get_turf(D), storey_of(D))
		return TRUE
	if (D.state == want || D.isSwitchingStates)
		return TRUE
	if (want)
		D.Open()
	else
		D.Close()
	return TRUE

/// Requests an airlock cycle toward exterior (to_exterior = TRUE) or interior (FALSE).
/obj/machinery/env_airlock_controller/proc/request_cycle(to_exterior = TRUE)
	if (!is_operational())
		return FALSE
	if (!istype(chamber_zone) || QDELETED(chamber_zone))
		discover_links()
	ensure_fsm()
	if (!istype(chamber_zone) || QDELETED(chamber_zone))
		return FALSE
	fsm.chamber = chamber_zone
	// Interlock: close both doors before cycling begins.
	set_door_open(inner_door, FALSE)
	set_door_open(outer_door, FALSE)
	var/ok = fsm.request_cycle(to_exterior ? TRUE : FALSE)
	chamber_zone.wake()
	update_icon()
	return ok

/// Convenience helper: cycle toward the exterior door.
/obj/machinery/env_airlock_controller/proc/cycle_out()
	return request_cycle(TRUE)

/// Convenience helper: cycle toward the interior door.
/obj/machinery/env_airlock_controller/proc/cycle_in()
	return request_cycle(FALSE)

/// Steps the airlock FSM and executes the returned ENV_AIRLOCK_ACT_* action bitmask.
/obj/machinery/env_airlock_controller/proc/env_step(dt = 1)
	if (!is_operational() || !isnum(dt) || dt <= 0)
		return FALSE
	if (!istype(chamber_zone) || QDELETED(chamber_zone))
		var/turf/T = get_turf(src)
		if (isturf(T))
			var/datum/env_zone/Z = env_zone_at(T, storey_of(src), TRUE)
			if (istype(Z))
				link_components(Z = Z)
	if (!istype(chamber_zone) || QDELETED(chamber_zone))
		return FALSE

	ensure_fsm()
	fsm.chamber = chamber_zone
	var/list/ext = exterior_conditions()
	var/ext_p = ext["pressure_kpa"]
	var/ext_liq = ext["is_liquid"]
	var/ext_temp = ext["temp_k"]

	var/actions = fsm.step_fsm(dt, ext_p, ext_liq)
	last_actions = actions
	var/did_work = FALSE

	// Gas or water cycling actions require both doors closed.
	if (actions & (ENV_AIRLOCK_ACT_PUMP_OUT | ENV_AIRLOCK_ACT_PUMP_IN | ENV_AIRLOCK_ACT_FLOOD | ENV_AIRLOCK_ACT_DRAIN))
		set_door_open(inner_door, FALSE)
		set_door_open(outer_door, FALSE)

	if (actions & ENV_AIRLOCK_ACT_PUMP_OUT)
		var/take = min(chamber_zone.total_moles(), pump_rate_mol * dt)
		if (!(actions & ENV_AIRLOCK_ACT_FLOOD))
			var/goal_out_p = (fsm.state == ENV_AIRLOCK_CYCLING_IN) ? target_pressure_kpa : ext_p
			var/excess_p = max(0, chamber_zone.pressure_kpa() - goal_out_p)
			var/excess_mol = (excess_p * chamber_zone.air_volume_m3() * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * max(ENV_TCMB, chamber_zone.temp_k))
			take = min(take, excess_mol)
		if (take > 0)
			var/list/removed = chamber_zone.remove_gas(take)
			if (islist(removed) && removed.len >= 5)
				buffer_net.add_gas(removed[1], removed[2], removed[3], removed[4], removed[5])
				did_work = TRUE

	if (actions & ENV_AIRLOCK_ACT_PUMP_IN)
		var/goal_p = (fsm.state == ENV_AIRLOCK_CYCLING_OUT) ? ext_p : target_pressure_kpa
		var/deficit_p = max(0, goal_p - chamber_zone.pressure_kpa())
		if (deficit_p > ENV_EPSILON_KPA)
			var/buf_temp = max(ENV_TCMB, buffer_net.temp_k)
			var/need_mol = (deficit_p * chamber_zone.air_volume_m3() * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * buf_temp)
			var/pull = min(need_mol, pump_rate_mol * dt)
			if (pull > 0)
				var/list/got = buffer_net.remove_gas(pull)
				if (islist(got) && got.len >= 5 && (got[1] + got[2] + got[3] + got[4]) > 0)
					chamber_zone.add_gas(got[1], got[2], got[3], got[4], got[5])
					did_work = TRUE

	if (actions & ENV_AIRLOCK_ACT_FLOOD)
		var/room_left = max(0, chamber_zone.tile_count - chamber_zone.water_tiles)
		var/add_w = min(room_left, flood_rate_tiles * dt)
		if (add_w > 0)
			chamber_zone.add_water(add_w, ext_temp)
			did_work = TRUE

	if (actions & ENV_AIRLOCK_ACT_DRAIN)
		if (istype(bilge_pump) && !QDELETED(bilge_pump) && bilge_pump.is_operational())
			if (bilge_pump.env_step(dt))
				did_work = TRUE
		else if (chamber_zone.water_tiles > 0)
			var/rm_w = min(chamber_zone.water_tiles, drain_rate_tiles * dt)
			if (rm_w > 0)
				chamber_zone.remove_water(rm_w)
				did_work = TRUE

	if (actions & ENV_AIRLOCK_ACT_OPEN_IN)
		set_door_open(outer_door, FALSE)
		set_door_open(inner_door, TRUE)
	else if (actions & ENV_AIRLOCK_ACT_OPEN_OUT)
		set_door_open(inner_door, FALSE)
		set_door_open(outer_door, TRUE)
	else if (fsm.state == ENV_AIRLOCK_IDLE_CLOSED)
		set_door_open(inner_door, FALSE)
		set_door_open(outer_door, FALSE)

	update_icon()
	var/busy = (fsm.state == ENV_AIRLOCK_CYCLING_IN) || (fsm.state == ENV_AIRLOCK_CYCLING_OUT) || (fsm.state == ENV_AIRLOCK_FLOODING) || (fsm.state == ENV_AIRLOCK_DRAINING)
	return did_work || busy

/obj/machinery/env_airlock_controller/update_icon()
	if (!istype(fsm))
		icon_state = "panel_idle"
		return
	switch (fsm.state)
		if (ENV_AIRLOCK_CYCLING_IN, ENV_AIRLOCK_CYCLING_OUT, ENV_AIRLOCK_FLOODING, ENV_AIRLOCK_DRAINING)
			icon_state = "panel_cycling"
		if (ENV_AIRLOCK_OPEN_OUT)
			icon_state = "panel_vacuum"
		else
			icon_state = "panel_idle"

/obj/machinery/env_airlock_controller/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("The controller is already cabled."))
			return
		var/obj/item/stack/cable_coil/CC = W
		var/obj/structure/cable/CB = CC.place_turf(get_turf(src), user, turn(get_dir(user, src), 180))
		if (!CB)
			return
		SET_LAZY(powersource, CB)
		CB.connections |= src
		for (var/obj/structure/cable/N in range(1, CB))
			if (N != CB && N.cable_color == CB.cable_color && N.tiledir == CB.tiledir && ((CB.tiledir == "horizontal" && N.y == CB.y) || (CB.tiledir == "vertical" && N.x == CB.x)))
				CB.connections |= N
				N.connections |= CB
		CB.rebuild_supply()
		to_chat(user, SPAN_NOTICE("You cable \the [src]."))
		return
	return ..()

/obj/machinery/env_airlock_controller/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	if (!is_operational())
		to_chat(user, SPAN_WARNING("The airlock controller has no power."))
		return
	ensure_fsm()
	var/going_out = (fsm.state != ENV_AIRLOCK_OPEN_OUT && fsm.state != ENV_AIRLOCK_CYCLING_OUT && fsm.state != ENV_AIRLOCK_FLOODING)
	if (request_cycle(going_out))
		to_chat(user, SPAN_NOTICE("You start cycling the airlock toward the [going_out ? "outer" : "inner"] door."))
	else
		to_chat(user, SPAN_WARNING("The airlock cannot start cycling right now."))

/obj/machinery/env_airlock_controller/examine(mob/user, distance = -1)
	..(user, distance)
	var/p_txt = (istype(chamber_zone) && !QDELETED(chamber_zone)) ? "[round(chamber_zone.pressure_kpa(), 0.1)] kPa, flooding [round(chamber_zone.water_fill() * 100)]%" : "no chamber linked"
	to_chat(user, SPAN_NOTICE("Mode: [mode]. Power: [has_power() ? "online" : "offline"]. Chamber: [p_txt]."))

#undef ENV_AIRLOCK_BUFFER_VOL_M3
#undef ENV_AIRLOCK_BUFFER_SEED_KPA
#undef ENV_AIRLOCK_DEFAULT_PUMP_MOL
#undef ENV_AIRLOCK_DEFAULT_FLOOD_TILES
#undef ENV_AIRLOCK_DEFAULT_DRAIN_TILES
