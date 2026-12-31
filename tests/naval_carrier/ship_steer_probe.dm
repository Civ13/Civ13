// A frame ship steering freely (code/modules/naval/ship_free_steer.dm): the
// rudder at her wheel swings her heading only while she sails, at a ship's
// rate, she is drawn turned by a third of the rest, past 45 degrees her body
// makes its quarter turn at once (not held for the next square), amidships she
// holds her heading, her sails take the wind on it, and an agent at the keys
// keeps quarter turns.
/world
	hub = ""
	hub_password = ""
	maxx = 90
	maxy = 180
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
// Nobody has a client here: the probe's sailor walks as their own player.
/mob/living/human/naval_probe/human_subtile_authority(client/owner)
	return TRUE
var/naval_sailing = FALSE
// Nobody has a client here: a player is always near.
var/naval_unwatched = FALSE
/datum/vehicle_offset/axis/watched()
	return !naval_unwatched
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/obj/structure/vehicleparts/axis/ship/probe
/datum/transfer_bridge/probe/New()
	return
/datum/transfer_bridge/probe/ready()
	return TRUE
/mob/living/human/naval_probe/agent

// A 2 by 3 ship of frames facing north with a wheel and one rigged mast, her south-west corner at x,y on the sea.
/proc/steer_ship(x, y)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame/ship(locate(x + dx, y + dy, 2))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(x + 1, y, 2))
	W.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(locate(x, y + 1, 2))
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(x, y, 2))
	var/why = A.assemble(NORTH)
	naval_check(isnull(why), "ship assembled ([why])")
	return A

/proc/steer_sail(obj/structure/vehicleparts/axis/ship/S, ticks)
	for (var/i = 1 to ticks)
		S.movement_processes = 0
		S.steer_last = world.time - world.tick_lag
		S.movementloop()

/proc/steer_px(atom/movable/A)
	return list(A.x * world.icon_size + A.step_x, A.y * world.icon_size + A.step_y)

