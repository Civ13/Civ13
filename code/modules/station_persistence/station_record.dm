// ============================================================
// What a persistent station keeps besides her cells
// ------------------------------------------------------------
// One record of plain lists, numbers and texts in the save's round state
// (persistence/map_record.dm), read back once her cells are in place:
//
//   shift    alert level, who left, where the shuttle is and the join points aboard
//   left     deciseconds each stopped timer had left (persistent_station.dm)
//   crew     owner key -> name, department, post, head, lobby role
//   tasks    department -> its task board
//   away     owner key -> a character who left on the shuttle (station_characters.dm)
//   cargo    budget, requests, paid orders, log
//   science  points, log
//   records  security records
//   cells    running cell timers
//   events   what happened, and the station goal
//   traffic  traffic control's log
//   power    every generator and battery, and whether it runs
//   air      every room whose air is not what a new room of its kind has
//
// A part a save lacks is left as a new station has it.
// ============================================================

#define STATION_RECORD_VERSION 1
#define STATION_RECORD_DEPARTED 50 // names kept of those who left

/obj/map_metadata/station_crew/extended/capture_map_record()
	if (!persistence)
		return null
	// Until the save is done nothing of hers arrives, leaves or runs out.
	stop_clock()
	var/list/record = list("version" = STATION_RECORD_VERSION, "left" = clock_left.Copy(), "away" = away_crew.Copy())
	record["shift"] = station_shift() ? record_shift() : null
	record["crew"] = record_crew()
	record["tasks"] = record_tasks()
	record["cargo"] = record_cargo()
	record["science"] = record_science()
	record["records"] = record_security()
	record["cells"] = record_cells()
	record["events"] = record_events()
	record["traffic"] = station_traffic().log.Copy()
	record["power"] = record_power()
	record["air"] = record_air()
	return record

/obj/map_metadata/station_crew/extended/map_record_loaded(list/record)
	if (!islist(record))
		return
	away_crew = station_record_list(record["away"])
	restore_tasks(station_record_list(record["tasks"]))
	restore_cargo(station_record_list(record["cargo"]))
	restore_science(station_record_list(record["science"]))
	restore_security(station_record_list(record["records"]))
	restore_events(station_record_list(record["events"]))
	var/datum/station_traffic/T = station_traffic()
	T.log = station_record_list(record["traffic"])
	restore_crew(station_record_list(record["crew"]))
	restore_cells(station_record_list(record["cells"]))
	restore_power(station_record_list(record["power"]))
	restore_air(station_record_list(record["air"]))
	// Nothing runs until someone plays (start_clock).
	clock_stopped = TRUE
	clock_left = station_record_list(record["left"])
	if (islist(record["shift"]))
		restore_shift(record["shift"])

/proc/station_record_list(value)
	return islist(value) ? value : list()

// ---------------------------------------------------------------- the shift and the shuttle

/obj/map_metadata/station_crew/extended/proc/record_shift()
	var/datum/station_shift/S = station_shift()
	var/datum/station_shuttle/F = station_shuttle()
	if (S.departed.len > STATION_RECORD_DEPARTED)
		S.departed.Cut(1, S.departed.len - STATION_RECORD_DEPARTED + 1)
	return list(
		"alert" = S.alert,
		"departed" = S.departed.Copy(),
		"ferry" = S.ferry,
		// Flying out with people who are leaving, and not yet out of sight.
		"leaving" = !!(S.ferry == "away" && F && F.on_arrival),
		// At the dock they are where the map has them, today's map after an update.
		"points" = (F && !F.at_dock()) ? record_join_points() : null)

/// Returns the join points that move with the shuttle: list(name, x, y, z, storey).
/obj/map_metadata/station_crew/extended/proc/record_join_points()
	. = list()
	for (var/name in latejoin_turfs)
		var/list/spots = latejoin_turfs[name]
		if (!islist(spots))
			continue
		for (var/turf/T in spots)
			. += list(list(name, T.x, T.y, T.z, latejoin_storey_at(name, T)))

