// Native probe for how people use furniture (code/game/objects/furniture_use.dm):
// which way they turn, which movement plays from which side, and where they sit,
// on the bare ground too (code/game/mob/living/carbon/human/limb_floor.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/furniture_use/probe.dm 300
// It has no client, so how a movement looks is not covered here.
#include "../probe_support/probe_guard.dm"
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
/obj/map_metadata/furniture_use_probe/New()
	map = src
/world/Error(exception/e)
	probe_guard_fail("runtime error [e] [e.file]:[e.line]")
	world.log << "runtime error [e] [e.file]:[e.line]"

/mob/living/human/furniture_use_probe
	var/shown = null
	var/shown_left = null
/mob/living/human/furniture_use_probe/body_motion_watched()
	return TRUE
/mob/living/human/furniture_use_probe/limb_act(act, left = hand, hold = 1)
	. = ..()
	if (.)
		shown = act
		shown_left = !!left

/// Stands the person at a tile, facing a way, with nothing going on.
/mob/living/human/furniture_use_probe/proc/at(turf/T, way = SOUTH)
	if (buckled)
		buckled.unbuckle_mob()
	loc = T
	set_dir(way)
	next_move = 0
	shown = null
	if (dance_rig)
		dance_rig.act_began = -100

/mob/living/human/furniture_use_probe/proc/click(atom/A)
	next_move = 0
	next_click = 0
	shown = null
	if (dance_rig)
		dance_rig.act_began = -100
	ClickOn(A, "")
	return shown

// Notes every failure and goes on, so one run shows them all.
/proc/furniture_use_probe_check(ok, label)
	probe_guard_checks++
	if (!ok)
		probe_guard_fail(label)
		world.log << "FAIL: [label]"

/proc/furniture_use_probe_names()
	var/tinker = json_encode(limb_work_motions("tinker", SOUTH))
	var/checked = 0
	for (var/T in typesof(/obj))
		var/obj/O = T
		for (var/act in list(initial(O.touch_act), initial(O.put_act)))
			if (act)
				checked++
				if (!length(limb_act_moves(act, SOUTH, FALSE)))
					furniture_use_probe_check(FALSE, "[T] asks for a movement that isn't there: [act]")
		var/kind = initial(O.work_act)
		if (kind && json_encode(limb_work_motions(kind, SOUTH)) == tinker)
			furniture_use_probe_check(FALSE, "[T] asks for a kind of work that isn't there: [kind]")
		if (!(initial(O.use_front) in list(FRONT_NONE, FRONT_DIR, FRONT_WALL, NORTH, SOUTH, EAST, WEST)))
			furniture_use_probe_check(FALSE, "[T] has a front that is no direction")
	furniture_use_probe_check(checked > 1000, "the furniture asks for movements")

