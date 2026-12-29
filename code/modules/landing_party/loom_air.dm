// ============================================================
// The Loom's air unit, and finding what keeps a room open
// ------------------------------------------------------------
// The unit stands on the floor of a printed room. While its room is closed
// (compartments.dm) it fills it: oxygen out of its own bottle, the rest
// filtered from the thin air outside, and it warms the room and takes out the
// carbon dioxide. The bottle starts full, enough to fill a room of fourteen
// tiles once, and a transfer hose (space/tank_transfer.dm) fills it again from
// an oxygen tank or a landed lander.
//
// While the room is open it holds the bottle back, says what is missing and
// where, and lets a puff of mist out at each open place it finds.
//
// The room settles its own air and runs the unit's work() then; the unit
// only looks at it every few seconds to say when something changed.
// ============================================================

#define AIR_UNIT_BOTTLE 300
#define AIR_UNIT_BATTERY 1800
#define AIR_UNIT_CABLE_CHARGE 3 // battery seconds gained per second of live cable power
#define AIR_UNIT_LANDER_CHARGE 2 // battery seconds drawn per second from a nearby lander
#define AIR_UNIT_LANDER_REACH 6
#define AIR_UNIT_LANDER_KEEP 1800
// What a full room holds, in kPa.
#define AIR_UNIT_OXYGEN 21
#define AIR_UNIT_INERT 80
// kPa-tiles a second: nine tiles fill in about a minute.
#define AIR_UNIT_OXYGEN_RATE 3.4
#define AIR_UNIT_INERT_RATE 13
#define AIR_UNIT_WARM_RATE 1.5
#define AIR_UNIT_WARM_C 20
#define AIR_UNIT_SCRUB_RATE 0.2
#define AIR_UNIT_CO2 0.4
// The least that can be breathed (habitat_ledger.dm), for the time it says is left.
#define AIR_UNIT_BREATHE_OXYGEN 16
#define AIR_UNIT_BREATHE_KPA 60
// Warm enough to say the air is good, and what it may fall to before that is taken back.
#define AIR_UNIT_GOOD_C 10
#define AIR_UNIT_CHILLED_C 5
#define AIR_UNIT_LOOK 20
#define AIR_UNIT_LOOK_STEADY 60
#define AIR_UNIT_HATCH_TIME 50 // a hatch may stand open this long before it says so
#define AIR_UNIT_PUFFS 4
#define AIR_UNIT_NAMED 3

/// Returns the full bottle capacity of a printed air unit.
/proc/air_unit_bottle_cap()
	return AIR_UNIT_BOTTLE

/// Returns the full battery capacity of a printed air unit, in seconds.
/proc/air_unit_battery_cap()
	return AIR_UNIT_BATTERY

/// Converts kPa-tile gas units into moles at temp_k Kelvin for env_sim zones.
/proc/air_unit_kpa_tiles_to_mol(kpa_tiles, temp_k = ENV_T20C)
	return (kpa_tiles * ENV_TILE_VOLUME_M3 * ENV_LITERS_PER_M3) / (ENV_R_IDEAL_GAS * clamp(temp_k, ENV_TCMB, ENV_MAX_TEMP_K))

/// Returns TRUE when env_sim zone Z holds breathable air.
/proc/env_zone_breathable(datum/env_zone/Z)
	if (!istype(Z) || QDELETED(Z))
		return FALSE
	return Z.pressure_kpa() >= AIR_UNIT_BREATHE_KPA && Z.o2_kpa() >= AIR_UNIT_BREATHE_OXYGEN && Z.co2_kpa() <= 2 && Z.toxic_kpa() < ENV_TOXIC_WARN_KPA

/// Serializes the sealed room atmosphere at (T, storey) as a pure-scalar list for outpost persistence (supports both env_sim and compartments).
/proc/sol_zero_room_air_save(turf/T, storey = 0)
	if (!isturf(T))
		return null
	if (core_hooks().env_sim_enabled(T.z))
		var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
		var/guard = 0
		while (length(SSa.dirty_cells) && guard < 16)
			SSa.step_once(1)
			guard++
		var/datum/env_zone/Z = env_zone_at(T, storey, TRUE)
		if (!istype(Z) || !Z.sealed || length(Z.breach_portals()))
			return null
		var/list/zdata = Z.to_list()
		zdata["kind"] = "env_sim"
		return zdata
	if (compartments_enabled())
		compartment_flush()
		var/datum/compartment/R = compartment_at(T, storey)
		if (!istype(R) || R.gone || R.breaches)
			return null
		var/datum/habitat_ledger/L = R.air()
		return list(
			"kind" = "compartment",
			"oxygen" = L.oxygen,
			"co2" = L.co2,
			"inert" = L.inert,
			"temperature" = L.temperature,
			"volume" = L.volume,
		)
	return null

