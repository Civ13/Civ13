// Aqueducts (docs/aqueducts.md). Water runs by gravity along channel pieces
// laid on adjacent tiles, from an intake on fresh water (or a noria lifting it
// out of a river) to the town below.
//
// The water carries a level: the height it stands at, from the terrain heights
// (terrain_height.dm). An intake starts it at its water's height; a noria
// lifts it NORIA_LIFT higher. A channel on the ground can only take water
// that stands as high as the ground it lies on, and the water then sits at
// that ground. Arches and flumes are raised: they keep the water's level
// across lower ground, so a hollow or a valley can be crossed. A qanat runs
// under a hill and keeps the level through higher ground. Water never climbs.
//
// Clay and lead pipes carry it under pressure to taps (lead slowly poisons
// it). What the water reaches, next to a wet piece: a public fountain or a tap
// fills; a public bath fills; a cistern fills; a mill wheel turns on the mill race; a sewer drain is
// flushed clear of silt. A dead body or waste lying in a channel, or an
// intake on fouled water, fouls the water from there on, and every fountain
// below gives foul water. Breaking a piece cuts everything below it.
//
// Pieces and fixtures built up on a storey (storey_fittings.dm) join only the
// pieces and fixtures of their own storey. A floor sleeve pair
// (building_services.dm) carries the water one storey down, and up one only
// where the water stands as high as that storey: it never climbs above the
// level it came in at. To get water higher, pump it in a factory pipe, or fill
// a header cistern up there; a cistern holding water on a storey feeds the
// pipes beside it from its own height (aqueduct_header_cisterns).
//
// The network is walked once a minute from each intake, at most
// AQUEDUCT_WALK_LIMIT pieces, so a town's water costs a few hundred steps a
// minute and nothing in between.

#define AQUEDUCT_WALK_LIMIT 800
// Levels a noria lifts river water above the river.
#define NORIA_LIFT 2
// Units of water an intake sends to each fountain and cistern a minute.
#define AQUEDUCT_FEED 200
// Units of water an intake gives the fountains, baths, cisterns and mains
// fixtures along its channels each minute when its river runs at an ordinary
// flow; a noria's pots lift less. A low river gives a share of it
// (river_yield_share, river_flood.dm). Canals, mill races and drains take the
// passing water and cost nothing.
#define AQUEDUCT_INTAKE_YIELD 1200
#define AQUEDUCT_NORIA_YIELD 800
// Units a public bath takes each minute to stay full.
#define AQUEDUCT_BATH_FEED 100
#define AQUEDUCT_FOUNTAIN_CAPACITY 600
#define AQUEDUCT_FOUL_COLOR "#8a6a3a"

var/global/aqueduct_revision = 0
var/global/list/aqueduct_intakes = list()
var/global/list/aqueduct_wet_pieces = list()
var/global/aqueduct_last_flow = -600
// Set by aqueduct_feed(): the units the fixture just took, or -1 when it went
// without because its intake had nothing left to give this minute.
var/global/aqueduct_fed_units = 0
// Every stone cistern, lazily made: those up on a storey are header cisterns.
var/global/list/aqueduct_cisterns

// ---- pieces ---------------------------------------------------------------

/obj/structure/aqueduct
	name = "aqueduct channel"
	icon = 'icons/obj/aqueducts.dmi'
	icon_state = "channel0"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.04
	not_movable = TRUE
	not_disassemblable = FALSE
	var/junction_prefix = "channel"
	// Raised pieces keep the water's level over lower ground.
	var/raised = FALSE
	// Underground pieces keep it through higher ground as well.
	var/underground = FALSE
	// Whether this piece joins to its neighbours (single pieces like a qanat
	// shaft still join; the icon just doesn't show it).
	var/junction_icon = TRUE
	var/tmp/wet = FALSE
	var/tmp/foul = FALSE
	var/tmp/wet_level = 0

/obj/structure/aqueduct/persistence_runtime_var(key)
	return (key in list("wet", "foul", "wet_level")) || ..()

/obj/structure/aqueduct/New()
	..()
	aqueduct_revision++
	if (!restoring)
		aqueduct_update_around(get_turf(src))

// Junctions follow the neighbours, which a load places one by one: join up
// once the level is in.
/obj/structure/aqueduct/after_load()
	..()
	aqueduct_update_around(get_turf(src))

/obj/structure/aqueduct/on_runtime_spawn()
	..()
	aqueduct_update_around(get_turf(src))

/obj/structure/aqueduct/Destroy()
	var/turf/T = get_turf(src)
	aqueduct_revision++
	aqueduct_wet_pieces -= src
	. = ..()
	aqueduct_update_around(T, src)
	if (wet)
		station_water_cue_refresh_around(T)

