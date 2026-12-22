// ============================================================
// Station decks (orbital stations, stage C)
// ------------------------------------------------------------
// The orbit map is one level, so a station or spacecraft grows up and down
// as storeys (multiz/loft_storeys.dm): a module on a deck is habitat floor
// and hull pieces of its storey, with its core, hatches and furniture as
// fittings of that storey (multiz/storey_sea_habitats.dm builds them).
//
// A deck module always stands right over (or under) a module on the deck
// next to it toward the main deck, the one built of turfs. So every deck
// lies within the main deck's footprint: nobody on a deck stands over open
// space, and a spacecraft carries her decks as she moves. Airlocks and moon
// pools are main-deck modules only.
//
// A node is a habitat module with a deck hatch on the floor tile south-east
// of its core. Two nodes at the same spot on neighbouring decks form a
// shaft: people climb through it, and while both deck hatches are open the
// two modules share their air like modules behind an open side hatch. An
// open deck hatch with no node beyond it is a breach.
//
// A new deck: use a node module kit on an open deck hatch. The node unfolds
// on the storey above or below at the same spot. More modules join a deck
// from a kit unfolded up there, docked beside a module of that deck. Power
// crosses decks with cable risers (cable_risers.dm).
//
// Nothing here stores world.time or a cross-storey reference: partners are
// found from positions and storeys each time.
// ============================================================

#define ORBIT_DECK_CLIMB_DELAY 10

/obj/item/habitat_kit/node
	name = "node module kit"
	desc = "A folded node module with a deck hatch in its floor. In orbit, use it on a node's open deck hatch to build a new deck above or below the station."
	kind = "node"
	core_type = /obj/structure/habitat_core/node

/obj/structure/habitat_core/node
	name = "node core"
	desc = "The air hub of a node module, with a deck hatch in the floor beside it."
	kind = "node"

// ---------------------------------------------------------------- hatch

/obj/structure/deck_hatch
	name = "deck hatch"
	desc = "A round pressure hatch in the floor and ceiling of a node module, with rungs through it to the next deck."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderdown"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	layer = 2.4
	var/open = FALSE

/obj/structure/deck_hatch/ex_act(severity)
	return

/// Returns the deck module node this hatch belongs to, or null.
/obj/structure/deck_hatch/proc/core()
	var/turf/T = locate(x - 1, y + 1, z)
	if (!T)
		return null
	for (var/obj/structure/habitat_core/node/N in T) // any storey: the storey is checked below
		if (!QDELETED(N) && N.storey_fitting == storey_fitting)
			return N
	return null

// The deck hatch of the node at the same spot on the deck in direction
// ("up" or "down"), or null.
/// Returns the hatch on the deck above or below in direction, or null.
/obj/structure/deck_hatch/proc/partner(direction)
	if (!isturf(loc))
		return null
	var/beyond = storey_fitting + (direction == "up" ? 1 : -1)
	for (var/obj/structure/deck_hatch/H in loc) // any storey: the storey is checked below
		if (H != src && !QDELETED(H) && H.storey_fitting == beyond && H.core())
			return H
	return null

/// Returns a map of directions to the linked hatches above and below.
/obj/structure/deck_hatch/proc/partners()
	var/list/found = list()
	for (var/direction in list("up", "down"))
		var/obj/structure/deck_hatch/H = partner(direction)
		if (H)
			found[direction] = H
	return found

/obj/structure/deck_hatch/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It is [open ? "open" : "shut"]."))
	var/list/found = partners()
	if (!found.len)
		to_chat(user, SPAN_WARNING("No deck lies beyond it. Use a node module kit on it, open, to build one."))
	else
		to_chat(user, SPAN_NOTICE("It leads [jointext(found, " and ")]."))

