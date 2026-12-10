// Early vehicles (1900-1943): half-tracks on soft and firm ground, the steam
// traction engine with a hand cart in tow and belt power while parked, and
// gliders without an engine: towed aloft by a plane, released, sinking as
// they glide and landing; a winch launch behind a ground vehicle; a launch
// off a hilltop.
//
//   python3 tests/ecology_spawning/run_linux.py . tests/early_vehicles/probe.dm 300
//
// The fixture: z1 is the ground, z2 open air above it. West strip (x 1-10)
// has a runway for the planes; the rest is dirt for the ground vehicles.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 60
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/early_vehicles_probe/New()
	return
/mob/living/early_vehicles_probe/New()
	return
/mob/living/human/early_beacon_probe/New()
	return

/obj/structure/emergency_lights/early_beacon_probe
	var/list/flash_times = list()
	var/list/flash_colors = list()

/obj/structure/emergency_lights/early_beacon_probe/update_light()
	. = ..()
	if (light_range)
		flash_times += world.time
		flash_colors += light_color

var/early_failures = 0
var/early_runtime_error = FALSE
/proc/early_check(condition, label)
	if (!condition)
		early_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	early_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/early_heights(list/rows, fill = "0")
	var/list/lines = list("civ13-terrain-heights 1", "size [world.maxx] [world.maxy]", "z 1")
	for (var/y = world.maxy, y >= 1, y--)
		var/c = rows["[y]"] || fill
		var/row = ""
		for (var/x = 1, x <= world.maxx, x++)
			row += c
		lines += row
	var/datum/terrain_heights/H = terrain_heights_parse(jointext(lines, "\n"), world.maxx, world.maxy, world.maxz)
	return H.error ? null : H

// A workshop builds a layout in its bay without research, keys or power.
/proc/early_build(path, turf/press_at, size)
	var/obj/structure/car_workshop/W = new(press_at)
	var/obj/effects/premadevehicles/B = new path(null, TRUE)
	var/obj/structure/vehicleparts/axis/A = W.assemble_layout(B, size)
	qdel(B)
	qdel(W)
	return A

/proc/early_set_mud(obj/structure/vehicleparts/axis/A, mud)
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		var/turf/floor/T = get_turf(F)
		if (istype(T))
			T.muddy = mud

/proc/early_fuel(obj/structure/vehicleparts/axis/A)
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 200, safety = TRUE)
	E.on = TRUE

// One ground step the way movementloop() takes it.
/proc/early_drive(obj/structure/vehicleparts/axis/A)
	A.moving = TRUE
	if (!A.do_vehicle_check())
		return FALSE
	return A.do_move()

/proc/early_air_step(obj/structure/vehicleparts/axis/aircraft/A)
	if (!A.do_vehicle_check())
		return FALSE
	if (!A.do_move())
		return FALSE
	A.after_aircraft_move()
	return TRUE

/proc/early_front_y(obj/structure/vehicleparts/axis/A)
	. = 1000
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		. = min(., F.y)

// ---- Half-tracks ----

