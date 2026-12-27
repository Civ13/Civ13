// The Loom, its printed pieces, the room they make and the air unit
// (code/modules/landing_party/), on a small barren map whose rooms are sealed
// ones (compartments.dm) and start without air. Run by hand:
//   python3 tests/ecology_spawning/run_linux.py . tests/loom/probe.dm 400
/world
	hub = ""
	hub_password = ""
	maxx = 26
	maxy = 22
	maxz = 1
	turf = /turf/floor/dirt/dust/regolith
	area = /area/caribbean/nomads/barren
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/loom_failures = 0
var/loom_runtimes = 0

/world/Error(exception/e)
	loom_runtimes++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/loom_check(condition, label)
	if (!condition)
		loom_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/obj/map_metadata/loom_probe/New()
	return
/obj/map_metadata/loom_probe/room_compartments()
	return TRUE
/obj/map_metadata/loom_probe/rooms_start_aired()
	return FALSE

/mob/living/human/loom_probe/New()
	species = new /datum/species/human
/mob/living/human/loom_probe/Life()
	return
/mob/living/human/loom_probe/pressure_suit_sealed()
	return FALSE

/// Lays one layer by hand, in place of the one its timer would lay.
/proc/loom_layer(obj/structure/print_loom/L)
	L.stop_steps()
	L.next_layer()

/// Lays layers by hand until the batch in hand is done.
/proc/loom_run(obj/structure/print_loom/L)
	for (var/i in 1 to 40)
		if (!L.printing)
			return
		loom_layer(L)

/// Lets seconds pass for the room at T, one at a time, with the breaches flushed first. Returns the room.
/proc/loom_pass(turf/T, seconds)
	compartment_flush()
	var/datum/compartment/R = compartment_at(T)
	for (var/i in 1 to seconds)
		R.settled_at -= 10
		R.air()
	return R

/// Waits until check says so, for at most seconds. Returns whether it did.
/proc/loom_wait_turf(turf/T, path, seconds)
	for (var/i in 1 to seconds * 4)
		if (locate(path) in T)
			return TRUE
		sleep(2.5)
	return FALSE

/// Sets one new piece of path down on the tile at x, y.
/proc/loom_put(path, x, y)
	var/obj/item/stack/printed/P = new path(null, 1)
	return P.place_on(locate(x, y, 1))

