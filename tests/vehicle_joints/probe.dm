// Moving joints (vehicle_joints.dm): the ramp hinge lets a vehicle's outer row
// down a tile as a ramp, carrying what stands on it, and holds the vehicle
// still until it is raised again.
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_joints_probe/New()
	return
var/joint_failures = 0
var/joint_runtime_error = FALSE
/proc/joint_check(condition, label)
	if (!condition)
		joint_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	joint_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Lays loose frames over x0..x0+w-1, y0..y0+h-1 and assembles them facing north. Returns the axis.
/proc/wreck_build(x0, y0, w, h)
// Lays loose frames over x0..x0+w-1, y0..y0+h-1 and assembles them facing north. Returns the axis.
/proc/joint_build(x0, y0, w, h)
	for (var/x = x0, x < x0 + w, x++)
		for (var/y = y0, y < y0 + h, y++)
			new /obj/structure/vehicleparts/frame(locate(x, y, 1))
	var/obj/structure/vehicleparts/axis/car/A = new(locate(x0, y0 + h - 1, 1))
	var/why = A.assemble(NORTH)
	joint_check(!why, "a [w] by [h] car assembles ([why])")
	return A

/proc/joint_frame_at(x, y)
	return locate(/obj/structure/vehicleparts/frame) in locate(x, y, 1)

/// Returns a gangway deck on x, y that is not being deleted, or null.
/proc/joint_live_deck(x, y)
	for (var/obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom/D in locate(x, y, 1))
		if (!QDELETED(D))
			return D
	return null

