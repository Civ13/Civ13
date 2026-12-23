// Cars that stand up on a tilted screen (tilt.dm).
//
// A car is drawn from above, one frame a tile, and its roof is a picture sent to each player (vehicles.dm). On a tilted
// screen every frame is a low box instead, made from the walls it has: its own picture is the hood, its roof is lifted over
// the seats, and the sides come from icons/effects/tilt_cars.dmi (tests/sprites/create_car_sides.py). So a side that has been
// smashed or a door that stands open is a gap here too.
//
// Whoever sits in it sees it without its roof and glass, as they do from above, and the seats lie on the ground as before.
// Only cars and trucks are drawn so. What the frames of tanks, ships, trains and aircraft look like from the side isn't known.
//
// The county's cars that nobody has touched (outbreak/cars.dm) have no frames. They keep what tilt_car_look() said of
// the ones they are pictures of.

#define CAR_BODY 13 // pixels from the ground to the hood
#define CAR_ROOF 25 // and to the roof
#define CAR_EDGE 15.5 // from a tile's middle to a car's side
#define CAR_SIDE_SHADE "#b4b4b4"
// Places in what tilt_car_look() returns.
#define CAR_LOOK_SIDES 1
#define CAR_LOOK_LID 2
#define CAR_LOOK_COVERED 3
#define CAR_LOOK_PAINT 4
#define CAR_LOOK_KEY 5

/// Returns what this part of a car looks like standing up, or null when it isn't one that is drawn so: list(direction as text = pictures on that side,
/// the icon on top or null, whether that is a roof over seats, its paint, a text that is another one when anything of it is).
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
	for (var/side in list("front", "back", "left", "right"))
		var/way = side == "front" ? dir : side == "back" ? turn(dir, 180) : turn(dir, side == "left" ? 90 : -90)
		var/obj/structure/vehicleparts/frame/next = locate() in get_step(src, way) // any storey: the car stands on the ground
		if (next && next.axis != axis)
			next = null
		if (next)
			// Inside the car only the glass over a hood or a boot stands up.
			if (!low && (next.tilt_car_open() || next.tilt_car_low()))
				sides["[way]"] = list("windshield")
			continue
		var/list/wall = wall_list(side)
		if (!wall || wall[1] == "" || wall[7])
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
		sides["[way]"] = pictures
	var/icon/lid = null
	if (!open)
		lid = low ? tilt_car_lid(src, roof) : tilt_car_roof(roof, dir)
	var/paint = istext(axis.color) ? axis.color : "#8a8a8a"
	return list(sides, lid, !low, paint, "[json_encode(sides)]\ref[lid][low][paint]")

/// Returns whether nothing is over this frame: the bed of a truck.
/obj/structure/vehicleparts/frame/proc/tilt_car_open()
	return noroof || findtext(override_roof_icon, "truckback") || !roof || !roof.icon || !roof.icon_state || findtext(roof.icon_state, " ") == 1

/// Returns whether what is over this frame is a hood or the lid of a boot, and no roof.
/obj/structure/vehicleparts/frame/proc/tilt_car_low()
	var/obj/structure/vehicleparts/frame/behind = locate() in get_step(src, turn(dir, 180)) // any storey: the car stands on the ground
	if (behind && behind.axis == axis && findtext(behind.w_front[1], "windshield"))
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

/// Returns the roof over a car's seats as one icon. Seen from above its picture has the side windows in it, and here they stand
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
	tilt_car_cache[key] = I
	return I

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

/// Returns whether this player sees into A, a part of a car: they sit in it, or nothing is over it.
/datum/free_view/proc/car_opened(obj/structure/A)
	if (!istype(A, /obj/structure/vehicleparts/frame))
		return FALSE
	var/obj/structure/vehicleparts/frame/F = A
	return F.tilt_car_open() || (!F.tilt_car_low() && !roofed[F.loc])

/// Returns a text that is another one when A, a part of a car, has to be drawn anew.
/datum/free_view/proc/car_key(obj/structure/A)
	var/list/look = A.tilt_car_look()
	return look ? "[look[CAR_LOOK_KEY]][car_opened(A)]" : "-"

/// Returns the pieces of A, a part of a car.
/datum/free_view/proc/car_pieces(obj/structure/A, seen, lift, storey)
	var/list/look = A.tilt_car_look()
	if (!look)
		return list(blank_piece(A))
	. = list()
	var/opened = car_opened(A)
	if (!opened && look[CAR_LOOK_LID])
		. += list(solid_piece(A, look[CAR_LOOK_LID], "", "#ffffff", flat_place(0, 0), lift + (look[CAR_LOOK_COVERED] ? CAR_ROOF : CAR_BODY), 0, storey, 0.02, 0, TRUE))
	var/list/sides = look[CAR_LOOK_SIDES]
	for (var/side in sides)
		var/way = text2num(side)
		if (!opened && !(seen & way))
			continue
		var/list/pictures = sides[side]
		if (opened)
			if (pictures[1] == "windshield")
				continue
			pictures = pictures.Copy(1, 2) // no glass before the faces of who sits there
		var/x = way == EAST ? 1 : way == WEST ? -1 : 0
		var/y = way == NORTH ? 1 : way == SOUTH ? -1 : 0
		. += list(solid_piece(A, tilt_car_side(pictures, look[CAR_LOOK_PAINT]), "", x ? CAR_SIDE_SHADE : "#ffffff", upright_place(x * CAR_EDGE, y * CAR_EDGE, -y, x), lift, 32, storey, seen & way ? 0.01 : -0.5))
	if (!length(.))
		. += list(solid_piece(A, 'icons/effects/tilt_cars.dmi', "none", null, flat_place(0, 0), lift, 0, storey, 0))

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
