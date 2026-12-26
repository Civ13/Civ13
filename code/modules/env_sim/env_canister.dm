// ============================================================
// Environmental simulation - Pressurized Gas Canisters & Breathing Tanks
// ------------------------------------------------------------
// - /obj/structure/env_canister (O2, N2, air-mix, CO2 variants) with
//   valve release into sealed zones or /datum/env_pipe_net and exact molar conservation.
// - /obj/item/env_breathing_tank (wearable EVA, scuba, and rebreather variants)
//   supplying breathable oxygen and pressure/drowning mitigation when active.
// Zero CanPass/CheckExit overrides; zero spawn().
// ============================================================

#define ENV_CANISTER_DEFAULT_VOL_M3 1.0
#define ENV_CANISTER_SEED_KPA 1000
#define ENV_CANISTER_RELEASE_RATE_MOL 20
#define ENV_TANK_DEFAULT_VOL_M3 0.015
#define ENV_TANK_BREATH_MOL 0.05

// ---------------------------------------------------------------- Gas Canisters

/obj/structure/env_canister
	name = "gas canister"
	desc = "A pressurized cylinder for storing and releasing gas."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "barrel"
	anchored = FALSE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	/// Internal cylinder volume in cubic meters.
	var/volume_m3 = ENV_CANISTER_DEFAULT_VOL_M3
	/// Conserved gas moles inside the canister.
	var/mol_o2 = 0
	var/mol_n2 = 0
	var/mol_co2 = 0
	var/mol_toxic = 0
	/// Gas temperature inside the canister (Kelvin).
	var/temp_k = ENV_T20C
	/// TRUE while the release valve is open.
	var/valve_open = FALSE
	/// Target cap pressure (kPa) when venting into a zone (0 = equalize freely up to canister pressure).
	var/release_pressure_kpa = 0
	/// Maximum molar flow rate (mol/s) while the valve is open.
	var/release_rate_mol = ENV_CANISTER_RELEASE_RATE_MOL
	/// Runtime links (not persisted).
	var/tmp/datum/env_pipe_net/connected_net = null
	var/tmp/datum/env_zone/attached_zone = null

/obj/structure/env_canister/persistence_runtime_var(key)
	return (key in list("connected_net", "attached_zone")) || ..()

/obj/structure/env_canister/Destroy()
	close_valve()
	disconnect_pipe_net()
	return ..()

/// Returns total conserved gas moles in the canister.
/obj/structure/env_canister/proc/total_moles()
	return max(0, mol_o2 + mol_n2 + mol_co2 + mol_toxic)

/// Returns canister internal pressure in kPa via ideal gas law (n in mol, V in L = m^3 * 1000).
/obj/structure/env_canister/proc/pressure_kpa()
	var/vol = max(ENV_MIN_AIR_VOL_M3, volume_m3)
	return (total_moles() * ENV_R_IDEAL_GAS * max(ENV_TCMB, temp_k)) / (vol * ENV_LITERS_PER_M3)

/// Adds conserved gas moles into the canister with molar-weighted thermal mixing.
/obj/structure/env_canister/proc/add_gas(o2 = 0, n2 = 0, co2 = 0, toxic = 0, gas_temp_k = ENV_T20C)
	var/ao2 = max(0, o2)
	var/an2 = max(0, n2)
	var/aco2 = max(0, co2)
	var/atox = max(0, toxic)
	var/added = ao2 + an2 + aco2 + atox
	if (added <= 0)
		return 0
	var/old_n = total_moles()
	var/in_t = clamp(isnum(gas_temp_k) ? gas_temp_k : ENV_T20C, ENV_TCMB, ENV_MAX_TEMP_K)
	if (old_n <= 0)
		temp_k = in_t
	else
		temp_k = clamp((old_n * temp_k + added * in_t) / (old_n + added), ENV_TCMB, ENV_MAX_TEMP_K)
	mol_o2 += ao2
	mol_n2 += an2
	mol_co2 += aco2
	mol_toxic += atox
	return added

