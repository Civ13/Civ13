// Aircraft bombs (aircraft_bombs.dm): what fills each casing, what each rack
// holds, where a bomb lands from a height and speed, how the release lets
// them go, the guided bomb's mark and the WEAPONS page. Flies its own plane
// down the x 11-20 strip and removes everything it builds.

// Lands every bomb the fixture dropped at once: its scheduler runs no timers.
/proc/aircraft_bombs_fall(list/falling)
	. = list()
	for (var/obj/effect/falling_bomb/F in world)
		if (F.loc)
			. += get_turf(F)
			F.loc = null
	for (var/obj/item/weapon/aircraft_bomb/B in falling)
		if (!B.loc)
			qdel(B)

// Explosions are only counted: the fixture has no explosion process.
var/aircraft_bomb_blasts = 0
/process/callproc/aircraft_bomb_stub/queue(object, function_as_path, proc_args = null, time = 10)
	aircraft_bomb_blasts++

/proc/aircraft_bomb_hang(obj/structure/vehicleparts/frame/car/aircraft/F, path, mob/living/human/H)
	var/obj/item/I = new path(get_turf(H))
	I.forceMove(get_turf(H))
	H.put_in_hands(I)
	F.attackby(I, H)
	if (I.loc != F)
		qdel(I)
		return null
	return I

