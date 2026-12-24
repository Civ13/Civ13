// Modular aircraft phase 1: runway takeoff, flight on the surface level as a
// storey of the sky (aircraft_surface_flight.dm), cruise, landing, crashes,
// stalls and what rides aboard.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 60
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/aircraft_probe/New()
	return
/mob/living/aircraft_probe/New()
	return
/obj/structure/aircraft_probe_wall
	name = "probe wall"
	density = TRUE
	anchored = TRUE
// A roof without its area and climate work: the fixture has plain /area.
/obj/roof/aircraft_probe_roof/New()
	return
var/aircraft_failures = 0
var/aircraft_runtime_error = FALSE
/proc/aircraft_check(condition, label)
	if (!condition)
		aircraft_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	aircraft_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/aircraft_frames_z(obj/structure/vehicleparts/axis/aircraft/A, z)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		if (F.z != z)
			return FALSE
	return TRUE

// Airborne on the surface level: every frame stays on z1, marked aboard in the sky storey.
/proc/aircraft_aloft(obj/structure/vehicleparts/axis/aircraft/A)
	if (!A.aloft_on_surface() || !aircraft_frames_z(A, 1))
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		if (F.aloft_in != A || storey_of(F) != AIRCRAFT_SKY_STOREY)
			return FALSE
	return TRUE

// Every frame of A draws on the roof plane, over house roofs.
/proc/nose_plane_ok(obj/structure/vehicleparts/axis/aircraft/A)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		if (F.plane != ROOF_PLANE)
			return FALSE
	return TRUE

// A loft piece standing storey storeys up on T, a wall up there when blocks.
/proc/aircraft_probe_storey(turf/T, storey, blocks = FALSE)
	var/obj/structure/loft/L = new(T)
	L.storey = storey
	L.blocks = blocks
	return L

/proc/aircraft_front_y(obj/structure/vehicleparts/axis/aircraft/A)
	. = 1000
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		. = min(., F.y)

// One movement step the way movementloop() takes it.
/proc/aircraft_step(obj/structure/vehicleparts/axis/aircraft/A)
	if (!A.do_vehicle_check())
		return FALSE
	if (!A.do_move())
		return FALSE
	A.after_aircraft_move()
	return TRUE

/proc/aircraft_roll(obj/structure/vehicleparts/axis/aircraft/A, steps)
	A.moving = TRUE
	A.currentspeed = A.speeds
	for (var/i = 1, i <= steps, i++)
		if (A.airborne() || !aircraft_step(A))
			return i - 1
	return steps

/proc/aircraft_repair(obj/structure/vehicleparts/axis/aircraft/A)
	for (var/obj/structure/vehicleparts/movement/W in A.wheels)
		W.broken = FALSE
	A.engine.on = TRUE

// The fixture is 60 tiles tall and every test rolls south: move a grounded
// aircraft back up the map (same level) before another takeoff run.
/proc/aircraft_reset_north(obj/structure/vehicleparts/axis/aircraft/A, front_y = 45)
	var/dy = front_y - aircraft_front_y(A)
	if (dy)
		A.aircraft_shift(A.flight_z(), 0, dy)
	aircraft_lay_runway(A)

// Runway under the aircraft and far enough ahead (south) for a takeoff roll.
/proc/aircraft_lay_runway(obj/structure/vehicleparts/axis/aircraft/A)
	var/min_x = 1000
	var/max_x = 0
	var/min_y = 1000
	var/max_y = 0
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		min_x = min(min_x, F.x)
		max_x = max(max_x, F.x)
		min_y = min(min_y, F.y)
		max_y = max(max_y, F.y)
	for (var/x = min_x, x <= max_x, x++)
		for (var/y = max(1, min_y - A.takeoff_roll - 4), y <= max_y, y++)
			var/turf/T = locate(x, y, 1)
			if (T && !(locate(/obj/covers/roads/modern/runway) in T))
				new /obj/covers/roads/modern/runway(T)

// Every frame casts a shadow on the ground turf straight below it.
/proc/aircraft_shadows_below(obj/structure/vehicleparts/axis/aircraft/A, ground)
	var/list/F = A.frames()
	if (!A.shadows || A.shadows.len != F.len)
		return FALSE
	for (var/obj/structure/vehicleparts/frame/FR in F)
		var/obj/effect/aircraft_shadow/S = A.shadows[FR]
		var/turf/below = locate(FR.x, FR.y, ground)
		if (!S || !(S in below.vis_contents) || S.icon != FR.icon || S.color != "#000000" || S.loc || FR.vis_locs.len)
			return FALSE
	return TRUE

// TRUE when no tile within r of centre draws a turf through vis_contents, even
// one holder deep: the crew see the ground through the open-air view instead,
// and a turf in vis_contents is resent to every client in sight.
/proc/aircraft_no_turf_views(turf/centre, r)
	for (var/turf/T in range(r, centre))
		for (var/atom/V in T.vis_contents)
			if (isturf(V))
				return FALSE
			var/atom/movable/M = V
			for (var/atom/W in M.vis_contents)
				if (isturf(W))
					return FALSE
	return TRUE

// A height grid for the fixture's ground (z1): every row is fill, except the
// rows given as "y" = level character.
/proc/aircraft_probe_heights(list/rows, fill = "0")
	var/list/lines = list("civ13-terrain-heights 1", "size [world.maxx] [world.maxy]", "z 1")
	for (var/y = world.maxy, y >= 1, y--)
		var/c = rows["[y]"] || fill
		var/row = ""
		for (var/x = 1, x <= world.maxx, x++)
			row += c
		lines += row
	var/datum/terrain_heights/H = terrain_heights_parse(jointext(lines, "\n"), world.maxx, world.maxy, world.maxz)
	return H.error ? null : H

/proc/aircraft_tank_fuel(obj/structure/vehicleparts/axis/aircraft/A)
	var/obj/structure/engine/internal/E = A.engine
	return E.fueltank.reagents.get_reagent_amount(E.fuels[1])

/proc/aircraft_visuals_gone(obj/structure/vehicleparts/axis/aircraft/A, list/old_turfs)
	if (A.shadows)
		return FALSE
	for (var/turf/T in old_turfs)
		for (var/atom/V in T.vis_contents)
			if (istype(V, /obj/effect/aircraft_shadow))
				return FALSE
	return TRUE

