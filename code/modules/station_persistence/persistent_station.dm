// ============================================================
// The persistent station (docs/persistent-station.md)
// ------------------------------------------------------------
// The Extended station on a server that runs persistent worlds
// (ALLOWED_GAMEMODES PERSISTENCE): the same station, kept for good. The
// ordinary world save keeps her cells, written only where they differ from the
// shipped map (sparse_baselines, station_crew.dm), and station_record.dm keeps
// the rest: the roster, budget, orders, points, records, room air, the shuttle
// and those who are away on it (station_characters.dm).
//
// She saves every hour. Time stands still while nobody plays: the reactor,
// machines, bodies and room air stop, and the shuttle, freighter, events and
// cell timers keep the time they had left. The same timers hold still while a
// save runs, so the record and the cells tell one story.
// ============================================================

#define STATION_SAVE_INTERVAL (1 HOUR)
#define STATION_LITTER_PASS (5 MINUTES)
#define STATION_LITTER_STEPS 3 // tiles a loose thing drifts out in one pass

/obj/map_metadata/station_crew/extended
	// She advances by her research points and order console, not by books.
	book_research = FALSE
	recipe_books = FALSE
	// Nobody is playing: her machines and air stand still.
	var/tmp/station_asleep = FALSE
	// Her timers are stopped, each with the deciseconds it had left in clock_left.
	var/tmp/clock_stopped = FALSE
	var/tmp/list/clock_left = null
	var/tmp/list/paused_processes = null
	var/tmp/litter_due = 0

// The rest of what a persistent world is set to is about ages and factions.
/obj/map_metadata/station_crew/extended/persistent_world_begins()
	autoresearch = FALSE
	default_research = initial(default_research)
	gamemode = initial(gamemode)

/obj/map_metadata/station_crew/extended/world_save_interval()
	return persistence ? STATION_SAVE_INTERVAL : 0

/// Her areas, join points and world settings are saved, and characters come back to their beds, as on the other persistent maps.
/obj/map_metadata/station_crew/extended/uses_durable_metadata()
	return persistence

/obj/map_metadata/station_crew/extended/stands_still()
	return station_asleep

/// Her water comes round again through her own recyclers.
/obj/map_metadata/station_crew/extended/built_in_plumbing()
	return TRUE

/obj/map_metadata/station_crew/extended/tick()
	..()
	if (!persistence)
		return
	set_asleep(!player_on())
	if (station_asleep || persistence_admission_blocked())
		stop_clock()
		return
	start_clock()
	if (shift_started && world.time >= litter_due)
		litter_due = world.time + STATION_LITTER_PASS
		drift_litter()

/// Returns TRUE while someone is playing a living character here.
/obj/map_metadata/station_crew/extended/proc/player_on()
	for (var/client/C in clients)
		var/mob/living/L = C.mob
		if (istype(L) && L.stat != DEAD)
			return TRUE
	return FALSE

// ---------------------------------------------------------------- time

/// Stops (or starts again) her machines, bodies and air while nobody plays.
/obj/map_metadata/station_crew/extended/proc/set_asleep(asleep)
	if (!asleep)
		for (var/name in paused_processes)
			var/process/P = processScheduler.nameToProcessMap[name]
			P.paused = FALSE
		paused_processes = null
		station_asleep = FALSE
		return
	for (var/datum/compartment/R in compartment_rooms())
		if (!station_asleep)
			R.settle()
		R.settled_at = world.time // no time passes in it
	station_asleep = TRUE
	if (!paused_processes)
		paused_processes = list()
	// Each time: in the lobby some of them have yet to start.
	for (var/name in station_slept_processes() - paused_processes)
		var/process/P = processScheduler?.nameToProcessMap[name]
		if (P && !P.paused)
			P.paused = TRUE
			paused_processes += name

/// Nothing of hers runs any more once her cells are noted as shipped, until someone plays.
/obj/map_metadata/station_crew/extended/settle_shipped_map()
	..()
	set_asleep(TRUE)

/// Returns the names of the processes that stop while nobody plays.
/proc/station_slept_processes()
	return list("obj", "civilian electrical generation", "chemistry", "factory belts", "mob")