/// Removes up to moles proportionally and returns list(o2, n2, co2, toxic, temp_k).
/obj/structure/env_canister/proc/remove_gas(moles)
	var/n = total_moles()
	if (n <= 0 || !isnum(moles) || moles <= 0)
		return list(0, 0, 0, 0, temp_k)
	var/take = min(n, moles)
	var/frac = take / n
	var/ro2 = mol_o2 * frac
	var/rn2 = mol_n2 * frac
	var/rco2 = mol_co2 * frac
	var/rtox = mol_toxic * frac
	mol_o2 = max(0, mol_o2 - ro2)
	mol_n2 = max(0, mol_n2 - rn2)
	mol_co2 = max(0, mol_co2 - rco2)
	mol_toxic = max(0, mol_toxic - rtox)
	return list(ro2, rn2, rco2, rtox, temp_k)

/// Fills the canister to target_kpa with the given species mole fractions.
/obj/structure/env_canister/proc/seed_pressure(target_kpa, f_o2 = 0, f_n2 = 0, f_co2 = 0, f_toxic = 0, t_k = ENV_T20C)
	var/t = clamp(t_k, ENV_TCMB, ENV_MAX_TEMP_K)
	var/vol = max(ENV_MIN_AIR_VOL_M3, volume_m3)
	var/n = (max(0, target_kpa) * vol * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * t)
	var/fsum = max(0, f_o2) + max(0, f_n2) + max(0, f_co2) + max(0, f_toxic)
	if (fsum <= 0)
		return 0
	mol_o2 = n * (max(0, f_o2) / fsum)
	mol_n2 = n * (max(0, f_n2) / fsum)
	mol_co2 = n * (max(0, f_co2) / fsum)
	mol_toxic = n * (max(0, f_toxic) / fsum)
	temp_k = t
	return n

/// Connects this canister to pipe network N.
/obj/structure/env_canister/proc/connect_pipe_net(datum/env_pipe_net/N)
	disconnect_pipe_net()
	if (!istype(N) || QDELETED(N))
		return null
	connected_net = N
	if (!islist(connected_net.nodes))
		connected_net.nodes = list()
	connected_net.nodes |= src
	return connected_net

/// Disconnects this canister from any pipe network.
/obj/structure/env_canister/proc/disconnect_pipe_net()
	if (connected_net && connected_net.nodes)
		connected_net.nodes -= src
	connected_net = null

/// Opens the canister release valve and attaches to the local zone when present.
/obj/structure/env_canister/proc/open_valve()
	valve_open = TRUE
	var/turf/T = get_turf(src)
	if (isturf(T))
		var/datum/env_zone/Z = env_zone_at(T, storey_of(src), TRUE)
		if (istype(Z) && !QDELETED(Z))
			if (attached_zone && attached_zone != Z && attached_zone.devices)
				attached_zone.devices -= src
			attached_zone = Z
			if (!islist(Z.devices))
				Z.devices = list()
			Z.devices |= src
			Z.wake()
	return TRUE

/// Closes the canister release valve and detaches from zone stepping.
/obj/structure/env_canister/proc/close_valve()
	valve_open = FALSE
	if (attached_zone && attached_zone.devices)
		attached_zone.devices -= src
	attached_zone = null
	return FALSE

/// Toggles the release valve open or closed.
/obj/structure/env_canister/proc/toggle_valve()
	return valve_open ? close_valve() : open_valve()