/proc/early_halftrack_checks()
	var/obj/structure/vehicleparts/axis/HT = early_build(/obj/effects/premadevehicles/apc/halftrack, locate(11, 30, 1), 4)
	var/obj/structure/vehicleparts/axis/TR = early_build(/obj/effects/premadevehicles/truck/daf, locate(17, 30, 1), 4)
	var/obj/structure/vehicleparts/axis/TK = early_build(/obj/effects/premadevehicles/apc/m113, locate(23, 30, 1), 4)
	early_check(istype(HT) && HT.wheels.len == 4 && HT.engine && HT.wheel, "the armoured half-track assembles with four running gear parts, an engine and steering")
	if (!istype(HT) || !istype(TR) || !istype(TK))
		return
	early_check(HT.running_gear() == "halftrack" && TR.running_gear() == "wheels" && TK.running_gear() == "tracks", "running gear reads half-track, wheels and tracks ([HT.running_gear()], [TR.running_gear()], [TK.running_gear()])")
	var/list/kinds = list()
	for (var/obj/structure/vehicleparts/movement/MV in HT.wheels)
		kinds += MV.is_track() ? "track" : "wheel"
	early_check(kinds.Find("track") && kinds.Find("wheel"), "its front corners run on wheels and its back corners on tracks")

	// Firm ground: wheels as before, tracks as before, the half-track slower.
	var/ht_firm = HT.terrain_speed_factor()
	var/tr_firm = TR.terrain_speed_factor()
	var/tk_firm = TK.terrain_speed_factor()
	early_check(tr_firm == 1 && tk_firm == 1 && ht_firm > 1, "on firm ground wheels and tracks keep their pace and the half-track is slower ([tr_firm], [tk_firm], [ht_firm])")
	HT.currentspeed = HT.speeds
	TK.currentspeed = TK.speeds
	TR.currentspeed = TR.speeds
	var/ht_road = HT.get_speed()
	var/tr_road = TR.get_speed()
	var/tk_road = TK.get_speed()
	early_check(ht_road > tr_road && ht_road < tk_road, "at top gear on firm ground the half-track is slower than the truck but faster than the tracked carrier ([tr_road] < [ht_road] < [tk_road])")

	// Mud under all of them: wheels bog down most, tracks not at all.
	early_set_mud(HT, TRUE)
	early_set_mud(TR, TRUE)
	early_set_mud(TK, TRUE)
	var/ht_soft = HT.terrain_speed_factor()
	var/tr_soft = TR.terrain_speed_factor()
	var/tk_soft = TK.terrain_speed_factor()
	early_check(tr_soft > ht_soft && ht_soft > ht_firm && tk_soft == 1, "in mud wheels bog down more than the half-track, and tracks keep their pace ([tr_soft], [ht_soft], [tk_soft])")
	early_check(HT.get_speed() < TR.get_speed(), "so in mud the half-track outruns the truck ([HT.get_speed()] against [TR.get_speed()])")
	var/turf/floor/beach/sand/S = new /turf/floor/beach/sand(locate(30, 55, 1))
	var/turf/floor/dirt/D = locate(31, 55, 1)
	early_check(S.vehicle_soft_ground() && !D.vehicle_soft_ground(), "sand is soft ground and dry dirt is firm")
	new /obj/covers/roads/modern/runway(S)
	early_check(!S.vehicle_soft_ground(), "a road laid over sand is firm")
	early_set_mud(HT, FALSE)
	early_set_mud(TR, FALSE)
	early_set_mud(TK, FALSE)

	// It drives.
	early_fuel(HT)
	HT.currentspeed = 1
	HT.vehicle_m_delay = HT.get_speed()
	var/front = early_front_y(HT)
	early_check(early_drive(HT) && early_front_y(HT) == front - 1, "the fuelled half-track drives forward")
	early_check(works_vehicle_specs["Half-track"] && works_vehicle_specs["Half-track"]["node"] == "mechanized_war" && works_vehicle_specs["Half-track"]["cost"]["tracks"] == 2 && works_vehicle_specs["Half-track"]["cost"]["wheels"] == 2, "the automobile workshop builds the half-track with Mechanized Warfare from two wheels and two tracks")
	for (var/obj/structure/vehicleparts/axis/A in list(HT, TR, TK))
		for (var/atom/movable/C in A.components.Copy())
			qdel(C)
		qdel(A)

// ---- The steam traction engine ----

