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
		movemento = image(icon=mwheel.icon, loc=src, icon_state=mwheel.icon_state, layer=VEHICLE_WHEEL_LAYER, dir=mwheel.dir)
		// Worn and failing wheels and tracks look it (vehicle_wear.dm).
		mwheel.add_wear_overlay(movemento)
		if (mwheel.ntype == "track")
			movemento.color = axis.color
		// The traction engine's plates have her wheels.
		if (mwheel.ntype == "track" || (mwheel.ntype == "wheel" && !body_has_wheels(body)))
			var/list/places = list()
			var/seen = FALSE
			for (var/heading in cardinal)
				var/list/at = running_gear_place(heading, body)
				places += list(at)
				if (at)
					seen = TRUE
			if (seen)
				overlays += placed_image(movemento, dir, places, initial(pixel_w))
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
				overtracks = image(icon=mwheel.icon, loc=src, icon_state="[mwheel.icon_state]_u", layer=VEHICLE_WHEEL_LAYER, dir=mwheel.dir)
				overtracks.color = ""
		if (overtracks)
			overlays += overtracks

/// Returns where this frame's wheel or track is drawn on a vehicle heading facing, as list(x, y) in pixels off the frame's tile, or null out of sight.
/obj/structure/vehicleparts/frame/proc/running_gear_place(facing, list/body)
	var/list/corners = axis.corners // right front, left front, right back, left back
	if (mwheel.ntype == "track")
		var/reach = 32
		if (istype(mwheel, /obj/structure/vehicleparts/movement/tracks/mtlb/) || istype(mwheel, /obj/structure/vehicleparts/movement/tracks/m113))
			reach = 28
		else if (istype(mwheel, /obj/structure/vehicleparts/movement/tracks/bmd2/))
			reach = 20
		var/ahead = 0
		if (corners[1] == src || corners[2] == src)
			ahead = reach
		else if (corners[3] == src || corners[4] == src)
			ahead = -reach
		switch (facing)
			if (NORTH)
				return list(0, ahead)
			if (SOUTH)
				return list(0, -ahead)
			if (WEST)
				return list(-ahead, 0)
		return list(ahead, 0)
	var/x = 0
	var/y = 0
	var/right = corners[1] == src || corners[3] == src
	var/left = corners[2] == src || corners[4] == src
	switch (facing)
		if (NORTH)
			x = right ? 16 : left ? -16 : 0
		if (SOUTH)
			x = right ? -16 : left ? 16 : 0
		// From the side, the near wheels.
		if (WEST)
			y = left ? (body ? body_wheel_drop() : -22) : 0
		if (EAST)
			y = right ? (body ? body_wheel_drop() : -22) : 0
	// The wheels on the far side are out of sight behind the body.
	if (body && !x && !y)
		return null
	return list(x, y)

/// Draws the emergency lights on the roof of this frame.
/obj/structure/vehicleparts/frame/proc/add_roof_lights()
	if (!lights || noroof)
		return
	var/image/IMG = image(icon=normal_icon, icon_state="[lights.atype]_lights[lights.on ? "_on" : ""]", layer=11.1, dir=src.dir)
	IMG.color = "#FFFFFF"
	// Over the line between two frames; the picture is drawn half as large again, and its place with it.
	var/aside = lights.centered ? 0 : 11
	placed_image(IMG, dir, list(list(aside, 0), list(-aside, 0), list(0, -aside), list(0, aside)), initial(pixel_w) + roof.pixel_w)
	IMG.transform = matrix(1.5, 0, 0, 0, 1.5, 0)
	roof.overlays += IMG
