// Isolated regression for drilling ordinary gemstone stacks into jewel bearings.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/jewel_bearing_probe/New()
	return

/obj/map_metadata/jewel_bearing_probe/is_node_done(faction, node_id)
	return TRUE

/obj/map_metadata/jewel_bearing_probe/book_research_enabled()
	return FALSE

/obj/map_metadata/jewel_bearing_probe/recipe_knowledge_enabled()
	return FALSE

/mob/living/human/jewel_bearing_probe/New()
	icon_update = FALSE
	hand = FALSE

var/jewel_check_count = 0
var/jewel_failure_count = 0
var/jewel_runtime_error = FALSE

/proc/jewel_check(ok, label)
	jewel_check_count++
	if (!ok)
		jewel_failure_count++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	jewel_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		map = new /obj/map_metadata/jewel_bearing_probe
		build_research_tree()
		jewel_check_drilling()
	catch(var/exception/e)
		jewel_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = jewel_check_count, "failures" = jewel_failure_count, "runtime_error" = jewel_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/jewel_bearing_stock(turf/T)
	. = 0
	for (var/obj/item/stack/jewel_bearing/B in T)
		if (!QDELETED(B))
			. += B.amount

/proc/jewel_check_drilling()
	var/turf/feet = locate(5, 5, 1)
	var/mob/living/human/jewel_bearing_probe/H = new(feet)
	var/obj/item/weapon/chisel/chisel = new(H)
	var/obj/item/weapon/hammer/hammer = new(H)
	var/obj/item/weapon/hammer/spare = new(H)
	var/obj/item/stack/gemstone/ruby/gems = new(feet, 3, FALSE)
	H.r_hand = chisel
	H.l_hand = hammer

	spawn(1)
		H.l_hand = null
		hammer.forceMove(feet)
	gems.attackby(chisel, H)
	jewel_check(gems.amount == 3 && !jewel_bearing_stock(feet), "putting down the hammer stops drilling without spending the gemstone")

	hammer.forceMove(H)
	H.l_hand = hammer
	var/stock_before = jewel_bearing_stock(feet)
	var/gems_before = gems.amount
	spawn(1)
		H.l_hand = spare
		hammer.forceMove(feet)
	gems.attackby(chisel, H)
	jewel_check(gems.amount == gems_before && jewel_bearing_stock(feet) == stock_before, "switching to a different hammer stops the original drilling action")

	H.l_hand = spare
	stock_before = jewel_bearing_stock(feet)
	gems_before = gems.amount
	gems.attackby(chisel, H)
	jewel_check((QDELETED(gems) ? 0 : gems.amount) == gems_before - 1 && jewel_bearing_stock(feet) == stock_before + 4, "starting with the replacement hammer and keeping it makes one batch of four bearings")
