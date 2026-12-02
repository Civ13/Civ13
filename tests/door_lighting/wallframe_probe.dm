// Build wall-frame doorways through the real material and construction menu.
/world
	hub = ""
	visibility = 0
	maxx = 22
	maxy = 17
	maxz = 1
	fps = 20
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/wallframe_doorway_probe/New()
	map = src

/obj/wallframe_probe_blocker
	opacity = TRUE

var/wallframe_probe_failures = 0
var/wallframe_probe_runtime_error = FALSE

/world/Error(exception/e)
	wallframe_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/wallframe_probe_check(condition, label)
	if (!condition)
		wallframe_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/wallframe_probe_build(turf/site, frame_type, stock_type, wall_type, choice, cost, label)
	var/mob/living/human/builder = new(get_step(site, SOUTH))
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.hand = 0
	var/datum/agent_character/actor = new
	agent_characters[builder] = actor
	var/obj/item/stack/material/stock = new stock_type(null, cost + 1)
	builder.put_in_r_hand(stock)
	var/obj/structure/wallframe/frame = new frame_type(site)
	actor.pending_choice = choice
	actor.pending_choice_until = world.time + 100
	frame.attackby(stock, builder)
	wallframe_probe_check(isnull(actor.pending_choice), "[label] answers the real construction prompt")
	wallframe_probe_check(QDELETED(frame) && stock.amount == 1, "[label] replaces the frame at the original cost")
	return locate(wall_type) in site

/proc/wallframe_probe_doorway(turf/site, process/lighting_sources/source_updates, frame_type, stock_type, wall_type, choice, cost, doorway_icon, label)
	// Disable contributions from the three other owners of this shared corner.
	new /obj/wallframe_probe_blocker(get_step(site, NORTH))
	new /obj/wallframe_probe_blocker(get_step(site, EAST))
	new /obj/wallframe_probe_blocker(get_step(site, NORTHEAST))
	site.corner_ne = new /datum/lighting_corner(site, NORTHEAST, TRUE)
	site.lighting_build_overlay()
	var/obj/covers/wood_wall/doorway = wallframe_probe_build(site, frame_type, stock_type, wall_type, choice, cost, label)
	wallframe_probe_check(doorway && !doorway.density && !doorway.opacity && doorway.icon_state == doorway_icon, "[label] builds the open doorway with its original art")
	wallframe_probe_check(!site.has_opaque_atom, "[label] clears the cached light blocker")
	var/turf/lamp = get_step(site, WEST)
	lamp.set_light(3)
	source_updates.fire()
	wallframe_probe_check(lamp.light && !lamp.light.needs_update, "[label] applies a fresh light source")
	wallframe_probe_check(lamp.light.effect_str[site.corner_ne] > 0, "[label] lets light reach the shared corner")

/proc/wallframe_probe_run()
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
	map = new /obj/map_metadata/wallframe_doorway_probe
	var/process/lighting_sources/source_updates = new
	source_updates.priority = PROCESS_PRIORITY_VERY_HIGH

	wallframe_probe_doorway(locate(5, 5, 1), source_updates, /obj/structure/wallframe, /obj/item/stack/material/bamboo, /obj/covers/wood_wall/bamboo, "Bamboo Doorway - 2", 2, "bamboo-door", "bamboo on wood")
	wallframe_probe_doorway(locate(11, 5, 1), source_updates, /obj/structure/wallframe/bamboo, /obj/item/stack/material/bamboo, /obj/covers/wood_wall/bamboo, "Bamboo Doorway - 2", 2, "bamboo-door", "bamboo on bamboo")
	wallframe_probe_doorway(locate(17, 5, 1), source_updates, /obj/structure/wallframe/bamboo, /obj/item/stack/material/wood, /obj/covers/wood_wall/oriental, "Oriental Doorway - 6", 6, "oriental-door", "wood on bamboo")

	var/turf/blocked_site = locate(5, 12, 1)
	new /obj/wallframe_probe_blocker(blocked_site)
	var/obj/covers/wood_wall/doorway = wallframe_probe_build(blocked_site, /obj/structure/wallframe, /obj/item/stack/material/bamboo, /obj/covers/wood_wall/bamboo, "Bamboo Doorway - 2", 2, "second blocker")
	wallframe_probe_check(doorway && !doorway.opacity && blocked_site.has_opaque_atom, "an independent opaque object still blocks light")

	var/turf/wall_site = locate(11, 12, 1)
	var/obj/covers/wood_wall/wall = wallframe_probe_build(wall_site, /obj/structure/wallframe, /obj/item/stack/material/bamboo, /obj/covers/wood_wall/bamboo, "Bamboo Wall - 3", 3, "solid wall")
	wallframe_probe_check(wall && wall.density && wall.opacity && wall_site.has_opaque_atom, "a solid wall still blocks light and movement")

/world/New()
	OpenPort("none")
	wallframe_probe_check(!world.port, "fixture has no listening port")
	try
		wallframe_probe_run()
	catch (var/exception/e)
		wallframe_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = wallframe_probe_failures, "runtime_error" = wallframe_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
