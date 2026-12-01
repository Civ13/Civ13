// Native probe for hydroelectric dams: blocks built out from the bank, head and spillways.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/river_flow/hydro_probe.dm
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
/obj/map_metadata/hy_probe/New()
	return
/mob/living/human/hy_probe/New()
	return
/mob/living/human/hy_probe/update_icons()
	return
var/hy_failures = 0
var/hy_runtime_error = FALSE
/proc/hy_check(condition, label)
	if (!condition)
		hy_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	hy_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/hy_probe
		hy_checks()
	catch(var/exception/e)
		hy_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hy_failures, "runtime_error" = hy_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


// One flood reach over the whole fixture so a probe can set the river's stage.
/proc/hy_flood()
	var/list/lines = list("civ13-river-flood 1", "size 40 40", "z 1", "reaches 1", "r 1 0 20 20 3000 3030 3")
	for (var/y in 1 to 40)
		var/row = ""
		for (var/x in 1 to 40)
			row += "01"
		lines += row
	for (var/y in 1 to 40)
		var/row = ""
		for (var/x in 1 to 40)
			row += "."
		lines += row
	var/datum/river_flood/F = river_flood_parse(jointext(lines, "\n"), 40, 40, 1)
	hy_check(F && !F.error, "flood fixture parses ([F && F.error])")
	map.river_flood_cache = F
	map.river_flood_loaded = TRUE
	F.stage[1] = 0
	return F

/proc/hy_checks()
	for (var/turf/T in block(locate(1, 1, 1), locate(40, 40, 1)))
		T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	// Columns 18-24 are a river flowing south.
	var/datum/river_flow/flow = new
	flow.z_level = 1
	for (var/y = 1, y <= 40, y++)
		for (var/x = 18, x <= 24, x++)
			var/turf/W = locate(x, y, 1)
			W.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
		flow.rows += ".................sssssss................"
	map.river_flow_cache = flow
	map.river_flow_loaded = TRUE
	var/datum/river_flood/F = hy_flood()
	hy_check(river_stage_at(locate(20, 20, 1)) == 0, "the river is at its normal stage")

	// Building out from the bank, then from the dam's own walkway.
	var/mob/living/human/hy_probe/H = new(locate(17, 20, 1))
	H.dir = EAST
	hy_check(isnull(waterwheel_build_refusal(H, /obj/structure/hydro_dam)), "a dam block is built from the bank into flowing water")
	var/obj/structure/hydro_dam/D1 = new(locate(18, 20, 1))
	hy_check(D1.dir == SOUTH && D1.icon_state == "dam_wall", "a dam block faces the way the water flows")
	H.loc = locate(18, 20, 1)
	hy_check(isnull(waterwheel_build_refusal(H, /obj/structure/civ_generator/hydro_turbine)), "the next block is built from the dam's walkway")
	hy_check(!isnull(waterwheel_build_refusal(H, /obj/structure/civ_generator/waterwheel)), "a waterwheel still needs the bank")
	hy_check(locate(18, 20, 1):iscovered(), "the walkway covers the water")
	hy_check(D1.CanPass(H, locate(18, 20, 1)), "people walk along the dam")
	var/obj/item/debris = new(locate(18, 21, 1))
	hy_check(!D1.CanPass(debris, locate(18, 20, 1)), "drifting things stop against the dam")
	qdel(debris)

	// Head: the turbine alone, then in a longer dam.
	var/obj/structure/civ_generator/hydro_turbine/T = new(locate(20, 20, 1))
	hy_check(T.dir == SOUTH && T.anchored && !river_carryable(T), "the turbine stands across the current")
	hy_check(T.rated_output() == 30, "a lone turbine gives 30 ([T.rated_output()])")
	new /obj/structure/hydro_dam(locate(19, 20, 1))
	hy_check(T.rated_output() == 45, "joined blocks raise it to 45 ([T.rated_output()])")
	new /obj/structure/hydro_dam(locate(21, 20, 1))
	var/obj/structure/hydro_dam/spillway/S = new(locate(22, 20, 1))
	hy_check(T.rated_output() == 60, "a full dam doubles it to 60 ([T.rated_output()])")
	S.toggle_gate()
	hy_check(S.open && S.icon_state == "spillway_gate_open" && T.rated_output() == 52.5, "an open spillway lets head go ([T.rated_output()])")
	S.toggle_gate()
	var/obj/structure/civ_generator/hydro_turbine/still = new(locate(30, 30, 1))
	hy_check(still.rated_output() == 0, "a turbine on dry land gives nothing")

	// Floods: the shut dam trips, an open spillway keeps it running.
	F.stage[1] = 1.5
	hy_check(T.tripped() && T.rated_output() == 0, "in flood with every gate shut the turbine trips")
	S.toggle_gate()
	hy_check(!T.tripped() && abs(T.rated_output() - 78.8) < 0.11, "with a spillway open it runs fast ([T.rated_output()])")
	F.stage[1] = 0
	hy_check(icon_states(T.icon).Find("hydro_turbine_on") && icon_states(T.icon).Find("spillway_gate_open"), "hydro icon states exist")
	hy_check(river_built_path(/obj/structure/hydro_dam/spillway) && !river_built_path(/obj/structure/flood_wall/concrete), "only river-built types use the bank placement")
