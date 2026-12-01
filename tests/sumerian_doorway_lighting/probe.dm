// Full-source probe for finishing fired clay blocks as an open Sumerian doorway.
/world
	hub = ""
	visibility = 0
	maxx = 14
	maxy = 14
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/sumerian_doorway_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/sumerian_doorway_probe/New()
	map = src

/turf/floor/plating/sumerian_doorway_probe

var/sumerian_probe_failures = 0
var/sumerian_probe_runtime_error = FALSE

/world/Error(exception/e)
	sumerian_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/sumerian_probe_check(condition, label)
	if (!condition)
		sumerian_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/obj/sumerian_probe_blocker
	opacity = TRUE

/proc/sumerian_probe_finish(turf/site, choice, has_other_blocker)
	var/mob/living/human/builder = new(locate(site.x, site.y - 1, site.z))
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.hand = 0
	var/datum/agent_character/actor = new
	agent_characters[builder] = actor
	var/obj/item/weapon/clay/claybricks/fired/blocks = new
	blocks.amount = 3
	builder.put_in_r_hand(blocks)
	var/obj/covers/clay_wall/sumerian/incomplete/foundation = new(site)
	foundation.attackby(blocks, builder)
	sumerian_probe_check(foundation.stage == 2, "[choice] foundation reaches its final course")
	if (has_other_blocker)
		new /obj/sumerian_probe_blocker(site)
	actor.pending_choice = choice
	actor.pending_choice_until = world.time + 100
	foundation.attackby(blocks, builder)
	sumerian_probe_check(isnull(actor.pending_choice), "[choice] answers the real construction prompt")
	var/obj/covers/clay_wall/sumerian/finished
	for (var/obj/covers/clay_wall/sumerian/cover in site)
		if (cover.type == /obj/covers/clay_wall/sumerian)
			finished = cover
	return finished

/proc/sumerian_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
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
	map = new /obj/map_metadata/sumerian_doorway_probe

	var/turf/site = locate(5, 5, 1)
	// The three neighboring corner owners are opaque. Only the doorway can supply this corner.
	new /obj/sumerian_probe_blocker(get_step(site, NORTH))
	new /obj/sumerian_probe_blocker(get_step(site, EAST))
	new /obj/sumerian_probe_blocker(get_step(site, NORTHEAST))
	site.corner_ne = new /datum/lighting_corner(site, NORTHEAST, TRUE)
	site.lighting_build_overlay()
	var/turf/lamp = locate(4, 5, 1)
	lamp.set_light(3)
	var/process/lighting_sources/source_updates = new
	// This fixture drains the lighting queue without the live scheduler's tick budget.
	source_updates.priority = PROCESS_PRIORITY_VERY_HIGH
	source_updates.fire()
	sumerian_probe_check(lamp.light.effect_str[site.corner_ne] > 0, "the stationary light reaches the build tile before completion")
	var/obj/covers/clay_wall/sumerian/doorway = sumerian_probe_finish(site, "Doorway", FALSE)
	sumerian_probe_check(doorway && !doorway.density && !doorway.opacity, "the constructed doorway is physically open")
	sumerian_probe_check(!site.has_opaque_atom, "the player-built doorway clears the cached light blocker")

	var/turf/new_lamp = locate(3, 5, 1)
	new_lamp.set_light(4)
	source_updates.fire()
	sumerian_probe_check(new_lamp.light && !new_lamp.light.needs_update, "the lighting process applies the fresh source")
	sumerian_probe_check(new_lamp.light.effect_str[site.corner_ne] > 0, "a fresh light reaches the shared corner through the open doorway")

	var/turf/blocked_site = locate(10, 5, 1)
	var/obj/covers/clay_wall/sumerian/blocked_doorway = sumerian_probe_finish(blocked_site, "Doorway", TRUE)
	sumerian_probe_check(blocked_doorway && !blocked_doorway.opacity && blocked_site.has_opaque_atom, "an independent opaque object still blocks light")

	var/turf/wall_site = locate(5, 10, 1)
	var/obj/covers/clay_wall/sumerian/normal_wall = sumerian_probe_finish(wall_site, "Normal", FALSE)
	sumerian_probe_check(normal_wall && normal_wall.density && normal_wall.opacity && wall_site.has_opaque_atom, "the Normal wall still blocks light")

/world/New()
	OpenPort("none")
	sumerian_probe_check(!world.port, "fixture has no listening port")
	try
		sumerian_probe_run()
	catch (var/exception/e)
		sumerian_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sumerian_probe_failures, "runtime_error" = sumerian_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
