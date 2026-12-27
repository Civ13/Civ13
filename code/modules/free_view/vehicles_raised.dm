// Cars that stand up on a tilted screen (tilt.dm).
//
// A car is drawn from above, one frame a tile, and its roof is a picture sent to each player (vehicles.dm). On a tilted
// screen every frame is a low box instead, made from the walls it has: its own picture is the hood, its roof is lifted over
// the seats, and the sides come from icons/effects/tilt_cars.dmi (tests/sprites/create_car_sides.py). So a side that has been
// smashed is a gap here too. A door that stands open leaves its sill and posts, and hangs out at its front edge.
//
// Whoever sits in it sees it without its roof and glass, as they do from above. For everybody else its roof goes over all that
// is inside: people are in the order of the rest at once, and while one can see in, through an open door or a side that is
// gone, there are also a floor, the insides of the far sides and what lies and stands in it. Its seats are models (models.dm).
//
// A car whose make (body_make) has pictures of its own in there, with that name in front, gets those: the Lodge rover does.
//
// Only cars and trucks are drawn so. What the frames of tanks, ships, trains and aircraft look like from the side isn't known.
//
// The county's cars that nobody has touched (outbreak/cars.dm) have no frames. They keep what tilt_car_look() said of
// the ones they are pictures of.

#define CAR_BODY 13 // pixels from the ground to the hood
#define CAR_ROOF 25 // and to the roof
#define CAR_EDGE 15.5 // from a tile's middle to a car's side
#define CAR_SIDE_SHADE "#b4b4b4"
#define CAR_FLOOR 3 // from the ground to the floor
#define CAR_FLOOR_COLOUR "#1e1e21"
#define CAR_DOOR 26 // how long a door is,
#define CAR_DOOR_WIDE 65 // how many degrees it stands open,
#define CAR_DOOR_HINGE 14 // how far its hinges are from the middle of the tile, toward the front,
#define CAR_DOOR_ROWS 0.45 // and how many rows it is nearer or farther than its tile
// Where the parts over the seats go among those of a tile (TILT_THINGS): over whoever sits or stands inside, whose layer makes that 1.3 and a bit, and under those on the roof.
#define CAR_PART_SIDE 1.28
#define CAR_PART_ROOF 1.35
#define CAR_PART_FAR -0.5 // a side facing away
// Places in what tilt_car_look() returns.
#define CAR_LOOK_SIDES 1
#define CAR_LOOK_LID 2
#define CAR_LOOK_COVERED 3
#define CAR_LOOK_PAINT 4
#define CAR_LOOK_KEY 5
#define CAR_LOOK_INTO 6

/// Returns what this part of a car looks like standing up, or null when it isn't one that is drawn so: list(direction as text = pictures on that side,
/// the icon on top or null, whether that is a roof over seats, its paint, a text that is another one when anything of it is, whether one can see into it).
/obj/structure/proc/tilt_car_look()
	return null

/// Returns whether this vehicle stands up on a tilted screen.
/obj/structure/vehicleparts/axis/proc/tilt_stands()
	return FALSE

/obj/structure/vehicleparts/axis/car/tilt_stands()
	return !tipped

/obj/structure/vehicleparts/frame/car/aircraft/tilt_car_look()
	return null

