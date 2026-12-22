// Modular computer fixture (code/modules/1713/computers/modular/): research
// gates, module slots and capabilities, the Files program, diskettes, the
// printer, part removal and a native save round trip.
#include "smartphone_flashlight.dm"

var/mc_failures = 0
/world
	hub = ""
	hub_password = ""
	maxx = 130
	maxy = 12
	maxz = 2
	turf = /turf/floor/plating
	visibility = 0
/world/OpenPort(port)
	return port == "none" ? ..() : FALSE
/obj/map_metadata/mc_fixture/New()
	return
/mob/living/human/mc_fixture/New()
	species = new /datum/species/human
	body_build = new /datum/body_build
	bloodstr = new /datum/reagents/metabolism(1000, src, CHEM_BLOOD)
	ingested = new /datum/reagents/metabolism(1000, src, CHEM_INGEST)
	touching = new /datum/reagents/metabolism(1000, src, CHEM_TOUCH)
	reagents = bloodstr
	vessel = new /datum/reagents(1000, src)
/proc/mc_check(condition, label)
	if (!condition)
		mc_failures++
	world.log << "[condition ? "PASS" : "FAIL:"] [label]"
/world/Error(exception/e)
	mc_failures++
	world.log << "runtime error: [e] [e.file]:[e.line]"
/proc/mc_act(obj/structure/modular_computer/C, action, value = null, list/fields = null, key = "probe")
	var/list/params = list("value" = value)
	if (fields)
		params += fields
	return C.computer_action(action, params, null, key)
// A powered, switched-on computer on the LAN row with a processor, tape drive and network card.
/proc/mc_power(atom/movable/A)
	var/obj/structure/cable/cable = new(A.loc)
	var/obj/structure/engine/E = new(A.loc)
	E.on = TRUE
	E.maxpower = 100
	cable.connections |= E
	E.connections |= cable
	SET_LAZY_ON(A, powersource, cable)
	cable.connections |= A
/proc/mc_lan_computer(x, type = /obj/structure/modular_computer, parts = TRUE, y = 9)
	var/turf/T = locate(x, y, 1)
	var/obj/structure/cable/cable = new(T)
	var/obj/structure/engine/E = new(T)
	E.on = TRUE
	E.maxpower = 100
	cable.connections |= E
	E.connections |= cable
	var/obj/structure/modular_computer/C = new type(T)
	SET_LAZY_ON(C, powersource, cable)
	cable.connections |= C
	C.case_open = TRUE
	if (parts)
		C.install_module(ispath(type, /obj/structure/modular_computer/desktop) ? new /obj/item/computer_module/processor/microprocessor(T) : new /obj/item/computer_module/processor(T), null)
		C.install_module(new /obj/item/computer_module/storage(T), null)
	C.install_module(new /obj/item/computer_module/network_card(T), null)
	C.enabled = TRUE
	return C
/proc/mc_site_tests()
	for (var/x = 3 to 10)
		var/obj/structure/data_lan_cable/S = new(locate(x, 11, 1))
		S.port_mask = EAST|WEST
	for (var/x = 10 to 20)
		var/obj/structure/data_lan_cable/S = new(locate(x, 10, 1))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/desktop/D = mc_lan_computer(4, /obj/structure/modular_computer/desktop, TRUE, 11)
	var/obj/structure/modular_computer/Bs = mc_lan_computer(15, /obj/structure/modular_computer, TRUE, 10)
	mc_check(D.os_id == "unga_94" && D.os().shell == "desktop" && D.operational(), "a desktop runs Unga OS 94's desktop shell")
	var/obj/item/computer_module/processor/slow = new(D.loc)
	D.remove_module(D.module_in(COMPUTER_SLOT_CPU), null)
	D.install_module(slow, null)
	mc_check(findtext(D.fault(), "too slow"), "Unga OS 94 needs a microprocessor")
	D.remove_module(slow, null)
	D.install_module(new /obj/item/computer_module/processor/microprocessor(D.loc), null)
	D.enabled = TRUE
	D.network_card().hostname = "ALPHA"
	Bs.network_card().hostname = "BETA"
	Bs.hosted_services = list(COMPUTER_SERVICE_WEB, COMPUTER_SERVICE_MARKET, COMPUTER_SERVICE_REGISTRY, COMPUTER_SERVICE_MAIL)
	mc_check(D.reachable_peers().len == 1 && !D.lan_find("BETA"), "two networks stay apart without a router")
	var/obj/structure/data_router/R = new(locate(10, 11, 1))
	R.set_dir(SOUTH)
	mc_power(R)
	mc_check(R.working() && D.reachable_peers().len == 2 && D.lan_find("BETA") == Bs && D.lan().hosts.len == 1, "a router joins two networks without merging them")
	R.set_filter("gamma")
	mc_check(!D.lan_find("BETA") && D.reachable_peers().len == 1, "the router's filter keeps other hostnames out")
	R.set_filter("alpha, beta")
	mc_check(D.lan_find("BETA") == Bs && R.allowed.len == 2, "a filter listing both machines lets them talk")
	mc_act(D, "open_program", "dir")
	var/list/dir_hosts = D.ui_data(null)["dir"]["hosts"]
	mc_check(dir_hosts.len == 2 && dir_hosts[2]["local"] == 0 && length(dir_hosts[2]["services"]) == 4, "the Directory lists routed machines and their services")
	// Sites.
	Bs.drive().write_file("WWW-INDEX", "# Beta Trading\nWelcome.")
	Bs.drive().write_file("WWW-PRICES", "Grain 2 coins.")
	Bs.drive().write_file("NOTES", "private")
	mc_act(D, "open_program", "web")
	mc_check(mc_act(D, "web_open", "beta") == "" && D.ui_data(null)["web"]["page"] == "INDEX" && findtext(D.ui_data(null)["web"]["body"], "Beta Trading"), "the browser opens a site's index page")
	var/list/pages = D.ui_data(null)["web"]["pages"]
	mc_check(pages.len == 2 && !("NOTES" in pages), "only WWW- files are pages")
	mc_check(mc_act(D, "web_page", null, list("page" = "prices")) == "" && D.ui_data(null)["web"]["body"] == "Grain 2 coins.", "open another page")
	mc_check(findtext(mc_act(D, "web_page", null, list("page" = "notes")), "not there"), "a private file is not a page")
	// Market.
	mc_act(D, "open_program", "market")
	mc_check(mc_act(D, "market_post", null, list("title" = "Plough", "price" = "40 coins", "body" = "Iron share."), "m1") == "Listed.", "post a market listing")
	var/list/ads = D.ui_data(null)["market"]["ads"]
	mc_check(ads.len == 1 && ads[1]["seller"] == "ALPHA" && ads[1]["mine"] == 1, "the listing names its seller")
	mc_check(mc_act(D, "market_delete", ads[1]["index"]) == "Listing removed.", "a seller takes a listing down")
	// Registry.
	mc_act(D, "open_program", "registry")
	mc_check(findtext(mc_act(D, "registry_save", 0, list("book" = "permits", "id" = "42", "holder" = "Ada", "notes" = "Mill")), "own console"), "only the registry console writes")
	mc_act(Bs, "open_program", "registry")
	var/mob/living/human/mc_fixture/clerk = new(get_turf(Bs))
	var/datum/nanoui/clerk_ui = new(clerk, Bs, "main", "computer.tmpl")
	var/datum/nanoui/other_ui = new(clerk, Bs, "other", "computer.tmpl")
	var/list/fields = list("value" = 0, "book" = "permits", "id" = "42", "holder" = "Ada", "notes" = "Mill", "draft_id" = "first")
	Bs.ui_act("registry_save", fields, clerk, clerk_ui)
	var/list/receipt = Bs.ui_data(clerk, clerk_ui)["draft_reply"]
	mc_check(Bs.status_line == "Entry saved in PERMITS.", "the clerk enters a permit")
	mc_check(receipt && receipt["id"] == "first" && receipt["status"] == Bs.status_line, "a successful form action returns its own receipt")
	fields["draft_id"] = "second"
	fields["id"] = ""
	Bs.ui_act("registry_save", fields, clerk, clerk_ui)
	receipt = Bs.ui_data(clerk, clerk_ui)["draft_reply"]
	mc_check(receipt && receipt["id"] == "second" && receipt["status"] == "An entry needs a book and a number or name.", "a refused submission returns its own receipt")
	mc_check(!Bs.ui_data(clerk, other_ui)["draft_reply"], "another window on the same machine does not receive the clerk's receipt")
	for (var/action in list("mail_send", "board_post", "market_post", "registry_save"))
		mc_check("draft_id" in Bs.ui_action_fields("main", action), "the [action] form admits its submission ID")
	mc_act(D, "registry_book", null, list("book" = "PERMITS"))
	var/list/reg = D.ui_data(null)["registry"]
	mc_check(length(reg["books"]) == 1 && length(reg["entries"]) == 1 && reg["entries"][1]["holder"] == "Ada", "anyone reached reads the book")
	mc_act(D, "registry_search", null, list("query" = "Ada"))
	mc_check(length(D.ui_data(null)["registry"]["entries"]) == 1, "search the registry")
	mc_act(Bs, "open_program", "mail")
	mc_act(D, "open_program", "mail")
	mc_check(mc_act(D, "mail_send", null, list("to" = "beta", "subject" = "Hi", "body" = "Over the router."), "m2") == "Mail sent to BETA@BETA." && Bs.ui_data(null)["mail"]["inbox"].len == 1, "mail crosses the router")
	// Laptop.
	var/obj/structure/modular_computer/laptop/L = new(locate(6, 11, 1))
	L.case_open = TRUE
	L.install_module(new /obj/item/computer_module/processor/microprocessor(L.loc), null)
	L.install_module(new /obj/item/computer_module/storage/hard_drive(L.loc), null)
	var/obj/item/computer_module/battery/battery = new(L.loc)
	L.install_module(battery, null)
	mc_check(L.slot_capacity(COMPUTER_SLOT_MEDIA) == 0 && L.has_power() && L.fault() == "", "a laptop runs on its battery")
	L.enabled = TRUE
	battery.charge = 2
	mc_check(L.spend_power() && L.spend_power() && !L.spend_power() && !L.has_power(), "each action spends one charge until it is flat")
	mc_power(L)
	mc_check(L.spend_power() && battery.charge == COMPUTER_BATTERY_MAX, "cable power refills the battery")
	SET_LAZY_ON(L, powersource, null)
	L.drive().write_file("diary", "Day one.")
	var/obj/item/folded_laptop/F = L.fold(null)
	mc_check(F && L.loc == F && !L.enabled && isturf(F.loc), "Alt-click folds the laptop into an item")
	var/obj/structure/modular_computer/laptop/L2 = F.unfold(null)
	mc_check(L2 == L && isturf(L.loc) && QDELETED(F) && L.drive().file_count() == 1, "unfolding puts it back with its files")
	L.fold(null)
	// Circuit bridge.
	var/obj/item/integrated_circuit/c1 = new(locate(8, 11, 1))
	var/obj/item/integrated_circuit/c2 = new(locate(3, 11, 1))
	var/obj/item/circuit_component/network_port/p1 = new
	var/obj/item/circuit_component/network_port/p2 = new
	c1.add_component(p1)
	c2.add_component(p2)
	p1.name_input.set_input("ONE", FALSE)
	p2.name_input.set_input("two", FALSE)
	p1.target_input.set_input("TWO", FALSE)
	p1.message_input.set_input("hello wire", FALSE)
	p1.send_line()
	mc_check(p2.received_output.value == "hello wire" && p2.sender_output.value == "ONE", "a Network Port reaches another circuit by name")
	p1.send_line()
	p2.received_output.set_output(null)
	p1.last_send = -100
	var/obj/item/integrated_circuit/c3 = new(locate(16, 10, 1))
	var/obj/item/circuit_component/network_port/p3 = new
	c3.add_component(p3)
	p3.name_input.set_input("TWO", FALSE)
	p1.send_line()
	mc_check(isnull(p3.received_output.value), "ports talk only on their own network")
	return R

