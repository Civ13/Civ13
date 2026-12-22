// The bodies of modular cars.
//
// A car of frames is drawn as one car: a bonnet, a windscreen, a cabin and a
// boot or a bed, with rounded corners, instead of a box of wall strips. The
// pictures are cut into tiles by tests/sprites/create_car_bodies.py; what a
// frame shows depends on its row, the rows before and after it, its column and
// its outer wall, so every full rectangle of frames comes out whole however the
// players lay it out. The walls stay what they were: they stop, open and break
// as before, and a hole or an open door is marked on the body.
//
// People aboard see the body cut open (a frame overlay), everyone else sees it
// closed (the frame's roof image). Ships, aircraft, tracked and armoured
// vehicles with sheets of their own, buses and half-built cars keep the older
// wall pictures (frame_icons.dm).

#define VEHICLE_BODY_LAYER 10          // the cut open body, where the walls are drawn
#define VEHICLE_BODY_ROOF_LAYER 10.6   // the closed body over it, under lamps and roof guns
#define VEHICLE_BODY_DAMAGE_LAYER 10.7 // holes and open doors, over both
#define VEHICLE_BODY_WHEEL_DROP -20    // near-side wheels of a car seen from the side sit up in the arches
#define VEHICLE_BODY_PLATED 20

// What a frame draws, by index.
#define BODY_STYLE 1
#define BODY_STATE 2
#define BODY_CORNER 3 // which trimmed floor it stands on, such as "lf", or null
#define BODY_OUTER 4  // the sides that are the car's outside
#define BODY_BED 5    // an open bed: nothing to lift off

/obj/structure/vehicleparts/axis
	/// Frame = what it draws, for a car drawn as one body, or null.
	var/tmp/list/body_looks = null
	/// How many components the car had when body_looks was worked out.
	var/tmp/body_count = 0
	var/tmp/body_pending = FALSE

/obj/structure/vehicleparts/frame
	/// The walls and roof this frame last told its car about.
	var/tmp/body_key = null

/// Returns the sheet with a body style, cut open for the people aboard or closed.
/proc/vehicle_body_sheet(style, open)
	switch (style)
		if ("plain")
			return open ? 'icons/obj/vehicles/car_bodies/plain_open.dmi' : 'icons/obj/vehicles/car_bodies/plain.dmi'
		if ("armour")
			return open ? 'icons/obj/vehicles/car_bodies/armour_open.dmi' : 'icons/obj/vehicles/car_bodies/armour.dmi'
		if ("piccolino")
			return open ? 'icons/obj/vehicles/car_bodies/piccolino_open.dmi' : 'icons/obj/vehicles/car_bodies/piccolino.dmi'
		if ("quattroporte")
			return open ? 'icons/obj/vehicles/car_bodies/quattroporte_open.dmi' : 'icons/obj/vehicles/car_bodies/quattroporte.dmi'
		if ("erstenklasse")
			return open ? 'icons/obj/vehicles/car_bodies/erstenklasse_open.dmi' : 'icons/obj/vehicles/car_bodies/erstenklasse.dmi'
		if ("falcon")
			return open ? 'icons/obj/vehicles/car_bodies/falcon_open.dmi' : 'icons/obj/vehicles/car_bodies/falcon.dmi'
		if ("wyoming")
			return open ? 'icons/obj/vehicles/car_bodies/wyoming_open.dmi' : 'icons/obj/vehicles/car_bodies/wyoming.dmi'
		if ("toyota")
			return open ? 'icons/obj/vehicles/car_bodies/toyota_open.dmi' : 'icons/obj/vehicles/car_bodies/toyota.dmi'
		if ("shinobu")
			return open ? 'icons/obj/vehicles/car_bodies/shinobu_open.dmi' : 'icons/obj/vehicles/car_bodies/shinobu.dmi'
		if ("kazoku")
			return open ? 'icons/obj/vehicles/car_bodies/kazoku_open.dmi' : 'icons/obj/vehicles/car_bodies/kazoku.dmi'
		if ("volle")
			return open ? 'icons/obj/vehicles/car_bodies/volle_open.dmi' : 'icons/obj/vehicles/car_bodies/volle.dmi'
	return null

