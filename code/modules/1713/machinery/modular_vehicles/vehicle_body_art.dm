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
// Buses, trucks, rovers and traction engines have bodies of their own in the same
// tiles (tests/sprites/create_special_bodies.py), picked by the make of the frames
// or, where the frames are a car's, by the axis (body_make).
//
// People aboard see the body cut open (a frame overlay), everyone else sees it
// closed (the frame's roof image). Tanks and carriers have hulls of their own
// (vehicle_armour_art.dm). Ships, aircraft and half-built cars keep the older
// wall pictures (frame_icons.dm).

#define VEHICLE_BODY_LAYER 10          // the cut open body, where the walls are drawn
#define VEHICLE_BODY_ROOF_LAYER 10.6   // the closed body over it, under lamps and roof guns
#define VEHICLE_BODY_DAMAGE_LAYER 10.7 // holes and open doors, over both
#define VEHICLE_BODY_BACK_LAYER 4.5    // the back wall of a cabin before an open bed
#define VEHICLE_BODY_WHEEL_DROP -20    // near-side wheels of a car seen from the side sit up in the arches
#define VEHICLE_BODY_PLATED 20
#define VEHICLE_BODY_FOOTPLATE 9       // how far up a traction engine's driver sits, over the back wheels
#define VEHICLE_BODY_NEAR_SEAT 6       // how far in a tank's near seats are, so no feet show under her rounded ends
#define VEHICLE_BODY_FAR_SEAT -8       // and her far ones, so no heads show over a hull that ends short of its tile

// What a frame draws, by index.
#define BODY_STYLE 1
#define BODY_STATE 2
#define BODY_CORNER 3 // which trimmed floor it stands on, such as "lf", or null
#define BODY_OUTER 4  // the sides that are the car's outside
#define BODY_BED 5    // an open bed: nothing to lift off

/obj/structure/vehicleparts/axis
	/// The body style this axis gives its vehicle, whatever frames it is built of, or null.
	var/body_make = null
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
		if ("bus")
			return open ? 'icons/obj/vehicles/car_bodies/bus_open.dmi' : 'icons/obj/vehicles/car_bodies/bus.dmi'
		if ("bus_cover")
			return 'icons/obj/vehicles/car_bodies/bus_cover.dmi'
		if ("isuzu")
			return open ? 'icons/obj/vehicles/car_bodies/isuzu_open.dmi' : 'icons/obj/vehicles/car_bodies/isuzu.dmi'
		if ("kurogane")
			return open ? 'icons/obj/vehicles/car_bodies/kurogane_open.dmi' : 'icons/obj/vehicles/car_bodies/kurogane.dmi'
		if ("rover")
			return open ? 'icons/obj/vehicles/car_bodies/rover_open.dmi' : 'icons/obj/vehicles/car_bodies/rover.dmi'
		if ("lodge")
			return open ? 'icons/obj/vehicles/car_bodies/lodge_open.dmi' : 'icons/obj/vehicles/car_bodies/lodge.dmi'
		if ("traction")
			return open ? 'icons/obj/vehicles/car_bodies/traction_open.dmi' : 'icons/obj/vehicles/car_bodies/traction.dmi'
	return vehicle_hull_sheet(style, open)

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

/// Returns the shared picture of one layer of a body tile: "p" paint, tinted, or "t" glass and trim, and "fp" and "ft" for the same of a floor. shift undoes the offset of a frame whose own sheet has large pictures.
/proc/vehicle_body_image(style, state, part, open, heading, tint, shift = 0)
	var/static/list/made
	LAZYINITLIST(made)
	var/key = "[style]|[state]|[part]|[open]|[heading]|[tint]|[shift]"
	var/image/I = made[key]
	if (!I)
		I = image(icon = vehicle_body_sheet(style, open), icon_state = "[state]_[part]", layer = VEHICLE_BODY_LAYER, dir = heading)
		I.pixel_w = shift
		I.pixel_z = shift
		if (part == "p" || part == "fp")
			I.color = tint
		else
			I.appearance_flags |= RESET_COLOR
			// Over the paint: on the roof image the trim is an overlay, and takes its place from that.
			I.layer = open ? VEHICLE_BODY_LAYER + 0.01 : FLOAT_LAYER
		if (copytext(part, 1, 2) == "f")
			// The back of a Lodge's cabin goes over who sits in there and under the tanks behind it.
			I.layer = style == "lodge" && copytext(state, 2, 3) == "c" ? VEHICLE_BODY_BACK_LAYER : FLOAT_LAYER
		made[key] = I
	return I

