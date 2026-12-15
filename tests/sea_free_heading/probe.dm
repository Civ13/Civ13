// Headless prototype of free-rotation sailing (code/modules/naval/sea_free_heading.dm).
// It checks the helm and view rules, sails a real landing craft's helm model
// through a voyage, and, when CIV13_PROBE_RENDER_DIR names a directory, writes
// what tests/sea_free_heading/build_frames.py needs to draw the crew's and the
// shore's view of it: the sea and island (world.png), the assembled ship from
// above (ship.png), a sailor (sailor.png) and one line of state per frame
// (frames.json). It is evidence for review, not a gameplay test.
//
// Run: CIV13_PROBE_RENDER_DIR=/tmp/sea python3 tests/ecology_spawning/run_linux.py . tests/sea_free_heading/probe.dm 600
/world
	hub = ""
	visibility = 0
	maxx = 72
	maxy = 64
	maxz = 1
	fps = 20
	turf = /turf/floor/beach/water/deep/saltwater
	area = /area/caribbean/nomads/ocean

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/sea_free_heading_probe/New()
	map = src

/mob/living/human/sea_free_heading_probe/human_subtile_authority(client/owner)
	return TRUE

#define SFH_STAGE_X 2
#define SFH_STAGE_Y 2
#define SFH_DT 0.25

var/sea_free_heading_checks = 0

/proc/sfh_assert(ok, label)
	sea_free_heading_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/sfh_near(a, b, tolerance = 0.01)
	return abs(a - b) <= tolerance

/proc/sfh_dir()
	var/dir = world.GetConfig("env", "CIV13_PROBE_RENDER_DIR")
	return length(dir) ? dir : null

// ---------------------------------------------------------------- renderer
// Atoms drawn from their own appearance (as tests/visible_connections/render.dm),
// people flattened from their body and clothes (as tests/vehicle_decks/render.dm).

/proc/sfh_icon(X, inherited_color)
	var/f = X:icon
	var/s = X:icon_state ? X:icon_state : ""
	if (!f || !(s in icon_states(f)))
		return null
	var/icon/I = null
	if (X:dir && X:dir != SOUTH)
		I = icon(f, s, X:dir, 1)
		if (!I || !length(icon_states(I)))
			I = null
	if (!I)
		I = icon(f, s, SOUTH, 1)
		if (!I || !length(icon_states(I)))
			I = icon(f, s, null, 1)
	var/c = X:color
	if (!c && !(X:appearance_flags & RESET_COLOR))
		c = inherited_color
	if (istext(c))
		I.Blend(c, ICON_MULTIPLY)
	return I

/proc/sfh_person(mob/living/human/H)
	var/icon/flat = icon(H.stand_icon, null, H.dir, 1)
	for (var/image/I in H.overlays_standing)
		if (!I || !I.icon)
			continue
		var/s = I.icon_state ? I.icon_state : ""
		if (s in icon_states(I.icon))
			flat.Blend(icon(I.icon, s, H.dir, 1), ICON_OVERLAY, 1 + I.pixel_x, 1 + I.pixel_y)
	return flat

/proc/sfh_add(list/parts, X, layer, px, py, c)
	var/entry = list(layer, X, px, py, c)
	var/i = 1
	while (i <= parts.len && parts[i][1] <= layer)
		i++
	parts.Insert(i, null)
	parts[i] = entry

/proc/sfh_collect(list/parts, atom/A, px, py, order)
	if (ishuman(A))
		sfh_add(parts, sfh_person(A), A.layer + order, px, py, null)
		return
	var/c = istext(A.color) ? A.color : null
	var/base = A.layer + order
	var/n = 0
	for (var/U in A.underlays)
		sfh_add(parts, U, U:layer > 0 ? U:layer : base - 0.00001 * (A.underlays.len - n++), px + A.pixel_x, py + A.pixel_y, c)
	sfh_add(parts, A, base, px, py, null)
	n = 0
	for (var/O in A.overlays)
		sfh_add(parts, O, O:layer > 0 ? O:layer : base + 0.00001 * ++n, px + A.pixel_x, py + A.pixel_y, c)

