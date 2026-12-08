// Native check: soap requires liquid water, not a solid freshwater or sea-ice tile.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/soap_ice_probe/New()
	map = src

/mob/living/human/soap_ice_probe/New()
	icon_update = FALSE

var/soap_ice_failures = 0
var/soap_ice_runtime = FALSE

/proc/soap_ice_check(ok, label)
	if (!ok)
		soap_ice_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	soap_ice_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		new /obj/map_metadata/soap_ice_probe
		soap_ice_checks()
	catch(var/exception/e)
		soap_ice_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = soap_ice_failures, "runtime_error" = soap_ice_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/soap_ice_checks()
	var/mob/living/human/soap_ice_probe/H = new(locate(4, 4, 1))
	H.hand = TRUE
	var/obj/item/weapon/soap/S = new(H)
	H.l_hand = S
	var/i = 2
	for (var/water_type in list(/turf/floor/beach/water/ice, /turf/floor/beach/water/ice/salty, /turf/floor/beach/water))
		var/turf/site = locate(i++, 5, 1).ChangeTurf(water_type)
		H.forceMove(site)
		H.hygiene = 100
		var/prior_wear = S.used
		var/liquid = water_type == /turf/floor/beach/water
		soap_ice_check(liquid ? H.soap_wash_available(H) : !H.soap_wash_available(H), "[water_type]: only liquid water makes this location suitable")
		H.attackby(S, H)
		soap_ice_check(H.hygiene == (liquid ? HYGIENE_LEVEL_CLEAN : 100) && S.used == prior_wear + liquid, "[water_type]: only a real wash cleans the player and spends soap")
