// The jet fighter (Val, 2026-11-30): the twin-engine plane's 5 by 4 airframe
// with a turbojet slung under each wing in place of the propellers (art:
// tests/sprites/create_jet_fighter.py), from Aviation & Rocketry. Facing north:
//
//   open        jet L       nose        jet R       open
//   wing tip L  nacelle L   cockpit     nacelle R   wing tip R
//   open        fuselage L  fuselage    fuselage R  open
//   tailplane L tail L      tail        tail R      tailplane R
//
// It seats the pilot alone. The turbojets burn diesel (the nearest thing in
// game to jet fuel, as the Huey's turboshaft does) and drink it fast; they
// need a longer roll to get off the ground, and in the air it flies faster
// than any propeller plane. The engines run together as the twin's do
// (aircraft_twin.dm). Only the hangar builds it.

#define JET_FLIGHT_PACE 0.6 // its airborne step interval, against a propeller plane's
#define JET_MIN_STEP 0.4 // the aircraft step's own floor (AIRCRAFT_TICK)

/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet
	name = "jet nacelle"
	desc = "A light metal airframe section with a turbojet's intake slung under the wing."
/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet/left
	hull_state = "jet_engine_left"
	prop_state = "jet_intake_left"
	prop_spin_state = "jet_burn_left"
/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet/right
	hull_state = "jet_engine_right"
	prop_state = "jet_intake_right"
	prop_spin_state = "jet_burn_right"

/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet
	name = "jet wing"
	desc = "A light metal wing section with a turbojet's exhaust nozzle at its back."
/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet
	var/exhaust_state = null // the nozzle's glow while the turbojet ahead runs
/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/left
	hull_state = "jet_nacelle_left"
	exhaust_state = "jet_exhaust_left"
/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/right
	hull_state = "jet_nacelle_right"
	exhaust_state = "jet_exhaust_right"

// The engine tile is the one ahead of the nozzle, along the plane's heading.
/// Returns TRUE when the turbojet engine ahead of the nacelle is on.
/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/proc/turbojet_running()
	var/turf/ahead = get_step(src, dir)
	if (!ahead)
		return FALSE
	for (var/obj/structure/engine/E in ahead) // any storey: a vehicle's parts share its frame's tile
		if (E.on)
			return TRUE
	return FALSE

/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/update_icon()
	..()
	if (exhaust_state && turbojet_running())
		overlays += image(icon=icon, icon_state=exhaust_state, layer=11.2, dir=dir)

// A turbojet starting or stopping redraws its own tile (engines.dm), and the
// nozzle behind it with it.
/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet/update_icon()
	..()
	var/turf/behind = get_step(src, turn(dir, 180))
	if (!behind)
		return
	for (var/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/N in behind)
		if (N.axis == axis)
			N.update_icon()

// An early axial-flow turbojet. Thirstier than an aero engine.
/obj/structure/engine/internal/diesel/premade/v6/turbojet
	name = "turbojet engine"
	desc = "An axial-flow jet engine: a compressor, a ring of combustion cans and a turbine. It burns diesel and plenty of it."
	fuelefficiency = 0.1

/obj/structure/vehicleparts/axis/aircraft/jet_fighter
	name = "jet fighter"
	desc = "The controls of a twin-jet fighter."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	maxpower = 1400
	takeoff_roll = 16
	rough_takeoff_roll = 32

/obj/structure/vehicleparts/axis/aircraft/jet_fighter/aircraft_step_delay()
	. = ..()
	if (airborne())
		. = max(JET_MIN_STEP, round(. * JET_FLIGHT_PACE, JET_MIN_STEP))

// Built facing south like every hangar plane, so "1,1" is the plane's right.
/// Returns the cached part layout of the jet fighter.
/proc/aircraft_jet_fighter_layout()
	var/static/list/layout = aircraft_jet_layout_table()
	return layout

/// Returns the part layout table of the jet fighter.
/proc/aircraft_jet_layout_table()
	return list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_open, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet/right, /obj/structure/engine/internal/diesel/premade/v6/turbojet, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueleddiesel),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/center/twin),
	"4,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet/left, /obj/structure/engine/internal/diesel/premade/v6/turbojet, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueleddiesel),
	"5,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_open, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/twin_tip/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/right),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/cockpit, /obj/structure/bed/chair/drivers/aircraft),
	"4,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle/jet/left),
	"5,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/twin_tip/left),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_open),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right),
	"3,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center),
	"4,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left),
	"5,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_open),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/right, /obj/structure/vehicleparts/movement/reversed),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_tail/right),
	"3,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/center),
	"4,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_tail/left),
	"5,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/twin_tailplane/left, /obj/structure/vehicleparts/movement/reversed),
	)

#undef JET_FLIGHT_PACE
#undef JET_MIN_STEP
