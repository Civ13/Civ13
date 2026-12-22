// Native bank exchange probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/bank_exchange.dm and the currency list in fiatcurrency.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/exch_probe/New()
	map = src
/mob/living/human/exch_probe
	var/obj/item/probe_hand = null
/mob/living/human/exch_probe/New()
	icon_update = FALSE
	return
/mob/living/human/exch_probe/get_active_hand()
	return probe_hand
/mob/living/human/exch_probe/get_inactive_hand()
	return null
/mob/living/human/exch_probe/restrained()
	return FALSE
/mob/living/human/exch_probe/put_in_hands(obj/item/W)
	return FALSE
/obj/structure/telecom/terminal/exch_probe
	var/list/linked
/obj/structure/telecom/terminal/exch_probe/operational()
	return TRUE
/obj/structure/telecom/terminal/exch_probe/linked_terminals()
	return linked
/mob/living/human/exch_probe/can_use_hands()
	return TRUE
var/exch_p_failures = 0
var/exch_p_runtime_error = FALSE
/proc/exch_p_check(condition, label)
	if (!condition)
		exch_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	exch_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/exch_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		exch_p_checks()
	catch(var/exception/e)
		exch_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = exch_p_failures, "runtime_error" = exch_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/exch_p_person(name, ckey, x)
	var/mob/living/human/exch_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "none"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/exch_p_coins(type, amount, issuer, atom/where)
	var/obj/item/stack/money/M = new type(where, amount)
	M.apply_coin_mark(issuer, 1)
	return M

/proc/exch_p_notes(id, amount, atom/where)
	return new /obj/item/stack/money/fiat(where, amount, id)

/proc/exch_p_on(turf/T, key)
	. = 0
	for (var/obj/item/stack/money/M in T)
		if (exchange_key(M) == key)
			. += M.amount * exchange_piece(M)
	. = round(., 0.1)

/proc/exch_p_clear(turf/T)
	for (var/obj/item/stack/money/M in T)
		qdel(M)

