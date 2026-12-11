// Factory belts on shaft power (factory_shaft.dm): the shaft belt drive, the
// geared feeder arm, canvas belts, the bucket elevator and the shaft gauge.
// Runs the production sources through the shared resource-extraction fixture
// with ordinary game startup disabled; drive, belt and arm steps are called
// directly. A probe mover stands in for a treadwheel or mill wheel so its
// torque and power can be set.
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 16
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/shaft_probe/New()
	return
/mob/living/human/shaft_probe/New()
	return
/mob/living/human/shaft_probe/update_icons()
	return

/obj/structure/workshop_machine/mover/shaft_probe
	name = "probe mover"
	drive_factor = 0.5
	drive_capacity = 4
	drive_torque = 3000

/obj/structure/workshop_machine/mover/shaft_probe/idle_reason()
	return null

var/shaft_failures = 0
var/shaft_runtime_error = FALSE
/proc/shaft_check(condition, label)
	if (!condition)
		shaft_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	shaft_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/shaft_floor(x, y, z)
	var/turf/T = locate(x, y, z)
	return T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

/proc/shaft_belt(x, y, d, type = /obj/structure/factory_belt, z = 1)
	var/obj/structure/factory_belt/B = new type(locate(x, y, z))
	B.set_dir(d)
	return B

// One belt process tick, with the drive looking at its shaft again.
/proc/shaft_run(steps, obj/structure/factory_drive/shaft/D)
	for (var/i in 1 to steps)
		if (D)
			D.shaft_next_check = 0
		factory_belts_step()

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/shaft_probe
		map.ordinal_age = 8
		z_levels = 1 // level 1 connects to level 2 above
		for (var/z in 1 to 2)
			for (var/x in 1 to 16)
				for (var/y in 1 to 16)
					shaft_floor(x, y, z)
		shaft_check(!world.port, "fixture has no listening port")
		shaft_drive_checks()
		shaft_refasten_checks()
		shaft_canvas_checks()
		shaft_elevator_checks()
		shaft_arm_checks()
		shaft_gauge_checks()
		shaft_catalog_checks()
	catch(var/exception/e)
		shaft_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = shaft_failures, "runtime_error" = shaft_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/shaft_clear()
	for (var/turf/T in block(locate(1, 1, 1), locate(16, 16, 2)))
		for (var/atom/movable/AM in T)
			if (!ismob(AM))
				qdel(AM)
	factory_active_belts.Cut()
	factory_active_drives.Cut()
	factory_powered_drives.Cut()
	factory_active_arms.Cut()

/proc/shaft_drive_checks()
	var/obj/structure/workshop_machine/mover/shaft_probe/M = new(locate(2, 2, 1))
	var/obj/structure/factory_drive/shaft/D = new(locate(3, 2, 1))
	var/obj/structure/factory_belt/A = shaft_belt(4, 4, EAST)
	var/obj/structure/factory_belt/B = shaft_belt(5, 4, EAST)
	shaft_belt(6, 4, EAST)
	var/obj/structure/factory_belt/far = shaft_belt(12, 4, EAST)
	var/obj/item/stack/material/stone/S = new(A.loc, 1, FALSE)
	var/obj/item/stack/material/stone/S2 = new(far.loc, 1, FALSE)
	A.belt_wake()
	far.belt_wake()
	shaft_run(1, D)
	shaft_check(!D.powered && S.loc == A.loc && D.drive_draw == 0, "a shaft drive that is off runs nothing and takes nothing from the shaft")
	D.attack_hand(new /mob/living/human/shaft_probe(locate(1, 1, 1)))
	shaft_run(1, D)
	shaft_check(D.on && D.powered && D.shaft_share == 1, "switched on beside a mover, it runs at full speed")
	shaft_check(S.loc == B.loc, "its belts carry cargo")
	shaft_check(S2.loc == far.loc && !far.belt_powered(), "a belt beyond its five tiles stays still")
	shaft_check(D.drive_torque_min == 240 && D.drive_draw == 1, "one item on its belts needs 240 Nm and 0.5 kW")
	var/list/load = mechanical_drive_load(M, FALSE)
	shaft_check(load[DRIVE_LOAD_TORQUE_USED] == 240, "the drive shows on the shaft as a load")
	// Cargo raises the load: sixteen items need 840 Nm and three units.
	for (var/x in 7 to 9)
		shaft_belt(x, 4, EAST)
	for (var/x in 4 to 7)
		for (var/i in 1 to 4)
			new /obj/item/stack/material/stone(locate(x, 4, 1), 1, FALSE)
	shaft_run(1, D)
	shaft_check(D.drive_torque_min == 840 && D.drive_draw == 3, "sixteen items need 840 Nm and 1.5 kW ([D.drive_torque_min] Nm, [D.drive_draw] units)")
	shaft_check(D.belt_slots(8) == 4, "a drive with power to spare moves four slots a step")
	// Too little power: the drive runs its belts slower.
	M.drive_capacity = 1
	shaft_run(1, D)
	shaft_check(D.powered && D.shaft_share < 1 && D.belt_slots(8) < 4, "short of power its belts run slower ([D.belt_slots(8)] slots)")
	// Too little torque: it stalls and the belts stop.
	M.drive_capacity = 4
	M.drive_torque = 500
	shaft_run(1, D)
	shaft_check(!D.powered && !(D in factory_powered_drives), "short of torque for its cargo it stalls")
	var/obj/item/stack/material/stone/S3 = new(A.loc, 1, FALSE)
	A.belt_wake()
	shaft_run(2, D)
	shaft_check(S3.loc == A.loc, "a stalled drive's belts stand still")
	M.drive_torque = 3000
	shaft_run(2, D)
	shaft_check(D.powered && A.belt_powered() && (A in factory_active_belts), "given torque again, its belts run again")
	var/obj/item/stack/cable_coil/coil = new(locate(1, 1, 1))
	var/mob/living/human/shaft_probe/H = locate() in locate(1, 1, 1)
	D.attackby(coil, H)
	shaft_check(!D.powersource, "a shaft drive takes no cable")
	D.attack_hand(H)
	shaft_check(!D.on && D.drive_draw == 0 && !D.powered, "switched off, it lets go of the shaft")
	shaft_clear()

