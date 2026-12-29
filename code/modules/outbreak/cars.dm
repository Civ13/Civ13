// Cars left standing about the county (docs/outbreak.md).
//
// A real car is some thirty things (streamed_ground/ground_vehicles.dm), so one
// nobody has touched is not made. The county puts one outbreak_car on each of
// its tiles instead, a prop drawn like that part of the real one. The first
// hand laid on it, or a bullet, builds the car, with everything about it picked
// from the seed and where it stands: paint, wear, fuel, locks and keys.

/// One tile of a planned car is list(kind, tiles from its right side, tiles behind its front, way, x and y of its front right corner).

/// What cars there are, commonest first: list(premade vehicle, tiles long, weight, paints, sort).
/proc/outbreak_car_kinds()
	var/static/list/kinds
	if (!kinds)
		kinds = list(
			list(/obj/effects/premadevehicles/smc/falcon, 4, 26, list("#1b1f1b", "#5a1f1c", "#8a8574"), "everyday"),
			list(/obj/effects/premadevehicles/yamasaki/kazoku, 3, 22, list("#3b3a3a", "#27435e", "#a9a79c"), "everyday"),
			list(/obj/effects/premadevehicles/asno/quattroporte, 3, 18, list("#076007", "#7a2a22"), "everyday"),
			list(/obj/effects/premadevehicles/asno/piccolino, 3, 14, list("#494949", "#a08a2e"), "everyday"),
			list(/obj/effects/premadevehicles/smc/wyoming, 4, 10, list("#392f92", "#4a5a35"), "heavy"),
			list(/obj/effects/premadevehicles/ubermacht/erstenklasse, 4, 6, list("#1b1f1b", "#6d7378"), "sports"),
			list(/obj/effects/premadevehicles/yamasaki/shinobu, 4, 4, list("#7F0000", "#c8c8c0"), "sports"))
	return kinds

/// Returns the number of the kind of car that roll, any whole number, picks.
/proc/outbreak_car_kind(roll)
	roll = roll % 100
	var/number = 0
	for (var/list/kind in outbreak_car_kinds())
		number++
		roll -= kind[3]
		if (roll < 0)
			return number
	return 1

/// Returns the layout of a car kind: "from the right,from the front" as in premade vehicles -> types there.
/proc/outbreak_car_layout(number)
	var/static/list/layouts = list()
	var/key = "[number]"
	if (!layouts[key])
		var/path = outbreak_car_kinds()[number][1]
		var/obj/effects/premadevehicles/P = new path(null, TRUE)
		layouts[key] = list(P.tocreate, P.axis, P.name)
		qdel(P)
	return layouts[key]

/// Returns the tile of a car facing way that is a tiles from its right side and b behind its front, when its front right corner is on x, y.
/proc/outbreak_car_tile(x, y, way, a, b, z)
	var/list/at = outbreak_car_place(x, y, way, a, b)
	return locate(at[1], at[2], z)

/// Returns that tile as list(x, y).
/proc/outbreak_car_place(x, y, way, a, b)
	var/left = turn(way, 90)
	return list(
		x + (left == EAST ? a : (left == WEST ? -a : 0)) + (way == EAST ? -b : (way == WEST ? b : 0)),
		y + (left == NORTH ? a : (left == SOUTH ? -a : 0)) + (way == NORTH ? -b : (way == SOUTH ? b : 0)))

/// Returns where the front right corner of a car facing way is when its lowest tile is x, y, as list(x, y).
/proc/outbreak_car_corner(x, y, way, long)
	switch (way)
		if (NORTH)
			return list(x + 1, y + long - 1)
		if (SOUTH)
			return list(x, y)
		if (EAST)
			return list(x + long - 1, y)
	return list(x, y + 1)

/// Builds a whole car facing way with its front right corner on x, y. Returns its axis, or null.
/proc/outbreak_car_build(number, x, y, z, way, paint)
	var/list/layout = outbreak_car_layout(number)
	var/list/tiles = layout[1]
	var/turf/corner = outbreak_car_tile(x, y, way, 1, 0, z)
	if (!corner)
		return null
	for (var/place in tiles)
		var/list/at = splittext(place, ",")
		var/turf/T = outbreak_car_tile(x, y, way, text2num(at[1]) - 1, text2num(at[2]) - 1, z)
		for (var/path in tiles[place])
			var/obj/O = new path(T)
			O.set_dir(way)
	var/axis_type = layout[2]
	var/obj/structure/vehicleparts/axis/A = new axis_type(corner)
	A.name = layout[3]
	A.color = paint
	var/refusal = A.assemble(way)
	if (refusal)
		log_game("Outbreak: a [A.name] at [x],[y] could not be built: [refusal].")
	return A

