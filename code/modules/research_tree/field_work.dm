// ============================================================
// Research Tree - field work for late nodes (Val, 2026-11-12)
// ------------------------------------------------------------
// On book-research worlds, late nodes can be advanced by doing things out in
// the world, not only by standing at a bench. A character's practical
// experience (shots fired, time flown, surgery done...) is counted on the
// character. When someone with enough of it stands at a bench working on a
// matching subject, the experience is written into the book as a share of
// the node, once per book. Bench study alone still finishes any node, and
// late bench study is faster than before now that field work exists.
// ============================================================

// Late nodes (this era tier and up) are studied faster at the bench.
#define FIELD_WORK_MIN_TIER 5
#define LATE_BENCH_RATE 1.5

// activity id => what one unit of it is, for messages and the windows.
var/global/list/field_activities = field_activities_table()
/// Returns the table of field work activities and their descriptions.
/proc/field_activities_table()
	return list(
	"shots" = "shots fired from a firearm",
	"flight" = "seconds flown as a pilot",
	"surgery" = "surgery steps completed",
	"diagnosis" = "sick patients diagnosed with a doctor's handbook",
	"reactions" = "syntheses run at a reaction bench",
	"samples" = "survey samples analysed at a mission console",
	"meteorite_analysis" = "lunar or Martian meteorites analysed at a mission console",
	"winter_over" = "winters kept at a polar research station",
	"ice_core" = "ice cores drilled from below 1,000 m",
	"harvests" = "crops harvested",
	"forage" = "finds made foraging",
	"butchering" = "animals butchered",
	"mining" = "ore veins struck while mining",
	"smelting" = "ore or metal smelted in a bloomery, blast furnace, kiln or tatara",
	"firing" = "pieces of clay or loads of glass sand fired in an oven",
	"deed:municipal_survey" = "municipal wells surveyed",
	"deed:municipal_filter" = "municipal well filters fitted",
	"deed:municipal_trial" = "municipal well filters tested on foul water")

// experiment id => list(node id, activity, amount needed, share of the node, what to do)
var/global/list/field_experiments = field_experiments_table()

