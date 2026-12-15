// Storey and renderer profile on a copy of a saved world. Test-only: run.py
// appends it to a temporary copy of civ13.dme, starts the daemon in a folder
// holding a copy of map_saves and connects one Dream Seeker client. The probe
// finds where the saved world stacks the most storey floors, stands the
// client's body there and runs stages (ground walk, storey still, storey walk,
// storey changes), profiling procs and map sending (sendmaps) in each.
var/global/datum/storey_profile_probe/storey_profile_probe = new

#define SPP_SETTLE 50
#define SPP_MEASURE 200
#define SPP_BUCKET 16

/datum/storey_profile_probe
	var/list/checks = list()
	var/list/metrics = list()
	var/list/stages = list()
	var/phase = "startup"
	var/started_tod = 0
	var/client/C
	var/mob/living/human/H
	var/turf/centre
	var/storey = 0
	var/list/visited = list()

/mob/living/human/storey_profile_actor/ssd_check()
	return FALSE

/datum/storey_profile_probe/New()
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/storey_profile_probe/proc/mark(name)
	phase = name
	world.log << "STOREYPROFILE [name]"
	fdel("phase.json")
	text2file(json_encode(list("phase" = name, "world_time" = world.time, "wall_ds" = world.timeofday - started_tod)), "phase.json")

/datum/storey_profile_probe/proc/require(condition, message)
	if(!condition)
		throw EXCEPTION(message)