/// Restores a serialized room atmosphere produced by sol_zero_room_air_save() into (T, storey). Returns TRUE on success.
/proc/sol_zero_room_air_load(turf/T, list/data, storey = 0)
	if (!isturf(T) || !islist(data))
		return FALSE
	if (core_hooks().env_sim_enabled(T.z))
		var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
		var/guard = 0
		while (length(SSa.dirty_cells) && guard < 16)
			SSa.step_once(1)
			guard++
		var/datum/env_zone/Z = env_zone_at(T, storey, TRUE)
		if (!istype(Z))
			return FALSE
		if (data["kind"] == "env_sim")
			var/cur_tiles = Z.tile_count
			Z.from_list(data)
			Z.tile_count = cur_tiles
			Z.wake()
			return TRUE
		if (data["kind"] == "compartment")
			var/tk = clamp((isnum(data["temperature"]) ? data["temperature"] : 20) + 273.15, ENV_TCMB, ENV_MAX_TEMP_K)
			Z.mol_o2 = air_unit_kpa_tiles_to_mol(max(0, data["oxygen"]), tk)
			Z.mol_co2 = air_unit_kpa_tiles_to_mol(max(0, data["co2"]), tk)
			Z.mol_n2 = air_unit_kpa_tiles_to_mol(max(0, data["inert"]), tk)
			Z.mol_toxic = 0
			Z.temp_k = tk
			Z.wake()
			return TRUE
		return FALSE
	if (compartments_enabled())
		compartment_flush()
		var/datum/compartment/R = compartment_at(T, storey)
		if (!istype(R) || R.gone)
			return FALSE
		var/datum/habitat_ledger/L = R.air()
		if (data["kind"] == "compartment")
			L.oxygen = max(0, data["oxygen"])
			L.co2 = max(0, data["co2"])
			L.inert = max(0, data["inert"])
			if (isnum(data["temperature"]))
				L.temperature = data["temperature"]
			L.clamp_contents()
			R.held_air = L.breathable()
			return TRUE
		if (data["kind"] == "env_sim")
			var/tk2 = clamp(isnum(data["temp_k"]) ? data["temp_k"] : ENV_T20C, ENV_TCMB, ENV_MAX_TEMP_K)
			var/scale = (ENV_R_IDEAL_GAS * tk2) / (ENV_TILE_VOLUME_M3 * ENV_LITERS_PER_M3)
			L.oxygen = max(0, data["mol_o2"]) * scale
			L.co2 = max(0, data["mol_co2"]) * scale
			L.inert = max(0, data["mol_n2"]) * scale
			L.temperature = tk2 - 273.15
			L.clamp_contents()
			R.held_air = L.breathable()
			return TRUE
	return FALSE

// ---------------------------------------------------------------- what is open

/// Returns the open places of the room turf T is in on storey, nearest first, as list(turf, what is missing). Empty when it is closed.
/// When limit > 0, returns at most limit nearest leaks in O(V * limit) instead of sorting every vent.
/proc/room_leaks(turf/T, storey = 0, limit = 0)
	. = list()
	if (!istype(T))
		return
	if (core_hooks().env_sim_enabled(T.z))
		var/datum/env_zone/Z = env_zone_at(T, storey, TRUE)
		if (!Z)
			var/turf/floor/printed/FP = T
			. += list(list(T, istype(FP) || printed_side_at(T) ? "no roof" : (T.barren_open_ground() ? "no floor and roof" : "nothing around it")))
			return
		var/list/bportals = Z.breach_portals()
		if (Z.sealed && !length(bportals))
			return
		var/list/efound = list()
		for (var/list/BP in bportals)
			var/turf/BN = BP[1]
			var/bs = BP[2]
			if (!istype(BN) || efound[BN])
				continue
			efound[BN] = room_leak_kind(BN, BN, bs)
		var/ewant = limit > 0 ? min(limit, efound.len) : efound.len
		while (length(.) < ewant && efound.len)
			var/turf/enearest = null
			var/eleast = INFINITY
			for (var/turf/EN in efound)
				var/efar = (EN.x - T.x) ** 2 + (EN.y - T.y) ** 2
				if (efar < eleast)
					eleast = efar
					enearest = EN
			. += list(list(enearest, efound[enearest]))
			efound -= enearest
		return
	var/datum/compartment/R = compartment_at(T, storey)
	if (!R)
		var/turf/floor/printed/F = T
		. += list(list(T, istype(F) || printed_side_at(T) ? "no roof" : (T.barren_open_ground() ? "no floor and roof" : "nothing around it")))
		return
	if (!R.breaches)
		return
	var/list/found = list()
	for (var/list/V in R.vents)
		var/turf/inside = V[1]
		if (printed_open_hatch_at(inside, V[2]))
			found[inside] = "open hatch"
			continue
		for (var/d in cardinal)
			var/turf/N = get_step(inside, d)
			if (!N || found[N] || !compartment_cell_vacuum(N, V[2]))
				continue
			found[N] = room_leak_kind(N, inside, V[2])
	// Select nearest first: O(V * K) bounded when limit > 0.
	var/want = limit > 0 ? min(limit, found.len) : found.len
	while (length(.) < want && found.len)
		var/turf/nearest = null
		var/least = INFINITY
		for (var/turf/N in found)
			var/far = (N.x - T.x) ** 2 + (N.y - T.y) ** 2
			if (far < least)
				least = far
				nearest = N
		. += list(list(nearest, found[nearest]))
		found -= nearest

