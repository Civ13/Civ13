// ============================================================
// Rail journeys between lands (docs/interregion-trains-plan.md)
// ------------------------------------------------------------
// Trains already run from land to land over linked map edges
// (train_edge_crossing.dm). A journey is the plan a driver follows over
// them: at a station name board, pick a named station anywhere the track
// reaches, here or lands away, and the train is told which border to drive
// out over in each land on the way. Nothing travels by menu: the train is
// driven every tile, and each border is an ordinary edge crossing.
//
// Each land tells the others, with its railheads, which of them and which
// named stations stand on the same stretch of joined track (a "line",
// numbered for this land only). A route goes from line to line: out over a
// railhead of one, in on the matching railhead of the next land, as
// train_edge_far_problem() matches them, until the line holding the
// station. The journey rides with the train over every crossing (the
// driver's payload field rail_journey) and ends when the train comes up to
// that station's board.
// Nothing here sleeps except the board's menus, which recheck afterwards.
// ============================================================

// Named stations a land tells the others about.
#define RAIL_JOURNEY_STATIONS_MAX 32
// Lines (joined stretches of track) a land numbers.
#define RAIL_JOURNEY_LINES_MAX 64
// Rail tiles one line may hold before it is not traced.
#define RAIL_JOURNEY_TRACE_MAX 20000
// Borders a journey may cross.
#define RAIL_JOURNEY_LEGS_MAX 8
// How far from a board its engine may stand to be given the journey.
#define RAIL_JOURNEY_BOARD_RANGE 3

/obj/structure/trains/locomotive
	// Saved: list("to" = region, "station" = name, "legs" = list(list(region, side, beyond))).
	var/list/rail_journey = null

// ---------------------------------------------------------------- lines

// Line numbers by rail turf, until the track next changes. A turf in a
// stretch too long to trace holds -1.
var/global/list/rail_journey_lines = null
var/global/rail_journey_lines_serial = -1
var/global/rail_journey_line_count = 0

// The line the rail on T belongs to, 1 up, or 0 (no rail, or not traced).
/proc/rail_journey_line(turf/T)
	if (!istype(T) || !rail_at(T))
		return 0
	if (!islist(rail_journey_lines) || rail_journey_lines_serial != rail_network_serial)
		rail_journey_lines = list()
		rail_journey_lines_serial = rail_network_serial
		rail_journey_line_count = 0
	var/known = rail_journey_lines[T]
	if (!isnull(known))
		return max(0, known)
	if (rail_journey_line_count >= RAIL_JOURNEY_LINES_MAX)
		return 0
	var/list/pending = list(T)
	var/list/seen = list()
	seen[T] = TRUE
	var/index = 1
	var/whole = TRUE
	while (index <= pending.len)
		if (pending.len > RAIL_JOURNEY_TRACE_MAX)
			whole = FALSE
			break
		var/turf/R = pending[index++]
		for (var/d in cardinal)
			var/turf/N = get_step(R, d)
			if (N && !seen[N] && rail_at(N))
				seen[N] = TRUE
				pending += N
	var/label = -1
	if (whole)
		label = ++rail_journey_line_count
	for (var/turf/R in pending)
		rail_journey_lines[R] = label
	return max(0, label)

// The line nearest a board, an engine or anything standing by the track.
/proc/rail_journey_line_near(atom/A, range = 2)
	var/turf/here = get_turf(A)
	if (!here)
		return 0
	. = rail_journey_line(here)
	if (.)
		return
	for (var/turf/T in range(range, here))
		. = rail_journey_line(T)
		if (.)
			return

// Named station boards on the land's railway level: list(list(name, line)).
/proc/rail_journey_stations()
	. = list()
	var/z = map ? map.edge_crossing_z : 1
	for (var/obj/structure/train_lineside/station/B in train_lineside)
		if (length(.) >= RAIL_JOURNEY_STATIONS_MAX)
			break
		if (QDELETED(B) || !B.station || B.z != z)
			continue
		var/line = rail_journey_line_near(B)
		if (line)
			. += list(list(B.station, line))

// What a land tells the others: its stations, and the line of each railhead
// in train_edge_railheads() order.
/proc/rail_journey_advert()
	var/list/heads = list()
	var/list/rims = train_edge_railhead_rims()
	for (var/turf/T in rims)
		heads += rail_journey_line(T)
	return list("stations" = rail_journey_stations(), "heads" = heads)

