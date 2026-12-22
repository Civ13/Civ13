// Carrying an unconscious raider out of a raid by dragging them to an exit.
/proc/extraction_rescue_probe(obj/map_metadata/extraction_survival/M)
	var/list/raiders = list()
	for (var/name in list("rescuer", "wounded"))
		var/mob/living/human/H = new(locate(3,3,1))
		H.m_intent = "stealth"
		M.test_owners[H] = name
		equipment_assert(M.admit(H), "[name] admitted")
		H.forceMove(get_turf(H.extraction_session.house))
		raiders += H
	var/mob/living/human/A = raiders[1]
	var/mob/living/human/B = raiders[2]
	var/datum/extraction_session/SA = A.extraction_session
	var/datum/extraction_session/SB = B.extraction_session
	var/list/candidate = SA.copy_profile()
	candidate["tasks"] = list("medic_rescue" = list("done" = FALSE, "counts" = list(0)))
	equipment_assert(SA.commit(candidate) && M.deploy(A, "PMC") && M.deploy(B, "PMC"), "two raiders deploy")
	if (!GLOB.stat_set_event) GLOB.stat_set_event = new /decl/observ/stat_set
	var/obj/effect/extraction_exit/manhole/manhole = locate() in extraction_exits()
	var/obj/item/extraction_valuable/phone/find = new(B)
	M.track_loot(find)
	var/obj/item/weapon/storage/backpack/civbag/bag = new(B)
	M.track_loot(bag)
	A.forceMove(get_turf(manhole))
	B.forceMove(get_turf(manhole))
	A.pulling = B
	equipment_assert(!M.wounded_with(A), "a raider who can walk isn't carried")
	B.stat = UNCONSCIOUS
	equipment_assert(M.wounded_with(A) == B && M.carries_backpack(B) && !M.carry_out(A, B, manhole) && SB.profile["state"] == "raid", "a backpack doesn't fit through the manhole")
	bag.forceMove(get_turf(B))
	B.adjustBruteLoss(30)
	equipment_assert(M.extract_player(A, manhole) && SA.profile["state"] == "home" && SB.profile["state"] == "home", "both are out")
	var/stored = FALSE
	for (var/list/entry in SB.profile["stash"])
		if (entry["id"] == find.extraction_item_id) stored = TRUE
	equipment_assert(stored && B.z == SB.house.z && get_dist(B, SB.house) == 0 && !B.getBruteLoss(), "the wounded raider is home, treated, with their things")
	equipment_assert(SA.profile["tasks"]["medic_rescue"]["counts"][1] == 1, "the medic's task counts it")
	M.raid_items -= bag
	qdel(bag)
	for (var/mob/living/human/H in raiders)
		H.stat = CONSCIOUS
		H.forceMove(get_turf(H.extraction_session.house))
		equipment_assert(M.release(H.extraction_session), "raider leaves")
		M.round_participants -= M.test_owners[H]
		qdel(H)