/// Returns what is missing at turf N, open to the room's tile inside.
/proc/room_leak_kind(turf/N, turf/inside, storey)
	if (printed_open_hatch_at(N, storey))
		return "open hatch"
	if (storey_locate_at(/obj/structure/window_frame/printed, N, storey) || storey_locate_at(/obj/structure/window_frame/printed, inside, storey))
		return "broken window"
	return istype(N, /turf/floor/printed) ? "no roof" : "no wall"

/// Returns the open hatch or door on turf T's storey, or null.
/proc/printed_open_hatch_at(turf/T, storey)
	var/obj/structure/simple_door/D = storey_locate_at(/obj/structure/simple_door, T, storey)
	return D && !D.density ? D : null

/// Returns where turf there is, seen from turf here, for players: "2 tiles north, 1 east" or "right here".
/proc/tile_offset_text(turf/here, turf/there)
	var/dx = there.x - here.x
	var/dy = there.y - here.y
	var/list/words = list()
	if (dy)
		words += "[abs(dy)] tile[abs(dy) == 1 ? "" : "s"] [dy > 0 ? "north" : "south"]"
	if (dx)
		words += dy ? "[abs(dx)] [dx > 0 ? "east" : "west"]" : "[abs(dx)] tile[abs(dx) == 1 ? "" : "s"] [dx > 0 ? "east" : "west"]"
	return words.len ? jointext(words, ", ") : "right here"

/// Returns list room_leaks() found, as seen from turf here, as a line for players: "no wall 2 tiles north; open hatch 1 tile east".
/proc/room_leak_text(turf/here, list/leaks)
	var/list/words = list()
	for (var/i in 1 to min(leaks.len, AIR_UNIT_NAMED))
		var/list/L = leaks[i]
		words += "[L[2]] [tile_offset_text(here, L[1])]"
	if (leaks.len > AIR_UNIT_NAMED)
		words += "and [leaks.len - AIR_UNIT_NAMED] more"
	return jointext(words, "; ")

/// A puff of mist that drifts off an open place in a room.
/obj/effect/effect/loom_puff
	name = "mist"
	icon = 'icons/obj/loom.dmi'
	icon_state = "puff"
	pixel_x = -16
	layer = MOB_LAYER + 0.1
	anchored = TRUE

// It is gone in seconds, so one caught by a save goes at once.
/obj/effect/effect/loom_puff/after_load()
	..()
	qdel(src)

/// Lets a puff of mist rise at turf T for everyone near it.
/proc/loom_puff_at(turf/T)
	var/obj/effect/effect/loom_puff/P = new(T)
	P.alpha = 0
	animate(P, alpha = 170, pixel_z = 4, time = 8, easing = SINE_EASING)
	animate(alpha = 0, pixel_z = 14, time = 17, easing = SINE_EASING)
	free_view_passing(P)
	QDEL_IN(P, 26)
	return P

// ---------------------------------------------------------------- the unit

