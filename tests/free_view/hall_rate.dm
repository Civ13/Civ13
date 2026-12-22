// A measurement, not a check: the whole game on maps/WIP/rave_venue.dmm with one real client, whose view turns in the hall with
// and without a dancing crowd. README.md says how to build and run it. It writes to the world's folder:
//   phase.txt  the phase now being drawn, for whoever counts the client's frames
//   rate.txt   for each phase, what the server spent: its load, and milliseconds for one quarter passed and one look
var/global/datum/hall_rate/hall_rate = new
/datum/hall_rate
	var/client/C
	var/mob/living/human/H
	var/turf/middle
	var/list/crowd = list()

/world
	hub = "" // it answers nobody but the client under test

/mob/living/human/ssd_check()
	return FALSE

/datum/hall_rate/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	spawn(10)
		try
			drive()
		catch (var/exception/e)
			note("THROW [e] [e.file]:[e.line]")
			phase("end")

/datum/hall_rate/proc/note(line)
	text2file(line, "rate.txt")

/datum/hall_rate/proc/phase(name)
	fdel("phase.txt")
	text2file(name, "phase.txt")

/datum/hall_rate/proc/ready()
	while (!(ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME))
		sleep(5)
	if (!map)
		new /obj/map_metadata/event_city
	ticker.admin_started = TRUE
	if (ticker.current_state == GAME_STATE_PREGAME)
		ticker.pregame_timeleft = 1
	sleep(20)
	var/x = 0
	var/y = 0
	var/n = 0
	for (var/obj/covers/dance_floor/F in world)
		x += F.x
		y += F.y
		n++
	middle = locate(round(x / n), round(y / n), 1)
	for (var/obj/structure/concert/light/L in world)
		if (!L.on)
			L.switch_on()
	spawn(0)
		update_lighting("Night", null, FALSE)
	sleep(5)
	n = 0
	while ((!created_lighting_corners_and_overlays || processes.time_of_day_change.updating_lighting) && ++n < 400)
		sleep(5)
	config.guests_allowed = TRUE

/datum/hall_rate/proc/dancers(most)
	var/list/dances = dance_names() - dance_seated() - dance_lounging() - dance_couples()
	for (var/obj/covers/dance_floor/F in world)
		if (crowd.len >= most)
			break
		if (F.x == middle.x && F.y == middle.y)
			continue
		var/mob/living/human/P = new(F.loc)
		P.equip_to_slot_or_del(new /obj/item/clothing/under/modern2(P), slot_w_uniform)
		P.status_flags |= GODMODE
		crowd += P
		if (!(crowd.len % 10))
			sleep(world.tick_lag)
	for (var/mob/living/human/P in crowd)
		P.start_dance(pick(dances))

/// Stands or turns for 8 seconds, then measures one quarter and one look by themselves.
/datum/hall_rate/proc/take(name, turns)
	var/datum/free_view/V = C.free_view_get()
	phase(name)
	var/load = 0
	var/most = 0
	if (turns)
		V.turn_by(360, 4.5)
	for (var/k = 1 to 16)
		sleep(5)
		load += world.cpu
		most = max(most, world.cpu)
	phase("between")
	sleep(20)
	V = C.free_view_get() // one that has come back to north, flat, is gone
	var/u = world.tick_usage
	V.cross((V.quarter + 90) % 360)
	V.draw()
	var/quarter = (world.tick_usage - u) * world.tick_lag
	C.camera_align_apply()
	sleep(10)
	u = world.tick_usage
	V.look_over()
	var/look = (world.tick_usage - u) * world.tick_lag
	note("[name]: load [round(load / 16)]% (most [round(most)]%), a quarter [round(quarter)] ms, a look [round(look)] ms, [C.images.len] pictures, [length(C.creature_depth_shown)] people")
	V.turn_to(0)
	sleep(30)

/datum/hall_rate/proc/drive()
	ready()
	phase("lit")
	while (!clients.len)
		sleep(5)
	C = clients[1]
	sleep(60)
	H = new(middle)
	H.equip_to_slot_or_del(new /obj/item/clothing/under/modern1(H), slot_w_uniform)
	H.status_flags |= GODMODE
	H.ckey = C.ckey
	sleep(40)
	C = H.client
	note("client fps [C.fps], world tick [world.tick_lag], view [C.view]")
	for (var/people in list(0, 120))
		if (people)
			dancers(people)
			sleep(30)
		C.tilt_view(FALSE)
		sleep(20)
		take("flat still, [people] people", FALSE)
		take("flat turning, [people] people", TRUE)
		C.tilt_view(TRUE)
		sleep(30)
		take("tilted still, [people] people", FALSE)
		take("tilted turning, [people] people", TRUE)
		take("tilted turning again, [people] people", TRUE)
	phase("end")
