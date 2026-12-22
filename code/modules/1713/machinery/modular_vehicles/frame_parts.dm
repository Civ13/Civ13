
//types of walls/borders
//format: type of wall, opacity, density, armor, current health, can open/close, is open?, doesn't get colored
var/global/list/vehicle_walls = vehicle_walls_table()
/// Returns the table of vehicle wall types and their properties.
/proc/vehicle_walls_table()
	return list( \
	"" = list("",FALSE,FALSE,0,40,FALSE,FALSE), \
	"c_wall" = list("c_window",FALSE,TRUE,20,50,FALSE,FALSE), \
	"c_window" = list("c_wall",TRUE,TRUE,10,40,FALSE,FALSE), \
	"c_windshield" = list("c_windshield",FALSE,TRUE,6,35,FALSE,FALSE), \
	"c_armoredfront" = list("c_armoredfront",FALSE,TRUE,45,80,FALSE,FALSE), \
	"c_armoredwall" = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE), \
	"c_door" = list("c_door",TRUE,TRUE,20,45,TRUE,TRUE), \
	"c_windowdoor" = list("c_windowdoor",FALSE,TRUE,28,60,TRUE,TRUE), \
	 \
)

/obj/structure/vehicleparts/frame/wood
	name = "wood frame"
	desc = "A wood vehicle frame."
	icon_state = "frame_wood"
	flammable = TRUE
	resistance = 90

/obj/structure/vehicleparts/frame/defaultarmored/lwall
	w_left = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/rwall
	w_right = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/fwall
	w_front = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/bwall
	w_back = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/ldoor
	w_left = list("c_door",TRUE,TRUE,20,45,TRUE,TRUE)
/obj/structure/vehicleparts/frame/defaultarmored/rdoor
	w_right = list("c_door",TRUE,TRUE,20,45,TRUE,TRUE)
/obj/structure/vehicleparts/frame/defaultarmored/fdoor
	w_front = list("c_door",TRUE,TRUE,20,45,TRUE,TRUE)
/obj/structure/vehicleparts/frame/defaultarmored/bdoor
	w_back = list("c_door",TRUE,TRUE,20,45,TRUE,TRUE)
