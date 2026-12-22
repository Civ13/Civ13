// Full-source probe of buried sites (persistence/buried_sites.dm): every plan is
// laid under open ground both ways round, opened, emptied and taken away, and one
// is visited, saved and loaded while someone is inside. The land is compared with
// what it was before, thing by thing (buried_print), each time.
/world
	maxx = 150
	maxy = 150
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean
	sleep_offline = FALSE
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	return ..("none")

/world/IsBanned(key, address, computer_id, type, real_bans_only)
	return list("reason" = "Isolated buried site fixture")

var/buried_checks = 0
var/buried_error = null
var/list/buried_receipt = list()

/proc/buried_assert(ok, label)
	buried_checks++
	if (!ok)
		if (!buried_error)
			buried_error = label
		throw EXCEPTION(label)

/// Returns a line for every thing on every tile, every turf's type and rock marks: "line" = how many.
/proc/buried_print()
	. = list()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		var/list/lines = list("[T.type] [T.icon_state] [T.density] [T.rock_dug_lo] [T.rock_dug_hi] [T.rock_face_lo] [T.rock_face_hi] [T.luminosity]")
		for (var/atom/movable/A in T)
			if (QDELETED(A) || istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright) || istype(A, /obj/map_metadata))
				continue
			var/extra = ""
			if (istype(A, /obj/structure/rock_face))
				var/obj/structure/rock_face/F = A
				extra = "[F.vein] [F.bedrock] [F.rubble]"
			lines += "[A.type] [A.name] [A.icon_state] storey [storey_of(A)] [A.invisibility] [A.density] [extra]"
		for (var/line in lines)
			var/entry = "[T.x],[T.y]: [line]"
			.[entry] = (.[entry] || 0) + 1

/// Fails unless the land now matches print before.
/proc/buried_same(list/before, label)
	var/list/after = buried_print()
	var/list/odd = list()
	for (var/line in after)
		if (after[line] != before[line])
			odd += "+ [line]"
	for (var/line in before)
		if (after[line] != before[line])
			odd += "- [line]"
	buried_receipt["[label] differences"] = odd.len
	if (odd.len)
		buried_receipt["[label] first"] = odd.Copy(1, min(odd.len, 12) + 1)
	buried_assert(!odd.len, "[label]: the land differs in [odd.len] places")

/// Returns the turfs a person can walk to from start on storey: turf = TRUE.
/proc/buried_reach(turf/start, storey)
	. = list()
	var/list/queue = list(start)
	.[start] = TRUE
	for (var/i = 1, i <= queue.len, i++)
		var/turf/T = queue[i]
		for (var/way in cardinal)
			var/turf/N = get_step(T, way)
			if (!N || .[N] || !loft_walkable(N, null, storey))
				continue
			.[N] = TRUE
			queue += N

/// Opens every shut cell of S, as an explorer would.
/proc/buried_open_all(obj/structure/loft_stairs/buried/S)
	. = 0
	for (var/obj/structure/rock_face/buried/W in S.pieces.Copy())
		if (istype(W, /obj/structure/rock_face/buried/hidden) || istype(W, /obj/structure/rock_face/buried/blocked))
			S.open_wall(W)
			.++

