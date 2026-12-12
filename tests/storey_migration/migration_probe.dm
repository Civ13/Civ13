// Seed and check for tests/storey_migration/migration.py. Inert unless the
// world runs with -params storey_probe=seed or storey_probe=verify, so the same
// build also runs the migration (migrate_storeys=1) and the outside validator
// (validate_save=1) unchanged. Test-only; never part of civ13.dme.
//
// seed    a fresh world with its standing upper level builds, on the levels over
//         the surface: a roofed room (floor, roof, a table and an item, with the
//         top of its roof walkable a level higher), a brick wall, a rooftop with a
//         body on it, a ladder up from the surface, a floor whose surface tile has
//         no roof, a commissioned airship flying there with planks on her
//         deck, and a loose aircraft frame; then it saves.
// verify  the migrated save: all of it is on storeys of the surface, the
//         airship flies in the sky storey of the surface with her planks
//         aboard, the frame is on the ground, and the upper levels are empty.
var/global/datum/storey_migration_probe/storey_migration_probe = new

/datum/storey_migration_probe
	var/list/result = list()
	var/list/checks = list()
	var/list/failures = list()

/datum/storey_migration_probe/New()
	var/mode = islist(world.params) ? world.params["storey_probe"] : null
	if (mode == "seed" || mode == "verify" || mode == "drop_seed" || mode == "drop_verify" || mode == "cave_seed" || mode == "cave_verify")
		spawn(10)
			drive(mode)
	// Every land now goes up in storeys. The seeds stand in for a save made
	// before that, so they run the desert as a map that still builds upper levels.
	if (mode == "seed" || mode == "drop_seed")
		spawn(0)
			while (!map)
				sleep(1)
			map.storeys_replace_levels = FALSE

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
	for (var/i = 1 to 9)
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
	// 6: an airship flying there: a 2x2 deck, a gas cell, a helm and planks on deck.
	var/turf/V = used[6]
	for (var/dx = 0 to 1)
		for (var/dy = 0 to 1)
			new /obj/covers/airship_deck(locate(V.x + dx, V.y + dy, z1))
	new /obj/structure/airship_gas_cell(locate(V.x + 1, V.y, z1))
	var/obj/structure/airship_helm/helm = new(up(V, z1))
	helm.dir = EAST
	var/problem = helm.commission("storey seed airship", EAST)
	if (problem)
		throw EXCEPTION("Seed airship not commissioned: [problem]")
	var/obj/item/stack/material/woodplank/planks = new(locate(V.x, V.y + 1, z1))
	planks.name = "storey seed planks"
	// 8: a loose aircraft frame with no aircraft, on the open air.
	var/turf/W = used[8]
	var/obj/structure/vehicleparts/frame/car/aircraft/nose/right/frame = new(up(W, z1))
	frame.name = "storey seed frame"
	// 9: planks on a tile the moves skip (a vehicle's tile), with no vehicle left to carry them.
	var/turf/K = up(used[9], z1)
	K = K.ChangeTurf(/turf/floor/plating/carrier_deck)
	var/obj/item/stack/material/woodplank/lost = new(K)
	lost.name = "storey seed lost planks"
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
	for (var/key in levels)
		var/z = text2num(key)
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			for (var/atom/movable/AM in T)
				if (!storey_migration_ignored(AM))
					left++
					world.log << "left on [z]: [AM.type] at [T.x],[T.y]"
			TICK_CHECK
	check(!left, "nothing is left on the upper levels ([left])")
	var/surface = building_base_maxz()
	var/turf/V = cell(6)
	var/obj/structure/airship_helm/helm = locate() in V
	var/datum/craft/air/ship = helm ? helm.craft : null
	var/datum/craft_body/built/air/hull = ship ? ship.body : null
	check(hull && ship.in_sky_storey() && hull.z == surface, "the airship flies in the sky storey of the surface ([hull ? "z [hull.z], sky [ship.in_sky_storey()]" : "no craft"])")
	check(locate(/obj/covers/airship_deck) in locate(V.x + 1, V.y + 1, surface), "her deck came down with her")
	var/obj/item/stack/material/woodplank/planks = locate() in locate(V.x, V.y + 1, surface)
	check(planks && ship && planks.aloft_in == ship, "the planks on her deck are aboard her ([planks ? "aloft_in [planks.aloft_in]" : "missing"])")
	var/obj/structure/vehicleparts/frame/frame = locate() in cell(8)
	check(frame && frame.name == "storey seed frame" && !frame.aloft_in, "the loose aircraft frame is on the ground")
	var/obj/item/stack/material/woodplank/lost = locate() in cell(9)
	check(lost && lost.name == "storey seed lost planks", "planks left on a skipped tile came down to the surface")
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

