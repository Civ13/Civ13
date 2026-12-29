// Faction work details, after Pocket Stronghold's (and Dwarf Fortress's labors).
// They say which members do which work while their players are away
// (faction_away_work.dm). They never bind a character someone is playing.
//
// Each job has one of three modes: everybody does it, only the members picked
// for it do, or nobody does. The picks are kept while the mode is another, so
// setting it back brings them back. A faction that sets nothing has everybody
// do everything.
//
// Farming and woodcutting are done in marked places: a field or a woodlot is
// marked out like a stockpile (faction_stockpiles.dm), with that kind. Building
// follows the pegs of a plan (build_markers.dm).
//
// State lives in map.faction_recruitment["work_details"] (durable, renamed with
// the faction in recruitment_rename_faction()):
//   faction -> job -> list("mode", "members" = list(character owner key -> name))

#define WORK_EVERYBODY "everybody"
#define WORK_SELECTED "selected"
#define WORK_NOBODY "nobody"

/// The jobs members can do while away.
/proc/faction_work_jobs()
	return list("farming", "hauling", "building", "vehicles", "woodcutting", "animals")

/// The kinds of marked place that are worked in, not stored in.
/proc/faction_work_area_kinds()
	return list("field", "woodlot")

/proc/faction_work_mode_text(mode)
	switch (mode)
		if (WORK_SELECTED)
			return "Only selected members"
		if (WORK_NOBODY)
			return "Nobody"
	return "Everybody"

/// The faction's row for job, made when missing or damaged. Null for a job that does not exist.
/obj/map_metadata/proc/faction_work_detail(faction, job)
	if (!istext(faction) || !length(faction) || faction == "none" || !(job in faction_work_jobs()))
		return null
	var/list/S = recruitment_state()
	if (!islist(S["work_details"]))
		S["work_details"] = list()
	var/list/details = S["work_details"]
	if (!islist(details[faction]))
		details[faction] = list()
	var/list/rows = details[faction]
	var/list/row = rows[job]
	if (!islist(row))
		row = list("mode" = WORK_EVERYBODY, "members" = list())
		rows[job] = row
	if (!(row["mode"] in list(WORK_EVERYBODY, WORK_SELECTED, WORK_NOBODY)))
		row["mode"] = WORK_EVERYBODY
	if (!islist(row["members"]))
		row["members"] = list()
	return row

/// TRUE when the character saved under owner does job while away.
/obj/map_metadata/proc/faction_job_allowed(faction, job, owner)
	var/list/row = faction_work_detail(faction, job)
	if (!row || row["mode"] == WORK_NOBODY)
		return FALSE
	return row["mode"] == WORK_EVERYBODY || (owner in row["members"])

/// Sets who does job. Returns FALSE for a mode that does not exist.
/obj/map_metadata/proc/set_faction_work_mode(faction, job, mode)
	var/list/row = faction_work_detail(faction, job)
	if (!row || !(mode in list(WORK_EVERYBODY, WORK_SELECTED, WORK_NOBODY)))
		return FALSE
	row["mode"] = mode
	return TRUE

/// Picks a member for job, or drops them from it. Returns TRUE when they are now picked.
/obj/map_metadata/proc/toggle_faction_work_member(faction, job, owner, name)
	var/list/row = faction_work_detail(faction, job)
	if (!row || !istext(owner) || !length(owner))
		return FALSE
	var/list/members = row["members"]
	if (owner in members)
		members -= owner
		return FALSE
	members[owner] = name
	return TRUE

/// The faction's living members in this land: character owner key -> body.
/proc/faction_work_members(faction)
	. = list()
	for (var/mob/living/human/H in human_mob_list)
		if (H.civilization == faction && H.stat != DEAD && H.persistence_owner_ckey && !is_agent_account(owner_key_account(H.persistence_owner_ckey)))
			.[H.persistence_owner_ckey] = H

/// Who does job, as players see it.
/obj/map_metadata/proc/faction_work_text(faction, job)
	var/list/row = faction_work_detail(faction, job)
	if (!row)
		return ""
	if (row["mode"] != WORK_SELECTED)
		return "[faction_work_mode_text(row["mode"])]."
	var/list/names = list()
	var/list/members = row["members"]
	for (var/owner in members)
		names += "[members[owner]]"
	return names.len ? "Only [english_list(names)]." : "Only selected members, and none are selected yet."

