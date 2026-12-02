// Native probe for intentional wall dismantling and refunds.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/dismantle_refunds/wall_probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/wall_refund_probe/New()
	return
var/wall_probe_failures = 0
var/wall_probe_runtime_error = FALSE
/proc/wall_probe_check(condition, label)
	if (!condition)
		wall_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	wall_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		build_research_tree()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/wall_refund_probe
		map.ordinal_age = 8
		Master.start_timer_loop()
		wall_probe_checks()
	catch(var/exception/e)
		wall_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = wall_probe_failures, "runtime_error" = wall_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/wall_probe_hold(mob/living/human/U, obj/item/I)
	if (U.l_hand)
		U.l_hand.loc = null
	I.loc = U
	U.hand = TRUE
	U.l_hand = I

/proc/wall_probe_tool(flag)
	for (var/path in typesof(/obj/item))
		var/obj/item/I = path
		if (initial(I.tool_flags) & flag)
			return new path
	return null


/proc/wall_probe_count_material(turf/T, path)
	. = 0
	for (var/obj/item/I in T)
		if (istype(I, path) && !QDELETED(I))
			. += I.loose_pile_max || istype(I, /obj/item/stack) ? I.amount : 1

/proc/wall_probe_checks()
	var/wood = /obj/item/stack/material/wood
	var/adjustable = /obj/covers/wood_wall/adjustable
	craftlist_lists = list("global" = list(
		list("/material/wood/", "wood wall", "[adjustable]", "7", "130", "1", "1", "construction", "35", "0", "0", "8", "null")))
	var/turf/center = locate(10, 10, 1)
	var/mob/living/human/U = new(center)
	U.canmove = TRUE
	U.stat = CONSCIOUS
	U.a_intent = I_HELP
	U.stats = list("strength" = list(100, 100), "crafting" = list(220, 220))
	var/obj/covers/wood_wall/adjustable/N = new(get_step(center, NORTH))
	var/obj/covers/wood_wall/adjustable/S = new(get_step(center, SOUTH))
	var/obj/covers/wood_wall/adjustable/E = new(get_step(center, EAST))
	var/obj/covers/wood_wall/adjustable/W = new(get_step(center, WEST))
	var/obj/covers/wood_wall/adjustable/corner = new(get_step(center, NORTHEAST))
	var/obj/item/stack/material/wood/stock = new(U, 20, FALSE)
	wall_probe_hold(U, stock)
	var/datum/stack_recipe/R = new("wood wall", adjustable, 7, 1, 1, 0, TRUE, TRUE)
	stock.produce_recipe(R, 1, U)
	var/obj/covers/wood_wall/adjustable/C = locate() in center
	wall_probe_check(C && stock.amount == 13, "the normal craft consumes exactly seven logs for a wood wall ([stock.amount] remaining, [C])")
	wall_probe_check(C?.icon_state == "woodwall15" && N.icon_state == "woodwall6" && S.icon_state == "woodwall1" && E.icon_state == "woodwall9" && W.icon_state == "woodwall4" && corner.icon_state == "woodwall10", "placement joins all four arms and the corner ([C?.icon_state], [N.icon_state], [S.icon_state], [E.icon_state], [W.icon_state], [corner.icon_state])")
	if (!C)
		return
	var/obj/item/hammer = wall_probe_tool(TOOL_HAMMER)
	wall_probe_hold(U, hammer)
	U.forceMove(get_step(center, SOUTHWEST))
	spawn(3)
		U.forceMove(get_step(center, SOUTHEAST))
	C.attackby(hammer, U)
	wall_probe_check(!QDELETED(C) && N.icon_state == "woodwall6" && !wall_probe_count_material(center, wood), "moving the builder cancels the real hammer action without changing joins or refunding")
	var/mob/living/human/assistant = new(get_step(center, SOUTHWEST))
	assistant.canmove = TRUE
	assistant.stat = CONSCIOUS
	assistant.a_intent = I_HELP
	assistant.stats = list("strength" = list(100, 100))
	var/obj/item/second_hammer = wall_probe_tool(TOOL_HAMMER)
	wall_probe_hold(assistant, second_hammer)
	spawn(3)
		if (!QDELETED(C))
			C.attackby(second_hammer, assistant)
	C.attackby(hammer, U)
	sleep(8)
	wall_probe_check(QDELETED(C), "using the held hammer on help intent takes the wall down")
	wall_probe_check(N.icon_state == "woodwall4" && S.icon_state == "woodwall0" && E.icon_state == "woodwall1" && W.icon_state == "woodwall0" && corner.icon_state == "woodwall10", "surviving wall sprites immediately drop only the removed join ([N.icon_state], [S.icon_state], [E.icon_state], [W.icon_state], [corner.icon_state])")
	wall_probe_check(wall_probe_count_material(center, wood) == 7, "intentional dismantle returns all seven original logs ([wall_probe_count_material(center, wood)])")
	for (var/obj/item/stack/refund in center)
		qdel(refund)
	var/obj/covers/wood_wall/adjustable/legacy = new(center)
	legacy.attackby(hammer, U)
	wall_probe_check(QDELETED(legacy) && wall_probe_count_material(center, wood) == 4, "a legacy wall uses the existing capped salvage")
	for (var/obj/item/stack/refund in center)
		qdel(refund)
	var/obj/covers/wood_wall/adjustable/broken = new(center)
	broken.wall_record_material(wood, 7)
	broken.health = 0
	broken.try_destroy()
	wall_probe_check(QDELETED(broken) && !wall_probe_count_material(center, wood), "destructive damage yields no construction refund ([wall_probe_count_material(center, wood)])")

	wall_probe_straw(U, hammer)
	wall_probe_cement(U, hammer)
	wall_probe_quarried_stone(U, hammer)
	wall_probe_shared_window_join(U, hammer)
	wall_probe_unrelated_channel(U, hammer)

