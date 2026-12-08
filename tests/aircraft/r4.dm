// Early helicopter cases (helicopter_r4.dm), run by probe.dm right after the
// Huey cases. They use the same east strip (x 11-20) with open air laid over
// it, and put the plain turfs back afterwards.

/proc/aircraft_r4_checks()
	for (var/x = 11, x <= 20, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf/sky/building(locate(x, y, 2))

	aircraft_check(aircraft_model_node("Early helicopter") == "aviation_rocketry" && aircraft_model_size("Early helicopter") == 5 && aircraft_model_width("Early helicopter") == 3, "Aviation & Rocketry builds the early helicopter in a 5x5 square")
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/r4/A = build_aircraft_model("Early helicopter", locate(12, 40, 1))
	aircraft_check(istype(A) && A.frames().len == 15, "the early helicopter builds fifteen frames")
	if (!istype(A))
		return
	var/seats = 0
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/structure/bed/chair/seat in F.loc)
			seats++
	aircraft_check(seats == 2 && A.wheels.len == 4 && istype(A.engine, /obj/structure/engine/internal/gasoline/premade/v6/aircraft) && A.engine.fueltank, "two seats side by side, four wheels and a gasoline aero engine with its tank ([seats] seats, [A.wheels.len] wheels)")
	var/art_ok = TRUE
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.components)
		if (F.icon != 'icons/obj/vehicles/r4_airframe.dmi' || !findtext(F.hull_state, "r4_"))
			art_ok = FALSE
	aircraft_check(art_ok, "every section draws its piece of the early helicopter")
	var/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/mast/mast = locate() in A.components
	aircraft_check(mast && (A.engine in mast.loc), "the engine sits under the rotor mast")

	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	var/mob/living/aircraft_probe/M = new(locate(13, 42, 1))
	aircraft_check(huey_lift(A, M) && A.airborne() && huey_frames_z(A, 2), "it spools up and lifts straight off")
	var/spinning = FALSE
	for (var/O in mast.overlays)
		var/image/I = O
		if (I.icon == 'icons/obj/vehicles/r4_rotor.dmi' && I.icon_state == "rotor_spin" && !I.mouse_opacity)
			spinning = TRUE
	aircraft_check(spinning, "its own rotor turns over the mast and lets clicks through to the cabin")
	aircraft_check(A.aircraft_climb_rate() <= 1, "its piston engine climbs one level a step at most")
	A.set_collective(HELICOPTER_COLLECTIVE_MAX)
	aircraft_check(A.rotor_droops(), "at full collective its rotor droops")
	A.set_collective(0)

	var/list/leftovers = list(A, M) | A.components | A.wheels
	for (var/z = 1, z <= 2, z++)
		for (var/turf/T in block(locate(11, 30, z), locate(20, 56, z)))
			for (var/atom/movable/AM in T)
				leftovers |= AM
	airborne_aircraft -= A
	for (var/atom/movable/AM in leftovers)
		AM.loc = null
		qdel(AM)
	for (var/x = 11, x <= 20, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf(locate(x, y, 2))
	aircraft_check(!airborne_aircraft.len, "no helicopter is left airborne for the plane cases")
