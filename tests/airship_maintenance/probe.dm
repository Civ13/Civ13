// Airship maintenance: deck wear, airscrews and the Inspect airship window
// (docs/vehicle-maintenance.md part 6, naval/air_maintenance.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/body_failures = 0
var/body_runtime_error = FALSE

/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/airship_maintenance_probe/New()
	return

/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/body_checks()
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/dirt(locate(x, y, 1))
			new /turf/sky/building(locate(x, y, 2))
	// A three-tile airship aloft: wood, wood with the helm, wood.
	var/turf/T = locate(10, 10, 2)
	var/turf/W = get_step(T, WEST)
	var/turf/E = get_step(T, EAST)
	var/obj/covers/airship_deck/DW = new(W)
	var/obj/covers/airship_deck/DT = new(T)
	var/obj/covers/airship_deck/DE = new(E)
	var/obj/structure/airship_helm/helm = new(T)
	var/why = helm.commission("Probe", EAST)
	body_check(!why, "the airship commissions[why ? ": [why]" : ""]")
	var/datum/craft/air/C = helm.craft
	var/datum/craft_body/built/air/B = C.body
	var/obj/structure/airship_gas_cell/G = new(W)
	var/obj/structure/engine/internal/engine = new(E)
	body_check(engine.air_craft() == C, "an engine on her deck belongs to the airship")

	// Deck wear.
	body_check(DT.deck_condition == 100 && DT.deck_state() == "", "a new deck tile is sound")
	DT.wear_deck(50)
	body_check(DT.deck_state() == "worn" && DT.deck_wear_image && DT.deck_wear_image.icon_state == "air_deck_worn", "a worn tile shows scuffs")
	DT.wear_deck(80)
	body_check(DT.deck_condition == 0 && DT.deck_state() == "holed" && DT.deck_wear_image.icon_state == "air_deck_holed", "worn to nothing it is holed")
	body_check(air_deck_crew_hit_chance(T, 25) == 50 && air_deck_crew_hit_chance(W, 25) == 25, "shots come up through a holed tile twice as often")
	var/list/holed = B.holed_decks()
	body_check(holed.len == 1 && holed[1] == DT && findtext(B.holed_deck_refusal(), "holed at 10,10"), "she will not lift off with a holed deck: [B.holed_deck_refusal()]")
	air_deck_torn(W)
	body_check(DW.deck_condition == 90, "branches wear the deck")
	air_deck_shot(E)
	body_check(DE.deck_condition >= 70 && DE.deck_condition <= 85, "a shot that thuds into the deck wears it")
	DE.deck_condition = 100
	DE.refresh_deck_wear()
	body_check(DT.mend_type() == /obj/item/airship_planks && new /obj/covers/airship_deck/steel(null):mend_type() == /obj/item/airship_planks/steel, "each deck is mended with its own planks or frame")
	C.anchored = FALSE
	body_check(DT.deck_mend_refusal(null), "a deck is not mended while she is under way")
	C.anchored = TRUE
	body_check(!DT.deck_mend_refusal(null), "held in place, her deck can be mended")

	// Airscrews.
	body_check(engine.airscrew_factor() == 1 && engine.craft_push_factor(C) == 1, "a new airscrew pushes in full")
	engine.wear_airscrew(45)
	body_check(engine.airscrew_factor() == 0.8, "a worn airscrew pushes four fifths")
	engine.wear_airscrew(35)
	body_check(engine.airscrew_factor() == 0.5, "a failing airscrew pushes half")
	engine.wear_airscrew(100)
	body_check(engine.airscrew_condition == 0 && engine.craft_push_factor(C) == 0, "a shattered airscrew pushes nothing")
	body_check(engine.craft_push_factor(null) == 1, "an engine not driving an airship ignores its airscrew")
	var/obj/structure/engine/internal/fresh = new(E)
	fresh.craft_hop_wear(C)
	body_check(fresh.airscrew_condition < 100 && fresh.airscrew_condition > 99.9, "one hop under way wears the airscrew slowly ([fresh.airscrew_condition])")
	qdel(fresh)
	var/obj/item/aircraft_blades/P = new(E)
	body_check(engine.airscrew_swap_refusal(P, null) == "Hold a wrench in your other hand.", "a swap needs a wrench in the other hand")
	engine.on = TRUE
	body_check(engine.airscrew_swap_refusal(P, null) == "Stop \the [engine] first.", "a swap needs the engine stopped")
	engine.on = FALSE
	body_check(engine.airscrew_swap_refusal(new /obj/item/aircraft_blades/rotor(null), null) == "An airship's engine takes a propeller.", "rotor blades do not fit an airship engine")

	// The window.
	G.holes = 2
	G.update_icon()
	var/list/needs = helm.lift_needs()
	body_check(("the holed deck at 10,10 mended" in needs), "the window says the holed deck must be mended")
	body_check(("an engine with a working airscrew" in needs), "and that no engine has a working airscrew")
	var/list/sections = helm.airship_sections(null)
	body_check(sections.len == 4, "the window has Condition, Gas cells, Engines and Deck sections")
	var/list/cells = helm.airship_parts("cell")
	var/list/engines = helm.airship_parts("engine")
	var/list/decks = helm.airship_parts("deck")
	body_check(cells.len == 1 && engines.len == 1 && decks.len == 3, "it finds her cell, engine and three deck tiles")
	var/list/job = helm.parse_airship_job("patch_cell:1")
	body_check(job && job[1] == "patch_cell" && job[2] == G, "a Patch button names the cell")
	body_check(!helm.parse_airship_job("patch_cell:5") && !helm.parse_airship_job("fly_away:1"), "stale or unknown job ids are refused")
	var/datum/vehicle_jobs/airship/Q = new(null, null, helm)
	body_check(Q.missing(job) == "cloth to patch it with", "patching needs cloth: [Q.missing(job)]")
	body_check(Q.missing(list("swap_airscrew", engine, null)) == "a propeller" || Q.missing(list("swap_airscrew", engine, null)) == "a wrench", "a swap asks for a propeller and a wrench")
	body_check(Q.missing(list("mend_deck", DT, null)) == "a bundle of airship planks", "mending asks for planks: [Q.missing(list("mend_deck", DT, null))]")
	body_check(findtext(Q.job_label(list("mend_deck", DT, null)), "mending the deck at 10,10"), "the queue names the job")

	// Crossing regions keeps the wear.
	var/list/wear = airship_voyage_pack_wear(B, helm.x, helm.y)
	body_check(wear.len == 3 && airship_voyage_wear_ok(wear), "worn tiles and airscrews pack for a crossing ([json_encode(wear)])")
	var/list/made = list(DT, engine)
	DT.deck_condition = 100
	engine.airscrew_condition = 100
	airship_voyage_apply_wear(wear, T, made)
	body_check(DT.deck_condition == 0 && engine.airscrew_condition == 0, "and come back on arrival")
	body_check(!airship_voyage_wear_ok(list(list(0, 0, 500, null))), "a bad wear record is refused")

/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/airship_maintenance_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