/proc/naval_checks()
	naval_fixture()
	map.winddirection = "East"
	map.windspeedvar = 3
	var/obj/structure/vehicleparts/axis/ship/S = steer_ship(40, 10)
	var/obj/structure/vehicleparts/shipwheel/W = locate(/obj/structure/vehicleparts/shipwheel) in locate(41, 10, 2)
	S.anchor = FALSE
	var/obj/structure/railing/built/gunwale/port_rail = new(locate(40, 12, 2))
	port_rail.dir = WEST
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		M.sails_on = TRUE
	S.moving = TRUE
	S.currentspeed = 0
	naval_check(S.free_steer && S.steer_on() && S.rudder == 0, "she steers freely while she sails by pixels")
	var/mob/living/human/naval_probe/sailor = new(locate(40, 11, 2))
	sailor.human_subtile_enabled = TRUE
	steer_sail(S, 10)
	naval_check(S.steer_angle() == 0 && S.dir == NORTH && !S.steer_tilt && S.moving, "amidships she holds north ([S.steer_angle()], moving [S.moving])")
	// A sailor walks across her deck while she sails: frames let them by on their open sides as a whole-tile step does.
	steer_sail(S, 20)
	naval_sailing = TRUE
	spawn(0)
		while (naval_sailing)
			steer_sail(S, 1)
			sleep(world.tick_lag)
	var/obj/structure/vehicleparts/frame/under = locate(/obj/structure/vehicleparts/frame) in sailor.loc
	var/list/sailor_from = steer_px(sailor)
	var/list/deck_from = steer_px(under)
	var/walked = sailor.human_subtile_travel(get_step(sailor, EAST), EAST, world.time + 4)
	naval_sailing = FALSE
	var/list/sailor_to = steer_px(sailor)
	var/list/deck_to = steer_px(under)
	var/across = (sailor_to[1] - sailor_from[1]) - (deck_to[1] - deck_from[1])
	naval_check(walked && across == world.icon_size && sailor.step_y, "under way a sailor walks a tile across her deck ([across] px, offset [sailor.step_y], walked [walked], at [sailor.x],[sailor.y] from [S.x],[S.y], ox [S.offset_mover ? S.offset_mover.oy : null])")
	// Fore and aft along her moving deck a step covers a whole plank: it ends where her planks line up, not where the world's tiles do.
	var/list/along = list()
	for (var/wd in list(SOUTH, NORTH))
		naval_sailing = TRUE
		spawn(0)
			while (naval_sailing)
				steer_sail(S, 1)
				sleep(world.tick_lag)
		var/list/walker_from = steer_px(sailor)
		var/list/plank_from = steer_px(under)
		sailor.human_subtile_travel(get_step(sailor, wd), wd, world.time + 4)
		naval_sailing = FALSE
		var/list/walker_to = steer_px(sailor)
		var/list/plank_to = steer_px(under)
		along += (walker_to[2] - walker_from[2]) - (plank_to[2] - plank_from[2])
	naval_check(along[1] == -world.icon_size && along[2] == world.icon_size, "under way a step aft and a step fore each cover a whole plank of her deck ([along[1]] aft, [along[2]] fore)")
	// On her deck drawn leaning, a sailor's own drawn offset follows her lean from where their step took them, so they walk along her planks.
	var/had_tilt = S.steer_tilt
	var/list/had_drawn = S.steer_drawn
	var/list/had_set = S.steer_drawn_set
	var/had_swing = S.steer_swing_until
	var/had_px = sailor.pixel_x
	var/had_py = sailor.pixel_y
	S.steer_tilt = 10
	S.steer_drawn = list()
	S.steer_drawn[sailor] = list(0, 0)
	S.steer_drawn_set = list()
	S.steer_swing_until = 0
	sailor.pixel_x = 0
	sailor.pixel_y = 0
	vehicle_tilt_follow(sailor)
	var/mx = 0
	var/my = 0
	var/frames_n = 0
	for (var/obj/structure/vehicleparts/frame/F in S.components)
		if (F.axis == S && isturf(F.loc))
			mx += F.x * world.icon_size + F.step_x
			my += F.y * world.icon_size + F.step_y
			frames_n++
	mx /= max(1, frames_n)
	my /= max(1, frames_n)
	var/fx = sailor.x * world.icon_size + sailor.step_x - mx
	var/fy = sailor.y * world.icon_size + sailor.step_y - my
	var/want_x = round(fx * cos(10) + fy * sin(10) - fx, 1)
	var/want_y = round(-fx * sin(10) + fy * cos(10) - fy, 1)
	var/list/follow_drawn = S.steer_drawn[sailor]
	naval_check((want_x || want_y) && sailor.pixel_x == want_x && sailor.pixel_y == want_y && follow_drawn[1] == want_x, "a sailor's drawn offset follows her lean from where they stand ([sailor.pixel_x],[sailor.pixel_y] against [want_x],[want_y])")
	S.steer_tilt = had_tilt
	S.steer_drawn = had_drawn
	S.steer_drawn_set = had_set
	S.steer_swing_until = had_swing
	sailor.pixel_x = had_px
	sailor.pixel_y = had_py
	// Standing still on her moving deck is standing still: a navigator's wait is not cut short by the deck carrying them.
	var/list/deck_place = vehicle_offset_deck_place(sailor)
	var/list/carried_from = steer_px(sailor)
	steer_sail(S, 6)
	var/list/carried_to = steer_px(sailor)
	var/still = vehicle_offset_deck_still(sailor, deck_place)
	sailor.step_x += 4
	naval_check(deck_place && (carried_to[1] != carried_from[1] || carried_to[2] != carried_from[2]) && still && !vehicle_offset_deck_still(sailor, deck_place), "carried along her deck a sailor stands still on it; a step of their own is not ([deck_place ? deck_place.len : null], still [still])")
	sailor.step_x -= 4
	naval_sailing = TRUE
	spawn(0)
		while (naval_sailing)
			steer_sail(S, 1)
			sleep(world.tick_lag)
	var/list/wait_from = steer_px(sailor)
	var/waited = sea_wait_aboard(sailor, 10, sailor)
	naval_sailing = FALSE
	var/list/wait_to = steer_px(sailor)
	naval_check(waited && (wait_to[1] != wait_from[1] || wait_to[2] != wait_from[2]), "a navigator's wait finishes on her moving deck ([waited], carried [wait_to[1] - wait_from[1]],[wait_to[2] - wait_from[2]] px)")
	// A step on her deck is a step on planks: the deep water under her frames costs no wade or swim.
	var/obj/structure/vehicleparts/frame/deck_frame = locate(/obj/structure/vehicleparts/frame/ship) in S.components
	var/turf/floor/deck_turf = deck_frame ? get_turf(deck_frame) : null
	var/turf/floor/open_sea = locate(S.x + 8, S.y, S.z)
	var/deck_cost = deck_turf ? sailor.water_step_delay(deck_turf) : null
	var/sea_cost = istype(open_sea, /turf/floor/beach/water) && !open_sea.iscovered() ? sailor.water_step_delay(open_sea) : null
	// A swimmer beside a little boat is still swimming.
	var/obj/structure/vehicle/boat/skiff = new(open_sea)
	var/beside_boat = sailor.water_step_delay(open_sea)
	qdel(skiff)
	naval_check(beside_boat == sea_cost, "a swimmer sharing water with a boat still pays the swim ([beside_boat])")
	naval_check(deck_turf && deck_turf.iscovered() && deck_cost == 0 && sea_cost > 0, "a step on her deck costs no swim, while the open sea beside her does ([deck_cost] on deck, [sea_cost] in the sea, [deck_turf ? deck_turf.type : null])")
	qdel(sailor)

	// ---- The rudder ----
	naval_check(W && W.rudder_row() && W.wheel_set_rudder(null, 2) && S.rudder == 2 && S.rudder_text() == "Hard to starboard", "the helm panel puts the rudder hard to starboard")
	naval_check(!W.wheel_set_rudder(null, 2) && !S.set_rudder(9) && S.rudder == 2, "the rudder stays within hard over")
	var/ticks = 0
	while (S.steer_angle() < 30 && ticks < 300)
		ticks++
		steer_sail(S, 1)
	var/heading = S.steer_angle()
	naval_check(heading >= 30 && heading <= 45 && S.dir == NORTH && S.moving, "the rudder swings her heading while she sails ([heading] in [ticks] ticks, dir [S.dir])")
	naval_check(ticks * world.tick_lag >= 15, "she turns at a ship's rate, slower than a car ([ticks] ticks)")
	naval_check(S.steer_tilt == round(heading / 3, 1) && S.steer_drawn, "she is drawn turned by a third of her heading ([S.steer_tilt])")
	naval_check(S.ship_sail_angle() == heading && point_of_sail_angle(heading, EAST) == SAIL_POINT_CLOSE && point_of_sail(NORTH, EAST) == SAIL_POINT_BEAM, "her sails take the wind on her heading ([S.ship_sail_angle()])")
	naval_check(point_of_sail_angle(90, EAST) == SAIL_POINT_BEATING && point_of_sail_angle(270, EAST) == SAIL_POINT_RUNNING && point_of_sail_angle(225, EAST) == SAIL_POINT_BROAD, "points of sail by degrees")
	naval_check(sail_step_time(S, NORTH, heading) > sail_step_time(S, NORTH), "close-hauled on her heading is slower than the beam reach her facing would give")

	// One rigid turn takes the new picture back to the old: a quarter turn on her tiles, leaning 15 then -15 about her middles.
	var/list/Q = turn_swing_lean_pivot(10, 10, -90, list(15, 11, 12), list(-15, 12, 11))
	var/list/p_new = list(13.5, 9.25)
	var/list/unleaned = turn_swing_point(p_new[1], p_new[2], 12, 11, -15)
	var/list/old_tile = turn_swing_point(unleaned[1], unleaned[2], 10, 10, 90)
	var/list/p_old = turn_swing_point(old_tile[1], old_tile[2], 11, 12, -15)
	var/list/swung = Q ? turn_swing_point(p_new[1], p_new[2], Q[1], Q[2], -Q[3]) : list(0, 0)
	naval_check(Q && Q[3] == -60 && abs(swung[1] - p_old[1]) < 0.001 && abs(swung[2] - p_old[2]) < 0.001, "the lean swing's pivot takes each point of the new picture back to the old ([Q ? Q[3] : null] degrees)")
	// A thing on deck whose picture took her new facing turns the whole swing with her floors; one that kept its facing only changes lean.
	var/obj/structure/vehicleparts/movement/sail/premade/deck_chair = new(locate(1, 1, 2))
	deck_chair.dir = EAST
	var/kept_spin = turn_swing_lean_spin(deck_chair, EAST, list(15, 11, 12), list(-15, 12, 11))
	naval_check(isnull(turn_swing_lean_spin(deck_chair, NORTH, list(15, 11, 12), list(-15, 12, 11))) && kept_spin == 30, "a sail set round with her turns with her floors in the swing, one that kept its facing only leans ([kept_spin])")
	qdel(deck_chair)
	// A crate is drawn the same every way: taking her facing, it only leans.
	var/obj/structure/closet/crate/deck_crate = new(locate(1, 1, 2))
	deck_crate.dir = EAST
	naval_check(turn_swing_lean_spin(deck_crate, NORTH, list(15, 11, 12), list(-15, 12, 11)) == 30, "a crate drawn the same every way only leans in the swing")
	qdel(deck_crate)
	// What is drawn from the side is not turned back to its old facing as the swing begins: it would lie tipped over. What is seen from above is.
	var/obj/item/weapon/reagent_containers/glass/barrel/deck_barrel = new(locate(1, 1, 2))
	var/obj/structure/table/deck_table = new(locate(1, 1, 2))
	naval_check(isnull(turn_swing_was_dir(deck_barrel)) && turn_swing_one_picture(deck_table) && isnull(turn_swing_was_dir(deck_table)) && turn_swing_was_dir(port_rail) == port_rail.dir, "a barrel, and a table with one picture for every facing, only lean in the swing; a rail turns with her deck")
	qdel(deck_barrel)
	qdel(deck_table)
	steer_ahead_checks(S)
	swing_fade_checks()
	// ---- Past 45 degrees ----
	ticks = 0
	var/mob/living/human/naval_probe/lookout = new(get_turf(S))
	lookout.dir = WEST
	lookout.step_x = 8
	lookout.step_y = 0
	S.add_transporting(FALSE)
	var/lean_before = S.steer_tilt
	var/list/drawn_before = null
	turn_swing_starts = list()
	while (S.dir == NORTH && ticks < 300)
		lean_before = S.steer_tilt
		drawn_before = list()
		for (var/atom/movable/A in S.transporting | S.components)
			if (isturf(A.loc))
				var/matrix/AT = A.transform
				drawn_before[A] = list(A.x * world.icon_size + A.step_x + A.pixel_x, A.y * world.icon_size + A.step_y + A.pixel_y, AT ? arctan(AT.a, AT.b) : 0, A.dir)
		ticks++
		steer_sail(S, 1)
	// The views aboard are held while she turns and turned once she is done, so none is left held after it.
	naval_check(isnull(camera_align_held) && camera_align_held_at == world.time, "her quarter turn holds the views aboard and lets them go when it is done")
	naval_check(camera_align_hold() && !camera_align_hold(), "a hold inside another is not the one that ends it")
	camera_align_held_at = world.time - 1
	naval_check(camera_align_hold(), "a hold left from an earlier tick is dropped")
	camera_align_release()
	naval_check(isnull(camera_align_held), "ending a hold clears it")
	// The turn squares her and lets go of everyone; they are taken up again before she rolls on, or a step begun now leaves the walker out of line.
	var/undrawn = 0
	for (var/obj/structure/vehicleparts/frame/F in S.components)
		if (F.step_x != S.offset_mover.ox || F.step_y != S.offset_mover.oy)
			undrawn++
	naval_check((S.offset_mover.ox || S.offset_mover.oy) && !undrawn && S.offset_mover.carried[lookout], "on the tick she turns her deck and the people on it roll on together ([undrawn] frames behind at [S.offset_mover.ox],[S.offset_mover.oy])")
	// Each part's swing starts where it was drawn and turned as she lay before the quarter turn: no deck split, no snap.
	var/worst_px = 0
	var/worst_deg = 0
	var/started = 0
	for (var/atom/movable/A in turn_swing_starts)
		var/list/b = drawn_before[A]
		if (!b)
			continue
		started++
		var/list/st = turn_swing_starts[A]
		worst_px = max(worst_px, abs(st[1] - b[1]), abs(st[2] - b[2]))
		if (istype(A, /obj/structure/vehicleparts/frame))
			worst_deg = max(worst_deg, abs(orbit_heading_delta(b[3] + dir2angle(b[4]), st[3] + dir2angle(A.dir))))
	var/list/turn_swing_starts_seen = turn_swing_starts
	turn_swing_starts = null
	naval_check(started >= 6 && worst_px <= 1 && worst_deg <= 1, "her swing starts each part where it was drawn before the quarter turn ([started] parts, off by [worst_px] px and [worst_deg] degrees)")
	// The picture swings from the lean she had to the one she has once round, at her own rate, not a snap or a spin.
	naval_check(turn_swing_last && turn_swing_last[3] == -90 + lean_before - S.steer_tilt && lean_before > 0, "coming round she swings from her old lean to her new one ([lean_before] to [S.steer_tilt], swing [turn_swing_last ? turn_swing_last[3] : null])")
	naval_check(S.steer_swing_time > turn_swing_time(S.maxdist) && S.steer_swing_until > world.time, "the swing takes her own time to turn, longer than a square turn's ([S.steer_swing_time] ds)")
	naval_check(S.steer_drawn && S.steer_tilt, "her new lean is drawn as the swing starts, not snapped on after it")
	var/lean_at_end = S.steer_lean_at(S.steer_angle() + S.steer_turns_in(S.steer_swing_time))
	naval_check(abs(S.steer_tilt - lean_at_end) <= 1, "her swing ends on the lean her heading reaches by then, so the view does not snap after it ([S.steer_tilt] against [lean_at_end] over [S.steer_swing_time] ds)")
	naval_check(S.dir == EAST && !S.offset_turn && S.steer_angle() > 45 && S.steer_angle() < 70, "past 45 degrees her body makes its quarter turn at once ([S.dir], [S.steer_angle()], held [S.offset_turn])")
	naval_check(lookout.dir == NORTH, "a lookout facing her port side still faces it after her quarter turn ([lookout.dir], aboard [(lookout in S.transporting)])")
	var/list/look_b = drawn_before[lookout]
	var/list/look_st = turn_swing_starts_seen ? turn_swing_starts_seen[lookout] : null
	naval_check(look_b && look_st && abs(look_st[1] - look_b[1]) <= 1 && abs(look_st[2] - look_b[2]) <= 1, "a lookout part way across his tile starts the swing where he stood, not a jump away ([look_b ? "[look_b[1]],[look_b[2]]" : "?"] to [look_st ? "[look_st[1]],[look_st[2]]" : "?"])")
	var/masts_seen = 0
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		if (!isturf(M.loc))
			continue
		masts_seen++
	// Her mast's sun shadow is drawn through the swing, on a copy of its own that turns with the mast, and a redraw of her lean meanwhile leaves it.
	var/had_sun = sun_tree_angles
	sun_tree_angles = list(90, 20)
	var/shadows_mid = 0
	var/shadows_own = 0
	var/shadows_kept = 0
	for (var/obj/structure/vehicleparts/movement/sail/SM in S.masts)
		vehicle_tilt_swinging(SM, 20, 3, 90)
		var/obj/effect/sun_tree_shadow/swinging = SM.sun_shadow_shown
		if (swinging)
			shadows_mid++
			if (SM.sun_shadow_swinging && swinging != SM.sun_mast_shadow_want(SM.sun_shadow_drawer()))
				shadows_own++
		vehicle_tilt_turned(SM)
		if (swinging && SM.sun_shadow_shown == swinging)
			shadows_kept++
	var/swing_wait = 0
	for (var/obj/structure/vehicleparts/movement/sail/SM in S.masts)
		swing_wait = max(swing_wait, SM.sun_shadow_swing_until - world.time)
	naval_check(masts_seen && shadows_mid == masts_seen && shadows_own == shadows_mid && shadows_kept == shadows_mid && swing_wait > 0, "her mast shadows stay drawn through the swing, each turning on its own copy, and a lean redraw leaves them ([shadows_mid] shown, [shadows_own] own, [shadows_kept] kept of [masts_seen], held [swing_wait] ds)")
	// When the swing ends the shared shadow comes back at once, with no fade from nothing.
	var/faded_back = 0
	for (var/obj/structure/vehicleparts/movement/sail/SM in S.masts)
		SM.sun_shadow_swing_until = world.time
		SM.sun_mast_shadow_update()
		if (!SM.sun_shadow_shown || SM.sun_shadow_swinging || SM.sun_shadow_shown.alpha == 0)
			faded_back++
	sun_tree_angles = had_sun
	naval_check(masts_seen && !faded_back, "after the swing each mast shows its usual shadow at full strength ([faded_back] not)")
	// A step he takes while she swings him round is drawn alongside the swing: replacing it would show him at once where the turn left him, tiles from where he is drawn.
	naval_check(lookout.own_step_animate_flags() == ANIMATION_PARALLEL && lookout.craft_drawn_until > world.time, "a lookout's own step drawing runs alongside her swing instead of cutting it off ([lookout.own_step_animate_flags()], [lookout.craft_drawn_until - world.time] ds left)")
	naval_check(!QDELETED(port_rail) && port_rail.dir == NORTH, "her port gunwale turns with her and runs along her port side again ([port_rail.dir])")

	// The engine does not draw the turn's moves at all (not even a one-tick glide, which shows parts partway for a frame): they jump that tick and glide again after.
	var/obj/structure/vehicleparts/frame/jumper = locate() in S.components
	naval_check(jumper.animate_movement == NO_STEPS && glide_jumping && glide_jumping[jumper] && glide_jumping[jumper][1] != NO_STEPS, "her parts' moves are drawn as jumps on the tick she turns ([jumper.animate_movement])")
	// The timer gives them back next tick (the probe world runs no timers: given back by hand).
	var/glide_kind = glide_jumping ? glide_jumping[jumper][1] : null
	for (var/atom/movable/J in glide_jumping)
		glide_jumping[J][2] -= world.tick_lag
	glide_jump_give_back()
	naval_check(jumper.animate_movement == glide_kind && !glide_jumping, "and their movement drawing is given back after ([jumper.animate_movement])")
	// ---- Amidships ----
	S.set_rudder(0)
	var/held = S.steer_angle()
	var/obj/structure/vehicleparts/frame/bow = null
	for (var/obj/structure/vehicleparts/frame/F in S.components)
		if (!bow || F.x > bow.x)
			bow = F
	var/list/swing_arc = lookout.turn_swing_arc
	var/arc_rx = swing_arc ? swing_arc[6] : null
	var/arc_ry = swing_arc ? swing_arc[7] : null
	var/list/look_from = steer_px(lookout)
	var/list/from = steer_px(bow)
	steer_sail(S, 20)
	var/list/sailed = steer_px(bow)
	naval_check(S.steer_angle() == held && sailed[1] > from[1] && sailed[2] > from[2] && S.moving, "amidships she holds her heading and sails along it ([S.steer_angle()], [sailed[1] - from[1]], [sailed[2] - from[2]])")
	// The lookout is still in her swing: her sailing on carries him and her pivot alike, so only his own steps move him on his arc.
	var/list/look_to = steer_px(lookout)
	var/look_carried = abs(look_to[1] - look_from[1]) + abs(look_to[2] - look_from[2])
	lookout.turn_swing_walked()
	naval_check(swing_arc && swing_arc[11] && look_carried >= 8 && swing_arc[6] == arc_rx && swing_arc[7] == arc_ry, "sailing on mid-swing carries a lookout without moving him on his arc (carried [look_carried] px, [arc_rx],[arc_ry] to [swing_arc ? swing_arc[6] : null],[swing_arc ? swing_arc[7] : null])")
	lookout.step_x += 8
	lookout.turn_swing_walked()
	naval_check(swing_arc && abs(swing_arc[6] - arc_rx - 0.25) < 0.032 && abs(swing_arc[7] - arc_ry) < 0.032, "a step of his own along her deck does ([swing_arc ? swing_arc[6] - arc_rx : null] tiles)")
	lookout.step_x -= 8

	// ---- Ctrl+click from the wheel: steer for a spot ----
	var/mob/living/human/naval_probe/helmsman = new(get_turf(W))
	var/list/mid = S.steer_goal_middle()
	var/turf/spot = locate(round(mid[1] / world.icon_size), round(mid[2] / world.icon_size) + 35, 2)
	naval_check(steer_spot_wheel_near(helmsman) == S, "the helmsman at her wheel is at her helm")
	naval_check(!S.steer_to_spot(helmsman, get_turf(bow)), "a spot on her own deck is walked to, not steered for")
	S.set_rudder(1)
	naval_check(S.steer_to_spot(helmsman, spot) && S.steer_goal == spot && !S.rudder && isnum(S.steer_align) && abs(orbit_heading_delta(0, S.steer_align)) <= 5, "Ctrl+click on open water from her wheel steers her for the spot, rudder amidships ([S.steer_align])")
	steer_sail(S, 30)
	naval_check(orbit_heading_delta(held, S.steer_angle()) < -30 && S.steer_goal == spot && S.dir == NORTH, "she swings round towards the spot as she sails, coming about north ([S.steer_angle()] from [held])")
	naval_check(S.set_rudder(0) && isnull(S.steer_goal) && isnull(S.steer_align), "a rudder order, even amidships, takes the steering back")
	S.steer_to_spot(helmsman, spot)
	naval_check(S.passage && S.passage.points.len == 1 && S.steer_goal == spot && S.passage.helmsman == helmsman, "from her wheel over open water the passage is one straight leg ([S.passage ? S.passage.points.len : "none"], goal [S.steer_goal == spot], maxdist [S.maxdist], spot [spot.x],[spot.y] [spot.type])")
	S.passage.finish(null)
	S.steer_goal_by = helmsman
	mid = S.steer_goal_middle()
	S.steer_goal = locate(round(mid[1] / world.icon_size), round(mid[2] / world.icon_size), 2)
	naval_check(isnull(S.steer_goal_bearing()) && isnull(S.steer_goal), "she stops steering for the spot when she reaches it")
	// ---- Coming in by leading marks from the wheel (harbour_approach.dm) ----
	naval_check(!W.channel_row(), "with no marks set up the wheel offers no channel")
	var/obj/structure/leading_mark/front = new(locate(18, 30, 2))
	var/obj/structure/leading_mark/rear = new(locate(10, 30, 2))
	front.lead_name("Sable Sound")
	rear.lead_name("Sable Sound")
	S.channels_known = null
	var/wind_was = map.winddirection
	map.winddirection = "East"
	naval_check(W.channel_row() && channel_names(S.channels()).len == 1, "with two in line it does")
	S.anchor = FALSE
	W.wheel_take_channel(helmsman, "1")
	// She begins a turn by how fast the helm brings her round to a heading, not by her rudder (sea_passage.dm).
	var/was_delay = S.vehicle_m_delay
	var/was_moving = S.moving
	S.moving = TRUE
	S.vehicle_m_delay = 5
	var/list/way = S.passage.way_on()
	naval_check(way && way[1] == 2 && way[2] == 900 / S.loaded_turntimer() && way[2] > S.ship_turn_rate(), "a passage reckons with the rate the helm steers her at ([json_encode(way)], by her rudder [S.ship_turn_rate()])")
	S.moving = was_moving
	S.vehicle_m_delay = was_delay
	naval_check(S.passage && S.passage.channel == "Sable Sound" && S.steer_goal, "taking it she makes for its seaward end ([S.passage ? "[S.passage.goals.len] goals" : "no passage"], [json_encode(S.channels())])")
	W.wheel_take_channel(helmsman, "0")
	naval_check(!S.passage && !S.steer_goal, "and leaves it again when told")
	W.wheel_take_channel(helmsman, "1")
	var/list/channel = S.channels()[1]
	var/turf/end = channel["end"]
	var/datum/sea_passage/route = S.passage
	route.goals = list(channel["start"], end)
	route.replot()
	S.moving = TRUE
	for (var/i = 1 to 4000)
		if (QDELETED(route) || S.passage != route)
			break
		steer_sail(S, 1)
	mid = S.steer_goal_middle()
	naval_check(!S.passage && S.anchor && !S.moving, "she sails in along it and, under sail, anchors at the end")
	naval_check(get_dist(locate(round(mid[1] / 32, 1), round(mid[2] / 32, 1), 2), end) <= 3, "where the channel ends ([mid[1] / 32],[mid[2] / 32] for [end.x],[end.y])")
	S.anchor = FALSE
	S.moving = TRUE
	map.winddirection = wind_was
	qdel(front)
	qdel(rear)

	// ---- Out of the wind (sail_pace()) ----
	var/obj/structure/vehicleparts/axis/ship/N = steer_ship(50, 40)
	N.anchor = FALSE
	for (var/obj/structure/vehicleparts/movement/sail/M in N.masts)
		M.sails_on = TRUE
	N.moving = TRUE
	N.currentspeed = 0
	var/gear1_was = N.speedlist[1]
	var/delay_was = N.vehicle_m_delay
	map.winddirection = "North"
	steer_sail(N, 2)
	var/irons = N.ship_step_delay()
	naval_check(N.sails_luffing && irons >= 40 && N.speedlist[1] == gear1_was && N.vehicle_m_delay == delay_was, "with her bow into the wind her sails luff and she only drifts without mutating speedlist ([irons])")
	N.set_rudder(2)
	var/turf/lay = N.loc
	for (var/i = 1 to 400)
		if (N.steer_angle() >= 41)
			break
		steer_sail(N, 1)
	var/close_delay = N.ship_step_delay()
	naval_check(N.loc == lay && !N.sails_luffing && close_delay + 1 <= 2.8 && close_delay < irons, "falling off past 40 degrees she gathers way at once, before she has crossed a tile ([N.steer_angle()], [close_delay])")
	for (var/i = 1 to 400)
		if (N.steer_angle() >= 90)
			break
		steer_sail(N, 1)
	var/reach_delay = N.ship_step_delay()
	naval_check(N.steer_angle() == 90 && N.dir == EAST && reach_delay < close_delay && reach_delay + 1 <= 2.0, "and she comes round square across the wind, where she is fastest ([N.steer_angle()], [reach_delay])")
	N.set_rudder(0)
	map.winddirection = "East"
	N.sail_paced = world.time - 20
	steer_sail(N, 1)
	naval_check(N.sails_luffing && N.ship_step_delay() == irons, "the wind shifting onto her bow is felt though she holds her heading ([N.ship_step_delay()])")
	// Without room to swing she holds half way round, and her helm is told why.
	map.winddirection = "West"
	N.steer_held_told = null
	var/list/afloat = list()
	for (var/obj/structure/vehicleparts/frame/F in N.components)
		afloat |= F.loc // not what else she overlaps by pixels
	for (var/turf/T in range(5, N))
		if (istype(T, /turf/floor/beach/water) && !(T in afloat))
			T.ChangeTurf(/turf/floor/beach/sand)
	naval_check(!N.steer_quarter_turn("right") && !isnull(N.steer_held_told), "with sand all round she cannot make her quarter turn, and her helm is told")
	N.moving = FALSE
	N.stopmovementloop()
	N.steer_square()
	map.winddirection = wind_was

	// ---- A voyage plan from the wheel (voyage_plan.dm) ----
	naval_check(!W.voyage_row(), "where no sea edge leads on the wheel offers no voyage")
	shard_group = new
	shard_group.enabled = TRUE
	shard_group.edge_travel_oceans = TRUE
	shard_group.region = "northamerica"
	shard_group.peers = list("atlantic" = list("name" = "Atlantic Ocean", "state" = "UP"), "europe" = list("name" = "Europe", "state" = "UP"))
	transfer_bridge = new /datum/transfer_bridge/probe
	map.edge_crossing_z = 2
	map.winddirection = "West"
	naval_check(W.voyage_row(), "where one does it has a row for it")
	var/refused = voyage_plan_start(null, S, helmsman, "europe")
	var/datum/voyage_plan/V = S.voyage_plan
	naval_check(isnull(refused) && V && V.leg == S.passage && V.next == "atlantic", "she sets out for the ocean between ([refused])")
	W.wheel_plan_voyage(helmsman, "0")
	naval_check(QDELETED(V) && !S.passage && !S.steer_goal, "and drops it again when told")
	refused = voyage_plan_start(null, S, helmsman, "europe")
	V = S.voyage_plan
	route = S.passage
	W.user = helmsman
	S.moving = TRUE
	for (var/i = 1 to 4000)
		if (QDELETED(route) || S.passage != route)
			break
		helmsman.loc = get_turf(W)
		steer_sail(S, 1)
	mid = S.steer_goal_middle()
	naval_check(!QDELETED(V) && V.waiting == "edge" && !S.moving && !S.passage, "she stops against the edge, the plan kept ([refused], [mid[1] / 32],[mid[2] / 32])")
	helmsman.loc = get_turf(W)
	V.look()
	naval_check(S.ground_edge_asking && V.setting_out && V.record() && V.record()["to"] == "europe" && S.ground_sea_route && S.ground_sea_route[1] == "west", "with her helmsman at the wheel she sets off over it")
	S.ground_edge_asking = FALSE
	V.waiting = null
	V.goal = "arctic"
	shard_group.peers["arctic"] = list("name" = "Arctic Ocean", "state" = "UP")
	V.landed(helmsman, TRUE)
	V.look()
	naval_check(!QDELETED(V) && V.leg && V.next == "arctic" && S.passage == V.leg && S.moving && !S.anchor, "come out in the next sea, she lifts her anchor and carries on ([QDELETED(V) ? "plan gone" : "[V.waiting], [V.next]"], moving [S.moving])")
	if (!QDELETED(V))
		V.drop()
	S.anchor = FALSE
	V = new /datum/voyage_plan(null, S, shard_group.region)
	S.moving = FALSE
	V.landed(helmsman, TRUE)
	V.look()
	naval_check(QDELETED(V) && S.anchor && !S.moving, "come to the land she was bound for with no channel to take, she anchors and the plan is done")
	naval_passage_checks(S, W, helmsman)
	naval_mast_checks(S)
	map.winddirection = wind_was
	S.anchor = FALSE
	S.moving = TRUE
	held = S.steer_angle()
	qdel(helmsman)

	// ---- Standing still ----
	S.moving = FALSE
	S.currentspeed = 0
	S.offset_coast = 0
	S.set_rudder(-2)
	S.steer_last = world.time - world.tick_lag
	naval_check(!S.steer_update() && S.steer_angle() == held, "stopped, the rudder does not turn her")

	// ---- Agents ----
	var/mob/living/human/naval_probe/agent/A = new(locate(40, 11, 2))
	S.driver = A
	naval_check(!S.steer_on() && !W.rudder_row(), "an agent at the keys keeps her quarter turns and the turn buttons")
	S.driver = null

	// ---- Under tow ----
	S.tow_in = new /datum
	naval_check(!W.rudder_row() && !W.wheel_set_rudder(null, 0) && S.rudder == -2, "under tow the helm keeps its turn buttons")
	S.tow_in = null

	// ---- Held wheel turn ----
	S.offset_turn = "left"
	S.steer_quartering = TRUE
	S.do_matrix(S.dir, S.dir, "none")
	S.steer_quartering = FALSE
	naval_check(S.offset_turn == "left", "her own quarter turn keeps a wheel turn held for the next square")
	S.offset_turn = null

	// ---- Nobody watching ----
	S.moving = TRUE
	S.currentspeed = 1
	var/processes = S.movement_processes
	S.movement_processes = 0
	naval_unwatched = TRUE
	S.ship_offset_movementloop()
	naval_unwatched = FALSE
	S.movement_processes = processes
	naval_check(isnull(S.steer_heading) && !S.steer_drawn, "with nobody near she squares to her facing for the tile loop ([S.steer_heading])")

	// ---- Ordered turn ----
	S.moving = FALSE
	S.currentspeed = 0
	S.offset_coast = 0
	S.steer_heading = 20
	S.steer_float = 20
	var/before = S.dir
	S.do_matrix(S.dir, turn(S.dir, -90), "right")
	naval_check(S.dir != before && isnull(S.steer_heading), "a wheel or tow turn squares her heading on her new facing ([S.dir], [S.steer_heading])")
	naval_rail_checks()
	naval_walker_swing_checks()