/obj/structure/deck_hatch/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.client || user.restrained())
		return
	var/list/options = list(open ? "Shut" : "Open")
	var/list/found = partners()
	if (open)
		for (var/direction in found)
			var/obj/structure/deck_hatch/H = found[direction]
			if (H.open)
				options += "Climb [direction]"
	options += "Cancel"
	var/choice = WWinput(user, "The deck hatch is [open ? "open" : "shut"].", "Deck hatch", "Cancel", options)
	if (!choice || choice == "Cancel" || !in_range(src, user))
		return
	if (choice == "Open" || choice == "Shut")
		open = (choice == "Open")
		icon_state = open ? "ladderup" : "ladderdown"
		user.visible_message(SPAN_NOTICE("[user] [open ? "opens" : "shuts"] \the [src]."))
		return
	climb(user, choice == "Climb up" ? "up" : "down")

// Moves user through the shaft. Returns null or a reason.
/// Has user climb up or down through the hatch in direction. Returns a message when it fails.
/obj/structure/deck_hatch/proc/climb(mob/living/human/user, direction)
	var/obj/structure/deck_hatch/H = partner(direction)
	if (!open || !H || !H.open)
		return "The hatches must be open on both decks."
	user.visible_message(SPAN_NOTICE("[user] starts to climb [direction] through \the [src]."))
	if (!do_after(user, ORBIT_DECK_CLIMB_DELAY, src))
		return null
	H = partner(direction)
	if (!open || !H || !H.open)
		return "The hatches must be open on both decks."
	if (!user.orbit_deck_move(H.storey_fitting, get_turf(H), TRUE))
		return "Someone is in the way on the other deck."
	playsound(get_turf(H), 'sound/effects/ladder.ogg', 50, TRUE, -1)
	return null

/obj/structure/deck_hatch/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/habitat_kit/node))
		orbit_build_deck(src, W, user)
		return
	return ..()

// ---------------------------------------------------------------- node air

/// Returns the deck hatch belonging to this node, or null.
/obj/structure/habitat_core/node/proc/deck_hatch()
	var/turf/T = locate(x + 1, y - 1, z)
	if (!T)
		return null
	for (var/obj/structure/deck_hatch/H in T) // any storey: the storey is checked below
		if (!QDELETED(H) && H.storey_fitting == storey_fitting)
			return H
	return null

// Nodes on other decks behind open deck hatches on both sides.
/// Returns the nodes on other decks joined to this one through open deck hatches.
/obj/structure/habitat_core/node/proc/deck_neighbours()
	var/list/found = list()
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (!H || !H.open)
		return found
	for (var/direction in list("up", "down"))
		var/obj/structure/deck_hatch/P = H.partner(direction)
		if (P && P.open)
			found += P.core()
	return found

/obj/structure/habitat_core/node/open_neighbours()
	return ..() + deck_neighbours()

// An open deck hatch with no node beyond it opens the module to space.
/obj/structure/habitat_core/node/breaches()
	. = ..()
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (H && H.open && !length(H.partners()))
		.++

/obj/structure/habitat_core/node/fold_refusal(mob/user)
	. = ..()
	if (.)
		return
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (H && H.open)
		return "Shut the deck hatch first."
	if (H && length(H.partners()))
		return "A deck is joined through this node. Fold the node on that deck first."

/obj/structure/habitat_core/node/fold(mob/user)
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (H)
		qdel(H)
	return ..()

/// Places a deck hatch beside the habitat node N, on its storey, if none is there.
/proc/orbit_place_deck_hatch(obj/structure/habitat_core/node/N)
	var/turf/T = locate(N.x + 1, N.y - 1, N.z)
	if (!T || N.deck_hatch())
		return
	var/obj/structure/deck_hatch/H = new(T)
	if (N.storey_fitting)
		H.storey_fitting_put(N.storey_fitting)


// ---------------------------------------------------------------- deck pieces

/obj/structure/loft/habitat/orbit
	desc = "The grated floor of a sealed module on an upper or lower deck."
	label_text = "On a deck of the station"
	climb_text = "You climb through to the deck."
	leave_text = "You climb down through the hatch."
	edge_text = "The hull of the module is in the way."