// A switched-on laptop with a wireless card at x, y.
/proc/mc_wireless_laptop(x, y, hostname)
	var/obj/structure/modular_computer/laptop/L = new(locate(x, y, 1))
	L.case_open = TRUE
	L.install_module(new /obj/item/computer_module/processor/microprocessor(L.loc), null)
	L.install_module(new /obj/item/computer_module/storage/hard_drive(L.loc), null)
	L.install_module(new /obj/item/computer_module/battery(L.loc), null)
	var/obj/item/computer_module/network_card/wireless/card = new(L.loc)
	card.hostname = hostname
	L.install_module(card, null)
	L.enabled = TRUE
	return L

// Walls, storeys, bounces and the mesh access point, away from the other rows.
/proc/mc_wireless_signal_tests()
	for (var/x = 50 to 51)
		var/obj/structure/data_lan_cable/S = new(locate(x, 6, 1))
		S.port_mask = EAST|WEST
	var/obj/structure/data_access_point/AP = new(locate(50, 6, 1))
	mc_power(AP)
	var/obj/structure/modular_computer/laptop/L = mc_wireless_laptop(55, 6, "SIG")
	mc_check(AP.working() && AP.data_radio_network() && L.lan() == AP.data_radio_network() && L.wireless_signal() == 2 && findtext(L.wireless_strength_text(), "Fair signal"), "in the open the signal loses one a tile")
	var/obj/covers/stone_wall/wall = new(locate(53, 6, 1))
	mc_check(computer_wireless_turf_cost(wall.loc, 0) == COMPUTER_SIGNAL_STONE && !L.lan() && findtext(L.lan_fault(), "access point"), "a stone wall on the line costs enough to drop a laptop at the edge")
	L.forceMove(locate(54, 6, 1))
	mc_check(L.lan() == AP.data_radio_network() && L.wireless_signal() == 0 && findtext(L.wireless_strength_text(), "Weak signal"), "nearer, the signal gets through the wall weakly")
	qdel(wall)
	var/obj/covers/wood_wall/wood = new(locate(53, 6, 1))
	mc_check(L.wireless_signal() == 7 - 4 - COMPUTER_SIGNAL_LIGHT, "a wood wall costs less than stone")
	qdel(wood)
	// A metal wall in the way bounces round it by open tiles.
	var/turf/old = locate(52, 6, 1)
	new /turf/wall(old)
	mc_check(computer_wireless_turf_cost(locate(52, 6, 1), 0) == COMPUTER_SIGNAL_METAL, "a metal wall costs more than stone")
	mc_check(L.wireless_signal() == 0 && L.lan() == AP.data_radio_network(), "the signal bounces round a lone wall, losing a little")
	for (var/y = 1 to world.maxy)
		if (y != 6)
			new /turf/wall(locate(52, y, 1))
	mc_check(L.wireless_signal() < 0 && !L.lan(), "a wall right across leaves nothing to bounce round")
	for (var/y = 1 to world.maxy)
		new /turf/floor/plating(locate(52, y, 1))
	new /turf/wall/rockwall(locate(120, 1, 1))
	mc_check(computer_wireless_turf_cost(locate(120, 1, 1), 0) == COMPUTER_SIGNAL_BLOCKED, "natural rock stops the signal")
	new /turf/floor/plating(locate(120, 1, 1))
	mc_check(L.lan() == AP.data_radio_network() && L.wireless_signal() == 3, "with the wall gone the signal is clear again")
	// Storeys: each floor between costs the signal.
	L.forceMove(locate(52, 6, 1))
	L.storey_fitting = 1
	mc_check(computer_wireless_storey(L) == 1 && L.wireless_signal() == 7 - 2 - COMPUTER_SIGNAL_FLOOR && L.lan() == AP.data_radio_network(), "a storey up the floor costs the signal")
	L.forceMove(locate(55, 6, 1))
	mc_check(!L.lan(), "a storey up and further off the laptop drops")
	// On a storey: its own walls by material and its shut doors; nothing from other storeys.
	var/turf/up = locate(53, 9, 1)
	var/obj/structure/loft/wall/built/wood_up = new(up)
	wood_up.storey = 1
	mc_check(computer_wireless_turf_cost(up, 1) == COMPUTER_SIGNAL_LIGHT && computer_wireless_turf_cost(up, 0) == 0, "a wooden loft wall costs only its own storey, and little")
	qdel(wood_up)
	var/obj/structure/loft/wall/built/stone/stone_up = new(up)
	stone_up.storey = 1
	mc_check(computer_wireless_turf_cost(up, 1) == COMPUTER_SIGNAL_STONE, "a stone loft wall costs as stone")
	qdel(stone_up)
	var/obj/structure/simple_door/door_up = new(up)
	door_up.density = TRUE
	door_up.storey_fitting = 1
	mc_check(computer_wireless_turf_cost(up, 1) == COMPUTER_SIGNAL_LIGHT && computer_wireless_turf_cost(up, 0) == 0, "a shut door costs only on its own storey")
	qdel(door_up)
	mc_check(computer_wireless_turf_cost(up, -3) == COMPUTER_SIGNAL_BLOCKED && computer_wireless_turf_cost(up, -1) == COMPUTER_SIGNAL_BLOCKED, "undug ground below the surface stops the signal")
	L.storey_fitting = 0
	var/obj/structure/cell_tower/tower = new(locate(48, 2, 1))
	mc_check(tower.data_radio_floor_cost(2) == 0 && tower.data_radio_floor_cost(-1) == COMPUTER_SIGNAL_FLOOR, "a cell tower clears the storeys above ground but not those below")
	qdel(tower)
	// Mesh access points.
	var/obj/structure/data_access_point/mesh/M1 = new(locate(51, 6, 1))
	mc_power(M1)
	var/obj/structure/data_access_point/mesh/M2 = new(locate(60, 6, 1))
	mc_power(M2)
	var/obj/structure/data_access_point/mesh/M3 = new(locate(70, 6, 1))
	mc_power(M3)
	mc_check(M1.working() && M1.data_radio_network() == AP.data_radio_network() && M1.data_radio_clients() == COMPUTER_MESH_CLIENTS && M1.data_radio_range(L.wireless_card()) == COMPUTER_MESH_RANGE, "a cabled mesh point works like an access point with more reach")
	mc_check(M2.working() && M2.mesh_root() == M1 && M2.data_radio_network() == AP.data_radio_network(), "an uncabled mesh point carries the network of a cabled one it hears")
	mc_check(M3.working() && M3.mesh_root() == M1 && M3.data_radio_network() == AP.data_radio_network(), "mesh points hop through each other")
	L.forceMove(locate(76, 6, 1))
	mc_check(L.wireless_link() == M3 && L.lan() == AP.data_radio_network(), "a laptop far from the cable joins through the mesh")
	M2.anchored = FALSE
	mc_check(!M2.working() && !M3.working() && !L.lan(), "unfastening the middle mesh point breaks the chain")
	var/obj/structure/data_access_point/lone = new /obj/structure/data_access_point(locate(90, 6, 1))
	mc_power(lone)
	mc_check(!lone.working(), "an ordinary access point still needs cable")
	qdel(lone)
	M2.anchored = TRUE
	qdel(M3)
	qdel(M2)
	qdel(M1)
	qdel(L)
	qdel(AP)