/// Lies ship S stopped in open water with nothing ordered.
/proc/naval_lie_still(obj/structure/vehicleparts/axis/ship/S)
	S.passage?.finish(null)
	if (S.voyage_plan)
		qdel(S.voyage_plan)
	S.steer_goal_end()
	S.steer_align = null
	S.rudder = 0
	S.anchor = FALSE
	S.moving = FALSE
	S.currentspeed = 0
	S.offset_coast = 0

/// Returns how far H is drawn from the middle of mast M, in pixels, as "x,y": the ship's lean moves both.
/proc/naval_off_mast(mob/H, obj/M)
	var/list/a = steer_px(H)
	var/list/b = steer_px(M)
	return "[a[1] + H.pixel_x - b[1] - M.pixel_x],[a[2] + H.pixel_y - b[2] - M.pixel_y]"

/// Up the mast of a ship put together from loose frames, lying still, under way and coming round.
/proc/naval_mast_checks(obj/structure/vehicleparts/axis/ship/S)
	naval_lie_still(S)
	S.steer_square()
	S.vehicle_offset_settle()
	var/obj/structure/vehicleparts/movement/sail/M = S.masts[1]
	var/obj/structure/vehicleparts/frame/deck
	for (var/d in cardinal)
		for (var/obj/structure/vehicleparts/frame/F in get_step(M, d))
			if (F.axis == S && !(locate(/obj/structure/vehicleparts/shipwheel) in F.loc))
				deck = F
	var/mob/living/human/naval_probe/topman = new(get_turf(deck))
	topman.maxHealth = 100
	topman.health = 100
	topman.may_do_after = TRUE
	var/obj/item/stack/material/wood/planks = new(get_turf(topman))
	planks.amount = 20
	naval_check(M.axis == S && isnull(topman.mast_climb_refusal(M)), "a mast she was put together with can be climbed ([topman.mast_climb_refusal(M)])")
	var/obj/structure/vehicleparts/movement/sail/bowsprit/spar = new(M.loc)
	naval_check(!!topman.mast_climb_refusal(spar) && !topman.climb_mast(spar), "a bowsprit cannot")
	qdel(spar)
	naval_check(M.fit_crows_nest(planks, topman) && M.crows_nest && planks.amount == 12, "wood builds a crow's nest on it")
	naval_check(!M.building_support_tier() && isnull(M.ensure_nest_platform()), "which holds up nothing on the level above, where she would leave it behind")

	// Climbed and left again while she sails.
	if (S.x >= world.maxx - 8)
		while (S.dir != WEST)
			S.do_matrix(S.dir, TURN_LEFT(S.dir), "left")
	S.anchor = FALSE
	S.moving = TRUE
	S.steer_heading = dir2angle(S.dir)
	S.steer_float = S.steer_heading
	// Away from the edge of the sea first.
	S.set_rudder(2)
	for (var/i = 1 to 200)
		steer_sail(S, 1)
		sleep(world.tick_lag)
		if (abs(orbit_heading_delta(S.steer_angle(), 270)) < 10)
			break
	S.set_rudder(0)
	switch (turn(S.dir, -90))
		if (NORTH)
			topman.step_y += 8
		if (SOUTH)
			topman.step_y -= 8
		if (EAST)
			topman.step_x += 8
		if (WEST)
			topman.step_x -= 8
	naval_sailing = TRUE
	spawn(0)
		while (naval_sailing)
			steer_sail(S, 1)
			sleep(world.tick_lag)
	naval_check(!hull_wait(topman, 40, get_turf(topman)), "work on something she sails away from is broken off")
	var/turf/water = get_turf(topman)
	var/apart = sea_pixels_apart(topman, water)
	var/water_wait = hull_wait(topman, 8, water)
	var/slipped = sea_pixels_apart(topman, water) - apart
	naval_check(slipped > 16 && !water_wait, "even when it is still only a tile or two off ([slipped] pixels further, [get_dist(topman, water)] tiles)")
	var/list/sailed_from = steer_px(S)
	naval_check(topman.climb_mast(M) && topman.climbed_tree == M, "climbed while she sails")
	var/list/sailed_to = steer_px(S)
	naval_sailing = FALSE
	sleep(1)
	naval_check(abs(sailed_to[1] - sailed_from[1]) + abs(sailed_to[2] - sailed_from[2]) > 32, "over more than a tile of sea ([sailed_from[1]],[sailed_from[2]] to [sailed_to[1]],[sailed_to[2]])")
	naval_check(naval_off_mast(topman, M) == "0,6" && los_up_tree(topman) && craft_of_axis(S).aloft_reach() == 8, "the climber is over the middle of the mast and keeps her lookout ([naval_off_mast(topman, M)])")
	// Turned by her rudder, to a leaning deck and on through her quarter turns.
	S.set_rudder(2)
	var/turns = 0
	var/leans = 0
	var/lost = 0
	var/strayed = 0
	var/worst = ""
	for (var/i = 1 to 160)
		var/facing = S.dir
		steer_sail(S, 1)
		if (S.dir != facing)
			turns++
		if (world.time < S.steer_swing_until)
			sleep(world.tick_lag)
			continue
		topman.tree_climb_check()
		if (topman.climbed_tree != M || topman.loc != M.loc)
			lost++
			break
		if (S.steer_tilt)
			leans++
		var/list/off = splittext(naval_off_mast(topman, M), ",")
		// Turned with the deck, six pixels over the mast stay six pixels off it.
		if (abs(sqrt(text2num(off[1]) ** 2 + text2num(off[2]) ** 2) - 6) > 1.5)
			strayed++
			worst = "[jointext(off, ",")] at a lean of [S.steer_tilt]"
	naval_check(turns && leans > 10 && !lost && !strayed, "he stays there as she leans and comes round ([turns] quarter turns, [leans] leaning, [lost] lost, [strayed] astray [worst])")
	var/list/rest = list(topman.rest_pixel_x(), topman.rest_pixel_y())
	naval_check(rest[1] == topman.pixel_x && rest[2] == topman.pixel_y, "an attack's motion brings him back there")
	S.set_rudder(0)
	topman.climb_down_tree()
	// Eight pixels to the right of the plank's middle as she faced, he comes down eight to its right as she faces now.
	var/right = turn(S.dir, -90)
	var/list/stands = list(topman.step_x - M.step_x, topman.step_y - M.step_y)
	naval_check(stands[1] == (right == EAST ? 8 : (right == WEST ? -8 : 0)) && stands[2] == (right == NORTH ? 8 : (right == SOUTH ? -8 : 0)), "at the same place on it after her turns ([jointext(stands, ",")] facing [S.dir])")
	naval_check(topman.loc == deck.loc && !topman.climbed_tree && !S.passage && craft_of_axis(S).aloft_reach() == 0, "and comes down on the plank he climbed from, wherever she has sailed ([topman.x],[topman.y] for [deck.x],[deck.y])")
	steer_sail(S, 3)
	naval_check(topman.loc == deck.loc, "where she carries him on")
	qdel(topman)
	qdel(planks)
	M.crows_nest = FALSE
	M.update_icon()
	naval_lie_still(S)