/// Returns how many things on the finds list of S someone standing in reach can touch.
/proc/buried_check_plan(obj/structure/loft_stairs/buried/S, label)
	var/list/reach = buried_reach(S.top_turf(), S.storey)
	var/walls = 0
	for (var/obj/structure/rock_face/buried/W in S.pieces)
		walls++
		buried_assert(!findtext(W.icon_state, "rock") || istype(W, /obj/structure/rock_face/buried/rough), "[label]: a dressed wall has no picture at [W.cell_x],[W.cell_y]")
		buried_assert(W.icon_state in icon_states(W.icon), "[label]: no picture [W.icon_state] at [W.cell_x],[W.cell_y]")
	var/list/shut = list()
	for (var/turf/T in block(locate(S.min_x, S.min_y, 1), locate(S.max_x, S.max_y, 1)))
		var/obj/structure/loft/F = loft_at(T, S.storey)
		if (!F)
			continue
		buried_assert(F.icon_state in icon_states(F.icon), "[label]: no floor picture [F.icon_state]")
		// Every floor is closed in by floor or wall.
		for (var/turf/N in orange(1, T))
			buried_assert(loft_at(N, S.storey) || rock_face_at(N, S.storey), "[label]: an open edge at [N.x],[N.y]")
		if (!reach[T] && !storey_fitting_blocks(T, S.storey))
			var/datum/buried_plan/P = buried_plan(S.plan_id)
			shut += "[P.entry_x + (T.x - S.x) * (S.flip ? -1 : 1)],[P.entry_y - (T.y - S.y)]"
	buried_assert(!shut.len, "[label]: these tiles are shut in: [jointext(shut, " ")]")
	. = 0
	for (var/obj/structure/buried_piece/B in S.pieces)
		buried_assert(!B.icon_state || (B.icon_state in icon_states(B.icon)), "[label]: no picture [B.icon_state] for [B.piece]")
		if (!istype(B, /obj/structure/buried_piece/find) && !istype(B, /obj/structure/buried_piece/brazier) && !istype(B, /obj/structure/buried_piece/works))
			continue
		var/near = FALSE
		for (var/turf/N in range(1, B))
			if (reach[N])
				near = TRUE
		buried_assert(!B.after_state || (B.after_state in icon_states(B.icon)), "[label]: no picture [B.after_state] for [B.piece]")
		buried_assert(near, "[label]: [B.piece] at [B.cell_x],[B.cell_y] is out of reach")
		.++
	buried_receipt["[label] walls"] = walls

/// Returns how many tiles of standing water and of bad air there are.
/proc/buried_water_and_air()
	var/water = 0
	var/air = 0
	for (var/obj/structure/cave_floodwater/W in world)
		if (!QDELETED(W))
			water++
	for (var/obj/effect/mine_damp/D in world)
		if (!QDELETED(D))
			air++
	return list(water, air)

/// Works everything there is to work in S.
/proc/buried_work_all(obj/structure/loft_stairs/buried/S, datum/buried_plan/P)
	. = 0
	for (var/obj/structure/buried_piece/works/W in S.pieces.Copy())
		S.cell_mark(W.cell_x, W.cell_y)
		W.was_done()
		S.work_done(P.works[W.piece])
		.++

/// Opens every find of S for the ground at T. Returns the names of what came out.
/proc/buried_take_all(obj/structure/loft_stairs/buried/S, turf/T)
	. = list()
	for (var/obj/structure/buried_piece/find/F in S.pieces.Copy())
		var/list/found = F.give_finds(T, S.storey)
		buried_assert(found.len, "[S.plan_id]: [F.piece] holds something")
		. += found
		S.cell_mark(F.cell_x, F.cell_y)
		F.was_done()

/proc/buried_person(turf/T, name)
	var/mob/living/human/H = new(T)
	H.real_name = name
	H.name = name
	// Driven by an agent, as someone with a client would be (loft_walker_driven).
	var/datum/agent_character/C = new
	C.body = H
	agent_characters[H] = C
	return H

/// Returns the text of every file of the world save.
/proc/buried_save_text()
	. = ""
	for (var/name in flist("map_saves/"))
		if (copytext(name, length(name)) != "/")
			var/savefile/S = null
			var/raw = file2text("map_saves/[name]")
			if (!raw || findtext(raw, "\n") == 0)
				S = new("map_saves/[name]")
				raw = S.ExportText("/")
			. += raw

/proc/buried_roundtrip(label)
	buried_assert(map_storage.Save_World(), "save [label]: [map_storage.last_error]")
	. = buried_save_text()
	buried_receipt["[label] save characters"] = length(.)
	var/datum/persistence_world_operation/operation = begin_persistence_operation(map_storage, "load")
	buried_assert(operation && map_storage.validate_world_save(), "preflight [label]: [map_storage.last_error]")
	map_storage.suspend_durable_world()
	map_storage.ClearMap()
	buried_assert(!length(buried_sites), "cleared [label]")
	buried_assert(map_storage.run_world_operation("load", operation), "levels [label]: [map_storage.last_error]")
	buried_assert(map_storage.load_map_metadata(), "metadata [label]")
	map_storage.restore_durable_world()
	map_storage.restore_rock_faces_after_load()
	buried_assert(operation.finish(TRUE), "ownership released [label]")

