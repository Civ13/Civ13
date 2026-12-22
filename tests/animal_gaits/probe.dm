// Full-source probe for walking animals (simple_animal/gaits.dm): the picture an
// animal wears while it moves, stands, dies, grows up, is saved or is ridden.
/world
	hub = ""
	visibility = 0
	maxx = 16
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/animal_gait_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/animal_gait_probe/New()
	map = src

/turf/floor/plating/animal_gait_probe

var/animal_gait_probe_checks = 0

/proc/animal_gait_probe_assert(ok, label)
	animal_gait_probe_checks++
	if (!ok)
		throw EXCEPTION("animal gaits: [label]")

/proc/animal_gait_probe_standing(mob/living/simple_animal/A, sheet, state, label)
	animal_gait_probe_assert(!A.gait_state && "[A.icon]" == sheet && A.icon_state == state, "[label]: [A.icon] [A.icon_state]")

/proc/animal_gait_probe_moving(mob/living/simple_animal/A, sheet, state, label)
	animal_gait_probe_assert("[A.icon]" == sheet && A.icon_state == state, "[label]: [A.icon] [A.icon_state]")

/// The south-west tile the animal's bounds cover, and that the engine files it there.
/proc/animal_gait_probe_wide(mob/living/simple_animal/A, stands_x, stands_y, label)
	var/west = A.x + (A.step_x + A.bound_x) / 32
	var/south = A.y + (A.step_y + A.bound_y) / 32
	animal_gait_probe_assert(west == stands_x && south == stands_y && A.x == stands_x && A.y == stands_y, "[label] stands on [west],[south], filed at [A.x],[A.y], not [stands_x],[stands_y]")