/obj/structure/vehicleparts/frame/tilt_car_look()
	if (!axis || !axis.tilt_stands() || storey_of(src) || !isturf(loc))
		return null
	var/list/sides = list()
	var/open = tilt_car_open()
	var/low = open || tilt_car_low()
	var/wheel = mwheel && !mwheel.broken
	var/column = w_left[1] != "" ? "l" : "r"
	var/row = "" // of its roof
	for (var/side in list("front", "back", "left", "right"))
		var/way = side == "front" ? dir : side == "back" ? turn(dir, 180) : turn(dir, side == "left" ? 90 : -90)
		var/obj/structure/vehicleparts/frame/next = tilt_car_next(way)
		var/ends = !next || next.tilt_car_open() || next.tilt_car_low()
		if (ends && (side == "front" || side == "back"))
			row += side == "front" ? "f" : "b"
		if (next)
			// Inside the car only the glass over a hood or a boot stands up, and the whole back of a cab over an open bed.
			if (!low && next.tilt_car_open())
				sides["[way]"] = list(tilt_car_name("body"), tilt_car_name("glass"))
			else if (!low && ends)
				sides["[way]"] = list(tilt_car_name("windshield"))
			continue
		var/list/wall = wall_list(side)
		if (!wall || wall[1] == "")
			continue
		if (wall[7])
			if (!low && (side == "left" || side == "right"))
				sides["[way]"] = list("doorway")
			continue
		var/list/pictures = list()
		var/outer = (w_left[1] != "" ? turn(dir, 90) : turn(dir, -90)) == turn(way, 90) ? "r" : "l"
		switch (side)
			if ("front")
				pictures += "front_[outer]"
			if ("back")
				pictures += "back_[outer]"
			else
				pictures += wheel ? "wheel" : (wall[6] || findtext(wall[1], "door") ? "door" : "body")
		if (!low)
			var/name = wall[1]
			var/glass = name == "none" || findtext(name, "window") || findtext(name, "windshield") || findtext(name, "door") || findtext(name, "glass")
			pictures += glass && !findtext(name, "armored") ? "glass" : "solid"
		for (var/i in 1 to pictures.len)
			pictures[i] = tilt_car_name(pictures[i])
		sides["[way]"] = pictures
	var/icon/lid = null
	if (!open)
		var/own = "roof_[row || "m"][column]_[dir]"
		lid = low ? tilt_car_lid(src, roof) : tilt_car_name(own) == own ? axis.tilt_roof() : tilt_car_side(list(tilt_car_name(own)), istext(axis.color) ? axis.color : "#ffffff")
	var/paint = istext(axis.color) ? axis.color : "#8a8a8a"
	var/into = !low && axis.tilt_seen_into()
	return list(sides, lid, !low, paint, "[json_encode(sides)]\ref[lid][low][paint][into]", into)

/// Returns whether one can see into this car from outside: a side of it over the seats is open or gone.
/obj/structure/vehicleparts/axis/proc/tilt_seen_into()
	if (tilt_into_at == world.time)
		return tilt_into
	tilt_into_at = world.time
	tilt_into = FALSE
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!isturf(F.loc) || F.tilt_car_open() || F.tilt_car_low())
			continue
		for (var/side in list("front", "back", "left", "right"))
			var/way = side == "front" ? F.dir : side == "back" ? turn(F.dir, 180) : turn(F.dir, side == "left" ? 90 : -90)
			var/list/wall = F.wall_list(side)
			if (!F.tilt_car_next(way) && (!wall || wall[1] == "" || wall[7]))
				tilt_into = TRUE
				return TRUE
	return FALSE

/obj/structure/vehicleparts/axis/var/tmp/tilt_into = FALSE // what tilt_seen_into() found
/obj/structure/vehicleparts/axis/var/tmp/tilt_into_at = -1 // and when
/obj/structure/vehicleparts/axis/var/tmp/icon/tilt_roof_icon = null // the same for tilt_roof()
/obj/structure/vehicleparts/axis/var/tmp/tilt_roof_at = -1

/// Returns the roof over all of this car's seats, as one icon for each of its tiles: the lightest of the colours their own have.
/obj/structure/vehicleparts/axis/proc/tilt_roof()
	if (tilt_roof_at == world.time)
		return tilt_roof_icon
	tilt_roof_at = world.time
	tilt_roof_icon = null
	var/lightest = -1
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!isturf(F.loc) || F.tilt_car_open() || F.tilt_car_low())
			continue
		var/list/made = tilt_car_roof(F.roof, F.dir)
		if (made[2] > lightest)
			lightest = made[2]
			tilt_roof_icon = made[1]
	return tilt_roof_icon

