// ============================================================
// Below-deck cabins: a storey under a ship's deck with no level below her
// ------------------------------------------------------------
// A real hold (hull_hold.dm) is hollowed out of the level under a hull, so it
// only exists where the map has rock or deep water under her. A below-deck
// cabin is a loft storey (multiz/loft_storeys.dm) laid on her own deck tiles
// instead: planking that the crew below stand on, drawn over the deck for
// them and hidden from everyone on deck. It works on any built hull afloat,
// in the shallows or on a river. Airships (no bilge, and their voyages pack
// only their own kinds of fitting) are left out.
//
// Building: stand on a plank of a commissioned hull and build a companionway
// (a hatch with a ladder) facing the way the cabin goes, then lay below-deck
// planking from the tile the ladder leads to outwards, one tile at a time,
// each next to the companionway's foot or to planking already laid. Walk
// onto the companionway the way it faces to go below; walk back over it to
// come up.
//
// What it does, beyond a loft:
//   - Moving: the planking, the people below and what they put down are all
//     on her deck tiles, so they sail, turn and swing with her like anything
//     else aboard (craft/built_body.dm). Nothing here moves them.
//   - Saving: the planking and companionway save like any structure, and an
//     item put down below keeps loft_item. People wake below deck, as on a loft (loft_wake_on).
//     A sea crossing (ship_crossing.dm) carries the planking ("d" entries)
//     and the items below ("j" entries, laid below again on arrival).
//   - Flooding: the space below fills with her bilge. Knee deep, the crew
//     below are told; once her deck is awash (or her compartment is), it is
//     full and anyone below is driven up the nearest companionway, half
//     drowned, and nobody can go down until she is bailed.
//   - Light: no daylight reaches below. Each tile of planking carries a dark
//     shade only the people below see, lifted within BELOW_DECK_LAMP_RANGE of
//     a light below deck (a lit lamp or torch someone below carries, or one
//     put down there).
//   - Sound: steps below deck are quieter than on a loft. Speech is not
//     changed (a loft's is not either).
//   - Nobody on deck sees the people below, not even a figure, and the deck
//     shows no picture of the cabin.
//   - Sight: the space below is enclosed by her hull, so the people below see
//     only the cabin and up through its companionways. Every other tile in
//     their view is blanked for them alone, by images of solid black carried
//     on their own body (client.images), so the blanks sail with her and
//     with them; they are laid again at each step and each Life tick.
// ============================================================

#define BELOW_DECK_DARK_ALPHA 150
#define BELOW_DECK_DARK_LAYER 9.7
#define BELOW_DECK_LAMP_RANGE 2
#define BELOW_DECK_SIGHT 7
// Over everything on the map, under the HUD: the blanks outside the cabin.
#define BELOW_DECK_BLIND_LAYER 25
// How full a storey below her deck is (below_deck_flood_share with a storey)
// when the people on it are told the water is rising.
#define BELOW_DECK_WET 0.08
#define BELOW_DECK_WARN_DELAY 600
#define BELOW_DECK_DISMANTLE_TIME 30
#define BELOW_DECK_PLANKING_WOOD 3
#define BELOW_DECK_COMPANIONWAY_WOOD 5

/obj/structure/loft/below_deck
	name = "below-deck planking"
	desc = "Boards laid on a ship's frames under her deck, the floor of the space below."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "below_deck"
	not_disassemblable = FALSE
	label_text = "Below deck - take the ladder up"
	climb_text = "You climb down the ladder below deck."
	leave_text = "You climb the ladder up onto the deck."
	edge_text = "Her frames close in here. Take the ladder up."
	reach_out_text = "You can't reach the deck from below."
	reach_in_text = "You can't reach below deck from here."
	step_volume = 15
	shows_walkers = FALSE
	// Under her deck: storey -1, drawn where the deck and any storey above it
	// never see it (storey_hide_level(-1)).
	storey = -1
	hide_level = 35
	invisibility = 35
	// The shade the people below see on this tile when no lamp is near.
	var/tmp/obj/effect/below_deck_dark/dark = null // owned
	var/wet_text = "Seawater sloshes about your knees below deck. She needs bailing, or this space will fill."

