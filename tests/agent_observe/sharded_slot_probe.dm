// These worlds keep their game sockets closed. A file relay supplies transport
// only: the messages still go to two real loopback transfer agents.
/datum/transfer_bridge/observe_custody/var/unlink_on_reclaim = FALSE

/datum/transfer_bridge/observe_custody/request(path, list/body, list/http_meta)
	if (path != "/inactive-custody/lookup" && !(path in list("/inactive-dispatch/take", "/inactive-dispatch/finish", "/inactive-dispatch/submit", "/inactive-dispatch/status", "/save", "/load")))
		observe_check(FALSE, "inactive custody used an unexpected transfer route")
		return null
	var/id = body["id"]
	if (path != "/inactive-custody/lookup")
		body = body.Copy()
		id = md5("relay|[world.time]|[rand(1, 1000000000)]")
		body["relay_path"] = path
		body["relay_id"] = id
	var/request = "custody-request-[id]"
	var/response = "custody-response-[id]"
	text2file(json_encode(body), request)
	var/deadline = world.time + 4 SECONDS
	while (!fexists(response) && world.time < deadline)
		sleep(1)
	if (!fexists(response))
		return null
	var/list/reply = json_decode(file2text(response))
	fdel(response)
	var/list/command = reply?["result"]?["command"]
	if (unlink_on_reclaim && path == "/inactive-dispatch/take" && command?["action"] == "reclaim" && command["owner"] == "@2dispatchone")
		unlink_on_reclaim = FALSE
		fdel("SQL/approved.txt")
		text2file("dispatchtwo=100000000000000022", "SQL/approved.txt")
		observe_check(!agent_player_link_refusal("dispatchtwo", null, TRUE) && !agent_player_discord_link("dispatchone"), "one owner has no current link when their reclaim is handed to the game")
	return reply

/proc/observe_custody_stage(stage)
	text2file(stage, "custody-stage-[stage]")
	var/deadline = world.time + 5 SECONDS
	while (!fexists("custody-done-[stage]") && world.time < deadline)
		sleep(1)
	observe_check(fexists("custody-done-[stage]"), "transfer fixture reached [stage]")