/// Deletes what came up from a site, so the land can be compared.
/proc/buried_clear_raised(turf/X)
	. = 0
	for (var/atom/movable/A in range(2, X))
		if (istype(A, /obj/item) || istype(A, /obj/structure/closet) || istype(A, /mob/living) || istype(A, /obj/effect/decal))
			buried_assert(storey_of(A) == 0, "[A] came up to storey [storey_of(A)]")
			qdel(A)
			.++

/// Lays plan P under X both ways round, opens and empties it, and checks that the land is then as before.
/proc/buried_plan_run(datum/buried_plan/P, turf/X, list/before)
	for (var/turn in 1 to 2)
		var/obj/structure/loft_stairs/buried/S
		if (turn == 1)
			S = buried_site_open(X, P.id)
			buried_assert(S && S.storey == -3 && !S.flip, "[P.id] laid at the first storey")
		else
			// The same place turned over, a storey further down.
			S = new(X)
			S.plan_id = P.id
			S.storey = -4
			S.flip = TRUE
			S.owner = "Test"
			S.lay()
		var/label = "[P.id] [turn]"
		buried_receipt["[label] pieces"] = S.laid
		buried_assert(rock_storey_dig_refusal(buried_cell_turf(P, X, P.width() - 2, P.rows.len - 2, S.flip), S.storey), "[label]: no digging into the box")
		buried_assert(!isnull(rock_storey_dig_refusal(locate(S.min_x, S.min_y, 1), S.storey)), "[label]: nor at its edge")
		buried_assert(isnull(rock_storey_dig_refusal(locate(S.min_x - 1, S.min_y, 1), S.storey)), "[label]: digging goes on outside")
		var/list/first = buried_reach(S.top_turf(), S.storey)
		var/list/wet = buried_water_and_air()
		buried_receipt["[label] water and bad air"] = wet
		buried_assert(!!wet[1] == !!length(P.water) && !!wet[2] == !!length(P.bad_air), "[label]: water and bad air as planned")
		buried_assert(buried_open_all(S) >= 1, "[label]: something is shut")
		var/gates = 0
		for (var/obj/structure/buried_piece/gate/G in S.pieces)
			gates++
			buried_assert(!buried_reach(S.top_turf(), S.storey)[get_step(G, P.id == "church" ? SOUTH : NORTH)], "[label]: the gate holds")
		buried_assert(gates == (P.id == "church" || P.id == "bunker"), "[label]: [gates] gates")
		buried_assert(buried_work_all(S, P) == length(P.works), "[label]: everything in works stands in the plan")
		for (var/obj/structure/buried_piece/gate/G in S.pieces)
			buried_assert(!G.density, "[label]: the gate opened")
		// What no works drain, a pump does.
		for (var/letter in P.water)
			rock_flood_take(S.water_passage(letter), 1000000)
		S.note_dry_water()
		wet = buried_water_and_air()
		buried_assert(!wet[1] && !wet[2], "[label]: drained and aired, but [wet[1]] wet and [wet[2]] foul tiles are left")
		var/list/reach = buried_reach(S.top_turf(), S.storey)
		buried_assert(reach.len > first.len, "[label]: opening it leads further")
		buried_assert(length(P.records) >= 5, "[label]: at least five things to record")
		for (var/key in P.records)
			buried_assert(P.records[key] in scholar_disciplines, "[label]: [key] belongs to a real discipline")
		buried_receipt["[label] finds, lamps and works"] = buried_check_plan(S, label)
		for (var/obj/structure/buried_piece/brazier/B in S.pieces)
			B.light_up()
		if (turn == 1)
			var/list/found = buried_take_all(S, S.top_turf())
			buried_receipt["[P.id] finds"] = found
			for (var/obj/item/I in S.top_turf())
				buried_assert(storey_of(I) == S.storey, "[label]: [I] was found on storey [storey_of(I)]")
				qdel(I)
		else
			// Closed as it was found, with its water and air in it.
			for (var/letter in P.water)
				S.done -= letter
			for (var/letter in P.bad_air)
				S.done -= letter
			S.lay_water_and_air(P, X)
		S.close("test")
		buried_assert(!length(buried_sites), "[label]: no site left on the list")
		wet = buried_water_and_air()
		buried_assert(!wet[1] && !wet[2] && !length(rock_flood_passages), "[label]: no water or bad air left")
		buried_same(before, label)
		sleep(1)

