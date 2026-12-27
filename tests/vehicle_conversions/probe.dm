// Car to tank conversions (docs/vehicle-maintenance.md, vehicle_conversions.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 14
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_conversions_probe/New()
	return
var/body_failures = 0
var/body_runtime_error = FALSE
/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/body_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	// A hand-built 2x2 car, front to the north, axis on the front left frame.
	var/list/frames = list()
	for (var/xy in list(list(4, 5), list(5, 5), list(4, 4), list(5, 4)))
		frames += new /obj/structure/vehicleparts/frame(locate(xy[1], xy[2], 1))
	var/obj/structure/vehicleparts/axis/car/A = new(locate(4, 5, 1))
	var/why = A.assemble(NORTH)
	body_check(!why && A.components.len >= 4 && A.hand_built, "the car assembles[why ? ": [why]" : ""]")
	var/obj/structure/vehicleparts/frame/FL = frames[1]
	var/obj/structure/vehicleparts/frame/RL = frames[3]
	A.name = "Probe car"
	A.battery_charge = 42

	// Armour plates are for heavy vehicles.
	var/obj/item/vehicle_body_part/armour_plate/P = new(locate(1, 1, 1))
	body_check(P.wall[1] == "c_armoredwall" && P.wall[4] > 20, "an armour plate makes a tank wall")
	body_check(!FL.armour_allowed() && !FL.fit_body_part(P, "left"), "a car takes no armour plate")

	// The swap needs a loose axis of the other kind and a jack.
	body_check(A.swap_refusal(A.swap_candidate(), null) == "set a loose heavy axis beside it first", "no heavy axis beside it is named")
	var/obj/structure/vehicleparts/axis/heavy/N = new(locate(7, 5, 1))
	body_check(A.swap_candidate() == N, "a loose heavy axis beside the car is found")
	body_check(A.swap_refusal(N, null) == "put a jack under it first", "the swap needs a jack")
	RL.jacked = /obj/item/vehicle_jack
	body_check(!A.swap_refusal(N, null), "jacked, the swap may go ahead")
	why = A.swap_axis(N)
	body_check(!why, "the axis swap succeeds[why ? ": [why]" : ""]")
	body_check(FL.axis == N && RL.axis == N && (FL in N.components) && N.dir == NORTH, "the frames now ride the heavy axis, facing as before")
	body_check(N.name == "Probe car" && N.battery_charge == 42 && N.hand_built, "the name and battery carry across")
	body_check(!A.components.len && get_turf(A) == locate(7, 5, 1), "the old car axis is left loose where the heavy one stood")
	body_check(RL.jacked, "the corner is still on its jack")

	// Now plates go on, and only player plates come off.
	body_check(FL.armour_allowed() && FL.fit_body_part(P, "left") && FL.w_left[1] == "c_armoredwall", "a heavy vehicle takes an armour plate")
	body_check("left" in FL.removable_body_sides(), "a fitted plate can come off")
	var/obj/item/vehicle_body_part/back = FL.remove_body_part("left", locate(1, 1, 1))
	body_check(istype(back, /obj/item/vehicle_body_part/armour_plate) && !FL.plated, "the plate comes off as a plate")
	FL.w_front = list("c_armoredwall", TRUE, TRUE, 55, 90, FALSE, FALSE, FALSE)
	body_check(!("front" in FL.removable_body_sides()), "stock tank armour does not come off")

	// A turret beside it goes on the middle frame with its gun and seat.
	body_check(N.turret_refusal(null) == "set a tank turret beside it first", "no turret beside it is named")
	var/obj/structure/turret/built/B = new(locate(8, 8, 1))
	B.forceMove(locate(6, 4, 1))
	new /obj/structure/bed/chair/gunner(locate(6, 5, 1))
	body_check(!N.turret_refusal(null), "with a turret beside it the turret can be fitted")
	var/obj/structure/turret/built/T = N.fit_turret()
	body_check(T == B && (get_turf(B) in N.assembly_square()) && B.gunner_seat, "the turret stands on the vehicle with its gunner's seat fitted")
	var/list/mid = list(0, 0, 0)
	for (var/obj/structure/vehicleparts/frame/G in N.components)
		mid[1] += G.x * world.icon_size
		mid[2] += G.y * world.icon_size
		mid[3]++
	mid[1] /= mid[3]
	mid[2] /= mid[3]
	body_check(B.x * world.icon_size + B.pixel_x == mid[1] && B.y * world.icon_size + B.pixel_y == mid[2], "the turret is drawn over the middle of the hull (offset [B.pixel_x], [B.pixel_y])")
	var/list/rows = N.conversion_rows()
	body_check(rows.len == 2 && rows[1]["value"] == "Heavy axis (tank)" && findtext(rows[2]["value"], "Needs"), "the window shows the axis and what the turret lacks")

	// And back to a car.
	RL.jacked = /obj/item/vehicle_jack
	body_check(N.swap_candidate() == A, "the old car axis is offered to swap back")

	// A jeep takes a rear gun mount on a pintle at the back, centred across, over the tailgate.
	var/list/jf = list()
	for (var/xy in list(list(1, 9), list(2, 9), list(1, 8), list(2, 8), list(1, 7), list(2, 7)))
		jf += new /obj/structure/vehicleparts/frame(locate(xy[1], xy[2], 1))
	var/obj/structure/vehicleparts/axis/car/J = new(locate(1, 9, 1))
	why = J.assemble(NORTH)
	body_check(!why && J.hand_built, "a 2x3 jeep assembles[why ? ": [why]" : ""]")
	body_check(J.turret_refusal(null) == "set a gun mount beside it first", "a car with nothing beside it asks for a gun mount")
	new /obj/structure/turret/built(locate(3, 9, 1))
	body_check(J.turret_refusal(null) == "a car carries a gun mount, not a tank turret", "a car refuses a tank turret")
	var/obj/structure/turret/built/gun_mount/rear/GM = new(locate(3, 7, 1))
	var/obj/item/weapon/gun/projectile/automatic/stationary/MG = new /obj/item/weapon/gun/projectile/automatic/stationary/m2browning(locate(3, 8, 1))
	new /obj/structure/bed/chair/gunner(locate(3, 8, 1))
	body_check(!J.turret_refusal(null), "with a gun mount beside it the car can take it")
	var/list/jrows = J.conversion_rows()
	body_check(jrows.len == 2 && jrows[2]["label"] == "Gun mount" && jrows[2]["value"] == "None", "the window offers a gun mount on a car")
	var/obj/structure/turret/built/F2 = J.fit_turret()
	body_check(F2 == GM && GM.y == 7 && (GM.x == 1 || GM.x == 2), "the rear mount goes on the rear row")
	body_check((MG in GM.weapons) && GM.gunner_seat && !GM.lacking().len, "it takes the machine gun and the gunner's seat")
	body_check(seat_turret(GM.gunner_seat) == GM && !J.loose_beside(/obj/structure/bed/chair/gunner), "a seat fitted to a gun is not loose for another mount")
	J.hand_built = FALSE
	var/list/bulk_rows = J.conversion_rows()
	body_check(bulk_rows.len == 2 && length(bulk_rows[1]["buttons"]) && bulk_rows[2]["value"] == "Fitted", "a bulk-built vehicle keeps 1:1 conversion parity")
	J.non_dismantlable = TRUE
	var/list/locked_rows = J.conversion_rows()
	body_check(locked_rows.len == 2 && findtext(locked_rows[1]["value"], "locked") && !locked_rows[1]["buttons"] && !locked_rows[2]["buttons"] && J.turret_refusal(null), "a non-dismantlable vehicle offers no swap or fit")
	J.non_dismantlable = FALSE
	J.hand_built = TRUE
	body_check(abs(GM.pixel_x) == 16 && GM.pixel_y == -14, "it is drawn centred across the jeep and pushed back over the tailgate (offset [GM.pixel_x], [GM.pixel_y])")
	var/obj/structure/vehicleparts/frame/rear = locate() in get_turf(GM)
	var/open_bed = TRUE
	for (var/obj/structure/vehicleparts/frame/RF in J.components)
		if ((J.frame_row(RF) == "rear") != RF.noroof)
			open_bed = FALSE
	body_check(rear && open_bed && !rear.sunroof, "the back row becomes an open bed and the rest keeps its roof")
	body_check(GM.icon_state == "mounted_heavy" && GM.underlays.len == 1, "it is drawn as a pintle-mounted heavy gun on its clamp")
	body_check(GM.layer > 11 && GM.layer < 11.5, "the gun draws over the roof and under roof riders (layer [GM.layer])")
	jrows = J.conversion_rows()
	body_check(jrows[2]["value"] == "Fitted", "the window shows the mount fitted")
	var/obj/structure/bed/chair/gunner/rear_seat = GM.gunner_seat
	body_check(rear_seat.pixel_x == GM.pixel_x && rear_seat.pixel_y == GM.pixel_y + 12, "the rear gunner stands inside the back, forward of the gun (seat [rear_seat.pixel_x], [rear_seat.pixel_y])")
	GM.azimuth = 180
	GM.update_icon()
	body_check(rear_seat.pixel_x == GM.pixel_x && rear_seat.pixel_y == GM.pixel_y + 12, "and stays inside when the gun points back")

	// A second jeep takes a roof gun mount over a sunroof in the middle of its roof.
	var/list/kf = list()
	for (var/xy in list(list(12, 9), list(13, 9), list(12, 8), list(13, 8), list(12, 7), list(13, 7)))
		kf += new /obj/structure/vehicleparts/frame(locate(xy[1], xy[2], 1))
	var/obj/structure/vehicleparts/axis/car/K = new(locate(12, 9, 1))
	why = K.assemble(NORTH)
	body_check(!why, "a second jeep assembles[why ? ": [why]" : ""]")
	var/obj/structure/turret/built/gun_mount/RM = new(locate(14, 9, 1))
	var/obj/item/weapon/gun/projectile/automatic/stationary/MG2 = new /obj/item/weapon/gun/projectile/automatic/stationary/m2browning(locate(14, 8, 1))
	var/obj/structure/bed/chair/gunner/GS = new(locate(14, 8, 1))
	body_check(RM.placement == "roof" && !K.turret_refusal(null), "the car can take a roof gun mount")
	body_check(K.fit_turret() == RM && RM.y == 8, "the roof mount goes on the middle row")
	body_check(abs(RM.pixel_x) == 16 && RM.pixel_y == 0, "it is drawn over the middle of the roof (offset [RM.pixel_x], [RM.pixel_y])")
	var/obj/structure/vehicleparts/frame/mid_f = locate() in get_turf(RM)
	body_check(mid_f && !mid_f.noroof && mid_f.sunroof, "its frame keeps the roof with a sunroof cut in it")
	body_check((MG2 in RM.weapons) && RM.gunner_seat == GS && RM.underlays.len == 1, "it carries the gun over its hatch ring")
	body_check(vehicle_deck_hatch(mid_f), "the gunner can climb out through the sunroof")
	body_check(gun_mount_family(new /obj/item/weapon/gun/projectile/automatic/stationary/vickers(null)) == "water" && gun_mount_family(new /obj/item/weapon/gun/projectile/automatic/stationary/mg34(null)) == "medium", "each gun is drawn as its kind of mounted gun")
	body_check(GS.pixel_x == RM.pixel_x && GS.pixel_y == RM.pixel_y - 4, "the roof gunner stands in the hatch just behind the gun (seat [GS.pixel_x], [GS.pixel_y])")

/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_conversions_probe
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
