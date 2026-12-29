// People at the controls (rig: dancing.dm): driving, riding, rowing, flying,
// gunnery and steering a ship.
//
// One slow loop per person at a control looks at what they sit at and what it is
// doing (under way, turning, climbing, firing) and sends a new pose or a looping
// movement only when that changes. It reads the vehicles and never changes them.
// Work, falls and dances go first; the loop takes the limbs back after them.

/// Tenths of a second between looks at the controls, and when nobody is near to see.
#define SEAT_LOOK 3
#define SEAT_LOOK_UNSEEN 20
#define SEAT_LOOK_CHAIR 5
/// Tenths of a second a turn, a step or a shot goes on showing.
#define SEAT_TURN_SHOWS 7
#define SEAT_MOVE_SHOWS 14
#define SEAT_SHOT_SHOWS 4

/obj/effect/dance_rig
	/// What a sitter does at the control: list(kind, going, turning, lift, shot, hands that hold something of their own, time of one round of the movement).
	var/list/seated_at = null

/mob/living/human
	/// Whether the loop below runs for this person.
	var/tmp/limb_seat_on = FALSE
	/// The ship wheel this person last took hold of.
	var/tmp/obj/structure/vehicleparts/shipwheel/limb_helm = null

/// Returns the way this person works a control now, or null when they are at none.
/mob/living/human/proc/limb_control()
	if (lying || stat)
		return null
	if (riding && riding_mob)
		return "mount"
	if (using_cannon)
		return "cannon"
	if (using_object && istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
		return "gun"
	if (limb_helm)
		if (limb_helm.user == src && within_reach(limb_helm, src))
			return "helm"
		SET_WEAK(limb_helm, null)
	var/obj/seat = buckled
	if (!seat)
		return null
	if (istype(seat, /obj/structure/vehicle/bicycle/running))
		return "scoot"
	if (istype(seat, /obj/structure/vehicle/bicycle))
		return "pedal"
	if (istype(seat, /obj/structure/vehicle/motorcycle/forklift))
		return "wheel"
	if (istype(seat, /obj/structure/vehicle/motorcycle))
		return "handlebars"
	if (istype(seat, /obj/structure/vehicle/carriage))
		return "reins"
	if (istype(seat, /obj/structure/vehicle/raft))
		return "paddle"
	if (istype(seat, /obj/structure/vehicle/boat))
		var/obj/structure/vehicle/boat/B = seat
		return B.engine || B.sails ? "tiller" : "oars"
	if (istype(seat, /obj/structure/bed/chair/wheelchair))
		return "wheelchair"
	if (istype(seat, /obj/structure/bed/chair/drivers/aircraft/helicopter))
		return "cyclic"
	if (istype(seat, /obj/structure/bed/chair/drivers/aircraft))
		return "column"
	if (istype(seat, /obj/structure/bed/chair/drivers/tank))
		return "levers"
	if (istype(seat, /obj/structure/bed/chair/drivers))
		return "wheel"
	if (istype(seat, /obj/structure/bed/chair/mgunner))
		return "gun"
	if (istype(seat, /obj/structure/bed/chair/gunner))
		return "sight"
	if (istype(seat, /obj/structure/bed/chair/commander))
		return "periscope"
	if (istype(seat, /obj/structure/bed/chair/loader))
		return "loader"
	if (istype(seat, /obj/structure/bed/chair/carseat))
		return "passenger"
	if (istype(seat, /obj/structure/bed/chair) || istype(seat, /obj/structure/bed/custsofa) || istype(seat, /obj/structure/bed/sofa) || is_stool(seat))
		return "sit"
	return null

/// Returns TRUE when this person sits with nothing to work, so the arms are free for other things.
/mob/living/human/proc/limb_sits()
	return buckled ? (limb_control() in list("sit", "passenger", "loader")) : !!ground_rest

/// Returns the axis of the vehicle this person drives, or null.
/mob/living/human/proc/limb_vehicle_axis()
	if (istype(buckled, /obj/structure/bed/chair/drivers))
		var/obj/structure/bed/chair/drivers/D = buckled
		return D.axis
	if (istype(buckled, /obj/structure/vehicle))
		var/obj/structure/vehicle/V = buckled
		return V.axis
	if (limb_helm)
		return limb_helm.ship
	return null

/// Returns when the gun this person works was last fired.
/mob/living/human/proc/limb_last_shot()
	var/obj/item/weapon/gun/G = using_object
	if (!istype(G))
		G = get_active_hand()
	return istype(G) ? G.last_shot_time : 0

/// Starts moving the limbs of someone who took a control. Safe to call at any time.
/mob/living/human/proc/limb_seat()
	set waitfor = FALSE
	if (limb_seat_on || !limb_control())
		return
	rise_from_ground(TRUE)
	limb_seat_on = TRUE
	var/turf/was_at = loc
	var/last_step = -100
	var/tile_time = 6
	var/heading = null
	var/turned = 0
	var/turned_at = -100
	var/now = null
	while (!QDELETED(src))
		var/kind = limb_control()
		if (!kind)
			break
		if (!body_motion_watched() || !limbs_can())
			if (dance_rig && dance_rig.mode == LIMBS_SEAT)
				qdel(dance_rig)
			now = null
			was_at = loc
			heading = null
			sleep(SEAT_LOOK_UNSEEN)
			continue
		var/obj/structure/vehicleparts/axis/A = limb_vehicle_axis()
		// Under way?
		if (loc != was_at)
			if (world.time - last_step < 20)
				tile_time = round((tile_time + (world.time - last_step)) / 2, 1)
			last_step = world.time
			was_at = loc
		var/going = world.time - last_step < SEAT_MOVE_SHOWS || (A && A.moving && A.currentspeed > 0)
		// Turning, and which way: 1 clockwise.
		var/course = dir2angle(dir)
		if (A && isnum(A.steer_heading))
			course = A.steer_heading
		else if (istype(buckled, /obj/structure/vehicle))
			var/obj/structure/vehicle/ridden = buckled
			if (isnum(ridden.steer_heading))
				course = ridden.steer_heading
		if (!isnull(heading) && course != heading)
			var/by = (course - heading + 540) % 360 - 180
			if (abs(by) > 1 && abs(by) < 180)
				turned = by > 0 ? 1 : -1
				turned_at = world.time
		heading = course
		var/turn_now = world.time - turned_at < SEAT_TURN_SHOWS ? turned : 0
		// Up, down or a shot.
		var/lift = 0
		if (istype(A, /obj/structure/vehicleparts/axis/aircraft))
			var/obj/structure/vehicleparts/axis/aircraft/P = A
			if (P.flight_state != 0)
				lift = P.target_altitude > P.altitude ? 1 : (P.target_altitude < P.altitude ? -1 : 0)
		var/shot = (kind == "gun" || kind == "sight") && world.time - limb_last_shot() < SEAT_SHOT_SHOWS
		var/round_time = limb_seat_round(kind, going, turn_now, shot, tile_time)
		var/obj/effect/dance_rig/R = dance_rig
		// Drawn at another height since (a horse, a deck): the pieces are made again.
		if (R && R.mode == LIMBS_SEAT && R.base_layer != creature_depth_true_layer(src))
			qdel(R)
			R = null
			now = null
		if (R && R.mode == LIMBS_SEAT && R.acting)
			sleep(1) // the arms are busy; the seat goes on after them
			continue
		if (!R || R.mode == LIMBS_IDLE || R.mode == LIMBS_SEAT || R.mode == LIMBS_GAIT)
			R = limbs()
			if (!R)
				now = null
				sleep(SEAT_LOOK)
				continue
			var/way = limb_facing(dir)
			var/armed = limb_seat_armed(kind)
			var/key = "[kind]-[going]-[turn_now]-[lift]-[shot]-[armed]"
			if (R.mode != LIMBS_SEAT || now != "[key]-[way]-[round_time]")
				now = "[key]-[way]-[round_time]"
				R.seat(kind, key, way, round_time, going, turn_now, lift, shot, armed)
				R.hold_shown = null
		else
			now = null
		sleep(kind == "sit" ? SEAT_LOOK_CHAIR : SEAT_LOOK)
	limb_seat_on = FALSE
	if (dance_rig && dance_rig.mode == LIMBS_SEAT)
		dance_rig.rest(2)

/// Returns "r", "l" or "rl" for the hands that hold something of their own while the others are on the control, else null.
/mob/living/human/proc/limb_seat_armed(kind)
	if (kind == "sit" || kind == "passenger" || kind == "loader")
		return "[r_hand ? "r" : ""][l_hand ? "l" : ""]" || null
	if (kind != "mount" && kind != "reins")
		return null
	if (istype(r_hand, /obj/item/weapon) && !istype(r_hand, /obj/item/vehicleparts))
		return "r"
	if (istype(l_hand, /obj/item/weapon) && !istype(l_hand, /obj/item/vehicleparts))
		return "l"
	return null

/// Returns the time one round of this control's movement takes, or 0 when the hands just rest on it.
/proc/limb_seat_round(kind, going, turn_now, shot, tile_time)
	if (shot)
		return 2
	switch (kind)
		if ("pedal", "scoot")
			return going ? Clamp(round(tile_time * 1.5), 5, 14) : 0
		if ("wheelchair")
			return going ? Clamp(round(tile_time * 2), 7, 14) : 0
		if ("paddle", "oars")
			return going ? Clamp(round(tile_time * 2), 12, 22) : 0
		if ("mount")
			return going ? Clamp(round(tile_time * 2), 4, 12) : 0
		if ("reins")
			return going ? 12 : 0
		if ("helm")
			return turn_now ? 10 : 0
	return 0

/// Puts the limbs at a control: into a held pose, or round a movement again and again.
/obj/effect/dance_rig/proc/seat(kind, key, way, round_time, going, turn_now, lift, shot, armed)
	set waitfor = FALSE
	seated_at = list(kind, going, turn_now, lift, shot, armed, round_time)
	var/me = start(LIMBS_SEAT, armed ? 1 : -1)
	if (facing != way)
		face_all(way)
	for (var/obj/effect/dance_rig/R in rigs())
		R.seated_at = seated_at
		R.strike(R.limb_seat_shape(0), SEAT_LOOK, "ease")
	if (!round_time)
		return
	sleep(SEAT_LOOK)
	if (run != me || QDELETED(src) || !dancer)
		return
	for (var/obj/effect/dance_rig/R in rigs())
		R.seat_loop()

/// Returns the pose at the control this rig sits at, at an angle of its movement.
/obj/effect/dance_rig/proc/limb_seat_shape(angle)
	return limb_seat_pose(seated_at[1], angle, facing, seated_at[2], seated_at[3], seated_at[4], seated_at[5], seated_at[6])

/// Goes round the movement at the control again and again.
/obj/effect/dance_rig/proc/seat_loop()
	if (!seated_at || !seated_at[7])
		return
	var/list/tracks = list()
	for (var/i = 0 to 7)
		tracks += list(pose_matrices(limb_seat_shape(i * 45)))
	loop_all(tracks, 0, seated_at[7] / 8)

// "steady" 2 keeps the trunk where the seat's own picture has it, so a head never
// leaves its place in a cockpit, and the bent legs hang from the hips.
/// Returns the pose of a person at a control. The angle runs 0 to 360 through a looping movement.
/proc/limb_seat_pose(kind, angle, way, going, turn_now, lift, shot, armed)
	. = limb_seat_written(kind, angle, way, going, turn_now, lift, shot, armed)
	if (way & (EAST | WEST))
		return
	// The hands are as high and as far ahead as they are side on, and the elbows hang below them.
	var/list/seen_side = limb_seat_written(kind, angle, EAST, going, turn_now, lift, shot, armed)
	var/list/apart = limb_seat_hands(kind)
	if (apart)
		limb_hands_apart(., seen_side, armed && findtext(armed, "r") ? null : apart[1], armed && findtext(armed, "l") ? null : apart[2], way == NORTH)
	return limb_arms_rounded(., seen_side, TRUE, FALSE, inward = (kind == "sit" || kind == "passenger") ? 2 : 0)

/// Returns how many pixels to the right and to the left of the middle of the body this control has the hands, or null when they are where the pose is written.
/proc/limb_seat_hands(kind)
	switch (kind)
		if ("wheel")
			return list(5.5, 5.5)
		if ("levers")
			return list(6, 6)
		if ("column", "periscope")
			return list(4, 4)
		if ("cyclic") // the stick is between the knees, the lever beside the seat
			return list(1.5, 8)
		if ("handlebars")
			return list(8, 8)
		if ("pedal", "scoot")
			return list(7, 7)
		if ("mount", "gun")
			return list(2.5, 2.5)
		if ("reins")
			return list(3, 3)
		if ("paddle") // the left hand on top of it, the right one down over the side
			return list(8, 1)
		if ("oars", "sight")
			return list(5, 5)
		if ("helm")
			return list(7, 7)
	return null

/// Returns that pose as it is written.
/proc/limb_seat_written(kind, angle, way, going, turn_now, lift, shot, armed)
	var/s = sin(angle)
	var/c = cos(angle)
	var/side = way & (EAST | WEST)
	var/ahead = way == EAST ? 1 : -1
	// On the screen a right turn leans right going away from the viewer and left coming towards them.
	var/bank = side ? 0 : (way == NORTH ? turn_now : -turn_now)
	var/list/P
	if (side)
		P = dance_pose(rl = 74, rk = -72, ll = 74, lk = -72)
	else
		P = dance_pose(rl = 10, ll = 10)
		P["r_short"] = 4
		P["l_short"] = 4
	P["steady"] = 2
	// How far each hand moves when the control turns.
	var/r_turn = 14 * turn_now
	switch (kind)
		if ("wheel")
			P["lean"] = bank * 3
			if (side)
				P += list("r_arm" = 58 + r_turn, "r_elbow" = 20, "l_arm" = 58 - r_turn, "l_elbow" = 20)
			else
				P += list("r_arm" = 36 + r_turn, "r_elbow" = -84, "l_arm" = 36 - r_turn, "l_elbow" = -84, "r_ashort" = 1.5, "l_ashort" = 1.5)
		if ("levers")
			// One steering lever pulled back turns the tank to that side.
			var/r_back = turn_now > 0 ? 1 : 0
			var/l_back = turn_now < 0 ? 1 : 0
			if (side)
				P += list("r_arm" = 56 - 40 * r_back, "r_elbow" = 14 + 60 * r_back, "l_arm" = 56 - 40 * l_back, "l_elbow" = 14 + 60 * l_back, "lean" = ahead * (going ? 5 : 2))
			else
				P += list("r_arm" = 14 + 20 * r_back, "r_elbow" = -20 - 40 * r_back, "l_arm" = 14 + 20 * l_back, "l_elbow" = -20 - 40 * l_back, "r_ashort" = 3 - 2 * r_back, "l_ashort" = 3 - 2 * l_back)
		if ("column")
			// Pulled back to climb, pushed to dive, rolled into a turn.
			P["lean"] = side ? ahead * -5 * lift : bank * 7
			P["head"] = side ? ahead * 4 * lift : bank * -5
			if (side)
				P += list("r_arm" = 54 - 18 * lift, "r_elbow" = 26 + 30 * lift, "l_arm" = 54 - 18 * lift, "l_elbow" = 26 + 30 * lift)
			else
				P += list("r_arm" = 32 + r_turn, "r_elbow" = -72, "l_arm" = 32 - r_turn, "l_elbow" = -72, "r_ashort" = 2 - lift, "l_ashort" = 2 - lift)
		if ("cyclic")
			// The right hand has the stick, the left the lever beside the seat.
			P["lean"] = side ? ahead * (going ? 4 : 0) : bank * 6
			P["head"] = bank * -4
			if (side)
				P += list("r_arm" = 48 + r_turn, "r_elbow" = 34, "l_arm" = 14 + 22 * lift, "l_elbow" = 30)
			else
				P += list("r_arm" = 26 + r_turn, "r_elbow" = -78, "l_arm" = 26, "l_elbow" = -8 + 14 * lift, "r_ashort" = 1.5, "l_ashort" = 1.5 + lift)
		if ("handlebars")
			P["lean"] = side ? ahead * (going ? 14 : 4) : bank * 9
			P["head"] = side ? ahead * (going ? -9 : -2) : bank * -6
			if (side)
				P += list("r_arm" = 64 + r_turn * 0.5, "r_elbow" = 14, "l_arm" = 64 - r_turn * 0.5, "l_elbow" = 14, "r_leg" = 52, "r_knee" = -78, "l_leg" = 52, "l_knee" = -78)
			else
				P += list("r_arm" = 44, "r_elbow" = -44, "l_arm" = 44, "l_elbow" = -44, "r_leg" = 20, "r_knee" = -14, "l_leg" = 20, "l_knee" = -14, "r_ashort" = 1.5 - r_turn * 0.08, "l_ashort" = 1.5 + r_turn * 0.08)
		if ("pedal")
			P["lean"] = side ? ahead * (going ? 12 : 5) : bank * 7
			P["head"] = side ? ahead * (going ? -8 : -3) : bank * -5
			if (side)
				P += list("r_arm" = 62, "r_elbow" = 8, "l_arm" = 62, "l_elbow" = 8, "r_leg" = 46 + 22 * s, "r_knee" = -62 - 24 * c, "l_leg" = 46 - 22 * s, "l_knee" = -62 + 24 * c)
			else
				P += list("r_arm" = 40, "r_elbow" = -44, "l_arm" = 40, "l_elbow" = -44, "r_leg" = 9, "l_leg" = 9, "r_short" = 2.5 + 2.5 * s, "l_short" = 2.5 - 2.5 * s, "r_ashort" = 1.5, "l_ashort" = 1.5)
		if ("scoot")
			// No pedals: the feet push off the ground in turn.
			P["lean"] = side ? ahead * 8 : bank * 6
			if (side)
				P += list("r_arm" = 62, "r_elbow" = 8, "l_arm" = 62, "l_elbow" = 8, "r_leg" = 8 + 32 * s, "r_knee" = -14 - 34 * max(0, c), "l_leg" = 8 - 32 * s, "l_knee" = -14 - 34 * max(0, -c))
			else
				P += list("r_arm" = 40, "r_elbow" = -44, "l_arm" = 40, "l_elbow" = -44, "r_leg" = 12, "l_leg" = 12, "r_short" = 2 * max(0, c), "l_short" = 2 * max(0, -c), "r_ashort" = 1.5, "l_ashort" = 1.5)
		if ("mount")
			// Hands give with the animal's stride; the rider sits forward to go and into a turn.
			P["lean"] = side ? ahead * (going ? 9 + 2 * s : 1) : bank * 6
			P["head"] = side ? ahead * (going ? -6 - 2 * s : 0) : bank * -4
			if (side)
				P += list("r_arm" = 42 + 8 * s, "r_elbow" = 34 - 8 * s, "l_arm" = 42 + 8 * s, "l_elbow" = 34 - 8 * s, "r_leg" = 34 - 3 * s, "r_knee" = -46, "l_leg" = 34 - 3 * s, "l_knee" = -46)
			else
				P += list("r_arm" = 28, "r_elbow" = -70, "l_arm" = 28, "l_elbow" = -70, "r_leg" = 26, "r_knee" = -18, "l_leg" = 26, "l_knee" = -18, "r_short" = 1, "l_short" = 1, "r_ashort" = 1.5 + s * 0.6, "l_ashort" = 1.5 + s * 0.6)
		if ("reins")
			P["lean"] = side ? ahead * (going ? 3 : -2) : bank * 4
			var/flick = max(0, s) * 10
			if (side)
				P += list("r_arm" = 46 + flick - r_turn, "r_elbow" = 34 + flick, "l_arm" = 46 + flick + r_turn, "l_elbow" = 34 + flick)
			else
				P += list("r_arm" = 30 - r_turn * 0.5, "r_elbow" = -66 - flick, "l_arm" = 30 + r_turn * 0.5, "l_elbow" = -66 - flick, "r_ashort" = 1.5, "l_ashort" = 1.5)
		if ("paddle")
			// Reach, dip, draw back along the hull.
			if (side)
				P += list("r_arm" = 48 + 42 * s, "r_elbow" = 24 - 18 * c, "l_arm" = 68 + 30 * s, "l_elbow" = 34 - 12 * c, "lean" = ahead * (5 + 9 * s), "head" = ahead * -5 * s)
			else
				P += list("r_arm" = 44 + 10 * c, "r_elbow" = -14 - 22 * s, "l_arm" = 58 + 10 * c, "l_elbow" = -106 - 10 * s, "r_ashort" = 1.5 + 1.5 * s, "l_ashort" = 1 + s, "lean" = 5 + 3 * c)
		if ("oars")
			// The rower swings forward, catches and leans back on both oars.
			if (side)
				P += list("r_arm" = 52 + 26 * s, "r_elbow" = 44 - 40 * s, "l_arm" = 52 + 26 * s, "l_elbow" = 44 - 40 * s, "lean" = ahead * 13 * s, "head" = ahead * -6 * s)
			else
				P += list("r_arm" = 56 + 6 * c, "r_elbow" = -40 - 26 * s, "l_arm" = 56 + 6 * c, "l_elbow" = -40 - 26 * s, "r_ashort" = 1.5 + 1.2 * s, "l_ashort" = 1.5 + 1.2 * s, "nod" = 1 + s)
		if ("tiller")
			// One hand back on the tiller, the other on the side.
			P["lean"] = side ? ahead * -4 : bank * 5
			if (side)
				P += list("r_arm" = -38 + r_turn, "r_elbow" = 16, "l_arm" = 40, "l_elbow" = 10)
			else
				P += list("r_arm" = 48 + r_turn, "r_elbow" = -14, "l_arm" = 28, "l_elbow" = -20)
		if ("wheelchair")
			P["lean"] = side ? ahead * (going ? 6 + 5 * c : 0) : bank * 3
			if (side)
				P += list("r_arm" = 4 - 30 * c, "r_elbow" = 46 + 18 * c, "l_arm" = 4 - 30 * c, "l_elbow" = 46 + 18 * c)
			else
				P += list("r_arm" = 26 + 6 * c, "r_elbow" = -26, "l_arm" = 26 + 6 * c, "l_elbow" = -26, "r_ashort" = 1 + c, "l_ashort" = 1 + c)
		if ("gun")
			// Leaning into the grips; the arms jolt while it fires.
			var/jolt = shot ? 5 * s : 0
			P += list("r_leg" = 12, "r_knee" = -20, "l_leg" = 12, "l_knee" = -20, "r_short" = 0, "l_short" = 0)
			if (side)
				P += list("r_arm" = 72 - jolt, "r_elbow" = 6 + jolt * 2, "l_arm" = 66 - jolt, "l_elbow" = 12 + jolt * 2, "lean" = ahead * (8 - jolt * 0.6), "head" = ahead * 3)
			else
				P += list("r_arm" = 38, "r_elbow" = -72, "l_arm" = 38, "l_elbow" = -72, "r_ashort" = 2 - jolt * 0.2, "l_ashort" = 2 - jolt * 0.2, "nod" = 1)
		if ("sight")
			// Eye to the sight, a hand on each crank.
			var/jolt = shot ? 4 * s : 0
			if (side)
				P += list("r_arm" = 58 + r_turn, "r_elbow" = 20, "l_arm" = 44 - r_turn, "l_elbow" = 30, "lean" = ahead * (12 - jolt), "head" = ahead * 4)
			else
				P += list("r_arm" = 34 + r_turn, "r_elbow" = -70, "l_arm" = 24 - r_turn, "l_elbow" = -44, "r_ashort" = 2, "l_ashort" = 2, "nod" = 2 + jolt * 0.2)
		if ("periscope")
			if (side)
				P += list("r_arm" = 74, "r_elbow" = 74, "l_arm" = 74, "l_elbow" = 74, "lean" = ahead * 4)
			else
				P += list("r_arm" = 60, "r_elbow" = 86, "l_arm" = 60, "l_elbow" = 86, "r_ashort" = 1.5, "l_ashort" = 1.5)
		if ("cannon")
			// Down behind the breech, one hand on it.
			P += list("r_leg" = 40, "r_knee" = -66, "l_leg" = 18, "l_knee" = -46, "r_short" = 0, "l_short" = 0, "steady" = 0)
			if (side)
				P += list("r_arm" = 66, "r_elbow" = 12, "l_arm" = 34, "l_elbow" = 40, "lean" = ahead * 14, "head" = ahead * -4)
			else
				P += list("r_arm" = 44, "r_elbow" = -60, "l_arm" = 26, "l_elbow" = -50, "r_ashort" = 1.5, "l_ashort" = 1.5, "nod" = 1)
		if ("helm")
			// Standing at the wheel; hand over hand while it is turned.
			P = dance_pose(rl = side ? 10 : 8, ll = side ? -8 : 8) + list("steady" = 1)
			var/hand = turn_now ? 20 : 0
			if (side)
				P += list("r_arm" = 74 + hand * s, "r_elbow" = 14 + hand * 0.6 * c, "l_arm" = 62 - hand * s, "l_elbow" = 18 - hand * 0.6 * c, "lean" = ahead * 3)
			else
				P += list("r_arm" = 58 + hand * s, "r_elbow" = 24, "l_arm" = 58 - hand * s, "l_elbow" = 24, "lean" = bank * 4)
		if ("loader")
			if (side)
				P += list("r_arm" = 30, "r_elbow" = 50, "l_arm" = 30, "l_elbow" = 50)
			else
				P += list("r_arm" = 20, "r_elbow" = -56, "l_arm" = 20, "l_elbow" = -56, "r_ashort" = 1, "l_ashort" = 1)
		if ("passenger", "sit")
			// Hands in the lap, swaying the other way from the driver's turn.
			P["lean"] = bank * 5
			if (side)
				P += list("r_arm" = 22, "r_elbow" = 52, "l_arm" = 22, "l_elbow" = 52)
			else
				P += list("r_arm" = 16, "r_elbow" = -52, "l_arm" = 16, "l_elbow" = -52, "r_ashort" = 1, "l_ashort" = 1)
	for (var/s_held in list("r", "l"))
		if (armed && findtext(armed, s_held))
			// The hand with a weapon keeps it ready at the side.
			P["[s_held]_arm"] = side ? 14 : 22
			P["[s_held]_elbow"] = side ? 34 : 8
			P["[s_held]_ashort"] = 0
	return P

#undef SEAT_LOOK
#undef SEAT_LOOK_UNSEEN
#undef SEAT_LOOK_CHAIR
#undef SEAT_TURN_SHOWS
#undef SEAT_MOVE_SHOWS
#undef SEAT_SHOT_SHOWS
