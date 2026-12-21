// Decks below the surface of a turf-built vessel as storeys
// (docs/storey-migration.md, "Aircraft carriers").
//
// A vessel's deck under her surface deck (the carrier's hangar deck, a
// freighter's hold) used to lie on the level under the sea. On every map it
// is a storey under her surface deck instead, like a built hull's hold
// (below_deck.dm):
//   - each floor cell is a floor of that storey on the surface cell over it,
//     named for its compartment; each hull or bulkhead cell is a wall piece
//     nobody below walks or sees through;
//   - what stands there (blast doors, the bunker filling point, bomb racks,
//     the hangar's elevator levers) is a fitting of that storey;
//   - the ladder between the two decks is a hatch in the surface deck, on
//     its own tile;
//   - all of it is on her own tiles, so it hops, turns and is saved with her
//     as any other cargo does; removing her takes it away.
//
// Flooding. A deck of turfs keeps its water tile by tile
// (submarine/flooding_controller.dm). A storey deck has no tiles of its own,
// so she keeps one water level per compartment instead (0 to
// SUB_WATER_FLOODED cm), fed by the same numbers: a breached hull piece pours
// SUB_BREACH_INFLOW_BASE cm a second onto each floor next to it (a shored one
// seeps), and a bulkhead that lost its seals or an open blast door passes
// water to the compartment on its other side. A compartment counts as flooded
// at the same depth, so she lists and sinks as she does with a deck of turfs.
// The crew below are told when the water rises and driven up when the
// compartment is full (below_deck.dm). Hull and bulkhead pieces are shored
// with a shoring kit and welded like the turfs they stand for.
// Not carried over: compartment air and deck fires, which are kept per tile.
// ============================================================

// How deep the water stands in a compartment that counts as flooded
// (flooding_controller is_compartment_flooded).
#define VESSEL_LOWER_FLOODED 150
#define VESSEL_LOWER_SHORE_TIME 60
#define VESSEL_LOWER_HULL_WELD_TIME 1200

// Water in each compartment of her storey decks below, in cm: compartment id -> depth.
/datum/vessel/var/list/lower_water = null
// Her hull pieces, bulkhead pieces, blast doors and floor counts below, found once: see lower_storey_parts().
/datum/vessel/var/tmp/list/lower_parts = null

/// Returns TRUE when P is a floor, wall, hatch or ladder of a turf-built vessel's storey deck.
/proc/vessel_storey_piece(atom/P)
	return istype(P, /obj/structure/loft/below_deck/vessel) || istype(P, /obj/structure/loft_stairs/below_deck/hatch/vessel) || istype(P, /obj/structure/loft/upper_deck/vessel) || istype(P, /obj/structure/loft_stairs/upper_ladder/vessel)

/// Returns TRUE when A is part of a storey deck of a turf-built vessel over or under her surface deck, or stands on one.
/proc/vessel_storey_apart(atom/movable/A)
	if (vessel_storey_piece(A))
		return TRUE
	if (istype(A, /obj/effect/loft_ghost))
		var/obj/effect/loft_ghost/G = A
		return vessel_storey_piece(G.piece)
	if (istype(A, /obj/effect/loft_tread))
		var/obj/effect/loft_tread/tread = A
		return tread.walker ? vessel_storey_apart(tread.walker) : FALSE
	if (istype(A, /obj/effect/below_deck_hatch_view))
		var/obj/effect/below_deck_hatch_view/V = A
		return vessel_storey_piece(V.hatch)
	var/storey = storey_of(A)
	if (!storey)
		return FALSE
	return vessel_storey_piece(loft_at(get_turf(A), storey))

// ---- The pieces ----

// A floor of a vessel's deck below. Its compartment is the one the deck turf
// it stands for belongs to.
/obj/structure/loft/below_deck/vessel
	name = "lower deck floor"
	desc = "The steel floor of a ship's deck below the waterline."
	icon = 'icons/obj/ship_storeys.dmi'
	icon_state = "hold_floor"
	wooden = FALSE
	not_disassemblable = TRUE
	crushable = FALSE
	label_text = "Below deck - take the ladder up"
	climb_text = "You climb down the ladder to the deck below."
	leave_text = "You climb the ladder up onto the deck."
	edge_text = "Her hull closes in here. Take the ladder up."
	reach_out_text = "You can't reach the deck above from down here."
	reach_in_text = "You can't reach the deck below from here."
	wet_text = "Seawater washes about your knees. This compartment is flooding: find the breach and shore it."
	var/compartment_id = null

