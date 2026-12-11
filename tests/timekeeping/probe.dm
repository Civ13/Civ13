// Native probe for timekeeping and lighthouses (code/modules/1713/timekeeping.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/timekeeping/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/tk_probe/New()
	return
/area/tk_indoors
	location = AREA_INSIDE
/area/tk_outdoors
	location = AREA_OUTSIDE
/obj/roof/tk_probe/New()
	// Keep the outdoor area unchanged so this tests the overhead cover itself.
	return
/mob/living/human/tk_fixture
	m_intent = "stealth"
	var/list/heard = list()
/mob/living/human/tk_fixture/New()
	human_mob_list |= src
/mob/living/human/tk_fixture/adaptStat(stat, amount)
	return
/mob/living/human/tk_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/tk_fixture/update_icons()
	return
/mob/living/human/tk_fixture/regenerate_icons()
	return
/proc/tk_heard(mob/living/human/tk_fixture/H, text)
	for (var/line in H.heard)
		if (findtext(line, text))
			return TRUE
	return FALSE
var/tk_failures = 0
var/tk_checks_run = 0
var/tk_runtime_error = FALSE
/proc/tk_check(condition, label)
	tk_checks_run++
	if (!condition)
		tk_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	tk_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/tk_probe
		tk_watch_checks()
		tk_checks()
		tk_clock_reload_checks()
	catch(var/exception/e)
		tk_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = tk_checks_run, "failures" = tk_failures, "runtime_error" = tk_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/tk_watch_checks()
	var/mob/living/human/tk_fixture/reader = new(locate(2, 2, 1))
	var/datum/agent_character/record = new
	record.body = reader
	agent_characters[reader] = record
	var/obj/item/weapon/watch/pocket/watch = new(reader)
	reader.r_hand = watch
	for (var/list/case in list(
		list("Afternoon", 7, "03:00 PM"), list("Afternoon", 8, "03:15 PM"),
		list("Afternoon", 29, "03:30 PM"), list("Afternoon", 45, "03:45 PM"),
		list("Midday", 58, "12:00 PM"), list("Night", 58, "12:00 AM"),
		list("Midday", 118, "01:00 PM"), list("Night", 118, "01:00 AM")))
		time_of_day = case[1]
		game_hour = case[2]
		record.messages.Cut()
		watch.attack_self(reader)
		var/list/notice = record.messages.len ? record.messages[record.messages.len] : null
		tk_check(findtext(notice?["text"], "It is about [case[3]]."), "plain pocket watch at [clock_time()] reads about [case[3]] (got [notice?["text"]])")
	time_of_day = "Midday"
	game_hour = 58
	for (var/movement in list("jewelled", "quartz"))
		watch.jewelled = movement == "jewelled"
		watch.quartz_movement = movement == "quartz"
		record.messages.Cut()
		watch.attack_self(reader)
		var/list/notice = record.messages.len ? record.messages[record.messages.len] : null
		tk_check(findtext(notice?["text"], "It is now 11:58 AM."), "[movement] pocket watch keeps the exact minute")
	var/obj/item/clothing/gloves/watch/watch/wrist = new(reader)
	reader.gloves = wrist
	record.messages.Cut()
	wrist.examine(reader)
	var/saw_time = FALSE
	for (var/list/message in record.messages)
		if (findtext(message["text"], "It is about 12:00 PM."))
			saw_time = TRUE
	tk_check(saw_time, "examining a plain wristwatch gives the same rounded noon reading")