/// Returns the shared mark of a hole or an open door on the side of a tile toward d.
/proc/vehicle_body_mark(mark, d, shift = 0)
	var/static/list/made
	LAZYINITLIST(made)
	var/image/I = made["[mark][d]|[shift]"]
	if (!I)
		I = image(icon = 'icons/obj/vehicles/car_bodies/damage.dmi', icon_state = mark, layer = VEHICLE_BODY_DAMAGE_LAYER, dir = d)
		I.pixel_w = shift
		I.pixel_z = shift
		made["[mark][d]|[shift]"] = I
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
	if (vehicle_hull_make(src))
		return TRUE
	return normal_icon == 'icons/obj/vehicles/vehicleparts.dmi' && !override_frame_icon && !findtext(w_front[1], "l3_")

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

/// Returns the body style for a car with this front row of frames, on an axis with this body_make.
/proc/vehicle_body_style(list/front, make_of_axis)
	if (make_of_axis)
		return make_of_axis
	var/obj/structure/vehicleparts/frame/F = front[1]
	var/list/path = splittext("[F.type]", "/")
	var/at = path.Find("car")
	var/make = (at && at < path.len) ? path[at + 1] : null
	switch (make)
		if ("van")
			return "volle"
		if ("umek")
			return "erstenklasse"
		if ("type94")
			return "isuzu"
		if ("type95")
			return "kurogane"
		if ("bus", "piccolino", "quattroporte", "falcon", "wyoming", "toyota", "shinobu", "kazoku")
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

/// Returns frame = what it draws for a car laid out as grid (rows front to back, each left to right) on an axis with this body_make, or null when it is not one closed body.
/proc/vehicle_body_plan(list/grid, make_of_axis)
	if (grid.len < 2)
		return null
	var/list/front = grid[1]
	var/wide = front.len
	if (wide < 2)
		return null
	var/hull = vehicle_hull_style(grid)
	if (hull)
		return vehicle_hull_plan(grid, hull)
	var/roles = vehicle_body_roles(grid)
	var/style = vehicle_body_style(front, make_of_axis)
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
				// The head of a bus's stairs is on her upper deck.
				if (style == "bus" && F.loc && storey_locate(/obj/structure/vehicle_stairs, F.loc, F))
					code = "s"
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
	addtimer(CALLBACK(src, PROC_REF(body_refresh_due)), 1)

/// Works the body out again unless a turn has already done so: it is drawn swinging round by now.
/obj/structure/vehicleparts/axis/proc/body_refresh_due()
	if (body_pending)
		body_refresh()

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
	body_looks = grid ? vehicle_body_plan(grid, body_make) : null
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
	var/key = "[w_front[1]]|[w_back[1]]|[w_left[1]][w_left[6]]|[w_right[1]][w_right[6]]|[w_front[4] >= VEHICLE_BODY_PLATED]|[noroof && !removesroof]|[hull_gear()]"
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

/// Returns TRUE when a body's own pictures have its wheels and floor, as a traction engine's do.
/proc/body_has_wheels(list/look)
	return look && look[BODY_STYLE] == "traction"

/// Returns TRUE when a body has pictures that go under the people and the load on it.
/proc/body_has_floor(list/look)
	return body_has_wheels(look) || (look && look[BODY_STYLE] == "lodge")