/obj/map_metadata/station_crew/extended/proc/restore_shift(list/shift)
	var/datum/station_shift/S = new
	var/datum/station_shift_holder/H = station_shift_holder()
	if (H.shift)
		qdel(H.shift)
	H.shift = S
	S.extended = TRUE
	S.started_at = world.time
	S.docked_at = world.time
	S.departed = station_record_list(shift["departed"])
	if (shift["alert"] in station_alert_levels())
		S.alert = shift["alert"]
	restore_join_points(station_record_list(shift["points"]))
	shift_started = TRUE
	var/datum/station_shuttle/F = station_shuttle()
	if (shift["ferry"] == "docked" && (!F || F.at_dock()))
		S.ferry = "docked"
		escape_hatches_open(TRUE)
		if (!clock_left["ferry"])
			clock_left["ferry"] = 3 MINUTES // a whole stop, or she would never leave
		return
	S.ferry = "away"
	if (shift["leaving"] && F)
		// Those leaving still leave; her time away starts once she is out there.
		clock_left -= "ferry"
		F.fly_out(CALLBACK(S, TYPE_PROC_REF(/datum/station_shift, ferry_out_of_sight)))
	else if (!clock_left["ferry"])
		// She was on her way in, or held outside: she comes in as soon as someone plays.
		clock_left["ferry"] = 1

/obj/map_metadata/station_crew/extended/proc/restore_join_points(list/points)
	if (!points.len)
		return
	var/list/spots = list()
	var/list/storeys = latejoin_storeys()
	for (var/list/row in points)
		var/turf/T = locate(row[2], row[3], row[4])
		if (!T)
			continue
		var/name = row[1]
		if (!spots[name])
			spots[name] = list()
			storeys -= name
		spots[name] += T
		latejoin_storey_note(name, T, row[5])
	for (var/name in spots)
		latejoin_turfs[name] = spots[name]

// What a shuttle hatch looks like follows from where the shuttle is, and her
// marker works out its dock again from where it lies.
/obj/structure/simple_door/persistence_map_rebuilt_var(key)
	return (escape_dock && (key in list("state", "density", "opacity", "icon_state", "locked"))) || ..()

/obj/structure/station_shuttle_hull/persistence_map_rebuilt_var(key)
	return key == "persistent_id" || ((key in list("dock_x", "dock_y")) && x - west == dock_x && y - south == dock_y) || ..()

// ---------------------------------------------------------------- the roster

/obj/map_metadata/station_crew/extended/proc/record_crew()
	. = list()
	var/datum/crew_roster/R = crew_roster()
	var/datum/station_shift/S = station_shift()
	for (var/datum/crew_member/M in R.members)
		var/mob/living/human/H = M.mind?.current
		if (!istype(H) || QDELETED(H) || H.stat == DEAD)
			continue
		var/key = station_owner_key(H)
		if (!key)
			continue
		var/list/row = station_crew_row(H)
		// Not yet stepped off the shuttle they arrived on.
		row["new"] = !!(S && M.joined_at >= S.docked_at)
		.[key] = row
	station_mark_owners()

/obj/map_metadata/station_crew/extended/proc/restore_crew(list/crew)
	for (var/mob/living/human/H in human_mob_list)
		var/key = H.persistence_owner_ckey
		if (!key || QDELETED(H) || H.stat == DEAD)
			continue
		// A character both here and away on the shuttle is here.
		away_crew -= key
		if (!islist(crew[key]))
			continue
		var/datum/crew_member/M = station_rejoin(H, crew[key], key)
		if (M)
			M.joined_at = crew[key]["new"] ? world.time : world.time - 1

/obj/map_metadata/station_crew/extended/proc/record_tasks()
	. = list()
	var/datum/crew_roster/R = crew_roster()
	for (var/id in R.departments)
		var/datum/department/D = R.departments[id]
		if (D.tasks.len)
			.[id] = D.tasks.Copy()

/obj/map_metadata/station_crew/extended/proc/restore_tasks(list/tasks)
	var/datum/crew_roster/R = crew_roster()
	for (var/id in tasks)
		var/datum/department/D = R.departments[id]
		if (D && islist(tasks[id]))
			D.tasks = tasks[id]

// ---------------------------------------------------------------- the offices

