// Native probe for chimneys carrying heat upstairs
// (code/game/objects/storey_chimney.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_chimney/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 3
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ch_probe/New()
	return
/mob/living/human/ch_fixture
	m_intent = "stealth"
	var/mood_gain = 0
/mob/living/human/ch_fixture/New()
	return
/mob/living/human/ch_fixture/adaptStat(stat, amount)
	return
/mob/living/human/ch_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/ch_fixture/update_icons()
	return
/mob/living/human/ch_fixture/regenerate_icons()
	return
/mob/living/human/ch_fixture/adjust_mood(amount, reason)
	mood_gain += amount
var/ch_failures = 0
var/ch_runtime_error = FALSE
/proc/ch_check(condition, label)
	if (!condition)
		ch_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ch_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/ch_probe
		ch_checks()
		ch_shared_grid_checks()
		ch_mixed_levels_checks()
		ch_carrier_checks()
		ch_breast_checks()
	catch(var/exception/e)
		ch_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ch_failures, "runtime_error" = ch_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/ch_checks()
	var/obj/structure/oven/fireplace/FP = new(locate(5, 4, 1))
	FP.on = FALSE
	var/obj/structure/chimney/C1 = new(locate(5, 4, 2))
	ch_check(C1.chimney_heat() == 0, "a chimney over a cold hearth gives no heat")
	ch_check(C1.icon_state == "chimney_top" && !C1.smoking, "a lone chimney is a capped top, not smoking")
	FP.on = TRUE
	ch_check(C1.chimney_heat() == 1, "over a lit fireplace (2) it carries half the heat ([C1.chimney_heat()])")
	ch_check(building_heat_power(C1) == 1, "the room's heat counts the chimney")
	var/obj/structure/chimney/C2 = new(locate(5, 4, 3))
	ch_check(C1.icon_state == "chimney" && C2.icon_state == "chimney_top", "a stack shows the column below and the cap on top")
	ch_check(C2.chimney_heat() == 0.5, "the next storey up gets half again ([C2.chimney_heat()])")
	ch_check(C2.smoking && !C1.smoking, "only the top of the stack smokes")
	qdel(C2)
	ch_check(C1.icon_state == "chimney_top", "taking the top away caps the one below")
	var/obj/structure/chimney/cold = new(locate(8, 4, 2))
	ch_check(cold.chimney_heat() == 0, "a chimney over nothing gives no heat")
	var/obj/structure/chimney/ground = new(locate(8, 4, 1))
	ch_check(ground.chimney_heat() == 0, "a chimney on the ground has nothing below it")


/proc/ch_shared_grid_checks()
	var/turf/T = locate(3, 2, 1)
	var/mob/living/human/ch_fixture/H = new(T)
	var/obj/structure/oven/fireplace/fire = new(T)
	fire.on = TRUE
	ch_check(!storey_of(H) && nearby_heat_source(H) && near_drying_fire(H), "no constructed floors: bare ground gets existing direct fire warmth and drying")
	var/obj/structure/loft/lower_boards = new(T)
	var/obj/structure/loft/upper_boards = new(T)
	upper_boards.storey = 2
	ch_check(H.life_nearby_heat() && H.life_near_drying_fire(), "ground actor caches direct fire warmth")
	H.loft_floor = lower_boards
	ch_check(!storey_heat_reaches(locate(5, 4, 1), H, 2), "an offset open column does not bypass a sealed floor")
	ch_check(!H.life_nearby_heat() && !H.life_near_drying_fire(), "same XY up: sealed boards clear both warm cache values")
	time_of_day = "Night"
	ch_check(!H.mood_shelter_name(), "the actor does not get credit for sitting by a fire through floorboards")
	var/ordinary_drying = H.drying_rate(5)
	H.loft_floor = null
	ch_check(H.life_nearby_heat() && H.life_near_drying_fire(), "same XY down: rejects stale cold cache")
	ch_check(H.mood_shelter_name() == "a fire to sit by at night", "same-floor fire still grants the nighttime mood benefit")
	H.loft_floor = lower_boards
	var/datum/building_room/R = new
	R.turfs += T
	R.insulation = 1
	R.heat = building_room_heat(R)
	ch_check(R.heat == 1 && !R.heat_on_storey(1), "room survey keeps direct hearth power off the closed loft")
	var/obj/structure/chimney/loft_flue = new(T)
	loft_flue.storey_fitting_put(1)
	var/obj/structure/chimney/upper_flue = new(T)
	upper_flue.storey_fitting_put(2)
	ch_check(loft_flue.chimney_heat() == 1 && upper_flue.chimney_heat() == 0.5 && !loft_flue.is_top(), "shared-grid flue stack carries half heat per floor")
	R.heat = building_room_heat(R)
	ch_check(R.heat_on_storey(1) && R.heat_on_storey(2), "actual flues provide surveyed warmth on each floor")
	H.life_heat_scan_until = 0
	ch_check(!H.life_near_drying_fire() && H.drying_rate(5) > ordinary_drying && H.life_flue_heat() == 1, "flue helps damp clothes dry without qualifying as a fire to sit beside")
	qdel(upper_flue)
	ch_check(loft_flue.is_top(), "taking top off a shared-grid flue caps the lower chimney")
	var/obj/structure/loft_stairs/stair = new(locate(3, 1, 1))
	stair.dir = NORTH
	ch_check(storey_heat_reaches(fire, H, 1) && near_drying_fire(H), "open stairs nearby allow the direct heat and drying path")
	var/obj/structure/simple_door/key_door/anyone/trapdoor/lid = new(get_turf(stair))
	lid.storey_fitting_put(1)
	lid.state = FALSE
	ch_check(!storey_heat_reaches(fire, H, 1), "shut trapdoor closes the stair heat path")
	lid.state = TRUE
	ch_check(storey_heat_reaches(fire, H, 1), "opening the trapdoor restores the stair heat path")
	ch_check(!storey_heat_reaches(fire, locate(T.x, T.y, 3), 2), "unconnected physical z-level gets no direct local heat")

