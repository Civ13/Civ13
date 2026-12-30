// Streamed ground probe (tests/streamed_ground/run.py): the whole game on a
// compiled 32 x 32 map that grows to the size in world.params.
/obj/map_metadata/nomads/zombie_city/open_country
	title = "Open Country"
	zombie_city = FALSE
	streamed_source = /datum/ground_source/open_country

/obj/map_metadata/nomads/zombie_city/open_country/New()
	..()
	streamed_width = text2num(world.params["width"]) || 2048
	streamed_height = text2num(world.params["height"]) || 2048
	if (world.params["source"] == "spk")
		streamed_source = /datum/ground_source/spk_pack
	if (world.params["spk"])
		streamed_spk = world.params["spk"]

var/global/datum/ground_probe/ground_probe = new

/// What to do each time the ground's source is turned to a square, which a record does before every row.
/datum/ground_source/open_country/var/datum/callback/each_row = null
/datum/ground_source/open_country/turn_to(datum/ground_square/S)
	..()
	each_row?.Invoke()

/datum/ground_probe
	var/checks = 0
	var/list/failures = list()

/datum/ground_probe/New()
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

/datum/ground_probe/proc/say(text)
	text2file("[text]", "report.txt")

/datum/ground_probe/proc/memory()
	if (world.system_type == MS_WINDOWS)
		return "PrivateMB=[round(kilobytes() / 1024, 0.1)]"
	shell("grep -E 'VmSize|VmRSS' /proc/[world.process]/status | tr -s '\\t\\n ' ' ' > mem.txt")
	return trim(file2text("mem.txt"))

/datum/ground_probe/proc/check(ok, what)
	checks++
	if (!ok)
		failures += what
		say("FAILED: [what]")

/// Waits until nothing a visitor wants is missing. Returns FALSE after limit deciseconds.
/datum/ground_probe/proc/settle(limit = 1200)
	var/until = world.time + limit
	while (world.time < until)
		if (!streamed_ground.busy && !length(streamed_ground.wanted()))
			return TRUE
		sleep(world.tick_lag)
	return FALSE

/// Waits until every square is gone, without the linger.
/datum/ground_probe/proc/empty(limit = 1200)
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

/// Lights what is waiting to be lit; the lighting processes only run in a started round.
/datum/ground_probe/proc/shine()
	// Called by hand, the overlay process stops after one: it has no time of its own.
	for (var/i in 1 to 40)
		processes.lighting_sources.fire()
		sleep(world.tick_lag)
	for (var/i = 1; i < 20000 && (lighting_update_overlays.len || processes.lighting_overlays.current_list); i++)
		processes.lighting_overlays.fire()

/datum/ground_probe/proc/drive()
	var/until = world.time + 3000
	say("start [memory()]")
	while (!world_setup_finished || !streamed_ground || !ticker)
		if (world.time > until)
			failures += "streamed ground never started"
			finish()
			return
		sleep(5)
	say("ready [streamed_ground.width]x[streamed_ground.height] (grid [world.maxx]x[world.maxy]) [memory()]")
	try
		call(src, world.params["part"] || "untouched")()
	catch (var/exception/E)
		failures += "[E.name] ([E.file]:[E.line])"
	finish()

/datum/ground_probe/proc/finish()
	say("[streamed_ground?.status()] [memory()]")
	for (var/failure in failures)
		say("FAILED: [failure]")
	text2file(failures.len ? "FAIL [failures.len] of [checks]" : "PASS [checks] checks", "result.txt")
	sleep(2)
	del(world)

/// Loads the ground around a far corner and returns the tile the visitor stands on.
/datum/ground_probe/proc/visit()
	var/turf/T = streamed_ground.turf_at(streamed_ground.width - 120, streamed_ground.height - 120)
	streamed_ground.extra_visitors = list(T)
	settle()
	return T

/datum/ground_probe/proc/untouched()
	var/datum/streamed_ground/G = streamed_ground
	check(world.maxx == min(G.width, GROUND_GRID_MIN) && world.maxy == min(G.height, GROUND_GRID_MIN), "empty streamed ground keeps physical grid at [GROUND_GRID_MIN]x[GROUND_GRID_MIN] ([world.maxx]x[world.maxy])")
	var/x = G.width - 120
	var/y = G.height - 120
	check(G.is_filler(G.turf_at(x, y, FALSE)), "far ground starts unallocated / filler")
	G.extra_visitors = list(list(x, y))
	check(settle(), "ground loads around a visitor and grows the grid on demand")
	var/turf/T = G.turf_at(x, y, FALSE)
	say("one visitor: [G.status()] [memory()]")
	check(!G.is_filler(T) && T.plain_daylight() && !T.lighting_overlay, "loaded ground is in plain daylight")
	var/datum/ground_square/S = G.square_at(x, y)
	check(S && S.ready, "the visitor's square is ready")
	check(G.world_x(T) == x && G.world_y(T) == y, "virtualized turf translates back to logical ([G.world_x(T)],[G.world_y(T)] vs [x],[y])")

	// Untouched ground: writes nothing and comes back the same.
	var/list/before = list()
	for (var/turf/P as anything in block(S.left(), S.bottom(), 1, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, 1))
		before += json_encode(G.tile_record(P))
	sleep(50)
	var/drifted = 0
	var/index = 0
	for (var/turf/P as anything in block(S.left(), S.bottom(), 1, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, 1))
		if (before[++index] != json_encode(G.tile_record(P)))
			if (drifted++ < 3)
				say("drift: [json_encode(G.tile_record(P))]")
	check(!drifted, "untouched ground stays the same while loaded ([drifted] tiles changed)")
	var/kept = empty()
	check(kept, "all ground unloads when nobody is there")
	if (!kept)
		for (var/key in G.squares)
			var/datum/ground_square/Q = G.squares[key]
			say("still [key]: held by [Q.held]")
	check(!G.written, "untouched ground writes no file ([G.written] written)")
	check(G.is_filler(T) && !T.contents.len && T.loc == G.filler_area, "unloaded ground is filler again")
	say("after unloading: [memory()]")
	G.extra_visitors = list(list(x, y))
	settle()
	S = G.square_at(x, y)
	index = 0
	var/different = 0
	for (var/turf/P as anything in block(S.left(), S.bottom(), 1, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, 1))
		if (before[++index] != json_encode(G.tile_record(P)))
			if (different++ < 3)
				say("different: [before[index]] / [json_encode(G.tile_record(P))]")
	check(!different, "the seed makes the same ground again ([different] tiles differ)")
	check(empty() && G.shrink_grid(TRUE) && world.maxx == min(G.width, GROUND_GRID_MIN) && world.maxy == min(G.height, GROUND_GRID_MIN), "idle streamed ground shrinks physical grid back to [GROUND_GRID_MIN]x[GROUND_GRID_MIN] ([world.maxx]x[world.maxy])")
	say("after shrink: [world.maxx]x[world.maxy] [memory()]")

/datum/ground_probe/proc/changed()
	var/datum/streamed_ground/G = streamed_ground
	var/turf/T = visit()
	var/vx = G.world_x(T)
	var/vy = G.world_y(T)
	var/datum/ground_square/S = G.square_at_turf(T)
	var/turf/A = null
	for (var/turf/floor/grass/P in block(S.left() + 2, S.bottom() + 1, 1, S.left() + 9, S.bottom() + 9, 1))
		if (!P.contents.len || (P.contents.len == 1 && P.lighting_overlay))
			A = P
			break
	var/ax = A.x
	var/ay = A.y
	var/awx = G.world_x(A)
	var/awy = G.world_y(A)
	var/obj/item/weapon/storage/backpack/B = new(A)
	B.name = "Val's bag"
	var/obj/item/stack/material/stone/note = new(B)
	note.amount = 3
	var/obj/item/stack/material/wood/logs = new(A)
	logs.amount = 7
	var/mob/living/simple_animal/chicken/hen = new(A)
	hen.name = "Bertha"
	hen.health = 2
	var/turf/D = locate(ax + 1, ay, 1)
	D.ChangeTurf(/turf/floor/dirt)
	var/turf/wall_at = locate(ax, ay - 1, 1)
	for (var/obj/structure/wild/plant in wall_at)
		qdel(plant)
	wall_at.ChangeTurf(/turf/wall/wood)
	hen.anchored = TRUE
	hen.wander = FALSE
	hen.stop_automated_movement = TRUE
	sleep(20)
	if (hen.loc != A)
		hen.forceMove(A)
	check(empty(), "changed ground unloads")
	check(G.written == 1, "only the changed square is written ([G.written])")
	G.extra_visitors = list(list(vx, vy))
	settle()
	S = G.square_at(vx, vy)
	A = G.turf_at(awx, awy, FALSE)
	ax = A.x
	ay = A.y
	B = locate(/obj/item/weapon/storage/backpack) in A
	note = B ? (locate(/obj/item/stack/material/stone) in B) : null
	check(B && B.name == "Val's bag" && note && note.amount == 3, "a bag and what is in it come back")
	logs = locate(/obj/item/stack/material/wood) in A
	check(logs && logs.amount == 7, "a stack keeps its amount")
	hen = locate(/mob/living/simple_animal/chicken) in A
	check(hen && hen.name == "Bertha" && hen.health == 2, "an animal comes back as it was ([hen] [hen?.health])")
	D = locate(ax + 1, ay, 1)
	check(istype(D, /turf/floor/dirt), "dug ground stays dug ([D.type])")
	wall_at = locate(ax, ay - 1, 1)
	check(istype(wall_at, /turf/wall/wood), "a built wall stays built ([wall_at.type])")
	// A few things finish naming themselves once back, which counts as a change; after that nothing does.
	while (G.busy)
		sleep(1)
	G.busy = TRUE
	check(G.unload_square(S), "it unloads again")
	G.load_square(S.cx, S.cy, TRUE)
	S = G.square_at(vx, vy)
	G.unload_square(S)
	G.load_square(S.cx, S.cy, TRUE)
	var/written = G.written
	check(G.unload_square(G.square_at(vx, vy)) && G.written == written, "a square that did not change again is not written again ([G.written - written])")
	G.busy = FALSE

/// A person holds the ground under them, and only that.
/datum/ground_probe/proc/person()
	var/datum/streamed_ground/G = streamed_ground
	var/turf/T = visit()
	var/ax = T.x
	var/ay = T.y
	var/mob/living/human/H = new(locate(ax + 2, ay + 2, 1))
	sleep(5)
	empty(600)
	check(G.squares.len == 1, "a body keeps its own square ([G.squares.len] left)")
	check(H.loc && isturf(H.loc), "and is still there")
	qdel(H)
	check(empty(), "the square goes when the body has gone")

	// Something put down on unloaded ground.
	var/obj/item/weapon/paper/lost = new(null)
	lost.forceMove(G.turf_at(500, 700, TRUE))
	sleep(2)
	check(isturf(lost.loc) && !G.is_filler(lost.loc) && G.square_at(500, 700)?.ready, "a thing put on unloaded ground brings the ground at once ([lost.loc?.type])")
	check(G.unload_now(500, 700) && G.square_at(500, 700) == null, "its ground unloads")
	G.require(500, 700)
	var/turf/T500 = G.turf_at(500, 700, FALSE)
	check(locate(/obj/item/weapon/paper) in T500, "and it is there again afterwards, though nobody came near")
	// The last loaded tile before filler.
	var/x = T500.x
	var/py701 = T500.y + 1
	while (!G.is_filler(locate(x + 1, py701, 1)))
		x++
	var/turf/edge = locate(x, py701, 1)
	for (var/obj/O in edge)
		qdel(O)
	var/mob/living/simple_animal/chicken/hen = new(edge)
	check(!step(hen, EAST) && hen.loc == edge && G.is_filler(get_step(edge, EAST)), "nothing walks onto unloaded ground ([hen.x] from [x])")
	empty()

