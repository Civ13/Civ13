// The tilted view (code/modules/free_view/tilt.dm, solid.dm) without a client: where raised pieces meet the ground, the
// drawing order, which furniture has a shape and what is cut away.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf/floor/grass

/obj/map_metadata/tilt_probe/New()
	map = src

var/tilt_failures = 0
var/tilt_runtime_error = FALSE

/proc/tilt_check(condition, label)
	if (!condition)
		tilt_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	tilt_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/mob/living/human/tilt_probe/New()
	return

/obj/effect/dance_rig/tilt_probe/New()
	return

/obj/effect/dance_rig/tilt_probe/Destroy(force = FALSE)
	return QDEL_HINT_QUEUE

/obj/effect/limb_between/tilt_probe/New()
	return

/obj/effect/limb_between/tilt_probe/Destroy(force = FALSE)
	return QDEL_HINT_QUEUE

/obj/effect/limb_rig/tilt_probe/New()
	return

/obj/effect/limb_rig/tilt_probe/Destroy(force = FALSE)
	return QDEL_HINT_QUEUE

/// Returns where matrix M takes the point (x, y).
/proc/tilt_point(matrix/M, x, y)
	return list(M.a * x + M.b * y + M.c, M.d * x + M.e * y + M.f)

/proc/tilt_near(list/a, list/b)
	return abs(a[1] - b[1]) < 0.01 && abs(a[2] - b[2]) < 0.01

/// The ground's matrix in a view off degrees off its quarter.
/proc/tilt_ground(off)
	var/matrix/G = orbit_map_turn_matrix(-off)
	G.Scale(1, TILT_SQUASH)
	return G

// Stands in for a player's client, as far as a picture of one thing asks it.
/datum/tilt_probe_owner
	var/view_squash = TILT_SQUASH
	var/film_camera = null
	var/hud_edit_mode = FALSE
	var/view = "15x15"
	var/atom/eye = null
	var/hard = FALSE
	var/mob/mob = null
	var/list/images = list()
	var/datum/los_presenter/los_presenter = null
	var/list/creature_depth_shown = null
	var/list/item_pile_images = null
	var/datum/map_turn/orbit_map_turn = null
	var/list/roofs_hidden = null
	var/list/roofs_lifted = null
	var/ckey = "probe"
	var/pixel_x = 0
	var/pixel_y = 0

/datum/tilt_probe_owner/proc/is_preference_enabled(preference)
	return preference == /datum/client_preference/turned_view_hard && hard

/datum/tilt_probe_owner/proc/creature_depth_top()
	return NORTH

/datum/tilt_probe_owner/proc/creature_depth_refresh()
	return

// Counts how often it is to be told again what is hidden upstairs.
/mob/living/human/tilt_probe/guest
	var/told_again = 0

/mob/living/human/tilt_probe/guest/loft_under_sight_resend_soon()
	told_again++

// Notes which half of its fade it is asked for.
/datum/storey_climb/tilt_probe
	var/asked = null

/datum/storey_climb/tilt_probe/fade_keys(out = TRUE, in_ = TRUE)
	asked = "[!!out] [!!in_]"
	return ..()

