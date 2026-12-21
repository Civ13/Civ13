// Era medicine phase 4 (docs/era-medicine.md): stomach samples.
// - Vomit keeps a record of the swallowed poisons it brought up, and whether
//   the person who threw it up carries intestinal worms.
// - An empty open glass container used on vomit scoops up a stomach sample
//   (the "stomach_sample" reagent, which carries that record as data).
// - Spun in a powered laboratory centrifuge, a stomach sample prints a
//   stomach test report naming the poisons and confirming worms.

#define STOMACH_SAMPLE_UNITS 5

/obj/effect/decal/cleanable/vomit/var/list/stomach_sample = null // poison id = units
/obj/effect/decal/cleanable/vomit/var/sample_worms = FALSE
/obj/effect/decal/cleanable/vomit/var/sample_donor = null

/datum/reagent/stomach_sample
	name = "Stomach sample"
	id = "stomach_sample"
	description = "Vomit scooped up for a laboratory test. Spin it in a centrifuge."
	taste_description = "sick"
	reagent_state = LIQUID
	color = "#8a8a3a"

// Called from throw_up() before the stomach empties: record what comes up in
// the newest pool of vomit on the turf.
/// Leaves a vomit sample holding stomach contents on turf T and returns it.
/mob/living/human/proc/leave_stomach_sample(turf/T)
	if (!istype(T))
		return null
	var/obj/effect/decal/cleanable/vomit/V
	for (var/obj/effect/decal/cleanable/vomit/each in storey_contents(T, src))
		V = each
	if (!V)
		return null
	V.sample_donor = real_name || name
	V.sample_worms = disease && disease_type == "worms"
	V.stomach_sample = list()
	if (ingested)
		for (var/datum/reagent/R in ingested.reagent_list)
			if (R.volume > 0 && medicine_is_poison(R))
				V.stomach_sample[R.id] = R.volume
	return V

// Called from the vomit's attackby(): TRUE when the click took a sample.
/// Scoops a stomach sample from the vomit into the empty open container W held by user. Returns TRUE on success.
/obj/effect/decal/cleanable/vomit/proc/take_stomach_sample(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/reagent_containers/glass) || istype(W, /obj/item/weapon/reagent_containers/glass/extraction_kit))
		return FALSE
	var/obj/item/weapon/reagent_containers/glass/G = W
	if (!G.is_open_container() || !G.reagents || G.reagents.total_volume > 0)
		return FALSE
	var/list/data = list("donor" = sample_donor, "worms" = sample_worms, "poisons" = stomach_sample ? stomach_sample.Copy() : list())
	if (!G.reagents.add_reagent("stomach_sample", STOMACH_SAMPLE_UNITS, data))
		return FALSE
	G.update_icon()
	to_chat(user, SPAN_NOTICE("You scoop a stomach sample into \the [G]."))
	qdel(src)
	return TRUE

/// Returns the lab report text for the stomach sample in sample, or null.
/proc/stomach_lab_report(datum/reagents/sample)
	if (!sample)
		return null
	var/datum/reagent/stomach_sample/S = locate() in sample.reagent_list
	if (!S)
		return null
	var/list/data = islist(S.data) ? S.data : list()
	var/donor = data["donor"] || "unknown"
	var/list/found = list()
	var/list/poisons = data["poisons"]
	if (islist(poisons))
		for (var/id in poisons)
			var/datum/reagent/R = chemical_reagents_list[id]
			if (R && id != "worm_eggs")
				found += "[R.name]: [round(poisons[id], 0.1)] units swallowed and not yet absorbed"
	var/list/lines = list()
	lines += found.len ? "Poisons found:<br>[jointext(found, "<br>")]" : "No poison in the stomach."
	var/worms = data["worms"] || (islist(poisons) && poisons["worm_eggs"])
	lines += worms ? "Illness confirmed: intestinal worms." : "No worms found."
	return "<b>Stomach test</b>: sample from [donor]<br>[jointext(lines, "<br>")]"

/// Prints a stomach test report from the centrifuge contents. Returns the paper, or null if there is nothing to report.
/obj/structure/centrifuge/proc/print_stomach_report()
	var/text = stomach_lab_report(reagents)
	if (!text)
		return null
	var/obj/item/weapon/paper/report = new /obj/item/weapon/paper(get_turf(src))
	report.name = "stomach test report"
	report.info = text
	report.update_icon()
	justice_forensic_evidence(report, "stomach test") // faction_witness.dm: court evidence
	visible_message(SPAN_NOTICE("\The [src] prints a stomach test report."))
	return report

#undef STOMACH_SAMPLE_UNITS
