// Scuba diving (docs/river-flow.md, "Scuba"): the aqualung era.
//
// A dive mask and a scuba set (a steel cylinder with a regulator) on the back
// let a swimmer breathe under the water. They Dive from the open sea like a
// free diver (free_diving.dm), but breathe from the cylinder instead of
// holding their breath, and reach open water at any swimming skill; the deep
// still needs a hard suit. A calmer, better swimmer uses less air: about ten
// minutes from a full set at skill 100, fourteen at 200. Swim fins speed the
// swim and slow the walk.
//
// Breathing compressed air in open water loads the body with nitrogen. The
// shelf near the coast lets it go again, so a stop there on the way back is
// a safety stop. Surfacing straight from open water with a heavy load gives
// the bends: pain, failing strength, harm to the body and, at the worst, a
// collapse that can kill. Ascend Slowly makes the stop on the way up (20 to 60
// seconds by the load, shorter for a skilled swimmer) and always avoids it.
// Lying down helps the bends pass.
//
// The mix in the set changes this (dive_gas_mixes.dm): nitrox loads half the
// nitrogen, and helitrox lets a diver into the deep, where it loads helium
// that only open water lets go: a deep stop there before the shelf's safety
// stop. Ascend Slowly makes both stops.

#define SCUBA_AIR_PER_SECOND 3 // a full set (1800 air seconds) lasts ten minutes at skill 100
#define SCUBA_NITROGEN_OPEN 1.5 // load a second breathing in open water
#define SCUBA_NITROGEN_SHELF_RELEASE 1 // load released a second on the shelf
#define SCUBA_NITROGEN_MAX 300
#define SCUBA_BENDS_SAFE 60 // load a diver can surface with unharmed
#define SCUBA_BENDS_DECAY 0.5 // severity gone a second
#define SCUBA_BENDS_REST_DECAY 1.5 // ...lying down
#define SCUBA_BENDS_COLLAPSE 60
#define SCUBA_SLOW_ASCENT_MIN 20
#define SCUBA_SLOW_ASCENT_MAX 60
#define SCUBA_NITROGEN_NITROX 0.75 // nitrox: half the nitrogen of air
#define SCUBA_NITROGEN_HELITROX 1 // helitrox: less nitrogen than air
#define SCUBA_HELIUM_DEEP 1.5 // helium load a second breathing helitrox in the deep
#define SCUBA_HELIUM_RELEASE 1.5 // helium let go a second in open water or on the shelf
#define SCUBA_HELIUM_SAFE 30 // helium a diver can surface with unharmed
#define SCUBA_DEEP_STOP_MAX 90
#define SCUBA_HELIUM_HELIOX 2 // heliox: more helium, no nitrogen

/mob/living/human
	var/tmp/nitrogen_load = 0
	var/tmp/helium_load = 0 // from helitrox in the deep (dive_gas_mixes.dm)
	var/tmp/bends = 0 // severity of decompression sickness

/mob/living/human/persistence_runtime_var(key)
	return key == "nitrogen_load" || key == "helium_load" || ..()

// ---- Gear ----

/obj/item/clothing/mask/dive_mask
	name = "dive mask"
	desc = "A glass faceplate in a rubber skirt. With a scuba set on your back it lets you breathe and see under the water."
	icon = 'icons/obj/clothing/diving.dmi'
	icon_state = "dive_mask"
	item_state = "dive_mask"
	icon_override = 'icons/mob/diving.dmi'
	body_parts_covered = FACE|EYES
	w_class = ITEM_SIZE_SMALL

/obj/item/clothing/shoes/swim_fins
	name = "swim fins"
	desc = "Long rubber blades for the feet. They make swimming much faster and walking on land clumsy."
	icon = 'icons/obj/clothing/diving.dmi'
	icon_state = "swim_fins"
	item_state = "swim_fins"
	icon_override = 'icons/mob/diving.dmi'
	wade_mult = 0.6
	land_slowdown = 1.5
	w_class = ITEM_SIZE_NORMAL

/obj/item/pressure_tank/scuba
	name = "scuba set"
	desc = "A steel air cylinder on a harness, with a regulator and mouthpiece. Wear it on your back with a dive mask to breathe under the water. Refill it at a submarine's ballast station, a habitat module's core or a landed lander."
	icon = 'icons/obj/clothing/diving.dmi'
	icon_state = "scuba_set"
	item_icons = list(slot_back_str = 'icons/mob/diving.dmi')

// TRUE while mask and set with air let this person breathe under the water.
/// Returns TRUE when this human wears a working dive mask and scuba tank with air left.
/mob/living/human/proc/scuba_ready()
	if (pressure_suit_sealed())
		return FALSE
	var/obj/item/pressure_tank/scuba/A = back
	return istype(wear_mask, /obj/item/clothing/mask/dive_mask) && istype(A) && A.air_seconds > 0

