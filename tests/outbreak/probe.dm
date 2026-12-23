// Outbreak probe (tests/outbreak/run.py): the whole game on the mode's own
// map, grown to its full size or to the size in world.params.
/obj/map_metadata/nomads/outbreak/New()
	..()
	streamed_width = text2num(world.params["width"]) || streamed_width
	streamed_height = text2num(world.params["height"]) || streamed_height

var/global/datum/outbreak_probe/outbreak_probe = new

/datum/outbreak_probe
	var/checks = 0
	var/list/failures = list()

/datum/outbreak_probe/New()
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

/datum/outbreak_probe/proc/say(text)
	text2file("[text]", "report.txt")

/datum/outbreak_probe/proc/check(ok, what)
	checks++
	if (!ok)
		failures += what
		say("FAILED: [what]")

/datum/outbreak_probe/proc/drive()
	var/until = world.time + 4000
	while (!world_setup_finished || !streamed_ground || !ticker)
		if (world.time > until)
			failures += "streamed ground never started"
			finish()
			return
		sleep(5)
	say("grown to [world.maxx]x[world.maxy], seed [num2text(streamed_ground.seed, 9)]")
	try
		call(src, world.params["part"] || "county")()
	catch (var/exception/E)
		failures += "[E.name] ([E.file]:[E.line])"
	finish()

/datum/outbreak_probe/proc/finish()
	say("[streamed_ground?.status()]")
	for (var/failure in failures)
		say("FAILED: [failure]")
	text2file(failures.len ? "FAIL [failures.len] of [checks]" : "PASS [checks] checks", "result.txt")
	sleep(2)
	del(world)

/// Waits until nothing a visitor wants is missing.
/datum/outbreak_probe/proc/settle(limit = 1200)
	var/until = world.time + limit
	while (world.time < until)
		if (!streamed_ground.busy && !length(streamed_ground.wanted()))
			return TRUE
		sleep(world.tick_lag)
	return FALSE

/// Waits until every square is gone, without the linger.
/datum/outbreak_probe/proc/empty(limit = 1200)
	streamed_ground.extra_visitors = list()
	var/until = world.time + limit
	while (world.time < until && length(streamed_ground.squares))
		for (var/key in streamed_ground.squares)
			var/datum/ground_square/S = streamed_ground.squares[key]
			S.wanted_at = -10000
			if (!S.held)
				S.checked_at = min(S.checked_at, world.time - 301)
		sleep(world.tick_lag)
	return !length(streamed_ground.squares)

/datum/streamed_ground/proc/print_text(print)
	return print_texts[print] || print

/// Keeps the whole text of a print, so that a difference can be read.
/datum/streamed_ground/var/list/print_texts = list()
/datum/streamed_ground/tile_print(turf/T, list/record = null)
	. = ..()
	if (length(.) == 32 && !print_texts[.])
		var/text = ""
		for (var/list/thing in (record || tile_record(T, TRUE))["m"])
			text += json_encode(ground_settled(thing))
		print_texts[.] = text

// ---------------------------------------------------------------- county

/// Draws squares of the county on paper, as rows of one letter a tile. Changes nothing in the world.
/datum/outbreak_probe/proc/draw(datum/ground_source/outbreak/county, first_cx, first_cy, across, up, file)
	var/letters = "#=-.,_ wtcmhWBDSO*pvaido~gusfr"
	for (var/cy = first_cy + up - 1, cy >= first_cy, cy--)
		var/list/rows = new /list(GROUND_SQUARE)
		for (var/cx in first_cx to first_cx + across - 1)
			county.turn_to(new /datum/ground_square(cx, cy))
			for (var/y in 1 to GROUND_SQUARE)
				var/row = ""
				for (var/x in 1 to GROUND_SQUARE)
					var/index = (y - 1) * GROUND_SQUARE + x
					var/code = county.here.codes[index]
					var/prop = county.here.props[index]
					if (prop && ispath(prop, /obj/structure/wild/tree))
						row += "T"
					else if (prop && ispath(prop, /obj/structure/closet))
						row += "L"
					else if (prop && ispath(prop, /obj/structure))
						row += "x"
					else
						row += copytext(letters, code, code + 1)
				rows[y] += row
		for (var/y = GROUND_SQUARE, y >= 1, y--)
			text2file(rows[y], file)
		sleep(world.tick_lag)

