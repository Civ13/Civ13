// The slipway (docs/slipway.md): ships built piece by piece beside the water,
// like the rail warehouse and platform cars are built on the track. The
// slipway post stands on the shore facing the water; the ship's berth is the
// ground in front of it, stern at the post and bow to the water. The keel is
// laid for one design, then players bring the materials for each piece in
// turn (keel, frames, hull, deck, fittings), and the hull grows on the berth
// from stern to bow. When the last piece is fitted the ship is launched: she
// slides down the ways along the post's facing until she floats on open deep
// water, with everyone standing on her aboard.
//
// The berth may be open ground on the shore, or a dug trench (a dry dock):
// a dry dock must be flooded (opened to the sea) before the launch.
//
// The project lives in the post's saved vars (design, pieces_done, paid). The
// frame objects showing the hull on the berth are rebuilt from them and are
// never saved. The launched ship is an ordinary turf-built vessel (vessel.dm).

#define SLIPWAY_PIECE_TIME 50 // ticks to fit one piece
#define SLIPWAY_RUN 12        // tiles a ship may slide past her own length to float

// ---- Designs ----

// A ship design is a piece plan (piece_projects.dm) with the berth looks.
/datum/slipway_design
	parent_type = /datum/piece_plan
	name = "ship"
	var/vessel_type = null
	// The berth looks: a keel timber, the ribs, and the cradle under bare ground.
	var/keel_icon = 'icons/turf/floors.dmi'
	var/keel_state = "wood_ship1"
	var/rib_icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	var/rib_state = "grid"
	// Stage parts: keel/frames/hull/deck/below/fittings.

/datum/slipway_design/schooner
	name = "sailing schooner"
	vessel_type = /datum/vessel/schooner
	node = "wagons_ships"
	blurb = "a two-masted wooden schooner, 14 tiles long and 5 wide, sailing on the wind without fuel"
	stages = list(
		list("name" = "Keel", "pieces" = 2, "cost" = list("wood" = 10), "part" = "keel", "verb" = "keel timber"),
		list("name" = "Frames", "pieces" = 4, "cost" = list("wood" = 10), "part" = "frames", "verb" = "set of ribs"),
		list("name" = "Planking", "pieces" = 4, "cost" = list("wood" = 15), "part" = "hull", "verb" = "strake of planking"),
		list("name" = "Deck", "pieces" = 3, "cost" = list("wood" = 10), "part" = "deck", "verb" = "run of deck planks"),
		list("name" = "Masts and rigging", "pieces" = 2, "cost" = list("wood" = 10, "cloth" = 10, "rope" = 2), "part" = "fittings", "verb" = "mast with its sails"),
		list("name" = "Wheel", "pieces" = 1, "cost" = list("wood" = 10), "part" = "fittings", "verb" = "wheel and rudder"),
	)

/datum/slipway_design/freighter
	name = "motor freighter"
	vessel_type = /datum/vessel/freighter
	node = "combustion"
	blurb = "a steel motor ship, 20 tiles long and 7 wide, with a wheelhouse on deck and a cargo hold and engine room below; she burns diesel or petroleum"
	keel_icon = 'icons/turf/floors.dmi'
	keel_state = "steel_grid"
	rib_icon = 'icons/turf/floors.dmi'
	rib_state = "catwalk_plated"
	stages = list(
		list("name" = "Keel", "pieces" = 2, "cost" = list("steel" = 10), "part" = "keel", "verb" = "keel section"),
		list("name" = "Frames", "pieces" = 4, "cost" = list("steel" = 10), "part" = "frames", "verb" = "set of frames"),
		list("name" = "Hull plating", "pieces" = 6, "cost" = list("steel" = 12), "part" = "hull", "verb" = "run of hull plates"),
		list("name" = "Hold and bulkheads", "pieces" = 2, "cost" = list("steel" = 10), "part" = "below", "verb" = "bulkhead"),
		list("name" = "Deck", "pieces" = 4, "cost" = list("steel" = 8), "part" = "deck", "verb" = "run of deck plating"),
		list("name" = "Engine", "pieces" = 1, "cost" = list("steel" = 20, "cable" = 20), "part" = "below", "verb" = "engine"),
		list("name" = "Wheelhouse and fittings", "pieces" = 1, "cost" = list("steel" = 10, "glass" = 10), "part" = "fittings", "verb" = "wheelhouse fit-out"),
	)

