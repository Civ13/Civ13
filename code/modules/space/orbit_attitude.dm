// ============================================================
// Station attitude hold (docs/orbit-drift.md)
// ------------------------------------------------------------
// Every station in orbit has an attitude: how far, in degrees, it has turned
// from its proper facing (solar wings to the sun, berths along the orbit), and
// how fast it is still turning, in degrees per minute. The orbit registry
// keeps both per party, as plain numbers (never a world.time), next to the
// altitude (orbit_upkeep.dm).
//
// Knocks set it turning: a capsule docking at a berth, each reboost burn, a
// module pod released or hard docked, and debris punching the hull. It keeps
// turning until something stops it.
//
// The hold: with the station's attitude hold on (a button at the station
// steward, station_steward.dm; never by voice), its control gear works every
// hazard step (surface_hazards.dm):
// - RCS jets (1969) burn rocket propellant to kill the spin and turn back;
//   strong, but every degree costs propellant.
// - Gyroscopes (2013) do it on cable power alone, more slowly.
// With the hold off, or with no working gear, the station keeps turning.
//
// What it costs to be off: fixed solar wings lose output with the cosine of
// the error and tracking arrays only past 45 degrees; reboost burns climb
// less; and past ORBIT_ATTITUDE_BAD degrees, or spinning faster than
// ORBIT_ATTITUDE_BAD_RATE, its berths turn capsules away and pods cannot hard
// dock. The crew are warned when it goes badly off and when it is steady
// again.
// ============================================================

#define ORBIT_ATTITUDE_BAD 15
#define ORBIT_ATTITUDE_BAD_RATE 10
#define ORBIT_ATTITUDE_MAX_RATE 120
// Degrees per minute of spin the structure itself sheds each second, so a
// station with nothing fitted still settles instead of turning for ever.
#define ORBIT_ATTITUDE_SETTLE 1
#define ORBIT_GYRO_DAMP 6
#define ORBIT_GYRO_TURN 0.5
#define ORBIT_GYRO_POWER 5
#define ORBIT_JETS_DAMP 30
#define ORBIT_JETS_TURN 2
#define ORBIT_JETS_UNIT 10
#define ORBIT_JETS_TANK 100
#define ORBIT_JETS_FIRING 30

// ---------------------------------------------------------------- registry

// party = degrees off its proper facing, -180 to 180.
/obj/structure/orbit_registry/var/list/attitude_error = list()
// party = degrees per minute it is turning.
/obj/structure/orbit_registry/var/list/attitude_rate = list()
// party = 0 when the crew switched the hold off (on by default).
/obj/structure/orbit_registry/var/list/attitude_hold = list()

/// Returns a number from an attitude table of the registry, or 0.
/proc/orbit_attitude_value(list/table, party)
	if (!islist(table) || !istext(party))
		return 0
	var/v = table[party]
	return isnum(v) ? v : 0

/// Returns how many degrees party's station is off its proper facing (-180 to 180).
/proc/orbit_attitude_error(party)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	return R ? orbit_attitude_value(R.attitude_error, party) : 0

/// Returns how fast party's station is turning, in degrees per minute (signed).
/proc/orbit_attitude_rate(party)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	return R ? orbit_attitude_value(R.attitude_rate, party) : 0

/// Returns TRUE when party's station has its attitude hold on.
/proc/orbit_attitude_hold(party)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R || !islist(R.attitude_hold) || !istext(party))
		return TRUE
	return R.attitude_hold[party] != 0

/// Wraps degrees into -180 to 180.
/proc/orbit_attitude_wrap(deg)
	// Not %: it drops the fraction.
	while (deg > 180)
		deg -= 360
	while (deg < -180)
		deg += 360
	return deg

/// Sets party's attitude error and turn rate. Returns TRUE when set.
/proc/orbit_set_attitude(party, error, rate)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R || !party_train_valid_party(party) || !isnum(error) || !isnum(rate) || abs(error) > 1e6)
		return FALSE
	if (!islist(R.attitude_error))
		R.attitude_error = list()
	if (!islist(R.attitude_rate))
		R.attitude_rate = list()
	error = orbit_attitude_wrap(error)
	rate = clamp(rate, -ORBIT_ATTITUDE_MAX_RATE, ORBIT_ATTITUDE_MAX_RATE)
	// Tiny leftovers count as steady, so the tables stay small.
	if (abs(error) < 0.05 && abs(rate) < 0.05)
		R.attitude_error -= party
		R.attitude_rate -= party
		return TRUE
	R.attitude_error[party] = round(error, 0.01)
	R.attitude_rate[party] = round(rate, 0.01)
	return TRUE