/proc/exch_p_checks()
	var/mob/living/human/exch_probe/K = exch_p_person("Ada Keeper", "adakeeper", 10)
	var/mob/living/human/exch_probe/C = exch_p_person("Bo Client", "boclient", 12)
	var/turf/feet = get_turf(C)
	var/obj/structure/closet/crate/bank_counter/B = new(locate(11, 11, 1))
	B.owner_account = "adakeeper"
	B.owner_name = "Ada Keeper"
	B.locked = TRUE
	fiat.currency_list["eag"] = list("Eagle Marks", "Eagle Mark", "Marks", "dollar", 1, 0)
	fiat.currency_list["wol"] = list("Wolf Crowns", "Wolf Crown", "Crowns", "ruble", 1, 0)

	// Posting rates
	exch_p_check(B.post_rate("coin:Eagles", 90, 110) && B.post_rate("note:eag", 5, 6, 1000) && B.post_rate("note:wol", 40, 50, 1000), "rates are posted")
	exch_p_check(!B.post_rate("note:eag", 6, 5) && B.exchange_rate("note:eag", "buy") == 5, "a bank can't sell for less than it buys")
	exch_p_check(findtext(B.books_text(), "Buys Eagles coin at 90% of its weighed worth, sells Eagles coin at 110%"), "coin rates can be read")
	exch_p_check(findtext(B.books_text(), "Buys 100 Eagle Marks for 5 silver, sells 100 Eagle Marks for 6 silver"), "note rates can be read")

	// Notes for coin
	exch_p_coins(/obj/item/stack/money/silvercoin, 100, "Eagles", B)
	var/obj/item/stack/money/fiat/N = exch_p_notes("wol", 110, feet)
	var/list/Q = B.exchange_quote(N, "coin:Eagles")
	exch_p_check(islist(Q) && Q["pay"] == 40 && Q["take"] == 110, "110 crowns at 40 buy 40 silver of coin at 110%")
	B.exchange_money(N, "coin:Eagles", C)
	exch_p_check(exch_p_on(feet, "coin:Eagles") == 40 && B.exchange_held("coin:Eagles") == 60 && B.exchange_held("note:wol") == 110, "both sides of the trade move")
	exch_p_clear(feet)

	// Coin for notes, and change of whole notes only
	var/obj/item/stack/money/S = exch_p_coins(/obj/item/stack/money/silvercoin, 10, "Eagles", feet)
	Q = B.exchange_quote(S, "note:wol")
	exch_p_check(Q["pay"] == 18 && Q["take"] == 10, "10 silver at 90% buys 18 crowns at 50")
	B.exchange_money(S, "note:wol", C)
	exch_p_check(exch_p_on(feet, "note:wol") == 18 && B.exchange_held("note:wol") == 92 && B.exchange_held("coin:Eagles") == 70, "a pile of notes is split to pay")
	exch_p_clear(feet)

	// The vault covers part of it
	var/obj/item/stack/money/fiat/Big = exch_p_notes("wol", 900, feet)
	Q = B.exchange_quote(Big, "coin:Eagles")
	exch_p_check(Q["pay"] == 70 && Q["take"] == 193, "a short vault takes only the notes it can pay for")
	B.exchange_reserve = 50
	Q = B.exchange_quote(Big, "coin:Eagles")
	exch_p_check(Q["pay"] == 20 && Q["take"] == 55, "the desk leaves the kept coin alone")
	B.exchange_money(Big, "coin:Eagles", C)
	exch_p_check(Big.amount == 845 && B.vault_worth() == 50 && !B.exchange_quote(Big, "coin:Eagles"), "the customer keeps the rest and the desk stops at the kept coin")
	B.exchange_reserve = 0
	var/list/wol = B.exchange["note:wol"]
	wol["hold"] = 150
	Q = B.exchange_quote(Big, "coin:Eagles")
	exch_p_check(Q["take"] <= 3 && Q["take"] >= 1, "the desk stops buying at the most it will hold")
	wol["hold"] = 100
	exch_p_check(!B.exchange_quote(Big, "coin:Eagles"), "a full holding buys nothing")
	wol["hold"] = 100000
	exch_p_clear(feet)

	// Never a loss to the bank: swap back and forth and count
	var/before = B.vault_worth()
	var/crowns = B.exchange_held("note:wol")
	exch_p_notes("wol", 100, feet)
	for (var/i = 1 to 12)
		for (var/obj/item/stack/money/M in feet)
			B.exchange_money(M, i % 2 ? "coin:Eagles" : "note:wol", C)
	exch_p_check(B.vault_worth() >= before - 0.1 && B.exchange_held("note:wol") >= crowns, "changing money back and forth never costs the bank")
	exch_p_clear(feet)

	// Debased coin counts by its metal
	var/obj/item/stack/money/D = new /obj/item/stack/money/silvercoin(feet, 20)
	D.apply_coin_mark("Eagles", 0.5)
	Q = B.exchange_quote(D, "note:wol")
	exch_p_check(Q["pay"] == 19, "debased coin is bought by its metal")
	exch_p_check(!B.exchange_quote(D, "coin:Eagles"), "a money isn't changed for itself")
	exch_p_clear(feet)

	// Unknown and refused money
	var/obj/item/stack/money/fiat/F = exch_p_notes("wol", 5, feet)
	F.name = "Bear Crowns"
	exch_p_check(isnull(exchange_key(F)) && !B.exchange_quote(F, "coin:Eagles"), "a foreign note with the same id isn't taken for it")
	var/obj/item/stack/money/fiat/F2 = exch_p_notes("wol", 5, feet)
	exch_p_check(!F.stack_compatible(F2), "nor does it pile with them")
	B.post_rate("note:wol", 0, 0)
	exch_p_check(!("note:wol" in B.exchange) && !B.exchange_quote(F2, "coin:Eagles"), "a money taken off the desk isn't bought")
	exch_p_clear(feet)
	B.exchange["note:eag"] = list("buy" = 9, "sell" = 2, "hold" = "x")
	B.exchange["coin:Eagles"] = list("buy" = 90, "sell" = 110, "hold" = 1000000)
	B.clean_exchange()
	exch_p_check(B.exchange.len == 1 && ("coin:Eagles" in B.exchange), "bad saved rates are dropped")

	// The keeper's hand
	K.probe_hand = exch_p_notes("eag", 5, K)
	exch_p_check(B.exchange_choices(K)["Eagle Marks"] == "note:eag", "a note in the keeper's hand can be given a rate")

	// A telegraph line too long to walk by recursion
	var/obj/structure/closet/crate/bank_counter/Far = new(locate(28, 28, 1))
	Far.owner_account = "faraway"
	Far.bank_name = "Far Bank"
	Far.post_rate("coin:Eagles", 80, 120)
	new /obj/structure/telegraph(locate(10, 12, 1))
	exch_p_check(B.bank_telegraph() && !B.banks_by_wire().len, "no line, no rates")
	var/obj/structure/telegraph/T2 = new(locate(27, 27, 1))
	for (var/x = 9 to 27)
		new /obj/structure/phoneline(locate(x, 13, 1))
	for (var/y = 14 to 26)
		new /obj/structure/phoneline(locate(27, y, 1))
	exch_p_check((Far in B.banks_by_wire()) && B.banks_by_wire().len == 1, "a bank on the same line can be read")
	exch_p_check(findtext(jointext(Far.exchange_lines(FALSE), " "), "at 80%") && !findtext(jointext(Far.exchange_lines(FALSE), " "), "vault"), "the wire carries rates, not what the vault holds")
	qdel(T2)
	exch_p_check(!B.banks_by_wire().len, "a bank without a telegraph can't be read")

	// The board
	var/obj/structure/telecom/terminal/exch_probe/Near = new(locate(11, 10, 1))
	var/obj/structure/telecom/terminal/exch_probe/Away = new(locate(26, 28, 1))
	for (var/obj/structure/telecom/terminal/exch_probe/T in list(Near, Away))
		T.linked = list(Near, Away)
	exch_p_check((B in Near.board_banks()) && (Far in Near.board_banks()) && Near.board_banks().len == 2, "the board gathers every bank on the network")
	var/list/both = Near.board_banks()
	B.exchange_trades = list()
	B.post_rate("note:wol", 40, 50, 100000)
	exch_p_coins(/obj/item/stack/money/silvercoin, 100, "Eagles", B)
	var/obj/item/stack/money/fiat/Sold = exch_p_notes("wol", 110, feet)
	B.exchange_money(Sold, "coin:Eagles", C)
	exch_p_check(B.exchange_trades.len == 2 && board_market_rate(both, "note:wol") == 40 && board_market_rate(both, "coin:Eagles") == 110, "a trade is noted for both moneys at the rates paid")
	Far.note_trade("note:wol", 60, 132)
	exch_p_check(board_market_rate(both, "note:wol") == 55, "the market rate is weighted by size")
	var/list/old_trade = Far.exchange_trades[1]
	old_trade[4] = bank_today() - 5
	exch_p_check(board_market_rate(both, "note:wol") == 40, "old trades leave the market rate")
	var/list/points = board_history(both, "note:wol")
	exch_p_check(points.len == 6 && points[1] == 60 && points[5] == 60 && points[6] == 40, "the chart has one point a day from the first trade")
	var/list/best = board_best(both, "coin:Eagles", "buy")
	exch_p_check(best[1] == 90 && best[2] == B, "the best bank to sell to is found")
	best = board_best(both, "coin:Eagles", "sell")
	exch_p_check(best[1] == 110 && best[2] == B, "the best bank to buy from is found")
	for (var/i = 1 to 120)
		Far.note_trade("coin:Eagles", 100, 1)
	exch_p_check(Far.exchange_trades.len == 100, "a bank keeps only its last trades")
	exch_p_check(B.post_offer("note:wol", 100, "coin:Eagles", 45) && !B.post_offer("note:wol", 100, "note:wol", 45) && !B.post_offer("note:wol", 0, "coin:Eagles", 45), "offers are posted and bad ones refused")
	for (var/i = 1 to 9)
		B.post_offer("note:wol", 100, "coin:Eagles", 45)
	B.clean_board()
	exch_p_check(B.exchange_offers.len == 5 && B.exchange_trades.len == 2, "offers are capped, and good books survive a load")
	B.exchange_offers.Cut(1, 3)
	B.post_offer("note:wol", 7, "coin:Eagles", 3)
	B.post_offer("note:wol", 8, "coin:Eagles", 4)
	var/seven = offer_mark(B.exchange_offers[4])
	Near.ui_act("takedown", list("value" = seven), C)
	exch_p_check(B.exchange_offers.len == 5, "only the keeper takes an offer down")
	persistence_save_in_progress = TRUE
	Near.ui_act("takedown", list("value" = seven), K)
	persistence_save_in_progress = FALSE
	exch_p_check(B.exchange_offers.len == 5 && length(Near.board_message), "offers don't change during a save")
	Near.ui_act("takedown", list("value" = seven), K)
	var/list/last_offer = B.exchange_offers[4]
	exch_p_check(B.exchange_offers.len == 4 && last_offer[2] == 8, "the keeper can take an offer down")
	Near.ui_act("takedown", list("value" = seven), K)
	exch_p_check(B.exchange_offers.len == 4 && length(Near.board_message), "an old page can't take down another offer")
	Near.ui_act("chart", list("value" = "note:wol"), C)
	var/page = json_encode(Near.board_sections(K))
	exch_p_check(findtext(page, "Wolf Crowns: low 40, high 40") && findtext(page, "gives 100 Wolf Crowns") && findtext(page, "Post an offer"), "the page shows rates, a chart and offers")
	exch_p_check(!findtext(json_encode(Near.board_sections(C)), "Post an offer"), "a visitor can't post an offer")
	exch_p_clear(feet)

	// The currency list comes back from saved printers and notes
	var/obj/item/stack/money/fiat/Kept = exch_p_notes("eag", 7, feet)
	var/obj/structure/money_printer/P = new(locate(5, 5, 1))
	P.fiat_id = "eag"
	P.currency_record = fiat.currency_list["eag"]
	var/obj/structure/money_printer/Old = new(locate(6, 5, 1))
	Old.fiat_id = "wol"
	Old.name = "Wolf Crowns printer"
	var/obj/item/stack/money/fiat/OldNote = exch_p_notes("wol", 7, feet)
	fiat.currency_list = list()
	Kept.after_load()
	var/list/R = fiat.currency_list["eag"]
	exch_p_check(islist(R) && R[1] == "Eagle Marks" && R[3] == "Marks" && R[4] == "dollar" && R[5] == 0, "a saved note puts its currency back on the list")
	P.after_load()
	R = fiat.currency_list["eag"]
	exch_p_check(R[5] == 1 && R[2] == "Eagle Mark", "a saved printer makes it current again")
	Old.after_load()
	R = fiat.currency_list["wol"]
	exch_p_check(islist(R) && R[1] == "Wolf Crowns" && R[5] == 1, "a printer saved before this kept record is known by its name")
	OldNote.after_load()
	R = fiat.currency_list["wol"]
	exch_p_check(R[2] == "Wolf Crown" && R[4] == "ruble" && R[5] == 1 && R.len == 6, "its first note fills in the rest")
	persistence_saved_atom_construction++
	var/obj/item/stack/money/fiat/Loading = new(feet)
	persistence_saved_atom_construction--
	exch_p_check(Loading.name == "fiat money", "a note being loaded isn't marked broken")