/// Draws this car anew at once in every tilted view near it: a door of it has just opened or shut.
/obj/structure/vehicleparts/axis/proc/tilt_show()
	tilt_into_at = -1
	tilt_roof_at = -1
	var/turf/T = get_turf(src)
	if (!T || !tilt_stands())
		return
	for (var/client/C in clients)
		var/datum/free_view/V = C.view_squash == 1 ? null : C.free_view
		var/turf/centre = V ? C.creature_depth_centre() : null
		if (centre && centre.z == T.z && get_dist(centre, T) <= C.creature_depth_radius() + 4)
			V.car_show(src)

/// Draws car A, which this view shows already, as it is now, with the seats and things in it.
/datum/free_view/proc/car_show(obj/structure/vehicleparts/axis/A)
	var/list/fresh = list()
	var/list/gone = list()
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/seen = sides_seen()
	var/list/hidden = owner.los_presenter?.images
	var/list/inside = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (!solids[F] || !isturf(F.loc))
			continue
		solid_look(F, TILT_SHAPE_CAR, seen, solids, angles, each, list(), fresh, gone, FALSE)
		for (var/obj/O in F.loc) // any storey: the car stands on the ground
			if (!hidden?[O] && (isitem(O) || istype(O, /obj/structure/bed/chair)))
				inside += O
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh
	for (var/obj/O as anything in inside)
		var/list/pic = shown[O]
		if (!(pic && pic[FREE_PIC_STANDS]) == !under_vehicle_roof(O)) // it lies flat only while the roof hides it
			hide_thing(O)
			show_thing(O)

/// Returns the frame of a standing car whose roof is over T, or null.
/proc/tilt_car_over(turf/T)
	if (!isturf(T))
		return null
	for (var/obj/structure/vehicleparts/frame/F in T) // any storey: cars stand on the ground
		if (F.loc != T) // a car rolling by pixels reaches over into this tile
			continue
		if (F.axis?.tilt_stands() && !storey_of(F) && !istype(F, /obj/structure/vehicleparts/frame/car/aircraft) && !F.tilt_car_open() && !F.tilt_car_low())
			return F
	return null

/// Returns whether A, on tile T under a vehicle's roof, is drawn as what stands is, for the car to cover: people always, and seats and loose things while one can see in.
/datum/free_view/proc/stands_in_car(atom/movable/A, turf/T)
	if (owner.view_squash == 1 || !(ismob(A) || isitem(A) || istype(A, /obj/structure/bed/chair)))
		return FALSE
	var/obj/structure/vehicleparts/frame/F = tilt_car_over(T)
	return F && (ismob(A) || F.axis.tilt_seen_into())

/// Returns the picture "name" of a car in icons/effects/tilt_cars.dmi, or the one the make of this frame's car has of its own.
/obj/structure/vehicleparts/frame/proc/tilt_car_name(name)
	var/make = axis?.body_make
	if (!make)
		return name
	LAZYINITLIST(tilt_car_cache)
	var/list/known = tilt_car_cache["names"]
	if (!known)
		known = list()
		for (var/state in icon_states('icons/effects/tilt_cars.dmi'))
			known[state] = TRUE
		tilt_car_cache["names"] = known
	return known["[make]_[name]"] ? "[make]_[name]" : name

/// Returns the frame of this car on the next tile that way, or null. A car rolling by pixels reaches over into the tile ahead, which then has this
/// very frame in its contents too: it would pass for the next one, and the car would lose that side until it has rolled on.
/obj/structure/vehicleparts/frame/proc/tilt_car_next(way)
	var/turf/T = get_step(src, way)
	for (var/obj/structure/vehicleparts/frame/F in T) // any storey: the car stands on the ground
		if (F.loc == T && F.axis == axis)
			return F
	return null

/// Returns whether nothing is over this frame: the bed of a truck.
/obj/structure/vehicleparts/frame/proc/tilt_car_open()
	return noroof || findtext(override_roof_icon, "truckback") || !roof || !roof.icon || !roof.icon_state || findtext(roof.icon_state, " ") == 1

/// Returns whether what is over this frame is a hood or the lid of a boot, and no roof.
/obj/structure/vehicleparts/frame/proc/tilt_car_low()
	var/obj/structure/vehicleparts/frame/behind = tilt_car_next(turn(dir, 180))
	if (behind && findtext(behind.w_front[1], "windshield"))
		return TRUE
	return (locate(/obj/structure/table/carboot) in loc) && !(locate(/obj/structure/bed/chair) in loc) // any storey: the car stands on the ground

