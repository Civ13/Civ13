// A view turned to any angle (code/modules/free_view/), without a client: what stands and what lies, the angles, the
// matrices that keep things upright, the depth order and the held movement keys.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1

/obj/map_metadata/free_view_probe/New()
	map = src

var/free_view_failures = 0
var/free_view_runtime_error = FALSE

/proc/free_view_check(condition, label)
	if (!condition)
		free_view_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	free_view_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/mob/living/human/free_view_probe/New()
	return

/// Returns where matrix M takes the point (x, y).
/proc/free_view_point(matrix/M, x, y)
	return list(M.a * x + M.b * y + M.c, M.d * x + M.e * y + M.f)

/proc/free_view_near(a, b)
	return abs(a - b) < 0.01

/// Stands in for a client: a body and nothing else.
/datum/free_view_probe_owner
	var/mob/mob = null

/// A view whose turns are over at once, on or off a vehicle as the check says.
/datum/free_view/civ13/probe
	var/vehicle_bearing = null

/datum/free_view/civ13/probe/fv_follow_bearing()
	return vehicle_bearing

/datum/free_view/civ13/probe/fv_pivot_update()
	return FALSE

/datum/free_view/civ13/probe/start_leg(now)
	turn_from = goal
	turn_to = goal
	turn_time = 0

/// Checks that the view goes back once the player is off the vehicle.
/proc/free_view_ashore_checks(mob/rider)
	var/datum/free_view_probe_owner/O = new
	O.mob = rider
	var/datum/free_view/civ13/probe/V = new(null)
	V.owner = O
	V.set_follow(TRUE)
	free_view_check(free_view_near(V.bearing_now(), 0), "north stays up until the player gets on something")
	V.vehicle_bearing = 90
	V.fv_follow_update()
	free_view_check(V.aboard && free_view_near(V.bearing_now(), 90), "aboard, her bow is up")
	V.vehicle_bearing = 180
	V.fv_follow_update()
	free_view_check(free_view_near(V.bearing_now(), 180), "and stays up as she turns")
	V.vehicle_bearing = null
	V.fv_follow_update()
	free_view_check(!V.aboard && free_view_near(V.bearing_now(), 0), "the view turns back once the player is off her ([V.bearing_now()])")
	V.own_turn = TRUE
	V.turn_to(45)
	V.vehicle_bearing = 90
	V.fv_follow_update()
	free_view_check(free_view_near(V.bearing_now(), 90), "a view turned by hand on land still puts the next bow up ([V.bearing_now()])")
	V.own_turn = TRUE
	V.turn_to(120)
	V.fv_follow_update()
	V.vehicle_bearing = 180
	V.fv_follow_update()
	free_view_check(free_view_near(V.bearing_now(), 210), "turned by hand aboard, it keeps to that side of her ([V.bearing_now()])")
	V.vehicle_bearing = null
	V.fv_follow_update()
	free_view_check(free_view_near(V.bearing_now(), 45), "and the player gets the view they came with ([V.bearing_now()])")
	V.follow_off = 0
	V.vehicle_bearing = 270
	V.fv_follow_update()
	V.set_follow(FALSE)
	free_view_check(free_view_near(V.bearing_now(), 45), "or when they stop following her while aboard ([V.bearing_now()])")
	map.camera_alignment = TRUE
	V.set_follow(TRUE)
	V.vehicle_bearing = null
	V.fv_follow_update()
	free_view_check(free_view_near(V.bearing_now(), 270), "where north is hidden the view stays as it lay ([V.bearing_now()])")
	map.camera_alignment = FALSE
	V.owner = null
	qdel(V)