// drop_seed  a fresh world with two upper levels and two dug cave levels over
//            them (as on Gaia: z 3 and 4 open air, z 5 and 6 caves): a roofed
//            room up there, and in the caves formed rock, a shovel, a ruin map marking its X down there and a ladder up to the first
//            cave; then it saves.
// drop_verify the save after drop_upper_levels=1: no upper level is left, the
//            caves are z 3 and 4 with all of it, the room is a storey.
/datum/storey_migration_probe/proc/drop_seed()
	while (ticker.current_state != GAME_STATE_PLAYING)
		sleep(10)
	for (var/i = 1 to 120)
		if (building_standing_present())
			break
		sleep(10)
	var/list/levels = storey_migration_levels()
	if (levels.len < 1)
		throw EXCEPTION("No standing upper level")
	if (levels.len < 2 && !building_allocate_level(world.maxz + 1))
		throw EXCEPTION("No second upper level: [world_z_budget.last_error]")
	var/surface = building_base_maxz()
	var/z1 = text2num(storey_migration_levels()[1])
	if (!underground_create(2) || !underground_create(3))
		throw EXCEPTION("No deep caves: [world_z_budget.last_error]")
	var/deep2 = underground_z_at(2)
	var/deep3 = underground_z_at(3)
	result["seed_levels"] = list("upper" = storey_migration_levels(), "caves" = underground_levels(), "maxz" = world.maxz)
	var/turf/A = open_cell(surface, list())
	if (!A)
		throw EXCEPTION("No open cell")
	result["cells"] = list("[A.x],[A.y]")
	new /obj/structure/roof_support/admin(A)
	var/obj/roof/R = new /obj/roof/wood(A)
	var/obj/covers/repairedfloor/F = new(up(A, z1))
	building_link(R, F)
	new /obj/structure/roof_support/admin(up(A, z1))
	// The caves: a 3 x 3 opening around (100, 100) on depth 2, one cell on depth 3.
	var/list/formed = list()
	for (var/turf/T in block(locate(99, 99, deep2), locate(101, 101, deep2)))
		var/turf/W = dug_underground_form(T)
		formed["[W.x],[W.y]"] = "[W.type]"
	var/turf/W3 = dug_underground_form(locate(100, 100, deep3))
	formed["deep3"] = "[W3.type]"
	result["formed"] = formed
	var/turf/C = locate(100, 100, deep2)
	if (C.density)
		C = C.ChangeTurf(/turf/floor/dirt)
	var/obj/item/weapon/material/shovel/S = new(C)
	S.name = "drop seed shovel"
	var/obj/item/sea_treasure_map/ruin/M = new(C)
	M.name = "drop seed map"
	M.mark_x = C.x
	M.mark_y = C.y
	M.mark_z = deep2
	var/obj/structure/multiz/ladder/up/foot = new(C)
	var/obj/structure/multiz/ladder/head = new(locate(C.x, C.y, 1))
	foot.target = head
	head.target = foot
	var/turf/D3 = locate(100, 100, deep3)
	if (D3.density)
		D3 = D3.ChangeTurf(/turf/floor/dirt)
	var/obj/item/weapon/material/shovel/S3 = new(D3)
	S3.name = "drop seed deep shovel"
	result["cave_cell"] = list("turf" = "[C.type]", "deep3" = "[D3.type]")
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