/proc/observe_sharded_slot_jobs(region)
	var/obj/map_metadata/observe_probe/M = map
	M.inactive_slot_fixture = TRUE
	shard_group.enabled = TRUE
	shard_group.group = "fixture"
	shard_group.region = region
	shard_group.kind = "PROVINCE"
	transfer_bridge = new /datum/transfer_bridge/observe_custody
	transfer_bridge.port = 14000 // enables the fixture's isolated request transport
	transfer_bridge.token = "fixture-only"
	transfer_bridge.ledger_base = 0
	agent_control.inactive_slot_agent = observe_identity().name
	if (fexists("remote-faction-order"))
		observe_remote_faction_order()
		return
	if (fexists("remote-workshop"))
		observe_remote_workshop(region)
		return
	if (fexists("workshop-restart"))
		observe_workshop_restart()
		return
	if (fexists("workshop-resume-source"))
		observe_workshop_resume_source()
		return
	if (fexists("remote-study"))
		observe_remote_study(region)
		return
	if (fexists("study-restore.sav"))
		observe_remote_study_restore()
		return
	if (fexists("remote-dispatch"))
		observe_remote_inactive_dispatch()
		return
	if (fexists("realm-race"))
		observe_realm_assignment_race(region)
		return
	text2file("workerone=100000000000000001\nworkertwo=100000000000000002", "SQL/approved.txt")
	if (region == "beta")
		observe_sharded_arrival()
		return
	var/mob/living/human/first = observe_job_body("workerone", 5)
	var/mob/living/human/second = observe_job_body("workertwo", 10)
	first.fully_replace_character_name(first.real_name, "Fixture Traveller")
	first.age = 30
	text2file(first.region_travel_payload(list()), "fixture-traveller.json")
	observe_check(findtext(agent_control.start_inactive_slot_job("workertwo", 1, 2), "custody"), "an eligible body with no explicit home cannot start")
	observe_custody_stage("missing")
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "custody"), "a stale enrolled peer makes a home proof unavailable")
	observe_custody_stage("stale")
	var/datum/agent_character/inactive_slot/prior = agent_control.inactive_slot_jobs?["workerone"]
	var/faction_refusal = agent_control.start_inactive_slot_job("workerone", 1, 2, "complete_work_orders")
	observe_check(findtext(faction_refusal, "through the shard's Characters panel") && agent_control.inactive_slot_jobs?["workerone"] == prior, "funded board work requires typed Characters dispatch on a shard")
	var/started_one = !agent_control.start_inactive_slot_job("workerone", 1, 2)
	var/started_two = !agent_control.start_inactive_slot_job("workertwo", 1, 2)
	observe_check(started_one && started_two, "the authoritative home admits both eligible inactive slots")
	if (!started_one || !started_two)
		return
	var/datum/agent_character/inactive_slot/J1 = agent_control.inactive_slot_jobs["workerone"]
	var/datum/agent_character/inactive_slot/J2 = agent_control.inactive_slot_jobs["workertwo"]
	observe_job_queue(J1, observe_call("observe", J1, list()))
	observe_job_queue(J2, observe_call("observe", J2, list()))
	observe_check(observe_wait_for_inactive_work(J1, J2), "both ordinary flint waits overlap")
	observe_custody_stage("working")
	var/deadline = world.time + 12 SECONDS
	while ((J1.queue_running || J2.queue_running) && world.time < deadline)
		sleep(1)
	observe_check(J1.status == "stopped" && !first.get_active_hand() && !first.get_inactive_hand(), "source escrow interrupts the ordinary callback before a flint award")
	observe_check(J2.status == "completed" && istype(second.get_active_hand(), /obj/item/weapon/flint), "the unaffected owner completes their job")
	observe_check(findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "custody"), "the former home refuses an assignment while its old body is still visible")
	observe_check(length(map_storage.local_character_bodies(first.persistence_owner_ckey)) == 1, "refused work did not create another body at the source")
	qdel(first)

/proc/observe_sharded_arrival()
	var/list/payload = region_travel_decode(file2text("fixture-traveller.json"))
	observe_check(islist(payload), "the ordinary travel payload was carried through the transfer ledger")
	if (!payload)
		return
	var/mob/living/human/H = region_travel_build(payload, locate(5, 25, 1))
	new /obj/structure/wild/rock(locate(5, 24, 1))
	shared_records.add("workerone", "character_slot", list("slot" = 2, "points" = 100), "workerone")
	character_slot_forget("workerone")
	observe_check(region_travel_waiting_body("@2workerone") == H && findtext(agent_control.start_inactive_slot_job("workerone", 1, 2), "eligible"), "the ordinary arrival cannot be delegated while waiting for its owner")
	// The closed fixture supplies the post-reconnect boundary, then exercises
	// the real assignment, queue, wait and award on this same arrived body.
	H.region_arrival_pending = FALSE
	var/refusal = agent_control.start_inactive_slot_job("workerone", 1, 2)
	observe_check(!refusal, "explicit reassignment is accepted on the authoritative destination")
	if (refusal)
		return
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs["workerone"]
	H.scholar_life_id = md5("fixture replacement life")
	observe_check(!J.current() && J.status == "stopped" && !H.get_active_hand(), "a different life cannot inherit the previous grant on the same slot")
	refusal = observe_realm_retry("workerone", 2)
	observe_check(!refusal, "only fresh consent can assign the replacement life")
	if (refusal)
		return
	J = agent_control.inactive_slot_jobs["workerone"]
	var/list/seen = observe_call("observe", J, list())
	observe_job_queue(J, seen)
	var/deadline = world.time + 12 SECONDS
	sleep(2)
	while (J.queue_running && world.time < deadline)
		sleep(1)
	observe_check(J.status == "completed" && istype(H.get_active_hand(), /obj/item/weapon/flint) && !H.get_inactive_hand(), "the new assignment awards exactly one flint to the arrived body")
	observe_check(length(map_storage.local_character_bodies("@2workerone")) == 1 && !J.still_registered(), "the destination has one body and no live grant after completion")

