// Aircraft weight (aircraft_load.dm): the load sets the takeoff roll, climb
// rate, flight fuel and cruise pace, and the hangar splits its models across
// Powered Flight and Aviation & Rocketry. Runs on the clean taxi patch
// (x 11-20, y 1-28) after the taxi cases and removes everything it builds.

// Probe-only: lets the check stand in a lighter airframe material.
/obj/structure/vehicleparts/frame/car/aircraft
	var/probe_airframe_weight = null

/obj/structure/vehicleparts/frame/car/aircraft/airframe_weight()
	return isnull(probe_airframe_weight) ? ..() : probe_airframe_weight

// Loads A with heavy crates of cargo until its load ratio passes ratio.
/proc/aircraft_weight_load(obj/structure/vehicleparts/axis/aircraft/A, ratio, list/cargo)
	var/list/F = A.frames()
	for (var/i = 1, i <= 200 && A.aircraft_load(TRUE) <= ratio, i++)
		var/obj/structure/vehicleparts/frame/FR = F[(i % F.len) + 1]
		var/obj/item/I = new /obj/item(get_turf(FR))
		I.w_class = 5
		cargo += I
	return A.aircraft_load(TRUE)

/proc/aircraft_weight_unload(list/cargo)
	for (var/obj/item/I in cargo)
		qdel(I)
	cargo.Cut()

/proc/aircraft_weight_checks()
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(11, 15, 1))
	if (!istype(A))
		aircraft_check(FALSE, "the weight probe's light plane builds")
		return
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 200, safety = TRUE)
	E.on = TRUE
	var/list/cargo = list()

	// A normal load flies exactly as before.
	var/normal = A.aircraft_load(TRUE)
	aircraft_check(abs(normal - 1) < 0.01 && A.takeoff_distance(TRUE) == A.takeoff_roll && A.takeoff_distance(FALSE) == A.rough_takeoff_roll && A.aircraft_climb_rate() == 2 && !A.load_description(), "an empty light plane keeps its 8 / 16 tile roll and climbs two levels a tile (load [normal])")
	// Flight burns by the tile: compare what a tile flown costs.
	A.flight_state = AIRCRAFT_LOW
	var/normal_burn = A.burn_flight_fuel() * A.aircraft_step_delay() / 10
	A.flight_state = AIRCRAFT_GROUND

	// Step pace: the ladder's car row on the ground, three quarters of it in
	// low flight and half of it at cruise.
	A.currentspeed = A.speeds
	A.vehicle_m_delay = A.get_speed()
	var/ground_delay = A.aircraft_step_delay()
	A.flight_state = AIRCRAFT_LOW
	var/low_delay = A.aircraft_step_delay()
	A.flight_state = AIRCRAFT_CRUISE
	var/cruise_delay = A.aircraft_step_delay()
	A.flight_state = AIRCRAFT_GROUND
	aircraft_check(abs(ground_delay - 1.6) < 0.01 && abs(low_delay - 1.2) < 0.01 && abs(cruise_delay - 0.8) < 0.01, "full throttle taxis at the ladder's car pace and cruises twice as fast ([ground_delay] / [low_delay] / [cruise_delay] tenths a tile)")
	A.currentspeed = 2
	A.vehicle_m_delay = A.get_speed()
	A.flight_state = AIRCRAFT_LOW
	aircraft_check(abs(A.aircraft_step_delay() - 4.4) < 0.01, "a slow gear in low flight takes three quarters of its road time ([A.aircraft_step_delay()])")
	A.flight_state = AIRCRAFT_GROUND
	A.currentspeed = 0

	// Loaded down: a longer roll, a slow climb, more fuel and a slower cruise.
	var/heavy = aircraft_weight_load(A, 1.3, cargo)
	aircraft_check(heavy > 1.3 && A.takeoff_distance(TRUE) > A.takeoff_roll && A.takeoff_distance(FALSE) > A.rough_takeoff_roll && A.aircraft_climb_rate() == 1, "a heavily loaded plane needs a longer roll ([A.takeoff_distance(TRUE)] / [A.takeoff_distance(FALSE)]) and climbs one level a tile (load [heavy])")
	A.flight_state = AIRCRAFT_LOW
	var/heavy_burn = A.burn_flight_fuel() * A.aircraft_step_delay() / 10
	A.currentspeed = A.speeds
	A.vehicle_m_delay = A.get_speed()
	A.flight_state = AIRCRAFT_CRUISE
	var/heavy_cruise = A.aircraft_step_delay()
	A.flight_state = AIRCRAFT_GROUND
	A.currentspeed = 0
	aircraft_check(normal_burn > 0 && heavy_burn > normal_burn && heavy_cruise > cruise_delay, "it burns more fuel in the air ([normal_burn] -> [heavy_burn]) and cruises a tick slower ([heavy_cruise])")
	A.takeoff_armed = TRUE
	A.currentspeed = 1
	aircraft_check(findtext(A.load_description(), "heavily loaded") && findtext(A.takeoff_hint(), "after [A.takeoff_distance(TRUE)] tiles of runway or [A.takeoff_distance(FALSE)] tiles of open ground"), "examine and the takeoff hint give the loaded roll")
	A.takeoff_armed = FALSE
	A.currentspeed = 0

	// Overloaded: the wheels never leave the ground.
	var/over = aircraft_weight_load(A, 1.8, cargo)
	aircraft_check(over > 1.8 && A.too_heavy_to_fly() && !A.try_takeoff() && !A.airborne() && A.runway_roll == 0 && findtext(A.load_description(), "too heavy"), "an overloaded plane refuses to lift off (load [over])")
	aircraft_weight_unload(cargo)
	aircraft_check(abs(A.aircraft_load(TRUE) - 1) < 0.01 && !A.too_heavy_to_fly(), "unloading the cargo brings it back to a normal load")

	aircraft_balance_checks(A, cargo)

	// A lighter airframe material lifts off sooner and climbs faster.
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.frames())
		F.probe_airframe_weight = 0
	var/light = A.aircraft_load(TRUE)
	aircraft_check(light <= 0.85 && A.takeoff_distance(TRUE) < A.takeoff_roll && A.takeoff_distance(FALSE) < A.rough_takeoff_roll && A.aircraft_climb_rate() == 3 && findtext(A.load_description(), "light"), "a lighter airframe needs a shorter roll ([A.takeoff_distance(TRUE)] / [A.takeoff_distance(FALSE)]) and climbs three levels a tile (load [light])")
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.frames())
		F.probe_airframe_weight = null

	// The hangar's models are split across two research nodes.
	if (!research_nodes.len)
		build_research_tree()
	var/obj/structure/car_workshop/hangar/hangar = new(locate(14, 2, 1))
	aircraft_check(aircraft_model_node("Light plane") == "powered_flight" && aircraft_model_node("Trainer") == "powered_flight" && aircraft_model_node("Cabin plane") == "aviation_rocketry" && aircraft_model_node("Cargo plane") == "aviation_rocketry" && aircraft_model_node("Twin-engine plane") == "aviation_rocketry", "Powered Flight builds the trainer and light plane; Aviation & Rocketry builds the cabin, cargo and twin-engine planes")
	var/list/early = hangar.model_missing_research(null, "Light plane")
	var/list/late = hangar.model_missing_research(null, "Twin-engine plane")
	aircraft_check(!early.len && late.len == 1 && late[1] == "Aviation & Rocketry", "without Aviation & Rocketry the twin-engine plane is held back ([english_list(late)])")
	var/list/options = hangar.project_options()
	aircraft_check(("Start a Twin-engine plane piece by piece" in options) && ("Start a Light plane piece by piece" in options), "the full model list is unchanged when no builder is named")
	aircraft_fresh_roll_check(A)
	aircraft_section_loss_checks(A)

	for (var/atom/movable/part in A.components.Copy())
		if (part != A)
			qdel(part)
	for (var/turf/T in block(locate(11, 1, 1), locate(20, 28, 1)))
		for (var/atom/movable/M in T)
			if (!istype(M, /atom/movable/lighting_overlay))
				qdel(M)
	qdel(A)
	qdel(hangar)