/// The jobs as picker rows, each saying who does it.
/obj/map_metadata/proc/faction_work_job_options(faction)
	return list(
		picker_option("farming", "Reaping ripe crops in the faction's fields and sowing them again. [faction_work_text(faction, "farming")]", /obj/item/stack/farming/seeds/wheat),
		picker_option("hauling", "Carrying loose goods to the stockpiles. [faction_work_text(faction, "hauling")]", /obj/structure/closet/crate),
		picker_option("building", "Building what a plan's pegs ask for, when the pegs are shown to the faction, with material from the stockpiles. [faction_work_text(faction, "building")]", /obj/item/weapon/hammer),
		picker_option("vehicles", "Building the vehicles posted on the work board, or a truck when there is too much to carry, with material from the stockpiles. Also mending the faction's parked vehicles. With hauling, also fetching far goods by truck. [faction_work_text(faction, "vehicles")]", /obj/structure/vehicleparts/movement),
		picker_option("woodcutting", "Felling the trees in the faction's woodlots. [faction_work_text(faction, "woodcutting")]", /obj/item/weapon/material/hatchet),
		picker_option("animals", "Feeding hungry tame cats with meat and fish from the stockpiles. [faction_work_text(faction, "animals")]", /obj/item/weapon/reagent_containers/food/snacks/meat))

/// Verb: see, and as leader set, which members do which work while away.
/mob/living/human/proc/faction_work_details_menu()
	set name = "Work Details"
	set category = "Faction"
	set desc = "See which members farm, haul, build, make vehicles, fell trees and feed cats while they are away."
	var/faction = civilization
	if (!map || !faction || faction == "none")
		to_chat(src, SPAN_NOTICE("You belong to no faction."))
		return
	var/manages = map.can_manage_stockpiles(src, faction)
	var/job = pick_option(src, manages ? "Who does what while away? Pick a job to change it." : "Who does what while away?", "Work details", map.faction_work_job_options(faction), "farming")
	if (!job || !manages || !faction_work_may_set(faction))
		return
	var/list/row = map.faction_work_detail(faction, job)
	var/choice = pick_option(src, "[capitalize(job)]: who does it?", "Work details", list(
		picker_option(WORK_EVERYBODY, "Every member who works while away.", /obj/item/stack/material/wood, row["mode"] == WORK_EVERYBODY ? list("Chosen now") : null, null, WORK_EVERYBODY),
		picker_option("only selected members", "You pick them next.", /obj/item/weapon/paper, row["mode"] == WORK_SELECTED ? list("Chosen now") : null, null, WORK_SELECTED),
		picker_option(WORK_NOBODY, "The members you selected are kept for later.", /obj/structure/bed, row["mode"] == WORK_NOBODY ? list("Chosen now") : null, null, WORK_NOBODY)), row["mode"])
	if (!choice || !faction_work_may_set(faction))
		return
	map.set_faction_work_mode(faction, job, choice)
	if (choice == WORK_SELECTED)
		faction_work_pick_members(faction, job)
	to_chat(src, SPAN_NOTICE("[capitalize(job)]: [map.faction_work_text(faction, job)]"))

/// TRUE while this human may still set faction's work details. The menus above block.
/mob/living/human/proc/faction_work_may_set(faction)
	return map && civilization == faction && stat == CONSCIOUS && map.can_manage_stockpiles(src, faction)

/// Picks and drops members for job until Done.
/mob/living/human/proc/faction_work_pick_members(faction, job)
	while (faction_work_may_set(faction))
		var/list/bodies = faction_work_members(faction)
		var/list/row = map.faction_work_detail(faction, job)
		var/list/members = row["members"]
		var/list/options = list(picker_option("Done", null, /obj/item/weapon/paper, null, null, "done"))
		// Someone who left the land or the faction can still be dropped.
		for (var/owner in bodies | members)
			var/mob/living/human/H = bodies[owner]
			options += list(picker_option(H ? H.real_name : "[members[owner]]", H ? null : "Not in this land.", /obj/item/clothing/under/expensive, (owner in members) ? list("Selected") : null, null, owner))
		var/owner = pick_option(src, "[capitalize(job)]: select or drop members.", "Work details", options, "done")
		if (!owner || owner == "done" || !faction_work_may_set(faction))
			return
		var/mob/living/human/H = bodies[owner]
		map.toggle_faction_work_member(faction, job, owner, H ? H.real_name : members[owner])

#undef WORK_EVERYBODY
#undef WORK_SELECTED
#undef WORK_NOBODY
