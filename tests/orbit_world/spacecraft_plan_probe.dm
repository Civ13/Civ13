// Spacecraft plans (code/modules/space/spacecraft_plan.dm,
// spacecraft_plan_checks.dm): plans on up to four decks, their codes and
// checks, building a ship to plan at her orbital helm from the module kits
// aboard, and drawing the plan of a ship that is built.
/world
	hub = ""
	hub_password = ""
	maxx = 192
	maxy = 192
	maxz = 1
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/nomads/orbit/probe
	lot_size = 64
/obj/map_metadata/nomads/orbit/probe/New()
	return
/mob/living/human/naval_probe/New()
	return
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// Turfs of path in lot.
/proc/probe_count(lot, path)
	. = 0
	for (var/turf/T in block(orbit_lot_turf(lot, 1, 1), orbit_lot_turf(lot, orbit_lot_size(), orbit_lot_size())))
		if (istype(T, path))
			.++

// Steps the chart until the ship has left the lanes or her token lies still.
/proc/probe_passage(obj/structure/chart_helm/orbit/H)
	var/datum/chart/C = orbit_chart()
	for (var/i = 1, i <= 3000, i++)
		if (!C.run_step())
			return i
	return 0

/proc/probe_errors(datum/spacecraft_plan/D)
	var/list/E = D.problems()
	return E ? jointext(E, " | ") : ""

