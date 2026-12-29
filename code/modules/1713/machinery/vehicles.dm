
/obj/structure/vehicleparts
	name = "vehicle part"
	desc = "A basic vehicle part."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "part"
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	flammable = FALSE
	var/broken_icon = 'icons/obj/vehicles/vehicleparts_damaged.dmi'
	var/normal_icon = 'icons/obj/vehicles/vehicleparts.dmi'
	var/datum/wheel_config/wconfig = null
/////////////////////////////////AXIS/////////////////////////////////////
/obj/structure/vehicleparts/axis
	name = "vehicle axis"
	desc = "supports wheels."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	var/vehicle_type = "car"
	var/list/obj/structure/vehicleparts/movement/wheels = list()
	var/currentspeed = 0
	var/speeds = 5
	var/maxpower = 50
	var/list/speedlist = alist(1=6,2=5,3=4,4=3,5=2)
	powerneeded = 0
	LAZY_VAR(/obj/structure/engine, engine)
	var/moving = FALSE
	var/vehicle_m_delay = 1
	LAZY_VAR(/obj/item/vehicleparts/wheel/modular, wheel)
	var/reverse = FALSE
	var/list/atom/movable/transporting = list()
	var/list/obj/structure/vehicleparts/components = list()
	var/current_weight = 5
	var/lastmovementloop = 0
	LAZY_VAR(/mob/living/human, driver)

	//matrix/turning stuff
	var/list/obj/corners = list(null, null, null, null)
	var/list/matrix = list()
	var/matrix_l = 0
	var/matrix_h = 0
	var/list/matrix_current_locs = list()

// Every vehicle axis, so spy satellites need not scan the world.
var/global/list/vehicle_axes = list()

/obj/structure/vehicleparts/axis/New()
	..()
	vehicle_axes |= src

/obj/structure/vehicleparts/axis/Destroy()
	vehicle_axes -= src
	return ..()

/obj/structure/vehicleparts/axis/bike
	name = "motorcycle axis"
	currentspeed = 0
	speeds = 3
	maxpower = 10
	speedlist = alist(1=3,2=2,3=0.6)
	reg_number = ""
	turntimer = 5
	vehicle_type = "bike"

/obj/structure/vehicleparts/axis/carriage
	name = "carriage axis"
	currentspeed = 0
	speeds = 3
	maxpower = 10
	speedlist = null
	reg_number = ""
	turntimer = 5
	vehicle_type = "carriage"

/obj/structure/vehicleparts/axis/boat
	name = "boat rudder control"
	currentspeed = 0
	speeds = 3
	maxpower = 40
	speedlist = alist(1=1.4,2=1.0,3=0.6)
	reg_number = ""
	vehicle_type = "boat"

/obj/structure/vehicleparts/axis/boat/fast
	name = "boat rudder control"
	currentspeed = 0
	speeds = 4
	maxpower = 40
	speedlist = alist(1=1.4,2=1.0,3=0.6,4=0.2)
	reg_number = ""
	vehicle_type = "boat"

/obj/structure/vehicleparts/axis/heavy
	name = "heavy vehicle axis"
	desc = "A heavy and slow vehicle axis."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	speeds = 3
	maxpower = 2500
	speedlist = alist(1=12,2=8,3=6)
	vehicle_type = "tank"

/obj/structure/vehicleparts/axis/heavy/is1
	name = "IS-1"
	speeds = 4
	speed_class = "tracked_slow"
	reg_number = ""
	color = "#4a5243"
	broken_icon = 'icons/obj/vehicles/tankparts96x96_damaged.dmi'
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/is2
	name = "IS-2"
	speeds = 4
	speed_class = "tracked_slow"
	reg_number = ""
	color = "#4a5243"
	broken_icon = 'icons/obj/vehicles/tankparts96x96_damaged.dmi'
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/is3
	name = "IS-3"
	speeds = 4
	speed_class = "tracked_slow"
	reg_number = ""
	color = "#4a5243"
	broken_icon = 'icons/obj/vehicles/tankparts96x96_damaged.dmi'
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t34
	name = "T-34"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#3d5931"
	broken_icon = 'icons/obj/vehicles/tankparts96x96_damaged.dmi'
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t34/t3485
	name = "T-34-85"
	color = "#4a5243"