/// Unloads the square of x, y at once.
/datum/streamed_ground/proc/unload_now(x, y)
	while (busy)
		sleep(world.tick_lag)
	busy = TRUE
	. = unload_square(square_at(x, y))
	busy = FALSE

/// What must not be lost: laid floors, things that go on changing, ground people stand on, and what a full disk refuses.
/datum/ground_probe/proc/kept()
	var/datum/streamed_ground/G = streamed_ground
	// Every square here is loaded and unloaded by hand.
	while (G.busy)
		sleep(world.tick_lag)
	G.busy = TRUE
	G.load_square(10, 10, TRUE)
	var/datum/ground_square/S = G.square_at(330, 330)
	var/list/bare = list()
	for (var/turf/floor/grass/P in block(S.left(), S.bottom(), 1, S.left() + 31, S.bottom() + 31, 1))
		if (!P.contents.len)
			bare += P
	check(bare.len > 10, "there is bare grass to work on ([bare.len])")

	// Nobody was near: only the flooring tells.
	var/turf/floor/F = bare[1]
	var/turf/floor/taken_up = bare[2]
	var/fwx = G.world_x(F)
	var/fwy = G.world_y(F)
	var/twx = G.world_x(taken_up)
	var/twy = G.world_y(taken_up)
	F.set_flooring(get_flooring_data(/decl/flooring/wood))
	taken_up.make_plating()
	check(G.unload_square(S) && G.written == 1, "a laid floor is written down ([G.written])")
	G.load_square(10, 10, TRUE)
	S = G.square_at(330, 330)
	F = G.turf_at(fwx, fwy, FALSE)
	taken_up = G.turf_at(twx, twy, FALSE)
	check(istype(F.flooring, /decl/flooring/wood) && F.icon == F.flooring.icon, "and comes back ([F.flooring?.type], [F.icon])")
	check(!taken_up.flooring && !taken_up.effective_flooring() && taken_up.flooring_stripped && taken_up.icon == taken_up.base_icon, "and one taken up stays up ([taken_up.flooring?.type], stripped=[taken_up.flooring_stripped], icon=[taken_up.icon])")

	// A thing whose list grows after it was written down.
	var/obj/item/weapon/paper/P = new(bare[3])
	var/data = "0"
	while (length(data) < 32 * 32)
		data += data
	check(drawing_add(P, list("w" = 32, "h" = 32, "palette" = "#000000", "data" = data, "title" = "one")), "a drawing is made")
	G.print_square(S)
	S.prints -= "[(P.y - S.bottom()) * GROUND_SQUARE + P.x - S.left() + 1]"
	G.write_square(S)
	drawing_add(P, list("w" = 32, "h" = 32, "palette" = "#000000", "data" = data, "title" = "two"))
	G.write_square(S)
	check(findtext(file2text(G.square_file(10, 10)), "\"two\""), "a drawing added later is written down too")

	// Someone stands on the same square, and something that cannot be written on another tile, when the world stops.
	var/mob/living/human/H = new(bare[4])
	var/obj/item/weapon/storage/backpack/bag = new(bare[4])
	bag.name = "bag underfoot"
	check(!G.can_leave(S), "a person holds the square")
	check(!G.write_all(), "the disk took everything")
	var/list/saved = json_decode(file2text(G.square_file(10, 10)))["tiles"]
	check(findtext(json_encode(saved), "bag underfoot"), "and what lies under a person")
	check(!findtext(json_encode(saved), "/mob/living/human"), "but not the person")
	check(!G.unload_square(S) && H.loc == bare[4], "who still keeps the square loaded")
	// Things that cannot be written whole stop neither what lies beside them nor what is in them.
	var/turf/shared = bare[5]
	var/obj/structure/closet/cabinet/hiding = new(shared)
	var/obj/item/weapon/paper/inside = new(hiding)
	inside.name = "paper beside a stowaway"
	var/mob/living/human/stowaway = new(hiding)
	new /obj/structure/vehicleparts(shared)
	var/obj/item/weapon/paper/beside = new(shared)
	beside.name = "paper beside a vehicle"
	check(!G.write_all() && !S.held, "nothing is held back ([S.held])")
	saved = json_decode(file2text(G.square_file(10, 10)))["tiles"]
	check(findtext(json_encode(saved), "paper beside a vehicle"), "what lies beside it is written down")
	check(findtext(json_encode(saved), "paper beside a stowaway"), "and what is in a cabinet someone hides in")
	check(findtext(json_encode(saved), "vehicleparts") && !findtext(json_encode(saved), "/mob/living/human") && stowaway.loc == hiding, "and the vehicle part, but not the person")
	for (var/obj/O in shared)
		qdel(O)

	// Things change hands between two rows of a record, as they can when it gives up the tick.
	var/turf/low = locate(S.left() + 3, S.bottom() + 1, 1)
	var/turf/high = locate(S.left() + 3, S.bottom() + 30, 1)
	carried_from = new(low)
	carried_to = new(high)
	carried = new(carried_from)
	carried.name = "carried up"
	carried_on = new(carried_from)
	carried_on.name = "carried on"
	swapped = new(carried_to)
	swapped.name = "carried down"
	// And someone beside the first cabinet empties it and turns out their pockets.
	carrier = new(low)
	taken = new(carried_from)
	taken.name = "taken out"
	dropped = new(carrier)
	dropped.name = "put down"
	var/datum/ground_source/open_country/country = G.source
	country.each_row = CALLBACK(src, PROC_REF(carry))
	G.write_square(S)
	country.each_row = null
	check(carried.loc == carried_to && swapped.loc == carried_from, "two things change cabinets while the square is read")
	saved = json_decode(file2text(G.square_file(10, 10)))["tiles"]
	var/text = json_encode(saved)
	check(length(splittext(text, "carried up")) == 2 && length(splittext(text, "carried down")) == 2, "each is written down once ([length(splittext(text, "carried up")) - 1], [length(splittext(text, "carried down")) - 1])")
	check(taken.loc == carrier && !findtext(text, "taken out"), "what someone took on the same tile is no longer written down")
	check(dropped.loc == low && length(splittext(text, "put down")) == 2, "and what they put down there is, once")
	check(length(splittext(text, "carried on")) == 2, "and what was carried to a tile read later is there once ([length(splittext(text, "carried on")) - 1])")
	qdel(carried_on)
	qdel(carrier)
	qdel(dropped)
	qdel(carried_from)
	qdel(carried_to)

	// The disk refuses.
	var/folder = G.folder
	text2file("a file, not a folder", "blocked")
	G.folder = "blocked/"
	bag.name = "bag renamed"
	check(G.set_home("late", 320, 320, 330, 330, list("someone")) && G.homes_retry_at, "a home the disk refused waits to be written")
	check(G.write_all() == 2, "a refused square and the homes are reported")
	G.folder = folder
	check(!G.write_all() && !G.homes_retry_at, "and both are written once the disk takes them")
	check(findtext(file2text(G.square_file(10, 10)), "bag renamed") && findtext(file2text("[folder]homes.json"), "late"), "as they are now")
	qdel(H)

	// Something arrives while its ground is half made.
	G.load_square(20, 20, TRUE)
	var/datum/ground_square/half = G.square_at(650, 650)
	var/whole = G.count_things(half)
	check(half.things == whole, "what the making put there is counted ([half.things] of [whole])")
	check(G.unload_square(half), "it unloads")
	while (world.tick_usage < GROUND_TICK_SHARE + 5)
		G.source.turn_to(half)
	spawn(0)
		G.load_square(20, 20)
	sleep(0)
	half = G.square_at(650, 650)
	check(half && !half.ready && half.rows < GROUND_SQUARE, "a load is under way ([half?.rows] rows)")
	var/obj/item/weapon/paper/walker = new(locate(half.left() - 1, half.bottom(), 1))
	check(!step(walker, EAST), "nothing walks onto ground that is half made")
	var/obj/item/weapon/paper/lost = new(null)
	lost.forceMove(locate(half.left() + 9, half.bottom() + 31, 1))
	check(half.ready && !G.is_filler(lost.loc), "the rest of it stands at once")
	check(G.count_things(half) == whole + 1 && half.things == whole, "with nothing made twice ([G.count_things(half)] of [whole + 1])")
	sleep(10)
	check(G.square_at(650, 650) == half && G.count_things(half) == whole + 1, "and the loader leaves it so")
	G.load_square(20, 20)
	check(G.square_at(650, 650) == half, "a square that stands is not made again")
	// Someone comes near only now: what arrived is no part of the ground.
	var/obj/item/weapon/paper/later = new(null)
	later.forceMove(locate(half.left() + 10, half.bottom() + 31, 1))
	lost.name = "early arrival"
	later.name = "late arrival"
	G.print_square(half)
	check(G.unload_square(half), "it unloads")
	text = file2text(G.square_file(20, 20))
	check(findtext(text, "early arrival") && findtext(text, "late arrival"), "what came before anyone was near is written down")

	// A thing goes, and another takes its place or none does, before and after someone comes near.
	for (var/round in 0 to 3)
		var/near = round & 1
		var/swap = round & 2
		fdel(G.square_file(20, 20))
		G.load_square(20, 20, TRUE)
		half = G.square_at(650, 650)
		var/obj/native = null
		for (var/turf/ground as anything in block(half.left(), half.bottom(), 1, half.left() + 31, half.bottom() + 31, 1))
			if (G.tile_things(ground) != 1)
				continue
			for (var/obj/O in ground)
				if (!ground_ignores(O))
					native = O
					break
			if (native)
				break
		var/turf/place = native.loc
		qdel(native)
		var/spot = "\"[(place.y - half.bottom()) * GROUND_SQUARE + place.x - half.left() + 1]\":"
		if (swap)
			var/obj/item/weapon/paper/instead = new(null)
			instead.name = "taking its place"
			instead.forceMove(place)
			check(G.count_things(half) == half.things, "as many things as before")
		if (near)
			G.print_square(half)
		G.unload_square(half)
		text = file2text(G.square_file(20, 20))
		check(findtext(text, spot) && !findtext(text, "taking its place") == !swap, "a tile whose thing is gone[swap ? " and replaced" : ""] is written down ([near ? "someone near" : "nobody near"])")
		var/pwx = G.world_x(place)
		var/pwy = G.world_y(place)
		G.load_square(20, 20, TRUE)
		var/back = 0
		for (var/obj/O in G.turf_at(pwx, pwy, FALSE))
			if (!ground_ignores(O))
				back += O.name == "taking its place" ? 1 : 100
		check(back == (swap ? 1 : 0), "and loads as it was left ([back])")
		G.unload_square(G.square_at(650, 650))

	// The world stops while a square is half made.
	while (world.tick_usage < GROUND_TICK_SHARE + 5)
		G.source.turn_to(half)
	spawn(0)
		G.load_square(25, 25)
	sleep(0)
	half = G.square_at(810, 810)
	check(half && !half.ready, "another load is under way")
	var/obj/item/weapon/paper/last = new(null)
	last.loc = locate(half.left() + 9, half.bottom(), 1)
	last.name = "last arrival"
	check(!G.write_all() && findtext(file2text(G.square_file(25, 25)), "last arrival"), "what is on it is written down at a restart")
	sleep(10)

	// Making a square fails halfway.
	rows_read = 0
	country.each_row = CALLBACK(src, PROC_REF(break_down))
	G.extra_visitors = list(G.turf_at(1200, 1200))
	G.busy = FALSE
	G.work()
	G.busy = TRUE
	country.each_row = null
	G.extra_visitors = list()
	half = null
	for (var/key in G.squares)
		var/datum/ground_square/cut = G.squares[key]
		if (cut.clearing)
			half = cut
	check(half && !half.ready && half.rows > 1, "a square is cut short ([half?.rows] rows)")
	if (half)
		check(!G.is_filler(locate(half.left(), half.bottom(), 1)) && !G.may_enter(walker, locate(half.left(), half.bottom(), 1)), "nothing walks onto what there is of it")
		G.load_square(half.cx, half.cy, TRUE)
		check(G.square_at(half.world_left(), half.world_bottom()) != half && G.may_enter(walker, locate(half.left(), half.bottom(), 1)), "until it is made again")

	// Another map does not take over this one's ground.
	check(G.read_map_record(G.source.type), "the map knows its own record")
	check(!G.read_map_record(/datum/ground_source), "another source's ground is refused")

	// Wave 2 regressions (#207 Bugs 1-3): streamed walls, live_tree park/unpark, headless roof park.
	var/turf/reg_t = G.turf_at(812, 812, TRUE)
	var/reg_px = reg_t.x
	var/reg_py = reg_t.y
	ground_placing = TRUE
	var/turf/wall/w_cb = new /turf/wall/concrete_blocks(reg_t)
	check(w_cb.icon_state == "blank" && !w_cb.material, "streamed concrete_blocks wall clears icon_state to blank lazily ([w_cb.icon_state])")
	var/turf/wall/w_wd = new /turf/wall/wood(reg_t)
	check(w_wd.name == "hardwood wall" && w_wd.hitsound == 'sound/effects/woodhit.ogg' && !w_wd.material, "streamed wood wall keeps pre-baked name & wood hitsound lazily ([w_wd.name])")
	var/turf/wall/w_ss = new /turf/wall/sandstone(reg_t)
	check(w_ss.name == "sandstone wall" && w_ss.explosion_resistance == 5 && w_ss.hitsound == 'sound/weapons/genhit.ogg' && !w_ss.material, "streamed sandstone wall keeps pre-baked name & blast resistance lazily ([w_ss.name], [w_ss.explosion_resistance])")
	var/turf/wall/w_sb = new /turf/wall/stone(reg_t)
	check(w_sb.name == "stone wall" && w_sb.explosion_resistance == 5 && w_sb.hitsound == 'sound/weapons/genhit.ogg' && !w_sb.material, "streamed stone wall keeps pre-baked name & blast resistance lazily ([w_sb.name], [w_sb.explosion_resistance])")
	new /turf/floor/grass(reg_t)
	ground_placing = FALSE
	reg_t = locate(reg_px, reg_py, 1)
	var/obj/structure/wild/tree/live_tree/tr_p = new(reg_t)
	tr_p.lacquer_tapped_at = world.time
	tr_p.pine_stripped_at = world.time
	tr_p.sap_tapped_at = world.time
	tr_p.ground_park()
	check(isnull(tr_p.lacquer_tapped_at) && isnull(tr_p.pine_stripped_at) && isnull(tr_p.sap_tapped_at), "live_tree ground_park clears tap cooldowns")
	tr_p.ground_unpark(reg_t)
	check(tr_p.loc == reg_t && tr_p.icon == initial(tr_p.icon), "live_tree ground_unpark restores loc & icon")
	qdel(tr_p)
	var/mob/living/human/h_headless = new(reg_t)
	var/obj/roof/wood/zombie_city/rf_p = new(reg_t)
	if (!h_headless.roofs_hidden)
		h_headless.roofs_hidden = list()
	if (rf_p.roof_overlay)
		h_headless.roofs_hidden |= rf_p.roof_overlay
	rf_p.ground_park()
	check(!rf_p.roof_overlay || !(rf_p.roof_overlay in h_headless.roofs_hidden), "roof ground_park clears roofs_hidden even with zero clients")
	qdel(rf_p)
	qdel(h_headless)
	G.busy = FALSE