/obj/structure/loft/below_deck/persistence_runtime_var(key)
	return key == "dark" || ..()

// The deck hides the space below: no see-through picture of it.
/obj/structure/loft/below_deck/loft_ghost_show()
	below_deck_dark_show()
	return

/obj/structure/loft/below_deck/Destroy()
	if (dark)
		var/obj/effect/below_deck_dark/old = dark
		dark = null
		old.piece = null
		if (!QDELETED(old))
			qdel(old)
	return ..()

/// Makes this tile's dark shade if it has none, on the planking's own tile.
/obj/structure/loft/below_deck/proc/below_deck_dark_show()
	if (QDELETED(src) || !isturf(loc))
		return
	if (!dark || QDELETED(dark))
		dark = new(loc)
		dark.piece = src
	else if (dark.loc != loc)
		dark.loc = loc
	dark.invisibility = hide_level

/// Darkens this tile for the people below, or lifts the dark when lit is TRUE.
/obj/structure/loft/below_deck/proc/set_lit(lit)
	below_deck_dark_show()
	if (dark)
		dark.alpha = lit ? 0 : BELOW_DECK_DARK_ALPHA

/obj/structure/loft/below_deck/storey_tick(mob/living/human/H)
	if (below_deck_flood_tick(H))
		return
	below_deck_light_around(H)
	below_deck_sight(H)

/obj/structure/loft/below_deck/storey_stepped(mob/living/human/H)
	below_deck_sight(H)

/obj/structure/loft/below_deck/storey_left(mob/living/human/H)
	below_deck_sight_clear(H)

/obj/structure/loft/below_deck/attackby(obj/item/W, mob/living/human/user)
	// A leak in her bottom, patched from her bilge (hull_bilge.dm).
	if (hull_bilge_patch_attack(W, user, src))
		return TRUE
	if (ishuman(user) && (is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_CROWBAR)))
		below_deck_dismantle(user, src, BELOW_DECK_PLANKING_WOOD)
		return TRUE
	return ..()

// Seen only from below: everything the loft draws there is at its invisibility.
/obj/effect/below_deck_dark
	name = "darkness"
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	color = "#04060c"
	alpha = BELOW_DECK_DARK_ALPHA
	layer = BELOW_DECK_DARK_LAYER
	mouse_opacity = 0
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/tmp/obj/structure/loft/below_deck/piece = null // holder

/obj/effect/below_deck_dark/New()
	..()
	invisibility = storey_hide_level(-1)

/obj/effect/below_deck_dark/Destroy()
	if (piece)
		if (piece.dark == src)
			piece.dark = null
		piece = null
	return ..()

// The hatch and ladder down. It lies in the deck, seen from both storeys.
/obj/structure/loft_stairs/below_deck
	name = "companionway"
	desc = "A hatch in the deck with a ladder down to the space below. Walk onto it the way it faces to go below."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "companionway"
	layer = TURF_LAYER + 0.2
	not_disassemblable = FALSE
	no_floor_text = "It leads down to nothing: no planking has been laid at its foot."
	storey = -1

/obj/structure/loft_stairs/below_deck
	// What the people below see of the hatch: the ladder foot and daylight.
	var/tmp/obj/effect/below_deck_hatch_view/view = null // owned
	// The picture of it the people below see (below_deck_hatch_view).
	var/view_icon = 'icons/obj/vessel_openings.dmi'
	var/view_state = "companionway_below"

/obj/structure/loft_stairs/below_deck/persistence_runtime_var(key)
	return key == "view" || ..()

/obj/structure/loft_stairs/below_deck/on_runtime_spawn()
	..()
	hatch_view_show()

/obj/structure/loft_stairs/below_deck/after_load()
	..()
	hatch_view_show()