// Her decks below are lit: no shade over them, and no lamp needed.
/obj/structure/loft/below_deck/vessel/below_deck_dark_show()
	return

/obj/structure/loft/below_deck/vessel/set_lit(lit)
	return

// She is built in one piece: nothing of her is taken up with a hammer.
/obj/structure/loft/below_deck/vessel/attackby(obj/item/W, mob/living/human/user)
	return FALSE

// A blast damages her hull and bulkheads (below), never her floors.
/obj/structure/loft/below_deck/vessel/ex_act(severity)
	return

/obj/structure/loft/below_deck/vessel/drops_items_when_gone()
	return FALSE

/obj/structure/loft/below_deck/vessel/craft_turned(datum/craft/C, angle)
	redraw()

/obj/structure/loft/below_deck/vessel/examine(mob/user)
	..()
	var/datum/vessel/V = ship()
	var/depth = (V && compartment_id) ? V.lower_water_depth(compartment_id) : 0
	if (depth >= 1)
		to_chat(user, SPAN_WARNING("Seawater stands [round(depth)] cm deep in this compartment."))

/// Returns the vessel this piece is part of, or null.
/obj/structure/loft/below_deck/vessel/proc/ship()
	return vessel_at(get_turf(src))

/// Draws this piece as it stands: a wall joins the walls of its kind beside it and shows its damage.
/obj/structure/loft/below_deck/vessel/proc/redraw()
	return

/// Returns the directions in which a piece of this one's kind and storey stands next to it, as wall icons count them.
/obj/structure/loft/below_deck/vessel/proc/wall_junction()
	. = 0
	for (var/d in cardinal)
		for (var/obj/structure/loft/below_deck/vessel/P in get_step(src, d))
			if (P.type == type && P.storey == storey)
				. |= d
				break

// Her hull below the waterline. Breached, it lets the sea into the
// compartments beside it until it is shored (a seep) or welded shut.
/obj/structure/loft/below_deck/vessel/hull
	name = "hull"
	desc = "The riveted steel hull of a ship, below the waterline."
	icon = 'icons/turf/wall_masks.dmi'
	icon_state = "sub0"
	blocks = TRUE
	var/hull_integrity = 1000
	var/max_hull_integrity = 1000
	var/breached = FALSE
	// A shoring kit holds the breach to a seep until the next hit.
	var/shored = FALSE

/obj/structure/loft/below_deck/vessel/hull/redraw()
	icon_state = "sub[wall_junction()]"
	overlays.Cut()
	if (breached)
		overlays += image(icon = 'icons/turf/damage_overlays.dmi', icon_state = "damaged1")
		if (!shored)
			overlays += image(icon = 'icons/obj/machines/submarine.dmi', icon_state = "breach_glow")

/obj/structure/loft/below_deck/vessel/hull/examine(mob/user)
	..()
	if (breached)
		to_chat(user, SPAN_WARNING(shored ? "It is breached here and shored: the sea only seeps in. It needs welding." : "It is breached here: the sea is pouring in. Shore it with a shoring kit, then weld it."))

/// Takes damage off the hull here: it breaches when nothing is left, and a hit knocks shoring out.
/obj/structure/loft/below_deck/vessel/hull/proc/apply_breach_damage(damage)
	hull_integrity -= damage
	if (hull_integrity <= 0 && !breached)
		breach_hull()
	else if (breached && shored && damage > 0)
		shoring_fails()

/// Breaches the hull here: the sea pours into the compartments beside it.
/obj/structure/loft/below_deck/vessel/hull/proc/breach_hull()
	if (breached)
		return
	breached = TRUE
	shored = FALSE
	redraw()
	visible_message(SPAN_DANGER("<b>The hull buckles! Seawater erupts through the breach!</b>"))
	playsound(src, 'sound/machines/submarine/hull_breach.ogg', 90, 1)
	var/datum/vessel/V = ship()
	if (V)
		V.crew_message(SPAN_DANGER("A shudder runs through the ship: her hull is breached below the waterline!"))

/// Shores the breach here down to a seep.
/obj/structure/loft/below_deck/vessel/hull/proc/shore_breach()
	if (!breached || shored)
		return
	shored = TRUE
	redraw()
	visible_message(SPAN_NOTICE("Shores and a patch wedge the breach down to a seep."))

