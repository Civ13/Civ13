// Headless persistent-station probe. Test-only: run.py appends it to a temporary
// copy of civ13.dme with maps/EFT/station_extended.dmm selected and runs one
// process per case, each on a copy of the save the one before it left. The
// production saver, startup recovery and station code run unchanged; the probe
// starts the round, changes a known set of things and records what it finds.
var/global/datum/persistent_station_probe/persistent_station_probe = new

/datum/persistent_station_probe
	should_save = FALSE
	var/list/result = list("checks" = list(), "failed" = list())
	var/phase = "startup"
	// Set to make the station think someone plays: no client is ever connected.
	var/awake = FALSE

/datum/persistent_station_probe/New()
	spawn(10)
		drive()

/obj/map_metadata/station_crew/extended/player_on()
	return persistent_station_probe.awake || ..()

/mob/living/human/ssd_check()
	return persistent_station_probe ? FALSE : ..()

/datum/persistent_station_probe/proc/mark(name)
	phase = name
	fdel("phase.json")
	text2file(json_encode(list("phase" = name, "world_time" = world.time)), "phase.json")
	world.log << "PROBE [name] at [world.time]"

/datum/persistent_station_probe/proc/check(condition, message)
	result["checks"] += message
	if (!condition)
		result["failed"] += message
		world.log << "PROBE FAIL: [message]"
	return !!condition

/datum/persistent_station_probe/proc/equal(found, wanted, what)
	return check(found == wanted, found == wanted ? what : "[what]: [isnull(found) ? "null" : found], not [isnull(wanted) ? "null" : wanted]")

/datum/persistent_station_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(src, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/persistent_station_probe/proc/pregame()
	return ticker && processScheduler && processes && config && ticker.current_state >= GAME_STATE_PREGAME

/datum/persistent_station_probe/proc/playing()
	return ticker.current_state == GAME_STATE_PLAYING

/datum/persistent_station_probe/proc/loaded()
	return persistence_startup_recovery_status == "unresolved" || (persistence_startup_recovery_status != "pending" && station.shift_started)

/datum/persistent_station_probe/proc/rested()
	return station.station_asleep && station.clock_stopped

/datum/persistent_station_probe/var/obj/map_metadata/station_crew/extended/station

/datum/persistent_station_probe/proc/drive()
	var/failure = null
	try
		wait_for("pregame", 9000, "the scheduler never became ready")
		config.webhook_can_fire = FALSE
		world.visibility = 0
		station = map
		if (!istype(station) || !station.persistence)
			throw EXCEPTION("not a persistent station: [map ? map.type : "no map"]")
		call(src, "case_[world.params["real_mode"]]")()
	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line]) in [phase]"
	result["failure"] = failure
	result["passed"] = !failure && !length(result["failed"])
	fdel("result.json")
	text2file(json_encode(result), "result.json")
	sleep(5)
	del(world)

/datum/persistent_station_probe/proc/begin()
	if (ticker.current_state < GAME_STATE_PLAYING)
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
	wait_for("playing", 6000, "the round did not start")

// ---------------------------------------------------------------- saves

