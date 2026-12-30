// This enables durable beds on the test map only. The actions, sleep and
// province rules below run on the compiled game, with no client attached.
/obj/map_metadata/observe_probe/var/bed_fixture = FALSE

/proc/observe_bed_lease(x, assigned = TRUE)
	var/datum/agent_character/player = observe_character(x, 26, "Bed fixture [x]")
	var/mob/living/human/H = player.body
	var/account = "bedfixture[x]"
	var/owner = owner_key_for(account, 2)
	agent_characters -= H
	H.take_persistence_ownership(owner)
	var/obj/structure/bed/B = new(H.loc)
	if (assigned)
		B.persistence_bed_owner_ckey = owner
	var/linked_id = "3000000000000000[x]"
	text2file("[account]=[linked_id]", "SQL/approved.txt")
	var/datum/agent_character/disconnect/C = agent_control.record_disconnect_protection(H, account, owner, linked_id)
	// The existing probe covers the real grace period. Begin these cases at its end.
	C.starts_at = world.time
	return C

/proc/observe_bed_queue(datum/agent_character/disconnect/C, mixed = FALSE)
	var/list/seen = observe_call("observe", C, list())
	var/list/actions = list(list("do" = "settle_bed"))
	if (mixed)
		actions += list(list("do" = "wait", "ticks" = 1))
	return observe_call("queue", C, list("guard" = seen["queue"]["guard"], "_request_id" = "bed-[C.queue_serial]", "actions" = actions))


/proc/observe_disconnect_return_route()
	var/datum/agent_character/disconnect/walker = observe_bed_lease(21)
	var/mob/living/human/H = walker.body
	var/obj/structure/bed/B = walker.assigned_bed_here()
	var/turf/origin = get_turf(H)
	var/turf/goal = locate(21, 23, 1)
	B.forceMove(goal)

	var/datum/agent_character/disconnect/reconnected = observe_bed_lease(25)
	var/mob/living/human/R = reconnected.body
	var/obj/structure/bed/RB = reconnected.assigned_bed_here()
	RB.forceMove(locate(25, 20, 1))
	var/turf/reconnect_origin = get_turf(R)
	agent_control.check_disconnect_grace(walker)
	agent_control.check_disconnect_grace(reconnected)
	sleep(1)
	var/turf/at_reconnect = get_turf(R)
	var/reconnect_after_step = reconnected.route_running && at_reconnect != reconnect_origin
	agent_control.player_reconnected(reconnected.account)
	sleep(25)
	observe_check(reconnect_after_step && get_turf(R) == at_reconnect && !R.inducedSSD && !agent_control.disconnect_bed_settling?[reconnected.account], "reconnect interrupts an ordinary route without applying a later step")
	observe_check(get_turf(H) == goal && get_turf(H) != origin && !!agent_control.disconnect_bed_settling?[walker.account] && !H.inducedSSD, "disconnect protection walks to the exact assigned bed and begins ordinary settling")
	sleep(10 SECONDS + 3)
	observe_check(H.inducedSSD && !H.offline_sleep_protected() && get_turf(H) == goal && B.persistence_bed_owner_ckey == walker.owner, "the routed Gaia body completes ordinary vulnerable sleep")
	observe_check(character_rest_resting(walker.account, owner_key_slot(walker.owner)), "a disconnected body that settles notes its rest for the cartographer's room")

	var/datum/agent_character/disconnect/missing = observe_bed_lease(27, assigned = FALSE)
	var/mob/living/human/F = missing.body
	var/turf/stayed = get_turf(F)
	agent_control.check_disconnect_grace(missing)
	sleep(4)
	observe_check(get_turf(F) == stayed && !F.inducedSSD, "a missing assigned bed leaves the body idle")
	agent_control.revoke_disconnect_protection(missing.account)

	var/datum/agent_character/disconnect/blocked = observe_bed_lease(26)
	var/mob/living/human/N = blocked.body
	var/obj/structure/bed/NB = blocked.assigned_bed_here()
	var/turf/blocked_origin = get_turf(N)
	NB.forceMove(locate(26, 22, 1))
	var/obj/obstruction = new(NB.loc)
	obstruction.density = TRUE
	agent_control.check_disconnect_grace(blocked)
	observe_check(get_turf(N) == blocked_origin && !agent_control.disconnect_bed_settling?[blocked.account] && NB.persistence_bed_owner_ckey == blocked.owner, "an obstructed assigned bed leaves the body and the assignment in place")
	agent_control.revoke_disconnect_protection(blocked.account)
	qdel(obstruction)

	// The needs planner (disconnect_needs.dm): danger first, then thirst, hunger, warmth and rest.
	var/datum/agent_character/disconnect/threatened = observe_bed_lease(28, assigned = FALSE)
	var/mob/living/human/T = threatened.body
	var/mob/living/simple_animal/hostile/wolf/W = new(locate(28, 24, 1))
	W.behaviour = "wander"
	W.target_mob = null
	var/turf/standing = get_turf(T)
	var/wolf_health = W.health
	agent_control.check_disconnect_grace(threatened)
	observe_check(get_turf(T) == standing, "an animal that is not hunting the body does not make it run")
	W.behaviour = "hostile"
	W.target_mob = T
	sleep(15)
	observe_check(get_dist(T, W) > get_dist(standing, W) && W.health == wolf_health && !T.inducedSSD, "an animal hunting the body makes it run, with no strike")
	agent_control.revoke_disconnect_protection(threatened.account)
	qdel(W)

	// A bite later in the lease, with no new grace check or bed walk, still gets a retreat.
	var/datum/agent_character/disconnect/late = observe_bed_lease(29, assigned = FALSE)
	var/mob/living/human/L = late.body
	var/mob/living/simple_animal/hostile/wolf/LW = new(locate(29, 27, 1))
	LW.behaviour = "defends"
	LW.target_mob = null
	var/turf/late_standing = get_turf(L)
	agent_control.check_disconnect_grace(late)
	observe_check(late.guarding && get_turf(L) == late_standing, "the lease planner starts with nothing to answer")
	sleep(15)
	LW.target_mob = L
	observe_check(get_turf(L) == late_standing && LW.AttackTarget(), "a later ordinary wolf bite lands mid-lease")
	sleep(15)
	observe_check(get_dist(L, LW) > get_dist(late_standing, LW) && !L.inducedSSD, "the lease planner retreats from a bite after the grace check")
	agent_control.revoke_disconnect_protection(late.account)
	sleep(12)
	observe_check(!late.guarding, "the lease planner stops once the lease ends")
	qdel(LW)

	observe_disconnect_needs()

