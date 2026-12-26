// Huey cases, run by probe.dm before the plane cases. They use the
// fixture's east strip (x 11-20), give it open air for the flight and put the
// plain turfs back afterwards, so the plane cases find the fixture as before.

/proc/huey_frames_z(obj/structure/vehicleparts/axis/aircraft/A, z)
	return aircraft_frames_z(A, z)

/proc/huey_rotor_state(obj/structure/vehicleparts/frame/car/aircraft/F)
	. = ""
	for (var/O in F.overlays)
		var/image/I = O
		if (I.icon == 'icons/obj/vehicles/huey_rotor.dmi')
			return I.icon_state

// The rotor disc spans the cabin: TRUE when it would catch clicks meant for what is under it.
/proc/huey_rotor_catches_clicks(obj/structure/vehicleparts/frame/car/aircraft/F)
	for (var/O in F.overlays)
		var/image/I = O
		if (I.icon == 'icons/obj/vehicles/huey_rotor.dmi' && I.mouse_opacity)
			return TRUE
	return FALSE

/proc/huey_lift(obj/structure/vehicleparts/axis/aircraft/helicopter/A, mob/M)
	A.engine.on = TRUE
	A.moving = FALSE
	A.currentspeed = 0
	if (!A.climb(M))
		return FALSE
	return A.finish_spool()

// Collective a notch down until the helicopter is within landing clearance
// of the ground, then back to a hover.
/proc/huey_sink(obj/structure/vehicleparts/axis/aircraft/helicopter/A, mob/M)
	A.set_collective(-1)
	for (var/i = 1, i <= 6 && A.clearance() > AIRCRAFT_LANDING_CLEARANCE, i++)
		A.flight_watch_tick()
	A.set_collective(0)
	return A.airborne() && A.clearance() <= AIRCRAFT_LANDING_CLEARANCE

// Climbs at full collective for a few seconds, then holds a hover.
/proc/huey_climb_to(obj/structure/vehicleparts/axis/aircraft/helicopter/A, height)
	A.set_collective(HELICOPTER_COLLECTIVE_MAX)
	for (var/i = 1, i <= 10 && A.altitude < height, i++)
		A.flight_watch_tick()
	A.set_collective(0)
	return A.altitude >= height

/proc/huey_mend(obj/structure/vehicleparts/axis/aircraft/helicopter/A)
	A.airframe_damage = 0
	for (var/obj/structure/vehicleparts/movement/W in A.wheels)
		W.broken = FALSE