/// Knocks the shoring out: the breach pours again.
/obj/structure/loft/below_deck/vessel/hull/proc/shoring_fails()
	if (!shored)
		return
	shored = FALSE
	redraw()
	visible_message(SPAN_DANGER("<b>The shoring gives way! Seawater pours through the breach again!</b>"))
	playsound(src, 'sound/machines/submarine/hull_breach.ogg', 70, 1)

/// Welds the breach here shut, leaving the hull at half its strength.
/obj/structure/loft/below_deck/vessel/hull/proc/repair_breach()
	if (!breached)
		return
	breached = FALSE
	shored = FALSE
	hull_integrity = max_hull_integrity * 0.5
	redraw()
	visible_message(SPAN_NOTICE("The hull breach is sealed."))

/obj/structure/loft/below_deck/vessel/hull/attackby(obj/item/W, mob/living/human/user)
	if (istype(W, /obj/item/weapon/shoring_kit))
		if (!breached)
			to_chat(user, SPAN_NOTICE("The hull is not breached here."))
			return TRUE
		if (shored)
			to_chat(user, SPAN_NOTICE("The breach is already shored. It needs welding."))
			return TRUE
		to_chat(user, SPAN_NOTICE("You wedge shores and a patch against the breach..."))
		if (!do_after(user, VESSEL_LOWER_SHORE_TIME, src) || QDELETED(W) || QDELETED(src) || !breached || shored)
			return TRUE
		qdel(W)
		shore_breach()
		return TRUE
	if (is_tool(W, TOOL_WELDER))
		if (breached)
			to_chat(user, SPAN_NOTICE("You begin welding the hull breach shut..."))
			playsound(loc, 'sound/machines/submarine/gas.ogg', 50, 1)
			if (do_after(user, VESSEL_LOWER_HULL_WELD_TIME, src) && !QDELETED(src))
				repair_breach()
				playsound(loc, 'sound/machines/submarine/gas.ogg', 50, 1)
		else if (hull_integrity < max_hull_integrity)
			to_chat(user, SPAN_NOTICE("You begin welding cracks in the hull..."))
			playsound(loc, 'sound/machines/submarine/gas.ogg', 50, 1)
			if (do_after(user, VESSEL_LOWER_HULL_WELD_TIME, src) && !QDELETED(src) && !breached)
				hull_integrity = min(max_hull_integrity, hull_integrity + round(max_hull_integrity * 0.5))
				to_chat(user, SPAN_NOTICE("You repair the hull. Integrity: [hull_integrity]/[max_hull_integrity]"))
				playsound(loc, 'sound/machines/submarine/gas.ogg', 50, 1)
		else
			to_chat(user, SPAN_NOTICE("The hull is in good condition."))
		return TRUE
	return FALSE

/obj/structure/loft/below_deck/vessel/hull/ex_act(severity)
	switch (severity)
		if (1)
			apply_breach_damage(600)
		if (2)
			apply_breach_damage(300)
		if (3)
			apply_breach_damage(100)

/obj/structure/loft/below_deck/vessel/hull/bullet_act(obj/item/projectile/Proj)
	apply_breach_damage(min(Proj.get_structure_damage(), 100))

// A bulkhead between two of her compartments. It holds water back until its
// seals are damaged.
/obj/structure/loft/below_deck/vessel/bulkhead
	name = "bulkhead"
	desc = "A watertight steel bulkhead between two of the ship's compartments."
	icon = 'icons/turf/wall_masks.dmi'
	icon_state = "sub0"
	blocks = TRUE
	var/strength = 200
	var/max_strength = 200
	var/watertight = TRUE

/obj/structure/loft/below_deck/vessel/bulkhead/redraw()
	var/junction = wall_junction()
	icon_state = "sub[junction]"
	overlays.Cut()
	var/image/line = image(icon = 'icons/turf/wall_masks.dmi', icon_state = "wall_line_ov[junction]")
	line.color = "#007F00"
	overlays += line
	if (strength <= 0)
		overlays += image(icon = 'icons/turf/damage_overlays.dmi', icon_state = "damaged1")

/obj/structure/loft/below_deck/vessel/bulkhead/examine(mob/user)
	..()
	if (!watertight)
		to_chat(user, SPAN_WARNING(strength > 0 ? "Its seals have buckled: it no longer holds water back. Wedge them shut with a shoring kit, or weld them." : "It has crumpled: it no longer holds water back. It needs welding."))