/proc/furniture_use_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	ticker = new
	map = new /obj/map_metadata/furniture_use_probe
	map.ordinal_age = 6
	furniture_use_probe_names()

	var/turf/C = locate(6, 6, 1)
	var/mob/living/human/furniture_use_probe/H = new(locate(6, 5, 1))
	H.stat = CONSCIOUS
	H.a_intent = I_HELP
	H.regenerate_icons()
	furniture_use_probe_check(H.limbs_can(), "the person moves their limbs")

	// Which way the front faces.
	var/obj/structure/bookcase/shelves = new(C)
	furniture_use_probe_check(shelves.front_way() == SOUTH, "a bookcase faces the viewer")
	shelves.wall_mount_dir = WEST
	furniture_use_probe_check(shelves.front_way() == EAST, "fixed to the west wall it faces east")
	shelves.wall_mount_dir = 0
	var/obj/structure/noticeboard/board = new(C)
	board.pixel_x = 28
	board.pixel_y = 0
	furniture_use_probe_check(board.front_way() == WEST, "a board on the east wall faces west")
	board.pixel_x = 0
	board.pixel_y = 28
	furniture_use_probe_check(board.front_way() == SOUTH, "a board on the north wall faces south")
	H.at(C, SOUTH)
	furniture_use_probe_check(board.way_to_use(H) == NORTH, "from its own tile a board is faced")
	qdel(board)

	// Its own movement from the front, a plain reach from anywhere else.
	H.at(locate(6, 5, 1), SOUTH)
	furniture_use_probe_check(H.click(shelves) == "browse" && H.dir == NORTH, "a bookcase is browsed from the front: [H.shown] facing [H.dir]")
	H.at(locate(7, 5, 1), SOUTH)
	furniture_use_probe_check(H.click(shelves) == "browse" && H.dir == NORTH, "from the corner of the front people face it squarely: [H.shown] facing [H.dir]")
	H.at(locate(6, 7, 1), NORTH)
	furniture_use_probe_check(H.click(shelves) == "reach" && H.dir == SOUTH, "from behind they only reach: [H.shown] facing [H.dir]")
	H.at(locate(7, 6, 1), NORTH)
	furniture_use_probe_check(H.click(shelves) == "reach" && H.dir == WEST, "from the side they only reach: [H.shown] facing [H.dir]")
	qdel(shelves)

	// Turned furniture turns its user.
	var/obj/structure/computer/nopower/screen = new(C)
	screen.dir = EAST
	H.at(locate(7, 6, 1), SOUTH)
	H.turn_to_use(screen, get_dir(H, screen))
	furniture_use_probe_check(H.dir == WEST && H.limb_at(screen, "type") && H.shown == "type", "a computer turned east is typed at facing west: [H.shown] facing [H.dir]")
	H.at(locate(5, 6, 1), SOUTH)
	furniture_use_probe_check(!screen.way_to_use(H), "nobody types behind it")
	H.at(locate(7, 6, 1), WEST)
	H.l_move_time = -100
	sleep(20)
	furniture_use_probe_check(H.limb_window(screen), "a press in its window moves the hands")
	H.at(locate(5, 6, 1), EAST)
	furniture_use_probe_check(!H.limb_window(screen), "not from behind")
	H.at(locate(9, 6, 1), WEST)
	furniture_use_probe_check(!H.limb_window(screen), "not from afar")
	qdel(screen)

	// Things without a front are the same from every side.
	var/obj/structure/closet/crate/chest = new(C)
	for (var/way in cardinal)
		H.at(get_step(C, way), way)
		furniture_use_probe_check(H.click(chest) == "lift lid" && H.dir == turn(way, 180), "a crate opens from the [dir2text(way)]: [H.shown] facing [H.dir]")
	qdel(chest)

	// With something in the hand.
	var/obj/structure/table/wood/table = new(C)
	var/obj/item/weapon/material/kitchen/utensil/spoon/spoon = new(H)
	H.at(locate(6, 5, 1), SOUTH)
	H.put_in_active_hand(spoon)
	furniture_use_probe_check(H.click(table) == "put" && H.dir == NORTH && spoon.loc == C, "a spoon is put down on a table: [H.shown], [spoon.loc]")
	qdel(table)
	qdel(spoon)
	var/obj/structure/redmailbox/post = new(C)
	var/obj/item/weapon/paper/letter = new(H)
	H.put_in_active_hand(letter)
	sleep(20)
	furniture_use_probe_check(H.limb_put(post, letter) && H.shown == "post", "a letter goes through the slot: [H.shown]")
	H.a_intent = I_HARM
	furniture_use_probe_check(!H.limb_put(post, letter), "not when they mean to hit it")
	H.a_intent = I_HELP
	furniture_use_probe_check(!H.limb_put(post, letter, world.time - 5), "not when the thing took its time")
	qdel(letter)
	qdel(post)
	var/obj/structure/window/pane = new(C)
	furniture_use_probe_check(!H.limb_put(pane, null), "a window is not furniture")
	qdel(pane)

	// Timed work: its own from the front, plain handiwork from behind.
	var/obj/structure/loom/loom = new(C)
	H.at(locate(6, 5, 1), NORTH)
	furniture_use_probe_check(H.limb_work_kind(loom, null) == "weave", "a loom is woven at")
	H.at(locate(6, 7, 1), SOUTH)
	furniture_use_probe_check(H.limb_work_kind(loom, null) == "tinker", "not from behind")
	qdel(loom)

	// Whoever sits stays the way their seat faces.
	var/obj/structure/bed/chair/wood/chair = new(C)
	chair.set_dir(NORTH)
	H.at(C, SOUTH)
	furniture_use_probe_check(chair.buckle_mob(H) && H.dir == NORTH && H.limb_sits(), "somebody sits the way the chair faces")
	sleep(20)
	var/obj/structure/writing_desk/desk = new(locate(6, 7, 1))
	furniture_use_probe_check(H.click(desk) == "leaf through" && H.dir == NORTH, "at their desk they leaf through it: [H.shown] facing [H.dir]")
	sleep(20)
	var/obj/structure/closet/crate/beside = new(locate(7, 6, 1))
	furniture_use_probe_check(H.click(beside) == "reach aside" && !H.shown_left && H.dir == NORTH, "a crate on their right is reached for with the right hand: [H.shown] left [H.shown_left] facing [H.dir]")
	sleep(20)
	beside.loc = locate(5, 6, 1)
	furniture_use_probe_check(H.click(beside) == "reach aside" && H.shown_left && H.dir == NORTH, "and one on their left with the left: [H.shown] left [H.shown_left] facing [H.dir]")
	sleep(20)
	beside.loc = locate(6, 5, 1)
	furniture_use_probe_check(!H.click(beside) && H.dir == NORTH, "nobody reaches behind their back: [H.shown] facing [H.dir]")
	qdel(beside)
	qdel(desk)
	H.at(locate(5, 5, 1), SOUTH)
	qdel(chair)

	// Sofas with a pose, stools that can be sat on.
	var/obj/structure/bed/sofa/sofa = new(C)
	H.at(C, EAST)
	furniture_use_probe_check(sofa.buckle_mob(H) && H.dir == SOUTH && H.limb_control() == "sit", "an old sofa is sat on")
	H.at(locate(5, 5, 1), SOUTH)
	qdel(sofa)
	for (var/kind in list(/obj/item/weapon/stool/wood, /obj/item/weapon/barstool))
		var/obj/item/stool = new kind(C)
		H.at(C, WEST)
		H.r_hand = null
		H.l_hand = null
		stool.MouseDrop_T(H, H) // dragged onto it
		furniture_use_probe_check(H.buckled == stool && H.dir == WEST && H.limb_control() == "sit", "a [kind] is sat on, facing any way")
		furniture_use_probe_check(H.resting_seat() == stool, "a [kind] is a rest")
		furniture_use_probe_check(H.pixel_y == (istype(stool, /obj/item/weapon/barstool) ? 5 : 0), "a [kind] has its height")
		H.canmove = TRUE
		furniture_use_probe_check(H.facedir(NORTH) && H.dir == NORTH && H.buckled == stool, "whoever sits on a [kind] can turn")
		furniture_use_probe_check(!stool.Move(locate(7, 6, 1)) && stool.loc == C, "a [kind] is not dragged from under them")
		stool.attack_hand(H)
		furniture_use_probe_check(!H.buckled && stool.loc == C && !H.pixel_y, "a hand on the [kind] gets them up, it is not picked up")
		stool.attack_hand(H)
		furniture_use_probe_check(stool.loc == H, "then it is picked up")
		H.drop_from_inventory(stool)
		stool.loc = C
		// What a save made while somebody sat there can leave: the stool still names them, they don't name the stool.
		stool.set_lazy_field("buckled_mob", H)
		stool.attack_hand(H)
		furniture_use_probe_check(stool.loc == H && !stool.buckled_mob, "a [kind] whose sitter is gone can be picked up")
		H.drop_from_inventory(stool)
		stool.loc = C
		stool.buckle_mob(H)
		H.loc = locate(9, 9, 1) // sent away without getting up
		furniture_use_probe_check(stool.Move(locate(7, 6, 1)) && !H.buckled && !stool.buckled_mob, "a [kind] lets go of somebody sent elsewhere")
		H.loc = C
		qdel(stool)
	var/obj/item/weapon/beartrap/trap = new(C)
	furniture_use_probe_check(!is_stool(trap), "a bear trap is no stool")
	qdel(trap)

	// Toilets, urinals and basins.
	var/obj/structure/toilet/toilet = new(C)
	toilet.dir = EAST
	H.at(C, NORTH)
	sleep(5)
	furniture_use_probe_check(H.limb_at_fixture(toilet, TRUE) && H.dir == EAST && H.limb_stance == "sit on" && H.limb_stance_ok(), "somebody sits on a toilet the way it faces")
	H.l_move_time = world.time + 1
	furniture_use_probe_check(!H.limb_stance_ok(), "and gets up when they walk off")
	H.limb_release()
	qdel(toilet)
	var/obj/structure/sink/basin = new(C)
	basin.pixel_x = -12
	H.at(C, NORTH)
	sleep(20)
	furniture_use_probe_check(H.limb_at_fixture(basin) && H.dir == WEST && H.limb_stance == "stand at", "somebody stands facing the wall a basin hangs on")
	H.limb_release()
	H.at(locate(5, 5, 1), NORTH)
	furniture_use_probe_check(!H.limb_at_fixture(basin), "only on its tile")
	qdel(basin)

	// People who act without a click: the same turn and the same movement.
	var/obj/structure/closet/crate/hold = new(C)
	H.at(locate(6, 5, 1), SOUTH)
	sleep(10)
	H.use_by_hand(hold)
	furniture_use_probe_check(H.shown == "lift lid" && H.dir == NORTH && hold.opened, "an away worker opens a crate as a player does: [H.shown]")

	ground_rest_probe_run(H)
	held_work_probe_run(H)

