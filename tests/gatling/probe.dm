// Native Gatling gun probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/weapons/guns/mg/stationary/gatling.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/gatling_probe/New()
	map = src
/mob/living/human/gatling_probe
	var/obj/item/probe_hand = null
/mob/living/human/gatling_probe/New()
	icon_update = FALSE
	return
/mob/living/human/gatling_probe/get_active_hand()
	return probe_hand
/mob/living/human/gatling_probe/get_inactive_hand()
	return null
/mob/living/human/gatling_probe/restrained()
	return FALSE
/mob/living/human/gatling_probe/put_in_hands(obj/item/W)
	return FALSE
var/gatling_p_failures = 0
var/gatling_p_runtime_error = FALSE
/proc/gatling_p_check(condition, label)
	if (!condition)
		gatling_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	gatling_p_runtime_error = TRUE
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
		new /obj/map_metadata/gatling_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		gatling_p_checks()
	catch(var/exception/e)
		gatling_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = gatling_p_failures, "runtime_error" = gatling_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/gatling_p_person(name, ckey, x)

/proc/gatling_p_checks()
	var/obj/item/weapon/gun/projectile/automatic/stationary/gatling/G = new(locate(10, 10, 1))
	var/obj/item/ammo_magazine/gatling/M = new(locate(10, 11, 1))
	gatling_p_check(!G.ammo_magazine && !M.stored_ammo.len, "a gun and a magazine made on the ground come empty")
	gatling_p_check(G.caliber == "a4570" && M.caliber == "a4570" && M.max_ammo == 40, "it feeds forty .45-70 rounds")
	gatling_p_check(M.name == "Gatling magazine" && M.icon_state == "gatling_mag", "an empty magazine keeps its name and sprite")
	gatling_p_check((/obj/item/ammo_magazine/gatling in G.good_mags) && (/obj/item/ammo_magazine/emptybelt in G.good_mags), "it takes its own magazine, or a generic belt")
	var/obj/item/ammo_magazine/gatling/filled/F = new(locate(11, 10, 1))
	gatling_p_check(F.stored_ammo.len == 40 && istype(F.stored_ammo[1], /obj/item/ammo_casing/a4570), "a filled magazine holds forty .45-70 cartridges")
	G.ammo_magazine = F
	F.forceMove(G)
	G.update_icon()
	gatling_p_check(G.icon_state == "gatling", "a fitted magazine shows on the gun")
	G.ammo_magazine = null
	G.update_icon()
	gatling_p_check(G.icon_state == "gatling_empty", "without one it shows empty")
	gatling_p_check(G.firemodes.len == 1 && G.max_shells == 40, "it fires one cranking mode")