/proc/buried_run()
	season = "SPRING"
	map = new /obj/map_metadata/nomads(locate(1, 1, 1))
	map.durable_timer_queue().cancel_all()
	map.persistence = TRUE
	map.ordinal_age = 3
	map.rock_caverns = FALSE
	var/area/A = get_area(locate(75, 75, 1))
	A.location = AREA_OUTSIDE
	buried_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")
	var/list/plans = buried_plans()
	buried_assert(plans.len == 6, "six plans")
	for (var/id in plans)
		var/datum/buried_plan/plan = plans[id]
		for (var/row in plan.rows)
			buried_assert(length(row) == plan.width(), "a row of the [id] is [length(row)] wide")

	//////// 1. Laid, walked and taken away
	var/turf/X = locate(75, 50, 1)
	// A miner's gallery ends right at the edge of where the tomb will be.
	for (var/x in 40 to 53)
		rock_storey_open(locate(x, 60, 1), -3)
	// The land as a restart leaves it, so a later restart changes nothing by itself.
	buried_roundtrip("untouched")
	X = locate(75, 50, 1)
	var/list/before = buried_print()
	buried_receipt["things and tiles compared"] = before.len
	// run.py starts a few worlds side by side, each with its own parts. "visit" comes last: it leaves galleries and buildings behind.
	var/list/parts = splittext("[world.params["parts"]]", ",")
	buried_receipt["parts"] = parts
	for (var/part in parts)
		X = locate(75, 50, 1)
		if (part in plans)
			buried_plan_run(plans[part], X, before)
		else if (part == "works")
			buried_works_run(X, before)
		else if (part == "maps")
			buried_maps_run(before)
		else if (part == "visit")
			buried_visit_run(X, before)
		else
			buried_assert(FALSE, "no part called [part]")
	buried_receipt["finished"] = TRUE

