// Native probe for postwar home appliances and music (code/modules/1713/postwar_home.dm).
// Full production sources with ordinary startup disabled; the grid is stood in
// for by ph_power. Run:
// python3 tests/ecology_spawning/run_linux.py . tests/postwar_home/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/area/postwar_probe_other
	name = "next room"
	location = AREA_INSIDE

var/ph_failures = 0
var/ph_runtime_error = FALSE
var/ph_power = TRUE
/obj/structure/postwar_appliance/appliance_power()
	return ph_power && anchored
/obj/structure/oven/microwave/microwave_power()
	return ph_power && anchored
/proc/ph_check(condition, label)
	if (!condition)
		ph_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ph_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		config = new
		config.webhook_can_fire = FALSE
		ph_check(!world.port && !world.OpenPort(0), "offline probe refuses connections")
		ph_microwave_reload()
		ph_probe_run()
	catch(var/exception/e)
		ph_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ph_failures, "runtime_error" = ph_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/ph_human(turf/T)
	if (!config)
		config = new
		config.webhook_can_fire = FALSE
	if (!all_species.len)
		makeDatumRefLists()
	if (!GLOB.stat_set_event)
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
	var/mob/living/human/H = new(T)
	H.canmove = TRUE
	H.stat = CONSCIOUS
	return H

/proc/ph_probe_run()
	// Art: every state the code names is in the sheet.
	var/list/states = icon_states('icons/obj/postwar_home.dmi')
	for (var/state in list("air_conditioner", "air_conditioner_on", "dishwasher", "dishwasher_on", "microwave", "microwave_on", "record_player", "record_player_on", "jukebox", "jukebox_on", "guitar_amp", "guitar_amp_on", "film_projector", "film_projector_on", "vacuum_cleaner", "vinyl_record", "electric_guitar", "cinema_screen"))
		ph_check(state in states, "icon state [state] is drawn")

	ph_air_conditioner()
	ph_dishwasher()
	ph_microwave()
	ph_vacuum()
	ph_records()
	ph_guitar()
	ph_cinema()

/proc/ph_air_conditioner()
	var/turf/here = locate(5, 5, 1)
	var/mob/living/human/H = ph_human(here)
	ph_check(H.feels_like_temperature(32) == 32, "indoors with no air conditioner the air feels as warm as it is")
	var/obj/structure/postwar_appliance/air_conditioner/AC = new(locate(7, 5, 1))
	ph_check(AC in postwar_air_conditioners, "an air conditioner is listed when made")
	ph_check(air_conditioner_feels_like(here, 32) == 32, "switched off it does not cool")
	AC.on = TRUE
	ph_check(H.feels_like_temperature(32) == 20, "running, it cools 32 C to 20 C for someone two tiles off")
	ph_check(AC.running && AC.icon_state == "air_conditioner_on", "a running air conditioner shows its running sprite")
	ph_check(H.feels_like_temperature(40) == 28, "it takes off at most 12 C")
	ph_check(H.feels_like_temperature(15) == 15, "it never warms cool air")
	ph_check(air_conditioner_feels_like(locate(15, 5, 1), 32) == 32, "it does not reach eight tiles away")
	var/turf/next_room = locate(6, 7, 1)
	var/area/other = new /area/postwar_probe_other
	other.contents += next_room
	ph_check(air_conditioner_feels_like(next_room, 32) == 32, "it does not cool another area")
	ph_power = FALSE
	ph_check(H.feels_like_temperature(32) == 32 && !AC.running && AC.icon_state == "air_conditioner", "without power it stops cooling")
	ph_power = TRUE
	qdel(AC)
	ph_check(!(AC in postwar_air_conditioners), "a destroyed air conditioner leaves the list")
	qdel(H)

/proc/ph_dishwasher()
	var/obj/structure/postwar_appliance/dishwasher/D = new(locate(10, 10, 1))
	var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/G = new(D)
	G.reagents.add_reagent("water", 10)
	var/obj/item/kitchen/plate/P = new(D)
	P.blood_DNA = list("probe" = "O+")
	ph_check(postwar_dish(G) && postwar_dish(P) && !postwar_dish(new /obj/item/weapon/hammer(null)), "it takes glasses and plates, not tools")
	ph_power = FALSE
	ph_check(!D.start_cycle() && !D.running, "without power it will not start")
	ph_power = TRUE
	ph_check(D.start_cycle() && D.running && D.icon_state == "dishwasher_on", "with power and dishes it starts a wash")
	ph_check(!D.finish_cycle(D.cycle_epoch - 1), "a stale cycle does not finish it")
	ph_check(D.finish_cycle(D.cycle_epoch), "the cycle finishes")
	ph_check(!G.reagents.total_volume && !P.blood_DNA, "the leftovers and blood are washed off")
	ph_check(!D.running && D.icon_state == "dishwasher", "it stops after the wash")
	ph_check(G.loc == D && P.loc == D, "the clean dishes stay in the rack")
	D.start_cycle()
	ph_power = FALSE
	D.process()
	ph_check(!D.running && !D.finish_cycle(D.cycle_epoch), "a power cut stops the wash")
	ph_power = TRUE
	G.reagents.add_reagent("water", 10)
	P.blood_DNA = list("probe" = "O+")
	ph_check(D.start_cycle(), "a loaded dishwasher starts a fresh cycle")
	var/interrupted_epoch = D.cycle_epoch
	// The completion callback can run before the next power-poll tick.
	ph_power = FALSE
	ph_check(!D.finish_cycle(interrupted_epoch), "the finish callback detects a cut before the next poll")
	ph_check(!D.running && D.icon_state == "dishwasher" && !(D in processing_objects), "an interrupted finish leaves the dishwasher idle")
	ph_check(G.loc == D && G.reagents.get_reagent_amount("water") == 10 && P.loc == D && P.blood_DNA, "a cut leaves the dishes and their contents unchanged")
	ph_power = TRUE
	ph_check(D.start_cycle(), "power restored, the player can start a new cycle")
	ph_check(!D.finish_cycle(interrupted_epoch) && D.running && G.reagents.get_reagent_amount("water") == 10, "the old callback cannot wash the new load")
	ph_check(D.finish_cycle(D.cycle_epoch) && !G.reagents.total_volume && !P.blood_DNA, "a fresh powered cycle washes the dishes")
	qdel(D)

