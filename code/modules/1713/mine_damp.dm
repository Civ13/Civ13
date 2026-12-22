// Mine damps: the bad air of deep workings (docs: this header).
//
// From the Early Modern age (1713), breaking rock below the surface can open
// a pocket of bad air into the gallery (mining_damp, called from mining_proc):
// - Firedamp, the miner's methane: unseen and harmless to breathe, but any
//   open flame carried into it (isflamesource) sets it off in a blast.
// - Blackdamp, air with too little in it to breathe: everyone in it struggles
//   for breath and slowly suffocates.
// A pocket spreads over the open floor around the broken tile and clears by
// itself after a while. Nothing shows it; miners find it with:
// - the safety lamp (Blast Furnaces & Coke, 1713): a Davy lamp whose flame,
//   behind wire gauze, never sets firedamp off. Near firedamp its flame burns
//   tall with a blue cap; in blackdamp it shrinks and gutters.
// - the canary cage (Deep Quarrying, 1873): the bird drops from its perch
//   near either damp, well before people feel it.
// - the mine fan (Steam Power, 1873): stood in a gallery, it sweeps damp out
//   of the workings around it and keeps new pockets from gathering there.
// Damps are a passing hazard: never saved. Sprites by Fable
// (icons/obj/mine_safety.dmi, tests/sprites/create_mine_safety.py).

#define DAMP_MIN_AGE 3
#define DAMP_FIREDAMP_CHANCE 3 // percent per rock tile broken underground
#define DAMP_FIREDAMP_COAL_CHANCE 8 // ... when the tile gave coal
#define DAMP_BLACKDAMP_CHANCE 2
#define DAMP_SPREAD 1 // tiles of open floor around the broken tile
#define DAMP_LIFETIME (15 MINUTES)
#define DAMP_SUFFOCATE 4 // oxygen loss per check in blackdamp
#define DAMP_WARN_LAMP 2 // tiles from damp a safety lamp reacts
#define DAMP_WARN_CANARY 4 // tiles from damp a canary drops
#define DAMP_FAN_REACH 7
#define DAMP_WARN_GAP 150 // deciseconds between warnings from one lamp or cage

var/global/list/mine_damps = null // every pocket tile, for lamps, cages and fans
// Lamps, cages and fans tick only while damp exists anywhere: the first
// pocket wakes them, and they go idle again once the last one clears.
var/global/list/mine_damp_watchers = null
var/global/list/mine_fans = null

/// Returns TRUE when an anchored mine fan on the same level (and storey) is close enough to clear the air at T.
/proc/mine_damp_fan_near(turf/T, storey = 0)
	for (var/obj/structure/mine_fan/F in mine_fans)
		if (F.z == T.z && F.anchored && F.storey_fitting == storey && get_dist(F, T) <= DAMP_FAN_REACH)
			return TRUE
	return FALSE

// After a rock tile below the surface is broken: maybe a pocket of damp.
/// May release firedamp or blackdamp around this turf while digging underground. Returns TRUE if a cloud formed.
/turf/proc/mining_damp(mob/living/human/H, underground, found_coal = FALSE)
	if (!underground || !map || map.ordinal_age < DAMP_MIN_AGE)
		return FALSE
	var/kind = null
	if (prob(found_coal ? DAMP_FIREDAMP_COAL_CHANCE : DAMP_FIREDAMP_CHANCE))
		kind = "firedamp"
	else if (prob(DAMP_BLACKDAMP_CHANCE))
		kind = "blackdamp"
	if (!kind || mine_damp_fan_near(src))
		return FALSE
	for (var/turf/T in range(DAMP_SPREAD, src))
		if (T.density || (locate(/obj/effect/mine_damp) in T)) // any storey: the damp fills the whole tile
			continue
		new /obj/effect/mine_damp(T, kind)
	if (H && kind == "blackdamp")
		to_chat(H, SPAN_WARNING("A breath of stale, dead air sighs out of the broken rock."))
	return TRUE

/obj/effect/mine_damp
	name = "damp"
	desc = "Bad air."
	icon = null
	invisibility = 101
	anchored = TRUE
	mouse_opacity = FALSE
	should_save = FALSE
	var/kind = "firedamp"
	// The storey of its tile it fills: 0 for cave levels, below 0 in a rock gallery (storey_rock_gas.dm).
	var/storey = 0
	var/tmp/expires = 0

