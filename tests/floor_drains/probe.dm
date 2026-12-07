// Native probe for floor drains (code/modules/1713/floor_drains.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/floor_drains/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/floor_drain_probe/New()
	return
var/vr_failures = 0
var/vr_checks_run = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	vr_checks_run++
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
		map = new /obj/map_metadata/floor_drain_probe
		Master.start_timer_loop()
		vr_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = vr_checks_run, "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/mob/living/human/floor_drain_probe/ssd_check()
	return FALSE

// Speed up only the test puddle's clock; both callbacks are production code.
/obj/effect/flooding/fast_evaporation/evaporation_delay()
	return 60

/proc/vr_clear_floor_drain(obj/structure/sewer_piece/drain/floor/D, mob/living/human/user, has_outlet, label)
	user.forceMove(get_step(D, SOUTH))
	var/datum/agent_character/transcript = new
	transcript.body = user
	agent_characters[user] = transcript
	D.set_clogged(TRUE)
	D.attack_hand(user)
	agent_characters -= user
	vr_check(!D.clogged && D.icon_state == "floor_drain" && floor_drain_route(D) == has_outlet, "clearing the grate restores its icon and preserves the actual outlet state [label]")
	var/working_notice = FALSE
	var/blocked_notice = FALSE
	for (var/list/message in transcript.messages)
		if (findtext(message["text"], "Water runs down it again"))
			working_notice = TRUE
		if (findtext(message["text"], "water still cannot drain"))
			blocked_notice = TRUE
	vr_check(working_notice == has_outlet && blocked_notice != has_outlet, "clearing the grate reports the actual drainage state [label]")
	qdel(transcript)

