// ============================================================
// Runways in the ILS (aircraft_ils.dm, aircraft_autopilot.dm)
// ------------------------------------------------------------
// Every runway strip in the land shows up in a plane's ILS receiver, with or
// without localizer stations built for it. A strip is a joined patch of
// runway covers (or a carrier's flight deck) longer than it is wide; each
// gives two approaches, one landing toward either end, named by the heading
// planes land on ("RWY 09" lands heading east). The approach works like a
// localizer standing just past the far end, with a glide path from a
// touchdown point a few tiles in from the near end: the receiver works it
// out from the strip itself, so it needs no power.
//
// What the cockpit tunes is an approach datum: a runway's own, or one that
// wraps a localizer station (aircraft_ils.dm). Both answer the same procs,
// so the instrument, approach mode and the autopilot fly either the same way.
//
// Carrier flight decks count too, traced where the ship lies now.
//
// The land also tells the others which runways it has (shard_group.dm
// describe), so a flight plan can end on a runway lands away.
//
// Cost: strips of covers are traced once each time runways are laid or
// lifted (a flood fill over the runway tiles), never per tick; a carrier's
// deck is traced when the tuning menu or a flight plan asks.
// ============================================================

// A strip shorter than this is a pad or apron, not a runway.
#define RUNWAY_MIN_LENGTH 6
// Touchdown this many tiles in from the threshold.
#define RUNWAY_TOUCHDOWN_IN 2
// The most runway approaches a land tells the others about.
#define RUNWAY_ADVERT_MAX 24
// Runway tiles one strip may hold before the trace stops.
#define RUNWAY_TRACE_MAX 4000
// A localizer this close to a runway's centreline, landing the same way, serves it.
#define RUNWAY_LOCALIZER_MATCH 2

// Every runway cover in the world, by turf; null until the first is laid.
var/global/list/aircraft_runway_tiles
// Bumped whenever a runway cover is laid or lifted.
var/global/aircraft_runway_serial = 0
// The runway approaches traced at aircraft_runway_cache_serial, or null.
var/global/list/aircraft_runway_cache
var/global/aircraft_runway_cache_serial = -1

/obj/covers/roads/modern/runway/New()
	..()
	var/turf/T = get_turf(src)
	if (T)
		LAZYINITLIST(aircraft_runway_tiles)
		aircraft_runway_tiles[T] = TRUE
		aircraft_runway_serial++

/obj/covers/roads/modern/runway/Destroy()
	var/turf/T = get_turf(src)
	if (T && aircraft_runway_tiles)
		aircraft_runway_tiles -= T
		aircraft_runway_serial++
	return ..()

// The runway number pilots know a landing heading by.
/// Returns the runway number text for landing direction d.
/proc/aircraft_runway_number(d)
	switch (d)
		if (NORTH)
			return "36"
		if (EAST)
			return "09"
		if (SOUTH)
			return "18"
		if (WEST)
			return "27"
	return "00"

/// Returns the x and y steps of direction d.
/proc/aircraft_dir_steps(d)
	switch (d)
		if (NORTH)
			return list(0, 1)
		if (SOUTH)
			return list(0, -1)
		if (EAST)
			return list(1, 0)
		if (WEST)
			return list(-1, 0)
	return list(0, 0)

// ---------------------------------------------------------------- approaches

// An approach the ILS receiver can tune. ox, oy: where the beam comes from
// (past the far end of the runway, on the centreline); beam_dir: the way it
// points, out over the approach; tx, ty: the touchdown point, or null.
/datum/ils_approach
	var/name = "approach"
	var/z = 0
	var/ox = 0
	var/oy = 0
	var/beam_dir = NORTH
	var/tx = null
	var/ty = null
	// For a runway: the strip's threshold and far end on the centreline, and its width.
	var/length = 0
	var/width = 0

/// Returns the approach name shown to pilots.
/datum/ils_approach/proc/approach_name()
	return name

/// Returns the direction aircraft land in on this approach.
/datum/ils_approach/proc/landing_dir()
	return OPPOSITE_DIR(beam_dir)

