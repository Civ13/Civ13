#include "research_probe.dm"

// Run in consecutive confined DreamDaemons. The second opens the same disk
// save and restores physical board contents with the game serializer.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

// Both processes share a controllable wall clock for the short test deadline.
var/work_fixture_mail_clock = 10000

/obj/structure/noticeboard/faction_letter_clock/letters_clock()
	return work_fixture_mail_clock

/obj/map_metadata/faction_work_fixture/New()
	map = src

/obj/map_metadata/faction_work_fixture/uses_durable_metadata()
	return TRUE

var/work_fixture_checks = 0
var/list/work_fixture_failures = list()

/proc/work_fixture_check(accepted, label)
	work_fixture_checks++
	world.log << "[accepted ? "PASS" : "FAIL"]: [label]"
	if (!accepted)
		work_fixture_failures += label

/world/Error(exception/e)
	work_fixture_failures += "[e] [e.file]:[e.line]"

/proc/work_fixture_human(x, y, label, faction)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = label
	H.persistence_owner_ckey = ckey(label)
	H.civilization = faction
	H.stat = CONSCIOUS
	H.hand = 0
	return H

/proc/work_fixture_coins(atom/holder)
	var/total = 0
	for (var/obj/item/stack/money/coppercoin/C in holder)
		if (!QDELETED(C))
			total += C.amount
	return total

/proc/work_fixture_goods(obj/structure/noticeboard/B)
	var/total = 0
	for (var/obj/item/faction_work_delivery/D in B)
		for (var/obj/item/stack/material/wood/W in D)
			if (!QDELETED(W))
				total += W.amount
	return total

/proc/work_fixture_create(mob/living/human/leader, mob/living/human/first, mob/living/human/second, mob/living/human/outsider)
	var/obj/structure/noticeboard/B = new /obj/structure/noticeboard/faction_letter_clock(locate(6, 6, 1))
	var/obj/structure/closet/crate/faction_strongbox/vault = new(locate(5, 4, 1))
	work_fixture_check(vault.designate(leader, "Eagles"), "leader designates the real treasury")
	var/obj/item/stack/money/coppercoin/money = new(vault)
	money.amount = 36
	B.ui_act("work_designate", list(), leader, null)
	work_fixture_check(faction_work_board("Eagles") == B, "ordinary board action designates the faction board")
	var/obj/structure/noticeboard/other = new(locate(5, 5, 1))
	work_fixture_check(!other.work_orders_designate(leader), "a faction gets one physical board")
	work_fixture_check(!B.work_orders_read(outsider) && !B.work_orders_post(first, "logs", 1, "copper", 1, FALSE), "outside faction cannot read and member cannot post")
	first.forceMove(locate(11, 6, 1))
	work_fixture_check(!B.work_orders_read(first), "members must reach the board before reading")
	first.forceMove(locate(5, 6, 1))
	work_fixture_check(!B.work_orders_post(leader, "logs", 100, "copper", 2, FALSE) && work_fixture_coins(vault) == 36, "insufficient funds do not change the treasury")

	B.ui_act("work_post", list("commodity" = "logs", "quantity" = "5", "denomination" = "copper", "pay" = "2", "priority" = "urgent"), leader, null)
	var/list/orders = B.work_orders_read(first)
	var/list/posted = orders?.len ? orders[1] : null
	work_fixture_check(posted?["remaining"] == 5 && posted?["urgent"] && work_fixture_coins(vault) == 26, "officer form reserves ten existing coins and posts the urgent order")
	if (!posted)
		return
	var/obj/item/stack/material/wood/a = new(first, 2, FALSE)
	first.put_in_hands(a)
	first.civilization = "Wolves"
	work_fixture_check(!B.work_orders_read(first) && !B.work_orders_deliver(first, posted["id"], a) && a.loc == first && a.amount == 2 && !work_fixture_goods(B) && !work_fixture_coins(first) && work_fixture_coins(B.work_order_find(posted["id"])) == 10, "changing membership after reading leaves held goods and the full reserve untouched")
	first.civilization = "Eagles"
	B.ui_act("work_deliver", list("value" = "[posted["id"]]"), first, null)
	work_fixture_check(work_fixture_coins(first) == 4 && work_fixture_goods(B) == 2, "actual member UI moves two logs and pays exactly four coins")
	work_fixture_check(!B.work_orders_deliver(first, posted["id"], a), "a repeated action cannot reuse the moved stack")
	work_fixture_check(!B.work_orders_cancel(first, posted["id"]), "a regular member cannot cancel")
	var/obj/item/stack/material/wood/outsider_goods = new(outsider, 8, FALSE)
	outsider.put_in_hands(outsider_goods)
	work_fixture_check(!B.work_orders_deliver(outsider, posted["id"], outsider_goods) && outsider_goods.loc == outsider, "nearby outsider cannot turn in")

	var/obj/item/stack/material/wood/b = new(second, 5, FALSE)
	second.put_in_hands(b)
	var/obj/item/stack/material/wood/c = new(first, 6, FALSE)
	first.put_in_hands(c)
	var/list/contenders = list("first" = 0, "second" = 0)
	spawn(0)
		contenders["first"] = B.work_orders_deliver(first, posted["id"], c)
	spawn(0)
		contenders["second"] = B.work_orders_deliver(second, posted["id"], b)
	sleep(2)
	var/turf/first_floor = first.loc
	var/turf/second_floor = second.loc
	work_fixture_check(contenders["first"] + contenders["second"] == 3 && work_fixture_goods(B) == 5 && !B.work_order_find(posted["id"]), "competing members deliver only the three remaining goods and close the order")
	work_fixture_check(work_fixture_coins(first) + work_fixture_coins(second) + work_fixture_coins(first_floor) + work_fixture_coins(second_floor) == 10, "competing members receive exactly the ten reserved coins")
	work_fixture_check(c.amount + b.amount == 8, "the excess stays in the submitters' hands")
	var/obj/item/stale_goods = contenders["first"] ? b : c
	var/mob/living/human/stale_member = contenders["first"] ? second : first
	work_fixture_check(!B.work_orders_deliver(stale_member, posted["id"], stale_goods) && stale_goods.loc == stale_member && c.amount + b.amount == 8 && work_fixture_goods(B) == 5 && work_fixture_coins(first) + work_fixture_coins(second) + work_fixture_coins(first_floor) + work_fixture_coins(second_floor) == 10, "a stale read after another member fills the order conserves goods and pay")

	var/obj/item/stack/material/wood/plank_order_goods = new(leader, 1, FALSE)
	leader.put_in_hands(plank_order_goods)
	work_fixture_check(B.work_orders_post(leader, "logs", 4, "copper", 3, FALSE), "officer posts an order to resume after restart")
	work_fixture_check(B.work_orders_deliver(leader, 2, plank_order_goods) == 1, "partial delivery before restart")
	work_fixture_check(work_fixture_coins(vault) == 14 && work_fixture_coins(B.work_order_find(2)) == 9 && work_fixture_goods(B) == 6, "three balances agree before save")

	work_fixture_letters_create(B, leader, first, outsider)
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("orders.sav")
	F["/format_version"] << 2
	var/board_id = map_storage.BuildVarDirectory(F, B, 1)
	var/vault_id = map_storage.BuildVarDirectory(F, vault, 1)
	F["/fixture_board"] << board_id
	F["/fixture_vault"] << vault_id
	work_fixture_research_create(F)
	F.Flush()