// Copper runs fade without a repeater; backbone routers carry private tunnels over a fibre trunk.
/proc/mc_backbone_tests()
	for (var/x = 20 to 120)
		var/obj/structure/data_lan_cable/S = new(locate(x, 1, 1))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/F1 = mc_lan_computer(20, /obj/structure/modular_computer, TRUE, 1)
	var/obj/structure/modular_computer/F2 = mc_lan_computer(22, /obj/structure/modular_computer, TRUE, 1)
	mc_check(F1.lan().copper == 101 && F1.lan().faded() && findtext(F1.lan_fault(), "fades over 101 copper") && !F1.lan_peers().len, "a copper run past a hundred segments fades without a repeater")
	var/obj/structure/data_switch/rep = new(locate(70, 1, 1))
	mc_power(rep)
	mc_check(!F1.lan().faded() && F1.lan_fault() == "" && F1.lan_peers().len == 2, "a powered switch repeats the signal")
	qdel(rep)
	for (var/x = 20 to 120)
		var/obj/structure/data_lan_cable/S = locate(/obj/structure/data_lan_cable) in locate(x, 1, 1)
		qdel(S)
		var/obj/structure/data_lan_cable/fibre/G = new(locate(x, 1, 1))
		G.port_mask = EAST|WEST
	computer_lan_changed()
	mc_check(F1.lan().copper == 0 && !F1.lan().faded() && F1.lan_peers().len == 2, "fibre carries the whole run with no repeater")
	qdel(F1)
	qdel(F2)
	// Trunk of fibre on row 8 (x 60-70); access networks on row 7 below it.
	for (var/x = 60 to 70)
		var/obj/structure/data_lan_cable/fibre/T = new(locate(x, 8, 1))
		T.port_mask = EAST|WEST
	for (var/x in list(60, 61, 65, 66, 69, 70))
		var/obj/structure/data_lan_cable/S = new(locate(x, 7, 1))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/CA = mc_lan_computer(60, /obj/structure/modular_computer, TRUE, 7)
	var/obj/structure/modular_computer/CB = mc_lan_computer(66, /obj/structure/modular_computer, TRUE, 7)
	var/obj/structure/modular_computer/CC = mc_lan_computer(70, /obj/structure/modular_computer, TRUE, 7)
	var/obj/structure/modular_computer/CT = mc_lan_computer(63, /obj/structure/modular_computer, TRUE, 8)
	CA.network_card().hostname = "REDA"
	CB.network_card().hostname = "REDB"
	CC.network_card().hostname = "BLUE"
	CT.network_card().hostname = "CORE"
	var/obj/structure/data_router/backbone/BA = new(locate(61, 7, 1))
	var/obj/structure/data_router/backbone/BB = new(locate(65, 7, 1))
	var/obj/structure/data_router/backbone/BC = new(locate(69, 7, 1))
	for (var/obj/structure/data_router/backbone/K in list(BA, BB, BC))
		K.set_dir(NORTH)
		mc_power(K)
	mc_check(BA.on_fibre() && !BA.working() && !CA.lan_find("REDB"), "a backbone router with no tunnel carries nothing")
	mc_check(BA.set_tunnel("red") == "\The [BA] now carries tunnel RED." && BB.set_tunnel("RED") && BC.set_tunnel("blue"), "tunnel labels are cleaned to capitals")
	mc_check(BA.working() && CA.lan_find("REDB") == CB && CB.lan_find("REDA") == CA, "networks behind the same tunnel reach each other")
	mc_check(!CA.lan_find("BLUE") && !CC.lan_find("REDA"), "another tunnel on the same trunk stays apart")
	mc_check(!CA.lan_find("CORE") && !CT.lan_find("REDA") && CT.reachable_peers().len == 1, "the trunk's own machines never see into a tunnel")
	BA.set_filter("nobody")
	mc_check(!CA.lan_find("REDB"), "the backbone router's filter applies to its tunnel")
	BA.set_filter("")
	var/obj/structure/data_lan_cable/fibre/under = locate(/obj/structure/data_lan_cable/fibre) in locate(65, 8, 1)
	qdel(under)
	var/obj/structure/data_lan_cable/copper = new(locate(65, 8, 1))
	copper.port_mask = EAST|WEST
	computer_lan_changed()
	mc_check(!BB.on_fibre() && !BB.working() && !CA.lan_find("REDB"), "a backbone router facing copper carries no tunnel")
	qdel(copper)
	var/obj/structure/data_lan_cable/fibre/back = new(locate(65, 8, 1))
	back.port_mask = EAST|WEST
	computer_lan_changed()
	BB.anchored = FALSE
	computer_lan_changed()
	mc_check(!CA.lan_find("REDB"), "unfastening a backbone router cuts its tunnel")
	BB.anchored = TRUE
	computer_lan_changed()
	mc_check(CA.lan_find("REDB") == CB, "fastening it again restores the tunnel")

