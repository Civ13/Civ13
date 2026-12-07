// Tank crew instruments (code/modules/1713/machinery/modular_vehicles/tank_crew_hud.dm,
// code/_onclick/hud/hud_tanks.dm) and the turret fixes in code/modules/1713/siege/turret.dm:
// a hand-assembled tank with a built turret, a cannon, a machine gun and all
// four seats; who sits where, what each panel reads and shows, the aim range
// kept within the weapon's reach, the breech button and the trigger.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
// A HUD without a client: the real New() puts plane masters on a screen.
/datum/hud/tank_probe/New(mob/owner)
	mymob = owner
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/beach/sand)

/proc/crew_person(turf/T)
	var/mob/living/human/naval_probe/H = new(T)
	H.hud_used = new /datum/hud/tank_probe(H)
	return H

// Sits H in a seat without the seat's own buckling, which opens windows for a client.
/proc/crew_sit(mob/living/human/H, obj/structure/bed/chair/C)
	H.forceMove(get_turf(C))
	H.buckled = C
	C.buckled_mob = H

/proc/crew_stand(mob/living/human/H)
	var/obj/structure/bed/chair/C = H.buckled
	if (C)
		C.buckled_mob = null
	H.buckled = null

/proc/crew_tile(mob/living/human/H, tile_type)
	for (var/obj/screen/tank/T in H.hud_used.tank_hud)
		if (T.type == tile_type)
			return T
	return null