/proc/early_traction_checks()
	var/obj/structure/vehicleparts/axis/car/traction_engine/A = early_build(/obj/effects/premadevehicles/traction_engine, locate(20, 40, 1), 3)
	early_check(istype(A) && istype(A.engine, /obj/structure/engine/external/steam/traction) && !A.engine.fueltank && A.wheels.len == 4 && A.wheel, "the traction engine assembles on four wheels with a steam engine and no fuel tank")
	if (!istype(A))
		return
	var/obj/structure/engine/external/E = A.engine
	var/obj/structure/heatsource/F = locate() in range(1, E)
	early_check(F && A.runs_on_steam(), "its furnace stands beside the engine")
	early_check(!A.check_engine() && !A.steam_ready(null), "cold, it will not start")
	early_check(A.gear_interval(A.speeds) == 10 && A.gear_interval(A.speeds) > 6, "its top gear takes 10 a tile, slower than any tank ([A.gear_interval(A.speeds)])")
	F.fuel = 500
	F.on = TRUE
	A.steam_ready(null)
	early_check(E.on && E.maxpower == 15, "with the furnace lit the driver's wheel starts the engine ([E.maxpower])")
	early_check(A.steam_ready(null) && A.check_engine(), "and it is ready to drive")
	early_check(belt_power_near(get_turf(E)) == 15 && belt_power_near(locate(1, 1, 1)) == 0, "parked, the running engine offers belt power to a machine beside it")

	// A hand cart behind it.
	var/turf/hitch = A.cart_hitch_turf()
	early_check(hitch && hitch.x == 22 && hitch.y == 44, "the hitch is behind the middle of the back row ([hitch ? "[hitch.x],[hitch.y]" : "none"])")
	var/obj/structure/closet/crate/cart/C = new(hitch)
	early_check(A in C.hitchable_vehicles(), "the cart sees the traction engine to hitch to")
	early_check(!C.hitch_refusal(A) && C.hitch_to(A) && A.hitched_cart == C, "the cart hitches behind the traction engine")
	early_check(A.hitched_cart_weight() >= 30, "the cart adds to what the engine pulls ([A.hitched_cart_weight()])")
	A.currentspeed = 1
	A.vehicle_m_delay = A.get_speed()
	var/moved = 0
	for (var/i = 1, i <= 3, i++)
		if (early_drive(A))
			moved++
	early_check(moved == 3 && C.hitched_to == A && C.loc == A.cart_hitch_turf(), "it drives three tiles and the cart follows behind ([moved])")
	early_check(belt_power_near(get_turf(E)) == 0, "on the move it drives no belt")
	A.moving = FALSE
	A.currentspeed = 0
	var/turned = A.do_matrix(A.dir, turn(A.dir, 90), "left")
	early_check(turned && C.hitched_to == A && C.loc == A.cart_hitch_turf(), "it turns and the cart swings round behind it")
	E.maxpower = 1
	early_check(!A.check_engine(), "a load beyond the engine's pull stalls it")
	E.maxpower = 15
	C.unhitch()
	E.on = FALSE
	early_check(!A.hitched_cart && !C.hitched_to, "the cart unhitches")
	// Taken apart and put back together by hand: no fuel tank is wanted.
	A.take_apart()
	var/rebuilt = A.assemble(A.dir)
	early_check(isnull(rebuilt) && A.engine == E && !E.fueltank && A.wheels.len == 4, "taken apart, it assembles again by hand without a fuel tank ([rebuilt])")
	early_check(works_vehicle_specs["Traction engine"] && !works_vehicle_specs["Traction engine"]["node"], "the automobile workshop builds the traction engine")

// ---- Gliders ----