/obj/structure/vehicleparts/axis/heavy/su100
	name = "SU-100"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#4a5243"
	broken_icon = 'icons/obj/vehicles/tankparts96x96_damaged.dmi'
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/su100/su85m
	name = "SU-85M"

/obj/structure/vehicleparts/axis/heavy/bt7
	name = "BT-7"
	speeds = 7
	speed_class = "tracked_sprint"
	reg_number = ""
	color = "#5c784f"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/su85
	name = "SU-85"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#506945"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/kv1a
	name = "KV-1A"
	speeds = 4
	speed_class = "tracked_slow"
	reg_number = ""
	color = "#3d5931"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/mtlb
	name = "MT-LB"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#4a5243"
	vehicle_type = "apc"
	amphibious = TRUE
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/m113
	name = "M113 APC"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#939276"
	vehicle_type = "apc"
	amphibious = TRUE
	New()
		..()
		name = vehicle_crew_name(name, tank_names_usa)

/obj/structure/vehicleparts/axis/heavy/m41
	name = "M41"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#494224"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_usa)

/obj/structure/vehicleparts/axis/heavy/bmd1
	name = "BMD-1"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#787859"
	broken_icon = 'icons/obj/vehicles/apcparts96x96_damaged.dmi'
	vehicle_type = "apc"
	amphibious = TRUE
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/bmd2
	name = "BMD-2"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#787859"
	broken_icon = 'icons/obj/vehicles/apcparts96x96_damaged.dmi'
	vehicle_type = "apc"
	amphibious = TRUE
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/btr80
	name = "BTR-80"
	speeds = 5
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#4a5243"
	broken_icon = 'icons/obj/vehicles/apcparts96x96_damaged.dmi'
	vehicle_type = "apc"
	amphibious = TRUE
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/btr80/atgm

/obj/structure/vehicleparts/axis/heavy/bradley
	name = "M2 Bradley"
	speeds = 5
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#787859"
	vehicle_type = "apc"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_usa)

/obj/structure/vehicleparts/axis/heavy/cv90
	name = "CV-90"
	speeds = 5
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#5C5C4C"
	vehicle_type = "apc"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_nato)

/obj/structure/vehicleparts/axis/heavy/t80u
	name = "T-80U"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t80uk
	name = "T-80UK"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t72
	name = "T-72"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t72m1
	name = "T-72M1"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t72b3
	name = "T-72B3"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t64bm
	name = "T-64BM"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t64bv
	name = "T-64BV"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t62a
	name = "T-62A"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t62m
	name = "T-62M"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t62mv
	name = "T-62MV"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/t55
	name = "T-55"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/panzeriv
	name = "Panzer IV"
	speeds = 3
	speed_class = "tracked_medium"
	reg_number = ""
	color = "#585A5C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_german)

/obj/structure/vehicleparts/axis/heavy/panzervi
	name = "Panzer VI Tiger"
	speeds = 4
	speed_class = "tracked_medium"
	reg_number = ""
	color = "#3B3F41"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_german)

/obj/structure/vehicleparts/axis/heavy/l3
	name = "L3/33"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#D79E57"

/obj/structure/vehicleparts/axis/heavy/l3cc
	name = "L3/33 CC"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#c4a567"

/obj/structure/vehicleparts/axis/heavy/m13
	name = "M13/40"
	speeds = 4
	speed_class = "tracked_medium"
	reg_number = ""
	color = "#778687"

/obj/structure/vehicleparts/axis/heavy/omw22_2
	name = "OMW-22 mk. II"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#774D4C"

/obj/structure/vehicleparts/axis/heavy/baf1_a
	name = "BAF I mod. A"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#8383C2"

/obj/structure/vehicleparts/axis/heavy/t90a
	name = "T-90A"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#5C5C4C"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_soviet)

/obj/structure/vehicleparts/axis/heavy/leopard
	name = "Leopard 2A6"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#5C5C4C"