/proc/work_fixture_restore(mob/living/human/leader, mob/living/human/first)
	var/savefile/F = new("orders.sav")
	var/board_id
	var/vault_id
	F["/fixture_board"] >> board_id
	F["/fixture_vault"] >> vault_id
	map_storage.clear_bookkeeping()
	var/obj/structure/noticeboard/B = map_storage.Load_Entry(F, board_id, starting_loc = locate(6, 6, 1))
	var/obj/structure/closet/crate/faction_strongbox/vault = map_storage.Load_Entry(F, vault_id, starting_loc = locate(5, 4, 1))
	var/mob/living/human/research_leader = work_fixture_research_leader()
	var/list/research_state = work_fixture_research_restore(F, research_leader)
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	work_fixture_research_restored(research_state, research_leader)
	work_fixture_check(B && B == faction_work_board("Eagles"), "the saved faction board registers in a fresh DreamDaemon")
	if (!B || !vault)
		return
	var/list/orders = B.work_orders_read(first)
	var/list/row = orders?.len ? orders[1] : null
	work_fixture_check(row?["id"] == 2 && row?["remaining"] == 3 && work_fixture_coins(B.work_order_find(2)) == 9, "the partially filled order and exact escrow survive a restart")
	work_fixture_check(work_fixture_goods(B) == 6 && work_fixture_coins(vault) == 14, "delivered goods and debited strongbox survive the same restart")
	work_fixture_check(B.work_orders_cancel(leader, 2) && !B.work_order_find(2) && work_fixture_coins(vault) == 23, "authorized cancellation refunds only the nine unused physical coins")
	work_fixture_check(!B.work_orders_cancel(leader, 2) && work_fixture_coins(vault) == 23, "replaying cancellation does not duplicate a refund")
	work_fixture_check(B.work_orders_collect(leader) && work_fixture_goods(B) < 6, "an officer retrieves real delivered stock")
	work_fixture_letters_restore(B, leader, first)
	work_fixture_worker(B, leader, first)
	first.forceMove(locate(4, 6, 1))
	work_fixture_plank_order(B, leader)
	work_fixture_discord(B, vault, leader, first)

// Letters between members: refusals, arrival and the sealed envelope survive a save.
/proc/work_fixture_letters_create(obj/structure/noticeboard/B, mob/living/human/leader, mob/living/human/first, mob/living/human/outsider)
	work_fixture_check(B.letters_send_refusal(leader, "Dee Finch", "Hi") && !B.letters_send(leader, "Dee Finch", "Hi"), "a letter to an outsider is refused")
	work_fixture_check(B.letters_send_refusal(leader, "Bo Tanner", "   "), "an empty letter is refused")
	work_fixture_check(B.letters_send_refusal(outsider, "Bo Tanner", "Hi"), "an outsider cannot write through the board")
	var/list/letter = B.letters_send(leader, "Bo Tanner", "Bring <b>logs</b>\nto the mill.")
	work_fixture_check(letter && letter["to_name"] == "Bo Tanner" && letter["from_name"] == "Ada Reeve" && !findtext(letter["text"], "<"), "a letter is addressed by name and loses markup")
	work_fixture_check(!B.letters_for(first.persistence_owner_ckey).len && B.letters_on_the_way(leader.persistence_owner_ckey) == 1, "a letter takes time to arrive")
	for (var/i in 1 to 4)
		B.letters_send(leader, "Bo Tanner", "Letter [i]")
	work_fixture_check(findtext(B.letters_send_refusal(leader, "Bo Tanner", "One more"), "today"), "a character sends at most five letters a day")
	for (var/list/L in B.board_letters)
		// Simulate older saved letters without a delivery receipt alongside one still in flight.
		L["due"] = B.letters_clock() - 10
		L -= "notice"
	letter["due"] = B.letters_clock() + 180

/proc/work_fixture_letters_restore(obj/structure/noticeboard/B, mob/living/human/leader, mob/living/human/first)
	var/list/in_flight = B.board_letters[1]
	var/original_due = in_flight["due"]
	work_fixture_check(original_due > B.letters_clock() && B.letters_for(first.persistence_owner_ckey).len == 4 && B.letters_on_the_way(leader.persistence_owner_ckey) == 1, "the saved letter is still in flight at its original deadline")
	work_fixture_check(!B.letters_collect(leader), "nobody else collects another member's letters")
	// Use the real webhook queue as a local recorder: no network send runs.
	discord_bridge().running = TRUE
	config.webhook_address = "http://127.0.0.1:1/fixture"
	config.webhook_key = "fixture"
	config.webhook_can_fire = TRUE
	B.after_load()
	var/list/arrival_timers = work_fixture_letter_timers(B)
	var/datum/timer/arrival_timer = arrival_timers.len ? arrival_timers[1] : null
	work_fixture_check(!length(discord_bridge().queue) && !(in_flight in B.letters_for(first.persistence_owner_ckey)), "reload neither repeats old notices nor releases the letter early")
	work_fixture_check(arrival_timers.len == 1 && arrival_timer?.wait == original_due - B.letters_clock(), "restore schedules exactly one callback at the original arrival time")
	work_fixture_mail_clock = original_due
	if (arrival_timer)
		deltimer(arrival_timer.id)
		arrival_timer.callback.Invoke()
	work_fixture_check(discord_bridge().queue.len == 1 && findtext(discord_bridge().queue[1], "method=player_notice") && findtext(url_decode(discord_bridge().queue[1]), "Bo Tanner"), "the restored letter queues exactly one notice for its reader")
	B.after_load()
	arrival_timers = work_fixture_letter_timers(B)
	work_fixture_check(!arrival_timers.len && discord_bridge().queue.len == 1 && in_flight["due"] == original_due, "another load refresh neither repeats the notice nor changes the deadline")
	config.webhook_can_fire = FALSE
	discord_bridge().queue.Cut()
	discord_bridge().running = FALSE
	work_fixture_check(B.letters_for(first.persistence_owner_ckey).len == 5 && !B.letters_for(leader.persistence_owner_ckey).len, "arrived letters survive a restart and wait only for their addressee")
	var/count = B.letters_collect(first)
	var/obj/item/weapon/storage/envelope/E = locate() in first
	if (!E)
		E = locate() in get_turf(first)
	var/obj/item/weapon/paper/P = E ? locate(/obj/item/weapon/paper) in E : null
	work_fixture_check(count == 5 && E?.sealed && !E.opened && P && findtext(P.info, "logs") && findtext(P.info, "Ada Reeve"), "the addressee collects sealed envelopes holding each letter")
	work_fixture_check(!B.letters_for(first.persistence_owner_ckey).len && !B.letters_collect(first), "a letter is collected once")
	for (var/obj/item/weapon/storage/envelope/old in first)
		qdel(old)
	for (var/obj/item/weapon/storage/envelope/old in get_turf(first))
		qdel(old)

/proc/work_fixture_letter_timers(obj/structure/noticeboard/B)
	var/list/found = list()
	for (var/datum/timer/T in B._timers)
		if (T.callback.delegate == TYPE_PROC_REF(/obj/structure/noticeboard, letters_arrived))
			found += T
	return found