/// Returns TRUE when a body style has a picture for this state.
/proc/vehicle_body_has(style, state)
	var/static/list/known
	LAZYINITLIST(known)
	var/list/states = known[style]
	if (!states)
		var/sheet = vehicle_body_sheet(style, FALSE)
		if (!sheet)
			return FALSE
		states = list()
		for (var/name in icon_states(sheet))
			states[name] = TRUE
		known[style] = states
	return states["[state]_p"]

/// Returns the shared picture of one layer of a body tile: "p" paint, tinted, or "t" glass and trim.
/proc/vehicle_body_image(style, state, part, open, heading, tint)
	var/static/list/made
	LAZYINITLIST(made)
	var/key = "[style]|[state]|[part]|[open]|[heading]|[tint]"
	var/image/I = made[key]
	if (!I)
		I = image(icon = vehicle_body_sheet(style, open), icon_state = "[state]_[part]", layer = VEHICLE_BODY_LAYER, dir = heading)
		if (part == "p")
			I.color = tint
		else
			I.appearance_flags |= RESET_COLOR
			// Over the paint: on the roof image the trim is an overlay, and takes its place from that.
			I.layer = open ? VEHICLE_BODY_LAYER + 0.01 : FLOAT_LAYER
		made[key] = I
	return I

/// Returns the shared mark of a hole or an open door on the side of a tile toward d.
/proc/vehicle_body_mark(mark, d)
	var/static/list/made
	LAZYINITLIST(made)
	var/image/I = made["[mark][d]"]
	if (!I)
		I = image(icon = 'icons/obj/vehicles/car_bodies/damage.dmi', icon_state = mark, layer = VEHICLE_BODY_DAMAGE_LAYER, dir = d)
		made["[mark][d]"] = I
	return I

/// Returns the world direction a side of a frame faces when the vehicle heads heading.
/proc/vehicle_body_side_dir(side, heading)
	switch (side)
		if ("front")
			return heading
		if ("back")
			return turn(heading, 180)
		if ("left")
			return turn(heading, 90)
	return turn(heading, -90)

/// Returns TRUE when this frame's walls may be drawn as part of a car body.
/obj/structure/vehicleparts/frame/proc/takes_body_art()
	return normal_icon == 'icons/obj/vehicles/vehicleparts.dmi' && !override_frame_icon && !upper_deck && mwheel?.ntype != "track" && !findtext(w_front[1], "type9") && !findtext(w_back[1], "type9") && !findtext(w_front[1], "l3_")

/obj/structure/vehicleparts/frame/ship/takes_body_art()
	return FALSE

/obj/structure/vehicleparts/frame/car/aircraft/takes_body_art()
	return FALSE

/// Returns TRUE when this frame is an open bed rather than a cabin with its roof lifted.
/obj/structure/vehicleparts/frame/proc/body_bed()
	return (noroof && !removesroof) || findtext(override_roof_icon, "truckback")

/// Returns TRUE when the front wall of this frame is a windscreen.
/obj/structure/vehicleparts/frame/proc/body_windscreen()
	return findtext(w_front[1], "windshield") || findtext(w_front[1], "window") || findtext(w_front[1], "armoredfront")

/// Returns the letter for the outer wall on side of a frame in a row of this role: w plain, g window, d door, x glazed door, p planks.
/obj/structure/vehicleparts/frame/proc/body_side_code(side, role)
	if (role == "d")
		return findtext(icon_state, "frame_wood") ? "p" : "w"
	if (role != "c")
		return "w"
	var/list/wall = wall_list(side)
	var/name = wall[1]
	// A works car's doors are part of its picture; what opens is a door with a window.
	if (name == "none")
		return wall[6] ? "x" : "w"
	if (findtext(name, "door"))
		return findtext(name, "window") ? "x" : "d"
	return (findtext(name, "window") || findtext(name, "windshield") || findtext(name, "glass")) ? "g" : "w"