/// What takes the helm from a passage or a voyage, and what does not.
/proc/naval_passage_checks(obj/structure/vehicleparts/axis/ship/S, obj/structure/vehicleparts/shipwheel/W, mob/living/human/H)
	H.loc = get_turf(W)
	var/list/mid = S.steer_goal_middle()
	var/turf/far = locate(round(mid[1] / 32) - 12, round(mid[2] / 32), 2)
	var/turf/other = locate(round(mid[1] / 32) - 8, round(mid[2] / 32) + (mid[2] / 32 > 30 ? -8 : 8), 2)

	// The current and the swell swing her bow: her helm meets them, it is not taken by them.
	naval_lie_still(S)
	S.moving = TRUE
	S.vehicle_m_delay = 5
	weather_air_grid()
	naval_check(S.ship_sea_turn() != 0, "the sea swings her bow ([S.ship_sea_turn()])")
	var/why = voyage_plan_start(null, S, H, "arctic")
	naval_check(isnull(why) && S.steer_goal && S.passage && S.voyage_plan, "a voyage begun on a moving sea keeps its spot to steer for ([why], at [mid[1] / 32],[mid[2] / 32])")
	S.steer_align = null
	S.steer_update()
	naval_check(S.steer_goal && S.passage && isnum(S.steer_align), "and goes on doing so")
	weather_air = null

	// Lying stopped she is got under way, once something can drive her.
	naval_lie_still(S)
	naval_check(isnull(voyage_plan_start(null, S, H, "arctic")) && S.moving, "with her sails set a voyage gets her under way")
	naval_lie_still(S)
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		M.sails_on = FALSE
	naval_check(isnull(voyage_plan_start(null, S, H, "arctic")) && !S.moving && S.voyage_plan.told, "with them down she waits and says why ([S.voyage_plan ? S.voyage_plan.told : "no plan"])")
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		M.sails_on = TRUE
	var/datum/voyage_plan/V = S.voyage_plan
	V.look()
	naval_check(S.moving && V.under_way, "and sets out once they are hoisted")
	S.moving = FALSE
	V.look()
	naval_check(!S.moving && !QDELETED(V) && !isnull(V.still_since), "stopped by her crew on the way she is left so")
	V.still_since = world.time - 1201
	V.look()
	naval_check(QDELETED(V) && !S.passage && !S.steer_goal, "for two minutes, then the plan ends")

	// Orders at the helm.
	naval_lie_still(S)
	voyage_plan_start(null, S, H, "arctic")
	V = S.voyage_plan
	W.wheel_order(H, list("set_anchor" = "1"))
	naval_check(S.anchor && QDELETED(V) && !S.passage, "dropping her anchor under way ends the voyage")
	for (var/order in list("rudder", "anchor"))
		naval_lie_still(S)
		S.anchor = TRUE
		V = new /datum/voyage_plan(null, S, "atlantic")
		V.landed(H, TRUE)
		naval_check(!V.taken(), "after a landfall nobody has touched the helm")
		if (order == "rudder")
			S.set_rudder(1)
		else
			W.wheel_order(H, list("set_anchor" = "1"))
			S.moving = FALSE
		V.look()
		naval_check(QDELETED(V) && !S.passage && (order != "rudder" || (S.rudder == 1 && S.anchor)), "an order there ([order]) drops the plan and stands")

	// In by a channel at the end of a voyage, once something can drive her.
	naval_lie_still(S)
	var/obj/structure/leading_mark/front = new(locate(18, 30, 2))
	var/obj/structure/leading_mark/rear = new(locate(10, 30, 2))
	front.lead_name("Sable Sound")
	rear.lead_name("Sable Sound")
	S.channels_known = null
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		M.sails_on = FALSE
	map.winddirection = "East"
	V = new /datum/voyage_plan(null, S, shard_group.region, "Sable Sound")
	V.landed(H, TRUE)
	V.look()
	naval_check(!QDELETED(V) && !S.passage && !S.moving && V.told, "with her sails down she waits off the channel ([V.told])")
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		M.sails_on = TRUE
	V.look()
	naval_check(QDELETED(V) && S.passage && S.passage.channel == "Sable Sound" && S.moving, "and goes in once they are hoisted ([json_encode(S.channels())])")
	naval_lie_still(S)
	qdel(front)
	qdel(rear)

	// The driver's seat is a helm too.
	naval_lie_still(S)
	S.steer_any_driver = TRUE
	S.moving = TRUE
	map.ordinal_age = 3
	var/datum/sea_passage/P = sea_passage_start(null, S, H, far)
	H.loc = locate(5, 5, 2)
	S.driver = H
	P.helm_left_at = world.time - 201
	P.helm_look_at = 0
	naval_check(P.helm_watch() && isnull(P.helm_left_at) && S.passage == P, "somebody in the driver's seat holds the helm")
	// Another spot, and another line, take the place of the one she sails to.
	naval_check(S.steer_to_spot(H, other) && QDELETED(P) && S.passage && S.passage.goals[1] == other && S.steer_goal == S.passage.points[1], "a second spot takes the place of the first")
	P = sea_passage_start(null, S, H, far)
	naval_check(P && S.passage == P && S.steer_goal == P.points[1], "and so does a line, which she steers along")
	// A save squares her on her tiles for a moment.
	S.steer_square()
	naval_check(S.passage == P && S.steer_goal == P.points[1], "squared for a save she still has her passage and its spot")
	H.movement_eastwest = EAST
	S.steer_update()
	naval_check(QDELETED(P) && !S.passage && !S.steer_goal, "a turn key in the driver's seat ends it")
	H.movement_eastwest = 0
	S.driver = null
	P = sea_passage_start(null, S, H, far)
	P.helm_left_at = world.time - 201
	P.helm_look_at = 0
	naval_check(!P.helm_watch() && !S.passage, "with nobody there or at the wheel it ends")
	S.steer_any_driver = FALSE
	naval_lie_still(S)

	// An engine fitted but not running: her sails drive her, so she tacks into the wind and anchors at the end.
	map.winddirection = "West"
	S.engine = new /obj/structure/engine/internal/diesel(get_turf(W))
	S.engine.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/steer_tank = new(get_turf(W))
	steer_tank.anchored = TRUE
	steer_tank.reagents.add_reagent("diesel", 100, safety = TRUE)
	S.engine.fueltank = steer_tank
	S.engine.on = FALSE
	S.speeds = 3
	S.speedlist = list(12, 8, 6)
	S.moving = TRUE
	P = sea_passage_start(null, S, H, far)
	naval_check(P && P.under_sail && P.points.len > 1 && P.anchors_at_end(), "with her engine off she tacks up to a spot in the wind's eye and anchors there ([P ? P.points.len : "no"] legs)")
	S.engine.on = TRUE
	P.update()
	naval_check(S.passage == P && !P.under_sail && P.points.len == 1 && !P.anchors_at_end() && S.steer_goal == P.points[1], "her engine started, she steers straight for it and only stops ([P.points.len] legs)")
	S.engine.on = FALSE
	P.update()
	naval_check(S.passage == P && P.under_sail && P.points.len > 1, "and stopped again, she tacks ([P.points.len] legs)")
	P.arrive()
	naval_check(S.anchor && !S.moving && !S.passage, "at the end she drops anchor")
	S.currentspeed = 0
	S.passage_go(2)
	naval_check(!S.anchor && S.moving && S.currentspeed < 2, "and sets off again at the pace of her sails, not a gear of her engine ([S.currentspeed])")
	naval_lie_still(S)
	S.engine.on = TRUE
	S.moving = TRUE
	P = sea_passage_start(null, S, H, far)
	P.arrive()
	naval_check(!S.anchor && !S.moving && !S.passage, "under engine she only stops there")
	qdel(S.engine)
	S.engine = null
	map.winddirection = "East"
	naval_lie_still(S)

