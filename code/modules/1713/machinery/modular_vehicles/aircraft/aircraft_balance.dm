// Aircraft balance: where a plane's weight sits sets how it leaves the ground.
// ------------------------------------------------------------
// The plane designer marks where a sheet's weight sits against its wings
// (craft/design_balance.dm). A built plane works out the same from what it
// carries now, each time its load is weighed (aircraft_load()):
//   - pitch: rows the weight sits ahead of (nose-heavy) or behind
//     (tail-heavy) the middle of its wing sections;
//   - side: how far toward one wing, as a share of half its span
//     (side_balance() in vehicle_tipping.dm).
// More than AIRCRAFT_PITCH_FREE rows off the wings, or AIRCRAFT_SIDE_FREE of
// half the span to one side, lengthens the takeoff roll. More than
// AIRCRAFT_PITCH_LIMIT rows off and the pilot can't lift the nose (or hold the
// tail down) at all. Planes without wings (helicopters) are left out.
// ============================================================

#define AIRCRAFT_PITCH_FREE 1      // rows off the wings a plane flies with, as the designer warns
#define AIRCRAFT_PITCH_LIMIT 3     // rows off past which it can't take off
#define AIRCRAFT_PITCH_ROLL 0.5    // longer roll per row past the free rows
#define AIRCRAFT_SIDE_FREE 0.25    // share of half the span toward one wing, as the designer warns
#define AIRCRAFT_SIDE_ROLL 2       // longer roll per share past the free side

/obj/structure/vehicleparts/axis/aircraft
	// Where its weight sat at its last weighing: rows ahead of its wings, and the share toward its right wing.
	var/tmp/balance_pitch = 0
	var/tmp/balance_side = 0

/// Returns how far turf T lies ahead of turf O, in tiles along this vehicle.
/obj/structure/vehicleparts/axis/proc/along_of(turf/T, turf/O)
	switch (dir)
		if (NORTH)
			return T.y - O.y
		if (SOUTH)
			return O.y - T.y
		if (EAST)
			return T.x - O.x
		if (WEST)
			return O.x - T.x
	return 0

/// Weighs where the plane's weight sits against its wings (called when its load is weighed).
/obj/structure/vehicleparts/axis/aircraft/proc/weigh_balance()
	balance_pitch = 0
	balance_side = 0
	var/turf/O = get_turf(src)
	if (!O)
		return
	var/total = 0
	var/weighted = 0
	var/wings = 0
	var/wing_sum = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T || F.axis != src)
			continue
		var/a = along_of(T, O)
		var/w = F.total_weight() + F.airframe_weight()
		total += w
		weighted += a * w
		if (istype(F, /obj/structure/vehicleparts/frame/car/aircraft/wing))
			wings++
			wing_sum += a
	if (!wings || !total)
		return
	balance_pitch = weighted / total - wing_sum / wings
	balance_side = side_balance()

/// Returns how much longer its balance makes the takeoff roll.
/obj/structure/vehicleparts/axis/aircraft/proc/balance_roll_factor()
	var/pitch = max(0, abs(balance_pitch) - AIRCRAFT_PITCH_FREE)
	var/side = max(0, abs(balance_side) - AIRCRAFT_SIDE_FREE)
	return 1 + pitch * AIRCRAFT_PITCH_ROLL + side * AIRCRAFT_SIDE_ROLL

/// Returns why its balance keeps it on the ground, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/balance_takeoff_refusal()
	if (abs(balance_pitch) <= AIRCRAFT_PITCH_LIMIT)
		return null
	if (balance_pitch > 0)
		return "The plane is too nose-heavy to lift its nose off the ground. Move heavy cargo, seats or stores back toward the wings."
	return "The plane is too tail-heavy: its tail drags and it can't take off. Move heavy cargo, seats or stores forward toward the wings."

/// Returns plain words on how its balance affects takeoff, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/balance_words()
	var/refusal = balance_takeoff_refusal()
	if (refusal)
		return refusal
	var/list/words = list()
	if (abs(balance_pitch) > AIRCRAFT_PITCH_FREE)
		words += "it is [balance_pitch > 0 ? "nose" : "tail"]-heavy"
	if (abs(balance_side) > AIRCRAFT_SIDE_FREE)
		words += "it is heavier on its [balance_side > 0 ? "right" : "left"] wing"
	if (!words.len)
		return null
	return "[capitalize(english_list(words))], so it needs a longer takeoff roll."

#undef AIRCRAFT_PITCH_FREE
#undef AIRCRAFT_PITCH_LIMIT
#undef AIRCRAFT_PITCH_ROLL
#undef AIRCRAFT_SIDE_FREE
#undef AIRCRAFT_SIDE_ROLL
