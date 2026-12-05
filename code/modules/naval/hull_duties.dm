// ============================================================
// The ship's work (docs/hull-ledger.md): what her crew has to do
// ------------------------------------------------------------
// Life-at-sea phase 1. A hull's condition already asks for bailing,
// patching, caulking, mending and scraping. This adds two chores of a working
// ship and one place to read them all:
//
// - Deck care. A wooden deck in sun and wind dries out over
//   HULL_DECK_DRY_LIFE seconds while she is awake (under way, or lying still
//   with someone aboard). Rain and a deck awash wet it again. A dry deck
//   shrinks and works her seams open faster: up to twice the seam wear. A mop
//   with water in it, or a bucket of water, used on a plank of her deck
//   swabs HULL_SWAB_TILES tiles' worth.
// - Rigging chafe. The running rigging of a mast whose sail is set wears with
//   sailing over HULL_CHAFE_LIFE seconds, twice as fast in a strong wind.
//   Chafed rigging (HULL_CHAFE_WORN) costs the sail a little push, parted
//   rigging (1) half of it. A length of rope used on the mast splices it.
// - "The ship's work" at her tiller lists every job she needs, worst first.
//
// Finishing a job lifts the worker's mood a little, at most once in
// HULL_DUTY_MOOD_GAP. Small craft are left out, as they are of seam wear and
// sail tearing.
// ============================================================

#define HULL_DECK_DRY_LIFE 3600
#define HULL_DECK_DRY_SHOW 0.5
#define HULL_SWAB_TILES 12
#define HULL_SWAB_WATER 5
#define HULL_SWAB_TIME 50
#define HULL_CHAFE_LIFE 7200
#define HULL_CHAFE_WORN 0.6
#define HULL_CHAFE_WORN_PUSH 0.85
#define HULL_CHAFE_PARTED_PUSH 0.5
#define HULL_SPLICE_TIME 60
#define HULL_CHAFE_WIND 3
#define HULL_DUTY_MOOD 2
#define HULL_DUTY_MOOD_GAP 18000

// ---- Mood ----

// H finished a job of the ship's work.
/// Records that H did ship's work, improving their mood and adding to their duty tally.
/proc/hull_duty_done(mob/living/human/H)
	if (istype(H))
		H.mood_leisure("ship's work", HULL_DUTY_MOOD, HULL_DUTY_MOOD_GAP)
		sea_tally_add(H, 1) // the duty tally (crew_life.dm)

// ---- Deck care ----

/datum/hull_ledger
	// How dry her weather deck is: 0 wet, 1 parched.
	var/deck_dry = 0
	var/tmp/deck_told = FALSE
	var/tmp/list/swabbers = list()

// TRUE when she has a wooden deck that dries and seams it can open.
/// Returns TRUE when the deck is wooden and can dry out.
/datum/hull_ledger/proc/deck_dries()
	return has_seams()

// How much faster a dry deck wears her seams: 1 wet, 2 parched.
/// Returns the multiplier a dry deck puts on the seam loosening rate.
/datum/hull_ledger/proc/deck_seam_factor()
	return deck_dries() ? 1 + clamp(deck_dry, 0, 1) : 1

/// Returns a word for how dry the deck is: parched, dry or wet.
/datum/hull_ledger/proc/deck_name()
	if (deck_dry >= 0.9)
		return "parched"
	if (deck_dry >= HULL_DECK_DRY_SHOW)
		return "dry"
	return "wet"

// One step of the sun and rain on her deck (called from step_ledger).
/// Advances the deck drying by the given seconds, wetting it in rain or when awash.
/datum/hull_ledger/proc/step_deck(seconds)
	if (!deck_dries() || !craft || !craft.body)
		return
	var/turf/at = craft.body.origin()
	if ((at && weather_at(at) == WEATHER_WET) || depth() >= HULL_DEPTH_AWASH)
		deck_dry = 0
		deck_told = FALSE
		return
	deck_dry = min(1, deck_dry + seconds / HULL_DECK_DRY_LIFE)
	if (deck_dry >= HULL_DECK_DRY_SHOW && !deck_told)
		deck_told = TRUE
		craft.crew_message(SPAN_NOTICE("The deck of the [craft.name] is drying out in the sun and wind, and a dry deck works her seams loose. Swab her planks with a wet mop or a bucket of water."))

// Why H cannot swab the deck under plank P, or null.
/// Returns the reason H cannot swab deck P, or null when it is allowed.
/proc/hull_swab_refusal(mob/living/human/H, obj/covers/P)
	var/turf/plank = P ? get_turf(P) : null
	var/datum/craft/C = plank ? craft_at(plank) : null
	if (!C || !C.ledger || !C.ledger.deck_dries())
		return "that is not a wooden deck afloat"
	if (!C.body.contains(get_turf(H)))
		return "stand on her deck to swab it"
	if (H.stat || H.lying || H.restrained())
		return "you are in no state to swab"
	if (C.ledger.deck_dry < 0.05)
		return "her deck is wet already"
	return null