/// Checks a visit, a restart during it, the closing, other ways to lose the steps and where sites go.
/proc/buried_visit_run(turf/X, list/before)
	var/datum/buried_plan/P = buried_plan("tomb")
	//////// 2. A visit: people, finds, traps, blood, a corpse, a crate
	var/obj/structure/loft_stairs/buried/S = buried_site_open(X, "tomb")
	var/mob/living/human/H = buried_person(locate(75, 49, 1), "Explorer")
	H.dir = NORTH
	H.forceMove(X)
	H.loft_climb(S)
	sleep(10)
	buried_assert(H.loft_floor && H.loft_floor.storey == S.storey && get_turf(H) == S.top_turf(), "climbed down")
	sleep(10)
	buried_assert(H.loft_step(NORTH) && S.entered, "walked in")
	sleep(5)
	H.loft_step(SOUTH)
	sleep(10)
	H.loft_step(SOUTH)
	sleep(10)
	buried_assert(!H.loft_floor && get_turf(H) == X, "walked out again")
	H.loft_climb(S)
	sleep(10)
	buried_assert(H.loft_floor, "and down again")
	buried_open_all(S)
	var/taken = 0
	for (var/obj/structure/buried_piece/find/F in S.pieces.Copy())
		var/list/found = F.give_finds(get_turf(H), S.storey)
		buried_assert(found.len, "[F.piece] holds something")
		S.cell_mark(F.cell_x, F.cell_y)
		F.was_done()
		taken++
	buried_receipt["finds opened"] = taken
	var/list/loot = list()
	for (var/obj/item/I in get_turf(H))
		buried_assert(storey_of(I) == S.storey, "[I] was found on storey [storey_of(I)]")
		loot += "[I.name]"
	buried_receipt["loot"] = loot
	var/obj/item/clothing/head/circlet/circlet = locate() in get_turf(H)
	buried_assert(circlet && circlet.engraving == S.owner, "the circlet bears its owner's name")
	H.m_intent = "run"
	for (var/obj/structure/buried_piece/trap/trap in S.pieces)
		var/hurt = H.getBruteLoss()
		trap.stepped_on(H)
		buried_assert(H.getBruteLoss() > hurt, "[trap.piece] hurts")
		hurt = H.getBruteLoss()
		H.m_intent = "walk"
		trap.stepped_on(H)
		buried_assert(H.getBruteLoss() == hurt, "[trap.piece] is safe afterwards, walking")
		H.m_intent = "run"
	var/mob/living/human/dead = buried_person(S.top_turf(), "Dead")
	dead.loft_wake_on(S.storey)
	buried_assert(dead.loft_floor, "a second person is below")
	dead.death()
	var/obj/structure/closet/crate/crate = new(get_step(S.top_turf(), NORTH))
	crate.storey_fitting_put(S.storey)
	new /obj/item/stack/material/wood(crate, 5)
	var/obj/effect/decal/cleanable/blood/blood = new(S.top_turf())
	blood.storey_fitting_put(S.storey)
	// While someone awake is below, the site stays.
	for (var/i in 1 to 30)
		S.minute()
	buried_assert(!QDELETED(S) && S.laid, "it stays open while someone is below")

	//////// 3. Saved and loaded with people inside
	S.cell_mark(1, 1)
	var/pieces = S.laid
	var/owner = S.owner
	var/save_text = buried_roundtrip("open")
	var/count = 0
	var/at = 1
	while ((at = findtext(save_text, "/buried", at)))
		count++
		at++
	buried_receipt["buried types named in the save while open"] = count
	buried_assert(!findtext(save_text, "rock/buried") && !findtext(save_text, "rock_face/buried") && !findtext(save_text, "buried_piece"), "no piece of the site is in the save")
	S = length(buried_sites) ? buried_sites[1] : null
	buried_assert(S && S.laid == pieces && S.owner == owner && S.cell_done(1, 1), "laid again as it was: [S ? S.laid : 0] of [pieces]")
	H = null
	for (var/mob/living/human/M in world)
		if (M.name == "Explorer" && !QDELETED(M))
			H = M
	buried_assert(H && H.loft_floor && H.loft_floor.storey == S.storey, "the explorer is back below")
	X = get_turf(S)
	buried_assert(X.x == 75 && X.y == 50, "the steps are where they were")

	//////// 4. Everyone gone: it closes by itself, and brings up what was left
	S.entered = TRUE
	agent_characters -= H
	for (var/i in 1 to 9)
		S.minute()
	buried_assert(!QDELETED(S) && S.laid, "still open after nine minutes")
	S.minute()
	buried_assert(QDELETED(S) && !length(buried_sites), "closed after ten")
	buried_assert(!H.loft_floor && get_dist(H, X) <= 1 && !H.invisibility, "the explorer is out")
	var/corpse = FALSE
	var/chest = FALSE
	for (var/atom/movable/thing in range(1, X))
		if (thing.name == "Dead")
			corpse = TRUE
		if (istype(thing, /obj/structure/closet/crate) && (locate(/obj/item/stack/material/wood) in thing))
			chest = TRUE
	buried_assert(corpse, "the body came up")
	buried_assert(chest, "the crate came up with what was in it")
	buried_receipt["things brought up"] = buried_clear_raised(X)
	buried_same(before, "after a visit and a restart")
	save_text = buried_roundtrip("closed")
	buried_assert(!findtext(save_text, "/buried"), "nothing of the site is in the next save")
	buried_same(before, "after the next restart")
	X = locate(75, 50, 1)

	//////// 5. Its steps deleted any other way
	S = buried_site_open(X, "tomb")
	qdel(S)
	buried_assert(!length(buried_sites), "gone with its steps")
	buried_same(before, "after its steps were deleted")
	// A miner digs up to its edge while it is open: natural rock closes the gallery afterwards.
	S = buried_site_open(X, "tomb")
	var/edge = S.min_x
	for (var/y in 40 to 45)
		rock_storey_open(locate(edge - 1, y, 1), S.storey)
	S.close("test")
	for (var/y in 39 to 46)
		var/obj/structure/rock_face/F = rock_face_at(locate(edge, y, 1), -3)
		buried_assert(F && F.type == /obj/structure/rock_face, "natural rock closes the gallery at [y]")
	buried_assert(!buried_site_residue(block(locate(edge, S.min_y || 48, 1), locate(edge + 34, 84, 1)), -3).len, "and nothing else is left")

	//////// 6. Where it goes: away from buildings and towns
	var/list/rows = list()
	map.faction_recruitment = list("towns" = list("Testers" = list(list("name" = "Old Town", "places" = list(list("kind" = "town", "x1" = 40, "y1" = 40, "x2" = 60, "y2" = 60, "z" = 1))))))
	new /obj/roof(locate(110, 110, 1))
	new /obj/covers/wood_wall(locate(112, 110, 1))
	buried_assert(buried_settlement_distance(locate(50, 50, 1)) == 0, "in the town")
	buried_assert(buried_settlement_distance(locate(70, 50, 1)) == 10, "ten tiles from the town")
	buried_assert(buried_settlement_distance(locate(117, 110, 1)) <= 5, "five tiles from a building")
	var/nearest = 1000
	for (var/i in 1 to 12)
		var/turf/T = buried_site_pick(P)
		buried_assert(T && buried_site_fit(P, T), "a site was found")
		var/away = buried_settlement_distance(T, 1000)
		nearest = min(nearest, away)
		rows += "[T.x],[T.y]: [away]"
	buried_receipt["sites picked"] = rows
	buried_receipt["nearest pick to people"] = nearest
	buried_assert(nearest >= 20, "a site was put [nearest] tiles from people")
	//////// 7. Which site a land gets
	var/area/A2 = get_area(locate(75, 75, 1))
	var/list/got = list()
	for (var/list/try_it in list(list("desert", 0, "tomb"), list("polar", 0, "barrow"), list("jungle", 5, "mine"), list("desert", 2, "tomb")))
		A2.climate = try_it[1]
		map.ordinal_age = try_it[2]
		for (var/i in 1 to 10)
			buried_assert(buried_plan_choose() == try_it[3], "a [try_it[1]] land of age [try_it[2]] gets a [try_it[3]]")
	A2.climate = "temperate"
	for (var/i in 1 to 60)
		map.ordinal_age = 3
		var/id = buried_plan_choose()
		buried_assert(id == "church" || id == "cistern", "a temperate land of age 3 got a [id]")
		map.ordinal_age = 7
		got[buried_plan_choose()] = TRUE
	buried_assert(got["bunker"] && got["mine"] && got["church"] && got["cistern"], "a modern temperate land may get any of four")
	for (var/i in 1 to 10)
		buried_assert(buried_plan_choose("mine") != "mine", "a clue never leads to the same kind of site")