/// Switches party's attitude hold on or off. Returns TRUE when set.
/proc/orbit_set_attitude_hold(party, on)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R || !party_train_valid_party(party))
		return FALSE
	if (!islist(R.attitude_hold))
		R.attitude_hold = list()
	if (on)
		R.attitude_hold -= party
	else
		R.attitude_hold[party] = 0
	return TRUE

/// Returns TRUE when party's station is badly off: berths refuse, pods cannot dock.
/proc/orbit_attitude_bad(party)
	if (!istext(party))
		return FALSE
	return abs(orbit_attitude_error(party)) > ORBIT_ATTITUDE_BAD || abs(orbit_attitude_rate(party)) > ORBIT_ATTITUDE_BAD_RATE

/// Returns TRUE when party's station has any attitude gear fitted, working or not.
/proc/orbit_attitude_geared(party)
	if (!istext(party))
		return FALSE
	for (var/level in orbit_station_lots(party))
		if (length(orbit_attitude_gear_on(level)))
			return TRUE
	return FALSE

/// Returns why party's station turns docking away now, or null.
/proc/orbit_attitude_docking_refusal(party)
	if (!orbit_attitude_bad(party))
		return null
	// A station with nothing fitted to steady itself is never shut out of its
	// own berths: the jets and gyroscopes it needs would have to come up
	// through them. It still loses solar output and reboost height.
	if (!orbit_attitude_geared(party))
		return null
	return "The station is [round(abs(orbit_attitude_error(party)))] degrees off its facing[abs(orbit_attitude_rate(party)) >= 1 ? " and turning" : ""]: steady it before anything docks."

// ---------------------------------------------------------------- knocks

/// Knocks party's station turning by about amount degrees per minute, either way. Returns the new rate.
/proc/orbit_attitude_knock(party, amount, why = null)
	if (!orbit_world() || !istext(party) || !isnum(amount) || amount <= 0)
		return 0
	var/before = orbit_attitude_bad(party)
	var/rate = orbit_attitude_rate(party) + pick(-1, 1) * amount
	orbit_set_attitude(party, orbit_attitude_error(party), rate)
	if (why)
		log_game("Orbit attitude: [party] knocked [amount] deg/min by [why] (now [round(orbit_attitude_rate(party), 0.1)] deg/min).")
	if (!before && orbit_attitude_bad(party))
		orbit_station_announce(party, orbit_attitude_warning(TRUE))
	return orbit_attitude_rate(party)

/// Knocks the station whose lot where lies in (an atom or a lot number), if any.
/proc/orbit_attitude_knock_at(where, amount, why = null)
	var/party = orbit_station_party(where)
	if (party)
		return orbit_attitude_knock(party, amount, why)
	return 0

/// Returns the crew warning for going badly off (bad TRUE) or steady again.
/proc/orbit_attitude_warning(bad)
	if (bad)
		return SPAN_DANGER("The station is turning off its facing! The solar wings lose the sun and the berths turn ships away until the attitude hold steadies it.")
	return SPAN_NOTICE("The station steadies on its facing again.")

// ---------------------------------------------------------------- hold

/// Returns the attitude gear of the given type in party's station lots.
/proc/orbit_attitude_gear(party, type)
	. = list()
	for (var/level in orbit_station_lots(party))
		for (var/obj/structure/S in orbit_attitude_gear_on(level))
			if (istype(S, type) && !QDELETED(S))
				. += S

/// Returns every attitude gear structure in lot.
/proc/orbit_attitude_gear_on(lot)
	. = list()
	for (var/obj/structure/orbit_rcs_jets/J in orbit_rcs_jets)
		if (orbit_lot_of(J) == lot)
			. += J
	for (var/obj/structure/orbit_gyroscope/G in orbit_gyroscopes)
		if (orbit_lot_of(G) == lot)
			. += G

/// Moves value toward zero by up to amount. Returns the new value.
/proc/orbit_attitude_toward_zero(value, amount)
	if (amount <= 0)
		return value
	if (value > 0)
		return max(0, value - amount)
	return min(0, value + amount)

