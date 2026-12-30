// Buildings of an Outbreak world as people find them: locks and the keys that
// fit them, alarms, boarded survivor houses, broken glass, and the sickness
// that comes of living among bodies.

/// Tiles a house alarm carries, and how long it rings.
#define ALARM_REACH 55
#define ALARM_FOR (75 SECONDS)
/// Bodies this near, this many and this old (ground minutes: half a game day) make people ill.
#define FOUL_REACH 5
#define FOUL_BODIES 4
#define FOUL_AGE 60

// ---------------------------------------------------------------- which building

/// Returns list(plan, first x, first y) for the block or lot that holds tile x, y, or null.
/datum/ground_source/outbreak/proc/plan_at(x, y)
	var/datum/outbreak_cell/C = cell_at(round((x - 1) / OUTBREAK_CELL), round((y - 1) / OUTBREAK_CELL))
	if (!C)
		return null
	if (C.x1 && x >= C.x1 && x <= C.x2 && y >= C.y1 && y <= C.y2)
		var/column = 0
		var/row = 0
		for (var/n in 1 to C.columns.len - 1)
			if (x >= C.columns[n][1] + C.columns[n][2] && x < C.columns[n + 1][1])
				column = n
		for (var/n in 1 to C.rows.len - 1)
			if (y >= C.rows[n][1] + C.rows[n][2] && y < C.rows[n + 1][1])
				row = n
		if (!column || !row || district_at(C, column, row) == "country")
			return null
		return list(block_plan(C, column, row), C.columns[column][1] + C.columns[column][2], C.rows[row][1] + C.rows[row][2])
	for (var/number in 1 to C.lots.len)
		var/list/lot = C.lots[number]
		if (x >= lot[1] && x <= lot[3] && y >= lot[2] && y <= lot[4])
			return list(lot_plan(C, number), lot[1], lot[2])
	return null

/// Returns list(building, first x, first y of its plan) for the building over tile x, y, its walls included, or null.
/datum/ground_source/outbreak/proc/building_at(x, y)
	var/list/plan = plan_at(x, y)
	if (!plan)
		return null
	var/datum/zombie_city_generator/G = plan[1]
	for (var/datum/zombie_city_building/D in G.layout.buildings)
		if (x - plan[2] + 1 >= D.x1 && x - plan[2] + 1 <= D.x2 && y - plan[3] + 1 >= D.y1 && y - plan[3] + 1 <= D.y2)
			return list(D, plan[2], plan[3])
	return null

// How a house or shop looks from the side on a tilted screen: kinds of building = list of list(material, colours).
var/global/list/outbreak_wall_looks = null // lazy

/// Returns the materials and paints a building of this kind may have on its outer walls.
/proc/outbreak_wall_looks(kind)
	LAZYINITLIST(outbreak_wall_looks)
	if (!outbreak_wall_looks.len)
		var/list/siding = list("siding", list("#d2ccbd", "#b4bfc6", "#bcc6b4", "#d8d5cd", "#c2ae92", "#a9b0a6", "#c9b9a4"))
		var/list/brick = list("brick", list("#94604c", "#835444", "#a37459", "#8d6a58"))
		var/list/render = list("render", list("#bdb3a0", "#a8a59c", "#b59f86"))
		var/list/blocks = list("blocks", list("#9a9a94", "#8b9094", "#a59f93"))
		outbreak_wall_looks["house"] = list(siding, siding, brick)
		outbreak_wall_looks["apartment"] = list(brick, brick, render)
		outbreak_wall_looks["church"] = list(siding, brick)
		outbreak_wall_looks["other"] = list(brick, render, blocks)
	return outbreak_wall_looks[kind] || outbreak_wall_looks["other"]

/datum/ground_source/outbreak/wall_style(x, y)
	var/list/found = building_at(x, y)
	if (!found)
		return null
	var/datum/zombie_city_building/D = found[1]
	if (!D.look)
		var/number = ground_hash(seed, found[2] + D.x1, found[3] + D.y1, 93)
		var/list/looks = outbreak_wall_looks(D.kind)
		var/list/outside = looks[number % looks.len + 1]
		var/list/paints = outside[2]
		var/list/inside = list("#c9c0ae", "#b9c0b8", "#bcb8c0", "#c8b8a6", "#c4c4bc")
		var/list/roofs = list("#4c4743", "#5d4d41", "#50565a", "#6a463c")
		D.look = list(outside[1], paints[round(number / 7) % paints.len + 1], "render", inside[round(number / 61) % inside.len + 1], roofs[round(number / 311) % roofs.len + 1])
	return D.look