/// Sits, lounges and lies about on bare ground.
/proc/ground_rest_probe_run(mob/living/human/furniture_use_probe/H)
	H.at(locate(8, 8, 1), SOUTH)
	sleep(20)
	for (var/act in ground_rest_emotes())
		furniture_use_probe_check(ground_rest_emotes()[act] in limb_floor_ways(), "*[act] is a way to rest on the ground")
	furniture_use_probe_check(ground_rest_emotes().len == limb_floor_ways().len, "every way to rest on the ground has an emote")
	furniture_use_probe_check(!H.rest_on_ground("no such way") && !H.ground_rest, "an unknown way does nothing")
	H.emote("sit")
	sleep(30)
	var/obj/effect/dance_rig/R = H.dance_rig
	furniture_use_probe_check(H.ground_rest == "cross-legged" && R && R.mode == LIMBS_SEAT && R.low == "cross-legged" && R.pose == R.seat_pose, "*sit sits down cross-legged")
	furniture_use_probe_check(!H.lying && !H.resting && H.density, "to the rules they still stand")
	H.set_dir(EAST)
	sleep(5)
	furniture_use_probe_check(R.facing == EAST && R.pose == limb_floor_pose("cross-legged", EAST, R.joints), "whoever turns sits the other way")
	var/legs = R.seat_pose["r_leg"]
	furniture_use_probe_check(H.limb_act("wave") && R.low, "the hands are free")
	sleep(3)
	furniture_use_probe_check(R.pose["r_leg"] == legs, "and the legs stay as they are")
	sleep(20)
	H.limb_work_as("eat")
	var/meal = H.limb_work_start(H, 50)
	sleep(5)
	furniture_use_probe_check(meal && H.ground_rest && R.mode == LIMBS_WORK && R.pose["r_leg"] == legs, "they eat where they sit")
	H.limb_work_stop(meal)
	sleep(5)
	furniture_use_probe_check(R.mode == LIMBS_SEAT && R.low, "and sit on after it")
	var/obj/item/shamisen/era/lute/lute = new(H)
	H.put_in_hands(lute)
	// Limbs made only now, as when a player comes near.
	qdel(H.dance_rig)
	var/fresh_meal = H.limb_work_start(H, 20)
	furniture_use_probe_check(fresh_meal && H.dance_rig != R && H.dance_rig.mode == LIMBS_WORK && H.dance_rig.on_ground, "fresh limbs start their work on the ground")
	H.limb_work_stop(fresh_meal)
	sleep(5)
	R = H.dance_rig
	furniture_use_probe_check(H.rest_on_ground("lounging"), "they shift to another way")
	sleep(20)
	H.limb_play_note(lute, 4)
	sleep(2)
	furniture_use_probe_check(H.limb_music && H.ground_rest == "cross-legged" && R.mode == LIMBS_MUSIC && R.on_ground, "whoever lies down sits up to play")
	H.limb_music_stop()
	qdel(lute)
	sleep(10)
	furniture_use_probe_check(H.dance_rig && H.dance_rig.mode == LIMBS_SEAT && H.dance_rig.low, "and sits on when the tune is over")
	H.limb_work_as("chop")
	var/felling = H.limb_work_start(H, 50)
	furniture_use_probe_check(felling && !H.ground_rest && !H.dance_rig.low, "heavy work brings them up")
	H.limb_work_stop(felling)
	sleep(10)
	H.rest_on_ground("on the back")
	sleep(30)
	H.limb_moved(0, 8, 2)
	furniture_use_probe_check(!H.ground_rest && H.dance_rig.mode == LIMBS_GAIT && !H.dance_rig.on_ground, "a step brings them up")
	sleep(20)
	H.rest_on_ground("legs out")
	sleep(15)
	H.apply_damage(5, BRUTE, "chest")
	furniture_use_probe_check(!H.ground_rest, "a wound brings them up")
	sleep(20)
	H.rest_on_ground("kneeling")
	sleep(15)
	var/obj/structure/bed/chair/chair = new(H.loc)
	chair.buckle_mob(H)
	sleep(5)
	furniture_use_probe_check(!H.ground_rest && H.dance_rig && !H.dance_rig.low && H.limb_sits(), "whoever takes a chair sits on that")
	furniture_use_probe_check(!H.rest_on_ground("kneeling"), "and not on the ground")
	var/bent = H.dance_rig.pose["r_leg"]
	lute = new(H)
	H.put_in_hands(lute)
	H.limb_play_note(lute, 4)
	sleep(6)
	furniture_use_probe_check(H.dance_rig.mode == LIMBS_MUSIC && H.dance_rig.pose["r_leg"] == bent, "somebody on a chair plays with bent legs")
	H.limb_music_stop()
	qdel(lute)
	sleep(10)
	furniture_use_probe_check(H.dance_rig && H.dance_rig.mode == LIMBS_SEAT, "and sits on")
	chair.unbuckle_mob()
	qdel(chair)
	sleep(10)
	H.rest_on_ground("knees up")
	sleep(15)
	H.emote("getup")
	sleep(2)
	furniture_use_probe_check(!H.ground_rest, "*getup gets up")
	sleep(30)
	furniture_use_probe_check(!H.dance_rig || !H.dance_rig.on_ground, "and they stand")

