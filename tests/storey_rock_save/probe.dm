// Full-source probe: rock faces are not saved (storey_rock.dm, brief H of the
// underground storeys plan). A real world save and load (Save_World, ClearMap,
// the level load, the metadata restore, restore_rock_faces_after_load) on a
// small synthetic land with galleries dug at two depths:
// - a face the seed makes is not saved, and comes back after load round every
//   dug tile with the same vein, on the same storey, once per tile;
// - fallen rock (a face that differs from fresh) is saved and comes back as it was;
// - bedrock at the map's edge comes back;
// - the era that gates the veins is restored before the faces are made again;
// - a save from before (every face saved) still loads: no face twice, the
//   fresh ones stop being saved and one with a vein the rock no longer rolls is kept;
// - mining after load opens the rock and makes new faces.
// All disk IO is in the runner's disposable directory. No production save is read.
/world
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf/floor
	area = /area
	sleep_offline = FALSE
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	return ..("none")

/world/IsBanned(key, address, computer_id, type, real_bans_only)
	return list("reason" = "Isolated rock face save fixture")

var/rock_save_checks = 0
var/rock_save_error = null
var/list/rock_save_receipt = list()

// A failure is also kept in rock_save_error: past a sleep (the save and load
// sleep) a thrown exception may not reach the probe's catch.
/proc/rock_save_assert(ok, label)
	rock_save_checks++
	if (!ok)
		if (!rock_save_error)
			rock_save_error = label
		throw EXCEPTION(label)

/// Returns each face on the map as "x,y,storey" = "vein|bedrock|rubble|should_save", and fails on a tile with two faces of one storey.
/proc/rock_save_faces()
	. = list()
	for (var/obj/structure/rock_face/F in world)
		if (QDELETED(F) || !isturf(F.loc))
			continue
		var/key = "[F.x],[F.y],[F.storey_fitting]"
		rock_save_assert(!(key in .), "two faces on one tile and storey: [key]")
		.[key] = "[F.vein]|[F.bedrock]|[F.rubble]"

/proc/rock_save_floors()
	. = list()
	for (var/obj/structure/loft/cellar/rock/R in world)
		if (!QDELETED(R) && isturf(R.loc))
			. += "[R.x],[R.y],[R.storey]"

/// TRUE when lists a and b hold the same entries, in any order.
/proc/rock_save_same(list/a, list/b)
	if (a.len != b.len)
		return FALSE
	var/list/seen = list()
	for (var/k in a)
		seen[k] = TRUE
	for (var/k in b)
		if (!seen[k])
			return FALSE
	return TRUE

/proc/rock_save_saved_faces()
	. = 0
	for (var/obj/structure/rock_face/F in world)
		if (!QDELETED(F) && F.should_save)
			.++

/// Returns the bytes of every file of the current save.
/proc/rock_save_bytes()
	. = 0
	for (var/name in flist("map_saves/"))
		if (copytext(name, length(name)) != "/")
			. += length(file("map_saves/[name]"))

/// Saves the world, clears it and loads it back as a restart does. Returns the save's size in bytes.
/proc/rock_save_roundtrip(label, compiled_age)
	var/age = map.ordinal_age
	rock_save_assert(map_storage.Save_World(), "save [label]: [map_storage.last_error]")
	. = rock_save_bytes()
	var/datum/persistence_world_operation/operation = begin_persistence_operation(map_storage, "load")
	rock_save_assert(operation && map_storage.validate_world_save(), "preflight [label]: [map_storage.last_error]")
	map_storage.suspend_durable_world()
	map_storage.ClearMap()
	rock_save_assert(!length(rock_save_faces()) && !length(rock_save_floors()), "cleared [label]")
	// A restart starts from the compiled map: the saved era comes back with the metadata, after the levels.
	map.ordinal_age = compiled_age
	rock_save_assert(map_storage.run_world_operation("load", operation), "levels [label]: [map_storage.last_error]")
	rock_save_assert(map_storage.load_map_metadata(), "metadata [label]")
	rock_save_assert(map.ordinal_age == age, "era restored [label]")
	map_storage.restore_durable_world()
	var/started = world.timeofday
	map_storage.restore_rock_faces_after_load()
	rock_save_receipt["[label]_restore_ds"] = world.timeofday - started
	rock_save_assert(operation.finish(TRUE), "ownership released [label]")