// A steel warship (naval/ship_turret.dm, naval/hull_armour.dm): the
// freighter's hull with a gun turret fore and aft over a shell rack in her
// hold, and belt armour along both sides.
/datum/slipway_design/cruiser
	name = "light cruiser"
	vessel_type = /datum/vessel/freighter/cruiser
	node = "naval_mines"
	blurb = "a steel warship, 20 tiles long and 7 wide, with a gun turret fore and aft fed from shell racks in her hold, belt armour along both sides and a diesel engine below; she burns diesel or petroleum"
	keel_icon = 'icons/turf/floors.dmi'
	keel_state = "steel_grid"
	rib_icon = 'icons/turf/floors.dmi'
	rib_state = "catwalk_plated"
	stages = list(
		list("name" = "Keel", "pieces" = 2, "cost" = list("steel" = 10), "part" = "keel", "verb" = "keel section"),
		list("name" = "Frames", "pieces" = 4, "cost" = list("steel" = 10), "part" = "frames", "verb" = "set of frames"),
		list("name" = "Hull plating", "pieces" = 6, "cost" = list("steel" = 12), "part" = "hull", "verb" = "run of hull plates"),
		list("name" = "Hold, magazines and bulkheads", "pieces" = 2, "cost" = list("steel" = 12), "part" = "below", "verb" = "bulkhead"),
		list("name" = "Deck", "pieces" = 4, "cost" = list("steel" = 8), "part" = "deck", "verb" = "run of deck plating"),
		list("name" = "Belt armour", "pieces" = 4, "cost" = list("steel" = 60), "part" = "hull", "verb" = "run of belt armour"),
		list("name" = "Engine", "pieces" = 1, "cost" = list("steel" = 20, "cable" = 20), "part" = "below", "verb" = "engine"),
		list("name" = "Gun turrets", "pieces" = 2, "cost" = list("steel" = 60), "part" = "fittings", "verb" = "gun turret"),
		list("name" = "Wheelhouse and fittings", "pieces" = 1, "cost" = list("steel" = 10, "glass" = 10), "part" = "fittings", "verb" = "wheelhouse fit-out"),
	)

var/global/list/slipway_designs = null

/// Returns the cached list of slipway designs keyed by name, creating it on first use.
/proc/slipway_design_list()
	if (!slipway_designs)
		slipway_designs = list()
		for (var/path in list(/datum/slipway_design/schooner, /datum/slipway_design/freighter, /datum/slipway_design/cruiser))
			var/datum/slipway_design/D = new path
			slipway_designs[D.name] = D
	return slipway_designs

// ---- The post ----

/obj/structure/slipway
	name = "slipway"
	desc = "The head of a slipway, where the shipwright's plans are pinned. Build it on the shore facing the water; the ground in front of it is the berth where a ship is built, stern to the post and bow to the water. Lay a keel here, bring the materials for each piece, and launch her down the ways when she is finished."
	icon = 'icons/obj/slipway.dmi'
	icon_state = "slipway"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/design = null        // name of the /datum/slipway_design being built
	var/pieces_done = 0
	var/list/paid = list()   // material -> amount paid towards the next piece
	var/tmp/busy = FALSE
	var/tmp/list/frames = list()

/obj/structure/slipway/persistence_runtime_var(key)
	return (key in list("busy", "frames", "draught_cache", "working")) || ..(key)

/obj/structure/slipway/after_load()
	..()
	busy = FALSE
	update_frames()
	update_icon()

// A ship's lines are pinned to the board while one is on the berth
// (tests/sprites/create_slipway.py).
/obj/structure/slipway/update_icon()
	icon_state = design ? "slipway_plan" : "slipway"

/obj/structure/slipway/Destroy()
	clear_frames()
	return ..()

/// Returns the design being built on the slipway, from a drawn plan or a chosen design.
/obj/structure/slipway/proc/get_design()
	if (draught_code)
		return draught_plan()
	return design ? slipway_design_list()[design] : null

// A fresh unplaced vessel of the design, for geometry and fit checks.
/// Returns a new vessel of the design D's type, or null.
/obj/structure/slipway/proc/prototype(datum/slipway_design/D)
	if (!D || !D.vessel_type)
		return null
	var/path = D.vessel_type
	return new path

/// Returns the base level of vessel V.
/obj/structure/slipway/proc/base_level(datum/vessel/V)
	for (var/datum/vessel_level/L in V.levels)
		if (!L.dz)
			return L
	return null

// The box corner of the ship slid k tiles along the ways: list(x, y).
/// Returns the coordinates of the vessel's corner on the berth, offset by k along the run.
/obj/structure/slipway/proc/corner(datum/vessel/V, k = 0)
	var/turf/front = get_step(src, dir)
	if (!front)
		return null
	var/mid = round((V.beam - 1) / 2)
	var/dx = 0
	var/dy = 0
	switch (dir)
		if (EAST) dx = 1
		if (WEST) dx = -1
		if (NORTH) dy = 1
		if (SOUTH) dy = -1
	return list(front.x - V.cell_dx(0, mid, dir) + dx * k, front.y - V.cell_dy(0, mid, dir) + dy * k)

// The surface cells of the ship slid k tiles along the ways: turf -> list(u, v).
// Null when any cell is off the map.
/// Returns the list of turfs the vessel covers on the berth, or null.
/obj/structure/slipway/proc/berth_cells(datum/vessel/V, k = 0)
	var/list/C = corner(V, k)
	var/datum/vessel_level/L = base_level(V)
	if (!C || !L)
		return null
	. = list()
	for (var/v = 0, v < V.beam, v++)
		for (var/u = 0, u < V.length, u++)
			if (!L.spec_at(u, v))
				continue
			var/turf/T = locate(C[1] + V.cell_dx(u, v, dir), C[2] + V.cell_dy(u, v, dir), z)
			if (!T)
				return null
			.[T] = list(u, v)

// Whether a berth tile is ground a hull can be built on.
/// Returns TRUE when T is a non-dense floor turf a slipway can stand on.
/proc/slipway_ground(turf/T)
	return istype(T, /turf/floor) && !T.density

