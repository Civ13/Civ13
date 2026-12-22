// Headless Hunger Games round probe. Test-only: native_probe.py appends it to a
// temporary copy of civ13.dme with maps/special/hunger_games.dmm selected. The
// mode's code runs unchanged; the probe joins tributes, sounds the gong, runs
// each of the gamemakers' steps and lets one district win.
var/global/datum/hunger_games_probe/hunger_games_probe = new

/mob/living/human/hunger_games_actor
/mob/living/human/hunger_games_actor/ssd_check()
	return FALSE

// The probe runs the round's clock itself.
/obj/map_metadata/battleroyale/hunger_games/update_win_condition()
	return FALSE

/datum/hunger_games_probe
	var/list/checks = list()
	var/phase = "startup"
	var/list/actors = list()

/datum/hunger_games_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	spawn(10)
		drive()

/datum/hunger_games_probe/proc/pass(name, list/details)
	checks += list(list("check" = name, "details" = details))

/datum/hunger_games_probe/proc/require(condition, message)
	if (!condition)
		throw EXCEPTION(message)

/datum/hunger_games_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(src, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/hunger_games_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/hunger_games_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/// Joins a tribute with the account key on the next pedestal, as joining does.
/datum/hunger_games_probe/proc/join(obj/map_metadata/battleroyale/hunger_games/M, key)
	var/list/pedestals = latejoin_turfs["JoinLateDM"]
	var/mob/living/human/hunger_games_actor/H = new(pedestals[actors.len + 1])
	H.ckey = key
	var/datum/job/J = job_master.GetJob("Tribute")
	require(J && M.job_enabled_specialcheck(J), "the Tribute job is not open")
	J.equip(H)
	H.real_name = M.battleroyale_name(H)
	H.name = H.real_name
	J.assign_faction(H)
	H.original_job = J
	actors += H
	return H

/// Runs one check of the round at playtime now, with every living player here.
/datum/hunger_games_probe/proc/tick(obj/map_metadata/battleroyale/hunger_games/M, now)
	for (var/datum/arena_tribute/T in M.tributes)
		T.absent_since = null
	M.arena_tick(now)

/// Returns a tile of a closed zone from which someone could step to ground still open, or null.
/datum/hunger_games_probe/proc/leak(obj/map_metadata/battleroyale/hunger_games/M)
	for (var/zone in M.closed_areas)
		for (var/turf/T in get_area_turfs(text2path("/area/caribbean/no_mans_land/battleroyale/[zone]")))
			if (T.density)
				continue
			for (var/turf/N in orange(1, T))
				var/other = M.zone_of(get_area(N))
				if ((!other || !(other in M.closed_areas)) && !N.density)
					return "[T.x],[T.y],[T.z] ([zone]) to [N.x],[N.y] ([other])"
	return null

/datum/hunger_games_probe/proc/crates()
	. = 0
	for (var/obj/structure/closet/crate/C in world)
		.++

/datum/hunger_games_probe/proc/wolves()
	. = 0
	for (var/mob/living/simple_animal/hostile/wolf/W in world)
		.++

/datum/hunger_games_probe/proc/play()
	phase = "startup"
	wait_for("scheduler_ready", 6000, "the ticker never became ready")
	var/obj/map_metadata/battleroyale/hunger_games/M = map
	require(istype(M), "map is [map ? map.type : "null"]")
	ticker.admin_started = TRUE
	if (ticker.pregame_timeleft > 1)
		ticker.pregame_timeleft = 1
	wait_for("game_playing", 3000, "the round did not start")

	phase = "arena"
	require(length(latejoin_turfs["JoinLateDM"]) == 40, "pedestals: [length(latejoin_turfs["JoinLateDM"])]")
	require(length(arena_spots) == 43 && length(arena_gates) == 3, "crate and feast spots [length(arena_spots)], shutters [length(arena_gates)]")
	require(M.arena_z == 2, "arena level [M.arena_z]")
	require(length(M.open_zones()) == 6, "zones open: [json_encode(M.open_zones())]")
	pass("arena", null)

	phase = "joining"
	for (var/i in 1 to 14)
		join(M, "tribute[i]")
	var/list/sizes = list()
	for (var/datum/arena_tribute/T in M.tributes)
		sizes["[T.district]"]++
	require(length(M.tributes) == 14 && length(sizes) == 12, "14 tributes fill [length(sizes)] districts")
	var/mob/living/human/first = actors[1]
	require(findtext(first.real_name, "(District ") && first.w_uniform, "the first tribute is [first.real_name]")
	require(isnull(M.late_spawn_refusal(null, "Tribute")), "joining is refused before the gong")
	pass("joining", list("name" = first.real_name))

	phase = "gong"
	tick(M, 1 MINUTES)
	require(isnull(M.gong_at), "the gong sounded early")
	require(length(arena_mines) == 320, "mines: [length(arena_mines)]")
	// The last two joined leave early: one walks off, one is put past the ring as a jump would.
	var/mob/living/human/walker = join(M, "walker")
	var/mob/living/human/jumper = join(M, "jumper")
	tick(M, 1 MINUTES)
	sleep(5)
	require(!QDELETED(walker) && walker.stat != DEAD, "a tribute on a pedestal was killed")
	walker.Move(get_step(walker, NORTH), NORTH)
	jumper.forceMove(locate(75, 75, 2))
	tick(M, 1 MINUTES)
	sleep(5)
	require(QDELETED(walker) || walker.stat == DEAD, "a tribute walked off before the gong and lives")
	require(QDELETED(jumper) || jumper.stat == DEAD, "a tribute jumped the mines and lives")
	for (var/i in 1 to 14)
		var/mob/living/human/bystander = actors[i]
		require(!QDELETED(bystander) && bystander.stat != DEAD && !bystander.getBruteLoss(), "[bystander] was hurt by another tribute's mine")
	tick(M, 2 MINUTES)
	require(M.gong_at == 2 MINUTES, "the gong did not sound")
	require(!length(arena_mines), "mines are left after the gong")
	first.Move(get_step(first, NORTH), NORTH)
	sleep(5)
	require(!QDELETED(first) && first.stat != DEAD && !(get_turf(first) in latejoin_turfs["JoinLateDM"]), "a tribute cannot leave safely after the gong")
	require(istext(M.late_spawn_refusal(null, "Tribute")), "joining is open after the gong")
	pass("gong", null)

	phase = "supplies"
	var/before = crates()
	tick(M, 2 MINUTES + 2 SECONDS)
	require(crates() == before + 18, "supply crates: [crates() - before]")
	pass("supplies", null)

	phase = "loot"
	var/list/found = list()
	for (var/obj/effect/arena_spot/S in arena_spots)
		if (S.kind == "feast")
			continue
		var/obj/structure/closet/crate/C = locate() in get_turf(S)
		require(C && length(C.contents) >= (S.kind == "food" ? 6 : 1), "an empty [S.kind] crate at [S.x],[S.y]")
		if (S.kind == "weapons")
			var/obj/item/I = C.contents[1]
			require(!(I.type in found), "two crates hold [I.type]")
			found += I.type
	require(length(found) == 12, "weapons crates: [length(found)]")
	// Every entry of every table comes up once before any comes up again, and the order changes.
	for (var/table in arena_loot_tables())
		var/size = length(arena_loot_tables()[table])
		var/list/orders = list()
		for (var/round in 1 to 6)
			M.loot_left[table] = null
			var/list/drawn = list()
			for (var/i in 1 to size)
				var/list/paths = M.draw_loot(table)
				require(length(paths), "[table] drew nothing")
				drawn += jointext(paths, "+")
				for (var/path in paths)
					var/obj/item/I = new path(null)
					require(istype(I), "[table] holds [path]")
					qdel(I)
			require(length(list() | drawn) == size, "[table] repeats before it runs out")
			orders |= jointext(drawn, ";")
		require(length(orders) > 1, "[table] always comes in the same order")
	pass("loot", list("weapons" = found))

	phase = "mutts"
	before = wolves()
	var/released = M.release_mutts()
	require(released >= 3 && wolves() == before + released, "wolves released: [released]")
	pass("mutts", list("released" = released, "caged" = before))

	phase = "fog"
	var/turf/spot = pick(M.zone_ground("one", 1))
	var/mob/living/human/breather = actors[2]
	breather.forceMove(spot)
	M.fog_wave("one")
	sleep(40)
	require(breather.getToxLoss() > 0, "the fog does not poison")
	var/datum/arena_tribute/second = M.tribute_by_key("tribute2")
	pass("fog", list("poison" = breather.getToxLoss()))

	phase = "sponsors"
	M.sponsors["watcher"] = list("points" = 4, "next" = 99 MINUTES)
	require(istext(M.gift_refusal("tribute3", second, "Bandages", 5 MINUTES)), "a living tribute may sponsor")
	require(istext(M.gift_refusal("stranger", second, "Bandages", 5 MINUTES)), "a player without points may sponsor")
	for (var/gift in sponsor_gifts())
		M.sponsors["watcher"]["points"] = 4
		second.next_gift = 0
		var/obj/structure/closet/crate/parcel = M.send_gift("watcher", second, gift, 5 MINUTES)
		require(parcel && length(parcel.contents) == length(sponsor_gifts()[gift][3]), "[gift] did not land whole")
		require(M.sponsors["watcher"]["points"] == 4 - sponsor_gifts()[gift][1], "[gift] was not paid for")
		require(get_dist(parcel, breather) <= 2, "[gift] landed far away")
	require(istext(M.gift_refusal("watcher", second, "Bandages", 5 MINUTES)), "two gifts at once")
	pass("sponsors", null)

	phase = "deaths"
	player_list |= breather
	M.close_area("one")
	M.seal_zone("one")
	sleep(30)
	player_list -= breather
	require(QDELETED(breather) || breather.stat == DEAD, "a tribute in a closed zone lives")
	tick(M, 5 MINUTES)
	require(!second.alive && (second in M.unshown_fallen), "the cannon missed a death")
	require(M.show_fallen() && !length(M.unshown_fallen), "the fallen were not shown")
	require(M.can_sponsor("tribute2") && !M.can_sponsor("tribute1"), "the fallen may not sponsor")
	// A player who leaves dies after three minutes away.
	var/datum/arena_tribute/leaver = M.tribute_by_key("tribute3")
	for (var/datum/arena_tribute/T in M.tributes)
		T.absent_since = null
	M.check_tributes(6 MINUTES)
	require(leaver.alive && leaver.absent_since == 6 MINUTES, "a player who left is not timed")
	for (var/datum/arena_tribute/T in M.tributes)
		if (T != leaver)
			T.absent_since = null
	M.check_tributes(9 MINUTES)
	require(!leaver.alive, "a player who left lives on")
	pass("deaths", null)

	phase = "closing"
	require(isnull(leak(M)), "the closed zone leaks at [leak(M)]")
	while (length(M.closed_areas) < 6)
		var/closed = length(M.closed_areas)
		M.start_closing()
		require(M.ar_to_close != "none" && M.ar_to_close_string != "None", "no zone was picked")
		M.finish_closing(M.ar_to_close)
		require(length(M.closed_areas) == closed + 1, "zone [M.ar_to_close] did not close")
		var/hole = leak(M)
		require(isnull(hole), "after [json_encode(M.closed_areas)] a way out is left at [hole]")
	pass("closing", list("order" = M.closed_areas))

	phase = "feast"
	before = crates()
	require(M.serve_feast() == 6 && crates() == before + 6, "feast crates: [crates() - before]")
	pass("feast", null)

	phase = "cage"
	M.open_cage()
	for (var/obj/structure/arena_gate/G in arena_gates)
		require(!G.density && !G.opacity, "a shutter stayed down")
	pass("cage", null)

	phase = "victory"
	M.schedule_step = length(M.gamemaker_schedule())
	var/list/pair
	for (var/datum/arena_tribute/T in M.living_tributes())
		for (var/datum/arena_tribute/other in M.living_tributes())
			if (T != other && T.district == other.district)
				pair = list(T, other)
	require(pair, "no district has two tributes left")
	tick(M, 12 MINUTES)
	require(!M.games_over, "the games ended with [length(M.living_tributes())] tributes")
	for (var/datum/arena_tribute/T in M.living_tributes())
		if (!(T in pair))
			T.body.death()
	tick(M, 13 MINUTES)
	require(M.games_over && ticker.finished, "one district left and the games go on")
	require(findtext(M.message, "The victors are"), "result: [M.message]")
	pass("victory", list("message" = M.message))

/datum/hunger_games_probe/proc/drive()
	var/failure = null
	try
		play()
	catch (var/exception/e)
		failure = "[phase]: [e.name] ([e.file]:[e.line])"
	text2file(json_encode(list("passed" = isnull(failure), "failure" = failure, "checks" = checks)), "result.json")
	world.log << (failure ? "FAIL: [failure]" : "PASS: Hunger Games probe")
	sleep(5)
	del(world)