/// Updates the aqueduct's icon and overlays from its neighbours.
/obj/structure/aqueduct/proc/aqueduct_update_icon()
	overlays.Cut()
	var/junction = 0
	var/turf/T = get_turf(src)
	var/storey = storey_of(src)
	if (T)
		for (var/d in cardinal)
			var/turf/N = get_step(T, d)
			if (aqueduct_piece_at(N, null, storey) || aqueduct_joining_fixture_at(N, storey))
				junction |= d
	if (junction_icon)
		icon_state = "[junction_prefix][junction]"
	if (wet && junction_icon)
		var/image/I = image(icon, "water[junction]")
		if (foul)
			I.color = AQUEDUCT_FOUL_COLOR
		overlays += I
	// The joining half on each fixture's own tile, drawn just under the fixture
	// even when the fixture lies lower than the channel (a sewer drain).
	if (junction_icon && T)
		for (var/d in cardinal)
			var/obj/structure/S = (junction & d) ? aqueduct_joining_fixture_at(get_step(T, d), storey) : null
			if (!S)
				continue
			var/back = turn(d, 180)
			var/image/half = image(icon, "[junction_prefix][back]")
			half.layer = min(layer, S.layer - 0.0005)
			half.pixel_x = step_offset_x(d)
			half.pixel_y = step_offset_y(d)
			half.mouse_opacity = 0
			overlays += half
			if (wet)
				var/image/W = image(icon, "water[back]")
				W.layer = half.layer
				W.pixel_x = half.pixel_x
				W.pixel_y = half.pixel_y
				W.mouse_opacity = 0
				if (foul)
					W.color = AQUEDUCT_FOUL_COLOR
				overlays += W
		// A fixture fed only across a corner (aqueduct_feed reaches the whole
		// ring): an arm to the corner, the matching arm on the fixture's tile,
		// and the joint filling the corner the two tiles share. A wet corner
		// stays visible when the side-on channel is dry. Intakes feed only
		// cardinal pieces (aqueduct_walk), so they never draw one.
		for (var/d in list(NORTHEAST, SOUTHEAST, NORTHWEST, SOUTHWEST))
			var/turf/F = get_step(T, d)
			var/obj/structure/S = aqueduct_joining_fixture_at(F, storey)
			if (!S || istype(S, /obj/structure/aqueduct_intake) || (wet ? aqueduct_wet_side_joined(F, storey) : aqueduct_side_joined(F, null, storey)))
				continue
			var/joint = (d == NORTHEAST || d == SOUTHWEST) ? 5 : 6
			aqueduct_add_diagonal_part("[junction_prefix]_diag[d]", "water_diag[d]", layer, 0, 0)
			aqueduct_add_diagonal_part("[junction_prefix]_diag[15 - d]", "water_diag[15 - d]", min(layer, S.layer - 0.0005), step_offset_x(d), step_offset_y(d))
			aqueduct_add_diagonal_part("[junction_prefix]_diagjoint[joint]", "water_diagjoint[joint]", layer, step_offset_x(d) / 2, step_offset_y(d) / 2)

/// Adds one diagonal piece (and its water when wet) as an overlay at the given layer and pixel offset.
/obj/structure/aqueduct/proc/aqueduct_add_diagonal_part(piece_state, water_state, piece_layer, px, py)
	var/image/P = image(icon, piece_state)
	P.layer = piece_layer
	P.pixel_x = px
	P.pixel_y = py
	P.mouse_opacity = 0
	overlays += P
	if (!wet)
		return
	var/image/W = image(icon, water_state)
	W.layer = piece_layer
	W.pixel_x = px
	W.pixel_y = py
	W.mouse_opacity = 0
	if (foul)
		W.color = AQUEDUCT_FOUL_COLOR
	overlays += W

/// Sets whether the aqueduct is wet and foul, with water at level.
/obj/structure/aqueduct/proc/set_wet(state, is_foul, level)
	wet_level = level
	if (wet == state && foul == is_foul)
		return
	var/flow_changed = wet != state
	wet = state
	foul = is_foul
	var/turf/T = get_turf(src)
	var/refresh_joins = FALSE
	if (flow_changed && junction_icon && T)
		for (var/d in cardinal)
			if (aqueduct_joining_fixture_at(get_step(T, d), storey_of(src)))
				refresh_joins = TRUE
				break
	if (refresh_joins)
		aqueduct_update_around(T)
	else
		aqueduct_update_icon()
	station_water_cue_refresh_around(T)

// The level of water this piece carries on, given water arriving at `level`,
// or null if the water can't enter it.
/// Returns the water level the aqueduct carries onward from level.
/obj/structure/aqueduct/proc/carry_level(level)
	return aqueduct_route_level(get_turf(src), level, raised, underground, storey_of(src))

/// Returns the water level an aqueduct would have at turf T, or null when the terrain is too high.
/// Up on a storey the piece stands STOREY_HEIGHT_LEVELS a storey above the ground, and even a pipe takes only water that stands that high.
/proc/aqueduct_route_level(turf/T, level, raised, underground, storey = 0)
	var/h = terrain_height_at(T) + STOREY_HEIGHT_LEVELS * max(0, storey)
	if (underground && storey <= 0)
		return level
	if (h > level)
		return null
	return (raised || underground) ? level : h

// Something lying in the channel that fouls the water from here on.
/// Returns TRUE when the aqueduct is fouled, such as by a corpse on it.
/obj/structure/aqueduct/proc/fouled_here()
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/storey = storey_of(src)
	for (var/mob/living/L in T) // any storey: the storey is checked below
		if (L.stat == DEAD && storey_of(L) == storey)
			return TRUE
	for (var/obj/item/weapon/reagent_containers/food/snacks/poo/P in T) // any storey: the storey is checked below
		if (!istype(P, /obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer) && storey_of(P) == storey)
			return TRUE
	return FALSE

/obj/structure/aqueduct/examine(mob/user, distance = -1)
	. = ..()
	if (!within_reach(src, user, 2))
		return
	if (!wet)
		to_chat(user, SPAN_NOTICE("It is dry. Water only runs downhill to it from an intake or a noria."))
	else if (foul)
		to_chat(user, SPAN_WARNING("The water in it is brown and stinks."))
	else
		to_chat(user, SPAN_NOTICE("Clean water runs along it."))