// Saves, reads back which cells the level's file holds and writes down what every cell is now.
/datum/persistent_station_probe/proc/save(name)
	mark("save [name]")
	var/started = world.timeofday
	if (!check(ticker.savemap(), "[name]: the save completed"))
		throw EXCEPTION("save failed: [map_storage.last_error]")
	result["[name]_seconds"] = (world.timeofday - started) / 10
	mark("read back [name]")
	var/list/written = list()
	var/bytes = 0
	for (var/file in flist("map_saves/"))
		bytes += length(file("map_saves/[file]"))
	result["[name]_bytes"] = bytes
	result["[name]_level_bytes"] = length(file("map_saves/1.sav"))
	result["[name]_round_bytes"] = length(file("map_saves/round.json"))
	var/savefile/F = map_storage.open_saved_level(1)
	var/list/header = map_storage.sparse_level_header(F)
	check(header && header["kind"] == "authored", "[name]: the level is written against the shipped map")
	var/list/cells = map_storage.sparse_level_cells(F, 1, header)
	var/list/plain = map_storage.sparse_plain_level(F, 1, header)
	var/plain_count = 0
	if (plain)
		for (var/template in plain["cells"])
			if (template)
				plain_count++
	var/vacuum = 0
	for (var/row in cells)
		for (var/x in cells[row])
			written["[x],[row]"] = TRUE
			var/turf/T = locate(x, text2num(row), 1)
			if (istype(T, /turf/floor/space) && !T.contents.len)
				vacuum++
	result["[name]_cells"] = written
	result["[name]_plain"] = plain_count
	if (plain_count > 5)
		for (var/cell in 1 to world.maxx * world.maxy)
			if (!plain["cells"][cell])
				continue
			var/turf/T = locate((cell - 1) % world.maxx + 1, round((cell - 1) / world.maxx) + 1, 1)
			result["[name]_plain_why"] = list(T.x, T.y, "[T.type]", T.contents.len, map_storage.authored_prints["1"][cell], map_storage.authored_print(T), "\ref[T.loc]", map_storage.sparse_turf_at_baseline(T), !!T.persistence_export_frame)
			break
	result["[name]_vacuum"] = vacuum
	inventory(name)
	return written

// Every cell as text the next process can compare: what is written of a cell in words, of the others a digest.
/datum/persistent_station_probe/proc/inventory(name)
	var/list/document = list()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		if (!T.contents.len && istype(T, /turf/floor/space/orbit) && T.loc.type == /area/caribbean/nomads/orbit)
			continue
		var/datum/authored_reader/probe/R = new
		R.read(map_storage, T, null)
		document["[T.x],[T.y]"] = R.words
	fdel("inventory-[name].json")
	text2file(json_encode(document), "inventory-[name].json")

// The production reader with places named by where they are, not by reference.
/datum/authored_reader/probe/value(value)
	if (isarea(value))
		return "[value:type]"
	if (isturf(value))
		return "turf [value:x],[value:y]"
	if (istype(value, /atom/movable))
		var/turf/T = get_turf(value)
		if (T)
			return "[value:type] at [T.x],[T.y] [alike_before(value, T)]"
	return ..()

/datum/authored_reader/probe/entry(datum/A)
	..()
	for (var/i in 1 to words.len)
		var/word = words[i]
		var/at = findtext(word, " in \[0x")
		if (at)
			words[i] = "[copytext(word, 1, at)] in [cell.loc.type]"

// run.py --why: what each cell said when it was recorded, and what an untouched station's first save says otherwise.
/datum/persistent_station_probe/var/list/recorded = list()
/datum/persistent_station_probe/var/list/drift = list()

/map_storage/authored_print(turf/T, list/leads = null)
	. = ..()
	if (!world.params["why"] || !T.contents.len)
		return
	var/datum/persistent_station_probe/P = persistent_station_probe
	var/datum/authored_reader/R = new
	R.read(src, T, null)
	var/key = "[T.x],[T.y]"
	if (!P.recorded[key])
		P.recorded[key] = R.words
	else if (P.phase == "save fresh" && json_encode(P.recorded[key]) != json_encode(R.words))
		P.drift[key] = list("gone" = P.recorded[key] - R.words, "came" = R.words - P.recorded[key])

// The saved fields that name a thing on another cell, with how often: each such pair is saved together.
/datum/persistent_station_probe/proc/links()
	. = list()
	for (var/obj/O in world)
		if (!O.z || !O.should_save)
			continue
		for (var/key in persistence_changed_fields(O))
			if (persistence_runtime_field(O, key) || O.persistence_map_rebuilt_var(key) || (key in list("loc", "locs", "contents", "vis_locs", "vis_contents")))
				continue
			var/value = O.vars[key]
			var/list/named = islist(value) ? value : list(value)
			for (var/i in 1 to named.len)
				var/other = named[i]
				if (istype(other, /atom/movable) && get_turf(other) && get_turf(other) != get_turf(O))
					.["[O.type].[key] -> [other:type]"]++
					break