/obj/structure/vehicleparts/frame/defaultarmored/lwall/armored
	w_left = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/rwall/armored
	w_right = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/fwall/armored
	w_front = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/bwall/armored
	w_back = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/rb
	w_right = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/lb
	w_left = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/rf
	w_right = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
	w_front = list("c_armoredfront",FALSE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/lf
	w_left = list("c_wall",TRUE,TRUE,20,50,FALSE,FALSE)
	w_front = list("c_armoredfront",FALSE,TRUE,20,50,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/rb/armored
	w_right = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
	w_back = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/lb/armored
	w_left = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
	w_back = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/rf/armored
	w_right = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
	w_front = list("c_armoredfront",TRUE,TRUE,55,90,FALSE,FALSE)
/obj/structure/vehicleparts/frame/defaultarmored/lf/armored
	w_left = list("c_armoredwall",TRUE,TRUE,55,90,FALSE,FALSE)
	w_front = list("c_armoredfront",TRUE,TRUE,55,90,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car
/obj/structure/vehicleparts/frame/car/lf/truck
	w_left = list("c_windoweddoor",TRUE,TRUE,0,4,TRUE,TRUE)
	w_front = list("c_windshield",FALSE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/rf/truck
	w_right = list("c_windoweddoor",TRUE,TRUE,0,4,TRUE,TRUE)
	w_front = list("c_windshield",FALSE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/lf/truck/armored
	w_left = list("c_windoweddoor",TRUE,TRUE,10,25,TRUE,TRUE)
	w_front = list("c_armoredfront",FALSE,TRUE,15,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/rf/truck/armored
	w_right = list("c_windoweddoor",TRUE,TRUE,10,25,TRUE,TRUE)
	w_front = list("c_armoredfront",FALSE,TRUE,15,30,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/mercedes/lf
	w_left = list("c_windoweddoor",TRUE,TRUE,10,25,TRUE,TRUE)
	w_front = list("c_windshield",FALSE,TRUE,5,20,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/mercedes/rf
	w_right = list("c_windoweddoor",TRUE,TRUE,10,25,TRUE,TRUE)
	w_front = list("c_windshield",FALSE,TRUE,5,20,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/tigr/lf
	w_left = list("c_windoweddoor",TRUE,TRUE,10,30,TRUE,TRUE)
	w_front = list("c_windshield2",FALSE,TRUE,10,25,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/tigr/rf
	w_right = list("c_windoweddoor",TRUE,TRUE,10,30,TRUE,TRUE)
	w_front = list("c_windshield2",FALSE,TRUE,10,25,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/tigr/rb
	w_right = list("c_windoweddoor",TRUE,TRUE,10,25,TRUE,TRUE)
	w_back = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/tigr/lb
	w_left = list("c_windoweddoor",TRUE,TRUE,10,25,TRUE,TRUE)
	w_back = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)

/obj/structure/vehicleparts/frame/l3
	icon = 'icons/obj/vehicles/tankparts.dmi'
	normal_icon = 'icons/obj/vehicles/tankparts.dmi'

/obj/structure/vehicleparts/frame/l3/lf
	w_front = list("c_wall",FALSE,TRUE,14,14,FALSE,FALSE,TRUE)
	w_left = list("c_wall",TRUE,TRUE,14,14,FALSE,FALSE,TRUE)
	override_roof_icon = "l3_barrel"
/obj/structure/vehicleparts/frame/l3/lf/cc
	w_front = list("c_wall",FALSE,TRUE,14,14,FALSE,FALSE,TRUE)
	w_left = list("c_wall",TRUE,TRUE,14,14,FALSE,FALSE,TRUE)
	override_roof_icon = "l3cc_barrel"
/obj/structure/vehicleparts/frame/l3/rf
	w_front = list("c_wall",FALSE,TRUE,14,14,FALSE,FALSE,TRUE)
	w_right = list("c_wall",FALSE,TRUE,14,14,FALSE,FALSE,TRUE)

/obj/structure/vehicleparts/frame/l3/lc
	w_front = list("l3_turret",TRUE,TRUE,14,14,FALSE,FALSE,TRUE)
	w_left = list("c_wall",TRUE,TRUE,14,14,FALSE,FALSE)
	override_frame_icon = "l3_turret"
/obj/structure/vehicleparts/frame/l3/rc
	w_front = list("l3_driver_port",TRUE,TRUE,14,14,FALSE,FALSE)
	w_right = list("c_door",FALSE,TRUE,14,14,TRUE,TRUE)
	override_frame_icon = "l3_driver_port"
/obj/structure/vehicleparts/frame/l3/lb
	w_left = list("c_wall",TRUE,TRUE,14,14,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,8,8,FALSE,FALSE)
/obj/structure/vehicleparts/frame/l3/rb
	w_right = list("c_wall",TRUE,TRUE,14,14,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,8,8,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/front
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/bonnetcenter
	w_front = list("c_armoredfront",FALSE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/back
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/bootleft
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_door",TRUE,TRUE,0,0.1,TRUE,TRUE)
/obj/structure/vehicleparts/frame/car/bootright
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_door",TRUE,TRUE,0,0.1,TRUE,TRUE)
/obj/structure/vehicleparts/frame/car/bootleft/closed
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/bootright/closed
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/bootcenter
	w_back = list("c_door",TRUE,TRUE,0,0.1,TRUE,TRUE)
/obj/structure/vehicleparts/frame/car/left
	name = "wood frame"
	desc = "A wood vehicle frame."
	icon_state = "frame_wood"
	flammable = TRUE
	resistance = 90
	noroof = TRUE
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/right
	name = "wood frame"
	desc = "A wood vehicle frame."
	icon_state = "frame_wood"
	flammable = TRUE
	resistance = 90
	noroof = TRUE
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/left/armored
	name = "wood frame"
	desc = "A wood vehicle frame."
	icon_state = "frame_wood"
	flammable = TRUE
	resistance = 90
	noroof = TRUE
	w_left = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/right/armored
	name = "wood frame"
	desc = "A wood vehicle frame."
	icon_state = "frame_wood"
	flammable = TRUE
	resistance = 90
	noroof = TRUE
	w_right = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/left/metal
	name = "steel frame"
	desc = "A steel vehicle frame."
	icon_state = "frame_steel"
	flammable = TRUE
	resistance = 150
	noroof = FALSE
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/left/metalreinforced
	name = "steel frame"
	desc = "A steel vehicle frame."
	icon_state = "frame_steel"
	flammable = TRUE
	resistance = 150
	noroof = FALSE
	w_left = list("c_wall",TRUE,TRUE,30,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/right/metal
	name = "steel frame"
	desc = "A steel vehicle frame."
	icon_state = "frame_steel"
	flammable = TRUE
	resistance = 150
	noroof = FALSE
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/rb
	w_right = list("c_windoweddoor",TRUE,TRUE,5,0.1,TRUE,TRUE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/lb
	w_left = list("c_windoweddoor",TRUE,TRUE,5,0.1,TRUE,TRUE)
	w_back = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/rf
	w_right = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_front = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/lf
	w_left = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)
	w_front = list("c_wall",TRUE,TRUE,0,0.1,FALSE,FALSE)

/obj/structure/vehicleparts/frame/car/rb/armored
	w_right = list("c_windoweddoor",TRUE,TRUE,5,30,TRUE,TRUE)
	w_back = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/lb/armored
	w_left = list("c_windoweddoor",TRUE,TRUE,5,30,TRUE,TRUE)
	w_back = list("c_wall",TRUE,TRUE,10,0.1,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/rf/armored
	w_right = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)
	w_front = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/lf/armored
	w_left = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)
	w_front = list("c_wall",TRUE,TRUE,10,30,FALSE,FALSE)

/// Empty hook for adding walls. Does nothing by default.
/obj/structure/vehicleparts/frame/proc/adding_walls()

// TRUE when the given wall side of this frame is still empty.
/// Returns TRUE when no wall has been built on the given side.
/obj/structure/vehicleparts/frame/proc/wall_side_free(side)
	switch (side)
		if ("left")
			return w_left[1] == ""
		if ("right")
			return w_right[1] == ""
		if ("front")
			return w_front[1] == ""
		if ("back")
			return w_back[1] == ""
	return FALSE

// Re-checks a wall build after its prompts and takes the material in one step.
/// Uses cost from stack S held by H to pay for a wall on side. Returns the result, or FALSE if the payment is invalid.
/obj/structure/vehicleparts/frame/proc/pay_for_wall(obj/item/stack/S, mob/living/human/H, side, cost)
	if (QDELETED(src) || QDELETED(S) || QDELETED(H) || H.incapacitated() || S.loc != H || !within_reach(src, H))
		return FALSE
	if (cost <= 0 || !wall_side_free(side))
		return FALSE
	return S.use(cost)

/obj/structure/vehicleparts/frame/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!I || !H)
		return
	if (fit_composite_panel(I, H)) // composite_armour.dm
		return
	if (istype (I, /obj/item/stack/material/steel))
		var/obj/item/stack/material/steel/S = I
		var/list/optlist = list("Cancel")
		if (w_left[1] == "")
			optlist += "left"
		if (w_right[1] == "")
			optlist += "right"
		if (w_front[1] == "")
			optlist += "front"
		if (w_back[1] == "")
			optlist += "back"

		if (optlist.len <= 1)
			return

		var/choice1 = WWinput(H, "Which side to add a wall?", "Wall Creation", "Cancel", optlist)
		var/choice2 = 0
		if (choice1 == "Cancel")
			return
		else
			choice2 = player_input(H, "How thick should the armor be? 1 steel = 10mm. 0 to 200mm.", null, null, "num", null, FALSE)
			if (!isnum(choice2))
				return
			else if (choice2 <= 0)
				return
			else if (choice2 > 200)
				return
			else if (choice2/10 > S.amount)
				to_chat(H, "<span class='warning'>Not enough steel!</span>")
				return

		var/choice3 = WWinput(H, "Which type of wall?", "Wall Creation", "Cancel", list("Cancel","wall","door","armoredfront","window","windshield"))
		if (choice3 == "Cancel")
			return
		// The prompts sleep: pay only if the steel, the side and the builder are
		// still valid now, so a lagged repeat click cannot build or pay twice.
		if (!pay_for_wall(S, H, choice1, choice2/10))
			to_chat(H, "<span class='warning'>You can no longer build that wall.</span>")
			return

		if (choice1 == "left")
			if (choice3 == "door")
				w_left = list("c_door",TRUE,TRUE,choice2,choice2,TRUE,TRUE)
			else
				w_left = list("c_[choice3]",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		else if (choice1 == "right")
			if (choice3 == "door")
				w_right = list("c_door",TRUE,TRUE,choice2,choice2,TRUE,TRUE)
			else
				w_right = list("c_[choice3]",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		else if (choice1 == "front")
			if (choice3 == "door")
				w_front = list("c_door",TRUE,TRUE,choice2,choice2,TRUE,TRUE)
			else
				w_front = list("c_[choice3]",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		else if (choice1 == "back")
			if (choice3 == "door")
				w_back = list("c_door",TRUE,TRUE,choice2,choice2,TRUE,TRUE)
			else
				w_back = list("c_[choice3]",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		update_icon()
	else
		..()
var/global/list/license_plate_numbers = list()

/obj/structure/vehicleparts/license_plate
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "license_plate_us"
	name = "license plate"
	desc = "A vehicle registration plate."
	layer = 12.1
	var/reg_number = "000"
	var/centered = FALSE
	var/front = FALSE
	LAZY_VAR(/obj/structure/vehicleparts/axis, axis)
	var/do_not_initiate = FALSE
	New()
		..()
		spawn(20)
		if (!do_not_initiate && axis && axis.reg_number != "000")
			reg_number = axis.reg_number
			name = "[reg_number]"
			desc = "A vehicle registration plate reading <b>[reg_number]</b>."
			update_icon()
		update_icon()
	update_icon()
		if (centered) //centered plates (for even number width vehicles) should be put on the LEFT side
			switch(dir)
				if (NORTH)
					if (front)
						pixel_x = 16
						pixel_y = 26
					else
						pixel_x = 16
						pixel_y = 2
				if (SOUTH)
					if (front)
						pixel_x = -16
						pixel_y = -26
					else
						pixel_x = -16
						pixel_y = -2
				if (WEST)
					if (front)
						pixel_x = 2
						pixel_y = 16
					else
						pixel_x = 27
						pixel_y = 16
				if (EAST)
					if (front)
						pixel_x = -2
						pixel_y = -16
					else
						pixel_x = -27
						pixel_y = -16
		else
			switch(dir)
				if (NORTH)
					if (front)
						pixel_x = 0
						pixel_y = 26
					else
						pixel_x = 0
						pixel_y = 2
				if (SOUTH)
					if (front)
						pixel_x = 0
						pixel_y = -26
					else
						pixel_x = 0
						pixel_y = -2
				if (WEST)
					if (front)
						pixel_x = 2
						pixel_y = 0
					else
						pixel_x = 27
						pixel_y = 0
				if (EAST)
					if (front)
						pixel_x = -2
						pixel_y = 0
					else
						pixel_x = -27
						pixel_y = 0
		// The far end of a double-decker is out of sight behind her upper deck.
		var/obj/structure/vehicleparts/frame/F = locate(/obj/structure/vehicleparts/frame) in loc // any storey: a vehicle's frame takes the whole tile
		layer = (F?.upper_deck && dir == (front ? NORTH : SOUTH)) ? 10.5 : initial(layer)
/obj/structure/vehicleparts/license_plate/us
	icon_state = "license_plate_us"
/obj/structure/vehicleparts/license_plate/us/front
	icon_state = "license_plate_us"
	front = TRUE
/obj/structure/vehicleparts/license_plate/us/centered
	icon_state = "license_plate_us"
	centered = TRUE
/obj/structure/vehicleparts/license_plate/us/centered/front
	icon_state = "license_plate_us"
	front = TRUE
	centered = TRUE

/obj/structure/vehicleparts/license_plate/eu
	icon_state = "license_plate_eur"
/obj/structure/vehicleparts/license_plate/eu/front
	icon_state = "license_plate_eur"
	front = TRUE
/obj/structure/vehicleparts/license_plate/eu/centered
	icon_state = "license_plate_eur"
	centered = TRUE
/obj/structure/vehicleparts/license_plate/eu/centered/front
	icon_state = "license_plate_eur"
	front = TRUE
	centered = TRUE

/obj/structure/vehicleparts/license_plate/nl
	icon_state = "license_plate_nl"
/obj/structure/vehicleparts/license_plate/nl/front
	icon_state = "license_plate_nl"
	front = TRUE
/obj/structure/vehicleparts/license_plate/nl/centered
	icon_state = "license_plate_nl"
	centered = TRUE
/obj/structure/vehicleparts/license_plate/nl/centered/front
	icon_state = "license_plate_nl"
	front = TRUE
	centered = TRUE

/obj/structure/vehicleparts/license_plate/ru_mil
	icon_state = "license_plate_ru_mil"
/obj/structure/vehicleparts/license_plate/ru_mil/front
	icon_state = "license_plate_ru_mil"
	front = TRUE
/obj/structure/vehicleparts/license_plate/ru_mil/centered
	icon_state = "license_plate_ru_mil"
	centered = TRUE
/obj/structure/vehicleparts/license_plate/ru_mil/centered/front
	icon_state = "license_plate_ru_mil"
	front = TRUE
	centered = TRUE

/obj/structure/vehicleparts/axis
	var/reg_number = "000"

/// Generates a unique random license plate for this vehicle and records it.
/obj/structure/vehicleparts/axis/proc/new_number()
	var/tempnum = 0
	tempnum = "[pick(alphabet_uppercase)][pick(alphabet_uppercase)][pick(alphabet_uppercase)] [rand(0,9)][rand(0,9)][rand(0,9)]"
	if (tempnum in license_plate_numbers)
		new_number()
		return
	else
		reg_number = tempnum
		license_plate_numbers += tempnum
		return

