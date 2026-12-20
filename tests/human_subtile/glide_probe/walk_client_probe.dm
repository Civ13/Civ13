// Real-client check of free-movement walking smoothness. Windows only.
// Test-only: walk_client_check.py appends it to a temporary copy of civ13.dme,
// starts the daemon and connects one Dream Seeker client. The probe stands the
// client's body on a flat checkerboard of floor tiles at midday, paints the
// body plain magenta so the runner can find it, and holds each arrow key for
// five seconds at walk and at run while the runner records the client window.
var/global/datum/walk_client_probe/walk_client_probe = new

/datum/walk_client_probe
	var/list/checks = list()
	var/list/metrics = list()
	var/list/clips = list()
	var/phase = "startup"
	var/started_tod = 0
	var/client/C
	var/mob/living/human/H
	var/turf/centre

/datum/walk_client_probe/New()
	if(!all_species || !all_species.len)
		makeDatumRefLists()
	if(!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/walk_client_probe/proc/mark(name)
	phase = name
	world.log << "WALKCLIENT [name]"
	fdel("phase.json")
	text2file(json_encode(list("phase" = name, "world_time" = world.time, "wall_ds" = world.timeofday - started_tod)), "phase.json")

/datum/walk_client_probe/proc/require(condition, message)
	if(!condition)
		throw EXCEPTION(message)

/datum/walk_client_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while(!call(src, proc_name)())
		if(world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/walk_client_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/walk_client_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/walk_client_probe/proc/lighting_settled()
	return created_lighting_corners_and_overlays && !processes.time_of_day_change.updating_lighting

/datum/walk_client_probe/proc/client_connected()
	return clients.len > 0

/datum/walk_client_probe/proc/wait_file(path, deadline_ds, message)
	var/until = world.time + deadline_ds
	while(!fexists(path))
		require(world.time < until, message)
		sleep(1)

/datum/walk_client_probe/proc/set_daylight(name)
	spawn(0)
		update_lighting(name, null, FALSE)
	sleep(10)
	wait_for("lighting_settled", 6000, "Lighting never settled on [name]")
	sleep(20)

/datum/walk_client_probe/proc/open_tile(turf/T)
	if(!T || T.density || T.opacity || !istype(T, /turf/floor) || istype(T, /turf/floor/beach/water) || los_turf_roofed(T))
		return FALSE
	var/area/home = T.loc
	return home && home.dynamic_lighting

// Open outdoor ground far from the map edge, on a level without hill heights
// when there is one.
/datum/walk_client_probe/proc/find_centre()
	var/datum/terrain_heights/heights = map && map.terrain_height_file ? map.terrain_heights() : null
	var/list/flat = list()
	for(var/zt in 1 to world.maxz)
		if(!heights || !heights.rows_by_z["[zt]"])
			flat += zt
	metrics["flat_levels"] = flat
	for(var/attempt in 1 to 6000)
		if(attempt % 50 == 0)
			sleep(world.tick_lag)
		var/turf/T = locate(rand(60, world.maxx - 60), rand(60, world.maxy - 60), flat.len ? pick(flat) : rand(1, world.maxz))
		if(open_tile(T))
			return T
	return null

// A flat checkerboard of two floor types, cleared of everything but mobs.
/datum/walk_client_probe/proc/stage_ground(radius)
	var/work = 0
	for(var/dx = -radius to radius)
		for(var/dy = -radius to radius)
			var/turf/T = locate(centre.x + dx, centre.y + dy, centre.z)
			if(!T)
				continue
			if(++work % 200 == 0)
				sleep(world.tick_lag)
			for(var/atom/movable/A in T)
				if(!ismob(A) && !istype(A, /atom/movable/lighting_overlay))
					qdel(A)
			for(var/mob/living/simple_animal/S in T)
				qdel(S)
			var/want = ((T.x + T.y) % 2) ? /turf/floor/grass : /turf/floor/plating
			if(T.type != want)
				T.ChangeTurf(want)
	centre = locate(centre.x, centre.y, centre.z)

/datum/walk_client_probe/proc/take_body()
	mark("waiting_for_client")
	wait_for("client_connected", 18000, "No client connected within 30 minutes")
	C = clients[1]
	sleep(100)
	H = new /mob/living/human(centre)
	H.ckey = C.ckey
	sleep(50)
	C = H.client
	require(C && C.mob == H, "The client did not take the staged body")
	H.sleeping = 0
	H.resting = FALSE
	H.update_canmove()
	// Plain magenta, so the runner can find the body on screen.
	H.color = list(0,0,0, 0,0,0, 0,0,0, 1,0,1)
	metrics["client"] = list("byond_version" = C.byond_version, "byond_build" = C.byond_build, "view" = "[C.view]", "fps" = C.fps, "world_fps" = world.fps, "smooth_draw" = HUMAN_SUBTILE_SMOOTH_DRAW)
	spawn(0)
		while(H && !QDELETED(H))
			H.bodytemperature = H.species.body_temperature
			H.nutrition = 400
			H.water = 400
			if(H.stats && H.stats["stamina"])
				H.stats["stamina"][1] = H.stats["stamina"][2]
			sleep(5)

/datum/walk_client_probe/proc/hold(dir, on)
	switch(dir)
		if(NORTH)
			on ? C.startmovingup() : C.stopmovingup()
		if(SOUTH)
			on ? C.startmovingdown() : C.stopmovingdown()
		if(EAST)
			on ? C.startmovingright() : C.stopmovingright()
		if(WEST)
			on ? C.startmovingleft() : C.stopmovingleft()

// Asks the runner to record, holds the key for five seconds, then stops it.
/datum/walk_client_probe/proc/clip(speed, dir, prefix = "")
	var/name = "[prefix][speed]_[dir2text(dir)]"
	mark("clip_[name]")
	H.set_speed(speed)
	sleep(10)
	fdel("rec-request.txt")
	text2file(name, "rec-request.txt")
	wait_file("rec-ack-[name].txt", 600, "The runner never started recording [name]")
	sleep(5)
	var/list/start = list("x" = H.x, "y" = H.y, "sx" = H.step_x, "sy" = H.step_y, "time" = world.time)
	world.log << "WALKCLIENT hold [name] eye=[C.eye == H] shake=[H.shakecamera] perspective=[C.perspective] cpw=[C.pixel_w] cpz=[C.pixel_z] cpx=[C.pixel_x] cpy=[C.pixel_y]"
	hold(dir, TRUE)
	sleep(50)
	hold(dir, FALSE)
	var/list/stop = list("x" = H.x, "y" = H.y, "sx" = H.step_x, "sy" = H.step_y, "time" = world.time)
	sleep(8)
	fdel("rec-stop.txt")
	text2file(name, "rec-stop.txt")
	wait_file("rec-done-[name].txt", 1200, "The runner never finished recording [name]")
	fdel("rec-stop.txt")
	var/moved = (stop["x"] - start["x"]) * 32 + stop["sx"] - start["sx"] + (stop["y"] - start["y"]) * 32 + stop["sy"] - start["sy"]
	clips += list(list("name" = name, "start" = start, "stop" = stop, "moved_px" = moved, "intent" = H.m_intent))
	// Back to the centre for the next clip.
	H.forceMove(centre)
	sleep(10)

// Standing still: a static camera offset, then an animated one, then the body's
// own pixel_w animated, each recorded so the runner sees which ones draw.
/datum/walk_client_probe/proc/camtest()
	var/name = "camtest_east"
	mark("clip_[name]")
	fdel("rec-request.txt")
	text2file(name, "rec-request.txt")
	wait_file("rec-ack-[name].txt", 600, "The runner never started recording [name]")
	sleep(5)
	world.log << "WALKCLIENT camtest static at [world.time]"
	C.pixel_w = 48
	sleep(10)
	C.pixel_w = 0
	sleep(10)
	world.log << "WALKCLIENT camtest animate at [world.time]"
	C.pixel_w = 48
	animate(C, pixel_w = 0, time = 20, flags = ANIMATION_PARALLEL)
	sleep(30)
	world.log << "WALKCLIENT camtest animate pixel_x at [world.time]"
	C.pixel_x = 48
	animate(C, pixel_x = 0, time = 20)
	sleep(30)
	world.log << "WALKCLIENT camtest body at [world.time]"
	H.pixel_w = 48
	animate(H, pixel_w = 0, time = 20, flags = ANIMATION_PARALLEL)
	sleep(30)
	fdel("rec-stop.txt")
	text2file(name, "rec-stop.txt")
	wait_file("rec-done-[name].txt", 1200, "The runner never finished recording [name]")
	fdel("rec-stop.txt")

// Standing still, an animated camera offset, then one move of the eye during it.
/datum/walk_client_probe/proc/camtest2()
	var/name = "camtest2_east"
	mark("clip_[name]")
	fdel("rec-request.txt")
	text2file(name, "rec-request.txt")
	wait_file("rec-ack-[name].txt", 600, "The runner never started recording [name]")
	sleep(5)
	world.log << "WALKCLIENT camtest2 step at [world.time]"
	C.pixel_w = 48
	animate(C, pixel_w = 0, time = 30, flags = ANIMATION_PARALLEL)
	sleep(10)
	step(H, EAST)
	sleep(30)
	world.log << "WALKCLIENT camtest2 pixelstep at [world.time]"
	C.pixel_w = 48
	animate(C, pixel_w = 0, time = 30, flags = ANIMATION_PARALLEL)
	sleep(10)
	H.step_x = 2
	sleep(30)
	world.log << "WALKCLIENT camtest2 forcemove at [world.time]"
	C.pixel_w = 48
	animate(C, pixel_w = 0, time = 30, flags = ANIMATION_PARALLEL)
	sleep(10)
	H.forceMove(centre)
	sleep(30)
	fdel("rec-stop.txt")
	text2file(name, "rec-stop.txt")
	wait_file("rec-done-[name].txt", 1200, "The runner never finished recording [name]")
	fdel("rec-stop.txt")

/obj/hop_probe_mover
	icon = 'icons/mob/human.dmi'
	icon_state = "human_m_s"
	glide_size = 4

/mob/hop_probe_mover
	icon = 'icons/mob/human.dmi'
	icon_state = "human_m_s"
	glide_size = 4

// A mover two tiles north of the still camera steps east one tile every 8
// ticks with glide_size 4; the runner records whether it glides or hops.
// kind: obj, mob or human (a clientless one), with the modifiers below.
/datum/walk_client_probe/proc/hoptest(spec)
	// spec: obj | mob | human, then optional -g<glide> -eye (camera on a turf)
	// -zero (watcher's step offsets cleared) -off (watcher's smoothing glide released)
	var/list/parts = splittext(spec, "-")
	var/kind = parts[1]
	var/glide = 4
	var/name = "hop[spec]_east"
	mark("clip_[name]")
	H.forceMove(centre)
	H.color = null
	sleep(5)
	for(var/mod in parts.Copy(2))
		if(copytext(mod, 1, 2) == "g")
			glide = text2num(copytext(mod, 2))
		else if(mod == "eye")
			C.perspective = EYE_PERSPECTIVE
			C.eye = locate(centre.x, centre.y, centre.z)
		else if(mod == "zero")
			H.step_x = 0
			H.step_y = 0
		else if(mod == "off")
			C.human_subtile_release_visuals()
		else if(mod == "nolos")
			C.los_enabled = FALSE
			C.reconcile_geometric_los()
	var/turf/start = locate(centre.x - 4, centre.y + 2, centre.z)
	var/atom/movable/M
	if(kind == "obj")
		M = new /obj/hop_probe_mover(start)
	else if(kind == "mob")
		M = new /mob/hop_probe_mover(start)
	else
		M = new /mob/living/human(start)
	M.color = list(0,0,0, 0,0,0, 0,0,0, 1,0,1)
	sleep(20)
	world.log << "WALKCLIENT hop [name] watcher sx=[H.step_x] sy=[H.step_y] hglide=[H.glide_size] cglide=[C.glide_size] eye=[C.eye] mover step_size=[M.step_size] bounds=[M.bound_x],[M.bound_y],[M.bound_width],[M.bound_height]"
	fdel("rec-request.txt")
	text2file(name, "rec-request.txt")
	wait_file("rec-ack-[name].txt", 600, "The runner never started recording [name]")
	sleep(5)
	var/list/rows = list()
	for(var/i in 1 to 8)
		M.glide_size = glide
		var/before = M.loc
		M.Move(get_step(M, EAST), EAST)
		rows += list(list("t" = world.time, "moved" = M.loc != before, "glide" = M.glide_size, "sx" = M.step_x, "anim" = M.animate_movement, "flags" = M.appearance_flags))
		sleep(max(8, round(32 / glide * world.tick_lag) + 4))
	world.log << "WALKCLIENT hop [name] [json_encode(rows)]"
	sleep(5)
	fdel("rec-stop.txt")
	text2file(name, "rec-stop.txt")
	wait_file("rec-done-[name].txt", 1200, "The runner never finished recording [name]")
	fdel("rec-stop.txt")
	qdel(M)
	C.eye = H
	C.perspective = MOB_PERSPECTIVE
	if(!C.los_enabled)
		C.los_enabled = TRUE
		C.reconcile_geometric_los()
	H.color = list(0,0,0, 0,0,0, 0,0,0, 1,0,1)
	sleep(5)

// Moves the anchor every tick to where the walker is drawn, by step offsets.
/datum/walk_client_probe/proc/anchor_follow(obj/anchor, mob/living/human/W)
	while(anchor && !isDeleted(anchor) && W && !isDeleted(W))
		var/px = W.x * 32
		var/py = W.y * 32
		if(isnum(W.human_tile_slide_start) && W.human_tile_slide_time > 0)
			var/left = max(0, W.human_tile_slide_start + W.human_tile_slide_time - world.time) / W.human_tile_slide_time
			px -= W.human_tile_slide_dx * left
			py -= W.human_tile_slide_dy * left
		px = round(px)
		py = round(py)
		var/tx = round(px / 32)
		var/ty = round(py / 32)
		var/turf/T = locate(tx, ty, W.z)
		if(T)
			if(anchor.loc != T)
				anchor.loc = T
			anchor.step_x = px - tx * 32
			anchor.step_y = py - ty * 32
		sleep(world.tick_lag)

// A clientless human walked by agent_walk_step for eight tiles past the
// camera, which stays on a turf (fixed) or follows the walker (follow).
/datum/walk_client_probe/proc/agentwalk(speed, cam, dir)
	var/name = "agent_[speed]_[cam]_[dir2text(dir)]"
	mark("clip_[name]")
	H.forceMove(centre)
	H.color = null
	sleep(5)
	var/back = turn(dir, 180)
	var/turf/start = centre
	for(var/i in 1 to 4)
		start = get_step(start, back)
	var/side = (dir & (NORTH | SOUTH)) ? EAST : NORTH
	start = get_step(get_step(start, side), side)
	var/mob/living/human/W = new /mob/living/human(start)
	W.color = list(0,0,0, 0,0,0, 0,0,0, 1,0,1)
	W.nutrition = 400
	W.water = 400
	W.set_speed(speed)
	var/datum/agent_identity/A = new
	A.name = "walkprobe"
	var/datum/agent_character/AC = new
	AC.body = W
	agent_characters[W] = AC
	// As act_character_spawn does when an agent takes a new body.
	W.human_tile_slide_claim()
	C.perspective = EYE_PERSPECTIVE
	// follow: client.eye on the walker, its camera slide redrawn each tick.
	// followold: the same with the one-shot slide per step (before the redraw).
	// anchor: client.eye on an invisible helper moved each tick by step offsets.
	var/obj/anchor
	if(cam == "followold")
		W.human_tile_follow_oneshot = TRUE
	if(cam == "anchor")
		anchor = new /obj(W.loc)
		anchor.invisibility = 101
		anchor.anchored = TRUE
		anchor.density = FALSE
		spawn(0)
			anchor_follow(anchor, W)
	C.eye = cam == "fixed" ? locate(centre.x, centre.y, centre.z) : (anchor || W)
	sleep(20)
	fdel("rec-request.txt")
	text2file(name, "rec-request.txt")
	wait_file("rec-ack-[name].txt", 600, "The runner never started recording [name]")
	sleep(5)
	var/list/rows = list()
	for(var/i in 1 to 8)
		while(world.time < AC.next_action)
			sleep(world.tick_lag)
		if(W.stats && W.stats["stamina"])
			W.stats["stamina"][1] = W.stats["stamina"][2]
		var/list/result
		try
			result = agent_control.agent_walk_step(A, AC, dir, TRUE)
		catch(var/exception/e)
			result = list("error" = e.desc)
		rows += list(list("t" = world.time, "moved" = result["moved"], "error" = result["error"], "next" = AC.next_action, "anim" = W.animate_movement, "x" = W.x, "y" = W.y))
	sleep(10)
	world.log << "WALKCLIENT agent [name] [json_encode(rows)]"
	fdel("rec-stop.txt")
	text2file(name, "rec-stop.txt")
	wait_file("rec-done-[name].txt", 1200, "The runner never finished recording [name]")
	fdel("rec-stop.txt")
	agent_characters -= W
	if(anchor)
		qdel(anchor)
	qdel(W)
	C.eye = H
	C.perspective = MOB_PERSPECTIVE
	H.color = list(0,0,0, 0,0,0, 0,0,0, 1,0,1)
	sleep(5)

/datum/walk_client_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		mark("startup")
		wait_for("scheduler_ready", 9000, "Scheduler/ticker never became ready")
		ticker.admin_started = TRUE
		if(ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for("game_playing", 3000, "Round did not reach PLAYING")
		if(processes.weather)
			processes.weather.disable()
		metrics["map"] = list("id" = map.ID, "maxx" = world.maxx, "maxy" = world.maxy, "byond_build" = world.byond_build, "tested_commit" = world.params["tested_commit"])
		mark("daylight")
		set_daylight("Midday")
		mark("scene")
		centre = find_centre()
		require(centre, "No open outdoor ground found")
		stage_ground(26)
		metrics["centre"] = "[centre.x],[centre.y],[centre.z]"
		take_body()
		mark("settle")
		sleep(50)
		var/list/plan = splittext(world.params["clips"] || "walk,run", ",")
		for(var/speed in plan)
			if(speed == "camtest")
				camtest()
				continue
			if(speed == "camtest2")
				camtest2()
				continue
			if(copytext(speed, 1, 4) == "hop")
				hoptest(copytext(speed, 4))
				continue
			if(copytext(speed, 1, 6) == "agent")
				// agent-<walk|run>-<fixed|follow|followold|anchor>
				var/list/bits = splittext(speed, "-")
				for(var/dir in list(EAST, WEST, NORTH, SOUTH))
					agentwalk(bits[2], bits[3], dir)
				continue
			for(var/dir in list(EAST, WEST, NORTH, SOUTH))
				clip(speed, dir)
		checks += list(list("check" = "clips_recorded", "passed" = TRUE, "details" = list("count" = clips.len)))
	catch(var/exception/e)
		failure = "[e.name]"
		failed_phase = phase
	mark("finished")
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "metrics" = metrics, "clips" = clips, "wall_ds" = world.timeofday - started_tod)
	fdel("result.json")
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: walk client probe: [failure]" : "PASS: walk client probe")
	sleep(20)
	del(world)
