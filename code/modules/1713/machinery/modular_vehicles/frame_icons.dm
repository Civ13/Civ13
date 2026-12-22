/obj/structure/vehicleparts/frame/update_icon()
	..()
	// What each wall held new, for mending (vehicle_wear.dm).
	note_wall_full()
	overlays.Cut()
	// A holed fuel tank drips (vehicle_wear.dm).
	if (leaking_tank())
		overlays += image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state="fuel_leak", layer=VEHICLE_EDGE_OVERLAY_LAYER)
	// Headlights and a jacked corner (vehicle_electrics.dm).
	add_electrics_overlays()
	// A padlock through the wheel (vehicle_part_locks.dm).
	add_wheel_lock_overlay()
	var/ticon = normal_icon
	if (!axis)
		dir = 1
	// A car drawn as one body (vehicle_body_art.dm).
	var/list/body = body_look()
	// A tank's hull has its floor and its running gear in its own pictures (vehicle_armour_art.dm).
	var/hull = vehicle_hull_look(body)
	hull_floor(hull || body_has_wheels(body))
	if (axis && mwheel && !hull)
		if (broken)
			icon = broken_icon
		else
			icon = normal_icon
		movemento = image(icon=mwheel.icon, loc=src, icon_state=mwheel.icon_state, layer=6, dir=mwheel.dir)
		// Worn and failing wheels and tracks look it (vehicle_wear.dm).
		mwheel.add_wear_overlay(movemento)
		if (mwheel.ntype == "track")
			movemento.color = axis.color
			var/_offset = 32
			if (istype(mwheel, /obj/structure/vehicleparts/movement/tracks/mtlb/) || istype(mwheel, /obj/structure/vehicleparts/movement/tracks/m113))
				_offset = 28
			else if (istype(mwheel, /obj/structure/vehicleparts/movement/tracks/bmd2/))
				_offset = 20
			if (axis.corners[1] == src || axis.corners[2] == src)
				switch(dir)
					if (NORTH)
						movemento.pixel_x = 0
						movemento.pixel_y = _offset
					if (SOUTH)
						movemento.pixel_x = 0
						movemento.pixel_y = -_offset
					if (WEST)
						movemento.pixel_x = -_offset
						movemento.pixel_y = 0
					if (EAST)
						movemento.pixel_x = _offset
						movemento.pixel_y = 0
			else if (axis.corners[3] == src || axis.corners[4] == src)
				switch(dir)
					if (NORTH)
						movemento.pixel_x = 0
						movemento.pixel_y = -_offset
					if (SOUTH)
						movemento.pixel_x = 0
						movemento.pixel_y = _offset
					if (WEST)
						movemento.pixel_x = _offset
						movemento.pixel_y = 0
					if (EAST)
						movemento.pixel_x = -_offset
						movemento.pixel_y = 0
			overlays += image_place_turns(movemento)
		else if (mwheel.ntype == "wheel")
			switch(dir)
				if (NORTH)
					if (axis.corners[1] == src || axis.corners[3] == src) // Right side
						movemento.pixel_x = 16
						movemento.pixel_y = 0
					else if (axis.corners[2] == src || axis.corners[4] == src) // Left side
						movemento.pixel_x = -16
						movemento.pixel_y = 0
				if (SOUTH)
					if (axis.corners[1] == src || axis.corners[3] == src) // Right side
						movemento.pixel_x = -16
						movemento.pixel_y = 0
					else if (axis.corners[2] == src || axis.corners[4] == src) // Left side
						movemento.pixel_x = 16
						movemento.pixel_y = 0
				if (WEST)
					if (axis.corners[2] == src || axis.corners[4] == src) // Show near-side (Left) wheels
						movemento.pixel_x = 0
						movemento.pixel_y = body ? body_wheel_drop() : -22
				if (EAST)
					if (axis.corners[1] == src || axis.corners[3] == src) // Show near-side (Right) wheels
						movemento.pixel_x = 0
						movemento.pixel_y = body ? body_wheel_drop() : -22
			// From the side, the wheels on the far side are out of sight behind the body.
			if (!body || (!body_has_wheels(body) && (movemento.pixel_x || movemento.pixel_y)))
				overlays += image_place_turns(movemento)
	if (!hull && !body_has_wheels(body))
		body_floor(body ? body[3] : null)
	if (body)
		draw_body(body)
		return
	if (!noroof && axis)
		roof = image(icon=icon, loc=src, icon_state="roof_steel[rand(1,4)]", layer=10)
		roof.overlays.Cut()
	else
		roof = image(icon=icon, loc=src, icon_state="", layer=1)
		roof.overlays.Cut()
	var/turf/T = get_turf(src)
	if (!noroof)
		for(var/obj/structure/turret/TR in T) // any storey: the vehicle frame carries its whole tile
			TR.update_icon()
		for (var/obj/CC in T) // any storey: the vehicle frame carries its whole tile
			if (istype(CC, /obj/structure/bed/chair/drivers) && istype(axis, /obj/structure/vehicleparts/axis/heavy))
				roof.icon_state = "roof_steel_hatch_driver"
			else if (istype(CC, /obj/structure/bed/chair) && istype(axis, /obj/structure/vehicleparts/axis/heavy))
				roof.icon_state = "roof_steel_hatch"
			else if (istype(CC, /obj/structure/engine) && istype(axis, /obj/structure/vehicleparts/axis/heavy))
				roof.icon_state = "roof_steel_exhaust"
			else if (istype(CC, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) && istype(axis, /obj/structure/vehicleparts/axis/heavy))
				roof.icon_state = "roof_steel_closedhatch"
		if (axis)
			if (broken)
				ticon = broken_icon
			else
				ticon = normal_icon
		if (axis)
			if (axis.vehicle_type == "apc")
				roof = image(icon=icon, loc=src, icon_state=replacetext(src.icon_state,"frame","roof"), layer=10.1)// This code parts needs adjustment in case layering issues re-appear
			else
				roof = image(icon=icon, loc=src, icon_state=replacetext(src.icon_state,"frame","roof"), layer=9.9)
		else
			roof = image(icon=icon, loc=src, icon_state=replacetext(src.icon_state,"frame","roof"), layer=9.9)

		if (override_roof_icon)
			roof.icon_state = override_roof_icon
			roof.layer = 11
		if (override_color)
			roof.color = override_color
		else
			if (axis && axis.color && roof)
				roof.color = axis.color
	var/override_applied = FALSE
	switch (dir)
		if (NORTH)
			if (w_left[1] != "")
				if (w_left[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_left[1]]"
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=WEST)
				if (w_left.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_right[1] != "")
				if (w_right[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_right[1]]"
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=EAST)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=EAST)
				if (w_right.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_front[1] != "")
				if (w_front[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_front[1]]"
				if (override_frame_icon && !override_applied)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=NORTH)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=NORTH)
				if (w_front.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_back[1] != "")
				if (w_back[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_back[1]]"
				if (override_frame_icon)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10.5, dir=SOUTH)
				if (w_back.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1

		//Front-Right, Front-Left, Back-Right,Back-Left; FR, FL, BR, BL
			ticon = normal_icon

		if (SOUTH)
			if (w_left[1] != "")
				if (w_left[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_left[1]]"
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=EAST)
				if (w_left.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_right[1] != "")
				if (w_right[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_right[1]]"
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=WEST)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=WEST)
				if (w_right.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_front[1] != "")
				if (w_front[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_front[1]]"
				if (override_frame_icon && !override_applied)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=SOUTH)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=SOUTH)
				if (w_front.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_back[1] != "")
				if (w_back[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_back[1]]"
				if (override_frame_icon && !override_applied)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=NORTH)
				if (w_back.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1

		//Front-Right, Front-Left, Back-Right,Back-Left; FR, FL, BR, BL
			ticon = normal_icon

		if (EAST)
			if (w_left[1] != "")
				if (w_left[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_left[1]]"
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=NORTH)
				if (w_left.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_right[1] != "")
				if (w_right[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_right[1]]"
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=SOUTH)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=SOUTH)
				if (w_right.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_front[1] != "")
				if (w_front[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_front[1]]"
				if (override_frame_icon && !override_applied)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=EAST)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=EAST)
				if (w_front.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_back[1] != "")
				if (w_back[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_back[1]]"
				if (override_frame_icon && !override_applied)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=WEST)
				if (w_back.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1

		//Front-Right, Front-Left, Back-Right,Back-Left; FR, FL, BR, BL
			ticon = normal_icon

		if (WEST)
			if (w_left[1] != "")
				if (w_left[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_left[1]]"
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10.5, dir=SOUTH)
				if (w_left.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_right[1] != "")
				if (w_right[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_right[1]]"
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=NORTH)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=NORTH)
				if (w_right.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_front[1] != "")
				if (w_front[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_front[1]]"
				if (override_frame_icon && !override_applied)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1
				if (istype(axis, (/obj/structure/vehicleparts/axis/heavy/bmv1_1)))
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=9, dir=WEST)
				else
					tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=WEST)
				if (w_front.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
			if (w_back[1] != "")
				if (w_back[5]<=0)
					ticon = broken_icon
				else
					ticon = normal_icon
				var/tempstate = "[w_back[1]]"
				if (override_frame_icon && !override_applied)
					tempstate = override_frame_icon
					override_applied = TRUE
				var/image/tmpimg1 = image(icon=ticon, icon_state=tempstate, layer=10, dir=EAST)
				if (w_back.len <= 8)
					if (axis)
						if (override_color)
							tmpimg1.color = override_color
						else
							tmpimg1.color = axis.color
				overlays += tmpimg1
	if (hasoverlay)
		overlays += image(icon=ticon, icon_state=hasoverlay, layer=11, dir=OPPOSITE_DIR(src.dir))
	add_roof_lights()
	if (axis)
		var/image/overtracks = null
		for (var/image/II in overlays)
			if (mwheel && II.icon==mwheel.icon)
				II.color = axis.color
				overtracks = image(icon=mwheel.icon, loc=src, icon_state="[mwheel.icon_state]_u", layer=6, dir=mwheel.dir)
				overtracks.color = ""
		if (overtracks)
			overlays += overtracks

/// Puts image I's pixel offset into its transform, drawn scale times its size, and returns it: a pixel offset stays put on the map while the vehicle is drawn turned.
/proc/image_place_turns(image/I, scale = 1)
	I.transform = matrix(scale, 0, I.pixel_x, 0, scale, I.pixel_y)
	I.pixel_x = 0
	I.pixel_y = 0
	return I

/// Draws the emergency lights on the roof of this frame.
/obj/structure/vehicleparts/frame/proc/add_roof_lights()
	if (!lights || noroof)
		return
	var/image/IMG = image(icon=normal_icon, icon_state="[lights.atype]_lights[lights.on ? "_on" : ""]", layer=11.1, dir=src.dir)
	if (!lights.centered)
		IMG.pixel_x = lights.pixel_x
		IMG.pixel_y = lights.pixel_y
	IMG.color = "#FFFFFF"
	image_place_turns(IMG, 1.5)
	roof.overlays += IMG
