// Marking walls out without a sheet (code/game/objects/wall_marks.dm), in the real game:
//     python3 tests/ecology_spawning/run_linux.py . tests/house_plans/wall_marks_probe.dm 100
#include "../faction_away_building/common.dm"

/// Clicks A as H would, past the click clock.
/proc/wall_p_click(mob/living/human/H, atom/A, params = "left=1")
	H.next_click = 0
	usr = H
	A.Click(isturf(A) ? A : A.loc, "mapwindow.map", params)

/proc/wall_p_drag(mob/living/human/H, atom/A, atom/B)
	usr = H
	A.MouseDrop(B)

/proc/wall_p_marks(mob/living/human/H)
	return build_markers_of(wall_marks_set(build_marker_key(H)))

/proc/wall_p_want(mob/living/human/H, x, y)
	var/obj/effect/build_marker/M = build_marker_at(locate(x, y, 1), wall_marks_set(build_marker_key(H)))
	return M?.wants

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	build_p_teach(W)
	sleep(1) // a click before the clock starts is refused
	// Somebody playing from Discord: a character with an account and no client.
	var/mob/living/human/H = build_p_member("Cass Pike", "d:4242", 8, 8)
	H.stat = CONSCIOUS
	build_p_check(build_marker_key(H) == "d4242" && build_marker_set_owner("marks-[build_marker_key(H)]-1-2") == "d4242", "a player with no client owns their pegs by account: [build_marker_key(H)]")

	// A room from two clicks.
	wall_marking_start(H, "T")
	wall_p_click(H, locate(4, 4, 1))
	build_p_check(length(wall_p_marks(H)) == 1 && !locate(/obj/covers) in locate(4, 4, 1), "the first click marks its own tile and builds nothing")
	wall_p_click(H, locate(9, 7, 1))
	build_p_check(length(wall_p_marks(H)) == 16 && wall_p_want(H, 9, 5) == "wall=timber wall" && !wall_p_want(H, 6, 6), "two corners mark the outline of a 6 by 4 room: [length(wall_p_marks(H))]")
	// A door in it, and a wall drawn past the door.
	wall_marking_start(H, "D")
	wall_p_click(H, locate(6, 4, 1))
	build_p_check(wall_p_want(H, 6, 4) == "door=door" && length(wall_p_marks(H)) == 16, "a door takes the place of the wall marked there")
	wall_marking_start(H, "S")
	wall_p_drag(H, locate(4, 4, 1), locate(9, 4, 1))
	build_p_check(wall_p_want(H, 6, 4) == "door=door" && wall_p_want(H, 5, 4) == "wall=stone wall" && length(wall_p_marks(H)) == 16, "a wall dragged past a door keeps the door")
	// A second click on the same tile marks just that tile.
	wall_p_click(H, locate(12, 12, 1))
	wall_p_click(H, locate(12, 12, 1))
	build_p_check(length(wall_p_marks(H)) == 17, "the same tile twice is one wall")
	// Too long, and standing walls.
	wall_p_drag(H, locate(1, 25, 1), locate(24, 25, 1))
	build_p_check(length(wall_p_marks(H)) == 17, "a wall longer than the limit is refused")
	new /obj/covers/stone_wall(locate(15, 15, 1))
	new /obj/structure/simple_door/key_door/anyone/wood(locate(16, 15, 1))
	wall_p_drag(H, locate(14, 15, 1), locate(17, 15, 1))
	build_p_check(length(wall_p_marks(H)) == 19 && !wall_p_want(H, 15, 15) && !wall_p_want(H, 16, 15), "standing walls and doors are left out")

	// What a click must still do.
	var/mob/living/human/other = build_p_member("Del Marsh", "delmarsh", 10, 10)
	build_p_check(!wall_marking_click(H, other), "a click on somebody is not a mark")
	var/obj/item/stack/material/wood/held = new(H)
	build_p_check(!wall_marking_click(H, held), "a click on a carried thing is not a mark")
	build_p_check(!wall_marking_click(other, locate(11, 11, 1)), "somebody who is not marking clicks as usual")
	wall_p_click(H, locate(20, 20, 1), "left=1;shift=1")
	build_p_check(length(wall_p_marks(H)) == 19, "a shift click still examines")

	// Rubbing out, and a corner left alone.
	wall_marking_start(H, "rub")
	wall_p_click(H, locate(12, 12, 1))
	wall_p_drag(H, locate(13, 14, 1), locate(18, 16, 1))
	build_p_check(length(wall_p_marks(H)) == 16, "marks are rubbed out by click and by drag")
	wall_marking_start(H, "T")
	wall_p_click(H, locate(20, 20, 1))
	build_p_check(length(wall_p_marks(H)) == 17, "a corner waits for its other end")
	wall_p_click(H, H)
	build_p_check(length(wall_p_marks(H)) == 16 && !wall_marking_of(H), "clicking yourself stops, and the lone corner comes up")

	// Pictures, for the wall, door and windows.
	var/turf/T = locate(9, 5, 1)
	var/obj/effect/build_marker/M = build_marker_at(T, wall_marks_set("d4242"))
	build_p_check(M && length(M.tag_image.underlays) == 1 && M.tag_image.icon_state == "wall", "the wall's faint picture lies under its tag")
	for (var/key in wall_mark_pieces())
		var/list/look = build_marker_picture(house_plan_pieces()[key])
		build_p_check(look && (look[2] in icon_states(look[1])), "the [house_plan_pieces()[key]["name"]] has a picture: [json_encode(list("[look[1]]", look[2]))]")
	for (var/key in wall_mark_pieces(1))
		var/list/P = house_plan_pieces()[key]
		var/list/look = build_marker_picture(away_build_row("[P["kind"]]=[P["name"]]", 1))
		build_p_check(look && (look[2] in icon_states(look[1])), "the [P["name"]] has a picture up on a loft: [json_encode(list("[look[1]]", look[2]))]")
		build_p_check(length(build_marker_next_step(H, "[P["kind"]]=[P["name"]]", null, 1)), "and a step: [build_marker_next_step(H, "[P["kind"]]=[P["name"]]", null, 1)]")
	for (var/key in wall_mark_pieces())
		var/list/P = house_plan_pieces()[key]
		var/step = build_marker_next_step(H, "[P["kind"]]=[P["name"]]", null)
		build_p_check(length(step), "the [P["name"]] has a first step: [step]")

	// The next step follows the work, and the mark goes with the finished wall.
	var/list/steps = list()
	for (var/key in wall_mark_pieces(0))
		var/list/row = house_plan_pieces()[key]
		if (row)
			steps[row["name"]] = build_marker_next_step(H, "[row["kind"]]=[row["name"]]")
	build_p_check(steps["door"] == "craft a door (5 planks)" && steps["stone wall"] == "craft a stone wall (8 stone blocks)" && steps["concrete wall"] == "use cement bricks in your hand", "each piece names its own material: [json_encode(steps)]")
	build_p_check(build_marker_label(H, T) == "timber wall: craft a log wall (1 log)", "the first step is named: [build_marker_label(H, T)]")
	build_p_check(!build_marker_label(other, T), "nobody else is told of the mark")
	var/obj/covers/wood_wall/log_build/L = new(T)
	M.look()
	build_p_check(!QDELETED(M) && findtext(build_marker_label(H, T), "add a log to the log wall sill (1 laid so far)"), "a laid sill asks for a log: [build_marker_label(H, T)]")
	L.stage = 3
	L.update_stage()
	M.look()
	build_p_check(!QDELETED(M) && findtext(build_marker_label(H, T), "3 laid"), "and counts the logs: [build_marker_label(H, T)]")
	H.examinate(T)
	qdel(L)
	new /obj/covers/wood_wall/log(T)
	M.look()
	build_p_check(QDELETED(M), "the mark goes when the wall stands")

	// The page inside Discord: the peg is in the owner's frame and not in another's.
	var/datum/discord_watch/civ13/page = discord_activity().new_watch()
	page.set_target(H)
	page.start_over()
	page.rows = 7
	page.sight = 7
	var/list/seen = page.look(H)
	var/turf/marked = locate(5, 7, 1)
	var/obj/effect/build_marker/shown = build_marker_at(marked, wall_marks_set("d4242"))
	build_p_check(shown && page.near[shown] && findtext(page.turf_names_told["5,7"], "timber wall: craft"), "the owner's page shows the mark and names its step: [page.turf_names_told["5,7"]]")
	var/list/cell = seen[marked]
	var/list/rows = page.dump.unsent_appearances()
	var/list/look = rows[cell[5]]
	build_p_check(look["icon_state"] == "wall" && length(look["underlays"]) == 1, "with its picture: [json_encode(look)]")
	page.set_target(other)
	page.start_over()
	page.look(other)
	build_p_check(!page.near[shown] && page.turf_names_told["5,7"] == marked.name, "another player's page does not")
	build_markers_share(wall_marks_set("d4242"), "Eagles")
	page.start_over()
	page.look(other)
	build_p_check(page.near[shown], "until it is shown to their faction")

	// Members who work while away build to shared marks, door and all.
	build_markers_pull(wall_marks_set("d4242"))
	wall_marking_start(H, "S")
	wall_p_drag(H, locate(8, 14, 1), locate(10, 14, 1))
	wall_marking_start(H, "D")
	wall_p_click(H, locate(9, 14, 1))
	var/set_id = wall_marks_set("d4242")
	build_markers_share(set_id, "Eagles")
	build_p_stock(/obj/item/stack/material/stone, 50, 13, 20)
	build_p_stock(/obj/item/stack/material/wood, 50, 13, 21)
	build_p_stock(/obj/item/stack/material/woodplank, 40, 14, 20)
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(!!worker, "there is work for somebody away")
	W.stat = CONSCIOUS
	build_p_until_built(W, set_id, 60 SECONDS)
	build_p_check(!length(build_markers_of(set_id)) && storey_locate_at(/obj/structure/simple_door, locate(9, 14, 1), 0) && locate(/obj/covers/stone_wall) in locate(8, 14, 1), "the wall and its door go up: [json_encode(build_markers_left(set_id))] left")