/proc/huey_checks()
	for (var/x = 11, x <= 20, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf/sky/building(locate(x, y, 2))

	// Build: 21 sections in a 7x7 turning square.
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/A = build_huey(locate(12, 40, 1))
	aircraft_check(istype(A) && A.frames().len == 21 && A.components.len == 49, "the Huey builds twenty-one frames in a 7x7 turning square")
	if (!istype(A))
		return
	aircraft_check(A.wheels.len == 4 && A.engine && A.engine.fueltank && istype(A.engine, /obj/structure/engine/internal/diesel/premade/v6/turboshaft), "four skids, a turboshaft engine and a tank are connected")
	aircraft_check(istype(A.wheel, /obj/item/vehicleparts/wheel/modular/aircraft/helicopter) && A.wheel.control && A.wheel.control.axis == A, "the pilot holds a cyclic that flies this helicopter")
	var/seats = 0
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/structure/bed/chair/seat in F.loc)
			seats++
	aircraft_check(seats == 7, "a pilot's seat, a co-pilot's seat and five cabin seats ([seats] seats)")

	// Art: every section draws its piece of the Huey; the tail is roofless.
	var/art_ok = TRUE
	var/open_sections = 0
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.components)
		if (F.icon != 'icons/obj/vehicles/huey_airframe.dmi' || !findtext(F.hull_state, "huey_"))
			art_ok = FALSE
		if (F.noroof)
			open_sections++
			if (F.icon_state != F.hull_state)
				art_ok = FALSE
		else if (F.icon_state != "[F.hull_state]_floor" || F.roof.icon_state != F.hull_state)
			art_ok = FALSE
	aircraft_check(art_ok && open_sections == 9, "every section draws its own piece of the Huey and the tail rows are roofless")
	var/obj/structure/vehicleparts/frame/car/aircraft/huey/aft/mast/mast = locate() in A.components
	aircraft_check(mast && mast.engine_section && (A.engine in mast.loc), "the engine sits under the rotor mast, an engine section")
	var/obj/structure/vehicleparts/frame/car/aircraft/huey/nose/center/nose = locate() in A.components
	aircraft_check(nose && !nose.engine_section, "a hit on the Huey's nose does not reach the engine")
	aircraft_check(huey_rotor_state(mast) == "rotor", "the rotor stands still while the engine is off")

	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	var/mob/living/aircraft_probe/M = new(locate(17, 42, 1))

	// Climb with the engine off says what is missing.
	aircraft_check(!A.climb(M) && !A.spooling && !A.airborne(), "Climb with the engine off is refused")

	// Skids: the throttle does not taxi it.
	E.on = TRUE
	E.update_icon()
	aircraft_check(huey_rotor_state(mast) == "rotor_spin", "the rotor turns while the engine runs")
	aircraft_check(!huey_rotor_catches_clicks(mast), "the rotor disc lets clicks through to the cabin under it")
	var/y_before = aircraft_front_y(A)
	A.moving = TRUE
	A.currentspeed = 2
	aircraft_check(!A.do_vehicle_check() && !A.moving && A.currentspeed == 0 && aircraft_front_y(A) == y_before, "on its skids the helicopter can't taxi")

	// Vertical takeoff: Climb spools up, then the whole airframe lifts straight up.
	aircraft_check(A.climb(M) && A.spooling && !A.airborne(), "Climb with the engine running spools the rotor up first")
	aircraft_check(!A.climb(M), "a second Climb while spooling is refused")
	aircraft_check(A.finish_spool() && A.airborne() && A.flight_state == AIRCRAFT_LOW && !A.spooling, "once spooled up it lifts off without a takeoff roll")
	aircraft_check(aircraft_aloft(A) && E.aloft_in == A && M.aloft_in == A && aircraft_front_y(A) == y_before, "the airframe, its engine and the passenger lift straight up into the sky storey")
	aircraft_check(A.altitude == 2 && A.collective == 1 && A.rotor_reading() == HELICOPTER_ROTOR_FLIGHT, "the skids leave the ground two levels up with the collective raised a notch and the rotor at flying speed")

	// The collective: a notch up climbs a level a second, full up the load's rate, the middle holds a hover.
	A.moving = FALSE
	A.currentspeed = 0
	A.flight_watch_tick()
	aircraft_check(A.airborne() && A.stall_seconds == 0 && A.altitude == 3 && A.vertical_speed == 1, "a notch of collective climbs a level a second, even stopped")
	aircraft_check(A.climb(M) && A.collective == 2 && !A.climb(M), "Climb in the air raises the collective, up to full")
	A.flight_watch_tick()
	aircraft_check(A.altitude == 5, "full collective climbs at the load's rate")
	aircraft_check(A.descend(M) && A.descend(M) && A.collective == 0, "Descend in the air lowers the collective a notch at a time")
	A.edge_blocked = TRUE
	for (var/i = 1, i <= 4, i++)
		A.flight_watch_tick()
	aircraft_check(A.airborne() && A.stall_seconds == 0 && A.altitude == 5 && A.vertical_speed == 0, "at the middle notch she holds her height, at the edge of the world too, and never stalls")
	A.edge_blocked = FALSE

	// The panel's reading in a steady hover.
	var/list/R = A.helicopter_panel_reading()
	aircraft_check(R["airborne"] && R["rpm"] == HELICOPTER_ROTOR_FLIGHT && R["collective"] == 0 && R["altitude"] == 5 && R["vs"] == 0 && R["fuel"] > 0 && !R["lamp_eng"] && !R["lamp_rpm"] && !R["lamp_fuel"] && !R["lamp_terr"], "the panel reads a steady hover: rotor at speed, level, fuel aboard, no lamps")
	var/obj/screen/vehicle/flight/ils/ils_tile = new
	var/obj/screen/vehicle/flight/helo/tach/tach_tile = new
	aircraft_check(!ils_tile.shows_for(A) && tach_tile.shows_for(A), "a helicopter's pilot gets the helicopter panel in place of the ILS dial")
	qdel(ils_tile)
	qdel(tach_tile)

	// The cyclic's side-slip: a tile to her right, not again within a second, then back left.
	var/sx = mast.x
	var/sy = mast.y
	var/right = TURN_RIGHT(A.dir)
	aircraft_check(A.cyclic_slide(1, M) && mast.x == sx + ((right & EAST) ? 1 : ((right & WEST) ? -1 : 0)) && mast.y == sy + ((right & NORTH) ? 1 : ((right & SOUTH) ? -1 : 0)) && aircraft_aloft(A), "the cyclic slips her a tile to her right without turning")
	aircraft_check(!A.cyclic_slide(-1, M), "one side-slip a second")
	A.slide_ready_at = 0
	aircraft_check(A.cyclic_slide(-1, M) && mast.x == sx && mast.y == sy, "and back a tile to her left")
	A.slide_ready_at = 0
	A.moving = TRUE
	A.currentspeed = 3
	aircraft_check(!A.cyclic_slide(1, M) && mast.x == sx, "too fast to slip sideways")
	// The cyclic back: she reverses, but slowly.
	A.reverse = TRUE
	A.cap_reverse_speed()
	aircraft_check(A.currentspeed == 2, "she backs up no faster than gear 2")
	A.reverse = FALSE
	A.moving = FALSE
	A.currentspeed = 0

	// It pivots on the spot while hovering.
	var/obj/item/vehicleparts/wheel/modular/aircraft/helicopter/cyclic = A.wheel
	cyclic.lastdirchange = -1
	var/old_dir = A.dir
	aircraft_check(cyclic.turndir(null, "left") && A.dir != old_dir && !A.moving && A.currentspeed == 0 && aircraft_aloft(A), "a hovering helicopter turns on the spot and keeps hovering")

	// The secondary action at a standstill does not cut the engine in the air.
	cyclic.secondary_attack_self(M)
	aircraft_check(E.on && A.airborne(), "a hovering pilot can't switch the engine off")

	// Landing: too fast is refused, then it settles on plain ground, no runway.
	aircraft_check(huey_sink(A, M), "Descend brings the hovering helicopter down near the ground")
	A.moving = TRUE
	A.currentspeed = 4
	aircraft_check(!A.descend(M) && A.airborne(), "setting down too fast is refused")
	A.moving = FALSE
	A.currentspeed = 0
	aircraft_check(A.descend(M) && !A.airborne() && huey_frames_z(A, 1) && !M.aloft_in && A.airframe_damage == 0 && !A.landing_gear_broken(), "at a hover it sets down gently on plain ground with the passenger")
	aircraft_check(!(A in airborne_aircraft), "it leaves the airborne list on landing")

	// The panel on the ground: the rotor idles, then spools up.
	R = A.helicopter_panel_reading()
	aircraft_check(!R["airborne"] && R["rpm"] == HELICOPTER_ROTOR_IDLE && !R["lamp_eng"] && !R["lamp_rpm"], "on the ground with the engine running the rotor idles and no lamp is lit")

	// Water under the skids: no landing there. (Just off the ground, Descend lands at once.)
	var/turf/ground = locate(mast.x, mast.y, 1)
	var/obj/item/weapon/wrench/lashed = new /obj/item/weapon/wrench(ground)
	var/obj/structure/cargo_hold/hold = new /obj/structure/cargo_hold(ground)
	var/obj/item/weapon/wrench/kit = new /obj/item/weapon/wrench(hold.storage)
	var/mob/living/aircraft_probe/casualty = new(ground)
	casualty.stat = DEAD
	aircraft_check(huey_lift(A, M) && A.airborne() && A.clearance() <= AIRCRAFT_LANDING_CLEARANCE, "it lifts off again from where it landed")
	aircraft_check(lashed.aloft_in == A && hold.aloft_in == A && casualty.aloft_in == A, "her loose cargo, cargo hold and dead passenger lift off aboard her")
	var/list/wet_turfs = list()
	var/turf/floor/beach/water/deep/wet = new /turf/floor/beach/water/deep(locate(mast.x, mast.y, 1))
	wet_turfs |= wet
	aircraft_check(!A.descend(M) && A.airborne(), "over water it won't set down")
	A.set_collective(-1)
	A.flight_watch_tick()
	A.flight_watch_tick()
	aircraft_check(A.airborne() && A.clearance() == 1 && A.settle_warned, "with the collective down over water she hangs just off it and the pilot is told why")
	var/turf/floor/beach/water/deep/lone = new /turf/floor/beach/water/deep(locate(19, 55, 1))
	wet_turfs |= lone
	var/obj/effect/pseudovehicle/pv = locate() in A.components
	var/turf/pv_dest = pv ? get_step(pv.loc, A.dir) : null
	var/turf/floor/beach/water/deep/pv_wet = pv_dest ? new /turf/floor/beach/water/deep(pv_dest) : null
	if (pv_wet)
		wet_turfs |= pv_wet
	var/turf/floor/beach/water/deep/step_wet = new /turf/floor/beach/water/deep(get_step(mast.loc, A.dir))
	wet_turfs |= step_wet
	var/stepped_wet = A.do_move()
	if (stepped_wet)
		A.after_aircraft_move()
	aircraft_check(stepped_wet && mast.loc == step_wet && E.loc == step_wet && lashed.loc == step_wet && hold.loc == step_wet && casualty.loc == step_wet && (!pv_wet || pv.loc == pv_wet), "stepping onto deep water moves her frames, placeholders, engine, cargo and dead passenger across")
	var/obj/item/weapon/wrench/sinker = new /obj/item/weapon/wrench(lone)
	var/obj/structure/vehicleparts/frame/loose_frame = new /obj/structure/vehicleparts/frame(lone)
	var/obj/item/weapon/wrench/under_sinker = new /obj/item/weapon/wrench(step_wet)
	var/mob/living/aircraft_probe/drowned = new(step_wet)
	drowned.stat = DEAD
	// Mid-step vehicle_transforming skips sinking for transforming cargo while still sinking unrelated loose objects on the tile.
	var/obj/item/weapon/wrench/midstep_cargo = new /obj/item/weapon/wrench(lone)
	A.transporting |= midstep_cargo
	lone.vehicle_transforming = A
	var/midstep_guard_ok = !obj_sinks_in_deep_water(midstep_cargo) && obj_sinks_in_deep_water(sinker)
	lone.vehicle_transforming = null
	A.transporting -= midstep_cargo
	qdel(midstep_cargo)
	aircraft_check(midstep_guard_ok, "a deep-water tile's vehicle_transforming guard protects moving cargo without exempting loose objects")
	lone.check_sinking(sinker)
	lone.check_sinking(loose_frame)
	step_wet.check_sinking(under_sinker)
	step_wet.check_sinking(drowned)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		step_wet.check_sinking(F)
	step_wet.check_sinking(E)
	step_wet.check_sinking(lashed)
	step_wet.check_sinking(hold)
	step_wet.check_sinking(casualty)
	if (pv_wet)
		pv_wet.check_sinking(pv)
	for (var/i = 1, i <= 70 && (!(QDELETED(sinker) || sinker.loft_item) || !(QDELETED(loose_frame) || loose_frame.storey_fitting < 0) || !(QDELETED(under_sinker) || under_sinker.loft_item) || !QDELETED(drowned)), i++)
		sleep(1)
	sleep(2)
	var/loose_sank = (QDELETED(sinker) || sinker.loft_item) && (QDELETED(loose_frame) || loose_frame.storey_fitting < 0) && (QDELETED(under_sinker) || under_sinker.loft_item) && QDELETED(drowned)
	aircraft_check(loose_sank, "loose objects, a loose frame and a corpse under or away from a hovering Huey sink in deep water")
	var/aloft_dry = A.airborne() && !QDELETED(E) && E.storey_fitting == 0 && !QDELETED(lashed) && lashed.aloft_in == A && lashed.loc == step_wet && !lashed.loft_item && !QDELETED(hold) && hold.aloft_in == A && hold.storey_fitting == 0 && !QDELETED(kit) && kit.loc == hold.storage && !QDELETED(casualty) && casualty.aloft_in == A && casualty.loc == step_wet && pv && !QDELETED(pv)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		if (QDELETED(F) || F.storey_fitting != 0)
			aloft_dry = FALSE
	aircraft_check(aloft_dry, "a Huey hovering and stepping over deep water keeps her frames, placeholders, engine, cargo, hold kit and dead passenger aloft")
	qdel(hold)
	qdel(lashed)
	qdel(casualty)
	if (!QDELETED(sinker))
		qdel(sinker)
	if (!QDELETED(loose_frame))
		qdel(loose_frame)
	if (!QDELETED(under_sinker))
		qdel(under_sinker)
	if (!QDELETED(drowned))
		qdel(drowned)
	for (var/turf/T in wet_turfs)
		new /turf(T)
	A.reverse = TRUE
	if (A.do_move())
		A.after_aircraft_move()
	A.reverse = FALSE
	A.flight_watch_tick()
	aircraft_check(!A.airborne() && huey_frames_z(A, 1) && A.airframe_damage == 0 && A.collective == 0, "over dry ground the lowered collective settles her gently onto her skids")
	var/obj/structure/vehicleparts/frame/edge_frame = null
	var/turf/adj_tile = null
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		var/turf/east_t = locate(F.x + 1, F.y, 1)
		if (east_t && !(locate(/obj/structure/vehicleparts/frame) in east_t))
			edge_frame = F
			adj_tile = east_t
			break
	if (edge_frame && adj_tile)
		var/turf/floor/beach/water/deep/adj_wet = new /turf/floor/beach/water/deep(adj_tile)
		var/obj/item/weapon/wrench/adj_wrench = new /obj/item/weapon/wrench(adj_wet)
		edge_frame.step_x = 16
		var/overlaps = FALSE
		for (var/obj/structure/vehicleparts/frame/F in adj_wet)
			if (F == edge_frame)
				overlaps = TRUE
				break
		var/adj_sinks = overlaps && obj_sinks_in_deep_water(adj_wrench)
		edge_frame.step_x = 0
		qdel(adj_wrench)
		new /turf(adj_wet)
		aircraft_check(adj_sinks, "a pixel-offset frame overlapping adjacent deep water does not exempt a loose wrench there")
	else
		aircraft_check(FALSE, "a pixel-offset frame overlapping adjacent deep water does not exempt a loose wrench there")

	// Packed for a crossing or waiting for her pilot after one, she holds steady with the engine off.
	aircraft_check(huey_lift(A, M) && huey_climb_to(A, 6), "she lifts off and climbs to six")
	E.on = FALSE
	A.air_crossing_hold = world.time + 100
	var/held_at = A.altitude
	for (var/i = 1, i <= 3, i++)
		A.flight_watch_tick()
	aircraft_check(A.airborne() && A.altitude == held_at && A.stall_seconds == 0, "held for a crossing she neither autorotates nor sinks")
	A.air_crossing_hold = 0
	E.on = TRUE

	// Engine out up high with the collective left up: the rotor slows, she drops and crashes.
	A.moving = TRUE
	A.currentspeed = 2
	E.on = FALSE
	A.flight_watch_tick()
	R = A.helicopter_panel_reading()
	aircraft_check(R["lamp_eng"] && R["lamp_rpm"] && R["rpm"] < HELICOPTER_ROTOR_FLIGHT, "an engine failure lights the engine and rotor lamps")
	for (var/i = 1, i <= 8 && A.airborne(), i++)
		A.flight_watch_tick()
	aircraft_check(!A.airborne() && A.landing_gear_broken() && A.rotor_rpm < HELICOPTER_ROTOR_MIN_LAND, "with the collective up the rotor runs down and she crashes even with forward speed")
	huey_mend(A)
	E.on = TRUE

	// The same with the collective lowered: the rotor keeps its speed and she lands hard.
	aircraft_check(huey_lift(A, M) && huey_climb_to(A, 6), "she lifts off and climbs to six again")
	A.moving = TRUE
	A.currentspeed = 2
	E.on = FALSE
	A.set_collective(-1)
	for (var/i = 1, i <= 8 && A.airborne(), i++)
		A.flight_watch_tick()
	aircraft_check(!A.airborne() && !A.landing_gear_broken() && A.airframe_damage == 25, "with the collective down she autorotates from height to a hard landing")
	huey_mend(A)
	E.on = TRUE

	// Engine out low with forward speed: an autorotation and a hard landing.
	aircraft_check(huey_lift(A, M) && A.airborne(), "it lifts off for the engine failure")
	A.set_collective(0)
	E.on = FALSE
	A.moving = TRUE
	A.currentspeed = 2
	for (var/i = 1, i <= 8 && A.airborne(), i++)
		A.flight_watch_tick()
	aircraft_check(!A.airborne() && huey_frames_z(A, 1) && !QDELETED(A) && A.airframe_damage == 25 && !A.landing_gear_broken(), "an engine failure with forward speed autorotates down to a hard landing")

	// Engine out at a hover: a crash that breaks the skids.
	A.airframe_damage = 0
	aircraft_check(huey_lift(A, M) && A.airborne(), "it lifts off once more")
	for (var/i = 1, i <= 4 && A.airborne(), i++)
		A.flight_watch_tick()
	E.on = FALSE
	A.moving = FALSE
	A.currentspeed = 0
	var/ticks = 0
	for (var/i = 1, i <= 8 && A.airborne(), i++)
		A.flight_watch_tick()
		ticks++
	aircraft_check(!A.airborne() && huey_frames_z(A, 1) && A.landing_gear_broken() && !E.on && ticks > 1, "an engine failure at a hover sinks for [ticks] seconds and crashes, breaking the skids")
	E.on = TRUE
	aircraft_check(!A.climb(M) && !A.spooling, "bent skids keep it on the ground until they are welded")

	// Leave the fixture as the plane cases expect it: the airframe, its seats,
	// skids, engine, tank and the passenger gone, and plain turfs again.
	var/list/leftovers = list(A) | A.components | A.wheels
	for (var/z = 1, z <= 2, z++)
		for (var/turf/T in block(locate(11, 30, z), locate(20, 56, z)))
			for (var/atom/movable/AM in T)
				leftovers |= AM
	for (var/atom/movable/AM in leftovers)
		AM.loc = null
		qdel(AM)
	for (var/x = 11, x <= 20, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf(locate(x, y, 2))
	aircraft_check(!airborne_aircraft.len, "no helicopter is left airborne for the plane cases")