/proc/observe_realm_retry(account, slot)
	var/refusal = agent_control.start_inactive_slot_job(account, 1, slot)
	var/deadline = world.time + 10 SECONDS
	while (findtext(refusal, "already has an inactive job") && world.time < deadline)
		sleep(3)
		refusal = agent_control.start_inactive_slot_job(account, 1, slot)
	return refusal

/proc/observe_realm_peer(peer, milestone)
	var/path = "../realm-[peer]/realm-[milestone]"
	var/deadline = world.time + 25 SECONDS
	var/result
	while (world.time < deadline)
		result = fexists(path) ? trim(file2text(path)) : null
		if (result)
			break
		sleep(1)
	observe_check(!!result, "the other region reached [milestone]")
	return result

/proc/observe_realm_gather(datum/agent_character/inactive_slot/J, description)
	observe_job_queue(J, observe_call("observe", J, list()))
	var/deadline = world.time + 12 SECONDS
	sleep(2)
	while (J.queue_running && world.time < deadline)
		sleep(1)
	observe_check(J.status == "completed" && istype(J.body.get_active_hand(), /obj/item/weapon/flint) && !J.body.get_inactive_hand(), description)

/proc/observe_realm_assignment_race(region)
	var/peer = region == "alpha" ? "beta" : "alpha"
	var/slot = region == "alpha" ? 2 : 3
	var/independent = "[region]worker"
	var/independent_id = region == "alpha" ? "100000000000000011" : "100000000000000012"
	text2file("sharedrace=100000000000000010\n[independent]=[independent_id]", "SQL/approved.txt")
	var/mob/living/human/contender = observe_job_body("sharedrace", 5, slot)
	var/mob/living/human/other = observe_job_body(independent, 10)
	text2file("ready", "realm-ready")
	observe_realm_peer(peer, "ready")
	var/refusal = agent_control.start_inactive_slot_job("sharedrace", 1, slot)
	var/won = !refusal
	observe_check(won || findtext(refusal, "already has an inactive job"), "the concurrent contender is admitted or receives the account-limit refusal")
	text2file(won ? "won" : "busy", "realm-result")
	observe_check(observe_realm_peer(peer, "result") == (won ? "busy" : "won"), "only one of the same account's two home shards acquires")
	var/datum/agent_character/inactive_slot/old = won ? agent_control.inactive_slot_jobs["sharedrace"] : null
	refusal = agent_control.start_inactive_slot_job(independent, 1, 2)
	observe_check(!refusal, "the occupied account does not block an independent owner")
	if (!refusal)
		observe_realm_gather(agent_control.inactive_slot_jobs[independent], "an independent owner actually gathers flint during the shared account's grant")
	text2file("done", "realm-independent")
	observe_realm_peer(peer, "independent")
	if (won)
		var/generation = old.queue_generation
		agent_control.reclaim_inactive_slot(old.owner)
		observe_check(old.status == "cancelled", "the owner can reclaim the realm assignment")
		text2file("done", "realm-revoked")
		observe_realm_peer(peer, "successor")
		observe_check(inactive_slot_authority(old.owner, old.world_key, "award", old.grant_id) == "STALE", "the old worker cannot obtain an award after another shard acquires")
		observe_check(inactive_slot_authority(old.owner, old.world_key, "release", old.grant_id) == "STALE", "a repeated old release cannot clear the successor")
		observe_check(!old.verify_custody(generation) && !contender.get_active_hand(), "the revoked local worker cannot award flint")
		text2file("done", "realm-stale-tested")
		return
	observe_realm_peer(peer, "revoked")
	refusal = observe_realm_retry("sharedrace", slot)
	observe_check(!refusal, "only fresh consent on the other shard reacquires after reclaim")
	text2file("done", "realm-successor")
	observe_realm_peer(peer, "stale-tested")
	if (!refusal)
		observe_realm_gather(agent_control.inactive_slot_jobs["sharedrace"], "the successor still awards exactly one flint after the stale release")
	other.drop_from_inventory(other.get_active_hand())
	refusal = observe_realm_retry(independent, 2)
	observe_check(!refusal, "the independent owner can start a fresh realm grant")
	if (refusal)
		return
	var/datum/agent_character/inactive_slot/unlinked = agent_control.inactive_slot_jobs[independent]
	fdel("SQL/approved.txt")
	text2file("sharedrace=100000000000000010", "SQL/approved.txt")
	var/deadline = world.time + 12 SECONDS
	while (unlinked.still_registered() && world.time < deadline)
		sleep(1)
	observe_check(unlinked.status == "stopped" && !other.get_active_hand(), "unlink cancels even a waiting job without a polling worker")