// ---------------------------------------------------------------- people

/// Someone who joined as title for account, equipped by the job, on a join point aboard the shuttle.
/datum/persistent_station_probe/proc/join(title, account, name)
	var/list/spots = latejoin_turfs["JoinLateStation"]
	var/turf/spot = null
	var/storey = 0
	for (var/turf/T in spots)
		storey = latejoin_storey_at("JoinLateStation", T)
		if (loft_walkable(T, null, storey) && !(locate(/mob/living) in T))
			spot = T
			break
	if (!spot)
		throw EXCEPTION("no free join point")
	var/mob/living/human/H = new(spot)
	H.loft_wake_on(storey)
	H.real_name = name
	H.name = name
	H.persistence_owner_ckey = account
	H.mind = new /datum/mind(account)
	H.mind.current = H
	H.mind.key = account
	H.mind.name = name
	var/datum/job/J = job_master.GetJob(title)
	H.mind.assigned_job = J
	H.original_job = J
	H.original_job_title = J.title
	J.current_positions++
	if (!J.equip(H))
		throw EXCEPTION("[title] did not equip")
	H.real_name = name
	H.name = name
	return H

/datum/persistent_station_probe/proc/person(account)
	for (var/mob/living/human/H in human_mob_list)
		if (H.persistence_owner_ckey == account && !QDELETED(H))
			return H
	return null

/datum/persistent_station_probe/proc/things_on(mob/living/human/H)
	. = list()
	for (var/obj/item/I in H)
		if (!istype(I, /obj/item/organ))
			. += "[I.type]"

// How many tasks on Engineering's board alarm wrote.
/datum/persistent_station_probe/proc/alarm_tasks(obj/structure/air_alarm/alarm)
	. = 0
	for (var/list/task in crew_roster().department("engineering").tasks)
		if (task["alarm"] == "air:[alarm.place_name()]")
			.++

// A floor of the ring hall on the shuttle's deck.
/datum/persistent_station_probe/proc/hall()
	var/obj/structure/escape_dock/dock = world_escape_docks()[1]
	for (var/x in 60 to 107)
		var/turf/T = locate(x, 40, 1)
		if (loft_walkable(T, null, dock.storey_fitting) && !(T in dock.dock_turfs()) && !(locate(/mob/living) in T))
			return T

/datum/persistent_station_probe/proc/step_off(mob/living/human/H)
	var/obj/structure/escape_dock/dock = world_escape_docks()[1]
	H.forceMove(hall())
	H.loft_wake_on(dock.storey_fitting)

// ---------------------------------------------------------------- the known changes

/datum/persistent_station_probe/var/list/known = list()

/datum/persistent_station_probe/proc/changed(turf/T)
	known["[T.x],[T.y]"] = TRUE
	return T

/// Returns the first thing of type on storey that pick (a proc of this probe) accepts.
/datum/persistent_station_probe/proc/find_one(type, storey, pick = null)
	for (var/obj/O in world)
		if (!istype(O, type) || !isturf(O.loc) || storey_of(O) != storey)
			continue
		if (!pick || call(src, pick)(O))
			return O
	throw EXCEPTION("no [type] on storey [storey]")

/datum/persistent_station_probe/proc/stands_alone(obj/O)
	var/turf/beside = locate(O.x + 1, O.y, O.z)
	return !(locate(/obj/structure/table) in beside) && loft_walkable(beside, null, storey_of(O))

/datum/persistent_station_probe/proc/holds_nothing(obj/structure/closet/C)
	return !C.opened && !C.contents.len

