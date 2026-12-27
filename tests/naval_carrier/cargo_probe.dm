// Ships as cargo carriers (code/modules/craft/craft_cargo.dm, docs/craft-core.md#cargo):
// one rule says what a moving hull carries; a built hull steps with crates,
// carts, boats, machines, animals and loose things on deck and in her hold,
// and leaves ghosts, flick overlays and mines where they were. A ship with a
// hold crosses the sea: the hold, its ladder and its cargo are packed, the
// rock closes behind her, and she is built again with the hold hollowed out
// under her, or with its cargo stowed on deck where no ground takes a hold.
// An engine crosses whole and is coupled to its fuel tank again. A ship with
// an upper deck crosses: her roofs, their upper faces and what stands up there
// are packed and built again, or stowed on deck where no open air takes them.
// A canoe or motorboat crosses with the outboard clamped inside her, and a
// car parked on deck crosses whole as a garage keeps it.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 4
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/naval_probe
	edge_crossing_z = 2
/obj/map_metadata/naval_probe/New()
	return
/mob/living/human/naval_probe/New()
	return
/mob/observer/probe_ghost/New()
	return
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			for (var/z = 3, z <= 4, z++)
				var/turf/S = locate(x, y, z)
				S.ChangeTurf(/turf/sky/building)

/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/count_in(turf/T, path)
	. = 0
	for (var/atom/movable/M in T)
		if (istype(M, path))
			.++