/proc/tilt_checks()
	// ---- Joined to the ground ----
	for (var/off in list(-40, 0, 25, 45))
		var/matrix/ground = tilt_ground(off)
		// The front of a wall on this tile: its lower corners are the tile's own, its upper ones a storey straight up from them.
		var/matrix/front = tilt_matrix("front", off, TILT_SQUASH, 0, TILT_STOREY) * ground
		var/list/corner = tilt_point(ground, 16, -16)
		tilt_check(tilt_near(tilt_point(front, 16, -16), corner), "off [off], a wall's front stands on the tile's edge")
		tilt_check(tilt_near(tilt_point(front, 16, 16), list(corner[1], corner[2] + TILT_STOREY)), "off [off], and goes straight up from it")
		var/matrix/right = tilt_matrix("right", off, TILT_SQUASH, 0, TILT_STOREY) * ground
		tilt_check(tilt_near(tilt_point(right, -16, 16), tilt_point(front, 16, 16)), "off [off], its right side meets its front")
		var/matrix/top = tilt_matrix("top", off, TILT_SQUASH, TILT_STOREY, 0) * ground
		tilt_check(tilt_near(tilt_point(top, 16, -16), tilt_point(front, 16, 16)), "off [off], and its top lies on both")
		// A table's top 9 pixels over the same tile, and the skirt under its edge.
		var/matrix/flat = tilt_face_matrix(list(0, 0, 1, 0, 0, 1), off, TILT_SQUASH, 9, 0) * ground
		var/matrix/skirt = tilt_face_matrix(list(0, -16, 1, 0), off, TILT_SQUASH, 0, 9) * ground
		tilt_check(tilt_near(tilt_point(flat, -16, -16), tilt_point(skirt, -16, 16)), "off [off], a table's skirt meets its top")
		// Someone upstairs: a storey straight up from where they would stand on the ground, and upright.
		var/matrix/low = free_view_upright(off, 0, null, TILT_SQUASH, 0) * ground
		var/matrix/high = free_view_upright(off, 0, null, TILT_SQUASH, TILT_STOREY) * ground
		tilt_check(tilt_near(list(high.c, high.f), list(low.c, low.f + TILT_STOREY)), "off [off], a storey up is straight up")
		tilt_check(tilt_near(list(high.a, high.b), list(1, 0)) && tilt_near(list(high.d, high.e), list(0, 1)), "off [off], and they stand upright at their own size")

	// ---- Order ----
	var/turf/here = locate(15, 15, 1)
	var/turf/behind = locate(15, 16, 1)
	tilt_check(view_depth_layer(here, 0, 0, TILT_FACE) > view_depth_layer(behind, 0, 3, TILT_CREATURES), "a nearer row is drawn over all the storeys of the one behind")
	tilt_check(view_depth_layer(here, 0, 1, TILT_FACE) > view_depth_layer(here, 0, 0, TILT_CREATURES), "an upper storey is drawn over who is under it")
	tilt_check(view_depth_layer(here, 180, 0, TILT_FACE) < view_depth_layer(behind, 180, 0, TILT_FACE), "seen from the other side the order turns round")

	// ---- Light ----
	tilt_check(tilt_lit("#ff8040", "#808080") == rgb(128, 64, 32) && tilt_lit("#ff8040", "#ffffff") == "#ff8040" && tilt_lit(null, "#102030") == "#102030", "a colour in the light of its tile")

	// ---- Furniture ----
	for (var/kind in list(/obj/structure/table/wood, /obj/structure/closet/cabinet, /obj/structure/railing/built, /obj/structure/barricade/velvet_rope, /obj/structure/bed/chair/comfy/fancy_sofa/l, /obj/structure/bed/chair/wood/bleacher, /obj/structure/bed/wood))
		var/obj/O = new kind(here)
		tilt_check(tilt_solid(O), "[kind] has a shape")
		qdel(O)
	for (var/kind in list(/obj/structure/bed/chair/wheelchair, /obj/structure/bed/hammock, /obj/structure/oven/fireplace, /obj/item/weapon/wrench))
		var/obj/O = new kind(here)
		tilt_check(!tilt_solid(O), "[kind] has none")
		qdel(O)
	// ---- Things drawn from every side ----
	tilt_check(tilt_model_side(0, 0) == 0 && tilt_model_side(90, 0) == 4 && tilt_model_side(350, 0) == 0 && tilt_model_side(-90, 0) == 12, "the picture follows the bearing round")
	tilt_check(tilt_model_side(0, 90) == 4 && tilt_model_side(-10, 180) == 8, "and the way the thing faces")
	tilt_check(tilt_model_side(90, 0, 64) == 16 && tilt_model_side(-6, 0, 64) == 63 && tilt_model_side(357.5, 0, 64) == 0, "however many pictures there are")
	var/list/named = icon_states('icons/effects/tilt_models.dmi')
	var/list/models = tilt_models()
	for (var/kind in models)
		if (!models[kind] || models[kind][1] == "*" || models[kind][1] == "=")
			continue
		var/list/kind_model = models[kind]
		var/from = kind_model.len > 2 ? kind_model[3] : 'icons/effects/tilt_models.dmi'
		var/list/kind_named = kind_model.len > 2 ? icon_states(from) : named
		var/sides = tilt_model_sides(from, kind_model[1])
		tilt_check(sides == 16 || sides == 32 || sides == 64, "[kind] has a whole round of pictures ([sides])")
		for (var/k = 0 to sides - 1)
			if (!("[kind_model[1]]-[k]" in kind_named))
				tilt_check(FALSE, "[kind] has picture [k]")
	var/obj/structure/toilet/seen_round = new(here)
	tilt_check(tilt_model(seen_round) && !tilt_solid(seen_round), "a toilet is drawn from every side")
	qdel(seen_round)
	// ---- A ship's wheel, masts and sails (rigging.dm) ----
	var/obj/structure/vehicleparts/shipwheel/steering = new(here)
	tilt_check(tilt_model(steering)?[2] == "ship_wheel" && !tilt_solid(steering), "a ship's wheel is drawn from every side")
	qdel(steering)
	for (var/rig in list(/obj/structure/vehicleparts/movement/sail, /obj/structure/vehicleparts/movement/sail/crows_nest, /obj/structure/vehicleparts/movement/sail/bowsprit))
		var/obj/structure/vehicleparts/movement/sail/R = new rig(here)
		var/list/size = null
		for (var/look in list("sail0", "sail1", "sail2"))
			R.icon_state = look
			var/list/model = tilt_model(R)
			tilt_check(model && tilt_model_sides(model[1], model[2]) == 64, "[rig] has a whole round of pictures as [look] ([model ? model[2] : "none"])")
			size = free_view_icon_size(model[1])
			var/datum/free_view/civ13/rigged = new(null)
			var/image/pic = rigged.model_picture(R, model)[FREE_PIC_IMAGE]
			// The client adds the thing's own pixel_w and pixel_z to its picture's.
			tilt_check(pic.pixel_w + R.pixel_w == 16 - size[1] / 2 && pic.pixel_z + R.pixel_z == 16 - R.tilt_foot, "and its foot is on the middle of its tile ([pic.pixel_w + R.pixel_w],[pic.pixel_z + R.pixel_z])")
			qdel(rigged)
		qdel(R)
	var/obj/structure/vehicleparts/movement/sail/set_sail = new(here)
	set_sail.icon_state = set_sail.movement_icon
	LAZYINITLIST(sun_mast_casters)
	sun_mast_casters |= set_sail
	var/mob/living/human/tilt_probe/topman = new(here)
	tilt_check(!tilt_aloft(topman), "whoever stands by a mast is on the deck")
	topman.climbed_tree = set_sail
	var/yard = tilt_aloft(topman)
	set_sail.crows_nest = TRUE
	tilt_check(yard > TILT_STOREY && tilt_aloft(topman) > yard && set_sail.tilt_over_people(), "up it they stand on the yard, or higher in its crow's nest ([yard], [tilt_aloft(topman)])")
	set_sail.crows_nest = FALSE
	topman.climbed_tree = null
	var/datum/free_view/civ13/at_sea = new(null)
	var/datum/tilt_probe_owner/sailor = new
	at_sea.owner = sailor
	sailor.mob = topman
	var/list/hidden_at = list()
	for (var/steps = 1 to 5) // the mast is between them and a camera in the south
		topman.loc = locate(here.x, here.y + steps, 1)
		at_sea.centre = topman.loc
		if (set_sail in at_sea.hiding_sails(0))
			hidden_at += steps
	tilt_check((1 in hidden_at) && !(5 in hidden_at), "a set sail hides whoever stands near behind it, and not further off ([jointext(hidden_at, ", ")])")
	topman.loc = locate(here.x, here.y + 1, 1)
	at_sea.centre = topman.loc
	tilt_check(!at_sea.hiding_sails(180).len && !at_sea.hiding_sails(90).len, "not from the other side, nor from beside it")
	at_sea.lowered = list()
	for (var/S in at_sea.hiding_sails(0))
		at_sea.lowered[S] = TRUE
	tilt_check(at_sea.model_alpha(set_sail) < set_sail.alpha / 2 && at_sea.model_for(set_sail, tilt_model(set_sail))[2] == "mast_sail2", "and it is seen through then")
	at_sea.lowered = list()
	set_sail.icon_state = "sail1"
	tilt_check(!at_sea.hiding_sails(0).len && at_sea.model_alpha(set_sail) == set_sail.alpha, "a furled one hides nobody")
	at_sea.owner = null
	at_sea.centre = null
	qdel(at_sea)
	qdel(topman)
	qdel(set_sail)
	for (var/car_seat in list("car_seat", "driver_seat")) // where a car stands over them (tests/outbreak)
		tilt_check("[car_seat]-0" in named, "a [car_seat] has pictures")
	// Chairs name theirs by how they look now.
	var/list/chairs = list(
		/obj/structure/bed/chair = "chair",
		/obj/structure/bed/chair/stone = "chair",
		/obj/structure/bed/chair/comfy/red = "chair_padding",
		/obj/structure/bed/chair/steel = "steelchair",
		/obj/structure/bed/chair/steel/alt = "metalchair",
		/obj/structure/bed/chair/steel/alt/green = "metalchair_green",
		/obj/structure/bed/chair/steel/alt/blue = "metalchair_blue",
		/obj/structure/bed/chair/steel/alt/yellow = "metalchair_yellow",
		/obj/structure/bed/chair/steel/alt/red = "metalchair_red",
		/obj/structure/bed/chair/wood = "wooden_chair",
		/obj/structure/bed/chair/wood/another = "wooden_chair_alt",
		/obj/structure/bed/chair/wood/wings = "wooden_chair_wings",
		/obj/structure/bed/chair/wood/red = "wooden_chair_red",
		/obj/structure/bed/chair/office/light = "officechair_white",
		/obj/structure/bed/chair/office/dark = "officechair_dark",
		/obj/structure/bed/chair/throne = "throne",
		/obj/structure/bed/chair/luxury = "regalchair",
		/obj/structure/bed/chair/executive = "bosschair",
		/obj/structure/bed/chair/barber = "barberchair")
	for (var/kind in chairs)
		var/obj/structure/bed/chair/C = new kind(here)
		var/list/model = tilt_model(C)
		tilt_check(model && model[2] == chairs[kind] && !tilt_solid(C), "[kind] is drawn from every side ([model ? model[2] : "not"])")
		var/sides = tilt_model_sides('icons/effects/tilt_models.dmi', chairs[kind])
		tilt_check(sides >= 32, "and turns in small steps ([sides])")
		for (var/k = 0 to sides - 1)
			if (!("[chairs[kind]]-[k]" in named))
				tilt_check(FALSE, "[kind] has picture [k]")
		qdel(C)
	for (var/kind in list(/obj/structure/bed/chair/wheelchair, /obj/structure/bed/chair/wood/bleacher, /obj/structure/bed/chair/comfy/fancy_sofa, /obj/structure/bed/chair/carseat))
		var/obj/structure/bed/chair/C = new kind(here)
		tilt_check(!tilt_model(C), "[kind] is not")
		qdel(C)
	var/obj/structure/bed/chair/seat = new(here)
	var/wooden = seat.material.icon_colour
	tilt_check(tilt_colour(seat) == wooden, "a plain chair takes the colour of what it is made of ([tilt_colour(seat)])")
	seat.padding_material = get_material_by_name("leather")
	seat.update_icon()
	tilt_check(tilt_model(seat)[2] == "chair_padding" && tilt_colour(seat) == seat.padding_shade(), "a padded one that of its padding ([tilt_colour(seat)])")
	seat.modular_furniture_shape = "chair"
	tilt_check(!tilt_model(seat), "and one built from parts keeps its own look")
	seat.modular_furniture_shape = null
	var/mob/living/human/tilt_probe/sitter = new(here)
	var/datum/free_view/civ13/round = new(null)
	for (var/d in cardinal)
		seat.dir = d
		var/hides = ""
		for (var/bearing in list(0, 90, 180, 270))
			round.depth_bearing = bearing
			if (round.standing_layer(seat) > round.tilt_layer(sitter, 0, TILT_CREATURES))
				hides += "[bearing] "
		tilt_check(hides == "[dir2angle(d)] ", "a chair facing [dir2text(d)] hides its sitter from behind only ([hides])")
	qdel(round)
	qdel(sitter)
	qdel(seat)
	var/obj/structure/bed/chair/comfy/fancy_sofa/sofa = new(here)
	var/datum/free_view/civ13/S = new(null)
	S.quarter = 0
	for (var/d in cardinal)
		sofa.dir = d
		var/list/front = S.sofa_pieces(sofa, d, 0, 0)
		var/list/rear = S.sofa_pieces(sofa, turn(d, 180), 0, 0)
		// Its record has the picture first and the part of the drawing order fifth.
		var/covers = 0
		for (var/list/piece in front)
			if (piece[5] >= TILT_CREATURES)
				covers++
		tilt_check(front.len == 4 && !covers, "a sofa facing [dir2text(d)], seen from the front, covers nobody on it ([front.len] pieces, [covers])")
		covers = 0
		for (var/list/piece in rear)
			if (piece[5] >= TILT_CREATURES)
				covers++
		tilt_check(rear.len == 3 && covers == 2, "and from behind, only its back does ([rear.len] pieces, [covers])")
	// What closes the end of a seat stands on the side it is seen from. The ends of a sofa have an arm there.
	for (var/kind in list(/obj/structure/bed/chair/comfy/fancy_sofa/l, /obj/structure/bed/chair/comfy/fancy_sofa/r, /obj/structure/bed/chair/comfy/fancy_sofa, /obj/structure/bed/chair/wood/bleacher))
		var/obj/structure/bed/chair/seated = new kind(here)
		var/wrong = ""
		for (var/d in cardinal)
			seated.dir = d
			for (var/side in list(turn(d, 90), turn(d, -90)))
				var/shown = 0
				for (var/list/piece in S.solid_pieces(seated, tilt_solid(seated), side))
					var/list/place = piece[10]
					if (place.len != 4)
						continue // it lies flat
					shown++
					var/out = side & (EAST | WEST) ? place[1] * (side == EAST ? 1 : -1) : place[2] * (side == NORTH ? 1 : -1)
					// The inner side of an arm is the one that is not at the edge.
					if (out < 4 && !(istype(seated, /obj/structure/bed/chair/comfy/fancy_sofa) && out > -9 && piece[4] < TILT_SEAT_UP))
						wrong += " [dir2text(d)] from the [dir2text(side)]: [out]"
				if (!shown)
					wrong += " [dir2text(d)] from the [dir2text(side)]: open"
		tilt_check(!wrong, "both ends of [kind] are closed where they are seen[wrong ? ":" : ""][wrong]")
		qdel(seated)
	// A table's sides hang from the ends of its top, which is narrower than its tile.
	for (var/kind in list(/obj/structure/table/wood, /obj/structure/table/glass, /obj/structure/bed/wood))
		var/obj/structure/flat_top = new kind(here)
		var/list/pieces = S.solid_pieces(flat_top, TILT_SHAPE_TABLE, NORTH | SOUTH | EAST | WEST)
		tilt_check(pieces.len == 5, "[kind] has a top and four sides ([pieces.len])")
		if (pieces.len == 5)
			var/image/lid = pieces[1][1]
			var/icon/drawn = icon(lid.icon, lid.icon_state)
			var/first = 0
			var/last = 0
			for (var/x = 1 to 32)
				if (drawn.GetPixel(x, 16))
					first = first || x
					last = x
			// cardinal is north, south, east, west. A piece's tenth is where its middle is.
			var/list/east = pieces[4][10]
			var/list/west = pieces[5][10]
			tilt_check(east[1] == last - 16 && west[1] == first - 17, "and those meet it ([kind]: [west[1]] to [east[1]], its top [first - 17] to [last - 16])")
		qdel(flat_top)
	// A bedsheet lies flat: by itself, spread over a bed and, higher, over whoever sleeps there.
	var/obj/item/weapon/bedsheet/blue/sheet = new(here)
	var/list/spread = S.solid_pieces(sheet, tilt_solid(sheet), SOUTH | WEST)
	tilt_check(!sheet.view_stands() && spread.len == 1 && length(spread[1][10]) == 6 && spread[1][3] == 1, "a sheet on the ground lies flat ([spread.len] pieces)")
	var/sheet_was = S.sheet_key(sheet)
	var/obj/structure/bed/padded/bedstead = new(here)
	tilt_check(bedstead.padding_material && S.sheet_key(sheet) != sheet_was, "a bed under it is noticed, and a made one has its mattress")
	sheet_was = S.sheet_key(sheet)
	spread = S.solid_pieces(sheet, tilt_solid(sheet), SOUTH | WEST)
	var/bed_top = S.solid_pieces(bedstead, TILT_SHAPE_TABLE, 0)[1][3]
	tilt_check(spread.len == 3 && length(spread[1][10]) == 6 && spread[1][3] == bed_top + 1 && spread[1][5] < TILT_CREATURES, "on a bed it is spread over the mattress, with two sides hanging ([spread.len] pieces, [spread[1][3]] up)")
	var/mob/living/human/tilt_probe/sleeper = new(here)
	sleeper.lying = TRUE
	spread = S.solid_pieces(sheet, tilt_solid(sheet), SOUTH | WEST)
	tilt_check(S.sheet_key(sheet) != sheet_was && spread[1][3] > bed_top + 1 && spread[1][5] > TILT_CREATURES, "and over whoever lies there")
	var/icon/linen = icon(spread[1][1]:icon)
	tilt_check(linen.GetPixel(8, 2) && linen.GetPixel(8, 29) && !linen.GetPixel(24, 16), "up to their chin")
	S.owner = new /datum/tilt_probe_owner
	var/turf/sheet_centre = S.centre
	var/sheet_order = S.raised_for
	S.centre = here
	S.raised_for = S.order_key()
	S.solids[sheet] = list(sheet.appearance, "over a sleeper", spread, sheet.density)
	for (var/list/sheet_piece as anything in spread)
		S.owner.images += sheet_piece[1]
	sleeper.lying = FALSE
	S.sheets_show(list(sheet))
	var/list/sheet_now = S.solids[sheet][3]
	tilt_check(sheet_now[1][3] == bed_top + 1 && S.owner.images.len == sheet_now.len && !(spread[1][1] in S.owner.images), "and it comes off their head as soon as they sit up")
	S.solids -= sheet
	S.owner = null
	S.centre = sheet_centre
	S.raised_for = sheet_order
	qdel(sleeper)
	qdel(bedstead)
	qdel(sheet)
	// Two by two, it has a leg at each corner only, from behind and from the sides too. Its front is its own picture.
	var/list/four = list()
	for (var/turf/place in block(here, locate(here.x + 1, here.y + 1, here.z)))
		four += new /obj/structure/table/glass(place)
	for (var/obj/structure/table/one in four)
		one.update_icon()
	for (var/way in list(NORTH, EAST, WEST))
		for (var/obj/structure/table/one in four)
			if (tilt_joined(one, way, /obj/structure/table))
				continue
			var/list/pieces = S.solid_pieces(one, TILT_SHAPE_TABLE, way)
			var/image/panel = pieces[2][1]
			var/icon/drawn = icon(panel.icon, panel.icon_state)
			var/left = tilt_joined(one, turn(way, -90), /obj/structure/table)
			// The lowest row has the feet, near the ends, and nothing between.
			var/feet = ""
			for (var/x in list(1, 17))
				var/foot = FALSE
				for (var/k = 0 to 15)
					if (drawn.GetPixel(x + k, 2))
						foot = TRUE
				feet += foot ? "leg " : "none "
			tilt_check(pieces.len == 2 && feet == (left ? "none leg " : "leg none "), "a table of four has one leg on the [dir2text(way)] side of [one.x - here.x], [one.y - here.y] ([feet])")
	for (var/obj/structure/table/one in four)
		qdel(one)
	// A railing is placed by the rows of its front, which the client must show from every quarter.
	var/obj/structure/railing/built/gunwale/rail = new(here)
	rail.dir = EAST
	for (var/quarter in list(0, 90, 180, 270))
		S.quarter = quarter
		var/image/I = S.solid_piece(rail, rail, null, null, S.upright_place(15, 0, 0, 1), 0, 32, 0, 0)[1]
		tilt_check(turn(I.dir, quarter) == SOUTH, "with [quarter] at the top a railing shows its front ([dir2text(I.dir)])")
	S.quarter = 0
	// On a ship that leans on her course, or is drawn coming round, only its foot turns with her deck.
	rail.transform = turn(matrix(), 30)
	var/list/leaning = S.solid_piece(rail, rail, null, null, S.upright_place(15, 0, 0, 1), 0, 32, 0, 0)[10]
	var/matrix/by = turn(matrix(), 30)
	tilt_check(tilt_near(tilt_point(by, 15, 0), list(leaning[1], leaning[2])) && tilt_near(tilt_point(by, 0, 1), list(leaning[3], leaning[4])), "a railing leans with the deck it stands on ([json_encode(leaning)])")
	var/list/flat = tilt_place_turned(S.flat_place(8, 0), 90)
	tilt_check(tilt_near(list(flat[1], flat[2]), list(0, -8)) && tilt_near(list(flat[3], flat[5]), list(0, -1)) && tilt_near(list(flat[4], flat[6]), list(1, 0)), "and what lies flat turns about its tile's middle ([json_encode(flat)])")
	qdel(rail)
	// ---- Things that list their own faces ----
	var/obj/structure/concert/truss/length = new(here)
	tilt_check(tilt_solid(length) == TILT_SHAPE_OWN, "a truss lists its own faces")
	for (var/d in cardinal)
		length.dir = d
		for (var/quarter in list(0, 90, 180, 270))
			S.quarter = quarter
			var/list/right = free_view_screen_offset(d & (NORTH | SOUTH) ? 32 : 0, d & (EAST | WEST) ? 32 : 0, quarter)
			if (d & (NORTH | WEST)) // its pictures run the other way there
				right = list(-right[1], -right[2])
			var/meet = 0
			var/hidden = 0
			var/list/pieces = S.own_pieces(length, d, 0, 0)
			for (var/list/piece in pieces)
				var/image/I = piece[1]
				hidden += I.override
				for (var/off in list(-40, 0, 17, 40))
					var/matrix/M = tilt_face_matrix(piece[10], off, TILT_SQUASH, piece[3], piece[4]) * tilt_ground(off)
					var/list/end = tilt_point(M, 16, 0)
					var/list/start = tilt_point(M, -16, 0)
					var/list/next = tilt_point(tilt_ground(off), right[1], right[2])
					meet += tilt_near(end, list(start[1] + next[1], start[2] + next[2]))
			tilt_check(pieces.len == 3 && meet == 12, "with [quarter] at the top, lengths of truss facing [dir2text(d)] meet at every angle ([meet] of 12)")
			tilt_check(hidden == 1, "and its flat picture is hidden once ([hidden])")
	S.quarter = 0
	qdel(length)
	var/obj/structure/concert/light/panel/screen/video = new(here)
	video.dir = SOUTH
	var/list/from_front = S.own_pieces(video, SOUTH, 0, 0)
	var/list/from_rear = S.own_pieces(video, NORTH | EAST, 0, 0)
	var/list/from_side = S.own_pieces(video, EAST, 0, 0)
	var/image/lit_front = from_front[1][1]
	var/image/dark_back = from_rear[1][1]
	tilt_check(from_front.len == 1 && lit_front.icon_state == video.icon_state && lit_front.vis_contents.len == 1 && isnull(from_front[1][7]), "a video wall shows its picture in front, in its own light")
	tilt_check(from_rear.len == 1 && dark_back.icon_state == "screen_back" && !dark_back.vis_contents.len && dark_back.override, "and a dark back behind")
	tilt_check(from_side.len, "and seen edge on its flat picture is still hidden")
	var/obj/covers/dance_floor/deck = new(here)
	deck.deck_height = 14
	var/deck_part = S.climb_pieces(deck, tilt_climb(deck), SOUTH, 0, 0)[1][5]
	tilt_check(from_front[1][5] > deck_part && from_rear[1][5] > deck_part && from_front[1][5] < TILT_THINGS, "it is drawn over the raised floor it stands on and behind what stands before it ([from_front[1][5]], [from_rear[1][5]], floor [deck_part])")
	qdel(deck)
	// A stage's edge is drawn from the front: its cloth hangs down that side and only its trim lies on the deck, turned as the map is.
	var/obj/covers/stage_deck/lip/lip = new(here)
	var/icon/deck_boards = icon(lip.icon, "stage_deck")
	var/lip_ok = 0
	for (var/quarter in list(0, 90, 180, 270))
		S.quarter = quarter
		var/list/lip_front = S.climb_pieces(lip, tilt_climb(lip), SOUTH, 0, 0)
		var/list/lip_rear = S.climb_pieces(lip, tilt_climb(lip), NORTH, 0, 0)
		var/image/lip_top = lip_front[1][1]
		var/icon/lip_drawn = icon(lip_top.icon, lip_top.icon_state)
		if (lip_front.len == 3 && lip_rear.len == 3 && lip_drawn.GetPixel(5, 10) == deck_boards.GetPixel(5, 10) && lip_drawn.GetPixel(5, 23) == deck_boards.GetPixel(5, 23) && lip_front[1][3] == 14 && lip_front[2][3] == 14 && lip_front[3][3] == 0 && lip_front[3][4] == 14 \
			&& json_encode(lip_front[1][10]) == json_encode(S.flat_place(0, 0)) && json_encode(lip_front[2][10]) == json_encode(S.flat_place(0, -15, 1, 1 / 16)) \
			&& json_encode(lip_rear[3][10]) == json_encode(lip_front[2][10]) && json_encode(lip_front[3][10]) == json_encode(S.upright_place(0, -16, 1, 0)))
			lip_ok++
	S.quarter = 0
	tilt_check(lip_ok == 4, "a stage's edge has plain boards, its trim along the front edge and its cloth down that side, whichever way the view is turned ([lip_ok] of 4)")
	qdel(lip)
	qdel(video)
	qdel(S)
	qdel(sofa)
	var/list/art = tilt_art('icons/effects/effects.dmi', "white", SOUTH)
	tilt_check(art && art[1] == 1 && art[2] == 32 && art[3] == 1 && art[4] == 32 && lowertext(art[6]) == "#ffffff", "a full white picture is measured whole")


	// ---- Stairs, ramps and raised floors ----
	var/datum/free_view/civ13/C = new(null)
	C.quarter = 0
	var/obj/structure/loft_stairs/built/flight = new(locate(3, 3, 1))
	flight.dir = NORTH
	var/list/steps = C.climb_pieces(flight, tilt_climb(flight), SOUTH, 0, 0)
	tilt_check(steps.len == 12, "stairs seen from their foot are six treads and six fronts ([steps.len])")
	steps = C.climb_pieces(flight, tilt_climb(flight), NORTH, 0, 0)
	tilt_check(steps.len == 7, "and from behind, six treads and their back ([steps.len])")
	C.climbs[flight.loc] = flight
	var/mob/living/human/tilt_probe/climber = new(flight.loc)
	tilt_check(C.on_climb(climber) == TILT_STOREY / 2, "someone half way over them is half a storey up")
	climber.step_y = 16
	tilt_check(C.on_climb(climber) == TILT_STOREY, "and at their head a whole one")
	var/list/run = list()
	for (var/i = 1 to 4)
		var/obj/covers/wood/ramp/part = new(locate(5 + i, 3, 1))
		part.dir = EAST
		run += part
	var/list/first = tilt_climb(run[1])
	var/list/last = tilt_climb(run[4])
	tilt_check(!first[2] && first[3] == TILT_STOREY / 4 && last[2] == TILT_STOREY * 3 / 4 && last[3] == TILT_STOREY, "a ramp of four rises a storey evenly ([json_encode(first)], [json_encode(last)])")
	// The high edge of one section meets the low edge of the next, at any angle.
	for (var/off in list(0, 30))
		var/list/ends = list()
		for (var/i = 1 to 2)
			var/list/slope = C.climb_pieces(run[i], tilt_climb(run[i]), 0, 0, 0)[1]
			ends += list(tilt_face_matrix(slope[10], off, TILT_SQUASH, slope[3], slope[4]) * tilt_ground(off))
		var/list/upper = tilt_point(ends[1], 0, 16)
		var/list/lower = tilt_point(ends[2], 0, -16)
		var/list/next = tilt_point(tilt_ground(off), 32, 0)
		tilt_check(tilt_near(upper, list(lower[1] + next[1], lower[2] + next[2])), "off [off], a ramp's sections meet")
	tilt_check(!tilt_solid(new /obj/covers/wood(here)), "a plain floor lies flat")
	for (var/turf/T in block(locate(3, 3, 1), locate(9, 3, 1)))
		for (var/atom/movable/A in T)
			qdel(A)
	qdel(C)

	// ---- What flies by ----
	for (var/off in list(-45, -20, 0, 30, 44))
		var/matrix/on_ground = tilt_ground(off)
		var/matrix/shot = matrix().Turn(-50)
		var/matrix/low = shot * on_ground
		var/matrix/aloft = free_view_aloft(shot, 20, off, TILT_SQUASH) * on_ground
		tilt_check(tilt_near(list(aloft.c, aloft.f), list(low.c, low.f + 20)) && tilt_near(list(aloft.a, aloft.b), list(low.a, low.b)) && tilt_near(list(aloft.d, aloft.e), list(low.d, low.e)), "off [off], a shot is raised straight up and still points along the ground")
	var/obj/effect/projectile/bullet/muzzle/flash = new(here)
	var/obj/effect/projectile/bullet/muzzle/gunsmoke/puff = new(here)
	var/obj/effect/projectile/tracer/red/streak = new(here)
	var/obj/effect/projectile/impact/dust = new(here)
	tilt_check(!flash.view_stands() && !streak.view_stands() && flash.view_flies() && streak.view_flies(), "a flash and a tracer point along the shot, off the ground")
	tilt_check(puff.view_stands() && dust.view_stands(), "gunsmoke and dust stand up")
	streak.shot_storey = 2
	tilt_check(free_view_storey(streak) == 2 && !free_view_storey(dust), "a tracer is drawn on the storey its shot flew on")
	var/obj/item/projectile/shot = new(here)
	shot.loft_storey = 2
	tilt_check(free_view_storey(shot) == 2, "and so is the shot")
	qdel(shot)
	var/datum/free_view/civ13/glowing = new(null)
	glowing.owner = new /datum/tilt_probe_owner
	glowing.lights[here] = "#202020"
	for (var/glow in list(/obj/effect/sparks, /obj/effect/explosion, /obj/effect/fire, /obj/effect/expl_particles))
		var/obj/effect/E = new glow(here)
		var/image/seen = glowing.standing_picture(E)[FREE_PIC_IMAGE]
		tilt_check(seen.color == E.color, "[glow] keeps its own light on a dark floor ([seen.color])")
		qdel(E)
	var/image/dulled = glowing.standing_picture(puff)[FREE_PIC_IMAGE]
	tilt_check(dulled.color == "#202020", "and gunsmoke there is as dark as the floor")
	// ---- One of the dead has just fallen ----
	var/obj/structure/outbreak_body/fallen = new(here)
	glowing.owner.mob = new /mob/living/human/tilt_probe(here)
	glowing.show_thing(fallen)
	var/list/fallen_pic = glowing.shown[fallen]
	tilt_check(fallen_pic && (fallen_pic[FREE_PIC_IMAGE] in glowing.owner.images) && fallen_pic[FREE_PIC_IMAGE].plane == TILT_PLANE, "a new body is drawn over the ground at once, not at the next look")
	qdel(fallen)
	qdel(glowing.owner.mob)
	glowing.owner.mob = null
	glowing.owner = null
	qdel(glowing)
	qdel(flash)
	qdel(puff)
	qdel(streak)
	qdel(dust)

	// ---- How far back a view from high up looks ----
	var/datum/free_view/civ13/lofty = new(null)
	lofty.owner = new /datum/tilt_probe_owner
	lofty.owner.view = "29x29"
	lofty.centre = locate(round(world.maxx / 2), round(world.maxy / 2), here.z)
	lofty.reach = 5
	var/list/near_tiles = lofty.tiles_round(5)
	var/list/far_tiles = lofty.tiles_round(5, 6, list(0))
	var/turf/farther = locate(lofty.centre.x, lofty.centre.y + 11, lofty.centre.z)
	var/turf/before = locate(lofty.centre.x, lofty.centre.y - 6, lofty.centre.z)
	tilt_check(near_tiles.len == 81, "a look from the ground goes over a circle ([near_tiles.len] tiles)")
	tilt_check(!farther || (farther in far_tiles), "one from high up goes over the ground that far behind it too")
	tilt_check(!before || !(before in far_tiles), "and no farther toward the viewer")
	tilt_check(!(near_tiles - far_tiles).len, "with all it had")
	var/list/sideways = lofty.tiles_round(5, 6, list(90))
	var/turf/east = locate(lofty.centre.x + 11, lofty.centre.y, lofty.centre.z)
	tilt_check(!east || (east in sideways), "with east at the top, that is to the east")
	lofty.owner.view = "15x15"
	far_tiles = lofty.tiles_round(5, 6, list(0))
	tilt_check(!farther || !(farther in far_tiles), "and never past the map the client is sent")
	lofty.centre = null
	lofty.owner = null
	qdel(lofty)

	// ---- Hard pixels ----
	var/datum/free_view/civ13/soft = new(null)
	var/datum/tilt_probe_owner/looker = new
	looker.view_squash = 1
	soft.owner = looker
	var/obj/screen/ground_plane = new
	ground_plane.plane = GAME_PLANE
	soft.planes = list(ground_plane)
	soft.run_planes(list(20), 0)
	tilt_check(!(ground_plane.appearance_flags & PIXEL_SCALE), "a turned plane is blended")
	looker.hard = TRUE
	soft.run_planes(list(20), 0)
	tilt_check(ground_plane.appearance_flags & PIXEL_SCALE, "unless the player wants hard pixels")
	soft.straight_end()
	tilt_check(!(ground_plane.appearance_flags & PIXEL_SCALE), "and it is as before when the view ends")
	soft.owner = null
	qdel(soft)
	qdel(ground_plane)

	// ---- Tipping from flat to tilted ----
	var/datum/free_view/civ13/tipping = new(null)
	tilt_check(tipping.tip_of(1) == 1 && !tipping.tip_left(), "a view that isn't being tipped is tilted all the way")
	tipping.tip_from = 0
	tipping.tip_to = 1
	tipping.tip_start = world.time
	tipping.tip_time = 7
	tipping.tip_samples(7, tipping.tip_pieces(7))
	var/rising = TRUE
	for (var/k = 2 to tipping.tips.len)
		if (tipping.tips[k] <= tipping.tips[k - 1])
			rising = FALSE
	tilt_check(tipping.tips.len == 11 && !tipping.tips[1] && tipping.tips[11] == 1 && rising, "a tip goes from flat to tilted without a step back ([json_encode(tipping.tips)])")
	tilt_check(tipping.tip_at(world.time + 3.5) == 0.75, "fast at first and soft at the end")
	var/list/fade = tipping.tip_fade()
	tilt_check(!fade[1] && fade[11] == 255, "the storeys above fade in")
	tipping.tip_time = 0
	tipping.tip_to = 0.2
	tipping.tip_samples(0, 0)
	tilt_check(tipping.tips.len == 1 && tipping.tip_of(1) == 0.2, "it can be held part of the way")
	tipping.tip_start = world.time
	tipping.tip_time = 100
	tilt_check(tipping.tip_pieces(100) == 12, "and a slow one has no more steps than the server can send ([tipping.tip_pieces(100)])")
	qdel(tipping)

	// ---- Hills ----
	var/list/rows = list()
	for (var/y = 30 to 1 step -1)
		var/line = ""
		for (var/x = 1 to 30)
			line += "[min(9, max(0, 9 - round(sqrt((x - 6) ** 2 + (y - 22) ** 2))))]"
		rows += line
	map.terrain_height_file = "test"
	map.terrain_heights_cache = terrain_heights_parse("civ13-terrain-heights 2\nsize 30 30\nz 1\n[rows.Join("\n")]\n", world.maxx, world.maxy, world.maxz)
	tilt_check(!map.terrain_heights_cache.error, "a cone of a hill ([map.terrain_heights_cache.error])")
	var/datum/free_view/civ13/hill = new(null)
	hill.reader = new /datum/side_view(null, null)
	hill.centre = locate(6, 16, 1)
	hill.ground_base = 3
	tilt_check(hill.ground_of(locate(6, 22, 1)) > hill.ground_of(locate(6, 19, 1)) && hill.ground_of(locate(20, 5, 1)) == -3 * TILT_HILL, "its top is high and the plain round it low")
	tilt_check(hill.hill_corners(locate(5, 20, 1))[2] == hill.hill_corners(locate(6, 20, 1))[1] && hill.hill_corners(locate(5, 20, 1))[4] == hill.hill_corners(locate(6, 21, 1))[1], "tiles meet at their corners")
	var/most = 0
	for (var/q in list(0, 90, 180, 270))
		hill.quarter = q
		for (var/off in list(-40, 0, 25))
			var/list/bend = tilt_hill_colour(off, TILT_SQUASH)
			for (var/turf/T in list(locate(6, 20, 1), locate(9, 24, 1), locate(3, 23, 1)))
				for (var/list/piece in hill.hill_pieces(T, hill.hill_corners(T)))
					var/matrix/M = tilt_hill_matrix(piece[2], piece[3], piece[4], piece[5], piece[6], piece[7], off, TILT_SQUASH)
					var/image/I = piece[1]
					var/list/height = I.color
					for (var/list/spot in list(list(-1, -1), list(1, -1), list(-1, 1), list(1, 1)))
						// Where the ramp's corner is drawn, less how far its colour bends the ground there, is where that ground lies.
						var/list/drawn = tilt_point(M, spot[1] * 16, spot[2] * 16)
						var/red = (spot[1] + 1) / 2 * height[1] + (spot[2] + 1) / 2 * height[5] + height[9]
						var/reach = (TILT_HILL_MOST + 1) / TILT_SQUASH * 2
						var/half = (TILT_HILL_MOST + 1) / 255
						var/from_x = drawn[1] + (red * bend[1] + bend[17] - half) * reach * 255 / 256
						var/from_y = drawn[2] - (red * bend[2] + bend[18] - half) * reach * 255 / 256
						var/size = piece[7] * 32 + 2.5
						most = max(most, abs(from_x - piece[5] - spot[1] * size / 2), abs(from_y - piece[6] - spot[2] * size / 2))
	tilt_check(most < 0.1, "the ground is bent to where its height puts it (off by [most])")
	// What the pointer is on: the point of the ground that is drawn there.
	var/missed = 0
	for (var/bearing in list(0, 35, 120, 250))
		hill.quarter = free_view_quarter(bearing)
		var/off = orbit_map_turn_fold(bearing - hill.quarter)
		for (var/list/way in list(list(0, 3), list(2, 5), list(-3, 7), list(9, -4), list(4, 1)))
			var/turf/T = locate(hill.centre.x + way[1], hill.centre.y + way[2], 1)
			var/list/at = free_view_screen_offset(way[1] * 32, way[2] * 32, hill.quarter)
			var/list/drawn = tilt_point(tilt_ground(off), at[1], at[2])
			var/list/hit = hill.hill_hit(drawn[1], drawn[2] + hill.ground_of(T), off, TILT_SQUASH)
			if (!hit || hit[1] != T || abs(hit[2] - 16) > 2 || abs(hit[3] - 16) > 2)
				missed++
	tilt_check(!missed, "the pointer finds the tile drawn under it on a slope ([missed] missed)")
	new /obj/roof/wood/zombie_city(locate(9, 20, 1))
	new /obj/covers/brick_wall(locate(9, 20, 1))
	hill.reader = new /datum/side_view(null, null)
	hill.ground_corners = list()
	var/list/pad = hill.hill_corners(locate(9, 20, 1))
	var/image/free_view_picture/brick = hill.raised_piece(locate(9, 20, 1), null, "#808080", "front", 0, TILT_STOREY, TILT_FACE, 0, FALSE, null, "brick")[1]
	tilt_check(hill.ground_of(locate(9, 20, 1)) > 0 && brick.tex_info && !brick.tex_info[2] && brick.tex_info[3] == TILT_STOREY, "a wall on high ground keeps the foot of its picture ([json_encode(brick.tex_info)], ground [hill.ground_of(locate(9, 20, 1))])")
	tilt_check(pad[1] == pad[2] && pad[1] == pad[4] && hill.hill_corners(locate(8, 20, 1))[4] == pad[3], "the ground under a building is level, and the slope beside it runs up to it")
	for (var/atom/movable/A in locate(9, 20, 1))
		qdel(A)
	qdel(hill)
	map.terrain_height_file = null
	map.terrain_heights_cache = null

	// ---- A ship's cabin: two tiles of deck, the first with a wall, an upper deck and a wall on that ----
	var/turf/stern = locate(22, 5, 1)
	var/turf/bow = locate(22, 6, 1)
	var/turf/ahead = locate(22, 7, 1)
	var/list/aboard = list()
	for (var/turf/T in list(stern, bow))
		var/obj/covers/repairedfloor/ship/plank = new(T)
		plank.afloat = TRUE
		aboard += list(plank, new /obj/covers/brick_wall(T), new /obj/roof/wood(T), new /obj/structure/loft/upper_deck(T), new /obj/structure/loft/wall/built(T))
	var/datum/free_view/civ13/ship = new(null)
	ship.reader = new /datum/side_view(null, null)
	ship.centre = stern
	tilt_check(free_view_carrier(ahead) == ahead && istype(free_view_carrier(stern), /obj/covers/repairedfloor/ship), "what stands on a ship hangs on her deck, and elsewhere on the ground")
	tilt_check(!ship.reader.tile_parts(stern, 0)[5], "the roof under an upper deck is not drawn over it")
	for (var/turf/T in list(stern, bow, ahead))
		ship.scanned[T] = 1000
	for (var/turf/T in list(stern, bow))
		ship.sites[T] = ship.tilt_site(T)
		ship.reader.building_level(T)
		ship.raised[T] = list("kept", ship.raised_pieces(T, 99))
	var/list/kept = ship.raised[bow]
	var/hung = 0
	var/above_deck = 0
	for (var/list/piece in kept[2])
		if (piece[3] >= TILT_STOREY && piece[6])
			above_deck++
			var/image/I = piece[1]
			hung += I.loc == aboard[6]
	tilt_check(above_deck && hung == above_deck, "her upper walls go where her deck goes ([hung] of [above_deck])")
	ship.swing_tiles[stern] = list(0, 10, 3, 90, 0, 0)
	var/list/sides = list()
	for (var/list/piece in ship.raised_pieces(stern, 99))
		sides[piece[2]] = TRUE
	tilt_check(!sides["back"] && sides["front"], "a wall that turns has no side toward the wall behind it")
	ship.swing_tiles = list()
	ship.swing_tiles[bow] = list(0, 10, 3, 90, 0, 1)
	sides = list()
	for (var/list/piece in ship.raised_pieces(bow, 99))
		sides[piece[2]] = TRUE
	tilt_check(sides["back"] && !sides["front"], "and one that is open behind has a back")
	ship.swing_tiles = list()
	for (var/obj/O in aboard)
		O.loc = get_step(O, NORTH)
	ship.looks = 1
	ship.look_light()
	for (var/turf/T in range(2, ahead))
		ship.lights[T] = "#202020" // dark where she goes
	ship.carried(list(stern, bow, null), list(bow, ahead, null))
	ship.look_light()
	var/dark = 0
	var/coloured = 0
	for (var/list/piece in kept[2])
		if (piece[7] && piece[8])
			coloured++
			dark += piece[9] == "#202020"
	tilt_check(coloured && dark == coloured, "her cabin takes the light of where she has come to ([dark] of [coloured])")
	tilt_check(ship.raised[ahead] == kept && ship.raised[bow] && !ship.raised[stern] && !ship.scanned[stern] && ship.sites[ahead], "when she moves on, her cabin is kept with its new tiles")
	tilt_check(!isnull(ship.reader.building_level(ahead)) && ship.reader.buildings[ahead] == ship.reader.buildings[bow] && isnull(ship.reader.building_level(stern)), "and is still one building")
	var/lit = 0
	for (var/list/piece in kept[2])
		var/turf/by_light = piece[8]
		if (by_light && get_dist(by_light, ahead) <= 1 && by_light.y >= bow.y)
			lit++
		else if (!by_light)
			lit++
	tilt_check(lit == length(kept[2]), "in the light of where she is ([lit] of [length(kept[2])])")
	for (var/side in list("front", "left", "right", "back", "top"))
		var/list/place = ship.raised_place(side)
		var/matrix/A = tilt_face_matrix(place, 25, TILT_SQUASH, 10, side == "top" ? 0 : 64)
		var/matrix/B = tilt_matrix(side, 25, TILT_SQUASH, 10, side == "top" ? 0 : 64)
		tilt_check(tilt_near(list(A.a, A.b), list(B.a, B.b)) && tilt_near(list(A.d, A.e), list(B.d, B.e)) && tilt_near(list(A.c, A.f), list(B.c, B.f)), "the [side] of a wall is in the same place turning and at rest")
	tilt_check(tilt_faces_viewer(ship.raised_place("front"), 0) && !tilt_faces_viewer(ship.raised_place("back"), 0) && tilt_faces_viewer(tilt_place_turned(ship.raised_place("back"), 180), 0), "a wall's back comes into sight as it turns round")
	tilt_check(tilt_faces_viewer(ship.raised_place("left"), 30) != tilt_faces_viewer(ship.raised_place("right"), 30), "of its two ends one is in sight")
	QDEL_LIST(aboard)
	qdel(ship)

	// ---- Drawn straight onto the screen: the same places as on a plane that turns with the ground ----
	var/datum/tilt_probe_owner/viewer = new
	var/datum/free_view/civ13/flat_plane = new(null)
	flat_plane.owner = viewer
	viewer.eye = locate(15, 15, 1)
	var/list/middle = flat_plane.straight_middle()
	tilt_check(middle[1] == 480 && middle[2] == 480, "a view of odd size has the player's tile in its middle ([json_encode(middle)])")
	viewer.view = "20x12"
	middle = flat_plane.straight_middle()
	tilt_check(middle[1] == 464 && middle[2] == 464, "one of even size has a corner of it there ([json_encode(middle)])")
	viewer.view = "[world.maxx + 2]x15"
	middle = flat_plane.straight_middle()
	tilt_check(middle[1] == (world.maxx + 1) * 16 && middle[2] == 480, "and one wider than the map the map's own middle ([json_encode(middle)])")
	viewer.view = "15x15"
	var/obj/item/weapon/hammer/thing = new(locate(18, 11, 1))
	thing.pixel_x = 5
	thing.pixel_y = -3
	flat_plane.straight = TRUE
	flat_plane.straight_x = 400
	flat_plane.straight_y = 500
	flat_plane.straight_eye = flat_plane.straight_middle()
	for (var/across in list(32, 64))
		thing.bound_width = across
		for (var/top in list(0, 90, 270))
			flat_plane.quarter = top
			var/list/angles = list(-40, -10, 25)
			flat_plane.straight_angles = null
			var/list/grounds = flat_plane.straight_grounds(angles)
			var/list/plane = flat_plane.straight_plane(grounds)
			var/image/I = image('icons/obj/items.dmi', thing, "hammer")
			I.plane = TILT_PLANE
			var/list/own = list()
			for (var/k = 1 to 3)
				own += free_view_upright(angles[k], 0, null, TILT_SQUASH, 70)
			var/list/drawn = flat_plane.straight_matrices(I, own, grounds)
			var/list/from = free_view_screen_offset(18 * 32 + 5 - flat_plane.straight_eye[1], 11 * 32 - 3 - flat_plane.straight_eye[2], top)
			var/list/corner_off = flat_plane.wide_corner(thing)
			from[1] += corner_off[1]
			from[2] += corner_off[2]
			for (var/k = 1 to 3)
				var/same = TRUE
				for (var/list/point in list(list(0, 0), list(16, -16), list(-9, 14)))
					var/list/on_ground = tilt_point(own[k], point[1], point[2])
					var/list/turned = tilt_point(grounds[k], on_ground[1] + from[1], on_ground[2] + from[2])
					var/list/put = tilt_point(drawn[k], point[1], point[2])
					put = tilt_point(plane[k], put[1] + from[1], put[2] + from[2])
					if (!tilt_near(turned, put))
						same = FALSE
				tilt_check(same, "with [top] at the top and [angles[k]] off, a picture of a thing [across] wide is where a turned plane would have it")
				var/matrix/P = plane[k]
				tilt_check(P.a == 1 && !P.b && !P.d && P.e == 1, "and its plane is only moved")
	thing.bound_width = 32
	var/list/between = free_view_between(list(tilt_ground(0), tilt_ground(20), tilt_ground(30)), 4)
	var/matrix/half = between[3]
	var/matrix/first_turn = tilt_ground(0)
	var/matrix/last_turn = tilt_ground(20)
	tilt_check(between.len == 9 && abs(half.b - (first_turn.b + last_turn.b) / 2) < 0.001, "the ground goes from step to step in a straight line, as the pictures do ([between.len] steps)")
	free_view_straights = list(flat_plane)
	free_view_moved = list()
	free_view_moved[thing] = list(1, 1)
	free_view_straight_gone(flat_plane)
	tilt_check(!free_view_straights && !free_view_moved, "with the last such view gone, nothing that moved is kept for later")
	// Somebody who takes a step, looked at before the picture has been moved for it.
	flat_plane.quarter = 0
	flat_plane.depth_bearing = 0
	flat_plane.straight_angles = null
	var/mob/living/human/tilt_probe/goer = new(locate(15, 13, 1))
	var/image/going = flat_plane.creature_picture(goer)
	var/was_at = json_encode(flat_plane.straight_at[goer])
	goer.loc = locate(15, 14, 1)
	goer.pixel_z = -32
	goer.human_tile_slide_pending_time = 3
	goer.straight_slide = list(0, -32, world.time, 3)
	flat_plane.creature_picture(goer)
	tilt_check(json_encode(flat_plane.straight_at[goer]) == was_at, "a step the picture has not been moved for stays to be made ([was_at], [json_encode(flat_plane.straight_at[goer])])")
	var/list/now_grounds = flat_plane.straight_grounds(list(0))
	var/list/sliding = flat_plane.straight_matrices(going, list(matrix()), now_grounds, 0, goer.straight_slide)
	goer.pixel_z = 0
	var/list/alone = flat_plane.straight_matrices(going, list(matrix()), now_grounds, 0, goer.straight_slide)
	tilt_check(json_encode(tilt_point(sliding[1], 0, 0)) == json_encode(tilt_point(alone[1], 0, 0)), "and the start of its slide counts once ([json_encode(tilt_point(sliding[1], 0, 0))], [json_encode(tilt_point(alone[1], 0, 0))])")
	goer.human_tile_slide_pending_time = 0
	goer.straight_slide = null
	going.plane = goer.plane
	going.transform = matrix()
	flat_plane.creature_picture(goer)
	var/matrix/up_again = going.transform
	tilt_check(going.plane == TILT_PLANE && (up_again.c || up_again.f), "who comes out from under a vehicle's roof is drawn in place at once ([up_again.c], [up_again.f])")
	// Somebody this player doesn't see has an empty picture: the client would still draw limbs that hang in it.
	var/datum/tilt_probe_owner/seer = flat_plane.owner
	var/was_seer = seer.mob
	var/mob/living/human/tilt_probe/onlooker = new(locate(15, 12, 1))
	seer.mob = onlooker
	flat_plane.creature_picture(goer)
	tilt_check(going.overlays.len + going.vis_contents.len, "somebody in sight has a picture")
	goer.invisibility = onlooker.see_invisible + 1
	flat_plane.creature_picture(goer)
	tilt_check(!going.overlays.len && !going.vis_contents.len, "on a storey that is cut away it is empty")
	goer.invisibility = 0
	flat_plane.creature_picture(goer)
	tilt_check(going.overlays.len + going.vis_contents.len, "and back when the storey is")
	flat_plane.hide_thing(goer)
	tilt_check(!going.overlays.len && !going.vis_contents.len, "behind a wall it is emptied at once")
	flat_plane.show_thing(goer)
	tilt_check(going.overlays.len + going.vis_contents.len, "and back as soon as they come out")
	onlooker.loft_under_blanks = list()
	onlooker.loft_under_blanks[goer] = image(null, goer)
	flat_plane.creature_picture(goer)
	tilt_check(!going.overlays.len && !going.vis_contents.len, "with a storey this player has hidden too")
	onlooker.loft_under_blanks = null
	flat_plane.fade_creatures(null)
	tilt_check(going.overlays.len + going.vis_contents.len, "and back with that storey")
	seer.mob = was_seer
	qdel(onlooker)
	// Two on one tile, seen from all four sides: the nearer one is on top.
	var/mob/living/human/tilt_probe/other = new(goer.loc)
	for (var/top in list(0, 90, 180, 270))
		flat_plane.depth_bearing = top
		var/list/away = list(sin(top), cos(top))
		goer.step_x = 14 * away[1]
		goer.step_y = 14 * away[2]
		var/far_one = flat_plane.tilt_layer(goer, 0, TILT_CREATURES)
		var/near_one = flat_plane.tilt_layer(other, 0, TILT_CREATURES)
		tilt_check(far_one < near_one && near_one - far_one < TILT_PART / 2, "with [top] at the top, the nearer of two on one tile is on top ([near_one - far_one])")
		var/d = angle2dir(top)
		tilt_check(creature_depth_layer(goer, d) < creature_depth_layer(other, d), "in the flat view too ([creature_depth_layer(goer, d)], [creature_depth_layer(other, d)])")
	flat_plane.depth_bearing = 0
	qdel(goer)
	qdel(other)
	flat_plane.straight = FALSE
	flat_plane.owner = null
	qdel(flat_plane)
	qdel(thing)

	// ---- Leaning on a course and carrying the deck keep the plane straight ----
	var/turf/lane_a = locate(12, 24, 1)
	var/turf/lane_b = locate(12, 25, 1)
	var/obj/covers/repairedfloor/ship/lean_deck = new(lane_a)
	lean_deck.afloat = TRUE
	var/obj/covers/brick_wall/lean_wall = new(lane_a)
	var/datum/free_view/civ13/lean = new(null)
	lean.owner = viewer
	lean.reader = new /datum/side_view(null, null)
	lean.centre = lane_a
	lean.quarter = 0
	viewer.eye = lane_a
	lean.straight = TRUE
	lean.straight_eye = lean.straight_middle()
	lean.straight_x = lean.straight_eye[1]
	lean.straight_y = lean.straight_eye[2]
	lean.straight_angles = null
	lean.scanned[lane_a] = 1000
	lean.scanned[lane_b] = 1000
	var/list/lean_piece = lean.raised_piece(lean_wall, null, "#ffffff", "front", 0, TILT_STOREY, TILT_FACE, 0)
	lean_piece[1].loc = lean_deck
	lean.raised[lane_a] = list("kept", list(lean_piece))
	lean.leaning_tiles[lane_a] = 0
	lean_deck.transform = matrix().Turn(12)
	var/list/lean_angles = list(0)
	lean.leaning_look(lean_angles, 0)
	tilt_check(lean.straight_fits() && lean.straight_until == 0, "leaning on a course leaves the plane straight and sharp")
	tilt_check(lean_piece[1].transform && lean_piece[1].alpha == 255, "a cabin wall is drawn again where the lean put it")
	lean.centre = lane_b
	lean_deck.loc = lane_b
	lean_wall.loc = lane_b
	lean.carried(list(lane_a), list(lane_b))
	tilt_check(lean.straight_fits() && lean.straight_until == 0 && lean.raised[lane_b] && !lean.raised[lane_a], "carrying her cabin a tile keeps the plane straight too")
	lean_deck.step_y = 4
	var/before_raised_step = json_encode(lean_piece[1].transform)
	lean.straight_raised(list(0), 0)
	var/list/raised_at = lean.straight_raised_at?[lean_piece[1]]
	tilt_check(json_encode(lean_piece[1].transform) != before_raised_step && raised_at && raised_at[1] == lane_b.x * 32 && raised_at[2] == lane_b.y * 32 + 4, "a raised piece follows her deck when it creeps by pixels on the straight plane")
	var/after_raised_step = json_encode(lean_piece[1].transform)
	lean.straight_raised(list(0), 0)
	tilt_check(json_encode(lean_piece[1].transform) == after_raised_step, "and stays put when her deck has not moved further")
	lean_deck.step_y = 0
	var/obj/structure/closet/crate/lean_crate = new(lane_b)
	var/list/lean_solid = lean.solid_piece(lean_crate, lean_crate.icon, lean_crate.icon_state, null, lean.flat_place(0, 0), 0, 32, 0, 0, 0, FALSE)
	lean.solids[lean_crate] = list("key", list(), list(lean_solid))
	lean_crate.transform = matrix().Turn(12)
	var/list/before_lean = lean_solid[10].Copy()
	lean.solid_leaned(list(0), 0)
	tilt_check(lean_solid[11] == tilt_lean(lean_crate) && json_encode(lean_solid[10]) != json_encode(before_lean) && lean.straight_fits(), "a solid piece on her leaning deck turns with it on the straight plane")
	var/list/after_lean = lean_solid[10].Copy()
	lean.solid_leaned(list(0), 0)
	tilt_check(json_encode(lean_solid[10]) == json_encode(after_lean), "and stays put when the lean has not changed")
	lean_crate.transform = null
	lean.solid_leaned(list(0), 0)
	tilt_check(lean_solid[11] == 0 && json_encode(lean_solid[10]) == json_encode(before_lean), "returning to upright restores the exact un-leaned solid place without drift")
	var/image/null_loc_pic = new /image/free_view_picture(lean_crate.icon, null, lean_crate.icon_state)
	null_loc_pic.plane = TILT_PLANE
	var/list/null_loc_seen = list()
	tilt_check(!lean.straight_raised_moved(list(null_loc_pic), null_loc_seen), "straight_raised_moved ignores a raised image whose carrier is null")
	qdel(null_loc_pic)
	// A load on a vehicle stands in a picture of its own, which goes along with it and takes its new place in the order.
	var/list/load_pic = lean.standing_picture(lean_crate)
	var/image/load_image = load_pic[FREE_PIC_IMAGE]
	lean.solids -= lean_crate
	lean.shown[lean_crate] = load_pic
	vehicle_offset_riders[lean_crate] = lean
	lean.straight_raised(list(0), 0)
	var/list/load_at = list(load_image.transform.c, load_image.transform.f)
	lean_crate.step_y = 16
	lean.straight_raised(list(0), 0)
	var/list/load_by = list(load_image.transform.c - load_at[1], load_image.transform.f - load_at[2])
	tilt_check(abs(load_by[1]) < 0.01 && abs(load_by[2] - 16 * (viewer.view_squash - 1)) < 0.01, "a load rolls up the screen with its bed ([json_encode(load_by)])")
	var/load_layer = load_image.layer
	lean_crate.step_y = 0
	lean_crate.loc = get_step(lane_b, NORTH)
	lean.rows_look(list(lean_crate))
	tilt_check(abs(load_layer - load_image.layer - TILT_ROW) < 0.0001, "and a tile on it is a row farther back")
	vehicle_offset_riders -= lean_crate
	lean.shown -= lean_crate
	tilt_check(lean.sides_seen() == SOUTH && lean.sides_seen(-12) == (SOUTH | WEST) && lean.sides_seen(12) == (SOUTH | EAST), "what leans on its course shows one of its long sides as well")
	// What it does before or behind the middle of its tile goes round with the view.
	var/obj/structure/lander_leg/kettle_leg = new(lane_b)
	var/leg_near = lean.order_in_tile(kettle_leg, 0)
	tilt_check(abs(leg_near) > 0.2 && abs(leg_near + lean.order_in_tile(kettle_leg, 180)) < 0.001, "a lander's leg on the near side comes before its tank, and on the far side goes behind")
	var/image/leg_image = new /image/free_view_picture(kettle_leg.icon, kettle_leg, kettle_leg.icon_state)
	leg_image.plane = TILT_PLANE
	leg_image.layer = lean.standing_layer(kettle_leg)
	var/leg_layer = leg_image.layer
	var/bearing_was = lean.depth_bearing
	var/zero_was = lean.depth_zero
	lean.depth_bearing = 180
	lean.depth_zero = view_depth_key(lean.centre, 180)
	lean.order_shift = list(sin(180) - sin(bearing_was), cos(180) - cos(bearing_was), lean.depth_zero - zero_was, bearing_was)
	lean.order_bring(leg_image)
	lean.order_shift = null
	tilt_check(abs(leg_image.layer - lean.standing_layer(kettle_leg)) < 0.0001, "also when the view turns after it was drawn ([leg_image.layer], [lean.standing_layer(kettle_leg)])")
	leg_image.layer = leg_layer
	lean.order_shift = list(sin(180) - sin(bearing_was), cos(180) - cos(bearing_was), lean.depth_zero - zero_was, bearing_was)
	lean.run_shown(leg_image, list(matrix()), list(0), 0, null, list(leg_image.icon_state))
	lean.order_shift = null
	tilt_check(abs(leg_image.layer - lean.standing_layer(kettle_leg)) < 0.0001, "and on the straight plane, where a picture from every side is run on its own ([leg_image.layer], [lean.standing_layer(kettle_leg)])")
	lean.depth_bearing = bearing_was
	lean.depth_zero = zero_was
	qdel(kettle_leg)
	// While a car's turn is drawn, what is on it goes by where it is drawn in the order, and a side by the way it faces then.
	lean_crate.loc = lane_b
	var/crate_layer = lean.tilt_layer(lean_crate, 0, TILT_THINGS)
	var/obj/structure/vehicleparts/frame/swung_frame = new(lane_b)
	lean.swung_at = world.time
	lean.swung_rows = list()
	lean.swung_rows[lean_crate] = list(world.time, 10, 3, 90, 2, 0)
	lean.swung_rows[swung_frame] = list(world.time, 10, 2, 180, 0, 0)
	var/crate_nearer = (lean.tilt_layer(lean_crate, 0, TILT_THINGS) - crate_layer) / TILT_ROW
	var/list/south_side = list(0, -16, 1, 0)
	var/side_first = lean.car_side_part(swung_frame, south_side, 1.5)
	lean.swung_at = world.time + 10
	tilt_check(abs(crate_nearer - 2) < 0.01 && abs(lean.tilt_layer(lean_crate, 0, TILT_THINGS) - crate_layer) < 0.0001, "two rows nearer at the start of the turn, and in its own row at the end ([crate_nearer])")
	tilt_check(side_first < 0 && lean.car_side_part(swung_frame, south_side, 1.5) == 1.5, "a side that comes round to the viewer starts behind who sits there")
	lean.swung_at = world.time
	tilt_check(lean.car_side_part(swung_frame, south_side, 0.45 * TILT_ROW_PARTS) == 0.45 * TILT_ROW_PARTS, "and an open door goes on by where it hangs")
	lean.swung_rows = null
	// Its pieces are kept till then, whatever tile and look it gets meanwhile.
	lean.swings[swung_frame] = list(world.time, 10, 2, 180)
	lean.solid_look(swung_frame, TILT_SHAPE_CAR, SOUTH, lean.solids, list(0), 0, list(), list(), list(), FALSE)
	var/list/swung_record = lean.solids[swung_frame]
	swung_frame.loc = get_step(lane_b, NORTH)
	swung_frame.color = "#ff0000"
	var/list/swung_gone = list()
	lean.solid_look(swung_frame, TILT_SHAPE_CAR, SOUTH, lean.solids, list(0), 0, list(), list(), swung_gone, FALSE)
	tilt_check(!swung_gone.len && lean.solids[swung_frame] == swung_record, "a car's pieces are not made anew in the middle of its turn")
	lean.swings -= swung_frame
	lean.solid_look(swung_frame, TILT_SHAPE_CAR, SOUTH, lean.solids, list(0), 0, list(), list(), swung_gone, FALSE)
	tilt_check(swung_gone.len && lean.solids[swung_frame] != swung_record, "and are once it is over")
	// The wheels under a car's floor are left off while it stands and are there when it lies on its side, though it looks the same but for how it leans.
	var/obj/structure/vehicleparts/frame/floor_frame = new(lane_b)
	var/obj/structure/vehicleparts/axis/car/floor_axis = new(lane_b)
	var/obj/structure/vehicleparts/movement/floor_wheel = new(lane_b)
	SET_LAZY_ON(floor_frame, axis, floor_axis)
	SET_LAZY_ON(floor_frame, mwheel, floor_wheel)
	floor_frame.overlays.Cut()
	floor_frame.overlays += image(icon = 'icons/effects/effects.dmi', icon_state = "white", layer = VEHICLE_WHEEL_LAYER)
	var/image/free_view_picture/standing_floor = lean.lying_picture(floor_frame, TRUE)[FREE_PIC_IMAGE]
	var/standing_same = lean.lying_same(floor_frame, standing_floor)
	floor_axis.tipped = TRUE
	var/tipped_same = lean.lying_same(floor_frame, standing_floor)
	var/image/free_view_picture/tipped_floor = lean.lying_picture(floor_frame, TRUE)[FREE_PIC_IMAGE]
	tilt_check(standing_same && !standing_floor.overlays.len && !tipped_same && tipped_floor.overlays.len == 1, "a car that tips over shows its wheels ([standing_floor.overlays.len], [tipped_floor.overlays.len])")
	floor_axis.tipped = FALSE
	var/image/free_view_picture/righted_floor = lean.lying_picture(floor_frame, TRUE)[FREE_PIC_IMAGE]
	tilt_check(!righted_floor.overlays.len && !lean.lying_same(floor_frame, tipped_floor), "and hides them again on its wheels")
	qdel(floor_wheel)
	qdel(floor_frame)
	qdel(floor_axis)
	// A frame drawn by nothing but a piece that hides it has none to put in the order.
	lean.solids[swung_frame] = list(null, null, list(lean.blank_piece(swung_frame)))
	var/rows_gone_over = FALSE
	try
		lean.rows_look(list(swung_frame))
		rows_gone_over = lean.owner.view_squash != 1
	catch (var/exception/rows_failed)
		world.log << "[rows_failed]"
	tilt_check(rows_gone_over, "a frame that is only hidden is passed over when the rows are laid anew")
	lean.solids -= swung_frame
	qdel(swung_frame)
	qdel(lean_crate)
	qdel(lean_wall)
	qdel(lean_deck)
	lean.owner = null
	qdel(lean)

	// ---- What is cut away: a house of two rooms, x 10 to 18, y 10 to 16, with a wall between at x 14 ----
	for (var/x = 10 to 18)
		for (var/y = 10 to 16)
			var/turf/T = locate(x, y, 1)
			new /obj/roof/wood/zombie_city(T)
			if (x == 10 || x == 18 || y == 10 || y == 16 || x == 14)
				new /obj/covers/brick_wall(T)
			else
				new /obj/covers/wood(T)
	var/datum/free_view/civ13/V = new(null)
	V.reader = new /datum/side_view(null, null)
	V.centre = locate(12, 13, 1)
	for (var/bearing in list(0, 30, 90, 200, 315))
		V.quarter = free_view_quarter(bearing)
		var/turf/inside = V.tilt_inside()[1]
		V.cut_update(bearing, list(V.reader.buildings[inside] = TRUE))
		for (var/wall in list("south", "north", "west", "east"))
			var/list/cuts = list()
			for (var/i = 11 to (wall == "south" || wall == "north" ? 17 : 15))
				if (i == 14 && (wall == "south" || wall == "north"))
					continue // where the wall between the rooms meets it
				var/turf/T = wall == "south" ? locate(i, 10, 1) : wall == "north" ? locate(i, 16, 1) : wall == "west" ? locate(10, i, 1) : locate(18, i, 1)
				cuts["[V.tilt_cut(T)]"] = TRUE
			tilt_check(cuts.len == 1, "bearing [bearing], the [wall] wall is cut as one ([json_encode(cuts)])")
	V.quarter = 0
	V.cut_update(0, list(V.reader.buildings[locate(12, 13, 1)] = TRUE))
	tilt_check(V.tilt_cut(locate(12, 10, 1)) == 0, "the wall between the viewer and the room goes down")
	tilt_check(V.tilt_cut(locate(12, 16, 1)) > 0, "the wall behind the room stays up")
	var/obj/structure/lamp/lamp_big/near = new(locate(12, 11, 1))
	near.dir = SOUTH
	var/obj/structure/lamp/lamp_big/far = new(locate(12, 15, 1))
	far.dir = NORTH
	var/obj/structure/lamp/lamp_big/on_wall = new(locate(13, 10, 1))
	tilt_check(V.wall_gone(near, near.loc) && V.wall_gone(on_wall, on_wall.loc), "light tubes go down with their wall")
	tilt_check(!V.wall_gone(far, far.loc) && !V.wall_gone(new /obj/item/weapon/hammer(locate(12, 11, 1)), near.loc), "one on a wall that stays is left, and so is what lies on the floor")
	var/obj/structure/loft/built/boards = new(locate(16, 13, 1))
	boards.storey_floor_finish_lay(/obj/covers/carpet/redcarpet, null, 0)
	var/list/upstairs = V.floor_piece(boards.loc, boards, TILT_STOREY, 1)
	var/image/shown_floor = upstairs[1]
	var/mutable_appearance/laid_on = new(tilt_laid(shown_floor)[1])
	var/icon/seen_floor = icon(laid_on.icon)
	var/icon/carpet = icon(boards.icon, boards.icon_state)
	tilt_check(boards.finish_type && seen_floor.GetPixel(16, 16) && seen_floor.GetPixel(16, 16) == carpet.GetPixel(16, 16) && seen_floor.GetPixel(7, 20) == carpet.GetPixel(7, 20) && shown_floor.plane == TILT_PLANE, "an upper floor shows the carpet laid on it")
	V.quarter = 90
	tilt_check(json_encode(V.piece_corners("front")) == "\[4,3]" && json_encode(V.piece_corners("laid")) == "\[3,2,4,1]", "with east at the top, a wall's front runs from the north-west corner to the south-west one")
	V.quarter = 0
	var/list/plain = V.piece_shade(V.raised_piece(locate(12, 16, 1), null, "#ff8000", "front", 0, TILT_STOREY, TILT_FACE, 0))
	tilt_check(plain.len == 20 && plain[17] == 1 && plain[19] == 0 && plain[16] == 1 && !plain[20] && !plain[1] && !plain[5] && !plain[9], "where nothing shades it, a wall has its own colour all over")
	// Behind the house, out of doors.
	V.centre = locate(12, 18, 1)
	tilt_check(!length(V.tilt_inside()), "out of doors they are in no building")
	V.cut_update(0, list())
	tilt_check(V.tilt_cut(locate(12, 16, 1)) == 0 && V.tilt_cut(locate(17, 11, 1)) == 0, "a house that hides the player goes down whole")
	V.centre = locate(12, 5, 1)
	V.cut_update(0, list())
	tilt_check(V.tilt_cut(locate(12, 10, 1)) == 99, "and stays whole when they stand in front of it")
	// The same house with an upstairs over the west room.
	for (var/x = 11 to 13)
		for (var/y = 11 to 15)
			new /obj/structure/loft/built(locate(x, y, 1))
	V.reader.levels = null
	V.sites.Cut()
	V.scanned.Cut()
	V.centre = locate(12, 13, 1)
	V.cut_update(0, list(V.reader.buildings[V.tilt_inside()[1]] = TRUE))
	tilt_check(V.tilt_inside().len == 1 && !V.hall_tile(), "a room with an upstairs over it is no hall")
	tilt_check(V.tilt_cut(locate(12, 10, 1)) == 0 && V.tilt_cut(locate(16, 10, 1)) == 0, "its house still opens on the viewer's side")
	tilt_check(V.tilt_cut(locate(12, 16, 1)) > 0, "and keeps the wall behind the room")

	// ---- A hall open to its roof, x 20 to 29, y 10 to 24: galleries of two storeys at x 21 and 28, and a walkway across at y 15 and 16 ----
	var/area/indoors = new
	indoors.location = AREA_INSIDE
	for (var/x = 20 to 29)
		for (var/y = 10 to 24)
			var/turf/T = locate(x, y, 1)
			indoors.contents += T
			var/walled = x == 20 || x == 29 || y == 10 || y == 24
			if (walled)
				new /obj/covers/brick_wall(T)
			else
				new /obj/covers/wood(T)
			if (walled || x == 21 || x == 28)
				new /obj/roof/wood/zombie_city(T)
			if (!walled && (x == 21 || x == 28 || y == 15 || y == 16))
				new /obj/structure/loft/built(T)
			if (!walled && (x == 21 || x == 28))
				var/obj/structure/loft/built/upper = new(T)
				upper.storey = 2
	V.reader.levels = null
	V.sites.Cut()
	V.scanned.Cut()
	for (var/list/spot in list(list(24, 20, "on the open floor"), list(24, 17, "beside the walkway"), list(24, 16, "under the walkway"), list(24, 15, "under its other side")))
		V.centre = locate(spot[1], spot[2], 1)
		var/list/edges = V.tilt_inside()
		tilt_check(edges.len && V.hall_tile(), "[spot[3]] they are in the hall")
		tilt_check(V.hall_ceiling(edges) == 3, "[spot[3]] both galleries show ([V.hall_ceiling(edges)])")
	for (var/list/spot in list(list(21, 18, "under a gallery"), list(24, 12, "in front of the walkway")))
		V.centre = locate(spot[1], spot[2], 1)
		V.cut_update(0, list(V.reader.buildings[locate(21, 18, 1)] = TRUE))
		var/list/left = list()
		for (var/x = 21 to 28)
			left["[V.tilt_cut(locate(x, 10, 1))]"] = TRUE
		tilt_check(left.len == 1 && left["0"], "[spot[3]] the hall's near wall goes down as one ([json_encode(left)])")
		tilt_check(V.tilt_cut(locate(24, 24, 1)) > 0, "[spot[3]] its far wall stays up")
	// From the open floor, the viewer in the north and a little to one side: the south side is the far one.
	V.centre = locate(24, 20, 1)
	var/list/round_hall = list()
	for (var/turf/T in V.tilt_inside())
		round_hall[V.reader.buildings[T]] = TRUE
	V.in_hall = TRUE
	V.view_ceiling = 3
	for (var/bearing in list(160, 200))
		V.cut_update(bearing, round_hall)
		var/list/far_side = list()
		for (var/x = 20 to 29)
			far_side["[V.tilt_cut(locate(x, 10, 1))]"] = TRUE
		tilt_check(far_side.len == 1 && !far_side["0"], "bearing [bearing], the hall's far side stands whole from end to end ([json_encode(far_side)])")
		var/near_x = bearing == 160 ? 20 : 29
		tilt_check(!V.tilt_cut(locate(24, 24, 1)) && !V.tilt_cut(locate(near_x, 18, 1)) && !V.tilt_cut(locate(near_x, 24, 1)), "and its near sides go down with their corner")
	V.cut_update(0, round_hall)
	tilt_check(!V.tilt_cut(locate(22, 10, 1)) && !V.tilt_cut(locate(27, 10, 1)), "in a square view what is in front of the open floor goes down")
	tilt_check(!V.tilt_cut(locate(21, 10, 1)) && !V.tilt_cut(locate(28, 10, 1)), "and so does the front of the galleries beside it, with the floor under them behind")
	tilt_check(V.tilt_cut(locate(20, 10, 1)) > 0 && V.tilt_cut(locate(29, 10, 1)) > 0, "but not the corners, where the walls behind the galleries end")
	tilt_check(V.tilt_cut(locate(21, 12, 1)) > 0 && V.tilt_cut(locate(28, 22, 1)) > 0 && V.tilt_cut(locate(29, 12, 1)) > 0 && V.tilt_cut(locate(29, 22, 1)) > 0, "while the galleries themselves and the walls behind them, which hide none of the open floor, stay whole")
	tilt_check(V.hall_floor[locate(21, 18, 1)] && V.hall_floor[locate(24, 16, 1)] && V.hall_floor[locate(24, 18, 1)] && !V.hall_floor[locate(21, 10, 1)] && !V.hall_floor[locate(24, 9, 1)], "the hall's floor goes on under its galleries and its walkway, up to the walls")
	// Storeys that come and go: the view turns from the south side's quarter on past square.
	V.cut_update(160, round_hall)
	for (var/turf/T in block(locate(20, 10, 1), locate(29, 24, 1)))
		V.tilt_cut(T)
	V.cuts_were = V.cuts
	V.cut_update(200, round_hall)
	var/turf/goes = locate(28, 18, 1)
	var/turf/comes = locate(21, 18, 1)
	tilt_check(V.storey_moved(goes, 1, -1) && !V.storey_moved(goes, 1, 1) && V.storey_moved(comes, 1, 1), "a gallery on the side the viewer comes round to goes, and the one across from it is back")
	tilt_check(!V.storey_moved(locate(24, 18, 1), 1, -1) && !V.storey_moved(locate(24, 10, 1), 1, 1), "the open floor and the far wall stay as they were")
	V.owner = viewer
	var/list/whole = V.raised_pieces(goes, V.cuts_were[goes])
	var/list/stub = V.raised_pieces(goes, V.tilt_cut(goes))
	var/list/at_once = list()
	V.run_later = TRUE
	V.swap_pieces(whole, stub, null, V.cuts_were[goes], V.tilt_cut(goes), at_once)
	var/fading = 0
	for (var/image/I as anything in V.leaving)
		fading += V.fades_out(I)
	tilt_check(fading && V.leaving.len == fading, "its floors and walls are kept while they fade out ([fading])")
	// With something multiplied over it, a half see-through piece would light up what is behind it.
	var/obj/covers/wood/boarding = new(goes)
	var/list/laid_floor = V.floor_piece(goes, boarding, 0, 1)
	var/image/free_view_picture/fading_floor = laid_floor[1]
	var/shade = json_encode(tilt_shade_of(fading_floor))
	var/light_before = V.lights[goes]
	V.fade_to(fading_floor, 0, TRUE)
	tilt_check(islist(tilt_shade_of(fading_floor)) && (fading_floor.appearance_flags & KEEP_TOGETHER) && !fading_floor.color && fading_floor.overlays.len == 2 && json_encode(tilt_shade_of(fading_floor)) == shade, "a floor that fades is drawn as one picture, its light on a face of its own")
	laid_floor[8] = goes
	V.lights[goes] = "#102030"
	V.light_pieces(list(laid_floor), list(goes = TRUE))
	tilt_check(!fading_floor.color && fading_floor.overlays.len == 2 && tilt_laid(fading_floor).len == 1, "new light goes onto that face")
	V.lights[goes] = light_before
	V.fade_to(fading_floor, 255)
	V.fades[fading_floor][4] = world.time
	V.fades_sweep()
	tilt_check(!(fading_floor.appearance_flags & KEEP_TOGETHER) && fading_floor.overlays.len == 2, "and once it is whole again it is drawn in parts")
	qdel(boarding)
	for (var/image/I as anything in V.leaving)
		V.fades[I][4] = world.time // their time is over
	V.fades_sweep()
	tilt_check(!V.leaving.len && !V.fades.len, "and are gone after that")
	V.swap_pieces(null, whole, null, V.tilt_cut(goes), V.cuts_were[goes], at_once)
	fading = 0
	for (var/image/I as anything in V.fades)
		fading += !I.alpha && !V.fades_out(I)
	tilt_check(fading && !V.leaving.len, "a gallery that is back begins unseen and comes up ([fading])")
	V.fades.Cut()
	// A lamp up there: hall_hide() has it blanked, as another system's picture in place of its own would.
	var/obj/structure/lamp/lamp_big/gallery_lamp = new(goes)
	storey_put_new(gallery_lamp, 1)
	var/list/burning = V.standing_picture(gallery_lamp)
	V.shown[gallery_lamp] = burning
	var/image/blank = loft_sight_blank(gallery_lamp)
	V.owner.images += blank
	V.others = V.other_pictures()
	var/list/stays = list()
	tilt_check(V.others[gallery_lamp] && V.let_leave(gallery_lamp, goes, stays, list()) && stays[gallery_lamp] == burning && V.fades_out(burning[FREE_PIC_IMAGE]), "a lamp on a gallery that goes fades out with it, though it is blanked at once (storey [storey_of(gallery_lamp)])")
	var/image/lamp_picture = burning[FREE_PIC_IMAGE]
	tilt_check(!lamp_picture.override, "and leaves it to the blank to hide the lamp itself, or the client would draw only that")
	var/image/its_light = image(null, gallery_lamp)
	V.fade_along(its_light, lamp_picture)
	V.fade_to(its_light, 255)
	tilt_check(!its_light.override, "light made while the lamp goes hides nothing when that comes back")
	V.fades -= its_light
	V.let_stay(gallery_lamp)
	tilt_check(lamp_picture.override && !V.fades_out(lamp_picture), "it hides the lamp again when its gallery comes back before it is gone")
	V.let_leave(gallery_lamp, goes, stays, list())
	V.fades[lamp_picture][4] = world.time
	V.fades_sweep()
	tilt_check(!V.shown[gallery_lamp], "and is gone after that")
	V.owner.images -= blank
	V.others = list()
	qdel(gallery_lamp)
	V.run_later = FALSE
	V.cuts_were = null
	tilt_check(!V.storey_moved(goes, 1, -1), "without an earlier look nothing fades")
	var/list/block_low = V.unseen_pieces(goes, 0)
	var/list/block_up = V.unseen_pieces(comes, 2.5)
	var/ground = 0
	for (var/list/piece in block_low + block_up)
		ground += !piece[6] && piece[7] // a piece on the ground in the colours of what is there
	tilt_check(block_low.len && block_up.len > block_low.len && !ground, "a tile out of sight shows a dark block, and the storeys over it, but nothing of what is on the ground there")
	// What a floor hides from someone on the second storey, at the foot of the screen south.
	V.cut_update(0, round_hall)
	V.look_bearing = 0
	V.view_storey = 1
	V.owner = viewer
	tilt_check(V.ceiled(locate(24, 16, 1), 1) && !V.ceiled(locate(24, 18, 1), 1), "the walkway is a floor over the hall")
	var/obj/structure/lamp/lamp_big/covered = new(locate(24, 19, 1))
	var/obj/structure/lamp/lamp_big/far_lamp = new(locate(24, 22, 1))
	tilt_check(V.floor_hides(covered, covered.loc), "a lamp on the ground behind the walkway is hidden by it")
	tilt_check(!V.floor_hides(far_lamp, far_lamp.loc), "and one farther back is not")
	var/obj/structure/concert/light/house/under = new(locate(24, 16, 1))
	var/obj/structure/concert/light/house/in_open = new(locate(24, 18, 1))
	tilt_check(!V.ceiling_gone(under, under.loc) && V.ceiling_gone(in_open, in_open.loc), "a house light hangs under the walkway, and goes with the ceiling over the open floor")
	tilt_check(!V.ceiling_gone(far_lamp, far_lamp.loc), "a light on a wall needs no ceiling")
	tilt_check(!V.left_out(under, under.loc) && V.left_out(in_open, in_open.loc), "so only the one with no ceiling is left out")
	viewer.mob = new /mob(locate(24, 17, 1))
	V.show_thing(in_open)
	var/list/came_up = V.shown[in_open]
	tilt_check(came_up && came_up[FREE_PIC_LOOK] == FREE_PIC_NONE && (came_up[FREE_PIC_IMAGE] in V.owner.images), "and it stays left out from the moment it comes into sight ([json_encode(came_up)])")
	V.hide_thing(in_open)
	QDEL_NULL(viewer.mob)
	qdel(under)
	qdel(in_open)
	for (var/kind in list(/obj/structure/concert/light/mover, /obj/structure/concert/light/strobe, /obj/structure/concert/light/laser))
		var/obj/structure/concert/light/on_truss = new kind(locate(24, 18, 1))
		tilt_check(tilt_hang(on_truss) > 0 && !V.ceiling_gone(on_truss, on_truss.loc), "[kind] hangs up on its truss, with or without a ceiling")
		qdel(on_truss)
	var/obj/structure/props/slot_machine/machine = new(locate(24, 18, 1))
	tilt_check(tilt_model(machine) && tilt_one_front(machine), "a slot machine has a shape from every side, and turns its back to its wall")
	qdel(machine)
	for (var/kind in list(/obj/structure/furnace, /obj/structure/furnace/blast_furnace, /obj/structure/furnace/lime_kiln, /obj/structure/furnace/kiln, /obj/structure/furnace/kiln/sandstone, /obj/structure/furnace/kiln/stone/campfire))
		var/obj/structure/furnace/oven = new kind(locate(24, 18, 1))
		var/cold_look = tilt_model(oven)?[2]
		oven.on = TRUE
		oven.update_icon()
		var/hot_look = tilt_model(oven)?[2]
		tilt_check(cold_look && hot_look && cold_look != hot_look && tilt_one_front(oven), "[kind] has a shape from every side, cold and lit, and turns its back to its wall ([cold_look], [hot_look])")
		qdel(oven)
	var/obj/structure/hydroponics_tray/planter/box = new(locate(24, 18, 1))
	var/empty_box = tilt_model(box)?[2]
	box.earth = 2
	box.crop = "corn"
	box.stage = 7
	box.update_icon()
	var/list/crop = box.tilt_grown()
	tilt_check(empty_box == "box" && tilt_model(box)?[2] == "box_full" && crop.len == 1, "a box of earth has a shape from every side, with its crop in it ([empty_box], [crop.len])")
	qdel(box)
	var/obj/structure/table/modern/billiard/west_end = new(locate(23, 20, 1))
	var/obj/structure/table/modern/billiard/east_end = new(locate(24, 20, 1))
	tilt_check(west_end.icon_state == "billiard[EAST]" && east_end.icon_state == "billiard[WEST]", "a billiard table of two pieces has a left and a right end ([west_end.icon_state], [east_end.icon_state])")
	var/list/cloth = tilt_table_art(west_end.icon, west_end.icon_state, SOUTH, west_end.tilt_legs, "billiard0")
	var/icon/cloth_top = cloth[1]
	tilt_check(cloth_top.GetPixel(16, 1) && cloth_top.GetPixel(2, 4) && cloth_top.GetPixel(2, 28), "its top is only its frame and cloth, without its legs")
	west_end.dir = EAST
	west_end.update_icon()
	tilt_check(west_end.icon_state == "billiard[EAST]" && west_end.dir == SOUTH, "turning a piece by hand leaves its ends as they were")
	if (!GLOB.moved_event)
		if (!GLOB.all_observable_events)
			GLOB.all_observable_events = list()
		GLOB.moved_event = new
	east_end.forceMove(locate(25, 20, 1))
	tilt_check(west_end.icon_state == "billiard0" && east_end.icon_state == "billiard0", "pieces pulled apart close ([west_end.icon_state], [east_end.icon_state])")
	east_end.forceMove(locate(23, 21, 1))
	tilt_check(west_end.icon_state == "billiard[NORTH]" && east_end.icon_state == "billiard[SOUTH]", "and join again where they meet ([west_end.icon_state], [east_end.icon_state])")
	east_end.icon_state = "billard"
	east_end.after_load()
	tilt_check(east_end.icon_state == "billiard[SOUTH]", "a piece from an older save takes its new picture")
	qdel(east_end)
	tilt_check(west_end.icon_state == "billiard0", "and what is left of it closes")
	qdel(west_end)
	// The middle of a leg of a turn.
	V.turn_from = 0
	V.turn_to = 45
	V.turn_start = world.time - 4
	V.turn_time = 9
	V.leg_nodes = list(0, 15, 30, 45)
	V.leg_nodes_at = world.time - 4
	V.leg_nodes_each = 3
	var/list/rest = V.leg_angles()
	var/rest_each = V.leg_each(rest)
	tilt_check(rest.len == 3 && abs(rest[1] - 20) < 0.01 && rest[2] == 30 && rest[3] == 45, "the rest of a leg goes through the steps it was laid out in ([json_encode(rest)])")
	tilt_check(abs(free_view_step_at(rest_each, 1) - 2) < 0.01 && abs(free_view_step_at(rest_each, 2) - 5) < 0.01 && free_view_step_at(3, 2) == 6, "each at its own time")
	tilt_check(json_encode(V.near_sides(2)) == json_encode(V.near_sides(40)) && V.near_sides(2).len == 2, "the sides that count as near stay the same all through it")
	V.turn_time = 0
	tilt_check(V.near_sides(2).len == 1 && V.near_sides(40).len == 2, "and go by the bearing while nothing turns")
	var/list/leg = V.leg_nodes
	V.order_begin(leg)
	var/image/ordered = image(null, far_lamp)
	ordered.plane = TILT_PLANE
	ordered.layer = V.tilt_layer(far_lamp, 1, TILT_THINGS)
	var/list/layers = V.order_layers(ordered, leg)
	var/worst = layers ? 0 : 1
	for (var/k = 1 to length(layers))
		V.depth_bearing = V.quarter + leg[k]
		V.depth_zero = view_depth_key(V.centre, V.depth_bearing)
		worst = max(worst, abs(layers[k] - V.tilt_layer(far_lamp, 1, TILT_THINGS)))
	tilt_check(worst < TILT_PART / 10, "a picture's order runs with the turn (off by [worst])")
	// A desk over two tiles, on a raised floor.
	var/mob/living/walker_at = new(locate(25, 21, 1))
	var/obj/structure/concert/decks/desk = new(locate(24, 20, 1))
	var/sunk = 0
	var/buried = 0
	for (var/bearing in list(-100, -57, -46, 0, 40, 90, 130, 145, 180, 225))
		V.depth_bearing = bearing
		V.depth_zero = view_depth_key(V.centre, bearing)
		for (var/turf/T in list(desk.loc, locate(25, 20, 1)))
			if (V.standing_layer(desk) <= V.tilt_layer(T, 0, TILT_TOP))
				sunk++
		// Who works at it from the north, seen from behind. More from the side they stand beside its picture.
		if (cos(bearing) > -0.7)
			continue
		for (var/x in list(24, 25))
			walker_at.loc = locate(x, 21, 1)
			if (V.standing_layer(desk) >= V.tilt_layer(walker_at, 0, TILT_CREATURES))
				buried++
	tilt_check(!sunk, "a desk two tiles wide is over the floor of both from every side ([sunk])")
	tilt_check(!buried, "and under who stands before it ([buried])")
	V.order_begin(list(0))
	var/image/desk_pic = image(null, desk)
	desk_pic.plane = TILT_PLANE
	desk_pic.layer = V.tilt_layer(desk, 0, TILT_THINGS)
	worst = 0
	for (var/start in list(-100, -10, 80, 170))
		var/list/way = list(0, 15, 30, 45)
		V.quarter = start
		V.order_begin(way)
		V.order_bring(desk_pic)
		worst = max(worst, abs(desk_pic.layer - V.tilt_layer(desk, 0, TILT_THINGS)))
		layers = V.order_layers(desk_pic, way)
		var/end_bearing = V.depth_bearing
		var/end_zero = V.depth_zero
		for (var/k = 1 to way.len)
			V.depth_bearing = start + way[k]
			V.depth_zero = view_depth_key(V.centre, V.depth_bearing)
			worst = max(worst, abs(layers[k] - V.tilt_layer(desk, 0, TILT_THINGS)))
		V.depth_bearing = end_bearing
		V.depth_zero = end_zero
	tilt_check(worst < TILT_PART / 10, "all through a turn (off by [worst])")
	// The client hangs pictures from the lower left corner on the screen of all the tiles a thing covers.
	var/list/hangs = list()
	for (var/side in list(0, 90, 180, 270))
		V.quarter = side
		hangs += json_encode(V.wide_corner(desk))
	tilt_check(jointext(hangs, " ") == "\[0,0] \[0,0] \[-32,0] \[0,-32]", "and is drawn on its own tiles from each side ([jointext(hangs, " ")])")
	var/image/on_tiles = V.model_picture(desk, tilt_model(desk))[FREE_PIC_IMAGE]
	V.quarter = 0
	var/image/unturned = V.model_picture(desk, tilt_model(desk))[FREE_PIC_IMAGE]
	tilt_check(on_tiles.pixel_w == unturned.pixel_w && on_tiles.pixel_z == unturned.pixel_z + 32, "its picture too")
	V.quarter = 0
	V.order_leg = null
	V.order_begin(leg)
	qdel(desk)
	qdel(walker_at)
	V.leg_nodes = null
	V.order_leg = null
	// Someone who walks. The floor pieces of an upper storey are in the same order as they are.
	var/mob/living/walker = new(locate(24, 20, 1))
	walker.straight_slide = list(0, -32, world.time, 10) // north, away from a viewer in the south
	tilt_check(abs(order_slide_rows(walker, 0, 1) - 1) < 0.01 && !order_slide_rows(walker, 0, -1), "until they are there, they go by the nearer of the two tiles")
	// The next step begins a little before the last one is over, so a slide round a corner has a rest of that in it.
	walker.straight_slide = list(-32, 4, world.time, 10) // east, away from a viewer in the south west, after a step south
	tilt_check(abs(V.order_slide_rows(walker, sin(52), cos(52)) - sin(52)) < 0.001 && abs(order_slide_rows(walker, sin(52), cos(52)) - sin(52)) < 0.001, "what is left of the step before doesn't put them under the floor of the tile they leave ([V.order_slide_rows(walker, sin(52), cos(52))])")
	walker.straight_slide = list(-4, 32, world.time, 10) // south, nearer, after a step east
	tilt_check(!V.order_slide_rows(walker, sin(52), cos(52)), "and somebody who comes nearer still goes by their own tile")
	walker.straight_slide = list(0, -32, world.time, 10)
	V.order_begin(leg)
	var/image/walks = image(null, walker)
	walks.plane = TILT_PLANE
	walks.layer = V.tilt_layer(walker, 1, TILT_CREATURES)
	var/list/walking = V.order_layers(walks, leg, 6)
	walker.straight_slide = null
	var/list/standing = V.order_layers(walks, leg, 6)
	// A diagonal is two moves in one tick. A turned view draws one slide for both, at the end of the tick.
	var/list/turned_before = sun_shadow_turned_clients
	sun_shadow_turned_clients = list("a turned view")
	walker.step_lag_drawn(-32, 0, 6)
	walker.step_lag_drawn(-32, -32, 6)
	var/list/waits = walker.turned_slide_pending
	var/last_waits = waits && waits[1] == -32 && waits[2] == -32
	human_tile_slides_flush()
	tilt_check(last_waits && !walker.turned_slide_pending && !walker.pixel_x && !walker.pixel_y, "a diagonal step in a turned view is one slide, from the tile they left ([json_encode(waits)])")
	sun_shadow_turned_clients = turned_before
	walker.straight_slide = null
	tilt_check(walking[1] - standing[1] > TILT_ROW * 0.9 && walking[2] > standing[2] + TILT_ROW / 2 && walking[4] == standing[4], "in a turn too, and by their own once they are ([json_encode(walking)], [json_encode(standing)])")
	V.leg_nodes = null
	V.order_leg = null
	qdel(walker)
	var/list/had_pieces = V.raised_pieces(locate(24, 24, 1), 99)
	var/list/had_images = list()
	for (var/list/piece in had_pieces)
		had_images += piece[1]
	var/list/new_pieces = V.raised_pieces(locate(24, 24, 1), 99)
	var/list/kept_pieces = V.raised_keep(had_pieces, new_pieces)
	tilt_check(had_images.len && kept_pieces.len == had_images.len && (new_pieces[1][1] in had_images), "pieces of a tile that are the same again are kept ([kept_pieces.len] of [had_images.len])")
	new_pieces = V.raised_pieces(locate(24, 24, 1), 0)
	kept_pieces = V.raised_keep(had_pieces, new_pieces)
	tilt_check(kept_pieces.len < new_pieces.len, "and those of a wall that is cut away now are not")
	// The galleries come into sight: what is hidden up there is told to the client again once it has them.
	var/mob/viewer_mob = viewer.mob
	var/mob/living/human/tilt_probe/guest/guest = new(locate(24, 18, 1))
	var/top_before = V.hall_top
	viewer.mob = guest
	V.hall_top = 0
	V.hall_look(2)
	tilt_check(guest.told_again == 1 && guest.see_invisible >= storey_hide_level(2), "what is hidden on the galleries' storeys is told again after they come into sight")
	V.hall_look(2)
	tilt_check(guest.told_again == 1, "but not while they stay in sight")
	// Somebody on stairs through the floor of a gallery that is cut away, seen from the floor of the hall.
	V.view_storey = 0
	V.cut_update(200, round_hall)
	var/turf/near_stairs = locate(28, 18, 1)
	var/turf/far_stairs = locate(21, 18, 1)
	for (var/turf/T in list(near_stairs, far_stairs))
		V.sites[T] = V.tilt_site(T)
		V.scanned[T] = world.time + 1000
	var/mob/living/human/tilt_probe/taker = new(near_stairs)
	taker.invisibility = storey_hide_level(1)
	V.hall_passed(taker)
	var/image/taker_blank = guest.loft_under_blanks?[taker]
	tilt_check(taker_blank && (taker_blank in viewer.images), "somebody who comes to a cut away gallery is hidden at once")
	V.hall_passed(taker)
	tilt_check(guest.loft_under_blanks?[taker] == taker_blank, "once")
	taker.invisibility = 0
	V.hall_passed(taker)
	tilt_check(!guest.loft_under_blanks?[taker] && !(taker_blank in viewer.images), "and shown at once when they are on the ground")
	var/datum/storey_climb/tilt_probe/stairs_down = new
	stairs_down.start = near_stairs
	stairs_down.from_storey = 1
	stairs_down.through = TRUE
	stairs_down.rungs = TRUE
	stairs_down.rise = TILT_STOREY
	stairs_down.time = 12
	stairs_down.begin(0, 0)
	V.climb_fade(image(null, taker), stairs_down)
	tilt_check(stairs_down.asked == "0 1", "on the way down they only come into sight ([stairs_down.asked])")
	stairs_down.from_storey = 0
	stairs_down.to_storey = 1
	V.climb_fade(image(null, taker), stairs_down)
	tilt_check(stairs_down.asked == "1 0", "and on the way up only leave it ([stairs_down.asked])")
	taker.loc = far_stairs
	stairs_down.start = far_stairs
	V.climb_fade(image(null, taker), stairs_down)
	tilt_check(stairs_down.asked == "1 1", "through the floor of a gallery that shows, they do both ([stairs_down.asked])")
	stairs_down.asked = null
	stairs_down.through = FALSE
	V.climb_fade(image(null, taker), stairs_down)
	tilt_check(isnull(stairs_down.asked), "and with no floor between, neither")
	taker.invisibility = storey_hide_level(1)
	V.hall_passed(taker)
	tilt_check(!guest.loft_under_blanks?[taker], "whoever comes to a gallery that shows is not hidden")
	V.lights[far_stairs] = "#203040"
	tilt_check(V.creature_light(taker) == "#203040", "they are drawn in the light of their tile")
	qdel(taker)
	V.hall_top = top_before
	viewer.mob = viewer_mob
	qdel(guest)
	V.owner = null
	V.view_storey = 0
	V.in_hall = FALSE
	V.centre = locate(21, 18, 1)
	tilt_check(V.tilt_inside().len == 1 && !V.hall_tile(), "the room under a gallery is no hall")
	// Two windows side by side in an upper wall.
	V.quarter = 0
	V.cut_update(0, list())
	var/obj/structure/window/classic/first_pane = new(locate(5, 5, 1))
	new /obj/structure/window/classic(locate(6, 5, 1))
	V.sites.Cut()
	V.scanned.Cut()
	var/list/faces = list()
	for (var/list/piece in V.raised_pieces(first_pane.loc, 99))
		faces[piece[2]]++
	tilt_check(faces["front"] == 1 && faces["left"] == 1 && !faces["right"], "between two windows in a row there is no side ([json_encode(faces)])")
	qdel(V)

	// ---- Doors ----
	var/datum/free_view/civ13/D = new(null)
	D.reader = new /datum/side_view(null, null)
	D.centre = locate(4, 4, 1)
	D.quarter = 0
	var/turf/doorway = locate(4, 27, 1)
	var/turf/window_at = locate(5, 27, 1)
	for (var/turf/T in block(locate(2, 27, 1), locate(6, 27, 1)))
		for (var/atom/movable/A in T)
			qdel(A)
		new /obj/roof/wood/zombie_city(T)
		if (T != doorway && T != window_at)
			new /obj/covers/brick_wall(T)
	new /obj/structure/window(window_at)
	var/obj/structure/simple_door/key_door/anyone/wood/door = new(doorway)
	tilt_check(tilt_solid(door) == TILT_SHAPE_DOOR, "a door has a shape")
	for (var/gone in list(FALSE, TRUE))
		for (var/turf/T in block(locate(2, 27, 1), locate(6, 27, 1)))
			D.cuts[T] = gone ? 0 : 99
		var/list/own = D.door_pieces(door, SOUTH, 0, 0)
		var/list/round_it = list()
		for (var/list/piece in D.raised_pieces(doorway, D.cuts[doorway]))
			if (piece[8] && piece[5] < TILT_CREATURES) // not what hides the roof's own picture, nor the roof
				round_it += list(piece)
		var/list/beside_it = list()
		for (var/list/piece in D.raised_pieces(locate(3, 27, 1), D.cuts[doorway]))
			beside_it += piece[2]
		var/list/pane = list()
		for (var/list/piece in D.raised_pieces(window_at, D.cuts[doorway]))
			if (piece[8])
				pane += list(piece)
		var/list/low = list()
		for (var/list/piece in D.raised_pieces(window_at, D.cuts[doorway]))
			var/image/drawn = piece[1]
			if ("[drawn.icon]" == "icons/effects/tilt_low_windows.dmi")
				low += drawn.icon_state
		tilt_check(gone ? ("window_ew" in low) && ("window_edge" in low) : !low.len, "a window shows on its wall only where that is cut low ([json_encode(low)])")
		// The first overlay of a face is what the wall is built of (walls_raised.dm).
		var/image/face = own[1][1]
		if (gone)
			tilt_check(own.len == 1 && own[1][4] == TILT_DOOR && face.override && face.icon_state == door.icon_state, "in a wall that is cut away a door stands by itself")
			tilt_check(!round_it.len && ("right" in beside_it), "between the ends of what is left of the wall ([round_it.len], [json_encode(beside_it)])")
			var/image/sill = pane[1][1]
			tilt_check(pane.len == 5 && tilt_laid(sill).len == 1, "which runs on under a window, that shows on it, up to the door ([pane.len])")
		else
			tilt_check(own.len == 1 && !own[1][8] && face.override, "a shut door in a whole wall is drawn with the wall")
			var/image/front = round_it[1][1]
			tilt_check(round_it[1][4] == TILT_STOREY && tilt_laid(front).len == 2 && !("right" in beside_it), "which joins the wall beside it ([json_encode(beside_it)])")
	for (var/turf/T in block(locate(2, 27, 1), locate(6, 27, 1)))
		D.cuts[T] = 99
	tilt_check(D.door_way(door) == SOUTH, "a door faces across its wall ([dir2text(D.door_way(door))])")
	// What a wall is built of covers its whole face, in pieces the client stretches round the middle of the face.
	for (var/list/span in list(list(0, TILT_STOREY), list(TILT_DOOR, TILT_STOREY - TILT_DOOR), list(0, 8)))
		for (var/mutable_appearance/laid in list(tilt_wall_overlay("brick", span[1], span[2]), tilt_wall_direct_overlay("brick", span[1], span[2])))
			var/reached = 0
			var/fits = TRUE
			for (var/image/part as anything in laid.overlays)
				var/matrix/M = matrix(part.transform)
				var/icon/cut = icon(part.icon)
				if (cut.Height() != 32)
					fits = FALSE
				var/foot = 16 + M.e * -16 + M.f
				if (abs(foot - reached) > 0.01)
					fits = FALSE
				reached = foot + 32 * M.e
			tilt_check(fits && reached >= 31.99, "bricks from [span[1]], [span[2]] high, cover the face ([reached] of 32)")
	// A swing: the picture changes as it starts, and the way opens as it ends.
	var/list/door_kept = list()
	D.owner = new /datum/tilt_probe_owner
	D.solid_look(door, TILT_SHAPE_DOOR, SOUTH, door_kept, list(0), 0, list(), list(), list(), FALSE)
	D.solids = door_kept
	var/list/door_then = door_kept[door]
	var/image/door_blank = door_then[3][1][1]
	D.read_site(doorway)
	door.icon_state = "[door.basic_icon]open"
	var/image/swinging = D.tilt_opening_overlay(door, TILT_STOREY, "#ffffff")
	var/image/swung = swinging.overlays[1]
	tilt_check(swung.icon_state == door.basic_icon, "a door that starts to open is drawn shut in its wall ([swung.icon_state])")
	D.solid_look(door, TILT_SHAPE_DOOR, SOUTH, door_kept, list(0), 0, list(), list(), list(), FALSE)
	var/swing_mark = D.marks[doorway]
	var/list/door_now = door_kept[door]
	tilt_check(door_now[3][1][1] == door_blank, "and leaves the top of that wall over it")
	door.density = FALSE
	D.solid_look(door, TILT_SHAPE_DOOR, SOUTH, door_kept, list(0), 0, list(), list(), list(), FALSE)
	var/list/door_site = D.sites[doorway]
	var/list/door_ajar = door_site[7] // TILT_AJAR
	tilt_check(door_ajar["0"] == door && D.marks[doorway] != swing_mark, "and its wall is drawn anew once it has opened ([swing_mark], [D.marks[doorway]])")
	// One that comes into sight shut, in a wall drawn before it.
	door.density = TRUE
	D.read_site(doorway)
	var/list/wall_then = D.raised_pieces(doorway, 99)
	D.raised[doorway] = list("", wall_then, null, 0, 99, 0, 0)
	D.raised_from = D.centre
	var/list/wall_gone = list()
	D.solids = list()
	D.solid_look(door, TILT_SHAPE_DOOR, SOUTH, list(), list(0), 0, list(), list(), wall_gone, FALSE)
	tilt_check(!D.raised[doorway] && isnull(D.raised_from) && length(wall_gone) == wall_then.len, "a shut door that comes into sight has its wall drawn after its blank ([length(wall_gone)] of [wall_then.len])")
	door.density = FALSE
	D.read_site(doorway)
	// Whoever stands in a broken window: at the side of the wall that the viewer sees, not in the middle of it.
	for (var/obj/structure/window/unbroken in window_at)
		qdel(unbroken)
	var/obj/structure/window_frame/broken_one = new(window_at)
	broken_one.jagged = TRUE
	D.read_site(window_at)
	var/glass_mark = D.marks[window_at]
	var/list/glass_low = D.low_window_pieces(window_at, broken_one, 0)
	var/image/glass_edge = glass_low[2][1]
	broken_one.jagged = FALSE
	D.read_site(window_at)
	var/list/clear_low = D.low_window_pieces(window_at, broken_one, 0)
	var/image/clear_edge = clear_low[2][1]
	tilt_check(glass_edge.icon_state == "broken_edge" && clear_edge.icon_state == "empty_edge", "glass knocked out of a frame is gone from the picture ([glass_edge.icon_state], [clear_edge.icon_state])")
	tilt_check(D.marks[window_at] != glass_mark, "and its wall is drawn anew then")
	tilt_check(!work_gives(broken_one) && work_gives(new /obj/structure/closet), "a window that is worked on stays where it is, or its wall would jump along")
	D.depth_bearing = 45
	D.cuts[window_at] = 99
	var/mob/living/human/tilt_probe/climbs_in = new(window_at)
	var/list/sill = D.sill_of(climbs_in)
	tilt_check(sill && sill[1] == 0 && sill[2] == -16 && sill[3] == 11 && sill[4] > 0.6 && sill[4] < 0.71, "somebody in a broken window stands on its sill, over the wall beside it ([json_encode(sill)])")
	D.depth_bearing = 225
	sill = D.sill_of(climbs_in)
	tilt_check(sill && sill[2] == 16, "at the other side of the wall from there ([json_encode(sill)])")
	D.depth_bearing = 45
	climbs_in.straight_slide = list(0, 32, world.time, 50)
	sill = D.sill_of(climbs_in)
	tilt_check(sill && !sill[2] && sill[4] < 0, "nothing shows of them on their way from behind the wall ([json_encode(sill)])")
	tilt_check(sill?.len == 5 && sill[5][2] == -16 && sill[5][3] == 11, "and straight on they come out of the opening ([json_encode(sill)])")
	climbs_in.straight_slide = null
	D.cuts[window_at] = 0
	sill = D.sill_of(climbs_in)
	tilt_check(sill && !sill[2] && sill[3] == 8 && !sill[4], "in a wall that is cut low they stand on it ([json_encode(sill)])")
	climbs_in.loc = locate(5, 25, 1)
	tilt_check(!D.sill_of(climbs_in), "elsewhere no window has to do with them")
	// Furniture that slides from a nearer tile keeps that tile's order, or its floor would hide the foot.
	D.glides = list("\ref[climbs_in]" = list(0, 0, world.time, 50, 0, -32))
	tilt_check(abs(D.glide_rows(climbs_in) - cos(45)) < 0.01, "a thing that slides away is as near as the tile it leaves")
	D.glides = null
	qdel(climbs_in)
	D.solids = door_kept
	D.owner = null
	var/list/open = D.door_pieces(door, SOUTH, 0, 0)
	tilt_check(open.len == 1 && open[1][4] == TILT_DOOR && open[1][8], "an open one stands in its doorway")
	tilt_check(D.walled(doorway, 0) && !D.room(doorway), "which is still a part of its wall")
	var/list/over = D.raised_pieces(doorway, 99)
	var/lintel = 0
	for (var/list/piece in over)
		if (piece[2] == "front" && piece[3] == TILT_DOOR && piece[4] >= TILT_STOREY - TILT_DOOR)
			lintel++
	tilt_check(lintel == 1, "and the wall goes on over it ([lintel])")
	// Swinging shut it is drawn shut already, though one can't yet count on it.
	door.state = TRUE
	door.isSwitchingStates = TRUE
	door.update_icon()
	D.read_site(doorway)
	var/list/shutting = D.door_pieces(door, SOUTH, 0, 0)
	var/list/shutting_in = D.sites[doorway]
	tilt_check(!door.density && !shutting[1][8] && shutting_in[2]["0"] == door && !length(shutting_in[7]), "a door that swings shut is drawn shut in its wall")
	door.isSwitchingStates = FALSE
	door.update_icon()
	D.read_site(doorway)
	shutting_in = D.sites[doorway]
	tilt_check(!shutting_in[2]["0"] && shutting_in[7]["0"] == door && D.door_pieces(door, SOUTH, 0, 0)[1][8], "and open again when it is thrown back")
	var/obj/structure/simple_door/key_door/anyone/blast_door/heavy = new(locate(4, 24, 1))
	heavy.density = FALSE
	heavy.state = TRUE
	heavy.isSwitchingStates = TRUE
	tilt_check(!heavy.door_looks_shut(), "a blast door is drawn open until it has moved")
	qdel(heavy)
	// A wall without a roof of its own, round a room that has one.
	tilt_check(D.roof_piece(doorway), "in a wall that is roofed, so is the tile of an open door")
	for (var/turf/T in list(locate(3, 27, 1), window_at))
		for (var/obj/roof/R in T)
			qdel(R)
	new /obj/covers/brick_wall(window_at)
	D.sites = list()
	D.read_site(doorway)
	tilt_check(!D.roof_piece(doorway), "in one that has no roof the wall's top goes on over the open door")

	// A shut door upstairs, in a wall that is cut away for the viewer: it stands alone, on its floor.
	var/turf/landing = locate(9, 27, 1)
	var/list/up_there = list(new /obj/structure/loft/wall/built(locate(8, 27, 1)), new /obj/structure/loft/wall/built(locate(10, 27, 1)), new /obj/structure/loft/built(landing))
	var/obj/structure/simple_door/key_door/anyone/wood/upper_door = new(landing)
	upper_door.storey_fitting_put(1)
	up_there += upper_door
	for (var/turf/T in block(locate(8, 27, 1), locate(10, 27, 1)))
		D.read_site(T)
		D.cuts[T] = 1
	var/laid_there = 0
	for (var/list/piece in D.raised_pieces(landing, 1))
		laid_there += piece[2] == "laid"
	tilt_check(!D.door_in_wall(upper_door) && laid_there == 1, "the floor shows under a shut door upstairs whose wall is cut away ([laid_there])")
	tilt_check(los_open_doorway(upper_door, 1) && !los_open_doorway(upper_door), "and from upstairs it stays in sight along its wall")
	for (var/piece_there in up_there)
		qdel(piece_there)

	// ---- Backs to the wall ----
	// What is drawn from the front only stands with its back to its wall, here the one from 2,27 to 6,27, and shows a plain back from behind.
	var/list/stood = list("3,26" = SOUTH, "3,28" = NORTH, "7,27" = EAST, "1,27" = WEST, "9,30" = SOUTH)
	for (var/spot in stood)
		var/list/xy = splittext(spot, ",")
		var/turf/T = locate(text2num(xy[1]), text2num(xy[2]), 1)
		var/front = stood[spot]
		var/obj/structure/closet/locker = new(T)
		tilt_check(D.stand_way(locker) == front, "a locker at [spot] faces [dir2text(front)] ([dir2text(D.stand_way(locker))])")
		for (var/way in cardinal)
			var/list/pieces = D.solid_pieces(locker, TILT_SHAPE_BOX, way)
			var/own = 0
			var/hides = 0
			for (var/list/piece in pieces)
				var/image/I = piece[1]
				own += I.icon == locker.icon
				hides += I.override
			tilt_check(pieces.len == 2 && own == (way == front) && hides == 1, "and shows its doors on that side only ([spot] from [dir2text(way)]: [pieces.len], [own], [hides])")
		qdel(locker)
		var/obj/structure/reagent_dispensers/fountain/cooler = new(T)
		var/list/turned = D.model_picture(cooler, tilt_model(cooler))[FREE_PIC_MODEL]
		tilt_check(tilt_model_side(0, turned[2]) == list("[SOUTH]" = 0, "[EAST]" = 4, "[NORTH]" = 8, "[WEST]" = 12)["[front]"], "a water cooler there does the same ([turned[2]])")
		qdel(cooler)
	// In a row they face across it, also beside another wall.
	new /obj/covers/brick_wall(locate(12, 30, 1))
	var/obj/structure/closet/near_wall = new(locate(11, 30, 1))
	var/obj/structure/closet/next_to_it = new(locate(10, 30, 1))
	tilt_check(D.stand_way(near_wall) == SOUTH && D.stand_way(next_to_it) == SOUTH, "a row of lockers faces one way ([dir2text(D.stand_way(near_wall))])")
	qdel(next_to_it)
	tilt_check(D.stand_way(near_wall) == WEST, "and one alone turns its back to the wall at its side")
	qdel(near_wall)
	var/obj/structure/table/rack/open_rack = new(locate(3, 28, 1))
	var/list/through = D.solid_pieces(open_rack, TILT_SHAPE_BOX, SOUTH)
	var/image/seen_through = through[2][1]
	tilt_check(through.len == 2 && seen_through.override && seen_through.icon == open_rack.icon, "a rack is open from behind too")
	qdel(open_rack)
	var/obj/structure/closet/crate/chest = new(locate(3, 28, 1))
	through = D.solid_pieces(chest, TILT_SHAPE_BOX, SOUTH)
	seen_through = through[2][1]
	tilt_check(through.len == 2 && seen_through.icon == chest.icon, "a crate is the same from behind")
	qdel(chest)
	// Adjacency cache expires by look count even when settled rows audit on looks not divisible by 3.
	D.run_later = TRUE
	var/obj/structure/table/tbl_a = new(locate(8, 30, 1))
	var/obj/structure/table/tbl_b = new(locate(9, 30, 1))
	var/list/adj_kept = list()
	var/list/adj_fresh = list()
	var/list/adj_gone = list()
	D.looks = 1
	D.solid_look(tbl_a, TILT_SHAPE_TABLE, SOUTH, adj_kept, list(0), 0, list(), adj_fresh, adj_gone, FALSE)
	var/adj_with = D.solid_adj[tbl_a]?[3]
	qdel(tbl_b)
	D.looks = 7
	D.solid_look(tbl_a, TILT_SHAPE_TABLE, SOUTH, adj_kept, list(0), 0, list(), adj_fresh, adj_gone, FALSE)
	var/adj_without = D.solid_adj[tbl_a]?[3]
	tilt_check(adj_with && adj_without && adj_with != adj_without && D.solid_adj[tbl_a]?[4] == 7, "table adjacency cache expires on non-multiple-of-3 looks ([adj_with] -> [adj_without])")
	qdel(tbl_a)
	qdel(D)

	// ---- Fix 1, 2, 3 regressions: seat lift/offset/layering, seated dance legs, diagonal sitting & bed-lying, watched views ----
	var/mob/living/human/tilt_probe/seat_mob = new(locate(4, 29, 1))
	var/obj/item/weapon/barstool/bs = new(locate(4, 29, 1))
	seat_mob.buckled = bs
	seat_mob.pixel_y = 5
	tilt_check(tilt_on_seat(seat_mob) == 11, "barstool lifts sitter 11 px ([tilt_on_seat(seat_mob)])")
	tilt_check(!tilt_seat_offset(seat_mob), "barstool has no horizontal offset")
	tilt_check(tilt_seat_pixel_y(seat_mob) == 5, "barstool pixel_y is cancelled on rotated views ([tilt_seat_pixel_y(seat_mob)])")
	qdel(bs)
	var/obj/structure/bed/chair/office/off_c = new(locate(4, 29, 1))
	seat_mob.buckled = off_c
	seat_mob.pixel_y = 0
	tilt_check(tilt_on_seat(seat_mob) == 6, "office chair lifts sitter 6 px ([tilt_on_seat(seat_mob)])")
	off_c.dir = SOUTH
	var/list/chair_off = tilt_seat_offset(seat_mob)
	tilt_check(chair_off && chair_off[1] == 0 && chair_off[2] == -2, "south chair shifts sitter 2 px forward")
	qdel(off_c)
	var/obj/structure/bed/chair/comfy/fancy_sofa/l/sl = new(locate(4, 29, 1))
	sl.dir = SOUTH
	seat_mob.buckled = sl
	tilt_check(tilt_on_seat(seat_mob) == 6, "fancy sofa lifts sitter 6 px ([tilt_on_seat(seat_mob)])")
	var/list/sl_off = tilt_seat_offset(seat_mob)
	tilt_check(sl_off && sl_off[1] == -3 && sl_off[2] == -4, "south fancy_sofa/l shifts forward 4 and inboard -3")
	var/datum/free_view/civ13/SFV = new(null)
	SFV.quarter = 0
	var/list/diag_sofa = SFV.sofa_pieces(sl, SOUTH | EAST, 0, 0)
	var/diag_covers = 0
	for (var/list/piece in diag_sofa)
		if (piece[5] >= TILT_CREATURES)
			diag_covers++
	tilt_check(!diag_covers, "front-diagonal sofa armrest does not clip sitter ([diag_covers])")
	var/list/side_sofa = SFV.sofa_pieces(sl, EAST, 0, 0)
	var/side_covers = 0
	for (var/list/piece in side_sofa)
		if (piece[5] >= TILT_CREATURES)
			side_covers++
	tilt_check(side_covers > 0, "pure side sofa view keeps arm/back in front of sitter ([side_covers])")
	qdel(sl)
	var/obj/structure/bed/chair/comfy/diner_booth/db = new(locate(4, 29, 1))
	db.dir = EAST
	seat_mob.buckled = db
	var/list/db_off = tilt_seat_offset(seat_mob)
	tilt_check(tilt_on_seat(seat_mob) == 6 && db_off && db_off[1] == 4 && db_off[2] == 0, "east diner booth lifts 6 and shifts +4 east")
	qdel(db)
	var/obj/structure/bed/sofa/bs_sofa = new(locate(4, 29, 1))
	seat_mob.buckled = bs_sofa
	seat_mob.lying = TRUE
	tilt_check(!tilt_bed_lying(seat_mob), "sofa with buckle_lying=FALSE is not bed-lying")
	qdel(bs_sofa)
	var/obj/structure/bed/wood/real_bed = new(locate(4, 29, 1))
	real_bed.dir = SOUTH
	seat_mob.buckled = real_bed
	tilt_check(tilt_bed_lying(seat_mob) && tilt_on_seat(seat_mob) == 9, "bed sleeper uses tilt_bed_lying at SOLID_TABLE_UP")
	var/list/bp_s = SFV.bed_lying_place(real_bed)
	tilt_check(bp_s[3] == 1 && bp_s[4] == 0 && bp_s[5] == 0 && bp_s[6] == 1, "south bed lays head north")
	real_bed.dir = EAST
	var/list/bp_e = SFV.bed_lying_place(real_bed)
	tilt_check(bp_e[4] == -1 && bp_e[5] == 1, "east bed lays head west")
	seat_mob.buckled = null
	tilt_check(!tilt_bed_lying(seat_mob) && !seat_mob.creature_depth_between(22.5, 0, "probe"), "floor lying still keeps the quarter")
	// Seated dances bend legs with steady = 2.
	var/obj/effect/dance_rig/tilt_probe/fake_rig = new
	fake_rig.home = EAST
	for (var/dn in list("seat bop", "seat wave", "seat sway"))
		var/list/dsteps = dance_steps(dn, fake_rig)
		var/list/dp = dsteps[1][4]
		tilt_check(dp["r_leg"] == 74 && dp["r_knee"] == -72 && dp["steady"] == 2, "[dn] facing east bends legs with steady=2")
	fake_rig.home = SOUTH
	for (var/dn in list("seat bop", "seat wave", "seat sway"))
		var/list/dsteps = dance_steps(dn, fake_rig)
		var/list/dp = dsteps[1][4]
		tilt_check(dp["r_leg"] == 10 && dp["r_short"] == 4 && dp["steady"] == 2, "[dn] facing south shortens legs with steady=2")
	qdel(fake_rig)
	// limb_view_watched checks owner's render_target in client person_sources.
	var/obj/effect/limb_between/tilt_probe/watch_b = new
	var/obj/effect/limb_rig/tilt_probe/watch_r = new
	watch_r.owner = seat_mob
	watch_r.render_target = "*limb-rig-probe"
	watch_b.main = watch_r
	watch_b.render_target = "*limb-between-probe"
	tilt_check(!core_hooks().limb_view_watched(watch_b), "unwatched limb_between returns FALSE")
	watch_b.main = null
	qdel(watch_b)
	watch_r.owner = null
	qdel(watch_r)
	qdel(real_bed)
	qdel(seat_mob)
	qdel(SFV)

	// ---- Printed rooms (Sol Zero): window tops, near door cutaway, and out-of-sight roof ----
	var/datum/free_view/civ13/PR = new(null)
	PR.reader = new /datum/side_view(null, null)
	for (var/turf/T in block(locate(14, 24, 1), locate(20, 30, 1)))
		for (var/atom/movable/A in T)
			qdel(A)
		T.ChangeTurf(/turf/floor/dirt/dust/regolith, FALSE, FALSE)
	for (var/x in 16 to 18)
		for (var/y in 26 to 28)
			var/turf/F = locate(x, y, 1)
			F.ChangeTurf(/turf/floor/printed, FALSE, FALSE)
			new /obj/roof/printed(F)
	for (var/x in 15 to 19)
		locate(x, 25, 1).ChangeTurf(/turf/wall/printed, FALSE, FALSE)
		locate(x, 29, 1).ChangeTurf(/turf/wall/printed, FALSE, FALSE)
	for (var/y in 26 to 28)
		locate(15, y, 1).ChangeTurf(/turf/wall/printed, FALSE, FALSE)
		locate(19, y, 1).ChangeTurf(/turf/wall/printed, FALSE, FALSE)
	var/turf/p_win_s = locate(17, 25, 1)
	p_win_s.ChangeTurf(/turf/floor/printed, FALSE, FALSE)
	new /obj/structure/window/printed(p_win_s)
	var/turf/p_win_e = locate(19, 27, 1)
	p_win_e.ChangeTurf(/turf/floor/printed, FALSE, FALSE)
	new /obj/structure/window/printed(p_win_e)
	var/turf/p_hatch_t = locate(17, 29, 1)
	p_hatch_t.ChangeTurf(/turf/floor/printed, FALSE, FALSE)
	var/obj/structure/simple_door/habitat_hatch/printed/p_hatch = new(p_hatch_t)
	// (1) Wall top over both E-W and N-S printed windows is drawn from all four cardinal quarters.
	for (var/turf/WT in list(p_win_s, p_win_e))
		var/tops_ok = 0
		for (var/q in list(0, 90, 180, 270))
			PR.quarter = q
			PR.sites = list()
			PR.scanned = list()
			var/has_top = FALSE
			for (var/list/piece in PR.raised_pieces(WT, 99))
				if (piece[2] == "top" && piece[3] == TILT_STOREY && piece[5] == TILT_TOP)
					has_top = TRUE
					break
			tops_ok += has_top
		tilt_check(tops_ok == 4, "printed window at [WT.x],[WT.y] draws its wall top from all four cardinal sides ([tops_ok]/4)")
	// (2) Near printed hatch cuts down cleanly when standing inside the printed room; far hatch stays in its wall.
	var/turf/p_in = locate(17, 27, 1)
	var/p_bid = PR.fv_building_id(p_in)
	tilt_check(!isnull(p_bid) && PR.fv_building_id(p_hatch_t) == p_bid && PR.fv_building_id(locate(16, 25, 1)) == p_bid && PR.fv_building_id(locate(15, 25, 1)) == p_bid, "printed walls, corners and hatches share their roofed room's building id")
	PR.centre = p_in
	PR.quarter = 180
	PR.cut_update(180, list("[p_bid]" = TRUE))
	PR.cut_own = list()
	PR.cut_own[p_bid] = TRUE
	PR.cuts = list()
	tilt_check(PR.tilt_cut(p_hatch_t) == 0 && !PR.door_in_wall(p_hatch), "a near printed hatch cuts down cleanly from inside its room ([PR.tilt_cut(p_hatch_t)])")
	PR.quarter = 0
	PR.cut_update(0, list())
	PR.cut_own = list()
	PR.cut_own[p_bid] = TRUE
	PR.cuts = list()
	tilt_check(PR.tilt_cut(p_hatch_t) > 0 && PR.door_in_wall(p_hatch), "a far printed hatch stays uncut in its wall ([PR.tilt_cut(p_hatch_t)])")
	// (3) Standing outside with the interior out of sight, the visible printed wall identifies the building and its unseen roof is drawn.
	var/list/p_roof = PR.roof_piece(p_in)
	tilt_check(islist(p_roof) && p_roof[2] == "top" && p_roof[3] == TILT_STOREY && p_roof[5] == TILT_CREATURES, "an out-of-sight printed room roof has a raised roof piece when its outer wall is seen")
	qdel(PR)

	// ---- A lamp that goes out ----
	var/obj/structure/concert/light/mover/lamp = new(locate(3, 28, 1))
	lamp.switch_on()
	var/datum/light_source/shining = lamp.light
	lamp.switch_off()
	lights_out_settled()
	tilt_check(shining?.needs_update && !lamp.light && lamp.view_beam(), "a lamp's beam stays while its light is still on the floor")
	shining.needs_update = FALSE // as the lighting process leaves it
	lights_out_settled()
	tilt_check(!lamp.view_beam() && !lights_out_due, "and goes with it")
	lamp.switch_on()
	shining = lamp.light
	lamp.switch_off()
	lamp.switch_on()
	shining.needs_update = FALSE
	lights_out_settled()
	tilt_check(lamp.view_beam(), "one that is on again by then keeps its new beam")
	qdel(lamp)

