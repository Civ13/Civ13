// Modular aircraft, phase 1: the runway, the airframe, the pilot's controls and
// an admin-spawned light plane.

/obj/covers/roads/modern/runway
	name = "runway"
	desc = "A long, flat strip of tarmac that aircraft take off from and land on."

/obj/structure/vehicleparts/frame/car/aircraft
	name = "aircraft frame"
	desc = "A light metal airframe section."
	// Every airframe section draws its own piece of the plane from this sheet:
	// hull_state is what the plane looks like from outside (the roof image,
	// hidden from those aboard) and "[hull_state]_floor" is the deck seen from
	// inside. The sheet's silhouettes also give the plane its shadow shape.
	icon = 'icons/obj/vehicles/lightplane.dmi'
	icon_state = "fuselage_center_floor"
	var/hull_state = "fuselage_center"
	// The propeller drawn over this section, stopped and turning while an
	// engine on its tile runs, or null.
	var/prop_state = null
	var/prop_spin_state = null
	// The sheet the sections draw from: the light plane's, or a helicopter's (helicopter.dm).
	var/hull_icon = 'icons/obj/vehicles/lightplane.dmi'
	// A hit on an engine section can stop the engine (aircraft_damage.dm).
	var/engine_section = FALSE

/obj/structure/vehicleparts/frame/car/aircraft/update_icon()
	overlays.Cut()
	if (!axis)
		dir = 1
	icon = hull_icon
	if (noroof)
		// A wing is the same from inside and out.
		icon_state = hull_state
		roof = image(icon=icon, loc=src, icon_state="", layer=1)
	else
		icon_state = "[hull_state]_floor"
		roof = image(icon=icon, loc=src, icon_state=hull_state, layer=11, dir=dir)
		if (override_color)
			roof.color = override_color
		else if (axis && axis.color)
			roof.color = axis.color
	if (prop_state)
		var/spinning = FALSE
		for (var/obj/structure/engine/E in loc) // any storey: a vehicle's parts share its frame's tile
			if (E.on)
				spinning = TRUE
				break
		// Broken blades are drawn stopped and splintered (aircraft_maintenance.dm).
		var/image/broken = broken_blades_image()
		overlays += broken ? broken : image(icon=icon, icon_state=spinning ? prop_spin_state : prop_state, layer=11.2, dir=dir)
	// Worn or torn skin and a cracked canopy (aircraft_maintenance.dm).
	add_airframe_overlays()

/obj/structure/vehicleparts/frame/car/aircraft/nose
	engine_section = TRUE
/obj/structure/vehicleparts/frame/car/aircraft/nose/right
	hull_state = "nose_right"
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/nose/center
	hull_state = "nose_center"
	prop_state = "prop"
	prop_spin_state = "prop_spin"
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/nose/left
	hull_state = "nose_left"
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/aircraft/wing
	name = "aircraft wing"
	desc = "A light metal wing."
	noroof = TRUE
/obj/structure/vehicleparts/frame/car/aircraft/wing/right
	hull_state = "wing_right"
/obj/structure/vehicleparts/frame/car/aircraft/wing/left
	hull_state = "wing_left"
/obj/structure/vehicleparts/frame/car/aircraft/cockpit
	name = "cockpit"
	hull_state = "cockpit"

/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right
	hull_state = "fuselage_right"
	w_right = list("c_windoweddoor",TRUE,TRUE,0,4,TRUE,TRUE)
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center
	hull_state = "fuselage_center"
/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left
	hull_state = "fuselage_left"
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/aircraft/tail/right
	hull_state = "tail_right"
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/tail/center
	hull_state = "tail_center"
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/aircraft/tail/left
	hull_state = "tail_left"
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/bed/chair/drivers/aircraft
	name = "pilot's seat"
	desc = "Where you fly the aircraft from."
	icon_state = "carseat_driver_left"
	anchored = TRUE

/obj/structure/bed/chair/drivers/aircraft/New()
	..()
	if (wheel)
		qdel(wheel)
	SET_LAZY(wheel, new /obj/item/vehicleparts/wheel/modular/aircraft(src))
	wheel.drivingchair = src

