// Native probe for the Antarctic frontier (docs/antarctic-frontier-plan.md):
// blue ice and meteorites (code/modules/1713/antarctic_meteorites.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/antarctic_frontier/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 64
	maxy = 64
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/af_probe/New()
	return
/area/caribbean/af_probe
var/af_failures = 0
var/af_runtime_error = FALSE
/proc/af_check(condition, label)
	if (!condition)
		af_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	af_runtime_error = TRUE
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
		map = new /obj/map_metadata/af_probe
		af_meteorite_checks()
	catch(var/exception/e)
		af_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = af_failures, "runtime_error" = af_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/af_meteorite_checks()
	var/area/caribbean/af_probe/A = new
	A.location = AREA_OUTSIDE
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		A.contents += T

	// No blue ice: nothing surfaces.
	af_check(blue_ice_count() == 0, "no blue ice before any is placed")
	af_check(antarctic_meteorite_step() == 0, "the step does nothing without blue ice")

	// A 40 x 25 field: 1,000 tiles.
	for (var/turf/T in block(locate(11, 11, 1), locate(50, 35, 1)))
		new /turf/floor/blue_ice(T)
	af_check(blue_ice_count() == 1000, "1,000 blue-ice tiles registered ([blue_ice_count()])")
	var/turf/floor/blue_ice/B = locate(20, 20, 1)
	af_check(istype(B) && findtext(B.icon_state, "blue_ice") == 1, "blue ice draws one of its own states")
	af_check(footwear_ice_turf(B), "blue ice is slippery")
	af_check(!B.is_diggable && !B.available_snow, "blue ice gives no snow and cannot be dug")

	// Weights and kinds.
	var/total = 0
	var/list/W = meteorite_kind_weights()
	for (var/path in W)
		total += W[path]
		af_check(ispath(path, /obj/item/meteorite), "[path] is a meteorite")
	af_check(total == 100 && W.len == 5, "five kinds whose weights add to 100")
	af_check(meteorite_cap(1000) == 12 && meteorite_tries(1000) == 2, "cap and tries scale with the ice")

	// Surfacing lands on free blue ice only, one to a tile.
	var/obj/item/meteorite/M = surface_meteorite(/obj/item/meteorite/martian)
	af_check(istype(M, /obj/item/meteorite/martian) && istype(M.loc, /turf/floor/blue_ice), "a meteorite surfaces on blue ice")
	af_check(find_discipline(M) == "natural_science", "a meteorite is a natural-science find")
	af_check(M in meteorites_on_blue_ice(), "it counts as lying on the ice")

	// Repeated steps never pass the cap.
	for (var/i = 1 to 200)
		antarctic_meteorite_step()
	var/lying = meteorites_on_blue_ice().len
	af_check(lying == meteorite_cap(1000), "steps fill the ice up to the cap and no further ([lying])")
	var/list/seen = list()
	var/stacked = FALSE
	for (var/obj/item/meteorite/R in meteorites_on_blue_ice())
		if (R.loc in seen)
			stacked = TRUE
		seen += R.loc
	af_check(!stacked, "never two meteorites on one tile")

	// Carried off the ice, it no longer counts, so another may surface.
	M.forceMove(locate(5, 5, 1))
	af_check(!(M in meteorites_on_blue_ice()), "a meteorite taken off the ice stops counting")
	var/made = 0
	for (var/i = 1 to 50)
		made += antarctic_meteorite_step()
	af_check(made == 1 && meteorites_on_blue_ice().len == meteorite_cap(1000), "one more surfaces to refill the ice")

	// Burying under a drift and showing again.
	M.set_buried(TRUE)
	af_check(M.buried && M.name == "snow drift" && M.icon_state == "meteorite_buried", "a blizzard buries a meteorite under a drift")
	M.set_buried(FALSE)
	af_check(!M.buried && M.name == "martian meteorite" && M.icon_state == "meteorite_martian", "it shows again when uncovered")

	// Destroyed meteorites leave the register.
	var/before = meteorites_lying.len
	qdel(M)
	af_check(meteorites_lying.len == before - 1, "a destroyed meteorite leaves the register")

	// Blue ice changed into something else drops out of the count.
	new /turf/floor/winter(locate(11, 11, 1))
	af_check(blue_ice_count() == 999, "a changed tile drops out of the blue ice")