var/global/list/tilt_car_cache = null // lazy: what it is made of = the icon

/// Returns the picture of frame F from above with its roof on it, as one icon.
/proc/tilt_car_lid(obj/structure/vehicleparts/frame/F, image/roof)
	var/icon/under = tilt_drawn(F, F.dir)
	LAZYINITLIST(tilt_car_cache)
	var/key = "\ref[under]\ref[roof.icon][roof.icon_state][roof.color][F.dir]"
	. = tilt_car_cache[key]
	if (.)
		return
	var/icon/I = icon(tilt_drawn_part(roof.icon, roof.icon_state, roof.color, F.dir))
	I.Blend(under, ICON_UNDERLAY)
	tilt_car_cache[key] = I
	return I

/// Returns the roof over a car's seats as list(one icon, how light it is). Seen from above its picture has the side windows in it, and here they stand
/// below its edge, so the whole tile takes the colour that most of the middle of it has.
/proc/tilt_car_roof(image/roof, dir)
	LAZYINITLIST(tilt_car_cache)
	var/key = "roof\ref[roof.icon][roof.icon_state][roof.color][dir]"
	. = tilt_car_cache[key]
	if (.)
		return
	var/icon/I = icon(tilt_drawn_part(roof.icon, roof.icon_state, roof.color, dir))
	var/list/found = list()
	for (var/x in list(4, 10, 16, 23, 29))
		for (var/y in list(4, 10, 16, 23, 29))
			var/colour = I.GetPixel(x, y)
			if (length(colour) == 7) // glass is see-through and has nine
				found[colour] = found[colour] + 1
	var/most = null
	for (var/colour in found)
		if (!most || found[colour] > found[most])
			most = colour
	if (most)
		I = icon('icons/effects/tilt_cars.dmi', "roof_paint")
		I.Blend(most, ICON_MULTIPLY)
	. = list(I, most ? GetRedPart(most) + GetGreenPart(most) + GetBluePart(most) : 0)
	tilt_car_cache[key] = .

/// Returns the side of a car in this paint made of these pictures, as one icon.
/proc/tilt_car_side(list/pictures, paint)
	LAZYINITLIST(tilt_car_cache)
	var/key = "[jointext(pictures, "+")][paint]"
	. = tilt_car_cache[key]
	if (.)
		return
	var/icon/I = icon('icons/effects/tilt_cars.dmi', "[pictures[1]]_paint")
	for (var/n in 2 to pictures.len)
		I.Blend(icon('icons/effects/tilt_cars.dmi', "[pictures[n]]_paint"), ICON_OVERLAY)
	I.Blend(paint, ICON_MULTIPLY)
	for (var/picture in pictures)
		I.Blend(icon('icons/effects/tilt_cars.dmi', picture), ICON_OVERLAY)
	tilt_car_cache[key] = I
	return I

/// Returns whether A is a part of a car that stands up: a frame, or what a frame's sides show already.
/proc/tilt_car_part(obj/structure/A)
	if (istype(A, /obj/structure/vehicleparts/movement))
		var/obj/structure/vehicleparts/movement/W = A
		return W.axis?.tilt_stands()
	if (istype(A, /obj/structure/vehicleparts/license_plate))
		var/obj/structure/vehicleparts/frame/F = locate() in A.loc // any storey: plates are on the frame they stand on
		return F?.axis?.tilt_stands()
	if (istype(A, /obj/structure/vehicleparts/frame))
		var/obj/structure/vehicleparts/frame/F = A
		return F.axis?.tilt_stands() && !storey_of(F) && !istype(F, /obj/structure/vehicleparts/frame/car/aircraft)
	return !!A.tilt_car_look()

