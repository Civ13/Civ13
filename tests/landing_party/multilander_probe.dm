// Multi-lander and competing crew drops probe for Sol Zero (party_map.dm, descent.dm, lander_kettle.dm).
// Run by hand:
//   python3 tests/ecology_spawning/run_linux.py . tests/landing_party/multilander_probe.dm 400
#include "../../maps/landing_party/landing_party.dmm"
/world
	hub = ""
	hub_password = ""
	turf = /turf/floor/dirt/dust/regolith
	area = /area/caribbean/nomads/barren
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/ml_failures = 0
var/ml_runtimes = 0

/world/Error(exception/e)
	ml_runtimes++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/ml_check(condition, label)
	if (!condition)
		ml_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/mob/living/human/ml_probe/Life()
	return

/proc/ml_person(name, key)
	var/mob/living/human/ml_probe/H = new(locate(20, 20, 1))
	H.real_name = name
	H.name = name
	H.ckey = key
	H.original_job_title = "Lander crew"
	H.lander_outfit()
	return H

/proc/ml_set_down(obj/structure/descent_craft/C, x, y)
	C.ground_x = x
	C.ground_y = y
	C.phase = DESCENT_FLYING
	C.height = 0
	C.sink = 2
	C.drift_x = 0
	C.drift_y = 0
	C.legs = TRUE
	C.touchdown()
	for (var/i in 1 to 40)
		sleep(1)
		if (QDELETED(C))
			break

