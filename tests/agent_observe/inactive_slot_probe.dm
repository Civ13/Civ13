/obj/map_metadata/observe_probe/var/inactive_slot_fixture = FALSE

/mob/living/human/observe_flint_delivery/put_in_active_hand(obj/item/I)
	return FALSE

/mob/living/human/observe_flint_delivery/put_in_inactive_hand(obj/item/I)
	return FALSE

/proc/observe_flint_job_current()
	return TRUE

/proc/observe_interrupted_study_permission(final_check)
	if (!final_check)
		return FALSE
	sleep(1 SECOND)
	return TRUE

/proc/observe_wait_for_inactive_work(datum/agent_character/inactive_slot/first, datum/agent_character/inactive_slot/second)
	var/deadline = world.time + 6 SECONDS
	while ((first.status == "waiting" || second?.status == "waiting") && world.time < deadline)
		sleep(1)
	return first.status == "working" && (!second || second.status == "working")

/proc/observe_job_body(account, x, slot = 2)
	shared_records.add(account, "character_slot", list("slot" = slot, "points" = 100), account)
	character_slot_forget(account)
	var/datum/agent_character/C = observe_character(x, 25, "Fixture worker")
	var/mob/living/human/H = C.body
	agent_characters -= H
	H.take_persistence_ownership(owner_key_for(account, slot))
	new /obj/structure/wild/rock(locate(x, 24, 1))
	new /obj/structure/wild/rock(locate(x, 26, 1))
	return H

/proc/observe_job_queue(datum/agent_character/inactive_slot/J, list/seen, action = "gather_flint")
	var/list/rocks = seen["rocks"]
	var/list/rock = rocks?.len ? rocks[1] : null
	return observe_call("queue", J, list("job" = seen["job"], "guard" = seen["guard"], "_request_id" = "job-[J.queue_serial]", "actions" = list(list("do" = action, "target" = rock?["target"], "ticks" = 1))))

/proc/observe_native_job_worker(datum/agent_character/inactive_slot/first, datum/agent_character/inactive_slot/second)
	var/datum/agent_identity/A = observe_identity()
	A.token = "fixture-only-token-8671-probe-0001"
	text2file("ready", "inactive-worker-ready")
	var/limit = world.time + 4 SECONDS
	while (world.time < limit && (first.status != "working" || second.status != "working"))
		if (fexists("inactive-worker-request"))
			var/query = file2text("inactive-worker-request")
			fdel("inactive-worker-request")
			text2file(agent_control.handle(params2list(query), "127.0.0.1"), "inactive-worker-response")
		sleep(1)
	return first.status == "working" && second.status == "working"