/obj/structure/loft/wall/habitat/orbit
	desc = "Insulated, airtight panels of a module on an upper or lower deck."

// ---------------------------------------------------------------- moving

// Onto storey at turf T: the main deck when storey is 0, or the floor of a
// deck module there. Grabs are let go; with carry (a hatch shaft), what they
// pull comes along, as up a ladder.
/// Moves this human onto storey at T, bringing what they pull when carry is set. Returns TRUE when they moved.
/mob/living/human/proc/orbit_deck_move(storey, turf/T, carry = FALSE)
	if (!T)
		return FALSE
	// Up or down a hatch shaft, what they pull comes along as up a ladder (loft_carry_candidate).
	var/atom/movable/load = null
	var/obj/structure/loft/L = null
	if (storey)
		L = loft_walkable(T, src, storey)
		if (!L)
			return FALSE
	if (carry)
		load = loft_carry_candidate(null, TRUE)
	if (!storey)
		if (loft_floor)
			loft_leave(T, "moved")
		if (loc != T)
			forceMove(T)
	else
		if (loc != T)
			if (loft_floor)
				loft_leave(null, "moved")
			forceMove(T)
		loft_board(L)
	if (load)
		loft_carry_along(load, T, L)
	return TRUE

// ---------------------------------------------------------------- deck modules

// The core of the module at centre on storey, or null.
/// Returns the habitat core on turf centre on storey, or null.
/proc/orbit_deck_core_on(turf/centre, storey)
	if (!centre)
		return null
	for (var/obj/structure/habitat_core/C in centre) // any storey: the storey is checked below
		if (!QDELETED(C) && C.storey_fitting == storey)
			return C
	return null

// The storey a deck module on storey rests on: the next one toward the main deck.
/// Returns the storey one step from storey toward the main deck.
/proc/orbit_deck_toward_main(storey)
	return storey > 0 ? storey - 1 : storey + 1

// Null when a module of kind can unfold around centre on deck storey,
// otherwise why not. It must stand right over (or under) a module of the
// deck toward the main deck, and every tile of its storey must be clear but
// for the shared hull of a module beside it.
/// Returns text saying why a deck module of kind cannot unfold around centre on storey for user, or null when it can.
// assume_support: what it stands on is still to be built (a spacecraft plan).
/proc/orbit_deck_refusal_at(turf/centre, storey, kind, mob/user, assume_support = FALSE)
	if (!centre || !storey)
		return "There is no room for a module there."
	if (storey > ORBIT_DECKS_UP)
		return "There can be at most [ORBIT_DECKS_UP] decks above the main deck."
	if (storey < -ORBIT_DECKS_DOWN)
		return "There can be at most [ORBIT_DECKS_DOWN] decks below the main deck."
	if (kind == "airlock" || kind == "moon pool")
		return "Airlocks belong on the main deck, where they open to space."
	if (!orbit_clear_of_seams(centre, HABITAT_MODULE_RADIUS))
		return "The module would cross the edge of this stretch of space."
	if (orbit_deck_core_on(centre, storey))
		return "A module already stands here."
	if (!assume_support && !orbit_deck_core_on(centre, orbit_deck_toward_main(storey)))
		return "A deck module must stand right [storey > 0 ? "over" : "under"] a module of the deck [storey > 0 ? "below" : "above"] it."
	var/r = HABITAT_MODULE_RADIUS
	for (var/turf/T in block(locate(centre.x - r, centre.y - r, centre.z), locate(centre.x + r, centre.y + r, centre.z)))
		var/on_ring = abs(T.x - centre.x) == r || abs(T.y - centre.y) == r
		if (on_ring && habitat_storey_shared_hull(T, storey))
			continue
		if (loft_at(T, storey))
			return "Something is in the way at [T.x],[T.y]."
		for (var/atom/movable/A in T) // any storey: the storey is checked below
			if (A == user || storey_of(A) != storey || istype(A, /obj/structure/loft))
				continue
			if (A.density || istype(A, /obj/structure) || isliving(A))
				return "Something is in the way at [T.x],[T.y]."
	return null

