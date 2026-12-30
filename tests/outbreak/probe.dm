// Outbreak probe (tests/outbreak/run.py): the whole game on the mode's own
// map, grown to its full size or to the size in world.params.
/obj/map_metadata/nomads/outbreak/New()
	..()
	streamed_width = text2num(world.params["width"]) || streamed_width
	streamed_height = text2num(world.params["height"]) || streamed_height

/// --params seed=N makes the county of an earlier run again.
/datum/streamed_ground/read_map_record(source_path)
	. = ..()
	seed = text2num(world.params["seed"]) || seed

var/global/datum/outbreak_probe/outbreak_probe = new

/datum/outbreak_probe
	var/checks = 0
	var/list/failures = list()

/datum/outbreak_probe/New()
	if (world.params["part"] == "one_day")
		// What an earlier round left behind.
		text2file("{}", "map_saves/ground_scenario/old.json")
		text2file("{}", "map_saves/outbreak_scenario/people/old.json")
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
	say("ready [streamed_ground.width]x[streamed_ground.height] (grid [world.maxx]x[world.maxy]), seed [num2text(streamed_ground.seed, 9)]")
	try
		call(src, world.params["part"] || "county")()
	catch (var/exception/E)
		failures += "[E.name] ([E.file]:[E.line]) [E.desc]"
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
	var/list/held = list()
	while (world.time < until && length(streamed_ground.squares))
		for (var/key in streamed_ground.squares)
			var/datum/ground_square/S = streamed_ground.squares[key]
			if (S.held && !held["[key] [S.held]"])
				held["[key] [S.held]"] = TRUE
				say("[key] is held by [S.held]")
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
		record = record || tile_record(T, TRUE)
		print_texts[.] = "[text] [json_encode(record["v"])] [json_encode(record["f"])]"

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
	var/want_w = text2num(world.params["width"]) || (OUTBREAK_CELL * OUTBREAK_CELLS_X)
	var/want_h = text2num(world.params["height"]) || (OUTBREAK_CELL * OUTBREAK_CELLS_Y)
	check(streamed_ground.width == want_w && streamed_ground.height == want_h, "county matches configured rectangular dimensions ([streamed_ground.width]x[streamed_ground.height])")
	check(world.maxx == min(streamed_ground.width, GROUND_GRID_MIN) && world.maxy == min(streamed_ground.height, GROUND_GRID_MIN), "empty county starts at minimal [GROUND_GRID_MIN]x[GROUND_GRID_MIN] grid ([world.maxx]x[world.maxy])")
	var/mid_x = round((county.cells_x - 1) / 2)
	var/mid_y = round((county.cells_y - 1) / 2)
	var/datum/outbreak_cell/C = county.cell_at(mid_x, mid_y)
	check(C.kind == "town" && C.columns.len > 6 && C.rows.len > 6, "the middle of the county is a town")
	var/list/kinds = list()
	var/list/names = list()
	for (var/i in 0 to county.cells_x - 1)
		for (var/j in 0 to county.cells_y - 1)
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
		draw(county, mid_x * OUTBREAK_CELL / GROUND_SQUARE, mid_y * OUTBREAK_CELL / GROUND_SQUARE, OUTBREAK_CELL / GROUND_SQUARE, OUTBREAK_CELL / GROUND_SQUARE, "cell.txt")

	// A person can be put into it.
	var/list/kinds_seen = list()
	for (var/attempt in 1 to 10)
		var/turf/T = outbreak().starting_place()
		if (world.params["start_x"])
			T = streamed_ground.turf_at(text2num(world.params["start_x"]), text2num(world.params["start_y"]))
		check(T && !T.density, "someone new gets a place in a house")
		if (!T)
			continue
		var/twx = streamed_ground.world_x(T)
		var/twy = streamed_ground.world_y(T)
		streamed_ground.extra_visitors = list(T)
		check(settle(), "the ground around them loads")
		T = streamed_ground.turf_at(twx, twy, FALSE)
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
		if (!out)
			var/list/stops = list()
			for (var/y = T.y + 12, y >= T.y - 12, y--)
				var/line = ""
				for (var/x in T.x - 14 to T.x + 14)
					var/turf/at = locate(x, y, T.z)
					var/letter = istype(get_area(at), /area/caribbean/outbreak/indoors) ? "." : " "
					if (at.density)
						letter = "#"
					else
						for (var/obj/O in at) // any storey
							if (istype(O, /obj/structure/simple_door))
								letter = "+"
							else if (O.density)
								letter = "o"
								if (get_dist(at, T) < 10)
									stops["[O.type]"]++
					line += at == T ? "@" : (letter == "." && !(at in queue) ? "?" : letter)
				say(line)
			say(json_encode(stops))
		for (var/obj/structure/closet/K in range(12, T))
			if (K.ground_stock)
				kinds_seen["stocked"] = (kinds_seen["stocked"] || 0) + 1
			if (K.ground_unstocked)
				kinds_seen["deferred"] = (kinds_seen["deferred"] || 0) + 1
			if (K.contents.len)
				kinds_seen["full"] = (kinds_seen["full"] || 0) + 1
	say("containers near the starts: [json_encode(kinds_seen)]")
	check(kinds_seen["stocked"] + kinds_seen["full"] > 5, "houses have stocked cupboards")
	check(kinds_seen["deferred"] > 0, "cupboards defer item creation until interacted with")

	check(!print_changed(), "ground people only walked by stays as it was made")
	// Untouched ground writes nothing.
	if (streamed_ground.width >= OUTBREAK_CELL * OUTBREAK_CELLS_X)
		check(world.maxx < streamed_ground.width && world.maxy < streamed_ground.height, "middle-town spawns grow only the needed physical grid ([world.maxx]x[world.maxy])")
	check(empty(), "all of it unloads")
	check(streamed_ground.written <= 6, "hardly any of it is written down ([streamed_ground.written])")
	check(streamed_ground.shrink_grid(TRUE) && world.maxx == min(streamed_ground.width, GROUND_GRID_MIN) && world.maxy == min(streamed_ground.height, GROUND_GRID_MIN) && !streamed_ground.spare_roofs.len && !streamed_ground.spare_trees.len && !weather_air, "idle county shrinks back to [GROUND_GRID_MIN]x[GROUND_GRID_MIN] and releases pools ([world.maxx]x[world.maxy])")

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
			say("changed: [T.type], was [G.print_text(S.prints["[index]"])], is [G.print_text(G.tile_print(T, record))][T.type == G.source.turf_path(G.world_x(T), G.world_y(T)) ? "" : ", made as [G.source.turf_path(G.world_x(T), G.world_y(T))]"]")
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
			else if (T.type != G.source.turf_path(G.world_x(T), G.world_y(T)))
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
/datum/outbreak_probe/proc/survivor(key, turf/T, occupation = null, list/traits = null)
	var/mob/living/human/H = new(T)
	var/datum/job/civilian/civnomad/survivor/J = job_master.GetJob("Survivor")
	H.original_job = J
	J.equip(H, key)
	if (occupation)
		H.outbreak_become(occupation, traits || list())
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
	check(back && streamed_ground.world_x(back) == record["x"] && streamed_ground.world_y(back) == record["y"] && back.real_name == name, "they wake as themselves where they left")
	if (back)
		check(abs(back.nutrition - 321) < 5, "as hungry as they were ([back.nutrition])")
		var/obj/item/weapon/storage/bag = back.back
		check(istype(bag) && (locate(/obj/item/weapon/crowbar) in bag), "with what they carried")
		O.present["probeone"] = back
		O.last_there["probeone"] = world.time
		O.last_written["probeone"] = world.time
		// A wall where they stood does not trap them.
		O.put_away("probeone")
		var/turf/wall = streamed_ground.turf_at(record["x"], record["y"])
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
	if (streamed_ground?.sidecar_open)
		var/list/dumped = streamed_ground.sidecar_dead_deltas_dump()
		for (var/key in dumped)
			. += dumped[key]
	for (var/key in D.moved)
		. += D.moved[key]

/datum/outbreak_probe/proc/bitten(mob/living/human/H)
	return !isnull(H.outbreak_infected) || H.getBruteLoss() > 0

/// Returns a stretch of open country, at least 24 tiles each way from its middle.
/datum/outbreak_probe/proc/open_ground()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	for (var/attempt in 1 to 400)
		var/x = rand(100, streamed_ground.width - 100)
		var/y = rand(100, streamed_ground.height - 100)
		var/fits = TRUE
		for (var/dx in -30 to 30 step 15)
			for (var/dy in -30 to 30 step 15)
				if (county.place_at(x + dx, y + dy) != "country")
					fits = FALSE
		if (!fits)
			continue
		streamed_ground.require(x, y)
		var/turf/T = streamed_ground.turf_at(x, y, FALSE)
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

/// Lets Z move its limbs as if a player watched it.
/datum/outbreak_probe/proc/watch(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	Z.body_motion_watch_checked = INFINITY
	Z.body_motion_watch_cached = TRUE
	Z.limbs_seen_checked = INFINITY
	Z.limbs_seen_cached = TRUE
	return Z

/// What the dead look like, how they move, and that they walk together.
/datum/outbreak_probe/proc/limbs()
	var/datum/outbreak/O = outbreak()
	var/datum/outbreak_dead/D = O.dead
	var/datum/ground_source/outbreak/county = streamed_ground.source
	D.still = TRUE
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 20)

	// Looks: every picture exists, and the same person looks the same again.
	var/list/lost = list()
	var/list/seen = list()
	for (var/n in 1 to 48)
		for (var/place in list("residential", "downtown", "country", "hospital", "industrial", "police"))
			var/list/clothes = county.outfit_for(place, n)
			if (jointext(clothes, ";") != jointext(county.outfit_for(place, n), ";"))
				lost += "look [n] changes its clothes in [place]"
			var/datum/outbreak_look/L = outbreak_look(n)
			var/list/drawn = outbreak_worn(clothes) + outbreak_skin(L.build, outbreak_body_parts(), L.face, 0.5) + outbreak_head(L.face, 0.5)
			for (var/image/I as anything in drawn)
				if (I.icon_state && !(I.icon_state in icon_states(I.icon)))
					lost |= "[I.icon] has no [I.icon_state]"
			if (place == "residential")
				seen |= "[L.build] [L.face] [jointext(clothes, ";")]"
	check(!lost.len, "every look has its pictures ([jointext(lost, ", ")])")
	check(seen.len >= 40, "and few on a street look the same ([seen.len] of 48)")

	// Walking.
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = watch(walker(open, EAST))
	step(Z, EAST)
	var/obj/effect/limb_rig/person/walker/R = Z.limb_rig
	check(istype(R) && R.gait == Z.limb_gait() && findtext(R.gait, "shamble"), "one that wanders shambles ([R?.gait])")
	var/mob/living/human/H = survivor("probelimbs", locate(open.x + 6, open.y, 1))
	Z.notice(H)
	sleep(2)
	step(Z, EAST)
	check(findtext(R?.gait, "stalk"), "one after somebody has its arms out ([R?.gait])")
	Z.pace = 3
	step(Z, EAST)
	check(R?.gait == "dead run", "and a fast one runs ([R?.gait])")
	Z.pace = 6
	var/list/acts = list("dead miss", "dead claw", "dead bite", "dead hold", "dead pound", "dead swipe", "dead sway", "dead twitch", "dead sniff")
	var/list/unmoved = list()
	for (var/act in acts)
		for (var/way in cardinal)
			if (!length(limb_act_moves(act, way, FALSE)))
				unmoved += "[act] [way]"
	check(!unmoved.len, "every act has its moves ([jointext(unmoved, ", ")])")

	// Blows.
	Z.forceMove(get_step(H, WEST))
	Z.dir = EAST
	Z.maul(H)
	check(R.acting, "a blow moves its arms")
	sleep(20)
	Z.lose()
	Z.beat(new /obj/structure/closet(get_step(Z, NORTH)))
	R = Z.limb_rig // resting, it may have put its limbs away
	check(R?.acting, "and so does beating on something in its way")
	sleep(20)

	// Down and up.
	Z.lose()
	Z.set_pose(WALKER_DOWN, 10)
	R = Z.limb_rig
	check(R?.mode == LIMBS_ONCE && !Z.density, "a fall is shown")
	sleep(8)
	var/matrix/lies = Z.transform
	check(round(abs(lies.b)) == 1, "and ends on the ground")
	Z.set_pose(WALKER_STANDING)
	sleep(12)
	var/matrix/stands = Z.transform
	check(round(stands.a, 0.01) == 1 && !stands.b && Z.density, "getting up ends on its feet ([stands.a], [stands.b])")

	// A meal.
	var/mob/living/human/meal = survivor("probemeal", get_step(Z, NORTH))
	meal.death()
	Z.feed_on(meal)
	sleep(5)
	R = Z.limb_rig
	check(R?.mode == LIMBS_ONCE, "it kneels over a body")
	Z.notice(H)
	sleep(20)
	check(Z.limb_rig?.mode != LIMBS_ONCE || Z.limb_rig.arms_busy(), "and gets up for the living")
	Z.lose()

	// One that crawls goes head first.
	var/mob/living/simple_animal/hostile/human/zombie/walker/crawler = watch(new /mob/living/simple_animal/hostile/human/zombie/walker(locate(open.x - 5, open.y + 5, 1)))
	crawler.pose = WALKER_CRAWLING
	crawler.take_look(4)
	crawler.draw_pose()
	step(crawler, WEST)
	var/obj/effect/limb_rig/person/walker/C = crawler.limb_rig
	var/matrix/along = crawler.transform
	check(C?.gait == "drag" && along.b < 0, "one that crawls west drags itself with its head to the west ([C?.gait], [along.b])")
	step(crawler, EAST)
	along = crawler.transform
	check(along.b > 0, "and to the east going east")
	check(!("l_leg_s" in crawler.bodyparts) && ("r_leg_s" in crawler.bodyparts), "and lacks a leg")
	qdel(crawler)

	// A body keeps the looks of who fell.
	var/face = Z.face
	var/clothes = jointext(Z.outfit, ";")
	var/turf/fell_at = Z.loc
	Z.death()
	var/obj/structure/outbreak_body/B = locate() in fell_at
	check(B && B.face == face && B.outfit == clothes && B.overlays.len, "a body keeps the hair, skin and clothes it had")
	check(QDELETED(Z) && QDELETED(R), "and nothing is left of the limbs")

	// Hordes.
	H.forceMove(locate(open.x - 14, open.y - 14, 1))
	var/list/group = list()
	for (var/n in 1 to 9)
		var/mob/living/simple_animal/hostile/human/zombie/walker/one = walker(locate(open.x - 8 + n % 3 * 2, open.y + round(n / 3) * 2 - 3, 1))
		one.pace = pick(6, 7, 8, 9)
		one.next_look = INFINITY
		group += one
	var/went = D.set_out(open, list(1, 0))
	check(went >= 8, "the idle dead set out together ([went] of 9)")
	run_dead(150)
	var/moved = 0
	var/list/xs = list()
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/one as anything in group)
		if (QDELETED(one))
			continue
		moved += one.x - (open.x - 6)
		xs += one.x
	check(moved / group.len > 6, "they get somewhere ([round(moved / group.len, 0.1)] tiles in 15 s)")
	check(max(xs) - min(xs) <= 9, "and stay together ([max(xs) - min(xs)] tiles from first to last)")
	for (var/one in group)
		qdel(one)
	qdel(H)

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
	check(!county.dead_in(-1, 3) && !county.dead_in(streamed_ground.width / GROUND_SQUARE, 3), "there are none off the map")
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
	if (Z)
		Z.prey = null
		Z.npc_tile_step_at = world.time
		Z.npc_tile_step_interval = 8
		Z.next_act = world.time + 8
		for (var/n in 1 to 20)
			Z.hear(locate(Z.x + 5, Z.y, 1), 20)
		check(Z.next_act == world.time + 8, "a noise doesn't cut its step short")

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
	streamed_ground.extra_visitors = list(streamed_ground.turf_at(found[2] + round((D.x2 - D.x1) / 2), found[3] + round((D.y2 - D.y1) / 2)))
	settle()
	for (var/x in found[2] to found[2] + D.x2 - D.x1)
		for (var/y in found[3] to found[3] + D.y2 - D.y1)
			if (x != found[2] && x != found[2] + D.x2 - D.x1 && y != found[3] && y != found[3] + D.y2 - D.y1)
				continue
			var/thing = locate(type) in streamed_ground.turf_at(x, y, FALSE)
			if (thing)
				return thing
	return null

/// Every door inside building D of plan G stands in its wall, and every room can be walked to from the front door.
/datum/outbreak_probe/proc/inside_doors(datum/zombie_city_generator/G, datum/zombie_city_building/D)
	var/list/queue = list()
	for (var/y in D.y1 to D.y2)
		for (var/x in D.x1 to D.x2)
			var/code = G.cell(x, y)
			if (y == (D.facing == NORTH ? D.y2 : D.y1) && G.is_door(code))
				queue += G.index(x, y)
			if (code != ZC_DOOR_INNER)
				continue
			var/row = !G.passable(G.cell(x - 1, y)) && !G.passable(G.cell(x + 1, y))
			var/column = !G.passable(G.cell(x, y - 1)) && !G.passable(G.cell(x, y + 1))
			if (row == column)
				check(FALSE, "the door at [x],[y] in a [D.kind] [row ? "is walled in" : "stands on its own"]")
	var/list/seen = list()
	for (var/i in queue)
		seen["[i]"] = TRUE
	for (var/n = 1, n <= queue.len, n++)
		var/x = (queue[n] - 1) % G.w + 1
		var/y = round((queue[n] - 1) / G.w) + 1
		for (var/list/step in list(list(1, 0), list(-1, 0), list(0, 1), list(0, -1)))
			var/nx = x + step[1]
			var/ny = y + step[2]
			if (nx < D.x1 || nx > D.x2 || ny < D.y1 || ny > D.y2)
				continue
			var/i = G.index(nx, ny)
			if (seen["[i]"] || G.blocked[i] || !G.passable(G.cells[i]))
				continue
			seen["[i]"] = TRUE
			queue += i
	for (var/datum/zombie_city_room/R in D.rooms)
		if (R.level != 1)
			continue
		var/reached = FALSE
		for (var/x in R.x1 to R.x2)
			for (var/y in R.y1 to R.y2)
				reached ||= seen["[G.index(x, y)]"]
		check(reached, "one can walk to the [R.kind] of a [D.kind]")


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
				inside_doors(G, D)
				for (var/list/mark in list(list("locked", OUTBREAK_LOCKED), list("alarmed", OUTBREAK_ALARMED), list("held", OUTBREAK_HELD)))
					if (D.marks & mark[2])
						marks[mark[1]]++
			sleep(world.tick_lag)
	say("[C.name]: [json_encode(kinds)]; [json_encode(marks)]; [bodies] bodies")
	// A small town may do without one of them.
	for (var/datum/outbreak_cell/other in county.middle_towns(3) - C)
		for (var/column in 1 to other.columns.len - 1)
			for (var/row in 1 to other.rows.len - 1)
				if (county.district_at(other, column, row) != "country")
					for (var/datum/zombie_city_building/D in county.block_plan(other, column, row).layout.buildings)
						kinds[D.kind]++
			sleep(world.tick_lag)
	for (var/kind in list("house", "grocery", "pharmacy", "clothes", "diner", "hardware_store", "books", "firestation", "church", "storage"))
		check(kinds[kind], "the towns have a [kind]")
	check(marks["locked"] > 10 && marks["alarmed"] && marks["held"], "some houses are locked, alarmed or held by survivors")

	// Locked doors and their keys.
	var/list/found = find_building(C, "house", OUTBREAK_LOCKED)
	var/obj/structure/simple_door/door = in_walls(found, /obj/structure/simple_door)
	var/datum/lock/L = host_lock(door)
	check(L?.locked && L.blocks(), "a locked house has a locked front door")
	var/mob/living/human/H = survivor("probehome", get_turf(door))
	if (L)
		var/fits = FALSE
		var/dwx = streamed_ground.world_x(door)
		var/dwy = streamed_ground.world_y(door)
		for (var/n in 1 to 300)
			var/obj/item/weapon/key/K = county.key_near(dwx, dwy, H)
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
	check(!(locate(/obj/item/weapon/material/shard) in side) && (locate(/obj/item/weapon/material/shard) in range(1, side)), "the glass falls beside the wall and not into it")
	var/obj/structure/window_frame/frame = locate() in side
	check(frame?.jagged, "a broken window leaves glass in its frame")
	H.rejuvenate()
	for (var/n in 1 to 30)
		frame.cut_climber(H)
	check(H.getBruteLoss() > 0, "which cuts whoever climbs through")
	H.rejuvenate() // so many cuts can make them drop the crowbar
	if (H.get_active_hand() != bar)
		H.put_in_active_hand(bar)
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
	var/list/drawn = icon_states(B.icon)
	for (var/part in splittext(B.limbs_left, ";"))
		check(part in drawn, "and its [part] has a picture")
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

// ---------------------------------------------------------------- survivors

/// Lets seconds of life pass for H at once.
/datum/outbreak_probe/proc/live(mob/living/human/H, seconds)
	for (var/n in 1 to seconds)
		H.outbreak_feel()

/datum/outbreak_probe/proc/survivors()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE

	// The tables.
	var/list/works = outbreak_occupations()
	var/list/traits = outbreak_traits()
	for (var/name in works)
		var/list/work = works[name]
		for (var/skill in work["skills"])
			check(outbreak_skills()[skill], "[name] knows a real skill ([skill])")
		for (var/trait in work["traits"])
			check(traits[trait], "[name] has a real trait ([trait])")
		for (var/node in work["knows"])
			check(valid_recipe_node_id(node), "[name] knows a real node ([node])")
	for (var/name in traits)
		var/list/trait = traits[name]
		if (length(trait) >= 3)
			for (var/other in trait[3])
				check(traits[other], "[name] excludes a real trait ([other])")
		if (length(trait) >= 4)
			for (var/skill in trait[4])
				check(outbreak_skills()[skill], "[name] changes a real skill ([skill])")
	for (var/title in outbreak_recipe_books())
		var/node = outbreak_recipe_books()[title][1]
		check(!node || valid_recipe_node_id(node), "[title] teaches a real node ([node])")
	check(outbreak_points("Out of work", list()) == 8, "someone out of work has 8 points")
	check(outbreak_choice_problem("Soldier on leave", list()) && !outbreak_choice_problem("Soldier on leave", list("Smoker", "Weak")), "a costly trade needs bad traits to pay for it")
	check(outbreak_choice_problem("Out of work", list("Strong", "Weak")), "nobody is strong and weak")
	check(outbreak_choice_problem("Out of work", list("Used to death")), "an earned trait cannot be chosen")

	// The sheet of the lobby.
	var/datum/outbreak_choice/choice = O.choice_of("probechoice")
	var/list/shown = choice.sheet_data()
	check(length(shown["works"]) == works.len, "the sheet lists every occupation ([length(shown["works"])])")
	var/good = 0
	var/bad = 0
	for (var/list/trait in shown["traits"])
		if (trait["points"] < 0)
			good++
		else
			bad++
	check(good >= 15 && bad >= 15, "the sheet lists the good and the bad traits ([good], [bad])")
	check(length(shown["rules"]["rows"]) && shown["points"] == 8 && !shown["problem"], "the sheet has the rules and the points")
	choice.occupation = "Security guard"
	choice.traits = list("Clumsy")
	for (var/list/trait in choice.sheet_data()["traits"])
		switch (trait["name"])
			if ("Clumsy")
				check(trait["taken"] && !trait["refused"], "a trait taken is marked")
			if ("Light on their feet")
				check(trait["refused"] && !trait["taken"], "a trait that clashes says why")
			if ("Light sleeper")
				check(trait["fixed"] && !trait["refused"], "a trait of the occupation is marked")
	choice.occupation = "Police officer"
	choice.traits = list("Smoker", "Easily bored")
	var/datum/outbreak_choice/taken = O.taken_choice("probechoice")
	check(taken == choice && !O.choices["probechoice"], "a finished choice is taken once")

	// Where they start.
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	for (var/list/pair in list(list("police"), list("garage"), list("medical"), list("fire"), list("clothes", "laundry"), list("farm"), list("diner", "grocery")))
		var/list/spot = null
		for (var/datum/outbreak_cell/town in county.middle_towns(3))
			spot = spot || county.work_spot(town, pair)
		check(spot, "there is a place to start for [jointext(pair, " or ")]")
	// Small towns have few shops.
	for (var/datum/outbreak_cell/town in county.middle_towns(3))
		if (town.columns.len * town.rows.len > C.columns.len * C.rows.len)
			C = town
	var/list/benches = list()
	var/screens = 0
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (county.district_at(C, column, row) == "country")
				continue
			var/datum/zombie_city_generator/G = county.block_plan(C, column, row)
			for (var/prop in G.props)
				if (ispath(prop, /obj/structure/gunbench) || ispath(prop, /obj/structure/component_workbench) || ispath(prop, /obj/structure/workshop_machine) || ispath(prop, /obj/structure/furnace/kiln) || (prop in list(/obj/structure/loom, /obj/structure/anvil)))
					benches["[prop]"]++
				screens += ispath(prop, /obj/structure/TV)
			sleep(world.tick_lag)
	say("benches [json_encode(benches)], [screens] televisions")
	check(benches.len >= 3 && screens > 10, "a town has benches and televisions")

	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 14)
	daylight(1)
	O.dead.look_for_people()

	// Every trade can be played.
	for (var/name in works)
		var/mob/living/human/one = survivor("probework", T, name)
		one.outbreak_outfit()
		var/list/work = works[name]
		for (var/skill in work["skills"])
			check(one.outbreak_level(skill) == work["skills"][skill], "[name]: [skill] [one.outbreak_level(skill)] of [work["skills"][skill]]")
		for (var/path in work["things"])
			check(one.outbreak_carries(path) || (locate(path) in T), "[name] has [path]")
		check(one.w_uniform && one.back, "[name] is dressed")
		var/list/sheet = one.survivor.sheet(one)
		check(sheet["occupation"] == name && length(sheet["skills"]) == 5 && length(sheet["clothes"]) >= 11, "[name] has a sheet")
		check(length(sheet["traits"]) == length(work["traits"]), "[name] has the traits of the work and no others")
		O.present -= "probework"
		qdel(one)
	for (var/obj/item/I in T)
		qdel(I)

	// Written down and read back.
	var/mob/living/human/H = survivor("probesheet", T, "Tailor", list("Smoker", "Clumsy", "Brave"))
	H.survivor.kills = 17
	H.survivor.books["mechanics1"] = 0.4
	H.survivor.stress = 33
	H.outbreak_practise("sneaking", 60)
	var/sneaking = H.outbreak_level("sneaking")
	check(sneaking >= 1, "practice raises a skill ([sneaking])")
	check(H.outbreak_knows("tailoring") && crafting_node_allowed(H, "tailoring"), "a tailor knows tailoring")
	check(!crafting_node_allowed(H, "mail_plate"), "but not armour")
	O.put_away("probesheet")
	sleep(5)
	var/mob/living/human/back = O.wake(O.away("probesheet"))
	check(back?.survivor, "someone put away is still a survivor")
	if (back)
		var/datum/outbreak_survivor/S = back.survivor
		check(S.occupation == "Tailor" && S.has("Smoker") && S.has("Brave") && S.kills == 17 && S.stress == 33 && S.books["mechanics1"] == 0.4, "with the same past")
		check(back.outbreak_level("tailoring") == 5 && back.outbreak_level("sneaking") == sneaking, "and the same skills")
		check(back.outbreak_knows("tailoring"), "and the same knowledge")
		qdel(back)

	// Panic.
	H = survivor("probefear", T)
	O.dead.look_for_people()
	live(H, 5)
	check(H.survivor.panic < 5, "alone in a field nobody panics")
	var/calm = H.outbreak_skill_share("pistol")
	var/list/walkers = list()
	for (var/n in 1 to 4)
		walkers += walker(locate(T.x + 2, T.y - 2 + n, T.z))
	live(H, 10)
	check(H.survivor.panic >= 60, "four of the dead two steps away are frightening ([H.survivor.panic])")
	check(H.outbreak_skill_share("pistol") < calm * 0.75, "and spoil the aim ([H.outbreak_skill_share("pistol")] of [calm])")
	check(H.outbreak_sleep_problem(), "nobody sleeps next to them")
	var/list/conditions = H.outbreak_conditions()
	check(length(conditions), "it shows on the screen")
	say("conditions: [json_encode(conditions)]")
	var/mob/living/human/brave = survivor("probebrave", T, "Soldier on leave")
	live(brave, 10)
	check(brave.survivor.panic < 5, "a soldier keeps their nerve ([brave.survivor.panic])")
	O.present -= "probebrave"
	qdel(brave)
	for (var/mob/M in walkers)
		O.dead.walkers -= M
		qdel(M)
	live(H, 60)
	check(H.survivor.panic < 5, "and calms down when they are gone")

	// Tired, and asleep.
	live(H, 3000)
	check(H.survivor.tired > 25 && H.survivor.tired < 45, "50 minutes awake tire somebody a little ([H.survivor.tired])")
	H.survivor.tired = 90
	live(H, 1)
	check(H.outbreak_drag() > 0.3 && H.outbreak_skill_share("strength") < 0.8, "somebody exhausted is slow and weak")
	new /obj/structure/bed/wood(T)
	var/obj/structure/tent/shelter = new(T) // in the open it takes longer
	H.sleeping = 50
	H.inducedSSD = TRUE
	H.survivor.dreamt = TRUE
	live(H, 200)
	check(H.inducedSSD, "they sleep on while tired")
	live(H, 150)
	check(!H.inducedSSD && H.survivor.tired < 1, "and wake rested after some five minutes")
	qdel(shelter)
	for (var/obj/roof/canopy/R in T)
		qdel(R)
	O.settings.set_to("sleep", "no")
	H.survivor.tired = 90
	live(H, 1)
	check(!H.survivor.tired, "a host can do without sleep")
	O.settings.set_to("sleep", "yes")
	H.sleeping = 0
	H.stat = CONSCIOUS

	// Load.
	H.survivor.next_load = 0
	live(H, 1)
	var/light = H.survivor.load
	check(light > 0 && light < 0.8 && H.outbreak_drag() < 0.5, "what one starts with is no load ([light])")
	var/obj/item/weapon/storage/backpack/duffel/sack = new(T)
	for (var/n in 1 to 12)
		var/obj/item/stack/material/iron/bars = new(sack, 20, FALSE)
		bars.amount = bars.max_amount
	H.put_in_hands(sack)
	H.survivor.next_load = 0
	live(H, 1)
	check(H.survivor.load > 1 && H.outbreak_drag() > light, "a sack of iron is one ([H.survivor.load])")
	H.drop_from_inventory(sack)
	qdel(sack)

	// Clothes.
	for (var/obj/item/clothing/C2 in list(H.wear_suit, H.w_uniform))
		H.drop_from_inventory(C2)
		qdel(C2)
	var/obj/item/clothing/under/modern1/shirt = new(H)
	H.equip_to_slot_or_del(shirt, slot_w_uniform)
	var/obj/item/organ/external/arm = H.get_organ("l_arm")
	var/bare = H.outbreak_clothes_guard(arm)
	var/obj/item/outbreak_sewing_kit/kit = new(T)
	H.put_in_active_hand(kit)
	new /obj/item/stack/material/leather(H, 2, FALSE)
	check(kit.ready(shirt, H), "someone calm can sew by daylight")
	check(kit.sew(shirt, H, "l_arm", "leather"), "leather is sewn on")
	check(H.outbreak_clothes_guard(arm) == bare + 11 && H.outbreak_clothes_guard(arm, TRUE) >= 7, "and guards the arm ([bare] to [H.outbreak_clothes_guard(arm)])")
	shirt.mending["pad l_arm"] = TRUE
	check(H.outbreak_clothes_guard(arm) == bare + 36, "paper tied round it guards it more")
	say(shirt.outbreak_mending_text())
	H.outbreak_tear(arm)
	check(!shirt.mending["pad l_arm"] && shirt.mending["l_arm"] > 0, "a hit takes the paper first")
	H.outbreak_tear(arm)
	H.outbreak_tear(arm)
	check(shirt.mending["l_arm"] == -1 && !H.outbreak_clothes_guard(arm), "then the patch, then the cloth")
	check(kit.sew(shirt, H, "l_arm", "thread") && H.outbreak_clothes_guard(arm) == bare, "thread closes the hole")
	shirt.mending = list("l_arm" = 21, "pad l_arm" = TRUE)
	var/stopped = 0
	for (var/n in 1 to 200)
		stopped += H.outbreak_clothes_stop(arm, "scratch", H)
		shirt.mending = list("l_arm" = 21, "pad l_arm" = TRUE)
	check(stopped > 70 && stopped < 135, "good sleeves stop half of all scratches ([stopped] of 200)")
	O.present["probefear"] = H
	var/list/record = O.person_record(H)
	var/mob/living/human/copy = O.wake(record)
	var/obj/item/clothing/copied = copy?.w_uniform
	check(istype(copied) && copied.mending?["l_arm"] == 21 && copied.mending?["pad l_arm"], "patches are written down with the clothes")
	qdel(copy)
	var/obj/item/clothing/accessory/armor/coldwar/pasgt/vest = new(T)
	H.outbreak_raise("tailoring", 5)
	check(!crafting_node_allowed(H, "modern_armor"), "nobody knows how vests are made")
	kit.thread = 5
	var/started = world.time
	check(kit.take_apart(vest, H) && QDELETED(vest) && crafting_node_allowed(H, "modern_armor") && (locate(/obj/item/stack/material/kevlar) in T), "until a good tailor takes one apart ([(world.time - started) / 10] s)")
	H.drop_from_inventory(kit)

	// Metal out of wrecks.
	var/list/heap = list()
	for (var/n in 1 to 120)
		outbreak_piece(outbreak_salvage_of(new /obj/structure/props/car_wreck(null))[4], 3, FALSE, T, 0)
	for (var/obj/item/I in T)
		var/obj/item/stack/pile = I
		heap["[I.type]"] += istype(pile) ? pile.amount : 1
		if (I != kit)
			qdel(I)
	say("120 pieces of wreck: [json_encode(heap)]")
	check(heap["/obj/item/stack/material/steel"] > 25 && heap["/obj/item/machine_part/spring"] > 8 && heap["/obj/item/stack/material/leather"] > 6, "wrecks give steel, springs and leather")
	var/turf/beside = locate(T.x + 1, T.y, T.z)
	var/obj/structure/props/car_wreck/wreck = new(beside)
	wreck.salvaged = 5
	var/obj/item/weapon/crowbar/bar = new(T)
	H.put_in_active_hand(bar)
	H.a_intent = I_HELP
	check(outbreak_work_on(bar, wreck, H) && QDELETED(wreck), "the last piece ends a wreck")
	wreck = new(beside)
	wreck.salvaged = 3
	check(streamed_ground.tile_record(beside, TRUE)["m"][1]["salvaged"] == 3 || findtext(json_encode(streamed_ground.tile_record(beside, TRUE)), "salvaged"), "how much is left of one is written down")
	qdel(wreck)
	H.drop_from_inventory(bar)

	// Books.
	var/obj/item/outbreak_book/skill/book = new(T, "mechanics", 1)
	H.put_in_active_hand(book)
	check(!book.reading_problem(H), "someone calm can read by daylight ([book.reading_problem(H)])")
	var/slow = H.outbreak_learning("mechanics")
	H.survivor.books["mechanics1"] = 0.97
	book.attack_self(H)
	check(H.survivor.books["mechanics1"] == 1 && H.outbreak_learning("mechanics") == slow * 2, "a manual doubles what a beginner learns ([slow] to [H.outbreak_learning("mechanics")])")
	H.outbreak_raise("mechanics", 3)
	check(H.outbreak_learning("mechanics") == slow, "but not beyond its level")
	H.drop_from_inventory(book)
	var/obj/item/outbreak_book/recipes/manual = new(T, "The Re-enactor's Handbook: Mail and Plate")
	H.put_in_active_hand(manual)
	H.survivor.books[manual.title] = 0.97
	manual.attack_self(H)
	check(crafting_node_allowed(H, "mail_plate") && research_node_known(H, "mail_plate"), "a recipe book teaches its recipes")
	H.drop_from_inventory(manual)
	var/obj/item/outbreak_book/novel/novel = new(T)
	H.put_in_active_hand(novel)
	H.survivor.stress = 50
	H.survivor.books["novel[novel.number]"] = 0.95
	novel.attack_self(H)
	check(H.survivor.stress < 35, "a novel takes the mind off things ([H.survivor.stress])")
	H.drop_from_inventory(novel)

	// Television.
	var/obj/structure/TV/screen = new(beside)
	var/before = H.survivor.skills["electrical"] || 100
	O.began_at = ground_minute()
	var/some = 0
	for (var/hour in outbreak_programmes())
		some += outbreak_programmes()[hour][2] ? 1 : 0
	check(some >= 6, "most programmes teach something")
	screen.outbreak_watch(H, outbreak_programmes()["18"], "probe")
	check(H.survivor.skills["electrical"] > before, "a lesson teaches ([before] to [H.survivor.skills["electrical"]])")
	O.began_at -= 20 * GROUND_DAY_MINUTES
	check(!O.on_television(), "the stations fall silent")
	qdel(screen)

	// Peace.
	var/mob/living/human/other = survivor("probeother", beside)
	check(!outbreak_truce(H, other), "survivors can fight")
	O.settings.set_to("fighting", "no")
	check(outbreak_truce(H, other), "unless the host says otherwise")
	O.settings.set_to("fighting", "yes")
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(T.x + 3, T.y, T.z))
	// Knocked down while a turned view draws it.
	check(creature_depth_fits(Z), "a turned view draws one that stands")
	Z.creature_depth_hide()
	for (var/pose in list(1, 0))
		Z.set_pose(pose)
		check(Z.layer == FLOAT_LAYER && creature_depth_fits(Z), "and goes on drawing it when it [pose ? "falls" : "stands up"] (layer [Z.layer], kept [Z.creature_depth_layer_kept])")
		check(pose ? creature_depth_true_layer(Z) < MOB_LAYER : creature_depth_true_layer(Z) == MOB_LAYER, "at the right height ([creature_depth_true_layer(Z)])")
	Z.creature_depth_show()
	check(Z.layer == MOB_LAYER, "and it has its own layer back afterwards ([Z.layer])")
	Z.lastattacker = H
	var/kills = H.survivor.kills
	Z.death()
	check(H.survivor.kills == kills + 1, "whoever puts one down is remembered for it")