// One step of seconds: the station turns at its rate, then its hold (if on)
// works against the spin and the error. Warns when it goes badly off or steadies.
/// Advances party's attitude by seconds and runs its attitude hold.
/proc/orbit_attitude_step(party, seconds)
	if (!istext(party) || !isnum(seconds) || seconds <= 0)
		return FALSE
	var/before = orbit_attitude_bad(party)
	var/rate = orbit_attitude_rate(party)
	var/error = orbit_attitude_error(party) + rate * seconds / 60
	var/held = FALSE
	if (orbit_attitude_hold(party) && (abs(rate) >= 0.05 || abs(error) >= 0.05))
		// Gyroscopes first: free, on power.
		for (var/obj/structure/orbit_gyroscope/G in orbit_attitude_gear(party, /obj/structure/orbit_gyroscope))
			if (!G.spinning())
				continue
			held = TRUE
			rate = orbit_attitude_toward_zero(rate, ORBIT_GYRO_DAMP * seconds)
			error = orbit_attitude_toward_zero(error, ORBIT_GYRO_TURN * seconds)
		// Then the jets, for what is left, at a unit of propellant per ORBIT_JETS_UNIT.
		for (var/obj/structure/orbit_rcs_jets/J in orbit_attitude_gear(party, /obj/structure/orbit_rcs_jets))
			if (abs(rate) < 0.05 && abs(error) < 0.05)
				break
			if (J.propellant <= 0)
				continue
			var/damp = min(abs(rate), ORBIT_JETS_DAMP * seconds)
			var/turn = min(abs(error), ORBIT_JETS_TURN * seconds)
			var/cost = (damp + turn) / ORBIT_JETS_UNIT
			if (cost > J.propellant)
				var/share = J.propellant / cost
				damp *= share
				turn *= share
				cost = J.propellant
			J.propellant = max(0, J.propellant - cost)
			J.fire()
			held = TRUE
			rate = orbit_attitude_toward_zero(rate, damp)
			error = orbit_attitude_toward_zero(error, turn)
	// Nothing held it: the structure's own stiffness takes the spin off slowly,
	// so a knock ends in a steady station turned off its facing, not one
	// turning for ever.
	if (!held)
		rate = orbit_attitude_toward_zero(rate, ORBIT_ATTITUDE_SETTLE * seconds)
	orbit_set_attitude(party, error, rate)
	var/after = orbit_attitude_bad(party)
	if (after != before)
		orbit_station_announce(party, orbit_attitude_warning(after))
	return TRUE

// ---------------------------------------------------------------- penalties

/// Returns the share of a station solar wing's output that party's attitude leaves it (0 to 1).
/proc/orbit_attitude_sun_share(party, tracking = FALSE)
	var/off = abs(orbit_attitude_error(party))
	if (tracking)
		off = max(0, off - 45)
	if (off >= 90)
		return 0
	return cos(off)

/// Returns the share of a reboost burn's climb that party's attitude leaves it (0.25 to 1).
/proc/orbit_attitude_boost_share(party)
	var/off = abs(orbit_attitude_error(party))
	return off >= 75 ? 0.25 : max(0.25, cos(off))

/// Returns the steward's spoken attitude report for party.
/proc/orbit_attitude_report(party)
	if (!party)
		return "This station is not in orbit."
	var/error = orbit_attitude_error(party)
	var/rate = orbit_attitude_rate(party)
	var/list/parts = list()
	if (abs(error) < 1 && abs(rate) < 1)
		parts += "The station is steady on its facing"
	else
		parts += "The station is [round(abs(error))] degrees off its facing"
		if (abs(rate) >= 1)
			parts += "turning [round(abs(rate))] degrees a minute [(rate > 0) == (error > 0) || abs(error) < 1 ? "further off" : "back"]"
	parts += "attitude hold [orbit_attitude_hold(party) ? "on" : "off"]"
	var/jets = 0
	var/propellant = 0
	for (var/obj/structure/orbit_rcs_jets/J in orbit_attitude_gear(party, /obj/structure/orbit_rcs_jets))
		jets++
		propellant += J.propellant
	var/gyros = 0
	for (var/obj/structure/orbit_gyroscope/G in orbit_attitude_gear(party, /obj/structure/orbit_gyroscope))
		if (G.spinning())
			gyros++
	if (!jets && !gyros)
		parts += "and nothing to hold it: build RCS jets or a gyroscope. Until then it settles slowly by itself and its berths stay open"
	else
		parts += "[jets] RCS jet cluster[jets == 1 ? "" : "s"] with [round(propellant)] propellant, [gyros] gyroscope[gyros == 1 ? "" : "s"] spinning"
	if (orbit_attitude_bad(party))
		parts += "berths are turning ships away"
	return "[jointext(parts, ", ")]."

// Solar wings in orbit lose the sun as the station turns (modern_generation.dm calls this).
/obj/structure/civ_generator/solar/wing/orbit_sun_share()
	return orbit_attitude_sun_share(orbit_station_party(src), FALSE)