/// Releases gas from this canister into zone Z over dt seconds with strict molar conservation.
/// Returns the total moles transferred.
/obj/structure/env_canister/proc/release_to_zone(datum/env_zone/Z, dt = 1)
	if (!istype(Z) || QDELETED(Z) || !isnum(dt) || dt <= 0)
		return 0
	var/p_can = pressure_kpa()
	var/p_zone = Z.pressure_kpa()
	if (p_can <= p_zone + ENV_EPSILON_KPA)
		return 0
	var/cap_p = (release_pressure_kpa > 0) ? min(p_can, release_pressure_kpa) : p_can
	if (p_zone >= cap_p - ENV_EPSILON_KPA)
		return 0

	var/v_can = max(ENV_MIN_AIR_VOL_M3, volume_m3)
	var/v_zone = Z.air_volume_m3()
	var/n_total = total_moles() + Z.total_moles()
	var/eq_zone_moles = n_total * (v_zone / (v_can + v_zone))
	var/max_eq = max(0, eq_zone_moles - Z.total_moles())
	var/cap_mol = ((cap_p - p_zone) * v_zone * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * max(ENV_TCMB, temp_k))
	var/transfer = min(release_rate_mol * dt, total_moles(), max_eq)
	if (release_pressure_kpa > 0)
		transfer = min(transfer, cap_mol)
	if (transfer <= 0)
		return 0

	var/list/removed = remove_gas(transfer)
	var/moved = removed[1] + removed[2] + removed[3] + removed[4]
	if (moved > 0)
		Z.add_gas(removed[1], removed[2], removed[3], removed[4], removed[5])
	return moved

/// Releases gas from this canister into pipe network N over dt seconds with strict molar conservation.
/// Returns the total moles transferred.
/obj/structure/env_canister/proc/release_to_pipe(datum/env_pipe_net/N, dt = 1)
	if (!istype(N) || QDELETED(N) || !isnum(dt) || dt <= 0)
		return 0
	var/p_can = pressure_kpa()
	var/p_net = N.pressure_kpa()
	if (p_can <= p_net + ENV_EPSILON_KPA)
		return 0

	var/v_can = max(ENV_MIN_AIR_VOL_M3, volume_m3)
	var/v_net = max(ENV_MIN_AIR_VOL_M3, N.volume_m3)
	var/net_moles = max(0, N.mol_o2 + N.mol_n2 + N.mol_co2 + N.mol_toxic)
	var/eq_net_moles = (total_moles() + net_moles) * (v_net / (v_can + v_net))
	var/max_eq = max(0, eq_net_moles - net_moles)
	var/transfer = min(release_rate_mol * dt, total_moles(), max_eq)
	if (transfer <= 0)
		return 0

	var/list/removed = remove_gas(transfer)
	var/moved = removed[1] + removed[2] + removed[3] + removed[4]
	if (moved > 0)
		N.add_gas(removed[1], removed[2], removed[3], removed[4], removed[5])
	return moved

/// Steps valve discharge when open. Returns TRUE if gas moved, FALSE when idle.
/obj/structure/env_canister/proc/env_step(dt = 1)
	if (!valve_open || !isnum(dt) || dt <= 0)
		return FALSE
	if (istype(connected_net) && !QDELETED(connected_net))
		return release_to_pipe(connected_net, dt) > 0
	var/turf/T = get_turf(src)
	var/datum/env_zone/Z = isturf(T) ? env_zone_at(T, storey_of(src), TRUE) : attached_zone
	if (!istype(Z) || QDELETED(Z))
		return FALSE
	return release_to_zone(Z, dt) > 0

/obj/structure/env_canister/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	toggle_valve()
	to_chat(user, SPAN_NOTICE("You [valve_open ? "open" : "close"] the valve on \the [src]."))

/obj/structure/env_canister/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/env_breathing_tank))
		var/obj/item/env_breathing_tank/B = W
		var/space = max(0, B.max_mol - B.total_moles())
		if (space <= 0.01)
			to_chat(user, SPAN_NOTICE("\The [B] is already full."))
			return
		var/avail = mol_o2 + mol_n2
		if (avail <= 0.01)
			to_chat(user, SPAN_WARNING("\The [src] has no breathable gas left."))
			return
		var/take = min(space, avail)
		var/frac = take / avail
		var/take_o2 = mol_o2 * frac
		var/take_n2 = mol_n2 * frac
		mol_o2 = max(0, mol_o2 - take_o2)
		mol_n2 = max(0, mol_n2 - take_n2)
		B.refill_from(take_o2, take_n2)
		to_chat(user, SPAN_NOTICE("You refill \the [B] from \the [src]."))
		return
	return ..()

