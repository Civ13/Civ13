// Native probe: who is under the open sky on a land built in storeys
// (code/modules/multiz/storey_sky.dm). Up on a rooftop is out of doors: rain,
// wind chill, a solar panel, a wind charger, a windmill and a tornado all
// reach it. A cellar or gallery under an open field is not: no wind chill,
// no sun on a panel, no tornado and no fallout down there.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_sky/rooftop_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 16
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean/rooftop_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/area/caribbean/rooftop_probe
	location = AREA_OUTSIDE
	climate = "temperate"
/obj/map_metadata/rooftop_probe/New()
	return
/mob/living/rooftop_probe_fixture/New(newloc)
	loc = newloc
	status_flags |= CANWEAKEN
var/rooftop_failures = 0
var/rooftop_runtime_error = FALSE
/proc/rooftop_check(condition, label)
	if (!condition)
		rooftop_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	rooftop_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/rooftop_probe
		rooftop_checks()
	catch(var/exception/e)
		rooftop_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rooftop_failures, "runtime_error" = rooftop_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/rooftop_checks()
	season = "WINTER"
	time_of_day = "Morning"
	map.winddirection = "West"
	map.windspeedvar = 3
	map.valid_weather_types = list(WEATHER_NONE, WEATHER_WET, WEATHER_EXTREME)
	weather_centres_clear()
	weather_systems_clear()
	weather_storm_count = 0

	// A roofed house tile with its rooftop, an open field with a cellar dug under it, and bare ground.
	var/turf/house = locate(10, 8, 1)
	var/turf/field = locate(14, 10, 1)
	var/turf/open = locate(30, 8, 1)
	var/area/caribbean/sky = open.loc
	new /obj/roof/wood(house)
	var/obj/structure/loft/built/roof_top/top = storey_roof_top_lay(house)
	var/area/roofed = house.loc
	rooftop_check(top && top.storey == 1 && istype(roofed) && roofed.location == AREA_INSIDE && roofed != sky, "a roof takes its tile indoors and lays a rooftop on storey 1")
	var/obj/structure/loft/cellar/dug = new(field)
	var/mob/living/human/up = new /mob/living/human(house)
	up.loft_floor = top
	var/mob/living/human/room = new /mob/living/human(house)
	var/mob/living/human/miner = new /mob/living/human(field)
	miner.loft_floor = dug
	var/mob/living/human/farmer = new /mob/living/human(field)
	var/mob/living/human/walker = new /mob/living/human(open)

	// The helper itself.
	rooftop_check(storey_open_rooftop(up) == top && !storey_open_rooftop(room) && !storey_open_rooftop(walker), "only the one up on the rooftop stands on it")
	rooftop_check(storey_rooftop_sky(up) == sky && !storey_rooftop_sky(room) && !storey_rooftop_sky(house), "the sky over the rooftop is the area the roof was laid in")
	rooftop_check(storey_open_sky(up) && !storey_open_sky(room), "up on the roof is under the sky, the room below is not")
	rooftop_check(storey_open_sky(farmer) && storey_open_sky(walker) && !storey_open_sky(miner), "on the field is under the sky, in the cellar under it is not")
	rooftop_check(storey_open_sky(open) && storey_open_sky(field) && !storey_open_sky(house), "a bare tile answers as the ground did before")
	var/obj/structure/loft/built/over = new(house)
	over.storey = 2
	rooftop_check(!storey_open_rooftop(up) && !storey_open_sky(up), "a floor built over the rooftop covers it")
	qdel(over)
	rooftop_check(storey_open_sky(up), "and it is open again once that floor is gone")

	// Rain.
	sky.weather = WEATHER_WET
	sky.icon_state = "rain2"
	sky.weather_intensity = 2
	rooftop_check(weather_at(up) == WEATHER_WET && up.rain_on_mob() == 2, "rain falls on the rooftop")
	rooftop_check(weather_at(room) == WEATHER_NONE && room.rain_on_mob() == 0, "and not in the room under it")
	rooftop_check(weather_at(house) == WEATHER_NONE && weather_at(up) == WEATHER_WET && weather_at(room) == WEATHER_NONE, "the tile's cached answer does not leak between the two")
	rooftop_check(farmer.rain_on_mob() == 2 && miner.rain_on_mob() == 0, "rain falls on the field and not in the cellar under it")
	sky.weather = WEATHER_NONE
	sky.icon_state = ""
	sky.weather_intensity = 0

	// A windy winter morning.
	weather_air_grid()
	weather_air.settle(TRUE)
	var/bare = walker.feels_like_temperature(-2)
	rooftop_check(bare < -7, "a fresh wind chills someone on open ground ([bare])")
	rooftop_check(up.feels_like_temperature(-2) == bare, "and just as much up on the rooftop ([up.feels_like_temperature(-2)])")
	rooftop_check(room.feels_like_temperature(-2) == -2, "not in the room")
	rooftop_check(miner.feels_like_temperature(-2) == -2, "and not a miner under the field ([miner.feels_like_temperature(-2)])")
	rooftop_check(farmer.feels_like_temperature(-2) == bare, "the farmer over the miner feels it")
	rooftop_check(get_temp(up) == get_temp(walker), "the air on the rooftop is the outdoor air ([get_temp(up)] and [get_temp(walker)], [get_temp(room)] in the room)")
	rooftop_check(weather_instrument_open(up) && !weather_instrument_open(room) && !weather_instrument_open(miner), "a thermometer reads the open air on the rooftop only")

	// Sun and wind for power.
	time_of_day = "Midday"
	var/obj/structure/civ_generator/solar/panel/panel_up = new(house)
	panel_up.storey_fitting_put(1)
	var/obj/structure/civ_generator/solar/panel/panel_room = new(house)
	var/obj/structure/civ_generator/solar/panel/panel_cellar = new(field)
	panel_cellar.storey_fitting_put(-1)
	var/obj/structure/civ_generator/solar/panel/panel_open = new(open)
	rooftop_check(panel_open.rated_output() > 0 && panel_up.rated_output() == panel_open.rated_output(), "a solar panel on the rooftop gives what one on open ground gives ([panel_up.rated_output()])")
	rooftop_check(!panel_room.rated_output() && !panel_cellar.rated_output(), "one in the room or in a cellar under a field gives nothing ([panel_room.rated_output()], [panel_cellar.rated_output()])")
	var/obj/structure/civ_generator/wind/charger/rotor_up = new(house)
	rotor_up.storey_fitting_put(1)
	var/obj/structure/civ_generator/wind/charger/rotor_cellar = new(field)
	rotor_cellar.storey_fitting_put(-1)
	var/obj/structure/civ_generator/wind/charger/rotor_open = new(open)
	rooftop_check(rotor_open.rated_output() > 0 && rotor_up.rated_output() == rotor_open.rated_output() && !rotor_cellar.rated_output(), "a wind charger turns on the rooftop and not in a cellar ([rotor_up.rated_output()], [rotor_cellar.rated_output()])")
	var/obj/structure/workshop_machine/mover/windmill/mill_up = new(house)
	mill_up.storey_fitting_put(1)
	var/obj/structure/workshop_machine/mover/windmill/mill_room = new(house)
	var/obj/structure/workshop_machine/mover/windmill/mill_cellar = new(field)
	mill_cellar.storey_fitting_put(-1)
	rooftop_check(isnull(mill_up.idle_reason()) && mill_room.idle_reason() && mill_cellar.idle_reason(), "a windmill catches the wind on the rooftop, not in the room or the cellar")

	// Fallout.
	global_radiation = 500
	rooftop_check(multiz_top_z() == 1, "the one level is the surface")
	var/before_walker = walker.radiation
	var/before_miner = miner.radiation
	walker.handle_mutations_and_radiation()
	miner.handle_mutations_and_radiation()
	rooftop_check(walker.radiation > before_walker, "fallout reaches someone on the surface")
	rooftop_check(miner.radiation <= before_miner, "and not a miner in a cellar under it ([miner.radiation])")
	var/mob/living/simple_animal/beast_up = new(open)
	var/mob/living/simple_animal/beast_down = new(field)
	beast_down.loft_floor = dug
	beast_up.handle_mutations_and_radiation()
	beast_down.handle_mutations_and_radiation()
	rooftop_check(beast_up.radiation > 0 && beast_down.radiation <= 0, "the same for animals")
	var/obj/item/weapon/geiger_counter/held = new(walker)
	var/obj/item/weapon/geiger_counter/buried = new(miner)
	held.rad_act(0)
	buried.rad_act(0)
	rooftop_check(held.radiation_count > 0 && !buried.radiation_count, "a geiger counter reads the fallout on the surface and none in the cellar")
	global_radiation = 0

	// A tornado over a sealed house and a field with a cellar.
	for (var/direction in cardinal)
		var/turf/wall = get_step(house, direction)
		wall.ChangeTurf(/turf/wall, FALSE, FALSE)
	rooftop_check(weather_tornado_sheltered(house), "four walls and a roof are a sealed room")
	var/mob/living/rooftop_probe_fixture/t_up = new(house)
	t_up.loft_floor = top
	var/mob/living/rooftop_probe_fixture/t_room = new(house)
	var/mob/living/rooftop_probe_fixture/t_field = new(field)
	var/mob/living/rooftop_probe_fixture/t_cellar = new(field)
	t_cellar.loft_floor = dug
	var/datum/weather_tornado/funnel = new
	funnel.z = 1
	funnel.landfall = world.time - 200
	funnel.expires = world.time + 2000
	funnel.origin_x = 12
	funnel.origin_y = 10
	funnel.vel_x = 0
	funnel.vel_y = 0
	funnel.spin = 1
	funnel.impact(locate(12, 10, 1), world.time)
	rooftop_check((t_field in funnel.affected) && !(t_cellar in funnel.affected), "the funnel takes whoever is on the field and not whoever is in the cellar under it")
	rooftop_check((t_up in funnel.affected) && !(t_room in funnel.affected), "and whoever is up on the roof of a sealed house, not whoever is inside it")
