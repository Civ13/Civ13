// Native probe for clay tablets, board games and the ice house
// (code/modules/1713/small_ancient.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/small_ancient/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sa_probe/New()
	return
/mob/living/human/sa_fixture
	m_intent = "stealth"
	var/mood_gain = 0
/mob/living/human/sa_fixture/New()
	return
/mob/living/human/sa_fixture/adaptStat(stat, amount)
	return
/mob/living/human/sa_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/sa_fixture/update_icons()
	return
/mob/living/human/sa_fixture/regenerate_icons()
	return
/mob/living/human/sa_fixture/adjust_mood(amount, reason)
	mood_gain += amount
var/sa_failures = 0
var/sa_checks_run = 0
var/sa_runtime_error = FALSE
/proc/sa_check(condition, label)
	sa_checks_run++
	if (!condition)
		sa_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sa_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		map = new /obj/map_metadata/sa_probe
		sa_checks()
		sa_ice_house_roundtrip()
	catch(var/exception/e)
		sa_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = sa_checks_run, "failures" = sa_failures, "runtime_error" = sa_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sa_checks()
	// Clay tablets.
	var/obj/item/weapon/paper/clay_tablet/T = new(locate(2, 2, 1))
	sa_check(!T.flammable && T.icon_state == "clay_tablet", "a wet tablet is blank clay and won't burn")
	T.info = "Twelve jars of barley."
	T.update_icon()
	sa_check(T.icon_state == "clay_tablet_words", "writing shows on it")
	sa_check(T.fire_tablet() && T.fired && T.icon_state == "clay_tablet_fired_words" && T.info == "Twelve jars of barley.", "firing keeps the same tablet and its writing")
	sa_check(!T.fire_tablet(), "a fired tablet isn't fired twice")
	sa_check(istype(new /obj/item/weapon/pen/stylus, /obj/item/weapon/pen), "a stylus writes like a pen")

	// Board games need a partner.
	var/obj/item/game_board/senet/S = new(locate(5, 5, 1))
	var/mob/living/human/sa_fixture/A = new(locate(5, 4, 1))
	sa_check(!S.play(A), "no game without someone beside you")
	sa_check(S.icon_state == "senet", "the boards have their sprites")

	// Ice house: snow keeps it cold, and it melts.
	var/obj/structure/closet/ice_house/IH = new(locate(8, 2, 1))
	sa_check(!IH.is_cold(), "an empty ice house is not cold")
	var/obj/item/weapon/snowwall/SN = new(locate(8, 3, 1))
	IH.attackby(SN, A)
	sa_check(IH.cold == 60 && QDELETED(SN) && (IH in processing_objects), "a snow pile packs in an hour of cold")
	IH.cold = 1
	IH.melt_seconds = 59
	IH.last_tick = world.time - 20
	IH.process_interval(2)
	sa_check(IH.cold == 0 || get_temp(IH) <= 0, "the snow melts away unless it freezes")

	// Cut ice packs in three snow piles' worth of cold.
	var/obj/item/weapon/ice_block/ICE = new(locate(8, 4, 1))
	IH.cold = 0
	IH.attackby(ICE, A)
	sa_check(IH.cold == 180 && QDELETED(ICE), "a block of ice packs in three hours of cold")
	sa_check(!IH.underground(), "an ice house on the surface is not underground")

	// Underground it melts a minute of cold every four minutes.
	var/area/caribbean/void/caves/cave = new
	cave.contents += locate(2, 6, 1)
	var/obj/structure/closet/ice_house/deep = new(locate(2, 6, 1))
	deep.cold = 10
	sa_check(deep.underground(), "an ice house in the caves is underground")
	deep.melt_seconds = 61
	deep.last_tick = world.time
	deep.process_interval(2)
	sa_check(deep.cold == 10, "underground a minute of warmth does not melt it")
	deep.melt_seconds = 239
	deep.last_tick = world.time - 20
	deep.process_interval(2)
	sa_check(deep.cold == 9 || get_temp(deep) <= 0, "four minutes of warmth melt one minute of cold")

	// A loose block melts away in the warm.
	var/obj/item/weapon/ice_block/LOOSE = new(locate(3, 3, 1))
	LOOSE.warm_minutes = 1
	LOOSE.melt_check(LOOSE.melt_epoch)
	sa_check(QDELETED(LOOSE) || get_temp(locate(3, 3, 1)) <= 0, "a loose block melts away above freezing")
	sa_check("ice_block" in icon_states('icons/obj/small_ancient.dmi'), "the ice block has its sprite")


// Exercise the same disk writer, entry loader, and after_load used by a world save.
/proc/sa_ice_house_roundtrip()
	season = "SUMMER"
	time_of_day = "Midday"
	var/turf/field = locate(10, 4, 1)
	var/turf/rail = locate(11, 4, 1)
	var/turf/empty_site = locate(12, 4, 1)
	var/obj/structure/closet/ice_house/packed = new(field)
	var/obj/structure/closet/ice_house/reefer/bunker = new(rail)
	var/obj/structure/closet/ice_house/empty = new(empty_site)
	packed.cold = 9
	packed.start_melting()
	bunker.cold = 12
	bunker.start_melting()
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("ice-house.sav")
	F["/format_version"] << 2
	var/house_id = map_storage.BuildVarDirectory(F, packed, 1)
	var/bunker_id = map_storage.BuildVarDirectory(F, bunker, 1)
	var/empty_id = map_storage.BuildVarDirectory(F, empty, 1)
	F.Flush()
	F = null
	qdel(packed)
	qdel(bunker)
	qdel(empty)
	map_storage.clear_bookkeeping()
	F = new("ice-house.sav")
	var/obj/structure/closet/ice_house/loaded = map_storage.Load_Entry(F, house_id, starting_loc = field)
	var/obj/structure/closet/ice_house/reefer/loaded_bunker = map_storage.Load_Entry(F, bunker_id, starting_loc = rail)
	var/obj/structure/closet/ice_house/loaded_empty = map_storage.Load_Entry(F, empty_id, starting_loc = empty_site)
	sa_check(loaded?.cold == 9 && loaded_bunker?.cold == 12 && !isnull(loaded_empty) && loaded_empty.cold == 0, "world reload preserves the amount of cold in packed and empty boxes")
	if (!loaded || !loaded_bunker || !loaded_empty)
		return
	loaded.after_load()
	loaded_bunker.after_load()
	loaded_empty.after_load()
	sa_check(loaded in processing_objects, "a loaded ice house full of snow resumes melting")
	sa_check(loaded_bunker in processing_objects, "a loaded rail ice bunker full of ice resumes melting")
	sa_check(!(loaded_empty in processing_objects), "an empty ice house remains off the melting schedule")
	for (var/obj/structure/closet/ice_house/I in processing_objects)
		if (I == loaded)
			I.melt_seconds = 59
			I.last_tick = world.time - 20
			I.process_interval(2)
	sa_check(get_temp(loaded) > 0 && loaded.cold == 8, "a restored warm ice house spends cold on the next scheduled minute")
	map_storage.clear_bookkeeping()