/// Returns how far up a seat on a frame that draws look is, on a vehicle facing heading.
/proc/vehicle_body_seat_lift(list/look, heading)
	if (body_has_wheels(look))
		return VEHICLE_BODY_FOOTPLATE
	if (vehicle_hull_look(look))
		. = 0
		for (var/side in look[BODY_OUTER])
			switch (vehicle_body_side_dir(side, heading))
				if (SOUTH)
					return VEHICLE_BODY_NEAR_SEAT
				if (NORTH)
					. = VEHICLE_BODY_FAR_SEAT
		return
	return 0

/obj/structure/bed/chair/fit_airframe()
	var/obj/structure/vehicleparts/frame/F = isturf(loc) ? storey_locate(/obj/structure/vehicleparts/frame, loc, src) : null
	var/lift = F?.axis ? vehicle_body_seat_lift(F.axis.body_looks?[F], F.dir) : 0
	if (!lift)
		return ..()
	airframe_shifted = TRUE
	pixel_x = initial(pixel_x)
	pixel_y = initial(pixel_y) + lift
	if (buckled_mob)
		buckled_mob.pixel_x = pixel_x
		buckled_mob.pixel_y = pixel_y

// A turret keeps its own seats where its crew stands (wheels.dm).
/obj/structure/bed/chair/gunner/fit_airframe()
	if (!turret)
		return ..()

/obj/structure/bed/chair/loader/fit_airframe()
	if (!turret)
		return ..()

/obj/structure/bed/chair/commander/fit_airframe()
	if (!turret)
		return ..()

/// Returns the closed upper storey of a covered bus over a frame that draws look, or null when it is no bus.
/proc/vehicle_body_cover(list/look, heading, tint)
	if (look[BODY_STYLE] != "bus")
		return null
	var/image/I = image(icon = vehicle_body_sheet("bus_cover", FALSE), icon_state = "[look[BODY_STATE]]_p", dir = heading)
	I.color = tint
	I.overlays += vehicle_body_image("bus_cover", look[BODY_STATE], "t", FALSE, heading)
	return I

/// Draws this frame's part of its car's body.
/obj/structure/vehicleparts/frame/proc/draw_body(list/look)
	var/style = look[BODY_STYLE]
	var/state = look[BODY_STATE]
	var/tint = override_color || axis.color
	// Frames with large pictures of their own stand off their tile; the body does not.
	var/shift = -initial(pixel_w)
	var/hull = vehicle_hull_look(look)
	if (hull)
		draw_hull_gear(style, state, shift)
		// A side hatch standing open.
		if (copytext(state, 5) == "d")
			var/list/hatch = wall_list(copytext(state, 4, 5) == "l" ? "left" : "right")
			if (hatch[7])
				state = "[copytext(state, 1, 5)]o"
		// The crew's side has no hatches to tell apart.
		overlays += vehicle_body_image(style, "[copytext(state, 1, 5)]w", "p", TRUE, dir, tint, shift)
		overlays += vehicle_body_image(style, "[copytext(state, 1, 5)]w", "t", TRUE, dir, null, shift)
	else
		if (body_has_floor(look))
			// The plates underfoot, and what stands behind the people or the load on them.
			overlays += vehicle_body_image(style, state, "fp", TRUE, dir, tint)
			overlays += vehicle_body_image(style, state, "ft", TRUE, dir)
		overlays += vehicle_body_image(style, state, "p", TRUE, dir, tint)
		overlays += vehicle_body_image(style, state, "t", TRUE, dir)
	for (var/obj/structure/bed/chair/C in storey_contents(loc, src))
		C.fit_airframe()
	// Closed, for everyone who isn't aboard. A lifted bonnet or boot lid shows what is under it.
	if (noroof && !look[BODY_BED])
		roof = image(icon = icon, loc = src, icon_state = "", layer = 1)
	else
		roof = image(icon = vehicle_body_sheet(style, FALSE), loc = src, icon_state = "[state]_p", layer = VEHICLE_BODY_ROOF_LAYER, dir = dir)
		roof.pixel_w = shift
		roof.pixel_z = shift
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
				overlays += vehicle_body_mark("hole", toward, shift)
			else if (wall[6] && wall[7] && !(hull && (side == "left" || side == "right")))
				overlays += vehicle_body_mark("gap", toward, shift)
		else if (copytext(wall[1], 1, 3) == "c_" && wall[1] != "c_thin")
			// A partition inside the car.
			var/image/I = image(icon = wall[5] <= 0 ? broken_icon : normal_icon, icon_state = wall[1], layer = VEHICLE_BODY_LAYER - 0.1, dir = toward)
			I.color = tint
			overlays += I