/obj/structure/life_support/air_unit
	name = "air unit"
	desc = "Fills the closed room it stands in with air, scrubs carbon dioxide and keeps it warm. Cable it to a power grid or keep a powered lander nearby to recharge its internal battery."
	icon = 'icons/obj/loom.dmi' // tests/sprites/create_loom.py
	icon_state = "air_open"
	pixel_x = -16
	tilt_icon = 'icons/obj/loom_tilt.dmi'
	tilt_state = "*"
	tilt_foot = 40
	density = FALSE
	powerneeded = 5
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	/// Oxygen left in its bottle, in kPa-tiles.
	var/bottle = AIR_UNIT_BOTTLE
	/// Seconds of internal battery remaining. Starts full so the first room pressurizes before wiring.
	var/battery = AIR_UNIT_BATTERY
	/// What it last said about its room: "open", "filling", "dry", "unpowered", "good" or null before it looked.
	var/tmp/told = null
	var/tmp/looking = FALSE
	/// TRUE when it found only a hatch open and waits to see it shut again.
	var/tmp/hatch_seen = FALSE
	/// Attached env_sim zone when core_hooks().env_sim_enabled(z) is active.
	var/tmp/datum/env_zone/attached_zone = null

/obj/structure/life_support/air_unit/persistence_runtime_var(key)
	return (key == "attached_zone") || ..()

/obj/structure/life_support/air_unit/New()
	..()
	set_light(3, 1, "#ffe8c0")
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_env_zone()
	look_again(5)

/obj/structure/life_support/air_unit/after_load()
	..()
	battery = clamp(battery, 0, AIR_UNIT_BATTERY)
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		attach_env_zone()
	look_again(5)

/obj/structure/life_support/air_unit/Destroy()
	attached_zone = env_device_bind_zone(src, attached_zone, null, FALSE)
	return ..()

/// Attaches this air unit to its containing env_sim zone when env_sim is enabled.
/obj/structure/life_support/air_unit/proc/attach_env_zone()
	if (!isturf(loc) || !core_hooks().env_sim_enabled(z))
		return null
	var/datum/env_zone/Z = env_zone_at(get_turf(src), storey_fitting, TRUE)
	attached_zone = env_device_bind_zone(src, attached_zone, Z, TRUE)
	return attached_zone

/// Resolves this air unit's live env_sim zone, rebinding across topology changes.
/obj/structure/life_support/air_unit/proc/env_zone()
	if (!isturf(loc) || !core_hooks().env_sim_enabled(z))
		return null
	attached_zone = env_device_resolve_zone(src, attached_zone, FALSE)
	return attached_zone

/obj/structure/life_support/air_unit/tilt_look()
	return icon_state

/// Returns a nearby landed lander with spare battery to charge this unit, or null.
/obj/structure/life_support/air_unit/proc/near_lander()
	for (var/obj/structure/landed_lander/L in landed_landers)
		if (!QDELETED(L) && L.z == z && get_dist(L, src) <= AIR_UNIT_LANDER_REACH && L.power_seconds > AIR_UNIT_LANDER_KEEP)
			return L
	return null

/// Turns it with its back to a wall beside it, or to face user where there is none.
/obj/structure/life_support/air_unit/proc/stand_to_wall(mob/user)
	var/turf/T = get_turf(src)
	for (var/d in list(NORTH, WEST, EAST, SOUTH))
		var/turf/N = get_step(T, d)
		if (N && (N.density || (printed_side_at(N) && !storey_locate_at(/obj/structure/simple_door, N, 0))))
			set_dir(turn(d, 180))
			return
	if (user && get_turf(user) != T)
		set_dir(get_carginal_dir(src, user))

/// Returns the sealed room it stands in as found so far, or null.
/obj/structure/life_support/air_unit/proc/room()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	var/datum/compartment/R = compartment_get(T, storey_fitting)
	return R && !R.gone ? R : null

/// Returns TRUE when what it stands in is closed: its env_sim zone, room, or habitat module.
/obj/structure/life_support/air_unit/proc/room_closed()
	if (!isturf(loc))
		return FALSE
	if (core_hooks().env_sim_enabled(z))
		var/datum/env_zone/Z = env_zone()
		return istype(Z) && Z.sealed && !length(Z.breach_portals())
	var/datum/compartment/R = room()
	if (!R && compartments_enabled())
		R = compartment_at(get_turf(src), storey_fitting)
	if (R)
		return !R.breaches
	var/obj/structure/habitat_core/C = habitat_core_of(src)
	return C ? !C.breaches() : FALSE