/obj/structure/vehicleparts/axis/heavy/challenger2
	name = "FV4034 Challenger 2"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#CCC0A6"

/obj/structure/vehicleparts/axis/heavy/m1a1_abrams
	name = "M1A1 Abrams"
	speeds = 4
	speed_class = "tracked_fast"
	reg_number = ""
	color = "#58564a"
	New()
		..()
		name = vehicle_crew_name(name, tank_names_usa)

/obj/structure/vehicleparts/axis/heavy/i_go
	name = "Type 89 I-Go"
	speeds = 4
	speed_class = "tracked_slow"
	color = "#6a5a3d"
	reg_number = ""
	New()
		..()
		name = vehicle_crew_name(name, tank_names_japanese)

/obj/structure/vehicleparts/axis/heavy/chi_ha
	name = "Type 97 Chi-Ha"
	speeds = 4
	speed_class = "tracked_medium"
	color = "#6a5a3d"
	reg_number = ""
	New()
		..()
		name = vehicle_crew_name(name, tank_names_japanese)

/obj/structure/vehicleparts/axis/heavy/hago
	name = "Type 95 Ha-Go"
	speeds = 4
	speed_class = "tracked_quick"
	color = "#6a5a3d"
	reg_number = ""
	New()
		..()
		name = vehicle_crew_name(name, tank_names_japanese)

/obj/structure/vehicleparts/axis/heavy/m4
	name = "M-4 Sherman"
	speeds = 4
	speed_class = "tracked_medium"
	color = "#494224"
	reg_number = ""
	New()
		..()
		name = vehicle_crew_name(name, tank_names_usa)

/obj/structure/vehicleparts/axis/heavy/m48a1
	name = "M-48A1 Patton"
	speeds = 4
	speed_class = "tracked_medium"
	color = "#494224"
	reg_number = ""
	New()
		..()
		name = vehicle_crew_name(name, tank_names_usa)

/obj/structure/vehicleparts/axis/heavy/m60a3
	name = "M60A3 Patton"
	speeds = 4
	speed_class = "tracked_medium"
	color = "#4B4D40"
	reg_number = ""
	New()
		..()
		name = vehicle_crew_name(name, tank_names_usa)

/obj/structure/vehicleparts/axis/heavy/bmv1_1
	name = "BMV-1 mk. I"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#4D5D53"

/obj/structure/vehicleparts/axis/heavy/smf1_a
	name = "SMF I mod. A"
	speeds = 4
	speed_class = "tracked_quick"
	reg_number = ""
	color = "#555346"

/obj/structure/vehicleparts/axis/car
	name = "car axis"
	desc = "A powered axis from a car."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	speeds = 5
	maxpower = 800
	speed_class = "car"
	turntimer = 8
	vehicle_type = "car"

/// Returns the engine power needed at the current speed, updating the power draw.
/obj/structure/vehicleparts/axis/proc/get_speed()
	if (currentspeed <= 0)
		currentspeed = 0
		powerneeded = 0
		return 0
	else
		var/spd = (currentspeed/speeds)*maxpower
		powerneeded = spd
		if (!uses_load_factor())
			if (currentspeed > speeds)
				currentspeed = speeds
			if (currentspeed == null || !speedlist || !speedlist[currentspeed])
				return 0
			return speedlist[currentspeed]
		// Land vehicles: the load sets the delay (vehicle_load.dm).
		var/factor = get_load_factor()
		if (currentspeed > top_gear())
			currentspeed = top_gear()
		var/delay = gear_delay(currentspeed)
		if (!delay)
			return 0
		// Soft ground slows wheels and half-tracks (halftracks.dm).
		// Worn wheels and tracks are slower (vehicle_wear.dm).
		// Slopes slow a climb and quicken a descent (vehicle_ground.dm).
		return loaded_step_delay(delay, factor * terrain_speed_factor() * running_gear_delay_factor() * terrain_grade_factor())

/// Hook for checking the engine power for engine size esize. Does nothing by default.
/obj/structure/vehicleparts/axis/proc/check_enginepower(var/esize = 0)
	return