/obj/structure/aqueduct/channel
	name = "aqueduct channel"
	desc = "A stone-lined channel laid on the ground. Water from an intake runs along it, but only downhill: it can't be laid higher than the water that feeds it."

/obj/structure/aqueduct/flume
	name = "timber flume"
	desc = "A wooden trough on trestle legs. It carries water level across lower ground, so a channel can cross a dip."
	icon_state = "flume0"
	junction_prefix = "flume"
	raised = TRUE
	layer = 4.4

/obj/structure/aqueduct/arch
	name = "aqueduct arches"
	desc = "Stone arches carrying the channel high over the ground. Water keeps its level across a hollow or a valley, and people walk underneath."
	icon_state = "arch0"
	junction_prefix = "arch"
	raised = TRUE
	layer = 4.45

/obj/structure/aqueduct/qanat
	name = "qanat shaft"
	desc = "An access shaft over an underground water channel. A qanat keeps the water's level through a hill, where an open channel would have to climb."
	icon_state = "qanat"
	underground = TRUE
	junction_icon = FALSE

/obj/structure/aqueduct/qanat/aqueduct_update_icon()
	overlays.Cut()
	icon_state = wet ? "qanat_wet" : "qanat"

// Pipes carry the water under pressure: down a valley and up the far side to
// the level it came in at, like a siphon. A lead pipe poisons the water it
// feeds a tap or a fountain next to it now and then.
/obj/structure/aqueduct/pipe
	name = "clay water pipe"
	desc = "A terracotta pipe that carries aqueduct water under pressure: down a dip and up again to the height it came in at, but never higher. Run it to a tap or a bath."
	icon_state = "pipe_clay0"
	junction_prefix = "pipe_clay"
	underground = TRUE
	// Percent chance a minute's water through it picks up lead.
	var/lead_chance = 0

/obj/structure/aqueduct/pipe/lead
	name = "lead water pipe"
	desc = "A soldered lead pipe that carries aqueduct water under pressure to a house. It holds more than clay and never cracks in frost, but water that stands in lead picks up its poison."
	icon_state = "pipe_lead0"
	junction_prefix = "pipe_lead"
	lead_chance = 25

/// Returns the aqueduct piece on storey of turf T (the ground by default) other than except, or null.
/proc/aqueduct_piece_at(turf/T, obj/structure/aqueduct/except, storey = 0)
	if (!T)
		return null
	for (var/obj/structure/aqueduct/P in T) // any storey: the storey is checked below
		if (P != except && !QDELETED(P) && storey_of(P) == storey)
			return P
	return null

/// Returns TRUE when an aqueduct piece other than except lies directly north, south, east or west of T, on storey.
/proc/aqueduct_side_joined(turf/T, obj/structure/aqueduct/except, storey = 0)
	for (var/d in cardinal)
		if (aqueduct_piece_at(get_step(T, d), except, storey))
			return TRUE
	return FALSE

// Don't let an unlit or invisible side-on arm hide visible flowing water.
/proc/aqueduct_wet_side_joined(turf/T, storey = 0)
	for (var/d in cardinal)
		var/obj/structure/aqueduct/P = aqueduct_piece_at(get_step(T, d), null, storey)
		if (P && P.wet && P.junction_icon)
			return TRUE
	return FALSE

/// Returns the aqueduct piece one storey up (up TRUE) or down from P through a floor sleeve pair on its tile, or a ground piece on a separate native level, or null.
/proc/aqueduct_sleeve_piece(obj/structure/aqueduct/P, up)
	var/turf/T = get_turf(P)
	if (!T)
		return null
	var/storey = storey_of(P)
	if (floor_sleeve_storey_partner(floor_sleeve_at(T, storey), up))
		return aqueduct_piece_at(T, null, storey + (up ? 1 : -1))
	// Between separate native levels water only ever falls.
	if (!storey && !up)
		return aqueduct_piece_at(floor_sleeve_link(T, FALSE))
	return null

/// Refreshes the aqueduct pieces around T: its eight neighbours, and the ring of any fixture beside T, whose corner arms depend on side-on joins.
/proc/aqueduct_update_around(turf/T, obj/structure/aqueduct/except)
	if (!T)
		return
	// Every storey: a tile can carry a piece on the ground and others up on its storeys.
	var/list/done = list()
	for (var/turf/N in range(1, T))
		for (var/obj/structure/aqueduct/P in N) // any storey: every storey's channel is drawn again
			if (P != except && !QDELETED(P) && !(P in done))
				done += P
				P.aqueduct_update_icon()
		if (N == T || !aqueduct_any_fixture_at(N))
			continue
		for (var/turf/R in range(1, N))
			for (var/obj/structure/aqueduct/P in R) // any storey: every storey's channel is drawn again
				if (P != except && !QDELETED(P) && !(P in done))
					done += P
					P.aqueduct_update_icon()

// An intake feeds the channel beside it and a wet channel feeds the fixtures
// beside it (aqueduct_feed), so the channel draws its branch toward them:
// a junction arm for a cardinal neighbour, a corner arm and joint for a
// diagonal one (aqueduct_update_icon).
/// Returns the intake or fixture the aqueduct feeds on storey of T (the ground by default), or null.
/proc/aqueduct_joining_fixture_at(turf/T, storey = 0)
	if (!T)
		return null
	for (var/obj/structure/S in T) // any storey: the storey is checked below
		if (!QDELETED(S) && S.aqueduct_joins() && storey_of(S) == storey)
			return S
	return null