// ---------------------------------------------------------------- the decline

/// Moves the calendar so that the world is days old.
/datum/outbreak_probe/proc/age(days)
	outbreak().began_at = ground_minute() - days * GROUND_DAY_MINUTES

/// Returns how many things of type are on the squares loaded.
/datum/outbreak_probe/proc/number_of(type)
	. = 0
	for (var/key in streamed_ground.squares)
		var/datum/ground_square/S = streamed_ground.squares[key]
		for (var/turf/T as anything in block(S.left(), S.bottom(), 1, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, 1))
			for (var/thing in T) // any storey
				if (istype(thing, type))
					.++
			CHECK_TICK

/// The tutorial's lessons on this map: which steps there are, and that one of the dead comes for the one about them.
/datum/outbreak_probe/proc/lessons()
	var/datum/outbreak/O = outbreak()
	var/list/steps = tutorial_active_steps()
	check(!length(steps & list("branch", "twine", "whittle", "fire", "water", "research")), "nobody is taught flint knapping here")
	check(steps.Find("dead_noise") == steps.Find("help") - 1 && steps.Find("dead_house") == steps.Find("help") - 3, "three lessons come before the last step")
	for (var/id in map.tutorial_lessons())
		check(length(tutorial_step_short(id)) && length(tutorial_step_text(id, null)) > 40, "lesson [id] has its words")
	O.dead.still = TRUE
	var/turf/T = O.starting_place()
	streamed_ground.extra_visitors = list(T)
	settle()
	var/mob/living/human/H = survivor("probelesson", T)
	O.dead.look_for_people()
	for (var/atom/Z as anything in O.dead.walkers.Copy())
		qdel(Z)
	check(!O.dead.bring_one(H), "none is brought while the dead are kept away")
	O.dead.still = FALSE
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = O.dead.bring_one(H)
	check(Z && get_dist(Z, H) >= 7 && O.dead.unseen(Z.loc), "one of the dead comes near a newcomer's house, unseen ([Z ? get_dist(Z, H) : "none"] tiles off)")
	check(!O.dead.bring_one(H), "only one")
	O.dead.still = TRUE
	if (Z)
		var/far = get_dist(Z, H)
		var/nearest = far
		for (var/n in 1 to 30)
			run_dead(20)
			nearest = min(nearest, get_dist(Z, H))
			if (nearest <= 3)
				break
		check(nearest < far, "and comes to them (from [far] to [nearest] tiles)")
	var/datum/player_tutorial/lesson = new(null)
	lesson.body = H
	lesson.begin_step("dead_noise")
	check(!lesson.step_done("dead_noise"), "the lesson on noise waits")
	lesson.note_event("dead_noise")
	check(lesson.step_done("dead_noise"), "and is done with the deed")
	qdel(lesson)

/// Petrol comes out of a pump that has power, until its tank is dry.
/datum/outbreak_probe/proc/pumps()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	var/garages = 0
	var/pumps = 0
	for (var/datum/outbreak_cell/C in county.middle_towns(2))
		for (var/column in 1 to C.columns.len - 1)
			for (var/row in 1 to C.rows.len - 1)
				if (county.district_at(C, column, row) == "country")
					continue
				var/datum/zombie_city_generator/G = county.block_plan(C, column, row)
				for (var/datum/zombie_city_building/D in G.layout.buildings)
					garages += D.kind == "garage"
				for (var/prop in G.props)
					pumps += prop == /obj/structure/fuelpump/outbreak
				sleep(world.tick_lag)
	say("[pumps] pumps at [garages] garages in two towns")
	check(garages && pumps >= 2, "a garage in town has pumps")
	for (var/way in list(NORTH, SOUTH))
		var/datum/zombie_city_generator/block/lot = new(77, 26, 20)
		lot.fill_lot("station", way)
		var/there = 0
		for (var/prop in lot.props)
			there += prop == /obj/structure/fuelpump/outbreak
		check(there >= 2, "a filling station by the highway has [there] pumps")
	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 6)
	var/mob/living/human/H = survivor("probepump", T)
	var/obj/structure/fuelpump/outbreak/P = new(locate(T.x + 1, T.y, T.z))
	check(P.vol >= 60 && P.vol <= P.maxvol, "a pump has something in its tank ([P.vol] of [P.fueltype])")
	var/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/can = new(T)
	H.put_in_active_hand(can)
	O.settings.set_to("mains", "off")
	P.attackby(can, H)
	check(!can.reagents.total_volume, "it does nothing without power")
	O.settings.set_to("mains", "lasting")
	P.vol = 12
	P.attackby(can, H)
	check(round(can.reagents.get_reagent_amount(P.fueltype)) == 12 && P.vol < 1, "with power it gives what is in the tank ([can.reagents.total_volume] litres, [P.vol] left)")
	P.vol = 500
	P.attackby(can, H)
	check(can.reagents.total_volume == can.reagents.maximum_volume && P.vol > 500 - can.reagents.maximum_volume, "and fills a can to the top ([P.vol] left)")
	O.settings.set_to("mains", "usual")
	// Whoever walks into it leaves it where it stands. A loose one shows that the shove was real.
	var/turf/stands = P.loc
	H.Bump(P, TRUE)
	sleep(3)
	check(P.loc == stands, "walking into a pump does not move it")
	P.anchored = FALSE
	H.Bump(P, TRUE)
	sleep(3)
	check(P.loc != stands, "which a loose one would")

/datum/outbreak_probe/proc/decline()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	daylight(1)
	check(O.power_day() >= 14 && O.power_day() <= 30 && O.water_day() >= 1 && O.water_day() <= 30, "power and water stop within the first month (days [O.power_day()] and [O.water_day()])")
	O.settings.set_to("mains", "lasting")
	check(isnull(O.power_day()) && isnull(O.water_day()), "or never, when the host says so")
	O.settings.set_to("mains", "off")
	check(!O.power_day() && !O.mains_power() && !O.mains_water(), "or are off from the start")
	O.settings.set_to("mains", "usual")

	// A house while everything works.
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/list/found = null
	var/list/missing = list()
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (found || county.district_at(C, column, row) == "country")
				continue
			var/datum/zombie_city_generator/plan = county.block_plan(C, column, row)
			for (var/datum/zombie_city_building/B in plan.layout.buildings)
				var/list/wanted = list(/obj/structure/closet/fridge, /obj/structure/props/stove, /obj/structure/sink, /obj/structure/toilet)
				for (var/x in B.x1 to B.x2)
					for (var/y in B.y1 to B.y2)
						wanted -= plan.props[plan.index(x, y)]
				if (B.kind == "house")
					for (var/path in wanted)
						missing["[path]"]++
					missing["all"]++
				if (B.kind == "house" && !wanted.len && !found)
					found = list(B, C.columns[column][1] + C.columns[column][2] + B.x1 - 1, C.rows[row][1] + C.rows[row][2] + B.y1 - 1)
	say("houses without: [json_encode(missing)]")
	check(found, "some house has a whole kitchen and bathroom")
	if (!found)
		return
	var/datum/zombie_city_building/D = found[1]
	var/turf/inside = streamed_ground.turf_at(found[2] + round((D.x2 - D.x1) / 2), found[3] + round((D.y2 - D.y1) / 2))
	streamed_ground.extra_visitors = list(inside)
	settle()
	var/lamps = number_of(/obj/structure/light_fixture/electric)
	var/first_grass = number_of(/obj/structure/wild/tallgrass)
	var/lit = 0
	var/obj/structure/light_fixture/electric/lamp = null
	var/obj/structure/closet/fridge/fridge = null
	var/obj/structure/sink/tap = null
	var/obj/structure/oven/stove/stove = null
	for (var/obj/thing in range(18, inside))
		if (istype(thing, /obj/structure/light_fixture/electric/pendant))
			lamp = lamp || thing
		else if (istype(thing, /obj/structure/closet/fridge))
			fridge = fridge || thing
		else if (istype(thing, /obj/structure/sink) && !istype(thing, /obj/structure/sink/well))
			tap = tap || thing
		else if (istype(thing, /obj/structure/oven/stove))
			stove = stove || thing
	for (var/obj/structure/light_fixture/electric/L in world)
		lit += L.lit
	say("[lamps] lamps round a house, [lit] lit; [first_grass] tufts of grass")
	check(lamp && fridge && tap && stove, "a house has a lamp ([!!lamp]), a fridge ([!!fridge]), a tap ([!!tap]) and a stove ([!!stove])")
	if (!lamp || !fridge || !tap || !stove)
		return
	check(lit, "some lights were left on")
	check(!print_changed(), "and are as they were made")
	lamp.switch_on()
	check(lamp.lit && fridge.refrigeration_powered() && stove.draw_cable_power(), "lamp, fridge and stove work off the mains")
	O.work_utilities()

	// The mains stop.
	age(31)
	O.work_utilities()
	check(!lamp.lit && !fridge.refrigeration_powered() && !stove.draw_cable_power(), "after a month there is no power")
	lit = 0
	for (var/obj/structure/light_fixture/electric/L in world)
		lit += L.lit
	check(!lit, "no light burns ([lit])")
	var/left = tap.outbreak_pipes()
	tap.refill()
	check(tap.volume <= left, "the tap has what is in its pipes ([tap.volume])")
	var/obj/structure/toilet/seat = locate() in range(18, inside)
	check(!seat || !seat.mains_draw(1), "toilets have no water")

	// A generator.
	var/turf/yard = null
	for (var/turf/near in range(16, inside))
		var/area/place = get_area(near)
		if (place.location != AREA_INSIDE && !O.turf_blocked(near) && get_dist(near, lamp) <= 15)
			yard = near
			break
	var/obj/item/portable_generator/petrol/used/found_one = new(yard)
	check(found_one.condition >= 20 && found_one.condition <= 90, "a generator found is worn ([found_one.condition])")
	qdel(found_one)
	var/obj/structure/civ_generator/portable_petrol/G = new(yard)
	G.fuel = 5
	var/mob/living/human/H = survivor("probepower", get_step(yard, NORTH), "Tailor")
	G.attack_hand(H)
	check(!G.enabled, "someone who knows nothing about it cannot start it")
	H.survivor.books["Generators: Care and Connection"] = 1
	G.attack_hand(H)
	check(G.enabled && (G in O.generators), "someone who read the manual can")
	lamp.burn_tick()
	check(lamp.lit && fridge.refrigeration_powered() && stove.draw_cable_power(), "it feeds the lamp, the fridge and the stove")
	check(!O.generator_near(locate(yard.x + 40, yard.y, 1)), "but not a house further off")
	var/tank = G.fuel
	for (var/second in 1 to 20)
		O.work_generators()
	check(G.fuel < tank && G.condition < 100, "it uses petrol and wears")
	G.condition = 30
	G.enabled = FALSE
	var/obj/item/stack/material/electronics/parts = new(H.loc, 5)
	H.put_in_active_hand(parts)
	G.outbreak_mend(parts, H)
	check(G.condition > 30, "electronics mend it ([G.condition])")
	H.drop_from_inventory(parts)
	G.fuel = 0
	G.enabled = TRUE
	G.outbreak_switched()
	O.work_generators()
	check(!O.generators.len, "an empty one stops")
	// Its fumes.
	var/obj/structure/civ_generator/portable_petrol/bad = new(inside)
	H.forceMove(get_step(inside, WEST))
	var/before = H.getToxLoss()
	bad.outbreak_fumes()
	check(H.getToxLoss() > before, "its fumes poison people indoors")
	qdel(bad)
	qdel(G)

	// The ground made now is older.
	var/inside_wx = streamed_ground.world_x(inside)
	var/inside_wy = streamed_ground.world_y(inside)
	O.present -= "probepower"
	qdel(H)
	empty()
	age(60)
	streamed_ground.extra_visitors = list(streamed_ground.turf_at(inside_wx + 200, inside_wy))
	settle()
	var/grass = number_of(/obj/structure/wild/tallgrass)
	var/around = number_of(/obj/structure/light_fixture/electric)
	say("day 60: [grass] tufts of grass, [around] lamps")
	check(grass > 150, "grass comes up everywhere ([grass])")
	check(!print_changed(), "and is as it was made")
	var/looted = 0
	var/houses = 0
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (county.district_at(C, column, row) == "country")
				continue
			var/datum/zombie_city_generator/plan = county.block_plan(C, column, row)
			for (var/datum/zombie_city_building/B in plan.layout.buildings)
				houses++
				looted += county.gone_through(B, C.columns[column][1] + C.columns[column][2], C.rows[row][1] + C.rows[row][2])
			sleep(world.tick_lag)
	check(looted > houses * 0.3 && looted < houses * 0.6, "others have been through nearly half the houses ([looted] of [houses])")
	var/obj/structure/closet/fridge/cold = new(inside)
	new /obj/item/weapon/reagent_containers/food/snacks/meat(cold)
	county.spoil_stock(cold)
	check(!(locate(/obj/item/weapon/reagent_containers/food/snacks/meat) in cold), "food in a dead fridge is long gone")
	qdel(cold)

	// The dead grow in number, and come back.
	check(abs(O.dead_growth() - 1.5) < 0.01, "there are half as many more of the dead after a month")
	var/cx = round(C.x / GROUND_SQUARE) + 12
	var/cy = round(C.y / GROUND_SQUARE)
	O.dead.moved["[cx],[cy]"] = -40
	O.dead.next_return = 0
	O.dead.come_back()
	O.dead.next_return = 1
	O.dead.come_back()
	check(O.dead.moved["[cx],[cy]"] > -40 && O.dead.moved["[cx],[cy]"] < -30, "a few come back to emptied streets ([O.dead.moved["[cx],[cy]"]])")
	O.dead.moved -= "[cx],[cy]"

	// Out in the open.
	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 16)
	daylight(1)
	H = survivor("probefire", T)
	H.status_flags |= GODMODE
	O.dead.look_for_people()
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(T.x + 1, T.y, 1), WEST)
	Z.IgniteMob()
	check(Z.burning_until, "the dead catch fire")
	var/health = Z.health
	for (var/n in 1 to 5)
		Z.burn()
	check(Z.health < health, "and burn ([health] to [Z.health])")
	for (var/n in 1 to 300)
		if (!H.on_fire && !QDELETED(Z))
			Z.burning_until = world.time + 200
			Z.maul(H, 1)
	check(H.on_fire, "whoever a burning one grabs catches fire")
	H.ExtinguishMob()
	qdel(Z)
	var/obj/structure/farming/plant/potato/crop = new(locate(T.x + 3, T.y, 1))
	outbreak_ripen(crop, 3)
	check(crop.stage >= crop.readyStageMin, "crops found can be ripe")
	Z = walker(crop.loc)
	for (var/n in 1 to 100)
		if (!QDELETED(crop))
			Z.trample_plants()
	check(QDELETED(crop), "the dead trample gardens")
	qdel(Z)

	// Weather.
	var/turf/far = locate(T.x + 5, T.y, 1)
	Z = walker(far, WEST)
	var/clear = Z.sees_to(H)
	var/datum/weather_system/S = O.storm(FALSE)
	check(S && S.radius_x >= 220, "a storm of its own forms")
	var/twx = streamed_ground.world_x(T)
	var/twy = streamed_ground.world_y(T)
	if (S)
		var/list/forecast = weather_forecast(T)
		check(forecast["eta"] > 0 && forecast["eta"] < 12000, "it is on its way to people ([forecast["eta"] / 600] minutes)")
		check(!O.storm(FALSE), "one at a time")
		S.origin_x = twx
		S.origin_y = twy
		S.origin_time = world.time
		S.born = world.time - S.lifetime / 2
		weather_sample_time = -1
		say("storm strength [weather_storm_strength(twx, twy)]")
		check(Z.sees_to(H) < clear, "in the rain the dead see less far ([clear] to [Z.sees_to(H)])")
		check(outbreak_hush(T) < 1, "and hear less")
		weather_system_end(S)
	Z.prey = null
	Z.goal_until = 0
	outbreak_thunder(twx - 10, twy)
	check(Z.goal_until > world.time, "lightning draws them")
	qdel(Z)

	// The helicopter, the station and far noises.
	age(1)
	O.work_events()
	check(!O.copter, "there is no helicopter on the first day")
	age(10)
	check(findtext(O.station_words(), "Aircraft"), "the station speaks of aircraft")
	O.work_events()
	check(O.copter && O.copter_been, "the helicopter comes once")
	var/obj/effect/outbreak_copter/flying = O.copter
	if (flying)
		var/start = get_dist(flying, T)
		for (var/n in 1 to 80)
			flying.fly()
		check(get_dist(flying, T) < 25 && start > 60, "it finds whoever is out of doors ([start] to [get_dist(flying, T)] tiles)")
		check(H in flying.told, "they are told of it")
		var/list/model = tilt_model(flying)
		check(model && model[5] && tilt_model_sides(model[1], model[2]) >= 64, "a tilted view has a picture of it from 64+ sides")
		check(findtext(jointext(icon_states(model[1]), " "), flying.tilt_over()), "and its rotor")
		check(flying.view_flies() > 2 * TILT_STOREY, "it flies over a roof of two storeys")
		var/turned = 0
		for (var/n in 1 to 40)
			var/was = flying.heading
			flying.fly()
			turned = max(turned, abs(map_turn_fold(flying.heading - was)))
		check(turned > 0 && turned <= 20, "it turns a little at a time ([turned] degrees at most)")
		flying.hover(twx, twy)
		for (var/n in 1 to 80)
			flying.next_drift = 0
			flying.fly()
		var/way = flying.heading
		for (var/n in 1 to 20)
			flying.next_drift = 0
			flying.fly()
		check(get_dist(flying, T) <= 3 && flying.heading == way, "at a pick-up it stays over the place and does not spin")
		var/at = flying.loc
		flying.next_drift = world.time + 100
		flying.fly()
		check(flying.loc == at, "and drifts slowly")
		flying.hovers = null
		flying.until = world.time - 1
		for (var/n in 1 to 20)
			flying.pick_goal()
		check(abs(flying.goal_x - flying.x) >= 300, "it leaves")
		flying.until = world.time - 1000
		flying.fly()
		check(!O.copter, "and is gone")
	var/turf/noise = O.far_noise(H)
	check(get_dist(noise, T) >= 45, "far noises are far ([get_dist(noise, T)])")
	age(O.power_day() - 1)
	check(findtext(O.station_words(), "within two days"), "the station warns of the power cut")
	age(O.power_day() + 1)
	check(findtext(O.station_words(), "Power is out"), "and speaks of it after")
	say(O.station_words())
	age(50)
	check(!O.station_words(), "in the end it falls silent")

/// Puts a car nobody has touched on the map, its front right corner on T. Returns one of its parts.
/datum/outbreak_probe/proc/left_car(kind, turf/T, way)
	var/twx = streamed_ground.world_x(T)
	var/twy = streamed_ground.world_y(T)
	for (var/a in 0 to 1)
		for (var/b in 0 to outbreak_car_kinds()[kind][2] - 1)
			. = new /obj/structure/outbreak_car(outbreak_car_tile(T.x, T.y, way, a, b, T.z), list(kind, a, b, way, twx, twy))

/// Stands everyone up, unhurt and steady, at T.
/datum/outbreak_probe/proc/steady(mob/living/human/H, turf/T)
	H.revive()
	H.SetWeakened(0)
	H.confused = 0
	H.vehicle_hit_at = -100
	H.vehicle_stagger_until = 0
	H.forceMove(T)
	H.update_canmove()

/// Stops a car where it is.
/datum/outbreak_probe/proc/halt(obj/structure/vehicleparts/axis/A)
	A.currentspeed = 0
	A.moving = FALSE
	sleep(20)

/// Checks that none of the bodies known, nor any other near where car A went from from, is gone or under the car.
/datum/outbreak_probe/proc/bodies_beside(obj/structure/vehicleparts/axis/A, list/known, wanted, from, what)
	var/found = 0
	var/under = 0
	for (var/turf/T in block(min(A.x, from) - 14, A.y - 14, 1, A.x + 14, A.y + 14, 1))
		for (var/obj/structure/outbreak_body/B in T) // any storey
			found++
			if (locate(/obj/structure/vehicleparts/frame) in T)
				under++
	var/gone = 0
	for (var/obj/B in known)
		if (QDELETED(B))
			gone++
	check(found >= wanted && !under && !gone, "bodies [what] stay on the ground beside the car ([found] of [wanted], [under] under it, [gone] gone)")