// The first slide (0 for a ship built afloat) at which V floats, or -1.
/// Returns how far down the run vessel V must slide to fit, or -1 when it never does.
/obj/structure/slipway/proc/launch_offset(datum/vessel/V)
	var/list/C
	for (var/k = 0, k <= V.length + SLIPWAY_RUN, k++)
		C = corner(V, k)
		if (C && V.fits(C[1], C[2], z, dir))
			return k
	return -1

// Why a keel of design D could not be laid here, or null.
/// Returns why H cannot lay down a keel for design D, or null when they can.
/obj/structure/slipway/proc/keel_refusal(datum/slipway_design/D, mob/living/human/H)
	if (!isturf(loc))
		return "The slipway must stand on the ground."
	if (design)
		return "A [design] is already on the berth."
	if (H && (!map || !research_node_known(H, D.node)))
		var/datum/research_node/N = get_research_node(D.node)
		return "The [D.name] needs [N ? N.name : D.node] research."
	var/datum/vessel/V = prototype(D)
	. = berth_problem(V)
	if (!.)
		if (launch_offset(V) < 0)
			. = "There is no open deep water for a [D.name] [V.length] tiles long and [V.beam] wide within [V.length + SLIPWAY_RUN] tiles [dir2text(dir)] of the slipway[V.last_refusal ? " ([V.last_refusal])" : ""]. Face the slipway to the water with a wrench."
	qdel(V)

// Why the berth in front of the post cannot carry V's hull, or null.
/// Returns why vessel V does not fit the berth, or null.
/obj/structure/slipway/proc/berth_problem(datum/vessel/V)
	var/list/cells = berth_cells(V)
	if (!cells)
		return "The berth runs off the edge of the world."
	for (var/turf/T in cells)
		if (!slipway_ground(T))
			return "The berth must be open ground, trench or water: [T.name] at [T.x],[T.y] is in the way."
		if (vessel_at(T))
			return "A ship lies on the berth."
		for (var/atom/movable/M in T) // any storey: a ship needs open sky over her berth
			if (M.loc != T || !M.simulated || isliving(M))
				continue
			if (istype(M, /obj/structure/slipway_frame))
				return "Another ship is being built across this berth."
			if (M.density)
				return "\The [M] is in the way on the berth at [T.x],[T.y]."
	return null

// ---- Progress ----

// list(stage index, piece index within it), both from 1, for the next piece;
// null when the ship is finished.
/// Returns the next piece to build for the design, or null when finished.
/obj/structure/slipway/proc/next_piece()
	var/datum/slipway_design/D = get_design()
	return D ? D.next_piece(pieces_done) : null

/// Returns TRUE when the design is chosen and all pieces are built.
/obj/structure/slipway/proc/finished()
	return design && !next_piece()

// What the next piece still needs: material -> amount.
/// Returns the list of materials still needed for the current piece.
/obj/structure/slipway/proc/still_needed()
	var/datum/slipway_design/D = get_design()
	return D ? D.still_needed(pieces_done, paid) : list()

// How many pieces of each stage are fitted: stage index -> count.
/// Returns the progress of the build stages.
/obj/structure/slipway/proc/stage_progress()
	var/datum/slipway_design/D = get_design()
	return D ? D.stage_progress(pieces_done) : list()

/// Returns the text describing the state of the slipway build.
/obj/structure/slipway/proc/status_text()
	var/datum/slipway_design/D = get_design()
	if (!D)
		return "The berth is empty."
	if (!next_piece())
		return "The [D.name] is finished ([D.total_pieces()] pieces) and ready to launch."
	return D.progress_text(pieces_done, paid)

/obj/structure/slipway/examine(mob/user, distance)
	..()
	to_chat(user, status_text())

// Pays what the held stack can towards the next piece and fits it when it is
// paid for. Returns the amount taken.
/// Pays materials from stack S toward the current piece. Returns the result of the payment.
/obj/structure/slipway/proc/pay(obj/item/stack/S, mob/living/human/builder)
	var/datum/slipway_design/D = get_design()
	if (!D)
		return 0
	var/list/result = piece_pay(D, pieces_done, paid, S)
	if (result[2])
		pieces_done++
		paid = list()
		if (draught_code)
			var/obj/structure/bed/bed = draught_place(D, pieces_done)
			if (istype(bed))
				bed.note_persistence_bed_placement(builder)
		else
			update_frames()
	return result[1]

// A player brings materials to the berth (the post or any part of the hull).
/// Adds material I from H toward the build on the slipway. Returns TRUE when handled.
/obj/structure/slipway/proc/add_piece(mob/living/human/H, obj/item/I, atom/target)
	if (busy || !istype(H) || !istype(I, /obj/item/stack))
		return FALSE
	if (draught_code)
		return add_draught_piece(H, I, target)
	var/datum/slipway_design/D = get_design()
	if (!D)
		to_chat(H, SPAN_WARNING("No keel has been laid here. Use the slipway post to lay one."))
		return TRUE
	var/list/next = next_piece()
	if (!next)
		to_chat(H, SPAN_NOTICE("The [D.name] is finished. Launch her from the slipway post."))
		return TRUE
	var/key = piece_material(I)
	var/list/needed = still_needed()
	if (!key || !needed[key])
		to_chat(H, SPAN_WARNING("The next piece needs [piece_cost_text(needed)], not [I.name]."))
		return TRUE
	var/list/stage = D.stages[next[1]]
	busy = TRUE
	to_chat(H, SPAN_NOTICE("You start work on the [stage["verb"]]..."))
	if (!do_after(H, yard_time(src, SLIPWAY_PIECE_TIME), target || src) || QDELETED(src) || QDELETED(I) || design != D.name || pieces_done != next_index_of(next))
		busy = FALSE
		return TRUE
	var/before = pieces_done
	var/took = pay(I, H)
	busy = FALSE
	if (!took)
		return TRUE
	if (pieces_done > before)
		log_game("[key_name(H)] fitted [stage["verb"]] [next[2]]/[stage["pieces"]] of a [D.name] at [x],[y],[z].")
		H.visible_message(SPAN_NOTICE("[H] fits the [stage["verb"]] on the [D.name]."), SPAN_NOTICE("You fit the [stage["verb"]]. [status_text()]"))
	else
		to_chat(H, SPAN_NOTICE("You set out [took] [key] for the [stage["verb"]]; it still needs [piece_cost_text(still_needed())]."))
	return TRUE

