// ============================================================
// Cycling airlocks and emergency pressure shutters
// ------------------------------------------------------------
// An airlock is a small room between an inner door (the station side) and an
// outer door (open space). Both doors carry the same airlock_id and their side;
// a cycling panel with that id hangs in the chamber. Trying to open a closed
// airlock door asks the panel to cycle towards it: the other door closes, the
// chamber's air is pumped into the panel's tank (going out) or back from it,
// topped up from the station supply (coming in), and then the door opens. The
// two doors are never open together.
//
// Emergency shutters: fire doors standing open in a room that loses pressure
// through a breach close on their own, so the breach takes only its own
// section. When the breach opens the room works out when it will cross the
// line and sets one wake for then (compartment_shutter_wake). The same wake
// sets off the room's air alarms (air_alarms.dm).
// ============================================================

#define AIRLOCK_PUMP_TIME 30
#define AIRLOCK_DOOR_TIME 15
// Fraction of recovered chamber gas retained by the airlock pump on unheated/built-room worlds.
#define AIRLOCK_PUMP_EFFICIENCY 0.95
// A breached room below this pressure (kPa) shuts its fire doors.
#define SHUTTER_PRESSURE_KPA 80

/obj/structure/simple_door
	// Airlock membership (airlocks.dm): the id shared with its cycling panel.
	var/airlock_id = null
	// "inner" for the station side, "outer" for the space side.
	var/airlock_side = null

/// Returns every cycling panel, created on first use.
/proc/airlock_panels()
	var/static/list/panels = list()
	return panels

/// Returns the cycling panel with airlock id, or null.
/proc/airlock_panel(id)
	for (var/obj/structure/airlock_panel/P in airlock_panels())
		if (P.airlock_id == id && !QDELETED(P))
			return P
	return null

// Called from canOpen (door.dm) for doors with an airlock_id.
/// Returns TRUE when this airlock door must not be opened by hand; asks the panel to cycle towards it instead.
/obj/structure/simple_door/proc/airlock_refuses(mob/user)
	if (state)
		return FALSE
	if (!airlock_id && istype(src, /obj/structure/simple_door/habitat_hatch/printed))
		for (var/obj/structure/airlock_panel/cand in airlock_panels())
			if (!QDELETED(cand) && cand.z == z && cand.storey_fitting == storey_fitting && get_dist(cand, src) <= 4)
				if (cand.auto_pair() && airlock_id)
					break
	if (!airlock_id)
		return FALSE
	var/obj/structure/airlock_panel/P = airlock_panel(airlock_id)
	if (!P)
		return FALSE
	var/refusal = P.cycle_to(airlock_side)
	if (user && refusal)
		to_chat(user, SPAN_WARNING(refusal))
	else if (user)
		to_chat(user, SPAN_NOTICE("The airlock starts to cycle."))
	return TRUE

/obj/structure/airlock_panel
	name = "airlock cycling panel"
	desc = "Pumps the airlock chamber out before the outer door opens and fills it again before the inner door opens."
	icon = 'icons/obj/structures/airlock_panel.dmi'
	icon_state = "panel_idle"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/airlock_id = null
	var/cycling = FALSE
	// Air pumped out of the chamber, kept to fill it again.
	var/tank_oxygen = 0
	var/tank_co2 = 0
	var/tank_inert = 0
	var/tank_temperature = 20
	var/tmp/cycle_timer = null

/obj/structure/airlock_panel/New()
	..()
	var/list/panels = airlock_panels()
	panels += src
	if (!airlock_id && isturf(loc))
		auto_pair()

/obj/structure/airlock_panel/after_load()
	..()
	if (!airlock_id && isturf(loc))
		auto_pair()

/obj/structure/airlock_panel/Destroy()
	if (cycle_timer)
		deltimer(cycle_timer)
		cycle_timer = null
	if (airlock_id && isturf(loc))
		for (var/obj/structure/simple_door/habitat_hatch/printed/H in range(4, src))
			if (H.airlock_id == airlock_id && H.storey_fitting == storey_fitting)
				H.airlock_id = null
				H.airlock_side = null
	var/list/panels = airlock_panels()
	panels -= src
	return ..()