// H swabs with W (a mop or bucket holding water). TRUE when the deck was swabbed.
/// Has H swab deck P using the water in W. Returns TRUE when swabbing began.
/proc/hull_swab(mob/living/human/H, obj/item/W, obj/covers/P)
	var/why = hull_swab_refusal(H, P)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot swab here: [why]."))
		return FALSE
	if (!W.reagents || !W.reagents.has_reagent("water", HULL_SWAB_WATER))
		to_chat(H, SPAN_WARNING("You need [HULL_SWAB_WATER] units of water in \the [W] to swab the deck."))
		return FALSE
	var/datum/craft/C = craft_at(get_turf(P))
	var/datum/hull_ledger/L = C.ledger
	if (L.swabbers[H])
		return FALSE
	L.swabbers[H] = TRUE
	H.visible_message(SPAN_NOTICE("[H] sluices water over the deck of the [C.name] and swabs it down."), SPAN_NOTICE("You start swabbing the deck."))
	var/done = hull_wait(H, HULL_SWAB_TIME, P)
	if (!QDELETED(L))
		L.swabbers -= H
	if (!done || QDELETED(L) || QDELETED(W) || hull_swab_refusal(H, P) || !W.reagents.has_reagent("water", HULL_SWAB_WATER))
		return FALSE
	W.reagents.remove_reagent("water", HULL_SWAB_WATER)
	L.deck_dry = max(0, L.deck_dry - HULL_SWAB_TILES / max(1, L.tiles))
	L.deck_told = FALSE
	playsound(get_turf(H), 'sound/effects/slosh.ogg', 25, TRUE)
	to_chat(H, SPAN_NOTICE("You swab down part of her deck. It is [L.deck_name()][L.deck_dry >= 0.05 ? ", with more to do" : ""]."))
	hull_duty_done(H)
	return TRUE

// A mop used on a deck plank of a hull that needs it swabs (mop.dm hook).
/// Handles using mop M on deck A as a swab. Returns TRUE when it applied.
/proc/hull_mop_swab(obj/item/weapon/mop/M, atom/A, mob/user)
	var/obj/covers/P = A
	if (!istype(P) || !ishuman(user))
		return FALSE
	var/datum/craft/C = craft_at(get_turf(P))
	if (!C || !C.ledger || !C.ledger.deck_dries() || C.ledger.deck_dry < 0.05)
		return FALSE
	hull_swab(user, M, P)
	return TRUE

// ---- Rigging chafe ----

/obj/structure/vehicleparts/movement/sail
	// How worn her running rigging is: 0 new, 1 parted.
	var/chafe = 0

/// Returns the condition word of the sail's rigging: sound, chafed or parted.
/obj/structure/vehicleparts/movement/sail/proc/chafe_name()
	if (chafe >= 1)
		return "parted"
	if (chafe >= HULL_CHAFE_WORN)
		return "chafed"
	return "sound"

// The share of her push the rigging leaves.
/// Returns the push multiplier of the sail given its rigging chafe.
/obj/structure/vehicleparts/movement/sail/proc/chafe_push()
	if (chafe >= 1)
		return HULL_CHAFE_PARTED_PUSH
	if (chafe >= HULL_CHAFE_WORN)
		return HULL_CHAFE_WORN_PUSH
	return 1

// One step of wear on the rigging of her set sails (called from step_rigging).
/// Advances sail chafing by the given seconds while the hull is under way, faster in strong wind.
/datum/hull_ledger/proc/step_chafe(seconds)
	if (!craft || hull_class() == HULL_CLASS_SMALL || !under_way())
		return
	var/turf/at = craft.body ? craft.body.origin() : null
	var/rate = (at && weather_wind_at(at) >= HULL_CHAFE_WIND) ? 2 : 1
	var/worse = FALSE
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/M = D.source
		if (!istype(M) || QDELETED(M) || !D.ready() || M.chafe >= 1)
			continue
		var/was = M.chafe_name()
		M.chafe = min(1, M.chafe + rate * seconds / HULL_CHAFE_LIFE)
		if (M.chafe_name() != was)
			worse = TRUE
			if (M.chafe >= 1)
				craft.crew_message(SPAN_DANGER("Running rigging has parted on a mast of the [craft.name]: that sail pulls half as hard until a length of rope is spliced in at the mast."))
			else
				craft.crew_message(SPAN_WARNING("The rigging of a mast of the [craft.name] is chafed and the sail sets badly. A length of rope used on the mast splices it."))
	if (worse)
		craft.sail_trim()