/obj/structure/loft_stairs/below_deck/set_dir(new_dir)
	. = ..()
	hatch_view_show()

/obj/structure/loft_stairs/below_deck/Destroy()
	if (view)
		var/obj/effect/below_deck_hatch_view/old = view
		view = null
		old.hatch = null
		if (!QDELETED(old))
			qdel(old)
	return ..()

/// Makes or redraws the picture of this hatch that the people below see.
/obj/structure/loft_stairs/below_deck/proc/hatch_view_show()
	if (QDELETED(src) || !isturf(loc))
		return
	if (!view || QDELETED(view))
		view = new(loc)
		view.hatch = src
	else if (view.loc != loc)
		view.loc = loc
	view.dir = dir
	view.icon = view_icon
	view.icon_state = view_state
	view.invisibility = storey_hide_level(storey)

// Seen only from below, over the hatch, under the people below.
/obj/effect/below_deck_hatch_view
	name = "companionway"
	desc = "The ladder up to the deck, with daylight at the top."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "companionway_below"
	layer = 9.05
	mouse_opacity = 0
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/tmp/obj/structure/loft_stairs/below_deck/hatch = null // holder

/obj/effect/below_deck_hatch_view/New()
	..()
	invisibility = storey_hide_level(-1)

// It faces as its hatch faces (set_dir there), never by itself.
/obj/effect/below_deck_hatch_view/craft_turned(datum/craft/C, angle)
	return

/obj/effect/below_deck_hatch_view/Destroy()
	if (hatch)
		if (hatch.view == src)
			hatch.view = null
		hatch = null
	return ..()

/obj/structure/loft_stairs/below_deck/climb_refusal(mob/living/human/H)
	if (below_deck_flood_share(top_turf(), storey) >= 1)
		return "The space below is full of water. Bail her out first."
	return null

/obj/structure/loft_stairs/below_deck/attackby(obj/item/W, mob/living/human/user)
	if (ishuman(user) && (is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_CROWBAR)))
		below_deck_dismantle(user, src, BELOW_DECK_COMPANIONWAY_WOOD)
		return TRUE
	return ..()

// A ship's hold: steel plating under her deck, the same storey as a cabin
// below. Shots do not go through it.
/obj/structure/loft/below_deck/hold
	name = "hold floor"
	desc = "The steel floor of a ship's hold, under her deck."
	icon = 'icons/obj/ship_storeys.dmi'
	icon_state = "hold_floor"
	wooden = FALSE
	label_text = "In the hold - take the ladder up"
	climb_text = "You climb down into the hold."
	leave_text = "You climb up out of the hold."
	edge_text = "Her hull closes in here. Take the ladder up."
	reach_out_text = "You can't reach the deck from the hold."
	reach_in_text = "You can't reach into the hold from here."

/obj/structure/loft/below_deck/hold/attackby(obj/item/W, mob/living/human/user)
	if (ishuman(user) && (is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_CROWBAR)))
		below_deck_dismantle(user, src, 1, /obj/item/stack/material/steel)
		return TRUE
	return ..()

/// Lays a hold floor under deck tile T. Returns it, or null when the space below is floored there already.
/proc/below_deck_hold_lay(turf/T)
	if (!T || below_deck_at(T))
		return null
	return new /obj/structure/loft/below_deck/hold(T)

// A hold that stood on the level under her (a ship from before holds were
// storeys, or a turf-built vessel's) comes up onto her deck tiles: what stood
// in it on tile H is put on deck tile D as the storey under her deck, its
// ladders become deck hatches, and anyone in it climbs out onto the deck.
/// Moves what stands in hold tile H up to deck tile D, under her deck. Returns the hold floor laid at D.
/proc/below_deck_raise_hold(turf/H, turf/D)
	if (!H || !D)
		return null
	var/obj/structure/loft/below_deck/F = below_deck_at(D) || below_deck_hold_lay(D)
	if (hull_storey_take_level_tile(H, D, -1))
		below_deck_hatch_fit(D)
	return F

