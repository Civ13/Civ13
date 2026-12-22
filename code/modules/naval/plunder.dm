// ============================================================
// Plunder and wrecks (docs/hull-ledger.md)
// ------------------------------------------------------------
// Pirate-age sailing, phase 1.
//
// - Floating cargo. When a hull loses her buoyancy where she can go down,
//   part of her loose cargo (crates, barrels, loose goods on her decks and in
//   her hold) breaks free: up to SEA_CARGO_MAX pieces, a quarter of what
//   she carries, each in a piece of floating wreckage on the open water
//   around her. Anyone beside it hauls it in and gets what it holds. It is
//   saved; left unhauled and unwatched for SEA_CARGO_LIFE it sinks, and what
//   it held goes down to the seabed below (or is lost where there is none).
// - The wreck. The rest of her cargo goes down with her: the sunk hull lies
//   on the seabed with everything still aboard (hull_depth.dm), to be dived.
// - Ship's strongboxes. An iron-bound chest that is bolted to a deck or a
//   floor where it stands and cannot be moved until it is open and unbolted.
//   It takes a fitted lock like any chest, and picking, cutting or forcing
//   it takes SEA_STRONGBOX_HARDNESS times as long (lock_time_factor), so a
//   quick raid cannot strip a ship. It never breaks loose as flotsam.
// ============================================================

#define SEA_CARGO_MAX 6
#define SEA_CARGO_LIFE (30 MINUTES)
#define SEA_STRONGBOX_HARDNESS 4
#define SEA_STRONGBOX_BOLT_TIME 40

// ---- Ship's strongbox ----

/obj/structure/closet/crate/sea_strongbox
	name = "ship's strongbox"
	desc = "An oak chest bound and cornered in iron, bolted down where it stands. Fit a lock to it: picking or forcing one on this takes a long, loud while. Open, a wrench unbolts it."
	icon = 'icons/obj/storage.dmi'
	icon_state = "treasure_chest"
	icon_opened = "treasure_chest_opened"
	icon_closed = "treasure_chest"
	anchored = TRUE
	not_movable = TRUE
	health = 2000
	storage_capacity = 5 * MOB_MEDIUM
	lock_hardness = SEA_STRONGBOX_HARDNESS

/obj/structure/closet/crate/sea_strongbox/examine(mob/user, distance = -1)
	. = ..()
	to_chat(user, SPAN_NOTICE(anchored ? "It is bolted down." : "It stands loose; a wrench bolts it down."))

/obj/structure/closet/crate/sea_strongbox/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH) && ishuman(user))
		sea_strongbox_bolt(src, user)
		return TRUE
	return ..()

// Bolts it down, or (only while open) unbolts it.
/// Has H bolt down or unbolt strongbox S after a delay. Returns TRUE when done.
/proc/sea_strongbox_bolt(obj/structure/closet/crate/sea_strongbox/S, mob/living/human/H)
	if (S.anchored && !S.opened)
		to_chat(H, SPAN_WARNING("The bolts are inside: open \the [S] first."))
		return FALSE
	if (!isturf(S.loc))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts [S.anchored ? "unbolting" : "bolting down"] \the [S]."))
	if (!do_after(H, SEA_STRONGBOX_BOLT_TIME, S) || QDELETED(S) || (S.anchored && !S.opened))
		return FALSE
	S.anchored = !S.anchored
	S.not_movable = S.anchored
	to_chat(H, SPAN_NOTICE("\The [S] is [S.anchored ? "bolted down" : "loose"]."))
	return TRUE

// ---- Floating cargo ----

/obj/structure/flotsam/cargo
	name = "floating cargo"
	desc = "Cargo afloat in a tangle of wreckage. Stand beside it and haul it in."
	should_save = TRUE

/obj/structure/flotsam/cargo/New()
	..()
	addtimer(CALLBACK(src, PROC_REF(sink_cargo)), SEA_CARGO_LIFE)

/obj/structure/flotsam/cargo/after_load()
	. = ..()
	addtimer(CALLBACK(src, PROC_REF(sink_cargo)), SEA_CARGO_LIFE)