/// Light on the ground of the tilted view beside open ground by daylight.
/proc/tilt_ground_light_checks()
	var/list/day = list(0.8, 0.8, 0.6)
	var/list/half = list(0.4, 0.4, 0.3, 0)
	var/list/open = list(0.8, 0.8, 0.6, 0)
	var/list/last = list(0, 0, 0, 1)
	tilt_check(ground_light_look_of(open + open + open + open + last, day) == 0, "a tile lit like open ground needs no picture")
	tilt_check(ground_light_look_of(half + half + half + half + last, day) == 128, "one half as bright is darkened by half")
	tilt_check(ground_light_look_of(list(1, 0.8, 0.6, 0) + open + open + open + last, day) == -1, "one that a lamp makes brighter wants the light's own plane")
	tilt_check(ground_light_look_of(null, day) == -1, "and so does one whose light isn't known")
	var/list/look = ground_light_look_of(open + half + open + half + last, day)
	tilt_check(islist(look) && look.len == 20 && look[1] == 1 && look[5] == 0.5 && look[20] == 1, "one lit unevenly keeps the light of each corner")

/// Who is drawn once, and the weather on the ground of the tilted view.
/proc/tilt_ground_checks()
	var/turf/here = locate(15, 15, 1)
	// ---- People are drawn once ----
	var/datum/free_view/civ13/once = new(null)
	once.creatures = list()
	once.fades = list()
	var/obj/item/stood_for = new(here)
	var/image/its_picture = image(null, stood_for)
	once.person_replaced(stood_for, its_picture)
	tilt_check(its_picture.override, "a person's picture is drawn instead of the person")
	once.person_replaced(stood_for, its_picture, TRUE)
	tilt_check(!its_picture.override, "but not where it shows the person's own")
	once.fades[its_picture] = TRUE
	once.person_replaced(stood_for, its_picture)
	tilt_check(!its_picture.override, "nor while one of the two fades")
	once.fades = list()
	once.others = list()
	once.others[stood_for] = TRUE
	once.person_replaced(stood_for, its_picture)
	tilt_check(!its_picture.override, "nor over another picture that replaces them")
	qdel(once)
	qdel(stood_for)

	// ---- A storm beside a roof ----
	var/datum/free_view/civ13/stormy = new(null)
	stormy.weather_anchor = new(here)
	stormy.weather_place = "probe"
	var/area/roofed = new /area/caribbean
	roofed.location = AREA_INSIDE
	roofed.weather_roof_mask()
	var/area/open_sky = here.loc
	var/list/under = block(locate(13, 13, 1), locate(14, 16, 1)) // the west half of the piece at 3, 3
	for (var/turf/T in under)
		roofed.contents += T
	var/covered = weather_chunk_roofs(3, 3, 1)
	tilt_check(covered == 0x3333, "the tiles of a storm's piece that lie under a roof ([covered])")
	var/atom/movable/weather_piece/whole = stormy.weather_ground_piece("whole", 3, 3, "shadow_e_11", TRUE, null, 0)
	var/atom/movable/weather_piece/beside = stormy.weather_ground_piece("beside", 3, 3, "shadow_e_11", TRUE, "m0123", covered)
	tilt_check(!length(whole.overlays) && whole.icon_state == "shadow_e_11", "a piece in the open is one picture")
	tilt_check(length(beside.overlays) == 8 && beside.icon_state == "clear" && (beside.appearance_flags & KEEP_TOGETHER), "one beside a roof is made of its open tiles ([length(beside.overlays)])")
	tilt_check(stormy.weather_ground_piece("whole", 3, 3, "shadow_e_11", TRUE, null, 0) == whole, "and all who see it share it")
	tilt_check(weather_edge_turned("m0123", 180) == "m3210" && weather_edge_turned("m0123", 90) == "m2031", "its fade lies as the map does ([weather_edge_turned("m0123", 180)] [weather_edge_turned("m0123", 90)])")
	weather_ground_step(list())
	weather_ground_step(list())
	tilt_check(isnull(weather_ground_pieces) && isnull(weather_ground_gone), "and it goes when nobody sees it")
	// Every piece that the window shows some of is held, at any turn and two steps further on, and those far off are not.
	var/missed = 0
	var/far = 0
	for (var/bearing = 0, bearing < 360, bearing += 22.5)
		stormy.weather_window = list(102.3, 97.8, 10.5, 12, bearing)
		for (var/across = -10.5, across <= 10.5, across += 0.75)
			for (var/up = -12, up <= 12, up += 0.75)
				var/x = 102.3 + across * cos(bearing) + up * sin(bearing) + 1.4
				var/y = 97.8 - across * sin(bearing) + up * cos(bearing) - 1.4
				if (!stormy.weather_chunk_seen(round((round(x, 1) - 1) / WEATHER_CHUNK), round((round(y, 1) - 1) / WEATHER_CHUNK)))
					missed++
		for (var/away in list(-30, 30))
			if (stormy.weather_chunk_seen(round((102 + away) / WEATHER_CHUNK), 24) || stormy.weather_chunk_seen(25, round((98 + away) / WEATHER_CHUNK)))
				far++
	tilt_check(!missed, "a storm fills the whole window ([missed] places without it)")
	tilt_check(!far, "and is left out far from it ([far])")
	stormy.weather_window = list(102.3, 97.8, 16, 16, null)
	tilt_check(stormy.weather_chunk_seen(28, 24) && !stormy.weather_chunk_seen(32, 24), "while the view turns it reaches as far any way")
	for (var/turf/T in under)
		open_sky.contents += T
	qdel(stormy.weather_anchor)
	stormy.weather_anchor = null
	qdel(stormy)