/// Returns whether A is the engine or the fuel tank under the hood of a car that stands up on a tilted screen. The hood is lifted there, and they would show below it.
/proc/tilt_car_covers(atom/A)
	if (!istype(A, /obj/structure/engine) && !istype(A, /obj/item/weapon/reagent_containers/glass/barrel/fueltank))
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in A.loc) // any storey: the car stands on the ground
		if (F.loc == A.loc && tilt_car_part(F) && !F.tilt_car_open() && F.tilt_car_low())
			return TRUE
	return FALSE

/// Returns whether this player sees into A, a part of a car: they sit in it, or nothing is over it.
/datum/free_view/proc/car_opened(obj/structure/A)
	if (!istype(A, /obj/structure/vehicleparts/frame))
		return FALSE
	var/obj/structure/vehicleparts/frame/F = A
	return F.tilt_car_open() || (!F.tilt_car_low() && !roofed[F.loc])

/// Returns a text that is another one when A, a part of a car, has to be drawn anew.
/datum/free_view/proc/car_key(obj/structure/A)
	var/list/look = A.tilt_car_look()
	var/lean = tilt_lean(A)
	return look ? "[look[CAR_LOOK_KEY]][car_opened(A)][!!swings[A]][lean ? sides_seen(lean) : ""]" : "-"

/// Returns the pieces of A, a part of a car.
/datum/free_view/proc/car_pieces(obj/structure/A, seen, lift, storey)
	var/list/look = A.tilt_car_look()
	if (!look)
		return list(blank_piece(A))
	. = list()
	var/opened = car_opened(A)
	var/covered = look[CAR_LOOK_COVERED]
	var/into = look[CAR_LOOK_INTO] && !opened
	var/lean = tilt_lean(A)
	if (lean)
		seen = sides_seen(lean) // turned a little on its course, a car seen from the front shows one of its long sides too
	var/wide = lean || swings[A] ? VEHICLE_TILT_SEAM_SCALE : 1 // tiles that lie askew would show the ground between them
	if (!opened && look[CAR_LOOK_LID])
		. += list(solid_piece(A, look[CAR_LOOK_LID], "", "#ffffff", flat_place(0, 0, wide, wide), lift + (covered ? CAR_ROOF : CAR_BODY), 0, storey, covered ? CAR_PART_ROOF : 0.02, 0, TRUE))
	if (into)
		. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", CAR_FLOOR_COLOUR, flat_place(0, 0, wide, wide), lift + CAR_FLOOR, 0, storey, -0.9))
	var/list/sides = look[CAR_LOOK_SIDES]
	for (var/side in sides)
		var/way = text2num(side)
		var/list/pictures = sides[side]
		var/doorway = pictures[1] == "doorway"
		if (doorway)
			. += list(car_door(A, way, look[CAR_LOOK_PAINT], seen & way, lift, storey))
		if (!opened && !(seen & way) && !swings[A]) // a side that ends up facing away starts a turn in sight; what it hides behind covers it then
			if (!into)
				continue
			if (!doorway)
				pictures = list("inner")
		else if (opened && doorway)
			pictures = list("sill")
		else if (opened)
			pictures = findtext(pictures[1], "windshield") ? list("dash") : pictures.Copy(1, 2) // no glass before the faces of who sits there
		var/x = way == EAST ? 1 : way == WEST ? -1 : 0
		var/y = way == NORTH ? 1 : way == SOUTH ? -1 : 0
		var/list/place = upright_place(x * CAR_EDGE, y * CAR_EDGE, -y * wide, x * wide)
		var/part = car_side_part(A, lean ? tilt_place_turned(place, lean) : place, seen & way ? CAR_PART_SIDE : CAR_PART_FAR)
		. += list(solid_piece(A, tilt_car_side(pictures, look[CAR_LOOK_PAINT]), "", x ? CAR_SIDE_SHADE : "#ffffff", place, lift, 32, storey, part))
	if (!length(.))
		. += list(solid_piece(A, 'icons/effects/tilt_cars.dmi', "none", null, flat_place(0, 0), lift, 0, storey, 0))