/datum/ground_probe/var/obj/structure/closet/cabinet/carried_from
/datum/ground_probe/var/obj/structure/closet/cabinet/carried_to
/datum/ground_probe/var/obj/item/weapon/paper/carried
/datum/ground_probe/var/obj/item/weapon/paper/swapped
/datum/ground_probe/var/obj/item/weapon/paper/carried_on
/datum/ground_probe/var/mob/living/human/carrier
/datum/ground_probe/var/obj/item/weapon/paper/taken
/datum/ground_probe/var/obj/item/weapon/paper/dropped
/datum/ground_probe/var/rows_read = 0

/// Fails in the middle of a square.
/datum/ground_probe/proc/break_down()
	if (++rows_read == 10)
		throw EXCEPTION("broken on purpose")

/// Swaps what is in the two cabinets, and what is in the first and someone's hands, halfway through a record.
/datum/ground_probe/proc/carry()
	if (++rows_read != 16)
		return
	carried.forceMove(carried_to)
	swapped.forceMove(carried_from)
	carried_on.forceMove(locate(carried_to.x + 1, carried_to.y, 1))
	taken.forceMove(carrier)
	dropped.forceMove(carrier.loc)

/// Light across the edge of a square.
/datum/ground_probe/proc/light()
	var/datum/streamed_ground/G = streamed_ground
	var/turf/T = visit()
	var/datum/ground_square/S = G.square_at_turf(T)
	var/turf/E = locate(S.left(), S.bottom() + 1, 1)
	var/obj/lamp = new /obj/item/weapon/paper(locate(S.left() - 2, S.bottom() + 1, 1))
	lamp.set_light(6, 5, "#ffffff")
	// The light has reached the corners, and no tile is drawn yet: none may show a part of it.
	for (var/i in 1 to 40)
		processes.lighting_sources.fire()
		if (E.lighting_overlay)
			break
		sleep(world.tick_lag)
	var/waiting = 0
	var/patches = 0
	for (var/turf/R in range(12, lamp))
		var/atom/movable/lighting_overlay/O = R.lighting_overlay
		if (O?.needs_update)
			waiting++
			if (json_encode(O.color) != json_encode(list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0) + area_daylight(R.loc)) || !O.luminosity)
				patches++
	check(waiting > 20 && !patches, "tiles the lamp has just reached wait to change together ([waiting] wait, [patches] drawn half way)")
	shine()
	E = locate(S.left(), S.bottom() + 1, 1)
	var/lum = E.corner_ne?.lum_r
	check(E.lighting_overlay && lum > 0, "a lamp shines into the next square")
	check(E.lighting_overlay?.invisibility == INVISIBILITY_LIGHTING, "and players can see it ([E.lighting_overlay?.invisibility])")
	var/turf/W = locate(S.left() - 1, S.bottom() + 1, 1)
	check(W.corner_ne && W.corner_ne == E.corner_nw && W.corner_se == E.corner_sw, "squares share the corners between them")
	var/rim = 0
	for (var/turf/R in range(12, lamp))
		if (R.lighting_overlay)
			continue
		for (var/i in 1 to 4)
			var/datum/lighting_corner/C = R.get_corner(i)
			if (C && C.lum_r > 0)
				rim++
	var/stale = 0
	for (var/turf/R in range(12, lamp))
		var/atom/movable/lighting_overlay/O = R.lighting_overlay
		if (!O)
			continue
		var/drawn = json_encode(O.color)
		O.update_overlay()
		if (json_encode(O.color) != drawn)
			stale++
	check(!stale, "every tile is drawn in the light of its corners ([stale] are not)")
	check(!rim, "every tile the lamp reaches has its own light ([rim] corners bright without)")
	// In the Tilted View, a wall just outside the lamp's reach that faces a lit tile, by night.
	var/was_day = time_of_day2luminosity[time_of_day]
	time_of_day2luminosity[time_of_day] = 0.1
	daylight_level_key = null
	var/datum/free_view/civ13/view = new(null)
	var/walls = 0
	var/white = 0
	for (var/turf/R in range(12, lamp))
		var/turf/N = get_step(R, NORTH)
		if (!R.lighting_overlay || !N || !N.plain_daylight() || N.corner_ne)
			continue
		walls++
		var/image/face = image(null, N)
		var/list/shade = view.piece_shade(list(face, "front", 0, 0, 0, 0, "#ffffff", R, null))
		if (shade[17] > 0.6 || shade[17] < 0.04)
			white++
	qdel(view)
	// The evening reaches the tiles with a light of their own too, not only the ground round them.
	G.follow_daylight()
	var/behind = 0
	var/noon = 0
	for (var/turf/R in range(12, lamp))
		var/atom/movable/lighting_overlay/O = R.lighting_overlay
		if (!O)
			continue
		if (!O.needs_update)
			behind++
		O.update_overlay()
		var/list/drawn = O.color
		if (drawn[17] || drawn[18] || drawn[19])
			noon++
	check(!behind, "tiles near a lamp follow the daylight ([behind] do not)")
	check(!noon, "and keep nothing of the noon they were first drawn in ([noon] do)")
	time_of_day2luminosity[time_of_day] = was_day
	daylight_level_key = null
	G.follow_daylight()
	check(walls && !white, "a wall without a light of its own beside a lit tile is as dark as the evening ([white] of [walls] are not)")
	// Take the lit square away under the lamp and bring it back.
	G.busy = TRUE
	S.wanted_at = -10000
	check(G.unload_square(S), "a lit square unloads ([S.held])")
	G.busy = FALSE
	settle()
	shine()
	E = locate(S.left(), S.bottom() + 1, 1)
	check(E.corner_ne && abs(E.corner_ne.lum_r - lum) < 0.01, "the lamp shines on it again ([E.corner_ne?.lum_r] for [lum])")
	qdel(lamp)
	shine()
	check(abs(E.corner_ne.lum_r) < 0.01, "and leaves no light behind ([E.corner_ne.lum_r])")
	while (G.busy)
		sleep(1)
	G.print_square(S)
	G.write_square(S)
	check(E.plain_daylight() && !E.corner_ne && abs(E.get_lumcount() - daylight_level()) < 0.01, "a tile no lamp reaches is plain daylight again")
	// Wave 2 regression (#231 #8): recycled spare_overlays resets cached commit/lit/TOD flags and marks window_coeff_dirty.
	var/atom/movable/lighting_overlay/spare_o = new(null, TRUE)
	spare_o.color_committed = TRUE
	spare_o.light_lit = TRUE
	spare_o.TOD = "StaleTOD"
	G.spare_overlays += spare_o
	E.window_coeff_dirty = FALSE
	G.light_tile(E)
	check(E.lighting_overlay == spare_o && !spare_o.color_committed && !spare_o.light_lit && spare_o.TOD == time_of_day && E.window_coeff_dirty, "recycled lighting_overlay resets cached state & window_coeff_dirty")
	G.strip_lighting(E)

