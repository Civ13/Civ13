// ============================================================
// Rip currents (docs/river-flow.md, "Rip currents")
// ------------------------------------------------------------
// When the surf runs high, the water the waves pile onto a sandy beach runs
// back out to sea in narrow channels. A swimmer caught in one is dragged
// away from the shore and tires faster, more so swimming against it. The
// way out is the real one: swim across the channel, along the shore, and
// it lets go after a few paces. Rips form off sandy beaches only, in the
// deep water close in, when the sea is choppy under an onshore wind or rough
// under any wind, and they shift along the beach over time.
// ============================================================

#define RIP_REACH 6 // tiles off the beach a rip runs
#define RIP_STRETCH 12 // one possible rip per this many tiles of shore
#define RIP_CHANCE 40 // percent of stretches with a rip at a time
#define RIP_SHIFT (20 MINUTES) // rips move along the beach this often
#define RIP_EFFORT 1 // extra tiredness a second in a rip
#define RIP_AGAINST 2 // more again for swimming straight back against it
#define RIP_PULL 50 // percent chance a second to be carried a tile out
#define RIP_CACHE_MAX 4000

var/global/list/rip_shore_cache = null // "x,y,z" => seaward direction, 0 for none

/mob/living/human/var/tmp/swim_in_rip = FALSE

/// Returns TRUE when T is solid dry land.
/proc/rip_land(turf/T)
	return T && !istype(T, /turf/floor/beach/water) && !T.density

// Which way is out to sea from T, when T lies within reach of a sandy beach:
// away from the nearest land. 0 when there is no beach close by.
/// Returns the direction toward the open sea from the beach near T, or 0 if there is none.
/proc/rip_seaward_dir(turf/T)
	if (!T)
		return 0
	LAZYINITLIST(rip_shore_cache)
	var/key = "[T.x],[T.y],[T.z]"
	var/cached = rip_shore_cache[key]
	if (!isnull(cached))
		return cached
	if (rip_shore_cache.len > RIP_CACHE_MAX)
		rip_shore_cache.Cut()
	. = 0
	for (var/d in 1 to RIP_REACH)
		var/sx = 0
		var/sy = 0
		var/sandy = FALSE
		var/found = FALSE
		for (var/turf/F in orange(d, T))
			if (max(abs(F.x - T.x), abs(F.y - T.y)) != d || !rip_land(F))
				continue
			found = TRUE
			sx += F.x - T.x
			sy += F.y - T.y
			if (istype(F, /turf/floor/beach))
				sandy = TRUE
		if (!found)
			continue
		if (sandy && (sx || sy))
			if (abs(sx) >= abs(sy))
				. = sx > 0 ? WEST : EAST
			else
				. = sy > 0 ? SOUTH : NORTH
		break
	rip_shore_cache[key] = .

// TRUE when the surf at T runs high enough to feed rips: choppy under a wind
// blowing onshore, or rough and worse under any wind.
/// Returns TRUE when the wind at T is strong enough to raise surf that drives rip currents.
/proc/rip_surf_up(turf/T, seaward)
	var/wind = weather_wind_at(T)
	if (wind >= 3)
		return TRUE
	if (wind < 2)
		return FALSE
	var/list/v = weather_wind_vector_at(T)
	if (!islist(v) || v.len < 2)
		return FALSE
	var/landward = turn(seaward, 180)
	var/lx = (landward & EAST) ? 1 : ((landward & WEST) ? -1 : 0)
	var/ly = (landward & NORTH) ? 1 : ((landward & SOUTH) ? -1 : 0)
	return v[1] * lx + v[2] * ly > 0

// The direction a rip at T runs (out to sea), or 0 when there is none.
/// Returns the direction a rip current runs at T, or 0 when there is none.
/proc/rip_current_at(turf/T)
	if (!is_open_sea(T) || T.iscovered())
		return 0
	var/seaward = rip_seaward_dir(T)
	if (!seaward || !rip_surf_up(T, seaward))
		return 0
	// Rips run straight out from the beach in narrow channels, one in some
	// stretches of shore, and wander along it over time.
	var/along = (seaward == NORTH || seaward == SOUTH) ? T.x : T.y
	var/stretch = round(along / RIP_STRETCH)
	var/window = round(world.time / RIP_SHIFT)
	var/seed = (stretch * 7919 + window * 104729 + T.z * 31 + 17) % 9973
	if (seed % 100 >= RIP_CHANCE)
		return 0
	var/centre = stretch * RIP_STRETCH + 3 + round(seed / 100) % (RIP_STRETCH - 6)
	return abs(along - centre) <= 1 ? seaward : 0

// A second afloat at T: a rip drags the swimmer out. Returns the extra
// tiredness it costs, scaled by skill as the rest of swimming is.
/// Applies the pull of a rip current to a swimming mob at T. Returns the extra effort it causes.
/mob/living/human/proc/swim_rip_step(turf/T)
	var/rip = rip_current_at(T)
	if (!rip)
		if (swim_in_rip)
			swim_in_rip = FALSE
			to_chat(src, SPAN_NOTICE("The rip current lets go of you."))
		return 0
	if (!swim_in_rip)
		swim_in_rip = TRUE
		to_chat(src, SPAN_DANGER("A rip current grips you and drags you out to sea! Swim along the shore to break free, not against it."))
	. = RIP_EFFORT
	if (dir == turn(rip, 180))
		. += RIP_AGAINST
	. = . * 100 / swimming_skill()
	if (prob(RIP_PULL) && !buckled && !pulledby)
		var/turf/out = get_step(T, rip)
		if (is_open_sea(out) && !out.iscovered())
			var/facing = dir
			step(src, rip)
			dir = facing

/// Warns user who examines this water if a rip current runs here.
/turf/floor/beach/water/proc/rip_examine(mob/user)
	if (rip_current_at(src))
		to_chat(user, SPAN_WARNING("The surf here runs back out to sea in a narrow channel of dark, choppy water: a rip current. Swim across it, along the shore, never against it."))

#undef RIP_REACH
#undef RIP_STRETCH
#undef RIP_CHANCE
#undef RIP_SHIFT
#undef RIP_EFFORT
#undef RIP_AGAINST
#undef RIP_PULL
#undef RIP_CACHE_MAX