/datum/outbreak_probe/proc/county()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	check(istype(county), "the county makes the ground")
	var/middle = (county.across - 1) / 2
	var/datum/outbreak_cell/C = county.cell_at(middle, middle)
	check(C.kind == "town" && C.columns.len > 6 && C.rows.len > 6, "the middle of the county is a town")
	var/list/kinds = list()
	var/list/names = list()
	for (var/i in 0 to county.across - 1)
		for (var/j in 0 to county.across - 1)
			var/datum/outbreak_cell/place = county.cell_at(i, j)
			kinds[place.kind] = (kinds[place.kind] || 0) + 1
			check(!names[place.name], "no two places are called [place.name]")
			names[place.name] = TRUE
			check(!place.x1 || place.x1 >= i * OUTBREAK_CELL && place.x2 <= (i + 1) * OUTBREAK_CELL, "[place.name] stays in its cell")
			// Both ends of a road agree on where it runs.
			var/datum/outbreak_cell/east = county.cell_at(i + 1, j)
			if (east)
				var/shared = 0
				for (var/list/road in place.roads)
					for (var/list/other in east.roads)
						if (json_encode(road) == json_encode(other))
							shared++
				check(shared == 3, "[place.name] and [east.name] share a road")
	say("[json_encode(kinds)]; the middle is [C.name], [C.columns.len] by [C.rows.len] streets, [json_encode(C.specials)], [C.lots.len] places on its roads")
	check(C.specials.len == 7, "the town has one of each special building")

	// Every square costs little, and comes out the same in any order.
	var/first_cx = round((C.x1 - 40) / GROUND_SQUARE)
	var/first_cy = round((C.y1 - 40) / GROUND_SQUARE)
	var/across = round((C.x2 - C.x1 + 80) / GROUND_SQUARE) + 1
	var/up = round((C.y2 - C.y1 + 80) / GROUND_SQUARE) + 1
	var/list/before = list()
	var/worst = 0
	var/total = 0
	var/count = 0
	for (var/cx in first_cx to first_cx + across - 1)
		for (var/cy in first_cy to first_cy + up - 1)
			var/started = world.tick_usage
			county.turn_to(new /datum/ground_square(cx, cy))
			var/took = (world.tick_usage - started) * world.tick_lag
			worst = max(worst, took)
			total += took
			count++
			before["[cx],[cy]"] = md5(json_encode(county.here.codes) + json_encode(county.here.props) + json_encode(county.here.loose))
			sleep(world.tick_lag)
	say("town squares: [round(total / count, 0.1)] ms each to work out, at most [round(worst, 0.1)]")
	county.plans = list()
	county.cells = list()
	county.drawn = list()
	county.current = null
	var/different = 0
	for (var/i = before.len, i >= 1, i -= 3)
		var/list/at = splittext(before[i], ",")
		county.turn_to(new /datum/ground_square(text2num(at[1]), text2num(at[2])))
		if (before[before[i]] != md5(json_encode(county.here.codes) + json_encode(county.here.props) + json_encode(county.here.loose)))
			different++
		sleep(world.tick_lag)
	check(!different, "the town comes out the same in another order ([different] squares differ)")
	if (world.params["draw"])
		draw(county, first_cx, first_cy, across, up, "town.txt")
		draw(county, middle * OUTBREAK_CELL / GROUND_SQUARE, middle * OUTBREAK_CELL / GROUND_SQUARE, OUTBREAK_CELL / GROUND_SQUARE, OUTBREAK_CELL / GROUND_SQUARE, "cell.txt")

	// A person can be put into it.
	var/list/kinds_seen = list()
	for (var/attempt in 1 to 6)
		var/turf/T = outbreak().starting_place()
		check(T && !T.density, "someone new gets a place in a house")
		if (!T)
			continue
		streamed_ground.extra_visitors = list(T)
		check(settle(), "the ground around them loads")
		if (attempt < 3)
			why_changed()
		check(istype(get_area(T), /area/caribbean/outbreak/indoors) && (locate(/obj/roof) in T), "it is indoors under a roof")
		// They can walk out of the house.
		var/list/queue = list(T)
		var/out = FALSE
		for (var/n = 1, n <= queue.len && n < 3000, n++)
			var/turf/at = queue[n]
			if (!istype(get_area(at), /area/caribbean/outbreak/indoors))
				out = TRUE
				break
			for (var/way in cardinal)
				var/turf/near = get_step(at, way)
				if (!near || (near in queue) || near.density)
					continue
				var/shut = FALSE
				for (var/obj/O in near) // any storey
					if (O.density && !istype(O, /obj/structure/simple_door))
						shut = TRUE
				if (!shut)
					queue += near
		check(out, "there is a way out of the house at [T.x],[T.y]")
		for (var/obj/structure/closet/K in range(12, T))
			if (K.ground_stock)
				kinds_seen["stocked"] = (kinds_seen["stocked"] || 0) + 1
			if (K.contents.len)
				kinds_seen["full"] = (kinds_seen["full"] || 0) + 1
	say("containers near the six starts: [json_encode(kinds_seen)]")
	check(kinds_seen["stocked"] + kinds_seen["full"] > 5, "houses have things in their cupboards")

	check(!print_changed(), "ground people only walked by stays as it was made")
	// Untouched ground writes nothing.
	check(empty(), "all of it unloads")
	check(streamed_ground.written <= 6, "hardly any of it is written down ([streamed_ground.written])")