/// People and the dead hit by vehicles.
/datum/outbreak_probe/proc/hits()
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	for (var/turf/T in block(open.x - 8, open.y - 5, 1, open.x + 30, open.y + 6, 1))
		streamed_ground.require(streamed_ground.world_x(T), streamed_ground.world_y(T))
		for (var/obj/thing in T) // any storey
			if (!istype(thing, /atom/movable/lighting_overlay))
				qdel(thing)
		if (istype(T, /turf/floor/beach/water))
			new /turf/floor/grass(T)
	var/obj/structure/outbreak_car/P = left_car(1, open, EAST)
	P.wake()
	var/obj/structure/vehicleparts/frame/F = outbreak_car_frame(open)
	var/obj/structure/vehicleparts/axis/A = F.axis
	A.get_weight()
	say("a car weighs [A.current_weight], and hits with [A.hit_force()] in first gear")
	var/turf/hit = locate(open.x + 2, open.y, 1)
	var/mob/living/human/H = survivor("probehit", hit)
	var/obj/item/weapon/crowbar/bar = new(H)
	H.put_in_hands(bar)

	A.currentspeed = 1
	steady(H, hit)
	A.hit_body(H, F)
	var/hurt = H.getBruteLoss()
	check(!H.weakened && !H.lying && H.confused && H.x == hit.x + 1 && hurt >= 4 && hurt <= 25, "a car at a crawl staggers a person and shoves them on (down [H.weakened], unsteady [H.confused], [H.x - hit.x] tiles, hurt [hurt])")
	A.hit_body(H, F)
	check(!H.weakened && H.getBruteLoss() == hurt, "the rest of the car is not another hit")
	H.vehicle_hit_at = -100
	A.hit_body(H, F)
	check(H.weakened && H.lying && !A.in_way(H.loc), "a second hit before they find their feet knocks them over, out of its way (down [H.weakened], at [H.x - open.x],[H.y - open.y])")
	hurt = H.getBruteLoss()
	H.vehicle_hit_at = -100
	H.forceMove(hit)
	A.hit_body(H, F)
	check(H.getBruteLoss() - hurt >= 8, "who lies there is run over ([H.getBruteLoss() - hurt])")

	steady(H, hit)
	H.vehicle_stagger_until = world.time - 1
	A.hit_body(H, F)
	check(!H.weakened, "who has found their feet again only staggers")

	A.currentspeed = 3
	steady(H, hit)
	A.hit_body(H, F)
	check(H.weakened && H.stat != DEAD, "a fast car knocks them over at once (hurt [H.getBruteLoss()])")

	A.current_weight = 2500
	steady(H, hit)
	A.hit_body(H, F)
	check(!QDELETED(H) && !QDELETED(bar) && H.weakened && H.wear_suit != "gone" && !A.in_way(H.loc), "a tank leaves a body, and what they carried (hurt [H.getBruteLoss()], [H.stat == DEAD ? "dead" : "alive"])")
	H.forceMove(hit)
	bar.forceMove(hit)
	H.death()
	A.hit_body(H, F)
	check(A.clear_way(bar) && !A.in_way(H.loc) && !A.in_way(bar.loc), "a corpse and what lies there are pushed aside")
	A.get_weight()

	// Really driven, along a wall of them.
	var/obj/structure/bed/chair/drivers/D = null
	for (var/obj/structure/vehicleparts/frame/one in A.components)
		D = D || (locate(/obj/structure/bed/chair/drivers) in one.loc)
	var/mob/living/human/driver = survivor("probedriver", D.loc)
	D.buckle_mob(driver)
	A.ignition = IGNITION_WIRED
	A.battery_charge = 90
	A.engine.fueltank.reagents.add_reagent("gasoline", 30)
	D.wheel.attack_self(driver)
	steady(H, locate(open.x + 6, open.y, 1))
	var/list/seen = list()
	A.currentspeed = 0
	D.wheel.attack_self(driver)
	var/until = world.time + 150
	while (world.time < until && A.x < open.x + 12 && !QDELETED(H))
		if (H.weakened)
			seen["down"] = TRUE
		else if (H.vehicle_stagger_until > world.time)
			seen["stagger"] = TRUE
		if (locate(/obj/structure/vehicleparts/frame) in H.loc)
			seen["aboard"] = TRUE
		sleep(1)
	check(seen["stagger"] && !seen["aboard"] && !QDELETED(H), "driven into at a crawl they stagger, and are never taken aboard ([json_encode(seen)], gear [A.currentspeed], car at [A.x - open.x], hurt [H.getBruteLoss()])")

	// The dead leave a body beside the road, whether the car kills them or they lay there.
	halt(A)
	outbreak().dead.still = TRUE
	H.forceMove(locate(open.x, open.y + 6, 1))
	var/list/lying = list()
	var/list/standing = list()
	for (var/turf/T in block(A.x - 10, open.y - 5, 1, A.x + 24, open.y + 6, 1))
		streamed_ground.require(streamed_ground.world_x(T), streamed_ground.world_y(T))
		for (var/obj/structure/S in T) // any storey
			if (!istype(S, /obj/structure/vehicleparts) && S.density && !(locate(/obj/structure/vehicleparts/frame) in T))
				qdel(S)
		if (istype(T, /turf/floor/beach/water))
			new /turf/floor/grass(T)
	var/list/fronts = A.ram_leading_frames()
	for (var/obj/structure/vehicleparts/frame/one in fronts)
		var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(one.x + 5, one.y, 1), WEST)
		Z.maxHealth = 1
		Z.health = 1
		standing += Z
		lying += new /obj/structure/outbreak_body(locate(one.x + 8, one.y, 1))
		lying += new /obj/structure/outbreak_body(locate(one.x + 1, one.y, 1))
	var/from = A.x
	D.wheel.attack_self(driver)
	D.wheel.attack_self(driver)
	until = world.time + 150
	while (world.time < until && A.x < from + 14)
		sleep(1)
	halt(A)
	check(A.x >= from + 12, "it drives on over them ([A.x - from] tiles)")
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in standing)
		check(QDELETED(Z), "it kills who stood in its way ([Z.x - from],[Z.y - open.y], health [Z.health], state [Z.stat], hit at [Z.vehicle_hit_at] of [world.time])")
	bodies_beside(A, lying, 6, from, "driven into")

	// Turning over them.
	var/obj/structure/vehicleparts/frame/corner = fronts[1]
	lying.Cut()
	for (var/turf/T in block(A.x - 5, A.y - 5, 1, A.x + 5, A.y + 5, 1))
		for (var/obj/structure/outbreak_body/B in T) // any storey
			qdel(B)
		if (!(locate(/obj/structure/vehicleparts/frame) in T) && !T.density)
			lying += new /obj/structure/outbreak_body(T)
	var/mob/living/simple_animal/hostile/human/zombie/walker/turned = null
	var/due = lying.len
	check(A.do_matrix(A.dir, turn(A.dir, 90), "left"), "the car turns ([corner.x],[corner.y])")
	bodies_beside(A, lying, due, A.x, "turned over")
	for (var/obj/B in lying)
		qdel(B)
	lying.Cut()
	due = 0
	for (var/turf/T in block(A.x - 5, A.y - 5, 1, A.x + 5, A.y + 5, 1))
		if (!(locate(/obj/structure/vehicleparts/frame) in T) && !T.density)
			turned = walker(T)
			turned.maxHealth = 1
			turned.health = 1
	check(A.do_matrix(A.dir, turn(A.dir, -90), "right"), "and back")
	for (var/turf/T in block(A.x - 14, A.y - 14, 1, A.x + 14, A.y + 14, 1))
		for (var/obj/structure/outbreak_body/B in T) // any storey
			lying += B
		for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in T)
			qdel(Z)
	check(lying.len >= 2, "its turn kills who stands there ([lying.len])")
	bodies_beside(A, lying, lying.len, A.x, "killed by its turn")

	// It hits people when it comes onto their tile, not before, forwards and backwards.
	for (var/obj/B in lying)
		qdel(B)
	for (var/back in 0 to 1)
		A.reverse = back
		A.currentspeed = 1
		var/obj/structure/vehicleparts/frame/lead = A.ram_leading_frames()[1]
		var/turf/next = get_step(lead, A.ram_dir())
		steady(H, get_step(next, A.ram_dir()))
		var/went = A.do_vehicle_check()
		check(went && H.vehicle_hit_at < 0, "[back ? "backing" : "driving"], it leaves who stands two tiles off alone (went [went], hit at [H.vehicle_hit_at])")
		steady(H, next)
		went = A.do_vehicle_check()
		check(went && H.vehicle_hit_at > 0 && !(locate(/obj/structure/vehicleparts/frame) in H.loc) && H.loc != next, "[back ? "backing" : "driving"], it hits who stands before it and clears its way (went [went], hit at [H.vehicle_hit_at], [H.x - next.x],[H.y - next.y] off)")
	A.reverse = FALSE
	A.currentspeed = 0

	// A motorcycle.
	var/mob/living/simple_animal/cow = new /mob/living/simple_animal/cattle/cow(locate(open.x + 20, open.y + 3, 1))
	var/was = cow.health
	check(cow.vehicle_blow(1, EAST, A) == "stagger" && cow.health < was, "an animal is shoved and hurt too ([was] to [cow.health])")
	for (var/who in list("probehit", "probedriver"))
		outbreak().present -= who

/// Returns how high view V draws the roof of car frame F, seen from side way of it.
/datum/outbreak_probe/proc/car_roof_layer(datum/free_view/V, obj/structure/vehicleparts/frame/F, way)
	for (var/list/piece in V.car_pieces(F, way, 0, 0))
		var/image/I = piece[1]
		if (I.override)
			return I.layer

/// Returns how high view V draws H, who steps to T from x, y tiles away, when done tenths of the way are behind them.
/datum/outbreak_probe/proc/way_layer(datum/free_view/V, mob/living/human/H, turf/T, x, y, done)
	H.forceMove(T)
	H.straight_slide = list(x * 32, y * 32, world.time, 10)
	. = V.tilt_layer(H, 0, TILT_CREATURES) + order_slide_rows(H, sin(V.depth_bearing), cos(V.depth_bearing), done) * TILT_ROW
	H.straight_slide = null

/// How a car at T that faces way looks in the tilted view, shut and open, with somebody in it (vehicles_raised.dm).
/datum/outbreak_probe/proc/tilted_car(turf/T, way)
	var/obj/structure/vehicleparts/axis/A = outbreak_car_build(2, T.x, T.y, T.z, way, "#446688")
	var/what = "a car facing [dir2text(way)]"
	var/datum/free_view/civ13/V = new(null)
	var/list/seats = list()
	var/list/looks = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		V.roofed[F.loc] = F.roof?.layer
		if (F.tilt_car_low())
			check(!tilt_car_over(F.loc), "[what] has no roof over its bonnet")
			continue
		check(tilt_car_over(F.loc) == F, "[what] has a roof over its seats")
		var/list/look = F.tilt_car_look()
		looks["\ref[look[2]]"] = TRUE
		check(!look[6], "nobody sees into [what] while it is shut")
		var/obj/structure/bed/chair/S = locate() in F.loc // any storey
		if (S)
			seats[S] = F
	check(looks.len == 1, "the roof of [what] is one colour ([looks.len])")
	check(seats.len == 4, "[what] has four seats ([seats.len])")
	for (var/obj/structure/bed/chair/S in seats)
		var/obj/structure/vehicleparts/frame/F = seats[S]
		check(tilt_model(S), "[S] of [what] stands up")
		F.set_doors_open(TRUE)
	sleep(world.tick_lag)
	var/mob/living/human/H = new(T)
	for (var/obj/structure/bed/chair/S in seats)
		var/obj/structure/vehicleparts/frame/F = seats[S]
		var/list/look = F.tilt_car_look()
		var/doors = 0
		for (var/side in look[1])
			doors += look[1][side][1] == "doorway"
		check(look[6] && doors == 1, "one sees into [what] through its open doors ([doors])")
		for (var/bearing in list(0, 90, 180, 270))
			V.quarter = bearing
			V.depth_bearing = bearing
			V.depth_trig_for = null
			var/facing = turn(SOUTH, -bearing)
			var/list/covers = list() // the roof and the near side
			var/floor = 0
			for (var/list/piece in V.car_pieces(F, facing, 0, 0))
				var/image/I = piece[1]
				if (I.override || (look[1]["[facing]"] && I.layer > V.tilt_layer(F, 0, TILT_CREATURES)))
					covers += I.layer
				else if (I.icon == 'icons/effects/effects.dmi')
					floor = I.layer
			check(covers.len >= 1 + !!look[1]["[facing]"], "from [bearing], [what] has a roof and its near side ([covers.len])")
			var/seat = V.standing_layer(S)
			check(floor && floor < seat && seat < min(covers), "from [bearing], a seat of [what] is over its floor and under its roof ([floor], [seat], [min(covers)])")
			// Standing on its tile and sitting in it, anywhere in the tile.
			H.forceMove(F.loc)
			for (var/offset in list(-14, 0, 14))
				H.step_x = offset
				H.step_y = offset
				var/person = V.tilt_layer(H, 0, TILT_CREATURES)
				check(person > floor && person < min(covers), "from [bearing], the roof of [what] covers who steps in at [offset] ([person], [min(covers)])")
			H.step_x = 0
			H.step_y = 0
			S.buckle_mob(H)
			var/sits = V.tilt_layer(H, 0, TILT_CREATURES)
			check(sits > floor && sits < min(covers), "from [bearing], and who sits there ([sits], [min(covers)])")
			var/turned = orbit_heading_normal(bearing + tilt_model_turned(S))
			check((turned > 101 && turned < 259) ? seat > sits : seat < sits, "from [bearing], the back of the seat is on the right side of them ([seat], [sits])")
			H.buckled?.unbuckle_mob()
	// On the way in and out: before the car while their feet are outside on the viewer's side, under its roof while they are in.
	var/obj/structure/vehicleparts/frame/cab = seats[seats[1]]
	var/turf/beside = null
	for (var/d in cardinal)
		var/turf/far_in = get_step(cab, turn(d, 180))
		if (locate(/obj/structure/vehicleparts/frame) in get_step(cab, d) || !tilt_car_over(far_in) || (locate(/obj/structure/vehicleparts/frame) in get_step(far_in, turn(d, 180))))
			continue
		beside = get_step(cab, d)
		var/x = beside.x - cab.x
		var/y = beside.y - cab.y
		V.depth_bearing = dir2angle(turn(d, 180)) // from the side they get in on
		V.quarter = V.depth_bearing
		V.depth_trig_for = null
		V.depth_zero = view_depth_key(cab, V.depth_bearing)
		var/near_roof = car_roof_layer(V, cab, d)
		var/far_roof = car_roof_layer(V, tilt_car_over(far_in), d)
		check(way_layer(V, H, cab.loc, x, y, 1) > near_roof && way_layer(V, H, cab.loc, x, y, 9) < near_roof, "who steps into [what] from the near side is before it until their feet are over the sill")
		check(way_layer(V, H, far_in, x, y, 1) < far_roof && way_layer(V, H, far_in, x, y, 9) < far_roof, "who goes from one seat of [what] to the other stays under the roof")
		check(way_layer(V, H, cab.loc, -x, -y, 1) < near_roof && way_layer(V, H, cab.loc, -x, -y, 9) < near_roof, "also the other way")
		check(way_layer(V, H, beside, -x, -y, 1) < near_roof && way_layer(V, H, beside, -x, -y, 9) > near_roof, "who steps out of [what] on the near side is under its roof until they are over the sill")
		check(way_layer(V, H, get_step(far_in, turn(d, 180)), x * 1.3, y * 1.3, 1) < far_roof, "who steps out of [what] on the far side before they have arrived there too")
		check(way_layer(V, H, far_in, -x, -y, 1) < far_roof, "who steps in from there is behind it all the time")
	check(beside, "[what] has a tile beside it")
	qdel(H)
	streamed_ground.note_car(A)
	streamed_ground.take_car(A)
	clear_around(T, 8)

/// Counts the cars on loaded ground, and those of them that are not whole.
/datum/outbreak_probe/proc/cars_left()
	var/list/parts = list()
	var/list/edge = list()
	for (var/obj/structure/outbreak_car/P in world)
		var/key = "[P.kind],[P.front_x],[P.front_y],[P.dir]"
		parts[key]++
		if (!P.overlays.len)
			failures += "a car's part has no picture ([key])"
		for (var/a in 0 to 1)
			for (var/b in 0 to outbreak_car_kinds()[P.kind][2] - 1)
				var/list/at = outbreak_car_place(P.front_x, P.front_y, P.dir, a, b)
				var/turf/T = streamed_ground.turf_at(at[1], at[2], FALSE)
				if (!streamed_ground.square_at(at[1], at[2]) || !T)
					edge[key] = TRUE
				else if (!edge[key] && T.density)
					failures += "a car stands in a wall ([key])"
	var/broken = 0
	for (var/key in parts)
		var/kind = text2num(copytext(key, 1, findtext(key, ",")))
		if (!edge[key] && parts[key] != 2 * outbreak_car_kinds()[kind][2])
			broken++
	return list(parts.len, broken)

/datum/outbreak_probe/proc/cars()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	daylight(1)
	// Every kind, every way.
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 10)
	for (var/way in cardinal)
		tilted_car(open, way)
	var/built = 0
	for (var/kind in 1 to outbreak_car_kinds().len)
		for (var/way in list(NORTH, SOUTH, EAST, WEST))
			var/obj/structure/vehicleparts/axis/A = outbreak_car_build(kind, open.x, open.y, open.z, way, "#446688")
			var/obj/structure/bed/chair/drivers/D = null
			for (var/obj/structure/vehicleparts/frame/F in A.components)
				D = D || (locate(/obj/structure/bed/chair/drivers) in F.loc)
			var/what = "[A.name] facing [dir2text(way)]"
			check(A.dir == way && A.wheels.len == 4 && A.engine?.fueltank && D?.wheel?.control?.axis == A, "[what] is a whole car ([A.wheels.len] wheels, engine [!!A.engine], tank [!!A.engine?.fueltank], wheel [!!D?.wheel])")
			// Somebody at the wheel gets out with an empty hand.
			var/obj/structure/vehicleparts/frame/cab = D && (locate(/obj/structure/vehicleparts/frame) in D.loc)
			check(cab?.has_hand_door(), "[what] has a door by the wheel that a hand opens")
			streamed_ground.note_car(A)
			check(length(streamed_ground.cars[A]), "[what] can be written down")
			streamed_ground.take_car(A)
			built++
			var/left = 0
			for (var/turf/T in range(6, open))
				for (var/obj/thing in T) // any storey
					if (!istype(thing, /atom/movable/lighting_overlay))
						left++
						if (left == 1)
							say("left behind by [what]: [thing.type]")
			check(!left, "[what] leaves nothing behind ([left])")
			clear_around(open, 8)
			sleep(world.tick_lag)
	say("[built] cars built")

	// One nobody has touched.
	var/obj/structure/outbreak_car/P = left_car(1, open, EAST)
	check(P.overlays.len && P.name != "car", "a car left standing looks like one ([P.name])")
	var/mob/living/human/H = survivor("probedriver", locate(open.x - 1, open.y - 1, 1), "Tailor")
	P.attack_hand(H)
	var/obj/structure/vehicleparts/frame/F = outbreak_car_frame(open)
	var/obj/structure/vehicleparts/axis/A = F?.axis
	check(A && !(locate(/obj/structure/outbreak_car) in range(6, open)), "a hand on it makes it a real one")
	if (!A)
		return
	var/owx = streamed_ground.world_x(open)
	var/owy = streamed_ground.world_y(open)
	check(A.dir == EAST && A.reg_number && A.doorcode == outbreak_car_code(owx, owy), "with a plate and a lock ([A.reg_number])")
	say("battery [A.battery_charge], fuel [A.engine.fueltank.reagents.total_volume] of [A.engine.fueltank.reagents.maximum_volume], ignition [A.ignition], alarm [A.alarmed], unlocked [F.door_unlocked]")
	A.ignition = IGNITION_KEY
	A.battery_charge = 90
	A.alarmed = FALSE
	for (var/obj/structure/vehicleparts/movement/W in A.wheels)
		W.condition = 90
	check(!A.key_access(H), "it does not start without its key")
	var/obj/item/weapon/key/K = outbreak_car_key(owx, owy, H)
	check(A.key_access(H), "and does with it")
	var/obj/item/weapon/key/other = outbreak_car_key(owx + 9, owy, H)
	qdel(K)
	check(!A.key_access(H), "but not with another car's")
	qdel(other)
	// The wires.
	H.survivor.skills["electrical"] = 200
	H.survivor.skills["mechanics"] = 200
	var/tries = 0
	while (tries < 12 && !A.hotwire(H))
		tries++
	check(A.ignition == IGNITION_WIRED && A.key_access(H), "somebody who knows how starts it by its wires ([tries] failed)")

	// The tank.
	var/obj/item/weapon/reagent_containers/tank = A.engine.fueltank
	tank.reagents.clear_reagents()
	tank.reagents.add_reagent("gasoline", 30)
	var/obj/item/weapon/reagent_containers/glass/barrel/jerrycan/can = new(H.loc)
	can.reagents.clear_reagents()
	H.put_in_active_hand(can)
	var/obj/structure/vehicleparts/frame/at_tank = locate() in get_turf(tank)
	H.forceMove(get_step(at_tank, SOUTH))
	H.a_intent = I_HELP
	outbreak_work_on(can, at_tank, H)
	check(can.reagents.get_reagent_amount("gasoline") > 25 && tank.reagents.total_volume < 1, "a can empties its tank ([can.reagents.total_volume] in the can, [tank.reagents.total_volume] left)")
	H.drop_from_inventory(can)
	qdel(can)
	tank.reagents.add_reagent("gasoline", 30)

	// Driving it.
	for (var/turf/T in block(open.x - 6, open.y - 3, 1, open.x + 40, open.y + 4, 1))
		streamed_ground.require(streamed_ground.world_x(T), streamed_ground.world_y(T))
		for (var/obj/thing in T) // any storey
			if (!streamed_ground.aboard[thing] && !istype(thing, /atom/movable/lighting_overlay) && !istype(thing, /obj/structure/vehicleparts) && !(locate(/obj/structure/vehicleparts/frame) in T))
				qdel(thing)
		if (istype(T, /turf/floor/beach/water))
			new /turf/floor/grass(T)
	var/obj/structure/bed/chair/drivers/D = null
	for (var/obj/structure/vehicleparts/frame/one in A.components)
		D = D || (locate(/obj/structure/bed/chair/drivers) in one.loc)
	H.forceMove(D.loc)
	D.buckle_mob(H)
	check(A.driver == H && D.wheel.loc == H, "a survivor sits at the wheel")
	check(!findtext(json_encode(O.person_record(H)), "vehicleparts/wheel"), "and does not take it along when written down")
	A.engine_state = 100
	D.wheel.attack_self(H)
	check(A.engine.on, "the engine starts")
	var/list/controls = A.mfd_drive_controls(TANK_STATION_DRIVER)
	check(("Sound the horn" in controls) && ("Heater on" in controls) && ("Listen to the radio" in controls), "the dashboard has a horn, a heater and a radio")
	A.dashboard_work(H, "Heater on")
	check(get_temp(H) == 20, "the heater warms who sits in it ([get_temp(H)])")
	A.dashboard_work(H, "Listen to the radio")
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(open.x + 30, open.y + 6, 1))
	Z.goal_until = 0
	A.dashboard_work(H, "Sound the horn")
	check(Z.goal_until > world.time, "the dead hear the horn")
	Z.goal_until = 0
	A.next_engine_noise = 0
	Z.forceMove(locate(A.x + 6, A.y + 5, 1))
	A.outbreak_heard()
	check(Z.goal_until > world.time, "and the engine")
	qdel(Z)
	var/turf/was = get_turf(A)
	var/mob/living/simple_animal/hostile/human/zombie/walker/ahead = walker(locate(open.x + 8, open.y, 1), WEST)
	var/hull = json_encode(F.w_front)
	D.wheel.attack_self(H)
	D.wheel.attack_self(H)
	var/until = world.time + 150
	while (world.time < until && A.x < open.x + 14)
		sleep(1)
	check(A.x > was.x + 6, "it drives ([A.x - was.x] tiles, gear [A.currentspeed])")
	check(QDELETED(ahead) || ahead.health < 90, "and hurts the dead it hits ([QDELETED(ahead) ? "killed" : ahead.health])")
	say("front before [hull], after [json_encode(F.w_front)]")
	A.currentspeed = 0
	A.moving = FALSE
	sleep(20)

	// One of the dead at the glass.
	var/turf/beside = get_step(get_step(H, NORTH), NORTH)
	for (var/way in list(NORTH, SOUTH))
		var/turf/T = get_step(H, way)
		if (!(locate(/obj/structure/vehicleparts/frame) in T))
			beside = T
	Z = walker(beside)
	check(Z.car_between(H), "the doors of a car keep the dead from who sits in it")
	var/hurt = H.getBruteLoss()
	var/smashed = 0
	// Any one blow can break in, so three goes at the same car are counted together.
	var/obj/structure/vehicleparts/frame/cabin = Z.car_between(H)
	var/list/whole = list()
	for (var/side in list("front", "back", "left", "right"))
		var/list/wall = cabin?.wall_list(side)
		whole[side] = wall?.Copy()
	for (var/go in 1 to 3)
		if (go > 1)
			for (var/side in whole)
				var/list/wall = whole[side]
				cabin.set_wall_list(side, wall?.Copy())
			check(Z.car_between(H), "whole again, the car keeps the dead out again")
		for (var/n in 1 to 300)
			var/obj/structure/vehicleparts/frame/between = Z.car_between(H)
			if (!between)
				break
			smashed++
			Z.beat_car(between, get_dir(between, Z))
		check(!Z.car_between(H), "until they break the glass")
	check(smashed > 3 && H.getBruteLoss() == hurt, "which takes more than a blow a time ([smashed] blows for 3)")
	qdel(Z)
	A.alarmed = TRUE
	A.ignition = IGNITION_KEY
	A.engine.on = FALSE
	A.break_in()
	check(A.alarm_ringing(), "its alarm goes off when somebody breaks in")
	A.ignition = IGNITION_WIRED
	A.engine.on = TRUE
	A.ring_alarm()
	check(!A.alarm_ringing(), "until its engine runs")
	A.engine.on = FALSE
	A.battery_charge = 60
	var/obj/item/weapon/wirecutters/cutters = new(H)
	for (var/obj/item/weapon/key/one as anything in keys_on(H))
		qdel(one)
	A.ignition = IGNITION_KEY
	A.alarm_until = 0
	F.alarm_attackby(cutters, H)
	var/obj/structure/vehicleparts/frame/under = locate() in H.loc
	H.a_intent = I_HELP
	H.put_in_any_hand_if_possible(cutters)
	check(under.alarm_attackby(cutters, H) && !A.alarmed && A.alarm_ringing() && (locate(/obj/item/car_alarm) in H.contents + H.loc.contents), "it is cut out from inside, and rings when a thief does it (out [!A.alarmed], ringing [A.alarm_until - world.time], key [A.key_access(H)], battery [A.battery_charge])")
	var/obj/item/car_alarm/spare = locate() in H.contents + H.loc.contents
	A.alarm_until = 0
	check(under.alarm_attackby(spare, H) && A.alarmed && QDELETED(spare), "and wired in again")
	A.alarmed = FALSE
	A.ignition = IGNITION_WIRED

	// The ground goes and comes back.
	D.wheel.secondary_attack_self(H)
	A.engine.on = FALSE
	check(O.put_away("probedriver"), "a driver whose player left is put away")
	check(!QDELETED(D.wheel) && D.wheel.loc == D && !D.buckled_mob && !A.driver, "and the wheel stays in the car")
	var/turf/boot = null
	for (var/obj/structure/vehicleparts/frame/one in A.components)
		if (locate(/obj/structure/table/carboot) in one.loc)
			boot = one.loc
	new /obj/item/weapon/wrench(boot || get_turf(A))
	var/list/facts = list(streamed_ground.world_x(A), streamed_ground.world_y(A), A.dir, A.reg_number, A.doorcode, A.ignition, round(A.battery_charge), round(tank.reagents.total_volume, 0.1), A.components.len, A.wheels.len, A.color)
	var/list/walls = list()
	for (var/obj/structure/vehicleparts/frame/one in A.components)
		walls += json_encode(list(streamed_ground.world_x(one), streamed_ground.world_y(one), one.door_unlocked, one.w_front, one.w_back, one.w_left, one.w_right))
	var/turf/stood = get_turf(A)
	var/stood_wx = streamed_ground.world_x(stood)
	var/stood_wy = streamed_ground.world_y(stood)
	check(empty(), "its ground unloads")
	A = null
	for (var/obj/structure/vehicleparts/part in world)
		if (QDELETED(part))
			continue
		failures += "a part of it is still there ([part.type] at [part.x],[part.y],[part.z] in [part.loc?.type], [QDELETED(part)], it stood at [stood_wx],[stood_wy])"
		break
	stood = streamed_ground.turf_at(stood_wx, stood_wy)
	streamed_ground.extra_visitors = list(stood)
	settle()
	F = outbreak_car_frame(stood)
	A = F?.axis
	check(A, "and brings it back")
	if (A)
		tank = A.engine?.fueltank
		var/list/now = list(streamed_ground.world_x(A), streamed_ground.world_y(A), A.dir, A.reg_number, A.doorcode, A.ignition, round(A.battery_charge), round(tank?.reagents?.total_volume, 0.1), A.components.len, A.wheels.len, A.color)
		check(json_encode(now) == json_encode(facts), "as it was ([json_encode(facts)] and [json_encode(now)])")
		var/list/walls_now = list()
		for (var/obj/structure/vehicleparts/frame/one in A.components)
			walls_now += json_encode(list(streamed_ground.world_x(one), streamed_ground.world_y(one), one.door_unlocked, one.w_front, one.w_back, one.w_left, one.w_right))
		check(length(walls - walls_now) == 0, "with its broken glass ([walls.len - length(walls & walls_now)] frames differ)")
		check(locate(/obj/item/weapon/wrench) in range(4, stood), "and what lay in it")
		H = survivor("probeagain", stood)
		check(A.key_access(H), "and still starts without a key")
		O.present -= "probeagain"
		qdel(H)

	// The county's own.
	empty()
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/total = 0
	var/bad = 0
	for (var/spot in 1 to 5)
		var/list/at = list(list(C.x, C.y), list(C.x1 + 60, C.y1 + 90), list(C.x2 - 70, C.y2 - 60), list(C.x1 + 80, C.y2 - 80), list(C.x2 + 60, C.y))[spot]
		streamed_ground.extra_visitors = list(streamed_ground.turf_at(at[1], at[2]))
		settle()
		var/list/found = cars_left()
		say("cars about [at[1]],[at[2]]: [found[1]], [found[2]] not whole")
		total += found[1]
		bad += found[2]
		check(!print_changed(), "ground with cars is as it was made")
		empty()
	check(total >= 12 && !bad, "cars stand about the county ([total]), all whole")
	// Its highways: how much of them is open.
	var/open_road = 0
	var/road_tiles = 0
	var/list/road = C.roads[1]
	var/along = road[5]
	for (var/at in (along ? road[1] : road[2]) to (along ? road[3] : road[4]) step 1)
		var/x = along ? at : road[1] + 2
		var/y = along ? road[2] + 2 : at
		if (x < 1 || y < 1 || x > streamed_ground.width || y > streamed_ground.height || (C.x1 && x >= C.x1 && x <= C.x2 && y >= C.y1 && y <= C.y2))
			continue
		var/datum/ground_square/S = new(round((x - 1) / GROUND_SQUARE), round((y - 1) / GROUND_SQUARE))
		county.turn_to(S)
		var/index = (y - county.bottom - 1) * GROUND_SQUARE + x - county.left
		road_tiles++
		if (county.here.cars["[index]"] || county.here.props[index])
			continue
		open_road++
	say("the middle of a highway: [open_road] of [road_tiles] tiles open")
	check(road_tiles > 40 && open_road > road_tiles * 0.93, "one can drive down the middle of a highway")

/// Asks whoever runs this for a picture of the client's window.
/datum/outbreak_probe/proc/picture(name, wait = 30)
	sleep(wait)
	text2file("now", "want_[name]")
	var/until = REALTIMEOFDAY + 600
	while (!fexists("got_[name]") && REALTIMEOFDAY < until)
		sleep(2)

/// Lets the dead go after what they hear for time while the caller goes on. They see nobody.
/datum/outbreak_probe/proc/keep_the_dead_going(time)
	set waitfor = FALSE
	var/datum/outbreak/O = outbreak()
	for (var/until = world.time + time, world.time < until, sleep(world.tick_lag))
		O.dead.people = list()
		O.dead.step_all()

/// Asks for a picture or film while the caller goes on.
/datum/outbreak_probe/proc/picture_meanwhile(name)
	set waitfor = FALSE
	picture(name)

/// Waits for a client, for the parts that need one. Returns it, or null.
/datum/outbreak_probe/proc/viewer()
	text2file("ready", "ready.txt")
	outbreak().dead.still = TRUE
	var/until = REALTIMEOFDAY + 2400
	while (!clients.len && REALTIMEOFDAY < until)
		sleep(5)
	check(clients.len, "a client joined")
	sleep(80)
	daylight(1)
	return clients.len ? clients[1] : null

/// Turns the tilted view of H to bearing and waits for it.
/datum/outbreak_probe/proc/turn_view(mob/living/human/H, bearing)
	var/datum/free_view/V = H.client.free_view_get()
	V.held = 0
	V.turn_to(bearing, 60)
	sleep(35)