// Microwave link dishes on z 2, row 1: line of sight, rock, walls, facing and a reflector round rock.
/proc/mc_microwave_tests()
	for (var/x in list(29, 30, 50, 51))
		var/obj/structure/data_lan_cable/S = new(locate(x, 1, 2))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/MA = mc_z2_computer(29, 1, "WEST")
	var/obj/structure/modular_computer/MB = mc_z2_computer(51, 1, "EAST")
	var/obj/structure/data_microwave/DA = new(locate(30, 1, 2))
	var/obj/structure/data_microwave/DB = new(locate(50, 1, 2))
	mc_power(DA)
	mc_power(DB)
	DA.set_dir(EAST)
	DB.set_dir(EAST)
	computer_lan_changed()
	mc_check(!DA.link_partner() && !MA.lan_find("EAST"), "dishes not facing each other do not link")
	DB.set_dir(WEST)
	computer_lan_changed()
	mc_check(DA.link_partner() == DB && DB.link_partner() == DA && MA.lan_find("EAST") == MB && MB.lan_find("WEST") == MA, "two dishes facing each other with a clear line join their networks")
	new /turf/wall(locate(40, 1, 2))
	computer_lan_changed()
	mc_check(DA.link_partner() == DB, "the masts clear a built wall")
	new /turf/wall/rockwall(locate(40, 1, 2))
	computer_lan_changed()
	mc_check(computer_microwave_obstacle(locate(40, 1, 2)) == COMPUTER_MICROWAVE_ROCK && !DA.link_partner() && !MA.lan_find("EAST"), "natural rock on the line blocks the beam")
	var/obj/structure/microwave_reflector/R = new(locate(40, 7, 2))
	computer_lan_changed()
	mc_check(DA.link_partner() == DB && MA.lan_find("EAST") == MB, "a reflector both dishes face bends the link round the rock")
	R.anchored = FALSE
	computer_lan_changed()
	mc_check(!DA.link_partner(), "an unfastened reflector carries nothing")
	R.anchored = TRUE
	new /turf/floor/plating(locate(40, 1, 2))
	computer_lan_changed()
	DB.forceMove(locate(50 + COMPUTER_MICROWAVE_RANGE, 1, 2))
	mc_check(!DA.link_partner() || get_dist(DA, DA.link_partner()) <= COMPUTER_MICROWAVE_RANGE, "links reach no further than the range")
	DB.forceMove(locate(50, 1, 2))
	computer_lan_changed()
	mc_check(DA.link_partner() == DB, "back in range the link returns")

/proc/mc_wireless_tests()
	for (var/x = 3 to 6)
		var/obj/structure/data_lan_cable/S = new(locate(x, 3, 1))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/W = mc_lan_computer(3, /obj/structure/modular_computer, TRUE, 3)
	W.network_card().hostname = "WIRED"
	W.hosted_services = list(COMPUTER_SERVICE_MAIL)
	var/obj/structure/modular_computer/laptop/L = new(locate(12, 3, 1))
	L.case_open = TRUE
	L.install_module(new /obj/item/computer_module/processor/microprocessor(L.loc), null)
	L.install_module(new /obj/item/computer_module/storage/hard_drive(L.loc), null)
	L.install_module(new /obj/item/computer_module/battery(L.loc), null)
	var/obj/item/computer_module/network_card/wireless/card = new(L.loc)
	card.hostname = "AIR"
	L.install_module(card, null)
	L.enabled = TRUE
	mc_check(L.lan_fault() == "No wireless access point is in range." && !L.lan(), "a wireless card needs an access point")
	var/obj/structure/data_access_point/AP = new(locate(6, 3, 1))
	mc_check(!AP.working() && !L.lan(), "an unpowered access point carries nothing")
	mc_power(AP)
	mc_check(AP.working() && L.lan_fault() == "" && L.lan() == W.lan() && L.lan_peers().len == 2, "a powered access point joins the laptop to the cable's network")
	mc_check(W.lan_peers().len == 2 && W.lan().hosts.len == 1 && L.lan_address() == 2, "wireless machines come after the cabled ones and need no switch port")
	L.forceMove(locate(14, 3, 1))
	mc_check(!L.lan() && findtext(L.lan_fault(), "access point") && W.lan_peers().len == 1, "out of range the laptop drops off")
	L.forceMove(locate(12, 3, 1))
	mc_act(L, "open_program", "mail")
	mc_check(mc_act(L, "mail_send", null, list("to" = "wired", "subject" = "Air", "body" = "Over the air."), "w1") == "Mail sent to WIRED@WIRED.", "mail goes over the air")
	// Cell tower and phone.
	var/obj/structure/cell_tower/T = new(locate(5, 3, 1))
	var/obj/item/weapon/telephone/mobile/smartphone/P = new(locate(25, 3, 1))
	P.phonenumber = 1234
	var/obj/structure/modular_computer/phone/PC = P.apps_computer()
	var/obj/item/computer_module/network_card/PCard = PC.wireless_card()
	mc_check(PC.loc == P && PC.os_id == "unga_mobile" && PC.os().shell == "mobile" && PC.cpu_tier() == 3 && PCard && PCard.cellular && PC.hostname() == "PHONE1234" && PC.fault() == "", "a smartphone carries a computer with a cellular modem")
	mc_check(P.apps_computer() == PC, "the phone's computer is made once")
	PC.enabled = TRUE
	mc_check(PC.wireless_link() == T && PC.lan() == W.lan() && PC.lan_peers().len == 3, "a cell tower on data cable carries the phone's data")
	mc_check(T.data_radio_range(card) == 0 && T.data_radio_range(PCard) == T.maxrange, "only cellular cards use cell towers")
	mc_act(PC, "open_program", "dir")
	mc_check(length(PC.ui_data(null)["dir"]["hosts"]) == 3, "the phone's Directory lists the network")
	mc_act(PC, "home")
	var/list/phone_data = PC.ui_data(null)
	mc_check(phone_data["lan"] && phone_data["lan"]["fault"] == "" && phone_data["battery"] == 100, "the phone shows its signal and battery on the home screen")
	var/charge = P.torch_charge
	mc_check(PC.spend_power() && P.torch_charge == charge - COMPUTER_PHONE_ACTION_COST, "each app action spends phone battery")
	P.torch_charge = 0
	mc_check(!PC.has_power() && PC.fault() == "It has no power.", "a flat phone cannot run its apps")
	P.torch_charge = P.torch_max_charge
	PC.forceMove(P.loc)
	mc_check(PC.fault() == "It is not in a phone.", "the apps run only inside the phone")
	PC.forceMove(P)
	PC.drive().write_file("contacts", "Ada 4321")
	mc_prepare_smartphone_flashlight(P)
	// Smart Home over the network.
	if (!smart_hubs)
		smart_hubs = list()
	var/obj/structure/smart_hub/hub = new(locate(4, 3, 1))
	hub.hub_id = "probe-hub"
	hub.hub_name = "hearth"
	mc_power(hub)
	computer_lan_changed()
	mc_act(L, "open_program", "smarthome")
	var/list/home = L.ui_data(null)["smarthome"]
	mc_check(home && length(home["hubs"]) == 1 && home["hub"] == "probe-hub" && home["access"] == "guest", "Smart Home lists the hub on the network")
	mc_check(mc_act(L, "home_command", null, list("text" = "status"), "h1") == "Hearth: Hearth is online.", "a command reaches the hub over the network")
	mc_check(findtext(mc_act(L, "home_command", null, list("text" = "lights off"), "h2"), "Only residents"), "the hub's own rights still apply")
	mc_act(PC, "open_program", "smarthome")
	mc_check(length(PC.ui_data(null)["smarthome"]["hubs"]) == 1, "the phone reaches the hub through the cell tower")