/// Steps this air unit inside an env_sim zone over dt seconds. Returns TRUE while actively working.
/obj/structure/life_support/air_unit/proc/env_step(dt = 1)
	if (!isnum(dt) || dt <= 0 || !isturf(loc) || !core_hooks().env_sim_enabled(z))
		return FALSE
	var/datum/env_zone/Z = env_zone()
	if (!istype(Z) || !Z.sealed || length(Z.breach_portals()))
		return FALSE
	var/grid_powered = powersource && has_power()
	if (grid_powered)
		battery = min(AIR_UNIT_BATTERY, battery + dt * AIR_UNIT_CABLE_CHARGE)
	else if (battery < AIR_UNIT_BATTERY)
		var/obj/structure/landed_lander/LD = near_lander()
		if (LD)
			LD.cabin()
			var/given = min(dt * AIR_UNIT_LANDER_CHARGE, AIR_UNIT_BATTERY - battery, LD.power_seconds - AIR_UNIT_LANDER_KEEP)
			if (given > 0)
				LD.power_seconds -= given
				battery += given
	// Passive thermal loss toward barren ambient on sealed unheated rooms (1.5x in cold snaps).
	var/amb_k = clamp(barren_ambient_c() + 273.15, ENV_TCMB, ENV_MAX_TEMP_K)
	if (Z.temp_k > amb_k + ENV_EPSILON_K)
		var/cool_scale = barren_cold_active() ? 1.5 : 1
		var/cool_alpha = clamp(0.00035 * cool_scale * dt, 0, 0.5)
		Z.apply_thermal((amb_k - Z.temp_k) * cool_alpha)
	if (!grid_powered && battery <= 0)
		return FALSE
	var/worked = FALSE
	var/heated = FALSE
	var/goal_k = AIR_UNIT_WARM_C + 273.15
	var/ref_k = max(Z.temp_k, goal_k)
	var/o2_deficit_kpa = max(0, AIR_UNIT_OXYGEN - Z.o2_kpa())
	var/o2_need_tiles = o2_deficit_kpa * max(1, Z.tile_count)
	var/o2_take_tiles = min(bottle, AIR_UNIT_OXYGEN_RATE * dt, o2_need_tiles)
	if (o2_take_tiles > 0.001)
		bottle = max(0, bottle - o2_take_tiles)
		Z.add_gas(air_unit_kpa_tiles_to_mol(o2_take_tiles, ref_k), 0, 0, 0, goal_k)
		worked = TRUE
	var/n2_deficit_kpa = max(0, AIR_UNIT_INERT - Z.n2_kpa())
	var/n2_need_tiles = n2_deficit_kpa * max(1, Z.tile_count)
	var/n2_take_tiles = min(AIR_UNIT_INERT_RATE * dt, n2_need_tiles)
	if (n2_take_tiles > 0.001)
		Z.add_gas(0, air_unit_kpa_tiles_to_mol(n2_take_tiles, ref_k), 0, 0, goal_k)
		worked = TRUE
	var/co2_excess_kpa = max(0, Z.co2_kpa() - AIR_UNIT_CO2)
	if (co2_excess_kpa > 0.01)
		var/scrub_tiles = min(AIR_UNIT_SCRUB_RATE * dt, co2_excess_kpa * max(1, Z.tile_count))
		var/scrub_mol = air_unit_kpa_tiles_to_mol(scrub_tiles, Z.temp_k)
		if (scrub_mol > 0)
			Z.remove_specific_gas(0, 0, scrub_mol, 0)
			worked = TRUE
	if (Z.temp_k < goal_k - 0.1)
		Z.apply_thermal(min(goal_k - Z.temp_k, AIR_UNIT_WARM_RATE * dt))
		worked = TRUE
		heated = TRUE
	if (worked && !grid_powered)
		var/drain = dt * (heated && barren_cold_active() ? 1.5 : 1)
		battery = max(0, battery - drain)
	return worked

