// Full-source probe: electric room heating and air conditioning (room_climate.dm):
// units add up per room and storey, a room thermostat sets the target, the
// window unit needs open air behind its wall, the storage heater spends its
// charge, and the split heat pump's outdoor unit loses heating in deep cold.

/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/room_climate_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/room_climate_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/room_climate_probe

/area/room_climate_probe_inside
	location = AREA_INSIDE

var/room_climate_probe_checks = 0

/proc/room_climate_probe_assert(ok, label)
	room_climate_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/room_climate_probe_run()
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
	map = new /obj/map_metadata/room_climate_probe
	room_climate_probe_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")

	// A room of 20 tiles, x 5-9, y 5-8, well insulated.
	var/area/room_climate_probe_inside/inside = new
	var/datum/building_room/R = new
	for (var/x in 5 to 9)
		for (var/y in 5 to 8)
			var/turf/T = locate(x, y, 1)
			inside.contents += T
			R.turfs += T
	R.insulation = 1

	// Nothing running: no draw, temperatures untouched.
	var/obj/structure/room_climate/electric_heater/bar = new(locate(5, 5, 1))
	building_room_climate_survey(R)
	room_climate_probe_assert(!R.climate_draws && room_climate_temperature(R, 0, 0) == 0, "idle_does_nothing")
	room_climate_probe_assert(bar.smart_kind() == "heater", "heater_pairs_at_hub")

	// One bar fire covers 12 of 20 tiles: 60% of the way to 21 C.
	bar.set_running(TRUE)
	room_climate_probe_assert(bar.icon_state == "electric_heater_on", "glows")
	building_room_climate_survey(R)
	room_climate_probe_assert(room_climate_temperature(R, 1, 0) == 13, "partial_heat")
	room_climate_probe_assert(room_climate_temperature(R, 30, 0) == 30, "heater_never_cools")
	room_climate_probe_assert(room_climate_temperature(R, 1, 1) == 1, "other_storey_untouched")

	// Add a radiator: 28 tiles of heat in 20, held at 21; a thermostat moves the target.
	var/obj/structure/room_climate/oil_radiator/rad = new(locate(9, 8, 1))
	rad.set_running(TRUE)
	var/obj/structure/room_thermostat/dial = new(locate(7, 8, 1))
	dial.setting = 18
	building_room_climate_survey(R)
	room_climate_probe_assert(room_climate_temperature(R, -10, 0) == 18, "thermostat_target")
	room_climate_probe_assert(findtext(building_room_climate_text(R), "hold it at 18 C"), "judge_text")

	// A draughty half-insulated room needs four times the units.
	R.insulation = 0.5
	R.draughty = TRUE
	building_room_climate_survey(R)
	room_climate_probe_assert(room_climate_temperature(R, -2, 0) == 5, "insulation_matters")
	R.insulation = 1
	R.draughty = FALSE
	bar.set_running(FALSE)
	rad.set_running(FALSE)
	dial.setting = 21

	// Window unit: only with open air behind a wall on its side.
	var/turf/wall_tile = locate(10, 6, 1)
	wall_tile.density = TRUE
	var/obj/structure/room_climate/window_ac/ac = new(locate(9, 6, 1))
	room_climate_probe_assert(room_climate_vents_outside(locate(9, 6, 1), EAST) && !room_climate_vents_outside(locate(9, 6, 1), WEST), "vents_outside_only")
	room_climate_probe_assert(ac.wall_mount_find_side(NORTH) == EAST && !ac.wall_mount_refusal(EAST) && ac.wall_mount_refusal(WEST), "fits_outside_wall")
	room_climate_probe_assert(!ac.unit_works(), "loose_unit_idle")
	ac.wall_mount_apply(EAST)
	room_climate_probe_assert(ac.dir == WEST && ac.wall_mount_dir == EAST, "faces_the_room")
	room_climate_probe_assert(ac.power_current_need == POWER_AC, "ac_motor")
	ac.set_running(TRUE)
	building_room_climate_survey(R)
	room_climate_probe_assert(room_climate_temperature(R, 35, 0) == 21 && room_climate_temperature(R, 5, 0) == 5, "cools_not_heats")
	ac.set_running(FALSE)

	// Storage heater: gives out its charge with no power, then goes cold.
	var/obj/structure/room_climate/storage_heater/store = new(locate(5, 8, 1))
	time_of_day = "Midday"
	store.charge = 2
	room_climate_probe_assert(store.unit_works() && store.charge == 1 && !store.charging, "spends_charge")
	room_climate_probe_assert(store.unit_works() && store.charge == 0, "last_charge")
	room_climate_probe_assert(!store.unit_works(), "cold_when_empty")
	time_of_day = "Night"
	room_climate_probe_assert(room_climate_charging_hours() && !store.unit_works() && !store.charging, "no_power_no_charge")

	// Split heat pump: the outdoor unit must be out of doors and near.
	var/obj/structure/room_climate/split_indoor/wall_unit = new(locate(6, 5, 1))
	var/obj/structure/room_climate/split_indoor/second = new(locate(7, 5, 1))
	var/obj/structure/room_climate/split_indoor/third = new(locate(8, 5, 1))
	var/obj/structure/split_outdoor_unit/inner = new(locate(6, 6, 1))
	room_climate_probe_assert(!inner.outdoors() && !inner.can_serve(wall_unit), "indoors_refused")
	var/obj/structure/split_outdoor_unit/condenser = new(locate(6, 2, 1))
	room_climate_probe_assert(condenser.can_serve(wall_unit) && wall_unit.find_outdoor() == condenser, "outdoor_found")
	condenser.set_working(wall_unit, TRUE)
	wall_unit.outdoor = condenser
	second.outdoor = condenser
	condenser.set_working(second, TRUE)
	room_climate_probe_assert(!condenser.can_serve(third) && condenser.icon_state == "split_outdoor_on", "serves_two")
	condenser.release(second)
	second.outdoor = null
	room_climate_probe_assert(condenser.can_serve(third), "frees_a_place")
	wall_unit.running = TRUE
	wall_unit.heat_factor = 0.5
	wall_unit.mode = "heat"
	room_climate_probe_assert(wall_unit.heat_capacity() == 15 && !wall_unit.cool_capacity(), "cold_halves_heat")
	wall_unit.mode = "cool"
	room_climate_probe_assert(!wall_unit.heat_capacity() && wall_unit.cool_capacity() == 30, "cool_mode")
	var/far = new /obj/structure/split_outdoor_unit(locate(25, 25, 1))
	room_climate_probe_assert(!condenser.can_serve(locate(25, 25, 1)) && far, "line_reach")
	qdel(condenser)
	room_climate_probe_assert(!wall_unit.outdoor, "lost_outdoor")

/world/New()
	OpenPort("none")
	var/error = null
	try
		room_climate_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = room_climate_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