/proc/naval_checks()
	naval_fixture()
	// The bed of assembly_probe.dm: a 3 by 3 tank with its turret in the middle.
	for (var/dx = 0, dx < 3, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame(locate(10 + dx, 10 + dy, 1))
	var/obj/structure/engine/internal/E = new /obj/structure/engine/internal/gasoline/premade/v6(locate(10, 11, 1))
	E.anchored = FALSE
	new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/fueledgasoline(locate(11, 11, 1))
	var/obj/structure/bed/chair/drivers/D = new(locate(11, 10, 1))
	D.anchored = FALSE
	for (var/turf/T in list(locate(10, 10, 1), locate(12, 10, 1), locate(10, 12, 1), locate(12, 12, 1)))
		new /obj/structure/vehicleparts/movement(T)
	var/obj/structure/vehicleparts/axis/heavy/tank = new(locate(10, 10, 1))
	var/turf/ring = locate(11, 11, 1)
	var/obj/structure/turret/built/turret = new(ring)
	var/obj/structure/cannon/modern/tank/gun = new(ring)
	var/obj/structure/bed/chair/gunner/gseat = new(ring)
	var/obj/structure/bed/chair/loader/lseat = new(ring)
	var/obj/structure/bed/chair/commander/cseat = new(ring)
	var/obj/item/weapon/gun/projectile/automatic/stationary/dshk/hmg = new(ring)
	tank.name = "Ox"
	var/why = tank.assemble(NORTH)
	naval_check(isnull(why) && turret.gunner_seat == gseat && turret.loader_seat == lseat && turret.commander_seat == cseat && (gun in turret.weapons) && (hmg in turret.weapons), "the tank assembles with its cannon, machine gun and three turret seats ([why])")
	naval_check(istype(turret.commander_seat, /obj/structure/bed/chair/commander), "the commander's seat is a commander's seat")

	// ---- Stations ----
	var/mob/living/human/naval_probe/ann = crew_person(locate(20, 20, 1))
	naval_check(isnull(tank_crew_station(ann)), "standing on the sand is no station")
	crew_sit(ann, D)
	var/list/S = tank_crew_station(ann)
	naval_check(S && S[1] == TANK_STATION_DRIVER && S[2] == tank && isnull(S[3]), "the driver's seat is the driver's station of this tank")
	var/list/R = tank_crew_reading(S[1], S[2], S[3])
	naval_check(R["engine"] == "off" && R["fuel"] > 0 && R["fuel"] <= 1 && R["speed"] == 0, "the driver reads the engine off and fuel in the tank ([R["engine"]], [R["fuel"]])")
	ann.hud_used.watch_tank_station(ann)
	naval_check(ann.hud_used.tank_hud.len == 5 && crew_tile(ann, /obj/screen/tank/display) && crew_tile(ann, /obj/screen/tank/fuel) && crew_tile(ann, /obj/screen/tank/hull) && crew_tile(ann, /obj/screen/tank/engine) && crew_tile(ann, /obj/screen/tank/notes), "the driver gets fuel, hull, engine, notes and the display button ([ann.hud_used.tank_hud.len])")
	var/obj/screen/tank/fuel/fuel_tile = crew_tile(ann, /obj/screen/tank/fuel)
	naval_check(fuel_tile && fuel_tile.screen_loc == "13,13" && findtext(fuel_tile.shown_overlays, "needle_"), "the fuel gauge sits under the driving buttons with its needle ([fuel_tile ? fuel_tile.shown_overlays : null])")
	var/obj/screen/tank/notes/notes = crew_tile(ann, /obj/screen/tank/notes)
	naval_check(notes && findtext(notes.maptext, "ENGINE OFF"), "the driver's notes say the engine is off")

	// Armour and tracks.
	var/obj/structure/vehicleparts/frame/left_frame = vehicle_assembly_frame(locate(10, 11, 1), tank)
	var/obj/structure/vehicleparts/frame/front_frame = vehicle_assembly_frame(locate(11, 12, 1), tank)
	left_frame.w_left = list("hull_left", TRUE, TRUE, 50, 50, FALSE, FALSE, FALSE)
	front_frame.w_front = list("hull_front", TRUE, TRUE, 80, 20, FALSE, FALSE, FALSE)
	var/list/hull = tank.tank_hud_hull()
	naval_check(hull["left"] == 0 && hull["front"] == 2 && isnull(hull["right"]), "an intact left side reads green and a battered front red ([json_encode(hull)])")
	left_frame.w_left[5] = -5
	left_frame.try_destroy()
	hull = tank.tank_hud_hull()
	naval_check(hull["left"] == 3, "a wall shot through reads breached ([json_encode(hull)])")
	var/obj/structure/vehicleparts/movement/west_track = null
	for (var/obj/structure/vehicleparts/movement/MV in tank.wheels)
		if (!west_track || MV.x < west_track.x)
			west_track = MV
	west_track.broken = TRUE
	var/list/gear = tank.tank_hud_running_gear()
	naval_check(gear["left"] && !gear["right"], "facing north, a broken west track is the left one")
	ann.hud_used.refresh_tank_hud()
	var/obj/screen/tank/hull/hull_tile = crew_tile(ann, /obj/screen/tank/hull)
	naval_check(findtext(hull_tile.shown_overlays, "hull_left_3") && findtext(hull_tile.shown_overlays, "hull_front_2") && findtext(hull_tile.shown_overlays, "track_left_out"), "the hull diagram shows them ([hull_tile.shown_overlays])")
	naval_check(findtext(notes.maptext, "LEFT TRACK OUT") && findtext(notes.maptext, "LEFT BREACHED"), "and the notes name them")
	west_track.broken = FALSE

	// ---- The gunner ----
	var/mob/living/human/naval_probe/bob = crew_person(locate(20, 21, 1))
	crew_sit(bob, gseat)
	turret.gunner = bob
	bob.hud_used.watch_tank_station(bob)
	naval_check(bob.hud_used.tank_station == TANK_STATION_GUNNER && bob.hud_used.tank_turret == turret && bob.hud_used.tank_axis == tank && bob.hud_used.tank_hud.len == 11, "the gunner's seat puts up the gunner's eleven tiles ([bob.hud_used.tank_hud.len])")
	turret.selected_weapon = (gun in turret.weapons) ? turret.weapons.Find(gun) : 1
	turret.azimuth = 90
	R = tank_crew_reading(TANK_STATION_GUNNER, tank, turret)
	naval_check(R["bearing"] == 90, "a gun laid east on a tank facing north bears 90 ([R["bearing"]])")
	bob.hud_used.refresh_tank_hud()
	var/obj/screen/tank/bearing/dial = crew_tile(bob, /obj/screen/tank/bearing)
	naval_check(dial.shown_overlays == "gun_4", "the bearing dial points right ([dial.shown_overlays])")
	tank.dir = EAST
	naval_check(turret.tank_hud_bearing(tank) == 0, "with the tank turned east the gun bears dead ahead")
	tank.dir = NORTH

	// Aim range.
	turret.set_target_distance(500)
	naval_check(turret.distance == gun.maxrange, "the cannon cannot be aimed past its reach ([turret.distance] of [gun.maxrange])")
	turret.set_target_distance(1)
	naval_check(turret.distance == 5, "nor closer than five tiles")
	for (var/i = 1, i <= 40, i++)
		turret.increase_target_distance(1)
	naval_check(turret.distance == gun.maxrange, "holding the range key stops at the cannon's reach")
	var/cannon_slot = turret.selected_weapon
	turret.switch_weapon()
	naval_check(turret.weapons[turret.selected_weapon] == hmg && turret.max_aim_distance() == TURRET_GUN_AIM_DISTANCE && turret.distance <= TURRET_GUN_AIM_DISTANCE, "the machine gun reaches [TURRET_GUN_AIM_DISTANCE] tiles")
	turret.selected_weapon = cannon_slot
	turret.set_target_distance(turret.distance)
	naval_check(turret.distance == gun.maxrange, "back on the cannon the aim comes back within its reach ([turret.distance])")
	var/obj/screen/tank/range/range_tile = crew_tile(bob, /obj/screen/tank/range)
	bob.hud_used.refresh_tank_hud()
	naval_check(findtext(range_tile.maptext, ">[gun.maxrange]<"), "the range window shows it")

	// Breech and trigger.
	var/obj/screen/tank/breech/breech_tile = crew_tile(bob, /obj/screen/tank/breech)
	naval_check(breech_tile.shown_overlays == "breech_empty" && findtext(notes_text(bob), "EMPTY"), "an empty cannon shows an empty breech")
	naval_check(!turret.cycle_breech(bob), "an empty hand-loaded cannon has nothing to take out")
	var/obj/item/cannon_ball/shell/tank/shell = new(turret)
	gun.loaded += shell
	bob.hud_used.refresh_tank_hud()
	naval_check(breech_tile.shown_overlays == "breech_loaded" && findtext(notes_text(bob), uppertext(copytext(shell.name, 1, 10))), "a loaded cannon shows the round ([shell.name])")
	naval_check(turret.breech_button_label() == "Unload", "the panel's breech button says Unload for a hand-loaded cannon")
	var/mob/living/human/naval_probe/stranger = crew_person(get_turf(turret))
	naval_check(!turret.cycle_breech(stranger) && (shell in gun.loaded), "a stranger cannot work the breech")
	naval_check(turret.cycle_breech(bob) && !(shell in gun.loaded) && get_turf(shell) == get_turf(bob), "the gunner takes the round out at their feet")
	var/old_selected = turret.selected_weapon
	turret.selected_weapon = 99
	turret.is_firing = TRUE
	turret.fire()
	naval_check(!turret.is_firing, "firing with no weapon selected lets go of the trigger")
	turret.selected_weapon = old_selected

	// ---- Loader and commander ----
	var/mob/living/human/naval_probe/cat = crew_person(locate(20, 22, 1))
	crew_sit(cat, lseat)
	turret.loader = cat
	cat.hud_used.watch_tank_station(cat)
	naval_check(cat.hud_used.tank_station == TANK_STATION_LOADER && cat.hud_used.tank_hud.len == 3, "the loader gets the breech, notes and the display button")
	var/obj/structure/shellrack/rack = new(ring)
	new /obj/item/cannon_ball/shell/tank(rack.storage)
	new /obj/item/cannon_ball/shell/tank(rack.storage)
	cat.hud_used.refresh_tank_hud()
	naval_check(findtext(notes_text(cat), "2 IN RACKS"), "the loader counts the rounds within reach ([notes_text(cat)])")
	var/mob/living/human/naval_probe/dan = crew_person(locate(20, 23, 1))
	crew_sit(dan, cseat)
	turret.commander = dan
	dan.hud_used.watch_tank_station(dan)
	naval_check(dan.hud_used.tank_station == TANK_STATION_COMMANDER && dan.hud_used.tank_hud.len == 8, "the commander gets bearing, hull, crew, fuel, breech, engine, notes and the display button ([dan.hud_used.tank_hud.len])")
	bob.stat = UNCONSCIOUS
	R = tank_crew_reading(TANK_STATION_COMMANDER, tank, turret)
	var/list/crew = R["crew"]
	naval_check(crew[TANK_STATION_DRIVER] == "fit" && crew[TANK_STATION_GUNNER] == "down" && crew[TANK_STATION_LOADER] == "fit" && crew[TANK_STATION_COMMANDER] == "fit", "the commander sees the gunner down and the rest fit ([json_encode(crew)])")
	dan.hud_used.refresh_tank_hud()
	var/obj/screen/tank/crew/crew_tile_obj = crew_tile(dan, /obj/screen/tank/crew)
	naval_check(findtext(crew_tile_obj.shown_overlays, "crew_gunner_2") && findtext(crew_tile_obj.shown_overlays, "crew_driver_1"), "the crew lamps show it ([crew_tile_obj.shown_overlays])")
	naval_check(findtext(notes_text(dan), "GUNNER DOWN") && findtext(notes_text(dan), "GUN 090"), "and the commander's notes say so with the gun's bearing")
	bob.hud_used.watch_tank_station(bob)
	naval_check(!bob.hud_used.tank_hud.len && isnull(bob.hud_used.tank_station), "a gunner knocked out loses the panel")
	bob.stat = CONSCIOUS

	// Changing seats and leaving.
	crew_stand(cat)
	crew_sit(cat, D)
	crew_stand(ann)
	cat.hud_used.watch_tank_station(cat)
	naval_check(cat.hud_used.tank_station == TANK_STATION_DRIVER && cat.hud_used.tank_hud.len == 5, "moving to the driver's seat swaps the panel")
	ann.hud_used.watch_tank_station(ann)
	naval_check(!ann.hud_used.tank_hud.len, "getting up takes it down")

	// A burst of changes redraws once, shortly after.
	turret.tank_hud_poke()
	turret.tank_hud_poke()
	naval_check(turret.tank_hud_pending, "a poke waits to redraw")
	// The fixture runs no timer subsystem: the timer's callback is called here.
	turret.tank_hud_redraw()
	naval_check(!turret.tank_hud_pending, "and redraws when its timer fires")

	// Using the held wheel on the seat returns it before asking to unbuckle.
	crew_stand(cat)
	cat.species = new /datum/species/human
	cat.body_build = new /datum/body_build
	var/obj/item/vehicleparts/wheel/modular/steering = D.wheel
	naval_check(D.buckle_mob(cat) && steering.loc == cat && tank.driver == cat, "the driver buckles in and takes the wheel")
	E.on = TRUE
	tank.moving = TRUE
	tank.currentspeed = 2
	D.attackby(steering, cat)
	naval_check(!cat.buckled && !D.buckled_mob && !tank.driver && steering.loc == D, "using the wheel on the seat dismounts the driver and returns the wheel")
	naval_check(!E.on && !tank.moving && tank.currentspeed == 0, "dismounting with the steering wheel stops the engine and vehicle")
	naval_check(D.buckle_mob(cat) && steering.loc == cat && tank.driver == cat, "the driver can buckle back in and take control again")
	E.on = TRUE
	tank.moving = TRUE
	tank.currentspeed = 2
	D.user_unbuckle_mob(cat)
	naval_check(!E.on && !tank.moving && tank.currentspeed == 0 && steering.loc == D, "direct unbuckling still returns the wheel and stops the vehicle")

	// Aircraft keep their own row.
	var/obj/structure/bed/chair/drivers/plane_seat = new(locate(30, 30, 1))
	plane_seat.axis = new /obj/structure/vehicleparts/axis/aircraft(locate(30, 31, 1))
	crew_sit(ann, plane_seat)
	naval_check(isnull(tank_crew_station(ann)), "a pilot's seat is no tank station")

/proc/notes_text(mob/living/human/H)
	var/obj/screen/tank/notes/N = crew_tile(H, /obj/screen/tank/notes)
	return N ? N.maptext : ""

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