// A peer's advert, keeping only well formed entries; heads must match its railheads.
/proc/rail_journey_clean_advert(list/A, list/railheads)
	var/list/stations = list()
	var/list/heads = list()
	if (!islist(A))
		return list("stations" = stations, "heads" = heads)
	var/list/S = A["stations"]
	if (islist(S) && S.len <= RAIL_JOURNEY_STATIONS_MAX)
		for (var/entry in S)
			var/list/E = entry
			if (islist(E) && E.len == 2 && istext(E[1]) && length(E[1]) && length(E[1]) <= 80 && rail_journey_line_ok(E[2]))
				stations += list(list(E[1], E[2]))
	var/list/H = A["heads"]
	if (islist(H) && islist(railheads) && H.len == railheads.len)
		for (var/line in H)
			heads += (rail_journey_line_ok(line) ? line : 0)
	return list("stations" = stations, "heads" = heads)

/proc/rail_journey_line_ok(line)
	return isnum(line) && line >= 0 && line <= RAIL_JOURNEY_LINES_MAX && line == round(line)

// One land's railway as a journey sees it: list(railheads, head lines, stations).
/proc/rail_journey_land(region)
	if (!shard_group || !shard_group.enabled || region == shard_group.region)
		var/list/A = rail_journey_advert()
		return list(train_edge_railheads(), A["heads"], A["stations"])
	var/list/peer = shard_group.peers ? shard_group.peers[region] : null
	if (!islist(peer) || !islist(peer["rail_journeys"]))
		return null
	var/list/A = peer["rail_journeys"]
	return list(peer["railheads"] || list(), A["heads"] || list(), A["stations"] || list())

// ---------------------------------------------------------------- planning

// Every named station reachable by rail from the line under start:
// "label" = journey. The start's own station is left out. lands and here
// stand in for the shard group's view (fixtures); lands is filled as it goes.
/proc/rail_journey_plan(turf/start, exclude_name = null, list/lands = null, here = null)
	. = list()
	var/linked = !!lands || (shard_group && shard_group.enabled)
	if (!here)
		here = shard_group && shard_group.enabled ? shard_group.region : "here"
	if (!lands)
		lands = list()
	var/first = rail_journey_line_near(start)
	if (!first)
		return
	// Breadth first over (land, line), each reached by the fewest borders.
	var/list/states = list("[here]|[first]" = list(here, first, null, null))
	var/list/queue = list("[here]|[first]")
	var/index = 1
	while (index <= queue.len && states.len < 512)
		var/key = queue[index++]
		var/list/state = states[key]
		var/region = state[1]
		if (!(region in lands))
			lands[region] = rail_journey_land(region)
		var/list/land = lands[region]
		if (!land || rail_journey_depth(states, key) >= RAIL_JOURNEY_LEGS_MAX)
			continue
		var/list/heads = land[1]
		var/list/lines = land[2]
		for (var/i in 1 to min(heads.len, lines.len))
			var/list/E = heads[i]
			if (lines[i] != state[2] || !linked)
				continue
			var/beyond = E[2]
			if (!(beyond in lands))
				lands[beyond] = rail_journey_land(beyond)
			var/list/far = lands[beyond]
			if (!far)
				continue
			var/far_line = rail_journey_meeting(region, E, far)
			if (!far_line)
				continue
			var/next = "[beyond]|[far_line]"
			if (states[next])
				continue
			states[next] = list(beyond, far_line, key, list(region, E[1], beyond))
			queue += next
	for (var/key in states)
		var/list/state = states[key]
		var/list/land = lands[state[1]]
		if (!land)
			continue
		for (var/list/S in land[3])
			if (S[2] != state[2] || (state[1] == here && S[1] == exclude_name && !state[3]))
				continue
			var/list/legs = list()
			var/walk = key
			while (walk && states[walk][3])
				legs.Insert(1, list(states[walk][4]))
				walk = states[walk][3]
			var/label = (state[1] == here) ? S[1] : "[S[1]] ([train_edge_place(state[1])])"
			if (!(label in .))
				.[label] = list("to" = state[1], "station" = S[1], "legs" = legs)

/proc/rail_journey_depth(list/states, key)
	. = 0
	while (key && states[key][3])
		.++
		key = states[key][3]

// The line in the far land that meets railhead E of region, or 0.
/proc/rail_journey_meeting(region, list/E, list/far)
	var/list/heads = far[1]
	var/list/lines = far[2]
	var/opposite = region_edge_opposite(E[1])
	for (var/i in 1 to min(heads.len, lines.len))
		var/list/F = heads[i]
		if (F[1] == opposite && F[2] == region && abs(F[3] - E[3]) <= max(F[5], E[5]) && lines[i])
			return lines[i]
	return 0

// ---------------------------------------------------------------- the record

/proc/rail_journey_ok(list/J)
	if (!islist(J) || J.len != 3 || !istext(J["to"]) || !length(J["to"]) || length(J["to"]) > 32)
		return FALSE
	if (!istext(J["station"]) || !length(J["station"]) || length(J["station"]) > 80)
		return FALSE
	var/list/legs = J["legs"]
	if (!islist(legs) || legs.len > RAIL_JOURNEY_LEGS_MAX)
		return FALSE
	for (var/entry in legs)
		var/list/L = entry
		if (!islist(L) || L.len != 3 || !istext(L[1]) || length(L[1]) > 32 || !region_edge_dir(L[2]) || !istext(L[3]) || length(L[3]) > 32)
			return FALSE
	return TRUE