/// Says which tiles of squares people were near no longer read as they did when they came, and returns how many.
/// A gun lying about fits its own parts a moment later and is written down; that is let through.
/datum/outbreak_probe/proc/print_changed()
	var/datum/streamed_ground/G = streamed_ground
	var/said = 0
	for (var/key in G.squares)
		var/datum/ground_square/S = G.squares[key]
		if (!S.prints)
			continue
		G.source.turn_to(S)
		for (var/index in 1 to GROUND_SQUARE * GROUND_SQUARE)
			var/turf/T = G.tile_of(S, index)
			var/list/record = G.tile_record(T, TRUE)
			if (S.saved["[index]"] || G.tile_fresh(S, T, index, record) || (locate(/obj/item/weapon/gun) in T) || ++said > 25) // any storey
				continue
			say("changed: [T.type], was [G.print_text(S.prints["[index]"])], is [G.print_text(G.tile_print(T, record))]")
	return said

/// Says why loaded squares nobody has been near count as changed.
/datum/outbreak_probe/proc/why_changed()
	var/datum/streamed_ground/G = streamed_ground
	var/list/reasons = list()
	for (var/key in G.squares)
		var/datum/ground_square/S = G.squares[key]
		if (S.prints || !S.ready || G.square_untouched(S))
			continue
		G.source.turn_to(S)
		var/index = 0
		for (var/turf/T as anything in block(S.left(), S.bottom(), 1, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, 1))
			index++
			var/reason = null
			if (S.made && !G.tile_as_made(S, T, index))
				var/list/there = list()
				for (var/atom/movable/AM as anything in T) // any storey
					there += "[AM.type][AM.ground_mark == S.mark + index ? "" : "!"]"
				reason = "things [S.made[index]]: [json_encode(there)]"
			else if (T.type != G.source.turf_path(T.x, T.y))
				reason = "type [T.type]"
			else if (!isnull(ground_turf_laid(T)))
				reason = "laid [T.type]: [ground_turf_laid(T)]"
			if (reason)
				reasons[reason] = (reasons[reason] || 0) + 1
	say("why changed: [json_encode(reasons)]")

// ---------------------------------------------------------------- people

/// Nobody in the probe has a client, and they are not to fall asleep for it.
/mob/ssd_check()
	return FALSE

/// Returns a survivor for key standing on T, as someone who has just joined.
/datum/outbreak_probe/proc/survivor(key, turf/T)
	var/mob/living/human/H = new(T)
	var/datum/job/civilian/civnomad/survivor/J = job_master.GetJob("Survivor")
	H.original_job = J
	J.equip(H)
	H.persistence_owner_ckey = key
	outbreak().present[key] = H
	outbreak().last_there[key] = world.time
	outbreak().last_written[key] = world.time
	return H

/datum/outbreak_probe/proc/people()
	var/datum/outbreak/O = outbreak()
	check(O && O.days() >= 0 && O.days() < 0.1, "a new world starts on its first day")
	var/turf/T = O.starting_place()
	streamed_ground.extra_visitors = list(T)
	settle()
	var/mob/living/human/H = survivor("probeone", T)
	sleep(10)
	var/name = H.real_name
	H.nutrition = 321
	var/obj/item/weapon/crowbar/bar = new(H.back)
	bar.name = "bent crowbar"
	var/obj/item/weapon/storage/pack = H.back
	check(istype(pack) && (bar in pack.contents), "they carry a bag with a crowbar")
	check(O.write_person("probeone"), "a person can be written down while they play")
	check(fexists(O.person_file("probeone")), "their file is there")
	check(!O.away("probeone"), "someone in the world is not away")
	check(O.put_away("probeone"), "they can be put away")
	sleep(5)
	check(QDELETED(H) && O.away("probeone"), "then they are away, not in the world")

	// The ground they stood on goes, and comes back under them.
	check(empty(), "their ground unloads once they are gone")
	var/list/record = O.away("probeone")
	var/mob/living/human/back = O.wake(record)
	check(back && back.x == record["x"] && back.y == record["y"] && back.real_name == name, "they wake as themselves where they left")
	if (back)
		check(abs(back.nutrition - 321) < 5, "as hungry as they were ([back.nutrition])")
		var/obj/item/weapon/storage/bag = back.back
		check(istype(bag) && (locate(/obj/item/weapon/crowbar) in bag), "with what they carried")
		O.present["probeone"] = back
		O.last_there["probeone"] = world.time
		O.last_written["probeone"] = world.time
		// A wall where they stood does not trap them.
		O.put_away("probeone")
		var/turf/wall = locate(record["x"], record["y"], 1)
		new /turf/wall/wood(wall)
		back = O.wake(O.away("probeone"))
		check(back && !back.loc.density && get_dist(back, wall) <= 4, "a wall built on their spot puts them beside it")
		O.present["probeone"] = back
		back.death()
		O.watch_people()
		check(!fexists(O.person_file("probeone")) && !O.present["probeone"], "a death is the end of their record")

	// The world's own record.
	O.began_at -= GROUND_DAY_MINUTES * 5
	check(O.write_world(), "the world's record is written")
	var/datum/outbreak/again = new
	check(round(again.days()) == 5, "a world read back is as old as it was ([again.days()])")
	text2file("not json", "map_saves/outbreak/world.json")
	fdel("map_saves/outbreak/world.json.new")
	again = new
	check(fexists("map_saves/outbreak/world.json.bad"), "a damaged record is kept aside")