/// Returns TRUE when T holds an intake or fixture an aqueduct feeds, on any storey.
/proc/aqueduct_any_fixture_at(turf/T)
	if (!T)
		return FALSE
	for (var/obj/structure/S in T) // any storey: a channel feeds a fixture on any storey of its tile
		if (!QDELETED(S) && S.aqueduct_joins())
			return TRUE
	return FALSE

/// Returns TRUE when aqueduct channels beside this structure draw a branch to it.
/obj/structure/proc/aqueduct_joins()
	return FALSE

/obj/structure/aqueduct_intake/aqueduct_joins()
	return TRUE

/obj/structure/sink/aqueduct_fountain/aqueduct_joins()
	return TRUE

/obj/structure/aqueduct_bath/aqueduct_joins()
	return TRUE

/obj/structure/reagent_dispensers/cistern/aqueduct_joins()
	return TRUE

/obj/structure/workshop_machine/mover/mill_wheel/aqueduct_joins()
	return TRUE

/obj/structure/sewer_piece/drain/aqueduct_joins()
	return TRUE

/// Refreshes the channel branches around this structure's old and new tiles.
/obj/structure/proc/aqueduct_fixture_moved(atom/previous)
	if (!aqueduct_joins())
		return
	aqueduct_update_around(get_turf(previous))
	aqueduct_update_around(get_turf(src))

// ---- intakes --------------------------------------------------------------

/// Returns TRUE when T is fresh (non-salt) water an aqueduct can draw from.
/proc/aqueduct_fresh_water(turf/T)
	if (!istype(T, /turf/floor/beach/water))
		return FALSE
	if (istype(T, /turf/floor/beach/water/coastwater) || istype(T, /turf/floor/beach/water/shallowsaltwater) || istype(T, /turf/floor/beach/water/deep/saltwater) || istype(T, /turf/floor/beach/water/ice))
		return FALSE
	return TRUE

// An intake: the head of an aqueduct, set on the bank of fresh water.
/obj/structure/aqueduct_intake
	name = "aqueduct intake"
	desc = "A stone intake head with a grate, set on the bank of a river or a lake. Fresh water runs from it into the channels laid next to it."
	icon = 'icons/obj/aqueducts.dmi'
	icon_state = "intake"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	layer = 2.05
	not_movable = TRUE
	not_disassemblable = FALSE
	var/tmp/flow_seconds = 0
	var/tmp/last_flow_tick = 0
	var/tmp/last_reached = 0
	// Water left to give this minute, and whether a fixture went without last minute.
	var/tmp/yield_left = 0
	var/tmp/ran_short = FALSE

/obj/structure/aqueduct_intake/persistence_runtime_var(key)
	return (key in list("flow_seconds", "last_flow_tick", "last_reached", "yield_left", "ran_short")) || ..()

/obj/structure/aqueduct_intake/New()
	..()
	last_flow_tick = world.time
	aqueduct_intakes |= src
	processing_objects |= src
	aqueduct_revision++
	face_water()

/obj/structure/aqueduct_intake/on_runtime_spawn()
	..()
	aqueduct_intakes |= src
	processing_objects |= src

/obj/structure/aqueduct_intake/Destroy()
	aqueduct_intakes -= src
	processing_objects -= src
	aqueduct_revision++
	return ..()

/// Turns the intake to face the water.
/obj/structure/aqueduct_intake/proc/face_water()
	var/turf/W = water_turf()
	if (W)
		dir = get_dir(src, W)

// The fresh water this intake draws from, or null.
/// Returns the water turf beside the intake, or null.
/obj/structure/aqueduct_intake/proc/water_turf()
	return aqueduct_bank_water(get_turf(src))

/// Returns a fresh water turf next to T, or null when there is none.
/proc/aqueduct_bank_water(turf/T)
	if (!T)
		return null
	for (var/d in cardinal)
		var/turf/W = get_step(T, d)
		if (aqueduct_fresh_water(W))
			return W
	return null

// Why no water comes in, or null.
/// Returns the reason the intake is not flowing, or null when it is.
/obj/structure/aqueduct_intake/proc/idle_reason()
	var/turf/W = water_turf()
	if (!W)
		return "It isn't beside fresh water. Set it on the bank of a river or a lake; seawater is no good."
	if (get_temp(src) <= 0 && istype(W, /turf/floor/beach/water/ice))
		return "The water is frozen."
	if (weather_heat_at(W))
		return "The water has dried up in the heat."
	return null

// Height the water stands at as it leaves the intake.
/// Returns the terrain height of the intake's water.
/obj/structure/aqueduct_intake/proc/head_level()
	return terrain_height_at(water_turf())

/// Returns TRUE when the intake's water source is fouled.
/obj/structure/aqueduct_intake/proc/source_fouled()
	var/turf/W = water_turf()
	if (!W)
		return FALSE
	if (istype(W, /turf/floor/beach/water/swamp))
		return TRUE
	return (sewers_apply() && sewer_fouls_near(W)) || river_fouled_at(W)

/// Returns the units of water the intake gives its fixtures in a minute at an ordinary river flow.
/obj/structure/aqueduct_intake/proc/full_yield()
	return AQUEDUCT_INTAKE_YIELD

/// Returns the units of water the intake gives its fixtures this minute, less when its river runs low.
/obj/structure/aqueduct_intake/proc/minute_yield()
	return round(full_yield() * river_yield_share(water_turf()))