/// Returns the body style for a car with this front row of frames.
/proc/vehicle_body_style(list/front)
	var/obj/structure/vehicleparts/frame/F = front[1]
	var/list/path = splittext("[F.type]", "/")
	var/at = path.Find("car")
	var/make = (at && at < path.len) ? path[at + 1] : null
	switch (make)
		if ("van")
			return "volle"
		if ("umek")
			return "erstenklasse"
		if ("piccolino", "quattroporte", "falcon", "wyoming", "toyota", "shinobu", "kazoku")
			return make
	// Plates this thick (millimetres) have slits instead of windows.
	for (F as anything in front)
		if (F.w_front[4] >= VEHICLE_BODY_PLATED)
			return "armour"
	return "plain"

/// Returns the role of every row, front to back, as one string: b bonnet, c cabin, d open bed, t boot. grid is a list of rows of frames, left to right.
/proc/vehicle_body_roles(list/grid)
	var/obj/structure/vehicleparts/frame/F
	var/cabin = 1
	for (var/i in 2 to grid.len)
		for (F as anything in grid[i])
			if (F.body_windscreen())
				cabin = i
		if (cabin > 1)
			break
	var/list/roles = list()
	var/bed = FALSE
	for (var/i in 1 to grid.len)
		if (i > cabin && !bed)
			for (F as anything in grid[i])
				if (F.body_bed())
					bed = TRUE
		roles += i < cabin ? "b" : bed ? "d" : "c"
	// The last row is a boot when it is walled off from the seats and has no door or window at its sides.
	if (!bed && grid.len > cabin)
		var/list/last = grid[grid.len]
		var/list/seats = grid[grid.len - 1]
		var/obj/structure/vehicleparts/frame/L = last[1]
		var/obj/structure/vehicleparts/frame/R = last[last.len]
		if (L.body_side_code("left", "c") == "w" && R.body_side_code("right", "c") == "w")
			var/walled = FALSE
			for (F as anything in last)
				if (F.w_front[1] != "" || (F.w_back[6] && F.w_back[1] == "c_door") || (F.loc && (storey_locate(/obj/structure/table/carboot, F.loc, F))))
					walled = TRUE
			for (F as anything in seats)
				if (F.w_back[1] != "")
					walled = TRUE
			if (walled)
				roles[grid.len] = "t"
	return jointext(roles, "")

/// Returns frame = what it draws for a car laid out as grid (rows front to back, each left to right), or null when it is not one closed body.
/proc/vehicle_body_plan(list/grid)
	if (grid.len < 2)
		return null
	var/list/front = grid[1]
	var/wide = front.len
	if (wide < 2)
		return null
	var/roles = vehicle_body_roles(grid)
	var/style = vehicle_body_style(front)
	. = list()
	for (var/i in 1 to grid.len)
		var/list/row = grid[i]
		var/role = copytext(roles, i, i + 1)
		var/rows = "[i > 1 ? copytext(roles, i - 1, i) : "n"][role][i < grid.len ? copytext(roles, i + 1, i + 2) : "n"]"
		for (var/j in 1 to wide)
			var/obj/structure/vehicleparts/frame/F = row[j]
			if (!istype(F) || !F.takes_body_art())
				return null
			var/list/outer = list()
			var/column = "m"
			var/code = "w"
			if (j == 1 || j == wide)
				var/side = j == 1 ? "left" : "right"
				column = j == 1 ? "l" : "r"
				outer += side
				code = F.body_side_code(side, role)
				var/list/wall = F.wall_list(side)
				if (wall[1] == "")
					return null
			var/corner = null
			if (i == 1)
				outer += "front"
				corner = "[j == 1 ? "l" : j == wide ? "r" : "c"]f"
				if (F.w_front[1] == "")
					return null
			else if (i == grid.len)
				corner = "[j == 1 ? "l" : j == wide ? "r" : "c"]b"
				if (F.w_back[1] != "")
					outer += "back"
				else if (role != "d")
					return null
			else if (role == "c" && copytext(roles, i - 1, i) == "b")
				outer += "front" // the windscreen
			var/state = "[rows]_[column][code]"
			if (!vehicle_body_has(style, state))
				// A works car altered by hand: its own style has no such part.
				style = "plain"
				if (!vehicle_body_has(style, state))
					return null
				for (var/seen in .)
					.[seen][BODY_STYLE] = style
			.[F] = list(style, state, corner, outer, role == "d")

