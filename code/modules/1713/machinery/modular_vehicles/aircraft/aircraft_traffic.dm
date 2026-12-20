// Cockpit TRAFFIC page (Val, 2026-12-19): step 4 of the air traffic control
// radar plan (radar_station.dm, control_tower.dm, aircraft_transponder.dm).
//
// A page of the cockpit display (aircraft_mfd.dm) for planes and helicopters:
// the aircraft in the air within TRAFFIC_RANGE tiles of her, north up, each
// with its name, type, heading and how far above or below her it flies.
//
// She sees them the way they are seen from the ground: her transponder asks
// and theirs answer. Without a transponder of her own the page is blank, and
// an aircraft without one does not show - unless a running radar station has
// both of them in range, when it passes her its bare blips as well.
//
// An aircraft near her height within TRAFFIC_NEAR tiles lights a warning on
// this page and the FLIGHT page; within TRAFFIC_CLOSE it turns red.
//
// The page also carries the last call a control tower made to her and keys
// for the pilot's answers, which go back to that tower's console.
//
// Nothing here ticks or is saved: the page is reckoned when a display reads it.

#define TRAFFIC_RANGE 40
#define TRAFFIC_NEAR 12 // tiles: a warning
#define TRAFFIC_NEAR_HEIGHT 3 // and within this many levels of her height
#define TRAFFIC_CLOSE 5
#define TRAFFIC_CLOSE_HEIGHT 1
#define TRAFFIC_LISTED 12 // contacts the page carries, nearest first

/obj/structure/vehicleparts/axis/aircraft
	var/tmp/tower_call = null // the last call a tower made to her
	var/tmp/tower_answer = null // what her pilot answered it
	var/tmp/datum/weakref/tower_from // the console that called
	var/tmp/tower_from_run = 0 // that console's tower_runs when it called

/////////////////////////////////////////////////////////////////////////////
// What she sees

// Each as list("name", "type", "dx", "dy" (tiles east and north of her),
// "dist", "rel" (levels above her), "heading", "spd", "bare", "level" (0, 1
// near, 2 close)), nearest first. A bare contact, passed on by a radar
// station, has only its place. The page carries the nearest TRAFFIC_LISTED;
// every = TRUE gives them all, which the warning is reckoned from.
/// Returns the aircraft her TRAFFIC page shows.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_contacts(every = FALSE)
	. = list()
	if (!transponder())
		return
	var/list/c = ils_centre()
	var/level = ils_ground_z()
	if (!c || !level)
		return
	var/up = airborne()
	var/mine = up ? altitude : 0
	for (var/obj/structure/vehicleparts/axis/aircraft/A in airborne_aircraft)
		if (A == src || QDELETED(A) || A.ils_ground_z() != level)
			continue
		var/list/at = A.ils_centre()
		if (!at)
			continue
		var/dx = round(at[1] - c[1])
		var/dy = round(at[2] - c[2])
		var/dist = max(abs(dx), abs(dy))
		if (dist > TRAFFIC_RANGE)
			continue
		var/list/reply = A.transponder_reply()
		if (!reply)
			continue
		var/rel = reply[2] - mine
		var/alert = 0
		if (up)
			if (dist <= TRAFFIC_CLOSE && abs(rel) <= TRAFFIC_CLOSE_HEIGHT)
				alert = 2
			else if (dist <= TRAFFIC_NEAR && abs(rel) <= TRAFFIC_NEAR_HEIGHT)
				alert = 1
		traffic_insert(., list("name" = sea_contact_name(A, null), "type" = reply[1], "dx" = dx, "dy" = dy, "dist" = dist, "rel" = rel, "heading" = uppertext(ils_dir_name(A.ils_heading())), "spd" = reply[3], "bare" = 0, "level" = alert))
	for (var/list/bare in traffic_radar_bare(c, level))
		traffic_insert(., bare)
	var/list/all = .
	if (!every && all.len > TRAFFIC_LISTED)
		all.Cut(TRAFFIC_LISTED + 1)

/// Puts contact entry into list L, kept nearest first.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_insert(list/L, list/entry)
	var/i = 1
	while (i <= L.len)
		var/list/X = L[i]
		if (X["dist"] > entry["dist"])
			break
		i++
	L.Insert(i, null)
	L[i] = entry

/// Returns the running radar stations that have her in range on ground level.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_radars(list/c, level)
	. = list()
	for (var/obj/structure/radar_station/S in radar_stations())
		if (QDELETED(S) || !S.on)
			continue
		var/turf/mast = get_turf(S)
		if (mast && mast.z == level && max(abs(mast.x - c[1]), abs(mast.y - c[2])) <= RADAR_RANGE)
			. += S

/// Returns a running radar station that has her in range on ground level, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_radar(list/c, level)
	var/list/covering = traffic_radars(c, level)
	return covering.len ? covering[1] : null