/obj/map_metadata/station_crew/extended/proc/record_cargo()
	var/datum/station_cargo/C = station_cargo()
	var/list/requests = list()
	for (var/datum/cargo_request/R in C.requests)
		requests += list(list(R.pack.id, R.requested_by, R.reason))
	var/list/approved = list()
	for (var/datum/cargo_request/R in C.approved)
		approved += list(list(R.pack.id, R.requested_by, R.reason, R.approved_by, R.pack.cost))
	return list("budget" = num2text(C.budget, 15), "requests" = requests, "approved" = approved, "log" = C.log.Copy())

/obj/map_metadata/station_crew/extended/proc/restore_cargo(list/saved)
	if (!saved.len)
		return
	var/datum/station_cargo/C = station_cargo()
	C.budget = text2num(saved["budget"])
	C.log = station_record_list(saved["log"])
	C.requests = list()
	C.approved = list()
	var/list/packs = station_cargo_packs()
	for (var/list/row in saved["requests"] + saved["approved"])
		var/datum/cargo_pack/P = packs[row[1]]
		if (!P)
			// No longer on sale: a paid order gets its money back.
			if (row.len >= 5)
				C.budget += row[5]
			continue
		var/datum/cargo_request/R = new
		R.pack = P
		R.requested_by = row[2]
		R.reason = row[3]
		if (row.len >= 5)
			R.approved_by = row[4]
			C.approved += R
		else
			C.requests += R
	C.refresh_displays()

// The budget it shows is in the record (refresh_displays).
/obj/structure/budget_display/persistence_map_rebuilt_var(key)
	return key == "maptext" || ..()

// Lit while it runs (update_icon).
/obj/structure/civ_generator/power_converter/persistence_map_rebuilt_var(key)
	return key == "icon_state" || ..()

/obj/map_metadata/station_crew/extended/proc/record_science()
	var/datum/station_science/S = station_science()
	return list("points" = num2text(S.points, 15), "log" = S.log.Copy())

/obj/map_metadata/station_crew/extended/proc/restore_science(list/saved)
	if (!saved.len)
		return
	var/datum/station_science/S = station_science()
	S.points = text2num(saved["points"])
	S.log = station_record_list(saved["log"])

/obj/map_metadata/station_crew/extended/proc/record_security()
	. = list()
	var/datum/station_security/office = station_security()
	for (var/name in office.records)
		var/datum/security_record/R = office.records[name]
		. += list(list(R.name, R.status, R.crimes.Copy(), R.notes.Copy()))

/obj/map_metadata/station_crew/extended/proc/restore_security(list/saved)
	var/datum/station_security/office = station_security()
	for (var/list/row in saved)
		var/datum/security_record/R = office.record(row[1])
		if (!R)
			continue
		R.status = row[2]
		R.crimes = station_record_list(row[3])
		R.notes = station_record_list(row[4])

/// Returns the running cell timers: list(x, y, z, storey, prisoner, deciseconds left).
/obj/map_metadata/station_crew/extended/proc/record_cells()
	. = list()
	for (var/obj/structure/brig_timer/B in station_security().brig_timers)
		if (B.release_at && isturf(B.loc))
			. += list(list(B.x, B.y, B.z, storey_of(B), B.prisoner, B.hold_left || 1))

/obj/map_metadata/station_crew/extended/proc/restore_cells(list/saved)
	for (var/list/row in saved)
		for (var/obj/structure/brig_timer/B in locate(row[1], row[2], row[3])) // any storey
			if (storey_of(B) != row[4])
				continue
			B.prisoner = row[5]
			B.release_at = world.time + row[6]
			B.hold_left = row[6]
			B.hold_gen++
			B.icon_state = "wallconsole_airbridge"
			for (var/obj/structure/simple_door/D in B.cell_doors())
				D.brig_held = TRUE
			B.hold_doors(B.hold_gen)
			break

/obj/map_metadata/station_crew/extended/proc/record_events()
	var/datum/station_events/E = station_events()
	return list("history" = E.history.Copy(), "goal" = E.goal ? station_goal_record(E.goal) : null)

/obj/map_metadata/station_crew/extended/proc/restore_events(list/saved)
	var/datum/station_events/E = station_events()
	E.history = station_record_list(saved["history"])
	if (islist(saved["goal"]))
		E.goal = station_goal_restore(saved["goal"])

