// Cable grids across a whole-world save/load (cables.dm, cables_types.dm):
// a straight run, a branch joined by a secured connector and a generator at
// one end must form one grid again after load, so supply reaches the far end.
/obj/map_metadata/cable_reload_fixture/New()
	return

/obj/structure/civ_generator/cable_reload_fixture
	name = "fixture generator"
	min_age = 0

/obj/structure/civ_generator/cable_reload_fixture/rated_output()
	return 10

/proc/cable_reload_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "cable_reload_result.txt")
		del(world)
		sleep(1)

/proc/cable_reload_piece(x, y, shape)
	for (var/obj/structure/cable/C in locate(x, y, 1))
		if (C.tiledir == shape)
			return C
	return null

/proc/cable_reload_joined(obj/structure/cable/A, obj/structure/cable/B)
	return A && B && (B in A.connections) && (A in B.connections)

/proc/cable_reload_strung()
	. = 0
	for (var/obj/structure/phonecable/C in locate(1, 5, 1))
		if (!QDELETED(C))
			.++

// How many things of a type stand on a tile or in a holder.
/proc/cable_reload_count(atom/where, path)
	. = 0
	for (var/atom/movable/A in where)
		if (!QDELETED(A) && istype(A, path))
			.++

// What a turret, a machine gun seat and a motorcycle are built with must come
// back once, linked to each other, however often the world is saved.
/proc/cable_reload_check_fitted(when, engine_power)
	var/turf/T = locate(2, 4, 1)
	var/obj/structure/turret/t34/tank = locate() in T
	cable_reload_check(tank, "[when], the turret is there")
	cable_reload_check(cable_reload_count(T, /obj/structure/bed/chair/gunner) == 1 && cable_reload_count(T, /obj/structure/bed/chair/loader) == 1, "[when], the turret has one seat of each kind ([cable_reload_count(T, /obj/structure/bed/chair)] seats)")
	var/obj/structure/bed/chair/gunner/seat = locate() in T
	cable_reload_check(tank.gunner_seat == seat && seat.turret == tank && seat.controls && seat.controls.turret == tank, "[when], the turret, its gunner's seat and the controls are linked")
	cable_reload_check(tank.weapons.len == 2 && tank.contents.len == 2, "[when], the turret has its two guns ([tank.weapons.len], [tank.contents.len])")
	var/obj/structure/bed/chair/mgunner/dt28/course = locate() in locate(3, 1, 1)
	cable_reload_check(course?.mg && course.mg.loc == course && course.mg.mount == course && course.contents.len == 1, "[when], the machine gun seat has its one gun ([course?.contents.len])")
	course = locate() in locate(2, 1, 1)
	cable_reload_check(course && !course.contents.len, "[when], a seat whose gun was taken has no new one ([course?.contents.len])")
	var/obj/structure/vehicle/motorcycle/m125/bike = locate() in locate(1, 4, 1)
	cable_reload_check(bike?.dwheel && bike.dwheel.origin == bike, "[when], the handlebars belong to the motorcycle")
	cable_reload_check(cable_reload_count(bike, /obj/structure/engine) == 1 && bike.engine.loc == bike && bike.engine.fueltank == bike.fueltank, "[when], the motorcycle has one engine, joined to its tank ([cable_reload_count(bike, /obj/structure/engine)])")
	if (engine_power)
		cable_reload_check(bike.engine.maxpower == engine_power, "[when], the engine is as strong as it was ([bike.engine.maxpower], was [engine_power])")
	return bike.engine.maxpower