// Runs one Discord bridge action and returns list(ok, result or error code, detail).
/proc/work_fixture_bridge(action, list/req)
	var/datum/agent_identity/A = new
	A.name = "discordbot"
	A.scopes = list("discord_bridge")
	try
		return list(TRUE, agent_control.dispatch(action, A, req), null)
	catch (var/exception/e)
		if (e.name != "agent_control_error")
			throw e
		return list(FALSE, copytext(e.desc, 1, findtext(e.desc, ":")), copytext(e.desc, findtext(e.desc, ":") + 1))

// An absent, sleeping leader posts and cancels through the board's own procs.
/proc/work_fixture_discord(obj/structure/noticeboard/B, obj/structure/closet/crate/faction_strongbox/vault, mob/living/human/leader, mob/living/human/first)
	var/leader_owner = leader.persistence_owner_ckey
	var/first_owner = first.persistence_owner_ckey
	var/turf/leader_home = leader.loc
	var/coins = work_fixture_coins(vault)
	var/open = 0
	for (var/obj/item/faction_work_order/O in B)
		open++
	leader.persistence_owner_ckey = "d:111111111111111111"
	// The member plays a ckey verified to their Discord ID, the usual case.
	var/approved = file2text("SQL/approved.txt")
	fdel("SQL/approved.txt")
	text2file("workfixturemember=222222222222222222\nworkfixturestaff=444444444444444444", "SQL/approved.txt")
	agent_player_links_current(TRUE)
	first.persistence_owner_ckey = "@2workfixturemember"
	leader.forceMove(locate(12, 12, 1))
	leader.sleeping = 66
	leader.stat = UNCONSCIOUS
	var/list/listed = work_fixture_bridge("orders_list", list("discord" = "111111111111111111"))
	var/list/rows = listed[1] ? listed[2]["characters"] : null
	var/list/row = rows?.len == 1 ? rows[1] : null
	work_fixture_check(row?["slot"] == 1 && row["faction"] == "Eagles" && row["board"] && row["officer"] && row["treasury"] == "ready", "Discord lists the absent leader's board and officer standing")
	var/list/member = work_fixture_bridge("orders_list", list("discord" = "222222222222222222"))
	var/list/member_row = member[1] && length(member[2]["characters"]) == 1 ? member[2]["characters"][1] : null
	work_fixture_check(member_row?["slot"] == 2 && member_row["board"] && !member_row["officer"] && !("treasury" in member_row), "a member's second slot sees orders but no treasury")
	work_fixture_check(!B.work_orders_post(leader, "logs", 2, "copper", 1, FALSE), "the in-game post still needs a conscious officer at the board")
	var/list/refused = work_fixture_bridge("orders_post", list("discord" = "222222222222222222", "slot" = 2, "commodity" = "logs", "quantity" = 2, "denomination" = "copper", "pay" = 1))
	work_fixture_check(!refused[1] && refused[2] == "refused" && findtext(refused[3], "officer") && work_fixture_coins(vault) == coins, "a member's Discord post is refused with the reason")
	var/list/broke = work_fixture_bridge("orders_post", list("discord" = "111111111111111111", "slot" = 1, "commodity" = "logs", "quantity" = 100, "denomination" = "copper", "pay" = 50))
	work_fixture_check(!broke[1] && findtext(broke[3], "strongbox does not hold") && work_fixture_coins(vault) == coins, "an unaffordable Discord post names the missing coins")
	work_fixture_check(open < 8 && coins >= 2, "the board has room and coins for a Discord order")
	var/list/posted = work_fixture_bridge("orders_post", list("discord" = "111111111111111111", "slot" = 1, "commodity" = "logs", "quantity" = 2, "denomination" = "copper", "pay" = 1, "urgent" = TRUE))
	var/order = posted[1] ? posted[2]["id"] : null
	work_fixture_check(order && B.work_order_find(order)?.urgent && work_fixture_coins(vault) == coins - 2 && work_fixture_coins(B.work_order_find(order)) == 2, "the absent leader's Discord post moves exact coins into the board's escrow")
	var/list/missing = work_fixture_bridge("orders_post", list("discord" = "333333333333333333", "slot" = 1, "commodity" = "logs", "quantity" = 1, "denomination" = "copper", "pay" = 1))
	work_fixture_check(!missing[1] && missing[2] == "not_found", "an account with no character here is not found")
	var/list/member_cancel = work_fixture_bridge("orders_cancel", list("discord" = "222222222222222222", "slot" = 2, "order" = order))
	work_fixture_check(!member_cancel[1] && B.work_order_find(order), "a member cannot cancel from Discord")
	var/list/cancelled = work_fixture_bridge("orders_cancel", list("discord" = "111111111111111111", "slot" = 1, "order" = order))
	work_fixture_check(cancelled[1] && !B.work_order_find(order) && work_fixture_coins(vault) == coins, "the Discord cancel refunds the escrow to the strongbox")
	var/list/again = work_fixture_bridge("orders_cancel", list("discord" = "111111111111111111", "slot" = 1, "order" = order))
	work_fixture_check(!again[1] && again[2] == "not_found" && work_fixture_coins(vault) == coins, "replaying a Discord cancel does not refund twice")
	var/list/slots = work_fixture_bridge("ai_slots", list("discord" = "222222222222222222"))
	var/list/slot_rows = slots[1] ? slots[2]["slots"] : null
	work_fixture_check(slot_rows?.len >= 1 && slot_rows[1]["slot"] == 1 && slot_rows[1]["active"] && !isnull(slots[2]["jobs"]), "Discord lists the verified ckey's character slots")
	var/list/bad_job = work_fixture_bridge("ai_request", list("discord" = "222222222222222222", "slot" = 2, "job" = "gather_flint"))
	work_fixture_check(!bad_job[1] && bad_job[2] == "invalid_args", "the flint test job is never offered to Discord")
	var/list/played = work_fixture_bridge("ai_request", list("discord" = "222222222222222222", "slot" = 1, "job" = "status"))
	work_fixture_check(!played[1] && played[2] == "refused" && findtext(played[3], "play now"), "the played character is refused")
	var/list/unlinked = work_fixture_bridge("ai_slots", list("discord" = "111111111111111111"))
	work_fixture_check(!unlinked[1] && unlinked[2] == "not_found", "AI jobs need a verified ckey")
	var/list/stranger = work_fixture_bridge("ai_result", list("job" = "1"))
	work_fixture_check(!stranger[1] && stranger[2] == "not_found", "the bridge cannot read other agents' jobs")
	var/list/mail = work_fixture_bridge("mail_list", list("discord" = "222222222222222222"))
	var/list/mail_row = mail[1] && length(mail[2]["characters"]) == 1 ? mail[2]["characters"][1] : null
	work_fixture_check(mail_row?["board"] && ("Ada Reeve" in mail_row["members"]) && !("Bo Tanner" in mail_row["members"]) && !("Dee Finch" in mail_row["members"]) && isnum(mail[2]["delay"]), "Discord lists fellow members to write to, never the writer or outsiders")
	var/list/sent = work_fixture_bridge("mail_send", list("discord" = "222222222222222222", "slot" = 2, "to" = "ada reeve", "text" = "Meet me at the mill."))
	work_fixture_check(sent[1] && sent[2]["to"] == "Ada Reeve" && isnum(sent[2]["minutes"]), "a Discord letter goes to the member named, whatever the case")
	var/list/mail_after = work_fixture_bridge("mail_list", list("discord" = "222222222222222222"))
	work_fixture_check(mail_after[1] && mail_after[2]["characters"][1]["on_the_way"] == 1, "the writer sees the letter on its way")
	var/list/to_outsider = work_fixture_bridge("mail_send", list("discord" = "222222222222222222", "slot" = 2, "to" = "Dee Finch", "text" = "Hello"))
	work_fixture_check(!to_outsider[1] && to_outsider[2] == "refused" && findtext(to_outsider[3], "No member"), "a letter never reaches someone outside the faction")
	var/list/stranger_mail = work_fixture_bridge("mail_send", list("discord" = "333333333333333333", "slot" = 1, "to" = "Ada Reeve", "text" = "Hello"))
	work_fixture_check(!stranger_mail[1] && stranger_mail[2] == "not_found", "an account with no character here sends no letter")
	work_fixture_discord_view(first)
	leader.persistence_owner_ckey = leader_owner
	first.persistence_owner_ckey = first_owner
	fdel("SQL/approved.txt")
	if (approved)
		text2file(approved, "SQL/approved.txt")
	agent_player_links_current(TRUE)
	leader.sleeping = 0
	leader.stat = CONSCIOUS
	leader.forceMove(leader_home)