/world/New()
	OpenPort("none")
	sleep(1)
	var/caught = null
	try
		furniture_use_probe_run()
		probe_guard_finish()
	catch (var/exception/e)
		caught = "[e.name] ([e.file]:[e.line])"
	var/why = probe_guard_verdict(caught)
	world.log << "[probe_guard_checks] checks"
	text2file(why ? "FAIL [why]" : "PASS", "result.txt")
	del(world)

/// Returns TRUE when the pose of these limbs is a stroke of this work, mirrored or not.
/proc/held_work_probe_stroke(obj/effect/dance_rig/R, kind, mirrored)
	for (var/list/stroke in limb_work_strokes(kind, R.facing))
		var/list/P = mirrored ? limb_pose_mirrored(stroke[3]) : stroke[3]
		var/same = TRUE
		for (var/k in list("r_arm", "l_arm", "r_leg", "l_leg", "lean", "hip"))
			if (R.pose[k] != P[k])
				same = FALSE
		if (same)
			return TRUE
	return FALSE

/// Swings an axe facing every way: seen from behind it is whole and behind the body, and a left-hander is the mirror of a right-hander.
/proc/held_work_probe_run(mob/living/human/furniture_use_probe/H)
	H.rise_from_ground(TRUE)
	H.at(locate(4, 9, 1), NORTH)
	var/obj/item/weapon/material/hatchet/battleaxe/axe = new(H)
	for (var/hand in list("r", "l"))
		if (hand == "r")
			H.put_in_r_hand(axe)
		else
			H.drop_from_inventory(axe)
			H.put_in_l_hand(axe)
		H.hand = hand == "l" // the hand in use
		H.regenerate_icons()
		for (var/way in list(NORTH, SOUTH, EAST, WEST))
			H.set_dir(way)
			qdel(H.dance_rig)
			sleep(1)
			H.limb_work_as("chop")
			var/felling = H.limb_work_start(get_step(H, way), 50)
			var/obj/effect/dance_rig/R = H.dance_rig
			var/obj/effect/limb_piece/held = R?.pieces["[hand]_held"]
			if (!felling || !held || !length(held.overlays))
				furniture_use_probe_check(FALSE, "somebody facing [way] swings the axe in their [hand] hand")
				continue
			var/far = way == NORTH || way == (hand == "r" ? WEST : EAST)
			var/image/drawn = held.overlays[1]
			furniture_use_probe_check(held.dir == (far ? turn(way, 180) : way), "facing [way], the axe in the [hand] hand shows its picture from [held.dir]")
			furniture_use_probe_check((drawn.layer == FLOAT_LAYER) == far, "facing [way], the axe in the [hand] hand is [far ? "behind" : "before"] the body: layer [drawn.layer]")
			if (way == NORTH || way == SOUTH)
				furniture_use_probe_check(held_work_probe_stroke(R, "chop", hand == "l"), "facing [way], the [hand] hand leads the swing")
			H.limb_work_stop(felling)
			sleep(6)
			if (!R || QDELETED(R) || !length(held.overlays))
				continue
			drawn = held.overlays[1]
			furniture_use_probe_check(held.dir == way && drawn.layer != FLOAT_LAYER, "facing [way], the axe in the [hand] hand hangs as it did once the work is over")
	H.hand = 0
	qdel(axe)
	furniture_use_probe_check(!("scratch" in limb_idle_moves("on the back")) && ("scratch" in limb_idle_moves()), "whoever lies down only breathes and looks round")