/// A body that steps while a swing draws him round with her has his arc laid again from where he now stands.
/// Her parts stop gliding just before a quarter turn, but never on a tick she crosses a tile line: the client then drew her half a tile ahead for one picture.
/proc/steer_ahead_checks(obj/structure/vehicleparts/axis/ship/S)
	var/datum/vehicle_offset/O = S.offset_mover
	var/obj/structure/vehicleparts/frame/F = locate() in S.components
	var/list/was = list(O.ox, O.oy, O.rest_x, O.rest_y, S.steer_float, S.steer_heading, S.steer_last, F.animate_movement)
	O.rest_x = 0
	O.rest_y = 0
	O.oy = 0
	S.steer_rolls = 4
	S.steer_float = 90
	O.ox = 13
	naval_check(S.steer_crosses(1), "4 pixels short of a tile line, 4 a pulse, she crosses in the pulse under way")
	O.ox = 9
	naval_check(!S.steer_crosses(1) && S.steer_crosses(2), "a pulse further back she crosses in the next")
	O.ox = -16
	naval_check(!S.steer_crosses(2), "just over a line she does not cross it again")
	S.steer_rolls = 0
	O.ox = 15
	naval_check(!S.steer_crosses(2), "lying still she crosses nothing")
	F.animate_movement = SLIDE_STEPS
	glide_jumping = null
	S.steer_turn_ahead()
	naval_check(F.animate_movement == NO_STEPS, "otherwise her parts stop gliding before the turn")
	glide_jump_give_back()
	naval_check(F.animate_movement == NO_STEPS, "for the whole of that tick")
	for (var/atom/movable/A in glide_jumping)
		var/list/noted = glide_jumping[A]
		noted[2] -= world.tick_lag
	glide_jump_give_back()
	naval_check(F.animate_movement == SLIDE_STEPS, "and glide again a tick later")
	S.steer_turn_ahead(world.tick_lag)
	for (var/atom/movable/A in glide_jumping)
		var/list/noted = glide_jumping[A]
		noted[2] -= world.tick_lag
	glide_jump_give_back()
	naval_check(F.animate_movement == NO_STEPS, "with a pulse only every second tick they hold still until her next one")
	F.animate_movement = SLIDE_STEPS
	glide_jumping = null
	swing_join_checks(S, F)
	O.ox = was[1]
	O.oy = was[2]
	O.rest_x = was[3]
	O.rest_y = was[4]
	S.steer_float = was[5]
	S.steer_heading = was[6]
	S.steer_last = was[7]
	F.animate_movement = was[8]
	// A swing is drawn to where her heading is to be when it ends.
	var/list/held = list(S.steer_tilt, S.steer_swing_until, S.steer_settles, S.rudder, S.steer_align, S.steer_goal)
	S.steer_goal = null
	S.steer_align = null
	S.rudder = 2
	naval_check(abs(S.steer_turns_in(20) - 30) < 0.1, "hard over she turns 30 degrees in 2 seconds ([S.steer_turns_in(20)])")
	S.rudder = 0
	S.steer_heading = dir2angle(S.dir)
	S.steer_float = S.steer_heading
	naval_check(!S.steer_turns_in(20), "none with the rudder amidships")
	S.steer_align = orbit_heading_normal(S.steer_heading + 10)
	naval_check(S.steer_turns_in(100) > 0 && S.steer_turns_in(100) <= 40, "told to come round to a side she turns no further than that ([S.steer_turns_in(100)])")
	S.steer_align = null
	// Her heading did not come so far.
	S.steer_swing_until = 0
	S.steer_settles = TRUE
	S.steer_settle_next = 0
	S.steer_draw_body(4)
	S.steer_draw()
	naval_check(S.steer_tilt == 3 && S.steer_settles, "drawn 4 degrees past her heading at a swing's end she comes back one, not all at once ([S.steer_tilt])")
	S.steer_draw()
	naval_check(S.steer_tilt == 3, "and no more in that tick")
	for (var/k = 1 to 4)
		S.steer_settle_next = 0
		S.steer_draw()
	naval_check(S.steer_tilt == 0 && !S.steer_settles, "until she lies on it ([S.steer_tilt])")
	S.steer_draw_body(held[1])
	S.steer_swing_until = held[2]
	S.steer_settles = held[3]
	S.rudder = held[4]
	S.steer_align = held[5]
	S.steer_goal = held[6]
	S.steer_float = was[5]
	S.steer_heading = was[6]