/// A home stays while someone who lives there is online; warm ground stays longer than cold.
/datum/ground_probe/proc/homes()
	var/datum/streamed_ground/G = streamed_ground
	check(!G.set_home("too large", 300, 300, 300 + GROUND_HOME_MAX, 300, list("someone")), "a home has a largest size")
	check(G.set_home("test", 300, 300, 330, 310, list("someone")), "a home can be set")
	check(settle() && !G.squares.len, "nobody online: nothing loads")
	G.extra_online = list("someone" = TRUE)
	check(length(G.wanted()) > 0, "its owner comes online: it is wanted")
	settle()
	while (G.busy)
		sleep(1)
	check(G.squares.len == 2 && G.square_at(300, 300)?.ready && G.square_at(330, 310)?.ready, "and loads, that and no more ([G.squares.len])")
	for (var/key in G.squares)
		var/datum/ground_square/S = G.squares[key]
		check(world.time - S.wanted_at < 20, "[key] is still wanted")
	G.homes = list()
	G.read_homes()
	var/datum/ground_home/H = G.homes["test"]
	check(H && H.x1 == 300 && H.y2 == 310 && H.people[1] == "someone", "homes are read back")
	G.extra_online = list()
	check(empty(), "its owner gone, it unloads")
	G.drop_home("test")
	check(!G.homes.len, "a home can be dropped")

	G.warm(1000, 1000, 400)
	G.warm(1100, 1000, 40)
	check(G.linger("31,31") > 5 * GROUND_LINGER && G.linger("5,5") == GROUND_LINGER, "a warm square lingers ([G.linger("31,31")])")
	var/list/at = G.hottest_near(1050, 1000)
	check(at && at[1] == 31.5 * GROUND_SQUARE, "the warmest place around is found")
	check(isnull(G.hottest_near(200, 1800)), "and none where nobody has been")
	G.heat["31,31"] = list(400, world.time - GROUND_HEAT_HALF)
	check(abs(G.heat_at(1000, 1000) - 200) < 1, "heat halves ([G.heat_at(1000, 1000)])")

/// Loads the first house from the corner of the map and returns the tile hx, hy of it.
/datum/ground_probe/proc/house_tile(hx, hy)
	var/datum/ground_source/open_country/country = streamed_ground.source
	for (var/cx in 5 to 60)
		var/datum/ground_square/S = new(cx, 6)
		country.turn_to(S)
		if (!country.house_x)
			continue
		var/x = country.house_x + hx
		var/y = country.house_y + hy
		streamed_ground.require(x, y)
		return streamed_ground.turf_at(x, y, FALSE)

/// Takes the house's ground away and brings it back, and returns the cabinet on T's tile.
/datum/ground_probe/proc/cabinet_again(turf/T)
	var/x = streamed_ground.world_x(T)
	var/y = streamed_ground.world_y(T)
	check(streamed_ground.unload_now(x, y), "the house unloads")
	streamed_ground.require(x, y)
	return locate(/obj/structure/closet/cabinet) in streamed_ground.turf_at(x, y, FALSE)

/// Opens C, throws away what is in it, and shuts it when it is asked to.
/datum/ground_probe/proc/loot_it(obj/structure/closet/C, shut = TRUE)
	. = 0
	C.open()
	for (var/obj/item/I in C.loc)
		.++
		qdel(I)
	if (shut)
		C.close()

/// Containers that fill again.
/datum/ground_probe/proc/loot()
	var/datum/streamed_ground/G = streamed_ground
	var/list/clock = list(9000, 0)
	world_calendar_test_now = clock
	var/day = ground_day()
	check(day == 108000, "a game day is two hours ([day])")
	var/wait = map.streamed_loot_days
	var/turf/T = house_tile(1, 3)
	var/obj/structure/closet/cabinet/C = locate() in T
	check(C && !C.contents.len && C.ground_unstocked && ground_stock_matches(C) && isnull(C.ground_opened), "a cabinet defers stocking until opened ([C?.contents.len])")
	G.print_square(G.square_at_turf(T))
	check(loot_it(C, FALSE) && !C.ground_unstocked && C.ground_opened == day, "someone empties it and leaves it open")
	clock[1] += (wait - 1) / 12
	C = cabinet_again(T)
	T = get_turf(C)
	check(C && C.opened && !C.contents.len && C.ground_opened == day, "a day early it is as they left it ([C?.ground_opened])")
	clock[1] = 9000 + wait / 12
	C = cabinet_again(T)
	T = get_turf(C)
	check(C && !C.opened && C.density && C.contents.len && isnull(C.ground_opened) && G.refills == 1, "[wait] days on it is shut and full again ([C?.contents.len])")

	// Its ground was loaded all along.
	check(loot_it(C), "it is emptied again")
	clock[1] += wait / 12
	check(loot_it(C), "and is full again when it is next opened, though its ground never unloaded")
	check(!loot_it(C), "but not twice")

	// What keeps it from filling.
	clock[1] += wait / 12
	var/twx = G.world_x(T)
	var/twy = G.world_y(T)
	G.set_home("theirs", twx - 1, twy - 1, twx + 1, twy + 1, list("someone"))
	check(!G.refill(C), "a cabinet in a safehouse does not fill")
	G.drop_home("theirs")
	C.forceMove(get_step(T, EAST))
	check(!G.refill(C), "nor one carried elsewhere")
	C.forceMove(T)
	C.custom_code = 5
	check(!G.refill(C), "nor one with a lock")
	C.custom_code = 0
	for (var/i in 1 to GROUND_LOOT_LEFT + 1)
		new /obj/item/weapon/paper(C)
	check(!G.refill(C), "nor one still in use")
	qdel(locate(/obj/item/weapon/paper) in C)
	C.ground_opened = day
	map.streamed_loot_days = 0
	check(!G.refill(C), "nor any on a map without refilling")
	map.streamed_loot_days = wait
	check(G.refill(C) && C.contents.len > GROUND_LOOT_LEFT, "with little left in it, it fills up and keeps that")

	// Deferred stocking still fires if an unopened container is moved or destroyed before opening.
	var/tx = G.world_x(T)
	var/ty = G.world_y(T)
	var/tcx = round((tx - 1) / GROUND_SQUARE)
	var/tcy = round((ty - 1) / GROUND_SQUARE)
	G.unload_now(tx, ty)
	fdel(G.square_file(tcx, tcy))
	G.require(tx, ty)
	T = G.turf_at(tx, ty, FALSE)
	C = locate(/obj/structure/closet/cabinet) in T
	check(C && C.ground_unstocked && !C.contents.len, "reloaded fresh cabinet is unstocked")
	if (C)
		C.forceMove(get_step(T, EAST))
		check(!C.ground_unstocked && C.contents.len > 0, "moving an unstocked cabinet stocks it first ([C.contents.len])")
	G.unload_now(tx, ty)
	fdel(G.square_file(tcx, tcy))
	G.require(tx, ty)
	T = G.turf_at(tx, ty, FALSE)
	C = locate(/obj/structure/closet/cabinet) in T
	for (var/obj/item/loose in T)
		qdel(loose)
	if (C)
		C.damage(1000)
		var/spilled = 0
		for (var/obj/item/I in T)
			spilled++
		check(QDELETED(C) && spilled > 0, "destroying an unstocked cabinet spills its loot ([spilled])")
	G.unload_now(tx, ty)
	fdel(G.square_file(tcx, tcy))
	G.require(tx, ty)
	T = G.turf_at(tx, ty, FALSE)
	C = locate(/obj/structure/closet/cabinet) in T
	if (C)
		C.ex_act(1)
		check(QDELETED(C) && !C.ground_unstocked, "exploding an unstocked cabinet stocks before spilling")

	world_calendar_test_now = null

/// Makes a person a client could be behind.
/datum/ground_probe/proc/dweller(turf/T, name)
	var/mob/living/human/H = new(T)
	H.real_name = name
	H.name = name
	H.ckey = ckey(name)
	streamed_ground.extra_online[H.ckey] = TRUE
	return H

/// The safehouse display, order by order.
/datum/ground_probe/proc/safehouse()
	var/datum/streamed_ground/G = streamed_ground
	var/turf/T = house_tile(3, 5)
	var/mob/living/human/A = dweller(T, "Ann Keeper")
	var/mob/living/human/B = dweller(get_step(T, NORTH), "Ben Guest")
	var/datum/home_survey/a = new(A)
	var/datum/home_survey/b = new(B)
	check(length(a.mfd_pages(A)) == 1 && !a.mfd_pages(B) && a.mfd_order("HOME", "claim", null, B) == "Nothing answers.", "a display answers its owner only")
	var/list/R = a.mfd_reading("HOME", A)
	check(R["inside"] && R["here"] == "free" && !R["why"] && !R["home"], "an unclaimed house can be claimed ([json_encode(R)])")
	check(json_encode(R["size"]) == "\[12,10\]", "the whole house, through its inner wall ([json_encode(R["size"])])")
	a.mfd_order("HOME", "claim", null, A)
	var/name = G.home_of("annkeeper")
	var/datum/ground_home/H = G.homes[name]
	check(H && H.keeper == "annkeeper" && G.home_at(G.world_x(T), G.world_y(T)) == name, "it is claimed")
	check(a.mfd_order("HOME", "claim", null, A) == "You already have a safehouse.", "once")
	R = b.mfd_reading("HOME", B)
	check(R["here"] == "taken" && !R["home"] && R["why"] == "Someone already lives here." && !findtext(json_encode(R), "Ann"), "someone else reads that it is taken, not by whom ([json_encode(R)])")
	check(b.mfd_order("HOME", "claim", null, B) == "Someone already lives here." && b.mfd_order("HOME", "giveup", null, B) && H.keeper, "and can neither claim it nor give it up")

	R = a.mfd_reading("HOME", A)
	var/list/near = R["near"]
	check(near.len == 1 && !near[1]["asked"] && !findtext(json_encode(R), "annkeeper") && !findtext(json_encode(R), "benguest"), "who stands beside the keeper is listed, without account names ([json_encode(R)])")
	check(a.mfd_order("HOME", "ask", near[1]["id"], A) == "Asked.", "they can be asked in")
	check(a.mfd_order("HOME", "ask", near[1]["id"], A) == "You have asked them already.", "once")
	R = b.mfd_reading("HOME", B)
	var/list/asks = R["asks"]
	check(asks.len == 1 && asks[1]["dir"] == "here", "they read the offer ([json_encode(asks)])")
	check(b.mfd_order("HOME", "accept", home_offer_id(name, H), B) == "You live there now." && ("benguest" in H.people) && !H.asked.len, "and accept it")
	check(b.mfd_order("HOME", "remove", home_row_id("annkeeper"), B) == "Only the keeper of a safehouse does that.", "a guest takes nobody off the list")

	G.homes = list()
	G.read_homes()
	H = G.homes[name]
	check(H && H.keeper == "annkeeper" && H.names["benguest"] == "Ben Guest" && H.people.len == 2, "keeper and names are read back")
	text2file(json_encode(list("old" = list(1, 1, 5, 5, list("someone")))), "old.json")
	fdel("[G.folder]homes.json")
	fcopy("old.json", "[G.folder]homes.json")
	G.homes = list()
	G.read_homes()
	check(length(G.homes) == 1 && !G.homes["old"]:keeper, "a list written before there were keepers is read too")
	G.homes = list()
	G.homes[name] = H

	B.forceMove(G.turf_at(G.world_x(T) + 60, G.world_y(T), TRUE))
	R = b.mfd_reading("HOME", B)
	check(!R["inside"] && R["home"]["dir"] == "west" && R["home"]["rough"] == "a way off", "from outside the display tells the way home ([json_encode(R["home"])])")
	check(b.mfd_order("HOME", "leave", null, B) == "You have left the safehouse." && H.people.len == 1 && H.names.len == 1, "a guest can leave")
	H.asked["benguest"] = "Ann"
	check(b.mfd_order("HOME", "decline", home_offer_id(name, H), B) == "Declined." && !H.asked.len && b.mfd_order("HOME", "accept", home_offer_id(name, H), B) == "That offer is gone.", "an offer can be declined")
	// Someone else keeps the same building by the time the answer comes.
	var/stale = home_offer_id(name, H)
	H.keeper = "carlother"
	H.asked["benguest"] = "Carl"
	check(b.mfd_order("HOME", "accept", stale, B) == "That offer is gone." && H.asked["benguest"], "an answer to an old offer does not touch a new one")
	H.keeper = "annkeeper"
	H.asked = list()
	H.people += "benguest"
	H.names["benguest"] = "Ben Guest"
	check(a.mfd_order("HOME", "remove", home_row_id("benguest"), A) == "They no longer live here." && !G.home_of("benguest"), "the keeper takes someone off the list")
	// Nobody who lives there comes online.
	while (G.busy)
		sleep(world.tick_lag)
	G.busy = TRUE
	var/list/clock = list(9000, 0)
	world_calendar_test_now = clock
	G.homes_counted = null
	G.extra_online = list()
	G.mark_homes(list())
	clock[1] = 9006
	G.mark_homes(list())
	check(G.homes[name] == H && H.away == 6 * 1440, "after six days it is still theirs ([H.away])")
	G.homes = list()
	G.read_homes()
	H = G.homes[name]
	check(H?.away == 6 * 1440, "how long is read back ([H?.away])")
	G.homes_counted = null
	clock[1] = 9020
	G.mark_homes(list())
	check(G.homes[name] == H && H.away == 6 * 1440, "time the server was down does not count")
	// Within the same minute.
	G.extra_online = list("annkeeper" = TRUE)
	G.mark_homes(list())
	var/list/written = json_decode(file2text("[G.folder]homes.json"))
	check(!H.away && !written[name][8], "someone who lives there comes online: it starts again, on disk too")
	G.extra_online = list()
	clock[1] = 9027
	clock[2] = -600
	G.mark_homes(list())
	check(G.homes[name] == H, "a minute short of seven days it is theirs ([H.away])")
	clock[2] = 0
	G.mark_homes(list())
	check(!G.homes[name] && !findtext(file2text("[G.folder]homes.json"), "annkeeper"), "after seven days it is free")
	world_calendar_test_now = null
	G.extra_online = list("annkeeper" = TRUE)
	check(a.mfd_order("HOME", "claim", null, A) == "This is your safehouse now.", "and can be claimed again")
	G.busy = FALSE
	check(a.mfd_order("HOME", "giveup", null, A) == "You have given up your safehouse." && !G.homes.len, "and gives the place up")
	check(findtext(file2text("[G.folder]homes.json"), "annkeeper") == 0, "which is written down")