// Two cable networks on level 2 joined by modems over a line of utility poles.
/proc/mc_z2_computer(x, y, hostname)
	var/turf/T = locate(x, y, 2)
	var/obj/structure/modular_computer/C = new(T)
	mc_power(C)
	C.case_open = TRUE
	C.install_module(new /obj/item/computer_module/processor(T), null)
	C.install_module(new /obj/item/computer_module/storage(T), null)
	var/obj/item/computer_module/network_card/card = new(T)
	card.hostname = hostname
	C.install_module(card, null)
	C.enabled = TRUE
	return C

/proc/mc_modem_tests()
	for (var/x in list(2, 3, 21, 22))
		var/obj/structure/data_lan_cable/S = new(locate(x, 3, 2))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/A = mc_z2_computer(2, 3, "HOME")
	var/obj/structure/modular_computer/B = mc_z2_computer(22, 3, "BBS")
	B.hosted_services = list(COMPUTER_SERVICE_MAIL)
	var/obj/structure/data_modem/MA = new(locate(3, 3, 2))
	var/obj/structure/data_modem/MB = new(locate(21, 3, 2))
	MA.number = 1111
	MB.number = 2222
	mc_check(findtext(MA.dial(2222), "not working"), "an unpowered modem cannot dial")
	mc_power(MA)
	mc_power(MB)
	mc_check(findtext(MA.dial(2222), "utility pole"), "a modem needs a utility pole nearby")
	for (var/x = 3 to 18 step 3)
		new /obj/structure/phoneline(locate(x, 5, 2))
	mc_check(MA.dial(2222) == "No modem answers at 2222.", "a modem off the line does not answer")
	new /obj/structure/phoneline(locate(21, 5, 2))
	mc_check(A.reachable_peers().len == 1, "without a call the networks stay apart")
	mc_check(MA.dial(2222) == "Connected to 2222." && MA.linked() && MB.linked(), "dialling along the line opens a call")
	mc_check(A.reachable_peers().len == 2 && A.lan_find("BBS") == B && B.lan_find("HOME") == A, "a call joins the two networks")
	var/obj/structure/data_modem/MC = new(locate(22, 4, 2))
	MC.number = 3333
	mc_power(MC)
	new /obj/structure/data_lan_cable(locate(22, 4, 2))
	mc_check(MC.dial(1111) == "1111 is busy.", "a modem on a call is busy")
	mc_act(A, "open_program", "mail")
	mc_check(mc_act(A, "mail_send", null, list("to" = "bbs", "subject" = "Dial", "body" = "Over the phone."), "d1") == "Mail sent to BBS@BBS.", "mail crosses the modem call")
	MB.hang_up()
	mc_check(!MA.linked() && !MA.peer && A.reachable_peers().len == 1, "hanging up drops the link at both ends")
	MA.dial(2222)
	MB.anchored = FALSE
	MB.anchor_toggled()
	mc_check(!MA.linked() && A.reachable_peers().len == 1, "unfastening a modem drops its call")
	MB.anchored = TRUE

/obj/structure/telecom/relay/mc_test
	network_key = "mckey"
/obj/structure/telecom/relay/mc_test/on_air()
	return TRUE

/proc/mc_uplink_tests()
	var/datum/shard_group/old_group = shard_group
	shard_group = new /datum/shard_group
	shard_group.region = "home"
	shard_group.name = "Home Land"
	for (var/x = 2 to 4)
		var/obj/structure/data_lan_cable/S = new(locate(x, 8, 2))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/P = mc_z2_computer(2, 8, "POST")
	P.hosted_services = list(COMPUTER_SERVICE_MAIL)
	mc_act(P, "open_program", "mail")
	var/list/far = list("to" = "bob@far/east", "subject" = "Grain", "body" = "Ship forty sacks.")
	mc_check(findtext(mc_act(P, "mail_send", null, far, "nobody"), "verified"), "mail to another land needs a verified account")
	mc_check(findtext(mc_act(P, "mail_send", null, far, "probe"), "No region uplink"), "and a region uplink")
	var/obj/structure/data_uplink/U = new(locate(3, 8, 2))
	mc_power(U)
	mc_check(!U.working(), "an uplink needs an on-air relay beside it")
	var/obj/structure/telecom/relay/mc_test/R = new(locate(3, 9, 2))
	civ_relay_outbound_queue = list()
	mc_check(U.working() && mc_act(P, "mail_send", null, far, "probe") == "Mail sent to BOB@FAR/EAST." && civ_relay_outbound_queue.len == 1, "mail to another land goes out through the relay")
	var/list/envelope = civ_relay_outbound_queue.len ? civ_relay_outbound_queue[1] : list()
	mc_check(envelope["frequency"] == COMPUTER_UPLINK_CHANNEL && envelope["key"] == "mckey" && envelope["verb"] == "BOB@FAR/east" && envelope["name"] == "POST@POST" && envelope["message"] == "Grain\tShip forty sacks.", "the envelope carries the address, the reply address and the mail")
	mc_check(findtext(mc_act(P, "mail_send", null, list("to" = "bob@far/home", "body" = "x"), "probe"), "this land"), "an address in this land is refused")
	var/mails = P.drive().records_of("mail").len
	mc_check(computer_uplink_receive(list(R), list("verb" = "CAROL@POST/home", "message" = "Hi\tFrom afar.", "name" = "ZED@ZED"), "East"), "mail from another land is filed")
	var/list/f = P.drive().record_fields(P.drive().records_of("mail")[mails + 1])
	mc_check(P.drive().records_of("mail").len == mails + 1 && f[2] == "CAROL" && f[3] == "ZED@ZED/EAST" && f[5] == "From afar.", "in the named server, with a reply address")
	mc_check(!computer_uplink_receive(list(R), list("verb" = "CAROL@POST/west", "message" = "a\tb", "name" = "ZED"), "East") && !computer_uplink_receive(list(R), list("verb" = "CAROL@NONE/home", "message" = "a\tb", "name" = "ZED"), "East"), "mail for another land or an unknown server is not filed")
	// Over a subsea interconnector station instead of a relay (space/subsea_interconnector.dm).
	qdel(R)
	mc_check(!U.working(), "with the relay gone the uplink stops")
	var/old_age = map.ordinal_age
	map.ordinal_age = 9
	var/obj/structure/civ_generator/interconnector/I = new(locate(4, 9, 2))
	var/obj/structure/cable/link_cable = new(I.loc)
	SET_LAZY_ON(I, powersource, link_cable)
	link_cable.connections |= I
	I.enabled = TRUE
	I.link_key = "northsea"
	I.reaches_edge = TRUE
	mc_check(I.interconnector_ready() && U.working(), "an uplink beside a ready interconnector station works with no relay")
	civ_relay_outbound_queue = list()
	// The per-key send pause is not what this checks.
	var/list/sends = computer_lan_table("sends")
	sends -= "probe"
	mc_check(mc_act(P, "mail_send", null, far, "probe") == "Mail sent to BOB@FAR/EAST." && civ_relay_outbound_queue.len == 1, "mail to another land goes out over the subsea cable")
	envelope = civ_relay_outbound_queue.len ? civ_relay_outbound_queue[1] : list()
	mc_check(envelope["frequency"] == SUBSEA_INTERCONNECTOR_DATA_CHANNEL && envelope["key"] == "northsea" && envelope["verb"] == "BOB@FAR/east" && envelope["message"] == "Grain\tShip forty sacks.", "on the station's link key and the subsea data channel")
	mails = P.drive().records_of("mail").len
	mc_check(subsea_interconnector_data_receive(list("key" = "northsea", "verb" = "CAROL@POST/home", "message" = "Hi\tBy cable.", "name" = "ZED@ZED"), "East") && P.drive().records_of("mail").len == mails + 1, "mail from another land over the cable is filed")
	mc_check(!subsea_interconnector_data_receive(list("key" = "other", "verb" = "CAROL@POST/home", "message" = "Hi\tx", "name" = "ZED"), "East"), "only a station on the mail's key delivers it")
	I.enabled = FALSE
	mc_check(!U.working() && !subsea_interconnector_data_receive(list("key" = "northsea", "verb" = "CAROL@POST/home", "message" = "Hi\tx", "name" = "ZED"), "East"), "a station switched off carries no mail")
	map.ordinal_age = old_age
	shard_group = old_group

