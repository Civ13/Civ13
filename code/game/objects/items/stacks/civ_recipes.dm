/*
/////////////////////////////AGES///////////////////////
0-15 Stone Age (?-3000 B.C.)
15-20 Copper Age (3000 BC to 500 B.C.)
20-30 Bronze Age (500 B.C. to 400 A.D.)
30-45 Dark Ages (400 to 700)
45-60 Middle Ages (700 to 1450)
60-80 Renaissance (1450 to 1650)
80-90 Imperial Age (1650 to 1780)
90-100 Napoleonic Age (1780 to 1850)
100-120 Industrial Age (1850 to 1895)
120-147 Early Modern Era (1896 to 1933)
145-175 World War II (1934 to 1957)
175-210 Cold War (1958 to 1984)
210- Modern Era (1985 to 2020)
///////////////////////////////////////////////////////
*/

// The material recipe catalog (config/crafting/material_recipes_<key>.txt) this
// character crafts from. The Crafting Atlas uses the same answer to show the
// recipes of the current map first.
/proc/crafting_catalog_key(var/mob/living/human/user)
	var/faction = "global"
	if (istype(user))
		if (user.faction_text in global.craftlist_lists)
			faction = user.faction_text

		if (user.orc && ("orc" in global.craftlist_lists))
			faction = "orc"
		else if (user.ant && ("ant" in global.craftlist_lists))
			faction = "ant"
		else if (user.lizard && ("lizard" in global.craftlist_lists))
			faction = "lizard"
		else if (user.gorillaman && ("gorilla" in global.craftlist_lists))
			faction = "gorilla"
		else if (user.crab && ("crustacean" in global.craftlist_lists))
			faction = "crustacean"
		else if (user.wolfman && ("wolf" in global.craftlist_lists))
			faction = "wolf"
	if (map && map.civilizations)
		if (istype(user) && user.s_tone <= -175 && map.ID == MAP_NOMADS_AFRICA)
			faction = "pygmy"
	else if (map && map.override_global_recipes != "global")
		faction = map.override_global_recipes
	return faction

/material/proc/get_recipes_civs(var/mob/living/human/user=null, var/forced=FALSE)
	var/faction = "global"
	if (user)
		faction = crafting_catalog_key(user)
		if (map && map.civilizations)
			var/civ = user.original_job_title
			var/list/current_res = list(0,0,0)
			if ((civ == "Nomad" || civ == map.nomad_role() || map.tribes || map.ID == MAP_PIONEERS_WASTELAND_2) && user)
				if (user.civilization == "none")
					current_res = list(map.default_research,map.default_research,map.default_research)
				else
					current_res = map.custom_civs[user.civilization]
			else
				if (civ == "Civilization A Citizen")
					current_res = map.civa_research
				else if (civ == "Civilization B Citizen")
					current_res = map.civb_research
				else if (civ == "Civilization C Citizen")
					current_res = map.civc_research
				else if (civ == "Civilization D Citizen")
					current_res = map.civd_research
				else if (civ == "Civilization E Citizen")
					current_res = map.cive_research
				else if (civ == "Civilization F Citizen")
					current_res = map.civf_research
					
				else if (civ == "Redmenian Civilian")
					current_res = map.civa_research
				else if (civ == "Blugoslavian Civilian")
					current_res = map.civb_research
			generate_recipes_civs(current_res, faction, user ? user.civilization : null, user)
		else
			var/list/current_res = list(0,0,0)
			if (map)
				if (user && user.civilization == "none")
					switch (map.ordinal_age)
						if (0)
							current_res = list(0,0,0)
						if (1)
							current_res = list(35,35,35)
						if (2)
							current_res = list(60,60,60)
						if (3)
							current_res = list(85,85,85)
						if (4)
							current_res = list(105,105,105)
						if (5)
							current_res = list(125,125,125)
						if (6)
							current_res = list(152,152,152)
						if (7)
							current_res = list(185,185,185)
						if (8)
							current_res = list(210,210,210)
						if (9)
							current_res = list(240,240,240)
				else
					current_res = map.custom_civs[user.civilization]
			generate_recipes_civs(current_res, faction, user ? user.civilization : null, user)
	return recipes

