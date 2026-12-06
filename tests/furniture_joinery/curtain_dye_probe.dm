// Check that cloth dyeing does not consume fabric on a non-cloth curtain.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/curtain_dye_probe/New()
	map = src

/obj/map_metadata/curtain_dye_probe/is_node_done(faction, node_id)
	return node_id == "weaving"

/obj/map_metadata/curtain_dye_probe/recipe_knowledge_enabled()
	return FALSE

/obj/map_metadata/curtain_dye_probe/book_research_enabled()
	return FALSE

var/curtain_dye_probe_checks = 0
var/curtain_dye_probe_failures = 0
var/curtain_dye_probe_runtime_error = FALSE

/proc/curtain_dye_probe_check(condition, label)
	curtain_dye_probe_checks++
	if (!condition)
		curtain_dye_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	curtain_dye_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/curtain_dye_probe
		build_research_tree()
		var/mob/living/human/H = new(locate(3, 3, 1))
		var/datum/agent_character/actor = new
		actor.body = H
		agent_characters[H] = actor
		var/obj/item/stack/material/cloth/supply = new(H)
		supply.amount = 4
		H.l_hand = supply
		var/obj/structure/curtain/C = new(locate(3, 4, 1))
		var/obj/structure/curtain/medical/P = new(locate(4, 3, 1))
		var/obj/structure/curtain/leather/L = new(locate(3, 2, 1))
		var/plastic_color = P.color
		var/leather_color = L.color

		actor.pending_choice = "walnut brown"
		actor.pending_choice_until = world.time + 100
		P.attackby(supply, H)
		curtain_dye_probe_check(supply.amount == 4 && H.l_hand == supply, "plastic curtains leave cloth in hand without spending it")
		curtain_dye_probe_check(P.name == "plastic curtain" && P.color == plastic_color && P.alpha == 200, "plastic curtains keep their original look and name")
		curtain_dye_probe_check(actor.pending_choice == "walnut brown", "plastic curtains do not open a dye prompt")

		actor.pending_choice = "walnut brown"
		L.attackby(supply, H)
		curtain_dye_probe_check(L.color == leather_color && L.name == "leather curtain" && actor.pending_choice == "walnut brown", "leather still rejects the dye action")

		var/amount_before = supply.amount
		C.attackby(supply, H)
		curtain_dye_probe_check(supply.amount == amount_before - 1 && !actor.pending_choice, "a normal curtain takes one cloth when a dye is chosen")
		curtain_dye_probe_check(C.color == "#6e4c30" && C.name == "walnut brown curtain", "the chosen colour and name appear on the cloth curtain")
		actor.pending_choice = "Cancel"
		C.attackby(supply, H)
		curtain_dye_probe_check(supply.amount == amount_before - 1 && C.color == "#6e4c30", "cancelling on cloth leaves its colour and material stock alone")
	catch(var/exception/e)
		curtain_dye_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = curtain_dye_probe_checks, "failures" = curtain_dye_probe_failures, "runtime_error" = curtain_dye_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
