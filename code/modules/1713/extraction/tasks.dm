// Trader tasks and trader standing. Progress is kept in the account profile:
// "tasks" maps a task to what has been done for each of its goals, and
// "standing" maps a trader to a whole number from -100 to 100. Kills and
// extractions count as they happen; items are handed in at home.

/// Returns the cached table of trader tasks.
/proc/extraction_tasks()
	var/static/list/tasks = extraction_tasks_table()
	return tasks

/// Returns one hand-in goal: count of items of path, found in a raid. Stacks count by their amount.
/proc/extraction_goal_items(text, path, count)
	return list("kind" = "items", "text" = text, "type" = path, "count" = count)

/// Returns one kill goal. target is "scavenger", "contractor", "boss" or "raider".
/proc/extraction_goal_kills(text, target, count)
	return list("kind" = "kills", "text" = text, "target" = target, "count" = count)

/// Returns one goal of extracting alive count times, from the map called map_id or from any map.
/proc/extraction_goal_extract(text, count, map_id)
	return list("kind" = "extract", "text" = text, "count" = count, "map" = map_id)

/// Returns one goal of coming back alive from count free Scav runs.
/proc/extraction_goal_scav_runs(text, count)
	return list("kind" = "scav_run", "text" = text, "count" = count)

/// Returns one goal of carrying count unconscious raiders out of a raid.
/proc/extraction_goal_rescue(text, count)
	return list("kind" = "rescue", "text" = text, "count" = count)