/// Damages the bulkhead: below half its strength its seals go, and it lets water through.
/obj/structure/loft/below_deck/vessel/bulkhead/proc/take_bulkhead_damage(damage)
	strength -= damage
	if (strength <= 0)
		watertight = FALSE
		redraw()
		visible_message(SPAN_WARNING("The bulkhead crumples! It no longer holds back water."))
	else if (strength < max_strength * 0.5)
		watertight = FALSE
		visible_message(SPAN_WARNING("The bulkhead buckles under pressure! Seals are compromised."))

/// Wedges buckled seals shut without mending the steel.
/obj/structure/loft/below_deck/vessel/bulkhead/proc/shore_seals()
	if (watertight || strength <= 0)
		return
	watertight = TRUE
	visible_message(SPAN_NOTICE("Wedges force the bulkhead seals back into place. It holds water again."))

/obj/structure/loft/below_deck/vessel/bulkhead/attackby(obj/item/W, mob/living/human/user)
	if (istype(W, /obj/item/weapon/shoring_kit))
		if (watertight)
			to_chat(user, SPAN_NOTICE("The bulkhead seals are holding."))
			return TRUE
		if (strength <= 0)
			to_chat(user, SPAN_WARNING("The bulkhead has crumpled. Shoring will not hold it; it needs welding."))
			return TRUE
		to_chat(user, SPAN_NOTICE("You wedge the bulkhead seals shut..."))
		if (!do_after(user, VESSEL_LOWER_SHORE_TIME, src) || QDELETED(W) || QDELETED(src) || watertight || strength <= 0)
			return TRUE
		qdel(W)
		shore_seals()
		return TRUE
	if (is_tool(W, TOOL_WELDER))
		if (strength >= max_strength && watertight)
			to_chat(user, SPAN_NOTICE("\The [src] is already in good condition."))
			return TRUE
		if (!watertight)
			to_chat(user, SPAN_NOTICE("You begin welding the bulkhead seals back into place..."))
			playsound(loc, 'sound/machines/submarine/gas.ogg', 50, 1)
			if (do_after(user, 80, src) && !QDELETED(src))
				watertight = TRUE
				strength = min(max_strength, max(strength, 0) + 60)
				redraw()
				to_chat(user, SPAN_NOTICE("The bulkhead seals are restored. It holds water again."))
				playsound(loc, 'sound/machines/submarine/gas.ogg', 50, 1)
		else
			to_chat(user, SPAN_NOTICE("You begin welding cracks in the bulkhead..."))
			playsound(loc, 'sound/machines/submarine/gas.ogg', 50, 1)
			if (do_after(user, 40, src) && !QDELETED(src))
				strength = min(max_strength, strength + 30)
				to_chat(user, SPAN_NOTICE("You repair some structural damage on the bulkhead."))
		return TRUE
	return FALSE

/obj/structure/loft/below_deck/vessel/bulkhead/ex_act(severity)
	switch (severity)
		if (1)
			take_bulkhead_damage(150)
		if (2)
			take_bulkhead_damage(75)
		if (3)
			take_bulkhead_damage(25)

/obj/structure/loft/below_deck/vessel/bulkhead/bullet_act(obj/item/projectile/Proj)
	take_bulkhead_damage(min(Proj.get_structure_damage(), 50))

// The hatch in her surface deck with the ladder down to the deck below, on
// its own tile. Planes taxi over it.
/obj/structure/loft_stairs/below_deck/hatch/vessel
	name = "deck hatch"
	desc = "A hatch in the deck with a ladder straight down to the deck below. Stand on it and click it to climb down or up."
	not_disassemblable = TRUE
	crushable = FALSE

/obj/structure/loft_stairs/below_deck/hatch/vessel/attackby(obj/item/W, mob/living/human/user)
	return FALSE

/obj/structure/loft_stairs/below_deck/hatch/vessel/ex_act(severity)
	return

// Nobody bails a ship this size with a bucket: the breach is shored and welded.
/obj/structure/loft_stairs/below_deck/hatch/vessel/climb_refusal(mob/living/human/H)
	if (below_deck_flood_share(top_turf(), storey) >= 1)
		return "The compartment below is flooded to the deckhead. There is no going down there."
	return null