/// What is put down on her deck in the middle of a swing goes on with it, from where the deck is drawn.
/proc/swing_join_checks(obj/structure/vehicleparts/axis/ship/S, obj/structure/vehicleparts/frame/F)
	var/list/swings = deck_swings
	deck_swings = null
	var/list/drawn = S.steer_drawn
	var/list/drawn_set = S.steer_drawn_set
	var/tilt = S.steer_tilt
	S.steer_tilt = 0
	var/obj/item/early = new /obj/item(F.loc)
	var/list/was_at = list()
	for (var/atom/movable/A in S.components)
		was_at[A] = A.loc
	was_at[early] = early.loc
	deck_swing_begin(was_at, 90, 20, 10, F.x + F.step_x / 32 - 3, F.y + F.step_y / 32)
	var/datum/deck_swing/W = deck_swings && deck_swings.len ? deck_swings[1] : null
	naval_check(W && W.anchor, "a swing of her deck is noted while it is drawn")
	W.swing_began = world.time - 10
	var/obj/item/late = new /obj/item(F.loc)
	var/obj/item/ashore = new /obj/item(locate(5, 5, 2))
	var/rest_x = late.pixel_x
	var/rest_y = late.pixel_y
	deck_swing_join(late)
	deck_swing_join(ashore)
	naval_check(W.parts[late] && !W.parts[ashore], "a thing put down on her deck joins it, one put down ashore does not")
	naval_check(late.pixel_x == rest_x && late.pixel_y == rest_y && late.step_x == F.step_x && late.step_y == F.step_y, "and comes to rest square on its tile ([late.pixel_x],[late.pixel_y])")
	W.parts[early] = "as it was"
	deck_swing_join(early)
	naval_check(W.parts[early] == "as it was", "what was aboard as it began is left to swing as it does")
	deck_swing_join(early, TRUE)
	naval_check(W.parts[early] == early.loc, "unless somebody put it down again since")
	var/obj/item/after = new /obj/item(F.loc)
	W.swing_began = world.time - 30
	deck_swing_join(after)
	naval_check(!W.parts[after], "once the swing is over nothing joins it")
	deck_swing_over(W)
	naval_check(!length(deck_swings), "and it is forgotten")
	for (var/obj/item/I in list(early, late, ashore, after))
		qdel(I)
	deck_swings = swings
	S.steer_drawn = drawn
	S.steer_drawn_set = drawn_set
	S.steer_tilt = tilt

