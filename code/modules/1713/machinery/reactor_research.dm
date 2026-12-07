// Research reactors and isotope production (PR 7 of the nuclear and steam
// power plan).
//
// A pool-type research reactor makes little heat - its pool carries it away
// by itself, so it cannot overheat - but its core is a strong source of
// neutrons. Lower an irradiation capsule into the pool beside the core and
// the running reactor turns its contents into an isotope heat source: a small
// shielded core that adds steady power to a radioisotope generator.
// Its enriched fuel lasts eighteen months of full-power running.

#define ISOTOPE_EXPOSURE 36000 // kW-seconds of core power a capsule needs: half an hour at full power
#define RESEARCH_REACTOR_CAPSULES 2 // capsules the pool holds at once

/obj/structure/reactor_core/research
	name = "research reactor"
	desc = "A small reactor core at the bottom of a deep open pool, with control rod drives on a bridge above it. The pool carries away its heat by itself, so it cannot overheat, and its neutrons can be put to work: lower irradiation capsules beside the core to make isotopes."
	icon_state = "research_reactor"
	base_state = "research_reactor"
	rated_heat = 20
	slots = 4
	fuel_type = /obj/item/reactor_fuel_element/research
	online_refuel = FALSE
	air_cooling = 25 // the pool
	meltdown_reach = 1

/// Returns the irradiation capsules hanging in the pool.
/obj/structure/reactor_core/research/proc/capsules()
	. = list()
	for (var/obj/item/irradiation_capsule/C in contents)
		. += C

/obj/structure/reactor_core/research/irradiate(seconds)
	if (power <= 0)
		return
	for (var/obj/item/irradiation_capsule/C in contents)
		C.expose(power * seconds)

/obj/structure/reactor_core/research/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/irradiation_capsule))
		var/list/held = capsules()
		if (held.len >= RESEARCH_REACTOR_CAPSULES)
			to_chat(user, SPAN_WARNING("Both irradiation positions are taken."))
			return
		if (!user.unEquip(W, FALSE, src))
			return
		W.forceMove(src)
		user.visible_message(SPAN_NOTICE("[user] lowers \a [W] into \the [src]'s pool."), SPAN_NOTICE("You lower \the [W] beside the core."))
		return
	return ..()

/obj/structure/reactor_core/research/verb/lift_capsules()
	set name = "Lift Out Capsules"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated())
		return
	var/list/held = capsules()
	if (!held.len)
		to_chat(L, SPAN_WARNING("No capsule hangs in the pool."))
		return
	for (var/obj/item/irradiation_capsule/C in held)
		C.release(get_turf(src))
	to_chat(L, SPAN_NOTICE("You lift [held.len] capsule\s out of the pool."))

/obj/structure/reactor_core/research/examine(mob/user, distance)
	..(user, distance)
	if (melted)
		return
	for (var/obj/item/irradiation_capsule/C in capsules())
		to_chat(user, SPAN_NOTICE("A capsule hangs beside the core, [C.progress_text()]."))

/obj/item/reactor_fuel_element/research
	name = "research reactor fuel element"
	desc = "A slim steel-clad rod of enriched uranium in zirconium hydride, for a research reactor."
	icon_state = "triga_element"
	base_state = "triga_element"
	life = 46656000 // eighteen months of full power
	fuel_left = 46656000

//////////////////////////////////////////////////////////////////////////////
// Irradiation

/obj/item/irradiation_capsule
	name = "irradiation capsule"
	desc = "A sealed aluminium capsule packed with target material, with a hook eye for lowering it into a research reactor's pool. Half an hour beside a core at full power turns it into an isotope heat source."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "irradiation_capsule"
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE
	var/exposure = 0 // kW-seconds received

/obj/item/irradiation_capsule/after_load()
	. = ..()
	exposure = clamp(exposure, 0, ISOTOPE_EXPOSURE)

/// Returns how far along the capsule is, as text.
/obj/item/irradiation_capsule/proc/progress_text()
	return exposure >= ISOTOPE_EXPOSURE ? "done" : "[round(100 * exposure / ISOTOPE_EXPOSURE)]% irradiated"

/// Adds amount kW-seconds of exposure.
/obj/item/irradiation_capsule/proc/expose(amount)
	exposure = min(ISOTOPE_EXPOSURE, exposure + max(0, amount))

/// Takes the capsule out of the pool at T: a finished one comes out as a heat source.
/obj/item/irradiation_capsule/proc/release(turf/T)
	if (exposure >= ISOTOPE_EXPOSURE)
		new /obj/item/isotope_heat_source(T)
		qdel(src)
		return
	forceMove(T)

/obj/item/irradiation_capsule/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It is [progress_text()]."))

/obj/item/isotope_heat_source
	name = "isotope heat source"
	desc = "A small, dense, shielded capsule of freshly made isotope, warm to the touch. Fit it into a radioisotope generator to add to its steady power."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "isotope_heat_source"
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE

#undef ISOTOPE_EXPOSURE
#undef RESEARCH_REACTOR_CAPSULES