// The island's floors are part of the ship too: a blast leaves them standing.
/obj/structure/loft/upper_deck/vessel/ex_act(severity)
	return

// ---- Laying and clearing ----

/// Returns the vessel floor piece (not a wall) of storey on T, or null.
/proc/vessel_lower_floor_at(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/loft/below_deck/vessel/F in T)
		if (!QDELETED(F) && !F.blocks && F.storey == storey)
			return F
	return null

/// Returns this vessel's first deck below laid as a storey, or null.
/datum/vessel/proc/lower_storey_level()
	for (var/datum/vessel_level/L in levels)
		if (L.storey < 0)
			return L
	return null

/// Lays the floors, hull, bulkheads, fittings and hatches of storey deck L (below her surface deck) on her surface cells.
/datum/vessel/proc/lay_lower_storey_deck(datum/vessel_level/L)
	var/list/walls = list()
	for (var/v = 0, v < beam, v++)
		for (var/u = 0, u < length, u++)
			var/list/spec = L.spec_at(u, v)
			if (!spec)
				continue
			var/turf/G = cell_turf(L, u, v, ox, oy, dir)
			if (!G)
				continue
			var/turf/look = spec["turf"]
			var/obj/structure/loft/below_deck/vessel/P
			if (ispath(look, /turf/wall/sub_bulkhead))
				P = new /obj/structure/loft/below_deck/vessel/bulkhead(G)
			else if (ispath(look, /turf/wall))
				P = new /obj/structure/loft/below_deck/vessel/hull(G)
			else
				P = new /obj/structure/loft/below_deck/vessel(G)
				if (ispath(look, /turf/floor/sub_deck))
					var/turf/floor/sub_deck/deck = look
					P.compartment_id = initial(deck.compartment_id)
			P.storey = L.storey
			P.hide_level = storey_hide_level(L.storey)
			P.invisibility = P.hide_level
			if (look)
				P.name = initial(look.name)
				if (initial(look.desc))
					P.desc = initial(look.desc)
			if (P.blocks)
				walls += P
			for (var/path in spec["spawn"])
				if (ispath(path, /obj/structure/multiz/ladder))
					// The foot of the ladder from the deck above: one hatch in that deck.
					for (var/obj/structure/multiz/M in G) // any storey: a hull or vehicle carries its whole tile
						qdel(M)
					var/obj/structure/loft_stairs/below_deck/hatch/vessel/down = new(G)
					down.storey = L.storey
					down.from_storey = L.storey + 1
					if (down.from_storey < 0)
						down.storey_fitting_put(down.from_storey)
					down.hatch_view_show()
					continue
				var/obj/O = new path(G)
				O.storey_fitting_put(L.storey)
	for (var/obj/structure/loft/below_deck/vessel/P in walls)
		P.redraw()
	lower_parts = null

// scrap: her fixed fittings down there (blast doors, levers, racks) go with
// the deck instead, as a sinking ship's do.
/// Brings everyone and everything on storey deck L (below her surface deck) up onto her surface deck. Returns how many came up.
/datum/vessel/proc/empty_lower_storey_deck(datum/vessel_level/L, scrap = FALSE)
	. = 0
	for (var/v = 0, v < beam, v++)
		for (var/u = 0, u < length, u++)
			if (!L.spec_at(u, v))
				continue
			var/turf/G = cell_turf(L, u, v, ox, oy, dir)
			if (!G || !(locate(/obj/structure/loft/below_deck/vessel) in G))
				continue
			for (var/atom/movable/M in G) // any storey: the storey is checked below
				if (M.loc != G || QDELETED(M) || vessel_storey_piece(M) || storey_of(M) != L.storey)
					continue
				if (ishuman(M))
					var/mob/living/human/H = M
					H.loft_leave(null, "moved")
					.++
				else if (istype(M, /obj/item))
					var/obj/item/I = M
					I.loft_item_lift()
					.++
				else if (istype(M, /obj/structure) || istype(M, /obj/machinery))
					var/obj/O = M
					var/obj/structure/S = istype(M, /obj/structure) ? M : null
					if (scrap && S && (S.anchored || S.not_movable))
						qdel(S)
						continue
					O.storey_fitting_put(0)
					.++