/proc/ch_mixed_levels_checks()
	var/turf/L = locate(9, 7, 2)
	var/turf/U = locate(9, 7, 3)
	var/obj/structure/chimney/below = new(L)
	var/obj/structure/chimney/center = new(U)
	var/obj/structure/chimney/cellar = new(U)
	cellar.storey_fitting_put(-1)
	ch_check(below.icon_state == "chimney" && !(below in processing_objects), "a physical column is capped even with a cellar chimney on the upper tile")
	center.storey_fitting_put(1)
	ch_check(below.icon_state == "chimney_top" && (below in processing_objects), "fitting the upper chimney to a virtual loft recaps its former physical neighbor")
	center.storey_fitting_put(0)
	ch_check(below.icon_state == "chimney" && !(below in processing_objects), "restoring a ground fitting uncaps the physical neighbor even with a cellar chimney")
	qdel(center)
	ch_check(below.icon_state == "chimney_top" && (below in processing_objects) && cellar.icon_state == "chimney_top", "removing the center recaps both lower neighbors and registers the physical one")

/proc/ch_carrier_checks()
	var/turf/T = locate(8, 2, 1)
	var/datum/craft_body/built/air/B = new
	B.z = T.z
	B.px = T.x
	B.py = T.y
	B.set_offsets(list(list(0, 0), list(0, -1)))
	B.sky = TRUE
	var/datum/craft/air/airship = new(B)
	var/obj/structure/loft/deck = new(T)
	var/mob/living/human/ch_fixture/H = new(T)
	var/obj/structure/oven/fireplace/hearth = new(T)
	hearth.on = TRUE
	var/obj/structure/chimney/flue = new(T)
	flue.storey_fitting_put(1)
	aloft_mark(deck, airship)
	aloft_mark(H, airship)
	aloft_mark(hearth, airship)
	aloft_mark(flue, airship)
	ch_check(storey_of(H) == AIRCRAFT_SKY_STOREY && H.life_near_drying_fire(), "aboard a flying ship the same-deck hearth supplies direct heat")
	H.loft_floor = deck
	ch_check(!H.life_nearby_heat() && !H.life_near_drying_fire() && H.life_flue_heat() == 1, "same-XY deck move in the sky keeps attenuated flue heat but not stale direct heat")
	var/mob/living/human/ch_fixture/ground = new(T)
	ch_check(!ground.life_nearby_heat() && !ground.life_near_drying_fire() && !ground.life_flue_heat(), "people below the craft cannot use a fire or flue aboard it")
	var/obj/structure/loft_stairs/deck_ladder/watertight/scuttle = new(get_step(T, SOUTH))
	scuttle.dir = NORTH
	aloft_mark(scuttle, airship)
	ch_check(near_drying_fire(H), "an open scuttle conducts air from the flight cabin")
	scuttle.sub_storey_set_lid(TRUE)
	ch_check(!near_drying_fire(H) && flue.chimney_heat() == 1, "dogging a scuttle blocks direct heat but not a built flue")
	scuttle.sub_storey_set_lid(FALSE)
	ch_check(near_drying_fire(H), "opening the scuttle again restores direct heat")

/turf/ch_probe_wall
	icon = 'icons/turf/walls.dmi'
	icon_state = "b_brick_stone_wall"
	density = TRUE
	opacity = TRUE

// Beside a wall a chimney is a breast built into it, drawn with that wall's picture.
/proc/ch_breast_checks()
	var/turf/wall = new /turf/ch_probe_wall(locate(2, 8, 2))
	var/turf/spot = locate(2, 7, 2)
	var/obj/structure/chimney/C = new(spot)
	var/mob/living/human/ch_fixture/H = new(locate(2, 6, 2))
	H.dir = NORTH
	ch_check(wall_fixture_after_build(C, H), "a chimney built beside a wall goes on it")
	ch_check(C.wall_mount_dir == NORTH && C.dir == SOUTH && !C.pixel_x && !C.pixel_y && !C.density, "it backs onto the north wall flush and leaves the floor free")
	ch_check(C.icon_state == "chimney_breast_top" && C.underlays.len == 1, "a lone breast is capped and borrows the wall's picture")
	var/image/face = C.underlays[1]
	ch_check(face.icon == wall.icon && face.icon_state == "b_brick_stone_wall", "the borrowed picture is the brick wall's")
	var/obj/structure/chimney/up = new(locate(2, 7, 3))
	ch_check(up.wall_mount_dir == NORTH && up.dir == SOUTH, "the chimney stacked over it takes the same wall side")
	ch_check(C.icon_state == "chimney_breast_shade" && up.icon_state == "chimney_breast_capped", "the lower breast is uncapped; the upper one, with no wall picture beside it, is fieldstone")
	up.smoking = TRUE
	up.update_icon()
	ch_check(up.overlays.len == 1, "the top breast smokes")
	C.wall_mount_release()
	ch_check(!C.wall_mount_dir && C.icon_state == "chimney" && !C.underlays.len && C.density, "taken down it is a free column again")
	var/obj/structure/chimney/free = new(locate(7, 2, 2))
	ch_check(!wall_fixture_after_build(free, H) && free.icon_state == "chimney_top", "with no wall beside it a chimney stands free")