/proc/observe_remote_inactive_dispatch()
	text2file("dispatchone=100000000000000021\ndispatchtwo=100000000000000022", "SQL/approved.txt")
	var/mob/living/human/first = observe_job_body("dispatchone", 5)
	var/mob/living/human/second = observe_job_body("dispatchtwo", 10)
	transfer_bridge.process_one_inactive_dispatch() // the closed home is awake
	observe_custody_stage("dispatch-start")
	var/datum/agent_character/inactive_slot/J1
	var/datum/agent_character/inactive_slot/J2
	var/deadline = world.time + 8 SECONDS
	while (world.time < deadline)
		transfer_bridge.process_one_inactive_dispatch()
		J1 = agent_control.inactive_slot_jobs?["dispatchone"]
		J2 = agent_control.inactive_slot_jobs?["dispatchtwo"]
		if (J1?.still_registered() && J2?.still_registered())
			break
		sleep(2)
	observe_check(J1?.still_registered() && J2?.still_registered(), "two different owners dispatch concurrently to their awake home")
	if (!J1?.still_registered() || !J2?.still_registered())
		return
	var/list/wrong_selection = list("owner" = first.persistence_owner_ckey, "active" = "dispatchone", "selection" = md5("stale-selection"), "remaining_ds" = 100, "started" = world.timeofday, "grant" = "another", "id" = "another")
	observe_check(agent_control.apply_inactive_dispatch(wrong_selection, "dispatchone", 2, 1, "gather_flint") == "ACTIVE_SLOT", "changed active selection is refused even with a valid home")
	observe_job_queue(J1, observe_call("observe", J1, list()))
	observe_job_queue(J2, observe_call("observe", J2, list()))
	observe_check(observe_wait_for_inactive_work(J1, J2), "both remotely assigned ordinary flint actions overlap")
	var/list/old_reclaim = list("owner" = J1.owner, "grant" = md5("old-grant"))
	observe_check(agent_control.apply_inactive_dispatch(old_reclaim, "dispatchone", 2, 1, "reclaim") == "NO_JOB" && J1.still_registered(), "a stale reclaim cannot cancel the live grant")
	// Change the verifier at the reclaim command boundary, after the relay waits.
	var/datum/transfer_bridge/observe_custody/transport = transfer_bridge
	transport.unlink_on_reclaim = TRUE
	observe_custody_stage("dispatch-reclaim")
	deadline = world.time + 8 SECONDS
	while (J1.status == "working" && world.time < deadline)
		transfer_bridge.process_one_inactive_dispatch()
		sleep(1)
	observe_check(J1.status == "cancelled" && !first.get_active_hand(), "the source reclaims the exact queued job after loss of verification")
	deadline = world.time + 10 SECONDS
	while (J2.queue_running && world.time < deadline)
		sleep(1)
	observe_check(J2.status == "completed" && istype(second.get_active_hand(), /obj/item/weapon/flint) && !second.get_inactive_hand(), "the other remotely assigned job awards one flint")
	observe_check(length(map_storage.local_character_bodies(J1.owner)) == 1 && length(map_storage.local_character_bodies(J2.owner)) == 1, "dispatch used only the two existing bodies")