// Air used a second: a better swimmer breathes calmer.
/// Returns how fast this human uses scuba air, lower with swimming skill.
/mob/living/human/proc/scuba_air_rate()
	return SCUBA_AIR_PER_SECOND * sqrt(100 / swimming_skill())

// One breath from the set on the seabed at T, and the nitrogen it brings.
/// Uses scuba air for one breath at turf T. Returns FALSE without a tank.
/mob/living/human/proc/scuba_breathe(turf/T)
	var/obj/item/pressure_tank/scuba/A = back
	if (!istype(A))
		return FALSE
	var/before = A.air_seconds
	A.air_seconds = max(0, A.air_seconds - scuba_air_rate())
	if (A.air_seconds <= 0)
		to_chat(src, SPAN_DANGER("The regulator wheezes dry: your set is empty! Hold your breath and get up!"))
	else if (pressure_crossed(before, A.air_seconds, 120))
		to_chat(src, SPAN_DANGER("Your set is almost empty. Head for the surface now."))
	else if (pressure_crossed(before, A.air_seconds, 450))
		to_chat(src, SPAN_WARNING("Your set is running low."))
	scuba_nitrogen_step(T)
	return TRUE

// Nitrogen builds in open water and leaves again on the shelf.
// Only breathing compressed air in open water adds nitrogen; a held breath
// adds none, while the shelf still releases the load.
/// Returns the sea zone this diver is in: their water storey's when they swim down the water storeys (T is then ignored), else that of the sunken hull deck at T.
/mob/living/human/proc/dive_zone(turf/T)
	var/obj/structure/loft/sea_water/W = sea_storey_under(src)
	return W ? sea_zone_for_storey(W.storey) : hull_depth_zone(T)

/// Updates this human's nitrogen and helium loads for one step at turf T.
/mob/living/human/proc/scuba_nitrogen_step(turf/T, breathing = TRUE)
	var/before = nitrogen_load
	var/zone = dive_zone(T)
	var/obj/item/pressure_tank/A = back
	var/mix = breathing && istype(A) ? A.gas_mix : DIVE_MIX_AIR
	// Saturated divers already hold all the gas they can (saturation_diving.dm).
	if (saturation_zone)
		return
	scuba_helium_step(zone, breathing && (mix == DIVE_MIX_HELITROX || mix == DIVE_MIX_HELIOX), mix == DIVE_MIX_HELIOX ? SCUBA_HELIUM_HELIOX : SCUBA_HELIUM_DEEP)
	if (zone >= SEA_ZONE_OPEN)
		if (!breathing)
			return
		var/rate = SCUBA_NITROGEN_OPEN
		if (mix == DIVE_MIX_NITROX)
			rate = SCUBA_NITROGEN_NITROX
		else if (mix == DIVE_MIX_HELITROX)
			rate = SCUBA_NITROGEN_HELITROX
		else if (mix == DIVE_MIX_HELIOX)
			rate = 0
		nitrogen_load = min(SCUBA_NITROGEN_MAX, nitrogen_load + rate)
		if (before < SCUBA_BENDS_SAFE && nitrogen_load >= SCUBA_BENDS_SAFE)
			to_chat(src, SPAN_WARNING("You have been down long enough to need a safety stop: come up slowly, or rest on the shelf first."))
	else if (nitrogen_load > 0)
		nitrogen_load = max(0, nitrogen_load - SCUBA_NITROGEN_SHELF_RELEASE)
		if (before >= SCUBA_BENDS_SAFE && nitrogen_load < SCUBA_BENDS_SAFE)
			to_chat(src, SPAN_NOTICE("You have waited out your safety stop on the shelf."))

// Helium builds breathing helitrox in the deep and leaves in open water or on the shelf.
/// Updates this human's helium load for one step in zone, loading it when breathing helitrox there.
/mob/living/human/proc/scuba_helium_step(zone, helitrox, rate = SCUBA_HELIUM_DEEP)
	var/before = helium_load
	if (zone >= SEA_ZONE_DEEP)
		if (!helitrox)
			return
		helium_load = min(SCUBA_NITROGEN_MAX, helium_load + rate)
		if (before < SCUBA_HELIUM_SAFE && helium_load >= SCUBA_HELIUM_SAFE)
			to_chat(src, SPAN_WARNING("The helium is building up in you: on the way back, stop in open water before the shelf."))
	else if (helium_load > 0)
		helium_load = max(0, helium_load - SCUBA_HELIUM_RELEASE)
		if (before >= SCUBA_HELIUM_SAFE && helium_load < SCUBA_HELIUM_SAFE)
			to_chat(src, SPAN_NOTICE("You have waited out your deep stop."))