/proc/naval_checks()
	naval_fixture()

	// ---- One rule for what rides ----
	var/turf/spot = locate(30, 10, 2)
	var/mob/observer/probe_ghost/ghost = new(spot)
	var/atom/movable/overlay/flick = new(spot)
	var/obj/structure/naval_mine/mine = new(spot)
	var/obj/structure/closet/crate/box = new(spot)
	var/obj/machinery/microscope/scope = new(spot)
	var/mob/living/simple_animal/goat/goat = new(spot)
	naval_check(!ghost.craft_cargo() && !flick.craft_cargo(), "ghosts and flick overlays are never cargo")
	naval_check(!mine.craft_cargo(), "a mine laid in the water stays where it was laid")
	naval_check(box.craft_cargo() && scope.craft_cargo() && goat.craft_cargo(), "crates, machines and animals are cargo")
	for (var/atom/movable/A in list(ghost, flick, mine, box, scope, goat))
		qdel(A)

	// ---- The Petrel: 4 x 3 planks, a hold of two tiles under her bow, a deck hatch down ----
	// Her hold is the storey under her deck, on her own deck tiles.
	for (var/x = 40, x <= 43, x++)
		for (var/y = 30, y <= 32, y++)
			hull_lay(x, y)
	var/obj/structure/hull_tiller/tiller = new(locate(41, 31, 2))
	naval_check(isnull(tiller.commission("Petrel", EAST)) && tiller.craft, "the Petrel is commissioned")
	var/obj/structure/loft/below_deck/hold/hold_a = below_deck_hold_lay(locate(43, 31, 2))
	var/obj/structure/loft/below_deck/hold/hold_b = below_deck_hold_lay(locate(43, 32, 2))
	naval_check(hold_a && hold_b && hold_a.storey == -1 && hold_b.storey == -1, "a hold of two tiles is laid under her bow")
	var/obj/structure/loft_stairs/below_deck/hatch/down = below_deck_hatch_fit(locate(43, 31, 2))
	naval_check(down && down.top_turf() == down.loc && down.storey == -1, "a deck hatch leads down into the hold")
	var/datum/craft_body/built/B = tiller.body()
	naval_check(B && B.tile_count() == 12 && B.lower_tile_count() == 2, "she has 12 tiles of deck and 2 of hold ([B ? B.lower_tile_count() : "none"])")

	// Cargo on deck: a crate of planks, a raft, a shopping cart, a microscope, a goat, a crowbar.
	var/obj/structure/closet/crate/chest = new(locate(40, 30, 2))
	for (var/atom/movable/A in chest)
		qdel(A)
	new /obj/item/stack/material/wood(chest, 20)
	var/obj/structure/vehicle/raft/raft = new(locate(40, 32, 2))
	var/obj/structure/shopping_cart/cart = new(locate(42, 30, 2))
	var/obj/machinery/microscope/microscope = new(locate(42, 32, 2))
	var/mob/living/simple_animal/goat/deck_goat = new(locate(40, 31, 2))
	var/obj/item/weapon/crowbar/bar = new(locate(41, 32, 2))
	// In the hold: a barrel of water and a sack of planks.
	var/obj/item/weapon/reagent_containers/glass/barrel/cask = new(locate(43, 32, 2))
	cask.reagents.add_reagent("water", 100)
	cask.loft_item_put_up(-1)
	var/obj/item/stack/material/wood/hold_planks = new(locate(43, 31, 2), 15)
	hold_planks.loft_item_put_up(-1)
	// Never aboard: a ghost and a flick animation on her deck.
	var/mob/observer/probe_ghost/watcher = new(locate(42, 31, 2))
	var/atom/movable/overlay/sparkle = new(locate(42, 31, 2))

	// ---- One step east ----
	var/turf/O = B.origin()
	naval_check(B.move_to(O.x + 1, O.y, EAST), "she steps one tile east ([B.last_refusal])")
	naval_check(chest.x == 41 && raft.x == 41 && cart.x == 43 && microscope.x == 43 && deck_goat.x == 41 && bar.x == 42, "the crate, raft, cart, microscope, goat and crowbar ride along")
	naval_check(cask.x == 44 && storey_of(cask) == -1 && hold_planks.x == 44 && storey_of(hold_planks) == -1, "the hold's cask and planks ride along below deck")
	naval_check(watcher.x == 42 && sparkle.x == 42, "the ghost and the flick overlay stay where they were")
	naval_check(down.x == 44 && hold_a.x == 44, "her hatch and hold ride along")
	qdel(watcher)
	qdel(sparkle)

	// A canopy on her deck raises one roof, and that roof crosses with it.
	new /obj/structure/tent(locate(44, 30, 2))
	naval_check(count_in(locate(44, 30, 2), /obj/roof/canopy) == 1, "a canopy on her deck raises one roof")

	// ---- Packing her with her hold ----
	var/list/packed = sea_crossing_pack(tiller)
	naval_check(islist(packed), "with a hold she packs for the crossing ([istext(packed) ? packed : "ok"])")
	var/list/R = islist(packed) ? packed["record"] : list()
	var/text = json_encode(R)
	naval_check(!length(R["hold"]) && sea_crossing_record_ok(R) && findtext(text, "/obj/structure/loft/below_deck/hold") && findtext(text, "\"y\",-1"), "the record carries her hold on her own tiles, with storey marks, and is valid")
	naval_check(findtext(text, "/obj/structure/vehicle/raft") && findtext(text, "/obj/structure/shopping_cart") && findtext(text, "/obj/machinery/microscope"), "the raft, the cart and the microscope are in it")
	naval_check(findtext(text, "/obj/structure/loft_stairs/below_deck/hatch"), "so is the deck hatch")
	naval_check(isnull(tiller.crossing_refusal()) || !findtext(tiller.crossing_refusal(), "hold"), "a hold does not keep her in port")
	var/list/bad = json_decode(text)
	var/list/bad_tile = bad["tiles"][1]
	bad_tile[3] += list(list("y", 99))
	naval_check(!sea_crossing_record_ok(bad), "a storey mark out of range is refused")
	// A loaded cart stays until it is unloaded.
	var/obj/item/weapon/crowbar/riding = new(cart.loc)
	raft.ontop_o += riding
	var/refusal = sea_crossing_pack(tiller)
	naval_check(istext(refusal) && findtext(refusal, "unload"), "a loaded raft keeps her in port ([refusal])")
	raft.ontop_o -= riding
	qdel(riding)

	// ---- Off the water ----
	sea_crossing_strip(tiller)
	qdel(tiller)
	var/left = 0
	for (var/x = 40, x <= 45, x++)
		for (var/y = 30, y <= 32, y++)
			var/turf/T = locate(x, y, 2)
			left += count_in(T, /obj/covers) + count_in(T, /obj/roof) + count_in(T, /obj/structure) + count_in(T, /obj/item) + count_in(T, /obj/machinery)
	naval_check(!left, "stripped, nothing of her is left on the water ([left])")

	// ---- The far side: her hold needs no ground under it ----
	for (var/x = 21, x <= world.maxx, x++)
		for (var/y = 1, y <= 20, y++)
			var/turf/G = locate(x, y, 1)
			G.ChangeTurf(/turf/floor/dirt)
	var/list/offsets = list()
	for (var/list/tile in R["tiles"])
		offsets += list(list(tile[1], tile[2]))
	var/turf/anchorage = locate(50, 10, 2)
	naval_check(sea_crossing_fits(offsets, anchorage.x, anchorage.y, anchorage.z), "open water over dirt takes her whole")
	var/obj/structure/hull_tiller/built = sea_crossing_build(R, anchorage, "v-1")
	var/datum/craft_body/built/NB = built ? built.body() : null
	naval_check(NB && NB.tile_count() == 12 && NB.lower_tile_count() == 2, "she is built with her hold ([NB ? NB.lower_tile_count() : "none"])")
	if (NB)
		var/turf/bow = locate(anchorage.x + 2, anchorage.y, 2)
		var/obj/structure/loft_stairs/below_deck/hatch/new_down = locate() in bow
		naval_check(new_down && new_down.storey == -1, "her deck hatch is built again")
		var/obj/item/stack/material/wood/new_planks = locate() in bow
		naval_check(new_planks && storey_of(new_planks) == -1, "the planks are in the hold")
		var/obj/item/weapon/reagent_containers/glass/barrel/new_cask = locate() in locate(bow.x, bow.y + 1, 2)
		naval_check(new_cask && storey_of(new_cask) == -1 && new_cask.reagents.get_reagent_amount("water") == 100, "the cask is in the hold with its water")
		naval_check(locate(/obj/structure/vehicle/raft) in locate(anchorage.x - 1, anchorage.y + 1, 2), "the raft is on deck where it lay")
		naval_check(locate(/obj/structure/shopping_cart) in locate(anchorage.x + 1, anchorage.y - 1, 2), "so is the cart")
		naval_check(locate(/obj/machinery/microscope) in locate(anchorage.x + 1, anchorage.y + 1, 2), "so is the microscope")
		naval_check(locate(/mob/living/simple_animal/goat) in locate(anchorage.x - 1, anchorage.y, 2), "and the goat")
		var/obj/structure/tent/new_tent = null
		for (var/turf/T in NB.cells())
			new_tent = locate(/obj/structure/tent) in T
			if (new_tent)
				break
		var/new_canopies = new_tent ? count_in(get_turf(new_tent), /obj/roof/canopy) : 0
		naval_check(new_tent && new_canopies == 1, "her canopy crosses with one roof ([new_tent ? new_canopies : "no canopy"])")
		var/turf/NO = NB.origin()
		naval_check(NB.move_to(NO.x - 1, NO.y, EAST) && NB.lower_tile_count() == 2, "the rebuilt hold sails with her ([NB.last_refusal])")

	// ---- An engine crosses with its fuel tank ----
	for (var/x = 25, x <= 27, x++)
		for (var/y = 45, y <= 47, y++)
			hull_lay(x, y)
	var/obj/structure/engine/internal/diesel/motor = new(locate(25, 46, 2))
	motor.enginesize = 5000
	motor.maxpower = initial(motor.maxpower) * 5
	motor.name = "5000cc [initial(motor.name)]"
	var/obj/item/weapon/reagent_containers/glass/barrel/tank = new(locate(25, 45, 2))
	tank.anchored = TRUE
	tank.reagents.add_reagent("diesel", 200)
	motor.fueltank = tank
	motor.on = TRUE
	var/obj/structure/hull_tiller/tug_tiller = new(locate(26, 46, 2))
	naval_check(isnull(tug_tiller.commission("Tug", EAST)), "the Tug is commissioned")
	var/list/tug_packed = sea_crossing_pack(tug_tiller)
	naval_check(islist(tug_packed), "an engine no longer keeps her in port ([istext(tug_packed) ? tug_packed : "ok"])")
	var/list/TR = islist(tug_packed) ? tug_packed["record"] : list()
	naval_check(findtext(json_encode(TR), "\"e\",") && sea_crossing_record_ok(TR), "the engine is an engine entry and the record is valid")
	var/list/bad_engine = json_decode(json_encode(TR))
	for (var/list/tile in bad_engine["tiles"])
		for (var/list/E in tile[3])
			if (E[1] == "e")
				E[3] = 5
	naval_check(!sea_crossing_record_ok(bad_engine), "a fuel tank more than a tile from its engine is refused")
	sea_crossing_strip(tug_tiller)
	qdel(tug_tiller)
	naval_check(QDELETED(motor) && QDELETED(tank), "stripped, her engine and its tank leave the water")
	var/list/tug_offsets = list()
	for (var/list/tile in TR["tiles"])
		tug_offsets += list(list(tile[1], tile[2]))
	var/turf/tug_at = sea_crossing_anchorage(tug_offsets, list(NORTH))
	var/obj/structure/hull_tiller/tug = tug_at ? sea_crossing_build(TR, tug_at, "v-3") : null
	naval_check(tug && tug.craft, "the Tug is built off the north edge")
	if (tug)
		var/obj/structure/engine/internal/diesel/new_motor = locate() in locate(tug_at.x - 1, tug_at.y, 2)
		naval_check(new_motor && new_motor.enginesize == 5000 && new_motor.maxpower == initial(new_motor.maxpower) * 5 && new_motor.name == motor.name, "her engine is the same 5000cc diesel ([new_motor ? "[new_motor.name] [new_motor.maxpower]" : "none"])")
		naval_check(new_motor && !new_motor.on, "it arrives stopped")
		var/obj/item/weapon/reagent_containers/glass/barrel/new_tank = new_motor ? new_motor.fueltank : null
		naval_check(new_tank && new_tank.loc == locate(tug_at.x - 1, tug_at.y - 1, 2) && new_tank.anchored && new_tank.reagents.get_reagent_amount("diesel") == 200, "its tank is coupled again, where it stood, with its diesel")
		var/found = FALSE
		for (var/datum/craft_drive/fitted/engine/D in tug.craft.drives)
			if (D.source == new_motor)
				found = TRUE
		naval_check(found, "the engine is one of her drives again")

	// ---- An upper deck crosses: the Kestrel, 3 x 3, roofed over ----
	for (var/x = 55, x <= 57, x++)
		for (var/y = 40, y <= 42, y++)
			hull_lay(x, y)
	// A canoe on deck with her outboard clamped on and fuel in her tank.
	var/obj/structure/vehicle/raft/dugout/outrigger/canoe = new(locate(55, 40, 2))
	var/obj/structure/engine/internal/diesel/outboard = new(canoe)
	canoe.engine = outboard
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/canoe_tank = new(canoe)
	canoe_tank.reagents.add_reagent("diesel", 50)
	canoe.fueltank = canoe_tank
	var/obj/structure/hull_tiller/k_tiller = new(locate(56, 40, 2))
	naval_check(isnull(k_tiller.commission("Kestrel", EAST)), "the Kestrel is commissioned")
	new /obj/structure/roof_support(locate(56, 41, 2))
	var/roofs = 0
	for (var/x = 55, x <= 57, x++)
		for (var/y = 40, y <= 42, y++)
			if (building_construct_roof(locate(x, y, 2), /obj/roof/wood, null))
				roofs++
	naval_check(roofs == 9 && loft_at(locate(56, 41, 2), 1), "nine roofs over her deck, each with upper deck planking ([roofs])")
	var/obj/structure/loft_stairs/deck_ladder/k_ladder = new(locate(55, 42, 2))
	k_ladder.dir = EAST
	var/obj/item/weapon/reagent_containers/glass/bucket/pail = new(locate(57, 42, 2))
	pail.loft_item_put_up(1)
	var/obj/structure/closet/crate/up_crate = new(locate(57, 40, 2))
	for (var/atom/movable/A in up_crate)
		qdel(A)
	new /obj/item/weapon/crowbar(up_crate)
	up_crate.storey_fitting_put(1)
	var/datum/craft_body/built/KB = k_tiller.body()
	naval_check(KB && KB.upper_tile_count() == 9, "her upper deck is nine tiles ([KB ? KB.upper_tile_count() : "none"])")
	var/k_refusal = k_tiller.crossing_refusal()
	naval_check(!k_refusal || !findtext(k_refusal, "upper deck"), "an upper deck does not keep her in port")
	// A deck on her upper deck: her second deck, which crosses too.
	naval_check(!hull_storey_roof_refusal(locate(56, 42, 2), 2) && hull_storey_roof_build(locate(56, 42, 2), 2, /obj/roof/wood) && KB.top_tile_count() == 1, "a second deck tile on her upper deck")
	var/list/k_packed = sea_crossing_pack(k_tiller)
	naval_check(islist(k_packed), "with her decks above and a motor canoe she packs ([istext(k_packed) ? k_packed : "ok"])")
	var/list/KR = islist(k_packed) ? k_packed["record"] : list()
	var/k_text = json_encode(KR)
	naval_check(!length(KR["upper"]) && !length(KR["top"]) && sea_crossing_record_ok(KR), "the record carries her decks above on her own tiles and is valid")
	naval_check(findtext(k_text, "/obj/roof/wood") && findtext(k_text, "/obj/structure/loft/upper_deck\"") && findtext(k_text, "/obj/structure/loft/upper_deck/second") && findtext(k_text, "/obj/structure/loft_stairs/deck_ladder"), "her roofs, both decks above and her ladder are in it")
	naval_check(findtext(k_text, "/obj/structure/engine/internal/diesel") && findtext(k_text, "/obj/structure/vehicle/raft/dugout/outrigger"), "the canoe goes with her outboard inside her")
	sea_crossing_strip(k_tiller)
	qdel(k_tiller)
	var/k_left = 0
	for (var/x = 55, x <= 57, x++)
		for (var/y = 40, y <= 42, y++)
			for (var/z = 2, z <= 3, z++)
				var/turf/T = locate(x, y, z)
				k_left += count_in(T, /obj/covers) + count_in(T, /obj/roof) + count_in(T, /obj/structure) + count_in(T, /obj/item)
	naval_check(!k_left && QDELETED(pail) && QDELETED(outboard), "stripped, nothing of her is left on any deck ([k_left])")
	var/list/k_offsets = list()
	for (var/list/tile in KR["tiles"])
		k_offsets += list(list(tile[1], tile[2]))
	// A floor on the level over the sea is no matter: her decks are her own tiles.
	var/turf/k_at = locate(45, 50, 2)
	new /obj/covers/repairedfloor(locate(k_at.x + 1, k_at.y + 2, 3))
	naval_check(sea_crossing_fits(k_offsets, k_at.x, k_at.y, 2), "open water takes her whole, a floor in the air above or not")
	var/obj/structure/hull_tiller/kestrel = sea_crossing_build(KR, k_at, "v-4")
	var/datum/craft_body/built/NK = kestrel ? kestrel.body() : null
	naval_check(NK && NK.upper_tile_count() == 9 && NK.top_tile_count() == 1, "she is built with her upper and second decks ([NK ? "[NK.upper_tile_count()], [NK.top_tile_count()]" : "none"])")
	if (NK)
		var/roofs_back = 0
		for (var/turf/T in NK.cells())
			if (locate(/obj/roof) in T)
				roofs_back++
		naval_check(roofs_back == 9, "every roof is back ([roofs_back])")
		var/obj/item/weapon/reagent_containers/glass/bucket/new_pail = locate() in locate(k_at.x + 1, k_at.y + 2, 2)
		naval_check(new_pail && storey_of(new_pail) == 1, "the pail is on the upper deck where it stood")
		var/obj/structure/closet/crate/new_crate = locate() in locate(k_at.x + 1, k_at.y, 2)
		naval_check(new_crate && storey_of(new_crate) == 1 && (locate(/obj/item/weapon/crowbar) in new_crate), "so is the crate with its crowbar")
		naval_check(locate(/obj/structure/loft_stairs/deck_ladder) in locate(k_at.x - 1, k_at.y + 2, 2), "the ladder stands on her deck again")
		var/obj/structure/vehicle/raft/dugout/outrigger/new_canoe = locate() in locate(k_at.x - 1, k_at.y, 2)
		var/obj/structure/engine/internal/diesel/new_outboard = new_canoe ? new_canoe.engine : null
		naval_check(new_outboard && new_outboard.loc == new_canoe && !new_outboard.on && !new_outboard.fueltank, "the canoe has her outboard clamped on, stopped")
		naval_check(new_canoe && new_canoe.fueltank && new_canoe.fueltank.loc == new_canoe && new_canoe.fueltank.reagents.get_reagent_amount("diesel") == 50, "and her tank with its diesel")
		var/turf/KO = NK.origin()
		naval_check(NK.move_to(KO.x + 1, KO.y, EAST) && NK.upper_tile_count() == 9, "the rebuilt upper deck sails with her ([NK.last_refusal])")

	// ---- A frame-built motorboat crosses with her engine ----
	var/turf/slip = locate(62, 50, 2)
	var/obj/structure/vehicle/boat/rhib/rib = new(slip)
	var/obj/structure/engine/internal/gasoline/rib_engine = new(rib)
	rib_engine.enginesize = 500
	rib.engine = rib_engine
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/rib_tank = new(rib)
	rib_tank.reagents.add_reagent("gasoline", 100)
	rib.fueltank = rib_tank
	rib_engine.fueltank = rib_tank
	rib_engine.connections += rib.axis
	var/list/rib_entry = sea_crossing_cargo_entry(rib)
	var/obj/structure/vehicle/boat/rhib/rib_again = islist(rib_entry) ? sea_crossing_cargo_build(rib_entry, slip) : null
	naval_check(istype(rib_again), "a motorboat with an engine in her crosses whole ([istext(rib_entry) ? rib_entry : "ok"])")
	if (istype(rib_again))
		var/obj/structure/engine/internal/gasoline/again_engine = rib_again.engine
		naval_check(again_engine && again_engine.loc == rib_again && again_engine.enginesize == 500 && !again_engine.on, "her 500cc engine is in her, stopped")
		naval_check(again_engine && again_engine.fueltank == rib_again.fueltank && rib_again.fueltank.reagents.get_reagent_amount("gasoline") == 100, "coupled to her tank with its gasoline")
		naval_check(again_engine && (rib_again.axis in again_engine.connections), "and driving her")
		qdel(rib_again)
	qdel(rib)
	var/list/loose_engine = sea_crossing_cargo_entry(new /obj/structure/closet/crate(slip))
	naval_check(islist(loose_engine), "a crate still crosses")
	var/obj/structure/closet/crate/engine_crate = new(slip)
	new /obj/structure/engine/internal/diesel(engine_crate)
	naval_check(istext(sea_crossing_cargo_entry(engine_crate)), "an engine shut in a crate is not a part of her, and stays")

	// ---- A car parked on deck crosses whole ----
	if (!research_nodes.len)
		build_research_tree()
	var/obj/structure/car_workshop/shop = new(locate(5, 30, 2))
	shop.stock = list("steel" = 60, "glass" = 10, "cloth" = 10, "cable" = 10, "wheels" = 4)
	var/obj/structure/vehicleparts/axis/land_car = shop.complete_assembly("SMC Falcon")
	qdel(shop)
	naval_check(istype(land_car) && land_car.keyed_vehicle_id, "the workshop builds a keyed car ashore")
	if (istype(land_car))
		var/obj/structure/engine/internal/land_engine = land_car.engine
		var/car_fuel = land_engine.fuels[1]
		land_engine.fueltank.reagents.add_reagent(car_fuel, 30, safety = TRUE)
		var/car_reg = land_car.reg_number
		var/car_id = land_car.keyed_vehicle_id
		var/car_parts = land_car.components.len
		// A 7 x 7 hull, her tiller in a corner, the car driven aboard in the middle.
		for (var/x = 28, x <= 34, x++)
			for (var/y = 20, y <= 26, y++)
				hull_lay(x, y)
		var/datum/extraction_vehicle_codec/drive = new
		drive.ignore_ground = TRUE
		var/list/drive_record = drive.encode(land_car)
		var/obj/structure/vehicleparts/axis/car = drive_record ? sea_crossing_vehicle_decode(drive_record, locate(31, 23, 2)) : null
		if (car)
			for (var/obj/PO in vehicle_storage_objects(land_car.components | list(land_car)))
				qdel(PO)
		naval_check(istype(car) && car.keyed_vehicle_id == car_id, "the car is parked on her deck")
		var/obj/structure/hull_tiller/c_tiller = new(locate(28, 20, 2))
		naval_check(isnull(c_tiller.commission("Ferry", EAST)), "the Ferry is commissioned with the car aboard")
		if (istype(car))
			var/obj/item/weapon/crowbar/under = new(get_turf(car.components[1]))
			var/list/under_packed = sea_crossing_pack(c_tiller)
			naval_check(islist(under_packed) && findtext(json_encode(under_packed["record"]["vehicles"]), "crowbar"), "loose items on the car ride along as deck cargo ([istext(under_packed) ? under_packed : "ok"])")
			qdel(under)
			car.engine.on = TRUE
			var/running = sea_crossing_pack(c_tiller)
			naval_check(istext(running) && findtext(running, "engine off"), "so does a running engine ([running])")
			car.engine.on = FALSE
			var/list/c_packed = sea_crossing_pack(c_tiller)
			naval_check(islist(c_packed), "with the car stopped she packs ([istext(c_packed) ? c_packed : "ok"])")
			var/list/CR = islist(c_packed) ? c_packed["record"] : list()
			naval_check(length(CR["vehicles"]) == 1 && sea_crossing_record_ok(CR), "the record holds the car and is valid")
			naval_check(!findtext(json_encode(CR["tiles"]), "vehicleparts"), "no part of the car is packed twice as deck cargo")
			var/saved_parts = TRUE
			for (var/obj/PO in vehicle_storage_objects(car.components))
				if (!PO.should_save)
					saved_parts = FALSE
			naval_check(saved_parts, "packing leaves every part of the car saveable")
			var/list/c_bad = json_decode(json_encode(CR))
			var/list/bad_car = c_bad["vehicles"][1]
			bad_car[1] = 99
			naval_check(!sea_crossing_record_ok(c_bad), "a car parked far off her deck is refused")
			sea_crossing_strip(c_tiller)
			qdel(c_tiller)
			var/car_left = 0
			for (var/x = 28, x <= 34, x++)
				for (var/y = 20, y <= 26, y++)
					car_left += count_in(locate(x, y, 2), /obj/structure) + count_in(locate(x, y, 2), /obj/item)
			naval_check(!car_left && QDELETED(car), "stripped, nothing of the car is left on the water ([car_left])")
			var/list/c_offsets = list()
			for (var/list/tile in CR["tiles"])
				c_offsets += list(list(tile[1], tile[2]))
			var/turf/c_at = sea_crossing_anchorage(c_offsets, list(SOUTH, WEST))
			var/obj/structure/hull_tiller/ferry = c_at ? sea_crossing_build(CR, c_at, "v-6") : null
			naval_check(ferry && ferry.craft, "the Ferry is built again")
			if (ferry)
				var/obj/structure/vehicleparts/axis/new_car = null
				for (var/obj/structure/vehicleparts/axis/A in vehicle_storage_objects(ferry.craft.body.aboard()))
					new_car = A
				if (!new_car)
					for (var/turf/T in ferry.craft.body.cells())
						for (var/obj/structure/vehicleparts/frame/F in T)
							if (F.axis)
								new_car = F.axis
				naval_check(new_car && new_car.reg_number == car_reg && new_car.keyed_vehicle_id == car_id && new_car.components.len == car_parts, "the car is on her deck with its plate, key and every part ([new_car ? new_car.components.len : 0] of [car_parts])")
				naval_check(new_car && new_car.engine && !new_car.engine.on && new_car.engine.fueltank && new_car.engine.fueltank.reagents.get_reagent_amount(car_fuel) == 30, "its engine is stopped and its tank still holds the fuel")
				naval_check(new_car && get_turf(new_car) == locate(c_at.x + 3, c_at.y + 3, 2), "it is parked where it stood")
				var/c_saved = !!new_car
				for (var/obj/PO in vehicle_storage_objects(new_car ? new_car.components : list()))
					if (!PO.should_save)
						c_saved = FALSE
				naval_check(c_saved && new_car && new_car.should_save, "and saves with the world")
				var/datum/craft_body/built/FB = ferry.body()
				var/turf/FO = FB.origin()
				var/moved = FB.move_to(FO.x, FO.y + 1, EAST)
				var/turf/car_turf = new_car ? get_turf(new_car) : null
				naval_check(moved && car_turf && car_turf.y == c_at.y + 4, "she sails on with the car aboard ([FB.last_refusal])")

	// ---- A research bench keeps the era it has reached when she crosses ----
	var/old_age = map.ordinal_age
	var/turf/bench_yard = locate(60, 46, 2)
	map.ordinal_age = 3
	var/obj/structure/research_bench/bench_a = new(bench_yard)
	bench_a.assigned_node = "steelmaking"
	bench_a.faction = "A"
	naval_check(bench_a.bench_tier() == 3, "a bench in an older region works at that region's era tier ([bench_a.bench_tier()])")
	var/list/bench_entry = sea_crossing_cargo_entry(bench_a)
	naval_check(islist(bench_entry), "a research bench crosses on deck ([istext(bench_entry) ? bench_entry : "ok"])")
	qdel(bench_a)
	map.ordinal_age = 0
	var/obj/structure/research_bench/bench_crossed = islist(bench_entry) ? sea_crossing_cargo_build(bench_entry, bench_yard) : null
	naval_check(istype(bench_crossed) && bench_crossed.bench_tier() == 3 && bench_crossed.era_floor == 3, "in a younger region it keeps the era it reached ([bench_crossed ? bench_crossed.bench_tier() : "none"], floor [bench_crossed ? bench_crossed.era_floor : "none"])")
	naval_check(istype(bench_crossed) && bench_crossed.assigned_node == "steelmaking" && bench_crossed.faction == "A", "with its subject and faction")
	if (bench_crossed)
		qdel(bench_crossed)
	map.ordinal_age = 4
	var/obj/structure/research_bench/bench_admin = new(bench_yard)
	bench_admin.tier = 8
	var/list/admin_entry = sea_crossing_cargo_entry(bench_admin)
	qdel(bench_admin)
	map.ordinal_age = 0
	var/obj/structure/research_bench/admin_crossed = islist(admin_entry) ? sea_crossing_cargo_build(admin_entry, bench_yard) : null
	naval_check(istype(admin_crossed) && admin_crossed.bench_tier() == 8 && admin_crossed.era_floor == 4, "an admin bench keeps both its tier and the era reached ([admin_crossed ? admin_crossed.bench_tier() : "none"], floor [admin_crossed ? admin_crossed.era_floor : "none"])")
	if (admin_crossed)
		qdel(admin_crossed)
	var/obj/structure/research_bench/bench_fresh = new(bench_yard)
	naval_check(bench_fresh.bench_tier() == 0 && bench_fresh.era_floor == 0, "a fresh bench follows the region it stands in")
	bench_fresh.era_floor = 99
	bench_fresh.tier = 99
	bench_fresh.after_load()
	naval_check(bench_fresh.era_floor == 8 && bench_fresh.tier == 8, "a forged saved tier or era floor is clamped")
	bench_fresh.era_floor = "bad"
	bench_fresh.tier = -5
	bench_fresh.after_load()
	naval_check(bench_fresh.era_floor == 0 && bench_fresh.tier == 0, "a malformed or negative saved tier is discarded")
	qdel(bench_fresh)
	var/obj/structure/research_bench/bench_fallback = new(bench_yard)
	map.ordinal_age = 3
	naval_check(bench_fallback.bench_tier() == 3 && bench_fallback.era_floor == 0, "a local bench tracks the current era without ratcheting era_floor")
	map.ordinal_age = 0
	naval_check(bench_fallback.era_floor == 0 && bench_fallback.bench_tier() == 0, "a local bench regresses when the land falls back ([bench_fallback.bench_tier()], floor [bench_fallback.era_floor])")
	map.ordinal_age = 3
	bench_fallback.era_floor = 3
	bench_fallback.after_load()
	naval_check(bench_fallback.era_floor == 0, "legacy saved local era_floor at or below ordinal_age resets on load")
	qdel(bench_fallback)
	map.ordinal_age = old_age

	// ---- No anchorage beside another hull ----
	hull_lay(36, 56)
	naval_check(!sea_crossing_fits(list(list(0, 0)), 37, 56, 2) && sea_crossing_fits(list(list(0, 0)), 38, 56, 2), "a ship is never built against another ship's floor, which would join the two")

	// ---- Carts, boats and machines go whole ----
	var/list/kinds = list(/obj/structure/vehicle/raft, /obj/structure/vehicle/raft/dugout, /obj/structure/vehicle/raft/dugout/outrigger,
		/obj/structure/shopping_cart, /obj/structure/carriage, /obj/machinery/microscope, /obj/machinery/washing_machine)
	var/turf/yard = locate(60, 50, 2)
	for (var/path in kinds)
		var/atom/movable/thing = new path(yard)
		var/list/E = sea_crossing_cargo_entry(thing)
		var/atom/movable/again = islist(E) ? sea_crossing_cargo_build(E, yard) : null
		naval_check(again && again.type == path, "[path] crosses whole ([istext(E) ? E : "ok"])")
		qdel(thing)
		if (again)
			qdel(again)

	// ---- Outrigger crossing_rebuilt() re-links detached engine/fueltank pointers ----
	var/obj/structure/vehicle/raft/dugout/outrigger/oc = new(yard)
	var/obj/structure/engine/internal/diesel/oc_eng = new(oc)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/oc_tank = new(oc)
	oc.engine = null
	oc.fueltank = null
	oc.motor_on = TRUE
	oc.crossing_rebuilt()
	naval_check(oc.engine == oc_eng && oc.fueltank == oc_tank && !oc.motor_on && isnull(oc_eng.fueltank), "outrigger crossing_rebuilt() re-links contained engine and tank")
	qdel(oc)

	// ---- Personal submersible docked in hull_sub_bay ----
	for (var/x = 45, x <= 47, x++)
		for (var/y = 20, y <= 22, y++)
			hull_lay(x, y)
	var/obj/structure/hull_sub_bay/sb_bay = new(locate(46, 21, 2))
	var/obj/structure/submersible/sb_sub = new(locate(46, 21, 2))
	SET_LAZY_ON(sb_sub, docked, sb_bay)
	var/mob/living/human/naval_probe/sb_pilot = new(sb_sub)
	var/list/sb_occ_err = sea_crossing_cargo_entry(sb_sub)
	naval_check(istext(sb_occ_err) && findtext(sb_occ_err, "get out"), "an occupied submersible cannot cross as cargo ([sb_occ_err])")
	sb_pilot.forceMove(locate(45, 20, 2))
	qdel(sb_pilot)
	var/obj/structure/railing/built/gunwale/bulwark/b_rail = new(locate(45, 21, 2))
	b_rail.dir = WEST
	b_rail.health = 111
	var/obj/structure/closet/crate/open_crate = new(locate(47, 21, 2))
	open_crate.opened = TRUE
	var/obj/structure/hull_tiller/sb_tiller = new(locate(46, 20, 2))
	naval_check(isnull(sb_tiller.commission("Nautilus", EAST)), "the Nautilus is commissioned with a submersible bay")
	sb_tiller.craft.colours = "blue"
	sb_tiller.craft.piracy = 12
	sb_tiller.craft.magnetic_wipe = 42.5
	sb_tiller.craft.set_dark(TRUE)
	var/list/sb_packed = sea_crossing_pack(sb_tiller)
	naval_check(islist(sb_packed), "the Nautilus packs with docked submersible and craft state ([istext(sb_packed) ? sb_packed : "ok"])")
	if (islist(sb_packed))
		var/list/SR = json_decode(json_encode(sb_packed["record"]))
		naval_check(sea_crossing_record_ok(SR), "Nautilus record survives JSON and validates")
		var/list/p_ledger = SR["ledger"] ? SR["ledger"].Copy() : list()
		p_ledger["pressure_air"] = list("0,0,0" = 101.3)
		naval_check(sea_crossing_ledger_ok(p_ledger, length(SR["tiles"])), "pressure_air ledger field is accepted")
		p_ledger["pressure_air"] = list("0,0,0" = -1)
		naval_check(!sea_crossing_ledger_ok(p_ledger, length(SR["tiles"])), "negative pressure_air ledger value is refused")
		sea_crossing_strip(sb_tiller)
		qdel(sb_tiller)
		var/turf/sb_at = locate(55, 20, 2)
		var/obj/structure/hull_tiller/nautilus = sea_crossing_build(SR, sb_at, "v-sub")
		naval_check(nautilus && nautilus.craft, "the Nautilus rebuilds on open water")
		if (nautilus && nautilus.craft)
			naval_check(nautilus.craft.colours == "blue" && nautilus.craft.piracy == 12 && abs(nautilus.craft.magnetic_wipe - 42.5) < 0.05 && nautilus.craft.running_dark, "rebuilt ship keeps colours, piracy, magnetic_wipe, and running_dark")
			var/obj/structure/hull_sub_bay/sb_bay2 = locate() in locate(sb_at.x, sb_at.y + 1, 2)
			var/obj/structure/submersible/sb_sub2 = locate() in locate(sb_at.x, sb_at.y + 1, 2)
			naval_check(sb_bay2 && sb_sub2 && sb_sub2.docked == sb_bay2, "docked submersible re-docks into rebuilt hull_sub_bay")
			var/obj/structure/railing/built/gunwale/bulwark/b_rail2 = locate() in locate(sb_at.x - 1, sb_at.y + 1, 2)
			naval_check(b_rail2 && b_rail2.health == 111, "rebuilt bulwark keeps its damaged health")
			var/obj/structure/closet/crate/open_crate2 = locate() in locate(sb_at.x + 1, sb_at.y + 1, 2)
			naval_check(open_crate2 && open_crate2.opened, "rebuilt closet keeps its opened state")

	// ---- Engineless glider packed as ship deck cargo ----
	var/turf/g_at = locate(4, 48, 2)
	var/obj/structure/vehicleparts/axis/aircraft/glider/g_axis = build_glider(g_at)
	naval_check(istype(g_axis) && !g_axis.engine, "build_glider builds an engineless glider")
	if (istype(g_axis))
		var/turf/g_pivot = get_turf(g_axis)
		var/list/g_tiles = list()
		for (var/obj/structure/vehicleparts/frame/gf in g_axis.components)
			g_tiles |= get_turf(gf)
		var/list/g_entry = sea_crossing_vehicle_entry(g_axis, g_pivot)
		naval_check(islist(g_entry), "an engineless glider packs as ship deck cargo ([istext(g_entry) ? g_entry : "ok"])")
		if (islist(g_entry))
			var/list/g_built = list()
			var/obj/structure/vehicleparts/axis/aircraft/glider/g_back = sea_crossing_vehicle_decode(g_entry["entry"][3], locate(15, 48, 2), g_built)
			naval_check(istype(g_back) && (g_back in g_built), "the glider decodes with built_out populated")
			sea_crossing_strip_vehicles(g_tiles)
			naval_check(QDELETED(g_axis), "sea_crossing_strip_vehicles removes the glider cleanly")
			if (g_back)
				for (var/obj/PO in g_built)
					if (!QDELETED(PO))
						qdel(PO)
		else
			for (var/obj/gf in g_axis.components.Copy())
				if (gf != g_axis)
					qdel(gf)
			qdel(g_axis)

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
