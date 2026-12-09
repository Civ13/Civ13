// Seed and check for tests/storey_migration/migration.py. Inert unless the
// world runs with -params storey_probe=seed or storey_probe=verify, so the same
// build also runs the migration (migrate_storeys=1) and the outside validator
// (validate_save=1) unchanged. Test-only; never part of civ13.dme.
//
// seed    a fresh world with its standing upper level builds, on the levels over
//         the surface: a roofed room (floor, roof, a table and an item, with the
//         top of its roof walkable a level higher), a brick wall, a rooftop with a
//         body on it, a ladder up from the surface, a floor whose surface tile has
//         no roof, and an airship deck; then it saves.
// verify  the migrated save: all of it is on storeys of the surface, and the
//         upper levels hold nothing but the airship deck.
var/global/datum/storey_migration_probe/storey_migration_probe = new

/datum/storey_migration_probe
	var/list/result = list()
	var/list/checks = list()
	var/list/failures = list()

/datum/storey_migration_probe/New()
	var/mode = islist(world.params) ? world.params["storey_probe"] : null
	if (mode == "seed" || mode == "verify")
		spawn(10)
			drive(mode)

/datum/storey_migration_probe/proc/check(condition, message)
	checks += message
	if (!condition)
		failures += message
		world.log << "STOREY MIGRATION FAIL: [message]"
	return !!condition

/// A surface tile with open, walkable ground around it, away from the edges.
/datum/storey_migration_probe/proc/open_cell(surface, list/skip)
	for (var/turf/T in block(locate(60, 60, surface), locate(world.maxx - 60, world.maxy - 60, surface)))
		if (!istype(T, /turf/floor) || T.density || istype(T, /turf/floor/beach/water) || (T in skip))
			continue
		var/clear = TRUE
		for (var/turf/N in range(1, T))
			if (N in skip)
				clear = FALSE
		for (var/atom/movable/AM in T)
			if (AM.density || istype(AM, /obj/roof) || istype(AM, /obj/covers))
				clear = FALSE
		if (clear)
			return T
	return null

/datum/storey_migration_probe/proc/up(turf/T, z)
	return locate(T.x, T.y, z)

/datum/storey_migration_probe/proc/seed()
	while (ticker.current_state != GAME_STATE_PLAYING)
		sleep(10)
	for (var/i = 1 to 120)
		if (building_standing_present())
			break
		sleep(10)
	var/list/levels = storey_migration_levels()
	if (levels.len < 1)
		throw EXCEPTION("No standing upper level")
	var/surface = building_base_maxz()
	var/z1 = text2num(levels[1])
	// A second upper level for the walkable top of the room's roof.
	if (levels.len < 2 && !building_allocate_level(world.maxz + 1))
		throw EXCEPTION("No second upper level: [world_z_budget.last_error]")
	levels = storey_migration_levels()
	var/z2 = text2num(levels[2])
	result["levels"] = levels
	var/list/used = list()
	var/list/cells = list()
	for (var/i = 1 to 7)
		var/turf/T = open_cell(surface, used)
		if (!T)
			throw EXCEPTION("No open cell [i]")
		used += T
		cells += "[T.x],[T.y]"
	result["cells"] = cells
	// Admin pillars hold every roof up, so nothing collapses before the save.
	for (var/i = 1 to 4)
		new /obj/structure/roof_support/admin(used[i])
	// 1: a roofed room a storey up, the top of its roof walkable a storey higher.
	var/turf/A = used[1]
	var/obj/roof/R = new /obj/roof/wood(A)
	var/obj/covers/repairedfloor/F = new(up(A, z1))
	building_link(R, F)
	new /obj/structure/roof_support/admin(up(A, z1))
	var/obj/roof/R2 = new /obj/roof/wood(up(A, z1))
	var/obj/covers/repairedfloor/F2 = new(up(A, z2))
	building_link(R2, F2)
	var/obj/structure/table/wood/table = new(up(A, z1))
	table.name = "storey seed table"
	var/obj/item/weapon/material/shovel/S = new(up(A, z1))
	S.name = "storey seed shovel"
	var/obj/machinery/washing_machine/washer = new(up(A, z1))
	washer.name = "storey seed washer"
	// 2: a brick wall up there.
	var/turf/B = used[2]
	new /obj/roof/wood(B)
	new /obj/covers/stone_wall/brick(up(B, z1))
	// 3: a rooftop with a body on it.
	var/turf/C = used[3]
	var/obj/roof/RC = new /obj/roof/wood(C)
	var/obj/covers/repairedfloor/FC = new(up(C, z1))
	building_link(RC, FC)
	var/mob/living/human/H = new(up(C, z1))
	H.real_name = "storey seed body"
	H.name = H.real_name
	// 4: a ladder up from the surface onto a floor.
	var/turf/D = used[4]
	new /obj/roof/wood(D)
	new /obj/covers/repairedfloor(up(D, z1))
	new /obj/structure/multiz/ladder/up(D)
	new /obj/structure/multiz/ladder(up(D, z1))
	// 5: a floor and roof up there over a surface tile with no roof.
	var/turf/E = used[5]
	new /obj/covers/repairedfloor(up(E, z1))
	new /obj/roof/wood(up(E, z1))
	// 6: an airship's deck, flying.
	var/turf/V = used[6]
	new /obj/covers/airship_deck(up(V, z1))
	// 7: stairs on the ground climbing east onto a floor a level up.
	var/turf/X = used[7]
	var/turf/Y = get_step(X, EAST)
	var/obj/covers/sandstone/stairs/flight = new(X)
	flight.dir = EAST
	new /obj/structure/roof_support/admin(Y)
	var/obj/roof/RY = new /obj/roof/wood(Y)
	var/obj/covers/repairedfloor/FY = new(up(Y, z1))
	building_link(RY, FY)
	// Nothing holds the roof on tile 5 up, which only an old save can have; it must not fall before the save.
	building_collapse_fast.Cut()
	building_collapse_final.Cut()
	building_collapse_slow.Cut()
	var/saved = FALSE
	for (var/attempt = 1 to 60)
		saved = ticker.savemap()
		if (saved || !findtext("[map_storage.last_error]", "transitioning"))
			break
		sleep(20)
	if (!saved)
		throw EXCEPTION("Seed save failed: [map_storage.last_error]")