/proc/observe_inactive_slot_jobs()
	var/turf/site = locate(4, 24, 1)
	var/mob/living/human/observe_flint_delivery/collector = new(site)
	var/obj/structure/wild/rock/uncollected = new(site)
	var/datum/resource_stock/stock = uncollected.rock_flint_stock()
	var/before_search = stock.available()
	observe_check(!uncollected.search_rock_flint(collector, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(observe_flint_job_current))) && stock.available() == before_search && !(locate(/obj/item/weapon/flint) in site), "a refused delegated pickup leaves neither a flint nor a stock debit")
	qdel(collector)
	qdel(uncollected)
	var/obj/map_metadata/observe_probe/M = map
	M.inactive_slot_fixture = TRUE
	agent_control.inactive_slot_agent = observe_identity().name
	var/mob/living/human/first = observe_job_body("workerone", 5)
	var/mob/living/human/second = observe_job_body("workertwo", 10)
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "unavailable"), "missing approval authority refuses a new job")
	var/one = "workerone=100000000000000001"
	var/two = "workertwo=100000000000000002"
	text2file("[one]\n[two]", "SQL/approved.txt")
	observe_check(findtext(agent_control.start_inactive_slot_job("workerthree", 2, 1), "Link your Discord"), "an unlinked owner cannot delegate slot one")
	observe_check(!agent_player_discord_link("d:100000000000000003"), "a Discord ID without a durable verified game-account binding grants no authority")
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 1), "eligible"), "a linked owner cannot delegate their selected slot")
	shard_group.enabled = TRUE
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "custody service"), "a shard cannot fall back to standalone admission")
	shard_group.enabled = FALSE
	persistence_player_claims[first.persistence_owner_ckey] = first
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "eligible"), "a pending human claim blocks the inactive grant")
	persistence_player_claims -= first.persistence_owner_ckey
	first.inducedSSD = TRUE
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "eligible"), "an inactive job cannot wake a sleeping character")
	first.inducedSSD = FALSE
	agent_control.disconnect_protection_agent = observe_identity().name
	var/datum/agent_character/disconnect/lease = agent_control.record_disconnect_protection(first, "workerone", first.persistence_owner_ckey, "100000000000000001")
	observe_check(lease && findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "eligible"), "an existing disconnect lease fences the same body from inactive work")
	agent_control.revoke_disconnect_protection("workerone", lease)
	agent_control.disconnect_protection_agent = null
	var/started_one = !agent_control.start_inactive_slot_job("workerone", 1, 2)
	var/started_two = !agent_control.start_inactive_slot_job("workertwo", 1, 2)
	observe_check(started_one && started_two, "two linked accounts can grant one job each")
	if (!started_one || !started_two)
		M.inactive_slot_fixture = FALSE
		return
	var/datum/agent_character/inactive_slot/J1 = agent_control.inactive_slot_jobs["workerone"]
	var/datum/agent_character/inactive_slot/J2 = agent_control.inactive_slot_jobs["workertwo"]
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "other assigned"), "one account cannot stack a second grant")
	var/list/catalog = agent_control.act_character_list(observe_identity(), list())
	observe_check(length(catalog["inactive_jobs"]) == 2, "the configured controller discovers two independent jobs")
	var/list/O1 = observe_call("observe", J1, list())
	var/list/O2 = observe_call("observe", J2, list())
	observe_check(length(O1["rocks"]) == 2 && length(O2["rocks"]) == 2 && !("self" in O1) && !("messages" in O1), "inactive observations expose only eligible targets, no ordinary private observation")
	var/forbidden = observe_job_queue(J1, O1, "wait")
	observe_check(istext(forbidden) && findtext(forbidden, "forbidden") && !J1.queue_serial, "the inactive grant cannot queue ordinary actions")
	observe_check(observe_native_job_worker(J1, J2), "the deterministic model worker starts both accounts through the authenticated queue in the same interval")
	// Publish a valid successor list which unlinks only the first owner.
	fdel("SQL/approved.txt")
	text2file(two, "SQL/approved.txt")
	observe_check(reload_verified_access_list("approved"), "the revised valid verifier list is published")
	observe_check(!J1.can_drive(observe_identity()) && J2.can_drive(observe_identity()), "unlink rejects only the changed account's active grant")
	agent_control.reclaim_inactive_slot(first.persistence_owner_ckey)
	sleep(55)
	observe_check(!first.get_active_hand() && J1.status == "stopped", "unlinked gathering applies no late flint and reclaim requires no link")
	observe_check(istype(second.get_active_hand(), /obj/item/weapon/flint) && J2.status == "completed", "the other owner completes an ordinary flint search after unlink and reclaim")

	fdel("SQL/approved.txt")
	text2file("[one]\n[two]", "SQL/approved.txt")
	second.drop_from_inventory(second.get_active_hand())
	observe_check(!agent_control.start_inactive_slot_job("workerone", 1, 2) && !agent_control.start_inactive_slot_job("workertwo", 1, 2), "fresh grants are scoped independently after the first jobs end")
	J1 = agent_control.inactive_slot_jobs["workerone"]
	J2 = agent_control.inactive_slot_jobs["workertwo"]
	var/old_plan = observe_job_queue(J1, O1)
	observe_check(istext(old_plan) && findtext(old_plan, "forbidden"), "a delayed choice from an older grant cannot act on the same body's new job")
	O1 = observe_call("observe", J1, list())
	O2 = observe_call("observe", J2, list())
	observe_job_queue(J1, O1)
	observe_job_queue(J2, O2)
	observe_check(observe_wait_for_inactive_work(J1, J2), "both queued flint searches begin before reclaim")
	agent_control.reclaim_inactive_slot(first.persistence_owner_ckey)
	observe_check(J1.status == "cancelled" && !J1.queue_guard && J2.status == "working", "manual reclaim cancels only the exact selected slot while another account works")
	sleep(55)
	observe_check(!first.get_active_hand() && istype(second.get_active_hand(), /obj/item/weapon/flint) && J2.status == "completed", "reclaim prevents a yielded success from mutating the reclaimed body or the other job")
	var/list/bodies = map_storage.local_character_bodies(first.persistence_owner_ckey)
	observe_check(bodies.len == 1 && bodies[1] == first, "the entire flow retains the original body without duplicates")

	fdel("SQL/approved.txt")
	text2file("unreadable revision", "SQL/approved.txt")
	observe_check(!reload_verified_access_list("approved") && verified_discord_id("workertwo") && !agent_player_discord_link("workertwo"), "last-good standalone data does not grant AI control during an invalid revision")
	observe_check(findtext(agent_control.start_inactive_slot_job("workertwo", 1, 2), "unavailable"), "an unavailable revision refuses fresh consent without calling it an unlink")
	observe_inactive_job_study(M, first, second, one, two)
	M.inactive_slot_fixture = FALSE
	agent_control.inactive_slot_agent = null