/datum/persistent_station_probe/proc/change()
	mark("change")
	// A wall and a floor out in the open, on the ground and up on Deck 2.
	var/turf/hull = null
	for (var/turf/wall/W in block(locate(2, 2, 1), locate(world.maxx - 1, world.maxy - 1, 1)))
		var/turf/out = locate(W.x, W.y + 1, 1)
		if (istype(out, /turf/floor/space/orbit) && !out.contents.len)
			hull = out
			break
	// Something let go in space drifts off the map; beside the hull it stays.
	var/obj/item/weapon/wrench/lost = new(locate(8, 5, 1))
	var/obj/item/weapon/wrench/kept = new(hull)
	for (var/pass in 1 to 4)
		station.drift_litter()
	check(QDELETED(lost), "a loose thing in open space drifts off the map ([lost?.x],[lost?.y])")
	check(!QDELETED(kept) && kept.loc == hull, "a loose thing beside the hull stays")
	qdel(kept)
	var/hull_x = hull.x
	var/hull_y = hull.y
	changed(hull)
	hull.ChangeTurf(/turf/wall/sub_bulkhead/hull)
	result["built"] = "[hull_x],[hull_y]"
	var/turf/open = null
	for (var/turf/T in block(locate(2, 2, 1), locate(world.maxx - 1, world.maxy - 1, 1)))
		if (istype(T, /turf/floor/space/orbit) && !T.contents.len && loft_walkable(locate(T.x + 1, T.y, 1), null, 2))
			open = T
			break
	changed(open)
	storey_migration_piece(open, /obj/structure/loft/wall/built/stone, 2)
	result["built_up"] = "[open.x],[open.y]"
	// An inside wall taken down on Deck 1, and one piece of Deck 3's.
	var/turf/wall/down = null
	for (var/turf/wall/W in block(locate(40, 30, 1), locate(world.maxx - 1, world.maxy - 1, 1)))
		if (W.type == /turf/wall/sub_bulkhead && istype(locate(W.x, W.y + 1, 1), /turf/floor/plating) && istype(locate(W.x, W.y - 1, 1), /turf/floor/plating))
			down = W
			break
	if (!down)
		for (var/turf/wall/W in block(locate(40, 30, 1), locate(world.maxx - 1, world.maxy - 1, 1)))
			if (istype(locate(W.x, W.y + 1, 1), /turf/floor/plating) && istype(locate(W.x, W.y - 1, 1), /turf/floor/plating))
				down = W
				break
	changed(down)
	result["taken_down"] = "[down.x],[down.y]"
	down.ChangeTurf(/turf/floor/plating)
	var/obj/structure/loft/wall/built/stone/piece = find_one(/obj/structure/loft/wall/built/stone, 4)
	changed(piece.loc)
	result["taken_down_up"] = "[piece.x],[piece.y]"
	qdel(piece)
	// Furniture moved one tile over.
	var/obj/structure/bed/chair/office/dark/chair = find_one(/obj/structure/bed/chair/office/dark, 2, "stands_alone")
	changed(chair.loc)
	var/storey = storey_of(chair)
	chair.forceMove(locate(chair.x + 1, chair.y, chair.z))
	changed(chair.loc)
	result["chair"] = list(chair.x, chair.y, storey_of(chair))
	check(storey_of(chair) == storey, "a moved chair stays on its storey")
	// Something put into a locker, with something in it.
	var/obj/structure/closet/locker = find_one(/obj/structure/closet, 2, "holds_nothing")
	changed(locker.loc)
	var/obj/item/weapon/storage/toolbox/mechanical/box = new(locker)
	box.name = "the probe's toolbox"
	result["locker"] = list(locker.x, locker.y, storey_of(locker))
	// Machines: a battery, the reactor's salt and fuel.
	var/obj/structure/battery/B = null
	for (var/obj/structure/battery/other in world)
		B = other
		break
	changed(B.loc)
	B.stored_energy = round(B.stored_energy / 2) + 7
	B.starts_live = FALSE
	B.mode = "charge"
	result["battery"] = list(B.x, B.y, storey_of(B), B.stored_energy)
	// One generator switched off: its cell is as shipped, but it must stay off.
	var/obj/structure/civ_generator/steam_turbine/off = null
	var/running = 0
	for (var/obj/structure/civ_generator/steam_turbine/G in civ_generators)
		if (G.enabled)
			off = G
			running++
	off.stop_generation()
	result["turbine"] = list(off.x, off.y, storey_of(off), running)
	var/obj/structure/reactor_core/molten_salt/core = null
	for (var/obj/structure/reactor_core/molten_salt/R in world)
		core = R
	changed(core.loc)
	core.salt_in_core = TRUE
	core.salt_temp = 612
	core.update_icon()
	result["reactor"] = list(core.salt_temp, core.salt_in_core)