/proc/shaft_canvas_checks()
	new /obj/structure/workshop_machine/mover/shaft_probe(locate(2, 2, 1))
	var/obj/structure/factory_drive/shaft/D = new(locate(3, 2, 1))
	D.on = TRUE
	D.drive_wake()
	var/obj/structure/factory_belt/A = shaft_belt(4, 4, EAST, /obj/structure/factory_belt/canvas)
	shaft_belt(5, 4, EAST, /obj/structure/factory_belt/canvas)
	var/obj/structure/factory_belt/C = shaft_belt(6, 4, EAST, /obj/structure/factory_belt/canvas)
	shaft_belt(7, 4, EAST, /obj/structure/factory_belt/canvas)
	var/obj/item/stack/material/stone/S = new(A.loc, 1, FALSE)
	A.belt_wake()
	shaft_run(4, D)
	shaft_check(S.loc == C.loc, "a canvas belt carries cargo a tile every two steps")
	var/obj/item/factory_belt_assembly/canvas/kit = new(locate(8, 8, 1))
	shaft_check(kit.belt_type == /obj/structure/factory_belt/canvas, "the canvas belt assembly lays a canvas belt")
	shaft_clear()

/proc/shaft_elevator_checks()
	new /obj/structure/workshop_machine/mover/shaft_probe(locate(2, 2, 1))
	var/obj/structure/factory_drive/shaft/D = new(locate(3, 2, 1))
	D.on = TRUE
	D.drive_wake()
	var/obj/structure/factory_belt/feed = shaft_belt(4, 4, WEST)
	// The elevator stands west of the feed, hopper east toward it.
	var/obj/structure/factory_belt/bucket_elevator/E = shaft_belt(3, 4, EAST, /obj/structure/factory_belt/bucket_elevator)
	var/obj/structure/factory_belt/top = shaft_belt(3, 4, NORTH, /obj/structure/factory_belt, 2)
	var/obj/item/stack/material/stone/S = new(feed.loc, 1, FALSE)
	feed.belt_wake()
	shaft_run(2, D)
	shaft_check(S.loc == E.loc, "the elevator takes cargo from a belt feeding its hopper head-on")
	shaft_run(3, D)
	shaft_check(S.loc == top.loc, "it lifts cargo onto the belt on the level above")
	qdel(top)
	var/obj/item/stack/material/stone/S2 = new(feed.loc, 1, FALSE)
	feed.belt_wake()
	shaft_run(6, D)
	shaft_check(S2.loc == locate(3, 4, 2), "with nothing above, it sets cargo on the floor there")
	var/obj/item/factory_belt_assembly/bucket_elevator/kit = new(locate(8, 8, 1))
	var/mob/living/human/shaft_probe/H = new(locate(8, 7, 1))
	kit.afterattack(locate(8, 8, 1), H, TRUE)
	var/obj/structure/factory_belt/bucket_elevator/laid = locate() in locate(8, 8, 1)
	shaft_check(laid && laid.dir == SOUTH, "laid from the south, its hopper faces the one who laid it")
	qdel(H)
	shaft_clear()