/proc/early_glider_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			new /turf/sky/building(locate(x, y, 2))
	for (var/y = 1, y <= 58, y++)
		for (var/x = 3, x <= 5, x++)
			new /obj/covers/roads/modern/runway(locate(x, y, 1))

	var/obj/structure/vehicleparts/axis/aircraft/tug = build_light_plane(locate(2, 48, 1))
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = build_glider(locate(3, 53, 1))
	early_check(istype(G) && G.frames().len == 9 && !G.engine && G.wheels.len == 4 && istype(G.wheel, /obj/item/vehicleparts/wheel/modular/aircraft/glider), "the glider builds nine frames with skids and a glider control column, and no engine")
	if (!istype(G) || !istype(tug))
		return
	var/obj/structure/vehicleparts/frame/car/aircraft/nose = locate(/obj/structure/vehicleparts/frame/car/aircraft/nose/center/glider) in G.frames()
	early_check(nose && !nose.prop_state, "its nose has no propeller")
	G.moving = TRUE
	G.currentspeed = 2
	early_check(!G.check_engine() && !G.do_vehicle_check(), "on the ground it cannot move by itself")
	G.moving = FALSE
	G.currentspeed = 0
	early_check(!G.climb(null), "Climb on flat ground with no tow does not launch it")
	early_check(G.hitch_tow() && G.tow_in && G.tow_in.tug == tug, "a tow line hitches it behind the light plane")

	// Takeoff on tow.
	var/obj/structure/engine/internal/E = tug.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 200, safety = TRUE)
	E.on = TRUE
	tug.moving = TRUE
	tug.currentspeed = tug.speeds
	var/rolled = 0
	for (var/i = 1, i <= tug.takeoff_roll + 4 && !tug.airborne(), i++)
		if (!early_air_step(tug))
			break
		rolled++
	early_check(tug.airborne() && G.airborne() && G.aloft_on_surface() && tug.aloft_on_surface() && G.flight_z() == 1, "the tug takes off with the glider on its line and both fly up in the sky storey ([rolled] tiles, tug [tug.flight_state], glider [G.flight_state])")
	early_check(G.tow_in && G.altitude == tug.altitude, "the glider flies at the tug's height on the tow")
	var/glider_y = early_front_y(G)
	for (var/i = 1, i <= 3, i++)
		early_air_step(tug)
	G.towed_flight_tick()
	early_check(early_front_y(G) == glider_y - 3 && G.altitude == tug.altitude && !G.losing_lift(), "on the tow it follows the tug and keeps its height without stalling ([G.altitude])")
	early_check(!G.climb(null), "on the tow the tug sets its height")

	// Release and glide.
	early_check(G.release_tow(null) && !G.tow_in && !tug.tow_out && G.airborne(), "Release Tow Line lets it go in the air")
	early_check(G.moving && G.currentspeed == G.glide_gear && !G.losing_lift(), "free, it flies on at its gliding pace with no engine and no stall")
	early_check(!G.climb(null), "a free glider cannot climb")
	// The tug flies off out of the way.
	for (var/atom/movable/TC in tug.components.Copy())
		if (TC != tug)
			qdel(TC)
	qdel(tug)
	var/start_altitude = G.altitude
	for (var/i = 1, i <= G.glide_ratio * 2, i++)
		early_air_step(G)
	early_check(G.airborne() && G.altitude <= start_altitude - 2 && G.altitude >= start_altitude - 3, "it sinks a level for every [G.glide_ratio] tiles it glides ([start_altitude] to [G.altitude])")
	var/steps = 0
	while (G.airborne() && steps < 80)
		if (!early_air_step(G))
			break
		steps++
	early_check(!G.airborne() && G.flight_z() == 1 && !G.landing_gear_broken(), "gliding on, it comes down and lands on the runway ([steps] tiles)")
	for (var/atom/movable/GC in G.components.Copy())
		if (GC != G)
			qdel(GC)
	qdel(G)

	// The troop glider.
	var/obj/structure/vehicleparts/axis/aircraft/glider/troop/T = build_troop_glider(locate(22, 1, 1))
	var/seats = 0
	if (istype(T))
		for (var/obj/structure/vehicleparts/frame/F in T.frames())
			for (var/obj/structure/bed/chair/CH in F.loc)
				seats++
	early_check(istype(T) && T.frames().len == 18 && !T.engine && seats == 10, "the troop glider is 3 by 6 with a pilot and nine seats and no engine ([seats])")
	if (istype(T))
		for (var/atom/movable/C in T.components.Copy())
			if (C != T)
				qdel(C)
		qdel(T)

	// A winch launch behind a truck.
	var/obj/structure/vehicleparts/axis/truck = early_build(/obj/effects/premadevehicles/truck/daf, locate(11, 40, 1), 4)
	var/obj/structure/vehicleparts/axis/aircraft/glider/W = build_glider(locate(14, 46, 1))
	early_check(istype(truck) && istype(W) && W.hitch_tow() && W.tow_in.tug == truck, "a glider hitches behind a truck")
	if (istype(truck) && istype(W))
		early_check(W.climb(null) && W.takeoff_armed, "Climb lines it up for a tow launch")
		early_fuel(truck)
		truck.currentspeed = 3
		truck.vehicle_m_delay = truck.get_speed()
		var/pulled = 0
		for (var/i = 1, i <= W.takeoff_distance(FALSE) + 2 && W.runway_roll < W.takeoff_distance(FALSE), i++)
			if (early_drive(truck))
				pulled++
		early_check(W.runway_roll >= W.takeoff_distance(FALSE), "the truck pulls it [pulled] tiles at speed ([W.runway_roll] of [W.takeoff_distance(FALSE)])")
		// The tug can stop while the scheduled launch is still waiting for the tow step.
		var/datum/vehicle_tow/line = W.tow_in
		truck.currentspeed = 0
		early_check(!W.tow_launch(line) && !W.airborne() && W.tow_in == line && !W.runway_roll, "a queued glider launch aborts and keeps the tow when the tug brakes")
		if (!W.airborne())
			truck.currentspeed = 3
			early_check(!W.tow_launch(line) && W.tow_in == line, "restoring tow speed still needs a new takeoff roll")
			for (var/i = 1, i <= W.takeoff_distance(FALSE) + 2 && W.runway_roll < W.takeoff_distance(FALSE), i++)
				early_drive(truck)
			W.tow_launch(line)
		early_check(W.airborne() && !W.tow_in && W.altitude >= 6 && W.moving, "it lifts off the tow, the line drops away and it glides ([W.altitude])")
		for (var/atom/movable/C in W.components.Copy())
			if (C != W)
				qdel(C)
		qdel(W)

	// Off a hilltop.
	map.terrain_height_file = "probe"
	var/obj/structure/vehicleparts/axis/aircraft/glider/H = build_glider(locate(30, 40, 1))
	map.terrain_heights_cache = early_heights(list("40" = "5", "41" = "5", "42" = "5", "43" = "5"))
	early_check(H.standing_height() == 5 && H.drop_ahead(5), "on a hilltop the ground falls away ahead of it")
	early_check(H.climb(null) && H.airborne() && H.altitude == 6 && H.moving, "Climb pushes it off the hilltop into a glide ([H.altitude])")
	map.terrain_heights_cache = early_heights(list(), "0")
	var/obj/structure/vehicleparts/axis/aircraft/glider/flat = build_glider(locate(34, 10, 1))
	early_check(!flat.climb(null) && !flat.airborne(), "on flat ground it does not launch")
	map.terrain_height_file = null
	map.terrain_heights_cache = null

	early_check(aircraft_model_node("Glider") == "aviation_rocketry" && aircraft_model_node("Troop glider") == "aviation_rocketry" && aircraft_models()["Troop glider"] == /obj/structure/vehicleparts/axis/aircraft/glider/troop, "the hangar builds both gliders with Aviation & Rocketry")

