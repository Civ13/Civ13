
//////////////////////////
//Movable Screen Objects//
//   By RemieRichards	//
//////////////////////////


//Movable Screen Object
//Not tied to the grid, places it's center where the cursor is

/obj/screen/movable
	var/snap2grid = FALSE
	var/moved = FALSE

//Snap Screen Object
//Tied to the grid, snaps to the nearest turf

/obj/screen/movable/snap
	snap2grid = TRUE


/obj/screen/movable/MouseDrop(over_object, src_location, over_location, src_control, over_control, params)
	var/list/PM = params2list(params)

	//No screen-loc information? abort.
	if (!PM || !PM["screen-loc"])
		return

	//Split screen-loc up into X+Pixel_X and Y+Pixel_Y
	var/list/screen_loc_params = splittext(PM["screen-loc"], ",")

	// The pointer counts tiles in the whole view; the edge words below count in the part the player sees (mob_view.dm).
	var/list/pad = usr.client ? usr.client.shown_view_pad() : list(0, 0)
	//Split X+Pixel_X up into list(X, Pixel_X)
	var/list/screen_loc_X = splittext(screen_loc_params[1],":")
	screen_loc_X[1] = encode_screen_X(text2num(screen_loc_X[1]) - pad[1] / 32)
	//Split Y+Pixel_Y up into list(Y, Pixel_Y)
	var/list/screen_loc_Y = splittext(screen_loc_params[2],":")
	screen_loc_Y[1] = encode_screen_Y(text2num(screen_loc_Y[1]) - pad[2] / 32)

	if (snap2grid) //Discard Pixel Values
		screen_loc = "[screen_loc_X[1]],[screen_loc_Y[1]]"

	else //Normalise Pixel Values (So the object drops at the center of the mouse, not 16 pixels off)
		var/pix_X = text2num(screen_loc_X[2]) - 16
		var/pix_Y = text2num(screen_loc_Y[2]) - 16
		screen_loc = "[screen_loc_X[1]]:[pix_X],[screen_loc_Y[1]]:[pix_Y]"

/// Returns half the viewport size along the given axis, rounded.
/obj/screen/movable/proc/screen_half(axis)
	var/list/V = getviewsize(usr.client.shown_view())
	return round(V[axis] / 2)

/// Encodes a numeric screen column X as an edge-relative screen_loc text.
/obj/screen/movable/proc/encode_screen_X(X)
	var/half = screen_half(1)
	if (X > half+1)
		. = "EAST-[half*2 + 1-X]"
	else if (X < half+1)
		. = "WEST+[X-1]"
	else
		. = "CENTER"

/// Decodes an edge-relative screen_loc column text X back into a column number.
/obj/screen/movable/proc/decode_screen_X(X)
	//Find EAST/WEST implementations
	if (findtext(X,"EAST-"))
		var/num = text2num(copytext(X,6)) //Trim EAST-
		if (!num)
			num = FALSE
		. = screen_half(1)*2 + 1 - num
	else if (findtext(X,"WEST+"))
		var/num = text2num(copytext(X,6)) //Trim WEST+
		if (!num)
			num = FALSE
		. = num+1
	else if (findtext(X,"CENTER"))
		. = screen_half(1)+1

/// Encodes a numeric screen row Y as an edge-relative screen_loc text.
/obj/screen/movable/proc/encode_screen_Y(Y)
	var/half = screen_half(2)
	if (Y > half+1)
		. = "NORTH-[half*2 + 1-Y]"
	else if (Y < half+1)
		. = "SOUTH+[Y-1]"
	else
		. = "CENTER"

/// Decodes an edge-relative screen_loc row text Y back into a row number.
/obj/screen/movable/proc/decode_screen_Y(Y)
	if (findtext(Y,"NORTH-"))
		var/num = text2num(copytext(Y,7)) //Trim NORTH-
		if (!num)
			num = FALSE
		. = screen_half(2)*2 + 1 - num
	else if (findtext(Y,"SOUTH+"))
		var/num = text2num(copytext(Y,7)) //Time SOUTH+
		if (!num)
			num = FALSE
		. = num+1
	else if (findtext(Y,"CENTER"))
		. = screen_half(2)+1

//Debug procs
/// Debug verb that spawns a test screen object that snaps to the HUD grid.
/client/proc/test_snap_UI()
	set category = "Debug"
	set name = "Spawn Snap UI Object"
	set desc = "Spawn a test screen object that snaps to the HUD grid."

	var/obj/screen/movable/snap/S = new()
	S.name = "Snap UI Object"
	S.icon = prefs.UI_file
	S.icon_state = "block"
	S.maptext = "Snap"
	S.maptext_width = 64

	var/screen_l = WWinput(src, "Where on the screen? (Formatted as 'X,Y' e.g: '1,1' for bottom left)", "Spawn Snap UI Object", "1,1", "text")
	if (!screen_l)
		return

	S.screen_loc = screen_l

	screen += S