/// Checks how maps are found, the dig, the map from one site to the next and the written records.
/proc/buried_maps_run(list/before)
	var/turf/home = locate(20, 20, 1)
	var/mob/living/human/H = buried_person(home, "Scholar")
	buried_assert(!ruin_map_issue(home) && !ruin_map_found(home, H, 100, "found"), "no maps while sites are off")
	buried_assert(!accolade_catalog()["antiquary"], "nor accolades for them")
	shard_group.enabled = TRUE
	shard_group.ruins = TRUE
	shard_group.region = "probe"
	map.ruin_map_day = 0
	map.ordinal_age = 7
	buried_assert(accolade_catalog()["antiquary"] && accolade_catalog()["treasure_hunter"], "accolades once they are on")
	var/list/found = list()
	for (var/i in 1 to 5)
		var/obj/item/sea_treasure_map/ruin/M = ruin_map_found(home, H, 100, "You find a map.")
		if (M)
			buried_assert(M.buried && !storey_of(M) && M.loc == home, "a found map lies in the open")
			found += M
	buried_assert(found.len == 3, "three maps a day, not [found.len]")
	// A site's own map comes on top of those, and always leads elsewhere.
	var/clues = 0
	for (var/i in 1 to 40)
		var/obj/item/sea_treasure_map/ruin/M = buried_clue(home, buried_plan("mine"))
		if (M)
			clues++
			buried_assert(M.buried != "mine", "a clue leads to another kind of site")
			qdel(M)
	buried_receipt["maps out of 40 clues"] = clues
	buried_assert(clues > 5 && clues < 35, "about half of them hold one")

	// Dig one out, and record what is below.
	var/obj/item/sea_treasure_map/ruin/dug = found[1]
	var/obj/structure/loft_stairs/buried/S = ruin_map_open_site(dug, H)
	buried_assert(S && QDELETED(dug), "the dig opens the site and uses the map up")
	S.close("test")
	var/list/plans = buried_plans()
	for (var/id in plans)
		S = buried_site_open(locate(75, 50, 1), id)
		buried_record_all(S, plans[id], H)
		H.loft_leave(null, "moved")
		H.forceMove(home)
		S.close("test")
	qdel(H)
	for (var/obj/item/sea_treasure_map/M in world)
		qdel(M)
	shard_group.enabled = FALSE
	shard_group.ruins = FALSE
	buried_same(before, "after a site was dug out with a map and recorded")