/proc/aircraft_checks()
	// Ground: dirt-less plain turf on z1, open air over x 1-10 on z2.
	for (var/x = 1, x <= 10, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf/sky/building(locate(x, y, 2))
	for (var/y = 1, y <= 55, y++)
		for (var/x = 3, x <= 5, x++)
			new /obj/covers/roads/modern/runway(locate(x, y, 1))

	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(2, 50, 1))
	var/list/original_frames = A?.frames()
	aircraft_check(istype(A) && length(original_frames) == 12 && A.components.len == 16, "the light plane builds twelve frames in a 4x4 turning square")
	aircraft_check(A.wheels.len == 4 && A.engine && A.engine.fueltank, "four wheels, an engine and a tank are connected")
	aircraft_check(istype(A.wheel, /obj/item/vehicleparts/wheel/modular/aircraft) && A.wheel.control && A.wheel.control.axis == A, "the pilot holds a control column that steers this aircraft")
	aircraft_check(A.on_runway(), "the plane starts on the runway")
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.on = TRUE
	aircraft_check(A.check_engine(), "the fuelled engine runs")
	aircraft_check(A.engine.fueltank in A.transporting, "the fuel tank is known to be aboard from the start")
	A.moving = TRUE
	A.currentspeed = 2
	A.do_vehicle_check()
	aircraft_check(!QDELETED(A.engine.fueltank), "the vehicle check does not crush the tank on its own nose")

	var/mob/living/aircraft_probe/M = new(locate(4, 51, 1))
	var/obj/item/cargo = new /obj/item(locate(3, 52, 1))
	var/mob/living/aircraft_probe/walker = new(locate(5, 52, 1))

	// A slow roll never takes off.
	A.moving = TRUE
	A.currentspeed = 2
	for (var/i = 1, i <= 3, i++)
		aircraft_step(A)
	aircraft_check(!A.airborne() && A.runway_roll == 0 && A.flight_z() == 1, "rolling below full throttle stays on the ground")

	// Full throttle along the runway lifts it to the level above.
	var/rolled = aircraft_roll(A, A.takeoff_roll + 2)
	aircraft_check(A.airborne() && A.flight_state == AIRCRAFT_LOW && rolled == A.takeoff_roll, "a full-throttle roll of [A.takeoff_roll] runway tiles takes off")
	aircraft_check(aircraft_aloft(A) && A.flight_z() == 1 && E.aloft_in == A, "the whole airframe stays on the surface level, up in the sky storey")
	aircraft_check(M.aloft_in == A && cargo.aloft_in == A && storey_of(M) == AIRCRAFT_SKY_STOREY && M.plane == ROOF_PLANE && nose_plane_ok(A), "the passenger and the cargo ride along up in the sky, drawn over the roofs")
	aircraft_check(A in airborne_aircraft, "the aircraft is listed as airborne")
	aircraft_check(aircraft_shadows_below(A, 1), "each frame casts a shadow on the ground below it")
	var/obj/structure/vehicleparts/frame/nose = A.corners[2]
	var/turf/centre = A.footprint_centre()
	aircraft_check(centre && centre.x == nose.x - 1 && (centre.y == nose.y + 1 || centre.y == nose.y + 2), "the footprint centre is the middle of the airframe, not its corner")
	aircraft_check(aircraft_no_turf_views(centre, 11), "no ground turf is drawn through vis_contents around the aircraft")
	aircraft_check(A.altitude == 2 && A.target_altitude == 6 && A.clearance() == 2, "the wheels leave the ground two levels up, climbing on toward six")
	aircraft_check(A.shadows[nose]:pixel_x == 6, "low flight close to the ground casts a close shadow")

	// In the sky: aboard is held, the ground passes under.
	var/obj/structure/vehicleparts/frame/side = locate(/obj/structure/vehicleparts/frame) in locate(3, aircraft_front_y(A), 1)
	var/obj/item/dropped = new /obj/item(locate(8, 30, 1))
	dropped.forceMove(locate(8, 30, 2))
	aircraft_check(dropped.z == 1, "an item dropped onto open air away from the aircraft falls")
	var/obj/item/held = new /obj/item(locate(8, 31, 1))
	if (side)
		held.forceMove(side.loc)
		held.aloft_item_settle(M)
	aircraft_check(side && held.aloft_in == A, "an item put down on an airborne frame stays aboard")
	aircraft_check(walker.aloft_in == A, "a second passenger rides along")
	var/mob/living/aircraft_probe/bystander = new(side ? side.loc : locate(3, 40, 1))
	aircraft_check(!bystander.aloft_in && storey_out_of_reach(bystander, M) && storey_apart(side, bystander), "someone on the ground under the plane is apart from it and out of reach of the crew")
	var/turf/walker_off = locate(1, aircraft_front_y(A), 1)
	walker.forceMove(walker_off)
	aircraft_check(!aloft_aboard(walker), "a passenger put off the airframe in the air is no longer aboard")

	var/turf/overflow_tile = get_turf(M)
	var/obj/item/stack/material/steel/overflow_source = new(overflow_tile, 10, FALSE)
	overflow_source.aloft_item_settle(M)
	var/mob/previous_user = usr
	usr = M
	overflow_source.change_stack(M, 3)
	usr = previous_user
	var/obj/item/stack/material/steel/overflow_piece
	for (var/obj/item/stack/material/steel/piece in overflow_tile)
		if (piece != overflow_source && piece.amount == 3)
			overflow_piece = piece
			break
	aircraft_check(overflow_source.amount == 7 && aloft_aboard(overflow_piece) && overflow_piece.plane == ROOF_PLANE, "a split placed on the deck when the player's hands cannot take it stays aboard")
	qdel(overflow_source)
	qdel(overflow_piece)

	var/obj/item/stack/material/wood/cargo_stack = new(side.loc, 10, FALSE)
	cargo_stack.aloft_item_settle(M)
	var/obj/item/stack/split_cargo = cargo_stack.split(3)
	var/turf/split_start = get_turf(split_cargo)
	var/split_aboard = cargo_stack.amount == 7 && split_cargo.amount == 3 && aloft_aboard(split_cargo)

	var/turf/below_step = get_step(side.loc, SOUTH)
	var/obj/item/stack/material/steel/deck_steel = new(side.loc, 2, FALSE)
	deck_steel.aloft_item_settle(M)
	var/obj/item/stack/material/steel/ground_steel = new(below_step, 4, FALSE)
	aircraft_check(aloft_aboard(deck_steel) && !aloft_aboard(ground_steel), "the two stacks start in different storeys")

	// Low flight moves with everything aboard.
	var/y_before = aircraft_front_y(A)
	A.currentspeed = A.speeds
	var/turf/bystander_at = get_turf(bystander)
	aircraft_check(aircraft_step(A) && aircraft_front_y(A) == y_before - 1 && M.aloft_in == A && aircraft_aloft(A), "low flight moves the aircraft one tile and keeps the passenger aboard")
	aircraft_check(get_turf(bystander) == bystander_at && get_turf(walker) == walker_off && !walker.aloft_in, "the ground passes under: nobody left below is carried along")
	// The two pieces can stack together again when they reach the next tile.
	var/carried_wood = 0
	for (var/obj/item/stack/piece in list(cargo_stack, split_cargo))
		if (QDELETED(piece))
			continue
		if (piece.loc == side.loc && piece.aloft_in == A)
			carried_wood += piece.amount
		qdel(piece)
	aircraft_check(split_aboard && side.loc != split_start && carried_wood == 10, "split cargo stays aboard the moving aircraft")
	aircraft_check(deck_steel.loc == below_step && aloft_aboard(deck_steel) && deck_steel.amount == 2 && !QDELETED(ground_steel) && ground_steel.loc == below_step && !aloft_aboard(ground_steel) && ground_steel.amount == 4, "aircraft cargo does not merge with a ground stack below it")
	qdel(deck_steel)
	qdel(ground_steel)
	qdel(bystander)
	aircraft_check(A.altitude == 4, "each tile flown climbs two levels toward the target")
	aircraft_check(aircraft_shadows_below(A, 1) && !(locate(/obj/effect/aircraft_shadow) in locate(nose.x, nose.y + 4, 1).vis_contents), "the shadows follow the aircraft and leave the tiles behind it")

	// The airframe draws the plane, not a box truck: every section shows its
	// deck from inside, its hull from outside, and the nose its propeller.
	var/art_ok = TRUE
	var/wings = 0
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.components)
		if (F.icon != 'icons/obj/vehicles/lightplane.dmi' || !F.hull_state)
			art_ok = FALSE
		if (F.noroof)
			wings++
			if (F.icon_state != F.hull_state || F.roof.icon_state != "")
				art_ok = FALSE
		else if (F.icon_state != "[F.hull_state]_floor" || F.roof.icon_state != F.hull_state || F.roof.icon != F.icon || F.roof.dir != F.dir)
			art_ok = FALSE
	aircraft_check(art_ok && wings == 2, "every airframe section draws its own piece of the plane")
	var/obj/structure/vehicleparts/frame/car/aircraft/nose_center = locate(/obj/structure/vehicleparts/frame/car/aircraft/nose/center) in A.components
	var/prop_state = ""
	for (var/O in nose_center.overlays)
		var/image/I = O
		if (I.icon_state == "prop" || I.icon_state == "prop_spin")
			prop_state = I.icon_state
	aircraft_check(prop_state == "prop_spin", "the propeller turns while the engine runs")
	A.engine.on = FALSE
	A.engine.update_icon()
	prop_state = ""
	for (var/O in nose_center.overlays)
		var/image/I = O
		if (I.icon_state == "prop" || I.icon_state == "prop_spin")
			prop_state = I.icon_state
	aircraft_check(prop_state == "prop", "the propeller stops with the engine")
	A.engine.on = TRUE
	A.engine.update_icon()
	var/obj/effect/aircraft_shadow/nose_shadow = A.shadows[nose_center]
	aircraft_check(nose_shadow && nose_shadow.icon == 'icons/obj/vehicles/lightplane.dmi' && nose_shadow.icon_state == "nose_center_floor", "the shadow takes the plane's silhouette")

	// Fire from the ground: a shot crossing the turf under a frame's shadow
	// can hit that frame; in low flight any weapon reaches, at cruise only
	// heavy weapons do.
	var/obj/item/projectile/bullet/rifle/round = new(null)
	var/obj/item/projectile/shell/shell = new(null)
	var/turf/under_nose = locate(nose.x, nose.y, 1)
	aircraft_check(A.frame_over(under_nose) == nose && !A.frame_over(locate(nose.x, nose.y + 5, 1)), "the frame over a ground turf is found through its shadow")
	aircraft_check(A.reachable_by(round) && A.reachable_by(shell), "in low flight rifle fire and shells both reach the aircraft")
	// Climb raises the target; the aircraft stays in low flight on the ground's
	// height scale until it passes the top of it, then cruises.
	aircraft_check(A.climb(M) && A.target_altitude == 11 && A.flight_state == AIRCRAFT_LOW, "climb raises the target altitude by five")
	aircraft_check(A.climb(M) && A.climb(M) && A.target_altitude == AIRCRAFT_MAX_ALTITUDE && !A.climb(M), "climb stops at the highest the aircraft goes")
	for (var/i = 1, i <= 5, i++)
		aircraft_step(A)
	aircraft_check(A.flight_state == AIRCRAFT_LOW && A.altitude == 14, "at height 14, under the top of the height scale, it is still in low flight")
	aircraft_check(aircraft_step(A) && A.flight_state == AIRCRAFT_CRUISE && A.altitude == 16, "past height 15 it climbs to cruising height")
	aircraft_check(!A.reachable_by(round) && A.reachable_by(shell), "at cruise only heavy weapons reach the aircraft")
	// The 40mm anti-aircraft gun's flak reaches cruise height (aa_gun.dm).
	var/obj/item/projectile/shell/autocannon/a40_flak/flak = new(null)
	aircraft_check(flak.anti_aircraft && !round.anti_aircraft && A.reachable_by(flak), "40mm flak reaches an aircraft at cruise")
	var/obj/item/weapon/gun/projectile/automatic/stationary/autocannon/bofors/aa = new(null)
	var/obj/item/ammo_casing/a40mm_flak/aa_round = new(null)
	aircraft_check(aa.caliber == "a40" && aa_round.caliber == "a40" && aa_round.projectile_type == flak.type && aa.icon == 'icons/obj/guns/aa_gun.dmi', "the anti-aircraft gun fires 40mm flak rounds")
	qdel(aa)
	qdel(aa_round)
	aircraft_check(A.shadows[nose]:pixel_x == 20, "cruise casts a farther shadow")
	// A fourth storey with walls up there reaches the top of the height scale.
	var/obj/structure/loft/W = aircraft_probe_storey(locate(4, aircraft_front_y(A) - 1, 1), 4, TRUE)
	aircraft_check(aircraft_ground_top(get_turf(W)) == 15, "four storeys and their walls stand fifteen levels tall")
	aircraft_check(aircraft_step(A) && A.flight_state == AIRCRAFT_CRUISE, "cruise flies over a tall house")
	var/obj/structure/vehicleparts/frame/wing = locate(/obj/structure/vehicleparts/frame/car/aircraft/wing) in A.components
	var/obj/roof/storey_roof = new /obj/roof/aircraft_probe_roof(get_turf(wing))
	A.update_flight_visuals()
	aircraft_check(wing && !A.shadows[wing] && A.shadows.len == A.frames().len - 1, "a frame over a roof throws no shadow on the ground under it")
	// Off the map, never destroyed: the probe roof has no area to give back.
	storey_roof.loc = null
	A.update_flight_visuals()
	aircraft_check(A.shadows[wing], "the shadow returns over open ground")
	aircraft_check(!A.descend(M) && A.flight_state == AIRCRAFT_CRUISE, "descending onto a tall house is refused")
	for (var/i = 1, i <= 4, i++)
		aircraft_step(A)
	W.loc = null
	qdel(W)
	aircraft_check(A.altitude == AIRCRAFT_MAX_ALTITUDE && A.descend(M) && A.descend(M) && A.target_altitude == 10, "past it, two presses of Descend aim below the top of the height scale")
	for (var/i = 1, i <= 5 && A.flight_state == AIRCRAFT_CRUISE, i++)
		aircraft_step(A)
	aircraft_check(A.flight_state == AIRCRAFT_LOW && A.altitude == 14, "sinking past height 15 returns it to low flight")
	aircraft_check(A.descend(M) && A.airborne() && A.clearance() > 2, "descending high above the ground eases down instead of landing")
	for (var/i = 1, i <= 10 && A.clearance() > 2, i++)
		A.descend(M)
		aircraft_step(A)
	aircraft_check(A.altitude == 2 && A.target_altitude == 1 && A.flight_state == AIRCRAFT_LOW, "the descent levels off just above the ground")

	// Landing needs the runway below and approach speed.
	A.currentspeed = A.speeds
	aircraft_check(!A.descend(M) && A.airborne(), "landing too fast is refused")
	A.currentspeed = A.landing_gear
	// A frame over a cover legitimately casts no shadow. Check the complete
	// footprint so cleanup also has to remove any stray or untracked shadows.
	var/list/landing_frames = A.frames()
	var/list/landing_footprint = list()
	var/expected_shadows = 0
	var/list/shadow_issues = list()
	for (var/obj/structure/vehicleparts/frame/F in original_frames)
		if (!(F in landing_frames))
			shadow_issues += "original [F.type] missing at ([F.x], [F.y], [F.z]), linked=[F.axis == A], deleted=[QDELETED(F)]"
	for (var/obj/structure/vehicleparts/frame/F in landing_frames)
		var/turf/air = get_turf(F)
		var/turf/ground_turf = locate(F.x, F.y, 1)
		// On the surface level only a roof takes a frame's shadow.
		var/obj/effect/aircraft_shadow/S = A.shadows?[F]
		var/turf/registered_turf = S ? A.shadow_turfs?[S] : null
		landing_footprint |= ground_turf
		if (!(locate(/obj/roof) in air))
			expected_shadows++
			var/visible_below = !!(ground_turf && S && (S in ground_turf.vis_contents))
			if (!visible_below || registered_turf != ground_turf)
				shadow_issues += "[F.type] at ([F.x], [F.y], [F.z]), shadow=[!!S], registered below=[registered_turf == ground_turf], visible below=[visible_below]"
		else if (S)
			shadow_issues += "[F.type] at ([F.x], [F.y], [F.z]) casts a shadow under cover"
	var/shadows_match = !shadow_issues.len && landing_frames.len == 12 && length(A.shadows) == expected_shadows && length(A.shadow_turfs) == expected_shadows
	aircraft_check(shadows_match, "the twelve frames cast exactly the shadows allowed by the landing footprint ([landing_frames.len] frames, [length(A.shadows)] shadows, [length(A.shadow_turfs)] mapped, [expected_shadows] expected)")
	for (var/issue in shadow_issues)
		world.log << "Aircraft landing footprint: [issue]"
	aircraft_check(A.descend(M) && !A.airborne() && aircraft_frames_z(A, 1) && get_turf(M) && !M.aloft_in && !held.aloft_in && !length(A.aloft_aboard) && M.plane == initial(M.plane), "a slow descent over the runway lands with the passenger, back on the ground storey")
	aircraft_check(aircraft_visuals_gone(A, landing_footprint), "a landed aircraft leaves no shadow behind")
	aircraft_check(!(A in airborne_aircraft) && A.currentspeed == 1 && A.vehicle_m_delay == A.speedlist[1], "a landed aircraft leaves the airborne list and slows to first gear's taxi pace")
	aircraft_check(!A.descend(M), "descending on the ground is refused")

	// Hitting an upper storey in low flight crashes.
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the aircraft takes off again")
	var/fuel_before = aircraft_tank_fuel(A)
	A.flight_watch_tick()
	aircraft_check(aircraft_tank_fuel(A) < fuel_before && A.stall_seconds == 0, "a second of flight burns fuel from the tank without counting as a stall")
	var/obj/structure/engine/internal/fuel_engine = A.engine
	var/burn_per_second = fuel_engine.fuelefficiency * 2 * 2.5
	aircraft_check(A.engine.fueltank.reagents.maximum_volume / burn_per_second >= 180, "a full tank keeps the plane in low flight for at least three minutes ([A.engine.fueltank.reagents.maximum_volume] u at [burn_per_second] u/s)")
	var/obj/structure/loft/W2 = aircraft_probe_storey(locate(4, aircraft_front_y(A) - 1, 1), 2)
	A.currentspeed = A.speeds
	aircraft_check(A.altitude < 6 && !aircraft_step(A) && !A.airborne() && aircraft_frames_z(A, 1), "flying into a house's upper storey in low flight crashes to the ground")
	var/all_broken = TRUE
	for (var/obj/structure/vehicleparts/movement/WH in A.wheels)
		all_broken = all_broken && WH.broken
	aircraft_check(all_broken && !E.on && !A.moving, "a crash breaks the wheels and stops the engine")
	aircraft_check(A.landing_gear_broken(), "the crash leaves the landing gear broken")
	var/obj/structure/vehicleparts/movement/one_wheel = A.wheels[1]
	aircraft_check(one_wheel.axis == A, "each wheel knows its aircraft")
	A.mend_landing_gear()
	aircraft_check(!A.landing_gear_broken(), "mending the landing gear fixes every wheel at once")
	for (var/obj/structure/vehicleparts/movement/WH in A.wheels)
		WH.broken = TRUE
	W2.loc = null
	qdel(W2)

	// Losing lift in the air stalls it.
	aircraft_repair(A)
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the repaired aircraft takes off again")
	E.on = FALSE
	A.flight_watch_tick()
	aircraft_check(A.airborne() && A.gliding && A.stall_seconds == 0, "with the engine off it glides at speed instead of stalling")
	A.currentspeed = A.stall_gear - 1
	for (var/i = 1, i <= 3, i++)
		A.flight_watch_tick()
	aircraft_check(!A.airborne() && aircraft_frames_z(A, 1), "too slow and near the ground it stalls and comes down after three watch ticks")

	// Off the runway a landing must be forced with a second Descend.
	aircraft_repair(A)
	aircraft_reset_north(A)
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the aircraft takes off a fourth time")
	var/west_x = 1000
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		west_x = min(west_x, F.x)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		if (F.x == west_x)
			for (var/obj/covers/roads/modern/runway/R in locate(F.x, F.y, 1))
				qdel(R)
	A.currentspeed = A.landing_gear
	aircraft_check(A.runway_share(1) > 0.6 && A.runway_share(1) < 0.7 && A.descend(M) && !A.airborne(), "a plane one tile off the strip, with two of three columns on runway, still lands")
	aircraft_repair(A)
	aircraft_reset_north(A)
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the aircraft takes off a fifth time")
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/covers/roads/modern/runway/R in locate(F.x, F.y, 1))
			qdel(R)
	aircraft_check(A.rough_ground_below(1) && !A.runway_share(1), "with no runway below, dry open ground is fit to land on")
	aircraft_check(A.smooth_field_below(1) && A.footprint_grade(1) == 0, "flat, smooth open ground is a field to land on without damage")
	var/list/rock_tiles = list()
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		rock_tiles += locate(F.x, F.y, 1)
	var/turf/rock_tile = rock_tiles[1]
	new /turf/floor/rocky(rock_tile)
	aircraft_check(A.rough_ground_below(1) && !A.smooth_field_below(1), "loose rock under one frame makes it a rough landing")
	new /turf(rock_tile)
	A.currentspeed = A.speeds
	aircraft_check(!A.descend(M) && A.airborne() && !A.force_landing_until, "a fast descent over open ground is refused without arming a crash landing")
	A.currentspeed = A.landing_gear
	A.airframe_damage = 0
	aircraft_check(A.descend(M) && !A.airborne() && aircraft_frames_z(A, 1) && M.z == 1, "a slow descent over level open ground lands without a runway")
	aircraft_check(A.airframe_damage == 0 && A.currentspeed == 1 && !A.landing_gear_broken() && E.on, "a landing on level, smooth ground does no damage and rolls on at taxi speed")
	// A gentle grade of one level across the footprint is still landable, roughly.
	aircraft_repair(A)
	aircraft_reset_north(A)
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the aircraft takes off from the field landing")
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/covers/roads/modern/runway/R in locate(F.x, F.y, 1))
			qdel(R)
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = aircraft_probe_heights(list("[aircraft_front_y(A)]" = "1"))
	aircraft_check(A.footprint_grade(1) == 1 && A.rough_ground_below(1) && !A.smooth_field_below(1), "a one-level grade under the footprint is rough ground, not a field")
	A.currentspeed = A.landing_gear
	aircraft_check(A.descend(M) && !A.airborne() && aircraft_frames_z(A, 1), "a slow descent over the gentle grade lands")
	aircraft_check(A.airframe_damage == 25 && A.currentspeed == 0 && !A.moving && !A.landing_gear_broken() && E.on, "a rough landing strains the airframe and stops the plane, but keeps the gear and engine")
	map.terrain_height_file = null
	map.terrain_heights_cache = null
	A.airframe_damage = 80
	aircraft_reset_north(A)
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the shaken aircraft takes off again")
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/covers/roads/modern/runway/R in locate(F.x, F.y, 1))
			qdel(R)
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = aircraft_probe_heights(list("[aircraft_front_y(A)]" = "1"))
	A.currentspeed = A.landing_gear
	aircraft_check(A.descend(M) && !A.airborne() && A.landing_gear_broken() && A.airframe_damage < 150, "a badly shaken airframe lands rough on a broken landing gear")
	map.terrain_height_file = null
	map.terrain_heights_cache = null
	A.airframe_damage = 0

	// Water is no place to set down: that still needs a forced crash landing.
	aircraft_repair(A)
	aircraft_reset_north(A)
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the aircraft takes off a sixth time")
	var/list/flooded = list()
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		var/turf/G = locate(F.x, F.y, 1)
		for (var/obj/covers/roads/modern/runway/R in G)
			qdel(R)
		flooded |= G
	for (var/turf/G in flooded)
		new /turf/floor/beach/water(G)
	A.currentspeed = A.landing_gear
	aircraft_check(!A.rough_ground_below(1), "water below is not ground to land on")
	aircraft_check(!A.descend(M) && A.airborne() && A.force_landing_until > world.time, "descending over water asks for confirmation")
	aircraft_check(A.descend(M) && !A.airborne() && aircraft_frames_z(A, 1), "a second Descend forces a crash landing")
	aircraft_check(aircraft_visuals_gone(A, list()), "a crashed aircraft drops its shadow and ground view")

	// A crash over an obstacle comes down on the nearest clear ground.
	aircraft_repair(A)
	aircraft_reset_north(A)
	aircraft_roll(A, A.takeoff_roll)
	aircraft_check(A.airborne(), "the aircraft takes off a seventh time")
	// The wear check can detach the fuselage frame. Run it after the intact-airframe landings.
	var/obj/structure/vehicleparts/frame/body = locate(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center) in A.components
	var/damage_before = A.airframe_damage
	aircraft_check(A.airframe_hit(body, round) && A.airframe_damage == damage_before + round.damage && A.airborne(), "a hit wears the airframe without bringing it down")
	var/obj/structure/vehicleparts/frame/under = A.corners[2]
	var/obj/structure/aircraft_probe_wall/ground_wall = new(locate(under.x, under.y, 1))
	var/list/offset = A.clear_footprint_offset(1)
	aircraft_check(islist(offset) && (offset[1] || offset[2]) && max(abs(offset[1]), abs(offset[2])) == 1, "a wall under one frame moves the landing one tile over")
	A.currentspeed = A.landing_gear
	A.descend(M)
	aircraft_check(A.descend(M) && !A.airborne() && aircraft_frames_z(A, 1) && !(locate(/obj/structure/vehicleparts/frame) in ground_wall.loc), "the forced landing comes down beside the wall, not in it")
	qdel(ground_wall)

	// With no clear ground within reach the airframe breaks up.
	var/obj/structure/vehicleparts/axis/aircraft/X = build_light_plane(locate(13, 44, 1))
	var/obj/structure/engine/internal/XE = X.engine
	XE.fueltank.reagents.add_reagent(XE.fuels[1], 100, safety = TRUE)
	XE.on = TRUE
	var/mob/living/aircraft_probe/doomed = new(locate(14, 45, 1))
	X.set_flight_state(AIRCRAFT_LOW)
	var/list/rubble_tiles = list()
	for (var/turf/T in block(locate(5, 36, 1), locate(20, 59, 1)))
		if (T.x >= 13 && T.x <= 16 && T.y >= 44 && T.y <= 47)
			rubble_tiles += T
			continue
		new /obj/structure/aircraft_probe_wall(T)
	for (var/turf/T in rubble_tiles)
		if (T.x == 14 && T.y == 45)
			continue
		new /obj/structure/aircraft_probe_wall(T)
	aircraft_check(!X.clear_footprint_offset(1), "no clear footprint is found among the walls")
	var/hurt_before = doomed.getBruteLoss()
	aircraft_check(X.crash_land("the probe") && QDELETED(X), "the aircraft breaks up instead of landing in the walls")
	aircraft_check(!doomed.aloft_in && doomed.getBruteLoss() > hurt_before, "the crew fall to the ground, hurt")
	aircraft_check(locate(/obj/structure/barricade/debris) in locate(14, 45, 1), "debris lands on the clear tile under the footprint")
	for (var/obj/structure/aircraft_probe_wall/PW in world)
		if (PW.z == 1 && PW.y >= 36)
			qdel(PW)

	// Holding at the edge of the world counts as losing lift.
	var/obj/structure/vehicleparts/axis/aircraft/edge = build_light_plane(locate(6, 1, 1))
	var/obj/structure/engine/internal/EE = edge.engine
	EE.fueltank.reagents.add_reagent(EE.fuels[1], 100, safety = TRUE)
	EE.on = TRUE
	edge.set_flight_state(AIRCRAFT_LOW)
	edge.moving = TRUE
	edge.currentspeed = edge.speeds
	aircraft_check(!edge.do_vehicle_check() && edge.edge_blocked, "a step off the edge of the world is refused and remembered")
	for (var/i = 1, i <= 3, i++)
		edge.flight_watch_tick()
	aircraft_check(!edge.airborne() && aircraft_frames_z(edge, 1), "holding at the edge stalls the aircraft within three seconds")

	// Saved in flight: after a load the aircraft is set down on the ground.
	var/obj/structure/vehicleparts/axis/aircraft/D = build_light_plane(locate(6, 5, 2))
	aircraft_check(D.aloft_over_open_air() && !D.airborne(), "an aircraft restored over open air is aloft without flight state")
	D.engine.on = TRUE
	aircraft_check(D.set_down_after_restore() && aircraft_frames_z(D, 1) && !D.airborne() && !D.engine.on, "it is set down on the clear ground below with its engine off")
	var/intact = TRUE
	for (var/obj/structure/vehicleparts/movement/DW in D.wheels)
		intact = intact && !DW.broken
	aircraft_check(intact && !D.set_down_after_restore(), "a clear set-down keeps the wheels and happens once")
	new /obj/structure/aircraft_probe_wall(locate(8, 13, 1))
	var/obj/structure/vehicleparts/axis/aircraft/G = build_light_plane(locate(6, 12, 2))
	aircraft_check(G.set_down_after_restore() && aircraft_frames_z(G, 1), "one restored over an obstacle still comes down")
	var/wrecked = TRUE
	for (var/obj/structure/vehicleparts/movement/GW in G.wheels)
		wrecked = wrecked && GW.broken
	aircraft_check(wrecked, "and lands hard, breaking its wheels")
	var/obj/structure/vehicleparts/axis/aircraft/S = build_airstrip(locate(14, 30, 1))
	var/strip = 0
	for (var/turf/RT in block(locate(15, 18, 1), locate(17, 33, 1)))
		if (locate(/obj/covers/roads/modern/runway) in RT)
			strip++
	aircraft_check(istype(S) && S.on_runway() && strip == 48, "the airstrip spawner lays a 3x16 runway with the plane at its north end")
	S.engine.fueltank.reagents.add_reagent(S.engine:fuels[1], 100, safety = TRUE)
	S.engine.on = TRUE
	aircraft_roll(S, S.takeoff_roll)
	aircraft_check(S.airborne() && aircraft_aloft(S), "the plane takes off from the spawned airstrip")
	S.currentspeed = S.landing_gear
	aircraft_check(S.descend(null) && !S.airborne(), "and lands back on it")
	var/obj/structure/vehicleparts/axis/aircraft/P = build_light_plane(locate(11, 30, 1))
	aircraft_check(!P.aloft_over_open_air() && !P.set_down_after_restore(), "an aircraft restored on the ground stays put")

	// Off the runway it takes off from open ground after a longer roll;
	// with no level above it cannot.
	// Beside the runway (x 3-5), under the open air of x 1-10.
	var/obj/structure/vehicleparts/axis/aircraft/B = build_light_plane(locate(6, 56, 1))
	var/obj/structure/engine/internal/BE = B.engine
	BE.fueltank.reagents.add_reagent(BE.fuels[1], 100, safety = TRUE)
	B.engine.on = TRUE
	aircraft_check(!B.on_runway() && B.takeoff_distance() == B.rough_takeoff_roll && B.rough_takeoff_roll > B.takeoff_roll, "off a runway the takeoff roll is longer")
	var/rough_rolled = aircraft_roll(B, B.rough_takeoff_roll + 2)
	aircraft_check(rough_rolled == B.rough_takeoff_roll + 2 && !B.airborne() && B.flight_z() == 1 && B.runway_roll == B.rough_takeoff_roll + 2 && B.field_hint_given, "taxiing at full throttle over open ground never takes off by itself, and says how to")
	aircraft_check(findtext(B.takeoff_hint(), "Press Climb"), "on open ground the hint says to press Climb")
	// Back to where the old ten-tile roll left it, for the hill cases below.
	B.aircraft_shift(1, 0, B.rough_takeoff_roll - B.takeoff_roll)
	B.engine.on = FALSE
	aircraft_check(!B.climb(null) && !B.takeoff_armed && findtext(B.takeoff_hint(), "Start the engine"), "climb with the engine off says to start it")
	B.engine.on = TRUE
	aircraft_check(B.climb(null) && B.takeoff_armed && B.runway_roll == 0 && !B.airborne(), "climb on the ground lines the plane up for takeoff")
	aircraft_check(findtext(B.takeoff_hint(), "[B.rough_takeoff_roll] more tiles of open ground"), "lined up at full throttle, the hint counts the tiles left")
	rough_rolled = aircraft_roll(B, B.rough_takeoff_roll)
	aircraft_check(B.airborne() && aircraft_aloft(B) && rough_rolled == B.rough_takeoff_roll && !B.takeoff_armed, "lined up, a full-throttle roll of [B.rough_takeoff_roll] tiles of open ground takes off")
	var/obj/structure/vehicleparts/axis/aircraft/C = build_light_plane(locate(16, 50, 2))
	aircraft_check(C.takeoff_level() == 2 && C.landing_level() == 2, "on an upper level's floor a plane flies on that level too, never the one above")
	aircraft_check(!A.climb(M), "climb on the ground is refused")
	S.engine.on = TRUE
	S.currentspeed = 1
	aircraft_check(!S.airborne() && S.on_runway() && findtext(S.takeoff_hint(), "Throttle up to full"), "climb on the runway below full throttle says to throttle up")
	S.currentspeed = S.speeds
	S.runway_roll = 3
	aircraft_check(findtext(S.takeoff_hint(), "[S.takeoff_roll - 3] more tiles of runway"), "climb at full throttle counts the runway tiles left")
	S.currentspeed = 0
	S.runway_roll = 0

	// The open-air hook only holds what an airborne aircraft carries.
	aircraft_check(!aircraft_holds(locate(8, 8, 2), dropped), "nothing is held once no aircraft is airborne")

	// Hills: the ground's height scale reaches up to an aircraft in low flight.
	var/hill_front = aircraft_front_y(B)
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = aircraft_probe_heights(list("[hill_front - 3]" = "c"))
	aircraft_check(B.airborne() && B.altitude == 2 && B.highest_ground_ahead(SOUTH) == 12 && B.terrain_warning(), "a ridge ahead taller than the plane sounds the terrain warning")
	B.currentspeed = B.speeds
	var/hill_steps = 0
	while (hill_steps < 6 && aircraft_step(B))
		hill_steps++
	aircraft_check(!B.airborne() && aircraft_frames_z(B, 1) && hill_steps == 2 && B.landing_gear_broken(), "flying into a ridge higher than the plane crashes it")
	var/obj/structure/vehicleparts/axis/aircraft/H = build_light_plane(locate(1, 24, 1))
	var/obj/structure/engine/internal/HE = H.engine
	HE.fueltank.reagents.add_reagent(HE.fuels[1], 100, safety = TRUE)
	HE.on = TRUE
	var/ridge = aircraft_front_y(H) - 6
	map.terrain_heights_cache = aircraft_probe_heights(list("[ridge]" = "9", "[ridge - 1]" = "9"))
	H.set_flight_state(AIRCRAFT_LOW)
	H.moving = TRUE
	H.currentspeed = H.speeds
	aircraft_check(H.climb(null) && H.target_altitude == 11, "a pilot who sees the ridge climbs")
	hill_steps = 0
	while (hill_steps < 7 && aircraft_step(H))
		hill_steps++
	aircraft_check(H.airborne() && hill_steps == 7 && H.altitude == 11 && H.ground_level() == 9 && H.clearance() == 2, "climbing in time clears the ridge, two levels above its crest")
	aircraft_check(H.shadows && H.shadows[H.corners[2]] && H.shadows[H.corners[2]]:pixel_x == 6, "over the ridge the shadow falls close again")
	aircraft_check(!H.footprint_level(1) && !H.rough_ground_below(1), "ground that drops away under the footprint is too steep for a rough landing")
	map.terrain_heights_cache = aircraft_probe_heights(list(), "f")
	H.target_altitude = AIRCRAFT_MAX_ALTITUDE
	H.altitude = 16
	H.flight_state = AIRCRAFT_CRUISE
	aircraft_check(!H.descend(null) && H.flight_state == AIRCRAFT_CRUISE && findtext(H.low_flight_blocked(), "hillside"), "cruise will not sink into ground at the top of the height scale")
	H.crash_land("the probe")
	map.terrain_height_file = null
	map.terrain_heights_cache = null
	aircraft_check(terrain_height_at(locate(5, 5, 1)) == 0, "the probe leaves the fixture flat again")

	// Players build the light plane at an aircraft hangar once Powered Flight
	// is researched; it leaves the press with an empty tank and keys issued.
	if (!research_nodes.len)
		build_research_tree()
	var/datum/research_node/flight = get_research_node("powered_flight")
	var/datum/research_node/aviation = get_research_node("aviation_rocketry")
	aircraft_check(flight && ("combustion" in flight.prereqs) && flight.era_tier == 5 && aviation && ("powered_flight" in aviation.prereqs), "Powered Flight follows the Combustion Engine and leads to Aviation & Rocketry (node [flight ? "found" : "missing"])")
	aircraft_check(get_recipe_node_req("/obj/structure/car_workshop/hangar") == "powered_flight", "Powered Flight gates the hangar (got [get_recipe_node_req("/obj/structure/car_workshop/hangar")])")
	aircraft_check(get_recipe_node_req("/obj/item/weapon/gun/projectile/automatic/stationary/autocannon/bofors") == "selfloading_firearms" && get_recipe_node_req("/obj/item/ammo_magazine/a40mm_flak") == "selfloading_firearms" && get_recipe_node_req("/obj/item/weapon/storage/backpack/paratrooper") == "powered_flight", "the gun and its clips are 1943 research, the parachute pack Powered Flight")
	for (var/bx = 15, bx <= 18, bx++)
		for (var/by = 3, by <= 6, by++)
			var/turf/BT = locate(bx, by, 1)
			BT.ChangeTurf(/turf/floor/dirt)
	var/obj/structure/car_workshop/hangar/hangar = new(locate(14, 2, 1))
	aircraft_check(hangar.model_size("Light plane") == 4 && hangar.costs("Light plane")["wood"] == 40 && hangar.costs("Light plane")["steel"] == 10 && !hangar.costs("SMC Falcon") && !hangar.allowed(null), "the hangar builds planes, not cars, after Powered Flight")
	aircraft_check(!hangar.complete_assembly("Light plane"), "an empty hangar builds nothing")
	hangar.stock = list("steel" = 20, "wood" = 45, "glass" = 10, "cloth" = 10, "cable" = 10, "wheels" = 4)
	var/obj/structure/vehicleparts/axis/aircraft/built = hangar.complete_assembly("Light plane")
	aircraft_check(istype(built), "the hangar builds a light plane in its bay")
	if (istype(built))
		aircraft_check(built.frames().len == 12 && built.engine && built.engine.fueltank && aircraft_tank_fuel(built) == 0, "the built plane is whole with an empty tank ([built.frames().len] frames, fuel [built.engine && built.engine.fueltank ? aircraft_tank_fuel(built) : "none"])")
		aircraft_check(built.keyed_vehicle_id && hangar.stock["steel"] == 10 && hangar.stock["wood"] == 5 && hangar.stock["wheels"] == 0, "the hangar issues keys and spends its inputs (key [built.keyed_vehicle_id], steel [hangar.stock["steel"]], wood [hangar.stock["wood"]], wheels [hangar.stock["wheels"]])")
	aircraft_check(!hangar.complete_assembly("Light plane"), "the occupied bay refuses a second build")
	aircraft_check(hangar.model_size("Cabin plane") == 4 && hangar.costs("Cabin plane")["aluminium"] == 48 && ("Cabin plane" in hangar.models()), "the hangar also offers the four-seat cabin plane in the same 4x4 bay")
	var/obj/structure/vehicleparts/axis/aircraft/cabin = build_cabin_plane(locate(14, 30, 1))
	if (istype(cabin))
		var/seats = 0
		for (var/obj/structure/vehicleparts/frame/F in cabin.frames())
			for (var/obj/structure/bed/chair/seat in F.loc)
				seats++
		aircraft_check(cabin.frames().len == 12 && seats == 4 && cabin.takeoff_roll > 8 && cabin.rough_takeoff_roll > 16, "the cabin plane has twelve frames, four seats and a longer takeoff roll ([seats] seats)")
		for (var/atom/movable/part in cabin.components.Copy())
			if (part != cabin)
				qdel(part)
		qdel(cabin)
	else
		aircraft_check(FALSE, "the cabin plane builds")
	// The trainer turns in a 3x3 square; the cargo plane carries cargo bays.
	aircraft_check(hangar.model_size("Trainer") == 3 && hangar.costs("Trainer")["wood"] == 28 && hangar.model_size("Cargo plane") == 4 && hangar.costs("Cargo plane")["aluminium"] == 44, "the hangar also offers the trainer (3x3) and the cargo plane")
	var/list/trainer_layout = hangar.project_layout("Trainer")
	aircraft_check(trainer_layout && trainer_layout.len == 9 && ("1,1" in trainer_layout) && ("3,3" in trainer_layout) && !("4,1" in trainer_layout), "a trainer built piece by piece fills the 3x3 bay")
	aircraft_clear_ground(13, 29, 18, 34)
	var/obj/structure/vehicleparts/axis/aircraft/trainer = build_aircraft_model("Trainer", locate(14, 30, 1))
	if (istype(trainer))
		var/tseats = 0
		for (var/obj/structure/vehicleparts/frame/F in trainer.frames())
			for (var/obj/structure/bed/chair/seat in F.loc)
				tseats++
		aircraft_check(trainer.frames().len == 9 && trainer.components.len == 9 && trainer.maxdist == 3 && tseats == 2 && trainer.takeoff_roll == 6, "the trainer has nine frames, two seats and the shortest roll ([trainer.frames().len] frames, maxdist [trainer.maxdist], [tseats] seats)")
		trainer.engine.on = TRUE
		trainer.moving = TRUE
		trainer.currentspeed = 1
		trainer.wheel.lastdirchange = world.time - 1
		aircraft_check(trainer.wheel.turndir(null, "right") && trainer.dir == WEST, "the trainer turns within its 3x3 square")
		for (var/atom/movable/part in trainer.components.Copy())
			if (part != trainer)
				qdel(part)
		aircraft_clear_ground(13, 29, 18, 34)
		qdel(trainer)
	else
		aircraft_check(FALSE, "the trainer builds")
	var/obj/structure/vehicleparts/axis/aircraft/freighter = build_aircraft_model("Cargo plane", locate(14, 30, 1))
	if (istype(freighter))
		var/bays = 0
		var/cseats = 0
		for (var/obj/structure/vehicleparts/frame/F in freighter.frames())
			for (var/obj/structure/table/carboot/aircraft_cargo/bay in F.loc)
				bays++
			for (var/obj/structure/bed/chair/seat in F.loc)
				cseats++
		aircraft_check(freighter.frames().len == 12 && bays == 3 && cseats == 1 && freighter.takeoff_roll == 9, "the cargo plane has three cargo bays behind the pilot ([bays] bays, [cseats] seats)")
		for (var/atom/movable/part in freighter.components.Copy())
			if (part != freighter)
				qdel(part)
		aircraft_clear_ground(13, 29, 18, 34)
		qdel(freighter)
	else
		aircraft_check(FALSE, "the cargo plane builds")

	// The twin-engine plane: 5 wide in a 5x5 square, an engine on each wing.
	aircraft_check(hangar.model_size("Twin-engine plane") == 5 && hangar.costs("Twin-engine plane")["aluminium"] == 64 && hangar.largest_model_size() == 4, "the hangar offers the twin-engine plane in a 5x5 square and still fits where a light plane does")
	var/list/twin_layout = hangar.project_layout("Twin-engine plane")
	aircraft_check(twin_layout && twin_layout.len == 20 && ("1,1" in twin_layout) && ("5,4" in twin_layout), "a twin built piece by piece fills a 5 by 4 body in its square")
	aircraft_clear_ground(13, 29, 19, 35)
	var/obj/structure/vehicleparts/axis/aircraft/twin = build_aircraft_model("Twin-engine plane", locate(14, 30, 1))
	if (istype(twin))
		var/list/twin_wings = twin.wing_engines()
		var/obj/structure/engine/internal/other = twin_wings.len ? twin_wings[1] : null
		var/wseats = 0
		for (var/obj/structure/vehicleparts/frame/F in twin.frames())
			for (var/obj/structure/bed/chair/seat in F.loc)
				wseats++
		aircraft_check(twin.frames().len == 20 && twin.maxdist == 5 && wseats == 4 && twin.takeoff_roll == 12, "the twin has twenty frames, four seats and a long roll ([twin.frames().len] frames, maxdist [twin.maxdist], [wseats] seats)")
		aircraft_check(twin.engine && other && twin.engine.fueltank && other.fueltank && twin.engine.fueltank != other.fueltank && get_turf(other.fueltank) == get_turf(other), "each wing engine has its own tank")
		var/obj/structure/vehicleparts/frame/car/aircraft/twin_nose = locate(/obj/structure/vehicleparts/frame/car/aircraft/nose/center/twin) in twin.frames()
		var/nose_props = 0
		for (var/O in twin_nose?.overlays)
			var/image/I = O
			if (findtext(I.icon_state, "prop"))
				nose_props++
		aircraft_check(twin_nose && !nose_props, "the twin's nose has no propeller")
		twin.engine.on = TRUE
		twin.engine.update_icon()
		aircraft_check(twin.check_engine() && other && other.on, "starting the pilot's engine runs the other engine too (weight [twin.get_weight()], one engine lifts [twin.engine.maxpower * 2])")
		var/spinning = 0
		for (var/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/TE in twin.frames())
			for (var/O in TE.overlays)
				var/image/I = O
				if (findtext(I.icon_state, "twin_prop_spin_"))
					spinning++
		aircraft_check(spinning == 2, "both propellers turn ([spinning])")
		twin.moving = TRUE
		twin.currentspeed = 1
		twin.wheel.lastdirchange = world.time - 1
		aircraft_check(twin.wheel.turndir(null, "right") && twin.dir == WEST && twin.frames().len == 20, "the twin turns within its 5x5 square")
		twin.moving = FALSE
		twin.currentspeed = 0
		twin.engine.on = FALSE
		twin.check_engine()
		aircraft_check(other && !other.on, "stopping the pilot's engine stops the other")
		if (other && other.fueltank)
			var/mob/living/human/twin_pilot = aircraft_bailout_human(get_turf(twin.engine))
			var/datum/reagents/wing_tank = other.fueltank.reagents
			var/wing_fuel = other.fuels[1]
			var/minimum_fuel = other.start_fuel_needed()
			var/other_generation = other.run_generation
			wing_tank.clear_reagents()
			wing_tank.add_reagent("water", 50, safety = TRUE)
			twin.engine.turn_on(twin_pilot)
			twin.check_engine()
			twin.check_engine()
			aircraft_check(twin.engine.on && !other.on && other.run_generation == other_generation, "a wing engine does not repeatedly try to start on water")
			wing_tank.clear_reagents()
			wing_tank.add_reagent(wing_fuel, minimum_fuel / 2, safety = TRUE)
			twin.check_engine()
			aircraft_check(!other.on && other.run_generation == other_generation, "a stopped wing engine waits for enough start fuel")
			wing_tank.add_reagent(wing_fuel, minimum_fuel, safety = TRUE)
			aircraft_check(twin.check_engine() && other.on && other.run_generation > other_generation, "refueling the wing engine allows it to start")
			wing_tank.remove_reagent(wing_fuel, wing_tank.get_reagent_amount(wing_fuel) - minimum_fuel / 2)
			twin.check_engine()
			aircraft_check(other.on, "a running wing engine keeps running below its starting fuel amount")
			qdel(twin_pilot)
			twin.engine.on = FALSE
			twin.check_engine()
		for (var/atom/movable/part in twin.components.Copy())
			if (part != twin)
				qdel(part)
		aircraft_clear_ground(13, 29, 19, 35)
		qdel(twin)
	else
		aircraft_check(FALSE, "the twin-engine plane builds")

	// The jet fighter: the twin's airframe with a turbojet on each wing.
	aircraft_check(hangar.model_size("Jet fighter") == 5 && aircraft_model_width("Jet fighter") == 5 && aircraft_model_node("Jet fighter") == "aviation_rocketry" && hangar.costs("Jet fighter")["aluminium"] == 70, "the hangar offers the jet fighter in a 5x5 square with Aviation & Rocketry")
	aircraft_clear_ground(13, 29, 19, 35)
	var/obj/structure/vehicleparts/axis/aircraft/jet_fighter/jet = build_aircraft_model("Jet fighter", locate(14, 30, 1))
	if (istype(jet))
		var/list/jet_wings = jet.wing_engines()
		var/obj/structure/engine/internal/jet_other = jet_wings.len ? jet_wings[1] : null
		var/jseats = 0
		for (var/obj/structure/vehicleparts/frame/F in jet.frames())
			for (var/obj/structure/bed/chair/seat in F.loc)
				jseats++
		aircraft_check(jet.frames().len == 20 && jseats == 1 && jet.takeoff_roll == 16 && jet.rough_takeoff_roll == 32, "the jet has twenty frames, the pilot's seat alone and a longer roll ([jet.frames().len] frames, [jseats] seats)")
		aircraft_check(istype(jet.engine, /obj/structure/engine/internal/diesel/premade/v6/turbojet) && istype(jet_other, /obj/structure/engine/internal/diesel/premade/v6/turbojet) && jet.engine.fueltank != jet_other.fueltank, "both engines are turbojets with their own tanks")
		jet.engine.on = TRUE
		jet.engine.update_icon()
		aircraft_check(jet.check_engine() && jet_other.on, "starting the pilot's turbojet runs the other")
		var/burning = 0
		for (var/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet/JE in jet.frames())
			for (var/O in JE.overlays)
				var/image/I = O
				if (findtext(I.icon_state, "jet_burn_"))
					burning++
		aircraft_check(burning == 2, "both turbojets show their running state ([burning])")
		var/glowing = 0
		for (var/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/JN in jet.frames())
			for (var/O in JN.overlays)
				var/image/I = O
				// The part of the flame past the tile is an image of its own.
				if (I.icon == JN.icon && findtext(I.icon_state, "jet_exhaust_"))
					glowing++
		aircraft_check(glowing == 2, "both nozzles glow while the turbojets run ([glowing])")
		var/ground_step = jet.aircraft_step_delay()
		jet.flight_state = AIRCRAFT_LOW
		airborne_aircraft |= jet
		var/obj/structure/vehicleparts/axis/aircraft/twin_plane/rival = new(locate(1, 1, 1))
		rival.flight_state = AIRCRAFT_LOW
		rival.vehicle_m_delay = jet.vehicle_m_delay
		airborne_aircraft |= rival
		aircraft_check(jet.aircraft_step_delay() < rival.aircraft_step_delay(), "in the air the jet steps faster than a propeller plane ([jet.aircraft_step_delay()] against [rival.aircraft_step_delay()], [ground_step] on the ground)")
		airborne_aircraft -= rival
		airborne_aircraft -= jet
		rival.loc = null
		qdel(rival)
		jet.flight_state = AIRCRAFT_GROUND
		jet.engine.on = FALSE
		jet.check_engine()
		jet.engine.update_icon()
		jet_other.update_icon()
		var/still_glowing = 0
		for (var/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/JN in jet.frames())
			for (var/O in JN.overlays)
				var/image/I = O
				// The part of the flame past the tile is an image of its own.
				if (I.icon == JN.icon && findtext(I.icon_state, "jet_exhaust_"))
					still_glowing++
		aircraft_check(!still_glowing, "the nozzles go dark when the turbojets stop ([still_glowing])")
		for (var/atom/movable/part in jet.components.Copy())
			if (part != jet)
				qdel(part)
		aircraft_clear_ground(13, 29, 19, 35)
		qdel(jet)
	else
		aircraft_check(FALSE, "the jet fighter builds")

	// The airliner: the twin's airframe with a three-row walk-through cabin.
	aircraft_check(hangar.model_size("Airliner") == 6 && hangar.costs("Airliner")["aluminium"] == 90 && hangar.largest_model_size() == 4 && aircraft_model_node("Airliner") == "aviation_rocketry", "the hangar offers the airliner in a 6x6 square with Aviation & Rocketry")
	var/list/liner_layout = hangar.project_layout("Airliner")
	aircraft_check(liner_layout && liner_layout.len == 30 && ("5,6" in liner_layout), "an airliner built piece by piece fills a 5 by 6 body")
	aircraft_clear_ground(13, 29, 20, 36)
	var/obj/structure/vehicleparts/axis/aircraft/liner = build_aircraft_model("Airliner", locate(14, 30, 1))
	if (istype(liner))
		var/lseats = 0
		var/aisle = 0
		for (var/obj/structure/vehicleparts/frame/F in liner.frames())
			for (var/obj/structure/bed/chair/seat in F.loc)
				lseats++
			if (istype(F, /obj/structure/vehicleparts/frame/car/aircraft/fuselage/center) && !(locate(/obj/structure/bed/chair) in F.loc))
				aisle++
		aircraft_check(liner.frames().len == 30 && liner.maxdist == 6 && lseats == 7 && aisle == 3 && liner.wing_engines().len == 1 && liner.takeoff_roll == 16, "the airliner has thirty frames, a pilot and six cabin seats along a three-tile aisle, and two engines ([liner.frames().len] frames, maxdist [liner.maxdist], [lseats] seats, [aisle] aisle)")
		for (var/atom/movable/part in liner.components.Copy())
			if (part != liner)
				qdel(part)
		aircraft_clear_ground(13, 29, 20, 36)
		qdel(liner)
	else
		aircraft_check(FALSE, "the airliner builds")

	// Enough hits break the airframe up: the plane comes down where it is.
	if (istype(built))
		built.set_flight_state(AIRCRAFT_LOW)
		var/obj/structure/vehicleparts/frame/built_nose = locate(/obj/structure/vehicleparts/frame/car/aircraft/nose/center) in built.components
		aircraft_check(built.airborne() && built.frame_over(locate(built_nose.x, built_nose.y, 1)) == built_nose, "a plane lifted into low flight casts a shadow for gunners to aim at")
		built.airframe_damage = 149
		built.airframe_hit(built_nose, shell)
		aircraft_check(!built.airborne() && aircraft_frames_z(built, 1), "airframe failure brings the plane down")
	qdel(round)
	qdel(shell)