// pieces_done as it stood when next was read.
/// Returns the index in the design of the given next piece.
/obj/structure/slipway/proc/next_index_of(list/next)
	var/datum/slipway_design/D = get_design()
	return D.index_of(next)

/obj/structure/slipway/attackby(obj/item/W as obj, mob/user as mob)
	if (is_tool(W, TOOL_WRENCH) && !busy && !design)
		set_dir(turn(dir, -90))
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		to_chat(user, "You turn \the [src] to face [dir2text(dir)]: the berth now runs [dir2text(dir)] from it.")
		return
	if (istype(W, /obj/item/stack) && design)
		add_piece(user, W)
		return
	if (istype(W, /obj/item/ship_draught) && !design)
		if (hauled_hull())
			to_chat(user, SPAN_WARNING("A ship is hauled out on the berth: launch her again first."))
			return
		offer_draught(user, W)
		return
	return ..()

/obj/structure/slipway/attack_hand(mob/living/human/H)
	if (busy || !istype(H) || !Adjacent(H))
		return
	var/datum/vehicle_bay_use/use = new(src, H)
	if (!use.current())
		return
	var/facing = dir
	var/project = design
	var/sheet = draught_code
	// Rebuilding the markers replaces this list, including for a new keel of the same design.
	var/list/project_frames = frames
	var/datum/slipway_design/D = get_design()
	var/list/options = list()
	if (!D)
		for (var/name in slipway_design_list())
			var/datum/slipway_design/S = slipway_design_list()[name]
			options["Lay the keel of a [S.name]"] = S
	else
		if (finished())
			options["Launch the [D.name]"] = "launch"
		options["Abandon the [D.name]"] = "abandon"
	// Pieces fitted from a yard office's stock (yard_office.dm).
	var/obj/structure/yard_office/stock_yard = yard_options(options)
	// A hull hauled out on the berth, or one lying off it (slipway_haul.dm).
	var/list/haul_targets = list()
	if (haul_options(options, haul_targets))
		for (var/label in options.Copy())
			if (!(options[label] in list("relaunch", "survey")) && !istype(options[label], /datum/craft))
				options -= label
	var/text = status_text()
	var/classic_message
	if (!D)
		text = "[text] The berth runs [dir2text(dir)] from the post; turn it with a wrench before laying a keel. Use a ship sheet on the post to build your own design."
		var/list/lines = list(text)
		for (var/name in slipway_design_list())
			var/datum/slipway_design/S = slipway_design_list()[name]
			lines += "A [S.name] is [S.blurb]. She takes [S.total_pieces()] pieces: [piece_cost_text(S.total_cost())] in all."
		classic_message = jointext(lines, " ")
	var/list/rows = list()
	var/list/hull_tiles = list()
	for (var/label in options)
		var/value = options[label]
		if (istype(value, /datum/slipway_design))
			var/datum/slipway_design/S = value
			var/list/details = list("[S.total_pieces()] pieces", piece_cost_text(S.total_cost()))
			rows += list(picker_option(label, "[capitalize(S.blurb)].", src, details, value = S))
			continue
		var/datum/craft/C = istype(value, /datum/craft) ? value : haul_targets[value]
		var/obj/structure/hull_tiller/T = C ? berth_breakup_tiller(C) : null
		if (C)
			hull_tiles[C] = get_turf(T)
		rows += list(picker_option(label, "", T ? T : src, value = value))
	var/action = pick_option(H, text, name, rows, classic_message = classic_message)
	if (!action || !use.current() || busy || dir != facing || design != project || draught_code != sheet || frames != project_frames)
		return
	var/datum/craft/C = istype(action, /datum/craft) ? action : haul_targets[action]
	if (C && (QDELETED(C) || get_turf(berth_breakup_tiller(C)) != hull_tiles[C]))
		return
	if (action == "yard" && yard_office_near(src) != stock_yard)
		return
	if (haul_action(H, action, use, facing, C, C ? hull_tiles[C] : null) || yard_action(H, action))
		return
	if (istype(action, /datum/slipway_design))
		var/datum/slipway_design/S = action
		var/refusal = keel_refusal(S, H)
		if (refusal)
			to_chat(H, SPAN_WARNING(refusal))
			return
		// A misclick in the menu must not commit the berth to the wrong ship.
		if (WWinput(H, "Lay the keel of a [S.name] on the berth? Her bow runs [dir2text(dir)] from the post. She takes [S.total_pieces()] pieces: [piece_cost_text(S.total_cost())] in all.", name, "No", list("Yes", "No")) != "Yes" || !use.current() || busy || dir != facing || design != project || draught_code != sheet || frames != project_frames)
			return
		refusal = keel_refusal(S, H)
		if (refusal)
			to_chat(H, SPAN_WARNING(refusal))
			return
		lay_keel(S)
		log_game("[key_name(H)] laid the keel of a [S.name] at [x],[y],[z].")
		to_chat(H, SPAN_NOTICE("The berth is marked out for a [S.name]. [status_text()] Bring the materials to the post or to any part of the hull."))
	else if (action == "launch")
		var/name_was = D.name
		var/result = launch_by(H)
		if (!istext(result))
			log_game("[key_name(H)] launched a [name_was] from [src] at [x],[y],[z].")
			to_chat(H, SPAN_NOTICE("You knock away the chocks."))
		else
			to_chat(H, SPAN_WARNING(result))
	else if (action == "abandon")
		if (WWinput(H, draught_code ? "Give up building the [D.name]? Her sheet comes off the post; what is built stays where it stands, and what was paid towards the next piece is put back by the post." : "Break up the [D.name]? Everything fitted so far is taken apart and its materials stacked by the post.", name, "No", list("Yes", "No")) != "Yes" || !use.current() || busy || dir != facing || design != project || draught_code != sheet || frames != project_frames)
			return
		log_game("[key_name(H)] abandoned a [D.name] ([pieces_done] pieces) at [x],[y],[z].")
		var/list/back = abandon()
		to_chat(H, SPAN_NOTICE("The berth is cleared.[back.len ? " [capitalize(piece_cost_text(back))] [back.len == 1 && back[back[1]] == 1 ? "is" : "are"] stacked by the post." : ""]"))

