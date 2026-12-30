// Mains power and water of an Outbreak world. Both stop on a day picked from
// the seed, and nobody is told which. After that light, cold food and cooking
// need a generator (generators.dm), and water is what is left in the pipes,
// what rain and wells give, and the river.
//
// The day follows from the seed and the setting alone, so nothing is kept.

/datum/outbreak
	/// Whether the mains were on at the last look, or null before the first.
	var/power_was = null
	var/water_was = null

/// Returns the game day the mains go dead, or null when they never do.
/datum/outbreak/proc/power_day()
	var/roll = ground_hash(streamed_ground.source.seed, 1, 1, 130)
	switch (settings.mains)
		if ("off")
			return 0
		if ("early")
			return 1 + roll % 6
		if ("lasting")
			return null
	return 14 + roll % 17

/// Returns the game day the taps run dry, or null when they never do.
/datum/outbreak/proc/water_day()
	var/roll = ground_hash(streamed_ground.source.seed, 1, 2, 130)
	switch (settings.mains)
		if ("off")
			return 0
		if ("early")
			return 1 + roll % 6
		if ("lasting")
			return null
	return 1 + roll % 30

/// Returns TRUE while the power lines of the county are live.
/datum/outbreak/proc/mains_power()
	var/last = power_day()
	return isnull(last) || days() < last

/// Returns TRUE while the water works of the county still run.
/datum/outbreak/proc/mains_water()
	var/last = water_day()
	return isnull(last) || days() < last

/// Returns TRUE when something at A has electricity without a cable: from the mains, or from a generator that runs nearby.
/datum/outbreak/proc/powered_at(atom/A)
	var/turf/T = get_turf(A)
	if (!T || T.z != streamed_ground.z)
		return FALSE
	return mains_power() || !!generator_near(T, storey_of(A))

/// Returns TRUE when A gets electricity from the Outbreak world around it. FALSE on every other map.
/proc/outbreak_powered(atom/A)
	return streamed_ground ? !!outbreak()?.powered_at(A) : FALSE

/// Watches for the hour the power and the water stop.
/datum/outbreak/proc/work_utilities()
	var/power = mains_power()
	if (power_was && !power)
		blackout()
	power_was = power
	var/water = mains_water()
	if (water_was && !water)
		for (var/key in streamed_ground.squares)
			var/datum/ground_square/SQ = streamed_ground.squares[key]
			if (!SQ.ready)
				continue
			for (var/turf/T as anything in block(SQ.left(), SQ.bottom(), streamed_ground.z, SQ.left() + GROUND_SQUARE - 1, SQ.bottom() + GROUND_SQUARE - 1, streamed_ground.z))
				for (var/obj/structure/sink/S in T) // any storey
					S.outbreak_tap()
	water_was = water
	work_generators()

/// The lights of the county go out.
/datum/outbreak/proc/blackout()
	log_game("Outbreak: the mains power stopped on day [round(days())].")
	for (var/key in streamed_ground.squares)
		var/datum/ground_square/SQ = streamed_ground.squares[key]
		if (!SQ.ready)
			continue
		for (var/turf/T as anything in block(SQ.left(), SQ.bottom(), streamed_ground.z, SQ.left() + GROUND_SQUARE - 1, SQ.bottom() + GROUND_SQUARE - 1, streamed_ground.z))
			for (var/obj/structure/light_fixture/electric/L in T) // any storey
				if (L.switched_on)
					L.burn_tick()
	for (var/mob/living/human/H as anything in dead.people)
		if (H.stat != CONSCIOUS)
			continue
		H << sound('sound/machines/drone_shutdown.ogg', volume = 35)
		var/area/place = get_area(H)
		to_chat(H, SPAN_WARNING(place?.location == AREA_INSIDE ? "The hum in the walls stops. The power is out." : "Every light in the county goes out at once. The power is out."))

// ---------------------------------------------------------------- water

/// Returns what is left in the pipes behind this tap once the works have stopped: nothing for most, a few cups for the rest.
/obj/structure/sink/proc/outbreak_pipes()
	var/roll = ground_hash(streamed_ground.source.seed, streamed_ground.world_x(src), streamed_ground.world_y(src), 131)
	return roll % 100 < 30 ? 20 + roll % 90 : 0

/// Holds a household tap of an Outbreak world to what its pipes still have. Returns TRUE when no more water comes.
/obj/structure/sink/proc/outbreak_tap()
	if (!streamed_ground || !is_mains_fixture() || !outbreak() || outbreak().mains_water())
		return FALSE
	volume = min(volume, outbreak_pipes())
	refill_parked = TRUE
	return TRUE

/// Returns TRUE when fixture F has no water because the works of an Outbreak world have stopped. A sink still has its pipes.
/proc/outbreak_no_water(obj/structure/F)
	if (!streamed_ground || !F.is_mains_fixture() || !outbreak() || outbreak().mains_water())
		return FALSE
	return !istype(F, /obj/structure/sink)

/// Takes amount of water out of the pipes for a wash or a drink once the works have stopped.
/obj/structure/sink/proc/outbreak_drawn(amount)
	if (outbreak_tap())
		volume = max(0, volume - amount)

/// Says how much still comes out of the tap.
/obj/structure/sink/proc/outbreak_tap_words(mob/user)
	if (!outbreak_tap())
		return
	to_chat(user, volume > 0 ? SPAN_WARNING("It only drips. There is a little water left in the pipes.") : SPAN_WARNING("Nothing comes out of the tap any more."))

// ---------------------------------------------------------------- lights

/// A street lamp of the county. It lights itself in the dark while the mains run.
/obj/structure/light_fixture/electric/led/street_lamp/outbreak
	desc = "A steel post with a flat lamp head that lights the street around it after dark."
	switched_on = TRUE

/obj/structure/light_fixture/electric/led/street_lamp/outbreak/power_ok()
	return outbreak_dark() && outbreak()?.mains_power() && bulb_fitted && !bulb_broken

/// Returns TRUE between dusk and dawn.
/proc/outbreak_dark()
	return time_of_day in list("Evening", "Night", "Dark Night", "Early Morning")

/// Hangs the light planned over T. One in eight was left on by whoever ran. Returns it.
/datum/ground_source/outbreak/proc/hang_light(turf/T, path, salt = 132)
	var/obj/structure/light_fixture/electric/L = new path(T)
	var/datum/outbreak/O = outbreak()
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	if (L.switched_on || (O?.mains_power() && ground_hash(seed, wx, wy, salt) % 8 == 0))
		L.switch_on()
	return L

// ---------------------------------------------------------------- cold food

/// Lets what lies in fridge O go bad when it has been without power for days. Called as it is stocked.
/datum/ground_source/outbreak/proc/spoil_stock(obj/structure/closet/fridge/O)
	var/datum/outbreak/world_state = outbreak()
	var/last = world_state?.power_day()
	if (isnull(last) || world_state.days() < last + 1)
		return
	var/off = world_state.days() - last
	for (var/obj/item/weapon/reagent_containers/food/F in O)
		if (F.decay <= 0)
			continue
		if (F.rots && off < 12)
			F.rot()
		else
			qdel(F)