/obj/effect/mine_damp/New(loc, new_kind, new_storey = 0)
	..(loc)
	if (new_kind)
		kind = new_kind
	storey = new_storey
	name = kind
	expires = world.time + DAMP_LIFETIME
	var/first = !LAZYLEN(mine_damps)
	LAZYADD(mine_damps, src)
	processing_objects |= src
	if (first)
		for (var/obj/O in mine_damp_watchers)
			processing_objects |= O

/obj/effect/mine_damp/Destroy()
	LAZYREMOVE(mine_damps, src)
	processing_objects -= src
	return ..()

/obj/effect/mine_damp/process()
	if (world.time >= expires || !isturf(loc))
		qdel(src)
		return
	if (kind == "firedamp")
		if (flame_here())
			ignite()
		return
	for (var/mob/living/human/H in loc)
		if (H.stat == DEAD || istype(H.wear_mask, /obj/item/clothing/mask/gas) || storey_of(H) != storey)
			continue
		H.adjustOxyLoss(DAMP_SUFFOCATE)
		if (prob(25))
			to_chat(H, SPAN_DANGER("You gasp, but the air here has nothing in it to breathe!"))

// An open flame on this tile or carried by someone on it.
/// Returns TRUE when a flame source is on this turf or held by someone standing here.
/obj/effect/mine_damp/proc/flame_here()
	for (var/atom/movable/A in loc)
		if (A == src)
			continue
		// Only what is on the damp's own storey of the tile.
		if (storey_of(A) != storey)
			continue
		// A torch, a lamp without gauze, or a fire burning in the gallery (fire_storeys.dm).
		if (isflamesource(A) || istype(A, /obj/effect/fire))
			return TRUE
		if (ishuman(A))
			var/mob/living/human/H = A
			if (isflamesource(H.l_hand) || isflamesource(H.r_hand))
				return TRUE
	return FALSE

// The whole pocket goes up together.
/// Sets the gas alight, clearing nearby gas and causing an explosion.
/obj/effect/mine_damp/proc/ignite()
	var/turf/T = get_turf(src)
	for (var/obj/effect/mine_damp/D in range(DAMP_SPREAD * 2 + 1, T))
		if (D.kind == "firedamp" && D != src && D.storey == storey)
			qdel(D)
	var/blast_storey = storey
	qdel(src)
	// Down in a rock gallery the blast stays on its storey (storey_rock_gas.dm).
	if (blast_storey)
		rock_gas_blast(T, blast_storey)
		return
	T.visible_message(SPAN_DANGER("<b>The air itself catches fire with a roar!</b>"))
	explosion(T, -1, 1, 3, 4)

// The nearest pocket of each kind to A within reach, as list(kind = distance).
/// Returns an associative list of damp kind to distance for clouds within reach of A.
/proc/mine_damp_near(atom/A, reach)
	. = list()
	var/turf/T = get_turf(A)
	if (!T || !LAZYLEN(mine_damps))
		return
	var/storey = storey_of(A)
	for (var/obj/effect/mine_damp/D in mine_damps)
		if (D.z != T.z || D.storey != storey)
			continue
		var/dist = get_dist(D, T)
		if (dist <= reach && (isnull(.[D.kind]) || dist < .[D.kind]))
			.[D.kind] = dist

// Whoever carries A, or A's turf to show a message on.
/// Returns the mob carrying A, or null if A is not held by a mob.
/proc/mine_damp_holder(atom/A)
	return ismob(A.loc) ? A.loc : null

/////////////////////////////////////////////////////////////////////////////
// Safety lamp

/obj/item/flashlight/lantern/safety
	name = "safety lamp"
	desc = "A miner's safety lamp: its flame burns behind fine wire gauze, which keeps it from setting off firedamp. Watch the flame: a tall blue cap means firedamp near, a shrinking flame means bad air."
	icon = 'icons/obj/mine_safety.dmi'
	icon_state = "safety_lamp"
	item_state = "lantern"
	on_state = "safety_lamp-on"
	off_state = "safety_lamp"
	brightness_on = 4
	value = 14
	open_flame = FALSE
	var/tmp/next_warning = 0

/obj/item/flashlight/lantern/safety/New()
	..()
	mine_damp_watch(src)

/obj/item/flashlight/lantern/safety/Destroy()
	mine_damp_unwatch(src)
	return ..()