/proc/aircraft_bomb_checks()
	aircraft_check(get_recipe_node_req("/obj/item/weapon/aircraft_bomb/light") == "powered_flight" && get_recipe_node_req("/obj/item/aircraft_bombsight") == "powered_flight", "bombs: light bombs and the bombsight come with Powered Flight")
	aircraft_check(get_recipe_node_req("/obj/item/weapon/aircraft_bomb/heavy") == "aviation_rocketry" && get_recipe_node_req("/obj/item/weapon/aircraft_bomb/fire") == "aviation_rocketry" && get_recipe_node_req("/obj/item/weapon/aircraft_bomb/cluster") == "aviation_rocketry" && get_recipe_node_req("/obj/item/aircraft_bomb_bay") == "aviation_rocketry", "bombs: heavy, incendiary and cluster bombs and the bomb bay come with Aviation & Rocketry")
	aircraft_check(get_recipe_node_req("/obj/item/weapon/aircraft_bomb/guided") == "guided_weapons", "bombs: the guided bomb comes with guided weapons")

	// The fall.
	aircraft_check(aircraft_bomb_fall_time(0) == 0.5 && aircraft_bomb_fall_time(4) < aircraft_bomb_fall_time(16), "bombs: a bomb falls longer from higher up")
	aircraft_check(aircraft_bomb_carry(3, 0) == 0 && aircraft_bomb_carry(3, 5) == 3 && aircraft_bomb_carry(3.6, 5) > aircraft_bomb_carry(1, 5) && aircraft_bomb_carry(100, 100) == 8, "bombs: it lands further ahead the longer it falls, to a limit")
	aircraft_check(aircraft_bomb_scatter(3) == 0 && aircraft_bomb_scatter(15) == 3 && aircraft_bomb_scatter(15, TRUE) == 1, "bombs: scatter grows with height and a sight tightens it")

	// Filling.
	var/turf/bench = locate(12, 56, 1)
	var/obj/item/weapon/reagent_containers/glass/beaker/large/K = new(bench)
	var/obj/item/weapon/aircraft_bomb/light/L = new(bench)
	K.reagents.add_reagent("water", 20)
	aircraft_check(!L.bomb_filler(K.reagents), "bombs: water does not fill a casing")
	K.reagents.clear_reagents()
	K.reagents.add_reagent("nitroglycerin", 5)
	var/obj/item/weapon/aircraft_bomb/standard = new(bench)
	var/obj/item/weapon/aircraft_bomb/fire/burner = new(bench)
	aircraft_check(L.bomb_filler(K.reagents) == "nitroglycerin" && !standard.bomb_filler(K.reagents) && !burner.bomb_filler(K.reagents), "bombs: five units fill a light bomb but not a standard one, and explosive does not fill an incendiary")
	K.reagents.clear_reagents()
	K.reagents.add_reagent("napalm", 20)
	aircraft_check(burner.bomb_filler(K.reagents) == "napalm" && !L.bomb_filler(K.reagents), "bombs: napalm fills the incendiary and not a light bomb")
	qdel(K)
	qdel(L)
	qdel(standard)
	qdel(burner)

	// The racks.
	for (var/x = 11, x <= 20, x++)
		for (var/y = 1, y <= 60, y++)
			new /turf/sky/building(locate(x, y, 2))
	for (var/y = 1, y <= 55, y++)
		for (var/x = 13, x <= 17, x++)
			new /obj/covers/roads/modern/runway(locate(x, y, 1))
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(14, 50, 1))
	var/mob/living/human/H = aircraft_bailout_human(locate(19, 52, 1))
	var/list/wings = list()
	var/obj/structure/vehicleparts/frame/car/aircraft/belly = null
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.frames())
		if (istype(F, /obj/structure/vehicleparts/frame/car/aircraft/wing))
			wings += F
		else if (F.takes_bomb_bay())
			belly = F
	var/obj/seat = belly?.bomb_bay_blocked()
	aircraft_check(wings.len == 2 && istype(seat, /obj/structure/bed/chair) && !aircraft_bomb_hang(belly, /obj/item/aircraft_bomb_bay, H), "bombs: the passenger seat is in the way of a bomb bay")
	qdel(seat)
	if (wings.len != 2 || !belly)
		qdel(H)
		return
	var/obj/structure/vehicleparts/frame/car/aircraft/left = wings[1]
	aircraft_check(aircraft_bomb_hang(left, /obj/item/weapon/aircraft_bomb/light/filled, H) && aircraft_bomb_hang(left, /obj/item/weapon/aircraft_bomb/light/filled, H) && !aircraft_bomb_hang(left, /obj/item/weapon/aircraft_bomb/light/filled, H), "bombs: a small wing takes two light bombs and no third")
	aircraft_check(!aircraft_bomb_hang(wings[2], /obj/item/weapon/aircraft_bomb/heavy/filled, H), "bombs: a small wing is too small for a heavy bomb")
	var/weight = A.aircraft_load(TRUE)
	aircraft_check(aircraft_bomb_hang(belly, /obj/item/aircraft_bomb_bay, H) && belly.rack_room() == AIRCRAFT_RACK_BAY, "bombs: the bay kit fits the belly")
	aircraft_check(aircraft_bomb_hang(belly, /obj/item/weapon/aircraft_bomb/heavy/filled, H) && aircraft_bomb_hang(belly, /obj/item/weapon/aircraft_bomb/guided/filled, H) && !aircraft_bomb_hang(belly, /obj/item/weapon/aircraft_bomb/heavy/filled, H), "bombs: the bay takes a heavy and a guided bomb and has no room for another heavy one")
	aircraft_check(A.aircraft_load(TRUE) > weight, "bombs: they weigh on her ([weight] to [A.aircraft_load(TRUE)])")
	aircraft_check(length(A.bombs()) == 4 && A.bomb_kinds()["light"] == 2 && A.bomb_kinds()["heavy"] == 1, "bombs: she counts four bombs of three kinds")
	aircraft_check(A.drop_bomb(null) == "Drop bombs from the air, not the ground.", "bombs: none drop on the ground")

	// The WEAPONS page.
	var/list/page = A.mfd_weapons()
	var/list/bays = list()
	for (var/list/rack in page["racks"])
		bays[rack["side"]] = rack["used"]
	aircraft_check(length(page["racks"]) == 3 && bays["BAY"] == 6 && (("LEFT" in bays) && ("RIGHT" in bays)) && length(page["kinds"]) == 3, "bombs: the weapons page shows both wings and the bay ([json_encode(page)])")

	// In the air.
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	E.on = TRUE
	A.set_flight_state(AIRCRAFT_LOW)
	A.altitude = 8
	A.moving = TRUE
	A.currentspeed = A.speeds
	var/turf/centre = A.footprint_centre()
	var/turf/aim = A.bomb_impact()
	aircraft_check(aim && aim.z == 1 && aim.y < centre.y && aim.x == centre.x, "bombs: at speed one lands ahead of her ([centre.y] to [aim?.y])")
	A.currentspeed = 0
	aircraft_check(A.bomb_impact() == locate(centre.x, centre.y, 1), "bombs: standing still it falls straight down")
	A.currentspeed = A.speeds
	aircraft_bomb_hang(belly, /obj/item/aircraft_bombsight, H)
	aircraft_check(A.bombsight(), "bombs: a bombsight fits")

	A.bomb_choice = "guided"
	var/list/all = A.bombs()
	var/turf/mark = locate(aim.x + 4, aim.y - 3, 1)
	A.mark_bomb_target(mark)
	aircraft_check(isnull(A.drop_bomb(null)), "bombs: the chosen guided bomb drops")
	var/list/hits = aircraft_bombs_fall(all)
	aircraft_check(hits.len == 1 && hits[1] == mark && A.bomb_kinds()["guided"] == null && length(A.bombs()) == 3, "bombs: it steers to the mark")
	aircraft_check(A.drop_bomb(null) == "There are no bombs of that kind left. Choose another." && length(A.bombs()) == 3, "bombs: with none of the kind left the others stay")
	A.mark_bomb_target(null)

	A.bomb_choice = "light"
	A.bomb_release = "pair"
	all = A.bombs()
	A.drop_bomb(null)
	hits = aircraft_bombs_fall(all)
	aircraft_check(hits.len == 2 && length(A.bombs()) == 1, "bombs: a pair falls together ([hits.len])")

	for (var/i in 1 to 2)
		var/obj/item/weapon/aircraft_bomb/light/filled/B = new(left)
		B.forceMove(left)
	A.bomb_choice = null
	A.bomb_release = "train"
	all = A.bombs()
	A.drop_bomb(null)
	aircraft_check(length(A.bombs()) == 2 && A.bomb_train_left == 2, "bombs: a train starts with one")
	A.bomb_train_step()
	A.bomb_train_step()
	A.bomb_train_step()
	hits = aircraft_bombs_fall(all)
	aircraft_check(hits.len == 3 && !length(A.bombs()) && A.bomb_train_left == 0, "bombs: and lets one go each tile until they are gone")
	aircraft_check(A.drop_bomb(null) == "There are no bombs aboard.", "bombs: then the racks are empty")

	// Landing a bomb bursts it where it falls.
	var/obj/item/weapon/aircraft_bomb/light/filled/last = new(left)
	last.forceMove(null)
	processes.callproc = new /process/callproc/aircraft_bomb_stub
	aircraft_check(last.come_down(locate(18, 5, 1)) && QDELETED(last) && aircraft_bomb_blasts == 1, "bombs: a bomb bursts where it lands")
	var/obj/item/weapon/aircraft_bomb/cluster/filled/cluster = new(left)
	cluster.forceMove(null)
	aircraft_bomb_blasts = 0
	aircraft_check(cluster.come_down(locate(18, 5, 1)) && aircraft_bomb_blasts == 8, "bombs: a cluster bomb scatters eight bomblets ([aircraft_bomb_blasts])")
	processes.callproc = null

	A.set_flight_state(AIRCRAFT_GROUND)
	A.moving = FALSE
	A.currentspeed = 0
	qdel(H)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/O in get_turf(F)) // any storey: clears the fixture's tiles
			if (O != A && !istype(O, /obj/covers))
				qdel(O)
	qdel(A)
	for (var/x = 11, x <= 20, x++)
		for (var/y = 1, y <= 60, y++)
			for (var/obj/covers/roads/modern/runway/R in locate(x, y, 1))
				qdel(R)
