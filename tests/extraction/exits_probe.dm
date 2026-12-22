// Extraction points with a condition: the hired driver, the gate guard and the
// truce crossing, for two raiders on opposite sides.
/proc/extraction_exits_probe(obj/map_metadata/extraction_survival/M)
	var/obj/effect/extraction_exit/hired_driver/driver = locate() in extraction_exits()
	var/obj/effect/extraction_exit/gate_guard/guard = locate() in extraction_exits()
	var/obj/effect/extraction_exit/truce/truce = locate() in extraction_exits()
	equipment_assert(driver && guard && truce, "the district has a driver, a guard and a truce crossing")
	equipment_assert(!M.vehicle_exit_allowed(driver) && !M.vehicle_exit_allowed(guard) && !M.vehicle_exit_allowed(truce), "cars don't leave by them")
	var/list/raiders = list()
	for (var/name in list("exitpmc", "exitscav"))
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
	equipment_assert((/mob/living/human/proc/extraction_ways_out in A.verbs) && driver.refusal(A), "Ways Out is offered, and no way out works from home")
	equipment_assert(M.deploy(A, "PMC") && M.deploy(B, "Scav"), "a PMC and a Scav deploy")
	A.extraction_ways_out()
	// The driver: money in hand, change back, four seats and one minute.
	A.forceMove(get_turf(driver))
	B.forceMove(get_turf(driver))
	equipment_assert(findtext(driver.refusal(A), "€100") && !M.extract_player(A, driver), "the driver asks for €100")
	var/obj/item/wrong = new /obj/item/extraction_valuable/phone(A)
	driver.attackby(wrong, A)
	equipment_assert(!QDELETED(wrong) && !driver.leaves_at, "the driver doesn't take a phone")
	var/list/notes = extraction_make_notes("EUR", 40)
	for (var/obj/item/I in notes)
		I.forceMove(A)
		driver.attackby(I, A)
	equipment_assert(driver.paid == 40 && !driver.leaves_at && findtext(driver.refusal(B), "€60"), "a part payment is remembered")
	var/before = 0
	for (var/obj/item/stack/I in get_turf(A)) before += extraction_note_face(I)
	notes = extraction_make_notes("EUR", 200)
	for (var/obj/item/I in notes)
		I.forceMove(A)
		if (!driver.leaves_at) driver.attackby(I, A)
	var/left = -before
	for (var/obj/item/stack/I in get_turf(A)) left += extraction_note_face(I)
	for (var/obj/item/stack/I in A.contents) left += extraction_note_face(I)
	equipment_assert(driver.leaves_at && left == 140, "the driver keeps €100 and gives the rest back")
	equipment_assert(!driver.refusal(B) && M.extract_player(B, driver) && SB.profile["state"] == "home" && driver.taken == 1, "someone else rides along")
	driver.leaves_at = world.time
	equipment_assert(driver.refusal(A) == "The driver has left." && !M.extract_player(A, driver), "the driver doesn't wait longer")
	driver.for_round = null
	equipment_assert(driver.available() && !driver.leaves_at, "a new raid round brings the driver back")
	// The guard wants one valuable from each raider.
	A.forceMove(get_turf(guard))
	var/obj/item/cheap = new /obj/item/extraction_salvage(A)
	guard.attackby(cheap, A)
	equipment_assert(!QDELETED(cheap) && guard.refusal(A) && !M.extract_player(A, guard), "workshop parts don't bribe the guard")
	guard.attackby(wrong, A)
	equipment_assert(QDELETED(wrong) && !guard.refusal(A), "a phone does")
	guard.let_through[SA.owner]--
	equipment_assert(guard.refusal(A), "it only counts for this raid")
	// The truce crossing needs both sides.
	equipment_assert(M.save_home(SB) && M.deploy(B, "Scav"), "the Scav deploys again")
	A.forceMove(get_turf(truce))
	equipment_assert(findtext(truce.refusal(A), "together") && !M.extract_player(A, truce), "a PMC alone can't cross")
	B.forceMove(get_turf(truce))
	B.stat = UNCONSCIOUS
	equipment_assert(truce.refusal(A), "an unconscious Scav doesn't count")
	B.stat = CONSCIOUS
	SB.profile["raid_faction"] = "PMC"
	equipment_assert(truce.refusal(A), "two PMCs can't cross")
	SB.profile["raid_faction"] = "Scav"
	equipment_assert(!truce.refusal(A) && !truce.refusal(B) && M.extract_player(A, truce) && SA.profile["state"] == "home", "together the PMC gets out")
	equipment_assert(!truce.refusal(B) && M.extract_player(B, truce) && SB.profile["state"] == "home", "and the Scav follows alone")
	for (var/mob/living/human/H in raiders)
		H.forceMove(get_turf(H.extraction_session.house))
		equipment_assert(M.release(H.extraction_session), "raider leaves")
		M.round_participants -= M.test_owners[H]
		qdel(H)