/obj/structure/vehicleparts/axis/bike/check_enginepower(var/esize = 0)
	if (esize == 0)
		return
	// Step delays; the ride loop adds one tick (docs/vehicle-speeds.md).
	if (esize >= 120)
		speedlist = alist(1=3,2=2,3=0.6)
	else if (esize >= 95)
		speedlist = alist(1=4,2=3,3=1)
	else
		speedlist = alist(1=5,2=4,3=3)
		return

/obj/structure/vehicleparts/axis/boat/check_enginepower(var/esize = 0)
	if (esize == 0)
		return
	speeds = 3
	if (esize >= 300)
		speedlist = alist(1=1.4,2=1.0,3=0.6)
	else if (esize >= 200)
		speedlist = alist(1=1.6,2=1.2,3=0.8)
	else
		speedlist = alist(1=1.8,2=1.4,3=1.0)
		return

/obj/structure/vehicleparts/axis/boat/fast/check_enginepower(var/esize = 0)
	if (esize == 0)
		return
	speeds = 4
	if (esize >= 400)
		speedlist = alist(1=1.4,2=1.0,3=0.6,4=0.2)
	else if (esize >= 250)
		speedlist = alist(1=1.6,2=1.2,3=0.8,4=0.4)
	else
		speedlist = alist(1=1.8,2=1.4,3=1.0,4=0.6)
		return
///////////////////////////////////DRIVING WHEEL/////////////////////
/obj/item/vehicleparts/wheel
	name = "vehicle wheel"
	desc = "Used to steer a vehicle."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "wheel"
	anchored = FALSE
	flammable = FALSE
	nothrow = TRUE
	nodrop = TRUE
	w_class = ITEM_SIZE_HUGE
	flags = CONDUCT
	secondary_action = TRUE
	LAZY_VAR(/obj/structure/vehicle, origin)

/obj/item/vehicleparts/wheel/rope
	name = "reins"
	desc = "Use them to urge a carriage's team on; their secondary action reins in. Direction keys steer."
	icon = 'icons/obj/items.dmi'
	icon_state = "leash"

// The reins drive a carriage (code/game/objects/structures/carriage.dm).
/obj/item/vehicleparts/wheel/rope/attack_self(mob/living/human/H)
	var/obj/structure/vehicle/carriage/C = origin
	if (istype(C) && loc == H)
		C.urge(H)

/obj/item/vehicleparts/wheel/rope/secondary_attack_self(mob/living/human/H)
	var/obj/structure/vehicle/carriage/C = origin
	if (istype(C) && loc == H)
		C.rein_in(H)

/obj/item/vehicleparts/wheel/handle
	name = "motorcycle handles"
	desc = "Used to steer a motorcycle."
	icon_state = "bike_handles"

/obj/item/vehicleparts/wheel/rudder
	name = "boat rudder"
	desc = "Used to steer a boat."
	icon_state = "rudder"

/obj/item/vehicleparts/wheel/rudder_sails
	name = "boat rudder and sail control"
	desc = "Used to steer a boat and control the sails."
	icon_state = "rudder"
	var/spamtimer = 0

/obj/item/vehicleparts/wheel/rudder_sails/attack_self(mob/living/human/H)
	if(!H.driver_vehicle)
		return
	if (!H.driver_vehicle.sails)
		return
	if (!(H.driver_vehicle in range(3,loc)))
		return
	if (H.driver_vehicle.sails)
		if (!H.driver_vehicle.sails_on)
			if (world.time > spamtimer)
				to_chat(H, "You hoist the sails.")
				H.driver_vehicle.sails_on = TRUE
				H.driver_vehicle.check_sails()
				spamtimer = world.time + 20
				H.driver_vehicle.update_overlay()
				return
		else
			to_chat(H, "You retract the sails.")
			H.driver_vehicle.sails_on = FALSE
			H.driver_vehicle.update_overlay()
			return