/// Stops her timers and notes the time each had left. Called again, it adds only what was started since.
/obj/map_metadata/station_crew/extended/proc/stop_clock()
	clock_stopped = TRUE
	if (!clock_left)
		clock_left = list()
	var/datum/station_shift/S = station_shift()
	if (S?.ferry_timer)
		clock_left["ferry"] = take_timer(S.ferry_timer)
		S.ferry_timer = null
	var/datum/station_events/E = station_events()
	if (E.timer_id)
		clock_left["event"] = take_timer(E.timer_id)
		E.timer_id = null
	var/datum/station_cargo/C = station_cargo()
	if (C.freighter_timer)
		clock_left["freighter"] = take_timer(C.freighter_timer)
		C.freighter_timer = null
	for (var/obj/structure/brig_timer/B in station_security().brig_timers)
		if (B.timer_id)
			B.hold_left = take_timer(B.timer_id)
			B.timer_id = null

/obj/map_metadata/station_crew/extended/proc/take_timer(id)
	. = max(1, timeleft(id) || 1)
	deltimer(id)

/// Starts her timers again with the time they had left.
/obj/map_metadata/station_crew/extended/proc/start_clock()
	if (!clock_stopped)
		return
	clock_stopped = FALSE
	var/list/left = clock_left
	clock_left = null
	var/datum/station_shift/S = station_shift()
	if (left["ferry"] && S && !S.ferry_timer && (S.ferry in list("docked", "away")))
		S.ferry_due_at = world.time + left["ferry"]
		S.ferry_timer = addtimer(CALLBACK(S, S.ferry == "docked" ? TYPE_PROC_REF(/datum/station_shift, ferry_departs) : TYPE_PROC_REF(/datum/station_shift, ferry_docks)), left["ferry"], TIMER_STOPPABLE)
	if (left["event"])
		var/datum/station_events/E = station_events()
		E.schedule(left["event"])
	if (left["freighter"])
		var/datum/station_cargo/C = station_cargo()
		if (!C.freighter_timer)
			C.freighter_due = world.time + left["freighter"]
			C.freighter_timer = addtimer(CALLBACK(C, TYPE_PROC_REF(/datum/station_cargo, freighter_arrives)), left["freighter"], TIMER_STOPPABLE)
	for (var/obj/structure/brig_timer/B in station_security().brig_timers)
		if (B.hold_left)
			B.hold_on(B.hold_left)

/obj/structure/brig_timer
	// The deciseconds its hold had left when the station's time stopped.
	var/tmp/hold_left = 0

/// Goes on holding the cell for left deciseconds.
/obj/structure/brig_timer/proc/hold_on(left)
	hold_left = 0
	release_at = world.time + left
	timer_id = addtimer(CALLBACK(src, PROC_REF(release), "Time is up."), left, TIMER_STOPPABLE)

// ---------------------------------------------------------------- loose things

/// Moves loose things in open space, out of reach of anything to hold, a few tiles out. At the edge of the map they are gone. Returns how many went.
/obj/map_metadata/station_crew/extended/proc/drift_litter()
	. = 0
	var/z = station_event_z()
	for (var/turf/floor/space/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		if (!T.contents.len)
			continue
		for (var/obj/O in T) // any storey: nothing up there either, or there would be something to hold
			if (station_litter(O) && drift_out(O))
				.++
	if (.)
		log_game("Persistent station: [.] loose things drifted off the map.")

/// Returns TRUE for something loose that nobody holds, is in or can reach.
/proc/station_litter(obj/O)
	if (QDELETED(O) || O.anchored || O.invisibility >= 101 || O.pulledby || istype(O, /obj/effect) || istype(O, /obj/map_metadata) || cargo_holds_mob(O))
		return FALSE
	var/turf/T = O.loc
	return !T.orbit_handhold(O)

/// Moves O away from the middle of the map until something is in reach again. Returns TRUE when it left the map.
/obj/map_metadata/station_crew/extended/proc/drift_out(obj/O)
	var/way = O.x > world.maxx / 2 ? 1 : -1
	for (var/i in 1 to STATION_LITTER_STEPS)
		var/turf/next = locate(O.x + way, O.y, O.z)
		if (!next || next.x == 1 || next.x == world.maxx)
			qdel(O)
			return TRUE
		O.forceMove(next)
		if (!station_litter(O))
			break
	return FALSE

#undef STATION_SAVE_INTERVAL
#undef STATION_LITTER_PASS
#undef STATION_LITTER_STEPS