// ---------------------------------------------------------------- the dead

/// Runs the dead for time, as their processes would. Stops early when done says so.
/datum/outbreak_probe/proc/run_dead(time, datum/callback/done = null)
	var/datum/outbreak/O = outbreak()
	var/until = world.time + time
	var/next = 0
	while (world.time < until)
		if (world.time >= next)
			next = world.time + 10
			O.dead.work()
			O.work_infection()
		O.dead.step_all()
		if (done?.Invoke())
			return TRUE
		sleep(world.tick_lag)
	return FALSE

/// Returns how many of the dead there are on the squares loaded or changed, standing or not.
/datum/outbreak_probe/proc/number_of_dead()
	var/datum/outbreak_dead/D = outbreak().dead
	. = D.walkers.len + D.risen.len
	for (var/key in D.moved)
		. += D.moved[key]

/datum/outbreak_probe/proc/bitten(mob/living/human/H)
	return !isnull(H.outbreak_infected) || H.getBruteLoss() > 0

/// Returns a stretch of open country, at least 24 tiles each way from its middle.
/datum/outbreak_probe/proc/open_ground()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	for (var/attempt in 1 to 400)
		var/x = rand(100, world.maxx - 100)
		var/y = rand(100, world.maxy - 100)
		var/fits = TRUE
		for (var/dx in -30 to 30 step 15)
			for (var/dy in -30 to 30 step 15)
				if (county.place_at(x + dx, y + dy) != "country")
					fits = FALSE
		if (!fits)
			continue
		streamed_ground.require(x, y)
		var/turf/T = locate(x, y, 1)
		if (istype(T, /turf/floor) && !istype(T, /turf/floor/beach/water) && !outbreak().turf_blocked(T))
			return T
	return null

/// Clears a floor of radius r around T, so that nothing but the test is on it.
/datum/outbreak_probe/proc/clear_around(turf/T, r)
	for (var/turf/near in range(r, T))
		for (var/obj/O in near) // any storey
			qdel(O)
		if (istype(near, /turf/floor/beach/water))
			new /turf/floor/grass(near)

/// Puts one standing at T.
/datum/outbreak_probe/proc/walker(turf/T, way = SOUTH)
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = new(T)
	Z.pose = 0
	Z.draw_pose()
	Z.dress(list(/obj/item/clothing/under/modern2))
	Z.pace = 6
	Z.dir = way
	Z.maxHealth = 90
	Z.health = 90
	return Z