/obj/structure/env_canister/examine(mob/user, distance = -1)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("Pressure: [round(pressure_kpa(), 0.1)] kPa. Temperature: [round(temp_k - 273.15, 0.1)] C. Valve: [valve_open ? "open" : "closed"]. Gas: O2 [round(mol_o2, 0.1)] mol, N2 [round(mol_n2, 0.1)] mol, CO2 [round(mol_co2, 0.1)] mol."))

/obj/structure/env_canister/o2
	name = "oxygen canister"
	desc = "A pressurized cylinder filled with oxygen."
	icon_state = "barreln"

/obj/structure/env_canister/o2/New()
	..()
	seed_pressure(ENV_CANISTER_SEED_KPA, 1, 0, 0, 0, ENV_T20C)

/obj/structure/env_canister/n2
	name = "nitrogen canister"
	desc = "A pressurized cylinder filled with nitrogen."
	icon_state = "barrel"

/obj/structure/env_canister/n2/New()
	..()
	seed_pressure(ENV_CANISTER_SEED_KPA, 0, 1, 0, 0, ENV_T20C)

/obj/structure/env_canister/air
	name = "air canister"
	desc = "A pressurized cylinder filled with breathable air."
	icon_state = "barrel85"

/obj/structure/env_canister/air/New()
	..()
	seed_pressure(ENV_CANISTER_SEED_KPA, 0.21, 0.79, 0, 0, ENV_T20C)

/obj/structure/env_canister/co2
	name = "carbon dioxide canister"
	desc = "A pressurized cylinder filled with carbon dioxide."
	icon_state = "barrelx"

/obj/structure/env_canister/co2/New()
	..()
	seed_pressure(ENV_CANISTER_SEED_KPA, 0, 0, 1, 0, ENV_T20C)

// ---------------------------------------------------------------- Wearable Breathing Tanks

/obj/item/env_breathing_tank
	name = "breathing tank"
	desc = "A wearable gas cylinder that supplies breathable oxygen in vacuum, toxic air, or underwater."
	icon = 'icons/obj/cans.dmi'
	icon_state = "small_can_o2"
	slot_flags = SLOT_BACK | SLOT_BELT
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	/// Internal cylinder volume in cubic meters.
	var/volume_m3 = ENV_TANK_DEFAULT_VOL_M3
	/// Stored oxygen and nitrogen moles.
	var/mol_o2 = 60
	var/mol_n2 = 60
	var/max_mol = 150
	var/temp_k = ENV_T20C
	/// TRUE when internals are switched on and supplying the wearer.
	var/active = FALSE
	/// Alias kept in sync with active for valve-based callers.
	var/valve_open = FALSE
	/// Moles of O2 consumed per exposure step.
	var/breath_mol_per_step = ENV_TANK_BREATH_MOL
	/// TRUE when the regulator prevents drowning in submerged zones.
	var/mitigates_drowning = TRUE
	/// TRUE when the regulator mitigates low-pressure exposure.
	var/mitigates_low_pressure = TRUE
	/// Rated external hydrostatic pressure (kPa) when paired with diving gear.
	var/max_depth_kpa = 1000

/// Returns total stored gas moles in this breathing tank.
/obj/item/env_breathing_tank/proc/total_moles()
	return max(0, mol_o2 + mol_n2)

/// Returns tank internal pressure in kPa.
/obj/item/env_breathing_tank/proc/pressure_kpa()
	return (total_moles() * ENV_R_IDEAL_GAS * max(ENV_TCMB, temp_k)) / (max(0.005, volume_m3) * ENV_LITERS_PER_M3)