/// Fits a deck hatch with its ladder down at deck tile T. Returns it, or null when T has one.
/proc/below_deck_hatch_fit(turf/T)
	if (!T || below_deck_companionway_at(T) || (locate(/obj/structure/loft_stairs) in T)) // any storey: one stair or hatch to a tile
		return null
	return new /obj/structure/loft_stairs/below_deck/hatch(T)

// A bulkhead in her hold: nobody below walks through it.
/obj/structure/loft/below_deck/bulkhead
	name = "bulkhead"
	desc = "A steel wall across the space under her deck."
	icon = 'icons/turf/walls.dmi'
	icon_state = "b_wood_wall"
	blocks = TRUE
	wooden = FALSE

// It parts her compartments (hull_divides): they are mapped again when one goes up or comes down.
/obj/structure/loft/below_deck/bulkhead/on_runtime_spawn()
	..()
	hull_compartments_changed(loc)

/obj/structure/loft/below_deck/bulkhead/after_load()
	..()
	hull_compartments_changed(loc)

/obj/structure/loft/below_deck/bulkhead/Destroy()
	var/turf/T = loc
	. = ..()
	hull_compartments_changed(T)

// A hatch straight down, its ladder on its own tile: the planking is laid
// under it, not beside it. Click it to climb down or up.
/obj/structure/loft_stairs/below_deck/hatch
	name = "deck hatch"
	desc = "A hatch in the deck with a ladder straight down. Stand on it and click it to climb below."
	walk_on_climbs = FALSE

/obj/structure/loft_stairs/below_deck/hatch/top_turf()
	return get_turf(src)

// (A null argument takes the default in DM, so "any" asks for any storey.)
/// Returns the below-deck planking (or hold floor) on T on storey (the space right under her deck by default; "any": any storey below her deck), or null.
/proc/below_deck_at(turf/T, storey = -1)
	if (!T)
		return null
	for (var/obj/structure/loft/below_deck/F in T)
		if (!QDELETED(F) && (storey == "any" || F.storey == storey))
			return F
	return null

// The plank of her deck on T: a laid floor, or an airship's deck, which
// lies over the open air at the covers' own layer (air_hull.dm).
/// Returns the deck plank on T of a built hull or airship, or null.
/proc/below_deck_plank(turf/T)
	return tile_floor_cover(T) || (T ? locate(/obj/covers/airship_deck) in T : null)

/// Returns the companionway on T, or null.
/proc/below_deck_companionway_at(turf/T)
	if (!T)
		return null
	for (var/obj/structure/loft_stairs/below_deck/S in T) // any storey: one stair or hatch to a tile
		if (!QDELETED(S))
			return S
	return null

// The hull whose main deck T is, or null: commissioned, built, placed.
/// Returns the built hull body whose deck holds T, or null.
/proc/below_deck_hull_at(turf/T)
	var/datum/craft/C = craft_holding(T)
	var/datum/craft_body/built/B = C ? C.body : null
	if (!istype(B) || !B.placed() || B.z != T.z || !B.contains(T))
		return null
	return B

// The water below deck at T as a share of what the space can hold: her
// compartment's when bulkheads part her, else her whole bilge. She is full
// when going down.
// With a storey, how full that storey is: her water fills her from the
// lowest storey on the tile, her bilge (hull_bilge.dm), upward, each storey
// taking HULL_BILGE_LAYER of what she holds before the next one wets.
/// Returns how full of water the space below deck at T is (or storey there), from 0 to 1.
/proc/below_deck_flood_share(turf/T, storey = null)
	// A deck below of a ship built of turfs keeps its own water, by compartment (vessel_lower_storeys.dm).
	var/vessel_share = vessel_lower_flood_share(T, storey)
	if (!isnull(vessel_share))
		return vessel_share
	var/datum/hull_ledger/L = hull_ledger_at(T)
	if (!L)
		return 0
	if (L.sinking)
		return 1
	var/share
	var/b = L.bay_at(T)
	if (b && L.bay_water.len >= 2 && b <= L.bay_water.len)
		share = clamp(L.bay_water[b] / max(0.01, L.bay_capacity(b)), 0, 1)
	else
		share = L.fill()
	if (isnull(storey) || storey >= 0)
		return share
	var/above_bilge = max(0, storey - hull_bilge_storey(T))
	return clamp((share - above_bilge * HULL_BILGE_LAYER) / HULL_BILGE_LAYER, 0, 1)