/// Records everything in S that its plan P names, as H, standing next to it.
/proc/buried_record_all(obj/structure/loft_stairs/buried/S, datum/buried_plan/P, mob/living/human/H)
	var/list/kinds = list()
	for (var/obj/structure/buried_piece/B in S.pieces)
		var/discipline = B.record_discipline()
		if (!discipline || (B.piece in kinds))
			continue
		for (var/turf/T in range(1, B))
			if (!loft_walkable(T, null, S.storey))
				continue
			H.forceMove(T)
			H.loft_wake_on(S.storey)
			var/list/entry = null
			var/list/targets = find_targets(H)
			for (var/label in targets)
				if (targets[label][1] == B.record_kind())
					entry = targets[label]
			if (!entry)
				continue
			buried_assert(entry[2] == discipline, "[B.name] belongs to [discipline]")
			var/obj/item/weapon/paper/sheet = new(T)
			buried_assert(commit_find(H, sheet, entry[1], discipline, B.name) && sheet.find_double, "a record of [B.name] counts double")
			qdel(sheet)
			H.ckey = "buriedscholar"
			B.recorded_by(H)
			H.ckey = null
			kinds += B.piece
			break
	buried_receipt["[P.id] records"] = kinds
	buried_assert(length(S.recorded["buriedscholar"]) == P.records.len, "[P.id]: no one can record its [jointext(P.records - kinds, ", ")]")