/obj/structure/aqueduct_intake/process_interval(configured_seconds = 2)
	if (QDELETED(src) || !isturf(loc))
		return PROCESS_KILL
	var/elapsed = min(2, max(0, configured_seconds), max(0, (world.time - last_flow_tick) / 10))
	last_flow_tick = world.time
	flow_seconds += elapsed
	if (flow_seconds < 60)
		return
	flow_seconds = 0
	flow_minute()

// One minute of water down every network, from every intake at once: wet what
// the water reaches, dry what it no longer does, and feed what stands beside it.
/// Starts a minute of aqueduct flow unless one ran recently.
/obj/structure/aqueduct_intake/proc/flow_minute()
	if (world.time - aqueduct_last_flow < 550)
		return
	aqueduct_flow_all()

/// Recomputes water flow from every aqueduct intake and updates all reached pieces.
/proc/aqueduct_flow_all()
	aqueduct_last_flow = world.time
	var/list/reached = list()
	// The intakes whose water reaches each piece, nearest the head of the list first.
	var/list/intakes_of = list()
	for (var/obj/structure/aqueduct_intake/I in aqueduct_intakes)
		if (QDELETED(I) || !isturf(I.loc))
			continue
		var/list/mine = I.idle_reason() ? list() : aqueduct_walk(I)
		I.last_reached = mine.len
		I.yield_left = mine.len ? I.minute_yield() : 0
		I.ran_short = FALSE
		I.flow_icon()
		for (var/obj/structure/aqueduct/P in mine)
			var/list/known = intakes_of[P]
			if (known)
				known += I
			else
				intakes_of[P] = list(I)
		aqueduct_merge_reached(reached, mine)
	// Header cisterns up on a storey feed only what no intake reaches, and pay
	// for every fixture they fill out of what they hold.
	var/list/header_of = list()
	var/list/headers = aqueduct_header_cisterns()
	for (var/obj/structure/reagent_dispensers/cistern/C in headers)
		var/list/mine = aqueduct_walk_from(C, atom_height(C), FALSE)
		for (var/obj/structure/aqueduct/P in mine)
			if (!reached[P])
				header_of[P] = C
		aqueduct_merge_reached(reached, mine)
	for (var/obj/structure/aqueduct/P in aqueduct_wet_pieces)
		if (!(P in reached))
			P.set_wet(FALSE, FALSE, 0)
	aqueduct_wet_pieces = list()
	var/list/fed = list()
	for (var/obj/structure/aqueduct/P in reached)
		var/list/state = reached[P]
		var/obj/structure/reagent_dispensers/cistern/header = header_of[P]
		// What an intake feeds comes out of that intake's water for the minute:
		// the fixtures nearest the intake fill first, and the rest go without
		// once it is spent.
		var/list/sources = header ? null : intakes_of[P]
		P.set_wet(TRUE, state[2], state[1])
		aqueduct_wet_pieces += P
		var/storey = storey_of(P)
		for (var/atom/A in range(1, P))
			if (A in fed)
				continue
			// Only what stands on the piece's own storey; ground under a storey's pipe stays dry.
			if (isturf(A) ? storey : (!isobj(A) || storey_of(A) != storey))
				continue
			if (header)
				// A header never fills itself or another header.
				if (A in headers)
					continue
				if (!header.reagents || header.reagents.get_reagent_amount("water") < AQUEDUCT_FEED)
					break
			var/obj/structure/aqueduct_intake/payer = sources ? aqueduct_paying_intake(sources) : null
			aqueduct_fed_units = 0
			if (aqueduct_feed(A, P, sources ? (payer ? min(AQUEDUCT_FEED, payer.yield_left) : 0) : AQUEDUCT_FEED))
				fed += A
				if (header)
					header.reagents.remove_reagent("water", AQUEDUCT_FEED)
				else if (payer)
					payer.yield_left -= aqueduct_fed_units
			else if (aqueduct_fed_units < 0)
				for (var/obj/structure/aqueduct_intake/I in sources)
					I.ran_short = TRUE
	return reached

/// Returns the first intake in sources with water left to give this minute, or null.
/proc/aqueduct_paying_intake(list/sources)
	for (var/obj/structure/aqueduct_intake/I in sources)
		if (I.yield_left > 0)
			return I
	return null

/// Adds the pieces of one walk to reached, keeping the higher level and any foulness.
/proc/aqueduct_merge_reached(list/reached, list/mine)
	for (var/obj/structure/aqueduct/P in mine)
		var/list/state = mine[P]
		var/list/known = reached[P]
		if (!known)
			reached[P] = state
		else
			reached[P] = list(max(known[1], state[1]), known[2] || state[2])

/// Returns the stone cisterns up on a storey that hold enough water to feed the aqueduct pipes beside them.
/proc/aqueduct_header_cisterns()
	. = list()
	for (var/obj/structure/reagent_dispensers/cistern/C in aqueduct_cisterns)
		if (QDELETED(C) || !isturf(C.loc) || storey_of(C) <= 0)
			continue
		if (C.reagents && C.reagents.get_reagent_amount("water") >= AQUEDUCT_FEED)
			. += C

/// Hook to update the intake's flow icon. Does nothing by default.
/obj/structure/aqueduct_intake/proc/flow_icon()
	return