/datum/outbreak_probe/proc/dead()
	var/datum/outbreak/O = outbreak()
	var/datum/outbreak_dead/D = O.dead
	var/datum/ground_source/outbreak/county = streamed_ground.source
	D.still = TRUE

	// Numbers.
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/list/sums = list()
	var/list/squares = list()
	for (var/cx in 0 to streamed_ground.width / GROUND_SQUARE - 1)
		for (var/cy in 0 to streamed_ground.height / GROUND_SQUARE - 1)
			var/place = county.place_at(cx * GROUND_SQUARE + 16, cy * GROUND_SQUARE + 16)
			sums[place] += D.count(cx, cy)
			squares[place]++
	var/total = 0
	for (var/place in sums)
		total += sums[place]
		sums[place] = "[sums[place]] on [squares[place]]"
	say("the dead: [total] in all, by place [json_encode(sums)]")
	var/middle = 0
	for (var/dx in -2 to 2)
		for (var/dy in -2 to 2)
			middle += D.count(round(C.x / GROUND_SQUARE) + dx, round(C.y / GROUND_SQUARE) + dy)
	check(middle > 60, "the middle of town is full of the dead ([middle] on 25 squares)")
	check(!O.settings.set_to("speed", "flying") && O.settings.set_to("speed", "sprinters") && O.settings.record()["speed"] == "sprinters", "settings take their choices and nothing else")
	O.settings.set_to("speed", "mixed")

	// One notices somebody in the open and gets to them.
	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 14)
	daylight(1)
	var/mob/living/human/H = survivor("probetwo", T)
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(T.x + 7, T.y, 1), WEST)
	check(run_dead(300, CALLBACK(src, PROC_REF(bitten), H)), "one that sees somebody goes for them (it is [get_dist(Z, H)] away)")
	check(Z.prey == H, "and has them as its prey")
	qdel(Z)
	H.outbreak_infected = null
	H.rejuvenate()

	// Behind its back, crouching, they are not noticed; noise fetches it.
	H.m_intent = "stealth"
	Z = walker(locate(T.x + 8, T.y, 1), EAST)
	Z.next_look = 0
	Z.look()
	check(!Z.prey, "someone crouching behind it is not noticed")
	D.noise(T, 12, null)
	check(Z.goal_until > world.time && get_dist(locate(Z.goal_x, Z.goal_y, 1), T) <= 4, "a noise gives it somewhere to go")
	qdel(Z)

	// A wall with a door between them: it breaks the door.
	H.m_intent = "walk"
	for (var/x in T.x - 3 to T.x + 3)
		for (var/y in T.y - 3 to T.y + 3)
			if (max(abs(x - T.x), abs(y - T.y)) == 3 && !(x == T.x + 3 && y == T.y))
				new /turf/wall/wood(locate(x, y, 1))
	var/obj/structure/simple_door/key_door/anyone/singledoor/housedoor/door = new(locate(T.x + 3, T.y, 1))
	door.health = 60
	Z = walker(locate(T.x + 7, T.y, 1), WEST)
	for (var/n in 1 to 3)
		walker(locate(T.x + 7, T.y + n, 1), WEST)
	D.noise(T, 20, null)
	check(run_dead(900, CALLBACK(src, PROC_REF(bitten), H)), "a door does not keep them out for ever ([QDELETED(door) ? "door gone" : "door at [door.health]"])")
	check(QDELETED(door), "they broke it down")
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/other in D.walkers)
		qdel(other)

	// A low fence only slows them.
	for (var/y in T.y - 2 to T.y + 2)
		new /obj/structure/grille/fence/picket(locate(T.x + 4, y, 1))
	H.rejuvenate()
	H.outbreak_infected = null

	// Hitting, shoving, stamping, and what is left.
	Z = walker(locate(T.x + 1, T.y, 1), WEST)
	H.a_intent = I_DISARM
	for (var/n in 1 to 12)
		if (Z.pose == 1)
			break
		Z.forceMove(locate(T.x + 1, T.y, 1))
		Z.attack_hand(H)
	check(Z.pose == 1 && !Z.density, "a shove knocks one over")
	Z.forceMove(locate(T.x + 1, T.y, 1))
	H.a_intent = I_HARM
	for (var/n in 1 to 20)
		if (QDELETED(Z))
			break
		Z.attack_hand(H)
		sleep(1)
	var/obj/structure/outbreak_body/B = locate() in locate(T.x + 1, T.y, 1)
	check(QDELETED(Z) && B && B.overlays.len > 5, "stamping on it finishes it and leaves a body")
	B.searched = TRUE
	new /obj/item/weapon/crowbar(B)

	// Numbers turn into walkers around somebody and back.
	var/before
	H.forceMove(O.starting_place())
	streamed_ground.extra_visitors = list(H)
	settle()
	D.still = FALSE
	before = number_of_dead()
	run_dead(150)
	say("[D.walkers.len] came out around someone in town in 15 seconds")
	check(D.walkers.len > 3, "the dead of a town stand around whoever is there")
	for (var/mob/living/human/other in D.people)
		check(other == H, "nobody else is about")
	check(number_of_dead() == before - D.killed + 1, "none came out of nothing ([number_of_dead()], [before] before, [D.killed] killed)")
	D.still = TRUE
	before = number_of_dead()
	H.forceMove(T)
	streamed_ground.extra_visitors = list(H)
	settle()
	D.work()
	check(!D.walkers.len && number_of_dead() == before, "and they are a number again when nobody is near ([D.walkers.len] left)")
	empty(600)
	check(streamed_ground.squares.len == 1, "their ground unloads but for the square the person is on ([streamed_ground.status()])")

	// The infection.
	streamed_ground.extra_visitors = list(H)
	settle()
	B = locate() in locate(T.x + 1, T.y, 1)
	check(B && B.overlays.len > 5 && (locate(/obj/item/weapon/crowbar) in B), "a body is still there when its ground comes back, with what it held")
	H.rejuvenate()
	H.outbreak_infected = null
	H.outbreak_infect("bite")
	check(!isnull(H.outbreak_infected), "a bite infects")
	check(O.write_person("probetwo") && read_infection("probetwo") == H.outbreak_infected, "the infection is written down with the person")
	H.outbreak_infected = ground_minute() - GROUND_DAY_MINUTES * 1.6
	D.look_for_people()
	O.work_infection()
	check(H.stat != DEAD && H.outbreak_stage == 2, "it takes its time (stage [H.outbreak_stage])")
	H.outbreak_infected = ground_minute() - GROUND_DAY_MINUTES * 3.1
	O.work_infection()
	check(H.stat == DEAD && O.rising.len == 1, "after three days it kills")
	var/name = H.real_name
	O.watch_people()
	O.rising[H] = world.time
	O.work_infection()
	Z = D.walkers.len ? D.walkers[1] : null
	check(QDELETED(H) && Z && Z.once && Z.name == name && (locate(/obj/item/weapon/storage) in Z), "and they get up with what they carried")
	streamed_ground.extra_visitors = list()
	D.work()
	check(!D.walkers.len && D.risen.len == 1, "someone who rose is remembered")
	var/list/kept = json_decode(json_encode(D.record()))
	var/datum/outbreak_dead/again = new(O)
	again.read(kept)
	check(again.risen.len == 1 && again.killed == D.killed && again.moved.len == D.moved.len, "the dead are written down with the world")
	H = survivor("probethree", locate(T.x - 8, T.y, 1))
	streamed_ground.extra_visitors = list(H)
	settle()
	H.forceMove(locate(T.x - 20, T.y, 1))
	D.look_for_people()
	D.bring_risen()
	Z = D.walkers.len ? D.walkers[1] : null
	check(Z && Z.name == name && (locate(/obj/item/weapon/storage) in Z), "and is there again when somebody comes")

