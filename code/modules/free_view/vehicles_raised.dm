// Cars that stand up on a tilted screen (tilt.dm).
//
// A car is drawn from above, one frame a tile, and its roof is a picture sent to each player (vehicles.dm). On a tilted
// screen every frame is a low box instead, made from the walls it has: its own picture is the hood, its roof is lifted over
// the seats, and the sides come from icons/effects/tilt_cars.dmi (tests/sprites/create_car_sides.py). So a side that has been
// smashed or a door that stands open is a gap here too.
//
// Whoever sits in it sees it without its roof and glass, as they do from above, and the seats lie on the ground as before.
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
#define CAR_NEAR 1.5 // the order of a side toward the viewer: before whoever stands or sits behind it
#define CAR_FAR -0.5 // and of one away from them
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
		for (var/i in 1 to pictures.len)
			pictures[i] = tilt_car_name(pictures[i])
		sides["[way]"] = pictures
	var/icon/lid = null
	if (!open)
		var/own = "roof_[row || "m"][column]_[dir]"
		lid = low ? tilt_car_lid(src, roof) : tilt_car_name(own) == own ? tilt_car_roof(roof, dir) : tilt_car_side(list(tilt_car_name(own)), istext(axis.color) ? axis.color : "#ffffff")
	var/paint = istext(axis.color) ? axis.color : "#8a8a8a"
	return list(sides, lid, !low, paint, "[json_encode(sides)]\ref[lid][low][paint]")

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
	var/lean = tilt_lean(A)
	if (lean)
		seen = sides_seen(lean) // turned a little on its course, a car seen from the front shows one of its long sides too
	var/wide = lean || swings[A] ? VEHICLE_TILT_SEAM_SCALE : 1 // tiles that lie askew would show the ground between them
	if (!opened && look[CAR_LOOK_LID])
		. += list(solid_piece(A, look[CAR_LOOK_LID], "", "#ffffff", flat_place(0, 0, wide, wide), lift + (look[CAR_LOOK_COVERED] ? CAR_ROOF : CAR_BODY), 0, storey, 0.02, 0, TRUE))
	var/list/sides = look[CAR_LOOK_SIDES]
	for (var/side in sides)
		var/way = text2num(side)
		if (!opened && !(seen & way) && !swings[A]) // a side that ends up facing away starts a turn in sight; what it hides behind covers it then
			continue
		var/list/pictures = sides[side]
		if (opened)
			pictures = findtext(pictures[1], "windshield") ? list("dash") : pictures.Copy(1, 2) // no glass before the faces of who sits there
		var/x = way == EAST ? 1 : way == WEST ? -1 : 0
		var/y = way == NORTH ? 1 : way == SOUTH ? -1 : 0
		var/list/place = upright_place(x * CAR_EDGE, y * CAR_EDGE, -y * wide, x * wide)
		var/part = car_side_part(A, lean ? tilt_place_turned(place, lean) : place, seen & way ? CAR_NEAR : CAR_FAR)
		. += list(solid_piece(A, tilt_car_side(pictures, look[CAR_LOOK_PAINT]), "", x ? CAR_SIDE_SHADE : "#ffffff", place, lift, 32, storey, part))
	if (!length(.))
		. += list(solid_piece(A, 'icons/effects/tilt_cars.dmi', "none", null, flat_place(0, 0), lift, 0, storey, 0))

/// Returns the part of its tile's order that the piece of A at place goes by: rest, but for a side while the car is drawn turning the one for the way it is drawn facing now.
/datum/free_view/proc/car_side_part(atom/A, list/place, rest)
	var/back = place.len == 4 && istype(A, /obj/structure/vehicleparts/frame) ? swung_back(A) : 0
	return !back ? rest : tilt_faces_viewer(tilt_place_turned(place, back), depth_bearing - quarter) ? CAR_NEAR : CAR_FAR

/// Returns the pieces drawn on A that lie on the ground with it. On a tilted screen a car's wheels stand in its sides, so they are left off its floor.
/datum/free_view/proc/lying_pieces(atom/A)
	var/obj/structure/vehicleparts/frame/F = A
	if (!owner || owner.view_squash == 1 || !istype(F) || !F.mwheel || !F.axis?.tilt_stands())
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
#undef CAR_NEAR
#undef CAR_FAR
#undef CAR_LOOK_SIDES
#undef CAR_LOOK_LID
#undef CAR_LOOK_COVERED
#undef CAR_LOOK_PAINT
#undef CAR_LOOK_KEY