/proc/loom_printer_checks()
	var/obj/structure/print_loom/L = new(locate(4, 4, 1))
	loom_check(!L.unfolded && !L.anchored && L.density && L.icon_state == "folded", "a new Loom is folded, loose and one tile")
	loom_check(!L.order("floor") && !L.fold(), "folded, it takes no orders")
	var/obj/structure/closet/crate/C = new(locate(4, 4, 1))
	C.density = TRUE
	loom_check(findtext(L.unfold_refusal(), "in the way") && !L.unfold(SOUTH), "it doesn't unfold with something on its tile")
	qdel(C)
	loom_check(L.unfold(SOUTH) && L.anchored && L.unfolded && L.icon_state == "loom" && L.dir == SOUTH, "on clear ground it unfolds")
	loom_check(L.fold() && !L.anchored && L.icon_state == "folded" && L.unfold(SOUTH), "idle, it folds up again")

	// By hand.
	L.fold()
	var/mob/living/human/loom_probe/H = new(locate(5, 4, 1))
	spawn (0)
		L.attack_hand(H)
	sleep(2)
	loom_check(L.icon_state == "unfolding" && L.dir == EAST && !L.unfolded, "somebody unfolding it sees it open up towards them ([L.icon_state], [L.dir])")
	H.forceMove(locate(6, 4, 1))
	sleep(3)
	loom_check(L.icon_state == "folded" && L.dir == SOUTH, "it is folded again when they walk off")
	H.forceMove(locate(5, 4, 1))
	spawn (0)
		L.attack_hand(H)
	sleep(35)
	loom_check(L.unfolded && L.icon_state == "loom" && L.dir == EAST, "and stands open when they are done ([L.icon_state], [L.dir])")
	// Folding by hand plays the reverse 8-frame animation and cancels cleanly on walk-off.
	loom_check(("folding" in icon_states('icons/obj/loom.dmi')) && ("folding-0" in icon_states('icons/obj/loom_tilt.dmi')), "the Loom sheets carry the reverse folding states for 2D and 2.5D")
	spawn (0)
		L.fold_by(H)
	sleep(2)
	loom_check(L.folding && L.unfolded && L.icon_state == "folding" && L.dir == EAST && !L.order("floor"), "somebody folding it sees the folding animation and cannot queue prints ([L.icon_state], [L.dir])")
	H.forceMove(locate(6, 4, 1))
	sleep(3)
	loom_check(!L.folding && L.unfolded && L.icon_state == "loom" && L.dir == EAST, "it stays open when they walk off mid-fold")
	H.forceMove(locate(5, 4, 1))
	spawn (0)
		L.fold_by(H)
	sleep(35)
	loom_check(!L.folding && !L.unfolded && L.icon_state == "folded" && L.dir == SOUTH, "and finishes folded when they wait ([L.icon_state], [L.dir])")
	qdel(H)
	L.unfold(SOUTH)

	// Feed.
	var/list/stock = loom_starting_stock(locate(6, 4, 1))
	var/fed = 0
	for (var/obj/item/I in stock)
		fed += L.feed(I)
	loom_check(length(stock) == 2 && fed == 40 && L.grit == 28 && L.metal == 12, "the starting stock is 28 grit and 12 metal ([L.grit], [L.metal])")
	var/need_grit = 0
	var/need_metal = 0
	var/list/pieces = loom_pieces()
	var/list/count = list()
	for (var/id in loom_room_batches())
		need_grit += pieces[id][4]
		need_metal += pieces[id][5]
		count[id] += pieces[id][3]
	loom_check(need_grit >= 50 && need_grit <= 60 && need_metal <= 12, "a whole room takes [need_grit] grit and [need_metal] metal, so the stock is about half")
	loom_check(count["floor"] >= 9 && count["roof"] >= 9 && count["wall"] >= 14 && count["window"] == 1 && count["hatch"] == 1 && count["air_unit"] == 1, "and gives every piece of one, corners too")
	var/obj/item/weapon/barrier/dirt = new(locate(6, 4, 1))
	loom_check(L.feed(dirt) == 2 && QDELETED(dirt) && L.grit == 30, "a pile of dirt is two grit")
	var/obj/item/stack/ore/copper/copper = new(locate(6, 4, 1), 3)
	loom_check(!L.feed(copper) && copper.amount == 3, "it takes no copper")
	qdel(copper)
	loom_check(!!L.dig_site(), "a shovel finds loose ground beside it")
	var/obj/item/stack/ore/glass/much = new(locate(6, 4, 1), 50)
	loom_check(L.feed(much) == 30 && much.amount == 20 && !L.feed(much), "the hopper stops at sixty and leaves the rest")
	qdel(much)

	// Every kind of piece, layer by layer.
	var/list/drawn = icon_states('icons/obj/loom.dmi')
	for (var/id in pieces)
		var/list/piece = pieces[id]
		L.grit = 60
		L.metal = 30
		L.charge = 240
		loom_check(L.order(id) && L.printing == id && L.grit == 60 - piece[4] && L.metal == 30 - piece[5], "[id]: paid for when it starts")
		var/steps = 0
		var/missing = 0
		while (L.printing && steps < 40)
			if (!(L.rising?.icon_state in drawn))
				missing++
			loom_layer(L)
			steps++
		var/obj/item/stack/printed/P = locate(piece[2]) in locate(4, 3, 1)
		loom_check(steps == 16 && !missing && !L.rising, "[id]: rises in sixteen drawn layers ([steps], [missing] without a picture)")
		loom_check(P && P.amount == piece[3] && (P.icon_state in icon_states(P.icon)), "[id]: [piece[3]] come out in front of it")
		loom_check(L.charge < 240 && abs(240 - L.charge - piece[6]) < 1, "[id]: takes [piece[6]] seconds of battery")
		var/before = L.grit
		if (P && L.take_back(P))
			loom_check(L.grit > before - 0.01, "[id]: one can be melted down again")
		else
			loom_check(FALSE, "[id]: one can be melted down again")
		if (P && !QDELETED(P))
			qdel(P)

	// Waiting for feed and power, and going on by itself.
	L.grit = 2
	L.metal = 0
	loom_check(L.order("wall") && !L.printing && L.waits_for == "grit" && L.queue.len == 1, "short of grit, it waits")
	loom_check(findtext(L.fold_refusal(), "queue"), "and isn't folded up with something in the queue")
	L.add_feed("grit", 10)
	loom_check(L.printing == "wall" && !L.waits_for, "fed, it goes on")
	time_of_day = "Night"
	L.charge = 0
	loom_layer(L)
	loom_check(L.waits_for == "power" && L.printing == "wall", "with a flat battery it stops with the piece in hand")
	time_of_day = "Midday"
	L.charged_at -= 100
	L.settle_charge()
	loom_check(L.charge > 4 && L.charge < 6, "ten seconds of full sun give five of printing ([L.charge])")
	time_of_day = "Night"
	L.charge = 0
	var/obj/structure/landed_lander/kettle/K = new(locate(9, 4, 1))
	K.power_seconds = 5000
	L.charged_at -= 100
	L.settle_charge()
	loom_check(L.charge > 19 && L.charge < 21 && K.power_seconds < 4981 && K.power_seconds > 4978, "at night a lander close by gives twenty and pays for them ([L.charge], [K.power_seconds])")
	K.power_seconds = 1800
	loom_check(!L.near_lander(), "it leaves the lander's cabin half an hour")
	qdel(K)
	L.charge = 240
	L.wake()
	loom_run(L)
	loom_check(!!(locate(/obj/item/stack/printed/wall) in locate(4, 3, 1)), "charged again, it finishes the piece")
	qdel(locate(/obj/item/stack/printed/wall) in locate(4, 3, 1))
	L.grit = 60
	L.metal = 30
	loom_check(L.order_room() && L.queue.len == length(loom_room_batches()) - 1 && !L.order_room(), "a whole room goes in the queue once")
	var/list/line = L.queue.Copy()
	L.queue.Cut(1, 2)
	loom_check(!L.cancel(1, "no such piece") && L.cancel(line.len, line[line.len]) && L.queue.len == line.len - 2 && L.queue[1] == line[2], "a batch is found again after the queue has moved up")
	L.queue = line.Copy()
	loom_check(!L.cancel(1, line[1] == "hatch" ? "window" : "hatch") && L.queue.len == line.len, "and another is never taken in its place")
	loom_check(L.cancel(1, line[1]) && !L.cancel(0, line[1]) && L.queue.len == length(loom_room_batches()) - 2, "a batch can be taken out")
	L.queue.Cut()
	loom_run(L)
	for (var/obj/item/stack/printed/P in locate(4, 3, 1))
		qdel(P)
	L.stop_steps()
	var/began = world.time
	loom_check(L.order("window") && loom_wait_turf(locate(4, 3, 1), /obj/item/stack/printed/window, 14) && world.time - began >= 60, "on its own timers a window is done in about eight seconds ([(world.time - began) / 10])")
	// The light changes while nobody looks.
	time_of_day = "Midday"
	L.charge = 100
	L.settle_charge()
	loom_check(!!L.charge_timer, "a battery that isn't full is looked at now and then")
	L.charged_at -= 100
	L.charge_look()
	time_of_day = "Night"
	L.settle_charge()
	loom_check(L.charge > 104 && L.charge < 106 && L.charge_timer, "what the sun gave before nightfall stays ([L.charge])")
	qdel(locate(/obj/item/stack/printed/window) in locate(4, 3, 1))
	loom_check(length(L.sections()) == 3 && ("print" in L.ui_actions("main")), "its window has its three parts")

	// Abort current print unlocks folding even with a flat battery and refunds unprinted share.
	L.grit = 20
	L.metal = 10
	L.charge = 0
	L.order("hatch")
	loom_check(L.printing == "hatch" && L.grit == 18 && L.metal == 6 && !!L.fold_refusal(), "mid-print at flat battery blocks folding")
	loom_check(L.abort_print() && !L.printing && L.grit == 20 && L.metal == 10 && !L.fold_refusal(), "aborting current print refunds feed and allows folding")

	// Lander draw toggle.
	L.charge = 0
	time_of_day = "Night"
	var/obj/structure/landed_lander/kettle/K2 = new(locate(9, 4, 1))
	K2.power_seconds = 5000
	L.lander_draw = FALSE
	loom_check(!L.near_lander(), "lander draw toggle stops wireless lander draw")
	L.lander_draw = TRUE
	loom_check(!!L.near_lander(), "re-enabling lander draw restores it")
	qdel(K2)
	time_of_day = "Midday"
	L.charge = 240

	// Outpost utilities and sintered stock print cleanly via the shared catalog.
	L.grit = 60
	L.metal = 30
	L.order("steel_sheets")
	loom_run(L)
	var/obj/item/stack/material/steel/st = locate() in locate(4, 3, 1)
	loom_check(istype(st) && st.amount == 2, "Loom sinters steel sheets from metal stock")
	L.order("steel_sheets")
	loom_run(L)
	loom_check(st.amount == 4, "output merges onto an existing matching stack on out_turf")
	qdel(st)
	L.order("airlock_panel")
	loom_run(L)
	var/obj/item/printed_kit/airlock_panel/ap_kit = locate() in locate(4, 3, 1)
	loom_check(istype(ap_kit), "Loom prints outpost airlock panel kit")
	qdel(ap_kit)
	return L