/// Takes the floors, walls and hatches of storey deck L (below her surface deck) off her surface cells, bringing up what stood on it.
/datum/vessel/proc/clear_lower_storey_deck(datum/vessel_level/L)
	empty_lower_storey_deck(L, TRUE)
	for (var/v = 0, v < beam, v++)
		for (var/u = 0, u < length, u++)
			if (!L.spec_at(u, v))
				continue
			var/turf/G = cell_turf(L, u, v, ox, oy, dir)
			if (!G)
				continue
			for (var/obj/structure/loft_stairs/below_deck/hatch/vessel/down in G) // any storey: the storey is checked below
				if (down.storey == L.storey)
					qdel(down)
			for (var/obj/structure/loft/below_deck/vessel/P in G)
				if (P.storey == L.storey)
					qdel(P)
	lower_parts = null
	lower_water = null

// A slipway ship sails as a hull of objects (slipway_hull.dm), and the deck
// below her becomes that hull's hold where it lies: its floors become hold
// floors with everyone and everything on them, its hatches a built hull's deck
// hatches, and its hull and bulkheads go - a built hull's own sides, and the
// unfloored tiles between her compartments, stand in for them.
/// Turns storey deck L (below her surface deck) into the hold of a built hull in place and takes it off her levels. Returns the tiles of the hold floor.
/datum/vessel/proc/lower_storey_to_hold(datum/vessel_level/L)
	. = list()
	var/list/hatches = list()
	for (var/v = 0, v < beam, v++)
		for (var/u = 0, u < length, u++)
			if (!L.spec_at(u, v))
				continue
			var/turf/G = cell_turf(L, u, v, ox, oy, dir)
			if (!G)
				continue
			for (var/obj/structure/loft_stairs/below_deck/hatch/vessel/down in G) // any storey: the storey is checked below
				if (down.storey == L.storey)
					hatches += G
					qdel(down)
			for (var/obj/structure/loft/below_deck/vessel/P in G)
				if (P.storey != L.storey || QDELETED(P))
					continue
				if (P.blocks)
					qdel(P)
					continue
				var/list/standing = list()
				for (var/mob/living/human/H in G) // any storey: the loop checks loft_floor itself
					if (H.loft_floor == P)
						standing += H
				var/obj/structure/loft/below_deck/hold/F = new(G)
				F.storey = L.storey
				F.hide_level = storey_hide_level(L.storey)
				F.invisibility = F.hide_level
				qdel(P)
				for (var/mob/living/human/H in standing)
					H.loft_wake_on(L.storey)
				. += G
	for (var/turf/G in hatches)
		below_deck_hatch_fit(G)
	levels -= L
	lower_parts = null
	lower_water = null

// ---- Flooding ----

// Her hull pieces, bulkhead pieces and blast doors below, and how many floor
// tiles each compartment has, found by one walk over her cells and kept until
// her decks below are laid or cleared again. The pieces ride with her, so the
// lists stay good across hops and turns.
/// Returns the parts of this vessel's storey decks below that flooding works on: "hull", "bulkhead" and "doors" lists and "count" (compartment id -> floor tiles).
/datum/vessel/proc/lower_storey_parts()
	if (lower_parts)
		return lower_parts
	var/list/hull = list()
	var/list/bulkheads = list()
	var/list/doors = list()
	var/list/count = list()
	for (var/datum/vessel_level/L in levels)
		if (L.storey >= 0)
			continue
		for (var/v = 0, v < beam, v++)
			for (var/u = 0, u < length, u++)
				if (!L.spec_at(u, v))
					continue
				var/turf/G = cell_turf(L, u, v, ox, oy, dir)
				if (!G)
					continue
				for (var/obj/structure/S in G) // any storey: a hull or vehicle carries its whole tile
					if (istype(S, /obj/structure/loft/below_deck/vessel))
						var/obj/structure/loft/below_deck/vessel/P = S
						if (P.storey != L.storey)
							continue
						if (istype(P, /obj/structure/loft/below_deck/vessel/hull))
							hull += P
						else if (istype(P, /obj/structure/loft/below_deck/vessel/bulkhead))
							bulkheads += P
						else if (P.compartment_id)
							count[P.compartment_id] += 1
					else if (istype(S, /obj/structure/simple_door/blast) && S.storey_fitting == L.storey)
						doors += S
	lower_parts = list("hull" = hull, "bulkhead" = bulkheads, "doors" = doors, "count" = count)
	return lower_parts