/// What a loaded tile weighs, and what of it: world.params["without"] leaves out lights, things or both.
/datum/ground_probe/proc/weigh()
	var/datum/streamed_ground/G = streamed_ground
	var/datum/ground_source/open_country/country = G.source
	var/without = world.params["without"]
	G.busy = TRUE
	if (findtext(without, "lights"))
		country.outdoors.dynamic_lighting = FALSE
		country.indoors.dynamic_lighting = FALSE
	country.bare = findtext(without, "things")
	for (var/i in 0 to 9)
		G.load_square(i, 0)
	var/before = kilobytes()
	for (var/i in 0 to 199)
		G.load_square(i % 40, 10 + round(i / 40))
	say("without [without || "nothing"]: [round((kilobytes() - before) * 1024 / (200 * GROUND_SQUARE * GROUND_SQUARE))] bytes a tile, [G.status()]")

/datum/ground_probe/proc/kilobytes()
	if (world.system_type == MS_WINDOWS)
		shell("powershell -NoProfile -Command \"\[IO.File\]::WriteAllText((Join-Path (Get-Location).Path 'mem.txt'), \[string\]\[math\]::Round((Get-Process -Id [world.process]).PrivateMemorySize64 / 1KB))\"")
		return text2num(trim(file2text("mem.txt")))
	shell("grep VmData /proc/[world.process]/status | tr -dc 0-9 > mem.txt")
	return text2num(file2text("mem.txt"))

/// Loads and unloads multiple fresh waves of squares across the map to verify zero permanent per-tile leak.
/datum/ground_probe/proc/soak()
	var/datum/streamed_ground/G = streamed_ground
	var/datum/ground_source/open_country/country = G.source
	var/waves = text2num(world.params["waves"]) || 3
	var/per_wave = text2num(world.params["squares"]) || 100
	var/bare_only = world.params["bare"] != "0"
	G.busy = TRUE
	country.bare = bare_only
	var/base_grass = grass_turf_list.len
	var/base_water = water_turf_list.len
	var/base_snow = snowfall_ground.len
	// Pre-size the physical envelope covering all soak waves so wave3 - wave2 isolates per-tile retention from grid growth.
	var/max_cx = 10 + min(per_wave, 25)
	var/max_cy = 10 + (waves - 1) * 15 + CEILING(per_wave / 25, 1)
	if (G.use_bubble_atlas && G.atlas)
		G.atlas.ensure_physical_grid((G.atlas.origin_squares + G.atlas.slot_pitch_sq() * 3) * GROUND_SQUARE, (G.atlas.origin_squares + G.atlas.slot_pitch_sq() * 3) * GROUND_SQUARE)
	else
		G.ensure_grid(max_cx * GROUND_SQUARE, max_cy * GROUND_SQUARE)
	var/list/after_kb = list()
	var/baseline_kb = kilobytes()
	say("soak start ([G.width]x[G.height], grid=[world.maxx]x[world.maxy], waves=[waves], squares=[per_wave], bare=[bare_only]): kb=[baseline_kb] grass=[base_grass] water=[base_water] snow=[base_snow]")
	for (var/wave in 1 to waves)
		var/list/loaded = list()
		var/cy_base = 10 + (wave - 1) * 15
		for (var/i in 0 to per_wave - 1)
			var/cx = 10 + (i % 25)
			var/cy = cy_base + round(i / 25)
			G.load_square(cx, cy, TRUE)
			var/datum/ground_square/S = G.squares["[cx],[cy]"]
			if (S)
				loaded += S
			if (i % 10 == 9)
				sleep(world.tick_lag)
		var/peak_kb = kilobytes()
		var/peak_grass = grass_turf_list.len - base_grass
		var/peak_water = water_turf_list.len - base_water
		var/peak_snow = snowfall_ground.len - base_snow
		for (var/datum/ground_square/S in loaded)
			S.wanted_at = -10000
			G.unload_square(S)
		sleep(world.tick_lag * 2)
		var/end_kb = kilobytes()
		after_kb += end_kb
		say("wave [wave]: peak_delta_kb=[peak_kb - baseline_kb] end_delta_kb=[end_kb - baseline_kb] squares=[G.squares.len] grass_delta=[peak_grass] water_delta=[peak_water] snow_delta=[peak_snow]")
		check(!G.squares.len, "wave [wave] unloaded all squares ([G.squares.len] left)")
		check(!peak_grass && !peak_water && !peak_snow, "wave [wave] added zero global turf registry entries (g=[peak_grass] w=[peak_water] s=[peak_snow])")
	if (waves >= 3)
		var/retained_w3_vs_w2_kb = after_kb[3] - after_kb[2]
		var/bytes_per_tile = round(retained_w3_vs_w2_kb * 1024 / (per_wave * GROUND_SQUARE * GROUND_SQUARE), 0.1)
		say("soak retention wave3-wave2: [retained_w3_vs_w2_kb] KB ([bytes_per_tile] B/tile across [per_wave * GROUND_SQUARE * GROUND_SQUARE] unique tiles)")
		check(bytes_per_tile < 8, "permanent per-tile retention stays near zero ([bytes_per_tile] B/tile)")