/// Renders the block into name.png; with_turfs FALSE leaves the ground clear so the block can be laid over another picture.
/proc/sfh_render(x1, y1, x2, y2, name, with_turfs = TRUE, margin = 0, skip_turf = null)
	var/dir = sfh_dir()
	if (!dir)
		return FALSE
	var/icon/canvas = icon('icons/32x32.dmi', "nothing")
	canvas.Scale((x2 - x1 + 1 + margin * 2) * 32, (y2 - y1 + 1 + margin * 2) * 32)
	var/list/parts = list()
	var/order = 0
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		var/tx = (T.x - x1 + margin) * 32
		var/ty = (T.y - y1 + margin) * 32
		if (with_turfs && !(skip_turf && T.type == skip_turf))
			sfh_collect(parts, T, tx, ty, -100)
		for (var/atom/movable/AM in T)
			if (AM.invisibility || (!AM.icon && !ishuman(AM)))
				continue
			sfh_collect(parts, AM, tx, ty, 0.0000001 * ++order)
	for (var/list/P in parts)
		var/flat = isicon(P[2])
		var/icon/I = flat ? icon(P[2]) : sfh_icon(P[2], P[5])
		if (I)
			canvas.Blend(I, ICON_OVERLAY, P[3] + (flat ? 0 : P[2]:pixel_x) + 1, P[4] + (flat ? 0 : P[2]:pixel_y) + 1)
	if (!fcopy(canvas, "[dir]/[name].png"))
		return FALSE
	return TRUE

// ---------------------------------------------------------------- scene

/proc/sfh_sailor(turf/T)
	var/mob/living/human/sea_free_heading_probe/H = new(T)
	H.stat = CONSCIOUS
	H.h_style = "Short Hair"
	H.equip_to_slot_or_del(new /obj/item/clothing/under/medieval(H), slot_w_uniform)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/medieval(H), slot_shoes)
	H.update_hair(0)
	H.regenerate_icons()
	return H

/proc/sfh_island(cx, cy, r)
	for (var/turf/T in block(locate(cx - r - 2, cy - r - 2, 1), locate(cx + r + 2, cy + r + 2, 1)))
		var/d = sqrt((T.x - cx) ** 2 + ((T.y - cy) * 1.3) ** 2)
		if (d <= r - 2)
			T.ChangeTurf(/turf/floor/grass/jungle)
		else if (d <= r)
			T.ChangeTurf(/turf/floor/beach/sand)
		else if (d <= r + 1.5)
			T.ChangeTurf(/turf/floor/beach/water/shallowsaltwater)
	for (var/list/at in list(list(0, 0), list(-2, 1), list(2, -1), list(1, 2)))
		new /obj/structure/wild/tree/live_tree(locate(cx + at[1], cy + at[2], 1))

/// Assembles the landing craft at the staging corner, bow to the south as its plan lays it (as tests/vehicle_decks does for a tank), and returns its axis.
/proc/sfh_ship()
	var/obj/effects/premadevehicles/ship/lc13/plan = new(null, TRUE)
	for (var/coords in plan.tocreate)
		var/list/C = splittext(coords, ",")
		for (var/partpath in plan.tocreate[coords])
			if (!ispath(partpath, /obj/item))
				new partpath(locate(SFH_STAGE_X - 1 + text2num(C[1]), SFH_STAGE_Y - 1 + text2num(C[2]), 1))
	var/axis_type = plan.axis
	qdel(plan)
	var/obj/structure/vehicleparts/axis/A = new axis_type(locate(SFH_STAGE_X, SFH_STAGE_Y, 1))
	var/why = A.assemble(SOUTH)
	sfh_assert(isnull(why), "ship_assembled ([why])")
	for (var/obj/structure/vehicleparts/frame/F in block(locate(SFH_STAGE_X, SFH_STAGE_Y, 1), locate(SFH_STAGE_X + 2, SFH_STAGE_Y + 4, 1)))
		F.update_icon()
	return A

// ---------------------------------------------------------------- rule checks