/obj/structure/aqueduct_intake/examine(mob/user, distance = -1)
	. = ..()
	if (!within_reach(src, user, 2))
		return
	var/why = idle_reason()
	if (why)
		to_chat(user, SPAN_WARNING(why))
	else
		to_chat(user, SPAN_NOTICE("Water runs in[source_fouled() ? ", brown and foul" : ""]. Last it reached [last_reached] piece\s of channel."))
		var/low = river_yield_text(water_turf()) // river_flood.dm
		if (low)
			to_chat(user, SPAN_WARNING(low))
		if (ran_short)
			to_chat(user, SPAN_WARNING("It did not bring enough water for every fountain, bath, cistern and fixture along its channels this last minute. Those nearest the intake fill first."))

/obj/structure/aqueduct_intake/noria
	name = "noria"
	desc = "A great timber water wheel with clay pots on its rim. Set on the bank of a flowing river, the current turns it and the pots lift water two levels above the river into the channels next to it."
	icon_state = "noria"
	layer = 4.3

/obj/structure/aqueduct_intake/noria/idle_reason()
	. = ..()
	if (.)
		return
	if (!river_current_direction(water_turf()))
		return "The water beside it doesn't flow. A noria needs a river's current to turn it."
	return null

/obj/structure/aqueduct_intake/noria/full_yield()
	return AQUEDUCT_NORIA_YIELD

/obj/structure/aqueduct_intake/noria/head_level()
	return ..() + NORIA_LIFT

/obj/structure/aqueduct_intake/noria/flow_icon()
	icon_state = idle_reason() ? "noria" : "noria_on"

// Walk the network from intake I. Returns piece = list(level, foul) for every
// piece the water reaches.
/// Walks the aqueduct network from intake I and returns the pieces its water reaches.
/proc/aqueduct_walk(obj/structure/aqueduct_intake/I)
	return aqueduct_walk_from(I, I.head_level(), I.source_fouled())

/// Walks the aqueduct network from source S (an intake or a header cistern), water starting at level head, and returns the pieces it reaches.
/proc/aqueduct_walk_from(obj/structure/S, head, start_foul)
	. = list()
	var/turf/start = get_turf(S)
	if (!start)
		return
	var/start_storey = storey_of(S)
	var/list/queue = list()
	for (var/d in cardinal)
		var/obj/structure/aqueduct/P = aqueduct_piece_at(get_step(start, d), null, start_storey)
		if (P)
			queue += P
			queue[P] = list(head, start_foul)
	var/steps = 0
	while (queue.len && steps < AQUEDUCT_WALK_LIMIT)
		var/obj/structure/aqueduct/P = queue[1]
		var/list/arriving = queue[P]
		queue.Cut(1, 2)
		steps++
		var/level = P.carry_level(arriving[1])
		if (isnull(level))
			continue
		// A sand filter can clean foul water (water_treatment.dm).
		var/is_foul = P.treats_water(arriving[2] || P.fouled_here())
		var/list/known = .[P]
		if (known && known[1] >= level && (known[2] || !is_foul))
			continue
		.[P] = list(level, is_foul)
		var/turf/T = get_turf(P)
		var/storey = storey_of(P)
		for (var/d in cardinal)
			var/obj/structure/aqueduct/N = aqueduct_piece_at(get_step(T, d), null, storey)
			if (N && !(N in queue))
				queue += N
				queue[N] = list(level, is_foul)
		// Water falls through a floor sleeve to the piece under it, with head
		// enough to enter it.
		var/obj/structure/aqueduct/D = aqueduct_sleeve_piece(P, FALSE)
		if (D && !(D in queue))
			queue += D
			queue[D] = list(max(level, atom_height(D)), is_foul)
		// It rises through one only to a storey no higher than it stands
		// (carry_level turns it back otherwise).
		var/obj/structure/aqueduct/U = aqueduct_sleeve_piece(P, TRUE)
		if (U && !(U in queue))
			queue += U
			queue[U] = list(level, is_foul)

// Feed what stands next to a wet piece. Returns TRUE if A took water.
// limit is the most a fountain, bath, cistern or mains fixture may take; at 0
// they go without. aqueduct_fed_units tells the caller what was taken.
/// Feeds water from aqueduct piece P into A, such as a trench, fountain or bath, giving a metered fixture at most limit units.
/proc/aqueduct_feed(atom/A, obj/structure/aqueduct/P, limit = AQUEDUCT_FEED)
	aqueduct_fed_units = 0
	// A dry canal cut beside the channel floods, if it lies no higher than the water.
	if (istype(A, /turf/floor/trench))
		var/turf/floor/trench/TR = A
		TR.trench_take_water(P.wet_level)
		return TRUE
	if (istype(A, /obj/structure/sink/aqueduct_fountain))
		var/obj/structure/sink/aqueduct_fountain/F = A
		if (limit <= 0)
			aqueduct_fed_units = -1
			return FALSE
		aqueduct_fed_units = F.fed_minute(P.foul, limit)
		return TRUE
	if (istype(A, /obj/structure/aqueduct_bath))
		var/obj/structure/aqueduct_bath/BA = A
		if (limit <= 0)
			aqueduct_fed_units = -1
			return FALSE
		BA.fed_minute(P.foul)
		aqueduct_fed_units = min(limit, AQUEDUCT_BATH_FEED)
		return TRUE
	if (istype(A, /obj/structure/reagent_dispensers/cistern))
		var/obj/structure/reagent_dispensers/cistern/C = A
		if (C.reagents && C.reagents.total_volume < C.reagents.maximum_volume)
			if (limit <= 0)
				aqueduct_fed_units = -1
				return FALSE
			aqueduct_fed_units = min(AQUEDUCT_FEED, limit, C.reagents.maximum_volume - C.reagents.total_volume)
			C.reagents.add_reagent("water", aqueduct_fed_units)
		return TRUE
	if (istype(A, /obj/structure/workshop_machine/mover/mill_wheel))
		var/obj/structure/workshop_machine/mover/mill_wheel/M = A
		M.race_fed_until = world.time + 900
		return TRUE
	if (istype(A, /obj/structure/sewer_piece/drain))
		var/obj/structure/sewer_piece/drain/D = A
		if (D.clogged)
			D.set_clogged(FALSE)
		return TRUE
	// Sinks, toilets, urinals, showers and tubs on the mains (mains_fixtures.dm).
	if (istype(A, /obj/structure))
		var/obj/structure/S = A
		if (limit <= 0)
			if (S.on_mains() && S.mains_water() < S.mains_capacity())
				aqueduct_fed_units = -1
			return FALSE
		var/held = S.mains_water()
		. = S.mains_aqueduct_feed(P.foul)
		aqueduct_fed_units = max(0, S.mains_water() - held)
		return
	if (istype(A, /obj/machinery/washing_machine))
		var/obj/machinery/washing_machine/WM = A
		return WM.aqueduct_fill(limit)
	return FALSE

