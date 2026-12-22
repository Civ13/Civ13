// ============================================================
// Space traffic: what a radar and a control tower see in open space
// ------------------------------------------------------------
// The radar station (1713/radar_station.dm), its scope (radar_scope.dm) and
// the control tower console (control_tower.dm) were built for aircraft. In
// the orbit region, and on a round map whose open space surrounds a station
// (open_space_eva()), the same three show spacecraft, module pods,
// freighters and the station shuttle.
//
// Each of them asks a contact the questions below. An aircraft answers them
// in aircraft_transponder.dm and aircraft_traffic.dm, a spacecraft and a pod
// in spacecraft_transponder.dm, a freighter in space_freighter.dm.
//
// A craft in the lanes keeps her hull in a slot of a lot set aside for
// craft in flight (spacecraft.dm), so where she is comes from her token on
// the orbit chart: a chart square is orbit_chart_tiles() tiles a side.
//
// Nothing here ticks or is saved. The lists are read by a radar's sweep or an
// open page, and by nothing else.
// ============================================================

/obj/structure
	var/tmp/tower_call = null // the last call a tower made to this craft
	var/tmp/tower_answer = null // what her pilot answered it
	var/tmp/datum/weakref/tower_from // the console that called
	var/tmp/tower_from_run = 0 // that console's tower_runs when it called

/// Returns where the craft is in the land's own tiles as list(x, y), or null.
/obj/structure/proc/traffic_at()
	var/turf/T = get_turf(src)
	return T ? list(T.x, T.y) : null

/// Returns the level the craft is seen on, or 0.
/obj/structure/proc/traffic_z()
	var/turf/T = get_turf(src)
	return T ? T.z : 0

/// Returns the way the craft points or moves, or 0 when it keeps none.
/obj/structure/proc/traffic_heading()
	return 0

/// Returns TRUE when an aircraft flies at cruising height. Craft in space have no height.
/obj/structure/proc/traffic_high()
	return FALSE

/// Returns TRUE while the craft is under way or lies free, so that a radar shows it.
/obj/structure/proc/traffic_flying()
	return isturf(loc)

/// Returns the craft's switched-on transponder, or null. Built-in sets return the craft itself.
/obj/structure/proc/transponder()
	return null

/// Returns what the transponder tells a radar as list(type, height, speed), or null with none answering.
/obj/structure/proc/transponder_reply()
	return null

/// Returns the name the craft gives through its transponder, marked for a reader of party.
/obj/structure/proc/traffic_name(party = null)
	return name

/// Returns the party the craft flies for, or null.
/obj/structure/proc/traffic_side()
	return null

/// Returns where the craft is bound as text, or "".
/obj/structure/proc/traffic_plan()
	return ""

/// Returns what the craft's autopilot is doing as text, or "".
/obj/structure/proc/traffic_doing()
	return ""

/// Returns TRUE while the craft is docked at port P.
/obj/structure/proc/traffic_docked(obj/structure/docking_port/P)
	return FALSE

/// Returns everyone who hears the craft's radio set.
/obj/structure/proc/traffic_hearers()
	return list()

/// Acts on a tower call the craft's autopilot obeys. id is the call's key in the tower's list, detail the port or runway named with it.
/obj/structure/proc/traffic_obey(id, detail)
	return

// ---------------------------------------------------------------- lists

// Craft of kinds with no list of their own: whoever makes one registers it.
/// Returns the static list of other craft radars see in open space.
/proc/space_traffic_others()
	var/static/list/others = null
	if (!others)
		others = list()
	return others

/// Makes craft S show on radar in open space until space_traffic_unregister(). Without a transponder() of its own it is a bare blip.
/proc/space_traffic_register(obj/structure/S)
	var/list/others = space_traffic_others()
	others |= S

/// Takes craft S off the list radars look through.
/proc/space_traffic_unregister(obj/structure/S)
	var/list/others = space_traffic_others()
	others -= S

/// Returns every craft flying in open space on level z.
/proc/space_traffic(z)
	. = list()
	if (!open_space_eva())
		return
	for (var/obj/structure/chart_helm/orbit/O in spacecraft_helms)
		. += O
	for (var/obj/structure/orbit_pod/P in orbit_pods)
		. += P
	. += station_shuttle_hulls()
	. += space_freighters()
	. += space_traffic_others()
	. -= null
	var/list/all = .
	for (var/obj/structure/S in all.Copy())
		if (QDELETED(S) || S.traffic_z() != z || !S.traffic_flying())
			all -= S

/// Returns the craft in open space on level z whose middle lies within range tiles of x, y, mapped to their distance.
/proc/space_traffic_near(x, y, z, range)
	. = list()
	for (var/obj/structure/S in space_traffic(z))
		var/list/at = S.traffic_at()
		if (!at)
			continue
		var/dist = max(abs(at[1] - x), abs(at[2] - y))
		if (dist <= range)
			.[S] = round(dist)

/// Returns the drifting rocks and satellites within range tiles of x, y on level z.
/proc/space_debris_near(x, y, z, range)
	. = list()
	if (!open_space_eva())
		return
	for (var/obj/structure/orbit_asteroid/A in orbit_asteroids)
		if (!QDELETED(A) && A.z == z && max(abs(A.x - x), abs(A.y - y)) <= range)
			. += A
	for (var/obj/structure/orbit_satellite/S in orbit_satellites)
		if (!QDELETED(S) && S.z == z && max(abs(S.x - x), abs(S.y - y)) <= range)
			. += S

/// Returns the same rocks and satellites as a radar picture marks them: list(x, y, radius, kind), kind "rock" or "sat".
/proc/space_traffic_debris(x, y, z, range)
	. = list()
	for (var/obj/structure/S in space_debris_near(x, y, z, range))
		. += list(list(S.x, S.y, 1, istype(S, /obj/structure/orbit_satellite) ? "sat" : "rock"))

/// Returns how fast a contact's track closes on the point it is measured from, in tiles a second: more than 0 while the gap shrinks. seconds is the time between two points.
/proc/space_track_closing(list/track, seconds)
	if (!track || track.len < 4 || seconds <= 0)
		return 0
	var/now = sqrt(track[track.len - 1] ** 2 + track[track.len] ** 2)
	var/before = sqrt(track[track.len - 3] ** 2 + track[track.len - 2] ** 2)
	return round((before - now) / seconds, 0.1)

/// Returns a closing speed in words, such as "closing at 1.2 m/s".
/proc/space_closing_text(closing)
	if (closing > 0)
		return "closing at [closing] m/s"
	if (closing < 0)
		return "opening at [-closing] m/s"
	return "holding its distance"

/// Returns the scope character of tile T in open space: "0" space, "r" a deck, "h" a hull or wall.
/proc/space_terrain_char(turf/T)
	if (!T || istype(T, /turf/floor/space))
		return "0"
	return T.density ? "h" : "r"