/// Returns TRUE when the tank valve is open and breathable oxygen remains.
/obj/item/env_breathing_tank/proc/has_breathable_gas()
	return (active || valve_open) && mol_o2 > 0.001

/// Switches the breathing tank valve on or off.
/obj/item/env_breathing_tank/proc/set_valve(open)
	var/flag = open ? TRUE : FALSE
	active = flag
	valve_open = flag
	return flag

/// Switches the breathing tank active state on or off.
/obj/item/env_breathing_tank/proc/set_active(state)
	return set_valve(state)

/// Consumes one breath of oxygen (and proportional buffer nitrogen). Returns TRUE if gas was supplied.
/obj/item/env_breathing_tank/proc/consume_breath(amount = 0)
	if (!(active || valve_open) || mol_o2 <= 0)
		return FALSE
	var/need = (isnum(amount) && amount > 0) ? amount : breath_mol_per_step
	var/used_o2 = min(mol_o2, need)
	var/n2_ratio = (mol_o2 > 0) ? (mol_n2 / mol_o2) : 0
	var/used_n2 = min(mol_n2, used_o2 * n2_ratio)
	mol_o2 = max(0, mol_o2 - used_o2)
	mol_n2 = max(0, mol_n2 - used_n2)
	return used_o2 > 0

/// Adds O2 and N2 moles up to max_mol capacity. Returns total moles added.
/obj/item/env_breathing_tank/proc/refill_from(o2 = 0, n2 = 0)
	var/space = max(0, max_mol - total_moles())
	var/in_o2 = max(0, o2)
	var/in_n2 = max(0, n2)
	var/in_total = in_o2 + in_n2
	if (space <= 0 || in_total <= 0)
		return 0
	var/scale = min(1, space / in_total)
	var/add_o2 = in_o2 * scale
	var/add_n2 = in_n2 * scale
	mol_o2 += add_o2
	mol_n2 += add_n2
	return add_o2 + add_n2

/obj/item/env_breathing_tank/attack_self(mob/user)
	var/on = set_valve(!(active || valve_open))
	to_chat(user, SPAN_NOTICE("You [on ? "open" : "close"] the valve on \the [src]."))

/obj/item/env_breathing_tank/examine(mob/user, distance = -1)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("Valve: [(active || valve_open) ? "open" : "closed"]. Oxygen: [round(mol_o2, 0.1)] mol. Pressure: [round(pressure_kpa(), 0.1)] kPa."))

/obj/item/env_breathing_tank/eva
	name = "EVA oxygen tank"
	desc = "A high-capacity oxygen tank built for vacuum and low-pressure work."
	mol_o2 = 120
	mol_n2 = 30
	max_mol = 180
	mitigates_drowning = TRUE
	mitigates_low_pressure = TRUE
	max_depth_kpa = 600

/obj/item/env_breathing_tank/scuba
	name = "scuba breathing tank"
	desc = "A compressed-air breathing cylinder rated for underwater diving."
	mol_o2 = 40
	mol_n2 = 110
	max_mol = 180
	mitigates_drowning = TRUE
	mitigates_low_pressure = FALSE
	max_depth_kpa = 3000

/obj/item/env_breathing_tank/rebreather
	name = "closed-circuit rebreather"
	desc = "A compact oxygen rebreather that stretches breathing gas during long underwater or EVA operations."
	mol_o2 = 90
	mol_n2 = 30
	max_mol = 150
	breath_mol_per_step = 0.02
	mitigates_drowning = TRUE
	mitigates_low_pressure = TRUE
	max_depth_kpa = 3000

#undef ENV_CANISTER_DEFAULT_VOL_M3
#undef ENV_CANISTER_SEED_KPA
#undef ENV_CANISTER_RELEASE_RATE_MOL
#undef ENV_TANK_DEFAULT_VOL_M3
#undef ENV_TANK_BREATH_MOL