/// Notes that the car's frames or walls changed: its body is worked out again in a moment, once a moving car's frames all stand in place.
/obj/structure/vehicleparts/axis/proc/body_changed()
	if (body_pending || QDELETED(src))
		return
	body_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(body_refresh)), 1)

/// Works out what every frame draws and redraws those that changed.
/obj/structure/vehicleparts/axis/proc/body_refresh()
	body_pending = FALSE
	body_count = components.len
	// A boat has a hull of her own (ships/hull_shape.dm).
	if (locate(/obj/structure/vehicleparts/frame/ship) in components)
		hull_shape_refresh()
		return
	var/list/before = body_looks
	var/list/grid = body_grid()
	body_looks = grid ? vehicle_body_plan(grid) : null
	if (!before && !body_looks)
		return
	for (var/obj/structure/vehicleparts/frame/F in components)
		F.update_icon()

/// Returns the car's frames as rows from the front, each from its left side, or null when they are not a full rectangle.
/obj/structure/vehicleparts/axis/proc/body_grid()
	var/list/frames = list()
	var/x1 = INFINITY
	var/y1 = INFINITY
	var/x2 = 0
	var/y2 = 0
	var/heading = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!isturf(F.loc))
			return null
		if (!F.takes_body_art())
			return null
		heading = F.dir
		frames["[F.x],[F.y]"] = F
		x1 = min(x1, F.x)
		y1 = min(y1, F.y)
		x2 = max(x2, F.x)
		y2 = max(y2, F.y)
	if (!frames.len || !(heading in list(NORTH, SOUTH, EAST, WEST)) || (x2 - x1 + 1) * (y2 - y1 + 1) != frames.len)
		return null
	var/along_y = heading == NORTH || heading == SOUTH
	var/rows = along_y ? y2 - y1 + 1 : x2 - x1 + 1
	var/wide = along_y ? x2 - x1 + 1 : y2 - y1 + 1
	. = list()
	for (var/i in 0 to rows - 1)
		var/list/row = list()
		for (var/j in 0 to wide - 1)
			switch (heading)
				if (NORTH)
					row += frames["[x1 + j],[y2 - i]"]
				if (SOUTH)
					row += frames["[x2 - j],[y1 + i]"]
				if (EAST)
					row += frames["[x2 - i],[y2 - j]"]
				if (WEST)
					row += frames["[x1 + i],[y1 + j]"]
		. += list(row)

/// Returns what this frame draws as part of its car's body, or null for the older wall pictures.
/obj/structure/vehicleparts/frame/proc/body_look()
	if (!axis || !takes_body_art())
		return null
	var/key = "[w_front[1]]|[w_back[1]]|[w_left[1]][w_left[6]]|[w_right[1]][w_right[6]]|[w_front[4] >= VEHICLE_BODY_PLATED]|[noroof && !removesroof]"
	if (key != body_key || axis.body_count != axis.components.len)
		body_key = key
		axis.body_changed()
	return axis.body_looks?[src]

/// Puts the floor of a frame at the end of a car on its trimmed picture, so it stays inside the rounded corners, or back on the square one.
/obj/structure/vehicleparts/frame/proc/body_floor(corner)
	if (initial(icon_state) != "frame_steel")
		return
	icon_state = (corner && icon == 'icons/obj/vehicles/vehicleparts.dmi') ? "frame_steel_corner_[corner]" : "frame_steel"