/datum/persistent_station_probe/proc/at(list/place, type)
	for (var/obj/O in locate(place[1], place[2], 1))
		if (istype(O, type) && storey_of(O) == place[3])
			return O
	return null

/datum/persistent_station_probe/proc/changes_are_there(list/before)
	var/list/xy = splittext(before["built"], ",")
	equal(locate(text2num(xy[1]), text2num(xy[2]), 1):type, /turf/wall/sub_bulkhead/hull, "the wall built on the ground")
	xy = splittext(before["built_up"], ",")
	check(loft_wall_on(locate(text2num(xy[1]), text2num(xy[2]), 1), 2), "the wall built on Deck 2")
	xy = splittext(before["taken_down"], ",")
	equal(locate(text2num(xy[1]), text2num(xy[2]), 1):type, /turf/floor/plating, "the wall taken down on Deck 1")
	xy = splittext(before["taken_down_up"], ",")
	check(!loft_wall_on(locate(text2num(xy[1]), text2num(xy[2]), 1), 4), "the wall taken down on Deck 3")
	check(at(before["chair"], /obj/structure/bed/chair/office/dark), "the moved chair stands where it was moved")
	var/obj/structure/closet/locker = at(before["locker"], /obj/structure/closet)
	var/obj/item/weapon/storage/toolbox/mechanical/box = locker ? locate() in locker : null
	equal(box?.name, "the probe's toolbox", "the toolbox put in a locker")
	var/list/place = before["battery"]
	var/obj/structure/battery/B = at(place, /obj/structure/battery)
	equal(B?.stored_energy, place[4], "the battery's charge")
	equal(B?.mode, "charge", "how the battery is switched")
	place = before["turbine"]
	var/obj/structure/civ_generator/off = at(place, /obj/structure/civ_generator/steam_turbine)
	equal(off?.enabled, FALSE, "a turbine that was switched off")
	var/running = 0
	for (var/obj/structure/civ_generator/steam_turbine/G in civ_generators)
		if (G.enabled && G.connected())
			running++
	equal(running, place[4] - 1, "the turbines still running")
	var/obj/structure/reactor_core/molten_salt/core = null
	for (var/obj/structure/reactor_core/molten_salt/R in world)
		core = R
	place = before["reactor"]
	check(core.salt_temp == place[1] && core.salt_in_core == place[2], "the reactor's heat and salt ([core.salt_temp], [core.salt_in_core])")

// ---------------------------------------------------------------- the offices