/// Returns list(the pictures of one tile of a car as it looks from above to somebody outside it, how that stands up in the 2.5D view).
/proc/outbreak_car_look(number, way, paint, a, b)
	var/static/list/looks = list()
	var/key = "[number],[way],[paint]"
	if (!looks[key])
		// A real one stands for its picture on a corner of the map nobody sees, and is gone before anything else runs.
		var/list/look = list()
		var/was = ground_placing
		ground_placing = FALSE
		try
			var/obj/structure/vehicleparts/axis/A = outbreak_car_build(number, 6, 6, streamed_ground.z, way, paint)
			for (var/over in 0 to 1)
				for (var/back in 0 to outbreak_car_kinds()[number][2] - 1)
					var/turf/T = outbreak_car_tile(6, 6, way, over, back, streamed_ground.z)
					var/list/pictures = list()
					for (var/obj/O in T) // any storey: only the car stands there
						if (O.invisibility || !O.icon)
							continue
						pictures += new /mutable_appearance(O)
						if (istype(O, /obj/structure/vehicleparts/frame))
							var/obj/structure/vehicleparts/frame/F = O
							if (F.roof)
								pictures += new /mutable_appearance(F.roof)
					var/obj/structure/vehicleparts/frame/part = outbreak_car_frame(T)
					look["[over],[back]"] = list(pictures, part?.tilt_car_look())
			var/list/parts = list(A)
			for (var/turf/T in block(1, 1, streamed_ground.z, 12, 12, streamed_ground.z))
				for (var/obj/O in T) // any storey: only the car stands there
					if (ground_vehicle_bound(O) || istype(O, /obj/structure/vehicleparts) || istype(O, /obj/structure/engine) || istype(O, /obj/structure/bed/chair) || istype(O, /obj/structure/table/carboot) || istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) || istype(O, /obj/effect/pseudovehicle))
						parts |= O
			vehicle_put_away(parts)
		catch (var/exception/E)
			ground_placing = was
			throw E
		ground_placing = was
		looks[key] = look
	return looks[key]["[a],[b]"]

// ---------------------------------------------------------------- one nobody has touched

/obj/structure/outbreak_car
	name = "car"
	desc = "A parked car."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = ""
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	tilt_shape = TILT_SHAPE_CAR
	/// Number of its kind in outbreak_car_kinds(), and which part this is: tiles from its right side and behind its front.
	var/kind = 0
	var/over = 0
	var/back = 0
	/// Where its front right corner stands.
	var/front_x = 0
	var/front_y = 0

/// Makes this the part of a car the county has planned here, given as list(kind, a, b, way, x, y).
/obj/structure/outbreak_car/New(location, list/part)
	..()
	if (part)
		kind = part[1]
		over = part[2]
		back = part[3]
		dir = part[4]
		front_x = part[5]
		front_y = part[6]
		draw()

/obj/structure/outbreak_car/after_load()
	..()
	draw()

/// Returns a whole number that is always the same for this car and question.
/obj/structure/outbreak_car/proc/number(salt)
	return ground_hash(streamed_ground.seed, front_x, front_y, salt)

/obj/structure/outbreak_car/proc/paint()
	var/list/paints = outbreak_car_kinds()[kind][4]
	return paints[number(101) % paints.len + 1]

/obj/structure/outbreak_car/proc/draw()
	if (!kind || !streamed_ground)
		return
	name = outbreak_car_layout(kind)[3]
	overlays = outbreak_car_look(kind, dir, paint(), over, back)[1]

/obj/structure/outbreak_car/tilt_car_look()
	return kind && streamed_ground ? outbreak_car_look(kind, dir, paint(), over, back)[2] : null

/// Builds the real car in place of this one's parts. Returns it, or null.
/obj/structure/outbreak_car/proc/wake()
	if (QDELETED(src) || !kind)
		return null
	var/x0 = front_x
	var/y0 = front_y
	var/list/c1 = outbreak_car_place(x0, y0, dir, 0, 0)
	var/list/c2 = outbreak_car_place(x0, y0, dir, 1, outbreak_car_kinds()[kind][2] - 1)
	for (var/list/pt in list(c1, c2))
		streamed_ground.require(pt[1], pt[2])
	var/turf/T1 = streamed_ground.turf_at(c1[1], c1[2])
	var/turf/T2 = streamed_ground.turf_at(c2[1], c2[2])
	if (!T1 || !T2)
		return null
	var/px0 = T1.x + (x0 - c1[1])
	var/py0 = T1.y + (y0 - c1[2])
	for (var/turf/T in block(locate(min(T1.x, T2.x), min(T1.y, T2.y), z), locate(max(T1.x, T2.x), max(T1.y, T2.y), z)))
		for (var/obj/structure/outbreak_car/P in T) // any storey: cars stand on the ground
			if (P != src && P.front_x == x0 && P.front_y == y0)
				qdel(P)
	var/way = dir
	var/turf/here = loc
	loc = null
	var/obj/structure/vehicleparts/axis/A = outbreak_car_build(kind, px0, py0, here.z, way, paint())
	if (A)
		settle(A)
	qdel(src)
	return A