/// Lays a keel for design D and starts the build with no pieces done.
/obj/structure/slipway/proc/lay_keel(datum/slipway_design/D)
	draught_code = ""
	design = D.name
	update_icon()
	pieces_done = 0
	paid = list()
	update_frames()

// Gives up the ship on the berth. The materials of a ship built to a plan
// are stacked by the post again; a draught's floors and fittings stand where
// they are, and only what was paid towards the next piece comes back.
// Returns what was given back (material -> amount).
/// Abandons the build and returns the refunded materials.
/obj/structure/slipway/proc/abandon()
	var/datum/slipway_design/D = get_design()
	. = list()
	if (D)
		. = piece_refund(draught_code ? paid : D.spent(pieces_done, paid), get_turf(src))
	draught_code = ""
	design = null
	update_icon()
	pieces_done = 0
	paid = list()
	clear_frames()

// ---- Launch ----

// Why the finished ship cannot be launched yet, or null. Fills place with
// list(vessel, k) when she can.
/// Returns why the finished ship cannot launch now, or null, filling place with the launch details.
/obj/structure/slipway/proc/launch_problem(list/place)
	var/datum/slipway_design/D = get_design()
	if (!D)
		return "No ship is being built here."
	if (!finished())
		return "The [D.name] is not finished: [status_text()]"
	var/datum/vessel/V = prototype(D)
	var/list/berth = berth_cells(V)
	if (!berth)
		qdel(V)
		return "The berth runs off the edge of the world."
	for (var/turf/T in berth)
		if (istype(T, /turf/floor/trench) && !istype(T, /turf/floor/trench/flooded))
			qdel(V)
			return "The dry dock is not flooded: open it to the water first."
	var/k = launch_offset(V)
	if (k < 0)
		var/why = V.last_refusal
		qdel(V)
		return "There is no open deep water for her within [SLIPWAY_RUN] tiles past the berth, [dir2text(dir)] of the slipway[why ? " ([why])" : ""]."
	// Check the ships and decks along the route, including the landing.
	for (var/step = 1, step <= k, step++)
		var/list/cells = berth_cells(V, step)
		for (var/turf/T in cells)
			if (T in berth)
				continue
			if (slipway_hull_in(T))
				qdel(V)
				return "A ship or deck at [T.x],[T.y] is in the way down the ways."
			if (step == k)
				continue
			if (T.density || (istype(T, /turf/floor/trench) && !istype(T, /turf/floor/trench/flooded)))
				qdel(V)
				return "[capitalize(T.name)] at [T.x],[T.y] is in the way down the ways."
			for (var/atom/movable/M in T) // any storey: a building over the water is in the way, but not works under it
				if (M.loc == T && M.simulated && M.density && !storey_in_open_water(M))
					qdel(V)
					return "\The [M] at [T.x],[T.y] is in the way down the ways."
	place += V
	place += k
	return null

// Launches the finished ship. Returns the vessel, or the reason she stayed.
/// H launches the finished ship, which is recorded for the faction whose plan she was. Returns as launch() does.
/obj/structure/slipway/proc/launch_by(mob/living/human/H)
	var/code = draught_code
	var/faction = faction_plan_builder(src, code) // faction_plans.dm
	. = launch()
	if (faction && istype(., /obj/structure/hull_tiller))
		map.record_faction_ship(faction, ., code, H) // faction_vehicles.dm