/proc/tk_checks()
	// Rough clock readings.
	time_of_day = "Midday"
	game_hour = 60 // 12:00
	tk_check(rough_clock(60) == "about noon", "noon reads as noon ([rough_clock(60)])")
	time_of_day = "Afternoon"
	game_hour = 35 // 3:35 PM
	tk_check(rough_clock(60) == "about 4 o'clock in the afternoon", "the hour rounds to the nearest ([rough_clock(60)])")
	tk_check(rough_clock(30) == "about half past 3 in the afternoon", "the water clock reads the half hour ([rough_clock(30)])")

	// Sundial: no shadow at night or indoors.
	var/obj/structure/sundial/SD = new(locate(2, 2, 1))
	time_of_day = "Night"
	tk_check(findtext(SD.reading(), "no shadow"), "no shadow at night")
	time_of_day = "Midday"
	var/area/tk_indoors/IN = new
	IN.contents += locate(3, 2, 1)
	var/obj/structure/sundial/SD2 = new(locate(3, 2, 1))
	tk_check(findtext(SD2.reading(), "roof"), "no sun under a roof")
	var/area/tk_outdoors/Yard = new
	var/turf/open_site = locate(8, 3, 1)
	var/turf/roofed_site = locate(9, 3, 1)
	Yard.contents += open_site
	Yard.contents += roofed_site
	Yard.weather = WEATHER_NONE
	var/obj/structure/sundial/open_dial = new(open_site)
	var/obj/structure/sundial/roofed_dial = new(roofed_site)
	tk_check(findtext(open_dial.reading(), "shadow falls"), "the outdoor sundial reads in clear daylight")
	var/obj/structure/lean_to/canopy = new(open_site)
	new /obj/roof/tk_probe(roofed_site)
	tk_check(findtext(open_dial.reading(), "No sun"), "a lean-to blocks the sundial in an outdoor area")
	tk_check(findtext(roofed_dial.reading(), "No sun"), "an overhead roof blocks the sundial even in an outdoor area")
	qdel(canopy)
	tk_check(findtext(open_dial.reading(), "shadow falls"), "a sundial reads again after removing the lean-to")

	// Water clock: fill, read, drain.
	var/obj/structure/water_clock/WC = new(locate(5, 2, 1))
	tk_check(WC.icon_state == "water_clock_empty" && findtext(WC.reading(), "dry"), "an empty water clock is dry")
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new(locate(5, 3, 1))
	B.reagents.add_reagent("water", 50)
	var/mob/living/human/tk_fixture/U = new(locate(5, 4, 1))
	var/obj/item/weapon/reagent_containers/glass/small_pot/pot = new(U)
	pot.reagents.add_reagent("water", 15)
	U.r_hand = pot
	pot.attack_self(U)
	WC.attackby(pot, U)
	tk_check(!pot.is_open_container() && pot.reagents.get_reagent_amount("water") == 15 && WC.water == 0 && WC.icon_state == "water_clock_empty" && !(WC in processing_objects), "a closed water pot neither spends water nor starts the clock")
	if (!WC.water)
		pot.attack_self(U)
		WC.attackby(pot, U)
		tk_check(pot.is_open_container() && !pot.reagents.get_reagent_amount("water") && WC.water == 15, "opening the same pot lets it fill the clock")
	WC.water = 0
	WC.attackby(B, U)
	tk_check(WC.water == 50 && WC.icon_state == "water_clock" && (WC in processing_objects), "filling sets it running")
	tk_check(findtext(WC.reading(), "half past"), "a running water clock reads the half hour")
	WC.water = 1
	WC.drip_seconds = 59
	WC.last_tick = world.time - 20
	WC.process_interval(2)
	tk_check(WC.water == 0 && WC.icon_state == "water_clock_empty", "it runs dry")

	// Hourglass.
	var/obj/item/hourglass/HG = new(locate(6, 2, 1))
	HG.turns = 1
	HG.icon_state = "hourglass_running"
	HG.run_out(2)
	tk_check(HG.icon_state == "hourglass_running", "an old turn's timer doesn't stop a new one")
	HG.run_out(1)
	tk_check(HG.icon_state == "hourglass", "the sand runs out")
	HG.icon_state = "hourglass_running"
	HG.running_until = world.time + 600
	HG.turns = 1
	var/savefile/hourglass_state = new("hourglass.sav")
	hourglass_state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/hourglass_ref = map_storage.BuildVarDirectory(hourglass_state, HG, 1)
	hourglass_state.Flush()
	hourglass_state = null
	hourglass_state = new("hourglass.sav")
	qdel(HG)
	map_storage.clear_bookkeeping()
	var/obj/item/hourglass/loaded_glass = map_storage.Load_Entry(hourglass_state, hourglass_ref, starting_loc = locate(6, 2, 1))
	loaded_glass?.after_load()
	tk_check(loaded_glass && !loaded_glass.running_until && !loaded_glass.turns && loaded_glass.icon_state == "hourglass", "a saved hourglass restores stopped and looks stopped")

	// Tower clock tolls the hour on the bell, heard far off.
	var/obj/structure/tower_clock/TC = new(locate(10, 6, 1))
	var/obj/structure/bell/BL = new(locate(11, 6, 1))
	var/obj/structure/clock_face/CF = new(locate(10, 7, 1))
	tk_check(CF.pixel_y == 32, "a south-facing clock face shows on the wall behind")
	tk_check(findtext(CF.reading(), "stopped"), "a clock face is stopped while the clock is unwound")
	var/mob/living/human/tk_fixture/FAR = new(locate(35, 6, 1))
	TC.wound = 10
	TC.start_running()
	tk_check(findtext(CF.reading(), "hand stands at"), "a wound clock drives the face")
	tk_check(TC.strike(4), "the clock strikes on the bell beside it")
	tk_check(get_dist(FAR, BL) > 7 && BL.ring(4) >= 1, "people far away hear it")

	// Lighthouse beacon.
	var/obj/structure/lighthouse_beacon/LB = new(locate(20, 10, 1))
	var/mob/living/human/tk_fixture/KEEPER = new(locate(20, 9, 1))
	var/obj/item/weapon/flame/lighter/zippo/F = new(KEEPER)
	KEEPER.r_hand = F
	F.lit = TRUE
	var/datum/agent_character/transcript = new
	transcript.body = KEEPER
	agent_characters[KEEPER] = transcript
	F.resolve_attackby(LB, KEEPER)
	agent_characters -= KEEPER
	var/got_fuel_hint = FALSE
	for (var/list/message in transcript.messages)
		if (findtext(message["text"], "has no fuel") && findtext(message["text"], "wood, coal or charcoal"))
			got_fuel_hint = TRUE
	tk_check(got_fuel_hint, "trying to light an empty beacon tells the keeper how to fuel it")
	tk_check(!LB.lit && !LB.light_range && LB.fuel == 0, "an empty beacon stays dark")
	qdel(transcript)
	var/obj/item/stack/ore/coal/C = new(get_turf(KEEPER))
	C.amount = 5
	LB.attackby(C, KEEPER)
	tk_check(LB.fuel == 20 && C.amount == 4, "coal fuels the beacon")
	F.resolve_attackby(LB, KEEPER)
	tk_check(LB.lit && LB.icon_state == "beacon_lit" && LB.is_open_flame(), "lit, it shows and burns")
	var/mob/living/human/tk_fixture/SAILOR = new(locate(30, 2, 1))
	var/turf/ST = get_turf(SAILOR)
	ST.ChangeTurf(/turf/floor/beach/water/deep)
	time_of_day = "Night"
	tk_check(LB.shine() == 1, "a sailor on the water sees the light at night")
	tk_check(LB.shine() == 0, "and isn't told again straight away")
	time_of_day = "Midday"
	LB.told = list()
	tk_check(LB.shine() == 0, "no one is told by day")
	// Recreate the loader's lifecycle and reapply the durable state from the lit beacon.
	var/saved_fuel = LB.fuel
	var/saved_lit = LB.lit
	LB.attack_hand(KEEPER)
	persistence_saved_atom_construction++
	var/obj/structure/lighthouse_beacon/restored = new(locate(20, 10, 1))
	var/obj/structure/lighthouse_beacon/unlit = new(locate(21, 10, 1))
	persistence_saved_atom_construction--
	restored.fuel = saved_fuel
	restored.lit = saved_lit
	restored.after_load()
	restored.persistence_restore_finished()
	unlit.fuel = saved_fuel
	unlit.after_load()
	unlit.persistence_restore_finished()
	tk_check(restored.fuel == saved_fuel && restored.icon_state == restored.lit_state && restored.light_range == 8 && (restored in processing_objects), "a restored lit beacon resumes on its saved fuel")
	tk_check(!unlit.lit && !unlit.light_range && !(unlit in processing_objects), "a restored unlit beacon with fuel stays off")
	time_of_day = "Night"
	restored.burn_seconds = 59
	restored.last_tick = world.time - 20
	if (restored in processing_objects)
		restored.process_interval(2)
	tk_check(restored.fuel == saved_fuel - 1 && restored.told && isnum(restored.told[SAILOR]), "the restored beacon burns fuel and signals sailors on its next burn interval")
	restored.fuel = 1
	restored.burn_seconds = 59
	restored.last_tick = world.time - 20
	restored.process_interval(2)
	tk_check(!restored.lit && restored.icon_state == "beacon" && !restored.light_range && !(restored in processing_objects), "it burns out with no fuel")