// Only the already-admitted slot and timer boundaries are simulated here.
// The planner walks, reads, gathers and delivers through production procs.
/datum/agent_character/inactive_slot/faction_work_fixture
	var/fixture_handed_back = FALSE

/datum/agent_character/inactive_slot/faction_work_fixture/current()
	return !fixture_handed_back

/datum/agent_character/inactive_slot/faction_work_fixture/verify_custody(generation, operation = "award")
	return current() && generation == queue_generation

/datum/agent_character/inactive_slot/faction_work_fixture/work_order_wait(generation, delay, reason)
	status = "waiting"
	detail = reason

/proc/work_fixture_worker(obj/structure/noticeboard/B, mob/living/human/leader, mob/living/human/worker)
	var/datum/agent_character/inactive_slot/faction_work_fixture/J = new
	J.action = "complete_work_orders"
	J.body = worker
	J.controller = new
	J.controller.name = "fixture"
	worker.nutrition = worker.max_nutrition
	worker.water = worker.max_water
	worker.m_intent = "walk"
	worker.forceMove(locate(10, 6, 1))
	worker.put_in_hands(new /obj/item/stack/material/wood(worker, 2, FALSE))
	work_fixture_check(B.work_orders_post(leader, "logs", 2, "copper", 1, FALSE), "post a worker's feasible log order")
	work_fixture_check(B.work_orders_post(leader, "planks", 1, "copper", 1, TRUE), "post a higher priority but infeasible order")
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(worker.x == 9 && !B.work_orders_read(worker), "worker walks one ordinary step and still cannot read from afar")
	for (var/i in 1 to 6)
		J.work_order_cycle(J.queue_generation)
	work_fixture_check(!B.work_order_find(3) && B.work_order_find(4) && work_fixture_coins(worker) == 2, "worker reaches and reads the board and delivers its held logs, skipping infeasible urgent planks")
	var/obj/item/payment = worker.get_active_hand()
	if (payment)
		worker.drop_from_inventory(payment)
	else
		payment = worker.get_inactive_hand()
		if (payment)
			worker.drop_from_inventory(payment)

	var/turf/rock_site = get_step(worker, EAST)
	var/area/A = get_area(rock_site)
	A.location = AREA_OUTSIDE
	var/obj/structure/wild/rock/rock = new(rock_site)
	work_fixture_check(B.work_orders_post(leader, "flint", 1, "copper", 1, TRUE), "post a flint order for ordinary gathering")
	var/datum/resource_stock/stock = rock.rock_flint_stock()
	var/before = stock.available()
	J.work_order_cycle(J.queue_generation)
	sleep(60)
	J.work_order_cycle(J.queue_generation)
	var/obj/item/weapon/flint/F
	for (var/obj/item/faction_work_delivery/D in B)
		F = locate(/obj/item/weapon/flint) in D
		if (F)
			break
	work_fixture_check(F && !F.sharpened && !B.work_order_find(5) && stock.available() == before - 1, "worker gathers real flint and turns it in at the board")

	// Two paid credit deliveries in a row: each tally stick is stowed so the
	// gathering hand is free again, and each delivery is paid exactly once.
	for (var/obj/item/held in list(worker.get_active_hand(), worker.get_inactive_hand()))
		worker.drop_from_inventory(held)
	var/obj/item/weapon/storage/backpack/credit_pack = new(worker)
	worker.equip_to_slot_if_possible(credit_pack, slot_back, FALSE, TRUE)
	var/foils_before = B.credit_foils ? B.credit_foils.len : 0
	var/flint_before = stock.available()
	work_fixture_check(flint_before >= 2 && B.work_orders_post(leader, "flint", 2, "credit", 1, TRUE), "post a two-flint order paid in credit")
	var/credit_order = 0
	for (var/obj/item/faction_work_order/O in B)
		if (O.denomination == "credit" && O.commodity == "flint" && O.remaining > 0)
			credit_order = O.order_id
	for (var/i in 1 to 6)
		if (!B.work_order_find(credit_order))
			break
		J.work_order_cycle(J.queue_generation)
		sleep(60)
	var/list/sticks = list()
	for (var/obj/item/tally_stick/T in credit_pack)
		sticks += T
	var/foils_after = B.credit_foils ? B.credit_foils.len : 0
	work_fixture_check(!B.work_order_find(credit_order) && sticks.len == 2 && foils_after - foils_before == 2 && stock.available() == flint_before - 2, "an inactive gatherer completes two credit deliveries in a row ([J.detail])")
	var/paid_once = sticks.len == 2
	for (var/obj/item/tally_stick/T in sticks)
		if (T.credits != 1 || B.credit_refusal(T))
			paid_once = FALSE
	work_fixture_check(paid_once && worker.has_empty_hand() && !istype(worker.get_active_hand(), /obj/item/tally_stick), "each delivery pays one good one-credit stick and both are stowed")

	worker.water = 0
	var/turf/origin = worker.loc
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(worker.loc == origin && findtext(J.detail, "Paused for"), "survival takes priority over the board")
	J.fixture_handed_back = TRUE
	var/paused = J.detail
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(J.detail == paused, "a stale timer has no effect after handback")

/proc/work_fixture_plan_until(datum/agent_character/inactive_slot/J, obj/structure/noticeboard/B, id)
	var/deadline = world.time + 30 SECONDS
	while (B.work_order_find(id) && J.still_registered() && world.time < deadline)
		if (J.status == "waiting" && world.time >= J.next_action)
			J.work_order_cycle(J.queue_generation)
		sleep(2)
	return !B.work_order_find(id)