// Why new_type cannot be built on T, for below-deck pieces, or null.
/// Returns the reason a companionway or below-deck planking cannot be built on T, or null.
/proc/below_deck_build_refusal(turf/T, new_type)
	if (!T || !(ispath(new_type, /obj/structure/loft/below_deck) || ispath(new_type, /obj/structure/loft_stairs/below_deck)))
		return null
	var/datum/craft_body/built/B = below_deck_hull_at(T)
	if (!B)
		return "Build it on the deck of a commissioned hull."
	// An airship (air_hull.dm) has no ledger and no bilge: the lowest storey
	// under her deck is only a deck, and nothing is laid under it.
	if (!B.craft || (!B.craft.ledger && !istype(B, /datum/craft_body/built/air)))
		return "Only a commissioned hull has room below her deck for that."
	if (!B.craft.ledger && (ispath(new_type, /obj/structure/loft/below_deck/bilge) || ispath(new_type, /obj/structure/loft_stairs/below_deck/hatch/bilge)))
		return "An airship has no bilge: her lowest deck is only a deck."
	if (!below_deck_plank(T))
		return "There is no deck plank here to build it in."
	// The bilge under her hold (hull_bilge.dm).
	var/bilge = hull_bilge_build_refusal(T, new_type)
	if (bilge)
		return bilge == HULL_BILGE_BUILD_OK ? null : bilge
	if (ispath(new_type, /obj/structure/loft_stairs/below_deck))
		if (below_deck_companionway_at(T) || (locate(/obj/structure/loft_stairs) in T)) // any storey: one stair or hatch to a tile
			return "There is already a companionway here."
		if (loft_at(T) && !ispath(new_type, /obj/structure/loft_stairs/below_deck/hatch))
			return "The space below is already planked here. Build the companionway on a tile beside it."
		return null
	if (loft_at(T))
		return "The space below is already planked here."
	var/obj/structure/loft_stairs/below_deck/over = below_deck_companionway_at(T)
	if (over)
		return over.top_turf() == T ? null : "Lay the planking where the ladder leads, not under the hatch."
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (below_deck_at(N) && below_deck_hull_at(N) == B)
			return null
		var/obj/structure/loft_stairs/below_deck/S = below_deck_companionway_at(N)
		if (S && S.top_turf() == T)
			return null
	return "Lay below-deck planking where a companionway leads, or next to planking already laid."

// A lamp below deck: something lit that a person below carries, or a lit
// thing put down below.
/// Returns TRUE when A gives light below deck.
/proc/below_deck_lamp(atom/movable/A)
	if (ismob(A))
		var/mob/M = A
		if (!M.loft_floor)
			return FALSE
		if (M.light_range > 0)
			return TRUE
		for (var/obj/item/I in M.contents)
			if (I.light_range > 0)
				return TRUE
		return FALSE
	if (istype(A, /obj/item))
		var/obj/item/I = A
		return I.loft_item && I.light_range > 0
	return FALSE

/// Darkens or lights each tile of planking within sight of H by the lamps below.
/proc/below_deck_light_around(mob/living/human/H)
	var/list/floors = list()
	var/list/lamps = list()
	for (var/obj/structure/loft/below_deck/F in range(BELOW_DECK_SIGHT, H))
		if (QDELETED(F) || !isturf(F.loc))
			continue
		floors += F
		for (var/atom/movable/A in F.loc) // any storey: only what stands on the hold floor counts as a lamp
			if (below_deck_lamp(A))
				lamps += F.loc
				break
	for (var/obj/structure/loft/below_deck/F in floors)
		var/lit = FALSE
		for (var/turf/L in lamps)
			if (get_dist(F, L) <= BELOW_DECK_LAMP_RANGE)
				lit = TRUE
				break
		F.set_lit(lit)
	return lamps.len