/proc/tk_reload_clock(obj/structure/clock, save_name)
	var/turf/T = get_turf(clock)
	var/savefile/F = new(save_name)
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = T.z
	var/id = map_storage.BuildVarDirectory(F, clock, T.z)
	F.Flush()
	del(F)
	qdel(clock)
	F = new(save_name)
	map_storage.clear_bookkeeping()
	var/obj/structure/restored = map_storage.Load_Entry(F, id, starting_loc = T)
	restored?.after_load()
	restored?.persistence_restore_finished()
	del(F)
	return restored

/proc/tk_clock_reload_checks()
	var/obj/structure/water_clock/water = new(locate(23, 4, 1))
	var/mob/living/human/tk_fixture/keeper = new(locate(23, 3, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/bucket = new(keeper)
	bucket.reagents.add_reagent("water", 2)
	water.attackby(bucket, keeper)
	tk_check(water.water == 2 && (water in processing_objects), "the keeper fills a ticking water clock before saving")
	water = tk_reload_clock(water, "water-clock.sav")
	tk_check(water && water.water == 2 && water.icon_state == "water_clock" && (water in processing_objects), "the restored water clock still has its water and ticks")
	if (water)
		water.drip_seconds = 59
		water.last_tick = world.time - 20
		if (water in processing_objects)
			water.process_interval()
		tk_check(water.water == 1, "the next minute drains water from the restored clock")
	var/obj/structure/water_clock/dry = new(locate(24, 4, 1))
	dry = tk_reload_clock(dry, "dry-clock.sav")
	tk_check(dry && !dry.water && dry.icon_state == "water_clock_empty" && !(dry in processing_objects), "an empty water clock stays empty and inactive")

	var/obj/structure/tower_clock/tower = new(locate(25, 4, 1))
	tower.wound = 2
	tower.start_running()
	tower = tk_reload_clock(tower, "tower-clock.sav")
	tk_check(tower && tower.wound == 2 && (tower in processing_objects) && tower.last_hour == clock_hour(), "the restored tower clock keeps winding and resumes without replaying an hour")
	if (tower)
		tower.tick_seconds = 59
		tower.last_tick = world.time - 20
		if (tower in processing_objects)
			tower.process_interval()
		tk_check(tower.wound == 1, "the next minute spends one minute of winding")
	var/obj/structure/tower_clock/stopped = new(locate(26, 4, 1))
	stopped = tk_reload_clock(stopped, "unwound-clock.sav")
	tk_check(stopped && !stopped.running() && !(stopped in processing_objects), "an unwound tower clock stays stopped")