/proc/work_fixture_plank_order(obj/structure/noticeboard/B, mob/living/human/leader)
	var/account = "plankworker"
	var/exact_owner = owner_key_for(account, 2)
	var/mob/living/human/H = work_fixture_human(7, 6, "Plank Worker", "Eagles")
	H.take_persistence_ownership(exact_owner)
	H.water = H.max_water
	H.nutrition = H.max_nutrition
	H.m_intent = "walk"
	shared_records.add(account, "character_slot", list("slot" = 2, "points" = 100), account)
	character_slot_forget(account)
	text2file("[account]=100000000000000013", "SQL/approved.txt")
	var/datum/agent_identity/A = new
	A.name = "board-fixture"
	A.scopes = list("characters")
	agent_control.reload()
	agent_control.agents[A.name] = A
	agent_control.inactive_slot_agent = A.name
	var/obj/structure/sawmill/mill = new(locate(10, 6, 1))
	var/turf/tree_site = locate(10, 4, 1)
	var/obj/structure/wild/tree/live_tree/tree = new(tree_site)
	var/obj/item/weapon/material/hatchet/axe = new(H.loc)
	var/obj/item/weapon/flint/sharpened/blade = new(H.loc)
	var/obj/item/weapon/storage/backpack/pack = new(H)
	H.equip_to_slot_if_possible(pack, slot_back, FALSE, TRUE)
	H.put_in_active_hand(axe)
	H.put_in_inactive_hand(blade)
	map.persistence = TRUE
	map.recipe_books = TRUE
	if (!get_research_node("resource_processing"))
		build_research_tree()
	H.recipe_knowledge_initialized = TRUE
	H.known_recipe_nodes = list()
	work_fixture_check(!!agent_control.start_inactive_slot_job(account, 1, 1, "complete_work_orders"), "funded work cannot be granted to the selected slot")
	persistence_player_claims[exact_owner] = H
	work_fixture_check(!!agent_control.start_inactive_slot_job(account, 1, 2, "complete_work_orders"), "an in-progress reconnect claim blocks an inactive assignment")
	persistence_player_claims -= exact_owner
	var/leader_owner = leader.persistence_owner_ckey
	leader.persistence_owner_ckey = owner_key_for("restleader", 1)
	character_away_choose("restleader", 1, FALSE, TRUE)
	var/rest_refusal = agent_control.start_inactive_slot_job(account, 1, 2, "complete_work_orders")
	work_fixture_check(!map.faction_away_works("Eagles") && findtext(rest_refusal, "members rest"), "a leader who has members rest stops board work from starting: [rest_refusal]")
	character_away_choose("restleader", 1, TRUE, TRUE)
	var/refusal = agent_control.start_inactive_slot_job(account, 1, 2, "complete_work_orders")
	work_fixture_check(!refusal, "the verified account can grant the exact inactive slot: [refusal]")
	if (refusal)
		return
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs[account]
	character_away_choose("restleader", 1, FALSE, TRUE)
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(J.current() && J.status == "waiting" && findtext(J.detail, "members rest") && J.faction_work_timer, "a leader's rest choice pauses a running worker, who keeps checking: [J.detail]")
	character_away_choose("restleader", 1, TRUE, TRUE)
	leader.persistence_owner_ckey = leader_owner
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(!findtext(J.detail, "members rest"), "the worker goes on when the leader lets members work again")
	work_fixture_check(!J.faction_wood_plan && !mill.flint_blade_uses && !QDELETED(tree), "missing ordinary sawmill research prevents starting a commission")
	H.known_recipe_nodes = list("resource_processing")
	work_fixture_check(crafting_recipe_allowed(H, "[mill.type]") && B.work_order_find(4), "the worker now knows the ordinary recipe and the real funded order remains open")
	tree.invisibility = H.see_invisible + 1
	work_fixture_check(!J.plan_faction_wood(B), "the worker cannot plan a commission around an unseen tree")
	tree.invisibility = 0
	var/turf/block_site = get_step(H, EAST)
	var/obj/structure/barbwire/barrier = new(block_site)
	work_fixture_check(!J.work_order_route_step(block_site) && H.loc != block_site, "the actual work route rejects a hazardous step")
	qdel(barrier)

	var/fulfilled = work_fixture_plan_until(J, B, 4)
	var/obj/item/stack/material/wood/remaining_logs = locate() in tree_site
	var/obj/item/stack/bark/bark = locate() in mill.loc
	var/obj/item/stack/material/woodplank/delivered
	for (var/obj/item/faction_work_delivery/D in B)
		delivered = locate(/obj/item/stack/material/woodplank) in D
		if (delivered)
			break
	work_fixture_check(fulfilled && delivered?.amount == 1 && work_fixture_coins(pack) == 1 && H.has_empty_hand() && B.work_orders_member(H), "the exact inactive slot returns with one crafted plank and stows its exact pay ([J.status], [J.detail], [H.x],[H.y])")
	work_fixture_check(QDELETED(tree) && remaining_logs?.amount == 6 && mill.flint_blade_uses == 19 && bark?.amount == 1 && QDELETED(blade), "one ordinary tree yield and saw cut conserve the spare logs and bark")
	var/pay_after_work = work_fixture_coins(pack)
	if (fulfilled)
		work_fixture_continue_orders(J, B, leader, mill, pack)
		work_fixture_hauling(J, B, leader)
		pay_after_work = work_fixture_coins(pack)
	var/generation = J.queue_generation
	persistence_player_claims[exact_owner] = H
	work_fixture_check(agent_control.reclaim_inactive_slot(exact_owner) && J.status == "cancelled" && !J.faction_work_timer, "the saved-body reconnect claim reclaims the exact work assignment and cancels its pending retry")
	J.work_order_cycle(generation)
	work_fixture_check(work_fixture_coins(pack) == pay_after_work && !B.work_order_find(4), "the retired grant cannot repeat a delivery after reclaim")
	persistence_player_claims -= exact_owner
	if (fulfilled)
		work_fixture_reclaim_felling(B, leader, H, account, exact_owner)

/proc/work_fixture_continue_orders(datum/agent_character/inactive_slot/J, obj/structure/noticeboard/B, mob/living/human/leader, obj/structure/sawmill/mill, obj/item/weapon/storage/backpack/pack)
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(findtext(J.detail, "no open work orders") && timeleft(J.faction_work_timer) >= 4 SECONDS, "an empty board schedules a delayed recheck on the same grant")
	B.invisibility = J.body.see_invisible + 1
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(findtext(J.detail, "No faction work board in sight") && timeleft(J.faction_work_timer) >= 4 SECONDS, "an unseen board schedules a delayed search")
	B.invisibility = 0
	var/turf/site = locate(9, 4, 1)
	var/obj/structure/wild/tree/live_tree/tree = new(site)
	work_fixture_check(B.work_orders_post(leader, "logs", 2, "copper", 1, TRUE), "a faction posts a fresh funded log order during the same grant")
	var/log_id = B.work_order_serial
	var/list/fillers = list()
	while (B.work_order_delivery_space())
		fillers += new /obj/item/faction_work_delivery(B)
	var/atom/origin = J.body.loc
	J.work_order_cycle(J.queue_generation)
	work_fixture_check(findtext(J.detail, "needs room for deliveries") && timeleft(J.faction_work_timer) >= 4 SECONDS && J.body.loc == origin && !J.faction_wood_plan && !QDELETED(tree), "a full board backs off without felling or committing stock")
	for (var/obj/item/faction_work_delivery/D in fillers)
		D.forceMove(null)
		qdel(D)
	var/fulfilled = work_fixture_plan_until(J, B, log_id)
	var/obj/item/stack/material/wood/remaining = locate() in site
	work_fixture_check(fulfilled && QDELETED(tree) && remaining?.amount == 5 && work_fixture_coins(pack) == 3 && mill.flint_blade_uses == 19, "the same grant harvests two real logs, returns them, and leaves the other five at the tree")
	if (!fulfilled)
		return
	var/obj/structure/wild/tree/live_tree/next = new(locate(11, 5, 1))
	work_fixture_check(B.work_orders_post(leader, "planks", 1, "copper", 1, TRUE), "the board accepts another commission on the same grant")
	fulfilled = work_fixture_plan_until(J, B, B.work_order_serial)
	work_fixture_check(fulfilled && QDELETED(next) && J.still_registered() && work_fixture_coins(pack) == 4 && mill.flint_blade_uses == 18, "the worker reuses its own blade for a second commission and keeps each payout")