// Built in a proc: the engine puts every initialised global into one proc
// with a size limit, and this list is large.
/// Returns the table of field experiments with their node, activity, target and description.
/proc/field_experiments_table()
	return list(
	"polar_programme_winter" = list("polar_programme", "winter_over", 1, 0.3, "Keep a polar station through a winter"),
	"polar_programme_cores" = list("polar_programme", "ice_core", 5, 0.2, "Drill 5 ice cores from below 1,000 m"),
	"polar_programme_meteorite" = list("polar_programme", "meteorite_analysis", 1, 0.2, "Analyse a lunar or Martian meteorite at a mission console"),
	"emergency_medicine_theatre" = list("emergency_medicine", "surgery", 15, 0.3, "Complete 15 surgery steps"),
	"emergency_medicine_cases" = list("emergency_medicine", "diagnosis", 6, 0.2, "Diagnose 6 sick patients with a doctor's handbook"),
	"soil_science_harvests" = list("soil_science", "harvests", 40, 0.4, "Harvest 40 crops"),
	"crop_breeding_harvests" = list("crop_breeding", "harvests", 80, 0.4, "Harvest 80 crops"),
	"support_weapons_gunnery" = list("support_weapons", "shots", 80, 0.35, "Fire 80 shots from firearms"),
	"guided_weapons_gunnery" = list("guided_weapons", "shots", 120, 0.3, "Fire 120 shots from firearms"),
	"cartridge_ammo_range" = list("cartridge_ammo", "shots", 30, 0.35, "Fire 30 shots from firearms"),
	"pharmacology_bench" = list("pharmacology", "reactions", 5, 0.35, "Run 5 syntheses at a reaction bench"),
	"pharmacology_cases" = list("pharmacology", "diagnosis", 2, 0.2, "Diagnose 2 sick patients with a doctor's handbook"),
	"selfloading_firearms_range" = list("selfloading_firearms", "shots", 60, 0.35, "Fire 60 shots from firearms"),
	"mechanized_war_gunnery" = list("mechanized_war", "shots", 80, 0.25, "Fire 80 shots from firearms"),
	"automatic_weapons_range" = list("automatic_weapons", "shots", 120, 0.35, "Fire 120 shots from firearms"),
	"modern_armor_trials" = list("modern_armor", "shots", 100, 0.3, "Fire 100 shots from firearms"),
	"modern_medicine_theatre" = list("modern_medicine", "surgery", 12, 0.3, "Complete 12 surgery steps"),
	"modern_medicine_bench" = list("modern_medicine", "reactions", 10, 0.25, "Run 10 syntheses at a reaction bench"),
	"public_health_cases" = list("public_health", "diagnosis", 6, 0.4, "Diagnose 6 sick patients with a doctor's handbook"),
	"synthetics_bench" = list("synthetics", "reactions", 8, 0.35, "Run 8 syntheses at a reaction bench"),
	"aviation_rocketry_hours" = list("aviation_rocketry", "flight", 120, 0.4, "Fly an aircraft for 2 minutes"),
	"rotorcraft_hours" = list("rotorcraft", "flight", 150, 0.4, "Fly an aircraft for 2 and a half minutes"),
	"naval_aviation_hours" = list("naval_aviation", "flight", 180, 0.4, "Fly an aircraft for 3 minutes"),
	"missiles_hours" = list("missiles", "flight", 150, 0.2, "Fly an aircraft for 2 and a half minutes"),
	"missiles_gunnery" = list("missiles", "shots", 100, 0.2, "Fire 100 shots from firearms"),
	"rocketry_hours" = list("rocketry", "flight", 240, 0.3, "Fly an aircraft for 4 minutes"),
	"planetary_survey_samples" = list("planetary_survey", "samples", 2, 0.5, "Analyse 2 survey samples at a mission console"),
	"crewed_flight_samples" = list("crewed_flight", "samples", 4, 0.35, "Analyse 4 survey samples at a mission console"),
	"crewed_flight_hours" = list("crewed_flight", "flight", 300, 0.2, "Fly an aircraft for 5 minutes"),
	"orbital_flight_samples" = list("orbital_flight", "samples", 6, 0.3, "Analyse 6 survey samples at a mission console"),
	"sealed_habitats_samples" = list("sealed_habitats", "samples", 6, 0.3, "Analyse 6 survey samples at a mission console"),
	"life_support_bench" = list("life_support", "reactions", 15, 0.3, "Run 15 syntheses at a reaction bench"),
	"pressure_suits_hours" = list("pressure_suits", "flight", 360, 0.25, "Fly an aircraft for 6 minutes"),
	"off_world_mining_samples" = list("off_world_mining", "samples", 8, 0.3, "Analyse 8 survey samples at a mission console"),
	"surface_vehicles_samples" = list("surface_vehicles", "samples", 8, 0.25, "Analyse 8 survey samples at a mission console"),
	"local_resources_samples" = list("local_resources", "samples", 10, 0.25, "Analyse 10 survey samples at a mission console"),
	"local_resources_bench" = list("local_resources", "reactions", 20, 0.2, "Run 20 syntheses at a reaction bench"),
	"uav_drones_hours" = list("uav_drones", "flight", 300, 0.3, "Fly an aircraft for 5 minutes"),
	// First nodes with nothing before them (practice_work.dm covers the rest).
	"basic_tools_forage" = list("basic_tools", "forage", 8, 0.4, "Forage 8 finds from the ground"),
	"primitive_construction_forage" = list("primitive_construction", "forage", 6, 0.3, "Forage 6 finds from the ground"),
	"pottery_storage_forage" = list("pottery_storage", "forage", 6, 0.3, "Forage 6 finds from the ground"),
	"weaving_forage" = list("weaving", "forage", 8, 0.4, "Forage 8 finds from the ground"),
	"herbalism_forage" = list("herbalism", "forage", 10, 0.4, "Forage 10 finds from the ground"),
	"basic_agriculture_forage" = list("basic_agriculture", "forage", 12, 0.4, "Forage 12 finds from the ground"),
	"stone_arms_butchering" = list("stone_arms", "butchering", 2, 0.4, "Butcher 2 animals"),
	"archery_butchering" = list("archery", "butchering", 3, 0.4, "Butcher 3 animals"),
	"padded_armor_butchering" = list("padded_armor", "butchering", 2, 0.4, "Butcher 2 animals"),
	// Natural Science from mining, smelting and firing (natural_science_work.dm).
	"early_cells_mining" = list("early_cells", "mining", 4, 0.15, "Strike 4 ore veins while mining"),
	"glassworking_firing" = list("glassworking", "firing", 6, 0.15, "Fire 6 pieces of clay or loads of glass sand in an oven"),
	"optics_instruments_firing" = list("optics_instruments", "firing", 12, 0.15, "Fire 12 pieces of clay or loads of glass sand in an oven"),
	"gunpowder_mining" = list("gunpowder", "mining", 8, 0.15, "Strike 8 ore veins while mining"),
	"steelmaking_smelting" = list("steelmaking", "smelting", 40, 0.15, "Smelt 40 ore or metal"),
	"galvanic_cells_mining" = list("galvanic_cells", "mining", 12, 0.15, "Strike 12 ore veins while mining"),
	"combustion_reactions" = list("combustion", "reactions", 6, 0.1, "Run 6 syntheses at a reaction bench"),
	"combustion_smelting" = list("combustion", "smelting", 60, 0.05, "Smelt 60 ore or metal"),
	"alloys_smelting" = list("alloys", "smelting", 120, 0.25, "Smelt 120 ore or metal"),
	"alloys_mining" = list("alloys", "mining", 20, 0.15, "Strike 20 ore veins while mining"),
	"municipal_survey" = list("municipal_water", "deed:municipal_survey", 1, 0.1, "Survey a municipal well"),
	"municipal_filter" = list("municipal_water", "deed:municipal_filter", 1, 0.15, "Fit a municipal filter to a hand-pumped well"),
	"municipal_trial" = list("municipal_water", "deed:municipal_trial", 1, 0.2, "Draw a full treated batch from a surveyed, fouled well"),
	"municipal_replicate" = list("municipal_water", "deed:municipal_trial", 3, 0.1, "One operator completes trials at three separate wells"))