/// Returns how far below its tile a near-side wheel is drawn on a car seen from the side: up in the wheel arch.
/obj/structure/vehicleparts/frame/proc/body_wheel_drop()
	return VEHICLE_BODY_WHEEL_DROP

/// Draws this frame's part of its car's body.
/obj/structure/vehicleparts/frame/proc/draw_body(list/look)
	var/style = look[BODY_STYLE]
	var/state = look[BODY_STATE]
	var/tint = override_color || axis.color
	overlays += vehicle_body_image(style, state, "p", TRUE, dir, tint)
	overlays += vehicle_body_image(style, state, "t", TRUE, dir)
	// Closed, for everyone who isn't aboard. A lifted bonnet or boot lid shows what is under it.
	if (noroof && !look[BODY_BED])
		roof = image(icon = icon, loc = src, icon_state = "", layer = 1)
	else
		roof = image(icon = vehicle_body_sheet(style, FALSE), loc = src, icon_state = "[state]_p", layer = VEHICLE_BODY_ROOF_LAYER, dir = dir)
		roof.color = tint
		roof.overlays += vehicle_body_image(style, state, "t", FALSE, dir)
		add_roof_lights()
	for (var/side in list("front", "back", "left", "right"))
		var/list/wall = wall_list(side)
		if (wall[1] == "")
			continue
		var/toward = vehicle_body_side_dir(side, dir)
		if (side in look[BODY_OUTER])
			if (wall[5] <= 0)
				overlays += vehicle_body_mark("hole", toward)
			else if (wall[6] && wall[7])
				overlays += vehicle_body_mark("gap", toward)
		else if (copytext(wall[1], 1, 3) == "c_" && wall[1] != "c_thin")
			// A partition inside the car.
			var/image/I = image(icon = wall[5] <= 0 ? broken_icon : normal_icon, icon_state = wall[1], layer = VEHICLE_BODY_LAYER - 0.1, dir = toward)
			I.color = tint
			overlays += I

/// Returns coords = list(look, frame colour) for the body of a car a project lays out facing south, or null.
/proc/vehicle_project_body_plan(list/layout)
	var/list/frames = list()
	var/wide = 0
	var/rows = 0
	for (var/coords in layout)
		var/list/C = splittext(coords, ",")
		for (var/path in layout[coords])
			if (!ispath(path, /obj/structure/vehicleparts/frame))
				continue
			wide = max(wide, text2num(C[1]))
			rows = max(rows, text2num(C[2]))
			frames[coords] = path
	if (!frames.len || frames.len != wide * rows)
		return null
	var/list/grid = list()
	var/list/at = list()
	for (var/y in 1 to rows)
		var/list/row = list()
		for (var/x = wide, x >= 1, x--)
			var/path = frames["[x],[y]"]
			var/obj/structure/vehicleparts/frame/F = new path(null)
			F.should_save = FALSE
			at[F] = "[x],[y]"
			row += F
		grid += list(row)
	var/list/plan = vehicle_body_plan(grid)
	if (plan)
		. = list()
		for (var/F in plan)
			.[at[F]] = plan[F]
	for (var/F in at)
		qdel(F)

/// Returns the pictures of one tile of a finished body facing south, cut open so the parts under it show.
/proc/vehicle_project_body_images(list/look, tint)
	return list(vehicle_body_image(look[BODY_STYLE], look[BODY_STATE], "p", TRUE, SOUTH, tint), vehicle_body_image(look[BODY_STYLE], look[BODY_STATE], "t", TRUE, SOUTH))

#undef VEHICLE_BODY_LAYER
#undef VEHICLE_BODY_WHEEL_DROP
#undef VEHICLE_BODY_ROOF_LAYER
#undef VEHICLE_BODY_DAMAGE_LAYER
#undef VEHICLE_BODY_PLATED
#undef BODY_STYLE
#undef BODY_STATE
#undef BODY_CORNER
#undef BODY_OUTER
#undef BODY_BED