// Unpaid hauling orders: a member by hand, then the inactive worker on the same grant.
/proc/work_fixture_hauling(datum/agent_character/inactive_slot/J, obj/structure/noticeboard/B, mob/living/human/leader)
	var/turf/away = leader.loc
	leader.forceMove(locate(5, 6, 1))
	work_fixture_check(istext(B.work_orders_post_haul(leader, "Stones", 5)), "no hauling order without a stockpile")
	map.add_faction_stockpile("Eagles", "Stones", "stone and clay", 8, 8, 1, 2, 2)
	work_fixture_check(istext(B.work_orders_post_haul(J.body, "Stones", 5)) && istext(B.work_orders_post_haul(leader, "Stones", 0)), "a member without stores power, or an empty order, is refused")
	B.ui_act("work_haul", list("stockpile" = "Stones", "quantity" = "9"), leader, null)
	var/id = B.work_order_serial
	var/obj/item/faction_work_order/O = B.work_order_find(id)
	work_fixture_check(O?.stockpile_name == "Stones" && O.remaining == 9 && istext(B.work_orders_post_haul(leader, "Stones", 5)), "the board form posts one hauling order for a stockpile")
	if (!O)
		return
	var/list/panel = B.work_orders_panel(leader)
	work_fixture_check(findtext(json_encode(panel), "Haul stone and clay to the Stones stockpile") && !findtext(json_encode(panel["items"]), "Deliver held goods"), "the order reads as unpaid hauling with nothing to turn in at the board")
	work_fixture_check(!length(B.work_orders_read(leader, TRUE)), "letters list paid orders only")

	// By hand.
	var/turf/store = locate(8, 8, 1)
	var/obj/item/stack/material/stone/carried = new(locate(7, 8, 1), 2, FALSE)
	leader.forceMove(locate(7, 8, 1))
	leader.drop_l_hand()
	leader.drop_r_hand()
	carried.attack_hand(leader)
	work_fixture_check(carried.loc == leader && carried.haul_from == locate(7, 8, 1), "picking goods up remembers where they lay")
	leader.drop_from_inventory(carried)
	work_fixture_check(O.remaining == 9, "putting them down outside the stockpile counts nothing")
	carried.attack_hand(leader)
	leader.forceMove(store)
	leader.drop_from_inventory(carried)
	work_fixture_check(O.remaining == 7 && carried.loc == store, "goods brought to the stockpile count by amount ([O.remaining])")
	carried.attack_hand(leader)
	leader.drop_from_inventory(carried)
	work_fixture_check(O.remaining == 7, "goods lifted inside the stockpile do not count twice ([O.remaining])")
	var/obj/item/stack/material/wood/log = new(locate(7, 8, 1), 1, FALSE)
	leader.forceMove(locate(7, 8, 1))
	log.attack_hand(leader)
	leader.forceMove(store)
	leader.drop_from_inventory(log)
	work_fixture_check(O.remaining == 7, "goods of another kind do not count")
	leader.forceMove(away)

	// The inactive worker.
	new /obj/item/stack/material/stone(locate(10, 7, 1), 3, FALSE)
	new /obj/item/stack/material/stone(locate(11, 8, 1), 4, FALSE)
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	work_fixture_check(!J.start_faction_haul(J.queue_generation), "the leader's work details keep the worker from hauling")
	map.set_faction_work_mode("Eagles", "hauling", "everybody")
	var/fulfilled = work_fixture_plan_until(J, B, id)
	var/stored = 0
	for (var/turf/T in block(locate(8, 8, 1), locate(9, 9, 1)))
		for (var/obj/item/stack/material/stone/S in T)
			stored += S.amount
	work_fixture_check(fulfilled && stored == 9 && J.still_registered(), "the inactive worker carries both loose loads to the stockpile and fills the order ([J.status], [J.detail], stored [stored])")

	leader.forceMove(locate(5, 6, 1))
	work_fixture_check(!B.work_orders_post_haul(leader, "Stones", 5) && B.work_orders_cancel(leader, B.work_order_serial) && !B.work_order_find(B.work_order_serial), "the leader cancels a hauling order")
	map.add_faction_stockpile("Eagles", "Crops", "field", 11, 11, 1, 1, 1)
	work_fixture_check(istext(B.work_orders_post_haul(leader, "Crops", 5)), "a field takes no hauling order")
	B.work_orders_post_haul(leader, "Stones", 5)
	map.remove_faction_stockpile("Eagles", map.faction_stockpile_named("Eagles", "Stones"))
	work_fixture_check(!B.work_order_find(B.work_order_serial), "removing the stockpile takes its hauling order down")
	leader.forceMove(away)

/proc/work_fixture_reclaim_felling(obj/structure/noticeboard/B, mob/living/human/leader, mob/living/human/H, account, owner)
	var/obj/item/stack/money/payment = H.get_inactive_hand()
	if (istype(payment))
		H.drop_from_inventory(payment)
	var/obj/item/weapon/flint/sharpened/blade = new(H.loc)
	H.put_in_inactive_hand(blade)
	var/obj/structure/sawmill/mill = new(locate(8, 4, 1))
	var/turf/site = locate(9, 5, 1)
	var/obj/structure/wild/tree/live_tree/tree = new(site)
	if (!B.work_orders_post(leader, "planks", 1, "copper", 2, TRUE))
		work_fixture_check(FALSE, "the officer can fund a second commission after handback")
		return
	var/id = B.work_order_serial
	var/refusal = agent_control.start_inactive_slot_job(account, 1, 2, "complete_work_orders")
	work_fixture_check(!refusal, "a fresh grant can begin after handback: [refusal]")
	if (refusal)
		return
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs[account]
	var/deadline = world.time + 15 SECONDS
	while (J.status != "working" && J.still_registered() && world.time < deadline)
		if (world.time >= J.next_action)
			J.work_order_cycle(J.queue_generation)
		sleep(2)
	work_fixture_check(J.faction_wood_plan?.wait_target == tree && J.status == "working", "reclaim fixture reached the real felling wait ([J.detail])")
	persistence_player_claims[owner] = H
	var/reclaimed = agent_control.reclaim_inactive_slot(owner)
	sleep(2 SECONDS)
	work_fixture_check(reclaimed && J.status == "cancelled" && !QDELETED(tree) && !(locate(/obj/item/stack/material/wood) in site) && mill.flint_blade_uses == 20 && work_fixture_coins(B.work_order_find(id)) == 2, "reconnecting during felling prevents a late yield, blade debit or payout")
	persistence_player_claims -= owner