#define FIELD_EXP_NODE 1
#define FIELD_EXP_ACTIVITY 2
#define FIELD_EXP_NEEDED 3
#define FIELD_EXP_SHARE 4
#define FIELD_EXP_TEXT 5
// Subjects named in one "that counts" line.
#define FIELD_COUNTED_SHOWN 3
// Recipes named under a "make N things" row.
#define FIELD_EXAMPLES_SHOWN 8

/mob/living/human
	var/list/field_work = null // activity id => amount done, capped at the most any experiment needs
	var/tmp/field_last_patient = null // the same patient twice in a row teaches nothing

/obj/item/weapon/book
	var/research_fieldwork = "" // "experiment_a;experiment_b" already written into this book

// The most of an activity any experiment asks for; counting stops there.
var/global/list/field_activity_caps = null

/// Returns the cap on the given field activity from all experiments.
/proc/field_activity_cap(activity)
	build_practice_experiments()
	if (!field_activity_caps)
		field_activity_caps = list()
		for (var/id in field_experiments)
			var/list/E = field_experiments[id]
			field_activity_caps[E[FIELD_EXP_ACTIVITY]] = max(field_activity_caps[E[FIELD_EXP_ACTIVITY]] || 0, E[FIELD_EXP_NEEDED])
	return field_activity_caps[activity] || 0

// Experiments that advance a node.
/// Returns the field experiments tied to node_id.
/proc/node_field_experiments(node_id)
	build_practice_experiments()
	var/list/result = list()
	for (var/id in field_experiments)
		var/list/E = field_experiments[id]
		if (E[FIELD_EXP_NODE] == node_id)
			result += id
	return result

/// Returns how much field work this mob has done in activity.
/mob/living/human/proc/field_work_amount(activity)
	if (!islist(field_work))
		return 0
	var/value = field_work[activity]
	return isnum(value) ? max(0, value) : 0

// Bench study rate for a node: late nodes are quicker on book-research worlds.
/// Returns the bench research rate for node N, boosted for late eras.
/proc/late_bench_rate(datum/research_node/N)
	return (N && N.era_tier >= FIELD_WORK_MIN_TIER) ? LATE_BENCH_RATE : 1