/datum/persistent_station_probe/proc/office_changes()
	mark("offices")
	var/mob/living/human/head = join("Head of Personnel", "probehead", "Ada Probe")
	var/mob/living/human/clerk = join("Supply crew", "probeclerk", "Ben Probe")
	var/mob/living/human/rider = join("Service crew", "proberider", "Cem Probe")
	var/datum/crew_roster/R = crew_roster()
	var/datum/crew_member/M = R.member(clerk.mind)
	check(R.assign(M, M.department.posts[1], "Ada Probe"), "a post given")
	step_off(head)
	step_off(clerk)
	R.member(rider.mind).joined_at = 1
	result["post"] = M.post
	result["clerk_department"] = M.department.id
	result["clerk_things"] = things_on(clerk)
	result["clerk_access"] = clerk_access(clerk)
	result["head_post"] = R.member(head.mind)?.post
	var/datum/department/D = M.department
	check(!!R.add_task(D, "Count the crates.", "Ada Probe"), "a task on the board")
	var/datum/station_cargo/C = station_cargo()
	check(!C.request("steel", "Ben Probe", "hull work"), "a crate asked for")
	check(!C.approve(C.requests[1], "Ada Probe"), "a crate paid for")
	check(!C.request("cable", "Ben Probe", "wiring"), "a second crate asked for")
	result["budget"] = C.budget
	station_science().credit(140, "Probe work")
	var/datum/station_security/S = station_security()
	S.set_status("Cem Probe", "Wanted", "Ada Probe")
	S.add_crime("Cem Probe", "Loitering", "Ada Probe")
	station_shift().set_alert("blue", "Ada Probe")
	var/obj/structure/brig_timer/B = S.brig_timers[1]
	B.start(5, "Cem Probe", "Ada Probe")
	result["record"] = S.records["Cem Probe"]:status
	result["cell"] = list(B.x, B.y, storey_of(B))
	changed(B.loc)
	for (var/mob/living/human/H in list(head, clerk, rider))
		changed(H.loc)
	// A door caught half way through its swing.
	for (var/obj/structure/simple_door/door in world)
		if (door.escape_dock || door.brig_cell || storey_of(door) || door.state || door.isSwitchingStates)
			continue
		door.health--
		door.isSwitchingStates = TRUE
		result["door"] = list(door.x, door.y, 0, door.health)
		changed(door.loc)
		break
	// A room let half its air out.
	var/datum/compartment/room = null
	for (var/datum/compartment/other in compartment_rooms())
		if (other.turfs.len > 20 && other.turfs.len < 60 && other.held_air && !other.breaches && length(other.room_alarms()))
			room = other
			break
	room.settle()
	room.air.oxygen /= 2
	room.alarm_check()
	var/obj/structure/air_alarm/alarm = room.room_alarms()[1]
	check(alarm.alert && alarm.light_range, "its air alarm sounds")
	check(alarm_tasks(alarm) == 1, "and posts its task")
	result["room"] = list(room.turfs[1]:x, room.turfs[1]:y, room.storeys[1], room.air.oxygen, room.turfs.len)

/datum/persistent_station_probe/proc/clerk_access(mob/living/human/H)
	for (var/obj/item/weapon/id_badge/B in world_id_badges())
		if (B.owner && B.owner == H.mind)
			return jointext(B.access, ",")
	return null