/// Returns goal G as its type and the fields that differ from its type's.
/proc/station_goal_record(datum/station_goal/G)
	var/list/fields = list()
	for (var/key in G.vars)
		if ((key in list("type", "parent_type", "vars", "tag")) || !issaved(G.vars[key]))
			continue
		var/value = G.vars[key]
		if (value == initial(G.vars[key]))
			continue
		if (isnum(value) || istext(value))
			fields[key] = value
		else if (ispath(value))
			fields[key] = list("path" = "[value]")
	return list("type" = "[G.type]", "fields" = fields)

/// Returns the goal a record describes, or null when this version has none like it.
/proc/station_goal_restore(list/saved)
	var/path = text2path("[saved["type"]]")
	if (!ispath(path, /datum/station_goal))
		return null
	var/datum/station_goal/G = new path
	var/list/fields = station_record_list(saved["fields"])
	for (var/key in fields)
		if (!(key in G.vars))
			continue
		var/value = fields[key]
		if (islist(value))
			value = text2path("[value["path"]]")
		G.vars[key] = value
	return G

// ---------------------------------------------------------------- power

// A load leaves every generator and battery it brings back switched off, and one
// on an untouched cell runs as the map made it. Neither says how the crew left it.
/// Returns how each generator and battery is switched: list(x, y, z, storey, type, state).
/obj/map_metadata/station_crew/extended/proc/record_power()
	. = list()
	for (var/obj/structure/civ_generator/G in civ_generators)
		if (isturf(G.loc))
			. += list(list(G.x, G.y, G.z, storey_of(G), "[G.type]", G.enabled))
	var/z = station_event_z()
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		for (var/obj/structure/battery/B in T) // any storey
			. += list(list(B.x, B.y, B.z, storey_of(B), "[B.type]", B.starts_live ? "discharge" : B.mode))

/obj/map_metadata/station_crew/extended/proc/restore_power(list/saved)
	for (var/list/row in saved)
		var/turf/T = locate(row[1], row[2], row[3])
		if (!T)
			continue
		for (var/obj/structure/O in T) // any storey
			if ("[O.type]" != row[5] || storey_of(O) != row[4])
				continue
			if (istype(O, /obj/structure/battery))
				var/obj/structure/battery/B = O
				B.starts_live = FALSE
				B.mode = row[6]
			else if (istype(O, /obj/structure/civ_generator))
				var/obj/structure/civ_generator/G = O
				G.enabled = row[6]
			O.update_icon()
			break

// ---------------------------------------------------------------- room air

/// Returns the rooms whose air is not what a new room has: list(x, y, z, storey, tiles, oxygen, co2, inert, temperature, held air, shuttered, watched for bad air, alarms sounding).
/obj/map_metadata/station_crew/extended/proc/record_air()
	. = list()
	compartment_flush()
	for (var/datum/compartment/R in compartment_rooms())
		if (R.gone || !R.turfs.len)
			continue
		if (!station_asleep)
			R.settle()
		if (R.air_as_found() && !R.shuttered && !R.alarmed)
			continue
		var/turf/T = R.turfs[1]
		. += list(list(T.x, T.y, T.z, R.storeys[1], R.turfs.len, R.air.oxygen, R.air.co2, R.air.inert, R.air.temperature, R.held_air, R.shuttered, R.alarm_ready, R.alarmed))

/// Finds every room again on the loaded station and gives each the air it had, for as many tiles as it has now.
/obj/map_metadata/station_crew/extended/proc/restore_air(list/rooms)
	compartment_flush()
	for (var/datum/compartment/R in compartment_rooms().Copy())
		R.dissolve()
	compartments_find_all()
	rooms_found = TRUE
	for (var/list/row in rooms)
		var/turf/T = locate(row[1], row[2], row[3])
		var/datum/compartment/R = T ? compartment_at(T, row[4]) : null
		if (!R)
			continue
		var/share = R.turfs.len / max(1, row[5])
		R.air.oxygen = row[6] * share
		R.air.co2 = row[7] * share
		R.air.inert = row[8] * share
		R.air.temperature = row[9]
		R.held_air = row[10]
		R.shuttered = row[11]
		R.alarm_ready = row[12]
		R.air.clamp_contents()
		R.settled_at = world.time
		if (row[13])
			R.raise_alarm() // air_alarms.dm

#undef STATION_RECORD_VERSION
#undef STATION_RECORD_DEPARTED
