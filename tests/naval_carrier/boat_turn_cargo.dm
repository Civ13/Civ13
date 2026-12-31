// Quarter turns through a modular helm and a commissioned tiller must keep
// both tile-aligned barrels and those set partway onto a corner by a pull.
/proc/boat_turn_turf(x, y)
	return locate(21 + x, 13 + y, 2)

/proc/boat_turn_check(ok, label)
	naval_check(ok, label)
	return ok

/proc/boat_turn_add_barrel(turf/place, modern = FALSE)
	var/obj/item/weapon/reagent_containers/glass/barrel/B
	if (modern)
		B = new /obj/item/weapon/reagent_containers/glass/barrel/modern(place)
	else
		B = new(place)
	B.reagents.add_reagent("water", 53, safety = TRUE)
	return B

/proc/boat_turn_same_barrels(list/cargo, label)
	var/ok = TRUE
	for (var/list/placement in cargo)
		var/obj/item/weapon/reagent_containers/glass/barrel/B = placement[1]
		var/atom/movable/deck = placement[2]
		if (QDELETED(B) || vehicle_offset_turf_under(B, 0, 0) != get_turf(deck) || B.reagents?.total_volume != 53 || B.reagents?.get_reagent_amount("water") != 53)
			world.log << "Cargo diagnostic [label] [B]: deleted=[QDELETED(B)] at=[B?.x],[B?.y] + [B?.step_x],[B?.step_y] expected=[deck?.x],[deck?.y]"
			ok = FALSE
	return boat_turn_check(ok, label)

/proc/boat_turn_drag_barrel(list/cargo, turf/from, atom/movable/deck, dx, dy, mob/living/human/H, label)
	var/obj/item/weapon/reagent_containers/glass/barrel/B = boat_turn_add_barrel(from)
	if (!boat_turn_check(H.human_subtile_pull_shift(B, dx, dy), "[label] can be pulled partway onto its edge plank"))
		return
	if (!boat_turn_check(B.loc != deck.loc && vehicle_offset_turf_under(B, 0, 0) == deck.loc, "[label] centre is aboard while its native anchor remains outside"))
		return
	cargo += list(list(B, deck))
	return B

/proc/boat_turn_modular()
	var/list/frames = list()
	for (var/x = 9 to 11)
		for (var/y = 8 to 11)
			var/obj/structure/vehicleparts/frame/ship/F = new(boat_turn_turf(x, y))
			frames["[x],[y]"] = F
	var/obj/structure/vehicleparts/shipwheel/W = new(boat_turn_turf(10, 8))
	W.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(boat_turn_turf(10, 9))
	var/obj/structure/engine/internal/E = new /obj/structure/engine/internal/gasoline/premade/v6(boat_turn_turf(10, 11))
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/tank = new(boat_turn_turf(11, 9))
	tank.reagents.add_reagent("gasoline", 19, safety = TRUE)
	var/obj/structure/vehicleparts/axis/ship/A = new(boat_turn_turf(9, 8))
	var/why = A.assemble(NORTH)
	if (!boat_turn_check(!why && W.ship == A, "the real modular assembly connects its original wheel: [why || "OK"]"))
		return
	var/list/cargo = list()
	for (var/key in list("9,8", "11,8", "11,11", "10,10"))
		var/atom/movable/deck = frames[key]
		var/obj/item/weapon/reagent_containers/glass/barrel/B = boat_turn_add_barrel(get_turf(deck), cargo.len % 2)
		cargo += list(list(B, deck))
	var/turf/quay = boat_turn_turf(8, 9)
	quay.ChangeTurf(/turf/floor/beach/sand)
	quay = boat_turn_turf(8, 9)
	var/obj/item/weapon/reagent_containers/glass/barrel/shore = boat_turn_add_barrel(quay)
	var/mob/living/human/naval_probe/H = new(get_turf(W))
	boat_turn_check(H.human_subtile_pull_shift(shore, 8, 0) && boat_turn_shore_barrel(shore, quay), "the modular dock barrel overlaps the deck without coming aboard")
	var/obj/item/weapon/reagent_containers/glass/barrel/edge = boat_turn_drag_barrel(cargo, boat_turn_turf(8, 11), frames["9,11"], 24, 0, H, "the modular port corner barrel")
	A.anchor = FALSE
	A.moving = TRUE
	A.currentspeed = 1
	var/turf/obstruction = boat_turn_turf(12, 10)
	var/obj/item/weapon/reagent_containers/glass/barrel/bystander = boat_turn_add_barrel(obstruction)
	var/turf/saved_anchor = edge?.loc
	boat_turn_check(!W.turndir(H, "left") && A.dir == NORTH && !QDELETED(bystander) && bystander.loc == obstruction && bystander.reagents.total_volume == 53 && edge?.loc == saved_anchor && edge?.step_x == 24, "a foreign barrel blocks the modular turn without being picked up or destroyed")
	bystander.forceMove(boat_turn_turf(7, 9))
	for (var/i = 1 to 5)
		var/side = i == 1 ? "left" : "right"
		var/expected = side == "left" ? TURN_LEFT(A.dir) : TURN_RIGHT(A.dir)
		if (world.time <= W.lastdirchange)
			sleep(W.lastdirchange - world.time + 1)
		if (!boat_turn_check(W.turndir(H, side) && A.dir == expected, "modular wheel takes normal [side] turn [i]"))
			break
		boat_turn_same_barrels(cargo, "modular corners and interior retain the same filled barrels after turn [i]")
		boat_turn_check(E.fueltank == tank && tank.loc == get_turf(frames["11,9"]) && tank.reagents.get_reagent_amount("gasoline") == 19, "the modular engine keeps its original attached tank after turn [i]")
	sleep(65)
	boat_turn_same_barrels(cargo, "modular deck barrels survive after the deep-water sink delay")
	boat_turn_check(boat_turn_shore_barrel(shore, quay), "the original partially overlapping dock barrel stays ashore")