/proc/observe_needs_lease(x, y)
	var/datum/agent_character/player = observe_character(x, y, "Needs fixture [x]")
	var/mob/living/human/H = player.body
	var/account = "needsfixture[x]"
	var/owner = owner_key_for(account, 2)
	agent_characters -= H
	H.take_persistence_ownership(owner)
	var/linked_id = "3100000000000000[x]"
	text2file("[account]=[linked_id]", "SQL/approved.txt")
	var/datum/agent_character/disconnect/C = agent_control.record_disconnect_protection(H, account, owner, linked_id)
	C.starts_at = world.time
	return C

/proc/observe_needs_drink(mob/living/human/H, reagent)
	var/obj/item/weapon/reagent_containers/food/drinks/D = new(H.loc)
	D.reagents.add_reagent("water", 30)
	if (reagent)
		D.reagents.add_reagent(reagent, 5)
	H.put_in_active_hand(D)
	return D

/proc/observe_needs_food(mob/living/human/H, raw = FALSE)
	var/obj/item/weapon/reagent_containers/food/snacks/cookie/F = new(H.loc)
	F.raw = raw
	H.put_in_active_hand(F)
	return F

/proc/observe_disconnect_needs()
	var/datum/agent_character/disconnect/thirsty = observe_needs_lease(3, 10)
	var/mob/living/human/A = thirsty.body
	A.water = 0
	var/obj/item/weapon/reagent_containers/food/drinks/clean = observe_needs_drink(A)
	var/datum/agent_character/disconnect/germs = observe_needs_lease(5, 10)
	var/mob/living/human/B = germs.body
	B.water = 0
	var/obj/item/weapon/reagent_containers/food/drinks/dirty = observe_needs_drink(B, "cholera")
	var/datum/agent_character/disconnect/hungry = observe_needs_lease(7, 10)
	var/mob/living/human/C = hungry.body
	C.nutrition = 0
	C.calories = CALORIE_HEALTHY - 1
	var/obj/item/weapon/reagent_containers/food/snacks/cooked = observe_needs_food(C)
	var/datum/agent_character/disconnect/raw_only = observe_needs_lease(9, 10)
	var/mob/living/human/D = raw_only.body
	D.nutrition = 0
	D.calories = CALORIE_HEALTHY - 1
	var/obj/item/weapon/reagent_containers/food/snacks/raw = observe_needs_food(D, TRUE)
	var/datum/agent_character/disconnect/acid_fed = observe_needs_lease(13, 10)
	var/mob/living/human/AF = acid_fed.body
	AF.nutrition = 0
	AF.calories = CALORIE_HEALTHY - 1
	var/obj/item/weapon/reagent_containers/food/snacks/laced = observe_needs_food(AF)
	laced.reagents.add_reagent("sacid", 2)
	var/datum/agent_character/disconnect/masked = observe_needs_lease(17, 10)
	var/mob/living/human/MK = masked.body
	MK.water = 0
	MK.nutrition = 0
	MK.calories = CALORIE_HEALTHY - 1
	var/obj/item/clothing/mask/gas/mask = new(MK.loc)
	MK.equip_to_slot_or_del(mask, slot_wear_mask)
	var/obj/item/weapon/reagent_containers/food/drinks/behind_mask = observe_needs_drink(MK)
	var/datum/agent_character/disconnect/fed = observe_needs_lease(11, 10)
	var/mob/living/human/E = fed.body
	var/obj/item/weapon/reagent_containers/food/snacks/kept = observe_needs_food(E)
	var/datum/agent_character/disconnect/empty_stomach = observe_needs_lease(21, 10)
	var/mob/living/human/ES = empty_stomach.body
	ES.nutrition = 0
	ES.calories = CALORIE_START
	var/obj/item/weapon/reagent_containers/food/snacks/kept_empty_stomach = observe_needs_food(ES)
	for (var/datum/agent_character/disconnect/lease in list(thirsty, germs, hungry, raw_only, fed, acid_fed, masked, empty_stomach))
		agent_control.check_disconnect_grace(lease)
	sleep(5)
	observe_check(clean.reagents.total_volume < 30, "a thirsty body drinks clean water it carries")
	observe_check(dirty.reagents.total_volume == 35, "a thirsty body leaves a drink with germs in it")
	observe_check(cooked.bitecount > 0, "a hungry body eats safe food it carries")
	observe_check(raw.bitecount == 0, "a hungry body leaves raw food alone")
	observe_check(kept.bitecount == 0, "a fed body keeps its food")
	observe_check(kept_empty_stomach.bitecount == 0, "an empty stomach with healthy calories keeps its food")
	observe_check(laced.bitecount == 0, "a hungry body leaves food with acid in it")
	observe_check(MK.wear_mask == mask && behind_mask.reagents.total_volume == 30 && masked.has_failed(behind_mask) == FALSE, "a masked body keeps its mask on and skips the drink")
	for (var/datum/agent_character/disconnect/lease in list(thirsty, germs, hungry, raw_only, fed, acid_fed, masked, empty_stomach))
		agent_control.revoke_disconnect_protection(lease.account)

	var/datum/agent_character/disconnect/cold = observe_needs_lease(15, 10)
	var/mob/living/human/F = cold.body
	var/obj/structure/brazier/fire = new(locate(15, 14, 1))
	fire.on = TRUE
	fire.fuel = 1000
	F.bodytemperature = 280
	agent_control.check_disconnect_grace(cold)
	observe_check(cold.route_running, "a cold body sets off towards a lit brazier in sight")
	sleep(4 SECONDS)
	observe_check(get_dist(F, fire) == 1 && !F.inducedSSD, "a cold body stands beside the fire")
	agent_control.revoke_disconnect_protection(cold.account)
	qdel(fire)

	// A body settling into its bed gets up for an animal hunting it, and keeps its lease.
	var/datum/agent_character/disconnect/sleeper = observe_bed_lease(23, assigned = TRUE)
	var/mob/living/human/SL = sleeper.body
	var/turf/bedside = get_turf(SL)
	agent_control.check_disconnect_grace(sleeper)
	sleep(2)
	var/was_settling = !!agent_control.disconnect_bed_settling?[sleeper.account]
	var/mob/living/simple_animal/hostile/wolf/SW = new(locate(23, 23, 1))
	SW.behaviour = "hunt"
	SW.target_mob = SL
	sleep(15)
	observe_check(was_settling && !agent_control.disconnect_bed_settling?[sleeper.account] && get_turf(SL) != bedside && sleeper.still_registered() && !SL.inducedSSD, "a settling body gets up and runs from a hunting animal without losing its lease")
	agent_control.revoke_disconnect_protection(sleeper.account)
	qdel(SW)

	var/datum/agent_character/disconnect/returning = observe_needs_lease(19, 10)
	var/mob/living/human/G = returning.body
	G.water = 0
	var/obj/item/weapon/reagent_containers/food/drinks/left = observe_needs_drink(G)
	agent_control.player_reconnected(returning.account)
	agent_control.check_disconnect_grace(returning)
	sleep(5)
	observe_check(left.reagents.total_volume == 30 && !returning.guarding, "a player who is back gets no planner")