/// Builds the table of trader tasks. "after" is a task that must be finished first; "money" and "items" are what it pays.
/proc/extraction_tasks_table()
	return list(
		"armourer_scavengers" = list("trader" = "armourer", "name" = "Clear the road", "text" = "Scavengers are robbing my couriers. Kill some of them.", "standing" = 8,
			"goals" = list(extraction_goal_kills("Kill scavengers", "scavenger", 3)),
			"money" = list("EUR" = 80), "items" = list(list("type" = /obj/item/ammo_magazine/ak47), list("type" = /obj/item/ammo_magazine/ak47))),
		"armourer_magazines" = list("trader" = "armourer", "name" = "Spare magazines", "after" = "armourer_scavengers", "text" = "I need magazines of any kind. Bring me ones you found yourself.", "standing" = 8,
			"goals" = list(extraction_goal_items("Hand in magazines or ammunition boxes", /obj/item/ammo_magazine, 5)),
			"money" = list("EUR" = 120)),
		"armourer_contractors" = list("trader" = "armourer", "name" = "Hired guns", "after" = "armourer_magazines", "text" = "Somebody pays contractors to hunt my customers. Make that expensive for them.", "standing" = 14,
			"goals" = list(extraction_goal_kills("Kill hostile contractors", "contractor", 4)),
			"money" = list("EUR" = 150), "items" = list(list("type" = /obj/item/weapon/gun/projectile/submachinegun/ak74m))),
		"armourer_boss" = list("trader" = "armourer", "name" = "Cut off the head", "after" = "armourer_contractors", "text" = "The contractors have a leader. Kill them.", "standing" = 20,
			"goals" = list(extraction_goal_kills("Kill a contractor leader", "boss", 1)),
			"money" = list("EUR" = 400), "items" = list(list("type" = /obj/item/weapon/gun/projectile/semiautomatic/svd))),
		"importer_pistols" = list("trader" = "importer", "name" = "Sidearms", "text" = "I have a buyer for pistols. Any make will do if you found it in a raid.", "standing" = 8,
			"goals" = list(extraction_goal_items("Hand in pistols", /obj/item/weapon/gun/projectile/pistol, 2)),
			"money" = list("USD" = 150)),
		"importer_mall" = list("trader" = "importer", "name" = "Window shopping", "after" = "importer_pistols", "text" = "I want to know if the mall is safe enough for my trucks. Go there and come back alive.", "standing" = 12,
			"goals" = list(extraction_goal_extract("Extract alive from Interchange Mall", 2, MAP_EXTRACTION_MALL)),
			"money" = list("USD" = 300)),
		"importer_sights" = list("trader" = "importer", "name" = "Better glass", "after" = "importer_mall", "text" = "Sights and scopes sell faster than I can import them. Find me some.", "standing" = 16,
			"goals" = list(extraction_goal_items("Hand in sights or scopes", /obj/item/weapon/attachment/scope/adjustable, 2)),
			"money" = list("USD" = 200), "items" = list(list("type" = /obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4))),
		"quartermaster_food" = list("trader" = "quartermaster", "name" = "Empty shelves", "text" = "We are short of food and drink. Bring me anything you find.", "standing" = 8,
			"goals" = list(extraction_goal_items("Hand in food or drink", /obj/item/weapon/reagent_containers/food, 6)),
			"money" = list("GBP" = 60), "items" = list(list("type" = /obj/item/weapon/storage/backpack/rucksack))),
		"quartermaster_parts" = list("trader" = "quartermaster", "name" = "Building season", "after" = "quartermaster_food", "text" = "I am fitting out another safe house and need workshop parts.", "standing" = 10,
			"goals" = list(extraction_goal_items("Hand in workshop parts", /obj/item/extraction_salvage, 8)),
			"money" = list("GBP" = 150)),
		"quartermaster_district" = list("trader" = "quartermaster", "name" = "Know the district", "after" = "quartermaster_parts", "text" = "Learn the Industrial District. I pay for people who come back from it.", "standing" = 14,
			"goals" = list(extraction_goal_extract("Extract alive from the Industrial District", 3, MAP_EXTRACTION_SURVIVAL)),
			"money" = list("GBP" = 200), "items" = list(list("type" = /obj/item/stack/material/kevlar, "amount" = 10))),
		"medic_bandages" = list("trader" = "medic", "name" = "First-aid stock", "text" = "I am out of bandages, gauze and splints. Bring me what you find.", "standing" = 8,
			"goals" = list(extraction_goal_items("Hand in bandages, gauze, kits or splints", /obj/item/stack/medical, 10)),
			"money" = list("RUB" = 10000), "items" = list(list("type" = /obj/item/weapon/storage/firstaid/ifak))),
		"medic_painkillers" = list("trader" = "medic", "name" = "Something for the pain", "after" = "medic_bandages", "text" = "My patients need pills. Any kind will do.", "standing" = 12,
			"goals" = list(extraction_goal_items("Hand in pill packs", /obj/item/weapon/pill_pack, 3)),
			"money" = list("RUB" = 15000), "items" = list(list("type" = /obj/item/weapon/reagent_containers/syringe/autoinjector/morphine), list("type" = /obj/item/weapon/reagent_containers/syringe/autoinjector/adrenaline))),
		"medic_city" = list("trader" = "medic", "name" = "House calls", "after" = "medic_painkillers", "text" = "There are people left in Modern City. Go and see if anyone can still leave, and bring back injectors for me.", "standing" = 16,
			"goals" = list(extraction_goal_extract("Extract alive from Modern City", 1, MAP_EXTRACTION_CITY), extraction_goal_items("Hand in injectors", /obj/item/weapon/reagent_containers/syringe/autoinjector, 2)),
			"money" = list("RUB" = 30000)),
		"medic_rescue" = list("trader" = "medic", "name" = "Nobody left behind", "after" = "medic_painkillers", "text" = "Too many raiders bleed out where they fall. If you find one unconscious, drag them to an exit and leave with them.", "standing" = 20,
			"goals" = list(extraction_goal_rescue("Carry out an unconscious raider", 1)),
			"money" = list("RUB" = 25000), "items" = list(list("type" = /obj/item/weapon/reagent_containers/syringe/combat))),
		"dealer_phones" = list("trader" = "dealer", "name" = "Lost phones", "text" = "I repair phones. Bring me some to repair.", "standing" = 8,
			"goals" = list(extraction_goal_items("Hand in smartphones", /obj/item/extraction_valuable/phone, 3)),
			"money" = list("EUR" = 140)),
		"dealer_office" = list("trader" = "dealer", "name" = "Office clearance", "after" = "dealer_phones", "text" = "Old office computers are full of parts I can sell.", "standing" = 12,
			"goals" = list(extraction_goal_items("Hand in computer processors", /obj/item/extraction_valuable/processor, 1), extraction_goal_items("Hand in memory modules", /obj/item/extraction_valuable/memory, 2)),
			"money" = list("EUR" = 250)),
		"dealer_card" = list("trader" = "dealer", "name" = "The big one", "after" = "dealer_office", "text" = "A customer will pay well for a graphics card.", "standing" = 20,
			"goals" = list(extraction_goal_items("Hand in a graphics card", /obj/item/extraction_valuable/graphics_card, 1)),
			"money" = list("EUR" = 450)),
		"collector_watch" = list("trader" = "collector", "name" = "Good time", "text" = "I collect gold watches. I pay in gold.", "standing" = 10,
			"goals" = list(extraction_goal_items("Hand in a gold watch", /obj/item/clothing/gloves/watch/goldwatch, 1)),
			"money" = list("XAU" = 1)),
		"collector_tags" = list("trader" = "collector", "name" = "Names", "after" = "collector_watch", "text" = "Bring me the dog tags of raiders. Their families are looking for them.", "standing" = 16,
			"goals" = list(extraction_goal_items("Hand in dog tags", /obj/item/weapon/dogtag, 3)),
			"money" = list("XAU" = 2)),
		"fence_runs" = list("trader" = "fence", "name" = "One of us", "text" = "Go out as a Scav and come back with something. Then we can talk.", "standing" = 6,
			"goals" = list(extraction_goal_scav_runs("Come back alive from Scav runs", 2)),
			"money" = list("RUB" = 8000)),
		"fence_goods" = list("trader" = "fence", "name" = "No questions", "after" = "fence_runs", "text" = "Bring me electronics or jewellery. I won't ask where you got it.", "standing" = 8,
			"goals" = list(extraction_goal_items("Hand in valuables", /obj/item/extraction_valuable, 4)),
			"money" = list("RUB" = 25000)),
		"fence_raiders" = list("trader" = "fence", "name" = "Keep them out", "after" = "fence_goods", "text" = "Raiders treat this place as their own. Kill some of them.", "standing" = 12,
			"goals" = list(extraction_goal_kills("Kill raiders", "raider", 2)),
			"money" = list("RUB" = 40000)))