// The base flotsam timer: cargo keeps its own longer one.
/obj/structure/flotsam/cargo/sink_unwatched()
	return

// Hauled in, it gives up what it held.
/obj/structure/flotsam/cargo/haul_out(turf/T)
	for (var/atom/movable/A in src)
		A.forceMove(T)

/// Sinks the cargo flotsam once no player can see it, retrying every minute.
/obj/structure/flotsam/cargo/proc/sink_cargo()
	if (QDELETED(src))
		return
	if (isturf(loc) && ecology_visible_to_players(loc, 0))
		addtimer(CALLBACK(src, PROC_REF(sink_cargo)), 1 MINUTES)
		return
	sea_cargo_sink(src)

// What it held goes to the seabed straight below, or is lost.
/// Sinks the contents of cargo flotsam F to the seabed below, or deletes them when there is none.
/proc/sea_cargo_sink(obj/structure/flotsam/cargo/F)
	var/turf/T = get_turf(F)
	var/turf/down = T ? subsea_seabed_under(T) : null
	for (var/atom/movable/A in F)
		if (down)
			A.forceMove(down)
			if (down == T && !sea_storey_lay_on_bottom(A, down))
				qdel(A)
		else
			qdel(A)
	qdel(F)

// TRUE for cargo that breaks free when she goes down.
/// Returns TRUE when O is loose cargo that can wash overboard.
/proc/sea_cargo_loose(obj/O)
	if (QDELETED(O) || O.anchored)
		return FALSE
	if (istype(O, /obj/structure/closet/crate) || istype(O, /obj/structure/largecrate))
		return TRUE
	if (istype(O, /obj/item/weapon/reagent_containers/glass/barrel))
		return TRUE
	return istype(O, /obj/item)

// An open sea tile near at for a piece of floating cargo, or null.
/// Returns an open sea turf near at, clear of body B, to drop cargo on, or null.
/proc/sea_cargo_site(turf/at, datum/craft_body/B)
	for (var/i = 1 to 16)
		var/turf/T = locate(at.x + rand(-4, 4), at.y + rand(-4, 4), at.z)
		if (T && is_open_sea(T) && !T.iscovered() && !B.contains(T) && !(storey_locate_at(/obj/structure/flotsam, T, 0)))
			return T
	return null

// Part of her loose cargo breaks free as she goes down. Returns the pieces.
/// Washes loose cargo overboard from the sinking hull. Returns the list of freed items.
/datum/hull_ledger/proc/release_cargo()
	var/list/freed = list()
	. = freed
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return
	var/turf/at = B.origin()
	// Only where she can go down to a seabed.
	if (!at)
		return
	// Down the water storeys, over deep water (storey_sea_works.dm).
	if (!sea_storey_diving_on() || !sea_storey_seabed_cell(at))
		return
	var/list/loose = list()
	var/hold = B.lower_z()
	for (var/turf/T in B.cells())
		for (var/obj/O in T) // any storey: a hull carries everything on her, whatever deck it is on
			if (sea_cargo_loose(O))
				loose += O
		var/turf/below = hold ? locate(T.x, T.y, hold) : null
		if (below && B.carries(below))
			for (var/obj/O in below) // any storey: the hold on the level below
				if (sea_cargo_loose(O))
					loose += O
	var/count = min(SEA_CARGO_MAX, round(loose.len / 4))
	if (loose.len && !count)
		count = 1
	for (var/obj/O in shuffle(loose))
		if (freed.len >= count)
			break
		var/turf/site = sea_cargo_site(at, B)
		if (!site)
			break
		var/obj/structure/flotsam/cargo/F = new(site)
		O.forceMove(F)
		F.name = "floating [O.name]"
		freed += F
	if (freed.len)
		craft.crew_message(SPAN_WARNING("Cargo breaks loose from the [craft.name] and floats free."))

#undef SEA_CARGO_MAX
#undef SEA_CARGO_LIFE
#undef SEA_STRONGBOX_HARDNESS
#undef SEA_STRONGBOX_BOLT_TIME
