// Folding wings (vehicle_joints.dm): a wing fold on a twin's wing root folds
// the outer column up over it, the plane can still taxi, and it can't take off
// until the wing is spread again. Runs on a clean patch and removes what it builds.

/proc/aircraft_wing_fold_loose(x, y)
	for (var/obj/structure/vehicleparts/frame/W in locate(x, y, 1))
		if (W.wing_folded && !W.axis)
			return W
	return null

/proc/aircraft_wing_fold_checks()
	aircraft_clear_patch(11, 4, 20, 16)
	// A twin facing south at x 11-15, y 10-13: its left wing is the x 15 column.
	aircraft_lay_sections(11, 10, 15, 13)
	for (var/list/C in list(list(12, 10), list(14, 10)))
		new /obj/structure/engine/internal/gasoline/premade/v6/aircraft(locate(C[1], C[2], 1))
		new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/fueledgasoline(locate(C[1], C[2], 1))
	new /obj/structure/bed/chair/drivers/aircraft/loose(locate(13, 11, 1))
	for (var/list/C in list(list(11, 10), list(15, 10), list(11, 13), list(15, 13)))
		new /obj/structure/vehicleparts/movement(locate(C[1], C[2], 1))
	var/obj/structure/vehicleparts/axis/aircraft/airframe/T = new(locate(13, 12, 1))
	aircraft_check(isnull(T.assemble(SOUTH)) && T.frames().len == 20, "wing fold: the twin assembles facing south")
	var/obj/structure/vehicle_joint/wing_fold/J = new(locate(14, 11, 1))
	aircraft_check(J.joint_axis() == T && J.pick_side(T) == "left", "wing fold: on the left wing root it folds the left wing")
	var/obj/structure/vehicle_joint/wing_fold/K = new(locate(13, 12, 1))
	var/middle = K.move_to("folded")
	aircraft_check(findtext(middle, "wing root"), "wing fold: one in the middle of the plane has nothing to fold ([middle])")
	qdel(K)

	// Something standing on the wing keeps it down.
	var/obj/item/box = new /obj/item(locate(15, 12, 1))
	box.name = "box"
	var/why = J.move_to("folded")
	aircraft_check(findtext(why, "box") && J.is_stowed() && T.frames().len == 20, "wing fold: a box on the wing keeps it spread ([why])")
	qdel(box)

	// A hangar's upper floor over the wing is not on it.
	var/obj/structure/loft/upper = new /obj/structure/loft(locate(15, 12, 1))
	aircraft_check(isnull(J.move_refusal(T, "folded")), "wing fold: a hangar's upper floor over the wing doesn't keep it spread ([J.move_refusal(T, "folded")])")
	qdel(upper)

	// Folded: the outer column stands loose over the wing root's column, the gear moves in.
	var/obj/structure/vehicleparts/frame/corner = vehicle_joint_frame_at(T, locate(15, 10, 1))
	var/obj/structure/vehicleparts/movement/gear = corner ? corner.mwheel : null
	aircraft_check(gear, "wing fold: the left front corner has its gear")
	why = J.move_to("folded")
	aircraft_check(!why && J.position == "folded" && T.frames().len == 16 && T.joints_out == 0, "wing fold: it folds and leaves the plane free to taxi ([why], [T.frames().len] sections)")
	var/folded = 0
	for (var/y = 10, y <= 13, y++)
		if (aircraft_wing_fold_loose(14, y))
			folded++
	aircraft_check(folded == 4 && !(locate(/obj/structure/vehicleparts/frame) in locate(15, 11, 1)), "wing fold: all four sections of the outer column stand over the wing root's column")
	var/obj/structure/vehicleparts/frame/root = vehicle_joint_frame_at(T, locate(14, 10, 1))
	aircraft_check(gear && gear.loc == locate(14, 10, 1) && gear.connected == root && root.mwheel == gear, "wing fold: the corner gear moves in under the wing root")
	aircraft_check(get_turf(T) == locate(14, 10, 1) && T.corners[1] && T.corners[2] && T.corners[3] && T.corners[4], "wing fold: the controls move to the new front-left section and the corners are rebuilt")
	var/refusal = T.flight_part_refusal()
	aircraft_check(findtext(refusal, "folded"), "wing fold: it can't take off folded ([refusal])")
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	aircraft_check(!codec.encode(T) && findtext(codec.last_error, "Spread the wings"), "wing fold: a folded plane isn't packed away ([codec.last_error])")
	T.add_transporting(FALSE)
	var/obj/structure/vehicleparts/frame/tip = aircraft_wing_fold_loose(14, 11)
	aircraft_check(tip && (tip in T.transporting), "wing fold: the folded sections ride as cargo")

	// Spread again: everything goes back out and joins the plane.
	var/obj/item/crate = new /obj/item(locate(15, 12, 1))
	crate.density = TRUE
	crate.name = "crate"
	why = J.move_to("spread")
	aircraft_check(findtext(why, "crate") && J.position == "folded", "wing fold: a crate where the wing would go keeps it folded ([why])")
	qdel(crate)
	why = J.move_to("spread")
	var/obj/structure/vehicleparts/frame/tip_back = vehicle_joint_frame_at(T, locate(15, 11, 1))
	aircraft_check(!why && J.is_stowed() && T.frames().len == 20 && tip_back == tip && !tip.wing_folded && tip.density, "wing fold: spread, the wing joins the plane again ([why])")
	aircraft_check(gear.loc == locate(15, 10, 1) && gear.connected == vehicle_joint_frame_at(T, locate(15, 10, 1)) && !root.mwheel, "wing fold: the gear goes back out to the corner")
	aircraft_check(get_turf(T) == locate(15, 10, 1) && !T.wing_fold_refusal(), "wing fold: the controls go back to the corner and it may take off")
	aircraft_check(J.vehicle_group_apply("joint", TRUE) && J.position == "folded" && T.frames().len == 16, "wing fold: a lever folds it")
	aircraft_check(J.vehicle_group_apply("joint", FALSE) && J.is_stowed() && T.frames().len == 20, "wing fold: and spreads it")

	// Folded again, it taxis and turns; the folded sections go with it.
	why = J.move_to("folded")
	aircraft_check(!why, "wing fold: it folds again for the taxi ([why])")
	T.engine.on = TRUE
	T.moving = TRUE
	T.currentspeed = 1
	T.vehicle_m_delay = T.get_speed()
	var/s1 = aircraft_step(T)
	var/s2 = aircraft_step(T)
	aircraft_check(s1 && s2 && aircraft_wing_fold_loose(14, 9) == tip, "wing fold: folded, it taxis forward two tiles with the wing over the root")
	aircraft_check(aircraft_taxi_turn(T, "left") && T.dir == EAST, "wing fold: folded, it turns")
	var/over = 0
	for (var/obj/structure/vehicleparts/frame/F in T.frames())
		for (var/obj/structure/vehicleparts/frame/W in F.loc)
			if (W.wing_folded && !W.axis)
				over++
	aircraft_check(over == 4 && !T.airborne(), "wing fold: after the turn all four folded sections still stand over the plane ([over])")
	T.moving = FALSE
	T.currentspeed = 0
	T.engine.on = FALSE
	why = J.move_to("spread")
	aircraft_check(!why && T.frames().len == 20 && !T.wing_fold_refusal(), "wing fold: it spreads again facing its new way ([why])")
	var/obj/structure/vehicleparts/frame/out_tip = tip
	aircraft_check(out_tip.axis == T && out_tip.dir == EAST && get_dist(out_tip, J) == 1, "wing fold: the wing tip is back beside the wing root, facing east")
	qdel(J)
	T.take_apart()
	for (var/obj/O in block(locate(11, 4, 1), locate(20, 16, 1)))
		if (istype(O, /obj/structure/engine) || istype(O, /obj/item/weapon/reagent_containers/glass/barrel/fueltank) || istype(O, /obj/structure/bed/chair) || istype(O, /obj/structure/vehicleparts/movement))
			qdel(O)
	qdel(T)
	aircraft_clear_patch(11, 4, 20, 16)