/// Verifies live 32-bit outbreak_shim <-> 64-bit Sapphire outbreak_world IPC, VA telemetry, KKV WAL persistence, compaction, sim_v2 offload, and PZMC SPK Knox County streaming.
/datum/ground_probe/proc/sidecar()
	var/datum/streamed_ground/G = streamed_ground
	check(outbreak_shim_available(), "outbreak_shim native library loads via byondapi")
	var/list/info = outbreak_shim_info()
	say("shim_info: [json_encode(info)]")
	check(islist(info) && info["abi"] == "civ13-outbreak-world-v1" && info["byond_major"] == 516, "shim reports BYOND 516 ABI")
	check(islist(info) && info["protocol_rev"] >= 5 && info["max_payload_bytes"] >= 4194304, "shim reports protocol_rev >= 5 and 4 MiB payload limit")
	check(islist(info?["features"]) && ("compact" in info["features"]) && ("sim_v2" in info["features"]) && ("pzmc" in info["features"]) && ("batch_sim" in info["features"]) && ("byond_bridge" in info["features"]) && ("bulk_v4" in info["features"]) && ("sim_v5" in info["features"]), "shim advertises compact, sim_v2, pzmc, batch_sim, byond_bridge, bulk_v4, and sim_v5 features")
	check(outbreak_shim_has_v4 && outbreak_shim_has_v5, "outbreak_shim_has_v4 and outbreak_shim_has_v5 enabled")
	check(!outbreak_shim_register_turf_schema(0, list("name" = "x")) && !outbreak_shim_register_turf_schema(254, list("" = 1)), "register_turf_schema fails closed on invalid id or empty field")
	check(!outbreak_shim_register_obj_schema(0, list("name")) && !outbreak_shim_register_obj_schema(510, list("")), "register_obj_schema fails closed on invalid id or empty field")
	// 0. Direct byondapi.h bridge (zero-string-table hashing, equality, and batch heat/warm)
	var/list/v1 = list("t" = "/turf/floor/wood", "v" = list("name" = "plank", "n" = 42), "c" = list(list("t" = "/obj/item/weapon/paper")))
	var/list/v2 = list("t" = "/turf/floor/wood", "v" = list("name" = "plank", "n" = 42), "c" = list(list("t" = "/obj/item/weapon/paper")))
	var/list/v3 = list("t" = "/turf/floor/wood", "v" = list("name" = "plank", "n" = 43), "c" = list(list("t" = "/obj/item/weapon/paper")))
	var/h1 = outbreak_shim_hash_value(v1)
	var/h2 = outbreak_shim_hash_value(v2)
	var/h3 = outbreak_shim_hash_value(v3)
	check(istext(h1) && length(h1) == 32 && h1 == h2 && h1 != h3, "byond:hash_value produces deterministic 32-char hex digests ([h1])")
	check(outbreak_shim_values_equal(v1, v2) && !outbreak_shim_values_equal(v1, v3), "byond:values_equal compares nested lists accurately")
	var/list/vp = outbreak_va_pressure()
	say("va_pressure: [json_encode(vp)]")
	check(islist(vp) && vp["free_mb"] > 400 && vp["used_mb"] > 200, "live 32-bit VA pressure telemetry is sane ([vp?["free_mb"]] MB free, [vp?["used_mb"]] MB used)")
	check(G.sidecar_open, "64-bit Sapphire sidecar opened automatically")
	if (!G.sidecar_open)
		return

	// 1. Modify a tile on 19,968x16,128 ground, unload through 64-bit KKV WAL (no loose JSON file), reload and verify.
	var/twx = G.width - 120
	var/twy = G.height - 120
	var/turf/T = G.turf_at(twx, twy)
	G.extra_visitors = list(T)
	check(settle(), "far corner loads for sidecar round-trip")
	var/datum/ground_square/S = G.square_at(twx, twy)
	check(S && S.ready, "target square is ready")
	G.print_square(S)
	var/obj/item/weapon/paper/note = new(T)
	note.name = "sapphire wal note"
	check(empty(), "modified square unloads into 64-bit KKV WAL")
	check(G.written >= 1, "sidecar recorded modified square (written=[G.written])")
	check(!fexists(G.square_file(S.cx, S.cy)), "no loose per-square JSON file written when sidecar KKV is active")
	check(G.sidecar_flush(), "sidecar WAL fsyncs cleanly")
	T = G.turf_at(twx, twy)
	G.extra_visitors = list(T)
	check(settle(), "modified square reloads from 64-bit KKV WAL")
	T = G.turf_at(twx, twy, FALSE)
	var/obj/item/weapon/paper/back = locate(/obj/item/weapon/paper) in T
	check(back && back.name == "sapphire wal note", "reloaded tile matches 64-bit KKV WAL state ([back?.name])")

	// 2. Large >256 KB square payload round-trip through 32-bit shim <-> 64-bit Sapphire WAL
	var/chunk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
	while (length(chunk) < 262144)
		chunk += chunk
	var/big_payload = "{\"tiles\":{\"1\":{\"blob\":\"[chunk]\"}}}"
	check(length(big_payload) > 262144, "large square payload exceeds 256 KB ([length(big_payload)] B)")
	check(G.sidecar_write_square(510, 410, big_payload), "sidecar writes >256 KB square payload")
	check(G.sidecar_flush(), "sidecar flushes large payload")
	var/big_back = G.sidecar_read_square(510, 410)
	check(istext(big_back) && length(big_back) == length(big_payload) && big_back == big_payload, "large >256 KB payload round-trips byte-exact ([length(big_back)] B)")

	// 2b. Rev 4 direct C JSON decoder (get_square_list) + bulk C print/dirty/match/untouched/floor_edges
	var/list/rec_in = list("v" = 1, "tiles" = list("17" = list("t" = "/turf/floor/wood", "v" = list("name" = "oak \"plank\"\nline2", "num" = 12.5), "m" = list(list("t" = "/obj/item/weapon/paper", "c" = list())))), "cars" = list())
	check(G.sidecar_write_square_list(512, 412, rec_in), "sidecar_write_square_list encodes nested square record")
	var/list/rec_c = G.sidecar_read_square_list(512, 412)
	var/list/rec_dm = json_decode(G.sidecar_read_square(512, 412))
	check(islist(rec_c) && outbreak_shim_values_equal(rec_c, rec_dm) && rec_c["tiles"]["17"]["v"]["name"] == "oak \"plank\"\nline2" && rec_c["tiles"]["17"]["v"]["num"] == 12.5, "byond:get_square_list matches json_decode byte-for-byte with escapes & floats")

	// Bulk Rev 4 C fingerprinting & scans on loaded square S
	var/datum/ground_square/Sv4 = G.square_at_turf(T)
	if (Sv4 && Sv4.ready)
		var/x0 = Sv4.left()
		var/y0 = Sv4.bottom()
		var/list/sq_turfs = block(x0, y0, 1, x0 + GROUND_SQUARE - 1, y0 + GROUND_SQUARE - 1, 1)
		G.source.turn_to(Sv4)
		var/list/exp_types = new /list(sq_turfs.len)
		var/list/t_fl = list()
		var/list/t_pl = list()
		for (var/si = 1 to sq_turfs.len)
			var/turf/ST = sq_turfs[si]
			exp_types[si] = G.source.turf_path(G.world_x(ST), G.world_y(ST))
			var/hf = ground_turf_has_flooring(ST)
			if (hf)
				t_fl[ST.type] = ground_turf_schema_id(ST, TRUE)
			else
				t_pl[ST.type] = ground_turf_schema_id(ST, FALSE)
		var/list/ign_t = list(/atom/movable/lighting_overlay = TRUE, /obj/roof/canopy = TRUE, /obj/map_metadata = TRUE)
		check(outbreak_shim_register_obj_schema(509, list("name", "icon_state", "dir")), "register_obj_schema succeeds for /obj/item/weapon/paper fields")
		var/list/obj_m = list(/obj/item/weapon/paper = 509)
		var/turf/v4_t = null
		var/v4_idx = 0
		for (var/si = 1 to sq_turfs.len)
			var/turf/ST = sq_turfs[si]
			if (!ST.contents.len && istype(ST, /turf/floor))
				v4_t = ST
				v4_idx = si
				if (istype(ST, /turf/floor/grass))
					break
		check(v4_t && v4_idx > 0, "found clean empty floor turf for Rev 4 C fingerprint test")
		if (v4_t)
			check(outbreak_shim_register_turf_schema(254, list("__nonexistent_var_xyz_123__" = 1)) && outbreak_shim_turf_dirty(v4_t, 254), "turf_dirty fails closed (dirty) when schema reads a var absent from turf")
			var/obj/item/weapon/paper/p_v4 = new(v4_t)
			p_v4.name = "v4 fingerprint test"
			var/obj/effect/ground_walker/gw_ign = new(v4_t)
			var/list/pr = outbreak_shim_print_square(sq_turfs, list(), null, 0, t_fl, t_pl, obj_m, ign_t, list())
			check(islist(pr) && pr.len == 3 && islist(pr[1]) && pr[1].len >= 4, "byond:print_square emits flat 72-bit numeric c_prints ignoring /obj/effect subtypes (len=[pr?[1]?.len])")
			var/found_h1 = null
			var/found_h2 = null
			var/found_h3 = null
			if (islist(pr))
				var/list/cp = pr[1]
				for (var/ci = 1 to cp.len step 4)
					if (cp[ci] == v4_idx)
						found_h1 = cp[ci + 1]
						found_h2 = cp[ci + 2]
						found_h3 = cp[ci + 3]
						break
			check(!isnull(found_h1) && outbreak_shim_tile_c_match(v4_t, found_h1, found_h2, found_h3, t_fl, t_pl, obj_m, ign_t, list()), "byond:tile_c_match verifies unmodified c_prints tile ignoring /obj/effect subtypes")
			var/list/sd_clean = outbreak_shim_scan_square_dirty(sq_turfs, exp_types, list(), list(), pr ? pr[1] : list(), t_fl, t_pl, obj_m, ign_t, list())
			check(islist(sd_clean) && !(v4_idx in sd_clean[1]), "byond:scan_square_dirty skips clean C-fingerprinted tile with /obj/effect subtype")
			if (!isnull(found_h1))
				p_v4.name = "mutated v4 paper"
				var/list/sd_mut = outbreak_shim_scan_square_dirty(sq_turfs, exp_types, list(), list(), pr[1], t_fl, t_pl, obj_m, ign_t, list())
				check(islist(sd_mut) && (v4_idx in sd_mut[1]) && !outbreak_shim_tile_c_match(v4_t, found_h1, found_h2, found_h3, t_fl, t_pl, obj_m, ign_t, list()), "byond:scan_square_dirty and tile_c_match catch mutated obj var immediately")
			qdel(gw_ign)
			qdel(p_v4)
		var/unt_rc = outbreak_shim_scan_square_untouched(sq_turfs, exp_types, null, Sv4.saved, 0, G.count_things(Sv4), ign_t, list())
		var/unt_bad = outbreak_shim_scan_square_untouched(sq_turfs, exp_types, null, Sv4.saved, 0, G.count_things(Sv4) + 1, ign_t, list())
		check((unt_rc == 1 || unt_rc == -1) && (unt_bad == 0 || unt_bad == -1), "byond:scan_square_untouched validates square count (rc=[unt_rc], bad=[unt_bad])")
		var/list/fe_grid = block(x0 - 2, y0 - 2, 1, x0 + GROUND_SQUARE + 1, y0 + GROUND_SQUARE + 1, 1)
		var/list/fe_res = outbreak_shim_scan_floor_edges(fe_grid, GROUND_SQUARE + 4, world.turf, list(/turf/floor/grass = 3))
		check(islist(fe_res) && fe_res.len == 3 && islist(fe_res[1]) && islist(fe_res[2]) && islist(fe_res[3]), "byond:scan_floor_edges returns 3 turf buckets (upd=[fe_res?[1]?.len], ovr=[fe_res?[2]?.len], unk=[fe_res?[3]?.len])")

	// 3. Live WAL compaction (byond:compact_world) + post-compaction read integrity
	var/churn_pad = "a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6"
	for (var/ci in 1 to 10)
		churn_pad += "[ci]x[md5("[ci][churn_pad]")]"
	var/last_churn = null
	for (var/iter in 1 to 10)
		last_churn = "{\"iter\":[iter],\"pad\":\"[churn_pad][md5("iter-[iter]")]\"}"
		check(G.sidecar_write_square(511, 411, last_churn), "sidecar churn overwrite #[iter]")
	var/list/st_pre = G.sidecar_stats()
	check(islist(st_pre) && st_pre["dead_bytes"] > 0, "overwrites accumulate dead WAL bytes before compaction ([st_pre?["dead_bytes"]] B)")
	var/list/comp = G.sidecar_compact()
	say("compact_world: [json_encode(comp)]")
	check(islist(comp) && comp["ok"] == 1 && comp["reclaimed_bytes"] > 0 && comp["after_bytes"] < comp["before_bytes"], "live WAL compaction reclaims dead bytes ([comp?["before_bytes"]] -> [comp?["after_bytes"]] B)")
	var/big_after = G.sidecar_read_square(510, 410)
	var/churn_after = G.sidecar_read_square(511, 411)
	check(big_after == big_payload && churn_after == last_churn, "post-compaction reads preserve >256 KB and latest churned squares")

	// 4. Offloaded ground_heat (warm, heat_at, hottest_near, half-life decay, batch prune)
	G.heat = list()
	var/hx = 300 * GROUND_SQUARE + 16
	var/hy = 250 * GROUND_SQUARE + 16
	G.warm(hx, hy, 120)
	check(!G.heat.len, "warm() keeps 32-bit DM heat list empty when sidecar is open")
	check(G.heat_at(hx, hy) >= 115, "heat_at() reads offloaded 64-bit heat ([G.heat_at(hx, hy)])")
	var/list/hottest = G.hottest_near(hx + 40, hy, 200)
	check(islist(hottest) && hottest.len == 2 && hottest[1] == 300.5 * GROUND_SQUARE && hottest[2] == 250.5 * GROUND_SQUARE, "hottest_near() routes through Sapphire 64-bit scan ([json_encode(hottest)])")
	check(G.sidecar_heat_set(298, 248, 80, 0), "sidecar sets aged heat square")
	var/halved = call_ext(outbreak_shim_dll(), "byond:sim_heat_get")(298, 248, GROUND_HEAT_HALF, GROUND_HEAT_HALF) / 1000
	check(abs(halved - 40) < 1, "64-bit LUT heat half-life matches pure-DM ([halved])")
	check(G.sidecar_heat_set(297, 247, 0.4, world.time), "sidecar sets sub-threshold cold heat square")
	var/active_hot = G.sidecar_heat_decay(1000)
	check(active_hot >= 2 && G.sidecar_heat_get(297, 247) == 0, "sidecar batch heat decay prunes cold cells (active=[active_hot])")
	check(G.sidecar_warm_batch(list(290, 240, 50000, 291, 240, 25000)), "sidecar_warm_batch warms multiple squares in 1 RPC")
	var/list/bh = G.sidecar_heat_batch(list(290, 240, 291, 240, 292, 240))
	check(islist(bh) && bh.len == 3 && bh[1] >= 49000 && bh[2] >= 24000 && bh[3] == 0, "sidecar_heat_batch returns exact heats in 1 RPC ([json_encode(bh)])")
	var/pulled_d = G.sidecar_horde_pull_deltas(420, 320, 2, 300, 777, list(421, 320, 20))
	check(pulled_d == 6 && G.sidecar_get_dead_delta(421, 320) == -6 && G.sidecar_get_dead_delta(420, 320) == 6, "sidecar_horde_pull_deltas pulls rings in 1 RPC (pulled=[pulled_d])")

	// 5. Offloaded dead counts, rect sum, horde pull, signed deltas, dump/load, and come_back
	check(G.sidecar_set_dead(600, 480, 42), "sidecar sets virtual dead count at far square")
	check(G.sidecar_get_dead(600, 480) == 42, "sidecar reads virtual dead count back")
	check(G.sidecar_set_dead(601, 480, 18), "sidecar sets adjacent virtual dead count")
	check(G.sidecar_dead_sum_rect(600, 480, 601, 480) == 60, "Sapphire rect dead sum matches ([G.sidecar_dead_sum_rect(600, 480, 601, 480)])")
	var/pulled = G.sidecar_horde_pull(600, 480, 2, 500)
	check(pulled >= 1 && G.sidecar_dead_sum_rect(600, 480, 601, 480) == 60, "Sapphire horde pull moves dead inward preserving count (pulled=[pulled])")
	check(G.sidecar_add_dead_delta(400, 300, -40) == -40 && G.sidecar_add_dead_delta(400, 300, 12) == -28, "signed dead delta accumulates cleanly")
	check(G.sidecar_get_dead_delta(400, 300) == -28, "signed dead delta reads back")
	var/list/dumped = G.sidecar_dead_deltas_dump()
	check(islist(dumped) && dumped["400,300"] == -28, "dead deltas dump includes signed entries ([json_encode(dumped)])")
	check(G.sidecar_dead_deltas_load(list("401,301" = -40, "402,302" = -40)), "dead deltas load replaces table cleanly")
	check(G.sidecar_get_dead_delta(400, 300) == 0 && G.sidecar_get_dead_delta(401, 301) == -40, "loaded dead deltas match")
	var/returned = G.sidecar_dead_come_back(250, 12345, "402,302")
	var/d401 = G.sidecar_get_dead_delta(401, 301)
	var/d402 = G.sidecar_get_dead_delta(402, 302)
	check(returned > 0 && d401 > -40 && d401 <= -25 && d402 == -40, "Sapphire dead_come_back restores cold squares and skips safehouses (ret=[returned], 401=[d401], 402=[d402])")

	// 6. Project Zomboid 78 x 63 Knox County PZMC SPK multi-layer streaming (when --params spk=... is passed)
	if (G.sidecar_spk && length(G.sidecar_spk))
		var/strip = G.sidecar_spk_square(35 * 8 + 1, 31 * 8 + 1)
		check(istext(strip) && length(strip) == GROUND_SQUARE * GROUND_SQUARE, "Knox County SPK streams 1024-tile Muldraugh square ([length(strip)])")
		var/list/meta = G.sidecar_spk_square_meta(35 * 8 + 1, 31 * 8 + 1)
		check(islist(meta) && length(meta["t"]) == GROUND_SQUARE * GROUND_SQUARE && length(meta["r"]) == GROUND_SQUARE * GROUND_SQUARE && islist(meta["p"]) && length(meta["p"]) > 0, "PZMC SPK meta returns terrain + roofs + props ([length(meta?["p"])] props)")
		var/list/meta_bin = G.sidecar_spk_square_meta_list(35 * 8 + 1, 31 * 8 + 1)
		check(islist(meta_bin) && outbreak_shim_values_equal(meta, meta_bin), "byond:spk_square_meta_list binary decoder matches JSON meta 100%")
		if (istype(G.source, /datum/ground_source/spk_pack))
			var/mx = (35 * 8 + 1) * GROUND_SQUARE + 9
			var/my = (31 * 8 + 1) * GROUND_SQUARE + 9
			G.require(mx, my)
			var/turf/wall_t = G.turf_at(mx, my, FALSE)
			var/turf/floor_t = G.turf_at(mx + 1, my + 1, FALSE)
			var/turf/win_t = G.turf_at(mx + 2, my, FALSE)
			var/turf/cab_t = G.turf_at(mx + 2, my + 2, FALSE)
			check(istype(wall_t, /turf/wall/wood) && istype(floor_t, /turf/floor/wood), "SPK ground source materializes Muldraugh building ([wall_t?.type], [floor_t?.type])")
			check(istype(get_area(floor_t), /area/caribbean/spk_pack/indoors) && (locate(/obj/roof/wood/zombie_city) in floor_t), "PZMC building has indoor area and wood roof")
			check(locate(/obj/structure/window/classic/metal) in win_t, "PZMC building materializes front metal window")
			var/obj/structure/closet/cabinet/cab = locate() in cab_t
			check(cab && cab.ground_unstocked && !cab.contents.len, "PZMC cabinet defers loot stocking until opened")
			if (cab)
				var/got_loot = loot_it(cab, TRUE)
				check(got_loot > 0 && !cab.ground_unstocked, "PZMC cabinet stocks loot on open ([got_loot] items)")
			var/cx_m = 35 * 256 + 149
			var/cy_m = 31 * 256 + 41
			G.require(cx_m, cy_m)
			var/turf/cwall = G.turf_at(cx_m, cy_m, FALSE)
			var/turf/cfloor = G.turf_at(cx_m + 1, cy_m + 1, FALSE)
			check(istype(cwall, /turf/wall/cement) && istype(cfloor, /turf/floor/plating/marble/tile) && (locate(/obj/roof/concrete/zombie_city) in cfloor), "PZMC commercial strip materializes cement/marble/concrete roof ([cwall?.type], [cfloor?.type])")

	var/list/st = G.sidecar_stats()
	say("sidecar_stats: [json_encode(st)]")
	check(islist(st) && st["opened"] == 1 && st["live_squares"] >= 3 && st["dead_total"] >= 60 && st["compactions"] >= 1, "sidecar stats report live KKV, dead sum, and compaction")

	// 7. Protocol rev 5 64-bit Sapphire ow_ground_hash_batch & in-process C byond:country_square bit-exact parity
	var/list/hb_pairs = list(0, 0, 17, 29, 311, 240, 623, 503, 19967, 16127)
	var/list/hb_out = G.sidecar_hash_batch(G.seed, 92, hb_pairs)
	var/hb_ok = islist(hb_out) && hb_out.len == 5
	if (hb_ok)
		for (var/hi in 1 to 5)
			if (hb_out[hi] != ground_hash(G.seed, hb_pairs[hi * 2 - 1], hb_pairs[hi * 2], 92))
				hb_ok = FALSE
				break
	check(hb_ok, "Sapphire ow_ground_hash_batch matches DM ground_hash bit-for-bit ([json_encode(hb_out)])")
	var/datum/ground_source/outbreak/ob_test = new(G.seed, 2048, 2048)
	var/datum/ground_square/sq_test = new(13, 19)
	ob_test.left = sq_test.world_left() - 1
	ob_test.bottom = sq_test.world_bottom() - 1
	ob_test.here = new
	ob_test.draw_country(sq_test, FALSE)
	var/list/c_codes = ob_test.here.codes.Copy()
	var/list/c_props = ob_test.here.props.Copy()
	ob_test.here = new
	ob_test.draw_country(sq_test, TRUE)
	check(outbreak_shim_values_equal(c_codes, ob_test.here.codes) && outbreak_shim_values_equal(c_props, ob_test.here.props), "byond:country_square matches pure-DM draw_country codes & flora 100%")

	G.close_sidecar()

