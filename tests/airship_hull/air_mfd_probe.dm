// The helm displays of a player-built airship (code/modules/naval/air_hull_mfd.dm,
// docs/vehicle-mfd.md): the pages a commissioned helm offers, who may watch
// them, what HELM and GAS read, and that the HELM keys order through the helm
// menu's own words and refusals.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/air_mfd_failures = 0
var/air_mfd_runtime = FALSE

/world/Error(exception/e)
	air_mfd_runtime = TRUE
	world.log << "Runtime: [e] [e.file]:[e.line]"

/obj/map_metadata/air_mfd_probe/New()
	return

/mob/living/human/air_mfd_probe/New()
	return

/proc/air_mfd_check(condition, label)
	if (!condition)
		air_mfd_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/air_mfd_run()
	try
		air_mfd_scenarios()
	catch(var/exception/e)
		air_mfd_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = air_mfd_failures, "runtime_error" = air_mfd_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	movementMachine = new
	map = new /obj/map_metadata/air_mfd_probe
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	spawn(0)
		air_mfd_run()

/proc/air_mfd_scenarios()
	air_mfd_check(!world.port, "the fixture has no listener")
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/dirt(locate(x, y, 1))
			new /turf/sky/building(locate(x, y, 2))

	// A loose helm on the ground is no airship.
	var/obj/structure/airship_helm/loose = new(locate(20, 5, 1))
	air_mfd_check(isnull(loose.mfd_pages(null)) && !loose.mfd_usable(null), "an uncommissioned helm offers no display")
	air_mfd_check(!length(loose.mfd_reading("HELM", null, null)), "nor any reading")

	// Five tiles of deck in a row, bow east, the helm on the second.
	for (var/x = 5 to 9)
		new /obj/covers/airship_deck(locate(x, 20, 2))
	var/turf/T = locate(6, 20, 2)
	var/obj/structure/airship_helm/helm = new(T)
	air_mfd_check(!helm.commission("Halcyon", EAST), "the airship commissions")
	var/datum/craft/air/C = helm.craft
	air_mfd_check(istype(C), "she has a craft")
	if (!istype(C))
		return
	// One full hydrogen cell, one holed helium cell half full, one empty.
	var/obj/structure/airship_gas_cell/hydro = new(locate(5, 20, 2))
	var/obj/structure/airship_gas_cell/rubber/helium = new(locate(8, 20, 2))
	helium.gas = "helium"
	helium.gas_amount = helium.gas_amount / 2
	helium.holes = 1
	var/obj/structure/airship_gas_cell/empty = new(locate(9, 20, 2))
	empty.gas = null
	empty.gas_amount = 0

	// ---- Pages and who may watch ----
	var/list/pages = helm.mfd_pages(null)
	air_mfd_check(pages && pages.len == 2 && pages[1] == "HELM" && pages[2] == "GAS", "the helm offers HELM and GAS")
	air_mfd_check(helm.mfd_kind() == "airship" && helm.mfd_title(null) == "Halcyon", "her displays are drawn as an airship's and named for her")
	var/mob/living/human/air_mfd_probe/ann = new(locate(7, 20, 2))
	ann.real_name = "Ann"
	ann.name = "Ann"
	var/mob/living/human/air_mfd_probe/bob = new(locate(8, 20, 2))
	bob.real_name = "Bob"
	bob.name = "Bob"
	air_mfd_check(helm.mfd_usable(ann) && !helm.mfd_usable(bob) && !helm.mfd_usable(null), "who stands at the helm may watch; a hand two tiles off may not")

	// ---- HELM ----
	var/list/R = helm.mfd_reading("HELM", ann, null)
	air_mfd_check(R["telegraph"] == VESSEL_SPEED_STOP && R["heading"] == "east" && R["holding"] && !R["landed"] && !R["changing_level"], "HELM reads all stop, bow east, holding position aloft ([json_encode(R)])")
	var/datum/craft_body/built/air/B = C.body
	air_mfd_check(R["lift"] == B.lift() && R["load"] == B.load() && R["load"] > 0, "HELM reads her lift and load as the helm counts them ([R["lift"]] of [R["load"]])")
	var/list/keys = R["controls"]
	air_mfd_check(("Slow ahead" in keys) && ("All stop" in keys) && ("Head north" in keys) && ("Cast off" in keys) && ("Land" in keys) && !("Full ahead" in keys) && !("Hold position" in keys) && !("Lift off" in keys), "HELM keys are the steps she can make, the headings, cast off and land ([json_encode(keys)])")
	air_mfd_check(istext(R["summary"]) && !findtext(R["summary"], "<") && findtext(R["summary"], "Halcyon"), "HELM carries her status in plain words ([R["summary"]])")
	var/datum/vehicle_mfd/view = new
	air_mfd_check(helm.mfd_order("HELM", "control", "Full ahead", ann, view) == "That order is not to hand at the helm." && C.speed == VESSEL_SPEED_STOP, "a step she cannot make is no key")
	air_mfd_check(helm.mfd_order("HELM", "throttle", "1", ann, view) == "The display makes nothing of that.", "an order the page does not have is refused")
	air_mfd_check(isnull(helm.mfd_order("GAS", "control", "Slow ahead", ann, view)) && C.speed == VESSEL_SPEED_STOP, "a helm order pressed on the GAS page does nothing")
	air_mfd_check(isnull(helm.mfd_order("HELM", "control", "Head north", ann, view)) && !C.turning_to && B.heading() == EAST, "holding position the menu's refusal stands: she does not come about")
	air_mfd_check(helm.mfd_order("HELM", "control", "Strike the airship", ann, view) == "That order is not to hand at the helm." && helm.craft == C, "the displays never strike her")
	air_mfd_check(helm.mfd_order("HELM", "control", "Refit the deck", ann, view) == "That order is not to hand at the helm.", "nor refit her deck")
	var/short = B.lift_refusal()
	air_mfd_check(isnull(helm.mfd_order("HELM", "control", "Cast off", ann, view)) && (short ? C.anchored : !C.anchored), "Cast off goes through the menu: [short ? "short of lift she stays" : "she casts off"]")
	C.set_anchor(FALSE)
	air_mfd_check(isnull(helm.mfd_order("HELM", "control", "Slow ahead", ann, view)) && C.speed == VESSEL_SPEED_SLOW, "Slow ahead rings slow ahead ([C.speed])")
	R = helm.mfd_reading("HELM", ann, null)
	air_mfd_check(R["telegraph"] == VESSEL_SPEED_SLOW && !R["holding"] && ("Hold position" in R["controls"]) && !("Cast off" in R["controls"]), "HELM reads slow ahead, cast off, with a key to hold position")
	air_mfd_check(isnull(helm.mfd_order("HELM", "control", "All stop", ann, view)) && C.speed == VESSEL_SPEED_STOP, "All stop stops her")
	air_mfd_check(isnull(helm.mfd_order("HELM", "control", "Hold position", ann, view)) && C.anchored, "Hold position holds her")
	helm.voyage_pending = TRUE
	air_mfd_check(findtext(helm.mfd_order("HELM", "control", "Slow ahead", ann, view), "voyage") && C.speed == VESSEL_SPEED_STOP, "setting out on a voyage, nobody steers her")
	helm.voyage_pending = FALSE
	ann.stat = UNCONSCIOUS
	air_mfd_check(helm.mfd_order("HELM", "control", "Slow ahead", ann, view) == "You cannot work the helm like this." && C.speed == VESSEL_SPEED_STOP, "out cold, nobody works the helm")
	ann.stat = CONSCIOUS

	// ---- GAS ----
	R = helm.mfd_reading("GAS", ann, null)
	var/list/cells = R["cells"]
	air_mfd_check(cells && cells.len == 3 && R["tiles"] == 5, "GAS lists her three cells over five tiles of deck ([json_encode(R)])")
	air_mfd_check(R["lift"] == hydro.lift() + helium.lift() + empty.lift() && R["load"] == B.load(), "GAS adds up what the cells lift against her load")
	air_mfd_check(R["hydrogen"] == 1, "one cell holds hydrogen that can burn")
	var/list/H1 = null
	var/list/H2 = null
	var/list/H3 = null
	for (var/list/cell in cells)
		if (cell["gas"] == "hydrogen")
			H1 = cell
		else if (cell["gas"] == "helium")
			H2 = cell
		else
			H3 = cell
	air_mfd_check(H1 && H1["fill"] == 1 && H1["holes"] == 0 && H1["lift"] == hydro.lift() && H1["along"] == -1 && H1["across"] == 0, "the hydrogen cell is full, whole and hangs one tile aft of the helm ([json_encode(H1)])")
	air_mfd_check(H2 && H2["fill"] == 0.5 && H2["holes"] == 1 && H2["lift"] == helium.lift() && H2["along"] == 2, "the helium cell is half full with a hole, two tiles forward ([json_encode(H2)])")
	air_mfd_check(H3 && isnull(H3["gas"]) && H3["fill"] == 0 && H3["lift"] == 0, "the empty cell reads empty and lifts nothing ([json_encode(H3)])")
	air_mfd_check(R["sinking"] == (R["lift"] < R["load"]) && !R["landed"], "GAS says she sinks only when her cells hold up less than she weighs")
	helium.burnt = TRUE
	R = helm.mfd_reading("GAS", ann, null)
	for (var/list/cell in R["cells"])
		if (cell["name"] == helium.name)
			air_mfd_check(cell["burnt"] && cell["fill"] == 0 && cell["lift"] == 0, "a burnt cell reads burnt and lifts nothing")

	// ---- Opening ----
	air_mfd_check(vehicle_mfd_open(bob, helm) != null, "a hand two tiles off cannot open her displays")