/obj/item/vehicleparts/wheel/attack_self(mob/living/human/H)
	var/obj/structure/vehicle/V = H.driver_vehicle
	if (!V)
		return
	if (!(V in range(3, loc)))
		return
	if (!V.engine)
		if (!V.can_paddle_unpowered())
			return
		if (V.sails)
			if (!V.sails_on)
				to_chat(H, "You hoist the sails.")
				V.sails_on = TRUE
				V.check_sails()
				V.update_overlay()
			else
				to_chat(H, "You retract the sails.")
				V.sails_on = FALSE
				V.update_overlay()
			return
		if (!V.axis)
			return
		if (V.axis.currentspeed <= 0)
			V.axis.currentspeed = 1
			V.update_step_delay()
			if (V.vehicle_m_delay <= 0)
				V.axis.currentspeed = 0
				return
			V.moving = TRUE
			V.startmovementloop()
			to_chat(H, "You begin rowing \the [V].")
		else
			V.stopmovementloop()
			to_chat(H, "You stop rowing \the [V].")
		return
	if (!V.engine.on && V.fueltank.reagents.total_volume > 0)
		V.engine.turn_on(H)
		if (!V.engine.on)
			return
		V.set_light(3)
		playsound(loc, V.engine.starting_snd, 35, FALSE, 2)
		spawn(40)
			if (V && V.engine && V.engine.on)
				V.running_sound()
		return
	else if (V.fueltank.reagents.total_volume <= 0)
		to_chat(H, "There is not enough fuel!")
		return

	if (V.axis.currentspeed <= 0)
		V.axis.currentspeed = 1
		var/spd = V.axis.get_speed()
		if (spd <= 0)
			return
		else
			V.vehicle_m_delay = spd
			V.update_step_delay()
		spawn(1)
			if (V && V.axis && V.axis.currentspeed == 1)
				V.moving = TRUE
				V.startmovementloop()
				to_chat(H, "You put the vehicle into first gear.")
		return
	else if (V.axis.currentspeed < V.axis.speedlist.len)
		V.axis.currentspeed++
		if (V.axis.currentspeed > V.axis.speedlist.len)
			V.axis.currentspeed = V.axis.speedlist.len
		var/spd = V.axis.get_speed()
		if (spd <= 0)
			return
		else
			V.vehicle_m_delay = spd
			V.update_step_delay()
			if (V.axis.currentspeed < V.axis.speedlist.len+1)
				to_chat(H, "You increase the speed.")
			return
	else
		return
/*
	else if (H.driver_vehicle.moving == TRUE)
		H.driver_vehicle.moving = FALSE
		H.driver_vehicle.stopmovementloop()
		to_chat(H, "You brake.")
		return
*/

/obj/item/vehicleparts/wheel/secondary_attack_self(mob/living/human/user)
	var/obj/structure/vehicle/V = user?.driver_vehicle
	if (!V || V.driver != user || V.dwheel != src || loc != user || !V.axis || V.axis.currentspeed <= 0)
		return
	V.axis.currentspeed--
	var/delay = V.axis.get_speed()
	if (delay <= 0)
		V.stopmovementloop()
		to_chat(user, "You stop \the [V].")
		return
	V.vehicle_m_delay = delay
	to_chat(user, "You reduce the speed.")
///////////////////FRAME///////////////////////////////
/obj/item/vehicleparts/frame
	name = "vehicle frame"
	desc = "A vehicle frame."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "motorcycle_frame0"
	var/customcolor = "#FFFFFF"
	var/maxengine = 500
	var/maxfueltank = 100
	var/base_icon = "motorcycle_frame"
	density = TRUE
	weight = 100
	w_class = 10
	nothrow = TRUE
	throw_speed = 1
	throw_range = 1
	var/obj/structure/engine/engine = null // carried
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/fueltank = null // carried
	var/step = 0
	var/maxstep = 3
	var/targettype = /obj/structure/vehicle
	var/image/colorv = null

/obj/item/vehicleparts/frame/bike
	name = "motorcycle frame"
	desc = "A motorcycle frame. Will fit engines up to 125cc and fueltanks up to 75u."
	icon_state = "motorcycle_frame1"
	base_icon = "motorcycle_frame"
	customcolor = "#FFFFFF"
	maxengine = 125
	maxfueltank = 75
	weight = 20
	w_class = ITEM_SIZE_GARGANTUAN
	step = 1
	maxstep = 3
	targettype = /obj/structure/vehicle/motorcycle