/// Returns this airlock's door on side ("inner" or "outer") on the panel's own storey, or null.
/obj/structure/airlock_panel/proc/door(side)
	if (!airlock_id)
		return null
	for (var/obj/structure/simple_door/D in range(4, src))
		if (D.airlock_id == airlock_id && D.airlock_side == side && D.storey_fitting == storey_fitting)
			return D
	return null

/// Returns TRUE when door D borders a vacuum cell on this panel's storey.
/obj/structure/airlock_panel/proc/door_faces_vacuum(obj/structure/simple_door/D)
	var/turf/DT = get_turf(D)
	if (!DT)
		return FALSE
	for (var/d in cardinal)
		var/turf/N = get_step(DT, d)
		if (N && compartment_cell_vacuum(N, storey_fitting))
			return TRUE
	return FALSE

/// Returns TRUE when door D borders at least one tile of room R on this panel's storey.
/obj/structure/airlock_panel/proc/door_touches_room(obj/structure/simple_door/D, datum/compartment/R)
	if (!R || R.gone)
		return FALSE
	var/turf/DT = get_turf(D)
	if (!DT)
		return FALSE
	for (var/d in cardinal)
		var/turf/N = get_step(DT, d)
		if (N && compartment_get(N, storey_fitting) == R)
			return TRUE
	return FALSE

/// Pairs two nearby printed hatches on the same storey into this airlock when no doors are paired yet.
/obj/structure/airlock_panel/proc/auto_pair()
	if (!isturf(loc))
		return FALSE
	if (airlock_id && door("inner") && door("outer"))
		return TRUE
	compartment_flush()
	var/datum/compartment/R = chamber()
	var/list/touching = list()
	var/list/nearby = list()
	for (var/obj/structure/simple_door/habitat_hatch/printed/H in range(4, src))
		if (QDELETED(H) || H.storey_fitting != storey_fitting)
			continue
		if (H.airlock_id && H.airlock_id != airlock_id)
			continue
		if (R && door_touches_room(H, R))
			touching += H
		else
			nearby += H
	var/list/pool = touching.len >= 2 ? touching : (touching + nearby)
	if (pool.len < 2)
		return FALSE
	// Pick the two closest candidate hatches.
	var/obj/structure/simple_door/first = null
	var/obj/structure/simple_door/second = null
	var/best1 = INFINITY
	var/best2 = INFINITY
	for (var/obj/structure/simple_door/H in pool)
		var/dist2 = (H.x - x) ** 2 + (H.y - y) ** 2
		if (dist2 < best1)
			best2 = best1
			second = first
			best1 = dist2
			first = H
		else if (dist2 < best2)
			best2 = dist2
			second = H
	if (!first || !second)
		return FALSE
	if (!airlock_id)
		airlock_id = "printed_[x]_[y]_[z]_[storey_fitting]"
	var/first_vac = door_faces_vacuum(first)
	var/second_vac = door_faces_vacuum(second)
	var/obj/structure/simple_door/outer_d = second
	var/obj/structure/simple_door/inner_d = first
	if (first_vac && !second_vac)
		outer_d = first
		inner_d = second
	else if (second_vac && !first_vac)
		outer_d = second
		inner_d = first
	else
		// Neither or both face vacuum: prefer the hatch touching a larger adjacent room as inner.
		var/first_room = 0
		var/second_room = 0
		for (var/d in cardinal)
			var/turf/N1 = get_step(get_turf(first), d)
			var/datum/compartment/C1 = N1 ? compartment_at(N1, storey_fitting) : null
			if (C1 && C1 != R)
				first_room = max(first_room, C1.turfs.len)
			var/turf/N2 = get_step(get_turf(second), d)
			var/datum/compartment/C2 = N2 ? compartment_at(N2, storey_fitting) : null
			if (C2 && C2 != R)
				second_room = max(second_room, C2.turfs.len)
		if (second_room > first_room)
			inner_d = second
			outer_d = first
	inner_d.airlock_id = airlock_id
	inner_d.airlock_side = "inner"
	outer_d.airlock_id = airlock_id
	outer_d.airlock_side = "outer"
	return TRUE