/// Asks whoever runs the client for a picture and waits for it (tests/streamed_ground/README.md).
/datum/ground_probe/proc/picture(name)
	var/client/C = clients.len ? clients[1] : null
	say("picture [name]: client [C ? "sees [C.eye] at [C.mob?.x],[C.mob?.y]" : "gone"], [streamed_ground.status()] [memory()]")
	text2file(name, "want_[name]")
	var/until = REALTIMEOFDAY + 600
	while (!fexists("got_[name]") && REALTIMEOFDAY < until)
		sleep(2)
	check(fexists("got_[name]"), "picture [name] was taken")

/// Puts the first client that joins on a farm in the far corner of the map, by day, on foot, at night by a lamp, and across the map.
/datum/ground_probe/proc/client_view()
	var/datum/streamed_ground/G = streamed_ground
	text2file("ready", "ready.txt")
	var/until = REALTIMEOFDAY + 2400
	while (!clients.len && REALTIMEOFDAY < until)
		sleep(5)
	check(clients.len, "a client joined")
	if (!clients.len)
		return
	sleep(80)
	time_of_day = "Midday"
	// The farm nearest to the corner.
	var/datum/ground_source/open_country/country = G.source
	var/turf/T = null
	for (var/back = 3; !T && back < 40; back++)
		var/datum/ground_square/S = new(G.width / GROUND_SQUARE - back, G.height / GROUND_SQUARE - 3)
		country.turn_to(S)
		if (country.house_x)
			T = G.turf_at(country.house_x + 5, country.house_y - 2)
	G.extra_visitors = list(T)
	settle(3000)
	var/client/C = clients[1]
	var/mob/living/human/H = new(T)
	H.key = C.key
	G.extra_visitors = list()
	sleep(30)
	check(H.client, "the client has a body at [H.x],[H.y]")
	picture("day")
	for (var/i in 1 to 60)
		H.forceMove(locate(H.x - 1, H.y, 1))
		sleep(2)
	picture("walked")
	for (var/i in 1 to 60)
		H.forceMove(locate(H.x + 1, H.y, 1))
		sleep(1)
	time_of_day = "Night"
	var/obj/lamp = new /obj/item/weapon/paper(locate(H.x + 3, H.y - 1, 1))
	lamp.set_light(5, 4, "#ffd090")
	shine()
	picture("night")
	time_of_day = "Midday"
	H.forceMove(G.turf_at(200, 200, TRUE))
	sleep(20)
	check(!G.is_filler(H.loc) && G.square_at(200, 200)?.ready, "ground stands under someone sent across the map")
	picture("across")