/// Launches the finished ship. Returns an error string when it cannot.
/obj/structure/slipway/proc/launch()
	if (draught_code)
		return launch_draught()
	var/list/place = list()
	var/problem = launch_problem(place)
	if (problem)
		return problem
	var/datum/vessel/V = place[1]
	var/k = place[2]
	var/list/berth = berth_cells(V)
	// Everyone and everything loose on the hull goes with her.
	var/list/riders = list()
	for (var/turf/T in berth)
		for (var/atom/movable/M in T) // any storey: a hull carries everything on her, whatever deck it is on
			if (M.loc != T || QDELETED(M) || !M.simulated)
				continue
			if (istype(M, /obj/structure/slipway_frame))
				continue
			if (isobj(M))
				var/obj/O = M
				if (O.anchored)
					continue
			riders[M] = berth[T]
	clear_frames()
	var/list/C = corner(V, k)
	if (!V.place(C[1], C[2], z, dir))
		var/why = V.last_refusal
		qdel(V)
		update_frames()
		return "The launch failed: [why]."
	V.anchored = TRUE
	V.speed = VESSEL_SPEED_STOP
	for (var/atom/movable/M in riders)
		var/list/cell = riders[M]
		var/turf/D = V.cell_turf(base_level(V), cell[1], cell[2], V.ox, V.oy, V.dir)
		if (D && !QDELETED(M))
			M.forceMove(D)
	var/datum/vessel_level/L = base_level(V)
	var/turf/stern = V.cell_turf(L, 0, round((V.beam - 1) / 2), V.ox, V.oy, V.dir)
	if (stern)
		stern.visible_message(SPAN_NOTICE("The [V.name] slides down the ways and into the water with a great splash!"))
	design = null
	update_icon()
	pieces_done = 0
	paid = list()
	// A schooner sails as a hull of objects, like one built by hand (slipway_hull.dm).
	if (V.sails_as_built_hull())
		var/obj/structure/hull_tiller/tiller = vessel_to_built_hull(V)
		if (tiller)
			return tiller
	return V

// ---- The hull on the berth ----

// One tile of the ship being built. It shows the cradle, keel, ribs or the
// finished hull and deck of its cell, and takes materials like the post.
/obj/structure/slipway_frame
	name = "ship under construction"
	desc = "Part of a ship being built on a slipway. Bring the materials for the next piece here or to the slipway post."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "grid"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = TURF_LAYER + 0.1
	should_save = FALSE
	var/tmp/obj/structure/slipway/slipway // holder

/obj/structure/slipway_frame/Destroy()
	if (slipway)
		slipway.frames -= src
		slipway = null
	return ..()

/obj/structure/slipway_frame/examine(mob/user, distance)
	..()
	if (slipway)
		to_chat(user, slipway.status_text())

/obj/structure/slipway_frame/attackby(obj/item/W as obj, mob/user as mob)
	if (slipway && istype(W, /obj/item/stack))
		slipway.add_piece(user, W, src)
		return
	return ..()

/// Removes all frame markers from the berth.
/obj/structure/slipway/proc/clear_frames()
	for (var/obj/structure/slipway_frame/F in frames.Copy())
		F.slipway = null
		qdel(F)
	frames = list()

// Whether cell (u, v) of level L lies on the outside of the hull.
/// Returns TRUE when the cell at u, v of level L has an empty neighbour on any side.
/proc/slipway_edge_cell(datum/vessel_level/L, u, v)
	return !L.spec_at(u - 1, v) || !L.spec_at(u + 1, v) || !L.spec_at(u, v - 1) || !L.spec_at(u, v + 1)

// Lays out the frames for the project as it stands. Each stage covers its
// cells from stern to bow, a share per piece fitted.
/// Rebuilds the frame markers for the current design.
/obj/structure/slipway/proc/update_frames()
	clear_frames()
	if (draught_code)
		draught_frames()
		return
	var/datum/slipway_design/D = get_design()
	if (!D || !isturf(loc))
		return
	var/datum/vessel/V = prototype(D)
	var/datum/vessel_level/L = base_level(V)
	var/list/cells = berth_cells(V)
	if (!cells || !L)
		qdel(V)
		return
	// How far towards the bow each part has reached (u below this is done).
	var/list/reach = list("keel" = 0, "frames" = 0, "hull" = 0, "deck" = 0, "fittings" = 0)
	var/list/done = stage_progress()
	var/list/fit_stages = list()
	for (var/i in 1 to D.stages.len)
		var/list/stage = D.stages[i]
		if (stage["part"] == "fittings")
			fit_stages += i
	for (var/i in 1 to D.stages.len)
		var/list/stage = D.stages[i]
		var/part = stage["part"]
		if (!(part in reach) || part == "fittings")
			continue
		reach[part] = max(reach[part], CEILING(V.length * done["[i]"] / stage["pieces"], 1))
	// Fittings: each fittings stage fits its share of the fitting cells, stern first.
	var/list/fitted = list()
	var/list/fit_cells = list()
	for (var/turf/T in cells)
		var/list/uv = cells[T]
		var/list/spec = L.spec_at(uv[1], uv[2])
		if (spec["spawn"])
			fit_cells += list(uv)
	if (fit_stages.len && fit_cells.len)
		// Split the fitting cells between the stages in template order.
		var/list/order = list()
		for (var/u = 0, u < V.length, u++)
			for (var/list/uv in fit_cells)
				if (uv[1] == u)
					order += list(uv)
		var/list/shares = piece_split(order, fit_stages.len)
		for (var/n in 1 to fit_stages.len)
			var/list/stage = D.stages[fit_stages[n]]
			var/list/share = shares[n]
			var/count = CEILING(share.len * done["[fit_stages[n]]"] / stage["pieces"], 1)
			for (var/j in 1 to min(count, share.len))
				var/list/uv = share[j]
				fitted["[uv[1]],[uv[2]]"] = TRUE
	var/mid = round((V.beam - 1) / 2)
	for (var/turf/T in cells)
		var/list/uv = cells[T]
		var/u = uv[1]
		var/v = uv[2]
		var/list/spec = L.spec_at(u, v)
		var/obj/structure/slipway_frame/F = new(T)
		F.slipway = src
		F.dir = dir
		frames += F
		var/edge = slipway_edge_cell(L, u, v)
		var/built = edge ? u < reach["hull"] : u < reach["deck"]
		if (built)
			var/turf/path = spec["turf"]
			F.icon = initial(path.icon)
			F.icon_state = initial(path.icon_state)
			F.name = D.name
		else if (u < reach["frames"])
			F.icon = D.rib_icon
			F.icon_state = D.rib_state
			F.name = "frames of a [D.name]"
		else if (v == mid && u < reach["keel"])
			F.icon = D.keel_icon
			F.icon_state = D.keel_state
			F.name = "keel of a [D.name]"
		else
			F.icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
			F.icon_state = "grid"
			F.alpha = 110
			F.name = "slipway cradle"
		if (fitted["[u],[v]"])
			for (var/path in spec["spawn"])
				var/obj/O = path
				F.overlays += image(icon = initial(O.icon), icon_state = initial(O.icon_state))
	qdel(V)

