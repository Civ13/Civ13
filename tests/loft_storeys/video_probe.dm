// Gameplay-video staging for the loft storeys prototype (loft_storeys.dm).
// Test-only: video_run.py appends it to a temporary copy of civ13.dme, starts
// the daemon on a loopback port and connects one Dream Seeker client. The
// probe builds a small roofed stone room with the demo loft inside it (the
// same layout as the Debug > Loft Prototype Demo verb), gives the client a
// body and holds its movement keys through a fixed walk: round the room, up
// the loft stairs, along the gallery, back down. A second clip climbs real
// stairs to a floor one level up. The runner records the client window while
// the phase is clip_*.
var/global/datum/loft_video_probe/loft_video_probe = new

/datum/loft_video_probe
	var/list/metrics = list()
	var/list/track = list()
	var/phase = "startup"
	var/started_tod = 0
	var/client/C
	var/mob/living/human/H
	var/mob/living/human/loft_video_actor/walker
	var/mob/living/human/loft_video_actor/upstairs
	var/turf/centre
	var/obj/covers/real_stairs
	var/obj/structure/loft_stairs/folding/folding_stairs
	var/obj/structure/loft_stairs/hatch/floor_hatch
	var/pacing = TRUE

/mob/living/human/loft_video_actor/ssd_check()
	return FALSE

