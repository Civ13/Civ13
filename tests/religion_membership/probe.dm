/world
	hub = ""
	hub_password = ""
	maxx = 2
	maxy = 2
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/four_kingdoms/religion_probe/New()
	return

/mob/living/human/religion_probe
	var/philosophy_coefficient = 3

/mob/living/human/religion_probe/New()
	return

/mob/living/human/religion_probe/getStatCoeff(statname)
	return philosophy_coefficient

/mob/living/human/religion_probe/fully_replace_character_name(oldname, newname)
	name = newname

// Script only the three dialog responses while exercising the real Manage Faith menu.
/datum/agent_character/rank_title_probe
	var/title_response
	var/title_prompts = 0

/datum/agent_character/rank_title_probe/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (title == "Rename a rank" && kind == "text" && can_cancel)
		title_prompts++
		return title_response
	return ..()

/mob/living/human/religion_probe/faith_sanctity_choice(choice)
	var/datum/agent_character/rank_title_probe/A = agent_character_for(src)
	if (istype(A) && choice == "Rename a rank")
		A.pending_choice = "novice"
	return ..()

/proc/religion_probe_rank_title(mob/living/human/H, mob/living/human/member)
	var/datum/agent_character/rank_title_probe/A = new
	agent_characters[H] = A
	var/default_title = faith_title(H.religion, "novice", member.gender)
	for (var/answer in list("Pathfinder", null, ""))
		A.pending_choice = "Rename a rank"
		A.pending_choice_until = world.time + 30
		A.title_response = answer
		H.clergy()
		member.faith_sync()
		if (isnull(answer))
			religion_probe_check(member.religious_title == "Pathfinder", "Cancel preserves the current rank title")
		else if (answer == "")
			religion_probe_check(member.religious_title == default_title, "confirming an empty title restores the tradition's default")
		else
			religion_probe_check(member.religious_title == answer, "confirming a replacement title updates the novice")
	religion_probe_check(A.title_prompts == 3, "all three actions reached the rank title dialog")
	agent_characters -= H

var/religion_probe_failures = 0
var/religion_probe_runtime_error = FALSE