// Rope used on a mast with chafed rigging splices it.
/// Has H splice rope R into the rigging to repair chafe. Returns TRUE when handled.
/obj/structure/vehicleparts/movement/sail/proc/splice_rigging(obj/item/stack/material/rope/R, mob/living/human/H)
	if (!istype(R) || !istype(H) || !handled_here() || chafe < 0.05)
		return FALSE
	if (handling)
		return TRUE
	handling = TRUE
	H.visible_message(SPAN_NOTICE("[H] starts splicing new rope into the rigging of \the [src]."), SPAN_NOTICE("You start splicing the rigging."))
	var/done = hull_wait(H, HULL_SPLICE_TIME, src)
	handling = FALSE
	if (done && !QDELETED(src) && !QDELETED(R) && R.use(1))
		chafe = 0
		var/datum/craft/C = isturf(loc) ? craft_at(loc) : null
		if (C && C.ledger)
			C.sail_trim()
		to_chat(H, SPAN_NOTICE("The rigging runs free again."))
		hull_duty_done(H)
	return TRUE

// ---- The ship's work ----

// Every job she needs, worst first, as plain lines.
/// Returns the list of ship's work the hull needs, most pressing first.
/datum/hull_ledger/proc/duties()
	. = list()
	if (!craft)
		return
	if (holes > 0)
		. += "Patch [holes] hole\s in her hull: wood on the open water of a hole, a hammer in the other hand."
	if (water >= 1)
		. += "Bail or pump her bilge: [round(water)] bucketful\s, [hull_depth_name(depth())]. An empty bucket used on her planks bails."
	var/torn = 0
	var/chafed = 0
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/M = D.source
		if (!istype(M) || QDELETED(M) || !M.handled_here())
			continue
		if (M.torn)
			torn++
		if (M.chafe >= HULL_CHAFE_WORN)
			chafed++
	var/aback = sails_aback()
	if (aback)
		. += "Trim [aback] sail\s taken aback after coming about: click the mast."
	if (torn)
		. += "Mend [torn] torn sail\s: two pieces of cloth used on the mast."
	if (chafed)
		. += "Splice the rigging of [chafed] mast\s: a length of rope used on the mast."
	if (has_seams() && seams > HULL_SEAMS_FAIR + 0.01)
		. += "Caulk her seams, which are [seam_name()]: tarred oakum used on her planks, a chisel or hammer in the other hand."
	if (deck_dries() && deck_dry >= HULL_DECK_DRY_SHOW)
		. += "Swab her [deck_name()] deck: a mop or bucket with water in it used on her planks."
	if (fouls() && fouling >= HULL_FOUL_WEEDY)
		. += "Scrape her [fouling_name()] bottom: lay her in the shallows and work along her side with a shovel or a knife."

/// Returns the ship's work list as numbered HTML text.
/datum/hull_ledger/proc/duties_text()
	var/list/jobs = duties()
	if (!jobs.len)
		return "<b>The ship's work:</b> nothing needs doing. She is a tight ship."
	. = "<b>The ship's work</b>, most pressing first:"
	var/n = 0
	for (var/line in jobs)
		n++
		. += "<br>[n]. [line]"

// ---- What the Inspect ship window asks (hull_inspection.dm) ----

/// Returns the masts whose sails are handled from her deck, in the order of her drives.
/datum/hull_ledger/proc/duty_masts()
	. = list()
	if (!craft)
		return
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/M = D.source
		if (istype(M) && !QDELETED(M) && M.handled_here())
			. += M

/// Returns TRUE when this mast's rigging is chafed enough to want splicing.
/obj/structure/vehicleparts/movement/sail/proc/splice_due()
	return chafe >= HULL_CHAFE_WORN

/// Returns TRUE when her seams want caulking.
/datum/hull_ledger/proc/caulk_due()
	return has_seams() && seams > HULL_SEAMS_FAIR + 0.01

/// Returns TRUE when her deck wants swabbing.
/datum/hull_ledger/proc/swab_due()
	return deck_dries() && deck_dry >= HULL_DECK_DRY_SHOW

/// Returns TRUE when her bottom is foul enough to want scraping.
/datum/hull_ledger/proc/scrape_due()
	return fouls() && fouling >= HULL_FOUL_WEEDY

/// Returns TRUE when W holds water enough for one swab.
/proc/hull_swab_ready(obj/item/W)
	return W && W.reagents && W.reagents.has_reagent("water", HULL_SWAB_WATER)

#undef HULL_DECK_DRY_LIFE
#undef HULL_DECK_DRY_SHOW
#undef HULL_SWAB_TILES
#undef HULL_SWAB_WATER
#undef HULL_SWAB_TIME
#undef HULL_CHAFE_LIFE
#undef HULL_CHAFE_WORN
#undef HULL_CHAFE_WORN_PUSH
#undef HULL_CHAFE_PARTED_PUSH
#undef HULL_SPLICE_TIME
#undef HULL_CHAFE_WIND
#undef HULL_DUTY_MOOD
#undef HULL_DUTY_MOOD_GAP