/proc/mc_satellite_tests()
	if (!satellite_stations)
		satellite_stations = list()
	for (var/x in list(2, 3, 124, 125))
		var/obj/structure/data_lan_cable/S = new(locate(x, 11, 2))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/HA = mc_z2_computer(3, 11, "FARM")
	var/obj/structure/modular_computer/HB = mc_z2_computer(124, 11, "TOWN")
	var/obj/structure/data_dish/DA = new(locate(2, 11, 2))
	var/obj/structure/data_dish/DB = new(locate(125, 11, 2))
	mc_power(DA)
	mc_power(DB)
	mc_check(!DA.linked_dishes().len && HA.reachable_peers().len == 1, "a dish with no relay overhead reaches nothing")
	var/obj/structure/satellite_station/S1 = new(locate(15, 9, 2))
	var/obj/structure/satellite_station/S2 = new(locate(120, 9, 2))
	S1.satellites = list("data")
	S2.satellites = list("data")
	mc_check(computer_relay_chain(DA).len == 1 && !DA.linked_dishes().len && HA.reachable_peers().len == 1, "two relays too far apart do not link")
	var/obj/structure/satellite_station/S3 = new(locate(70, 9, 2))
	S3.satellites = list("navigation")
	mc_check(!DA.linked_dishes().len, "only data relay satellites pass data")
	S3.satellites = list("navigation", "data")
	mc_check(computer_relay_chain(DA).len == 3 && DA.linked_dishes().len == 1 && HA.reachable_peers().len == 2 && HA.lan_find("TOWN") == HB && HB.lan_find("FARM") == HA, "a chain of overlapping relays joins dishes across the land")
	S3.satellites -= "data"
	mc_check(HA.reachable_peers().len == 1, "losing a relay in the middle breaks the chain")
	S3.satellites |= "data"

/proc/mc_lan_tests()
	for (var/x = 3 to 14)
		var/obj/structure/data_lan_cable/S = new(locate(x, 9, 1))
		S.port_mask = EAST|WEST
	var/obj/structure/modular_computer/A = mc_lan_computer(4)
	var/obj/structure/modular_computer/B = mc_lan_computer(6)
	mc_check(A.lan_fault() == "" && A.lan_peers().len == 2 && A.lan_address() == 1 && B.lan_address() == 2, "two machines share bare cable, addressed by position")
	mc_check(A.lan() == B.lan() && A.lan() == A.lan(), "one cached network for the whole cable")
	mc_check(mc_act(A, "open_program", "net") == "Running NETWORK." && mc_act(A, "net_rename", null, list("name" = "post office!")) == "This machine is now POSTOFFICE.", "rename a machine")
	mc_act(A, "net_rename", null, list("name" = "POST"))
	mc_act(B, "open_program", "net")
	mc_act(B, "net_rename", null, list("name" = "CLERK"))
	mc_check(findtext(mc_act(B, "net_rename", null, list("name" = "x")), "two letters"), "a hostname needs two characters")
	var/list/data = A.ui_data(null)
	var/list/net = data["net"]
	mc_check(net && net["machines"] == 2 && net["capacity"] == 2 && length(net["hosts"]) == 2 && data["lan"]["hostname"] == "POST", "the Network program lists the machines")
	mc_check(mc_act(A, "net_service", COMPUTER_SERVICE_MAIL) == "Started the mail server." && A.hosts_service(COMPUTER_SERVICE_MAIL), "anyone can host mail")
	mc_check(findtext(mc_act(A, "net_service", COMPUTER_SERVICE_CHAT, null, "unverified"), "verified") && !(COMPUTER_SERVICE_CHAT in A.hosted_services), "a chat server needs a verified account")
	approved_list = list("probe")
	approved_list_ready = TRUE
	mc_check(mc_act(A, "net_service", COMPUTER_SERVICE_CHAT) == "Started the chat server." && mc_act(A, "net_service", COMPUTER_SERVICE_BOARD, null, "probe") == "Started the bulletin board.", "a verified account hosts chat and a board")
	// Mail.
	mc_act(B, "open_program", "mail")
	mc_check(mc_act(B, "mail_send", null, list("to" = "post", "subject" = "Grain", "body" = "Ten sacks ready."), "k1") == "Mail sent to POST@POST.", "send mail to a hostname")
	mc_check(findtext(mc_act(B, "mail_send", null, list("to" = "post", "subject" = "Again", "body" = "x"), "k1"), "Wait"), "one message every two seconds per key")
	mc_check(findtext(mc_act(B, "mail_send", null, list("to" = "post@nowhere", "body" = "x"), "k2"), "No mail server"), "an unknown mail server is refused")
	mc_act(A, "open_program", "mail")
	data = A.ui_data(null)
	var/list/inbox = data["mail"]["inbox"]
	mc_check(inbox.len == 1 && inbox[1]["from"] == "CLERK" && inbox[1]["subject"] == "Grain" && inbox[1]["unread"] == 1, "the inbox shows the new mail")
	mc_check(mc_act(A, "mail_open", inbox[1]["index"], list("server" = "POST")) == "" && A.ui_data(null)["mail"]["open"]["body"] == "Ten sacks ready.", "open the mail")
	mc_check(A.ui_data(null)["mail"]["inbox"][1]["unread"] == 0, "opened mail is read")
	mc_check(!B.ui_data(null)["mail"]["inbox"].len, "a machine sees only its own mailbox")
	// A third machine needs a switch.
	var/obj/structure/modular_computer/C = mc_lan_computer(8)
	mc_check(findtext(C.lan_fault(), "switch") && !C.lan_peers().len && findtext(mc_act(A, "chat_send", null, list("text" = "hi")), "switch"), "three machines on bare cable need a switch")
	var/obj/structure/data_switch/W = new(locate(10, 9, 1))
	var/obj/structure/cable/wcable = new(W.loc)
	var/obj/structure/engine/WE = new(W.loc)
	WE.on = TRUE
	WE.maxpower = 100
	wcable.connections |= WE
	WE.connections |= wcable
	SET_LAZY_ON(W, powersource, wcable)
	wcable.connections |= W
	mc_check(C.lan_fault() == "" && C.lan_peers().len == 3 && C.lan().capacity() == 8, "a powered switch adds eight ports")
	mc_act(C, "open_program", "net")
	mc_act(C, "net_rename", null, list("name" = "MILL"))
	// Chat.
	mc_act(B, "open_program", "chat")
	mc_act(C, "open_program", "chat")
	mc_check(mc_act(B, "chat_send", null, list("text" = "hello <b>all</b>"), "k3") == "" && A.chat_lines && A.chat_lines.len == 1 && findtext(A.chat_lines[1], "CLERK: hello"), "chat reaches the server's room, sanitised")
	var/list/chat = C.ui_data(null)["chat"]
	mc_check(chat["server"] == "POST" && length(chat["lines"]) == 1, "another machine reads the room")
	for (var/i = 1 to 55)
		mc_act(C, "chat_send", null, list("text" = "line [i]"), "c[i]")
	mc_check(A.chat_lines.len == COMPUTER_CHAT_SCROLLBACK, "chat keeps the last 50 lines")
	// Board.
	mc_act(B, "open_program", "board")
	mc_check(mc_act(B, "board_post", null, list("title" = "Notices", "body" = "Market on Sunday."), "k4") == "Posted.", "post on the board")
	mc_act(C, "open_program", "board")
	mc_act(C, "board_thread", null, list("title" = "Notices"))
	var/list/board = C.ui_data(null)["board"]
	mc_check(length(board["threads"]) == 1 && board["thread"] == "Notices" && length(board["posts"]) == 1 && board["posts"][1]["author"] == "CLERK", "another machine reads the thread")
	for (var/i = 2 to 25)
		mc_act(C, "board_post", null, list("title" = "T[i]", "body" = "x"), "b[i]")
	mc_check(length(C.ui_data(null)["board"]["threads"]) == COMPUTER_BOARD_THREADS, "a board holds 20 threads")
	mc_check(findtext(mc_act(C, "board_delete", 1), "own console"), "only the board's console removes posts")
	mc_act(A, "open_program", "board")
	var/posts_before = A.drive().records_of("post").len
	mc_check(mc_act(A, "board_delete", A.drive().records_of("post")[1]) == "Post removed." && A.drive().records_of("post").len == posts_before - 1, "the board's console removes a post")
	for (var/i = 1 to 31)
		computer_send_refusal("hourly", TRUE)
		computer_lan_table("sends")["hourly"] = -100
	mc_check(findtext(computer_send_refusal("hourly", TRUE), "this hour"), "30 board posts an hour per key")
	// Terminals.
	var/obj/structure/modular_computer/terminal/T = mc_lan_computer(12, /obj/structure/modular_computer/terminal, FALSE)
	T.enabled = FALSE
	mc_check(!T.module_in(COMPUTER_SLOT_CPU) && T.slot_capacity(COMPUTER_SLOT_CPU) == 0 && T.fault() == "No terminal host answers on the network.", "a terminal needs a host")
	mc_act(A, "open_program", "net")
	mc_check(mc_act(A, "net_service", COMPUTER_SERVICE_TERMINALS) == "Started the terminal host.", "host terminals")
	mc_check(T.fault() == "" && T.cpu_tier() == 1 && T.drive() == A.drive() && T.os() == A.os(), "the terminal borrows the host's processor, drive and OS")
	T.enabled = TRUE
	mc_check(mc_act(T, "open_program", "files") == "Running FILES." && mc_act(T, "save_file", 0, list("name" = "ledger", "body" = "Paid.")) == "Saved LEDGER." && A.drive().file_index("LEDGER"), "a terminal writes to the host's drive")
	T.active_program = "net"
	mc_check(findtext(mc_act(T, "net_service", COMPUTER_SERVICE_MAIL), "cannot host"), "a terminal cannot host services")
	// Factory monitors on the cable.
	new /obj/structure/factory_monitor(locate(13, 9, 1))
	mc_act(B, "open_program", "factory")
	var/list/factory = B.ui_data(null)["factory"]
	mc_check(factory && length(factory["monitors"]) == 1, "the Factory program finds the monitor on the cable")
	// Cutting the cable splits the network.
	var/revision = computer_lan_revision()
	qdel(locate(/obj/structure/data_lan_cable) in locate(7, 9, 1))
	mc_check(computer_lan_revision() > revision && A.lan() != C.lan() && A.lan_peers().len == 2 && C.lan_peers().len == 1 && T.fault() == "No terminal host answers on the network.", "cutting the cable splits the network and strands the terminal")
	mc_check(findtext(mc_act(C, "chat_send", null, list("text" = "anyone?"), "k9"), "no chat server"), "the far side loses the chat server")
	// Too much cable fails closed.
	mc_check(!computer_lan_network(null), "no cable, no network")
	return list(A, B)