/// For a real client to look at (docs/outbreak.md): cars in the 2.5D view, untouched, real and with somebody in them.
/datum/outbreak_probe/proc/look_cars()
	var/client/player = viewer()
	if (!player)
		return
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 14)
	var/mob/living/human/H = survivor("probelook", open)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	left_car(1, locate(open.x - 8, open.y + 4, 1), NORTH)
	left_car(2, locate(open.x - 4, open.y + 4, 1), SOUTH)
	left_car(4, locate(open.x + 6, open.y + 4, 1), EAST)
	var/obj/structure/outbreak_car/P = left_car(5, locate(open.x + 8, open.y - 1, 1), EAST)
	P.wake()
	P = left_car(6, locate(open.x - 3, open.y - 4, 1), EAST)
	P.wake()
	walker(locate(open.x + 2, open.y + 2, 1))
	walker(locate(open.x + 6, open.y - 3, 1))
	sleep(20)
	for (var/obj/structure/vehicleparts/frame/F in range(10, open))
		say("[F.axis?.name] [F.x-open.x],[F.y-open.y] roof [F.roof?.icon_state] over [F.override_roof_icon] no [F.noroof] w [F.w_front[1]]|[F.w_back[1]]|[F.w_left[1]]|[F.w_right[1]] wheel [!!F.mwheel]")
	picture("flat")
	H.client.tilt_view(TRUE)
	for (var/bearing in list(0, 40, 130, 250))
		turn_view(H, bearing)
		picture("b[bearing]")
	var/obj/structure/vehicleparts/frame/F = outbreak_car_frame(locate(open.x - 4, open.y - 4, 1))
	for (var/obj/structure/vehicleparts/frame/one in F.axis.components)
		var/obj/structure/bed/chair/drivers/D = locate() in one.loc
		if (D)
			H.forceMove(D.loc)
			D.buckle_mob(H)
	turn_view(H, 0)
	picture("seated")
	turn_view(H, 40)
	picture("seated40")

/// Returns what view V drew car part A from last, as text.
/datum/outbreak_probe/proc/car_look_text(datum/free_view/V, obj/structure/A)
	var/list/had = V.solids[A]
	return had ? had[2] : null

/// For a real client to look at (docs/outbreak.md): cars facing all four ways with people getting in, tilted, from four sides; then doors that shut.
/datum/outbreak_probe/proc/look_boarding()
	var/client/player = viewer()
	if (!player)
		return
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 14)
	var/mob/living/human/H = survivor("probelook", open)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	var/list/doors = list()
	var/n = 0
	for (var/way in list(NORTH, EAST, SOUTH, WEST))
		n++
		var/turf/T = locate(open.x + (n == 1 || n == 4 ? -5 : 4), open.y + (n < 3 ? 4 : -4), 1)
		var/obj/structure/outbreak_car/P = left_car(n == 2 ? 1 : 2, T, way)
		var/obj/structure/vehicleparts/axis/A = P.wake()
		var/in_it = 0
		for (var/obj/structure/vehicleparts/frame/F in A.components)
			if (F.opening_walls().len)
				doors += F
				F.door_unlocked = TRUE
				F.set_doors_open(TRUE)
			var/obj/structure/bed/chair/S = locate() in F.loc // any storey
			if (!S)
				continue
			in_it++
			if (in_it > 3)
				continue
			var/mob/living/human/M = survivor("probe[n][in_it]", F.loc)
			if (in_it == 1)
				S.buckle_mob(M)
			else if (in_it == 2)
				M.set_dir(turn(way, 90)) // who has just stepped in
	// Two on one tile: the one farther north inside it is behind.
	var/mob/living/human/first = survivor("probeback", locate(open.x + 1, open.y - 1, 1))
	var/mob/living/human/second = survivor("probefront", first.loc)
	second.step_y = 0
	first.step_y = 14
	first.set_dir(NORTH)
	sleep(20)
	picture("flat")
	H.client.tilt_view(TRUE)
	for (var/bearing in list(0, 45, 90, 180, 270, 320))
		turn_view(H, bearing)
		picture("b[bearing]")
	turn_view(H, 0)
	for (var/obj/structure/vehicleparts/frame/F in doors)
		F.set_doors_open(FALSE)
	picture("shut")
	// To film: people step in on both sides of each car, and its doors shut behind them.
	for (var/round in 1 to 4)
		for (var/obj/structure/vehicleparts/frame/F in doors)
			var/obj/structure/bed/chair/S = locate() in F.loc // any storey
			if (!S)
				continue
			for (var/side in list("left", "right"))
				var/list/wall = F.wall_list(side)
				var/way = turn(F.dir, side == "left" ? 90 : -90)
				if (!wall || wall[1] != "none" && !(wall in F.opening_walls()))
					continue
				for (var/mob/living/human/M in F.loc) // any storey
					M.buckled?.unbuckle_mob()
					M.forceMove(get_step(F, way))
			F.set_doors_open(TRUE)
		sleep(15)
		var/list/going = list()
		for (var/obj/structure/vehicleparts/frame/F in doors)
			for (var/way in cardinal)
				for (var/mob/living/human/M in get_step(F, way)) // any storey
					if (findtext(M.persistence_owner_ckey, "probe") == 1 && M != H && M != first && M != second && !M.buckled && !(M in going))
						going[M] = turn(way, 180)
		// In, across to the other seat, and out there.
		for (var/step_no in 1 to 3)
			for (var/mob/living/human/M in going)
				step(M, going[M])
			sleep(8)
		var/datum/free_view/V = H.client.free_view_get()
		for (var/obj/structure/vehicleparts/frame/F in doors)
			if (F.tilt_car_low())
				continue
			check(findtext(car_look_text(V, F), "doorway"), "the client sees an open door of [F.axis.name]")
			F.set_doors_open(FALSE)
			F.set_doors_open(TRUE)
			var/obj/structure/bed/chair/S = locate() in F.loc // any storey
			check(!S || V.shown[S]?[FREE_PIC_STANDS], "with its seat standing behind it in the same tick")
			F.set_doors_open(FALSE)
			check(!findtext(car_look_text(V, F), "doorway"), "and sees it shut in the same tick")
		for (var/obj/structure/vehicleparts/frame/F in doors)
			F.set_doors_open(FALSE)
		sleep(15)

/// For a real client to look at (docs/outbreak.md): a street, a house, a highway and the dead, tilted.
/datum/outbreak_probe/proc/look()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/client/player = viewer()
	if (!player)
		return
	// The drive of a house with a car on it.
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/turf/drive = null
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (drive || county.planned_district(C, column, row) != "residential" || county.district_at(C, column, row) == "country")
				continue
			var/datum/zombie_city_generator/block/G = county.block_plan(C, column, row)
			if (G.parked.len)
				var/list/corner = G.parked[1]
				drive = streamed_ground.turf_at(C.columns[column][1] + C.columns[column][2] + corner[1] - 1, C.rows[row][1] + C.rows[row][2] + corner[2] - 1)
	streamed_ground.extra_visitors = list(drive)
	settle(3000)
	var/turf/stand = null
	for (var/turf/T in range(3, drive))
		if (!O.turf_blocked(T) && !istype(get_area(T), /area/caribbean/outbreak/indoors))
			stand = T
	var/mob/living/human/H = survivor("probelook", stand)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	sleep(50)
	say("the client has a body at [H.x],[H.y] ([!!H.client])")
	for (var/n in 1 to 5)
		walker(locate(H.x - 6 + n * 2, H.y - 3 - n % 2, 1), pick(NORTH, SOUTH, EAST, WEST))
	picture("flat")
	H.client.tilt_view(TRUE)
	picture("tilted")
	turn_view(H, 45)
	picture("turned")
	turn_view(H, 0)
	// In a house.
	for (var/turf/T in range(14, H))
		if (istype(get_area(T), /area/caribbean/outbreak/indoors) && !O.turf_blocked(T) && !T.density)
			H.forceMove(T)
			break
	picture("inside")
	// A highway, and the middle of town.
	var/list/road = C.roads[1]
	H.forceMove(streamed_ground.turf_at(round((road[1] + road[3]) / 2), round((road[2] + road[4]) / 2)))
	sleep(50)
	settle()
	picture("highway")
	H.forceMove(streamed_ground.turf_at(C.x, C.y))
	sleep(50)
	settle()
	picture("town")
	daylight(0.25)
	picture("night")

/// For a real client: the dead walking, at each kind of blow, feeding, crawling and as bodies, flat and in the turned 2.5D view.
/datum/outbreak_probe/proc/look_dead()
	var/client/player = viewer()
	if (!player)
		return
	outbreak().dead.still = TRUE
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 12)
	var/mob/living/human/H = survivor("probelook", locate(open.x, open.y - 4, 1))
	H.key = player.key
	streamed_ground.extra_visitors = list()
	sleep(50)
	for (var/view in 1 to 2)
		if (view == 2)
			H.client.tilt_view(TRUE)
			turn_view(H, 45)
		var/list/row = list()
		for (var/n in 1 to 8)
			var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(open.x - 9 + n * 2, open.y, 1), pick(cardinal))
			Z.next_act = INFINITY
			row += Z
		for (var/n in 1 to 6)
			for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in row)
				Z.move_to_delay = 8
				step(Z, n <= 3 ? NORTH : EAST)
			sleep(4)
			if (n == 3 || n == 6)
				picture("walk[n]_[view]", 1)
			sleep(4)
		var/list/acts = list("dead claw", "dead bite", "dead hold", "dead pound", "dead swipe", "dead sway", "dead twitch", "dead sniff")
		for (var/n in 1 to 8)
			var/mob/living/simple_animal/hostile/human/zombie/walker/Z = row[n]
			Z.dir = cardinal[n % 4 + 1]
			Z.limb_act(acts[n])
		sleep(3)
		picture("acts_[view]", 1)
		sleep(20)
		for (var/n in 1 to 3)
			var/mob/living/simple_animal/hostile/human/zombie/walker/Z = row[n]
			Z.set_pose(WALKER_DOWN, 100)
		var/mob/living/simple_animal/hostile/human/zombie/walker/eater = row[4]
		var/mob/living/human/meal = survivor("probemeal[view]", get_step(eater, EAST))
		meal.death()
		eater.feed_on(meal)
		var/mob/living/simple_animal/hostile/human/zombie/walker/crawler = row[6]
		crawler.pose = WALKER_CRAWLING
		crawler.draw_pose()
		step(crawler, EAST)
		for (var/n in 7 to 8)
			var/mob/living/simple_animal/hostile/human/zombie/walker/Z = row[n]
			Z.death()
		sleep(15)
		picture("down_[view]", 1)
		for (var/one in row)
			qdel(one)
		qdel(meal)

/// Returns a spot on a street with houses in town C, as list(x, y), or null.
/datum/ground_source/outbreak/proc/homes_near(datum/outbreak_cell/C)
	for (var/column in 2 to C.columns.len - 2)
		for (var/row in 2 to C.rows.len - 2)
			if (district_at(C, column, row) == "residential" && !C.specials["[column],[row]"])
				return list(round((C.columns[column][1] + C.columns[column + 1][1]) / 2), C.rows[row][1] + 1)

/// For a real client to look at (docs/outbreak.md): the front of a house, tilted, with its door shut and open.
/datum/outbreak_probe/proc/look_doors()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/client/player = viewer()
	if (!player)
		return
	var/list/homes = county.homes_near(county.middle_towns(1)[1])
	var/turf/street = streamed_ground.turf_at(homes[1], homes[2])
	streamed_ground.extra_visitors = list(street)
	settle(3000)
	var/obj/structure/simple_door/door = null
	var/way = 0
	for (var/obj/structure/simple_door/D in range(24, street))
		for (var/d in cardinal)
			var/turf/S = get_step(D, d)
			if (!istype(get_area(S), /area/caribbean/outbreak/indoors) && istype(get_area(get_step(D, turn(d, 180))), /area/caribbean/outbreak/indoors) && !outbreak().turf_blocked(S))
				door = D
				way = d
		if (door && way == SOUTH)
			break
	check(door, "there is a front door")
	if (!door)
		return
	var/turf/stand = door.loc
	for (var/n in 1 to 3)
		if (!outbreak().turf_blocked(get_step(stand, way)))
			stand = get_step(stand, way)
	var/mob/living/human/H = survivor("probelook", stand)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	sleep(50)
	H.client.tilt_view(TRUE)
	var/list/bearings = list("ahead" = dir2angle(turn(way, 180)), "aslant" = dir2angle(turn(way, 180)) + 40)
	for (var/name in bearings)
		turn_view(H, bearings[name])
		picture("[name]_shut")
		door.Open()
		picture("[name]_open")
		var/datum/free_view/V = H.client.free_view_get()
		check(door_in_view(V, door) == "open", "the client sees the door open ([door_in_view(V, door)])")
		door.Close()
		check(!door.density && door_in_view(V, door) == "shut", "and shut as soon as it swings shut ([door_in_view(V, door)])")
		check(door.door_fling_open() && door_in_view(V, door) == "open", "and open when it is thrown back ([door_in_view(V, door)])")
		door.Close()
		for (var/n in 1 to 40)
			if (door.density)
				break
			sleep(world.tick_lag)
		check(door.density && door_in_view(V, door) == "shut", "it stays so once it is shut ([door_in_view(V, door)])")
		sleep(10)
		door.Open()
		check(door_in_view(V, door) == "shut", "an opening one is shut until one can pass ([door_in_view(V, door)])")
		for (var/n in 1 to 40)
			if (!door.density)
				break
			sleep(world.tick_lag)
		check(!door.density && door_in_view(V, door) == "open", "and open in that tick ([door_in_view(V, door)])")
		sleep(10)
		door.Close()

/// Returns how view V shows a door in a wall just now: "shut" in the wall, "open" by itself with the wall going on over it, or what doesn't fit.
/datum/outbreak_probe/proc/door_in_view(datum/free_view/V, obj/structure/simple_door/door)
	var/list/had = V.solids[door]
	var/list/wall = V.raised[door.loc]
	if (!had || !wall)
		return "nothing"
	var/alone = !!had[3][1][8]
	var/low = 0 // sides of the wall that go down to the ground, and those that only go on over the door
	var/high = 0
	for (var/list/piece in wall[2])
		if (!(piece[1] in V.owner.images))
			return "a wall that isn't sent"
		if (piece[2] in list("front", "left", "right", "back"))
			if (piece[3] < TILT_DOOR)
				low++
			else
				high++
	for (var/list/piece in had[3])
		if (!(piece[1] in V.owner.images))
			return "a door that isn't sent"
	return alone && !low && high ? "open" : !alone && low ? "shut" : "alone [alone], low [low], high [high]"

/// For a real client to look at (docs/outbreak.md): houses, tilted, from outside and inside, and car wrecks.
/datum/outbreak_probe/proc/look_walls()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/client/player = viewer()
	if (!player)
		return
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/turf/open = null
	streamed_ground.extra_visitors = list(streamed_ground.turf_at(C.x, C.y))
	settle(3000)
	// Before a wall with windows that faces the viewer.
	for (var/obj/structure/window/W in range(30, streamed_ground.turf_at(C.x, C.y, FALSE)))
		var/turf/S = locate(W.x, W.y - 3, 1)
		if (S && !outbreak().turf_blocked(S) && !istype(get_area(S), /area/caribbean/outbreak/indoors) && istype(get_area(locate(W.x, W.y + 1, 1)), /area/caribbean/outbreak/indoors))
			open = S
			break
	var/mob/living/human/H = survivor("probelook", open)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	sleep(50)
	check(H.client.view_squash != 1, "a survivor starts in the tilted view")
	check(H.client.free_view.bearing_now() == 45, "turned an eighth ([H.client.free_view.bearing_now()])")
	H.client.tilt_view_verb()
	sleep(20)
	check(H.client.view_squash == 1, "and can turn it off")
	check(!H.client.free_view || !H.client.free_view.bearing_now(), "which puts north at the top")
	H.client.tilt_view_verb()
	sleep(20)
	check(H.client.view_squash != 1 && H.client.free_view.bearing_now() == 45, "and on again, turned as before")
	H.client.tilt_view_verb()
	sleep(20)
	picture("w_flat")
	H.client.tilt_view(TRUE)
	for (var/bearing in list(0, 45, 90))
		turn_view(H, bearing)
		picture("w[bearing]")
	// In the largest room nearby.
	var/turf/best = null
	var/most = 0
	for (var/turf/T in range(16, H))
		if (!istype(get_area(T), /area/caribbean/outbreak/indoors) || outbreak().turf_blocked(T) || T.density)
			continue
		var/open_round = 0
		for (var/turf/N in range(2, T))
			open_round += !N.density && !outbreak().turf_blocked(N)
		if (open_round > most)
			most = open_round
			best = T
	if (best)
		H.forceMove(best)
	turn_view(H, 0)
	picture("w_in")
	turn_view(H, 45)
	picture("w_in45")
	// A street of houses, and a wreck of each kind.
	var/list/homes = county.homes_near(C)
	if (length(homes))
		H.forceMove(streamed_ground.turf_at(homes[1], homes[2]))
		streamed_ground.extra_visitors = list()
		settle(1500)
		sleep(30)
	turn_view(H, 0)
	picture("w_homes")
	turn_view(H, 45)
	var/n = 0
	for (var/kind in list(/obj/structure/props/car_wreck, /obj/structure/props/car_wreck/alt, /obj/structure/props/car_wreck/vertical, /obj/structure/props/car_wreck/van, /obj/structure/props/car_wreck/van/alt, /obj/structure/props/car_wreck/truck))
		new kind(locate(H.x - 8 + (n % 3) * 5, H.y - 5 + round(n / 3) * 4, 1))
		n++
	walker(locate(H.x + 1, H.y - 2, 1), SOUTH)
	picture("w_wrecks45")
	turn_view(H, 0)
	picture("w_wrecks")
	turn_view(H, 200)
	picture("w_wrecks200")

// ---------------------------------------------------------------- farms, wild animals, tracks and foraging

/mob/living/human/foraging_connected()
	return TRUE

/// Returns every living animal that is not one of the dead.
/datum/outbreak_probe/proc/animals()
	. = list()
	for (var/mob/living/simple_animal/A in living_mob_list)
		if (!istype(A, /mob/living/simple_animal/hostile/human) && A.stat != DEAD && A.z)
			. += A

/datum/outbreak_probe/proc/country()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	// The spawner has nothing to walk over on a map like this.
	if (!ecology_spawner)
		ecology_spawner = new
	ecology_spawner.enabled = TRUE
	ecology_spawner.build_index()
	check(land_wildlife_on_demand(), "wild animals come around people")
	// Farms.
	var/farms = 0
	var/penned = 0
	var/mob/living/simple_animal/milker
	for (var/datum/outbreak_cell/C in county.middle_towns(6))
		for (var/list/lot in C.lots)
			if (lot[5] != "farm" || farms >= 6)
				continue
			farms++
			var/turf/middle = streamed_ground.turf_at(lot[1] + 23, lot[2] + 20)
			streamed_ground.extra_visitors = list(middle)
			settle()
			var/here = 0
			for (var/mob/living/simple_animal/A in range(26, middle))
				if (istype(A, /mob/living/simple_animal/hostile/human))
					continue
				here++
				if (!milker && istype(A, /mob/living/simple_animal/cattle/cow))
					milker = A
			var/fences = 0
			for (var/obj/structure/grille/fence/picket/F in range(26, middle))
				fences++
			if (here)
				penned++
				check(fences >= 40, "a pen has a fence all round ([fences] pieces)")
				check(locate(/obj/structure/simple_door/fence/picket) in range(26, middle), "a pen has a gate")
				check(locate(/obj/structure/hay_bale) in range(26, middle), "a pen has hay")
			say("farm at [middle.x],[middle.y]: [here] animals, [fences] fences")
	check(farms >= 3 && penned >= 1, "[penned] of [farms] farms keep animals")

	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 12)
	// A cow with milk in it, frightened by a shot.
	var/mob/living/simple_animal/cattle/cow/cow = new(open)
	cow.udder.add_reagent("milk", 20)
	var/obj/item/weapon/reagent_containers/glass/bucket/pail = new(locate(open.x, open.y - 1, 1))
	var/mob/living/human/H = survivor("farmer", locate(open.x, open.y - 1, 1), "Farmer")
	cow.try_milk(pail, H, cow.udder)
	check(pail.reagents.get_reagent_amount("milk") > 0, "a calm cow gives milk")
	var/milk = pail.reagents.get_reagent_amount("milk")
	outbreak_noise(locate(open.x + 10, open.y, 1), 60)
	O.work_animals()
	check(cow.is_upset(), "a shot upsets a cow")
	cow.try_milk(pail, H, cow.udder)
	check(pail.reagents.get_reagent_amount("milk") == milk, "an upset cow gives none")
	check(!animal_product_factor(cow), "and makes none")
	for (var/n in 1 to 8)
		cow.soothe(H)
	check(!cow.is_upset(), "petting calms it")
	outbreak_noise(locate(open.x + 10, open.y, 1), 8)
	O.work_animals()
	check(!cow.is_upset(), "talk does not upset it")
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(open.x + 3, open.y, 1))
	O.dead.walkers |= Z
	O.work_animals()
	check(cow.is_upset(), "one of the dead upsets it")
	qdel(Z)
	qdel(cow)

	// Wild animals, where the visitor is.
	var/datum/on_demand_population/land_wildlife/wild = on_demand_population(/datum/on_demand_population/land_wildlife)
	wild.cycle(list(open))
	var/list/kinds = list()
	var/placed = 0
	for (var/attempt in 1 to 12)
		var/turf/T = open_ground()
		streamed_ground.extra_visitors = list(open, T)
		settle()
		wild.cycle(list(T))
		for (var/mob/living/simple_animal/A in range(34, T))
			if (A.on_demand_transient)
				placed++
				kinds[initial(A.name)]++
	say("wild animals around 12 places: [json_encode(kinds)]")
	check(placed >= 12, "wild animals live around people ([placed])")
	for (var/name in list("cow", "bull", "sheep", "horse", "goat", "pig", "chicken"))
		check(!kinds[name], "no wild [name]")
	var/mob/living/simple_animal/some
	for (var/mob/living/simple_animal/A in animals())
		if (A.on_demand_transient)
			some = A
			break
	check(some && ground_ignores(some), "a wild animal holds no ground")
	some?.death()
	check(some && !ground_ignores(some), "a carcass does")

	// Tracks.
	var/mob/living/simple_animal/deer/male/deer = new(open)
	deer.on_demand_transient = TRUE
	O.work_animals()
	var/before = O.signs.len
	deer.forceMove(locate(open.x + 6, open.y, 1))
	O.work_animals()
	check(O.signs.len == before + 1, "a deer that walks leaves tracks")
	var/obj/effect/animal_sign/S = O.signs[O.signs.len]
	check(S.dir == EAST && S.animal == initial(deer.name), "they point its way")
	S.left_at = world.time - 20 MINUTES
	O.next_sign_check = 0
	O.work_signs()
	check(QDELETED(S), "they fade")
	qdel(deer)

	// Foraging as you walk.
	season = SEASON_SUMMER
	var/turf/start = null
	for (var/attempt in 1 to 40)
		start = open_ground()
		streamed_ground.extra_visitors = list(start)
		settle()
		if (foraging_site(start))
			break
	H.forceMove(start)
	H.forage_start()
	check(H.forage_search, "the search begins")
	var/datum/forage_search/search = H.forage_search
	var/few = search.reach()
	var/first = 0
	for (var/n in 1 to 12)
		search.notice()
	first = search.finds.len
	H.stats["farming"] = list(220, 220)
	check(search.reach() > few, "skill lets them see further ([few] to [search.reach()])")
	for (var/n in 1 to 12)
		search.notice()
	say("finds: [first] without skill, [search.finds.len] with it, within [search.reach()] tiles")
	check(search.finds.len > first, "and find more")
	var/list/where = list()
	for (var/key in search.finds)
		var/obj/effect/forage_find/F = search.finds[key]
		where[key] = F.path
	var/key = search.finds[1]
	var/obj/effect/forage_find/F = search.finds[key]
	var/turf/lies = F.loc
	var/path = F.path
	H.forceMove(lies)
	H.drop_l_hand()
	H.drop_r_hand()
	var/left = foraging_available(lies)
	check(F.take(H), "a find can be picked up")
	check(istype(H.get_active_hand(), path) || locate(path) in lies, "and is what it looked like ([path])")
	check(foraging_available(lies) == left - 1, "the patch has one less")
	H.forceMove(start)
	H.forage_stop()
	check(!H.forage_search, "the search ends")
	H.forage_start()
	search = H.forage_search
	for (var/n in 1 to 25)
		search.notice()
	var/same = 0
	for (var/spot in search.finds)
		var/obj/effect/forage_find/again = search.finds[spot]
		if (where[spot] == again.path)
			same++
	check(same >= length(where) - 6 && same, "searching again shows the same finds ([same] of [length(where)])")
	H.forage_stop()
	// In town.
	var/datum/outbreak_cell/town = county.middle_towns(1)[1]
	var/turf/street = streamed_ground.turf_at(town.columns[3][1] - 2, town.rows[3][1] + 1)
	streamed_ground.extra_visitors = list(street)
	settle()
	H.forceMove(street)
	H.forage_start()
	search = H.forage_search
	for (var/n in 1 to 25)
		search.notice()
	var/rubbish = 0
	for (var/spot in search.finds)
		var/obj/effect/forage_find/thing = search.finds[spot]
		if (thing.category == FORAGE_RUBBISH)
			rubbish++
	check(rubbish, "things lie about in the streets ([rubbish] of [search.finds.len])")
	H.forage_stop()

/// Trailers and tents, on ground that goes and comes back.
/datum/outbreak_probe/proc/camping()
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 14)
	var/obj/structure/outbreak_car/P = left_car(3, open, NORTH)
	P.wake()
	sleep(5)
	var/obj/structure/vehicleparts/frame/F = outbreak_car_frame(open)
	var/obj/structure/vehicleparts/axis/A = F?.axis
	check(A, "a car stands there")
	if (!A)
		return
	var/obj/structure/closet/crate/rover_trailer/goods/livestock/box = new(locate(open.x, open.y - 3, 1))
	for (var/turf/T in range(3, box))
		if (get_dist(T, F) > 1 && !(locate(/obj/structure/vehicleparts) in T))
			var/obj/structure/vehicleparts/frame/near = box.nearest_frame(A)
			if (near && get_dist(T, near) == 1)
				box.forceMove(T)
				break
	check(box.vehicle_beside() == A, "a trailer stands by it")
	say("hitching")
	box.hitch_to(A)
	check(box.hitch == A, "and is hitched")
	var/mob/living/human/H = survivor("herder", get_step(box, WEST), "Farmer")
	box.open()
	var/list/herd = list()
	for (var/path in list(/mob/living/simple_animal/cattle/cow, /mob/living/simple_animal/cattle/bull, /mob/living/simple_animal/sheep/female))
		var/mob/living/simple_animal/beast = new path(get_turf(H))
		beast.wild = FALSE
		herd += beast
	var/mob/living/simple_animal/cattle/cow/cow = herd[1]
	cow.upset_until = world.time + 100
	check(!box.load_animal(cow, H), "a frightened cow does not go in")
	cow.upset_until = 0
	check(box.load_animal(cow, H) && cow.loc == box, "a calm one does")
	check(box.load_animal(herd[2], H), "and a bull")
	check(!box.load_animal(herd[3], H), "then it is full")
	say("loaded")
	box.close()
	check(box.animals().len == 2 && !box.opened, "it shuts with both inside")
	var/turf/before = box.loc
	for (var/n in 1 to 6)
		streamed_ground.note_car(A)
		for (var/atom/movable/part in streamed_ground.cars[A])
			if (isturf(part.loc))
				part.forceMove(locate(part.x, part.y + 1, part.z))
		rover_trailers_follow(A)
		sleep(2)
	check(box.hitch == A && box.loc != before && box.dir == NORTH, "it follows the car and points its way ([box.x - before.x],[box.y - before.y], dir [box.dir])")
	var/obj/item/weapon/wrench/wrench = new(box)
	check(wrench.loc == box, "something lies in it")

	say("driven")
	// Tents.
	var/turf/camp = locate(open.x + 7, open.y - 5, 1)
	new /obj/structure/bed/bedroll/cloth(camp)
	new /obj/structure/tent(camp)
	check(locate(/obj/roof/canopy) in camp, "a tent keeps the rain off")
	check(streamed_ground.daylit[camp.loc] && !camp.lighting_overlay, "and lets the day in")
	cow.name = "Daisy"
	box.unhitch()
	var/turf/stood = box.loc
	var/open_wx = streamed_ground.world_x(open)
	var/open_wy = streamed_ground.world_y(open)
	var/stood_wx = streamed_ground.world_x(stood)
	var/stood_wy = streamed_ground.world_y(stood)
	var/camp_wx = streamed_ground.world_x(camp)
	var/camp_wy = streamed_ground.world_y(camp)
	O.present -= "herder"
	qdel(H)
	check(empty(600), "the ground unloads with animals in a trailer")
	open = streamed_ground.turf_at(open_wx, open_wy)
	streamed_ground.extra_visitors = list(open)
	settle()
	stood = streamed_ground.turf_at(stood_wx, stood_wy, FALSE)
	camp = streamed_ground.turf_at(camp_wx, camp_wy, FALSE)
	box = locate() in stood
	check(box && box.animals().len == 2 && !box.opened && box.icon_state == box.icon_closed, "the trailer comes back with them")
	var/named = FALSE
	for (var/mob/living/simple_animal/one in box?.animals())
		if (one.name == "Daisy" && !one.wild && one.stat == CONSCIOUS)
			named = TRUE
	check(named, "one of them still Daisy")
	check(box && (locate(/obj/item/weapon/wrench) in box), "and what lay there")
	var/tents = 0
	var/roofs = 0
	for (var/obj/structure/tent/T in camp)
		tents++
	for (var/obj/roof/R in camp)
		roofs++
	check(tents == 1 && roofs == 1 && (locate(/obj/structure/bed/bedroll/cloth) in camp), "the tent comes back whole ([tents] tents, [roofs] roofs)")
	if (box)
		box.open()
		H = survivor("herder2", get_step(box, WEST), "Farmer")
		H.a_intent = I_HARM
		box.attack_hand(H)
		check(!box.animals().len, "they walk out")

// ---------------------------------------------------------------- alarms, gardens, mannequins and fish

