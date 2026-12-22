// Large planes (aircraft_large.dm) and paratroops (aircraft_troops.dm): every
// size assembles by hand, the hangar's models hold together, turn and fly, and
// a stick jumps one to a tile. Runs on the x 11-20 strip.

// Lays a bare airframe of that size facing north by origin, with its parts.
/proc/aircraft_large_hand(turf/origin, span, length)
	var/wing = aircraft_large_wing_row(length)
	for (var/row in 1 to length)
		for (var/col in 1 to span)
			var/turf/T = locate(origin.x + col - 1, origin.y + length - row, origin.z)
			new /obj/structure/vehicleparts/frame/car/aircraft/section(T)
			if ((row == 1 || row == length) && (col == 1 || col == span))
				new /obj/structure/vehicleparts/movement(T)
			if (row == wing - 1 && (col in aircraft_large_engine_cols(span)))
				new /obj/structure/engine/internal/gasoline/premade/v6(T)
				new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline(T)
			if (row == 2 && col == (span + 1) / 2)
				var/obj/structure/bed/chair/drivers/aircraft/loose/D = new(T)
				D.dir = NORTH
	return new /obj/structure/vehicleparts/axis/aircraft/airframe(locate(origin.x + 2, origin.y, origin.z))

/proc/aircraft_large_checks()
	var/turf/origin = locate(11, 40, 1)
	// Engines and wreckage the checks before left on the strip.
	for (var/turf/T in block(locate(9, 36, 1), locate(20, 60, 1)))
		for (var/obj/O in T) // any storey: clears the fixture's tiles
			if (!istype(O, /obj/covers))
				qdel(O)
	for (var/span in list(7, 9))
		for (var/length in 6 to 9)
			if (!aircraft_airframe_size_ok(span, length))
				continue
			var/obj/structure/vehicleparts/axis/aircraft/A = aircraft_large_hand(origin, span, length)
			var/why = A.assemble(NORTH)
			var/list/frames = A.frames()
			var/bare = 0
			for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames)
				if (istype(F, /obj/structure/vehicleparts/frame/car/aircraft/section) || !(F.hull_state in icon_states('icons/obj/vehicles/lightplane.dmi')) || (!F.noroof && !("[F.hull_state]_floor" in icon_states('icons/obj/vehicles/lightplane.dmi'))))
					bare++
			aircraft_check(isnull(why) && frames.len == span * length && !bare, "large: [span] by [length] sections assemble by hand into drawn pieces ([why ? why : "ok"], [frames.len], [bare] undrawn)")
			aircraft_check(A.maxpower == aircraft_large_wing_load(span, length) && A.wing_engines().len == (span == 9 ? 3 : 1), "large: its wings bear [A.maxpower] and [A.wing_engines().len + 1] engines run")
			aircraft_aero_clear(A)

	for (var/model in list("Troop transport", "Medium bomber", "Heavy bomber", "Heavy transport"))
		var/obj/structure/vehicleparts/axis/aircraft/A = build_aircraft_model(model, origin)
		var/list/M = aircraft_large_model(model)
		aircraft_check(A && A.frames().len == M[1] * M[2] && A.flap_kit(), "large: the hangar builds the [lowertext(model)] with flaps")
		if (!A)
			continue
		var/bays = 0
		var/seats = 0
		for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.frames())
			if (F.bomb_bay_kit())
				bays++
				aircraft_check(F.takes_bay && !F.bomb_bay_blocked(), "large: a bay of the [lowertext(model)] is in open cabin floor")
			for (var/obj/structure/bed/chair/carseat/S in get_turf(F)) // any storey: the fixture's plane
				seats++
		aircraft_check(bays == length(M[4]) && seats == length(M[3]) && !!A.bombsight() == !!bays, "large: the [lowertext(model)] has [bays] bays and [seats] seats")
		aircraft_aero_fly(A, 12)
		var/load = A.aircraft_load(TRUE)
		var/list/W = A.vehicle_load_weights()
		aircraft_check(A.flight_power() && !A.gliding && A.stall_gear <= 3 && A.aero_pace_factor() <= 1.25, "large: the [lowertext(model)] flies (weight [W[1]], load [load], loading [A.wing_loading], stalls under [A.stall_gear], pace [A.aero_pace_factor()], glides [A.aero_glide_ratio()])")
		A.currentspeed = 0
		A.moving = FALSE
		var/count = A.frames().len
		var/turned = 0
		for (var/i in 1 to 4)
			var/was = A.dir
			var/new_dir = turn(was, 90)
			A.do_matrix(was, new_dir, "left")
			if (A.dir == new_dir && A.frames().len == count)
				turned++
		aircraft_check(turned == 4, "large: the [lowertext(model)] turns right round in one piece ([turned] of 4)")
		aircraft_aero_fly(A, 12)
		var/turf/before = get_turf(A)
		var/started = world.timeofday
		for (var/i in 1 to 4)
			aircraft_step(A)
		aircraft_check(A.airborne() && get_turf(A) != before && A.frames().len == count, "large: and flies on in one piece")
		world.log << "large: four steps of the [model] took [world.timeofday - started] ds"
		aircraft_aero_clear(A)

	// The stick.
	var/obj/structure/vehicleparts/axis/aircraft/T = build_aircraft_model("Troop transport", locate(11, 40, 1))
	var/list/stick = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/fuselage/F in T.frames())
		if (stick.len >= 4)
			break
		var/obj/structure/bed/chair/carseat/S = locate() in get_turf(F)
		if (!S)
			continue
		var/mob/living/human/H = aircraft_bailout_human(get_turf(S))
		stick += H
		if (stick.len < 4)
			H.equip_to_slot_or_del(new /obj/item/weapon/storage/backpack/paratrooper(H), slot_back)
	aircraft_check(istext(T.hook_up(stick[4])) && isnull(T.hook_up(stick[1])) && isnull(T.hook_up(stick[2])) && isnull(T.hook_up(stick[3])) && T.jumpers_ready() == 3, "troops: only those with a parachute hook up")
	aircraft_check(istext(T.set_jump_light(TRUE)), "troops: nobody jumps on the ground")
	aircraft_aero_fly(T, 12)
	T.add_transporting(FALSE)
	aircraft_check(isnull(T.set_jump_light(TRUE)), "troops: the light goes green in the air")
	var/list/out = list()
	for (var/i in 1 to 3)
		aircraft_step(T)
		for (var/mob/living/human/H in stick)
			if (!(H in out) && !T.flight_frame_under(H))
				out += H
		aircraft_check(out.len == i, "troops: [i] out after [i] tiles ([out.len])")
	aircraft_check(!T.jump_light && !T.static_line && T.flight_frame_under(stick[4]), "troops: the light goes out with the last and the rest stay aboard")
	for (var/mob/living/human/H in stick)
		qdel(H)
	aircraft_aero_clear(T)