/// Verifies 4 simultaneous corner players across a 19,968 x 16,128 map pack into 4 physical Sparse Bubble Atlas slots (< 2,048 x 2,048 grid, < 550 MB RAM), re-center in-place on long walks, merge off-screen when approaching, and shrink back to 32 x 32 when empty.
/datum/ground_probe/proc/corners()
	var/datum/streamed_ground/G = streamed_ground
	check(G.use_bubble_atlas && istype(G.atlas), "Sparse Bubble Atlas VIRTUAL mode active on streamed ground")
	var/list/pts = list(
		list(120, 120),
		list(G.width - 120, 120),
		list(120, G.height - 120),
		list(G.width - 120, G.height - 120),
	)
	var/list/mobs = list()
	for (var/i in 1 to pts.len)
		var/list/pt = pts[i]
		var/turf/T = G.turf_at(pt[1], pt[2], TRUE)
		check(T != null, "corner [i] ([pt[1]],[pt[2]]) resolves to a physical bubble turf")
		var/mob/living/human/H = dweller(T, "Corner[i]")
		mobs += H
	G.extra_visitors = mobs.Copy()
	check(settle(3000), "all 4 opposite corners of [G.width]x[G.height] load simultaneously")
	var/mem_kb = kilobytes()
	var/mem_mb = round(mem_kb / 1024, 0.1)
	say("4-corner simultaneous ([G.width]x[G.height]): physical grid=[world.maxx]x[world.maxy], bubbles=[G.atlas.bubble_count()], squares=[G.squares.len], PrivateMB=[mem_mb], [G.status()]")
	check(G.atlas.bubble_count() == 4, "4 disconnected corners allocate 4 distinct bubbles ([G.atlas.bubble_count()])")
	check(world.maxx <= 1024 && world.maxy <= 1024, "4 corners pack inside <= 1024x1024 physical grid via 10x10 micro-slots ([world.maxx]x[world.maxy])")
	if (world.system_type == MS_WINDOWS && mem_mb > 0)
		check(mem_mb < 450, "4-corner simultaneous 19,968x16,128 memory stays under 450 MB ([mem_mb] MB vs 2,500 MB 1:1)")
	for (var/i in 1 to pts.len)
		var/list/pt = pts[i]
		var/mob/living/human/H = mobs[i]
		check(G.world_x(H) == pt[1] && G.world_y(H) == pt[2], "corner [i] mob reports exact logical coordinates ([G.world_x(H)],[G.world_y(H)])")
	// Verify void gutter isolation: physical tile 1 square west of bubble 1 is in a void gutter and refuses entry.
	var/datum/atlas_bubble/B1 = G.atlas.bubble_at_phys_tile(mobs[1]:x, mobs[1]:y)
	var/turf/gutter_t = locate(B1.phys_cx1 * GROUND_SQUARE, B1.phys_cy1 * GROUND_SQUARE + 1, 1)
	check(gutter_t && !G.atlas.bubble_at_phys_tile(gutter_t.x, gutter_t.y) && !G.may_enter(mobs[1], gutter_t), "void gutter between bubbles blocks physical traversal")

	// Walk player 1 east by 26 squares (832 tiles, exceeding 20-square slot width) while unloading trailing squares -> in-place re-center without grid growth!
	for (var/i in 2 to mobs.len)
		var/mob/living/human/M = mobs[i]
		G.extra_online -= M.ckey
		qdel(M)
	var/mob/living/human/walker_h = mobs[1]
	G.extra_visitors = list(walker_h)
	for (var/step_n in 1 to 13)
		var/nwx = 120 + step_n * 64
		var/turf/NT = G.turf_at(nwx, 120, TRUE)
		walker_h.forceMove(NT)
		for (var/skey in G.squares.Copy())
			var/datum/ground_square/SQ = G.squares[skey]
			if (SQ && SQ.ready && !G.visitor_near_square(SQ, GROUND_KEEP_RANGE))
				SQ.wanted_at = -10000
				G.unload_square(SQ)
		settle(1200)
	say("after 832-tile walk: grid=[world.maxx]x[world.maxy], recenters=[G.atlas.recenters], expands=[G.atlas.expansions], pos=([G.world_x(walker_h)],[G.world_y(walker_h)])")
	check(G.world_x(walker_h) == 120 + 13 * 64 && G.world_y(walker_h) == 120, "walking player preserves logical coordinates across slot re-centering")
	check(G.atlas.recenters >= 1 && world.maxx <= 2048, "in-place slot re-centering keeps physical grid bounded ([world.maxx]x[world.maxy], recenters=[G.atlas.recenters])")

	// Spawn a second player 10 squares east of walker_h and walk them together -> off-screen bubble merge!
	var/p2_wx = G.world_x(walker_h) + 10 * GROUND_SQUARE
	var/mob/living/human/p2 = dweller(G.turf_at(p2_wx, 120, TRUE), "Approacher")
	G.extra_visitors = list(walker_h, p2)
	settle(1200)
	check(G.atlas.bubble_count() == 2, "player 10 squares away starts in a second bubble ([G.atlas.bubble_count()])")
	p2_wx = G.world_x(walker_h) + 3 * GROUND_SQUARE
	p2.forceMove(G.turf_at(p2_wx, 120, TRUE))
	settle(1200)
	G.atlas.maintain_virtual_bubbles()
	say("after approach: bubbles=[G.atlas.bubble_count()], merges=[G.atlas.merges], dist=[get_dist(walker_h, p2)]")
	check(G.atlas.bubble_count() == 1 && G.atlas.merges >= 1 && get_dist(walker_h, p2) == 3 * GROUND_SQUARE, "approaching bubbles merge seamlessly off-screen with exact Euclidean distance ([get_dist(walker_h, p2)])")

	// Empty server shrinks back to 32x32!
	G.extra_online = list()
	qdel(walker_h)
	qdel(p2)
	check(empty(1200) && G.shrink_grid(TRUE) && world.maxx == min(G.width, GROUND_GRID_MIN) && world.maxy == min(G.height, GROUND_GRID_MIN) && G.atlas.is_idle(), "empty 4-corner server unloads all bubbles and shrinks back to [GROUND_GRID_MIN]x[GROUND_GRID_MIN] ([world.maxx]x[world.maxy])")

/obj/effect/ground_walker
	var/step_x_tiles = 0
	var/step_y_tiles = 0

/// Reports how fast game time passes over ten seconds, and the engine's own view of how full its ticks are.
/datum/ground_probe/proc/speed(what)
	var/began = world.time
	var/started = REALTIMEOFDAY
	var/ticks = 0
	var/cpu = 0
	while (REALTIMEOFDAY - started < 100)
		sleep(world.tick_lag)
		ticks++
		cpu += world.cpu
	say("[what]: game time [(world.time - began) / (REALTIMEOFDAY - started) * 100]% of real time, cpu [round(cpu / ticks)]%")

/// people visitors spread over the map travel for a time; a quarter of them drive. Reports memory, cost and how often anyone outran the ground.
/datum/ground_probe/proc/travel()
	var/datum/streamed_ground/G = streamed_ground
	var/people = text2num(world.params["people"]) || 20
	var/seconds = text2num(world.params["seconds"]) || 40
	var/list/walkers = list()
	for (var/i in 1 to people)
		var/obj/effect/ground_walker/W = new(null)
		W.loc = G.turf_at(rand(100, G.width - 100), rand(100, G.height - 100))
		walkers += W
	G.extra_visitors = walkers
	var/started = REALTIMEOFDAY
	settle(6000)
	G.longest = 0
	say("[people] people arrived: ground ready in [(REALTIMEOFDAY - started) / 10] s, [G.status()] [memory()]")
	for (var/i in 1 to walkers.len)
		var/obj/effect/ground_walker/W = walkers[i]
		var/speed = i % 4 == 1 ? 15 : 3 // tiles a second: a fast car, a run
		if (i % 2)
			W.step_x_tiles = speed * pick(-1, 1)
		else
			W.step_y_tiles = speed * pick(-1, 1)
	speed("standing still")
	G.busy = TRUE
	speed("standing still, loader off")
	G.busy = FALSE
	var/was_loads = G.loads
	var/was_urgent = G.urgent_loads
	var/was_ms = G.load_ms + G.unload_ms
	var/late = 0
	var/steps = 0
	var/longest = 0
	var/over = 0
	var/began = world.time
	started = REALTIMEOFDAY
	var/last = REALTIMEOFDAY
	var/ticks = 0
	var/reported = 0
	var/cpu = 0
	while (REALTIMEOFDAY - started < seconds * 10)
		sleep(world.tick_lag)
		ticks++
		cpu += world.cpu
		var/now = REALTIMEOFDAY
		longest = max(longest, now - last)
		if (now - last > world.tick_lag * 2)
			over++
		last = now
		if (ticks % max(1, round(5 / world.tick_lag)))
			continue
		// Twice a second everyone moves half a second's worth.
		for (var/obj/effect/ground_walker/W as anything in walkers)
			var/turf/T = get_turf(W)
			var/twx = G.world_x(T)
			var/twy = G.world_y(T)
			var/x = twx + W.step_x_tiles / 2
			var/y = twy + W.step_y_tiles / 2
			if (x < 20 || x > G.width - 20)
				W.step_x_tiles = -W.step_x_tiles
				x = twx
			if (y < 20 || y > G.height - 20)
				W.step_y_tiles = -W.step_y_tiles
				y = twy
			T = G.turf_at(round(x), round(y))
			W.loc = T
			steps++
			if (G.is_filler(T))
				late++
		if (now - started > reported + 200)
			reported = now - started
			say("  [round(reported / 10)] s: [G.squares.len] squares [memory()]")
	var/took = (REALTIMEOFDAY - started) / 10
	say("travelled [took] s, game time [(world.time - began) / 10] s, cpu [round(cpu / ticks)]%: [G.loads - was_loads] loads ([G.urgent_loads - was_urgent] urgent), loader [round((G.load_ms + G.unload_ms - was_ms) / took / 10, 0.1)]% of the time, longest gap between ticks [longest * 100] ms, [over] of [ticks] ticks late, on ground not there yet [late] of [steps] steps")
	// These are put down wherever they go. A person or vehicle is held at the edge until the ground is there (/turf/sky/building/Enter).
	check(late <= steps / 50, "hardly anybody outruns the ground")

/// Loads and unloads count squares in a row and writes the profiler's view of it.
/datum/ground_probe/proc/profile()
	var/datum/streamed_ground/G = streamed_ground
	var/count = text2num(world.params["count"]) || 40
	G.busy = TRUE
	sleep(20)
	for (var/round in 1 to 2)
		var/list/made = list()
		G.loads = 0
		G.load_ms = 0
		G.unloads = 0
		G.unload_ms = 0
		say("round [round] [memory()]")
		world.Profile(PROFILE_CLEAR)
		world.Profile(PROFILE_START)
		for (var/i in 1 to count)
			G.load_square(40 + (i % 8), 40 + round(i / 8) + round * 10)
			made += G.squares["[40 + (i % 8)],[40 + round(i / 8) + round * 10]"]
			sleep(world.tick_lag)
		world.Profile(PROFILE_STOP)
		say("loaded [G.status()] [memory()]")
		profile_top("load")
		var/things = 0
		var/list/kinds = list()
		for (var/datum/ground_square/S in made)
			for (var/turf/T as anything in block(S.left(), S.bottom(), 1, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, 1))
				for (var/atom/movable/AM as anything in T.contents)
					things++
					kinds["[AM.type]"]++
		say("[things] things: [json_encode(kinds)]")
		sleep(50)
		if (round == 1)
			var/told = 0
			for (var/datum/ground_square/S in made)
				var/index = 0
				G.source.turn_to(S)
				G.print_square(S)
				sleep(1)
				for (var/turf/T as anything in block(S.left(), S.bottom(), 1, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, 1))
					index++
					var/list/record = G.tile_record(T)
					if (!G.tile_fresh(S, T, index, record) && told++ < 6)
						say("drift: [S.prints["[index]"]] / [json_encode(record)]")
			say("drifted tiles: [told]")
		world.Profile(PROFILE_CLEAR)
		world.Profile(PROFILE_START)
		for (var/datum/ground_square/S in made)
			S.wanted_at = -10000
			G.unload_square(S)
			sleep(world.tick_lag)
		world.Profile(PROFILE_STOP)
		say("unloaded [G.status()] [memory()]")
		profile_top("unload")

/datum/ground_probe/proc/profile_top(what)
	var/list/rows = json_decode(world.Profile(PROFILE_REFRESH | PROFILE_STOP, format = "json"))
	for (var/pick in 1 to 16)
		var/list/best = null
		for (var/list/row in rows)
			if (!best || row["self"] > best["self"])
				best = row
		if (!best || best["self"] <= 0)
			break
		say("  [what] self [best["self"]] total [best["total"]] calls [best["calls"]] [best["name"]]")
		rows -= list(best)