/datum/persistent_station_probe/proc/offices_are_there(list/before)
	var/datum/crew_roster/R = crew_roster()
	var/mob/living/human/clerk = person("probeclerk")
	if (!check(clerk, "the clerk is aboard"))
		return
	var/datum/crew_member/M = clerk.mind ? R.member(clerk.mind) : null
	equal(M?.post, before["post"], "the post given")
	equal(M?.department?.id, before["clerk_department"], "the clerk's department")
	equal(jointext(things_on(clerk), " "), jointext(before["clerk_things"], " "), "the clerk's belongings")
	equal(clerk_access(clerk), before["clerk_access"], "the clerk's badge and its access")
	var/mob/living/human/head = person("probehead")
	var/datum/crew_member/HM = head?.mind ? R.member(head.mind) : null
	check(HM && HM.head && HM.post == before["head_post"], "the head of personnel still heads the department")
	var/datum/job/HJ = job_master.GetJob("Head of Personnel")
	check(HJ.current_positions == 1 && head.original_job == HJ, "and holds the job's one place ([HJ.current_positions])")
	var/obj/structure/simple_door/door = at(before["door"], /obj/structure/simple_door)
	check(door && door.health == before["door"][4] && !door.isSwitchingStates && !door.state, "a door saved half way through its swing works")
	var/list/freighter = station.clock_left["freighter"]
	check(islist(freighter) && freighter[1] < freighter[2] && freighter[2] > 3 MINUTES, "the freighter is still to come into sight and then to call ([json_encode(freighter)])")
	var/list/tasks = M?.department?.tasks
	check(length(tasks) == 1 && tasks[1]["text"] == "Count the crates." && tasks[1]["by"] == "Ada Probe" && !tasks[1]["done"], "the department's task board ([json_encode(tasks)])")
	var/datum/station_cargo/C = station_cargo()
	equal(C.budget, before["budget"], "the budget")
	check(C.approved.len == 1 && C.approved[1]:pack:id == "steel" && C.requests.len == 1 && C.requests[1]:pack:id == "cable", "the paid order and the open request")
	equal(station_science().points, 140, "the research points")
	var/datum/security_record/S = station_security().records["Cem Probe"]
	check(S && S.status == before["record"] && ("Loitering" in S.crimes), "the security record")
	equal(station_shift()?.alert, "blue", "the alert level")
	var/obj/structure/brig_timer/B = at(before["cell"], /obj/structure/brig_timer)
	check(B && B.prisoner == "Cem Probe" && B.hold_left > 2 MINUTES && B.hold_left <= 5 MINUTES, "the cell timer and the time it had left ([B?.hold_left])")
	var/list/place = before["room"]
	var/datum/compartment/room = compartment_at(locate(place[1], place[2], 1), place[3])
	check(room && room.turfs.len == place[5] && abs(room.air.oxygen - place[4]) < 0.01 * place[4], "the air of a room that had lost half ([room?.air.oxygen], not [place[4]])")
	var/obj/structure/air_alarm/alarm = room.room_alarms()[1]
	check(alarm.alert && alarm.light_range, "its air alarm sounds again")
	check(alarm_tasks(alarm) == 1, "with its one task on the board")
	var/lost = room.air.oxygen
	room.air.oxygen *= 2
	room.alarm_check()
	check(!alarm.alert && !alarm.light_range && alarm.icon_state == initial(alarm.icon_state), "and goes quiet once the air is good")
	check(!alarm_tasks(alarm), "which takes its task off the board")
	room.air.oxygen = lost
	room.alarm_check()

// ---------------------------------------------------------------- the cases

/datum/persistent_station_probe/proc/before()
	return json_decode(file2text("before.json"))

// A new station, saved untouched, then saved again with the known changes.
/datum/persistent_station_probe/proc/case_write()
	mark("lobby")
	equal(station.world_save_interval(), 1 HOUR, "the station saves every hour")
	check(names_masked(), "names are masked")
	begin()
	check(length(map_storage.authored_prints), "the shipped map was recorded before the round began")
	wait_for("rested", 600, "the empty station did not stop her clocks")
	sleep(300)
	save("fresh")
	if (world.params["why"])
		result["drift"] = drift
		var/list/unsaved = list()
		for (var/obj/O in world)
			if (O.z && !O.should_save)
				unsaved["[O.type]"]++
		result["unsaved"] = unsaved
		result["links"] = links()
		return
	change()
	office_changes()
	sleep(50)
	// The shuttle is part of the way through her stop.
	wait_for("rested", 600, "the empty station did not stop her clocks")
	station.clock_left["ferry"] = 777
	save("changed")
	result["docked_left"] = station.clock_left["ferry"]
	result["known"] = known

// The save read by a new process: everything is back, and saving it again writes the same cells.
/datum/persistent_station_probe/proc/case_read()
	mark("load")
	wait_for("loaded", 9000, "the save never finished loading ([persistence_startup_recovery_status]: [map_storage.last_error])")
	result["load_error"] = map_storage.last_error
	result["load_seconds"] = world.timeofday / 10
	if (!check(isnull(persistence_startup_recovery_status), "the save loaded ([persistence_startup_recovery_status]: [map_storage.last_error])"))
		throw EXCEPTION("load failed")
	var/list/before = before()
	inventory("loaded")
	changes_are_there(before)
	offices_are_there(before)
	equal(station_shift()?.ferry, "docked", "the shuttle is at her dock")
	equal(station.clock_left["ferry"], before["docked_left"], "her time at the dock goes on where it was")
	check(person("proberider"), "the rider is aboard her")
	save("again")
	// The rider leaves on the shuttle, and she is out there when the next save is made.
	mark("ride")
	var/datum/station_events/E = station_events()
	var/list/warned = list(null, CALLBACK(src, PROC_REF(mark), "warned"), 10 HOURS)
	E.waiting += list(warned)
	awake = TRUE
	wait_for("shuttle_out", 9000, "the shuttle never left")
	check(warned[1], "a warned strike or storm is booked again once somebody is aboard")
	check(!person("proberider"), "the rider left with the shuttle")
	check(station.away_crew["proberider"], "the rider's character is put away")
	awake = FALSE
	wait_for("rested", 600, "the empty station did not stop her clocks")
	result["ferry_left"] = station.clock_left["ferry"]
	check(!warned[1] && warned[3] > 0 && warned[3] < 10 HOURS, "and waits with the time it had left when she is empty ([warned[3]])")
	save("away")

