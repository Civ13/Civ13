// Hard docking a spacecraft to a station's docking port (code/modules/space/
// spacecraft_docking.dm): latching hatch to hatch at a port that welcomes
// her, the sealed collar and its shared air, a ship held fast until she
// undocks, and the rule that both hatches are shut before the collar lets go.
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

/proc/naval_checks()
	// Parties are the ones a crew came up with (persistence/party_train.dm).
	shard_group.enabled = TRUE
	shard_group.kind = "ORBIT"
	var/alpha = orbit_claim_lot("station:civ:gaia:Alpha")
	var/beta = orbit_claim_lot("station:civ:gaia:Beta")
	naval_check(alpha == 1 && beta == 2, "two stations hold lots 1 and 2")
	var/party = "civ:gaia:Alpha"

	// ---- A station port and a ship lying off it ----
	var/obj/structure/habitat_core/airlock/dock = habitat_unfold(orbit_lot_turf(beta, 40, 40), "airlock", /obj/structure/habitat_core/airlock, WEST)
	var/obj/structure/docking_port/port = new(orbit_lot_turf(beta, 38, 40))
	var/obj/structure/habitat_core/Q = habitat_unfold(orbit_lot_turf(beta, 20, 40), "quarters")
	var/obj/structure/habitat_core/A = habitat_unfold(orbit_lot_turf(beta, 24, 40), "airlock", /obj/structure/habitat_core/airlock, EAST)
	var/obj/structure/chart_helm/orbit/helm = new(orbit_lot_turf(beta, 20, 39))
	naval_check(dock && Q && A && helm.helm_token() && helm.ship && port.owner() == "civ:gaia:Beta", "a ship of two modules lies off another party's station")
	helm.party = party
	helm.propellant = 60
	var/mob/living/human/naval_probe/crew = new(orbit_lot_turf(beta, 21, 39))
	crew.party_train_party = party
	var/mob/living/human/naval_probe/owner = new(orbit_lot_turf(beta, 40, 41))
	owner.party_train_party = "civ:gaia:Beta"
	naval_check(!port.mated_hatch() && !port.hard_docked() && !helm.dock_candidate() && !length(helm.docked_ports()), "off the port there is nothing to latch")
	naval_check(findtext(helm.hard_dock(crew), "none of her hatches"), "and a hard dock is refused for want of a port")
	naval_check(!("Hard dock" in helm.extra_orders(crew)) && !("Undock" in helm.extra_orders(crew)), "her helm offers neither order")

	// ---- Hatch to hatch ----
	var/moved = 0
	for (var/i in 1 to 11)
		helm.thrust_left = 1
		helm.thrust_dir = EAST
		if (helm.thrust_one())
			moved++
	var/obj/structure/simple_door/habitat_hatch/hers = locate() in orbit_lot_turf(beta, 37, 40)
	var/obj/structure/simple_door/habitat_hatch/theirs = locate() in orbit_lot_turf(beta, 38, 40)
	naval_check(moved == 11 && hers && theirs && port.mated_hatch() == hers && helm.dock_candidate() == port, "run in, her hatch lies against the port's ([moved])")
	naval_check("Hard dock" in helm.extra_orders(crew), "her helm offers the hard dock")
	naval_check(findtext(helm.hard_dock(crew), "does not welcome") && !port.latched, "a port shut to her party refuses the latch")
	hers.density = FALSE
	theirs.density = FALSE
	naval_check(A.breaches() == 1 && dock.breaches() == 1 && !(dock in A.open_neighbours()), "unlatched, an open hatch on either side is a breach")
	hers.density = TRUE
	theirs.density = TRUE
	port.welcome = "everyone"
	helm.thrust_left = 1
	naval_check(findtext(helm.hard_dock(crew), "still firing"), "she must be at rest")
	helm.thrust_left = 0
	naval_check(isnull(helm.hard_dock(crew)) && port.latched && port.hard_docked(), "at a port that welcomes her she latches on")
	var/list/held = helm.docked_ports()
	naval_check(length(held) == 1 && held[1] == port && helm.dock_candidate() == port, "her helm knows the port that holds her")
	naval_check(("Undock" in helm.extra_orders(crew)) && !("Hard dock" in helm.extra_orders(crew)), "and offers to undock instead")
	naval_check(findtext(port.berth_text(), "hard docked"), "the port says a ship is hard docked at it")
	naval_check(findtext(helm.hard_dock(crew), "already holds"), "a second latch is refused")
	var/list/R = helm.docking_reading(crew)
	naval_check(R["docked"] == 1, "her docking view reads docked")

	// ---- The collar is sealed ----
	naval_check(spacecraft_collar_core(get_turf(hers), A) == dock && spacecraft_collar_core(get_turf(theirs), dock) == A, "each module finds the other across the collar")
	hers.density = FALSE
	naval_check(A.breaches() == 0 && dock.breaches() == 0 && !(dock in A.open_neighbours()), "her hatch open onto the shut port hatch is no breach, and no air is shared")
	theirs.density = FALSE
	naval_check(A.breaches() == 0 && dock.breaches() == 0 && (dock in A.open_neighbours()) && (A in dock.open_neighbours()), "with both open the two modules share their air")
	var/datum/habitat_ledger/LA = A.air()
	var/datum/habitat_ledger/LD = dock.air()
	var/before_a = LA.pressure_kpa()
	var/before_d = LD.pressure_kpa()
	naval_check(A.step_air(2, 0) && dock.step_air(2, 0), "both step their air with the collar open")
	LA = A.air()
	LD = dock.air()
	naval_check(LA.pressure_kpa() > before_a * 0.9 && LD.pressure_kpa() > before_d * 0.9, "and neither vents to space ([round(before_a)] -> [round(LA.pressure_kpa())], [round(before_d)] -> [round(LD.pressure_kpa())])")
	var/turf/step_to = get_turf(theirs)
	crew.loc = get_turf(hers)
	naval_check(get_dist(crew, step_to) == 1 && istype(step_to, /turf/floor/habitat) && istype(crew.loc, /turf/floor/habitat), "the way across is one step of deck to deck")

	// ---- Held fast ----
	naval_check(findtext(helm.thrust_refusal(), "hard docked") && findtext(helm.thrust(WEST, 1), "hard docked") && helm.thrust_left == 0, "latched, her thrusters will not fire")
	naval_check(findtext(helm.depart(), "hard docked") && !helm.in_lanes(), "and she cannot leave for the lanes")
	naval_check(findtext(helm.undock(crew), "shut both hatches") && port.latched, "she cannot undock with the collar open")
	naval_check(findtext(port.release(owner), "shut both hatches") && port.latched, "nor can the station let her go")
	hers.density = TRUE
	naval_check(findtext(helm.undock(crew), "shut both hatches"), "one hatch shut is not enough")
	theirs.density = TRUE
	naval_check(isnull(helm.undock(crew)) && !port.latched && !length(helm.docked_ports()), "with both shut she undocks")
	naval_check(isnull(helm.thrust_refusal()), "and her thrusters answer again")
	theirs.density = FALSE
	naval_check(dock.breaches() == 1, "the port's hatch opens onto space once more")
	theirs.density = TRUE

	// ---- The station's own release, the view's order, and a ship that is gone ----
	var/datum/docking_view/W = new
	W.viewer = crew
	W.helm = helm
	naval_check(isnull(W.helm_order(crew, "dock")) && port.latched, "the docking view's button latches her")
	naval_check(isnull(port.release(owner)) && !port.latched, "the station's owners can let her go from the port")
	naval_check(isnull(W.helm_order(crew, "dock")) && port.latched, "she latches again")
	naval_check(isnull(W.helm_order(crew, "dock")) && !port.latched, "and the same button undocks her")
	qdel(W)
	naval_check(isnull(helm.hard_dock(crew)), "docked once more")
	port.barred_inside = TRUE
	naval_check(port.bar_side(crew) == "outside" && isnull(port.bar_side(owner)), "the port still knows its sides with her hull against it")
	crew.loc = orbit_lot_turf(beta, 39, 40)
	naval_check(port.bar_side(crew) == "inside" && !port.CanPass(crew, get_turf(hers)), "barred from inside, nobody crosses out to the ship")
	port.barred_inside = FALSE
	naval_check(port.CanPass(crew, get_turf(hers)), "unbarred, the way is open")
	port.latched = TRUE
	qdel(hers)
	naval_check(!port.hard_docked() && !port.latched, "a latch with no hatch left against it is open again")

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
