// ILS approach cases (aircraft_ils.dm), run by probe.dm after the Huey cases
// and before the plane cases. They use the west strip (x 1-10) with open air
// above it and a runway of their own, and remove everything they build.
//
// The localizer stands at the south end of the runway beaming north; planes
// land heading south, toward it. The glide slope antenna stands beside the
// runway 38 tiles up the beam.

// A station powered for the probe: the fixture has no cable grid.
/proc/ils_probe_power(obj/structure/ils/S, on = TRUE)
	S.power_ok = on
	S.powered_until = world.time + 100000
	S.update_icon()

/proc/ils_probe_x(obj/structure/vehicleparts/axis/aircraft/A)
	. = 1000
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		. = min(., F.x)

// The runway approach of that name on the probe's strip (x 4), or null.
/proc/ils_probe_runway(name)
	for (var/datum/ils_approach/runway/R in aircraft_runway_approaches())
		if (R.approach_name() == name && R.tx == 4 && R.z == 1)
			return R
	return null

/proc/ils_probe_tunable(obj/structure/vehicleparts/axis/aircraft/A, name)
	for (var/datum/ils_approach/P in A.ils_tunable())
		if (P.approach_name() == name)
			return P
	return null

/proc/aircraft_ils_checks()
	for (var/x = 1, x <= 10, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf/sky/building(locate(x, y, 2))
	var/list/laid = list()
	for (var/y = 1, y <= 55, y++)
		for (var/x = 3, x <= 5, x++)
			laid += new /obj/covers/roads/modern/runway(locate(x, y, 1))

	var/obj/structure/ils/localizer/L = new(locate(4, 2, 1))
	L.set_dir(NORTH)
	var/obj/structure/ils/glideslope/G = new(locate(6, 40, 1))
	aircraft_check((L in ils_stations) && (G in ils_stations), "built ILS stations are listed")
	aircraft_check(L.landing_dir() == SOUTH && L.approach_name() == "ILS 18", "a localizer beaming north serves landings heading south as ILS 18")
	aircraft_check(L.ils_glideslope() == G, "the glide slope antenna beside the runway pairs with the localizer on its course")

	// Runways show up as approaches of their own (aircraft_runways.dm).
	var/datum/ils_approach/runway/R36 = ils_probe_runway("RWY 36")
	var/datum/ils_approach/runway/R18 = ils_probe_runway("RWY 18")
	aircraft_check(R36 && R36.landing_dir() == NORTH && R36.ty == 3 && R36.length == 55 && R36.width == 3, "a 3 by 55 strip gives RWY 36, landing north with touchdown two tiles in from its south end")
	aircraft_check(R18 && R18.landing_dir() == SOUTH && R18.ty == 53, "and RWY 18 the other way, touching down two tiles in from its north end")
	aircraft_check(R18 && aircraft_runway_has_localizer(R18) && R36 && !aircraft_runway_has_localizer(R36), "the localizer serves RWY 18; nothing serves RWY 36")
	aircraft_check(R36 && R36.signal_ok() && R36.glide_point(), "a runway approach needs no power and has a glide path")
	var/list/advert = aircraft_runway_advert()
	var/advertised = FALSE
	for (var/list/W in advert["runways"])
		if (W[1] == "RWY 36" && W[2] == NORTH && W[3] == 4 && W[4] == 3)
			advertised = TRUE
	aircraft_check(advertised && advert["size"][1] == world.maxx, "the land tells the others its runways and size")
	var/list/cleaned = aircraft_runway_clean_advert(list("size" = list(300, 200), "runways" = list(list("RWY 09", EAST, 10, 20), list("RWY 09", 3, 10, 20), list("bad"), "junk")))
	aircraft_check(length(cleaned["runways"]) == 1 && cleaned["size"][2] == 200, "a peer's runway advert keeps only well formed runways")
	var/serial = aircraft_runway_serial
	var/obj/covers/roads/modern/runway/extra = new(locate(8, 58, 1))
	aircraft_check(aircraft_runway_serial == serial + 1 && ils_probe_runway("RWY 36"), "laying a runway tile tells the tracer to trace again")
	qdel(extra)
	aircraft_check(L.icon_state == "localizer_off" && !L.ils_powered(), "an unwired localizer is dark")
	ils_probe_power(L)
	ils_probe_power(G)
	aircraft_check(L.icon_state == "localizer" && G.icon_state == "glideslope", "powered stations show their lit state")

	var/mob/living/aircraft_probe/pilot = new(locate(4, 58, 1))
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(2, 56, 1))
	if (!istype(A))
		aircraft_check(FALSE, "the ILS plane builds")
		return
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.on = TRUE
	A.driver = pilot
	aircraft_check(isnull(A.ils_reading()), "with nothing tuned the instrument is blank")
	var/datum/ils_approach/localizer/tuned_loc = ils_probe_tunable(A, "ILS 18")
	aircraft_check(istype(tuned_loc) && tuned_loc.station() == L, "the receiver lists the localizer in range")
	aircraft_check(ils_probe_tunable(A, "RWY 36") && !ils_probe_tunable(A, "RWY 18"), "it lists RWY 36 too, but not RWY 18, which the localizer serves")
	A.ils_tune(L)
	var/list/R = A.ils_reading()
	aircraft_check(R && R["signal"] && R["heading_ok"] && R["loc_dev"] == 0, "on the ground at the runway's head, facing down it, the plane is on the localizer")

	// In the air above the approach, 2 tiles east of the centreline, high.
	A.aircraft_shift(2, 2, 0)
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = 10
	A.target_altitude = 10
	A.moving = TRUE
	A.currentspeed = A.landing_gear
	A.vehicle_m_delay = A.get_speed()
	R = A.ils_reading()
	aircraft_check(R && R["signal"] && R["loc_dev"] == -2, "two tiles east of the course reads as left of it, looking the way she lands")
	aircraft_check(R && R["gs"] && R["dist"] == 17 && R["gs_path"] == 8 && R["gs_dev"] == 2, "the glide path reads 17 tiles to touchdown, path at height 8, the plane 2 above it")

	// Approach mode: arm, capture, slip back onto the centreline.
	aircraft_check(A.ils_couple(pilot) && A.ils_coupled && !A.ils_captured, "approach mode arms in the beam")
	A.ils_watch_tick()
	aircraft_check(A.ils_captured, "pointing down the approach, it captures the localizer")
	var/x_before = ils_probe_x(A)
	A.ils_watch_tick()
	aircraft_check(ils_probe_x(A) == x_before - 1 && A.airborne() && A.flight_z() == 2, "the autopilot slips the plane one tile back toward the centreline")
	A.ils_slip_at = 0
	A.ils_watch_tick()
	R = A.ils_reading()
	aircraft_check(R["loc_dev"] == 0, "a second slip puts it on the centreline")

	// Down the glide path.
	A.ils_after_move()
	aircraft_check(A.target_altitude == 8 && !A.ils_gs_captured, "above the glide path the autopilot descends to meet it")
	aircraft_check(A.ils_marker == 1, "the outer marker sounds inside 20 tiles")

	// Fly it in, one tile at a time, as the movement loop does.
	var/steps = 0
	var/flared = FALSE
	for (var/i = 1, i <= 30 && A.ils_coupled && A.airborne(), i++)
		if (!aircraft_step(A))
			break
		steps++
		flared = flared || A.ils_flare
		A.ils_watch_tick()
		flared = flared || A.ils_flare
	aircraft_check(steps >= 10 && flared, "the coupled approach flies in and flares at minimums")
	aircraft_check(A.ils_marker == 2, "the middle marker sounded on the way in")
	aircraft_check(!A.airborne() && A.on_runway() && A.currentspeed == 0 && !A.moving, "the autopilot lands it on the runway and brakes to a stop")
	aircraft_check(!A.ils_coupled, "on the ground approach mode is off")

	// The pilot's own Climb disconnects a coupled approach.
	A.aircraft_shift(2, 0, 4)
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = 6
	A.target_altitude = 6
	A.ils_couple(pilot)
	A.ils_watch_tick()
	A.ils_after_move()
	aircraft_check(A.ils_captured && A.ils_set_target == A.target_altitude, "re-armed, it captures again and sets the height")
	A.climb(pilot)
	A.ils_watch_tick()
	aircraft_check(!A.ils_coupled, "pressing Climb takes the controls back")

	// Turning away from the approach is out of the beam's heading.
	A.ils_couple(pilot)
	A.ils_watch_tick()
	A.dir = NORTH
	A.ils_watch_tick()
	aircraft_check(!A.ils_coupled, "turning off the approach disconnects it")
	A.dir = SOUTH

	// A dark localizer gives no signal, and approach mode will not arm.
	ils_probe_power(L, FALSE)
	R = A.ils_reading()
	aircraft_check(R && !R["signal"] && !A.ils_couple(pilot), "an unpowered localizer gives no signal and approach mode refuses")
	ils_probe_power(L)
	// Without a glide slope it is a localizer-only approach.
	qdel(G)
	L.paired_checked_at = -100
	R = A.ils_reading()
	aircraft_check(R && R["signal"] && !R["gs"], "without its glide slope antenna the approach gives the course only")
	A.ils_couple(pilot)
	A.ils_watch_tick()
	aircraft_check(A.ils_coupled && A.ils_captured, "the localizer-only approach captures before the station is removed")
	qdel(L)
	aircraft_check(isnull(A.ils_reading()) && isnull(A.ils_tuned) && !(L in (ils_stations || list())), "the cockpit read clears the tuning after its localizer is removed")
	A.ils_watch_tick()
	aircraft_check(!A.ils_coupled && !A.ils_captured, "the flight watch disconnects even when the cockpit already cleared the tuning")

	aircraft_autopilot_checks(A, pilot, laid)
	aircraft_mfd_checks(A, pilot)

	A.set_flight_state(AIRCRAFT_GROUND)
	for (var/atom/movable/part in A.components.Copy())
		if (part != A)
			qdel(part)
	qdel(A)
	qdel(pilot)
	for (var/obj/O in laid)
		qdel(O)