/// Checks water, gates, bad air, the traps of the later sites and the old books.
/proc/buried_works_run(turf/X, list/before)
	var/obj/structure/loft_stairs/buried/S = buried_site_open(X, "church")
	var/datum/buried_plan/P = buried_plan("church")
	var/turf/deep = buried_cell_turf(P, X, 27, 17, S.flip)
	buried_assert(storey_water_share(deep, S.storey) == 1, "the cistern is full to the roof")
	var/mob/living/human/H = buried_person(deep, "Swimmer")
	H.loft_wake_on(S.storey)
	storey_water_tick(H, H.loft_floor)
	buried_assert(H.getOxyLoss() > 0, "there is no air under the water")
	H.adjustOxyLoss(-100)
	for (var/obj/structure/buried_piece/works/W in S.pieces)
		if (W.piece == "winch")
			S.cell_mark(W.cell_x, W.cell_y)
			W.was_done()
			S.work_done(P.works["winch"])
	buried_assert(storey_water_share(deep, S.storey) == 1, "opening the gate drains nothing")
	// Pumped dry by an explorer's own pump.
	rock_flood_take(S.water_passage("W"), 1000000)
	S.minute()
	buried_assert(S.done["W"] && !buried_water_and_air()[1], "pumped dry, and noted")
	var/save_text = buried_roundtrip("church open")
	buried_assert(!findtext(save_text, "cave_floodwater") && !findtext(save_text, "mine_damp") && !findtext(save_text, "buried_piece"), "no water or air of the site is in the save")
	S = buried_sites[1]
	X = get_turf(S)
	buried_assert(!buried_water_and_air()[1], "it stays dry after a restart")
	for (var/obj/structure/buried_piece/gate/G in S.pieces)
		buried_assert(!G.density, "and the gate stays open")
	for (var/mob/living/human/M in world)
		if (M.name == "Swimmer" && !QDELETED(M))
			H = M
	if (!research_nodes.len)
		build_research_tree()
	var/obj/item/weapon/book/B = buried_book(get_turf(H), "old book", "Latin", "Old.")
	buried_receipt["old book"] = list(B.name, B.research_chapters, B.chapter_languages, map.book_research_enabled())
	if (map.book_research_enabled())
		buried_assert(length(B.research_chapter_list()) == 1 && findtext(B.chapter_languages, "Latin"), "an old book teaches one subject, in Latin")
	qdel(B)
	S.close("test")
	qdel(H)
	buried_same(before, "after the church was drained and the land restarted")

	S = buried_site_open(X, "barrow")
	P = buried_plan("barrow")
	H = buried_person(buried_cell_turf(P, X, 13, 11, S.flip), "Mourner")
	H.loft_wake_on(S.storey)
	var/obj/effect/mine_damp/buried/D = locate() in get_turf(H)
	buried_assert(D && D.kind == "blackdamp", "bad air in the mound")
	D.process()
	buried_assert(H.getOxyLoss() > 0, "it can't be breathed")
	buried_assert(!QDELETED(D), "and does not clear by itself")
	S.close("test")
	qdel(H)
	buried_same(before, "after the mound")

	// The grenade's wire, a rotten beam and a drain shaft.
	for (var/id in list("bunker", "barrow", "cistern"))
		S = buried_site_open(X, id)
		H = buried_person(S.top_turf(), "Tripper")
		H.loft_wake_on(S.storey)
		for (var/obj/structure/buried_piece/trap/trap in S.pieces)
			H.m_intent = "run"
			var/hurt = H.getBruteLoss()
			H.forceMove(get_turf(trap))
			H.loft_wake_on(S.storey)
			trap.stepped_on(H)
			buried_assert(H.getBruteLoss() > hurt, "[trap.piece] of the [id] hurts")
			H.m_intent = "walk"
			hurt = H.getBruteLoss()
			trap.stepped_on(H)
			buried_assert(H.getBruteLoss() == hurt, "[trap.piece] of the [id] is safe afterwards, walking")
			buried_assert(trap.icon_state in icon_states(trap.icon), "no picture [trap.icon_state] for a sprung [trap.piece]")
			H.revive()
		S.close("test")
		qdel(H)
		for (var/obj/effect/decal/E in range(2, X))
			qdel(E)
		buried_same(before, "after the traps of the [id]")

var/buried_done = FALSE

// The save and load sleep, so the run reports through buried_done.
/proc/buried_main()
	set waitfor = FALSE
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	ticker = new /datum/controller/gameticker
	processes.time_of_day = new
	processes.weather = new
	processes.garbage = new
	processes.garbage.setup()
	time_of_day = "Morning"
	times_of_day = list("Morning")
	game_hour = 9
	global.game_id = "buried-site-fixture"
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	buried_run()
	buried_done = TRUE

// An error past a sleep reaches no catch: it ends the run here.
/world/Error(exception/e)
	if (!buried_error)
		buried_error = "[e.name] ([e.file]:[e.line]) [e.desc]"

/world/New()
	OpenPort("none")
	buried_main()
	var/waited = 0
	while (!buried_done && !buried_error && waited < 3000)
		sleep(1)
		waited++
	var/error = buried_error
	if (!error && !buried_receipt["finished"])
		error = "probe did not finish"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	buried_receipt["checks"] = buried_checks
	buried_receipt["error"] = error
	buried_receipt["byond_build"] = world.byond_build
	text2file(json_encode(buried_receipt), "receipt.json")
	del(world)
