// Native steam fire engine probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/fire_engine.dm.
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
/obj/map_metadata/fire_probe/New()
	map = src
/mob/living/human/fire_probe
	var/obj/item/probe_hand = null
/mob/living/human/fire_probe/New()
	icon_update = FALSE
	return
/mob/living/human/fire_probe/get_active_hand()
	return probe_hand
/mob/living/human/fire_probe/get_inactive_hand()
	return null
/mob/living/human/fire_probe/restrained()
	return FALSE
/mob/living/human/fire_probe/put_in_hands(obj/item/W)
	return FALSE
var/fire_p_failures = 0
var/fire_p_runtime_error = FALSE
/proc/fire_p_check(condition, label)
	if (!condition)
		fire_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	fire_p_runtime_error = TRUE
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
		new /obj/map_metadata/fire_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		fire_p_checks()
		fire_p_combined_water()
	catch(var/exception/e)
		fire_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fire_p_failures, "runtime_error" = fire_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/fire_p_person(name, ckey, x)

/proc/fire_p_checks()
	var/obj/structure/fire_pump/steam/E = new(locate(10, 10, 1))
	var/obj/structure/fire_pump/Hand = new(locate(20, 20, 1))
	fire_p_check(E.jet_refusal() && E.icon_state == "steam_fire_engine", "a cold engine does not pump")
	fire_p_check(E.jet_reach() > Hand.jet_reach() && E.hose_length > Hand.hose_length && isnull(Hand.jet_refusal()), "steam throws further from a longer hose; the hand pump is unchanged")
	E.fuel = 5
	E.update_icon()
	fire_p_check(isnull(E.jet_refusal()) && E.icon_state == "steam_fire_engine_on", "with steam up it pumps")
	fire_p_check(E.water_left() == 0, "an empty tub with no hydrant has no water")
	var/obj/structure/fire_hydrant/H = new(locate(11, 10, 1))
	H.water_store = 100
	fire_p_check(E.water_left() == 0, "a shut hydrant gives nothing")
	H.open = TRUE
	fire_p_check(E.water_left() == 100 && E.draw_water(20) && H.water_store == 80 && E.water == 0, "an open hydrant beside it feeds it from its piped store")
	E.water = 50
	H.water_store = 0
	fire_p_check(E.draw_water(20) && E.water == 30, "with the hydrant dry it draws on its own tub")
	var/obj/structure/fire_pump/reel/R = new(locate(12, 11, 1))
	H.water_store = 40
	fire_p_check(R.water_left() == 40 && R.draw_water(20) && H.water_store == 20, "a hose reel beside an open hydrant draws on it too")
	var/obj/structure/sink/S = new(locate(12, 9, 1))
	S.volume = 100
	fire_p_check(H.main_feed() && H.hydrant_water() > 1000 && H.hydrant_draw(500) && H.water_store == 20, "beside running water a hydrant never runs dry")
	H.open = FALSE
	H.update_icon()
	fire_p_check(H.icon_state == "fire_hydrant" && !H.hydrant_water(), "shut, it gives nothing")
	fire_p_check(H.fluid_demand("water") == H.water_capacity - H.water_store, "pumped pipes can fill a hydrant")

/proc/fire_p_combined_water()
	var/obj/structure/fire_pump/steam/engine = new(locate(23, 10, 1))
	var/obj/structure/fire_hydrant/first = new(locate(22, 10, 1))
	first.open = TRUE
	first.water_store = 8
	engine.water = 12
	fire_p_check(engine.water_left() == 20 && engine.draw_water(20) && first.water_store == 0 && engine.water == 0, "steam engine combines a nearly empty hydrant and tub into one jet")
	first.water_store = 8
	engine.water = 11
	fire_p_check(engine.water_left() == 19 && !engine.draw_water(20) && first.water_store == 8 && engine.water == 11, "steam engine keeps both supplies if they cannot together fill a jet")
	var/obj/structure/fire_hydrant/second = new(locate(24, 10, 1))
	second.open = TRUE
	second.water_store = 9
	engine.water = 6
	fire_p_check(engine.water_left() == 23 && engine.draw_water(20) && first.water_store == 0 && second.water_store == 0 && engine.water == 3, "two small hydrants combine and the engine takes only the remainder from its tub")

	var/obj/structure/fire_pump/reel/reel = new(locate(15, 24, 1))
	var/obj/structure/fire_hydrant/hydrant = new(locate(14, 24, 1))
	var/obj/structure/sink/sink = new(locate(16, 24, 1))
	hydrant.open = TRUE
	hydrant.water_store = 13
	sink.volume = 10
	fire_p_check(!hydrant.main_feed() && reel.water_left() == 23, "reel can reach a finite hydrant and a sink that are two tiles apart")
	fire_p_check(reel.draw_water(20) && sink.volume == 3 && hydrant.water_store == 0, "reel pays for a jet using both the sink and the hydrant")
	hydrant.water_store = 9
	sink.volume = 8
	fire_p_check(!reel.draw_water(20) && sink.volume == 8 && hydrant.water_store == 9, "reel does not consume partially available water on a failed jet")
	var/obj/structure/fire_hydrant/full = new(locate(14, 25, 1))
	full.open = TRUE
	full.water_store = 25
	fire_p_check(reel.draw_water(20) && full.water_store == 5 && hydrant.water_store == 9 && sink.volume == 8, "a single full source still supplies the whole jet while leaving smaller supplies alone")