// ---- The ships ----

/turf/floor/schooner_deck
	name = "schooner deck"
	desc = "The planked deck of a sailing schooner."
	icon = 'icons/turf/floors.dmi'
	icon_state = "wood_ship"
	stepsound = "wood"

/turf/floor/plating/carrier_deck/freighter
	name = "freighter deck"
	desc = "The steel deck plating of a motor freighter."
	runway = FALSE

/turf/wall/sub_hull/freighter
	name = "wheelhouse wall"
	desc = "The riveted steel wall of the freighter's wheelhouse."

/turf/wall/sub_hull/freighter/hold
	name = "freighter hull"
	desc = "The riveted steel hull of a motor freighter, below the waterline."

/turf/wall/sub_bulkhead/freighter
	name = "freighter bulkhead"

/turf/floor/sub_deck/freighter
	name = "cargo hold floor"
	compartment_id = FREIGHTER_COMP_HOLD

/turf/floor/sub_deck/freighter/engine_room
	name = "engine room floor"
	compartment_id = FREIGHTER_COMP_ENGINE_ROOM

// A ship's mast with its sails furled on the yards.
/obj/structure/vessel_mast
	name = "mast"
	desc = "A tall wooden mast with its sails and rigging."
	icon = 'icons/turf/walls.dmi'
	icon_state = "wood_mast"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	crushable = FALSE

// The schooner: one wooden deck on the surface, two masts on the centreline
// and the wheel at the stern. She sails on the wind and never needs fuel,
// but makes no more than half ahead.
/datum/vessel/schooner
	name = "sailing schooner"
	length = 14
	beam = 5
	top_speed = VESSEL_SPEED_HALF
	max_speed = VESSEL_SPEED_HALF
	fuel_capacity = 0

/datum/vessel/schooner/New()
	..()
	var/datum/vessel_level/L = new
	L.dz = 0
	L.allowed = list(/turf/floor/beach/water/deep)
	L.rows = list(
		".DDDDDDDDDDD..",
		"DDDDDDDDDDDDD.",
		"DWDDMDDDDMDDDD",
		"DDDDDDDDDDDDD.",
		".DDDDDDDDDDD..",
	)
	L.legend = list(
		"D" = list("turf" = /turf/floor/schooner_deck),
		"W" = list("turf" = /turf/floor/schooner_deck, "spawn" = list(/obj/structure/vessel_helm)),
		"M" = list("turf" = /turf/floor/schooner_deck, "spawn" = list(/obj/structure/vessel_mast)),
	)
	levels += L

/datum/vessel/schooner/fuel_burn(at_speed)
	return 0

// The freighter: a steel deck with the wheelhouse at the stern and a ladder
// down to the cargo hold; below the waterline the hold and, aft of a
// bulkhead with a blast door, the engine room with the bunker filling point.
/datum/vessel/freighter
	name = "motor freighter"
	magnetic_base = 140
	length = 20
	beam = 7
	fuel_capacity = 400