/// Returns the number cut into the keys of the building whose plan begins at x0, y0.
/datum/ground_source/outbreak/proc/key_code(datum/zombie_city_building/D, x0, y0)
	return 100000 + ground_hash(seed, x0 + D.x1, y0 + D.y1, 90) * 13

/// Locks the outer doors of buildings people locked when they left, and boards up those they held.
/datum/ground_source/outbreak/proc/close_up(turf/T, obj/structure/simple_door/door = null)
	if (!here || !here.door_buildings.len)
		return
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/list/found = here.door_buildings["[(wy - bottom - 1) * GROUND_SQUARE + wx - left]"]
	if (!found)
		return
	var/datum/zombie_city_building/D = found[1]
	if (!D.marks)
		return
	var/y = wy - found[3] + 1
	var/x = wx - found[2] + 1
	var/outward = y == D.y1 ? SOUTH : (y == D.y2 ? NORTH : (x == D.x1 ? WEST : EAST))
	if (door)
		if ((D.marks & OUTBREAK_LOCKED) && !gone_through(D, found[2], found[3]))
			var/datum/lock/L = new
			L.kind = "tumbler"
			L.family = "tumbler"
			L.item_type = /obj/item/fitted_lock/tumbler
			L.code = key_code(D, found[2], found[3])
			L.locked = TRUE
			L.side = outward
			host_set_lock(door, L)
		if ((D.marks & OUTBREAK_HELD) && ground_hash(seed, wx, wy, 91) % 2)
			new /obj/structure/boards(T, 2)
	else if (D.marks & OUTBREAK_HELD)
		new /obj/structure/boards(T, 2 + ground_hash(seed, wx, wy, 91) % 3)

/// Returns a key that fits a locked building near x, y, put into where, or null when none is locked there.
/datum/ground_source/outbreak/proc/key_near(x, y, atom/where)
	var/list/plan = plan_at(x, y)
	if (!plan)
		return null
	var/datum/zombie_city_generator/G = plan[1]
	var/list/locked = list()
	for (var/datum/zombie_city_building/D in G.layout.buildings)
		if (D.marks & OUTBREAK_LOCKED)
			locked += D
	// The key of a car that stands by, as often as not.
	var/datum/zombie_city_generator/block/B = G
	if (istype(B) && B.parked.len && (!locked.len || prob(50)))
		var/list/corner = pick(B.parked)
		return outbreak_car_key(corner[1] + plan[2] - 1, corner[2] + plan[3] - 1, where)
	if (!locked.len)
		return null
	var/datum/zombie_city_building/D = pick(locked)
	var/obj/item/weapon/key/modern/K = new(where)
	K.name = D.kind == "house" ? "house key" : "shop key"
	K.key_family = "tumbler"
	K.code = key_code(D, plan[2], plan[3])
	return K

/// Returns list(x, y) of the middle of a house survivors held in town C, or null when a short look finds none.
/datum/ground_source/outbreak/proc/survivor_house(datum/outbreak_cell/C)
	if (!C.x1)
		return null
	for (var/n in 1 to 12)
		var/column = rand(1, C.columns.len - 1)
		var/row = rand(1, C.rows.len - 1)
		if (district_at(C, column, row) != "residential")
			continue
		var/datum/zombie_city_generator/G = block_plan(C, column, row)
		for (var/datum/zombie_city_building/D in G.layout.buildings)
			if (D.marks & OUTBREAK_HELD)
				return list(C.columns[column][1] + C.columns[column][2] + round((D.x1 + D.x2) / 2) - 1, C.rows[row][1] + C.rows[row][2] + round((D.y1 + D.y2) / 2) - 1)
	return null

// ---------------------------------------------------------------- alarms

/datum/outbreak
	/// "x,y" of a building's first tile -> TRUE once its alarm has rung.
	var/list/alarms_rung = list()
	/// Alarms ringing now, as list(turf, world.time it ends).
	var/list/ringing = list()

/// Tells the Outbreak world that somebody opened or broke a door or window at where.
/proc/outbreak_breach(atom/where)
	if (streamed_ground)
		outbreak()?.breach(get_turf(where))