/// Returns TRUE when profile P has no task or standing records, or well formed ones.
/proc/extraction_tasks_valid(list/P)
	var/list/standing = P["standing"]
	if (!isnull(standing))
		if (!islist(standing) || standing.len > 16) return FALSE
		for (var/trader in standing)
			var/amount = standing[trader]
			if (!istext(trader) || !isnum(amount) || round(amount) != amount || abs(amount) > 100) return FALSE
	var/list/tasks = P["tasks"]
	if (isnull(tasks)) return TRUE
	if (!islist(tasks) || tasks.len > 64) return FALSE
	for (var/id in tasks)
		if (!istext(id) || !islist(tasks[id])) return FALSE
		var/list/record = tasks[id]
		if (!(record["done"] in list(FALSE, TRUE)) || !islist(record["counts"])) return FALSE
		var/list/counts = record["counts"]
		if (counts.len > 4) return FALSE
		for (var/index in 1 to counts.len)
			var/count = counts[index]
			if (!isnum(count) || round(count) != count || count < 0 || count > 1000) return FALSE
	return TRUE

/// Returns the standing of profile P with trader, from -100 to 100.
/proc/extraction_standing(list/P, trader)
	var/list/standing = P["standing"]
	return islist(standing) && standing[trader] ? standing[trader] : 0

/// Changes the standing of profile P with trader by amount, within -100 to 100.
/proc/extraction_change_standing(list/P, trader, amount)
	if (!islist(P["standing"])) P["standing"] = list()
	P["standing"][trader] = clamp(extraction_standing(P, trader) + amount, -100, 100)

/// Returns the percentage a trader takes off for profile P: 5 per contacts desk level and 1 per 10 standing, 5 at most.
/proc/extraction_trader_discount(list/P, trader)
	return extraction_room_level(P, "contacts") * 5 + clamp(round(extraction_standing(P, trader) / 10), 0, 5)

/// Returns "open", "active", "done" or "locked" for a task in profile P.
/proc/extraction_task_state(list/P, id)
	var/list/tasks = P["tasks"]
	var/list/record = islist(tasks) ? tasks[id] : null
	if (record) return record["done"] ? "done" : "active"
	var/after = extraction_tasks()[id]["after"]
	return !after || extraction_task_state(P, after) == "done" ? "open" : "locked"