/proc/vr_checks()
	map.persistence = TRUE
	var/mob/living/human/floor_drain_probe/cleaner = new(locate(10, 9, 1))
	// A floor drain at (10,10) joined by stone drains to an outfall on a pond.
	var/obj/structure/sewer_piece/drain/floor/D = new /obj/structure/sewer_piece/drain/floor(locate(10, 10, 1))
	vr_check(!floor_drain_route(D), "a floor drain that runs nowhere takes nothing")
	var/obj/effect/flooding/dry = new /obj/effect/flooding(locate(11, 10, 1))
	vr_check(!floor_drain_take_puddle(dry), "a puddle beside a drain to nowhere stays")
	qdel(dry)
	vr_clear_floor_drain(D, cleaner, FALSE, "with no outlet")
	new /obj/structure/sewer_piece/drain/stone(locate(10, 11, 1))
	var/obj/structure/sewer_piece/drain/stone/O = new /obj/structure/sewer_piece/drain/stone(locate(10, 12, 1))
	new /turf/floor/beach/water(locate(10, 13, 1))
	vr_check(O.outfall_dir() && floor_drain_route(D), "a floor drain joined to an outfall runs away")
	vr_check(D in sewer_drains, "a floor drain takes hollow water like any drain")
	vr_clear_floor_drain(D, cleaner, TRUE, "with an open outfall")

	// A puddle beside it runs away and washes the blood on its tile down.
	var/turf/side = locate(11, 10, 1)
	var/obj/effect/decal/cleanable/blood/B = new /obj/effect/decal/cleanable/blood(side)
	var/obj/effect/decal/cleanable/dirt/dirt = new /obj/effect/decal/cleanable/dirt(side)
	var/obj/effect/flooding/F = new /obj/effect/flooding(side)
	var/before = O.last_waste
	vr_check(floor_drain_take_puddle(F) && QDELETED(F), "a puddle beside the drain runs away")
	vr_check(QDELETED(B) && !QDELETED(dirt), "the puddle washes blood down, not dry dirt")
	vr_check(O.last_waste > before, "the blood fouls the outfall's water downstream")

	// A puddle two tiles away stays.
	var/obj/effect/flooding/far = new /obj/effect/flooding(locate(12, 10, 1))
	vr_check(!floor_drain_take_puddle(far) && !QDELETED(far), "a puddle two tiles off stays")

	// Vomit landing on the drain goes straight down.
	var/obj/effect/decal/cleanable/vomit/V = new /obj/effect/decal/cleanable/vomit(get_turf(D))
	sleep(5)
	vr_check(QDELETED(V), "vomit on the drain goes down it")
	var/obj/effect/decal/cleanable/blood/gibs/G = new /obj/effect/decal/cleanable/blood/gibs(get_turf(D))
	sleep(5)
	vr_check(!QDELETED(G), "gibs stay on the grate")

	// A clogged drain takes nothing until it is pulled clear.
	D.set_clogged(TRUE)
	vr_check(D.icon_state == "floor_drain_clogged" && !floor_drain_route(D), "a clogged drain shows it and takes nothing")
	D.set_clogged(FALSE)
	vr_check(D.icon_state == "floor_drain" && floor_drain_route(D), "cleared, it drains again")

	// A cesspit with room takes it too.
	var/obj/structure/sewer_piece/drain/floor/D2 = new /obj/structure/sewer_piece/drain/floor(locate(20, 10, 1))
	var/obj/structure/sewer_piece/cesspit/cesspit = new(locate(21, 10, 1))
	vr_check(floor_drain_route(D2), "a floor drain beside a cesspit runs into it")
	cesspit.waste = cesspit.capacity
	vr_clear_floor_drain(D2, cleaner, FALSE, "with a full cesspit")

	// A running shower wets the floor unless drained or curtained.
	var/obj/structure/shower/S1 = new /obj/structure/shower(locate(5, 5, 1))
	S1.on = TRUE
	S1.bath_water_running()
	vr_check(locate(/obj/effect/flooding) in locate(5, 5, 1), "a running shower with no drain puddles its floor")
	var/obj/structure/shower/S2 = new /obj/structure/shower(locate(5, 8, 1))
	new /obj/structure/curtain(locate(5, 8, 1))
	S2.on = TRUE
	S2.bath_water_running()
	vr_check(!(locate(/obj/effect/flooding) in locate(5, 8, 1)), "a closed shower curtain keeps the water in")
	var/obj/structure/shower/S3 = new /obj/structure/shower(locate(10, 9, 1))
	S3.on = TRUE
	S3.bath_water_running()
	vr_check(!(locate(/obj/effect/flooding) in locate(10, 9, 1)), "a shower beside a floor drain stays dry")

	// A tub turned off empties beside it unless a drain takes it.
	var/obj/structure/shower/bathtub/T1 = new /obj/structure/shower/bathtub(locate(15, 5, 1))
	T1.bath_water_turned_off()
	var/found = FALSE
	for (var/turf/N in floor_drain_cardinals(get_turf(T1)))
		if (locate(/obj/effect/flooding) in N)
			found = TRUE
	vr_check(found, "a tub emptied with no drain slops onto the floor beside it")

	// Stepping out wet drips, unless onto a bath mat.
	var/mob/living/human/H = new /mob/living/human(locate(15, 8, 1))
	var/obj/structure/shower/bathtub/T2 = new /obj/structure/shower/bathtub(locate(15, 8, 1))
	T2.drips_until = world.time + 300
	H.Move(locate(16, 8, 1))
	sleep(3)
	vr_check(locate(/obj/effect/flooding) in locate(16, 8, 1), "stepping out of a bath drips on the floor")
	H.forceMove(locate(15, 8, 1))
	new /obj/item/bath_mat(locate(14, 8, 1))
	H.Move(locate(14, 8, 1))
	sleep(3)
	vr_check(H.loc == locate(14, 8, 1) && !(locate(/obj/effect/flooding) in locate(14, 8, 1)), "a bath mat catches the drips")

	// Bucketing a layer from a deep puddle must update what players see.
	var/turf/scoop_turf = locate(24, 6, 1)
	var/mob/living/human/floor_drain_probe/scavenger = new(locate(24, 5, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/bucket = new(get_turf(scavenger))
	scavenger.put_in_active_hand(bucket)
	var/obj/effect/flooding/deep = new(scoop_turf)
	deep.flood_level = 2
	deep.update_icon()
	deep.attackby(bucket, scavenger)
	vr_check(bucket.reagents.total_volume == 50 && !QDELETED(deep) && deep.flood_level == 1, "scooping once fills the bucket and leaves one layer")
	vr_check(deep.icon_state == "flood_overlay1" && findtext(deep.desc, "50cm"), "a partly scooped puddle immediately shows its shallower depth")
	bucket.reagents.clear_reagents()
	deep.attackby(bucket, scavenger)
	vr_check(bucket.reagents.total_volume == 50 && QDELETED(deep), "scooping the last layer removes the puddle")

	// Let two real scheduler callbacks run, then confirm deletion cancels
	// a different puddle's pending callback when a floor drain takes it.
	var/obj/effect/flooding/fast_evaporation/drying = new(locate(27, 6, 1))
	drying.flood_level = 2
	drying.update_icon()
	var/first_evaporation = drying.evaporation_timer
	vr_check(timeleft(first_evaporation) > 0, "the puddle has a pending dry tick")
	sleep(65)
	vr_check(!QDELETED(drying) && drying.flood_level == 1 && drying.icon_state == "flood_overlay1" && findtext(drying.desc, "50cm"), "one dry tick lowers the depth and redraws the puddle")
	vr_check(drying.evaporation_timer != first_evaporation && timeleft(drying.evaporation_timer) > 0, "a puddle with water left schedules another dry tick")
	sleep(65)
	vr_check(QDELETED(drying), "the second dry tick removes the last layer")

	var/obj/effect/flooding/drained = new(locate(11, 10, 1))
	var/drained_timer = drained.evaporation_timer
	vr_check(timeleft(drained_timer) >= 10 MINUTES - world.tick_lag, "normal puddles still dry a layer every ten minutes")
	vr_check(floor_drain_take_puddle(drained) && QDELETED(drained) && isnull(timeleft(drained_timer)), "a drain that removes a puddle also cancels its pending dry tick")

	// Off settlement maps plumbing carries everything away.
	map.persistence = FALSE
	var/obj/structure/sewer_piece/drain/floor/D3 = new /obj/structure/sewer_piece/drain/floor(locate(25, 15, 1))
	vr_check(floor_drain_route(D3), "off settlement maps a floor drain always drains")