/proc/multilander_checks()
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	ml_check(istype(M), "landing party map metadata loaded")
	ml_check(M.env_sim_enabled(1) && M.env_ambient_profile_at(locate(150, 150, 1), 0) == ENV_AMBIENT_MARS_THIN, "Sol Zero enables unified env_sim with Mars ambient profile")

	// Enable 3 competing lander squads.
	ml_check(M.configure_squads(3) == 3 && length(M.active_squad_ids()) == 3, "configure_squads(3) activates Alpha, Bravo and Charlie")
	var/obj/structure/descent_craft/CA = M.craft("alpha")
	var/obj/structure/descent_craft/CB = M.craft("bravo")
	var/obj/structure/descent_craft/CC = M.craft("charlie")
	ml_check(CA && CB && CC && CA != CB && CB != CC && CA != CC, "each squad gets its own independent orbital descent_craft")
	ml_check(CA.crew_id == "alpha" && CA.crew_name == "Alpha" && CB.crew_id == "bravo" && CB.crew_name == "Bravo" && CC.crew_id == "charlie" && CC.crew_name == "Charlie", "each descent_craft carries its squad id and display name")

	// Independent orbital countdowns.
	var/mob/living/human/a1 = ml_person("Alpha One", "alphaone")
	var/mob/living/human/b1 = ml_person("Bravo One", "bravoone")
	var/mob/living/human/c1 = ml_person("Charlie One", "charlieone")
	M.assign_squad(a1, "alpha")
	M.assign_squad(b1, "bravo")
	CA.board(a1)
	CB.board(b1)
	CA.begin_countdown()
	ml_check(CA.countdown_timer && !CB.countdown_timer, "starting Alpha's launch countdown does not trigger Bravo's")
	CA.abort_countdown(a1)

	// Load-balanced squad assignment for new players + sticky assignment for returning players.
	var/mob/living/human/b2 = ml_person("Bravo Two", "bravotwo")
	var/mob/living/human/c2 = ml_person("Charlie Two", "charlietwo")
	var/picked_a = M.pick_squad_for(a1)
	ml_check(picked_a == "alpha", "assigned player sticks to their own squad ([picked_a])")
	M.assign_squad(b2, "bravo")
	var/picked_new = M.pick_squad_for(c2)
	ml_check(picked_new == "charlie", "new player load-balances to least-populated open squad ([picked_new])")
	M.assign_squad(c1, "charlie")

	// Safe touchdown separation: land Alpha and Bravo at the exact same target coordinates.
	ml_set_down(CA, 158, 95)
	var/obj/structure/landed_lander/kettle/KA = M.lander_for("alpha")
	ml_check(istype(KA) && KA.crew_id == "alpha" && KA.crew_name == "Alpha", "Alpha Kettle landed and tagged with Crew Alpha")
	ml_set_down(CB, 158, 95)
	var/obj/structure/landed_lander/kettle/KB = M.lander_for("bravo")
	ml_check(istype(KB) && KB.crew_id == "bravo" && KB.crew_name == "Bravo" && KB != KA, "Bravo Kettle landed independently and tagged with Crew Bravo")
	var/sep = max(abs(KA.x - KB.x), abs(KA.y - KB.y))
	ml_check(sep >= DESCENT_LANDER_SEPARATION, "second lander enforces safe touchdown separation from existing Kettle ([sep] >= [DESCENT_LANDER_SEPARATION])")

	// Independent Loom and crew-tagged supply crates at each Kettle.
	var/alpha_crate = FALSE
	var/bravo_crate = FALSE
	for (var/obj/structure/closet/crate/CR in range(6, KA))
		if (findtext(CR.name, "Crew Alpha"))
			alpha_crate = TRUE
	for (var/obj/structure/closet/crate/CR in range(6, KB))
		if (findtext(CR.name, "Crew Bravo"))
			bravo_crate = TRUE
	ml_check(alpha_crate && bravo_crate, "each landed Kettle deploys its own crew-tagged supply crate")

	// Per-crew respawn routing: Alpha routes to KA, Bravo routes to KB; losing KB blocks Bravo without blocking Alpha.
	ml_check(M.join_spot(a1) == get_turf(KA) && M.join_spot(b1) == get_turf(KB), "returning crewmembers route strictly to their own squad's Kettle")
	ml_check(!M.squad_join_refusal("alpha") && !M.squad_join_refusal("bravo"), "both landed squads accept respawns while Kettles stand")
	qdel(KB)
	ml_check(!M.craft("bravo") && findtext(M.squad_join_refusal("bravo"), "no sealed habitat") && !M.squad_join_refusal("alpha"), "losing Bravo's Kettle blocks Bravo respawns without spawning a new craft or blocking Alpha")

	// Restore KB for milestone and victory race checks.
	KB = new /obj/structure/landed_lander/kettle(locate(KA.x + DESCENT_LANDER_SEPARATION + 2, KA.y, 1))
	KB.crew_id = "bravo"
	KB.crew_name = "Bravo"
	KB.deploy()
	M.register_lander(KB)

	// Per-crew independent milestones and competing scoreboard.
	ml_check(M.sol_zero_milestone("first_breath", "alpha") && !M.sol_zero_milestone("first_breath", "alpha"), "Alpha records habitat milestone once")
	ml_check(M.sol_zero_milestone("beacon", b1), "milestone helper resolves human mob to Crew Bravo")
	var/board = M.sol_zero_scoreboard()
	ml_check(findtext(board, "Alpha: Landed -> Habitat") && findtext(board, "Bravo: Landed -> Colony") && findtext(board, "Charlie: In orbit"), "competing-crew scoreboard tracks each squad independently ([board])")
	ml_check(length(M.sol_zero_status_lines()) >= 4, "multi-lander status lines include crew scoreboard")

	// Competing-crew ascent victory race.
	ml_check(M.sol_zero_ascent_victory(KB, list(b1)) && M.winner_squad == "bravo" && M.game_over && M.round_finished, "Crew Bravo orbital ascent wins the competing-crew race cleanly")

	qdel(CC)
	qdel(KA)
	qdel(KB)
	qdel(a1)
	qdel(b1)
	qdel(b2)
	qdel(c1)
	qdel(c2)

/proc/multilander_run_checks()
	try
		multilander_checks()
	catch(var/exception/e)
		ml_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ml_failures, "runtime_error" = ml_runtimes > 0, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		fcopy('maps/heights/space_landing-1.txt', "maps/heights/space_landing-1.txt")
		map = locate(/obj/map_metadata/nomads/barren/landing_party) in world
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		start_timers()
	catch(var/exception/e)
		ml_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		multilander_run_checks()