/datum/loft_video_probe/New()
	if(!all_species || !all_species.len)
		makeDatumRefLists()
	if(!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	// The copied config can turn the hub on: this test world stays off it.
	world.visibility = 0
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/loft_video_probe/proc/mark(name)
	phase = name
	world.log << "LOFTVIDEO [name]"
	fdel("phase.json")
	text2file(json_encode(list("phase" = name, "world_time" = world.time, "wall_ds" = world.timeofday - started_tod)), "phase.json")

/datum/loft_video_probe/proc/require(condition, message)
	if(!condition)
		throw EXCEPTION(message)

/datum/loft_video_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while(!call(src, proc_name)())
		if(world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/loft_video_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/loft_video_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/loft_video_probe/proc/lighting_settled()
	return created_lighting_corners_and_overlays && !processes.time_of_day_change.updating_lighting

/datum/loft_video_probe/proc/midday()
	return time_of_day == "Midday" && lighting_settled()

/datum/loft_video_probe/proc/client_connected()
	return clients.len > 0

/datum/loft_video_probe/proc/ground_tile(turf/T)
	return T && !T.density && istype(T, /turf/floor) && !istype(T, /turf/floor/beach/water) && !los_turf_roofed(T)

// Open outdoor ground with open air above it, big enough for the room and the
// stairs platform east of it.
/datum/loft_video_probe/proc/find_centre()
	for(var/attempt in 1 to 8000)
		if(attempt % 50 == 0)
			sleep(world.tick_lag)
		var/turf/T = locate(rand(40, world.maxx - 40), rand(40, world.maxy - 40), multiz_top_z())
		if(!ground_tile(T))
			continue
		var/up = multiz_level_above(T.z)
		if(!up || !istype(locate(T.x, T.y, up), /turf/sky/building))
			continue
		var/good = TRUE
		for(var/turf/U in block(locate(T.x - 8, T.y - 8, T.z), locate(T.x + 20, T.y + 10, T.z)))
			if(!ground_tile(U) || !istype(locate(U.x, U.y, up), /turf/sky/building))
				good = FALSE
				break
		if(good)
			return T
	return null

/datum/loft_video_probe/proc/clear_ground(x1, y1, x2, y2)
	for(var/turf/U in block(locate(x1, y1, centre.z), locate(x2, y2, centre.z)))
		for(var/atom/movable/A in U)
			if(istype(A, /obj/structure) || istype(A, /mob/living/simple_animal) || istype(A, /obj/covers) || istype(A, /obj/item))
				qdel(A)

/datum/loft_video_probe/proc/at(dx, dy)
	return locate(centre.x + dx, centre.y + dy, centre.z)

// A stone room, 7 by 8 inside, cobbled, roofed, with a door in the south
// wall. The demo loft's own walls stand just inside the room's north end.
/datum/loft_video_probe/proc/build_room()
	for(var/dx in -4 to 4)
		for(var/dy in -3 to 6)
			var/turf/T = at(dx, dy)
			if(abs(dx) == 4 || dy == -3 || dy == 6)
				if(dx == -1 && dy == -3)
					new /obj/covers/cobblestone(T)
					new /obj/structure/simple_door/key_door/anyone/wood(T)
				else
					new /obj/covers/stone_wall/classic(T)
			else if(dx >= 1 && dy >= -1 && dy <= 0)
				// Floorboards over the crawlspace.
				new /obj/covers/wood(T)
			else
				new /obj/covers/cobblestone(T)
	for(var/dx in -4 to 4)
		for(var/dy in -3 to 6)
			new /obj/roof/wood(at(dx, dy))
	// Furniture: a table and chairs and a bed under the loft, stores by the door.
	new /obj/structure/table/wood(at(-1, 5))
	new /obj/structure/table/wood(at(0, 5))
	var/obj/structure/bed/chair/wood/chair = new(at(-2, 5))
	chair.dir = EAST
	chair = new(at(1, 5))
	chair.dir = WEST
	new /obj/structure/bed(at(3, 5))
	new /obj/structure/closet/crate/wood(at(-3, -2))
	new /obj/structure/closet/crate/barrel(at(3, -2))
	new /obj/structure/closet/crate/wood(at(-3, 3))
	// The middle of the roof is more than a tile from the walls.
	new /obj/structure/roof_support/admin(at(0, 0))
	new /obj/structure/roof_support/admin(at(0, 3))
	var/obj/structure/oven/fireplace/fire = new(at(0, -2))
	fire.on = TRUE
	fire.fuel = 8
	fire.set_light(5)
	fire.update_icon()
	metrics["fire_icon_state"] = fire.icon_state

// The same pieces, in the same places, as /client/proc/loft_prototype_demo
// lays north of an admin standing on the centre tile.
/datum/loft_video_probe/proc/build_loft()
	var/obj/structure/loft_stairs/S = new(at(0, 1))
	S.dir = NORTH
	for(var/dx in -3 to 3)
		for(var/dy in 2 to 5)
			var/turf/T = at(dx, dy)
			if(dy == 5 || abs(dx) == 3)
				new /obj/structure/loft/wall(T)
			else
				var/obj/structure/loft/F = new(T)
				if(dy == 2 && dx)
					F.overlays += image('icons/obj/railing.dmi', "railing0", dir = SOUTH, layer = 9.6)
					F.loft_ghost_show()
	for(var/dx in -3 to 3)
		for(var/dy in -2 to 1)
			new /obj/effect/loft_shade(at(dx, dy))
	// Something left up on the loft, as loft_item_settle leaves it.
	for(var/spot in list(list(2, 4), list(-2, 3)))
		var/obj/item/weapon/paper/P = new(at(spot[1], spot[2]))
		P.loft_item = TRUE
		P.invisibility = 30
		P.layer = 9.2
	// Someone already up there: unseen from the room until the body is up too.
	upstairs = new(at(0, 1))
	upstairs.real_name = "Mary Hale"
	upstairs.name = upstairs.real_name
	dress(upstairs, /obj/item/clothing/under/civ3)
	settle_person(upstairs)
	keep_well(upstairs)
	upstairs.loft_climb(S)
	sleep(10)
	upstairs.loft_step(NORTH)
	sleep(5)
	upstairs.loft_step(EAST)
	sleep(5)
	upstairs.loft_step(EAST)
	sleep(5)
	upstairs.dir = SOUTH
	metrics["upstairs_person"] = "[upstairs.x - centre.x],[upstairs.y - centre.y] loft=[upstairs.loft_floor ? 1 : 0] invisibility=[upstairs.invisibility]"

// A crawlspace under the boards in the room's east side, a hatch down to it
// beside the fire, and folding stairs to the loft's west end.
/datum/loft_video_probe/proc/build_floors()
	for(var/dx in 1 to 3)
		for(var/dy in -1 to 0)
			new /obj/structure/loft/crawlspace(at(dx, dy))
	floor_hatch = new(at(0, -1))
	floor_hatch.dir = EAST
	folding_stairs = new(at(-2, 1))
	folding_stairs.dir = NORTH
	// Folded away until the clip: the body's first walk north passes under them.
	folding_stairs.set_folded(TRUE)

// Real stairs to a wooden floor one level up, east of the room.
/datum/loft_video_probe/proc/build_real_stairs(up)
	var/obj/covers/wood/stairs/S = new(at(12, 0))
	S.dir = NORTH
	real_stairs = S
	for(var/turf/sky/building/T in block(locate(centre.x + 10, centre.y + 1, up), locate(centre.x + 14, centre.y + 4, up)))
		new /obj/covers/wood(T)
	new /obj/structure/table/wood(locate(centre.x + 13, centre.y + 4, up))
	new /obj/structure/closet/crate/wood(at(10, -1))

/datum/loft_video_probe/proc/dress(mob/living/human/P, uniform)
	P.equip_to_slot_or_del(new uniform(P), slot_w_uniform)
	P.equip_to_slot_or_del(new /obj/item/clothing/shoes/leatherboots(P), slot_shoes)

// A people of this land, so the three share a tongue and no question is asked.
/datum/loft_video_probe/proc/settle_person(mob/living/human/P)
	var/datum/origin/people = land_origin_for(map.ID, "temperate")
	if(people)
		P.apply_origin(people, null, TRUE, null, TRUE)

/datum/loft_video_probe/proc/keep_well(mob/living/human/P)
	set waitfor = FALSE
	while(P && !QDELETED(P))
		P.bodytemperature = P.species.body_temperature
		P.nutrition = 400
		P.water = 400
		sleep(10)

// The day moves on by other hands too: put it back to midday whenever it does.
/datum/loft_video_probe/proc/keep_midday()
	set waitfor = FALSE
	while(TRUE)
		if(time_of_day != "Midday" && lighting_settled())
			metrics["midday_restored"] = (metrics["midday_restored"] || 0) + 1
			update_lighting("Midday", null, FALSE)
		sleep(10)

/datum/loft_video_probe/proc/take_body(turf/where)
	mark("waiting_for_client")
	wait_for("client_connected", 18000, "No client connected within 30 minutes")
	C = clients[1]
	sleep(100)
	H = new /mob/living/human(where)
	H.real_name = "Ann Carter"
	H.name = H.real_name
	dress(H, /obj/item/clothing/under/civ1)
	// No first-login questions over the recording: a people is given, the
	// first choices count as answered.
	settle_person(H)
	metrics["origin_id"] = H.origin_id
	if(C.prefs)
		C.prefs.first_choices_done = TRUE
		C.prefs.tutorial_state = 2 // finished
	H.ckey = C.ckey
	sleep(50)
	C = H.client
	require(C && C.mob == H, "The client did not take the staged body")
	metrics["client"] = list("byond_version" = C.byond_version, "byond_build" = C.byond_build, "view" = "[C.view]")
	H.sleeping = 0
	H.resting = FALSE
	H.update_canmove()
	keep_well(H)

// The second person paces the open part of the room, in front of the gallery.
/datum/loft_video_probe/proc/pace()
	set waitfor = FALSE
	var/d = EAST
	while(walker && !QDELETED(walker))
		if(!pacing)
			sleep(5)
			continue
		if(walker.x >= centre.x + 2)
			d = WEST
		else if(walker.x <= centre.x - 2)
			d = EAST
		walker.dir = d
		walker.Move(get_step(walker, d), d)
		sleep(5)

/datum/loft_video_probe/proc/note(label)
	track += list(list("at" = world.time, "label" = label, "x" = H.x, "y" = H.y, "z" = H.z, "step_x" = H.step_x, "step_y" = H.step_y,
		"pixel_x" = H.pixel_x, "pixel_y" = H.pixel_y, "loft" = H.loft_floor ? 1 : 0, "invisibility" = H.invisibility, "see_invisible" = H.see_invisible,
		"layer" = H.layer, "eye_px" = C ? C.pixel_x : null, "eye_py" = C ? C.pixel_y : null))

/datum/loft_video_probe/proc/release()
	C.stopmovingup()
	C.stopmovingdown()
	C.stopmovingleft()
	C.stopmovingright()

// Holds the movement key for d, as the player's own key does, until the body
// is on column tx / row ty of its level (whichever the key moves along).
/datum/loft_video_probe/proc/hold(d, tx, ty, label)
	var/until = world.time + 100
	var/start_z = H.z
	switch(d)
		if(NORTH)
			C.startmovingup()
		if(SOUTH)
			C.startmovingdown()
		if(EAST)
			C.startmovingright()
		if(WEST)
			C.startmovingleft()
	var/list/trace = findtext(label, "stairs") ? list() : null
	while(world.time < until)
		if(trace)
			trace += "[world.time]:[H.y]/[H.step_y]/z[H.z]/l[H.loft_floor ? 1 : 0]/n[H.locs.len]/e[C.pixel_y]/p[H.pixel_y]"
		// The body's place in pixels: the key is let go at the middle of the tile.
		var/px = H.x * 32 + H.step_x
		var/py = H.y * 32 + H.step_y
		if((d & (NORTH | SOUTH)) ? (d == NORTH ? py >= ty * 32 - 2 : py <= ty * 32 + 2) : (d == EAST ? px >= tx * 32 - 2 : px <= tx * 32 + 2))
			break
		sleep(world.tick_lag)
	release()
	if(trace)
		metrics["trace_[label]"] = trace
		metrics["bounds"] = "[H.bound_x],[H.bound_y],[H.bound_width],[H.bound_height]"
	sleep(4)
	note(label)
	// Walking onto real stairs carries the body up a level and past the row: that is arriving.
	if(H.z == start_z && (world.time >= until + 4 || ((d & (NORTH | SOUTH)) ? H.y != ty : H.x != tx)))
		metrics["missed_[label]"] = "[H.x],[H.y],[H.z]"

/datum/loft_video_probe/proc/face(d, pause)
	H.dir = d
	sleep(pause)

/datum/loft_video_probe/proc/clip_loft()
	var/cx = centre.x
	var/cy = centre.y
	mark("clip_loft")
	sleep(30)
	// Downstairs: the room looks as it always did, under the loft too.
	hold(NORTH, cx - 2, cy + 4, "down_north")
	face(EAST, 6)
	hold(EAST, cx + 2, cy + 4, "down_east")
	face(SOUTH, 12)
	hold(SOUTH, cx + 2, cy, "down_south")
	hold(WEST, cx, cy, "down_west")
	face(NORTH, 20)
	// Up the loft stairs: one held key from the room onto the loft.
	note("before_stairs")
	hold(NORTH, cx, cy + 2, "up_stairs")
	sleep(6)
	note("on_loft")
	metrics["on_loft_after_stairs"] = H.loft_floor ? TRUE : FALSE
	for(var/mob/living/human/P in list(H, upstairs))
		var/list/layers = list()
		for(var/image/I in P.overlays_standing)
			layers += I.layer
		metrics["worn_layers_[P.real_name]"] = "body [P.layer] flags [P.appearance_flags] plane [P.plane]: [jointext(layers, " ")]"
	sleep(25)
	hold(NORTH, cx, cy + 4, "loft_north")
	sleep(8)
	hold(WEST, cx - 2, cy + 4, "loft_west")
	sleep(8)
	hold(SOUTH, cx - 2, cy + 2, "loft_gallery_west")
	face(SOUTH, 20)
	walker.say("Ann, are you up in the loft?")
	sleep(30)
	hold(EAST, cx + 2, cy + 2, "loft_gallery_east")
	face(SOUTH, 10)
	H.say("Up here, by the rail.")
	sleep(30)
	upstairs.say("Mind the stair head.")
	sleep(30)
	hold(WEST, cx, cy + 2, "loft_stair_head")
	face(SOUTH, 15)
	// Down: the same key from the top step to the room.
	hold(SOUTH, cx, cy, "down_stairs")
	note("back_down")
	metrics["off_loft_after_stairs"] = H.loft_floor ? FALSE : TRUE
	face(NORTH, 30)
	// And once more, straight up and down.
	hold(NORTH, cx, cy + 2, "up_stairs_again")
	sleep(20)
	metrics["on_loft_again"] = H.loft_floor ? TRUE : FALSE
	hold(SOUTH, cx, cy, "down_stairs_again")
	face(SOUTH, 30)
	mark("clip_loft_done")
	sleep(20)

// What a player's click on the floor of tile T lands on: the floor laid there, else the ground.
/datum/loft_video_probe/proc/floor_click_target(turf/T)
	var/obj/covers/cover = locate() in T
	return cover ? cover : T

/datum/loft_video_probe/proc/reload(obj/item/weapon/gun/projectile/gun)
	for(var/obj/item/ammo_casing/spent in gun.loaded)
		qdel(spent)
	gun.loaded.Cut()
	while(gun.loaded.len < gun.max_shells)
		gun.loaded += new gun.ammo_type(gun)

// Fires at target until victim is hurt or tries shots are spent. Returns how many shots it took, 0 if none told.
/datum/loft_video_probe/proc/shoot_until_hurt(atom/target, mob/living/human/victim, tries)
	var/before = victim.getBruteLoss()
	for(var/i in 1 to tries)
		H.ClickOn(target)
		sleep(10)
		if(victim.getBruteLoss() > before)
			return i
	return 0

// Folding stairs, firing blind up through the loft floor and down into the
// crawlspace with the HUD's up and down buttons, then down the hatch.
/datum/loft_video_probe/proc/clip_floors()
	var/cx = centre.x
	var/cy = centre.y
	mark("clip_floors")
	sleep(25)
	// Folding stairs: a click from beside them lets them down from the ceiling, another folds them away.
	hold(WEST, cx - 1, cy, "floors_west")
	hold(NORTH, cx - 1, cy + 1, "floors_beside_folding")
	face(WEST, 15)
	H.ClickOn(folding_stairs)
	sleep(25)
	metrics["folding_let_down_by_click"] = !folding_stairs.folded
	H.ClickOn(folding_stairs)
	sleep(25)
	metrics["folding_folded_by_click"] = folding_stairs.folded
	// A revolver in hand; nothing to climb here, so the up button aims up.
	var/obj/item/weapon/gun/projectile/revolver/smithwesson/gun = new(H.loc)
	H.put_in_active_hand(gun)
	metrics["gun_in_hand"] = H.get_active_hand() == gun
	reload(gun)
	metrics["gun_rounds_start"] = gun.loaded.len
	H.a_intent = I_HARM
	sleep(10)
	hold(EAST, cx + 2, cy + 1, "floors_under_edge")
	face(NORTH, 10)
	metrics["up_button_offer"] = H.updown_aim_offer(UP)
	H.press_updown(UP)
	metrics["aim_after_up_button"] = H.aim_into_floor
	sleep(15)
	// Blind up through the boards at the tile Mary stands on, out of sight.
	metrics["upstairs_at"] = "[upstairs.x - cx],[upstairs.y - cy]"
	var/turf/over = get_turf(upstairs)
	metrics["up_click_target"] = "[floor_click_target(over).type]"
	var/shots = shoot_until_hurt(floor_click_target(over), upstairs, 2)
	metrics["up_shots_floor_click"] = shots
	if(!shots)
		// The laid floor did not count as a bare spot: the bare ground under it.
		metrics["up_shots_turf_click"] = shoot_until_hurt(over, upstairs, 4)
	reload(gun)
	metrics["upstairs_brute"] = upstairs.getBruteLoss()
	sleep(15)
	// Tom squeezes down the hatch and crawls under the boards.
	pacing = FALSE
	sleep(6)
	walker.forceMove(get_turf(floor_hatch))
	sleep(8)
	walker.loft_climb(floor_hatch)
	sleep(12)
	walker.loft_step(EAST)
	sleep(12)
	metrics["walker_under_floor"] = "[walker.x - cx],[walker.y - cy] storey=[storey_of(walker)] invisibility=[walker.invisibility]"
	face(SOUTH, 10)
	H.press_updown(DOWN)
	metrics["aim_after_down_button"] = H.aim_into_floor
	sleep(15)
	var/turf/under = get_turf(walker)
	metrics["down_click_target"] = "[floor_click_target(under).type]"
	shots = shoot_until_hurt(floor_click_target(under), walker, 2)
	metrics["down_shots_floor_click"] = shots
	if(!shots)
		metrics["down_shots_turf_click"] = shoot_until_hurt(under, walker, 4)
	metrics["walker_brute"] = walker.getBruteLoss()
	H.press_updown(DOWN)
	metrics["aim_levelled"] = H.aim_into_floor == 0
	sleep(15)
	// Down the hatch with the down button, a look up through the cracks, and out with the up button.
	qdel(gun)
	hold(SOUTH, cx + 2, cy, "floors_back")
	hold(WEST, cx, cy, "floors_to_hatch_col")
	hold(SOUTH, cx, cy - 1, "floors_on_hatch")
	face(EAST, 10)
	metrics["hatch_offer"] = H.updown_loft_offer(DOWN)
	H.press_updown(DOWN)
	sleep(15)
	note("under_floor")
	metrics["under_floor"] = storey_of(H) == -1
	metrics["under_floor_sees"] = "see_invisible [H.see_invisible]"
	sleep(30)
	hold(NORTH, cx + 1, cy, "crawl_north")
	sleep(30)
	hold(SOUTH, cx + 1, cy - 1, "crawl_back")
	sleep(10)
	metrics["out_offer"] = H.updown_loft_offer(UP)
	H.press_updown(UP)
	sleep(15)
	metrics["out_of_floor"] = storey_of(H) == 0
	face(SOUTH, 25)
	pacing = TRUE
	mark("clip_floors_done")
	sleep(20)

/datum/loft_video_probe/proc/clip_stairs(up)
	var/sx = centre.x + 12
	var/sy = centre.y
	H.forceMove(locate(sx - 2, sy - 3, centre.z))
	H.dir = EAST
	sleep(30)
	mark("clip_stairs")
	sleep(20)
	hold(EAST, sx, sy - 3, "stairs_approach")
	face(NORTH, 8)
	hold(NORTH, sx, sy, "stairs_foot")
	sleep(8)
	metrics["real_stairs_walked_up"] = H.z == up
	if(H.z != up)
		// Walking on did not take them up: click the stairs, as a player would next.
		real_stairs.attack_hand(H)
		sleep(10)
		metrics["real_stairs_by_click"] = H.z == up
		if(H.z != up)
			H.press_updown(UP)
			sleep(10)
			metrics["real_stairs_by_up_button"] = H.z == up
	note("stairs_top")
	metrics["real_stairs_z"] = H.z
	metrics["real_stairs_climbed"] = H.z == up
	sleep(12)
	if(H.z == up)
		hold(NORTH, sx, sy + 3, "upper_north")
		hold(WEST, sx - 2, sy + 3, "upper_west")
		face(SOUTH, 12)
		hold(EAST, sx, sy + 3, "upper_east")
		hold(SOUTH, sx, sy + 1, "upper_south")
		face(SOUTH, 8)
		// Off the floor's edge over the stairs: down them, not a fall.
		C.startmovingdown()
		var/until = world.time + 60
		while(world.time < until && H.z == up)
			sleep(world.tick_lag)
		while(world.time < until && H.y > sy - 2)
			sleep(world.tick_lag)
		release()
		note("stairs_down")
		metrics["real_stairs_back_down"] = H.z == centre.z
	sleep(25)
	mark("clip_stairs_done")
	sleep(20)

/datum/loft_video_probe/proc/drive()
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
		mark("daylight")
		// The round's own first time of day can land after ours: ask again until it holds.
		var/daylight_until = world.time + 3000
		while(!midday())
			require(world.time < daylight_until, "It never became midday")
			if(lighting_settled())
				spawn(0)
					update_lighting("Midday", null, FALSE)
			sleep(30)
		processes.time_of_day_change.disable()
		// The world calendar would set the hour again: no day and night here.
		config.daynight_on = FALSE
		map.no_time_of_day_cycle = TRUE
		keep_midday()
		metrics["map"] = list("id" = map.ID, "maxz" = world.maxz, "byond_build" = world.byond_build, "tested_commit" = world.params["tested_commit"], "time_of_day" = time_of_day)
		mark("scene")
		if(!multiz_level_above(multiz_top_z()))
			require(building_allocate_level(world.maxz + 1), "Could not add an open-air level")
		centre = find_centre()
		require(centre, "No open ground for the room found")
		metrics["centre"] = "[centre.x],[centre.y],[centre.z]"
		var/up = multiz_level_above(centre.z)
		clear_ground(centre.x - 8, centre.y - 8, centre.x + 20, centre.y + 10)
		build_room()
		build_loft()
		build_floors()
		build_real_stairs(up)
		metrics["maxz_after_scene"] = world.maxz
		walker = new(at(-2, -1))
		walker.real_name = "Tom Reed"
		walker.name = walker.real_name
		dress(walker, /obj/item/clothing/under/civ2)
		settle_person(walker)
		keep_well(walker)
		take_body(at(-2, 0))
		for(var/client/K in clients)
			if(K.mob)
				K.mob.update_lighting_plane()
		H.dir = SOUTH
		pace()
		mark("settle")
		sleep(world.params["settle"] ? text2num(world.params["settle"]) : 150)
		clip_loft()
		clip_floors()
		clip_stairs(up)
	catch(var/exception/e)
		failure = "[e.name] ([e.file]:[e.line])"
		failed_phase = phase
	mark("finished")
	// A run passes only if the scripted path was walked, not merely if nothing crashed.
	if (!failure)
		if (!metrics["on_loft_after_stairs"])
			failure = "did not reach the loft by the stairs"
		else if (!metrics["real_stairs_climbed"])
			failure = "did not climb the real stairs"
		else if (!metrics["real_stairs_back_down"])
			failure = "did not come back down the real stairs"
		else
			for (var/key in metrics)
				if (findtext(key, "missed_") == 1)
					failure = "missed [copytext(key, 8)] at [metrics[key]]"
					break
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "metrics" = metrics, "track" = track, "wall_ds" = world.timeofday - started_tod)
	fdel("result.json")
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: loft video probe: [failure]" : "PASS: loft video probe")
	sleep(20)
	del(world)
