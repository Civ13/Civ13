// Exercise plastic and coconut planter design prompts.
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

/obj/map_metadata/plastic_pot_probe/New()
	map = src

var/plastic_pot_probe_checks = 0
var/plastic_pot_probe_failures = 0
var/plastic_pot_probe_runtime_error = FALSE

/proc/plastic_pot_probe_check(condition, label)
	plastic_pot_probe_checks++
	if (!condition)
		plastic_pot_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	plastic_pot_probe_runtime_error = TRUE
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
		new /obj/map_metadata/plastic_pot_probe
		plastic_pot_probe_mould(/obj/structure/plant_pot/clay/light, /obj/structure/plant_pot/clay/light/filled, 3, null)
		plastic_pot_probe_mould(/obj/structure/plant_pot/medium_planter/clay/yellow, /obj/structure/plant_pot/medium_planter/clay/yellow/filled, 5, null)
		plastic_pot_probe_mould(/obj/structure/plant_pot/clay/light, /obj/structure/plant_pot/clay/light/filled, 3, "Plastic Tree")
		plastic_pot_probe_mould(/obj/structure/plant_pot/medium_planter/clay/yellow, /obj/structure/plant_pot/medium_planter/clay/yellow/filled, 5, "Plastic Tree")
		plastic_pot_probe_mould(/obj/structure/plant_pot/clay/light, /obj/structure/plant_pot/clay/light/filled, 3, "Cancel")
		plastic_pot_probe_mould(/obj/structure/plant_pot/medium_planter/clay/yellow, /obj/structure/plant_pot/medium_planter/clay/yellow/filled, 5, "Cancel")
		plastic_pot_probe_coconut(2, null)
		plastic_pot_probe_coconut(4, "Wavy Coconut Tree")
		plastic_pot_probe_coconut(6, "Cancel")
		potted_trowel_cancel(/obj/structure/plant_pot/clay/light/filled, 2, null)
		potted_trowel_cancel(/obj/structure/plant_pot/clay/light/filled, 3, "Flowers")
		potted_trowel_cancel(/obj/structure/plant_pot/medium_planter/clay/yellow/filled, 4, null)
		potted_trowel_cancel(/obj/structure/plant_pot/medium_planter/clay/yellow/filled, 5, "Rocks")
		potted_trowel_cancel(/obj/structure/plant_pot/medium_planter/clay/yellow/filled, 6, "Cancel & Empty Pot")
	catch(var/exception/e)
		plastic_pot_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = plastic_pot_probe_checks, "failures" = plastic_pot_probe_failures, "runtime_error" = plastic_pot_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/plastic_pot_probe_mould(pot_type, filled_path, x, design)
	var/turf/site = locate(x, design == "Cancel" ? 7 : (design ? 5 : 2), 1)
	var/obj/structure/plant_pot/pot = new pot_type(site)
	var/mob/living/human/builder = new(get_step(site, SOUTH))
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.hand = 0
	var/datum/agent_character/actor = new
	agent_characters[builder] = actor
	actor.pending_choice = design
	actor.pending_choice_until = world.time + 100
	var/obj/item/stack/material/plastic/P = new
	P.amount = 2
	plastic_pot_probe_check(builder.put_in_r_hand(P), "plastic starts in the builder's hand")
	var/plant_prefix = pot.planttype
	pot.attackby(P, builder)
	var/obj/structure/plant_pot/result = locate(filled_path) in site
	if (design)
		plastic_pot_probe_check(isnull(actor.pending_choice), "the actual moulding prompt accepted the response")
	if (design && design != "Cancel")
		plastic_pot_probe_check(P.amount == 1 && P.loc == builder, "confirmed moulding uses exactly one plastic")
		plastic_pot_probe_check(QDELETED(pot) && result && result.icon_state == "[plant_prefix]plastic1", "the chosen design replaces the original pot")
	else
		plastic_pot_probe_check(P.amount == 2 && P.loc == builder, "no design leaves the original plastic stack alone")
		plastic_pot_probe_check(!QDELETED(pot) && pot.loc == site && !pot.filled_type && !result, "no design leaves only the original empty pot")

// Exercise the medium planter's other design prompt without a Dream Seeker client.
/proc/plastic_pot_probe_coconut(y, design)
	var/turf/site = locate(7, y, 1)
	var/obj/structure/plant_pot/medium_planter/clay/yellow/pot = new(site)
	var/mob/living/human/builder = new(get_step(site, SOUTH))
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.hand = 0
	var/datum/agent_character/actor = new
	agent_characters[builder] = actor
	actor.pending_choice = design
	actor.pending_choice_until = world.time + 100
	var/obj/item/stack/farming/seeds/coconut/seeds = new
	seeds.amount = 2
	plastic_pot_probe_check(builder.put_in_r_hand(seeds), "coconut seeds start in the planter's hand")
	var/prefix = pot.planttype
	pot.attackby(seeds, builder)
	var/obj/structure/plant_pot/medium_planter/clay/yellow/filled/result = locate() in site
	if (design && design != "Cancel")
		plastic_pot_probe_check(seeds.amount == 1 && seeds.loc == builder, "chosen coconut style uses one seed")
		plastic_pot_probe_check(QDELETED(pot) && result && result.icon_state == "[prefix]coconut2", "chosen coconut style replaces the empty planter")
	else
		plastic_pot_probe_check(seeds.amount == 2 && seeds.loc == builder, "cancelling the coconut picker does not spend a seed")
		plastic_pot_probe_check(!QDELETED(pot) && pot.loc == site && !pot.filled_type && !result, "cancelling the coconut picker keeps the original empty planter")

/// Closing either trowel prompt must keep the existing decoration.
/proc/potted_trowel_cancel(pot_path, x, answer)
	var/turf/site = locate(x, 8, 1)
	var/obj/structure/plant_pot/pot = new pot_path(site)
	pot.filled = TRUE
	var/flower_sprite = "[pot.planttype]s"
	pot.icon_state = flower_sprite
	pot.desc = "An existing sunflower."
	var/mob/living/human/builder = new(get_step(site, SOUTH))
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.hand = 0
	var/obj/item/weapon/material/trowel/tool = new
	plastic_pot_probe_check(builder.put_in_r_hand(tool), "trowel starts in the builder's hand")
	var/datum/agent_character/actor = new
	agent_characters[builder] = actor
	actor.pending_choice = answer
	actor.pending_choice_until = world.time + 100
	pot.attackby(tool, builder)
	if (answer == "Cancel & Empty Pot")
		var/obj/structure/plant_pot/medium_planter/clay/yellow/result = locate() in site
		plastic_pot_probe_check(QDELETED(pot) && result && !result.filled && result.icon_state == "plant_pot-03", "explicitly emptying the planter still removes the decoration")
	else
		plastic_pot_probe_check(!QDELETED(pot) && pot.loc == site && pot.filled && pot.icon_state == flower_sprite && pot.desc == "An existing sunflower.", "closing [answer ? "the design" : "the category"] picker keeps the existing decoration")