// Throttle and steering work like a car's wheel; Climb and Descend change height.
/obj/item/vehicleparts/wheel/modular/aircraft
	name = "control column"
	desc = "Use it to throttle up, right-click it to throttle down, steer with the arrow keys. On the ground the plane taxis like a car in any gear. Climb and Descend change height: take off by rolling forward at full throttle along 8 tiles of runway, or press Climb on the ground to line up and roll 16 tiles of open ground; land by descending at low speed: smoothly over a runway or flat open ground, roughly over a gentle slope or loose rock."

/// Returns the aircraft the user is flying through this control, or null if they lack the vehicle key or are not holding it.
/obj/item/vehicleparts/wheel/modular/aircraft/proc/flown_aircraft(mob/user)
	var/obj/structure/vehicleparts/axis/aircraft/A = control && control.axis
	if (!istype(A) || loc != user)
		return null
	if (!A.key_access(user))
		to_chat(user, SPAN_WARNING("A matching vehicle key is required."))
		return null
	return A

/obj/item/vehicleparts/wheel/modular/aircraft/verb/climb_verb()
	set name = "Climb"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (A)
		A.climb(usr)

/obj/item/vehicleparts/wheel/modular/aircraft/verb/descend_verb()
	set name = "Descend"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (A)
		A.descend(usr)

/obj/item/vehicleparts/wheel/modular/aircraft/examine(mob/user, distance)
	. = ..()
	var/obj/structure/vehicleparts/axis/aircraft/A = control && control.axis
	if (istype(A))
		switch (A.flight_state)
			if (AIRCRAFT_GROUND)
				to_chat(user, "The aircraft is on the ground.")
			if (AIRCRAFT_LOW)
				to_chat(user, "The aircraft is in low flight at height [A.altitude], [A.clearance()] above the ground, heading for height [A.target_altitude].")
			if (AIRCRAFT_CRUISE)
				to_chat(user, "The aircraft is at cruising height [A.altitude], above the hilltops, heading for height [A.target_altitude].")

// The car V6's power with an aero engine's thrift: on the car figures a full
// small tank lasted under twenty seconds in the air.
/obj/structure/engine/internal/gasoline/premade/v6/aircraft
	name = "aero engine"
	fuelefficiency = 0.05

/obj/structure/vehicleparts/axis/aircraft/light_plane
	name = "light plane"
	desc = "The controls of a single-engine light plane."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"

// A 3-wide, 4-long light plane, built facing south from the bottom-left of a
// 4x4 square. Row 1 is the nose.
var/global/list/aircraft_light_plane_layout = aircraft_light_plane_layout_table()
/// Returns the part layout table of the light plane.
/proc/aircraft_light_plane_layout_table()
	return list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/right, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/center, /obj/structure/engine/internal/gasoline/premade/v6/aircraft, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/left, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/cockpit, /obj/structure/bed/chair/drivers/aircraft),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/left),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center, /obj/structure/bed/chair/carseat),
	"3,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/right, /obj/structure/vehicleparts/movement/reversed),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/center),
	"3,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/left, /obj/structure/vehicleparts/movement/reversed),
	)