/mob/living/human/var/tmp/below_deck_warned_at = null
// The blanks outside the cabin this person sees, by "dx,dy" offset from them.
/mob/living/human/var/tmp/list/below_deck_blinds = null
// Who the blanks were shown to, so a lost or changed client loses them.
/mob/living/human/var/tmp/client/below_deck_blind_client = null

/// Returns TRUE when T is part of the space below deck: planking or a companionway.
/proc/below_deck_open_to(turf/T)
	return !!(below_deck_at(T, "any") || below_deck_companionway_at(T))

// The tiles within rx, ry of here that are not part of the space below, as
// "dx,dy" = list(dx, dy) offsets from here.
/// Returns the offsets from here of every tile in range that someone below deck at here cannot see.
/proc/below_deck_blind_offsets(turf/here, rx, ry)
	. = list()
	for (var/turf/T in block(locate(max(1, here.x - rx), max(1, here.y - ry), here.z), locate(min(world.maxx, here.x + rx), min(world.maxy, here.y + ry), here.z)))
		if (!below_deck_open_to(T))
			.["[T.x - here.x],[T.y - here.y]"] = list(T.x - here.x, T.y - here.y)

// Blanks every tile in H's view that is not part of the space below, as an
// image on H offset to that tile, and drops blanks that are no longer needed.
/// Shows H only the space below deck. Returns the number of tiles blanked.
/proc/below_deck_sight(mob/living/human/H)
	var/client/C = H.client
	if (H.below_deck_blind_client && H.below_deck_blind_client != C)
		below_deck_sight_clear(H)
	if (!C || !H.loft_floor || !isturf(H.loc))
		return 0
	var/turf/here = H.loc
	var/list/half = loft_sight_half(C.view, C.pixel_x, C.pixel_y)
	var/rx = half[1]
	var/ry = half[2]
	var/list/want = below_deck_blind_offsets(here, rx, ry)
	var/list/have = H.below_deck_blinds
	if (!have)
		have = list()
		H.below_deck_blinds = have
	for (var/key in have.Copy())
		if (!want[key])
			C.images -= have[key]
			have -= key
	for (var/key in want)
		if (have[key])
			continue
		var/list/off = want[key]
		var/image/I = image('icons/effects/effects.dmi', H, "white", BELOW_DECK_BLIND_LAYER, SOUTH)
		I.color = "#000000"
		I.pixel_x = off[1] * world.icon_size
		I.pixel_y = off[2] * world.icon_size
		I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | KEEP_APART
		I.mouse_opacity = 0
		have[key] = I
		C.images += I
	H.below_deck_blind_client = C
	return have.len

/// Takes away every blank below_deck_sight showed H.
/proc/below_deck_sight_clear(mob/living/human/H)
	var/client/C = H.below_deck_blind_client
	if (C)
		for (var/key in H.below_deck_blinds)
			C.images -= H.below_deck_blinds[key]
	H.below_deck_blinds = null
	H.below_deck_blind_client = null

// Water below deck for H. Returns TRUE when it drove them up onto the deck.
/// Warns H of rising water below deck, or drives them up when the space is full.
/proc/below_deck_flood_tick(mob/living/human/H)
	var/turf/T = get_turf(H)
	var/obj/structure/loft/below_deck/L = H.loft_floor
	if (!istype(L))
		return FALSE
	var/share = below_deck_flood_share(T, L.storey)
	if (share >= 1)
		below_deck_flood_drive_up(H)
		return TRUE
	if (share >= BELOW_DECK_WET && (isnull(H.below_deck_warned_at) || world.time >= H.below_deck_warned_at + BELOW_DECK_WARN_DELAY))
		H.below_deck_warned_at = world.time
		// A deck below of a ship built of turfs has no bilge under it (vessel_lower_storeys.dm).
		to_chat(H, SPAN_WARNING((hull_bilge_storey(T) == L.storey && !vessel_storey_piece(L)) ? HULL_BILGE_WET_TEXT : L.wet_text))
	return FALSE

