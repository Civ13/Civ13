// ============================================================
// List and trim (docs/hull-ledger.md)
// ------------------------------------------------------------
// The ship's draught already marks where a design's weight sits
// (craft/design_balance.dm). A commissioned hull works out the same from her
// own tiles (a tile of hull each) and what stands on them (hull_load), in the
// walk her load already makes (fit_drives, survey_load), so it costs no walk
// of its own. She floats from the middle of her own tiles.
//
// - Weight more than HULL_LIST_WARN of half her beam to one side lists her;
//   more than HULL_TRIM_WARN of half her length toward one end trims her down
//   by the bow or stern. Either way she drags: every share past the mark
//   weighs on her drives like that share of her tiles more of hull.
// - Listing, she ships water over her low rail in a strong wind, and she
//   counts as unstable in a storm (hull_storm.dm).
// - Under way with her weight HULL_LIST_CAPSIZE or more of half her beam to
//   one side, she heels over until she capsizes to that side, unless her
//   load is moved first.
// Shifting cargo, or ballast (any load, stone is cheap) on the high side or
// the light end, puts her right. Small craft are left out, as for load.
// Nothing here is saved: it is counted again.
// ============================================================

#define HULL_LIST_WARN 0.15
#define HULL_TRIM_WARN 0.25
#define HULL_LIST_DANGER 0.35
#define HULL_LIST_CAPSIZE 0.5
#define HULL_LIST_CAPSIZE_SECONDS 60
#define HULL_LIST_WIND 3
#define HULL_LIST_WATER_PER_MINUTE 10

/datum/hull_ledger
	// Where her weight sits, as last counted: across toward starboard and
	// along toward the bow, each a share of half her beam or length.
	var/tmp/list_share = 0
	var/tmp/trim_share = 0
	var/tmp/list_told = 0
	var/tmp/list_seconds = 0

/// Returns list(dx, dy): one tile toward direction d.
/proc/hull_dir_step(d)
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

/// Works out where her weight sits from what is aboard her (the walk fit_drives and survey_load make).
/datum/hull_ledger/proc/survey_balance(list/aboard)
	list_share = 0
	trim_share = 0
	if (!craft || !craft.body || !carries_load())
		return
	var/datum/design_balance/W = new
	var/datum/design_balance/F = new
	for (var/turf/T in craft.body.cells())
		W.add_at(T.x, T.y, 1)
		F.add_at(T.x, T.y, 1)
	for (var/atom/movable/M in aboard)
		var/turf/T = get_turf(M)
		if (T)
			W.add_at(T.x, T.y, M.hull_load())
	if (!F.total)
		return
	var/dx = W.cx() - F.cx()
	var/dy = W.cy() - F.cy()
	var/heading = craft.body.heading()
	var/list/bow = hull_dir_step(heading)
	var/list/starboard = hull_dir_step(turn(heading, -90))
	var/across = dx * starboard[1] + dy * starboard[2]
	var/along = dx * bow[1] + dy * bow[2]
	list_share = across / max(1, craft.body.beam_tiles() / 2)
	trim_share = along / max(1, craft.body.length_tiles() / 2)
	var/now = listing() ? (abs(list_share) >= HULL_LIST_DANGER ? 2 : 1) : 0
	if (now > list_told)
		craft.crew_message(now == 2 ? SPAN_DANGER("The [craft.name] heels far over to [list_side()]: shift her load or she may capsize under way.") : SPAN_WARNING("The [craft.name] lists to [list_side()]. Move weight to her other side, or ballast it."))
	list_told = now

/// Returns TRUE when her weight sits far enough to one side to list her.
/datum/hull_ledger/proc/listing()
	return abs(list_share) > HULL_LIST_WARN

/// Returns TRUE when her weight sits far enough toward one end to trim her.
/datum/hull_ledger/proc/trimmed()
	return abs(trim_share) > HULL_TRIM_WARN

/// Returns the side she lists to: "starboard" or "port".
/datum/hull_ledger/proc/list_side()
	return list_share > 0 ? "starboard" : "port"

/// Returns the direction she lists toward, for a roll.
/datum/hull_ledger/proc/list_dir()
	var/heading = craft && craft.body ? craft.body.heading() : NORTH
	return list_share > 0 ? turn(heading, -90) : turn(heading, 90)

/// Returns the tiles of hull her list and trim weigh on her drives.
/datum/hull_ledger/proc/balance_drag()
	if (!carries_load())
		return 0
	var/excess = max(0, abs(list_share) - HULL_LIST_WARN) + max(0, abs(trim_share) - HULL_TRIM_WARN)
	return round(tiles * excess)

/// One step of her list under way: water over the low rail in a strong wind, and a capsize when far over. Returns TRUE when she capsized.
/datum/hull_ledger/proc/step_list(seconds)
	if (!listing() || !under_way())
		list_seconds = 0
		return FALSE
	var/turf/at = craft.body.origin()
	if (at && weather_wind_at(at) >= HULL_LIST_WIND)
		add_water(HULL_LIST_WATER_PER_MINUTE * seconds / 60)
	if (abs(list_share) < HULL_LIST_CAPSIZE)
		list_seconds = 0
		return FALSE
	list_seconds += seconds
	if (list_seconds < HULL_LIST_CAPSIZE_SECONDS)
		return FALSE
	list_seconds = 0
	return list_capsize()

/// Capsizes her to the side her weight sits on.
/datum/hull_ledger/proc/list_capsize()
	var/lee = list_dir()
	// She ships the sea as she goes over, before she settles (as a storm roll does in sink()).
	var/water_now = capacity() * 0.80
	add_water(water_now - water, water_now)
	if (!sink())
		return FALSE
	craft.crew_message(SPAN_DANGER("The [craft.name] rolls over to [list_side()] under the weight on that side!"))
	apply_storm_roll(lee)
	return TRUE

/// Returns text describing her list and trim.
/datum/hull_ledger/proc/balance_text()
	if (!carries_load())
		return ""
	. = ""
	if (listing())
		. += " She lists to [list_side()]: her weight sits [design_balance_percent(abs(list_share))]% of the way out to that side[abs(list_share) >= HULL_LIST_DANGER ? ", far enough to capsize her under way" : ""]."
	if (trimmed())
		. += " She sits down by the [trim_share > 0 ? "bow" : "stern"]: her weight sits [design_balance_percent(abs(trim_share))]% of the way toward that end."
	if (.)
		. += " Move weight or ballast her to put her right."

#undef HULL_LIST_WARN
#undef HULL_TRIM_WARN
#undef HULL_LIST_DANGER
#undef HULL_LIST_CAPSIZE
#undef HULL_LIST_CAPSIZE_SECONDS
#undef HULL_LIST_WIND
#undef HULL_LIST_WATER_PER_MINUTE