// Builds an aircraft in one call. origin is the bottom-left turf of the
// size x size turning square; the body sits against its east edge, so the
// front-left corner (south-east) anchors the turning matrix like a car's.
/// Builds an aircraft of axis_type from the part layout at origin. Returns the aircraft, or null.
/proc/build_aircraft(turf/origin, axis_type, list/layout, width, size)
	if (!origin || !axis_type || !layout)
		return null
	var/obj/structure/vehicleparts/axis/aircraft/A = new axis_type()
	A.dir = SOUTH
	A.new_number()
	var/list/parts = list()
	var/obj/structure/bed/chair/drivers/D
	for (var/coords in layout)
		var/list/C = splittext(coords, ",")
		var/turf/T = locate(origin.x + size - width + text2num(C[1]) - 1, origin.y + text2num(C[2]) - 1, origin.z)
		if (!T)
			for (var/obj/O in parts)
				qdel(O)
			qdel(A)
			return null
		for (var/partpath in layout[coords])
			var/obj/O = new partpath(T)
			parts += O
			O.dir = SOUTH
			O.anchored = TRUE
			if (istype(O, /obj/structure/vehicleparts/frame))
				var/obj/structure/vehicleparts/frame/F = O
				SET_LAZY_ON(F, axis, A)
				A.components += F
			if (istype(O, /obj/structure/engine/internal))
				var/obj/structure/engine/internal/E = O
				// The first engine is the pilot's; any others run with it.
				if (!A.engine)
					SET_LAZY_ON(A, engine, E)
				SET_LAZY_ON(E, key_axis, A)
				E.engineclass = "carengine"
				E.icon = 'icons/obj/vehicles/vehicleparts.dmi'
			if (istype(O, /obj/structure/bed/chair/drivers))
				D = O
	A.check_corners()
	A.loc = A.corners[2]
	SET_LAZY_ON(D, axis, A)
	SET_LAZY_ON(A, wheel, D.wheel)
	SET_LAZY_ON(A.wheel, control, locate(/obj/structure/vehicleparts/frame) in D.loc)
	A.link_fuel_tanks()
	for (var/obj/structure/vehicleparts/movement/W in parts)
		var/obj/structure/vehicleparts/frame/F = locate() in W.loc
		A.mount_wheel(W, F)
	for (var/dx = 0, dx < size, dx++)
		for (var/dy = 0, dy < size, dy++)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if (T && !(locate(/obj/structure/vehicleparts/frame) in T))
				var/obj/effect/pseudovehicle/P = new(T)
				SET_LAZY_ON(P, link, A)
				P.dir = SOUTH
				A.components += P
	A.check_matrix()
	// Know what is aboard before the first move looks ahead over the hull.
	A.add_transporting(FALSE)
	for (var/obj/O in parts)
		O.update_icon()
	return A

// Planes take their wheels on the four corner sections, as cars do.
/// Mounts the movement part W onto frame F by simulating a mouse drag.
/obj/structure/vehicleparts/axis/aircraft/proc/mount_wheel(obj/structure/vehicleparts/movement/W, obj/structure/vehicleparts/frame/F)
	W.MouseDrop(F)

/// Builds a light plane at origin and returns it.
/proc/build_light_plane(turf/origin)
	return build_aircraft(origin, /obj/structure/vehicleparts/axis/aircraft/light_plane, aircraft_light_plane_layout, 3, 4)

// The four-seat cabin plane: the light plane's airframe with the whole
// fuselage row fitted out as a cabin (the pilot plus three passengers). It
// keeps the 4x4 footprint, so it fits hangar bays and carrier elevators, but
// the extra weight needs a longer takeoff roll.
/obj/structure/vehicleparts/axis/aircraft/cabin_plane
	name = "cabin plane"
	desc = "The controls of a four-seat single-engine cabin plane."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	takeoff_roll = 10
	rough_takeoff_roll = 20

/obj/structure/bed/chair/carseat/aircraft_cabin
	name = "cabin seat"
	anchored = TRUE

var/global/list/aircraft_cabin_plane_layout = aircraft_cabin_plane_layout_table()
/// Returns the part layout table of the cabin plane.
/proc/aircraft_cabin_plane_layout_table()
	return list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/right, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/center, /obj/structure/engine/internal/gasoline/premade/v6/aircraft, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/left, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/cockpit, /obj/structure/bed/chair/drivers/aircraft),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/left),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right, /obj/structure/bed/chair/carseat/aircraft_cabin),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center, /obj/structure/bed/chair/carseat/aircraft_cabin),
	"3,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left, /obj/structure/bed/chair/carseat/aircraft_cabin),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/right, /obj/structure/vehicleparts/movement/reversed),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/center),
	"3,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/left, /obj/structure/vehicleparts/movement/reversed),
	)

/// Builds a cabin plane at origin and returns it.
/proc/build_cabin_plane(turf/origin)
	return build_aircraft(origin, /obj/structure/vehicleparts/axis/aircraft/cabin_plane, aircraft_cabin_plane_layout, 3, 4)