/proc/rock_save_run()
	season = "SPRING"
	map = new /obj/map_metadata/nomads(locate(1, 1, 1))
	map.durable_timer_queue().cancel_all()
	map.persistence = TRUE
	// Iron is gated on the era: the compiled era (0) has none, the saved one (3) has.
	map.ordinal_age = 3
	map.rock_caverns = FALSE
	rock_save_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// A chamber and a tunnel at storey -3, a gallery at -9, and one dug against the map's edge.
	for (var/x in 10 to 14)
		for (var/y in 10 to 13)
			rock_storey_open(locate(x, y, 1), -3)
	for (var/x in 15 to 24)
		rock_storey_open(locate(x, 12, 1), -3)
	for (var/x in 20 to 26)
		for (var/y in 20 to 22)
			rock_storey_open(locate(x, y, 1), -9)
	for (var/y in 2 to 6)
		rock_storey_open(locate(2, y, 1), -3)
	// An old cellar dug down into the rock before the rock was there gets its faces too.
	storey_cellar_lay(locate(30, 30, 1), -4)
	rock_faces_around(locate(30, 30, 1), -4)
	// Fallen rock in the tunnel: it differs from fresh, so the save keeps it.
	var/turf/fall = locate(20, 12, 1)
	var/obj/structure/rock_face/rubble = rock_storey_fill(fall, -3)
	rock_save_assert(rubble.rubble && rubble.should_save, "fallen_rock_is_saved")

	var/list/faces = rock_save_faces()
	var/list/floors = rock_save_floors()
	var/fresh = 0
	var/iron = 0
	var/bedrock = 0
	for (var/obj/structure/rock_face/F in world)
		if (QDELETED(F))
			continue
		if (!F.rubble)
			fresh++
			rock_save_assert(!F.should_save, "fresh_face_not_saved [F.x],[F.y],[F.storey_fitting]")
		if (F.vein == "iron")
			iron++
		if (F.bedrock)
			bedrock++
	rock_save_assert(fresh > 80 && iron > 0 && bedrock > 0, "fixture_has_fresh_iron_and_bedrock_faces [fresh] [iron] [bedrock]")
	rock_save_receipt["faces"] = faces.len
	rock_save_receipt["floors"] = floors.len

	// The new save: only fallen rock is in it.
	var/new_bytes = rock_save_roundtrip("new", 0)
	rock_save_assert(rock_save_same(rock_save_floors(), floors), "floors_back")
	var/list/after = rock_save_faces()
	rock_save_assert(after.len == faces.len, "every_face_back [after.len]/[faces.len]")
	for (var/key in faces)
		rock_save_assert(after[key] == faces[key], "same_face [key]: [faces[key]] -> [after[key]]")
	rubble = rock_face_at(fall, -3)
	rock_save_assert(rubble && rubble.rubble && rubble.should_save && !rubble.vein && rubble.name == "fallen rock", "fallen_rock_back")
	rock_save_assert(rock_save_saved_faces() == 1, "only_fallen_rock_saved")
	for (var/obj/structure/rock_face/F in world)
		if (!QDELETED(F))
			rock_save_assert(rock_face_here(F.loc, F.storey_fitting) && F.invisibility == storey_hide_level(F.storey_fitting) && F.density, "face_indexed_and_hidden [F.x],[F.y],[F.storey_fitting]")
	rock_save_assert(!rock_faces_loaded, "loaded_faces_sorted")

	// Mining after load: the face goes, new faces form past it.
	var/turf/east = locate(25, 12, 1)
	rock_save_assert(rock_face_at(east, -3) && !rock_face_at(locate(26, 12, 1), -3), "tunnel_end_before")
	rock_storey_open(east, -3)
	rock_save_assert(!rock_face_at(east, -3) && rock_face_at(locate(26, 12, 1), -3) && istype(loft_at(east, -3), /obj/structure/loft/cellar/rock), "mining_after_load")
	faces = rock_save_faces()
	floors = rock_save_floors()

	// A save from before: every face saved.
	for (var/obj/structure/rock_face/F in world)
		F.should_save = TRUE
	// One face whose vein the rock no longer rolls (the era or the continent changed since).
	var/turf/odd = locate(9, 10, 1)
	var/obj/structure/rock_face/odd_face = rock_face_at(odd, -3)
	rock_save_assert(odd_face && rock_face_vein_at(odd, -3) != "diamond", "odd_face_found")
	odd_face.vein = "diamond"
	odd_face.rock_face_look()
	faces["9,10,-3"] = "diamond|0|0"
	var/old_bytes = rock_save_roundtrip("legacy", 0)
	rock_save_assert(rock_save_same(rock_save_floors(), floors), "legacy_floors_back")
	after = rock_save_faces()
	rock_save_assert(after.len == faces.len, "legacy_every_face_once [after.len]/[faces.len]")
	for (var/key in faces)
		rock_save_assert(after[key] == faces[key], "legacy_same_face [key]: [faces[key]] -> [after[key]]")
	odd_face = rock_face_at(odd, -3)
	rock_save_assert(odd_face.vein == "diamond" && odd_face.should_save, "changed_vein_kept")
	for (var/obj/structure/rock_face/F in world)
		if (!QDELETED(F))
			rock_save_assert(F.overlays.len == (F.vein ? 1 : 0), "vein_streak_drawn [F.x],[F.y],[F.storey_fitting]")
	rock_save_assert(rock_save_saved_faces() == 2, "legacy_fresh_faces_stop_saving")

	// The next save after a legacy load is the small one again.
	var/next_bytes = rock_save_roundtrip("after_legacy", 0)
	after = rock_save_faces()
	rock_save_assert(after.len == faces.len && after["9,10,-3"] == "diamond|0|0", "after_legacy_faces")
	rock_save_receipt["save_bytes_faces_left_out"] = new_bytes
	rock_save_receipt["save_bytes_all_faces"] = old_bytes
	rock_save_receipt["save_bytes_after_legacy"] = next_bytes
	rock_save_receipt["bytes_per_fresh_face"] = round((old_bytes - next_bytes) / max(1, faces.len - 2), 0.1)
	rock_save_assert(old_bytes > next_bytes, "smaller_save")
	// A kept face saves no picture: its streak of ore is drawn again on load.
	rock_save_assert(next_bytes - new_bytes < 8192, "kept_face_saves_no_picture [next_bytes - new_bytes]")
	rock_save_receipt["finished"] = TRUE

var/rock_save_done = FALSE

// The save and load sleep between steps, and a proc that sleeps without its
// caller waiting would let world/New write a result before the checks end, so
// the run reports through rock_save_done and world/New waits for it.
/proc/rock_save_main()
	set waitfor = FALSE
	try
		config = new
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
		ticker = new /datum/controller/gameticker
		processes.time_of_day = new
		processes.weather = new
		processes.garbage = new
		processes.garbage.setup()
		time_of_day = "Morning"
		times_of_day = list("Morning")
		game_hour = 9
		global.game_id = "rock-face-save-fixture"
		rock_save_run()
	catch (var/exception/probe_error)
		if (!rock_save_error)
			rock_save_error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	rock_save_done = TRUE

/world/New()
	OpenPort("none")
	rock_save_main()
	var/waited = 0
	while (!rock_save_done && waited < 2400)
		sleep(1)
		waited++
	var/error = rock_save_error
	if (!error && !rock_save_receipt["finished"])
		error = "probe did not finish"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	rock_save_receipt["checks"] = rock_save_checks
	rock_save_receipt["error"] = error
	rock_save_receipt["byond_build"] = world.byond_build
	text2file(json_encode(rock_save_receipt), "receipt.json")
	del(world)