/obj/item/flashlight/lantern/safety/process()
	if (!LAZYLEN(mine_damps))
		return PROCESS_KILL
	if (!on || world.time < next_warning)
		return
	var/mob/M = mine_damp_holder(src)
	if (!M)
		return
	var/list/near = mine_damp_near(src, DAMP_WARN_LAMP)
	// Distance zero means the bearer is already standing in the pocket.
	if (!isnull(near["firedamp"]))
		to_chat(M, SPAN_WARNING("The flame in \the [src] stretches up tall under a pale blue cap. Firedamp!"))
	else if (!isnull(near["blackdamp"]))
		to_chat(M, SPAN_WARNING("The flame in \the [src] shrinks and gutters. The air is going bad."))
	else
		return
	next_warning = world.time + DAMP_WARN_GAP

/// Watches for damp with O: it ticks now if damp already exists, otherwise from the first pocket.
/proc/mine_damp_watch(obj/O)
	LAZYADD(mine_damp_watchers, O)
	if (LAZYLEN(mine_damps))
		processing_objects |= O

/// Stops O watching for damp.
/proc/mine_damp_unwatch(obj/O)
	LAZYREMOVE(mine_damp_watchers, O)
	processing_objects -= O

/////////////////////////////////////////////////////////////////////////////
// Canary cage

/obj/item/canary_cage
	name = "canary cage"
	desc = "A small cage with a canary on its perch. The bird feels bad air long before a miner does: if it drops from the perch, get out."
	icon = 'icons/obj/mine_safety.dmi'
	icon_state = "canary_cage"
	w_class = ITEM_SIZE_NORMAL
	force = 2
	flammable = TRUE
	var/tmp/down = FALSE
	var/tmp/next_warning = 0

/obj/item/canary_cage/New()
	..()
	mine_damp_watch(src)

/obj/item/canary_cage/Destroy()
	mine_damp_unwatch(src)
	return ..()

/obj/item/canary_cage/process()
	if (!LAZYLEN(mine_damps))
		if (down)
			recover()
		return PROCESS_KILL
	var/list/near = mine_damp_near(src, DAMP_WARN_CANARY)
	if (!near.len)
		if (down)
			recover()
		return
	if (!down)
		down = TRUE
		icon_state = "canary_cage_down"
	if (world.time >= next_warning)
		next_warning = world.time + DAMP_WARN_GAP
		var/turf/T = get_turf(src)
		if (T)
			T.visible_message(SPAN_DANGER("The canary in \the [src] falls silent and drops from its perch!"))

/// Brings the canary back to its perch after it was down.
/obj/item/canary_cage/proc/recover()
	down = FALSE
	icon_state = initial(icon_state)
	var/turf/T = get_turf(src)
	if (T)
		T.visible_message(SPAN_NOTICE("The canary in \the [src] shakes itself and hops back onto its perch."))

/////////////////////////////////////////////////////////////////////////////
// Mine fan

/obj/structure/mine_fan
	name = "mine fan"
	desc = "A big fan wheel in a timber housing that drives fresh air through the galleries. Wrenched down below ground, it sweeps damp out of the workings around it and keeps new damp from gathering."
	icon = 'icons/obj/mine_safety.dmi'
	icon_state = "mine_fan"
	density = TRUE
	anchored = FALSE
	flammable = TRUE

/obj/structure/mine_fan/New()
	..()
	LAZYADD(mine_fans, src)
	mine_damp_watch(src)

/obj/structure/mine_fan/Destroy()
	LAZYREMOVE(mine_fans, src)
	mine_damp_unwatch(src)
	return ..()

/obj/structure/mine_fan/process()
	if (!LAZYLEN(mine_damps))
		return PROCESS_KILL
	if (!anchored)
		return
	for (var/obj/effect/mine_damp/D in mine_damps)
		if (D.z == z && D.storey == storey_fitting && get_dist(D, src) <= DAMP_FAN_REACH)
			qdel(D)

/obj/structure/mine_fan/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(user)
		return
	return ..()

/obj/structure/mine_fan/examine(mob/user)
	..()
	to_chat(user, anchored ? "It is bolted down and turning, clearing damp within [DAMP_FAN_REACH] tiles." : "It needs bolting down with a wrench before it will turn.")

#undef DAMP_MIN_AGE
#undef DAMP_FIREDAMP_CHANCE
#undef DAMP_FIREDAMP_COAL_CHANCE
#undef DAMP_BLACKDAMP_CHANCE
#undef DAMP_SPREAD
#undef DAMP_LIFETIME
#undef DAMP_SUFFOCATE
#undef DAMP_WARN_LAMP
#undef DAMP_WARN_CANARY
#undef DAMP_FAN_REACH
#undef DAMP_WARN_GAP