/datum/outbreak_probe/proc/read_infection(key)
	return outbreak().read_record(outbreak().person_file(key))?["infected"]

/// Twenty people about town with 60 and then 200 of the dead on their feet (by name only).
/datum/outbreak_probe/proc/crowd()
	var/datum/outbreak/O = outbreak()
	var/datum/outbreak_dead/D = O.dead
	D.still = TRUE
	var/turf/T = O.starting_place()
	streamed_ground.extra_visitors = list(T)
	settle()
	var/list/free = list()
	for (var/turf/near in range(24, T))
		if (!O.turf_blocked(near))
			free += near
	free = shuffle(free)
	for (var/n in 1 to 20)
		var/mob/living/human/H = survivor("crowd[ascii2text(96 + n)]", free[n])
		H.status_flags |= GODMODE
	for (var/many in list(0, 60, 200))
		while (D.walkers.len < many)
			walker(pick(free), pick(cardinal))
		D.look_for_people()
		var/ticks = 0
		var/spent = 0
		var/most = 0
		var/next = 0
		var/began = world.timeofday
		var/until = world.time + 200
		while (world.time < until)
			var/start = TICK_USAGE_REAL
			if (world.time >= next)
				next = world.time + 10
				D.work()
			D.step_all()
			var/took = TICK_USAGE_REAL - start
			spent += took
			most = max(most, took)
			ticks++
			if (prob(5))
				for (var/mob/living/human/H as anything in D.people)
					step(H, pick(cardinal))
			sleep(world.tick_lag)
		say("[D.walkers.len] of the dead, [D.people.len] people: [round(spent / ticks, 0.1)]% of a tick, at most [round(most)]%, 20 seconds took [round((world.timeofday - began) / 10, 0.1)]")
		check(D.walkers.len == many, "all are on their feet")

/// Makes it as light as level, from 0 to 1.
/datum/outbreak_probe/proc/daylight(level)
	time_of_day2luminosity[time_of_day] = level
	daylight_level_key = null

// ---------------------------------------------------------------- loot and homes

/// Returns list(building, x, y) of the first building in town C that ok_kind and marks fit, x and y its first tile, or null.
/datum/outbreak_probe/proc/find_building(datum/outbreak_cell/C, kind, marks)
	var/datum/ground_source/outbreak/county = streamed_ground.source
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (county.district_at(C, column, row) == "country")
				continue
			var/datum/zombie_city_generator/G = county.block_plan(C, column, row)
			for (var/datum/zombie_city_building/D in G.layout.buildings)
				if ((!kind || D.kind == kind) && (D.marks & marks) == marks)
					return list(D, C.columns[column][1] + C.columns[column][2] + D.x1 - 1, C.rows[row][1] + C.rows[row][2] + D.y1 - 1)
	return null

