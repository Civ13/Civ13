// Structured Frontier Mission Contracts, Primary/Secondary Goals, Objective Structures,
// and automatic Dropship Evacuation unlock upon goal completion.

/datum/frontier_mission
	var/contract_id = "sabotage" // "sabotage", "intel_slice", "vip_rescue", "titan_hunt"
	var/title = "Sabotage Power Conduits"
	var/description = "Destroy or breach 2 IMC power conduits, then extract via dropship."
	var/primary_done = 0
	var/primary_target = 2
	var/primary_complete = FALSE
	var/evac_unlocked = FALSE
	var/sec_spectre_hacked = FALSE
	var/sec_zero_deaths = TRUE
	var/sec_pods_cleared = FALSE
	var/tmp/list/active_pods
	var/tmp/turf/evac_turf

/datum/frontier_mission/New(id = "sabotage")
	..()
	configure_contract(id)

/datum/frontier_mission/proc/configure_contract(id)
	contract_id = id
	primary_done = 0
	primary_complete = FALSE
	evac_unlocked = FALSE
	sec_spectre_hacked = FALSE
	sec_zero_deaths = TRUE
	sec_pods_cleared = FALSE
	switch (id)
		if ("sabotage")
			title = "Sabotage Power Conduits"
			description = "Destroy or breach 2 IMC power conduits, then board the evacuation dropship."
			primary_target = 2
		if ("intel_slice")
			title = "Slice Intel Terminals"
			description = "Hack 2 Frontier intel terminals while holding off drop-pod reinforcements."
			primary_target = 2
		if ("vip_rescue")
			title = "VIP Rescue"
			description = "Locate and escort the trapped Frontier engineer to the evacuation zone."
			primary_target = 1
		if ("titan_hunt")
			title = "Apex Titan Hunt"
			description = "Eliminate the sector's Apex Boss Auto-Titan and recover its core data."
			primary_target = 1
		else
			contract_id = "sabotage"
			title = "Sabotage Power Conduits"
			description = "Destroy or breach 2 IMC power conduits, then board the evacuation dropship."
			primary_target = 2

/datum/frontier_mission/proc/advance_primary(mob/living/human/actor = null, amount = 1)
	if (primary_complete)
		return FALSE
	primary_done = min(primary_target, primary_done + amount)
	if (actor)
		pilot_charge_titan_meter(actor, 20, title)
		frontier_award_squad_xp(actor, 40, title)
	if (primary_done >= primary_target)
		primary_complete = TRUE
		if (!evac_unlocked)
			evac_unlocked = TRUE
			if (actor)
				frontier_award_squad_xp(actor, 60, "[title] complete")
			to_chat(world, SPAN_NOTICE("MISSION COMPLETE: [title]! Dropship evacuation unlocked!"))
			if (istype(evac_turf))
				frontier_start_dropship_evac(evac_turf, 150, 300)
		return TRUE
	return FALSE

/datum/frontier_mission/proc/mark_spectre_hacked(mob/living/human/actor = null)
	if (sec_spectre_hacked)
		return FALSE
	sec_spectre_hacked = TRUE
	if (actor)
		frontier_award_squad_xp(actor, 25, "Spectre hacked")
	return TRUE

/datum/frontier_mission/proc/mark_squad_death()
	sec_zero_deaths = FALSE

/datum/frontier_mission/proc/check_pods_cleared()
	if (!islist(active_pods) || !active_pods.len)
		return FALSE
	for (var/datum/frontier_enemy_pod/pod in active_pods)
		if (!pod.is_cleared())
			return FALSE
	sec_pods_cleared = TRUE
	return TRUE

/datum/frontier_mission/proc/to_tgui_data()
	return list(
		"contract_id" = contract_id,
		"title" = title,
		"description" = description,
		"primary_done" = primary_done,
		"primary_target" = primary_target,
		"primary_complete" = primary_complete,
		"evac_unlocked" = evac_unlocked,
		"secondary" = list(
			list("label" = "Hack a Spectre with Data Knife", "done" = sec_spectre_hacked),
			list("label" = "Zero squad deaths", "done" = sec_zero_deaths),
			list("label" = "Clear all hostile pods", "done" = sec_pods_cleared)))

// Lazy global active mission lookup for the current Frontier round.
var/global/datum/frontier_mission/active_frontier_mission

/proc/frontier_current_mission()
	if (!active_frontier_mission)
		active_frontier_mission = new("sabotage")
	return active_frontier_mission

// ---------------------------------------------------------------------------
// Objective Structures
// ---------------------------------------------------------------------------

/obj/structure/frontier_objective
	name = "mission objective"
	desc = "High-priority Frontier mission objective."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "generator"
	anchored = TRUE
	density = TRUE
	var/completed = FALSE
	var/objective_kind = "sabotage"

/obj/structure/frontier_objective/proc/complete_objective(mob/living/human/actor = null)
	if (completed)
		return FALSE
	completed = TRUE
	visible_message(SPAN_NOTICE("[src] objective completed!"))
	var/datum/frontier_mission/M = frontier_current_mission()
	if (M && M.contract_id == objective_kind)
		M.advance_primary(actor, 1)
	return TRUE

/obj/structure/frontier_objective/conduit
	name = "IMC power conduit"
	desc = "High-voltage power relay. Click to plant a breach charge and sabotage it."
	objective_kind = "sabotage"

/obj/structure/frontier_objective/conduit/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H) || completed)
		return
	H.visible_message(SPAN_WARNING("[H] arms a demolition charge on [src]!"))
	if (!do_after(H, 20, src))
		return
	complete_objective(H)

/obj/structure/frontier_objective/conduit/ex_act(severity)
	if (!completed)
		complete_objective(null)

/obj/structure/frontier_objective/intel_terminal
	name = "Frontier intel terminal"
	desc = "Encrypted data relay. Slice it to pull intel (may trigger drop-pod reinforcements!)."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	objective_kind = "intel_slice"

/obj/structure/frontier_objective/intel_terminal/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H) || completed)
		return
	H.visible_message(SPAN_NOTICE("[H] begins slicing [src]!"))
	if (!do_after(H, 25, src))
		return
	if (complete_objective(H))
		var/turf/T = get_turf(src)
		if (T)
			var/obj/structure/frontier_drop_pod/pod = new(T)
			pod.squad_kind = "spectre"
			pod.deploy_squad(2)
