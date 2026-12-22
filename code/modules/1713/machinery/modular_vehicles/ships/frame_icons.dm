/obj/structure/vehicleparts/frame/ship/update_icon()
	overlays.Cut()
	if (!axis)
		dir = 1
	hull_shape_check()

	if (!noroof && axis)
		roof = image(icon=normal_icon, loc=src, icon_state="[prefix]boat2", layer=11)
		roof.overlays.Cut()
	else
		roof = image(icon=icon, loc=src, icon_state="", layer=1)
		roof.overlays.Cut()
	draw_ship_side(w_front, dir)
	draw_ship_side(w_back, turn(dir, 180))
	draw_ship_side(w_left, turn(dir, 90))
	draw_ship_side(w_right, turn(dir, -90))

/// Draws one side of this ship frame on the edge it stands on. A side shot through shows the hole.
/obj/structure/vehicleparts/frame/ship/proc/draw_ship_side(list/side, edge)
	if (side[1] == "")
		return
	var/through = side[5] <= 0
	var/sheet = through ? broken_icon : normal_icon
	var/state = "[prefix][side[1]]"
	// The plain sides are in the frames' own sheet. A bow ramp is not.
	if (side[1] in list("boat_port0", "boat_port1", "boat_port2"))
		sheet = 'icons/obj/vehicles/boat_frames.dmi'
		if (through)
			state = "[prefix]boat_broken"
	overlays += image(icon = sheet, icon_state = state, layer = 10, dir = edge)
