// Full-source probe: reach and sight across storeys (loft_storeys.dm).
// in_range() and Adjacent() keep to one storey (stairs reach both, turfs are
// every storey's ground), nothing changes in a world with no lofts, the loft
// piece and wall lists the checks run on, and wall sight from the wall list.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_reach_probe/New()
	map = src

/mob/living/human/storey_reach_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_reach_probe_log = list()

/proc/storey_reach_probe_check(ok, label)
	storey_reach_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_reach_probe_human(x, y)
	var/mob/living/human/storey_reach_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_reach_probe_run()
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
	map = new /obj/map_metadata/storey_reach_probe

	// No lofts anywhere: the storey check is skipped outright.
	var/mob/living/human/storey_reach_probe/A = storey_reach_probe_human(3, 3)
	var/mob/living/human/storey_reach_probe/B = storey_reach_probe_human(4, 3)
	storey_reach_probe_check(!length(loft_pieces) && !storey_out_of_reach(A, B) && in_range(A, B) && A.Adjacent(B), "no_lofts_no_change")

	// A loft over (5,5)-(6,5), stairs at (5,4) up to it.
	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	var/obj/structure/loft/L2 = new(locate(6, 5, 1))
	var/obj/structure/loft_stairs/S = new(locate(5, 4, 1))
	S.dir = NORTH
	storey_reach_probe_check(length(loft_pieces) == 2 && (L1 in loft_pieces) && (L2 in loft_pieces), "pieces_listed")
	var/mob/living/human/storey_reach_probe/up = storey_reach_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/storey_reach_probe/up2 = storey_reach_probe_human(6, 5)
	up2.loft_floor = L2
	var/mob/living/human/storey_reach_probe/below = storey_reach_probe_human(5, 6)
	var/mob/living/human/storey_reach_probe/under = storey_reach_probe_human(6, 5)
	storey_reach_probe_check(!in_range(up, below) && !in_range(below, up), "in_range_keeps_to_storey")
	storey_reach_probe_check(!up.Adjacent(below) && !below.Adjacent(up), "adjacent_keeps_to_storey")
	storey_reach_probe_check(!up.Adjacent(under) && !under.Adjacent(up), "right_under_is_out_of_reach")
	storey_reach_probe_check(in_range(up, up2) && up.Adjacent(up2), "same_storey_in_reach")
	storey_reach_probe_check(in_range(below, under) && below.Adjacent(under), "room_still_in_reach")
	// Stairs belong to both ends; a turf is every storey's ground.
	var/mob/living/human/storey_reach_probe/foot = storey_reach_probe_human(5, 3)
	storey_reach_probe_check(S.Adjacent(up) && S.Adjacent(foot) && in_range(S, up) && in_range(S, foot), "stairs_reach_both")
	storey_reach_probe_check(in_range(locate(5, 6, 1), up), "turf_is_every_storeys_ground")
	// Things lying up there are reached from up there only, and held things go with their holder.
	var/obj/item/stack/rods/up_rods = new(locate(5, 5, 1))
	up_rods.loft_item_settle(up)
	storey_reach_probe_check(up_rods.loft_item && up_rods.Adjacent(up) && !up_rods.Adjacent(below), "loft_item_reached_from_loft_only")
	var/obj/item/stack/rods/held = new(up)
	up.r_hand = held
	storey_reach_probe_check(held.Adjacent(up) && !held.Adjacent(below), "held_item_goes_with_holder")
	var/obj/item/stack/rods/floor_rods = new(locate(5, 6, 1))
	storey_reach_probe_check(floor_rods.Adjacent(below) && !floor_rods.Adjacent(up), "room_item_reached_from_room_only")
	// A fitting built on the loft is on its storey.
	var/obj/structure/table/T = new(locate(6, 5, 1))
	T.storey_fitting = 1
	storey_reach_probe_check(T.Adjacent(up) && !T.Adjacent(below), "fitting_on_its_storey")
	// NPC routes keep to the ground: a dense fitting up on the loft blocks nobody down here.
	T.density = TRUE
	storey_reach_probe_check(checkTurfPassable(locate(6, 5, 1)), "router_skips_loft_fitting")
	T.storey_fitting = 0
	storey_reach_probe_check(!checkTurfPassable(locate(6, 5, 1)), "router_still_blocked_by_ground_table")
	T.storey_fitting = 1
	// Over a corner: solid things on another storey of the tiles between bar no reach, those on one's own do.
	var/mob/living/human/storey_reach_probe/hand = storey_reach_probe_human(9, 5)
	var/obj/item/stack/rods/corner_rods = new(locate(10, 6, 1))
	var/obj/structure/table/bar1 = new(locate(9, 6, 1))
	var/obj/structure/table/bar2 = new(locate(10, 5, 1))
	bar1.throwpass = bar2.throwpass = FALSE
	bar1.density = bar2.density = TRUE
	storey_reach_probe_check(!corner_rods.Adjacent(hand), "corner_barred_on_one_storey")
	bar1.storey_fitting = 1
	storey_reach_probe_check(corner_rods.Adjacent(hand), "corner_open_under_a_loft")
	bar1.storey_fitting = 0
	bar2.storey_fitting = -3
	storey_reach_probe_check(corner_rods.Adjacent(hand) && locate(10, 6, 1).Adjacent(hand), "corner_open_over_a_mine")
	qdel(bar1)
	qdel(bar2)
	// Without a player or an agent steering, walking onto stairs climbs nothing.
	storey_reach_probe_check(!loft_walker_driven(below), "unsteered_human_not_driven")

	// within_reach(): the storey-aware get_dist() the range sweep uses.
	storey_reach_probe_check(within_reach(up, up2) && within_reach(below, under) && within_reach(S, up) && within_reach(S, foot), "within_reach_same_storey")
	storey_reach_probe_check(!within_reach(up, below) && !within_reach(below, up) && !within_reach(up, under) && !within_reach(up, below, 2), "within_reach_keeps_to_storey")
	storey_reach_probe_check(within_reach(locate(5, 6, 1), up) && !within_reach(A, up, 2) && within_reach(below, foot, 3) && !within_reach(below, foot, 2), "within_reach_distance")
	// Panels: an object on another storey is seen but not worked.
	storey_reach_probe_check(below.shared_living_nano_distance(floor_rods) == STATUS_INTERACTIVE && up.shared_living_nano_distance(floor_rods) == STATUS_DISABLED, "panel_disabled_across_storeys")
	// A converted range(1) loop: the armourer fits only people on its own storey.
	var/obj/structure/component_workbench/armourer/bench = new(locate(5, 7, 1))
	var/list/fit = bench.fit_candidates()
	storey_reach_probe_check((below in fit) && !(up in fit), "armourer_fits_own_storey")
	qdel(bench)

	// Walls: listed apart, and every wall coming or going redoes cached sight.
	var/epoch = loft_wall_epoch
	var/obj/structure/loft/wall/W = new(locate(12, 10, 1))
	storey_reach_probe_check((W in loft_wall_pieces) && loft_wall_epoch == epoch + 1, "wall_listed")
	for (var/x = 10 to 16)
		if (x != 12)
			new /obj/structure/loft(locate(x, 10, 1))
	var/mob/living/human/storey_reach_probe/V = storey_reach_probe_human(10, 10)
	V.loft_floor = loft_at(locate(10, 10, 1), 1)
	var/list/hidden = V.loft_walls_hidden_turfs(8, 5)
	storey_reach_probe_check(((locate(14, 10, 1)) in hidden) && ((locate(16, 10, 1)) in hidden), "behind_wall_hidden")
	storey_reach_probe_check(!((locate(11, 10, 1)) in hidden) && !((locate(12, 10, 1)) in hidden) && !((locate(10, 12, 1)) in hidden), "near_side_in_sight")
	// A wall on another storey hides nothing from this one.
	W.storey = 2
	storey_reach_probe_check(!length(V.loft_walls_hidden_turfs(8, 5)), "other_storey_wall_hides_nothing")
	W.storey = 1
	qdel(W)
	storey_reach_probe_check(!(W in loft_wall_pieces) && !(W in loft_pieces) && loft_wall_epoch == epoch + 2, "wall_unlisted")
	storey_reach_probe_check(!length(V.loft_walls_hidden_turfs(8, 5)), "no_wall_hides_nothing")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_reach_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_reach_probe_log.len, "log" = storey_reach_probe_log, "error" = error)), "receipt.json")
	del(world)