// Called from the systems themselves whenever someone does the activity.
/// Records amount of field work in activity for user. Returns FALSE when it does not count.
/proc/note_field_work(mob/user, activity, amount = 1)
	var/mob/living/human/H = user
	if (activity == "harvests")
		accolade_meet_mob(H, "farmer") // a crop harvest (farming.dm); accolades.dm
	if (!istype(H) || H.stat == DEAD || amount <= 0 || !map || !map.book_research_enabled())
		return FALSE
	note_research_event(H, activity, null, amount)
	var/cap = field_activity_cap(activity)
	if (!cap)
		return FALSE
	var/before = H.field_work_amount(activity)
	if (before >= cap)
		return FALSE
	var/after = min(cap, before + amount)
	if (!islist(H.field_work))
		H.field_work = list()
	H.field_work[activity] = after
	// Things made by hand say each time that they counted, and towards what.
	var/list/counted = list()
	var/told = findtext(activity, "craft:") == 1 || findtext(activity, "deed:") == 1
	// Tell the character when their experience becomes worth reporting.
	for (var/id in field_experiments)
		var/list/E = field_experiments[id]
		if (E[FIELD_EXP_ACTIVITY] != activity || E[FIELD_EXP_NEEDED] <= before)
			continue
		if (E[FIELD_EXP_NEEDED] > after)
			var/datum/research_node/later = get_research_node(E[FIELD_EXP_NODE])
			if (told && later && !H.knows_recipe_node(later.id) && H.knows_research_prereqs(later.id))
				counted += "<b>[later.name]</b> ([after] of [E[FIELD_EXP_NEEDED]])"
			continue
		var/datum/research_node/N = get_research_node(E[FIELD_EXP_NODE])
		// Only nodes this character could research now, so practice does not
		// announce every node further down the tree.
		if (N && !H.knows_recipe_node(N.id) && H.knows_research_prereqs(N.id))
			to_chat(H, SPAN_NOTICE("Your experience would help a scholar researching <b>[N.name]</b>. Stand at their research bench to have it written into the book."))
	if (counted.len)
		var/more = counted.len > FIELD_COUNTED_SHOWN ? " and [counted.len - FIELD_COUNTED_SHOWN] more" : ""
		counted.Cut(min(counted.len, FIELD_COUNTED_SHOWN) + 1)
		to_chat(H, SPAN_NOTICE("That counts towards researching [english_list(counted)][more]. When you have enough, stand at a research bench working on it."))
	return TRUE

// A doctor's diagnosis counts once per patient in a row.
/// Records that user diagnosed patient as field work. Returns FALSE when it does not count.
/proc/note_field_diagnosis(mob/user, mob/patient)
	var/mob/living/human/H = user
	if (!istype(H) || !patient || patient == user)
		return FALSE
	var/who = "\ref[patient]"
	if (H.field_last_patient == who)
		return FALSE
	H.field_last_patient = who
	return note_field_work(H, "diagnosis")

/// Returns the list of valid field experiment ids this book has recorded.
/obj/item/weapon/book/proc/field_work_list()
	var/list/result = list()
	if (istext(research_fieldwork) && length(research_fieldwork))
		for (var/id in splittext(research_fieldwork, ";"))
			if (id in field_experiments)
				result |= id
	return result

/// Returns TRUE when this book has recorded the field experiment experiment_id.
/obj/item/weapon/book/proc/has_field_work(experiment_id)
	return experiment_id in field_work_list()

/// Returns the points the field experiment experiment_id writes into a book.
/proc/field_work_points(experiment_id)
	var/list/E = field_experiments[experiment_id]
	var/datum/research_node/N = E ? get_research_node(E[FIELD_EXP_NODE]) : null
	return N ? max(1, round(N.cost_ticks * E[FIELD_EXP_SHARE])) : 0

// Writes one experiment into the book. Returns the points added, or 0.
/// Records the field experiment experiment_id in this book and adds its share of research work. Returns the points gained, or 0.
/obj/item/weapon/book/proc/record_field_work(experiment_id, mob/living/human/contributor = null)
	var/list/E = field_experiments[experiment_id]
	if (!E || has_field_work(experiment_id) || has_research_chapter(E[FIELD_EXP_NODE]))
		return 0
	var/datum/research_node/N = get_research_node(E[FIELD_EXP_NODE])
	if (!N)
		return 0
	var/list/done = field_work_list()
	done += experiment_id
	research_fieldwork = jointext(done, ";")
	var/points = field_work_points(experiment_id)
	add_research_work(N.id, points, FALSE, null, contributor)
	return points