/// Gives a car that was just built the state it was left in.
/obj/structure/outbreak_car/proc/settle(obj/structure/vehicleparts/axis/A)
	var/datum/outbreak/O = outbreak()
	A.amphibious = initial(A.amphibious)
	A.amphibious_flooded = FALSE
	A.glaze_warn_at = 0
	A.fog_warn_at = 0
	A.skid_cooldown = 0
	A.had_driver = FALSE
	A.reg_number = "[copytext("ABCDEFGHJKLMNPRSTUVWXYZ", number(102) % 23 + 1, number(102) % 23 + 2)][copytext("ABCDEFGHJKLMNPRSTUVWXYZ", number(103) % 23 + 1, number(103) % 23 + 2)] [100 + number(104) % 900]"
	var/wear = number(105) % 100
	for (var/obj/structure/vehicleparts/movement/W in A.wheels)
		W.condition = clamp(100 - wear + (number(106 + A.wheels.Find(W)) % 41 - 20), 5, 100)
	// A battery drains while nobody drives.
	A.battery_charge = max(0, 100 - number(110) % 55 - round((O ? O.days() : 0) * 1.5))
	if (number(111) % 100 < 12)
		A.battery_charge = -1 // taken out
	A.engine_state = clamp(100 - wear + (number(120) % 41 - 20), 5, 100)
	A.exhaust_state = number(121) % 100 < 6 ? -1 : clamp(100 - wear + (number(122) % 61 - 30), 5, 100)
	var/obj/item/weapon/reagent_containers/tank = A.engine?.fueltank
	if (tank?.reagents)
		var/share = number(112) % 100 < 15 ? 0 : (2 + number(113) % 60) / 100
		var/excess = tank.reagents.total_volume - tank.reagents.maximum_volume * share
		if (excess > 0)
			tank.reagents.remove_any(excess)
	var/lock = number(114) % 100 < 65
	A.doorcode = outbreak_car_code(front_x, front_y)
	A.ignition = number(115) % 100 < 10 ? IGNITION_KEY_IN : IGNITION_KEY
	if (A.ignition == IGNITION_KEY_IN)
		lock = number(116) % 100 < 20
	A.alarmed = lock && number(117) % 100 < 18
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		F.doorcode = A.doorcode
		F.door_unlocked = !lock
		if (F.front_frame())
			var/fwx = streamed_ground ? streamed_ground.world_x(F) : F.x
			var/fwy = streamed_ground ? streamed_ground.world_y(F) : F.y
			F.headlight = number(118 + fwx + fwy) % 100 < 25 ? -1 : 1
	if (!lock && prob(20))
		var/obj/structure/vehicleparts/frame/F = pick(A.standing_frames())
		var/list/glass = F.glass_sides()
		if (glass.len)
			F.smash_glass(pick(glass))
	for (var/obj/O2 in A.components)
		O2.update_icon()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		var/obj/structure/table/carboot/boot = locate() in F.loc // any storey: cars stand on the ground
		if (boot && prob(60))
			outbreak_roll_loot(F.loc, "car", 1)

/// Returns the number cut into the key of the car whose front right corner stood on x, y.
/proc/outbreak_car_code(x, y)
	return 100000 + ground_hash(streamed_ground.seed, x, y, 97) * 10 + 1

/// Returns the key of the car whose front right corner stood on x, y, made at where.
/proc/outbreak_car_key(x, y, atom/where)
	var/obj/item/weapon/key/modern/K = new(where)
	K.name = "car key"
	K.key_family = "tumbler"
	K.code = outbreak_car_code(x, y)
	return K

/// Returns the real car's frame on tile T.
/proc/outbreak_car_frame(turf/T)
	return locate(/obj/structure/vehicleparts/frame) in T // any storey: cars stand on the ground

/obj/structure/outbreak_car/attack_hand(mob/user)
	var/turf/T = loc
	if (wake())
		outbreak_car_frame(T)?.attack_hand(user)

/obj/structure/outbreak_car/attackby(obj/item/I, mob/user)
	var/turf/T = loc
	if (wake())
		var/obj/structure/vehicleparts/frame/F = outbreak_car_frame(T)
		if (F)
			I.resolve_attackby(F, user)
	return TRUE

/obj/structure/outbreak_car/bullet_act(obj/item/projectile/P, def_zone)
	var/turf/T = loc
	if (wake())
		return outbreak_car_frame(T)?.bullet_act(P, def_zone)
	return ..()

/obj/structure/outbreak_car/ex_act(severity)
	var/turf/T = loc
	if (wake())
		outbreak_car_frame(T)?.ex_act(severity)

/obj/structure/outbreak_car/examine(mob/user, distance)
	..()
	if (number(105) % 100 > 70)
		to_chat(user, "Its tyres are worn down.")

/obj/structure/outbreak_car/MouseDrop_T(atom/movable/dropped, mob/user)
	wake()

/// Wakes the cars nobody has touched on T, for something about to hit them.
/proc/outbreak_wake_cars(turf/T)
	if (streamed_ground && T)
		for (var/obj/structure/outbreak_car/P in T) // any storey: cars stand on the ground
			P.wake()