/obj/structure/civ_generator/solar/wing/tracking/orbit_sun_share()
	return orbit_attitude_sun_share(orbit_station_party(src), TRUE)

// ---------------------------------------------------------------- gear

var/global/list/orbit_rcs_jets = null
var/global/list/orbit_gyroscopes = null

/obj/structure/orbit_rcs_jets
	name = "RCS jet cluster"
	desc = "Four small thrusters on a boom, pointed every way around. With the station's attitude hold on they burn rocket propellant to stop it turning and bring it back to its facing."
	icon = 'icons/obj/orbit_drift.dmi'
	icon_state = "rcs_jets"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	var/propellant = 0
	var/tmp/firing_until = 0

/obj/structure/orbit_rcs_jets/New()
	..()
	LAZYINITLIST(orbit_rcs_jets)
	orbit_rcs_jets |= src

/obj/structure/orbit_rcs_jets/Destroy()
	if (orbit_rcs_jets)
		orbit_rcs_jets -= src
	return ..()

/obj/structure/orbit_rcs_jets/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Propellant: [round(propellant)]/[ORBIT_JETS_TANK]."))
	var/party = orbit_station_party(src)
	if (party)
		to_chat(user, SPAN_NOTICE(orbit_attitude_report(party)))

/obj/structure/orbit_rcs_jets/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		var/amount = min(ORBIT_JETS_TANK - propellant, W.reagents.get_reagent_amount("rocket_propellant"))
		if (amount <= 0)
			to_chat(user, SPAN_WARNING(propellant >= ORBIT_JETS_TANK ? "\The [src] is full." : "\The [src] takes only rocket propellant."))
			return
		W.reagents.remove_reagent("rocket_propellant", amount)
		propellant += amount
		to_chat(user, SPAN_NOTICE("You fill \the [src] ([round(propellant)]/[ORBIT_JETS_TANK])."))
		return
	return ..()

/// Shows the jets firing for a moment.
/obj/structure/orbit_rcs_jets/proc/fire()
	firing_until = world.time + ORBIT_JETS_FIRING
	icon_state = "rcs_jets_firing"
	addtimer(CALLBACK(src, PROC_REF(stop_firing)), ORBIT_JETS_FIRING)

/// Shows the jets at rest again once they stopped firing.
/obj/structure/orbit_rcs_jets/proc/stop_firing()
	if (!QDELETED(src) && world.time >= firing_until)
		icon_state = "rcs_jets"

/obj/structure/orbit_gyroscope
	name = "control moment gyroscope"
	desc = "A heavy flywheel on a gimbal, spun up on cable power. With the station's attitude hold on it stops the station turning and brings it back to its facing without burning anything. Cable it to the grid."
	icon = 'icons/obj/orbit_drift.dmi'
	icon_state = "gyroscope"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	powerneeded = ORBIT_GYRO_POWER

/obj/structure/orbit_gyroscope/New()
	..()
	LAZYINITLIST(orbit_gyroscopes)
	orbit_gyroscopes |= src

/obj/structure/orbit_gyroscope/Destroy()
	if (orbit_gyroscopes)
		orbit_gyroscopes -= src
	return ..()

/// Returns TRUE when the gyroscope is spun up: the age allows it and the grid powers it.
/obj/structure/orbit_gyroscope/proc/spinning()
	var/on = map && map.ordinal_age >= 8 && draw_cable_power()
	var/state = on ? "gyroscope_on" : "gyroscope"
	if (icon_state != state)
		icon_state = state
	return on

/obj/structure/orbit_gyroscope/examine(mob/user)
	..()
	if (map && map.ordinal_age < 8)
		to_chat(user, SPAN_WARNING("Its control electronics are beyond this age."))
	else
		to_chat(user, SPAN_NOTICE(spinning() ? "Its flywheel hums, spun up." : "Its flywheel is still. Cable it to a grid with [ORBIT_GYRO_POWER] power to spare."))
	var/party = orbit_station_party(src)
	if (party)
		to_chat(user, SPAN_NOTICE(orbit_attitude_report(party)))

#undef ORBIT_ATTITUDE_BAD
#undef ORBIT_ATTITUDE_BAD_RATE
#undef ORBIT_ATTITUDE_MAX_RATE
#undef ORBIT_ATTITUDE_SETTLE
#undef ORBIT_GYRO_DAMP
#undef ORBIT_GYRO_TURN
#undef ORBIT_GYRO_POWER
#undef ORBIT_JETS_DAMP
#undef ORBIT_JETS_TURN
#undef ORBIT_JETS_UNIT
#undef ORBIT_JETS_TANK
#undef ORBIT_JETS_FIRING
