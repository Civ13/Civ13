// Plane maintenance (docs/vehicle-maintenance.md part 5, aircraft_maintenance.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/aircraft_maintenance_probe/New()
	return
var/plane_failures = 0
var/plane_runtime_error = FALSE
/proc/plane_check(condition, label)
	if (!condition)
		plane_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	plane_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/plane_overlay_states(atom/A)
	. = list()
	for (var/O in A.overlays)
		var/image/I = O
		. += "[I.icon_state]"

/proc/plane_section_titles(list/sections)
	. = list()
	for (var/list/S in sections)
		. += S["title"]

/proc/plane_any_buttons(list/sections)
	for (var/list/S in sections)
		for (var/list/R in S["rows"])
			if (R["buttons"])
				return TRUE
	return FALSE

/proc/plane_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)
			new /turf/sky/building(locate(x, y, 2))
	for (var/y = 1, y <= 20, y++)
		for (var/x = 3, x <= 5, x++)
			new /obj/covers/roads/modern/runway(locate(x, y, 1))

	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(2, 15, 1))
	plane_check(istype(A) && A.frames().len == 12, "the light plane builds")
	var/list/groups = A.airframe_groups()
	plane_check(("fuselage" in groups) && ("wings" in groups) && ("tail" in groups), "its sections fall into fuselage, wings and tail")
	var/obj/structure/vehicleparts/frame/car/aircraft/wing = A.group_frame("wings")
	var/obj/structure/vehicleparts/frame/car/aircraft/tail = A.group_frame("tail")
	plane_check(istype(wing, /obj/structure/vehicleparts/frame/car/aircraft/wing) && findtext("[tail.type]", "/tail"), "a wing is a wing section and the tail a tail section")

	// The pool and its split.
	A.airframe_damage = 30
	var/list/D = A.section_damages()
	plane_check(D["fuselage"] == 30 && D["wings"] == 0, "damage set on the total alone lands on the fuselage")
	A.airframe_damage = 0
	D = A.section_damages()
	plane_check(D["fuselage"] == 0, "a whole airframe clears every section")
	var/roll = A.takeoff_distance(TRUE)
	plane_check(A.wing_roll_factor() == 1 && A.aircraft_ceiling() == AIRCRAFT_MAX_ALTITUDE, "whole wings change nothing")
	A.damage_section("wings", 50)
	plane_check(A.airframe_damage == 50 && round(A.wing_condition()) == 33, "50 damage on the wings leaves them a third whole")
	plane_check(A.wing_roll_factor() == 1.25 && A.takeoff_distance(TRUE) > roll, "worn wings lengthen the takeoff roll ([roll] to [A.takeoff_distance(TRUE)])")
	plane_check(A.aircraft_ceiling() < AIRCRAFT_MAX_ALTITUDE && A.aircraft_ceiling() > AIRCRAFT_SURFACE_CEILING, "worn wings lower the ceiling")
	plane_check("airframe_worn" in plane_overlay_states(wing), "worn wings look worn")
	A.damage_section("wings", 10)
	plane_check(A.aircraft_ceiling() == AIRCRAFT_SURFACE_CEILING && ("airframe_torn" in plane_overlay_states(wing)), "failing wings keep her below cruise and look torn")
	plane_check(!A.flight_part_refusal(), "failing wings still fly")
	A.damage_section("wings", 20)
	plane_check(A.wing_condition() == 0 && findtext(A.flight_part_refusal(), "wings"), "torn-through wings refuse a takeoff")
	plane_check("the wings welded" in A.drive_needs(), "the window says the wings need welding")
	var/mended = A.weld_section("wings")
	plane_check(mended == 50 && A.airframe_damage == 30 && A.section_damages()["wings"] == 30, "a weld on a wing mends the wings first")
	A.weld_section("tail")
	plane_check(A.airframe_damage == 0 && A.wing_condition() == 100 && !("airframe_torn" in plane_overlay_states(wing)), "a weld on a whole section mends the worst one")
	A.warhead_hit(40, 0)
	var/sum = 0
	for (var/g in A.section_damages())
		sum += A.section_damages()[g]
	plane_check(A.airframe_damage == 40 && sum == 40, "a warhead's damage lands on one group and the total")
	A.airframe_damage = 0

	// Landing gear.
	plane_check(A.gear_condition() == 100, "new gear is whole")
	A.landing_gear_touchdown(TRUE)
	plane_check(A.gear_condition() == 99.5, "a runway landing wears the gear a little")
	A.landing_gear_touchdown(FALSE)
	plane_check(A.gear_condition() == 98, "a field landing wears it more")
	for (var/obj/structure/vehicleparts/movement/W in A.wheels)
		W.condition = 20
	A.landing_gear_touchdown(TRUE)
	plane_check(!A.landing_gear_broken(), "failing gear still lands on a runway")
	A.landing_gear_touchdown(FALSE)
	plane_check(A.landing_gear_broken() && ("the landing gear mended" in A.drive_needs()), "failing gear buckles on open ground")
	A.mend_landing_gear()
	plane_check(A.gear_condition() == 100 && !A.landing_gear_broken(), "mending fixes the whole gear")

	// The propeller.
	var/list/blades = A.blade_frames()
	plane_check(blades.len == 1, "the light plane has one propeller")
	var/obj/structure/vehicleparts/frame/car/aircraft/nose = blades[1]
	plane_check(nose.blade_kind() == "propeller" && nose.prop_state == "prop", "on the nose")
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.on = TRUE
	A.wear_blades_second()
	plane_check(nose.blade_condition < 100 && nose.blade_condition > 99.99, "a second of flight wears the blades a hair")
	A.wear_blades(nose, 50)
	plane_check(A.blade_pace_factor() == 1.1 && A.blade_climb_penalty() == 1, "worn blades fly and climb slower")
	plane_check(A.aircraft_climb_rate() == 1, "a normal load climbs one level a tile on worn blades")
	A.wear_blades(nose, 100)
	plane_check(nose.blade_condition == 0 && !E.on && A.blades_thrust_lost(), "broken blades stop the engine")
	plane_check(findtext(A.flight_part_refusal(), "propeller") && ("new blades" in A.drive_needs()), "and refuse a takeoff")
	plane_check("prop_broken" in plane_overlay_states(nose), "broken blades are drawn splintered")
	plane_check(A.losing_lift(), "broken blades lose lift")
	var/obj/item/aircraft_blades/spare = new(locate(1, 1, 1))
	var/obj/item/aircraft_blades/rotor/wrong = new(locate(1, 1, 1))
	plane_check(nose.blade_swap_refusal(wrong, null) == "Those blades don't fit a propeller.", "rotor blades don't fit a propeller")
	E.on = TRUE
	plane_check(nose.blade_swap_refusal(spare, null) == "Stop the engine first.", "the engine must be stopped for a swap")
	E.on = FALSE
	plane_check(!nose.blade_swap_refusal(spare, null), "stopped on the ground, the spare fits")
	spare.condition = 0
	plane_check(nose.blade_swap_refusal(spare, null) == "The fitted blades are in no worse shape than those.", "a spare no better is refused")
	nose.blade_condition = 100
	nose.update_icon()
	plane_check("prop" in plane_overlay_states(nose), "whole blades are drawn as before")

	// The canopy.
	var/obj/structure/vehicleparts/frame/car/aircraft/C = A.canopy_frame()
	plane_check(istype(C, /obj/structure/vehicleparts/frame/car/aircraft/cockpit), "the canopy is over the cockpit")
	A.canopy_hit(wing, 50)
	plane_check(!wing.canopy_cracked, "a hit elsewhere leaves the canopy alone")
	for (var/i = 1 to 200)
		if (C.canopy_cracked)
			break
		A.canopy_hit(C, 50)
	plane_check(C.canopy_cracked && !C.canopy_gone, "hits on the cockpit crack the canopy")
	var/obj/structure/vehicleparts/frame/car/aircraft/glass = A.canopy_glass_frame()
	plane_check(glass != C && glass.blade_kind() == "propeller", "the light plane's windscreen is drawn on the nose ahead of the cockpit")
	plane_check(("canopy_cracked" in plane_overlay_states(glass.roof)) && !("canopy_cracked" in plane_overlay_states(C.roof)), "the crack is drawn on the windscreen")
	for (var/i = 1 to 200)
		if (C.canopy_gone)
			break
		A.canopy_hit(C, 50)
	plane_check(C.canopy_gone && !C.canopy_cracked, "a cracked canopy shatters at a later hit")

	// The window.
	C.canopy_gone = FALSE
	plane_check(A.inspect_covered() && A.ready_label() == "Ready to fly", "the Inspect window covers planes")
	plane_check(!A.drive_needs().len, "a whole, fuelled plane is ready to fly[A.drive_needs().len ? ": [english_list(A.drive_needs())]" : ""]")
	var/list/sections = A.inspect_sections(null)
	var/list/titles = plane_section_titles(sections)
	plane_check(("Airframe" in titles) && ("Blades and canopy" in titles) && ("Engine, fuel and seat" in titles), "the window lists the airframe, blades and canopy ([english_list(titles)])")
	A.damage_section("tail", 20)
	sections = A.inspect_sections(null)
	plane_check(plane_any_buttons(sections), "on the ground a worn tail gets a Weld button")
	A.flight_state = AIRCRAFT_LOW
	sections = A.inspect_sections(null)
	plane_check(!plane_any_buttons(A.kind_sections(null)), "in flight the window shows condition only")
	A.flight_state = AIRCRAFT_GROUND
	plane_check("weld_airframe" in vehicle_job_kinds(), "the plane jobs are known job kinds")

	// A helicopter's rotor.
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/H = build_huey(locate(15, 15, 1))
	var/list/rotors = H ? H.blade_frames() : list()
	plane_check(rotors.len == 1, "the Huey has one rotor")
	if (rotors.len)
		var/obj/structure/vehicleparts/frame/car/aircraft/mast = rotors[1]
		plane_check(mast.blade_kind() == "rotor" && !("wings" in H.airframe_groups()), "on its mast, and it has no wings")
		plane_check(H.wing_condition() == 100, "wingless, nothing counts as worn wings")
		H.wear_blades(mast, 100)
		mast.update_icon()
		plane_check("rotor_broken" in plane_overlay_states(mast), "a broken rotor is drawn broken")
		plane_check(findtext(H.flight_part_refusal(), "rotor"), "a broken rotor refuses a takeoff")

/proc/plane_run()
	try
		plane_checks()
	catch(var/exception/e)
		plane_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = plane_failures, "runtime_error" = plane_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/aircraft_maintenance_probe
	catch(var/exception/e)
		plane_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		plane_run()
