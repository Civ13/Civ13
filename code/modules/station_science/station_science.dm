// ============================================================
// Station science (Station Crew plan, wave 2)
// ------------------------------------------------------------
// Kept small: the station earns research points, and enough of them raise its
// research tier, which opens better crates at the order console
// (station_cargo.dm, the pack table's tier column).
//
// Points come from two places:
// - each batch the microgravity lab (space/orbit_lab.dm) turns out;
// - things fed to a research analyser, which takes them apart to study them:
//   electronics, circuits, rough diamonds and trauma kits.
// Nothing ticks.
// ============================================================

#define SCIENCE_LAB_BATCH 10 // points for each microgravity lab batch

/datum/station_science
	var/points = 0
	var/list/log = list()

/// Returns the station's science office, made on first use.
/proc/station_science()
	var/static/datum/station_science/office
	if (!office)
		office = new
	return office

/// Returns the points each research tier needs, lowest first. Tier 0 needs none.
/proc/station_science_tiers()
	return list(100, 300)

/// Returns the research tier the station has reached.
/datum/station_science/proc/tier()
	. = 0
	for (var/need in station_science_tiers())
		if (points < need)
			return
		.++

/// Adds points for why, and says so when they open a new tier.
/datum/station_science/proc/credit(amount, why)
	if (amount <= 0)
		return
	var/before = tier()
	points += amount
	log += "[why]: [amount] point\s."
	if (log.len > 10)
		log.Cut(1, 2)
	if (tier() > before)
		log += "Research tier [tier()] reached: new crates at the order console."
		for (var/obj/structure/research_analyser/A in world_research_analysers())
			A.visible_message(SPAN_NOTICE("\The [A] chimes: research tier [tier()] reached. New crates are open at the order console."))

/// Returns the research analysers on the map.
/proc/world_research_analysers()
	var/static/list/analysers = list()
	return analysers

/// Hook from the microgravity lab: a batch of goods came out.
/proc/station_science_batch(obj/structure/lab, goods)
	station_science().credit(SCIENCE_LAB_BATCH, "Microgravity lab: [goods]")

/// Returns the points a research analyser gives for taking A apart, or 0 when it has nothing to teach.
/proc/station_science_value(obj/item/A)
	var/count = 1
	if (istype(A, /obj/item/stack))
		var/obj/item/stack/S = A
		count = S.amount
	if (istype(A, /obj/item/integrated_circuit))
		return 15
	if (istype(A, /obj/item/stack/material/electronics))
		return 3 * count
	if (istype(A, /obj/item/stack/ore/diamond))
		return 20 * count
	if (istype(A, /obj/item/stack/medical/advanced/bruise_pack))
		return 1 * count
	return 0

/obj/structure/research_analyser
	name = "research analyser"
	desc = "A bench of scanners and probes that takes things apart to learn from them. Feed it electronics, circuits, rough diamonds or trauma kits to earn the station research points."
	icon = 'icons/obj/computers.dmi'
	icon_state = "research_on"
	anchored = TRUE
	density = TRUE
	flammable = FALSE

/obj/structure/research_analyser/New()
	..()
	var/list/all = world_research_analysers()
	all |= src

/obj/structure/research_analyser/Destroy()
	var/list/all = world_research_analysers()
	all -= src
	return ..()

/obj/structure/research_analyser/attackby(obj/item/W, mob/user)
	var/value = station_science_value(W)
	if (value <= 0)
		to_chat(user, SPAN_WARNING("\The [src] can learn nothing from \the [W]."))
		return
	if (!user.unEquip(W, FALSE, src))
		return
	var/what = W.name
	qdel(W)
	station_science().credit(value, "Analysed [what]")
	user.visible_message(SPAN_NOTICE("[user] feeds \the [what] into \the [src]."), SPAN_NOTICE("\The [src] takes \the [what] apart: [value] research point\s."))

/obj/structure/research_analyser/attack_hand(mob/user)
	var/datum/station_science/office = station_science()
	var/list/tiers = station_science_tiers()
	var/next = office.tier() < tiers.len ? " Next tier at [tiers[office.tier() + 1]] points." : ""
	var/list/lines = list("Research points: [office.points]. Tier [office.tier()].[next]")
	lines += office.log
	to_chat(user, SPAN_NOTICE(jointext(lines, "<br>")))

/obj/structure/research_analyser/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	to_chat(user, SPAN_NOTICE("The station has [station_science().points] research points, tier [station_science().tier()]."))

#undef SCIENCE_LAB_BATCH
