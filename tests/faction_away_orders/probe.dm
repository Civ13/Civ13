// Native away orders probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_away_sites.dm: a room and a workshop are
// ordered on the work board with no place, and a worker finds one for each, pegs
// the room out, builds the workshop, and builds none that nobody ordered.
#include "../faction_away_building/common.dm"

/// Lets the worker think until the row has a place, or time is up.
/proc/orders_p_until(mob/living/human/H, list/row, time, built = FALSE)
	var/deadline = world.time + time
	while (world.time < deadline && H.away_worker && (built ? !row["built"] : !row["z"]))
		H.away_worker.think()
		H.nutrition = H.max_nutrition
		H.water = H.max_water
		sleep(2)

/proc/orders_p_up(mob/living/human/W)
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	if (worker)
		W.stat = CONSCIOUS
	return worker

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	build_p_teach(W)
	for (var/path in list(/obj/item/ship_draught, /obj/structure/car_workshop, /obj/structure/car_workshop/hangar))
		var/node = get_recipe_node_req("[path]")
		if (node)
			W.known_recipe_nodes |= node
	W.known_recipe_nodes |= list("automobiles", "electricity")
	map.set_faction_work_mode("Eagles", "hauling", "nobody")

	// The ground: a wall, a plot, a pond.
	var/datum/away_ground/bare = new(locate(15, 15, 1), 28, "Eagles")
	build_p_check(bare.w == 30 && bare.h == 30 && bare.clear(1, 1, 8, 8), "bare grass is free")
	build_p_check(!bare.clear(0, 1, 3, 3) && !bare.clear(28, 28, 31, 30), "nothing past the edge is")
	build_p_check(!bare.clear(14, 21, 14, 21) && !bare.clear(12, 19, 12, 19) && bare.clear(17, 24, 17, 24), "the stockpile and the tiles round it are taken")
	build_p_check(!bare.clear(10, 18, 10, 18), "so is the bed")
	map.add_faction_stockpile("Wolves", "Theirs", "anything", 2, 2, 1, 2, 2)
	map.land_state()["Eagles"] = list("p1" = list("Cy's plot", 20, 2, 29, 12, 1, 0, 0, 0, "cyweaver-1"), "p2" = list("Common", 24, 20, 28, 28, 1, 0, 0, 0, ""))
	var/turf/pond = locate(5, 28, 1)
	pond.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
	var/datum/away_ground/G = new(locate(15, 15, 1), 28, "Eagles")
	build_p_check(!G.clear(9, 9, 9, 9) && G.clear(10, 10, 10, 10), "ground near another faction's stores is left")
	build_p_check(!G.clear(20, 2, 20, 2) && G.clear(24, 20, 26, 26), "a member's plot is left, common land is not")
	build_p_check(!G.clear(5, 28, 5, 28), "and so is water")

	// A room: somebody orders it, no pegs.
	var/datum/house_plan/D = room_plan("bedroom", "small", 0, "S", FALSE, TRUE)
	var/list/room = map.add_faction_plan("Eagles", "house-adareeve-7-7", D.name, D.to_code(), 0, 0, 0, 1, FALSE, "Ada Reeve", "adareeve")
	room["seek"] = TRUE
	room["room"] = list("bedroom", "small", FALSE, TRUE)
	map.count_faction_plan("Eagles", room)
	build_p_check(room["status"] == "proposed" && room["total"] > 0 && findtext(faction_plan_text(room), "No site yet"), "the room is ordered with no site: [faction_plan_text(room)]")
	build_p_stock(/obj/item/stack/material/woodplank, 5, 13, 20)
	build_p_check(!orders_p_up(W), "a proposal gets nobody up")
	map.set_faction_plan_status("Eagles", room, "open")
	var/datum/agent_character/disconnect/away/worker = orders_p_up(W)
	build_p_check(worker, "an approved order does")
	if (!worker)
		return
	for (var/i in 1 to 100)
		if (worker.work_spot)
			break
		worker.think()
		sleep(2)
	build_p_check(worker.task == "order" && worker.work_spot, "they have a place in mind: [worker.work_spot?.x],[worker.work_spot?.y]")
	orders_p_until(W, room, 60 SECONDS)
	build_p_check(room["z"] == 1 && room["picked"] == W.real_name, "the room has a site: [room["x"]],[room["y"]] by [room["picked"]]")
	var/list/pegs = build_markers_of("house-adareeve-7-7")
	build_p_check(pegs.len > 20, "it is pegged out: [pegs.len] pegs")
	var/bad = 0
	for (var/obj/effect/build_marker/M in pegs)
		if (M.share_civ != "Eagles" || !G.clear(M.x, M.y, M.x, M.y))
			bad++
	build_p_check(!bad, "on free ground, in sight of the faction")
	build_p_check(get_dist(locate(room["x"], room["y"], 1), locate(14, 21, 1)) <= 12, "near the stockpile")
	build_p_check(faction_plan_can_move(room), "nothing stands yet, so the place can be turned down")

	// Turned down: pegs up, another place.
	var/was_x = room["x"]
	var/was_y = room["y"]
	build_p_check(faction_plan_move(room) && !length(build_markers_of("house-adareeve-7-7")) && !room["z"], "the leader turns it down and the pegs come up")
	build_p_stock(/obj/item/stack/material/woodplank, 5, 13, 20)
	worker.next_order_look = 0
	orders_p_until(W, room, 60 SECONDS)
	build_p_check(room["z"] && max(abs(room["x"] - was_x), abs(room["y"] - was_y)) >= 5, "they choose another: [room["x"]],[room["y"]]")
	map.remove_faction_plan("Eagles", room)
	build_p_check(!length(build_markers_of("house-adareeve-7-7")), "taken down, the pegs they drove come up")

	// A workshop is waited for until it can be built, then built once.
	var/list/order = map.order_faction_works("Eagles", "car", 1, TRUE, "Ada Reeve", "adareeve")
	build_p_check(islist(order) && order["kind"] == "works" && faction_plan_row_valid(order), "a workshop is ordered, bay [car_workshop_prototype(/obj/structure/car_workshop).largest_model_size()]")
	worker.next_order_look = 0
	worker.find_order()
	build_p_check(findtext(order["note"], "30 steel"), "it waits for steel: [order["note"]]")
	build_p_stock(/obj/item/stack/material/steel, 40, 14, 21)
	worker.find_order()
	build_p_check(!order["z"] && findtext(order["note"], "power cable"), "and for a cable: [order["note"]]")
	order["again"] = 0
	var/obj/structure/cable/C = new(locate(14, 12, 1))
	build_p_check(!QDELETED(C) && isturf(C.loc), "a cable is laid")
	worker.next_order_look = 0
	orders_p_until(W, order, 90 SECONDS, TRUE)
	var/list/works = list()
	for (var/obj/structure/car_workshop/P in world)
		if (P.loc)
			works += P
	build_p_check(works.len == 1 && order["built"] == 1 && order["status"] == "done", "one workshop stands and the order is done: [works.len], [order["built"]], [order["status"]], [order["note"]]")
	if (works.len)
		var/obj/structure/car_workshop/P = works[1]
		build_p_check(get_dist(P, C) <= 1 && worker.faction_presses()[1] == P, "at the cable, where vehicles are built: [P.x],[P.y]")
		build_p_check(get_turf(W) != P.loc, "the worker stepped off it")
	build_p_stock(/obj/item/stack/material/steel, 40, 15, 21)
	for (var/i in 1 to 30)
		worker?.think()
		sleep(2)
	var/n = 0
	for (var/obj/structure/car_workshop/P in world)
		if (P.loc)
			n++
	build_p_check(n == 1 && !map.faction_works_ordered("Eagles", "car"), "no second one is built or proposed")

	// Without one: proposed when a truck is needed, once.
	for (var/obj/structure/car_workshop/P in works)
		qdel(P)
	W.away_worker?.stop()
	W.away_up = FALSE
	map.add_faction_stockpile("Eagles", "Timber", "woodlot", 26, 14, 1, 4, 5)
	for (var/i in 1 to 60)
		new /obj/item/stack/material/wood(locate(26 + (i % 4), 14 + (round(i / 4) % 5), 1), 20, FALSE)
	if (processes?.away_work)
		processes.away_work.looked = list()
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	build_p_check(away_truck_need("Eagles", 1), "a truck is needed")
	build_p_check(!idle.works_needed(), "but there is no fuel to run it")
	var/obj/item/weapon/reagent_containers/glass/barrel/B = new(locate(16, 20, 1))
	B.reagents.clear_reagents()
	B.reagents.add_reagent("diesel", 150)
	build_p_check(idle.works_needed(), "with fuel, a workshop is")
	build_p_check(!idle.find_order(), "with no board there is nowhere to ask")
	var/obj/structure/noticeboard/board = new(locate(8, 16, 1))
	board.work_order_faction = "Eagles"
	board.work_orders_register()
	idle.next_order_look = 0
	build_p_check(idle.find_order() && idle.task == "propose", "they go to the work board")
	W.forceMove(locate(8, 17, 1))
	if (idle.task == "propose")
		idle.work_order()
	var/list/asked = map.faction_works_ordered("Eagles", "car")
	build_p_check(asked && asked["status"] == "proposed" && asked["auto"], "and propose a workshop: [asked ? faction_plan_text(asked) : "none"]")
	build_p_check(!idle.works_needed(), "once")
	if (asked)
		map.remove_faction_plan("Eagles", asked)
	build_p_check(!idle.works_needed() && map.faction_works_refused("Eagles", "car"), "and not again after the leader took it down")

	// A member pegs out a copy of an unsited plan: the plan has its place.
	var/list/hut = map.add_faction_plan("Eagles", "house-adareeve-9-9", D.name, D.to_code(), 0, 0, 0, 1, TRUE, "Ada Reeve", "adareeve")
	hut["seek"] = TRUE
	build_p_check(faction_plan_awaits_pegs(W, "house-adareeve-9-9", D.to_code()) && !faction_plan_awaits_pegs(W, "house-adareeve-9-9", "C13HOUSE/1/x/y"), "only the same drawing fits the plan")
	faction_plan_sited("house-adareeve-9-9", 2, 12, locate(3, 5, 1))
	build_p_check(hut["x"] == 3 && hut["z"] == 1 && !hut["picked"] && !faction_plan_can_move(hut) && !faction_plan_unsited(hut), "a member's own place stays")

	// The board's forms.
	var/mob/living/human/L = map.custom_civs["Eagles"][4]
	var/list/forms = faction_order_forms(TRUE)
	build_p_check(length(forms) == 3 && length(faction_room_options()) >= 7 && length(faction_room_sizes()) == 4, "the board offers its rooms in four sizes: [length(faction_room_options())]")
	build_p_check(!board.plans_order_room(L, "kitchen", "medium", "stone") && board.plans_order_room(L, "home", "small", "timber"), "one storey rooms only")
	build_p_check(istext(map.order_faction_works("Eagles", "castle", 1, TRUE, "x", "x")), "no such workshop")
	orders_p_discord(board, L, W)
	qdel(D)