/datum/storey_migration_probe/proc/drop_verify()
	var/seen_pending = FALSE
	while (TRUE)
		if (persistence_startup_recovery_status == "pending")
			seen_pending = TRUE
		else if (seen_pending || persistence_startup_recovery_status == "unresolved")
			break
		sleep(10)
	check(isnull(persistence_startup_recovery_status), "the save without upper levels restored ([persistence_startup_recovery_status])")
	// Long enough for a standing level to have been added, which must not happen.
	sleep(100)
	result["maxz"] = world.maxz
	result["caves"] = underground_levels()
	check(world.maxz == 4, "the world has 4 levels: cave, surface and the two deep caves ([world.maxz])")
	check(!length(storey_migration_levels()), "no upper level is left ([json_encode(storey_migration_levels())])")
	var/list/caves = underground_levels()
	check(caves.len == 3 && caves[1] == 1 && caves[2] == 3 && caves[3] == 4, "the deep caves are z 3 and 4, in depth order ([json_encode(caves)])")
	check(istype(locate(1, 1, 3), /turf/wall/rockwall/bedrock) && istype(locate(1, 1, 4), /turf/wall/rockwall/bedrock), "both deep caves keep their bedrock marker")
	var/turf/C = locate(100, 100, 3)
	var/obj/item/weapon/material/shovel/S = locate() in C
	check(S && S.name == "drop seed shovel", "the shovel is in the cave at depth 2, now z 3")
	var/obj/item/sea_treasure_map/ruin/M = locate() in C
	check(M && M.mark_z == 3, "the ruin map's X follows its cave ([M ? M.mark_z : "missing"])")
	var/obj/structure/multiz/ladder/up/foot = locate() in C
	var/obj/structure/multiz/ladder/head = locate(/obj/structure/multiz/ladder) in locate(100, 100, 1)
	check(foot && head && foot.target == head && head.target == foot, "the ladder from the first cave still reaches the cave below")
	check(istype(C.loc, /area/caribbean/void/caves), "the cave cell is in the caves zone ([C.loc.type])")
	check(!C.density, "the opened cave cell is still open ([C.type])")
	var/turf/D3 = locate(100, 100, 4)
	var/obj/item/weapon/material/shovel/S3 = locate() in D3
	check(S3 && S3.name == "drop seed deep shovel", "the deeper cave's shovel is on z 4")
	check(dug_underground_unformed(locate(world.maxx - 5, world.maxy - 5, 3)), "rock nobody reached stays unformed")
	var/list/xy = splittext(splittext(world.params["cells"], "_")[1], ",")
	var/turf/A = locate(text2num(xy[1]), text2num(xy[2]), building_base_maxz())
	var/obj/structure/loft/room = piece(A, /obj/structure/loft/built, 1)
	check(room, "the room upstairs is a loft floor on storey 1")

// cave_seed  a fresh world with its compiled cave (z 1) and a deeper cave
//            added over it: under one open surface tile a cell is opened on
//            each, with a shovel on the first and a shovel and a ruin map
//            marking its X on the deeper one, and a ladder down from the
//            surface; then it saves. tests/storey_migration/underground_drop.py
//            then runs migrate_caves=1 and drop_underground_levels=1 on it.
// cave_verify the save after both: the world is the surface alone (z 1 is
//            unformed rock nothing reaches), the caves are retired and stay
//            so (no cave level comes back, digging down finds only bedrock),
//            the shovels lie on rock storeys -3 and -9 of the tile, and the
//            ruin map's X points at the surface.
/datum/storey_migration_probe/proc/cave_seed()
	while (ticker.current_state != GAME_STATE_PLAYING)
		sleep(10)
	var/surface = underground_surface_z()
	var/list/caves = underground_levels()
	if (!caves.len || caves[1] != 1 || surface != 2)
		throw EXCEPTION("Expected the compiled cave under a z 2 surface: [json_encode(caves)], surface [surface]")
	if (!underground_create(2))
		throw EXCEPTION("No deeper cave: [world_z_budget.last_error]")
	var/deep = underground_z_at(2)
	result["seed_levels"] = list("caves" = underground_levels(), "maxz" = world.maxz, "surface" = surface)
	var/turf/A = open_cell(surface, list())
	if (!A)
		throw EXCEPTION("No open cell")
	result["cells"] = list("[A.x],[A.y]")
	var/turf/C = dug_underground_form(locate(A.x, A.y, 1))
	if (C.density)
		C = C.ChangeTurf(/turf/floor/dirt)
	var/obj/item/weapon/material/shovel/S = new(C)
	S.name = "cave seed shovel"
	var/obj/structure/multiz/ladder/head = new(A)
	var/obj/structure/multiz/ladder/up/foot = new(C)
	head.target = foot
	foot.target = head
	var/turf/D = dug_underground_form(locate(A.x, A.y, deep))
	if (D.density)
		D = D.ChangeTurf(/turf/floor/dirt)
	var/obj/item/weapon/material/shovel/S2 = new(D)
	S2.name = "cave seed deep shovel"
	var/obj/item/sea_treasure_map/ruin/M = new(D)
	M.name = "cave seed map"
	M.mark_x = D.x
	M.mark_y = D.y
	M.mark_z = deep
	// Copper on both caves and on the ground over them: three piles of one tile once moved.
	var/obj/item/stack/ore/copper/P1 = new(C, 15, FALSE)
	P1.amount = 15
	var/obj/item/stack/ore/copper/P2 = new(D, 22, FALSE)
	P2.amount = 22
	var/obj/item/stack/ore/copper/P0 = new(A, 9, FALSE)
	P0.amount = 9
	// A cave room under a rock wall of the land above can't move; its anvil goes to a gallery near it.
	var/turf/B = locate(A.x + 1, A.y, surface)
	B.ChangeTurf(/turf/wall/rockwall)
	var/turf/E = dug_underground_form(locate(B.x, B.y, 1))
	if (E.density)
		E = E.ChangeTurf(/turf/floor/dirt)
	var/obj/structure/anvil/V = new(E)
	V.name = "cave seed anvil"
	result["cave_cells"] = list("first" = "[C.type]", "deep" = "[D.type]", "deep_z" = deep, "walled" = "[E.type]")
	var/saved = FALSE
	for (var/attempt = 1 to 60)
		saved = ticker.savemap()
		if (saved || !findtext("[map_storage.last_error]", "transitioning"))
			break
		sleep(20)
	if (!saved)
		throw EXCEPTION("Seed save failed: [map_storage.last_error]")