/proc/free_view_checks()
	// ---- What lies and what stands ----
	for (var/kind in list(/obj/structure/table/wood, /obj/structure/simple_door/key_door/anyone/wood, /obj/structure/window, /obj/structure/bed/wood, /obj/structure/railing/built, /obj/structure/loft/built, /obj/covers/brick_wall, /obj/covers/wood))
		free_view_check(!view_type_stands(kind), "[kind] turns with the ground")
	for (var/kind in list(/obj/structure/bed/chair/wood, /obj/structure/closet/cabinet, /obj/structure/bookcase, /obj/structure/wild/tree/live_tree, /obj/structure/lamp, /mob/living/human, /obj/item/weapon/wrench))
		free_view_check(view_type_stands(kind), "[kind] stands")
	var/turf/here = locate(5, 5, 1)
	var/obj/structure/closet/crate/wide = new(here)
	free_view_check(wide.view_stands(), "a crate stands")
	wide.bound_width = 64
	free_view_check(!wide.view_stands(), "a thing two tiles wide keeps to its tiles")
	free_view_check(!here.view_stands(), "a floor lies")

	// ---- Angles ----
	free_view_check(free_view_quarter(0) == 0 && free_view_quarter(44) == 0 && free_view_quarter(46) == 90 && free_view_quarter(181) == 180 && free_view_quarter(300) == 270 && free_view_quarter(316) == 0 && free_view_quarter(-20) == 0, "the nearest quarter to a bearing")
	for (var/quarter in list(0, 90, 180, 270))
		var/list/fast = free_view_screen_offset(7, 3, quarter)
		var/list/slow = sea_view_screen_vector(7, 3, angle2dir(quarter))
		free_view_check(fast[1] == slow[1] && fast[2] == slow[2], "a world offset on a screen with [quarter] at its top ([fast[1]],[fast[2]])")

	// ---- Upright ----
	// The ground turns off degrees anticlockwise about the view's middle; a picture 10 pixels over its foot must end 10 pixels straight up from where its foot went.
	for (var/off in list(-45, -10, 30, 45))
		var/matrix/ground = orbit_map_turn_matrix(-off)
		var/matrix/own = free_view_upright(off, 10)
		var/list/foot = free_view_point(ground, 100, 40)
		var/list/moved = free_view_point(own, 0, 0) // the picture's middle, from where it was
		var/list/middle = free_view_point(ground, 100 + moved[1], 50 + moved[2])
		free_view_check(free_view_near(middle[1], foot[1]) && free_view_near(middle[2], foot[2] + 10), "turned [off] degrees, a tall picture stands straight up from its foot ([middle[1] - foot[1]], [middle[2] - foot[2]])")
		var/matrix/both = own * ground
		free_view_check(free_view_near(both.a, 1) && free_view_near(both.b, 0), "turned [off] degrees, a standing picture is upright")

	// ---- Depth ----
	var/turf/north = locate(5, 9, 1)
	var/turf/east = locate(9, 5, 1)
	free_view_check(view_depth_key(here, 0) > view_depth_key(north, 0) && view_depth_key(here, 90) > view_depth_key(east, 90) && view_depth_key(here, 180) < view_depth_key(north, 180), "what is lower on the screen is nearer, whichever way it is turned")
	free_view_check(view_depth_key(here, 45) > view_depth_key(north, 45) && view_depth_key(here, 45) > view_depth_key(east, 45), "between two quarters both count")
	for (var/d in cardinal)
		free_view_check(free_view_near(view_depth_key(east, dir2angle(d)), creature_depth_key(east, d)), "the depth at a quarter is the creatures' own ([dir2text(d)])")

	// ---- A creature hidden for a turned view gets its look back ----
	var/mob/living/human/free_view_probe/walker = new(here)
	var/flags = walker.appearance_flags
	walker.creature_depth_hide()
	free_view_check((walker.appearance_flags & KEEP_TOGETHER) && walker.render_target, "a creature drawn through its pictures is kept in one piece")
	walker.creature_depth_show()
	free_view_check(walker.appearance_flags == flags && !walker.render_target, "and is as it was afterwards")

	// ---- People up on a storey ----
	free_view_check(creature_depth_fits(walker), "someone on the ground joins the depth order")
	walker.layer = LOFT_WALKER_LAYER
	free_view_check(creature_depth_fits(walker), "and so does someone up on a storey")
	walker.creature_depth_hide()
	var/image/picture = walker.creature_depth_picture(NORTH)
	free_view_check(picture.overlays.len == 1, "an empty picture is drawn after somebody's own, so the client lets go of it ([picture.overlays.len])")
	free_view_check(creature_depth_layer(walker, NORTH) > LOFT_WALKER_LAYER - 0.05 && creature_depth_layer(walker, NORTH) < LOFT_WALKER_LAYER + 0.05, "who is drawn over the storey's floor, not under it ([creature_depth_layer(walker, NORTH)])")
	walker.creature_depth_set_layer(MOB_LAYER)
	free_view_check(walker.layer == FLOAT_LAYER && creature_depth_layer(walker, NORTH) < LOFT_WALKER_LAYER - 1, "coming down while a view is turned puts them back among the others")
	walker.creature_depth_keep_together(TRUE)
	walker.creature_depth_show()
	free_view_check(walker.layer == MOB_LAYER && (walker.appearance_flags & KEEP_TOGETHER), "kept in one piece by the storey, they stay so when the view is square again")
	walker.creature_depth_keep_together(FALSE)

	// ---- Dancers ----
	walker.creature_depth_hide()
	var/image/shown = walker.creature_depth_image(NORTH)
	var/plain = shown.render_source
	var/obj/effect/dance_rig/rig = walker.limbs()
	shown = walker.creature_depth_image(NORTH) // as the next pass does: a picture no player sees is only aimed when it is asked for
	free_view_check(plain == walker.render_target && rig.render_target && shown.render_source == rig.render_target, "a dancer is shown from the picture of their moving limbs")
	walker.creature_depth_show()
	free_view_check(!rig.render_target, "and draws themselves once the view is square again")
	walker.creature_depth_hide()
	shown = walker.creature_depth_image(NORTH)
	free_view_check(rig.render_target && shown.render_source == rig.render_target, "a dancer already dancing when the view turns too")
	// A deck comes round under somebody in the middle of a movement.
	walker.dir = EAST
	rig.face_all(EAST)
	rig.mode = LIMBS_ONCE
	rig.home = EAST
	var/obj/effect/dance_rig/turned_side = rig.seen_from(90)
	walker.facing_dir = EAST
	walker.carried_round(-90)
	free_view_check(walker.dir == SOUTH && walker.facing_dir == SOUTH, "a deck that comes round turns who stands on it, and the way they hold themselves to")
	free_view_check(rig.facing == SOUTH && rig.home == SOUTH && turned_side.facing == turn(SOUTH, 90) && turned_side.home == turn(SOUTH, 90), "their moving limbs turn with them at once, from every side they are seen from ([rig.facing], [turned_side.facing])")
	var/obj/effect/limb_piece/turned_head = rig.pieces["head"]
	free_view_check(rig.hung && !rig.face_dirty && turned_head.dir == SOUTH, "and so do the pieces they are drawn from ([rig.hung], [turned_head.dir])")
	walker.facing_dir = null
	qdel(rig)
	shown = walker.creature_depth_image(NORTH)
	free_view_check(shown.render_source == walker.render_target, "and is shown as before when the dance ends")
	walker.creature_depth_show()

	// ---- Somebody carried over a crowd ----
	var/mob/living/human/free_view_probe/surfer = new(locate(here.x + 1, here.y, here.z))
	var/obj/effect/dance_rig/carried = surfer.limbs()
	var/obj/effect/dance_rig/under = walker.limbs()
	carried.mode = LIMBS_DANCE
	carried.dance = "crowd surf"
	for (var/list/way in list(list(EAST, "ahead"), list(WEST, "behind"), list(NORTH, "left"), list(SOUTH, "right")))
		under.home = way[1]
		// Somebody to the east is on the right of a dancer facing north, which is drawn on the left of one facing us.
		free_view_check(under.hands_reach() == way[2], "facing [dir2text(way[1])], hands find who is carried to the east [way[2]] ([under.hands_reach()])")
	// Before they are up there, whoever they face takes their foot and whoever stands beside them helps.
	carried.carried = "up"
	carried.round_start = world.time
	surfer.dir = WEST
	free_view_check(under.hands_reach() == "lift 0 [EAST]", "whoever they face turns to them and takes their foot ([under.hands_reach()])")
	surfer.dir = NORTH
	free_view_check(under.hands_reach() == "help 0 [EAST]", "whoever stands beside them helps ([under.hands_reach()])")
	surfer.loc = locate(here.x + 1, here.y + 1, here.z)
	under.hands_reach()
	under.by = 90
	free_view_check(under.hands_reach() == "help 0 [turn(EAST, 90)]", "and keeps their own direction for somebody who sees them from another side ([under.hands_reach()])")
	under.by = 0
	surfer.loc = locate(here.x + 1, here.y, here.z)
	carried.round_start = world.time + 3 * under.beat
	free_view_check(under.hands_reach() == "wait", "and not before it is time ([under.hands_reach()])")
	surfer.layer_update()
	free_view_check(surfer.layer > RIDER_LAYER, "they stay over everybody on their tile as they live on")
	carried.face_all(NORTH)
	free_view_check(carried.shadow.layer < MOB_LAYER && (carried.shadow.appearance_flags & KEEP_APART), "while their shadow lies under everybody ([carried.shadow.layer])")
	carried.mode = LIMBS_IDLE
	surfer.layer_update()
	free_view_check(surfer.layer == MOB_LAYER, "and are back among them once they are let down")
	carried.face_all(NORTH)
	free_view_check(!(carried.shadow.appearance_flags & KEEP_APART), "with their shadow")
	// Seen from the side and from the front, the highest hand of those under them touches the body, or ends inside it.
	for (var/way in list(EAST, SOUTH))
		var/seen = way == EAST ? 3 : 4 // the poses of a move, side on and from the front
		under.facing = way
		carried.facing = way
		var/hands = -100
		for (var/list/move in dance_rave_moves("crowd hands", "under"))
			var/list/at = under.pose_matrices(move[seen])
			for (var/s in list("r", "l"))
				var/list/end = free_view_point(at["[s]_fore"], under.joints.hand_x(s, way), under.joints.hand_y)
				hands = max(hands, free_view_point(at["body"], end[1], end[2])[2])
		for (var/list/move in dance_rave_moves("crowd surf", "on"))
			var/list/at = carried.pose_matrices(move[seen])
			var/list/back = free_view_point(at["torso"], way == EAST ? -4 : -5, 0) // the side they lie on
			var/low = free_view_point(at["body"], back[1], back[2])[2]
			free_view_check(hands >= low - 1, "facing [dir2text(way)], hands reach whoever they carry (hands at [hands], the body's underside at [low])")
	qdel(under)
	qdel(carried)
	qdel(surfer)

	// ---- The light of a lamp ----
	for (var/list/lamp in list(list(0, 0, 0), list(0, 30, 0), list(90, -40, 0), list(270, 45, 16)))
		var/off = lamp[2]
		var/rise = lamp[3]
		var/matrix/lies = free_view_beam(lamp[1], off, list(6, 26), rise)
		// The map's planes turn the other way by off; what is drawn on them ends up here on the screen.
		var/list/start = free_view_point(orbit_map_turn_matrix(-off), lies.c, lies.f)
		free_view_check(free_view_near(start[1], 6) && free_view_near(start[2], 26), "turned to [lamp[1]] and [off] more, light starts on the lens ([start[1]], [start[2]])")
		var/list/far = free_view_point(lies, 0, -100)
		var/list/way = free_view_screen_offset(0, -100, lamp[1])
		free_view_check(free_view_near(far[1] - lies.c, way[1]) && free_view_near(far[2] - lies.f, way[2]), "and falls on the same tiles")

	// ---- Pictures of what lies ----
	var/datum/free_view/civ13/L = new(null)
	L.quarter = 90
	var/obj/item/one = new(here)
	var/obj/item/two = new(here)
	var/image/first = L.lying_picture(one)[FREE_PIC_IMAGE]
	var/image/second = L.lying_picture(two)[FREE_PIC_IMAGE]
	free_view_check(first.appearance == second.appearance && second.loc == two && second.override, "two equal things on the ground share one look, each on its own")
	two.color = "#FF0000"
	second = L.lying_picture(two)[FREE_PIC_IMAGE]
	free_view_check(first.appearance != second.appearance, "a thing that looks different has a look of its own")
	L.quarter = 180
	second = L.lying_picture(one)[FREE_PIC_IMAGE]
	free_view_check(first.appearance != second.appearance, "and so has the same thing on another quarter")

	// ---- What lies on a deck that leans ----
	var/obj/structure/vehicleparts/frame/plank = new(here)
	var/list/made = L.lying_picture(plank, TRUE)
	var/image/free_view_picture/ride = made[FREE_PIC_IMAGE]
	free_view_check(ride.core && !(ride.appearance_flags & RESET_TRANSFORM), "a picture of a plank leans and swings with the plank")
	var/matrix/lean = matrix()
	lean.Scale(1.04)
	lean.Turn(12)
	plank.transform = lean
	plank.pixel_x = 7
	free_view_check(L.lying_same(plank, ride), "a plank that only leans keeps its picture")
	plank.color = "#FF0000"
	free_view_check(!L.lying_same(plank, ride), "one that looks different does not")
	plank.color = null
	plank.transform = matrix(1, 0, 9, 0, 1, 0)
	free_view_check(!L.lying_same(plank, ride) && !free_view_rides(matrix(2, 0, 0, 0, 1, 0)), "nor one its transform shifts or stretches")
	ride = L.lying_picture(plank, TRUE)[FREE_PIC_IMAGE]
	free_view_check(!ride.core && (ride.appearance_flags & RESET_TRANSFORM), "whose picture copies the transform instead")
	free_view_check(length(L.turns_ahead(plank)) == 4 && !length(L.turns_ahead(one)), "a plank's looks facing every way are sent before she turns")
	free_view_check(!length(L.turns_ahead(plank)), "and only once")
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(1, 1, 1))
	var/sent = length(L.turns_ahead(mast))
	mast.icon_state = mast.movement_icon
	free_view_check(sent == 4 && length(L.turns_ahead(mast)) == 4, "a mast is sent again once her sail is set")
	qdel(mast)
	qdel(plank)
	var/image/bit = image(one.icon, one.icon_state)
	free_view_check(!L.standing_overlays(list(bit)), "overlays without an offset stay as they are")
	bit.pixel_x = 5
	var/list/bits = L.standing_overlays(list(bit))
	var/image/moved = bits[1]
	free_view_check(!moved.pixel_x && moved.pixel_w == 5, "an overlay's offset is kept to the screen")
	qdel(L)

	// ---- A view that goes round with a ship ----
	var/datum/free_view/civ13/F = new(null)
	F.set_follow(TRUE)
	free_view_check(free_view_following == 1, "a view that goes round with a ship is counted")
	F.aboard = TRUE
	F.turn_from = 0
	F.turn_to = 90
	F.quarter = 90
	F.turn_start = world.time
	F.turn_time = 6
	F.swing = list(6, 1, -2, -90)
	F.swing_nodes = free_view_swing_nodes(F.turn_time, 6)
	var/list/bends = F.leg_angles()
	free_view_check(bends.len > 6 && free_view_near(bends[1], -90) && free_view_near(bends[bends.len], 0), "it swings through the whole quarter ([bends[1]] to [bends[bends.len]])")
	var/uneven = 0
	for (var/k = 2 to bends.len)
		free_view_check(bends[k] >= bends[k - 1], "without turning back")
		uneven = max(uneven, abs(bends[k] - bends[k - 1] - 90 / (bends.len - 1)))
	free_view_check(uneven > 1, "gathering way and settling as she does")
	var/list/begins = F.pivot_at(1)
	var/list/rest = F.pivot_at(bends.len)
	free_view_check(free_view_near(begins[1], -96) && free_view_near(begins[2], 32) && !rest[1] && !rest[2], "about the player, who is brought round from ([begins[1]], [begins[2]]) to where they stand")
	// A big ship's swing takes seconds, and every picture is sent all its steps.
	F.turn_time = 40
	F.turn_start = world.time - 10
	F.swing = list(3, 1, -2, -78)
	F.swing_nodes = free_view_swing_nodes(40, 3)
	free_view_check(F.swing_nodes.len <= 26 && F.swing_nodes[1] == 0 && F.swing_nodes[F.swing_nodes.len] == 40, "a long swing is sent in about 20 steps ([F.swing_nodes.len - 1])")
	var/meets = 0
	var/ends = 0
	for (var/k = 1 to 3)
		var/list/part = turn_swing_piece(k, 3, 40)
		ends += part[1]
		for (var/at in F.swing_nodes)
			if (free_view_near(at, ends))
				meets++
				break
	free_view_check(meets == 3, "one of which ends with each part of the ship's own swing ([meets])")
	bends = F.leg_angles()
	var/each = F.leg_each(bends)
	free_view_check(free_view_near(free_view_step_at(each, bends.len - 1), 30), "what is made in the middle of it takes the rest of its time ([free_view_step_at(each, bends.len - 1)])")
	var/shared = 0
	for (var/k = 1 to bends.len - 1)
		for (var/at in F.swing_nodes)
			if (free_view_near(at, 10 + free_view_step_at(each, k)))
				shared++
				break
	free_view_check(shared == bends.len - 1, "in the same steps as what was made at its start ([shared] of [bends.len - 1])")
	F.swing = null
	LAZYINITLIST(vehicle_deck_leans)
	vehicle_deck_leans[walker] = 12
	free_view_check(!F.stood_person(walker), "someone on a deck that lies straight is left alone")
	F.lean = 12
	var/matrix/straight = matrix().Turn(12) * F.stood_person(walker)
	free_view_check(free_view_near(straight.a, 1) && free_view_near(straight.b, 0), "someone leaning with her deck stands straight on the screen")
	F.leaning = list()
	F.leaning[one] = TRUE
	one.transform = matrix().Turn(12)
	straight = F.stood(one)
	free_view_check(free_view_near(straight.a, 1) && free_view_near(straight.b, 0), "and so does what stands on it")
	one.transform = null
	vehicle_deck_leans = null
	qdel(F)
	free_view_check(free_view_following == 0, "and a view that is gone is not counted")
	free_view_ashore_checks(walker)

	// ---- The filming camera ----
	for (var/list/shot in list(list(90, 8, 1), list(-360, 14, 1), list(720, 30, 0), list(30, 1, 5)))
		var/turned = 0
		var/spent = 0
		for (var/list/part in film_turn_parts(shot[1], shot[2], shot[3]))
			turned += part[1]
			if (part[2])
				spent += abs(part[1]) / part[2] / 10
		free_view_check(abs(turned - shot[1]) < 0.05 && abs(spent - shot[2]) < 0.05, "a shot of [shot[1]] degrees in [shot[2]] seconds turns [turned] in [spent]")

	// ---- Keys at in-between angles ----
	free_view_check(free_view_world_dir(NORTH, 20) == NORTH && free_view_world_dir(NORTH, 30) == NORTHEAST && free_view_world_dir(NORTH, 70) == EAST && free_view_world_dir(NORTH, 350) == NORTH, "up the screen walks the nearest of eight ways")
	free_view_check(free_view_world_dir(NORTHEAST, 45) == EAST && free_view_world_dir(SOUTHWEST, 225) == EAST && free_view_world_dir(WEST, 90) == NORTH && !free_view_world_dir(0, 45), "two keys at once, and any way round")
	var/datum/free_view/civ13/W = new(null)
	W.walk_top = 45
	W.walk_keys = NORTH
	W.walk_set(walker)
	free_view_check(walker.movement_northsouth == NORTH && walker.movement_eastwest == EAST, "one key at 45 degrees walks a diagonal")
	walker.movement_northsouth = null
	W.walk_take(walker)
	free_view_check(W.walk_keys == NORTH && W.walk_way == EAST, "stopped one way by a tree, the diagonal slides on with the same key")
	walker.movement_northsouth = SOUTH
	walker.movement_eastwest = WEST
	W.walk_take(walker)
	free_view_check(W.walk_keys == SOUTH, "a walk begun before the view turned is taken up as the key it is")
	qdel(W)

	// ---- Held keys ----
	walker.movement_northsouth = NORTH
	walker.movement_eastwest = null
	camera_align_turn_keys(walker, NORTH, EAST)
	free_view_check(walker.movement_eastwest == EAST && !walker.movement_northsouth, "a key held up the screen walks east once east is at the top")
	free_view_check(sea_view_key_world_dir(NORTH, EAST) == walker.movement_eastwest, "and its release stops the same way")
	walker.movement_northsouth = NORTH
	walker.movement_eastwest = EAST
	camera_align_turn_keys(walker, EAST, SOUTH)
	free_view_check(walker.movement_northsouth == SOUTH && walker.movement_eastwest == EAST, "two held keys both turn")

/world/New()
	OpenPort("none")
	try
		config = new
		map = new /obj/map_metadata/free_view_probe
		free_view_checks()
	catch (var/exception/e)
		free_view_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = free_view_failures, "runtime_error" = free_view_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