/// Runs one Discord bridge action. Returns list(ok, result or error).
/proc/orders_p_bridge(action, list/req)
	var/datum/agent_identity/A = new
	A.name = "discordbot"
	A.scopes = list("discord_bridge")
	try
		return list(TRUE, agent_control.dispatch(action, A, req))
	catch (var/exception/e)
		if (e.name != "agent_control_error")
			throw e
		return list(FALSE, e.desc)

/// An absent leader hears of a proposal and answers it from Discord; a member cannot.
/proc/orders_p_discord(obj/structure/noticeboard/board, mob/living/human/L, mob/living/human/W)
	if (!agent_control)
		agent_control = new
	config.webhook_can_fire = TRUE
	config.webhook_address = "http://127.0.0.1:1/"
	config.webhook_key = "probe"
	discord_bridge().queue = list()
	discord_bridge().running = TRUE // nothing is sent
	for (var/list/old in map.faction_plans("Eagles").Copy())
		map.remove_faction_plan("Eagles", old)
	L.persistence_owner_ckey = "d:111111111111111111"
	W.persistence_owner_ckey = "d:222222222222222222"
	L.stat = UNCONSCIOUS
	build_p_check(!map.can_manage_plans(L, "Eagles") && map.faction_power_standing(L, "Eagles", "plans"), "the leader is asleep")
	map.order_faction_works("Eagles", "car", 1, TRUE, W.real_name, W.persistence_owner_ckey)
	build_p_check(!length(discord_bridge().queue), "an approved order tells nobody")
	var/list/asked = map.order_faction_works("Eagles", "hangar", 2, FALSE, W.real_name, W.persistence_owner_ckey)
	var/list/sent = discord_bridge().queue
	var/ticket = faction_plan_ticket(asked)
	var/notice = length(sent) == 1 ? url_decode(json_encode(sent)) : ""
	build_p_check(findtext(notice, "plan_waiting") && findtext(notice, "111111111111111111") && findtext(notice, ticket) && !findtext(notice, asked["id"]), "a proposal tells the leader, once: [length(sent)] [notice]")
	var/list/listed = orders_p_bridge("plans_list", list("discord" = "111111111111111111"))
	var/list/row = listed[1] && length(listed[2]["characters"]) == 1 ? listed[2]["characters"][1] : null
	var/list/requests = row?["requests"]
	build_p_check(row?["officer"] && length(requests) == 1 && requests[1]["id"] == ticket && requests[1]["wanted"] == 2, "Discord lists the one that waits: [json_encode(listed)]")
	var/list/member = orders_p_bridge("plans_list", list("discord" = "222222222222222222"))
	build_p_check(member[1] && length(member[2]["characters"]) == 1 && !member[2]["characters"][1]["officer"] && !length(member[2]["characters"][1]["requests"]), "a member is shown none")
	var/list/refused = orders_p_bridge("plans_answer", list("discord" = "222222222222222222", "slot" = 1, "plan" = ticket, "answer" = "approve"))
	build_p_check(!refused[1] && findtext(refused[2], "refused") && asked["status"] == "proposed", "and cannot approve: [refused[2]]")
	var/list/odd = orders_p_bridge("plans_answer", list("discord" = "111111111111111111", "slot" = 1, "plan" = ticket, "answer" = "maybe"))
	build_p_check(!odd[1] && asked["status"] == "proposed", "an unknown answer changes nothing")
	var/list/yes = orders_p_bridge("plans_answer", list("discord" = "111111111111111111", "slot" = 1, "plan" = ticket, "answer" = "approve"))
	build_p_check(yes[1] && asked["status"] == "open", "the leader approves it: [json_encode(yes)]")
	var/list/again = orders_p_bridge("plans_answer", list("discord" = "111111111111111111", "slot" = 1, "plan" = ticket, "answer" = "decline"))
	build_p_check(!again[1] && map.faction_plan("Eagles", asked["id"]), "an old button cannot take it down after that")
	var/list/other = map.order_faction_works("Eagles", "airship", 1, FALSE, W.real_name, W.persistence_owner_ckey)
	var/list/no = orders_p_bridge("plans_answer", list("discord" = "111111111111111111", "slot" = 1, "plan" = faction_plan_ticket(other), "answer" = "decline"))
	build_p_check(no[1] && !map.faction_plan("Eagles", other["id"]), "and takes another down")
	var/list/gone = orders_p_bridge("plans_answer", list("discord" = "111111111111111111", "slot" = 1, "plan" = faction_plan_ticket(other), "answer" = "approve"))
	build_p_check(!gone[1] && findtext(gone[2], "not_found"), "which is gone then: [gone[2]]")