/// Alarms, planter boxes, weeds and slugs, mannequins, a fish on the line and bodies that age.
/datum/outbreak_probe/proc/yard()
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 12)
	var/mob/living/human/H = survivor("gardener", open, "Cook")
	var/turf/aside = locate(open.x + 4, open.y, 1)

	// A kitchen timer, and what is strapped to it.
	var/obj/item/alarm_device/timer = new(aside)
	timer.start(null, 10)
	check(timer.at_work() && timer.left == 10, "a timer runs")
	timer.tick(6)
	check(!timer.ringing, "it does not ring early")
	timer.tick(6)
	check(timer.ringing > 0, "it rings when the time is up")
	timer.switch_off(null)
	check(!timer.at_work(), "it can be switched off")
	var/obj/item/weapon/grenade/smokebomb/bomb = new(H.loc)
	H.put_in_active_hand(bomb)
	timer.forceMove(H.loc)
	timer.attackby(bomb, H)
	check(timer.strapped == bomb && bomb.loc == timer, "a grenade can be strapped to it")
	timer.go_off()
	check(!timer.strapped && (QDELETED(bomb) || bomb.active), "and goes off with it")
	timer.switch_off(null)
	sleep(20)

	// A motion alarm.
	var/obj/item/alarm_device/motion/watch = new(aside)
	watch.start(null, 4)
	watch.tick(4)
	watch.tick(2)
	watch.tick(2)
	check(watch.watching && !watch.ringing, "a motion alarm lets people stand still")
	steady(H, get_step(aside, NORTH))
	watch.tick(2)
	H.forceMove(get_step(H, EAST))
	watch.tick(2)
	check(watch.ringing > 0 && !watch.watching, "it goes off when somebody moves")
	check(O.loud_near(aside) && fish_scared_at(aside), "the fish mind such a noise")
	watch.switch_off(null)
	check(!fish_scared_at(locate(aside.x + 60, aside.y, 1)), "not those far off")
	steady(H, open)

	// A planter box.
	var/obj/structure/hydroponics_tray/planter/box = new(locate(open.x - 3, open.y, 1))
	var/obj/item/stack/farming/seeds/tomato/seeds = new(H.loc)
	check(!box.plant_seed(H, seeds), "an empty box takes no seeds")
	for (var/n in 1 to 3)
		var/obj/item/weapon/barrier/earth = new(H.loc)
		H.put_in_active_hand(earth)
		box.attackby(earth, H)
	check(box.earth == 2 && box.icon_state == "box_full", "two piles of earth fill it ([box.earth])")
	H.drop_item()
	H.put_in_active_hand(seeds)
	box.plant_seed(H, seeds)
	check(box.crop == "tomato", "tomatoes are planted ([box.crop])")
	check(box.has_light(), "the open sky lights it")
	box.water_units = 20
	var/was = season
	season = SEASON_SUMMER
	box.advance(1500)
	check(box.stage == 2, "it grows in summer ([box.stage])")
	season = SEASON_WINTER
	box.advance(1500)
	check(box.stage == 2, "and stands still in winter")
	season = SEASON_SUMMER
	for (var/n in 1 to 6)
		box.water_units = 20
		box.nutrient_units = 5
		box.advance(1500)
	check(box.ready(), "it ripens ([box.stage])")
	season = was

	// Weeds and slugs.
	var/turf/plot = locate(open.x - 3, open.y - 3, 1)
	plot.ChangeTurf(/turf/floor/dirt/ploughed)
	var/obj/structure/farming/plant/potato/P = new(plot)
	P.stage = 5
	P.weeds = 3
	P.slugs = 2
	var/turf/floor/dirt/D = plot
	D.soil_nutrition = 50
	for (var/n in 1 to 60)
		P.outbreak_pests_bite()
	check(D.soil_nutrition < 50, "weeds eat what the earth has ([D.soil_nutrition])")
	check(P.stage < 5, "slugs eat the plant back ([P.stage])")
	check(length(P.outbreak_garden_lines()) == 2, "both are to be seen")
	steady(H, get_step(plot, EAST))
	H.drop_item()
	H.a_intent = I_HELP
	P.attack_hand(H)
	check(!P.weeds && !P.slugs, "an empty hand clears them ([P.weeds] [P.slugs])")
	P.slugs = 2
	P.pest_proof = TRUE
	P.outbreak_garden_minute()
	check(!P.slugs, "pesticide keeps slugs off")

	// What somebody put in the food.
	var/obj/item/weapon/reagent_containers/food/snacks/sausage/meal = new(H.loc)
	check(!meal.poison_look_examine(H), "a cook finds nothing wrong with a good sausage")
	meal.reagents.add_reagent("bleach", 5)
	check(meal.poison_look_examine(H), "and sees one with bleach in it")

	// A fish on the line.
	for (var/way in list("reel", "careful", "slack"))
		var/obj/item/weapon/fishing/rod = locate() in H
		if (!rod)
			H.drop_item()
			rod = new(H.loc)
			H.put_in_active_hand(rod)
		var/datum/fishing_ground/G = null
		var/obj/item/weapon/reagent_containers/food/snacks/sausage/fish = new(H.loc)
		var/datum/fish_fight/fight = new(H, get_step(H, NORTH), G, fish)
		deltimer(fight.beat_timer)
		fight.strength = 1
		var/beats = 0
		while (beats < 200 && fight.tension < 100 && fight.away > 0 && fight.slack < 4)
			beats++
			switch (way)
				if ("reel")
					fight.doing = "reel"
				if ("careful")
					fight.doing = fight.tension > 70 ? "give" : (fight.tension < 40 ? "reel" : fight.doing)
				if ("slack")
					fight.doing = "give"
			fight.step_fight(beats % 14 < 4, 1)
		say("[way]: [beats] beats, tension [round(fight.tension)], away [fight.away]")
		switch (way)
			if ("reel")
				check(fight.tension >= 100, "reeling without a pause snaps the line")
			if ("careful")
				check(fight.away <= 0, "letting out line in between lands the fish")
			if ("slack")
				check(fight.slack >= 4, "a slack line loses it")
		if (way == "careful")
			fight.land()
			check(!QDELETED(fish) && !H.fish_fight && !H.ocean_fishing, "the fish is on the bank")
			qdel(fish)
		else
			fight.lose("gone")
			check(QDELETED(fish) && !H.fish_fight, "the fish is gone")

	// A mannequin and a body, over a journey.
	var/turf/shop = locate(open.x + 3, open.y + 4, 1)
	var/obj/structure/mannequin/M = new(shop)
	var/obj/item/clothing/head/cowboyhat/hat = new(shop)
	var/obj/item/clothing/suit/storage/jacket/bluevest/vest = new(shop)
	check(M.put_on(hat) && M.put_on(vest), "a mannequin wears a hat and a vest")
	var/obj/item/clothing/head/cap/cap = new(shop)
	check(!M.put_on(cap), "but one hat only")
	qdel(cap)
	var/obj/structure/mannequin/shop/display = new(locate(shop.x + 2, shop.y, 1))
	sleep(5)
	check(length(display.worn), "one in a shop is dressed")
	var/obj/structure/outbreak_body/body = new(locate(open.x, open.y + 5, 1))
	body.outfit = "[/obj/item/clothing/under/modern1]"
	body.limbs_left = "head;torso"
	body.fell = ground_minute()
	body.draw()
	var/fresh = length(body.overlays)
	body.fell -= 40 * GROUND_DAY_MINUTES
	body.draw()
	check(fresh > length(body.overlays), "a body is bones after a month")
	check(outbreak_rot_colour(0) == "#ffffff" && outbreak_rot_colour(1) != "#ffffff", "the dead lose their colour as time goes by")
	var/open_wx = streamed_ground.world_x(open)
	var/open_wy = streamed_ground.world_y(open)
	var/shop_wx = streamed_ground.world_x(shop)
	var/shop_wy = streamed_ground.world_y(shop)
	O.present -= "gardener"
	qdel(H)
	check(empty(600), "the ground unloads")
	open = streamed_ground.turf_at(open_wx, open_wy)
	streamed_ground.extra_visitors = list(open)
	settle()
	shop = streamed_ground.turf_at(shop_wx, shop_wy, FALSE)
	M = locate() in shop
	check(M && istype(M.worn["head"], /obj/item/clothing/head/cowboyhat) && istype(M.worn["suit"], /obj/item/clothing/suit/storage/jacket/bluevest), "the mannequin comes back dressed")
	check(length(M?.overlays) == 2, "and looks it ([length(M?.overlays)])")
	box = locate() in locate(open.x - 3, open.y, 1)
	check(box?.crop == "tomato" && box.earth == 2, "the planter box comes back planted")

// ---------------------------------------------------------------- the mechanic's part, rules, music and fights over homes

/// Engines, exhausts and manuals, the sets of rules, the music that follows danger and fights over safehouses.
/datum/outbreak_probe/proc/rules()
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	O.settings.events = "no"
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 12)

	// The car.
	var/obj/structure/outbreak_car/P = left_car(3, open, NORTH)
	P.wake()
	sleep(5)
	var/obj/structure/vehicleparts/frame/any = outbreak_car_frame(open)
	var/obj/structure/vehicleparts/axis/A = any?.axis
	check(A && A.engine_state >= 5 && A.engine_state <= 100 && A.car_sort() == "everyday", "a car has an engine of some state ([A?.engine_state], [A?.car_sort()])")
	var/obj/structure/vehicleparts/frame/F = null
	for (var/obj/structure/vehicleparts/frame/one in A?.components)
		if (one.engine_frame())
			F = one
	check(F, "one frame holds the engine")
	if (!F)
		return
	var/turf/beside = null
	for (var/turf/T in orange(1, F))
		if (!T.density && !(locate(/obj/structure/vehicleparts) in T))
			beside = T
	var/mob/living/human/H = survivor("mechanic", beside, "Out of work")
	A.exhaust_state = 100
	check(A.outbreak_loudness() < 1, "a whole exhaust keeps it quiet")
	A.exhaust_state = 40
	A.engine_state = 30
	check(F.outbreak_car_job("exhaust", H) && A.exhaust_state < 0, "the exhaust comes off")
	var/obj/item/car_exhaust/E = locate() in H
	check(E?.state == 40 && A.outbreak_loudness() == 2, "with its holes, and the car is loud without it")
	var/obj/item/weapon/weldingtool/torch = new(H.loc)
	E.forceMove(H.loc)
	E.attackby(torch, H)
	check(E.state > 40, "a torch mends it ([E.state])")
	H.drop_l_hand()
	H.drop_r_hand()
	var/obj/item/weapon/wrench/wrench = new(H.loc)
	H.put_in_l_hand(E)
	H.put_in_r_hand(wrench)
	H.hand = 1
	F.fit_exhaust(E, H)
	check(A.exhaust_state > 40 && QDELETED(E), "and it goes back on ([A.exhaust_state])")
	var/obj/item/machine_part/spring/spring = new(H.loc)
	H.drop_l_hand()
	H.put_in_l_hand(spring)
	check(!F.outbreak_car_job("engine", H) && !QDELETED(spring), "nobody mends an engine they know nothing about")
	H.survivor.books[outbreak_car_manual("sports")] = 1
	check(!H.outbreak_knows_car(A), "the manual of another sort is no help")
	H.survivor.books[outbreak_car_manual("everyday")] = 1
	check(F.outbreak_car_job("engine", H) && QDELETED(spring) && A.engine_state > 30, "with the right one it takes a part and gets better ([A.engine_state])")
	A.engine_state = 0
	check(A.outbreak_start_chance() == 25, "a ruined engine seldom starts")
	A.engine_state = 60
	check(A.outbreak_start_chance() == 100, "a fair one always does")
	A.outbreak_car_wear(900)
	check(A.engine_state == 50, "driving wears it ([A.engine_state])")
	var/obj/item/outbreak_book/recipes/manual/book = new(H.loc)
	sleep(5)
	check(findtext(book.name, "Repair Manual"), "manuals are about ([book.name])")
	A.exhaust_state = 77
	A.engine_state = 33

	// Rules.
	check(O.settings.preset() == null, "events off is a mix of one's own")
	for (var/name in outbreak_presets())
		check(O.settings.use_preset(name) && O.settings.preset() == name, "the rules \"[name]\" can be set")
		for (var/setting in outbreak_presets()[name][2])
			check(O.settings.vars[setting] == outbreak_presets()[name][2][setting], "[name] sets [setting]")
		check(length(O.rules_page()), "and be read")
	O.settings.use_preset("The usual")
	O.settings.events = "no"

	// Music.
	var/list/M = list(null, 0, 791, 0, 0, world.time + 1000, 0)
	outbreak_music_follow(M, null, null)
	check(M[1] == null, "silence while nothing is wrong")
	for (var/n in 1 to 8)
		outbreak_music_follow(M, "tense", null)
	check(M[1] == "tense" && M[2] == 26, "the tense piece comes up ([M[2]])")
	outbreak_music_follow(M, "chase", null)
	check(M[1] == "chase" && M[4] > 0, "the chase cuts in while it fades")
	for (var/n in 1 to 8)
		outbreak_music_follow(M, "chase", null)
	check(M[4] == 0, "until it is gone")
	for (var/n in 1 to 13)
		outbreak_music_follow(M, null, null)
	check(M[1] == null, "and stops some time after the danger ([M[1]])")
	M[6] = world.time - 1
	outbreak_music_follow(M, null, null)
	check(M[1] == "calm", "a quiet piece now and then")
	H.survivor.panic = 80
	H.survivor.seen_dead = 3
	check(H.survivor.music_wanted(H) == "chase", "a pack at one's heels calls for the fast one")

	// A fight over a safehouse.
	var/turf/house = locate(open.x + 6, open.y + 6, 1)
	var/mob/living/human/keeper = survivor("keeper", house)
	keeper.ckey = "keeper"
	H.ckey = "mechanic"
	streamed_ground.extra_online = list("keeper" = TRUE, "mechanic" = TRUE)
	O.dead.people |= list(H, keeper)
	for (var/list/home in list(list("theirs", house, "keeper"), list("mine", locate(open.x - 8, open.y - 8, 1), "mechanic")))
		var/datum/ground_home/G = new
		G.keeper = home[3]
		streamed_ground.homes[home[1]] = G
		var/turf/T = home[2]
		var/twx = streamed_ground.world_x(T)
		var/twy = streamed_ground.world_y(T)
		streamed_ground.set_home(home[1], twx - 1, twy - 1, twx + 1, twy + 1, list(home[3]))
	O.settings.fighting = "no"
	check(outbreak_truce(H, keeper), "people do not hurt each other")
	check(O.war_refusal(H, "theirs"), "nor fight over homes unless the host says so")
	O.settings.wars = "yes"
	check(!O.war_refusal(H, "theirs"), "which the host can")
	check(O.war_refusal(keeper, "theirs"), "not over one's own")
	O.declare_war(H, "theirs")
	check(O.wars["theirs"] && !O.war_on("theirs") && outbreak_truce(H, keeper), "it starts after a notice")
	check(O.war_refusal(H, "theirs") && O.war_refusal(keeper, "mine"), "one at a time")
	var/list/war = O.wars["theirs"]
	war["starts"] -= 40
	war["ends"] -= 40
	check(O.war_on("theirs") && !outbreak_truce(H, keeper), "then they may")
	H.forceMove(get_step(house, EAST))
	for (var/n in 1 to 20)
		O.work_wars()
	check(war["held"] == 0, "it is not held while somebody who lives there is in")
	keeper.forceMove(locate(house.x, house.y - 6, 1))
	for (var/n in 1 to 299)
		O.work_wars()
	check(streamed_ground.homes["theirs"], "and not lost before five minutes")
	O.work_wars()
	check(!streamed_ground.homes["theirs"] && war["over"], "then it is")
	check(outbreak_truce(H, keeper), "and peace returns")
	O.write_world()
	var/list/record = O.read_record("[O.folder]world.json")
	check(record?["wars"]?["theirs"], "the world remembers the fight")
	streamed_ground.drop_home("mine")
	O.wars = list()
	O.present -= "keeper"
	O.present -= "mechanic"
	H.ckey = null
	keeper.ckey = null
	qdel(H)
	qdel(keeper)
	streamed_ground.extra_online = list()

	// Whatever is found in cars and garages can lie in a boot when the ground goes.
	for (var/kind in outbreak_loot_table("car") + outbreak_loot_table("garage"))
		var/turf/boot = null
		for (var/obj/structure/vehicleparts/frame/one in A.components)
			if (locate(/obj/structure/table/carboot) in one.loc)
				boot = one.loc
		for (var/obj/item/I in boot)
			qdel(I)
		var/obj/item/thing = new kind(boot)
		sleep(1)
		var/datum/extraction_vehicle_codec/codec = new
		codec.ignore_ground = TRUE
		codec.in_place = TRUE
		check(codec.encode(A), "[kind] can lie in a boot ([codec.last_error])")
		qdel(thing)

	// The car keeps its engine and exhaust.
	var/open_wx = streamed_ground.world_x(open)
	var/open_wy = streamed_ground.world_y(open)
	check(empty(600), "the ground unloads")
	open = streamed_ground.turf_at(open_wx, open_wy)
	streamed_ground.extra_visitors = list(open)
	settle()
	sleep(20)
	any = outbreak_car_frame(open)
	check(any?.axis?.engine_state == 33 && any.axis.exhaust_state == 77 && any.axis.car_sort() == "everyday", "the car comes back as it was ([any?.axis?.engine_state], [any?.axis?.exhaust_state], [any?.axis?.car_sort()])")

/// A drive along the highway from one town to the next in the fastest gear, with the ground made as the car comes.
/datum/outbreak_probe/proc/highway()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	outbreak().dead.still = TRUE
	// The longest straight stretch of highway.
	var/list/road = null
	var/length = 0
	for (var/datum/outbreak_cell/C in county.middle_towns(6))
		for (var/list/one in C.roads)
			if (one[5] && one[3] - one[1] > length)
				road = one
				length = one[3] - one[1]
	var/turf/start = streamed_ground.turf_at(road[1] + 6, road[2] + 1)
	streamed_ground.extra_visitors = list(start)
	settle()
	clear_around(start, 6)
	var/obj/structure/outbreak_car/P = left_car(1, start, EAST)
	P.wake()
	var/obj/structure/vehicleparts/axis/A = outbreak_car_frame(start)?.axis
	check(A, "a car stands on the highway")
	if (!A)
		return
	var/obj/structure/bed/chair/drivers/D = null
	for (var/obj/structure/vehicleparts/frame/one in A.components)
		D = D || (locate(/obj/structure/bed/chair/drivers) in one.loc)
	var/mob/living/human/H = survivor("probedriver", D.loc, "Tailor")
	D.buckle_mob(H)
	outbreak_car_key(streamed_ground.world_x(start), streamed_ground.world_y(start), H)
	A.ignition = IGNITION_KEY
	A.battery_charge = 90
	for (var/obj/structure/vehicleparts/movement/W in A.wheels)
		W.condition = 90
	A.engine.fueltank.reagents.add_reagent("gasoline", 60)
	D.wheel.attack_self(H)
	check(A.engine.on, "it starts")
	streamed_ground.extra_visitors = list(H)
	streamed_ground.longest = 0
	var/loads = streamed_ground.loads
	var/urgent = streamed_ground.urgent_loads
	var/from_x = streamed_ground.world_x(A)
	var/began = world.time
	var/clock = REALTIMEOFDAY
	var/bare = 0
	var/stops = 0
	var/driving = 0
	var/last_x = streamed_ground.world_x(A)
	var/still_since = world.time
	while (world.time < began + 900 && streamed_ground.world_x(A) < road[3] - 24)
		while (A.currentspeed < A.speeds && A.engine.on)
			var/gear = A.currentspeed
			D.wheel.attack_self(H)
			if (A.currentspeed <= gear)
				break
		sleep(world.tick_lag)
		// What is in the driver's view has to be there.
		if (streamed_ground.is_filler(locate(A.x + 12, A.y, 1)))
			bare++
		var/cur_wx = streamed_ground.world_x(A)
		if (cur_wx != last_x)
			last_x = cur_wx
			driving += min(world.time - still_since, 10)
			still_since = world.time
		else if (world.time > still_since + 20)
			// A wreck in the way: somebody would drive round it.
			stops++
			var/list/ahead = list()
			var/low = A.y
			var/high = A.y
			for (var/obj/structure/vehicleparts/frame/one in A.components)
				low = min(low, one.y)
				high = max(high, one.y)
			for (var/turf/T in block(A.x + 1, low, 1, A.x + 9, high, 1))
				for (var/obj/thing in T) // any storey
					if (thing.density && !streamed_ground.aboard[thing])
						ahead |= "[thing.type] [T.x - A.x],[streamed_ground.world_y(T) - road[2]]"
			say("stopped, rows [streamed_ground.world_y(locate(A.x, low, 1)) - road[2]] to [streamed_ground.world_y(locate(A.x, high, 1)) - road[2]] of the road, engine [A.engine.on], gear [A.currentspeed]: [ahead.len ? ahead.Join("; ") : "nothing ahead"]")
			for (var/turf/T in block(A.x + 1, A.y - 3, 1, A.x + 14, A.y + 3, 1))
				for (var/obj/thing in T) // any storey
					if (!streamed_ground.aboard[thing] && !istype(thing, /atom/movable/lighting_overlay))
						qdel(thing)
			A.engine.fueltank.reagents.add_reagent("gasoline", 60)
			if (!A.engine.on)
				A.currentspeed = 0
				D.wheel.attack_self(H)
			still_since = world.time
	var/tiles = streamed_ground.world_x(A) - from_x
	say("[tiles] tiles in [driving / 10] s of driving and [(world.time - began) / 10] s in all, [stops] stops, gear [A.currentspeed] of [A.speeds]; [(REALTIMEOFDAY - clock) / 10] s by the clock")
	say("[streamed_ground.loads - loads] squares made, [streamed_ground.urgent_loads - urgent] of them in a hurry, at most [round(streamed_ground.longest * world.tick_lag)] ms in one go")
	check(tiles > 250, "a long way ([tiles])")
	check(tiles / max(driving, 1) * 10 > 4, "at a car's full speed of five tiles a second ([round(tiles / max(driving, 1) * 10, 0.1)])")
	check(!bare, "and the driver never sees unmade ground ([bare])")
	check(streamed_ground.urgent_loads == urgent, "nor waits for it")

/// For a real client to look at (docs/outbreak.md): a farm, trailers, a camp, tracks and finds, tilted.
/datum/outbreak_probe/proc/look_country()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/client/player = viewer()
	if (!player)
		return
	season = SEASON_SUMMER
	var/turf/pen = null
	for (var/datum/outbreak_cell/C in county.middle_towns(6))
		for (var/list/lot in C.lots)
			if (lot[5] != "farm" || pen)
				continue
			var/turf/middle = streamed_ground.turf_at(lot[1] + 23, lot[2] + 20)
			streamed_ground.extra_visitors = list(middle)
			settle()
			var/obj/structure/hay_bale/hay = locate() in range(26, middle)
			var/mob/living/simple_animal/beast = locate() in range(26, middle)
			if (hay && beast)
				pen = locate(hay.x + 3, hay.y, 1)
	check(pen, "a farm with a pen")
	if (!pen)
		return
	var/mob/living/human/H = survivor("probelook", pen)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	sleep(50)
	H.client.tilt_view(TRUE)
	turn_view(H, 0)
	picture("pen")
	turn_view(H, 40)
	picture("pen40")
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 7)
	H.forceMove(open)
	streamed_ground.extra_visitors = list()
	sleep(30)
	var/n = 0
	for (var/way in cardinal)
		for (var/kind in list(/obj/structure/closet/crate/rover_trailer/goods, /obj/structure/closet/crate/rover_trailer/goods/livestock))
			var/obj/structure/closet/crate/box = new kind(locate(open.x - 6 + n * 2, open.y + 4, 1))
			box.set_dir(way)
			if (way & (EAST|SOUTH))
				box.open()
			n++
	new /obj/structure/bed/bedroll/cloth(locate(open.x + 4, open.y - 2, 1))
	new /obj/structure/tent(locate(open.x + 4, open.y - 2, 1))
	for (var/turf/T in list(locate(open.x + 5, open.y, 1), locate(open.x + 6, open.y, 1), locate(open.x + 5, open.y - 1, 1), locate(open.x + 6, open.y - 1, 1)))
		new /obj/structure/tent(T)
	survivor("probecamper", locate(open.x + 5, open.y, 1))
	n = 0
	for (var/path in list(/mob/living/simple_animal/deer/male, /mob/living/simple_animal/hostile/fox, /mob/living/simple_animal/hostile/bear/boar/black, /mob/living/simple_animal/rabbit, /mob/living/simple_animal/turkey_m))
		var/mob/living/simple_animal/A = new path(locate(open.x - 6 + n * 2, open.y + 2, 1))
		outbreak().put_sign(A, locate(open.x - 6 + n * 2, open.y - 2, 1), EAST)
		outbreak().put_sign(A, locate(open.x - 6 + n * 2, open.y - 3, 1), NORTH)
		qdel(A)
		n++
	H.stats["farming"] = list(220, 220)
	H.forage_start()
	for (var/look in 1 to 25)
		H.forage_search?.notice()
	say("[H.forage_search?.finds.len] finds")
	turn_view(H, 0)
	picture("camp")
	turn_view(H, 40)
	picture("camp40")
	H.client.tilt_view(FALSE)
	picture("camp_flat")

/// For a real client to look at (docs/outbreak.md): planter boxes, a garden with weeds, alarms, mannequins, the dead and bodies of every age.
/datum/outbreak_probe/proc/look_yard()
	var/client/player = viewer()
	if (!player)
		return
	season = SEASON_SUMMER
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 8)
	var/mob/living/human/H = survivor("probelook", open)
	H.key = player.key
	outbreak().dead.still = TRUE
	streamed_ground.extra_visitors = list()
	for (var/n in 0 to 3)
		var/obj/structure/hydroponics_tray/planter/box = new(locate(open.x - 6 + n, open.y + 4, 1))
		box.earth = n
		if (n > 1)
			box.crop = n == 2 ? "tomato" : "cabbage"
			box.stage = n == 2 ? 7 : 4
		box.update_icon()
		var/turf/plot = locate(open.x - 1 + n * 2, open.y + 4, 1)
		plot.ChangeTurf(/turf/floor/dirt/ploughed)
		var/obj/structure/farming/plant/potato/P = new(plot)
		P.stage = 5
		P.weeds = n
		P.slugs = n
		P.draw_pests()
	var/obj/item/alarm_device/timer = new(locate(open.x - 6, open.y + 2, 1))
	new /obj/item/alarm_device/loud(locate(open.x - 5, open.y + 2, 1))
	var/obj/item/alarm_device/motion/watch = new(locate(open.x - 4, open.y + 2, 1))
	timer.strapped = new /obj/item/weapon/grenade/smokebomb(timer)
	timer.update_icon()
	watch.watching = TRUE
	watch.update_icon()
	watch.watching = FALSE
	for (var/way in list(SOUTH, EAST, NORTH, WEST))
		var/obj/structure/mannequin/shop/M = new(locate(open.x - 1 + (way == EAST) * 2 + (way == NORTH) * 4 + (way == WEST) * 6, open.y + 2, 1))
		M.set_dir(way)
	new /obj/structure/mannequin(locate(open.x + 6, open.y + 2, 1))
	var/datum/outbreak/O = outbreak()
	var/start = O.began_at
	for (var/n in 0 to 4)
		O.began_at = ground_minute() - n * 30 * GROUND_DAY_MINUTES
		walker(locate(open.x - 6 + n * 2, open.y - 2, 1))
		var/obj/structure/outbreak_body/body = new(locate(open.x - 6 + n * 3, open.y - 4, 1))
		body.build = 1
		body.outfit = "[/obj/item/clothing/under/modern1]"
		body.limbs_left = "head;torso;groin;l_arm;r_arm;l_leg;r_leg"
		body.fell = ground_minute() - n * 9 * GROUND_DAY_MINUTES
		body.draw()
	O.began_at = start
	sleep(30)
	H.client.tilt_view(FALSE)
	picture("yard_flat")
	H.client.tilt_view(TRUE)
	turn_view(H, 0)
	picture("yard")
	turn_view(H, 40)
	picture("yard40")

/// Takes a picture of H from above and one in the tilted view.
/datum/outbreak_probe/proc/shots(mob/living/human/H, name)
	sleep(30)
	H.client.tilt_view(FALSE)
	picture("[name]_flat")
	H.client.tilt_view(TRUE)
	turn_view(H, 0)
	picture(name)

/// Winter in a town, a burning house, the pick-up and a wave, for a real client.
/datum/outbreak_probe/proc/look_scenarios()
	var/client/player = viewer()
	if (!player)
		return
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	O.season_from = 36.5
	season = O.season_now()
	var/turf/T = O.starting_place()
	var/mob/living/human/H = survivor("probelook", T)
	H.key = player.key
	sleep(30)
	settle()
	var/turf/street = T
	for (var/turf/near in range(20, T))
		if (near.loc:location == AREA_OUTSIDE && !O.turf_blocked(near))
			street = near
			break
	H.forceMove(street)
	settle()
	shots(H, "winter")
	for (var/name in list("Bad Morning", "Off the Trail"))
		O.start_scenario(outbreak_scenarios()[name])
		var/datum/outbreak_scenario/S = O.scenario
		H.forceMove(S.join_spot())
		S.joined[H.client.owner_key()] = H.real_name
		S.equip(H)
		settle()
		if (name == "Bad Morning")
			var/datum/outbreak_scenario/bad_morning/B = S
			for (var/n in 1 to 8)
				B.next_fire = 0
				B.second(list(H))
			shots(H, "fire")
		else
			shots(H, "camp")
			H.forceMove(streamed_ground.turf_at(S.goal[1], S.goal[2] - 2))
			settle()
			S.began = world.time - (S.minutes - 1) * 600
			S.work()
			check(O.copter, "the helicopter is called")
			O.copter?.forceMove(streamed_ground.turf_at(S.goal[1], S.goal[2] + 2))
			H.outbreak_show_condition()
			shots(H, "pickup")
		QDEL_NULL(O.scenario)

/// The helicopter over a town, over open ground and hovering at a pick-up, for a real client.
/datum/outbreak_probe/proc/look_copter()
	var/client/player = viewer()
	if (!player)
		return
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	var/turf/T = O.starting_place()
	var/mob/living/human/H = survivor("probelook", T)
	H.key = player.key
	sleep(30)
	settle()
	for (var/turf/near in range(20, T))
		if (near.loc:location == AREA_OUTSIDE && !O.turf_blocked(near))
			H.forceMove(near)
			break
	settle()
	H.client.tilt_view(TRUE)
	turn_view(H, 45)
	for (var/place in list(list("over_town", 0, 0, 90), list("behind_houses", 6, 6, 200), list("nearer", -7, -4, 330)))
		copter_at(O, H, place[2], place[3], place[4])
		picture(place[1])
	var/turf/indoors = null
	for (var/turf/near in range(25, H))
		if (near.loc:location == AREA_INSIDE && !O.turf_blocked(near))
			indoors = near
			break
	var/turf/street = H.loc
	H.forceMove(indoors)
	copter_at(O, H, 1, 0, 90)
	picture("indoors", 20)
	H.forceMove(street)
	QDEL_NULL(O.copter)
	O.send_copter(H)
	O.copter.forceMove(locate(H.x + 12, H.y + 3, 1))
	for (var/n in 1 to 6)
		picture("flying[n]", 4)
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	H.forceMove(open)
	settle()
	new /obj/effect/outbreak_pickup(open)
	O.copter.forceMove(locate(open.x + 10, open.y + 10, 1))
	O.copter.hover(streamed_ground.world_x(open), streamed_ground.world_y(open))
	H.forceMove(locate(open.x + 1, open.y - 3, 1))
	picture("hover", 60)
	turn_view(H, 0)
	picture("hover_north")
	H.client.tilt_view(FALSE)
	picture("hover_flat")