// Up out of the water by the nearest way up from this storey: onto her deck,
// or up onto the storey over it (out of her bilge into her hold).
/// Drives H up out of a flooded storey below her deck by the nearest companionway or hatch.
/proc/below_deck_flood_drive_up(mob/living/human/H)
	var/obj/structure/loft/below_deck/L = H.loft_floor
	var/obj/structure/loft_stairs/below_deck/S = below_deck_nearest_companionway(get_turf(H), L.storey + 1, L.storey)
	if (S && S.from_storey && H.loft_descend(S))
		H.adjustOxyLoss(5)
		H.visible_message(SPAN_WARNING("[H] scrambles up out of the water below, soaked."), SPAN_DANGER("The water fills this space! You struggle up the ladder, coughing up seawater."))
		return
	H.loft_leave(S ? get_turf(S) : null, "moved")
	H.adjustOxyLoss(10)
	H.visible_message(SPAN_WARNING("[H] scrambles up from below deck, coughing up seawater."), SPAN_DANGER("The sea fills the space below deck! You struggle up onto the deck, half drowned."))

/// Returns the companionway nearest T within sight that starts on storey from (her deck by default) and leads down to storey to_storey (null: any), or null.
/proc/below_deck_nearest_companionway(turf/T, from = 0, to_storey = null)
	var/best = null
	var/best_dist = INFINITY
	for (var/obj/structure/loft_stairs/below_deck/S in range(BELOW_DECK_SIGHT, T))
		if (S.from_storey != from || (!isnull(to_storey) && S.storey != to_storey))
			continue
		var/d = get_dist(S, T)
		if (d < best_dist)
			best = S
			best_dist = d
	return best

// Takes up planking or a companionway with a hammer or crowbar, giving back
// wood. Nobody may stand on what goes, nor below a companionway's foot.
/// Has user dismantle below-deck piece P, returning wood. Returns TRUE when it went.
/proc/below_deck_dismantle(mob/living/human/user, obj/structure/P, wood, material = /obj/item/stack/material/wood)
	if (!user || QDELETED(P) || !user.Adjacent(P))
		return FALSE
	var/turf/T = get_turf(P)
	var/turf/watch = T
	if (istype(P, /obj/structure/loft_stairs))
		var/obj/structure/loft_stairs/S = P
		watch = S.top_turf()
	for (var/mob/living/M in watch) // any storey: the loop checks loft_floor itself
		if (M.loft_floor && M != user)
			to_chat(user, SPAN_WARNING("Someone is standing there below deck."))
			return FALSE
	if (user.loft_floor && get_turf(user) == T && istype(P, /obj/structure/loft))
		to_chat(user, SPAN_WARNING("Step off it first."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts taking up \the [P]."), SPAN_NOTICE("You start taking up \the [P]."))
	if (!do_after(user, BELOW_DECK_DISMANTLE_TIME, P) || QDELETED(P))
		return FALSE
	new material(get_turf(user), wood)
	qdel(P)
	return TRUE

#undef BELOW_DECK_DARK_ALPHA
#undef BELOW_DECK_DARK_LAYER
#undef BELOW_DECK_LAMP_RANGE
#undef BELOW_DECK_SIGHT
#undef BELOW_DECK_BLIND_LAYER
#undef BELOW_DECK_WET
#undef BELOW_DECK_WARN_DELAY
#undef BELOW_DECK_DISMANTLE_TIME
#undef BELOW_DECK_PLANKING_WOOD
#undef BELOW_DECK_COMPANIONWAY_WOOD