// Unfolds a module of kind around centre on deck storey. Returns the core.
/// Builds a deck module of kind around centre on storey. Returns the core.
/proc/orbit_deck_unfold(turf/centre, storey, kind, core_type = /obj/structure/habitat_core, furnish = TRUE, mob/builder)
	var/obj/structure/habitat_core/C = habitat_storey_unfold(centre, storey, kind, core_type, SOUTH, furnish, builder, /obj/structure/loft/habitat/orbit, /obj/structure/loft/wall/habitat/orbit)
	if (istype(C, /obj/structure/habitat_core/node))
		orbit_place_deck_hatch(C)
	return C

// Where a kit unfolded by someone on deck storey at T goes: docked beside the
// nearest module of that deck, or centred on T.
/// Returns where a deck module unfolded at T on storey goes.
/proc/orbit_deck_site(turf/T, storey)
	return habitat_storey_site(T, storey)

/// Unfolds kit K around user on the deck they stand on. Returns the core, or null.
/proc/orbit_deck_kit_unfold(obj/item/habitat_kit/K, mob/living/human/user)
	var/storey = storey_of(user)
	var/turf/centre = orbit_deck_site(get_turf(user), storey)
	var/why = orbit_deck_refusal_at(centre, storey, K.kind, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	to_chat(user, SPAN_NOTICE("You start unfolding \the [K]..."))
	if (!do_after(user, 100, user))
		return null
	if (QDELETED(K) || K.loc != user || storey_of(user) != storey)
		return null
	centre = orbit_deck_site(get_turf(user), storey)
	why = orbit_deck_refusal_at(centre, storey, K.kind, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	var/obj/structure/habitat_core/C = orbit_deck_unfold(centre, storey, K.kind, K.core_type, !K.packed, user)
	if (!C)
		return null
	habitat_kit_unpack(K, C)
	log_game("Habitat: [key_name(user)] unfolded a [K.kind] module at [C.x],[C.y],[C.z] deck [storey].")
	user.visible_message(SPAN_NOTICE("[user] unfolds \a [K.kind] module."))
	qdel(K)
	return C

// ---------------------------------------------------------------- folding

// The module on the next deck out from this one at the same spot, or null:
// it rests on this one.
/// Returns the module resting on this one from the next deck out, or null.
/obj/structure/habitat_core/proc/deck_module_resting()
	if (!orbit_world())
		return null
	var/turf/T = get_turf(src)
	if (storey_fitting)
		return orbit_deck_core_on(T, storey_fitting + (storey_fitting > 0 ? 1 : -1))
	return orbit_deck_core_on(T, 1) || orbit_deck_core_on(T, -1)

// A module on a deck folds back into its kit, with its furniture and
// machines packed inside, dropped at the feet of whoever folds it.
/// Folds this deck module back into a module kit holding its fittings. Returns the kit.
/obj/structure/habitat_core/proc/deck_fold(mob/living/human/user)
	var/storey = storey_fitting
	var/turf/centre = get_turf(src)
	var/path = /obj/item/habitat_kit
	for (var/kit_type in typesof(/obj/item/habitat_kit))
		var/obj/item/habitat_kit/K = kit_type
		if (initial(K.kind) == kind && initial(K.core_type) == type)
			path = kit_type
			break
	var/obj/item/habitat_kit/kit = new path(null)
	kit.kind = kind
	kit.core_type = type
	kit.packed = TRUE
	var/r = HABITAT_MODULE_RADIUS
	var/list/tiles = block(locate(centre.x - r, centre.y - r, centre.z), locate(centre.x + r, centre.y + r, centre.z))
	for (var/turf/T in interior())
		for (var/obj/O in T) // any storey: the storey is checked below
			if (O == src || istype(O, /obj/structure/loft) || istype(O, /obj/effect) || storey_of(O) != storey)
				continue
			if (istype(O, /obj/structure) || istype(O, /obj/machinery))
				O.storey_fitting_put(0)
				O.forceMove(kit)
	// The user steps down (or up) to the deck it rested on.
	var/toward = orbit_deck_toward_main(storey)
	if (user && storey_of(user) == storey && (get_turf(user) in tiles))
		user.orbit_deck_move(toward, get_turf(user))
	for (var/turf/T in tiles)
		var/on_ring = abs(T.x - centre.x) == r || abs(T.y - centre.y) == r
		for (var/obj/structure/loft/habitat/P in T)
			if (P.storey != storey || QDELETED(P))
				continue
			// A neighbour on this deck keeps the wall they share, sealed.
			if (on_ring && (neighbour_through(T) || orbit_other_ring_core(T, src)))
				continue
			qdel(P)
		for (var/obj/structure/simple_door/habitat_hatch/H in T) // any storey: the storey is checked below
			if (H.storey_fitting == storey && !QDELETED(H))
				if (on_ring && (neighbour_through(T) || orbit_other_ring_core(T, src)))
					habitat_storey_hatch_sealed(T, storey)
				qdel(H)
	kit.forceMove(user ? get_turf(user) : centre)
	if (user && storey_of(user))
		kit.loft_item_put_up(storey_of(user))
	log_game("Orbit deck: [user ? key_name(user) : "nobody"] folded a [kind] module at [centre.x],[centre.y],[centre.z] deck [storey].")
	qdel(src)
	return kit

// A module going any other way than folding (blown apart, deleted) leaves the
// module on the next deck out with nothing under it. Next tick, unless a new
// one stands there, that module breaks loose and folds shut into its kit on
// the main deck, and whoever was on its deck drops to the main deck. A module
// further out then loses its support in turn.
/// Hook from Destroy: checks next tick whether the deck module resting on this one still stands on anything.
/obj/structure/habitat_core/proc/deck_support_lost()
	if (!orbit_world())
		return
	var/turf/T = get_turf(src)
	if (!T)
		return
	var/obj/structure/habitat_core/resting = deck_module_resting()
	if (resting && !QDELETED(resting))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(orbit_deck_support_check), T, storey_of(resting)), 1)