// In an open room everything it let out would be gone at once, so it waits.
/obj/structure/life_support/air_unit/work(datum/habitat_ledger/L, seconds)
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		return env_step(seconds)
	if (seconds <= 0 || !room_closed())
		return FALSE
	var/grid_powered = powersource && has_power()
	if (grid_powered)
		battery = min(AIR_UNIT_BATTERY, battery + seconds * AIR_UNIT_CABLE_CHARGE)
	else if (battery < AIR_UNIT_BATTERY)
		var/obj/structure/landed_lander/LD = near_lander()
		if (LD)
			LD.cabin()
			var/given = min(seconds * AIR_UNIT_LANDER_CHARGE, AIR_UNIT_BATTERY - battery, LD.power_seconds - AIR_UNIT_LANDER_KEEP)
			if (given > 0)
				LD.power_seconds -= given
				battery += given
	if (!grid_powered && battery <= 0)
		return FALSE
	var/worked = FALSE
	var/heated = FALSE
	var/oxygen = min(bottle, AIR_UNIT_OXYGEN_RATE * seconds, AIR_UNIT_OXYGEN * L.volume - L.oxygen)
	if (oxygen > 0)
		bottle -= oxygen
		L.add_gas(oxygen)
		worked = TRUE
	var/inert = min(AIR_UNIT_INERT_RATE * seconds, AIR_UNIT_INERT * L.volume - L.inert)
	if (inert > 0)
		L.add_gas(0, 0, inert)
		worked = TRUE
	var/foul = min(AIR_UNIT_SCRUB_RATE * seconds, L.co2 - AIR_UNIT_CO2 * L.volume)
	if (foul > 0)
		L.scrub_co2(foul)
		worked = TRUE
	if (L.temperature < AIR_UNIT_WARM_C)
		L.temperature = min(AIR_UNIT_WARM_C, L.temperature + AIR_UNIT_WARM_RATE * seconds)
		worked = TRUE
		heated = TRUE
	if (worked && !grid_powered)
		var/drain = seconds * (heated && barren_cold_active() ? 1.5 : 1)
		battery = max(0, battery - drain)
	return worked

/// Returns the air of the room or module it stands in, brought up to now, or null.
/obj/structure/life_support/air_unit/proc/room_air()
	var/datum/compartment/R = compartment_of(src)
	if (R)
		return R.air()
	var/obj/structure/habitat_core/C = habitat_core_of(src)
	return C?.air()

/// Returns how its room is now: "open", "filling", "dry", "unpowered" or "good".
/obj/structure/life_support/air_unit/proc/room_state()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		var/datum/env_zone/Z = env_zone()
		if (!Z || !room_closed())
			return "open"
		if (env_zone_breathable(Z) && (Z.temp_k - 273.15) >= (told == "good" ? AIR_UNIT_CHILLED_C : AIR_UNIT_GOOD_C))
			return "good"
		if (!(powersource && has_power()) && battery <= 0)
			return "unpowered"
		return bottle <= 0 && Z.o2_kpa() < AIR_UNIT_OXYGEN - 1 ? "dry" : "filling"
	var/datum/habitat_ledger/L = room_air()
	if (!L || !room_closed())
		return "open"
	if (L.breathable() && L.temperature >= (told == "good" ? AIR_UNIT_CHILLED_C : AIR_UNIT_GOOD_C))
		return "good"
	if (!(powersource && has_power()) && battery <= 0)
		return "unpowered"
	return bottle <= 0 && L.oxygen_kpa() < AIR_UNIT_OXYGEN - 1 ? "dry" : "filling"

/// Returns about how many seconds it needs until the air in ledger L (or env_zone Z) is good.
/obj/structure/life_support/air_unit/proc/seconds_to_good(datum/habitat_ledger/L, datum/env_zone/Z = null)
	if (istype(Z))
		var/vol = max(1, Z.tile_count)
		return max(0, ((AIR_UNIT_BREATHE_OXYGEN - Z.o2_kpa()) * vol) / AIR_UNIT_OXYGEN_RATE, ((AIR_UNIT_BREATHE_KPA - Z.pressure_kpa()) * vol) / (AIR_UNIT_OXYGEN_RATE + AIR_UNIT_INERT_RATE), (AIR_UNIT_GOOD_C - (Z.temp_k - 273.15)) / AIR_UNIT_WARM_RATE)
	return max(0, (AIR_UNIT_BREATHE_OXYGEN * L.volume - L.oxygen) / AIR_UNIT_OXYGEN_RATE, (AIR_UNIT_BREATHE_KPA * L.volume - L.oxygen - L.inert) / (AIR_UNIT_OXYGEN_RATE + AIR_UNIT_INERT_RATE), (AIR_UNIT_GOOD_C - L.temperature) / AIR_UNIT_WARM_RATE)

/// Returns the open places of its room (room_leaks()).
/obj/structure/life_support/air_unit/proc/leaks(limit = 0)
	return room_leaks(get_turf(src), storey_fitting, limit)