/proc/boat_turn_shore_barrel(obj/item/weapon/reagent_containers/glass/barrel/B, turf/quay)
	return !QDELETED(B) && B.loc == quay && B.step_x == 8 && vehicle_offset_turf_under(B, 0, 0) == quay && B.reagents.total_volume == 53

/proc/boat_turn_built()
	var/list/planks = list()
	for (var/x = 31 to 34)
		for (var/y = 18 to 20)
			var/obj/covers/repairedfloor/ship/F = new(boat_turn_turf(x, y))
			F.updateturf()
			planks["[x],[y]"] = F
	var/obj/structure/hull_tiller/T = new(boat_turn_turf(32, 19))
	var/why = T.commission("Turn fixture", EAST)
	if (!boat_turn_check(!why && T.craft, "planks commission around the original player-built tiller: [why || "OK"]"))
		return
	var/datum/craft/C = T.craft
	var/obj/structure/engine/internal/hotbulb/E = new(boat_turn_turf(32, 18))
	E.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/tank = new(boat_turn_turf(34, 19))
	tank.reagents.add_reagent("diesel", 19, safety = TRUE)
	E.fueltank = tank
	var/list/cargo = list()
	for (var/key in list("31,18", "31,20", "34,20", "33,19"))
		var/atom/movable/deck = planks[key]
		var/obj/item/weapon/reagent_containers/glass/barrel/B = boat_turn_add_barrel(get_turf(deck), cargo.len % 2)
		cargo += list(list(B, deck))
	var/mob/living/human/naval_probe/H = new(get_turf(T))
	var/obj/item/weapon/reagent_containers/glass/barrel/edge = boat_turn_drag_barrel(cargo, boat_turn_turf(34, 17), planks["34,18"], 0, 24, H, "the built starboard corner barrel")
	C.set_anchor(FALSE)
	var/turf/obstruction = boat_turn_turf(33, 21)
	var/obj/item/weapon/reagent_containers/glass/barrel/bystander = boat_turn_add_barrel(obstruction)
	var/turf/saved_anchor = edge?.loc
	boat_turn_check(!C.order_turn(NORTH) && C.body.heading() == EAST && !QDELETED(bystander) && bystander.loc == obstruction && bystander.reagents.total_volume == 53 && edge?.loc == saved_anchor && edge?.step_y == 24, "a foreign barrel blocks the built turn without being picked up or destroyed")
	bystander.forceMove(boat_turn_turf(28, 16))
	for (var/i = 1 to 5)
		var/heading = turn(C.body.heading(), i == 1 ? 90 : -90)
		if (!boat_turn_check(C.order_turn(heading), "built tiller orders normal turn [i]: [C.last_refusal || "OK"]"))
			break
		boat_turn_check(C.finish_turn() && C.body.heading() == heading && !C.turning_to, "built hull completes turn [i]")
		boat_turn_same_barrels(cargo, "built deck corners and interior retain the same filled barrels after turn [i]")
		boat_turn_check(E.fueltank == tank && tank.loc == get_turf(planks["34,19"]) && tank.reagents.get_reagent_amount("diesel") == 19, "the built engine keeps its original attached tank after turn [i]")
	sleep(65)
	boat_turn_same_barrels(cargo, "built deck barrels survive after the deep-water sink delay")