/// Sets off the alarm of the building at T, when it has one that has not rung.
/datum/outbreak/proc/breach(turf/T)
	if (!T || T.z != streamed_ground.z || !alarm_power())
		return
	var/wx = streamed_ground.world_x(T)
	var/wy = streamed_ground.world_y(T)
	var/datum/ground_source/outbreak/county = streamed_ground.source
	var/list/found = county.building_at(wx, wy)
	if (!found)
		return
	var/datum/zombie_city_building/D = found[1]
	var/key = "[found[2] + D.x1 - 1],[found[3] + D.y1 - 1]"
	if (!(D.marks & OUTBREAK_ALARMED) || alarms_rung[key] || streamed_ground.home_at(wx, wy))
		return
	// Only the outer doors and windows are wired.
	var/x = wx - found[2] + 1
	var/y = wy - found[3] + 1
	if (x != D.x1 && x != D.x2 && y != D.y1 && y != D.y2)
		return
	alarms_rung[key] = TRUE
	ringing += list(list(T, world.time + ALARM_FOR))
	T.visible_message(SPAN_DANGER("An alarm goes off inside the building!"))

/// Returns TRUE while alarms have power.
/datum/outbreak/proc/alarm_power()
	return mains_power()

/// Lets the alarms ring. Called every second.
/datum/outbreak/proc/work_alarms()
	for (var/list/alarm in ringing)
		if (world.time > alarm[2] || !alarm_power())
			ringing -= list(alarm)
			continue
		if (world.time % 30 < 10)
			var/turf/T = alarm[1]
			playsound(T, 'sound/effects/border_alarm.ogg', 80, FALSE, 30)
			dead.noise(T, ALARM_REACH)

// ---------------------------------------------------------------- broken glass

/obj/structure/window_frame
	/// TRUE while broken glass stands in it.
	var/jagged = FALSE

/// Cuts H, who climbed through broken glass. Thick gloves or a second look at the frame spare them.
/obj/structure/window_frame/proc/cut_climber(mob/living/human/H)
	if (!jagged || !istype(H))
		return
	if (istype(H.gloves, /obj/item/clothing/gloves/thick) || prob(40))
		return
	var/obj/item/organ/external/part = H.get_organ(pick("l_hand", "r_hand", "l_arm", "r_arm", "l_leg", "r_leg"))
	if (!part)
		return
	to_chat(H, SPAN_DANGER("You cut your [part.name] on the broken glass!"))
	H.apply_damage(rand(4, 9), BRUTE, part, 0, sharp = TRUE, edge = TRUE)

/// Knocks the glass out of the frame with W. Returns TRUE when there was any.
/obj/structure/window_frame/proc/clear_glass(obj/item/W, mob/living/human/user)
	if (!jagged || !W || W.force < 3 || user.a_intent == I_HARM || istype(W, /obj/item/stack))
		return FALSE
	to_chat(user, SPAN_NOTICE("You start knocking the broken glass out of \the [src]."))
	if (do_after(user, 15, src) && jagged)
		jagged = FALSE
		free_views_window_changed(get_turf(src))
		playsound(src, 'sound/effects/glass_step.ogg', 50, TRUE)
		to_chat(user, SPAN_NOTICE("The frame is clear."))
	return TRUE

// ---------------------------------------------------------------- living among bodies

/datum/outbreak
	var/next_foul = 0

/// Makes people ill who stay among old bodies without something over their nose and mouth.
/datum/outbreak/proc/work_foul_air()
	if (world.time < next_foul)
		return
	next_foul = world.time + 20 SECONDS
	for (var/mob/living/human/H as anything in dead.people)
		var/many = 0
		for (var/obj/structure/outbreak_body/B in range(FOUL_REACH, H))
			if (ground_minute() - B.fell > FOUL_AGE && ++many >= FOUL_BODIES * 3)
				break
		if (many < FOUL_BODIES || istype(H.wear_mask, /obj/item/clothing/mask/gas))
			continue
		var/thin = istype(H.wear_mask, /obj/item/clothing/mask/sterile) || istype(H.wear_mask, /obj/item/clothing/mask/shemagh)
		if (thin && prob(60))
			continue
		H.adjust_mood(-2, "the smell of the dead")
		if (prob(30))
			to_chat(H, SPAN_WARNING("The smell of the dead turns your stomach."))
		if (many >= FOUL_BODIES * 2)
			H.adjustToxLoss(1.5)
			if (prob(12))
				H.vomit()

#undef ALARM_REACH
#undef ALARM_FOR
#undef FOUL_REACH
#undef FOUL_BODIES
#undef FOUL_AGE