// The autopilot flies a runway's own approach from off it (aircraft_autopilot.dm).
// The strip is cut to y 40-55 so there is room south of it to join the course.
/proc/aircraft_autopilot_checks(obj/structure/vehicleparts/axis/aircraft/A, mob/living/pilot, list/laid)
	for (var/obj/covers/roads/modern/runway/W in laid.Copy())
		if (W.y < 40)
			laid -= W
			qdel(W)
	var/datum/ils_approach/runway/R36 = ils_probe_runway("RWY 36")
	aircraft_check(R36 && R36.ty == 42 && R36.length == 16 && R36.threshold_along() == 14, "the shortened strip gives RWY 36 touching down at y 42, 14 tiles in from the beam's origin")
	if (!R36)
		return
	aircraft_check(R36.in_beam(14 + 50, 0) && !R36.in_beam(14 + 70, 0), "a runway's beam reaches out past its threshold, not from its far end")

	// Airborne over the runway, heading south (outbound): it keeps flying out.
	A.set_flight_state(AIRCRAFT_GROUND)
	var/list/c = A.ils_centre()
	A.aircraft_shift(2, round(4 - c[1]), round(50 - c[2]))
	A.set_flight_state(AIRCRAFT_LOW)
	A.dir = SOUTH
	A.altitude = 10
	A.target_altitude = 10
	A.moving = TRUE
	A.currentspeed = A.landing_gear
	A.vehicle_m_delay = A.get_speed()
	A.ils_tune(R36)
	aircraft_check(A.ils_couple(pilot) && A.ils_coupled && !A.ils_captured, "approach mode arms anywhere in the land, out of the beam's heading")
	A.wheel.lastdirchange = -100
	A.ils_after_move()
	aircraft_check(A.dir == SOUTH && A.target_altitude == AIRCRAFT_SURFACE_CEILING + 2 && A.currentspeed == A.landing_gear + 1, "over the runway it flies out along the course at cruise height")

	// Out past the intercept point, three tiles right of the course: across to it.
	A.aircraft_shift(2, 3, -34)
	A.wheel.lastdirchange = -100
	A.ils_after_move()
	aircraft_check(A.dir == WEST, "past the intercept point, right of the course, it turns across toward the centreline")
	A.aircraft_shift(2, -3, 0)
	A.wheel.lastdirchange = -100
	A.ils_after_move()
	aircraft_check(A.dir == NORTH, "on the centreline it turns down the approach")
	A.ils_watch_tick()
	aircraft_check(A.ils_captured && A.ils_coupled, "pointing down the approach, it captures the runway's course")

	// Down the glide path and onto the runway.
	var/flared = FALSE
	for (var/i = 1, i <= 60 && A.ils_coupled && A.airborne(), i++)
		if (!aircraft_step(A))
			break
		A.ils_watch_tick()
		flared = flared || A.ils_flare
	aircraft_check(flared && !A.airborne() && A.runway_share(A.flight_z()) >= 0.5 && A.currentspeed == 0, "it flies RWY 36 down to a landing on the runway by itself")

	// A flight plan in this land ends on the same approach (flight plans across lands
	// hand over at each edge: crossing.dm covers the edge flight itself).
	var/list/plan = list("to" = flight_plan_here(), "place" = "this land", "runway" = "RWY 36", "land" = NORTH, "tx" = 4, "ty" = 42, "legs" = list())
	aircraft_check(flight_plan_ok(plan), "a flight plan to a runway here is well formed")
	aircraft_check(!flight_plan_ok(plan.Copy() + list("legs" = list(list("europe", "up", 0.5)))) && !flight_plan_ok(list("runway" = "RWY 36")), "malformed flight plans are refused")
	A.ils_tune(null)
	A.flight_plan = plan
	A.autopilot_dir = null
	A.aircraft_shift(2, 0, -20)
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = 10
	A.target_altitude = 10
	A.moving = TRUE
	A.currentspeed = A.landing_gear
	A.ils_after_move()
	var/datum/ils_approach/P = A.ils_tuned_approach()
	aircraft_check(P && P.approach_name() == "RWY 36" && A.ils_coupled && A.flight_plan, "in the air the plan tunes its runway and couples approach mode")
	A.dir = WEST
	A.ils_watch_tick()
	aircraft_check(!A.ils_coupled && !A.flight_plan, "a turn of the pilot's own drops the approach and the plan")
	A.dir = NORTH

	// Planning between lands (the world links table).
	var/list/route = flight_plan_route("europe", "asia")
	aircraft_check(length(route) == 1 && route[1][1] == "europe" && route[1][2] == "east" && route[1][4] == "west", "Europe to Asia is one leg, out over Europe's east edge")
	aircraft_check(isnull(flight_plan_route("europe", "europe")) && isnull(flight_plan_route("atlantis", "asia")), "no route to the land she is in or from a land off the table")
	var/list/fuel = A.flight_plan_fuel(100, list(1))
	aircraft_check(fuel[1] > A.flight_fuel_for_tiles(100, TRUE) && fuel[1] > 0 && fuel[2] > 0, "a plan's fuel adds each crossing's charge to the flight over land, against the tank")
	var/list/distance = A.flight_plan_distance(route, "asia", 10, 10)
	aircraft_check(distance[1] > 0 && distance[2][1] == route[1][6], "a plan's distance counts the land flown and the sea legs of each crossing")
	var/list/record = list("v" = 1)
	aircraft_check(!air_crossing_plane_ok(record + list("plan" = list("runway" = 1))), "a crossing record with a malformed plan is refused")