/// Folds the deck module at turf centre on storey into its kit on the main deck when nothing stands under it any more.
/proc/orbit_deck_support_check(turf/centre, storey)
	if (!centre || !storey)
		return
	var/obj/structure/habitat_core/C = orbit_deck_core_on(centre, storey)
	if (!C || orbit_deck_core_on(centre, orbit_deck_toward_main(storey)))
		return
	var/r = HABITAT_MODULE_RADIUS
	for (var/turf/T in block(locate(centre.x - r, centre.y - r, centre.z), locate(centre.x + r, centre.y + r, centre.z)))
		for (var/mob/living/human/M in T) // any storey: the storey is checked below
			if (storey_of(M) == storey)
				M.orbit_deck_move(0, T)
	centre.visible_message(SPAN_DANGER("\The [C.kind] module on the deck [storey > 0 ? "above" : "below"] breaks loose and folds shut."))
	var/obj/item/habitat_kit/K = C.deck_fold(null)
	if (K && !QDELETED(K))
		K.loft_item_lift()

// Where a deck module's hatch onto a neighbour came out, that neighbour's
// wall closes the gap.
/// Puts a habitat hull wall piece of storey on T where a hatch stood.
/proc/habitat_storey_hatch_sealed(turf/T, storey)
	for (var/obj/structure/loft/habitat/F in T)
		if (F.storey == storey && !istype(F, /obj/structure/loft/wall))
			qdel(F)
	var/obj/structure/loft/wall/habitat/orbit/W = new(T)
	W.habitat_piece_on(storey)