/// Returns what its display says about the room in state (room_state()).
/obj/structure/life_support/air_unit/proc/report(state, list/known_leaks = null)
	var/datum/env_zone/Z = (isturf(loc) && core_hooks().env_sim_enabled(z)) ? env_zone() : null
	var/datum/habitat_ledger/L = Z ? null : room_air()
	var/p_kpa = Z ? Z.pressure_kpa() : (L ? L.pressure_kpa() : 0)
	var/temp_c = Z ? (Z.temp_k - 273.15) : (L ? L.temperature : 0)
	switch (state)
		if ("good")
			return "The air in here is good to breathe: [round(p_kpa)] kPa, [round(temp_c)] C."
		if ("filling")
			return "The room is closed and filling: [round(p_kpa)] kPa, about [max(1, round(seconds_to_good(L, Z), 5))] seconds to go."
		if ("dry")
			return "The room is closed, but the oxygen bottle is empty. Couple a transfer hose to the unit."
		if ("unpowered")
			return "The room is closed, but the battery is flat. Cable the unit to live power or recharge beside a lander."
	if (!compartments_enabled() && !(isturf(loc) && core_hooks().env_sim_enabled(z)))
		return "This is no place it can fill."
	return "The room isn't closed: [room_leak_text(get_turf(src), known_leaks ? known_leaks : leaks())]."

/// Returns TRUE when a conscious player client is near enough to see mist puffs.
/obj/structure/life_support/air_unit/proc/has_nearby_viewer()
	for (var/client/C in clients)
		var/mob/M = C.mob
		if (M && M.stat == CONSCIOUS && M.z == z && get_dist(M, src) <= 8)
			return TRUE
	return FALSE

/// Looks at its room, says so when it has changed, and looks again in a while.
/obj/structure/life_support/air_unit/proc/look()
	looking = FALSE
	if (QDELETED(src) || !isturf(loc))
		return
	var/state = room_state()
	var/list/open_leaks = state == "open" ? leaks() : null
	// Someone going in or out is no news: the hatch shuts itself.
	if (state == "open" && told == "good" && !hatch_seen && only_hatch_open(open_leaks))
		hatch_seen = TRUE
		look_again(AIR_UNIT_HATCH_TIME)
		return
	hatch_seen = FALSE
	if (state == "open" && (compartments_enabled() || core_hooks().env_sim_enabled(z)) && has_nearby_viewer())
		show_leaks(open_leaks)
	if (core_hooks().env_sim_enabled(z))
		var/datum/env_zone/EZ = env_zone()
		if (EZ && room_closed() && state != "unpowered" && (state == "filling" || (EZ.temp_k - 273.15) < AIR_UNIT_WARM_C - 1))
			EZ.wake()
	if (state != told)
		told = state
		update_icon()
		if (state == "good")
			var/datum/compartment/R = compartment_of(src)
			if (R)
				R.held_air = TRUE
				R.alarm_ready = TRUE // air_alarms.dm: from now on it is a fault when this air goes
			var/obj/map_metadata/nomads/barren/landing_party/LP = map
			if (istype(LP))
				LP.sol_zero_milestone("first_breath")
				if (powersource && has_power())
					LP.sol_zero_milestone("outpost")
		playsound(loc, state == "good" ? 'sound/machines/ping.ogg' : 'sound/machines/click.ogg', 40, TRUE)
		visible_message(state == "good" || state == "filling" ? SPAN_NOTICE("\The [src]: \"[report(state, open_leaks)]\"") : SPAN_WARNING("\The [src]: \"[report(state, open_leaks)]\""))
	look_again(state == "good" ? AIR_UNIT_LOOK_STEADY : AIR_UNIT_LOOK)

/// Returns TRUE when open hatches are all that keeps its room open.
/obj/structure/life_support/air_unit/proc/only_hatch_open(list/known_leaks = null)
	var/list/found = known_leaks ? known_leaks : leaks()
	for (var/list/L in found)
		if (L[2] != "open hatch")
			return FALSE
	return TRUE

/// Has it look at its room again in delay.
/obj/structure/life_support/air_unit/proc/look_again(delay)
	if (looking || QDELETED(src))
		return
	looking = TRUE
	addtimer(CALLBACK(src, PROC_REF(look)), delay)

/// Lets mist out at the nearest open places of its room. Returns how many it showed.
/obj/structure/life_support/air_unit/proc/show_leaks(list/known_leaks = null)
	. = 0
	var/list/found = known_leaks ? known_leaks : leaks(AIR_UNIT_PUFFS)
	for (var/list/L in found)
		if (. >= AIR_UNIT_PUFFS)
			return
		loom_puff_at(L[1])
		.++

/obj/structure/life_support/air_unit/update_icon()
	icon_state = "air_[told == "good" || told == "filling" ? told : "open"]"