/proc/animal_gait_probe_run()
	var/plain = "icons/mob/animal.dmi"
	var/gaits = "icons/mob/gaits/animal.dmi"
	var/mob/living/simple_animal/cattle/cow/cow = new(locate(3, 3, 1))
	sleep(2)
	cow.stop_automated_movement = TRUE
	animal_gait_probe_standing(cow, plain, "cow", "a new cow stands")
	// A real whole-tile step.
	cow.Move(locate(4, 3, 1), EAST)
	animal_gait_probe_moving(cow, gaits, "cow", "a stepping cow walks")
	sleep(20)
	animal_gait_probe_standing(cow, plain, "cow", "a cow stands after its step")
	// Fast, then slow, then in between: it runs until it is clearly slower.
	cow.gait_moved(32, 0, 3)
	animal_gait_probe_moving(cow, gaits, "cow", "one quick step after a rest is a walk")
	cow.gait_moved(32, 0, 3)
	animal_gait_probe_moving(cow, gaits, "cow-run", "a cow that goes on fast runs")
	cow.gait_moved(28, 0, 4)
	animal_gait_probe_moving(cow, gaits, "cow-run", "a little slower still runs")
	cow.gait_moved(16, 0, 4)
	animal_gait_probe_moving(cow, gaits, "cow", "a slow cow walks")
	// Another state given in mid-walk.
	cow.icon_state = "cow_plough"
	cow.gait_moved(16, 0, 4)
	animal_gait_probe_moving(cow, gaits, "cow_plough", "a harness put on in mid-walk stays")
	animal_gait_probe_assert(cow.gait_own_state == "cow_plough", "the harness is kept as its own state")
	cow.before_save()
	animal_gait_probe_standing(cow, plain, "cow_plough", "a save keeps the standing picture")
	cow.gait_moved(16, 0, 4)
	cow.death()
	animal_gait_probe_standing(cow, plain, "cow_dead", "a cow killed in mid-walk lies dead")
	cow.gait_moved(16, 0, 4)
	animal_gait_probe_standing(cow, plain, "cow_dead", "a carcass that is dragged does not walk")

	// Animals three tiles wide step one tile the way they are told, glide, face it and stay on their tiles when they turn.
	for (var/wide_type in list(/mob/living/simple_animal/hostile/mammoth, /mob/living/simple_animal/hostile/dinosaur/trex))
		var/mob/living/simple_animal/wide = new wide_type(locate(8, 5, 1))
		wide.stop_automated_movement = TRUE
		wide.wander = FALSE
		var/own_sheet = "[wide.icon]"
		var/own_state = wide.icon_state
		var/stands_x = 8
		var/stands_y = 5
		animal_gait_probe_wide(wide, stands_x, stands_y, "a new [wide]")
		for (var/way in list(WEST, WEST, EAST, EAST, NORTH, WEST, SOUTH, EAST))
			animal_gait_probe_assert(wide.ai_step(get_step(wide, way), 10), "[wide] steps [dir2text(way)]")
			var/dx = (way == EAST) - (way == WEST)
			var/dy = (way == NORTH) - (way == SOUTH)
			stands_x += dx
			stands_y += dy
			animal_gait_probe_wide(wide, stands_x, stands_y, "[wide] told to go [dir2text(way)]")
			animal_gait_probe_assert(wide.dir == way, "[wide] going [dir2text(way)] faces [dir2text(wide.dir)]")
			animal_gait_probe_moving(wide, replacetext(own_sheet, "mob/", "mob/gaits/"), own_state, "[wide] going [dir2text(way)]")
			animal_gait_probe_assert(wide.npc_smooth_from_x == -32 * dx && wide.npc_smooth_from_y == -32 * dy, "[wide] glides [dir2text(way)] from [wide.npc_smooth_from_x],[wide.npc_smooth_from_y]")
			sleep(20)
		animal_gait_probe_standing(wide, own_sheet, own_state, "[wide] stands")
		wide.set_dir(WEST)
		animal_gait_probe_wide(wide, stands_x, stands_y, "[wide] turned west")
		step(wide, WEST)
		animal_gait_probe_wide(wide, stands_x - 1, stands_y, "[wide] walked by the engine")
		wide.death()
		animal_gait_probe_wide(wide, stands_x - 1, stands_y, "a dead [wide]")
		wide.loc = null

	// The level that turns motion off.
	var/mob/living/simple_animal/sheep/sheep = new(locate(3, 6, 1))
	sleep(2)
	sheep.stop_automated_movement = TRUE
	var/state = sheep.icon_state
	config.body_motion = BODY_MOTION_REDUCED
	sheep.gait_moved(16, 0, 4)
	animal_gait_probe_standing(sheep, plain, state, "no gait with motion reduced")
	config.body_motion = BODY_MOTION_FULL

	// A ridden horse, and the part of it drawn over its rider.
	var/mob/living/simple_animal/horse/horse = new(locate(6, 6, 1))
	var/mob/living/human/rider = new(locate(6, 6, 1))
	sleep(2)
	animal_gait_probe_assert(horse.take_rider(rider), "the rider mounts")
	animal_gait_probe_assert("[horse.cover_overlay.icon]" == "icons/mob/animal_64.dmi", "a standing mount has its own cover")
	rider.limb_moved(32, 0, 2)
	animal_gait_probe_moving(horse, "icons/mob/gaits/animal_64.dmi", "horse", "the rider's first move walks the horse")
	rider.limb_moved(32, 0, 2)
	animal_gait_probe_moving(horse, "icons/mob/gaits/animal_64.dmi", "horse-run", "the rider's move gallops the horse")
	animal_gait_probe_assert("[horse.cover_overlay.icon]" == "icons/mob/gaits/animal_64.dmi" && horse.cover_overlay.icon_state == "horse_riding-run", "the cover gallops too")
	animal_gait_probe_assert(horse.overlays.len == 1, "one cover while moving, not [horse.overlays.len]")
	sleep(10)
	animal_gait_probe_standing(horse, "icons/mob/animal_64.dmi", "horse", "the horse stands")
	animal_gait_probe_assert(horse.cover_overlay.icon_state == "horse_riding" && horse.overlays.len == 1, "the standing cover is back")

	// Everything that has a gait can be asked for, and everything else just slides.
	var/mob/living/simple_animal/crab/crab = new(locate(9, 9, 1))
	sleep(1)
	crab.icon = 'icons/mob/npcs.dmi'
	crab.icon_state = "farmer"
	crab.gait_moved(16, 0, 4)
	animal_gait_probe_standing(crab, "icons/mob/npcs.dmi", "farmer", "a picture without a gait is left alone")

/world/New()
	var/result
	try
		config = new
		config.webhook_can_fire = FALSE
		config.body_motion = BODY_MOTION_FULL
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		wildlife_deaths = new
		map = new /obj/map_metadata/animal_gait_probe
		map.ordinal_age = 0
		animal_gait_probe_run()
		result = "PASS"
	catch (var/exception/e)
		result = "FAIL [e] [e.file]:[e.line]"
	text2file("[result] [animal_gait_probe_checks] checks", "result.txt")
	del(world)