/// Returns TRUE while the approach can be flown: its station stands and transmits, or its runway is still there.
/datum/ils_approach/proc/signal_ok()
	return TRUE

/// Returns TRUE while the thing behind the approach still exists.
/datum/ils_approach/proc/exists()
	return TRUE

/// Refreshes the beam's origin and direction from what stands behind it.
/datum/ils_approach/proc/refresh()
	return

// Along-course and cross-course position of a point, in tiles: along is how
// far out on the beam; cross is how far right of the centreline it is,
// looking the way planes land.
/// Converts world coordinates px and py to beam coordinates along and across the approach.
/datum/ils_approach/proc/beam_coords(px, py)
	var/list/b = aircraft_dir_steps(beam_dir)
	var/dx = px - ox
	var/dy = py - oy
	return list(dx * b[1] + dy * b[2], dx * -b[2] + dy * b[1])

/// Returns the world x and y of a point along and across the approach.
/datum/ils_approach/proc/world_coords(along, cross)
	var/list/b = aircraft_dir_steps(beam_dir)
	return list(ox + along * b[1] - cross * b[2], oy + along * b[2] + cross * b[1])

/// Returns TRUE when the position along and across the approach is inside the beam.
/datum/ils_approach/proc/in_beam(along, cross)
	return along >= 1 && along <= ILS_APPROACH_RANGE && abs(cross) <= ILS_APPROACH_HALF_WIDTH + along / ILS_APPROACH_SPREAD

// How far out along the beam the runway's near end lies: planes join the
// course beyond it. From the touchdown point, else the runway under the
// centreline, else 0.
/// Returns the distance along the beam from its origin to the runway's threshold.
/datum/ils_approach/proc/threshold_along()
	var/list/G = glide_point()
	if (G)
		var/list/g = beam_coords(G[1], G[2])
		return max(0, g[1])
	. = 0
	var/started = FALSE
	for (var/along = 1 to ILS_APPROACH_RANGE)
		var/list/at = world_coords(along, 0)
		if (aircraft_runway_at(locate(at[1], at[2], z)))
			started = TRUE
			. = along
		else if (started || along > 5)
			return

// The glide path's touchdown point as list(x, y, turf), or null without one.
/// Returns where the glide path touches down, or null when the approach has no glide path.
/datum/ils_approach/proc/glide_point()
	if (isnull(tx))
		return null
	return list(tx, ty, locate(tx, ty, z))

/// Returns TRUE when other is the same approach as this one.
/datum/ils_approach/proc/same_as(datum/ils_approach/other)
	return istype(other) && other.type == type && other.z == z && other.ox == ox && other.oy == oy && other.beam_dir == beam_dir

// A localizer station's approach (aircraft_ils.dm), held weakly.
/datum/ils_approach/localizer
	var/datum/weakref/station_ref

/datum/ils_approach/localizer/New(obj/structure/ils/localizer/L)
	..()
	if (istype(L))
		station_ref = WEAKREF(L)
		refresh()

/// Returns the localizer station behind the approach, or null once it is gone.
/datum/ils_approach/localizer/proc/station()
	var/obj/structure/ils/localizer/L = station_ref ? station_ref.resolve() : null
	if (!L || QDELETED(L))
		return null
	return L

/datum/ils_approach/localizer/exists()
	return station() ? TRUE : FALSE

/datum/ils_approach/localizer/refresh()
	var/obj/structure/ils/localizer/L = station()
	if (!L)
		return
	name = L.approach_name()
	z = L.z
	ox = L.x
	oy = L.y
	beam_dir = L.dir

/datum/ils_approach/localizer/signal_ok()
	var/obj/structure/ils/localizer/L = station()
	return L && L.ils_powered()

/datum/ils_approach/localizer/glide_point()
	var/obj/structure/ils/localizer/L = station()
	var/obj/structure/ils/glideslope/G = L ? L.ils_glideslope() : null
	if (!G || !G.ils_powered())
		return null
	return list(G.x, G.y, get_turf(G))