/world/New()
	OpenPort("none")
	generate_gameid()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	movementMachine = new
	map = new /obj/map_metadata/mc_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.ordinal_age = 7
	try
		build_research_tree()
		var/datum/research_node/node = get_research_node("electronic_computing")
		var/datum/research_node/digital = get_research_node("digital_computing")
		mc_check(node && node.era_tier == 7 && ("automation" in node.prereqs) && ("electricity" in node.prereqs), "Electronic Computing is a 1969 node after Automation and Electricity")
		mc_check(digital && ("electronic_computing" in digital.prereqs), "Digital Computing now follows Electronic Computing")
		mc_check(get_recipe_node_req("/obj/structure/modular_computer") == "electronic_computing" && get_recipe_node_req("/obj/item/computer_module/printer") == "electronic_computing", "1969 parts need Electronic Computing")
		mc_check(get_recipe_node_req("/obj/item/computer_module/storage/hard_drive") == "digital_computing" && get_recipe_node_req("/obj/item/computer_module/storage/solid_state") == "consumer_electronics", "later drives need later research")
		mc_check(isnull(computer_os_defs) && isnull(computer_program_defs), "definitions are not built at startup")
		var/datum/computer_os/os = computer_os_def("unga_cli")
		mc_check(os && os.shell == "cli" && ("files" in os.bundled) && computer_program_def("files"), "Unga OS bundles Files")
		mc_check(computer_os_def("unga_cli") == os, "one shared OS definition")
		// A powered cable.
		var/obj/structure/cable/cable = new(locate(5, 5, 1))
		var/obj/structure/engine/E = new(cable.loc)
		E.on = TRUE
		E.maxpower = 100
		cable.connections |= E
		E.connections |= cable
		var/obj/structure/modular_computer/C = new(locate(5, 5, 1))
		SET_LAZY_ON(C, powersource, cable)
		cable.connections |= C
		mc_check(C.fault() == "It has no processor.", "a bare chassis has no processor")
		var/obj/item/computer_module/processor/cpu = new(locate(6, 5, 1))
		mc_check(!C.install_module(cpu, null) && !(cpu in C.contents), "a closed case refuses parts")
		C.case_open = TRUE
		mc_check(C.install_module(cpu, null) && C.cpu_tier() == 1, "a processor fits")
		var/obj/item/computer_module/processor/spare = new(locate(6, 5, 1))
		mc_check(!C.install_module(spare, null), "the processor slot holds one")
		mc_check(C.fault() == "" && !C.operational(), "with a processor and power it can start, but is off")
		C.enabled = TRUE
		mc_check(C.operational(), "switched on it runs")
		mc_check(findtext(mc_act(C, "open_program", "files"), "storage drive") && C.active_program == "", "Files needs a drive")
		var/list/data = C.ui_data(null)
		var/list/programs = data["programs"]
		var/list/files_entry = programs[1]
		mc_check(data["powered"] == 1 && data["shell"] == "cli" && files_entry["available"] == 0 && length(files_entry["reason"]), "the window marks Files unavailable")
		var/obj/item/computer_module/storage/tape = new(locate(6, 5, 1))
		var/obj/item/computer_module/media_reader/reader = new(locate(6, 5, 1))
		var/obj/item/computer_module/printer/printer = new(locate(6, 5, 1))
		mc_check(C.install_module(tape, null) && C.install_module(reader, null) && C.install_module(printer, null), "drive, diskette drive and printer fit")
		mc_check((COMPUTER_CAP_STORAGE in C.capabilities()) && (COMPUTER_CAP_MEDIA in C.capabilities()) && (COMPUTER_CAP_PRINT in C.capabilities()), "modules grant their capabilities")
		mc_check(mc_act(C, "open_program", "files") == "Running FILES." && C.active_program == "files", "Files runs")
		mc_act(C, "new_file")
		mc_check(C.open_file == 0, "new file opens an empty editor")
		mc_check(mc_act(C, "save_file", 0, list("name" = " field notes ", "body" = "North field: barley.\nSouth: rye.")) == "Saved FIELD NOTES." && tape.file_count() == 1 && C.open_file == 1, "save a new file with a cleaned name")
		mc_check(findtext(mc_act(C, "save_file", 0, list("name" = "field notes", "body" = "x")), "already exists") && tape.file_count() == 1, "names stay unique")
		mc_check(findtext(mc_act(C, "save_file", 0, list("name" = "", "body" = "x")), "name"), "a file needs a name")
		mc_check(mc_act(C, "save_file", 1, list("name" = "field notes", "body" = "Barley everywhere.")) == "Saved FIELD NOTES." && tape.file_bodies[1] == "Barley everywhere.", "edit a file in place")
		var/long = ""
		for (var/i = 1 to 300)
			long += "0123456789"
		mc_act(C, "save_file", 0, list("name" = "long", "body" = long))
		mc_check(length(tape.file_bodies[tape.file_index("LONG")]) == COMPUTER_FILE_MAX_CHARS, "file bodies are capped")
		var/full = 2
		while (full < 10 && mc_act(C, "save_file", 0, list("name" = "fill [full]", "body" = long)) != "Not enough space.")
			full++
		mc_check(tape.used_chars() <= tape.capacity_kb * COMPUTER_CHARS_PER_KB && full < 10, "a drive refuses files past its capacity")
		for (var/i = tape.file_count(), i > 1, i--)
			mc_act(C, "delete_file", i)
		mc_check(tape.file_count() == 1, "delete files")
		data = C.ui_data(null)
		var/list/files = data["files"]
		var/list/listed = files ? files["list"] : null
		mc_check(files && files["drive"] && listed && listed.len == 1 && isnull(files["disk"]) && files["printer"]["paper"] == 0, "the window lists the drive, no disk and an empty printer")
		var/obj/item/computer_module/disk/disk = new(reader)
		mc_check(C.disk() == disk, "a diskette sits in the drive")
		mc_check(mc_act(C, "copy_to_disk", 1) == "Copied FIELD NOTES to the diskette." && disk.file_count() == 1, "copy a file to the diskette")
		tape.delete_file(1)
		mc_check(mc_act(C, "copy_from_disk", 1) == "Copied FIELD NOTES from the diskette." && tape.file_bodies[1] == "Barley everywhere.", "copy it back")
		mc_check(mc_act(C, "print_file", 1) == "The printer is out of paper.", "no paper, no print")
		printer.paper = 2
		mc_check(mc_act(C, "print_file", 1) == "Printed FIELD NOTES." && printer.paper == 1, "print a file")
		var/obj/item/weapon/paper/sheet = locate(/obj/item/weapon/paper) in C.loc
		mc_check(sheet && sheet.name == "field notes" && findtext(sheet.info, "Barley everywhere."), "the printout carries the text")
		qdel(sheet)
		mc_check(mc_act(C, "power") == "" && !C.enabled && !C.operational(), "power off")
		mc_check(mc_act(C, "home") == "" , "actions still answer when off")
		C.enabled = TRUE
		mc_act(C, "open_program", "files")
		var/list/modules = C.modules()
		mc_check(modules.len == 4, "four parts fitted")
		C.case_open = FALSE
		mc_check(!C.remove_module(tape, null) && (tape in C.contents), "a closed case keeps its parts")
		var/hub_files = tape.file_count()
		var/disk_files = disk.file_count()
		mc_lan_tests()
		mc_site_tests()
		mc_wireless_tests()
		mc_wireless_signal_tests()
		mc_backbone_tests()
		mc_microwave_tests()
		mc_modem_tests()
		mc_uplink_tests()
		mc_satellite_tests()
		// Native save round trip.
		mc_check(map_storage.Save_World() && map_storage.validate_world_save(), "native save")
		map_storage.ClearMap()
		mc_check(map_storage.Load_World(), "native reload")
		var/obj/structure/modular_computer/R = locate(/obj/structure/modular_computer) in locate(5, 5, 1)
		mc_check(R && R.enabled && !R.case_open && R.os_id == "unga_cli" && R.active_program == "" && R.open_file == -1, "computer settings survive, the session does not")
		var/obj/item/computer_module/RD = R ? R.drive() : null
		var/obj/item/computer_module/RK = R ? R.disk() : null
		var/obj/item/computer_module/printer/RP = R ? R.printer() : null
		mc_check(R && R.cpu_tier() == 1 && RD && RD.file_count() == hub_files && RD.file_names[1] == "FIELD NOTES" && RD.file_bodies[1] == "Barley everywhere.", "the drive keeps its files")
		mc_check(RK && RK.file_count() == disk_files && RP && RP.paper == 1, "the diskette and printer paper survive")
		var/obj/structure/cable/RC = locate(/obj/structure/cable) in locate(5, 5, 1)
		if (R && RC)
			SET_LAZY_ON(R, powersource, RC)
			RC.connections |= R
		mc_check(R && R.operational() && mc_act(R, "open_program", "files") == "Running FILES.", "the restored computer runs Files")
		R.case_open = TRUE
		var/obj/item/computer_module/processor/RCPU = R.module_in(COMPUTER_SLOT_CPU)
		mc_check(R.remove_module(RCPU, null) && !R.enabled && RCPU.loc == R.loc, "pulling the processor shuts it down")
		mc_check(R.fault() == "It has no processor.", "and it cannot start again")
		var/obj/structure/modular_computer/RA = locate(/obj/structure/modular_computer) in locate(4, 9, 1)
		var/obj/item/computer_module/network_card/RN = RA ? RA.network_card() : null
		mc_check(RA && RN && RN.hostname == "POST" && (COMPUTER_SERVICE_MAIL in RA.hosted_services) && (COMPUTER_SERVICE_TERMINALS in RA.hosted_services), "hostname and hosted services survive")
		mc_check(RA && RA.drive() && RA.drive().records_of("mail").len == 1 && RA.drive().records_of("post").len >= 1 && !RA.chat_lines, "mail and posts survive on the drive; chat does not")
		mc_check(locate(/obj/structure/data_switch) in locate(10, 9, 1), "the switch survives")
		var/obj/structure/data_router/RR = locate(/obj/structure/data_router) in locate(10, 11, 1)
		mc_check(RR && RR.dir == SOUTH && RR.allowed && RR.allowed.len == 2, "the router keeps its facing and filter")
		var/obj/structure/modular_computer/RB = locate(/obj/structure/modular_computer) in locate(15, 10, 1)
		mc_check(RB && RB.drive().records_of("reg").len == 1 && RB.drive().file_index("WWW-INDEX"), "registry entries and site pages survive")
		var/obj/item/folded_laptop/RF = locate(/obj/item/folded_laptop) in locate(6, 11, 1)
		var/obj/structure/modular_computer/laptop/RL = RF ? RF.laptop() : null
		var/obj/item/computer_module/battery/RBat = RL ? RL.battery() : null
		mc_check(RL && RBat && RBat.charge == COMPUTER_BATTERY_MAX && RL.drive().file_index("DIARY"), "a folded laptop keeps its parts, charge and files")
		var/obj/structure/modular_computer/desktop/RD2 = locate(/obj/structure/modular_computer/desktop) in locate(4, 11, 1)
		mc_check(RD2 && RD2.cpu_tier() == 2, "the desktop survives")
		var/obj/item/weapon/telephone/mobile/smartphone/RPhone = locate(/obj/item/weapon/telephone/mobile/smartphone) in locate(25, 3, 1)
		var/obj/structure/modular_computer/phone/RPC = RPhone ? locate(/obj/structure/modular_computer/phone) in RPhone : null
		mc_check(RPC && RPC.hostname() == "PHONE1234" && RPC.drive() && RPC.drive().file_index("CONTACTS") && RPhone.apps_computer() == RPC, "a phone keeps its apps and their files")
		mc_check_restored_smartphone_flashlight(RPhone)
		var/obj/structure/data_modem/RM = locate(/obj/structure/data_modem) in locate(3, 3, 2)
		mc_check(RM && RM.number == 1111 && !RM.peer && (RM in computer_modems()), "a modem keeps its number but not its call")
		var/obj/structure/data_dish/RDish = locate(/obj/structure/data_dish) in locate(2, 11, 2)
		mc_check(RDish && (RDish in computer_lan_table("dishes")) && RDish.linked_dishes().len == 1, "dishes and relay satellites survive and link again")
		var/obj/structure/data_microwave/RMW = locate(/obj/structure/data_microwave) in locate(30, 1, 2)
		mc_check(RMW && RMW.dir == EAST && (RMW in computer_lan_table("microwave")) && RMW.link_partner(), "microwave dishes keep their facing and link again after a load")
		var/obj/structure/data_router/backbone/RBB = locate(/obj/structure/data_router/backbone) in locate(61, 7, 1)
		mc_check(RBB && RBB.tunnel == "RED" && RBB.dir == NORTH, "a backbone router keeps its tunnel and facing")
		var/obj/structure/data_access_point/RAP = locate(/obj/structure/data_access_point) in locate(6, 3, 1)
		mc_check(RAP && (RAP in computer_lan_table("radios")) && (locate(/obj/structure/cell_tower) in locate(5, 3, 1)), "access points and cell towers survive and register again")
	catch (var/exception/e)
		mc_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = mc_failures, "byond_build" = world.byond_build)), "result.json")
	del(world)
