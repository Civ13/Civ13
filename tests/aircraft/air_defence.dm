// Air defence cases (code/modules/1713/machinery/modular_vehicles/aircraft/air_defence.dm),
// run by probe.dm after the bailout cases. Targets are bare axes put on the
// airborne list at the open-air level (z2) over the ground (z1), as in radar.dm.

/proc/air_defence_probe_human(turf/T)
	var/mob/living/human/H = aircraft_bailout_human(T)
	return H

/proc/aircraft_air_defence_checks()
	// Targets: one low and near, one high and far.
	var/obj/structure/vehicleparts/axis/aircraft/near = radar_probe_contact(5, 20)
	var/obj/structure/vehicleparts/axis/aircraft/far = radar_probe_contact(5, 50)
	far.flight_state = AIRCRAFT_CRUISE
	var/turf/ground = locate(5, 10, 1)
	var/list/found = aircraft_in_missile_range(ground, 14)
	aircraft_check((near in found) && found[near] == 10 && !(far in found), "a shoulder launcher reaches the aircraft 10 tiles off but not the one 40 off")
	found = aircraft_in_missile_range(ground, 40)
	aircraft_check((near in found) && (far in found) && found[1] == near, "a launcher emplacement reaches both, nearest first")
	aircraft_check(aircraft_ground_point(near, 1) == locate(5, 20, 1), "an aircraft's ground point lies straight below her")
	aircraft_check(!(near in aircraft_in_missile_range(ground, 40, near)), "an aircraft never targets herself")

	// Hits, misses and flares.
	near.warhead_hit(1, 0)
	near.airframe_damage = 0
	aircraft_check(air_missile_arrives(near, 100) == "hit" && near.airframe_damage == 100, "a missile that hits tears 100 into the airframe")
	near.airframe_damage = 0
	aircraft_check(air_missile_arrives(near, 0) == "miss" && near.airframe_damage == 0, "a missile that misses does nothing")
	near.flares_until = world.time + 100
	aircraft_check(air_missile_arrives(near, 3) == "flares" && near.airframe_damage == 0, "flares in the air draw a missile off")
	near.flares_until = 0

	// The shoulder launcher: empty until loaded, then fires once.
	var/mob/living/human/gunner = air_defence_probe_human(ground)
	var/obj/item/weapon/sam_launcher/L = new(ground)
	aircraft_check(L.fire_refusal(gunner) && L.icon_state == "sam_launcher_empty", "an empty launcher will not fire")
	var/obj/item/guided_missile/M = new(ground)
	gunner.put_in_active_hand(M)
	L.attackby(M, gunner)
	aircraft_check(L.loaded == M && L.icon_state == "sam_launcher", "a missile loads into the launcher")
	aircraft_check(L.fire_at(gunner, near, FALSE) == near && !L.loaded && L.icon_state == "sam_launcher_empty", "it fires at the aircraft in reach and is spent")
	var/obj/item/weapon/sam_launcher/loaded/L2 = new(ground)
	aircraft_check(!L2.fire_at(gunner, far, FALSE) && L2.loaded, "it will not fire at an aircraft out of reach")

	// The launcher emplacement needs a running radar station.
	var/obj/structure/sam_site/S = new(locate(8, 10, 1))
	aircraft_check(S.icon_state == "sam_site_empty" && findtext(S.fire_at(gunner, near), "rails are empty"), "an empty emplacement will not fire")
	var/obj/item/guided_missile/M2 = new(ground)
	gunner.put_in_active_hand(M2)
	S.attackby(M2, gunner)
	aircraft_check(S.missiles == 1 && S.icon_state == "sam_site_one", "a missile goes onto a rail")
	aircraft_check(findtext(S.fire_at(gunner, near), "radar"), "without a running radar station it cannot aim")
	var/obj/structure/radar_station/R = new(locate(9, 12, 1))
	R.switch_on(null)
	aircraft_check(R.on && S.site_radar() == R, "a running radar station nearby aims it")
	aircraft_check(isnull(S.fire_at(gunner, far)) && S.missiles == 0, "it fires at an aircraft 40 tiles off")

	// Stores on a real airframe, flares and the ejection seat.
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(12, 3, 1))
	var/obj/structure/vehicleparts/frame/car/aircraft/wing = locate(/obj/structure/vehicleparts/frame/car/aircraft/wing) in A.components
	var/obj/structure/vehicleparts/frame/car/aircraft/cockpit = A.canopy_frame()
	aircraft_check(wing && wing.is_hardpoint() && !cockpit.is_hardpoint(), "a wing is a hardpoint and the cockpit is not")
	var/mob/living/human/crew = air_defence_probe_human(get_turf(wing))
	var/obj/item/aircraft_rocket_pod/empty/P = new(get_turf(wing))
	var/obj/item/weapon/reagent_containers/glass/beaker/large/flask = new(get_turf(wing))
	flask.reagents.add_reagent("nitroglycerin", 10)
	P.attackby(flask, crew)
	aircraft_check(P.rockets == 5 && !flask.reagents.has_reagent("nitroglycerin"), "nitroglycerin charges the pod's rockets")
	crew.put_in_active_hand(P)
	aircraft_check(wing.fitting_attackby(P, crew) && P.loc == wing && (P in A.rocket_pods()), "a rocket pod hangs under the wing")
	var/obj/item/guided_missile/M3 = new(get_turf(wing))
	crew.put_in_active_hand(M3)
	aircraft_check(wing.fitting_attackby(M3, crew) && M3.loc != wing, "a hardpoint carries one store at a time")
	aircraft_check(findtext(A.fire_rockets(crew), "from the air"), "rockets are fired from the air")
	var/obj/item/weapon/aircraft_bomb/filled/B = new(get_turf(wing))
	aircraft_check(!(B in A.bombs()), "a bomb on the ground is not one of her stores")

	var/obj/item/flare_dispenser/D = new(get_turf(cockpit))
	crew.put_in_active_hand(D)
	aircraft_check(cockpit.fitting_attackby(D, crew) && A.flare_dispenser() == D, "a flare dispenser fits to any section")
	aircraft_check(findtext(A.release_flares(crew), "in the air"), "flares are released in the air")
	A.flight_state = AIRCRAFT_LOW
	aircraft_check(isnull(A.release_flares(crew)) && D.charges == 7 && A.flares_until > world.time, "released, the flares cover her for a few seconds")
	A.flight_state = AIRCRAFT_GROUND
	var/obj/item/flashlight/flare/F = new(get_turf(cockpit))
	crew.put_in_active_hand(F)
	aircraft_check(cockpit.fitting_attackby(F, crew) && D.charges == 8, "a road flare reloads the fitted dispenser")

	// The transponder (aircraft_transponder.dm): one per aircraft, in any section.
	aircraft_check(!A.transponder() && isnull(A.transponder_reply()), "a new plane has no transponder and tells a radar nothing")
	var/obj/item/aircraft_transponder/X = new(get_turf(cockpit))
	crew.put_in_active_hand(X)
	aircraft_check(wing.fitting_attackby(X, crew) && X.loc == wing && A.transponder() == X, "a transponder fits to any section")
	var/list/reply = A.transponder_reply()
	aircraft_check(reply && reply[1] == "light plane" && reply[2] == 0 && reply[3] == 0, "parked, it answers with her type, no height and no speed")
	var/obj/item/aircraft_transponder/X2 = new(get_turf(cockpit))
	crew.put_in_active_hand(X2)
	aircraft_check(cockpit.fitting_attackby(X2, crew) && X2.loc != cockpit && A.transponder() == X, "a second transponder will not fit")
	var/obj/structure/vehicleparts/axis/aircraft/airframe/hand_built = new(locate(1, 1, 1))
	aircraft_check(hand_built.transponder_type() == "light plane", "a hand-built plane reports the shape it was built in, not its controls")
	hand_built.loc = null
	qdel(hand_built)

	var/obj/item/ejection_seat/seat = new(get_turf(cockpit))
	crew.put_in_active_hand(seat)
	aircraft_check(cockpit.fitting_attackby(seat, crew) && seat.loc == cockpit, "an ejection seat fits to the cockpit")
	aircraft_check(cockpit.ejection_seat_fire(crew) && !(locate(/obj/item/ejection_seat) in cockpit), "it fires once and is spent")
	aircraft_check(aircraft_bailout_landing(crew, 18, TRUE) == "seat" && crew.getBruteLoss() == 0, "the seat's parachute lands its pilot softly")

	// Off the map at once: the fixture has no garbage collector to clear them.
	airborne_aircraft -= near
	airborne_aircraft -= far
	for (var/atom/movable/AM in list(near, far, S, R, L, L2, gunner, crew, B, flask, X2))
		AM.loc = null
		qdel(AM)