/proc/joint_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	// A 3 by 3 car, front row at y 6, with a closed back on its rear row (y 4).
	var/obj/structure/vehicleparts/axis/A = joint_build(4, 4, 3, 3)
	for (var/x = 4, x <= 6, x++)
		var/obj/structure/vehicleparts/frame/F = joint_frame_at(x, 4)
		F.w_back = list("c_wall", TRUE, TRUE, 50, 50, FALSE, FALSE, FALSE)
	var/obj/structure/vehicle_joint/hinge/J = new(locate(5, 4, 1))
	joint_check(J.joint_axis() == A && J.position == "raised" && J.is_stowed(), "a ramp hinge on the rear row belongs to the car, raised")
	var/list/leaf = J.leaf_frames(A)
	joint_check(leaf.len == 3 && J.side_dir == SOUTH, "it swings the whole rear row out the back ([leaf.len] frames, dir [J.side_dir])")

	// Something in the way stops it.
	var/obj/O = new /obj(locate(4, 3, 1))
	O.density = TRUE
	O.name = "post"
	var/blocked = J.move_to("lowered")
	joint_check(findtext(blocked, "post") && J.is_stowed() && A.joints_out == 0, "a post behind the car keeps the ramp up ([blocked])")
	qdel(O)
	// A building's upper floor over the car and behind it is no obstacle, and stays put with what is on it.
	var/list/upper = list()
	for (var/y = 3, y <= 4, y++)
		for (var/x = 4, x <= 6, x++)
			upper += new /obj/structure/loft(locate(x, y, 1))
	var/obj/up_post = new /obj/structure(locate(4, 3, 1))
	up_post.density = TRUE
	up_post.storey_fitting_put(1)
	var/obj/up_table = new /obj/structure(locate(5, 4, 1))
	up_table.storey_fitting_put(1)
	joint_check(vehicle_ground_leaves(up_post, locate(4, 3, 1), A), "a post on the floor above is not on the car's storey")
	var/under = J.move_to("lowered")
	var/obj/over_car = upper[4]
	joint_check(!under && J.position == "lowered" && over_car.loc == locate(4, 4, 1) && up_table.loc == locate(5, 4, 1), "under a building's upper floor the ramp lowers and leaves the floor and its furniture where they are ([under])")
	under = J.move_to("raised")
	joint_check(!under && J.is_stowed() && over_car.loc == locate(4, 4, 1) && up_post.loc == locate(4, 3, 1), "and raises again without them ([under])")
	qdel(up_post)
	qdel(up_table)
	for (var/obj/piece in upper)
		qdel(piece)
	A.currentspeed = 1
	var/rolling = J.move_to("lowered")
	joint_check(findtext(rolling, "stop"), "a moving vehicle can't let its ramp down ([rolling])")
	A.currentspeed = 0

	// Lowered: the rear row moves out a tile, its back opens flat, riders go with it.
	var/obj/item/crate_thing = new /obj/item(locate(4, 4, 1))
	var/mob/living/rider = new /mob/living(locate(6, 4, 1))
	var/obj/structure/vehicleparts/frame/R1 = joint_frame_at(4, 4)
	var/why = J.move_to("lowered")
	joint_check(!why && J.position == "lowered" && A.joints_out == 1, "the ramp lowers ([why])")
	joint_check(R1.loc == locate(4, 3, 1) && !joint_frame_at(4, 4) && joint_frame_at(5, 3) && joint_frame_at(6, 3) && R1.axis == A, "the rear row now stands a tile behind, still part of the car")
	joint_check(R1.w_back[1] == "" && R1.CanPass(rider, locate(4, 2, 1)), "its back wall lies open so people can walk up")
	joint_check(crate_thing.loc == locate(4, 3, 1) && rider.loc == locate(6, 3, 1) && J.loc == locate(5, 3, 1), "things standing on the row, and the hinge, ride down with it")
	joint_check(!A.do_vehicle_check(), "the car can't drive with its ramp down")
	var/list/carried = list()
	A.add_transporting(FALSE)
	for (var/obj/structure/vehicleparts/frame/F in A.transporting)
		carried += F
	joint_check((R1 in A.components), "the lowered row stays one of the car's frames")

	// Raised again: everything goes back and the wall closes.
	why = J.move_to("raised")
	joint_check(!why && J.is_stowed() && A.joints_out == 0, "the ramp raises ([why])")
	joint_check(R1.loc == locate(4, 4, 1) && R1.w_back[1] == "c_wall" && R1.w_back[3] == TRUE && joint_frame_at(5, 4) && joint_frame_at(6, 4) && !joint_frame_at(5, 3), "the rear row is back in place with its wall shut")
	joint_check(crate_thing.loc == locate(4, 4, 1) && rider.loc == locate(6, 4, 1) && J.loc == locate(5, 4, 1), "riders come back up with it")

	// A lever board or crew button works it as a part group.
	joint_check(J.vehicle_group_functions()["joint"] && J.vehicle_group_state("joint") == FALSE, "it offers itself to part groups, raised = off")
	joint_check(J.vehicle_group_apply("joint", TRUE) && J.position == "lowered" && A.joints_out == 1, "a group set on lowers it")
	joint_check(J.vehicle_group_apply("joint", null) && J.is_stowed() && A.joints_out == 0, "working the group again raises it")

	// A lowered ramp still holds the car after a reload.
	J.move_to("lowered")
	A.joints_out = 0
	J.count_out_after_load()
	joint_check(A.joints_out == 1, "a ramp saved lowered holds the car still after loading")
	J.move_to("raised")
	joint_check(A.joints_out == 0, "and raising it frees it")

	// A hinge on a front corner folds out the front, toward the open side.
	var/obj/structure/vehicle_joint/hinge/K = new(locate(4, 6, 1))
	var/list/front = K.leaf_frames(A)
	joint_check(front.len == 3 && K.side_dir == NORTH, "a hinge on the front row folds the front row forward")
	qdel(K)
	qdel(rider)

	// The extending gangway: a front-row frame runs straight out with a deck behind it.
	var/obj/structure/vehicle_joint/piston/P = new(locate(5, 6, 1))
	var/obj/structure/vehicleparts/frame/G = joint_frame_at(5, 6)
	var/list/run = P.leaf_frames(A)
	joint_check(run.len == 1 && run[1] == G && P.side_dir == NORTH, "a gangway on the front row runs its own frame forward")
	var/obj/post = new /obj(locate(5, 8, 1))
	post.density = TRUE
	post.name = "post"
	var/far = P.move_to("out 3 tiles")
	joint_check(findtext(far, "post") && P.is_stowed(), "a post two tiles ahead keeps it from running out three ([far])")
	why = P.move_to("out 1 tile")
	joint_check(!why && G.loc == locate(5, 7, 1) && P.loc == locate(5, 7, 1) && A.joints_out == 1, "it runs out a tile, holding the car still ([why])")
	var/list/decks = P.decks()
	joint_check(decks.len == 1 && (locate(/obj/covers/repairedfloor/rope/boarding/gangplank/vehicle_boom) in locate(5, 6, 1)), "a deck fills the gap it left in the car's edge")
	qdel(post)
	why = P.move_to("out 3 tiles")
	decks = P.decks()
	joint_check(!why && G.loc == locate(5, 9, 1) && decks.len == 3 && A.joints_out == 1, "it runs on out to three tiles with three tiles of deck ([why], [decks.len] decks)")
	why = P.move_to("out 2 tiles")
	decks = P.decks()
	var/stray = joint_live_deck(5, 8)
	joint_check(!why && G.loc == locate(5, 8, 1) && decks.len == 2 && !stray, "drawing it in a tile takes up the deck it no longer needs")
	why = P.move_to("drawn in")
	var/left_deck = FALSE
	for (var/y = 6, y <= 9, y++)
		if (joint_live_deck(5, y))
			left_deck = TRUE
	joint_check(!why && G.loc == locate(5, 6, 1) && !left_deck && A.joints_out == 0, "drawn in, the frame is back and no deck is left")
	joint_check(P.vehicle_group_apply("joint", TRUE) && P.position == "out 3 tiles", "a lever runs it all the way out")
	joint_check(P.vehicle_group_apply("joint", FALSE) && P.is_stowed(), "and draws it all the way in")

	// The crane turntable and vehicle crane, in the middle of the car.
	var/obj/structure/vehicle_joint/rotor/R = new(locate(5, 5, 1))
	var/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle/C = new(locate(5, 5, 1))
	C.fuel = 10
	joint_check(C.turntable() == R && findtext(C.vehicle_problem(), "outriggers"), "a vehicle crane on a stowed turntable won't work ([C.vehicle_problem()])")
	var/list/feet = R.outrigger_feet(A)
	var/turf/left_foot = locate(3, 5, 1)
	var/turf/right_foot = locate(7, 5, 1)
	joint_check(feet.len == 2 && (left_foot in feet) && (right_foot in feet), "the outriggers stand just past both sides")
	var/obj/wall_post = new /obj(locate(7, 5, 1))
	wall_post.density = TRUE
	wall_post.name = "post"
	why = R.move_to("rigged")
	joint_check(findtext(why, "post") && R.is_stowed(), "a post beside the car keeps an outrigger up ([why])")
	qdel(wall_post)
	why = R.move_to("rigged")
	joint_check(!why && A.joints_out == 1 && !C.vehicle_problem() && joint_frame_at(5, 5) && R.loc == locate(5, 5, 1), "rigged, it holds the car still and the crane can work ([why])")
	var/obj/structure/vehicleparts/axis/B = joint_build(9, 4, 2, 2)
	var/obj/item/on_ground = new /obj/item(locate(2, 3, 1))
	var/list/choices = C.haul_choices(on_ground, list())
	var/turf/aboard_spot = choices["Swing it aboard"]
	joint_check(aboard_spot && vehicle_joint_frame_at(A, aboard_spot) && !choices["Set it down beside the vehicle"], "a load on the ground can be swung aboard")
	var/obj/item/on_deck = new /obj/item(locate(4, 4, 1))
	choices = C.haul_choices(on_deck, list())
	var/turf/down_spot = choices["Set it down beside the vehicle"]
	var/turf/across = choices["Swing it onto the [B.name]"]
	joint_check(down_spot && !(locate(/obj/structure/vehicleparts/frame) in down_spot) && !choices["Swing it aboard"], "a load aboard can be set down beside the vehicle")
	joint_check(across && vehicle_joint_frame_at(B, across), "or swung onto another stopped vehicle")
	B.currentspeed = 1
	choices = C.haul_choices(on_deck, list())
	joint_check(!choices["Swing it onto the [B.name]"], "but not onto one that is moving")
	B.currentspeed = 0
	why = R.move_to("stowed")
	joint_check(!why && A.joints_out == 0 && C.vehicle_problem(), "stowing the outriggers frees the car and stops the crane")

/proc/joint_run()
	try
		joint_checks()
	catch(var/exception/e)
		joint_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = joint_failures, "runtime_error" = joint_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_joints_probe
	catch(var/exception/e)
		joint_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		joint_run()