/datum/storey_migration_probe/proc/cave_verify()
	var/seen_pending = FALSE
	while (TRUE)
		if (persistence_startup_recovery_status == "pending")
			seen_pending = TRUE
		else if (seen_pending || persistence_startup_recovery_status == "unresolved")
			break
		sleep(10)
	check(isnull(persistence_startup_recovery_status), "the save without cave levels restored ([persistence_startup_recovery_status])")
	// Long enough for the boot to have added a cave level, which must not happen.
	sleep(100)
	result["maxz"] = world.maxz
	result["caves"] = underground_levels()
	result["column"] = multiz_column()
	check(underground_caves_retired, "the restored world knows its caves are retired")
	check(locate(/obj/caves_retired_marker) in locate(1, 1, 2), "the marker is on the surface corner")
	check(!length(underground_levels()), "no level is underground ([json_encode(underground_levels())])")
	check(world.maxz == building_base_maxz() + length(storey_migration_levels()), "only the compiled levels and upper levels are left ([world.maxz])")
	check(!(1 in multiz_column()) && underground_surface_z() == 2, "the compiled cave left the column; the surface is z 2 ([json_encode(multiz_column())])")
	check(!multiz_level_below(2), "nothing lies below the surface")
	check(underground_dig_error(1) && !underground_create(1) && world.maxz == result["maxz"], "digging down makes no new cave level")
	var/list/xy = splittext(splittext(world.params["cells"], "_")[1], ",")
	var/x = text2num(xy[1])
	var/y = text2num(xy[2])
	var/turf/old = locate(x, y, 1)
	check(istype(old, /turf/sky/building/unformed), "the opened cell on z 1 is unformed rock again ([old.type])")
	var/turf/A = locate(x, y, 2)
	var/obj/item/weapon/material/shovel/S
	var/obj/item/weapon/material/shovel/S2
	for (var/obj/item/weapon/material/shovel/found in A)
		if (found.name == "cave seed shovel")
			S = found
		else if (found.name == "cave seed deep shovel")
			S2 = found
	check(S && storey_of(S) == -3, "the first cave's shovel lies on storey -3 ([S ? storey_of(S) : "missing"])")
	check(S2 && storey_of(S2) == -9, "the deeper cave's shovel lies on storey -9 ([S2 ? storey_of(S2) : "missing"])")
	var/list/copper = list()
	for (var/obj/item/stack/ore/copper/P in A)
		copper["[storey_of(P)]"] = (copper["[storey_of(P)]"] || 0) + P.amount
	result["copper"] = copper
	check(copper["-3"] == 15 && copper["-9"] == 22 && copper["0"] == 9, "each copper pile keeps its storey and amount ([json_encode(copper)])")
	var/obj/structure/anvil/V
	for (var/obj/structure/anvil/found in world)
		if (found.name == "cave seed anvil")
			V = found
	check(V && V.z == 2 && storey_of(V) == -3, "the anvil from under the rock wall stands in a gallery of storey -3 ([V ? "[V.x],[V.y],[V.z] storey [storey_of(V)]" : "missing"])")
	var/obj/item/sea_treasure_map/ruin/M = locate() in A
	check(M && M.mark_z == 2, "the ruin map's X points at the surface ([M ? M.mark_z : "missing"])")
	check(sea_storey_diving_on(), "diving is on the storeys")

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
		else if (mode == "drop_seed")
			if (ticker.current_state < GAME_STATE_PLAYING)
				ticker.admin_started = TRUE
				if (ticker.pregame_timeleft > 1)
					ticker.pregame_timeleft = 1
			drop_seed()
		else if (mode == "drop_verify")
			drop_verify()
		else if (mode == "cave_seed")
			if (ticker.current_state < GAME_STATE_PLAYING)
				ticker.admin_started = TRUE
				if (ticker.pregame_timeleft > 1)
					ticker.pregame_timeleft = 1
			cave_seed()
		else if (mode == "cave_verify")
			cave_verify()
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