/// Refueling consumes only compatible liquids and reports no fuel for water.
/proc/early_furnace_liquid_checks()
	var/turf/T = locate(19, 39, 1)
	var/obj/structure/heatsource/furnace = new(T)
	var/mob/living/early_vehicles_probe/user = new(T)
	var/obj/item/weapon/reagent_containers/glass/small_pot/clay/pot = new(user)
	user.a_intent = I_HELP
	var/start_fuel = furnace.fuel
	pot.reagents.add_reagent("water", 10)
	furnace.attackby(pot, user)
	early_check(furnace.fuel == start_fuel && pot.reagents.get_reagent_amount("water") == 10, "water-only pot keeps all 10 units and adds no furnace fuel")

	pot.reagents.clear_reagents()
	pot.reagents.add_reagent("water", 10)
	pot.reagents.add_reagent("olive_oil", 4)
	pot.reagents.add_reagent("fat_oil", 2)
	furnace.attackby(pot, user)
	early_check(furnace.fuel == start_fuel + 180 && pot.reagents.get_reagent_amount("water") == 10 && pot.reagents.total_volume == 10, "mixed pot credits both fuels and keeps all 10 units of water")
	furnace.attackby(pot, user)
	early_check(furnace.fuel == start_fuel + 180 && pot.reagents.get_reagent_amount("water") == 10, "a second interaction cannot reuse the fuel or consume the water")

/// A quick restart must leave only the current activation's flash sequence.
/proc/early_beacon_checks()
	var/turf/T = locate(16, 38, 1)
	var/obj/structure/emergency_lights/early_beacon_probe/beacon = new(T)
	var/mob/living/human/early_beacon_probe/driver = new(locate(15, 38, 1))
	var/mob/living/human/early_beacon_probe/passenger = new(locate(17, 38, 1))
	var/mob/living/human/early_beacon_probe/responder = new(locate(16, 39, 1))
	beacon.lastsoundcheck = world.realtime + 100
	beacon.attack_hand(driver)
	beacon.attack_hand(passenger)
	early_check(!beacon.on && !beacon.light_range, "switching off extinguishes the beacon immediately")
	beacon.attack_hand(responder)
	early_check(beacon.on && beacon.light_range == 7 && beacon.flash_colors.len == 2 && beacon.light_color == "#FF0000", "restarting the beacon emits its current color immediately")

	var/deadline = world.time + 30
	while (beacon.flash_times.len < 4 && world.time < deadline)
		sleep(1)
	var/has_two_flashes = beacon.flash_times.len >= 4
	var/first_interval = has_two_flashes ? beacon.flash_times[3] - beacon.flash_times[2] : -1
	var/second_interval = has_two_flashes ? beacon.flash_times[4] - beacon.flash_times[3] : -1
	early_check(has_two_flashes && beacon.flash_colors[3] == "#0000FF" && beacon.flash_colors[4] == "#FF0000" && first_interval >= 5 && second_interval >= 5, "beacon alternates once per five ticks after a quick restart (intervals [first_interval], [second_interval])")

	beacon.attack_hand(passenger)
	var/flash_count = beacon.flash_times.len
	sleep(8)
	early_check(!beacon.light_range && beacon.flash_times.len == flash_count, "stopping the beacon leaves no delayed flash")

/proc/early_run()
	try
		for (var/x = 11, x <= world.maxx, x++)
			for (var/y = 1, y <= world.maxy, y++)
				new /turf/floor/dirt(locate(x, y, 1))
		early_halftrack_checks()
		early_traction_checks()
		early_furnace_liquid_checks()
		early_glider_checks()
		early_beacon_checks()
	catch(var/exception/e)
		early_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = early_failures, "runtime_error" = early_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		// The cart hitch registers moved and destroyed listeners.
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		movementMachine = new
		map = new /obj/map_metadata/early_vehicles_probe
		early_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		early_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		early_run()