/// Adds amount to every unfinished goal of kind in profile P that matches detail. Returns the names of tasks that moved.
/proc/extraction_tasks_advance(list/P, kind, detail, amount = 1)
	. = list()
	for (var/id in P["tasks"])
		var/list/spec = extraction_tasks()[id]
		var/list/record = P["tasks"][id]
		if (!spec || record["done"]) continue
		var/list/goals = spec["goals"]
		var/list/counts = record["counts"]
		for (var/i in 1 to min(goals.len, counts.len))
			var/list/goal = goals[i]
			if (goal["kind"] != kind || counts[i] >= goal["count"]) continue
			if (kind == "kills" && goal["target"] != detail) continue
			if (kind == "extract" && goal["map"] && goal["map"] != detail) continue
			counts[i] = min(goal["count"], counts[i] + amount)
			. |= "[spec["name"]]: [lowertext(goal["text"])], [counts[i]] of [goal["count"]]"

/// Returns TRUE when every goal of task id is met in profile P.
/proc/extraction_task_ready(list/P, id)
	if (extraction_task_state(P, id) != "active") return FALSE
	var/list/goals = extraction_tasks()[id]["goals"]
	var/list/counts = P["tasks"][id]["counts"]
	for (var/i in 1 to goals.len)
		if (i > counts.len || counts[i] < goals[i]["count"]) return FALSE
	return TRUE

/// Credits session S with a kill of the given target, a raider on target_faction's side for "raider", and saves it.
/obj/map_metadata/extraction_survival/proc/credit_kill(datum/extraction_session/S, target, target_faction)
	if (!S || !S.active() || S.profile["state"] != "raid") return FALSE
	S.log_kill(target, target_faction)
	var/before = extraction_standing(S.profile, "fence")
	var/standing = extraction_kill_standing(S.profile["raid_faction"], target, target_faction)
	var/list/candidate = S.copy_profile()
	if (standing) extraction_change_standing(candidate, "fence", standing)
	var/list/moved = extraction_tasks_advance(candidate, "kills", target)
	if ((!moved.len && !standing) || !S.commit(candidate)) return FALSE
	tell_standing(S.body, before)
	for (var/line in moved) to_chat(S.body, "[line].")
	return TRUE

/// Returns the item S can hand in for goal, or null. Only uninsured finds from a raid outside secure storage count.
/obj/map_metadata/extraction_survival/proc/task_items(datum/extraction_session/S, list/goal)
	. = list()
	for (var/obj/item/I in home_roots(S))
		if (istype(I, goal["type"]) && I.extraction_found_in_raid && !I.extraction_insurance_token && !I.extraction_secure_stored) . += I

/// Has H take on task id. Returns FALSE when it isn't on offer.
/obj/map_metadata/extraction_survival/proc/task_accept(mob/living/human/H, id)
	if (!supply_access(H) || !extraction_tasks()[id]) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (extraction_task_state(S.profile, id) != "open") return FALSE
	var/list/spec = extraction_tasks()[id]
	var/list/candidate = S.copy_profile()
	var/list/counts = list()
	for (var/goal in spec["goals"]) counts += 0
	if (!islist(candidate["tasks"])) candidate["tasks"] = list()
	candidate["tasks"][id] = list("done" = FALSE, "counts" = counts)
	if (!S.commit(candidate)) return FALSE
	to_chat(H, "Task accepted: [spec["name"]].")
	return TRUE

/// Hands in what H has at home for task id. Returns how many items were taken.
/obj/map_metadata/extraction_survival/proc/task_hand_in(mob/living/human/H, id)
	if (!trader_ready(H) || !extraction_tasks()[id]) return 0
	var/datum/extraction_session/S = H.extraction_session
	if (extraction_task_state(S.profile, id) != "active") return 0
	var/list/goals = extraction_tasks()[id]["goals"]
	var/list/tasks = S.copy_profile()["tasks"]
	var/list/counts = tasks[id]["counts"]
	var/list/take = list()
	var/list/sold = list()
	. = 0
	for (var/i in 1 to goals.len)
		var/list/goal = goals[i]
		if (goal["kind"] != "items") continue
		for (var/obj/item/I in task_items(S, goal))
			var/left = goal["count"] - counts[i]
			if (left <= 0) break
			if ((I in sold) || take[I]) continue
			var/given = 1
			if (istype(I, /obj/item/stack))
				var/obj/item/stack/stack = I
				given = min(left, stack.amount)
				take[stack] = given
			else sold += I
			counts[i] += given
			. += given
	if (!. || !trader_commit(S, take, sold, list(), 0, list("tasks" = tasks))) return 0
	to_chat(H, "Handed in [.] for [extraction_tasks()[id]["name"]].")