/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 5
	maxz = 1
	fps = 20
	turf = /turf
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Cable reload fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "cable_reload_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/cable_reload_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.ordinal_age = 8
	season = "SUMMER"
	cable_autolink_holds = 0
	// With the stream shim and helper beside the .dmb (run.py --stream), the
	// levels save in the stream format live worlds use (level_stream.dm).
	var/stream = fexists("libsavestream.so") || fexists("savestream.dll")
	if (stream)
		map_storage.stream_level_saves_override = TRUE
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	// Generator on (1,2); a straight run east to (4,2); a vertical branch
	// (4,2)-(4,4) joined to the run by a secured connector on (4,2).
	var/list/run = list()
	for (var/x in 1 to 4)
		var/obj/structure/cable/C = new /obj/structure/cable(locate(x, 2, 1))
		C.set_cable_shape(EAST, WEST)
		C.link_end_neighbors()
		run += C
	var/list/branch = list()
	for (var/y in 2 to 4)
		var/obj/structure/cable/C = new /obj/structure/cable(locate(4, y, 1))
		C.set_cable_shape(NORTH, SOUTH)
		C.link_end_neighbors()
		branch += C
	var/obj/item/connector/secured/J = new(locate(4, 2, 1))
	J.connect_cables()
	var/obj/structure/civ_generator/cable_reload_fixture/G = new(locate(1, 2, 1))
	G.anchored = TRUE
	cable_reload_check(G.map_cable_attach(run[1]), "the generator attaches to its cable")
	G.enabled = TRUE
	G.settle_generation()
	var/obj/structure/cable/far = branch[3]
	cable_reload_check(far.powerflow == 10, "before saving, supply reaches the far end of the branch ([far.powerflow])")

	// Gaia came back from a save with every cable linked to nothing: save the
	// grid with its links already gone, so only rebuilding them on load can
	// make it whole.
	for (var/obj/structure/cable/C in run + branch)
		C.connections.Cut()
	J.connections.Cut()
	J.turflist.Cut()
	J.junction_pairs.Cut()
	G.powersource = null

	// Utility poles string one cable a gap, also over a save that holds repeats.
	for (var/x in list(1, 4))
		new /obj/structure/phoneline(locate(x, 5, 1))
	cable_reload_check(cable_reload_strung() == 1, "two poles string one cable ([cable_reload_strung()])")
	new /obj/structure/phonecable/horizontal(locate(1, 5, 1))
	var/obj/structure/radiorecorder/tape = new(locate(6, 1, 1))
	tape.on = TRUE
	tape.storedphrases += "testing"
	var/obj/structure/radio/set_beside = new(locate(5, 1, 1))
	set_beside.transmitter = TRUE
	set_beside.transmitter_on = TRUE
	set_beside.powerneeded = 0

	new /obj/structure/turret/t34(locate(2, 4, 1))
	new /obj/structure/bed/chair/mgunner/dt28(locate(3, 1, 1))
	var/obj/structure/bed/chair/mgunner/dt28/stripped = new(locate(2, 1, 1))
	qdel(stripped.mg)
	new /obj/structure/vehicle/motorcycle/m125(locate(1, 4, 1))
	sleep(5)
	var/engine_power = cable_reload_check_fitted("before saving", null)
	// Earlier loads left engines weaker each time; this one must come back whole.
	var/obj/structure/vehicle/motorcycle/m125/bike = locate() in locate(1, 4, 1)
	bike.engine.maxpower *= 0.125

	cable_reload_check(map_storage.Save_World(), "production whole-world export succeeds: [map_storage.last_error]")
	cable_reload_check(map_storage.validate_world_save(), "production preflight accepts the save: [map_storage.last_error]")
	map_storage.ClearMap()
	sleep(1)
	cable_reload_check(map_storage.Load_World(), "production whole-world import succeeds: [map_storage.last_error]")
	sleep(10)
	cable_reload_check_fitted("after load", engine_power)

	var/obj/structure/cable/r1 = cable_reload_piece(1, 2, "horizontal")
	var/obj/structure/cable/r2 = cable_reload_piece(2, 2, "horizontal")
	var/obj/structure/cable/r3 = cable_reload_piece(3, 2, "horizontal")
	var/obj/structure/cable/r4 = cable_reload_piece(4, 2, "horizontal")
	var/obj/structure/cable/b2 = cable_reload_piece(4, 2, "vertical")
	var/obj/structure/cable/b3 = cable_reload_piece(4, 3, "vertical")
	var/obj/structure/cable/b4 = cable_reload_piece(4, 4, "vertical")
	cable_reload_check(r1 && r2 && r3 && r4 && b2 && b3 && b4, "every cable piece is restored")
	cable_reload_check(cable_reload_joined(r1, r2) && cable_reload_joined(r2, r3) && cable_reload_joined(r3, r4), "the straight run is joined end to end after load")
	cable_reload_check(cable_reload_joined(b2, b3) && cable_reload_joined(b3, b4), "the branch is joined end to end after load")
	cable_reload_check(cable_reload_joined(r4, b2), "the secured connector joins the run and the branch after load")
	G = locate(/obj/structure/civ_generator/cable_reload_fixture) in locate(1, 2, 1)
	cable_reload_check(G && G.powersource == r1, "the generator rejoins its cable after load")
	G.enabled = TRUE
	G.settle_generation()
	cable_reload_check(b4.powerflow == 10, "after load, supply reaches the far end of the branch ([b4.powerflow])")
	cable_reload_check(cable_reload_strung() == 1, "after load, the gap still has one cable ([cable_reload_strung()])")
	tape = locate(/obj/structure/radiorecorder) in locate(6, 1, 1)
	// The world's error hook fails the probe if playing with no speaker is an error.
	cable_reload_check(tape && tape.on && tape.bdrunning && !tape.owner, "a recorder left on keeps running after load without its speaker")
	// The live repair joins a grid whose links went missing at runtime.
	for (var/obj/structure/cable/C in list(r1, r2, r3, r4, b2, b3, b4))
		C.connections -= list(r1, r2, r3, r4, b2, b3, b4)
	J = locate(/obj/item/connector/secured) in locate(4, 2, 1)
	J.turflist.Cut()
	J.junction_pairs.Cut()
	cable_reload_check(relink_world_wiring() == 7, "the live repair links every cable")
	cable_reload_check(cable_reload_joined(r1, r2) && cable_reload_joined(r3, r4) && cable_reload_joined(r4, b2) && cable_reload_joined(b3, b4), "the live repair joins the run, the junction and the branch")
	G.settle_generation()
	cable_reload_check(b4.powerflow == 10, "after the live repair, supply reaches the far end of the branch ([b4.powerflow])")
	// A machine up on a storey joins the storey's cable, not the ground's.
	var/obj/structure/cable/ground = new /obj/structure/cable(locate(6, 4, 1))
	ground.set_cable_shape(EAST, WEST)
	var/obj/structure/cable/upstairs = new /obj/structure/cable(locate(6, 4, 1))
	upstairs.set_cable_shape(NORTH, SOUTH)
	upstairs.storey_fitting_put(1)
	var/obj/structure/civ_generator/cable_reload_fixture/high = new(locate(6, 4, 1))
	high.anchored = TRUE
	high.storey_fitting_put(1)
	relink_world_wiring()
	cable_reload_check(high.powersource == upstairs && !(high in ground.connections), "the live repair attaches a machine to the cable on its own storey")
	text2file("PASS: cable grids rejoin after a world save/load[stream ? " (stream level saves)" : ""]", "cable_reload_result.txt")
	del(world)