// What a driver is told to do next, in this land.
/proc/rail_journey_next(list/J)
	if (!rail_journey_ok(J))
		return null
	var/here = shard_group && shard_group.enabled ? shard_group.region : J["to"]
	if (J["to"] == here)
		return "Drive on to [J["station"]]: it is on this line."
	for (var/list/L in J["legs"])
		if (L[1] == here)
			return "Drive out over the [L[2]] border into [train_edge_place(L[3])], on the way to [J["station"]] in [train_edge_place(J["to"])]."
	return "This land is off the way to [J["station"]]. Plan the journey again at a station board."

/proc/rail_journey_text(list/J)
	var/list/steps = list()
	for (var/list/L in J["legs"])
		steps += "over the [L[2]] border into [train_edge_place(L[3])]"
	return steps.len ? "[J["station"]]: [english_list(steps)], then on along the line." : "[J["station"]], on this line."

// The engine of a train whose cars are cars, carrying a journey, or null.
/proc/rail_journey_engine(list/cars)
	for (var/obj/structure/trains/locomotive/L in cars)
		if (rail_journey_ok(L.rail_journey))
			return L
	return null

// Called after a crossing builds the train (train_edge_crossing.dm): the
// journey goes back on its engine and the driver is told what comes next.
/proc/rail_journey_arrived(obj/structure/trains/head, list/J, mob/living/human/H)
	if (!head || QDELETED(head) || !rail_journey_ok(J))
		return
	for (var/obj/structure/trains/locomotive/L in train_consist_list(head))
		L.rail_journey = J.Copy()
		if (H)
			to_chat(H, SPAN_NOTICE(rail_journey_next(J)))
		return

// Called when a train comes up to a named board (train_stations.dm).
/proc/rail_journey_sighted(obj/structure/trains/locomotive/L, obj/structure/train_lineside/station/B)
	if (!L || !B || !rail_journey_ok(L.rail_journey))
		return
	var/list/J = L.rail_journey
	var/here = shard_group && shard_group.enabled ? shard_group.region : J["to"]
	if (J["to"] != here || J["station"] != B.station)
		return
	L.rail_journey = null
	for (var/mob/M in L.train_riders())
		to_chat(M, SPAN_NOTICE("<b>[B.station]</b> is the end of the journey."))

// ---------------------------------------------------------------- the board

/obj/structure/train_lineside/station/proc/journey_menu(mob/living/human/user)
	if (!istype(user) || !user.client || user.incapacitated() || !within_reach(user, src))
		return
	var/list/plans = rail_journey_plan(get_turf(src), station)
	var/obj/structure/trains/locomotive/engine = rail_journey_board_engine(src)
	var/list/options = list()
	for (var/label in plans)
		options += label
	if (engine && engine.rail_journey)
		options += "Clear the journey"
	if (!options.len)
		to_chat(user, SPAN_NOTICE("No other named station stands on track joined to this line, in this land or over its borders. Name stations by writing on their boards with a pen."))
		return
	var/choice = WWinput(user, "Where to? [engine ? "\The [engine] will be told the way." : "No engine stands here to be told the way; the route is only read out."]", "[station || "Station"]: journeys", "Cancel", options + list("Cancel"))
	if (!(choice in options) || QDELETED(src) || !user.client || user.incapacitated() || !within_reach(user, src))
		return
	engine = rail_journey_board_engine(src)
	if (choice == "Clear the journey")
		if (engine)
			engine.rail_journey = null
			to_chat(user, SPAN_NOTICE("\The [engine] has no journey now."))
		return
	var/list/J = plans[choice]
	to_chat(user, SPAN_NOTICE("To [rail_journey_text(J)]"))
	if (engine)
		engine.rail_journey = J.Copy()
		to_chat(user, SPAN_NOTICE("\The [engine] is set for [J["station"]]. [rail_journey_next(J)]"))

// The engine standing by a board, stopped, to be given a journey.
/proc/rail_journey_board_engine(obj/structure/train_lineside/station/B)
	for (var/obj/structure/trains/locomotive/L in range(RAIL_JOURNEY_BOARD_RANGE, B))
		if (!QDELETED(L) && !L.automovement && isturf(L.loc))
			return L
	return null

#undef RAIL_JOURNEY_STATIONS_MAX
#undef RAIL_JOURNEY_LINES_MAX
#undef RAIL_JOURNEY_TRACE_MAX
#undef RAIL_JOURNEY_LEGS_MAX
#undef RAIL_JOURNEY_BOARD_RANGE
