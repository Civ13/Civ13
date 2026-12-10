// Native probe for cave warnings, mining, and buttress dismantling.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 2
	turf = /turf/floor/dirt
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/mine_brace_probe/New()
	return
var/mine_brace_probe_failures = 0
var/mine_brace_probe_runtime_error = FALSE
/proc/mine_brace_probe_check(condition, label)
	if (!condition)
		mine_brace_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	mine_brace_probe_runtime_error = TRUE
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
		map = new /obj/map_metadata/mine_brace_probe
		map.ordinal_age = 8
		load_recipes()
		Master.start_timer_loop()
		mine_brace_probe_checks()
	catch(var/exception/e)
		mine_brace_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = mine_brace_probe_failures, "runtime_error" = mine_brace_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/mine_brace_probe_hold(mob/living/human/U, obj/item/I)
	if (U.l_hand)
		U.l_hand.loc = null
	I.loc = U
	U.hand = TRUE
	U.l_hand = I


/proc/mine_brace_probe_checks()
	var/turf/site = locate(8, 7, 1)
	var/turf/floor/dirt/underground/face = new /turf/floor/dirt/underground(locate(8, 9, 1))
	var/obj/covers/stone_wall/wall = new(locate(8, 6, 1))
	var/mob/living/human/builder = new(site)
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.a_intent = I_HELP
	builder.stats["crafting"] = list(220, 220)
	var/datum/agent_character/reader = new
	reader.body = builder
	agent_characters[builder] = reader
	var/area/cave = get_area(face)
	mine_brace_probe_check(cave?.location == AREA_INSIDE && face.density && face.is_mineable, "target is mineable indoor rock")
	mine_brace_probe_check(!face.mine_supported() && mine_brace_probe_warns(face, reader), "bare rock face warns of collapse")
	var/turf/floor/dirt/underground/other_face = new /turf/floor/dirt/underground(locate(8, 9, 2))
	var/turf/floor/dirt/underground/far_face = new /turf/floor/dirt/underground(locate(8, 10, 1))
	var/turf/outdoor_face = new /turf/floor/dirt/underground(locate(14, 14, 1))
	var/area/caribbean/sky = new
	sky.location = AREA_OUTSIDE
	ChangeArea(outdoor_face, sky)
	mine_brace_probe_check(!mine_brace_probe_warns(outdoor_face, reader) && !mine_brace_probe_warns(site, reader), "outdoor rock and ordinary floor give no warning")
	var/obj/structure/mine_support/known_support = new(site)
	mine_brace_probe_check(face.mine_supported() && !mine_brace_probe_warns(face, reader), "the existing timber support still protects the same footprint")
	qdel(known_support)
	sleep(3)
	var/obj/item/stack/material/stone/stock = new(null, 10, FALSE)
	mine_brace_probe_hold(builder, stock)
	builder.civilization = "brace_probe"
	map.ensure_node_entry(builder.civilization, "stone_masonry")[RNODE_ENTRY_STATUS] = RNODE_DONE
	agent_refresh_recipes(stock, builder)
	var/list/selected = agent_find_recipe(stock, "construction/buttress")
	var/datum/stack_recipe/recipe = selected?["recipe"]
	mine_brace_probe_check(recipe?.req_amount == 6, "found the configured six-stone buttress recipe")
	if (!recipe)
		return
	builder.set_dir(SOUTH)
	stock.produce_recipe(recipe, 1, builder, recheck_source = TRUE)
	var/obj/structure/building_brace/brace = locate() in site
	mine_brace_probe_check(brace && stock.amount == 4 && brace.building_brace_wall() == wall, "the paid, finished buttress serves the masonry wall")
	if (!brace)
		return
	mine_brace_probe_check(face.mine_supported() && !mine_brace_probe_warns(face, reader), "the finished buttress supports the face and silences Examine")
	mine_brace_probe_check(mine_brace_probe_warns(far_face, reader) && mine_brace_probe_warns(other_face, reader), "three tiles away and on another level still warn")
	var/health_before = wall.health
	wall.health = 0
	mine_brace_probe_check(mine_brace_probe_warns(face, reader), "the brace of a ruined wall cannot support mining")
	wall.health = health_before
	wall.incomplete = TRUE
	mine_brace_probe_check(mine_brace_probe_warns(face, reader), "an unfinished wall cannot carry the load")
	wall.incomplete = FALSE
	health_before = brace.health
	brace.health = 0
	mine_brace_probe_check(mine_brace_probe_warns(face, reader), "a broken brace cannot carry the load")
	brace.health = health_before

	builder.forceMove(locate(9, 7, 1))
	var/obj/item/weapon/hammer/hammer = new
	var/obj/item/weapon/wrench/wrench = new
	mine_brace_probe_hold(builder, wrench)
	brace.attackby(wrench, builder)
	mine_brace_probe_check(!QDELETED(brace) && !mine_brace_probe_stone_count(site), "the wrong tool cannot dismantle or refund the brace")
	mine_brace_probe_hold(builder, hammer)
	spawn(3)
		builder.forceMove(locate(10, 7, 1))
	brace.attackby(hammer, builder)
	mine_brace_probe_check(!QDELETED(brace) && !mine_brace_probe_stone_count(site) && !mine_brace_probe_warns(face, reader), "an interrupted hammer action keeps the brace and its protection")
	builder.forceMove(locate(8, 8, 1))
	var/obj/item/weapon/material/pickaxe/steel/pick = new
	mine_brace_probe_hold(builder, pick)
	if (builder.next_move > world.time)
		sleep(builder.next_move - world.time + 1)
	face.attackby(pick, builder)
	var/turf/floor/dug = locate(8, 9, 1)
	mine_brace_probe_check(!dug.density, "regular pickaxe action opens the rock face")
	builder.forceMove(locate(9, 7, 1))
	sleep(55)
	dug = locate(8, 9, 1)
	mine_brace_probe_check(!dug.density && !istype(dug, /turf/floor/dirt/underground/empty), "finished buttress prevents the delayed collapse")
	mine_brace_probe_hold(builder, hammer)
	brace.attackby(hammer, builder)
	mine_brace_probe_check(QDELETED(brace) && mine_brace_probe_stone_count(site) == 1, "the free buttress dismantles into one stone")
	mine_brace_probe_check(!dug.mine_supported(), "successful removal immediately ends the mining support")
	var/turf/floor/dirt/underground/new_face = new /turf/floor/dirt/underground(locate(9, 9, 1))
	mine_brace_probe_check(mine_brace_probe_warns(new_face, reader), "the next face warns after the buttress is removed")
	var/obj/structure/building_brace/corbel/corbel = new(site)
	corbel.set_dir(SOUTH)
	mine_brace_probe_check(corbel.building_brace_wall() == wall && mine_brace_probe_warns(new_face, reader), "an attached corbel does not brace a mine")
	builder.forceMove(locate(9, 8, 1))
	mine_brace_probe_hold(builder, pick)
	new_face.attackby(pick, builder)
	builder.forceMove(locate(17, 6, 1))
	sleep(55)
	mine_brace_probe_check(istype(locate(9, 9, 1), /turf/floor/dirt/underground/empty), "a later mining action collapses after the brace comes down")

	var/turf/roof_brace_site = locate(16, 6, 1)
	var/obj/covers/stone_wall/roof_wall = new(locate(16, 8, 1))
	var/obj/structure/building_brace/flying/roof_brace = new(roof_brace_site)
	roof_brace.set_dir(NORTH)
	var/obj/roof/wood/roof = new(locate(18, 8, 1))
	mine_brace_probe_check(roof.is_supported() && building_load_held(roof_brace, get_turf(roof_wall), 4) == 1, "flying buttress alone keeps the overhanging roof up")
	mine_brace_probe_hold(builder, hammer)
	reader.messages.Cut()
	roof_brace.attackby(hammer, builder)
	mine_brace_probe_check(!QDELETED(roof_brace) && roof.is_supported() && !mine_brace_probe_stone_count(roof_brace_site) && mine_brace_probe_message(reader, "holding up the roof"), "hammer refuses a roof-bearing buttress")
	agent_characters -= builder

/proc/mine_brace_probe_warns(atom/target, datum/agent_character/reader)
	reader.messages.Cut()
	target.examine(reader.body)
	return mine_brace_probe_message(reader, "It looks unstable!")

/proc/mine_brace_probe_message(datum/agent_character/reader, text)
	for (var/list/message in reader.messages)
		if (findtext(message["text"], text))
			return TRUE
	return FALSE

/proc/mine_brace_probe_stone_count(turf/site)
	. = 0
	for (var/obj/item/stack/material/stone/stock in site)
		if (!QDELETED(stock))
			. += stock.amount