/datum/ils_approach/localizer/same_as(datum/ils_approach/other)
	var/datum/ils_approach/localizer/O = other
	return istype(O) && O.station() == station()

// A runway strip's own approach.
/datum/ils_approach/runway

// The beam reaches out ILS_APPROACH_RANGE past the runway's threshold however
// long the runway is, and is as wide as a localizer's at that distance.
/datum/ils_approach/runway/in_beam(along, cross)
	var/out = along - length
	return along >= 1 && out <= ILS_APPROACH_RANGE && abs(cross) <= ILS_APPROACH_HALF_WIDTH + max(0, out) / ILS_APPROACH_SPREAD

/datum/ils_approach/runway/signal_ok()
	return exists()

/datum/ils_approach/runway/exists()
	return aircraft_runway_at(locate(tx, ty, z)) ? TRUE : FALSE

// ---------------------------------------------------------------- strips

// Every runway approach in the land: the strips of runway covers, traced
// afresh whenever covers are laid or lifted, and any carrier's flight deck,
// which moves with its ship and is traced each time it is asked for.
/// Returns the runway approaches of the land.
/proc/aircraft_runway_approaches()
	if (!islist(aircraft_runway_cache) || aircraft_runway_cache_serial != aircraft_runway_serial)
		var/list/covers = list()
		for (var/turf/T in aircraft_runway_tiles)
			covers[T] = TRUE
		aircraft_runway_cache = aircraft_runway_trace(covers)
		aircraft_runway_cache_serial = aircraft_runway_serial
	. = aircraft_runway_cache.Copy()
	for (var/datum/vessel/carrier/C in naval_vessels)
		var/list/deck = list()
		for (var/turf/floor/plating/carrier_deck/D in C.cells())
			if (D.aircraft_runway())
				deck[D] = TRUE
		. += aircraft_runway_trace(deck)
	aircraft_runway_name(.)

// The approaches of the joined strips among the given runway turfs.
/// Returns the approaches of every strip in an associative list of runway turfs.
/proc/aircraft_runway_trace(list/todo)
	. = list()
	var/list/seen = list()
	for (var/turf/start in todo)
		if (seen[start])
			continue
		var/list/strip = list(start)
		seen[start] = TRUE
		var/index = 1
		while (index <= strip.len && strip.len < RUNWAY_TRACE_MAX)
			var/turf/R = strip[index++]
			for (var/d in cardinal)
				var/turf/N = get_step(R, d)
				if (N && todo[N] && !seen[N])
					seen[N] = TRUE
					strip += N
		. += aircraft_runway_strip_approaches(strip)

// The two approaches of one strip of runway turfs, or none when it is no runway.
/// Returns the approaches landing toward either end of a runway strip.
/proc/aircraft_runway_strip_approaches(list/strip)
	. = list()
	var/turf/first = strip[1]
	var/min_x = first.x
	var/max_x = first.x
	var/min_y = first.y
	var/max_y = first.y
	for (var/turf/T in strip)
		min_x = min(min_x, T.x)
		max_x = max(max_x, T.x)
		min_y = min(min_y, T.y)
		max_y = max(max_y, T.y)
	var/span_x = max_x - min_x + 1
	var/span_y = max_y - min_y + 1
	var/long = max(span_x, span_y)
	if (long < RUNWAY_MIN_LENGTH || span_x == span_y)
		return
	var/north_south = span_y > span_x
	var/mid = north_south ? round((min_x + max_x) / 2) : round((min_y + max_y) / 2)
	for (var/land in (north_south ? list(NORTH, SOUTH) : list(EAST, WEST)))
		var/datum/ils_approach/runway/A = new
		A.z = first.z
		A.beam_dir = OPPOSITE_DIR(land)
		A.length = long
		A.width = north_south ? span_x : span_y
		// The beam comes from just past the far end; touchdown is just past the near end.
		switch (land)
			if (NORTH)
				A.ox = mid
				A.oy = max_y + 1
				A.tx = mid
				A.ty = min_y + RUNWAY_TOUCHDOWN_IN
			if (SOUTH)
				A.ox = mid
				A.oy = min_y - 1
				A.tx = mid
				A.ty = max_y - RUNWAY_TOUCHDOWN_IN
			if (EAST)
				A.ox = max_x + 1
				A.oy = mid
				A.tx = min_x + RUNWAY_TOUCHDOWN_IN
				A.ty = mid
			if (WEST)
				A.ox = min_x - 1
				A.oy = mid
				A.tx = max_x - RUNWAY_TOUCHDOWN_IN
				A.ty = mid
		// A touchdown point off the runway (an L-shaped patch) is no approach.
		if (!aircraft_runway_at(locate(A.tx, A.ty, A.z)))
			continue
		. += A