/// Holds the helicopter still, dx and dy tiles from H, with its nose heading.
/datum/outbreak_probe/proc/copter_at(datum/outbreak/O, mob/living/human/H, dx, dy, heading)
	if (!O.copter)
		O.send_copter(H)
	var/obj/effect/outbreak_copter/flying = O.copter
	if (flying.fly_timer)
		deltimer(flying.fly_timer)
		flying.fly_timer = null
	var/turf/T = locate(H.x + dx, H.y + dy, 1)
	flying.forceMove(T)
	flying.shadow.forceMove(T)
	flying.heading = heading
	flying.show_heading(0)

// ---------------------------------------------------------------- the seasons

/// The year goes by the days of the world, and changes only ground that is loaded.
/datum/outbreak_probe/proc/seasons()
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	O.settings.events = "no"
	season = "SPRING"
	check(O.season_now() == "SPRING", "the world begins in spring")
	O.began_at -= 12 * GROUND_DAY_MINUTES
	check(O.season_now() == "SUMMER", "summer comes after twelve days")
	O.work_season()
	check(season == "SUMMER", "nobody there: the season just is")
	var/turf/T = O.starting_place()
	streamed_ground.extra_visitors = list(T)
	settle()
	var/began = world.timeofday
	var/list/tiles = map.season_world_candidates(/turf/floor, map.season_epoch)
	check(tiles.len > 1000 && tiles.len <= streamed_ground.squares.len * GROUND_SQUARE * GROUND_SQUARE, "only loaded ground is looked at ([tiles.len] tiles)")
	for (var/number in 2 to 3)
		O.began_at -= 12 * GROUND_DAY_MINUTES
		O.next_season_try = 0
		O.work_season()
		var/until = world.time + 600
		while (map.season_busy && world.time < until)
			sleep(world.tick_lag)
		check(season == O.season_now() && season == map.season_cycle[number + 1], "[season] has come")
	say("two changes of season took [(world.timeofday - began) / 10] s")
	var/twx = streamed_ground.world_x(T)
	var/twy = streamed_ground.world_y(T)
	check(empty(), "the ground unloads")
	T = streamed_ground.turf_at(twx, twy)
	streamed_ground.extra_visitors = list(T)
	settle()
	var/trees = 0
	var/bare = 0
	for (var/obj/structure/wild/tree/live_tree/tree in range(60, T))
		if (tree.type != /obj/structure/wild/tree/live_tree)
			continue
		trees++
		if (tree.icon == 'icons/obj/flora/bigtrees_winter.dmi')
			bare++
	check(trees && bare == trees, "ground loaded in winter has winter trees ([bare] of [trees])")
	check(O.settings.record()["loot"], "and the world goes on")

// ---------------------------------------------------------------- scenarios

/// Every scenario: where it starts, what people have, what happens and how it ends.
/datum/outbreak_probe/proc/scenarios()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	check(outbreak_scenarios().len == 8, "there are eight ([outbreak_scenarios().len])")
	var/obj/map_metadata/nomads/outbreak/scenario/other = /obj/map_metadata/nomads/outbreak/scenario
	check(initial(other.streamed_fresh) && initial(other.streamed_folder) != initial(map.streamed_folder) && initial(other.record_folder) != O.folder, "a round has files of its own")
	var/number = 0
	for (var/name in outbreak_scenarios())
		number++
		O.start_scenario(outbreak_scenarios()[name])
		var/datum/outbreak_scenario/S = O.scenario
		say("-- [name]: day [round(O.days(), 0.1)], [season], [time_of_day]")
		check(S && length(S.words) && length(S.goal_words()), "[name] says what it is")
		check(!S.join_refusal("scene[number]"), "[name] lets people in")
		var/list/people = list()
		for (var/n in 1 to 3)
			var/turf/T = S.join_spot()
			check(T && !T.density && !O.turf_blocked(T), "[name] has a place to start ([T?.x], [T?.y])")
			if (!T)
				break
			var/mob/living/human/H = survivor("scene[number][ascii2text(96 + n)]", T)
			H.status_flags |= GODMODE
			people += H
		if (people.len < 3)
			continue
		streamed_ground.extra_visitors = people.Copy()
		settle()
		check(get_dist(people[1], people[3]) <= 12 && people[1]:loc != people[2]:loc, "[name] starts everyone together")
		check(S.join_refusal("scene[number]a"), "[name] gives one life")
		check(S.living().len == 3, "[name] knows who plays")
		var/mob/living/human/first = people[1]
		check(findtext(S.screen_line(first), "min"), "[name] says how long is left: [S.screen_line(first)]")
		S.work()
		switch (name)
			if ("Early Frost")
				check(season == "FALL" && county.building_at(streamed_ground.world_x(first), streamed_ground.world_y(first)), "it begins in autumn, in a house")
				O.began_at -= 15
				check(O.season_now() == "WINTER", "and winter comes within a quarter of an hour")
			if ("Bad Morning")
				var/datum/outbreak_scenario/bad_morning/B = S
				for (var/n in 1 to 6)
					B.next_fire = 0
					B.second(people)
				check(B.burnt.len >= 5 && (locate(/obj/effect/fire) in B.burnt[1]), "the house burns ([B.burnt.len])")
				check(first.slurring && first.disease, "with a head and a cold")
			if ("Empty Shelves")
				var/datum/outbreak_scenario/empty_shelves/B = S
				check(!B.count_food() && !B.done(people), "there is nothing to eat ([B.count_food()])")
				var/obj/item/weapon/storage/bag/plasticbag/bag = new(first.loc)
				new /obj/item/weapon/can/filled(bag)
				for (var/n in 2 to B.wanted())
					new /obj/item/weapon/reagent_containers/food/snacks/cracker(first.loc)
				B.next_count = 0
				B.second(people)
				check(B.done(people), "until enough is brought in ([B.food_in] of [B.wanted()])")
			if ("The House on the Hill")
				var/datum/outbreak_scenario/last_stand/B = S
				B.next_wave = 0
				B.second(people)
				B.next_wave = world.time
				B.second(people)
				check(B.wave == 1 && B.attackers.len + B.waiting >= 5, "a wave comes ([B.attackers.len], [B.waiting] to come)")
				for (var/n in 1 to 30)
					B.second(people)
				check(B.attackers.len >= 5, "from all sides ([B.attackers.len])")
				check(locate(/obj/item/weapon/gun/projectile/shotgun) in first.GetAllContents(), "and there is a gun")
				for (var/mob/Z in B.attackers)
					qdel(Z)
		if (S.pickup)
			var/far = max(abs(streamed_ground.world_x(first) - S.goal[1]), abs(streamed_ground.world_y(first) - S.goal[2]))
			check(far >= 90 && far <= 260, "[name] has its pick-up [far] tiles off")
			var/turf/goal_t = streamed_ground.turf_at(S.goal[1], S.goal[2])
			for (var/mob/living/human/H as anything in people.Copy(1, 3))
				H.forceMove(goal_t)
			settle()
			S.work()
			check(S.marker && !QDELETED(S.marker), "a flare marks it")
			S.began = world.time - (S.minutes - 1) * 600
			S.work()
			check(O.copter?.hovers, "the helicopter comes")
		S.began = world.time - S.minutes * 600 - 1
		S.work()
		if (S.pickup)
			check(!ticker.finished && S.rescue && !S.saved.len, "[name] waits for the helicopter to take them up")
			for (var/limit = world.time + 900, world.time < limit && !ticker.finished, sleep(2))
			check(istype(people[1]:loc, /obj/effect/outbreak_cabin) && istype(people[2]:loc, /obj/effect/outbreak_cabin) && isturf(people[3]:loc), "[name] takes up those at the pick-up and nobody else")
		var/done = ticker.finished
		ticker.finished = FALSE
		map.win_condition_spam_check = FALSE
		check(done && S.over && S.saved.len == (S.pickup ? 2 : 3), "[name] ends: [S.result(people)]")
		check(S.join_refusal("late"), "[name] is closed afterwards")
		if (O.copter)
			qdel(O.copter)
		for (var/mob/living/human/H as anything in people)
			O.present -= H.persistence_owner_ckey
			qdel(H)
		QDEL_NULL(O.scenario)
		check(empty(), "the ground of [name] unloads")

/// The rope: one at a time and in order, who can't walk, who is dead, the dead round about, and a helicopter that is lost.
/datum/outbreak_probe/proc/rope()
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	streamed_ground.require(streamed_ground.world_x(open), streamed_ground.world_y(open))
	settle()
	var/list/people = list()
	var/n = 0
	for (var/list/at in list(list(3, 0), list(-2, 2), list(0, -4), list(4, 4)))
		var/turf/T = locate(open.x + at[1], open.y + at[2], open.z)
		var/mob/living/human/H = survivor("rope[++n]", T)
		H.forceMove(T)
		people += H
	var/mob/living/human/first = people[1]
	var/mob/living/human/second = people[2]
	var/mob/living/human/asleep = people[3]
	var/mob/living/human/dead = people[4]
	asleep.Paralyse(200)
	asleep.update_canmove()
	dead.death()
	var/obj/effect/marker = new(locate(open.x - 8, open.y, open.z))
	var/began = world.time
	var/list/looks = list()
	looks[second] = marker
	var/datum/outbreak_rescue/R = outbreak_rope_rescue(open, people, looks)
	check(O.copter?.hovers, "the helicopter is called")
	var/list/order = list()
	var/together = 0
	var/highest = 0
	var/moved = FALSE
	var/looked = FALSE
	var/turf/held = null
	var/turf/stood = first.loc
	var/told = 0
	var/walked = 0
	var/hurried = 0
	for (var/limit = world.time + 900, world.time < limit && !R.gone, sleep(world.tick_lag))
		var/on = 0
		if (!told && first.human_tile_slide_owned)
			told = world.time
		if (!walked && first.loc != stood)
			walked = world.time
		for (var/mob/living/human/H as anything in people)
			if (!istype(H.storey_climb_now(), /datum/storey_climb/rope))
				continue
			on++
			if (!(H in order))
				order += H
				held = O.copter.loc
				if (H == first)
					hurried = H.human_tile_slide_time - slide_elapsed(H.human_tile_slide_start, H.human_tile_slide_start_tod)
				check(H.loc == O.copter.loc && H.loc == R.spot, "[H] takes hold right under the helicopter")
			moved = moved || O.copter.loc != held
			highest = max(highest, H.storey_climb.at()[3])
			looked = looked || (H == second && H.dir == WEST)
		together = max(together, on)
	check(R.gone, "it ends ([(world.time - began) / 10] s)")
	check(order.len == 3 && order[1] == first && order[2] == second && order[3] == asleep, "they go up in their order, one who sleeps too ([english_list(order)])")
	check(told && walked > told, "whoever has no player is ready to have their steps drawn before the first, or they jump back at it ([told], [walked])")
	check(hurried <= 0, "they are drawn at the rope before they take hold ([hurried] ds too soon)")
	check(together == 1, "one at a time ([together])")
	check(highest > 99, "up to the helicopter ([highest])")
	check(!moved, "which keeps still meanwhile")
	check(looked, "one looks back first")
	check(R.taken.len == 3 && first.loc == R.cabin && second.loc == R.cabin && asleep.loc == R.cabin && first.taken_by_rope(), "they are gone from the ground")
	check(isturf(dead.loc), "a body stays")
	check(!(locate(/obj/effect/outbreak_rope) in range(8, open)), "and so does no rope")
	O.dead.look_for_people()
	check(!(first in O.dead.people), "the dead no longer know of them")
	var/hurt = first.getBruteLoss() + first.getOxyLoss()
	sleep(80)
	check(first.stat == CONSCIOUS && first.getBruteLoss() + first.getOxyLoss() <= hurt && first.pixel_z == 0, "they are well in there")
	check(!O.copter || get_dist(O.copter, open) > 30, "the helicopter flies off")
	// Lost while it holds somebody.
	QDEL_NULL(O.copter)
	first.forceMove(open)
	second.forceMove(locate(open.x + 1, open.y, open.z))
	R = outbreak_rope_rescue(open, list(first, second))
	for (var/limit = world.time + 600, world.time < limit && !istype(first.storey_climb_now(), /datum/storey_climb/rope), sleep(1))
	qdel(O.copter)
	for (var/limit = world.time + 600, world.time < limit && !R.gone, sleep(1))
	check(R.gone && first.loc == R.cabin, "a lost helicopter still ends it ([R.gone], [first.loc])")
	QDEL_NULL(O.copter)
	// Each step is drawn from where the last one has got to, and it comes from afar nose first.
	O.send_copter(second)
	var/obj/effect/outbreak_copter/flying = O.copter
	flying.forceMove(locate(open.x - 20, open.y + 5, open.z))
	flying.hold_over(open)
	check(flying.hold_heading == 90, "it comes from the west with its nose to the east ([flying.hold_heading])")
	var/worst = 0
	var/drawn_x = null
	var/drawn_y = null
	for (var/limit = world.time + 300, world.time < limit && !flying.holds_still(), sleep(world.tick_lag))
		var/list/slide = flying.slide
		if (!slide)
			continue
		var/left = max(0, 1 - (world.time - slide[3]) / slide[5])
		var/at_x = flying.true_x * 32 + slide[1] * left
		var/at_y = flying.true_y * 32 + slide[2] * left
		if (!isnull(drawn_x))
			worst = max(worst, drawn_x - at_x, abs(at_x - drawn_x) - 40, abs(at_y - drawn_y) - 20)
		drawn_x = at_x
		drawn_y = at_y
	check(flying.holds_still(), "it gets there")
	check(worst <= 2, "its picture is never thrown back or ahead ([worst])")
	// In a tilted view its picture lives on through its steps. One made anew at each would end its slide, and it would bounce.
	var/list/round = tilt_model(flying)
	check(round && tilt_model_sides(round[1], round[2]) == 128, "it has a picture for every 3 degrees")
	var/datum/free_view/civ13/view = new(null)
	view.shown = list()
	view.shown[flying] = view.model_picture(flying, round)
	var/image/drawn = view.shown[flying][FREE_PIC_IMAGE]
	var/drawn_across = drawn.pixel_x
	flying.pixel_x += 11
	view.straight_glide(flying, 11, 0, -11, 0, 2)
	check(view.shown[flying][FREE_PIC_LOOK] == flying.appearance, "a step between tiles leaves its picture as it is")
	var/image/later = view.model_picture(flying, round)[FREE_PIC_IMAGE]
	check(drawn_across == -initial(flying.pixel_x) && later.pixel_x == drawn_across, "and one made between tiles stands where it is ([drawn_across])")
	qdel(view)
	QDEL_NULL(O.copter)
	for (var/mob/living/human/H as anything in people)
		O.present -= H.persistence_owner_ckey
		qdel(H)
	qdel(marker)

/// Two people taken up in a turned view, a flat one, and the player among them, for a real client. The parts of it: which view.
/datum/outbreak_probe/proc/look_rope()
	rope_film(45, TRUE, "film_rope45")

/datum/outbreak_probe/proc/look_rope_back()
	rope_film(300, TRUE, "film_rope300")

/datum/outbreak_probe/proc/look_rope_flat()
	rope_film(0, FALSE, "film_ropeflat")

/// Films a rescue with the view turned to bearing.
/datum/outbreak_probe/proc/rope_film(bearing, tilted, name)
	var/client/player = viewer()
	if (!player)
		return
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	clear_around(open, 10)
	var/mob/living/human/H = survivor("probelook", open)
	H.key = player.key
	sleep(30)
	H.forceMove(locate(open.x - 3, open.y - 1, open.z))
	settle()
	H.client.tilt_view(tilted)
	turn_view(H, bearing)
	new /obj/effect/outbreak_pickup(open)
	var/list/people = list()
	for (var/list/at in list(list(4, 2)))
		var/turf/T = locate(open.x + at[1], open.y + at[2], open.z)
		var/mob/living/human/other = survivor("rope[people.len]", T)
		other.forceMove(T)
		people += other
	people += H
	O.send_copter(H)
	var/turf/start = locate(open.x - 12, open.y + 3, open.z)
	O.copter.forceMove(start)
	O.copter.hold_over(start)
	O.copter.hold_heading = 90 // the way it is going to fly
	sleep(20)
	picture_meanwhile(name)
	while (!fexists("got_[name]")) // the camera is on, so the flight in is filmed from its start
		sleep(1)
	O.copter.hold_over(locate(open.x + 1, open.y, open.z))
	while (!O.copter.holds_still())
		sleep(1)
	sleep(10)
	var/list/looks = list()
	looks[people[1]] = locate(open.x - 8, open.y - 3, open.z)
	var/datum/outbreak_rescue/R = outbreak_rope_rescue(locate(open.x + 1, open.y, open.z), people, looks)
	while (!R.gone)
		sleep(1)
	sleep(60)
	picture("after_[name]")

/// The map of the scenarios itself (its own build): the vote, the fresh start and the first to join.
/datum/outbreak_probe/proc/one_day()
	check(istype(map, /obj/map_metadata/nomads/outbreak/scenario) && streamed_ground.folder == "map_saves/ground_scenario/", "the map runs on files of its own")
	var/list/types = map.round_types()
	check(types.len == 8 && (map.default_round_type(1) in types), "the vote has eight")
	check(length(map.round_type_words("Early Frost")) && isnull(map.round_type_words("Normal")), "and says what they are")
	var/datum/outbreak/O = outbreak()
	check(O.folder == "map_saves/outbreak_scenario/" && !fexists("map_saves/outbreak_scenario/people/old.json") && !fexists("map_saves/ground_scenario/old.json"), "what an earlier round left is gone")
	check(!O.scenario && map.late_spawn_refusal(null, "Survivor"), "nobody joins before it begins")
	map.gamemode = "Off the Trail"
	var/before = ticker.current_state
	ticker.current_state = GAME_STATE_PLAYING
	O.work_scenario()
	check(O.scenario?.name == "Off the Trail" && O.days() >= 3 && O.days() < 3.1, "the vote's scenario begins")
	var/turf/T = map.join_spot(null)
	check(T && O.scenario.base && O.scenario.goal, "with a start and a pick-up")
	ticker.current_state = before
	check(O.write_world() && fexists("map_saves/outbreak_scenario/world.json"), "it keeps a record while it runs")

// ---------------------------------------------------------------- ways out

/// Nobody is walled in: every free tile of a building leads to the street.
/datum/outbreak_probe/proc/ways_out()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/list/looked = list()
	var/list/shut = list()
	var/shown = 0
	var/wide = 0
	var/clash = 0
	var/list/no_exit = list()
	for (var/datum/outbreak_cell/C in county.middle_towns(3))
		for (var/column in 1 to C.columns.len - 1)
			for (var/row in 1 to C.rows.len - 1)
				if (county.district_at(C, column, row) == "country")
					continue
				var/datum/zombie_city_generator/G = county.block_plan(C, column, row)
				for (var/datum/zombie_city_building/D in G.layout.buildings)
					looked[D.kind]++
					for (var/x in D.x1 to D.x2)
						for (var/y in D.y1 to D.y2)
							var/obj/path = G.props[G.index(x, y)]
							if (!path || initial(path.bound_width) <= 32)
								continue
							wide++
							for (var/over_x in x to x + round(initial(path.bound_width) / 32) - 1)
								for (var/over_y in y to y + round(initial(path.bound_height) / 32) - 1)
									if (over_x >= D.x2 || over_y >= D.y2 || !G.passable(G.cell(over_x, over_y)) || (G.props[G.index(over_x, over_y)] && (over_x != x || over_y != y)))
										clash++
					var/open_doors = 0
					for (var/i in D.door_cells)
						for (var/next in list(i - 1, i + 1, i - G.w, i + G.w))
							var/x = (next - 1) % G.w + 1
							var/y = round((next - 1) / G.w) + 1
							if ((x < D.x1 || x > D.x2 || y < D.y1 || y > D.y2) && G.passable(G.cells[next]) && !G.blocked[next])
								open_doors++
					if (!open_doors)
						no_exit[D.kind]++
						if (shown < 4)
							shown++
							draw_building(G, D, list(), 2)
					var/cut_off = cut_off(G, D)
					if (cut_off)
						shut[D.kind]++
						if (D.kind == "house" && shown < 4)
							shown++
							draw_building(G, D, cut_off)
				sleep(world.tick_lag)
	say("buildings looked at: [json_encode(looked)], with a part cut off: [json_encode(shut)]")
	check(!no_exit.len, "every building has a door that leads out: [json_encode(no_exit)]")
	check(!shut.len, "every room of every building can be left")
	check(wide && !clash, "tanks and wrecks lie over nothing else ([clash] tiles, [wide] of them)")

/// Returns the free tiles of building D that no door leads out of, as a list of indexes, or null.
/datum/outbreak_probe/proc/cut_off(datum/zombie_city_generator/G, datum/zombie_city_building/D)
	var/list/reached = list()
	for (var/x in D.x1 to D.x2)
		for (var/y in D.y1 to D.y2)
			if ((x == D.x1 || x == D.x2 || y == D.y1 || y == D.y2) && G.is_door(G.cell(x, y)))
				reached["[G.index(x, y)]"] = list(x, y)
	for (var/n = 1, n <= reached.len, n++)
		var/list/at = reached[reached[n]]
		for (var/list/step in list(list(1, 0), list(-1, 0), list(0, 1), list(0, -1)))
			var/x = at[1] + step[1]
			var/y = at[2] + step[2]
			if (x <= D.x1 || x >= D.x2 || y <= D.y1 || y >= D.y2 || !G.passable(G.cell(x, y)))
				continue
			var/i = G.index(x, y)
			if (!reached["[i]"] && !(G.props[i] && G.blocked[i]))
				reached["[i]"] = list(x, y)
	. = list()
	for (var/x in D.x1 + 1 to D.x2 - 1)
		for (var/y in D.y1 + 1 to D.y2 - 1)
			var/i = G.index(x, y)
			if (G.passable(G.cell(x, y)) && !(G.props[i] && G.blocked[i]) && !reached["[i]"])
				. += i
	if (!length(.))
		return null

/// Writes building D down in letters.
/datum/outbreak_probe/proc/draw_building(datum/zombie_city_generator/G, datum/zombie_city_building/D, list/cut_off, more = 0)
	say("[D.kind], facing [dir2text(D.facing)]; ? is cut off")
	for (var/y = min(D.y2 + more, G.h), y >= max(1, D.y1 - more), y--)
		var/line = ""
		for (var/x in max(1, D.x1 - more) to min(D.x2 + more, G.w))
			var/i = G.index(x, y)
			var/letter = "."
			if (!G.passable(G.cell(x, y)))
				letter = "#"
			else if (G.is_door(G.cell(x, y)))
				letter = G.props[i] && G.blocked[i] ? "X" : "+"
			else if (i in cut_off)
				letter = "?"
			else if (G.props[i])
				letter = G.blocked[i] ? "o" : ","
			line += letter
		say(line)

// ---------------------------------------------------------------- upper floors

/// Upper floors on paper: how many buildings have one, and that every room up there can be walked to.
/datum/outbreak_probe/proc/upstairs()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/list/high = list()
	var/list/looked = list()
	var/list/rooms = list()
	var/shut = 0
	var/beside = 0
	var/railed = 0
	var/unrailed = 0
	var/facing_wall = 0
	var/loot = 0
	var/shown = 0
	var/took = 0
	var/blocks = 0
	for (var/datum/outbreak_cell/C in county.middle_towns(3))
		for (var/column in 1 to C.columns.len - 1)
			for (var/row in 1 to C.rows.len - 1)
				if (county.district_at(C, column, row) == "country")
					continue
				var/started = world.tick_usage
				var/datum/zombie_city_generator/block/G = county.block_plan(C, column, row)
				took += (world.tick_usage - started) * world.tick_lag
				blocks++
				for (var/datum/zombie_city_building/D in G.layout.buildings)
					looked[D.kind]++
					if (D.floors < 2)
						continue
					high[D.kind]++
					var/way = G.facing[D.stairs_tile]
					if (G.props[D.stairs_tile] != /obj/structure/loft_stairs/built || G.blocked[D.stairs_tile] || !way)
						beside++
					for (var/side in list(NORTH, SOUTH, EAST, WEST))
						var/i = D.stairs_tile + (side == EAST) - (side == WEST) + G.w * ((side == NORTH) - (side == SOUTH))
						var/list/up = G.upstairs["[i]"]
						var/list/rail = up && up.len > 6 ? up[7] : null
						if (up && G.passable(up[1]) && !G.is_door(up[1]) && side != way)
							railed++
							unrailed += rail?[2] != turn(side, 180)
						else
							unrailed += !!rail
					var/list/reached = list()
					var/top = D.stairs_tile + (way == EAST) - (way == WEST) + G.w * ((way == NORTH) - (way == SOUTH))
					reached["[top]"] = TRUE
					for (var/n = 1, n <= reached.len, n++)
						var/at = text2num(reached[n])
						for (var/i in list(at - 1, at + 1, at - G.w, at + G.w))
							var/list/up = G.upstairs["[i]"]
							var/obj/path = up?[2]
							if (!up || reached["[i]"] || !G.passable(up[1]) || (path && initial(path.density) && !ispath(path, /obj/structure/bed)))
								continue
							reached["[i]"] = TRUE
					var/list/lines = list()
					var/bad = FALSE
					for (var/y = D.y2, y >= D.y1, y--)
						var/line = ""
						for (var/x in D.x1 to D.x2)
							var/list/up = G.upstairs["[G.index(x, y)]"]
							var/obj/path = up[2]
							loot += !!up[5]
							if (up[1] == ZC_SKY)
								line += "/"
							else if (!G.passable(up[1]))
								line += up[1] == ZC_WINDOW ? "W" : "#"
							else if (G.is_door(up[1]))
								line += "+"
							else if (path)
								line += ispath(path, /obj/structure/bed/chair) ? "h" : (initial(path.density) ? "o" : ",")
							else if (!reached["[G.index(x, y)]"])
								line += "?"
								bad = TRUE
							else
								line += "."
							if (ispath(path, /obj/structure/bed/chair) && up[3])
								var/list/front = G.upstairs["[G.index(x + (up[3] == EAST) - (up[3] == WEST), y + (up[3] == NORTH) - (up[3] == SOUTH))]"]
								if (!front || !G.passable(front[1]))
									facing_wall++
						lines += line
					shut += bad
					for (var/datum/zombie_city_room/R in D.rooms)
						if (R.level == 2)
							rooms[R.kind]++
					if (bad || shown < 6)
						shown++
						say("upstairs in a [D.kind], stairs up [dir2text(way)]:")
						for (var/line in lines)
							say(line)
				sleep(world.tick_lag)
	say("buildings [json_encode(looked)], with an upper floor [json_encode(high)], rooms up there [json_encode(rooms)], [loot] spots with loot; [round(took / max(1, blocks), 0.1)] ms a block")
	check(high["house"] > 20 && high["apartment"] && high["office"], "many houses, flats and offices have an upper floor")
	check(high["house"] < looked["house"] / 2, "most houses don't")
	check(!beside, "every upper floor has its stairs")
	check(railed > 50 && !unrailed, "a railing keeps people out of every open side of the stairwells, and off the side where they step off ([railed] sides, [unrailed] wrong)")
	check(!shut, "every room upstairs can be walked to from the stairs ([shut] can't)")
	check(!facing_wall, "nobody sits facing a wall up there")
	check(loot > 200, "there is something to find up there")

/// Returns the x and y of the first building of kind with an upper floor in town C, with the building, its plan and its corner in the world.
/datum/outbreak_probe/proc/find_high(datum/outbreak_cell/C, kind, skip = 0)
	var/datum/ground_source/outbreak/county = streamed_ground.source
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (county.district_at(C, column, row) == "country")
				continue
			var/datum/zombie_city_generator/block/G = county.block_plan(C, column, row)
			for (var/datum/zombie_city_building/D in G.layout.buildings)
				if (D.kind == kind && D.floors > 1 && !skip--)
					var/x0 = C.columns[column][1] + C.columns[column][2]
					var/y0 = C.rows[row][1] + C.rows[row][2]
					return list("D" = D, "G" = G, "x0" = x0, "y0" = y0, "stairs" = list(x0 + (D.stairs_tile - 1) % G.w, y0 + round((D.stairs_tile - 1) / G.w)))
	return null

/// Loads the ground round building found and returns its stairs.
/datum/outbreak_probe/proc/go_to_stairs(list/found)
	streamed_ground.extra_visitors = list(streamed_ground.turf_at(found["stairs"][1], found["stairs"][2]))
	settle()
	return locate(/obj/structure/loft_stairs/built) in streamed_ground.turf_at(found["stairs"][1], found["stairs"][2], FALSE) // any storey: on the ground