/proc/shaft_arm_checks()
	var/obj/structure/workshop_machine/mover/shaft_probe/M = new(locate(2, 2, 1))
	var/obj/structure/factory_arm/geared/R = new(locate(3, 3, 1))
	R.set_dir(NORTH)
	var/obj/item/stack/material/stone/S = new(locate(3, 2, 1), 1, FALSE)
	R.on = TRUE
	R.arm_wake()
	R.next_swing = 0
	factory_arms_step()
	shaft_check(R.powered && S.loc == locate(3, 4, 1), "a geared arm beside a mover swings an item across")
	shaft_check(R.drive_draw == 1 && R.arm_swing_time() == R.swing_time, "it draws from the shaft and swings at full speed")
	M.drive_torque = 100
	R.shaft_next_check = 0
	R.next_swing = 0
	var/obj/item/stack/material/stone/S2 = new(locate(3, 2, 1), 1, FALSE)
	factory_arms_step()
	shaft_check(!R.powered && S2.loc == locate(3, 2, 1), "short of torque it stalls")
	M.drive_torque = 3000
	M.drive_capacity = 0.25
	R.shaft_next_check = 0
	R.next_swing = 0
	factory_arms_step()
	shaft_check(R.powered && R.arm_swing_time() > R.swing_time, "short of power it swings slower")
	R.attack_hand(new /mob/living/human/shaft_probe(locate(1, 1, 1)))
	shaft_check(!R.on && R.drive_draw == 0, "switched off, it lets go of the shaft")
	shaft_clear()

/proc/shaft_gauge_checks()
	var/obj/structure/workshop_machine/mover/shaft_probe/M = new(locate(2, 2, 1))
	var/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge/G = new(locate(3, 2, 1))
	G.anchored = TRUE
	var/obj/structure/factory_drive/shaft/D = new(locate(4, 3, 1))
	G.read_gauge()
	shaft_check(G.icon_state == "shaft_gauge_0", "with nothing drawing, the needle rests at nought")
	D.on = TRUE
	D.shaft_set_load(50)
	G.read_gauge()
	shaft_check(G.icon_state == "shaft_gauge_3", "a drive taking most of the torque moves the needle up ([G.icon_state])")
	M.drive_torque = 1000
	G.read_gauge()
	shaft_check(G.icon_state == "shaft_gauge_stall", "a stalled machine puts the needle in the red")
	shaft_clear()

/proc/shaft_catalog_checks()
	for (var/path in list("/obj/structure/factory_drive/shaft", "/obj/item/factory_belt_assembly/canvas", "/obj/item/factory_belt_assembly/bucket_elevator"))
		shaft_check(get_recipe_node_req(path) == "watermills", "[path] comes with water mills")
	for (var/path in list("/obj/structure/factory_arm/geared", "/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge"))
		shaft_check(get_recipe_node_req(path) == "machined_tools", "[path] comes with machined tools")
	var/list/states = icon_states('icons/obj/transmission.dmi')
	for (var/state in list("shaft_belt_drive", "shaft_belt_drive_on", "canvas_belt", "bucket_elevator", "shaft_gauge_0", "shaft_gauge_4", "shaft_gauge_stall", "geared_arm", "geared_arm_on"))
		shaft_check(state in states, "the sheet has [state]")

/proc/shaft_refasten_checks()
	shaft_clear()
	new /obj/structure/workshop_machine/mover/shaft_probe(locate(2, 2, 1))
	var/obj/structure/factory_drive/shaft/drive = new(locate(3, 2, 1))
	var/turf/stand = locate(3, 3, 1)
	var/mob/living/human/shaft_probe/operator = new(stand)
	var/obj/item/weapon/wrench/wrench = new(stand)
	shaft_check(operator.put_in_active_hand(wrench), "the shaft drive operator holds a wrench")
	drive.attack_hand(operator)
	shaft_run(1, drive)
	shaft_check(drive.on && drive.powered && drive.anchored, "the shaft drive runs before wrenching")
	drive.attackby(wrench, operator)
	shaft_run(1, drive)
	shaft_check(!drive.anchored && drive.on && !drive.powered && !(drive in factory_active_drives), "unfastening pauses the switched-on shaft drive")
	drive.attackby(wrench, operator)
	var/obj/structure/factory_belt/input_belt = shaft_belt(4, 4, EAST)
	var/obj/structure/factory_belt/output_belt = shaft_belt(5, 4, EAST)
	var/obj/item/stack/material/stone/stone = new(input_belt.loc, 1, FALSE)
	input_belt.belt_wake()
	shaft_run(1, drive)
	shaft_check(drive.anchored && drive.on && drive.powered && stone.loc == output_belt.loc, "refastening re-engages the switched-on shaft drive and moves its cargo")
	qdel(operator)
	shaft_clear()