/datum/storey_profile_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while(!call(src, proc_name)())
		if(world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/storey_profile_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING && !persistence_active_operation

/datum/storey_profile_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/storey_profile_probe/proc/save_loaded()
	return !persistence_active_operation && length(loft_pieces) > 0

/datum/storey_profile_probe/proc/client_connected()
	return clients.len > 0

// The SPP_BUCKET-square patch of the surface with the most storey floor pieces.
/datum/storey_profile_probe/proc/survey()
	var/list/by_bucket = list()
	var/list/by_storey = list()
	var/total = 0
	var/stairs = 0
	for(var/obj/structure/loft/L in world)
		if(QDELETED(L) || !isturf(L.loc))
			continue
		total++
		by_storey["[L.storey]"] = (by_storey["[L.storey]"] || 0) + 1
		if(L.storey <= 0)
			continue
		var/key = "[round(L.x / SPP_BUCKET)],[round(L.y / SPP_BUCKET)],[L.z]"
		by_bucket[key] = (by_bucket[key] || 0) + L.storey
	for(var/obj/structure/loft_stairs/S in world)
		stairs++
	metrics["loft_pieces"] = total
	metrics["loft_by_storey"] = by_storey
	metrics["loft_stairs"] = stairs
	var/best = null
	var/list/top = list()
	for(var/key in by_bucket)
		if(!best || by_bucket[key] > by_bucket[best])
			best = key
	for(var/i in 1 to 5)
		var/pick = null
		for(var/key in by_bucket)
			if(top[key])
				continue
			if(!pick || by_bucket[key] > by_bucket[pick])
				pick = key
		if(pick)
			top[pick] = by_bucket[pick]
	metrics["densest_patches"] = top
	return best

// The highest storey floor in the patch that has walkable neighbours on its storey.
/datum/storey_profile_probe/proc/pick_floor(key)
	var/list/parts = splittext(key, ",")
	var/bx = text2num(parts[1]) * SPP_BUCKET
	var/by = text2num(parts[2]) * SPP_BUCKET
	var/bz = text2num(parts[3])
	var/obj/structure/loft/best = null
	var/best_n = 0
	for(var/turf/T in block(locate(max(1, bx), max(1, by), bz), locate(min(world.maxx, bx + SPP_BUCKET - 1), min(world.maxy, by + SPP_BUCKET - 1), bz)))
		for(var/obj/structure/loft/L in T)
			if(L.storey <= 0 || !loft_walkable(T, null, L.storey))
				continue
			var/n = 0
			for(var/turf/N in orange(2, T))
				if(loft_walkable(N, null, L.storey))
					n++
			if(!best || L.storey > best.storey || (L.storey == best.storey && n > best_n))
				best = L
				best_n = n
	metrics["start_floor_neighbours"] = best_n
	return best

/datum/storey_profile_probe/proc/take_body(turf/where)
	mark("waiting_for_client")
	wait_for("client_connected", 18000, "No client connected within 30 minutes")
	C = clients[1]
	sleep(100)
	H = new /mob/living/human/storey_profile_actor(where)
	H.ckey = C.ckey
	sleep(50)
	C = H.client
	require(C && C.mob == H, "The client did not take the staged body")
	metrics["client"] = list("byond_version" = C.byond_version, "byond_build" = C.byond_build, "view" = "[C.view]")
	H.status_flags |= GODMODE
	H.sleeping = 0
	H.resting = FALSE
	H.update_canmove()
	spawn(0)
		while(H && !QDELETED(H))
			H.bodytemperature = H.species.body_temperature
			H.nutrition = 400
			sleep(10)

// One step on the storey, preferring tiles not walked lately.
/datum/storey_profile_probe/proc/storey_step()
	var/list/options = list()
	for(var/d in cardinal)
		var/turf/T = get_step(H, d)
		if(T && loft_walkable(T, H, storey))
			options[T] = d
	if(!options.len)
		return FALSE
	var/turf/pick = null
	for(var/turf/T in options)
		if(!visited[T] && (!pick || prob(50)))
			pick = T
	if(!pick)
		pick = pick(options)
	visited[pick] = world.time
	if(visited.len > 40)
		visited.Cut(1, 2)
	H.dir = options[pick]
	var/turf/was = H.loc
	H.Move(pick, options[pick])
	return H.loc != was

/datum/storey_profile_probe/proc/ground_step()
	var/list/options = list()
	for(var/d in cardinal)
		var/turf/T = get_step(H, d)
		if(T && !T.density && get_dist(T, centre) <= 8)
			var/ok = TRUE
			for(var/atom/movable/A in T)
				if(A.density)
					ok = FALSE
					break
			if(ok)
				options[T] = d
	if(!options.len)
		return FALSE
	var/turf/pick = pick(options)
	H.dir = options[pick]
	var/turf/was = H.loc
	H.Move(pick, options[pick])
	return H.loc != was

// Up to the next storey stacked on this tile, or back down to the one under it.
/datum/storey_profile_probe/proc/storey_change()
	var/turf/T = get_turf(H)
	var/obj/structure/loft/next = null
	for(var/obj/structure/loft/L in T)
		if(L.storey > 0 && L.storey != storey && loft_walkable(T, H, L.storey))
			if(!next || abs(L.storey - storey) < abs(next.storey - storey))
				next = L
	if(!next)
		return FALSE
	H.loft_board(next)
	storey = next.storey
	return TRUE

// A tile in the patch stacking two or more walkable storeys.
/datum/storey_profile_probe/proc/stacked_tile(turf/near)
	for(var/turf/T in range(SPP_BUCKET, near))
		var/n = 0
		for(var/obj/structure/loft/L in T)
			if(L.storey > 0 && loft_walkable(T, null, L.storey))
				n++
		if(n >= 2)
			return T
	return null

/datum/storey_profile_probe/proc/stage(name, mode)
	mark("settle_[name]")
	sleep(SPP_SETTLE)
	world.Profile(PROFILE_CLEAR)
	world.Profile(PROFILE_CLEAR, "sendmaps")
	world.Profile(PROFILE_START)
	world.Profile(PROFILE_START, "sendmaps")
	var/start = world.time
	var/start_tod = world.timeofday
	var/cpu = 0
	var/map_cpu = 0
	var/peak_cpu = 0
	var/samples = 0
	var/steps = 0
	var/changes = 0
	var/images_peak = 0
	mark("measure_[name]")
	while(world.time < start + SPP_MEASURE)
		switch(mode)
			if("ground_walk")
				if(ground_step())
					steps++
			if("storey_walk")
				if(storey_step())
					steps++
			if("storey_change")
				if(storey_change())
					changes++
			if("turn")
				H.set_dir(turn(H.dir, 90))
				steps++
		cpu += world.cpu
		map_cpu += world.map_cpu
		peak_cpu = max(peak_cpu, world.cpu)
		images_peak = max(images_peak, C ? length(C.images) : 0)
		samples++
		sleep(mode == "storey_change" ? 10 : (mode == "still" ? 5 : 3))
	text2file(world.Profile(PROFILE_REFRESH, null, "json"), "profile_[name].json")
	text2file(world.Profile(PROFILE_REFRESH, "sendmaps", "json"), "sendmaps_[name].json")
	world.Profile(PROFILE_STOP)
	world.Profile(PROFILE_STOP, "sendmaps")
	stages[name] = list("seconds" = (world.time - start) / 10, "wall_seconds" = (world.timeofday - start_tod) / 10, "steps" = steps, "storey_changes" = changes,
		"storey" = storey, "on_storey" = H.loft_floor ? H.loft_floor.storey : 0, "z" = H.z, "cpu" = round(cpu / max(1, samples), 0.1), "peak_cpu" = round(peak_cpu, 0.1), "map_cpu" = round(map_cpu / max(1, samples), 0.1),
		"client_images_peak" = images_peak, "blanks" = length(H.loft_under_blanks), "wall_blanks" = length(H.loft_wall_blanks))
	mark("done_[name]")

/datum/storey_profile_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		mark("startup")
		wait_for("scheduler_ready", 18000, "Scheduler/ticker never became ready")
		ticker.admin_started = TRUE
		if(ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for("game_playing", 18000, "Round did not reach PLAYING with the save loaded")
		mark("waiting_for_load")
		wait_for("save_loaded", 36000, "The saved world never finished loading")
		sleep(300)
		metrics["map"] = list("id" = map.ID, "maxx" = world.maxx, "maxy" = world.maxy, "maxz" = world.maxz, "byond_build" = world.byond_build, "tested_commit" = world.params["tested_commit"], "time_of_day" = time_of_day)
		mark("survey")
		var/key = survey()
		require(key, "The save has no storey floors")
		metrics["patch"] = key
		var/obj/structure/loft/L = pick_floor(key)
		require(L, "No walkable storey floor in the densest patch")
		centre = get_turf(L)
		metrics["centre"] = "[centre.x],[centre.y],[centre.z] storey [L.storey]"
		take_body(centre)
		checks += "body_ready"

		stage("ground_still", "still")
		stage("ground_walk", "ground_walk")
		// Turning in place, with the facing cone off (as on live) and on.
		H.forceMove(centre)
		stage("ground_turn", "turn")
		var/had_fov_off = config.disable_fov
		config.disable_fov = FALSE
		stage("ground_turn_fov", "turn")
		config.disable_fov = had_fov_off

		H.forceMove(centre)
		H.loft_board(L)
		storey = L.storey
		sleep(20)
		stage("storey_still", "still")
		stage("storey_walk", "storey_walk")

		var/turf/stack = stacked_tile(centre)
		if(stack)
			metrics["stacked_tile"] = "[stack.x],[stack.y],[stack.z]"
			H.loft_leave(stack, "drop")
			storey = 0
			H.forceMove(stack)
			sleep(10)
			storey_change()
			stage("storey_change", "storey_change")
		checks += "stages_measured"
	catch(var/exception/e)
		failure = "[e.name]"
		failed_phase = phase
	mark("finished")
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "metrics" = metrics, "stages" = stages, "wall_ds" = world.timeofday - started_tod)
	fdel("result.json")
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: storey profile probe: [failure]" : "PASS: storey profile probe")
	sleep(20)
	del(world)

#undef SPP_SETTLE
#undef SPP_MEASURE
#undef SPP_BUCKET
