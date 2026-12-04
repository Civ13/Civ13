// These worlds keep their game sockets closed. A file relay supplies transport
// only: the messages still go to two real loopback transfer agents.
/datum/transfer_bridge/observe_custody/request(path, list/body, list/http_meta)
	if (path != "/inactive-custody/lookup")
		observe_check(FALSE, "inactive custody used an unexpected transfer route")
		return null
	var/id = body["id"]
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
	var/started_one = !agent_control.start_inactive_slot_job("workerone", 1, 2)
	var/started_two = !agent_control.start_inactive_slot_job("workertwo", 1, 2)
	observe_check(started_one && started_two, "the authoritative home admits both eligible inactive slots")
	if (!started_one || !started_two)
		return
	var/datum/agent_character/inactive_slot/J1 = agent_control.inactive_slot_jobs["workerone"]
	var/datum/agent_character/inactive_slot/J2 = agent_control.inactive_slot_jobs["workertwo"]
	observe_job_queue(J1, observe_call("observe", J1, list()))
	observe_job_queue(J2, observe_call("observe", J2, list()))
	sleep(2)
	observe_check(J1.status == "working" && J2.status == "working", "both ordinary flint waits overlap")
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
	refusal = agent_control.start_inactive_slot_job("workerone", 1, 2)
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
	observe_check(length(map_storage.local_character_bodies("@2workerone")) == 1 && !J.queue_registered(), "the destination has one body and no live grant after completion")