/proc/ph_microwave()
	var/turf/T = locate(15, 10, 1)
	var/obj/structure/oven/microwave/M = new(T)
	ph_check(!M.start_cooking(), "an empty microwave does not start")
	var/obj/item/weapon/reagent_containers/food/snacks/rawsticks/R = new(M)
	ph_power = FALSE
	ph_check(!M.start_cooking() && !M.on, "without power it does not start")
	ph_power = TRUE
	ph_check(M.start_cooking() && M.on && M.icon_state == "microwave_on", "with power and food it starts")
	ph_check(M.finish_cooking(M.fire_epoch), "it finishes cooking")
	var/obj/item/weapon/reagent_containers/food/snacks/fries/F = locate() in T
	ph_check(F && QDELETED(R), "raw potato sticks come out as fries, through the oven's own recipe")
	ph_check(!M.on && M.icon_state == "microwave" && !M.contents.len, "it switches off and empties onto its tile")
	qdel(M)

/proc/ph_vacuum()
	var/turf/T = locate(20, 10, 1)
	var/obj/effect/decal/cleanable/dirt/D = new(T)
	var/obj/effect/decal/cleanable/ash/A = new(T)
	var/obj/effect/decal/cleanable/blood/B = new(T)
	ph_check(vacuum_can_lift(D) && vacuum_can_lift(A) && !vacuum_can_lift(B), "it lifts dirt and ash but not blood")
	ph_check(!postwar_socket_near(T), "no live cable near, no power for the vacuum")
	var/obj/structure/cable/C = new(locate(21, 10, 1))
	C.powered = TRUE
	C.powerflow = 10
	ph_check(postwar_socket_near(T), "a live cable next to it powers the vacuum")
	C.powered = FALSE
	C.powerflow = 0
	ph_check(!postwar_socket_near(T), "a dead cable does not")
	ph_check(vacuum_turf(T) == 2, "vacuuming takes the two dry decals")
	ph_check(QDELETED(D) && QDELETED(A) && !QDELETED(B), "the dirt and ash are gone, the blood stays for a mop")
	var/obj/item/vacuum_cleaner/V = new(T)
	ph_check(V.icon_state == "vacuum_cleaner", "the vacuum cleaner has its sprite")
	qdel(C)

/proc/ph_records()
	var/obj/item/vinyl_record/R = new(null)
	// The probe runs without sound/; test_sources.py checks the files exist.
	ph_check(R.track && R.track_title && R.track_length > 0 && findtext(R.track, "sound/music/") == 1, "a new record carries a song from sound/music ([R.track])")
	ph_check(R.name == "vinyl record ([R.track_title])", "its name shows the song")
	var/obj/structure/postwar_appliance/music_player/record_player/P = new(locate(25, 10, 1))
	ph_check(!P.start_music() && !P.running, "an empty record player does not play")
	R.forceMove(P)
	ph_power = FALSE
	ph_check(!P.start_music(), "without power it does not play")
	ph_power = TRUE
	ph_check(P.start_music() && P.running && P.now_playing == R && P.icon_state == "record_player_on", "with power it plays the record")
	ph_check(P in processing_objects, "a playing record player is processed")
	P.process()
	ph_check(P.running && P.now_playing == R, "partway through, it keeps playing")
	P.track_started = world.time - R.track_length - 1
	P.process()
	ph_check(!P.running && !P.now_playing && P.icon_state == "record_player" && !(P in processing_objects), "at the end of the song it stops")
	P.start_music()
	ph_power = FALSE
	P.process()
	ph_check(!P.running, "a power cut silences it")
	ph_power = TRUE

	var/obj/structure/postwar_appliance/music_player/jukebox/J = new(locate(28, 10, 1))
	var/obj/item/vinyl_record/first = new(J)
	var/obj/item/vinyl_record/second = new(J)
	ph_check(J.start_music() && J.now_playing == first, "a jukebox plays its first record")
	J.track_started = world.time - first.track_length - 1
	J.process()
	ph_check(J.running && J.now_playing == second, "then moves on to the next")
	J.track_started = world.time - second.track_length - 1
	J.process()
	ph_check(!J.running, "and stops after the last")