/proc/sfh_checks()
	// Headings and quarters.
	sfh_assert(sea_heading_normal(-30) == 330 && sea_heading_normal(720) == 0, "heading_normal")
	sfh_assert(sea_heading_fold(270) == -90 && sea_heading_fold(180) == 180, "heading_fold")
	sfh_assert(sea_heading_quarter_dir(44) == NORTH && sea_heading_quarter_dir(46) == EAST && sea_heading_quarter_dir(316) == NORTH && sea_heading_quarter_dir(225.5) == WEST, "quarter_dir")
	sfh_assert(sfh_near(sea_heading_leftover(30), 30) && sfh_near(sea_heading_leftover(100), 10) && sfh_near(sea_heading_leftover(350), -10), "leftover")
	// The view: the ship is square on screen facing the pick, whatever her heading.
	for (var/heading in list(0, 17, 90, 133, 271.5))
		for (var/picked in list(0, 90, 180, 270))
			var/up = sea_view_up_bearing(heading, picked)
			// The ship's bow drawn on screen: heading less the bearing of screen-up.
			sfh_assert(sfh_near(sea_heading_normal(heading - up), picked), "ship_square_[heading]_[picked]")
			// The quarter by client.dir and the plane's leftover make the whole world turn.
			var/whole = sea_heading_fold(-dir2angle(sea_view_client_dir(up)) + sea_view_plane_turn(up))
			sfh_assert(sfh_near(whole, sea_view_world_turn(up)), "turn_split_[heading]_[picked]")
			sfh_assert(abs(sea_view_plane_turn(up)) <= 45, "plane_turn_small_[heading]_[picked]")
	// No pick puts north up unless the ship herself points a cardinal at it.
	sfh_assert(sea_view_up_bearing(17, 0) == 17 && sea_view_up_bearing(17, 90) == 287, "north_hidden")
	// Keys follow the screen: W moves the way screen-up points, D a quarter clockwise of it.
	sfh_assert(sfh_near(sea_view_key_bearing(17, NORTH), 17) && sfh_near(sea_view_key_bearing(17, EAST), 107) && sfh_near(sea_view_key_bearing(17, WEST), 287), "keys_follow_view")
	var/list/step = sea_view_step(90, 10)
	sfh_assert(sfh_near(step[1], 10) && sfh_near(step[2], 0), "step_vector")
	sfh_assert(sea_view_pick_turned(0, -1) == 270 && sea_view_pick_turned(270, 1) == 0, "pick_turns")
	// Leaving the vehicle: at sea the angle stays, on land the view goes north-up.
	var/datum/sea_view/V = new
	V.picked = 90
	sfh_assert(sfh_near(V.up_bearing(TRUE, 40, TRUE), 310), "aboard_bearing")
	sfh_assert(sfh_near(V.up_bearing(FALSE, 0, TRUE), 310), "swimmer_keeps_angle")
	sfh_assert(V.up_bearing(FALSE, 0, FALSE) == 0 && isnull(V.held), "land_north_up")
	sfh_assert(sea_view_offset_forced(TRUE, 0) && sea_view_offset_forced(FALSE, 17) && !sea_view_offset_forced(FALSE, 90), "offset_forced")
	// Walking aboard: a deck spot keeps its place on the ship through steps and quarter turns.
	for (var/facing in list(NORTH, EAST, SOUTH, WEST))
		for (var/list/off in list(list(1, 3), list(-2, 0), list(0, -4)))
			var/list/local = sea_deck_local(off[1], off[2], facing)
			var/list/back = sea_deck_world(local[1], local[2], facing)
			sfh_assert(back[1] == off[1] && back[2] == off[2], "deck_round_trip_[facing]")
	// The bow tile of a ship facing north is ahead of her origin; after she turns east it lies to the east.
	var/list/bow = sea_deck_local(0, 2, NORTH)
	var/list/turned = sea_deck_world(bow[1], bow[2], EAST)
	sfh_assert(bow[1] == 2 && bow[2] == 0 && turned[1] == 2 && turned[2] == 0, "deck_spot_turns_with_ship")
	// The helm: no way, no turn (unless oars); full way turns at the full rate; the keel bleeds off slip.
	var/datum/sea_helm/helm = new
	helm.heading = 30
	helm.rudder = 1
	sfh_assert(helm.turn_rate() == 0, "no_way_no_turn")
	helm.at_rest_turn = 3
	sfh_assert(sfh_near(helm.turn_rate(), 3), "oars_turn_at_rest")
	helm.at_rest_turn = 0
	helm.rudder = 0
	helm.drive = 12
	for (var/i in 1 to 160)
		helm.advance(SFH_DT)
	sfh_assert(helm.way() > 24 && sfh_near(helm.heading, 30), "under_way_straight")
	sfh_assert(sfh_near(arctan(helm.py, helm.px), 30, 0.5), "runs_along_heading")
	helm.rudder = 1
	var/before = helm.heading
	helm.advance(1)
	sfh_assert(sfh_near(helm.heading - before, 9, 0.2), "full_rudder_rate")
	qdel(helm)

// ---------------------------------------------------------------- voyage