/proc/religion_probe_check(condition, label)
	if (!condition)
		religion_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	religion_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		religion_probe_run()
	catch(var/exception/e)
		religion_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = religion_probe_failures, "runtime_error" = religion_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/religion_probe_run()
	map = new /obj/map_metadata/four_kingdoms/religion_probe
	// Mirror the Four Kingdoms starter faiths without full map startup.
	faith_register_presets()
	var/list/starter = faith_get("Father in the Sky")
	faith_register("Reserved", "Knowledge", "Priests", "Star", "#000000", "#FFFFFF")
	religion_probe_check(islist(starter) && starter["style"] == "Priests" && starter["symbol"] == "Cross" && starter["color1"] == "#FFD700", "the preset faiths are in the registry")
	var/mob/living/human/religion_probe/H = new(locate(1, 1, 1))
	religion_probe_check(map.tribes && !map.nomads && !map.nationsrp && religion_membership_allowed(), "Four Kingdoms admits religion creation and membership")
	H.create_religion_pr("Father in the Sky")
	religion_probe_check(H.religion == "none" && faith_get("Father in the Sky") == starter && starter["focus"] == "Production", "setup rejects a seeded name without changing the registry")
	religion_probe_check(religion_name_registered("Reserved") && !H.complete_religion_founding("Reserved", "Combat", "Shamans", "Star", "#000000", "#FFFFFF"), "registered names still block founding")
	religion_probe_check(H.complete_religion_founding("New Creed", "Combat", "Shamans", "Star", "#000000", "#FFFFFF") && H.religion == "New Creed" && H.religious_leader, "an available name can be registered")
	var/mob/living/human/religion_probe/J = new(locate(1, 1, 1))
	religion_probe_check(!J.complete_religion_founding("New Creed", "Production", "Priests", "Cross", "#000000", "#FFFFFF") && J.religion == "none", "name claimed during setup blocks the second founder")
	J.faith_join("Father in the Sky")
	J.complete_religion_leave()
	religion_probe_check(J.religion == "none" && J.religious_title == "", "a lay member can leave")
	// Ranks: the head appoints clergy, clergy make novices.
	H.ckey = "probehead"
	J.ckey = "probeclergy"
	J.faith_join("New Creed")
	J.philosophy_coefficient = 1
	religion_probe_check(!H.faith_appoint(J, "clergy") && J.faith_rank_now() == "member", "clergy still needs philosophy 1.5")
	J.philosophy_coefficient = 3
	religion_probe_check(H.faith_appoint(J, "clergy") && J.religious_clergy == "Shamans" && J.religious_title == "Shaman" && J.real_name == initial(J.real_name), "the head appoints clergy with a title and no renaming")
	var/mob/living/human/religion_probe/K = new(locate(1, 1, 1))
	K.ckey = "probemember"
	K.faith_join("New Creed")
	religion_probe_check(!K.faith_appoint(J, "member") && J.faith_rank_now() == "clergy", "a member cannot change ranks")
	religion_probe_check(J.faith_appoint(K, "novice") && K.faith_rank_now() == "novice" && K.religious_title == "Initiate", "clergy make novices")
	var/list/F = faith_get("New Creed")
	religion_probe_check(F["ranks"]["probeclergy"]["rank"] == "clergy" && F["ranks"]["probemember"]["rank"] == "novice", "the roster keeps clergy and novices")
	religion_probe_rank_title(H, K)
	religion_probe_check(H.faith_rename_title("novice", "Seeker") && K.faith_sync() && K.religious_title == "Seeker", "the head renames a rank")
	// Excommunication.
	religion_probe_check(J.faith_step(K, "admonition", "late to worship") && K.religion == "New Creed" && K.faith_may_worship(), "an admonition is only a warning")
	religion_probe_check(!J.faith_step(K, "admonition", "again"), "the same clergy cannot repeat a step within 7 days")
	religion_probe_check(J.faith_step(K, "minor", "brawling") && K.religion == "New Creed" && !K.faith_may_worship() && K.faith_rank_now() == "member", "minor excommunication bars worship and strips rank")
	religion_probe_check(K.faith_appeal_step("New Creed") && !K.faith_appeal_step("New Creed"), "a step is appealed once")
	religion_probe_check(J.faith_lift_step("probemember") && K.faith_may_worship(), "clergy lift a minor step")
	religion_probe_check(!J.faith_step(K, "anathema", "heresy"), "only the head pronounces anathema")
	religion_probe_check(!J.faith_step(K, "major", "theft") && K.religion == "New Creed", "one clergy alone only calls for major excommunication")
	religion_probe_check(H.faith_step(K, "major", "theft") && K.religion == "none" && faith_barred("New Creed", K) && !K.faith_join("New Creed"), "the head casts out; they cannot rejoin for 30 days")
	religion_probe_check(K.faith_appeal_step("New Creed"), "the cast out may appeal")
	religion_probe_check(H.faith_lift_step("probemember") && K.faith_join("New Creed"), "the head lifts it and they may return")
	religion_probe_check(H.faith_step(K, "anathema", "heresy") && K.religion == "none" && ("[K.real_name]" in faith_anathema_names("New Creed")), "anathema is named publicly")
	// Interdict.
	religion_probe_check(H.faith_interdict(3) && faith_interdicted("New Creed", get_turf(H)), "the head lays an interdict on a place")
	religion_probe_check(H.faith_interdict(0) && !faith_interdicted("New Creed", get_turf(H)), "and lifts it")
	// Succession: a named successor takes the head's place when the head leaves.
	religion_probe_check(H.faith_name_successor(J), "the head names a successor")
	H.complete_religion_leave()
	F = faith_get("New Creed")
	religion_probe_check(H.religion == "none" && F["head"] == "probeclergy" && J.faith_sync() && J.religious_leader && J.religious_title == "Elder Shaman", "the successor becomes head")
	// With no successor the clergy choose: three votes settle it.
	var/mob/living/human/religion_probe/L = new(locate(1, 1, 1))
	L.ckey = "probevoter"
	L.faith_join("New Creed")
	J.faith_appoint(L, "clergy")
	J.complete_religion_leave()
	F = faith_get("New Creed")
	religion_probe_check(faith_head_open(F) && L.faith_vote(L), "the clergy vote when the head's place is empty")
	F = faith_get("New Creed")
	religion_probe_check(faith_head_open(F) && !L.religious_leader, "one vote on the first day does not settle it")
	F["vacant_at"] -= 864000 * 2
	faith_vote_resolve(F)
	L.faith_sync()
	religion_probe_check(L.religious_leader && !faith_head_open(F), "a clear lead after a day settles it")
	religion_probe_check(islist(F["log"]) && F["log"].len >= 10, "every step goes in the faith's record")
	// Saved and travelling: the record survives a clean.
	var/list/again = faith_clean(F, "New Creed")
	religion_probe_check(islist(again["steps"]) && again["steps"]["probemember"]["step"] == "anathema" && again["titles"]["novice"] == "Seeker", "steps and titles survive a clean")
	faith_register("Temple", "Knowledge", "Clerics", "Sun", "#000000", "#FFFFFF")
	// An old saved world's positional rows move into the registry once.
	map.custom_religions["Old Creed"] = list(null, "Combat", 5, "Moon", "#111111", "#222222", "Monks")
	map.custom_religions["Temple"] = list(null, "Combat", 5, "Skull", "#333333", "#444444", "Cultists")
	faith_absorb_legacy()
	var/list/old = faith_get("Old Creed")
	religion_probe_check(islist(old) && old["style"] == "Monks" && old["symbol"] == "Moon" && old["color2"] == "#222222" && !("points" in old), "legacy rows are absorbed without their points")
	religion_probe_check(faith_style("Temple") == "Clerics" && !map.custom_religions.len, "an absorbed row never overwrites a registered faith, and the old list is emptied")
	religion_probe_check(!faith_register("Bad", "Combat", "Shamans", "Star", "red", "#FFFFFF") || faith_get("Bad")["color1"] == "#000000", "bad colours are cleaned")
	religion_probe_check(!faith_register("none", "Combat", "Shamans", "Star", "#000000", "#FFFFFF") && !faith_get("none"), "the name none is refused")
	// Rows waiting for a world load to end are still known, then absorbed after it.
	persistence_active_operation = TRUE
	map.custom_religions["Late Creed"] = list(null, "Production", 2, "Sun", "#555555", "#666666", "Priests")
	religion_probe_check(faith_style("Late Creed") == "Priests" && map.custom_religions.len, "a row pending during a world load is still known")
	persistence_active_operation = FALSE
	faith_registry()
	religion_probe_check(!map.custom_religions.len && islist(faith_registry_cache["Late Creed"]), "the pending row is absorbed on the next read after the load")
	// A saved world never registers over a half-written shared file.
	var/old_persistence = map.persistence
	var/list/old_cache = faith_registry_cache
	map.persistence = TRUE
	var/registry_path = faith_registry_path()
	fdel(registry_path)
	text2file("{\"Old Creed\":{\"na", registry_path)
	religion_probe_check(!faith_register("Torn Creed", "Combat", "Shamans", "Star", "#000000", "#FFFFFF"), "registration is refused on a torn read")
	religion_probe_check(findtext(file2text(registry_path), "{\"Old Creed\":{\"na") == 1 && !findtext(file2text(registry_path), "Torn Creed"), "a torn shared file is never written over")
	fdel(registry_path)
	map.persistence = old_persistence
	faith_registry_cache = old_cache
	map.tribes = FALSE
	K.religion = "Father in the Sky"
	K.abandon_religion()
	religion_probe_check(K.religion == "Father in the Sky", "unsupported maps still block the membership verb")