/proc/ph_guitar()
	var/turf/T = locate(5, 15, 1)
	var/obj/item/shamisen/era/guitar/electric/G = new(T)
	ph_check(G.icon_state == "electric_guitar" && G.sample_set == "guitar", "the electric guitar plays guitar samples")
	var/mob/near = new /mob(locate(7, 15, 1))
	var/mob/far = new /mob(locate(15, 15, 1))
	var/list/beat = list(near, far)
	var/list/heard = instrument_amplified_listeners(G, T, beat)
	ph_check((near in heard) && !(far in heard), "unplugged, only those within four tiles hear it")
	ph_check(instrument_amplified_listeners(new /obj/item/shamisen/era/guitar(T), T, beat) == beat, "an acoustic guitar is unchanged")
	var/obj/structure/postwar_appliance/guitar_amp/A = new(locate(6, 15, 1))
	ph_check(!G.live_amp(), "a switched-off amplifier does nothing")
	A.on = TRUE
	ph_check(G.live_amp() == A && A.icon_state == "guitar_amp_on", "a switched-on, powered amplifier is live")
	heard = instrument_amplified_listeners(G, T, beat)
	ph_check((near in heard) && (far in heard), "through the amplifier the far listener hears it too")

/proc/ph_cinema()
	var/obj/structure/postwar_appliance/film_projector/P = new(locate(30, 15, 1))
	P.set_dir(EAST)
	ph_check(!P.find_screen() && !P.start_film("Western"), "with no screen it will not show a film")
	var/obj/structure/cinema_screen/S = new(locate(34, 15, 1))
	ph_check(P.find_screen() == S, "it finds a screen four tiles in front")
	ph_check(!P.start_film("No such film"), "an unknown film is refused")
	ph_check(P.start_film("Western") && P.running && P.scene == 1 && P.icon_state == "film_projector_on", "it shows the first scene")
	for (var/i = 1 to 20)
		P.process()
	ph_check(!P.running && P.icon_state == "film_projector", "it stops after the last scene")
	P.set_dir(WEST)
	ph_check(!P.find_screen(), "turned away, it finds no screen")

/proc/ph_microwave_reload()
	var/turf/T = locate(16, 10, 1)
	var/obj/structure/oven/microwave/original = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/rawsticks/raw = new(original)
	ph_check(original.start_cooking() && original.on, "a real cooking timer starts before the save")
	var/map_storage/storage = new
	storage.saving_z = 1
	var/savefile/F = new("microwave-reload.sav")
	F["/format_version"] << 2
	var/turf_ref = storage.BuildVarDirectory(F, T, 1)
	var/microwave_ref = storage.saving_references[original]
	ph_check(turf_ref && microwave_ref, "the in-flight appliance and its turf export to a save")
	var/microwave_path = storage.entry_path(F, microwave_ref)
	F.cd = microwave_path
	ph_check(!("on" in F.dir), "new saves omit the runtime cooking flag")
	// Older saves can still have an active flag and the running icon.
	F["[microwave_path]/on"] << list("kind" = "value", "value" = TRUE)
	storage.clear_bookkeeping()
	qdel(original)
	if (!QDELETED(raw))
		qdel(raw)
	var/turf/restored_turf = storage.Load_Entry(F, turf_ref, old_turf = T)
	var/obj/structure/oven/microwave/M = locate() in restored_turf
	var/obj/item/weapon/reagent_containers/food/snacks/rawsticks/loaded_raw = M ? locate(/obj/item/weapon/reagent_containers/food/snacks/rawsticks) in M : null
	ph_check(M && M != original && loaded_raw && loaded_raw != raw, "a new microwave and its uncooked food read back")
	if (!M || !loaded_raw)
		return
	for (var/datum/loaded in storage.all_loaded.Copy())
		loaded.after_load()
	storage.clear_bookkeeping()
	Master.start_timer_loop()
	sleep(M.cooking_time + 10)
	ph_check(loaded_raw.loc == M && !(locate(/obj/item/weapon/reagent_containers/food/snacks/fries) in restored_turf), "a lost cycle neither cooks nor ejects raw food")
	ph_check(!M.on && M.icon_state == "microwave", "the saved in-flight microwave returns to an idle, retryable state ([M.on], [M.icon_state])")
	if (!M.start_cooking())
		ph_check(FALSE, "the reloaded microwave accepts a fresh cooking cycle")
		return
	sleep(M.cooking_time + 10)
	var/obj/item/weapon/reagent_containers/food/snacks/fries/result = locate() in restored_turf
	ph_check(!M.on && QDELETED(loaded_raw) && result && !M.contents.len, "ordinary timer completes one new cook after a retry")