// ---------------------------------------------------------------- new decks

// Null when a deck may be built from hatch H in direction, otherwise why not.
/// Returns text explaining why a deck cannot be built through hatch H in direction by user, or null when it can.
/proc/orbit_deck_refusal(obj/structure/deck_hatch/H, direction, mob/user)
	if (!orbit_world())
		return "Decks are only built in orbit."
	var/obj/structure/chart_helm/orbit/ship = spacecraft_carrying(get_turf(H))
	var/party = orbit_station_party(H)
	if (!ship && !party)
		return "Only a station or a spacecraft can grow new decks."
	if (!ship && user && !party_train_may_board(user, party))
		return "This station belongs to [party_train_party_name(party)]."
	if (ship && ship.in_lanes())
		return "Build her new decks while she lies off a station or the arrival beacon."
	if (!H.open)
		return "Open the deck hatch first."
	if (H.partner(direction))
		return "A deck already lies [direction] from here."
	var/obj/structure/habitat_core/node/N = H.core()
	if (!N)
		return "The hatch has no node module around it."
	var/storey = H.storey_fitting + (direction == "up" ? 1 : -1)
	// The deck grows outward from the main deck only.
	if (storey && orbit_deck_toward_main(storey) != H.storey_fitting)
		return "Build that deck from the other side: decks grow outward from the main deck."
	if (persistence_save_active())
		return "The world is saving. Try again in a moment."
	return orbit_deck_refusal_at(get_turf(N), storey, "node", user)

// Unfolds a node at the same spot on the deck in direction. Returns the new
// node, or null.
/// Adds a deck above or below hatch H in direction. Returns the new deck's node, or null.
/proc/orbit_add_deck(obj/structure/deck_hatch/H, direction)
	var/obj/structure/habitat_core/node/N = H.core()
	if (!N)
		return null
	var/storey = H.storey_fitting + (direction == "up" ? 1 : -1)
	if (orbit_deck_refusal_at(get_turf(N), storey, "node", null))
		return null
	var/obj/structure/habitat_core/node/made = orbit_deck_unfold(get_turf(N), storey, "node", /obj/structure/habitat_core/node)
	log_game("Orbit: added a deck [direction] (storey [storey]) at [N.x],[N.y],[N.z].")
	return made

/// Asks user whether to build a new deck up or down through hatch H with kit K, and builds it.
/proc/orbit_build_deck(obj/structure/deck_hatch/H, obj/item/habitat_kit/node/K, mob/user)
	var/list/choices = list()
	for (var/direction in list("up", "down"))
		if (!H.partner(direction))
			choices += "Build a deck [direction]"
	if (!choices.len)
		to_chat(user, SPAN_WARNING("Decks already lie both above and below this one."))
		return
	var/choice = WWinput(user, "Build a new deck through this hatch with \the [K]?", "New deck", "Cancel", choices + "Cancel")
	if (!choice || choice == "Cancel")
		return
	var/direction = choice == "Build a deck up" ? "up" : "down"
	var/reason = orbit_deck_refusal(H, direction, user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	to_chat(user, SPAN_NOTICE("You pass the folded node through the hatch and start bolting it in place..."))
	if (!do_after(user, 100, H) || QDELETED(K) || K.loc != user)
		return
	reason = orbit_deck_refusal(H, direction, user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	var/obj/structure/habitat_core/node/made = orbit_add_deck(H, direction)
	if (!made)
		to_chat(user, SPAN_WARNING("There is no room for a node on the new deck."))
		return
	if (K.packed)
		habitat_kit_unpack(K, made)
	user.visible_message(SPAN_NOTICE("[user] builds a new deck [direction] through \the [H]."))
	qdel(K)

#undef ORBIT_DECK_CLIMB_DELAY
