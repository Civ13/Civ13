// Mars surface hazards, warning telemetry, Kettle/printed-room meteorites and Sol Zero radiation-mutation guard.
// Run by hand:
//   python3 tests/ecology_spawning/run_linux.py . tests/landing_party/mars_hazards_probe.dm 400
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

var/hazards_failures = 0
var/hazards_runtimes = 0

/world/Error(exception/e)
	hazards_runtimes++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/hazard_check(condition, label)
	if (!condition)
		hazards_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/mob/living/human/hazard_probe/Life()
	return

/proc/mars_hazard_checks()
	barren_hazards_reset()
	hazard_check(barren_hazard_status() == "Clear" && !barren_cold_active() && barren_dust_solar_factor() == 1, "hazards start clear")

	// Live timer check: GLOBAL_PROC_REF callback must arm and invoke cleanly without runtime.
	barren_hazards_clock()
	hazard_check(!!barren_hazard_timer, "barren_hazards_clock arms a stoppable timer")
	var/obj/structure/landed_lander/kettle/K = new(locate(158, 95, 1))
	K.deploy()
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	M.register_lander(K)
	hazard_check(barren_hazards_wanted(), "landed Kettle enables barren_hazards_wanted()")
	// Exercise the exact GLOBAL_PROC_REF callback path that previously failed with PROC_REF.
	var/datum/callback/cb = CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(barren_hazards_clock_tick))
	cb.Invoke()
	hazard_check(!!barren_hazard_timer && hazards_runtimes == 0, "barren_hazards_clock GLOBAL_PROC_REF callback invokes and re-arms with zero runtimes")

	// Warning -> active transitions for dust, cold, flare.
	hazard_check(barren_hazard_warn("dust") && barren_dust_warning > 0 && findtext(barren_hazard_status(), "Dust storm warning"), "dust warning sets lead countdown and status text")
	barren_hazards_advance_warnings(100)
	hazard_check(!barren_dust_warning && barren_dust_seconds == BARREN_DUST_SECONDS && barren_dust_solar_factor() == BARREN_DUST_SOLAR_FACTOR, "dust warning promotes to active dust storm with 20% solar")
	var/list/desert_spring = climate_weather_state("desert", WEATHER_EXTREME, 1)
	hazard_check(desert_spring[1] == "sandstorm", "barren desert climate renders sandstorm visuals in any season")
	barren_hazards_step(BARREN_DUST_SECONDS, FALSE)
	hazard_check(!barren_dust_seconds && barren_dust_solar_factor() == 1, "dust storm clears on schedule")

	hazard_check(barren_hazard_warn("cold") && barren_cold_warning > 0, "cold snap warning arms")
	barren_hazards_advance_warnings(100)
	hazard_check(barren_cold_active() && barren_ambient_c() == BARREN_AMBIENT_C - BARREN_COLD_SNAP_DROP_C, "cold snap activates and drops ambient temperature")
	barren_hazards_step(BARREN_COLD_SECONDS, FALSE)
	hazard_check(!barren_cold_active(), "cold snap clears on schedule")

	// Solar flare: open regolith and polar ice irradiate; Kettle deck and roofed printed floor shelter.
	var/mob/living/human/hazard_probe/H = new(locate(140, 140, 1))
	hazard_check(barren_hazard_warn("flare") && barren_flare_warning > 0, "solar flare warning arms")
	barren_hazards_advance_warnings(120)
	hazard_check(barren_flare_seconds == BARREN_FLARE_SECONDS, "solar flare activates after lead time")
	H.radiation = 0
	H.outside_exposure_step(get_turf(H))
	hazard_check(H.radiation >= BARREN_FLARE_DOSE, "open Mars regolith exposes crew to solar flare ([H.radiation])")

	// Check polar ice exposes too.
	var/turf/ice_turf = null
	for (var/turf/T in block(locate(1, 260, 1), locate(40, 320, 1)))
		if (istype(T, /turf/floor/beach/water/ice))
			ice_turf = T
			break
	if (ice_turf)
		H.forceMove(ice_turf)
		H.radiation = 0
		H.outside_exposure_step(ice_turf)
		hazard_check(H.radiation >= BARREN_FLARE_DOSE, "Mars polar ice also exposes unshielded crew to solar flares")

	// Kettle deck shelters from solar flare.
	H.forceMove(locate(K.x, K.y - 1, 1))
	H.radiation = 0
	H.outside_exposure_step(get_turf(H))
	hazard_check(H.radiation == 0, "Kettle cabin shelters crew from solar flares")

	// Roofed printed floor shelters from solar flare.
	var/turf/pf = locate(145, 145, 1)
	pf = printed_turf_set(pf, /turf/floor/printed)
	var/obj/roof/printed/R = new(pf)
	H.forceMove(pf)
	H.radiation = 0
	H.outside_exposure_step(pf)
	hazard_check(H.radiation == 0, "roofed printed room shelters crew from solar flares")
	qdel(R)

	// No fantasy radiation mutations on Sol Zero.
	H.radiation = 400
	H.rad_act(10)
	hazard_check(!H.orc && !H.goblin && !H.ant && !H.crab && !H.wolfman && !H.lizard && !H.gorillaman && !QDELETED(H), "Sol Zero blocks fantasy radiation mutations")

	// Meteorite targets Kettle hull panel or solar leaf.
	var/turf/khit = barren_meteor_strike_kettle(K)
	hazard_check(isturf(khit) && K.hull_breaches() == 1, "meteorite breaches a Kettle hull panel without harming crew directly")

	// Meteorite shatters a printed window in barren area.
	var/turf/wt = locate(K.x + 6, K.y, 1)
	wt = printed_turf_set(wt, /turf/floor/printed, TRUE)
	var/obj/structure/window/printed/W = new(wt)
	var/list/pw = barren_meteor_printed_targets()
	hazard_check(W in pw, "barren_meteor_printed_targets finds nearby printed windows")
	// Force strike on printed window by removing Kettle briefly.
	qdel(K)
	var/turf/whit = barren_meteor_strike()
	hazard_check(whit == wt && QDELETED(W) && (locate(/obj/structure/window_frame/printed) in wt), "meteorite shatters a printed window into a broken frame")

	barren_hazards_reset()
	qdel(H)

/proc/mars_hazards_run_checks()
	try
		mars_hazard_checks()
	catch(var/exception/e)
		hazard_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hazards_failures, "runtime_error" = hazards_runtimes > 0, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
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
		hazard_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		mars_hazards_run_checks()
