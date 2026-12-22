// The early helicopter (Val, 2026-11-30): a two-seat machine of 1943, like
// the Sikorsky R-4 Hoverfly, from Powered Flight. It flies with the Huey's
// controls and instrument panel (helicopter.dm, helicopter_controls.dm), but
// it is small and weak: a 3 by 5 airframe in a 5x5 square, a piston aero
// engine burning gasoline, the pilot and one passenger side by side, and a
// slower climb. Art: tests/sprites/create_r4_helicopter.py.

#define R4_ROTOR_OFFSET (-64) // the 160x160 rotor sheet, centred on the mast tile

/obj/structure/vehicleparts/axis/aircraft/helicopter/r4
	name = "R-4 Hoverfly"
	desc = "The controls of an early two-seat helicopter."
	maxpower = 1200

// It climbs at most one level a step: its piston engine has little to spare.
/obj/structure/vehicleparts/axis/aircraft/helicopter/r4/aircraft_climb_rate()
	return min(1, ..())

// Every section draws its piece from r4_airframe.dmi: "r4_<column>_<row>"
// from outside and "..._floor" from inside.
/obj/structure/vehicleparts/frame/car/aircraft/r4
	name = "helicopter frame"
	desc = "A section of a small helicopter's steel-tube and fabric airframe."
	icon = 'icons/obj/vehicles/r4_airframe.dmi'
	hull_icon = 'icons/obj/vehicles/r4_airframe.dmi'
	icon_state = "r4_2_2_floor"
	hull_state = "r4_2_2"

/obj/structure/vehicleparts/frame/car/aircraft/r4/tail
	name = "helicopter tail boom"
	desc = "The slim tail boom of a small helicopter."
	noroof = TRUE

/obj/structure/vehicleparts/frame/car/aircraft/r4/nose/right
	hull_state = "r4_1_1"
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/r4/nose/center
	hull_state = "r4_2_1"
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/r4/nose/left
	hull_state = "r4_3_1"
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

// The cabin doors either side of the two seats.
/obj/structure/vehicleparts/frame/car/aircraft/r4/cockpit/right
	name = "cockpit"
	hull_state = "r4_1_2"
	w_right = list("c_windoweddoor",TRUE,TRUE,0,4,TRUE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/r4/cockpit/center
	name = "cockpit"
	hull_state = "r4_2_2"
/obj/structure/vehicleparts/frame/car/aircraft/r4/cockpit/left
	name = "cockpit"
	hull_state = "r4_3_2"
	w_left = list("c_windoweddoor",TRUE,TRUE,0,4,TRUE,FALSE)

/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/right
	name = "engine bay"
	hull_state = "r4_1_3"
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/left
	name = "engine bay"
	hull_state = "r4_3_3"
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

// The engine and tank under the rotor mast.
/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/mast
	name = "rotor mast"
	hull_state = "r4_2_3"
	engine_section = TRUE
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/mast/update_icon()
	..()
	var/spinning = FALSE
	for (var/obj/structure/engine/E in loc) // any storey: a vehicle's parts share its frame's tile
		if (E.on)
			spinning = TRUE
			break
	var/image/rotor = image(icon='icons/obj/vehicles/r4_rotor.dmi', icon_state=blade_part_condition() <= 0 ? "rotor_broken" : (spinning ? "rotor_spin" : "rotor"), layer=11.3)
	rotor.pixel_w = R4_ROTOR_OFFSET
	rotor.pixel_z = R4_ROTOR_OFFSET
	// The disc spans the whole cabin: clicks go through it to the seats and crew under it.
	rotor.mouse_opacity = 0
	overlays += rotor

/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/boom/right
	hull_state = "r4_1_4"
/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/boom/center
	hull_state = "r4_2_4"
/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/boom/left
	hull_state = "r4_3_4"
/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/fin/right
	hull_state = "r4_1_5"
/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/fin/center
	hull_state = "r4_2_5"
/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/fin/left
	hull_state = "r4_3_5"

/obj/structure/bed/chair/drivers/aircraft/helicopter/r4
	desc = "Where you fly the helicopter from. The pilot sits on the right, the passenger beside them."

// Built facing south from the bottom-left of a 5x5 square. Row 1 is the
// nose; the pilot sits front right with the passenger beside them, the
// engine and tank under the mast; wheels under the cabin and the engine bay.
/// Returns the cached part layout of the R4 helicopter.
/proc/aircraft_r4_layout()
	var/static/list/layout = helicopter_r4_layout_table()
	return layout

/// Returns the part layout table of the R4 helicopter.
/proc/helicopter_r4_layout_table()
	return list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/nose/right),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/nose/center),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/nose/left),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/cockpit/right, /obj/structure/bed/chair/drivers/aircraft/helicopter/r4, /obj/structure/vehicleparts/movement),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/cockpit/center),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/cockpit/left, /obj/structure/bed/chair/carseat/aircraft_cabin, /obj/structure/vehicleparts/movement),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/right, /obj/structure/vehicleparts/movement/reversed),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/mast, /obj/structure/engine/internal/gasoline/premade/v6/aircraft, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline),
	"3,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/aft/left, /obj/structure/vehicleparts/movement/reversed),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/boom/right),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/boom/center),
	"3,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/boom/left),
	"1,5" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/fin/right),
	"2,5" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/fin/center),
	"3,5" = list(/obj/structure/vehicleparts/frame/car/aircraft/r4/tail/fin/left),
	)

#undef R4_ROTOR_OFFSET