// ---- mill race --------------------------------------------------------------

/obj/structure/workshop_machine/mover/mill_wheel/var/tmp/race_fed_until = 0

/obj/structure/workshop_machine/mover/mill_wheel/persistence_runtime_var(key)
	return key == "race_fed_until" || ..()

// ---- fountains --------------------------------------------------------------

/obj/structure/sink/aqueduct_fountain
	name = "public fountain"
	desc = "A stone basin with a carved spout. It fills only from an aqueduct channel next to it; draw water with a bucket or drink from it."
	icon = 'icons/obj/aqueducts.dmi'
	icon_state = "fountain"
	density = TRUE
	not_disassemblable = FALSE
	volume = 0
	max_volume = AQUEDUCT_FOUNTAIN_CAPACITY
	var/tmp/last_fed = -1200
	// Lead from the pipes that fed it, in units, given with what's drawn.
	var/lead = 0
	var/full_state = "fountain_full"
	var/dry_state = "fountain"

/obj/structure/sink/aqueduct_fountain/persistence_runtime_var(key)
	return key == "last_fed" || ..()

// Only the aqueduct fills it.
/obj/structure/sink/aqueduct_fountain/refill()
	return

/// Records that the fountain was fed this minute, with foul water if is_foul, and returns the units it took, at most limit.
/obj/structure/sink/aqueduct_fountain/proc/fed_minute(is_foul, limit = AQUEDUCT_FEED)
	last_fed = world.time
	dirty = is_foul
	if (prob(25))
		for (var/obj/structure/aqueduct/pipe/lead/LP in range(1, src))
			if (LP.wet && storey_of(LP) == storey_of(src))
				lead = min(10, lead + 1)
				break
	. = max(0, min(AQUEDUCT_FEED, limit, max_volume - volume))
	volume += .
	update_icon()

/obj/structure/sink/aqueduct_fountain/update_icon()
	var/flowing = world.time - last_fed < 1200
	icon_state = volume > 0 && flowing ? full_state : dry_state
	color = dirty && volume > 0 ? AQUEDUCT_FOUL_COLOR : null

/obj/structure/sink/aqueduct_fountain/has_nearby_fecal_waste()
	return dirty

// Foul water carries its germs into what is drawn from it.
/obj/structure/sink/aqueduct_fountain/attackby(obj/item/O, mob/living/user)
	var/obj/item/weapon/reagent_containers/RG = O
	if (dirty && istype(RG) && RG.is_open_container() && RG.reagents && volume > 0)
		if (RG.reagents.total_volume >= RG.volume)
			to_chat(user, SPAN_WARNING("\The [RG] is full."))
			return TRUE
		if (!do_after(user, 15, src, check_for_repeats = FALSE) || QDELETED(RG))
			return TRUE
		draw_foul(RG)
		user.visible_message(SPAN_NOTICE("[user] fills \the [RG] at \the [src]."), SPAN_NOTICE("You fill \the [RG] at \the [src]. The water is brown."))
		playsound(loc, 'sound/effects/watersplash.ogg', 100, TRUE)
		return TRUE
	var/before = istype(RG) && RG.reagents ? RG.reagents.total_volume : 0
	. = ..()
	if (lead > 0 && istype(RG) && RG.reagents && RG.reagents.total_volume > before)
		give_lead(RG)
	update_icon()

// Water that stood in lead pipes carries a little of it.
/// Adds lead from the fountain's pipes to container RG.
/obj/structure/sink/aqueduct_fountain/proc/give_lead(obj/item/weapon/reagent_containers/RG)
	if (lead <= 0 || !RG.reagents)
		return
	RG.reagents.add_reagent("lead", 1)
	RG.note_food_toxin("water from \the [name] fed by lead pipes at ([x],[y],[z])")
	lead--

// Fill RG with foul water, germs and all. Returns the units drawn.
/// Draws foul water into container RG. Returns the amount drawn.
/obj/structure/sink/aqueduct_fountain/proc/draw_foul(obj/item/weapon/reagent_containers/RG)
	var/amount = min(volume, RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)
	if (amount <= 0)
		return 0
	RG.reagents.add_reagent("cholera", amount * 0.05)
	RG.note_food_toxin("unboiled water from a fouled [name] at ([x],[y],[z])")
	RG.reagents.add_reagent("water", amount * 0.95)
	give_lead(RG)
	volume -= amount
	update_icon()
	return amount