/// An upper floor in the world: it stands, it stays as it was left, and the dead find the way up and down.
/datum/outbreak_probe/proc/floors()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/list/found = find_high(C, "house")
	var/obj/structure/loft_stairs/built/S = go_to_stairs(found)
	check(S && S.from_storey == 0 && S.storey == 1, "the stairs stand where they were planned")
	if (!S)
		return
	var/datum/zombie_city_building/D = found["D"]
	var/list/inside = block(streamed_ground.turf_at(found["x0"] + D.x1 - 1, found["y0"] + D.y1 - 1, FALSE), streamed_ground.turf_at(found["x0"] + D.x2 - 1, found["y0"] + D.y2 - 1, FALSE))

	// Every upper floor loaded holds, and nothing on it has been left on the ground.
	var/pieces = 0
	var/falling = 0
	for (var/obj/structure/loft/L in loft_pieces)
		if (QDELETED(L) || !isturf(L.loc))
			continue
		pieces++
		if (L.storey_supported())
			continue
		// At the edge of what is loaded, its walls may not be there yet.
		var/edge = FALSE
		for (var/turf/T in range(3, L))
			edge ||= streamed_ground.is_filler(T)
		falling += !edge
	say("[pieces] pieces of upper floors loaded, [length(loft_wall_pieces)] of them walls")
	check(pieces > 50 && !falling, "every floor and wall up there is held up ([falling] of [pieces] are not)")
	// The middle of a wide room is out of reach of every wall, and it fell when a window near it broke.
	var/turf/wide = locate(S.x, S.y - 60, 1)
	var/obj/structure/loft/built/upstairs/middle = new(wide)
	storey_recheck_around(wide)
	sleep(80)
	check(!QDELETED(middle) && middle.loc == wide, "a floor of the town stays up when something near it breaks")
	qdel(middle)
	var/doubled = 0
	for (var/turf/T in inside)
		var/doors = 0
		for (var/obj/structure/simple_door/door in T) // any storey
			doors += !door.storey_fitting
		doubled += doors > 1
		for (var/obj/thing in T) // any storey
			if (thing.storey_fitting == 1 && !loft_at(T, 1))
				check(FALSE, "[thing.type] stands on no floor")
	check(!doubled, "no door from upstairs is on the ground")
	check(!print_changed(), "the ground with upper floors is as it was made")
	why_changed()

	// Somebody goes up, takes something and leaves something.
	var/mob/living/human/H = survivor("probeup", get_turf(S))
	streamed_ground.extra_visitors = list(H)
	var/obj/structure/loft/landing = loft_walkable(S.top_turf(), H, 1)
	check(landing, "there is floor at the top of the stairs")
	H.loft_board(landing, S)
	sleep(20)
	check(storey_of(H) == 1 && H.loc == S.top_turf(), "one can go up")
	var/obj/structure/closet/chest = null
	for (var/turf/T in inside)
		for (var/obj/structure/closet/K in T) // any storey: the storey is checked below
			if (K.storey_fitting == 1)
				chest = K
	check(chest, "there is something to look through up there")
	var/obj/item/weapon/crowbar/bar = new(H)
	H.put_in_active_hand(bar)
	H.drop_from_inventory(bar)
	check(storey_of(bar) == 1, "what is dropped up there stays up there")
	var/bar_x = streamed_ground.world_x(bar)
	var/bar_y = streamed_ground.world_y(bar)
	var/chest_x = chest ? streamed_ground.world_x(chest) : 0
	var/chest_y = chest ? streamed_ground.world_y(chest) : 0
	qdel(chest)
	qdel(H)
	O.present -= "probeup"
	check(empty(), "the house unloads")
	check(!length(loft_pieces) && !length(loft_wall_pieces) && !length(storey_roof_shadows), "and nothing of its upper floor is left ([length(loft_pieces)], [length(loft_wall_pieces)], [length(storey_roof_shadows)])")
	S = go_to_stairs(found)
	check(S, "the stairs are there again")
	inside = block(streamed_ground.turf_at(found["x0"] + D.x1 - 1, found["y0"] + D.y1 - 1, FALSE), streamed_ground.turf_at(found["x0"] + D.x2 - 1, found["y0"] + D.y2 - 1, FALSE))
	bar = null
	for (var/obj/item/weapon/crowbar/K in streamed_ground.turf_at(bar_x, bar_y, FALSE)) // any storey: the storey is checked below
		if (storey_of(K) == 1)
			bar = K
	check(bar, "what was dropped up there is still up there")
	var/again = null
	for (var/obj/structure/closet/K in streamed_ground.turf_at(chest_x, chest_y, FALSE)) // any storey: the storey is checked below
		if (K.storey_fitting == 1)
			again = K
	check(!again, "what was taken away up there is still gone")
	check(loft_at(streamed_ground.turf_at(chest_x, chest_y, FALSE), 1), "and its floor is still there")

	// The dead: from the ground after somebody upstairs, and back down.
	for (var/turf/T in inside)
		for (var/obj/thing in T) // any storey: the way from the front door is kept free for the test
			if (thing.density && !thing.storey_fitting && !istype(thing, /obj/structure/loft) && !istype(thing, /obj/structure/window) && !istype(thing, /obj/structure/simple_door))
				qdel(thing)
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in O.dead.walkers)
		qdel(Z)
	O.dead.still = TRUE
	H = survivor("probechase", get_turf(S))
	streamed_ground.extra_visitors = list(H)
	H.loft_land_on(loft_at(S.top_turf(), 1))
	if (get_turf(H) != S.top_turf())
		H.forceMove(S.top_turf())
	H.loft_board(loft_at(S.top_turf(), 1))
	sleep(10)
	check(storey_of(H) == 1, "somebody waits upstairs")
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(get_step(S, turn(S.dir, 180)), S.dir)
	Z.look()
	check(!Z.prey, "one on the ground floor can't see them")
	Z.hear(get_turf(H), 60, 1)
	check(Z.goal_storey == 1, "it hears which floor they are on")
	run_dead(300, CALLBACK(src, PROC_REF(up_there), Z))
	check(storey_of(Z) == 1, "it comes up the stairs (at [Z.x],[Z.y], stairs at [S.x],[S.y], pose [Z.pose])")
	run_dead(300, CALLBACK(src, PROC_REF(bitten), H))
	check(bitten(H), "and gets them there")
	// A chest over the stairs holds them, but not for good.
	qdel(Z)
	var/obj/structure/closet/crate/chest_on_top = new(S.top_turf())
	storey_put_new(chest_on_top, 1)
	H.loft_leave(get_step(S.top_turf(), S.dir))
	H.forceMove(get_step(S, turn(S.dir, 180)))
	check(!loft_walkable(S.top_turf(), null, 1), "a chest at the top blocks the stairs")
	Z = walker(get_turf(S), S.dir)
	Z.hear(S.top_turf(), 60, 1)
	for (var/n in 1 to 300)
		Z.change_floor(1)
		if (storey_of(Z) == 1)
			break
		if (n == 3)
			check(!QDELETED(chest_on_top), "it holds for a while")
	check(storey_of(Z) == 1, "they break through in the end")
	// Down again.
	H.rejuvenate()
	sleep(20)
	check(!storey_of(H), "they get down")
	Z.notice(H)
	run_dead(300, CALLBACK(src, PROC_REF(down_there), Z))
	check(!storey_of(Z), "it follows them down")
	qdel(Z)
	// Across the upper floor, to its far end and through its doors.
	var/turf/far = null
	for (var/turf/T in inside)
		if (loft_walkable(T, H, 1) && (!far || get_dist(S, T) > get_dist(S, far)))
			far = T
	for (var/turf/T in inside)
		for (var/obj/structure/simple_door/door in T) // any storey: the storey is checked below
			if (door.storey_fitting == 1)
				door.health = 15 // each would hold it for the better part of a minute
	Z = walker(far)
	check(Z.start_upstairs() && storey_of(Z) == 1, "one can start upstairs")
	Z.hear(get_turf(H), 60, 0)
	for (var/n in 1 to 12)
		Z.goal_until = world.time + 30 SECONDS // a shut door holds it for a while
		if (run_dead(100, CALLBACK(src, PROC_REF(down_there), Z)))
			break
	check(!storey_of(Z), "it finds its way across the floor and down ([get_dist(Z, S)] tiles from the stairs)")
	qdel(Z)
	// Ground that goes takes nothing down with it: half a street unloads while the rest stays.
	var/list/kept = list()
	for (var/obj/structure/loft/L in loft_pieces)
		if (isturf(L.loc) && L.x < S.x)
			kept += L
	streamed_ground.extra_visitors = list(locate(S.x - 48, S.y, 1))
	H.forceMove(locate(S.x - 48, S.y, 1))
	for (var/n in 1 to 100)
		for (var/key in streamed_ground.squares)
			var/datum/ground_square/square = streamed_ground.squares[key]
			if (square.left() > S.x + 16)
				square.wanted_at = -10000
				square.checked_at = min(square.checked_at, world.time - 301)
		sleep(5)
	var/coming_down = 0
	for (var/obj/structure/loft/L in building_collapse_final)
		coming_down++
	for (var/obj/structure/loft/L in kept)
		coming_down += QDELETED(L) && !streamed_ground.is_filler(locate(L.x, L.y, 1))
	check(!coming_down, "no floor comes down where the ground beside it unloads ([coming_down] of [kept.len])")
	// Some of the dead are upstairs from the start.
	var/up = 0
	for (var/turf/T in inside)
		if (loft_walkable(T, H, 1) && !T.density)
			var/mob/living/simple_animal/hostile/human/zombie/walker/other = O.dead.make(T, TRUE)
			up += storey_of(other) == 1 && other.loc == T
			qdel(other)
	check(up > 5, "they can be made upstairs ([up])")
	check(!length(H.loft_walls_hidden_turfs(12, 12)) && !QDELETED(H), "sight on the ground is not cut by walls upstairs")

/// Glass: the dead see through it and break it, and a drawn curtain hides who is behind it, also over a broken window and a door with panes.
/datum/outbreak_probe/proc/windows()
	var/datum/outbreak/O = outbreak()
	O.dead.still = TRUE
	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 14)
	daylight(1)
	var/mob/living/human/H = survivor("probeglass", T)
	for (var/x in T.x - 2 to T.x + 2)
		for (var/y in T.y - 2 to T.y + 2)
			if (max(abs(x - T.x), abs(y - T.y)) == 2 && !(x == T.x + 2 && y == T.y))
				new /turf/wall/wood(locate(x, y, 1))
	var/turf/opening = locate(T.x + 2, T.y, 1)
	var/obj/structure/window/classic/metal/pane = new(opening)
	var/obj/structure/curtain/curtain = new(opening)
	if (!curtain.opacity)
		curtain.toggle()
	O.dead.work()
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(T.x + 5, T.y, 1), WEST)
	Z.look()
	check(!Z.prey, "one outside does not see somebody behind a drawn curtain")
	curtain.toggle()
	Z.look()
	check(Z.prey == H, "and sees them through the glass once it is open")
	check(Z.in_the_way(opening) == pane, "the glass is in its way")
	var/started = world.time
	check(run_dead(900, CALLBACK(src, PROC_REF(bitten), H)), "it gets in to them")
	say("through the window in [round((world.time - started) / 10)] s")
	var/obj/structure/window_frame/frame = locate() in opening // any storey: open country
	check(QDELETED(pane) && frame?.jagged, "and has broken the window")
	qdel(Z)
	qdel(H)

	// A curtain over the broken window, made by somebody who stands before it.
	H = survivor("probecurtain", locate(T.x + 1, T.y, 1))
	O.dead.work() // counts them among the people
	H.dir = EAST
	for (var/obj/structure/curtain/old in opening) // any storey: open country
		qdel(old)
	check(hang_one(H) && opening.has_opaque_atom, "a curtain made before a broken window covers it")
	curtain = locate() in opening // any storey: open country
	check(curtain?.dir == WEST && curtain.is_drawn(), "drawn, on the side they stand on")
	hang_one(H)
	check(!(locate(/obj/structure/curtain) in H.loc), "no second one goes up there")
	Z = walker(locate(T.x + 5, T.y, 1), WEST)
	Z.look()
	check(!Z.prey, "one outside sees nobody behind a curtain over a broken window")
	curtain.draw_curtain()
	Z.look()
	check(Z.prey == H, "and sees them once it is open")

	// And over a door with panes. Without the curtain daylight falls into the room.
	qdel(curtain)
	var/turf/doorway = locate(T.x, T.y + 2, 1)
	for (var/kind in list(/obj/structure/simple_door/key_door/anyone/singledoor/housedoor, /obj/structure/simple_door/key_door/anyone/doubledoor/steel/store_door, /obj/structure/simple_door/wood2))
		doorway.ChangeTurf(/turf/floor/plating)
		var/obj/structure/simple_door/door = new kind(doorway)
		Z.forceMove(locate(T.x, T.y + 5, 1))
		Z.dir = SOUTH
		Z.prey = null
		H.forceMove(locate(T.x, T.y + 1, 1))
		H.dir = NORTH
		sleep(2)
		Z.look()
		check(Z.prey == H, "one outside sees somebody through the panes of \the [door]")
		check(hang_one(H), "a curtain can hang on \the [door]")
		curtain = locate() in doorway // any storey: open country
		check(curtain?.icon_state == "[door.pane_kind()]_closed" && doorway.has_opaque_atom, "it covers the panes and nothing else ([curtain?.icon_state])")
		Z.prey = null
		Z.look()
		check(!Z.prey, "and hides who is behind it")
		door.Open()
		sleep(15)
		check(curtain.icon_state == "away_closed" && !doorway.has_opaque_atom, "it hides nothing while the door stands open ([curtain.icon_state])")
		door.Close()
		sleep(15)
		check(curtain.icon_state == "[door.pane_kind()]_closed" && doorway.has_opaque_atom, "and hides them again behind the shut door")
		curtain.draw_curtain()
		check(!curtain.is_drawn() && !doorway.has_opaque_atom, "open, it lets one look through the panes")
		qdel(door)
		check(QDELETED(curtain), "it goes when the door does")
	qdel(Z)

	// Through the empty frame, on their feet and crawling.
	H.forceMove(locate(T.x - 1, T.y - 1, 1))
	var/turf/room = locate(T.x + 1, T.y, 1)
	for (var/obj/thing in room) // any storey: glass on the floor
		qdel(thing)
	Z = walker(locate(T.x + 3, T.y, 1), WEST)
	Z.next_act = world.time
	check(Z.tread(WEST) && Z.loc == opening && Z.pose == WALKER_STANDING && Z.next_act > world.time, "one climbs up into a broken window")
	check(Z.tread(WEST) && Z.loc == room && Z.pose == WALKER_DOWN, "and falls into the room headlong")
	started = world.time
	check(run_dead(60, CALLBACK(src, PROC_REF(stands), Z)) && world.time - started >= 15, "it lies there a while and gets up ([world.time - started] ds)")
	Z.forceMove(opening)
	Z.pose = WALKER_CRAWLING
	Z.draw_pose()
	Z.next_act = world.time
	check(Z.tread(WEST) && Z.loc == room && Z.pose == WALKER_CRAWLING && Z.next_act >= world.time + 18, "one that crawls drags itself through")
	qdel(Z)
	qdel(H)

/// Returns TRUE when Z is on its feet.
/datum/outbreak_probe/proc/stands(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	return Z.pose == WALKER_STANDING

/// Returns a window of the house found on storey as list(the window, the tile in the room behind it), or null. way: only one that looks out in that direction.
/datum/outbreak_probe/proc/window_of(list/found, storey, way = 0)
	var/datum/zombie_city_building/D = found["D"]
	for (var/turf/at in block(streamed_ground.turf_at(found["x0"] + D.x1 - 1, found["y0"] + D.y1 - 1, FALSE), streamed_ground.turf_at(found["x0"] + D.x2 - 1, found["y0"] + D.y2 - 1, FALSE)))
		for (var/obj/structure/window/classic/metal/W in at) // any storey: the storey is checked below
			if (W.storey_fitting != storey)
				continue
			for (var/back in cardinal)
				var/turf/room = get_step(at, back)
				if (way && back != turn(way, 180))
					continue
				if (storey ? !!loft_walkable(room, null, storey) : (!room.density && room.loc:location == AREA_INSIDE))
					. = list(W, room)

/// Windows upstairs in a house: whole glass stops people, and one of the dead in the street sees who stands near it.
/datum/outbreak_probe/proc/high_windows()
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	daylight(1)
	var/list/found = find_high(county.middle_towns(1)[1], "house")
	var/obj/structure/loft_stairs/built/S = go_to_stairs(found)
	var/list/window = window_of(found, 1)
	var/obj/structure/window/classic/metal/pane = window ? window[1] : null
	var/turf/inside = window ? window[2] : null
	check(S && pane, "there is a window upstairs")
	if (!pane)
		return
	var/turf/opening = get_turf(pane)
	var/below = 0
	for (var/obj/structure/window_frame/F in opening) // any storey
		below++
	check(!loft_walkable(opening, null, 1), "nobody walks into a whole window up there")
	var/mob/living/human/H = survivor("probesill", inside)
	H.loft_board(loft_at(inside, 1))
	sleep(10)
	step(H, get_dir(inside, opening))
	sleep(10)
	check(storey_of(H) == 1 && H.loc == inside, "and somebody who tries stays in the room")
	seen_upstairs(H, pane, inside, get_dir(inside, opening))
	pane.shatter()
	var/obj/item/weapon/material/shard/glass = null
	for (var/obj/item/weapon/material/shard/G in range(1, opening))
		if (storey_of(G) == 1)
			glass = G
	var/obj/structure/loft/under = glass ? loft_at(glass.loc, 1) : null
	check(glass && glass.loc != opening && under && !under.blocks, "its glass falls on the floor upstairs")
	var/up = 0
	for (var/obj/structure/window_frame/F in opening) // any storey
		if (F.storey_fitting == 1)
			up++
		else
			below--
	check(up == 1 && !below, "broken, it leaves its frame up there and none on the ground")
	for (var/obj/item/weapon/material/shard/shard in opening) // any storey
		check(storey_of(shard) == 1, "and its glass lies up there")
	check(loft_walkable(opening, null, 1), "the empty frame can be stepped into")
	out_of_window(H, opening, inside, get_dir(inside, opening))

/// Puts H back upstairs on T, whole and on their feet.
/datum/outbreak_probe/proc/back_up(mob/living/human/H, turf/T)
	H.forceMove(T)
	H.loft_land_on(loft_at(T, 1))
	H.rejuvenate()
	H.SetWeakened(0)
	H.SetStunned(0)
	H.lying = FALSE
	H.canmove = TRUE

/// Somebody gets out of the broken window upstairs both ways, and one of the dead goes out after them.
/datum/outbreak_probe/proc/out_of_window(mob/living/human/H, turf/opening, turf/inside, way)
	var/turf/under = get_step(opening, way)
	var/obj/structure/window_frame/frame = window_frame_on(opening, 1)
	frame.jagged = FALSE
	for (var/atom/movable/thing in under) // any storey: the open street
		if (thing.density)
			qdel(thing)
	back_up(H, inside)
	check(H.loft_step(way, 3) && H.loc == opening, "somebody steps up into the frame")
	check(!H.loft_step(way, 3) && H.loc == opening && storey_of(H) == 1, "the key that took them there does not take them out")
	check(H.drop_asked == under, "it says what is out there")
	check(H.loft_step(way, 3) && H.loc == under && !storey_of(H), "moving there again does")
	check(!H.getBruteLoss(), "they are not hurt until they land")
	var/fell_down = FALSE
	for (var/n in 1 to 10) // a strong one can be back up within the second
		sleep(1)
		fell_down ||= H.weakened > 0
	var/hurt = H.getBruteLoss()
	check(hurt >= 6 && hurt <= 16 && fell_down, "and hits the ground ([hurt] hurt, [fell_down ? "knocked down" : "still standing"])")
	back_up(H, opening)
	H.loft_step(way, 3)
	sleep(55)
	check(!H.loft_step(way, 3) && H.loc == opening, "a while later it is asked again")
	check(H.storey_edge_climb_down(way) && H.loc == under && !storey_of(H), "they can climb down there by hand")
	sleep(10)
	check(!H.getBruteLoss() && !H.weakened, "which does not hurt")
	frame.jagged = TRUE
	back_up(H, opening)
	var/cut = FALSE
	for (var/n in 1 to 12)
		if (cut)
			break
		back_up(H, opening)
		H.dir = way
		if (!H.try_jump_down_edge())
			break
		cut = H.getBruteLoss() > 0 // before they land
		sleep(10)
	check(cut, "glass left in the frame cuts whoever goes out over it")
	frame.jagged = FALSE

	// The dead.
	sleep(10)
	back_up(H, opening)
	var/datum/outbreak/O = outbreak()
	O.dead.work()
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(under, way)
	H.loft_step(way, 3)
	H.loft_step(way, 3)
	sleep(10)
	check(H.loc == under && Z.pose == WALKER_DOWN && Z.health < Z.maxHealth, "who drops on one of the dead knocks it over")
	qdel(Z)
	var/turf/street = get_step(get_step(under, way), way)
	H.forceMove(street)
	H.rejuvenate()
	Z = walker(inside, way)
	Z.npc_loft_wake_on(1)
	Z.maxHealth = 200
	Z.health = 200
	Z.pace = 6
	Z.notice(H)
	check(storey_of(Z) == 1 && Z.find_sill(0) && Z.sill_at == opening && Z.sill_out == under, "one upstairs knows the way out to somebody in the street")
	var/started = world.time
	check(run_dead(100, CALLBACK(src, PROC_REF(on_ground), Z)) && Z.loc == under, "and falls out of the window after them ([world.time - started] ds)")
	sleep(10)
	check(Z.pose == WALKER_DOWN && Z.health < 200, "it lies there, hurt ([200 - Z.health])")
	check(run_dead(300, CALLBACK(src, PROC_REF(bitten), H)), "then gets up and goes for them")
	qdel(Z)

/// Returns TRUE when Z is on the ground.
/datum/outbreak_probe/proc/on_ground(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	return !storey_of(Z)

/// Draws which of the tiles before a house see H upstairs, and returns how many do. Its rows run away from the house.
/datum/outbreak_probe/proc/seen_from(mob/living/human/H, turf/opening, way)
	var/seen = 0
	var/picture = ""
	for (var/far in 1 to 14)
		var/row = ""
		for (var/aside in -8 to 8)
			var/turf/at = locate(opening.x + (way & (EAST|WEST) ? (way == EAST ? far : -far) : aside), opening.y + (way & (NORTH|SOUTH) ? (way == NORTH ? far : -far) : aside), 1)
			var/sees = los_between_storeys(at, H)
			seen += sees
			if (sees)
				row += "#"
			else
				row += at.density || at.has_opaque_atom ? "x" : "-"
		picture += "\n[row]"
	. = seen
	say("[seen] tiles before the house see somebody [get_dist(H, opening)] from the window[picture]")

/// Somebody upstairs shows in the window to one in the street, unless they stand further in, lie down or draw the curtain.
/datum/outbreak_probe/proc/seen_upstairs(mob/living/human/H, obj/structure/window/pane, turf/inside, way)
	var/turf/opening = get_turf(pane)
	for (var/obj/structure/curtain/C in opening) // any storey: a bare window
		qdel(C)
	for (var/turf/at in block(locate(opening.x - 14, opening.y - 14, 1), locate(opening.x + 14, opening.y + 14, 1)))
		var/area/around = at.loc
		if (get_dir(opening, at) & way && around.location == AREA_OUTSIDE)
			for (var/atom/movable/thing in at) // any storey: the open street
				if (thing.density || thing.opacity)
					qdel(thing)
	sleep(10)
	var/turf/under = get_step(opening, way)
	say("light at them [inside.get_lumcount()], in the street [under.get_lumcount()]")
	check(seen_from(H, opening, way) > 10, "the street sees somebody by an upstairs window")
	H.forceMove(inside)
	var/turf/deeper = get_step(inside, turn(way, 180))
	if (loft_walkable(deeper, null, 1))
		H.forceMove(deeper)
		H.loft_board(loft_at(deeper, 1))
		seen_from(H, opening, way)
	H.forceMove(inside)
	H.loft_board(loft_at(inside, 1))
	check(storey_of(H) == 1, "they stand upstairs")
	var/turf/street = opening
	for (var/n in 1 to 6)
		street = get_step(street, way)
	var/datum/outbreak/O = outbreak()
	O.dead.work() // counts them among the people
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(street, turn(way, 180))
	Z.look()
	check(Z.prey == H, "one of the dead in the street sees them ([round(Z.sees_to(H), 0.1)] tiles)")
	check(Z.goal_storey == 1, "and knows on which floor they are")
	Z.lose()
	Z.forceMove(under)
	Z.look()
	check(!Z.prey, "one right under the window does not")
	Z.forceMove(street)
	H.resting = TRUE
	Z.look()
	check(!Z.prey, "nor does one in the street once they lie down")
	H.resting = FALSE
	var/obj/structure/curtain/C = new(opening)
	C.storey_fitting_put(1)
	sleep(2)
	Z.look()
	check(!Z.prey && C.is_drawn(), "or once the curtain is drawn")
	C.draw_curtain()
	Z.look()
	check(Z.prey == H, "it does again when the curtain is open")
	Z.lose()
	qdel(C)
	// The other way round, and one floor right over another.
	var/mob/living/human/W = survivor("probestreet", street)
	O.dead.work()
	H.forceMove(get_step(street, way))
	H.loft_leave(null, "moved")
	Z.forceMove(inside)
	Z.npc_loft_wake_on(1)
	Z.dir = way
	check(storey_of(Z) == 1 && !storey_of(H), "they change places ([storey_of(Z)], [storey_of(H)])")
	Z.look()
	check(Z.prey == W || Z.prey == H, "one of the dead upstairs sees people in the street")
	Z.lose()
	H.forceMove(inside)
	qdel(W)
	Z.look()
	check(!Z.prey, "nobody sees through a floor")
	qdel(Z)
	H.forceMove(inside)
	H.loft_board(loft_at(inside, 1))
	// And comes up to them. The doors up there stand open: each would hold it for longer than it remembers them.
	for (var/obj/structure/simple_door/door in range(12, inside)) // any storey: the storey is checked below
		if (door.storey_fitting)
			qdel(door)
	Z = walker(street, turn(way, 180))
	var/started = world.time
	Z.look()
	check(Z.prey == H && run_dead(600, CALLBACK(src, PROC_REF(bitten), H)), "one that saw them in the window gets in and comes upstairs to them")
	say("from the street to them in [round((world.time - started) / 10)] s, on storey [storey_of(Z)]")
	qdel(Z)

/// Lets H make a cloth curtain where they stand. Returns TRUE when one hangs before them.
/datum/outbreak_probe/proc/hang_one(mob/living/human/H)
	var/obj/item/stack/material/cloth/cloth = new(H, 5)
	H.put_in_active_hand(cloth)
	check(crafting_recipe_allowed(H, "[/obj/structure/curtain]"), "a survivor knows how to make a curtain")
	var/datum/stack_recipe/R = new("cloth curtain", /obj/structure/curtain, 1, 1, 1, 0, TRUE, TRUE)
	cloth.produce_recipe(R, 1, H)
	. = !!(locate(/obj/structure/curtain) in get_step(H, H.dir)) // any storey: open country
	qdel(cloth)

/// The client that looks is not asked what a new player is.
/client/first_choices_due(mob/living/human/H)
	return FALSE

/// For a real client to look at: a house with an upper floor, from the street, from its ground floor and from upstairs.
/datum/outbreak_probe/proc/look_floors()
	var/client/player = viewer()
	if (!player)
		return
	var/datum/outbreak_cell/C = streamed_ground.source:middle_towns(1)[1]
	var/mob/living/human/H = null
	for (var/kind in list("house", "apartment"))
		var/list/found = find_high(C, kind)
		var/obj/structure/loft_stairs/built/S = go_to_stairs(found)
		check(S, "the [kind] has its stairs")
		var/datum/zombie_city_building/D = found["D"]
		if (!H)
			H = survivor("probelook", get_step(S, turn(S.dir, 180)))
			H.key = player.key
			sleep(50)
		H.loft_leave(get_step(S, turn(S.dir, 180)))
		H.forceMove(get_step(S, turn(S.dir, 180)))
		streamed_ground.extra_visitors = list()
		settle(1500)
		shots(H, "[kind]_ground")
		H.loft_board(loft_at(S.top_turf(), 1), S)
		sleep(30)
		for (var/way in list(NORTH, EAST))
			walker(S.loc, way).start_upstairs()
		shots(H, "[kind]_up")
		turn_view(H, 45)
		picture("[kind]_up45")
		H.loft_leave(get_step(S, turn(S.dir, 180)))
		var/turf/street = streamed_ground.turf_at(streamed_ground.world_x(S), found["y0"] + (D.facing == NORTH ? D.y2 + 3 : D.y1 - 5))
		H.forceMove(street)
		settle(1500)
		shots(H, "[kind]_out")
		turn_view(H, 45)
		picture("[kind]_out45")

/// For a real client to look at: curtains on the windows, a broken window and the doors of a house, from the street and from its rooms.
/datum/outbreak_probe/proc/look_curtains()
	var/client/player = viewer()
	if (!player)
		return
	var/list/found = find_high(streamed_ground.source:middle_towns(1)[1], "house")
	var/obj/structure/loft_stairs/built/S = go_to_stairs(found)
	var/datum/zombie_city_building/D = found["D"]
	var/mob/living/human/H = survivor("probelook", get_step(S, turn(S.dir, 180)))
	H.key = player.key
	streamed_ground.extra_visitors = list()
	settle(1500)
	var/list/hung = list()
	for (var/turf/T in block(streamed_ground.turf_at(found["x0"] + D.x1 - 1, found["y0"] + D.y1 - 1, FALSE), streamed_ground.turf_at(found["x0"] + D.x2 - 1, found["y0"] + D.y2 - 1, FALSE)))
		var/obj/structure/over = curtain_opening(T, 0)
		if (!over)
			continue
		for (var/obj/structure/curtain/old in T) // any storey: those upstairs stay
			if (!old.storey_fitting)
				qdel(old)
		var/obj/structure/window/pane = over
		if (istype(pane) && hung.len == 1)
			pane.shatter()
		var/obj/structure/curtain/new_one = hung.len % 4 == 3 ? new /obj/structure/curtain/open(T) : new /obj/structure/curtain(T)
		new_one.color = list(null, "#8a3b34", "#4a6a8c")[hung.len % 3 + 1]
		hung += new_one
	check(hung.len > 3, "[hung.len] curtains hang in the house")
	sleep(20)
	H.client.tilt_view(TRUE)
	for (var/bearing in list(0, 45, 225))
		turn_view(H, bearing)
		picture("curtains_room[bearing]")
	var/datum/free_view/civ13/V = H.client.free_view_get()
	for (var/obj/structure/curtain/one in hung)
		var/list/hangs = V.curtain_hangs(one)
		check(!hangs || V.fv_is_inside_area(get_area(get_step(one, hangs[1]))), "a curtain hangs on the room side")
	var/turf/street = streamed_ground.turf_at(streamed_ground.world_x(S), found["y0"] + (D.facing == NORTH ? D.y2 + 2 : D.y1 - 4))
	H.forceMove(street)
	settle(1500)
	shots(H, "curtains_street")
	turn_view(H, 45)
	picture("curtains_street45")
	H.forceMove(streamed_ground.turf_at(streamed_ground.world_x(S), found["y0"] + (D.facing == NORTH ? D.y1 - 4 : D.y2 + 2)))
	settle(1500)
	turn_view(H, 225)
	picture("curtains_back225")

/// For a real client to look at, as films: one of the dead that comes in through a window, somebody who drops out of one upstairs, and one of the dead that falls out after them.
/datum/outbreak_probe/proc/look_windows()
	var/client/player = viewer()
	if (!player)
		return
	var/list/found = find_high(streamed_ground.source:middle_towns(1)[1], "house")
	go_to_stairs(found)
	var/list/up = window_of(found, 1, SOUTH) || window_of(found, 1)
	var/obj/structure/window/pane = up[1]
	var/turf/opening = get_turf(pane)
	var/turf/inside = up[2]
	var/way = get_dir(inside, opening)
	var/turf/under = get_step(opening, way)
	for (var/obj/structure/curtain/C in opening) // any storey
		qdel(C)
	for (var/turf/T in block(locate(under.x - 2, under.y - 2, 1), locate(under.x + 2, under.y + 2, 1)))
		if (get_dir(opening, T) & way)
			for (var/atom/movable/thing in T) // any storey
				if (thing.density && !ismob(thing))
					qdel(thing)
	pane.shatter()
	var/mob/living/human/H = survivor("probelook", under)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	settle(1500)
	for (var/bearing in list(-1, 0, 45))
		back_up(H, inside)
		H.client.tilt_view(bearing >= 0)
		if (bearing >= 0)
			turn_view(H, bearing)
		sleep(20)
		picture("film_out[bearing]")
		sleep(8)
		H.loft_step(way, 3)
		sleep(6)
		H.loft_step(way, 3)
		sleep(4)
		H.loft_step(way, 3)
		sleep(60)
	var/turf/street = under
	for (var/n in 1 to 3)
		street = get_step(street, way)
	for (var/bearing in list(0, 45))
		H.forceMove(street)
		H.rejuvenate()
		H.SetWeakened(0)
		turn_view(H, bearing)
		var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(inside, way)
		Z.npc_loft_wake_on(1)
		Z.maxHealth = 200
		Z.health = 200
		picture("film_fall[bearing]")
		sleep(8)
		Z.notice(H)
		run_dead(60)
		qdel(Z)
	var/list/low = window_of(found, 0, SOUTH) || window_of(found, 0)
	check(low, "there is a window downstairs")
	if (!low)
		return
	pane = low[1]
	opening = get_turf(pane)
	inside = low[2]
	way = get_dir(inside, opening)
	pane.shatter()
	for (var/obj/structure/curtain/C in opening) // any storey
		qdel(C)
	var/turf/room = get_step(inside, turn(way, 180))
	var/turf/lawn = get_step(get_step(opening, way), way)
	for (var/turf/T in list(inside, room, lawn, get_step(opening, way)))
		for (var/atom/movable/thing in T) // any storey
			if (thing.density && !ismob(thing))
				qdel(thing)
	for (var/bearing in list(0, 45))
		H.forceMove(room)
		H.rejuvenate()
		H.SetWeakened(0)
		turn_view(H, bearing)
		var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(lawn, turn(way, 180))
		picture("film_in[bearing]")
		sleep(8)
		Z.notice(H)
		run_dead(60)
		qdel(Z)

/// The centre line runs the way its road does: in towns, and on the highways out of them.
/datum/outbreak_probe/proc/road_lines()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/list/middle = county.crossroads(C.i, C.j)
	var/across = 0
	var/upright = 0
	var/wrong = 0
	var/list/places = list(list(middle[1], middle[2]))
	for (var/list/road in C.roads)
		var/mid_x = round((max(road[1], C.i * OUTBREAK_CELL + 1) + min(road[3], (C.i + 1) * OUTBREAK_CELL)) / 2)
		var/mid_y = round((max(road[2], C.j * OUTBREAK_CELL + 1) + min(road[4], (C.j + 1) * OUTBREAK_CELL)) / 2)
		places += list(list(clamp(mid_x, 30, streamed_ground.width - 30), clamp(mid_y, 30, streamed_ground.height - 30)))
	for (var/list/pt in places)
		streamed_ground.extra_visitors = list(pt)
		settle()
		var/turf/place = streamed_ground.turf_at(pt[1], pt[2], FALSE)
		for (var/turf/floor/plating/road/yellowline_center/T in range(26, place))
			var/up = (T.dir & (EAST|WEST)) != 0
			if (up)
				upright++
			else
				across++
			// The line may stop at a crossroads, but beside it there is only plain road.
			for (var/way in up ? list(EAST, WEST) : list(NORTH, SOUTH))
				if (istype(get_step(T, way), /turf/floor/plating/road/yellowline_center))
					wrong++
	check(across > 20 && upright > 20, "roads run both ways ([across] and [upright] tiles of line)")
	check(!wrong, "and the line runs along each ([wrong] tiles across it)")

/// For a real client to look at: a crossroads, from above and in the 2.5D view.
/datum/outbreak_probe/proc/look_roads()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/client/player = viewer()
	if (!player)
		return
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	var/list/middle = county.crossroads(C.i, C.j)
	var/turf/T = streamed_ground.turf_at(middle[1], middle[2])
	streamed_ground.extra_visitors = list(T)
	settle()
	var/mob/living/human/H = survivor("probelook", locate(T.x, T.y, 1))
	H.key = player.key
	streamed_ground.extra_visitors = list()
	settle()
	sleep(30)
	H.client.tilt_view(FALSE)
	picture("roads_flat")
	H.client.tilt_view(TRUE)
	for (var/bearing in list(0, 45))
		turn_view(H, bearing)
		picture("roads[bearing]")

/// For a real client to look at: one of the dead going zigzag in the turned view, which slides without a jump at its diagonals, and one going straight.
/datum/outbreak_probe/proc/look_zigzag()
	var/client/player = viewer()
	if (!player)
		return
	season = SEASON_SUMMER
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 9)
	var/mob/living/human/H = survivor("probelook", locate(open.x, open.y - 5, 1))
	H.key = player.key
	streamed_ground.extra_visitors = list()
	sleep(50)
	H.client.tilt_view(TRUE)
	turn_view(H, 225)
	var/list/walkers = list()
	for (var/line in 0 to 1)
		var/mob/living/simple_animal/hostile/human/zombie/walker/Z = new(locate(open.x - 6, open.y + line * 4 - 2, 1))
		Z.next_act = world.time + 1000
		walkers += Z
	picture_meanwhile("film_zigzag")
	sleep(20)
	for (var/i in 1 to 12)
		for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in walkers)
			Z.move_to_delay = 6
			Z.tread(Z == walkers[1] ? EAST : (i % 2 ? NORTHEAST : SOUTHEAST))
		sleep(6)
	sleep(50)