/// Her sides change over from the old look to the new while she swings round, both lying as the side lies.
/proc/swing_fade_checks()
	var/obj/structure/railing/built/gunwale/rail = new(locate(3, 3, 2))
	rail.dir = NORTH
	var/image/before = swing_fade_picture(rail, rail, WEST)
	swing_fade_turn(before, null, -90, 90, 20, 3)
	var/image/now = swing_fade_picture(rail, rail, NORTH)
	var/list/angles = list()
	for (var/k = 0 to 3)
		var/matrix/T = matrix()
		T.Turn(-90 * (3 - k) / 3 + 90)
		angles += round(arctan(T.a, T.b), 1)
	naval_check(before.dir == WEST && now.dir == NORTH && before.loc == rail && !before.override && before.plane == GAME_PLANE, "a rail coming round has a picture of its old look and one of its new")
	naval_check(angles[1] == 0 && angles[4] == 90 && round(arctan(before.transform.a, before.transform.b), 1) == 90, "the old look starts where it was drawn and ends lying along the rail ([jointext(angles, ",")])")
	naval_check(rail.view_turns_itself() && !rail.view_stands(), "a turned view leaves a gunwale to the client, as it does her hull")
	swing_fades = list()
	swing_fades[rail] = list()
	swing_fade_end(rail, list())
	naval_check(rail in swing_fades, "an earlier swing's end does not take a later one's pictures")
	swing_fade_end(rail)
	naval_check(!swing_fades || !(rail in swing_fades), "its own does")
	var/obj/effect/hull_shape/side = hull_shape_effect(list("w_side|[NORTH]"))
	naval_check(length(side.pieces) == 1, "a hull piece knows what it was made of")
	// The hull effect is shared by every tile with the same pieces: while its look changes, the frame wears one of its own.
	var/obj/structure/vehicleparts/frame/ship/F = new(locate(3, 4, 2))
	F.vis_contents += side
	F.hull_shape_swung(90, 20, 3)
	naval_check(side in F.vis_contents, "with nobody watching a frame keeps the shared hull")
	var/obj/effect/hull_shape/own = new(null)
	own.pieces = side.pieces
	F.vis_contents -= side
	F.vis_contents += own
	var/list/deck = list("3,4" = F)
	own.pieces = hull_shape_pieces(deck, 3, 4, F.dir, F.hull_shape_look(), F.hull_shape_ramp())
	hull_shape_dress(deck, F.dir)
	naval_check(own in F.vis_contents, "her hull drawn again in the middle of a swing leaves the piece that is changing")
	own.pieces = side.pieces
	F.hull_shape_swung_end(own)
	naval_check((side in F.vis_contents) && !(own in F.vis_contents), "a frame wears the shared hull again after the swing")
	F.hull_shape_swung_end(own)
	naval_check(length(F.vis_contents) == 1, "and only one")
	qdel(F)
	var/obj/structure/voyage/anchor/anchor = new(locate(3, 4, 2))
	naval_check(isnull(turn_swing_was_dir(anchor)) && !turn_swing_one_picture(rail), "an anchor has one picture for every facing and only leans in a swing; a rail has four")
	qdel(anchor)
	qdel(rail)