/// Finishes task id for H and pays its reward. Returns FALSE when it isn't finished or there is no room.
/obj/map_metadata/extraction_survival/proc/task_finish(mob/living/human/H, id)
	if (!trader_ready(H) || !extraction_tasks()[id]) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (!extraction_task_ready(S.profile, id)) return FALSE
	var/list/spec = extraction_tasks()[id]
	var/list/candidate = S.copy_profile()
	candidate["tasks"][id]["done"] = TRUE
	extraction_change_standing(candidate, spec["trader"], spec["standing"])
	var/list/given = list()
	for (var/list/entry in spec["items"]) given += extraction_trader_product(entry)
	if (!trader_commit(S, list(), list(), given, 0, list("tasks" = candidate["tasks"], "standing" = candidate["standing"]), spec["money"]))
		for (var/obj/item/I in given) qdel(I)
		to_chat(H, "Make space in your stash first.")
		return FALSE
	to_chat(H, "Task finished: [spec["name"]]. You received [extraction_task_reward(spec)].")
	return TRUE

/// Returns text listing what a task pays.
/proc/extraction_task_reward(list/spec)
	var/list/parts = list()
	for (var/currency in spec["money"]) parts += currency_text(currency, spec["money"][currency])
	var/list/counts = list()
	for (var/list/entry in spec["items"])
		var/atom/proto = entry["type"]
		counts[initial(proto.name)] += entry["amount"] || 1
	for (var/name in counts) parts += counts[name] > 1 ? "[counts[name]] x [name]" : name
	return english_list(parts)

/// Returns text listing the goals of a task and how far profile P has got with them.
/proc/extraction_task_progress(list/P, id)
	var/list/goals = extraction_tasks()[id]["goals"]
	var/list/record = islist(P["tasks"]) ? P["tasks"][id] : null
	var/list/lines = list()
	for (var/i in 1 to goals.len)
		lines += "[goals[i]["text"]]: [record ? record["counts"][i] : 0] of [goals[i]["count"]]"
	return jointext(lines, ". ")

/// Opens the tasks of trader_id for H.
/obj/map_metadata/extraction_survival/proc/manage_tasks(mob/living/human/H, trader_id)
	if (!supply_access(H)) return
	var/datum/extraction_session/S = H.extraction_session
	var/list/trader = extraction_specialist_traders()[trader_id]
	var/list/options = list()
	for (var/id in extraction_tasks())
		var/list/spec = extraction_tasks()[id]
		if (spec["trader"] != trader_id) continue
		switch (extraction_task_state(S.profile, id))
			if ("open") options["New: [spec["name"]]"] = id
			if ("active") options["[extraction_task_ready(S.profile, id) ? "Finished" : "Underway"]: [spec["name"]]"] = id
	if (!options.len)
		to_chat(H, "The [lowertext(trader["name"])] has no more tasks for you.")
		return
	var/id = options[WWinput(H, "Your standing with the [lowertext(trader["name"])] is [extraction_standing(S.profile, trader_id)] of 100.", "[trader["name"]]: tasks", "Cancel", options + list("Cancel"))]
	if (!id || !supply_access(H)) return
	var/list/spec = extraction_tasks()[id]
	var/list/actions = list()
	if (extraction_task_state(S.profile, id) == "open") actions += "Accept"
	else if (extraction_task_ready(S.profile, id)) actions += "Collect reward"
	else
		for (var/list/goal in spec["goals"])
			if (goal["kind"] == "items") actions |= "Hand in items"
	var/needs_find = ("Hand in items" in actions) ? " Only items you found in a raid and carried out count." : ""
	switch (WWinput(H, "[spec["text"]] [extraction_task_progress(S.profile, id)].[needs_find] Reward: [extraction_task_reward(spec)].", spec["name"], "Close", actions + list("Close")))
		if ("Accept") task_accept(H, id)
		if ("Collect reward") task_finish(H, id)
		if ("Hand in items")
			if (!task_hand_in(H, id)) to_chat(H, "You have nothing at home that fits. It must be found in a raid and uninsured.")
			else if (extraction_task_ready(S.profile, id)) task_finish(H, id)
