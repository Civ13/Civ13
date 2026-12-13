// Native probe for cob and adobe walls (code/modules/1713/earth_building.dm)
// and wall thermal mass (code/game/objects/building_insulation.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/earth_building/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 30
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/earth_building_probe/New()
	return
var/vr_failures = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	if (!condition)
		vr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vr_runtime_error = TRUE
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
		map = new /obj/map_metadata/earth_building_probe
		Master.start_timer_loop()
		vr_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/area/earth_probe_inside
	location = AREA_INSIDE
	climate = "temperate"

/proc/earth_room(x1, y1, x2, y2, wall_type)
	var/area/I = locate(/area/earth_probe_inside)
	for (var/x in x1 to x2)
		for (var/y in y1 to y2)
			var/turf/T = locate(x, y, 1)
			I.contents += T
			if (x != x1 && x != x2 && y != y1 && y != y2)
				continue
			new wall_type(T)

/proc/earth_temp(turf/T)
	var/datum/building_room/R = building_room_of[T]
	if (R)
		R.expires = 0
	return get_temp(T)

/proc/vr_checks()
	new /area/earth_probe_inside
	var/area/outside = get_area(locate(1, 1, 1))
	outside.location = AREA_OUTSIDE
	outside.climate = "temperate"
	season = "SUMMER"

	// Materials trade off insulation against thermal mass.
	vr_check(building_insulation_material("cob") > building_insulation_material("adobe"), "cob insulates better than adobe")
	vr_check(building_thermal_mass_material("adobe") > building_thermal_mass_material("cob"), "adobe is heavier than cob")
	vr_check(building_insulation_material("cob") > building_insulation_material("stone"), "cob insulates better than stone")
	vr_check(building_thermal_mass_material("stone") > building_thermal_mass_material("wood"), "stone is heavier than timber")
	vr_check(building_insulation_material("wood") > building_insulation_material("metal"), "timber insulates better than metal")

	earth_room(10, 5, 14, 9, /obj/covers/cob_wall)
	earth_room(20, 5, 24, 9, /obj/covers/wood_wall)
	earth_room(30, 5, 34, 9, /obj/covers/adobe_wall)
	var/turf/cob_mid = locate(12, 7, 1)
	var/turf/wood_mid = locate(22, 7, 1)
	var/turf/adobe_mid = locate(32, 7, 1)
	var/datum/building_room/cob_room = building_room_at(cob_mid)
	var/datum/building_room/wood_room = building_room_at(wood_mid)
	vr_check(cob_room && !cob_room.draughty && cob_room.thermal_mass >= 0.75, "a closed cob room is heavy ([cob_room?.thermal_mass])")
	vr_check(wood_room && wood_room.thermal_mass <= 0.25, "a timber room is light ([wood_room?.thermal_mass])")

	time_of_day = "Early Morning"
	var/cob_dawn = earth_temp(cob_mid)
	var/wood_dawn = earth_temp(wood_mid)
	var/adobe_dawn = earth_temp(adobe_mid)
	var/outside_dawn = get_temp(locate(1, 1, 1))
	time_of_day = "Afternoon"
	var/cob_noon = earth_temp(cob_mid)
	var/wood_noon = earth_temp(wood_mid)
	var/outside_noon = get_temp(locate(1, 1, 1))
	vr_check(outside_noon - outside_dawn >= 8, "outside swings through the summer day ([outside_dawn] -> [outside_noon])")
	vr_check(cob_dawn > wood_dawn, "a cob room is warmer than timber at dawn ([cob_dawn] vs [wood_dawn])")
	vr_check(adobe_dawn >= cob_dawn, "adobe holds the most of the day's warmth ([adobe_dawn])")
	vr_check(cob_noon - cob_dawn < wood_noon - wood_dawn, "a cob room swings less than timber ([cob_dawn]->[cob_noon] vs [wood_dawn]->[wood_noon])")

	// The fire's price: heavy walls soak up part of it.
	vr_check(building_room_mass_offset(cob_room, cob_mid, get_area(cob_mid)) > building_room_mass_offset(wood_room, wood_mid, get_area(wood_mid)), "heavy walls take more off the afternoon heat")
	var/judge = building_room_warmth_text(cob_room)
	vr_check(findtext(judge, "heavy walls"), "Judge This Room names heavy walls")
	vr_check(findtext(building_room_warmth_text(wood_room), "light walls"), "Judge This Room names light walls")

	// Bare earth weathers twice as fast as limewashed earth.
	var/obj/covers/cob_wall/W = locate() in locate(10, 5, 1)
	vr_check(W && W.seasonal_construction_lifetime() == CONSTRUCTION_EARTH_SEASONS, "a cob wall lasts like an earth wall")
	var/bare_rate = W.seasonal_construction_rate()
	W.finish_color = "#ffffff"
	W.finish_applied = world.realtime
	var/coated_rate = W.seasonal_construction_rate()
	vr_check(bare_rate == coated_rate * 2, "bare cob weathers twice as fast as limewashed ([bare_rate] vs [coated_rate])")
	var/obj/covers/cob_wall/incomplete/I = new(locate(40, 20, 1))
	vr_check(!I.seasonal_construction_lifetime(), "a half-built cob wall does not weather")

	// Adobe bricks dry with time, not in the rain.
	var/obj/item/weapon/adobe_bricks/B = new(locate(45, 20, 1))
	vr_check(B.adobe_dry(), "bricks left by a dismantled wall are dry")
	B.start_drying()
	vr_check(!B.adobe_dry() && B.icon_state == "adobe_bricks_wet", "freshly moulded bricks are wet")
	B.dry_at = -1 // already past, and non-zero
	vr_check(B.adobe_dry() && B.name == "adobe bricks", "bricks dry once their time is up")

	// Every state the code names is in the sheet.
	var/list/states = icon_states('icons/obj/earth_building.dmi')
	for (var/state in list("cob_wall", "cob_wall_inc1", "cob_wall_inc2", "cob_wall_inc3", "cob_doorway", "adobe_wall", "adobe_wall_inc1", "adobe_wall_inc2", "adobe_wall_inc3", "adobe_doorway", "cob", "cob2", "cob3", "adobe_bricks_wet", "adobe_bricks"))
		vr_check(state in states, "sprite [state] exists")