/obj/item/vehicleparts/frame/boat
	name = "outrigger boat frame"
	desc = "A simple outrigger boat frame, with no engine or propulsion mode. Supports engines up to 400cc and fueltanks up to 150u"
	icon = 'icons/obj/vehicles/vehicleparts64x64.dmi'
	icon_state = "outrigger_frame1"
	base_icon = "outrigger_frame"
	maxengine = 400
	maxfueltank = 150
	weight = 60
	w_class = ITEM_SIZE_GARGANTUAN
	step = 1
	maxstep = 3
	targettype = /obj/structure/vehicle/boat

/obj/item/vehicleparts/frame/boat/rhib
	name = "rhib boat frame"
	desc = "A rhib boat frame, with no engine or propulsion mode. Supports engines up to 600cc and fueltanks up to 200u"
	icon = 'icons/obj/vehicles/vehicleparts64x64.dmi'
	icon_state = "rib_frame1"
	base_icon = "rib_frame"
	maxengine = 600
	maxfueltank = 200
	weight = 60
	step = 1
	maxstep = 3
	targettype = /obj/structure/vehicle/boat/rhib

/// Applies the custom colour mask overlay to the vehicle frame item.
/obj/item/vehicleparts/frame/proc/do_color()
	colorv = image("icon" = icon, "icon_state" = "[icon_state]_mask")
	colorv.color = customcolor
	overlays += colorv
	update_icon()

/obj/item/vehicleparts/frame/update_icon()
	..()
	icon_state = "[base_icon][step]"

/obj/item/vehicleparts/frame/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/sail) && istype(src, /obj/item/vehicleparts/frame/boat) && step == 1)
		if (do_after(user,trade_time(user, 130, "mechanic"),src) && src && W)
			to_chat(user, SPAN_NOTICE("You attach \the [W] to \the [src]."))
			user.drop_from_inventory(W)
			qdel(W)
			var/obj/structure/vehicle/boat/sailboat/N = new/obj/structure/vehicle/boat/sailboat(get_turf(user))
			N.name = name
			qdel(src)
			return

	if (istype(W, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) && step == 2)
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/NF = W
		if (NF.reagents.maximum_volume <= maxfueltank)
			if (do_after(user,trade_time(user, 100, "mechanic"),src))
				if (fueltank == null)
					to_chat(user, SPAN_NOTICE("You attach \the [W] to \the [src]."))
					user.drop_from_inventory(W)
					fueltank = W
					W.forceMove(src)
					step = 3
					check_step()
					return
		else
			to_chat(user, SPAN_NOTICE("This fuel tank is too big for \the [src]!"))
			return
	else
		..()

/obj/item/vehicleparts/frame/MouseDrop_T(obj/structure/O as obj, mob/user as mob)
	if (istype(O, /obj/structure/engine/internal) && step == 1)
		var/obj/structure/engine/internal/NE = O
		if (NE.enginesize <= maxengine && NE.enginesize >= maxengine/4)
			to_chat(user, SPAN_NOTICE("You start placing \the [O]."))
			if (do_after(user,trade_time(user, 130, "mechanic"),src))
				if (engine == null)
					to_chat(user, SPAN_NOTICE("You attach \the [O] to \the [src]."))
					engine = O
					O.forceMove(src)
					step = 2
					check_step()
					update_icon()
					return
		else if (NE.enginesize > maxengine)
			to_chat(user, SPAN_NOTICE("This engine is too big for \the [src]!"))
			return
		else if (NE.enginesize <= maxengine && NE.enginesize < maxengine/4)
			to_chat(user, SPAN_NOTICE("This engine is too small for \the [src]!"))
			return