// The contacts without a transponder that the stations covering her saw on
// their last sweep, as that sweep placed them. An aircraft two stations see
// is passed on once. A bare blip has no height, so one within TRAFFIC_NEAR
// is near traffic whatever its height and never close traffic.
/// Returns the bare blips the radar stations in reach pass to her.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_radar_bare(list/c, level)
	. = list()
	var/list/passed = list()
	for (var/obj/structure/radar_station/S in traffic_radars(c, level))
		if (!S.scope_seen || !S.scope_tracks)
			continue
		var/turf/mast = get_turf(S)
		for (var/obj/structure/vehicleparts/axis/aircraft/A in S.scope_seen)
			var/list/seen = S.scope_seen[A]
			var/list/track = S.scope_tracks[A]
			if (A == src || QDELETED(A) || seen[3] || !track || track.len < 2 || (A in passed))
				continue
			var/dx = round(track[track.len - 1] + mast.x - c[1])
			var/dy = round(track[track.len] + mast.y - c[2])
			var/dist = max(abs(dx), abs(dy))
			if (dist > TRAFFIC_RANGE)
				continue
			passed += A
			. += list(list("name" = "Unidentified", "type" = "", "dx" = dx, "dy" = dy, "dist" = dist, "rel" = 0, "heading" = uppertext(ils_dir_name(seen[1])), "spd" = 0, "bare" = 1, "level" = (airborne() && dist <= TRAFFIC_NEAR) ? 1 : 0))

// 0 = none, 1 = an aircraft near her height within TRAFFIC_NEAR, 2 = within TRAFFIC_CLOSE.
/// Returns how grave her traffic warning is, from the given contacts or her own.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_alert(list/contacts)
	. = 0
	if (!airborne())
		return
	if (!contacts)
		contacts = traffic_contacts(TRUE)
	for (var/list/X in contacts)
		. = max(., X["level"])

/// Returns the TRAFFIC page reading.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_traffic()
	var/list/every = traffic_contacts(TRUE)
	var/list/contacts = every.len > TRAFFIC_LISTED ? every.Copy(1, TRAFFIC_LISTED + 1) : every
	// The page names the gravest contact in its warning, so the list keeps it
	// even when twelve harmless ones fly nearer.
	if (contacts.len < every.len)
		var/list/worst = null
		for (var/list/X in every)
			if (!worst || X["level"] > worst["level"])
				worst = X
		if (worst && worst["level"] && !(worst in contacts))
			contacts[contacts.len] = worst
	var/list/c = ils_centre()
	var/level = ils_ground_z()
	traffic_call_stands()
	return list(
		"xpdr" = !!transponder(),
		"airborne" = airborne(),
		"alt" = airborne() ? altitude : 0,
		"heading" = uppertext(ils_dir_name(ils_heading())),
		"range" = TRAFFIC_RANGE,
		"near" = TRAFFIC_NEAR,
		"contacts" = contacts,
		"alert" = traffic_alert(every),
		"radar" = !!(c && level && transponder() && traffic_radar(c, level)),
		"call" = tower_call,
		"answer" = tower_answer,
		"tower" = !!traffic_tower())

/////////////////////////////////////////////////////////////////////////////
// The tower

// A tower's call: everyone aboard hears it, and it stays on the TRAFFIC page.
/// Delivers a call from console tower to the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/tower_hail(obj/structure/control_tower/tower, words)
	tower_call = "[capitalize(sea_contact_name(src, null))], [words]."
	tower_answer = null
	tower_from = WEAKREF(tower)
	tower_from_run = tower.tower_runs
	for (var/mob/living/M in traffic_hearers())
		to_chat(M, SPAN_NOTICE("<b>Tower:</b> [tower_call]"))

/// Returns everyone aboard who hears the cockpit's set: the pilot and the crew.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_hearers()
	. = crew()
	if (isliving(driver))
		. |= driver

// A call stands while the console that made it has run without a break
// since. Once that console went dark it has forgotten the call and any
// answer, so her page drops them too.
/// Returns TRUE while the tower call on her page still stands, and clears one that does not.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_call_stands()
	if (!tower_call)
		return FALSE
	var/obj/structure/control_tower/T = tower_from ? tower_from.resolve() : null
	if (T && !QDELETED(T) && T.on && T.tower_runs == tower_from_run)
		return TRUE
	tower_call = null
	tower_answer = null
	tower_from = null
	return FALSE

// The console whose call stands on her page, else any running one that has
// her on its picture.
/// Returns the control tower console her answers go to, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_tower()
	if (traffic_call_stands())
		return tower_from.resolve()
	for (var/obj/structure/control_tower/other in control_towers())
		if (!QDELETED(other) && other.tower_sees(src))
			return other
	return null

/// Returns the pilot's answers as id = words.
/proc/traffic_answers()
	var/static/list/answers
	if (!answers)
		answers = list("wilco" = "wilco", "unable" = "unable", "again" = "say again", "land" = "request landing")
	return answers

/// Sends the pilot's answer id to the tower. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/aircraft/proc/traffic_answer(id, mob/user)
	var/words = traffic_answers()[id]
	if (!words)
		return "The set has no such answer."
	if (!transponder())
		return "She has no transponder to raise a tower with."
	// Only a landing request opens a talk: the other answers are to a call
	// that still stands, and go to the console that made it.
	var/stands = traffic_call_stands()
	if (id != "land" && !stands)
		return "No tower call stands to answer."
	var/obj/structure/control_tower/T = traffic_tower()
	if (!T)
		return "No tower answers."
	if (stands)
		tower_answer = words
	T.tower_hear(src, words)
	for (var/mob/living/M in traffic_hearers())
		to_chat(M, SPAN_NOTICE("[M == user ? "You call" : "[user] calls"] the tower: \"[capitalize(words)].\""))
	return null

#undef TRAFFIC_RANGE
#undef TRAFFIC_NEAR
#undef TRAFFIC_NEAR_HEIGHT
#undef TRAFFIC_CLOSE
#undef TRAFFIC_CLOSE_HEIGHT
#undef TRAFFIC_LISTED