/proc/loom_room_checks()
	var/turf/ground = locate(14, 11, 1)
	loom_check(ground.compartment_vacuum() && !ground.outside_air_breathable() && ground.outside_ambient_c() == barren_ambient_c(), "the open ground is vacuum and as cold as the world")
	var/obj/item/stack/printed/roof/early = new(null, 1)
	loom_check(findtext(early.place_refusal(ground), "floor"), "a roof needs a floor under it")
	// Floor.
	for (var/x in 13 to 15)
		for (var/y in 10 to 12)
			loom_put(/obj/item/stack/printed/floor, x, y)
	var/turf/floor/printed/middle = locate(14, 11, 1)
	loom_check(istype(middle) && middle.ground_type == /turf/floor/dirt/dust/regolith && middle.barren && middle.compartment_vacuum() && !middle.outside_air_breathable(), "a printed floor under the open sky is vacuum still")
	loom_check(findtext(early.place_refusal(middle), "holds"), "a roof needs a wall near it")
	var/obj/item/stack/printed/floor/again = new(null, 1)
	loom_check(findtext(again.place_refusal(middle), "already"), "one floor to a tile")
	// The unit first, so it can say what is missing.
	var/obj/structure/life_support/air_unit/U = loom_put(/obj/item/stack/printed/air_unit, 14, 12)
	loom_check(istype(U) && U.bottle == 300 && U.room_state() == "open" && findtext(U.report("open"), "no roof right here"), "the air unit stands on the floor and asks for a roof ([U?.report("open")])")
	// Walls round it, no corners, with a window to the north and a hatch to the south.
	for (var/n in 10 to 12)
		loom_put(/obj/item/stack/printed/wall, 12, n)
		loom_put(/obj/item/stack/printed/wall, 16, n)
	loom_put(/obj/item/stack/printed/wall, 13, 13)
	loom_put(/obj/item/stack/printed/wall, 15, 13)
	var/obj/structure/window/printed/W = loom_put(/obj/item/stack/printed/window, 14, 13)
	loom_put(/obj/item/stack/printed/wall, 13, 9)
	var/obj/structure/simple_door/habitat_hatch/printed/D = loom_put(/obj/item/stack/printed/hatch, 14, 9)
	loom_check(istype(W) && W.density && W.is_fulltile() && !W.opacity && W.icon_state == "window_h", "the window wall fills its tile and can be seen through")
	loom_check(istype(D) && D.density && !D.is_open(), "the hatch hangs shut")
	var/turf/wall/printed/side = locate(12, 11, 1)
	loom_check(istype(side) && side.density && side.opacity && side.icon_state == "wall3" && side.name == "printed wall" && side.tilt_texture() == "printed", "walls join their neighbours and keep their own look ([side.icon_state])")
	var/turf/sill = get_turf(W)
	loom_check(istype(sill, /turf/floor/printed) && sill:sill && !sill.compartment_vacuum(), "a window on bare ground brings a sill, and its pane keeps the sky out")
	// Roofs, all but one, and one wall missing.
	var/roofs = 0
	for (var/x in 13 to 15)
		for (var/y in 10 to 12)
			if (x == 15 && y == 10)
				continue
			if (loom_put(/obj/item/stack/printed/roof, x, y))
				roofs++
	loom_check(roofs == 8 && istype(get_area(middle), /area/caribbean/roofed), "roofs go up over the floor and make it indoors")
	compartment_flush()
	var/list/leaks = U.leaks()
	loom_check(U.room_state() == "open" && leaks.len == 1 && leaks[1][1] == locate(15, 10, 1) && leaks[1][2] == "no roof", "with one roof missing it isn't closed, and that is what it says ([room_leak_text(get_turf(U), leaks)])")
	loom_check(room_leak_text(get_turf(U), leaks) == "no roof 2 tiles south, 1 east", "it says where, from the unit")
	loom_put(/obj/item/stack/printed/roof, 15, 10)
	compartment_flush()
	leaks = U.leaks()
	loom_check(leaks.len == 1 && leaks[1][1] == locate(15, 9, 1) && leaks[1][2] == "no wall", "then the wall that is still missing ([room_leak_text(get_turf(U), leaks)])")
	loom_check(U.show_leaks() == 1 && (locate(/obj/effect/effect/loom_puff) in locate(15, 9, 1)), "a puff of mist rises there")
	U.look()
	loom_check(U.told == "open" && U.bottle == 300, "open, it holds its bottle back")
	loom_put(/obj/item/stack/printed/wall, 15, 9)
	compartment_flush()
	var/datum/compartment/R = compartment_at(middle)
	loom_check(R && !R.breaches && R.turfs.len == 9 && !length(U.leaks()) && U.room_closed(), "the last wall closes a room of nine tiles, corners or not")
	loom_check(R.air().oxygen < 1 && R.air().temperature < 0 && !middle.outside_air_breathable() && !R.held_air, "closed, it is still empty and cold")

	// People.
	var/mob/living/human/loom_probe/inside = new(middle)
	inside.loc = middle
	var/mob/living/human/loom_probe/outside = new(locate(20, 11, 1))
	outside.loc = locate(20, 11, 1)
	var/turf/nook = locate(12, 13, 1)
	inside.loc = locate(13, 12, 1)
	outside.loc = locate(12, 14, 1)
	loom_check(findtext(early.corner_refusal(nook, inside), "past the walls") && !early.corner_refusal(nook, outside) && !early.corner_refusal(side, inside) && !early.corner_refusal(middle, outside), "a corner is out of reach from inside and says so; from outside it isn't")
	inside.loc = middle
	outside.loc = locate(20, 11, 1)
	loom_check(inside.outside_exposure_step(middle), "nobody breathes in it yet")

	// Filling.
	var/seconds = 0
	U.look()
	loom_check(U.told == "filling" && findtext(U.report("filling"), "seconds to go"), "the unit starts filling and says how long ([U.report("filling")])")
	while (U.room_state() != "good" && seconds < 200)
		loom_pass(middle, 1)
		seconds++
	loom_check(seconds >= 40 && seconds <= 75, "nine tiles are good to breathe after about a minute ([seconds] s)")
	U.look()
	R = compartment_at(middle)
	loom_check(U.told == "good" && U.icon_state == "air_good" && R.held_air && R.alarm_ready, "it says the air is good ([U.report("good")])")
	loom_pass(middle, 60)
	loom_check(R.air().pressure_kpa() > 95 && R.air().pressure_kpa() < 105 && R.air().temperature > 18 && U.bottle > 100 && U.bottle < 115, "it stops at a hundred kPa and room warmth, with bottle to spare ([R.air().pressure_kpa()], [R.air().temperature], [U.bottle])")
	loom_check(!inside.outside_exposure_step(middle) && middle.outside_ambient_c(inside) > 15, "someone inside breathes and is warm")
	loom_check(outside.outside_exposure_step(outside.loc) && outside.outside_ambient_c_probe() < 0, "someone outside does neither")

	// The hatch.
	D.Open()
	for (var/i in 1 to 20)
		if (!D.density)
			break
		sleep(2)
	loom_check(D.is_open() && D.icon_state == "hatchopen", "the hatch opens")
	compartment_flush()
	leaks = U.leaks()
	loom_check(U.room_state() == "open" && leaks.len == 1 && leaks[1][2] == "open hatch", "an open hatch vents the room, and is named ([room_leak_text(get_turf(U), leaks)])")
	U.look()
	loom_check(U.told == "good" && U.hatch_seen, "for someone passing through it says nothing yet")
	var/bottle = U.bottle
	R = loom_pass(middle, 5)
	loom_check(R.air().breathable() && R.air().pressure_kpa() < 95, "five seconds of open hatch cost some air ([R.air().pressure_kpa()])")
	loom_pass(middle, 60)
	loom_check(!middle.outside_air_breathable() && inside.outside_exposure_step(middle) && U.bottle == bottle, "a minute of it empties the room")
	for (var/i in 1 to 60)
		if (D.density)
			break
		sleep(2)
	loom_check(D.density && !D.is_open(), "the hatch swings shut by itself")
	loom_pass(middle, 60)
	loom_check(middle.outside_air_breathable(), "and the unit fills the room again from what is left")
	loom_check(U.bottle < bottle, "out of its bottle ([U.bottle])")

	// A hose from a tank.
	var/obj/structure/bulk_tank/oxygen/full/tank = new(locate(18, 11, 1))
	var/obj/item/transfer_hose/hose = new(get_turf(U))
	SET_WEAK_ON(hose, source, tank)
	loom_check(U.hose_fits() && !hose.refusal(tank, U) && hose.start(U), "a hose couples to the unit")
	bottle = U.bottle
	hose.pump()
	hose.pump()
	loom_check(U.bottle > bottle + 15 && tank.level() < 585, "and fills its bottle from an oxygen tank ([U.bottle])")
	hose.stop(null)
	loom_check(hose.refusal(U, tank) && !U.hose_room("water"), "nothing is drawn from it, and it takes only oxygen")
	U.bottle = 0
	R = compartment_at(middle)
	R.air().oxygen = 0
	loom_check(U.room_state() == "dry" && findtext(U.report("dry"), "transfer hose"), "empty, it asks for a hose ([U.room_state()], [U.report("dry")])")
	U.hose_move("oxygen", 1000)
	loom_check(U.bottle == 300 && !U.hose_room("oxygen"), "the bottle holds three hundred")
	loom_pass(middle, 90)
	loom_check(middle.outside_air_breathable(), "full again, it fills the room")

	// The window.
	W.hit(500)
	loom_check(QDELETED(W) && (locate(/obj/structure/window_frame/printed) in sill), "a broken window leaves its frame")
	compartment_flush()
	leaks = U.leaks()
	loom_check(U.room_state() == "open" && leaks.len == 1 && leaks[1][2] == "broken window", "it vents the room, and is named ([room_leak_text(get_turf(U), leaks)])")
	U.look()
	loom_check(U.told == "open", "the unit says so at once")
	loom_pass(middle, 90)
	loom_check(!middle.outside_air_breathable(), "the air is gone in a minute and a half")
	W = loom_put(/obj/item/stack/printed/window, 14, 13)
	compartment_flush()
	loom_check(istype(W) && !(locate(/obj/structure/window_frame/printed) in sill) && U.room_closed(), "a new window goes into the frame and closes the room")
	U.hose_move("oxygen", 300)
	loom_pass(middle, 90)
	loom_check(middle.outside_air_breathable(), "and it fills again from a full bottle")

	// Every single piece matters.
	var/open = 0
	for (var/x in 13 to 15)
		for (var/y in 10 to 12)
			var/obj/roof/printed/P = locate() in locate(x, y, 1)
			var/obj/item/stack/printed/roof/taken = P.lift_piece()
			compartment_flush()
			if (U.room_state() == "open")
				open++
			loom_put(/obj/item/stack/printed/roof, x, y)
			qdel(taken)
			compartment_flush()
			if (!U.room_closed())
				open = -100
	loom_check(open == 9, "taking any one roof down opens the room, and putting it back closes it ([open])")
	open = 0
	var/walls = 0
	for (var/turf/wall/printed/P in block(locate(12, 9, 1), locate(16, 13, 1)))
		var/turf/T = P
		walls++
		var/obj/item/stack/printed/wall/taken = P.lift_piece()
		compartment_flush()
		if (U.room_state() == "open" && istype(T, /turf/floor/dirt/dust/regolith) && istype(taken) && taken.amount == 1)
			open++
		qdel(taken)
		loom_put(/obj/item/stack/printed/wall, T.x, T.y)
		compartment_flush()
		if (!U.room_closed())
			open = -100
	loom_check(walls == 10 && open == 10, "so does any one of the ten walls, which leave the ground as it was ([open] of [walls])")
	// The floor under someone's feet, with its roof first.
	var/turf/floor/printed/corner = locate(13, 10, 1)
	var/obj/item/first = corner.lift_piece()
	var/obj/item/second = corner.lift_piece()
	compartment_flush()
	loom_check(istype(first, /obj/item/stack/printed/roof) && istype(second, /obj/item/stack/printed/floor) && istype(locate(13, 10, 1), /turf/floor/dirt/dust/regolith) && U.room_state() == "open", "a floor comes up after its roof")
	loom_check(findtext(room_leak_text(get_turf(U), U.leaks()), "no wall"), "and bare ground is an opening ([room_leak_text(get_turf(U), U.leaks())])")
	qdel(first)
	qdel(second)
	// Taking up what stands.
	var/turf/hatch_turf = get_turf(D)
	var/obj/item/stack/printed/hatch/H = D.lift_piece()
	loom_check(istype(H) && QDELETED(D) && istype(hatch_turf, /turf/floor/dirt/dust/regolith), "a hatch comes up with its sill")
	U.bottle = 123
	var/obj/item/stack/printed/air_unit/packed = U.lift_piece()
	loom_check(istype(packed) && packed.bottle == 123, "a unit taken up keeps what is in its bottle")
	var/obj/structure/life_support/air_unit/U2 = packed.place_on(middle)
	loom_check(istype(U2) && U2.bottle == 123, "and has it when it stands again")
	// Used air_unit cannot be melted back for infinite O2 duplication.
	var/obj/structure/print_loom/anti_dup = new(locate(18, 12, 1))
	anti_dup.unfold(SOUTH)
	var/obj/item/stack/printed/air_unit/used_au = U2.lift_piece()
	loom_check(!!used_au.melt_back_refusal() && !anti_dup.take_back(used_au), "a partially used air unit cannot be melted back to duplicate oxygen")
	U2 = used_au.place_on(middle)
	qdel(anti_dup)

	// Re-seal the room before testing air unit battery drain under load.
	loom_put(/obj/item/stack/printed/floor, 13, 10)
	loom_put(/obj/item/stack/printed/roof, 13, 10)
	loom_put(/obj/item/stack/printed/hatch, 14, 9)
	compartment_flush()
	// Air unit internal battery drains under load, stops at 0, and preserves across lift/replace.
	U2.bottle = 300
	U2.battery = 10
	U2.hose_move("oxygen", 0)
	var/before_bat = U2.battery
	R = compartment_at(middle)
	R.air().temperature = -40
	loom_pass(middle, 20)
	loom_check(U2.battery < before_bat && U2.battery == 0, "air unit battery drains under load without a cable")
	R.air().oxygen = 0
	R.air().temperature = -40
	loom_check(U2.room_state() == "unpowered", "a flat air unit reports unpowered")
	U2.battery = 456
	var/obj/item/stack/printed/air_unit/bat_packed = U2.lift_piece()
	loom_check(bat_packed.battery == 456, "a lifted air unit keeps its battery level")
	U2 = bat_packed.place_on(middle)
	loom_check(U2.battery == 456, "and keeps it when placed back down")
	U2.battery = 1800

	// Air unit services worn suit air tank and suit heater.
	var/mob/living/human/loom_probe/suited = new(middle)
	suited.loc = middle
	var/obj/item/clothing/suit/pressure_suit/ps = new(suited)
	ps.heater_charge = 100
	suited.wear_suit = ps
	var/obj/item/pressure_tank/pt = new(suited)
	pt.air_seconds = 600
	suited.back = pt
	U2.bottle = 300
	U2.battery = 1800
	loom_check(U2.service_suit(suited) && pt.air_seconds > 1700 && ps.heater_charge > 7000 && U2.bottle < 300 && U2.battery < 1800, "air unit refills worn suit air tank and recharges suit heater")
	suited.wear_suit = null
	suited.back = null
	qdel(ps)
	qdel(pt)
	qdel(suited)

	// Floor rejects dense structures; roof rejects walls; interior hatch auto-seals roof without free roof duplication.
	var/obj/structure/closet/crate/blocker = new(locate(20, 14, 1))
	blocker.density = TRUE
	var/obj/item/stack/printed/floor/fl_chk = new(null, 1)
	loom_check(!!fl_chk.place_refusal(locate(20, 14, 1)), "printed floor refuses a tile with a dense structure")
	qdel(blocker)
	qdel(fl_chk)
	loom_put(/obj/item/stack/printed/wall, 21, 14)
	var/obj/item/stack/printed/roof/rf_chk = new(null, 1)
	loom_check(!!rf_chk.place_refusal(locate(21, 14, 1)), "printed roof refuses a printed wall tile")
	qdel(rf_chk)
	loom_put(/obj/item/stack/printed/floor, 22, 10)
	loom_put(/obj/item/stack/printed/floor, 22, 12)
	var/obj/structure/simple_door/habitat_hatch/printed/ih = loom_put(/obj/item/stack/printed/hatch, 22, 11)
	var/obj/roof/printed/sill_roof = locate() in locate(22, 11, 1)
	loom_check(istype(ih) && istype(sill_roof) && sill_roof.auto_sill, "interior hatch between printed floors seals overhead automatically")
	var/obj/item/dropped_sill = sill_roof.lift_piece()
	loom_check(!dropped_sill, "removing an automatic doorway sill roof drops no free roof panel")
	qdel(ih.lift_piece())

	// Damaged printed window can be repaired with glass; broken frame salvages grit.
	var/obj/structure/window/printed/rw = loom_put(/obj/item/stack/printed/window, 23, 14)
	rw.hit(15)
	loom_check(rw.health < rw.maxhealth, "window takes damage before shattering")
	rw.hit(100)
	var/obj/structure/window_frame/printed/wf = locate() in locate(23, 14, 1)
	loom_check(istype(wf), "shattered window leaves broken frame")
	qdel(wf)
	// The time a room was without a unit is not made up for by the next one.
	compartment_flush()
	R = compartment_at(middle)
	U2.bottle = 0
	qdel(packed)
	packed = U2.lift_piece()
	compartment_flush()
	R = compartment_at(middle)
	R.air()
	R.air.oxygen = 0
	R.air.inert = 0
	R.settled_at -= 600
	U2 = packed.place_on(middle)
	loom_check(R && !R.breaches && istype(U2) && !U2.bottle && R.air().oxygen < 1 && R.air().inert < 1, "a dry unit set up after a minute's gap brings no air of its own ([R?.air().oxygen], [R?.air().inert])")
	// Roofs fall when the last thing within three tiles that holds them goes.
	for (var/kind in list(/obj/item/stack/printed/window, /obj/item/stack/printed/hatch, /obj/item/stack/printed/wall))
		loom_put(/obj/item/stack/printed/floor, 25, 5)
		var/atom/post = loom_put(kind, 22, 5)
		var/obj/roof/printed/P = loom_put(/obj/item/stack/printed/roof, 25, 5)
		var/stood = P && P.is_supported()
		var/turf/wall/printed/PW = post
		var/obj/structure/window/printed/PG = post
		var/obj/structure/simple_door/habitat_hatch/printed/PH = post
		qdel(istype(PW) ? PW.lift_piece() : (istype(PG) ? PG.lift_piece() : PH.lift_piece()))
		loom_check(stood && building_collapse_pending(), "[kind]: once it is gone the roof three tiles off is looked at")
		for (var/i in 1 to 120)
			if (QDELETED(P))
				break
			sleep(2)
		loom_check(QDELETED(P), "and falls")
		for (var/obj/item/I in locate(25, 5, 1))
			qdel(I)
	// A wall over a floor gives the floor back.
	loom_put(/obj/item/stack/printed/floor, 20, 5)
	loom_put(/obj/item/stack/printed/wall, 20, 5)
	var/turf/wall/printed/over = locate(20, 5, 1)
	loom_check(istype(over) && over.ground_type == /turf/floor/dirt/dust/regolith, "a wall goes over a printed floor")
	qdel(over.lift_piece())
	var/turf/floor/printed/under = locate(20, 5, 1)
	loom_check(istype(under) && under.ground_type == /turf/floor/dirt/dust/regolith, "and leaves it when it is taken up")
	// Destroyed ones become the ground they stood on.
	loom_put(/obj/item/stack/printed/wall, 21, 5)
	var/turf/wall/printed/doomed = locate(21, 5, 1)
	doomed.take_damage(10000)
	loom_check(istype(locate(21, 5, 1), /turf/floor/dirt/dust/regolith), "a wall shot to pieces leaves the ground")
	inside.loc = null
	outside.loc = null