/datum/vessel/freighter/New()
	..()
	var/datum/vessel_level/hold = new
	hold.dz = -1
	hold.allowed = list(/turf/wall/rockwall, /turf/floor/beach/water/deep)
	hold.rows = list(
		".HHHHHHHHHHHHHHHHH..",
		"HHeeeeBhhhhhhhhhhhH.",
		"HeeTeeBhhhhhhhhhhhhH",
		"Heeeee1LhhhhhhhhhhhH",
		"HeeeeeBhhhhhhhhhhhhH",
		"HHeeeeBhhhhhhhhhhhH.",
		".HHHHHHHHHHHHHHHHH..",
	)
	hold.legend = list(
		"H" = list("turf" = /turf/wall/sub_hull/freighter/hold),
		"B" = list("turf" = /turf/wall/sub_bulkhead/freighter),
		"e" = list("turf" = /turf/floor/sub_deck/freighter/engine_room),
		"h" = list("turf" = /turf/floor/sub_deck/freighter),
		"1" = list("turf" = /turf/floor/sub_deck/freighter/engine_room, "spawn" = list(/obj/structure/simple_door/blast)),
		"L" = list("turf" = /turf/floor/sub_deck/freighter, "spawn" = list(/obj/structure/multiz/ladder/up)),
		"T" = list("turf" = /turf/floor/sub_deck/freighter/engine_room, "spawn" = list(/obj/structure/vessel_bunker)),
	)
	levels += hold
	var/datum/vessel_level/deck = new
	deck.dz = 0
	deck.allowed = list(/turf/floor/beach/water/deep)
	deck.rows = list(
		".DDDDDDDDDDDDDDDDD..",
		"DDDDDDDDDDDDDDDDDDD.",
		"DHHHHDDDDDDDDDDDDDDD",
		"DHWfODDLDDDDDDDDDDDD",
		"DHHHHDDDDDDDDDDDDDDD",
		"DDDDDDDDDDDDDDDDDDD.",
		".DDDDDDDDDDDDDDDDD..",
	)
	deck.legend = list(
		"D" = list("turf" = /turf/floor/plating/carrier_deck/freighter),
		"H" = list("turf" = /turf/wall/sub_hull/freighter),
		"f" = list("turf" = /turf/floor/plating/carrier_deck/freighter),
		"W" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/vessel_helm)),
		"O" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/simple_door/key_door/anyone/ship)),
		"L" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/multiz/ladder)),
	)
	levels += deck

// The light cruiser: the freighter's hull and engine room, a gun turret fore
// and aft over a shell rack in her hold (the barbette, naval/ship_turret.dm)
// and belt armour plates along both sides of her deck.
/datum/vessel/freighter/cruiser
	name = "light cruiser"
	magnetic_base = 160

/datum/vessel/freighter/cruiser/New()
	..()
	levels = list()
	var/datum/vessel_level/hold = new
	hold.dz = -1
	hold.allowed = list(/turf/wall/rockwall, /turf/floor/beach/water/deep)
	hold.rows = list(
		".HHHHHHHHHHHHHHHHH..",
		"HHeeeeBhhhhhhhhhhhH.",
		"HeeTeeBhhhhhhhhhhhhH",
		"Heeeee1LhhRhhhhRhhhH",
		"HeeeeeBhhhhhhhhhhhhH",
		"HHeeeeBhhhhhhhhhhhH.",
		".HHHHHHHHHHHHHHHHH..",
	)
	hold.legend = list(
		"H" = list("turf" = /turf/wall/sub_hull/freighter/hold),
		"B" = list("turf" = /turf/wall/sub_bulkhead/freighter),
		"e" = list("turf" = /turf/floor/sub_deck/freighter/engine_room),
		"h" = list("turf" = /turf/floor/sub_deck/freighter),
		"1" = list("turf" = /turf/floor/sub_deck/freighter/engine_room, "spawn" = list(/obj/structure/simple_door/blast)),
		"L" = list("turf" = /turf/floor/sub_deck/freighter, "spawn" = list(/obj/structure/multiz/ladder/up)),
		"T" = list("turf" = /turf/floor/sub_deck/freighter/engine_room, "spawn" = list(/obj/structure/vessel_bunker)),
		"R" = list("turf" = /turf/floor/sub_deck/freighter, "spawn" = list(/obj/structure/shellrack)),
	)
	levels += hold
	var/datum/vessel_level/deck = new
	deck.dz = 0
	deck.allowed = list(/turf/floor/beach/water/deep)
	deck.rows = list(
		".AAAAAAAAAAAAAAAAA..",
		"DDDDDDDDDDDDDDDDDDD.",
		"DHHHHDDDDDDDDDDDDDDD",
		"DHWfODDLDDGDDDDGDDDD",
		"DHHHHDDDDDDDDDDDDDDD",
		"DDDDDDDDDDDDDDDDDDD.",
		".AAAAAAAAAAAAAAAAA..",
	)
	deck.legend = list(
		"D" = list("turf" = /turf/floor/plating/carrier_deck/freighter),
		"A" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/hull_armour)),
		"G" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/cannon/modern/ship_turret)),
		"H" = list("turf" = /turf/wall/sub_hull/freighter),
		"f" = list("turf" = /turf/floor/plating/carrier_deck/freighter),
		"W" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/vessel_helm)),
		"O" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/simple_door/key_door/anyone/ship)),
		"L" = list("turf" = /turf/floor/plating/carrier_deck/freighter, "spawn" = list(/obj/structure/multiz/ladder)),
	)
	levels += deck

/datum/vessel/freighter/sink_threshold()
	return 2

// Ladders spawned at runtime pair up after every move, as on the carrier.
/datum/vessel/freighter/relocate(x, y, heading)
	. = ..()
	if (.)
		for (var/turf/T in cells())
			for (var/obj/structure/multiz/M in T) // any storey: a hull carries everything on her, whatever deck it is on
				M.crushable = FALSE
				M.find_target()

#undef SLIPWAY_PIECE_TIME
#undef SLIPWAY_RUN