/obj/structure/life_support/air_unit/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Bottle: [round(bottle)] of [AIR_UNIT_BOTTLE] units of oxygen. Battery: [round(100 * battery / AIR_UNIT_BATTERY)]% ([round(battery / 60)] min)."))

/// Refills H's pressure suit air tank and recharges its heater battery from this unit.
/obj/structure/life_support/air_unit/proc/service_suit(mob/living/human/H, silent_if_none = FALSE)
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return FALSE
	settle_owner_air()
	var/grid_powered = powersource && has_power()
	var/avail_power = grid_powered ? 720 : battery
	var/list/res = pressure_suit_service(H, src, bottle, avail_power)
	if (!islist(res))
		return FALSE
	var/spent_o2 = res["o2"]
	var/spent_power = res["power"]
	if (spent_o2 > 0)
		bottle = max(0, bottle - spent_o2)
	if (spent_power > 0 && !grid_powered)
		battery = max(0, battery - spent_power)
	if (spent_o2 > 0 || spent_power > 0)
		to_chat(H, SPAN_NOTICE(res["msg"]))
		return TRUE
	if (!silent_if_none && res["msg"])
		to_chat(H, SPAN_NOTICE(res["msg"]))
	return FALSE

/obj/structure/life_support/air_unit/verb/service_suit_verb()
	set name = "Service Pressure Suit"
	set category = null
	set src in view(1)
	if (ishuman(usr))
		service_suit(usr, FALSE)

/obj/structure/life_support/air_unit/attack_hand(mob/user)
	if (!ishuman(user) || user.incapacitated() || !within_reach(user, src))
		return
	var/state = room_state()
	to_chat(user, state == "good" || state == "filling" ? SPAN_NOTICE(report(state)) : SPAN_WARNING(report(state)))
	service_suit(user, TRUE)

/// Takes the unit up. Returns the piece it became, with what is left in its bottle and battery.
/obj/structure/life_support/air_unit/proc/lift_piece()
	settle_owner_air()
	var/obj/item/stack/printed/air_unit/P = new(get_turf(src), 1)
	P.bottle = bottle
	P.battery = battery
	qdel(src)
	return P

/obj/structure/life_support/air_unit/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/transfer_hose))
		return // the hose couples itself (afterattack)
	if (istype(W, /obj/item/pressure_tank) || istype(W, /obj/item/clothing/suit/pressure_suit))
		service_suit(user, FALSE)
		return TRUE
	if (istype(W, /obj/item/stack/cable_coil))
		. = ..()
		var/obj/map_metadata/nomads/barren/landing_party/LP = map
		if (istype(LP) && powersource && has_power() && room_closed())
			LP.sol_zero_milestone("outpost")
		return .
	if (!printed_loosening_tool(W))
		return ..()
	if (printed_work_loose(src, W, user))
		lift_piece()
	return TRUE

/obj/structure/life_support/air_unit/hose_fits()
	return TRUE

/obj/structure/life_support/air_unit/hose_room(id)
	return id == "oxygen" ? max(0, AIR_UNIT_BOTTLE - bottle) : 0

/obj/structure/life_support/air_unit/hose_move(id, amount)
	if (id == "oxygen" && amount > 0)
		settle_owner_air() // the time so far ran on what was in it
		bottle = min(AIR_UNIT_BOTTLE, bottle + amount)

#undef AIR_UNIT_BOTTLE
#undef AIR_UNIT_BATTERY
#undef AIR_UNIT_CABLE_CHARGE
#undef AIR_UNIT_LANDER_CHARGE
#undef AIR_UNIT_LANDER_REACH
#undef AIR_UNIT_LANDER_KEEP
#undef AIR_UNIT_OXYGEN
#undef AIR_UNIT_INERT
#undef AIR_UNIT_OXYGEN_RATE
#undef AIR_UNIT_INERT_RATE
#undef AIR_UNIT_WARM_RATE
#undef AIR_UNIT_WARM_C
#undef AIR_UNIT_SCRUB_RATE
#undef AIR_UNIT_CO2
#undef AIR_UNIT_BREATHE_OXYGEN
#undef AIR_UNIT_BREATHE_KPA
#undef AIR_UNIT_GOOD_C
#undef AIR_UNIT_CHILLED_C
#undef AIR_UNIT_LOOK
#undef AIR_UNIT_LOOK_STEADY
#undef AIR_UNIT_HATCH_TIME
#undef AIR_UNIT_PUFFS
#undef AIR_UNIT_NAMED