// Field 12 of a recipe row is the last age it can be crafted in. Rows at
// RECIPE_OPEN_ENDED_AGE or later never retire, so 2013-era rows stay
// craftable in the 2026 age.
//
// On persistent worlds an era advance never takes technology away: the upper
// age is waived there, so anything a character could already make stays
// craftable. Research, minimum eras, stations, materials and skills still
// apply through their own checks. Other maps keep ordinary retirement.
/proc/recipe_upper_age_waived()
	return map && map.persistence

/// Returns TRUE on persistent book-research worlds where technology gates on personal knowledge and physical reality rather than global era.
/proc/persistence_era_gate_waived()
	return map && map.persistence && map.book_research_enabled()

/proc/recipe_age_allowed(max_age)
	if (!map || !isnum(max_age))
		return FALSE
	return max_age >= RECIPE_OPEN_ENDED_AGE || map.ordinal_age <= max_age || recipe_upper_age_waived()

/material/proc/generate_recipes_civs(var/list/current_res = list(0,0,0), faction = "global", research_faction = null, mob/living/human/user = null)

	recipes = list()
	if (processing_only)
		return recipes
	var/chosen_list = craftlist_lists[faction]
	// Wool retains every wool-specific route and can also pay ordinary cloth
	// recipes. Suppress only byte-identical alternatives, not different costs,
	// products, supplied materials or research/era gates.
	var/list/native_textile_rows = list()
	if (type == /material/woolcloth)
		for (var/list/row in chosen_list)
			if (row[1] == "[type]/") native_textile_rows[jointext(row.Copy(2), ",")] = TRUE
	var/utensil_allowed = FALSE
	if (map && map.book_research_enabled())
		var/datum/research_node/utensil_node = get_research_node("basic_tools")
		utensil_allowed = (utensil_node && utensil_node.era_tier <= map.ordinal_age) || (user && crafting_recipe_allowed(user, "/obj/item/weapon/material/kitchen/utensil/fork"))
	else if (map)
		utensil_allowed = map.is_node_done(research_faction, "basic_tools") || (ishuman(user) && user.outbreak_knows("basic_tools"))
	if (hardness>=40 && utensil_allowed && (map && map.ID != MAP_GULAG13 && map.ID != MAP_BAGNE13))
		recipes += new/datum/stack_recipe("[display_name] fork", /obj/item/weapon/material/kitchen/utensil/fork, TRUE, _on_floor = TRUE, _supplied_material = "[name]")
		recipes += new/datum/stack_recipe("[display_name] spoon", /obj/item/weapon/material/kitchen/utensil/spoon, TRUE, _on_floor = TRUE, _supplied_material = "[name]")
	var/own_row = "[type]/"
	for(var/list/i in chosen_list)
		// Every material's rows share one list: skip the others before any of
		// the costlier checks below.
		if (i[1] != own_row && !(type == /material/woolcloth && i[1] == "/material/cloth/"))
			continue
		// The legacy flat-research structures are dead crafts under the default
		// research-tree mode -- only surface them in the specific game modes that
		// still use them (Resource-Based Research feeds items to the research desk;
		// Chad Mode + sacrifices at the altar of chad).
		if (i[3] == "/obj/structure/researchdesk" && !(map && map.resourceresearch))
			continue
		if (i[3] == "/obj/structure/researchdesk/chad" && !(map && map.chad_mode_plus))
			continue
		// Safe house depots belong to the extraction game mode only.
		if (i[3] == "/obj/structure/safehouse_depot" && !safehouse_depot_build_allowed())
			continue
		// Where houses go up in storeys, plain stairs lead nowhere: loft stairs are listed instead.
		if (storeys_replace_levels() && cover_type_is_stairs(text2path(i[3])))
			continue
		// Only explicitly basic recipes bypass node research. Unmapped recipes
		// fail closed instead of falling through to legacy thresholds.
		// Era gating (i[12]) applies in both cases.
		var/node_req = get_recipe_node_req(i[3])
		if (!civ_generation_era(text2path(i[3])) && !(user && demonstration_kit_allowed(user, i[3])))
			continue
		if (i[3] == "/obj/structure/chem_master/tablet_press/constructed" && !tablet_press_year_allowed())
			continue
		if (!exercise_recipe_era(text2path(i[3])) || (civ_telecom_crafting_skill(text2path(i[3])) && !civ_telecom_era_allowed(text2path(i[3]))))
			continue
		if (ispath(text2path(i[3]), /obj/item/weapon/gun_mount) && (!map || (!persistence_era_gate_waived() && map.ordinal_age < 6) || map.ordinal_age > LATEST_ORDINAL_AGE))
			continue
		if (ispath(text2path(i[3]), /obj/item/blackpowder_part/stock) && (!map || (!persistence_era_gate_waived() && (map.ordinal_age < 3 || (map.ordinal_age > 4 && !recipe_upper_age_waived())))))
			continue
		var/research_allowed
		// is_node_done handles a null/"none" faction fine (baseline-era grants
		// don't depend on faction), so factionless players get their era's
		// baseline nodes here instead of falling back to legacy thresholds.
		if (tutorial_waterworks_recipe(user, i[3]))
			research_allowed = TRUE
		else if (node_req && map && map.book_research_enabled())
			// Show current-era rows, plus anything this character can already
			// craft from personal knowledge or the research-essential rules.
			// The craft itself still rechecks permission at the point of use.
			var/datum/research_node/RN = get_research_node(node_req)
			research_allowed = is_book_research_writing_supply(i[3]) || (RN && RN.era_tier <= map.ordinal_age) || (user && crafting_recipe_allowed(user, i[3]))
			// A subject a carried book is working on stays listed too, so a
			// refused prototype says what it still needs instead of vanishing.
			if (!research_allowed && user && subject_in_carried_book(user, node_req))
				research_allowed = TRUE
		else if (node_req && map)
			research_allowed = map.is_node_done(research_faction, node_req)
			if (!research_allowed && ishuman(user))
				var/mob/living/human/survivor = user
				research_allowed = survivor.outbreak_knows(node_req)
		else
			research_allowed = is_basic_crafting_recipe(i[3])
		var/material_allowed = i[1] == "[type]/"
		if (type == /material/woolcloth && i[1] == "/material/cloth/" && !native_textile_rows[jointext(i.Copy(2), ",")])
			material_allowed = TRUE
		if(material_allowed && research_allowed && map && recipe_age_allowed(text2num(i[12])))
			var/supmat = i[13]
			if (supmat == "null")
				supmat = null
			if (i[8] == "none")
				recipes += new/datum/stack_recipe(i[2], text2path(i[3]), text2num(i[4]),  _time = text2num(i[5]), _one_per_turf = text2num(i[6]), _on_floor = text2num(i[7]), _supplied_material = supmat)
			else
				var/exists = FALSE
				for (var/datum/stack_recipe_list/A in recipes)
					if (A.title == i[8])
						exists = TRUE
						A.recipes += new/datum/stack_recipe(i[2], text2path(i[3]), text2num(i[4]),  _time = text2num(i[5]), _one_per_turf = text2num(i[6]), _on_floor = text2num(i[7]), _supplied_material = supmat)
				if (!exists)
					recipes += new/datum/stack_recipe_list(i[8], list(new/datum/stack_recipe(i[2], text2path(i[3]), text2num(i[4]),  _time = text2num(i[5]), _one_per_turf = text2num(i[6]), _on_floor = text2num(i[7]), _supplied_material = supmat)))