/proc/wall_probe_straw(mob/living/human/U, obj/item/hammer)
	var/turf/site = locate(7, 7, 1)
	U.forceMove(site)
	var/obj/item/stack/material/wood/L = new(U, 1, FALSE)
	wall_probe_hold(U, L)
	var/obj/item/stack/material/straw/S = new(site, 4, FALSE)
	var/datum/stack_recipe/R = new("straw wall", /obj/covers/straw_wall, 1, 1, 1, 0, TRUE, TRUE)
	L.produce_recipe(R, 1, U)
	var/obj/covers/straw_wall/wall = locate() in site
	wall_probe_check(wall && QDELETED(L) && QDELETED(S), "a straw wall consumed the last log and four actual straw items through the craft menu")
	if (!wall)
		return
	var/savefile/F = new("wall-refund.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, wall, 1)
	qdel(wall)
	wall_probe_check(!wall_probe_count_material(site, /obj/item/stack/material/wood) && !wall_probe_count_material(site, /obj/item/stack/material/straw), "removing an instance for reload creates no salvage")
	map_storage.clear_bookkeeping()
	wall = map_storage.Load_Entry(F, ref, starting_loc = site)
	wall_probe_check(istype(wall) && wall.wall_build_materials["[/obj/item/stack/material/wood]"] == 1 && wall.wall_build_materials["[/obj/item/stack/material/straw]"] == 4, "the production saver and loader preserve both paid materials")
	if (!wall)
		return
	wall.after_load()
	U.forceMove(get_step(site, SOUTH))
	wall_probe_hold(U, hammer)
	wall.attackby(hammer, U)
	wall_probe_check(QDELETED(wall) && wall_probe_count_material(site, /obj/item/stack/material/wood) == 1 && wall_probe_count_material(site, /obj/item/stack/material/straw) == 4 && !wall_probe_count_material(site, /obj/item/stack/hay), "dismantling a reloaded straw wall returns the actual wood and straw with exact counts")

/proc/wall_probe_cement(mob/living/human/U, obj/item/hammer)
	var/turf/site = locate(4, 4, 1)
	U.forceMove(site)
	var/obj/item/weapon/clay/advclaybricks/fired/cement/pile = new(U)
	pile.amount = 3
	pile.loose_pile_update()
	wall_probe_hold(U, pile)
	pile.attack_self(U)
	var/obj/covers/cement_wall/incomplete/foundation = locate() in site
	wall_probe_check(foundation && pile.amount == 2, "using a cement-brick pile lays a foundation and takes one brick")
	if (!foundation)
		return
	foundation.attackby(pile, U)
	var/obj/covers/cement_wall/wall = locate() in site
	wall_probe_check(QDELETED(foundation) && wall && pile.amount == 1, "the next brick finishes cement without consuming the remaining pile")
	if (!wall)
		return
	U.forceMove(get_step(site, SOUTH))
	wall_probe_hold(U, hammer)
	wall.attackby(hammer, U)
	wall_probe_check(QDELETED(wall) && wall_probe_count_material(site, /obj/item/weapon/clay/advclaybricks/fired/cement) == 2, "hammer dismantling returns the two physical bricks used in a staged wall")

/proc/wall_probe_quarried_stone(mob/living/human/U, obj/item/hammer)
	var/turf/site = locate(14, 14, 1)
	U.forceMove(site)
	var/obj/item/stack/material/stone/quarried/S = new(U, 9, FALSE)
	wall_probe_hold(U, S)
	var/datum/stack_recipe/R = new("stone block wall", /obj/covers/stone_wall/classic, 8, 1, 1, 0, TRUE, TRUE)
	S.produce_recipe(R, 1, U)
	var/obj/covers/stone_wall/classic/wall = locate() in site
	wall_probe_check(wall && S.amount == 1, "eight quarried stone blocks pay for the normal stone-block recipe")
	if (!wall)
		return
	U.forceMove(get_step(site, SOUTH))
	wall_probe_hold(U, hammer)
	wall.attackby(hammer, U)
	wall_probe_check(QDELETED(wall) && wall_probe_count_material(site, /obj/item/stack/material/stone/quarried) == 8 && wall_probe_count_material(site, /obj/item/stack/material/stone) == 8, "the refund preserves quarried stone instead of creating fresh ore-bearing stone")

/proc/wall_probe_unrelated_channel(mob/living/human/U, obj/item/hammer)
	var/turf/site = locate(17, 6, 1)
	var/turf/floor/channel = get_step(site, NORTH)
	var/turf/floor/water_source = get_step(channel, NORTH)
	channel.irrigate("empty")
	water_source.irrigate("empty")
	water_source.flooded = TRUE
	var/obj/covers/wood_wall/adjustable/wall = new(site)
	U.forceMove(get_step(site, SOUTH))
	wall_probe_hold(U, hammer)
	var/started_dry = !channel.flooded
	wall.attackby(hammer, U)
	wall_probe_check(started_dry && QDELETED(wall) && !channel.flooded, "a neighboring wall dismantle does not trigger irrigation propagation")

/proc/wall_probe_shared_window_join(mob/living/human/U, obj/item/hammer)
	var/turf/site = locate(17, 14, 1)
	var/obj/covers/wood_wall/abashiri/wall = new(site)
	var/obj/structure/window_frame/abashiri/window = new(get_step(site, NORTH))
	var/starts_joined = window.icon_state == "abashiri[SOUTH]"
	U.forceMove(get_step(site, SOUTH))
	wall_probe_hold(U, hammer)
	wall.attackby(hammer, U)
	wall_probe_check(starts_joined && QDELETED(wall) && window.icon_state == "abashiri0", "a surviving matching window drops its join to the removed cover")