/datum/persistent_station_probe/proc/shuttle_out()
	return station_shift().ferry == "away" && station_shuttle().at_holding() && station_shift().ferry_timer

// The save with the shuttle away: she flies in again, and the rider comes back on her.
/datum/persistent_station_probe/proc/case_away()
	mark("load")
	wait_for("loaded", 9000, "the save never finished loading ([persistence_startup_recovery_status]: [map_storage.last_error])")
	if (!check(isnull(persistence_startup_recovery_status), "the save loaded ([persistence_startup_recovery_status]: [map_storage.last_error])"))
		throw EXCEPTION("load failed")
	var/list/before = before()
	inventory("loaded")
	var/datum/station_shuttle/F = station_shuttle()
	check(F && F.at_holding() && station_shift().ferry == "away", "the shuttle is out at her holding point")
	equal(station.clock_left["ferry"], before["ferry_left"], "her time away goes on where it was")
	check(escape_hatches_sealed(), "her hatches are sealed")
	var/obj/structure/escape_dock/dock = world_escape_docks()[1]
	for (var/turf/T in latejoin_turfs["JoinLateStation"])
		check((T in dock.dock_turfs()) && loft_walkable(T, null, latejoin_storey_at("JoinLateStation", T)), "newcomers join aboard her")
	var/list/row = station.away_crew["proberider"]
	if (!check(row, "the rider is still away"))
		throw EXCEPTION("no away record")
	var/mob/living/human/H = station_unpack(row)
	check(H && H.real_name == "Cem Probe" && (H.loc in dock.dock_turfs()) && storey_of(H) == dock.storey_fitting, "the rider is back aboard her")
	station.away_crew -= "proberider"
	var/datum/crew_member/M = station_rejoin(H, row, "proberider")
	check(M && M.department.id == "service", "the rider is back in the department")
	awake = TRUE
	wait_for("shuttle_home", 9000, "the shuttle never came back")
	check(F.at_dock(), "the shuttle docked again")
	check(H.loc in dock.dock_turfs(), "the rider rode in with her")
	// Somebody adrift outside goes on drifting while the next save runs.
	awake = FALSE
	wait_for("rested", 600, "the empty station did not stop her clocks")
	var/mob/living/human/drifter = new(locate(4, 4, 1))
	drifter.persistence_owner_ckey = "probedrifter"
	drift_on(drifter)
	save("drifting")
	drifting = FALSE
	check(drifter.x > 6 || drifter.y > 4, "they drifted while it ran ([drifter.x], [drifter.y])")
	check(result["drifting_cells"], "a save with somebody adrift is whole")

/datum/persistent_station_probe/var/drifting = FALSE

/datum/persistent_station_probe/proc/drift_on(mob/living/human/H)
	set waitfor = FALSE
	drifting = TRUE
	while (drifting && !QDELETED(H))
		H.forceMove(locate(H.x >= world.maxx - 3 ? 4 : H.x + 1, H.x >= world.maxx - 3 ? H.y % 8 + 1 : H.y, 1))
		sleep(1)

/datum/persistent_station_probe/proc/shuttle_home()
	return station_shift().ferry == "docked"