/// Loads the ground around building found and returns the first thing of type in its outer walls.
/datum/outbreak_probe/proc/in_walls(list/found, type)
	var/datum/zombie_city_building/D = found[1]
	streamed_ground.extra_visitors = list(locate(found[2] + round((D.x2 - D.x1) / 2), found[3] + round((D.y2 - D.y1) / 2), 1))
	settle()
	for (var/x in found[2] to found[2] + D.x2 - D.x1)
		for (var/y in found[3] to found[3] + D.y2 - D.y1)
			if (x != found[2] && x != found[2] + D.x2 - D.x1 && y != found[3] && y != found[3] + D.y2 - D.y1)
				continue
			var/thing = locate(type) in locate(x, y, 1)
			if (thing)
				return thing
	return null

/datum/outbreak_probe/proc/home()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]

	// What stands in town.
	var/list/kinds = list()
	var/list/marks = list()
	var/bodies = 0
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (county.district_at(C, column, row) == "country")
				continue
			var/datum/zombie_city_generator/G = county.block_plan(C, column, row)
			for (var/prop in G.props)
				bodies += prop == /obj/structure/outbreak_body
			for (var/datum/zombie_city_building/D in G.layout.buildings)
				kinds[D.kind]++
				for (var/list/mark in list(list("locked", OUTBREAK_LOCKED), list("alarmed", OUTBREAK_ALARMED), list("held", OUTBREAK_HELD)))
					if (D.marks & mark[2])
						marks[mark[1]]++
			sleep(world.tick_lag)
	say("[C.name]: [json_encode(kinds)]; [json_encode(marks)]; [bodies] bodies")
	for (var/kind in list("house", "grocery", "pharmacy", "clothes", "diner", "hardware_store", "books", "firestation", "church", "storage"))
		check(kinds[kind], "a town has a [kind]")
	check(marks["locked"] > 10 && marks["alarmed"] && marks["held"], "some houses are locked, alarmed or held by survivors")

	// Locked doors and their keys.
	var/list/found = find_building(C, "house", OUTBREAK_LOCKED)
	var/obj/structure/simple_door/door = in_walls(found, /obj/structure/simple_door)
	var/datum/lock/L = host_lock(door)
	check(L?.locked && L.blocks(), "a locked house has a locked front door")
	var/mob/living/human/H = survivor("probehome", get_turf(door))
	if (L)
		var/fits = FALSE
		for (var/n in 1 to 60)
			var/obj/item/weapon/key/K = county.key_near(door.x, door.y, H)
			if (K && L.matching_key(K))
				fits = TRUE
			qdel(K)
		check(fits, "somebody near it had the key")
	check(!print_changed(), "locks and boards are as they were made")

	// A house survivors held.
	found = find_building(C, "house", OUTBREAK_HELD)
	var/obj/structure/boards/nailed = in_walls(found, /obj/structure/boards)
	check(nailed && nailed.count >= 2, "a house survivors held is boarded up")
	check(!print_changed(), "and is as it was made")

	// Every kind of loot can be made.
	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 14)
	daylight(1)
	var/list/tables = outbreak_loot_tables()
	for (var/table in tables)
		for (var/path in tables[table])
			var/obj/item/I = new path(T)
			check(istype(I) && !QDELETED(I) && I.loc == T, "[path] in [table] is a thing somebody can find")
			qdel(I)
		var/obj/structure/closet/crate/K = new(T)
		outbreak_roll_loot(K, table, 3)
		qdel(K)
		sleep(world.tick_lag)
	for (var/obj/O2 in T) // any storey
		qdel(O2)

	// Boarding up.
	H.forceMove(T)
	streamed_ground.extra_visitors = list(H)
	settle()
	H.rejuvenate()
	var/turf/side = locate(T.x + 1, T.y, 1)
	new /obj/structure/window/classic/metal(side)
	var/obj/structure/window/pane = locate() in side
	for (var/obj/item/I in list(H.l_hand, H.r_hand))
		H.drop_from_inventory(I)
	var/obj/item/weapon/hammer/hammer = new(H)
	var/obj/item/stack/material/wood/planks = new(H, 10)
	H.put_in_active_hand(hammer)
	H.put_in_inactive_hand(planks)
	H.a_intent = I_HELP
	for (var/n in 1 to 5)
		pane.attackby(hammer, H)
	nailed = boards_over(side)
	check(nailed && nailed.count == 4 && nailed.opacity && planks.amount == 6, "four boards go over a window ([nailed?.count], [planks.amount] left)")
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(T.x + 2, T.y, 1), WEST)
	check(Z.in_the_way(side) == nailed, "the dead have to get through the boards first")
	for (var/n in 1 to 5)
		nailed.batter(30)
	check(nailed.count == 2 && !nailed.opacity, "boards give one at a time ([nailed.count] left)")
	qdel(Z)
	// It is there again after a while away.
	streamed_ground.extra_visitors = list()
	H.forceMove(O.starting_place())
	streamed_ground.extra_visitors = list(H)
	settle()
	streamed_ground.extra_visitors = list()
	var/turf/far = H.loc
	H.forceMove(T)
	streamed_ground.extra_visitors = list(H)
	settle()
	nailed = boards_over(side)
	check(nailed && nailed.count == 2 && nailed.of == "wood", "boards stay when the ground goes and comes back")
	var/obj/item/weapon/crowbar/bar = new(H)
	H.drop_from_inventory(hammer)
	H.put_in_active_hand(bar)
	nailed.attackby(bar, H)
	nailed.attackby(bar, H)
	check(!boards_over(side), "a crowbar takes them off")
	var/obj/structure/simple_door/key_door/anyone/singledoor/housedoor/own = new(locate(T.x, T.y + 1, 1))
	new /obj/structure/boards(own.loc, 1)
	check(!own.canOpen(H), "a boarded door does not open")

	// Broken glass.
	pane = locate() in side
	pane.shatter()
	var/obj/structure/window_frame/frame = locate() in side
	check(frame?.jagged, "a broken window leaves glass in its frame")
	H.rejuvenate()
	for (var/n in 1 to 30)
		frame.cut_climber(H)
	check(H.getBruteLoss() > 0, "which cuts whoever climbs through")
	H.a_intent = I_HELP
	frame.attackby(bar, H)
	check(!frame.jagged, "until it is knocked out")

	// An alarm.
	found = null
	for (var/kind in list("house", "guns", "grocery", "clothes"))
		found = found || find_building(C, kind, OUTBREAK_ALARMED)
	var/obj/structure/window/wired = in_walls(found, /obj/structure/window)
	check(wired, "an alarmed building has a window")
	var/turf/at = get_turf(wired)
	wired.shatter()
	check(O.ringing.len == 1 && O.alarms_rung.len == 1, "breaking its window sets the alarm off")
	outbreak_breach(at)
	check(O.ringing.len == 1, "once")
	Z = walker(get_step(at, pick(cardinal)))
	O.ringing[1][2] = world.time + 100
	for (var/n in 1 to 5)
		O.work_alarms()
		sleep(10)
	check(Z.goal_until > world.time || get_dist(Z, at) <= 2, "it calls the dead")
	qdel(Z)

	// Maps.
	var/obj/item/weapon/cartography_map/town/M = outbreak_found_map(H)
	M.town_i = C.i
	M.town_j = C.j
	M.marked = TRUE
	M.unfold()
	check(M.chart && length(M.chart) <= 8192 && findtext(M.name, C.name) && length(M.chart_notes) >= 4, "a town map shows its town ([M.name], [length(M.chart)] cells, [length(M.chart_notes)] notes)")
	check(region_travel_generic_capture(M, 0, null, null, REGION_TRAVEL_ROOT_GROUND), "and can be written down")

	// The bodies.
	H.forceMove(T)
	streamed_ground.extra_visitors = list(H)
	settle()
	var/turf/here = locate(T.x - 3, T.y, 1)
	var/obj/structure/outbreak_body/B = new(here)
	B.from_before(county)
	check(B.overlays.len > 5, "somebody who died long ago has a body to look at")
	var/obj/item/weapon/reagent_containers/glass/bucket/bucket = new(H)
	bucket.reagents.add_reagent("gasoline", 20)
	B.attackby(bucket, H)
	check(B.doused && bucket.reagents.get_reagent_amount("gasoline") == 15, "fuel can be poured over it")
	B.burn_away()
	sleep(310)
	check(QDELETED(B), "and it burns away")
	B = new(here)
	var/obj/structure/religious/grave/hole = new(here)
	hole.open = TRUE
	var/obj/item/weapon/material/shovel/spade = new(H)
	H.drop_from_inventory(bar)
	H.forceMove(locate(T.x - 2, T.y, 1))
	H.put_in_active_hand(spade)
	hole.attackby(spade, H)
	check(QDELETED(B) && !hole.open, "or it can be buried")
	for (var/n in 1 to 9)
		B = new(locate(T.x - 3 + n % 3, T.y - 2 + round(n / 3), 1))
		B.fell = ground_minute() - 100
	H.rejuvenate()
	O.dead.look_for_people()
	for (var/n in 1 to 4)
		O.next_foul = 0
		O.work_foul_air()
	check(H.getToxLoss() > 0, "living among bodies makes people ill")
	H.rejuvenate()
	H.equip_to_slot_or_del(new /obj/item/clothing/mask/gas(H), slot_wear_mask)
	O.next_foul = 0
	O.work_foul_air()
	check(!H.getToxLoss(), "unless they wear a gas mask")
	check(far, "there was somewhere to go")