/// Returns the piece of the open door on side way of A: it hangs out by its hinges, at its front edge. near: whether that side faces the viewer.
/datum/free_view/proc/car_door(obj/structure/A, way, paint, near, lift, storey)
	var/fx = A.dir == EAST ? 1 : A.dir == WEST ? -1 : 0 // the way the car faces,
	var/fy = A.dir == NORTH ? 1 : A.dir == SOUTH ? -1 : 0
	var/ox = way == EAST ? 1 : way == WEST ? -1 : 0 // the way out,
	var/oy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/s = sin(CAR_DOOR_WIDE)
	var/c = cos(CAR_DOOR_WIDE)
	var/x = ox * s - fx * c // from its hinges along it,
	var/y = oy * s - fy * c
	var/outside = (ox * c + fx * s) * sin(quarter) + (oy * c + fy * s) * cos(quarter) < 0 // and whether its outside faces the viewer
	return solid_piece(A, tilt_car_side(list(outside ? "leaf" : "leaf_in"), paint), "", outside ? "#ffffff" : CAR_SIDE_SHADE, upright_place(ox * CAR_EDGE + fx * CAR_DOOR_HINGE + x * CAR_DOOR / 2, oy * CAR_EDGE + fy * CAR_DOOR_HINGE + y * CAR_DOOR / 2, x * CAR_DOOR / 32, y * CAR_DOOR / 32), lift, 32, storey, 0, near ? CAR_DOOR_ROWS : -CAR_DOOR_ROWS)

/// Returns the part of its tile's order that the piece of A at place goes by: rest, but for a side while the car is drawn turning the one for the way it is drawn facing now. An open door keeps its own.
/datum/free_view/proc/car_side_part(atom/A, list/place, rest)
	var/back = place.len == 4 && rest && abs(rest) < 2 && istype(A, /obj/structure/vehicleparts/frame) ? swung_back(A) : 0
	return !back ? rest : tilt_faces_viewer(tilt_place_turned(place, back), depth_bearing - quarter) ? CAR_PART_SIDE : CAR_PART_FAR

/// Returns TRUE when A is a part of a car that stands on a tilted screen, whose wheels are left off its floor.
/datum/free_view/proc/lying_wheels_off(atom/A)
	var/obj/structure/vehicleparts/frame/F = A
	return owner && owner.view_squash != 1 && istype(F) && F.mwheel && F.axis?.tilt_stands() ? TRUE : FALSE

/// Returns the pieces drawn on A that lie on the ground with it. On a tilted screen a car's wheels stand in its sides, so they are left off its floor.
/datum/free_view/proc/lying_pieces(atom/A)
	if (!lying_wheels_off(A))
		return A.overlays
	. = list()
	for (var/image/piece as anything in A.overlays)
		if (piece.layer != VEHICLE_WHEEL_LAYER)
			. += piece

/// Returns how many pixels higher a tilted view shows somebody on top of D, a frame of a vehicle, than the flat map does: a car stands up there.
/proc/tilt_deck_over(obj/structure/D)
	var/list/look = istype(D, /obj/structure/vehicleparts/frame) ? D.tilt_car_look() : null
	return look ? (look[CAR_LOOK_COVERED] ? CAR_ROOF : CAR_BODY) - VEHICLE_DECK_PIXEL_Y : 0

/// Returns how much higher than the flat map does a tilted view shows A because of the vehicle they are on top of.
/proc/tilt_on_deck(mob/A)
	return ismob(A) && los_on_vehicle_deck(A) ? tilt_deck_over(A.vehicle_deck) : 0

#undef CAR_BODY
#undef CAR_ROOF
#undef CAR_EDGE
#undef CAR_SIDE_SHADE
#undef CAR_LOOK_SIDES
#undef CAR_LOOK_LID
#undef CAR_LOOK_COVERED
#undef CAR_LOOK_PAINT
#undef CAR_LOOK_KEY
#undef CAR_LOOK_INTO
#undef CAR_FLOOR
#undef CAR_FLOOR_COLOUR
#undef CAR_DOOR
#undef CAR_DOOR_WIDE
#undef CAR_DOOR_HINGE
#undef CAR_PART_SIDE
#undef CAR_PART_ROOF
#undef CAR_PART_FAR
#undef CAR_DOOR_ROWS