// Kept in this admitted fixture; no additional runner or runtime entry point.
#include "level_shift.dm"
#include "taxi.dm"
#include "weight.dm"
#include "assembly.dm"
#include "wing_fold.dm"
#include "engine_start.dm"
#include "crossing.dm"
#include "building_impact.dm"
#include "huey_cases.dm"
#include "r4.dm"
#include "ils.dm"
#include "radar.dm"
#include "tower.dm"
#include "bailout.dm"
#include "air_defence.dm"
#include "gun_director.dm"
#include "crossing_recovery.dm"
#include "crossing_models.dm"
#include "sky_combat.dm"
#include "restore_aboard.dm"
#include "bombs.dm"
#include "aero.dm"
#include "large.dm"
#include "seat_aloft.dm"

/proc/aircraft_run()
	try
		aircraft_restore_aboard_checks()
		level_shift_checks()
		aircraft_taxi_checks()
		aircraft_weight_checks()
		aircraft_assembly_checks()
		aircraft_wing_fold_checks()
		aircraft_engine_start_checks()
		aircraft_flight_endurance_checks()
		huey_checks()
		aircraft_r4_checks()
		aircraft_ils_checks()
		aircraft_radar_checks()
		aircraft_tower_checks()
		aircraft_checks()
		aircraft_building_impact_checks()
		aircraft_crossing_checks()
		aircraft_bailout_checks()
		aircraft_air_defence_checks()
		aircraft_gun_director_checks()
		aircraft_crossing_recovery_checks()
		aircraft_crossing_models_checks()
		aircraft_sky_combat_checks()
		aircraft_bomb_checks()
		aircraft_aero_checks()
		aircraft_large_checks()
		aircraft_seat_aloft_checks()
	catch(var/exception/e)
		aircraft_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = aircraft_failures, "runtime_error" = aircraft_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/aircraft_probe
		aircraft_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		aircraft_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		aircraft_run()
