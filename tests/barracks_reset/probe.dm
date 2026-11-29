// Native probe for the Barracks reset (code/modules/tdm_barracks/barracks_reset.dm):
// loads the real Barracks map onto a blank world, dirties it, and checks one
// reset puts it back as mapped without duplicating anything.
// Run: CIV13_BARRACKS_MAP="$PWD/maps/special/tdm_barracks.dmm" python3 tests/ecology_spawning/run_linux.py . tests/barracks_reset/probe.dm 600
/world
	hub = ""
	hub_password = ""
	maxx = 100
	maxy = 80
	maxz = 3
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/barracks_reset_probe
	ID = MAP_TDM_BARRACKS
/obj/map_metadata/barracks_reset_probe/New()
	return
var/brp_failures = 0
var/brp_runtime_errors = 0
/proc/brp_check(condition, label)
	if (!condition)
		brp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	brp_runtime_errors++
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
		map = new /obj/map_metadata/barracks_reset_probe
		Master.start_timer_loop()
		brp_checks()
	catch(var/exception/e)
		brp_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = brp_failures, "runtime_error" = brp_runtime_errors > 0, "runtime_errors" = brp_runtime_errors, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/brp_count(type, z = 0)
	. = 0
	for (var/atom/movable/A in world)
		if (istype(A, type) && (!z || A.z == z))
			.++

/proc/brp_snapshot()
	. = list()
	for (var/obj/O in world)
		if (isturf(O.loc) && O.z <= 3 && !istype(O, /obj/effect))
			var/key = "[O.type]@[O.x],[O.y],[O.z]"
			.[key] = (.[key] || 0) + 1

/proc/brp_checks()
	var/list/parts = barracks_reset_split("/obj/structure/sign/custom{name = \"a, b\"; desc = \"c {d}, e\"},/turf/floor/dirt,/area/caribbean/barracks")
	brp_check(parts.len == 3, "a model splits at top-level commas only ([parts.len] parts)")
	var/path = world.GetConfig("env", "CIV13_BARRACKS_MAP")
	brp_check(path && fexists(path), "the Barracks map is readable at [path]")
	if (!path || !fexists(path))
		return
	tdm_barracks.reset_map_file = path
	var/list/models = barracks_reset_models(replacetext(file2text(path), ascii2text(13), ""))
	brp_check(models.len > 300, "every map key has a model ([models.len])")
	var/landmarks = 0
	var/areas = 0
	for (var/key in models)
		if (findtext(models[key], "/obj/effect/landmark") || findtext(models[key], "/obj/map_metadata") || findtext(models[key], "/obj/structure/multiz"))
			landmarks++
		if (findtext(models[key], "/area/"))
			areas++
	brp_check(!landmarks, "landmarks, metadata and stairs are never placed again")
	brp_check(!areas, "areas are never placed again")

	// An unvisited world is left alone.
	brp_check(!tdm_barracks.reset_dirty, "a world nobody visited is not dirty")
	// First pass lays the map onto the blank probe world, as a reset after big changes would.
	tdm_barracks.reset_dirty = TRUE
	brp_check(tdm_barracks.reset_layout(), "the reset runs while nobody is connected")
	sleep(20) // closets store their tile after a second
	brp_check(istype(locate(37, 41, 1), /turf/wall/indestructable), "a changed turf goes back to the mapped wall")
	brp_check(locate(/obj/structure/fountain) in locate(43, 27, 1), "the mapped fountain is on its tile")
	brp_check(!tdm_barracks.reset_dirty, "the reset clears the dirty flag")
	var/list/before = brp_snapshot()
	var/fountains = brp_count(/obj/structure/fountain, 1)
	brp_check(fountains == 3, "ground floor fountains: [fountains]")

	// Dirty it: drop gear, move a bench, leave a body and some mess.
	var/turf/hall = locate(45, 32, 1)
	new /obj/item/weapon/material/kitchen/utensil/knife(hall)
	new /obj/effect/decal/cleanable/blood(hall)
	var/obj/structure/bed/chair/wood/bleacher/B = locate() in locate(40, 25, 1)
	brp_check(B, "a mapped bench is at 40,25")
	if (B)
		B.forceMove(locate(46, 33, 1))
	var/obj/structure/fountain/F = locate() in locate(43, 27, 1)
	qdel(F)
	var/mob/living/simple_animal/body = new /mob/living/simple_animal/mouse(locate(50, 30, 1))
	brp_check(body, "a stray mob stands in the hall")
	tdm_barracks.reset_dirty = TRUE
	brp_check(tdm_barracks.reset_layout(), "the second reset runs")
	sleep(20)
	var/list/after = brp_snapshot()
	var/missing = list()
	var/extra = list()
	for (var/key in before)
		if (after[key] != before[key])
			missing += "[key]=[after[key] || 0]/[before[key]]"
	for (var/key in after)
		if (!before[key])
			extra += key
	brp_check(!length(missing), "every mapped object is back once ([jointext(missing, ", ")])")
	brp_check(!length(extra), "nothing extra is left ([jointext(extra, ", ")])")
	brp_check(!(locate(/obj/effect/decal/cleanable) in hall), "mess is cleaned")
	brp_check(QDELETED(body) || body.loc == null, "a mob with no player is removed")
