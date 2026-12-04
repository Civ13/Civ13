/proc/observe_remote_study(region)
	var/obj/map_metadata/observe_probe/M = map
	M.persistence = TRUE
	M.recipe_books = TRUE
	if (!get_research_node("basic_tools"))
		build_research_tree()
	if (region == "beta")
		observe_remote_study_source()
	else
		observe_remote_study_home()

// Both daemons keep their game sockets closed. Only the Characters client
// boundary is supplied by the fixture; the source uses the real DM submit
// and receipt loop, and the home uses the real dispatch and job queue.
/proc/observe_study_submit(account, action, step)
	var/list/state = character_slot_state(account, TRUE)
	return inactive_dispatch_submit(list(
		"id" = md5("remote-study|[account]|[step]"),
		"owner" = owner_key_for(account, 2),
		"active" = owner_key_for(account, state["active"]),
		"action" = action,
		"selection" = state["selection"]
	))

/proc/observe_study_wait(path, timeout, poll_home = FALSE)
	var/deadline = world.time + timeout
	while (!fexists(path) && world.time < deadline)
		if (poll_home)
			transfer_bridge.process_one_inactive_dispatch()
		sleep(1)
	observe_check(fexists(path), "remote study reached [path]")
	return fexists(path)

/proc/observe_remote_study_source()
	var/mob/living/human/player = observe_job_body("remotereader", 5, 1)
	var/mob/living/human/peer = observe_job_body("remotepeer", 10, 1)
	if (!observe_study_wait("../study-home/study-ready", 10 SECONDS))
		return
	var/assigned = observe_study_submit("remotereader", "study_toolmaking", "first")
	var/gathering = observe_study_submit("remotepeer", "gather_flint", "gather")
	observe_check(assigned == "ASSIGNED" && gathering == "ASSIGNED", "Characters receives both remote assignments: study=[assigned], flint=[gathering]")
	if (assigned != "ASSIGNED" || gathering != "ASSIGNED")
		return
	text2file("ready", "study-assigned")
	if (!observe_study_wait("../study-home/study-overlap", 10 SECONDS))
		return
	var/reclaimed = observe_study_submit("remotereader", "reclaim", "reclaim")
	observe_check(reclaimed == "RECLAIMED", "Characters receives the exact in-flight study reclaim")
	if (reclaimed != "RECLAIMED" || !observe_study_wait("../study-home/study-reclaimed", 14 SECONDS))
		return
	var/reassigned = observe_study_submit("remotereader", "study_toolmaking", "retry")
	observe_check(reassigned == "ASSIGNED", "fresh Characters consent starts a new study grant after reclaim")
	if (reassigned != "ASSIGNED" || !observe_study_wait("../study-home/study-completed", 85 SECONDS))
		return
	var/duplicate = observe_study_submit("remotereader", "study_toolmaking", "duplicate")
	observe_check(duplicate == "INELIGIBLE", "Characters refuses a second award of an already learned chapter")
	text2file("done", "study-duplicate-refused")
	observe_check(!player.knows_recipe_node("basic_tools") && !peer.knows_recipe_node("basic_tools") && !player.get_active_hand() && !peer.get_active_hand(), "neither selected source slot acquires knowledge or flint")

