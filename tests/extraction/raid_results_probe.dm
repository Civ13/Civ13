// Raid experience, skills that grow on a raid and what is kept after a death.
/proc/extraction_raid_results_probe(obj/map_metadata/extraction_survival/M)
	equipment_assert(extraction_raid_level(list()) == 1 && extraction_raid_level(list("xp" = 99)) == 1 && extraction_raid_level(list("xp" = 100)) == 2 && extraction_raid_level(list("xp" = 299)) == 2 && extraction_raid_level(list("xp" = 300)) == 3 && extraction_level_xp(4) == 600, "levels start at 0, 100, 300 and 600 XP")
	equipment_assert(extraction_progress_valid(list("xp" = 5, "skills" = list("rifle" = 500))) && !extraction_progress_valid(list("xp" = -1)) && !extraction_progress_valid(list("skills" = list("rifle" = 501))) && !extraction_progress_valid(list("skills" = list("magic" = 1))), "only raid skills within their limit are saved")
	var/mob/living/human/H = new(locate(3,3,1))
	H.m_intent = "stealth"
	M.test_owners[H] = "learner"
	equipment_assert(M.admit(H), "learner admitted")
	var/datum/extraction_session/S = H.extraction_session
	H.forceMove(get_turf(S.house))
	var/list/candidate = S.copy_profile()
	candidate["level"] = 2
	candidate["rooms"] = list("range" = 2)
	candidate["skills"] = list("rifle" = 50)
	equipment_assert(S.commit(candidate), "a range and an earned skill are saved")
	var/rifle = H.stats["rifle"][1]
	equipment_assert(M.deploy(H, "PMC") && abs(H.stats["rifle"][1] - rifle - 25) < 0.01, "a raider starts with 20 from the range and 5 learned")
	S.raid_log["started"] = world.time - 10 MINUTES
	S.log_search(1)
	S.log_search(1)
	S.log_search(2)
	M.credit_kill(S, "scavenger")
	H.stats["rifle"][1] += 2
	var/obj/item/extraction_valuable/phone/find = new(H)
	M.codec.set_raid_provenance(find, TRUE)
	M.track_loot(find)
	var/worth = min(100, round(extraction_goods_values()["[find.type]"]["value"] / 10))
	var/obj/effect/extraction_exit/way_out
	for (var/obj/effect/extraction_exit/E in extraction_exits())
		if (E.type == /obj/effect/extraction_exit/manhole) way_out = E
	H.forceMove(get_turf(way_out))
	equipment_assert(M.extract_player(H, way_out) && !S.raid_log, "the raid ends")
	equipment_assert(S.profile["xp"] == 20 + 10 + 120 + worth, "a kill, two containers, ten minutes and one find earn XP, not [S.profile["xp"]]")
	equipment_assert(S.profile["skills"]["rifle"] == 70 && extraction_raid_level(S.profile) == 2, "two points of rifle skill stay")
	H.forceMove(get_turf(S.house))
	equipment_assert(M.deploy(H, "Scav") && abs(H.stats["rifle"][1] - rifle - 27) < 0.01, "the next raid doesn't count anything twice")
	M.credit_kill(S, "scavenger")
	equipment_assert(!S.raid_log["kills"]["scavenger"], "killing your own side earns nothing")
	M.credit_kill(S, "contractor")
	var/xp = S.profile["xp"]
	S.forfeit(S.profile["raid_sequence"])
	equipment_assert(M.end_raid(S, FALSE, "You died on the raid") && S.profile["xp"] == xp + 20 && S.profile["skills"]["rifle"] == 70, "a death keeps skills and half the XP")
	equipment_assert(H.extraction_level == 2, "the raid level goes on the dog tags")
	H.forceMove(get_turf(S.house))
	equipment_assert(M.release(S, FALSE), "learner leaves")
	M.round_participants -= "learner"
	qdel(H)