/// Returns the env_sim zone on the far side of the inner door from chamber_zone, or null.
/obj/structure/airlock_panel/proc/inner_env_zone(datum/env_zone/chamber_zone)
	var/obj/structure/simple_door/inner = door("inner")
	if (!inner)
		return null
	var/turf/DT = get_turf(inner)
	if (!DT)
		return null
	for (var/d in cardinal)
		var/turf/N = get_step(DT, d)
		if (!N)
			continue
		var/datum/env_zone/Z = env_zone_at(N, storey_fitting, TRUE)
		if (Z && !QDELETED(Z) && Z != chamber_zone)
			return Z
	return null

/// Returns the compartment on the far side of the inner door from chamber_room, or null.
/obj/structure/airlock_panel/proc/inner_room(datum/compartment/chamber_room)
	var/obj/structure/simple_door/inner = door("inner")
	if (!inner)
		return null
	var/turf/DT = get_turf(inner)
	if (!DT)
		return null
	for (var/d in cardinal)
		var/turf/N = get_step(DT, d)
		if (!N)
			continue
		var/datum/compartment/C = compartment_at(N, storey_fitting)
		if (C && !C.gone && C != chamber_room)
			return C
	return null

/// Returns the chamber room this panel hangs in, or null.
/obj/structure/airlock_panel/proc/chamber()
	return compartment_of(src)

/obj/structure/airlock_panel/attack_hand(mob/user)
	if (!airlock_id || !door("inner") || !door("outer"))
		auto_pair()
	var/obj/structure/simple_door/inner = door("inner")
	var/towards = (inner && inner.state) ? "outer" : "inner"
	var/refusal = cycle_to(towards)
	to_chat(user, refusal ? SPAN_WARNING(refusal) : SPAN_NOTICE("You cycle the airlock towards the [towards == "outer" ? "outer door" : "inner door"]."))

/obj/structure/airlock_panel/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	if (!airlock_id || !door("inner") || !door("outer"))
		auto_pair()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		var/datum/env_zone/Z = env_zone_at(get_turf(src), storey_fitting, TRUE)
		if (Z)
			to_chat(user, SPAN_NOTICE("Chamber pressure: [round(Z.pressure_kpa())] kPa."))
		return
	var/datum/compartment/R = chamber()
	if (R)
		to_chat(user, SPAN_NOTICE("Chamber pressure: [round(R.air().pressure_kpa())] kPa."))

/// Starts cycling so the door on side opens. Returns a refusal message, or null when the cycle started.
/obj/structure/airlock_panel/proc/cycle_to(side)
	if (cycling)
		return "The airlock is already cycling."
	if (!airlock_id || !door("inner") || !door("outer"))
		auto_pair()
	var/obj/structure/simple_door/target = door(side)
	var/obj/structure/simple_door/other = door(side == "outer" ? "inner" : "outer")
	if (!target || !other)
		return "The airlock is missing a door."
	if (target.state)
		return "That door is already open."
	cycling = TRUE
	icon_state = "panel_cycling"
	if (other.state && !other.isSwitchingStates)
		other.Close()
	if (cycle_timer)
		deltimer(cycle_timer)
	cycle_timer = addtimer(CALLBACK(src, PROC_REF(cycle_pump), side), AIRLOCK_DOOR_TIME, TIMER_STOPPABLE)
	return null