/proc/aircraft_fresh_roll_check(obj/structure/vehicleparts/axis/aircraft/A)
	A.aircraft_load(TRUE)
	var/light_roll = A.takeoff_distance(FALSE)
	var/list/cargo = list()
	var/heavy_load = aircraft_weight_load(A, 1.3, cargo)
	var/heavy_roll = A.takeoff_distance(FALSE)
	var/packing = cargo.len
	aircraft_weight_unload(cargo)
	A.aircraft_load(TRUE)
	var/list/frames = A.frames()
	for (var/i in 1 to packing)
		var/obj/structure/vehicleparts/frame/F = frames[(i % frames.len) + 1]
		var/obj/item/I = new /obj/item(get_turf(F))
		I.w_class = 5
		cargo += I
	aircraft_check(heavy_load > 1.3 && heavy_load < 1.8 && heavy_roll > light_roll && A.takeoff_distance(FALSE) == light_roll && !A.on_runway(), "cargo extends the fresh takeoff distance while the cache still holds the light roll")

	A.takeoff_armed = TRUE
	A.currentspeed = A.speeds
	A.runway_roll = light_roll - 1
	A.after_aircraft_move()
	var/kept_rolling = !A.airborne() && A.runway_roll == light_roll
	aircraft_check(kept_rolling, "the plane keeps rolling when the cached light roll has ended but the fresh loaded roll has not")
	if (kept_rolling)
		A.runway_roll = heavy_roll - 1
		A.after_aircraft_move()
		aircraft_check(A.airborne(), "the loaded plane lifts off at the freshly measured takeoff distance")
	aircraft_weight_unload(cargo)

// Probe-only: lets the check stand in a longer plane's balance.
/obj/structure/vehicleparts/axis/aircraft
	var/probe_balance_pitch = null

/obj/structure/vehicleparts/axis/aircraft/weigh_balance()
	..()
	if (!isnull(probe_balance_pitch))
		balance_pitch = probe_balance_pitch