// The two-seat trainer: the light plane without its fuselage row, a nose,
// the wings and cockpit and a tail with the instructor's seat. Its 3x3
// turning square is the smallest plane; it is cheap and lifts off soonest.
/obj/structure/vehicleparts/axis/aircraft/trainer
	name = "trainer"
	desc = "The controls of a short two-seat trainer."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	takeoff_roll = 6
	rough_takeoff_roll = 12

var/global/list/aircraft_trainer_layout = aircraft_trainer_layout_table()
/// Returns the part layout table of the trainer.
/proc/aircraft_trainer_layout_table()
	return list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/right, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/center, /obj/structure/engine/internal/gasoline/premade/v6/aircraft, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/left, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/cockpit, /obj/structure/bed/chair/drivers/aircraft),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/left),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/right, /obj/structure/vehicleparts/movement/reversed),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/center, /obj/structure/bed/chair/carseat/aircraft_cabin),
	"3,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/left, /obj/structure/vehicleparts/movement/reversed),
	)

// The cargo plane: the light plane's airframe with its fuselage row given
// over to three cargo bays, which carry what is put on them like a car boot
// (and stay aboard when the plane is hangared). It flies the pilot alone.
/obj/structure/vehicleparts/axis/aircraft/cargo_plane
	name = "cargo plane"
	desc = "The controls of a single-engine cargo plane."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	takeoff_roll = 9
	rough_takeoff_roll = 18

/obj/structure/table/carboot/aircraft_cargo
	name = "cargo bay"
	desc = "A floored bay in the plane's fuselage. Whatever is put on it flies with the plane."

var/global/list/aircraft_cargo_plane_layout = aircraft_cargo_plane_layout_table()
/// Returns the part layout table of the cargo plane.
/proc/aircraft_cargo_plane_layout_table()
	return list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/right, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/center, /obj/structure/engine/internal/gasoline/premade/v6/aircraft, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/left, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/cockpit, /obj/structure/bed/chair/drivers/aircraft),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/left),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right, /obj/structure/table/carboot/aircraft_cargo),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center, /obj/structure/table/carboot/aircraft_cargo),
	"3,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left, /obj/structure/table/carboot/aircraft_cargo),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/right, /obj/structure/vehicleparts/movement/reversed),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/center),
	"3,4" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/left, /obj/structure/vehicleparts/movement/reversed),
	)

// Hangar models: name -> axis type. The trainer turns in a 3x3 square, the
// twin-engine plane (5 wide, aircraft_twin.dm) in 5x5 and the rest, 3 wide,
// in 4x4 (aircraft_model_size()).
/// Returns the list of aircraft model names and their types.
/proc/aircraft_models()
	var/static/list/models
	if(!models)
		models = list(
			"Light plane" = /obj/structure/vehicleparts/axis/aircraft/light_plane,
			"Cabin plane" = /obj/structure/vehicleparts/axis/aircraft/cabin_plane,
			"Trainer" = /obj/structure/vehicleparts/axis/aircraft/trainer,
			"Cargo plane" = /obj/structure/vehicleparts/axis/aircraft/cargo_plane,
			"Twin-engine plane" = /obj/structure/vehicleparts/axis/aircraft/twin_plane,
			"Airliner" = /obj/structure/vehicleparts/axis/aircraft/airliner,
			"Jet fighter" = /obj/structure/vehicleparts/axis/aircraft/jet_fighter,
			"Helicopter" = /obj/structure/vehicleparts/axis/aircraft/helicopter/huey,
			"Early helicopter" = /obj/structure/vehicleparts/axis/aircraft/helicopter/r4,
			"Glider" = /obj/structure/vehicleparts/axis/aircraft/glider,
			"Troop glider" = /obj/structure/vehicleparts/axis/aircraft/glider/troop,
			"Troop transport" = /obj/structure/vehicleparts/axis/aircraft/large/troop_transport,
			"Medium bomber" = /obj/structure/vehicleparts/axis/aircraft/large/medium_bomber,
			"Heavy bomber" = /obj/structure/vehicleparts/axis/aircraft/large/heavy_bomber,
			"Heavy transport" = /obj/structure/vehicleparts/axis/aircraft/large/heavy_transport,
			)
	return models