/proc/sfh_voyage()
	var/list/frames = list()
	var/datum/sea_helm/helm = new
	helm.heading = 30
	helm.drive = 12
	var/datum/sea_view/view = new
	var/start_x = 22 * 32
	var/start_y = 20 * 32
	var/swimming = FALSE
	var/swim_x = 0
	var/swim_y = 0
	var/key = null
	var/note = ""
	var/t = 0
	for (var/f in 0 to 239)
		t = f * SFH_DT
		note = ""
		if (t < 8)
			helm.rudder = 0
			note = "Under way, rudder amidships"
		else if (t < 20)
			helm.rudder = 1
			note = "Hard to starboard"
		else if (t < 26)
			helm.rudder = 0
			note = "Rudder amidships"
		else if (t < 36)
			if (t == 26)
				view.picked = sea_view_pick_turned(view.picked, 1)
			helm.rudder = -0.6
			note = "View turned: ship now shown facing right. Port rudder"
		else if (t < 40)
			if (t == 36)
				view.picked = 0
			helm.rudder = 0
			helm.drive = 0
			note = "View back to bow-up. Engine stopped, coasting"
		else
			if (!swimming)
				swimming = TRUE
				swim_x = start_x + helm.px - 40 * cos(helm.heading)
				swim_y = start_y + helm.py + 40 * sin(helm.heading)
			key = t < 46 ? NORTH : (t < 51 ? EAST : null)
			note = key ? "Sailor over the side, camera keeps its angle. [key == NORTH ? "W swims up the screen" : "D swims right on the screen"]" : "Sailor treading water"
		helm.advance(SFH_DT)
		var/up = view.up_bearing(!swimming, helm.heading, TRUE)
		if (swimming && key)
			var/list/s = sea_view_step(sea_view_key_bearing(up, key), 24 * SFH_DT)
			swim_x += s[1]
			swim_y += s[2]
		frames += list(list(
			"t" = t,
			"ship_x" = start_x + helm.px,
			"ship_y" = start_y + helm.py,
			"heading" = helm.heading,
			"picked" = view.picked,
			"up" = up,
			"client_dir" = dir2text(sea_view_client_dir(up)),
			"plane_turn" = sea_view_plane_turn(up),
			"body_dir" = dir2text(sea_heading_quarter_dir(helm.heading)),
			"leftover" = sea_heading_leftover(helm.heading),
			"swimming" = swimming,
			"swim_x" = swim_x,
			"swim_y" = swim_y,
			"way" = helm.way(),
			"note" = note))
	sfh_assert(frames.len == 240, "voyage_frames")
	sfh_assert(sea_heading_normal(helm.heading) > 60 && sea_heading_normal(helm.heading) < 120, "voyage_turned")
	var/dir = sfh_dir()
	if (dir)
		fdel("[dir]/frames.json")
		text2file(json_encode(list("frames" = frames, "ship_sprite_heading" = 180, "ship_centre" = list(1.5 * 32, 2.5 * 32), "sailor_on_ship" = list(1.5 * 32, 3.5 * 32))), "[dir]/frames.json")
	return frames

/proc/sfh_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.nanomanager = new /datum/nanomanager
	movementMachine = new
	map = new /obj/map_metadata/sea_free_heading_probe
	sfh_checks()
	var/obj/structure/vehicleparts/axis/A = sfh_ship()
	sfh_assert(A && A.components.len >= 15, "ship_parts")
	sfh_island(34, 33, 5)
	if (sfh_dir())
		// The ship alone: people aboard are drawn upright over her, as a client draws them.
		sfh_render(SFH_STAGE_X, SFH_STAGE_Y, SFH_STAGE_X + 2, SFH_STAGE_Y + 4, "ship", FALSE)
		var/mob/living/human/H = sfh_sailor(locate(SFH_STAGE_X + 10, SFH_STAGE_Y + 1, 1))
		sfh_render(SFH_STAGE_X + 10, SFH_STAGE_Y + 1, SFH_STAGE_X + 10, SFH_STAGE_Y + 1, "sailor", FALSE)
		qdel(H)
		// The sea without the staging corner: everything from x 8 up.
		sfh_render(8, 1, world.maxx, world.maxy, "world", TRUE)
		// The same without the open-sea tiles, to lay over the sea backdrop (plan section 6).
		sfh_render(8, 1, world.maxx, world.maxy, "world_land", TRUE, 0, /turf/floor/beach/water/deep/saltwater)
	sfh_voyage()

/world/New()
	OpenPort("none")
	var/error = null
	try
		sfh_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	world.log << "sea_free_heading checks=[sea_free_heading_checks] [error ? "FAIL [error]" : "PASS"]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	del(world)

#undef SFH_STAGE_X
#undef SFH_STAGE_Y
#undef SFH_DT