/proc/observe_inactive_job_study(obj/map_metadata/observe_probe/M, mob/living/human/first, mob/living/human/second, one, two)
	var/previous_persistence = M.persistence
	var/previous_books = M.recipe_books
	M.persistence = TRUE
	M.recipe_books = TRUE
	if (!get_research_node("basic_tools"))
		build_research_tree()
	observe_check(!first.timed_study("basic_tools", 100, first, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(observe_interrupted_study_permission))) && !first.study_fraction("basic_tools"), "waiting for final custody after an interrupted read earns no progress")
	fdel("SQL/approved.txt")
	text2file("[one]\n[two]", "SQL/approved.txt")
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2, "study_toolmaking"), "readable"), "study admission requires a readable held chapter")

	var/obj/item/weapon/book/B = new(first.loc)
	B.add_research_chapter("basic_tools")
	first.put_in_active_hand(B)
	first.recipe_knowledge_initialized = TRUE
	first.known_recipe_nodes = list()
	first.note_study_progress("basic_tools", 0.90) // A fixture reader who previously paused ordinary study.
	second.drop_from_inventory(second.get_active_hand())
	observe_check(!agent_control.start_inactive_slot_job("workerone", 1, 2, "study_toolmaking") && !agent_control.start_inactive_slot_job("workertwo", 1, 2), "different owners can assign study and gathering concurrently")
	var/datum/agent_character/inactive_slot/J1 = agent_control.inactive_slot_jobs["workerone"]
	var/datum/agent_character/inactive_slot/J2 = agent_control.inactive_slot_jobs["workertwo"]
	var/list/study_seen = observe_call("observe", J1, list())
	observe_check(study_seen["action"] == "study_toolmaking" && study_seen["ready"], "study observation exposes the supported task without book or chapter contents")
	observe_job_queue(J1, study_seen, "study_toolmaking")
	observe_job_queue(J2, observe_call("observe", J2, list()))
	sleep(14 SECONDS)
	observe_check(first.knows_recipe_node("basic_tools") && J1.status == "completed", "the ordinary guarded study teaches actual Basic Toolmaking knowledge")
	observe_check(!second.knows_recipe_node("basic_tools") && J2.status == "completed", "the other owner completes flint gathering without sharing knowledge")

	second.drop_from_inventory(second.get_active_hand())
	var/obj/item/weapon/book/other_book = new(second.loc)
	other_book.add_research_chapter("basic_tools")
	second.put_in_active_hand(other_book)
	second.recipe_knowledge_initialized = TRUE
	second.known_recipe_nodes = list()
	second.note_study_progress("basic_tools", 0.90)
	var/prior = second.study_fraction("basic_tools")
	observe_check(!agent_control.start_inactive_slot_job("workertwo", 1, 2, "study_toolmaking"), "the second owner can explicitly start a study job")
	J2 = agent_control.inactive_slot_jobs["workertwo"]
	observe_job_queue(J2, observe_call("observe", J2, list()), "study_toolmaking")
	observe_check(observe_wait_for_inactive_work(J2), "the ordinary study wait has started before reclaim")
	agent_control.reclaim_inactive_slot(second.persistence_owner_ckey)
	var/deadline = world.time + 2 SECONDS
	while (J2.queue_running && world.time < deadline)
		sleep(1)
	observe_check(J2.status == "cancelled" && !second.knows_recipe_node("basic_tools") && second.study_fraction("basic_tools") == prior && second.may_do_after, "manual reclaim stops queued study without crediting stale progress")

	M.persistence = previous_persistence
	M.recipe_books = previous_books
