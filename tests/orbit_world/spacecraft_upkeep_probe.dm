// Spacecraft upkeep (docs/vehicle-maintenance.md part 8a, space/spacecraft_upkeep.dm):
// thruster wear and refit, breaches, hatches and life support in the Inspect window.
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

/proc/probe_count(z, path)
	. = 0
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		if (istype(T, path))
			.++

// Steps the chart until the ship has left the lanes or her token lies still.
/proc/probe_passage(obj/structure/chart_helm/orbit/H)
	var/datum/chart/C = orbit_chart()
	for (var/i = 1, i <= 3000, i++)
		if (!C.run_step())
			return i
	return 0

/proc/naval_checks()
	var/alpha = orbit_claim_lot("station:civ:gaia:Alpha")
	var/obj/structure/habitat_core/Q = habitat_unfold(orbit_lot_turf(alpha, 20, 20), "quarters")
	habitat_unfold(orbit_lot_turf(alpha, 24, 20), "airlock", /obj/structure/habitat_core/airlock, EAST)
	var/obj/structure/chart_helm/orbit/helm = new(orbit_lot_turf(alpha, 20, 19))
	naval_check(helm.helm_token() && helm.ship, "the ship is made")
	naval_check(helm.thruster_condition == 100 && helm.thruster_burn_factor() == 1, "new thrusters burn at the plain rate")
	naval_check(helm.upkeep_cores().len == 2, "the window sees her two modules")
	var/list/sec = helm.spacecraft_sections(null)
	naval_check(sec.len == 4, "Condition, Propulsion and a section per module ([sec.len])")

	// Thruster wear by propellant.
	helm.propellant = 60
	helm.thrust(EAST, 2)
	while (helm.thrust_left > 0)
		if (!helm.thrust_one())
			break
	naval_check(helm.propellant == 58 && abs(helm.thruster_condition - 99.6) < 0.001, "two tiles burn two units and wear the thrusters a little ([helm.thruster_condition])")
	helm.thruster_condition = 0
	naval_check(helm.thruster_burn_factor() == 1.5, "worn out, they burn half again")
	helm.thrust(EAST, 1)
	helm.thrust_one()
	naval_check(helm.propellant == 56.5, "a tile costs 1.5 units on worn-out thrusters ([helm.propellant])")
	naval_check(findtext(helm.read_text(), "Thrusters: 0%"), "the console shows the thrusters")
	naval_check(isnull(helm.thruster_refit_refusal()), "lying off a station they can be refitted")
	var/list/job = helm.parse_spacecraft_job("thrusters")
	var/mob/living/human/naval_probe/crew = new(orbit_lot_turf(alpha, 21, 19))
	var/datum/vehicle_jobs/spacecraft/J = new(crew, null, helm)
	naval_check(J.missing(job) == "2 steel sheets", "a refit names the steel it needs ([J.missing(job)])")
	var/obj/item/stack/material/steel/S = new(get_turf(Q))
	S.amount = 5
	naval_check(J.missing(job) == "a welder", "then a welder ([J.missing(job)])")

	// A breach and a hatch.
	var/turf/hit = locate(Q.x, Q.y + 2, 1)
	hit.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	naval_check(Q.breaches() >= 1 && (hit in spacecraft_breach_tiles(Q)), "a punched-out hull tile is a breach to seal")
	var/list/seal = helm.parse_spacecraft_job("seal:[hit.x]:[hit.y]")
	naval_check(seal && seal[2] == hit, "the window's seal button names the breach")
	naval_check(J.missing(seal) == "a habitat sealant", "sealing wants a sealant")
	new /obj/item/habitat_sealant(get_turf(Q))
	naval_check(!J.missing(seal), "with a sealant aboard it can be sealed")
	naval_check(J.inside_beside(hit) && istype(J.inside_beside(hit), /turf/floor/habitat), "the breach is sealed from inside")
	crew.loc = J.inside_beside(hit)
	naval_check(J.do_job(seal) && istype(hit, /turf/wall/habitat_shell), "the seal job closes the breach")
	var/obj/structure/simple_door/habitat_hatch/D = locate() in locate(Q.x + 2, Q.y, 1)
	naval_check(D, "the docked modules share a hatch")
	if (D)
		D.health = D.initial_health / 2
		naval_check(D in spacecraft_hurt_hatches(Q), "a hit hatch is listed")
		naval_check(helm.parse_spacecraft_job("hatch:[D.x]:[D.y]")[2] == D, "and has a weld button")
		naval_check(J.missing(list("hatch", D, null)) == "a welder", "welding it wants a welder")

	// Life support.
	var/obj/structure/life_support/scrubber/scrub = new(locate(Q.x - 1, Q.y + 1, 1))
	scrub.sorbent = 20
	naval_check(scrub in spacecraft_scrubbers(Q), "the module's scrubber is listed")
	naval_check(J.missing(list("sorbent", scrub, null)) == "a sorbent cartridge", "a spent bed wants a cartridge")
	new /obj/item/sorbent_cartridge(locate(Q.x - 1, Q.y, 1))
	crew.loc = locate(Q.x - 1, Q.y, 1)
	naval_check(J.do_job(list("sorbent", scrub, null)) && scrub.sorbent == 100, "the cartridge job refills the bed")
	sec = helm.spacecraft_sections(crew)
	naval_check(sec.len == 4, "the window still draws with work in hand")
	var/list/jobs = helm.spacecraft_jobs(crew)
	naval_check(islist(jobs), "fix-everything builds a list")
	qdel(J)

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