/// The temperature someone feels where they stand.
/mob/living/human/loom_probe/proc/outside_ambient_c_probe()
	var/turf/T = loc
	return T.outside_ambient_c(src)

/// Has someone set a piece down with their own hands, work bar and all.
/proc/loom_hands_checks()
	var/mob/living/human/loom_probe/H = new(locate(20, 16, 1))
	H.loc = locate(20, 16, 1)
	var/obj/item/stack/printed/floor/P = new(H, 2)
	H.r_hand = P
	H.hand = 0
	if (H.get_active_hand() != P)
		H.hand = 1
	loom_check(H.get_active_hand() == P, "a piece in the hand")
	loom_check(P.start_placing(locate(21, 16, 1), H) && istype(locate(21, 16, 1), /turf/floor/printed) && P.amount == 1, "is set down after the work bar")
	loom_check(!P.start_placing(locate(23, 16, 1), H) && istype(locate(23, 16, 1), /turf/floor/dirt/dust/regolith), "not out of reach")
	var/obj/item/weapon/wrench/W = new(H)
	H.r_hand = null
	H.l_hand = null
	H.r_hand = W
	H.l_hand = W
	var/turf/T = locate(21, 16, 1)
	T.attackby(W, H)
	loom_check(istype(locate(21, 16, 1), /turf/floor/dirt/dust/regolith) && (locate(/obj/item/stack/printed/floor) in locate(21, 16, 1)), "a wrench takes it up again")
	H.r_hand = null
	H.l_hand = null
	H.loc = null