/// Returns the compartment ids of this vessel's storey decks below.
/datum/vessel/proc/lower_compartments()
	. = list()
	if (!placed || !lower_storey_level())
		return
	var/list/count = lower_storey_parts()["count"]
	for (var/cid in count)
		. += cid

/// Returns how deep the water stands in compartment cid of her storey decks below, in cm.
/datum/vessel/proc/lower_water_depth(cid)
	return (lower_water && lower_water[cid]) || 0

/// Returns TRUE when compartment cid of her storey decks below is flooded.
/datum/vessel/proc/lower_compartment_flooded(cid)
	return lower_water_depth(cid) >= VESSEL_LOWER_FLOODED

/// Adds amount cm of water (negative: pumps it out) to compartment cid of her storey decks below. Returns the new depth.
/datum/vessel/proc/lower_add_water(cid, amount)
	if (!cid)
		return 0
	if (!lower_water)
		lower_water = list()
	lower_water[cid] = clamp(lower_water_depth(cid) + amount, 0, SUB_WATER_FLOODED)
	return lower_water[cid]

/// Adds to gain what leaks each second across the bulkhead or open door at tile at on storey, by the depth on either side.
/datum/vessel/proc/lower_leak_across(turf/at, storey, share, cap, list/gain)
	for (var/d in cardinal)
		var/obj/structure/loft/below_deck/vessel/from = vessel_lower_floor_at(get_step(at, d), storey)
		if (!from || !from.compartment_id)
			continue
		var/depth = lower_water_depth(from.compartment_id)
		if (depth <= 10)
			continue
		var/obj/structure/loft/below_deck/vessel/into = vessel_lower_floor_at(get_step(at, turn(d, 180)), storey)
		if (into && into.compartment_id && into.compartment_id != from.compartment_id)
			gain[into.compartment_id] += min(depth * share, cap)

// Once a second, from damage_tick(): the sea comes in through her breaches
// and spreads through open doors and failed bulkheads.
/// Runs one second of flooding on this vessel's storey decks below.
/datum/vessel/proc/lower_flood_tick()
	if (!lower_storey_level())
		return
	var/list/parts = lower_storey_parts()
	var/list/count = parts["count"]
	var/list/gain = list()
	for (var/obj/structure/loft/below_deck/vessel/hull/H in parts["hull"])
		if (QDELETED(H) || !H.breached)
			continue
		var/rate = H.shored ? SUB_SHORED_INFLOW : SUB_BREACH_INFLOW_BASE
		for (var/turf/T in range(1, H))
			var/obj/structure/loft/below_deck/vessel/F = vessel_lower_floor_at(T, H.storey)
			if (F && F.compartment_id)
				gain[F.compartment_id] += rate
	if (!gain.len && !length(lower_water))
		return
	for (var/obj/structure/loft/below_deck/vessel/bulkhead/B in parts["bulkhead"])
		if (QDELETED(B) || B.watertight)
			continue
		// Buckled seals leak; a crumpled bulkhead passes water faster.
		var/crumpled = B.strength <= 0
		lower_leak_across(get_turf(B), B.storey, crumpled ? 0.25 : 0.1, crumpled ? 8 : 3, gain)
	for (var/obj/structure/simple_door/blast/D in parts["doors"])
		if (QDELETED(D) || !D.state || !D.storey_fitting)
			continue
		lower_leak_across(get_turf(D), D.storey_fitting, 0.1, 3, gain)
	// What pours onto some of a compartment's tiles spreads over all of them.
	for (var/cid in gain)
		lower_add_water(cid, gain[cid] / max(1, count[cid]))

/// Returns how full of water storey (below her surface deck) is at T on a turf-built vessel, from 0 to 1, or null when T is no such place (below_deck_flood_share).
/proc/vessel_lower_flood_share(turf/T, storey)
	if (isnull(storey) || storey >= 0)
		return null
	var/obj/structure/loft/below_deck/vessel/F = locate() in T
	if (!F)
		return null
	F = vessel_lower_floor_at(T, storey)
	var/datum/vessel/V = F ? F.ship() : null
	if (!V || !F.compartment_id)
		return 0
	return clamp(V.lower_water_depth(F.compartment_id) / VESSEL_LOWER_FLOODED, 0, 1)

#undef VESSEL_LOWER_FLOODED
#undef VESSEL_LOWER_SHORE_TIME
#undef VESSEL_LOWER_HULL_WELD_TIME