/world/New()
	try
		config = new
		config.webhook_can_fire = FALSE
		first_names_male = list("Bo")
		first_names_female = list("Ada")
		last_names = list("Reeve")
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.nanomanager = new
		movementMachine = new
		new /obj/map_metadata/faction_work_fixture
		ticker = new
		world_setup_finished = TRUE
		ticker.current_state = GAME_STATE_PLAYING
		build_research_tree()
		var/mob/living/human/leader = work_fixture_human(5, 5, "Ada Reeve", "Eagles")
		var/mob/living/human/first = work_fixture_human(5, 6, "Bo Tanner", "Eagles")
		var/mob/living/human/second = work_fixture_human(6, 5, "Cy Tanner", "Eagles")
		var/mob/living/human/outsider = work_fixture_human(7, 6, "Dee Finch", "Wolves")
		map.custom_civs["Eagles"] = list(0, 0, 0, leader, 12, 0, 0, 0, 5, 5, list())
		if (fexists("orders.sav"))
			outsider.forceMove(locate(11, 11, 1))
			work_fixture_restore(leader, first)
		else
			work_fixture_create(leader, first, second, outsider)
		work_fixture_check(!port && !OpenPort(0), "fixture never opens a port")
	catch (var/exception/e)
		work_fixture_failures += "[e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = work_fixture_checks, "failures" = work_fixture_failures, "build" = world.byond_build)), "result.json")
	del(world)

// The Discord view card: a player sees only their own characters; a verified key with a staff rank sees anyone's.
/proc/work_fixture_discord_view(mob/living/human/first)
	var/list/own = work_fixture_bridge("discord_view", list("discord" = "222222222222222222", "slot" = 2))
	work_fixture_check(own[1] && own[2]["part"] == 1 && own[2]["parts"] >= 1 && own[2]["name"] == first.real_name && length(own[2]["text"]), "a player views their own character")
	var/list/dump = null
	if (own[1] && own[2]["parts"] == 1)
		dump = json_decode(own[2]["text"])
	work_fixture_check(!own[1] || own[2]["parts"] > 1 || (islist(dump) && dump["hud"] == 0 && !length(dump["screen"]) && length(dump["cells"])), "the view has tiles and no HUD")
	var/list/other = work_fixture_bridge("discord_view", list("discord" = "222222222222222222", "ckey" = "workfixturestaff"))
	work_fixture_check(!other[1] && other[2] == "refused", "a player cannot view someone else's character")
	var/list/nobody = work_fixture_bridge("discord_view", list("discord" = "333333333333333333"))
	work_fixture_check(!nobody[1] && nobody[2] == "absent", "an account without a character here has nothing to view")
	var/list/elsewhere = work_fixture_bridge("discord_view", list("discord" = "222222222222222222", "slot" = 3))
	work_fixture_check(!elsewhere[1] && elsewhere[2] == "absent", "a character not living in this land is absent, not an account problem")
	var/list/stale = work_fixture_bridge("discord_view", list("discord" = "222222222222222222", "part" = 2, "view" = -1))
	work_fixture_check(!stale[1] && stale[2] == "view_gone", "later parts need the view they belong to")
	var/datum/admins/staff = new /datum/admins("Moderator", R_MOD, "workfixturestaff")
	var/list/seen = work_fixture_bridge("discord_view", list("discord" = "444444444444444444", "ckey" = "workfixturemember", "slot" = 2))
	work_fixture_check(seen[1] && seen[2]["name"] == first.real_name, "staff view another player's character")
	admin_datums -= "workfixturestaff"
	qdel(staff)
	var/list/demoted = work_fixture_bridge("discord_view", list("discord" = "444444444444444444", "ckey" = "workfixturemember", "slot" = 2))
	work_fixture_check(!demoted[1] && demoted[2] == "refused", "without the rank the same account is refused")
	work_fixture_discord_watch(first)
	work_fixture_discord_plan()
	work_fixture_panel_view(first)

/proc/work_fixture_watch(list/req)
	return work_fixture_bridge("discord_watch", list("discord" = "222222222222222222") + req)

// The play-in-Discord view: the same rule as the view card on every frame, and each picture sent once.
/proc/work_fixture_discord_watch(mob/living/human/first)
	var/list/opened = work_fixture_watch(list("slot" = 2))
	work_fixture_check(opened[1] && opened[2]["frame"] == 1 && length(opened[2]["text"]), "a player starts watching their own character")
	if (!opened[1])
		return
	var/watch = opened[2]["watch"]
	var/list/text = list(opened[2]["text"])
	for (var/n in 2 to opened[2]["parts"])
		var/list/more = work_fixture_watch(list("watch" = watch, "frame" = 1, "part" = n))
		text += more[1] ? more[2]["text"] : ""
	var/list/scene = json_decode(jointext(text, ""))
	work_fixture_check(scene["reset"] == 1 && scene["name"] == first.real_name && length(scene["appearances"]) && !("screen" in scene), "the first frame holds its appearances and no HUD")
	var/list/same = work_fixture_watch(list("slot" = 2, "watch" = watch))
	work_fixture_check(same[1] && same[2]["same"] && !same[2]["text"], "nothing changed, nothing sent")
	new /obj/item/stack/material/wood(get_turf(first))
	var/list/next = work_fixture_watch(list("slot" = 2, "watch" = watch))
	var/list/changed = next[1] && next[2]["parts"] == 1 ? json_decode(next[2]["text"]) : null
	work_fixture_check(islist(changed) && !changed["reset"] && length(changed["appearances"]) < length(scene["appearances"]), "a change sends the scene with only its new appearances")
	work_fixture_check(length(changed["cells"]) == 1, "a change sends only the tile it is on")
	work_fixture_discord_play(first, watch)
	var/list/other = work_fixture_watch(list("ckey" = "workfixturestaff"))
	work_fixture_check(!other[1] && other[2] == "refused", "a player cannot watch someone else's character")
	var/owner = first.persistence_owner_ckey
	first.persistence_owner_ckey = "someoneelse"
	var/list/lost = work_fixture_watch(list("slot" = 2, "watch" = watch))
	work_fixture_check(!lost[1] && lost[2] == "absent", "a watch ends when the character is no longer theirs")
	first.persistence_owner_ckey = owner
	var/list/stale = work_fixture_watch(list("slot" = 2, "watch" = watch + 1))
	work_fixture_check(!stale[1] && stale[2] == "watch_gone", "an old watch is refused")

/proc/work_fixture_play(watch, op, list/req = list())
	return work_fixture_bridge("discord_play", list("discord" = "222222222222222222", "watch" = watch, "op" = op) + req)