/datum/free_view/civ13/rot_probe

/datum/free_view/civ13/rot_probe/fv_on_look_start()
	return

/datum/free_view/civ13/rot_probe/fv_on_first_look()
	return

/datum/free_view/civ13/rot_probe/fv_vehicle_roofs_note()
	return

/datum/free_view/civ13/rot_probe/fv_vehicle_tops_update()
	return

/datum/free_view/civ13/rot_probe/fv_weather_shows(area/A)
	return FALSE

/datum/free_view/civ13/rot_probe/fv_mirror_alpha()
	return 0

/proc/tilt_rotation_checks()
	var/turf/centre = locate(15, 15, 1)
	var/turf/wall_t = locate(16, 15, 1)
	var/was_type = wall_t.type
	wall_t.ChangeTurf(/turf/wall/brick)
	var/mob/living/human/tilt_probe/viewer = new(centre)
	var/datum/tilt_probe_owner/O = new
	O.mob = viewer
	O.eye = viewer
	var/datum/free_view/civ13/rot_probe/V = new(null)
	V.owner = O
	V.centre = centre
	V.planes = list()
	// Starting at 0 deg (square north), only front/top faces are built (no left face).
	V.quarter = 0
	V.turn_from = 0
	V.turn_to = 0
	V.goal = 0
	V.turn_time = 0
	V.looks = 1
	V.raised_from = centre
	V.look_over(TRUE)
	var/has_left_sq = FALSE
	if (V.raised[wall_t])
		for (var/list/rp in V.raised[wall_t][2])
			if (rp[2] == "left")
				has_left_sq = TRUE
	// Turning clockwise 0 -> 45 with looks % 12 != 0 must rebuild raised wall side faces immediately.
	V.looks = 2
	V.turn_from = 0
	V.turn_to = 45
	V.goal = 45
	V.turn_start = world.time
	V.turn_time = 10
	V.look_over(FALSE)
	var/has_left_turn = FALSE
	if (V.raised[wall_t])
		for (var/list/rp in V.raised[wall_t][2])
			if (rp[2] == "left")
				has_left_turn = TRUE
	tilt_check(!has_left_sq && has_left_turn, "rotating out of a square quarter rebuilds newly visible wall side faces immediately ([has_left_sq], [has_left_turn])")
	// Pending pre-leg timer cancelled cleanly on stop().
	V.turn_from = 0
	V.turn_to = 0
	V.turn_time = 0
	V.goal = 180
	V.held = 1
	V.leg_timer = addtimer(CALLBACK(V, TYPE_PROC_REF(/datum/free_view, next_leg)), 10, TIMER_STOPPABLE)
	V.stop()
	tilt_check(!V.held && !V.leg_timer && V.goal == 0, "stopping a turn before the first leg begins clears the pending timer and goal")
	// raised_keep preserves full tilt_key on 12-element low_window_pieces across quarter crossings.
	var/obj/structure/window/W = new(wall_t)
	var/list/lw_old = V.low_window_pieces(wall_t, W, 0)
	V.quarter = 90
	var/list/lw_new = V.low_window_pieces(wall_t, W, 0)
	var/list/lw_kept = V.raised_keep(lw_old, lw_new, TRUE)
	var/image/free_view_picture/lw_img = lw_new[1][1]
	tilt_check(lw_kept[lw_img] && lw_img.tilt_key == lw_new[1][2], "raised_keep preserves full tilt_key for 12-element low window pieces across quarter crossings")
	qdel(W)
	V.owner = null
	qdel(V)
	qdel(viewer)
	wall_t.ChangeTurf(was_type)

/world/New()
	OpenPort("none")
	try
		config = new
		map = new /obj/map_metadata/tilt_probe
		tilt_checks()
		tilt_ground_checks()
		tilt_ground_light_checks()
		tilt_rotation_checks()
	catch (var/exception/e)
		tilt_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = tilt_failures, "runtime_error" = tilt_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