/// Draws what is under a tank's or carrier's hull on this frame: the floor and the tracks or tyres.
/obj/structure/vehicleparts/frame/proc/draw_hull_gear(style, state, shift)
	var/place = "[copytext(state, 1, 5)]w"
	var/image/plates = image(icon = vehicle_hull_sheet(style, TRUE), icon_state = "[place]_[broken ? "fx" : "f"]", layer = FLOAT_LAYER, dir = dir)
	plates.pixel_w = shift
	plates.pixel_z = shift
	overlays += plates
	for (var/obj/structure/turret/TR in loc) // any storey: the vehicle frame carries its whole tile
		TR.update_icon()
	if (copytext(state, 4, 5) == "m")
		return
	var/image/gear = image(icon = vehicle_hull_sheet(style, TRUE), icon_state = "[place]_[mwheel?.broken ? "kx" : axis.hull_running ? "km" : "k"]", layer = VEHICLE_BODY_LAYER - 0.02, dir = dir)
	gear.pixel_w = shift
	gear.pixel_z = shift
	// Worn and failing running gear looks it (vehicle_wear.dm).
	mwheel?.add_wear_overlay(gear)
	overlays += gear

/// Returns coords = list(look, frame colour) for the body of a car a project lays out facing south, on an axis with this body_make, or null.
/proc/vehicle_project_body_plan(list/layout, make_of_axis)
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
			for (var/part in layout["[x],[y]"])
				if (ispath(part, /obj/structure/vehicleparts/movement))
					F.planned_gear = ispath(part, /obj/structure/vehicleparts/movement/tracks) ? "track" : "wheel"
			at[F] = "[x],[y]"
			row += F
		grid += list(row)
	var/list/plan = vehicle_body_plan(grid, make_of_axis)
	if (plan)
		. = list()
		for (var/F in plan)
			.[at[F]] = plan[F]
	for (var/F in at)
		qdel(F)

/// Returns the pictures of one tile of a finished body facing south, cut open so the parts under it show.
/proc/vehicle_project_body_images(list/look, tint)
	. = list()
	var/state = look[BODY_STATE]
	if (vehicle_hull_look(look))
		state = "[copytext(state, 1, 5)]w"
		if (copytext(state, 4, 5) != "m")
			. += vehicle_body_image(look[BODY_STYLE], state, "k", TRUE, SOUTH)
	if (body_has_floor(look))
		. += vehicle_body_image(look[BODY_STYLE], state, "fp", TRUE, SOUTH, tint)
		. += vehicle_body_image(look[BODY_STYLE], state, "ft", TRUE, SOUTH)
	. += vehicle_body_image(look[BODY_STYLE], state, "p", TRUE, SOUTH, tint)
	. += vehicle_body_image(look[BODY_STYLE], state, "t", TRUE, SOUTH)

#undef VEHICLE_BODY_LAYER
#undef VEHICLE_BODY_BACK_LAYER
#undef VEHICLE_BODY_WHEEL_DROP
#undef VEHICLE_BODY_ROOF_LAYER
#undef VEHICLE_BODY_DAMAGE_LAYER
#undef VEHICLE_BODY_PLATED
#undef VEHICLE_BODY_FOOTPLATE
#undef VEHICLE_BODY_NEAR_SEAT
#undef VEHICLE_BODY_FAR_SEAT
#undef BODY_STYLE
#undef BODY_STATE
#undef BODY_CORNER
#undef BODY_OUTER
#undef BODY_BED