/// For a real client to look at: a window in a wall that is cut low, whole and just broken, from inside the room, on the ground and upstairs.
/datum/outbreak_probe/proc/look_low_windows()
	var/client/player = viewer()
	if (!player)
		return
	daylight(1)
	var/list/found = find_high(streamed_ground.source:middle_towns(1)[1], "house")
	go_to_stairs(found)
	var/mob/living/human/H = survivor("probelook", get_turf(window_of(found, 0, SOUTH)[2]))
	H.key = player.key
	streamed_ground.extra_visitors = list()
	settle(1500)
	for (var/storey in 0 to 1)
		var/list/at = window_of(found, storey, SOUTH) || window_of(found, storey)
		var/obj/structure/window/pane = at[1]
		var/way = get_dir(at[2], pane)
		for (var/obj/structure/curtain/C in pane.loc) // any storey
			if (!storey)
				qdel(C)
		if (storey)
			back_up(H, at[2])
		else
			H.forceMove(at[2])
		H.client.tilt_view(TRUE)
		var/list/bearings = way == EAST ? list(270, 315) : (way == WEST ? list(90, 45) : (way == NORTH ? list(180, 225) : list(0, 45)))
		for (var/i in 1 to 2)
			turn_view(H, bearings[i])
			picture("low_whole[storey][i]")
		var/turf/stood = pane.loc
		pane.shatter()
		var/gone = 0
		var/shown = 0
		for (var/list/piece as anything in H.client.free_view.raised[stood]?[2])
			var/image/I = piece[1]
			gone += !I.loc || QDELETED(I.loc)
			shown += I.icon_state == "broken_ns" || I.icon_state == "broken_ew"
		check(shown && !gone, "the low wall under a window that breaks is drawn anew at once, with the broken window in it ([shown], [gone] pieces on the old one)")
		picture("low_broken[storey]2", 8)
		turn_view(H, bearings[1])
		picture("low_broken[storey]1")

/// For a real client to film: the dead that climb in and out through a broken window, seen from the street and from the room.
/datum/outbreak_probe/proc/look_sills()
	var/client/player = viewer()
	if (!player)
		return
	daylight(1)
	outbreak().dead.still = TRUE
	var/list/found = find_high(streamed_ground.source:middle_towns(1)[1], "house")
	go_to_stairs(found)
	var/list/at = window_of(found, 0, SOUTH)
	var/obj/structure/window/pane = at[1]
	var/turf/sill = get_turf(pane)
	var/turf/room = at[2]
	var/way = get_dir(room, sill)
	var/turf/street = get_step(sill, way)
	clear_around(get_step(street, way), 1)
	for (var/obj/structure/curtain/C in sill) // any storey
		qdel(C)
	var/mob/living/human/H = survivor("probelook", street)
	H.key = player.key
	streamed_ground.extra_visitors = list()
	settle(1500)
	pane.shatter()
	H.client.tilt_view(TRUE)
	for (var/view in list("in", "out"))
		var/turf/stands = view == "out" ? locate(street.x + 2, street.y - 2, 1) : get_step(room, turn(way, 180))
		H.forceMove(stands)
		turn_view(H, view == "out" ? 45 : 315)
		sleep(20)
		picture_meanwhile("film_sill[view]")
		while (!fexists("got_film_sill[view]"))
			sleep(1)
		for (var/inward in list(TRUE, FALSE))
			var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(inward ? street : room, inward ? turn(way, 180) : way)
			Z.next_act = world.time + 6000
			sleep(8)
			Z.tread(Z.dir)
			sleep(16)
			Z.tread(Z.dir)
			sleep(18)
			qdel(Z)
			sleep(4)
		sleep(10)
	picture("after_film_sill")

/// For a real client: after the view jumps far away and turns at once, as a film camera does, everything that stands still
/// goes by its own place in the drawing order. Televisions and heaps of junk came out in front of the walls that hide them.
/datum/outbreak_probe/proc/look_far()
	var/client/player = viewer()
	if (!player)
		return
	daylight(1)
	var/list/found = find_high(streamed_ground.source:middle_towns(1)[1], "house")
	go_to_stairs(found)
	var/list/at = window_of(found, 0, SOUTH)
	var/turf/room = at[2]
	var/turf/street = locate(room.x, room.y - 3, 1)
	var/turf/far = streamed_ground.turf_at(streamed_ground.world_x(street) - 130, streamed_ground.world_y(street) - 170)
	new /obj/structure/TV(get_step(room, NORTH))
	streamed_ground.extra_visitors = list(street, far)
	settle(1500)
	var/mob/living/human/H = survivor("probelook", street)
	H.key = player.key
	settle(1500)
	H.client.tilt_view(TRUE)
	turn_view(H, 45)
	H.client.set_geometric_los(FALSE)
	sleep(30)
	var/datum/free_view/V = H.client.free_view
	for (var/list/view as anything in list(list(far, 45), list(street, 135), list(far, 45), list(street, 45)))
		H.forceMove(view[1])
		H.client.los_dirty = TRUE
		if (V.quarter != view[2])
			turn_view(H, view[2])
		H.sight |= SEE_TURFS|SEE_OBJS
		sleep(20)
		var/wrong = 0
		for (var/obj/structure/S in V.shown)
			var/image/I = V.shown[S][FREE_PIC_IMAGE]
			if (I.plane == V.tilt_plane && abs(I.layer - V.standing_layer(S)) > 0.0004)
				wrong++
		if (wrong || !V.shown.len)
			say("FAILED: far view at [view[2]] degrees: [wrong] of [V.shown.len] pictures out of order")
	picture_meanwhile("film_far")
	sleep(60)

/// For a real client to film: somebody who drags a cupboard about on the ground and upstairs, from two sides.
/datum/outbreak_probe/proc/look_drag()
	var/client/player = viewer()
	if (!player)
		return
	daylight(1)
	outbreak().dead.still = TRUE
	var/turf/open = open_ground()
	clear_around(open, 8)
	streamed_ground.extra_visitors = list(open)
	var/mob/living/human/H = survivor("probelook", locate(open.x, open.y - 3, open.z))
	H.key = player.key
	sleep(30)
	H.forceMove(locate(open.x, open.y - 3, open.z))
	settle()
	H.client.tilt_view(TRUE)
	for (var/x in open.x - 5 to open.x + 5)
		for (var/y in open.y + 1 to open.y + 2)
			new /obj/structure/loft(locate(x, y, open.z))
	back_up(H, locate(open.x, open.y + 2, open.z)) // where both storeys show
	var/mob/living/human/low = survivor("dragslow", locate(open.x - 4, open.y - 1, open.z))
	low.forceMove(locate(open.x - 4, open.y - 1, open.z))
	var/mob/living/human/high = survivor("dragshigh", locate(open.x - 4, open.y + 1, open.z))
	high.forceMove(locate(open.x - 4, open.y + 1, open.z))
	high.loft_floor = loft_at(high.loc, 1)
	for (var/mob/living/human/P in list(low, high))
		var/obj/structure/closet/C = new(get_step(P, WEST))
		C.anchored = FALSE
		if (P == high)
			C.storey_fitting_put(1)
		usr = P
		P.start_pulling(C)
		check(P.pulling == C, "[P] pulls a cupboard")
	for (var/bearing in list(45, 135))
		for (var/mob/living/human/P in list(low, high)) // back to where they start
			P.pulling.forceMove(locate(open.x - 5, P.y, open.z))
			P.forceMove(locate(open.x - 4, P.y, open.z))
		turn_view(H, bearing)
		sleep(20)
		picture_meanwhile("film_drag[bearing]")
		while (!fexists("got_film_drag[bearing]"))
			sleep(1)
		sleep(5)
		var/way = EAST
		for (var/n in 1 to 6)
			high.loft_step(way, 5)
			// As agent_walk_step() moves a body with no player.
			var/turf/was = low.loc
			var/atom/movable/load = low.pulling
			var/turf/load_was = load?.loc
			low.human_tile_walking_step = TRUE
			low.human_tile_walk_time = 5
			low.Move(get_step(low, way), way)
			low.human_tile_walking_step = FALSE
			if (low.loc != was)
				low.human_tile_step_slide((low.x - was.x) * 32, 0, 5)
				if (load && load.loc != load_was)
					low.human_tile_drag_slide(load, load_was, 5)
			sleep(5)
		sleep(15)
	picture("after_film_drag")

/// For a real client to look at: a crowd of the dead that starts, turns and bunches up at a house, and people without a player who walk about beyond it.
/datum/outbreak_probe/proc/look_crowd()
	var/client/player = viewer()
	if (!player)
		return
	daylight(1)
	var/list/found = find_high(streamed_ground.source:middle_towns(1)[1], "house")
	go_to_stairs(found)
	var/list/at = window_of(found, 0, SOUTH)
	var/turf/front = get_step(get_turf(at[1]), SOUTH)
	clear_around(locate(front.x, front.y - 6, 1), 5)
	var/mob/living/human/H = survivor("probelook", locate(front.x, front.y - 5, 1))
	H.zombie_horde_anchor = FALSE
	H.key = player.key
	streamed_ground.extra_visitors = list()
	settle(1500)
	H.client.tilt_view(TRUE)
	turn_view(H, 300)
	var/list/crowd = list()
	var/list/people = list()
	for (var/n in 1 to 14)
		var/turf/T = locate(front.x - 7 + (n * 5) % 15, front.y - 3 - n % 5, 1)
		if (T.density || (locate(/mob/living) in T))
			continue
		var/mob/living/simple_animal/hostile/human/zombie/walker/Z = new(T)
		Z.move_to_delay = n % 3 ? 6 : 3
		Z.next_act = world.time + 600
		crowd += Z
	for (var/n in 1 to 3)
		var/mob/living/human/P = survivor("probewalk[n]", locate(front.x - 8 + n * 2, front.y - 2 - n % 2, 1))
		P.zombie_horde_anchor = FALSE
		people += P
	sleep(30)
	keep_the_dead_going(300)
	for (var/take in 1 to 2)
		picture_meanwhile("film_crowd[take]")
		sleep(40)
		outbreak().ringing += list(list(front, world.time + 100))
		outbreak().dead.noise(front, 55)
		for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z as anything in crowd)
			Z.next_act = world.time + rand(0, 20)
		for (var/i in 1 to 14)
			for (var/mob/living/human/P as anything in people)
				var/turf/was = P.loc
				var/way = i % 4 < 2 ? (take == 1 ? NORTHEAST : NORTHWEST) : (take == 1 ? SOUTHEAST : SOUTHWEST)
				// As agent_walk_step() moves a body with no player.
				P.human_tile_walking_step = TRUE
				P.human_tile_walk_time = 4
				P.Move(get_step(P, way), way)
				P.human_tile_walking_step = FALSE
				if (P.loc != was && get_dist(was, P) == 1)
					P.human_tile_step_slide((P.x - was.x) * 32, (P.y - was.y) * 32, 4)
			sleep(4)
		sleep(30)

/// For a real client to film: one of the dead and two people without a player who strike east again and again, standing and between steps.
/datum/outbreak_probe/proc/look_blows()
	var/client/player = viewer()
	if (!player)
		return
	outbreak().dead.still = TRUE
	var/turf/open = open_ground()
	clear_around(open, 7)
	streamed_ground.extra_visitors = list(open)
	var/mob/living/human/H = survivor("probelook", open)
	H.key = player.key
	sleep(30)
	H.forceMove(locate(open.x, open.y - 4, open.z))
	settle()
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = new(open)
	Z.next_act = world.time + 6000
	var/mob/living/human/stands = survivor("blows1", locate(open.x - 4, open.y + 2, open.z))
	stands.forceMove(locate(open.x - 4, open.y + 2, open.z))
	var/mob/living/human/walks = survivor("blows2", locate(open.x + 3, open.y + 2, open.z))
	walks.forceMove(locate(open.x + 3, open.y + 2, open.z))
	var/mob/living/simple_animal/hostile/human/zombie/walker/steps = new(locate(open.x - 4, open.y - 2, open.z))
	steps.next_act = world.time + 6000
	for (var/bearing in list(225, 45))
		H.client.tilt_view(!!bearing)
		turn_view(H, bearing)
		sleep(20)
		picture_meanwhile("film_blows[bearing]")
		sleep(20)
		for (var/n in 1 to 6)
			for (var/mob/living/M in list(Z, steps, stands, walks))
				M.dir = EAST
				M.do_attack_animation(get_step(M, EAST))
			sleep(12)
			var/turf/was = walks.loc
			var/way = n % 2 ? WEST : EAST
			walks.human_tile_walking_step = TRUE
			walks.Move(get_step(walks, way), way)
			walks.human_tile_walking_step = FALSE
			if (walks.loc != was)
				walks.human_tile_step_slide((walks.x - was.x) * 32, 0, 6)
			step(steps, way)
			sleep(2)
		sleep(30)
	picture("after_film_blows")

/// For a real client to look at: boxes of earth with crops, and kilns and furnaces cold and lit, turned every way.
/datum/outbreak_probe/proc/look_kilns()
	var/client/player = viewer()
	if (!player)
		return
	season = SEASON_SUMMER
	var/turf/open = open_ground()
	streamed_ground.extra_visitors = list(open)
	settle()
	clear_around(open, 7)
	var/mob/living/human/H = survivor("probelook", locate(open.x, open.y - 1, 1))
	H.key = player.key
	streamed_ground.extra_visitors = list()
	sleep(50)
	var/n = 0
	for (var/what in list(null, "carrot", "tomato", "corn", "cabbage"))
		var/obj/structure/hydroponics_tray/planter/box = new(locate(open.x - 4 + n * 2, open.y - 3, 1))
		box.earth = n ? 2 : 1
		box.crop = what
		box.stage = 3 + n % 2 * 4
		box.update_icon()
		n++
	n = 0
	for (var/kind in list(/obj/structure/furnace/kiln/stone/campfire, /obj/structure/furnace/kiln/sandstone, /obj/structure/furnace/kiln, /obj/structure/furnace, /obj/structure/furnace/blast_furnace, /obj/structure/furnace/lime_kiln))
		for (var/lit in 0 to 1)
			var/obj/structure/furnace/F = new kind(locate(open.x - 5 + n * 2, open.y + 1 + lit * 2, 1))
			F.on = lit
			F.update_icon()
			check(tilt_model(F), "[F] has a shape[lit ? " when lit" : ""]")
		n++
	H.client.tilt_view(TRUE)
	for (var/bearing in list(0, 45, 150))
		turn_view(H, bearing)
		picture("kilns[bearing]")

/datum/outbreak_probe/proc/up_there(mob/living/M)
	return storey_of(M) == 1

/datum/outbreak_probe/proc/down_there(mob/living/M)
	return !storey_of(M)

/// A county begun before its buildings had upper floors: changed buildings stay as they are.
/datum/outbreak_probe/proc/old_county()
	outbreak().dead.still = TRUE
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/datum/outbreak_cell/C = county.middle_towns(1)[1]
	streamed_ground.begun_low = TRUE
	var/list/changed = find_high(C, "house")
	var/list/untouched = find_high(C, "house", 6)
	// Write a change into the first house while it has no floor, as the older game would have.
	var/datum/zombie_city_building/D = changed["D"]
	streamed_ground.raised["[changed["x0"] + D.x1 - 1],[changed["y0"] + D.y1 - 1]"] = FALSE
	county.drawn = list()
	county.current = null
	var/x = changed["stairs"][1]
	var/y = changed["stairs"][2]
	streamed_ground.extra_visitors = list(streamed_ground.turf_at(x, y))
	settle()
	new /obj/item/weapon/crowbar(streamed_ground.turf_at(x, y, FALSE))
	check(empty(), "the changed house is written down")
	streamed_ground.raised = list()
	county.drawn = list()
	county.current = null
	check(!go_to_stairs(changed), "a house somebody changed keeps its one floor")
	var/list/up_here = null
	for (var/turf/T in block(streamed_ground.turf_at(changed["x0"] + D.x1 - 1, changed["y0"] + D.y1 - 1, FALSE), streamed_ground.turf_at(changed["x0"] + D.x2 - 1, changed["y0"] + D.y2 - 1, FALSE)))
		if (loft_at(T, 1))
			LAZYADD(up_here, T)
	check(!length(up_here), "and has nothing over it")
	check(locate(/obj/item/weapon/crowbar) in streamed_ground.turf_at(x, y, FALSE), "with what was left in it") // any storey
	var/obj/structure/loft_stairs/S = go_to_stairs(untouched)
	check(S, "a house nobody touched gets its upper floor")
	// And it is not taken for an old one once somebody changes it.
	new /obj/item/weapon/crowbar(S.top_turf())
	check(empty() && fexists("[streamed_ground.folder]floors.json"), "which buildings have one is written down")
	streamed_ground.raised = list()
	streamed_ground.read_raised()
	county.drawn = list()
	county.current = null
	check(go_to_stairs(untouched), "a house with an upper floor keeps it when somebody changes it")

// ---------------------------------------------------------------- making things

/// Clothes of the dead torn into cloth, and what is made of it.
/datum/outbreak_probe/proc/cloth()
	outbreak().dead.still = TRUE
	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 5)
	var/mob/living/human/H = survivor("probecloth", T)
	for (var/obj/item/I in list(H.l_hand, H.r_hand))
		H.drop_from_inventory(I)
		qdel(I)
	H.a_intent = I_HELP
	check(outbreak_torn_cloth(/obj/item/clothing/under/modern2) == 1 && outbreak_torn_cloth(/obj/item/clothing/suit/storage/jacket/navy_suit) == 2, "a shirt gives 1 cloth and a jacket 2")
	for (var/path in list(/obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown, /obj/item/clothing/shoes/workboots, /obj/item/clothing/head/helmet/kevlarhelmet, /obj/item/clothing/accessory/armor/coldwar/pasgt, /obj/item/weapon/storage/backpack/duffel, null))
		check(!outbreak_torn_cloth(path), "no cloth comes of [path || "nothing"]")

	// A body: its pockets first, then what it still wears.
	var/mob/living/simple_animal/hostile/human/zombie/walker/Z = walker(locate(T.x + 1, T.y, T.z))
	Z.dress(list(/obj/item/clothing/under/modern2, /obj/item/clothing/suit/storage/jacket/navy_suit, /obj/item/clothing/shoes/workboots))
	Z.death()
	var/obj/structure/outbreak_body/B = locate() in locate(T.x + 1, T.y, T.z)
	check(B && length(B.cloth_left()) == 2, "one of the dead falls with its clothes on")
	B.searched = TRUE
	new /obj/item/clothing/under/modern2(B)
	B.attack_hand(H)
	check((locate(/obj/item/clothing/under/modern2) in B.loc) && length(B.cloth_left()) == 1 && !H.get_active_hand(), "what can still be worn comes off it, and is not torn as well")
	var/drawn = B.overlays.len
	B.attack_hand(H)
	var/obj/item/stack/material/cloth/S = H.get_active_hand()
	check(istype(S) && S.amount == 2, "clicked again, its jacket is torn into 2 cloth ([S?.amount])")
	check(!length(B.cloth_left()) && B.overlays.len < drawn && findtext(B.outfit, "workboots"), "and it wears it no more, only its boots")
	check(findtext(json_encode(streamed_ground.tile_record(B.loc, TRUE)), "workboots") && !findtext(json_encode(streamed_ground.tile_record(B.loc, TRUE)), "navy_suit"), "which is written down with the ground")
	B.attack_hand(H)
	check(S.amount == 2 && !QDELETED(B), "a third time there is nothing left")

	// Held clothes.
	H.swap_hand()
	var/obj/item/clothing/suit/storage/jacket/navy_suit/J = new(T)
	var/obj/item/weapon/screwdriver/tool = new(J.pockets)
	H.put_in_active_hand(J)
	J.secondary_attack_self(H)
	check(QDELETED(J) && S.amount == 4 && !(locate(/obj/item/stack/material/rags) in T), "a jacket in the hand is torn onto the cloth in the other ([S.amount])")
	check(!QDELETED(tool) && tool.loc == T, "and what was in its pocket falls out")
	var/obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown/L = new(T)
	check(!outbreak_tear_up(L, H) && !QDELETED(L), "a leather jacket is left to the other ways")
	qdel(L)

	// What it is for.
	for (var/path in list(/obj/item/stack/medical/bruise_pack/bint, /obj/structure/curtain))
		check(crafting_recipe_allowed(H, "[path]"), "anybody can make [path] of it")
		var/found = FALSE
		for (var/list/row in craftlist_lists["global"])
			if (row[1] == "/material/cloth/" && row[3] == "[path]" && text2num(row[4]) == 1)
				found = TRUE
		check(found, "and one cloth is enough")
	S.recipes = S.material.get_recipes_civs(H) // as when it is used in the hand
	var/list/wanted = list()
	for (var/entry in S.recipes)
		var/datum/stack_recipe_list/group = entry
		for (var/datum/stack_recipe/R in (istype(group) ? group.recipes : list(entry)))
			if (R.result_type == /obj/item/stack/medical/bruise_pack/bint || R.result_type == /obj/structure/curtain)
				wanted[R.title] = R
	check(wanted["bandages"] && wanted["cloth curtain"], "both are in the crafting list of the cloth ([english_list(wanted)])")
	H.swap_hand()
	for (var/title in wanted)
		S.produce_recipe(wanted[title], 1, H)
	var/obj/item/stack/medical/bruise_pack/bint/bandage = (locate() in T) || (locate() in H)
	check(bandage, "a bandage is made of it ([bandage?.amount])")
	check(locate(/obj/structure/curtain) in range(1, T), "and a curtain")
	check(S.amount == 2, "each for one cloth ([S.amount] of 4 left)")
	qdel(B)

/// The game's own crafts are open to a survivor without any trade.
/datum/outbreak_probe/proc/making()
	var/turf/T = open_ground()
	streamed_ground.extra_visitors = list(T)
	settle()
	clear_around(T, 5)
	var/mob/living/human/H = survivor("probemaker", T)
	for (var/path in list(/obj/structure/canner, /obj/structure/dehydrator, /obj/structure/salting_container, /obj/covers/stone_wall, /obj/covers/stone_wall/brick, /obj/covers/wood_wall/log_build/corner, /obj/structure/loom, /obj/structure/furnace/kiln, /obj/structure/anvil, /obj/structure/workshop_machine/potters_wheel, /obj/structure/workshop_machine/glass_bench, /obj/structure/component_workbench/joiner, /obj/structure/workshop_machine/lathe/pole, /obj/item/weapon/radio/walkietalkie))
		check(crafting_recipe_allowed(H, "[path]"), "anybody can make [path]")

	// Canning.
	var/obj/structure/canner/press = new(locate(T.x + 1, T.y, T.z))
	var/obj/item/weapon/can/tin = new(T)
	H.put_in_active_hand(tin)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/carrot/carrot = new(T)
	tin.attackby(carrot, H)
	press.attackby(tin, H)
	check(tin.sealed && !tin.open && (carrot in tin.stored), "food can be canned")

	var/twx = streamed_ground.world_x(T)
	var/twy = streamed_ground.world_y(T)
	// A piece of a car that somebody took off is there again after the ground was away.
	var/obj/structure/vehicleparts/frame/loose = new(locate(T.x - 2, T.y, T.z))
	loose.name = "bent frame"
	H.forceMove(locate(T.x, T.y + 3, T.z))
	outbreak().present -= "probemaker"
	qdel(H)
	check(empty(), "the ground unloads")
	streamed_ground.extra_visitors = list(list(twx, twy))
	settle()
	T = streamed_ground.turf_at(twx, twy, FALSE)
	var/found = 0
	for (var/obj/structure/vehicleparts/frame/one in locate(T.x - 2, T.y, T.z)) // any storey
		found += one.name == "bent frame"
	check(found == 1, "a loose frame is kept ([found])")

/// For a real client: the forecourt of a garage and the workshops of every trade.
/datum/outbreak_probe/proc/look_trades()
	var/client/player = viewer()
	if (!player)
		return
	var/datum/outbreak/O = outbreak()
	var/datum/ground_source/outbreak/county = streamed_ground.source
	O.dead.still = TRUE
	daylight(1)
	var/mob/living/human/H = survivor("probelook", O.starting_place())
	H.key = player.key
	var/list/seen = list()
	for (var/datum/outbreak_cell/C in county.middle_towns(3))
		for (var/column in 1 to C.columns.len - 1)
			for (var/row in 1 to C.rows.len - 1)
				if (county.district_at(C, column, row) == "country")
					continue
				var/datum/zombie_city_generator/G = county.block_plan(C, column, row)
				for (var/datum/zombie_city_building/D in G.layout.buildings)
					var/what = D.kind == "workshop" ? D.table : (D.kind == "garage" ? "forecourt" : null)
					if (!what || seen[what])
						continue
					var/list/at = null
					for (var/x in D.x1 to D.x2)
						for (var/y in 1 to G.h)
							var/prop = G.props[G.index(x, y)]
							if (what == "forecourt" ? prop == /obj/structure/fuelpump/outbreak : (y > D.y1 && y < D.y2 && (ispath(prop, /obj/structure/workshop_machine) || ispath(prop, /obj/structure/component_workbench) || ispath(prop, /obj/structure/loom))))
								at = list(x, y)
					if (!at)
						continue
					seen[what] = TRUE
					var/x = C.columns[column][1] + C.columns[column][2] + at[1] - 1
					var/y = C.rows[row][1] + C.rows[row][2] + at[2] - 1
					streamed_ground.require(x, y)
					var/turf/target_t = streamed_ground.turf_at(x, y, FALSE)
					for (var/turf/T in range(3, target_t))
						if (get_area(T) == get_area(target_t) && !O.turf_blocked(T))
							H.forceMove(T)
							if (get_dist(T, target_t) <= 2)
								break
					settle()
					shots(H, what)
				sleep(world.tick_lag)
	say("seen: [json_encode(seen)]")