// Playing from the page: only their own character, through the procs a game client reaches.
/proc/work_fixture_discord_play(mob/living/human/first, watch)
	var/list/early = work_fixture_play(watch, "input", list("inputs" = list(list("do" = "press", "key" = "help"))))
	work_fixture_check(!early[1] && early[2] == "not_playing", "watching alone moves nothing")
	var/owner = first.persistence_owner_ckey
	first.persistence_owner_ckey = "someoneelse"
	var/list/stolen = work_fixture_play(watch, "start")
	work_fixture_check(!stolen[1] && stolen[2] == "refused" && !discord_play_session(first), "nobody plays someone else's character")
	first.persistence_owner_ckey = owner
	var/list/started = work_fixture_play(watch, "start")
	work_fixture_check(started[1] && discord_play_session(first), "a player plays their own saved character")
	work_fixture_check(discord_players() == 1 && persistence_active_players() == 1, "the world counts them as a player")
	work_fixture_check(people_playing() == 1 && (first in people_mobs()), "and what waits for players or looks for people finds them")
	if (!started[1])
		return
	to_chat(first, "<span class='notice'>fixture line</span>")
	var/list/got = work_fixture_watch(list("slot" = 2, "watch" = watch))
	var/list/scene = got[1] && got[2]["parts"] == 1 ? json_decode(got[2]["text"]) : list()
	var/list/told = scene["play"]
	work_fixture_check(scene["playing"] && length(scene["screen"]) > 20, "the frames then hold the HUD")
	work_fixture_check(islist(told) && findtext(jointext(told["lines"], ""), "fixture line"), "and what the game says to them")
	var/list/menu = work_fixture_play(watch, "menu", list("x" = first.x, "y" = first.y))
	var/obj/item/stack/material/wood/log = locate() in get_turf(first)
	var/log_id = 0
	for (var/list/thing in menu[1] ? menu[2]["things"] : list())
		if (log && thing["name"] == log.name && thing["commands"]["examinate"] && thing["commands"]["pulled"])
			log_id = thing["id"]
	work_fixture_check(log_id, "the right-click menu lists a thing with its commands")
	first.next_move = 0
	work_fixture_play(watch, "input", list("inputs" = list(list("do" = "click", "id" = log_id))))
	work_fixture_check(log && first.get_active_hand() == log, "a click picks up what the game client's click would")
	work_fixture_play(watch, "input", list("inputs" = list(list("do" = "press", "key" = "drop"), list("do" = "verb", "verb" = "no_such_verb", "own" = 1), list("do" = "click", "id" = 99999))))
	work_fixture_check(log && isturf(log.loc), "a key drops it, and unknown commands and things do nothing")
	first.aiming = null
	work_fixture_play(watch, "input", list("inputs" = list(list("do" = "verb", "verb" = "toggle_gun_mode", "own" = 1))))
	work_fixture_check(first.aiming?.active && first.aiming.owner == first, "their aiming is on")
	work_fixture_check(first.persistence_runtime_var("aiming") && first.persistence_runtime_var("aimed"), "aiming is not saved, since its overlay would come back without an owner")
	first.aiming?.toggle_active(FALSE)
	var/list/other = work_fixture_bridge("discord_play", list("discord" = "333333333333333333", "watch" = watch, "op" = "stop"))
	work_fixture_check(!other[1] && other[2] == "watch_gone", "another account cannot reach the play")
	work_fixture_play(watch, "stop")
	work_fixture_check(!discord_players() && !persistence_active_players(), "and no longer once they stop")
	work_fixture_check(!people_playing() && !(first in people_mobs()), "and nothing waits for them any more")
	work_fixture_check(!discord_play_session(first) && !length(first.HUDneed), "stopping lets go of the character and its HUD")

/proc/work_fixture_plan(list/req)
	var/list/got = work_fixture_bridge("discord_plan", req)
	if (!got[1])
		return got
	var/text = got[2]["text"]
	for (var/n in 2 to got[2]["parts"])
		var/list/more = work_fixture_bridge("discord_plan", list("answer" = got[2]["answer"], "part" = n))
		text += more[1] ? more[2]["text"] : ""
	return list(TRUE, json_decode(text))

// The planners in Discord: every kind of sheet opens, and a design comes back as the code a sheet in the game reads.
/proc/work_fixture_discord_plan()
	for (var/kind in draught_kinds)
		var/list/page = work_fixture_plan(list("op" = "page", "kind" = kind))
		work_fixture_check(page[1] && findtext(page[2]["html"], "</html>"), "the [kind] planner opens with no sheet or character")
		var/list/missing = list()
		if (page[1])
			for (var/name in page[2]["pictures"])
				if (findtext(page[2]["pictures"][name], "icons/") != 1 || !findtext(name, ".png"))
					missing += name
		work_fixture_check(!missing.len, "the [kind] planner names its pictures' files in the icons folder: [jointext(missing, ", ")]")
		var/list/row = discord_plan_row(kind)
		var/list/examples = row["examples"] ? call(row["examples"])() : list()
		for (var/datum/D in examples)
			var/code = D:to_code()
			qdel(D)
			var/list/checked = work_fixture_plan(list("op" = "check", "kind" = kind, "code" = code, "name" = "test design", "save" = "1"))
			var/datum/back = checked[1] ? call(draught_kinds[kind]["read"])(checked[2]["code"]) : null
			work_fixture_check(back && back:name == "test design" && length(checked[2]["calls"]) > 1, "a [kind] design is checked, named and handed back as a code")
			qdel(back)
			break
	work_fixture_check(!design_any_age, "the land's age holds again after the planners answer")
	var/list/bad = work_fixture_plan(list("op" = "check", "kind" = "CAR", "code" = "C13CAR/1/x"))
	work_fixture_check(!bad[1] && bad[2] == "bad_design" && !design_any_age, "an unreadable design is refused, and the age holds")
	var/list/other = work_fixture_plan(list("op" = "page", "kind" = "CAR", "code" = "C13HOUSE/1/house//"))
	work_fixture_check(!other[1] && other[2] == "bad_design", "a planner takes only its own kind of code")
	var/list/room = work_fixture_plan(list("op" = "room", "kind" = "HOUSE", "room" = "bedroom", "size" = "small", "layout" = "0", "side" = "S"))
	work_fixture_check(room[1] && room[2]["calls"][1][1] == "houseRoom", "the house planner lays out a room")
	var/list/bell = work_fixture_plan(list("op" = "step", "kind" = "MECH", "action" = "sample", "value" = "bell"))
	work_fixture_check(bell[1] && findtext(bell[2]["code"], "5,2,B"), "the contraption planner follows its links")
	var/list/gone = work_fixture_bridge("discord_plan", list("answer" = 1, "part" = 2))
	work_fixture_check(!gone[1] && gone[2] == "answer_gone", "an answer already read is gone")

/proc/work_fixture_panel_call(list/req)
	var/datum/agent_identity/A = new
	A.name = "panel"
	A.scopes = list("observe")
	try
		return list(TRUE, agent_control.dispatch("panel_view", A, req), null)
	catch (var/exception/e)
		if (e.name != "agent_control_error")
			throw e
		return list(FALSE, copytext(e.desc, 1, findtext(e.desc, ":")), copytext(e.desc, findtext(e.desc, ":") + 1))

// The phone operator page's picture: around a mob, around a tile, and refused for an area.
/proc/work_fixture_panel_view(mob/living/human/first)
	var/list/mob_view = work_fixture_panel_call(list("target" = agent_ref(first)))
	work_fixture_check(mob_view[1] && mob_view[2]["part"] == 1 && mob_view[2]["name"] == "[first]" && length(mob_view[2]["text"]), "the operator page views around a mob")
	var/turf/T = get_turf(first)
	var/list/tile_view = work_fixture_panel_call(list("target" = agent_ref(T), "radius" = 3))
	work_fixture_check(tile_view[1] && tile_view[2]["name"] == "[T.x], [T.y], [T.z]", "the operator page views around a tile")
	var/list/text = list()
	var/parts = tile_view[1] ? tile_view[2]["parts"] : 0
	if (tile_view[1])
		text += tile_view[2]["text"]
		for (var/n in 2 to parts)
			var/list/more = work_fixture_panel_call(list("part" = n, "view" = tile_view[2]["view"]))
			text += more[1] ? more[2]["text"] : ""
	var/list/dump = parts ? json_decode(jointext(text, "")) : null
	work_fixture_check(islist(dump) && dump["hud"] == 0 && length(dump["cells"]) && dump["region"][1] == max(1, T.x - 3), "a tile view joins into a dump with tiles and no HUD")
	var/list/area_view = work_fixture_panel_call(list("target" = agent_ref(get_area(first))))
	work_fixture_check(!area_view[1] && area_view[2] == "bad_target", "an area has no view")
