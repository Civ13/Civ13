// Free Scav runs: the random kit, the wait between runs, and what Scav standing
// goes up and down for.
/proc/extraction_scav_runs_probe(obj/map_metadata/extraction_survival/M)
	for (var/path in extraction_scav_guns())
		for (var/type in list(path, extraction_scav_guns()[path]))
			var/obj/item/sample = new type
			equipment_assert(M.codec.encode(sample), "[type] from a Scav kit can be kept")
			qdel(sample)
	for (var/i in 1 to 20)
		var/list/kit = extraction_scav_kit(pick(-100, 0, 100))
		equipment_assert((locate(/obj/item/weapon/gun/projectile) in kit) && (locate(/obj/item/ammo_magazine) in kit) && (locate(/obj/item/weapon/storage/backpack) in kit), "every kit has a gun, ammunition and a bag")
		for (var/obj/item/I in kit)
			equipment_assert(M.codec.encode(I), "[I.type] from a Scav kit can be kept")
			qdel(I)
	equipment_assert(extraction_scav_wait(list()) == 20 && extraction_scav_wait(list("standing" = list("fence" = 100))) == 10 && extraction_scav_wait(list("standing" = list("fence" = -100))) == 30, "standing changes the wait")
	var/mob/living/human/H = new(locate(3,3,1))
	H.m_intent = "stealth"
	M.test_owners[H] = "scavrunner"
	equipment_assert(M.admit(H), "Scav runner admitted")
	var/datum/extraction_session/S = H.extraction_session
	var/turf/room = get_turf(S.house)
	H.forceMove(room)
	var/obj/item/extraction_salvage/own = new(H)
	equipment_assert(!M.deploy_scav_run(H) && S.profile["state"] == "home", "own gear can't come along")
	own.forceMove(room)
	equipment_assert(M.deploy_scav_run(H) && S.profile["state"] == "raid" && S.profile["raid_faction"] == "Scav" && S.profile["scav_run"] && H.z != S.house.z, "a free Scav run starts")
	var/had = length(S.profile["stash"])
	var/stored = FALSE
	for (var/list/entry in S.profile["stash"])
		if (entry["id"] == own.extraction_item_id) stored = TRUE
	equipment_assert(stored, "own gear stays in the stash")
	var/list/carried = M.player_roots(H)
	equipment_assert(carried.len >= 2 && (locate(/obj/item/weapon/gun/projectile) in carried) && !M.pouch_access(H), "with a kit in hand and the pouch at home")
	for (var/obj/item/I in carried) equipment_assert(!I.extraction_found_in_raid && M.raid_items[I], "the kit is tracked and doesn't count as found")
	// Standing: Scavs are off limits, contractors are fair game.
	equipment_assert(M.credit_kill(S, "scavenger") && extraction_standing(S.profile, "fence") == -4, "killing a Scav costs standing")
	equipment_assert(M.credit_kill(S, "raider", "Scav") && extraction_standing(S.profile, "fence") == -12, "killing a Scav raider costs more")
	equipment_assert(M.credit_kill(S, "raider", "PMC") && M.credit_kill(S, "contractor") && extraction_standing(S.profile, "fence") == -10, "PMCs and contractors earn a little")
	equipment_assert(!extraction_scavs_hate(S.profile) && M.change_scav_standing(S, -10) && extraction_scavs_hate(S.profile), "at -20 Scavs turn on you")
	var/turf/beside
	for (var/turf/T in range(1, H))
		if (T != H.loc && !is_blocked_turf(T)) beside = T
	var/mob/living/simple_animal/hostile/human/extraction/neutral = new(beside)
	M.npcs += neutral
	neutral.next_shot = INFINITY
	neutral.handle_ai()
	equipment_assert(neutral.target_mob == H, "also the Scavs who leave everyone else alone")
	equipment_assert(M.change_scav_standing(S, 20) && !extraction_scavs_hate(S.profile), "and forgive you later")
	neutral.next_decision = 0
	neutral.handle_ai()
	equipment_assert(!neutral.target_mob, "and they stop when forgiven")
	qdel(neutral)
	var/kept = carried.len
	equipment_assert(S.extract(S.profile["raid_sequence"], M.records(carried)) && !S.profile["scav_run"] && extraction_standing(S.profile, "fence") == 2 && length(S.profile["stash"]) == kept + had, "coming back alive keeps the kit and earns standing")
	H.forceMove(room)
	for (var/obj/item/I in carried) I.forceMove(room)
	equipment_assert(extraction_scav_minutes_left(S.profile) >= 19 && !M.deploy_scav_run(H), "the next run has to wait")
	var/list/candidate = S.copy_profile()
	candidate["scav_ready"] = extraction_minutes_now()
	equipment_assert(S.commit(candidate) && M.deploy_scav_run(H), "until the time is up")
	equipment_assert(S.forfeit(S.profile["raid_sequence"]) && !S.profile["scav_run"] && length(S.profile["stash"]) == kept + had && extraction_standing(S.profile, "fence") == 2, "dying on one costs nothing")
	for (var/obj/item/I in M.player_roots(H)) qdel(I)
	// A raider's killer gets the credit.
	H.forceMove(room)
	equipment_assert(M.save_home(S) && M.deploy(H, "Scav"), "the runner deploys as a Scav with own gear")
	var/mob/living/human/V = new(get_turf(H))
	M.test_owners[V] = "scavvictim"
	equipment_assert(M.admit(V), "victim admitted")
	V.forceMove(get_turf(V.extraction_session.house))
	equipment_assert(M.deploy(V, "PMC"), "victim deploys")
	V.lastattacker = H
	equipment_assert(M.credit_raider_kill(V) && extraction_standing(S.profile, "fence") == 3, "the killer of a PMC is credited")
	equipment_assert(!M.credit_raider_kill(H), "nobody is credited for a death without an attacker")
	for (var/mob/living/human/raider in list(H, V))
		raider.extraction_session.forfeit(raider.extraction_session.profile["raid_sequence"])
		raider.forceMove(get_turf(raider.extraction_session.house))
		equipment_assert(M.release(raider.extraction_session), "raider leaves")
		M.round_participants -= M.test_owners[raider]
		qdel(raider)