/// Saves and loads thing as the world save does, and returns the loaded copy on T.
/proc/loom_reload(obj/thing, turf/T)
	var/static/count = 0
	var/savefile/S = new("loom-reload-[++count].sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(S, thing, 1)
	map_storage.clear_bookkeeping()
	var/obj/loaded = ref ? map_storage.Load_Entry(S, ref, starting_loc = T) : null
	if (loaded)
		loaded.after_load()
	return loaded

/proc/loom_save_checks(obj/structure/print_loom/L)
	L.grit = 33
	L.metal = 7
	L.charge = 99
	L.order("hatch")
	L.order("floor")
	loom_layer(L)
	loom_layer(L)
	L.stop_steps()
	var/obj/structure/print_loom/L2 = loom_reload(L, locate(7, 18, 1))
	loom_check(istype(L2) && L2.unfolded && L2.anchored && L2.grit == 31 && L2.metal == 3 && L2.printing == "hatch" && L2.layers == 2 && L2.queue.len == 1 && L2.queue[1] == "floor", "a Loom reloads with its feed, its queue and the piece in hand ([L2?.grit], [L2?.printing], [L2?.layers])")
	loom_check(L2?.rising && L2.step_timer, "and goes on printing")
	loom_run(L2)
	var/obj/structure/life_support/air_unit/U = new(locate(9, 18, 1))
	U.bottle = 42
	var/obj/structure/life_support/air_unit/U2 = loom_reload(U, locate(10, 18, 1))
	loom_check(istype(U2) && U2.bottle == 42, "an air unit reloads with its bottle")
	var/obj/item/stack/printed/wall/P = new(locate(11, 18, 1), 2)
	var/obj/item/stack/printed/wall/P2 = loom_reload(P, locate(12, 18, 1))
	loom_check(istype(P2) && P2.amount == 2, "so do carried pieces")
	var/turf/floor/printed/F = loom_put(/obj/item/stack/printed/floor, 14, 18)
	loom_check(("ground_type" in F.get_saved_vars()) && ("barren" in F.get_saved_vars()) && ("sill" in F.get_saved_vars()), "a printed floor saves what ground is under it")
	// Anything can be made with no arguments, as a load makes it.
	var/made = 0
	var/list/kinds = typesof(/obj/item/stack/printed) + typesof(/obj/item/printed_kit) + typesof(/obj/structure/print_loom) + typesof(/obj/structure/life_support/air_unit) + list(/obj/structure/colony_beacon, /obj/structure/window/printed, /obj/structure/window_frame/printed, /obj/structure/simple_door/habitat_hatch/printed, /obj/effect/effect/loom_print, /obj/effect/effect/loom_puff)
	for (var/kind in kinds)
		var/obj/O = new kind
		if (istype(O))
			made++
		O.after_load()
		if (!QDELETED(O))
			qdel(O)
	new /turf/wall/printed(locate(16, 18, 1))
	new /turf/floor/printed(locate(17, 18, 1))
	new /obj/roof/printed(locate(17, 18, 1))
	loom_check(made == kinds.len && !loom_runtimes, "every kind can be made with no arguments ([made])")
	qdel(L)

/// The pictures the turfs and the 2.5D view ask for.
/proc/loom_picture_checks()
	var/list/turfs = icon_states('icons/turf/printed.dmi')
	var/missing = ("floor" in turfs) ? 0 : 1
	for (var/n in 0 to 15)
		if (!("wall[n]" in turfs))
			missing++
		if (!("printed_[n]" in turfs))
			missing++
	var/list/sides = icon_states('icons/effects/tilt_walls.dmi')
	if (!("printed" in sides) || !("printed_roof" in sides))
		missing++
	var/list/tilted = icon_states('icons/obj/loom_tilt.dmi')
	for (var/look in list("folded", "loom", "air_open", "air_filling", "air_good"))
		if (!("[look]-0" in tilted))
			missing++
	loom_check(!missing, "no picture is missing ([missing])")
	loom_check(side_view_colour(locate(12, 11, 1)) == "#dcd4c0", "a printed wall is bone white from the side")

/proc/loom_run_checks()
	try
		var/obj/structure/print_loom/L = loom_printer_checks()
		loom_room_checks()
		loom_hands_checks()
		loom_save_checks(L)
		loom_picture_checks()
	catch(var/exception/e)
		loom_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = loom_failures, "runtime_error" = loom_runtimes > 0, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/loom_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		start_timers()
	catch(var/exception/e)
		loom_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		loom_run_checks()