/// Returns the part layout for the named aircraft model.
/proc/aircraft_model_layout(model)
	switch (model)
		if ("Light plane")
			return aircraft_light_plane_layout
		if ("Cabin plane")
			return aircraft_cabin_plane_layout
		if ("Trainer")
			return aircraft_trainer_layout
		if ("Cargo plane")
			return aircraft_cargo_plane_layout
		if ("Twin-engine plane")
			return aircraft_twin_plane_layout
		if ("Airliner")
			return aircraft_airliner_layout()
		if ("Jet fighter")
			return aircraft_jet_fighter_layout()
		if ("Helicopter")
			return aircraft_huey_layout
		if ("Early helicopter")
			return aircraft_r4_layout()
		if ("Glider")
			return aircraft_glider_layout()
		if ("Troop glider")
			return aircraft_troop_glider_layout()
	return aircraft_large_layout(model)

/// Returns the size of the named aircraft model, or 0 for an unknown model.
/proc/aircraft_model_size(model)
	if (!(model in aircraft_models()))
		return 0
	switch (model)
		if ("Trainer", "Glider")
			return 3
		if ("Twin-engine plane", "Jet fighter", "Early helicopter")
			return 5
		if ("Airliner", "Troop glider")
			return 6
		if ("Helicopter")
			return 7
	var/list/large = aircraft_large_model(model)
	return large ? max(large[1], large[2]) : 4

// How many sections wide a hangar model is: its wingspan.
/// Returns the width of the named aircraft model.
/proc/aircraft_model_width(model)
	var/list/large = aircraft_large_model(model)
	if (large)
		return large[1]
	return (model == "Twin-engine plane" || model == "Airliner" || model == "Jet fighter") ? 5 : 3

/// Builds the named aircraft model at origin. Returns the aircraft, or null.
/proc/build_aircraft_model(model, turf/origin)
	var/axis_type = aircraft_models()[model]
	var/list/layout = aircraft_model_layout(model)
	if (!axis_type || !layout)
		return null
	var/obj/structure/vehicleparts/axis/aircraft/A = build_aircraft(origin, axis_type, layout, aircraft_model_width(model), aircraft_model_size(model))
	aircraft_large_fit(A, model, origin)
	return A

// Admin spawn: builds the light plane facing south, with this tile as the
// bottom-left of its 4x4 footprint.
/obj/effect/aircraft_spawner/light_plane
	name = "light plane spawner"
	icon = 'icons/obj/vehicles/vehicleeffects.dmi'
	icon_state = "4x4"
	invisibility = 101

/obj/effect/aircraft_spawner/light_plane/New(loc)
	..()
	addtimer(CALLBACK(src, PROC_REF(build)), 1)

/// Builds a light plane at this spawner's turf, then deletes the spawner.
/obj/effect/aircraft_spawner/light_plane/proc/build()
	build_light_plane(get_turf(src))
	qdel(src)

// Admin spawn for testing flight: a 3-wide runway running 16 tiles south from
// this tile's row, with the light plane parked at its north end, facing down it.
/obj/effect/aircraft_spawner/airstrip
	name = "airstrip spawner"
	icon = 'icons/obj/vehicles/vehicleeffects.dmi'
	icon_state = "4x4"
	invisibility = 101

/obj/effect/aircraft_spawner/airstrip/New(loc)
	..()
	addtimer(CALLBACK(src, PROC_REF(build)), 1)

/// Builds an airstrip at this spawner's turf, then deletes the spawner.
/obj/effect/aircraft_spawner/airstrip/proc/build()
	build_airstrip(get_turf(src))
	qdel(src)

/// Builds an airstrip at origin. Returns null without an origin.
/proc/build_airstrip(turf/origin)
	if (!origin)
		return null
	for (var/dy = -12, dy <= 3, dy++)
		for (var/dx = 1, dx <= 3, dx++)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if (T && !(locate(/obj/covers/roads/modern/runway) in T))
				new /obj/covers/roads/modern/runway(T)
	return build_light_plane(origin)