// Breaking the surface with what is left of the nitrogen and helium.
/// Handles this human surfacing, checking for decompression sickness.
/mob/living/human/proc/scuba_surfaced()
	var/excess = max(0, nitrogen_load - SCUBA_BENDS_SAFE) + max(0, helium_load - SCUBA_HELIUM_SAFE)
	if (excess > 0)
		bends = min(SCUBA_NITROGEN_MAX, bends + excess)
		to_chat(src, SPAN_DANGER("A deep ache spreads through your joints. You came up too fast: you have the bends!"))
	nitrogen_load = 0
	helium_load = 0

/// Clears the nitrogen and helium loads after a slow ascent made the stops.
/mob/living/human/proc/scuba_stops_made()
	nitrogen_load = 0
	helium_load = 0

// Ascend Slowly: a safety stop on the way up, then the surface.
/// Makes this diver ascend slowly with a safety stop, avoiding the bends. Returns FALSE if not diving.
/mob/living/human/proc/scuba_slow_ascent()
	if (!free_diving)
		to_chat(src, SPAN_WARNING("You are not diving."))
		return FALSE
	var/seconds = clamp(round(nitrogen_load / 5 * 100 / swimming_skill()), SCUBA_SLOW_ASCENT_MIN, SCUBA_SLOW_ASCENT_MAX)
	// A deep stop for the helium first (dive_gas_mixes.dm).
	if (helium_load > 0)
		seconds += clamp(round(helium_load / 3 * 100 / swimming_skill()), 0, SCUBA_DEEP_STOP_MAX)
	// Only down the water storeys is there a way straight up (storey_sea_diving.dm).
	if (!sea_storey_under(src))
		return swim_to_surface(FALSE, TRUE)
	// The surface is this tile's own top.
	var/turf/T = get_turf(src)
	if (sea_storey_iced_over(T) || T.iscovered())
		to_chat(src, SPAN_WARNING("Ice or something floating closes the water above you. Swim clear of it first."))
		return FALSE
	visible_message(SPAN_NOTICE("[src] starts a slow ascent, breathing steadily."))
	to_chat(src, SPAN_NOTICE(helium_load > 0 ? "You rise slowly, with a deep stop and then a safety stop: about [seconds] seconds." : "You rise slowly, stopping to let your body clear: about [seconds] seconds."))
	if (!do_after(src, seconds SECONDS, src))
		return FALSE
	if (!free_diving)
		return FALSE
	return swim_to_surface(FALSE, TRUE)

/// Verb that swims up from the seabed with a safety stop so you do not get the bends.
/mob/living/human/verb/ascend_slowly_verb()
	set name = "Ascend Slowly"
	set desc = "Swim up from the seabed with a safety stop, so you do not get the bends."
	set category = "IC"
	scuba_slow_ascent()

// ---- The bends ----

/// Per tick update of the bends for this human, easing off when resting.
/mob/living/human/proc/bends_tick()
	if (bends <= 0 || stat == DEAD)
		bends = 0
		return
	var/resting = lying || istype(buckled, /obj/structure/bed)
	if (prob(8))
		to_chat(src, SPAN_WARNING(pick("Your joints ache deep inside.", "Your knees and elbows throb.", "Your skin itches and prickles.", "A wave of dizziness passes over you.")))
	if (islist(stats) && islist(stats["stamina"]))
		stats["stamina"][1] = max(0, stats["stamina"][1] - bends / 30)
	adjustBruteLoss(bends / 100)
	if (bends >= SCUBA_BENDS_COLLAPSE && !resting && prob(10))
		to_chat(src, SPAN_DANGER("Your legs give way!"))
		Weaken(3)
	bends = max(0, bends - (resting ? SCUBA_BENDS_REST_DECAY : SCUBA_BENDS_DECAY))
	if (!bends)
		to_chat(src, SPAN_NOTICE("The ache in your joints is gone."))

#undef SCUBA_AIR_PER_SECOND
#undef SCUBA_NITROGEN_OPEN
#undef SCUBA_NITROGEN_SHELF_RELEASE
#undef SCUBA_NITROGEN_MAX
#undef SCUBA_BENDS_SAFE
#undef SCUBA_BENDS_DECAY
#undef SCUBA_BENDS_REST_DECAY
#undef SCUBA_BENDS_COLLAPSE
#undef SCUBA_SLOW_ASCENT_MIN
#undef SCUBA_SLOW_ASCENT_MAX
#undef SCUBA_NITROGEN_NITROX
#undef SCUBA_NITROGEN_HELITROX
#undef SCUBA_HELIUM_DEEP
#undef SCUBA_HELIUM_RELEASE
#undef SCUBA_HELIUM_SAFE
#undef SCUBA_DEEP_STOP_MAX
#undef SCUBA_HELIUM_HELIOX