/proc/naval_checks()
	// ---- Ready-made plans and codes ----
	for (var/datum/spacecraft_plan/E in spacecraft_plan_examples())
		var/datum/spacecraft_plan/back = spacecraft_plan_from_code(E.to_code())
		naval_check(!length(E.problems()) && back && back.to_code() == E.to_code() && back.name == E.name, "the [E.name] has no errors and reads back from its code ([E.to_code()]) [probe_errors(E)]")
	var/datum/spacecraft_plan/F = spacecraft_plan_from_decks("freighter", list(list("SNS", "...", "..."), list("QNG", ".H.", ".A.")))
	naval_check(F.module_count() == 8 && F.used_decks().len == 2 && F.bridge_deck() == 2 && F.joined().len == 8 && !F.open_shafts().len, "a two-deck plan joins its decks through a node over a node")
	naval_check(F.bunks() == 4 && F.steel() == 60 * 5 + 70 * 2 + 50, "she has four bunks and her kits cost [F.steel()] steel")
	naval_check(findtext(F.kits_text(), "2 node module kits") && findtext(F.kits_text(), "1 airlock module kit"), "her kits are listed ([F.kits_text()])")
	naval_check(F.outer_dir(F.piece_cells("A")[1]) == SOUTH, "her airlock's outer hatch faces away from its module")
	naval_check(isnull(spacecraft_plan_from_code("C13CRAFT/1/bad/1,9,1,H")) && isnull(spacecraft_plan_from_code("C13CRAFT/1/bad/5,1,1,H")) && isnull(spacecraft_plan_from_code("C13CRAFT/1/bad/1,1,1,Z")) && isnull(spacecraft_plan_from_code("C13CRAFT/1/bad/1,1,1,H;1,1,1,Q")), "codes off the grid, past four decks, with an unknown piece or a slot twice are refused")
	naval_check(draught_kinds["CRAFT"] && design_code_kind_name("CRAFT") == "a spacecraft plan", "the sheet knows the kind")

	// ---- Checks ----
	var/datum/spacecraft_plan/D = spacecraft_plan_from_decks("bad", list(list("QA")))
	naval_check(findtext(probe_errors(D), "no bridge module"), "no bridge is an error")
	D = spacecraft_plan_from_decks("bad", list(list("HA"), list("..Q")))
	naval_check(findtext(probe_errors(D), "not joined to the bridge"), "a deck with no shaft to it is an error")
	D = spacecraft_plan_from_decks("bad", list(list("HN"), list(".Q")))
	naval_check(findtext(probe_errors(D), "not joined to the bridge"), "a node needs a node over it to join the deck above")
	D = spacecraft_plan_from_decks("bad", list(list("HQQQQQ")))
	naval_check(D.module_count() == 5, "a row longer than the grid is cut to it")
	D = spacecraft_plan_from_decks("bad", list(list("QQQ", "QHQ")))
	naval_check(findtext(probe_errors(D), "at most 5 on one deck"), "six modules on one deck are an error ([probe_errors(D)])")
	D = spacecraft_plan_from_decks("bad", list(list("HH")))
	naval_check(findtext(probe_errors(D), "2 bridge modules"), "two bridges are an error")
	D = spacecraft_plan_from_decks("lone", list(list("H")))
	var/datum/design_report/R = D.check_design()
	naval_check(!R.blocked() && findtext(jointext(R.chat_lines(), " "), "no airlock"), "a bridge alone flies, with a warning that she has no airlock")
	qdel(R)

	// ---- Building her to plan at the helm ----
	var/alpha = orbit_claim_lot("station:civ:gaia:Alpha")
	habitat_unfold(orbit_lot_turf(alpha, 30, 30), "quarters")
	var/obj/structure/chart_helm/orbit/helm = new(orbit_lot_turf(alpha, 29, 29))
	helm.helm_token()
	var/mob/living/human/naval_probe/builder = new(orbit_lot_turf(alpha, 31, 29))
	var/list/todo = list()
	var/list/use = list()
	var/why = helm.plan_build_refusal(F, builder, todo, use)
	naval_check(findtext(why, "needs") && findtext(why, "node module kit"), "with no kits aboard she cannot be built ([why])")
	var/obj/structure/closet/crate/crate = new(orbit_lot_turf(alpha, 31, 31))
	for (var/path in list(/obj/item/habitat_kit/storage, /obj/item/habitat_kit/storage, /obj/item/habitat_kit/node, /obj/item/habitat_kit/node, /obj/item/habitat_kit/airlock, /obj/item/habitat_kit, /obj/item/habitat_kit/greenhouse))
		new path(crate)
	why = helm.build_to_plan(F, builder)
	var/datum/craft_body/turfs/spacecraft/B = helm.ship.body
	naval_check(isnull(why) && B.cores.len == 8 && B.deck_count() == 2 && !length(B.fault), "with the kits in a crate aboard she is built to plan: 8 modules on 2 decks ([why] [B.fault])")
	var/lower = 0
	for (var/obj/structure/habitat_core/core in B.cores)
		if (core.storey_fitting == -1)
			lower++
	var/obj/structure/habitat_core/airlock/her_airlock = locate() in B.cores
	naval_check(lower == 3 && her_airlock && !her_airlock.storey_fitting && orbit_lot_of(her_airlock) == alpha && her_airlock.y == 30 - HABITAT_MODULE_SPACING, "her lower deck is a storey under her main deck, her airlock on the main deck south of the bridge as the plan puts it")
	naval_check(!(locate(/obj/item/habitat_kit) in crate), "every kit was used")

	// ---- Her plan's figures against the ship herself (spacecraft_figures.dm) ----
	var/datum/chart_token/her_token = helm.ship.token
	var/datum/craft_drive/spacecraft/her_drive = locate() in helm.ship.drives
	naval_check(F.hull_tiles() == helm.ship.mass() && F.hull_tiles() < 8 * 25, "her plan counts the tiles of hull her engine pushes, shared walls once ([F.hull_tiles()] against [helm.ship.mass()])")
	helm.propellant = spacecraft_tank_units()
	naval_check(her_token && her_drive && her_drive.fuel_capacity() == spacecraft_tank_units() && F.full_accel() == her_token.full_accel(), "and her tank and her engine's push ([F.full_accel()] against [her_token ? her_token.full_accel() : "no token"])")
	// A full burn from rest to full speed and back, as a passage makes it.
	var/steps = 0
	while (her_token.speed() < her_token.max_speed && steps < 2000)
		her_token.push_towards(0, her_token.max_speed, CHART_STEP_SECONDS)
		steps++
	var/up = steps
	while (her_token.speed() > 0.0001 && steps < 4000)
		her_token.push_towards(0, 0, CHART_STEP_SECONDS)
		steps++
	her_token.vx = 0
	her_token.vy = 0
	var/spent = spacecraft_tank_units() - helm.propellant
	naval_check(abs(up * CHART_STEP_SECONDS - F.full_speed_seconds()) <= CHART_STEP_SECONDS, "she reaches full speed in the time her plan gives ([up * CHART_STEP_SECONDS] s against [F.full_speed_seconds()] s)")
	naval_check(abs(spent - F.passage_burn()) <= spacecraft_step_burn(1) * 2, "and the passage burns what her plan says ([spent] against [F.passage_burn()] units)")
	naval_check(round(F.passage_seconds(25)) == her_token.eta(her_token.x, her_token.y + 25) && F.passage_burn(25) < F.passage_burn() && F.passage_burn(5000) == F.passage_burn(), "a 25 square passage takes the time her helm estimates and less than a flat-out one ([round(F.passage_seconds(25))] s, [F.passage_burn(25)] units)")
	helm.propellant = 3
	helm.thrust_dir = NORTH
	helm.thrust_left = 1
	var/moved = helm.thrust_one()
	naval_check(moved && helm.propellant == 3 - spacecraft_thruster_tile_burn() && F.thruster_tiles() == spacecraft_tank_units(), "a tile on her thrusters takes what her plan reckons on ([helm.propellant] left of 3, [helm.ship.body:last_refusal])")
	helm.thrust_dir = SOUTH
	helm.thrust_left = 1
	helm.thrust_one()
	helm.propellant = 0
	var/list/told = F.figure_lines()
	naval_check(findtext(jointext(told, " "), "Hull: [F.hull_tiles()] tiles.") && findtext(F.summary_text(), "Thrusters: 120 tiles a tank"), "her summary lists her figures ([jointext(told, " ")])")
	var/datum/spacecraft_plan/big = spacecraft_plan_from_decks("liner", list(list("QNQ", "Q.."), list("SNH", "S.."), list("QNA", "S..")))
	var/datum/design_report/big_report = big.check_design()
	naval_check(big.passage_burn() * 2 <= spacecraft_tank_units() && big.passage_burn() > F.passage_burn() && findtext(jointext(big_report.texts(DESIGN_NOTE), " "), "back to rest 2 times"), "a twelve-module liner reaches full speed and stops twice on a tank, burning more than the freighter ([big.hull_tiles()] tiles, [big.passage_burn()] units)")
	qdel(big_report)
	qdel(big)
	todo = list()
	why = helm.plan_build_refusal(F, builder, todo, use)
	naval_check(findtext(why, "already built"), "built, she says so ([why])")

	// ---- Drawing her plan ----
	var/datum/spacecraft_plan/drawn = helm.survey_plan()
	naval_check(istype(drawn) && drawn.module_count() == 8 && drawn.used_decks().len == 2 && drawn.piece_cells("H").len == 1 && !length(drawn.problems()), "the helm draws the plan of the ship she is ([istype(drawn) ? drawn.to_code() : drawn])")
	naval_check(istype(drawn) && drawn.piece_cells("N").len == 2 && drawn.piece_cells("A").len == 1 && drawn.piece_cells("S").len == 2, "with her nodes, airlock and stores")

	// ---- A plan that does not fit ----
	var/datum/spacecraft_plan/wide = spacecraft_plan_from_decks("cutter", list(list(".Q.", "SHA")))
	new /obj/structure/probe_rock(orbit_lot_turf(alpha, 26, 30))
	var/obj/structure/habitat_core/lone = habitat_unfold(orbit_lot_turf(alpha, 30, 50), "quarters")
	var/obj/structure/chart_helm/orbit/helm2 = new(orbit_lot_turf(alpha, 29, 49))
	helm2.helm_token()
	var/obj/structure/closet/crate/crate2 = new(orbit_lot_turf(alpha, 31, 51))
	for (var/path in list(/obj/item/habitat_kit, /obj/item/habitat_kit/storage, /obj/item/habitat_kit/airlock))
		new path(crate2)
	why = helm2.build_to_plan(wide, builder)
	naval_check(isnull(why) && helm2.ship.body:cores.len == 4 && orbit_lot_of(lone) == alpha, "a one-deck cutter is built around a lone bridge ([why])")
/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	// These checks are about passage, not weather (craft/chart_hazards.dm).
	chart_hazards_off = TRUE
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/nomads/orbit/probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