/// Pumps the chamber out (going outside) or fills it (coming inside) once the other door has shut.
/obj/structure/airlock_panel/proc/cycle_pump(side)
	if (cycle_timer)
		deltimer(cycle_timer)
		cycle_timer = null
	var/obj/structure/simple_door/other = door(side == "outer" ? "inner" : "outer")
	if (!other || other.state)
		cycling = FALSE
		icon_state = "panel_idle"
		return
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
		var/guard = 0
		while (length(SSa.dirty_cells) && guard < 16)
			SSa.step_once(1)
			guard++
		var/datum/env_zone/Z = env_zone_at(get_turf(src), storey_fitting, TRUE)
		if (Z)
			var/station_supply_e = compartments_start_aired()
			if (side == "outer")
				var/keep_e = station_supply_e ? 1 : AIRLOCK_PUMP_EFFICIENCY
				var/before_e = tank_oxygen + tank_co2 + tank_inert
				var/added_e = Z.total_moles() * keep_e
				if (added_e > 0)
					var/z_temp_c = Z.temp_k - 273.15
					tank_temperature = before_e > 0 ? (tank_temperature * before_e + z_temp_c * added_e) / (before_e + added_e) : z_temp_c
				tank_oxygen += max(0, Z.mol_o2) * keep_e
				tank_co2 += max(0, Z.mol_co2) * keep_e
				tank_inert += max(0, Z.mol_n2) * keep_e
				Z.remove_gas(Z.total_moles())
			else if (station_supply_e)
				var/datum/env_ambient_profile/ep = env_ambient_profile(ENV_AMBIENT_EARTH)
				if (ep)
					Z.fill_from_profile(ep, FALSE)
				tank_oxygen = 0
				tank_co2 = 0
				tank_inert = 0
			else
				if (tank_oxygen + tank_co2 + tank_inert > 0)
					Z.add_gas(tank_oxygen, tank_inert, tank_co2, 0, clamp(tank_temperature + 273.15, ENV_TCMB, ENV_MAX_TEMP_K))
					tank_oxygen = 0
					tank_co2 = 0
					tank_inert = 0
				var/datum/env_zone/in_z = inner_env_zone(Z)
				if (in_z)
					var/src_p_e = in_z.pressure_kpa()
					var/cur_p_e = Z.pressure_kpa()
					if (src_p_e > cur_p_e + ENV_EPSILON_KPA)
						var/Va_e = in_z.air_volume_m3()
						var/Vb_e = Z.air_volume_m3()
						var/dn_eq_e = ((src_p_e - cur_p_e) * Va_e * Vb_e * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * clamp(in_z.temp_k, ENV_TCMB, ENV_MAX_TEMP_K) * (Va_e + Vb_e))
						var/list/moved_e = in_z.remove_gas(min(dn_eq_e, in_z.total_moles()))
						if (islist(moved_e) && moved_e.len >= 5)
							Z.add_gas(moved_e[1], moved_e[2], moved_e[3], moved_e[4], moved_e[5])
		cycle_timer = addtimer(CALLBACK(src, PROC_REF(cycle_open), side), AIRLOCK_PUMP_TIME, TIMER_STOPPABLE)
		return
	compartment_flush()
	var/datum/compartment/R = chamber()
	if (R)
		var/datum/habitat_ledger/A = R.air()
		var/station_supply = compartments_start_aired()
		if (side == "outer")
			var/keep_eff = station_supply ? 1 : AIRLOCK_PUMP_EFFICIENCY
			var/before_tank = tank_oxygen + tank_co2 + tank_inert
			var/added_tank = (A.oxygen + A.co2 + A.inert) * keep_eff
			if (added_tank > 0)
				tank_temperature = before_tank > 0 ? (tank_temperature * before_tank + A.temperature * added_tank) / (before_tank + added_tank) : A.temperature
			tank_oxygen += A.oxygen * keep_eff
			tank_co2 += A.co2 * keep_eff
			tank_inert += A.inert * keep_eff
			A.oxygen = 0
			A.co2 = 0
			A.inert = 0
			R.alarm_ready = FALSE // emptied on purpose (air_alarms.dm)
		else if (station_supply)
			A.oxygen = max(A.oxygen + tank_oxygen, 21 * A.volume)
			A.co2 += tank_co2
			A.inert = max(A.inert + tank_inert, 80 * A.volume)
			A.temperature = max(A.temperature, 20)
			tank_oxygen = 0
			tank_co2 = 0
			tank_inert = 0
			R.alarm_ready = TRUE
		else
			// Conserve gas on built-room worlds: return stored recovery gas, then equalize from the inner room.
			var/before_a = A.oxygen + A.co2 + A.inert
			var/from_tank = tank_oxygen + tank_co2 + tank_inert
			if (from_tank > 0)
				A.oxygen += tank_oxygen
				A.co2 += tank_co2
				A.inert += tank_inert
				A.temperature = before_a > 0 ? (A.temperature * before_a + tank_temperature * from_tank) / (before_a + from_tank) : tank_temperature
				tank_oxygen = 0
				tank_co2 = 0
				tank_inert = 0
			var/datum/compartment/in_room = inner_room(R)
			if (in_room)
				var/datum/habitat_ledger/src_air = in_room.air()
				var/src_p = src_air.pressure_kpa()
				var/cur_p = A.pressure_kpa()
				if (src_p > cur_p)
					var/eq_p = (src_p * src_air.volume + cur_p * A.volume) / (src_air.volume + A.volume)
					var/need = max(0, (eq_p - cur_p) * A.volume)
					var/pre_eq = A.oxygen + A.co2 + A.inert
					var/moved = habitat_move_gas(src_air, A, need)
					if (moved > 0)
						A.temperature = pre_eq > 0 ? (A.temperature * pre_eq + src_air.temperature * moved) / (pre_eq + moved) : src_air.temperature
			R.alarm_ready = A.breathable()
		A.clamp_contents()
	cycle_timer = addtimer(CALLBACK(src, PROC_REF(cycle_open), side), AIRLOCK_PUMP_TIME, TIMER_STOPPABLE)