// "RWY 09", with a letter where two runways land the same way.
/// Names runway approaches by landing heading, lettering ones that share a number.
/proc/aircraft_runway_name(list/approaches)
	var/list/counts = list()
	for (var/datum/ils_approach/runway/A in approaches)
		var/number = aircraft_runway_number(A.landing_dir())
		counts[number] = (counts[number] || 0) + 1
	var/list/given = list()
	for (var/datum/ils_approach/runway/A in approaches)
		var/number = aircraft_runway_number(A.landing_dir())
		if (counts[number] < 2)
			A.name = "RWY [number]"
			continue
		given[number] = (given[number] || 0) + 1
		A.name = "RWY [number][ascii2text(64 + min(26, given[number]))]"

// TRUE when a localizer station already serves runway approach R: landing the
// same way, on its centreline, with the runway inside its beam.
/// Returns TRUE when a built localizer serves the runway approach R.
/proc/aircraft_runway_has_localizer(datum/ils_approach/runway/R)
	for (var/obj/structure/ils/localizer/L in ils_stations)
		if (QDELETED(L) || L.z != R.z || L.landing_dir() != R.landing_dir())
			continue
		var/list/c = L.beam_coords(R.tx, R.ty)
		if (c[1] >= 1 && c[1] <= ILS_APPROACH_RANGE && abs(c[2]) <= RUNWAY_LOCALIZER_MATCH)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- other lands

// What this land tells the others about its runways:
// list("size" = list(maxx, maxy), "runways" = list(list(name, landing dir, touchdown x, y))).
/// Returns this land's runway advert for its peers.
/proc/aircraft_runway_advert()
	var/list/runways = list()
	for (var/datum/ils_approach/runway/A in aircraft_runway_approaches())
		if (runways.len >= RUNWAY_ADVERT_MAX)
			break
		runways += list(list(A.name, A.landing_dir(), A.tx, A.ty))
	return list("size" = list(world.maxx, world.maxy), "runways" = runways)

// A peer's runway advert, keeping only well formed entries.
/// Returns a peer's runway advert with malformed entries dropped.
/proc/aircraft_runway_clean_advert(list/A)
	var/list/runways = list()
	var/list/size = null
	if (!islist(A))
		return list("size" = size, "runways" = runways)
	var/list/S = A["size"]
	if (islist(S) && S.len == 2 && isnum(S[1]) && isnum(S[2]) && S[1] >= 1 && S[1] <= 4000 && S[2] >= 1 && S[2] <= 4000)
		size = list(round(S[1]), round(S[2]))
	var/list/R = A["runways"]
	if (islist(R) && R.len <= RUNWAY_ADVERT_MAX)
		for (var/entry in R)
			var/list/E = entry
			if (!islist(E) || E.len != 4 || !istext(E[1]) || length(E[1]) > 12 || !(E[2] in cardinal))
				continue
			if (!isnum(E[3]) || !isnum(E[4]) || E[3] < 1 || E[4] < 1 || E[3] > 4000 || E[4] > 4000)
				continue
			runways += list(list(E[1], E[2], round(E[3]), round(E[4])))
	return list("size" = size, "runways" = runways)

#undef RUNWAY_MIN_LENGTH
#undef RUNWAY_TOUCHDOWN_IN
#undef RUNWAY_ADVERT_MAX
#undef RUNWAY_TRACE_MAX
#undef RUNWAY_LOCALIZER_MATCH