// A finished chapter no longer needs its field work remembered.
/// Removes this book's recorded field work for the experiments tied to node_id.
/obj/item/weapon/book/proc/clear_field_work(node_id)
	var/list/kept = list()
	for (var/id in field_work_list())
		var/list/E = field_experiments[id]
		if (E[FIELD_EXP_NODE] != node_id)
			kept += id
	research_fieldwork = jointext(kept, ";")

// Each bench tick: anyone standing at the bench with enough experience has it
// written into the book. No scholarship is needed to report what you did.
/// Credits any completed field work from people at the bench into the placed book. Returns TRUE when anything was credited.
/obj/structure/research_bench/proc/credit_field_work()
	var/obj/item/weapon/book/B = placed_book()
	if (!B || !assigned_node || B.has_research_chapter(assigned_node))
		return FALSE
	var/list/open = list()
	for (var/id in node_field_experiments(assigned_node))
		if (!B.has_field_work(id))
			open += id
	if (!open.len)
		return FALSE
	var/datum/research_node/N = get_research_node(assigned_node)
	var/credited = FALSE
	for (var/mob/living/human/H in range(BOOK_RESEARCH_REACH, src))
		if (H.stat != CONSCIOUS || !isturf(H.loc) || !H.research_presence())
			continue
		for (var/id in open.Copy())
			var/list/E = field_experiments[id]
			if (H.field_work_amount(E[FIELD_EXP_ACTIVITY]) < E[FIELD_EXP_NEEDED])
				continue
			var/points = B.record_field_work(id, H)
			if (!points)
				continue
			open -= id
			credited = TRUE
			H.gain_active_scholarship(assigned_node, points, "field:[id]")
			var/finished = B.has_research_chapter(assigned_node)
			for (var/mob/living/human/V in viewers(world.view, src))
				to_chat(V, SPAN_NOTICE("[V == H ? "Your" : "[H.name]'s"] field work is written into [B]: <b>[N.name]</b> advances by [points] points[finished ? " and the chapter is finished. It can now be studied" : ""]."))
			if (finished)
				B.clear_field_work(assigned_node)
				return TRUE
	return credited

// Rows for the research windows: each experiment, whether the book has it,
// and how far the viewer's own experience goes.
/// Builds the interface rows describing node_id's field experiments and their status for H.
/obj/structure/research_bench/proc/field_work_rows(mob/living/human/H, node_id)
	var/list/rows = list()
	if (!book_mode())
		return rows
	var/obj/item/weapon/book/B = placed_book()
	for (var/id in node_field_experiments(node_id))
		var/list/E = field_experiments[id]
		// "Make N things taught by P" names what P teaches.
		var/list/examples = list()
		var/activity = E[FIELD_EXP_ACTIVITY]
		if (findtext(activity, "craft:") == 1)
			var/list/names = get_node_recipe_names(copytext(activity, 7))
			if (islist(names))
				examples = names.Copy(1, min(names.len, FIELD_EXAMPLES_SHOWN) + 1)
				if (names.len > FIELD_EXAMPLES_SHOWN)
					examples += "[names.len - FIELD_EXAMPLES_SHOWN] more"
		rows += list(list(
			"label" = E[FIELD_EXP_TEXT],
			"examples" = examples,
			"percent" = round(E[FIELD_EXP_SHARE] * 100),
			"points" = field_work_points(id),
			"done" = (B && B.has_field_work(id)) ? 1 : 0,
			"have" = H ? min(E[FIELD_EXP_NEEDED], H.field_work_amount(E[FIELD_EXP_ACTIVITY])) : 0,
			"needed" = E[FIELD_EXP_NEEDED]))
	return rows

#undef FIELD_EXP_NODE
#undef FIELD_EXP_ACTIVITY
#undef FIELD_EXP_NEEDED
#undef FIELD_EXP_SHARE
#undef FIELD_EXP_TEXT
#undef FIELD_COUNTED_SHOWN
#undef FIELD_EXAMPLES_SHOWN
#undef FIELD_WORK_MIN_TIER
#undef LATE_BENCH_RATE
