// Headless probe: the water line slides over a step (water_line_slide.dm).
// A person stepping into, out of or between depths of water gets one animated
// mask on the mob for the length of the step's glide, then the usual mask (or
// none on dry ground). Without a step the mask still changes at once.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/wading_line/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

// A bare map: a new body reads it half a second after it is made.
/obj/map_metadata/wading_probe/New()
	return

var/wade_failures = 0
var/wade_runtime_error = FALSE
/proc/wade_check(condition, label)
	if (!condition)
		wade_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
// The end of a slide runs from a timer: a runtime error there is recorded here.
/world/Error(exception/e)
	wade_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		makeDatumRefLists()
		if (!movementMachine)
			movementMachine = new
		map = new /obj/map_metadata/wading_probe
		// The end of a slide is a timer.
		Master.start_timer_loop()
		wading_line_checks()
	catch(var/exception/e)
		wade_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = wade_failures, "runtime_error" = wade_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Standing overlay images that carry their own mask filter.
/proc/wade_masked_images(mob/living/human/H)
	. = 0
	for (var/image/I in H.overlays_standing)
		if (length(I.filters))
			.++

/proc/wade_grouped(mob/living/human/H)
	return (H.appearance_flags & KEEP_TOGETHER) ? TRUE : FALSE

/proc/wading_line_checks()
	var/turf/dry = locate(2, 2, 1)
	new /turf/floor/beach/water/shallowsaltwater(locate(3, 2, 1))
	var/turf/wet = locate(3, 2, 1)
	new /turf/floor/sub_deck(locate(4, 2, 1))
	var/turf/floor/sub_deck/flooded = locate(4, 2, 1)
	wade_check(istype(wet, /turf/floor/beach/water) && istype(flooded), "fixture: shallows and a deck tile")
	flooded.water_depth = 100
	wade_check(wading_line_at(dry) == FALSE && wading_line_at(wet) == TRUE && wading_line_at(flooded) == TRUE, "tiles: grass is dry, shallows and a flooded deck are waded")
	new /turf/floor/beach/water/deep/saltwater(locate(6, 6, 1))
	wade_check(isnull(wading_line_at(locate(6, 6, 1))), "tiles: deep water is left to the drowning check")

	var/mob/living/human/H = new(dry)
	H.update_fire(1)
	wade_check(H.overlays_standing.len && wade_masked_images(H) == 0, "fixture: a body with overlay images, none masked")
	// A six-decisecond step, as the movement code sets it for a real one.
	H.glide_size = world.icon_size * world.tick_lag / 6
	wade_check(H.water_line_glide() == 6, "the slide runs as long as the step glides")

	// Dry ground into the shallows: the line rises from under the feet.
	step(H, EAST)
	wade_check(H.loc == wet, "fixture: the step reached the water")
	wade_check(H.water_overlay, "stepping in: the wading mask is set on the step, not the next Life tick")
	wade_check(H.water_slide_state == "seashallow_over2", "stepping in: the slide draws the mask of the water stepped into")
	wade_check(H.water_slide_from == -17 && H.water_slide_to == 0, "stepping in: the line starts under the feet and ends at the water's depth ([H.water_slide_from] to [H.water_slide_to])")
	wade_check(H.water_slide_time == 6, "stepping in: the slide lasts the step's glide")
	wade_check(length(H.filters) == 1 && H.filters[1]:y == 0, "stepping in: one mask on the mob, animated to its end offset")
	wade_check(wade_grouped(H) && wade_masked_images(H) == 0, "stepping in: the body is drawn as one group, with no per-image masks")
	wade_check(H.mouse_opacity == 2, "stepping in: the whole tile is clickable")
	var/began = H.water_slide_start
	var/gen = H.water_slide_gen

	// A redraw part way keeps the line where it has got to.
	sleep(3)
	var/part = H.water_line_slide_offset()
	wade_check(part > -17 && part < 0, "part way in: the line is between its start and end ([part])")
	H.update_icons()
	wade_check(H.water_slide_start == began && H.water_slide_gen == gen && H.water_slide_from == -17, "a redraw part way does not restart the slide")
	wade_check(H.water_line_slide_offset() == part && length(H.filters) == 1 && H.filters[1]:y == 0, "a redraw part way draws from the current offset to the same end")
	wade_check(wade_grouped(H) && wade_masked_images(H) == 0, "a redraw part way leaves the new images to the one mask")

	sleep(5)
	wade_check(isnull(H.water_slide_state) && !wade_grouped(H), "after stepping in: the slide is over and the body is no longer one group")
	wade_check(length(H.filters) == 1 && H.filters[1]:y == 0 && wade_masked_images(H) > 0, "after stepping in: the usual per-image mask is back")
	wade_check(H.water_click_line() == 14 && H.mouse_opacity == 2, "after stepping in: chest-deep, whole tile clickable")

	// Shallows into deeper water: the line moves between the two.
	step(H, EAST)
	wade_check(H.loc == flooded, "fixture: the step reached the flooded deck")
	wade_check(H.water_slide_state == "seashallow_over3" && H.water_slide_from == -7 && H.water_slide_to == 0, "stepping deeper: the deeper mask rises from the old line to its own ([H.water_slide_from] to [H.water_slide_to])")
	sleep(8)
	wade_check(isnull(H.water_slide_state) && H.water_click_line() == 21 && wade_masked_images(H) > 0, "after stepping deeper: the usual mask at the deeper line")

	// And back: the deeper mask drops to the shallow line, then the shallow mask takes over.
	step(H, WEST)
	wade_check(H.loc == wet, "fixture: the step came back to the shallows")
	wade_check(H.water_slide_state == "seashallow_over3" && H.water_slide_from == 0 && H.water_slide_to == -7, "stepping shallower: the deeper mask drops to the shallow line ([H.water_slide_from] to [H.water_slide_to])")
	sleep(8)
	wade_check(isnull(H.water_slide_state) && H.water_click_line() == 14 && length(H.filters) == 1 && H.filters[1]:y == 0, "after stepping shallower: the shallow mask at its own line")

	// Out of the water: the line drops past the feet, then the mask comes off.
	step(H, WEST)
	wade_check(H.loc == dry, "fixture: the step reached dry ground")
	wade_check(!H.water_overlay, "stepping out: the wading mask is cleared on the step")
	wade_check(H.water_slide_state == "seashallow_over2" && H.water_slide_from == 0 && H.water_slide_to == -17, "stepping out: the line starts at the water's depth and ends under the feet ([H.water_slide_from] to [H.water_slide_to])")
	wade_check(length(H.filters) == 1 && H.filters[1]:y == -17 && wade_grouped(H), "stepping out: one mask on the mob, animated down")
	wade_check(H.mouse_opacity == 2, "stepping out: the tile stays clickable while the line drops")
	began = H.water_slide_start
	sleep(3)
	part = H.water_line_slide_offset()
	H.update_icons()
	wade_check(part < 0 && part > -17 && H.water_slide_start == began && length(H.filters) == 1 && H.filters[1]:y == -17, "a redraw part way out keeps the mask and its place ([part])")
	wade_check(H.mouse_opacity == 2, "a redraw part way out keeps the click area")
	sleep(5)
	wade_check(isnull(H.water_slide_state) && !length(H.filters) && wade_masked_images(H) == 0, "after stepping out: no mask left on dry ground")
	wade_check(!wade_grouped(H), "after stepping out: the body is no longer one group")
	wade_check(H.mouse_opacity == 1, "after stepping out: click area back to normal")

	// Turning back part way: the line carries on from where it was.
	step(H, EAST)
	sleep(3)
	part = H.water_line_slide_offset()
	step(H, WEST)
	wade_check(H.loc == dry && H.water_slide_state == "seashallow_over2" && H.water_slide_from == part && H.water_slide_to == -17, "turning back part way in: the line drops from where it had got to ([H.water_slide_from])")
	sleep(8)
	wade_check(!length(H.filters) && H.mouse_opacity == 1 && !wade_grouped(H), "after turning back: dry and unmasked")

	// No step, no slide: a teleport or a Life tick changes the mask at once.
	H.forceMove(wet)
	H.water_overlay = TRUE
	H.update_fire(1)
	wade_check(isnull(H.water_slide_state) && length(H.filters) == 1 && wade_masked_images(H) > 0 && !wade_grouped(H), "placed in water without a step: masked at once")
	H.forceMove(dry)
	H.water_overlay = FALSE
	H.update_fire(1)
	wade_check(isnull(H.water_slide_state) && !length(H.filters) && H.mouse_opacity == 1, "placed on dry ground without a step: unmasked at once")

	// A body on the ground gets no slide, even right after a step.
	H.lying = TRUE
	H.water_step_time = world.time
	H.forceMove(wet)
	H.water_overlay = TRUE
	H.update_fire(1)
	wade_check(isnull(H.water_slide_state) && length(H.filters) == 1 && !wade_grouped(H), "lying down: masked at once, no slide")
	H.lying = FALSE

	// Someone going under mid-slide gets the full mask at once.
	H.forceMove(dry)
	H.water_overlay = FALSE
	H.update_fire(1)
	sleep(8)
	step(H, EAST)
	wade_check(H.water_slide_state == "seashallow_over2", "fixture: a slide in progress")
	H.drowning = TRUE
	H.update_fire(1)
	wade_check(isnull(H.water_slide_state) && !wade_grouped(H) && H.water_click_line() == 21 && wade_masked_images(H) > 0, "drowning mid-slide: the slide stops and the full mask is drawn")
	H.drowning = FALSE
	sleep(8)
	wade_check(!wade_runtime_error, "the replaced slide's timer did nothing")