/// Opens the door on side and ends the cycle.
/obj/structure/airlock_panel/proc/cycle_open(side)
	if (cycle_timer)
		deltimer(cycle_timer)
		cycle_timer = null
	var/obj/structure/simple_door/target = door(side)
	if (target && !target.state && !target.isSwitchingStates)
		target.Open()
	cycling = FALSE
	icon_state = side == "outer" ? "panel_vacuum" : "panel_idle"

// ---------------------------------------------------------------- shutters

// Called by compartments.dm when a room with a breach is found.
/// Sets one wake for when breached room R falls below the shutter pressure. Returns the delay in deciseconds, or null when none is needed.
/proc/compartment_shutter_wake(datum/compartment/R)
	if (!R || R.gone || R.shuttered)
		return null
	var/seconds = R.seconds_until_pressure(SHUTTER_PRESSURE_KPA)
	if (isnull(seconds))
		return null
	var/delay = max(1, round(seconds * 10) + 1)
	if (R.shutter_timer)
		deltimer(R.shutter_timer)
	R.shutter_timer = addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(compartment_pressure_check), R), delay, TIMER_STOPPABLE)
	return delay

/// Shuts the open fire doors in room R and sets off its air alarms when a breach has dropped its pressure. Returns how many doors began to close.
/proc/compartment_pressure_check(datum/compartment/R)
	if (!R)
		return 0
	R.shutter_timer = null
	if (R.gone || !R.breaches || R.shuttered)
		return 0
	if (R.air().pressure_kpa() >= SHUTTER_PRESSURE_KPA)
		compartment_shutter_wake(R) // still above the mark (a breach was patched and reopened, or air was added): look again later
		return 0
	R.shuttered = TRUE
	R.alarm_check() // air_alarms.dm
	. = 0
	for (var/n in 1 to R.turfs.len)
		var/turf/T = R.turfs[n]
		var/storey = R.storeys[n]
		for (var/obj/structure/simple_door/D in T) // any storey: the storey is checked below
			if (D.storey_fitting == storey && D.state && !D.isSwitchingStates && D.is_fire_door())
				D.visible_message(SPAN_DANGER("\The [D] slams shut against the falling pressure!"))
				D.Close(TRUE)
				.++

#undef AIRLOCK_PUMP_TIME
#undef AIRLOCK_DOOR_TIME
#undef AIRLOCK_PUMP_EFFICIENCY
#undef SHUTTER_PRESSURE_KPA