// The cockpit displays (aircraft_mfd.dm) read and work the same procs as the
// control column and the ILS menu. Called with her flying low over the strip
// and RWY 36 known; no window is opened (the fixture has no client).
/proc/aircraft_mfd_checks(obj/structure/vehicleparts/axis/aircraft/A, mob/living/pilot)
	var/list/pages = A.mfd_pages(pilot)
	aircraft_check(pages && pages.len == 5 && pages[1] == "FLIGHT" && pages[2] == "ILS" && pages[3] == "AUTO" && pages[4] == "TRAFFIC" && pages[5] == "WEAPONS", "a plane offers the FLIGHT, ILS, AUTO, TRAFFIC and WEAPONS displays")
	var/mob/living/human/stranger = new(locate(1, 1, 1))
	aircraft_check(A.mfd_usable(pilot) && !A.mfd_usable(stranger), "her pilot may watch the displays; someone outside her may not")
	var/datum/vehicle_mfd/view = new
	aircraft_check(A.mfd_order("FLIGHT", "control", "climb", stranger, view) == "Only the pilot at the controls can do that.", "nobody but the pilot works the controls from a display")
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = 6
	A.target_altitude = 6
	var/list/F = A.mfd_reading("FLIGHT", pilot, view)
	aircraft_check(F["state"] == "LOW" && F["alt"] == 6 && F["pilot"] && islist(F["warn"]), "the FLIGHT page reads her flight state, height and warnings")
	A.mfd_order("FLIGHT", "control", "climb", pilot, view)
	aircraft_check(A.target_altitude > 6, "CLIMB on the FLIGHT page climbs as the control column does")
	aircraft_check(A.mfd_order("FLIGHT", "control", "barrel_roll", pilot, view) == "There is no such control.", "an unknown control is refused")
	// ILS: tune from the list, arm and disconnect approach mode, switch off.
	A.ils_tune(null)
	var/list/I = A.mfd_reading("ILS", pilot, view)
	var/key = null
	for (var/list/E in I["approaches"])
		if (E["name"] == "RWY 36")
			key = E["key"]
	aircraft_check(key && isnull(I["tuned"]), "the ILS page lists RWY 36 with nothing tuned")
	A.mfd_order("ILS", "tune", key, pilot, view)
	var/datum/ils_approach/P = A.ils_tuned_approach()
	aircraft_check(P && P.approach_name() == "RWY 36", "clicking an approach on the ILS page tunes it")
	aircraft_check(A.mfd_order("ILS", "tune", "nowhere@1,1,1", pilot, view) && A.ils_tuned_approach() == P, "an approach that is not there is refused and the tuning kept")
	A.mfd_order("ILS", "approach", null, pilot, view)
	I = A.mfd_reading("ILS", pilot, view)
	aircraft_check(A.ils_coupled && I["coupled"] && I["tuned"] == key, "APPR on the ILS page arms approach mode")
	A.mfd_order("ILS", "approach", null, pilot, view)
	aircraft_check(!A.ils_coupled, "pressed again it disconnects")
	aircraft_check(A.mfd_order("AUTO", "approach", null, pilot, view) == null && !A.ils_coupled, "an order pressed for another page does nothing")
	A.mfd_order("ILS", "ils_off", null, pilot, view)
	aircraft_check(isnull(A.ils_tuned), "ILS OFF switches the receiver off")
	// AUTO: pick a runway here, reckon the trip, set the plan, cancel it.
	var/list/U = A.mfd_reading("AUTO", pilot, view)
	var/dest = null
	for (var/list/D in U["dests"])
		if (D["runway"] == "RWY 36" && D["crossings"] == 0)
			dest = D["key"]
	aircraft_check(dest && U["status"] == "OFF", "the AUTO page lists RWY 36 here as a destination, autopilot off")
	aircraft_check(A.mfd_order("AUTO", "set", null, pilot, view) == "Pick a runway first.", "SET PLAN needs a runway picked")
	A.mfd_order("AUTO", "pick", dest, pilot, view)
	U = A.mfd_reading("AUTO", pilot, view)
	var/list/pick = U["pick"]
	aircraft_check(pick && pick["key"] == dest && pick["tiles"] > 0 && isnum(pick["need"]), "picking it reckons the trip and its fuel")
	if (pick && pick["short"])
		aircraft_check(A.mfd_order("AUTO", "set", null, pilot, view) && !A.flight_plan, "a plan the tank will not cover needs SET ANYWAY")
		A.mfd_order("AUTO", "force", null, pilot, view)
	else
		A.mfd_order("AUTO", "set", null, pilot, view)
	aircraft_check(A.flight_plan && A.flight_plan["runway"] == "RWY 36", "SET PLAN sets the flight plan")
	U = A.mfd_reading("AUTO", pilot, view)
	aircraft_check(U["plan"] && U["plan"]["runway"] == "RWY 36" && U["status"] != "OFF", "the AUTO page shows the plan and what the autopilot is doing")
	A.mfd_order("AUTO", "cancel", null, pilot, view)
	aircraft_check(!A.flight_plan && !A.ils_coupled, "CANCEL drops the plan")
	qdel(view)
	qdel(stranger)