/proc/observe_remote_study_home()
	text2file("remotereader=100000000000000031\nremotepeer=100000000000000032", "SQL/approved.txt")
	var/mob/living/human/student = observe_job_body("remotereader", 5)
	var/mob/living/human/peer = observe_job_body("remotepeer", 10)
	student.forget_recipe_knowledge()
	peer.forget_recipe_knowledge()
	var/obj/item/weapon/book/book = new(student.loc)
	book.add_research_chapter("basic_tools")
	student.put_in_active_hand(book)
	var/discipline = node_discipline("basic_tools")
	var/prior_scholarship = student.scholar_level(discipline)
	var/datum/research_node/node = get_research_node("basic_tools")
	var/study_time = research_chapter_study_time(student, node, book.chapter_language(node.id)) * student.farsight_reading_mult()
	observe_check(inactive_slot_toolmaking_book(student) == book && !student.study_fraction("basic_tools"), "the remote slot can read its held Basic Toolmaking chapter from zero progress")
	transfer_bridge.process_one_inactive_dispatch()
	text2file("ready", "study-ready")
	if (!observe_study_wait("../study-source/study-assigned", 15 SECONDS, TRUE))
		return
	var/datum/agent_character/inactive_slot/first = agent_control.inactive_slot_jobs?["remotereader"]
	var/datum/agent_character/inactive_slot/gather = agent_control.inactive_slot_jobs?["remotepeer"]
	observe_check(first?.queue_registered() && gather?.queue_registered() && first.body == student && gather.body == peer, "the awake home binds both jobs to their existing remote bodies")
	if (!first?.queue_registered() || !gather?.queue_registered())
		return
	observe_job_queue(first, observe_call("observe", first, list()), "study_toolmaking")
	var/deadline = world.time + 5 SECONDS
	while (first.status == "waiting" && world.time < deadline)
		sleep(1)
	observe_job_queue(gather, observe_call("observe", gather, list()))
	sleep(2)
	observe_check(first.status == "working" && !student.may_do_after && gather.status == "working", "ordinary reading and the other owner's flint search overlap")
	text2file("ready", "study-overlap")
	deadline = world.time + 10 SECONDS
	while ((first.queue_running || gather.queue_running) && world.time < deadline)
		transfer_bridge.process_one_inactive_dispatch()
		sleep(1)
	var/list/cancelled = first.queue_results.len == 1 ? first.queue_results[1] : null
	observe_check(first.status == "cancelled" && !first.queue_running && cancelled && !cancelled["ok"] && student.may_do_after && !student.knows_recipe_node("basic_tools") && !student.study_fraction("basic_tools") && student.scholar_level(discipline) == prior_scholarship, "reclaimed reading exits without knowledge, partial credit or scholarship")
	observe_check(gather.status == "completed" && istype(peer.get_active_hand(), /obj/item/weapon/flint) && !peer.get_inactive_hand() && !peer.knows_recipe_node("basic_tools"), "the other owner still receives exactly one flint")
	var/released = inactive_slot_authority(first.owner, first.world_key, "check", first.grant_id)
	observe_check(released == "STALE", "the reclaimed study grant is stale before a retry")
	text2file("ready", "study-reclaimed")

	var/datum/agent_character/inactive_slot/retry
	deadline = world.time + 12 SECONDS
	while (world.time < deadline)
		transfer_bridge.process_one_inactive_dispatch()
		retry = agent_control.inactive_slot_jobs?["remotereader"]
		if (retry != first && retry?.queue_registered())
			break
		sleep(1)
	observe_check(retry != first && retry?.queue_registered() && retry.body == student && retry.grant_id != first.grant_id, "the retry uses a fresh grant on the same slot and life")
	if (!retry?.queue_registered() || retry == first)
		return
	observe_job_queue(retry, observe_call("observe", retry, list()), "study_toolmaking")
	sleep(2)
	deadline = world.time + study_time + 15 SECONDS
	while (retry.queue_running && world.time < deadline)
		transfer_bridge.process_one_inactive_dispatch()
		sleep(5)
	var/list/success = retry.queue_results.len == 1 ? retry.queue_results[1] : null
	var/earned_scholarship = student.scholar_level(discipline)
	observe_check(retry.status == "completed" && success?["ok"] && student.knows_recipe_node("basic_tools") && !student.study_fraction("basic_tools") && earned_scholarship > prior_scholarship && first.status == "cancelled", "ordinary reading finishes from zero and awards the new grant exactly once")
	text2file("ready", "study-completed")
	if (!observe_study_wait("../study-source/study-duplicate-refused", 14 SECONDS, TRUE))
		return
	observe_check(agent_control.inactive_slot_jobs["remotereader"] == retry && student.known_recipe_nodes.len == 1 && student.scholar_level(discipline) == earned_scholarship, "a repeat request cannot grant duplicate knowledge or scholarship")
	observe_check(length(map_storage.local_character_bodies(retry.owner)) == 1 && length(map_storage.local_character_bodies(gather.owner)) == 1, "remote study and reclaim create no additional bodies")
	observe_remote_study_save(student, peer)

/proc/observe_remote_study_save(mob/living/human/student, mob/living/human/peer)
	map.ID = "home_probe"
	map_storage.clear_bookkeeping()
	var/savefile/F = new("study-restore.sav")
	F["/format_version"] << 2
	map_storage.saving_z = 1
	F["/student"] << map_storage.BuildVarDirectory(F, student, 1)
	F["/peer"] << map_storage.BuildVarDirectory(F, peer, 1)
	F["/student_life"] << student.scholar_life_id
	F["/student_scholarship"] << student.scholar_level(node_discipline("basic_tools"))
	F.Flush()

/proc/observe_remote_study_restore()
	map.ID = "home_probe"
	map_storage.clear_bookkeeping()
	if (!get_research_node("basic_tools"))
		build_research_tree()
	var/savefile/F = new("study-restore.sav")
	var/student_entry
	var/peer_entry
	var/student_life
	var/student_scholarship
	F["/student"] >> student_entry
	F["/peer"] >> peer_entry
	F["/student_life"] >> student_life
	F["/student_scholarship"] >> student_scholarship
	var/mob/living/human/student = map_storage.Load_Entry(F, student_entry, starting_loc = locate(5, 25, 1))
	var/mob/living/human/peer = map_storage.Load_Entry(F, peer_entry, starting_loc = locate(10, 25, 1))
	student?.after_load()
	peer?.after_load()
	observe_check(student?.persistence_owner_ckey == "@2remotereader" && student_life && student.scholar_life_id == student_life && student.knows_recipe_node("basic_tools") && student.known_recipe_nodes.len == 1 && student_scholarship > 0 && student.scholar_level(node_discipline("basic_tools")) == student_scholarship, "a new daemon restores the learning and award only on the reader's exact slot and life")
	observe_check(peer?.persistence_owner_ckey == "@2remotepeer" && !peer.knows_recipe_node("basic_tools") && istype(peer.get_active_hand(), /obj/item/weapon/flint), "a new daemon restores the other slot's flint without the reader's knowledge")