/// A rail standing off its tile, as a deck under way carries it: someone a little out of line walks along it, and cannot walk into it.
/proc/naval_rail_checks()
	for (var/off in list(1, 10))
		var/mob/living/human/naval_probe/walker = new(locate(8, 8, 2))
		walker.human_subtile_enabled = TRUE
		walker.human_subtile_offset_owned = TRUE
		walker.step_x = 6
		walker.step_y = 5 - off
		var/obj/structure/railing/built/gunwale/rail = new(locate(9, 7, 2))
		rail.dir = SOUTH
		rail.step_x = 6
		rail.step_y = 5
		var/list/from = steer_px(walker)
		walker.human_subtile_travel(get_step(walker, EAST), EAST, world.time + 4)
		var/list/reached = steer_px(walker)
		naval_check(reached[1] - from[1] == 26 && reached[2] == from[2], "[off] pixels out of line beside a gunwale under way, a sailor walks along it ([reached[1] - from[1]],[reached[2] - from[2]])")
		rail.dir = WEST
		walker.loc = locate(8, 7, 2)
		walker.step_x = 6
		walker.step_y = 5
		from = steer_px(walker)
		walker.human_subtile_travel(get_step(walker, EAST), EAST, world.time + 4)
		reached = steer_px(walker)
		naval_check(reached[1] == from[1], "and is stopped by one across his way ([reached[1] - from[1]])")
		qdel(walker)
		qdel(rail)

/proc/naval_walker_swing_checks()
	var/mob/living/human/naval_probe/walker = new(locate(60, 20, 2))
	turn_swing(walker, 55, 20, 90, 40, FALSE, 2)
	var/list/arc = walker.turn_swing_arc
	naval_check(arc && arc[6] == 5 && arc[7] == 0 && arc[3] == 3, "a swing records the arc it draws a body round ([arc ? arc[6] : null],[arc ? arc[7] : null], [arc ? arc[3] : null] pieces)")
	var/list/at_start = turn_swing_arc_at(arc, 0)
	var/list/expect = turn_swing_offset(5, 0, -90)
	naval_check(at_start[1] == arc[4] + round(expect[1] * 32, 1) && at_start[2] == arc[5] + round(expect[2] * 32, 1), "it starts drawn where she stood a quarter back ([at_start[1]],[at_start[2]])")
	// He steps a tile further from the pivot, part-way through.
	walker.loc = locate(61, 20, 2)
	walker.turn_swing_walked()
	naval_check(arc[6] == 6 && arc[7] == 0 && arc[9] == 61 * 32 + walker.step_x, "a step taken in the swing lays his arc from where he now stands ([arc[6]],[arc[7]])")
	var/list/redrawn = turn_swing_arc_at(arc, 0)
	var/list/expect2 = turn_swing_offset(6, 0, -90)
	naval_check(redrawn[1] == arc[4] + round(expect2[1] * 32, 1), "drawn a quarter back from his new place at the start ([redrawn[1]])")
	var/list/P = turn_swing_progress(world.time, 40, 3)
	naval_check(P && P[1] == 0 && length(P[2]) == 3, "a swing just begun has its three pieces to run")
	naval_check(!turn_swing_progress(world.time - 40, 40, 3), "and none once its time is over")
	// The step's slide is drawn along the deck as it is drawn: he starts it where he was drawn before the step, not a tile off to one side.
	var/list/before_step = turn_swing_arc_at(arc, 0.5)
	arc[6] += 1
	var/list/after_step = turn_swing_arc_at(arc, 0.5, -32, 0)
	naval_check(abs(after_step[1] + 32 - before_step[1]) <= 1 && abs(after_step[2] - before_step[2]) <= 1, "a tile step in the swing starts drawn where he stood ([before_step[1]],[before_step[2]] to [after_step[1] + 32],[after_step[2]])")
	var/list/walk_keys = turn_swing_walk_keys(arc, turn_swing_progress(world.time - 10, 40, 3), -32, 0, 5)
	var/list/last_key = walk_keys[walk_keys.len]
	var/keys_time = 0
	for (var/list/key in walk_keys)
		keys_time += key[3]
	naval_check(abs(keys_time - 30) < 0.01 && last_key[1] == arc[4] && last_key[2] == arc[5], "and closes it while the swing runs out on time ([keys_time] ds, to [last_key[1]],[last_key[2]])")
	walk_keys = turn_swing_walk_keys(arc, turn_swing_progress(world.time - 38, 40, 3), -32, 0, 5)
	last_key = walk_keys[walk_keys.len]
	keys_time = 0
	for (var/list/key in walk_keys)
		keys_time += key[3]
	naval_check(abs(keys_time - 5) < 0.01 && last_key[1] == arc[4] && last_key[2] == arc[5], "a slide that outlasts the swing still ends on his place ([keys_time] ds)")
	// In a turned view the slide runs over the map, and a camera takes it as its own screen shows it.
	walker.craft_drawn_until = 0
	walker.pixel_x = 3
	var/list/had_turned = sun_shadow_turned_clients
	sun_shadow_turned_clients = null
	walker.craft_drawn_until = 0
	walker.turn_swing_arc = null
	var/north_up = walker.step_lag_drawn(-32, 0, 5)
	sun_shadow_turned_clients = list("a turned view")
	var/turned_up = walker.step_lag_drawn(-32, 0, 5)
	sun_shadow_turned_clients = had_turned
	var/list/east_up = step_lag_screen(-32, 0, EAST)
	naval_check(!north_up && turned_up && walker.pixel_x == 3 && !walker.pixel_w, "a turned view draws a step's slide over the map and leaves him on his place ([walker.pixel_x], [walker.pixel_w])")
	naval_check(east_up[1] == 0 && east_up[2] == -32, "with east up a slide from the west comes from the bottom of the screen ([east_up[1]],[east_up[2]])")
	qdel(walker)

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		initialize_chemical_reagents()
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