datum/admins/proc/print_crafting_recipes()
	set category = "Debug"
	set desc = "Print all the ingame crafting recipes into a text file."
	set name = "Print Crafting Recipes"
	var/recipe_list = file("recipes.txt")
	if (fexists(recipe_list))
		fdel(recipe_list)
	var/choice = WWinput(usr, "Which format to export?", "Crafting Recipe Export", "Plaintext", list("Plaintext", "Wiki"))
	if (choice == "Wiki")
		var/list/matlist = list()
		for (var/k in craftlist_lists["global"])
			var/matname = replacetext(k[1], "/material/", "")
			matname = replacetext(matname, "/", "")
			matlist |= matname
		matlist = sortTim(matlist,/proc/cmp_text_asc,FALSE)
		for (var/m in matlist)
			to_chat(recipe_list, "## [m]")
			to_chat(recipe_list, "\n")
			to_chat(recipe_list, "| Item | Cost| Material | Category | Research Needed | Available Until |")
			to_chat(recipe_list, "| -------- | ---- | ---------- | -------- | ------------------------- | ------------------------------- |")
			for (var/i in craftlist_lists["global"])
				var/matname = replacetext(i[1], "/material/", "")
				matname = replacetext(matname, "/", "")
				if (matname == m)
					var/subcategory = "none"
					if (i[8] != "none")
						subcategory = "[i[8]]"
					var/av_age = "the Modern Age"
					switch(i[12])
						if ("0")
							av_age = "the Stone Age"
						if ("1")
							av_age = "the Bronze Age"
						if ("2")
							av_age = "the Middle Ages"
						if ("3")
							av_age = "the Imperial Age"
						if ("4")
							av_age = "the Industrial Age"
						if ("5")
							av_age = "the Early Modern Age"
						if ("6")
							av_age = "the 2nd World War"
						if ("7")
							av_age = "the Cold War"
						if ("8", "9")
							av_age = "the present day"
					var/requirements = "Available from the start."
					if (text2num(i[9]) != 0 || text2num(i[10]) != 0 || text2num(i[11]) != 0)
						requirements = "Requires "
						if (text2num(i[9]) != 0)
							requirements = "[requirements] [i[9]] Industrial"

						if (text2num(i[10]) != 0)
							if (text2num(i[9]) != 0)
								requirements = "[requirements],"
							requirements = "[requirements] [i[10]] Military"

						if (text2num(i[11]) != 0)
							if (text2num(i[9]) != 0 || text2num(i[10]) != 0 )
								requirements = "[requirements],"
							requirements = "[requirements] [i[11]] Medical"
						requirements = "[requirements] research points."
					var/crafting_print_var = "| [i[2]] | [i[4]] | [matname] | [subcategory] | [requirements] | Available until [av_age]. |"
					recipe_list << crafting_print_var
			to_chat(recipe_list, "\n")
		world.log << "Finished saving all crafting recipes into \"recipes.txt\" with Wiki format."
	else
		for (var/i in craftlist_lists["global"])
			var/matname = replacetext(i[1], "/material/", "")
			matname = replacetext(matname, "/", "")
			var/subcategory = ""
			if (i[8] != "none")
				subcategory = ", subcategory [i[8]]"
			var/av_age = "the Modern Age"
			switch(i[12])
				if ("0")
					av_age = "the Stone Age"
				if ("1")
					av_age = "the Bronze Age"
				if ("2")
					av_age = "the Middle Ages"
				if ("3")
					av_age = "the Imperial Age"
				if ("4")
					av_age = "the Industrial Age"
				if ("5")
					av_age = "the Early Modern Age"
				if ("6")
					av_age = "the 2nd World War"
				if ("7")
					av_age = "the Cold War"
				if ("8", "9")
					av_age = "the present day"
			var/chemical_reactions_print_var = "- [i[2]]: made from [i[4]] [matname][subcategory]. Requires [i[9]] Industrial, [i[10]] Military, [i[11]] Medical points. Available until [av_age]."
			recipe_list << chemical_reactions_print_var
		world.log << "Finished saving all crafting recipes into \"recipes.txt\" with Plaintext format."
		return
