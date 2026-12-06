// Credit before coin native probe (faction_credit.dm). Run by
// tests/faction_credit/run.py in two consecutive confined DreamDaemons.
//
// A town with no coin and no strongbox posts a flint order paid in credit.
// A member delivers and is paid in tally sticks, gives one to an outsider,
// and the outsider hands it in for flint at the officers' price and gets a
// stick for the change. Copies and other towns' sticks pay nothing. The
// second DreamDaemon loads the board and the change stick and honours it.
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

/obj/map_metadata/credit_fixture/New()
	map = src
	persistence = TRUE
	nomads = TRUE

/obj/map_metadata/credit_fixture/uses_durable_metadata()
	return TRUE

var/credit_fixture_checks = 0
var/list/credit_fixture_failures = list()

/proc/credit_fixture_check(accepted, label)
	credit_fixture_checks++
	world.log << "[accepted ? "PASS" : "FAIL"]: [label]"
	if (!accepted)
		credit_fixture_failures += label

/world/Error(exception/e)
	credit_fixture_failures += "[e] [e.file]:[e.line]"

/proc/credit_fixture_human(x, y, label, faction)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = label
	H.persistence_owner_ckey = ckey(label)
	H.civilization = faction
	H.stat = CONSCIOUS
	H.hand = 0
	return H

/proc/credit_fixture_sticks(mob/living/human/H)
	var/list/sticks = list()
	for (var/obj/item/tally_stick/T in H)
		sticks += T
	return sticks

/proc/credit_fixture_flint(mob/living/human/H)
	var/total = 0
	for (var/obj/item/weapon/flint/F in H)
		total++
	for (var/obj/item/weapon/flint/F in get_turf(H))
		total++
	return total

/proc/credit_fixture_empty_hands(mob/living/human/H)
	for (var/obj/item/I in list(H.l_hand, H.r_hand))
		H.drop_from_inventory(I)
		I.forceMove(locate(1, 1, 1))

/proc/credit_fixture_create(mob/living/human/leader, mob/living/human/member, mob/living/human/outsider)
	var/obj/structure/noticeboard/B = new(locate(5, 8, 1))
	B.ui_act("work_designate", list(), leader, null)
	credit_fixture_check(faction_work_board("Eagles") == B, "the leader makes the work board")
	credit_fixture_check(!B.work_orders_post(leader, "flint", 3, "copper", 2, FALSE), "with no treasury a coin order is refused")
	B.ui_act("work_post", list("commodity" = "flint", "quantity" = "3", "denomination" = "credit", "pay" = "2", "priority" = "normal"), leader, null)
	var/obj/item/faction_work_order/O = B.work_order_find(1)
	credit_fixture_check(O && O.denomination == "credit" && !O.contents.len, "a credit order posts with no treasury and reserves nothing")

	for (var/i in 1 to 2)
		var/obj/item/weapon/flint/F = new(member)
		member.put_in_hands(F)
		B.ui_act("work_deliver", list("value" = "1"), member, null)
	var/list/sticks = credit_fixture_sticks(member)
	credit_fixture_check(sticks.len == 2 && B.credit_outstanding() == 4, "two deliveries cut two 2-credit sticks and the book owes 4")
	var/obj/item/tally_stick/first = sticks.len ? sticks[1] : null
	credit_fixture_check(first && first.issuer == "Eagles" && first.credits == 2 && findtext(first.name, "2 credits"), "the stick names its issuer and its worth")
	credit_fixture_check(B.credit_goods_held("flint") == 2, "the board holds the delivered flint")

	var/obj/item/tally_stick/copy = new(locate(1, 1, 1))
	copy.tally_id = first?.tally_id
	copy.issuer = "Eagles"
	copy.credits = 99
	credit_fixture_check(B.credit_refusal(copy), "a stick claiming more than its foil pays nothing")
	var/obj/item/tally_stick/foreign = new(locate(1, 1, 1))
	foreign.issuer = "Wolves"
	foreign.credits = 2
	credit_fixture_check(B.credit_refusal(foreign), "another town's stick pays nothing here")

	credit_fixture_check(!B.credit_set_price(member, "flint", 1), "a plain member cannot set prices")
	B.ui_act("credit_price", list("commodity" = "flint", "price" = "1"), leader, null)
	credit_fixture_check(B.credit_prices?["flint"] == 1, "the leader prices flint at one credit")

	// The member pays the outsider with a stick; the outsider is not a member.
	member.drop_from_inventory(first)
	credit_fixture_empty_hands(outsider)
	first.forceMove(outsider)
	outsider.put_in_hands(first)
	var/old_id = first.tally_id
	B.ui_act("credit_redeem", list("commodity" = "flint", "quantity" = "1"), outsider, null)
	credit_fixture_check(QDELETED(first) && credit_fixture_flint(outsider) == 1, "an outsider hands the stick in for one flint")
	var/list/change = credit_fixture_sticks(outsider)
	var/obj/item/tally_stick/rest = change.len ? change[1] : null
	credit_fixture_check(rest && rest.credits == 1 && B.credit_outstanding() == 3, "the change comes back as a 1-credit stick and the book owes 3")
	credit_fixture_check(!B.credit_foils[old_id], "the spent stick's foil is struck from the book")
	var/obj/item/tally_stick/replay = new(locate(1, 1, 1))
	replay.tally_id = old_id
	replay.issuer = "Eagles"
	replay.credits = 2
	credit_fixture_check(B.credit_refusal(replay), "a copy of a spent stick pays nothing")
	credit_fixture_check(!B.credit_redeem(outsider, rest, "flint", 2), "a stick cannot buy more than it is worth")

	var/list/sections = B.noticeboard_sections(outsider)
	var/text = json_encode(sections)
	credit_fixture_check(findtext(text, "owes 3 credit") && findtext(text, "Hand in"), "the board shows what it owes and offers to honour the held stick")
	credit_fixture_check(findtext(text, "credits per unit, paid in tally sticks") || findtext(text, "credit(s) per unit, paid in tally sticks"), "the order shows its pay in credit")

	credit_fixture_check(B.work_orders_cancel(leader, 1) && !B.work_order_find(1), "a credit order cancels with no treasury")

	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("credit.sav")
	F["/format_version"] << 2
	F["/fixture_board"] << map_storage.BuildVarDirectory(F, B, 1)
	F["/fixture_stick"] << map_storage.BuildVarDirectory(F, rest, 1)
	F.Flush()