/// Turns the frame into a finished vehicle once all build steps are done.
/obj/item/vehicleparts/frame/proc/check_step()
	if (step >= maxstep)
		var/obj/structure/vehicle/NEWVEHICLE = new targettype(get_turf(src))
		NEWVEHICLE.dir = dir
		NEWVEHICLE.customcolor = customcolor
		NEWVEHICLE.do_color()
		NEWVEHICLE.engine = engine
		NEWVEHICLE.fueltank = fueltank
		NEWVEHICLE.name = name
		spawn(1)
			SET_LAZY_ON(NEWVEHICLE.engine, fueltank, NEWVEHICLE.fueltank)
			NEWVEHICLE.engine.connections += NEWVEHICLE.axis
			NEWVEHICLE.dwheel.forceMove(NEWVEHICLE)
			spawn(1)
				engine.forceMove(NEWVEHICLE)
				fueltank.forceMove(NEWVEHICLE)
				NEWVEHICLE.axis.check_enginepower(NEWVEHICLE.engine.enginesize)
				qdel(src)
				return
	else
		update_icon()
		if (colorv)
			colorv = image("icon" = icon, "icon_state" = "[icon_state]_mask")
			colorv.color = customcolor
		update_icon()
		return

/obj/item/vehicleparts/frame/attack_hand(mob/user as mob)
	return

/obj/item/vehicleparts/frame/boat/check_step()
	if (step >= maxstep)
		var/obj/structure/vehicle/NEWVEHICLE = new targettype(get_turf(src))
		NEWVEHICLE.dir = dir
		NEWVEHICLE.engine = engine
		NEWVEHICLE.fueltank = fueltank
		NEWVEHICLE.name = name
		spawn(1)
			SET_LAZY_ON(NEWVEHICLE.engine, fueltank, NEWVEHICLE.fueltank)
			NEWVEHICLE.engine.connections += NEWVEHICLE.axis
			NEWVEHICLE.dwheel.forceMove(NEWVEHICLE)
			spawn(1)
				engine.forceMove(NEWVEHICLE)
				fueltank.forceMove(NEWVEHICLE)
				NEWVEHICLE.axis.check_enginepower(NEWVEHICLE.engine.enginesize)
				qdel(src)
				return
		return

///////////////////////EXTRA STUFF//////////////////////

/obj/item/sail
	name = "small cloth sail"
	desc = "A small woven sail rolled on its spars. Flax linen is the usual choice: weave retted fabric at a loom first. Hemp cloth or cotton cloth works too. Use the sail to rig an outrigger canoe or ship mast."
	icon = 'icons/obj/vehicles/raft.dmi'
	icon_state = "sail"
	anchored = FALSE
	flammable = TRUE
	w_class = ITEM_SIZE_LARGE

/obj/item/sail/wool
	name = "small wool sail"
	desc = "A small wool sail rolled on its spars. Used on an outrigger canoe, it steps a mast."

/obj/item/tank_system
	name = "Tank System"
	desc = "Base parent object, DO NOT USE."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "none"
	anchored = TRUE
	flammable = FALSE
	w_class = ITEM_SIZE_LARGE
	opacity = FALSE
	density = FALSE

/obj/item/tank_system/New()
	..()
	processing_objects += src

/obj/item/tank_system/Del()
	processing_objects -= src
	..()

/obj/item/tank_system/ecms
	name = "ECMS"
	desc = "An Electromagnetic Counter-Mine System."

/obj/item/tank_system/ecms/process()
	for (var/obj/item/mine/M in range(5, src))
		if (M.anchored)
			M.trigger(src)
			for (var/mob/O in viewers(7, get_turf(src)))
				to_chat(O, SPAN_DANGER("\The [src] explodes the [M]!"))

/obj/item/tank_system/aps
	name = "Active Protection System"
	desc = "A hard-kill active protection system for defense against Rocket-Propelled Grenades and Anti-Tank Guided Missiles."

/obj/item/tank_system/aps/process()
	for (var/obj/item/projectile/shell/missile/M in range(6, src))
		if (M)
			M.initiate(get_turf(M))
			for (var/mob/O in viewers(7, get_turf(src)))
				to_chat(O, SPAN_DANGER("<big>\The [src] explodes the rocket!</big>"))

/obj/item/tank_system/aps/ironfist
	name = "Iron Fist APS"