/obj/structure/sink/aqueduct_fountain/attack_hand(mob/user)
	if (dirty && ishuman(user) && volume > 0 && Adjacent(user))
		var/mob/living/human/H = user
		if (H.a_intent == I_GRAB)
			. = ..()
			H.catch_dirty_water_illness(30)
			return
	return ..()

/obj/structure/sink/aqueduct_fountain/examine(mob/user, distance = -1)
	. = ..()
	if (!within_reach(src, user, 2))
		return
	if (volume <= 0)
		to_chat(user, SPAN_NOTICE("It is dry. An aqueduct channel running past it fills it."))
	else
		to_chat(user, SPAN_NOTICE("It holds [round(volume)] of [max_volume] units of water[dirty ? ", brown and foul" : ""]."))

// A tap on the end of a pipe: a fountain for one house.
/obj/structure/sink/aqueduct_fountain/tap
	name = "water tap"
	desc = "A bronze standpipe over a stone trough. Fed by a water pipe from an aqueduct, it runs while the aqueduct does."
	icon_state = "tap"
	full_state = "tap_running"
	dry_state = "tap"
	density = FALSE
	max_volume = 300

// ---- public baths -----------------------------------------------------------

/obj/structure/aqueduct_bath
	name = "public bath"
	desc = "A stone-lined pool of a public bathhouse, filled from an aqueduct channel next to it. Undress and bathe to get properly clean; with a fire or a brazier close by the water is warm."
	icon = 'icons/obj/aqueducts.dmi'
	icon_state = "bath"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.06
	not_movable = TRUE
	not_disassemblable = FALSE
	var/full = FALSE
	var/dirty = FALSE
	var/tmp/last_fed = -1200
	var/tmp/busy = FALSE

/obj/structure/aqueduct_bath/persistence_runtime_var(key)
	return key == "last_fed" || key == "busy" || ..()

/// Records that the bath was fed this minute, with foul water if is_foul.
/obj/structure/aqueduct_bath/proc/fed_minute(is_foul)
	last_fed = world.time
	full = TRUE
	dirty = is_foul
	update_icon()

// Water drains away a few minutes after the aqueduct stops.
/// Returns TRUE when the bath still holds water, emptying it if not fed recently.
/obj/structure/aqueduct_bath/proc/has_water()
	if (full && world.time - last_fed > 3000)
		full = FALSE
		update_icon()
	return full

/obj/structure/aqueduct_bath/update_icon()
	icon_state = full ? "bath_full" : "bath"
	color = full && dirty ? AQUEDUCT_FOUL_COLOR : null

/// Returns whether a heat source is near the bath.
/obj/structure/aqueduct_bath/proc/warm()
	return nearby_heat_source(src)

/obj/structure/aqueduct_bath/attack_hand(mob/living/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	var/mob/living/human/H = user
	if (!has_water())
		to_chat(H, SPAN_WARNING("\The [src] is empty. An aqueduct channel next to it fills it."))
		return
	if (busy)
		to_chat(H, SPAN_WARNING("Someone is already bathing here."))
		return
	H.visible_message(SPAN_NOTICE("[H] climbs into \the [src] to bathe."), SPAN_NOTICE("You climb into \the [src] and start to bathe."))
	busy = TRUE
	var/done = do_after(H, 100, src)
	busy = FALSE
	if (!done || QDELETED(src))
		return
	bathe(H)

// What a full soak does. Returns TRUE if the bather got clean.
/// Lets H bathe, washing them and putting out fire. Returns FALSE if the bath is empty.
/obj/structure/aqueduct_bath/proc/bathe(mob/living/human/H)
	if (!has_water())
		return FALSE
	H.ExtinguishMob()
	H.clean_blood()
	if (dirty)
		H.catch_dirty_water_illness(30)
		to_chat(H, SPAN_WARNING("The water is brown and stinks. You don't feel any cleaner."))
		return FALSE
	var/warm = warm()
	if (warm)
		H.bodytemperature = max(H.bodytemperature, H.species.body_temperature)
	if (H.is_nude())
		H.set_hygiene(HYGIENE_LEVEL_CLEAN)
		H.adjust_mood(warm ? 15 : 8, "a bath")
		to_chat(H, SPAN_NOTICE(warm ? "You soak in the warm water and come out clean and at ease." : "You scrub yourself in the cool water and come out clean."))
		return TRUE
	to_chat(H, SPAN_NOTICE("You splash about, but you don't get clean with your clothes on."))
	return FALSE

/obj/structure/aqueduct_bath/examine(mob/user, distance = -1)
	. = ..()
	if (!within_reach(src, user, 2))
		return
	if (!has_water())
		to_chat(user, SPAN_NOTICE("It is empty. An aqueduct channel next to it fills it."))
	else
		to_chat(user, SPAN_NOTICE("It is full of [dirty ? "foul, brown" : (warm() ? "warm" : "cool")] water."))

#undef AQUEDUCT_FEED
#undef AQUEDUCT_INTAKE_YIELD
#undef AQUEDUCT_NORIA_YIELD
#undef AQUEDUCT_BATH_FEED
#undef AQUEDUCT_FOUNTAIN_CAPACITY