/proc/credit_fixture_restore(mob/living/human/leader, mob/living/human/member, mob/living/human/outsider)
	var/savefile/F = new("credit.sav")
	var/board_id
	var/stick_id
	F["/fixture_board"] >> board_id
	F["/fixture_stick"] >> stick_id
	map_storage.clear_bookkeeping()
	var/obj/structure/noticeboard/B = map_storage.Load_Entry(F, board_id, starting_loc = locate(5, 8, 1))
	var/obj/item/tally_stick/rest = map_storage.Load_Entry(F, stick_id, starting_loc = locate(4, 7, 1))
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	credit_fixture_check(B && faction_work_board("Eagles") == B, "the board comes back")
	if (!B || !rest)
		credit_fixture_check(FALSE, "the change stick comes back")
		return
	credit_fixture_check(B.credit_outstanding() == 3 && B.credit_prices?["flint"] == 1 && B.credit_goods_held("flint") == 1, "the book, the price and the held flint survive")
	credit_fixture_check(rest.credits == 1 && findtext(rest.name, "1 credit") && !B.credit_refusal(rest), "the change stick survives and is still good")
	var/cut_name = rest.issuer
	rest.issuer = "Old Eagles"
	credit_fixture_check(!B.credit_refusal(rest), "a stick cut under the faction's old name is still honoured")
	rest.issuer = cut_name
	credit_fixture_empty_hands(outsider)
	rest.forceMove(outsider)
	outsider.put_in_hands(rest)
	credit_fixture_check(B.credit_redeem(outsider, rest, "flint", 1) == 1 && credit_fixture_flint(outsider) == 1, "after the restart the change buys the last flint")
	credit_fixture_check(B.credit_outstanding() == 2 && !credit_fixture_sticks(outsider).len, "no change is cut for an exact payment")

/world/New()
	try
		config = new
		config.webhook_can_fire = FALSE
		first_names_male = list("Bo")
		first_names_female = list("Ada")
		last_names = list("Reeve")
		makeDatumRefLists()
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
		new /obj/map_metadata/credit_fixture
		ticker = new
		world_setup_finished = TRUE
		ticker.current_state = GAME_STATE_PLAYING
		var/mob/living/human/leader = credit_fixture_human(5, 7, "Ada Reeve", "Eagles")
		var/mob/living/human/member = credit_fixture_human(6, 7, "Bo Tanner", "Eagles")
		var/mob/living/human/outsider = credit_fixture_human(4, 7, "Dee Finch", "Wolves")
		map.custom_faction_nr += "Eagles"
		map.custom_civs["Eagles"] = list(0, 0, 0, leader, 12, 0, 0, 0, 5, 5, list())
		if (fexists("credit.sav"))
			credit_fixture_restore(leader, member, outsider)
		else
			credit_fixture_create(leader, member, outsider)
		credit_fixture_check(!port && !OpenPort(0), "fixture never opens a port")
	catch (var/exception/e)
		credit_fixture_failures += "[e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = credit_fixture_checks, "failures" = credit_fixture_failures, "build" = world.byond_build)), "result.json")
	del(world)