/datum/storey_migration_probe/proc/cell(n)
	var/list/xy = splittext(splittext(world.params["cells"], "_")[n], ",")
	return locate(text2num(xy[1]), text2num(xy[2]), building_base_maxz())

/datum/storey_migration_probe/proc/piece(turf/T, kind, storey)
	for (var/obj/structure/loft/P in T)
		if (istype(P, kind) && P.storey == storey)
			return P
	return null

/datum/storey_migration_probe/proc/verify()
	var/seen_pending = FALSE
	while (TRUE)
		if (persistence_startup_recovery_status == "pending")
			seen_pending = TRUE
		else if (seen_pending || persistence_startup_recovery_status == "unresolved")
			break
		sleep(10)
	check(isnull(persistence_startup_recovery_status), "the migrated save restored ([persistence_startup_recovery_status])")
	var/list/levels = storey_migration_levels()
	result["levels"] = levels
	var/left = 0
	var/decks = 0
	for (var/key in levels)
		var/z = text2num(key)
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			for (var/atom/movable/AM in T)
				if (istype(AM, /obj/covers/airship_deck))
					decks++
				else if (!storey_migration_ignored(AM))
					left++
					world.log << "left on [z]: [AM.type] at [T.x],[T.y]"
			TICK_CHECK
	check(!left, "nothing but the airship is left on the upper levels ([left])")
	check(decks == 1, "the flying airship's deck stayed up ([decks])")
	var/turf/A = cell(1)
	var/obj/structure/loft/room = piece(A, /obj/structure/loft/built, 1)
	check(room && !istype(room, /obj/structure/loft/built/roof_top), "the roofed room is a loft floor on storey 1")
	check(piece(A, /obj/structure/loft/built/roof_top, 2), "the top of its roof is a rooftop on storey 2")
	var/obj/roof/R = locate(/obj/roof) in A
	check(R && !R.building_pair_id, "the room keeps one unpaired roof")
	var/roofs = 0
	for (var/obj/roof/other in A)
		roofs++
	check(roofs == 1, "one roof on the room's tile ([roofs])")
	var/obj/structure/table/wood/table = locate() in A
	check(table && table.storey_fitting == 1, "the table is a fitting of storey 1")
	var/obj/machinery/washing_machine/washer = locate() in A
	check(washer && washer.storey_fitting == 1 && storey_of(washer) == 1 && washer.invisibility == storey_hide_level(1), "the washing machine is carried up as a fitting of storey 1 ([washer ? "fitting [washer.storey_fitting], storey [storey_of(washer)], invisibility [washer.invisibility], layer [washer.layer]" : "missing"])")
	var/obj/item/weapon/material/shovel/S = locate() in A
	check(S && S.loft_item && storey_of(S) == 1, "the item lies on storey 1")
	var/turf/B = cell(2)
	check(piece(B, /obj/structure/loft/wall/built/stone, 1), "the brick wall is a stone loft wall on storey 1")
	check(piece(B, /obj/structure/loft/built, 1), "the wall stands on a floor")
	var/turf/C = cell(3)
	check(piece(C, /obj/structure/loft/built/roof_top, 1), "the bare roof top is a rooftop on storey 1")
	var/mob/living/human/H = locate() in C
	check(H && storey_of(H) == 1, "the body is on the rooftop ([H ? storey_of(H) : "missing"])")
	var/turf/D = cell(4)
	var/obj/structure/loft_stairs/upper_ladder/L = locate() in D
	check(L && L.from_storey == 0 && L.storey == 1, "the ladder climbs from the ground to storey 1")
	check(!(locate(/obj/structure/multiz) in D), "the old ladder is gone")
	var/turf/E = cell(5)
	check(locate(/obj/roof) in E, "the roof came down onto the tile that had none")
	check(piece(E, /obj/structure/loft/built, 1), "the floor under that roof is a loft floor")
	var/turf/X = cell(7)
	var/obj/structure/loft_stairs/built/flight = locate() in X
	check(flight && flight.from_storey == 0 && flight.storey == 1 && flight.dir == EAST, "the stairs climb east from the ground to storey 1")
	check(!stairs_in(X), "the old stairs are gone")
	check(flight && piece(flight.top_turf(), /obj/structure/loft/built/roof_top, 1), "a rooftop is at the top of the stairs")

/datum/storey_migration_probe/proc/drive(mode)
	var/failure
	try
		while (!(ticker && processScheduler && processes && config && ticker.current_state >= GAME_STATE_PREGAME))
			sleep(10)
		config.webhook_can_fire = FALSE
		world.visibility = 0
		if (mode == "seed")
			if (ticker.current_state < GAME_STATE_PLAYING)
				ticker.admin_started = TRUE
				if (ticker.pregame_timeleft > 1)
					ticker.pregame_timeleft = 1
			seed()
		else
			verify()
		result["map"] = map.ID
	catch (var/exception/e)
		failure = "[e] at [e.file]:[e.line]"
	result["passed"] = !failure && !failures.len
	result["failure"] = failure
	result["checks"] = checks
	result["failed_checks"] = failures
	fdel("result.json")
	text2file(json_encode(result), "result.json")
	sleep(5)
	del(world)