// Piles cargo on frame F until the plane's balance passes test, up to a cap.
/proc/aircraft_balance_pile(obj/structure/vehicleparts/axis/aircraft/A, obj/structure/vehicleparts/frame/F, list/cargo, side = FALSE, past = 1.5)
	for (var/i = 1, i <= 400, i++)
		A.aircraft_load(TRUE)
		if ((side ? abs(A.balance_side) : abs(A.balance_pitch)) > past)
			break
		var/obj/item/I = new /obj/item(get_turf(F))
		I.w_class = 5
		cargo += I

// Balance (aircraft_balance.dm): weight far off the wings lengthens the roll
// and, past three rows, keeps the plane on the ground.
/proc/aircraft_balance_checks(obj/structure/vehicleparts/axis/aircraft/A, list/cargo)
	var/turf/O = get_turf(A)
	var/obj/structure/vehicleparts/frame/nose
	var/obj/structure/vehicleparts/frame/side_wing
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		var/a = A.along_of(get_turf(F), O)
		if (!nose || a > A.along_of(get_turf(nose), O))
			nose = F
		if (istype(F, /obj/structure/vehicleparts/frame/car/aircraft/wing) && (!side_wing || abs(A.across_of(get_turf(F), O)) > abs(A.across_of(get_turf(side_wing), O))))
			side_wing = F
	A.aircraft_load(TRUE)
	var/level_roll = A.takeoff_distance(TRUE)
	aircraft_check(abs(A.balance_pitch) <= 1 && abs(A.balance_side) <= 0.25 && A.balance_roll_factor() == 1 && !A.balance_words(), "an empty light plane sits balanced on its wings (pitch [A.balance_pitch], side [A.balance_side])")

	var/empty_pitch = A.balance_pitch
	aircraft_balance_pile(A, nose, cargo, past = 1.5)
	aircraft_check(A.balance_pitch > empty_pitch + 0.5 && A.takeoff_distance(TRUE) > level_roll, "cargo in the nose moves its weight forward (pitch [empty_pitch] -> [A.balance_pitch])")
	aircraft_weight_unload(cargo)

	// A light plane is too short to put its weight rows off its wings, so a
	// longer plane's balance stands in for the rest.
	A.probe_balance_pitch = 2
	A.aircraft_load(TRUE)
	aircraft_check(A.balance_roll_factor() == 1.5 && A.takeoff_distance(TRUE) > level_roll && !A.balance_takeoff_refusal() && findtext(A.load_description(), "nose-heavy"), "two rows nose-heavy lengthens the roll by half ([level_roll] -> [A.takeoff_distance(TRUE)] tiles)")
	A.probe_balance_pitch = -4
	A.takeoff_armed = TRUE
	A.currentspeed = A.speeds
	var/took_off = A.try_takeoff()
	A.takeoff_armed = FALSE
	A.currentspeed = 0
	aircraft_check(!took_off && !A.airborne() && A.runway_roll == 0 && findtext(A.balance_takeoff_refusal(), "tail-heavy") && findtext(A.load_description(), "tail-heavy"), "four rows tail-heavy keeps it on the ground")
	A.probe_balance_pitch = null

	if (side_wing && A.across_of(get_turf(side_wing), O) != A.across_of(get_turf(A), O))
		aircraft_balance_pile(A, side_wing, cargo, side = TRUE, past = 0.4)
		aircraft_check(abs(A.balance_side) > 0.25 && A.takeoff_distance(TRUE) > level_roll && findtext(A.load_description(), "wing"), "cargo on one wing makes it wing-heavy and lengthens the roll (side [A.balance_side], [A.takeoff_distance(TRUE)] tiles)")
		aircraft_weight_unload(cargo)
	A.aircraft_load(TRUE)
	aircraft_check(A.balance_roll_factor() == 1 && A.takeoff_distance(TRUE) == level_roll, "unloading it brings back the level roll")

// Wrecks (vehicle_wrecks.dm): a plane that loses a wing or its tail in the
// air comes down; losing a fuselage section does not by itself.
/proc/aircraft_section_loss_checks(obj/structure/vehicleparts/axis/aircraft/A)
	var/obj/structure/vehicleparts/frame/car/aircraft/wing
	var/obj/structure/vehicleparts/frame/car/aircraft/body
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.frames())
		if (!wing && F.airframe_group() == "wings")
			wing = F
		if (!body && F.airframe_group() == "fuselage")
			body = F
	aircraft_check(!A.can_split(), "an aircraft never splits into wrecks")
	A.frame_lost(wing)
	aircraft_check(!A.airborne(), "losing a wing on the ground does nothing more")
	A.set_flight_state(AIRCRAFT_LOW)
	A.frame_lost(body)
	aircraft_check(A.airborne(), "losing a fuselage section in the air does not bring it down by itself")
	A.frame_lost(wing)
	aircraft_check(!A.airborne() && A.currentspeed == 0, "losing a wing in the air brings the plane down")