/proc/observe_bed_settling_checks()
	var/obj/map_metadata/observe_probe/M = map
	var/prior_map_id = map.ID
	var/prior_persistence = map.persistence
	map.persistence = TRUE
	M.bed_fixture = TRUE
	map.ID = MAP_NOMADS_GAIA
	agent_control.disconnect_protection_agent = observe_identity().name

	fdel("SQL/approved.txt")
	var/datum/agent_character/disconnect/unlinked = observe_bed_lease(3)
	var/mob/living/human/U = unlinked.body
	var/datum/agent_character/disconnect/gaia = observe_bed_lease(4)
	var/mob/living/human/G = gaia.body
	var/obj/structure/bed/GB = gaia.assigned_bed_here()
	var/obj/structure/bed/UB = unlinked.assigned_bed_here()
	GB.note_persistence_bed_placement(G)
	UB.note_persistence_bed_placement(U)
	fdel(persistence_starter_kit_path(gaia.owner))
	fdel(persistence_starter_kit_path(unlinked.owner))
	observe_check(GB.persistence_bed_placed_by == gaia.owner && UB.persistence_bed_placed_by == unlinked.owner, "durable owners can set up their own beds")
	var/list/seen = observe_call("observe", gaia, list())
	observe_check(seen["disconnect_protection"]["can_settle_bed"], "an eligible assigned bedside is offered to the disconnect controller")
	observe_check(!islist(observe_bed_queue(gaia, mixed = TRUE)) && !gaia.queue_serial, "the guarded queue refuses a mixed bedside plan")
	var/at_start = world.time
	gaia.expires_at = at_start + 6
	unlinked.expires_at = gaia.expires_at
	observe_bed_queue(unlinked)
	var/list/accepted = observe_bed_queue(gaia)
	sleep(2)
	var/datum/agent_bed_settling/S = agent_control.disconnect_bed_settling?[gaia.account]
	observe_check(islist(accepted) && S?.delay == 10 SECONDS && S.deadline >= at_start + 10 SECONDS && !G.inducedSSD, "Gaia settling starts a real ten-second wait before sleep")
	observe_check(persistence_starter_kit_allowed(gaia.owner), "an admitted sleep timer cannot retire the starter kit")
	sleep(6)
	var/expired = observe_call("observe", gaia, list())
	observe_check(istext(expired) && findtext(expired, "forbidden") && agent_control.disconnect_bed_settling?[gaia.account] == S && !G.inducedSSD, "a near-expiry Gaia lease ends while only its ordinary sleep timer remains")

	var/unlinked_expired = observe_call("observe", unlinked, list())
	observe_check(istext(unlinked_expired) && agent_control.disconnect_bed_settling?[unlinked.account], "a second admitted sleep survives only expiry of its action lease")
	fdel("SQL/approved.txt")
	text2file("[gaia.account]=[gaia.linked_id]", "SQL/approved.txt")
	observe_check(reload_verified_access_list("approved"), "a current valid revision unlinks only one settling owner")
	sleep(1 SECOND + 2)
	observe_check(!agent_control.disconnect_bed_settling?[unlinked.account] && !U.inducedSSD && agent_control.disconnect_bed_settling?[gaia.account] == S, "unlink revokes a yielded sleep after lease expiry without interrupting the other owner")

	// Exercise normal queue records and takeover handlers with whichever condition changes.
	for (var/x in 5 to 13)
		var/datum/agent_character/disconnect/case_lease = observe_bed_lease(x, assigned = x != 5)
		var/mob/living/human/H = case_lease.body
		var/obj/structure/bed/B = locate(/obj/structure/bed) in H.loc
		if (x == 5 || x == 6)
			if (x == 6)
				B.persistence_bed_owner_ckey = owner_key_for(case_lease.account, 3)
			var/refused = observe_bed_queue(case_lease)
			observe_check(istext(refused) && findtext(refused, "forbidden") && !H.inducedSSD, x == 5 ? "an unassigned bed cannot be claimed" : "another slot's bed cannot be used")
			agent_control.revoke_disconnect_protection(case_lease.account)
			continue
		observe_bed_queue(case_lease)
		sleep(2)
		var/started = !!agent_control.disconnect_bed_settling?[case_lease.account]
		var/reason
		switch (x)
			if (7)
				agent_control.player_reconnected(case_lease.account)
				reason = "reconnect"
			if (8)
				agent_control.player_took_control(H, case_lease.account)
				reason = "human takeover handler"
			if (9)
				H.forceMove(locate(x, 27, 1))
				reason = "changed body placement"
			if (10)
				B.forceMove(locate(x, 27, 1))
				reason = "moved bed"
			if (11)
				B.persistence_bed_owner_ckey = owner_key_for(case_lease.account, 3)
				reason = "bed reassignment"
			if (12)
				H.take_persistence_ownership(owner_key_for(case_lease.account, 3))
				reason = "changed durable slot"
			if (13)
				B.anchored = FALSE
				reason = "unfastened bed"
		if (x == 7 || x == 8)
			observe_check(!agent_control.disconnect_bed_settling?[case_lease.account], "[reason] clears the separate timer synchronously")
		sleep(2)
		observe_check(started && !agent_control.disconnect_bed_settling?[case_lease.account] && !H.inducedSSD, "[reason] cancels admitted sleep")

	var/datum/agent_character/disconnect/filthy = observe_bed_lease(14)
	var/mob/living/human/K = filthy.body
	K.hygiene = HYGIENE_LEVEL_DIRTY - 1
	var/refused_sleep = observe_bed_queue(filthy)
	observe_check(istext(refused_sleep) && findtext(refused_sleep, "forbidden") && !K.inducedSSD, "ordinary Sleep hygiene also prevents offline admission")
	agent_control.revoke_disconnect_protection(filthy.account)
	var/datum/agent_character/disconnect/obstructed = observe_bed_lease(15)
	observe_character(15, 26, "Bystander at bed")
	refused_sleep = observe_bed_queue(obstructed)
	observe_check(istext(refused_sleep) && findtext(refused_sleep, "forbidden"), "an obstructed assigned bed cannot start settling")
	agent_control.revoke_disconnect_protection(obstructed.account)

	sleep(max(1, at_start + 10 SECONDS + 4 - world.time))
	observe_check(G.inducedSSD && !G.offline_sleep_protected() && G.loc == GB.loc && GB.persistence_bed_owner_ckey == gaia.owner, "Gaia sleep finishes in place, vulnerable and without changing bed ownership")

	observe_check(!persistence_starter_kit_allowed(gaia.owner), "real timed sleep in the bed placed by the same slot retires its kit")
	observe_check(character_rest_resting(gaia.account, owner_key_slot(gaia.owner)), "the same settling also records rest for the cartographer's room")
	observe_check(persistence_starter_kit_allowed(unlinked.owner), "interrupted bed sleep leaves the starter kit eligible")
	observe_check(persistence_starter_kit_allowed(owner_key_for(gaia.account, 1)), "completed sleep leaves the sibling slot eligible")
	observe_disconnect_return_route()

	map.ID = "bed_province_fixture"
	var/datum/province_map/P = new
	P.maxx = world.maxx
	P.maxy = world.maxy
	var/row = ""
	for (var/x in 1 to world.maxx)
		row += x <= 17 ? "a" : "b"
	for (var/y in 1 to world.maxy)
		P.rows += row
	M.province_map_cache = P
	M.province_map_loaded = TRUE
	var/list/holders = M.province_holders()
	holders["a"] = list("faction:fixture", 0, 0, null, 0)
	holders["b"] = list("faction:fixture", 0, 0, null, 0)
	var/datum/agent_character/disconnect/province = observe_bed_lease(16)
	var/mob/living/human/R = province.body
	R.civilization = "fixture"
	var/province_start = world.time
	observe_bed_queue(province)
	var/datum/agent_character/disconnect/reclassified = observe_bed_lease(18)
	var/mob/living/human/F = reclassified.body
	F.civilization = "fixture"
	observe_bed_queue(reclassified)
	sleep(2)
	var/datum/agent_bed_settling/L = agent_control.disconnect_bed_settling?[province.account]
	observe_check(L?.delay == 2 MINUTES && L.deadline >= province_start + 2 MINUTES && !R.offline_sleep_protected(), "the real held-province rule requires two minutes before protection")
	observe_check(!!agent_control.disconnect_bed_settling?[reclassified.account], "a second qualifying province begins settling")
	holders["b"] = null
	sleep(1 SECOND + 2)
	observe_check(!F.inducedSSD && !agent_control.disconnect_bed_settling?[reclassified.account], "losing province eligibility cancels the old countdown")

	var/datum/agent_character/disconnect/late_return = observe_bed_lease(17)
	var/mob/living/human/T = late_return.body
	T.civilization = "fixture"
	observe_bed_queue(late_return)
	sleep(2)
	// As their timers do when the five minutes are up.
	for (var/datum/agent_character/disconnect/ended in list(province, late_return))
		ended.expires_at = world.time
		agent_control.expire_disconnect_protection(ended.account, ended)
	expired = observe_call("observe", province, list())
	observe_check(istext(expired) && findtext(expired, "forbidden") && !R.inducedSSD && agent_control.disconnect_bed_settling?[province.account] == L, "a held province never extends a model lease that has run out")
	agent_control.player_reconnected(late_return.account)
	observe_check(!T.inducedSSD && !agent_control.disconnect_bed_settling?[late_return.account], "reconnect revokes settling even after its action lease expires")

	sleep(max(1, province_start + 2 MINUTES + 4 - world.time))
	observe_check(R.inducedSSD && R.offline_sleep_protected() && !T.inducedSSD && !agent_control.disconnect_bed_settling?[province.account], "only uninterrupted province settling finishes through normal protected sleep")

	var/datum/agent_character/disconnect/disabled = observe_bed_lease(19)
	var/mob/living/human/D = disabled.body
	observe_bed_queue(disabled)
	sleep(2)
	var/started = !!agent_control.disconnect_bed_settling?[disabled.account]
	agent_control.disconnect_protection_agent = null
	sleep(1 SECOND + 2)
	observe_check(started && !D.inducedSSD && !agent_control.disconnect_bed_settling?[disabled.account], "withdrawn host policy cancels bedside settling")
	M.bed_fixture = FALSE
	M.province_map_loaded = FALSE
	M.province_map_cache = null
	map.ID = prior_map_id
	map.persistence = prior_persistence
	fdel("SQL/approved.txt")
